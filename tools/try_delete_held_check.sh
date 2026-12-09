#!/usr/bin/env bash
# try_delete_held_check.sh -- Dir.tryDeleteAll on a FILE THE SYSTEM WILL NOT REMOVE (GH-69).
# pins: GH-69 Dir.tryDeleteAll answers true only when nothing is left at the path
#
# tryDeleteAll's contract (BUG-513) is "true iff nothing is left at the path afterwards", so a
# caller can wait and retry on false. Given a FILE that cannot be removed, both routes said
# true while the file was still there: they decided "absent" by asking whether a DIRECTORY was
# there afterwards. No route-comparison check can see it (both routes agreed), and no fixture
# had a file that cannot be removed, so this check makes one:
#   Windows  a PowerShell process holds the file open without delete sharing;
#   elsewhere  the file's directory is made read-only (chmod 555).
#
# Legs, each run through tools/fixtures/gh69_try_delete_probe.zbr built once with --emit-exe:
#   1 CONTROL  an ordinary file: "said true left false" (the probe and the delete work).
#   2 HELD     the held file: "said false left true".
# The HELD leg proves its own holder: if the file is gone afterwards the holder did not hold,
# and the check REFUSES (exit 2) rather than report either verdict -- a holder that holds
# nothing makes every answer look right.
# V route: `V=<v.exe> bash tools/try_delete_held_check.sh --v` runs the same legs on the V
# route's emit (tools/v_run.sh's build line). Without --v, the Zig route only.
# CANNOT SEE: a symbolic link left at the path, a directory with a held file inside (the
# directory is still there, which both routes already report), any OS but the one it runs on.
set -u
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
source "$REPO/tools/zig_toolchain.sh"   # pinned zig + checkout TEMP (hazard_lint H14)
ZEBRA=${ZEBRA:-$REPO/zig-out/bin/zebra.exe}
[ -x "$ZEBRA" ] || [ ! -x "${ZEBRA%.exe}" ] || ZEBRA="${ZEBRA%.exe}"
ROUTE=zig; [ "${1:-}" = "--v" ] && ROUTE=v
PROBE="$REPO/tools/fixtures/gh69_try_delete_probe.zbr"

W=$(mktemp -d "${TMPDIR:-/tmp}/zbr-gh69.XXXXXX") || { echo "try-delete-held: REFUSING -- mktemp failed"; exit 2; }
holder_pid=""
cleanup() {
    [ -n "$holder_pid" ] && kill "$holder_pid" 2>/dev/null
    chmod -R u+w "$W" 2>/dev/null
    case "$W" in */zbr-gh69.*) rm -rf -- "$W" ;; esac
}
trap cleanup EXIT

# ---- build the probe once -------------------------------------------------------------
exe="$W/probe.exe"
if [ "$ROUTE" = v ]; then
    V=${V:?--v needs V=<path to v.exe>}
    "$ZEBRA" --target v --output-dir "$W/vemit" "$PROBE" > "$W/emit.txt" 2>&1
    vfile=$(ls "$W"/vemit/*.v 2>/dev/null | head -1)
    [ -n "$vfile" ] || { echo "try-delete-held: REFUSING -- the V route emitted nothing: $(tail -1 "$W/emit.txt")"; exit 2; }
    "$V" -gc boehm -enable-globals -o "$W/probe" "$vfile" > "$W/build.txt" 2>&1 \
        || { echo "try-delete-held: REFUSING -- V did not build the probe: $(grep -m1 -i error "$W/build.txt")"; exit 2; }
    [ -x "$W/probe.exe" ] || exe="$W/probe"
else
    "$ZEBRA" --emit-exe="$exe" "$PROBE" > "$W/build.txt" 2>&1 \
        || { echo "try-delete-held: REFUSING -- the probe did not build: $(grep -m1 -i error "$W/build.txt")"; exit 2; }
fi

fail=0
# ---- leg 1: CONTROL -------------------------------------------------------------------
mkdir -p "$W/free" && printf 'x' > "$W/free/f.txt"
got=$("$exe" "$W/free/f.txt" 2>&1)
if [ "$got" = "said true left false" ]; then echo "control: ok -- an ordinary file: $got"
else echo "try-delete-held: REFUSING -- the control printed '$got', not 'said true left false': the probe or the delete is broken, so the held leg would mean nothing"; exit 2; fi

# ---- leg 2: HELD ----------------------------------------------------------------------
mkdir -p "$W/held" && printf 'x' > "$W/held/f.txt"
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*)
    wf=$(cygpath -w "$W/held/f.txt"); ready="$W/held.ready"; wready=$(cygpath -w "$ready")
    powershell -NoProfile -NonInteractive -Command "\$h=[IO.File]::Open('$wf','Open','Read','Read'); Set-Content -Path '$wready' -Value up; Start-Sleep -Seconds 60; \$h.Close()" > /dev/null 2>&1 &
    holder_pid=$!
    for _ in $(seq 1 60); do [ -f "$ready" ] && break; sleep 0.5; done
    [ -f "$ready" ] || { echo "try-delete-held: REFUSING -- the PowerShell holder never reported it had the file open"; exit 2; }
    how="held open by another process without delete sharing" ;;
  *)
    chmod 555 "$W/held"
    how="in a read-only directory" ;;
esac
got=$("$exe" "$W/held/f.txt" 2>&1)
if [ ! -e "$W/held/f.txt" ]; then
    echo "try-delete-held: REFUSING -- the file $how was removed anyway, so this machine's holder holds nothing ($ROUTE route printed '$got')"; exit 2
fi
if [ "$got" = "said false left true" ]; then echo "held: ok -- a file $how: $got"
else echo "held: FAILED -- a file $how: the $ROUTE route printed '$got'; tryDeleteAll must answer false while the file is still there (GH-69)"; fail=1; fi

[ "$fail" = 0 ] && echo "try-delete-held: 2/2 ($ROUTE route)" || echo "try-delete-held: FAILED ($ROUTE route)"
exit "$fail"
