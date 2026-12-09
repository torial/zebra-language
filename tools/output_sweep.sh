#!/usr/bin/env bash
# output_sweep.sh — THE BEHAVIOUR GATE: does the corpus still produce the RIGHT OUTPUT?
#
# WHY THIS EXISTS
# ---------------
# Every other heavy gate asks a question about COMPILABILITY:
#
#   compile_check / full_sweep / divergence  ->  "does the emitted Zig compile?"
#   bootstrap_check (round-trip)             ->  "is the compiler self-consistent?"
#   smoke (bare `smoke` helper, 101 files)   ->  "did the front end error?"  (emit only —
#                                                 it does not even compile the result)
#
# None of them RUNS a program and looks at what it printed. So a bug whose symptom is
# valid Zig that produces the WRONG OUTPUT is invisible to all of them, at any corpus
# size. BUG-226 is the receipt: `for t in s.tokenize(",")` typed its loop element wrongly
# and emitted `{any}` instead of `{s}`, printing `{ 97 }` where `a` was meant. Perfectly
# good Zig. It would have survived every tier indefinitely.
#
# Measured 2026-07-29, which is what motivated this tool: of the 335 corpus files known
# to emit+compile clean, only 126 had their behaviour checked by anything (`smoke_run`
# expected-output compares plus 8 `zebra test` files). 209 compile-clean files had their
# behaviour checked by NOTHING.
#
# WHAT IT CAN AND CANNOT TELL YOU
# -------------------------------
# It is a GOLDEN baseline, so it records CURRENT behaviour — bugs included. It catches
# REGRESSIONS, not existing wrongness. That is the same limitation full_sweep_baseline
# has, and that gate is still the most valuable one in the set. Do not read a green
# output-sweep as "the corpus behaves correctly"; read it as "the corpus behaves as it
# did when the baseline was taken."
#
#   bash tools/output_sweep.sh --update-baseline   # record current behaviour (runs 3x)
#   bash tools/output_sweep.sh --gate              # FAIL on any output diff vs baseline
#   bash tools/output_sweep.sh --only bug226       # tight loop on a substring
#
# NONDETERMINISM IS DERIVED, NEVER HAND-MAINTAINED — BY TWO MECHANISMS
# ---------------------------------------------------------------------
# Clocks, RNG, ports, temp paths, thread interleaving and address printing all make an
# output legitimately vary. A hand-written skip list rots silently and quietly shrinks
# coverage, so both mechanisms below are derived and regenerated on every re-baseline:
#
#   1. BY CAUSE (capability_reason) — anything that reaches the NETWORK is excluded
#      structurally, before it is ever run. This exists because mechanism 2 provably
#      cannot cover it: http_test/https_test were sampled three times, agreed three
#      times (the remote was 503 throughout), and failed on the very next gate run
#      with a 200. Repeated identical failure is indistinguishable from determinism.
#   2. BY OBSERVATION (3 samples) — for local nondeterminism we cannot classify.
#
# Volatile FIELDS (durations) are normalised in `norm()` rather than excluded, which
# keeps the surrounding structure under test instead of dropping the whole file.
#
# The order matters: cause first, because it needs no samples and skips the work.
#
# Gate runs execute each file ONCE (determinism was already established at baseline time),
# which is what keeps the gate to roughly half the baselining cost.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$REPO"
source "$REPO/tools/zig_toolchain.sh"   # the PINNED zig (.zig-version), not the shared ~/.zvm/bin default
# shellcheck source=tools/zig_build_lib.sh
. "$REPO/tools/zig_build_lib.sh"      # zbr_verdict_key: the output cache keys on the same hash

ZEBRA="$REPO/zig-out/bin/zebra.exe"
# Linux/macOS build `zebra`, not `zebra.exe` (CI quick-linux, 2026-09-26): use it when the .exe is absent.
[ -x "$ZEBRA" ] || [ ! -x "${ZEBRA%.exe}" ] || ZEBRA="${ZEBRA%.exe}"
BASELINE="$REPO/tools/output_baseline.txt"
EXCLUSIONS="$REPO/tools/output_baseline_excluded.txt"
CANDIDATES="$REPO/tools/full_sweep_baseline.txt"   # the emit+compile-clean set
PER_FILE_LINES=60          # keep the manifest reviewable...
TIMEOUT_SECS=40            # ...and a hung server/REPL test from wedging the sweep.
                           # Raised 25->40 on 2026-07-30: the sweep runs 322 programs
                           # back to back, so a healthy program can exceed a tight
                           # budget purely from load. Paired with the retry in
                           # run_one; neither alone is enough.

GATE=0; UPDATE=0; ONLY=""; SHOW=0; MODE="default"; MODE_FLAGS=""
while [ $# -gt 0 ]; do
    case "$1" in
        --gate) GATE=1 ;;
        --update-baseline) UPDATE=1 ;;
        --only) ONLY="${2:-}"; shift ;;
        --show) SHOW=1 ;;
        --mode) MODE="${2:-default}"; shift ;;
        *) echo "unknown arg: $1" >&2; exit 2 ;;
    esac
    shift
done

# A2 — THE MODE DIFFERENTIAL.
#
# These emit/build modes must all produce the SAME program behaviour; they differ in how
# the code is packaged, not in what it means. So they are compared against the SAME
# baseline rather than each getting one of their own — which is the whole trick, and the
# reason this cost almost nothing to add. A difference IS the bug.
#
# Until now these axes were only ever compared for COMPILABILITY (compile_check runs the
# corpus with --no-runtime-module and checks it still builds). Nothing checked that they
# still *behave* the same.
case "$MODE" in
    default)  MODE_FLAGS="" ;;
    inline)   MODE_FLAGS="--no-runtime-module" ;;   # inline runtime instead of zebra_rt.zig
    turbo)    MODE_FLAGS="--turbo" ;;               # contracts stripped
    release)  MODE_FLAGS="--release" ;;             # LLVM path instead of the fast backend
    # THE V ROUTE (2026-12-09, docs/design/zig_sunset.md F2): the same baseline, judged on
    # programs emitted to V and built and run by tools/v_run.sh. The baseline was recorded
    # from the Zig route, so it is a STORED oracle: no Zig run is needed to judge V. A
    # CENSUS, not a gate, until the V route is meant to match: it prints the counts by
    # kind and writes a per-file table (V_CENSUS_OUT), and exits 0 -- or 2 if NOTHING printed identically,
    # since a runner that cannot run anything would otherwise report "all differ".
    # V=<v>, V_GC, V_CC are read by v_run.sh; the output cache is off (it keys a Zig emit).
    v)        MODE_FLAGS=""; V_ROUTE=1; TIMEOUT_SECS=${V_TIMEOUT_SECS:-180}; export ZBR_OCACHE=0 ;;
    *) echo "unknown --mode: $MODE (default|inline|turbo|release|v)" >&2; exit 2 ;;
esac
V_ROUTE=${V_ROUTE:-0}
# --turbo is the interesting one: it removes contract checks, so a DIFFERENCE here means
# a contract would have fired in the default build — i.e. the program relies on a check
# that release builds do not perform. That is a finding, not noise.
# --release additionally exercises a different BACKEND (LLVM), so it is much slower to
# build; expect it to be used with --only or run rarely.

# Checked HERE, before any work is done. The first version of this guard sat after the
# main loop, so it refused only AFTER running the whole corpus — a check that takes 13
# minutes to say "no" is a check people route around. It also came within one kill of
# overwriting the default baseline with turbo output.
if [ "$UPDATE" = 1 ] && [ "$MODE" != "default" ]; then
    echo "REFUSING: --update-baseline is only valid in the default mode." >&2
    echo "The baseline defines DEFAULT behaviour, and every other mode is compared" >&2
    echo "against it. Recording mode '$MODE' into it would silently redefine the" >&2
    echo "reference — after which the differential could never find anything." >&2
    exit 2
fi

# --only NARROWS the corpus; --update-baseline REPLACES the baseline wholesale
# (`cp "$OUT/manifest.txt" "$BASELINE"` below, and the exclusions file is regenerated
# from scratch beside it). Together they therefore DESTROY every entry for a file that
# was not matched — a one-file update would leave a one-file baseline, and the gate would
# be green forever while measuring 1 program instead of 356.
#
# Nothing downstream would report this. The MAX_EMPTY_FRACTION_PCT control below counts
# EMPTY outputs, not MISSING ones, so a small baseline of perfectly good records sails
# past it. That is the same shape as every entry in this file's history: the check that
# would have noticed is looking for the wrong absence.
#
# Refuse rather than merge. Merging is the friendlier behaviour and it is also how a
# stale record survives a re-baseline forever; "regenerated on every re-baseline, so it
# cannot silently rot" is a property worth keeping. Found 2026-08-17.
#
# THE ATTACK WAS RUN, not reasoned about. A copy of this script with THIS BLOCK REMOVED
# and its baseline paths redirected to scratch, invoked as
# `--update-baseline --only stdlib_misc_test`, took the baseline from 358 entries to 1.
# It printed no warning, and the MAX_EMPTY_FRACTION_PCT control below passed cleanly
# ("empty-output files: 0 of 1") — confirming it counts empty records rather than missing
# ones. Watching the guard refuse only proves the guard is reachable; it does not prove
# there was anything behind it.
if [ "$UPDATE" = 1 ] && [ -n "$ONLY" ]; then
    echo "REFUSING: --update-baseline cannot be combined with --only." >&2
    echo "--update-baseline REWRITES the baseline from what this run measured, so" >&2
    echo "restricting the run to '$ONLY' would discard every other file's record." >&2
    echo "Use --show --only to inspect one file, or re-baseline the whole corpus." >&2
    exit 2
fi

# The vacuity control FOR THIS TOOL. If `run_one` ever stops capturing program output —
# a changed chatter prefix, a compiler that writes to a different stream, a filter that
# eats too much — every entry becomes the empty string, every entry then MATCHES, and the
# gate is green forever while measuring nothing. An empty output is legitimate for a few
# fixtures, so this is a proportion check rather than a per-file error: past this share,
# refuse to write a baseline that probably records silence.
MAX_EMPTY_FRACTION_PCT=25

[ -x "$ZEBRA" ] || { echo "no compiler at $ZEBRA — run \`zig build\` first" >&2; exit 2; }
[ -f "$CANDIDATES" ] || { echo "no $CANDIDATES — run full_sweep.sh --update-baseline" >&2; exit 2; }

OUT="$(mktemp -d)"; trap 'rm -rf "$OUT"' EXIT

# Strip the compiler's own progress chatter so the manifest holds PROGRAM output only.
# Without this, every entry would carry the emitted .zig path — which is a temp dir and
# therefore itself nondeterministic, and would exclude the entire corpus.
# What run_one strips from a capture: the COMPILER's lines, so only the program's output is
# compared. It is part of the output cache's key (below): the cache stores FILTERED
# captures, so a filter change must not replay entries filtered the old way -- on
# 2026-11-13 adding BUG-706's line here left two stale entries reporting a "behaviour
# change" that was the old filter's, until the cache was bypassed.
CAPTURE_FILTER='^wrote |^compiling:|^ *parsing\.\.\.|^ *parsed OK|^ *resolved OK|^note: the scratch build is kept in |^note: the program exited -?[0-9]+$'
run_one() { # $1 = test/foo.zbr ; echoes program output, or a classification token
    local zbr="$1" raw rc
    # $MODE_FLAGS is unquoted deliberately: it is either empty or a single flag, and an
    # empty quoted "" would be passed to the compiler as a bogus argument.
    # STDIN IS CLOSED, and that is load-bearing rather than tidiness. The sweep used to
    # inherit the runner's stdin, so a fixture that READS stdin behaved differently
    # depending on what the harness happened to hand it: closed -> instant EOF, an open
    # handle -> block until the timeout. bug120_sys_readline_test failed that way
    # intermittently across three separate tier runs (once at JOBS=3, once at JOBS=2,
    # while passing alone and passing another JOBS=2 tier), and it was misdiagnosed as
    # load before the pattern showed it was not.
    #
    # The retry below CANNOT help this case: retrying a blocking read blocks twice. The
    # fix has to be at the input, not at the observation. </dev/null also matches what
    # such a fixture asserts -- bug120's baselined output is its EOF branch.
    local runner=("$ZEBRA" $MODE_FLAGS)
    [ "$V_ROUTE" = 1 ] && runner=(bash "$REPO/tools/v_run.sh")
    raw=$(timeout "$TIMEOUT_SECS" "${runner[@]}" "$zbr" </dev/null 2>&1); rc=$?
    # A timeout is the one classification here that depends on MACHINE LOAD rather than on
    # the program, so a single observation must not become a verdict. Confirmed 2026-07-30:
    # allocate_slice4_test timed out once during a back-to-back 322-program sweep and was
    # reported as "stopped being measured" — a gate failure — while running fine on its own
    # in both modes. Retry once; only a repeated timeout counts. Everything else is
    # deterministic given the same binary and is not retried.
    if [ "$rc" -eq 124 ]; then
        raw=$(timeout "$TIMEOUT_SECS" "${runner[@]}" "$zbr" </dev/null 2>&1); rc=$?
    fi
    if [ "$rc" -eq 124 ]; then printf '<<TIMEOUT>>'; return; fi
    # BUG-513: a run that KEPT its scratch build (a failing program, or --keep-temp) names
    # it on stderr. That line is the compiler talking, not the program, so it is filtered
    # out of the captured behaviour below. The directory goes to cached_run_one's emit
    # check when it asked (OS_HOLD_SCRATCH) and is removed otherwise -- a sweep must not
    # leave one directory behind per failing program.
    local sd
    sd=$(printf '%s\n' "$raw" | sed -n 's/^note: the scratch build is kept in //p' | tail -1 | tr -d '\r')
    if [ -n "$sd" ]; then
        command -v cygpath >/dev/null 2>&1 && sd="$(cygpath -u "$sd")"
        if [ -n "${OS_HOLD_SCRATCH:-}" ]; then printf '%s' "$sd" > "$OUT/scratch_last"
        else case "$sd" in */zebra-*) rm -rf -- "$sd";; esac; fi
    fi
    # BUG-706 (2026-11-13) added a second compiler line on a failing run, `note: the program
    # exited N`. It is filtered for the same reason: the exit code is gated by cli-surface's
    # BUG-706 legs, and this sweep compares what the PROGRAM printed. (Its first FULL tier
    # showed it as a behaviour change in bug259_runtime_exit_code_test and tco_test.)
    printf '%s' "$raw" | grep -vE "$CAPTURE_FILTER"
}

# ── THE OUTPUT CACHE (2026-09-26; gate runs only) ────────────────────────────────────────
# A gate run executes each baselined program once to see whether it still prints what it
# printed. When the program zig would build is BYTE-IDENTICAL to one already run -- same
# emitted files (runtime included), same zig, same flags -- and the compiler said the same
# things while emitting it, the compiler cannot have changed what it prints, so the stored
# output is the answer. That is the only claim this gate makes ("behaves as it did when
# the baseline was taken"), and it was 18 of the daily's 110 minutes.
#
#   * KEY = the verdict-cache hash of an `--output-dir` emit of the file (every emitted
#     file, zig version) + MODE_FLAGS + the compiler's own filtered messages while emitting
#     (a WARNING is part of what this gate captures, and a compiler change can alter one
#     without touching the emit -- BUG-432's are exactly that).
#   * THE KEY'S ASSUMPTION IS CHECKED ON EVERY MISS: the program is run with --keep-temp
#     and its run-path emit (TEMP) must match the --output-dir emit byte for byte, or the
#     result is NOT stored and `emit-mismatch` is counted on the gate's line. (They were
#     identical on 2026-09-26; CLAUDE.md calls the two emit branches different code.)
#   * never used by --update-baseline (the 3-sample nondeterminism test must RUN), a
#     timeout is never stored, ZBR_OCACHE=0 turns it off, and hit / miss / mismatch counts
#     ride on the terminal line, zeros included.
OCACHE_DIR="$REPO/.zig-cache/zbr-outputs"
oc_hit=0; oc_miss=0; oc_mismatch=0
cached_run_one() {  # $1 = test/foo.zbr ; same contract as run_one
    local zbr="$1" od name key msgs tmp_t f ok
    if [ "$UPDATE" = 1 ] || [ "${ZBR_OCACHE:-1}" = 0 ]; then run_one "$zbr"; return; fi
    name="${zbr##*/}"; name="${name%.zbr}"   # no process per file
    od="$OUT/oc-$name"; rm -rf "$od"; mkdir -p "$od"
    msgs=$(timeout 60 "$ZEBRA" $MODE_FLAGS --emit-zig "$zbr" --output-dir "$od" </dev/null 2>&1 \
             | grep -vE '^wrote |^compiling:|^ *parsing\.\.\.|^ *parsed OK|^ *resolved OK') \
      || true
    key=""
    if [ -s "$od/$name.zig" ]; then
        key=$(zbr_verdict_key "$od/$name.zig") || key=""
        [ -n "$key" ] && key=$(printf 'zbr-output v1\n%s\nflags %s\nfilter %s\n%s\n' "$key" "$MODE_FLAGS" "$CAPTURE_FILTER" "$msgs" | sha256sum | cut -c1-64)
    fi
    if [ -n "$key" ] && [ -f "$OCACHE_DIR/${key:0:2}/$key" ]; then
        oc_hit=$((oc_hit+1)); cat "$OCACHE_DIR/${key:0:2}/$key"; rm -rf "$od"; return
    fi
    oc_miss=$((oc_miss+1))
    # the run itself, with --keep-temp so the emit it BUILT can be compared with the key's
    local out
    # The run's emit is compared in the directory the COMPILER NAMES (BUG-513: one scratch
    # directory per run, announced under --keep-temp), never a guessed path in a shared
    # TEMP -- on 2026-10-02 a guessed path matched another run's file. No name, no store.
    rm -f "$OUT/scratch_last"
    out=$(OS_HOLD_SCRATCH=1 MODE_FLAGS="$MODE_FLAGS --keep-temp" run_one "$zbr")
    printf '%s' "$out"
    tmp_t=""; [ -s "$OUT/scratch_last" ] && tmp_t="$(cat "$OUT/scratch_last")"
    ok=1
    [ -n "$tmp_t" ] || ok=0
    [ -n "$key" ] || ok=0
    # An EMPTY capture is never stored: it is what a run that never started looks like, and
    # a program that genuinely prints nothing only costs a re-run.
    [ -n "$out" ] || ok=0
    if [ "$ok" = 1 ]; then
        for f in "$od"/*.zig; do cmp -s "$f" "$tmp_t/${f##*/}" || { ok=0; break; }; done
        [ "$ok" = 1 ] || oc_mismatch=$((oc_mismatch+1))
    fi
    case "$tmp_t" in */zebra-*) rm -rf -- "$tmp_t";; esac
    if [ "$ok" = 1 ] && [ "$out" != "<<TIMEOUT>>" ]; then
        mkdir -p "$OCACHE_DIR/${key:0:2}"
        printf '%s' "$out" > "$OCACHE_DIR/${key:0:2}/$key.tmp.$$" && mv -f "$OCACHE_DIR/${key:0:2}/$key.tmp.$$" "$OCACHE_DIR/${key:0:2}/$key"
    fi
    rm -rf "$od"
}

# EXCLUDE BY CAUSE, not only by observation.
#
# Sampling cannot establish determinism for a program whose output depends on the world
# outside this machine. Proven the hard way on 2026-07-30: http_test and https_test were
# sampled THREE times during baselining and agreed every time — because the remote server
# was returning 503 on all three. The very next gate run got 200 and failed. Three
# identical failures look exactly like determinism.
#
# So anything that reaches the network is excluded structurally, whatever the samples say.
# Over-excluding a handful of files is far cheaper than a gate that fails for reasons
# nobody controls: a behaviour gate that cries wolf gets re-baselined without being read,
# and then it is worth nothing. Sampling still handles the residual (local nondeterminism
# we cannot classify), and volatile FIELDS are normalised rather than excluded.
capability_reason() { # $1 = path to .zbr; echoes a reason, or nothing
    local body
    body=$(cat "$1" 2>/dev/null)
    case "$body" in
        *Http.*|*Https.*|*Tcp.*|*Udp.*|*WebSocket*|*Ws.*|*".serve("*)
            printf '(network: contacts a remote host — outcome not ours to control)' ;;
        # SECOND MODALITY of the same rule, found 2026-07-30 by the A2 differential.
        # dir_walk_test counts the files under examples/ and reported 1900 vs 1901 — not
        # a mode difference at all, but a file added to the repo between the baseline and
        # the run. Three consecutive samples agree happily, because the filesystem is
        # stable across seconds and changes across hours. Enumerating the filesystem is
        # therefore external state, exactly like a remote host.
        *"Dir.walk("*|*"Dir.list("*|*listDir*|*"Dir.entries("*)
            printf '(filesystem enumeration: counts files that change as the repo does)' ;;
        *)
            # THIRD MODALITY (2026-09-28): an `allocate` scope running while ThreadPool /
            # sys.go workers are live is a documented DATA RACE (docs/concurrency_allocation
            # _design.md -- the scope swaps and rewinds the global allocator under the
            # workers), so its output is nondeterministic BY CONSTRUCTION. Sampling cannot
            # classify it: arena_concurrency_hazard_test agreed on three samples at two
            # re-baselines and then failed the next gate with a DIFFERENT crash each time
            # (segfault, then "reached unreachable code"). Derived from the content like the
            # two above; on 2026-09-28 it matches that one file and nothing else in test/.
            case "$body" in
                *"allocate "*)
                    case "$body" in
                        *ThreadPool*|*"sys.go("*)
                            printf '(allocate scope beside live threads: a documented data race, nondeterministic by construction)' ;;
                    esac ;;
            esac ;;
    esac
}

norm() { # collapse what varies between runs on the same machine
    # DURATIONS are normalised deliberately. A profiler reporting "0.008 ms" vs "0.010 ms"
    # is not a behaviour change and can never be asserted on — what is testable is the
    # STRUCTURE of the report (which functions, how many calls), which survives this. The
    # first baseline missed profile_attr_test because both of its two runs happened to be
    # equally fast, and the very first real gate run then failed on it. Normalising the
    # value is the actual fix; more samples (below) only reduce the odds.
    # THREAD IDs in a panic header are normalised for the same reason durations are, and
    # the consequence is much larger than it looks. `thread 7440 panic: ...` differs on
    # every run, so a program that CRASHES DETERMINISTICALLY looked nondeterministic to the
    # sampler and was auto-excluded — which meant the only gate that RUNS programs was
    # automatically discarding a class of the failures it exists to catch. Found 2026-08-17
    # via BUG-290: test/stdlib_misc_test.zbr has been failing at runtime, unseen, since at
    # least 07-31, and its panic text even CHANGED while excluded ("reached unreachable
    # code" -> "assert failed at :33") with no gate reporting anything.
    #
    # Safe because no legitimate output carries the shape: `grep -cE "thread [0-9]"` over
    # output_baseline.txt is 0. The pattern is deliberately anchored on ` panic` so a
    # fixture printing "thread 3" as data is untouched.
    #
    # This does NOT force crashers into the baseline wholesale, which would be the wrong
    # fix: arena_concurrency_hazard_test stays excluded on its own merits, because the
    # NUMBER of panicking threads varies run to run (1, 1, 4 — measured), and that is real
    # nondeterminism rather than a volatile field.
    #
    # A SEGFAULT REPORT has two more volatile fields (2026-09-27): the fault ADDRESS -- which
    # can be short (`0x0`) and so escapes the 6-digit rule below, kept deliberately so small
    # hex DATA is untouched -- and the NUMBER of unsymbolised `???` frames the trace prints,
    # which varies with timing (6 in one run, 3 in the next, same binary).
    # arena_concurrency_hazard_test was re-admitted to the baseline on three agreeing
    # samples and then failed the next daily on exactly these two fields. Normalising them is
    # the thread-ID fix again; if the file still varies after this (the panicking-thread
    # COUNT did, 1/1/4, on 08-17), the sampler will exclude it on that real difference.
    sed -E 's#[A-Za-z]:[\\/][^ ")]*#<PATH>#g
            s#(Segmentation fault at address )0x[0-9a-fA-F]+#\1<ADDR>#g
            s#0x[0-9a-fA-F]{6,}#<ADDR>#g
            s#thread [0-9]+ panic#thread <TID> panic#g
            s#[0-9]+\.[0-9]+ *(ms|us|µs|ns)\b#<TIME> \1#g
            s#[0-9]+ *(ms|us|µs|ns)\b#<TIME> \1#g' \
      | awk '/^\?\?\?:\?:\?: <ADDR> in / { if ($0 == prev) next } { prev = $0; print }'
}

mapfile -t NAMES < <(grep -vE '^\s*(#|$)' "$CANDIDATES" | sort -u)
[ -n "$ONLY" ] && mapfile -t NAMES < <(printf '%s\n' "${NAMES[@]}" | grep -F "$ONLY")
[ "${#NAMES[@]}" -gt 0 ] || { echo "no candidates matched" >&2; exit 2; }

echo "── output sweep (${#NAMES[@]} candidates) ──"
[ "$UPDATE" = 1 ] && echo "   baselining: 3 samples; a disagreement triggers a 3-sample confirmation round, and only a REPRODUCED difference is excluded"

: > "$OUT/manifest.txt"; : > "$OUT/excluded.txt"; : > "$OUT/diffs.txt"; : > "$OUT/transient.txt"
n_ok=0; n_excl=0; n_diff=0; n_missing=0; n_empty=0; n_timeout=0; n_cap=0; n_transient=0
CAP_SKIPPED=""

# At GATE time the derived exclusions must be honoured by NAME, before running anything.
# Without this they execute on every gate run, produce output that matches no baseline
# entry, and get reported as "new files" — five lines of misleading noise per run for
# files that were deliberately excluded, plus the wasted time. Noise is how a gate's
# output stops being read, which is the slow version of the failure this whole tier
# exists to prevent. (During --update-baseline the list is being REGENERATED, so it is
# deliberately not consulted.)
EXCLUDED_NAMES=""
if [ "$UPDATE" != 1 ] && [ -f "$EXCLUSIONS" ]; then
    EXCLUDED_NAMES=" $(grep -v '^#' "$EXCLUSIONS" | cut -f1 | tr '\n' ' ')"
fi
n_skipped=0

for name in "${NAMES[@]}"; do
    zbr="test/$name.zbr"
    [ -f "$zbr" ] || { n_missing=$((n_missing+1)); continue; }
    case "$EXCLUDED_NAMES" in
        *" $name "*) n_skipped=$((n_skipped+1)); continue ;;
    esac

    # Capability exclusion is checked BEFORE running: it needs no samples, and at gate
    # time it also saves actually making the network calls.
    cap=$(capability_reason "$zbr")
    if [ -n "$cap" ]; then
        n_cap=$((n_cap+1)); n_excl=$((n_excl+1))
        [ "$UPDATE" = 1 ] && printf '%s\t%s\n' "$name" "$cap" >> "$OUT/excluded.txt"
        # Remember it: a name newly excluded by CAPABILITY may still be present in an
        # older baseline, and the "vanished" check would then fail the gate for a file we
        # deliberately stopped measuring. Recording it is honest (it IS no longer
        # measured) without being a failure.
        CAP_SKIPPED="$CAP_SKIPPED $name"
        continue
    fi

    # $(...) is a subshell, so the counters are carried out through a file.
    out1=$(cached_run_one "$zbr"; echo "$oc_hit $oc_miss $oc_mismatch" > "$OUT/oc_counts") ; out1=$(printf '%s' "$out1" | norm)
    read -r oc_hit oc_miss oc_mismatch < "$OUT/oc_counts"

    # A file that never terminates is excluded rather than baselined AS a timeout.
    # Recording "<<TIMEOUT>>" would assert only that it still hangs, cost TIMEOUT_SECS on
    # every gate run, and make the verdict sensitive to machine load — a flaky gate is a
    # gate people learn to ignore. These are the server/network fixtures (http, https,
    # server, ws_smoke); they need a harness that can drive and stop them, which is a
    # different tool from this one.
    if [ "$out1" = "<<TIMEOUT>>" ]; then
        n_timeout=$((n_timeout+1))
        [ "$UPDATE" = 1 ] && printf '%s\t(no output within %ss — never terminates)\n' \
            "$name" "$TIMEOUT_SECS" >> "$OUT/excluded.txt"
        n_excl=$((n_excl+1)); continue
    fi

    if [ "$UPDATE" = 1 ]; then
        # THREE samples, not two. Two was the original design and it demonstrably let a
        # flaky file through on the first attempt (profile_attr_test — two equally-fast
        # runs). A sampling filter is probabilistic by nature, so this reduces the escape
        # rate rather than eliminating it; the real defence is normalising the volatile
        # field, and an escapee shows up as a gate failure naming the file, which is a
        # recoverable outcome rather than a silent one.
        out2=$(run_one "$zbr" | norm)
        out3=$(run_one "$zbr" | norm)
        if [ "$out1" != "$out2" ] || [ "$out1" != "$out3" ]; then
            # CONFIRMATION ROUND — an exclusion must REPRODUCE (added 2026-08-16).
            #
            # A single disagreement is not proof of nondeterminism, and treating it as
            # proof costs real coverage SILENTLY. Receipt: the 2026-08-15 re-baseline
            # excluded `log_test` and `refinement_type_test` as nondeterministic. Both are
            # deterministic — verified 10x and 8x on the built executables, and 5x through
            # this harness's own --show path, byte-identical every time. The disagreement
            # appeared only inside a full 354-file sweep and has no explanation yet; the
            # obvious pipe-capture theory was TESTED AND FAILED (12/12 identical through
            # both `$(...)` and a file redirect).
            #
            # The asymmetry is what makes this worth the runtime: a wrongly-EXCLUDED file
            # is removed from behaviour coverage permanently and reports nothing, while a
            # wrongly-INCLUDED flaky file fails the gate loudly and names itself. This
            # list is documented as "regenerated on every re-baseline, so it cannot
            # silently rot" — true, but it could silently SHRINK, which is the same
            # failure wearing different clothes.
            c1=$(run_one "$zbr" | norm)
            c2=$(run_one "$zbr" | norm)
            c3=$(run_one "$zbr" | norm)
            if [ "$c1" = "$c2" ] && [ "$c1" = "$c3" ]; then
                # Unanimous on re-test: the earlier disagreement was a transient. Take the
                # confirmed value — it has three votes and the original had at most two.
                printf '%s\t%s\n' "$name" \
                    "(disagreed once, then unanimous on a 3-sample re-test — kept)" \
                    >> "$OUT/transient.txt"
                n_transient=$((n_transient+1))
                out1="$c1"
            else
                [ "$c1" = "$c2" ] && c2="$c3"
                # Derived exclusion. Record WHY, so the list is auditable rather than magic.
                reason=$(diff <(printf '%s' "$c1") <(printf '%s' "$c2") 2>/dev/null \
                         | grep -m1 -E '^[<>]' | cut -c1-100)
                [ -z "$reason" ] && reason="(differs, no line-level diff — length only)"
                printf '%s\t%s\n' "$name" "$reason" >> "$OUT/excluded.txt"
                n_excl=$((n_excl+1)); continue
            fi
        fi
    fi

    [ -z "$out1" ] && n_empty=$((n_empty+1))
    if [ "$SHOW" = 1 ]; then
        printf '── %s ──\n' "$name"
        printf '%s\n' "$out1" | head -6 | sed 's/^/    /'
    fi

    # Cap the stored text so the manifest stays reviewable, but hash the FULL output so a
    # change past the cap still fails the gate. Reviewable diff AND complete coverage.
    full_hash=$(printf '%s' "$out1" | sha1sum | cut -c1-12)
    {
        printf '=== %s sha1=%s ===\n' "$name" "$full_hash"
        printf '%s\n' "$out1" | head -"$PER_FILE_LINES"
        [ "$(printf '%s\n' "$out1" | wc -l)" -gt "$PER_FILE_LINES" ] \
            && printf '<<truncated at %s lines; sha1 above covers the whole output>>\n' "$PER_FILE_LINES"
    } >> "$OUT/manifest.txt"
    n_ok=$((n_ok+1))
done

if [ "$UPDATE" = 1 ]; then
    # Refuse to record a baseline that is mostly silence — see MAX_EMPTY_FRACTION_PCT.
    if [ "$n_ok" -gt 0 ]; then
        pct=$(( n_empty * 100 / n_ok ))
        if [ "$pct" -gt "$MAX_EMPTY_FRACTION_PCT" ]; then
            echo "REFUSING to write a baseline: $n_empty of $n_ok recorded outputs are EMPTY (${pct}%)." >&2
            echo "That is over the ${MAX_EMPTY_FRACTION_PCT}% threshold and almost certainly means output capture is" >&2
            echo "broken, not that the corpus prints nothing. A baseline of empty strings would" >&2
            echo "match forever and gate nothing. Inspect with: bash tools/output_sweep.sh --show --only <name>" >&2
            exit 2
        fi
    fi
    cp "$OUT/manifest.txt" "$BASELINE"
    sort -o "$OUT/excluded.txt" "$OUT/excluded.txt"
    {
        echo "# DERIVED by tools/output_sweep.sh --update-baseline — do not hand-edit."
        echo "# Files whose output differed on THREE samples and again on a three-sample"
        echo "# confirmation round, with the reason. An exclusion must REPRODUCE: a file"
        echo "# that disagrees once and is then unanimous is kept, and counted as a"
        echo "# transient in the run summary rather than dropped in silence."
        echo "# Regenerated on every re-baseline, so it cannot silently rot."
        cat "$OUT/excluded.txt"
    } > "$EXCLUSIONS"
    echo "baseline updated: $n_ok files recorded -> tools/output_baseline.txt"
    echo "auto-excluded (nondeterministic, CONFIRMED): $n_excl -> tools/output_baseline_excluded.txt"
    # Printed on every run, including zero. A transient rate that starts climbing is the
    # early warning that something about the environment has changed, and it is only
    # legible if the number is always there to compare against.
    echo "transients (disagreed once, kept after re-test): $n_transient"
    if [ "$n_transient" -gt 0 ]; then
        sed 's/^/    /' "$OUT/transient.txt"
    fi
    echo "empty-output files: $n_empty of $n_ok (threshold ${MAX_EMPTY_FRACTION_PCT}%) · timeouts: $n_timeout"
    echo "excluded by CAPABILITY (network, cannot be sampled): $n_cap"
    [ "$n_missing" -gt 0 ] && echo "note: $n_missing baseline names had no test/*.zbr"
    exit 0
fi

if [ "$GATE" = 1 ]; then
    [ -f "$BASELINE" ] || {
        echo "no baseline — run: bash tools/output_sweep.sh --update-baseline" >&2; exit 2; }

    # Compare PER FILE, not by diffing the two manifests wholesale. A whole-manifest diff
    # fails every time a test is ADDED — which trains everyone to re-baseline reflexively
    # without reading the delta, and a gate that is always re-baselined is a gate that has
    # stopped being read. So the three cases are kept apart:
    #   changed  -> a real behaviour change. FAILS.
    #   vanished -> a baselined file no longer produces a record. FAILS (it stopped being
    #               measured, which is the vacuity failure this repo keeps rediscovering).
    #   new      -> informational only, never a failure.
    split_manifest() { # $1 = manifest, $2 = dest dir
        mkdir -p "$2"
        awk -v d="$2" '
            /^=== .* sha1=[0-9a-f]+ ===$/ { name=$2; f=d "/" name ".txt"; print > f; next }
            name != "" { print >> (d "/" name ".txt") }
        ' "$1"
    }
    split_manifest "$BASELINE" "$OUT/base"
    split_manifest "$OUT/manifest.txt" "$OUT/cur"

    changed=""; vanished=""; new=""; newly_unmeasured=""
    for f in "$OUT/base"/*.txt; do
        [ -e "$f" ] || continue
        b="$(basename "$f" .txt)"
        if [ ! -f "$OUT/cur/$b.txt" ]; then
            # With --only, the run is deliberately a subset; absence proves nothing.
            # A file skipped by CAPABILITY this run is not "vanished" — it is
            # deliberately no longer measured. Reported below, never a failure.
            case "$CAP_SKIPPED " in
                *" $b "*) newly_unmeasured="$newly_unmeasured $b" ;;
                *) [ -n "$ONLY" ] || vanished="$vanished $b" ;;
            esac
        elif ! cmp -s "$f" "$OUT/cur/$b.txt"; then
            changed="$changed $b"
        fi
    done
    for f in "$OUT/cur"/*.txt; do
        [ -e "$f" ] || continue
        b="$(basename "$f" .txt)"
        [ -f "$OUT/base/$b.txt" ] || new="$new $b"
    done

    if [ "$V_ROUTE" = 1 ]; then
        # The census: every file the baseline holds, by verdict. A token line from
        # tools/v_run.sh names why nothing ran; anything else is the program's output.
        : > "$OUT/v_census.tsv"
        n_same=0; n_refused=0; n_emitfail=0; n_cfail=0; n_differs=0; n_gone=0; n_zigonly=0
        # Zig-only by construction (tools/v_census_zigonly.txt): their own bucket, so the
        # five debt buckets can reach zero. A listed file that comes out identical means the
        # list is stale, which fails the census below.
        ZIGONLY=" $(grep -vE '^\s*(#|$)' "$REPO/tools/v_census_zigonly.txt" 2>/dev/null | cut -f1 | tr '\n' ' ')"
        stale_zigonly=""
        for f in "$OUT/base"/*.txt; do
            [ -e "$f" ] || continue
            b="$(basename "$f" .txt)"
            case " $vanished $newly_unmeasured " in *" $b "*) n_gone=$((n_gone+1)); printf '%s\tNO-RECORD\t\n' "$b" >> "$OUT/v_census.tsv"; continue ;; esac
            [ -f "$OUT/cur/$b.txt" ] || continue
            if cmp -s "$f" "$OUT/cur/$b.txt"; then
                case "$ZIGONLY " in *" $b "*) stale_zigonly="$stale_zigonly $b" ;; esac
                n_same=$((n_same+1)); printf '%s\tIDENTICAL\t\n' "$b" >> "$OUT/v_census.tsv"; continue
            fi
            case "$ZIGONLY " in *" $b "*)
                n_zigonly=$((n_zigonly+1))
                printf '%s\tZIG-ONLY\t%s\n' "$b" "$(awk -F'\t' -v n="$b" '$1==n {print $2 ": " $3}' "$REPO/tools/v_census_zigonly.txt")" >> "$OUT/v_census.tsv"
                continue ;;
            esac
            first=$(grep -m1 "^<<V-" "$OUT/cur/$b.txt" || sed -n 2p "$OUT/cur/$b.txt")  # a forwarded warning may precede the token
            case "$first" in
                "<<V-REFUSED:"*)  n_refused=$((n_refused+1));   kind=REFUSED ;;
                "<<V-EMITFAIL:"*) n_emitfail=$((n_emitfail+1)); kind=EMITFAIL ;;
                "<<V-CFAIL:"*)    n_cfail=$((n_cfail+1));       kind=CFAIL ;;
                *) n_differs=$((n_differs+1)); kind=DIFFERS
                   first=$(diff "$f" "$OUT/cur/$b.txt" | grep -v -E '^[<>] === ' | grep -m1 -E '^[<>] ') ;;
            esac
            printf '%s\t%s\t%s\n' "$b" "$kind" "${first:0:200}" >> "$OUT/v_census.tsv"
        done
        total=$((n_same+n_refused+n_emitfail+n_cfail+n_differs+n_gone+n_zigonly))
        echo "V-route census against the stored baseline: $total files"
        echo "  identical $n_same · differs $n_differs · does not build $n_cfail · refused $n_refused · emit failed $n_emitfail · no record $n_gone · zig-only $n_zigonly"
        # $OUT is removed on exit; the per-file table is kept where V_CENSUS_OUT says (CI
        # uploads it), else beside the checkout's other scratch.
        keep="${V_CENSUS_OUT:-$REPO/.zig-cache/v_census.tsv}"
        mkdir -p "$(dirname "$keep")" && cp "$OUT/v_census.tsv" "$keep"
        echo "  per file: $keep"
        # A runner that cannot run anything reports every file as "differs" or "does not
        # build": refuse rather than print that as a census.
        if [ "$n_same" -eq 0 ]; then
            echo "REFUSING: no file printed identically, so the runner is broken or V is missing -- not a census" >&2
            exit 2
        fi
        if [ -n "$stale_zigonly" ]; then
            echo "STALE: listed Zig-only in tools/v_census_zigonly.txt but IDENTICAL on V -- delete their lines:$stale_zigonly" >&2
            exit 1
        fi
        exit 0
    fi

    [ -n "$new" ] && echo "· new files not in baseline (informational):$new"
    [ -n "$newly_unmeasured" ] && echo "· in baseline but now excluded by capability (re-baseline to drop):$newly_unmeasured"

    if [ -z "$changed" ] && [ -z "$vanished" ]; then
        echo "✓ output-sweep gate PASS — $n_ok files, behaviour identical to baseline" \
             "($n_skipped skipped as nondeterministic); output-cache: $oc_hit hit / $oc_miss miss / $oc_mismatch emit-mismatch$([ "${ZBR_OCACHE:-1}" = 0 ] && echo ' (off)')"
        exit 0
    fi
    if [ -n "$vanished" ]; then
        echo "✗ output-sweep: baselined file(s) produced NO record — they stopped being" >&2
        echo "  measured, which is worse than failing:$vanished" >&2
    fi
    if [ -n "$changed" ]; then
        echo "✗ output-sweep: BEHAVIOUR CHANGED in:$changed" >&2
        for b in $changed; do
            echo >&2; echo "── $b ──" >&2
            diff -u "$OUT/base/$b.txt" "$OUT/cur/$b.txt" 2>&1 | head -30 >&2
        done
    fi
    echo >&2
    echo "A diff here is a BEHAVIOUR CHANGE, not a doc chore. Read it before re-baselining:" >&2
    echo "if the new output is correct, --update-baseline locks it in; if not, it is a bug." >&2
    exit 1
fi

echo "$n_ok files ran; $n_missing missing. (pass --gate to compare, --update-baseline to record)"
