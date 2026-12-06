#!/usr/bin/env bash
# One shot only. Source checkout is never committed to or pulled.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
[[ "${CODESPACES:-}" == true && "$(git branch --show-current)" == character-studio ]] || exit 1
source_rev="$(git rev-parse HEAD)"
export MSC_ART_HOME="${MSC_ART_HOME:-$HOME/.cache/ministreetcity-art}"
export MSC_USD_PYTHON=python3.11 MSC_BLENDER_PYTHON=python3.11 PIP_NO_CACHE_DIR=1 PYTHONDONTWRITEBYTECODE=1
mkdir -p "$MSC_ART_HOME"
work="$(mktemp -d "$MSC_ART_HOME/studio.XXXXXXXX")"
report="$work/status.md"
printf '# Character studio run\n\nUTC: %s\n\nInput: %s\n\n| Step | Result |\n|---|---|\n' "$(date -u +%FT%TZ)" "$source_rev" >"$report"
run() {
  local name="$1"; shift
  if "$@" >"$work/$name.log" 2>&1; then
    printf '| %s | PASS |\n' "$name" >>"$report"
    return 0
  else
    local rc=$?
    printf '| %s | FAIL (%s) |\n' "$name" "$rc" >>"$report"
    return 1
  fi
}
run openusd bash Tools/Realism/character-workbench.sh setup || true
candidate=art-workbench/danya-candidate.usdz
expected=3880aed3459df5de2ed33a56b574474d1305b8d5ab3e1ed4476ecc3e6b1ff463
if run candidate-check bash -c 'printf "%s  %s\n" "$1" "$2" | sha256sum -c -' _ "$expected" "$candidate"; then
  candidate_ok=1
else
  candidate_ok=0
fi
if run blender bash Tools/Realism/character-workbench.sh setup-blender; then
  if [[ "$candidate_ok" == 1 ]]; then
    mkdir -p "$work/renders"
    run render timeout 600 "$MSC_ART_HOME/blender/bin/python" Tools/Realism/render-danya-studio.py MiniStreetCity/danya.usdz "$candidate" "$work/renders" || true
  fi
fi
printf '\nOnly actual output files are published. No game assets changed. Raw logs remain local.\n' >>"$report"
python3.11 - "$work" >>"$report" <<'PY'
import pathlib,re,sys
for f in sorted(pathlib.Path(sys.argv[1]).glob('*.log')):
    s=f.read_text(errors='replace')
    for pattern in [r'[A-Za-z0-9_.+-]+\.so(?:\.[0-9]+)*: cannot open shared object file',r'No matching distribution found for bpy[^\s]*',r'No space left on device',r'Unexpected eyewear transform',r'Imported eyewear material not found',r'USD import failed']:
        m=re.search(pattern,s)
        if m: print('\n'+f.stem+': '+m.group())
PY
# Separate index and commit object: the checked-out branch stays unchanged.
export GIT_INDEX_FILE="$work/result.index"
git read-tree "$source_rev"
add_result() {
  local file="$1" path="$2" blob
  blob="$(git hash-object -w "$file")"
  git update-index --add --cacheinfo "100644,$blob,$path"
}
add_result "$report" art-workbench/studio-status.md
for name in before-front before-three-quarter after-front after-three-quarter; do
  if [[ -s "$work/renders/$name.png" ]]; then
    add_result "$work/renders/$name.png" "art-workbench/studio/$name.png"
  fi
done
tree="$(git write-tree)"
commit="$(git -c user.name='MiniStreetCity Studio' -c user.email='ministreetcity-workbench@users.noreply.github.com' commit-tree "$tree" -p "$source_rev" -m 'Character studio result [skip ci]')"
unset GIT_INDEX_FILE
branch="character-studio-results/$(date -u +%Y%m%d-%H%M%S)-${commit:0:8}"
git push origin "$commit:refs/heads/$branch" || { echo "Results retained locally at $work; push failed"; exit 1; }
cat "$report"
printf '\nPublished to %s\n' "$branch"
