#!/usr/bin/env bash
# build-shaders.sh [DIR]: the shell's shaders compiled for Qt (*.frag and
# *.vert to *.frag.qsb and *.vert.qsb, beside them), each only when it's
# missing or older than its source. The .qsb files aren't in git
# (.gitignore); apply-config.sh runs this before it copies the shell.
#
#   DIR   default config/quickshell in this repo
set -uo pipefail

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
DIR=${1:-$REPO/config/quickshell}
QSB=$(command -v qsb || echo /usr/lib/qt6/bin/qsb)
if [[ ! -x $QSB ]]; then
    echo "build-shaders: needs qsb (sudo pacman -S qt6-shadertools)" >&2
    exit 1
fi

built=0 failed=0
while IFS= read -r -d '' src; do
    out="$src.qsb"
    [[ -f $out && $out -nt $src ]] && continue
    # --qt6: GLSL 100 es, 120, 150, HLSL 50, MSL 12 and SPIR-V, what Qt 6 wants
    if "$QSB" --qt6 -o "$out" "$src"; then
        built=$((built + 1))
    else
        echo "build-shaders: $src didn't compile" >&2
        failed=$((failed + 1))
    fi
done < <(find "$DIR" \( -name '*.frag' -o -name '*.vert' \) -type f -print0)

((built)) && echo "build-shaders: $built built"
exit $((failed > 0))
