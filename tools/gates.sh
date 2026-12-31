#!/usr/bin/env bash
# gates.sh — run the verification gates as a set, in the right order, with one
# summary line each and a non-zero exit if any fail.
#
# WHY THIS EXISTS
# ---------------
# The gates have genuinely different blind spots (CLAUDE.md explains each). Running
# them meant assembling an ad-hoc command line every time and remembering which set
# matters after which kind of change — which is precisely the sort of repetitive
# minutiae a script is better at than a person. The risk is not tedium, it is
# SKIPPING one: the gates that catch the most are the slowest and least automatic.
#
#   bash tools/gates.sh --static     # ~15s   — no build needed AT ALL
#   bash tools/gates.sh --fast       # ~2.5m  — everything except smoke + round-trip
#   bash tools/gates.sh              # 7-20m  — QUICK, the default. After any .zbr edit
#   bash tools/gates.sh --full       # 36-83m — before committing a codegen change
#   bash tools/gates.sh --daily      # 37-85m — ONCE A DAY: full + the excluded set
#   bash tools/gates.sh --v          # THE V BACKEND, alone -- a FOCUS set, not a rung
#   bash tools/gates.sh --list       # what each tier runs, and what it cannot see
#   bash tools/gates.sh --full --resume  # re-run a tier, SKIPPING gates that already
#                                    #   passed on this EXACT tree (see RESUME below)
#
# RESUME (2026-11-11, Sean: "a restart doesn't repeat sweeps")
# ------------------------------------------------------------
# Every PASS is recorded under a key for the exact state of the tree: HEAD, the diff
# against HEAD (staged + unstaged), every untracked file's content, the built compiler,
# `zig version`, the resolved n1-anchor commit, and the env vars that change verdicts
# (ZBR_VCACHE, ZBR_OCACHE, V, ZEBRA_LIBUI_PATH, LIBUI_BINDINGS). Each record also carries
# its gate's own registration (tier, label, expectation, argv), so editing one gate's line
# invalidates that gate alone. `--resume` skips a gate whose record matches BOTH; nothing
# else is ever skipped. It is EXPLICIT on purpose -- never inferred from what is on disk.
#
#   - Only a PASS is recorded. A FAIL, a gate KILLED at its ceiling, and a pinned gate
#     (XFAIL or not) always run again.
#   - A resumed gate prints RESUMED with the time and duration of the run that passed it,
#     and the terminal line says how many: `gates: N/M PASS (full, K resumed)`. A board
#     assembled from several runs is weaker evidence than one clean run, and it says so.
#   - The key is RE-CHECKED during the run (at most once a minute, after a gate passes)
#     and once more at the end. If the tree moved, every record THIS run wrote is
#     discarded and the board says which component moved: a pass measured on a tree that
#     changed under it is not a pass for either tree.
#   - The doctor preflight always runs; it is not a gate and is never skipped.
#   - Records live in ${ZBR_BS}-gates-resume/<key>/ (per checkout, BUG-521), pruned
#     after 7 days. GATES_RESUME_DIR overrides. GATES_RESUME_KEY_FILE is a TEST HOOK
#     (tools/tier_selfcheck.sh): the key is read from that file instead of the tree, and
#     the run says so loudly. No tier uses it.
#   - --v (the focus set) neither records nor resumes.
#   - QUICK, FULL and DAILY always record. --static and --fast record only with --resume:
#     the key cost ~75 s on a ~110 s --static (measured), for a tier nobody restarts.
#
# --v IS NOT ON THE LADDER (2026-10-30, Sean: "a tier with a V-specific focus"). Its gates
# need a V toolchain the ladder does not, and they answer a different question -- does the
# V backend still emit what V builds and what prints what the Zig build prints -- so they
# run ONLY under --v and no ladder tier counts or runs them. A ladder tier that silently
# grew a V dependency would refuse on every machine without V, which is most of them.
#
# THE TIERS ARE CUMULATIVE: each runs everything below it. So a gate documented as
# "QUICK tier" in CLAUDE.md is still run by QUICK — the lower tiers are SUBSETS, not
# a re-shuffle, and no existing tier label was falsified when they were added.
#
# THE LADDER IS CUT ON BUILD-DEPENDENCE, NOT ON SECONDS (2026-08-19)
# -----------------------------------------------------------------
# The obvious cut is by cost, and it is wrong. Timings are taken on a WARM tree, so a
# gate that measures 1s because the binaries happen to be current (ffi-lib,
# diag-columns) costs a full build on a cold one. A tier whose advertised cost stops
# being true exactly when you most want it — mid-edit, stale tree — is a tier that
# lies. Build-dependence is stable, derivable, and maps onto the real question:
#
#   --static  needs NO Zebra binary. If you edited docs, ledgers, or tools/, this is
#             not a cheap subset — it is COMPLETE coverage for that change.
#   --fast    needs the binary but runs no corpus-scale suite.
#   (default) adds smoke + round-trip, which are 99% of QUICK's wall clock.
#
# MEASURED, NOT ASSUMED. The classification was established by hiding
# zig-out/bin/zebra*.exe and running the candidates: all 12 static gates passed with no
# ZEBRA compiler present, and two controls (str-ownership, diag-columns) REFUSED — so the
# experiment can discriminate. "No compiler" means no Zebra build; zig-keywords still
# needs the ZIG TOOLCHAIN (it reads std/zig/tokenizer.zig, located via `zig env`), so
# re-running the experiment on a machine without zig on PATH will fail it for a reason
# that is not a classification error. `_static_purity_check` below re-derives the cheap half
# of that on every run; the hiding experiment is the stronger control, and re-running
# it by hand is the way to re-prove the boundary after adding a static gate.
#
# WHAT EACH TIER CANNOT SEE — the reason the ladder is not just a speed knob:
#   static : NOTHING here builds, emits, or runs the compiler. It cannot see a
#            miscompile, a crash, a wrong answer, or a build that does not link.
#            A green static tier says the TREE is consistent, not that it WORKS.
#   fast   : no test fixture is executed and the compiler is never round-tripped.
#            BUG-294 was found by the round-trip and by nothing else — a green smoke
#            suite says nothing about what the selfhost emits for the selfhost.
#   quick  : the corpus is never swept. Emitted Zig that fails to COMPILE, behaviour
#            that CHANGED, and selfhost↔bootstrap drift are all invisible here.
#   full   : --release/--turbo are covered, but the three items below are not.
#   daily  : GUI RENDERING, input, layout, resize and colours. No gate clicks a
#            button; six green gates once sat on top of three real GUI crashes.
#            Startup is covered (gui-scaffold); everything after it is not.
#
# THE THREE ITEMS THAT USED TO BE "RUN THESE DELIBERATELY" are the --daily tier as of
# 2026-08-19: fuzz/gramgen.py, tools/node_addon_test.sh, tools/gui_scaffold_check.sh.
# They are still excluded from FULL, so "gates green" keeps its precise meaning — but
# they now have a NAMED cadence instead of a paragraph asking someone to remember.
# NOT included: compile_check --bootstrap (retired with the bootstrap, 2026-09-16).
# escape_hatches_check was listed here while red; it is registered (static) since 2026-09-28.
#
# Record a green --daily run in CLAUDE.md's sweep table; the tier prints the line.

set -uo pipefail
# Where a FAILING gate's complete output is kept (the board shows only a tail). CI uploads
# this directory as an artifact; locally it is the first place to look after a red board.
# Per-checkout by default (BUG-521): the start-up `rm` below used to clear ANOTHER
# checkout's failure logs when two tiers ran in two trees.
GATES_LOG_DIR="${GATES_LOG_DIR:-}"


SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$SCRIPT_DIR/.." && pwd)"
source "$REPO/tools/scratch_paths.sh"   # BUG-521: per-checkout ${ZBR_BS}-* scratch
[ -n "$GATES_LOG_DIR" ] || GATES_LOG_DIR="${ZBR_BS}-gates-logs"
mkdir -p "$GATES_LOG_DIR" 2>/dev/null && rm -f "$GATES_LOG_DIR"/*.log 2>/dev/null || true
cd "$REPO"
source "$REPO/tools/zig_toolchain.sh"   # the PINNED zig (.zig-version), not the shared ~/.zvm/bin default

# -- THE TIER LADDER -----------------------------------------------------------
#
# CUMULATIVE: a tier runs every gate at its level and below. Adding the lower tiers
# therefore falsified no existing "QUICK tier" label anywhere in the docs — they are
# subsets, not a re-shuffle.
_level() {
    case "$1" in
        static) echo 1 ;;
        fast)   echo 2 ;;
        quick)  echo 3 ;;
        full)   echo 4 ;;
        daily)  echo 5 ;;
        v)      echo 99 ;;   # off the ladder: run only by --v (see the header)
        *)      echo 99 ;;
    esac
}

# How many gates THIS FILE registers at a tier. The expectation below is derived from
# the script's own text, so adding or removing a gate cannot leave a stale constant
# behind -- the same self-calibrating property the RAN-N-OF-M check has always had,
# now per-tier because the tiers are what select gates.
_count_tier() { grep -cE "^[[:space:]]*(run|pin)_$1 \"" "$0"; }

MODE="quick"
RESUME=0
_mode_arg=""
for _arg in "$@"; do
case "$_arg" in
    --resume) RESUME=1 ;;
    --static|--fast|--full|--daily|--v)
        if [[ -n "$_mode_arg" ]]; then
            echo "gates.sh: two tiers named ($_mode_arg and $_arg) -- name one" >&2; exit 2
        fi
        _mode_arg="$_arg"; MODE="${_arg#--}" ;;
    --list)
        # Print the whole leading comment block, however long it grows — a fixed
        # line range silently truncated the header (and then leaked shell code
        # into --list) the first time a gate was added.
        sed -n '2,/^[^#]/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'
        # THE COUNTS ARE COMPUTED, NEVER WRITTEN DOWN. The header used to carry a
        # hand-maintained "there are N gates in the QUICK tier" sentence; it once said
        # seven while twelve were registered. A number in prose has no referent, and the
        # doc-gen oracle attached to that one had NEVER RUN -- doc_lint scans *.md and
        # docs/*.md, not .sh. Deriving the counts here removes the claim instead of
        # instrumenting it.
        echo "TIERS (cumulative — each runs everything below it):"
        printf '  %-8s %5s %11s\n' "TIER" "GATES" "CUMULATIVE"
        _cum=0
        for _t in static fast quick full daily; do
            _n=$(_count_tier "$_t"); _cum=$(( _cum + _n ))
            printf '  %-8s %5d %11d\n' "$_t" "$_n" "$_cum"
        done
        printf '  %-8s %5d %11s\n' "v" "$(_count_tier v)" "(focus set: --v alone)"
        exit 0 ;;
    * ) echo "gates.sh: unknown option '$_arg' (try --static, --fast, --full, --daily, --v, --resume or --list)" >&2; exit 2 ;;
esac
done
if [[ $RESUME -eq 1 && "$MODE" == "v" ]]; then
    echo "gates.sh: --resume is not supported with --v (the focus set records nothing); run --v alone" >&2
    exit 2
fi

MODE_LEVEL=$(_level "$MODE")
# --v runs its own set and nothing from the ladder: level 0 puts every ladder gate above it.
[[ "$MODE" == "v" ]] && MODE_LEVEL=0

JOBS="${JOBS:-2}"
FAILED=()
PASSED=0
PINNED=0

# -- RESUME: pass records keyed to the exact tree (see the header) ---------------------
RESUMED=0
# Recording costs a tree-key computation at start, about once a minute, and at the end:
# measured 2026-11-11 on a loaded host as ~75 s added to a ~110 s --static (old 125/91 s,
# new 155/211 s, run alternately). Nobody restarts a two-minute tier, so --static and
# --fast record only when --resume is given; the tiers a restart is expensive for always do.
RECORDING=0
case "$MODE" in quick|full|daily) RECORDING=1 ;; esac
[[ $RESUME -eq 1 ]] && RECORDING=1
RESUME_ROOT="${GATES_RESUME_DIR:-${ZBR_BS}-gates-resume}"
TREE_KEY=""; KEY_DIR=""; _KEY_PARTS0=""; _last_keycheck=0; _RES_EARLIEST=""; TREE_MOVED=""
_REC_WRITTEN=()
_bin_stat=""; _bin_sha=""
# One "<component> <value>" line per thing a gate verdict can depend on. A component is a
# LINE, so a mismatch can be explained by name rather than as one opaque hash.
_key_parts() {
    if [[ -n "${GATES_RESUME_KEY_FILE:-}" ]]; then
        echo "test-hook $(cat "$GATES_RESUME_KEY_FILE" 2>/dev/null)"
        return
    fi
    echo "head $(git rev-parse HEAD 2>/dev/null)"
    echo "diff $(git diff HEAD --binary 2>/dev/null | sha1sum | cut -c1-40)"
    echo "untracked $(git ls-files --others --exclude-standard -z 2>/dev/null | xargs -0 -r sha1sum 2>/dev/null | sha1sum | cut -c1-40)"
    # The compiler binary is ~20 MB; hash it again only when its size or mtime moved.
    local b="" st=""
    for b in zig-out/bin/zebra.exe zig-out/bin/zebra; do [[ -f "$b" ]] && break; b=""; done
    if [[ -n "$b" ]]; then
        st="$(stat -c '%s %Y' "$b" 2>/dev/null)"
        if [[ "$st" != "$_bin_stat" ]]; then _bin_stat="$st"; _bin_sha="$(sha1sum "$b" | cut -c1-40)"; fi
        echo "compiler $_bin_sha"
    else
        echo "compiler none"
    fi
    echo "zig $(zig version 2>/dev/null)"
    local t; t="$(git tag -l 'n1-anchor-*' --sort=-creatordate 2>/dev/null | head -1)"
    echo "n1-anchor ${t:+$(git rev-parse "$t^{commit}" 2>/dev/null)}"
    echo "env ZBR_VCACHE=${ZBR_VCACHE-} ZBR_OCACHE=${ZBR_OCACHE-} V=${V-} ZEBRA_LIBUI_PATH=${ZEBRA_LIBUI_PATH-} LIBUI_BINDINGS=${LIBUI_BINDINGS-}"
}
# Re-derive the key; if the tree moved, stop recording and DISCARD this run's records.
_key_recheck() {
    [[ $RECORDING -eq 1 ]] || return 1
    local now; now="$(_key_parts)"; _last_keycheck=$SECONDS
    [[ "$now" == "$_KEY_PARTS0" ]] && return 0
    RECORDING=0
    TREE_MOVED="$(diff <(echo "$_KEY_PARTS0") <(echo "$now") | grep '^>' | awk '{print $2}' | sort -u | tr '\n' ' ')"
    local l
    for l in "${_REC_WRITTEN[@]}"; do rm -f "$KEY_DIR/$l.pass"; done
    printf '  \033[33m!!\033[0m    the tree CHANGED during this run (%s) -- %d pass record(s) from this run discarded; nothing more is recorded\n' \
           "${TREE_MOVED% }" "${#_REC_WRITTEN[@]}" >&2
    return 1
}
# _rec_pass <label> <gate-key> <seconds> <summary>
_rec_pass() {
    [[ $RECORDING -eq 1 ]] || return 0
    if (( SECONDS - _last_keycheck >= 60 )); then _key_recheck || return 0; fi
    printf '%s\n%s\n%s\n%s\n' "$2" "$(date '+%Y-%m-%d %H:%M')" "$3" "$4" > "$KEY_DIR/$1.pass" \
        && _REC_WRITTEN+=("$1")
}

# _run <tier> <label> <expected-substring-on-success> <command...>
#
# Call it through the run_<tier> wrappers below, never directly: the wrapper name is what
# `_count_tier` greps for, so a gate invoked any other way would RUN without being
# EXPECTED -- and the RAN-N-OF-M check would then report a mismatch blaming the wrong
# side. One registration form, one oracle.
#
# Prints the label BEFORE running and streams to a per-gate log, so a hang is
# visible immediately instead of after the fact. The first version captured with
# command substitution and printed only on completion — which meant a gate that
# hung looked exactly like a gate that was working, for 32 minutes. Also applies
# a per-gate timeout so a hang FAILS instead of blocking the suite forever.
_run() {
    local gate_tier="$1"; shift
    local label="$1"; shift
    local expect="$1"; shift
    # BELOW-TIER GATES DO NOT RUN AND ARE NOT COUNTED. Both halves matter: the
    # expectation is derived from the same tier tags, so a filter bug that skips a gate
    # surfaces as RAN N OF M rather than as a smaller, plausible-looking green board.
    # The V focus set: under --v ONLY its gates run; under a ladder tier they never do.
    if [[ "$MODE" == "v" ]]; then
        [[ "$gate_tier" != "v" ]] && return 0
    else
        [[ $(_level "$gate_tier") -gt $MODE_LEVEL ]] && return 0
    fi
    # RESUME. A pinned gate is never recorded or resumed: its whole point is to be run.
    local gkey=""
    if [[ -n "$KEY_DIR" && -z "${_PIN_TICKET:-}" ]]; then
        gkey="$(printf '%s\0' "$gate_tier" "$label" "$expect" "$@" | sha1sum | cut -c1-16)"
        local rec="$KEY_DIR/$label.pass"
        if [[ $RESUME -eq 1 && -f "$rec" && "$(sed -n 1p "$rec")" == "$gkey" ]]; then
            local r_when r_secs r_last
            r_when="$(sed -n 2p "$rec")"; r_secs="$(sed -n 3p "$rec")"; r_last="$(sed -n 4p "$rec")"
            printf '  %-16s ...' "$label" >&2
            printf '\r  %-16s ' "$label" >&2
            printf '\033[36mRESUMED\033[0m %-55s %ss\n' "${r_last:0:55}" "(${r_secs}s at $r_when)"
            [[ -z "$_RES_EARLIEST" || "$r_when" < "$_RES_EARLIEST" ]] && _RES_EARLIEST="$r_when"
            PASSED=$((PASSED + 1)); RESUMED=$((RESUMED + 1))
            return
        fi
    fi
    local out rc log t0 t1
    log="$(mktemp -t gate-XXXXXX)"
    t0=$SECONDS
    # Announce BEFORE running and leave the line open, so an in-progress gate is
    # visibly in progress. stderr so it survives a caller piping stdout.
    printf '  %-16s ...' "$label" >&2
    # CEILING RAISED 2700 -> 5400 on 2026-08-26, from measurement rather than comfort.
    # Two DIFFERENT gates hit 2700 s in two days, both on an IDLE machine, both passing
    # when run alone: `smoke` (08-23) and `divergence` (08-26). Standalone divergence then
    # measured 2467 s against a history of 1454-1813 s -- 8.6% of headroom, which the
    # tier's own load is enough to erase.
    #
    # The gates that grew are the zig-build-heavy ones (output_sweep 1016->1719,
    # full_sweep 726->1251, divergence 1491->2467) while `smoke`, which shells out least,
    # got FASTER in the same run. So this is not a machine-wide slowdown, and 5400 is not a
    # guess at one: it is ~2x the slowest observed run, the same ratio 2700 gave back when
    # the heavy gates ran ~1400 s.
    timeout "${GATE_TIMEOUT:-5400}" "$@" >"$log" 2>&1; rc=$?
    t1=$((SECONDS - t0))
    out="$(cat "$log")"
    # KEEP THE FULL OUTPUT OF A FAILING GATE. The board shows 8 failing lines and a
    # 12-line tail; a regression list longer than 12 is CUT, and what survives is the
    # alphabetical END of it -- which reads as a pattern ("the u..z tests broke") when it
    # is an artefact of the cut. On the 2026-09-12 CI full run that was the only evidence
    # left of full_sweep and examples_sweep, and it was the wrong evidence. Same rule as
    # zig_build_lib: a gate that classifies a failure must keep the failure's own account.
    if [[ $rc -ne 0 ]]; then
        mkdir -p "$GATES_LOG_DIR" 2>/dev/null && cp "$log" "$GATES_LOG_DIR/$label.log" 2>/dev/null || true
    fi
    rm -f "$log"
    printf '\r  %-16s ' "$label" >&2
    if [[ $rc -eq 124 ]]; then
        # "HANG" was the wrong word and it cost real diagnosis time: divergence was
        # killed at the ceiling while running FINE, and the board asserted it had hung.
        # A gate killed at its limit and a gate stuck in a loop are DIFFERENT claims, and
        # only one of them is knowable from here -- so state what is known and name the
        # discriminator instead of asserting the alarming reading.
        printf '\033[31mKILLED\033[0m at the %ss ceiling - SLOW or hung, this cannot tell which.\n' "${GATE_TIMEOUT:-5400}"
        printf '                   re-run it alone: a hang stays stuck, a slow gate finishes.\n'
        FAILED+=("$label(killed-at-ceiling)")
        [[ -n "$KEY_DIR" ]] && rm -f "$KEY_DIR/$label.pass"
        return
    fi
    local last
    # `grep -a` is load-bearing. Several tools print a UTF-8 em-dash, which Windows
    # mangles into a byte grep treats as binary -- it then prints "Binary file (standard
    # input) matches" INSTEAD of the summary, and that is what the `registration` gate's
    # line said on the board for its whole life. A gate whose result is unreadable is one
    # step from a gate nobody reads.
    last="$(echo "$out" | grep -a -vE '^[[:space:]]*$' | tail -1)"
    # THE rc CONJUNCT IS LOAD-BEARING, not belt-and-braces. `grep -qF "0 hazard"` also
    # matches "10 hazard(s)" -- and "0 stale" matches "10 stale", "20 stale", and so on.
    # Every count-shaped expectation here has that property. It is sound today only
    # because each of those tools exits non-zero when its count is non-zero.
    #
    # So: a NEW gate whose tool reports a count but exits 0 regardless would pass this
    # matcher while reporting failures. If you add one, either make it exit non-zero or
    # give it an expectation that is not a count prefix.
    # A SUBSTRING TEST, NOT `echo "$out" | grep -qF` (2026-12-11). Under `set -o pipefail`
    # that pipeline FAILS when it matches early: grep -q exits at the first match, echo is
    # killed writing the rest (SIGPIPE, 141), and pipefail reports the pipeline as "no
    # match". The FULL tier on f383e22 printed `smoke FAIL  selfhost smoke: 1566/1566
    # passed` with smoke exiting 0, because `bug477_passed_closure_test_run` put "passed"
    # 223 lines before the end. It depends on how much is left unread when grep exits, so
    # it was timing-dependent at 13 KB and is certain past a pipe buffer.
    local ok=0
    if [[ $rc -eq 0 ]] && { [[ -z "$expect" ]] || [[ "$out" == *"$expect"* ]]; }; then ok=1; fi
    # A PINNED gate is one known to be RED, with a ticket. It still RUNS and is still
    # PRINTED -- the alternative (leave it out of every tier and write a paragraph asking
    # someone to remember) is what let `zig build test` sit broken for months (BUG-279)
    # and what let node-addon regress unnoticed between 2026-08-04 and 08-19. And it
    # FAILS THE TIER WHEN IT STARTS PASSING, because a pin that has come good is a
    # registration nobody updated -- the same signal an @boundary-pending probe gives.
    if [[ -n "${_PIN_TICKET:-}" ]]; then
        if [[ $ok -eq 1 ]]; then
            printf '\033[31mPIN OK\033[0m %-58s %ss\n' "PASSES now — retire the pin ($_PIN_TICKET)" "$t1"
            FAILED+=("$label(pin-now-passes)")
        else
            printf '\033[33mXFAIL\033[0m %-58s %ss\n' "known red, pinned to $_PIN_TICKET" "$t1"
            PINNED=$((PINNED + 1))
        fi
        return
    fi
    # CACHE COUNTS ON THE BOARD (2026-09-26). A gate answering from the verdict or output
    # cache prints its hit/miss counts at the END of its line -- past the 58 characters the
    # board shows, and a passing gate's full log is not kept. So a tier reported green with
    # no sign that most of its answers came from memory. Pull the counts out and put them
    # INSIDE the visible width: `[cache 480h/12m]` (plus `/3x` for emit-mismatches).
    shown="${last:0:58}"
    cnote="$(echo "$out" | grep -aoE '(zig-verdict|output)-cache: [0-9]+ hit / [0-9]+ miss( / [0-9]+ emit-mismatch)?' | tail -1 \
             | sed -E 's#.*cache: ([0-9]+) hit / ([0-9]+) miss( / ([0-9]+) emit-mismatch)?#\1h/\2m/\4x#; s#/x$##')"
    # The prefix shrinks to fit the note, so the note itself is never the part cut off.
    [[ -n "$cnote" ]] && shown="${last:0:$((58 - ${#cnote} - 9))} [cache $cnote]"
    if [[ $ok -eq 1 ]]; then
        printf '\033[32mPASS\033[0m  %-58s %ss\n' "${shown:0:58}" "$t1"
        PASSED=$((PASSED + 1))
        [[ -n "$gkey" ]] && _rec_pass "$label" "$gkey" "$t1" "$last"
    else
        printf '\033[31mFAIL\033[0m  %-58s %ss\n' "${shown:0:58}" "$t1"
        FAILED+=("$label")
        [[ -n "$KEY_DIR" ]] && rm -f "$KEY_DIR/$label.pass"
        # THE FAILING LINES FIRST, then the tail. `tail -12` alone reliably HIDES the
        # answer for any gate whose output is long: smoke prints 335 PASS lines, so a
        # single failure scrolls past and the board shows twelve PASSes underneath the
        # word FAIL. Observed 2026-08-15 — a smoke fixture failed in-tier, passed on
        # rerun, and could not be NAMED because the runner had dropped it. A gate that
        # reports a failure without saying which is one investigation longer than needed.
        echo "$out" | grep -aiE '^[[:space:]]*(FAIL|✗|error:)' | head -8 | sed 's/^/      ! /'
        echo "$out" | tail -12 | sed 's/^/        /'
        [[ -f "$GATES_LOG_DIR/$label.log" ]] && printf '        (full output kept: %s, %s lines)\n' "$GATES_LOG_DIR/$label.log" "$(wc -l < "$GATES_LOG_DIR/$label.log" | tr -d ' ')"
    fi
    # NEAR-CEILING WARNING. The runner knew divergence had taken 91% of its ceiling and
    # said nothing until the run that failed -- the first signal was the loudest one, with
    # no warning shot. UNGIT "nothing withheld": surface it while the gate is still GREEN.
    local _ceil=${GATE_TIMEOUT:-5400}
    if [[ $t1 -gt $(( _ceil * 80 / 100 )) ]]; then
        printf '  \033[33m!!\033[0m    %s took %ss of the %ss ceiling (>80%%) - raise it or split the gate\n' \
               "$label" "$t1" "$_ceil"
    fi
}

run_static() { _PIN_TICKET=""; _run static "$@"; }
run_fast()   { _PIN_TICKET=""; _run fast   "$@"; }
run_quick()  { _PIN_TICKET=""; _run quick  "$@"; }
run_full()   { _PIN_TICKET=""; _run full   "$@"; }
run_daily()  { _PIN_TICKET=""; _run daily  "$@"; }
# THE --v FOCUS SET HAS ITS OWN CEILING, 14400 s (2026-12-28), from measurement: v-check ran
# 7234 s ALONE (335 rows, VJOBS=2, host at 161% of nominal at the start) and was killed at
# 5400 s earlier the same day with load beside it. 14400 is ~2x the slowest observed run, the
# ratio the 5400 default was set by. An explicit GATE_TIMEOUT still wins.
run_v()      { _PIN_TICKET=""; local GATE_TIMEOUT="${GATE_TIMEOUT:-14400}"; _run v      "$@"; }
# pin_<tier> <label> <ticket> <expect> <cmd...> -- a gate KNOWN to be red, with a ticket.
pin_daily()  { local l="$1" t="$2"; shift 2; _PIN_TICKET="$t"; _run daily "$l" "$@"; _PIN_TICKET=""; }

# -- THE STATIC TIER IS ONLY HONEST IF ITS GATES REALLY NEED NO COMPILER ----------------
#
# --static claims its gates need no Zebra binary, and that claim decays silently: a lint
# that later grows an "emit this and check it" leg would still be REGISTERED as static,
# would fail confusingly on a tree with no build, and -- worse -- would measure a STALE
# compiler on a tree doctor would have refused, because --static downgrades doctor's
# refusal to a warning.
#
# So the boundary is re-derived on every run rather than remembered. This is the cheap
# half of the experiment that established it (hide zig-out/bin/zebra*.exe, run the
# candidates, watch two controls refuse); the hiding experiment remains the stronger
# control and is the right thing to re-run by hand when adding a static gate.
_static_purity_check() {
    local pat='zig-out|zebra(-bootstrap)?\.exe|zig build'
    # CONTROL FIRST: a known build-dependent tool MUST trip the detector. Without this, a
    # broken pattern reports every gate pure -- the reassuring answer, which is the
    # direction instrument failures always point.
    if ! grep -qE "$pat" "$REPO/tools/str_ownership_extract.py"; then
        echo "gates.sh: REFUSING - the static-purity control stopped firing." >&2
        echo "  tools/str_ownership_extract.py is build-dependent and must match; the" >&2
        echo "  detector is broken, so its verdict on the static tier means nothing." >&2
        exit 2
    fi
    local impure="" line tool
    while read -r line; do
        tool=$(echo "$line" | grep -oE '(tools|fuzz)/[A-Za-z0-9_]+\.(py|sh)' | tail -1)
        [[ -z "$tool" ]] && continue
        grep -qE "$pat" "$REPO/$tool" && impure="$impure $tool"
    done < <(grep -E '^[[:space:]]*(run|pin)_static "' "$0")
    if [[ -n "$impure" ]]; then
        echo "gates.sh: REFUSING - gate(s) registered as static reference the compiler:$impure" >&2
        echo "  Either move the registration to run_fast, or the --static tier is lying" >&2
        echo "  about needing no build (and doctor's refusal is being downgraded for it)." >&2
        exit 2
    fi
}
_static_purity_check

# Preflight: a gate result is only meaningful if it measured the right compiler.
# doctor exits 1 on states that make results LIE (chiefly stale generated .zig,
# i.e. you would be testing the OLD compiler — see BUG-210).
#
# --static IS THE ONE EXCEPTION, and it is a deliberate choice rather than an oversight.
# Everything doctor refuses for is about the BINARY being wrong or unbuildable, and no
# static gate reads the binary -- which is not an assertion here, it is what
# _static_purity_check has just finished verifying, with a control. Refusing would deny
# the fast tier exactly when it is most useful (mid-edit, generated .zig stale, nothing
# rebuilt yet), which is the state a doc or tools/ change leaves the tree in every time.
#
# The warning is printed LOUDLY rather than swallowed: a downgrade nobody sees is how a
# refusal turns into a habit of ignoring it.
if ! bash "$SCRIPT_DIR/doctor.sh" >"${ZBR_BS}-gates-doctor.log" 2>&1; then
    if [[ "$MODE" == "static" ]]; then
        echo "gates.sh: WARNING — doctor says this tree cannot be trusted for BUILD results:" >&2
        grep -E "WRONG" "${ZBR_BS}-gates-doctor.log" >&2 || tail -5 "${ZBR_BS}-gates-doctor.log" >&2
        echo "  Continuing anyway: no --static gate reads the compiler (purity-checked above)." >&2
        echo "  Any tier above static WILL refuse until this is fixed — run: bash tools/doctor.sh --fix" >&2
        echo >&2
    else
        echo "gates.sh: refusing to run — the tree is in a state where results cannot be trusted:" >&2
        grep -E "WRONG" "${ZBR_BS}-gates-doctor.log" >&2 || cat "${ZBR_BS}-gates-doctor.log" >&2
        exit 1
    fi
fi

echo "gates: $MODE (JOBS=$JOBS)"
bash "$SCRIPT_DIR/sysload.sh" 2>/dev/null | sed 's/^/  /'
if [[ $RECORDING -eq 1 ]]; then
    mkdir -p "$RESUME_ROOT"
    find "$RESUME_ROOT" -mindepth 1 -maxdepth 1 -type d -mtime +7 -exec rm -rf {} + 2>/dev/null
    _KEY_PARTS0="$(_key_parts)"; _last_keycheck=$SECONDS
    TREE_KEY="$(echo "$_KEY_PARTS0" | sha1sum | cut -c1-16)"
    KEY_DIR="$RESUME_ROOT/$TREE_KEY"
    mkdir -p "$KEY_DIR" && echo "$_KEY_PARTS0" > "$KEY_DIR/MANIFEST"
    [[ -n "${GATES_RESUME_KEY_FILE:-}" ]] && \
        echo "  !! TEST HOOK: the tree key is read from GATES_RESUME_KEY_FILE, not from the tree" >&2
    if [[ $RESUME -eq 1 ]]; then
        _nrec=$(find "$KEY_DIR" -maxdepth 1 -name '*.pass' 2>/dev/null | wc -l | tr -d ' ')
        echo "  resume: tree key $TREE_KEY has $_nrec recorded pass(es); matching gates are skipped"
        if [[ "$_nrec" -eq 0 ]]; then
            # Say WHY nothing matched: name what differs from the newest record set.
            _prev="$(ls -dt "$RESUME_ROOT"/*/ 2>/dev/null | while read -r d; do
                       [[ "${d%/}" == "$KEY_DIR" ]] && continue
                       ls "$d"*.pass >/dev/null 2>&1 && { echo "${d%/}"; break; }; done)"
            if [[ -n "$_prev" && -f "$_prev/MANIFEST" ]]; then
                echo "  resume: the newest record set ($(basename "$_prev")) was for a tree that differs in:" \
                     "$(diff "$_prev/MANIFEST" "$KEY_DIR/MANIFEST" | grep '^>' | awk '{print $2}' | sort -u | tr '\n' ' ')"
            else
                echo "  resume: no records exist for any tree yet -- every gate runs"
            fi
        fi
    else
        echo "  (passes are recorded under tree key $TREE_KEY; after a red run, --resume re-runs only the rest)"
    fi
fi
echo

run_static "fallthrough"    "0 hazard"  python tools/lint_fallthrough.py
# The only gate aimed at OUR OWN TOOLING rather than at Zebra code. Five bugs in
# tools/mutation_check.py in two days, none of which crashed or exited non-zero -- every
# one produced a plausible wrong number and two were published. It refuses to report
# clean if its own controls stop firing, and `--rev <sha>` re-derives what it would have
# said on the commit that shipped the bugs.
run_static "hazard-lint"    "0 hazard"  python tools/hazard_lint.py
# The docs' CHECKABLE claims. Most of what they assert needs a human; the machine-checkable
# minority is the part that rots fastest, because it is exactly what changes when a tool is
# renamed or retired. Append-only records (BUGS.md, the journal) are reported but not gated
# -- an old entry naming a since-deleted tool is accurate history, not a defect.
run_static "doc-lint"       "0 stale"   python tools/doc_lint.py --quiet
run_static "keyword-coverage" "0 NEW"  python tools/lint_keyword_coverage.py
run_fast "doc-example"    "0 NEW"     python tools/doc_example_check.py --quiet
# QUICKSTART §1.5's Loud table: every Python habit it lists is refused by `zebra -c` with the
# message it quotes (one probe per row in tools/fixtures/loud_table/). It went stale twice
# (BUG-917) because a table row is prose and nothing ran it.
run_fast "loud-table"     "CLEAN:"    python tools/loud_table_check.py
# (`grammar-export` sat here 2026-08-04 .. 2026-09-16: grammar.txt was GENERATED from the
# bootstrap's Earley rule table, src/ZebraGrammar.zig, and the gate asserted the document
# matched the table. The table left with the bootstrap -- sunset Step 3 -- so grammar.txt
# is FROZEN at the last export; the selfhost parses by hand and has no rule table to
# derive from. fuzz/gramgen.py still reads it. tools/attic/grammar_export.py.)
# The STABLE SURFACE (keywords, CLI, namespaces + static members, builtin receiver methods),
# derived from the compiler's own tables into docs/SURFACE.md. Same shape as grammar-export:
# the compiler is the authority, the document is generated, and a diff is a surface change
# that needs a deliberate --write. This is the 1.0 stability promise as a gate (2026-09-14).
run_static "surface-freeze" "matches"    python tools/surface_inventory.py --check
# The VS Code extension's grammar colours exactly the compiler's keywords (2026-12-08: it had not
# moved since July, missed `yield`, and coloured 25 retired words). Oracle: zbr_vocab, as above.
run_static "vscode-grammar" "CLEAN:"     python tools/vscode_grammar_check.py

# BUG-279: the ZIG-side test binaries (unit + integration), which were in NO tier and
# NOT in CLAUDE.md's uncovered table either -- the one state that table exists to make
# impossible. Three unrelated failures sat on committed code as a result, and two of
# them were hiding STALE TESTS asserting removed syntax.
# (`zig-test` sat here 2026-08-09 .. 2026-09-16 -- BUG-279: the bootstrap's Zig unit
# and integration tests, run via `zig build test-zig`. The code they tested is gone,
# sunset Step 3; the compiler's own tests are the .zbr fixtures smoke runs.
# tools/attic/zig_test_check.sh.)
run_quick "smoke"          "passed"    bash tools/selfhost_smoke.sh
run_quick "round-trip"     "PASS"      bash tools/bootstrap_check.sh
# The only gate that RUNS emitted output, hence the only one that can see BUG-221 —
# and the only one that would notice if the default silently stopped being the split
# runtime, since every other gate is happy either way.
run_fast "runtime-module" "all checks pass" bash tools/runtime_module_check.sh
# #4: `-c` is front-end-only and deliberately incomplete. This gates the CONTRACT —
# that valid code passes both modes, a front-end error fails both, and the asymmetry
# --help promises ACTUALLY EXISTS (witnesses that pass -c and fail --check-full).
# It also guards the speed, so `-c` silently starting to invoke zig again fails here.
run_fast "check-mode"     "all checks pass" bash tools/check_mode_check.sh
# BUG-266: the last link in the FFI chain — a `use` resolving to a PREBUILT library
# (.lib/.a), which is the shape a real third-party dependency actually takes. No
# compile-only gate can witness this: they build with -fno-emit-bin and never link, so
# an extern that resolves to nothing passes them. Builds its own library at check time
# rather than committing a binary to the corpus, and carries a negative control (remove
# the library, the value must stop appearing) so a pass cannot be incidental.
run_fast "ffi-lib"        "checks pass"     bash tools/ffi_lib_check.sh
run_fast "bug302-control" "all legs pass"  bash tools/bug302_infra_retry_check.sh
# The zig VERDICT CACHE in zig_build_lib.sh answers for full_sweep / compile_check /
# divergence from memory when the emitted files are unchanged. A cache fails by LYING, so
# this attacks it with a stub zig: a changed dep, a new zig and an infra error must MISS.
run_fast "verdict-cache" "all 11 legs pass"  bash tools/verdict_cache_check.sh
# The walker-drift gate. A function searching the Expr tree for a name is only correct
# if it descends into every variant that HOLDS expressions; miss one and it silently
# answers "not used" for a whole construct, which surfaces as a Zig error in code the
# user wrote correctly (BUG-260, BUG-267). This class was declared retired once already
# by hand ("BUG-169 retirement") and came back twice, because the failure is not
# forgetting a variant — it is writing down that a variant holds nothing. The oracle is
# Ast.zbr itself, so the answer is derived rather than remembered.
# NOTE the expectation is "0 finding" and that is a count PREFIX — sound only because
# the tool exits non-zero under --gate when findings exist (see run()'s warning above).
run_static "expr-walker"    "0 finding"       python tools/lint_expr_walkers.py --gate
# Two agents allocate bug numbers from the same ledger, and collided TWICE on
# 2026-08-06 (BUG-260, BUG-269). doc_lint D4 cannot see it: it checks that a cited
# BUG-NNN RESOLVES, and a duplicate resolves twice over — so a collision leaves D4
# more satisfied, not less. Also gates the allocator line, because a "Last bug number"
# that lags is not a stale fact, it is the NEXT collision already scheduled.
run_static "bug-numbers"    "0 NEW"           python tools/lint_bug_numbers.py --gate
# A reserved word costs every user the right to name a thing with it, and that cost is
# invisible until someone hits it — at which point it looks like a compiler bug. `aspect`
# sat reserved for a feature that was never built, blocking a real DB column name and
# forcing a keyword-rename shield in another project, until 2026-08-09. The audit that
# found it also turned up `expect` and `lock`, which nobody had flagged, and cleared
# `cue`/`vari`, which had been guessed at — two guesses wrong in opposite directions,
# which is the argument for a lint over a memory. Baselined; fails only on NEW words.
run_static "reserved-words" "0 NEW"           python tools/lint_reserved_words.py --gate
# The mirror image of reserved-words: a word Zebra does NOT reserve but ZIG does
# (align, volatile, opaque, packed, noalias, anyframe). The user may legally name a
# field with one, so codegen has to escape it as @"name" on the way out. emitName
# always did; the FIELD paths never called it, and nine emit sites were involved —
# five of which reading the source did not find. Emits the fixture and reports any
# keyword left BARE outside a string literal, which needs no allow-list: an
# allow-list here would be the same hand-maintained oracle that caused the bug.
# Its coverage IS the fixture — see BUG-281, where it passed the bootstrap while
# three further emit families were broken in it.
run_fast "keyword-ident"  "escaped in every" bash tools/keyword_ident_check.sh
# And the ORACLE behind keyword-ident: `isZigKeyword` decides which words get escaped,
# it exists twice (bootstrap + selfhost), and both copies were hand-written. The receipt
# is not the 12 keywords they were missing — every one of those is also a Zebra keyword,
# so nothing was reachable. It is the 3 they still carry that Zig 0.16 no longer HAS
# (async, await, usingnamespace): the list already drifted across a version bump with
# nothing noticing. Compares both copies against Zig's own std/zig/tokenizer.zig table,
# found through `zig env`. The only gate here that reads the Zig INSTALLATION, so it
# prints the version it judged against.
run_static "zig-keywords"   "cover all"        python tools/lint_zig_keywords.py
# A diagnostic that cannot say WHERE is delivered half-finished, and `file:8:0` is not
# "unknown" -- it is a plausible coordinate that is simply wrong, defeats caret rendering,
# and sends an editor to the wrong place. THREE bugs of exactly this shape were fixed in
# two days (BUG-284 zig literals, BUG-249 this/nil/result, BUG-121 checkExpr) and every
# one was found by a person reading output: a golden-output gate does not assert positions
# and a compile gate cannot see them. Candidate set DERIVED from the smoke suite's own
# must-fail registrations; baselined, so only NEW position-less diagnostics fail.
run_fast "diag-columns"   "0 NEW"           python tools/lint_diag_columns.py
# §28e: docs/design/str_ownership.md is DERIVED from real emit, so a codegen change that flips
# a borrow into an own (or the reverse) makes the shipped table wrong while it still
# carries a "GENERATED" banner vouching for it. One emit; cheap.
run_fast "str-ownership"  "is current" python tools/str_ownership_extract.py --check
# A1 (testing_strategy.md): SQLite's "a regression test for every reported bug", as a lint
# rather than a habit. Fails only on NEW debt — the backlog is baselined — and counts a
# fixture as real only if something actually RUNS it. Static; instant.
run_static "bug-fixture"    "gate PASS" python tools/bug_fixture_check.py --gate
# BUG-243: a corpus file that nothing registers AND that has never been sweep-clean
# is invisible to every gate -- full_sweep baselines the pass set, so a file that has
# never passed cannot make it red. Fifteen files were found in that state, two of them
# regression fixtures that had never run. Baselined like bug-fixture: fails on NEW debt.
run_static "registration"   "0 NEW"    python tools/registration_check.py
# A4: `unreachable` is UB in ReleaseFast, which is what `zebra --release` ships. Every
# gate here runs Debug, where it traps cleanly — so this hazard is invisible to all of
# them and live only in what users distribute. A static lint is the only witness.
run_static "oom-unreachable" "0 hazard" python tools/lint_oom_unreachable.py
# The section-drift lint (refuter, 2026-09-09): every `.@"fn"` dispatch line in a GUI
# section must have a byte-identical twin in the preamble. Three copies of one dispatch
# had drifted twice before anyone wrote the one-line check.
run_static "fn-twins"       "0 drift"  python tools/lint_fn_twins.py
# The GUI-surface drift check (2026-09-23): the preamble's GUI region is REPLACED by a
# section per native backend, so GuiContext's verbs, the backend table, the `_gui_*` helpers
# CodeGen emits and TypeChecker's guiMethodKnown are four hand-kept copies of one surface.
# Its first run found `beginTabs` missing from the stub (a tabs program failed inside zig on
# the DEFAULT backend); `_gui_set_clipboard_text` had been the same shape a day earlier.
run_static "gui-surface"    "all checks pass" python tools/gui_surface_drift.py
run_static "root-clean"     "0 compiled" bash tools/root_clean_check.sh
# escape-hatches (2026-09-28): no NEW `std.heap.page_allocator` use in the runtime without a
# reviewed baseline bump -- each one is state that outlives the program arena. It sat outside
# every tier while red on a review owned elsewhere (BUG-279 leg 3); that review moved the
# baseline to 77 and it is green. Reads the preamble only. Red-checked by adding one use.
run_static "escape-hatches" "OK"         bash tools/escape_hatches_check.sh
# BUG-501 Phase 0: emitted code names a container only through _ZbrList / _ZbrMap /
# _ZbrAutoMap, so Phase 1 changes definitions, not emit sites.
run_static "container-spelling" "0 raw" python tools/lint_container_spelling.py
# typeinfo-fields (2026-11-28, BUG-808): a @typeInfo field 0.16 and 0.17 spell differently
# (`fields`/`params`) is read only inside an @hasField branch. _zbr_val_eql read it bare and
# failed under 0.17, unseen because generic runtime code is analysed only when a program
# instantiates it. Red-checked with the preamble at 96230ae.
run_static "typeinfo-fields" "0 unguarded" python tools/lint_typeinfo_fields.py
# (`decl-exhaustive` sat here 2026-08-26 .. 2026-09-16, BUG-103's pin: no `else => {}`
# in the bootstrap's Ast.Decl switches. Oracle and subject were both src/*.zig; gone with
# it, sunset Step 3. The selfhost's `branch` over Decl is checked by lint_fallthrough and
# by the compiler's own exhaustiveness rule. tools/attic/lint_decl_exhaustive.py.)
# A3: the boundary-value suite. The ONLY gate here whose expectations were written from
# INTENT rather than recorded from behaviour — output_sweep is a golden baseline and so
# can never find something that was wrong on day one. 47 probes (timing: see CLAUDE.md), and it found  <!-- doc-gen: 47 = bash tools/corpus_ls.sh test/boundary | wc -l | tr -d ' ' -->
# BUG-230/231/232 on its first run. Probes marked @boundary-pending pin known-broken
# behaviour deliberately and will FAIL when their ticket is fixed; that is the signal to
# rewrite them, not to re-baseline.
run_fast "boundary"       "0 fail"   bash tools/boundary_check.sh
run_fast "stream-sep"     "PASS"     bash tools/stream_check.sh
run_fast "cli-surface"   "PASS"     bash tools/cli_check.sh
run_fast "lsp-smoke"     "passed"   python tools/lsp_server_smoke.py
# `zebra lsp` sees the `use` graph (modules a document uses + same-dir dependents) from
# disk, not only open documents -- references / definition / rename across files with
# ONE file open. Found by zebra-ide's rename_workspace_test, 2026-09-08.
run_fast "lsp-workspace" "passed"   python tools/lsp_workspace_smoke.py
run_fast "debug-map"     "passed"   bash tools/debug_map_check.sh
# THE LIBUI PIN (2026-09-25): is the zig-libui-ng commit the compiler pins USABLE by a
# stranger -- main.zbr and the generated main.zig agree, the commit is PUBLISHED on the
# public repo, and every binding the libui section references exists there. On
# 2026-09-25 every libui_ng program failed to build for anyone without ZEBRA_LIBUI_PATH
# (the pin had been silently reverted twice, and the section used unpushed bindings)
# while every gate passed: `libui-section` and zebra-ide's check.sh compile the LOCAL
# checkout, never the pin. Needs network (or LIBUI_REPO=<a clone>); REFUSES, never
# passes, when it cannot fetch.
run_fast "libui-pin"     "PASS"     python tools/libui_pin_check.py
# The coverage-map gate (2026-09-23): `--coverage` is our own instrumentation and nothing
# else reads zebra-coverage.json. The oracle is the probe's own `# cov:` labels, never the
# compiler; the probe ends in sys.exit and carries a dep module, so a skipped flush or an
# unattached dep record goes red.
run_fast "coverage-map"  "passed"   bash tools/coverage_check.sh
# The census gate (2026-10-23, memory_model.md §3 item 6): `--census` counts allocations by
# source line and allocating function. Same oracle discipline as coverage-map -- the probe's
# `# cens:` labels -- plus the property a census lives or dies by: an allocation after a call
# returns is charged to the CALLER's line. Leg 2: without the flag nothing is reported and
# sys.memStats()'s census fields read -1 (unmeasured), never 0.
run_fast "census"        "passed"   bash tools/census_check.sh
# BUG-619: sys.readLine / sys.readBytes must read stdin through the buffer. They took one read
# per BYTE (10 MB in 18.5 s, --release too) and no gate fed a program more than a few bytes of
# stdin. Correctness from the input bytes, plus 4 MB in under 1.5 s (3.84 s before the fix).
run_fast "stdin-read"    "passed"   bash tools/stdin_read_check.sh
# GH-69: Dir.tryDeleteAll answers true only when NOTHING is left at the path. A file the system
# will not remove (held open without delete sharing on Windows, in a read-only directory
# elsewhere) answered true on both routes: "absent" was asked of a directory. The Zig route
# here; `V=<v.exe> bash tools/try_delete_held_check.sh --v` runs the V route by hand.
run_fast "try-delete-held" "2/2"    bash tools/try_delete_held_check.sh
# GH-171: the empty path names nothing. On Windows it was the working directory, and
# Dir.deleteAll("") emptied it. Each call runs in a scratch directory with a sentinel file.
run_fast "empty-path"      "6/6"    bash tools/empty_path_check.sh
# DynLib on the V route, library side: an @export class emits a plugin table (ABI 1) whose
# interface text, FNV hash (checked against a Python oracle) and refusals by method name are
# checked here with the compiler alone; the V focus set builds and runs it.
run_fast "v-plugin-emit" "emit legs 8/8" bash tools/v_plugin_check.sh --emit-only
# BUG-667 / BUG-668: every function emitted into a user module opens with
# `@setRuntimeSafety(true)`, or a ReleaseFast build carries on through overflow and a nil
# unwrap. Derived from the OUTPUT (the committed selfhost/*.zig plus a sample emitted now),
# because no Debug gate can see a function that misses it -- Debug is already safe.
run_fast "runtime-safety" " 0 unchecked of" python tools/runtime_safety_check.py --gate
# BUG-485: a host that embeds a --library-mode program keeps its allocator across the
# library's main(). A Zig host is the attacker; the old prologue is the negative control.
run_fast "library-mode"  "PASS"     bash tools/library_mode_check.sh
# The runtime's other-OS branches: windows, linux with and without libc, macOS. Zig 0.17's
# `std.os.linux.waitpid` took `*i32` and the first Linux CI build after the toolchain move
# went red on a line no Windows gate analyses; this names it locally. QUICK, not FAST:
# five targets incl. macOS cost ~50-80 s, and it matters exactly when the runtime changed.
run_quick "cross-sema"    "cross-sema: PASS" bash tools/cross_sema_check.sh
# BUG-778: a refusal `-c` makes must reach `zebra diagnostics` (the LSP's view) and
# `--target v` too -- a rule checked only in CodeGen reaches neither. Every must-reject
# fixture through all three; known gaps baselined, a new one or a closed one fails.
run_quick "refusal-parity" "refusal-parity: PASS" bash tools/refusal_parity_check.sh

# THE ONLY GATE THAT BUILDS WITH --release. Every other gate here is Debug, which is
# how BUG-228 survived 19 green gates: `--release` switched backend but never passed
# an optimize flag, so users shipped Debug believing otherwise.
run_full "release-mode"   "all checks pass" bash tools/release_mode_check.sh
run_full "contract-mode"  "checks pass" bash tools/contract_mode_check.sh
# A Zebra shared library loaded by a Zebra host (QUICKSTART §44): `zebra --shared`, then
# DynLib.open + lookup from a Zebra host. Pinned red as BUG-356 from 2026-09-08 until the
# fix landed 2026-09-09 (the "garbage fat pointer" was ElfDynLib skipping relocations on a
# host built without libc) — the pin did its job: it was the first thing to go green.
run_full "dynlib-roundtrip" "PASS" bash tools/dynlib_roundtrip_check.sh
# compile_check (DEFAULT runtime shape) was REMOVED from this tier 2026-08-19 —
# its property now rides on full_sweep, which was already doing the identical work.
#
# MEASURED, not assumed: compile_check's positive set (276 after skips) is a strict
# SUBSET of full_sweep's corpus (499) with ZERO unique entries, and both run the same
# `zig build-exe -fno-emit-bin -lc` over the same selfhost emit. The tier was emitting
# and compiling those 276 files TWICE, for ~8 minutes.
#
# THE TWO GATES DIFFERED IN KIND, NOT JUST CORPUS, which is why this was not a plain
# deletion: full_sweep is RELATIVE (regression vs a baseline, so a file outside the
# baseline cannot make it red) and compile_check is ABSOLUTE (0 FAILED over the
# positive set). Dropping it alone would have traded an absolute guarantee for a
# relative one. full_sweep now asserts BOTH and prints both numbers.
#
# compile_check remains the manual tight-loop tool it is documented as (`--only`),
# and its --no-runtime-module twin STAYS here: that shape is genuinely unwatched
# elsewhere.
# The same corpus with the INLINE runtime. Since 2026-07-28 the split runtime is
# the DEFAULT, so this is the mode that would otherwise go unwatched — and it is
# still live: --no-runtime-module selects it, and the GUI and node-addon paths
# fall back to it.
# A SAMPLE since 2026-09-26 (Sean: a proof of concept, not exhaustive): the inline shape
# breaks per RUNTIME AREA, so tools/inline_sample.txt names one program per area. It was
# the whole positive set (~400 files, ~12 min). The full run is one flag away -- drop
# --sample -- and the gate's line says SAMPLE so nobody reads it as the whole set.
run_full "compile_check-inline" "0 FAILED" env JOBS="$JOBS" bash tools/compile_check.sh --no-runtime-module --sample tools/inline_sample.txt
# THE BEHAVIOUR GATE, and the only heavy one that RUNS anything. Every other gate in
# this tier asks "does the emitted Zig compile?", so valid Zig producing the WRONG
# OUTPUT is invisible to all of them at any corpus size — BUG-226 is the receipt.
# Golden baseline: it catches REGRESSIONS against recorded behaviour, not existing
# wrongness. Sequential by design; parallel runs would let fixtures interfere and a
# flaky behaviour gate is one people learn to re-baseline without reading.
run_full "output_sweep"  "identical to baseline" bash tools/output_sweep.sh --gate
run_full "full_sweep"    "gate PASS" env JOBS="$JOBS" bash tools/full_sweep.sh --gate
# A5: the SAME sweep over examples/*.zbr, which no gate touched until 2026-07-30.
# examples/widget_smoke.zbr shipped BROKEN on BUG-230 and nothing noticed, because
# every other heavy gate globs test/*.zbr and `zebra -c` is front-end-only so the
# obvious spot-check exits 0. Small corpus, ~90s. Buckets that are NOT gated are
# NAMED in its output rather than counted, because on examples/ each one is a
# question worth answering.
run_full "examples_sweep" "gate PASS" env JOBS="$JOBS" bash tools/full_sweep.sh --examples --gate
run_full "divergence"    "gate PASS" env JOBS="$JOBS" bash tools/divergence_check.sh --gate

# -- DAILY: the set that was excluded from every tier until 2026-08-19 -----------------
#
# These three were listed under "HONEST LIMITS -- run those deliberately", which is a
# paragraph asking a person to remember. The record shows how well that works: this file
# recorded their last sweep as 2026-08-04, and on 2026-08-19 node-addon turned out to
# have regressed at some point in between, with nothing reporting it.
#
# They stay OUT of --full, so "gates green" keeps the precise meaning the exclusion was
# for. What changes is that they now have a NAME and a CADENCE instead of a reminder.
#
# The parser's only fuzz coverage: 960 deterministic grammar-derived programs, gated on
# HANGS and CRASHES (accept/reject divergences are expected and are not failures). It
# would have caught BUG-199 -- an 18-byte parser infinite loop -- automatically.
# `selfhost-div` (the two-implementation comparison on the compiler's own sources) was
# registered here until 2026-09-15 -- retired with the bootstrap, bootstrap_sunset.md
# Step 2; the property it gated (the compiler accepts its own sources) is round-trip's
# Step 1. `interp-escape` (a bootstrap-only double-escape hazard) left the static tier
# the same day. Both scripts are in tools/attic/.
# bootstrap_sunset.md Step 0 (2026-09-15): the recovery path that replaces the bootstrap.
# A compiler built from the COMMITTED selfhost/*.zig (no Zebra compiler in the loop)
# must re-emit the working tree byte-for-byte. Empty diff on a clean tree = the round-trip
# fixed point restated from git. When it is not empty, --install is the way back.
run_daily "regen-recover" "PASS" bash tools/regen_recover.sh --gate
run_daily "gramgen"      "gate PASS" python fuzz/gramgen.py --gate
# THE "ZEBRA ACCEPTS, ZIG REJECTS" FUZZER (2026-09-09): gen.py's well-formed programs,
# emitted by the selfhost, sema'd by zig. Any leak signature not in fuzz/leak_baseline.txt
# fails. Its first 3,000 programs found seven codegen bugs (BUG-360..366) that no
# hand-written fixture had reached. Carries a positive control (the BUG-354 shape).
run_daily "leakgen"      "gate PASS" python fuzz/leakgen.py --gate
# Startup-only GUI coverage. Four GUI crashes have sat under fully green gates and all
# four were at STARTUP, which needs neither a human nor a terminal to detect. Rendering,
# input, layout, resize and colours remain provable only by a human running the app.
#
# READ ITS LEG 2 LINE, DO NOT ASSUME IT RAN — BUG-298. Leg 2 (run the built app) SKIPS
# when it finds no app.exe, and a build that FAILED produces exactly that state, so the
# gate can print "startup path clean" having asserted only leg 1 against a scaffold left
# on disk by an earlier run. Observed here on 2026-08-19 (a corrupted scratch cache).
# Until that is fixed, a green line from this gate means "leg 1 clean", not "the app
# starts".
run_daily "gui-scaffold" "startup path clean" bash tools/gui_scaffold_check.sh
# BUG-358: a view() with a closure-taking builder (`g.panel`) re-runs per frame; the
# counter example has none, so it could never see the 65th-frame death. Leg 2 of this
# run renders far more than 64 frames headless. (2026-09-22: the callback builders --
# panel/window/childWindow -- are gone, so that shape cannot recur; the example keeps
# two group boxes and the many-frames property, which is still worth a second scaffold.)
run_daily "gui-scaffold-panel" "startup path clean" bash tools/gui_scaffold_check.sh examples/panel_smoke.zbr
# BUG-340/343/355/357: a GUI program built from MORE THAN ONE MODULE (deps emitted beside
# the scaffold, a used module named `sci`, a CodeEditor across the boundary, sys.args()
# in the used module). Neither counter nor panel_smoke has a `use`, so nothing in this
# repo ran that shape until 2026-09-09 -- zebra-ide's model_test did, one repo over.
run_daily "gui-scaffold-modules" "startup path clean" bash tools/gui_scaffold_check.sh examples/gui_modules_smoke.zbr
# g.scope (2026-09-18): a child component mounted twice under one app through a message
# map, its buttons registered as RETAINED callbacks that fire the scope's wrapper from a
# later event -- the shape the stub backend cannot run (no `action`) and the smoke
# fixture therefore cannot reach.
run_daily "gui-scaffold-scope" "startup path clean" bash tools/gui_scaffold_check.sh examples/scope_smoke.zbr
# g.area (2026-09-22): a CAPTURING draw closure handed to a Gui method on every render.
# The BUG-358 shape moved here when the callback panels went: with area_smoke's draw
# closure routed through the closure-via-sig pool the app died on its 65th frame, and
# this run renders far more than 64 headless. The fix is in codegen (every Gui-receiver
# call is a struct consumer), so this is where a regression would show.
run_daily "gui-scaffold-area" "startup path clean" bash tools/gui_scaffold_check.sh examples/area_smoke.zbr
# THE GUI-BACKEND WITNESS WITHOUT WINDOWS (2026-09-07; registered 2026-09-09 -- it had
# been run by hand and by zebra-ide's check.sh only): the libui_ng project for six
# examples, `zig build-obj -fno-emit-bin` against the REAL zig-libui-ng bindings, plus
# the private-decl lint over the pub-marked section. Needs the bindings on disk
# (C:\Projects\zig-libui-ng\src on the laptop; LIBUI_BINDINGS= elsewhere) -- it
# refuses, not passes, without them.
run_daily "libui-section" "examples compile" bash tools/libui_section_check.sh
# ...and the half only a real build sees: examples/counter.zbr scaffolded with
# ZEBRA_LIBUI_PATH unset, from outside the repo, `zig build` against the PINNED URL.
# `libui-pin` (FAST) catches a missing declaration; this catches a changed signature or
# field at the pin (the 2026-09-25 stranger build also failed on `MinWidth` and a
# table-callback type, which no name lookup finds). ~15 min the first time a pin is
# fetched, then zig's cache.
run_daily "libui-pin-build" "PASS" bash tools/libui_pin_build_check.sh
# PINNED: known red, BUG-297. `zebra --target node-addon` on a class STATIC-block export
# emits a reference to the owning class that is never declared. It is REGISTERED rather
# than excluded precisely because exclusion is what let it rot unnoticed -- and it fails
# this tier the day it starts passing, so the pin cannot outlive the bug.
# BUG-297 fixed 2026-08-25, so the pin is retired -- gates.sh FAILS the tier when a
# pinned gate starts passing, on the principle that a pin which has come good is a
# registration nobody updated. Note the expectation also changed: the pin carried
# "node-addon tests: ok", which the gate has NEVER printed (it prints PASS). The
# XFAIL was masking a stale match string, so retiring the pin without fixing it
# would have turned the gate red on the expectation rather than on the code.
run_daily "node-addon"   "node-addon tests: PASS" bash tools/node_addon_test.sh
# -- V: the V backend's focus set (run ONLY by --v; see the header) ---------------------
#
# The V target's drift alarm: the v_poc examples and the five selfhost dumps emitted to V,
# built and run, each diffed against a FRESH Zig run of the same program; the route's
# modules within their refusal baseline and `v -check` clean; a nil unwrap naming its
# place; stdin polled without blocking; and the V-built compiler answering the LSP. It was
# in no tier until 2026-10-30, and that is how the V route sat broken from 9bc1796 until
# the corpus census happened to build it. Built under the pinned V, the 0.5.3 release
# (c53fad0), the local default since 2026-12-27; before it master c4dee97 (2026-11-15 --
# its net.http checks certificates by default, BUG-748), b399a50 from 2026-11-08, ee6d62a
# before (engine docs/V_HOST_PORT.md, "The V pin moved"). c4dee97 stays installed as the
# control; the one known difference is that 0.5.3 does not clone a slice (vlang/v#33526,
# fixed on master). V=<v.exe> overrides, and the gate REFUSES (exit 2) when that V is not
# installed.
run_v "v-check" "v_check: ok" env V="${V:-/c/Projects/v-0.5.3/v.exe}" bash tools/v_check.sh
# DynLib on the V route: the plugin built with clang, loaded by a hand-written V host --
# hello, 4200 calls from 21 threads, and the hash and ABI refusals as negative controls.
run_v "v-plugin" "v-plugin: 16/16" env V="${V:-/c/Projects/v-0.5.3/v.exe}" CLANG="${CLANG:-/c/Projects/llvm-mingw/bin/clang.exe}" bash tools/v_plugin_check.sh
# -- Did every gate actually RUN? ---------------------------------------------
#
# The summary used to print "$PASSED/$PASSED PASS" -- both numbers the same, which is a
# tautology rather than a check. A gate that silently stopped running (a `run` line removed,
# an early exit, a conditional that skipped it) produced "21/21 PASS" and looked healthy.
#
# Credit: found by applying Fable's false-green taxonomy (wiki concept_false-green-taxonomy,
# 2026-08-04) to this file. Its finding is that every false green presents as an ABSENCE
# rather than a wrong value, and its check is "count what SHOULD have reported, and
# compare". A green result is a claim about what was FOUND; it is not a claim that anything
# ran.
#
# SELF-CALIBRATING: the expectation comes from this script's own registrations, so adding
# or removing a gate cannot leave a stale constant behind.
#
# IT USED TO DEPEND ON INDENTATION. The FULL gates lived inside an `if` block and the
# expectation was derived by counting `run "` lines above and below it -- so the tier
# boundary was expressed as WHITESPACE. Dedenting that block (which the tier filter made
# redundant) would quietly have made the QUICK expectation equal the FULL one. Tagging
# each gate with its tier at the call site replaces a structural property with a written
# one, and the same tags feed both the filter and this count.
_expected=0
if [[ "$MODE" == "v" ]]; then
    _expected=$(_count_tier v)
else
    for _t in static fast quick full daily; do
        [[ $(_level "$_t") -le $MODE_LEVEL ]] && _expected=$(( _expected + $(_count_tier "$_t") ))
    done
fi
# VACUITY FLOOR. The derivation above is textual, so a pattern that stopped matching -- a
# renamed wrapper, an edited quote -- would yield 0 expected, 0 actual, and a "0/0 PASS"
# board that exits 0. Every tier includes at least the static twelve, so anything under
# ten means the counter broke, not that the gates went away.
# The V focus set is small by design; its floor is one registered gate.
_floor=10; [[ "$MODE" == "v" ]] && _floor=1
if [[ "$_expected" -lt "$_floor" ]]; then
    printf '\033[31mgates: REFUSING - expected only %d gates for the %s tier\033[0m\n' \
           "$_expected" "$MODE" >&2
    printf '  The expectation is derived from this file own run_<tier> lines; a count\n' >&2
    printf '  this low means that derivation broke. A gate suite that cannot say how many\n' >&2
    printf '  gates it should have run must not report a result.\n' >&2
    exit 2
fi
# RESUME: the end-of-run key check. A pass is recorded only for a tree that held still
# for the whole run; a mid-run edit discards this run's records (and says which part).
[[ $RECORDING -eq 1 ]] && _key_recheck
# Pinned gates RAN -- they are neither passes nor tier failures, but they must be counted
# here or the RAN-N-OF-M check would report them as gates that never executed.
_actual=$(( PASSED + ${#FAILED[@]} + PINNED ))
if [[ "$_actual" -ne "$_expected" ]]; then
    printf '\033[31mgates: RAN %d OF %d -- %d gate(s) never executed\033[0m\n' \
           "$_actual" "$_expected" "$(( _expected - _actual ))" >&2
    printf '  A gate that does not run reports nothing, and nothing looks like success.\n' >&2
    printf '  Ran: %d passed, %d failed. Expected %d for the %s tier.\n' \
           "$PASSED" "${#FAILED[@]}" "$_expected" "$MODE" >&2
    exit 1
fi

# -- HOUSEKEEPING: the daily prunes the zig cache (not a gate, never fails the tier) ----
# Zig never evicts. Every tier compiles hundreds of freshly emitted programs, and their ZIR
# and build products stay forever: this checkout's .zig-cache reached 48 GB by 2026-10-09
# (the engine's 67 GB) with the disk at 60 GB free. The daily is the once-a-day closing
# move, so it is where the cleanup belongs. Entries untouched for 3 days go (7 until 2026-11-16, when
# the cache had reached 84 GB at ~20 GB a day; Sean chose 3); the gate
# caches beside them (zbr-verdicts/, zbr-outputs/) are left alone. Runs pass or fail, and
# before the terminal line so that line stays last.
# 2026-12-31: the daily alone was outrun -- 66 GB here in under three days of
# quick and full tiers, with the disk at 83.5 GB free. So any tier that compiles
# (quick and up) prunes at 1 day when the disk is under ZBR_DISK_WARN_GB
# (default 120, the line doctor warns at), and says why; a full also prunes at 3
# days like the daily. A df that gives no number prunes nothing extra and says so.
_prune_days=""; _prune_why=""
if [[ "$MODE" == "daily" || "$MODE" == "full" ]]; then _prune_days=3; _prune_why="$MODE housekeeping"; fi
if [[ "$MODE" == "quick" || "$MODE" == "full" || "$MODE" == "daily" ]]; then
    _disk_gb="$(df -Pk . 2>/dev/null | awk 'NR==2 {print int($4/1048576)}')"
    if [[ ! "$_disk_gb" =~ ^[0-9]+$ ]]; then
        echo "  (disk free space unmeasured: no low-disk prune)"
    elif [[ "$_disk_gb" -lt "${ZBR_DISK_WARN_GB:-120}" ]]; then
        _prune_days=1; _prune_why="disk at ${_disk_gb} GB free, under ${ZBR_DISK_WARN_GB:-120}"
    fi
fi
if [[ -n "$_prune_days" && -d .zig-cache ]]; then
    echo "  cache prune (${_prune_why}): entries untouched for ${_prune_days} day(s)"
    bash tools/prune_zig_cache.sh .zig-cache --days "$_prune_days" || echo "  (cache prune refused -- see above; the tier result is unaffected)"
fi

echo
_rnote=""
if [[ $RESUME -eq 1 ]]; then
    _rnote=", $RESUMED resumed"
    if [[ $RESUMED -gt 0 ]]; then
        echo "  ASSEMBLED: $RESUMED pass(es) above were recorded by earlier run(s) on this exact tree"
        echo "  (earliest $_RES_EARLIEST); $(( PASSED - RESUMED )) gate(s) passed in this run."
    fi
fi
[[ -n "$TREE_MOVED" ]] && echo "  !! the tree changed DURING this run (${TREE_MOVED% }): its gates measured more than one tree"
if [[ ${#FAILED[@]} -eq 0 ]]; then
    printf '\033[32mgates: %d/%d PASS (%s%s)\033[0m\n' "$PASSED" "$_expected" "$MODE" "$_rnote"
    [[ $PINNED -gt 0 ]] && printf '  %d pinned gate(s) XFAILed as expected - see the ticket(s) above.\n' "$PINNED"
    # NAME WHAT THIS TIER DID NOT LOOK AT. A green board is a claim about what was FOUND,
    # and on a lower tier the more important fact is what was never examined -- otherwise
    # the ladder becomes a way to get a green cheaply rather than a way to spend the right
    # amount of time.
    case "$MODE" in
        static) echo "  (static tier — NOTHING here built, emitted or ran the compiler." ;
                echo "   It cannot see a miscompile, a crash or a wrong answer. Next: --fast, ~2.5 min)" ;;
        fast)   echo "  (fast tier — smoke and round-trip did NOT run: no fixture was executed and" ;
                echo "   the compiler was never round-tripped. Next: the default tier, ~14 min)" ;;
        quick)  echo "  (quick tier — the corpus was never swept; run --full before committing a codegen change)" ;;
        full)   echo "  (full tier — the three --daily gates were not run; GUI rendering is uncovered by both)" ;;
        v)      echo "  (V focus set — the V backend ONLY. Not one Zig-ladder gate ran: this says nothing" ;
                echo "   about the Zig backend, and nothing about the corpus beyond the v_poc examples.)" ;;
        daily)  echo "  (daily tier — GUI rendering, input, layout, resize and colours are STILL uncovered:" ;
                echo "   only a human running the app proves those.)" ;
                echo "  Record it in CLAUDE.md: DAILY tier $(date +%Y-%m-%d): $PASSED/$_expected PASS, $PINNED pinned${_rnote:+ (ASSEMBLED$_rnote)}." ;;
    esac
    exit 0
else
    printf '\033[31mgates: %d FAILED — %s\033[0m\n' "${#FAILED[@]}" "${FAILED[*]}"
    exit 1
fi
