#!/usr/bin/env bash
set -euo pipefail
script=${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/capture-gameplay.sh}
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
awk '/^png_geometry\(\)/,/^for stage in "\$\{stages\[@\]\}"; do/' "$script" | sed '$d' > "$scratch/functions.sh"
source "$scratch/functions.sh"
python - "$scratch" <<'PY'
import struct, zlib
from pathlib import Path
import sys
r = Path(sys.argv[1])
for name,size in [('land',(120,80)),('portrait',(80,120)),('small',(40,40)),('wrong',(110,80))]:
    w,h=size
    def chunk(kind, payload):
        return struct.pack(">I",len(payload))+kind+payload+struct.pack(">I",zlib.crc32(kind+payload))
    signature=b"\x89PNG\r\n\x1a\n"
    header=chunk(b"IHDR",struct.pack(">IIBBBBB",w,h,8,2,0,0,0))
    pixels=chunk(b"IDAT",zlib.compress((b"\0"+bytes([34,85,135])*w)*h))
    (r/(name+".png")).write_bytes(signature+header+pixels+chunk(b"IEND",b""))
original=(r/'land.png').read_bytes()
(r/'text.png').write_text('This is not really a render artifact.')
(r/'empty.png').write_bytes(b'')
(r/'truncated.png').write_bytes(original[:-7])
(r/'corrupt.png').write_bytes(original[:53]+bytes([original[53] ^ 3])+original[54:])
(r/'trailing.png').write_bytes(original+b'extra')
PY
device=mock
xcrun() {
    [[ "$*" == "simctl io mock screenshot $scratch/out.png" ]] || return 55
    if [[ "$fixture" == missing ]]; then return 0; fi
    if [[ "$fixture" == io_error ]]; then return 7; fi
    cp "$scratch/$fixture.png" "$scratch/out.png"
}
rotate_count="$scratch/rotate-count"
sips() {
    if [[ "$1" == '-g' ]]; then return 0; fi
    echo rotate >> "$rotate_count"
    if [[ "$rotation" == fail ]]; then return 6; fi
    cp "$scratch/$rotation.png" "$scratch/out.png"
}
setcase() { fixture=$1; rotation=$2; rm -f "$rotate_count" "$scratch/out.png"; }
pass() { setcase "$1" "$2"; capture_png "$scratch/out.png"; echo "PASS $1/$2"; }
fail() { setcase "$1" "$2"; if capture_png "$scratch/out.png" 2>"$scratch/error"; then echo "Unexpected pass $1/$2"; exit 1; fi; echo "REJECT $1/$2"; }
pass land land
[[ ! -e "$rotate_count" ]]
pass portrait land
[[ "$(wc -l < "$rotate_count")" == 1 ]]
for fixture_test in text empty truncated corrupt trailing missing io_error small; do fail "$fixture_test" land; done
fail portrait portrait
fail portrait wrong
fail portrait corrupt
fail portrait fail
echo '14 screenshot validation outcomes passed'
