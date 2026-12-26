#!/bin/bash
# walk_links.sh -- the V route's Dir.walk on Linux with links in the tree (GH-172's rule:
# Dir.walk lists regular files only; a link is neither followed nor listed; Dir.list names
# every entry). No Windows gate has a link in a tree, and V's lstat follows links there, so
# this is the one place the rule is seen. Run from Git Bash on Windows: the program
# (tools/fixtures/walk_links.zbr) is emitted here by this tree's compiler, then built and run
# inside WSL (WSL_V, default ~/v-0.5.3-rel/v/v). NOT a gate: a witness to run by hand after
# touching the V runtime's walk (zr_walk_into, zr_is_regular).
#
#   bash tools/walk_links.sh
#
# Three runs:
#   control  a tree with no link in it: the walk is its two files (the instrument sees files)
#   links    the same tree plus a file link, a directory link, a dangling link and a fifo:
#            the walk must be the SAME two files, the list must name all six entries
#   red      the emitted program with the link test taken out of the walk: the directory
#            link must then be FOLLOWED (sub's file listed a second time under the link),
#            or the witness cannot see what the rule is for (exit 3)
# Exit 0 as described, 1 the rule does not hold, 2 usage / no WSL / not emitted, 3 the control
# or the red failed.
set -u
WT="$(cd "$(dirname "$0")/.." && pwd -W)"   # (Git Bash: C:/..., which the compiler and the /mnt path below want)
source "$WT/tools/zig_toolchain.sh"   # the pinned zig (the emit to V starts no zig; the tree's rule for a script that runs the compiler)
ZEBRA="${ZEBRA:-$WT/zig-out/bin/zebra.exe}"
WSL_V="${WSL_V:-\$HOME/v-0.5.3-rel/v/v}"
OUT="$WT/.zig-cache/walk_links"
command -v wsl > /dev/null || { echo "walk_links: no wsl on this machine: UNMEASURED"; exit 2; }   # hazard-ok:H2 a witness run by hand, called by no gate; this line only asks whether wsl exists
[ -x "$ZEBRA" ] || { echo "walk_links: no compiler at $ZEBRA"; exit 2; }
mkdir -p "$OUT/tmp"
export TEMP="$OUT/tmp" TMP="$OUT/tmp" TMPDIR="$OUT/tmp" V_C_ERROR_BUG_REPORT_DISABLED=1
cp "$WT/selfhost/zebra_rt.v" "$WT/zig-out/bin/zebra_rt.v"
rm -f "$OUT"/walk_links*.v
"$ZEBRA" --target v --output-dir "$OUT" "$WT/tools/fixtures/walk_links.zbr" > "$OUT/emit.txt" 2>&1
PROG="$(ls "$OUT"/walk_links*.v 2>/dev/null | head -1)"
[ -n "$PROG" ] || { echo "walk_links: not emitted: $(grep -m2 -i -E 'refused|error' "$OUT/emit.txt")"; exit 2; }
# the red: the same program with the walk's link test taken out
n=$(grep -c 'if os.is_link(zr_p) {' "$PROG")
[ "$n" = 1 ] || { echo "walk_links: the link test is in the emitted program $n times, 1 expected: the red cannot be made"; exit 3; }
python -P -E - "$PROG" "$OUT/red_prog.v" <<'EOF'
import sys
s = open(sys.argv[1], encoding='utf-8').read()
a = 'if os.is_link(zr_p) {'
assert s.count(a) == 1
open(sys.argv[2], 'w', encoding='utf-8', newline='\n').write(s.replace(a, 'if false && os.is_link(zr_p) {'))
EOF
cp "$PROG" "$OUT/good_prog.v"
MNT="/mnt/$(echo "$OUT" | sed -E 's|^([A-Za-z]):|\L\1|')"

cat > "$OUT/inner.sh" <<'EOF'
set -u
V="$1"; SRC="$2"
W="$HOME/walk_links_witness"
mv "$W" "$W.old.$$" 2>/dev/null
mkdir -p "$W/build" "$W/plain/sub" "$W/tree/sub"
export VTMP="$W/build" TMPDIR="$W/build" V_C_ERROR_BUG_REPORT_DISABLED=1
echo "v: $($V version)  cc: $(cc --version | head -1)"
for k in good red; do
  cp "$SRC/${k}_prog.v" "$W/build/${k}_prog.v"
  "$V" -gc none -enable-globals -o "$W/build/$k" "$W/build/${k}_prog.v" > "$W/build/$k.build.txt" 2>&1 \
    || { echo "BUILD-FAILED $k: $(grep -m3 -i error "$W/build/$k.build.txt")"; exit 2; }
done
for t in plain tree; do echo a > "$W/$t/a.txt"; echo b > "$W/$t/sub/b.txt"; done
( cd "$W/tree" && ln -s a.txt link_to_a && ln -s sub link_to_sub && ln -s nowhere dangling && mkfifo pipe )
echo "tree: $(cd "$W/tree" && ls -la | tail -n +2 | awk '{print $1, $9, $10, $11}' | tr '\n' ';')"
cd "$W"
echo "== control"; ./build/good plain; echo "exit $?"
echo "== links";   ./build/good tree;  echo "exit $?"
echo "== red";     ./build/red tree;   echo "exit $?"
EOF
MSYS_NO_PATHCONV=1 wsl -e bash -lc "bash '$MNT/inner.sh' $WSL_V '$MNT'" > "$OUT/run.txt" 2>&1 < /dev/null   # hazard-ok:H2 a witness run by hand, called by no gate: Linux is the one system here whose lstat sees a link
tr -d '\r' < "$OUT/run.txt" > "$OUT/run_lf.txt"
cat "$OUT/run_lf.txt"
sec() { awk -v s="== $1" '$0==s{on=1;next} /^== /{on=0} on' "$OUT/run_lf.txt"; }
want_plain="$(printf 'walk plain/a.txt\nwalk plain/sub/b.txt\nlist a.txt\nlist sub\ndone\nexit 0')"
want_links="$(printf 'walk tree/a.txt\nwalk tree/sub/b.txt\nlist a.txt\nlist dangling\nlist link_to_a\nlist link_to_sub\nlist pipe\nlist sub\ndone\nexit 0')"
echo "----"
[ "$(sec control)" = "$want_plain" ] || { echo "walk_links: CONTROL FAILED -- a tree with no link in it did not walk as its two files"; exit 3; }
sec red | grep -q '^walk tree/link_to_sub/b.txt$' || { echo "walk_links: RED FAILED -- with the link test out the directory link was not followed: this witness cannot see the rule"; exit 3; }
if [ "$(sec links)" = "$want_links" ]; then
  echo "walk_links: ok -- the walk of a tree with a file link, a directory link, a dangling link and a fifo is its two regular files; the list names all six entries; with the link test out the directory link is followed (red)"
  exit 0
fi
echo "walk_links: FAILED -- wanted:"; echo "$want_links"; exit 1
