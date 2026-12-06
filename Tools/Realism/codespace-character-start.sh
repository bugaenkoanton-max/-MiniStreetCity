#!/usr/bin/env bash
# Explicitly selected Codespace only. Report to its private workbench branch.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 1
if [[ "$(git branch --show-current)" != character-workbench || "${CODESPACES:-}" != true ]]; then
  echo "Run only in the character-workbench Codespace." >&2
  exit 1
fi
if ! git diff --cached --quiet; then
  echo "Refusing to run with unrelated staged changes." >&2
  exit 1
fi
export MSC_ART_HOME="${MSC_ART_HOME:-$HOME/.cache/ministreetcity-art}"
export MSC_USD_PYTHON=python3.11 MSC_BLENDER_PYTHON=python3.11 PIP_NO_CACHE_DIR=1
mkdir -p "$MSC_ART_HOME/logs" art-workbench
log="$MSC_ART_HOME/logs"
wb=Tools/Realism/character-workbench.sh
report=art-workbench/status.md
candidate=art-workbench/danya-candidate.usdz
{
  printf '# Character workbench status\n\n'
  printf 'UTC: %s\n\n' "$(date -u +%FT%TZ)"
  printf 'Input revision: %s\n\n' "$(git rev-parse HEAD)"
  printf 'Source Danya Git blob: %s\n\n' "$(git hash-object MiniStreetCity/danya.usdz)"
  printf '| Step | Result |\n|---|---|\n'
} > "$report"
run() {
  local name="$1"; shift
  if "$@" > "$log/$name.log" 2>&1; then
    printf '| %s | PASS |\n' "$name" >> "$report"
    return 0
  else
    local rc=$?
    printf '| %s | FAIL (exit %s) |\n' "$name" "$rc" >> "$report"
    echo "$name failed; local log: $log/$name.log" >&2
    return 1
  fi
}
usd_ok=0
fit_ok=0
blender_ok=0
if run openusd bash "$wb" setup; then
  usd_ok=1
  if run fit-danya bash "$wb" fit-danya; then
    path="$(sed -n 's/^Candidate only (not integrated): //p' "$log/fit-danya.log" | tail -n 1)"
    if [[ -n "$path" && "$path" == "$MSC_ART_HOME"/candidates/*/danya.usdz && -f "$path" ]]; then
      cp -- "$path" "$candidate" && fit_ok=1
    fi
  fi
fi
if run blender-system sudo bash -c 'apt-get update && apt-get install -y --no-install-recommends libgl1 libegl1 libx11-6 libxi6 libxrender1 libxxf86vm1 libxfixes3 libxkbcommon0 libsm6 libice6 libgomp1'; then
  if run blender bash "$wb" setup-blender; then blender_ok=1; fi
fi
if [[ "$fit_ok" == 1 ]]; then
  printf '\nCandidate SHA256: %s\n' "$(sha256sum "$candidate" | cut -d' ' -f1)" >> "$report"
  printf '\nCandidate is separate; the authored skeleton/animation samples and embedded resource bytes passed comparison. Visual approval and iOS/device checks are still pending.\n' >> "$report"
else
  printf '\nNo new validated candidate. Any older candidate is not a result of this run.\n' >> "$report"
fi
printf '\nNo game asset replacements. Raw logs stay in the private Codespace to avoid leaking credentials.\n' >> "$report"
git add -- "$report" || exit 1
if [[ "$fit_ok" == 1 ]]; then git add -- "$candidate" || exit 1; fi
if ! git diff --cached --quiet; then
  git -c user.name='MiniStreetCity Workbench' -c user.email='ministreetcity-workbench@users.noreply.github.com' commit -m 'Report character workbench verification [skip ci]' || exit 1
  git push origin HEAD:refs/heads/character-workbench || { echo "Result saved locally; GitHub push failed." >&2; exit 1; }
fi
cat "$report"
[[ "$usd_ok" == 1 && "$fit_ok" == 1 && "$blender_ok" == 1 ]]
