#!/usr/bin/env bash
# idle_slot.sh -- ONE machine slot for heavy local work, shared by the agent seats (2026-12-09).
#
# Sean, 2026-12-09: "set up CPU polling at 30 minute intervals, and if it is say below 70%,
# feel free to start some work locally." The machine is also his day-job machine, and two
# seats (the Zebra seat, the engine / V seat) work on it. Two pollers that both see "idle"
# in the same minute and both start a tier is exactly the contention this exists to avoid,
# so starting heavy work takes the SLOT, a lock both seats honour:
#
#   bash tools/idle_slot.sh poll --owner NAME [--threshold 70] [--interval 1800] [--min-ram-gb 6]
#       Every INTERVAL seconds: measure CPU over 60 s and free RAM. When CPU < THRESHOLD and
#       RAM is free enough AND nobody holds the slot, take it and EXIT 0 printing
#       "SLOT TAKEN". Otherwise print one WAIT line saying which condition held it back,
#       and sleep. Run it in the background: its exit is the signal to start.
#       --max-polls N stops after N samples with exit 3 and the line "TIMED OUT": a poller
#       whose launcher has gone (a tool call killed at its limit) must not take the slot
#       hours later with nobody there to use it, so a background poller should be bounded
#       inside its launcher's lifetime.
#   bash tools/idle_slot.sh release --owner NAME     give the slot back (refuses another's)
#   bash tools/idle_slot.sh status                   who holds it, since when, for what
#   bash tools/idle_slot.sh sample                   one 60 s measurement, nothing taken
#
# The lock is a directory (mkdir is atomic) at <parent of the checkout>/.zebra-tmp/
# machine-slot.lock, beside every checkout and worktree, holding an `owner` file. A slot
# held longer than 6 h is reported STALE by status and poll, and is never taken over
# silently: poll says so and keeps waiting; the holder or Sean releases it (--force).
#
# CPU is measured the way tools/sysload.sh does (every process's CPU time, summed, before
# and after; the delta over window x logical cores), because Win32_Processor.LoadPercentage
# is empty on this machine and read as 0 for months. Over 60 s, not 2: a two-second window
# lands inside or outside a compile burst by chance. A measurement that fails prints `?`
# and counts as BUSY -- never as idle.
#
# What holding the slot does NOT do: lower your work's priority or bound its threads. The
# standing rules still apply (<= 4 busy threads per seat, JOBS=2 tiers); the slot only says
# whose turn it is.
set -u
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
LOCK="${IDLE_SLOT_LOCK:-$(cd "$REPO/.." && pwd)/.zebra-tmp/machine-slot.lock}"
STALE_SECS=$((6 * 3600))

measure() { # prints "<cpu%|?> <free GB>"
    powershell -NoProfile -NonInteractive -Command '
      $os = Get-CimInstance Win32_OperatingSystem
      function Snap { $t = 0.0; foreach ($p in Get-Process) { try { $t += $p.TotalProcessorTime.TotalSeconds } catch {} }; $t }
      $cpu = "?"
      try {
        $n = [Environment]::ProcessorCount
        $a = Snap; $w = [Diagnostics.Stopwatch]::StartNew(); Start-Sleep -Seconds 60; $b = Snap
        $s = $w.Elapsed.TotalSeconds
        if ($n -gt 0 -and $s -gt 0 -and $b -ge $a) { $cpu = [math]::Round(100 * ($b - $a) / ($s * $n)) }
      } catch { $cpu = "?" }
      "{0} {1}" -f $cpu, [math]::Round($os.FreePhysicalMemory / 1048576, 1)
    ' 2>/dev/null | tr -d '\r' | tr -s ' '
}

holder() { [ -f "$LOCK/owner" ] && cat "$LOCK/owner"; }
age() { # seconds since the slot was taken, or empty
    [ -d "$LOCK" ] || return
    echo $(( $(date +%s) - $(stat -c %Y "$LOCK" 2>/dev/null || date +%s) ))
}

cmd=${1:-status}; shift || true
OWNER=""; THRESHOLD=70; INTERVAL=1800; MIN_RAM=6; FORCE=0; WHAT=""; MAX_POLLS=0
while [ $# -gt 0 ]; do
    case "$1" in
        --owner) OWNER=$2; shift ;;
        --threshold) THRESHOLD=$2; shift ;;
        --interval) INTERVAL=$2; shift ;;
        --min-ram-gb) MIN_RAM=$2; shift ;;
        --for) WHAT=$2; shift ;;
        --max-polls) MAX_POLLS=$2; shift ;;
        --force) FORCE=1 ;;
        *) echo "idle_slot: unknown argument '$1'" >&2; exit 2 ;;
    esac
    shift
done

case "$cmd" in
  status)
    if [ -d "$LOCK" ]; then
        a=$(age); s=""; [ "${a:-0}" -gt "$STALE_SECS" ] && s="  STALE (over 6 h): the holder should release it"
        echo "slot HELD: $(holder) -- for $((a / 60)) min$s"
    else echo "slot FREE"; fi ;;
  sample)
    read -r cpu ram <<< "$(measure)"
    echo "CPU ${cpu:-?}% over 60 s, RAM ${ram:-?} GB free" ;;
  release)
    [ -n "$OWNER" ] || { echo "idle_slot: release needs --owner" >&2; exit 2; }
    [ -d "$LOCK" ] || { echo "slot already FREE"; exit 0; }
    h=$(holder)
    case "$h" in
      "$OWNER "*|"$OWNER") ;;
      *) [ "$FORCE" = 1 ] || { echo "idle_slot: REFUSING -- the slot is held by '$h', not '$OWNER' (--force to override, Sean's call)" >&2; exit 1; } ;;
    esac
    rm -f "$LOCK/owner" && rmdir "$LOCK" && echo "slot RELEASED by $OWNER (was: $h)" ;;
  poll)
    [ -n "$OWNER" ] || { echo "idle_slot: poll needs --owner" >&2; exit 2; }
    mkdir -p "$(dirname "$LOCK")"
    polls=0
    while :; do
        polls=$((polls + 1))
        now=$(date '+%Y-%m-%d %H:%M')
        if [ -d "$LOCK" ]; then
            a=$(age); s=""; [ "${a:-0}" -gt "$STALE_SECS" ] && s=" (STALE, over 6 h)"
            echo "$now WAIT: slot held by $(holder)$s"
        else
            read -r cpu ram <<< "$(measure)"
            if [ "${cpu:-?}" = "?" ] || [ -z "${ram:-}" ]; then
                echo "$now WAIT: could not measure (cpu=${cpu:-?}, ram=${ram:-?}) -- unmeasured counts as busy"
            elif [ "$cpu" -ge "$THRESHOLD" ]; then
                echo "$now WAIT: CPU ${cpu}% >= ${THRESHOLD}% (RAM ${ram} GB free)"
            elif awk "BEGIN{exit !($ram < $MIN_RAM)}"; then
                echo "$now WAIT: RAM ${ram} GB free < ${MIN_RAM} GB (CPU ${cpu}%)"
            elif mkdir "$LOCK" 2>/dev/null; then
                echo "$OWNER since $now${WHAT:+ for $WHAT} (CPU ${cpu}%, RAM ${ram} GB at take)" > "$LOCK/owner"
                echo "$now SLOT TAKEN by $OWNER: CPU ${cpu}% < ${THRESHOLD}%, RAM ${ram} GB free"
                exit 0
            else
                echo "$now WAIT: idle, but another seat took the slot in the same minute ($(holder))"
            fi
        fi
        if [ "$MAX_POLLS" -gt 0 ] && [ "$polls" -ge "$MAX_POLLS" ]; then
            echo "$(date '+%Y-%m-%d %H:%M') TIMED OUT after $polls sample(s): slot NOT taken"
            exit 3
        fi
        sleep "$INTERVAL"
    done ;;
  *) echo "usage: idle_slot.sh poll|release|status|sample [--owner NAME] [--threshold PCT] [--interval SECS] [--min-ram-gb GB] [--for WHAT]" >&2; exit 2 ;;
esac
