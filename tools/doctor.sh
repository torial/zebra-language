#!/usr/bin/env bash
# doctor.sh — is this working tree in a state where results can be trusted?
#
# Every check here corresponds to a failure we have ACTUALLY HIT, not a
# hypothetical. The dangerous ones are silent: they do not make things break,
# they make things LIE — you run a gate, it passes, and it measured the wrong
# compiler.
#
#   bash tools/doctor.sh          # report; exit 1 if anything is WRONG
#   bash tools/doctor.sh --fix    # also clear what is safely clearable
#
# Checks, and the incident behind each:
#   1. STALE GENERATED ZIG — selfhost/*.zig older than its *.zbr source. The
#      compiler you run is built from the .zig, so an un-regenerated edit means
#      you are testing the OLD compiler while believing it is new. `zig build
#      update-selfhost` silently skips regeneration (BUG-210), which is exactly
#      how this happens. This made a real fix (BUG-219) appear not to work.
#   2. ORPHANED COMPILERS — a zebra/zig process left by a killed or timed-out run
#      holds a lock on zig-out/bin; the next build dies with AccessDenied.
#   3. STALE BOOTSTRAP SCRATCH — /tmp/bs-zig or /tmp/bs-pre left by a killed
#      bootstrap_check make the next run fail for reasons unrelated to your change.
#   4. MISSING/UNRUNNABLE COMPILER — zig-out/bin/zebra.exe absent, or present but
#      unable to compile a hello-world.
#   5. HEADROOM — heavy gates are RAM-bound; the host has been loaded enough that
#      concurrent zig jobs got killed.
#   6. LEAKED KERNEL TOKENS (Windows) — Git Bash leaks a kernel Token per
#      process start until reboot; 2.29M of them (~6 GB) made smoke ~5x slow
#      on 2026-11-02 while no process showed the memory. Warning only.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$SCRIPT_DIR/.." && pwd)"
source "$REPO/tools/scratch_paths.sh"   # BUG-521: per-checkout ${ZBR_BS}-* scratch
cd "$REPO"
source "$REPO/tools/zig_toolchain.sh"   # the PINNED zig (.zig-version), not the shared ~/.zvm/bin default

FIX=0
[[ "${1:-}" == "--fix" ]] && FIX=1

WRONG=0
WARN=0
ok()    { printf '  \033[32mok\033[0m    %s\n' "$1"; }
warn()  { printf '  \033[33mwarn\033[0m  %s\n' "$1"; WARN=$((WARN+1)); }
wrong() { printf '  \033[31mWRONG\033[0m %s\n' "$1"; WRONG=$((WRONG+1)); }

echo "zebra doctor"
echo

# ── 1. stale generated .zig (the silent one) ─────────────────────────────────
stale=()
for zbr in selfhost/*.zbr; do
    zig="${zbr%.zbr}.zig"
    [[ -f "$zig" ]] || continue
    if [[ "$zbr" -nt "$zig" ]]; then
        stale+=("$(basename "$zbr")")
    fi
done
if [[ ${#stale[@]} -gt 0 ]]; then
    wrong "stale generated Zig — you would be testing the OLD compiler:"
    for f in "${stale[@]}"; do printf '           %s is newer than its .zig\n' "$f"; done
    printf '           fix: bash tools/rebuild.sh   (NOT `zig build update-selfhost` — BUG-210)\n'
else
    ok "generated selfhost/*.zig is current with its .zbr sources"
fi

# ── 1a. CRLF working copies of .zbr — git says CLEAN, the tokenizer says NO ─────────
# The tokenizer refuses '\r' (CLAUDE.md, "Line endings"). .gitattributes pins *.zbr to LF
# in the INDEX, which is exactly why this hides: a working copy rewritten with CRLF by an
# editor or a tool shows as unmodified in `git status` (git normalises on compare), every
# gate that never compiles that file stays green, and the first thing that reads it as
# source -- the round-trip regenerating selfhost/main.zbr -- fails with "unexpected '\r'".
# Found 2026-09-12: main.zbr CRLF on disk, index LF, status clean, daily green the night
# before, round-trip red the next morning. `git ls-files --eol` is the only instrument
# that sees it, and it is the shape the false-greens page calls the stale subject.
if command -v git >/dev/null 2>&1 && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    crlf_zbr="$(git ls-files --eol -- '*.zbr' 2>/dev/null | awk '$2=="w/crlf"{print $4}')"
    if [[ -n "$crlf_zbr" ]]; then
        wrong "CRLF working copy of a tracked .zbr — the tokenizer refuses it, and git status shows it CLEAN:"
        for f in $crlf_zbr; do printf '           %s\n' "$f"; done
        printf '           fix: sed -i '"'"'s/\r$//'"'"' <file>   (index is already LF; nothing to commit)\n'
    else
        ok "no tracked .zbr has a CRLF working copy"
    fi
fi

# ── 1b. was the BINARY built from the generated .zig? ────────────────────────
# Check 1 asks "is the .zig current with the .zbr". It does NOT ask whether the BINARY
# came from that .zig, and both must hold before a gate result means anything — a gate
# runs zebra.exe, not the source. Reachable, not theoretical: an interrupted rebuild on
# 2026-08-06 left regenerated .zig with an old binary, check 1 said "current", the
# hello-world probe passed (the OLD compiler is a working compiler, just not the one on
# disk), and doctor called the tree trustworthy.
#
# CONTENT, NOT MTIME — and this is the second attempt. The first compared timestamps and
# false-positived TWICE on healthy trees, because `bootstrap_check` RESTORES
# selfhost/*.zig from its snapshot: byte-identical content, fresh mtimes, every time the
# round-trip gate runs. Adding "...and the .zig differs from git" did not save it either
# — during any uncommitted selfhost change that is also true, so the check fired on a
# correct build and BLOCKED THE WHOLE TIER. A gate that blocks good work is worse than
# no gate.
#
# A hash of the generated set answers the actual question and is immune to both: an
# identical restore does not move it, and an interrupted regen does.
STAMP="zig-out/.selfhost-stamp"
ZEXE="zig-out/bin/zebra.exe"
# Linux (the cloud container) builds `zebra`, not `zebra.exe` (2026-09-08, same fix as rebuild.sh).
[[ "$(uname -s)" == Linux ]] && ZEXE="zig-out/bin/zebra"
if [[ -f "$ZEXE" ]] && compgen -G "selfhost/*.zig" >/dev/null; then
    # LC_ALL=C: the glob order follows the collation, so the writer (rebuild.sh) and this
    # reader must pin the same one or a current build reads as stale (2026-11-03).
    now_stamp="$(LC_ALL=C; cat selfhost/*.zig 2>/dev/null | sha1sum | cut -d' ' -f1)"
    if [[ -f "$STAMP" ]]; then
        if [[ "$(cat "$STAMP" 2>/dev/null)" != "$now_stamp" ]]; then
            wrong "zebra.exe was NOT built from the generated Zig now on disk:"
            printf '           the regen ran but the build did not finish — you would be testing the OLD compiler
'
            printf '           fix: bash tools/rebuild.sh --no-regen   (or zig build)
'
        else
            ok "zebra.exe was built from the generated selfhost/*.zig"
        fi
    else
        # Absent stamp is UNKNOWN, and says so rather than passing quietly — a build done
        # by plain `zig build` leaves none, and silence there would read as "verified".
        warn "no build stamp — cannot tell whether zebra.exe matches the generated Zig"
        printf '           (tools/rebuild.sh writes one; this is unknown, not clean)
'
    fi
fi

# ── 2. orphaned compilers holding locks ──────────────────────────────────────
orph=0
# Counting and killing are both scoped to THIS tree. The old code counted every
# zebra.exe/zig.exe on the machine and, under --fix, killed them all — which on
# 2026-08-01 meant a mutation run in a sibling worktree and the shared zvm zig.exe.
# A process in another checkout is not an orphan of ours and is not a reason to
# call this tree untrustworthy.
orph_out=$(bash "$SCRIPT_DIR/kill_orphans.sh" $([[ $FIX -eq 1 ]] || echo --count) 2>/dev/null)
orph=$(echo "$orph_out" | grep -c "killed orphaned\|would kill" || true)
echo "$orph_out" | grep "leaving alone" | sed 's/^/           /' || true
[[ $FIX -eq 1 ]] && echo "$orph_out" | grep "killed orphaned" | sed 's/^/          /' || true
if [[ $orph -gt 0 ]]; then
    if [[ $FIX -eq 1 ]]; then
        ok "cleared $orph orphaned compiler process(es)"
    else
        warn "$orph compiler process(es) running — if no build is active these are orphans"
        printf '           holding a lock on zig-out/bin causes AccessDenied; clear with --fix\n'
    fi
else
    ok "no orphaned compiler processes"
fi

# ── 3. stale bootstrap scratch ───────────────────────────────────────────────
stale_dirs=()
for d in ${ZBR_BS}-zig ${ZBR_BS}-pre /tmp/selfhost-smoke; do
    [[ -e "$d" ]] && stale_dirs+=("$d")
done
if [[ ${#stale_dirs[@]} -gt 0 ]]; then
    if [[ $FIX -eq 1 ]]; then
        rm -rf "${stale_dirs[@]}"
        ok "cleared stale scratch: ${stale_dirs[*]}"
    else
        warn "stale bootstrap scratch present: ${stale_dirs[*]}"
        printf '           left by a killed run; causes unrelated failures. clear with --fix\n'
    fi
else
    ok "no stale bootstrap scratch"
fi

# ── 4. the compiler actually works ───────────────────────────────────────────
if [[ ! -x "$ZEXE" ]]; then
    wrong "$ZEXE missing — run: bash tools/rebuild.sh"
else
    probe=$(mktemp -t doctor-XXXXXX).zbr
    printf 'def main()\n    print("doctor ok")\n' > "$probe"
    if out=$(timeout 180 "./$ZEXE" run "$probe" 2>&1) && grep -qF "doctor ok" <<<"$out"; then
        ok "zebra.exe compiles and runs a hello-world"
    else
        wrong "zebra.exe present but cannot run a hello-world"
        echo "$out" | tail -4 | sed 's/^/           /'
    fi
    rm -f "$probe"
fi

# ── 5. headroom ──────────────────────────────────────────────────────────────
load="$(bash "$SCRIPT_DIR/sysload.sh" 2>/dev/null || echo '')"
if [[ -n "$load" ]]; then
    free_gb="$(echo "$load" | grep -oE '[0-9]+\.[0-9]+ GB free' | grep -oE '^[0-9]+' || echo 99)"
    if [[ "$free_gb" -lt 4 ]]; then
        warn "low RAM — $load"
        printf '           heavy gates are RAM-bound; use JOBS=1 or wait\n'
    else
        ok "$load"
    fi
fi

# ── 6. leaked kernel tokens (Windows) ────────────────────────────────────────
# Every process an older Git Bash starts leaks one kernel Token until reboot
# (git-for-windows/git#6471; measured on MSYS 3.6.5, gone on 3.6.10 / Git
# 2.56.0.windows.4, 2026-11-02 -- but what leaked stays until reboot); a gate run starts hundreds of thousands. 2.29M of
# them held ~6 GB of paged pool on 2026-11-02 and smoke ran ~5x slow, with no
# process showing the memory. A warning, never WRONG: the tree is fine, the host
# is slow. An unreadable count says so rather than passing as zero.
if command -v powershell.exe >/dev/null 2>&1; then
    if kt="$(powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$SCRIPT_DIR/kernel_tokens.ps1")" 2>&1 | tr -d '\r')" \
        && [[ "$kt" =~ ^tokens=([0-9]+)\ pagedMB=([0-9]+)$ ]]; then
        ntok="${BASH_REMATCH[1]}"; nmb="${BASH_REMATCH[2]}"
        if [[ "$ntok" -ge 500000 ]]; then
            warn "$ntok kernel tokens alive, holding ${nmb} MB of paged pool — reboot recommended"
            printf '           older Git Bash leaks one per process start (git-for-windows/git#6471): reboot; on MSYS >= 3.6.10 another source leaks too (2026-12-24: 2.10M in 5 days, 0 per bash start), so updating Git alone does not cure it\n'
        else
            ok "kernel tokens: $ntok (${nmb} MB paged pool)"
        fi
    else
        warn "kernel token count unmeasured: ${kt:-no output from tools/kernel_tokens.ps1}"
    fi
fi

# ── 7. disk headroom (the zig cache never evicts) ────────────────────────────
# 2026-12-30: the disk was down to 83.5 GB free, and 94 GB of it was zig cache
# (this checkout's .zig-cache 66 GB in under three days of tiers, a worktree's
# 51 GB). Only the daily pruned, at 3 days, which a heavy stretch outruns. So:
# warn below ZBR_DISK_WARN_GB (default 120) and name the command, and say
# "unmeasured" rather than passing when df cannot answer. gates.sh prunes
# harder by itself below the same line (its housekeeping block).
disk_warn_gb="${ZBR_DISK_WARN_GB:-120}"
if disk_gb="$(df -Pk . 2>/dev/null | awk 'NR==2 {print int($4/1048576)}')" && [[ "$disk_gb" =~ ^[0-9]+$ ]]; then
    if [[ "$disk_gb" -lt "$disk_warn_gb" ]]; then
        warn "disk: ${disk_gb} GB free (under ${disk_warn_gb})"
        printf '           the zig cache is the usual cause: bash tools/prune_zig_cache.sh .zig-cache --days 1\n'
        printf '           (and the same in each worktree; the global cache is %%LOCALAPPDATA%%\\zig)\n'
    else
        ok "disk: ${disk_gb} GB free"
    fi
else
    warn "disk free space unmeasured (df gave no number)"
fi

echo
if [[ $WRONG -gt 0 ]]; then
    printf '\033[31mdoctor: %d problem(s) that would make results untrustworthy\033[0m\n' "$WRONG"
    exit 1
fi
if [[ $WARN -gt 0 ]]; then
    printf '\033[33mdoctor: %d warning(s) — safe to proceed, `--fix` clears what it can\033[0m\n' "$WARN"
    exit 0
fi
printf '\033[32mdoctor: environment sane\033[0m\n'
