#!/bin/bash
# v_run.sh <file.zbr> -- run a Zebra program through the V ROUTE the way `zebra <file.zbr>`
# runs it through Zig: emit, build, run, and print what the program printed. It exists so
# output_sweep can compare the V route against the SAME stored baseline the Zig route is
# gated on (`output_sweep.sh --mode v`; docs/design/zig_sunset.md F2). The baseline was
# recorded from the Zig route, so no Zig run is needed to judge V.
#
# Why a wrapper and not the compiler: the V route only EMITS today (main.zbr's vTarget
# writes a .v and exits); F9 of the sunset plan is the compiler learning to build and run.
# When it does, output_sweep's v mode should call the compiler directly and this goes.
#
# Output contract (what output_sweep captures and compares):
#   - the program's stdout+stderr, stdin closed, cwd unchanged (as the Zig run path), and
#     the program's exit code;
#   - or ONE token line naming why nothing ran, never an empty capture (an empty capture
#     would read as "printed nothing"):
#       <<V-REFUSED: first refused construct>>   the emitter refused the program
#       <<V-EMITFAIL: first error line>>         the emitter wrote no .v and refused nothing
#       <<V-CFAIL: first error line>>            V (or its C compiler) did not build it
#     and exit 97, so a census can count each kind.
#
# Environment: ZEBRA (default: this checkout's zig-out/bin/zebra[.exe]), V (default: `v` on
# PATH), V_GC (default boehm, the route's default since 2026-11-09), V_CC (optional: passed
# as -cc). The V and C compilers used are printed by output_sweep's v mode, not here.
set -u
zbr=${1:?usage: tools/v_run.sh <file.zbr>}
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
source "$REPO/tools/zig_toolchain.sh"   # the pinned zig + the checkout's TEMP (hazard_lint H14); the emit needs no zig, the pin keeps the tree's rules
ZEBRA=${ZEBRA:-$REPO/zig-out/bin/zebra.exe}
[ -x "$ZEBRA" ] || [ ! -x "${ZEBRA%.exe}" ] || ZEBRA="${ZEBRA%.exe}"
V=${V:-v}
V_GC=${V_GC:-boehm}
export V_MACOS_V3_NO_FALLBACK=1   # never let a V retry with a cached older compiler (v_check.sh)

d=$(mktemp -d "${TMPDIR:-/tmp}/zbr-vrun.XXXXXX") || { echo "<<V-EMITFAIL: mktemp failed>>"; exit 97; }
cleanup() { case "$d" in */zbr-vrun.*) rm -rf -- "$d" ;; esac; }
trap cleanup EXIT

"$ZEBRA" --target v --output-dir "$d" "$zbr" > "$d/emit.txt" 2>&1
vfile=$(ls "$d"/*.v 2>/dev/null | head -1)
if [ -z "$vfile" ]; then
    first=$(awk '/construct\(s\) the subset does not spell:$/ { on = 1; next } on && /^    / { sub(/^ +/, ""); print; exit }' "$d/emit.txt")
    if [ -n "$first" ]; then echo "<<V-REFUSED: ${first:0:160}>>"
    else echo "<<V-EMITFAIL: $(grep -m1 -iE 'error|refus' "$d/emit.txt" | cut -c1-160)>>"; fi
    exit 97
fi

# The compiler's own messages (a warning, an import-cycle note) are part of what the Zig run
# prints, before the program's output, so they are part of what the baseline holds. Forward
# the emit's, minus the route's report about itself ("zebra --target v: wrote ...", its
# two-space-indented counts and run line), which the Zig run has no counterpart of.
grep -vE '^zebra --target v: |^  ' "$d/emit.txt"

ccflag=(); [ -n "${V_CC:-}" ] && ccflag=(-cc "$V_CC")
exe="$d/prog"
if ! "$V" "${ccflag[@]}" -gc "$V_GC" -enable-globals -o "$exe" "$vfile" > "$d/build.txt" 2>&1; then
    echo "<<V-CFAIL: $(grep -m1 -iE 'error' "$d/build.txt" | cut -c1-160)>>"
    exit 97
fi
[ -x "$exe" ] || [ ! -x "$exe.exe" ] || exe="$exe.exe"
# The program runs under its OWN timeout: a timeout around this script kills bash, not a
# program that outlives it holding the caller's pipe (the October census hung that way).
timeout "${V_RUN_TIMEOUT:-60}" "$exe" < /dev/null 2>&1
