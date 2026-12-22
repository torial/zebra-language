#!/usr/bin/env bash
# edgegen.sh -- run tools/edgegen.zbr (find the inputs that make a Zebra function fail).
#
#   bash tools/edgegen.sh FILE.zbr [--only FN] [--cap N] [--timeout S] [--tests OUT.zbr]
#   bash tools/edgegen.sh FILE.zbr --vs-v /c/Projects/v-c4dee97/v.exe [--vs-v-cc CLANG]   (V-vs-Zig)
#   bash tools/edgegen.sh --selftest
#
# The tool is a Zebra program; this wrapper exists for two things it cannot do itself:
#   - pin zig (hazard_lint H14): the harnesses it builds go through the compiler, which
#     runs whatever zig is first on PATH unless tools/zig_toolchain.sh put the pin there;
#   - build it ONCE: the binary is kept in $ZBR_TMP/edgegen-tool and rebuilt only when
#     tools/edgegen.zbr or the compiler is newer than it.
# ZEBRA_COMPILER tells the tool which compiler builds the harness and where the checkout
# (and so its control fixture) is.
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$REPO/tools/zig_toolchain.sh"

ZEBRA="$REPO/zig-out/bin/zebra.exe"
[ -f "$ZEBRA" ] || ZEBRA="$REPO/zig-out/bin/zebra"
if [ ! -f "$ZEBRA" ]; then
    echo "edgegen: no compiler at $REPO/zig-out/bin; build it first (bash tools/rebuild.sh --no-regen)" >&2
    exit 2
fi

TOOLDIR="$ZBR_TMP/edgegen-tool"
mkdir -p "$TOOLDIR"
EXE="$TOOLDIR/edgegen.exe"
[ "$(uname -o 2>/dev/null)" = "Msys" ] || EXE="$TOOLDIR/edgegen"
if [ ! -f "$EXE" ] || [ "$REPO/tools/edgegen.zbr" -nt "$EXE" ] || [ "$ZEBRA" -nt "$EXE" ]; then
    rc=0
    "$ZEBRA" --emit-exe="$EXE" "$REPO/tools/edgegen.zbr" > "$TOOLDIR/build.log" 2>&1 || rc=$?
    if [ "$rc" != 0 ] || [ ! -f "$EXE" ]; then
        echo "edgegen: tools/edgegen.zbr did not build (rc=$rc); log: $TOOLDIR/build.log" >&2
        tail -15 "$TOOLDIR/build.log" >&2
        exit 2
    fi
fi
ZEBRA_COMPILER="$ZEBRA" exec "$EXE" "$@"
