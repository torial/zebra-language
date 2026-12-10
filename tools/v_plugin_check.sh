#!/usr/bin/env bash
# v_plugin_check.sh -- both sides of a Zebra plugin on the V route (DynLib on V, 2026-12-09).
# LIBRARY: `@export("sym") class Foo implements IFoo` under `zebra --target v` emits a
# plugin table (CodeGenV.zbr, genPluginTables): a C-ABI table of function pointers, ABI 1,
# carrying a hash of the interface, exported as `sym` from a `v -shared` build.
# HOST: `DynLib.open(path)`, `lib.lookup(IFoo, "sym")` and `lib.close()` in a Zebra program
# under `zebra --target v` (CodeGenV.zbr, genPluginHosts; the runtime's dynlib section over
# V's dl): the lookup checks the table and answers an IFoo whose methods call through it.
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
#   E6 a HOST looking up an interface with a List parameter, a class result or a throws
#      method, or one that extends another, is refused at emit by name; the float/bool
#      interface looked up beside them is not named (the control); nothing is written
#   E7 the hash a host checks for IGreeter is the hash the library's table carries AND the
#      Python oracle's: the two sides agree in what they emit, not only in what they call
#   E8 a host's file has the runtime's dynlib section and `import dl`, and says which
#      interfaces it loads; a program that opens no library has neither (the section is
#      left out, as sqlite's and http's are)
# BUILD legs (V and clang). B1-B4 drive the library from tools/fixtures/v_plugin/host.v, a
#   host written BY HAND in V: an oracle outside the emitter, and the only one with threads.
#   B1 hello: `Hello, World v7` through the table, and two lookups share one table (the
#      singleton the Zig route's @export factory is)
#   B2 threads: 12 host threads one after another, 8 at once, then main, each checking
#      every greeting: 0 wrong (every entry brackets the call with the library's collector)
#   B3 a library built against an interface with ONE MORE method: the host refuses by name
#   B4 a table that says ABI 2: the host refuses by name
# B3 and B4 are the negative controls: each must make the host refuse, or the hash and
# ABI checks are decoration.
# H1-H4 are Zebra hosts, emitted by this compiler:
#   H1 every kind both ways (int past 32 bits, float, bool, str empty and non-ASCII, no
#      result), state kept in the library's one object across three lookups (a local, a
#      parameter, a field), a megabyte of text kept in the host's heap alone and still whole
#      after the library has made and dropped 400 MB of other text, the library closed
#      twice: the eleven lines, exactly
#   H2 what stops a host stops it BY NAME and with a failing exit: a library that is not
#      there, a symbol that is not there, a call after close(), a lookup after close();
#      the same host's `hello` goes through (the control)
#   H3 the emitted host refuses the one-more-method library (the hash) and the ABI-2 one,
#      as the hand-written host does in B3 and B4
#   H4 a plugin that is itself a host: the relay opens the greeter (both blocks in one
#      library, the sink's type declared once)
# Red-checked 2026-12-09 on the EMITTED hosts, each guard taken out by hand: the sink
# without its copy keeps 0 of the megabyte's 32768 chunks (H1; it needs the stack scrub and
# the 400 MB -- with 64 MB and no scrub the library's bytes were never reused and the leg
# passed without the copy); the lookup without its hash check calls the one-more-method
# library and prints a greeting (H3); a method without its closed check dies of a
# segmentation fault with no word (H2).
# Why clang, both sides (measured 2026-12-09, V c4dee97, Windows): tcc on c4dee97 builds a
# DLL with an EMPTY export table and says nothing, even for a one-function library (fixed
# in 0.5.3; the engine seat counted the exports); a tcc host exits 127 on its first call into a clang library; and a tcc
# library a host closes crashes it at exit (vlang/v#33690). H1 and H2 close a CLANG library,
# which is sound; a tcc library is closed by no leg.
# CANNOT SEE: a host or a library of the Zig route (the two routes' libraries are not each
# other's), Linux or macOS, a tcc build of either side, two exported classes in one
# library, a host with threads of its own written in Zebra, DynLib.open inside a `throws`
# def (it stops there too, where the Zig route raises).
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

# ---- E6 / E7 / E8: the host side's emit -------------------------------------------------
mkdir -p "$W/hr" "$W/hm" "$W/hk"
hr=$("$ZEBRA" --target v --output-dir "$W/hr" "$F/host_refuse.zbr" 2>&1); rc=$?
miss=""
for m in "plugin method IBad.names: parameter \`xs\`" "plugin method IBad.make: its result" "plugin method IBad.risky throws" "DynLib.lookup(IMore): the interface is generic or extends another"; do
    echo "$hr" | grep -qF "$m" || miss="$miss [$m]"
done
if [ "$rc" -ne 0 ] && [ -z "$miss" ] && ! echo "$hr" | grep -qF "IFine" && [ ! -f "$W/hr/host_refuse.v" ]; then
    ok "E6 a host's lookup of an interface that cannot cross is refused by the method's name; the one that can is not; nothing written"
else bad "E6 host refusals (rc=$rc, missing:$miss; IFine named: $(echo "$hr" | grep -c 'IFine'))"; fi
hm=$("$ZEBRA" --target v --output-dir "$W/hm" "$F/host_modes.zbr" 2>&1); rc=$?
host_hash=$(grep -oE 't\.hash != 0x[0-9a-f]{16} \|\| t\.count != 2' "$W/hm/host_modes.v" 2>/dev/null | head -1 | grep -oE '0x[0-9a-f]{16}')
if [ "$rc" -eq 0 ] && [ -n "$host_hash" ] && [ "$host_hash" = "$emitted_hash" ] && [ "$host_hash" = "$oracle_hash" ]; then
    ok "E7 the hash the host checks ($host_hash, 2 methods) is the library table's and the oracle's"
else bad "E7 the host's hash '$host_hash' against the library's '$emitted_hash' and the oracle's '$oracle_hash' (rc=$rc)"; fi
hk=$("$ZEBRA" --target v --output-dir "$W/hk" "$F/host_kinds.zbr" 2>&1); rc=$?
if [ "$rc" -eq 0 ] && echo "$hk" | grep -qF "loads plugins as: IKinds" \
    && grep -q '^import dl$' "$W/hk/host_kinds.v" && grep -qF '// == dynlib begin ==' "$W/hk/host_kinds.v" \
    && ! grep -q '^import dl$' "$vf" && ! grep -qF 'zdynlib_' "$vf" && grep -qF '(the dynlib section is left out' "$vf"; then
    ok "E8 a host's file carries the dynlib section and its import and says what it loads; a file that opens no library carries neither"
else bad "E8 the dynlib section (rc=$rc; host says: $(echo "$hk" | grep -c 'loads plugins as'); import in host: $(grep -c '^import dl$' "$W/hk/host_kinds.v" 2>/dev/null); zdynlib_ in the library: $(grep -c 'zdynlib_' "$vf"))"; fi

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

# ---- H1-H4: Zebra hosts ----------------------------------------------------------------
mkdir -p "$W/k" "$W/b" "$W/hb"
"$ZEBRA" --target v --shared --output-dir "$W/k" "$F/kinds.zbr" > /dev/null 2>&1 || { echo "v-plugin: REFUSING -- kinds did not emit"; exit 2; }
"$ZEBRA" --target v --shared --output-dir "$W/b" "$F/both.zbr" > "$W/b/emit.txt" 2>&1 || { echo "v-plugin: REFUSING -- both did not emit"; exit 2; }
"$ZEBRA" --target v --output-dir "$W/hb" "$F/host_both.zbr" > /dev/null 2>&1 || { echo "v-plugin: REFUSING -- host_both did not emit"; exit 2; }
vbuild "$W/k" kinds -shared -gc boehm -enable-globals
vbuild "$W/b" both -shared -gc boehm -enable-globals
vbuild "$W/hk" host_kinds -gc boehm -enable-globals
vbuild "$W/hm" host_modes -gc boehm -enable-globals
vbuild "$W/hb" host_both -gc boehm -enable-globals
exe() { local f="$1"; [ -x "$f.exe" ] && f="$f.exe"; echo "$f"; }
d="$W/k"; libk=$(lib kinds); d="$W/b"; libb=$(lib both)
hk_exe=$(exe "$W/hk/host_kinds"); hm_exe=$(exe "$W/hm/host_modes"); hb_exe=$(exe "$W/hb/host_both")

want_kinds='add 42 0 9000000001
scale 6.0 -0.5
flip false true
both true false false
shout ABABAB|||
len 0 6 6
notes 2 last second, with a comma
shared 3 3 through another lookup
total 42
big 1048576 32768 of 32768 after 419430400 more (scrubbed true)
closed twice'
got=$(timeout 600 "$hk_exe" "$libk" 2>&1); rc=$?
if [ "$rc" -eq 0 ] && [ "$(echo "$got" | tr -d '\r')" = "$want_kinds" ]; then ok "H1 a Zebra host: every kind both ways, one object across three lookups, a megabyte whole after 400 MB of the library's churn, closed twice"
else bad "H1 host_kinds (rc=$rc): $(echo "$got" | tr -d '\r' | diff - <(echo "$want_kinds") | head -4 | tr '\n' '|')"; fi

h2=""
got=$(timeout 60 "$hm_exe" "$libg" hello 2>&1); rc=$?
[ "$rc" -eq 0 ] && echo "$got" | tr -d '\r' | grep -qxF "Hello, World v7" || h2="$h2 [hello: rc=$rc]"
stops() { # <mode> <the words it must stop with> <the line it must NOT reach>
    local out rc2
    out=$(timeout 60 "$hm_exe" "$libg" "$1" 2>&1); rc2=$?
    { [ "$rc2" -ne 0 ] && [ "$rc2" -ne 124 ] && echo "$out" | grep -qF "$2" && ! echo "$out" | grep -qF "$3"; } || h2="$h2 [$1: rc=$rc2, $(echo "$out" | head -2 | tr '\n' '|')]"
}
stops missing "DynLib.open failed: " "opened a library that is not there"
stops nosym "DynLib.lookup: symbol not found: no_such_symbol" "looked up a symbol that is not there"
stops closed "IGreeter.version: its library " "after close:"
stops closed-lookup "DynLib.lookup: greeter: the library " "looked up after close"
if [ -z "$h2" ]; then ok "H2 a library or a symbol that is not there, a call and a lookup after close(): each stops by name with a failing exit; hello goes through"
else bad "H2 host_modes:$h2"; fi

got=$(timeout 60 "$hm_exe" "$libm" hello 2>&1); rc=$?
got2=$(timeout 60 "$hm_exe" "$liba" hello 2>&1); rc2=$?
if [ "$rc" -ne 0 ] && echo "$got" | grep -qF "greeter was built against another IGreeter (its methods or their types differ)" \
    && [ "$rc2" -ne 0 ] && echo "$got2" | grep -qF "greeter speaks plugin table version 2, this program version 1"; then
    ok "H3 the emitted host refuses another IGreeter (the hash) and ABI 2, each by name"
else bad "H3 (rc=$rc: $(echo "$got" | head -1); rc=$rc2: $(echo "$got2" | head -1))"; fi

got=$(timeout 60 "$hb_exe" "$libb" "$libg" 2>&1); rc=$?
if [ "$rc" -eq 0 ] && echo "$got" | tr -d '\r' | grep -qxF "Hello, World (relayed, v7)" && [ "$(grep -c '^type ZPluginSink' "$W/b/both.v")" = 1 ]; then
    ok "H4 a plugin that is itself a host: the relay opens the greeter"
else bad "H4 host_both (rc=$rc): $(echo "$got" | head -2 | tr '\n' '|')"; fi

[ "$fail" = 0 ] && echo "v-plugin: $n/$n" || echo "v-plugin: FAILED"
exit "$fail"
