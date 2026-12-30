#!/usr/bin/env bash
# pins: GH-167 `zebra build` refuses a target's platform(...) / option(...) by name and builds nothing (they were recorded and silently not applied)
# pins: GH-122 a `use`d C source on --module-path compiles and links; the refusal names what was searched where
# pins: GH-121 a space-form flag before the subcommand (`zebra --module-path DIR test F`) still selects the subcommand; its value is not positional
# pins: GH-120 `zebra test` with no test to run (none in the file, or a filter selecting none) is refused before building, never a zig error
# pins: GH-119 `zebra test --target v` writes the test runner, not the program's main (it emitted main, so a failing test exited 0; refused by name from 2026-12-21 until the runner existed)
# pins: BUG-724 a ZEBRA_ZIG that does not exist is refused naming the variable (and Git Bash's /c/... spelling on Windows)
# pins: BUG-706 the run mode passes the program's exit code through (fast and LLVM paths); a zig refusal stays 1
# pins: BUG-720 `zebra build` builds a SQLite program that runs alone, through --emit-exe (the run path's link step); --release reaches the targets
# pins: BUG-671 a front-end refusal (post-emit, or raised by a later dep) leaves no .zig in --output-dir; a zig failure keeps its .zig
# pins: BUG-653 `zebra diagnostics` (the LSP's view) knows a `use`d module's types; a real mismatch through one is still reported
# pins: BUG-543 the runtime is found from the binary (its checkout, then beside it), not from the cwd
# pins: BUG-815 a zebra with no runtime anywhere refuses naming the file and where it looked, never a panic
# pins: BUG-824 a source under a directory whose name contains `.zbr` emits <stem>.zig and runs
# pins: BUG-547 --source-root makes emitted source paths machine-independent (two cwds, one output)
# pins: BUG-516 a --module-path dep that is not emitted is named in a note, silent under --library-mode
# pins: BUG-321 --help/-h/--version stream and exit code are asserted here, plus the
#       asymmetry (usage for a BAD invocation stays on stderr, non-zero). A CLI bug
#       has no test/*.zbr to be a fixture -- the subject is the compiler AS A COMMAND.
# pins: BUG-323 an unrecognized flag is refused BY NAME with the usage attached, and a
#       VALID flag still works -- both directions, since "refuses unknown flags" is
#       satisfied trivially by a build that refuses everything.
# pins: BUG-327 a build that calls b.run() succeeds and produces the named binary, and
#       running the build FILE directly refuses by name rather than HANGING (exit 124
#       would mean layer 2's infinite self-invocation had returned).
# pins: BUG-429 a GUI scaffold's build.zig forwards the run step's `--` arguments (the
#       GUI run path dropped them; zebra-ide opened with no files).
# pins: BUG-322 `zebra repl` and `zebra build` are exercised from a directory OUTSIDE
#       the repo, which is the only place that bug was ever visible.
# pins: BUG-747 the run path and --emit-exe are compared by BUILD ROUTE (tools/pe_route.py on
#       Windows), not bytes: zig's self-hosted backend is not byte-reproducible.
# THE CLI-SURFACE GATE — the only gate that exercises the compiler AS A COMMAND.
#
#   bash tools/cli_check.sh
#
# WHY IT EXISTS. Every other gate asks what the compiler DOES WITH A PROGRAM: does it
# emit, does the emit compile, does the program print the right thing. Nothing asked what
# the compiler does when a PERSON types something at it. That gap is not hypothetical --
# four bugs were found in it on 2026-08-30/09-01, and one of them (BUG-327) had a hard
# compile error sitting inside `zebra build` through 37 green gates.
#
# The gap is structural, not an oversight: the compiler's argument handling is not part of
# compiling the compiler, so the whole self-hosting self-check region never touches it.
# See wiki/pages/concepts/concept_self-verification-blind-spot.md.
#
# IT RUNS FROM A SCRATCH DIRECTORY OUTSIDE THE REPO, AND THAT IS THE POINT.
# BUG-322 was four delegations resolving "zig-out/bin/zebra-bootstrap.exe" RELATIVE TO THE
# CWD, so `zebra repl` and `zebra build` crashed for every user while working perfectly
# from the repo root. A CLI suite run from the repo root would have passed on the day that
# bug shipped. Every leg here runs in $W, which is not inside the repo.
#
# EVERY LEG HAS A TIMEOUT. BUG-327's second layer turns `zebra build` into an infinite
# loop; without a timeout this gate would HANG rather than fail, which is strictly worse.
#
# KNOWN-BROKEN BEHAVIOUR IS PINNED, NOT SKIPPED (the @boundary-pending idiom): a pin
# asserts today's WRONG answer, prints its ticket every run, and FAILS THE GATE THE DAY
# THE BUG IS FIXED -- which is the signal to promote it to a real assertion. Excluding
# them instead is how node-addon rotted for two weeks.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/zig_toolchain.sh"   # the PINNED zig, also standalone (hazard_lint H14)

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ZEBRA="$REPO/zig-out/bin/zebra.exe"
# Linux/macOS build `zebra`, not `zebra.exe` (CI quick-linux, 2026-09-26): use it when the .exe is absent.
[ -x "$ZEBRA" ] || [ ! -x "${ZEBRA%.exe}" ] || ZEBRA="${ZEBRA%.exe}"
# PER-RUN SCRATCH, and this is not hygiene -- it is a correctness fix. The path used to
# be fixed, so two concurrent runs wrote the SAME .out/.err and read each other's
# results. Observed 2026-09-01: a second invocation while one was in flight produced
# three failures whose evidence came from the OTHER run -- a "missing file" check
# reading the output of a successful compile. The compiler was fine; the harness was
# lying, in the direction of a false RED, which is the recoverable direction but still
# a gate nobody can trust.
#
# CLAUDE.md notes this repo regularly has two agents working in it at once, so a gate
# keyed on a fixed temp path is a matter of time rather than bad luck.
# NOTE: mktemp, not $$ -- in bash `$$` is the SHELL's pid and a ( ... ) & subshell
# INHERITS it, so keying on $$ isolated nothing. Verified by running two at once and
# still getting a failure.
W="$(mktemp -d "${TMPDIR:-/tmp}/zbr_cli_check.XXXXXX")"
trap 'rm -rf "$W"' EXIT
# PER-LEG TIMEOUT, overridable. 90 s is generous on torial (the whole gate runs in ~16 s)
# and NOT on a cold CI runner: 2026-09-12 the BUG-324 leg -- the only one that takes the
# LLVM fallback, on a cache with nothing in it -- was killed at 90 s (exit 124) and reported
# as "left an executable", because a killed compiler never reaches its deleteScratch calls.
# The gate took 164 s there against 16 s locally. gates-quick/full.yml set CLI_CHECK_TMO=300.
TMO="${CLI_CHECK_TMO:-90}"

[ -x "$ZEBRA" ] || { echo "cli-check: REFUSING -- not built: $ZEBRA" >&2; exit 2; }

mkdir -p "$W"
case "$W" in "$REPO"*) echo "cli-check: REFUSING -- scratch dir is inside the repo" >&2; exit 2;; esac

cat > "$W/hello.zbr" <<'EOF'
def main()
    print("hi")
EOF
cat > "$W/bad.zbr" <<'EOF'
def main()
    var x: int = "nope"
EOF

pass=0; fail=0; xfail=0; xpass=0
O="$W/.out"; E="$W/.err"

run() {  # run <args...>  -> sets RC / OUT_N / ERR_N / OUT / ERR
    ( cd "$W" && timeout "$TMO" "$ZEBRA" "$@" >"$O" 2>"$E" </dev/null )
    RC=$?
    OUT_N=$(wc -c < "$O" | tr -d ' '); ERR_N=$(wc -c < "$E" | tr -d ' ')
    OUT=$(tr -d '\r' < "$O"); ERR=$(tr -d '\r' < "$E")
}

ok()   { pass=$((pass+1)); printf '  ok     %s\n' "$1"; }
bad()  { fail=$((fail+1)); printf '  FAIL   %s\n' "$1"; [ -n "${2:-}" ] && printf '           %s\n' "$2"
         # exit 124 is `timeout` killing the leg, not the compiler answering. Say so on the
         # line, because "exit=124 files=[...]" reads as a verdict about the files.
         case "${2:-}" in *"exit=124"*) printf '           (exit 124 = TIMED OUT at %ss -- the harness limit, not a compiler verdict; raise CLI_CHECK_TMO)\n' "$TMO";; esac; }
chk()  { if [ "$2" = 0 ]; then ok "$1"; else bad "$1" "${3:-}"; fi; }

# A pin asserts the CURRENT WRONG behaviour. If the condition stops holding, the bug is
# fixed and the gate FAILS so the pin gets promoted rather than quietly outliving its bug.
pin()  { # pin <label> <ticket> <still-broken?0/1>
    if [ "$3" = 0 ]; then xfail=$((xfail+1)); printf '  xfail  %s  (%s)\n' "$1" "$2"
    else xpass=$((xpass+1)); fail=$((fail+1))
         printf '  FAIL   %s is FIXED (%s) — promote this pin to a real assertion\n' "$1" "$2"; fi; }

echo "── CLI surface (run from $W, deliberately OUTSIDE the repo) ──"

# ---- POSITIVE CONTROL FIRST -------------------------------------------------------
# If the compiler cannot do the simplest correct thing, every absence test below passes
# vacuously and this gate reports green while measuring nothing.
run -c hello.zbr
if [ "$RC" != 0 ] || [ "$ERR_N" = 0 ]; then
    echo "cli-check: REFUSING -- the control (\`-c\` on a good file) did not succeed:" >&2
    echo "  exit=$RC stdout=$OUT_N stderr=$ERR_N" >&2
    head -3 "$E" >&2
    exit 2
fi
ok "control: \`-c\` on a valid file exits 0 and reports"

# ---- things that must SUCCEED -----------------------------------------------------
run hello.zbr
chk "running a program exits 0 and prints to STDOUT" \
    "$([ "$RC" = 0 ] && case "$OUT" in *hi*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stdout=[$OUT]"

run --emit-zig hello.zbr
chk "\`--emit-zig\` writes the source to STDOUT (BUG-317: \`run\` captures to a FILE, so this IS the \`> file\` case)" \
    "$([ "$OUT_N" -gt 200 ] && echo 0 || echo 1)" "stdout=$OUT_N bytes"

# ---- BUG-325 (selfhost half): --emit-zig on a MULTI-MODULE program says so ----------
# stdout carries only the root, which imports dep.zig; without the note the captured
# text reads as a complete program and is not. Single-module must NOT get the note.
mkdir -p "$W/mm"
printf 'def two(): int\n    return 2\n' > "$W/mm/dep.zbr"
printf 'use dep exposing two\ndef main()\n    print(two())\n' > "$W/mm/main.zbr"
run --emit-zig mm/main.zbr
chk "\`--emit-zig\` on a multi-module program NOTES that only the root was printed (BUG-325)" \
    "$([ "$OUT_N" -gt 200 ] && case "$ERR" in *"prints only the root"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "stdout=$OUT_N stderr=[$(echo "$ERR" | tail -1)]"
run --emit-zig hello.zbr
chk "...and a single-module program gets NO such note" \
    "$(case "$ERR" in *"prints only the root"*) echo 1;; *) echo 0;; esac)" "stderr=[$(echo "$ERR" | tail -1)]"

# ---- BUG-324: a FAILED compile leaves NO executable in --output-dir -----------------
# Zig can leave a stub at -femit-bin that segfaults with no output; anything reading the
# directory instead of the exit code would find it. Positive control: a GOOD compile
# still leaves its binary there (a fix that deletes unconditionally must not pass).
printf 'def main()\n    var x: int = zig"@as(i64, \\"s\\")"\n    print(x)\n' > "$W/zigbad.zbr"
rm -rf "$W/od_bad" "$W/od_good"
run --output-dir od_bad zigbad.zbr
chk "a FAILED compile leaves no executable in --output-dir (BUG-324)" \
    "$([ "$RC" != 0 ] && [ "$(ls "$W/od_bad" 2>/dev/null | grep -c '\.exe$')" = 0 ] && echo 0 || echo 1)" \
    "exit=$RC files=[$(ls "$W/od_bad" 2>/dev/null | tr '\n' ' ')]"
run --output-dir od_good hello.zbr
chk "...and a GOOD compile still leaves its executable there (control)" \
    "$([ "$RC" = 0 ] && [ "$(ls "$W/od_good" 2>/dev/null | grep -c '\.exe$')" -ge 1 ] && echo 0 || echo 1)" \
    "exit=$RC files=[$(ls "$W/od_good" 2>/dev/null | tr '\n' ' ')]"
chk "...a ZIG failure KEEPS its .zig as evidence, and the good compile has its .zig (control for BUG-671)" \
    "$([ -f "$W/od_bad/zigbad.zig" ] && [ -f "$W/od_good/hello.zig" ] && echo 0 || echo 1)" \
    "od_bad=[$(ls "$W/od_bad" 2>/dev/null | tr '\n' ' ')] od_good=[$(ls "$W/od_good" 2>/dev/null | tr '\n' ' ')]"

# ---- BUG-671: a FRONT-END refusal leaves no .zig in --output-dir ---------------------
# The refusals that run after emission (codegen's: here `.len` on a value it cannot type)
# found every module already written, and a caller that judged success by "did a .zig
# come out" built a program the front end had rejected. A raised refusal (a parse error in
# the SECOND dep) must take back the first dep's emit too. The legs above are the control:
# a zig failure keeps its .zig, a good compile keeps everything.
# THE FIXTURE MUST BE A REFUSAL CODEGEN STILL MAKES. It was a throws call without `?`
# until BUG-778 moved that rule into the checker (pre-emit, nothing written) and this leg
# went red; then `.len` on an untyped NAME, until step 4 moved that rule too. It is now `+`
# on an untyped MEMBER (`o.f`): the checker refuses untyped names only, and codegen's
# backstop refuses the rest after emission. Re-point it when its rule moves; retire it the
# day codegen makes no refusals. An empty tools/refusal_parity_baseline.txt does NOT mean
# that day has come: that gate runs registered must-reject fixtures, and this shape has none.
printf 'def main()\n    var o = zig"_zbr_rt"\n    print(o.f + 1)\n' > "$W/noq.zbr"
mkdir -p "$W/m671"
printf 'def one(): int\n    return 1\n' > "$W/m671/a.zbr"
printf 'def two(): int\n    return (2\n' > "$W/m671/b.zbr"
printf 'use a\nuse b\ndef main()\n    print(a.one())\n' > "$W/m671/main.zbr"
rm -rf "$W/od_noq" "$W/od_raised"
run --emit-zig --output-dir od_noq noq.zbr
chk "a refusal AFTER emission (codegen cannot type an operand of +) leaves no .zig in --output-dir, and says so (BUG-671)" \
    "$([ "$RC" = 1 ] && [ "$(ls "$W/od_noq" 2>/dev/null | grep -c '\.zig$')" = 0 ] && case "$ERR" in *"were removed: noq.zig"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC files=[$(ls "$W/od_noq" 2>/dev/null | tr '\n' ' ')] stderr=[$(echo "$ERR" | tail -1)]"
run --emit-zig --output-dir od_raised m671/main.zbr
chk "a RAISED refusal in a later dep takes back an earlier dep's .zig (BUG-671)" \
    "$([ "$RC" = 1 ] && [ "$(ls "$W/od_raised" 2>/dev/null | grep -c '\.zig$')" = 0 ] && echo 0 || echo 1)" \
    "exit=$RC files=[$(ls "$W/od_raised" 2>/dev/null | tr '\n' ' ')]"

# ---- BUG-706: the run mode passes the PROGRAM's exit code through ----------------------
# Both run paths answered any non-zero program exit with 1, so a script wrapping
# `zebra prog.zbr` could not tell a program's own `sys.exit(2)` from a build failure. The
# fast path and the LLVM path (`--release`) are separate sites; a zig refusal (zigbad.zbr,
# above) must stay exit 1 and must not be described as the program exiting.
printf 'def main()\n    print("hi")\n    sys.exit(7)\n' > "$W/exit7.zbr"
run exit7.zbr
chk "a program's own exit code passes through \`zebra prog.zbr\`, and the note says the PROGRAM exited (BUG-706)" \
    "$([ "$RC" = 7 ] && [ "$OUT" = hi ] && case "$ERR" in *"the program exited 7"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stdout=[$OUT] stderr=[$(echo "$ERR" | tail -1)]"
run --release exit7.zbr
chk "...and through the LLVM path (\`--release\`) (BUG-706)" \
    "$([ "$RC" = 7 ] && echo 0 || echo 1)" "exit=$RC stderr=[$(echo "$ERR" | tail -1)]"
run zigbad.zbr
chk "...while a ZIG refusal still exits 1 and is not called the program's exit (control)" \
    "$([ "$RC" = 1 ] && case "$ERR" in *"program exited"*) echo 1;; *) echo 0;; esac || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | tail -1)]"

# ---- `zebra up` (2026-09-14): refuses, by name and OFFLINE, outside an install layout --
# The compiler under test lives in zig-out/bin, not .../current, so `up` must refuse
# before touching the network -- which is also what makes this leg deterministic.
run up
chk "\`zebra up\` outside an installed layout REFUSES by name, before any download" \
    "$([ "$RC" = 2 ] && case "$ERR" in *"REFUSING"*"not an installed release"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | head -1)]"

# ---- `--zig-backend` is GONE (bootstrap_sunset.md Step 1, 2026-09-15) -----------------
# A removed flag is a surface change and gets the same receipt an added one does: the
# BUG-323 unknown-flag refusal must name it, and nothing may be compiled. The two
# delegated `glfw` backend went with it and is refused by name, not as an unknown flag,
# because `--gui-backend` itself is still a flag (`stub` is the default, said explicitly).
# `--allow-implicit-try` RETIRED 2026-09-26 (the one-release hatch §28b promised): refused
# BY NAME with the way forward, and nothing compiled.
run --allow-implicit-try hello.zbr
chk "\`--allow-implicit-try\` is refused by name, saying to add \`?\`" \
    "$([ "$RC" != 0 ] && case "$ERR" in *"--allow-implicit-try was removed"*"?"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | head -1)]"
# BUG-677: `--census=host` is the one value; any other `--census=VALUE` passed the BUG-323
# check (it strips `=VALUE`) and the build silently had no census at all.
run --census=bogus hello.zbr
chk "\`--census=bogus\` is refused by name, naming \`host\`" \
    "$([ "$RC" = 2 ] && case "$ERR" in *"--census=bogus: the only value is"*"host"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | head -1)]"
run --census=host hello.zbr
chk "\`--census=host\` runs, and its never-installed exit says so" \
    "$([ "$RC" = 0 ] && case "$ERR" in *"never installed"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | tail -1)]"
# BUG-855: `--partial` keeps the partial .v of an emit the V route refused; off that route it
# names nothing, and a flag that does nothing is refused by name.
run --partial hello.zbr
chk "\`--partial\` without \`--target v\` is refused by name, nothing compiled" \
    "$([ "$RC" = 2 ] && case "$ERR" in *"--partial only applies to --target v"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | head -1)]"
# 2026-12-06 (Fable's finding): a mixin and an extend declaration carried Span(0,0,0,0), so the
# V route's refusal named `file.zbr:0` -- a coordinate that reads as an answer and points
# nowhere. Both must name the line they are declared on, and no refusal line may say `:0)`.
# 2026-12-29: the extend is of `byte` -- the V route writes `extend int` since aa335c9 and
# `extend char` since c42b815, so each probe in turn stopped being refused; `byte` is one it
# still refuses, by the type's name (its refusal lists the types it does write).
# 2026-12-30: the V route writes a class adding a mixin of its own file since d1d36cc, so the
# mixin half is a class adding a mixin EXPOSED FROM ANOTHER MODULE, which it still refuses
# with the class's line. (`-c` accepts that class and leaves the mixin's members off it, #206;
# the probe calls none of them.)
printf '# vspan mixin lib\n\nmixin Tagged\n    def tag(): str\n        return "t"\n' > "$W/zz_vspan_mx.zbr"
printf '# vspan\nuse zz_vspan_mx exposing Tagged\n\nclass Box adds Tagged\n    var n: int\n\nextend byte\n    def twice(): int\n        return 2\n\ndef main()\n    print(Box().n)\n' > "$W/zz_vspan.zbr"
run --target v --output-dir vspan_out zz_vspan.zbr
chk "\`--target v\` names the line of a refused mixin-adding class and extend declaration, never line 0" \
    "$([ "$RC" != 0 ] && case "$ERR" in *"class Box adds a mixin its own file does not declare"*"(zz_vspan.zbr:4)"*) case "$ERR" in *"extend byte ("*"(zz_vspan.zbr:7)"*) case "$ERR" in *".zbr:0)"*) echo 1;; *) echo 0;; esac;; *) echo 1;; esac;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | grep -E 'mixin|extend' | head -2 | tr '\n' ' ')]"
# GH-67: an `--also` entry Windows cannot spell -- the one Git Bash makes of `sub/c.zbr,C:/w/b.zbr`
# (MSYS reads the value as a path LIST and rewrites it) -- PANICKED the compiler ("programmer
# bug caused syscall status ... OBJECT_NAME_INVALID", std's access() in a Debug build). It must
# be refused naming the entry, with the hint, exit 1. Passed verbatim (MSYS_NO_PATHCONV) so the
# argument is the mangled one on purpose. Teeth on Windows only: on Linux the name is legal.
MSYS_NO_PATHCONV=1 run --target v "--also=C;C:\Program Files\Git\zz67\b.zbr" hello.zbr
chk "\`--target v --also=\` an entry Windows cannot spell is refused naming it, with the Git Bash hint, and does not panic" \
    "$([ "$RC" = 1 ] && case "$ERR" in *"--also C;C:"*"no such file"*"looks like Git Bash rewrote the list"*) case "$ERR" in *panic*) echo 1;; *) echo 0;; esac;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | head -2 | tr '\n' ' ')]"
# F9 (zig_sunset.md §1b, agreed with Fable 2026-12-21): under --target v these flags were
# accepted and IGNORED -- the .v was the same as without them, exit 0. Each must be refused by
# name, exit 2, with no .v written. --turbo is the control: GH-110 makes it reach the V
# emitter, so it must still write the .v.
for f9 in --release --coverage --cpu=baseline --library-mode; do
    rm -rf "$W/f9_out"
    run --target v "$f9" --output-dir f9_out hello.zbr
    f9n=${f9%%=*}
    chk "\`--target v $f9\` is refused by name, exit 2, and no .v is written" \
        "$([ "$RC" = 2 ] && [ -z "$(ls "$W/f9_out"/*.v 2>/dev/null)" ] && case "$ERR" in *"--target v does not support $f9n"*) echo 0;; *) echo 1;; esac || echo 1)" \
        "exit=$RC stderr=[$(echo "$ERR" | head -1)] v=[$(ls "$W/f9_out" 2>/dev/null | tr '\n' ' ')]"
done
rm -rf "$W/f9_out"
run --target v --turbo --output-dir f9_out hello.zbr
chk "...control: \`--target v --turbo\` still writes the .v (GH-110 handles --turbo on that route)" \
    "$([ "$RC" = 0 ] && [ -n "$(ls "$W/f9_out"/*.v 2>/dev/null)" ] && echo 0 || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | head -1)]"
# #119: `zebra test --target v` emitted the program's main, not its tests -- a failing test
# exited 0; then it was refused by name; since 2026-12-22 it writes the V test runner. Here:
# the .v it writes runs the test and not the file's main (that it FAILS as the Zig runner
# does, line for line, is tools/v_check.sh's test runner row, which builds it). The Zig route
# must still fail the same test (control: the test really fails).
printf 'def test_fails()\n    assert 1 == 2\n\ndef main()\n    print("hi")\n' > "$W/zz_f9test.zbr"
rm -rf "$W/f9_test_out"
run test --target v --output-dir f9_test_out zz_f9test.zbr
f9v=$(ls "$W/f9_test_out"/*.v 2>/dev/null | head -1)
chk "\`zebra test --target v\` writes the test runner, not the program's main (#119: a failing test used to exit 0)" \
    "$([ "$RC" = 0 ] && [ -n "$f9v" ] && grep -q "eprintln('RUN: ' + 'test_fails')" "$f9v" && grep -q "main is not emitted: this is a test build" "$f9v" && ! grep -q "'hi'" "$f9v" && echo 0 || echo 1)" \
    "exit=$RC file=[$f9v] stderr=[$(echo "$ERR" | head -1)]"
run test zz_f9test.zbr
chk "...control: the same failing test fails on the Zig route (exit non-zero)" \
    "$([ "$RC" != 0 ] && echo 0 || echo 1)" "exit=$RC"
# GH-120: `zebra test` on a file with no tests, or with a filter that selects none, failed
# INSIDE ZIG (the runner's fail counter is never assigned). Refused before building, exit 2,
# naming which case it is -- never "0 passed, 0 failed" with exit 0. zz_f9test.zbr has one test.
run test hello.zbr
chk "\`zebra test\` on a file with no tests is refused, exit 2, saying what a test is (GH-120)" \
    "$([ "$RC" = 2 ] && case "$ERR" in *"has no tests: a test is a top-level"*) case "$ERR$OUT" in *".zig:"*) echo 1;; *) echo 0;; esac;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | grep -v '^ ' | head -2 | tr '\n' ' ')]"
run test --only test_nosuch zz_f9test.zbr
chk "...\`--only\` that selects no test is refused naming the filter and --list (GH-120)" \
    "$([ "$RC" = 2 ] && case "$ERR" in *"matches --only test_nosuch"*"zebra test --list"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | grep -v '^ ' | head -2 | tr '\n' ' ')]"
# #119: the same refusal on the V route -- before anything is emitted, so no .v is left
# that would run nothing and exit 0.
rm -rf "$W/f9_none_out"
run test --target v --only test_nosuch --output-dir f9_none_out zz_f9test.zbr
chk "...and under \`--target v\`: refused the same way, exit 2, no .v written (#119, GH-120)" \
    "$([ "$RC" = 2 ] && [ -z "$(ls "$W/f9_none_out"/*.v 2>/dev/null)" ] && case "$ERR" in *"matches --only test_nosuch"*"zebra test --list"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC wrote=[$(ls "$W/f9_none_out" 2>/dev/null | head -1)] stderr=[$(echo "$ERR" | grep -v '^ ' | head -2 | tr '\n' ' ')]"
run test --only test_fails zz_f9test.zbr
chk "...control: \`--only\` naming the file's test still runs it (and it fails, exit 1)" \
    "$([ "$RC" = 1 ] && case "$OUT$ERR" in *"RUN: test_fails"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC"
# GH-121: a space-form flag placed BEFORE the subcommand (`zebra --module-path DIR test F`)
# made its value positional 0, so the subcommand was never seen: `test` ran the program's
# main and exited 0 on a failing test, `--target v test` wrote a .v of main past #119's
# refusal, and `diagnostics --module-path DIR F` read DIR as the file and panicked.
mkdir -p "$W/zz_libs"
run --module-path zz_libs test zz_f9test.zbr
chk "\`zebra --module-path DIR test F\` runs the tests, not main (exit 1 on a failing test, GH-121)" \
    "$([ "$RC" = 1 ] && case "$OUT$ERR" in *"RUN: test_fails"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC out=[$(echo "$OUT" | head -1)]"
run --only test_fails test zz_f9test.zbr
chk "...\`zebra --only T test F\` too: another value flag before the subcommand (GH-121)" \
    "$([ "$RC" = 1 ] && case "$OUT$ERR" in *"RUN: test_fails"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC out=[$(echo "$OUT" | head -1)]"
rm -rf "$W/f9_first_out"
run --target v --output-dir f9_first_out test zz_f9test.zbr
f9first=$(ls "$W/f9_first_out"/*.v 2>/dev/null | head -1)
chk "...\`zebra --target v test F\` writes the test runner, as the subcommand-first form does (GH-121, #119)" \
    "$([ "$RC" = 0 ] && [ -n "$f9first" ] && grep -q "eprintln('RUN: ' + 'test_fails')" "$f9first" && echo 0 || echo 1)" \
    "exit=$RC file=[$f9first] stderr=[$(echo "$ERR" | head -1)]"
run diagnostics --module-path zz_libs zz_f9test.zbr
chk "...\`zebra diagnostics --module-path DIR F\` checks F, not DIR (it panicked reading DIR, GH-121)" \
    "$([ "$RC" = 0 ] && case "$OUT" in "[]"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC out=[$(echo "$OUT" | head -1)] stderr=[$(echo "$ERR" | head -1)]"
run --census test zz_f9test.zbr
chk "...control: \`--census\` is a bare flag in its space form, so \`test\` after it is still the subcommand" \
    "$([ "$RC" = 1 ] && case "$OUT$ERR" in *"RUN: test_fails"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC out=[$(echo "$OUT" | head -1)]"
# GH-122: a C source on --module-path was never looked for, while the refusal said it had
# been (".c / .lib ... or on --module-path"). It compiles now as one beside the source does,
# and the refusal names what was searched where (a .zig only beside the source).
mkdir -p "$W/zz_c122/ws" "$W/zz_c122/mods" "$W/zz_c122/beside"
printf 'int modpath_add3(int a, int b, int c) { return a + b + c; }\n' > "$W/zz_c122/mods/cadd.c"
printf 'use cadd\n\nextern def modpath_add3(a: int32, b: int32, c: int32): int32\n\ndef main()\n    print(modpath_add3(20, 20, 2))\n' > "$W/zz_c122/ws/crun.zbr"
cp "$W/zz_c122/mods/cadd.c" "$W/zz_c122/ws/crun.zbr" "$W/zz_c122/beside/"
run --module-path zz_c122/mods zz_c122/ws/crun.zbr
chk "a \`use\`d C source on --module-path is compiled and linked: the program prints 42 (GH-122)" \
    "$([ "$RC" = 0 ] && case "$OUT" in *42*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC out=[$(echo "$OUT" | tail -1)] stderr=[$(echo "$ERR" | grep error | head -1)]"
run diagnostics --module-path zz_c122/mods zz_c122/ws/crun.zbr
chk "...and the editor's view accepts it too: \`zebra diagnostics --module-path\` reports [] (GH-122)" \
    "$([ "$RC" = 0 ] && case "$OUT" in "[]"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC out=[$(echo "$OUT" | head -c 200)]"
run zz_c122/beside/crun.zbr
chk "...control: the same C source BESIDE the program still builds and prints 42" \
    "$([ "$RC" = 0 ] && case "$OUT" in *42*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC out=[$(echo "$OUT" | tail -1)]"
printf 'use nosuch122\n\ndef main()\n    print(1)\n' > "$W/zz_c122/ws/none.zbr"
run -c --module-path zz_c122/mods zz_c122/ws/none.zbr
chk "...a \`use\` found nowhere names the beside search (with .zig) and the --module-path one (without) (GH-122)" \
    "$([ "$RC" != 0 ] && case "$ERR" in *"module not found -- no nosuch122.zbr, nosuch122.c, "*"or nosuch122.zig beside "*", and no nosuch122.zbr, nosuch122.c or library on --module-path zz_c122/mods"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | grep error | head -1)]"
run --zig-backend hello.zbr
chk "\`--zig-backend\` is refused by name (retired with the bootstrap), nothing compiled" \
    "$([ "$RC" != 0 ] && case "$ERR" in *"unrecognized flag: --zig-backend"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | head -1)]"
run --gui-backend=glfw hello.zbr
chk "\`--gui-backend=glfw\` is refused naming libui_ng (the delegated backend retired; tui is unavailable on Zig 0.17)" \
    "$([ "$RC" != 0 ] && case "$ERR" in *"glfw is not a backend"*"libui_ng"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | head -1)]"

# ---- `b.requires("^99.0")` (2026-09-15): the project-side version pin ----------------
# NEXT_STEPS_to_1.0 item 3. A build.zbr states the compiler range it was tested against
# and the compiler REFUSES, by name, when it is outside it -- in the FRONT END (a string
# literal, checked while compiling build.zbr), so `zebra build` never runs a build program
# under the wrong compiler. `^99.0` can never be satisfied, which makes the leg
# deterministic across every release; the satisfied form (`^0.9`) is covered by
# test/build_requires_test.zbr in the smoke. The suggested fix is `zebra up`.
mkdir -p "$W/proj_req"
cat > "$W/proj_req/app.zbr" <<'ZBR'
def main()
    print("app ran")
ZBR
cat > "$W/proj_req/build.zbr" <<'ZBR'
def main()
    var b = Build.new()
    b.requires("^99.0")
    var app = b.exe("demo", "app.zbr")
    b.run()
ZBR
( cd "$W/proj_req" && timeout "$TMO" "$ZEBRA" build >"$O" 2>"$E" </dev/null )
RC=$?; ERR=$(tr -d '
' < "$E")
chk "\`zebra build\` REFUSES a build.zbr whose b.requires range excludes this compiler, naming both and \`zebra up\`" \
    "$([ "$RC" != 0 ] && case "$ERR" in *"requires Zebra ^99.0"*"zebra up"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | grep -m1 requires)]"
chk "  ... and no binary was produced (the refusal is in the front end, before any build runs)" \
    "$([ ! -e "$W/proj_req/demo" ] && [ ! -e "$W/proj_req/demo.exe" ] && [ ! -e "$W/proj_req/zig-out/bin/demo" ] && [ ! -e "$W/proj_req/zig-out/bin/demo.exe" ] && echo 0 || echo 1)" \
    "files=[$(ls "$W/proj_req" | tr '\n' ' ')]"

# ---- GH-167 (2026-12-26): `platform` / `option` are recorded and not applied ----------
# zebra build cannot cross-compile or pass a zig option through, and it built such a target
# for this machine in Debug and reported success. Each is now refused by name, before ANY
# target is built: the plain target listed first must not be built either. The control --
# a build with neither builds -- is the BUG-720 and --release legs below.
mkdir -p "$W/proj_plat" "$W/proj_opt"
g167_ext=""; case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) g167_ext=".exe";; esac
for d in proj_plat proj_opt; do
cat > "$W/$d/app.zbr" <<'ZBR'
def main()
    print("app ran")
ZBR
done
cat > "$W/proj_plat/build.zbr" <<'ZBR'
def main()
    var b = Build.new()
    var first = b.exe("first", "app.zbr")
    var app = b.exe("demo", "app.zbr")
    app.platform("x86_64-linux")
ZBR
cat > "$W/proj_opt/build.zbr" <<'ZBR'
def main()
    var b = Build.new()
    var app = b.exe("demo", "app.zbr")
    app.option("optimize", "ReleaseSafe")
ZBR
( cd "$W/proj_plat" && timeout "$TMO" "$ZEBRA" build >"$O" 2>"$E" </dev/null )
RC=$?; ERR=$(tr -d '\r' < "$E")
chk "\`zebra build\` REFUSES a target's platform(...), naming the target and the triple (GH-167)" \
    "$([ "$RC" != 0 ] && case "$ERR" in *'build: demo: platform("x86_64-linux") is not applied yet'*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | grep -m1 'build:')]"
chk "  ... and builds nothing, not even the plain target listed before it" \
    "$([ ! -e "$W/proj_plat/zig-out/bin/first$g167_ext" ] && [ ! -e "$W/proj_plat/zig-out/bin/demo$g167_ext" ] && echo 0 || echo 1)" \
    "bin=[$(ls "$W/proj_plat/zig-out/bin" 2>/dev/null | tr '\n' ' ')]"
( cd "$W/proj_opt" && timeout "$TMO" "$ZEBRA" build >"$O" 2>"$E" </dev/null )
RC=$?; ERR=$(tr -d '\r' < "$E")
chk "\`zebra build\` REFUSES a target's option(...), naming the key and \`--release\` (GH-167)" \
    "$([ "$RC" != 0 ] && [ ! -e "$W/proj_opt/zig-out/bin/demo$g167_ext" ] && case "$ERR" in *'build: demo: option("optimize", ...) is not applied yet'*'zebra build --release'*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | grep -m1 'build:')]"

# ---- `zebra test --list` / `--only` (zebra-ide's tests pane, 2026-09-09) -----------
# `--list` is front-end only: label<TAB>line per test that WOULD run, from the harness's
# own inclusion rule, so the list and the run cannot disagree. A test with a parameter
# and a non-static class method are NOT tests and must not be listed. `--only` runs the
# named subset. These are pure CLI surface and, like everything in this file, invisible
# to every gate that feeds the compiler a program.
cat > "$W/tl.zbr" <<'ZEOF'
def test_alpha()
    assert 1 == 1

def test_beta()
    assert 2 == 2

def test_with_param(x: int)
    pass

class Calc
    def test_instance()
        pass
    static
        def test_static()
            assert 3 == 3

def main()
    print("tl")
ZEOF
run test --list tl.zbr
chk "\`test --list\` prints label<TAB>line per runnable test, in run order" \
    "$([ "$RC" = 0 ] && [ "$OUT" = "$(printf 'test_alpha\t1\ntest_beta\t4\nCalc.test_static\t14')" ] && echo 0 || echo 1)" \
    "exit=$RC stdout=[$OUT]"
chk "...and does NOT build (no 'compiling:' chatter, no .zig written)" \
    "$(case "$ERR$OUT" in *compiling:*) echo 1;; *) [ ! -f "$W/tl.zig" ] && echo 0 || echo 1;; esac)" "stderr=[$ERR]"
run test --only test_beta,Calc.test_static tl.zbr
chk "\`test --only a,B.c\` runs exactly the named tests" \
    "$([ "$RC" = 0 ] && case "$ERR" in *"PASS: test_beta"*"PASS: Calc.test_static"*"2 passed, 0 failed"*) case "$ERR" in *test_alpha*) echo 1;; *) echo 0;; esac;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | grep -E 'PASS|FAIL|passed' | tr '\n' ' ')]"

# ---- things that must FAIL, and say why --------------------------------------------
run -c bad.zbr
chk "a type error exits non-zero" "$([ "$RC" != 0 ] && echo 0 || echo 1)" "exit=$RC"
chk "...and names the file and a position" \
    "$(case "$ERR" in *bad.zbr:*) echo 0;; *) echo 1;; esac)" "stderr=[$(echo "$ERR"|head -2|tr '\n' ' ')]"

run -c no_such_file.zbr
chk "a missing source file is REFUSED by name" \
    "$([ "$RC" != 0 ] && case "$ERR" in *no_such_file*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stderr=[$ERR]"

run
chk "no arguments prints usage to STDERR and exits non-zero" \
    "$([ "$RC" != 0 ] && [ "$ERR_N" -gt 500 ] && [ "$OUT_N" = 0 ] && echo 0 || echo 1)" \
    "exit=$RC stdout=$OUT_N stderr=$ERR_N"

# ---- diagnostics belong on stderr, output on stdout ---------------------------------
run hello.zbr
chk "diagnostics do NOT contaminate stdout" \
    "$(case "$OUT" in *compiling:*) echo 1;; *) echo 0;; esac)" "stdout=[$OUT]"

# ---- the delegated subcommands, from OUTSIDE the repo (BUG-322) ---------------------
# THE REPL IS NATIVE AS OF 2026-09-02 (ported from src/Repl.zig), so this asserts that it
# EVALUATES, not merely that it starts. Starting proved something when the REPL was a
# delegation and the risk was BUG-322's relative path; now the risk is the port, and the
# property that matters is that SESSION STATE CARRIES BETWEEN CELLS -- the whole premise of
# replaying the session each time. Two bugs were found by driving exactly this and were
# invisible to both the front-end check and the build.
printf 'var x = 21\nprint("${x * 2}")\n:quit\n' > "$W/repl_in.txt"
( cd "$W" && timeout 420 "$ZEBRA" repl < "$W/repl_in.txt" >"$O" 2>"$E" )
RC=$?; OUT=$(tr -d '\r' < "$O"); ERR=$(tr -d '\r' < "$E")
chk "\`zebra repl\` runs from a user directory (BUG-322)" \
    "$([ "$RC" = 0 ] && echo 0 || echo 1)" "exit=$RC — a panic here is BUG-322 regressing"
chk "...and session state carries between cells (21 * 2 = 42)" \
    "$(case "$OUT$ERR" in *42*) echo 0;; *) echo 1;; esac)" \
    "stdout=[$(echo "$OUT" | tr '\n' ' ' | cut -c1-60)]"

# A DECL CELL must be accepted and then be CALLABLE. This is the case that failed on the
# first working build: a declarations-only session has no `def main()`, so running it died,
# and because it died the decl was never committed -- so the next cell reported the name as
# undefined. One defect presenting as two. Decl cells are type-checked, not run.
printf 'def dbl(n: int): int\n    return n * 2\n\nprint("${dbl(21)}")\n:quit\n' > "$W/repl_decl.txt"
( cd "$W" && timeout 420 "$ZEBRA" repl < "$W/repl_decl.txt" >"$O" 2>"$E" )
RC=$?; OUT=$(tr -d '\r' < "$O"); ERR=$(tr -d '\r' < "$E")
chk "a REPL decl cell is accepted and then callable" \
    "$(case "$OUT$ERR" in *42*) echo 0;; *) echo 1;; esac)" \
    "exit=$RC out=[$(echo "$OUT" | tr '\n' ' ' | cut -c1-50)]"

# A MULTI-LINE BODY (2026-09-25). The leg above uses a ONE-line body, which is exactly why
# it passed while a two-line body could not be entered at all: the REPL submitted a `def`
# the moment it had one indented line, so `var t = n * 2` went in alone and failed "can
# reach the end of its body without a `return`" -- while `:help` promised "indent
# continuation lines, then press Enter twice". 58 is only printable if BOTH body lines
# made it into the definition.
printf 'def twice_plus(n: int): int\n    var t = n * 2\n    return t + 16\n\nprint("${twice_plus(21)}")\n:quit\n' > "$W/repl_multi.txt"
( cd "$W" && timeout 420 "$ZEBRA" repl < "$W/repl_multi.txt" >"$O" 2>"$E" )
RC=$?; OUT=$(tr -d '\r' < "$O"); ERR=$(tr -d '\r' < "$E")
chk "a REPL def with a multi-line body is accepted and callable" \
    "$(case "$OUT$ERR" in *58*) echo 0;; *) echo 1;; esac)" \
    "exit=$RC out=[$(echo "$OUT$ERR" | tr '\n' ' ' | cut -c1-80)]"

# NEGATIVE DIRECTION: :clear must ACTUALLY reset, not just print that it did. Asserted by
# the FAILURE that follows it -- if :clear were a no-op, `a` would still be defined.
printf 'var a = 1\n:clear\nprint("${a}")\n:quit\n' > "$W/repl_clear.txt"
( cd "$W" && timeout 420 "$ZEBRA" repl < "$W/repl_clear.txt" >"$O" 2>"$E" )
ERR=$(tr -d '\r' < "$E")
chk ":clear really resets the session (proven by the later failure)" \
    "$(case "$ERR" in *"undefined name"*) echo 0;; *) echo 1;; esac)" \
    "stderr=[$(echo "$ERR" | grep -i undefined | head -1 | cut -c1-50)]"

run build
chk "\`zebra build\` does not CRASH from a user directory (BUG-322)" \
    "$([ "$RC" != 3 ] && [ "$RC" != 124 ] && echo 0 || echo 1)" \
    "exit=$RC (3=panic, 124=hang: both are regressions)"
chk "...and says something rather than failing silently" \
    "$([ "$ERR_N" -gt 0 ] || [ "$OUT_N" -gt 0 ] && echo 0 || echo 1)" "stdout=$OUT_N stderr=$ERR_N"

# ---- the build EXECUTION path, which nothing else covers ---------------------------
# `b.run()` appears in the whole corpus ONLY inside comments saying it is deliberately not
# called -- both committed build fixtures are declarative BY INTENT. So the Build API's
# DECLARATION half is covered three times over and its EXECUTION half zero times, which is
# the hole BUG-327 lived in. This scaffolds a project whose build actually runs.
mkdir -p "$W/proj"
cat > "$W/proj/app.zbr" <<'ZBR'
def main()
    print("app ran")
ZBR
cat > "$W/proj/build.zbr" <<'ZBR'
def main()
    var b = Build.new()
    var app = b.exe("demo", "app.zbr")
    b.run()
ZBR
# `zebra build` -- the SUBCOMMAND, which is what a user runs and what sets
# ZEBRA_COMPILER for the generated build program. An earlier version of this leg ran
# `zebra build.zbr` (the file, as an ordinary program); that path does NOT export the
# variable, so the leg was measuring the unsupported invocation and failing on our
# own refusal message. Both are tested now, separately.
#
# A REAL BUILD, so the timeout is generous: it emits, then runs `zig build-exe`.
( cd "$W/proj" && timeout 420 "$ZEBRA" build >"$O" 2>"$E" </dev/null )
RC=$?; ERR=$(tr -d '\r' < "$E")

# PINNED: the build machinery calls std.fs.selfExePathAlloc, which Zig 0.16 REMOVED, so
# any build that actually executes cannot compile. Measured on BOTH paths -- this is not a
# delegation problem, the selfhost fails at the same line for the same reason. The
# declarative fixtures hid it because the bootstrap splices the preamble inline (eager Zig
# analysis) while the selfhost imports zebra_rt.zig (lazy), so an uncalled stale function
# is never analysed.
# PROMOTED 2026-09-01, the day BUG-327 was fixed. This was a pin asserting that a
# build which actually runs could not compile; it failed the gate the moment the bug
# was fixed, which is what the pin existed to do.
chk "a build that calls b.run() SUCCEEDS" \
    "$([ "$RC" = 0 ] && echo 0 || echo 1)" "exit=$RC  $(echo "$ERR" | tail -1)"
chk "...and produces the named binary" \
    "$([ -x "$W/proj/zig-out/bin/demo" ] || [ -x "$W/proj/zig-out/bin/demo.exe" ] && echo 0 || echo 1)" \
    "zig-out/bin: $(ls "$W/proj/zig-out/bin" 2>/dev/null | tr "\n" " ")"

# ── the two modes the bootstrap delegation was carrying (ported 2026-09-04) ──────────
# BOTH of these failed SILENTLY with exit 0 before the port, which is why they are
# asserted on OUTPUT and never on the exit code. They were invisible while `zebra build`
# delegated, because the bootstrap has both modes -- so these legs only became capable of
# failing on the day the subcommand went native.

# A build file that never calls b.run() must still build. Without CodeGen's build mode
# the file compiles, runs, exits 0 and produces NOTHING; the bootstrap builds the target
# from identical source, which is how the gap was measured.
mkdir -p "$W/proj_autorun"
cp "$W/proj/app.zbr" "$W/proj_autorun/app.zbr"
cat > "$W/proj_autorun/build.zbr" <<'ZBR'
def main()
    var b = Build.new()
    var app = b.exe("demo", "app.zbr")
ZBR
( cd "$W/proj_autorun" && timeout 420 "$ZEBRA" build >"$O" 2>"$E" </dev/null )
RC=$?
chk "a build with NO explicit b.run() still produces the binary (auto-run)" \
    "$([ -x "$W/proj_autorun/zig-out/bin/demo" ] || [ -x "$W/proj_autorun/zig-out/bin/demo.exe" ] && echo 0 || echo 1)" \
    "exit=$RC  zig-out/bin: $(ls "$W/proj_autorun/zig-out/bin" 2>/dev/null | tr "\n" " ")  stderr: $(tail -4 "$E" 2>/dev/null | tr "\n" " ")"

# `--list-targets` must LIST and must NOT build. Asserted in both directions on purpose:
# "prints something" passes against a run that also built, and "built nothing" passes
# against a run that printed nothing, so either alone is satisfied by the broken case.
mkdir -p "$W/proj_lt"
cp "$W/proj/app.zbr" "$W/proj_lt/app.zbr"
cp "$W/proj/build.zbr" "$W/proj_lt/build.zbr"
( cd "$W/proj_lt" && timeout 420 "$ZEBRA" build --list-targets >"$O" 2>"$E" </dev/null )
RC=$?; LT=$(grep '^{' "$O" 2>/dev/null | head -1)
chk "--list-targets emits the target JSON" \
    "$(case "$LT" in *'"targets"'*'"demo"'*) echo 0;; *) echo 1;; esac)" \
    "exit=$RC  got: ${LT:-<nothing on stdout>}"
chk "...and does NOT build while listing" \
    "$([ -e "$W/proj_lt/zig-out/bin/demo" ] || [ -e "$W/proj_lt/zig-out/bin/demo.exe" ] && echo 1 || echo 0)" \
    "zig-out/bin: $(ls "$W/proj_lt/zig-out/bin" 2>/dev/null | tr "\n" " ")"

# RUNNING THE BUILD FILE DIRECTLY. Until 2026-09-08 this got no ZEBRA_COMPILER and the
# contract was "refuse by name" (the fix for BUG-327 layer 2 was explicitly to refuse
# rather than guess). The contract CHANGED with the IDE work: every program the compiler
# runs now inherits ZEBRA_COMPILER (a program may itself invoke `zebra lsp`, `zebra
# build`, a nested compile), so `zebra build.zbr` is an ordinary supported run and must
# BUILD. This leg sat asserting the old refusal for a day and went red on the first
# machine to re-run the FAST tier (2026-09-09); the refusal path still exists and is
# still what a build program run with NO compiler in its environment sees, so that is
# what the second leg pins -- with the variable scrubbed and the program run by hand.
rm -rf "$W/proj/zig-out"
( cd "$W/proj" && timeout 420 "$ZEBRA" build.zbr >"$O" 2>"$E" </dev/null )
RC=$?; ERR=$(tr -d '\r' < "$E")
chk "running the build FILE directly builds (the child inherits ZEBRA_COMPILER)" \
    "$([ "$RC" = 0 ] && { [ -x "$W/proj/zig-out/bin/demo" ] || [ -x "$W/proj/zig-out/bin/demo.exe" ]; } && echo 0 || echo 1)" \
    "exit=$RC (124=hang would be BUG-327 layer 2 returning) zig-out/bin: $(ls "$W/proj/zig-out/bin" 2>/dev/null | tr "\n" " ")"

# The generated build PROGRAM with no compiler named in its environment must refuse by
# name, not guess (a guess is what produced BUG-327's infinite self-invocation). Emit it
# with --output-dir, build it with zig, run it with ZEBRA_COMPILER unset.
mkdir -p "$W/proj_bare"
cp "$W/proj/build.zbr" "$W/proj_bare/build.zbr"; cp "$W/proj/app.zbr" "$W/proj_bare/app.zbr"
( cd "$W/proj_bare" && timeout 420 "$ZEBRA" --emit-zig --output-dir out build.zbr >/dev/null 2>&1 \
  && cd out && timeout 420 zig build-exe build.zig -lc >/dev/null 2>&1 ) </dev/null
BARE="$W/proj_bare/out/build"; [ -x "$BARE" ] || BARE="$W/proj_bare/out/build.exe"
if [ -x "$BARE" ]; then
    ( cd "$W/proj_bare" && env -u ZEBRA_COMPILER timeout "$TMO" "$BARE" >"$O" 2>"$E" </dev/null )
    RC=$?; ERR=$(tr -d '\r' < "$E")
    chk "a build program with NO ZEBRA_COMPILER refuses by name rather than guessing" \
        "$([ "$RC" != 0 ] && [ "$RC" != 124 ] && case "$ERR" in *ZEBRA_COMPILER*) echo 0;; *) echo 1;; esac || echo 1)" \
        "exit=$RC (124=hang would be BUG-327 layer 2 returning) stderr=[$(echo "$ERR" | head -1)]"
else
    bad "a build program with NO ZEBRA_COMPILER refuses by name" "could not build the bare build program to test it"
fi

# ---- --emit-exe and the build path (BUG-720, 2026-11-14) ---------------------------
# `zebra build` built each target with a bare `zig build-exe` the run path never used: no
# sqlite3.c, no -lc, no `use`d C sources, PATH's zig, and no `.exe` on Windows -- so a
# SQLite program that RAN failed to BUILD (16 undefined sqlite3_* symbols). Both now go
# through `--emit-exe=PATH`, the run path with its last step replaced. Each leg runs the
# built executable from ANOTHER directory: "built once" means it starts alone.
EXE_EXT=""; case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) EXE_EXT=".exe";; esac
mkdir -p "$W/ee" "$W/ee/elsewhere"
run --emit-exe=ee/app hello.zbr
chk "--emit-exe=PATH builds, says which file it wrote, and adds .exe only on Windows" \
    "$([ "$RC" = 0 ] && [ -x "$W/ee/app$EXE_EXT" ] && case "$ERR" in *"wrote ee/app$EXE_EXT"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC files=[$(ls "$W/ee" | tr "\n" " ")] stderr=[$(echo "$ERR" | tail -1)]"
cp "$W/ee/app$EXE_EXT" "$W/ee/elsewhere/" 2>/dev/null
EE_OUT=$( cd "$W/ee/elsewhere" && timeout "$TMO" "./app$EXE_EXT" 2>&1 </dev/null | tr -d '\r' )
chk "...and the executable runs ALONE, from another directory" \
    "$([ "$EE_OUT" = "hi" ] && echo 0 || echo 1)" "got=[$EE_OUT] files=[$(ls "$W/ee" | tr "\n" " ")]"
run --emit-exe=ee/app.bin hello.zbr
chk "--emit-exe keeps an extension it was given (app.bin, no .exe appended)" \
    "$([ "$RC" = 0 ] && [ -x "$W/ee/app.bin" ] && [ ! -e "$W/ee/app.bin.exe" ] && echo 0 || echo 1)" \
    "exit=$RC files=[$(ls "$W/ee" | tr "\n" " ")]"
run --emit-exe=no_such_dir/app hello.zbr
chk "--emit-exe refuses a directory that does not exist, by name" \
    "$([ "$RC" = 2 ] && case "$ERR" in *"the directory no_such_dir does not exist"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | head -1)]"
run --emit-exe=ee hello.zbr
chk "--emit-exe refuses a PATH that is a directory, by name" \
    "$([ "$RC" = 2 ] && case "$ERR" in *"ee is a directory"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | head -1)]"
run --emit-exe hello.zbr
chk "--emit-exe <source>: the space form is refused, naming the source (a value cannot be the .zbr)" \
    "$([ "$RC" = 2 ] && case "$ERR" in *"that is the source"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | head -1)]"
run -c --emit-exe=ee/x hello.zbr
chk "--emit-exe with -c is refused by name (a check builds nothing)" \
    "$([ "$RC" = 2 ] && case "$ERR" in *"does not apply to -c"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | head -1)]"

# ONE LINK DECISION: the run path and --emit-exe take the same BUILD ROUTE. Built at ONE
# output path (the run path's own, under --output-dir): an image names its debug-info file.
# Only on the FAST backend (x86_64 debug), the route the run path prefers; the question is
# whether --emit-exe takes it too rather than falling to LLVM.
# THE ROUTE, NOT THE BYTES, on Windows (BUG-747, 2026-11-16) and Linux (2026-12-08: ELF images
# from the fast backend differ too, and the leg was red on every Linux CI run). This leg asked for byte-identical
# images and went red on a correct compiler: zig's self-hosted backend is not byte-reproducible.
# Two `--emit-exe` builds of one program at one path differed 2 times in 26, cold cache or warm
# (SizeOfImage and `.text` VirtualSize; once the whole layout from the entry point on). So a PE
# image is compared by tools/pe_route.py's fingerprint -- file size (the self-hosted linker
# preallocates), linker version, section names -- which was identical across every one of those
# pairs and which an LLVM/LLD build of the same program changes in all three. Anything else is
# still compared byte for byte. A differing pair is kept either way, with each build's messages.
if [ "$(uname -m)" = "x86_64" ]; then
    PY=python; command -v python >/dev/null 2>&1 || PY=python3
    mkdir -p "$W/bi"
    run --emit-exe=bi/hello.zig.fast.exe --output-dir bi hello.zbr
    cp "$W/bi/hello.zig.fast.exe" "$W/bi/emitted.bin" 2>/dev/null
    printf 'exit=%s\n--- stdout\n%s\n--- stderr\n%s\n' "$RC" "$OUT" "$ERR" > "$W/bi/emit-exe.messages"
    rm -f "$W/bi/hello.zig.fast.exe"
    run --output-dir bi hello.zbr
    printf 'exit=%s\n--- stdout\n%s\n--- stderr\n%s\n' "$RC" "$OUT" "$ERR" > "$W/bi/run-path.messages"
    bi_a=""; bi_b=""; bi_how="bytes"
    if [ -s "$W/bi/emitted.bin" ] && [ -s "$W/bi/hello.zig.fast.exe" ]; then
        bi_a=$("$PY" "$REPO/tools/pe_route.py" "$W/bi/emitted.bin" 2>&1) || bi_a="UNREADABLE-A: $bi_a"
        bi_b=$("$PY" "$REPO/tools/pe_route.py" "$W/bi/hello.zig.fast.exe" 2>&1) || bi_b="UNREADABLE-B: $bi_b"
    fi
    case "$bi_a" in
        "pe "*|"elf "*)
            bi_how="route"
            bi_rc=$([ "$bi_a" = "$bi_b" ] && echo 0 || echo 1) ;;
        not-pe)
            bi_rc=$(cmp -s "$W/bi/emitted.bin" "$W/bi/hello.zig.fast.exe" && echo 0 || echo 1) ;;
        *)
            bi_rc=1 ;;
    esac
    bi_kept=""
    if [ "$bi_rc" != 0 ]; then
        # Keep both images and each build's messages OUTSIDE $W, which the EXIT trap removes.
        bi_kept=$(mktemp -d "${TMPDIR:-/tmp}/zbr_cli_bug747.XXXXXX") && cp -r "$W/bi/." "$bi_kept/"
    fi
    chk "the run path and --emit-exe take the same build route (fast backend, one output path; PE/ELF: route fingerprint)" \
        "$bi_rc" \
        "compared=$bi_how emit-exe=[$bi_a] run-path=[$bi_b] files=[$(ls "$W/bi" | tr "\n" " ")] kept=[${bi_kept:-nothing}]"
else
    echo "  skip   build-route identity: $(uname -m) has no fast backend, and zig's LLVM output is not reproducible"
fi

# THE BUG-720 REPRO: a program that calls Sqlite.open, built by `zebra build`, then run alone.
mkdir -p "$W/sq/elsewhere"
cat > "$W/sq/main_b.zbr" <<'ZBR'
def main()
    var db: SqliteDb = Sqlite.open("zz_cli_b.db")!
    db.exec("CREATE TABLE IF NOT EXISTS t (n INTEGER)")
    db.exec("DELETE FROM t")
    db.exec("INSERT INTO t (n) VALUES (42)")
    print("n = " + db.query("SELECT n FROM t").at(0).asInt("n").toString())
    db.close()
ZBR
cat > "$W/sq/build.zbr" <<'ZBR'
def main()
    var b = Build.new()
    var app = b.exe("main_b", "main_b.zbr")
    b.run()
ZBR
( cd "$W/sq" && timeout 600 "$ZEBRA" build >"$O" 2>"$E" </dev/null )
RC=$?; ERR=$(tr -d '\r' < "$E")
cp "$W/sq/zig-out/bin/main_b$EXE_EXT" "$W/sq/elsewhere/" 2>/dev/null
SQ_OUT=$( cd "$W/sq/elsewhere" && timeout "$TMO" "./main_b$EXE_EXT" 2>&1 </dev/null | tr -d '\r' )
chk "\`zebra build\` builds a SQLite program, and it runs alone (BUG-720)" \
    "$([ "$RC" = 0 ] && [ "$SQ_OUT" = "n = 42" ] && echo 0 || echo 1)" \
    "exit=$RC got=[$SQ_OUT] stderr=[$(echo "$ERR" | grep -E 'error|undefined|build:' | head -3 | tr "\n" " ")]"

# `zebra build --release` reaches the targets (ZEBRA_BUILD_FLAGS): the release target is
# materially smaller than the debug one built the same way. Self-calibrating, like
# release-mode -- the regression it exists for makes the two the SAME size (BUG-228's shape).
mkdir -p "$W/rel"
cp "$W/proj/app.zbr" "$W/proj/build.zbr" "$W/rel/"
( cd "$W/rel" && timeout 600 "$ZEBRA" build >"$O" 2>"$E" </dev/null )
DBG_SZ=$(wc -c < "$W/rel/zig-out/bin/demo$EXE_EXT" 2>/dev/null | tr -d ' ')
( cd "$W/rel" && timeout 600 "$ZEBRA" build --release >"$O" 2>"$E" </dev/null )
RC=$?; ERR=$(tr -d '\r' < "$E")
REL_SZ=$(wc -c < "$W/rel/zig-out/bin/demo$EXE_EXT" 2>/dev/null | tr -d ' ')
chk "\`zebra build --release\` builds the targets optimised (smaller than without it by > 25%)" \
    "$([ "$RC" = 0 ] && [ -n "$DBG_SZ" ] && [ -n "$REL_SZ" ] && [ $((REL_SZ * 4)) -lt $((DBG_SZ * 3)) ] && case "$ERR" in *"zebra --release --emit-exe"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC debug=${DBG_SZ:-?} release=${REL_SZ:-?} bytes; build line=[$(echo "$ERR" | grep 'build: demo: zebra' | head -1)]"

# ---- KNOWN-BROKEN, PINNED -----------------------------------------------------------
# PROMOTED from pins 2026-09-01, the day BUG-321 was fixed. The pins failed the gate the
# moment the bug was fixed, which is exactly what they existed to do; these are the real
# assertions they were placeholders for.
run --version
chk "\`--version\` writes to STDOUT and exits 0" \
    "$([ "$RC" = 0 ] && [ "$OUT_N" -gt 0 ] && [ "$ERR_N" = 0 ] && echo 0 || echo 1)" \
    "exit=$RC stdout=$OUT_N stderr=$ERR_N"

run --help
chk "\`--help\` writes to STDOUT and exits 0" \
    "$([ "$RC" = 0 ] && [ "$OUT_N" -gt 500 ] && echo 0 || echo 1)" \
    "exit=$RC stdout=$OUT_N"
chk "\`-h\` is the short form of --help" \
    "$(run -h; [ "$RC" = 0 ] && [ "$OUT_N" -gt 500 ] && echo 0 || echo 1)" "exit=$RC stdout=$OUT_N"

# THE ASYMMETRY IS THE POINT, so it is asserted rather than assumed: the SAME usage text
# shown because the invocation was WRONG must stay on stderr with a non-zero exit. A fix
# that simply moved everything to stdout would pass the two checks above and break this.
run
chk "usage shown for a BAD invocation stays on STDERR, non-zero" \
    "$([ "$RC" != 0 ] && [ "$OUT_N" = 0 ] && [ "$ERR_N" -gt 500 ] && echo 0 || echo 1)" \
    "exit=$RC stdout=$OUT_N stderr=$ERR_N"

# PROMOTED 2026-09-01, the day BUG-323 was fixed.
run --no-such-flag hello.zbr
chk "an unknown flag is REFUSED, not ignored" \
    "$([ "$RC" != 0 ] && echo 0 || echo 1)" "exit=$RC"
chk "...and the refusal NAMES the offending flag" \
    "$(case "$ERR" in *--no-such-flag*) echo 0;; *) echo 1;; esac)" \
    "stderr=[$(echo "$ERR" | head -1)]"
chk "...and prints the usage so the user can see what IS valid" \
    "$([ "$ERR_N" -gt 500 ] && echo 0 || echo 1)" "stderr=$ERR_N bytes"

# THE OTHER DIRECTION, so a fix that refuses EVERYTHING cannot pass: a real flag still
# works, and a typo of it does not. --TURBO is the case that matters -- it used to be
# silently ignored, handing you the opposite build with a successful-looking run.
run --turbo hello.zbr
chk "a VALID flag is still accepted" "$([ "$RC" = 0 ] && echo 0 || echo 1)" "exit=$RC"
run --TURBO hello.zbr
chk "a case-wrong flag is refused rather than silently ignored" \
    "$([ "$RC" != 0 ] && echo 0 || echo 1)" "exit=$RC"

# 2026-09-26: a KNOWN flag given a value it cannot honour was accepted and ignored -- the
# same hazard as BUG-323 one level down. `--target x86_64-linux` built for the HOST (a
# cross-compile that silently was not one), and `--out` outside `zebra diagnostics` did
# nothing. Both refuse, naming the flag; the valid forms still work.
run --target x86_64-linux hello.zbr
chk "\`--target\` other than node-addon is refused, naming what exists" \
    "$([ "$RC" != 0 ] && case "$ERR" in *node-addon*) true;; *) false;; esac && echo 0 || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | head -1)]"
run --out zz.json hello.zbr
chk "\`--out\` outside \`zebra diagnostics\` is refused" \
    "$([ "$RC" != 0 ] && case "$ERR" in *diagnostics*) true;; *) false;; esac && echo 0 || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | head -1)]"
run diagnostics hello.zbr --out zz_diag.json
chk "...while \`zebra diagnostics F --out J\` still writes J" \
    "$([ "$RC" = 0 ] && [ -f "$W/zz_diag.json" ] && echo 0 || echo 1)" "exit=$RC"
# `zebra diagnostics` (and the LSP, which shares tcCheckSide) checks in STRICT mode: an
# annotated local whose init the checker cannot type is reported as a "TC gap". Every
# such report on valid code is a false error in the editor.
# Control first: strict mode is live -- `var x: int = Math` (a namespace as a value) must
# be reported, or every `[]` below proves nothing.
printf 'def main()\n    var x: int = Math\n    print(x)\n' > "$W/zz_gap.zbr"
run diagnostics zz_gap.zbr
chk "\`zebra diagnostics\` is strict: a namespace used as a value is reported (control)" \
    "$(case "$OUT" in *"TC gap"*) echo 0;; *) echo 1;; esac)" "exit=$RC stdout=[$(echo "$OUT" | head -c 200)]"
# `-c --strict` (2026-10-28): the same strict view, opted into on the command line. A plain
# `-c` must NOT pay for it (the opt-in is the point), `--strict` must report the gap at its
# line, and a clean program must still pass under it.
run -c zz_gap.zbr
chk "plain \`-c\` does not run the strict check (exit 0 on the gap)" \
    "$([ "$RC" = 0 ] && echo 0 || echo 1)" "exit=$RC stderr=[$(echo "$ERR" | grep error | head -1)]"
run -c --strict zz_gap.zbr
chk "\`-c --strict\` reports the gap at its line and fails" \
    "$([ "$RC" != 0 ] && case "$ERR" in *"zz_gap.zbr:2:"*"TC gap"*) true;; *) false;; esac && echo 0 || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | grep error | head -1)]"
run -c --strict hello.zbr
chk "\`-c --strict\` passes a clean program" "$([ "$RC" = 0 ] && echo 0 || echo 1)" "exit=$RC"
# BUG-252: is-checks, if/else-if captures (also over a ^Union field), reduce, Base64 and
# an annotated zig"..." literal -- each reported as a gap until 2026-10-28.
run diagnostics "$REPO/test/bug252_inference_gaps_test.zbr"
chk "BUG-252: no false 'TC gap' on is / captures / reduce / Base64 (diagnostics = [])" \
    "$([ "$RC" = 0 ] && [ "$OUT" = "[]" ] && echo 0 || echo 1)" "exit=$RC stdout=[$(echo "$OUT" | head -c 300)]"
# The ratchet: the compiler's own source -- the largest Zebra corpus there is, using the
# `use` graph throughout -- is clean in the editor's view. On 2026-10-28 it was not:
# 13 gaps in TypeChecker, 3 in main (reported 35 lines off, BUG-655) and every imported
# type in every module (BUG-653).
sh_dirty=""
for sh_f in $(cd "$REPO" && git ls-files 'selfhost/*.zbr'); do
    run diagnostics "$REPO/$sh_f"
    [ "$RC" = 0 ] && [ "$OUT" = "[]" ] || sh_dirty="$sh_dirty $sh_f(exit=$RC)"
done
chk "the compiler's own selfhost/*.zbr are clean under \`zebra diagnostics\`" \
    "$([ -z "$sh_dirty" ] && echo 0 || echo 1)" "dirty:$sh_dirty"
printf 'def main()\n    var v: str = zig"\\"x\\""\n    print(v)\n' > "$W/zz_zl.zbr"
run diagnostics zz_zl.zbr
chk "BUG-252: an annotated zig\"...\" literal is not a TC gap (diagnostics = [])" \
    "$([ "$RC" = 0 ] && [ "$OUT" = "[]" ] && echo 0 || echo 1)" "exit=$RC stdout=[$(echo "$OUT" | head -c 300)]"
# BUG-653: the side-check read no `use`d module, so an imported class was an "unknown
# type" that `-c` accepts. Positive: a clean two-module program is []. Negative: a real
# mismatch through the imported class is still reported, at its line.
printf 'class Pt\n    var x: int\n    cue init(x: int)\n        .x = x\n' > "$W/zzlib.zbr"
printf 'use zzlib exposing Pt\n\ndef main()\n    var p: Pt = Pt(3)\n    var n: int = p.x\n    print(n)\n' > "$W/zzmain.zbr"
printf 'use zzlib exposing Pt\n\ndef main()\n    var p: Pt = Pt(3)\n    var s: str = p.x\n    print(s)\n' > "$W/zzmainbad.zbr"
run diagnostics zzmain.zbr
chk "BUG-653: an imported class is known to \`zebra diagnostics\` (diagnostics = [])" \
    "$([ "$RC" = 0 ] && [ "$OUT" = "[]" ] && echo 0 || echo 1)" "exit=$RC stdout=[$(echo "$OUT" | head -c 300)]"
run diagnostics zzmainbad.zbr
chk "...and a real mismatch through it is still reported at its line (5:20)" \
    "$(case "$OUT" in *'"line":5,"col":20'*"expected str, found int"*) echo 0;; *) echo 1;; esac)" "exit=$RC stdout=[$(echo "$OUT" | head -c 300)]"
# BUG-428 (2026-12-20): `zebra diagnostics --module-path DIR` resolves a `use` there as -c
# does, types included (Pq is used as a type, so a module read for nothing would say
# "unknown type"); without the flag the `use` is refused at its line, naming the fix.
mkdir -p "$W/zzmp"
printf 'class Pq\n    var x: int\n    cue init(x: int)\n        .x = x\n' > "$W/zzmp/zzmplib.zbr"
printf 'use zzmplib exposing Pq\n\ndef main()\n    var p: Pq = Pq(3)\n    var n: int = p.x\n    print(n)\n' > "$W/zzmpuse.zbr"
run diagnostics zzmpuse.zbr --module-path zzmp
chk "BUG-428: \`zebra diagnostics --module-path DIR\` resolves a module there, its type too (diagnostics = [])" \
    "$([ "$RC" = 0 ] && [ "$OUT" = "[]" ] && echo 0 || echo 1)" "exit=$RC stdout=[$(echo "$OUT" | head -c 300)]"
run diagnostics zzmpuse.zbr
chk "...and without the flag the \`use\` is refused at its line, naming --module-path" \
    "$(case "$OUT" in *'"line":1,"col":1'*"module not found"*"--module-path DIR"*) echo 0;; *) echo 1;; esac)" "exit=$RC stdout=[$(echo "$OUT" | head -c 300)]"
# BUG-654: an error with no position was DROPPED, so a file that does not compile showed
# `[]` -- clean. The `is` refusal carries its position now; a dep that does not parse is
# reported on THIS file's `use` line (raised as is, the dep's `4:14` landed on line 4 here).
printf 'def main()\n    var m: str? = nil\n    var b: bool = m is nil\n    print(b)\n' > "$W/zz_isnil.zbr"
run diagnostics zz_isnil.zbr
chk "BUG-654: a refused \`is\` reaches \`zebra diagnostics\` at its line (3)" \
    "$(case "$OUT" in *'"line":3,'*"to test for nil"*) echo 0;; *) echo 1;; esac)" "exit=$RC stdout=[$(echo "$OUT" | head -c 300)]"
printf 'class Pt\n    var x: int\n    cue init(x: int)\n        .x = = x\n' > "$W/zzbroken.zbr"
printf '# a comment first, so the use line is not line 1\nuse zzbroken exposing Pt\n\ndef main()\n    var p: Pt = Pt(3)\n    print(p.x)\n' > "$W/zzusebroken.zbr"
run diagnostics zzusebroken.zbr
chk "BUG-654: a dep that does not parse is reported on the \`use\` line (2), naming it" \
    "$(case "$OUT" in *'"line":2,'*"module 'zzbroken' does not compile"*"zzbroken.zbr:4:14"*) echo 0;; *) echo 1;; esac)" "exit=$RC stdout=[$(echo "$OUT" | head -c 300)]"
# `--single-threaded` promises no threads (2026-09-26). A call that starts one is refused
# in Zebra's words at the USER's line -- it used to be Zig's @compileError from inside
# std/Thread.zig. Control: a threadless program still builds and runs with the flag.
printf 'def main()\n    var p = ThreadPool(2)\n    p.wait()\n    print("x")\n' > "$W/zz_st.zbr"
run --single-threaded -c zz_st.zbr
chk "\`--single-threaded\` refuses a thread start at the user's line (zz_st.zbr:2)" \
    "$([ "$RC" != 0 ] && case "$ERR" in *"zz_st.zbr:2"*"starts a thread"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | head -1)]"
run --single-threaded hello.zbr
chk "...and a program with no threads still builds and runs under it" \
    "$([ "$RC" = 0 ] && echo 0 || echo 1)" "exit=$RC"
# Every flag the compiler accepts is SHOWN by --help (six were accepted, documented in
# QUICKSTART, and absent from the usage text until 2026-09-26).
run --help
_missing=""
for _f in --cpu --single-threaded --module-path --target diagnostics; do
    case "$OUT" in *"$_f"*) ;; *) _missing="$_missing $_f";; esac
done
chk "--help lists --cpu, --single-threaded, --module-path, --target, diagnostics" \
    "$([ -z "$_missing" ] && echo 0 || echo 1)" "missing:$_missing"

# ---- BUG-429: a GUI run forwards `--` program arguments --------------------------
# zebra-ide opened with no files: the GUI run path (`zig build ... run`) dropped the
# arguments the non-GUI run paths forward, and the generated build.zig had no
# addArgs for the run step anyway. Scaffold-only is enough to witness the build.zig
# half without opening a window; the argv half is the same code path.
printf 'def view(g: Gui, m: int)\n    g.text("args")\ndef main()\n    Gui.run("a", 200, 100, def(): int\n        return 0\n    , def(m: int, msg: int): int\n        return m\n    , view)\n' > "$W/guiargs.zbr"
# libui_ng since the Zig 0.17 move (tui is refused, below). BOTH forwarding spellings must
# be present: Zig 0.17 removed `b.args` for `addPassthruArgs()`, and the scaffold picks one
# at comptime, so a scaffold carrying only one builds on only one toolchain.
run --gui-backend=libui_ng --scaffold-only --output-dir "$W/ga" guiargs.zbr -- one two
GA_BZ=$(ls "$W"/ga/guiargs_gui_libui_ng/build.zig "$W"/ga/*/build.zig 2>/dev/null | head -1)
chk "a GUI scaffold's build.zig forwards run-step args on Zig 0.16 AND 0.17 (BUG-429)" \
    "$(grep -q 'run_step.addArgs(args)' "${GA_BZ:-/dev/null}" 2>/dev/null && grep -q 'run_step.addPassthruArgs()' "${GA_BZ:-/dev/null}" 2>/dev/null && echo 0 || echo 1)" \
    "exit=$RC build.zig=[$GA_BZ] stderr=[$(echo "$ERR" | tail -1)]"

# tui is refused BY NAME on Zig 0.17 (its zigzag dependency has no 0.17 support), with the
# reason and the alternative -- never "not a backend", which would read as a typo.
run --gui-backend=tui --scaffold-only --output-dir "$W/gt" guiargs.zbr
chk "\`--gui-backend=tui\` is refused by name, naming zigzag and libui_ng" \
    "$([ "$RC" = 2 ] && echo "$ERR" | grep -q 'zigzag' && echo "$ERR" | grep -q 'libui_ng' && echo 0 || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | tail -1)]"

# ---- the warning tier (2026-09-24): a warning is a line, not a failure; -Werror flips it --
# `@deprecated("...")` is the first warning that fires on ordinary code. Three legs, both
# directions: the warning IS printed and the build still succeeds; --warnings-as-errors
# makes the same file fail AND says why; a file with no warnings passes under the flag.
printf '@deprecated("use g2")\ndef g(): int\n    return 1\ndef main()\n    print(g())\n' > "$W/deprec.zbr"
run -c deprec.zbr
chk "a deprecation WARNS (\`file:line:col: warning:\`) and \`-c\` still exits 0" \
    "$([ "$RC" = 0 ] && case "$ERR" in *": warning: 'g' is deprecated: use g2"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | grep -m1 warning)]"
run -c --warnings-as-errors deprec.zbr
chk "\`--warnings-as-errors\` turns that warning into a FAILED compile that names the flag" \
    "$([ "$RC" != 0 ] && case "$ERR" in *"--warnings-as-errors"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | tail -1)]"
run -c --warnings-as-errors hello.zbr
chk "\`--warnings-as-errors\` on a clean file still exits 0" "$([ "$RC" = 0 ] && echo 0 || echo 1)" "exit=$RC"

# ---- BUG-516: a dep found on --module-path is read for TYPES only and not written out; the
# compiler must SAY so (a standalone build otherwise meets zig's FileNotFound about a file it
# never wrote) -- and must stay quiet under --library-mode, the host build this is for.
mkdir -p "$W/mp516"
printf 'def twice(n: int): int\n    return n * 2\n' > "$W/mp516/mpdep.zbr"
printf 'def thrice(n: int): int\n    return n * 3\n' > "$W/mp516/mpdep2.zbr"
printf 'use mpdep exposing twice\nuse mpdep2 exposing thrice\ndef main()\n    print(twice(thrice(2)))\n' > "$W/mpuse.zbr"
run --module-path mp516 -c mpuse.zbr
NNOTE=$(printf '%s\n' "$ERR" | grep -c 'note: found on --module-path')
chk "--module-path deps that are not emitted are NAMED, in ONE note (BUG-516)" \
    "$(case "$ERR" in *"note: found on --module-path"*"TYPES only: mpdep, mpdep2 --"*) [ "$NNOTE" = 1 ] && echo 0 || echo 1;; *) echo 1;; esac)" \
    "exit=$RC stderr=[$(echo "$ERR" | grep -m1 note)]"
run --library-mode --module-path mp516 -c mpuse.zbr
chk "...and the note is silent under --library-mode (the host build provides the dep)" \
    "$(case "$ERR" in *"module-path"*) echo 1;; *) echo 0;; esac)" \
    "exit=$RC stderr=[$(echo "$ERR" | grep -m1 note)]"

# ---- BUG-295 (0): an import cycle wholly inside --module-path dependencies was invisible --
# those deps are read for TYPES only (scanDepForTypes), never through compileDep, which is
# where cycles were reported. It must be WARNED about, exactly once, and never refused: the
# code is usually someone else's (vendored), so `fix: move the names` is not advice to give.
mkdir -p "$W/mpc"
printf 'use cycb\ndef fa(): int\n    return 1\n' > "$W/mpc/cyca.zbr"
printf 'use cyca\ndef fb(): int\n    return cyca.fa() + 1\n' > "$W/mpc/cycb.zbr"
printf 'use cyca exposing fa\ndef main()\n    print(fa())\n' > "$W/mpcyc.zbr"
run --module-path mpc -c mpcyc.zbr
NCYC=$(printf '%s\n' "$ERR" | grep -c 'import cycle')
chk "a cycle inside --module-path deps is WARNED, once, and the compile succeeds (BUG-295 (0))" \
    "$([ "$RC" = 0 ] && [ "$NCYC" = 1 ] && case "$ERR" in *"warning: import cycle in --module-path dependencies: cyca -> cycb -> cyca"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC cycle-lines=$NCYC stderr=[$(echo "$ERR" | grep -m1 'cycle')]"
# ...and an ordinary cycle reached through TWO `use` lines of the same module is reported
# once: the dependency below names its importer twice, which printed the warning twice.
printf 'use dupcb\ndef h(): int\n    return 3\ndef main()\n    print(dupcb.g())\n' > "$W/dupca.zbr"
printf 'use dupca\nuse dupca exposing h\ndef g(): int\n    return h() + 4\n' > "$W/dupcb.zbr"
run -c dupca.zbr
NDUP=$(printf '%s\n' "$ERR" | grep -c 'warning: import cycle')
chk "a cycle reached through two \`use\` lines of one module is reported ONCE" \
    "$([ "$RC" = 0 ] && [ "$NDUP" = 1 ] && echo 0 || echo 1)" \
    "exit=$RC warnings=$NDUP"

# ---- BUG-547: --source-root DIR spells EMITTED source paths relative to DIR, so the same
# source emitted from two different cwds is byte-identical. The control: without the flag the
# two emits DIFFER (each spells the path as given), so the identity is the flag's doing.
mkdir -p "$W/sr547/sub" "$W/sr547o"
printf 'def main()\n    var x = 3\n    assert x == 3\n    print(x)\n' > "$W/sr547/sub/a.zbr"
EA=$(cd "$W" && timeout "$TMO" "$ZEBRA" --source-root sr547 --emit-zig sr547/sub/a.zbr 2>/dev/null </dev/null | tr -d '\r')
EB=$(cd "$W/sr547o" && timeout "$TMO" "$ZEBRA" --source-root ../sr547 --emit-zig ../sr547/sub/a.zbr 2>/dev/null </dev/null | tr -d '\r')
NA=$(cd "$W" && timeout "$TMO" "$ZEBRA" --emit-zig sr547/sub/a.zbr 2>/dev/null </dev/null | tr -d '\r')
NB=$(cd "$W/sr547o" && timeout "$TMO" "$ZEBRA" --emit-zig ../sr547/sub/a.zbr 2>/dev/null </dev/null | tr -d '\r')
chk "--source-root: two cwds emit byte-identical code, the path spelled sub/a.zbr (BUG-547)" \
    "$( [ -n "$EA" ] && [ "$EA" = "$EB" ] && case "$EA" in *"zbr:sub/a.zbr:3"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "bytes=${#EA}/${#EB} marker=[$(printf '%s\n' "$EA" | grep -m1 'zbr:')]"
chk "...control: without it the same two emits DIFFER (each spells the path as given)" \
    "$( [ -n "$NA" ] && [ "$NA" != "$NB" ] && echo 0 || echo 1)" "bytes=${#NA}/${#NB}"
run --source-root no_such_dir_547 -c hello.zbr
chk "--source-root naming no directory is refused, naming it" \
    "$( [ "$RC" = 2 ] && case "$ERR" in *"no_such_dir_547"*"no such directory"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | tail -1)]"

# ---- BUG-543: the runtime is found from the BINARY, not the cwd. A zebra run inside a
# clone of this repo used to take the clone's selfhost/stdlib_preamble.zig (the N-1 anchor
# emitted its own codegen against today's runtime that way). The attacker is that clone:
# a directory whose selfhost/ preamble carries a marker. Three binaries are run in it --
# this checkout's (must take its own runtime), an INSTALLED copy with a marked preamble
# beside it (must take that one), and a bare copy with nothing beside it, which falls back
# to ./selfhost and so must SEE the clone's marker: that leg is the control proving the
# marker reaches an emit at all, without which the two absences prove nothing.
mkdir -p "$W/rt543/clone/selfhost" "$W/rt543/inst" "$W/rt543/bare"
RT_SRC="$REPO/selfhost/stdlib_preamble.zig"
{ cat "$RT_SRC"; echo '// ZZ543_CLONE'; } > "$W/rt543/clone/selfhost/stdlib_preamble.zig"
{ cat "$RT_SRC"; echo '// ZZ543_INSTALLED'; } > "$W/rt543/inst/stdlib_preamble.zig"
cp "$W/hello.zbr" "$W/rt543/clone/hello.zbr"
for d in inst bare; do cp "$ZEBRA" "$W/rt543/$d/"; cp "$(dirname "$ZEBRA")"/*.dll "$W/rt543/$d/" 2>/dev/null; done
rt543() {  # rt543 <zebra> <outdir> -> the runtime markers its emit carries, or EMPTY
    ( cd "$W/rt543/clone" && timeout "$TMO" "$1" --emit-zig --output-dir "$2" hello.zbr >/dev/null 2>&1 </dev/null )
    [ -s "$W/rt543/clone/$2/zebra_rt.zig" ] || { echo EMPTY; return; }
    grep -oE 'ZZ543_[A-Z]+' "$W/rt543/clone/$2/zebra_rt.zig" | tr '\n' ' '
}
ZB=$(basename "$ZEBRA")
R_BARE=$(rt543 "$W/rt543/bare/$ZB" o_bare); R_DEV=$(rt543 "$ZEBRA" o_dev); R_INST=$(rt543 "$W/rt543/inst/$ZB" o_inst)
chk "runtime lookup control: a bare copy falls back to ./selfhost and its emit carries the clone's marker (BUG-543)" \
    "$(case "$R_BARE" in "ZZ543_CLONE ") echo 0;; *) echo 1;; esac)" "markers=[$R_BARE]"
chk "...this checkout's zebra run inside a clone takes ITS OWN runtime, not the clone's" \
    "$(case "$R_DEV" in "") echo 0;; *) echo 1;; esac)" "markers=[$R_DEV]"
chk "...an installed zebra run inside a clone takes the runtime BESIDE it" \
    "$(case "$R_INST" in "ZZ543_INSTALLED ") echo 0;; *) echo 1;; esac)" "markers=[$R_INST]"
# BUG-815: the same bare copy where NO runtime exists (its own dir has no selfhost/ and
# nothing beside it) panicked "File.read error", naming nothing -- even for `-c`.
cp "$W/hello.zbr" "$W/rt543/bare/hello.zbr"
R815_ERR=$( cd "$W/rt543/bare" && timeout "$TMO" "./$ZB" -c hello.zbr 2>&1 >/dev/null </dev/null ); R815_RC=$?
chk "a zebra that finds no runtime refuses NAMING the file and where it looked, never a panic (BUG-815)" \
    "$([ "$R815_RC" != 0 ] && case "$R815_ERR" in *panic*) echo 1;; *stdlib_preamble.zig*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$R815_RC stderr=[$(echo "$R815_ERR" | tail -2 | tr '\n' ' ')]"

# ---- ZEBRA_ZIG that names nothing (BUG-724, 2026-11-16) -----------------------------
# A ZEBRA_ZIG that did not exist surfaced as a bare "spawn failed" from the first zig
# call -- no program, no path, no variable. It is refused when resolved now. The path is
# RELATIVE on purpose: Git Bash rewrites an absolute /x/... in the environment of a native
# program, and the leg must see the same string on every OS.
( cd "$W" && ZEBRA_ZIG="no_such_dir_724/zig.exe" timeout "$TMO" "$ZEBRA" hello.zbr >"$O" 2>"$E" </dev/null ); RC=$?
ERR=$(tr -d '\r' < "$E")
chk "a ZEBRA_ZIG that does not exist is refused, naming the variable and the path (BUG-724)" \
    "$([ "$RC" = 2 ] && case "$ERR" in *"ZEBRA_ZIG names no_such_dir_724/zig.exe, which does not exist"*) echo 0;; *) echo 1;; esac || echo 1)" \
    "exit=$RC stderr=[$(echo "$ERR" | head -2 | tr '\n' ' ')]"
if [ -n "$EXE_EXT" ]; then
    # The repro itself: MSYS_NO_PATHCONV=1 keeps Git Bash from rewriting /c/... for zebra.exe.
    ( cd "$W" && MSYS_NO_PATHCONV=1 ZEBRA_ZIG="/c/no_such_dir_724/zig.exe" timeout "$TMO" "$ZEBRA" hello.zbr >"$O" 2>"$E" </dev/null ); RC=$?
    ERR=$(tr -d '\r' < "$E")
    chk "...and a /c/... spelling on Windows is named as Git Bash's (the BUG-724 repro)" \
        "$([ "$RC" = 2 ] && case "$ERR" in *"Git Bash's spelling"*) echo 0;; *) echo 1;; esac || echo 1)" \
        "exit=$RC stderr=[$(echo "$ERR" | head -2 | tr '\n' ' ')]"
else
    echo "  skip   the /c/... Git Bash leg (not Windows)"
fi
# Control: the pinned ZEBRA_ZIG this gate runs under still builds and runs a program.
( cd "$W" && timeout "$TMO" "$ZEBRA" hello.zbr >"$O" 2>"$E" </dev/null ); RC=$?
chk "...control: a ZEBRA_ZIG that exists ($(basename "${ZEBRA_ZIG:-unset}")) still runs a program" \
    "$([ "$RC" = 0 ] && [ "$(tr -d '\r' < "$O")" = "hi" ] && echo 0 || echo 1)" "exit=$RC out=[$(tr -d '\r' < "$O")]"

# ---- a directory whose name contains `.zbr` (BUG-824, 2026-11-28) -----------------------
# zbrToZig stripped the extension with split(".zbr"), which cuts at the FIRST ".zbr" in the
# whole path: a source under `x.zbr-tmp/` emitted `<out>/.zig` and nothing ran. Found when
# the gates' temp moved to a `.zbr-tmp` directory. Control: the same file in a plain dir.
mkdir -p "$W/d824.zbr-dir" "$W/d824plain"
cp "$W/hello.zbr" "$W/d824.zbr-dir/h824.zbr"; cp "$W/hello.zbr" "$W/d824plain/h824.zbr"
for d in d824plain d824.zbr-dir; do
    ( cd "$W" && timeout "$TMO" "$ZEBRA" --emit-zig --output-dir "$d/out" "$d/h824.zbr" >"$O" 2>"$E" </dev/null ); RC=$?
    if [ "$d" = d824plain ]; then
        chk "BUG-824 control: --output-dir emits <stem>.zig for a source in a plain dir" \
            "$([ "$RC" = 0 ] && [ -f "$W/$d/out/h824.zig" ] && echo 0 || echo 1)" "exit=$RC files=[$(ls "$W/$d/out" 2>/dev/null | tr '\n' ' ')]"
    else
        chk "...and for a source under a directory whose name contains .zbr (BUG-824)" \
            "$([ "$RC" = 0 ] && [ -f "$W/$d/out/h824.zig" ] && echo 0 || echo 1)" "exit=$RC files=[$(ls -a "$W/$d/out" 2>/dev/null | tr '\n' ' ')]"
    fi
done
( cd "$W" && timeout "$TMO" "$ZEBRA" "d824.zbr-dir/h824.zbr" >"$O" 2>"$E" </dev/null ); RC=$?
chk "...and runs it from a path through that directory (BUG-824)" \
    "$([ "$RC" = 0 ] && [ "$(tr -d '\r' < "$O")" = "hi" ] && echo 0 || echo 1)" "exit=$RC out=[$(tr -d '\r' < "$O")]"

# ---- `--print-signatures` (2026-12-16) ---------------------------------------------------
# The root's CHECKED signatures as JSON, for tools that would otherwise scrape `def` lines
# (tools/edgegen.zbr reads it). Printed only after the front end accepted the file; a file
# that does not check prints its diagnostics and no JSON. A position the compiler did not
# record is null, never 0; a missing annotation is null, never a guessed type.
cat > "$W/sg.zbr" <<'ZEOF'
type Age = int

def add(a: int, b: Age): int
    return a * b

def split2(a: str,
           b: int?): bool
    return true

class Box
    cue init(w: int)
        pass
    static def make(f: def(int): str): Box
        return Box(1)

def main()
    print(add(1, 2))
ZEOF
run --print-signatures sg.zbr
SG_OUT="$OUT"
chk "\`--print-signatures\` prints the checked signatures as one JSON object, exit 0" \
    "$([ "$RC" = 0 ] && case "$SG_OUT" in '{"zebra_signatures":1,'*'}') echo 0;; *) echo 1;; esac || echo 1)" "exit=$RC stdout=[${SG_OUT:0:160}]"
chk "...a top-level fn with its line, params and return, an alias parameter as written" \
    "$(case "$SG_OUT" in *'{"name":"add","owner":"","kind":"fn","cue":false,"line":3,"type_params":[],"owner_type_params":[],"params":[{"name":"a","type":"int","variadic":false,"default":false},{"name":"b","type":"Age",'*'"returns":"int","throws":false'*) echo 0;; *) echo 1;; esac)" "stdout=[${SG_OUT:0:300}]"
chk "...a signature split over two lines, with an optional spelled as Zebra spells it (int?)" \
    "$(case "$SG_OUT" in *'"name":"split2"'*'{"name":"b","type":"int?",'*) echo 0;; *) echo 1;; esac)" "stdout=[${SG_OUT:0:300}]"
chk "...an init with its own line (it was null until 2026-12-19: the parser never recorded one), a static method with a function-typed param" \
    "$(case "$SG_OUT" in *'{"name":"init","owner":"Box","kind":"init","cue":true,"line":11,'*'"name":"make","owner":"Box","kind":"static",'*'"type":"def(int): str"'*) echo 0;; *) echo 1;; esac)" "stdout=[${SG_OUT:0:400}]"
chk "...and the alias, with its base type" \
    "$(case "$SG_OUT" in *'"aliases":[{"name":"Age","line":null,"params":[],"base":"int","constrained":false}]'*) echo 0;; *) echo 1;; esac)" "stdout=[${SG_OUT:0:400}]"
cat > "$W/sg2.zbr" <<'ZEOF'
class Vec
    var x: int = 0
    cue init(x: int)
        .x = x
    cue plus(o: Vec): Vec
        return Vec(.x + o.x)

class Stack(T)
    var items: List(T) = List(T)()
    def push(item: T)
        .items.add(item)

namespace Util
    def twice(n: int): int
        return n * 2

def main()
    print((Vec(1) + Vec(2)).x)
ZEOF
run --print-signatures sg2.zbr
SG2="$OUT"
chk "...an operator cue under the name the source wrote (plus, not its mangled zbrop_ name), marked cue" \
    "$(case "$SG2" in *zbrop_*) echo 1;; *'{"name":"plus","owner":"Vec","kind":"method","cue":true,'*) echo 0;; *) echo 1;; esac)" "stdout=[${SG2:0:400}]"
chk "...a generic class's methods carry its type parameters, and a namespace's functions are listed" \
    "$(case "$SG2" in *'"name":"push","owner":"Stack"'*'"owner_type_params":["T"]'*'"name":"twice","owner":"Util","kind":"namespace"'*) echo 0;; *) echo 1;; esac)" "stdout=[${SG2:0:600}]"
printf 'struct Pt\n    var x: int\n    var y: int = 2\n\nenum Light\n    red\n    green\n\ninterface Shape\n    def area(): int\n\ndef main()\n    print(Pt(1, 2).x)\n' > "$W/sg3.zbr"
run --print-signatures sg3.zbr
SG3="$OUT"
chk "...a struct's fields in order with their defaults, an enum's members, an interface -- what a tool needs to BUILD a value -- under types" \
    "$(case "$SG3" in *'"types":[{"name":"Pt","kind":"struct","line":1,"type_params":[],"inits":0,"mixins":0,"fields":[{"name":"x","type":"int","default":false},{"name":"y","type":"int","default":true}],"members":[]},{"name":"Light","kind":"enum","line":5,"type_params":[],"inits":0,"mixins":0,"fields":[],"members":["red","green"]},{"name":"Shape","kind":"interface",'*'"not_listed":[]'*) echo 0;; *) echo 1;; esac)" "stdout=[${SG3:0:700}]"
# A refusal only CODEGEN makes (the BUG-671 shape below): the first version printed after the
# checker and before codegen, and printed JSON with exit 0 for this file -- red-checked.
printf 'def main()\n    var o = zig"_zbr_rt"\n    print(o.f + 1)\n' > "$W/sgcg.zbr"
run --print-signatures sgcg.zbr
chk "...a file only codegen refuses prints no JSON either: the JSON means exactly '-c accepts this file'" \
    "$([ "$RC" = 1 ] && [ "$OUT_N" = 0 ] && echo 0 || echo 1)" "exit=$RC stdout=$OUT_N bytes"
rm -f "$W/sg.v"
run --target v --print-signatures sg.zbr
chk "...combined with a flag that picks another output (--target v) it is refused by name, and nothing is written" \
    "$([ "$RC" = 2 ] && [ ! -f "$W/sg.v" ] && case "$ERR" in *'--print-signatures cannot be combined with --target'*) echo 0;; *) echo 1;; esac || echo 1)" "exit=$RC v=$([ -f "$W/sg.v" ] && echo written || echo none) stderr=[${ERR:0:160}]"
run --target=v --print-signatures sg.zbr
chk "...in the = spelling too (--target=v)" \
    "$([ "$RC" = 2 ] && case "$ERR" in *'cannot be combined with --target'*) echo 0;; *) echo 1;; esac || echo 1)" "exit=$RC stderr=[${ERR:0:160}]"
run diagnostics --print-signatures sg.zbr
chk "...and with a subcommand (zebra diagnostics) likewise" \
    "$([ "$RC" = 2 ] && case "$ERR" in *'cannot be combined with '?'zebra diagnostics'*) echo 0;; *) echo 1;; esac || echo 1)" "exit=$RC stderr=[${ERR:0:160}]"
printf 'def f(x: int): int\n    return x + "a"\n' > "$W/sgbad.zbr"
run --print-signatures sgbad.zbr
chk "...a file that does not check prints its diagnostics and NO JSON, exit 1" \
    "$([ "$RC" = 1 ] && [ "$OUT_N" = 0 ] && case "$ERR" in *'sgbad.zbr:2:'*'error:'*) echo 0;; *) echo 1;; esac || echo 1)" "exit=$RC stdout=$OUT_N bytes stderr=[${ERR:0:200}]"

# ---- output claims (docs/design/claims_and_contract_coverage.md, round 2, 2026-12-27) ----
# `# =>` after a one-argument print claims the line it prints. `zebra test` always checks the
# root's claims, `--claims F` runs main and checks them, a plain run ignores them. Each
# expected block below was written from the note's rules BEFORE the first run; the V route
# diffs against the same lines. claimlines keeps only the lines the rules govern (the
# compiler's own progress lines stay out).
claimlines() { grep -E '^(claim |claims:|RUN:|PASS:|FAIL:|[0-9]+ passed)' <<<"$ERR"; }
cp "$REPO/test/claims_run_test.zbr" "$REPO/test/claims_test_mode_test.zbr" "$W/"
run --claims claims_run_test.zbr
want=$'claim failed at claims_run_test.zbr:11: expected `H`, got `72`\nclaim failed at claims_run_test.zbr:13: expected `1`, got `2`\nclaim never reached at claims_run_test.zbr:17\nclaims: 6 checked, 4 held, 2 failed, 1 never reached'
got="$(claimlines)"
chk "--claims: a wrong claim (\`H\` on a byte index), a loop claim failing on one turn, a claim never reached: each named, then the summary, exit 1" \
    "$([ "$RC" = 1 ] && [ "$got" = "$want" ] && echo 0 || echo 1)" "exit=$RC claim lines=[$got]"
chk "...and the program's own output is all there (the run is not stopped by a failed claim; escapes and trimming hold)" \
    "$(case "$OUT" in *'{"a\b"} é'*'padded'*'claims run: done'*) echo 0;; *) echo 1;; esac)" "stdout=[${OUT:0:200}]"
run claims_run_test.zbr
chk "...a plain run of the same file ignores its claims: exit 0, no claim line" \
    "$([ "$RC" = 0 ] && [ -z "$(claimlines)" ] && echo 0 || echo 1)" "exit=$RC claim lines=[$(claimlines)]"
run test claims_test_mode_test.zbr
want=$'RUN: test_ok\nPASS: test_ok\nRUN: test_bad_claim\nclaim failed at claims_test_mode_test.zbr:6: expected `1`, got `2`\nFAIL: test_bad_claim: claim failed at claims_test_mode_test.zbr:6: expected `1`, got `2`\nRUN: test_assert_and_claim\nclaim failed at claims_test_mode_test.zbr:6: expected `1`, got `2`\nFAIL: test_assert_and_claim: assert failed at claims_test_mode_test.zbr:17: left == right -- left: 1, right: 2\n1 passed, 2 failed\nclaims: 3 checked, 1 held, 2 failed, 0 never reached'
got="$(claimlines)"
chk "zebra test: a claim failing in a helper fails the test it ran in (reason: the claim; with a returned assert error, the error); main's claim is not a site" \
    "$([ "$RC" = 1 ] && [ "$got" = "$want" ] && echo 0 || echo 1)" "exit=$RC lines=[$got]"
chk "...and the test ran on after its failed claim" \
    "$(case "$OUT" in *'ran on after the failed claim'*) echo 0;; *) echo 1;; esac)" "stdout=[${OUT:0:200}]"
printf 'def test_a()\n    assert true\n' > "$W/clnone.zbr"
run test clnone.zbr
chk "...a test file with no claims prints no claims line (its stderr is unchanged)" \
    "$([ "$RC" = 0 ] && ! grep -q 'claims:' <<<"$ERR" && echo 0 || echo 1)" "exit=$RC stderr=[${ERR:0:200}]"
printf 'def main()\n    print(2)  # => 1\n    sys.exit(0)\n' > "$W/clexit0.zbr"
run --claims clexit0.zbr
chk "--claims through sys.exit(0) with a failed claim: the summary prints and the exit is 1" \
    "$([ "$RC" = 1 ] && grep -qx 'claims: 1 checked, 0 held, 1 failed, 0 never reached' <<<"$ERR" && echo 0 || echo 1)" "exit=$RC stderr=[${ERR:0:300}]"
printf 'def main()\n    print(1)  # => 1\n    sys.exit(3)\n' > "$W/clexit3.zbr"
run --claims clexit3.zbr
chk "...a program that exits 3 keeps its code, summary printed" \
    "$([ "$RC" = 3 ] && grep -qx 'claims: 1 checked, 1 held, 0 failed, 0 never reached' <<<"$ERR" && echo 0 || echo 1)" "exit=$RC stderr=[${ERR:0:300}]"
printf 'class App\n    static def main()\n        print(1)  # => 1\n' > "$W/clclass.zbr"
run --claims clclass.zbr
chk "...a class main whose claims all hold: exit 0, summary printed" \
    "$([ "$RC" = 0 ] && grep -qx 'claims: 1 checked, 1 held, 0 failed, 0 never reached' <<<"$ERR" && echo 0 || echo 1)" "exit=$RC stderr=[${ERR:0:300}]"
printf 'def main()\n    print(2)  # => 1\n    raise "boom"\n' > "$W/clraise.zbr"
run --claims clraise.zbr
clr="$(grep -E 'boom|^claims:' <<<"$ERR" | tr '\n' ' ')"
chk "...an uncaught error after a failed claim: its message first, then the summary, exit 1" \
    "$([ "$RC" = 1 ] && case "$clr" in *boom*'claims: 1 checked, 0 held, 1 failed'*) echo 0;; *) echo 1;; esac || echo 1)" "exit=$RC stderr=[${ERR:0:300}]"
printf 'def test_a()\n    print(1)  # => 1\n' > "$W/clnomain.zbr"
run --claims clnomain.zbr
chk "--claims on a file with no main is refused by name, pointing at zebra test (exit 2)" \
    "$([ "$RC" = 2 ] && case "$ERR" in *'--claims runs the program'*'run '?'zebra test'*) echo 0;; *) echo 1;; esac || echo 1)" "exit=$RC stderr=[${ERR:0:200}]"
run --claims hello.zbr
chk "--claims on a file with no claim is refused, not reported clean (exit 2)" \
    "$([ "$RC" = 2 ] && case "$ERR" in *'has no claim to check'*) echo 0;; *) echo 1;; esac || echo 1)" "exit=$RC stderr=[${ERR:0:200}]"
for clb in "-c:-c / --check-full" "--single-file:--single-file"; do
    run "${clb%%:*}" --claims claims_run_test.zbr
    chk "--claims with ${clb%%:*} is refused by name (exit 2)" \
        "$([ "$RC" = 2 ] && case "$ERR" in *"--claims cannot be combined with ${clb#*:}"*) echo 0;; *) echo 1;; esac || echo 1)" "exit=$RC stderr=[${ERR:0:200}]"
done
# The V route (this harness builds no V: what the emitted program SAYS is tools/v_check.sh's
# "output claims" row, judged against the Zig route's lines over the same two fixtures). Here:
# the CLI's part. `--claims --target v` writes a program that carries the checks, a plain
# `--target v` writes one that carries none, and the two refusals are the Zig route's words.
clcalls() { cat "$W/$1"/*.v 2>/dev/null | grep -v 'fn zr_claim(' | grep -c 'zr_claim('; }
run --claims --target v --output-dir cl_v_on claims_run_test.zbr
chk "--claims --target v writes the program with a check at each of the root's six claim sites (exit 0)" \
    "$([ "$RC" = 0 ] && [ "$(clcalls cl_v_on)" = 6 ] && echo 0 || echo 1)" "exit=$RC checks=$(clcalls cl_v_on) stderr=[${ERR:0:200}]"
run --target v --output-dir cl_v_off claims_run_test.zbr
chk "...and a plain --target v of the same file writes none (a plain run ignores claims on this route too)" \
    "$([ "$RC" = 0 ] && [ -n "$(ls "$W/cl_v_off"/*.v 2>/dev/null)" ] && [ "$(clcalls cl_v_off)" = 0 ] && echo 0 || echo 1)" "exit=$RC checks=$(clcalls cl_v_off)"
run --claims --target v --output-dir cl_v_nomain clnomain.zbr
chk "--claims --target v on a file with no main: the same refusal, exit 2, no .v written" \
    "$([ "$RC" = 2 ] && [ -z "$(ls "$W/cl_v_nomain"/*.v 2>/dev/null)" ] && case "$ERR" in *'--claims runs the program'*'run '?'zebra test'*) echo 0;; *) echo 1;; esac || echo 1)" "exit=$RC stderr=[${ERR:0:200}]"
run --claims --target v --output-dir cl_v_none hello.zbr
chk "--claims --target v on a file with no claim: the same refusal, exit 2, no .v written" \
    "$([ "$RC" = 2 ] && [ -z "$(ls "$W/cl_v_none"/*.v 2>/dev/null)" ] && case "$ERR" in *'has no claim to check'*) echo 0;; *) echo 1;; esac || echo 1)" "exit=$RC stderr=[${ERR:0:200}]"

echo
printf '  %s passed, %s pinned (known-broken), %s FAILED\n' "$pass" "$xfail" "$fail"
if [ "$fail" -eq 0 ]; then
    echo "cli-check: PASS — $pass assertion(s), $xfail pin(s)"
    exit 0
fi
[ "$xpass" -gt 0 ] && echo "  NOTE: $xpass pin(s) started passing — that is a FIX to promote, not a break." >&2
echo "cli-check: $fail FAILED" >&2
exit 1
