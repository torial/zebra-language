#!/usr/bin/env bash
# release_mode_check.sh — THE ONLY GATE THAT BUILDS WITH `--release`.
# pins: BUG-468 the stack-overflow legs -- a --release program must print "Stack overflow" in both runtime shapes.
# pins: BUG-667 the overflow leg -- + - * neg += byte / % must trap in --release, not carry on.
# pins: BUG-668 the nil leg -- `s!` on nil must trap in --release, not read garbage.
#
# WHY THIS EXISTS
# ---------------
# Every other gate in this repo builds in Debug. `zebra --release` is what users actually
# ship, and until 2026-08-03 it produced an **unoptimised binary** (BUG-228): the flag
# switched the backend to LLVM — a visible change, 20 MB to 2 MB — while the branch that
# emits the executable never passed an optimize flag, so Zig defaulted to Debug. Anyone
# shipping with the flag shipped Debug believing otherwise, which is the flag's whole
# purpose. Nineteen green gates could not see it, because none of them used the flag.
#
# WHAT IT ASSERTS
#   1. a `--release` build RUNS and prints the right answer  (optimisation must not change
#      behaviour — this is the half that matters most)
#   2. the release binary is materially SMALLER than the same program built without it
#
# THE SIZE ASSERTION IS SELF-CALIBRATING, and that is deliberate. It compares the two
# binaries built HERE, rather than checking against a recorded number. A hardcoded size
# rots on the next Zig release and then either fails for no reason or, worse, passes for
# no reason. What it really tests is "did the optimize flag reach zig at all" — and the
# regression it exists to catch, the flag silently going missing again, makes the two
# builds identical in size. Observed 2026-08-03: 813 KB release vs 1872 KB debug.
#
# Uses a 25% margin rather than an exact figure: enough that a lost `-O` flag cannot hide,
# loose enough to survive ordinary codegen drift.
#
# Not in the QUICK tier: it runs a full LLVM build. FULL tier / pre-release.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$SCRIPT_DIR/.." && pwd)"
source "$REPO/tools/zig_toolchain.sh"   # the PINNED zig (.zig-version), not the shared ~/.zvm/bin default
ZEBRA="$REPO/zig-out/bin/zebra.exe"
# Linux/macOS build `zebra`, not `zebra.exe` (CI quick-linux, 2026-09-26): use it when the .exe is absent.
[ -x "$ZEBRA" ] || [ ! -x "${ZEBRA%.exe}" ] || ZEBRA="${ZEBRA%.exe}"

# A PRIVATE temp dir for every compile this gate runs (BUG-513). A plain `zebra x.zbr`
# writes `<TEMP>/x.zig` and the shared `<TEMP>/zebra_rt.zig`, so any other zebra running on
# the machine at the same time -- another tier, another session's regen -- could rewrite
# them mid-build. That is the shape of this gate's two non-reproducing reds (2026-09-18,
# 2026-10-01, the second while an engine regen ran beside it); CLAUDE.md said a second one
# should make the path unique before anything else.
_PRIV="$(mktemp -d)"
trap 'rm -rf "$_PRIV"' EXIT
if command -v cygpath >/dev/null 2>&1; then export TMP="$(cygpath -w "$_PRIV")"; else export TMP="$_PRIV"; fi
export TEMP="$TMP"
export TMPDIR="$_PRIV"
WORK="${TMP:-/tmp}"
command -v cygpath >/dev/null 2>&1 && WORK="$(cygpath -u "${TMP:-/tmp}")"
WORK="$WORK/zbr-relcheck"
rm -rf "$WORK"; mkdir -p "$WORK"

fail=0
say() { printf '  %-6s %s\n' "$1" "$2"; }

if [[ ! -x "$ZEBRA" ]]; then
    echo "REFUSING TO REPORT: $ZEBRA not built. A clean result would mean only that." >&2
    exit 2
fi

cat > "$WORK/rel.zbr" <<'EOF'
def main()
    var total = 0
    for i in 0:1000
        total = total + i
    print("sum=" + total.toString())
EOF

# ---- 1. behaviour: a release build must still be CORRECT -----------------------------
out="$(cd "$WORK" && timeout 600 "$ZEBRA" --keep-temp --release rel.zbr 2>&1)"
rc=$?
if [[ $rc -ne 0 ]]; then
    say FAIL "--release build did not complete (rc=$rc)"
    echo "$out" | tail -8 | sed 's/^/        /'
    fail=$((fail + 1))
elif ! grep -qF -- "sum=499500" <<<"$out"; then
    say FAIL "--release build ran but printed the wrong answer"
    echo "$out" | tail -8 | sed 's/^/        /'
    fail=$((fail + 1))
else
    say ok "--release builds and prints the correct result"
fi

# ---- 2. the optimize flag actually reached zig ----------------------------------------
#
# A SKIPPED SIZE CHECK IS A FAILURE, NOT A PASS. The first version of this gate could not
# locate either binary and printed "all checks pass" with its only real assertion never
# having run -- the exact vacuous-instrument shape the rest of this directory exists to
# prevent. If the artifacts cannot be found, this gate does not know anything and must say
# so.
#
# The executables land in the compiler's TEMP dir (TMP/TEMP on Windows), NOT in the cwd:
# `zebra --release x.zbr` writes `<temp>/x.zig.run.exe`. Deliberately NOT using
# --output-dir, because that is a DIFFERENT emit branch (see runtime_module_check) and the
# branch under test here is the plain one a user invokes.
#
# `--keep-temp` IS passed, and it has to be: since BUG-244 the compiler REMOVES its scratch
# build after a clean run, so this gate would find nothing and correctly report that it
# knows nothing about the optimize flag. Before that fix it was silently relying on a
# 20 MB-per-run leak to leave its evidence lying around. Asking for what it needs is the
# honest version of the same dependency, and it keeps the branch under test the plain one.
# BUG-513: each run builds in its OWN scratch directory and, under --keep-temp, NAMES it
# ("note: the scratch build is kept in DIR"). The binaries are found there -- asked of the
# compiler, never guessed -- and both directories are removed at the end.
kept_dir() { sed -n 's/^note: the scratch build is kept in //p' | tail -1 | tr -d '\r'; }
rel_dir="$(printf '%s\n' "$out" | kept_dir)"
dbg_out="$(cd "$WORK" && timeout 600 "$ZEBRA" --keep-temp rel.zbr 2>&1)"
dbg_dir="$(printf '%s\n' "$dbg_out" | kept_dir)"
if command -v cygpath >/dev/null 2>&1; then
    [ -n "$rel_dir" ] && rel_dir="$(cygpath -u "$rel_dir")"
    [ -n "$dbg_dir" ] && dbg_dir="$(cygpath -u "$dbg_dir")"
fi
rel_exe="$rel_dir/rel.zig.run.exe"
dbg_exe="$dbg_dir/rel.zig.fast.exe"
# (a run that names no directory leaves rel_exe/dbg_exe pointing nowhere, and the existing
# "cannot find the binary" checks below fail loudly; the private TMP's trap removes both)

if [[ ! -f "$rel_exe" ]]; then
    say FAIL "cannot find the --release binary at $rel_exe — the size check could not run, so this gate knows NOTHING about the optimize flag"
    fail=$((fail + 1))
elif [[ ! -f "$dbg_exe" ]]; then
    say FAIL "cannot find the non-release binary at $dbg_exe — nothing to compare against"
    fail=$((fail + 1))
else
    rs=$(stat -c %s "$rel_exe"); ds=$(stat -c %s "$dbg_exe")
    if [[ "$ds" -le 0 ]]; then
        say FAIL "reference build reported size 0 — the comparison cannot be trusted"
        fail=$((fail + 1))
    elif [[ $(( rs * 100 / ds )) -gt 75 ]]; then
        say FAIL "release binary is $((rs/1024)) KB vs $((ds/1024)) KB unoptimised — the -O flag looks LOST (BUG-228)"
        fail=$((fail + 1))
    else
        say ok "release binary $((rs/1024)) KB vs $((ds/1024)) KB unoptimised — optimize flag is reaching zig"
    fi
fi

# ── BUG-313: indexing must REFUSE out of range, in a --release build ─────────────────────
# This is the only gate that passes --release, and it is the only place this can be tested:
# `.at()` lowered to raw slice indexing, which Zig checks in Debug and ReleaseSafe and NOT
# in ReleaseFast. So the defect was INVISIBLE to every other gate in every tier -- they all
# build Debug -- and a shipped build read out of bounds, invented a value, and carried on.
#
# TWO DOORS, and a fix that closes one leaves the other open: an index past the end, and a
# NEGATIVE index wrapping through the @intCast that converts Zebra's int to usize.
#
# CLASSIFIED ON THE PANIC TEXT, never on exit code alone -- a build failure also exits
# non-zero, and scoring that as "the check fired" would make a broken compiler look like a
# working guard (the same argument contract_mode_check makes for its sentinel).
_idx_probe() {   # $1 = label, $2 = zebra source
    local out
    out="$("$ZEBRA" --release "$2" 2>&1)"
    if grep -q "index out of range" <<<"$out"; then
        say ok "$1 refused in --release"
    else
        say FAIL "$1 was NOT refused in --release -- an out-of-range read returned a fabricated value"
        printf '%s\n' "$out" | tail -3 | sed 's/^/      /'
        fail=$((fail + 1))
    fi
}

_idx_dir="$(mktemp -d)"
cat > "$_idx_dir/past_end.zbr" <<'ZBR'
def main()
    var xs = List(int)()
    xs.add(10)
    xs.add(20)
    var i = xs.len          # 2 -- one past the last valid index, computed at RUNTIME
    var v = xs.at(i)
    print("SURVIVED past-the-end: ${v}")
ZBR
cat > "$_idx_dir/negative.zbr" <<'ZBR'
def main()
    var xs = List(int)()
    xs.add(10)
    xs.add(20)
    var i = xs.len - 3      # -1 -- a Python reflex; here it wraps through the @intCast
    var v = xs.at(i)
    print("SURVIVED negative: ${v}")
ZBR
cat > "$_idx_dir/in_range.zbr" <<'ZBR'
def main()
    var xs = List(int)()
    xs.add(10)
    xs.add(20)
    print("in-range ok: ${xs.at(1)}")
ZBR

_idx_probe "index past the end" "$_idx_dir/past_end.zbr"
_idx_probe "negative index"     "$_idx_dir/negative.zbr"

# CONTROL. Without it, a compiler that refused EVERY index would pass both probes above --
# "it panics" is not the same claim as "it panics when it should".
if "$ZEBRA" --release "$_idx_dir/in_range.zbr" 2>&1 | grep -q "in-range ok: 20"; then
    say ok "in-range indexing still works in --release"
else
    say FAIL "in-range indexing BROKE in --release -- the check is refusing valid reads"
    fail=$((fail + 1))
fi

# ── BUG-534: a checked integer conversion must TRAP in --release too ───────────────────────
# `n.toUint8()` / `u.toInt()`... go through the runtime's _zbr_int_to (std.math.cast) and
# never @intCast, whose out-of-range case is a panic in Debug and UNDEFINED in ReleaseFast --
# so a shipped build would hand C a silently wrong length. Same classification: the panic
# TEXT, plus a control that an in-range conversion still converts.
cat > "$_idx_dir/conv_out.zbr" <<'ZBR'
def main()
    var n = 300
    var b = n.toUint8()
    print("SURVIVED conversion: ${b}")
ZBR
cat > "$_idx_dir/conv_in.zbr" <<'ZBR'
def main()
    var n = 255
    print("conversion ok: ${n.toUint8()}")
ZBR
_conv_out="$("$ZEBRA" --release "$_idx_dir/conv_out.zbr" 2>&1)"
if grep -q "integer conversion out of range: 300 does not fit" <<<"$_conv_out"; then
    say ok "out-of-range conversion refused in --release"
else
    say FAIL "out-of-range conversion was NOT refused in --release -- it fabricated a value"
    printf '%s
' "$_conv_out" | tail -3 | sed 's/^/      /'
    fail=$((fail + 1))
fi
if "$ZEBRA" --release "$_idx_dir/conv_in.zbr" 2>&1 | grep -q "conversion ok: 255"; then
    say ok "in-range conversion still converts in --release"
else
    say FAIL "in-range conversion BROKE in --release"
    fail=$((fail + 1))
fi

# ── BUG-667 / BUG-668: overflow and a nil unwrap must TRAP in --release too ───────────────
# ReleaseFast makes both undefined behaviour: `x + 1` past the maximum printed the maximum,
# a nil `s!` read garbage and carried on, exit 0. Every emitted function now opens with
# `@setRuntimeSafety(true)`, so Zig's own checks run in Zebra's code under a ReleaseFast
# build. ONE release build (an LLVM build per probe would add minutes to the tier), run once
# per probe: the operation is the program's argument, and every operand comes from the
# argument count, so nothing folds at compile time. Classified on the panic TEXT and on the
# SURVIVED line never appearing; the `ok` run is the control that valid arithmetic, a
# byte, a division and a present optional still work.
cat > "$_idx_dir/ov.zbr" <<'ZBR'
def main()
    var a = sys.args()
    if a.count() < 2
        print("ov ready")
        return
    var op: str = a.at(1)
    var n: int = a.count() - 1
    var big: int = 9223372036854775806 + n
    var low: int = 0 - big - n
    var b: byte = n.toUint8()
    var zf: float = (n - 1).toFloat()
    var s: str? = nil
    if a.count() > 5
        s = "x"
    if op == "add"
        print("SURVIVED add: ${big + n}")
    else if op == "sub"
        print("SURVIVED sub: ${low - n}")
    else if op == "mul"
        print("SURVIVED mul: ${big * (n + 1)}")
    else if op == "neg"
        print("SURVIVED neg: ${-low}")
    else if op == "pluseq"
        big += n
        print("SURVIVED +=: ${big}")
    else if op == "byte"
        var c: byte = b - 2
        print("SURVIVED byte sub: ${c}")
    else if op == "div"
        print("SURVIVED min/-1: ${low / (0 - n)}")
    else if op == "mod"
        print("SURVIVED min%-1: ${low % (0 - n)}")
    else if op == "nan"
        print("SURVIVED nan toInt: ${(zf / zf).toInt()}")
    else if op == "lane"
        var w: u8x16 = u8x16.splat(299 + n)
        print("SURVIVED lane: ${w.max_element()}")
    else if op == "lanef"
        var g: i32x4 = i32x4.cast(f32x4.splat(3000000000.0 + zf))
        print("SURVIVED lane float: ${g.max_element()}")
    else if op == "vsum"
        var h: u8x16 = u8x16.splat(19 + n)
        print("SURVIVED vector sum: ${h.sum()}")
    else if op == "nil"
        var t: str = s!
        print("SURVIVED nil unwrap: ${t.len}")
    else
        var u: str? = "ok"
        var vs: u8x16 = u8x16.splat(14 + n)
        var vc: i32x4 = i32x4.cast(f32x4.splat(zf - 1.5))
        print("arith ok: ${big} ${low} ${b - n.toUint8()} ${big * 1} ${low / n} ${low % 7} ${u!} ${(zf + 2.5).toInt()} ${vs.sum()} ${vc.max_element()}")
ZBR
_ov_out="$(cd "$_idx_dir" && timeout 900 "$ZEBRA" --keep-temp --release ov.zbr 2>&1)"
_ov_dir="$(printf '%s\n' "$_ov_out" | kept_dir)"
command -v cygpath >/dev/null 2>&1 && [ -n "$_ov_dir" ] && _ov_dir="$(cygpath -u "$_ov_dir")"
_ov_exe="$_ov_dir/ov.zig.run.exe"
if [[ ! -f "$_ov_exe" ]] || ! grep -q "ov ready" <<<"$_ov_out"; then
    say FAIL "the overflow probe did not build in --release -- the overflow and nil legs could not run, so this gate knows NOTHING about them"
    printf '%s\n' "$_ov_out" | tail -4 | sed 's/^/      /'
    fail=$((fail + 1))
else
    _ov_fail=0
    for _op in add sub mul neg pluseq byte div mod nan lane lanef vsum nil; do
        _want="integer overflow"
        [ "$_op" = nil ] && _want="attempt to use null value"
        # GH-75: NaN.toInt() returned int min in Debug and 0 in --release, exit 0
        [ "$_op" = nan ] && _want="float conversion out of range: nan does not fit in int"
        # GH-81: a value into an integer SIMD lane, and a vector sum, were unchecked:
        # lanes of 44 for 300, int32's minimum for 3e9, and a byte-lane sum that wrapped
        [ "$_op" = lane ] && _want="integer conversion out of range: 300 does not fit in byte"
        [ "$_op" = lanef ] && _want="float conversion out of range: 3e9 does not fit in int32"
        [ "$_op" = vsum ] && _want="integer overflow: sum() is 320, which does not fit in byte"
        _r="$("$_ov_exe" "$_op" 2>&1)"
        if grep -q SURVIVED <<<"$_r" || ! grep -q "$_want" <<<"$_r"; then
            say FAIL "--release $_op did NOT trap -- it carried on: $(printf '%s' "$_r" | head -2 | tr '\n' ' ' | cut -c1-120)"
            _ov_fail=$((_ov_fail + 1))
        fi
    done
    fail=$((fail + _ov_fail))
    [ "$_ov_fail" = 0 ] && say ok "overflow (+ - * neg += byte / %), NaN.toInt(), SIMD lane conversions, a vector sum and a nil unwrap trap in --release"
    _r="$("$_ov_exe" ok 2>&1)"
    if grep -qF "arith ok: 9223372036854775807 -9223372036854775808 0 9223372036854775807 -9223372036854775808 -1 ok 2 240 -1" <<<"$_r"; then
        say ok "in-range arithmetic, a byte, a division, a float.toInt(), SIMD lanes and a present optional still right in --release"
    else
        say FAIL "the in-range control is WRONG in --release: $(printf '%s' "$_r" | head -2 | tr '\n' ' ' | cut -c1-140)"
        fail=$((fail + 1))
    fi
fi
[ -n "$_ov_dir" ] && rm -rf "$_ov_dir"
rm -rf "$_idx_dir"

# ── BUG-468: a --release binary must SAY it overflowed its stack ─────────────────────────
# ReleaseFast turns Zig's crash handler off, so a shipped program that recursed too deep
# died SILENTLY -- no message, a raw OS status -- while its Debug build printed "Stack
# overflow". The runtime now sets `std_options.enable_segfault_handler = true` (measured
# ~1% on a CPU-bound interpreter, +2 KB). Both runtime shapes, because they get the option
# from different places: the inline shape from the preamble in its root file, the module
# shape from a re-export in the root. Classified on the TEXT; the `start` sentinel proves
# the program ran (a build failure prints neither). Red-checked against rc4: silent.
# THE PROBE MUST NOT ALLOCATE (2026-10-03). It used a per-frame list (`pad`) to stop LLVM
# turning the recursion into a loop; under Zig 0.17 the frames got small enough that the
# HEAP ran out first and the program printed `panic: OOM` -- this leg went red on a probe
# that no longer overflowed its stack, while the handler was fine. A NON-associative step
# (`* 3 + n`, mod) defeats the accumulator transform without touching the heap. Red-checked
# again with the handler switched off in the preamble: silent, FAIL.
_so_dir="$(mktemp -d)"
cat > "$_so_dir/deep.zbr" <<'ZBR'
def down(n: int): int
    if n < 1
        return 0
    return (down(n - 1) * 3 + n) % 1000003

def main()
    print("start")
    print(down(100000000))
ZBR
for _so_shape in "" "--single-file"; do
    _so_out="$("$ZEBRA" --release $_so_shape "$_so_dir/deep.zbr" 2>&1)"
    if grep -q "^start" <<<"$_so_out" && grep -q "Stack overflow" <<<"$_so_out"; then
        say ok "stack overflow reported in --release ${_so_shape:-(module shape)}"
    else
        say FAIL "stack overflow NOT reported in --release ${_so_shape:-(module shape)} -- a shipped binary dies silently (BUG-468)"
        printf '%s\n' "$_so_out" | tail -3 | sed 's/^/      /'
        fail=$((fail + 1))
    fi
done
# CONTROL: the handler must not disturb a program that does not crash.
cat > "$_so_dir/shallow.zbr" <<'ZBR'
def down(n: int): int
    if n < 1
        return 0
    return down(n - 1) + 1

def main()
    print("depth ok: ${down(1000)}")
ZBR
if "$ZEBRA" --release "$_so_dir/shallow.zbr" 2>&1 | grep -q "depth ok: 1000"; then
    say ok "shallow recursion unaffected in --release"
else
    say FAIL "a NON-crashing --release program misbehaved with the crash handler installed"
    fail=$((fail + 1))
fi
rm -rf "$_so_dir"

# ── BUG-451: a GUI program's --release must reach ITS build too ──────────────────────────
# GUI programs do not go through `zig build-exe`: they are scaffolded into a small zig
# project and built with `zig build`, whose build.zig reads standardOptimizeOption. Nothing
# passed it one, so every `--release --gui-backend=...` binary was Debug -- the BUG-228
# shape again, in the one path this gate did not build. Same self-calibrating comparison as
# leg 2: two builds of one program, one with the flag. libui_ng backend (tui, which needed no
# native toolkit, was dropped with the Zig 0.17 move: zigzag has no 0.17 support).
# `-c --check-full` builds without launching the app (BUG-439).
_gui_dir="$(mktemp -d)"
_gui_build() {   # $1 = subdir, $2.. = extra flags; prints the app's size, or nothing
    mkdir -p "$_gui_dir/$1"
    (cd "$_gui_dir/$1" && timeout 900 "$ZEBRA" -c --check-full "${@:2}" --gui-backend=libui_ng \
        --output-dir . "$REPO/examples/counter.zbr" >build.log 2>&1)
    echo $? > "$_gui_dir/$1/build.rc"
    local app
    for app in "$_gui_dir/$1/counter_gui_libui_ng/zig-out/bin/app.exe" "$_gui_dir/$1/counter_gui_libui_ng/zig-out/bin/app"; do
        [[ -f "$app" ]] && { stat -c %s "$app"; return; }
    done
}
g_dbg="$(_gui_build dbg)"
g_rel="$(_gui_build rel --release)"
if [[ -z "$g_dbg" || -z "$g_rel" ]]; then
    say FAIL "GUI (libui_ng) build produced no app (debug='$g_dbg' release='$g_rel') -- the GUI size check could not run, so this gate knows NOTHING about GUI --release"
    # Name the build that FAILED and show ITS log (2026-10-15). This used to print the release
    # log whatever happened, so when the debug build was the one that failed -- three tiers in
    # two days, each green standalone -- the gate showed a successful compile and the failing
    # build's own account was deleted with $_gui_dir. Exit 124 is the 900 s timeout.
    for _which in dbg rel; do
        _app="$g_dbg"; [ "$_which" = rel ] && _app="$g_rel"
        [ -n "$_app" ] && continue
        _rc="$(cat "$_gui_dir/$_which/build.rc" 2>/dev/null || echo '?')"
        _why="exit $_rc"; [ "$_rc" = 124 ] && _why="TIMED OUT after 900 s (exit 124) -- a slow host, not a failed build; re-run alone"
        echo "        the $_which build: $_why; the end of its log:"
        tail -12 "$_gui_dir/$_which/build.log" 2>/dev/null | sed 's/^/          | /'
    done
    fail=$((fail + 1))
elif [[ $(( g_rel * 100 / g_dbg )) -gt 75 ]]; then
    say FAIL "GUI release app is $((g_rel/1024)) KB vs $((g_dbg/1024)) KB without --release -- the optimize flag does not reach the GUI build (BUG-451)"
    fail=$((fail + 1))
else
    say ok "GUI (libui_ng) release app $((g_rel/1024)) KB vs $((g_dbg/1024)) KB -- --release reaches the GUI build"
fi
rm -rf "$_gui_dir"


echo
if [[ $fail -eq 0 ]]; then
    echo "release-mode: all checks pass"
    exit 0
fi
echo "release-mode: $fail check(s) FAILED" >&2
exit 1
