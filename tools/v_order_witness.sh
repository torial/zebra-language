#!/bin/bash
# v_order_witness.sh -- the V route's evaluation order under a C compiler that runs a call's
# arguments RIGHT TO LEFT (gcc on Linux), which no Windows gate has: tcc and clang run them
# left to right, so a V-route order fault that leans on the C compiler passes every row of
# v_check.sh. BUG-881's fixtures (and BUG-882's) are emitted here with this tree's compiler,
# run on the Zig route for the control, then built and run inside WSL under gcc and clang.
#
#   bash tools/v_order_witness.sh            the fixtures
#   bash tools/v_order_witness.sh --control  only the instrument's own proof
#
# Needs WSL with gcc, clang and a V (WSL_V, default ~/v-latest/v), and the repo's pinned zig
# (tools/zig_toolchain.sh). ZEBRA=<zebra.exe> points it at another compiler: the one from
# before BUG-881's fix is red on every fixture under gcc. NOT a gate: it is a witness
# to run after touching the emitter's operand order (seqOpen / seqSee / opHow).
#
# The instrument proves itself first, every run: a V program whose two arguments each write a
# log must log "ba" under gcc (the order this witness exists to see) and "ab" under clang. If
# gcc logs "ab" here, this gcc does not run arguments right to left and an IDENTICAL below
# would prove nothing: the script refuses to report (exit 3).
# Exit: 0 every fixture identical under both; 1 a fixture differs or did not build; 2 usage /
# no WSL; 3 the control failed.
set -u
WT="$(cd "$(dirname "$0")/.." && pwd -W)"   # (Git Bash: C:/..., which both the compiler and the /mnt path below want)
source "$(dirname "${BASH_SOURCE[0]}")/zig_toolchain.sh"   # the pinned zig: the control is the Zig route's run
ZEBRA="${ZEBRA:-$WT/zig-out/bin/zebra.exe}"
WSL_V="${WSL_V:-\$HOME/v-latest/v}"
OUT="$WT/.zig-cache/v_order_witness"
FIXTURES="bug881_v_operand_order_test bug881_v_operand_places_test bug881_v_operand_receivers_test bug881_v_reads_before_calls_test bug881_v_stores_and_ranges_test bug881_v_no_statement_test bug882_v_long_chain_test bug886_chained_cmp_order_test bug889_struct_element_place_test bug889_struct_element_edges_test"
command -v wsl > /dev/null || { echo "v_order_witness: no wsl on this machine: UNMEASURED"; exit 2; }   # hazard-ok:H2 a witness run by hand, called by no gate; this line only asks whether wsl exists
[ -x "$ZEBRA" ] || { echo "v_order_witness: no compiler at $ZEBRA (build first, or ZEBRA=...)"; exit 2; }
rm -rf "$OUT"; mkdir -p "$OUT/tmp" "$OUT/control"
export TEMP="$OUT/tmp" TMP="$OUT/tmp" TMPDIR="$OUT/tmp" V_C_ERROR_BUG_REPORT_DISABLED=1

cat > "$OUT/control/order.v" <<'EOF'
__global lg = ''

fn note(tag string, v i64) i64 {
	lg += tag
	return v
}

fn add(a i64, b i64) i64 {
	return a + b
}

fn main() {
	x := add(note('a', 1), note('b', 2))
	println('${x} ${lg}')
}
EOF

only_control=false
[ "${1:-}" = "--control" ] && only_control=true
if ! $only_control; then
  for t in $FIXTURES; do
    mkdir -p "$OUT/$t"
    ( cd "$WT" && "$ZEBRA" "test/$t.zbr" > "$OUT/$t/control.txt" 2> "$OUT/$t/zig_err.txt" ) || { echo "v_order_witness: $t failed on the Zig route (no control): $(head -2 "$OUT/$t/zig_err.txt")"; exit 1; }
    ( cd "$WT" && "$ZEBRA" --target v --output-dir "$OUT/$t" "test/$t.zbr" > "$OUT/$t/emit.txt" 2>&1 )
    [ -f "$OUT/$t/${t}_prog.v" ] || { echo "v_order_witness: $t was not emitted: $(grep -m2 -i refused "$OUT/$t/emit.txt")"; exit 1; }
  done
fi

# inside WSL: the tree is read through /mnt, the builds are made in the WSL home (a build under
# /mnt is slow and V's cache does not like it)
WOUT="/mnt/$(echo "$OUT" | sed -E 's|^([A-Za-z]):|\L\1|')"
cat > "$OUT/inside.sh" <<EOF
#!/bin/bash
export V_C_ERROR_BUG_REPORT_DISABLED=1
V=$WSL_V
W=\$HOME/.cache/zebra-v-order-witness; rm -rf \$W; mkdir -p \$W/tmp; export VTMP=\$W/tmp TMPDIR=\$W/tmp
[ -x "\$V" ] || { echo "CONTROL FAILED: no V at \$V inside WSL (WSL_V=...)"; exit 3; }
for cc in gcc clang; do command -v \$cc > /dev/null || { echo "CONTROL FAILED: no \$cc inside WSL"; exit 3; }; done
cp $WOUT/control/order.v \$W/order.v
for cc in gcc clang; do
  ( cd \$W && \$V -gc none -enable-globals -cc \$cc -o \$W/order_\$cc order.v > \$W/order_\$cc.build 2>&1 )
  [ -x \$W/order_\$cc ] || { echo "CONTROL FAILED: the control program did not build under \$cc: \$(grep -m1 error \$W/order_\$cc.build)"; exit 3; }
done
g=\$(\$W/order_gcc); c=\$(\$W/order_clang)
if [ "\$g" != "3 ba" ]; then echo "CONTROL FAILED: under gcc the control printed '\$g', not '3 ba': this gcc does not run arguments right to left, so it cannot witness the order"; exit 3; fi
if [ "\$c" != "3 ab" ]; then echo "CONTROL FAILED: under clang the control printed '\$c', not '3 ab'"; exit 3; fi
echo "control: ok -- plain V runs two arguments b then a under gcc, a then b under clang (\$(gcc --version | head -1); \$(\$V version))"
$only_control && exit 0
bad=0
for t in $FIXTURES; do
  mkdir -p \$W/\$t; cp $WOUT/\$t/\${t}_prog.v \$W/\$t/; tr -d '\\r' < $WOUT/\$t/control.txt > \$W/\$t/control.txt
  for cc in gcc clang; do
    ( cd \$W/\$t && timeout 600 \$V -gc none -enable-globals -cc \$cc -o \$W/\$t/prog_\$cc \${t}_prog.v > \$W/\$t/build_\$cc.txt 2>&1 )
    if [ ! -x \$W/\$t/prog_\$cc ]; then echo "\$t \$cc: BUILD FAILED: \$(grep -m2 error \$W/\$t/build_\$cc.txt | cut -c1-200)"; bad=1; continue; fi
    timeout 120 \$W/\$t/prog_\$cc > \$W/\$t/out_\$cc.txt 2> \$W/\$t/err_\$cc.txt
    if diff -q \$W/\$t/out_\$cc.txt \$W/\$t/control.txt > /dev/null; then echo "\$t \$cc: IDENTICAL (\$(grep -c . \$W/\$t/control.txt) lines as the Zig route's)"
    else echo "\$t \$cc: DIFFERS in \$(diff \$W/\$t/control.txt \$W/\$t/out_\$cc.txt | grep -c '^<') of \$(grep -c . \$W/\$t/control.txt) lines"; diff \$W/\$t/control.txt \$W/\$t/out_\$cc.txt | head -8; bad=1; fi
  done
done
exit \$bad
EOF
MSYS_NO_PATHCONV=1 wsl -e bash "$WOUT/inside.sh"   # hazard-ok:H2 a witness run by hand, called by no gate: gcc on Linux is the one compiler here that runs arguments right to left
rc=$?
case $rc in
  0) $only_control && echo "v_order_witness: the control holds" || echo "v_order_witness: ok -- every fixture runs as the Zig route's under gcc (arguments right to left) and under clang" ;;
  3) echo "v_order_witness: REFUSED -- the instrument could not prove it sees an argument order; nothing above is a result" ;;
  *) echo "v_order_witness: FAILED -- a fixture's order leans on the C compiler" ;;
esac
exit $rc
