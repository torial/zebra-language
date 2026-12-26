#!/usr/bin/env bash
# empty_path_check.sh -- THE EMPTY PATH NAMES NOTHING (GH-171).
# pins: GH-171 an empty path is no file, and a delete given one touches nothing
#
# On Windows, NT resolves an empty name against the working directory's handle, so the Zig
# route's queries answered for the working directory ("" existed, was a directory, had a
# time), and the deletes passed "" on to std. A program whose directory name came back empty
# must not have its working directory deleted. No fixture can hold this: a fixture that failed
# would delete the checkout it ran in.
#
# The probe (tools/fixtures/gh171_empty_path_probe.zbr) is built once with --emit-exe and
# started once per mode with its working directory in a FRESH scratch directory holding
# gh171_sentinel and sub/inner.txt. It refuses to run where there is no sentinel.
#   control    Dir.deleteAll("sub") must remove sub/ and keep the sentinel. Without it,
#              "everything survived" could mean the program never ran: REFUSES (exit 2).
#   query      exists / isDir / isFile / Dir.exists false, size -1, modtime nil.
#   5 deletes  File.delete, File.tryDelete, Dir.delete, Dir.deleteAll, Dir.tryDeleteAll: exit
#              0, both files survive, and the two try forms answer true (nothing is there).
# `--zebra <path>` runs another compiler (a red-check against an older one; run that compiler's
# own checkout's runtime, see BUG-543).
# V route: `V=<v.exe> bash tools/empty_path_check.sh --v`.
# CANNOT SEE: calls that create, list, rename or open, or any OS but the one it runs on.
set -u
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
source "$REPO/tools/zig_toolchain.sh"   # pinned zig + checkout TEMP (hazard_lint H14)
ZEBRA=${ZEBRA:-$REPO/zig-out/bin/zebra.exe}
ROUTE=zig
while [ $# -gt 0 ]; do
    case "$1" in
        --v) ROUTE=v; shift ;;
        --zebra) ZEBRA=${2:?--zebra needs a path}; shift 2 ;;
        *) echo "empty-path: REFUSING -- unknown argument '$1'"; exit 2 ;;
    esac
done
[ -x "$ZEBRA" ] || [ ! -x "${ZEBRA%.exe}" ] || ZEBRA="${ZEBRA%.exe}"
PROBE="$REPO/tools/fixtures/gh171_empty_path_probe.zbr"

W=$(mktemp -d "${TMPDIR:-/tmp}/zbr-gh171.XXXXXX") || { echo "empty-path: REFUSING -- mktemp failed"; exit 2; }
cleanup() { case "$W" in */zbr-gh171.*) rm -rf -- "$W" ;; esac; }
trap cleanup EXIT

# ---- build the probe once -------------------------------------------------------------
exe="$W/probe.exe"
if [ "$ROUTE" = v ]; then
    V=${V:?--v needs V=<path to v.exe>}
    "$ZEBRA" --target v --output-dir "$W/vemit" "$PROBE" > "$W/emit.txt" 2>&1
    vfile=$(ls "$W"/vemit/*.v 2>/dev/null | head -1)
    [ -n "$vfile" ] || { echo "empty-path: REFUSING -- the V route emitted nothing: $(tail -1 "$W/emit.txt")"; exit 2; }
    "$V" -gc boehm -enable-globals -o "$W/probe" "$vfile" > "$W/build.txt" 2>&1 \
        || { echo "empty-path: REFUSING -- V did not build the probe: $(grep -m1 -i error "$W/build.txt")"; exit 2; }
    [ -x "$W/probe.exe" ] || exe="$W/probe"
else
    "$ZEBRA" --emit-exe="$exe" "$PROBE" > "$W/build.txt" 2>&1 \
        || { echo "empty-path: REFUSING -- the probe did not build: $(grep -m1 -i error "$W/build.txt")"; exit 2; }
fi

# One mode in a fresh directory. Sets OUT, RC, and KEPT = what survived.
one() {
    local d="$W/run-$1"
    mkdir -p "$d/sub" && printf x > "$d/gh171_sentinel" && printf x > "$d/sub/inner.txt" \
        || { echo "empty-path: REFUSING -- could not make $d"; exit 2; }
    RC=0; OUT=$(cd "$d" && timeout 60 "$exe" "$1" 2>&1) || RC=$?
    KEPT=""
    [ -e "$d/gh171_sentinel" ] && KEPT="sentinel"
    [ -e "$d/sub/inner.txt" ] && KEPT="$KEPT sub"
}

one control
if [ "$RC" != 0 ] || [ "$KEPT" != "sentinel" ]; then
    echo "empty-path: REFUSING -- the control (Dir.deleteAll(\"sub\")) exited $RC, printed '$OUT', kept '$KEPT'; expected exit 0 with only the sentinel kept"; exit 2
fi
echo "control: ok -- Dir.deleteAll(\"sub\") removed sub/ and nothing else"

pass=0; fail=0
want_query="exists=false isDir=false isFile=false size=-1 modtime=nil dirExists=false"
check() {   # mode, expected output
    one "$1"
    if [ "$RC" = 0 ] && [ "$OUT" = "$2" ] && [ "$KEPT" = "sentinel sub" ]; then
        echo "$1: ok -- $OUT"; pass=$((pass + 1))
    else
        echo "$1: FAILED -- exit $RC, printed '$(head -c 300 <<<"$OUT")', survived: '${KEPT:-NOTHING}' (want exit 0, '$2', 'sentinel sub')"; fail=$((fail + 1))
    fi
}
check query         "$want_query"
check file-delete   "returned"
check file-try      "said true"
check dir-delete    "returned"
check dir-deleteall "returned"
check dir-try       "said true"

[ $((pass + fail)) = 6 ] || { echo "empty-path: REFUSING -- ran $((pass + fail)) of 6 legs"; exit 2; }
if [ "$fail" = 0 ]; then echo "empty-path: 6/6 ($ROUTE route)"; else echo "empty-path: FAILED $fail of 6 ($ROUTE route)"; exit 1; fi
