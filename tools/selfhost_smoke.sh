#!/usr/bin/env bash
# selfhost_smoke.sh — quick sanity check for the selfhost compiler pipeline.
#
# Runs zebra.exe (the selfhost primary binary) through --emit-zig on a small
# set of representative fixtures.  Each test passes if the emit exits 0 (full
# lex→parse→resolve→TC→codegen pipeline succeeded).  No Zig compilation is
# performed so this runs fast (~0.5–2 s per test, shared Zig cache).
#
# BLIND SPOT: because it only --emit-zig's, it CANNOT catch emitted Zig that fails
# to compile (stale stdlib APIs, codegen bugs). To check that the emitted Zig actually
# compiles, run the independent witness: JOBS=3 bash tools/compile_check.sh
# (See CLAUDE.md "Verification gates".)
#
# Called by: `zig build test` (via the selfhost_smoke build step).
# Also safe to run manually: bash tools/selfhost_smoke.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$SCRIPT_DIR/.." && pwd)"
source "$REPO/tools/zig_toolchain.sh"   # the PINNED zig, also when run standalone: on 2026-10-19 a
# standalone smoke ran the shared ~/.zvm/bin 0.16 and passed a fixture the tier (0.17) failed
cd "$REPO"

ZEBRA="$REPO/zig-out/bin/zebra.exe"; [ -x "$ZEBRA" ] || ZEBRA="$REPO/zig-out/bin/zebra"
if [[ ! -x "$ZEBRA" ]]; then
    echo "selfhost_smoke: $ZEBRA missing. Run 'zig build' first." >&2
    exit 1
fi

# Per-process scratch dir. Two concurrent runs used to share "/tmp/selfhost-smoke",
# which each one rm -rf's at startup and clears between tests — so running smoke
# twice at once made tests fail for no reason and looked exactly like a real
# regression. $$ keeps concurrent invocations independent.
TMPDIR_OUT="/tmp/selfhost-smoke-$$"
# BUG-302 for the smoke suite (2026-10-20): every compiler run that builds through zig goes
# through zbr_run_retrying, which retries ONLY zig failing to read its own installation.
source "$REPO/tools/zig_build_lib.sh"
export ZBR_RUN_RETRY_FILE="$TMPDIR_OUT/infra-retries"
rm -rf "$TMPDIR_OUT"
mkdir -p "$TMPDIR_OUT"
trap 'rm -rf "$TMPDIR_OUT"' EXIT

PASS=0
FAIL=0

smoke() {
    local zbr="$1"
    local label
    label="$(basename "$zbr" .zbr)"
    if zbr_run_retrying "$ZEBRA" --emit-zig "$zbr" --output-dir "$TMPDIR_OUT" >/dev/null 2>"$TMPDIR_OUT/smoke-err"; then
        echo "  PASS: $label"
        PASS=$((PASS + 1))
    else
        echo "  FAIL: $label" >&2
        grep -v "^wrote \|^compiling:\|^ *parsing\|^ *parsed\|^ *resolved" "$TMPDIR_OUT/smoke-err" >&2 || true
        FAIL=$((FAIL + 1))
    fi
    # Clear between tests so dep files don't bleed across
    rm -f "$TMPDIR_OUT"/*.zig
}

# Emit with --turbo and verify no contract strings appear in the generated Zig.
smoke_turbo() {
    local zbr="$1"
    local label
    label="$(basename "$zbr" .zbr)_turbo"
    if zbr_run_retrying "$ZEBRA" --turbo --emit-zig "$zbr" --output-dir "$TMPDIR_OUT" >/dev/null 2>"$TMPDIR_OUT/smoke-err"; then
        local zig_out="$TMPDIR_OUT/$(basename "$zbr" .zbr).zig"
        if grep -qE "_check_invariant|require failed|ensure failed" "$zig_out" 2>/dev/null; then
            echo "  FAIL: $label (contract strings found in turbo output)" >&2
            grep -E "_check_invariant|require failed|ensure failed" "$zig_out" >&2 || true
            FAIL=$((FAIL + 1))
        else
            echo "  PASS: $label"
            PASS=$((PASS + 1))
        fi
    else
        echo "  FAIL: $label (emit failed)" >&2
        grep -v "^wrote \|^compiling:\|^ *parsing\|^ *parsed\|^ *resolved" "$TMPDIR_OUT/smoke-err" >&2 || true
        FAIL=$((FAIL + 1))
    fi
    rm -f "$TMPDIR_OUT"/*.zig
}


# Emit with a GUI backend and assert a substring in the generated Zig. Exists for
# BUG-229: the tui scaffold declares `_tui_env` and must ASSIGN it, and that is a static
# fact about emitted text — no build, no terminal, no human. The GUI paths are otherwise
# ungated, so the cheap half is worth taking.
smoke_gui_emit_contains() {
    local zbr="$1"; local backend="$2"; local expected="$3"
    local label; label="$(basename "$zbr" .zbr)_${backend}emit"
    local zig_out="$TMPDIR_OUT/$(basename "$zbr" .zbr).zig"
    if zbr_run_retrying "$ZEBRA" --emit-zig --gui-backend="$backend" "$zbr" --output-dir "$TMPDIR_OUT" >/dev/null 2>&1; then
        if grep -qF -- "$expected" "$zig_out" 2>/dev/null; then
            echo "  PASS: $label"; PASS=$((PASS + 1))
        else
            echo "  FAIL: $label (emitted Zig lacks '$expected')" >&2; FAIL=$((FAIL + 1))
        fi
    else
        echo "  FAIL: $label (emit failed)" >&2; FAIL=$((FAIL + 1))
    fi
    rm -f "$TMPDIR_OUT"/*.zig
}

# A PIN for a fixture whose backend is REFUSED (tui since the Zig 0.17 move): the emit must
# fail and name the reason. It passes while the refusal stands and FAILS the day the backend
# returns -- the signal to restore the fixture's real check (left in a comment at the call).
smoke_gui_refused() {
    local zbr="$1"; local backend="$2"; local reason="$3"
    local label; label="$(basename "$zbr" .zbr)_${backend}pin"
    if ! zbr_run_retrying "$ZEBRA" --emit-zig --gui-backend="$backend" "$zbr" --output-dir "$TMPDIR_OUT" >/dev/null 2>"$TMPDIR_OUT/refused.err" \
       && grep -qF -- "$reason" "$TMPDIR_OUT/refused.err"; then
        echo "  PASS: $label ($backend refused naming '$reason' -- restore the real check when it returns)"; PASS=$((PASS + 1))
    else
        echo "  FAIL: $label -- $backend was NOT refused as pinned: if it is back, restore this fixture's real check" >&2; FAIL=$((FAIL + 1))
    fi
    rm -f "$TMPDIR_OUT"/*.zig "$TMPDIR_OUT/refused.err"
}

# Run `zebra test` and check all tests pass (exit 0, no FAIL lines in output).
smoke_test() {
    local zbr="$1"
    local label
    label="$(basename "$zbr" .zbr)_test"
    if zbr_run_retrying "$ZEBRA" test "$zbr" >"$TMPDIR_OUT/smoke-test-out" 2>&1; then
        if grep -qF "FAIL:" "$TMPDIR_OUT/smoke-test-out"; then
            echo "  FAIL: $label (some tests failed)" >&2
            cat "$TMPDIR_OUT/smoke-test-out" >&2
            FAIL=$((FAIL + 1))
        else
            echo "  PASS: $label"
            PASS=$((PASS + 1))
        fi
    else
        echo "  FAIL: $label (exit non-zero)" >&2
        grep -v "^compiling:\|^ *parsing\|^ *parsed\|^ *resolved\|^wrote " "$TMPDIR_OUT/smoke-test-out" >&2 || true
        FAIL=$((FAIL + 1))
    fi
    rm -f "$TMPDIR_OUT"/*.zig
}

# BUG-386: run `zebra test` on a fixture that is EXPECTED to have failing tests, and
# assert (a) the given verdict substring appears and (b) the run reached its summary
# line -- i.e. a failing assert produced a verdict instead of killing the process.
smoke_test_verdicts() {
    local zbr="$1"
    local expected="$2"
    local label
    label="$(basename "$zbr" .zbr)"
    zbr_run_retrying "$ZEBRA" test "$zbr" >"$TMPDIR_OUT/smoke-test-out" 2>&1 || true
    if grep -qF -- "$expected" "$TMPDIR_OUT/smoke-test-out" && grep -qE "^[0-9]+ passed, [0-9]+ failed" "$TMPDIR_OUT/smoke-test-out"; then
        echo "  PASS: $label"
        PASS=$((PASS + 1))
    else
        echo "  FAIL: $label (expected verdict '$expected' AND a summary line)" >&2
        grep -v "^compiling:\|^ *parsing\|^ *parsed\|^ *resolved\|^wrote " "$TMPDIR_OUT/smoke-test-out" >&2 || true
        FAIL=$((FAIL + 1))
    fi
    rm -f "$TMPDIR_OUT"/*.zig
}

# Emit-only fixture that must emit successfully but whose emitted Zig must CONTAIN
# a given substring. Used for codegen guards that are lowered to `@compileError`
# rather than rejected by the Zebra front end (e.g. BUG-215 indexOf arity, and the
# `<<-` / `<-` mixup in genCopyOut) — the front end has no stdlib arity table, so
# the guard fires when Zig compiles the emitted program.
smoke_emit_contains() {
    local zbr="$1"
    local expected="$2"
    local label
    label="$(basename "$zbr" .zbr)_emit"
    local zig_out="$TMPDIR_OUT/$(basename "$zbr" .zbr).zig"
    if zbr_run_retrying "$ZEBRA" --emit-zig "$zbr" --output-dir "$TMPDIR_OUT" >/dev/null 2>&1; then
        if grep -qF -- "$expected" "$zig_out"; then
            echo "  PASS: $label"
            PASS=$((PASS + 1))
        else
            echo "  FAIL: $label (expected '$expected' in emitted Zig)" >&2
            FAIL=$((FAIL + 1))
        fi
    else
        echo "  FAIL: $label (emit failed)" >&2
        FAIL=$((FAIL + 1))
    fi
    rm -f "$TMPDIR_OUT"/*.zig
}

# Run a fixture expected to COMPILE (exit 0) but emit a specific warning substring
# on stderr. Used for non-fatal diagnostics (e.g. BUG-142 arg-count warnings).
smoke_warn() {
    local zbr="$1"
    local expected_msg="$2"
    local label
    label="$(basename "$zbr" .zbr)_warn"
    if zbr_run_retrying "$ZEBRA" --emit-zig "$zbr" --output-dir "$TMPDIR_OUT" >/dev/null 2>"$TMPDIR_OUT/smoke-err"; then
        if grep -qF -- "$expected_msg" "$TMPDIR_OUT/smoke-err"; then
            echo "  PASS: $label"
            PASS=$((PASS + 1))
        else
            echo "  FAIL: $label (compiled but warning missing: $expected_msg)" >&2
            grep -v "^compiling:\|^ *parsing\|^ *parsed\|^ *resolved" "$TMPDIR_OUT/smoke-err" >&2 || true
            FAIL=$((FAIL + 1))
        fi
    else
        echo "  FAIL: $label (expected compile success, got non-zero exit)" >&2
        FAIL=$((FAIL + 1))
    fi
    rm -f "$TMPDIR_OUT"/*.zig
}

# Run a fixture expected to fail at build/run, asserting a Zebra-term message in
# stderr AND that no generated-`.zig:` path leaks (audit #4 humanization).
smoke_run_fail() {
    local zbr="$1"
    local expected_msg="$2"
    local label
    label="$(basename "$zbr" .zbr)_runfail"
    local got
    if got=$(zbr_run_retrying "$ZEBRA" "$zbr" 2>&1); then
        echo "  FAIL: $label (expected failure, got exit 0)" >&2
        FAIL=$((FAIL + 1))
    else
        if grep -qF -- "$expected_msg" <<<"$got" && ! grep -q "\.zig:" <<<"$got"; then
            echo "  PASS: $label"
            PASS=$((PASS + 1))
        else
            echo "  FAIL: $label (message missing or .zig leaked)" >&2
            echo "$got" | grep -v "^compiling:\|^ *parsing\|^ *parsed\|^ *resolved\|^wrote " | tail -6 >&2 || true
            FAIL=$((FAIL + 1))
        fi
    fi
}

# Like smoke_run_fail, but asserts the message appears EXACTLY ONCE.
#
# BUG-285: statements are walked twice and both passes inferred an un-annotated `var`'s
# init, so every inferExpr diagnostic printed twice -- for a var-init only. `grep -qF`
# is true for one occurrence and for two, which is why smoke_run_fail passed happily
# throughout and the duplication was found by a person reading output rather than by a
# gate. Multiplicity needs its own assertion; this is it.
smoke_run_fail_once() {
    local zbr="$1"
    local expected_msg="$2"
    local label
    label="$(basename "$zbr" .zbr)_runfail_once"
    local got n
    if got=$(zbr_run_retrying "$ZEBRA" "$zbr" 2>&1); then
        echo "  FAIL: $label (expected failure, got exit 0)" >&2
        FAIL=$((FAIL + 1))
        return
    fi
    n=$(echo "$got" | grep -cF -- "$expected_msg" || true)   # grep -c exits 1 on a count of 0; under set -e that killed smoke
    if [[ "$n" -eq 1 ]] && ! grep -q "\.zig:" <<<"$got"; then
        echo "  PASS: $label"
        PASS=$((PASS + 1))
    else
        echo "  FAIL: $label (expected the message exactly ONCE, got $n; or .zig leaked)" >&2
        echo "$got" | grep -v "^compiling:\|^ *parsing\|^ *parsed\|^ *resolved\|^wrote " | tail -6 >&2 || true
        FAIL=$((FAIL + 1))
    fi
}

# Run a fixture expected to FAIL TC with a specific diagnostic substring in stderr.
smoke_tc_fail() {
    local zbr="$1"
    local expected_msg="$2"
    local label
    label="$(basename "$zbr" .zbr)"
    if zbr_run_retrying "$ZEBRA" --emit-zig "$zbr" --output-dir "$TMPDIR_OUT" >/dev/null 2>"$TMPDIR_OUT/smoke-err"; then
        echo "  FAIL: $label (expected TC failure, got exit 0)" >&2
        FAIL=$((FAIL + 1))
    else
        if grep -qF -- "$expected_msg" "$TMPDIR_OUT/smoke-err"; then
            echo "  PASS: $label"
            PASS=$((PASS + 1))
        else
            echo "  FAIL: $label (wrong/missing diagnostic)" >&2
            echo "    expected substring: $expected_msg" >&2
            grep -v "^compiling:\|^ *parsing\|^ *parsed\|^ *resolved" "$TMPDIR_OUT/smoke-err" >&2 || true
            FAIL=$((FAIL + 1))
        fi
    fi
    rm -f "$TMPDIR_OUT"/*.zig
}

# smoke_tc_fail, plus a substring that must NOT appear: a CASCADE pin. The expected message
# is required first, so an absence is only evidence once the run is known to have reported
# (two empty logs satisfy every absence test).
smoke_tc_fail_without() {
    local zbr="$1"
    local expected_msg="$2"
    local forbidden_msg="$3"
    local label
    label="$(basename "$zbr" .zbr)_without"
    if zbr_run_retrying "$ZEBRA" --emit-zig "$zbr" --output-dir "$TMPDIR_OUT" >/dev/null 2>"$TMPDIR_OUT/smoke-err"; then
        echo "  FAIL: $label (expected TC failure, got exit 0)" >&2
        FAIL=$((FAIL + 1))
    elif ! grep -qF -- "$expected_msg" "$TMPDIR_OUT/smoke-err"; then
        echo "  FAIL: $label (wrong/missing diagnostic)" >&2
        echo "    expected substring: $expected_msg" >&2
        FAIL=$((FAIL + 1))
    elif grep -qF -- "$forbidden_msg" "$TMPDIR_OUT/smoke-err"; then
        echo "  FAIL: $label (a cascade it must not print)" >&2
        echo "    forbidden substring: $forbidden_msg" >&2
        grep -F -- "$forbidden_msg" "$TMPDIR_OUT/smoke-err" >&2 || true
        FAIL=$((FAIL + 1))
    else
        echo "  PASS: $label"
        PASS=$((PASS + 1))
    fi
    rm -f "$TMPDIR_OUT"/*.zig
}

# Verify that a file with multiple parse errors reports ALL of them (not just the first).
# Takes two expected error substrings; both must appear in the compiler's stderr.
smoke_multi_parse_fail() {
    local zbr="$1"
    local expected1="$2"
    local expected2="$3"
    local label
    label="$(basename "$zbr" .zbr)"
    if zbr_run_retrying "$ZEBRA" --emit-zig "$zbr" --output-dir "$TMPDIR_OUT" >/dev/null 2>"$TMPDIR_OUT/smoke-err"; then
        echo "  FAIL: $label (expected parse failures, got exit 0)" >&2
        FAIL=$((FAIL + 1))
    else
        local ok=1
        if ! grep -qF -- "$expected1" "$TMPDIR_OUT/smoke-err"; then
            echo "  FAIL: $label (first parse error missing: $expected1)" >&2
            ok=0
        fi
        if ! grep -qF -- "$expected2" "$TMPDIR_OUT/smoke-err"; then
            echo "  FAIL: $label (second parse error missing: $expected2)" >&2
            ok=0
        fi
        if [[ $ok -eq 1 ]]; then
            echo "  PASS: $label"
            PASS=$((PASS + 1))
        else
            grep -v "^compiling:\|^ *parsing\|^ *parsed\|^ *resolved" "$TMPDIR_OUT/smoke-err" >&2 || true
            FAIL=$((FAIL + 1))
        fi
    fi
    rm -f "$TMPDIR_OUT"/*.zig
}

echo "── Selfhost smoke tests (emit-zig pipeline)"

# Pure arithmetic / branching
smoke test/branch_edge_test.zbr
smoke test/branch_range_test.zbr

# Language features
smoke test/arena_scope_test.zbr
smoke test/allocate_slice4_test.zbr
smoke test/allocate_slice5_test.zbr
smoke test/char_tostring_test.zbr
smoke test/interp_tostring_test.zbr
smoke test/string_format_test.zbr

# Cross-module dep graph walk
smoke test/crossmod_arith_test.zbr
smoke test/crossmod_types_test.zbr
smoke test/crossmod_struct_pat_test.zbr
smoke test/crossmod_hatopt_test.zbr
smoke test/crossmod_optret_test.zbr
# BUG-158: exposed cross-module module vars (scalar + class-instance singleton).
smoke test/crossmod_modvar_test.zbr

# Struct + union features
smoke test/ctor_arg_ref_test.zbr
smoke test/dispatch_diag.zbr

# Lambda capture
smoke test/any_all_test.zbr

# Contracts
smoke test/contract_require.zbr
smoke test/contract_invariant.zbr
# Generic class + invariant — Zig-backend fix: genGenericClass now threads owner_invariants.
# Selfhost emits-zig exits 0 (pipeline succeeds); full binary is verified via bootstrap path.
smoke test/generic_invariant_test.zbr

# Type-directed HashMap.set() → .put() rewrite; user-defined .set() must pass through unchanged.
smoke test/hashmap_set_test.zbr

# BUG-029: this.field = HashMap() with non-int value type must use field type as hint.
smoke test/hashmap_this_field_test.zbr
# BUG-030: param.field.contains(key) on HashMap must emit .contains(), not List idiom.
smoke test/hashmap_param_field_test.zbr
# HashMap.remove() and HashMap.count() without type annotation (infer from init expr).
smoke test/hashmap_remove_test.zbr
# BUG-094: for k, v in HashMap — all 4 used/unused permutations must emit valid Zig.
smoke test/bug094_hashmap_kv_test.zbr

# BUG-002: guard/try error propagation — verified via try/catch round-trip.
smoke test/guard_test.zbr
smoke test/try_postfix_test.zbr

# BUG-079: method chaining on struct temporaries (auto-hoist in genLocalVar).
smoke test/method_chain_test.zbr

# for-else: Python-style else block runs when no break occurred.
smoke test/for_else_test.zbr

# Named/default parameters: named args + reordering + default insertion.
smoke test/named_default_test.zbr

# Optional-unwrap: `if x as n` and `if x is C as n` binding forms.
smoke test/if_unwrap_test.zbr

# Interface vtable struct: fat-pointer + VTable + check() conformance verifier.
smoke test/interface_test.zbr

# BUG-083 fix: genGenericClass now emits comptime { IFoo.check(@This()); }.
smoke test/generic_iface_test.zbr

# Generic toString() dispatch: user-defined toString() on Box(T)/Pair(A,B) should
# call the method directly, not fall back to std.fmt.allocPrint("{}", .{obj}).
smoke test/generic_tostring_test.zbr

# `in [...]` membership test on a literal (BUG-565: once spelled `@[...]`).
smoke test/array_in_test.zbr

# Float suffix literals: 1.5_f32, 2.5_f64, 0.5f32, 3.0f64 → @as(fNN, val).
smoke test/float_suffix_test.zbr

# ensure without old: defer block checks post-state condition.
smoke test/contract_ensure_test.zbr
# ensure + old: snapshot pre-call value, check post-state with _old_N.
# The run-and-compare upgrade for this one lives further down, with the other BUG-292
# registrations -- `smoke_run` is not DEFINED until line ~590, and bash resolves a
# function at call time, so a smoke_run call up here is "command not found".
smoke test/contract_old_test.zbr
# ensure + old nested in compound expr (array_lit): regression for collectAndEmitOldSnapshots.
smoke test/contract_old_compound_test.zbr
# ensure + result: post-condition references the function's return value.
smoke test/contract_result_test.zbr
# ensure + result on throws function: BUG-087 — defer must not fire on error path.
smoke test/contract_result_throws_test.zbr
# ensure on void function with implicit fall-off return: defer must still fire.
smoke test/contract_ensure_falloff_test.zbr
# ensure with `result` member access: TC must infer result's return type
# so result.len, result.startsWith, etc. emit correct codegen.
smoke test/contract_result_member_test.zbr
# result/old as plain identifiers outside ensure (context-sensitive keyword test).
# contract_ident_test moved DOWN to the smoke_run block (smoke_run is not defined
# until later in this file, and bash resolves a function at call time).

# Class-level (shared/static) var fields: pub var in Zig, read/write by class name.
smoke test/shared_var_test.zbr

# Postfix catch: expr catch fallback (no binding form).
smoke test/catch_inline_test.zbr

# Top-level def main() without class/static wrapper.
smoke test/toplevel_main_test.zbr

# --turbo: require/ensure/invariant must be absent from generated Zig.
smoke_turbo test/turbo_test.zbr

# Struct field pattern matching in branch: `on Point(x: 0, y: 0)`.
smoke test/branch_struct_test.zbr

# Json.parseStrict + @reflectable: type-safe JSON deserialization with hard-error
# gates for non-@reflectable / non-primitive fields.
smoke test/json_parse_strict_test.zbr
# Probes parseStrict in TC-sensitive shapes (typed assignment, typed param,
# direct-to-if-binding) — selfhost has no Json TC arm, so this guards against
# a future codegen change making TC inference necessary.
smoke test/json_parse_strict_tc_test.zbr

# Dir.walk: recursive file-tree enumeration.
smoke test/dir_walk_test.zbr

# BUG-088: def-level try/catch in non-void return function must not implicitly fall off.
# BUG-088 moved DOWN to the smoke_run block — `smoke_run` is not defined until later in
# this file, and bash resolves a function at call time, so invoking it here fails with
# "command not found" and aborts the whole suite mid-run.

# @profile method attribute: wraps body with _profile_start/defer _profile_end.
smoke test/profile_attr_test.zbr

# g.lowLevel sub-API: DrawList drawing + position queries + layout helpers.
smoke test/lowlevel_smoke_test.zbr

# BUG-116: char method dispatch (isAlpha/isDigit/isWhitespace/isUpper/isLower/toUpper/toLower).
smoke test/bug116_char_methods_test.zbr
# BUG-117: List.join(sep) — swap inverted args to std.mem.join (separator first, list.items second).
smoke test/bug117_list_join_test.zbr
# BUG-118: plain struct construction → struct literal (no cue init means no .init() method).
smoke test/bug118_struct_ctor_test.zbr
# BUG-091: List/HashMap params mutated inside body emit *ArrayList and call site takes &.
smoke test/bug091_list_param_test.zbr
smoke test/bug091_dispatch_test.zbr
# BUG-092: typed `var lines: List(str) = s.split(sep)` auto-collects SplitIterator.
smoke test/bug092_split_to_list_test.zbr
# BUG-097: *ArrayList chain calls — Case 1 (ptr→ptr, no &) and Case 2 (ptr→value, .* deref).
smoke test/bug097_ptr_param_chain_test.zbr
# BUG-090: for n in Reflect.fieldNames(obj) — loop var element type is now str (not unknown).
smoke test/bug090_reflect_fieldnames_test.zbr
# BUG-089: mixin method return type inferred correctly; count() guard avoids .items.len heuristic.
smoke test/bug089_mixin_method_test.zbr
# BUG-096: List(SomeClass)() constructor — genTypeFromExpr must emit *ClassName for class type args.
smoke test/bug096_list_class_ctor_test.zbr
# BUG-093: s.len emits @as(i64,@intCast()) — matches QUICKSTART int contract.
smoke test/bug093_strlen_test.zbr

# Tuple/multi-return: (int,int) return type + var (x,y) = f() destructure + .0/.1 index.
smoke test/tuple_smoke_test.zbr

# For-loop tuple destructuring: `for a, b in List((T1, T2))` + where clause + HashMap regression.
smoke test/for_tuple_test.zbr

# Guarded for-in (`for x in list if cond`) and List.find(pred).
smoke test/for_in_guard_test.zbr

# Chained comparisons: a < b < c desugars to labeled-block and-chain.
smoke test/chained_cmp_test.zbr
# unless/until: parser-level desugar to if-not / while-not.
smoke test/unless_until_test.zbr
# A2: File.modtime → int? (nil on missing, not -1 sentinel).
smoke test/modtime_optional_test.zbr
# Profile stdlib: start/stop/report/dump_folded/reset (stack-based instrumentation).
smoke test/profile_test.zbr

# Stdlib additions: Math, Base64, String methods, Hash, File, misc (sys/Random/Path).
smoke test/stdlib_math_test.zbr
smoke test/stdlib_base64_test.zbr
smoke test/stdlib_str_test.zbr
smoke test/stdlib_hash_test.zbr
smoke test/stdlib_file_test.zbr
smoke test/stdlib_misc_test.zbr
smoke test/stdlib_path_test.zbr
smoke test/datetime_inzone_test.zbr
# Combined integration test: all stdlib additions together.
smoke test/stdlib_additions_test.zbr

# Scripting tools: first Zebra port of an escape-hatch guard script.
smoke tools/escape_hatches_check.zbr
# Scripting tool #1: strip invisible glyphs (U+FEFF / U+FE0F) from book .md files.
smoke tools/book_strip_invisibles.zbr
# Scripting tool #2: class Main → top-level def sweep.
smoke tools/sweep_class_main.zbr
# Scripting tool #3: migrate `as T` type-annotation syntax to `: T`.
smoke tools/migrate_colon_syntax.zbr
# Scripting tool #4: convert single-arm branch-on-as+else-pass to if-is-as form.
smoke tools/branch_to_if_is.zbr
# SIMD vector types: f32x8, i32x4, etc.
smoke test/simd_test.zbr

# Design c: `^ClassName` is rejected — a class is already a reference.
smoke_tc_fail test/bug078_double_box_test.zbr "a class is already a reference"

# Phase 2 TC diagnostics: bidirectional inference error fixtures.
# These must FAIL compilation with a "type mismatch" substring in stderr.
smoke_tc_fail test/tc_mismatch_var_test.zbr "type mismatch"
smoke_tc_fail test/tc_mismatch_return_test.zbr "type mismatch"
# BUG-288 batch 2: a COMPOUND expression must be able to say WHERE. These pin the
# same guarantee batch 1 gave literals, for an operator expression and a call --
# two fixtures rather than one because binary derives its span from an operand and
# a call from its callee, so a fix to either does not imply the other. Registering
# them is what puts them in lint_diag_columns' derived candidate set; before that
# gate could see this shape at all, it was measurable only in an ad-hoc shell probe.
smoke_tc_fail test/bug288_binary_span_fail.zbr "type mismatch"
# BUG-319 / BUG-330: three unsupported string operations that used to leak a ZIG
# internal instead of refusing. Each pins the full coordinate, not just the message.
smoke_tc_fail test/bug319_str_at_refusal_test.zbr "bug319_str_at_refusal_test.zbr:3:13: error: 'str' has no 'at'"
smoke_tc_fail test/bug319_str_assign_refusal_test.zbr "bug319_str_assign_refusal_test.zbr:3:5: error: strings are immutable"
smoke_tc_fail test/bug330_str_forin_refusal_test.zbr "bug330_str_forin_refusal_test.zbr:3:5: error: cannot iterate a 'str' directly"
smoke_tc_fail test/bug288_call_span_fail.zbr "type mismatch"
# with/guard/arena_scope body coverage (checkStmts recursion extension).
smoke_tc_fail test/tc_mismatch_with_test.zbr "type mismatch"
smoke_tc_fail test/tc_mismatch_guard_test.zbr "type mismatch"

# Phase 3 TC diagnostics: call-arg type checking.
# Positive: correct primitive arg types must compile clean.
smoke test/tc_call_match_test.zbr
# Negative: wrong primitive arg type must fail with "type mismatch".
smoke_tc_fail test/tc_mismatch_call_test.zbr "type mismatch"

# Phase 3C TC diagnostics: named-type / interface conformance checking.
# Positive: class implementing interface assigned to interface-typed var must compile clean.
smoke test/tc_iface_match_test.zbr
# Negative: class not implementing interface must fail with "type mismatch".
smoke_tc_fail test/tc_iface_mismatch_test.zbr "type mismatch"
# i→i: interface assigned to a parent interface it extends.
smoke test/tc_iface_i2i_match_test.zbr
# i→i mismatch: interface assigned to unrelated interface must fail.
smoke_tc_fail test/tc_iface_i2i_mismatch_test.zbr "type mismatch"
# Transitive: class → IFoo → IBase, assigned to IBase.
smoke test/tc_iface_transitive_match_test.zbr
# Transitive mismatch: chain does not reach target interface.
smoke_tc_fail test/tc_iface_transitive_mismatch_test.zbr "type mismatch"
# Generic class instance assigned to interface-typed var.
smoke test/tc_iface_generic_match_test.zbr
# Generic class that does not implement the interface must fail.
smoke_tc_fail test/tc_iface_generic_mismatch_test.zbr "type mismatch"

# `zebra test` subcommand: assert (one form since 2026-09-15) + test runner.
smoke_test test/test_module_test.zbr

# Random instance form (A3, #216): Random.new(seed) → independent PRNG stream;
# verifies determinism + range bounds via the `zebra test` runner.
smoke_test test/random_instance_test.zbr

# `expr to!` removed (#218): force-unwrap is `expr!`. `to!` must no longer parse.
smoke_tc_fail test/to_bang_removed_test.zbr "'to'"
# §28b step 5: implicit error propagation (a throws call without `?`) is now rejected.
smoke_tc_fail test/fail_fixtures/implicit_try_rejected_test.zbr "throws call needs"

# `print X` statement form removed (#220): print is a function `print(X)`.
smoke_tc_fail test/print_stmt_removed_test.zbr "expected '('"

# BUG-199: a leading non-`static` modifier on a bad top-level decl used to hang the
# selfhost parser (error-recovery no-progress loop). Must reject fast, not hang.
smoke_tc_fail test/bug199_recovery_hang_test.zbr "unexpected top-level token"

# G2 FU1: only struct/class may be body-less (marker types). interface/mixin/extend/enum
# require a body; a zero-variant enum is degenerate. See grammar.txt MemberBlockOpt.
smoke_tc_fail test/empty_interface_rejected_test.zbr "must have a body"
smoke_tc_fail test/bug919_extend_implements_rejected_test.zbr "adds methods only -- it takes no"
smoke_tc_fail test/bug919_extend_is_rejected_test.zbr "adds methods only -- it takes no"
smoke_tc_fail test/bug914_class_paren_parent_rejected_test.zbr "which hides the type"
smoke_tc_fail test/bug914_class_paren_parent_rejected_test.zbr "Zebra has no class inheritance"
smoke_tc_fail test/bug922_class_paren_iface_rejected_test.zbr "which hides the type"
smoke_tc_fail test/bug925_struct_type_param_rejected_test.zbr "a struct takes no type parameters"
smoke_tc_fail test/bug915_elif_rejected_test.zbr "in Zebra: write"
smoke_tc_fail test/bug918_missing_return_check_test.zbr "declared to return int but can reach the end of its body"
smoke_tc_fail test/empty_enum_rejected_test.zbr "must have at least one variant"

# BUG-200: a deeply-nested expression must raise a clean diagnostic, not segfault the
# recursive-descent parser (parseExpr depth guard). Also a hang/crash guard for smoke.
smoke_tc_fail test/bug200_deep_nesting_test.zbr "nested too deeply"

# Size unified on `.len` (#219): List.len, HashMap.len, maintained `len` field on
# a user class; `str.count(sub)` substring method preserved.
smoke_test test/len_size_test.zbr

# BUG-144: a List param forwarded by bare ident to a mutating callee must emit as
# `*ArrayList` (transitive addr-of). Regression for the cursor/accumulator pattern.
smoke_test test/transitive_list_param_test.zbr

# BUG-145: `for x in f()?` — for-in over a `?`-propagated throws-call must
# parenthesize the try-expr before `.items`: `(try f()).items`.
smoke_test test/forin_throws_test.zbr

# BUG-146: str.tryInt()/tryFloat() return nil (not 0) on parse failure.
smoke_test test/try_parse_test.zbr

# BUG-148: member chained on a HashMap fetch (m.fetch(k).at(i)) compiles via `.?`.
smoke_test test/hashmap_fetch_chain_test.zbr
# BUG-368: a test fn that raises nothing (plain `assert`, `pass`) is void, and the
# harness could not call it. Mixed void/raising, top-level and class-static.
smoke_test test/bug368_plain_assert_test_fn_test.zbr
# BUG-539: the `zebra test` entry initialises the file's dependencies (a dep's module-level
# List/HashMap was `undefined` and the first test touching it crashed).
smoke_test test/bug539_test_entry_test.zbr
# 2026-09-15: assert_eq/ne/true/false freed; plain `assert a == b` names both operands on
# failure, for every primitive kind AND for two sides the checker could not type (decided
# by type at runtime, as the old helper did). One deliberately failing test pins the text.
smoke_test_verdicts test/assert_operands_test.zbr "FAIL: test_shows_operands: assert failed at test/assert_operands_test.zbr:38: left == right -- left: 3, right: 4"
smoke_test_verdicts test/assert_operands_test.zbr "4 passed, 1 failed"
# BUG-369: an unknown method on a builtin receiver is a Zebra refusal, not a Zig error
# about generated code; the _ok control runs one call per real method family.
smoke_tc_fail test/bug369_str_unknown_method_fail.zbr "'str' has no method 'frobnicate'"
smoke_tc_fail test/bug369_list_unknown_method_fail.zbr "'List' has no method 'first'"
smoke_tc_fail test/bug369_container_unknown_method_fail.zbr "'HashMap' has no method 'frob'"
smoke_tc_fail test/bug369_container_unknown_method_fail.zbr "'Set' has no method 'frob'"
smoke_tc_fail test/bug369_container_unknown_method_fail.zbr "'JsonValue' has no method 'frob'"

# Multi-error parse recovery: two parse errors must both appear in the output.
smoke_multi_parse_fail test/multi_parse_error_test.zbr ":3:9:" ":7:9:"

# Run a fixture (compile + execute) and check its stdout contains the expected
# substring. (The comment above it said "via the bootstrap compiler" until 2026-09-16;
# it has run $ZEBRA, the selfhost, since the Phase 22 cutover.)
smoke_run() {
    local zbr="$1"
    local expected="$2"
    local label
    label="$(basename "$zbr" .zbr)_run"
    local got
    if got=$(zbr_run_retrying "$ZEBRA" "$zbr" 2>&1); then
        if grep -qF -- "$expected" <<<"$got"; then
            echo "  PASS: $label"
            PASS=$((PASS + 1))
        else
            echo "  FAIL: $label (expected '$expected' in output)" >&2
            echo "    got: $got" >&2
            FAIL=$((FAIL + 1))
        fi
    else
        echo "  FAIL: $label (non-zero exit)" >&2
        echo "$got" >&2
        FAIL=$((FAIL + 1))
    fi
}

# Like smoke_run, but asserts the message appears EXACTLY ONCE in a run that SUCCEEDS --
# the passing-program twin of smoke_run_fail_once. (BUG-716 follow-up: an open refused by a
# lock printed `sqlite: open failed` once per pragma; `grep -qF` cannot tell one from two.)
smoke_run_once() {
    local zbr="$1"
    local expected="$2"
    local label
    label="$(basename "$zbr" .zbr)_run_once"
    local got n
    if ! got=$(zbr_run_retrying "$ZEBRA" "$zbr" 2>&1); then
        echo "  FAIL: $label (non-zero exit)" >&2
        echo "$got" | tail -6 >&2
        FAIL=$((FAIL + 1))
        return
    fi
    n=$(echo "$got" | grep -cF -- "$expected" || true)   # grep -c exits 1 on a count of 0; under set -e that killed smoke
    if [[ "$n" -eq 1 ]]; then
        echo "  PASS: $label"
        PASS=$((PASS + 1))
    else
        echo "  FAIL: $label (expected '$expected' exactly ONCE, got $n)" >&2
        echo "$got" | grep -F -- "$expected" >&2 || true
        FAIL=$((FAIL + 1))
    fi
}

# smoke_quine <zbr> -- the program's STDOUT must equal its own source, byte for byte
# (`cmp`, so a trailing newline counts). A substring check cannot prove a quine.
smoke_quine() {
    local zbr="$1"
    local label
    label="$(basename "$zbr" .zbr)_quine"
    local out
    out=$(mktemp)
    if zbr_run_retrying "$ZEBRA" "$zbr" > "$out" 2>/dev/null; then
        if cmp -s "$out" "$zbr"; then
            echo "  PASS: $label"
            PASS=$((PASS + 1))
        else
            echo "  FAIL: $label (stdout is not the source; first difference: $(cmp "$out" "$zbr" 2>&1 | head -1))" >&2
            FAIL=$((FAIL + 1))
        fi
    else
        echo "  FAIL: $label (non-zero exit)" >&2
        FAIL=$((FAIL + 1))
    fi
    rm -f "$out"
}

# smoke_golden <zbr> -- the program's STDOUT must equal <zbr minus .zbr>.expected, byte for
# byte. For a program whose every line is the assertion (json_edges_test: 84 lines of what
# parses, what a number is, what stringify writes), where a final "OK" line would only say the
# program finished. The .expected comes from a REFERENCE, never from a run of the compiler
# under test (json_edges_test.expected is the 45b6a0a runtime's output, std.json's own tree,
# taken before BUG-751 replaced it); a missing or empty .expected FAILS, since cmp against
# nothing would compare nothing.
smoke_golden() {
    local zbr="$1"
    local want="${zbr%.zbr}.expected"
    local label
    label="$(basename "$zbr" .zbr)_golden"
    if [[ ! -s "$want" ]]; then
        echo "  FAIL: $label (no expected output at $want, or it is empty)" >&2
        FAIL=$((FAIL + 1))
        return
    fi
    local out
    out=$(mktemp)
    if zbr_run_retrying "$ZEBRA" "$zbr" > "$out" 2>/dev/null; then
        if cmp -s "$out" "$want"; then
            echo "  PASS: $label"
            PASS=$((PASS + 1))
        else
            echo "  FAIL: $label (stdout differs from $want)" >&2
            diff "$want" "$out" | head -12 >&2
            FAIL=$((FAIL + 1))
        fi
    else
        echo "  FAIL: $label (non-zero exit)" >&2
        FAIL=$((FAIL + 1))
    fi
    rm -f "$out"
}

# smoke_run_flag <zbr> <flag> <expected> -- smoke_run with one compiler flag. The file
# comes FIRST so registration_check's `^smoke\w* test/...` pattern sees it. Not in
# positive_set.sh on purpose: a program that needs a flag to compile is not a positive
# for the flagless sweeps (the §28a hatch fixture fails without its flag by design).
smoke_run_flag() {
    local zbr="$1"
    local flag="$2"
    local expected="$3"
    local label
    label="$(basename "$zbr" .zbr)_run"
    local got
    if got=$(zbr_run_retrying "$ZEBRA" "$flag" "$zbr" 2>&1); then
        if grep -qF -- "$expected" <<<"$got"; then
            echo "  PASS: $label"
            PASS=$((PASS + 1))
        else
            echo "  FAIL: $label (expected '$expected' in output)" >&2
            echo "    got: $got" >&2
            FAIL=$((FAIL + 1))
        fi
    else
        echo "  FAIL: $label (non-zero exit with $flag)" >&2
        echo "$got" >&2
        FAIL=$((FAIL + 1))
    fi
}

# smoke_run_bounded <zbr> <expected> [secs] [forbidden] — smoke_run with a HARD wall-clock
# ceiling. `forbidden`, when given, must NOT appear anywhere in the output (BUG-542: a std
# trace printed on the way to a correct answer is still a failure the user sees).
#
# WHY THIS EXISTS: no other helper here has a timeout, so a fixture that fails to
# terminate hangs the entire tier rather than failing it. That is not hypothetical --
# `ws_smoke_test.zbr` calls `Ws.serve` and never returns (SIGTERM at 45 s), and
# `output_sweep` auto-excludes three server fixtures for the same reason. Any fixture
# that binds a socket, spawns a thread, or waits on I/O belongs here rather than in
# `smoke_run`.
#
# TIMEOUT IS REPORTED AS ITS OWN VERDICT, and that distinction is the point. `timeout`
# exits 124; without special-casing it, a hang would print "FAIL (expected '...' in
# output)" -- which reads as a behaviour regression and sends the next session hunting a
# codegen bug that does not exist. A hang and a wrong answer are different findings.
smoke_run_bounded() {
    local zbr="$1"
    local expected="$2"
    local secs="${3:-30}"
    local forbidden="${4:-}"
    local label
    label="$(basename "$zbr" .zbr)_run"
    local got rc
    # `rc=0; ... || rc=$?`, never `got=$(...); rc=$?`: under `set -e` a failing capture in a
    # plain assignment EXITS THE SCRIPT before the line can read rc -- so every bounded fixture
    # that failed took the whole smoke run down silently, no FAIL line, no summary (Linux CI,
    # 2026-11-13 .. 12-08: bug697 could not bind its port and smoke just stopped).
    rc=0; got=$(timeout "$secs" "$ZEBRA" "$zbr" 2>&1) || rc=$?
    if [[ $rc -eq 124 ]]; then
        echo "  FAIL: $label (TIMEOUT after ${secs}s — did not terminate)" >&2
        echo "    NOTE: this is a HANG, not a wrong answer. Do not read it as a" >&2
        echo "          behaviour regression until you have ruled out a blocked" >&2
        echo "          accept()/recv() or a server thread outliving main." >&2
        echo "$got" >&2
        FAIL=$((FAIL + 1))
    elif [[ $rc -ne 0 ]]; then
        echo "  FAIL: $label (non-zero exit $rc)" >&2
        echo "$got" >&2
        FAIL=$((FAIL + 1))
    elif [[ -n "$forbidden" ]] && grep -qF -- "$forbidden" <<<"$got"; then
        echo "  FAIL: $label ('$forbidden' must not appear in output)" >&2
        echo "    got: $got" >&2
        FAIL=$((FAIL + 1))
    elif grep -qF -- "$expected" <<<"$got"; then
        echo "  PASS: $label"
        PASS=$((PASS + 1))
    else
        echo "  FAIL: $label (expected '$expected' in output)" >&2
        echo "    got: $got" >&2
        FAIL=$((FAIL + 1))
    fi
}

# smoke_run_bootstrap() was here until 2026-09-15 (bootstrap_sunset.md Step 1).

# Build stdlib module: Build.new / b.exe / b.lib / target.linkLib / platform / option / dependency.
# Ran under the bootstrap until 2026-09-15 on a stale note ("selfhost parity for Build is
# pending" -- `zebra build` was ported 2026-09-04); plain runs now.
smoke_run test/build_smoke_test.zbr "build api: ok"
# Declarative style: same API surface but no b.run() call (auto-run injected by `zebra build`).
smoke_run test/build_declarative_test.zbr "build declarative: ok"
# b.requires("RANGE"), the project-side version pin (2026-09-15): the satisfied forms
# run; the unsatisfiable `^99.0` is refused by name (fail fixture) -- and through the
# real `zebra build` path in tools/cli_check.sh.
smoke_run test/build_requires_test.zbr "build requires: ok"
smoke_tc_fail test/fail_fixtures/build_requires_rejected_test.zbr \
    "requires Zebra ^99.0 but this compiler is"
# BUG-694: a one-argument HashMap(V)() is refused at -c, with its column, naming the
# two-argument form -- it used to pass the front end and fail inside zig.
smoke_tc_fail test/fail_fixtures/bug694_hashmap_one_arg_test.zbr \
    "bug694_hashmap_one_arg_test.zbr:4:13: error: HashMap(...)() takes two type arguments, the key and the value"

# List(^T).add(val) auto-boxing: struct values heap-boxed when stored in List(^T).
smoke test/list_ref_autobox_test.zbr

# Visibility: private/public/internal/protected modifier enforcement.
# Positive: private field read/written inside same class compiles and runs.
smoke test/visibility_test.zbr
# Negative: private field accessed from outside owning class must fail TC.
smoke_tc_fail test/visibility_tc_fail.zbr "is private"

# Diagnostics: nested `def` gives a clear message (not "unexpected expression
# token: 'def'"). Verifies the friendlier parse-error wording + that it fires.
smoke_tc_fail test/diag_nested_def_test.zbr "can't appear in expression position"
smoke_tc_fail test/diag_toplevel_stmt_test.zbr "can't appear at the top level"
smoke_tc_fail test/diag_undefined_name_test.zbr "undefined name:"
# BUG-142: calling a function with too few args emits a (non-fatal) warning
# instead of silently padding with `undefined`. Warning, not error, because the
# Luau translator pervasively produces too-few-arg calls (nil-default pattern).
# BUG-142 CLOSED 2026-07-31: too few/too many arguments are ERRORS now, not warnings
# (Sean's call). This moved smoke_warn -> smoke_tc_fail in the same commit as the
# promotion, because a fixture asserting the old severity would fail the moment it landed.
smoke_tc_fail test/arg_count_test.zbr "too few arguments"

# BUG-239: an empty list literal `[]` in expression position (argument, struct field,
# return value). Registered as a RUNNING guard because the failure was a Zig-level
# "local variable is never mutated" on the emitted labeled block — emit-only would
# still catch it, but running also pins that the callee actually receives an empty list.
smoke_run test/bug239_empty_list_literal_test.zbr "bug239_empty_list_literal_test: ok"
smoke_run test/string_builder_test.zbr "12"   # BUG-351: sb.len() after build() -- non-consuming
smoke_run test/bug351_sb_build_nonconsuming_test.zbr "bug351: ok"
smoke_run test/bug520_sb_tostring_len_test.zbr "bug520: 3 3"
smoke_run test/bug532_regex_test_method_test.zbr "bug532: true false false true"
smoke_run test/bug538_dot_after_closure_test.zbr "bug538: 11"
smoke_run test/bug537_assign_rhs_receiver_test.zbr "bug537: 19.5"
# 2026-09-14: three defects found by test/boundary/trip.zbr on its first run, each pinned
# alone here and kept IN COMBINATION there.
smoke_run test/bug424_math_abs_int_test.zbr "bug424: ok"
# BUG-539: a class `static def main` entry initialises its dependencies.
smoke_run test/bug539_static_main_test.zbr "bug539 static: 2/1"
smoke_run test/bug425_extend_str_spelling_test.zbr "bug425: ok"
smoke_run test/bug426_expr_lambda_sig_test.zbr "bug426: ok"
smoke_run test/defer_freed_words_test.zbr "defer: freed"
# guard/arena/readonly/abstract/vari freed 2026-09-15 (Sean, on reading the book: guard
# "feels like it doesn't belong"); same recipe, one fixture for the five words.
smoke_run test/guard_freed_words_test.zbr "guard: freed"
# Generic interfaces (2026-09-16): `interface X(T)` as a comptime type function; the
# vtable per instantiation; calls through the value, params, returns, two args.
smoke_run test/generic_interface_test.zbr "generic interface: ok"
# Second pass (2026-09-16): the checker types a generic-interface value as the interface.
smoke_run test/generic_interface_typed_test.zbr "generic interface typed: ok"
smoke_tc_fail test/fail_fixtures/interface_unknown_method_test.zbr \
    "interface 'Shape' has no method 'bogus' (methods: area)"
smoke_tc_fail test/fail_fixtures/generic_interface_unknown_method_test.zbr \
    "interface 'Comparable' has no method 'compare' (methods: compareTo)"
# `where T implements X` enforced at instantiation and at a generic annotation (2026-09-16).
smoke_tc_fail test/fail_fixtures/generic_constraint_unmet_test.zbr \
    "'Plain' does not implement Comparable(Plain), which Sorted's type parameter T requires"
smoke_tc_fail test/fail_fixtures/generic_constraint_primitive_test.zbr \
    "'int' is a primitive and cannot implement Comparable(int)"
# A generic class implementing plain and generic interfaces; instances coerce from
# ident/ctor/arg/return; generic class types are pointers everywhere (2026-09-16).
smoke_run test/generic_class_iface_test.zbr "generic class iface: ok"
# An unused `as name` in a branch arm is a front-end error with a position (2026-09-16).
smoke_tc_fail test/fail_fixtures/branch_unused_binding_test.zbr \
    "unused binding 'r' in this arm"
smoke_run test/branch_binding_forms_test.zbr "branch binding forms: ok"
smoke_tc_fail test/fail_fixtures/generic_interface_arity_test.zbr \
    "interface 'Comparable' takes 1 type argument(s)"
# The generic-interface leftovers (2026-09-24): an interface implementing a GENERIC one
# (plain and generic sub-interfaces, a generic class through the chain); two
# instantiations of one generic interface refused by name; a generic class with no
# `cue init` (its synthesized init returned a value and never compiled).
smoke_run test/generic_iface_super_test.zbr "iface-super: OK"
smoke_tc_fail test/fail_fixtures/generic_iface_twice_test.zbr \
    "implements 'Conv' twice with different type arguments"
smoke_run test/generic_class_default_init_test.zbr "gen-init: OK"
smoke_run test/bug427_param_shadows_fn_test.zbr "bug427: ok"
# BUG-683: DateTime.fromEpoch(...) as a receiver/argument and `not dt.before(x)` reached zig as
# invalid code; 8 hand-derived asserts, the sentinel prints only if all hold.
smoke_run test/bug683_datetime_literal_receiver_test.zbr "bug683: ok"

# SIMD §32, the 1.0 slice (2026-09-18): comparison masks (boolxN), select/any/all/count,
# lane-wise min/max, casts, a splat that narrows an `int` into u8 lanes (BUG-431's
# shape), and `int.toByte()`. Expected values were derived by hand before the first run.
# The two refusals pin that vectors are a closed table split by receiver kind.
smoke_run test/simd_mask_test.zbr "simd_mask: OK"
smoke_tc_fail test/fail_fixtures/simd_unknown_method_test.zbr \
    "'i32x4' has no method 'summ'"
smoke_tc_fail test/fail_fixtures/simd_mask_method_mismatch_test.zbr \
    "'boolx4' has no method 'sum'"

# The Kolakoski dogfood trio (2026-09-18): BUG-435 List.reserve, BUG-434 Random as a field
# type, BUG-431's checker half -- an int VALUE into a byte slot refused in the front end
# (a literal still coerces; the positive fixture stores one).
smoke_run test/bug431_434_435_dogfood_test.zbr "dogfood trio: OK"
smoke_tc_fail test/fail_fixtures/bug431_int_into_byte_test.zbr \
    "expected byte, found int"
smoke_tc_fail test/fail_fixtures/bug431_int_into_byte_decl_test.zbr \
    "expected byte, found int"
# BUG-433 rides along: the instance verbs are a closed table once the receiver is typed.
smoke_tc_fail test/fail_fixtures/bug433_random_unknown_method_test.zbr \
    "'Random' has no method 'randBool'"

# BUG-238: `except` in an enum-dotted branch arm, reached through `use`. Reported as a
# regression that did not reproduce; registered as a RUNNING guard (smoke_run, not
# smoke) because the failure was a parse error in the DEP, which only a real import
# exercises. Prints 8 then 9.
smoke_run test/bug238_import_except_test.zbr "8"

# BUG-235: the `use` contract, both directions. The NEGATIVE one is the guard that
# matters — a bare `use` must not bind the dep's names. A period when it silently DID
# is what took the Luau corpus from 1482 compiling to 849 for five weeks, and only this
# direction can catch a return to that leniency.
smoke_run test/bug235_exposing_test.zbr "7"

# BUG-293: a MUTATED container param cannot be called across a module boundary --
# the callee emits `out: *std.ArrayList(i64)` (it can see its own body) while the
# caller emits a bare `fill(xs)` (its body lookup stops at the boundary).
#
# THE PAIR IS THE POINT. The same-module call is the positive control: one thing
# varied, and it is the boundary. Without it, the negative fixture below would also
# pass if mutated container params were broken generally -- a different bug.
smoke_run test/bug293_samemod_container_test.zbr "bug293-same=2"
# FIXED 2026-08-18: was smoke_run_fail pinning the broken behaviour, fired on the fix,
# now asserts the intent.
smoke_run test/bug293_xmod_container_test.zbr "bug293-cross=2"
# THE OVER-APPLICATION CONTROL: a cross-module container param the callee does NOT
# mutate must still be passed BY VALUE. A fix that degraded into "any container
# crossing a module boundary gets &" would pass the case above and fail only here.
smoke_run test/bug293_xmod_readonly_test.zbr "bug293-readonly=3"

# ── BUG-295: an import CYCLE is REPORTED (Sean's "first import wins", made explicit) ──
# `visited` made each module compile once, so a cycle's re-entry looked identical to a
# benign diamond and the compiler said nothing. An in-progress stack tells the two
# apart and carries the path.
#
# WARNING, not a refusal: a cycle is undefined rather than wrong, and
# MultiCompiler.cycle_is_error flips it in one line (both directions verified before
# shipping -- error mode exits 1 on the cycle and does NOT refuse the diamond).
smoke_warn test/bug295_cycle_test.zbr "import cycle: bug295_cycle_test -> bug295_cycle_lib -> bug295_cycle_test"
# THE NEGATIVE CONTROL, and the one that decides whether the diagnostic is trustworthy:
# a leaf imported by TWO parents is skipped on its second visit exactly like a cycle's
# re-entry. It must compile SILENTLY -- a detector that fires on the most ordinary
# shape in any dependency graph gets suppressed wholesale rather than read.
smoke_run test/bug295_diamond_test.zbr "bug295-diamond=17"
# A cycle is a SINGLETON (Sean, 2026-10-29): each module one instance, initialised once,
# and every computed module var set before its first read. The dep's initialisers run
# first and read the root's computed vars -- through `mod.x`, a function of the root, and
# an exposed name -- and WRITE two of them; the writes survive the root's own sweep. On
# the pre-fix compiler this panicked with integer overflow (garbage arithmetic).
smoke_run test/bug295_lazy_init_test.zbr "bug295-lazy: 14 15 140 a 141 2 true"
# Initialisers that need each other's values: no order exists, so the program stops at
# start-up naming the chain. The pre-fix compiler printed -6148914691236517204.
smoke_run_fail test/bug295_init_cycle_test.zbr "module initialisation cycle: bug295_init_cycle_lib.y -> bug295_init_cycle_test.x -> bug295_init_cycle_lib.y"
smoke_run_fail test/bug669_min_rem_neg1_test.zbr "integer overflow"
# Wrapping (`+% -% *%`) and saturating (`+| -| *| <<|`) arithmetic, 2026-11-02. The values
# are pinned by test/boundary/wrap_sat_probe; these pin what is around them: plain `+`
# still traps (after the wrapping line printed 4), SIMD lanes, and the refusals --
# integers only, one operand type, a literal that fits, no saturating negation.
smoke_run_fail test/wrap_sat_plain_traps_test.zbr "integer overflow"
smoke_run test/wrap_sat_simd_test.zbr "wrap_sat_simd: OK"
smoke_tc_fail test/fail_fixtures/wrap_sat_float_fail.zbr "wrap_sat_float_fail.zbr:5:11: error: wrapping '+%' requires integer operands, got 'float'"
smoke_tc_fail test/fail_fixtures/wrap_sat_float_fail.zbr "wrap_sat_float_fail.zbr:7:5: error: saturating '+|' requires integer operands, got 'float'"
smoke_tc_fail test/fail_fixtures/wrap_sat_float_fail.zbr "wrap_sat_float_fail.zbr:10:11: error: wrapping '*%' requires integer operands, got 'str'"
smoke_tc_fail test/fail_fixtures/wrap_sat_mixed_fail.zbr "wrap_sat_mixed_fail.zbr:7:11: error: cannot mix 'uint64' and 'int' in arithmetic"
smoke_tc_fail test/fail_fixtures/wrap_sat_mixed_fail.zbr "wrap_sat_mixed_fail.zbr:9:16: error: 300 does not fit in 'byte' (0..255)"
smoke_tc_fail test/fail_fixtures/wrap_sat_mixed_fail.zbr "wrap_sat_mixed_fail.zbr:11:12: error: -200 does not fit in 'int8' (-128..127)"
smoke_tc_fail test/fail_fixtures/wrap_sat_mixed_fail.zbr "wrap_sat_mixed_fail.zbr:12:5: error: type mismatch: expected byte, found int"
smoke_tc_fail test/fail_fixtures/wrap_sat_unary_sat_fail.zbr "wrap_sat_unary_sat_fail.zbr:5:11: error: there is no saturating negation"
# BUG-672: a literal beside a sized integer must fit its type (+ - * / % & | ^ and the compound
# forms; NOT the comparisons, which zig answers correctly). BUG-673: `+ - * / %` join their
# operands, and the join does not narrow into a smaller slot on its own.
smoke_run test/bug672_673_join_fits_test.zbr "bug672_673: OK"
smoke_tc_fail test/fail_fixtures/bug672_literal_fit_fail.zbr "bug672_literal_fit_fail.zbr:5:15: error: 300 does not fit in 'byte' (0..255), the type of the other operand of '+'"
smoke_tc_fail test/fail_fixtures/bug672_literal_fit_fail.zbr "bug672_literal_fit_fail.zbr:6:11: error: 300 does not fit in 'byte' (0..255), the type of the other operand of '-'"
smoke_tc_fail test/fail_fixtures/bug672_literal_fit_fail.zbr "bug672_literal_fit_fail.zbr:7:15: error: 300 does not fit in 'byte' (0..255), the type of the other operand of '%'"
smoke_tc_fail test/fail_fixtures/bug672_literal_fit_fail.zbr "bug672_literal_fit_fail.zbr:8:15: error: 0x1FF does not fit in 'byte' (0..255), the type of the other operand of '&'"
smoke_tc_fail test/fail_fixtures/bug672_literal_fit_fail.zbr "bug672_literal_fit_fail.zbr:9:14: error: -1 does not fit in 'byte' (0..255)"
smoke_tc_fail test/fail_fixtures/bug672_literal_fit_fail.zbr "bug672_literal_fit_fail.zbr:10:10: error: 300 does not fit in 'byte' (0..255), the type of the variable it combines with"
smoke_tc_fail test/fail_fixtures/bug672_literal_fit_fail.zbr "bug672_literal_fit_fail.zbr:11:13: error: 40000 does not fit in 'int16' (-32768..32767)"
smoke_tc_fail test/fail_fixtures/bug673_join_narrow_fail.zbr "bug673_join_narrow_fail.zbr:7:5: error: type mismatch: expected int16, found int -- convert it with"
smoke_tc_fail test/fail_fixtures/bug673_join_narrow_fail.zbr "bug673_join_narrow_fail.zbr:9:5: error: type mismatch: expected byte, found int"
smoke_tc_fail test/fail_fixtures/bug673_join_narrow_fail.zbr "bug673_join_narrow_fail.zbr:10:19: error: type mismatch: expected byte, found int"
smoke_tc_fail test/fail_fixtures/bug673_join_narrow_fail.zbr "bug673_join_narrow_fail.zbr:11:13: error: type mismatch: expected byte, got int"
smoke_tc_fail test/fail_fixtures/bug673_join_narrow_fail.zbr "bug673_join_narrow_fail.zbr:14:12: error: type mismatch: expected byte, got int"
smoke_run test/bug674_bitwise_join_test.zbr "bug674: OK"
smoke_run test/bug674_bitwise_join_test.zbr "-108"
smoke_tc_fail test/fail_fixtures/bug674_bitwise_join_fail.zbr "bug674_bitwise_join_fail.zbr:4:19: error: type mismatch: expected byte, found int"
smoke_tc_fail test/fail_fixtures/bug674_bitwise_join_fail.zbr "bug674_bitwise_join_fail.zbr:5:19: error: type mismatch: expected byte, found int"
smoke_tc_fail test/fail_fixtures/bug674_bitwise_join_fail.zbr "bug674_bitwise_join_fail.zbr:6:11: error: cannot mix 'uint' and 'int' in arithmetic"
smoke_tc_fail test/fail_fixtures/bug674_bitwise_join_fail.zbr "bug674_bitwise_join_fail.zbr:7:19: error: type mismatch: expected byte, found int"
# BUG-675: a constant expression (or a `1_000`) beside a narrow operand must fit it, by VALUE;
# BUG-678: `n + 100 % 7` has a type. The test half must keep compiling and print these values.
smoke_run test/bug675_const_expr_fit_test.zbr "bug675: OK"
smoke_run test/bug675_const_expr_fit_test.zbr "1758"
# BUG-679: a class's own cue init wins over a mixin's (red on 26d7838, the rc9 release commit)
smoke_run test/bug679_mixin_cue_init_test.zbr "bug679: OK"
smoke_run test/bug679_mixin_cue_init_test.zbr "Hello body 0"
smoke_tc_fail test/fail_fixtures/bug675_const_expr_fit_fail.zbr "bug675_const_expr_fit_fail.zbr:3:22: error: 300 (the value of this constant expression) does not fit in 'byte' (0..255), the type of the other operand of '+'"
smoke_tc_fail test/fail_fixtures/bug675_const_expr_fit_fail.zbr "bug675_const_expr_fit_fail.zbr:4:22: error: 1_000 does not fit in 'byte' (0..255), the type of the other operand of '+'"
smoke_tc_fail test/fail_fixtures/bug675_const_expr_fit_fail.zbr "bug675_const_expr_fit_fail.zbr:5:23: error: 400 (the value of this constant expression) does not fit in 'byte' (0..255), the type of the other operand of '+|'"
smoke_tc_fail test/fail_fixtures/bug675_const_expr_fit_fail.zbr "bug675_const_expr_fit_fail.zbr:6:23: error: -1 (the value of this constant expression) does not fit in 'byte' (0..255), the type of the other operand of '-'"
smoke_tc_fail test/fail_fixtures/bug675_const_expr_fit_fail.zbr "bug675_const_expr_fit_fail.zbr:8:10: error: 256 (the value of this constant expression) does not fit in 'byte' (0..255), the type of the variable it combines with"
# Literal suffixes (2026-11-05): a suffix types the literal AND the variable; the literal must
# fit its type; a width with no type is refused by name; a constant expression over a suffixed
# literal must fit its type (Zig computes it at compile time). test/boundary/int_suffix_* pin
# the language-level rule; these pin the bounds and every refusal's position.
smoke_run test/int_suffix_bounds_test.zbr "int_suffix_bounds: OK"
smoke_run test/int_suffix_bounds_test.zbr "18446744073709551615"
smoke_run test/int_suffix_bounds_test.zbr "-9223372036854775808"
smoke_tc_fail test/fail_fixtures/int_suffix_fail.zbr "int_suffix_fail.zbr:3:13: error: 300_u8 does not fit in 'byte' (0..255), the type its suffix gives it"
smoke_tc_fail test/fail_fixtures/int_suffix_fail.zbr "int_suffix_fail.zbr:4:13: error: 128_i8 does not fit in 'int8' (-128..127), the type its suffix gives it"
smoke_tc_fail test/fail_fixtures/int_suffix_fail.zbr "int_suffix_fail.zbr:5:14: error: -5_u8 does not fit in 'byte' (0..255), the type its suffix gives it"
smoke_tc_fail test/fail_fixtures/int_suffix_fail.zbr "int_suffix_fail.zbr:6:13: error: '5_i7' has no type: an integer suffix is _i or _u, alone or with 8, 16, 32, 64 or 128 bits"
smoke_tc_fail test/fail_fixtures/int_suffix_fail.zbr "int_suffix_fail.zbr:7:13: error: '5_uint8' has no type: an integer suffix is _i or _u, alone or with 8, 16, 32, 64 or 128 bits"
smoke_tc_fail test/fail_fixtures/int_suffix_fail.zbr "int_suffix_fail.zbr:8:13: error: '1.5_f16' has no type: a float suffix is _f32 or _f64"
smoke_tc_fail test/fail_fixtures/int_suffix_fail.zbr "int_suffix_fail.zbr:9:14: error: -1_u does not fit in 'uint' (0..18446744073709551615), the type its suffix gives it"
smoke_tc_fail test/fail_fixtures/int_suffix_fail.zbr "int_suffix_fail.zbr:10:13: error: '0xFF_7' has no type: a hex suffix is _u alone or with 8, 16, 32, 64 or 128 bits, or a bare size for the signed type"
smoke_tc_fail test/fail_fixtures/int_suffix_const_fail.zbr "int_suffix_const_fail.zbr:3:11: error: 256 (the value of this constant expression) does not fit in 'byte' (0..255), the type of its operands"
smoke_tc_fail test/fail_fixtures/int_suffix_const_fail.zbr "int_suffix_const_fail.zbr:4:12: error: -9223372036854775809_i64 does not fit in 'int64' (-9223372036854775808..9223372036854775807), the type its suffix gives it"
smoke_tc_fail test/fail_fixtures/int_suffix_const_fail.zbr "int_suffix_const_fail.zbr:5:11: error: 0x10000000000000000_u does not fit in 'uint' (0..18446744073709551615), the type its suffix gives it"
smoke_tc_fail test/fail_fixtures/int_suffix_const_fail.zbr "int_suffix_const_fail.zbr:6:11: error: '1.5_': a digit separator"
smoke_tc_fail test/fail_fixtures/int_suffix_const_fail.zbr "int_suffix_const_fail.zbr:7:11: error: 200 (the value of this constant expression) does not fit in 'int8' (-128..127), the type of its operands"
smoke_tc_fail test/fail_fixtures/int_suffix_const_fail.zbr "int_suffix_const_fail.zbr:8:12: error: 200 (the value of this constant expression) does not fit in 'int8' (-128..127), the type of its operands"
smoke_tc_fail test/fail_fixtures/int_suffix_const_fail.zbr "int_suffix_const_fail.zbr:9:11: error: '5_': a digit separator"
smoke_tc_fail test/fail_fixtures/int_suffix_const_fail.zbr "int_suffix_const_fail.zbr:10:11: error: 99999999999999999999_i64 does not fit in 'int64'"
# The other two emit shapes. --single-file failed to build ANY cycle until 2026-10-29
# (`use of undeclared identifier '_mod_<root>'`: the dependency's `use` of the root named
# a struct only deps get); --no-runtime-module gives each module its own accessor state
# and frame list, so it is a separate path through the same accessors.
smoke_run_flag test/bug295_lazy_init_test.zbr --single-file "bug295-lazy: 14 15 140 a 141 2 true"
smoke_run_flag test/bug295_lazy_init_test.zbr --no-runtime-module "bug295-lazy: 14 15 140 a 141 2 true"
# BUG-664: every computed module var and static initialises on first use, not only on a
# cycle. Each line of the first fixture segfaulted at start-up on HEAD 3ca3094: a module
# var reading a later one, a module var reading a static (directly and through a
# function), a static reading a later class's static. The second reads statics across an
# import cycle through `mod.Reg.f` and an exposed `Reg.f` (BUG-295 item 3).
smoke_run test/bug664_init_order_test.zbr "bug664: 3 13 103 2 tXY 5 5"
smoke_run_flag test/bug664_init_order_test.zbr --no-runtime-module "bug664: 3 13 103 2 tXY 5 5"
smoke_run test/bug664_cycle_static_test.zbr "bug664-cycle: 13 rEG! 3"
# The program's own `Reg` and a dependency's `Reg`, a same-named static computed in one
# and constant in the other: the accessor fact is per module. Keyed by class name alone,
# zig refused this ("no member named '_zbr_sfref_n'"), red before the fix.
smoke_run test/bug664_same_name_test.zbr "bug664-same: 4 1 40 3 43 2"
# BUG-665: an instance method reading only static members left `self` undiscarded; zig
# refused it at line 12 on HEAD 3ca3094. `mixed` is the control: it reads an instance
# field too, so `self` is used and a discard would be "pointless discard".
smoke_run test/bug665_static_only_method_test.zbr "bug665: 5 2 6 12"
# BUG-666: closing an import cycle type-scans the closing module, and that scan re-walked
# already-compiled modules, registering their unions twice -- an exhaustive branch kept
# its `else` and zig refused it ("unreachable else prong"), red at line 17 before the fix.
smoke_run test/bug666_cycle_rescan_test.zbr "bug666: 9 4 9"

# ── BUG-274 / BUG-296: `_ = self;` and `_ = p;` vs what the walker can SEE ──────
# exprMentionsThis defaults to FALSE and its answer drives `_ = self;`, so a variant it
# does not model discards a self the body really uses. Ten variants were missing; every
# one REPRODUCED "pointless discard of function parameter" before its arm existed.
smoke_run test/bug274_this_in_expr_variants_test.zbr "bug274=7"
# The second gap, one level up: the three checks all walk BODY STATEMENTS, and a
# contract clause is not one of them.
smoke_run test/bug274_this_in_contract_test.zbr "bug274-contract=1"
# BUG-296, the sibling for a PARAMETER. No `old` involved -- distinct from BUG-272.
smoke_run test/bug296_param_in_contract_test.zbr "bug296=1"
# BOTH DIRECTIONS PINNED. Under --turbo the contract is not emitted, the name really IS
# unused, and the discard is REQUIRED -- so a fix that counted contracts
# unconditionally would fix the default build and break turbo. That is the trap
# BUG-272 documented; these two keep it shut.
smoke_turbo test/bug274_this_in_contract_test.zbr
smoke_turbo test/bug296_param_in_contract_test.zbr

# BUG-295 (b): a module imported by MORE THAN ONE module AND declaring module-level
# state is NAMED at the end of compilation. The note's content was MEASURED first and
# the obvious guess was wrong: the leaf's initialiser runs exactly ONCE (the root emits
# one _initModuleVars per entry of a DEDUPLICATED transitive list), so the risk is not
# repeated initialisation -- it is that the state is ONE INSTANCE SHARED by every
# importer. This fixture demonstrates that rather than asserting it: left bumps twice,
# right reads 2.
smoke_warn test/bug295_shared_state_test.zbr "imported by bug295_shared_state_left, bug295_shared_state_right"
# ...and it RUNS, proving the sharing the note describes.
smoke_run test/bug295_shared_state_test.zbr "bug295-shared=2"

# BUG-294: the selfhost does not auto-deref a `^T` field read off a FOR-LOOP
# VARIABLE (the bootstrap emits `o.p.*`, the selfhost emits `o.p`). Found by the
# ROUND-TRIP, which is the only gate that puts the selfhost's own emit in front of
# `zig` -- smoke stayed green throughout, because the compiler smoke runs was built
# from the bootstrap's emit.
#
# The controls carry the weight here: the first draft of this pair used a class
# holder and its controls failed too, which would have made the negative fixture
# meaningless. Four working receivers, all printing 7.
smoke_run test/bug294_hat_deref_controls_test.zbr "bug294-local=7"
# BUG-294 second manifestation: a `^T` field read from a function declared BEFORE the
# struct. The registry was filled as a side effect of EMITTING the struct, so the deref
# depended on emission order. THE DECLARATION ORDER IN THAT FILE IS THE ASSERTION.
smoke_run test/bug294_hat_deref_declorder_test.zbr "bug294-declorder=7"

# ── BUG-292: `old <parameter>` is refused ────────────────────────────────────────
# A parameter cannot change between entry and exit, so `old n` is exactly `n` and the
# ensure passes under ANY implementation of `old` -- including a broken one. That is
# the shape QUICKSTART §24 used to demonstrate the feature with.
#
# Asserts the MESSAGE, not merely that it errored: the refusal exists to teach the
# fix, so the text IS the deliverable.
#
# smoke_tc_fail is ALSO what keeps `divergence` honest -- it is the DERIVED source of
# that gate's "selfhost rejects by design" list, and the selfhost genuinely is supposed
# to reject this (the bootstrap has no such check). Contrast BUG-294's probe above,
# where the same registration would have been a lie.
smoke_tc_fail test/bug292_old_param_test.zbr "'old n' is always equal to 'n'"
# BUG-272 (closed UNREACHABLE): the exact shape that bug needed -- a parameter whose
# ONLY use is inside `old`, in a class method with a field. It is refused before it can
# reach the discard decision that made BUG-272 flag-dependent. If `old` is ever made
# usable on a discardable name, THIS is what goes red.
smoke_tc_fail test/bug272_old_param_discard_test.zbr "'old p' is always equal to 'p'"
# THE POSITIVE CONTROL: `old` on a FIELD still compiles AND RUNS. Without it the
# refusal above would also pass if `old` had broken generally. It discriminates --
# reading `balance` at exit rather than entry makes the ensure 20 == 30 and panics.
smoke_run test/bug292_old_field_test.zbr "bug292-balance=20"
# Same reason the doc example was inert, one level up: contract_old_test was
# registered emit-only, so nothing asserted what its contract EVALUATED. A contract
# can be inert and still emit perfectly.
smoke_run test/contract_old_test.zbr "100"
# The for-loop half lives in test/boundary/bv_hat_deref_loopvar.zbr. It was an
# @boundary-pending tripwire while BUG-294 was open (as a tracked test/*.zbr it was a
# SELFHOST GAP by construction and turned `divergence --gate` red); the bug was FIXED
# 2026-08-18, the tripwire fired on its own, and it now asserts the intent -- prints
# bug294-loop=7.

# BUG-229: the tui emit must ASSIGN _tui_env, not merely declare it.
# BUG-229's emit check needs the tui backend, REFUSED since the Zig 0.17 move (its zigzag
# dependency has no 0.17 support). PINNED rather than dropped: this leg asserts the refusal,
# so the day tui returns it FAILS -- and the original check must be restored:
#   smoke_gui_emit_contains test/bug229_tui_env_assigned_test.zbr tui "_tui_env = "
smoke_gui_refused test/bug229_tui_env_assigned_test.zbr tui "zigzag"
smoke_tc_fail test/bug235_bare_use_test.zbr "undefined name: 'Widget'"
smoke_run test/arg_count_ok_test.zbr "Hello, World"

# ── stdlib run-and-compare coverage (B1 survivor follow-up, 2026-08-01) ──────────
# Four of the twelve B1 mutation survivors were in stdlib emitters, and
# tools/stdlib_run_coverage.py then found that 19 of 30 namespaces had NO fixture whose
# OUTPUT is checked. The tests below ALREADY EXISTED and were simply never registered with
# a helper that reads what they printed -- the gap was not missing tests and not missing
# gates, it was tests and gates never introduced to each other.
#
# Every expected string below was taken from a real run, not guessed.
#
# THE ONE THAT MATTERS MOST is terminal_test: "hello world" appears on ONE line because
# Terminal.write does not add a newline and Terminal.writeln does. Mutation survivor
# CodeGen.zbr:15635 flips `var is_println = mname == "writeln"`, swapping the two -- the
# output becomes "hello\n world" and this assertion is what notices. Do not "simplify"
# it to a marker line; the substring IS the test.
smoke_run test/terminal_test.zbr "hello world"
smoke_run test/arg_test.zbr "All arg tests passed."
smoke_run test/compress_test.zbr "All compress tests passed."
smoke_run test/hash_test.zbr "All hash tests passed."
smoke_run test/mime_test.zbr "All MIME tests passed."
smoke_run test/timer_test.zbr "All timer tests passed."
smoke_run test/uri_test.zbr "All URI tests passed."
smoke_run test/json_test.zbr "json_test: all assertions passed"
smoke_run test/stdlib_additions_test.zbr "stdlib_additions OK"
smoke_run test/profile_test.zbr "profile OK"
# Dir: the trailing "(N files found)" is machine-dependent, so the prefix is the assertion.
smoke_run test/dir_walk_test.zbr "dir_walk_test: ok"
smoke_run test/dir_try_delete_all_test.zbr "dir_try_delete_all: true true false true"
smoke_run test/bug518_struct_map_field_default_test.zbr "bug518: 1 1 0 2"
smoke_run test/bug501_container_fields_built_test.zbr "bug501_1c: 0000[]000000 11hi111 54"
smoke_run test/bug501_prologue_elision_test.zbr "bug501_elide: 1 0 7 | 0 0 | 2 | n03"
smoke_run test/build_declarative_test.zbr "build declarative: ok"
smoke_run test/regex_test.zbr "abc NUM def NUM"
# Net: resolving the LOOPBACK literal needs no network and no DNS server, so this is
# deterministic on a disconnected machine. The test's other half (an invalid hostname
# returning 0 results) is deliberately NOT asserted -- an ISP with wildcard DNS hijacking
# returns a result for anything, and a fixture that fails on someone's home network is a
# fixture people learn to ignore.
smoke_run test/dns_test.zbr "-> 127.0.0.1"

# STILL UNCOVERED, with reasons -- see tools/stdlib_run_coverage.py:
#   Csv       BUG-242: csv_test.zbr references an undeclared CsvWriter (does not compile)
#   Progress  BUG-241: broken since the Zig 0.16 migration (std.Progress.start signature)
#   Ws        ws_smoke_test.zbr is a SERVER and does not terminate -- smoke_run would hang.
#             Needs a client+server fixture with a bounded wait, not a registration.
#   Shell     its only user WAS test/zebra_ide.zbr, the ImGui-era IDE harness, deleted
#             2026-09-21 with the frame-callback Gui.run form. Needs a purpose-built test,
#             and one that does not depend on which shell utilities the host happens to have.
# Audit #2: a bare function name as a statement warns (forgotten call) instead of
# a cryptic Zig "value ignored" error.
smoke_warn test/forgot_parens_test.zbr "did you mean to call it"
# Audit #3: a type-mismatched argument in a NESTED call is now caught (the
# arg-type check reaches nested calls, not just direct ones).
smoke_tc_fail test/arg_type_nested_test.zbr "type mismatch: expected int"
# Precise spans: a method-call arg-type mismatch anchors at the method name.
smoke_tc_fail test/member_call_diag_test.zbr "type mismatch: expected int"
# Precise spans: an arg-type mismatch anchors at the argument (an identifier here).
smoke_tc_fail test/arg_anchor_test.zbr "type mismatch: expected int"
# Audit #4: method/field-not-found errors read in Zebra terms, no .zig leak.
# BUG-369 (2026-09-09): this is a FRONT-END refusal now, not a build failure -- the
# audit's ask ("reads in Zebra terms, no generated-.zig leak") is met one phase earlier.
smoke_tc_fail test/method_not_found_test.zbr "'str' has no method 'shout'"
smoke_run_fail test/field_not_found_test.zbr "field_not_found_test.zbr:10:13: error: 'P' has no field 'y' (fields: x)"
# Caret-specific: asserts the rendered source line appears in the TypeChecker's
# type-mismatch diagnostic (only emitted when caretSuffix() works).
smoke_tc_fail test/diag_type_mismatch_test.zbr 'var count: int = "not a number"'

# Interface vtable construction: class implementing interface coerced to interface var.
# Full run (not just emit) to verify vtable dispatch produces correct output.
smoke_run test/dynlib_iface_test.zbr "Hello, World!"
# Throws interface: vtable shim must propagate anyerror! and `try` correctly.
smoke_run test/dynlib_iface_throws_test.zbr "dynlib_iface_throws: OK"
# GH-73: `DynLib.open` is a DynLib and `lib.lookup(IFace, "sym")` an IFace, so an unannotated
# local calls the interface's methods (`add`, `count` were refused as List calls); a class or
# one argument to `lookup`, and a method DynLib does not have, are refused by name.
smoke_run test/gh73_dynlib_lookup_type_test.zbr "gh73: OK"
smoke_tc_fail test/fail_fixtures/gh73_dynlib_lookup_class_test.zbr '8:24: error: DynLib.lookup: `Box` is a class, not an interface'
smoke_tc_fail test/fail_fixtures/gh73_dynlib_lookup_arity_test.zbr "7:17: error: DynLib.lookup takes two arguments, not 1"
smoke_tc_fail test/fail_fixtures/gh73_dynlib_unknown_method_test.zbr "8:17: error: 'DynLib' has no method 'lokup'"
# Interface method return-type inference: print format spec + vtable dispatch for same-module interfaces.
smoke_run test/iface_print_test.zbr "iface_print: OK"
# Tuple type inference: element types inferred from tuple_lit + member access (.0/.1); destructuring binds correct types.
smoke_run test/tuple_smoke_test.zbr "done"
# Optional chaining: expr?.member and expr?.method(args) — nil base propagates nil; non-nil accesses member/calls method.
smoke_run test/opt_chain_test.zbr "opt_chain: OK"

# Dispatch collision guards: user class methods that share names with stdlib heuristics
# (List.add/count/at/remove/contains/join/sort, StringBuilder.append/build/len) must
# not be silently rerouted to the stdlib codegen path.
smoke_run test/dispatch_collision_test.zbr "dispatch_collision: OK"
# BUG-140: a List field and a HashMap field of the same name in different classes
# must dispatch by the CURRENT class's declared type (List.len→items.len, not
# HashMap.count()). Asserts the List-side length resolved correctly at runtime.
smoke_run test/hashmap_field_collision_test.zbr "list_size=1"
# BUG-141: indexing a List receiver (local or field) with [i] must emit .items[i].
smoke_run test/list_index_test.zbr "local=20"
# HashMap heuristic collision: user class with set/get/contains/remove/count/keys/values
# methods must not be routed through HashMap codegen.
smoke_run test/hashmap_dispatch_collision_test.zbr "hashmap_dispatch_collision: OK"

# for-in element types: loop variables must carry the correct type so method calls on them
# dispatch correctly (char predicates from .chars(), str methods from List(str), arithmetic
# from List(int)).
smoke_run test/for_in_elem_test.zbr "for_in_elem: OK"

# `in` operator disambiguation: substring test / List membership / array literal membership
# must each emit distinct Zig — wrong dispatch gives wrong boolean results silently.
smoke_run test/in_operator_test.zbr "in_operator: OK"

# str method chain: split→count/at/join, trim→len, upper/lower chains — all must correctly
# infer the str receiver type so the right method is emitted.
smoke_run test/str_method_chain_test.zbr "str_method_chain: OK"

# TC type propagation through method chains: List(str).at() → str, split→List(str)→at→str,
# user class method returns — downstream method calls must dispatch correctly.
smoke_run test/type_infer_chain_test.zbr "type_infer_chain: OK"

# `<-` deep copy-out: List(str), List(int), and recursive class instances must all
# survive arena deinit — plain assign was wrong before _zbr_deep_copy was added.
smoke_run test/allocate_copyout_deep_test.zbr "allocate_copyout_deep: OK"

# Chan(T): buffered channel API (send/recv/close) + `<-` sugar — single-threaded.
smoke_run test/chan_smoke_test.zbr "chan: OK"
# Chan(T) + sys.go(): producer/consumer via fire-and-forget thread spawn.
smoke_run test/chan_thread_test.zbr "chan_thread: OK"

# BUG-119: List fields accessed through function parameters now emit .items.len.
smoke_run test/bug119_list_field_param_test.zbr "bug119_list_field_param: OK"

# Type aliases: transparent alias + where-clause constraint check at variable declaration.
smoke_run test/type_alias_test.zbr "hello"
smoke_run test/refinement_type_test.zbr "85"
# GH-180: the shapes the V route's row compares (tools/v_check.sh), and the four programs whose local breaks its
# alias's constraint. Here they hold the Zig route's side: the words the V route must say too.
smoke_run test/v_alias_check_test.zbr "v_alias_check: OK"
smoke_run_fail test/v_alias_plain_trap_test.zbr "type constraint 'PositiveInt' failed"
smoke_run_fail test/v_alias_param_trap_test.zbr "type constraint 'Bounded' failed"
smoke_run_fail test/v_alias_str_trap_test.zbr "type constraint 'NonEmptyStr' failed"
smoke_run_fail test/v_alias_struct_trap_test.zbr "type constraint 'ValidRange' failed"
# GH-181: the check is a function of its own, so a local or parameter named `value` or like an alias
# parameter compiles. GH-182: an IMPORTED constrained alias is checked. #89: an alias of int is an int.
smoke_run test/gh181_alias_check_shadow_test.zbr "gh181: OK"
smoke_run test/gh182_imported_alias_test.zbr "gh182: OK"
smoke_run_fail test/gh182_imported_alias_trap_test.zbr "type constraint 'Bounded' failed"
smoke_run test/gh89_alias_operand_add_test.zbr "gh89: OK"
# an alias whose base is an alias: the type is the innermost base's, and both constraints are tested,
# the base's first with the base's words (#183).
# pins: GH-183 the three v_alias_chain_*_trap_test registrations below stop with the BASE alias's words
smoke_run test/v_alias_chain_test.zbr "v_alias_chain: OK"
smoke_run_fail test/v_alias_chain_trap_test.zbr "type constraint 'Small' failed"
smoke_run_fail test/v_alias_chain_inner_trap_test.zbr "type constraint 'Pos' failed"
smoke_run_fail test/v_alias_chain_bare_trap_test.zbr "type constraint 'Pos' failed"
smoke_run_fail test/v_alias_chain_param_trap_test.zbr "type constraint 'Bounded' failed"

# Output claims (docs/design/claims_and_contract_coverage.md), the front-end half: a
# `# =>` comment after a one-argument print is kept and a plain run ignores it (a wrong
# claim included); a claim anywhere else is refused at -c with its line and column.
smoke_run test/claims_plain_run_test.zbr "claims plain run: OK"
smoke_run test/claims_run_test.zbr "claims run: done"
smoke_run test/claims_test_mode_test.zbr "claims test mode: plain main"
smoke_tc_fail test/fail_fixtures/claims_stray_test.zbr 'claims_stray_test.zbr:3:16: error: `# =>` marks an output claim, and no print(...) ends on this line'
smoke_tc_fail test/fail_fixtures/claims_own_line_test.zbr 'claims_own_line_test.zbr:4:5: error: `# =>` marks an output claim'
smoke_tc_fail test/fail_fixtures/claims_two_args_test.zbr 'claims_two_args_test.zbr:3:18: error: a `# =>` claim needs a print with one argument; this print has 2'
smoke_tc_fail test/fail_fixtures/claims_empty_test.zbr 'claims_empty_test.zbr:3:15: error: an empty `# =>` claim'
smoke_tc_fail test/fail_fixtures/claims_multiline_first_line_test.zbr 'claims_multiline_first_line_test.zbr:3:13: error: `# =>` marks an output claim, and no print(...) ends on this line (on a print that spans lines, the claim goes on its last line)'

# BUG: for-loop iterator variable collision — two loops with the same var name in the same scope.
smoke_run test/iter_collision_test.zbr "abc xyz 2 1"

# Exhaustiveness checking: branch on enum/union covers all members without else.
smoke_run test/enum_branch_test.zbr "north"

# Tcp.serve(port, handler) — compile smoke (server blocks; don't run).
smoke_run test/tcp_serve_test.zbr "tcp_serve_test OK"

# Atomic(T) — lock-free counter/flag: load/store/add/sub/swap/cas.
smoke_run test/atomic_test.zbr "atomic_test OK"

# WebSocket API: Ws.connect/serve/WsConn.send/recv/close emit-zig smoke test.
smoke test/ws_smoke_test.zbr

# gzip compress + gunzip round-trip: unblocked by Zig 0.16 (flate.Compress.init).
smoke test/compress_test.zbr

# Generic functions: def identity(T)(x: T): T — comptime type params, multi-type-arg calls.
smoke_run test/generic_fn_test.zbr "generic functions: OK"

# Reflect.hostKind(x): comptime substrate category (dynamic-interop primitive).
smoke_run test/hostkind_test.zbr "hostKind: OK"

# `stop` is not a reserved keyword — `.stop()` works as a method name.
smoke_run test/stop_method_test.zbr "stop-method: OK"

# `is not` operator: x is not Union.variant — negated type/variant check.
smoke_run test/is_not_test.zbr "is_not: OK"

# `is not` on class type-tag: x is not ClassName — emits !(x._type_tag == _ttag_C).
smoke_run test/is_not_class_test.zbr "is_not_class: OK"

# `not x is not V` precedence: not binds looser than is not → not (x is not V).
smoke_run test/is_not_precedence_test.zbr "is_not_precedence: OK"

# MVU Gui.run: 6-arg form Gui.run(t,w,h,init,update,view) — emits _gui_mvu_run.
smoke examples/counter.zbr

# `using EXPR` scope-block: calls expr.begin(); defer expr.end(); executes body.
smoke_run test/in_scope_test.zbr "in_scope_test PASS"
# TC negative: class missing begin()/end() must fail with a diagnostic.
smoke_tc_fail test/in_scope_tc_fail_test.zbr "must declare 'cue begin()' and 'cue end()'"

# `x!` postfix force-unwrap: alias for `x to!`; enables x!.method() chaining.
smoke_run test/postfix_bang_test.zbr "postfix_bang_test PASS"

# BUG-122: opt_ptr_field_bindings seeded for local var declarations (not just parameters).
# opt_ptr_local_var_test: regression sentinel only — same-module class ^T? (Node.next)
#   passes trivially (class types are heap pointers; no .* needed).
# val_test: the real BUG-122 test — cross-module union ^Val? accessed via local var,
#   exercises the .?.* deref path that was missing before the fix.
smoke_run test/opt_ptr_local_var_test.zbr "opt_ptr_local_var: OK"
smoke_run test/val_test.zbr "val_test: OK"

# `with` desugars bare method calls: `text("x")` → `g.text("x")` inside a `with g` block.
smoke_run test/with_call_test.zbr "with_call_test PASS"

# Log.json (JSON-lines format) + Log.setFile (file sink).
smoke_run test/log_json_test.zbr "log_json_test OK"

# Crypto.encrypt/decrypt — AES-256-GCM with SHA-256 key derivation.
smoke_run test/crypto_test.zbr "crypto_test OK"

# ThreadPool(n) — bounded worker pool with Atomic counter (capturing lambda).
smoke_run test/thread_pool_test.zbr "thread_pool_test OK"
# BUG-152: ThreadPool.submit with a NON-capturing `def() fn()` lambda (fn-ptr path).
smoke_run test/threadpool_nocapture_test.zbr "threadpool_nocapture_test OK"

# BUG-151: `var _ = expr` discard idiom lowers to a bare `_ = expr;`.
smoke_run test/discard_var_test.zbr "discard_var_test OK"

# BUG-150: sys.sleep routes through std.Io.sleep on Zig 0.16 (run, not emit-only).
smoke_run test/sys_sleep_test.zbr "sys_sleep_test OK"

# UDP — Udp.bind(port) + Udp.socket() + send/recv/close round-trip.
smoke_run test/udp_test.zbr "udp_test OK"

# Http.serve(port, handler) — compile smoke (server blocks; don't run).
smoke_run test/http_serve_test.zbr "http_serve_test OK"

# SQLite — open/exec/query/close + transactions on :memory: database.
smoke_run test/sqlite_test.zbr "sqlite_test OK"
# BUG-686: FTS5 and RTREE are compiled into the bundled sqlite3.c (JSON is the control).
smoke_run test/bug686_sqlite_features_test.zbr "bug686: fts5 rtree json OK"
# Sqlite.open defaults to write-ahead (WAL + NORMAL); `writeAhead: false` SETS DELETE + FULL on
# a file an earlier open left in WAL; db.journalMode() is SQLite's answer. The dep module opens
# with the one-argument form (Fable: the engine opens its datastore from another module).
smoke_run test/sqlite_wal_default_test.zbr "sqlite_wal: OK"
smoke_tc_fail test/sqlite_open_bad_args_test.zbr "Sqlite.open has no parameter 'writeAhed'"
smoke_tc_fail test/sqlite_open_bad_args_test.zbr "Sqlite.open's writeAhead must be a bool, got str"

# GUI widgets: progressBar(label,f64) + combobox(label,List(str),int) + spinbox(label,int,int,int).
smoke examples/widget_smoke.zbr

# GUI file dialogs: openFile/saveFile/openFolder/?[]const u8 + msgBox/msgBoxError.
smoke examples/file_dialog_smoke.zbr

# IO + networking + threads showcase: TCP key-value store (Tcp.serve on a sys.go
# thread, client round-trips, File persistence).  Emit-only here (binds a port +
# has timing); see its header for how to run it.
smoke examples/kv_store.zbr

# Nested namespaces: dotted syntax (Outer.Inner) and nested syntax.
smoke_run test/nested_namespace_dotted_test.zbr "hi"
smoke_run test/nested_namespace_nested_test.zbr "hi"

# DynLib producer side: export def + @export class factory.
smoke_run test/dynlib_export_def_test.zbr "42"
smoke_run test/dynlib_export_class_test.zbr "dynlib_export_class OK"

# BUG-138: same-named field of different types across classes (`source: str`
# vs `source: List`) — `.len` must use each class's own field type.
smoke_run test/field_name_collision_test.zbr "text=5 list=3"

# Module-level var/const: file-scope mutable state + named constants, mutated
# across functions and read via interpolation / int-method dispatch.
smoke_run test/module_var_test.zbr "module_var_test: OK"

# BUG-153: module-global allocating containers (HashMap/Atomic) init via the
# generated _initModuleVars() (declared `= undefined` at container scope).
smoke_run test/module_global_container_test.zbr "module_global_container_test OK"
# BUG-157: module-global USER CLASS INSTANCE globals (`var g: Foo = Foo()`) defer
# their allocating init to _initModuleVars() too (in source order, so a global may
# be constructed from an earlier-declared one).
smoke_run test/module_global_class_instance_test.zbr "module_global_class_instance_test OK"
# BUG-159 (fuzzer F3): mutated local with a comptime-numeric binary-op init needs
# an explicit `: i64`/`: f64` annotation (was omitted by selfhost).
smoke_run test/fuzz_f3_comptime_local_test.zbr "fuzz_f3: OK"
# BUG-160 (fuzzer F4): interpolation of a non-string uses the type-appropriate spec
# ({d} for float, {any} for List/struct) — a hardcoded `{}` diverged from bootstrap.
smoke_run test/fuzz_f4_interp_fmt_test.zbr "fuzz_f4: OK"
# BUG-162 (fuzzer F1): identifiers shadowing Zig primitives escape to @"name".
smoke_run test/fuzz_f1_primitive_names_test.zbr "fuzz_f1: OK"
# BUG-161 (fuzzer F2): unused-local discard vs annotation / this / interp / orelse.
smoke_run test/fuzz_f2_unused_local_test.zbr "fuzz_f2: OK"
# BUG-164 + BUG-166 (fuzzer F6/F10): unused if-as/for-in captures discarded;
# else-branch self-use seen by the `_ = self;` suppression.
smoke_run test/fuzz_f6_unused_capture_test.zbr "fuzz_f6: OK"
# BUG-163 (fuzzer F7): orelse/catch/try/if-expr self-parenthesize.
smoke_run test/fuzz_f7_precedence_test.zbr "fuzz_f7: OK"
# BUG-167 (fuzzer F8): call-form ternary if(c,t,e) in both parsers; @as-typed arms.
smoke_run test/fuzz_f8_ternary_test.zbr "fuzz_f8: OK"
# BUG-165 (fuzzer F9): range for-in — `:`/`..`/`.to()` all lower to the i64 for_num.
smoke_run test/fuzz_f9_range_test.zbr "fuzz_f9: OK"
# BUG-169 (fuzzer F11): unused if-as/for-in/local discard when body holds a
# ternary or branch — mightUseName* now model those forms (both compilers).
smoke_run test/fuzz_f11_unused_capture_ternary_test.zbr "fuzz_f11: OK"
# §28f functional trio: List.map/filter/reduce with element-typed lambda params.
smoke_run test/list_functional_test.zbr "list_functional: OK"
# Audit B2: map/filter on a list-literal-initialized var (element type inferred).
smoke_run test/list_literal_map_test.zbr "list_literal_map: OK"
# §28f: HashMap.keys()/values() → List(K)/List(V), annotated + direct iteration.
smoke_run test/hashmap_kv_test.zbr "hashmap_kv: OK"
# §28f: List.sort with an optional comparator — sort() natural, sort(cmp) custom.
smoke_run test/list_sort_comparator_test.zbr "list_sort: OK"
# §28i: sys.memStats() → MemStats{ arenaBytes } — arena footprint grows on alloc.
smoke_run test/mem_stats_test.zbr "mem_stats: OK"
# §28h: ObjectPool(T) — take()/give()/inUse(), exhaustion nil, double-give guard.
smoke_run test/object_pool_test.zbr "object_pool: OK"
# File.rename parity: Zig-0.16 rename(old_dir, sub, new_dir, sub, io) on both compilers.
smoke_run test/file_rename_test.zbr "file_rename OK"
# §28b: HashMap.entries() → List((K,V)) — sortable map snapshot (sort by value).
smoke_run test/hashmap_entries_test.zbr "hashmap_entries: OK"
# §28f: generic Set(T) — add/contains/remove/len/count/items/clear (int + str).
smoke_run test/set_basic_test.zbr "set_basic: OK"
# §28f: Set(T) generic-machinery paths — field, param mutation, return, for-in,
# membership, nesting List(Set(int)).
smoke_run test/set_advanced_test.zbr "set_advanced: OK"
# §28f: set literal syntax {a, b, c} — int/str, typed, bare, for-in, membership.
smoke_run test/set_literal_test.zbr "set_literal: OK"
# §28f: dict literal syntax {k: v, ...} — str/int keys, typed, empty {}, for k,v.
smoke_run test/dict_literal_test.zbr "dict_literal: OK"
# BUG-203: explicit `.eql(value)` on a @derive(Eq) struct addresses the value arg.
smoke_run test/derive_eql_explicit_test.zbr "derive_eql_explicit: OK"

# Cues (2026-09-16): `cue` is no longer only `init`. toString / equals / hash / compare /
# iter / next are the methods the compiler calls for you (print and `${}`, `==`/`!=`,
# HashMap/Set keys via _zbr_CueCtx, `<`..`>=` and sort via _zbr_has_cue, `for x in obj`).
# One positive fixture covering every cue on a class, a struct, and both iterator shapes;
# four refusals: unknown cue name (Parser CUE_NAMES), a cue written as `def`, `cue hash`
# without `cue equals`, and a cue with the wrong signature. `deinit` is deliberately absent.
smoke_run test/cue_protocol_test.zbr "cue_protocol: OK"
# 2026-09-16: `List(T)()` as a local inside a `where`-constrained generic class (the
# resolver registered "T|Show" as the parameter name), and a local shadowing a
# same-named field emitted as the field in bare reads.
smoke_run test/generic_typeparam_local_test.zbr "generic_typeparam_local: OK"

# Generators (2026-09-16): `def f(...): Iter(T)` + `yield` -> a class with `cue next`,
# lowered to a state machine over the body (CodeGen.genGeneratorFn). The positive fixture
# covers while/range/List/composition loops, if, for/else, break, early return, an
# unbounded producer, the manual next() protocol and a class element. Refusals: yield
# outside a generator, `return v` inside one, `Iter(T)` as an annotation, yield under
# `branch` (the lowering splits only if/while/for).
smoke_run test/generator_test.zbr "generator: OK"
smoke_tc_fail test/fail_fixtures/yield_outside_generator_test.zbr \
    "\`yield\` belongs in a generator"
smoke_tc_fail test/fail_fixtures/generator_return_value_test.zbr \
    "a generator finishes with a bare \`return\`"
smoke_tc_fail test/fail_fixtures/iter_annotation_rejected_test.zbr \
    "\`Iter(T)\` is a generator's return type, not an annotation"
smoke_tc_fail test/fail_fixtures/yield_under_branch_test.zbr \
    "a generator cannot \`yield\` or \`return\` inside \`branch\`"

# BUG-428: an unresolvable `use` used to fall off the end of compileDep_use silently.
smoke_tc_fail test/bug428_unresolved_use_fail.zbr \
    "\`use nosuch_module\`: module not found -- no nosuch_module.zbr"
smoke_tc_fail test/fail_fixtures/cue_unknown_name_test.zbr \
    "unknown cue 'frobnicate': the cues are init, toString, equals, hash, compare, iter, next, begin, end"
smoke_tc_fail test/fail_fixtures/cue_def_tostring_test.zbr \
    "\`toString\` is a cue"
smoke_tc_fail test/fail_fixtures/cue_hash_without_equals_test.zbr \
    "\`cue hash\` needs \`cue equals\` on the same type"
smoke_tc_fail test/fail_fixtures/cue_bad_signature_test.zbr \
    "\`cue compare\` takes the other value and returns int"
# 2026-10-11 (Sean): `cue compare` needs `cue equals`; BUG-550 -- the parameter of
# equals/compare is the declaring type; `cue begin` / `cue end` drive `using`.
smoke_tc_fail test/fail_fixtures/cue_compare_without_equals_test.zbr \
    "cue_compare_without_equals_test.zbr:7:8: error: \`cue compare\` needs \`cue equals\` on the same type"
smoke_tc_fail test/fail_fixtures/bug550_cue_equals_param_test.zbr \
    "bug550_cue_equals_param_test.zbr:6:8: error: \`cue equals\` takes the other value and returns bool: \`cue equals(other: V): bool\`"
smoke_tc_fail test/fail_fixtures/cue_begin_shape_test.zbr \
    "cue_begin_shape_test.zbr:5:8: error: \`cue begin\` takes no parameters and returns nothing"
smoke_run test/cue_using_test.zbr "cue_using: <a>x<b>y</b></a>"
smoke_run test/bug530_regex_groups_nil_test.zbr "bug530: <a>,-,<b>"
smoke_run test/bug014_regex_priority_test.zbr "bug014: <a>b>c> | <a>,<aaa> | a true | bc | y true | <a> | a aaa | true | aa | <> | <> | <x>,<yy> | X X | p/ q/r"
smoke_run test/bug556_json_parse_arena_test.zbr "bug556: parsed into the arena, 200 items"
smoke_run test/bug561_multiline_literals_test.zbr "bug561: 4 7 3 [3, 6, 5]"
smoke_run test/bug564_lambda_continuation_indent_test.zbr "bug564: 9 11 101 13"
smoke_run test/bug562_subscript_write_const_test.zbr "bug562: [101, 5] [1, 1, 2] 15 [2, 3] 9"
smoke_run test/bug559_chain_on_value_result_test.zbr "bug559: 13 2 4 1024 8.0 12.0 4.0"
smoke_run test/bug560_imported_field_len_test.zbr "bug560: 5 2 5"
smoke_run test/bug566_loop_var_sibling_scope_test.zbr "bug566: 12 abc"
smoke_run test/bug567_sized_prefix_ident_test.zbr "bug567: 7 0.5 0.25 7 65535 13"
smoke_run_fail test/bug568_dep_missing_return_test.zbr "can reach the end of its body without a"
smoke_run test/bug570_mutation_in_nested_expr_test.zbr "bug570: 1 11 21 he 31 41 42"
smoke_run test/bug571_resolver_walks_all_ok_test.zbr "bug571: [4, 5] 7 4 4 3 8 true 6 105"
smoke_tc_fail test/fail_fixtures/bug571_undefined_in_unwalked_exprs_test.zbr "undefined name: 'noSuchInPipeline'"
# Pattern search 2026-10-13: extend on every target (BUG-572/573), the move-to-module sweep's
# cross-module findings (BUG-574..577, and BUG-570's dep-struct follow-up), duplicate body
# diagnostics (BUG-578 -- smoke_run_fail_once: each message must appear EXACTLY once).
smoke_run_fail_once test/fail_fixtures/bug572_extend_body_checked_test.zbr "bug572_extend_body_checked_test.zbr:6:21: error: 'str' has no method 'toUpper'"
smoke_run test/bug573_extend_every_target_test.zbr "bug573: 42 2.5 a-b-c 7 8"
smoke_run test/bug574_dep_iface_coerce_test.zbr "bug574: dog rex | dog ctor | dog rex | dog listed | dog ret | 5 | dog boxed"
smoke_run test/bug575_dep_generic_class_type_test.zbr "bug575: 4 5 s"
smoke_run test/bug576_dep_class_is_test.zbr "bug576: true false true false"
smoke_run test/bug577_dep_type_alias_test.zbr "bug577: 120 true false"
smoke_run test/bug570_dep_opt_chain_test.zbr "bug570dep: true 4 5 10"
smoke_run test/bug579_dep_namespace_test.zbr "bug579: hi 42 OK"
smoke_run test/bug580_dep_iface_is_test.zbr "bug580: rex=true rock=false cat=true bell=true"
smoke_run test/bug581_dep_closure_factory_test.zbr "bug581: 11 12 105"
smoke_run test/bug584_dep_boxed_slot_test.zbr "bug584: 7 11 9 2 2 4"
smoke_run test/bug585_dep_generic_empty_list_test.zbr "bug585: 0 0 0 0 2"
smoke_run test/bug586_dep_struct_receiver_test.zbr "bug586: 1 2 101"
smoke_run test/bug587_dep_keyword_names_test.zbr "bug587: 7 3 12 1 6"
smoke_run test/bug588_dep_json_typed_test.zbr "bug588: 3 7 1 2 5"
smoke_run test/bug519_dep_struct_defaults_test.zbr "bug519: 3 1 1 r 40 | two | 2 | full 0 2 | 9 40"
smoke_tc_fail test/fail_fixtures/bug591_struct_field_no_default_test.zbr "bug591_struct_field_no_default_test.zbr:10:13: error: no value for field"
smoke_tc_fail test/fail_fixtures/bug591_struct_field_no_default_test.zbr "bug591_struct_field_no_default_test.zbr:11:24: error: struct 'P' has no field named"
smoke_tc_fail test/fail_fixtures/bug589_sibling_block_local_test.zbr "bug589_sibling_block_local_test.zbr:10:15: error: undefined name: 'ft'"
smoke_tc_fail test/fail_fixtures/bug589_binding_scope_test.zbr "bug589_binding_scope_test.zbr:6:11: error: undefined name: 'i'"
smoke_tc_fail test/fail_fixtures/bug593_unwalked_stmt_test.zbr "undefined name: 'nope_fornum'"
smoke_tc_fail test/fail_fixtures/bug593_unwalked_stmt_test.zbr "undefined name: 'nope_allocate'"
smoke_tc_fail test/fail_fixtures/bug593_unwalked_stmt_test.zbr "undefined name: 'nope_filter'"
smoke_run test/bug594_member_accept_test.zbr "bug594: m 3 1 42 7 3 1 1"
smoke_tc_fail test/fail_fixtures/bug594_unknown_field_test.zbr "bug594_unknown_field_test.zbr:12:20: error: 'W' has no field 'nothere' (fields: target)"
smoke_tc_fail test/fail_fixtures/bug594_unknown_field_test.zbr "bug594_unknown_field_test.zbr:13:13: error: 'S' has no field 'nope' (fields: a)"
smoke_tc_fail test/fail_fixtures/bug594_unknown_field_test.zbr "bug594_unknown_field_test.zbr:14:7: error: 'W' has no field 'alsonot' (fields: target)"
smoke_run test/bug595_mixin_fields_test.zbr "bug595: blue after 2 tag(s), hits 2 | untagged (shadow) | heavy after 1 tag(s), hits 1 | 3"
smoke_tc_fail test/fail_fixtures/bug595_mixin_field_private_test.zbr "bug595_mixin_field_private_test.zbr:7:8: error: mixin field"
smoke_tc_fail test/fail_fixtures/bug595_mixin_field_private_test.zbr "bug595_mixin_field_private_test.zbr:14:17: error: field 'count' belongs to mixin 'Counted' and is private to it"
smoke_tc_fail test/fail_fixtures/bug595_mixin_field_private_test.zbr "bug595_mixin_field_private_test.zbr:18:17: error: field 'count' belongs to mixin 'Counted' and is private to it"
smoke_tc_fail test/fail_fixtures/bug595_mixin_field_private_test.zbr "bug595_mixin_field_private_test.zbr:23:13: error: field 'count' belongs to mixin 'Counted' and is private to it"
smoke_tc_fail test/fail_fixtures/bug597_mixin_body_checked_test.zbr "bug597_mixin_body_checked_test.zbr:6:18: error: 'str' has no method 'toUpperX'"
smoke_tc_fail test/fail_fixtures/bug597_mixin_body_checked_test.zbr "bug597_mixin_body_checked_test.zbr:9:22: error: type mismatch: expected int, found str"
smoke_run test/bug596_bound_method_test.zbr "bug596: 1113 12 112 1112 1113 [false, false, false] [5000, 9999] 6678 hi, zebra 9"
smoke_run test/bug596_struct_bound_method_test.zbr "bug596s: 3 11 11 16 12 12 102 41 6 [13, 14, 15]"
smoke_tc_fail test/fail_fixtures/bug596_struct_bind_receiver_test.zbr "bug596_struct_bind_receiver_test.zbr:29:20: error: a method of a STRUCT used as a value"
smoke_run test/bug599_600_601_test.zbr "bug599_600: 41 seven 2 10 12 15 12 3"
smoke_run test/bug598_generic_mixin_test.zbr "bug598: [g][h] 2 4 [k] 1 x [z] 1 1"
smoke_run test/bug592_field_default_expr_test.zbr "bug592: 42 2 5 80 true k1 3.0"
smoke_run test/bug603_struct_alloc_default_test.zbr "bug603: azz 3 zz! 80 | q 3 | t-zz 7 | dzz 1 dzz 9"
smoke_run test/bug590_iface_upstream_is_test.zbr "bug590: true true | false false | true true false | true true"
smoke_run test/bug582_for_index_any_list_test.zbr "bug582: 0ab 1cd 0p 1q 0:8 1:9 0u k=5"
smoke_run test/bug583_sibling_rebind_test.zbr "bug583: 6 AB0 s [1, 2] ef cd1 1.5"
smoke_run test/bug604_exposed_vs_transitive_test.zbr "bug604: 7 3 9"
smoke_run test/bug558_pipe_forms_test.zbr "bug558: hello 3 8 15"
smoke_tc_fail test/fail_fixtures/bug558_pipe_field_test.zbr "bug558_pipe_field_test.zbr:6:21: error: \`-> .len\` reads a field"
smoke_run test/bug605_split_len_call_test.zbr "bug605: 3 2 3"
smoke_tc_fail test/fail_fixtures/bug557_str_opt_method_test.zbr "bug557_str_opt_method_test.zbr:9:11: error: 'x' may be nil here"
smoke_run test/bug557_str_opt_unwrapped_test.zbr "bug557: [a][a][a][a]"
smoke_tc_fail test/fail_fixtures/bug670_opt_list_get_method_test.zbr "bug670_opt_list_get_method_test.zbr:11:13: error: the value may be nil here, so \`.count()\` cannot be called on it"
smoke_tc_fail test/fail_fixtures/bug670_opt_class_method_test.zbr "bug670_opt_class_method_test.zbr:14:11: error: 'f' may be nil here, so \`.get()\` cannot be called on it"
smoke_tc_fail test/fail_fixtures/bug670_opt_int_tostring_test.zbr "bug670_opt_int_tostring_test.zbr:7:13: error: the value may be nil here, so \`.toString()\`"
smoke_tc_fail test/fail_fixtures/bug670_opt_field_read_test.zbr "bug670_opt_field_read_test.zbr:12:11: error: 'f' may be nil here, so \`.n\` cannot be read from it"
smoke_run test/bug670_opt_receiver_unwrapped_test.zbr "bug670: [3,3][3][3][3][2][a]"
smoke_tc_fail test/fail_fixtures/bug555_index_user_type_test.zbr "bug555_index_user_type_test.zbr:12:11: error: 'V' has no index operator"
# BUG-822: arithmetic on a class or struct VALUE is refused by the checker, every form
smoke_tc_fail test/fail_fixtures/bug822_user_type_arith_test.zbr "bug822_user_type_arith_test.zbr:14:13: error: \`-\` has no meaning for \`V\`"
smoke_tc_fail test/fail_fixtures/bug822_user_type_arith_test.zbr "bug822_user_type_arith_test.zbr:15:17: error: \`*\` has no meaning for \`V\`"
smoke_tc_fail test/fail_fixtures/bug822_user_type_arith_test.zbr "bug822_user_type_arith_test.zbr:16:14: error: unary \`-\` has no meaning for \`V\`"
smoke_tc_fail test/fail_fixtures/bug822_user_type_arith_test.zbr "bug822_user_type_arith_test.zbr:17:14: error: unary \`~\` has no meaning for \`V\`"
smoke_tc_fail test/fail_fixtures/bug822_user_type_arith_test.zbr "bug822_user_type_arith_test.zbr:18:5: error: \`+=\` has no meaning for \`V\`"
smoke_tc_fail test/fail_fixtures/bug822_user_type_arith_test.zbr "bug822_user_type_arith_test.zbr:20:10: error: \`+=\` has no meaning for \`V\`"
smoke_tc_fail test/fail_fixtures/bug822_user_type_arith_test.zbr "bug822_user_type_arith_test.zbr:21:19: error: \`+\` joins two strs, and this is a \`V\`"
smoke_tc_fail test/fail_fixtures/bug822_user_type_arith_test.zbr "bug822_user_type_arith_test.zbr:22:15: error: \`%\` has no meaning for \`V\`"
smoke_tc_fail test/fail_fixtures/bug822_user_type_arith_test.zbr "bug822_user_type_arith_test.zbr:25:13: error: \`*\` has no meaning for \`P\`"
# Operator and index cues (2026-11-28): the golden was derived by hand (each value from the
# fields), the Zig and V routes both print it; the refusals are the plan's ten rules.
smoke_golden test/cue_ops_test.zbr
smoke_golden test/cue_ndarray_cut_test.zbr
smoke_run test/cue_xmod_test.zbr "xmod 3.0 7.0 6.5 26.5"
smoke_tc_fail test/fail_fixtures/cue_dup_overload_test.zbr "cue_dup_overload_test.zbr:13:8: error: this operator / index cue has the same parameter types as the one (line 10)"
smoke_tc_fail test/fail_fixtures/cue_reserved_prefix_test.zbr "cue_reserved_prefix_test.zbr:4:9: error: \`zbrop_t1\`: names starting with \`zbrop_\` are reserved"
smoke_tc_fail test/fail_fixtures/cue_refusals_test.zbr "cue_refusals_test.zbr:36:8: error: \`cue plus\` cannot be \`throws\`"
smoke_tc_fail test/fail_fixtures/cue_refusals_test.zbr "cue_refusals_test.zbr:39:8: error: \`cue minus\` cannot give \`k\` a default value"
smoke_tc_fail test/fail_fixtures/cue_refusals_test.zbr "cue_refusals_test.zbr:39:8: error: \`cue minus\` takes exactly one parameter"
smoke_tc_fail test/fail_fixtures/cue_refusals_test.zbr "cue_refusals_test.zbr:42:8: error: \`cue negate\` takes no parameters"
smoke_tc_fail test/fail_fixtures/cue_refusals_test.zbr "cue_refusals_test.zbr:45:8: error: \`cue plusAssign\` changes the value it is called on and returns nothing"
smoke_tc_fail test/fail_fixtures/cue_refusals_test.zbr "cue_refusals_test.zbr:48:8: error: \`cue times\` must return a value"
smoke_tc_fail test/fail_fixtures/cue_refusals_test.zbr "cue_refusals_test.zbr:51:8: error: \`cue rplus\` cannot take a \`str\`"
smoke_tc_fail test/fail_fixtures/cue_refusals_test.zbr "cue_refusals_test.zbr:54:15: error: \`cue rem\` is called on a value of \`Bad\`, so it cannot be \`static\`"
smoke_tc_fail test/fail_fixtures/cue_refusals_test.zbr "cue_refusals_test.zbr:58:8: error: \`Twice\` declares both \`cue at\` and a \`def at\`"
smoke_tc_fail test/fail_fixtures/cue_refusals_test.zbr "cue_refusals_test.zbr:65:8: error: \`cue plus\` cannot be declared in a generic type"
smoke_tc_fail test/fail_fixtures/cue_refusals_test.zbr "cue_refusals_test.zbr:69:8: error: \`cue plus\` cannot be declared in a mixin"
smoke_tc_fail test/fail_fixtures/cue_refusals_test.zbr "cue_refusals_test.zbr:73:8: error: \`cue minus\` cannot be declared in an \`extend\` block"
smoke_tc_fail test/fail_fixtures/cue_refusals_test.zbr "cue_refusals_test.zbr:110:5: error: \`/=\` has no meaning for \`D\`: \`D\` declares no \`cue divAssign\`"
smoke_tc_fail test/fail_fixtures/cue_refusals_test.zbr "cue_refusals_test.zbr:111:5: error: \`%=\` has no meaning for \`D\`: \`D\` declares no \`cue remAssign\`"
smoke_tc_fail test/fail_fixtures/cue_refusals_test.zbr "cue_refusals_test.zbr:113:5: error: \`+=\` on an element of type \`Box\` needs its \`cue plusAssign\`"
smoke_tc_fail test/fail_fixtures/cue_refusals_test.zbr "cue_refusals_test.zbr:115:5: error: 'ReadOnly' cannot be assigned through \`[...]\`: it declares no \`cue set\`"
smoke_tc_fail test/fail_fixtures/cue_refusals_test.zbr "cue_refusals_test.zbr:117:5: error: \`+=\` through \`[...]\` reads the element first, and 'WriteOnly' declares no \`cue at\`"
smoke_tc_fail test/fail_fixtures/cue_refusals_test.zbr "cue_refusals_test.zbr:120:11: error: \`[i, j]\` passes more than one index"
smoke_tc_fail test/fail_fixtures/cue_refusals_test.zbr "cue_refusals_test.zbr:122:13: error: \`+\` has no meaning for \`Box\`"
smoke_tc_fail test/fail_fixtures/cue_refusals_test.zbr "cue_refusals_test.zbr:124:5: error: \`SP\` is a struct, and \`[...] =\` (its \`cue set\`) changes the value it is called on"
smoke_tc_fail test/fail_fixtures/cue_refusals_test.zbr "cue_refusals_test.zbr:125:14: error: \`cue plus\` on \`Amb\` has more than one overload that takes (int) equally well"
smoke_tc_fail test/fail_fixtures/cue_refusals_test.zbr "cue_refusals_test.zbr:126:14: error: \`*\` here calls \`cue rtimes\` on the RIGHT operand"
smoke_tc_fail test/fail_fixtures/cue_refusals_test.zbr "cue_refusals_test.zbr:127:13: error: no \`cue plus\` on \`Box\` takes (float)"
smoke_tc_fail test/fail_fixtures/cue_refusals_test.zbr "cue_refusals_test.zbr:128:16: error: \`plus\` on 'Box' is an operator cue, overloaded by parameter types"
smoke_tc_fail test/fail_fixtures/bug822_user_type_arith_test.zbr "bug822_user_type_arith_test.zbr:26:5: error: \`-=\` has no meaning for \`P\`"
# BUG-827 / BUG-828 / BUG-835 (2026-11-29, from Fable's zebra-sci findings F6 / F7): a method's positional
# argument checked against a same-named FREE function; `_ = self;` beside a use of `this` in a
# statement the walker missed; an argument to an optional parameter never compared.
smoke_run test/bug827_method_free_test.zbr "bug827: OK"
smoke_run test/bug828_self_only_in_stmt_test.zbr "bug828: OK"
smoke_run test/bug835_optional_param_test.zbr "bug835: OK"
smoke_tc_fail test/fail_fixtures/bug835_optional_param_mismatch_test.zbr "bug835_optional_param_mismatch_test.zbr:19:17: error: type mismatch: expected int, got str"
smoke_tc_fail test/fail_fixtures/bug835_optional_param_mismatch_test.zbr "bug835_optional_param_mismatch_test.zbr:20:17: error: type mismatch: expected str, got int"
smoke_run test/bug834_local_named_like_fn_test.zbr "bug834: OK"
smoke_run test/struct_implements_xmod_test.zbr "struct_implements_xmod: OK"
smoke_run test/bug825_opt_ptr_into_opt_test.zbr "bug825: OK"
smoke_run test/bug826_set_through_member_test.zbr "bug826: OK"
smoke_tc_fail test/fail_fixtures/bug817_implements_missing_member_test.zbr 'bug817_implements_missing_member_test.zbr:14:6: error: class C implements Shape but has no method `name` (Named.name, which Shape requires through Named)'
smoke_tc_fail test/fail_fixtures/bug817_implements_missing_member_test.zbr 'name` takes 1 parameter(s); Named.name takes 0'
smoke_tc_fail test/fail_fixtures/bug817_implements_missing_member_test.zbr 'bug817_implements_missing_member_test.zbr:24:6: error: class P implements Eq but has no method `equals` (Eq.equals)'
smoke_run test/bug839_iface_elem_store_test.zbr "bug839: OK"
smoke_tc_fail test/fail_fixtures/bug837_call_scalar_local_test.zbr 'bug837_call_scalar_local_test.zbr:8:11: error: `count` is a local holding int, not a function: it cannot be called'
smoke_tc_fail test/fail_fixtures/bug837_call_scalar_local_test.zbr 'bug837_call_scalar_local_test.zbr:10:11: error: `name` is a local holding str, not a function: it cannot be called'
# V-route fixes (Fable, 2026-11-29): BUG-829 / 833 module and local names, BUG-836 an operand
# evaluated once, BUG-831 Timer resolution, BUG-832 a class's own `at`. The Zig route must agree;
# v-check compares the V route against it.
smoke_run test/v_module_names_test.zbr "v_module_names: OK"
smoke_run test/v_render_once_test.zbr "v_render_once: OK"
smoke_run test/v_timer_resolution_test.zbr "v_timer_resolution: OK"
# GH-113: the sig-typed field fixture on the Zig route, whole output (tools/v_check.sh runs it
# through --target v and diffs the two; this is the Zig half on its own).
smoke_golden test/v_fn_field_test.zbr
# GH-110: the contract fixtures on the Zig route (tools/v_check.sh runs each through --target v
# and compares: the outputs of the one where every contract holds, the words of the six that
# breach one). The interface-clause program is refused on the V route and runs here.
smoke_golden test/v_contracts_test.zbr
smoke_run_fail test/gh110_require_trap_test.zbr "require failed at test/gh110_require_trap_test.zbr:3: in 'clamp'"
smoke_run_fail test/gh110_ensure_trap_test.zbr "ensure failed at test/gh110_ensure_trap_test.zbr:6: in 'deposit'"
# GH-190: require / ensure on an extension method are checked (they were never emitted),
# stripped by --turbo, and a parameter read only by a contract survives the strip.
smoke_run_fail test/gh190_extend_require_fail_test.zbr "require failed at test/gh190_extend_require_fail_test.zbr:6: in 'halve'"
smoke_run_fail test/gh190_extend_ensure_fail_test.zbr "ensure failed at test/gh190_extend_ensure_fail_test.zbr:5: in 'shorter'"
smoke_run test/gh190_extend_contracts_ok_test.zbr "gh190-ok: 10 20 ab*"
smoke_run_flag test/gh190_extend_contracts_ok_test.zbr --turbo "gh190-ok: 10 20 ab*"
smoke_turbo test/gh190_extend_require_fail_test.zbr
# GH-189: an extension method's arguments are placed by name and filled by default.
smoke_run test/gh189_extend_named_args_test.zbr "gh189: <x> [x] <b>x</b> <i>x"
# GH-191: an extension method that never reads `this` compiles; a contract reading it keeps self.
smoke_run test/gh191_extend_unused_self_test.zbr "gh191: lo=1 hi=2 tagged"
smoke_run_flag test/gh191_extend_unused_self_test.zbr --turbo "gh191: lo=1 hi=2 tagged"
# GH-192..GH-196: what an extension call is given and gives -- a char method's result,
# a struct through `^`, a Set / HashMap target, a lambda's captures, print of a List result.
smoke_run test/gh192_extend_char_chain_test.zbr "gh192: 81 81 81 true 14 6"
smoke_run test/gh193_extend_set_map_test.zbr "gh193: 2 2 1 2 1"
smoke_run test/gh195_extend_lambda_capture_test.zbr "gh195: Ka,Kb 14 24 p-az"
smoke_run test/gh196_extend_print_list_test.zbr "[7, 8]"
smoke_run_fail test/gh110_invariant_trap_test.zbr "invariant failed at test/gh110_invariant_trap_test.zbr:5: in 'Account'"
smoke_run_fail test/gh110_ensure_void_trap_test.zbr "ensure failed at test/gh110_ensure_void_trap_test.zbr:5: in 'bump'"
smoke_run_fail test/gh110_init_trap_test.zbr "invariant failed at test/gh110_init_trap_test.zbr:6: in 'Span2'"
smoke_run_fail test/gh110_catch_trap_test.zbr "ensure failed at test/gh110_catch_trap_test.zbr:8: in 'guarded'"
smoke_run test/gh110_iface_clause_refused.zbr "4.0"
smoke_run test/gh116_contract_shapes_test.zbr "gh116_contract_shapes: OK"
smoke_run_fail test/gh116_init_return_ensure_trap_test.zbr "ensure failed at test/gh116_init_return_ensure_trap_test.zbr:9: in 'init'"
smoke_run test/gh135_math_int_args_test.zbr "gh135: OK"
smoke_run test/gh178_math_constant_division_test.zbr "gh178: OK"
smoke_run test/gh134_loop_var_module_shadow_test.zbr "module vars: 101 50 100"
smoke_run test/gh141_is_capture_discard_test.zbr "gh141: OK"
smoke_run test/gh145_except_struct_still_copies_test.zbr "gh145: OK"
smoke_run test/gh150_math_int_results_test.zbr "gh150: OK"
smoke_run test/gh157_bitcount_negative_test.zbr "gh157: OK"
smoke_run test/gh152_branch_guard_test.zbr "gh152: OK"
smoke_run test/gh158_log_set_file_test.zbr "gh158: OK"
smoke_run test/gh156_log_word_var_test.zbr "gh156 log: OK"
smoke_run test/gh160_orelse_still_handles_test.zbr "gh160: OK"
smoke_run test/gh161_print_runtime_text_test.zbr "gh161: OK"
smoke_run test/gh163_reflect_lookup_test.zbr "gh163: OK"
smoke_run test/gh163_reflect_generic_only_test.zbr "gh163 generic only: ran"
smoke_run test/gh164_regex_empty_match_test.zbr "gh164: OK"
smoke_run test/gh162_http_status_test.zbr "gh162: OK"
smoke_run_fail test/gh162_http_status_runtime_test.zbr "HttpResponse.new: 70000 is not an HTTP status (100..599)"
smoke_run test/gh165_iface_keyword_methods_test.zbr "gh165: 48"
smoke_run test/gh166_json_strict_ok_test.zbr "gh166: 3 2.5 p true"
smoke_run test/gh169_gunzip_trailer_test.zbr "gh169: 24 nil nil"
# GH-173: current offsets are the tz database's (each expected value read from tzdata 2026f)
smoke_run test/gh173_zone_offsets_now_test.zbr "America/Vancouver 1798286400 -420"
smoke_run test/gh173_zone_offsets_now_test.zbr "Asia/Almaty 1709229600 300"
smoke_run test/gh173_zone_offsets_now_test.zbr "Africa/Cairo 1682632800 180"
smoke_run test/gh173_zone_offsets_now_test.zbr "America/Santiago 1712458800 -240"
smoke_run test/gh173_zone_offsets_now_test.zbr "Australia/Sydney 1696089600 660"
smoke_run test/gh173_zone_offsets_now_test.zbr "Australia/Adelaide 1696091400 630"
smoke_run test/gh173_zone_offsets_now_test.zbr "America/Winnipeg 1798286400 -300"
# GH-144: a char literal inside a tuple prints as the char, not its code point
smoke_run test/gh144_char_in_tuple_test.zbr "(1.5, 'c', true)"
smoke_run test/gh144_char_in_tuple_test.zbr "('w', 1)"
# GH-148: a char's ASCII methods ask the code point; U+0130 was a digit, U+0141 upper-cased to A
smoke_run test/gh148_char_ascii_codepoint_test.zbr "İ d=false a=false s=false u=false l=false U=İ L=İ"
smoke_run test/gh148_char_ascii_codepoint_test.zbr "Ł d=false a=false s=false u=false l=false U=Ł L=Ł"
smoke_run test/gh148_char_ascii_codepoint_test.zbr "Z d=false a=true s=false u=true l=false U=Z L=z"
smoke_run_fail test/gh156_log_level_unknown_run_test.zbr "Log.setLevel: 'loud' is not a level"
smoke_run test/gh140_for_num_else_assign_test.zbr "gh140: OK"
smoke_run test/gh137_optional_union_is_expr_test.zbr "gh137: OK"
smoke_run test/v_own_method_names_test.zbr "v_own_method_names: OK"
# `struct S implements I`: the three programs v-check's struct-implements row compares the V
# route against (the probe's V-reachable subset, the attacker, the types attacker).
smoke_run test/v_struct_implements_probe_test.zbr "v_struct_implements_probe: OK"
smoke_run test/v_struct_implements_test.zbr "v_struct_implements: OK"
smoke_run test/v_struct_implements_types_test.zbr "v_struct_implements_types: OK"
smoke_run test/v_struct_implements_this_test.zbr "v_struct_implements_this: OK"
smoke_run test/bug840_v_struct_param_test.zbr "bug840_v_struct_param: OK"
smoke_run test/bug841_v_shared_capture_test.zbr "bug841_v_shared_capture: OK"
smoke_run test/bug842_v_bare_throwing_call_test.zbr "bug842_v_bare_throwing_call: OK"
smoke_run test/bug845_struct_readonly_param_test.zbr "bug845: OK"
smoke_tc_fail test/fail_fixtures/bug844_struct_param_change_test.zbr 'bug844_struct_param_change_test.zbr:24:5: error: a field of the parameter `p` assigned (`p.w`): a struct parameter is a constant. Copy the parameter to a local first: `var p2 = p`'
smoke_tc_fail test/fail_fixtures/bug844_struct_param_change_test.zbr 'bug844_struct_param_change_test.zbr:28:7: error: `growTwice` called on the parameter `p`: a struct parameter is a constant, and Rect.growTwice may change its struct.'
smoke_tc_fail test/fail_fixtures/bug844_struct_param_change_test.zbr 'bug844_struct_param_change_test.zbr:32:5: error: a field of the parameter `f` assigned (`f.r.h`)'
smoke_tc_fail test/fail_fixtures/bug844_struct_param_change_test.zbr 'bug844_struct_param_change_test.zbr:38:11: error: `grow` called on the loop variable `r`: a `for ... in` variable is a constant (a copy of the element)'
smoke_run test/bug846_capture_named_call_test.zbr "bug846: OK"
smoke_run test/bug847_closure_calls_captured_closure_test.zbr "bug847: OK"
smoke_run test/bug848_this_lambda_called_by_lambda_test.zbr "bug848: OK"
smoke_run test/bug858_closure_var_per_function_test.zbr "bug858: OK"
smoke_run test/bug867_default_decl_scope_test.zbr "bug867: OK"
# BUG-867/868: a default is checked where it is declared; each refusal at its default, once.
smoke_tc_fail test/fail_fixtures/bug867_default_later_param_fail.zbr 'bug867_default_later_param_fail.zbr:4:16: error: the default of the parameter w names the parameter scale of the same def, which is not declared before it'
smoke_tc_fail test/fail_fixtures/bug867_default_self_param_fail.zbr 'bug867_default_self_param_fail.zbr:4:16: error: the default of the parameter a names the parameter a of the same def, which is not declared before it'
smoke_tc_fail test/fail_fixtures/bug867_default_earlier_param_fail.zbr 'bug867_default_earlier_param_fail.zbr:2:24: error: the default of the parameter b names the parameter a of the same def: not yet supported'
smoke_tc_fail test/fail_fixtures/bug867_default_undefined_fail.zbr "bug867_default_undefined_fail.zbr:3:16: error: undefined name: 'zz'"
smoke_tc_fail test/fail_fixtures/bug868_default_cycle_fail.zbr 'bug868_default_cycle_fail.zbr:2:16: error: the default of the parameter x of a needs itself'
smoke_run test/bug852_binder_named_like_member_test.zbr "bug852: OK"
smoke_run test/bug851_v_builtin_public_names_test.zbr "names_pub: OK"
smoke_run test/bug850_fn_local_before_member_test.zbr "bug850: OK"
smoke_run test/bug850_fn_local_before_member_test.zbr "before 100 after 6"
smoke_run test/bug856_v_static_var_test.zbr "bug856: OK"
smoke_run test/bug856_v_static_var_test.zbr "start 3 8 500 900"
smoke_run test/bug869_v_lazy_places_test.zbr "bug869: OK"
smoke_run test/bug869_v_lazy_places_test.zbr "w1 2 3"
smoke_run test/v_read_once_test.zbr "read_once: OK"
smoke_run test/v_read_once_test.zbr "f2 3 6"
smoke_run test/bug881_v_operand_order_test.zbr "operand_order: OK"
smoke_run test/bug881_v_operand_order_test.zbr "c3 6 abd"
smoke_run test/bug881_v_operand_places_test.zbr "operand_places: OK"
smoke_run test/bug881_v_operand_places_test.zbr "w1 wx.wx.wx"
smoke_run test/bug881_v_operand_receivers_test.zbr "operand_receivers: OK"
smoke_run test/bug881_v_operand_receivers_test.zbr "q17 61 opqrpqr"
smoke_run test/bug881_v_reads_before_calls_test.zbr "reads_before_calls: OK"
smoke_run test/bug881_v_reads_before_calls_test.zbr "r1 12"
smoke_run test/bug881_v_stores_and_ranges_test.zbr "stores_and_ranges: OK"
smoke_run test/bug881_v_stores_and_ranges_test.zbr "c1 12"
smoke_run test/bug881_v_no_statement_test.zbr "no_statement: OK"
smoke_run test/bug881_v_no_statement_test.zbr "lg abcdefgh"
smoke_run test/bug886_chained_cmp_order_test.zbr "chained_cmp_order: OK"
smoke_run test/bug886_chained_cmp_order_test.zbr "c1 false 1"
smoke_run test/bug886_chained_cmp_order_test.zbr "c7 false 0"
smoke_run test/bug886_chained_cmp_order_test.zbr "c15 false a"
# BUG-910: a method on an element that grows or shrinks its own container (or removes its own
# map key) stops after the method with a named trap -- before its error goes on, if it raised.
smoke_run_fail test/bug910_element_grown_test.zbr "the list was grown or shrunk while a method ran on its element"
smoke_run_fail test/bug910_raise_grown_test.zbr "the list was grown or shrunk while a method ran on its element"
smoke_run_fail test/bug910_map_entry_moved_test.zbr "the map's entry moved or was removed while a method ran on it"
smoke_run test/bug910_element_kept_test.zbr "element_place_kept: OK"
smoke_run test/bug910_element_kept_test.zbr "k1 6 6 50"
smoke_run test/bug910_element_kept_test.zbr "k2 7 7 40 3"
smoke_run test/bug910_element_kept_test.zbr "k3 5 5 100 2"
smoke_run test/bug910_element_kept_test.zbr "k4 -9 40"
smoke_run test/bug912_modvar_index_store_test.zbr "bug912: OK"
smoke_run test/bug912_modvar_index_store_test.zbr "b1 9 7 2"
smoke_run test/bug912_modvar_index_store_test.zbr "b2 9 42 2"
smoke_run test/bug920_generic_ctor_sig_arg_test.zbr "bug920: OK"
smoke_run test/bug920_generic_ctor_sig_arg_test.zbr "a 5 0"
smoke_run test/bug920_generic_ctor_sig_arg_test.zbr "b abc ?"
smoke_run test/bug920_generic_ctor_sig_arg_test.zbr "c 3 10"
smoke_run test/bug920_generic_ctor_sig_arg_test.zbr "c2 4 10"
smoke_run test/bug920_generic_ctor_sig_arg_test.zbr "g true false"
smoke_run test/bug921_mixin_bare_call_test.zbr "bug921: OK"
smoke_run test/bug921_mixin_bare_call_test.zbr "c1 2 2"
smoke_run test/bug923_unused_type_param_test.zbr "bug923: OK"
smoke_run test/bug923_unused_type_param_test.zbr "marker 7 7"
smoke_run test/bug923_unused_type_param_test.zbr "box 2 5"
smoke_run test/bug923_unused_type_param_test.zbr "pair a2"
smoke_run test/bug915_elif_as_name_test.zbr "bug915: OK"
smoke_run test/bug915_elif_as_name_test.zbr "elif 2 20"
smoke_run test/bug918_every_path_returns_test.zbr "bug918: OK"
smoke_run test/bug918_every_path_returns_test.zbr "paths 1 -1 4 5 9 1 two -"
smoke_run test/bug908_map_loop_discard_test.zbr "bug908: OK"
smoke_run test/bug908_map_loop_discard_test.zbr "map 3 3 2 3"
smoke_run test/bug885_uint_loop_bound_test.zbr "bug885: OK"
smoke_run test/bug885_uint_loop_bound_test.zbr "u1 6 35 45"
smoke_run test/bug891_module_list_index_assign_test.zbr "bug891: OK"
smoke_run test/bug891_module_list_index_assign_test.zbr "gl 5 2 13 9"
smoke_run test/bug884_lambda_returns_lambda_test.zbr "bug884: OK"
smoke_run test/bug884_lambda_returns_lambda_test.zbr "m7 34 56 42 8"
smoke_run test/gh63_inferred_tuple_loop_test.zbr "gh63: OK"
smoke_run test/gh63_inferred_tuple_loop_test.zbr "inferred 3 xy"
smoke_run test/gh63_inferred_tuple_loop_test.zbr "call 5e"
smoke_run test/gh63_inferred_tuple_loop_test.zbr "tri 2 b false"
smoke_run test/gh63_inferred_tuple_loop_test.zbr "skip 2 false"
smoke_tc_fail test/fail_fixtures/gh63_tuple_loop_arity_fail.zbr 'gh63_tuple_loop_arity_fail.zbr:6:5: error: the tuples in this list have 3 fields and the loop names 2'
smoke_tc_fail test/fail_fixtures/gh63_tuple_loop_arity_fail.zbr 'gh63_tuple_loop_arity_fail.zbr:9:5: error: the tuples in this list have 3 fields and the loop names 2 -- name every field, `_` for one you do not need: `for x, y, _ in ...`'
smoke_tc_fail test/fail_fixtures/gh63_tuple_loop_arity_fail.zbr 'gh63_tuple_loop_arity_fail.zbr:12:5: error: the tuples in this list have 2 fields and the loop names 3'
smoke_run test/gh67_file_exists_bad_name_test.zbr "gh67: OK"
smoke_run test/gh67_file_exists_bad_name_test.zbr "mangled false"
smoke_run test/gh67_file_exists_bad_name_test.zbr "dir true"
smoke_run test/gh68_delete_bad_name_test.zbr "gh68: OK"
smoke_run test/gh68_delete_bad_name_test.zbr "tryDeleteAll mangled true"
smoke_run test/gh68_delete_bad_name_test.zbr "tryDelete on dir false"
smoke_run test/v_delete_absent_test.zbr "v_delete_absent: OK"
smoke_run test/v_delete_absent_test.zbr "tryDelete missing true"
smoke_run test/v_delete_absent_test.zbr "tryDelete on dir false still there true"
# pins: GH-70 the plain deletes, run on the Zig route here; tools/v_check.sh runs the V route
smoke_run test/v_delete_plain_test.zbr "v_delete_plain: OK"
smoke_run test/v_delete_plain_test.zbr "Dir.deleteAll on file gone true"
smoke_run test/v_delete_plain_test.zbr "neighbour kept true"
smoke_run test/bug921_mixin_bare_call_test.zbr "c2 -1"
smoke_run test/bug921_mixin_bare_call_test.zbr "c3 2"
smoke_run test/bug921_mixin_bare_call_test.zbr "b1 7 1"
smoke_tc_fail test/bug921_mixin_bare_undefined_test.zbr "undefined name: 'flush'"
smoke_run test/bug912_modvar_index_store_test.zbr "b3 8 5 7 6"
smoke_run test/bug889_struct_element_place_test.zbr "struct_element_place: OK"
smoke_run test/bug889_struct_element_place_test.zbr "e10 6 6 51"
smoke_run test/bug889_struct_element_place_test.zbr "e19 2"
smoke_run test/bug889_struct_element_place_test.zbr "e23 15 15 41"
smoke_run test/bug889_struct_element_place_test.zbr "e28 30 4 1"
smoke_run test/bug889_struct_element_edges_test.zbr "edges: OK"
smoke_run test/bug889_struct_element_edges_test.zbr "g3 5 4"
smoke_run test/bug889_struct_element_edges_test.zbr "g10 caught negative 4"
smoke_run test/bug882_v_long_chain_test.zbr "long_chain: OK"
smoke_run test/bug882_v_long_chain_test.zbr "l2 false 2"
smoke_run test/bug883_v_catch_capture_test.zbr "catch_capture: OK"
smoke_run test/bug883_v_catch_capture_test.zbr "m3 abc!"
smoke_run test/v_struct_field_global_name_test.zbr "field_global_name: OK"
smoke_run test/v_struct_field_global_name_test.zbr "s4 45 5"
smoke_run test/bug853_namespace_scope_test.zbr "bug853: OK"
smoke_run test/v_namespace_scope_test.zbr "v_namespace_scope: OK"
smoke_run test/v_namespace_scope_test.zbr "after 53 56 file k 7000 pick 12"
smoke_run test/v_namespace_names_test.zbr "v_namespace_names: OK"
smoke_run test/v_namespace_names_test.zbr "exposed 234 2 1 30"
smoke_run test/v_namespace_names_test.zbr "builtin true false ctor 1 2 1 param 13"
smoke_run test/bug807_v_type_letter_test.zbr "bug807: OK"
smoke_run test/bug807_v_type_letter_test.zbr "struct 1"
smoke_tc_fail test/fail_fixtures/bug853_class_scope_leak_test.zbr "bug853_class_scope_leak_test.zbr:11:20: error: undefined name: 'scale'"
smoke_tc_fail test/fail_fixtures/bug853_namespace_class_body_test.zbr "bug853_namespace_class_body_test.zbr:8:25: error: undefined name: 'nosuchname'"
smoke_tc_fail test/fail_fixtures/bug853_namespace_var_runtime_test.zbr "bug853_namespace_var_runtime_test.zbr:4:5: error: a namespace \`var\` needs a literal initial value"
smoke_run test/bug849_tostring_atomic_test.zbr "bug849: OK"
smoke_run test/bug849_tostring_atomic_test.zbr "shown=2"
smoke_run test/bug849_tostring_atomic_test.zbr "t1 t2 n=2"
smoke_tc_fail test/fail_fixtures/bug849_mutating_tostring_shown_test.zbr 'bug849_mutating_tostring_shown_test.zbr:27:11: error: `print` shows a copy of this value, and `Tally`'"'"'s `cue toString` may change its struct'
smoke_tc_fail test/fail_fixtures/bug849_mutating_tostring_shown_test.zbr 'bug849_mutating_tostring_shown_test.zbr:28:21: error: a `${}` hole shows a copy'
smoke_tc_fail test/fail_fixtures/bug849_mutating_tostring_shown_test.zbr 'bug849_mutating_tostring_shown_test.zbr:31:11: error: `print` shows a copy of this value (it holds a `Tally`)'
smoke_tc_fail test/fail_fixtures/bug849_mutating_tostring_shown_test.zbr 'bug849_mutating_tostring_shown_test.zbr:33:11: error: `print` shows a copy'
smoke_tc_fail test/fail_fixtures/bug849_mutating_tostring_shown_test.zbr 'bug849_mutating_tostring_shown_test.zbr:34:13: error: `.join()` shows a copy'
smoke_tc_fail test/fail_fixtures/bug849_mutating_tostring_shown_test.zbr 'bug849_mutating_tostring_shown_test.zbr:35:13: error: `.toString()` shows a copy'
smoke_tc_fail test/fail_fixtures/bug849_tostring_changes_nonatomic_test.zbr 'bug849_tostring_changes_nonatomic_test.zbr:25:8: error: `AddsToList`'"'"'s `cue toString` calls `.lines.add()`, which changes the container `.lines`'
smoke_tc_fail test/fail_fixtures/bug849_tostring_changes_nonatomic_test.zbr 'bug849_tostring_changes_nonatomic_test.zbr:35:8: error: `BumpsInner`'"'"'s `cue toString` calls `.inner.bump()`, which changes `.inner`'
smoke_tc_fail test/fail_fixtures/bug849_tostring_changes_nonatomic_test.zbr 'bug849_tostring_changes_nonatomic_test.zbr:45:8: error: `SetsStructField`'"'"'s `cue toString` assigns `.box.n`'
smoke_tc_fail test/fail_fixtures/bug849_tostring_changes_nonatomic_test.zbr 'bug849_tostring_changes_nonatomic_test.zbr:58:8: error: `ThroughHelper`'"'"'s `cue toString` calls `.note()`, which calls `.seen.add()`'
smoke_run test/bug822_user_type_arith_ok_test.zbr "bug822 ok: 2 -4 7 xV(4) ab1 -128 -2.5 -4"
# BUG-823: `~` on an int literal emitted `(~3)`, which zig refuses on a comptime_int.
smoke_run test/bug823_bitnot_literal_test.zbr "bug823 ok: -4 -256 -4 4 -1"
# BUG-781: a tuple indexed with brackets went to zig through _zbr_at; refused at -c, literal and computed index.
smoke_tc_fail test/fail_fixtures/bug781_tuple_bracket_index_fail_test.zbr "bug781_tuple_bracket_index_fail_test.zbr:10:11: error: a tuple's elements are read with a dot"
smoke_tc_fail test/fail_fixtures/bug781_tuple_bracket_index_fail_test.zbr "bug781_tuple_bracket_index_fail_test.zbr:12:11: error: a tuple cannot be indexed with"
smoke_tc_fail test/fail_fixtures/bug781_tuple_bracket_index_fail_test.zbr "bug781_tuple_bracket_index_fail_test.zbr:13:11: error: a tuple's elements are read with a dot"
smoke_run test/bug553_struct_literal_equals_test.zbr "bug553: true true true"
# BUG-785: a runtime int initialising or assigned to a float / float? / float32 widens.
smoke_run test/bug785_int_init_widens_float_test.zbr "bug785: 3.0 3.0 3.0 3.0 5.0 3 4.0 2.0 3.0"
smoke_run test/bug785_int_init_widens_float_test.zbr "bug785 assign: 3.0 3.0 3.0"
# BUG-784: a class value into an OPTIONAL interface (and a plain local assignment, a field default) -- zig refused the bare *Dog.
smoke_run test/bug784_optional_iface_coerce_test.zbr "bug784: ctor ident assign plain list"
smoke_run test/bug784_optional_iface_coerce_test.zbr "bug784: ctorarg method default ret param none"
smoke_run test/bug784_optional_dep_iface_test.zbr "bug784 dep: dog rex | dog ctor | dog assign | dog listed | dog field | dog ret | dog param | none"
# BUG-787/789/790: one equality rule for a derive(Eq) field, an optional operand and contains.
smoke_run test/bug789_equality_paths_test.zbr "787: TF TFT TF"
smoke_run test/bug789_equality_paths_test.zbr "789 struct: TTTFT"
smoke_run test/bug789_equality_paths_test.zbr "789 class: TTTFT"
smoke_run test/bug789_equality_paths_test.zbr "789 identity: TF"
smoke_run test/bug789_equality_paths_test.zbr "790: TF TF TF TF"
# BUG-794: a derive(Debug) char field prints the character, not its number.
smoke_run test/bug794_derive_debug_char_test.zbr "P(c=q, s=hi, n=3)"
smoke_run test/bug794_derive_debug_char_test.zbr "P(c=é, s=x, n=0)"
smoke_run test/bug794_derive_debug_char_test.zbr "P(c=z, s=y, n=1)"
# BUG-793: a constructor (struct, class) or a call in an interpolation hole -- zig refused the bare struct-literal receiver.
smoke_run test/bug793_ctor_in_interp_hole_test.zbr "a One(x=4) b Named(s=hi) c Box<3> d Named(s=q) e One(x=7)"
# BUG-798..803: calls through an interface receiver -- omitted default, class into an interface param, an inherited method's type, named order, a sig argument, a param named f.
smoke_run test/bug798_iface_call_test.zbr "798: a meets dog a | a#7 | a#3 | hi x | HI y"
smoke_run test/bug798_iface_call_test.zbr "799: a meets dog b | a sees dog b | c meets dog b"
smoke_run test/bug798_iface_call_test.zbr "800: a#7! | 3 | 30 | -1"
smoke_run test/bug798_iface_call_test.zbr "801: c:4 d:5 | 802: 2 2 | 803: 8 10"
smoke_run test/bug806_union_eq_test.zbr "806 ctor: TFF TF TTF TF"
smoke_run test/bug806_union_eq_test.zbr "806 vars: TFFT TTF"
smoke_run test/bug806_union_eq_test.zbr "806 tag: TFT"
smoke_run test/bug808_struct_field_eql_test.zbr "808 struct: [true] [false]"
smoke_run test/bug808_struct_field_eql_test.zbr "808 iface: [true] [false]"
smoke_run test/bug788_iface_eq_test.zbr "788 dog: TFT"
smoke_run test/bug788_iface_eq_test.zbr "788 cue: TFF"
smoke_run test/bug788_iface_eq_test.zbr "788 mixed: FTF"
smoke_run test/bug788_iface_eq_test.zbr "788 list: TFTF"
smoke_run test/bug788_iface_eq_test.zbr "788 widen: TT"
smoke_run test/bug788_iface_eq_test.zbr "788 class: TTFT"
smoke_run test/bug788_iface_eq_test.zbr "788 opt: TTTFF"
smoke_run test/bug809_list_lit_iface_test.zbr "809 init: 2 ab"
smoke_run test/bug809_list_lit_iface_test.zbr "809 assign: 1 b"
smoke_run test/bug809_list_lit_iface_test.zbr "809 arg: ab"
smoke_run test/bug809_list_lit_iface_test.zbr "809 ret: 2 ab"
smoke_run test/bug809_list_lit_iface_test.zbr "809 field: 2 b 0.5"
smoke_run test/bug809_list_lit_iface_test.zbr "809 mixed: ba"
smoke_run test/bug809_list_lit_iface_test.zbr "809 contains: true"
smoke_run test/bug809_list_lit_iface_test.zbr "809 plain: a"
smoke_run test/bug811_iface_var_init_call_test.zbr "811: bbbb"
smoke_run test/bug792_opt_class_iface_test.zbr "792 init: found nil"
smoke_run test/bug792_opt_class_iface_test.zbr "792 arg: found none"
smoke_run test/bug792_opt_class_iface_test.zbr "792 ret: found nil"
smoke_run test/bug792_opt_class_iface_test.zbr "792 assign: found nil"
smoke_run test/bug792_opt_class_iface_test.zbr "792 field: found found nil found"
smoke_run test/bug792_opt_class_iface_test.zbr "792 list: found nil nil found"
smoke_run test/bug792_opt_class_iface_test.zbr "792 generic: box nil"
smoke_run test/bug792_opt_iface_dep_test.zbr "792 dep: pig nil pig cat cat nil"
# BUG-791: @derive on a class is refused at the @derive, naming the cue spelling.
smoke_tc_fail test/fail_fixtures/bug791_derive_on_class_test.zbr "bug791_derive_on_class_test.zbr:3:1: error: \`@derive\` applies only to a \`struct\`; on a class write the cue itself"
smoke_tc_fail test/fail_fixtures/bug552_def_next_not_iterable_test.zbr "bug552_def_next_not_iterable_test.zbr:17:5: error: 'Ticker' is not iterable"
smoke_tc_fail test/fail_fixtures/bug551_order_no_compare_test.zbr "bug551_order_no_compare_test.zbr:11:11: error: 'V' has no ordering"
smoke_tc_fail test/fail_fixtures/bug551_struct_eq_no_equals_test.zbr "bug551_struct_eq_no_equals_test.zbr:10:11: error: struct 'P' has no equality"
smoke_run test/bug551_552_cues_ok_test.zbr "bug551_552: true true true false 10"
smoke_tc_fail test/fail_fixtures/bug551_sort_no_compare_test.zbr "bug551_sort_no_compare_test.zbr:13:8: error: 'V' has no ordering: \`.sort()\`"
smoke_run test/bug551_sort_ok_test.zbr "bug551_sort: 123 45 1"
smoke_tc_fail test/fail_fixtures/bug608_assign_for_in_var_test.zbr "bug608_assign_for_in_var_test.zbr:9:9: error: cannot assign to 'x'"
smoke_run test/bug608_for_vars_ok_test.zbr "bug608: 135 11 21 7"
smoke_run test/bug606_closure_comparator_test.zbr "bug606: [3, 2, 1] [\"ccc\", \"bb\", \"a\"] [4, 5, 6] [1, 2, 3] [7, 8, 9]"
smoke_run test/bug569_capture_refs_test.zbr "bug569: 7 2 11"
smoke_run test/bug609_enum_order_test.zbr "bug609: [red, green, blue] true false true true [hi, mid, lo] true"
smoke_tc_fail test/fail_fixtures/bug609_interface_sort_test.zbr "bug609_interface_sort_test.zbr:17:8: error: 'Shape' is an interface, which has no ordering"
smoke_tc_fail test/fail_fixtures/bug609_interface_lt_test.zbr "bug609_interface_lt_test.zbr:17:11: error: 'Shape' is an interface, which has no ordering"
smoke_tc_fail test/fail_fixtures/unordered_enum_lt_test.zbr "unordered_enum_lt_test.zbr:10:16: error: 'Suit' is \`@unordered\`"
smoke_tc_fail test/fail_fixtures/unordered_enum_sort_test.zbr "unordered_enum_sort_test.zbr:12:8: error: 'Suit' is \`@unordered\`"
smoke_tc_fail test/fail_fixtures/unordered_misplaced_test.zbr "unordered_misplaced_test.zbr:5:1: error: \`@unordered\` applies to an \`enum\`"
smoke_run test/unordered_enum_ok_test.zbr "unordered: [clubs, hearts] true true true"
smoke_run test/bug610_string_order_operands_test.zbr "bug610: true true true true true [hearts, spades]"
smoke_run test/bug569_shared_written_test.zbr "bug569_written: 1"
smoke_run test/bug569_shared_rebound_test.zbr "bug569_rebound: 5"
smoke_tc_fail test/fail_fixtures/bug569_go_implicit_capture_test.zbr "bug569_go_implicit_capture_test.zbr:7:9: error: a \`sys.go\` closure names what it uses"
smoke_run test/bug569_shared_struct_field_test.zbr "bug569_struct_field: 5"
smoke_run test/bug569_shared_struct_method_test.zbr "bug569_struct_method: 2"
smoke_tc_fail test/fail_fixtures/bug569_for_counter_written_capture_test.zbr "bug569_for_counter_written_capture_test.zbr:10:9: error: 'i' is changed here, and a closure reads it (line 8) -- only a \`var\` local can be shared"
smoke_run_fail test/fail_fixtures/bug569_param_struct_capture_test.zbr "'p' is changed in place, and a closure reads it -- only a \`var\` local can be shared"
smoke_run test/bug569_this_capture_test.zbr "bug569_this: 5 <ab>:ab 6 AB"
smoke_tc_fail test/fail_fixtures/bug569_struct_this_capture_test.zbr "bug569_struct_this_capture_test.zbr:7:31: error: a closure in a struct method cannot read \`this\`"
smoke_tc_fail test/fail_fixtures/bug569_go_this_capture_test.zbr "bug569_go_this_capture_test.zbr:12:21: error: a \`sys.go\` closure names what it uses"
# BUG-629: a reassigned, unannotated lambda local is a sig value; one whose type cannot be named is refused
smoke_run test/bug629_lambda_reassign_test.zbr "bug629: 4 4,9 21 2 42 11 1,100 6 60 6 4,10 102 3 5"
smoke_tc_fail test/fail_fixtures/bug629_opaque_lambda_reassign_fail.zbr "bug629_opaque_lambda_reassign_fail.zbr:8:5: error: 'h' holds a lambda whose type cannot be named, so it cannot be reassigned"
smoke_tc_fail test/fail_fixtures/bug629_opaque_lambda_reassign_fail.zbr "bug629_opaque_lambda_reassign_fail.zbr:11:5: error: 'g' holds a lambda whose type cannot be named, so it cannot be reassigned"
smoke_tc_fail test/fail_fixtures/bug629_opaque_lambda_reassign_fail.zbr "bug629_opaque_lambda_reassign_fail.zbr:15:5: error: 'r' holds a lambda whose type cannot be named, so it cannot be reassigned"
smoke_tc_fail test/fail_fixtures/bug612_lambda_body_method_test.zbr "bug612_lambda_body_method_test.zbr:5:34: error: 'str' has no method 'toUpper'"
smoke_tc_fail test/fail_fixtures/bug612_lambda_param_assign_test.zbr "bug612_lambda_param_assign_test.zbr:6:9: error: cannot assign to parameter 'x'"
smoke_run test/bug612_lambda_body_ok_test.zbr "bug612: [3, 6, 9] 18 2 6 3"
smoke_tc_fail test/fail_fixtures/bug613_lambda_local_shadow_test.zbr "bug613_lambda_local_shadow_test.zbr:8:9: error: \`k\` is already declared where this lambda can see it"
smoke_run test/bug613_lambda_locals_ok_test.zbr "bug613: 1 5 5"
smoke_tc_fail test/fail_fixtures/bug613_lambda_if_as_shadow_test.zbr "bug613_lambda_if_as_shadow_test.zbr:12:9: error: \`y\` is already declared on line 10"
smoke_tc_fail test/fail_fixtures/bug613_lambda_branch_as_shadow_test.zbr "bug613_lambda_branch_as_shadow_test.zbr:12:13: error: \`r\` is already declared on line 9"
smoke_tc_fail test/fail_fixtures/bug613_catch_binding_shadow_test.zbr "bug613_catch_binding_shadow_test.zbr:13:16: error: \`e\` is already declared on line 11"
smoke_run test/bug613_bindings_ok_test.zbr "bug613b: 2 3 6 1 3 106 4 10"
smoke_run test/bug616_sortby_keys_test.zbr "bug616: cab bac abc abc"
smoke_run test/bug618_intern_program_arena_test.zbr "bug618: tick 1999 | made-inside-2000 | made-inside-2000"
smoke_run test/bug617_scoped_arena_frees_test.zbr "bug617: OK"
# BUG-696: a scoped block is backed by smp_allocator, not one OS call per chunk; under
# --single-threaded (where SmpAllocator does not compile) it keeps the page allocator.
smoke_run test/bug696_scoped_backing_test.zbr "bug696: OK smp"
smoke_run_flag test/bug696_scoped_backing_test.zbr --single-threaded "bug696: OK page"
smoke_run test/hashmap_clear_test.zbr "hashmap_clear: 0 1 3 1 seven none"
smoke_run test/float_round_rule_test.zbr "float_round: 2.67 0.12 2 -2 1.4 2.67 2.67e0"
smoke_run test/float_round_rule_test.zbr "float_round_halves: 0 2 -0.00 10.00 1.00e1"
smoke_run test/float_round_rule_test.zbr "float_round_pad: [    2.67] [2.67    ] [**2.67***]"
# BUG-631: the `0` flag pads after the sign; an explicit `0>` fill does not.
smoke_run test/bug631_zero_pad_sign_test.zbr "bug631: [-005] [0005] [-005] [00-5] [-002.5] [-002.5] [-123456] [000.50]"
# BUG-628: a method that throws by inference (a `raise`, no `throws`) is a throws callee --
# a class method, a bare owner call and a struct method, each refused at its line.
smoke_tc_fail test/fail_fixtures/bug628_inferred_throws_call_test.zbr "bug628_inferred_throws_call_test.zbr:12:16: error: throws call needs '?'"
smoke_tc_fail test/fail_fixtures/bug628_inferred_throws_call_test.zbr "bug628_inferred_throws_call_test.zbr:23:15: error: throws call needs '?'"
smoke_tc_fail test/fail_fixtures/bug628_inferred_throws_call_test.zbr "bug628_inferred_throws_call_test.zbr:25:15: error: throws call needs '?'"
smoke_tc_fail test/fail_fixtures/bug628_inferred_throws_call_test.zbr "bug628_inferred_throws_call_test.zbr:26:21: error: \`Box.caller\` cannot fail"
# BUG-680: DateTime is a checked type -- an unknown member is refused naming the real one, and
# the type can be named as a field, parameter, return, List element and optional.
smoke_tc_fail test/fail_fixtures/bug680_datetime_unknown_member_test.zbr "bug680_datetime_unknown_member_test.zbr:7:13: error: 'DateTime' has no field 'epochMs'; the milliseconds since the epoch are toEpoch()"
smoke_run test/bug680_datetime_type_test.zbr "bug680: ok"
# BUG-680: CsvTable / CsvWriter / HttpResponse refuse a member they do not have (t.rows compiled before).
smoke_tc_fail test/fail_fixtures/bug680_runtime_obj_members_test.zbr "bug680_runtime_obj_members_test.zbr:8:13: error: 'CsvTable' has no method 'rowCnt'"
smoke_tc_fail test/fail_fixtures/bug680_runtime_obj_members_test.zbr "bug680_runtime_obj_members_test.zbr:9:13: error: 'CsvTable.rows' is a method -- call it: rows()"
smoke_tc_fail test/fail_fixtures/bug680_runtime_obj_members_test.zbr "bug680_runtime_obj_members_test.zbr:11:13: error: 'CsvWriter' has no method 'bild'"
smoke_tc_fail test/fail_fixtures/bug680_runtime_obj_members_test.zbr "bug680_runtime_obj_members_test.zbr:13:13: error: 'HttpResponse' has no field 'body'; the response body is .text"
smoke_tc_fail test/fail_fixtures/bug680_runtime_obj_members_test.zbr "bug680_runtime_obj_members_test.zbr:14:13: error: 'HttpResponse' has no method 'withHeadr'"
smoke_tc_fail test/fail_fixtures/bug680_runtime_obj_members_test.zbr "bug680_runtime_obj_members_test.zbr:16:14: error: 'CalendarView' has no field 'yeer'"
smoke_tc_fail test/fail_fixtures/bug680_runtime_obj_members_test.zbr "bug680_runtime_obj_members_test.zbr:18:10: error: 'ThreadPool' has no method 'wiat'"
# BUG-685: Http.serve's handler shape -- one parameter, returns HttpResponse -- is checked at -c.
smoke_tc_fail test/fail_fixtures/bug685_http_serve_handler_shape_test.zbr "bug685_http_serve_handler_shape_test.zbr:16:10: error: Http.serve's handler takes ONE parameter, the HttpRequest, and returns the HttpResponse; this one takes 2"
smoke_tc_fail test/fail_fixtures/bug685_http_serve_handler_shape_test.zbr "bug685_http_serve_handler_shape_test.zbr:19:10: error: Http.serve's handler takes ONE parameter, the HttpRequest, and returns the HttpResponse; this one takes 2"
smoke_tc_fail test/fail_fixtures/bug685_http_serve_handler_shape_test.zbr "bug685_http_serve_handler_shape_test.zbr:20:10: error: Http.serve's handler must return an HttpResponse; this one declares no return type"
smoke_tc_fail test/fail_fixtures/bug685_http_serve_handler_shape_test.zbr "bug685_http_serve_handler_shape_test.zbr:21:10: error: Http.serve's handler must return an HttpResponse, not 'str'"
smoke_run test/bug628_inferred_throws_ok_test.zbr "bug628: 9 5 8"
# BUG-626: a container whose element type differs from the slot's -- a return, a field store,
# a call argument, typed vars (List, optional element, HashMap, Set, nested) and an assignment.
smoke_tc_fail test/fail_fixtures/bug626_container_elem_mismatch_test.zbr "bug626_container_elem_mismatch_test.zbr:9:12: error: type mismatch: expected List(int), got List(str)"
smoke_tc_fail test/fail_fixtures/bug626_container_elem_mismatch_test.zbr "bug626_container_elem_mismatch_test.zbr:14:18: error: type mismatch: expected List(int), found List(str)"
smoke_tc_fail test/fail_fixtures/bug626_container_elem_mismatch_test.zbr "bug626_container_elem_mismatch_test.zbr:18:13: error: type mismatch: expected List(str), got List(int)"
smoke_tc_fail test/fail_fixtures/bug626_container_elem_mismatch_test.zbr "bug626_container_elem_mismatch_test.zbr:19:24: error: type mismatch: expected List(str), found List(int)"
smoke_tc_fail test/fail_fixtures/bug626_container_elem_mismatch_test.zbr "bug626_container_elem_mismatch_test.zbr:20:24: error: type mismatch: expected List(int), found List(int?)"
smoke_tc_fail test/fail_fixtures/bug626_container_elem_mismatch_test.zbr "bug626_container_elem_mismatch_test.zbr:22:33: error: type mismatch: expected HashMap(str, str), found HashMap(str, int)"
smoke_tc_fail test/fail_fixtures/bug626_container_elem_mismatch_test.zbr "bug626_container_elem_mismatch_test.zbr:24:24: error: type mismatch: expected Set(str), found Set(int)"
smoke_tc_fail test/fail_fixtures/bug626_container_elem_mismatch_test.zbr "bug626_container_elem_mismatch_test.zbr:26:31: error: type mismatch: expected List(List(str)), found List(List(int))"
smoke_tc_fail test/fail_fixtures/bug626_container_elem_mismatch_test.zbr "bug626_container_elem_mismatch_test.zbr:28:9: error: type mismatch: expected List(str), found List(int)"
smoke_run test/bug626_container_elem_ok_test.zbr "bug626: 2 0 6 2 1 1 1"
# BUG-632: a list literal ARGUMENT takes the parameter's element type (free fn, method, owner call).
smoke_run test/bug632_list_literal_arg_test.zbr "bug632: 3.0 3.5 3 2 3 2"
# BUG-630: a function value with a different signature than its function-typed slot -- a return,
# an assignment (return type, arity), a typed `sig` var and a call argument.
smoke_tc_fail test/fail_fixtures/bug630_fn_signature_mismatch_test.zbr "bug630_fn_signature_mismatch_test.zbr:11:5: error: a function cannot go into this function-typed slot: it returns float where int is expected"
smoke_tc_fail test/fail_fixtures/bug630_fn_signature_mismatch_test.zbr "bug630_fn_signature_mismatch_test.zbr:15:5: error: a function cannot go into this function-typed slot: it returns float where int is expected"
smoke_tc_fail test/fail_fixtures/bug630_fn_signature_mismatch_test.zbr "bug630_fn_signature_mismatch_test.zbr:16:5: error: a function cannot go into this function-typed slot: it takes 0 argument(s) where 1 are expected"
smoke_tc_fail test/fail_fixtures/bug630_fn_signature_mismatch_test.zbr "bug630_fn_signature_mismatch_test.zbr:17:5: error: a function cannot go into 'o': its parameter 1 is str where int is expected"
smoke_tc_fail test/fail_fixtures/bug630_fn_signature_mismatch_test.zbr "bug630_fn_signature_mismatch_test.zbr:18:11: error: a function cannot go into parameter 'f': it takes 2 argument(s) where 1 are expected"
smoke_run test/bug630_fn_signature_ok_test.zbr "bug630: 4 4 101 8 true"
# BUG-565: `@[...]` removed, refused naming `[...]`; `x in [a, b]` of primitives is the inline
# tuple test (no List built) -- and BUG-633: a list of collections compares by contents.
smoke_tc_fail test/fail_fixtures/bug564_closer_on_lambda_body_line_test.zbr "bug564_closer_on_lambda_body_line_test.zbr:8:22: error: \`)\` closes the call or literal around a statement-body lambda"
smoke_tc_fail test/fail_fixtures/bug565_at_bracket_removed_test.zbr "bug565_at_bracket_removed_test.zbr:4:16: error: \`@[...]\` was removed: write \`[...]\`"
smoke_run test/bug565_in_list_literal_test.zbr "bug565: 3 true true false true"
smoke_emit_contains test/bug565_in_list_literal_test.zbr "_zebra_in(i, .{3, 500, 999})"
smoke_run test/bug620_raw_string_dquote_test.zbr "bug620: 16 4 1 5 4 true true"
smoke_run test/bug621_indexed_for_iterators_test.zbr "bug621: 3 0a1b2c0x1y 3 1 20 02 9 k7 80"
smoke_run test/bug622_nested_try_in_catch_test.zbr "bug622: x!! caught y!!"
smoke_run test/bug623_624_ref_field_pass_assign_test.zbr "bug623_624: 1 5 7 9 6 3"
smoke_run test/bug546_catch_can_fail_test.zbr "bug546: 10 20 30 40 50 7"
smoke_tc_fail test/fail_fixtures/bug546_catch_cannot_fail_fail.zbr 'bug546_catch_cannot_fail_fail.zbr:14:12: error: `three` cannot fail (it does not throw), so this `?` has nothing to handle: drop the `?`'
smoke_tc_fail test/fail_fixtures/bug546_catch_cannot_fail_fail.zbr 'bug546_catch_cannot_fail_fail.zbr:17:13: error: `three` cannot fail (it does not throw), so this `catch` has nothing to handle: drop the `catch` and its fallback'
smoke_tc_fail test/fail_fixtures/bug546_catch_cannot_fail_fail.zbr 'error: `Counter.get` cannot fail'
smoke_tc_fail test/fail_fixtures/bug546_catch_cannot_fail_fail.zbr 'error: `File.listDir` cannot fail'
smoke_run test/bug531_chain_runtime_recv_test.zbr "bug531: 2 true 0 1 2"
smoke_run test/bug563_sig_list_literal_test.zbr "bug563: 52 3"
smoke_tc_fail test/fail_fixtures/bug563_lambda_list_unannotated_fail.zbr "a list of functions needs its element type named"
smoke_run test/bug625_optional_type_arg_no_throw_test.zbr "bug625: 3 1"
smoke_tc_fail test/fail_fixtures/bug627_typed_var_unknown_method_fail.zbr "bug627_typed_var_unknown_method_fail.zbr:6:22: error: 'str' has no method 'toCPtr'"
smoke_tc_fail test/fail_fixtures/bug627_typed_var_unknown_method_fail.zbr "bug627_typed_var_unknown_method_fail.zbr:7:27: error: 'str' has no method 'sizee'"
smoke_tc_fail test/fail_fixtures/bug627_typed_var_unknown_method_fail.zbr "bug627_typed_var_unknown_method_fail.zbr:8:21: error: 'str' has no method 'lenn'"
# BUG-534: the checked sized-integer conversions (toInt8..toInt64, toUint, toUint8..toUint64),
# a conversion that does not fit trapping, and the refusal of a named int into a sized slot.
smoke_run test/bug534_sized_conversions_test.zbr "bug534: OK"
smoke_run_fail test/bug534_conversion_trap_test.zbr "integer conversion out of range: 300 does not fit in byte"
smoke_tc_fail test/fail_fixtures/bug534_int_into_sized_slot_fail.zbr "bug534_int_into_sized_slot_fail.zbr:15:7: error: type mismatch: expected uint64, got int -- convert it with"
smoke_tc_fail test/fail_fixtures/bug534_int_into_sized_slot_fail.zbr "bug534_int_into_sized_slot_fail.zbr:16:35: error: type mismatch: expected uint64, got int -- convert it with"
smoke_tc_fail test/fail_fixtures/bug534_int_into_sized_slot_fail.zbr "bug534_int_into_sized_slot_fail.zbr:17:20: error: type mismatch: expected int32, found uint64 -- convert it with"
smoke_tc_fail test/fail_fixtures/bug534_int_into_sized_slot_fail.zbr "bug534_int_into_sized_slot_fail.zbr:18:7: error: type mismatch: expected byte, got int"
smoke_tc_fail test/fail_fixtures/bug534_int_into_sized_slot_fail.zbr "bug534_int_into_sized_slot_fail.zbr:20:5: error: type mismatch: expected uint32, found int -- convert it with"
smoke_tc_fail test/fail_fixtures/bug534_int_into_sized_slot_fail.zbr "bug534_int_into_sized_slot_fail.zbr:24:12: error: type mismatch: expected int, got uint64 -- convert it with"
smoke_quine test/quine_test.zbr
smoke_tc_fail test/fail_fixtures/bug616_sortby_unordered_key_test.zbr "bug616_sortby_unordered_key_test.zbr:16:8: error: 'Suit' is \`@unordered\`"
smoke_tc_fail test/fail_fixtures/bug616_sortby_no_compare_key_test.zbr "bug616_sortby_no_compare_key_test.zbr:18:8: error: 'P' has no ordering, so it cannot be a \`.sortBy\` key"
smoke_tc_fail test/fail_fixtures/bug614_assert_test.zbr "bug614_assert_test.zbr:15:34: error: str.count expects 1 argument, got 0"
smoke_tc_fail test/fail_fixtures/bug614_raise_test.zbr "bug614_raise_test.zbr:8:13: error: str.count expects 1 argument, got 0"
smoke_tc_fail test/fail_fixtures/bug614_copy_out_test.zbr "bug614_copy_out_test.zbr:9:13: error: str.count expects 1 argument, got 0"
smoke_tc_fail test/fail_fixtures/bug614_destruct_test.zbr "bug614_destruct_test.zbr:8:21: error: str.count expects 1 argument, got 0"
smoke_tc_fail test/fail_fixtures/bug614_require_test.zbr "bug614_require_test.zbr:8:17: error: str.count expects 1 argument, got 0"
smoke_tc_fail test/fail_fixtures/bug614_ensure_test.zbr "bug614_ensure_test.zbr:8:22: error: str.count expects 1 argument, got 0"
smoke_tc_fail test/fail_fixtures/bug615_dup_method_test.zbr "bug615_dup_method_test.zbr:11:8: error: \`width\` is already a member of this type"
smoke_tc_fail test/fail_fixtures/bug615_dup_field_test.zbr "bug615_dup_field_test.zbr:9:8: error: \`w\` is already a member of this type"
smoke_tc_fail test/fail_fixtures/bug615_field_method_test.zbr "bug615_field_method_test.zbr:9:8: error: \`w\` is already a member of this type"
smoke_tc_fail test/fail_fixtures/bug615_static_instance_test.zbr "bug615_static_instance_test.zbr:11:8: error: \`make\` is already a member of this type"
smoke_tc_fail test/fail_fixtures/bug615_struct_field_test.zbr "bug615_struct_field_test.zbr:7:8: error: \`x\` is already a member of this type"
smoke_tc_fail test/fail_fixtures/bug615_top_level_test.zbr "bug615_top_level_test.zbr:8:4: error: \`f\` is already declared at the top of this module"
smoke_tc_fail test/fail_fixtures/bug615_struct_second_test.zbr "bug615_struct_second_test.zbr:7:7: error: \`Point\` is already declared at the top of this module (line 4)"
smoke_run test/bug615_names_ok_test.zbr "bug615: 3 8 100 7 2"
smoke_run test/bug554_yield_over_split_test.zbr "bug554: [a][bb][ccc] 1 2 3"
smoke_tc_fail test/fail_fixtures/bug604_unexposed_test.zbr "bug604_unexposed_test.zbr:6:14: error: undefined name: 'swingClip'"
smoke_tc_fail test/fail_fixtures/bug602_field_default_undefined_test.zbr "bug602_field_default_undefined_test.zbr:6:18: error: undefined name: 'NOPE'"
smoke_tc_fail test/fail_fixtures/bug599_generic_ctor_test.zbr "bug599_generic_ctor_test.zbr:12:13: error: \`Box\` is a generic class: pass its type argument(s) first"
smoke_tc_fail test/bug599_generic_ctor_dep_test.zbr "bug599_generic_ctor_dep_test.zbr:5:13: error: \`Cell\` is a generic class"
smoke_tc_fail test/bug599_generic_ctor_qual_test.zbr "bug599_generic_ctor_qual_test.zbr:5:32: error: \`bug599_generic_lib.Cell\` is a generic class"
smoke_tc_fail test/fail_fixtures/bug600_pipeline_rhs_test.zbr "bug600_pipeline_rhs_test.zbr:5:18: error: the right side of \`->\` must be a call"
smoke_run_fail_once test/fail_fixtures/bug578_body_diag_once_test.zbr "bug578_body_diag_once_test.zbr:9:18: error: 'str' has no method 'toUpper'"
smoke_run_fail_once test/fail_fixtures/bug578_body_diag_once_test.zbr "bug578_body_diag_once_test.zbr:13:14: error: 'str' has no method 'toLower2'"
smoke_warn test/cue_using_def_deprecated_test.zbr "they are cues now -- write \`cue begin()\` and \`cue end()\`"
# Full-corpus sweep (2026-07-24): stale tests using removed syntax, refreshed to
# current forms (print("x") not print "x"; `: T` not `as T`) and now gated.
smoke_run test/branch_inline_return_test.zbr "branch inline return OK"
smoke_run test/branch_exhaustive_test.zbr "branch_exhaustive: OK"
smoke_run test/tuple_test.zbr "tuple_test: OK"
# Audit A3: exhaustive union branch + else must compile (else prong omitted).
smoke_run test/branch_exhaustive_else_test.zbr "branch_exhaustive_else: OK"

# The NEGATIVE siblings of the two above. Both were correctly REJECTED by the compiler and
# declared by nothing, so full_sweep counted each as one of 55 unexplained EMITFAILs and
# registration_check counted them as unasserted debt. Found 2026-08-26 by reading the
# evidence full_sweep had only just started keeping.
smoke_tc_fail test/branch_missing_test.zbr "does not cover variant"
smoke_tc_fail test/branch_infer_miss_test.zbr "does not cover variant"
# Audit B1: indexed for-in `for i, v in list` (i = index, v = element).
smoke_run test/for_indexed_test.zbr "for_indexed: OK"
# Audit B9: `is Union.Variant as n` on an OPTIONAL union (unwrap then tag-check).
smoke_run test/optional_union_is_test.zbr "optional_union_is: OK"
# Audit B12: inline / comma `except` — `base except a = 5, b = 6` (+ assign-except).
smoke_run test/except_inline_test.zbr "except_inline: OK"
# Audit B11: `while var x = EXPR, GUARD` bind-and-guard loop (already implemented).
smoke_run test/while_var_test.zbr "while_var_test: all OK"
# Audit B10: backed enum `enum Status(int)` with explicit member values.
smoke_run test/backed_enum_test.zbr "backed_enum: OK"
# A user method named like a SIMD reduction (sum/dot/max_element/min_element)
# must dispatch to the user method, not @reduce (found while investigating B8).
smoke_run test/struct_simd_name_method_test.zbr "struct_simd_name_method: OK"
# Audit B4: a mutating `capture` closure (`count += 1`) — *@This() self + var binding.
smoke_run test/mutating_capture_test.zbr "mutating_capture: OK"
# Audit B3: params referenced inside a zig"…" literal are used (no `_ = p;` discard).
smoke_run test/ziglit_param_test.zbr "ziglit_param: OK"
# Design-a: `allocate Debug()` = scoped arena + allocation-stats reporter at block exit.
smoke_run test/allocate_debug_stats_test.zbr "allocate_debug_stats: OK"
# Audit B5 (option a): `obj is IFace` — compile-time interface conformance.
smoke_run test/interface_is_test.zbr "interface_is: OK"
# B5 (option b): runtime `is` on an interface-typed value (RTTI via _type_tag).
smoke_run test/interface_rtti_test.zbr "interface_rtti: OK"
# Class→interface coercion passes ctor args (non-default constructor).
smoke_run test/interface_coerce_ctor_test.zbr "interface_coerce_ctor: OK"
# Class→interface coercion at a call-argument position (positional + named).
smoke_run test/interface_coerce_arg_test.zbr "interface_coerce_arg: OK"
# BUG-171: bare `'Z'` char literals (selfhost lexer treated them as strings).
smoke_run test/char_literal_test.zbr "char_literal: OK"
# BUG-170: value struct assigned into a `^T` field is heap-boxed (selfhost genAssign).
smoke_run test/ref_struct_test.zbr "ref_struct_test OK"
# Statement-body lambda in `return` position (bootstrap grammar gap; selfhost ok).
smoke_run test/return_lambda_test.zbr "return_lambda: OK"
# Closure factories: `return <capture closure>` with the struct hoisted to a
# module-level named type so the fn can name it as its return type.
smoke_run test/closure_factory_test.zbr "closure_factory: OK"
# Inline function-pointer type annotation `def(P): R` (an anonymous `sig`).
smoke_run test/fn_type_annotation_test.zbr "fn_type_annotation: OK"
# Nested/higher-order fn-types (selfhost encoding nesting-safety regression guard).
smoke_run test/fn_type_nested_test.zbr "fn_type_nested: OK"
# fn-type call-result inference across plain-local / factory-result / capture-field
# binding scopes (float interpolation discriminates {d} from the {any} fallback).
smoke_run test/fn_type_infer_test.zbr "fn_type_infer: OK"
# Audit B6/B7: struct fields stay contiguous (static var / @once field / mixin
# method must not split instance fields) — genClass emits fields-first.
smoke_run test/field_order_test.zbr "field_order: OK"
# BUG-168: cross-module free fns returning PRIMITIVES typed at call sites
# (concat/arith dispatch); genBinary .add checks both operands.
smoke_run test/bug168_crossmod_prim_return_test.zbr "bug168: OK"

# BUG-172: char/uint (keyword primitives) as a generic type arg (`List(char)`) —
# was rejected as "undefined name" by the selfhost resolver (isBuiltin gap).
smoke_run test/bug172_list_char_test.zbr "bug172: OK"

# BUG-173: untyped local `var` from a string-typed NON-literal init (ternary /
# concat / call) was emitted without a `: []const u8` annotation, so Zig inferred
# a fixed-size `*const [N:0]u8` and a later differently-sized string assignment
# failed to unify. Fixed by mirroring the bootstrap's tcTypeAnnotation fallback.
smoke_run test/bug173_string_coerce_test.zbr "bug173: OK"

# BUG-176: inferred `var cols = s.split(sep)` / `s.lines()` now materializes into a
# List(str) so it is indexable (cols[i], cols.len, cols.at(i)); for-in stays lazy.
smoke_run test/bug176_split_list_test.zbr "bug176: OK"

# BUG-178: str.toString() is identity (not `{}` allocPrint). BUG-177: a List-returning
# call result indexed directly — `f()[i]` — emits `.items[i]` (converges selfhost).
smoke_run test/bug177_178_index_tostring_test.zbr "bug177_178: OK"

# BUG-196: container-method dispatch on a for-binding over List(List(T)) — .len/.at on
# the inner-List loop var must dispatch as a List (genForIn binds the loop var's element type).
smoke_run test/bug196_nested_list_test.zbr "bug196: 43"

# BUG-193: File.listDir ported to the selfhost (was @compileError); returns List(str).
smoke_run test/bug193_listdir_test.zbr "bug193: OK"

# BUG-195: .entries()/.keys()/.values() on a HashMap PARAMETER (a *HashMap) — preamble
# _MapKV derefs the pointer before reading .KV (worked on a local, failed on a param).
smoke_run test/bug195_map_param_test.zbr "bug195: 62"

# BUG-198 guard: non-optional union value -> optional union field (regression guard;
# the reported create()-drops-type bug no longer reproduces — see BUGS.md).
smoke_run test/bug198_union_optional_field_test.zbr "bug198: OK"

# §28j: concurrent allocation on the shared arena is safe (ThreadSafeAllocator wrapper).
# 8 workers each build a 500-element List; the sum must be exact and stable. (The unsafe
# allocate-scope-under-concurrency residual is demonstrated by the unregistered
# arena_concurrency_hazard_test — see docs/concurrency_allocation_design.md.)
smoke_run test/thread_alloc_stress_test.zbr "thread_alloc_stress: OK"

# Empty / marker structs+classes are legal (2026-07-23): body-less struct/class is a
# valid instantiable marker type. grammar.txt MemberBlockOpt; fuzz/FINDINGS.md G2.
smoke_run test/marker_struct_test.zbr "marker: OK"

# BUG-155 (List.set element setter) + BUG-156 (str method on a List.at() result).
smoke_run test/list_setter_parse_test.zbr "list_setter_parse_test OK"

# BUG-137: module var named like a preamble local/param (`total`, `count`) must
# compile (emitted as `_zbr_mv_*`); a shadowing local keeps its bare name.
smoke_run test/module_var_collision_test.zbr "module_var_collision_test: OK"

# BUG-137 residual: for-in / for-num / if-capture bindings also shadow a
# same-named module var (keep the bare name); module vars stay untouched.
smoke_run test/module_var_shadow_test.zbr "module_var_shadow_test: OK"

# BUG-214: `g.send(Msg.bump)` on a MIXED union(enum) Msg (>=1 payload variant).
# A bare no-payload variant is the 1-byte TAG in Zig, not the union, so the
# type-erased MVU send copied @sizeOf(Msg) bytes out of it and aborted.  Runs
# under the stub GUI backend (one frame, no display), so this is a real runtime
# gate: pre-fix it panicked with "incorrect alignment".
smoke_run test/mvu_mixed_union_test.zbr "update: set_label -> hello"

# MVU hierarchy, g.scope(map, view, model) (2026-09-18, QUICKSTART §30 "Components"): one
# Counter component mounted three ways -- two direct mounts told apart ONLY by their map
# (a def and a lambda), and one two levels down, so a scope's parent is itself a scope's
# wrapper. update() prints which mount each message came through; the expected order
# was derived by hand before the first run. Stub backend, one frame.
smoke_run test/gui_scope_test.zbr "pair -> x.n = 99 y.n = 199"

# The frame-callback Gui.run(title, w, h, frame) was RETIRED 2026-09-21 (CHANGELOG): refused
# by name with the MVU signature, instead of codegen padding a 2- or 4-argument call with
# `undefined` for zig to choke on. test/gui_test.zbr is the counter it used to be, as MVU,
# run under the stub (one frame, prints the widgets it declares).
smoke_tc_fail test/fail_fixtures/gui_run_frame_form_test.zbr \
    "Gui.run takes (title, width, height, init, update, view)"
smoke_run test/gui_test.zbr "Done!"

# BUG-215: two-argument `str.indexOf(sub, from)` silently dropped the offset —
# every search restarted at 0.  Found via the IDE crashing on Check / List Targets.
# Was a codegen @compileError (asserted with smoke_emit_contains); #5a moved it into
# the TYPE CHECKER, so it is now rejected before emit with a source location — the
# point of BUG-215, and it generalises from `indexOf` alone to the whole documented
# stdlib surface in both directions (BUG-222 = the too-few half).
smoke_tc_fail test/fail_fixtures/indexof_arity_rejected_test.zbr \
    "str.indexOf expects 1 argument, got 2"

# #5a positive side, and the one that matters more: every call shape the arity
# checker must ACCEPT. A signature table that is WRONG is worse than none — a bad
# row rejects valid code and the user cannot work around it — so the defaulted rows
# are exercised in BOTH forms (`padLeft(20)` and `padLeft(20, ".")`; `fill` really
# does default, confirmed by running it). Also covers a user class with a `count`
# method, to prove an unknown receiver gets NO opinion rather than a stdlib verdict.
smoke_run test/stdlib_arity_ok_test.zbr "stdlib_arity_ok_test: OK"

# BUG-224: `format()` emitted one `.{ x }` tuple PER argument, so allocPrint got N+2
# arguments and any 2+-arg call failed to compile. The 1-arg case worked by coincidence
# and is the only shape the corpus used, which is why no gate saw it. Keep the multi-arg
# lines — a regression is a compile failure, not a wrong value.
smoke_run test/bug224_format_multiarg_test.zbr "bug224_format_multiarg_test: OK"

# BUG-226: `tokenize` was absent from isStrListCallExpr, so a FOR-HEADER call did not
# type its element as str and print emitted `{any}` — rendering `{ 97 }` for `a`. Bound
# form worked, which hid it. The failure is a wrong RENDERING, not a compile error, so
# this must be a run-and-compare fixture; no compile-only gate can see it.
smoke_run test/bug226_tokenize_forheader_test.zbr "bug226_tokenize_forheader_test: OK"

# BUG-218: `str + <number>` in ARGUMENT position used to escape the type checker
# and surface as a Zig error about generated code (_str_concat, a line inside a
# 3,800-line emitted file). Now a Zebra error located in the user's own source.
# String-plus-number in a print is the canonical beginner slip.
smoke_tc_fail test/fail_fixtures/str_plus_number_rejected_test.zbr \
    "cannot concatenate 'str' and 'int'"

# `String` alias removed 2026-09-15 (Sean: "nuke String"). One type, one spelling.
# The parser refuses the old name wherever a type is read, naming `str`.
smoke_tc_fail test/fail_fixtures/string_alias_rejected_test.zbr \
    "\`String\` is not a Zebra type: write \`str\`"

# 2026-09-15: the runtime object receivers (Timer, StringBuilder, Chan, Sqlite*, Tcp/Udp/Ws
# conns, Build/BuildTarget, CodeEditor, Gui, HttpRequest, Regex) are closed tables. The
# fixture's `t.elapsedMs()` is the name QUICKSTART documented and the compiler never had.
smoke_tc_fail test/fail_fixtures/runtime_receiver_unknown_method_test.zbr \
    "'Timer' has no method 'elapsedMs' (elapsed/elapsedMicros/reset)"

# BUG-220: a top-level `def` whose name matches a preamble parameter/local used to
# fail to compile (15 of 16 everyday names — count, data, total, buf, body, color).
# Top-level defs now emit under the reserved `_zbr_fn_` prefix, mirroring `_zbr_mv_`
# for module vars (BUG-137). Exercises declaration, direct call, and — the subtle one
# — a function passed BY VALUE rather than called.
smoke_run test/toplevel_name_collision_test.zbr "toplevel_name_collision_test: OK"

# #3: the TypeChecker narrows `x` inside `if x != nil` (codegen already did),
# so a mistake there gets the Zebra diagnostic instead of a raw Zig error. The
# fixture also proves the narrowing is SCOPED — cases 3-6 would produce false
# errors if the restore leaked.
smoke_run test/nil_narrow_tc_test.zbr "nil_narrow_tc_test: OK"

# BUG-241. This file had NO registration of any kind, so no gate ever touched it, and it
# had not compiled since the Zig 0.16 migration (`std.Progress.start` gained an `Io`
# parameter). A never-passing file cannot regress a baseline, so full_sweep could not see
# it either — it was indistinguishable from an intentionally-negative test.
# Asserts the deterministic PRINT, not the bar: std.Progress detects a non-tty and renders
# nothing under the gate runner, so an expectation written against bar output would never
# match.
smoke_run test/progress_test.zbr "done"

# BUG-242. Same shape as BUG-241 above: no registration, so nothing ever ran it, and it
# could not regress a baseline it had never been in. The whole Csv namespace was dead in
# the selfhost — the READER too, contrary to the original ticket ("Csv. reading appears to
# work"): the preamble's parser still reassigned `.{}` to unmanaged ArrayLists, a Zig 0.16
# migration missed because nothing could reach the code to find out.
# Exercises RFC 4180 round-tripping (write a comma-bearing field, re-parse, compare), so it
# is a behaviour check and not just a compile check.
smoke_run test/csv_test.zbr "csv_test: all assertions passed"

# Regression fixtures for the two above. progress_test/csv_test are the FEATURE tests;
# these pin the specific defects, which is what bug_fixture_check asks for — it found
# BUG-241 marked fixed with no fixture at all, within minutes of the fix landing.
smoke_run test/bug241_progress_io_test.zbr "bug241: OK"
smoke_run test/bug242_csv_roundtrip_test.zbr "bug242: OK"

# §1b — the last two stdlib namespaces with no run coverage. BOTH use the BOUNDED helper:
# shell_test spawns a child process and ws_echo_test binds a socket and spawns a thread, so
# each has a way to not come back that a plain smoke_run would turn into a hung tier rather
# than a failed test.
#
# ws_echo_test was verified 6/6 consecutive before registration, and both its assertions
# were shown to fire independently — a wrong payload and an unreachable port produce
# DIFFERENT messages, so a port collision cannot read as a broken echo. A flaky fixture in
# the QUICK tier is worse than an uncovered namespace: it teaches people to re-run gates
# until they pass, which costs the whole tier its meaning.
smoke_run_bounded test/shell_test.zbr    "shell_test: OK" 90
smoke_run_bounded test/ws_echo_test.zbr  "ws_test: OK"    90 "NTSTATUS"
# BUG-611: the handshake's accept value against RFC 6455's own sample key, read back over raw TCP
smoke_run_bounded test/bug611_ws_accept_test.zbr "bug611_ws_accept: OK" 90
# BUG-542: a close frame goes out once -- recv() answers the peer's close, and the handler's
# ws.close() must not write a second one into the dropped socket (on Windows std printed an
# "unexpected NTSTATUS" trace for it). The expected line proves the close path ran.
smoke_run_bounded test/bug542_ws_close_once_test.zbr "bug542: host saw 2 messages, then the close" 90 "NTSTATUS"
# BUG-682: ws.close() on one thread while another is in ws.recv() on the same connection must
# not close the socket under the read (old runtime: an NTSTATUS trace 11 of 12 runs, a panic
# on the cancelled read 1 of 12 -- the panic loses the sentinel, the trace hits the forbid).
smoke_run_bounded test/bug682_ws_close_under_recv_test.zbr "bug682: reader ended cleanly after the close" 90 "NTSTATUS"
# BUG-684: no WebSocket data after the close handshake, read as raw TCP (old runtime: 24 bytes = the close + two data frames).
smoke_run_bounded test/bug684_no_data_after_close_test.zbr "bug684: nothing after the close" 90 "NTSTATUS"
# BUG-687: Tcp/Ws/Http.serve detach each connection's thread -- the process handle count,
# read through ntdll, must not grow by one per connection (old runtime: +30 over 30).
smoke_run_bounded test/bug687_server_thread_handles_test.zbr "bug687: no handle per connection" 120 "NTSTATUS"
# BUG-688: a port in an int variable reaches every networking call (old runtime: zig
# refused `expected type 'u16', found 'i64'`); out-of-range ports are refused by name.
smoke_run test/bug688_port_int_test.zbr "bug688: every networking call takes an int port"
# querySegments (from zebra-sprocket): on the vanilla SQLite beside the compiler it must
# REFUSE by name and return no rows -- without the up-front check a plain SELECT came back
# as 1 row whose _segment came from the weak fallback. The fork's positive path is
# witnessed by zebra-sprocket (check_atlas, gen_check, probe_transport), not here.
smoke_run test/sqlite_query_segments_test.zbr "segments: OK"
smoke_run test/sqlite_query_segments_test.zbr "this SQLite has no stored procedures -- querySegments needs one built with them"
# BUG-689: Http.get/post results are typed HttpResponse?, so their members are checked.
smoke_tc_fail test/fail_fixtures/bug689_http_client_untyped_test.zbr "bug689_http_client_untyped_test.zbr:8:20: error: 'HttpResponse' has no field 'body'; the response body is .text"
smoke_tc_fail test/fail_fixtures/bug689_http_client_untyped_test.zbr "bug689_http_client_untyped_test.zbr:10:14: error: 'HttpResponse' has no field 'statusCode'"
# BUG-636: the argv family of sys is checked in the front end -- a str command, a List(int),
# a missing argument and a non-str cwd were each accepted by -c and failed inside zig, in
# runtime code. The ok fixture runs every legitimate argv shape (bounded: it spawns itself).
smoke_tc_fail test/fail_fixtures/bug636_sys_argv_fail.zbr "bug636_sys_argv_fail.zbr:7:17: error: sys.run takes the command as a List(str), one element per argument, found str"
smoke_tc_fail test/fail_fixtures/bug636_sys_argv_fail.zbr "bug636_sys_argv_fail.zbr:8:17: error: sys.spawn takes the command as a List(str), one element per argument, found List(int)"
smoke_tc_fail test/fail_fixtures/bug636_sys_argv_fail.zbr "bug636_sys_argv_fail.zbr:9:17: error: sys.run takes 1 argument(s), found 0"
smoke_tc_fail test/fail_fixtures/bug636_sys_argv_fail.zbr "bug636_sys_argv_fail.zbr:10:38: error: type mismatch: expected str, got int"
smoke_run_bounded test/bug636_sys_argv_ok_test.zbr "bug636 ok: 5 of 5 children ran" 120
# BUG-637: list literals of runtime values (named runtime types, and element 0 the checker
# cannot type -> @TypeOf of a binding); bounded because it spawns itself.
smoke_run_bounded test/bug637_runtime_value_list_test.zbr "bug637: tables=2 ran=2 matched=2 dates=2 stats=2 direct=2" 120
# BUG-639: sys.selfExe() is a str.
smoke_run test/bug639_sys_selfexe_str_test.zbr "bug639: len>0=true exists=true argv=2"
# BUG-638: an unknown member of a closed builtin namespace is refused (statement position and
# a var initialiser), and a user's local / parameter / class of the same name is left alone.
smoke_tc_fail test/fail_fixtures/bug638_namespace_stmt_fail.zbr "bug638_namespace_stmt_fail.zbr:5:14: error: 'Terminal' has no static function 'clearScreen' (it has: height, isTty, width, write, writeln)"
smoke_tc_fail test/fail_fixtures/bug638_namespace_init_fail.zbr "bug638_namespace_init_fail.zbr:4:20: error: 'Random' has no static function 'seeded'"
smoke_run test/bug638_namespace_shadow_test.zbr "bug638: local=4 param=11 class=3 base64=aGk="
# BUG-263: `exposing` on a native dep -- a hand-written .zig and a C source with a header.
smoke_run test/bug263_zig_exposing_test.zbr "bug263 zig: square=49 clamp=10 abs=42"
smoke_run test/bug263_c_exposing_test.zbr "bug263 c: add=5 mul=42 qualified=9"
# BUG-237: a union reached as `lib.Union.variant` -- boxed payload, covered branch + else, `is`.
smoke_run test/bug237_qualified_union_test.zbr "bug237: expr -5 | lit hi | is=-5 | lit=true"
# BUG-640: `x is Mod.Class` -- the two-part form names a module, not a union.
smoke_tc_fail test/bug640_is_module_class_test.zbr "'bug235_use_lib' is a module, not a union. For a class, expose it"
# BUG-201: a container reached through a call result / loop binding / map value mutates in place.
smoke_run test/bug201_nested_container_dispatch_test.zbr "bug201: [[99]] [[5, 10], [3, 5, 11]] [1] [7, 1] [[4, 6]]"
# BUG-641: `var x = lib.f()` is typed from that module's own defs.
smoke_run test/bug641_qualified_fn_infer_test.zbr "bug641: 4 4 3 ABC 3 5 HELLO"
# BUG-026: mutating the result of a cross-module method (class, Self, List, generic T).
smoke_run test/bug026_method_result_mutation_test.zbr "bug026: 11 2 2 9 7 1 2 2"
# BUG-645: every StringBuilder method SURFACE.md lists is callable (its refusal of `add` is bug341).
smoke_run test/bug645_sb_method_set_test.zbr "bug645: abc 3 z 1"
# BUG-646/647: `sb.len` (local, field, list element) and `list.at(i).append(s)` on a StringBuilder.
smoke_run test/bug646_sb_len_and_chain_test.zbr "bug646: 4 2 1 4 qrs!"
# BUG-648: an empty `[]` default takes T from the declared List(T) (field, nested, struct, module var).
smoke_run test/bug648_empty_list_field_default_test.zbr "bug648: 2 5 x 1 6 11 1.5"
# BUG-649: static container fields (with/without initializer, user-class, map, across a module).
smoke_run test/bug649_static_container_field_test.zbr "bug649: 2 ab 3 2 7 2 2"
# BUG-306: module-scope `.add` receivers typed by inference (annotated StrSet = Type_.str_set), no oracles.
smoke_run test/bug306_module_strset_test.zbr "bug306: 2 1 1 7 11 1 2 0"
# BUG-652: an imported class's static methods named like str builtins (exposed + qualified).
smoke_run test/bug652_dep_static_strname_test.zbr "bug652: true 4 10 true 9"
# BUG-252: is / if-captures (incl. else-if, ^Union field) / reduce / Base64 inferred (the strict half: cli_check).
smoke_run test/bug252_inference_gaps_test.zbr "bug252: true false true 9 6 16 aGk= aGV5 hey pair 7 leaf z"
# BUG-656: a dep class built through its module name fills defaults and honours named args.
smoke_run test/bug656_dep_ctor_defaults_test.zbr "bug656: 1 7 1 20 3 4 5 7"
# BUG-657: a top-level main beside a class static main is the entry (one `pub fn main`).
smoke_run test/bug657_two_mains_test.zbr "bug657: App.main"
# BUG-658: a dep enum / union VALUE named through its module.
smoke_run test/bug658_qualified_enum_value_test.zbr "bug658: blue true true"
# BUG-657: the compiler's own unit tests. Run by nothing until 2026-10-28 -- 4 of 9 failed inside
# zig (two front-end bugs, BUG-658/659, plus stale constructor calls), the rest on stale
# expectations; each now exits non-zero on a failure.
smoke_run selfhost/ast_test.zbr "ast_test: all assertions passed"
smoke_run selfhost/astbuilder_test.zbr "astbuilder_test: all assertions passed"
smoke_run selfhost/cg_helpers_test.zbr "cg_helpers_test: all OK"
smoke_run selfhost/codegen_test.zbr "codegen_test: all OK"
smoke_run selfhost/lexer_test.zbr "lexer_test: all OK"
smoke_run selfhost/parser_test.zbr "parser_test: all assertions passed"
smoke_run selfhost/pipeline_test.zbr "pipeline_test: all OK"
smoke_run selfhost/resolver_test.zbr "resolver_test: all assertions passed"
# pins: BUG-695 this registration IS its regression test: testSemverOrder in
# pins: BUG-695 selfhost/typechecker_test.zbr asserts the eight orderings runUp relies on
# pins: BUG-695 (1.0.1 < 1.0.10, rc9 < rc10, a prerelease before its release). A test/
# pins: BUG-695 fixture cannot `use TypeChecker`: test/typechecker.zbr answers first.
smoke_run selfhost/typechecker_test.zbr "typechecker_test: all OK"
# BUG-650 negative control: alias / enum / bare variant into their own types stay accepted.
smoke_run test/bug650_primitive_slot_ok_test.zbr "bug650: 5 13"
# BUG-243: files that had never been asserted by anything.
smoke_run test/generic_pair_test.zbr "generic_pair_test: 42 100 true 1 one 1"
smoke_run test/raise_details_test.zbr "FileInfo(data.txt)"
smoke_run test/tc_types_test.zbr "tc_types_test: all OK"
smoke_run test/tc_check_test.zbr "tc_check_test: all OK"
smoke_run test/tc_infer_test.zbr "tc_infer_test: all OK"
smoke_run test/typechecker_test.zbr "typechecker_test: all OK"
# BUG-642..644: `??`, two statements on one line, a missing comma between call arguments.
smoke_tc_fail test/bug642_double_question_fail.zbr "operator in Zebra -- write"
smoke_tc_fail test/bug643_same_line_statements_fail.zbr "follows a complete statement on the same line"
smoke_tc_fail test/bug644_call_args_comma_fail.zbr "after an argument, got '6'"
smoke_run test/bug643_one_line_forms_test.zbr "one-line: 6 6 [2, 4, 6] 5 3 4 round other"
smoke_run_bounded test/bug245_shell_process_run_test.zbr "bug245: OK" 90
# sys.spawnPiped: a stdio conversation with `zebra lsp` itself (also a BUG-334 control).
smoke_run_bounded test/sys_spawn_piped_test.zbr "sys_spawn_piped_test: ok" 60
smoke_run test/bug335_json_query_in_method_test.zbr "bug335: n=1"
smoke_run test/bug344_items_field_iter_test.zbr "bug344: ok"
# 2026-09-08: the four compiler bugs the zebra-ide slice surfaced, each seen RED first.
smoke_tc_fail test/bug341_sb_unknown_method_fail.zbr "'StringBuilder' has no 'add' (did you mean 'append'?)"
smoke_run test/bug342_sb_param_append_test.zbr "bug342: ok"
smoke_run test/bug345_timer_field_test.zbr "bug345: ok"
smoke_run test/bug346_imported_call_method_test.zbr "bug346: ok"
# BUG-350 (found while fixing 346): `return s.split(sep)` from a List(str) function.
smoke_run test/bug350_return_split_test.zbr "bug350: ok"
# BUG-352 / BUG-353 (found by zebra-ide's rename_workspace_test, 2026-09-08)
smoke_run test/bug352_loop_var_shadows_field_test.zbr "bug352: ok"
smoke_run test/bug353_file_write_order_test.zbr "bug353: ok"
smoke_run_bounded test/sys_process_exit_code_test.zbr "sys_process_exit_code_test: ok" 120
# BUG-347: program-argument passthrough after `--` (inline: smoke_run has no argv slot)
if got=$(zbr_run_retrying "$ZEBRA" test/prog_args_passthrough_test.zbr -- alpha "b c" --verbose 2>&1) && grep -qF "prog_args: alpha|b c|--verbose|" <<<"$got"; then
    echo "  PASS: prog_args_passthrough_test_run"; PASS=$((PASS + 1))
else
    echo "  FAIL: prog_args_passthrough_test_run" >&2; echo "    got: $got" >&2; FAIL=$((FAIL + 1))
fi
# GH-170: nothing after a program's first `--` is a flag, and the compiler leaves alone what
# follows its own `--` (`-c`, `--target v`, `--out` used to be taken by the driver). Three
# command lines; each was red on the previous compiler.
gh170_case() {
    local label="$1" expected="$2"; shift 2
    if got=$(zbr_run_retrying "$ZEBRA" test/gh170_arg_dashdash_test.zbr -- "$@" 2>&1) && grep -qF -- "$expected" <<<"$got"; then
        echo "  PASS: gh170_arg_dashdash_test_run_$label"; PASS=$((PASS + 1))
    else
        echo "  FAIL: gh170_arg_dashdash_test_run_$label" >&2; echo "    got: $got" >&2; FAIL=$((FAIL + 1))
    fi
}
gh170_case dashdash "gh170: v=true c=false out=a.bin target= x=false dd=false pos=-x|-|y|--|z|" -v --out=a.bin -- -x - y -- z
gh170_case lonedash "gh170: v=false c=false out= target= x=false dd=false pos=-|in.txt|" - in.txt
gh170_case driverflags "gh170: v=false c=true out= target=v x=false dd=false pos=v|" -c --target v
# The V seat's two (63b3996): an option whose value would be the `--` gets its default, and a
# flag and a `--name=value` AFTER the `--` are positional text.
gh170_case optdashdash "gh170: v=false c=false out= target= x=false dd=false pos=--out|" --target -- --out
gh170_case afterdashdash "gh170: v=false c=false out= target= x=false dd=false pos=--out=late|-v|" -- --out=late -v
# GH-172: a listing that cannot be made stops naming the call, the path and the reason.
# Run from the repo root (the `ok` mode lists test/). A clean exit is a FAIL, and so is a
# message that does not name the path, or a leaked .zig path.
gh172_case() {
    local mode="$1" expected="$2" want_rc="$3"
    local rc=0
    got=$(zbr_run_retrying "$ZEBRA" test/gh172_list_missing_dir_test.zbr -- "$mode" 2>&1) || rc=$?
    local rc_ok=0
    if [ "$want_rc" = 0 ]; then [ "$rc" = 0 ] && rc_ok=1; else [ "$rc" != 0 ] && rc_ok=1; fi
    if [ "$rc_ok" = 1 ] && grep -qF -- "$expected" <<<"$got" && ! grep -q "\.zig:" <<<"$got" && ! grep -q "gh172 got" <<<"$got"; then
        echo "  PASS: gh172_list_missing_dir_test_run_$mode"; PASS=$((PASS + 1))
    else
        echo "  FAIL: gh172_list_missing_dir_test_run_$mode (exit $rc)" >&2; echo "    got: $got" >&2; FAIL=$((FAIL + 1))
    fi
}
gh172_case ok      "gh172 ok: true" 0
gh172_case list    "Dir.list failed on 'gh172_no_such_dir': there is no such directory" 1
gh172_case listdir "File.listDir failed on 'gh172_no_such_dir': there is no such directory" 1
gh172_case walk    "Dir.walk failed on 'gh172_no_such_dir': there is no such directory" 1
gh172_case empty   "Dir.list failed on '': there is no such directory" 1
gh172_case file    "Dir.list failed on 'test/gh172_list_missing_dir_test.zbr': " 1
# BUG-227. Verified to FAIL against the unfixed compiler before being registered — the
# separators are multi-character on purpose, since tokenizeSequence and tokenizeAny agree
# on a single-char `seps` and a fixture using "," would have passed under the bug.
smoke_run test/bug227_tokenize_any_test.zbr "bug227: OK"

# BUG-247. Uses smoke_run_fail, which additionally asserts no `.zig:` path leaks -- this
# must stay a ZEBRA diagnostic. The fixture's identifier is deliberately non-ASCII; the
# rejection was never the bug, the fictional character in the message was.
smoke_run_fail test/bug247_nonascii_diag_test.zbr "unexpected non-ASCII byte"

# BUG-248. This fixture existed since May 2026 and had NEVER RUN (BUG-243) -- so nobody
# noticed that BUG-108's fix was not merely unverified but ABSENT from the selfhost, which
# is the compiler that ships. It is a NEGATIVE test: `var x = this` at top level must be
# rejected by the FRONT END, not by zig complaining about generated code.
# pins: BUG-249 this registration IS its regression test. The fix has no fixture of its
# pins: BUG-249 own because the reproducer already existed under ANOTHER bug's number --
# pins: BUG-249 bug108_this_outside_class_test.zbr -- and the expectation below was
# pins: BUG-249 tightened from the message alone to the full file:6:13 coordinate, which
# pins: BUG-249 is what a regression to 0:0 would break.
# BUG-249: the expectation carries the COORDINATE, not just the message. The message was
# always right; the LOCATION was `0:0` because PNode.expr_this was payload-less. 6:13 is
# also exactly what zebra-bootstrap reports for this file, so this pins selfhost/bootstrap
# agreement on the location as well as the wording.
smoke_tc_fail test/bug108_this_outside_class_test.zbr "bug108_this_outside_class_test.zbr:6:13: error: 'this' used outside a class/struct method or 'with' block"

# BUG-248's POSITIVE half. The negative fixture above proves the check FIRES; this proves it
# does not over-fire on bare `this`, implicit `.field`, or `this except`. Both halves matter:
# when the check first landed it appeared to reject `with` blocks and the reflex was to
# weaken it -- wrong, because the BOOTSTRAP rejects the same program. Weakening on the
# strength of one probe would have gutted the fix while leaving it looking present.
smoke_run test/bug248_this_check_scope_test.zbr "bug248: OK"

# Http gets REAL run coverage at last. tcp_echo_test.zbr is deliberately NOT registered
# alongside it: it deadlocks (BUG-251), and a hanging fixture in the QUICK tier is worse
# than an uncovered namespace -- it teaches people to re-run gates until they pass.
smoke_run_bounded test/http_echo_test.zbr "http_test: OK" 120
# HttpRequest.query -- a real round trip. Bounded for the same reason http_echo_test is:
# a fixture that starts a server must never be able to hang the tier. Asked for in
# correspondence Entry 24; the split is falsifiable (taking the wrong half of the split
# fails the '&' assertion behaviourally, watched before landing).
smoke_run_bounded test/query_string_test.zbr "query_string: OK" 120
# Http.request -- every method, and headers checked as they ARRIVE (req.header on the
# server side). Bounded like the two above. Its HEAD leg pins a 200 with an empty body
# against Zebra's own server, which now sends a HEAD response no body.
smoke_run_bounded test/http_request_test.zbr "http_request: OK" 120
smoke_tc_fail test/http_request_bad_args_test.zbr "Http.request's argument 3 must be named"
smoke_tc_fail test/http_request_bad_args_test.zbr "Http.request has no parameter 'bdy'"
smoke_tc_fail test/http_request_bad_args_test.zbr "method \"FETCH\" is not one of"
smoke_tc_fail test/http_request_bad_args_test.zbr "a GET request cannot carry a body"
smoke_tc_fail test/http_request_bad_args_test.zbr "headers must be a HashMap(str, str), got HashMap(str, int)"
# BUG-698/699/700 -- Http.serve read off the wire: one Content-Type, the reason phrases,
# 413 / 431 answered (and the NEXT request still answered), a 1 MB body whole, and the
# chained-receiver shapes. Red-checked: each of four runtime mutants fails it (the missing
# lingering close 8 of 8 runs as a built binary).
smoke_run_bounded test/bug698_http_serve_hardening_test.zbr "bug698_http_serve_hardening: OK" 120
smoke_run_bounded test/bug735_736_http_serve_refusals_test.zbr "bug735_736_http_serve_refusals: OK" 120
smoke_run test/bug737_740_fromhex_dirname_test.zbr "bug737_740_fromhex_dirname: OK"
# Crypto.randomToken / hashPassword / verifyPassword / equal (2026-11-12). Red-checked:
# randomToken on the seedable PRNG, and verifyPassword without its memory ceiling.
smoke_run_bounded test/crypto_password_test.zbr "crypto_password: OK" 120
# The V route's two fixtures (tools/v_check.sh runs each on both routes and diffs them):
# this is the Zig side of each row, so it has a gate in every tier. v_crypto asserts its
# own verdicts over hashes made by OpenSSL, by this route and by the V route.
smoke_run_bounded test/v_crypto_test.zbr "v_crypto: OK" 120
smoke_run test/v_import_names_test.zbr "v_import_names: OK"
smoke_run test/v_hashes_test.zbr "hashes ok"
smoke_run test/v_untyped_const_test.zbr "untyped consts ok"
# The V-route fixtures of 2026-12-22 (GH-123, #119, GH-130, GH-131, GH-132, the map and
# loop rows): the Zig side of each tools/v_check.sh row, by its LAST line, which is printed
# only when everything before it ran. v_test_runner is a `zebra test` fixture with seven
# tests that fail on purpose: its count is the verdict.
smoke_run test/v_opt_catch_test.zbr "firstEven: nil"
smoke_run test/v_raise_details_test.zbr "main propagates: 42"
smoke_run test/v_capture_state_test.zbr "outer after both: 51 then 11 400"
smoke_run test/v_this_alias_test.zbr "a struct's alias is a copy, and reads the same: 42"
smoke_run test/v_map_entries_test.zbr "without entries(): 321"
smoke_run test/v_loops_len_test.zbr "through a static's result: items 5 tags 3 sum 3"
smoke_run test/v_shadow_pow_test.zbr "power assigned through a computed index: 125"
smoke_test_verdicts test/v_test_runner_test.zbr "7 passed, 7 failed"
# The V-route fixtures of 2026-12-22, second stack (the corpus work: small forms, shifts,
# Math, Path, DateTime, list helpers, destructuring, branch guards, the seeded Random,
# the generic-instance walk): the Zig side of each tools/v_check.sh row, by its LAST line.
smoke_run test/v_branch_guard_test.zbr "plain unset"
smoke_run test/v_bitcount_test.zbr "v_bitcount_test: OK"
smoke_run test/v_c_dep_test.zbr "malloc and free from the C library, which the C source calls too"
smoke_run test/v_close_stdin_test.zbr "a second close is nothing: exit code 0"
# 2026-12-28: four fixtures of the V route's refused-programs work, each compared on both
# routes by tools/v_check.sh; here the Zig route runs each and its last line is looked for.
smoke_run test/v_sys_spawn_test.zbr "v_sys_spawn_test: done"
smoke_run test/v_thread_pool_test.zbr "v_thread_pool_test: done"
smoke_run test/v_cipher_test.zbr "v_cipher_test: done"
smoke_run test/v_chan_arrow_test.zbr "v_chan_arrow_test: done"
smoke_run test/v_object_pool_test.zbr "v_object_pool_test: done"
smoke_run test/v_extend_test.zbr "v_extend_test: done"
smoke_run test/v_extend_mod_test.zbr "v_extend_mod_test: done"
smoke_run test/v_extend_types_test.zbr "v_extend_types_test: done"
smoke_run test/v_mixin_test.zbr "v_mixin_test: done"
smoke_run test/gh207_qualified_ctor_test.zbr "gh207_qualified_ctor_test: done"
smoke_run test/v_copyout_deep_test.zbr "v_copyout_deep_test: done"
smoke_run test/v_count_property_test.zbr "v_count_property_test: done"
smoke_run test/v_first_use_test.zbr "first use: 3 13 103 2 tXY 5 5 43 3 8"
smoke_run_fail test/v_first_use_cycle_test.zbr "module initialisation cycle: v_first_use_cycle_test.b -> v_first_use_cycle_test.c -> v_first_use_cycle_test.b"
# GH-216: a capture named like a module var; a type two modules declare, named by path.
smoke_run test/gh216_capture_shadow_test.zbr "gh216-capture: OK"
smoke_run test/gh216_type_by_path_test.zbr "gh216-path: OK"
smoke_run test/gh216_stem_as_value_test.zbr "gh216-stem: OK"
# GH-188: ObjectPool(T) written as a type -- field, parameter, return, local, List element.
smoke_run test/gh188_object_pool_type_test.zbr "gh188: 5 7 -1 1 1 2"
smoke_run test/v_datetime_core_test.zbr "local: true true true"
smoke_run test/v_destructure_test.zbr "one of two read: 8"
smoke_run test/v_dict_literal_test.zbr "4"
smoke_run test/v_dropped_forms_test.zbr "atomic: 5 8 7 7 0"
smoke_run test/v_extern_libc_test.zbr "a result in arithmetic, a loop and a hole: 7 2"
smoke_run test/v_generic_instances_test.zbr "a def that takes four more is declared: 0"
smoke_run test/v_generic_classes_test.zbr "is, with no arguments: true true false"
smoke_run test/v_place_literal_test.zbr "assigned to a field: 0 0 0"
smoke_run test/v_fs_more_test.zbr "gone: false"
smoke_run test/v_enum_order_test.zbr "a field compared: a b true"
smoke_run test/v_fn_type_test.zbr "no result: 8"
smoke_run test/v_generic_defs_test.zbr "the same instance twice: 3"
smoke_run test/v_mime_test.zbr "as a value: true 16"
smoke_run test/v_uri_test.zbr "as a value: EXAMPLE.ORG 8444 3 true"
smoke_run test/v_log_test.zbr "[INFO ] the last line"
smoke_run test/v_shell_test.zbr "v_shell_test: OK"
smoke_run test/v_csv_test.zbr "a file that is not there: 0x0"
smoke_run test/gh159_csv_empty_field_test.zbr "gh159: OK"
smoke_run test/v_http_response_test.zbr "v_http_response_test: OK"
smoke_run test/v_regex_test.zbr "v_regex_test: OK"
smoke_run test/v_global_lit_test.zbr "v_global_lit: OK"
smoke_run test/v_compress_test.zbr "v_compress_test: OK"
smoke_run test/v_arg_test.zbr "v_arg_test: OK"
smoke_run test/v_modtime_test.zbr "v_modtime_test: OK"
smoke_run test/v_regex_groups_refused_test.zbr "v_regex_groups_refused_test: ran 0 2"
smoke_run test/v_reflect_test.zbr "v_reflect_test: OK"
smoke_run test/v_reflect_refused_test.zbr "v_reflect_refused_test: ran Plain 4"
smoke_run test/v_runtime_text_test.zbr "v_runtime_text_test: OK"
smoke_run test/v_runtime_handle_text_test.zbr "v_runtime_handle_text_test: ran"
smoke_run test/v_is_class_test.zbr "in a hole: true false"
smoke_run test/v_json_strict_test.zbr "the one-argument parse, as before: val"
smoke_run test/v_list_lambda_refs_test.zbr "lists sorted by length: [[2], [3, 1], [5, 5, 5]]"
smoke_run test/v_list_lambda_test.zbr "in a condition"
smoke_run test/v_math_exact_test.zbr "constants 3.141592653589793 2.718281828459045 6.283185307179586 1.618033988749895 1.4142135623730951 0.6931471805599453 2.302585092994046"
smoke_run test/v_math_more_test.zbr "in a condition"
smoke_run test/v_namespace_main_test.zbr "hello, V route"
smoke_run test/v_opt_union_is_test.zbr "not optional, as before: 9"
smoke_run test/v_path_hash_b64_test.zbr "in an if: foobar 6"
smoke_run test/v_random_seeded_test.zbr "in range: true"
smoke_run test/v_shift_total_test.zbr "in range, as before: 1024 -4 9223372036854775804 4"
smoke_run test/v_show_tuple_union_test.zbr "[1, 2, 3] [\"b\", \"a\"] [1, 2, 3]"
smoke_run test/v_small_forms_test.zbr "a bare function name ran nothing"
smoke_run test/v_str_ascii_test.zbr "a char as the fill: ****hi hi...."
smoke_run test/v_unknown_type_test.zbr "a def that takes an HttpRequest is declared and not called"
smoke_run test/v_untyped_cmp_test.zbr "an unreadable binding after two discarded locals: 1"
# v_format_specs: the Zig side of v_check's format-spec row -- the padded-ints line is what
# the V route used to drop (vlang/v#32420); the Zig route must keep printing it.
smoke_run test/v_format_specs_test.zbr "i >3    [  1] [ -1] [  0] [1234567]"
# v_sized_ints: the Zig side of v_check's sized-integer row (BUG-761) -- the joined sums are
# what the row compares the V route against; the Zig route must keep printing them.
smoke_run test/v_sized_ints_test.zbr "join  100 4999930000 9000000000 5000000200 30000 60200"
# v_float32: the Zig side of v_check's float32 row (BUG-768) -- a float32 sum beside the
# float sum of the same operands is what the row compares the V route against.
smoke_run test/v_float32_test.zbr "sum   0.3 0.30000000000000004 true 0.33333334"
# v_optchain_bool: the Zig side of v_check's optchain row -- a string's own indexOf beside a
# class's of the same name, through `?.` (2026-11-17).
smoke_run test/v_optchain_bool_test.zbr "idx  2 nil 4 1 nil 42"
smoke_tc_fail test/http_request_bad_args_test.zbr "req.header takes one argument"
# BUG-697: Http.json / Http.postJson are typed JsonValue? -- the getters pass -c and run.
smoke_run_bounded test/bug697_http_json_type_test.zbr "bug697: OK" 120
# BUG-262: a native `.zig` dep must be MATERIALISED beside the emitted output -- the
# selfhost emits to a temp dir and copied nothing there, while the bootstrap (emitting
# beside the source) worked. The ORDERING half of the fix (a prebuilt library beats a
# same-named .zig) is pinned by tools/ffi_lib_check.sh, not here; an earlier attempt got
# it backwards and turned that gate red.
smoke_run test/bug262_native_zig_dep_test.zbr "bug262: OK 42"
# Freed by the BUG-262 fix: this sat in positive_set.sh SKIP as a harness limit -- "the
# standalone emit never materializes the .zig source". It does now, and the emitted output
# builds clean, so the file rejoins the asserted set.
smoke_run test/zig_interop_test.zbr "Basic math operations:"
# BUG-240: an ANNOTATED EMPTY set literal. A bare `{}` is ambiguous and the parser
# resolves it to dict_lit unconditionally, so only the annotation can say which was meant
# -- genLocalVar special-cased that for HashMap and not for Set. Covers BOTH backing
# shapes (Set(str) -> StringHashMap(void), Set(int) -> AutoHashMap) because they are
# different genType branches, plus the two controls that already worked.
smoke_run test/bug240_empty_set_annotated_test.zbr "bug240: OK 2 1 2 0"
# BUG-233: a lambda parameter shadowing an enclosing param/local. Zig forbids what Zebra
# (and Python) allow, so codegen renames -- ONLY on a detected collision, which the
# `noCollision` case in the fixture pins: an unconditional rename would rewrite every
# lambda's emit and churn both golden baselines. Nested lambdas get distinct prefixes.
smoke_run test/bug233_lambda_param_shadow_test.zbr "bug233: OK"
# Tcp -- the FIRST run coverage the namespace has ever had. test/tcp_serve_test.zbr is a
# compile smoke whose Tcp.serve sits in a function nothing calls, yet stdlib_run_coverage
# counted Tcp as covered on that basis. Bounded, because a socket fixture must never be
# able to hang the tier (BUG-251's original fixture was withdrawn rather than registered).
smoke_run_bounded test/tcp_echo_roundtrip_test.zbr "tcp_echo_roundtrip: OK" 120
# BUG-715 / BUG-704: a TCP peer that leaves (client before the reply; server resetting a
# client mid-request) must not end the program. Red: WriteFailed / ReadFailed panics.
smoke_run_bounded test/bug704_715_tcp_peer_leaves_test.zbr "bug704_715: OK" 120
# BUG-703 / 714 (docs/design/str_invalid_utf8.md): a str that is not UTF-8 decodes to escape
# chars (U+DC00+byte) instead of panicking -- or segfaulting under --release. The server
# control: an Http.serve handler walks a path holding 0xFF 0xFE and the server answers it and
# the next request (red on the N-1 anchor: Utf8InvalidStartByte). v_poc_utf8 is the shared
# decoder fixture v-check diffs against the V route; here it runs in Debug and --release.
smoke_run_bounded test/bug703_chars_invalid_utf8_test.zbr "bug703: OK" 120
smoke_run     examples/v_poc_utf8.zbr "utf8: OK"
smoke_run_flag examples/v_poc_utf8.zbr --release "utf8: OK"
smoke_tc_fail test/fail_fixtures/bug703_surrogate_char_literal_test.zbr "is a surrogate, not a character"
smoke_tc_fail test/fail_fixtures/bug703_char_from_int_test.zbr "expected char, found int"
smoke_tc_fail test/fail_fixtures/bug703_fmt_c_literal_range_test.zbr "on an int writes one byte (0..255)"
smoke_run_fail test/bug703_fmt_c_runtime_trap_test.zbr "integer conversion out of range: 300 does not fit in byte"
# BUG-716/717: a refused SQLite statement is printed and kept (lastError / lastErrorCode); a
# refused query answers an EMPTY list; the busy timeout (busyMs, default 5000) waits for
# another connection's lock, `busyMs: 0` refuses at once.
smoke_run_bounded test/bug716_717_sqlite_refusals_test.zbr "bug716_717: OK" 120
smoke_run test/bug716_717_sqlite_refusals_test.zbr "sqlite: exec failed: database is locked (code 5)"
smoke_run_once test/bug716_717_sqlite_refusals_test.zbr "sqlite: open failed"
# GH-87: a parameter past the placeholders is SQLITE_RANGE, refused and kept; fewer bind NULL
smoke_run test/gh87_sqlite_extra_params_test.zbr "surplus query: rows 0 code 25 error column index out of range"
smoke_run test/gh87_sqlite_extra_params_test.zbr "exact query: rows 1 code 0"
smoke_run test/gh87_sqlite_extra_params_test.zbr "surplus exec: code 25 error column index out of range"
smoke_run test/gh87_sqlite_extra_params_test.zbr "rows after surplus exec: 1"
smoke_run test/gh87_sqlite_extra_params_test.zbr "rows after exact exec: 2 code 0"
smoke_run test/gh87_sqlite_extra_params_test.zbr "short list: a x second is null 1 code 0"
smoke_run test/gh87_sqlite_extra_params_test.zbr "gh87: OK"
# GH-94: Windows exitCode() keeps the whole status (0xC0000005 reads 3221225477, not 5)
smoke_run test/gh94_exit_code_whole_status_test.zbr "plain codes: 7 0 run 7 inherit 7"
smoke_run test/gh94_exit_code_whole_status_test.zbr "the status is read whole"
smoke_run test/gh94_exit_code_whole_status_test.zbr "gh94: OK"
# BUG-726: Net.resolve did no lookup (it only parsed literals) and answered a failure as an
# empty list. Every address now, IPv4 first; a failed lookup says why on stderr, once.
smoke_run_once test/bug726_net_resolve_test.zbr 'net: cannot resolve "bad host"'
smoke_tc_fail test/fail_fixtures/bug717_sqlite_open_busy_args_test.zbr "Sqlite.open's busyMs is -1 -- it is the wait in milliseconds"
smoke_tc_fail test/fail_fixtures/bug717_sqlite_open_busy_args_test.zbr "Sqlite.open's busyMs is given twice"
smoke_tc_fail test/fail_fixtures/bug717_sqlite_open_busy_args_test.zbr "Sqlite.open's busyMs must be an int (milliseconds), got str"
smoke_tc_fail test/fail_fixtures/bug717_sqlite_open_busy_args_test.zbr "Sqlite.open has no parameter 'busyMS'"
smoke_tc_fail test/fail_fixtures/bug717_sqlite_open_busy_args_test.zbr "Sqlite.open takes at most 3 arguments, got 4"
# BUG-718: SQLite is linked when a USED module is the one that calls Sqlite.open.
smoke_run test/bug718_sqlite_in_dep_test.zbr "bug718: OK"
# BUG-719: Http/Ws/Tcp.serve listen on loopback unless `host:` names another address.
smoke_run_bounded test/bug719_serve_host_test.zbr "bug719: OK" 120
smoke_run_fail test/bug719_serve_host_runtime_refused_test.zbr "Tcp.serve: host \"localhost\" is not an IPv4 address"
smoke_run_fail test/bug719_serve_host_unbindable_test.zbr "Tcp.serve: cannot listen on 192.0.2.1:19970"
smoke_tc_fail test/fail_fixtures/bug719_serve_host_args_test.zbr "Http.serve's host \"localhost\" is not an IPv4 address"
smoke_tc_fail test/fail_fixtures/bug719_serve_host_args_test.zbr "Tcp.serve's host \"::1\": IPv6 is not supported yet"
smoke_tc_fail test/fail_fixtures/bug719_serve_host_args_test.zbr "Ws.serve's host \"10.0.0.300\" is not an IPv4 address"
smoke_tc_fail test/fail_fixtures/bug719_serve_host_args_test.zbr "Http.serve has no parameter 'hots'"
smoke_tc_fail test/fail_fixtures/bug719_serve_host_args_test.zbr "Tcp.serve's host must be a str, got int"
# BUG-701 B: Http.serve(port, handler, restart: true) -- a supervisor that restarts a crashed
# server. The run leg spawns its own executable as the server, so it is bounded.
smoke_run_bounded test/bug701_serve_restart_test.zbr "bug701_serve_restart: OK" 240
# pins: GH-66 bug727's restart leg: a stopped server's port re-listens at once (SO_REUSEADDR on POSIX)
smoke_run_bounded test/bug727_listen_exclusive_test.zbr "bug727_listen_exclusive: OK" 180
smoke_run test/bug723_chars_value_test.zbr "bug723_chars_value: OK"
smoke_run test/bug708_private_ok_test.zbr "bug708_private_ok: OK"
smoke_tc_fail test/bug708_private_fail_test.zbr "bug708_private_fail_test.zbr:14:7: error: 'secret' is private to Vault"
smoke_tc_fail test/bug708_private_fail_test.zbr "bug708_private_fail_test.zbr:15:7: error: 'log' is private to Vault"
smoke_tc_fail test/bug708_private_fail_test.zbr "bug708_private_fail_test.zbr:16:13: error: 'hidden' is private to Vault"
smoke_tc_fail test/bug708_private_fail_test.zbr "bug708_private_fail_test.zbr:17:13: error: 'secret' is private to Vault"
smoke_tc_fail test/bug708_private_fail_test.zbr "bug708_private_fail_test.zbr:19:13: error: 'bump' is private to Local"
smoke_tc_fail test/bug708_private_fail_test.zbr "bug708_private_fail_test.zbr:22:13: error: 'tag' is private to Box"
smoke_run test/bug743_tostring_show_test.zbr "bug743_tostring_show: OK"
smoke_run test/bug709_class_slot_ok_test.zbr "bug709_class_slot_ok: OK"
smoke_tc_fail test/bug709_class_slot_fail_test.zbr "bug709_class_slot_fail_test.zbr:26:12: error: type mismatch: expected SafeHtml, got str"
smoke_tc_fail test/bug709_class_slot_fail_test.zbr "bug709_class_slot_fail_test.zbr:30:16: error: type mismatch: expected SafeHtml, got str"
smoke_tc_fail test/bug709_class_slot_fail_test.zbr "bug709_class_slot_fail_test.zbr:31:23: error: type mismatch: expected SafeHtml, found str"
smoke_tc_fail test/bug709_class_slot_fail_test.zbr "bug709_class_slot_fail_test.zbr:32:16: error: type mismatch: expected SafeHtml, got int"
smoke_tc_fail test/bug709_class_slot_fail_test.zbr "bug709_class_slot_fail_test.zbr:33:16: error: type mismatch: expected SafeHtml, got Other (which does not implement SafeHtml)"
smoke_tc_fail test/bug709_class_slot_fail_test.zbr "bug709_class_slot_fail_test.zbr:34:19: error: type mismatch: expected SafeHtml, got str"
smoke_tc_fail test/bug709_class_slot_fail_test.zbr "bug709_class_slot_fail_test.zbr:35:12: error: type mismatch: expected SafeHtml, got str"
smoke_tc_fail test/bug709_class_slot_fail_test.zbr "bug709_class_slot_fail_test.zbr:36:16: error: type mismatch: expected int, got str"
smoke_run test/bug721_runtime_fields_test.zbr "bug721_runtime_fields: OK"
smoke_run test/bug749_show_self_ref_test.zbr "bug749_show_self_ref: OK"
smoke_run test/bug722_json_nest_test.zbr "bug722_json_nest: OK"
smoke_run_fail test/bug722_json_too_deep_test.zbr "Json: put/append would nest a value deeper than 256 levels, the limit Json.parse holds to"
smoke_run_fail test/bug722_json_wrong_kind_test.zbr "Json: put on an array -- put sets a member of an object; an array takes append(v)"
smoke_run_fail test/bug722_json_wrong_kind2_test.zbr "Json: append on an object -- append adds an element to an array; an object takes put(k, v)"
smoke_tc_fail test/bug722_json_args_fail_test.zbr "bug722_json_args_fail_test.zbr:10:7: error: JsonValue.put takes a str or a JsonValue, found int -- use putInt(k, v)"
smoke_run test/bug750_allocate_copyout_test.zbr "bug750_allocate_copyout: OK"
smoke_run test/bug751_json_handle_test.zbr "bug751_json_handle: OK"
smoke_run_fail test/bug751_json_handle_depth_test.zbr "Json: put/append would nest a value deeper than 256 levels, the limit Json.parse holds to"
smoke_run_fail test/bug751_json_detached_depth_test.zbr "Json: put/append would nest a value deeper than 256 levels, the limit Json.parse holds to"
smoke_golden test/json_edges_test.zbr
smoke_run test/bug755_primitive_binders_test.zbr "bug755_primitive_binders: OK"
smoke_run test/bug758_map_filter_result_test.zbr "bug758_map_filter_result: OK"
smoke_run test/bug724_spawn_failure_test.zbr "bug724_spawn_failure: OK"
smoke_run test/bug724_spawn_failure_test.zbr "spawn failed: could not start 'zz_no_such_inherit_724' (FileNotFound)"
smoke_run test/bug725_int_width_sign_test.zbr "bug725_int_width_sign: OK"
smoke_run_flag test/bug725_int_width_sign_test.zbr --warnings-as-errors "bug725_int_width_sign: OK"
smoke_tc_fail test/bug750_allocate_growth_fail_test.zbr "bug750_allocate_growth_fail_test.zbr:10:20: error: "
smoke_tc_fail test/bug750_allocate_growth_fail_test.zbr "bug750_allocate_growth_fail_test.zbr:16:12: error: "
smoke_tc_fail test/bug750_allocate_growth_fail_test.zbr "bug750_allocate_growth_fail_test.zbr:23:14: error: "
smoke_tc_fail test/bug750_allocate_growth_fail_test.zbr "bug750_allocate_growth_fail_test.zbr:24:14: error: "
smoke_tc_fail test/bug750_allocate_growth_fail_test.zbr "bug750_allocate_growth_fail_test.zbr:25:14: error: "
smoke_tc_fail test/bug750_allocate_growth_fail_test.zbr "bug750_allocate_growth_fail_test.zbr:26:12: error: "
smoke_tc_fail test/bug750_allocate_growth_fail_test.zbr "bug750_allocate_growth_fail_test.zbr:27:12: error: "
smoke_tc_fail test/bug750_allocate_growth_fail_test.zbr "bug750_allocate_growth_fail_test.zbr:28:19: error: "
smoke_tc_fail test/bug750_allocate_growth_fail_test.zbr "bug750_allocate_growth_fail_test.zbr:29:21: error: "
smoke_tc_fail test/bug750_allocate_growth_fail_test.zbr "bug750_allocate_growth_fail_test.zbr:32:22: error: "
smoke_tc_fail test/bug750_allocate_growth_fail_test.zbr "bug750_allocate_growth_fail_test.zbr:34:14: error: "
smoke_tc_fail test/bug750_allocate_growth_fail_test.zbr "grows it in the block's memory, which is freed when the block ends -- build a List inside the block and copy it out with "
smoke_tc_fail test/bug750_allocate_growth_fail_test.zbr "grows it in the block's memory, which is freed when the block ends -- build the text with a StringBuilder made inside the block and copy it out with "
smoke_tc_fail test/bug722_json_args_fail_test.zbr "bug722_json_args_fail_test.zbr:11:7: error: JsonValue.put takes a str or a JsonValue, found float -- use putFloat(k, v)"
smoke_tc_fail test/bug722_json_args_fail_test.zbr "bug722_json_args_fail_test.zbr:12:7: error: JsonValue.put takes a str or a JsonValue, found bool -- use putBool(k, v)"
smoke_tc_fail test/bug722_json_args_fail_test.zbr "bug722_json_args_fail_test.zbr:13:11: error: type mismatch: expected str, got int"
smoke_tc_fail test/bug722_json_args_fail_test.zbr "bug722_json_args_fail_test.zbr:14:19: error: type mismatch: expected int, got str"
smoke_tc_fail test/bug722_json_args_fail_test.zbr "bug722_json_args_fail_test.zbr:15:7: error: JsonValue.append takes a str or a JsonValue, found int -- use appendInt(v)"
smoke_tc_fail test/bug722_json_args_fail_test.zbr "bug722_json_args_fail_test.zbr:16:7: error: JsonValue.append takes a str or a JsonValue, found Pt -- store its text, or build it as a JsonValue"
smoke_tc_fail test/bug722_json_args_fail_test.zbr "bug722_json_args_fail_test.zbr:17:18: error: type mismatch: expected bool, got int"
smoke_tc_fail test/bug722_json_args_fail_test.zbr "bug722_json_args_fail_test.zbr:18:7: error: JsonValue.put takes 2 argument(s), found 1"
smoke_run test/bug733_decode_base64_optional_test.zbr "bug733_decode_base64_optional: OK"
# pins: GH-112 the in-parser depth check: 256 levels parse, 257 are nil (red with the check removed)
smoke_run test/bug734_json_depth_test.zbr "bug734_json_depth: OK"
smoke_tc_fail test/fail_fixtures/bug701_serve_restart_args_test.zbr "Ws.serve has no parameter 'restart' -- only Http.serve restarts"
smoke_tc_fail test/fail_fixtures/bug701_serve_restart_args_test.zbr "Tcp.serve has no parameter 'restart'"
smoke_tc_fail test/fail_fixtures/bug701_serve_restart_args_test.zbr "Http.serve's restart must be a bool, got int"
smoke_tc_fail test/fail_fixtures/bug701_serve_restart_args_test.zbr "Http.serve's restart is given twice"
smoke_tc_fail test/fail_fixtures/bug701_serve_restart_args_test.zbr "Http.serve's argument 4 has no parameter to fill"
smoke_tc_fail test/fail_fixtures/bug701_serve_restart_args_test.zbr "Http.serve takes at most 4 arguments, got 5"

# BUG-255. Lambdas, capture blocks and except-fields were among 40 nonterminals missing from
# grammar.txt, so fuzz/gramgen.py had NEVER generated a program using them. The drift is
# gated by grammar_export.py --check; this pins the constructs themselves.
smoke_run test/bug255_unfuzzed_constructs_test.zbr "bug255: OK"
# BUG-256: `~` was in the grammar, the lexer, and CodeGen -- only the PARSER lacked it.
smoke_run test/bug256_bitwise_not_test.zbr "bug256: OK"

# BUG-253: the three UNARY operand checks, unblocked by the Expr.unary inference arm. The
# bit_not one is additionally unblocked by BUG-256 -- before `~` parsed, that file died at
# the parser and could never reach the type check it now pins.
smoke_tc_fail test/bug253_unary_neg_fail.zbr    "unary '-' requires numeric type"
smoke_tc_fail test/bug253_unary_not_fail.zbr    "'not' requires bool type"
smoke_tc_fail test/bug253_unary_bitnot_fail.zbr "bitwise 'not' requires integer type"

# BUG-106's fixture is a NEGATIVE test and always was -- `[1, "two", 3]` must be REJECTED.
# It spent three months unregistered, which is how nobody noticed the selfhost had no such
# check (the bootstrap has had one since May 2026).
smoke_tc_fail test/bug106_heterogeneous_list_test.zbr "heterogeneous element types"

# BUG-253: two diagnostics ported from the bootstrap. Negatives in separate files -- a
# rejection aborts the run, so bundling them would hide all but the first.
smoke_tc_fail test/bug253_bare_return_fail.zbr "return without value in non-void method"
smoke_tc_fail test/bug253_arith_operand_fail.zbr "requires numeric operands"
smoke_tc_fail test/bug253_compound_assign_fail.zbr "compound assignment requires numeric type"
smoke_tc_fail test/bug253_tuple_index_oob_fail.zbr "tuple index 5 out of bounds"
smoke_tc_fail test/bug253_ifas_nonoptional_fail.zbr "requires an optional type"
smoke_tc_fail test/bug253_destruct_arity_fail.zbr    "destructuring expects 3 names but tuple has 2"
smoke_tc_fail test/bug253_destruct_nontuple_fail.zbr "destructuring requires a tuple"
smoke_tc_fail test/bug253_struct_destruct_nonclass_fail.zbr "struct destructuring requires a class or struct"
smoke_tc_fail test/bug253_uninit_collection_fail.zbr "requires explicit initialization"
smoke_run     test/bug253_uninit_collection_field_test.zbr "bug253-uninit: OK"
smoke_run     test/bug253_tuple_index_high_test.zbr "bug253-tuple: OK"
smoke_run     test/bug253_frontend_diagnostics_test.zbr "bug253: OK"

# BUG-261: a `use` resolving to a sibling .c must LINK and CALL, not just emit.
#
# smoke_run is the only helper that can assert this, and the choice is load-bearing
# rather than incidental. It invokes `zebra <file>` one-shot -- the path that runs
# dep discovery, hands the .c to zig, links, and executes -- and it classifies on
# the PRINTED TEXT. Both halves matter:
#
#   - The emit-only helpers (`smoke`, and compile_check/full_sweep) build with
#     `-fno-emit-bin`, so they never link. An `extern def` that resolves to no
#     symbol at all passes semantic analysis cleanly. They cannot see this bug.
#   - Classifying on exit code would be worthless while BUG-259 is open: the
#     selfhost returned rc=0 on the very FileNotFound this fixture pins.
#
# So "42" in the output is the assertion. Nothing weaker actually witnesses FFI.
smoke_run     test/extern_c_call_test.zbr "42"

# The OTHER native-C branch: a .c WITH a matching .h, which emits @cImport rather
# than a comment and reaches its symbols as `CUtils.c_add(...)`. This fixture and
# its CUtils.c/.h have been tracked in the repo all along but were never registered
# anywhere -- one of registration_check's 20 known-debt files, and dead in the
# shipping compiler for as long as BUG-261 existed (it emitted @import("CUtils.zig")
# for a file that has never existed). Registering it here retires that debt and
# gates the branch that is otherwise wrong-but-green: emitting the no-header comment
# where a header exists compiles perfectly and silently kills every CUtils.* call.
# compile_check already SKIPs it for the documented harness reason -- gates build
# without -I, so the @cImport cannot find the header outside a real link.
smoke_run     test/c_interop_test.zbr "C interop tests completed"

# BUG-265: an extern with NO C/library dep must still take the LLVM backend. The
# self-hosted one COMPILES THIS CLEANLY and emits a binary that faults at the call,
# so the failure is at run time and no compile-only gate can see it. ffi_lib_check
# cannot stand in either: it links a library, and a non-empty lib_sources forces
# LLVM on its own, so it would stay green with the emittedExtern() half deleted.
# Verified to discriminate: the same declaration built `-lc` prints 42, built
# `-fno-llvm -fno-lld` segfaults.
smoke_run     test/bug265_extern_no_deps_test.zbr "42"

# BUG-268: `branch` on an int/bool with UNGUARDED arms emitted enum-variant syntax
# (`.2 =>`) and did not compile at all. The arms in that fixture must stay unguarded —
# a guard routes the whole branch to the if-chain path, which was never broken, so
# adding one would make it pass without testing anything.
smoke_run     test/bug268_branch_int_test.zbr "bug268: OK"

# BUG-267: a LOCAL read only inside a `zig"…"` escape must not be auto-discarded —
# the sibling walker has scanned escapes for PARAMETERS since B3, and the two
# disagreed. The fixture pins BOTH directions: it also carries a genuinely unused
# local that must still get its `_ =`, so an over-broad fix (one that stopped
# discarding anything) fails here rather than passing.
smoke_run     test/bug267_ziglit_local_use_test.zbr "bug267: OK"
smoke_run     test/bug267_ziglit_write_test.zbr "bug267: 47 10 21 5"
smoke_run     test/bug663_ziglit_block_stmt_test.zbr "bug663: 1015 4"

# BUG-260 (reported from zebra-sprocket): a PARAMETER referenced only inside a `[...]`
# bind list must not be discarded. Same walker family as BUG-267, opposite walker: the
# PARAM one defaults unmodelled forms to FALSE, so an omission there is silent. The
# fixture also carries a genuinely unused parameter that must STILL be discarded — a fix
# that stopped discarding parameters would otherwise pass while breaking every function
# that legitimately has one.
smoke_run     test/bug260_bindlist_param_test.zbr "bug260: OK"

# BUG-271: an unknown method on a builtin is DEFERRED to Zig, and the binding must not
# be stamped `void` or the deferral can never return a value. The fix is a REMOVAL
# (tcTypeAnnotation returns "" for void), so this pins the OPPOSITE directions too: a
# genuinely void call still runs, and non-void inference still annotates — without that
# second half, BUG-159 (comptime_int) and BUG-173 (slice-vs-array) come straight back.
smoke_run     test/bug271_deferred_method_type_test.zbr "bug271: OK"

# BUG-259 control: a RUNTIME failure must exit non-zero. The bug itself did not
# reproduce (a cmd.exe %ERRORLEVEL% parse-time-expansion artifact), but checking it
# exposed a real gap: the other three smoke_run_fail registrations are all BUILD-time
# failures, so nothing asserted that a program failing at RUNTIME propagates its exit
# code — and test/*.zbr is built on `assert`. If that ever broke, a whole corpus would
# fail silently while every caller reading rc was told it passed.
smoke_run_fail test/bug259_runtime_exit_code_test.zbr "panic"
# memory_model.md §5: a panic in a ThreadPool task ends the whole program (wait() never returns).
smoke_run_fail test/pool_task_panic_test.zbr "index out of range"

# BUG-273: `assert` used to lower to std.debug.assert (= `unreachable`), which named
# nothing in Debug and printed NOTHING under --release, where it was also UNDEFINED
# BEHAVIOUR rather than a check. Now an explicit panic carrying file:line, like `ensure`.
# This fixture pins the PASSING direction — the change rewrites what every `assert` in
# all 455 corpus files emits, so "passing asserts stay transparent" is the property the
# whole corpus rides on. The failing direction is covered by bug259_runtime_exit_code.
smoke_run     test/bug273_assert_diagnostic_test.zbr "bug273: OK"

# BUG-270: `int`/`uint` in an extern signature is ambiguous across the C boundary
# (Zebra's int is 64-bit, C's is 32-bit) and is REFUSED at the declaration rather than
# silently remapped — a remap would be wrong about half the time, since `int` is right
# for C `long long`. BOTH directions: the sized form must still link and be correct for
# a NEGATIVE value (the case a 64-vs-32 mismatch corrupts first), and the bare form must
# be refused with a message naming both fixes.
smoke_run     test/bug270_extern_int_ambiguity_test.zbr "bug270: OK"
smoke_tc_fail test/bug270_extern_int_fail.zbr "ambiguous in an \`extern\` signature"
# BUG-269, the same family: `str` is a SLICE and has no C representation, so it is
# refused at the declaration too. The PAIR is the point — the _fail fixture pins the
# refusal, the _test fixture pins that `^byte`, the fix the message names, actually
# works. A refusal whose suggested fix does not compile is advice pointing nowhere.
smoke_tc_fail test/bug269_extern_str_fail.zbr "is not a C-ABI type in an \`extern\` signature"
smoke_run     test/bug269_extern_cstr_test.zbr "bug269: OK"

# BUG-275: a `?` inside an index / list literal / array literal must mark the enclosing
# function throws. exprHasTry missed those containers, so the function stayed un-marked
# while codegen still emitted the `try` — invalid Zig. BOTH directions: the three
# container forms must come back throws (the `catch` call sites only compile if they do),
# and noTry() must NOT become an error union — an over-applied fix would turn every
# function in the corpus into one and still pass a detection-only fixture.
smoke_run     test/bug275_try_in_container_test.zbr "bug275: OK"

# BUG-276: HttpRequest.method/.path/.content are Zebra `str`. The bootstrap typed them
# all along; the selfhost never ported the type, so comparisons emitted a raw Zig `==`
# on []const u8. Fixed by adding Type_.http_request, NOT by extending the member-name
# whitelist — see BUG-277 for what that mechanism does to a user class field named
# `path`. Reaching the print proves the file compiled, which is the property at issue.
smoke_run     test/bug276_http_request_str_test.zbr "bug276: OK"

# BUG-277: `isStringBoth` consulted the member-NAME heuristic even when the walker had
# already resolved the type, so a class field `var path: int` emitted `{s}` inside a
# string interpolation. Asserts both directions — the int/float/bool fields print as
# themselves AND a genuine `name: str` still prints as a string, because the heuristic
# is still the only answer available for a type nothing can resolve.
smoke_run     test/bug277_member_name_forced_str_test.zbr "bug277: OK"

# BUG-278: `result` nested inside slice / opt_chain / except_ in an ensure clause was
# not found by containsResultRef, so `_result` was referenced without being declared.
# Reaching the print proves all three shapes emitted a well-formed contract block.
smoke_run     test/bug278_ensure_result_walker_test.zbr "bug278: OK"

# BUG-280: `align`, `volatile`, `opaque`, `packed` and friends are ZIG keywords that
# Zebra never reserved, so a user can name a field with one today. emitName has always
# escaped correctly; the FIELD paths simply never called it. This runs the program
# rather than only emitting it, because the values are the half that matters — an
# escaping bug that swapped two fields would still compile.
smoke_run     test/bug280_keyword_idents.zbr "bug280: OK"
# U4a tail: `error` and `try` freed. NOT a keyword_ident_check word -- codegen emits
# both legitimately as ZIG keywords (`return error.ZebraError;`, `try f()`), so that
# gate would fire on nearly every program. A run fixture is the sound check instead.
smoke_run     test/bug280_freed_words_test.zbr "freed words: OK"
smoke_run     test/bug315_protected_freed_test.zbr "bug315: OK"
smoke_run     test/loop_continue_break_test.zbr "loop-continue-break: OK"
smoke_run     test/bug316_internal_freed_test.zbr "bug316: OK"
# NOTE: this only proves the fixture RUNS. Whether its output lands on the right STREAM
# is invisible here -- the smoke harness greps combined output -- and is asserted by
# tools/stream_check.sh instead. See BUG-318.
smoke_run     test/stream_separation_test.zbr "STDOUT-MARKER-9f3a"

# BUG-283: `${Name}` in a zig"..." literal names a Zebra TYPE and codegen substitutes its
# current emitted spelling, so user code stops guessing that spelling. THE NEGATIVE TEST
# IS THE LOAD-BEARING ONE: `${...}` was raw passthrough before the feature, so a
# substitution that silently passed an unknown name through would fail EXACTLY as it did
# before — the feature would look implemented and this positive test would still pass.
# smoke_run_fail additionally asserts no `.zig:` leaks, i.e. that the refusal is a ZEBRA
# diagnostic rather than a Zig parse error attributed back to the line.
smoke_run      test/bug283_zig_lit_typeref_test.zbr "bug283: OK"
smoke_run_fail test/bug283_zig_lit_unknown_type_fail.zbr "no Zebra type named 'Countr'"
# BUG-284 (a zig literal reported 0:0) + BUG-285 (an inferExpr diagnostic printed
# twice for an un-annotated `var`). The expectation names the SECOND literal's full
# coordinate: a hardcoded 0:0 fails it, and so does any implementation that reports
# the first literal's position for both. `_once` is what pins the de-duplication --
# grep -qF is true for one occurrence and for two.
smoke_run_fail_once test/bug284_zig_lit_span_fail.zbr "bug284_zig_lit_span_fail.zbr:29:13: error: no Zebra type named 'Countur'"
# BUG-287: a bare sibling-method call must beat a same-named class. Leg 2 (a class
# with NO same-named method still constructs) is what stops a blind branch reorder.
smoke_run     test/bug287_sibling_method_shadow_test.zbr "bug287: OK"
# BUG-286: a class (and a struct) inside a `namespace`, constructed THROUGH it, plus a
# namespace named for a Zig keyword. A bootstrap gap by design — the keyword half is
# selfhost-only, and divergence gates on selfhost gaps.
smoke_run     test/bug286_namespace_ctor_test.zbr "bug286: OK"
# BUG-290: Path.absolute() must ABSOLUTISE, not merely normalise. Asserts BOTH legs —
# a relative path comes back rooted, and an already-absolute one is unchanged — because
# the easy wrong fix (prepend cwd unconditionally) passes the first and breaks the second.
smoke_run     test/bug290_path_absolute_test.zbr "bug290: OK"
# BUG-123 / BUG-202: names that collide with something the EMITTER introduces rather than
# with anything in the Zebra source — `init` (the generated main's parameter) and `key` (a
# preamble helper's parameter). Both were invisible until the emitted Zig failed to build.
smoke_run     test/bug123_user_init_test.zbr "bug123: OK"
smoke_run     test/bug202_preamble_name_collision_test.zbr "bug202: OK"
# BUG-104: an unknown @-directive must be REPORTED, not silently dropped. smoke_warn, not
# smoke_run, because the broken behaviour also compiled and ran cleanly — only the absence
# of the message distinguished them, so asserting the message is the whole test.
smoke_warn    test/bug104_unknown_directive_test.zbr "unknown @-directive"
# BUG-088: upgraded from bare `smoke` (emit-only) 2026-08-17. The bug was that ZIG refused
# the emitted code ("function with non-void return type implicitly returns"), so an
# emit-only registration did not assert the fix at all — it checked the front end and
# stopped exactly where the defect lived. Lives here rather than beside the other
# bug0xx entries because `smoke_run` is not defined until further down this file.
smoke_run     test/bug088_try_return_test.zbr "bug088_try_return_test: ok"
# contract_ident_test: `old` and `result` are CONTEXT-SENSITIVE keywords — reserved only
# inside an `ensure` body, ordinary identifiers everywhere else. That is what makes them
# free to keep: the feature costs the user nothing in namespace. Upgraded from emit-only
# 2026-08-17, because the claim is about what the program EVALUATES (10 + 3), and an
# emit-only registration asserted only that it parsed.
smoke_run     test/contract_ident_test.zbr "13"

# -- Regression pins for five entries that said "Fixed" in their bodies while sitting in
# -- the OPEN ledger (2026-08-20). Each was verified by RUNNING the case, and each fixture
# -- was watched going RED against a compiler with its fix mutated out -- a fixture nobody
# -- has seen fail is a claim, not a pin.
#
# BUG-085: a bare STATIC field name inside a `static def` emitted `self.field` in a Zig
# fn with no self. Runs rather than emits, because the reverted form is a Zig compile
# error but a wrongly-RESOLVED static would compile and print the wrong number.
smoke_run     test/bug085_static_field_bare_test.zbr "bug085: OK"
# BUG-079: chaining onto a struct-returning call in the three STATEMENT positions
# (var-init / return / assign), which the fix hoists via hoistCallChain.
smoke_run     test/bug079_chain_statement_positions_test.zbr "bug079: OK"
# BUG-027: the same chain in EXPRESSION position (call arguments), fixed by a different
# mechanism -- a labeled block -- plus the throws leg that makes it emit `break :blk try`.
# Deliberately a separate file from BUG-079: one file covering both would stay green if
# either mechanism regressed.
smoke_run     test/bug027_chain_expression_position_test.zbr "bug027: OK"
# BUG-083: a GENERIC class declaring `implements` must emit the conformance check.
# Pinned on the EMIT because the check's job is to make a NON-conforming class fail to
# build, and the smoke suite has no zig-level must-fail harness; the run leg is here too
# so the fixture is not purely a string match on generated text.
smoke_run           test/bug083_generic_implements_test.zbr "bug083: OK"
smoke_emit_contains test/bug083_generic_implements_test.zbr "Printable.check(@This())"
# BUG-084: the selfhost Lexer tracked `[`/`]` in parenDepth and the Zig Tokenizer did
# not, so the two disagreed on whether a bracket may span lines. A MUST-FAIL fixture is
# the only shape that can see it: reverting the fix makes the selfhost ACCEPT this file.
# BUG-124: BOOTSTRAP-only -- the bug is in the Zig compiler genBoxedArgExpr, and the
# selfhost has always been correct here, so a normal smoke_run would pin nothing. Watched
# going RED against a bootstrap built with genType(inner) restored:
#   error: expected type '?*T', found '*?T'   <- the ticket'"'"'s symptom verbatim
# 2026-09-15: the bootstrap-only registration retired with the bootstrap; the fixture
# stays as a plain run so the shape keeps compiling and printing on the one compiler left.
smoke_run test/bug124_boxed_nilable_ctor_test.zbr "bug124: OK"
# BUG-250: `HttpResponse(status, text)` -- the natural constructor form, which emitted a
# CALL ON A TYPE. Was registered for BOTH compilers (the bootstrap leg retired 2026-09-15).
# The expected string includes the interpolated text on purpose -- with the TC half
# reverted a compiler can still COMPILE this and print the byte array
# `{ 109, 97, 100, 101 }`, which the asserts inside the fixture cannot see because only
# the FORMATTING is wrong.
smoke_run           test/bug250_httpresponse_ctor_test.zbr "bug250: OK 200 made returned factory"
smoke_run test/bug307_delete_missing_test.zbr "bug307: OK"
smoke_run test/bug309_regex_oom_test.zbr "bug309: OK"
smoke_run test/bug310_file_append_test.zbr "bug310: OK"
smoke_run test/bug308_try_delete_test.zbr "bug308: OK"
smoke_run test/bug313_checked_index_test.zbr "bug313: OK"
smoke_run test/bug326_sys_exit_range_test.zbr "bug326: OK"

# Bitwise slice 1 (& | ^). smoke_run, not a bare emit check: `&` and `|` are one character
# apart, both emit valid Zig, and both yield a number -- so a swapped operator survives
# every compile-only gate in the tree (the BUG-226 class). Only running it and comparing
# output can see that.
smoke_run        test/bitwise_golden_vectors_test.zbr "bitwise golden: OK"
smoke_run            test/bitwise_semantics_test.zbr "bitwise semantics: OK"

# Compound assignment (all 9) + hex literals. smoke_run, because BUG-305's dangerous form
# emitted VALID Zig computing a DIFFERENT NUMBER (0xFF_32 -> 65330), which no compile-only
# gate can see. Every shift leg takes its amount from a function call: Zig const-folds a
# literal, so `x <<= 2` passes against the compiler BUG-304 describes.
smoke_run  test/bug304_305_compound_hex_test.zbr "bug304/305: OK"

# BUG-301. smoke_run, and every byte in it comes from ARITHMETIC: a fixture written with
# `${206:c}` passes against the broken compiler, because a literal coerces at comptime.
# That is exactly why this bug went unnoticed -- the literal path always worked.
smoke_run     test/bug301_runtime_byte_test.zbr "bug301: OK"

# BUG-246. Both declaration forms, because the ANNOTATED one always worked -- a fixture
# testing only `var t: Atomic(int) = ...` passes against the broken compiler.
smoke_run test/bug246_unannotated_generic_ctor_test.zbr "bug246: OK"

# BUG-212, both halves. The getText leg goes through INTERPOLATION on purpose: a direct
# string comparison passes against the broken compiler, because the {any} defect is in the
# formatter. The first draft of this fixture did exactly that and tested only half 1.
smoke_run  test/bug212_code_editor_const_test.zbr "bug212: OK"
smoke_run  test/bug693_code_editor_sci_stub_test.zbr "bug693: OK"
smoke_run  test/bug692_split_arg_test.zbr "bug692: OK"
# The debug source-map fixture (tools/debug_map_check.sh). Registered here so something
# RUNS it; the gate asserts its provenance markers, this asserts it still works.
smoke_run test/bug329_print_sourcemap_test.zbr "bug329: OK"
# Json.keys()/at() -- the accessors that let the DAP relay forward unknown fields.
smoke_run test/json_keys_at_test.zbr "json_keys_at: OK"
# BUG-332: a loop var must not inherit a same-named binding from an earlier function.
smoke_run test/bug332_loopvar_scope_test.zbr "bug332: OK"
smoke_run test/bug225_str_index_byte_test.zbr "bug225: OK"
smoke_run test/bug320_compound_index_assign_test.zbr "bug320: OK"
# BUG-359: a local/param/field named like a runtime mutable global is REFUSED (the
# qualify pass would rewrite it); other underscore names and module vars stay legal.
smoke_tc_fail test/bug359_reserved_local_fail.zbr "is reserved by the Zebra runtime"
smoke_tc_fail test/bug359_reserved_field_fail.zbr "is reserved by the Zebra runtime"
smoke_run test/bug359_underscore_names_test.zbr "bug359: OK"
# fuzz/leakgen.py's first two finds (2026-09-09): nested tuple loops reused one Zig
# capture name; a str ternary in expression position had no result type.
smoke_run test/bug360_nested_entries_loop_test.zbr "bug360: OK"
smoke_run test/bug361_str_ternary_expr_test.zbr "bug361: OK"
smoke_run test/bug362_str_method_names_test.zbr "bug362: OK"
smoke_run test/bug363_str_orelse_expr_test.zbr "bug363: OK"
smoke_run test/bug364_same_named_field_other_class_test.zbr "bug364: OK"
smoke_run test/bug365_untyped_str_chain_local_test.zbr "bug365: OK"
smoke_run test/bug366_str_ternary_receiver_test.zbr "bug366: OK"
# The root of BUG-362..366: loop vars are typed by the checker for every loop shape.
smoke_run test/loopvar_types_test.zbr "loopvar_types: OK"
# The hand-found leakgen class, now under the gate: BUG-336, BUG-339, BUG-354.
smoke_run test/bug336_split_chain_test.zbr "bug336: OK"
smoke_run test/bug339_class_field_ctor_init_test.zbr "bug339: OK"
smoke_run test/bug337_json_getlist_list_test.zbr "bug337: OK"
smoke_run test/bug338_builtin_type_generic_arg_test.zbr "bug338: OK"
smoke_tc_fail test/bug354_param_assign_fail.zbr "cannot assign to parameter"
smoke_run test/bug354_param_shadow_ok_test.zbr "bug354: OK"
# BUG-369's control: one call per real str/List method family at the bogus fixtures' arities, RUN.
smoke_run test/bug369_builtin_methods_ok_test.zbr "bug369: OK"
# Stale since the print-function change; repaired 2026-09-09 (getString -> getStr, the
# documented name -- the BUG-369 JsonValue table is what found it) and registered.
smoke_run test/json_parse_typed_test.zbr "val"
# BUG-370: a capture closure through a RETURNING sig -- the thunk dropped the result and
# the call block yielded void. Void statement / non-void statement / non-void value.
smoke_run test/bug370_returning_sig_closure_test.zbr "r=102,104,106"
# BUG-371: a closure BORROWED by a same-module callee (sig param used only as `f(v)`)
# releases its pool slot on return -- 200 calls > 64 slots; the control STORES the
# closure and must keep its slots (10 independent states, called later).
smoke_run test/bug371_borrowed_closure_slot_test.zbr "total=1400"
smoke_run test/bug371_stored_closure_keeps_slot_test.zbr "sum=1020"
# BUG-372: an `if x as y` capture that the body MUTATES gets a `var` copy (a Zig payload
# capture is const). BUG-373: an optional annotation on a ctor-initialised container local
# is kept. Both found writing the BUG-369 second-half control.
smoke_run test/bug372_if_as_mutated_capture_test.zbr "map=1"
smoke_run test/bug373_optional_ctor_local_test.zbr "sb=ok"
# BUG-374: a nil-arm ternary is an optional (either arm). BUG-375: int.toFloat() typed,
# `x / 2.0` is float division whatever the left side -- 3.0/2.0 printed 1 before.
smoke_run test/bug374_nil_arm_ternary_test.zbr "1 2 yes 1.5"
smoke_run test/bug375_numeric_conversion_division_test.zbr "f=1.5"
# BUG-376: the two error-handling shapes newcomers write first get a diagnostic that
# names the Zebra forms instead of a parser internals message.
smoke_tc_fail test/bug376_try_block_diagnostic_fail.zbr "there is no \`try\` block in Zebra"
smoke_tc_fail test/bug376_catch_binding_pipes_fail.zbr "the catch binding goes between pipes"
smoke_tc_fail test/bug377_generic_ctor_new_fail.zbr "has no method 'new': construct it with"
smoke_tc_fail test/bug378_container_arg_type_fail.zbr "type mismatch: expected int, got str"
smoke_tc_fail test/bug379_optional_into_plain_fail.zbr "found int? -- unwrap it"
smoke_run test/bug379_optional_unwrap_forms_test.zbr "2 7 2 1 1"
smoke_tc_fail test/bug380_trailing_colon_header_fail.zbr "a block header ends at the end of the line with no colon"
smoke_tc_fail test/bug380_return_arrow_fail.zbr "the return type is written with a colon"
smoke_tc_fail test/bug381_container_property_fail.zbr "has no property 'length'"
smoke_run test/bug381_container_property_ok_test.zbr "3 3 3 1 9 1"
smoke_tc_fail test/bug382_str_num_compare_fail.zbr "cannot compare 'int' with 'str'"
smoke_tc_fail test/bug383_nil_into_plain_fail.zbr "cannot hold nil"
smoke_tc_fail test/bug384_fstring_prefix_fail.zbr "no \`f\"...\"\` prefix"
smoke_run test/bug385_dollar_escape_test.zbr "lit \${x} interp 5"
smoke_test test/bug386_assert_in_test_pass_test.zbr
smoke_run test/bug387_lines_semantics_test.zbr "2 3 [a||c] 0 1 2"
smoke_run test/bug388_iface_param_direct_test.zbr "total=13"
smoke_tc_fail test/bug389_bare_list_ctor_fail.zbr "needs its type argument"
smoke_tc_fail test/bug390_def_init_fail.zbr "the constructor is written"
smoke_tc_fail test/bug391_primitive_nil_compare_fail.zbr "is never nil"
smoke_tc_fail test/bug394_list_remove_value_fail.zbr "expected int, got str"
smoke_run test/bug395_user_class_builtin_name_test.zbr "5 3"
smoke_tc_fail test/bug399_implements_mixin_fail.zbr "is a mixin: bring it in with"
smoke_run test/bug389_395_shapes_ok_test.zbr "6 yes !"
smoke_run test/bug392_stdlib_str_returns_test.zbr "rt=hello hello hello"
smoke_tc_fail test/bug393_regex_unknown_method_fail.zbr "'Regex' has no method 'matches'"
smoke_run test/bug396_fluent_chain_statement_test.zbr "8 4"
smoke_run test/bug397_398_400_stdlib_test.zbr "caught: bad thing"
smoke_tc_fail test/bug398_datetime_static_fail.zbr "has no static function 'listZones'"
smoke_run examples/hello.zbr "Hello, Zebra!"
smoke_run examples/computus.zbr "computus: OK"
smoke_run test/bug401_struct_positional_ctor_test.zbr "1 2 0 5 0 hi 3"
smoke_run test/bug402_enum_list_literal_test.zbr "2 2 2 [red, blue]"
smoke_run test/bug403_split_index_test.zbr "one"
smoke_tc_fail test/bug404_extends_fail.zbr "Zebra has no class inheritance"
smoke_tc_fail test/bug405_python_ternary_fail.zbr "there is no \`a if c else b\`"
smoke_run test/bug406_print_containers_test.zbr "[2, 4]"
smoke_run test/bug407_primitive_loop_var_test.zbr "7"
smoke_run test/bug408_show_structs_tuples_unions_test.zbr "[3, 2, 1] [\"b\", \"a\"]"
smoke_tc_fail test/bug409_unknown_user_method_fail.zbr "'Counter' has no method 'bumpp' (methods: bump/value)"
smoke_run_fail test/bug410_missing_return_fail.zbr "declared to return int but can reach the end of its body"
# BUG-440: the intern pool raced under ThreadPool workers (8/10 runs panicked). A race
# fixture fails only probabilistically on a regression -- keep its 4 workers x 64 tasks.
smoke_run test/bug440_intern_thread_race_test.zbr "bug440: OK"
# BUG-441: a method with `ensure` and a final `return` did not compile; both halves --
# the passing shapes compile, and a false postcondition still fires.
smoke_run test/bug441_ensure_method_return_test.zbr "bug441: OK"
smoke_run_fail test/bug441_ensure_method_fires_fail.zbr "ensure failed at test/bug441_ensure_method_fires_fail.zbr:9: in 'bump'"
# BUG-450: a `use` whose name differs from the file only by case resolved on Windows and
# failed on Linux. Exact case resolves; a wrong case is refused everywhere, naming the file.
smoke_run test/bug450_use_case_ok_test.zbr "bug450: OK"
smoke_tc_fail test/bug450_use_case_fail.zbr "module names are case-sensitive, and the file here is bug450_helper.zbr"
# BUG-447: @derive(Hash) over a float -- refused in the front end, directly and one struct
# down; hashable shapes (int/str/nested int/List(int)) still hash, equal keys equal.
smoke_tc_fail test/bug447_derive_hash_float_fail.zbr "field 'value' holds a float (value: float), and floats are not hashable"
smoke_tc_fail test/bug447_derive_hash_nested_float_fail.zbr "field 'at' holds a float (Point.x: float)"
smoke_run test/bug447_derive_hash_ok_test.zbr "bug447: OK"
# BUG-452: .contains on a container PARAMETER passed by pointer (List, HashMap, Set).
smoke_run test/bug452_list_param_contains_test.zbr "bug452: OK"
# BUG-445: mixed numeric arithmetic on runtime values takes the wider type; signed with a
# 64-bit unsigned, and int += float, are refused by name.
smoke_run test/bug445_mixed_numeric_test.zbr "bug445: OK"
smoke_tc_fail test/bug445_uint64_mix_fail.zbr "cannot mix 'uint64' and 'int' in arithmetic"
smoke_tc_fail test/bug445_int_plus_eq_float_fail.zbr "compound assignment would store a float into 'int'"
# BUG-432: an unsupported format-spec part is ignored (still builds and prints) and warned.
smoke_warn test/bug432_format_spec_ignored_test.zbr "bug432_format_spec_ignored_test.zbr:6:15: warning: format spec \`+.1f\`: the sign \`+\` is not supported and was ignored"
smoke_run test/bug432_format_spec_ignored_test.zbr "bug432: OK"
# BUG-328: .toFloat() on an unannotated `.len` local (found already fixed; pinned).
smoke_run test/bug328_len_tofloat_test.zbr "bug328: OK"
# BUG-453 (partial): a method call on an rvalue does not force a mutable receiver.
smoke_run test/bug453_rvalue_receiver_test.zbr "bug453: OK"
# BUG-438: a mutator on a field of a STRUCT local makes the local var (class/read stay const).
smoke_run test/bug438_struct_field_mutator_test.zbr "bug438: OK"
# BUG-454: HashMap/Set built by constructor, annotation, Set and class field all use the
# key's cue hash/equals (one comptime selector); @derive(Hash)-only keys stay by-value.
smoke_run test/bug454_hashmap_ctor_cues_test.zbr "bug454: OK"
# BUG-455: a user struct method named like a read-only builtin that mutates self.
smoke_run test/bug455_struct_method_named_like_builtin_test.zbr "bug455: OK"
# BUG-453 (rest): a cue that calls a field method -- on a local, as a map/set key, sorting.
smoke_run test/bug453_cue_field_call_map_key_test.zbr "bug453: OK"
# BUG-448: split/lines are List(str); `.at(i).toInt()` on an untyped local.
smoke_run test/bug448_split_at_toint_test.zbr "bug448: OK"
# BUG-457: a generic METHOD, static and instance, called with its type argument.
smoke_run test/bug457_generic_method_test.zbr "bug457: OK"
# BUG-458: sb.toString() is build(), not the generic struct printer.
smoke_run test/bug458_sb_tostring_test.zbr "bug458: OK"
# BUG-446: a type name declared nowhere is refused in the front end, with the
# generic-function hint for a single capital letter; every legitimate spelling still passes.
smoke_run test/bug446_type_names_ok_test.zbr "bug446: OK"
smoke_tc_fail test/bug446_unknown_type_fail.zbr "bug446_unknown_type_fail.zbr:5:4: error: unknown type 'T': not declared here"
# BUG-460: a generic function called without its type argument is refused in Zebra's words.
smoke_tc_fail test/bug460_generic_call_no_type_arg_fail.zbr "bug460_generic_call_no_type_arg_fail.zbr:8:11: error: \`identity\` is generic: pass its type argument(s) first"
# BUG-462: a generic call's type is its declared return with T substituted.
smoke_run test/bug462_generic_return_type_test.zbr "bug462: OK"
# BUG-463: an empty `[]` passed to a List(X) parameter takes the parameter's type.
smoke_run test/bug463_empty_list_arg_test.zbr "bug463: OK"
smoke_run test/bug501_generic_empty_list_test.zbr "bug501_gel: 0 0 0 0 10"
# BUG-522: a program on the LLVM run path (an `extern` forces it) must still be handed
# ZEBRA_COMPILER. Run with it UNSET, or a caller's value would satisfy the leg vacuously.
_zc_saved="${ZEBRA_COMPILER-__unset__}"; unset ZEBRA_COMPILER
smoke_run test/bug522_zebra_compiler_llvm_path_test.zbr "bug522: zc=set abs=7"
[ "$_zc_saved" = "__unset__" ] || export ZEBRA_COMPILER="$_zc_saved"
smoke_run test/bug525_zig_keyword_bindings_test.zbr "kwbind total=481"
smoke_run test/bug529_interp_quote_segments_test.zbr "bug529: OK"
smoke_run test/container_copy_test.zbr "copy: OK"
smoke_run test/bug501_container_hazard_test.zbr "assign 3 3"
smoke_run test/bug501_returned_and_statement_test.zbr "bug501_ret: 2 2 7"
smoke_run test/bug527_iface_field_assign_test.zbr "bug527: 7 8 9"
# BUG-461: a name reused inside the scope that declares it is refused (Zig forbids
# shadowing); sibling scopes may reuse a name.
smoke_tc_fail test/bug461_shadowing_fail.zbr "bug461_shadowing_fail.zbr:7:5: error: \`n\` is already declared as a parameter"
smoke_run test/bug461_sibling_scopes_ok_test.zbr "bug461: OK"
# BUG-466: an error reaching the end of main prints its message and exits 1; a `?` in a
# print argument, branch scrutinee, destructure or assert makes its function throwing.
smoke_run_fail test/bug466_main_propagates_test.zbr "Error at test/bug466_main_propagates_test.zbr:7: boom"
smoke_run test/bug466_raise_positions_test.zbr "bug466: OK"
# BUG-467: a throwing free function's error reaches a method-level catch in every position;
# an unmarked call outside one is refused in Zebra's words.
smoke_run test/bug467_method_catch_bare_call_test.zbr "bug467: OK"
smoke_tc_fail test/bug467_unmarked_call_fail.zbr "bug467_unmarked_call_fail.zbr:9:5: error: throws call needs '?'"
# BUG-469: a runtime object type called like a constructor it does not have is refused,
# naming its factory.
smoke_tc_fail test/bug469_runtime_ctor_fail.zbr "bug469_runtime_ctor_fail.zbr:6:13: error: \`Timer()\` is not a constructor -- start one with \`Timer.start()\`"
# BUG-464: a bare List()/HashMap() field default takes the field's declared type, at every site.
smoke_run test/bug464_field_bare_collection_ctor_test.zbr "bug464: OK"
# BUG-465: a function named without () as an arithmetic operand is refused; function values
# where they belong still work.
smoke_tc_fail test/bug465_bare_fn_operand_fail.zbr "bug465_bare_fn_operand_fail.zbr:7:16: error: \`s\` is a function -- to use its result, call it: \`s()\`"
smoke_run test/bug465_fn_values_ok_test.zbr "bug465: OK"
# BUG-470: `x in <call or member returning a List>` is membership, not a substring test.
smoke_run test/bug470_in_call_result_test.zbr "bug470: OK"
# BUG-471: an int expression returned from a float function widens.
smoke_run test/bug471_return_int_as_float_test.zbr "bug471: OK"
# BUG-311: a tuple of generic container types decodes each element whole.
smoke_run test/bug311_tuple_generic_elems_test.zbr "bug311: OK"
# BUG-299: a struct value into a ^S / ^S? slot is boxed (ctor arg, fn arg, field assignment).
smoke_run test/bug299_struct_into_boxed_slot_test.zbr "bug299: OK"
# BUG-472: tuple destructuring -- unused names discarded, assigned names are typed vars.
smoke_run test/bug472_destructure_unused_mutated_test.zbr "bug472: OK"
# BUG-473: a tag test / branch on a pointer bound from a ^U? field goes through the value.
smoke_run test/bug473_boxed_union_tag_test.zbr "bug473: OK"
# BUG-474: raise details must be able to render (a toString cue, a number or a str).
smoke_tc_fail test/bug474_raise_details_fail.zbr "bug474_raise_details_fail.zbr:9:5: error: raise details must have a \`toString\`"
smoke_run test/bug474_raise_details_ok_test.zbr "bug474: OK"
# BUG-444: a thread body assigning through a capture -- sys.go and ThreadPool.submit.
smoke_run test/bug444_thread_capture_assign_test.zbr "bug444: OK"
# BUG-312: a container mutated through a call chain -- the caller's local is var.
smoke_run test/bug312_transitive_container_mutation_test.zbr "bug312: OK"
# BUG-331: the JSON read surface -- `j["k"]?` (required: converts, throws naming the key)
# and has/get/tryX (optional: nil). The refusals keep every other shape out of Zig.
smoke_run test/bug331_json_read_test.zbr "bug331: OK"
smoke_run_fail test/bug331_json_missing_key_uncaught_test.zbr "Error: JSON key 'b' not found (keys: a)"
smoke_tc_fail test/bug331_json_unmarked_fail.zbr "bug331_json_unmarked_fail.zbr:4:13: error: reading a JSON value by key can fail"
smoke_tc_fail test/bug331_json_operator_fail.zbr "bug331_json_operator_fail.zbr:4:18: error: an operator on a JsonValue"
smoke_tc_fail test/bug331_json_operator_fail.zbr "bug331_json_operator_fail.zbr:6:5: error: a compound assignment on a JsonValue"
smoke_tc_fail test/bug331_json_arg_convert_fail.zbr "bug331_json_arg_convert_fail.zbr:7:17: error: a JSON index converts to int only in a var, an assignment or a return"
smoke_tc_fail test/bug331_json_mismatch_fail.zbr "bug331_json_mismatch_fail.zbr:4:20: error: type mismatch: expected int, found JsonValue"
smoke_tc_fail test/bug331_json_target_fail.zbr "bug331_json_target_fail.zbr:4:19: error: a JSON value converts to int, float, str, bool, List(JsonValue) or JsonValue -- not byte"
smoke_tc_fail test/bug331_json_key_type_fail.zbr "bug331_json_key_type_fail.zbr:4:18: error: a JSON key is a str (an object member) or an int (an array element), not float"
# An operator on an OPTIONAL value is refused, naming the three ways to a plain value.
smoke_tc_fail test/optional_operand_fail.zbr "optional_operand_fail.zbr:6:18: error: 'x' may be nil here, so it cannot be used with this operator"
# BUG-487: a capture closure inside a method (or inside another closure) names its receiver
# uniquely instead of shadowing the method's `self`.
smoke_run test/bug487_method_capture_closure_test.zbr "bug487: OK"
# BUG-491/492/493: a sig is a fat pointer -- factory closures, hoisted receivers, 1000 connections at one site, sig fields.
smoke_run test/sig_fat_pointer_test.zbr "sig_fat_pointer: OK"
# BUG-476: a sig from a `use`d module (exposed and qualified) is a type.
smoke_run test/bug476_sig_import_test.zbr "bug476: OK"
# BUG-486 / BUG-482: a user method on a call result keeps every argument and its defaults.
smoke_run test/bug486_call_temp_receiver_test.zbr "bug486: OK"
# BUG-494: a bare return in cue init; BUG-495: a list mutated only by set() is const.
smoke_run test/bug494_495_init_return_set_test.zbr "bug494_495: OK"
# BUG-477: a closure only handed to a sig slot is const.
smoke_run test/bug477_passed_closure_test.zbr "bug477: OK"
# BUG-371 kept: a closure passed to a non-escaping sig param is borrowed (.fromRef), no arena growth.
smoke_run test/sig_borrowed_closure_test.zbr "sig_borrowed_closure: OK"
# BUG-496: module-level vars with runtime initializers (method, arithmetic, list, interpolation, pipeline, cross-module).
smoke_run test/bug496_module_runtime_init_test.zbr "bug496: OK"
# BUG-499: a capture initialiser is a use of `this`.
smoke_run test/bug499_capture_this_only_test.zbr "bug499: OK"
# BUG-478 (a field shadowed by a param is not a use of self), BUG-479 (str? == str), BUG-481 (raw string ending in \).
smoke_run test/bug478_479_481_self_optstr_raw_test.zbr "bug478_479_481: OK"
# BUG-483 (a local/param named like a used module), BUG-498 (duplicate use), and a module-qualified call `m.f()`.
smoke_run test/bug483_module_alias_shadow_test.zbr "bug483: OK"
# BUG-484: a cross-module throws method under a method-level catch.
smoke_run test/bug484_crossmod_throws_catch_test.zbr "bug484: OK"
smoke_run test/bug728_xmod_throws_test.zbr "bug728: OK"
smoke_tc_fail test/bug728_xmod_unmarked_test.zbr "bug728_xmod_unmarked_test.zbr:7:14: error: throws call needs '?'"
smoke_tc_fail test/bug728_xmod_unmarked_test.zbr "bug728_xmod_unmarked_test.zbr:8:5: error: throws call needs '?'"
smoke_tc_fail test/bug728_xmod_unmarked_test.zbr "bug728_xmod_unmarked_test.zbr:9:13: error: throws call needs '?'"
smoke_run test/bug729_nested_throws_catch_test.zbr "bug729: OK"
smoke_run test/bug729_nested_throws_catch_test.zbr "marked caught: refused -2"
smoke_tc_fail test/bug729_nested_throws_unmarked_test.zbr "bug729_nested_throws_unmarked_test.zbr:13:20: error: throws call needs '?'"
smoke_tc_fail test/bug729_nested_throws_unmarked_test.zbr "bug729_nested_throws_unmarked_test.zbr:17:14: error: throws call needs '?'"
smoke_tc_fail test/bug729_optchain_throws_test.zbr "bug729_optchain_throws_test.zbr:13:12: error: \`risky\` throws"
smoke_tc_fail test/bug729_optchain_throws_test.zbr "bug729_optchain_throws_test.zbr:16:14: error: \`risky\` throws"
# BUG-730: a throwing function handed over as a `def(...)` value -- an argument, a var init,
# a qualified function of a used module -- is refused at the value, not inside zebra_rt.zig.
smoke_tc_fail test/bug730_throwing_fn_value_test.zbr "bug730_throwing_fn_value_test.zbr:25:20: error: \`propagates\` throws, so it cannot be passed as a function value"
smoke_tc_fail test/bug730_throwing_fn_value_test.zbr "bug730_throwing_fn_value_test.zbr:26:29: error: \`propagates\` throws"
smoke_tc_fail test/bug730_throwing_fn_value_test.zbr "bug730_throwing_fn_value_test.zbr:28:40: error: \`bug728_xmod_throws_lib.riskyInferred\` throws"
# The control: functions that cannot fail pass exactly as before, including one that handles
# its own error with a method-level `catch`, and (BUG-766) `lib.safe` as a value.
smoke_run test/bug730_fn_value_control_test.zbr "plain 3"
smoke_run test/bug730_fn_value_control_test.zbr "handled error"
smoke_run test/bug730_fn_value_control_test.zbr "bug730 control: OK"
# BUG-731: an optional list where a list is required -- a `for` operand, an argument, a var
# init -- is refused at the value; the else of `if x == nil` narrows x.
smoke_tc_fail test/bug731_optional_list_refused_test.zbr "bug731_optional_list_refused_test.zbr:15:15: error: the loop operand is a List(int)? and may be nil here"
smoke_tc_fail test/bug731_optional_list_refused_test.zbr "bug731_optional_list_refused_test.zbr:17:17: error: type mismatch: expected List(int), got List(int)?"
smoke_tc_fail test/bug731_optional_list_refused_test.zbr "bug731_optional_list_refused_test.zbr:18:25: error: type mismatch: expected List(int), found List(int)?"
smoke_run test/bug731_else_narrow_test.zbr "ys count 3 first 5"
smoke_run test/bug731_else_narrow_test.zbr "n1+n2"
smoke_run test/bug731_else_narrow_test.zbr "bug731 else: OK"
# BUG-732: a module exposing a name equal to its own (a function, an enum, a class, a
# namespace) binds it; a type or namespace so exposed is what the name means.
smoke_run test/bug732_exposing_own_name_test.zbr "fn 42"
smoke_run test/bug732_exposing_own_name_test.zbr "other 2"
smoke_run test/bug732_exposing_own_name_test.zbr "pt 8 origin 0"
smoke_run test/bug732_exposing_own_name_test.zbr "bug732: OK"
smoke_run test/gh74_module_named_fn_plain_use_test.zbr "call 42"
smoke_run test/gh74_module_named_fn_plain_use_test.zbr "typed 8"
smoke_run test/gh74_module_named_fn_plain_use_test.zbr "gh74: OK"
# GH-75: four runtime traps printed Zig's panic text, and NaN.toInt() did not trap at all
# (int min in Debug, 0 or int min in --release, exit 0). Each now names the operation.
smoke_run test/gh75_trap_messages_test.zbr "gh75: OK"
smoke_run_fail test/gh75_slice_past_end_trap_test.zbr "slice out of range: [0..1] (length 0)"
smoke_run_fail test/gh75_slice_negative_trap_test.zbr "slice out of range: [-1..2] (length 3)"
smoke_run_fail test/gh75_toint_nan_trap_test.zbr "float conversion out of range: nan does not fit in int"
smoke_run_fail test/gh75_abs_min_trap_test.zbr "integer overflow: Math.abs(-9223372036854775808) does not fit in int"
smoke_run_fail test/gh75_appendchar_trap_test.zbr "appendChar: -1 is not a byte (0..255)"
smoke_run_fail test/gh75_substring_trap_test.zbr "slice out of range: [1..9] (length 3)"
smoke_run_fail test/gh75_charat_trap_test.zbr "index out of range: -1 (length 3)"
smoke_run_fail test/gh75_index_trap_test.zbr "index out of range: 3 (length 3)"
# GH-79: Math.abs(x) has x's type at every width (it returned int; an int8 bound to a local did
# not build), and at the type's minimum it traps naming the type. int128 in files of their own:
# the V route refuses int128, and v_check compares the narrow ones whole.
smoke_run test/gh79_abs_narrow_test.zbr "127 126 32767 32766 2147483647 2147483646 9223372036854775807 200 5 2.5"
smoke_run test/gh79_abs_narrow_test.zbr "gh79: OK"
smoke_run_fail test/gh79_abs_int8_min_trap_test.zbr "integer overflow: Math.abs(-128) does not fit in int8"
smoke_run test/gh79_abs_int128_test.zbr "170141183460469231731687303715884105727 12"
smoke_run test/gh79_abs_int128_test.zbr "gh79 int128: OK"
smoke_run_fail test/gh79_abs_int128_min_trap_test.zbr "integer overflow: Math.abs(-170141183460469231731687303715884105728) does not fit in int128"
# GH-81: a value into an integer SIMD lane, a vector sum, a recvTimeout timeout and a REAL
# read as int were unchecked (wrong values in --release, Zig's text in Debug; the sum
# wrapped in every mode). release_mode_check.sh carries the --release half.
smoke_run_fail test/gh81_lane_narrow_trap_test.zbr "integer conversion out of range: 300 does not fit in byte"
smoke_run_fail test/gh81_lane_float_trap_test.zbr "float conversion out of range: 3e9 does not fit in int32"
smoke_run_fail test/gh81_vec_sum_trap_test.zbr "integer overflow: sum() is 320, which does not fit in byte"
smoke_run_fail test/gh81_chan_nan_trap_test.zbr "Chan.recvTimeout: the timeout is nan"
smoke_run_fail test/gh81_sqlite_real_trap_test.zbr "float conversion out of range: 1e300 does not fit in int"
smoke_run test/gh81_lanes_in_range_test.zbr "255 -1 200 240 -128 -9223372036854775808 1600000000"
smoke_run test/gh81_lanes_in_range_test.zbr "gh81 chan: 7"
smoke_run test/gh81_lanes_in_range_test.zbr "gh81: OK"
# the V half's two both-route fixtures (tools/v_check.sh compares them whole with the V route)
smoke_run test/gh81_chan_timeouts_test.zbr "gh81 chan: OK"
smoke_run test/gh81_sqlite_real_reads_test.zbr "gh81 reads: OK"
# GH-85: a both-route fixture (tools/v_check.sh compares it whole with the V route)
smoke_run test/gh85_float_in_interpolation_test.zbr "gh85: OK"
# GH-83: each accessor's answer per stored type (SQLite's where SQLite defines it); GH-86: asBool is a bool
smoke_run test/gh83_row_values_test.zbr "text 3.7 | int 3 | float 3.7 | str '3.7' | bool true"
smoke_run test/gh83_row_values_test.zbr "text true | int 0 | float 0.0 | str 'true' | bool false"
smoke_run test/gh83_row_values_test.zbr "real 3.0 | int 3 | float 3.0 | str '3.0' | bool true"
smoke_run test/gh83_row_values_test.zbr "blob 12 | int 12 | float 12.0 | str '12' | bool true"
smoke_run test/gh83_row_values_test.zbr "null | int 0 | float 0.0 | str '' | bool false"
smoke_run test/gh83_row_values_test.zbr "text 1e300 | int 1 | str '1e300'"
smoke_run test/gh83_row_values_test.zbr "isNull a true b false has a true has zz false"
smoke_run test/gh83_row_values_test.zbr "zero byte: text 3 blob 3"
smoke_run test/gh83_row_values_test.zbr "gh83 values: OK"
smoke_run test/gh86_row_asbool_test.zbr "x true i true s false not-i false"
smoke_run test/gh86_row_asbool_test.zbr "x false i false s true not-i true"
smoke_run test/gh86_row_asbool_test.zbr "gh86: OK"
# GH-83 step B: an accessor naming a column the row does not have traps, naming it and the row's columns
smoke_run_fail test/gh83_missing_column_trap_test.zbr "no column 'nmae' in this row (columns: id, x, n)"
smoke_run_fail test/gh83_missing_column_isnull_trap_test.zbr "no column 'c' in this row (columns: a, b)"
# GH-92: several targets at once (`a, b = b, a + b`, `(a, b) = ...`), lowered by AstBuilder to a
# tuple destructure into hidden names, then one plain `=` per target. The positive fixture's
# values were worked out by hand first; each refusal names its line and column.
smoke_run test/gh92_multi_assign_test.zbr "gh92: 21 12 55 y71.5 4-9 3 30,20,10 1:5,9 43 6"
smoke_run test/gh92_destruct_underscore_test.zbr "skip: 4 four"
smoke_tc_fail test/fail_fixtures/gh92_multi_assign_count_fail.zbr 'gh92_multi_assign_count_fail.zbr:5:12: error: the right side has 3 values and the left names 2 targets'
smoke_tc_fail test/fail_fixtures/gh92_multi_assign_dup_fail.zbr 'gh92_multi_assign_dup_fail.zbr:4:8: error: `a` is assigned twice in one statement'
smoke_tc_fail test/fail_fixtures/gh92_multi_assign_nested_fail.zbr 'gh92_multi_assign_nested_fail.zbr:6:8: error: nested targets are not supported'
smoke_tc_fail test/fail_fixtures/gh92_multi_assign_compound_fail.zbr 'gh92_multi_assign_compound_fail.zbr:5:10: error: several targets take a plain `=` only'
smoke_tc_fail test/fail_fixtures/gh92_multi_assign_target_fail.zbr 'gh92_multi_assign_target_fail.zbr:7:5: error: this cannot be assigned to'
smoke_tc_fail test/fail_fixtures/gh92_multi_assign_underscore_fail.zbr 'gh92_multi_assign_underscore_fail.zbr:3:5: error: every target is `_`, so nothing would be assigned'
smoke_tc_fail test/fail_fixtures/gh92_multi_assign_noeq_fail.zbr 'gh92_multi_assign_noeq_fail.zbr:5:5: error: names separated by commas with no `=` after them'
smoke_tc_fail test/fail_fixtures/gh92_multi_assign_call_count_fail.zbr 'gh92_multi_assign_call_count_fail.zbr:8:12: error: destructuring expects 2 names but tuple has 3 elements'
# GH-96: a parameter read only inside `allocate`, `<<-` or `yield` was discarded and then
# read, so zig refused the program. Values worked out by hand first.
smoke_run test/gh96_allocate_param_test.zbr "gh96: 42 7 24 9 15"
# GH-97: a map that removes and adds at a constant size filled with tombstones and every
# lookup for a missing key probed most of the table. The fixture counts tombstones, and checks
# that removing inside the loop that walks the map still visits every entry once.
smoke_run test/gh97_map_tombstones_test.zbr "gh97: OK 10000"
smoke_run test/map_grow_cap_test.zbr "map_grow_cap: OK 512 32768 512"
smoke_run test/gh22_static_init_names_test.zbr "gh22 static init: OK 6 106 n=3 module 14 20"
smoke_run test/gh22_namespace_class_statics_test.zbr "gh22 namespace statics: OK 11 80 42 42"
smoke_run test/gh204_mixin_named_args_test.zbr "gh204 mixin named args: OK"
# GH-98: a single-threaded build that links libc backs scoped arenas with malloc, not the page
# allocator (bug696_scoped_backing_test covers the build without libc).
smoke_run_flag test/gh98_scoped_backing_libc_test.zbr --single-threaded "gh98: OK c"
# GH-103: diagnostics name the type they found instead of printing `?`.
smoke_tc_fail test/gh103_type_names_fail.zbr "req.header's name must be a str, got (int, str)"
smoke_tc_fail test/gh103_type_names_fail.zbr "req.header's name must be a str, got StringBuilder"
smoke_tc_fail test/gh103_type_names_fail.zbr "req.header's name must be a str, got int32"
smoke_tc_fail test/gh103_type_names_fail.zbr "req.header's name must be a str, got def(int): int"
smoke_tc_fail test/gh103_type_names_fail.zbr "req.header's name must be a str, got JsonValue?"
smoke_tc_fail test/gh103_type_names_fail.zbr 'found JsonValue? -- it may be nil: unwrap it first'
# GH-105: a value whose kind can never go into its slot is refused before zig sees it,
# and every conversion that builds stays accepted.
smoke_tc_fail test/gh105_kind_mismatch_fail.zbr "type mismatch: expected str, found int32"
smoke_tc_fail test/gh105_kind_mismatch_fail.zbr "type mismatch: expected int, got StringBuilder"
smoke_tc_fail test/gh105_kind_mismatch_fail.zbr "type mismatch: expected int, got (int, str)"
smoke_tc_fail test/gh105_kind_mismatch_fail.zbr "type mismatch: expected int32, found str"
smoke_tc_fail test/gh105_kind_mismatch_fail.zbr "type mismatch: expected StringBuilder, found str"
smoke_tc_fail test/gh105_kind_mismatch_fail.zbr "type mismatch: expected List(int32), found str"
smoke_run test/gh105_kind_ok_test.zbr "gh105-ok: 5 7 3 2.0 2 -1 4 0 0 0 0"
# GH-107: a zoned DateTime keeps its instant and carries its offset
smoke_run test/gh107_inzone_instant_test.zbr "utc iso [2026-12-19T16:07:41Z]"
smoke_run test/gh107_inzone_instant_test.zbr "ny iso [2026-12-19T11:07:41-05:00]"
smoke_run test/gh107_inzone_instant_test.zbr "ny clock [11:7] offset [-300] utc offset [0]"
smoke_run test/gh107_inzone_instant_test.zbr "same instant [true] [0] [true] [true]"
smoke_run test/gh107_inzone_instant_test.zbr "order [false] [false]"
smoke_run test/gh107_inzone_instant_test.zbr "kolkata [2026-12-19T21:37:41+05:30]"
smoke_run test/gh107_inzone_instant_test.zbr "tokyo [7] [20] [2026-12-20 01:07] [20]"
smoke_run test/gh107_inzone_instant_test.zbr "tokyo vs ny [true] [0]"
smoke_run test/gh107_inzone_instant_test.zbr "july [2026-07-04T08:00:00-04:00]"
smoke_run test/gh107_inzone_instant_test.zbr "add hours [2026-12-19T13:07:41-05:00]"
smoke_run test/gh107_inzone_instant_test.zbr "jan [2026-01-31T23:30:00-05:00] feb [2026-02-28T23:30:00-05:00] next year [2027-01-31T23:30:00-05:00]"
smoke_run test/gh107_inzone_instant_test.zbr "utc zone [2026-12-19T16:07:41Z]"
smoke_run test/gh107_inzone_instant_test.zbr "eq [true] [false] [true] [true]"
smoke_run test/gh107_inzone_instant_test.zbr "pre-1970 [1969-12-31T18:59:59-05:00]"
smoke_run test/gh107_inzone_instant_test.zbr "ordered [true] [false] [true] [true] [false]"
smoke_run test/gh107_datetime_containers_test.zbr "set literal [2] [true]"
smoke_run test/gh107_datetime_containers_test.zbr "dict literal [2] [new york]"
smoke_run test/gh107_datetime_containers_test.zbr "list [2] [2026-12-19T11:07:41-05:00]"
smoke_run test/gh107_datetime_containers_test.zbr "set [2]"
smoke_run test/gh107_datetime_containers_test.zbr "map [1] [7]"
# defs named like C library functions: this route's half of tools/v_check.sh's clib names row,
# where the V route used to write them bare into its C (`def trunc` did not build there)
smoke_run test/v_clib_names_test.zbr "clib names: 61 defs, total 79483"
smoke_run test/v_clib_names_test.zbr "v_clib_names: OK"
# GH-78: the var-side sibling (a module var named like a C function); this route's half of
# tools/v_check.sh's gh78 row
smoke_run test/gh78_module_var_c_name_test.zbr "6 9 7 11 13 17"
smoke_run test/gh78_module_var_c_name_test.zbr "gh78: OK"
# GH-80: a negated suffixed literal at its type's minimum; this route's half of
# tools/v_check.sh's gh80 row
smoke_run test/gh80_neg_min_literal_test.zbr "-128 -32768 -2147483648 -5 -6 -3 -100"
smoke_run test/gh80_neg_min_literal_test.zbr "gh80: OK"
# BUG-738: `s.hash()` never worked (a checker entry with no codegen arm); refused by name.
smoke_run test/bug773_builtin_hash_test.zbr "str [-5808556873153909620] [-6615550055289275125] [-3750763034362895579] [true]"
smoke_run test/bug773_builtin_hash_test.zbr "int [1000385178204227360] [-8289690350564177859] [-8064062821143829734] [true] [true]"
smoke_run test/bug773_builtin_hash_test.zbr "char [-5808556873153909620] [true] [true] [true] [false]"
smoke_run test/bug773_builtin_hash_test.zbr "bool [-6284781860667377211] [true]"
smoke_run test/bug773_builtin_hash_test.zbr "user [7]"
smoke_run test/bug773_builtin_hash_test.zbr "bug773: OK"
# BUG-711: inZone returns DateTime? (nil for a zone outside the table, never UTC); a literal
# unknown zone and a missing argument are refused at -c; DateTime.local() reads the OS zone.
smoke_run test/bug711_inzone_nil_test.zbr "phoenix [5]"
smoke_run test/bug711_inzone_nil_test.zbr "denver [5:0]"
smoke_run test/bug711_inzone_nil_test.zbr "computed known [false]"
smoke_run test/bug711_inzone_nil_test.zbr "computed typo [true]"
smoke_run test/bug711_inzone_nil_test.zbr "chain [5] [-1]"
smoke_run test/bug711_inzone_nil_test.zbr "local [true] [true] [true]"
smoke_tc_fail test/bug711_inzone_literal_fail_test.zbr 'bug711_inzone_literal_fail_test.zbr:6:25: error: DateTime.inZone("America/Phonix"): not a zone the runtime knows -- did you mean "America/Phoenix"?'
smoke_tc_fail test/bug711_inzone_literal_fail_test.zbr 'bug711_inzone_literal_fail_test.zbr:7:25: error: DateTime.inZone("America/Boise"): not a zone the runtime knows (docs/SURFACE.md lists the zones it knows)'
smoke_tc_fail test/bug711_inzone_literal_fail_test.zbr 'bug711_inzone_literal_fail_test.zbr:8:18: error: DateTime.inZone takes one argument, the IANA zone name'
smoke_run test/bug776_derive_hash_int_test.zbr "derived [-8694093745399089642] [true] [true]"
smoke_run test/bug776_derive_hash_int_test.zbr "map [one] [two] [2]"
smoke_run test/bug776_derive_hash_int_test.zbr "bug776: OK"
# BUG-739: a non-optional class / enum / runtime object compared with nil is refused; Uri.parse
# is `UriResult?` (nil when the text does not parse).
smoke_tc_fail test/bug739_never_nil_refused_test.zbr "bug739_never_nil_refused_test.zbr:16:11: error: 'Bug739P' is never nil"
smoke_tc_fail test/bug739_never_nil_refused_test.zbr "bug739_never_nil_refused_test.zbr:18:11: error: 'Bug739Tone' is never nil"
smoke_tc_fail test/bug739_never_nil_refused_test.zbr "bug739_never_nil_refused_test.zbr:19:15: error: 'CsvTable' is never nil"
smoke_run test/bug739_uri_optional_test.zbr "bad is nil true"
smoke_run test/bug739_uri_optional_test.zbr "parsed https x.org 8443 /a b=1"
smoke_run test/bug739_uri_optional_test.zbr "bug739: OK"
# BUG-760: a float hole with a width / sign / `0` flag and no precision or type letter is the
# plain hole's text, padded (a whole float keeps `.0`); lines computed with Python's format().
smoke_run test/bug760_float_spec_show_test.zbr "repro [   2.0] [0002.0] [+2.0] [ 0.0]"
smoke_run test/bug760_float_spec_show_test.zbr "neg   [-3.0] [-003.0] [   -3.0] [  -0.0] [-0.0]"
smoke_run test/bug760_float_spec_show_test.zbr "keep  [2.0] [    2.00] [   1.5] [0001.5] [000002]"
smoke_run test/bug760_float_spec_show_test.zbr "lit   [   2.0] [+4.0]"
smoke_run test/bug760_float_spec_show_test.zbr "f32   [   2.0] [   1.1] [0002.0]"
smoke_run test/bug760_float_spec_show_test.zbr "bug760: OK"
# BUG-705: `\u` takes braces; the Python / JSON spelling and an unclosed brace are refused
# in the lexer (expectations avoid spelling the escape itself).
smoke_run test/bug705_u_escape_ok_test.zbr "cafë 😀"
smoke_run test/bug705_u_escape_ok_test.zbr "bug705: OK"
smoke_tc_fail test/bug705_u_escape_unbraced_test.zbr "bug705_u_escape_unbraced_test.zbr:6:15: error: "
smoke_tc_fail test/bug705_u_escape_unbraced_test.zbr "in a string needs braces: write"
smoke_tc_fail test/bug705_u_escape_unclosed_test.zbr "bug705_u_escape_unclosed_test.zbr:4:15: error: "
smoke_tc_fail test/bug705_u_escape_unclosed_test.zbr "in a string takes hex digits and a closing"
# BUG-741 / 742: a constructed HttpResponse is typed; a dropped withHeader is refused.
smoke_run test/bug741_httpresponse_ctor_header_test.zbr "bare 200 1 X=1"
smoke_run test/bug741_httpresponse_ctor_header_test.zbr "new 200 1"
smoke_run test/bug741_httpresponse_ctor_header_test.zbr "chained 404 2 gone"
smoke_run test/bug741_httpresponse_ctor_header_test.zbr "bug741: OK"
smoke_tc_fail test/bug742_withheader_dropped_test.zbr "bug742_withheader_dropped_test.zbr:8:7: error: \`withHeader\` returns a new HttpResponse and leaves its receiver unchanged"
# BUG-744: a class or container as a generic function's type argument.
smoke_run test/bug744_generic_type_arg_test.zbr "boxed"
smoke_run test/bug744_generic_type_arg_test.zbr "[1, 2]"
smoke_run test/bug744_generic_type_arg_test.zbr "bug744: OK"
# BUG-753: an empty `{}` default on a HashMap / Set field takes the declared type.
smoke_run test/bug753_empty_map_field_default_test.zbr "1 3 four true 1 1"
smoke_run test/bug753_empty_map_field_default_test.zbr "bug753: OK"
# BUG-759: an int literal under `:x` / `:X` / `:b`, including a negative one.
smoke_run test/bug759_literal_hex_test.zbr "[ff] [ff] [000000ff] [000000ff] [FF] [10] [101]"
smoke_run test/bug759_literal_hex_test.zbr "[ffffffffffffffff] [ffffffffffffffff]"
smoke_run test/bug759_literal_hex_test.zbr "bug759: OK"
# BUG-762: a user method named `items` keeps its own element type.
smoke_run test/bug762_user_items_method_test.zbr "3 3"
smoke_run test/bug762_user_items_method_test.zbr "hi ann"
smoke_run test/bug762_user_items_method_test.zbr "bug762: OK"
# BUG-763: the method-level catch binding is the error, whatever locals share its name.
smoke_run test/bug763_catch_binding_local_test.zbr "caught neg -1"
smoke_run test/bug763_catch_binding_local_test.zbr "caught neg -3"
smoke_run test/bug763_catch_binding_local_test.zbr "bug763: OK"
# BUG-764: a method-level catch over a body that cannot fail is refused at the `catch`.
smoke_tc_fail test/bug764_catch_cannot_fail_test.zbr "bug764_catch_cannot_fail_test.zbr:8:1: error: nothing in the body before this \`catch\` can fail, so it never runs"
# BUG-765: `?.` on an optional List / str / Set calls the builtin method.
smoke_run test/bug765_optchain_builtin_method_test.zbr "1 nil"
smoke_run test/bug765_optchain_builtin_method_test.zbr "AB-CD nil"
smoke_run test/bug765_optchain_builtin_method_test.zbr "8 nil"
smoke_run test/bug765_optchain_builtin_method_test.zbr "bug765: OK"
# BUG-767: a `?` that would propagate out of a lambda is refused; a handled one runs.
smoke_tc_fail test/bug767_lambda_question_test.zbr "bug767_lambda_question_test.zbr:15:18: error: this \`?\` would propagate the error out of a lambda"
smoke_tc_fail test/bug778_lambda_question_decl_test.zbr "bug778_lambda_question_decl_test.zbr:12:13: error: this \`?\` would propagate the error out of a lambda"
smoke_tc_fail test/bug778_lambda_question_decl_test.zbr "bug778_lambda_question_decl_test.zbr:17:17: error: this \`?\` would propagate the error out of a lambda"
smoke_run test/bug778_throws_resolution_ok_test.zbr "bug778 resolution: OK"
smoke_run test/bug778_throws_resolution_ok_test.zbr "local 101"
smoke_run test/bug778_throws_resolution_ok_test.zbr "risky iface 7 -1"
smoke_tc_fail test/bug778_iface_unmarked_test.zbr "bug778_iface_unmarked_test.zbr:16:15: error: throws call needs '?'"
# step 2b: the cannot-fail refusals (BUG-546 / BUG-764) in the checker. The accept fixture
# is the dangerous direction -- an UNRESOLVED call (a generic class's method) must never
# read as "cannot fail" -- and the mixin row is the one codegen never claimed.
smoke_run test/bug778_cannot_fail_ok_test.zbr "bug778 cannot-fail ok: OK"
smoke_run test/bug778_cannot_fail_ok_test.zbr "generic 9 -1"
smoke_run test/bug778_cannot_fail_ok_test.zbr "mixed 13 -1"
smoke_tc_fail test/fail_fixtures/bug778_cannot_fail_fail.zbr "bug778_cannot_fail_fail.zbr:28:1: error: nothing in the body before this \`catch\` can fail"
smoke_tc_fail test/fail_fixtures/bug778_cannot_fail_fail.zbr "bug778_cannot_fail_fail.zbr:33:15: error: \`C.get\` cannot fail"
smoke_tc_fail test/fail_fixtures/bug778_cannot_fail_fail.zbr "bug778_cannot_fail_fail.zbr:34:18: error: \`Calc.twice\` cannot fail"
# step 3: BUG-729's `f()?.m()` and BUG-730's throwing function value, in the checker, in
# the positions their own fixtures do not reach (a method, `mod.f()`, a list element,
# List(Sig).add, an assignment); the accept fixture holds what must stay legal.
smoke_tc_fail test/bug778_throw_values_test.zbr "bug778_throw_values_test.zbr:30:14: error: \`risky\` throws, so \`risky(...)?.count()\`"
smoke_tc_fail test/bug778_throw_values_test.zbr "bug778_throw_values_test.zbr:33:35: error: \`bug728_xmod_throws_lib.riskyInferred\` throws"
smoke_tc_fail test/bug778_throw_values_test.zbr "bug778_throw_values_test.zbr:36:33: error: \`boom\` throws, so it cannot be passed as a function value"
smoke_tc_fail test/bug778_throw_values_test.zbr "bug778_throw_values_test.zbr:37:12: error: \`boom\` throws, so it cannot be passed"
smoke_tc_fail test/bug778_throw_values_test.zbr "bug778_throw_values_test.zbr:39:11: error: \`boom\` throws, so it cannot be passed"
smoke_run test/bug778_throw_values_ok_test.zbr "bug778 throw values ok: OK"
smoke_run test/bug778_throw_values_ok_test.zbr "-1"
# step 4: the §28a inference-guess refusals (an untyped NAME as a `+` operand, a `.len` /
# `[...]` / List-method receiver) move to the checker; the infer_guess_* and bug017 / bug758
# fixtures above keep their coordinates. A class or struct operand of `+` names the type.
smoke_tc_fail test/fail_fixtures/bug778_class_plus_fail.zbr "bug778_class_plus_fail.zbr:16:11: error: \`+\` has no meaning for \`Vec\`"
smoke_tc_fail test/fail_fixtures/bug778_class_plus_fail.zbr "bug778_class_plus_fail.zbr:17:15: error: \`+\` has no meaning for \`Pt\`"
# BUG-805: an untyped lambda parameter passed to a `sig` is refused; the `.reduce` / `.map`
# lambdas beside it take their parameter types from the list and are NOT.
smoke_tc_fail_without test/fail_fixtures/bug805_lambda_param_fail.zbr "bug805_lambda_param_fail.zbr:13:24: error: cannot infer the type of \`x\`" "bug805_lambda_param_fail.zbr:15:"
smoke_tc_fail_without test/fail_fixtures/bug805_lambda_param_fail.zbr "bug805_lambda_param_fail.zbr:13:24: error: cannot infer the type of \`x\`" "bug805_lambda_param_fail.zbr:16:"
# A local whose initializer is itself refused is not reported again at every use (the
# cascade printed BEFORE the real error, and said "annotate it" where the fix is the ctor).
smoke_tc_fail_without test/bug377_generic_ctor_new_fail.zbr "bug377_generic_ctor_new_fail.zbr:6:24: error: 'List(...)' has no method 'new'" "cannot infer the type of \`xs\`"
smoke_tc_fail_without test/bug389_bare_list_ctor_fail.zbr "bug389_bare_list_ctor_fail.zbr:4:14: error: 'List()' needs its type argument" "cannot infer the type of \`xs\`"
smoke_tc_fail_without test/bug398_datetime_static_fail.zbr "bug398_datetime_static_fail.zbr:4:23: error: 'DateTime' has no static function 'listZones'" "cannot infer the type of \`zs\`"
smoke_tc_fail_without test/fail_fixtures/bug694_hashmap_one_arg_test.zbr "bug694_hashmap_one_arg_test.zbr:4:13: error: HashMap(...)() takes two type arguments" "cannot infer the type of \`m\`"
smoke_run test/bug767_lambda_handled_test.zbr "handled 20"
smoke_run test/bug767_lambda_handled_test.zbr "handled -1"
smoke_run test/bug767_lambda_handled_test.zbr "safe 3"
smoke_run test/bug767_lambda_handled_test.zbr "bug767: OK"
# BUG-488: `.add` on a captured class inside a closure is the class's method.
smoke_run test/bug488_captured_class_add_test.zbr "bug488: OK"
# BUG-480: a bare throwing method call from a non-throwing caller is refused.
smoke_tc_fail test/fail_fixtures/bug480_bare_throws_method_fail.zbr "throws call needs '?'"
# BUG-497: a method named `self` is refused.
smoke_tc_fail test/fail_fixtures/bug497_method_named_self_fail.zbr "bug497_method_named_self_fail.zbr:3:8: error: a method cannot be named 'self'"
# BUG-490: a class implementing another module's interface converts to it across modules.
smoke_run test/bug490_crossmod_iface_test.zbr "bug490: OK"
# BUG-489: a stdlib-named class reached only transitively does not shadow the stdlib type.
smoke_run test/bug489_stdlib_shadow_test.zbr "bug489: OK"
# Nil narrowing: `a != nil and b != nil`, early exit after `if a == nil`, and rebinding adversaries.
smoke_run test/nil_narrow_chain_exit_test.zbr "nil_narrow: OK"
# BUG-503: `List(int?)()` / `HashMap(str, str?)()` construct collections of optionals.
smoke_run test/bug503_list_optional_ctor_test.zbr "bug503: OK"
# BUG-505: early-exit narrowing of a `var` local (Fable's repros A and B).
smoke_run test/bug505_local_early_exit_narrow_test.zbr "bug505: OK"
# BUG-507: `if h.s as v` on a `^T?` binds the value, not the box pointer.
smoke_run test/bug507_hat_optional_capture_test.zbr "bug507: OK"
# BUG-508: a struct method body gets the statement-level checks a class method gets.
smoke_tc_fail test/fail_fixtures/bug508_struct_method_checked_fail.zbr "bug508_struct_method_checked_fail.zbr:7:16: error: 'x' may be nil here"
# BUG-509: `str?` at every type position (sig / lambda / capture / inline fn type).
smoke_run test/bug509_optional_param_positions_test.zbr "bug509: OK"
# BUG-510: List(Class).contains compares by identity.
smoke_run test/bug510_list_contains_class_test.zbr "bug510: OK"
# BUG-512: a `cue init` body gets the statement-level checks a method body gets.
smoke_tc_fail test/fail_fixtures/bug512_init_body_checked_fail.zbr "bug512_init_body_checked_fail.zbr:6:14: error: 'x' may be nil here"
# BUG-506: `==` on two containers is structural.
smoke_run test/bug506_container_eq_test.zbr "bug506: OK"
# BUG-514: a lambda parameter the body never reads is discarded, like a def parameter.
smoke_run test/bug514_lambda_unused_param_test.zbr "bug514: OK"
# BUG-515: assigning a class to another module's interface-typed field converts it.
smoke_run test/bug515_iface_field_assign_test.zbr "bug515: OK"
# §28a flip: a type that cannot be inferred is refused at `+`, `.len` and a List-shaped
# method, located at the expression and naming what to annotate. The controls are
# zig"..." values, which have no Zebra type -- they can never become a closed gap.
smoke_tc_fail test/fail_fixtures/infer_guess_add_fail.zbr "infer_guess_add_fail.zbr:6:11: error: cannot infer the type of \`x\`, an operand of \`+\`"
smoke_tc_fail test/fail_fixtures/infer_guess_len_fail.zbr "infer_guess_len_fail.zbr:5:11: error: cannot infer the type of \`xs\`, so \`.len\` cannot be resolved"
smoke_tc_fail test/fail_fixtures/infer_guess_list_fail.zbr "infer_guess_list_fail.zbr:5:5: error: cannot infer the type of \`xs\`, so \`.add()\` cannot be resolved"
# BUG-017: an untyped LOCAL is not typed by a same-named field elsewhere (user class / compiler AST list).
smoke_tc_fail test/fail_fixtures/bug017_len_field_name_fail.zbr "bug017_len_field_name_fail.zbr:10:14: error: cannot infer the type of \`vals\`, so \`.len\` cannot be resolved"
smoke_tc_fail test/fail_fixtures/bug017_len_ast_name_fail.zbr "bug017_len_ast_name_fail.zbr:5:14: error: cannot infer the type of \`args\`, so \`.len\` cannot be resolved"
# BUG-650: an enum / union / class value into a primitive slot, on every path.
smoke_tc_fail test/fail_fixtures/bug650_enum_arg_fail.zbr "bug650_enum_arg_fail.zbr:11:23: error: type mismatch: expected int, got Color (an enum value)"
smoke_tc_fail test/fail_fixtures/bug650_enum_return_fail.zbr "bug650_enum_return_fail.zbr:7:18: error: type mismatch: expected int, got Color (an enum value)"
smoke_tc_fail test/fail_fixtures/bug650_enum_assign_fail.zbr "bug650_enum_assign_fail.zbr:8:15: error: type mismatch: expected int, found Color (an enum value)"
smoke_tc_fail test/fail_fixtures/bug650_class_into_bool_fail.zbr "bug650_class_into_bool_fail.zbr:8:19: error: type mismatch: expected bool, found Pt"
smoke_tc_fail test/bug105_enum_member_test.zbr "bug105_enum_member_test.zbr:19:24: error: type mismatch: expected int, found Color (an enum value)"
smoke_tc_fail test/bug105_union_variant_test.zbr "bug105_union_variant_test.zbr:13:23: error: type mismatch: expected int, found Wrap (a union value)"
# Subdirectory modules (2026-10-28; BUG-651's pin flipped): `use pkg.mod` is pkg/mod.zbr and
# binds `mod`; a used module's own `use` resolves beside it; two files with one stem refused.
smoke_run test/expose_dotted_test.zbr "expose_dotted_test: all OK"
smoke_run test/subdir_modules_test.zbr "subdir: 12 10 9 12 24 inner inner true"
smoke_tc_fail test/fail_fixtures/subdir_stem_clash_fail.zbr "subdir_stem_clash_fail.zbr:4:1: error: \`use clash_b.util\`: this program already has a module named \`util\` (test/fail_fixtures/clash_a/util.zbr)"
# BUG-449: an HttpRequest built by hand -- positional, named, and the .new spelling.
smoke_run test/bug449_httprequest_ctor_test.zbr "bug449: 200 hi name=zebra | 200 payload | 404 no DELETE /x | PUT /p [] []"
# BUG-661: a module const assigned to -- own module, exposed, qualified -- is refused at -c.
smoke_tc_fail test/fail_fixtures/bug661_module_const_assign_fail.zbr "bug661_module_const_assign_fail.zbr:8:5: error: cannot assign to 'OWN' -- it is a \`const\` of module bug661_module_const_assign_fail"
smoke_tc_fail test/fail_fixtures/bug661_module_const_assign_fail.zbr "bug661_module_const_assign_fail.zbr:9:5: error: cannot assign to 'LIMIT' -- it is a \`const\` of module bug661_const_lib"
smoke_tc_fail test/fail_fixtures/bug661_module_const_assign_fail.zbr "bug661_module_const_assign_fail.zbr:10:5: error: cannot assign to 'bug661_const_lib.LIMIT'"
# BUG-654: the `is` refusal says where (it had no position, so the LSP showed the file clean).
smoke_tc_fail test/fail_fixtures/bug654_is_nil_fail.zbr "bug654_is_nil_fail.zbr:5:24: error: \`is\` takes a type or a union variant on its right"
# BUG-655: positions after a multi-line """ string whose text starts on its opening line.
smoke_tc_fail test/fail_fixtures/bug655_triple_quote_lines_fail.zbr "bug655_triple_quote_lines_fail.zbr:11:18: error: type mismatch: expected int, found str"
# BUG-659: a cue init takes the call arity rule -- too few (was zero-padded) and too many.
smoke_tc_fail test/fail_fixtures/bug659_ctor_arity_fail.zbr "bug659_ctor_arity_fail.zbr:11:13: error: too few arguments to 'Pt' (its cue init): expected 2, found 1"
smoke_tc_fail test/fail_fixtures/bug659_ctor_arity_fail.zbr "bug659_ctor_arity_fail.zbr:12:13: error: too many arguments to 'Pt' (its cue init): expected at most 2, found 3"
# ...and --allow-inference-guess (one release) guesses as before, with a warning.
smoke_run_flag test/infer_guess_hatch_test.zbr --allow-inference-guess "infer_hatch: 6"
# ...and WITHOUT the hatch the same file is refused (this also declares it must-reject,
# so divergence does not score the intended refusal as a regression vs the N-1 anchor).
smoke_tc_fail test/infer_guess_hatch_test.zbr "infer_guess_hatch_test.zbr:6:27: error: cannot infer the type of \`x\`"
# A module var initializer is resolved and type-checked like any expression (it was neither).
smoke_tc_fail test/fail_fixtures/module_var_undefined_name_fail.zbr "module_var_undefined_name_fail.zbr:3:9: error: undefined name: 'undefinedThing'"
smoke_tc_fail test/fail_fixtures/module_var_optional_operand_fail.zbr "module_var_optional_operand_fail.zbr:4:9: error: 'x' may be nil here"
smoke_tc_fail test/fail_fixtures/bug500_module_var_unknown_method_fail.zbr "bug500_module_var_unknown_method_fail.zbr:3:24: error: 'str' has no method 'toUpper'"
# A JSON VALUE converts too: `var s: str = elem?` and `elem.tryStr()` (Sean, 2026-09-29).
smoke_run test/json_value_conversion_test.zbr "json_value_conversion: OK"
# `if x orelse d as n` binds always (Sean, 2026-09-29); a dead `else` on it warns.
smoke_run test/orelse_as_binding_test.zbr "orelse_as: OK"
smoke_run test/orelse_as_binding_test.zbr "orelse_as_binding_test.zbr:27:8: warning: this \`else\` never runs"
# BUG-475: the checker walks into containers again (721168c had deleted 15 arms).
smoke_tc_fail test/bug475_container_calls_checked_fail.zbr "bug475_container_calls_checked_fail.zbr:9:26: error: too few arguments to 'add'"
smoke_tc_fail test/bug475_container_calls_checked_fail.zbr "bug475_container_calls_checked_fail.zbr:10:27: error: too few arguments to 'add'"
smoke_tc_fail test/bug475_container_calls_checked_fail.zbr "bug475_container_calls_checked_fail.zbr:12:27: error: too few arguments to 'add'"
smoke_tc_fail test/bug475_container_calls_checked_fail.zbr "bug475_container_calls_checked_fail.zbr:14:34: error: reading a JSON value by key can fail"
# BUG-456: a bare `on opt as x` in a branch on a union is refused, naming `on Ty.opt`.
smoke_tc_fail test/bug456_bare_variant_arm_fail.zbr "bug456_bare_variant_arm_fail.zbr:12:9: error: write the variant as \`on Ty.opt\`"
smoke_tc_fail test/bug411_indent_error_fail.zbr "bug411_indent_error_fail.zbr:6:7: error: indentation is 6 space(s)"
smoke_run test/bug412_str_plus_eq_test.zbr "abc x|y|"
smoke_run test/bug413_414_float_div_print_test.zbr "0.3333333333333333"
smoke_run test/bug415_dep_module_catch_message_test.zbr "caught negative: -1"
smoke_run test/bug416_regex_split_test.zbr "[\"a\", \"b\", \"c\", \"\", \"d\"]"
smoke_tc_fail test/bug419_arrow_lambda_fail.zbr "there is no \`x => expr\` arrow lambda in Zebra"
smoke_run test/bug420_423_newcomer_numbers_test.zbr "al+bo+cy"
smoke_run test/bug417_pipeline_dot_method_test.zbr "hello  world"
smoke_run test/bug418_generic_hashmap_field_test.zbr "seven nil [7]"
smoke_run test/bug436_catch_in_catch_block_test.zbr "bug436: HI z 15 -1 t"
smoke_run test/bug437_list_append_alias_test.zbr "append: 2 2 a,2 5"
smoke_run test/bug314_nested_copy_mutation_fail.zbr "1 3"
smoke_run test/bug314_nested_list_idioms_test.zbr "24"
# nested containers are heap-boxed: .at()/.get() alias the parent (2026-09-24, BUG-314 other half)
smoke_run test/nested_container_ref_test.zbr "nested-ref: OK"
# the warning tier: @deprecated warns at every call shape, in-module and across `use`, and the program runs (2026-09-24)
smoke_run test/deprecated_warning_test.zbr "deprecated: OK"
smoke_test_verdicts test/bug386_assert_in_test_fails_fixture.zbr "FAIL: test_assert_fails_with_location: assert failed at"
smoke_test_verdicts test/bug386_assert_in_test_fails_fixture.zbr "FAIL: test_assert_fails_with_message: assert failed at test/bug386_assert_in_test_fails_fixture.zbr:10: custom message here"
smoke_tc_fail test/bug367_for_num_body_checked_fail.zbr "cannot assign to parameter"
smoke_tc_fail test/bug504_optional_right_operand_col_fail.zbr "bug504_optional_right_operand_col_fail.zbr:5:16: error: 'b' may be nil here"

# BUG-540: a named argument that matches no parameter, or a parameter a named call leaves
# unfilled with no default, is refused -- codegen dropped / zero-filled them silently.
smoke_tc_fail test/fail_fixtures/bug540_unknown_named_arg_fail.zbr "bug540_unknown_named_arg_fail.zbr:11:33: error: 'Hit's \`cue init\` has no parameter named \`entity\` -- it takes pos, hitEntity"
smoke_tc_fail test/fail_fixtures/bug540_missing_named_arg_fail.zbr "no argument for parameter \`h\` of \`area\`, which has no default -- it takes w, h"
smoke_run test/bug540_named_args_ok_test.zbr "bug540: 3 42 none 7 9 rock 10 12"
# 2026-10-09 leak batch: each refusal is asserted WITH its coordinate, and each refusal that
# names a fix has a positive fixture proving the fix works.
smoke_tc_fail test/fail_fixtures/bug517_char_str_compare_fail.zbr "bug517_char_str_compare_fail.zbr:6:12: error: cannot compare 'char' with 'str' using >="
smoke_run test/bug517_char_literal_compare_test.zbr "bug517: 2 2"
smoke_tc_fail test/fail_fixtures/bug526_unused_catch_capture_fail.zbr "bug526_unused_catch_capture_fail.zbr:7:13: error: unused capture 'e' in this catch"
smoke_run test/bug526_catch_capture_message_test.zbr "bug526: 10 true 5"
smoke_tc_fail test/fail_fixtures/bug528_untyped_field_fail.zbr "bug528_untyped_field_fail.zbr:3:9: error: field \`hits\` needs a type: write \`var hits: int = ...\`"
smoke_tc_fail test/fail_fixtures/bug533_unknown_escape_fail.zbr "bug533_unknown_escape_fail.zbr:3:15: error: unknown escape \`\\w\` in a string"
smoke_tc_fail test/fail_fixtures/bug535_extern_int_position_fail.zbr "bug535_extern_int_position_fail.zbr:3:8: error: \`int\` is ambiguous in an \`extern\` signature"
smoke_run test/bug541_csvwriter_reference_test.zbr "bug541: true 10"
smoke_run test/bug544_str_len_call_test.zbr "bug544: 3 3 6"
smoke_run test/bug545_list_pop_test.zbr "bug545: 3 3 -1 22 0"
smoke_tc_fail test/fail_fixtures/bug545_pop_unmarked_fail.zbr "bug545_pop_unmarked_fail.zbr:4:21: error: throws call needs '?'"
# BUG-549: an unknown method inside ${...} is refused like the same call outside one --
# one line per refusing receiver kind (str, List, a BUG-369 type), each at its column.
smoke_tc_fail test/fail_fixtures/bug549_interp_unknown_method_fail.zbr "bug549_interp_unknown_method_fail.zbr:7:16: error: 'str' has no method 'trimm'"
smoke_tc_fail test/fail_fixtures/bug549_interp_unknown_method_fail.zbr "bug549_interp_unknown_method_fail.zbr:7:30: error: 'List' has no method 'sizee'"
smoke_tc_fail test/fail_fixtures/bug549_interp_unknown_method_fail.zbr "bug549_interp_unknown_method_fail.zbr:7:43: error: 'Timer' has no method 'elapsedMs'"
# BUG-691: JsonValue values()/entries() were known-but-unimplemented (a zig failure, `KV`); refused now
smoke_tc_fail test/fail_fixtures/bug691_json_values_entries_fail.zbr "bug691_json_values_entries_fail.zbr:7:38: error: 'JsonValue' has no method 'values': an array's elements are"
smoke_tc_fail test/fail_fixtures/bug691_json_values_entries_fail.zbr "bug691_json_values_entries_fail.zbr:8:19: error: 'JsonValue' has no method 'entries'"
smoke_tc_fail test/fail_fixtures/bug758_index_unknown_fail.zbr 'bug758_index_unknown_fail.zbr:11:11: error: cannot infer the type of `ps`, so `[...]` cannot be resolved'
smoke_tc_fail test/fail_fixtures/init_param_type_line_fail.zbr "init_param_type_line_fail.zbr:9:"
# Failure locations (GameEngine, 2026-10-08): ` at <file>:<line>:` in every failure kind.
smoke_run_fail test/fail_fixtures/assert_msg_location_fail.zbr "assert failed at test/fail_fixtures/assert_msg_location_fail.zbr:4: x must be positive"
smoke_run_fail test/fail_fixtures/require_location_fail.zbr "require failed at test/fail_fixtures/require_location_fail.zbr:4: in 'half'"
smoke_run_fail test/fail_fixtures/raise_location_fail.zbr "Error at test/fail_fixtures/raise_location_fail.zbr:4: went wrong"
# GH-114: a def with a def-level `catch` checks its contract on every exit, and a
# contract clause inside a block is refused rather than dropped.
smoke_run_fail test/fail_fixtures/gh114_catch_require_fail.zbr "require failed at test/fail_fixtures/gh114_catch_require_fail.zbr:5: in 'run'"
smoke_run_fail test/fail_fixtures/gh114_catch_ensure_body_fail.zbr "ensure failed at test/fail_fixtures/gh114_catch_ensure_body_fail.zbr:7: in 'run'"
smoke_run_fail test/fail_fixtures/gh114_catch_ensure_clause_fail.zbr "ensure failed at test/fail_fixtures/gh114_catch_ensure_clause_fail.zbr:8: in 'run'"
smoke_run_fail test/fail_fixtures/gh114_catch_ensure_void_fail.zbr "ensure failed at test/fail_fixtures/gh114_catch_ensure_void_fail.zbr:10: in 'bump'"
smoke_tc_fail test/fail_fixtures/gh114_contract_in_block_fail.zbr "gh114_contract_in_block_fail.zbr:6:13: error: \`require\` is checked only at the top level of a def's body"
smoke_run test/gh114_catch_contract_test.zbr "body 105"
smoke_run test/gh114_catch_contract_test.zbr "clause 1"
smoke_run test/gh114_catch_contract_test.zbr "gh114: OK"
smoke_run test/gh117_struct_this_value_test.zbr "listed 9.0 4.0"
smoke_run test/gh117_struct_this_value_test.zbr "counter 3"
smoke_run test/gh117_struct_this_value_test.zbr "gh117: OK"
smoke_run test/gh118_split_empty_sep_test.zbr "ab [a][b]"
smoke_run test/gh118_split_empty_sep_test.zbr "utf8 3 true"
smoke_run test/gh118_split_empty_sep_test.zbr "commas [a][][b]"
smoke_run test/gh118_split_empty_sep_test.zbr "gh118: OK"
# GH-114: a type with an invariant and no `cue init` checks it whenever a value is built.
smoke_run_fail test/fail_fixtures/gh114_inv_struct_literal_fail.zbr "invariant failed at test/fail_fixtures/gh114_inv_struct_literal_fail.zbr:8: in 'Span2'"
smoke_run_fail test/fail_fixtures/gh114_inv_struct_named_fail.zbr "invariant failed at test/fail_fixtures/gh114_inv_struct_named_fail.zbr:7: in 'Span2'"
smoke_run_fail test/fail_fixtures/gh114_inv_except_fail.zbr "invariant failed at test/fail_fixtures/gh114_inv_except_fail.zbr:7: in 'Span2'"
smoke_run_fail test/fail_fixtures/gh114_inv_class_fail.zbr "invariant failed at test/fail_fixtures/gh114_inv_class_fail.zbr:7: in 'Acc'"
smoke_run_fail test/fail_fixtures/gh114_inv_generic_class_fail.zbr "invariant failed at test/fail_fixtures/gh114_inv_generic_class_fail.zbr:6: in 'Box'"
smoke_run_fail test/fail_fixtures/gh114_inv_dep_fail.zbr "invariant failed at test/fail_fixtures/gh114_inv_dep_span.zbr:7: in 'Span'"
smoke_run test/gh114_invariant_ctor_test.zbr "inv 2 4 7 5"
smoke_run test/gh114_invariant_ctor_test.zbr "gh114 inv: OK"
# BUG-502: a module is generated with the classes it can NAME, not every class compiled before it
smoke_run test/bug502_scope_test.zbr "bug502: 42 7"
smoke_run test/bug548_module_const_list_test.zbr "bug548: 0.25 0.5 y 2 42"

# sys.targetOs() / sys.targetArch() (2026-12-01): the expected words come from `uname`, the
# oracle outside the compiler, mapped to Zig's tag names. An unmapped host fails loudly.
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) _zt_os=windows;; Linux) _zt_os=linux;; Darwin) _zt_os=macos;; *) _zt_os="UNMAPPED-HOST-$(uname -s)";; esac
case "$(uname -m)" in x86_64|amd64) _zt_arch=x86_64;; aarch64|arm64) _zt_arch=aarch64;; *) _zt_arch="UNMAPPED-HOST-$(uname -m)";; esac
smoke_run test/sys_target_test.zbr "target: ${_zt_os} ${_zt_arch} str=true"
smoke_tc_fail test/fail_fixtures/sys_target_args_test.zbr "sys.targetOs takes no arguments, found 1"
smoke_tc_fail test/fail_fixtures/gh145_except_on_class_fail.zbr "gh145_except_on_class_fail.zbr:12:13: error: \`except\` on 'P', a class"
smoke_tc_fail test/fail_fixtures/gh152_branch_int_no_else_fail.zbr "gh152_branch_int_no_else_fail.zbr:6:5: error: branch on an integer has no \`else\`"
smoke_tc_fail test/fail_fixtures/gh152_branch_str_no_else_fail.zbr "gh152_branch_str_no_else_fail.zbr:6:5: error: branch on a str has no \`else\`"
smoke_tc_fail test/fail_fixtures/gh152_branch_guard_only_member_fail.zbr "gh152_branch_guard_only_member_fail.zbr:9:5: error: branch on 'Color' covers member 'red' only with a guarded arm"
smoke_tc_fail test/fail_fixtures/gh152_branch_struct_no_else_fail.zbr "gh152_branch_struct_no_else_fail.zbr:9:5: error: branch on a pattern of 'Point' has no \`else\`"
smoke_tc_fail test/fail_fixtures/gh156_log_level_word_fail.zbr "gh156_log_level_word_fail.zbr:4:9: error: 'loud' is not a level"
smoke_tc_fail test/fail_fixtures/gh156_log_output_word_fail.zbr "gh156_log_output_word_fail.zbr:4:9: error: 'stdot' is not a stream"
smoke_tc_fail test/fail_fixtures/gh160_orelse_plain_fail.zbr "gh160_orelse_plain_fail.zbr:7:13: error: \`orelse\` gives a fallback for a value that can be nil"
smoke_tc_fail test/fail_fixtures/gh161_print_csvtable_fail.zbr "gh161_print_csvtable_fail.zbr:4:11: error: \`print\` cannot show a \`CsvTable\`: it has no text of its own"
smoke_tc_fail test/fail_fixtures/gh161_interp_csvwriter_fail.zbr "gh161_interp_csvwriter_fail.zbr:4:21: error: a \`\${}\` hole cannot show a \`CsvWriter\`"
smoke_tc_fail test/fail_fixtures/gh161_list_csvtable_fail.zbr "gh161_list_csvtable_fail.zbr:4:11: error: \`print\` cannot show this value: it holds a \`CsvTable\`"
smoke_tc_fail test/fail_fixtures/gh161_print_progressbar_fail.zbr "gh161_print_progressbar_fail.zbr:5:11: error: \`print\` cannot show a \`ProgressBar\`: it has no text of its own"
smoke_tc_fail test/fail_fixtures/gh161_progressbar_method_fail.zbr "error: 'ProgressBar' has no method 'reset' (its methods: tick, done)"
smoke_tc_fail test/fail_fixtures/gh162_http_status_const_fail.zbr "gh162_http_status_const_fail.zbr:4:30: error: HttpResponse.new: 70000 is not an HTTP status (100..599)"
smoke_tc_fail test/fail_fixtures/gh162_http_status_ctor_fail.zbr "gh162_http_status_ctor_fail.zbr:3:26: error: HttpResponse.new: 99 is not an HTTP status (100..599)"
smoke_tc_fail test/fail_fixtures/gh166_json_strict_list_field_fail.zbr "gh166_json_strict_list_field_fail.zbr:9:25: error: Json.parseStrict on User: field 'tags' is"
smoke_tc_fail test/fail_fixtures/gh163_reflect_int_fail.zbr "gh163_reflect_int_fail.zbr:4:29: error: Reflect.className needs an object of a class, and this value is \`int\` -- Reflect.hostKind names the kind of any value"
smoke_tc_fail test/fail_fixtures/gh163_reflect_struct_fail.zbr "gh163_reflect_struct_fail.zbr:7:30: error: Reflect.fieldNames needs an object of a class, and this value is \`S\`, a struct"
smoke_tc_fail test/fail_fixtures/gh163_reflect_optional_fail.zbr "gh163_reflect_optional_fail.zbr:9:29: error: Reflect.className needs an object of a class, and this value is \`Plain?\`, an optional -- unwrap it first"
smoke_tc_fail test/fail_fixtures/gh163_reflect_list_fail.zbr "gh163_reflect_list_fail.zbr:4:30: error: Reflect.fieldTypes needs an object of a class, and this value is \`List(int)\`"
# GH-194, GH-195, GH-197..GH-199: what an extension (and a method) may not do, refused at -c.
smoke_tc_fail test/fail_fixtures/gh194_self_param_fail.zbr "gh194_self_param_fail.zbr:7:8: error: a parameter cannot be named 'self' -- it is the receiver's name in the generated code; rename it (e.g. \`me\`)"
smoke_tc_fail test/fail_fixtures/gh194_self_local_fail.zbr "gh194_self_local_fail.zbr:4:9: error: a local cannot be named 'self' -- it is the receiver's name in the generated code; rename it (e.g. \`me\`)"
smoke_tc_fail test/fail_fixtures/gh197_extend_qualified_fail.zbr "gh197_extend_qualified_fail.zbr:3:7: error: \`extend m_lib.Meter\`: an extension's target is a type of this module or a built-in, and 'm_lib.Meter' belongs to another module -- write a function that takes one (\`def f(x: m_lib.Meter)\`)"
smoke_tc_fail test/fail_fixtures/gh198_extend_redeclare_class_fail.zbr "gh198_extend_redeclare_class_fail.zbr:10:8: error: \`f\` is already a method of 'Q' -- an extension adds methods and cannot replace one; give this one another name"
smoke_tc_fail test/fail_fixtures/gh198_extend_redeclare_builtin_fail.zbr "gh198_extend_redeclare_builtin_fail.zbr:3:8: error: \`upper\` is already a method of 'str' -- an extension adds methods and cannot replace one; give this one another name"
smoke_tc_fail test/fail_fixtures/gh199_extend_struct_this_assign_fail.zbr "gh199_extend_struct_this_assign_fail.zbr:8:9: error: a field of \`this\` in an extension assigned (\`this.a\`): an extension receives a struct as a value, so a change could not reach the caller. Return a changed copy instead (\`return this except a = ...\`), or make the method the struct's own"
smoke_tc_fail test/fail_fixtures/gh195_extend_undefined_name_fail.zbr "gh195_extend_undefined_name_fail.zbr:5:31: error: undefined name: 'nosuchName'"
smoke_tc_fail test/fail_fixtures/gh195_extend_struct_closure_fail.zbr "gh195_extend_struct_closure_fail.zbr:8:46: error: a closure in a struct method cannot read \`this\` -- a struct is a value, and the closure would get a copy; bind what it needs to a local first (\`var n = .n\`)"
smoke_tc_fail test/fail_fixtures/gh22_static_init_instance_field_fail.zbr "gh22_static_init_instance_field_fail.zbr:5:27: error: a static's initialiser cannot read the instance field \`inst\` -- statics are set once for the class, with no instance; make \`inst\` static too, or compute the value where an instance exists"
echo ""
if [[ $FAIL -eq 0 ]]; then
    echo "selfhost smoke: $PASS/$((PASS + FAIL)) passed (infra-retries=$( [ -f "$ZBR_RUN_RETRY_FILE" ] && wc -l < "$ZBR_RUN_RETRY_FILE" | tr -d ' ' || echo 0))"
else
    echo "selfhost smoke: $PASS passed, $FAIL FAILED (infra-retries=$( [ -f "$ZBR_RUN_RETRY_FILE" ] && wc -l < "$ZBR_RUN_RETRY_FILE" | tr -d ' ' || echo 0))" >&2
    exit 1
fi
