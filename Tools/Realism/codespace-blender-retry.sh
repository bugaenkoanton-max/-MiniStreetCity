#!/usr/bin/env bash
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 1
[[ "$(git branch --show-current)" == character-workbench && "${CODESPACES:-}" == true ]] || exit 1
git diff --cached --quiet || { echo 'Unrelated staged files; refusing commit'; exit 1; }
export MSC_ART_HOME="${MSC_ART_HOME:-$HOME/.cache/ministreetcity-art}" MSC_BLENDER_PYTHON=python3.11 PIP_NO_CACHE_DIR=1
mkdir -p "$MSC_ART_HOME/logs" art-workbench
log="$MSC_ART_HOME/logs/blender-retry.log"
report=art-workbench/blender-status.md
if bash Tools/Realism/character-workbench.sh setup-blender >"$log" 2>&1; then
  result=PASS
else
  result=FAIL
fi
{
  printf '# Blender retry\n\nUTC: %s\n\nResult: %s\n\n' "$(date -u +%FT%TZ)" "$result"
  if [[ "$result" == PASS ]]; then
    "$MSC_ART_HOME/blender/bin/python" -c 'import bpy; print("Blender:",bpy.app.version_string)'
  else
    printf 'Local diagnostic (known error classes only):\n\n'
    python3 - "$log" <<'PY'
import re,sys
s=open(sys.argv[1]).read()
for label,pattern in [('Missing shared library',r'([A-Za-z0-9_.+-]+\.so(?:\.[0-9]+)*): cannot open shared object file'),('Package unavailable',r'No matching distribution found for (bpy[^\s]*)'),('Disk full',r'No space left on device'),('Network retry',r'(?:Connection timed out|Temporary failure in name resolution)'),('Out of memory',r'(?:MemoryError|Killed)')]:
    m=re.search(pattern,s)
    if m: print(label+': '+m.group(0))
PY
    printf '\nFull log remains in Codespace.\n'
  fi
  printf '\nNo game asset replacements; no iOS build.\n'
} >"$report"
git add -- "$report" && git -c user.name='MiniStreetCity Workbench' -c user.email='ministreetcity-workbench@users.noreply.github.com' commit -m 'Report Blender retry [skip ci]' && git push origin HEAD:refs/heads/character-workbench || exit 1
cat "$report"
[[ "$result" == PASS ]]
