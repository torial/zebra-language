module main

// v_plugin_check.sh's HAND-WRITTEN host for the library side of the Zebra plugin table
//   greet(str):str, version():int  -- hash of "IGreeter|greet(str):str|version():int".
// Usage: host <lib> <mode>   mode: hello | threads
import dl
import os

const zp_abi = u32(1)
const zp_hash_igreeter = u64(0x29bc3f4fb0b36c06)

type ZSink = fn (ctx voidptr, p &u8, n i64)

struct ZPluginTable {
	abi     u32
	count   u32
	hash    u64
	self    voidptr
	greet   fn (voidptr, &u8, i64, voidptr, ZSink) = unsafe { nil }
	version fn (voidptr) i64 = unsafe { nil }
}

struct ZTaken {
mut:
	s string
}

fn zp_take(ctx voidptr, p &u8, n i64) {
	mut t := unsafe { &ZTaken(ctx) }
	t.s = unsafe { p.vstring_with_len(int(n)) }.clone()
}

type FnTable = fn () &ZPluginTable

fn lookup(h voidptr, sym string) &ZPluginTable {
	p := dl.sym(h, sym)
	if p == unsafe { nil } {
		panic('DynLib.lookup: symbol not found: ' + sym)
	}
	t := FnTable(p)()
	if t.abi != zp_abi {
		panic('DynLib.lookup: ${sym} speaks plugin table version ${t.abi}, this program version ${zp_abi}')
	}
	if t.hash != zp_hash_igreeter || t.count != 2 {
		panic('DynLib.lookup: ${sym} was built against another IGreeter (its methods or their types differ)')
	}
	return t
}

fn greet(t &ZPluginTable, name string) string {
	mut got := ZTaken{}
	t.greet(t.self, name.str, i64(name.len), &got, zp_take)
	return got.s
}

fn worker(t &ZPluginTable, id int, rounds int) int {
	mut bad := 0
	for i in 0 .. rounds {
		name := 'w${id}-${i}-' + 'x'.repeat(1000)
		r := greet(t, name)
		if r != 'Hello, ' + name {
			bad++
		}
	}
	return bad
}

fn main() {
	h := dl.open_opt(os.args[1], dl.rtld_now) or { panic('DynLib.open: ' + err.msg()) }
	t := lookup(h, 'greeter')
	if os.args[2] == 'hello' {
		println(greet(t, 'World') + ' v' + t.version(t.self).str())
		t2 := lookup(h, 'greeter')
		println('same table: ${voidptr(t) == voidptr(t2)}')
		return
	}
	// threads: 12 one after another, then 8 at once, each checking every greeting
	mut bad := 0
	for id in 0 .. 12 {
		th := spawn worker(t, id, 200)
		bad += th.wait()
	}
	mut ths := []thread int{}
	for id in 0 .. 8 {
		ths << spawn worker(t, 100 + id, 200)
	}
	for th in ths {
		bad += th.wait()
	}
	bad += worker(t, 999, 200)
	println('threads: ${bad} wrong of ${(12 + 8 + 1) * 200}')
}
