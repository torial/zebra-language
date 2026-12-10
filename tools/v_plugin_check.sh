#!/usr/bin/env bash
# v_plugin_check.sh -- the LIBRARY side of a Zebra plugin on the V route (DynLib on V,
# 2026-12-09). `@export("sym") class Foo implements IFoo` under `zebra --target v` emits a
# plugin table (CodeGenV.zbr, genPluginTables): a C-ABI table of function pointers, ABI 1,
# carrying a hash of the interface, exported as `sym` from a `v -shared` build.
#
#   bash tools/v_plugin_check.sh --emit-only      the emit legs: no V, no C compiler
#   V=<v.exe> CLANG=<clang.exe> bash tools/v_plugin_check.sh   all legs
#
# EMIT legs (the compiler alone):
#   E1 the greeter emits a table, reports `greeter (IGreeter)`, and the emitted interface
#      text is `IGreeter|greet(str):str|version():int` -- the GOLDEN the host side must
#      match (pluginIfaceText is shared by both sides)
#   E2 the emitted hash equals FNV-1a 64 of that text computed HERE, in Python -- an oracle
#      outside the compiler, so a broken hash cannot agree with itself
#   E3 a List parameter, a class result and a throws method are refused at emit, each by
#      the method's name; the float/bool method beside them is not named (the control)
#   E4 an @export class with two interfaces gets a table for the FIRST, as on the Zig route;
#      E5 --no-gc with a table is refused
#      before anything is written
# BUILD legs (V and clang; the host is tools/fixtures/v_plugin/host.v, written by hand --
#   the host side, DynLib.lookup on V, is the engine seat's and replaces it when it lands):
#   B1 hello: `Hello, World v7` through the table, and two lookups share one table (the
#      singleton the Zig route's @export factory is)
#   B2 threads: 12 host threads one after another, 8 at once, then main, each checking
#      every greeting: 0 wrong (every entry brackets the call with the library's collector)
#   B3 a library built against an interface with ONE MORE method: the host refuses by name
#   B4 a table that says ABI 2: the host refuses by name
# B3 and B4 are the negative controls: each must make the host refuse, or the hash and
# ABI checks are decoration.
# Why clang, both sides (measured 2026-12-09, V c4dee97, Windows): tcc links V's math
# module with a .def that becomes the DLL's whole export list (the table's symbol is not
# exported); a tcc host exits 127 on its first call into a clang library; and a tcc
# library a host closes crashes it at exit (vlang/v#33690). So no leg closes the library.
# CANNOT SEE: the host side's own refusals (the engine seat's), a host that is not V,
# Linux or macOS, closing a library, two exported classes in one library.
set -u
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
source "$REPO/tools/zig_toolchain.sh"   # pinned zig + checkout TEMP (hazard_lint H14)
ZEBRA=${ZEBRA:-$REPO/zig-out/bin/zebra.exe}
[ -x "$ZEBRA" ] || [ ! -x "${ZEBRA%.exe}" ] || ZEBRA="${ZEBRA%.exe}"
F="$REPO/tools/fixtures/v_plugin"
PY=${PY:-python}
EMIT_ONLY=0; [ "${1:-}" = "--emit-only" ] && EMIT_ONLY=1

W=$(mktemp -d "${TMPDIR:-/tmp}/zbr-vplugin.XXXXXX") || { echo "v-plugin: REFUSING -- mktemp failed"; exit 2; }
cleanup() { case "$W" in */zbr-vplugin.*) rm -rf -- "$W" ;; esac; }
trap cleanup EXIT
fail=0; n=0
ok()  { n=$((n + 1)); echo "  ok   $1"; }
bad() { n=$((n + 1)); fail=1; echo "  FAIL $1"; }

# ---- E1 / E2 --------------------------------------------------------------------------
mkdir -p "$W/g"
out=$("$ZEBRA" --target v --shared --output-dir "$W/g" "$F/greeter_fast.zbr" 2>&1)
vf="$W/g/greeter_fast.v"
[ -f "$vf" ] || { echo "v-plugin: REFUSING -- the greeter emitted nothing: $(echo "$out" | tail -1)"; exit 2; }
want_text='IGreeter|greet(str):str|version():int'
if echo "$out" | grep -qF "plugin table(s) exported: greeter (IGreeter)" && grep -qF -- "-- $want_text" "$vf"; then
    ok "E1 the table is emitted and its interface text is $want_text"
else bad "E1 the greeter's table or its interface text is not what the golden says ($want_text)"; fi
emitted_hash=$(grep -oE 'hash:  0x[0-9a-f]{16}' "$vf" | head -1 | sed 's/hash:  //')
oracle_hash=$("$PY" -c "
import sys
h = 0xcbf29ce484222325
for b in sys.argv[1].encode(): h = ((h ^ b) * 0x100000001b3) & 0xffffffffffffffff
print('0x%016x' % h)" "$want_text" 2>/dev/null)
[ -n "$oracle_hash" ] || { echo "v-plugin: REFUSING -- the Python FNV oracle printed nothing ($PY)"; exit 2; }
if [ "$emitted_hash" = "$oracle_hash" ]; then ok "E2 the emitted hash $emitted_hash is FNV-1a 64 of the text, computed outside the compiler"
else bad "E2 the emitted hash '$emitted_hash' is not FNV-1a 64 of the text ($oracle_hash)"; fi

# ---- E3 / E4 / E5 ---------------------------------------------------------------------
mkdir -p "$W/r"
rt=$("$ZEBRA" --target v --shared --output-dir "$W/r" "$F/refuse_types.zbr" 2>&1); rc=$?
miss=""
for m in "IBad.names: parameter \`xs\`" "IBad.make: its result" "IBad.risky throws"; do
    echo "$rt" | grep -qF "plugin method $m" || miss="$miss [$m]"
done
echo "$rt" | grep -qF "@export class Bad: its init takes arguments" || miss="$miss [init with arguments]"
if [ "$rc" -ne 0 ] && [ -z "$miss" ] && ! echo "$rt" | grep -qF "IBad.fine" && [ ! -f "$W/r/refuse_types.v" ]; then
    ok "E3 a List parameter, a class result, a throws method and an init with arguments are refused by name; the float/bool method is not"
else bad "E3 refusals (rc=$rc, missing:$miss; IBad.fine named: $(echo "$rt" | grep -c 'IBad.fine'))"; fi
r2=$("$ZEBRA" --target v --shared --output-dir "$W/r" "$F/two_ifaces.zbr" 2>&1); rc=$?
if [ "$rc" -eq 0 ] && grep -qF -- "-- IA|a():int" "$W/r/two_ifaces.v" && ! grep -qF "IB|b():int" "$W/r/two_ifaces.v"; then ok "E4 two interfaces: the table carries the first (IA), as the Zig route's factory does"
else bad "E4 an @export class with two interfaces did not get a table for the first (rc=$rc)"; fi
r3=$("$ZEBRA" --target v --shared --no-gc --output-dir "$W/r" "$F/greeter_fast.zbr" 2>&1); rc=$?
if [ "$rc" -ne 0 ] && echo "$r3" | grep -qF "a plugin table needs V's collector: drop --no-gc" && [ ! -f "$W/r/greeter_fast.v" ]; then ok "E5 --no-gc with a table is refused, nothing written"
else bad "E5 --no-gc with a table was not refused (rc=$rc)"; fi

if [ "$EMIT_ONLY" = 1 ]; then
    [ "$fail" = 0 ] && echo "v-plugin: emit legs $n/$n" || echo "v-plugin: FAILED (emit legs)"
    exit "$fail"
fi

# ---- BUILD legs -----------------------------------------------------------------------
V=${V:-}; CLANG=${CLANG:-}
[ -n "$V" ] && [ -x "$V" ] || { echo "v-plugin: REFUSING the build legs -- V=<v.exe> is not set or not there ('$V'); --emit-only runs the rest"; exit 2; }
[ -n "$CLANG" ] && [ -x "$CLANG" ] || { echo "v-plugin: REFUSING the build legs -- CLANG=<clang.exe> is not set or not there ('$CLANG'): on Windows both sides must be clang (header)"; exit 2; }
export V_MACOS_V3_NO_FALLBACK=1
vbuild() { # <dir> <name> [extra flags]: a clang build, its first error kept
    local d=$1 nm=$2; shift 2
    (cd "$d" && "$V" -cc "$CLANG" "$@" -o "$nm" "$nm.v" > build.txt 2>&1) \
        || { echo "v-plugin: REFUSING -- V did not build $nm: $(grep -v notice "$d/build.txt" | grep -m1 -i error)"; exit 2; }
}
lib() { local f="$d/$1.dll"; [ -f "$f" ] || f="$d/lib$1.so"; [ -f "$f" ] || f="$d/$1.so"; echo "$f"; }
mkdir -p "$W/m" "$W/h"
"$ZEBRA" --target v --shared --output-dir "$W/m" "$F/greeter_more.zbr" > /dev/null 2>&1 || { echo "v-plugin: REFUSING -- greeter_more did not emit"; exit 2; }
sed 's/\t\t\tabi:   1/\t\t\tabi:   2/' "$vf" > "$W/m/greeter_abi2.v"
grep -q 'abi:   2' "$W/m/greeter_abi2.v" || { echo "v-plugin: REFUSING -- could not make the ABI-2 control (the table's abi line moved)"; exit 2; }
cp "$F/host.v" "$W/h/host.v"
vbuild "$W/g" greeter_fast -shared -gc boehm -enable-globals
vbuild "$W/m" greeter_more -shared -gc boehm -enable-globals
vbuild "$W/m" greeter_abi2 -shared -gc boehm -enable-globals
vbuild "$W/h" host -gc boehm
host="$W/h/host"; [ -x "$host.exe" ] && host="$host.exe"
d="$W/g"; libg=$(lib greeter_fast); d="$W/m"; libm=$(lib greeter_more); liba=$(lib greeter_abi2)

got=$(timeout 120 "$host" "$libg" hello 2>&1)
if echo "$got" | grep -qxF "Hello, World v7" && echo "$got" | grep -qxF "same table: true"; then ok "B1 Hello, World v7 through the table; two lookups share one table"
else bad "B1 hello: $(echo "$got" | head -3 | tr '\n' '|')"; fi
got=$(timeout 600 "$host" "$libg" threads 2>&1)
if echo "$got" | grep -qxF "threads: 0 wrong of 4200"; then ok "B2 4200 greetings from 21 host threads (12 in turn, 8 at once, main): 0 wrong"
else bad "B2 threads: $(echo "$got" | tail -2 | tr '\n' '|')"; fi
got=$(timeout 60 "$host" "$libm" hello 2>&1)
if echo "$got" | grep -qF "greeter was built against another IGreeter (its methods or their types differ)"; then ok "B3 an interface with one more method is refused by name (the hash)"
else bad "B3 the host did not refuse a library built against another IGreeter: $(echo "$got" | head -2 | tr '\n' '|')"; fi
got=$(timeout 60 "$host" "$liba" hello 2>&1)
if echo "$got" | grep -qF "greeter speaks plugin table version 2, this program version 1"; then ok "B4 ABI 2 is refused by name"
else bad "B4 the host did not refuse ABI 2: $(echo "$got" | head -2 | tr '\n' '|')"; fi

[ "$fail" = 0 ] && echo "v-plugin: $n/$n" || echo "v-plugin: FAILED"
exit "$fail"
