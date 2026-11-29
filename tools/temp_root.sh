#!/usr/bin/env bash
# The gates' TEMP directory: <parent of the checkout>/.zebra-tmp/<checkout name>. SOURCE it
# (tools/zig_toolchain.sh and tools/scratch_paths.sh do; nearly every tool sources one of them).
# It exports ZBR_TMP and points TEMP, TMP and TMPDIR at it, so mktemp, Python's tempfile, the
# compiler's own temp mode (main.zbr reads TEMP, then TMPDIR, then TMP) and zig all use it.
#
# WHY (Sean, 2026-11-28: "we should not be using C:\Temp, it should be something in the
# C:\Projects folder"): every tier builds and runs hundreds of fresh executables, and the
# user temp directory is where the antivirus scans each one. Fable measured the cost on the
# GameEngine and moved zebra-sci's goldens into its own tree the same way.
#
# OUTSIDE THE CHECKOUT ON PURPOSE. cli_check and libui_pin_build_check refuse a scratch dir
# inside the repo (BUG-322: a relative-path bug passes from the repo and fails everywhere else),
# and a temp dir inside the tree would also be one more thing for git status and root-clean.
# A sibling of the checkout is in C:\Projects and in no repo. Two checkouts with the same name
# have different parents, so <parent>/.zebra-tmp/<name> is per-checkout without a hash.
#
# Override with ZBR_TMP_ROOT=<dir> (used as given). If the parent is not writable, the system
# temp stays and this says so on stderr -- never a silent fallback.
#
# Entries untouched for a day are pruned, at most once an hour, and only inside a directory
# whose path ends in /.zebra-tmp/<name>. The `bs-*` set (scratch_paths.sh: round-trip scratch,
# gate logs, --resume records kept 7 days) is left to doctor, tidy and gates.sh, which own it.
_tr_repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
if [ -n "${ZBR_TMP_ROOT:-}" ]; then
    _tr_dir="$ZBR_TMP_ROOT"
else
    _tr_dir="$(dirname "$_tr_repo")/.zebra-tmp/$(basename "$_tr_repo")"
fi
if mkdir -p "$_tr_dir" 2>/dev/null && [ -w "$_tr_dir" ]; then
    # TWO SPELLINGS ON WINDOWS. TMPDIR (and ZBR_TMP) stay POSIX (/c/Projects/...): tools put
    # "$TMPDIR/bin" on PATH for a stub zig, and a drive colon there splits PATH in two (the
    # first draft broke verdict-cache and bug302-control exactly so). TEMP and TMP get the
    # Windows spelling, which native programs -- the compiler, zig -- read.
    _tr_win="$_tr_dir"
    if command -v cygpath >/dev/null 2>&1; then
        _tr_win="$(cygpath -m "$_tr_dir")"
    fi
    export ZBR_TMP="$_tr_dir" TMPDIR="$_tr_dir" TEMP="$_tr_win" TMP="$_tr_win"
    case "$_tr_dir" in
        */.zebra-tmp/*)
            _tr_stamp="$_tr_dir/.pruned"
            if [ ! -f "$_tr_stamp" ] || [ -n "$(find "$_tr_stamp" -mmin +60 2>/dev/null)" ]; then
                : > "$_tr_stamp"
                find "$_tr_dir" -mindepth 1 -maxdepth 1 ! -name .pruned ! -name 'bs-*' -mmin +1440 \
                    -exec rm -rf {} + 2>/dev/null
            fi
            ;;
    esac
else
    echo "temp_root: cannot write $_tr_dir -- using the system temp (${TMPDIR:-${TEMP:-/tmp}})" >&2
fi
unset _tr_repo _tr_dir _tr_win _tr_stamp
