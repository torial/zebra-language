#!/usr/bin/env bash
# THE RED-CHECK -- a new test must FAIL on the compiler before the change and PASS after it.
#
#   bash tools/redcheck.sh --base <zebra> --head <zebra> FIXTURE...
#   bash tools/redcheck.sh --base <zebra> --head <zebra> --since <git-ref>   # test/ files added since ref
#
# A test proves a fix only if it fails without the fix. CONTRIBUTING.md asked contributors to show
# that by pasting two runs; a pasted run can be wrong or invented, so CI runs this instead
# (.github/workflows/pr-redcheck.yml) with --base = a compiler built from the PR's base branch.
#
# The verdict is the SMOKE SUITE'S OWN: for each fixture, every line of tools/selfhost_smoke.sh
# that registers it (smoke_run, smoke_tc_fail, ...) is run through the suite's own helper
# functions, once with each compiler. Every registration must PASS on --head and FAIL on --base.
# Nothing here re-states what a fixture is supposed to print; the registration already does.
#
# A fixture that legitimately passes on the base (new coverage of behaviour that already worked)
# says so on any line: `# redcheck: passes-on-base <reason>` -- the reason is required. A test/
# file with no registration and no `main` is a dependency module and is skipped, said by name;
# test/boundary/ probes belong to boundary_check and are skipped too.
#
# CONTROLS, run first, or it REFUSES (exit 2): a planted registration must PASS on --head and a
# planted wrong expectation must FAIL on it -- otherwise "fails on base" could be a harness that
# fails everything, and "passes on head" one that passes everything. Byte-identical compilers are
# NOTED, not refused: a PR that adds tests and changes no compiler is a real case.
#
# Exit: 0 every new fixture fails on base and passes on head; 1 a fixture does not; 2 cannot check.
# CANNOT SEE: whether the registration asserts the RIGHT thing (review does), or a test whose
# registration is built in a loop or through a variable (reported as not registered).
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$REPO/tools/zig_toolchain.sh"
cd "$REPO"

BASE=""; HEAD_Z=""; SINCE=""; FIXTURES=()
while [ $# -gt 0 ]; do
    case "$1" in
        --base) BASE="$2"; shift 2 ;;
        --head) HEAD_Z="$2"; shift 2 ;;
        --since) SINCE="$2"; shift 2 ;;
        -h|--help) sed -n '2,6p' "$0"; exit 0 ;;
        -*) echo "redcheck: unknown option $1" >&2; exit 2 ;;
        *) FIXTURES+=("$1"); shift ;;
    esac
done
[ -n "$BASE" ] && [ -n "$HEAD_Z" ] || { echo "redcheck: --base and --head are both required" >&2; exit 2; }
for z in "$BASE" "$HEAD_Z"; do
    [ -x "$z" ] || { echo "redcheck: $z is not an executable compiler" >&2; exit 2; }
done
BASE="$(cd "$(dirname "$BASE")" && pwd)/$(basename "$BASE")"
HEAD_Z="$(cd "$(dirname "$HEAD_Z")" && pwd)/$(basename "$HEAD_Z")"
SAME=""
if cmp -s "$BASE" "$HEAD_Z"; then
    # Not a refusal: a PR that adds tests and changes no compiler is a real case, and every one
    # of its fixtures then reads the same on both -- which the per-fixture verdict says.
    SAME="note: --base and --head are byte-identical, so a fixture cannot fail on one and pass on the other"
fi
if [ -n "$SINCE" ]; then
    git rev-parse --verify -q "$SINCE^{commit}" >/dev/null || { echo "redcheck: --since $SINCE is not a commit" >&2; exit 2; }
    while IFS= read -r f; do FIXTURES+=("$f"); done < <(git diff --name-only --diff-filter=A "$SINCE" HEAD -- 'test/*.zbr' 'test/**/*.zbr')
fi

SMOKE="$REPO/tools/selfhost_smoke.sh"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/zbr_redcheck.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
# Every function the smoke script defines, so a registration line runs exactly as smoke runs it.
awk '/^[a-z_][a-z0-9_]*\(\) \{/{f=1} f{print} f&&/^\}/{f=0}' "$SMOKE" > "$WORK/helpers.sh"

# run_reg <compiler> <registration line> -> prints PASS or FAIL, keeps the output in $WORK/last.out
run_reg() {
    local z="$1" line="$2"
    ( set +e +u
      source "$REPO/tools/zig_build_lib.sh"
      source "$WORK/helpers.sh"
      ZEBRA="$z"; PASS=0; FAIL=0
      TMPDIR_OUT="$WORK/out.$$.$RANDOM"; mkdir -p "$TMPDIR_OUT"
      export ZBR_RUN_RETRY_FILE="$TMPDIR_OUT/infra-retries"
      eval "$line"
      echo "@@verdict $PASS $FAIL"
    ) > "$WORK/last.out" 2>&1
    local v; v=$(grep -a "^@@verdict " "$WORK/last.out" | tail -1)
    case "$v" in
        "@@verdict 1 0"|"@@verdict 2 0"|"@@verdict 3 0") echo PASS ;;
        *) echo FAIL ;;
    esac
}

# ── controls ──────────────────────────────────────────────────────────────────
printf 'def main()\n    print("redcheck-control")\n' > "$WORK/ctl.zbr"
c1=$(run_reg "$HEAD_Z" "smoke_run $WORK/ctl.zbr \"redcheck-control\"")
c2=$(run_reg "$HEAD_Z" "smoke_run $WORK/ctl.zbr \"a line it never prints\"")
if [ "$c1" != PASS ] || [ "$c2" != FAIL ]; then
    echo "redcheck: REFUSING -- control failed (a passing registration read $c1, a failing one read $c2); the harness cannot tell pass from fail" >&2
    sed 's/^/    /' "$WORK/last.out" | tail -8 >&2
    exit 2
fi

echo "red-check: base = $BASE"
echo "           head = $HEAD_Z"
[ -n "$SAME" ] && echo "red-check: $SAME"
if [ ${#FIXTURES[@]} -eq 0 ]; then
    echo "red-check: no new test fixtures${SINCE:+ since $SINCE}. Nothing to check."
    echo "red-check: CLEAN (0 fixtures)"
    exit 0
fi

bad=0; checked=0
for fx in "${FIXTURES[@]}"; do
    fx="${fx#./}"
    if [ ! -f "$fx" ]; then echo "  FAIL  $fx: no such file"; bad=$((bad + 1)); continue; fi
    case "$fx" in test/boundary/*) echo "  skip  $fx: a boundary probe (boundary_check runs it)"; continue ;; esac
    why=$(grep -m1 -oE '#[[:space:]]*redcheck:[[:space:]]*passes-on-base.*' "$fx" | sed -E 's/#[[:space:]]*redcheck:[[:space:]]*passes-on-base[[:space:]]*//')
    if grep -qE '#[[:space:]]*redcheck:[[:space:]]*passes-on-base' "$fx" && [ -z "$why" ]; then
        echo "  FAIL  $fx: \`# redcheck: passes-on-base\` needs a reason"; bad=$((bad + 1)); continue
    fi
    # registration lines: not comments, first word a smoke helper, the fixture path as a word
    regs=$(grep -nE "^[a-z_][a-z0-9_]*[[:space:]]+(\"?)$(printf '%s' "$fx" | sed 's/[.[\*^$/]/\\&/g')(\"?)([[:space:]]|\$)" "$SMOKE" | grep -E '^[0-9]+:smoke' || true)
    if [ -z "$regs" ]; then
        if grep -qE '^(def main|    static def main|class Main)|^test ' "$fx"; then
            echo "  FAIL  $fx: not registered in tools/selfhost_smoke.sh, so nothing asserts what it should do"
            bad=$((bad + 1))
        else
            echo "  skip  $fx: no registration and no main (a dependency module)"
        fi
        continue
    fi
    while IFS= read -r reg; do
        ln="${reg%%:*}"; line="${reg#*:}"
        checked=$((checked + 1))
        h=$(run_reg "$HEAD_Z" "$line"); hout=$(tail -6 "$WORK/last.out" | grep -v '^@@verdict')
        b=$(run_reg "$BASE" "$line")
        if [ "$h" != PASS ]; then
            echo "  FAIL  $fx (smoke:$ln): does not pass on head"
            printf '%s\n' "$hout" | sed 's/^/          /'
            bad=$((bad + 1))
        elif [ "$b" = PASS ] && [ -z "$why" ]; then
            echo "  FAIL  $fx (smoke:$ln): PASSES ON BASE too, so it does not test this change"
            echo "          (if it is new coverage of behaviour that already worked, add"
            echo "          \`# redcheck: passes-on-base <reason>\` to the fixture)"
            bad=$((bad + 1))
        elif [ "$b" = PASS ]; then
            echo "  ok    $fx (smoke:$ln): passes on head; passes on base too, declared: $why"
        else
            echo "  ok    $fx (smoke:$ln): fails on base, passes on head"
        fi
    done <<< "$regs"
done
if [ "$bad" -gt 0 ]; then
    echo "red-check: $bad FAILED ($checked registration(s) of ${#FIXTURES[@]} fixture(s))"
    exit 1
fi
echo "red-check: CLEAN ($checked registration(s) of ${#FIXTURES[@]} fixture(s))"
