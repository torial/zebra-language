// zebra_rt.v -- the Zebra runtime for the V backend (proof of concept, 2026-10-13).
// Installed beside an emitted <stem>.v by `zebra --target v`; both compile as one
// V module (`v run <dir>` or `v run <stem>.v` with this file beside it).
//
// The containers are REFERENCES, as Zebra's are (zebra-language BUG-501 1d):
// a V array is a value copied on assignment, so a Zebra List is a struct by
// reference holding one, and two names for it are one container. A mutating
// method needs a `mut` receiver, and V cannot call one on a call's result: the
// emitter binds a temporary for `xs.at(0).add(7)`.

// the modules the runtime uses (the emitted file's header imports them;
// unused imports are a V warning, and these are used here regardless)

// ── List ───────────────────────────────────────────────────────────────────
@[heap]
pub struct ZList[T] {
pub mut:
	items []T
}

pub fn new_zlist[T]() &ZList[T] {
	return zr_l(&ZList[T]{})
}

pub fn zlist_of[T](zr_items []T) &ZList[T] {
	return zr_l(&ZList[T]{
		items: zr_items
	})
}

pub fn (mut zr_l ZList[T]) add(zr_x T) {
	zr_l.items << zr_x
}

// a one-variant union's second member (a `type U = U_v` alone is an alias to V,
// not a sum type): never constructed, never matched
pub struct ZUnionPad {}

// List.append: the same as add (the emitter maps methods by name, and a Zebra
// list has both; 2026-10-14, tree_smoke)
pub fn (mut zr_l ZList[T]) append(zr_x T) {
	zr_l.items << zr_x
}

// `xs[i]` and `xs[i] = v`. The bounds are checked HERE and the element is reached directly
// (2026-11-29, Fable's measurement in zebra-sci, docs/SPEED.md "What the list index cost"):
// V's own checked access reloaded the data pointer and the length and multiplied the index by
// the element size on every access, and a store went through the stack; with this the loops
// of the benchmark (`a @ b`, `solve`) take 0.33 to 0.65 of their time and nothing is slower.
// The refusal is the language's words, the Zig route's (#128's index row, 2026-12-31: until
// then it was V's own text, `array.get: index out of range (i,a.len):7, 3`), and it goes
// through zbr_panic, so a host's hook hears it. The operation (`zr_what`) is no longer said:
// the language's words do not carry it. It lives in a function of its own that is
// never inlined: with the panic's string built inside `at`, clang left `at` out of line where
// a function indexes at many sites, two calls an element, and whole-array arithmetic was 1.4
// to 1.7 times SLOWER. One unsigned compare covers a negative index and one past the end.
@[noinline; noreturn]
fn zr_index_fail(zr_what string, zr_i i64, zr_n int) {
	zbr_panic('index out of range: ${zr_i} (length ${zr_n})')
}

@[direct_array_access; inline]
pub fn (zr_l &ZList[T]) at(zr_i i64) T {
	if u64(zr_i) >= u64(zr_l.items.len) {
		zr_index_fail('get', zr_i, zr_l.items.len)
	}
	return zr_l.items[zr_i]
}

// The PLACE of an element (BUG-889 / BUG-890): `vs[i].x = v` and `vs[i].change(a)` on a list
// of struct VALUES write the element itself, where at() hands out a copy. The address is good
// until the list next grows, so the emitter takes it LAST: after the value assigned or the
// call's arguments have run (an argument that appends moves the storage). at()'s own check
// and words.
@[direct_array_access; inline]
pub fn (zr_l &ZList[T]) place(zr_i i64) &T {
	if u64(zr_i) >= u64(zr_l.items.len) {
		zr_index_fail('get', zr_i, zr_l.items.len)
	}
	return unsafe { &zr_l.items[zr_i] }
}

// BUG-910: after a method ran on the place of element i, given the count the list had when the
// place was taken. A method that grew or shrank its own list (through another name for it)
// may have held a receiver the list had moved away from: what it wrote is lost. Named, not
// passed. The COUNT is the rule (decided 2026-12-05): whether a growth moves the storage
// depends on the room the list happened to have, and a program must not be right by that
// luck; the address stays as the check for a move the count cannot see. (Not seen: one
// element removed before i and one added in the same method, in room the list had.)
@[direct_array_access; inline]
pub fn (zr_l &ZList[T]) placed(zr_i i64, zr_p &T, zr_n i64) {
	if i64(zr_l.items.len) != zr_n || u64(zr_i) >= u64(zr_l.items.len)
		|| unsafe { &zr_l.items[zr_i] } != zr_p {
		zbr_panic('the list was grown or shrunk while a method ran on its element')
	}
}

@[direct_array_access; inline]
pub fn (mut zr_l ZList[T]) set(zr_i i64, zr_x T) {
	if u64(zr_i) >= u64(zr_l.items.len) {
		zr_index_fail('set', zr_i, zr_l.items.len)
	}
	zr_l.items[zr_i] = zr_x
}

pub fn (zr_l &ZList[T]) count() i64 {
	return i64(zr_l.items.len)
}

pub fn (zr_l &ZList[T]) is_empty() bool {
	return zr_l.items.len == 0
}

pub fn (zr_l &ZList[T]) copy() &ZList[T] {
	return &ZList[T]{
		items: zr_l.items.clone()
	}
}

// (the comparing helpers -- contains, index_of, remove by value -- are free
// functions below, not methods: V instantiates every method of a generic
// struct per element type, and its C for `it == x` over the parse tree's
// sum type did not compile; a free function is instantiated where called)

// (insert / remove_at are out for now: `l.items.insert(int(i), x)` on a generic T
// is instantiated with the wrong element type under V 0.5.2 once two ZList
// instantiations exist -- the i64 call got the string body; a repro is kept
// at C:/Projects/v-dist/repro_v/ for a ticket to V)

pub fn (mut zr_l ZList[T]) clear() {
	zr_l.items.clear()
}

// `xs.reverse()`: in place (QUICKSTART). Until 2026-12-22 the route wrote `xs.reversed()`,
// a reversed COPY that nobody kept: the list stayed as it was.
pub fn (mut zr_l ZList[T]) reverse_in_place() {
	zr_l.items.reverse_in_place()
}

// `xs.reserve(n)`: capacity for n items up front, count unchanged (BUG-435 on the Zig route;
// the V route refused it until 2026-11-29, Fable's measurement: under `-gc none` a list grown
// by `add` keeps every block it outgrew, so it holds twice its final size for good). A
// negative n traps in the Zig route's words (its `@intCast` to usize); V's array capacity is a
// 32-bit int, so an n past it is refused by name rather than truncated to some other size.
pub fn (mut zr_l ZList[T]) reserve(zr_n i64) {
	if zr_n < 0 {
		zbr_panic('integer does not fit in destination type')
	}
	if zr_n > max_i32 {
		zbr_panic('reserve(${zr_n}): past the V backend\'s array capacity (${max_i32} items)')
	}
	if zr_n > zr_l.items.cap {
		// EXACTLY n, as the Zig route's ensureTotalCapacityPrecise: `grow_cap` rounds up to
		// the next power of two (16,384 for 10,000 -- Fable, 2026-11-29), held for good
		// under -gc none
		mut zr_nw := []T{cap: int(zr_n)}
		zr_nw << zr_l.items
		zr_l.items = zr_nw
	}
}

pub fn (zr_l &ZList[T]) last() T {
	return zr_l.items.last()
}

// ── A container as text (BUG-723) ──────────────────────────────────────────
// The Zig route's `_zbr_show_into` spelling, where a container is printed,
// interpolated or asked for its toString(): `[1, 2]`, a string double-quoted
// and a char single-quoted INSIDE a container, a map `{k: v}` and a set `{k}`
// with the key bare, a float as zshow_f has it. Never V's own str() of the
// boxed type, which prints the runtime's internals (`&ZList[rune]{ items: .. }`)
// and spells an array of strings its own way. CodeGenV picks each element's
// printer from the type it knows and refuses an element it has none for.
// (Free functions, not methods: a method is instantiated for every element
// type the struct is named with, and V's own string method for a float array
// lost a helper to its unused-pruning at the C stage.)
// A map's and a set's order is V's (insertion); the Zig route's is its hash
// table's. Neither is promised (QUICKSTART: "in the map's own order"), so a
// program that prints a map of more than one entry is not one the two routes
// can be diffed on.
//
// BUG-749: a class that reaches itself. The generated printer of a class asks
// zshow_enter before it writes its fields and calls zshow_leave after; a class
// already on the PATH being printed is written `Name{...}` by the caller, and so
// is one past zshow_max_depth levels (the Zig route's `_zbr_show_path`: 256
// entries, per thread). Only the path counts: an object two fields share prints
// in full both times. The path is kept per thread, by thread id under one lock --
// V has no thread-local a program can declare -- and a thread's entry is dropped
// when its path empties, so the map holds only the threads that are mid-print.
// free-at-sweep: the Zig route's `_zbr_free_at_sweep` / `_zbr_sweep` / `_zbr_sweep_pending`.
// V's collector frees a replaced container when nothing reaches it, so the sweep frees
// nothing here; the QUEUE is kept all the same -- a container once however often it is
// queued, held until the sweep -- so what a program pins about its own queueing is true on
// both routes, and a queued container is whole until the frame boundary on this one too.
pub fn zsweep_queue(zr_p voidptr) {
	zr_sweep_mu.lock()
	defer {
		zr_sweep_mu.unlock()
	}
	for zr_a in zr_sweep_q {
		if zr_a == zr_p {
			return
		}
	}
	zr_sweep_q << zr_p
}

pub fn zsweep() {
	zr_sweep_mu.lock()
	defer {
		zr_sweep_mu.unlock()
	}
	zr_sweep_q = []voidptr{} // a new array, not clear(): the old storage would keep the swept containers reachable
}

pub fn zsweep_pending() i64 {
	zr_sweep_mu.lock()
	defer {
		zr_sweep_mu.unlock()
	}
	return i64(zr_sweep_q.len)
}

pub const zshow_max_depth = 256

pub fn zshow_enter(zr_p voidptr) bool {
	zr_t := sync.thread_id()
	zr_show_mu.lock()
	defer {
		zr_show_mu.unlock()
	}
	// One read of the map, with `or {}`: its values hold pointers, and V refuses an
	// index without one under -prod (a warning otherwise), which left every emitted
	// program without an optimised build.
	mut zr_path := zr_show_paths[zr_t] or { []voidptr{} }
	if zr_path.len >= zshow_max_depth {
		return false
	}
	for zr_a in zr_path {
		if zr_a == zr_p {
			return false
		}
	}
	zr_path << zr_p
	zr_show_paths[zr_t] = zr_path
	return true
}

pub fn zshow_leave() {
	zr_t := sync.thread_id()
	zr_show_mu.lock()
	defer {
		zr_show_mu.unlock()
	}
	mut zr_path := zr_show_paths[zr_t] or { return }
	if zr_path.len <= 1 {
		zr_show_paths.delete(zr_t)
	} else {
		zr_path.delete_last()
		zr_show_paths[zr_t] = zr_path
	}
}

pub fn zshow_list[T](zr_l &ZList[T], zr_f fn (T) string) string {
	mut zr_out := []string{cap: zr_l.items.len}
	for zr_e in zr_l.items {
		zr_out << zr_f(zr_e)
	}
	return '[' + zr_out.join(', ') + ']'
}

pub fn zshow_map[K, V](zr_m &ZMap[K, V], zr_kf fn (K) string, zr_vf fn (V) string) string {
	mut zr_out := []string{cap: zr_m.m.len}
	for zr_k, zr_v in zr_m.m {
		zr_out << zr_kf(zr_k) + ': ' + zr_vf(zr_v)
	}
	return '{' + zr_out.join(', ') + '}'
}

pub fn zshow_set[T](zr_s &ZSet[T], zr_f fn (T) string) string {
	mut zr_out := []string{cap: zr_s.m.len}
	for zr_k, _ in zr_s.m {
		zr_out << zr_f(zr_k)
	}
	return '{' + zr_out.join(', ') + '}'
}

// the element printers: quoted where the Zig route quotes (a list's items, a
// map's values), bare where it does not (a map's and a set's keys)
pub fn zshow_q_str(zr_s string) string {
	return '"' + zr_s + '"'
}

pub fn zshow_raw_str(zr_s string) string {
	return zr_s
}

pub fn zshow_q_char(zr_c rune) string {
	return "'" + zchar_str(zr_c) + "'"
}

pub fn zshow_raw_char(zr_c rune) string {
	return zchar_str(zr_c)
}

pub fn zshow_int(zr_x i64) string {
	return zr_x.str()
}

// a byte is its number (V's own u8.str() would do, but ascii_str() is one typo away)
pub fn zshow_byte(zr_x u8) string {
	return int(zr_x).str()
}

pub fn zshow_bool(zr_x bool) string {
	return if zr_x { 'true' } else { 'false' }
}

pub fn zshow_float(zr_x f64) string {
	return zshow_f(zr_x)
}

// ── HashMap ────────────────────────────────────────────────────────────────
@[heap]
pub struct ZMap[K, V] {
pub mut:
	m map[K]V
}

pub fn (zr_m &ZMap[K, V]) contains(zr_k K) bool {
	return zr_k in zr_m.m
}

// Zebra's fetch: the value, or a failure when the key is absent (the Zig
// backend's `.?`; callers guard with contains)
pub fn (zr_m &ZMap[K, V]) fetch(zr_k K) V {
	return zr_m.m[zr_k] or { zbr_panic('fetch: no such key: ${zr_k}') }
}

// The PLACE of an entry's value (BUG-889 / BUG-890; ZList.place's twin): `m[k].x = v` and
// `m[k].change(a)` on a map of struct VALUES write the entry itself. fetch's own refusal for
// an absent key (V's `&m[k]` of an absent key is the address of a zero value that is in no
// map). Good until the map next takes a key, so the emitter takes it last.
pub fn (zr_m &ZMap[K, V]) place(zr_k K) &V {
	if zr_k !in zr_m.m {
		zbr_panic('fetch: no such key: ${zr_k}')
	}
	return unsafe { &zr_m.m[zr_k] }
}

// BUG-910, the map's: the count is what it was, the key is still there, and its value is where
// the method's receiver was (a key removed and another added leaves the count and may still
// move the entry).
pub fn (zr_m &ZMap[K, V]) placed(zr_k K, zr_p &V, zr_n i64) {
	if i64(zr_m.m.len) != zr_n || zr_k !in zr_m.m || unsafe { &zr_m.m[zr_k] } != zr_p {
		zbr_panic("the map's entry moved or was removed while a method ran on it")
	}
}

pub fn new_zmap[K, V]() &ZMap[K, V] {
	return zr_m(&ZMap[K, V]{})
}

// A dict literal, `{k: v, ...}`: the entries set in the order written (a key written twice
// keeps its last value).
pub fn zmap_of[K, V](zr_ks []K, zr_vs []V) &ZMap[K, V] {
	mut zr_z := new_zmap[K, V]()
	for zr_i, zr_k in zr_ks {
		zr_z.set(zr_k, zr_vs[zr_i])
	}
	return zr_z
}

pub fn (mut zr_z ZMap[K, V]) set(zr_k K, zr_v V) {
	zr_z.m[zr_k] = zr_v
}

// Zebra's get is a nilable: V's option
pub fn (zr_z &ZMap[K, V]) get(zr_k K) ?V {
	if zr_k in zr_z.m {
		return zr_z.m[zr_k] or { return none }
	}
	return none
}

pub fn (zr_z &ZMap[K, V]) has(zr_k K) bool {
	return zr_k in zr_z.m
}

pub fn (mut zr_z ZMap[K, V]) remove(zr_k K) {
	zr_z.m.delete(zr_k)
}

pub fn (zr_z &ZMap[K, V]) count() i64 {
	return i64(zr_z.m.len)
}

pub fn (zr_z &ZMap[K, V]) keys() &ZList[K] {
	return &ZList[K]{
		items: zr_z.m.keys()
	}
}

// HashMap.entries(): the pairs as a list of their own, in the map's order (a snapshot: a
// later change to the map does not reach it, and it can be sorted)
pub fn (zr_z &ZMap[K, V]) entries() &ZList[ZTuple2[K, V]] {
	mut zr_out := []ZTuple2[K, V]{cap: zr_z.m.len}
	for zr_k, zr_v in zr_z.m {
		zr_out << ZTuple2[K, V]{
			f0: zr_k
			f1: zr_v
		}
	}
	return &ZList[ZTuple2[K, V]]{
		items: zr_out
	}
}

pub fn (zr_z &ZMap[K, V]) values() &ZList[V] {
	return &ZList[V]{
		items: zr_z.m.values()
	}
}

pub fn (mut zr_z ZMap[K, V]) clear() {
	zr_z.m.clear()
}

pub fn (zr_z &ZMap[K, V]) copy() &ZMap[K, V] {
	return &ZMap[K, V]{
		m: zr_z.m.clone()
	}
}

// ── Set ────────────────────────────────────────────────────────────────────
@[heap]
pub struct ZSet[T] {
pub mut:
	m map[T]bool
}

pub fn new_zset[T]() &ZSet[T] {
	return zr_set(&ZSet[T]{})
}

// a set literal: `{4, 5}`
pub fn zset_of[T](zr_items []T) &ZSet[T] {
	mut zr_s := new_zset[T]()
	for zr_x in zr_items {
		zr_s.m[zr_x] = true
	}
	return zr_s
}

pub fn (mut zr_s ZSet[T]) add(zr_x T) {
	zr_s.m[zr_x] = true
}

pub fn (zr_s &ZSet[T]) contains(zr_x T) bool {
	return zr_x in zr_s.m
}

pub fn (mut zr_s ZSet[T]) remove(zr_x T) {
	zr_s.m.delete(zr_x)
}

pub fn (zr_s &ZSet[T]) count() i64 {
	return i64(zr_s.m.len)
}

pub fn (mut zr_s ZSet[T]) clear() {
	zr_s.m.clear()
}

// copy: a new set of the same members (shallow, as a List's and a HashMap's copy: the
// collector's, like theirs). The emitter wrote `s.copy()` as this method and the runtime
// had none: the program was refused by name ("zebra_rt.v declares no such method").
pub fn (zr_s &ZSet[T]) copy() &ZSet[T] {
	return &ZSet[T]{
		m: zr_s.m.clone()
	}
}

pub fn (zr_s &ZSet[T]) items() &ZList[T] {
	return &ZList[T]{
		items: zr_s.m.keys()
	}
}

// ── StringBuilder ──────────────────────────────────────────────────────────
@[heap]
pub struct ZStringBuilder {
pub mut:
	parts []string
}

pub fn new_zstring_builder() &ZStringBuilder {
	return zr_sb(&ZStringBuilder{})
}

pub fn (mut zr_b ZStringBuilder) append(zr_s string) {
	zr_b.parts << zr_s
}

// StringBuilder.appendChar(byte): one byte (2026-10-14, toolbar_smoke's RGBA icons).
// GH-75: a value that is no byte stops the program with the Zig route's words
// (_zbr_char_byte); the cast alone kept the low eight bits and carried on.
pub fn (mut zr_b ZStringBuilder) append_char(zr_c i64) {
	if zr_c < 0 || zr_c > 255 {
		zbr_panic('appendChar: ${zr_c} is not a byte (0..255)')
	}
	zr_b.parts << [u8(zr_c)].bytestr()
}

pub fn (mut zr_b ZStringBuilder) append_int(zr_x i64) {
	zr_b.parts << zr_x.str()
}

pub fn (mut zr_b ZStringBuilder) append_float(zr_x f64) {
	zr_b.parts << zr_x.str()
}

pub fn (mut zr_b ZStringBuilder) append_bool(zr_x bool) {
	zr_b.parts << zr_x.str()
}

pub fn (zr_b &ZStringBuilder) build() string {
	return zr_b.parts.join('')
}

pub fn (mut zr_b ZStringBuilder) clear() {
	zr_b.parts.clear()
}

pub fn (zr_b &ZStringBuilder) len() i64 {
	mut zr_n := i64(0)
	for zr_p in zr_b.parts {
		zr_n += i64(zr_p.len)
	}
	return zr_n
}

// ── the list methods V's generics cannot carry on the struct ──────────────
// (a generic method is instantiated for every element type the program uses,
// and `join` only exists for strings; `sort` wants a comparable T)
pub fn zjoin(zr_l &ZList[string], zr_sep string) string {
	return zr_l.items.join(zr_sep)
}

// a list of anything but strings, joined: each item through its own bare
// printer (zshow_raw_char, zshow_byte, zshow_int, ...), picked by CodeGenV
pub fn zjoin_with[T](zr_l &ZList[T], zr_sep string, zr_f fn (T) string) string {
	mut zr_out := []string{cap: zr_l.items.len}
	for zr_e in zr_l.items {
		zr_out << zr_f(zr_e)
	}
	return zr_out.join(zr_sep)
}

// `x == nil` / `x != nil`: through a call, so V never smart-casts the name
// (a smart-cast name refuses an `or` block, keeps its option type in a
// binding, and breaks the C stage when passed back to a generic `?T`)
pub fn zis_none[T](zr_x ?T) bool {
	return zr_x == none
}

// `x is T` whose answer the emitter knows (x's class is known where it is written): the
// answer, through a call that names x -- a local read only by such a test is "unused
// variable" to V, a notice in a plain build and an error under -prod
@[inline]
pub fn zis_known[T](zr_x T, zr_answer bool) bool {
	return zr_answer
}

// a def that is nilable AND throws returns this (V has no `!?T`): the
// emitter wraps its returns and unwraps a `?`-call back to V's option
pub struct ZOpt[T] {
pub mut:
	has bool
	val T
}

pub fn zopt_of[T](zr_o ZOpt[T]) ?T {
	if zr_o.has {
		return zr_o.val
	}
	return none
}

pub fn zopt_from[T](zr_x ?T) ZOpt[T] {
	if zr_v := zr_x {
		return ZOpt[T]{ has: true, val: zr_v }
	}
	return ZOpt[T]{}
}

// `opt == value` (Zebra compares a nilable with a value): false when none
pub fn zopt_eq[T](zr_a ?T, zr_b T) bool {
	zr_x := zr_a or { return false }
	return zr_x == zr_b
}

// BUG-786: Zebra's `==` where V's own is another rule (the Zig runtime's _zbr_val_eql).
// The emitter writes one helper per class, struct and container type a program compares
// and hands it to these. An optional side or two: both nil are equal, one nil is not,
// else the values by the function given (a `?T` parameter takes a plain value too).
pub fn zopt_eq_by[T](zr_a ?T, zr_b ?T, zr_f fn (T, T) bool) bool {
	zr_x := zr_a or {
		if _ := zr_b {
			return false
		}
		return true
	}
	zr_y := zr_b or { return false }
	return zr_f(zr_x, zr_y)
}

// A list whose elements may be nil. V's generics take no option type argument
// (`ZList[?string]`: "cannot use Option type name as concrete type"), so the option is this
// struct's own. What Regex.groups hands out; it has what is read of such a list.
pub struct ZOptList[T] {
pub mut:
	items []?T
}

pub fn zoptlist_of[T](zr_items []?T) &ZOptList[T] {
	return &ZOptList[T]{
		items: zr_items
	}
}

pub fn (zr_l &ZOptList[T]) count() i64 {
	return i64(zr_l.items.len)
}

// (a list's own check and words)
pub fn (zr_l &ZOptList[T]) at(zr_i i64) ?T {
	if u64(zr_i) >= u64(zr_l.items.len) {
		zr_index_fail('get', zr_i, zr_l.items.len)
	}
	return zr_l.items[zr_i]
}

// as the Zig route prints a List(T?): each element by its printer, nil for none
pub fn zshow_optlist[T](zr_l &ZOptList[T], zr_f fn (T) string) string {
	mut zr_out := []string{cap: zr_l.items.len}
	for zr_e in zr_l.items {
		if zr_v := zr_e {
			zr_out << zr_f(zr_v)
		} else {
			zr_out << 'nil'
		}
	}
	return '[' + zr_out.join(', ') + ']'
}

pub fn zoptlist_eq_by[T](zr_a &ZOptList[T], zr_b &ZOptList[T], zr_f fn (T, T) bool) bool {
	if zr_a.items.len != zr_b.items.len {
		return false
	}
	for zr_i in 0 .. zr_a.items.len {
		if !zopt_eq_by(zr_a.items[zr_i], zr_b.items[zr_i], zr_f) {
			return false
		}
	}
	return true
}

// two lists: the same length, and each pair of elements equal by the function given
pub fn zlist_eq_by[T](zr_a &ZList[T], zr_b &ZList[T], zr_f fn (T, T) bool) bool {
	if zr_a.items.len != zr_b.items.len {
		return false
	}
	for zr_i in 0 .. zr_a.items.len {
		if !zr_f(zr_a.items[zr_i], zr_b.items[zr_i]) {
			return false
		}
	}
	return true
}

// contains / `in` and indexOf over elements V's `==` does not compare as Zebra does
pub fn zlist_has_by[T](zr_l &ZList[T], zr_x T, zr_f fn (T, T) bool) bool {
	for zr_e in zr_l.items {
		if zr_f(zr_e, zr_x) {
			return true
		}
	}
	return false
}

pub fn zlist_index_by[T](zr_l &ZList[T], zr_x T, zr_f fn (T, T) bool) i64 {
	for zr_i, zr_e in zr_l.items {
		if zr_f(zr_e, zr_x) {
			return i64(zr_i)
		}
	}
	return -1
}

// two maps: the same count, and every key of one in the other with an equal value
pub fn zmap_eq_by[K, V](zr_a &ZMap[K, V], zr_b &ZMap[K, V], zr_f fn (V, V) bool) bool {
	if zr_a.m.len != zr_b.m.len {
		return false
	}
	for zr_k, zr_v in zr_a.m {
		zr_w := zr_b.m[zr_k] or { return false }
		if !zr_f(zr_v, zr_w) {
			return false
		}
	}
	return true
}

// two interface values: the same object. (V's `==` on them compares the objects' fields,
// and an interface value does not hand out its object: its first word is the pointer
// on the pinned V -- v_check.sh's eq rows hold that by hand-written lines.)
pub fn zif_same[T](zr_a T, zr_b T) bool {
	return unsafe { *(&voidptr(&zr_a)) == *(&voidptr(&zr_b)) }
}

// two sets: the same count, and every item of one in the other
pub fn zset_eq[T](zr_a &ZSet[T], zr_b &ZSet[T]) bool {
	if zr_a.m.len != zr_b.m.len {
		return false
	}
	for zr_k, _ in zr_a.m {
		if zr_k !in zr_b.m {
			return false
		}
	}
	return true
}

// `x!`: the value, or a failure
// an option held as itself: what `?T(x)` did on 0.5.2, which master refuses as
// a cast of an option to its own type
pub fn zopt_id[T](zr_x ?T) ?T {
	return zr_x
}

// a Zebra `^U` payload inside U's own variant: a heap box, so the sum type
// (an inline tagged union on V master, vlang/v#29578) has no value cycle
@[heap]
pub struct ZBox[T] {
pub mut:
	v T
}

pub fn zbox[T](zr_x T) &ZBox[T] {
	return &ZBox[T]{ v: zr_x }
}

// == regions ==
// Zebra's `allocate` block on a collected heap (the V GC proof of concept,
// 2026-11-09). The collector owns every allocation; a block is the RECORD of what
// the runtime made while it was open, freed explicitly at the block's exit (V's
// free: GC_FREE under the collector, the libc allocator's free under -gc none),
// so the block's garbage never waits for a collection and never counts toward
// one. The record holds HIDDEN words (each pointer xor'd), so the record itself
// keeps nothing alive. `<<-` copies a value out into the enclosing context before
// the exit frees it; a value that leaves the block any other way is read after
// its free, as in the Zig backend's arena. What the record covers is what the
// runtime constructs (lists, maps, sets, builders, class instances) and the
// strings the emitter routes through zr_s; V's own interpolation is the
// collector's.
//   -d zbr_region_check: the exit frees nothing and POISONS instead -- a string's
//     bytes become `<freed at SITE>`, a container's length goes to zero -- and the
//     poisoned blocks are kept (never reused), so a value that escaped without
//     `<<-` says where it died the moment it is read. The diagnostic mode. (The
//     first design, a full collection per exit and GC_is_marked on each record,
//     named every record as escaped: the emitted expression's temporaries stay in
//     the function's frame and the conservative scan roots them.)
//   -d zbr_region_stats: a line at exit with the blocks, frees and escapes seen.
// the collector's header: V's own prelude declares what V's builtin calls, not
// GC_base / GC_get_gc_no / GC_get_heap_size -- tcc took them as implicit int
// functions (a pointer truncated to 32 bits, unnoticed while the heap sat low),
// clang under -prod refuses them
$if gcboehm ? {
	#include <gc.h>
}

const zr_hide = uint(0x5A5A5A5A5A5A5A5A)

const zr_k_str = u8(1) // a string's bytes
const zr_k_list = u8(2) // a ZList box and its items' storage
const zr_k_map = u8(3) // a ZMap box and its map's storage
const zr_k_set = u8(4) // a ZSet box and its map's storage
const zr_k_sb = u8(5) // a ZStringBuilder box and its parts' storage
const zr_k_obj = u8(6) // a class instance: its block alone

@[heap]
pub struct ZRegion {
pub mut:
	site    string
	kinds   []u8
	words   []uint
	freed   int
}

// the layouts a record frees through: V's array and map are one struct whatever
// the element types (the sizes travel inside), so a box is read through a view
// of one concrete type, never a generic cast (`array` and `map` themselves are
// internal types V refuses as fields)
struct ZListView {
mut:
	items []u8
}

struct ZMapView {
mut:
	m map[int]int
}

struct ZSbView {
mut:
	parts []u8
}

__global (
	zr_regions        []&ZRegion
	zr_region_blocks  int
	zr_region_frees   int
	zr_region_hooked  bool
	zr_poisoned       []voidptr // check mode: the poisoned blocks, held so they are never reused
	zr_region_spare   []&ZRegion // popped records kept for the next push: a block allocates nothing of its own
	zr_show_mu        sync.Mutex // BUG-749: guards zr_show_paths
	zr_show_paths     map[u64][]voidptr // the classes each thread is printing, outermost first (zshow_enter)
	zr_sweep_mu    sync.Mutex
	zr_sweep_q     []voidptr
	zr_rng_g       &ZRandom = unsafe { nil } // the static Random.* stream (zrandom_static)
	zr_rng_mu      sync.Mutex // guards it: one stream a program, drawn from by any thread
)

// GH-219: on Windows a program's stdout is not buffered, whoever builds it. V means it so (its
// startup calls unbuffer_stdout()), but V 0.5.3 passes its own `_IONBF`, 2, where the Microsoft
// C runtime's value is 4: setvbuf refuses the call and stdout stays block buffered whenever it
// is a file or a pipe. What was still in the buffer was lost at any end that does not go through
// exit (V's stack-overflow handler ends the process with TerminateProcess; a crash; a kill), and
// a line printed before a stack overflow was never seen, where the Zig route shows it. So the
// runtime asks for it with the right value, before main (a global's initialiser runs in V's
// start-up, before any print). Under a V whose own value is right (master since December 2026)
// this repeats what V did; `zr_stdout_mode` keeps V's value, and tools/v_check.sh's row says
// which it is for the V in use. The price is a write a line: about 7 microseconds a line to a
// file, measured (0.8 s against 3 s for 300,000 lines).
const zr_win_ionbf = 4 // the Microsoft C runtimes' _IONBF (msvcrt and the UCRT)

__global (
	zr_stdout_mode = zr_stdout_unbuffer() // V's own _IONBF on Windows (4 when V's own call holds), 0 elsewhere
)

fn zr_stdout_unbuffer() int {
	$if windows {
		zr_v_mode := int(C._IONBF)
		unsafe { C.setvbuf(C.stdout, &char(nil), zr_win_ionbf, 0) }
		return zr_v_mode
	}
	return 0
}

fn C.GC_base(voidptr) voidptr
fn C.GC_FREE(voidptr)
fn C.strlen(&char) int
fn C.GC_get_heap_size() uint
fn C.GC_get_gc_no() uint
fn C.atexit(fn ())

pub fn zr_region_push(zr_site string) {
	// a spare record is reused with its arrays' capacity (the first measurement
	// had every block allocate a record and two arrays: three collector
	// allocations a block, 3.6 million over the frame benchmark, and more
	// collections with the blocks than without them)
	if zr_region_spare.len > 0 {
		mut zr_r := zr_region_spare.pop()
		zr_r.site = zr_site
		zr_r.freed = 0
		zr_regions << zr_r
	} else {
		zr_regions << &ZRegion{
			site: zr_site
		}
	}
	zr_region_blocks++
	zr_stats_hook()
}

// -d zbr_region_stats: the report registered for the exit, once (the emitter
// calls this at main's start too, so a program with no block reports its
// collector); nothing otherwise
pub fn zr_stats_hook() {
	$if zbr_region_stats ? {
		if !zr_region_hooked {
			zr_region_hooked = true
			C.atexit(zr_region_report)
		}
	}
}

// records p under the open block, if any
@[inline]
fn zr_rec(zr_kind u8, zr_p voidptr) {
	if zr_regions.len == 0 || zr_p == nil {
		return
	}
	mut zr_r := zr_regions[zr_regions.len - 1]
	zr_r.kinds << zr_kind
	zr_r.words << (uint(zr_p) ^ zr_hide)
}

// a string the block made: its bytes recorded (a literal's are static, never)
pub fn zr_s(zr_x string) string {
	if zr_regions.len > 0 && zr_x.is_lit == 0 {
		zr_rec(zr_k_str, zr_x.str)
	}
	return zr_x
}

pub fn zr_l[T](zr_x &ZList[T]) &ZList[T] {
	zr_rec(zr_k_list, voidptr(zr_x))
	return zr_x
}

pub fn zr_m[K, V](zr_x &ZMap[K, V]) &ZMap[K, V] {
	zr_rec(zr_k_map, voidptr(zr_x))
	return zr_x
}

pub fn zr_set[T](zr_x &ZSet[T]) &ZSet[T] {
	zr_rec(zr_k_set, voidptr(zr_x))
	return zr_x
}

pub fn zr_sb(zr_x &ZStringBuilder) &ZStringBuilder {
	zr_rec(zr_k_sb, voidptr(zr_x))
	return zr_x
}

// a class instance the block made
pub fn zr_o[T](zr_x &T) &T {
	zr_rec(zr_k_obj, voidptr(zr_x))
	return zr_x
}

// frees one block V's allocator gave out; never nil, a static or an interior
// pointer (GC_FREE on any of them is an access violation, seen in the probe).
// Under the collector this is GC_FREE itself: V's own free() is a no-op there
// (vlib/builtin/allocation.c.v: "better to leave it to Boehm's gc"), and the
// first full run's 13.8 million "frees" freed nothing. Without the collector
// it is V's free, which matches V's allocator (_aligned_malloc on Windows).
fn zr_free_block(zr_p voidptr) bool {
	if zr_p == nil {
		return false
	}
	$if gcboehm ? {
		if C.GC_base(zr_p) != zr_p {
			return false
		}
		C.GC_FREE(zr_p)
	} $else {
		unsafe { free(zr_p) }
	}
	return true
}

// frees an array's storage: V master's arrays are MANAGED -- the allocation
// begins at a header before `data`, so data is an interior pointer (freeing it
// was the first -gc none run's access violation). Under the collector the base
// is asked for and freed; without one the array frees itself, header and all.
// A slice's storage is its owner's and a nofree array's is nobody's: left.
fn zr_free_array(mut zr_a []u8) bool {
	if zr_a.data == nil || zr_a.flags.has(.is_slice) || zr_a.flags.has(.nofree) {
		return false
	}
	$if gcboehm ? {
		zr_b := C.GC_base(zr_a.data)
		if zr_b == unsafe { nil } {
			return false
		}
		C.GC_FREE(zr_b)
	} $else {
		unsafe { zr_a.free() }
	}
	return true
}

fn zr_region_free(zr_kind u8, zr_p voidptr) int {
	mut zr_n := 0
	match zr_kind {
		zr_k_list {
			mut zr_v := &ZListView(zr_p)
			if zr_free_array(mut zr_v.items) {
				zr_n++
			}
		}
		zr_k_map, zr_k_set {
			// a map's storage (its metas and key-values) is freed by V's own
			// map.free, which is a no-op under the collector: there a HashMap's
			// storage stays the collector's and only its box is the block's
			$if !gcboehm ? {
				mut zr_v := unsafe { &ZMapView(zr_p) }
				unsafe { zr_v.m.free() }
				zr_n++
			}
		}
		zr_k_sb {
			mut zr_v := &ZSbView(zr_p)
			if zr_free_array(mut zr_v.parts) {
				zr_n++
			}
		}
		else {}
	}
	if zr_free_block(zr_p) {
		zr_n++
	}
	return zr_n
}

fn zr_kind_name(zr_kind u8) string {
	return match zr_kind {
		zr_k_str { 'string' }
		zr_k_list { 'List' }
		zr_k_map { 'HashMap' }
		zr_k_set { 'Set' }
		zr_k_sb { 'StringBuilder' }
		else { 'object' }
	}
}

// check mode: the object is not freed but made to say where it died
fn zr_poison(zr_kind u8, zr_p voidptr, zr_site string) {
	match zr_kind {
		zr_k_str {
			zr_n := unsafe { C.strlen(&char(zr_p)) }
			zr_msg := '<freed at ${zr_site}>'
			mut zr_b := unsafe { &u8(zr_p) }
			for zr_i in 0 .. zr_n {
				unsafe {
					zr_b[zr_i] = if zr_i < zr_msg.len { zr_msg[zr_i] } else { `~` }
				}
			}
		}
		zr_k_list {
			mut zr_v := &ZListView(zr_p)
			zr_v.items.clear() // a later .at() is the runtime's bounds refusal
		}
		zr_k_map, zr_k_set {
			mut zr_v := &ZMapView(zr_p)
			zr_v.m.clear()
		}
		zr_k_sb {
			mut zr_v := &ZSbView(zr_p)
			zr_v.parts.clear()
		}
		else {}
	}
	zr_poisoned << zr_p
}

pub fn zr_region_pop() {
	if zr_regions.len == 0 {
		zbr_panic('region: a block exit with no block open')
	}
	mut zr_r := zr_regions.pop()
	$if zbr_region_check ? {
		for zr_i, zr_w in zr_r.words {
			zr_poison(zr_r.kinds[zr_i], voidptr(zr_w ^ zr_hide), zr_r.site)
		}
		zr_r.freed = zr_r.words.len
	} $else {
		for zr_i, zr_w in zr_r.words {
			zr_r.freed += zr_region_free(zr_r.kinds[zr_i], voidptr(zr_w ^ zr_hide))
		}
	}
	zr_region_frees += zr_r.freed
	zr_r.kinds.clear()
	zr_r.words.clear()
	zr_region_spare << zr_r
}

// a block left by an error (a raise caught outside it): every block opened
// since the catch's own depth is closed
pub fn zr_region_unwind(zr_depth int) {
	for zr_regions.len > zr_depth {
		zr_region_pop()
	}
}

// `<<-`: the value copied into the enclosing context (the parent block's record
// when one is open, else the collector's heap), so it survives the block's exit
pub fn zr_co_str(zr_x string) string {
	if zr_regions.len == 0 {
		return zr_x
	}
	zr_top := zr_regions.pop()
	zr_c := zr_s(zr_x.clone())
	zr_regions << zr_top
	return zr_c
}

pub fn zr_co_list[T](zr_x &ZList[T]) &ZList[T] {
	if zr_regions.len == 0 {
		return zr_x
	}
	zr_top := zr_regions.pop()
	mut zr_c := zr_l(&ZList[T]{
		items: zr_x.items.clone()
	})
	$if T is string {
		for zr_i in 0 .. zr_c.items.len {
			zr_c.items[zr_i] = zr_s(zr_c.items[zr_i].clone())
		}
	}
	zr_regions << zr_top
	return zr_c
}

// `<<-` of a value the emitter wrote a copier for (a class instance, a struct that holds
// a string, a List of either: CodeGenV's coFn): the copier run in the enclosing context,
// so what it makes is the parent block's, or the collector's when none is open
pub fn zr_co_with[T](zr_x T, zr_f fn (T, int) T) T {
	if zr_regions.len == 0 {
		return zr_x
	}
	zr_top := zr_regions.pop()
	zr_c := zr_f(zr_x, 0)
	zr_regions << zr_top
	return zr_c
}

// a string inside such a value: its bytes copied into the context the copier runs in
// (the depth is the copiers' shared signature; a string has none)
pub fn zr_cod_str(zr_x string, zr_d int) string {
	_ = zr_d
	return zr_s(zr_x.clone())
}

fn zr_region_report() {
	if zr_regions.len > 0 {
		eprintln('regions: ${zr_regions.len} block(s) still OPEN at exit (an exit path the emitter did not close): ${zr_regions.map(it.site)}')
	}
	$if gcboehm ? {
		$if zbr_region_check ? {
			eprintln('regions: ${zr_region_blocks} block(s), ${zr_region_frees} object(s) poisoned at their exits (check mode: nothing freed by hand); collector: ${C.GC_get_gc_no()} collection(s), heap ${C.GC_get_heap_size() / 1048576} MB at exit')
		} $else {
			eprintln('regions: ${zr_region_blocks} block(s), ${zr_region_frees} block(s) freed at their exits; collector: ${C.GC_get_gc_no()} collection(s), heap ${C.GC_get_heap_size() / 1048576} MB at exit')
		}
	} $else {
		eprintln('regions: ${zr_region_blocks} block(s), ${zr_region_frees} block(s) freed at their exits (no collector: nothing else is ever freed)')
	}
}

// sys.memStats on V: arenaBytes is the collector's heap (its capacity, as the
// Zig arena's is); the census fields are -1, unmeasured, as the Zig runtime
// spells them without --census
pub struct ZMemStats {
pub:
	arena_bytes i64
	census_on   bool
	allocations i64
	alloc_bytes i64
	live_bytes  i64
}

pub fn zsys_mem_stats() ZMemStats {
	$if gcboehm ? {
		return ZMemStats{
			arena_bytes: i64(C.GC_get_heap_size())
			allocations: -1
			alloc_bytes: -1
			live_bytes:  -1
		}
	} $else {
		return ZMemStats{
			arena_bytes: -1
			allocations: -1
			alloc_bytes: -1
			live_bytes:  -1
		}
	}
}

// == regions end ==

// == concurrency ==
// Zebra's Atomic(T): a value under a mutex -- V's sync.stdatomic has no value
// type over every T Zebra allows (bool among them), and the LSP's uses are a
// flag and a counter. add and sub are comptime-guarded: a generic method is
// instantiated for every T the struct is, and bool has no +=.
@[heap]
pub struct ZAtomic[T] {
mut:
	mu sync.Mutex
	v  T
}

pub fn zatomic_new[T](zr_v T) &ZAtomic[T] {
	return &ZAtomic[T]{ v: zr_v }
}

pub fn (mut zr_a ZAtomic[T]) load() T {
	zr_a.mu.lock()
	defer { zr_a.mu.unlock() }
	return zr_a.v
}

pub fn (mut zr_a ZAtomic[T]) store(zr_v T) {
	zr_a.mu.lock()
	zr_a.v = zr_v
	zr_a.mu.unlock()
}

pub fn (mut zr_a ZAtomic[T]) swap(zr_v T) T {
	zr_a.mu.lock()
	defer { zr_a.mu.unlock() }
	zr_old := zr_a.v
	zr_a.v = zr_v
	return zr_old
}

// add / sub: fetch-and-add, the OLD value returned (QUICKSTART's Atomic table; the Zig
// route's fetchAdd). Until 2026-12-22 these returned the new value: `var old = c.add(3)`
// was 8 here and 5 there.
pub fn (mut zr_a ZAtomic[T]) add(zr_d T) T {
	zr_a.mu.lock()
	defer { zr_a.mu.unlock() }
	$if T is bool {
		return zr_a.v
	} $else {
		zr_old := zr_a.v
		zr_a.v += zr_d
		return zr_old
	}
}

pub fn (mut zr_a ZAtomic[T]) sub(zr_d T) T {
	zr_a.mu.lock()
	defer { zr_a.mu.unlock() }
	$if T is bool {
		return zr_a.v
	} $else {
		zr_old := zr_a.v
		zr_a.v -= zr_d
		return zr_old
	}
}

pub fn (mut zr_a ZAtomic[T]) cas(zr_expected T, zr_desired T) bool {
	zr_a.mu.lock()
	defer { zr_a.mu.unlock() }
	if zr_a.v == zr_expected {
		zr_a.v = zr_desired
		return true
	}
	return false
}

// Zebra's Chan(T) is V's chan T; the receives keep Zebra's rule: queued
// messages first, none once the channel is closed and empty. (V's select on
// a closed channel fires its receive branch with a zero value, so the closed
// and empty case is checked first; a close that lands during the wait gives
// one zero value, which the next call reports as none.)
pub fn zchan_recv[T](zr_ch chan T) ?T {
	zr_x := <-zr_ch or { return none }
	return zr_x
}

pub fn zchan_try_recv[T](zr_ch chan T) ?T {
	if zr_ch.closed && zr_ch.len == 0 {
		return none
	}
	select {
		zr_x := <-zr_ch {
			return zr_x
		}
		else {
			return none
		}
	}
	return none
}

// GH-81: the timeout judged as the Zig route judges it (its Chan.recvTimeout). A NaN is no
// length of time and is refused; it was `i64(nan * 1000.0)`, which is whatever the C
// compiler makes of it. One too long for any clock (inf included; the Zig route's bound,
// 9.0e18 ns) is a wait with no deadline: a plain receive, never a duration V's select
// would have to read as "for ever". A negative one is a zero wait: what is queued is
// returned, an empty channel answers none at once.
pub fn zchan_recv_timeout[T](zr_ch chan T, zr_secs f64) ?T {
	if math.is_nan(zr_secs) {
		zbr_panic('Chan.recvTimeout: the timeout is nan')
	}
	if zr_ch.closed && zr_ch.len == 0 {
		return none
	}
	zr_ns := if zr_secs > 0.0 { zr_secs * 1000000000.0 } else { 0.0 }
	if !(zr_ns < 9.0e18) {
		zr_y := <-zr_ch or { return none }
		return zr_y
	}
	if zr_ns < 1.0 {
		return zchan_try_recv[T](zr_ch)
	}
	select {
		zr_x := <-zr_ch {
			return zr_x
		}
		i64(zr_ns) * time.nanosecond {
			return none
		}
	}
	return none
}

// sys.readBytes(n): exactly n bytes of stdin, none at an early end
pub fn zsys_read_bytes(zr_n i64) ?string {
	mut zr_buf := []u8{cap: int(zr_n)}
	for zr_buf.len < int(zr_n) {
		zr_c := C.getchar()
		if zr_c < 0 {
			return none
		}
		zr_buf << u8(zr_c)
	}
	return zr_buf.bytestr()
}

// sys.readStdinAvailable / sys.stdinClosed: the debugger bridge polls stdin
// without blocking. On Windows PeekNamedPipe on the stdin handle counts what
// a pipe holds (and fails on a closed pipe or a console: closed, as the Zig
// runtime reads it), ReadFile takes exactly that many bytes; elsewhere poll.
// These read the handle itself, not libc's buffer: a program that mixes them
// with readLine / readBytes on the same stdin would lose what libc had read
// ahead -- the bridge and the LSP each use one family.
// The header that defines pollfd, named so V emits no body of its own for
// the declaration below: a C-prefixed struct with no #include beside it is
// emitted as a definition (0.5.2 and master alike), and that definition
// redefines winsock2.h's the moment an import pulls the header in (net,
// db.sqlite, x.json) -- the whole game module refused to build for it.
$if windows {
	#include <winsock2.h>
} $else {
	#include <poll.h>
}

struct C.pollfd {
mut:
	fd      int
	events  i16
	revents i16
}

fn C.poll(fds &C.pollfd, nfds u64, timeout int) int

pub fn zsys_read_stdin_available() string {
	$if windows {
		zr_h := C.GetStdHandle(u32(0xfffffff6))   // STD_INPUT_HANDLE
		mut zr_avail := u32(0)
		if !C.PeekNamedPipe(zr_h, unsafe { nil }, 0, unsafe { nil }, &zr_avail, unsafe { nil }) || zr_avail == 0 {
			return ''
		}
		mut zr_buf := []u8{len: int(zr_avail)}
		mut zr_got := u32(0)
		if !C.ReadFile(zr_h, zr_buf.data, zr_avail, &zr_got, unsafe { nil }) || zr_got == 0 {
			return ''
		}
		return zr_buf[..int(zr_got)].bytestr()
	} $else {
		mut zr_pfd := C.pollfd{ fd: 0, events: 1, revents: 0 }   // POLLIN
		if C.poll(&zr_pfd, 1, 0) <= 0 || (zr_pfd.revents & 1) == 0 {
			return ''
		}
		mut zr_buf := []u8{len: 65536}
		zr_n := C.read(0, zr_buf.data, 65536)
		if zr_n <= 0 {
			return ''
		}
		return zr_buf[..zr_n].bytestr()
	}
}

pub fn zsys_stdin_closed() bool {
	$if windows {
		zr_h := C.GetStdHandle(u32(0xfffffff6))
		mut zr_avail := u32(0)
		return !C.PeekNamedPipe(zr_h, unsafe { nil }, 0, unsafe { nil }, &zr_avail, unsafe { nil })
	} $else {
		mut zr_pfd := C.pollfd{ fd: 0, events: 1, revents: 0 }
		if C.poll(&zr_pfd, 1, 0) <= 0 {
			return false
		}
		if (zr_pfd.revents & 1) != 0 {
			return false   // data first
		}
		return (zr_pfd.revents & (0x10 | 0x08 | 0x20)) != 0   // HUP, ERR, NVAL
	}
}

// ── HttpResponse: a value ──
// What Http.get / Http.post answer with, and what a program builds for itself
// (HttpResponse.ok / .notFound / .err / .new, the bare HttpResponse(status, text)): a
// status, a text and the headers withHeader added. A VALUE: withHeader answers a new
// response and leaves the one it was called on as it was (the Zig runtime's
// _http_with_header). The status is the Zig runtime's u16, and one outside it traps in
// that route's words (its @intCast). Outside the http section: a program that only builds
// responses imports no net.http (until 2026-12-23 the struct sat inside it, and any
// HttpResponse.ok(...) was written as a call on a name V does not know).
pub struct ZHttpResponse {
pub mut:
	status  u16
	text    string
	headers [][]string
}

pub fn zresp_new(zr_status i64, zr_text string) ZHttpResponse {
	// (GH-162: the checker refuses a constant status out of range; this stops a run-time one in
	// the Zig runtime's words, `_http_status`. It was the conversion's trap, naming no call.)
	if zr_status < 100 || zr_status > 599 {
		zbr_panic('HttpResponse.new: ${zr_status} is not an HTTP status (100..599)')
	}
	return ZHttpResponse{ status: u16(zr_status), text: zr_text }
}

pub fn (zr_r ZHttpResponse) with_header(zr_k string, zr_v string) ZHttpResponse {
	mut zr_h := zr_r.headers.clone()
	zr_h << [zr_k, zr_v]
	return ZHttpResponse{ status: zr_r.status, text: zr_r.text, headers: zr_h }
}

// == http begin ==
// Zebra's Http over V's net.http: a response (status, text) or none when the
// request could not be made (no route, a refused connection, a bad URL);
// the program reads the status itself. Inlined only when a program makes a request
// (the section's import with it), as the sqlite section is.
pub fn zhttp_get(zr_url string) ?ZHttpResponse {
	zr_r := http.get(zr_url) or { return none }
	return zresp_new(i64(zr_r.status_code), zr_r.body)
}

pub fn zhttp_post(zr_url string, zr_body string) ?ZHttpResponse {
	zr_r := http.post(zr_url, zr_body) or { return none }
	return zresp_new(i64(zr_r.status_code), zr_r.body)
}
// == http end ==

// == net begin ==
// Zebra's Net.resolve over V's net (getaddrinfo): every address of a host as text, IPv4
// first, then IPv6, duplicates dropped; an IP literal answers itself. What the Zig route
// answers since BUG-726, with its refusals: text that is not a host name is refused before
// any resolver is asked, in the Zig route's words (std.Io.net.HostName.validate's rules,
// written again here), and a lookup that fails prints why and answers an empty list. The
// reason after the colon is the resolver's own and differs between the routes.
// Inlined only when a program names it (the section's import with it).
pub fn znet_resolve(zr_host string) &ZList[string] {
	mut zr_out := []string{}
	mut zr_query := zr_host + ':0'
	if zr_host.contains(':') {
		zr_query = '[' + zr_host + ']:0' // an IPv6 literal: nothing else has a colon
	} else {
		zr_why := znet_host_name_fault(zr_host)
		if zr_why != '' {
			eprintln('net: cannot resolve "${zr_host}": ${zr_why} (not a host name or an IP address)')
			return zlist_of[string](zr_out)
		}
	}
	zr_addrs := net.resolve_ipaddrs(zr_query, .unspec, .tcp) or {
		eprintln('net: cannot resolve "${zr_host}": ${err.msg().trim_string_left('net: ')}')
		return zlist_of[string](zr_out)
	}
	mut zr_six := []string{}
	for zr_a in zr_addrs {
		zr_t := znet_addr_text(zr_a)
		if zr_a.family() == .ip {
			if zr_t !in zr_out {
				zr_out << zr_t
			}
		} else if zr_t !in zr_six {
			zr_six << zr_t
		}
	}
	zr_out << zr_six
	if zr_out.len == 0 {
		eprintln('net: cannot resolve "${zr_host}": NoAddressReturned')
	}
	return zlist_of[string](zr_out)
}

// an address as text, no port: `127.0.0.1`, `::1`, `fe80::1%3` (V names a link-local
// address's zone by its interface index, where the Zig route names the interface)
fn znet_addr_text(zr_a net.Addr) string {
	zr_s := zr_a.str() // `127.0.0.1:0`, `[::1]:0`
	if zr_s.starts_with('[') {
		return zr_s.all_after('[').all_before_last(']')
	}
	return zr_s.all_before_last(':')
}

// '' for a host name, else the Zig route's name for what is wrong with it: labels of
// letters, digits and hyphens between dots, each 1 to 63 long, beginning and ending in a
// letter or digit; 253 bytes at most, a trailing dot not counted
fn znet_host_name_fault(zr_host string) string {
	if zr_host.len == 0 {
		return 'InvalidHostName'
	}
	zr_end := if zr_host[zr_host.len - 1] == `.` { zr_host.len - 1 } else { zr_host.len }
	if zr_end > 253 {
		return 'NameTooLong'
	}
	mut zr_label := 0
	for zr_i in 0 .. zr_end {
		zr_c := zr_host[zr_i]
		if zr_c == `.` {
			if zr_label == 0 || zr_label > 63 || !zr_host[zr_i - 1].is_alnum() {
				return 'InvalidHostName'
			}
			zr_label = 0
		} else if zr_c == `-` {
			if zr_label == 0 {
				return 'InvalidHostName'
			}
			zr_label++
		} else {
			if !zr_c.is_alnum() {
				return 'InvalidHostName'
			}
			zr_label++
		}
	}
	if zr_label == 0 || zr_label > 63 || !zr_host[zr_end - 1].is_alnum() {
		return 'InvalidHostName'
	}
	return ''
}
// == net end ==

// == dynlib begin ==
// Zebra's DynLib (QUICKSTART 44) over V's dl: a library opened by its path, a symbol found
// by its name. What a symbol IS -- the plugin table and its checks -- is written per
// interface by the emitter (CodeGenV.zbr, genPluginHosts), which calls zdynlib_sym.
// `closed` is read by every wrapper method: a call after close() stops by name.
// Inlined only when a program names it (the section's import with it).
@[heap]
pub struct ZDynLib {
pub mut:
	h      voidptr
	path   string
	closed bool
}

pub fn zdynlib_open(zr_path string) &ZDynLib {
	zr_h := dl.open_opt(zr_path, dl.rtld_now) or {
		// the loader's own reason; Windows gives a bare number, so its two usual ones are spelled
		mut zr_why := err.msg()
		if zr_why.ends_with('error code 126') {
			zr_why += ' (the file, or a library it needs, was not found)'
		} else if zr_why.ends_with('error code 193') {
			zr_why += ' (not a library this program can load: built for another architecture, or no library at all)'
		}
		panic('DynLib.open failed: ' + zr_path + ': ' + zr_why)
	}
	return &ZDynLib{
		h:    zr_h
		path: zr_path
	}
}

pub fn zdynlib_sym(zr_l &ZDynLib, zr_name string) voidptr {
	if zr_l.closed {
		panic('DynLib.lookup: ' + zr_name + ': the library ' + zr_l.path + ' was closed (DynLib.close)')
	}
	zr_p := dl.sym(zr_l.h, zr_name)
	if zr_p == nil {
		panic('DynLib.lookup: symbol not found: ' + zr_name)
	}
	return zr_p
}

// (closing twice is closing once)
pub fn zdynlib_close(zr_l &ZDynLib) {
	mut zr_dl := unsafe { zr_l }
	if zr_dl.closed {
		return
	}
	zr_dl.closed = true
	dl.close(zr_dl.h)
}
// == dynlib end ==

pub fn zunwrap[T](zr_x ?T) T {
	return zr_x or { zbr_panic('a nil unwrapped') }
}

// the same, naming the Zebra source place ("file.zbr:line") as the Zig
// side's runtime faults do (the engine's error overlay reads it)
pub fn zunwrap_at[T](zr_x ?T, zr_at string) T {
	return zr_x or { zbr_panic('nil unwrapped at ' + zr_at) }
}

// BUG-667: integer overflow TRAPS on both backends (Sean, 2026-10-30), as a Zig build with
// its safety on does; V's operators wrap. Each helper computes in u64, where wrapping is
// defined in the C V emits (a signed overflow there is undefined, so a check written on the
// signed result could be optimised away), and refuses a result that is not the true one.
// The message is Zig's, so the two backends fail the same way.
const zmin_i64 = i64(-9223372036854775807) - 1

// Shifts are TOTAL (QUICKSTART; the Zig route's std.math.shl / shr): a count at or past the
// width gives 0 for `<<` and the sign for an arithmetic `>>` (0 for an unsigned one), and a
// negative count shifts the other way. V's own shift by such a count answered 0 for all of
// them (-8 >> 70 is -1, -8 << -1 is -4). A sized operand goes through these as its 64-bit
// value and is cut to its type by the caller: the same bits std.math gives at that width.
pub fn zshl_i64(zr_a i64, zr_b i64) i64 {
	if zr_b < 0 {
		if zr_b <= -64 {
			return if zr_a < 0 { i64(-1) } else { i64(0) }
		}
		return zr_a >> u64(-zr_b)
	}
	if zr_b >= 64 {
		return 0
	}
	return i64(u64(zr_a) << u64(zr_b))
}

pub fn zshr_i64(zr_a i64, zr_b i64) i64 {
	if zr_b < 0 {
		if zr_b <= -64 {
			return 0
		}
		return i64(u64(zr_a) << u64(-zr_b))
	}
	if zr_b >= 64 {
		return if zr_a < 0 { i64(-1) } else { i64(0) }
	}
	return zr_a >> u64(zr_b)
}

pub fn zshl_u64(zr_a u64, zr_b i64) u64 {
	if zr_b <= -64 || zr_b >= 64 {
		return 0
	}
	if zr_b < 0 {
		return zr_a >> u64(-zr_b)
	}
	return zr_a << u64(zr_b)
}

pub fn zshr_u64(zr_a u64, zr_b i64) u64 {
	if zr_b <= -64 || zr_b >= 64 {
		return 0
	}
	if zr_b < 0 {
		return zr_a << u64(-zr_b)
	}
	return zr_a >> u64(zr_b)
}

@[inline]
pub fn zadd(zr_a i64, zr_b i64) i64 {
	zr_r := i64(u64(zr_a) + u64(zr_b))
	if ((zr_a ^ zr_r) & (zr_b ^ zr_r)) < 0 {
		zbr_panic('integer overflow')
	}
	return zr_r
}

@[inline]
pub fn zsub(zr_a i64, zr_b i64) i64 {
	zr_r := i64(u64(zr_a) - u64(zr_b))
	if ((zr_a ^ zr_b) & (zr_a ^ zr_r)) < 0 {
		zbr_panic('integer overflow')
	}
	return zr_r
}

@[inline]
pub fn zmul(zr_a i64, zr_b i64) i64 {
	if zr_a >= -2147483648 && zr_a <= 2147483647 && zr_b >= -2147483648 && zr_b <= 2147483647 {
		return zr_a * zr_b // both fit in 32 bits: the product fits in 64
	}
	if zr_a == 0 || zr_b == 0 {
		return 0
	}
	if (zr_a == -1 && zr_b == zmin_i64) || (zr_b == -1 && zr_a == zmin_i64) {
		zbr_panic('integer overflow')
	}
	zr_r := i64(u64(zr_a) * u64(zr_b))
	if zr_r / zr_b != zr_a {
		zbr_panic('integer overflow')
	}
	return zr_r
}

@[inline]
pub fn zneg(zr_a i64) i64 {
	if zr_a == zmin_i64 {
		zbr_panic('integer overflow')
	}
	return -zr_a
}

// Saturating `+| -| *|` on int: the result clamps at the type's bounds instead of
// trapping. Overflow is detected exactly as the checked helpers above detect it.
const zmax_i64 = i64(9223372036854775807)

@[inline]
pub fn zsadd(zr_a i64, zr_b i64) i64 {
	zr_r := i64(u64(zr_a) + u64(zr_b))
	if ((zr_a ^ zr_r) & (zr_b ^ zr_r)) < 0 {
		return if zr_a < 0 { zmin_i64 } else { zmax_i64 }
	}
	return zr_r
}

@[inline]
pub fn zssub(zr_a i64, zr_b i64) i64 {
	zr_r := i64(u64(zr_a) - u64(zr_b))
	if ((zr_a ^ zr_b) & (zr_a ^ zr_r)) < 0 {
		return if zr_a < 0 { zmin_i64 } else { zmax_i64 }
	}
	return zr_r
}

pub fn zsmul(zr_a i64, zr_b i64) i64 {
	if zr_a >= -2147483648 && zr_a <= 2147483647 && zr_b >= -2147483648 && zr_b <= 2147483647 {
		return zr_a * zr_b // both fit in 32 bits: the product fits in 64
	}
	if zr_a == 0 || zr_b == 0 {
		return 0
	}
	zr_neg := (zr_a < 0) != (zr_b < 0)
	if (zr_a == -1 && zr_b == zmin_i64) || (zr_b == -1 && zr_a == zmin_i64) {
		return zmax_i64
	}
	zr_r := i64(u64(zr_a) * u64(zr_b))
	if zr_r / zr_b != zr_a {
		return if zr_neg { zmin_i64 } else { zmax_i64 }
	}
	return zr_r
}

// the one quotient that does not fit (V checks a zero divisor itself)
@[inline]
pub fn zdiv(zr_a i64, zr_b i64) i64 {
	if zr_b == -1 && zr_a == zmin_i64 {
		zbr_panic('integer overflow')
	}
	return zr_a / zr_b
}

// min % -1 traps, as min / -1 does (Rust panics on it in every mode); any other
// remainder by -1 is 0, which the C `%` gives (it faults only on min)
@[inline]
pub fn zmod(zr_a i64, zr_b i64) i64 {
	if zr_b == -1 && zr_a == zmin_i64 {
		zbr_panic('integer overflow')
	}
	return zr_a % zr_b
}

// BUG-761: the sized integers (int8..int32, byte, uint16, uint32). Both operands of any of
// them fit an i64, and so does every true sum, difference, product, quotient and negation
// the i64 helpers above let through; CodeGenV computes there and passes the result through
// zfit with the result type's bounds, which traps on what that type cannot hold -- the Zig
// route's safety-checked arithmetic, and its message.
@[inline]
pub fn zfit(zr_x i64, zr_lo i64, zr_hi i64) i64 {
	if zr_x < zr_lo || zr_x > zr_hi {
		zbr_panic('integer overflow')
	}
	return zr_x
}

// A float as the Zig route's `{e}` writes it (GH-75: the value in a conversion trap):
// the shortest digits that read back as the same float, one before the point, then `e`
// and the exponent bare -- 1e300, -1e300, 1.5e19, 9.223372036854776e18, inf, -inf, nan.
// V's shortest form is the same digits spelled `1e+300`, `5e-01`, `+inf`.
pub fn zfloat_e(zr_x f64) string {
	if zr_x != zr_x {
		return 'nan'
	}
	if math.is_inf(zr_x, 1) {
		return 'inf'
	}
	if math.is_inf(zr_x, -1) {
		return '-inf'
	}
	zr_t := strconv.ftoa_64(zr_x)
	zr_at := zr_t.index('e') or { return zr_t }
	zr_mant := zr_t[..zr_at]
	mut zr_exp := zr_t[zr_at + 1..]
	mut zr_sign := ''
	if zr_exp.starts_with('-') {
		zr_sign = '-'
		zr_exp = zr_exp[1..]
	} else if zr_exp.starts_with('+') {
		zr_exp = zr_exp[1..]
	}
	zr_exp = zr_exp.trim_left('0')
	if zr_exp == '' {
		zr_exp = '0'
		zr_sign = ''
	}
	return zr_mant + 'e' + zr_sign + zr_exp
}

// A float's toInt() (BUG-768, GH-75): truncated toward zero; a value whose integer part an
// int cannot hold stops the program with the Zig route's words (_zbr_float_to_int), and so
// does a NaN (V's own cast is C's, which answers -9223372036854775808 for both and carries
// on). The test is written so that a NaN FAILS it: every comparison with a NaN is false.
pub fn zfloat_int(zr_x f64) i64 {
	if !(zr_x >= -9223372036854775808.0 && zr_x < 9223372036854775808.0) {
		zbr_panic('float conversion out of range: ${zfloat_e(zr_x)} does not fit in int')
	}
	return i64(zr_x)
}

// Math.abs(n) on an int (GH-75): the absolute value of int min has no int. V's math.abs
// answered int min itself and carried on; the Zig route stops (_zbr_abs_int).
pub fn zabs_int(zr_x i64) i64 {
	if zr_x == i64(-9223372036854775807) - 1 {
		zbr_panic('integer overflow: Math.abs(${zr_x}) does not fit in int')
	}
	return if zr_x < 0 { -zr_x } else { zr_x }
}

// Math.abs(x) on a narrower signed int (GH-79): computed in an i64, where it always fits,
// and held to the type's own range -- its minimum has no absolute value there, and the
// program stops naming the Zebra type. The emitter casts the result back to the type.
pub fn zabs_narrow(zr_x i64, zr_lo i64, zr_hi i64, zr_name string) i64 {
	zr_a := if zr_x < 0 { -zr_x } else { zr_x }
	if zr_a > zr_hi {
		zbr_panic('integer overflow: Math.abs(${zr_x}) does not fit in ${zr_name}')
	}
	return zr_a
}

// `x % y` on floats (BUG-768): C's fmod, the dividend's sign. The cases with no remainder
// (y zero, x infinite, either a NaN) are computed as the Zig route's compiler-rt computes
// them, (x*y)/(x*y), so the NaN is the hardware's own and prints with the same sign.
pub fn zfmod(zr_x f64, zr_y f64) f64 {
	if zr_y == 0 || zr_y != zr_y || zr_x != zr_x || math.is_inf(zr_x, 0) {
		zr_p := zr_x * zr_y
		return zr_p / zr_p
	}
	return math.fmod(zr_x, zr_y)
}

// uint / uint64: unsigned wrapping is defined, so the check reads the wrapped result.
@[inline]
pub fn zuadd(zr_a u64, zr_b u64) u64 {
	zr_r := zr_a + zr_b
	if zr_r < zr_a {
		zbr_panic('integer overflow')
	}
	return zr_r
}

@[inline]
pub fn zusub(zr_a u64, zr_b u64) u64 {
	if zr_b > zr_a {
		zbr_panic('integer overflow')
	}
	return zr_a - zr_b
}

@[inline]
pub fn zumul(zr_a u64, zr_b u64) u64 {
	if zr_a == 0 || zr_b == 0 {
		return 0
	}
	zr_r := zr_a * zr_b
	if zr_r / zr_b != zr_a {
		zbr_panic('integer overflow')
	}
	return zr_r
}

// The checked conversions (`n.toInt8()`, `u.toInt()`, BUG-534's family): the value when it
// is within the target's bounds, else the Zig route's trap, naming the Zebra type. A source
// that is not a u64 arrives as an i64 (every such value fits one); a u64 has its own.
pub fn zint_conv(zr_x i64, zr_lo i64, zr_hi i64, zr_name string) i64 {
	if zr_x < zr_lo || zr_x > zr_hi {
		zbr_panic('integer conversion out of range: ${zr_x} does not fit in ${zr_name}')
	}
	return zr_x
}

pub fn zuint_conv(zr_x u64, zr_hi u64, zr_name string) u64 {
	if zr_x > zr_hi {
		zbr_panic('integer conversion out of range: ${zr_x} does not fit in ${zr_name}')
	}
	return zr_x
}

// a sized integer inside a printed container or optional: its number
pub fn zshow_i8(zr_x i8) string {
	return zr_x.str()
}

pub fn zshow_i16(zr_x i16) string {
	return zr_x.str()
}

pub fn zshow_i32(zr_x i32) string {
	return zr_x.str()
}

pub fn zshow_u16(zr_x u16) string {
	return zr_x.str()
}

pub fn zshow_u32(zr_x u32) string {
	return zr_x.str()
}

pub fn zshow_u64(zr_x u64) string {
	return zr_x.str()
}

// the compiler's own version string (`zig"_zbr_version"` on the Zig backend)
// Zebra's DateTime: the epoch milliseconds (the Zig backend's _DateTime)
// DateTime: an instant (epoch_ms, milliseconds since the Unix epoch, UTC) and the UTC offset
// of the wall clock it is read on, in minutes (0 unless it came from DateTime.local()). The
// calendar fields, format and toIso8601 read the wall clock (epoch_ms + offset); equality,
// ordering, timestamp and the intervals read the instant. A transcription of the Zig
// route's _dt_* (stdlib_preamble.zig), the same integer arithmetic step for step.
pub struct ZDateTime {
pub:
	epoch_ms       i64
	offset_minutes i64
}

// equality and order are the INSTANT's (two values for one moment in two zones are equal)
fn (zr_a ZDateTime) == (zr_b ZDateTime) bool {
	return zr_a.epoch_ms == zr_b.epoch_ms
}

fn (zr_a ZDateTime) < (zr_b ZDateTime) bool {
	return zr_a.epoch_ms < zr_b.epoch_ms
}

// what print shows, as the Zig route's
pub fn (zr_d ZDateTime) str() string {
	return '_DateTime{epoch_ms: ${zr_d.epoch_ms}, offsetMinutes: ${zr_d.offset_minutes}}'
}

pub fn zdatetime_now() ZDateTime {
	return ZDateTime{
		epoch_ms: time.now().unix_milli()
	}
}

// DateTime.local(): now, with the machine's own UTC offset
pub fn zdatetime_local() ZDateTime {
	return ZDateTime{
		epoch_ms:       time.now().unix_milli()
		offset_minutes: i64(time.offset()) / 60
	}
}

pub fn zdatetime_from_epoch(zr_ms i64) ZDateTime {
	return ZDateTime{
		epoch_ms: zr_ms
	}
}

// == zones begin ==
// DateTime.inZone (GH-174). The NAMES are the Zig route's table (`_tz_table` in
// selfhost/stdlib_preamble.zig, 82 of them: tools/v_check.sh holds the two lists together), so
// a name one route knows the other knows. The OFFSETS are the zone database's, which V reads
// from ZONEINFO, then (off Windows) the system's zone files, then the zoneinfo.zip of the V
// that built the program, then the copy `import time.tzdata` compiles into the program: so a
// program answers from the machine's own zone data where it has some, and never without any.
// A name outside the list is none (BUG-711: never UTC). A listed zone whose data cannot be
// read stops the program: none there would read as "no such zone".
const zr_zone_names = [
	'UTC', 'Etc/UTC', 'Etc/GMT', 'America/New_York', 'America/Detroit',
	'America/Indiana/Indianapolis', 'America/Kentucky/Louisville', 'America/Toronto',
	'America/Chicago', 'America/Winnipeg', 'America/Mexico_City', 'America/Denver',
	'America/Phoenix', 'America/Los_Angeles', 'America/Vancouver', 'America/Anchorage',
	'America/Adak', 'Pacific/Honolulu', 'America/Bogota', 'America/Lima', 'America/Sao_Paulo',
	'America/Argentina/Buenos_Aires', 'America/Santiago', 'Europe/London', 'Europe/Dublin',
	'Europe/Lisbon', 'Europe/Paris', 'Europe/Berlin', 'Europe/Amsterdam', 'Europe/Rome',
	'Europe/Madrid', 'Europe/Brussels', 'Europe/Vienna', 'Europe/Warsaw', 'Europe/Prague',
	'Europe/Stockholm', 'Europe/Oslo', 'Europe/Copenhagen', 'Europe/Zurich', 'Europe/Athens',
	'Europe/Helsinki', 'Europe/Bucharest', 'Europe/Kyiv', 'Europe/Istanbul', 'Europe/Moscow',
	'Europe/Minsk', 'Asia/Dubai', 'Asia/Tehran', 'Asia/Kabul', 'Asia/Karachi', 'Asia/Kolkata',
	'Asia/Colombo', 'Asia/Kathmandu', 'Asia/Dhaka', 'Asia/Almaty', 'Asia/Yangon', 'Asia/Bangkok',
	'Asia/Ho_Chi_Minh', 'Asia/Jakarta', 'Asia/Shanghai', 'Asia/Hong_Kong', 'Asia/Singapore',
	'Asia/Taipei', 'Asia/Kuala_Lumpur', 'Asia/Seoul', 'Asia/Tokyo', 'Australia/Darwin',
	'Australia/Adelaide', 'Australia/Perth', 'Australia/Brisbane', 'Australia/Sydney',
	'Australia/Melbourne', 'Australia/Hobart', 'Pacific/Auckland', 'Pacific/Fiji', 'Pacific/Guam',
	'Africa/Cairo', 'Africa/Nairobi', 'Africa/Johannesburg', 'Africa/Lagos', 'Atlantic/Azores',
	'Atlantic/Cape_Verde',
]

__global (
	zr_zone_mu   sync.Mutex
	zr_zone_locs map[string]&time.Location // a zone's data is read once a program
)

pub fn zdt_in_zone(zr_d ZDateTime, zr_name string) ?ZDateTime {
	if zr_name !in zr_zone_names {
		return none
	}
	zr_zone_mu.lock()
	zr_loc := zr_zone_locs[zr_name] or {
		zr_new := time.load_location(zr_name) or {
			zr_zone_mu.unlock()
			zbr_panic("DateTime.inZone failed on '${zr_name}': ${err.msg()}")
		}
		zr_zone_locs[zr_name] = zr_new
		zr_new
	}
	zr_zone_mu.unlock()
	// the instant stays (GH-107); the value carries the zone's offset at that instant, to the
	// minute (an offset with seconds in it, a zone's local mean time, is floored)
	zr_off := zr_loc.offset_at(zdt_fdiv(zr_d.epoch_ms, 1000)) or {
		zbr_panic("DateTime.inZone failed on '${zr_name}': ${err.msg()}")
	}
	return ZDateTime{
		epoch_ms:       zr_d.epoch_ms
		offset_minutes: zdt_fdiv(i64(zr_off), 60)
	}
}
// == zones end ==

// floor division and its remainder (the divisor is positive everywhere here)
@[inline]
fn zdt_fdiv(zr_a i64, zr_b i64) i64 {
	zr_q := zr_a / zr_b
	return if zr_a % zr_b != 0 && zr_a < 0 { zr_q - 1 } else { zr_q }
}

@[inline]
fn zdt_fmod(zr_a i64, zr_b i64) i64 {
	zr_r := zr_a % zr_b
	return if zr_r < 0 { zr_r + zr_b } else { zr_r }
}

struct ZDtG {
	year   i64
	month  i64
	day    i64
	hour   i64
	minute i64
	second i64
}

fn zdt_local_ms(zr_d ZDateTime) i64 {
	return zr_d.epoch_ms + zr_d.offset_minutes * 60000
}

fn zdt_is_leap(zr_y i64) bool {
	return zdt_fmod(zr_y, 4) == 0 && (zdt_fmod(zr_y, 100) != 0 || zdt_fmod(zr_y, 400) == 0)
}

fn zdt_days_in_month(zr_y i64, zr_m i64) i64 {
	if zr_m == 2 && zdt_is_leap(zr_y) {
		return 29
	}
	return [i64(31), 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][int(zr_m - 1)]
}

// Fliegel-Van Flandern: the Julian day number to the civil Gregorian date
fn zdt_to_gregorian(zr_ms i64) ZDtG {
	zr_s := zdt_fdiv(zr_ms, 1000)
	zr_days := zdt_fdiv(zr_s, 86400)
	zr_rem := zdt_fmod(zr_s, 86400)
	zr_jd := zr_days + 2440588
	mut zr_l := zr_jd + 68569
	zr_n := zdt_fdiv(4 * zr_l, 146097)
	zr_l = zr_l - zdt_fdiv(146097 * zr_n + 3, 4)
	zr_ii := zdt_fdiv(4000 * (zr_l + 1), 1461001)
	zr_l = zr_l - zdt_fdiv(1461 * zr_ii, 4) + 31
	zr_jj := zdt_fdiv(80 * zr_l, 2447)
	zr_day := zr_l - zdt_fdiv(2447 * zr_jj, 80)
	zr_l = zdt_fdiv(zr_jj, 11)
	zr_month := zr_jj + 2 - 12 * zr_l
	zr_year := 100 * (zr_n - 49) + zr_ii + zr_l
	return ZDtG{
		year:   zr_year
		month:  zr_month
		day:    zr_day
		hour:   zdt_fdiv(zr_rem, 3600)
		minute: zdt_fdiv(zdt_fmod(zr_rem, 3600), 60)
		second: zdt_fmod(zr_rem, 60)
	}
}

// DateTime.of(y, m, d, h, min, s), by Richards' algorithm: the civil date to the day number
pub fn zdatetime_of(zr_y i64, zr_mo i64, zr_d i64, zr_h i64, zr_mi i64, zr_s i64) ZDateTime {
	zr_a := zdt_fdiv(14 - zr_mo, 12)
	zr_yy := zr_y + 4800 - zr_a
	zr_m := zr_mo + 12 * zr_a - 3
	zr_jdn := zr_d + zdt_fdiv(153 * zr_m + 2, 5) + 365 * zr_yy + zdt_fdiv(zr_yy, 4) - zdt_fdiv(zr_yy, 100) +
		zdt_fdiv(zr_yy, 400) - 32045
	zr_days := zr_jdn - 2440588
	return ZDateTime{
		epoch_ms: (zr_days * 86400 + zr_h * 3600 + zr_mi * 60 + zr_s) * 1000
	}
}

// the calendar fields by number: 0 year, 1 month, 2 day, 3 hour, 4 minute, 5 second
pub fn zdt_field(zr_d ZDateTime, zr_which int) i64 {
	zr_g := zdt_to_gregorian(zdt_local_ms(zr_d))
	return match zr_which {
		0 { zr_g.year }
		1 { zr_g.month }
		2 { zr_g.day }
		3 { zr_g.hour }
		4 { zr_g.minute }
		else { zr_g.second }
	}
}

// Monday 1 ... Sunday 7 (day 0 of the epoch was a Thursday)
pub fn zdt_weekday(zr_d ZDateTime) i64 {
	return zdt_fmod(zdt_fdiv(zdt_local_ms(zr_d), 86400000) + 3, 7) + 1
}

// DateTime.inCalendar: the Gregorian view of the value's local date, whichever calendar is
// named. It is the one calendar either route has: the Zig route's _dt_in_calendar does not
// read its argument either, and `era` is empty there too.
pub struct ZCalendarView {
pub:
	year       i64
	month      i64
	day        i64
	weekday    i64
	month_name string
	era        string
}

pub fn zdt_in_calendar(zr_d ZDateTime, zr_cal string) ZCalendarView {
	zr_g := zdt_to_gregorian(zdt_local_ms(zr_d))
	return ZCalendarView{
		year:       zr_g.year
		month:      zr_g.month
		day:        zr_g.day
		weekday:    zdt_weekday(zr_d)
		month_name: zdt_long_months[int(zr_g.month)]
		era:        ''
	}
}

pub fn zdt_add_ms(zr_d ZDateTime, zr_ms i64) ZDateTime {
	return ZDateTime{
		epoch_ms:       zr_d.epoch_ms + zr_ms
		offset_minutes: zr_d.offset_minutes
	}
}

fn zdt_from_local(zr_local ZDateTime, zr_off i64) ZDateTime {
	return ZDateTime{
		epoch_ms:       zr_local.epoch_ms - zr_off * 60000
		offset_minutes: zr_off
	}
}

// addMonths / addYears work on the wall clock; a day the new month lacks is its last day
pub fn zdt_add_months(zr_d ZDateTime, zr_months i64) ZDateTime {
	zr_g := zdt_to_gregorian(zdt_local_ms(zr_d))
	zr_total := (zr_g.month - 1) + zr_months
	zr_ny := zr_g.year + zdt_fdiv(zr_total, 12)
	zr_nm := zdt_fmod(zr_total, 12) + 1
	zr_max := zdt_days_in_month(zr_ny, zr_nm)
	zr_nd := if zr_g.day > zr_max { zr_max } else { zr_g.day }
	return zdt_from_local(zdatetime_of(zr_ny, zr_nm, zr_nd, zr_g.hour, zr_g.minute, zr_g.second),
		zr_d.offset_minutes)
}

pub fn zdt_add_years(zr_d ZDateTime, zr_years i64) ZDateTime {
	zr_g := zdt_to_gregorian(zdt_local_ms(zr_d))
	zr_ny := zr_g.year + zr_years
	zr_max := zdt_days_in_month(zr_ny, zr_g.month)
	zr_nd := if zr_g.day > zr_max { zr_max } else { zr_g.day }
	return zdt_from_local(zdatetime_of(zr_ny, zr_g.month, zr_nd, zr_g.hour, zr_g.minute, zr_g.second),
		zr_d.offset_minutes)
}

fn zdt_pad(zr_n i64, zr_w int) string {
	mut zr_s := zr_n.str()
	for zr_s.len < zr_w {
		zr_s = '0' + zr_s
	}
	return zr_s
}

// 2024-03-15T14:30:45Z; a wall clock off UTC is labelled with its own offset (+05:30)
pub fn zdt_iso8601(zr_d ZDateTime) string {
	zr_g := zdt_to_gregorian(zdt_local_ms(zr_d))
	mut zr_zone := 'Z'
	if zr_d.offset_minutes != 0 {
		zr_a := if zr_d.offset_minutes < 0 { -zr_d.offset_minutes } else { zr_d.offset_minutes }
		zr_sign := if zr_d.offset_minutes < 0 { '-' } else { '+' }
		zr_zone = zr_sign + zdt_pad(zr_a / 60, 2) + ':' + zdt_pad(zr_a % 60, 2)
	}
	return zdt_pad(zr_g.year, 4) + '-' + zdt_pad(zr_g.month, 2) + '-' + zdt_pad(zr_g.day, 2) + 'T' +
		zdt_pad(zr_g.hour, 2) + ':' + zdt_pad(zr_g.minute, 2) + ':' + zdt_pad(zr_g.second, 2) + zr_zone
}

const zdt_short_months = ['', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov',
	'Dec']
const zdt_long_months = ['', 'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
	'September', 'October', 'November', 'December']
const zdt_short_days = ['', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
const zdt_long_days = ['', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday']

// dt.format(pattern): runs of y M d H m s E are the field, every other byte is itself
// (yyyy / yy; MMMM March, MMM Mar, MM 03, M 3; dd / d; HH mm ss always two digits; EEEE
// Friday, E Fri)
pub fn zdt_format(zr_d ZDateTime, zr_pattern string) string {
	zr_g := zdt_to_gregorian(zdt_local_ms(zr_d))
	mut zr_out := []u8{}
	mut zr_i := 0
	for zr_i < zr_pattern.len {
		zr_c := zr_pattern[zr_i]
		mut zr_cnt := 1
		for zr_i + zr_cnt < zr_pattern.len && zr_pattern[zr_i + zr_cnt] == zr_c {
			zr_cnt++
		}
		match zr_c {
			`y` {
				if zr_cnt >= 4 {
					zr_out << zdt_pad(zr_g.year, 4).bytes()
				} else {
					zr_out << zdt_pad(zr_g.year % 100, 2).bytes()
				}
			}
			`M` {
				if zr_cnt >= 4 {
					zr_out << zdt_long_months[int(zr_g.month)].bytes()
				} else if zr_cnt >= 3 {
					zr_out << zdt_short_months[int(zr_g.month)].bytes()
				} else if zr_cnt >= 2 {
					zr_out << zdt_pad(zr_g.month, 2).bytes()
				} else {
					zr_out << zr_g.month.str().bytes()
				}
			}
			`d` {
				if zr_cnt >= 2 {
					zr_out << zdt_pad(zr_g.day, 2).bytes()
				} else {
					zr_out << zr_g.day.str().bytes()
				}
			}
			`H` {
				zr_out << zdt_pad(zr_g.hour, 2).bytes()
			}
			`m` {
				zr_out << zdt_pad(zr_g.minute, 2).bytes()
			}
			`s` {
				zr_out << zdt_pad(zr_g.second, 2).bytes()
			}
			`E` {
				zr_wd := int(zdt_weekday(zr_d))
				zr_out << (if zr_cnt >= 4 { zdt_long_days[zr_wd] } else { zdt_short_days[zr_wd] }).bytes()
			}
			else {
				for _ in 0 .. zr_cnt {
					zr_out << zr_c
				}
			}
		}
		zr_i += zr_cnt
	}
	return zr_out.bytestr()
}

pub fn zdt_days_between(zr_a ZDateTime, zr_b ZDateTime) i64 {
	return zdt_fdiv(zr_b.epoch_ms - zr_a.epoch_ms, 86400000)
}

pub fn zdt_seconds_between(zr_a ZDateTime, zr_b ZDateTime) i64 {
	return zdt_fdiv(zr_b.epoch_ms - zr_a.epoch_ms, 1000)
}

// BUG-841: a local its function shares with a lambda (QUICKSTART §19). A V closure holds a
// copy of what it captures, so the local is a heap cell and the closure copies the pointer:
// `mut k := zcell(i64(1))`, read and written as `k.v`, captured `[mut k]`.
@[heap]
pub struct ZCell[T] {
pub mut:
	v T
}

pub fn zcell[T](zr_v T) &ZCell[T] {
	return &ZCell[T]{
		v: zr_v
	}
}

// Zebra's tuples: (A, B) is ZTuple2[A, B], its elements f0 and f1 (`t.0` is `t.f0`)
pub struct ZTuple2[A, B] {
pub mut:
	f0 A
	f1 B
}

pub struct ZTuple3[A, B, D] {
pub mut:
	f0 A
	f1 B
	f2 D
}

pub struct ZTuple4[A, B, D, G] {
pub mut:
	f0 A
	f1 B
	f2 D
	f3 G
}

pub struct ZTuple5[A, B, D, G, H] {
pub mut:
	f0 A
	f1 B
	f2 D
	f3 G
	f4 H
}

pub const zbr_version = 'zebra (V backend, proof of concept)'

pub fn zsort_i64(mut zr_l ZList[i64]) {
	zr_l.items.sort()
}

pub fn zsort_f64(mut zr_l ZList[f64]) {
	zr_l.items.sort()
}

// a list sorted by a comparator or a key: stable insertion sorts (the Zig
// backend's std.mem.sort is stable, so ties keep their order on both)
pub fn zlist_sort_with[T](mut zr_l ZList[T], zr_less fn (T, T) bool) {
	for zr_i := 1; zr_i < zr_l.items.len; zr_i++ {
		for zr_j := zr_i; zr_j > 0 && zr_less(zr_l.items[zr_j], zr_l.items[zr_j - 1]); zr_j-- {
			zr_tmp := zr_l.items[zr_j]
			zr_l.items[zr_j] = zr_l.items[zr_j - 1]
			zr_l.items[zr_j - 1] = zr_tmp
		}
	}
}

pub fn zlist_sort_by_i64[T](mut zr_l ZList[T], zr_key fn (T) i64) {
	for zr_i := 1; zr_i < zr_l.items.len; zr_i++ {
		for zr_j := zr_i; zr_j > 0 && zr_key(zr_l.items[zr_j]) < zr_key(zr_l.items[zr_j - 1]); zr_j-- {
			zr_tmp := zr_l.items[zr_j]
			zr_l.items[zr_j] = zr_l.items[zr_j - 1]
			zr_l.items[zr_j - 1] = zr_tmp
		}
	}
}

pub fn zlist_sort_by_f64[T](mut zr_l ZList[T], zr_key fn (T) f64) {
	for zr_i := 1; zr_i < zr_l.items.len; zr_i++ {
		for zr_j := zr_i; zr_j > 0 && zr_key(zr_l.items[zr_j]) < zr_key(zr_l.items[zr_j - 1]); zr_j-- {
			zr_tmp := zr_l.items[zr_j]
			zr_l.items[zr_j] = zr_l.items[zr_j - 1]
			zr_l.items[zr_j - 1] = zr_tmp
		}
	}
}

pub fn zlist_sort_by_str[T](mut zr_l ZList[T], zr_key fn (T) string) {
	for zr_i := 1; zr_i < zr_l.items.len; zr_i++ {
		for zr_j := zr_i; zr_j > 0 && zr_key(zr_l.items[zr_j]) < zr_key(zr_l.items[zr_j - 1]); zr_j-- {
			zr_tmp := zr_l.items[zr_j]
			zr_l.items[zr_j] = zr_l.items[zr_j - 1]
			zr_l.items[zr_j - 1] = zr_tmp
		}
	}
}

pub fn zsort_str(mut zr_l ZList[string]) {
	zr_l.items.sort()
}

pub fn zlist_index_of[T](zr_l &ZList[T], zr_x T) i64 {
	for zr_i, it in zr_l.items {
		if it == zr_x {
			return i64(zr_i)
		}
	}
	return -1
}

pub fn zlist_remove[T](mut zr_l ZList[T], zr_x T) bool {
	zr_i := zlist_index_of(zr_l, zr_x)
	if zr_i < 0 {
		return false
	}
	zr_l.items.delete(int(zr_i))
	return true
}

pub fn zlist_reverse[T](zr_l &ZList[T]) &ZList[T] {
	return &ZList[T]{
		items: zr_l.items.reverse()
	}
}

// xs.any(f) / all(f) / find(f) / filter(f) / map(f) / reduce(init, f): the Zig route's
// _zebra_list_* -- in the list's order, any / all / find stopping at the first answer,
// find's nil when nothing matches, a fold from the left
pub fn zlist_any[T](zr_l &ZList[T], zr_f fn (T) bool) bool {
	for zr_x in zr_l.items {
		if zr_f(zr_x) {
			return true
		}
	}
	return false
}

pub fn zlist_all[T](zr_l &ZList[T], zr_f fn (T) bool) bool {
	for zr_x in zr_l.items {
		if !zr_f(zr_x) {
			return false
		}
	}
	return true
}

pub fn zlist_find[T](zr_l &ZList[T], zr_f fn (T) bool) ?T {
	for zr_x in zr_l.items {
		if zr_f(zr_x) {
			return zr_x
		}
	}
	return none
}

pub fn zlist_filter[T](zr_l &ZList[T], zr_f fn (T) bool) &ZList[T] {
	mut zr_out := new_zlist[T]()
	for zr_x in zr_l.items {
		if zr_f(zr_x) {
			zr_out.items << zr_x
		}
	}
	return zr_out
}

pub fn zlist_map[T, V](zr_l &ZList[T], zr_f fn (T) V) &ZList[V] {
	mut zr_out := new_zlist[V]()
	for zr_x in zr_l.items {
		zr_out.items << zr_f(zr_x)
	}
	return zr_out
}

pub fn zlist_reduce[T, V](zr_l &ZList[T], zr_init V, zr_f fn (V, T) V) V {
	mut zr_acc := zr_init
	for zr_x in zr_l.items {
		zr_acc = zr_f(zr_acc, zr_x)
	}
	return zr_acc
}

pub fn zlist_contains[T](zr_l &ZList[T], zr_x T) bool {
	// (a loop rather than `x in l.items`: V 0.5.2's -g line map blamed the `in`
	// for a C error that was the generic insert's; a standalone `in` compiles)
	for it in zr_l.items {
		if it == zr_x {
			return true
		}
	}
	return false
}

// the list's own spellings, reached when the emitter knows the receiver is a list
// `xs.pop()`: the last element, removed, or a Zebra error on an empty list (the Zig side's
// _zbr_list_pop, BUG-545), so `xs.pop()?` propagates on both backends
pub fn (mut zr_l ZList[T]) pop() !T {
	if zr_l.items.len == 0 {
		return error('pop on an empty list')
	}
	return zr_l.items.pop()
}

pub fn (mut zr_l ZList[T]) remove_at(zr_i i64) {
	zr_l.items.delete(int(zr_i))
}

pub fn (zr_l &ZList[T]) reversed() &ZList[T] {
	return zlist_reverse(zr_l)
}

// ── str ────────────────────────────────────────────────────────────────────
// ── sys ───────────────────────────────────────────────────────────────────
pub struct ZRunResult {
pub mut:
	exit_code i64
	stdout    string
	stderr    string
}

// a SysRunResult as text: the Zig route's `SysRunResult{exit_code: 0, stdout: "...", stderr: ""}`
// (the streams between quotes as they are, a line end included)
pub fn zshow_run(zr_r ZRunResult) string {
	return 'SysRunResult{exit_code: ' + zr_r.exit_code.str() + ', stdout: ' + zshow_q_str(zr_r.stdout) +
		', stderr: ' + zshow_q_str(zr_r.stderr) + '}'
}

// a child's status once it has been waited for: on Windows the whole 32-bit status, as
// Windows records it (GH-94: V keeps it as a signed int, so an access violation,
// 0xC0000005, read -1073741819); elsewhere the code as V has it
fn zr_child_status(zr_code int) i64 {
	$if windows {
		return i64(u32(zr_code))
	} $else {
		return i64(zr_code)
	}
}

// sys.run(argv): the program run to completion, its streams captured
pub fn zsys_run(zr_argv &ZList[string]) ZRunResult {
	if zr_argv.count() == 0 {
		return ZRunResult{ exit_code: -1, stderr: 'sys.run: no program named' }
	}
	mut zr_p := os.new_process(zr_argv.items[0])
	zr_p.set_args(zr_argv.items[1..].clone())
	zr_p.set_redirect_stdio()
	zr_p.run()
	zr_out := zr_p.stdout_slurp()
	zr_errs := zr_p.stderr_slurp()
	zr_p.wait()
	zr_code := zr_p.code
	zr_p.close()
	return ZRunResult{ exit_code: zr_child_status(zr_code), stdout: zr_out, stderr: zr_errs }
}

// ── sys.spawnPiped: a conversation with a child over its three pipes ──────
// The Zig preamble's _SysProcess: readAvailable / readErrAvailable drain what
// the pipe already holds without blocking (V's stdout_read peeks first), write
// is a blocking write of a small message, isRunning polls and reaps the exit
// code. closeStdin closes the write end where the Process keeps it (see there).
@[heap]
pub struct ZSysProcess {
pub mut:
	p         &os.Process = unsafe { nil }
	alive     bool
	pid       i64 = -1 // the child's process id; -1 when it never started
	exit_code i64 = -1 // -1 until the child has been seen to exit
	stdin_closed bool // closeStdin was called: the write end is closed and a write answers false
	quiet     bool    // started by sys.spawn: no pipes and no os.Process (see zsys_spawn)
	quiet_h   voidptr // Windows: a quiet child's process handle, nil once it is closed
}

// CreateProcessW's two records, as far as zsys_spawn fills and reads them (windows.h
// has the rest, and a field not named here is zero)
@[typedef]
struct C.STARTUPINFOW {
mut:
	cb         u32
	dwFlags    u32
	hStdInput  voidptr
	hStdOutput voidptr
	hStdError  voidptr
}

@[typedef]
struct C.PROCESS_INFORMATION {
mut:
	hProcess    voidptr
	hThread     voidptr
	dwProcessId u32
	dwThreadId  u32
}

// ── sys.spawn: a child nobody talks to ─────────────────────────────────────
// The Zig preamble's _sys_spawn: the child's stdin and stdout are the null device and
// its stderr is the parent's. V's os.Process starts a child on the parent's three
// streams or on three pipes and has no third way (set_stdin_path names a file for
// stdin and leaves stdout the parent's), so this child is started here: CreateProcessW
// with the three handles named on Windows, fork and exec elsewhere. It is no
// os.Process: the handle keeps the process handle (Windows) or the pid, and
// is_running / kill ask the OS (quiet_running, kill below).
pub fn zsys_spawn(zr_argv &ZList[string]) &ZSysProcess {
	mut zr_r := &ZSysProcess{}
	if zr_argv.count() == 0 {
		return zr_r
	}
	// resolved first, as the piped spawn does: a program that is not there is a
	// process that is not running
	zr_prog := zsys_resolve_program(zr_argv.items[0])
	if zr_prog == '' {
		return zr_r
	}
	zr_r.quiet = true
	$if windows {
		mut zr_cmd := zr_win_quote_arg(zr_argv.items[0])
		for zr_i := 1; zr_i < zr_argv.items.len; zr_i++ {
			zr_cmd += ' ' + zr_win_quote_arg(zr_argv.items[zr_i])
		}
		// GENERIC_READ | GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE, OPEN_EXISTING
		zr_nul := C.CreateFileW('NUL'.to_wide(), u32(0xC0000000), u32(3), unsafe { nil },
			u32(3), u32(0), unsafe { nil })
		if zr_nul == voidptr(-1) { // INVALID_HANDLE_VALUE
			return zr_r
		}
		C.SetHandleInformation(zr_nul, u32(1), u32(1)) // HANDLE_FLAG_INHERIT
		mut zr_si := C.STARTUPINFOW{}
		zr_si.cb = u32(sizeof(C.STARTUPINFOW))
		zr_si.dwFlags = u32(0x100) // STARTF_USESTDHANDLES
		zr_si.hStdInput = zr_nul
		zr_si.hStdOutput = zr_nul
		zr_si.hStdError = C.GetStdHandle(u32(0xfffffff4)) // STD_ERROR_HANDLE
		mut zr_pi := C.PROCESS_INFORMATION{}
		// a batch file is run by the command line alone (CreateProcessW starts the
		// command interpreter for it); anything else is named as the file to run
		zr_low := zr_prog.to_lower()
		mut zr_app := &u16(unsafe { nil })
		if !zr_low.ends_with('.bat') && !zr_low.ends_with('.cmd') {
			zr_app = zr_prog.to_wide()
		}
		zr_ok := C.CreateProcessW(zr_app, zr_cmd.to_wide(), unsafe { nil }, unsafe { nil },
			true, u32(0), unsafe { nil }, unsafe { nil }, voidptr(&zr_si), voidptr(&zr_pi))
		C.CloseHandle(zr_nul)
		if !zr_ok {
			return zr_r
		}
		C.CloseHandle(zr_pi.hThread)
		zr_r.quiet_h = zr_pi.hProcess
		zr_r.pid = i64(zr_pi.dwProcessId)
		zr_r.alive = true
	} $else {
		// everything the child needs is made before the fork: between fork and exec
		// the child may not allocate (another thread's lock on the allocator was
		// copied locked and nobody is there to release it: vlang/v#28509)
		mut zr_cargv := []&char{cap: zr_argv.items.len + 1}
		for zr_i := 0; zr_i < zr_argv.items.len; zr_i++ {
			zr_cargv << &char(zr_argv.items[zr_i].str)
		}
		zr_cargv << &char(unsafe { nil })
		zr_null := C.open(c'/dev/null', C.O_RDWR)
		zr_pid := C.fork()
		if zr_pid == 0 {
			if zr_null >= 0 {
				C.dup2(zr_null, 0)
				C.dup2(zr_null, 1)
				if zr_null > 2 {
					C.close(zr_null)
				}
			}
			// the resolved path has a slash in it, so execvp searches nothing
			C.execvp(&char(zr_prog.str), &&char(zr_cargv.data))
			C._exit(127)
		}
		if zr_null >= 0 {
			C.close(zr_null)
		}
		if zr_pid < 0 {
			return zr_r
		}
		zr_r.pid = i64(zr_pid)
		zr_r.alive = true
	}
	return zr_r
}

// one argument as CreateProcessW's command line carries it, by the rule the C runtime
// reads it back with: bare when it has no space, tab or quote; else between quotes,
// with a quote written as backslash quote and the backslashes that stand before a
// quote (or before the closing one) doubled. 34 is the quote, 92 the backslash.
fn zr_win_quote_arg(zr_a string) string {
	if zr_a.len == 0 {
		return '""'
	}
	if !zr_a.contains_any(' \t"') {
		return zr_a
	}
	mut zr_b := []u8{cap: zr_a.len + 8}
	zr_b << u8(34)
	mut zr_bs := 0
	for zr_ch in zr_a.bytes() {
		if zr_ch == 92 {
			zr_bs++
			continue
		}
		if zr_ch == 34 {
			for _ in 0 .. zr_bs * 2 + 1 {
				zr_b << u8(92)
			}
			zr_b << u8(34)
			zr_bs = 0
			continue
		}
		for _ in 0 .. zr_bs {
			zr_b << u8(92)
		}
		zr_bs = 0
		zr_b << zr_ch
	}
	for _ in 0 .. zr_bs * 2 {
		zr_b << u8(92)
	}
	zr_b << u8(34)
	return zr_b.bytestr()
}

// a quiet child, asked of the OS: still there, or gone with its status kept. The
// status is the Zig route's: the whole 32 bits on Windows (GH-94), elsewhere the exit
// code, or 128 + the signal for a child a signal ended.
fn (mut zr_r ZSysProcess) quiet_running() bool {
	$if windows {
		if C.WaitForSingleObject(zr_r.quiet_h, 0) == 258 { // WAIT_TIMEOUT
			return true
		}
		mut zr_code := u32(0)
		if C.GetExitCodeProcess(zr_r.quiet_h, unsafe { &C.DWORD(&zr_code) }) {
			zr_r.exit_code = i64(zr_code)
		}
		C.CloseHandle(zr_r.quiet_h)
		zr_r.quiet_h = unsafe { nil }
	} $else {
		mut zr_st := i32(0)
		zr_rc := C.waitpid(i32(zr_r.pid), &zr_st, C.WNOHANG)
		if zr_rc == 0 {
			return true
		}
		if zr_rc > 0 {
			if zr_st & 0x7f == 0 {
				zr_r.exit_code = i64((zr_st >> 8) & 0xff)
			} else {
				zr_r.exit_code = 128 + i64(zr_st & 0x7f)
			}
		}
	}
	zr_r.alive = false
	return false
}

pub fn zsys_spawn_piped(zr_argv &ZList[string]) &ZSysProcess {
	return zsys_spawn_piped_in(zr_argv, '')
}

// cwd == '' inherits the parent's directory, else the child starts there
pub fn zsys_spawn_piped_in(zr_argv &ZList[string], zr_cwd string) &ZSysProcess {
	mut zr_r := &ZSysProcess{}
	if zr_argv.count() == 0 {
		return zr_r
	}
	// resolved first: V's os.Process on Windows ends the whole program on a
	// CreateProcess failure ("failed CreateProcess", exit 1), where Zebra's
	// contract is a process that is not running (isRunning false, exitCode -1)
	zr_prog := zsys_resolve_program(zr_argv.items[0])
	if zr_prog == '' {
		return zr_r
	}
	mut zr_p := os.new_process(zr_prog)
	zr_p.set_args(zr_argv.items[1..].clone())
	if zr_cwd != '' {
		zr_p.set_work_folder(zr_cwd)
	}
	zr_p.set_redirect_stdio()
	zr_p.run()
	zr_r.p = zr_p
	zr_r.alive = zr_p.err == '' && zr_p.status == .running
	if zr_r.alive {
		zr_r.pid = i64(zr_p.pid)
	}
	return zr_r
}

// a bare name through PATH (with .exe on Windows when the name has no
// extension), a path by its existence; '' when nothing is there
fn zsys_resolve_program(zr_name string) string {
	if zr_name.contains('/') || zr_name.contains('\\') {
		if os.exists(zr_name) {
			return zr_name
		}
		$if windows {
			if !zr_name.to_lower().ends_with('.exe') && os.exists(zr_name + '.exe') {
				return zr_name + '.exe'
			}
		}
		return ''
	}
	zr_found := os.find_abs_path_of_executable(zr_name) or { '' }
	if zr_found != '' {
		return zr_found
	}
	$if windows {
		if !zr_name.to_lower().ends_with('.exe') {
			return os.find_abs_path_of_executable(zr_name + '.exe') or { '' }
		}
	}
	return ''
}

pub fn (mut zr_r ZSysProcess) is_running() bool {
	if !zr_r.alive {
		return false
	}
	if zr_r.quiet {
		return zr_r.quiet_running()
	}
	if zr_r.p.is_alive() {
		return true
	}
	zr_r.alive = false
	// is_alive only looks; wait() fills p.code and closes the child's ends of
	// the pipes (the parent's read ends stay: what the child wrote is still there)
	zr_r.p.wait()
	zr_r.exit_code = zr_child_status(zr_r.p.code)
	return false
}

pub fn (mut zr_r ZSysProcess) alive() bool {
	return zr_r.is_running()
}

pub fn (mut zr_r ZSysProcess) kill() {
	if !zr_r.alive {
		return
	}
	if zr_r.quiet {
		// ended and waited for, as the Zig route's kill does; the exit code stays -1
		$if windows {
			C.TerminateProcess(zr_r.quiet_h, u32(1))
			C.WaitForSingleObject(zr_r.quiet_h, -1) // INFINITE
			C.CloseHandle(zr_r.quiet_h)
			zr_r.quiet_h = unsafe { nil }
		} $else {
			C.kill(i32(zr_r.pid), C.SIGKILL)
			mut zr_st := i32(0)
			C.waitpid(i32(zr_r.pid), &zr_st, 0)
		}
		zr_r.alive = false
		return
	}
	zr_r.p.signal_kill()
	zr_r.alive = false
}

pub fn (mut zr_r ZSysProcess) write(zr_data string) bool {
	// a child without pipes (sys.spawn) has no stdin to write to
	if !zr_r.alive || zr_r.stdin_closed || zr_r.p == nil {
		return false
	}
	zr_r.p.stdin_write(zr_data)
	return true
}

// whatever stdout already holds (a few blocks at most per call), '' when nothing is pending
pub fn (mut zr_r ZSysProcess) read_available() string {
	if zr_r.p == nil {
		return ''
	}
	mut zr_out := ''
	for zr_i := 0; zr_i < 4; zr_i++ {
		zr_c := zr_r.p.stdout_read()
		if zr_c == '' {
			break
		}
		zr_out += zr_c
	}
	return zr_out
}

pub fn (mut zr_r ZSysProcess) read_err_available() string {
	if zr_r.p == nil {
		return ''
	}
	mut zr_out := ''
	for zr_i := 0; zr_i < 4; zr_i++ {
		zr_c := zr_r.p.stderr_read()
		if zr_c == '' {
			break
		}
		zr_out += zr_c
	}
	return zr_out
}

// `p.closeStdin()`: the child reads EOF. V's os.Process has no per-pipe close, so the
// write end is closed here, where the Process keeps it -- the handle in its WProcess on
// Windows, stdio_fd[0] elsewhere -- and the slot is cleared, so the Process's own close
// finds nothing there to close twice. (Until 2026-12-22 the call was accepted, said once
// on stderr and not acted on: a child waiting for EOF never ended.)
pub fn (mut zr_r ZSysProcess) close_stdin() {
	if zr_r.p == nil || zr_r.stdin_closed {
		return
	}
	zr_r.stdin_closed = true
	$if windows {
		mut zr_w := unsafe { &os.WProcess(zr_r.p.wdata) }
		if zr_w != unsafe { nil } && zr_w.child_stdin_write != unsafe { nil } {
			C.CloseHandle(zr_w.child_stdin_write)
			zr_w.child_stdin_write = unsafe { nil }
		}
	} $else {
		if zr_r.p.stdio_fd[0] > 0 {
			os.fd_close(zr_r.p.stdio_fd[0])
			zr_r.p.stdio_fd[0] = -1
		}
	}
}

pub fn (mut zr_r ZSysProcess) exit_code() i64 {
	if zr_r.alive {
		zr_r.is_running()
	}
	return zr_r.exit_code
}

// Dir.walk(root): every file under root, recursively, as root/relative with
// forward slashes (the Zig backend's shape); dotfiles included, as its walker.
// Built as zfile_list_dir builds its list, not through zlist_of: a second
// zlist_of[string] call site here made V 0.5.2 generate that instantiation's
// body converting the items to json2.Any, and every program's string-list
// literal read as garbage (2026-10-15; a generic miscompile, to be reported).
//
// The runtime's own walk since GH-172 (2026-12-26). It was os.walk_ext, which returns
// nothing for a root that is not there and skips a directory it cannot list, both without
// a word: an empty or a short list that reads as complete. This walks as walk_ext did -- each
// directory's names in os.ls's order, its separator rule -- and lists REGULAR FILES ONLY: a
// link, to a file or to a directory, is neither followed nor listed (the Zig route's walker
// keeps entries of kind file; walk_ext listed a link by its name; Dir.list names every
// entry). A listing that cannot be made stops the program:
// the root's as `Dir.walk failed on '<root>': <reason>`, one below it as `Dir.walk failed
// under '<root>': <reason>`, the Zig route's two spellings.
pub fn zdir_walk(zr_root string) &ZList[string] {
	mut zr_out := []string{}
	zr_walk_into(zr_root, zr_root, true, mut zr_out)
	for zr_i in 0 .. zr_out.len {
		zr_out[zr_i] = zr_out[zr_i].replace('\\', '/')
	}
	return &ZList[string]{
		items: zr_out
	}
}

fn zr_walk_into(zr_root string, zr_dir string, zr_top bool, mut zr_out []string) {
	mut zr_names := []string{}
	if zr_top {
		zr_names = zr_list_names('Dir.walk', zr_dir)
	} else {
		zr_names = os.ls(zr_dir) or {
			zbr_panic("Dir.walk failed under '${zr_root}': ${zr_list_reason(zr_dir, err)}")
		}
	}
	zr_sep := if zr_dir.ends_with(os.path_separator) { '' } else { os.path_separator }
	for zr_name in zr_names {
		zr_p := zr_dir + zr_sep + zr_name
		if os.is_link(zr_p) {
			continue
		}
		if os.is_dir(zr_p) {
			zr_walk_into(zr_root, zr_p, false, mut zr_out)
		} else if zr_is_regular(zr_p) {
			zr_out << zr_p
		}
	}
}

// what Dir.walk lists: a regular file (no pipe, socket or device; Windows has only files
// and directories to tell apart here)
fn zr_is_regular(zr_p string) bool {
	$if windows {
		return true
	} $else {
		zr_st := os.lstat(zr_p) or { return false }
		return zr_st.get_filetype() == .regular
	}
}

// GH-172: why a listing could not be made, in the Zig route's words. The route asks the
// file system itself: V's os.ls words the same failure differently on each system. The
// empty path is a directory that is not there (GH-171), and so is a link to nothing.
fn zr_list_reason(zr_path string, zr_err IError) string {
	if zr_path == '' || !os.exists(zr_path) {
		return 'there is no such directory'
	}
	if !os.is_dir(zr_path) {
		return 'it is not a directory'
	}
	// ERROR_ACCESS_DENIED on Windows, EACCES elsewhere
	$if windows {
		if zr_err.code() == 5 {
			return 'access is denied'
		}
	} $else {
		if zr_err.code() == 13 {
			return 'access is denied'
		}
	}
	return zr_err.msg()
}

// The names in a directory, or the program stops: `<call> failed on '<path>': <reason>`.
// Dir.list and File.listDir returned an empty list here until GH-172, which reads as "this
// directory has no entries". A program that expects the directory may be missing asks
// Dir.exists first.
fn zr_list_names(zr_call string, zr_path string) []string {
	return os.ls(zr_path) or {
		zbr_panic("${zr_call} failed on '${zr_path}': ${zr_list_reason(zr_path, err)}")
	}
}

// ── ThreadPool(n): a fixed set of workers and a queue without a bound ──────
// The Zig preamble's _ThreadPool: n workers (one at least) started with the pool and
// never ended, submit queues a task and returns at once, wait returns when nothing is
// queued or running, and the pool takes more work after a wait. A task is a V closure.
// in_flight counts the tasks queued or running under mu; the semaphore carries one
// post a queued task, so a worker that wakes always finds one.
@[heap]
pub struct ZThreadPool {
mut:
	mu        &sync.Mutex     = sync.new_mutex()
	work      &sync.Semaphore = sync.new_semaphore()
	all_done  &sync.Cond      = unsafe { nil }
	queue     []fn ()
	head      int
	in_flight int
}

pub fn zthread_pool_new(zr_n i64) &ZThreadPool {
	mut zr_p := &ZThreadPool{}
	zr_p.all_done = sync.new_cond(zr_p.mu)
	zr_k := if zr_n < 1 { 1 } else { int(zr_n) }
	for _ in 0 .. zr_k {
		spawn zr_pool_worker(mut zr_p)
	}
	return zr_p
}

fn zr_pool_idle() {
}

fn zr_pool_worker(mut zr_p ZThreadPool) {
	for {
		zr_p.work.wait()
		zr_p.mu.lock()
		zr_f := zr_p.queue[zr_p.head]
		zr_p.queue[zr_p.head] = zr_pool_idle // the queue lets go of the closure
		zr_p.head++
		if zr_p.head == zr_p.queue.len {
			zr_p.queue.clear()
			zr_p.head = 0
		}
		zr_p.mu.unlock()
		zr_f()
		zr_p.mu.lock()
		zr_p.in_flight--
		zr_last := zr_p.in_flight == 0
		zr_p.mu.unlock()
		if zr_last {
			zr_p.all_done.broadcast()
		}
	}
}

pub fn (mut zr_p ZThreadPool) submit(zr_f fn ()) {
	zr_p.mu.lock()
	zr_p.queue << zr_f
	zr_p.in_flight++
	zr_p.mu.unlock()
	zr_p.work.post()
}

// a waiter is on the condition's list before it lets go of mu (sync.Cond.wait), and a
// worker counts down under mu, so the last task's broadcast cannot fall between the
// test and the wait
pub fn (mut zr_p ZThreadPool) wait() {
	zr_p.mu.lock()
	for zr_p.in_flight > 0 {
		zr_p.all_done.wait()
	}
	zr_p.mu.unlock()
}

// ── ObjectPool(T)(n): a fixed set of instances, handed out and taken back ─────
// The Zig preamble's _ObjectPool: n instances made with the pool (none for a negative
// n), take gives a free one or nil when all are out, give takes one back and panics
// on an instance that is not out or not this pool's, inUse counts those out. An
// instance is RECYCLED: it keeps the fields it was given back with, and no `cue init`
// is run by the pool on either route. Here a fresh instance is zeroed memory, where
// the Zig route's is unset: a program reads a field only after it has set it.
@[heap]
pub struct ZObjectPool[T] {
mut:
	zr_slots []&T
	zr_out   []bool
}

pub fn zobjpool_new[T](zr_cap i64) &ZObjectPool[T] {
	mut zr_p := &ZObjectPool[T]{}
	for _ in 0 .. zr_cap {
		zr_p.zr_slots << unsafe { &T(vcalloc(sizeof(T))) }
		zr_p.zr_out << false
	}
	return zr_p
}

pub fn (mut zr_p ZObjectPool[T]) take() ?&T {
	for zr_i, zr_o in zr_p.zr_out {
		if !zr_o {
			zr_p.zr_out[zr_i] = true
			return zr_p.zr_slots[zr_i]
		}
	}
	return none
}

pub fn (mut zr_p ZObjectPool[T]) give(zr_x &T) {
	for zr_i, zr_s in zr_p.zr_slots {
		if voidptr(zr_s) == voidptr(zr_x) {
			if !zr_p.zr_out[zr_i] {
				zbr_panic('ObjectPool.give: double release (object was not taken)')
			}
			zr_p.zr_out[zr_i] = false
			return
		}
	}
	zbr_panic('ObjectPool.give: object not owned by this pool')
}

pub fn (zr_p &ZObjectPool[T]) in_use() i64 {
	mut zr_n := i64(0)
	for zr_o in zr_p.zr_out {
		if zr_o {
			zr_n++
		}
	}
	return zr_n
}

// ── Timer: the Zig preamble's TimerHandle (Timer.start(), elapsed ms as f64,
// elapsedMicros, reset) ──────────────────────────────────────────────────────
// The MONOTONIC clock, in nanoseconds, as the Zig preamble's is. It was time.now(),
// the wall clock: on Windows that moves in whole milliseconds (elapsedMicros answered
// a multiple of 1000, and 0 for anything shorter), and a clock set back mid-run would
// have answered a negative time.
pub struct ZTimer {
pub mut:
	started u64
}

pub fn ztimer_start() ZTimer {
	return ZTimer{ started: time.sys_mono_now() }
}

// milliseconds, as the Zig preamble's elapsed()
pub fn (zr_t ZTimer) elapsed() f64 {
	return f64(time.sys_mono_now() - zr_t.started) / 1000000.0
}

pub fn (zr_t ZTimer) elapsed_micros() i64 {
	return i64((time.sys_mono_now() - zr_t.started) / 1000)
}

pub fn (mut zr_t ZTimer) reset() {
	zr_t.started = time.sys_mono_now()
}

// ── Json: Zebra's Json / JsonValue is a SHARED HANDLE, &ZJson (BUG-751) ─────
// A JsonValue is a reference to a node of a tree, like a List since BUG-501:
// every name for a value sees every change made through any of them, and a
// value read out of an object or an array (get, tryObj, j[k], the elements of
// tryList and of a List(JsonValue) conversion) is a handle INTO it. Until
// 2026-11-16 it was x.json2's Any by value here, and `j.put(k, v)` was
// rewritten `j = zjson_put(j, k, v)`: a second name, a parameter and a value
// read out were each a copy. The rules, shared with the Zig route:
//   - put / append of a JsonValue stores a SNAPSHOT (BUG-722): the one copying
//     operation; the List that tryList answers is new, its elements handles
//   - replacing a key keeps the key's position and SWAPS the node: a handle
//     to the old child keeps the old value, detached, a tree of its own
//   - put on anything but an object, append on anything but an array, stops
//     the program naming what it was called on (BUG-722)
//   - no tree is deeper than 256 levels, the limit Json.parse holds to
//     (BUG-734): a put / append is refused when the receiver's level, counted
//     from the ROOT of its tree through the parent pointers, plus the depth of
//     the value stored, passes it. A detached handle counts from 1 again.
// The containers are this file's -- V's map keeps insertion order and a
// replaced key's position -- and so are the parser and a number's text
// (below); a string's JSON text is still x.json2's encoder.
//
// BUG-734: Json.parse answers nil past 256 levels of nesting, on both routes
// (Sean, 2026-11-15). Each `[` or `{` outside a string opens a level; a
// top-level scalar is level 0; 256 parse, 257 is nil. A scan of the text
// before the parser sees it, so the parser's own recursion is never deeper
// than that. (The Zig route had the same scan until GH-112 and now refuses
// the 257th level inside its parser; this route still scans.)
pub const zjson_max_depth = 256
pub const zjson_too_deep_msg = 'Json: put/append would nest a value deeper than 256 levels, the limit Json.parse holds to -- store a shallower value, or its text with stringify()'

pub const zjk_array = u8(1)
pub const zjk_object = u8(2)
// the scalars. A number is one of three, as the Zig route's std.json has it:
// an INTEGER when its text has no `.`, `e` or `E`, is not `-0`, and fits an
// i64 -- kept exactly (x.json2 read every number as an f64, so an id past
// 2^53 came back changed: 9223372036854775807 read 9223372036854776000 and
// was no int at all); a FLOAT otherwise, when it is finite; and the TEXT
// itself when it is neither (an integer past i64, an exponent past f64),
// written back as it was read.
pub const zjk_null = u8(3)
pub const zjk_bool = u8(4)
pub const zjk_int = u8(5)
pub const zjk_float = u8(6)
pub const zjk_numtext = u8(7)
pub const zjk_string = u8(8)

@[heap]
pub struct ZJson {
pub mut:
	kind   u8 = zjk_null
	b      bool
	i      i64
	f      f64
	s      string // a string's value, or a zjk_numtext number's own text
	obj    map[string]&ZJson
	arr    []&ZJson
	parent &ZJson = unsafe { nil } // the container this node is stored in; nil for a root and for a detached node
}

pub fn zjson_too_deep(zr_s string) bool {
	mut zr_depth := 0
	mut zr_in_str := false
	mut zr_i := 0
	for zr_i < zr_s.len {
		zr_c := zr_s[zr_i]
		if zr_in_str {
			if zr_c == `\\` {
				zr_i += 2 // the escaped byte, whatever it is
				continue
			}
			if zr_c == `"` {
				zr_in_str = false
			}
		} else if zr_c == `"` {
			zr_in_str = true
		} else if zr_c == `[` || zr_c == `{` {
			zr_depth++
			if zr_depth > zjson_max_depth {
				return true
			}
		} else if zr_c == `]` || zr_c == `}` {
			zr_depth--
		}
		zr_i++
	}
	return false
}

// The parser: RFC 8259 as the Zig route's std.json reads it, straight into
// nodes. nil for anything else -- a leading zero, a `+`, `1.`, a trailing
// comma, a bare or single-quoted key, text after the value, a raw control
// character or a lone surrogate in a string, and a DUPLICATE KEY (x.json2
// kept the last one; the Zig route refuses the text).
struct ZJsonParser {
mut:
	s string
	i int
}

pub fn zjson_parse(zr_s string) ?&ZJson {
	if zjson_too_deep(zr_s) {
		return none
	}
	mut zr_p := ZJsonParser{
		s: zr_s
	}
	zr_v := zr_p.value(unsafe { nil }) or { return none }
	zr_p.ws()
	if zr_p.i != zr_s.len {
		return none
	}
	return zr_v
}

fn (mut zr_p ZJsonParser) ws() {
	for zr_p.i < zr_p.s.len {
		zr_c := zr_p.s[zr_p.i]
		if zr_c == ` ` || zr_c == `\t` || zr_c == `\n` || zr_c == `\r` {
			zr_p.i++
		} else {
			break
		}
	}
}

fn (zr_p &ZJsonParser) at(zr_c u8) bool {
	return zr_p.i < zr_p.s.len && zr_p.s[zr_p.i] == zr_c
}

fn (mut zr_p ZJsonParser) word(zr_w string) bool {
	if zr_p.i + zr_w.len <= zr_p.s.len && zr_p.s[zr_p.i..zr_p.i + zr_w.len] == zr_w {
		zr_p.i += zr_w.len
		return true
	}
	return false
}

fn (mut zr_p ZJsonParser) value(zr_parent &ZJson) ?&ZJson {
	zr_p.ws()
	if zr_p.i >= zr_p.s.len {
		return none
	}
	zr_c := zr_p.s[zr_p.i]
	if zr_c == `{` {
		zr_p.i++
		mut zr_n := &ZJson{
			kind:   zjk_object
			parent: zr_parent
		}
		zr_p.ws()
		if zr_p.at(`}`) {
			zr_p.i++
			return zr_n
		}
		for zr_p.i < zr_p.s.len {
			zr_p.ws()
			if !zr_p.at(`"`) {
				return none
			}
			zr_k := zr_p.text() or { return none }
			if zr_k in zr_n.obj {
				return none // a duplicate key
			}
			zr_p.ws()
			if !zr_p.at(`:`) {
				return none
			}
			zr_p.i++
			zr_v := zr_p.value(zr_n) or { return none }
			zr_n.obj[zr_k] = zr_v
			zr_p.ws()
			if zr_p.at(`,`) {
				zr_p.i++
				continue
			}
			if zr_p.at(`}`) {
				zr_p.i++
				return zr_n
			}
			return none
		}
		return none
	}
	if zr_c == `[` {
		zr_p.i++
		mut zr_n := &ZJson{
			kind:   zjk_array
			parent: zr_parent
		}
		zr_p.ws()
		if zr_p.at(`]`) {
			zr_p.i++
			return zr_n
		}
		for zr_p.i < zr_p.s.len {
			zr_v := zr_p.value(zr_n) or { return none }
			zr_n.arr << zr_v
			zr_p.ws()
			if zr_p.at(`,`) {
				zr_p.i++
				continue
			}
			if zr_p.at(`]`) {
				zr_p.i++
				return zr_n
			}
			return none
		}
		return none
	}
	if zr_c == `"` {
		zr_txt := zr_p.text() or { return none }
		return &ZJson{
			kind:   zjk_string
			s:      zr_txt
			parent: zr_parent
		}
	}
	if zr_p.word('true') {
		return &ZJson{
			kind:   zjk_bool
			b:      true
			parent: zr_parent
		}
	}
	if zr_p.word('false') {
		return &ZJson{
			kind:   zjk_bool
			parent: zr_parent
		}
	}
	if zr_p.word('null') {
		return &ZJson{
			kind:   zjk_null
			parent: zr_parent
		}
	}
	zr_t := zr_p.number() or { return none }
	return zjson_number(zr_t, zr_parent)
}

// a string, the parser standing on its opening quote: the text between the
// quotes with its escapes read (a `😀` pair as one character)
fn (mut zr_p ZJsonParser) text() ?string {
	zr_p.i++
	mut zr_b := []u8{}
	for zr_p.i < zr_p.s.len {
		zr_c := zr_p.s[zr_p.i]
		if zr_c == `"` {
			zr_p.i++
			return zr_b.bytestr()
		}
		if zr_c < 0x20 {
			return none
		}
		if zr_c != `\\` {
			zr_b << zr_c
			zr_p.i++
			continue
		}
		if zr_p.i + 1 >= zr_p.s.len {
			return none
		}
		zr_e := zr_p.s[zr_p.i + 1]
		zr_p.i += 2
		match zr_e {
			`"` {
				zr_b << u8(`"`)
			}
			`\\` {
				zr_b << u8(`\\`)
			}
			`/` {
				zr_b << u8(`/`)
			}
			`b` {
				zr_b << u8(8)
			}
			`f` {
				zr_b << u8(12)
			}
			`n` {
				zr_b << u8(`\n`)
			}
			`r` {
				zr_b << u8(`\r`)
			}
			`t` {
				zr_b << u8(`\t`)
			}
			`u` {
				mut zr_cp := zr_p.hex4() or { return none }
				if zr_cp >= 0xD800 && zr_cp <= 0xDBFF {
					if zr_p.i + 1 >= zr_p.s.len || zr_p.s[zr_p.i] != `\\` || zr_p.s[zr_p.i + 1] != `u` {
						return none
					}
					zr_p.i += 2
					zr_lo := zr_p.hex4() or { return none }
					if zr_lo < 0xDC00 || zr_lo > 0xDFFF {
						return none
					}
					zr_cp = u32(0x10000) + ((zr_cp - u32(0xD800)) << 10) + (zr_lo - u32(0xDC00))
				} else if zr_cp >= 0xDC00 && zr_cp <= 0xDFFF {
					return none
				}
				if zr_cp == 0 {
					zr_b << u8(0)
				} else {
					zr_b << utf32_to_str(zr_cp).bytes()
				}
			}
			else {
				return none
			}
		}
	}
	return none
}

fn (mut zr_p ZJsonParser) hex4() ?u32 {
	if zr_p.i + 4 > zr_p.s.len {
		return none
	}
	mut zr_v := u32(0)
	for zr_k in 0 .. 4 {
		zr_c := zr_p.s[zr_p.i + zr_k]
		mut zr_d := u32(0)
		if zr_c >= `0` && zr_c <= `9` {
			zr_d = u32(zr_c - `0`)
		} else if zr_c >= `a` && zr_c <= `f` {
			zr_d = u32(zr_c - `a`) + 10
		} else if zr_c >= `A` && zr_c <= `F` {
			zr_d = u32(zr_c - `A`) + 10
		} else {
			return none
		}
		zr_v = zr_v * 16 + zr_d
	}
	zr_p.i += 4
	return zr_v
}

// a number's own text: -? (0 | [1-9][0-9]*) (.[0-9]+)? ([eE][+-]?[0-9]+)?
fn (mut zr_p ZJsonParser) number() ?string {
	zr_start := zr_p.i
	if zr_p.at(`-`) {
		zr_p.i++
	}
	if zr_p.at(`0`) {
		zr_p.i++
	} else if zr_p.digits() == 0 {
		return none
	}
	if zr_p.at(`.`) {
		zr_p.i++
		if zr_p.digits() == 0 {
			return none
		}
	}
	if zr_p.at(`e`) || zr_p.at(`E`) {
		zr_p.i++
		if zr_p.at(`+`) || zr_p.at(`-`) {
			zr_p.i++
		}
		if zr_p.digits() == 0 {
			return none
		}
	}
	return zr_p.s[zr_start..zr_p.i]
}

fn (mut zr_p ZJsonParser) digits() int {
	mut zr_n := 0
	for zr_p.i < zr_p.s.len && zr_p.s[zr_p.i] >= `0` && zr_p.s[zr_p.i] <= `9` {
		zr_p.i++
		zr_n++
	}
	return zr_n
}

// a number's node by the Zig route's rule (std.json's parseFromNumberSlice)
fn zjson_number(zr_t string, zr_parent &ZJson) &ZJson {
	zr_intlike := !zr_t.contains('.') && !zr_t.contains('e') && !zr_t.contains('E') && zr_t != '-0'
	if zr_intlike {
		if zr_v := zjson_text_i64(zr_t) {
			return &ZJson{
				kind:   zjk_int
				i:      zr_v
				parent: zr_parent
			}
		}
	} else {
		zr_f := zr_t.f64()
		if !math.is_inf(zr_f, 0) && !math.is_nan(zr_f) {
			return &ZJson{
				kind:   zjk_float
				f:      zr_f
				parent: zr_parent
			}
		}
	}
	return &ZJson{
		kind:   zjk_numtext
		s:      zr_t.clone()
		parent: zr_parent
	}
}

// decimal digits with an optional `-` as an i64, none when it does not fit
fn zjson_text_i64(zr_t string) ?i64 {
	zr_neg := zr_t.len > 0 && zr_t[0] == `-`
	zr_d := if zr_neg { zr_t[1..] } else { zr_t }
	if zr_d.len == 0 || zr_d.len > 19 {
		return none
	}
	mut zr_u := u64(0)
	for zr_c in zr_d {
		zr_u = zr_u * 10 + u64(zr_c - `0`)
	}
	if zr_neg {
		if zr_u > u64(9223372036854775808) {
			return none
		}
		if zr_u == u64(9223372036854775808) {
			return i64(-9223372036854775807) - 1
		}
		return -i64(zr_u)
	}
	if zr_u > u64(9223372036854775807) {
		return none
	}
	return i64(zr_u)
}

pub fn zjson_object() &ZJson {
	return &ZJson{
		kind: zjk_object
	}
}

pub fn zjson_array() &ZJson {
	return &ZJson{
		kind: zjk_array
	}
}

// the zero value of a JsonValue field or local: JSON null
pub fn zjson_null() &ZJson {
	return &ZJson{
		kind: zjk_null
	}
}

// A string the tree keeps is the tree's own. A string built inside an
// `allocate` block is the block's (zr_s records it) and is freed at the
// block's end, while a value stored into a tree made outside the block
// outlives it: the bytes are copied, unrecorded, so no block ever frees
// them. A literal's bytes are static and kept as they are.
fn zjson_own(zr_x string) string {
	if zr_x.is_lit != 0 {
		return zr_x
	}
	return zr_x.clone()
}

// the member itself: a handle into the object
pub fn zjson_get(zr_j &ZJson, zr_k string) ?&ZJson {
	if zr_j.kind == zjk_object {
		return zr_j.obj[zr_k] or { return none }
	}
	return none
}

pub fn zjson_has(zr_j &ZJson, zr_k string) bool {
	return zr_j.kind == zjk_object && zr_k in zr_j.obj
}

pub fn zjson_try_str(zr_j &ZJson) ?string {
	if zr_j.kind == zjk_string {
		return zr_j.s
	}
	return none
}

// an integer, or a float that is a whole number (the Zig backend's
// _json_as_int is null for 1.6); never a number kept as its text
pub fn zjson_try_int(zr_j &ZJson) ?i64 {
	if zr_j.kind == zjk_int {
		return zr_j.i
	}
	if zr_j.kind == zjk_float {
		zr_f := zr_j.f
		if math.floor(zr_f) == zr_f && zr_f >= -9.2233720368547758e18 && zr_f < 9.2233720368547758e18 {
			return i64(zr_f)
		}
	}
	return none
}

pub fn zjson_try_float(zr_j &ZJson) ?f64 {
	if zr_j.kind == zjk_float {
		return zr_j.f
	}
	if zr_j.kind == zjk_int {
		return f64(zr_j.i)
	}
	if zr_j.kind == zjk_numtext {
		return zr_j.s.f64()
	}
	return none
}

pub fn zjson_try_bool(zr_j &ZJson) ?bool {
	if zr_j.kind == zjk_bool {
		return zr_j.b
	}
	return none
}

// the object itself (a handle), when it is one
pub fn zjson_try_obj(zr_j &ZJson) ?&ZJson {
	if zr_j.kind == zjk_object {
		return zr_j
	}
	return none
}

// a NEW List whose elements are the array's own nodes (handles): adding to
// the List does not change the array, a put through an element does
pub fn zjson_try_list(zr_j &ZJson) ?&ZList[&ZJson] {
	if zr_j.kind == zjk_array {
		return zlist_of[&ZJson](zr_j.arr.clone())
	}
	return none
}

// `v.tryX(key)`: the member as X when v is an object with the key, else none
// (Zebra's _json_try_X beside the bare _json_self_X)
pub fn zjson_tryk_str(zr_j &ZJson, zr_k string) ?string {
	zr_m := zjson_get(zr_j, zr_k) or { return none }
	return zjson_try_str(zr_m)
}

pub fn zjson_tryk_int(zr_j &ZJson, zr_k string) ?i64 {
	zr_m := zjson_get(zr_j, zr_k) or { return none }
	return zjson_try_int(zr_m)
}

pub fn zjson_tryk_float(zr_j &ZJson, zr_k string) ?f64 {
	zr_m := zjson_get(zr_j, zr_k) or { return none }
	return zjson_try_float(zr_m)
}

pub fn zjson_tryk_bool(zr_j &ZJson, zr_k string) ?bool {
	zr_m := zjson_get(zr_j, zr_k) or { return none }
	return zjson_try_bool(zr_m)
}

pub fn zjson_tryk_obj(zr_j &ZJson, zr_k string) ?&ZJson {
	zr_m := zjson_get(zr_j, zr_k) or { return none }
	return zjson_try_obj(zr_m)
}

pub fn zjson_tryk_list(zr_j &ZJson, zr_k string) ?&ZList[&ZJson] {
	zr_m := zjson_get(zr_j, zr_k) or { return none }
	return zjson_try_list(zr_m)
}

// GH-220: the words of a required read that fails are the Zig route's (_json_idx and its
// helpers in the preamble). A program reads them through e.message, and they are the
// line an uncaught error prints.
// (the kind, as a message names it, is zjson_kind_name, below)
// what was there, for a read of the wrong kind: a scalar's value (a long string is
// cut at 40 bytes), a container's kind
fn zjson_found(zr_j &ZJson) string {
	match zr_j.kind {
		zjk_null {
			return 'null'
		}
		zjk_bool {
			return if zr_j.b { 'bool true' } else { 'bool false' }
		}
		zjk_int {
			return 'number ' + zr_j.i.str()
		}
		zjk_float {
			return 'number ' + zjson_float_text(zr_j.f)
		}
		zjk_numtext {
			return 'number ' + zr_j.s
		}
		zjk_string {
			if zr_j.s.len <= 40 {
				return 'string "' + zr_j.s + '"'
			}
			return 'string "' + zr_j.s[..40] + '..."'
		}
		zjk_array {
			return 'an array'
		}
		else {
			return 'an object'
		}
	}
}

// the keys an object does have (the first 8), for a key that is not there
fn zjson_key_list(zr_j &ZJson) string {
	if zr_j.obj.len == 0 {
		return ' (the object is empty)'
	}
	mut zr_t := ' (keys: '
	mut zr_n := 0
	for zr_k, _ in zr_j.obj {
		if zr_n == 8 {
			zr_t += ', ...'
			break
		}
		if zr_n > 0 {
			zr_t += ', '
		}
		zr_t += zr_k
		zr_n++
	}
	return zr_t + ')'
}

// `j[key]?`: the member (a handle), or an error (Zebra's _json_idx)
pub fn zjson_idx(zr_j &ZJson, zr_k string) !&ZJson {
	if zr_j.kind == zjk_object {
		return zr_j.obj[zr_k] or {
			return error("JSON key '" + zr_k + "' not found" + zjson_key_list(zr_j))
		}
	}
	return error("JSON key '" + zr_k + "': the value is " + zjson_kind_name(zr_j) + ', not an object')
}

// `arr[i]?`: the element (a handle), or an error
pub fn zjson_idx_at(zr_j &ZJson, zr_i i64) !&ZJson {
	if zr_j.kind == zjk_array {
		if zr_i < 0 || zr_i >= zr_j.arr.len {
			return error('JSON index ${zr_i} out of range (the array has ${zr_j.arr.len} element(s))')
		}
		return zr_j.arr[int(zr_i)]
	}
	return error('JSON index ${zr_i}: the value is ' + zjson_kind_name(zr_j) + ', not an array')
}

// A read BY the slot's type (`var n: int = j["k"]?`, `var s: str = elem?`): the value when
// it is of that kind (the try conversions' own rules), else an error that names the place
// and what was found. Until GH-220 the value was converted without a check: an int slot
// took 0 from a string, a str slot "1" from a number, a float slot 1.0 from true.
fn zjson_mismatch(zr_where string, zr_want string, zr_j &ZJson) IError {
	return error('JSON ' + zr_where + ': expected ' + zr_want + ', found ' + zjson_found(zr_j))
}

pub fn zjson_idx_int(zr_j &ZJson, zr_k string) !i64 {
	zr_it := zjson_idx(zr_j, zr_k)!
	if zr_v := zjson_try_int(zr_it) {
		return zr_v
	}
	return zjson_mismatch("key '" + zr_k + "'", 'int', zr_it)
}

pub fn zjson_idx_at_int(zr_j &ZJson, zr_i i64) !i64 {
	zr_it := zjson_idx_at(zr_j, zr_i)!
	if zr_v := zjson_try_int(zr_it) {
		return zr_v
	}
	return zjson_mismatch('index ${zr_i}', 'int', zr_it)
}

pub fn zjson_conv_int(zr_j &ZJson) !i64 {
	if zr_v := zjson_try_int(zr_j) {
		return zr_v
	}
	return zjson_mismatch('value', 'int', zr_j)
}

pub fn zjson_idx_float(zr_j &ZJson, zr_k string) !f64 {
	zr_it := zjson_idx(zr_j, zr_k)!
	if zr_v := zjson_try_float(zr_it) {
		return zr_v
	}
	return zjson_mismatch("key '" + zr_k + "'", 'float', zr_it)
}

pub fn zjson_idx_at_float(zr_j &ZJson, zr_i i64) !f64 {
	zr_it := zjson_idx_at(zr_j, zr_i)!
	if zr_v := zjson_try_float(zr_it) {
		return zr_v
	}
	return zjson_mismatch('index ${zr_i}', 'float', zr_it)
}

pub fn zjson_conv_float(zr_j &ZJson) !f64 {
	if zr_v := zjson_try_float(zr_j) {
		return zr_v
	}
	return zjson_mismatch('value', 'float', zr_j)
}

pub fn zjson_idx_str(zr_j &ZJson, zr_k string) !string {
	zr_it := zjson_idx(zr_j, zr_k)!
	if zr_v := zjson_try_str(zr_it) {
		return zr_v
	}
	return zjson_mismatch("key '" + zr_k + "'", 'str', zr_it)
}

pub fn zjson_idx_at_str(zr_j &ZJson, zr_i i64) !string {
	zr_it := zjson_idx_at(zr_j, zr_i)!
	if zr_v := zjson_try_str(zr_it) {
		return zr_v
	}
	return zjson_mismatch('index ${zr_i}', 'str', zr_it)
}

pub fn zjson_conv_str(zr_j &ZJson) !string {
	if zr_v := zjson_try_str(zr_j) {
		return zr_v
	}
	return zjson_mismatch('value', 'str', zr_j)
}

pub fn zjson_idx_bool(zr_j &ZJson, zr_k string) !bool {
	zr_it := zjson_idx(zr_j, zr_k)!
	if zr_v := zjson_try_bool(zr_it) {
		return zr_v
	}
	return zjson_mismatch("key '" + zr_k + "'", 'bool', zr_it)
}

pub fn zjson_idx_at_bool(zr_j &ZJson, zr_i i64) !bool {
	zr_it := zjson_idx_at(zr_j, zr_i)!
	if zr_v := zjson_try_bool(zr_it) {
		return zr_v
	}
	return zjson_mismatch('index ${zr_i}', 'bool', zr_it)
}

pub fn zjson_conv_bool(zr_j &ZJson) !bool {
	if zr_v := zjson_try_bool(zr_j) {
		return zr_v
	}
	return zjson_mismatch('value', 'bool', zr_j)
}

pub fn zjson_idx_list(zr_j &ZJson, zr_k string) !&ZList[&ZJson] {
	zr_it := zjson_idx(zr_j, zr_k)!
	if zr_v := zjson_try_list(zr_it) {
		return zr_v
	}
	return zjson_mismatch("key '" + zr_k + "'", 'a list (JSON array)', zr_it)
}

pub fn zjson_idx_at_list(zr_j &ZJson, zr_i i64) !&ZList[&ZJson] {
	zr_it := zjson_idx_at(zr_j, zr_i)!
	if zr_v := zjson_try_list(zr_it) {
		return zr_v
	}
	return zjson_mismatch('index ${zr_i}', 'a list (JSON array)', zr_it)
}

pub fn zjson_conv_list(zr_j &ZJson) !&ZList[&ZJson] {
	if zr_v := zjson_try_list(zr_j) {
		return zr_v
	}
	return zjson_mismatch('value', 'a list (JSON array)', zr_j)
}

// a float as JSON writes it on the Zig route: plain decimal digits, the
// shortest that read back the same, no exponent and no `.0` on a whole
// number (1e21 is 1000000000000000000000, 1e-7 is 0.0000001, 1.0 is 1) --
// the text print gives a float, less its `.0`
fn zjson_float_text(zr_f f64) string {
	zr_t := zshow_f(zr_f)
	if zr_t.ends_with('.0') {
		return zr_t[..zr_t.len - 2]
	}
	return zr_t
}

// the value as JSON text: compact, an object's members in the order they
// were first stored
pub fn zjson_stringify(zr_j &ZJson) string {
	match zr_j.kind {
		zjk_object {
			mut zr_parts := []string{cap: zr_j.obj.len}
			for zr_k, zr_v in zr_j.obj {
				zr_parts << json2.Any(zr_k).json_str() + ':' + zjson_stringify(zr_v)
			}
			return '{' + zr_parts.join(',') + '}'
		}
		zjk_array {
			mut zr_parts := []string{cap: zr_j.arr.len}
			for zr_v in zr_j.arr {
				zr_parts << zjson_stringify(zr_v)
			}
			return '[' + zr_parts.join(',') + ']'
		}
		zjk_string {
			return json2.Any(zr_j.s).json_str()
		}
		zjk_int {
			return zr_j.i.str()
		}
		zjk_float {
			return zjson_float_text(zr_j.f)
		}
		zjk_numtext {
			return zr_j.s
		}
		zjk_bool {
			return if zr_j.b { 'true' } else { 'false' }
		}
		else {
			return 'null'
		}
	}
}

// a Json value received as a str: the string itself, else its JSON text
pub fn zjson_str(zr_j &ZJson) string {
	if zr_j.kind == zjk_string {
		return zr_j.s
	}
	return zjson_stringify(zr_j)
}

// a Json value received as an int, a float or a bool (`var n: int = j["k"]?`):
// a number as itself, a string read as one, a container 0 / false
pub fn zjson_as_int(zr_j &ZJson) i64 {
	match zr_j.kind {
		zjk_int { return zr_j.i }
		zjk_float { return i64(zr_j.f) }
		zjk_numtext, zjk_string { return zr_j.s.i64() }
		zjk_bool { return if zr_j.b { i64(1) } else { i64(0) } }
		else { return 0 }
	}
}

pub fn zjson_as_float(zr_j &ZJson) f64 {
	match zr_j.kind {
		zjk_int { return f64(zr_j.i) }
		zjk_float { return zr_j.f }
		zjk_numtext, zjk_string { return zr_j.s.f64() }
		zjk_bool { return if zr_j.b { f64(1) } else { f64(0) } }
		else { return 0 }
	}
}

pub fn zjson_as_bool(zr_j &ZJson) bool {
	match zr_j.kind {
		zjk_bool { return zr_j.b }
		zjk_int { return zr_j.i != 0 }
		zjk_float { return zr_j.f != 0 }
		zjk_string { return zr_j.s.bool() }
		else { return false }
	}
}

// a Json array as a List(JsonValue), and `for x in j`: a new List of the
// array's own nodes (none for anything else)
pub fn zjson_list(zr_j &ZJson) &ZList[&ZJson] {
	if zr_j.kind == zjk_array {
		return zlist_of[&ZJson](zr_j.arr.clone())
	}
	return new_zlist[&ZJson]()
}

pub fn zjson_keys(zr_j &ZJson) &ZList[string] {
	if zr_j.kind == zjk_object {
		return zlist_of[string](zr_j.obj.keys())
	}
	return new_zlist[string]()
}

pub fn zjson_values(zr_j &ZJson) &ZList[&ZJson] {
	if zr_j.kind == zjk_object {
		return zlist_of[&ZJson](zr_j.obj.values())
	}
	return new_zlist[&ZJson]()
}

pub fn zjson_is_null(zr_j &ZJson) bool {
	return zr_j.kind == zjk_null
}

pub fn zjson_is_object(zr_j &ZJson) bool {
	return zr_j.kind == zjk_object
}

pub fn zjson_is_array(zr_j &ZJson) bool {
	return zr_j.kind == zjk_array
}

// Json.parseStrict on a @reflectable class (the Zig preamble's _json_only_keys and
// _json_field_is): the object has only these keys ...
pub fn zjson_only_keys(zr_j &ZJson, zr_names []string) bool {
	if zr_j.kind != zjk_object {
		return false
	}
	for zr_k, _ in zr_j.obj {
		if zr_k !in zr_names {
			return false
		}
	}
	return true
}

// ... and each field is present with its kind: 'int' an integer, 'float' a float or an
// integer, 'bool' a bool, 'str' a string. A number kept as its text is none of them.
pub fn zjson_field_is(zr_j &ZJson, zr_k string, zr_kind string) bool {
	if zr_j.kind != zjk_object {
		return false
	}
	zr_x := zr_j.obj[zr_k] or { return false }
	return match zr_x.kind {
		zjk_int { zr_kind == 'int' || zr_kind == 'float' }
		zjk_float { zr_kind == 'float' }
		zjk_bool { zr_kind == 'bool' }
		zjk_string { zr_kind == 'str' }
		else { false }
	}
}

// what a refused put / append names (the Zig route's _json_kind)
fn zjson_kind_name(zr_j &ZJson) string {
	match zr_j.kind {
		zjk_object { return 'an object' }
		zjk_array { return 'an array' }
		zjk_string { return 'string' }
		zjk_bool { return 'bool' }
		zjk_null { return 'null' }
		else { return 'number' }
	}
}

// the node's level in its tree: 1 for a root (and for a detached node),
// one more for each container above it
fn zjson_level(zr_j &ZJson) int {
	mut zr_n := 1
	unsafe {
		mut zr_p := zr_j.parent
		for !isnil(zr_p) {
			zr_n++
			zr_p = zr_p.parent
		}
	}
	return zr_n
}

// a scalar 0, a container one more than its deepest child
fn zjson_depth(zr_j &ZJson) int {
	if zr_j.kind != zjk_object && zr_j.kind != zjk_array {
		return 0
	}
	mut zr_d := 0
	for _, zr_v in zr_j.obj {
		zr_c := zjson_depth(zr_v)
		if zr_c > zr_d {
			zr_d = zr_c
		}
	}
	for zr_v in zr_j.arr {
		zr_c := zjson_depth(zr_v)
		if zr_c > zr_d {
			zr_d = zr_c
		}
	}
	return zr_d + 1
}

// the snapshot a put / append stores: a tree of its own under `zr_parent`
fn zjson_copy(zr_j &ZJson, zr_parent &ZJson) &ZJson {
	mut zr_n := &ZJson{
		kind:   zr_j.kind
		b:      zr_j.b
		i:      zr_j.i
		f:      zr_j.f
		s:      zr_j.s
		parent: zr_parent
	}
	for zr_k, zr_v in zr_j.obj {
		zr_n.obj[zr_k] = zjson_copy(zr_v, zr_n)
	}
	for zr_v in zr_j.arr {
		zr_n.arr << zjson_copy(zr_v, zr_n)
	}
	return zr_n
}

fn zjson_want_object(zr_j &ZJson) {
	if zr_j.kind != zjk_object {
		zbr_panic('Json: put on ' + zjson_kind_name(zr_j) + ' -- put sets a member of an object; an array takes append(v)')
	}
}

fn zjson_want_array(zr_j &ZJson) {
	if zr_j.kind != zjk_array {
		zbr_panic('Json: append on ' + zjson_kind_name(zr_j) + ' -- append adds an element to an array; an object takes put(k, v)')
	}
}

// the member set: a replaced key keeps its position (V's map) and the node
// it held is detached -- a handle to it keeps the old value, a root now
fn zjson_set(zr_j &ZJson, zr_k string, zr_c &ZJson) {
	mut zr_w := unsafe { zr_j }
	if zr_k in zr_w.obj {
		mut zr_old := zr_w.obj[zr_k] or { nil }
		if !isnil(zr_old) {
			zr_old.parent = unsafe { nil }
		}
	}
	zr_w.obj[zjson_own(zr_k)] = zr_c
}

fn zjson_push(zr_j &ZJson, zr_c &ZJson) {
	mut zr_w := unsafe { zr_j }
	zr_w.arr << zr_c
}

// put / append of a JsonValue: a SNAPSHOT (BUG-722), taken before it is
// stored, so a value put into itself, or a root put under its own child,
// stores what it held before the call
pub fn zjson_put(zr_j &ZJson, zr_k string, zr_v &ZJson) {
	zjson_want_object(zr_j)
	if zjson_level(zr_j) + zjson_depth(zr_v) > zjson_max_depth {
		zbr_panic(zjson_too_deep_msg)
	}
	zjson_set(zr_j, zr_k, zjson_copy(zr_v, zr_j))
}

pub fn zjson_put_str(zr_j &ZJson, zr_k string, zr_v string) {
	zjson_want_object(zr_j)
	zjson_set(zr_j, zr_k, &ZJson{
		kind:   zjk_string
		s:      zjson_own(zr_v)
		parent: zr_j
	})
}

pub fn zjson_put_int(zr_j &ZJson, zr_k string, zr_v i64) {
	zjson_want_object(zr_j)
	zjson_set(zr_j, zr_k, &ZJson{
		kind:   zjk_int
		i:      zr_v
		parent: zr_j
	})
}

pub fn zjson_put_float(zr_j &ZJson, zr_k string, zr_v f64) {
	zjson_want_object(zr_j)
	zjson_set(zr_j, zr_k, &ZJson{
		kind:   zjk_float
		f:      zr_v
		parent: zr_j
	})
}

pub fn zjson_put_bool(zr_j &ZJson, zr_k string, zr_v bool) {
	zjson_want_object(zr_j)
	zjson_set(zr_j, zr_k, &ZJson{
		kind:   zjk_bool
		b:      zr_v
		parent: zr_j
	})
}

pub fn zjson_append(zr_j &ZJson, zr_v &ZJson) {
	zjson_want_array(zr_j)
	if zjson_level(zr_j) + zjson_depth(zr_v) > zjson_max_depth {
		zbr_panic(zjson_too_deep_msg)
	}
	zjson_push(zr_j, zjson_copy(zr_v, zr_j))
}

pub fn zjson_append_str(zr_j &ZJson, zr_v string) {
	zjson_want_array(zr_j)
	zjson_push(zr_j, &ZJson{
		kind:   zjk_string
		s:      zjson_own(zr_v)
		parent: zr_j
	})
}

pub fn zjson_append_int(zr_j &ZJson, zr_v i64) {
	zjson_want_array(zr_j)
	zjson_push(zr_j, &ZJson{
		kind:   zjk_int
		i:      zr_v
		parent: zr_j
	})
}

pub fn zjson_append_float(zr_j &ZJson, zr_v f64) {
	zjson_want_array(zr_j)
	zjson_push(zr_j, &ZJson{
		kind:   zjk_float
		f:      zr_v
		parent: zr_j
	})
}

pub fn zjson_append_bool(zr_j &ZJson, zr_v bool) {
	zjson_want_array(zr_j)
	zjson_push(zr_j, &ZJson{
		kind:   zjk_bool
		b:      zr_v
		parent: zr_j
	})
}

// ── Random: a seeded generator (xoshiro256++, seeded by splitmix64 as Zig's
// DefaultPrng is; the range reduction is not Zig's, so a sequence here is
// not the Zig backend's -- a known divergence, said in the note) ─────────
@[heap]
pub struct ZRandom {
pub mut:
	s [4]u64
}

pub fn zrandom_new(zr_seed i64) &ZRandom {
	mut zr_r := &ZRandom{}
	mut zr_x := u64(zr_seed)
	for zr_i in 0 .. 4 {
		zr_x += u64(0x9E3779B97F4A7C15)
		mut zr_z := zr_x
		zr_z = (zr_z ^ (zr_z >> 30)) * u64(0xBF58476D1CE4E5B9)
		zr_z = (zr_z ^ (zr_z >> 27)) * u64(0x94D049BB133111EB)
		zr_r.s[zr_i] = zr_z ^ (zr_z >> 31)
	}
	return zr_r
}

fn zrotl(zr_x u64, zr_k int) u64 {
	return (zr_x << zr_k) | (zr_x >> (64 - zr_k))
}

pub fn (mut zr_r ZRandom) next_u64() u64 {
	zr_result := zrotl(zr_r.s[0] + zr_r.s[3], 23) + zr_r.s[0]
	zr_t := zr_r.s[1] << 17
	zr_r.s[2] ^= zr_r.s[0]
	zr_r.s[3] ^= zr_r.s[1]
	zr_r.s[1] ^= zr_r.s[2]
	zr_r.s[0] ^= zr_r.s[3]
	zr_r.s[2] ^= zr_t
	zr_r.s[3] = zrotl(zr_r.s[3], 45)
	return zr_result
}

// a 64 x 64 -> 128 product as (high, low): V has no u128
fn zmul_wide(zr_a u64, zr_b u64) (u64, u64) {
	zr_a_lo := zr_a & 0xFFFFFFFF
	zr_a_hi := zr_a >> 32
	zr_b_lo := zr_b & 0xFFFFFFFF
	zr_b_hi := zr_b >> 32
	zr_p0 := zr_a_lo * zr_b_lo
	zr_p1 := zr_a_lo * zr_b_hi
	zr_p2 := zr_a_hi * zr_b_lo
	zr_p3 := zr_a_hi * zr_b_hi
	zr_mid := (zr_p0 >> 32) + (zr_p1 & 0xFFFFFFFF) + (zr_p2 & 0xFFFFFFFF)
	zr_lo := (zr_p0 & 0xFFFFFFFF) | (zr_mid << 32)
	zr_hi := zr_p3 + (zr_p1 >> 32) + (zr_p2 >> 32) + (zr_mid >> 32)
	return zr_hi, zr_lo
}

// Zig's std.Random.uintLessThan(u64, n): Lemire's multiply-shift with
// rejection -- the same draws in the same order as the Zig backend
fn (mut zr_r ZRandom) uint_less_than(zr_less_than u64) u64 {
	mut zr_x := zr_r.next_u64()
	mut zr_hi, mut zr_l := zmul_wide(zr_x, zr_less_than)
	if zr_l < zr_less_than {
		mut zr_t := (~zr_less_than) + 1   // -less_than, wrapping
		if zr_t >= zr_less_than {
			zr_t -= zr_less_than
			if zr_t >= zr_less_than {
				zr_t %= zr_less_than
			}
		}
		for zr_l < zr_t {
			zr_x = zr_r.next_u64()
			zr_hi, zr_l = zmul_wide(zr_x, zr_less_than)
		}
	}
	return zr_hi
}

// Zig's boolean(): int(u1), one draw's lowest bit
pub fn (mut zr_r ZRandom) next_bool() bool {
	return (zr_r.next_u64() & 1) != 0
}

// rng.bytes(n): n bytes as hex -- Zig's Xoshiro256.fill: whole draws low byte first, and
// one more draw for a remainder (its unused bytes are dropped)
pub fn (mut zr_r ZRandom) bytes(zr_n i64) string {
	zr_len := if zr_n < 0 { 0 } else { int(zr_n) }
	mut zr_buf := []u8{len: zr_len}
	mut zr_i := 0
	for zr_i < zr_len {
		mut zr_d := zr_r.next_u64()
		mut zr_j := 0
		for zr_j < 8 && zr_i < zr_len {
			zr_buf[zr_i] = u8(zr_d & 0xFF)
			zr_d >>= 8
			zr_i++
			zr_j++
		}
	}
	return zr_buf.hex()
}

// Random.nextInt(lo, hi): inclusive both ends -- Zig's intRangeAtMost(i64):
// lo +% uintAtMost(u64, hi -% lo); a draw is consumed even for lo == hi
pub fn (mut zr_r ZRandom) next_int(zr_lo i64, zr_hi i64) i64 {
	zr_ulo := u64(zr_lo)
	zr_uhi := u64(zr_hi)
	zr_span := zr_uhi - zr_ulo
	mut zr_res := u64(0)
	if zr_span == u64(0xFFFFFFFFFFFFFFFF) {
		zr_res = zr_r.next_u64()
	} else {
		zr_res = zr_r.uint_less_than(zr_span + 1)
	}
	return i64(zr_ulo + zr_res)
}

// Zig's float(f64): the leading zeros of a draw are the exponent (twelve
// or more: further draws), the low 52 bits the mantissa
pub fn (mut zr_r ZRandom) next_float() f64 {
	zr_draw := zr_r.next_u64()
	mut zr_rand_lz := u64(bits.leading_zeros_64(zr_draw))
	if zr_rand_lz >= 12 {
		zr_rand_lz = 12
		for {
			zr_addl := u64(bits.leading_zeros_64(zr_r.next_u64()))
			zr_rand_lz += zr_addl
			if zr_addl != 64 {
				break
			}
			if zr_rand_lz >= 1022 {
				zr_rand_lz = 1022
				break
			}
		}
	}
	zr_mantissa := zr_draw & u64(0xFFFFFFFFFFFFF)
	zr_exponent := (u64(1022) - zr_rand_lz) << 52
	return bits.f64_from_bits(zr_exponent | zr_mantissa)
}

// == sqlite begin ==
// Zebra's SqliteDb / SqliteRow on V's db.sqlite (the vendored amalgamation in
// V's thirdparty/sqlite, the same sqlite3.c the Zig backend links). This
// section is inlined, and db.sqlite imported, only into a program that
// uses them (the emitter checks the body for these names).
@[heap]
pub struct ZSqliteDb {
pub mut:
	path string
	db   sqlite.DB
	// BUG-716: the last call's refusal, as the Zig runtime's last_err / last_code -- asked with
	// db.lastError() / db.lastErrorCode(); nothing and 0 after a call that succeeded. Cleared at
	// the start of each PUBLIC call (exec, query, begin, commit, rollback), never by the open's
	// own pragmas, whose refusal the caller reads from the connection the open answered.
	has_err   bool
	last_err  string
	last_code i64
}

// GH-83: a row's value, kept as SQLite stored it. `kind` is SQLite's own type code
// (1 INTEGER, 2 FLOAT, 3 TEXT, 4 BLOB, 5 NULL). A TEXT or BLOB also keeps SQLite's own
// numeric reading of it (sqlite3_column_int64 / sqlite3_column_double, taken at fetch while
// the statement is alive), so asInt / asFloat / asBool on text give SQLite's answer and
// nothing here re-implements its parser: '3.7' as an int is 3, 'abc' is 0. As the Zig
// runtime's _SqliteVal.
pub struct ZSqliteVal {
pub:
	kind i32
	i    i64
	f    f64
	s    string
}

// The per-type rule (GH-83, shared with the Zig route): where SQLite defines the value, it
// is SQLite's. NULL reads as 0 / 0.0 / "" / false. A REAL read as an int truncates and stops
// past int (GH-81); a REAL read as a str is the text `print` shows. asBool is SQLite's truth
// test: the numeric value is not zero. Two columns of one name: the first is the row's.
@[heap]
pub struct ZSqliteRow {
pub mut:
	names []string
	vals  []ZSqliteVal
}

// A refusal recorded and printed the one way the Zig runtime prints every refusal (its
// _fail): `sqlite: <what> failed: <SQLite's message> (code N)` on stderr, N SQLite's primary
// result code (SQLITE_BUSY = 5, ...). V's db.sqlite hands back the step's or the prepare's
// code and a message of the shape `<errmsg> (<code>) (<query>)`; the tail is taken off again
// so the line and lastError() carry SQLite's own words and nothing of V's.
fn (mut zr_d ZSqliteDb) zr_fail(zr_what string, zr_e IError, zr_sql_text string) {
	zr_raw := zr_e.code()
	zr_tail := ' (${zr_raw}) (${zr_sql_text})'
	mut zr_msg := zr_e.msg()
	if zr_msg.ends_with(zr_tail) {
		zr_msg = zr_msg[..zr_msg.len - zr_tail.len]
	}
	zr_d.has_err = true
	zr_d.last_err = zr_msg
	zr_d.last_code = i64(zr_raw) & 0xFF
	eprintln('sqlite: ${zr_what} failed: ${zr_msg} (code ${zr_d.last_code})')
}

fn (mut zr_d ZSqliteDb) zr_clear_err() {
	zr_d.has_err = false
	zr_d.last_err = ''
	zr_d.last_code = 0
}

// One statement without rows wanted: the shared runner (the Zig runtime's _run). It never
// clears the last error -- the public calls do, the open's pragmas must not.
fn (mut zr_d ZSqliteDb) zr_run(zr_what string, zr_sql_text string, zr_params []string) {
	zr_d.db.exec_param_many(zr_sql_text, zr_params) or { zr_d.zr_fail(zr_what, err, zr_sql_text) }
}

// db.lastError(): str? -- nil after a call that succeeded; db.lastErrorCode(): int -- 0 then
pub fn (zr_d &ZSqliteDb) last_error() ?string {
	if !zr_d.has_err {
		return none
	}
	return zr_d.last_err
}

pub fn (zr_d &ZSqliteDb) last_error_code() i64 {
	return zr_d.last_code
}

// Sqlite.open(path, writeAhead: bool = true, busyMs: int = 5000), as the Zig runtime's
// _sqlite_open (zebra-language 11b4404, e0ebc42): write-ahead with synchronous NORMAL by
// default (a commit does not wait for the disk); false sets the rollback journal with
// synchronous FULL ACTIVELY, since the mode lives in the file and an earlier open may have
// left it in WAL. busyMs is how long a statement waits for another connection's lock before
// it is refused (BUG-717); 0 refuses at once. It is set BEFORE the two pragmas, which are
// statements too. A refused pragma leaves the connection open with lastError() set. The
// emitter passes `true` and `5000` when the source names neither.
pub fn zsqlite_open(zr_path string, zr_write_ahead bool, zr_busy_ms i64) ?&ZSqliteDb {
	if zr_busy_ms < 0 {
		eprintln('Sqlite.open: busyMs ${zr_busy_ms} is negative -- it is the wait in milliseconds, 0 to refuse at once')
		return none
	}
	if zr_busy_ms > 2147483647 {
		eprintln('Sqlite.open: busyMs ${zr_busy_ms} is too large (at most 2147483647)')
		return none
	}
	zr_db := sqlite.connect(zr_path) or {
		eprintln('Sqlite.open error: ${err.msg()}')
		return none
	}
	mut zr_d := &ZSqliteDb{
		path: zr_path
		db:   zr_db
	}
	zr_d.db.busy_timeout(int(zr_busy_ms))
	zr_mode := if zr_write_ahead { 'WAL' } else { 'DELETE' }
	zr_level := if zr_write_ahead { 'NORMAL' } else { 'FULL' }
	// journal_mode answers a row; a refusal leaves the mode as it was, and journal_mode()
	// says what it is
	zr_d.zr_run('open', 'PRAGMA journal_mode=' + zr_mode, []string{})
	if zr_d.has_err {
		return zr_d // one open, one refusal: the second pragma would only repeat it
	}
	zr_d.zr_run('open', 'PRAGMA synchronous=' + zr_level, []string{})
	return zr_d
}

// db.journalMode(): SQLite's own answer, asked live -- "wal", "delete", "memory", or
// "unknown" when it answers nothing
pub fn (mut zr_d ZSqliteDb) journal_mode() string {
	zr_rows := zr_d.db.exec('PRAGMA journal_mode') or { return 'unknown' }
	if zr_rows.len == 0 || zr_rows[0].vals.len == 0 {
		return 'unknown'
	}
	return zr_rows[0].vals[0].to_lower()
}

fn zsqlite_params(zr_params &ZList[string]) []string {
	mut zr_out := []string{}
	for zr_p in zr_params.items {
		zr_out << zr_p
	}
	return zr_out
}

// exec(sql, params): the statement run with its `?` parameters. A refusal (a lock, a
// constraint, a statement SQLite cannot read) is printed and kept for lastError() -- until
// BUG-716 this route PANICKED on one where the Zig route said nothing at all; both report now.
pub fn (mut zr_d ZSqliteDb) exec(zr_sql_text string, zr_params &ZList[string]) {
	zr_d.zr_clear_err()
	zr_d.zr_run('exec', zr_sql_text, zsqlite_params(zr_params))
}

// query(sql, params): the rows, each its columns by name. A refused query answers an EMPTY
// list, never the rows read before the refusal, with the refusal kept for lastError().
pub fn (mut zr_d ZSqliteDb) query(zr_sql_text string, zr_params &ZList[string]) &ZList[&ZSqliteRow] {
	zr_d.zr_clear_err()
	mut zr_out := new_zlist[&ZSqliteRow]()
	zr_rows := zsqlite_rows(zr_d.db, zr_sql_text, zsqlite_params(zr_params)) or {
		zr_d.zr_fail('query', err, zr_sql_text)
		return zr_out
	}
	for zr_r in zr_rows {
		zr_out.add(zr_r)
	}
	return zr_out
}

// querySegments(sql, params): a stored procedure's result sets (the Zig runtime's
// _fetchSegments). The SQLite the V route links is V's own, which has no stored procedures,
// so this refuses by name for ANY statement and answers no rows: a plain SELECT's rows must
// never read as a procedure's answer (GH-177). lastError() and lastErrorCode() read as they
// do on the Zig route with the vanilla SQLite; the stderr line says what is true here.
pub fn (mut zr_d ZSqliteDb) query_segments(zr_sql_text string, zr_params &ZList[string]) &ZList[&ZSqliteRow] {
	zr_d.zr_clear_err()
	eprintln('SQLite querySegments error: this SQLite has no stored procedures -- querySegments needs one built with them (the V route links V\'s own SQLite, which has none; zebra-sprocket\'s sqlite3.c is linked on the Zig route); use query() for an ordinary statement')
	zr_d.has_err = true
	zr_d.last_err = 'this SQLite has no stored procedures (querySegments needs zebra-sprocket\'s sqlite3.c)'
	zr_d.last_code = 1 // SQLITE_ERROR
	return new_zlist[&ZSqliteRow]()
}

// GH-81: a query's rows, walked here. V's exec_param_many hands every column back as text
// and keeps no column type, so a row could not tell a REAL from an INTEGER or a TEXT; this
// is that function's walk (the same prepare, text binds, step and error) with the type
// asked of each column and a REAL kept by its value. The connection is db.sqlite's own,
// which it keeps in a private field: read at the offset the C compiler gives for the field
// by NAME, so a V that renames or moves it fails to build here and never reads another field.
fn zsqlite_conn(zr_db &sqlite.DB) &C.sqlite3 {
	return unsafe { *(&&C.sqlite3(voidptr(&u8(voidptr(zr_db)) + __offsetof(sqlite.DB, conn)))) }
}

fn zsqlite_rows(zr_db &sqlite.DB, zr_sql_text string, zr_params []string) ![]&ZSqliteRow {
	mut zr_stmt := &C.sqlite3_stmt(unsafe { nil })
	mut zr_code := C.sqlite3_prepare_v2(zsqlite_conn(zr_db), &char(zr_sql_text.str), -1, &zr_stmt, 0)
	if zr_code != sqlite.sqlite_ok {
		return zr_db.error_message(zr_code, zr_sql_text)
	}
	defer {
		C.sqlite3_finalize(zr_stmt)
	}
	zr_ncols := C.sqlite3_column_count(zr_stmt)
	mut zr_names := []string{cap: int(zr_ncols)}
	for zr_i in 0 .. zr_ncols {
		zr_nm := &u8(C.sqlite3_column_name(zr_stmt, zr_i))
		zr_names << if zr_nm != nil { unsafe { tos_clone(zr_nm) } } else { '' }
	}
	for zr_i, zr_p in zr_params {
		zr_code = C.sqlite3_bind_text(zr_stmt, zr_i + 1, voidptr(zr_p.str), zr_p.len, 0)
		if zr_code != sqlite.sqlite_ok {
			return zr_db.error_message(zr_code, zr_sql_text)
		}
	}
	mut zr_rows := []&ZSqliteRow{}
	for {
		zr_code = C.sqlite3_step(zr_stmt)
		if sqlite.is_error(zr_code) {
			return zr_db.error_message(zr_code, zr_sql_text)
		}
		if zr_code == sqlite.sqlite_done {
			break
		}
		mut zr_vals := []ZSqliteVal{cap: int(zr_ncols)}
		for zr_i in 0 .. zr_ncols {
			zr_vals << zsqlite_col_val(zr_stmt, i32(zr_i))
		}
		zr_rows << &ZSqliteRow{
			names: zr_names
			vals:  zr_vals
		}
	}
	return zr_rows
}

// begin / commit / rollback: a transaction's statements, as the Zig runtime's
pub fn (mut zr_d ZSqliteDb) begin() {
	zr_d.zr_clear_err()
	zr_d.zr_run('begin', 'BEGIN', []string{})
}

pub fn (mut zr_d ZSqliteDb) commit() {
	zr_d.zr_clear_err()
	zr_d.zr_run('commit', 'COMMIT', []string{})
}

pub fn (mut zr_d ZSqliteDb) rollback() {
	zr_d.zr_clear_err()
	zr_d.zr_run('rollback', 'ROLLBACK', []string{})
}

pub fn (mut zr_d ZSqliteDb) close() {
	zr_d.db.close() or {}
}

// One column of the current row, as the Zig runtime's _colVal: the type is asked first
// (sqlite3_column_text converts the column), a TEXT's and a BLOB's bytes are copied by
// SQLite's own length (a zero byte inside is kept) BEFORE its numeric readings are taken.
// sqlite3_column_blob is declared here because V's db.sqlite (0.5.3, c4dee97) declares the
// other column functions and not this one: when a V's db.sqlite declares it, this line goes
// (a second declaration with another signature would refuse the file).
fn C.sqlite3_column_blob(&C.sqlite3_stmt, i32) voidptr

fn zsqlite_col_val(zr_stmt &C.sqlite3_stmt, zr_i i32) ZSqliteVal {
	zr_t := C.sqlite3_column_type(zr_stmt, zr_i)
	if zr_t == 1 {
		return ZSqliteVal{
			kind: 1
			i:    C.sqlite3_column_int64(zr_stmt, zr_i)
		}
	}
	if zr_t == 2 {
		return ZSqliteVal{
			kind: 2
			f:    C.sqlite3_column_double(zr_stmt, zr_i)
		}
	}
	if zr_t == 3 {
		zr_p := &u8(C.sqlite3_column_text(zr_stmt, zr_i))
		if zr_p == nil {
			return ZSqliteVal{
				kind: 5
			}
		}
		zr_n := C.sqlite3_column_bytes(zr_stmt, zr_i)
		zr_s := unsafe { zr_p.vstring_with_len(int(zr_n)).clone() }
		zr_iv := C.sqlite3_column_int64(zr_stmt, zr_i)
		zr_fv := C.sqlite3_column_double(zr_stmt, zr_i)
		return ZSqliteVal{
			kind: 3
			i:    zr_iv
			f:    zr_fv
			s:    zr_s
		}
	}
	if zr_t == 4 {
		zr_p := &u8(C.sqlite3_column_blob(zr_stmt, zr_i))
		zr_n := C.sqlite3_column_bytes(zr_stmt, zr_i)
		mut zr_s := ''
		if zr_p != nil && zr_n > 0 {
			zr_s = unsafe { zr_p.vstring_with_len(int(zr_n)).clone() }
		}
		zr_iv := C.sqlite3_column_int64(zr_stmt, zr_i)
		zr_fv := C.sqlite3_column_double(zr_stmt, zr_i)
		return ZSqliteVal{
			kind: 4
			i:    zr_iv
			f:    zr_fv
			s:    zr_s
		}
	}
	return ZSqliteVal{
		kind: 5
	}
}

fn (zr_r &ZSqliteRow) zr_find(zr_col string) int {
	for zr_k, zr_name in zr_r.names {
		if zr_name == zr_col {
			return zr_k
		}
	}
	return -1
}

// GH-83 B: an accessor naming a column the row does not have STOPS, naming the column and
// the columns the row has, in the Zig runtime's words (its list is cut with "..." where the
// next name would pass 509 bytes, and is "none" for a row of no columns). has() is the
// question that does not stop.
fn (zr_r &ZSqliteRow) zr_need(zr_col string) ZSqliteVal {
	zr_k := zr_r.zr_find(zr_col)
	if zr_k < 0 {
		mut zr_list := ''
		for zr_j, zr_name in zr_r.names {
			zr_sep := if zr_j == 0 { '' } else { ', ' }
			if zr_list.len + zr_sep.len + zr_name.len > 509 {
				zr_list += '...'
				break
			}
			zr_list += zr_sep + zr_name
		}
		if zr_r.names.len == 0 {
			zr_list = 'none'
		}
		zbr_panic("no column '${zr_col}' in this row (columns: ${zr_list})")
		return ZSqliteVal{
			kind: 5
		}
	}
	return zr_r.vals[zr_k]
}

// GH-81: a REAL truncates toward zero, and one past `int` stops with f.toInt()'s words, as
// the Zig route's row does (its int_ sends a .float through _zbr_float_to_int).
pub fn (zr_r &ZSqliteRow) as_int(zr_col string) i64 {
	zr_v := zr_r.zr_need(zr_col)
	if zr_v.kind == 2 {
		return zfloat_int(zr_v.f)
	}
	if zr_v.kind == 5 {
		return 0
	}
	return zr_v.i
}

pub fn (zr_r &ZSqliteRow) as_str(zr_col string) string {
	zr_v := zr_r.zr_need(zr_col)
	if zr_v.kind == 1 {
		return zr_v.i.str()
	}
	if zr_v.kind == 2 {
		return zshow_float(zr_v.f)
	}
	return zr_v.s
}

pub fn (zr_r &ZSqliteRow) as_float(zr_col string) f64 {
	zr_v := zr_r.zr_need(zr_col)
	if zr_v.kind == 1 {
		return f64(zr_v.i)
	}
	if zr_v.kind == 5 {
		return 0.0
	}
	return zr_v.f
}

// GH-86: SQLite's truth test, the numeric value is not zero (the text 'true' is false)
pub fn (zr_r &ZSqliteRow) as_bool(zr_col string) bool {
	zr_v := zr_r.zr_need(zr_col)
	if zr_v.kind == 1 {
		return zr_v.i != 0
	}
	if zr_v.kind == 5 {
		return false
	}
	return zr_v.f != 0.0
}

// GH-83: a stored NULL reads as the zero value, so these say what was stored
pub fn (zr_r &ZSqliteRow) has(zr_col string) bool {
	return zr_r.zr_find(zr_col) >= 0
}

pub fn (zr_r &ZSqliteRow) is_null(zr_col string) bool {
	return zr_r.zr_need(zr_col).kind == 5
}
// == sqlite end ==

// ── Random, Hash, Http ────────────────────────────────────────────────────
// The static Random.*: one stream for the program, the generator `Random.new` hands out
// (ZRandom: Zig's DefaultPrng and its draws). Seeded by the system on first use, or by
// `Random.seed(n)`, after which every draw is the Zig route's draw: the same integers, floats,
// bools, bytes, choices and shuffles in the same order. (The Zig route keeps one stream a
// THREAD; here it is one a program, under a mutex, so concurrent draws do not race but do
// interleave.)
fn zrandom_static() &ZRandom {
	if isnil(zr_rng_g) {
		zr_rng_g = zrandom_new(i64(rand.u64()))
	}
	return zr_rng_g
}

pub fn zrandom_seed(zr_seed i64) {
	zr_rng_mu.lock()
	zr_rng_g = zrandom_new(zr_seed)
	zr_rng_mu.unlock()
}

pub fn zrandom_int(zr_lo i64, zr_hi i64) i64 {
	zr_rng_mu.lock()
	defer {
		zr_rng_mu.unlock()
	}
	mut zr_g := zrandom_static()
	return zr_g.next_int(zr_lo, zr_hi)
}

pub fn zrandom_float() f64 {
	zr_rng_mu.lock()
	defer {
		zr_rng_mu.unlock()
	}
	mut zr_g := zrandom_static()
	return zr_g.next_float()
}

pub fn zrandom_bool() bool {
	zr_rng_mu.lock()
	defer {
		zr_rng_mu.unlock()
	}
	mut zr_g := zrandom_static()
	return zr_g.next_bool()
}

pub fn zrandom_bytes(zr_n i64) string {
	zr_rng_mu.lock()
	defer {
		zr_rng_mu.unlock()
	}
	mut zr_g := zrandom_static()
	return zr_g.bytes(zr_n)
}

// Random.gaussian(mean, stddev): one normal deviate by Box-Muller from two uniform draws, as
// the Zig route's _random_gaussian (its last digit is the route's own: a series function)
pub fn zrandom_gaussian(zr_mean f64, zr_sd f64) f64 {
	zr_rng_mu.lock()
	defer {
		zr_rng_mu.unlock()
	}
	mut zr_g := zrandom_static()
	zr_u1 := zr_g.next_float()
	zr_u2 := zr_g.next_float()
	zr_z := math.sqrt(-2.0 * math.log(zr_u1)) * math.cos(2.0 * math.pi * zr_u2)
	return zr_mean + zr_sd * zr_z
}

// Random.choice(xs): Zig's uintLessThan(usize, len) as the index
pub fn zrandom_choice[T](zr_xs &ZList[T]) T {
	if zr_xs.items.len == 0 {
		zbr_panic('Random.choice of an empty list')
	}
	zr_rng_mu.lock()
	defer {
		zr_rng_mu.unlock()
	}
	mut zr_g := zrandom_static()
	return zr_xs.items[int(zr_g.uint_less_than(u64(zr_xs.items.len)))]
}

// Random.shuffle(xs): Zig's shuffle -- for each i but the last, a j in [i, len) and a swap
pub fn zrandom_shuffle[T](mut zr_xs ZList[T]) {
	zr_n := zr_xs.items.len
	if zr_n < 2 {
		return
	}
	zr_rng_mu.lock()
	defer {
		zr_rng_mu.unlock()
	}
	mut zr_g := zrandom_static()
	for zr_i in 0 .. zr_n - 1 {
		zr_j := zr_i + int(zr_g.uint_less_than(u64(zr_n - zr_i)))
		zr_t := zr_xs.items[zr_i]
		zr_xs.items[zr_i] = zr_xs.items[zr_j]
		zr_xs.items[zr_j] = zr_t
	}
}

// Random.weighted(items, weights): one float draw times the weights' sum, walked down
pub fn zrandom_weighted(zr_items &ZList[string], zr_weights &ZList[f64]) string {
	if zr_items.items.len == 0 {
		return ''
	}
	mut zr_total := f64(0.0)
	for zr_w in zr_weights.items {
		zr_total += zr_w
	}
	zr_rng_mu.lock()
	defer {
		zr_rng_mu.unlock()
	}
	mut zr_g := zrandom_static()
	mut zr_r := zr_g.next_float() * zr_total
	for zr_i, zr_item in zr_items.items {
		if zr_i < zr_weights.items.len {
			zr_r -= zr_weights.items[zr_i]
		}
		if zr_r <= 0.0 {
			return zr_item
		}
	}
	return zr_items.items[zr_items.items.len - 1]
}

pub fn zhash_sha256(zr_s string) string {
	return sha256.hexhash(zr_s)
}

// BUG-773: Hash.fnv64 and `x.hash()` on a builtin -- FNV-1a 64, the same 64 bits the Zig
// route answers (_hash_fnv64 / _zbr_hash_int / _zbr_hash_char), read as an int. A str hashes
// its bytes; an integer of any width and a bool hash the value as the eight little-endian
// bytes of its i64, so equal values hash alike at every width; a char hashes as the
// one-character string it stands for. Unsigned arithmetic: V wraps it, as FNV wants.
pub fn zhash_fnv64(zr_s string) i64 {
	mut zr_h := u64(0xcbf29ce484222325)
	for zr_i in 0 .. zr_s.len {
		zr_h = (zr_h ^ u64(zr_s[zr_i])) * u64(0x100000001b3)
	}
	return i64(zr_h)
}

pub fn zhash_int(zr_v i64) i64 {
	mut zr_h := u64(0xcbf29ce484222325)
	mut zr_w := u64(zr_v)
	for _ in 0 .. 8 {
		zr_h = (zr_h ^ (zr_w & u64(0xff))) * u64(0x100000001b3)
		zr_w = zr_w >> 8
	}
	return i64(zr_h)
}

pub fn zhash_bool(zr_b bool) i64 {
	if zr_b {
		return zhash_int(1)
	}
	return zhash_int(0)
}

pub fn zhash_char(zr_c rune) i64 {
	return zhash_fnv64(zchar_str(zr_c))
}

// == crypto begin ==
// Hash.hmac256 and Crypto.randomToken / hashPassword / verifyPassword / equal, as the Zig
// preamble has them (zebra-language 8ac485e). Inlined, with `import crypto.hmac`,
// `import crypto.argon2` and `import crypto.rand as crand`, only when a program names one.
// KEY FIRST, as on the Zig route (RFC 4231 case 2 pins it in test/v_crypto_test.zbr).
pub fn zhash_hmac256(zr_key string, zr_msg string) string {
	return hmac.new(zr_key.bytes(), zr_msg.bytes(), sha256.sum, sha256.block_size).hex()
}

// n bytes from the OS's secure source as 2n hex characters; NOT the seedable `rand`.
pub fn zcrypto_random_token(zr_n i64) string {
	if zr_n < 1 {
		zbr_panic('Crypto.randomToken: n must be at least 1 (got ${zr_n})')
	}
	zr_b := crand.bytes(int(zr_n)) or { zbr_panic('Crypto.randomToken: entropy unavailable') }
	return zr_b.hex()
}

// argon2id with OWASP's parameters (19 MiB, 2 passes, 1 lane) as a PHC string carrying its
// own random salt: the same string shape the Zig route writes, and each route verifies the
// other's.
pub fn zcrypto_hash_password(zr_pw string) string {
	return argon2.generate_from_password_with_params(zr_pw.bytes(), argon2.Params{
		time:     2
		memory:   19456
		threads:  1
		key_len:  32
		salt_len: 16
	}) or { zbr_panic('Crypto.hashPassword: ${err}') }
}

// The cost parameters are read out of the STORED string, so a corrupt one could ask for
// any amount of memory. The Zig route's ceilings (1 GiB, 100 passes, 64 lanes) and its
// rule: m, t and p must all be present in the `m=..,t=..,p=..` segment and within them,
// or the string is refused before any hashing.
fn zcrypto_phc_params_ok(zr_phc string) bool {
	for zr_seg in zr_phc.split('$') {
		if !zr_seg.starts_with('m=') {
			continue
		}
		mut zr_mem := i64(-1)
		mut zr_passes := i64(-1)
		mut zr_lanes := i64(-1)
		for zr_f in zr_seg.split(',') {
			if zr_f.len < 3 || zr_f[1] != `=` {
				return false
			}
			zr_digits := zr_f[2..]
			if zr_digits.len > 18 {
				return false
			}
			for zr_c in zr_digits {
				if zr_c < `0` || zr_c > `9` {
					return false
				}
			}
			zr_v := zr_digits.i64()
			match zr_f[0] {
				`m` { zr_mem = zr_v }
				`t` { zr_passes = zr_v }
				`p` { zr_lanes = zr_v }
				else { return false }
			}
		}
		if zr_mem < 0 || zr_passes < 0 || zr_lanes < 0 {
			return false
		}
		return zr_mem <= 1048576 && zr_passes <= 100 && zr_lanes <= 64
	}
	return false
}

// true only when `phc` is a well-formed argon2 PHC string, within the ceilings, for `pw`.
// A malformed string reads the same as a wrong password: false, never a panic.
pub fn zcrypto_verify_password(zr_pw string, zr_phc string) bool {
	if !zcrypto_phc_params_ok(zr_phc) {
		return false
	}
	argon2.compare_hash_and_password(zr_pw.bytes(), zr_phc.bytes()) or { return false }
	return true
}

// Time that does not depend on WHERE two equal-length strings differ; a length mismatch
// is false at once.
pub fn zcrypto_equal(zr_a string, zr_b string) bool {
	if zr_a.len != zr_b.len {
		return false
	}
	return hmac.equal(zr_a.bytes(), zr_b.bytes())
}
// == crypto end ==

// == cipher begin ==
// Crypto.encrypt / decrypt / deriveKey, as the Zig preamble has them: AES-256-GCM under the
// SHA-256 of the password, written as the hex of nonce (12 bytes) | tag (16) | ciphertext,
// and HKDF-SHA256 (info "zebra", 32 bytes) as hex. Inlined, with `import crypto.aes` and
// `import crypto.hkdf`, only when a program names one. The format is the Zig route's, so
// each route opens what the other sealed (test/v_cipher_test.zbr opens OpenSSL's).
pub fn zcrypto_encrypt(zr_pw string, zr_plain string) string {
	zr_nonce := crand.bytes(12) or { zbr_panic('Crypto.encrypt: entropy unavailable') }
	zr_g := aes.new_aes_gcm(sha256.sum(zr_pw.bytes())) or { return '' }
	// V's AEAD answers ciphertext | tag; the wire has the tag first
	zr_sealed := zr_g.encrypt(zr_plain.bytes(), zr_nonce, []u8{}) or { return '' }
	zr_n := zr_sealed.len - 16
	mut zr_raw := []u8{cap: 28 + zr_n}
	zr_raw << zr_nonce
	zr_raw << zr_sealed[zr_n..]
	zr_raw << zr_sealed[..zr_n]
	return zr_raw.hex()
}

// nil for anything that is not a sealed text under this password: too short, an odd
// length, not hex, a wrong password, one changed bit. Never a panic.
pub fn zcrypto_decrypt(zr_pw string, zr_hex string) ?string {
	if zr_hex.len < 56 || zr_hex.len % 2 != 0 {
		return none
	}
	zr_txt := zstr_from_hex(zr_hex) or { return none }
	zr_raw := zr_txt.bytes()
	mut zr_sealed := []u8{cap: zr_raw.len - 12}
	zr_sealed << zr_raw[28..]
	zr_sealed << zr_raw[12..28]
	zr_g := aes.new_aes_gcm(sha256.sum(zr_pw.bytes())) or { return none }
	zr_plain := zr_g.decrypt(zr_sealed, zr_raw[..12], []u8{}) or { return none }
	return zr_plain.bytestr()
}

pub fn zcrypto_derive_key(zr_pw string, zr_salt string) string {
	zr_k := hkdf.key(sha256.new, zr_pw.bytes(), zr_salt.bytes(), 'zebra', 32) or {
		zbr_panic('Crypto.deriveKey: ${err}')
	}
	return zr_k.hex()
}
// == cipher end ==

// == compress begin ==
// ── Compress ────────────────────────────────────────────
// Compress.gzip(text): the text as one gzip member ('' if the encoder fails, as on the Zig
// route). Compress.gunzip(bytes): the text back, nil when the bytes are no gzip stream. A
// str holds the bytes. The encoder is V's, so the bytes differ from the Zig route's; what
// the two share is the format, and each reads the other's.
pub fn zcompress_gzip(zr_s string) string {
	zr_out := gzip.compress(zr_s.bytes()) or { return '' }
	return zr_out.bytestr()
}

pub fn zcompress_gunzip(zr_s string) ?string {
	zr_out := gzip.decompress(zr_s.bytes()) or { return none }
	return zr_out.bytestr()
}
// == compress end ==

// == hashes begin ==
// Hash.md5 / sha512 / blake3 / hmac512: hex digests, as the Zig preamble's _hash_* answer
// them. Inlined, with `import crypto.md5`, `import crypto.sha512`, `import crypto.blake3`
// (and `import crypto.hmac`), only when a program names one. KEY FIRST in hmac512, as in
// hmac256 (RFC 4231 case 2 pins it in test/v_hashes_test.zbr).
pub fn zhash_md5(zr_s string) string {
	return md5.hexhash(zr_s)
}

pub fn zhash_sha512(zr_s string) string {
	return sha512.hexhash(zr_s)
}

pub fn zhash_blake3(zr_s string) string {
	return blake3.sum256(zr_s.bytes()).hex()
}

pub fn zhash_hmac512(zr_key string, zr_msg string) string {
	return hmac.new(zr_key.bytes(), zr_msg.bytes(), sha512.sum512, sha512.block_size).hex()
}
// == hashes end ==

// ── Arg: the builtin argument parser (the Zig preamble's ArgResult) ────────
pub struct ZArgs {
pub mut:
	raw []string
}

pub fn zarg_parse() ZArgs {
	if os.args.len > 1 {
		return ZArgs{ raw: os.args[1..].clone() }
	}
	return ZArgs{}
}

// GH-170: nothing after the first argument that is exactly `--` is a flag or an option, in
// any program's own command line (the POSIX convention; the compiler reads its own flags
// through these, and took a program's `-c` or `--target v` for itself). The count of the
// arguments flag / contains / option look at: up to that `--`, which nothing sees.
fn (zr_a ZArgs) opts_end() int {
	for zr_i, zr_x in zr_a.raw {
		if zr_x == '--' {
			return zr_i
		}
	}
	return zr_a.raw.len
}

pub fn (zr_a ZArgs) flag(zr_long string, zr_short string) bool {
	zr_end := zr_a.opts_end()
	for zr_i := 0; zr_i < zr_end; zr_i++ {
		if zr_a.raw[zr_i] == zr_long || zr_a.raw[zr_i] == zr_short {
			return true
		}
	}
	return false
}

pub fn (zr_a ZArgs) contains(zr_name string) bool {
	zr_end := zr_a.opts_end()
	for zr_i := 0; zr_i < zr_end; zr_i++ {
		if zr_a.raw[zr_i] == zr_name {
			return true
		}
	}
	return false
}

// (`--name value` whose value would be the `--` itself answers the default: the value is
// looked for before the `--` too)
pub fn (zr_a ZArgs) option(zr_name string, zr_default_val string) string {
	zr_end := zr_a.opts_end()
	for zr_i := 0; zr_i < zr_end; zr_i++ {
		zr_x := zr_a.raw[zr_i]
		if zr_x.starts_with(zr_name) && zr_x.len > zr_name.len && zr_x[zr_name.len] == `=` {
			return zr_x[zr_name.len + 1..]
		}
	}
	for zr_i := 0; zr_i + 1 < zr_end; zr_i++ {
		if zr_a.raw[zr_i] == zr_name {
			return zr_a.raw[zr_i + 1]
		}
	}
	return zr_default_val
}

pub fn (zr_a ZArgs) option_int(zr_name string, zr_default_val i64) i64 {
	zr_s := zr_a.option(zr_name, '')
	if zr_s.len == 0 {
		return zr_default_val
	}
	return strconv.parse_int(zr_s, 10, 64) or { zr_default_val }
}

pub fn (zr_a ZArgs) unknown_flag(zr_known string) string {
	for zr_x in zr_a.raw {
		if zr_x.len < 2 || zr_x[0] != `-` {
			continue
		}
		if zr_x == '--' {
			break
		}
		zr_name := if eq := zr_x.index('=') { zr_x[..eq] } else { zr_x }
		mut zr_found := false
		for zr_k in zr_known.split(' ') {
			if zr_k == zr_name {
				zr_found = true
				break
			}
		}
		if !zr_found {
			return zr_x
		}
	}
	return ''
}

// the non-dash arguments before the first `--` (a lone `-` is one: the usual spelling of
// standard input), then EVERY argument after it, dash or not (GH-170). The `--` itself is
// not counted: it is at zr_end, not past it, and it starts with a dash.
pub fn (zr_a ZArgs) positional(zr_idx i64) ?string {
	zr_end := zr_a.opts_end()
	mut zr_pos := i64(0)
	for zr_i, zr_x in zr_a.raw {
		if zr_i > zr_end || !zr_x.starts_with('-') || zr_x == '-' {
			if zr_pos == zr_idx {
				return zr_x
			}
			zr_pos += 1
		}
	}
	return none
}

pub fn (zr_a ZArgs) usage() string {
	return 'Usage: program [options]'
}

// Dir.tryDeleteAll and File.tryDelete answer TRUE iff the name is absent afterwards, as the
// Zig route's do (BUG-308, BUG-513): a name that was never there counts, and so does one the
// system cannot spell (GH-68: Windows refuses "C;C:\x\b.zbr", and nothing by that name can
// exist). V's os.rm and os.rmdir_all return an error for a missing name, so until 2026-12-09
// both answered false for it, and a caller that waits and retries would have waited for ever.
// Dir.tryDeleteAll takes a file too, as the Zig route's deleteTree does; a link is removed,
// never followed (os.rmdir_all walks INTO a directory link given as its top).
pub fn zdir_try_delete_all(zr_path string) bool {
	// GH-171: the empty path names nothing. Written here, not left to what the system answers for ""
	if zr_path == '' {
		return true
	}
	if os.is_dir(zr_path) && !os.is_link(zr_path) {
		os.rmdir_all(zr_path) or {}
	} else {
		os.rm(zr_path) or {}
	}
	// GH-69: nothing left at the path -- a file the system would not remove is left too (this
	// asked is_dir, so a held file answered true), and a link counts itself, not its target.
	return !os.exists(zr_path) && !os.is_link(zr_path)
}

// GH-222: a directory is not a file. Outside Windows V's os.rm is C's remove(), which
// unlinks a file AND removes an empty directory: on Linux File.tryDelete of an empty
// directory answered true with the directory gone, and File.delete took it without a
// word, where the Zig route (and this route on Windows) refuses. A real directory is
// refused here, before os.rm is asked. A LINK to a directory is not one: the link
// itself goes, as it did.
fn zr_real_dir(zr_path string) bool {
	return os.is_dir(zr_path) && !os.is_link(zr_path)
}

pub fn zfile_try_delete(zr_path string) bool {
	// GH-171: the empty path names nothing. Written here, not left to what the system answers for ""
	if zr_path == '' {
		return true
	}
	if zr_real_dir(zr_path) {
		return false // GH-222: it is there afterwards, and it was not asked to go
	}
	os.rm(zr_path) or {}
	return !os.exists(zr_path)
}

// The plain deletes (GH-70): a name that is not there -- or that the system cannot spell --
// is nothing to do, and ANY other failure stops the program naming the call, the path and the
// system's reason, as the Zig route's do (`File.delete failed on '<path>': <error>`). Until
// 2026-12-09 the route emitted `os.rm(p) or {}` and its rmdir kin, so a delete the system
// refused (a directory given to File.delete, a directory with something in it given to
// Dir.delete, a file held open on Windows) was ignored and the program carried on as though
// the name were gone. Absence is asked BEFORE the call and again after a refusal: V reports a
// missing name as an error like any other, and a name that went between the two is gone.
// A link counts as there (os.exists follows it, and a dangling one would read as absent).
fn zr_name_there(zr_path string) bool {
	return os.exists(zr_path) || os.is_link(zr_path)
}

pub fn zfile_delete(zr_path string) {
	// GH-171: the empty path names nothing. Written here, not left to what the system answers for ""
	if zr_path == '' {
		return
	}
	if !zr_name_there(zr_path) {
		return
	}
	if zr_real_dir(zr_path) {
		zbr_panic("File.delete failed on '${zr_path}': IsDir") // GH-222: the Zig route's words
	}
	os.rm(zr_path) or {
		if zr_name_there(zr_path) {
			zbr_panic("File.delete failed on '${zr_path}': ${err.msg()}")
		}
	}
}

pub fn zdir_delete(zr_path string) {
	// GH-171: the empty path names nothing. Written here, not left to what the system answers for ""
	if zr_path == '' {
		return
	}
	if !zr_name_there(zr_path) {
		return
	}
	os.rmdir(zr_path) or {
		if zr_name_there(zr_path) {
			zbr_panic("Dir.delete failed on '${zr_path}': ${err.msg()}")
		}
	}
}

// Dir.deleteAll takes a file as well as a tree, as the Zig route's deleteTree does, and removes
// a link without walking into it (os.rmdir_all walks INTO a directory link given as its top).
pub fn zdir_delete_all(zr_path string) {
	// GH-171: the empty path names nothing. Written here, not left to what the system answers for ""
	if zr_path == '' {
		return
	}
	if !zr_name_there(zr_path) {
		return
	}
	if os.is_dir(zr_path) && !os.is_link(zr_path) {
		os.rmdir_all(zr_path) or {
			if zr_name_there(zr_path) {
				zbr_panic("Dir.deleteAll failed on '${zr_path}': ${err.msg()}")
			}
		}
	} else {
		os.rm(zr_path) or {
			if zr_name_there(zr_path) {
				zbr_panic("Dir.deleteAll failed on '${zr_path}': ${err.msg()}")
			}
		}
	}
}

// sys.readLine: a line without its newline, none at the end of input
// one stdin path for readLine and readBytes: libc's stdin through getchar,
// so both read one buffer (os.get_raw_line and os.stdin().read_bytes read
// through different ones, and the LSP's second message vanished between
// them, 2026-10-20); the Zig side reads one buffered reader for both
fn C.getchar() int

pub fn zsys_readline() ?string {
	mut zr_buf := []u8{}
	for {
		zr_c := C.getchar()
		if zr_c < 0 {
			if zr_buf.len == 0 {
				return none
			}
			break
		}
		if zr_c == 10 {
			break
		}
		zr_buf << u8(zr_c)
	}
	return zr_buf.bytestr().trim_right('\r')
}

// sys.exec_inherit(argv): run with the parent's stdio; the exit code
// (os.new_process, not os.system: master deprecates the latter and -prod
// makes the deprecation an error)
pub fn zsys_exec_inherit(zr_argv &ZList[string]) i64 {
	if zr_argv.items.len == 0 {
		return 1
	}
	mut zr_p := os.new_process(zr_argv.items[0])
	zr_p.set_args(zr_argv.items[1..].clone())
	zr_p.run()
	zr_p.wait()
	zr_code := zr_p.code
	zr_p.close()
	return zr_child_status(zr_code)
}

// Dir.list(path): the entries' names
pub fn zdir_list(zr_path string) &ZList[string] {
	return zlist_of[string](zr_list_names('Dir.list', zr_path))
}

// the CPU architecture's name as Zig's builtin.target.cpu.arch spells it
pub fn zsys_arch() string {
	return zsys_target_arch()
}

// sys.targetOs(): the operating system the program was BUILT FOR, in the Zig route's words
// (Zig's `builtin.target.os.tag`), so a program reads one word on both routes. A constant of
// the build ($if is decided when V compiles the file), read at run time. Where V and Zig
// cut the world differently the Zig route's word is given: V's `solaris` is Zig's
// "illumos"; Android and Termux are "linux" there (Zig names Android in the ABI, not the
// OS). A target V does not name is "unknown": never a guess.
pub fn zsys_target_os() string {
	$if android {
		return 'linux'
	} $else $if termux {
		return 'linux'
	} $else $if linux {
		return 'linux'
	} $else $if windows {
		return 'windows'
	} $else $if ios {
		return 'ios'
	} $else $if macos {
		return 'macos'
	} $else $if freebsd {
		return 'freebsd'
	} $else $if openbsd {
		return 'openbsd'
	} $else $if netbsd {
		return 'netbsd'
	} $else $if dragonfly {
		return 'dragonfly'
	} $else $if haiku {
		return 'haiku'
	} $else $if serenity {
		return 'serenity'
	} $else $if solaris {
		return 'illumos'
	} $else $if wasm32_emscripten {
		return 'emscripten'
	} $else $if vinix {
		return 'vinix'
	} $else $if plan9 {
		return 'plan9'
	} $else $if qnx {
		return 'qnx'
	} $else {
		return 'unknown'
	}
}

// sys.targetArch(): the CPU the program was built for, as Zig's `builtin.target.cpu.arch`
// spells it. The same rules as zsys_target_os: the Zig route's word, "unknown" where V has
// no name for the target.
pub fn zsys_target_arch() string {
	$if amd64 {
		return 'x86_64'
	} $else $if arm64 {
		return 'aarch64'
	} $else $if i386 {
		return 'x86'
	} $else $if arm32 {
		return 'arm'
	} $else $if rv64 {
		return 'riscv64'
	} $else $if rv32 {
		return 'riscv32'
	} $else $if s390x {
		return 's390x'
	} $else $if ppc64le {
		return 'powerpc64le'
	} $else $if ppc64 {
		return 'powerpc64'
	} $else $if ppc {
		return 'powerpc'
	} $else $if loongarch64 {
		return 'loongarch64'
	} $else $if sparc64 {
		return 'sparc64'
	} $else $if wasm32 {
		return 'wasm32'
	} $else {
		return 'unknown'
	}
}

pub fn zstr_is_numeric(zr_s string) bool {
	if zr_s.len == 0 {
		return false
	}
	for zr_c in zr_s {
		if zr_c < `0` || zr_c > `9` {
			return false
		}
	}
	return true
}

// ── the ASCII predicates and searches of a str and a char (2026-12-22) ──────
// The Zig route's own definitions (std.ascii over the BYTES of a str; a str with no
// byte is not alpha, not alphanumeric and not printable). A char's predicate asks the
// code point itself: one past 127 is none of these and is its own upper and lower case.
fn zascii_alpha(zr_c u8) bool {
	return (zr_c >= `a` && zr_c <= `z`) || (zr_c >= `A` && zr_c <= `Z`)
}

fn zascii_digit(zr_c u8) bool {
	return zr_c >= `0` && zr_c <= `9`
}

fn zascii_lower(zr_c u8) u8 {
	if zr_c >= `A` && zr_c <= `Z` {
		return zr_c + 32
	}
	return zr_c
}

pub fn zstr_is_alpha(zr_s string) bool {
	if zr_s.len == 0 {
		return false
	}
	for zr_c in zr_s {
		if !zascii_alpha(zr_c) {
			return false
		}
	}
	return true
}

pub fn zstr_is_alphanumeric(zr_s string) bool {
	if zr_s.len == 0 {
		return false
	}
	for zr_c in zr_s {
		if !zascii_alpha(zr_c) && !zascii_digit(zr_c) {
			return false
		}
	}
	return true
}

pub fn zstr_is_printable(zr_s string) bool {
	if zr_s.len == 0 {
		return false
	}
	for zr_c in zr_s {
		if zr_c < 0x20 || zr_c > 0x7e {
			return false
		}
	}
	return true
}

// whether zr_p stands in zr_s at byte zr_at, ASCII case aside (the caller has checked the room)
fn zstr_eql_ic_at(zr_s string, zr_at int, zr_p string) bool {
	for zr_i in 0 .. zr_p.len {
		if zascii_lower(zr_s[zr_at + zr_i]) != zascii_lower(zr_p[zr_i]) {
			return false
		}
	}
	return true
}

pub fn zstr_starts_with_ic(zr_s string, zr_p string) bool {
	return zr_s.len >= zr_p.len && zstr_eql_ic_at(zr_s, 0, zr_p)
}

pub fn zstr_ends_with_ic(zr_s string, zr_p string) bool {
	return zr_s.len >= zr_p.len && zstr_eql_ic_at(zr_s, zr_s.len - zr_p.len, zr_p)
}

pub fn zstr_index_of_ic(zr_s string, zr_p string) ?i64 {
	mut zr_i := 0
	for zr_i + zr_p.len <= zr_s.len {
		if zstr_eql_ic_at(zr_s, zr_i, zr_p) {
			return i64(zr_i)
		}
		zr_i++
	}
	return none
}

pub fn zstr_contains_ic(zr_s string, zr_p string) bool {
	return !zis_none(zstr_index_of_ic(zr_s, zr_p))
}

// s.indexOfFrom(sub, start): the first place at or after byte `start`, or nil (a start
// past the end finds nothing; a negative one is the Zig route's failed cast)
pub fn zstr_index_of_from(zr_s string, zr_sub string, zr_start i64) ?i64 {
	if zr_start < 0 {
		zbr_panic('indexOfFrom: the start ${zr_start} is negative')
	}
	if zr_sub.len > zr_s.len {
		return none
	}
	zr_end := i64(zr_s.len - zr_sub.len)
	mut zr_i := zr_start
	for zr_i <= zr_end {
		if unsafe { vmemcmp(zr_s.str + int(zr_i), zr_sub.str, zr_sub.len) } == 0 {
			return zr_i
		}
		zr_i++
	}
	return none
}

// s.toIntBase(base): Zig's std.fmt.parseInt, and 0 where it fails -- a sign, digits of
// the base with `_` between them (never first or last), base 0 reading a 0b / 0o / 0x
// prefix; a digit the base does not have, an empty text and a value past an int are 0.
pub fn zstr_to_int_base(zr_text string, zr_base_in i64) i64 {
	if zr_base_in < 0 || zr_base_in > 255 {
		zbr_panic('toIntBase: the base ${zr_base_in} is not a byte (0..255)')
	}
	mut zr_s := zr_text
	mut zr_neg := false
	if zr_s.len == 0 {
		return 0
	}
	if zr_s[0] == `+` || zr_s[0] == `-` {
		zr_neg = zr_s[0] == `-`
		zr_s = zr_s[1..]
	}
	if zr_s.len == 0 {
		return 0
	}
	mut zr_base := u64(zr_base_in)
	if zr_base == 0 {
		zr_base = 10
		if zr_s.len > 2 && zr_s[0] == `0` {
			zr_p := zascii_lower(zr_s[1])
			if zr_p == `b` || zr_p == `o` || zr_p == `x` {
				zr_base = if zr_p == `b` { u64(2) } else if zr_p == `o` { u64(8) } else { u64(16) }
				zr_s = zr_s[2..]
			}
		}
	}
	if zr_s[0] == `_` || zr_s[zr_s.len - 1] == `_` {
		return 0
	}
	zr_limit := if zr_neg { u64(9223372036854775808) } else { u64(9223372036854775807) }
	mut zr_acc := u64(0)
	for zr_c in zr_s {
		if zr_c == `_` {
			continue
		}
		mut zr_d := u64(255)
		if zascii_digit(zr_c) {
			zr_d = u64(zr_c - `0`)
		} else if zascii_alpha(zr_c) {
			zr_d = u64(zascii_lower(zr_c) - `a`) + 10
		}
		if zr_d >= zr_base {
			return 0
		}
		if zr_acc > (zr_limit - zr_d) / zr_base {
			return 0
		}
		zr_acc = zr_acc * zr_base + zr_d
	}
	if zr_neg {
		if zr_acc == u64(9223372036854775808) {
			return i64(-9223372036854775807) - 1
		}
		return -i64(zr_acc)
	}
	return i64(zr_acc)
}

// s.tokenize(delims): the runs between any of the delimiter BYTES, the empty ones left out
pub fn zstr_tokenize(zr_s string, zr_delims string) &ZList[string] {
	mut zr_out := new_zlist[string]()
	mut zr_from := -1
	for zr_i in 0 .. zr_s.len {
		if zr_delims.index_u8(zr_s[zr_i]) >= 0 {
			if zr_from >= 0 {
				zr_out.items << zr_s[zr_from..zr_i]
				zr_from = -1
			}
		} else if zr_from < 0 {
			zr_from = zr_i
		}
	}
	if zr_from >= 0 {
		zr_out.items << zr_s[zr_from..]
	}
	return zr_out
}

// s.toHex(): two lower-case hex digits a byte; s.fromHex(): the bytes back, or nil for an
// odd length or a character that is no hex digit
pub fn zstr_to_hex(zr_s string) string {
	zr_digits := '0123456789abcdef'
	mut zr_out := []u8{cap: zr_s.len * 2}
	for zr_c in zr_s {
		zr_out << zr_digits[zr_c >> 4]
		zr_out << zr_digits[zr_c & 15]
	}
	return zr_out.bytestr()
}

fn zhex_val(zr_c u8) int {
	if zascii_digit(zr_c) {
		return int(zr_c - `0`)
	}
	zr_l := zascii_lower(zr_c)
	if zr_l >= `a` && zr_l <= `f` {
		return int(zr_l - `a`) + 10
	}
	return -1
}

pub fn zstr_from_hex(zr_s string) ?string {
	if zr_s.len % 2 != 0 {
		return none
	}
	mut zr_out := []u8{cap: zr_s.len / 2}
	for zr_i := 0; zr_i < zr_s.len; zr_i += 2 {
		zr_hi := zhex_val(zr_s[zr_i])
		zr_lo := zhex_val(zr_s[zr_i + 1])
		if zr_hi < 0 || zr_lo < 0 {
			return none
		}
		zr_out << u8(zr_hi * 16 + zr_lo)
	}
	return zr_out.bytestr()
}

pub fn zchar_is_alpha(zr_c rune) bool {
	return zr_c < 128 && zascii_alpha(u8(zr_c))
}

pub fn zchar_is_digit(zr_c rune) bool {
	return zr_c < 128 && zascii_digit(u8(zr_c))
}

pub fn zchar_is_whitespace(zr_c rune) bool {
	return zr_c == ` ` || (zr_c >= 9 && zr_c <= 13)
}

pub fn zchar_is_upper(zr_c rune) bool {
	return zr_c >= `A` && zr_c <= `Z`
}

pub fn zchar_is_lower(zr_c rune) bool {
	return zr_c >= `a` && zr_c <= `z`
}

pub fn zchar_to_upper(zr_c rune) rune {
	if zr_c >= `a` && zr_c <= `z` {
		return zr_c - 32
	}
	return zr_c
}

pub fn zchar_to_lower(zr_c rune) rune {
	if zr_c >= `A` && zr_c <= `Z` {
		return zr_c + 32
	}
	return zr_c
}

pub fn zstr_last_index_of(zr_s string, zr_sub string) i64 {
	return i64(zr_s.last_index(zr_sub) or { -1 })
}

pub fn zstr_try_int(zr_s string) ?i64 {
	return strconv.parse_int(zr_s, 10, 64) or { return none }
}

pub fn zstr_try_float(zr_s string) ?f64 {
	return strconv.atof64(zr_s) or { return none }
}

pub fn zstr_char_at(zr_s string, zr_i i64) string {
	return zr_s[int(zr_i)..int(zr_i + 1)]   // int bounds: an i64 bound panics in range under MSVC, with or without -prod (vlang/v#30352)
}

// `s[a..b]` and `s.substring(a, b)` on a str (GH-75): a bound that is wrong stops the
// program with the Zig route's words (_zbr_str_slice) -- the bounds as written and the
// length in bytes -- where V's own said `substr(1, 9) out of bounds (len=3) s=abc`. The
// sign test comes first, as there.
pub fn zstr_slice(zr_s string, zr_a i64, zr_b i64) string {
	if zr_a < 0 || zr_b < zr_a || zr_b > i64(zr_s.len) {
		zbr_panic('slice out of range: [${zr_a}..${zr_b}] (length ${zr_s.len})')
	}
	return zr_s[int(zr_a)..int(zr_b)]   // int bounds: vlang/v#30352, as above
}

// `s[i]` and `s.charAt(i)` on a str (GH-75): the byte at i, and out of range the Zig
// route's words for both (_zbr_at).
@[inline]
pub fn zstr_at(zr_s string, zr_i i64) u8 {
	if zr_i < 0 || zr_i >= i64(zr_s.len) {
		zbr_panic('index out of range: ${zr_i} (length ${zr_s.len})')
	}
	return zr_s[int(zr_i)]
}

pub fn zstr_split(zr_s string, zr_sep string) &ZList[string] {
	zr_parts := zr_s.split(zr_sep)
	if zr_regions.len > 0 {
		// the pieces are the block's too (a piece that IS the input -- V's split
		// hands the string itself back when the separator is absent -- is not
		// recorded again: its maker recorded it; an empty piece is V's static
		// '' -- is_lit -- and freeing it is an access violation under -gc none,
		// where no GC_base stands guard: seen on the first full run)
		for zr_p in zr_parts {
			if zr_p.str != zr_s.str && zr_p.is_lit == 0 {
				zr_rec(zr_k_str, zr_p.str)
			}
		}
	}
	return zr_l(&ZList[string]{
		items: zr_parts
	})
}

pub fn zstr_lines(zr_s string) &ZList[string] {
	zr_parts := zr_s.split_into_lines()
	if zr_regions.len > 0 {
		for zr_p in zr_parts {
			if zr_p.str != zr_s.str && zr_p.is_lit == 0 {
				zr_rec(zr_k_str, zr_p.str)
			}
		}
	}
	return zr_l(&ZList[string]{
		items: zr_parts
	})
}

pub fn zstr_pad_left(zr_s string, zr_width i64, zr_pad string) string {
	mut zr_out := zr_s
	for i64(zr_out.len) < zr_width {
		zr_out = zr_pad + zr_out
	}
	return zr_out
}

pub fn zstr_pad_right(zr_s string, zr_width i64, zr_pad string) string {
	mut zr_out := zr_s
	for i64(zr_out.len) < zr_width {
		zr_out = zr_out + zr_pad
	}
	return zr_out
}

pub fn zstr_index_of(zr_s string, zr_sub string) i64 {
	return i64(zr_s.index(zr_sub) or { return -1 })
}

// ── BUG-703 / 712 / 713: a str that may not be UTF-8 (docs/design/str_invalid_utf8.md) ──
//
// The V half of the agreement (Opus and Fable, 2026-11-13); the Zig half is
// `_zbr_utf8_next` and its neighbours in stdlib_preamble.zig, and examples/v_poc_utf8.zbr
// diffs the two on every `gates.sh --v`. The rules, which must be the same on both routes:
//
//   - a char is a codepoint (a V rune), not a byte (until 2026-11-13 this route's chars()
//     yielded BYTES: "aéb" was four items here and three on the Zig route, BUG-712);
//   - a well-formed UTF-8 sequence (Unicode Table 3-7: no overlong, no encoded surrogate,
//     nothing above U+10FFFF) is one char, its codepoint;
//   - any other byte b is the ESCAPE CHAR U+DC00+b (U+DC80..U+DCFF), and decoding resumes
//     at the very next byte -- only the first byte of a failure is escaped, never a
//     maximal subpart (a truncated E2 82 is two escapes);
//   - a char becomes text as its UTF-8, and an escape char as its original byte, so
//     bytes -> chars -> bytes is the identity for EVERY byte string.
//
// Hand-written, not V's runes() / utf8 module: those are not known to reject overlongs and
// encoded surrogates, and accepting ED B3 BF as U+DCFF would write the single byte FF back,
// breaking the round trip and colliding with a literal FF. Nothing here panics on input.
const zr_esc_base = u32(0xDC00)

// One item of zr_s at byte zr_i (the caller keeps zr_i < zr_s.len): the char, and how many
// bytes it took.
fn zutf8_next(zr_s string, zr_i int) (rune, int) {
	zr_b0 := zr_s[zr_i]
	if zr_b0 < 0x80 {
		return rune(zr_b0), 1
	}
	// (length, the second byte's allowed range) by lead byte, per Table 3-7
	mut zr_n := 0
	mut zr_lo := u8(0x80)
	mut zr_hi := u8(0xBF)
	if zr_b0 >= 0xC2 && zr_b0 <= 0xDF {
		zr_n = 2
	} else if zr_b0 == 0xE0 {
		zr_n = 3
		zr_lo = 0xA0
	} else if (zr_b0 >= 0xE1 && zr_b0 <= 0xEC) || zr_b0 == 0xEE || zr_b0 == 0xEF {
		zr_n = 3
	} else if zr_b0 == 0xED {
		zr_n = 3
		zr_hi = 0x9F
	} else if zr_b0 == 0xF0 {
		zr_n = 4
		zr_lo = 0x90
	} else if zr_b0 >= 0xF1 && zr_b0 <= 0xF3 {
		zr_n = 4
	} else if zr_b0 == 0xF4 {
		zr_n = 4
		zr_hi = 0x8F
	}
	if zr_n == 0 || zr_i + zr_n > zr_s.len {
		return rune(zr_esc_base + u32(zr_b0)), 1
	}
	zr_b1 := zr_s[zr_i + 1]
	if zr_b1 < zr_lo || zr_b1 > zr_hi {
		return rune(zr_esc_base + u32(zr_b0)), 1
	}
	mut zr_cp := u32(zr_b0) & u32(0x07)
	if zr_n == 2 {
		zr_cp = u32(zr_b0) & u32(0x1F)
	} else if zr_n == 3 {
		zr_cp = u32(zr_b0) & u32(0x0F)
	}
	zr_cp = (zr_cp << 6) | u32(zr_b1 & 0x3F)
	for zr_k := 2; zr_k < zr_n; zr_k++ {
		zr_bk := zr_s[zr_i + zr_k]
		if zr_bk < 0x80 || zr_bk > 0xBF {
			return rune(zr_esc_base + u32(zr_b0)), 1
		}
		zr_cp = (zr_cp << 6) | u32(zr_bk & 0x3F)
	}
	return rune(zr_cp), zr_n
}

// `s.chars()`: the items, as a list.
pub fn zstr_chars(zr_s string) &ZList[rune] {
	mut zr_items := []rune{cap: zr_s.len}
	mut zr_i := 0
	for zr_i < zr_s.len {
		zr_c, zr_n := zutf8_next(zr_s, zr_i)
		zr_items << zr_c
		zr_i += zr_n
	}
	return zlist_of[rune](zr_items)
}

// The bytes a char stands for (at most four). TOTAL over every value a rune can hold: an
// escape char is its original byte; a scalar is its UTF-8; any other surrogate, and
// anything from 0x110000 up, gets the generalized three- or four-byte form (unreachable
// from a program today: the lexer refuses those literals and there is no int-to-char
// conversion). Never U+FFFD, never a panic.
fn zchar_bytes(zr_c rune) []u8 {
	zr_v := u32(zr_c)
	if zr_v >= 0xDC80 && zr_v <= 0xDCFF {
		return [u8(zr_v - zr_esc_base)]
	}
	if zr_v < 0x80 {
		return [u8(zr_v)]
	}
	if zr_v < 0x800 {
		return [u8(0xC0 | (zr_v >> 6)), u8(0x80 | (zr_v & 0x3F))]
	}
	if zr_v < 0x10000 {
		return [u8(0xE0 | (zr_v >> 12)), u8(0x80 | ((zr_v >> 6) & 0x3F)), u8(0x80 | (zr_v & 0x3F))]
	}
	return [u8(0xF0 | ((zr_v >> 18) & 0x07)), u8(0x80 | ((zr_v >> 12) & 0x3F)), u8(0x80 | ((zr_v >> 6) & 0x3F)),
		u8(0x80 | (zr_v & 0x3F))]
}

// `c.toString()`, `"${c}"`, `print(c)`: the char's text.
pub fn zchar_str(zr_c rune) string {
	return zchar_bytes(zr_c).bytestr()
}

// `c.escapedByte()`: the original byte for an escape char, nil for a real char.
pub fn zchar_escaped_byte(zr_c rune) ?i64 {
	zr_v := u32(zr_c)
	if zr_v >= 0xDC80 && zr_v <= 0xDCFF {
		return i64(zr_v - zr_esc_base)
	}
	return none
}

// `"ab" * n`: the string n times over (the Zig route's _str_repeat). A negative count is a
// trap there (an @intCast to usize), so it is one here: V's own repeat() answers '' for it.
pub fn zstr_repeat(zr_s string, zr_n i64) string {
	if zr_n < 0 {
		zbr_panic('a string repeated a negative number of times: ${zr_n}')
	}
	return zr_s.repeat(int(zr_n))
}

// `s.codePointCount()`: the number of items chars() yields.
pub fn zstr_cp_count(zr_s string) i64 {
	mut zr_count := i64(0)
	mut zr_i := 0
	for zr_i < zr_s.len {
		_, zr_n := zutf8_next(zr_s, zr_i)
		zr_i += zr_n
		zr_count++
	}
	return zr_count
}

// `s.isValidUtf8()`: no item is an escape. (Not V's utf8.validate_str: the answer has to
// be the decoder's own, or a string could be "valid" and still decode to escapes.)
pub fn zstr_is_valid_utf8(zr_s string) bool {
	mut zr_i := 0
	for zr_i < zr_s.len {
		if zr_s[zr_i] < 0x80 {
			zr_i++
			continue
		}
		zr_c, zr_n := zutf8_next(zr_s, zr_i)
		if u32(zr_c) >= 0xDC80 && u32(zr_c) <= 0xDCFF {
			return false
		}
		zr_i += zr_n
	}
	return true
}

// `s.toValidUtf8()`: the named lossy conversion, for display. One U+FFFD per ESCAPED
// BYTE (not per maximal subpart, so it differs from a browser on a truncated sequence);
// the result has as many items as the input. A valid string comes back as itself.
pub fn zstr_to_valid_utf8(zr_s string) string {
	if zstr_is_valid_utf8(zr_s) {
		return zr_s
	}
	mut zr_out := []u8{cap: zr_s.len + 8}
	mut zr_i := 0
	for zr_i < zr_s.len {
		zr_c, zr_n := zutf8_next(zr_s, zr_i)
		if u32(zr_c) >= 0xDC80 && u32(zr_c) <= 0xDCFF {
			zr_out << [u8(0xEF), 0xBF, 0xBD]
		} else {
			for zr_k := 0; zr_k < zr_n; zr_k++ {
				zr_out << zr_s[zr_i + zr_k]
			}
		}
		zr_i += zr_n
	}
	return zr_out.bytestr()
}

// `s.reverse()`: by item, each item's bytes kept in order (the Zig route's _str_reverse,
// BUG-234). V's own string.reverse() reverses bytes, which shreds every multi-byte char.
pub fn zstr_reverse(zr_s string) string {
	if zr_s.len == 0 {
		return ''
	}
	mut zr_out := []u8{len: zr_s.len}
	mut zr_end := zr_s.len
	mut zr_i := 0
	for zr_i < zr_s.len {
		_, zr_n := zutf8_next(zr_s, zr_i)
		zr_end -= zr_n
		for zr_k := 0; zr_k < zr_n; zr_k++ {
			zr_out[zr_end + zr_k] = zr_s[zr_i + zr_k]
		}
		zr_i += zr_n
	}
	return zr_out.bytestr()
}

// `s.upper()` / `s.lower()`: ASCII letters only, byte by byte, as the Zig route's
// std.ascii does. V's to_upper() goes through runes for a string that is not pure ASCII:
// it would change "é" (the Zig route does not) and re-encode bytes that are not UTF-8.
pub fn zstr_upper(zr_s string) string {
	mut zr_out := zr_s.bytes()
	for zr_i, zr_b in zr_out {
		if zr_b >= `a` && zr_b <= `z` {
			zr_out[zr_i] = zr_b - 32
		}
	}
	return zr_out.bytestr()
}

pub fn zstr_lower(zr_s string) string {
	mut zr_out := zr_s.bytes()
	for zr_i, zr_b in zr_out {
		if zr_b >= `A` && zr_b <= `Z` {
			zr_out[zr_i] = zr_b + 32
		}
	}
	return zr_out.bytestr()
}

// `s.center(width, pad)`: the Zig route's _pad_center -- widths count BYTES, the odd
// byte of padding goes on the right.
pub fn zstr_center(zr_s string, zr_width i64, zr_pad string) string {
	if i64(zr_s.len) >= zr_width || zr_pad.len == 0 {
		return zr_s
	}
	zr_total := int(zr_width) - zr_s.len
	zr_left := zr_total / 2
	return zr_pad[..1].repeat(zr_left) + zr_s + zr_pad[..1].repeat(zr_total - zr_left)
}

// The text of a hole with a format spec (CodeGenV.vSpecHole writes these calls; V's own
// interpolation knows no `>`, `<`, `^`, no fill and no space sign, and drops a spec that
// carries one without a word). test/v_format_specs_test.zbr compares them with the Zig route.
//
// zfmt_pad: zr_s padded to zr_width BYTES with the byte zr_fill, aligned by zr_kind (`<`, `>`
// or `^`; the odd byte of a centred pad goes on the right), as the Zig route's {s:*^8} pads.
pub fn zfmt_pad(zr_s string, zr_width i64, zr_kind rune, zr_fill u8) string {
	if i64(zr_s.len) >= zr_width {
		return zr_s
	}
	zr_total := int(zr_width) - zr_s.len
	zr_f := [zr_fill].bytestr()
	if zr_kind == `<` {
		return zr_s + zr_f.repeat(zr_total)
	}
	if zr_kind == `^` {
		zr_left := zr_total / 2
		return zr_f.repeat(zr_left) + zr_s + zr_f.repeat(zr_total - zr_left)
	}
	return zr_f.repeat(zr_total) + zr_s
}

// zfmt_zpad: the `0` flag over a number's text -- zeros to zr_width bytes AFTER a leading
// sign (`-005`, never `00-5`), the Zig route's _zbr_zpad (BUG-631).
pub fn zfmt_zpad(zr_s string, zr_width i64) string {
	if i64(zr_s.len) >= zr_width {
		return zr_s
	}
	zr_zeros := '0'.repeat(int(zr_width) - zr_s.len)
	if zr_s.len > 0 && (zr_s[0] == `-` || zr_s[0] == `+`) {
		return zr_s[..1] + zr_zeros + zr_s[1..]
	}
	return zr_zeros + zr_s
}

// zfmt_itext: a signed integer's text under a sign flag -- zr_sign is `-` (a sign only when
// negative), `+` or a space (written before a value that is not negative), the Zig route's
// _zbr_itext (BUG-725).
pub fn zfmt_itext(zr_x i64, zr_sign u8) string {
	if zr_x < 0 || zr_sign == `-` {
		return zr_x.str()
	}
	return [zr_sign].bytestr() + zr_x.str()
}

// (A float in a spec'd hole with no precision is zshow_f, the bare hole's text, since
// BUG-760; until then a zfmt_dtext here copied Zig's {d}, which wrote "2" for 2.0.)

// zfmt_radix: an integer's bits in base 16, 8 or 2 (`x`, `X`, `o`, `b`), no prefix.
pub fn zfmt_radix(zr_x u64, zr_base int, zr_upper bool) string {
	if zr_x == 0 {
		return '0'
	}
	zr_digits := if zr_upper { '0123456789ABCDEF' } else { '0123456789abcdef' }
	mut zr_out := []u8{}
	mut zr_v := zr_x
	zr_b := u64(zr_base)
	for zr_v > 0 {
		zr_out << zr_digits[int(zr_v % zr_b)]
		zr_v = zr_v / zr_b
	}
	return zr_out.reverse().bytestr()
}

// `"${n:c}"` on an int: ONE BYTE, the int as `n.toUint8()` would take it (BUG-713: this
// route wrote the int as a codepoint, so 206 then 184 came out as "Î¸", four bytes, where
// the Zig route wrote the two bytes of "θ"). Out of 0..255 it traps with the Zig route's
// words. (The sized conversions themselves -- toUint8 and its siblings, BUG-534's family --
// are still unmapped on this route: this is their message, not their presence.)
pub fn zbyte_str(zr_n i64) string {
	if zr_n < 0 || zr_n > 255 {
		zbr_panic('integer conversion out of range: ${zr_n} does not fit in byte')
	}
	return [u8(zr_n)].bytestr()
}

// ── Math ───────────────────────────────────────────────────────────────────
pub fn zmath_clamp(zr_x f64, zr_lo f64, zr_hi f64) f64 {
	return math.min(math.max(zr_x, zr_lo), zr_hi)
}

// Math.clamp of three ints: an int, by the same rule
pub fn zmath_iclamp(zr_x i64, zr_lo i64, zr_hi i64) i64 {
	return math.min(math.max(zr_x, zr_lo), zr_hi)
}

// Math.gcd / lcm / isPowerOfTwo / wrap / popcount / clz / ctz, as the Zig route writes them
fn zmath_mag(zr_x i64, zr_what string) i64 {
	if zr_x == zmin_i64 {
		zbr_panic('integer overflow: Math.${zr_what} of the least int')
	}
	return if zr_x < 0 { -zr_x } else { zr_x }
}

pub fn zmath_gcd(zr_a i64, zr_b i64) i64 {
	mut zr_x := zmath_mag(zr_a, 'gcd')
	mut zr_y := zmath_mag(zr_b, 'gcd')
	for zr_y != 0 {
		zr_t := zr_y
		zr_y = zr_x % zr_y
		zr_x = zr_t
	}
	return zr_x
}

pub fn zmath_lcm(zr_a i64, zr_b i64) i64 {
	zr_x := zmath_mag(zr_a, 'lcm')
	zr_y := zmath_mag(zr_b, 'lcm')
	zr_g := zmath_gcd(zr_x, zr_y)
	if zr_g == 0 {
		return 0
	}
	return zmul(zr_x / zr_g, zr_y)
}

pub fn zmath_is_pow2(zr_x i64) bool {
	return zr_x > 0 && (zr_x & (zr_x - 1)) == 0
}

// Math.wrap(x, m): the remainder with the divisor's sign (Zig's @mod), for a positive m
pub fn zmath_wrap(zr_x i64, zr_m i64) i64 {
	if zr_m <= 0 {
		zbr_panic('Math.wrap: the modulus ${zr_m} is not positive')
	}
	zr_r := zr_x % zr_m
	return if zr_r < 0 { zr_r + zr_m } else { zr_r }
}

pub fn zmath_fwrap(zr_x f64, zr_m f64) f64 {
	zr_a := math.fmod(zr_x, zr_m)
	if zr_x < 0 {
		return math.fmod(zr_a + zr_m, zr_m)
	}
	return zr_a
}

// Math.lerp(a, b, t): a + (b - a) * t as ONE fused multiply-add (Zig's std.math.lerp)
pub fn zmath_lerp(zr_a f64, zr_b f64, zr_t f64) f64 {
	return math.fma(zr_b - zr_a, zr_t, zr_a)
}

// GH-157: popcount / clz / ctz read an int as its 64-bit two's-complement pattern, as the
// Zig route does (a negative stopped here, "Math.popcount: -1 is negative", until
// 2026-12-23). A narrower signed argument is widened with its sign first, so an int8 -1
// has 64 bits set; an unsigned one reaches here by its value.
pub fn zmath_popcount(zr_x i64) i64 {
	return i64(bits.ones_count_64(u64(zr_x)))
}

pub fn zmath_clz(zr_x i64) i64 {
	return i64(bits.leading_zeros_64(u64(zr_x)))
}

pub fn zmath_ctz(zr_x i64) i64 {
	return i64(bits.trailing_zeros_64(u64(zr_x)))
}

pub fn zmath_round(zr_x f64) f64 {
	return math.round(zr_x)
}

// ── Progress ────────────────────────────────────────────
// Progress.bar(total, label): tick() counts one step, done() ends the bar. Drawn on
// standard error when that is a terminal ("label 3/5", redrawn in place, wiped by done)
// and nowhere else: the Zig route's std.Progress draws nothing off a terminal either, so
// a program's output is the same on both routes wherever it can be compared. A total
// below zero is zero, as there. Two names for one bar are one bar.
@[heap]
pub struct ZProgressBar {
mut:
	total i64
	seen  i64
	label string
	live  bool
	width int
}

pub fn new_zprogress_bar(zr_total i64, zr_label string) &ZProgressBar {
	mut zr_b := &ZProgressBar{
		total: if zr_total < 0 { i64(0) } else { zr_total }
		label: zr_label
		live:  os.is_atty(2) > 0
	}
	zr_b.draw()
	return zr_b
}

fn (mut zr_b ZProgressBar) draw() {
	if !zr_b.live {
		return
	}
	zr_text := if zr_b.total > 0 {
		'${zr_b.label} ${zr_b.seen}/${zr_b.total}'
	} else {
		'${zr_b.label} ${zr_b.seen}'
	}
	zr_pad := if zr_b.width > zr_text.len { ' '.repeat(zr_b.width - zr_text.len) } else { '' }
	eprint('\r' + zr_text + zr_pad)
	zr_b.width = zr_text.len
}

pub fn (mut zr_b ZProgressBar) tick() {
	zr_b.seen++
	zr_b.draw()
}

pub fn (mut zr_b ZProgressBar) done() {
	if zr_b.live {
		eprint('\r' + ' '.repeat(zr_b.width) + '\r')
	}
	zr_b.live = false
}

// ── Reflect ─────────────────────────────────────────────
// Reflect's answers are written by the emitter (a class's name, its fields, their types);
// these two evaluate the value asked about and hand the answer on.
pub fn zreflect_str[T](zr_x T, zr_s string) string {
	return zr_s
}

pub fn zreflect_list[T](zr_x T, zr_l &ZList[string]) &ZList[string] {
	return zr_l
}

// ── Regex ───────────────────────────────────────────────
// The Zig runtime's Thompson NFA (stdlib_preamble.zig, "Thompson NFA regex engine") read line
// by line: the same parser (what `{` and a stray `)` mean, a group's number under `{n,m}`,
// the 100-copy bound without the `U` flag), the same two simulations (threads in priority
// order, an empty loop iteration ending its loop), the same bytes-not-runes view of a text.
// V's own `regex` module is another dialect with other answers, so none of it is used.
// What the Zig runtime stops on, this stops on in its words: more than 64 dangling exits
// ("regex: pattern too complex"), a class range written backwards and a 129th group
// ("integer overflow": a u8 that would wrap there).
const zr_rx_none = u32(0xFFFF_FFFF)
const zr_rx_hi = u32(0x8000_0000)
const zr_rx_slots = 20 // ten groups, an opening and a closing slot each

// a node's kind: the Zig runtime's _RNodeKind, in its order
const zr_rx_k_match = u8(0)
const zr_rx_k_lit = u8(1)
const zr_rx_k_dot = u8(2)
const zr_rx_k_cls = u8(3)
const zr_rx_k_split = u8(4)
const zr_rx_k_save = u8(5)
const zr_rx_k_bol = u8(6)
const zr_rx_k_eol = u8(7)
const zr_rx_k_wb = u8(8)

struct ZRxNode {
mut:
	kind u8
	c    u8
	bits []u8 // a class's 256 bits (32 bytes); empty on every other kind
	neg  bool
	slot u8
	out1 u32 = zr_rx_none
	out2 u32 = zr_rx_none
}

// a fragment under construction: where it starts, and its dangling exits (a node's out1,
// or with the high bit a split's out2; only patch reads that bit)
struct ZRxFrag {
mut:
	start u32
	outs  [64]u32
	n     int
}

fn zrx_one(zr_s u32, zr_d u32) ZRxFrag {
	mut zr_f := ZRxFrag{
		start: zr_s
	}
	zr_f.outs[0] = zr_d
	zr_f.n = 1
	return zr_f
}

fn zrx_merge(zr_a ZRxFrag, zr_b ZRxFrag) ZRxFrag {
	if zr_a.n + zr_b.n > 64 {
		zbr_panic('index out of bounds: index 64, len 64')
	}
	mut zr_f := ZRxFrag{
		start: zr_a.start
	}
	mut zr_i := 0
	for zr_k in 0 .. zr_a.n {
		zr_f.outs[zr_i] = zr_a.outs[zr_k]
		zr_i++
	}
	for zr_k in 0 .. zr_b.n {
		zr_f.outs[zr_i] = zr_b.outs[zr_k]
		zr_i++
	}
	zr_f.n = zr_i
	return zr_f
}

fn zrx_set_bit(mut zr_bits []u8, zr_ch u8) {
	zr_bits[int(zr_ch >> 3)] |= u8(1) << (zr_ch & 7)
}

fn zrx_get_bit(zr_bits []u8, zr_ch u8) bool {
	return (zr_bits[int(zr_ch >> 3)] >> (zr_ch & 7)) & 1 != 0
}

fn zrx_cls_match(zr_nd ZRxNode, zr_ch u8) bool {
	zr_h := zrx_get_bit(zr_nd.bits, zr_ch)
	return if zr_nd.neg { !zr_h } else { zr_h }
}

fn zrx_is_word(zr_ch u8) bool {
	return (zr_ch >= `a` && zr_ch <= `z`) || (zr_ch >= `A` && zr_ch <= `Z`)
		|| (zr_ch >= `0` && zr_ch <= `9`) || zr_ch == `_`
}

fn zrx_lower(zr_ch u8) u8 {
	return if zr_ch >= `A` && zr_ch <= `Z` { zr_ch + 32 } else { zr_ch }
}

fn zrx_upper(zr_ch u8) u8 {
	return if zr_ch >= `a` && zr_ch <= `z` { zr_ch - 32 } else { zr_ch }
}

// an escape inside or outside a class: \d \w \s and the three control letters by their
// lower-case letter; any other escaped byte is itself
fn zrx_set_esc(mut zr_bits []u8, zr_esc u8) {
	zr_low := zrx_lower(zr_esc)
	if zr_low == `d` {
		for zr_i := u8(`0`); zr_i <= `9`; zr_i++ {
			zrx_set_bit(mut zr_bits, zr_i)
		}
	} else if zr_low == `w` {
		for zr_i := u8(`a`); zr_i <= `z`; zr_i++ {
			zrx_set_bit(mut zr_bits, zr_i)
		}
		for zr_i := u8(`A`); zr_i <= `Z`; zr_i++ {
			zrx_set_bit(mut zr_bits, zr_i)
		}
		for zr_i := u8(`0`); zr_i <= `9`; zr_i++ {
			zrx_set_bit(mut zr_bits, zr_i)
		}
		zrx_set_bit(mut zr_bits, `_`)
	} else if zr_low == `s` {
		zrx_set_bit(mut zr_bits, ` `)
		zrx_set_bit(mut zr_bits, `\t`)
		zrx_set_bit(mut zr_bits, `\n`)
		zrx_set_bit(mut zr_bits, `\r`)
	} else if zr_low == `n` {
		zrx_set_bit(mut zr_bits, `\n`)
	} else if zr_low == `r` {
		zrx_set_bit(mut zr_bits, `\r`)
	} else if zr_low == `t` {
		zrx_set_bit(mut zr_bits, `\t`)
	} else {
		zrx_set_bit(mut zr_bits, zr_esc)
	}
}

// the pattern's reader
struct ZRxC {
mut:
	pat       string
	pos       int
	nodes     []ZRxNode
	n_caps    int
	unlimited bool
}

fn (mut zr_c ZRxC) add(zr_n ZRxNode) u32 {
	zr_c.nodes << zr_n
	return u32(zr_c.nodes.len - 1)
}

fn (mut zr_c ZRxC) patch(zr_f ZRxFrag, zr_t u32) {
	for zr_k in 0 .. zr_f.n {
		zr_o := zr_f.outs[zr_k]
		if zr_o & zr_rx_hi != 0 {
			zr_c.nodes[int(zr_o & u32(0x7FFF_FFFF))].out2 = zr_t
		} else {
			zr_c.nodes[int(zr_o)].out1 = zr_t
		}
	}
}

// the byte at the reader's place, -1 at the pattern's end
fn (mut zr_c ZRxC) peek() int {
	return if zr_c.pos < zr_c.pat.len { int(zr_c.pat[zr_c.pos]) } else { -1 }
}

fn (mut zr_c ZRxC) eat() int {
	if zr_c.pos < zr_c.pat.len {
		zr_c.pos++
		return int(zr_c.pat[zr_c.pos - 1])
	}
	return -1
}

fn (mut zr_c ZRxC) expect(zr_ch u8) bool {
	if zr_c.peek() == int(zr_ch) {
		zr_c.pos++
		return true
	}
	return false
}

fn (mut zr_c ZRxC) parse_class() []u8 {
	mut zr_bits := []u8{len: 32}
	for {
		zr_p := zr_c.peek()
		if zr_p < 0 || zr_p == int(`]`) {
			break
		}
		zr_ch := u8(zr_p)
		zr_c.pos++
		if zr_ch == `\\` {
			zr_e := zr_c.eat()
			if zr_e < 0 {
				break
			}
			zrx_set_esc(mut zr_bits, u8(zr_e))
		} else if zr_c.peek() == int(`-`) && zr_c.pos + 1 < zr_c.pat.len
			&& zr_c.pat[zr_c.pos + 1] != `]` {
			zr_c.pos++
			zr_h := zr_c.eat()
			zr_hi := if zr_h < 0 { zr_ch } else { u8(zr_h) }
			mut zr_i := zr_ch
			for {
				zrx_set_bit(mut zr_bits, zr_i)
				if zr_i == zr_hi {
					break
				}
				if zr_i == 255 {
					zbr_panic('integer overflow') // a range written backwards: the Zig runtime's u8 steps past 255
				}
				zr_i++
			}
		} else {
			zrx_set_bit(mut zr_bits, zr_ch)
		}
	}
	return zr_bits
}

// one atom; false when there is none at the reader's place (the end, `)` or `|`)
fn (mut zr_c ZRxC) parse_atom() (ZRxFrag, bool) {
	zr_p := zr_c.peek()
	if zr_p < 0 {
		return ZRxFrag{}, false
	}
	zr_ch := u8(zr_p)
	if zr_ch == `^` {
		zr_c.pos++
		zr_i := zr_c.add(ZRxNode{ kind: zr_rx_k_bol })
		return zrx_one(zr_i, zr_i), true
	}
	if zr_ch == `$` {
		zr_c.pos++
		zr_i := zr_c.add(ZRxNode{ kind: zr_rx_k_eol })
		return zrx_one(zr_i, zr_i), true
	}
	if zr_ch == `(` {
		zr_c.pos++
		// a group that keeps nothing: (?:...)
		if zr_c.peek() == int(`?`) && zr_c.pos + 1 < zr_c.pat.len && zr_c.pat[zr_c.pos + 1] == `:` {
			zr_c.pos += 2
			zr_in, zr_ok := zr_c.parse_alt()
			zr_c.expect(`)`)
			return zr_in, zr_ok
		}
		if zr_c.n_caps >= 128 {
			zbr_panic('integer overflow') // the Zig runtime's u8 slot, twice the group's number
		}
		zr_slot := u8(zr_c.n_caps * 2)
		zr_c.n_caps++
		zr_open := zr_c.add(ZRxNode{ kind: zr_rx_k_save, slot: zr_slot })
		zr_in, zr_ok := zr_c.parse_alt()
		if zr_ok {
			zr_shut := zr_c.add(ZRxNode{ kind: zr_rx_k_save, slot: zr_slot + 1 })
			zr_c.patch(zr_in, zr_shut)
			zr_c.expect(`)`)
			zr_c.nodes[int(zr_open)].out1 = zr_in.start
			return zrx_one(zr_open, zr_shut), true
		}
		zr_shut2 := zr_c.add(ZRxNode{ kind: zr_rx_k_save, slot: zr_slot + 1 })
		zr_c.nodes[int(zr_open)].out1 = zr_shut2
		zr_c.expect(`)`)
		return zrx_one(zr_open, zr_shut2), true
	}
	if zr_ch == `)` || zr_ch == `|` {
		return ZRxFrag{}, false
	}
	if zr_ch == `[` {
		zr_c.pos++
		zr_neg := zr_c.expect(`^`)
		zr_bits := zr_c.parse_class()
		zr_c.expect(`]`)
		zr_i := zr_c.add(ZRxNode{ kind: zr_rx_k_cls, bits: zr_bits, neg: zr_neg })
		return zrx_one(zr_i, zr_i), true
	}
	if zr_ch == `.` {
		zr_c.pos++
		zr_i := zr_c.add(ZRxNode{ kind: zr_rx_k_dot })
		return zrx_one(zr_i, zr_i), true
	}
	if zr_ch == `\\` {
		zr_c.pos++
		zr_e := zr_c.eat()
		if zr_e < 0 {
			return ZRxFrag{}, false
		}
		zr_esc := u8(zr_e)
		// \b and \B take no byte: a word's edge, or not one
		if zr_esc == `b` || zr_esc == `B` {
			zr_i := zr_c.add(ZRxNode{ kind: zr_rx_k_wb, neg: zr_esc == `B` })
			return zrx_one(zr_i, zr_i), true
		}
		mut zr_bits := []u8{len: 32}
		if zr_esc >= `A` && zr_esc <= `Z` {
			zrx_set_esc(mut zr_bits, zr_esc + 32)
			for zr_k in 0 .. 32 {
				zr_bits[zr_k] = ~zr_bits[zr_k]
			}
		} else {
			zrx_set_esc(mut zr_bits, zr_esc)
		}
		zr_i := zr_c.add(ZRxNode{ kind: zr_rx_k_cls, bits: zr_bits })
		return zrx_one(zr_i, zr_i), true
	}
	zr_c.pos++
	zr_i := zr_c.add(ZRxNode{ kind: zr_rx_k_lit, c: zr_ch })
	return zrx_one(zr_i, zr_i), true
}

fn (mut zr_c ZRxC) concat(zr_a ZRxFrag, zr_has bool, zr_b ZRxFrag) ZRxFrag {
	if !zr_has {
		return zr_b
	}
	zr_c.patch(zr_a, zr_b.start)
	return ZRxFrag{
		start: zr_a.start
		outs:  zr_b.outs
		n:     zr_b.n
	}
}

// `f?`: every exit of f stays an exit
fn (mut zr_c ZRxC) optional(zr_f ZRxFrag, zr_lazy bool) ZRxFrag {
	zr_sp := zr_c.add(ZRxNode{
		kind: zr_rx_k_split
		out1: if zr_lazy { zr_rx_none } else { zr_f.start }
		out2: if zr_lazy { zr_f.start } else { zr_rx_none }
	})
	mut zr_r := ZRxFrag{
		start: zr_sp
		outs:  zr_f.outs
		n:     zr_f.n
	}
	if zr_r.n >= 64 {
		zbr_panic('regex: pattern too complex')
	}
	zr_r.outs[zr_r.n] = if zr_lazy { zr_sp } else { zr_sp | zr_rx_hi }
	zr_r.n++
	return zr_r
}

// `f*` (from the split) and `f+` (from f). The split is marked a LOOP in its slot: 1 is
// greedy (it leaves on out2), 2 lazy (on out1), which the closures read (zrx_loop_exit).
fn (mut zr_c ZRxC) loop(zr_f ZRxFrag, zr_lazy bool, zr_from_loop bool) ZRxFrag {
	zr_sp := zr_c.add(ZRxNode{
		kind: zr_rx_k_split
		slot: if zr_lazy { u8(2) } else { u8(1) }
		out1: if zr_lazy { zr_rx_none } else { zr_f.start }
		out2: if zr_lazy { zr_f.start } else { zr_rx_none }
	})
	zr_c.patch(zr_f, zr_sp)
	mut zr_r := ZRxFrag{
		start: if zr_from_loop { zr_sp } else { zr_f.start }
	}
	zr_r.outs[0] = if zr_lazy { zr_sp } else { zr_sp | zr_rx_hi }
	zr_r.n = 1
	return zr_r
}

// the empty text: a save to a slot no group owns
fn (mut zr_c ZRxC) empty() ZRxFrag {
	zr_i := zr_c.add(ZRxNode{ kind: zr_rx_k_save, slot: 0xFF })
	return zrx_one(zr_i, zr_i)
}

fn (mut zr_c ZRxC) digits() u32 {
	mut zr_n := u32(0)
	for {
		zr_d := zr_c.peek()
		if zr_d < int(`0`) || zr_d > int(`9`) {
			break
		}
		zr_n = zr_n * 10 + u32(zr_d - int(`0`)) // wraps, as the Zig runtime's *% and +%
		zr_c.pos++
	}
	return zr_n
}

fn (mut zr_c ZRxC) parse_piece() (ZRxFrag, bool) {
	zr_atom_pos := zr_c.pos
	zr_caps0 := zr_c.n_caps
	zr_atom, zr_ok := zr_c.parse_atom()
	if !zr_ok {
		return ZRxFrag{}, false
	}
	zr_p := zr_c.peek()
	if zr_p < 0 {
		return zr_atom, true
	}
	zr_q := u8(zr_p)
	if zr_q == `*` || zr_q == `+` || zr_q == `?` {
		zr_c.pos++
		zr_lazy := zr_c.expect(`?`)
		if zr_q == `*` {
			return zr_c.loop(zr_atom, zr_lazy, true), true
		}
		if zr_q == `+` {
			return zr_c.loop(zr_atom, zr_lazy, false), true
		}
		return zr_c.optional(zr_atom, zr_lazy), true
	}
	if zr_q != `{` {
		return zr_atom, true
	}
	zr_c.pos++
	mut zr_n := zr_c.digits()
	mut zr_m := zr_n
	mut zr_unb := false
	if zr_c.expect(`,`) {
		if zr_c.peek() == int(`}`) {
			zr_unb = true
		} else {
			zr_m = zr_c.digits()
		}
	}
	zr_c.expect(`}`)
	zr_lazy := zr_c.expect(`?`)
	if !zr_c.unlimited {
		if zr_n > 100 {
			zr_n = 100
		}
		if zr_m > 100 {
			zr_m = 100
		}
	}
	if zr_m < zr_n {
		zr_m = zr_n
	}
	zr_after := zr_c.pos
	// x{n,m} is n copies of x, then m-n optional ones (x* when there is no m). Each copy is
	// the atom read again with the group counter put back, so a group keeps ONE number.
	mut zr_used := false
	mut zr_res := ZRxFrag{}
	mut zr_has := false
	zr_copies := zr_n + if zr_unb { u32(1) } else { zr_m - zr_n }
	for zr_k := u32(0); zr_k < zr_copies; zr_k++ {
		mut zr_x := zr_atom
		if zr_used {
			zr_c.pos = zr_atom_pos
			zr_c.n_caps = zr_caps0
			zr_y, zr_yok := zr_c.parse_atom()
			if !zr_yok {
				break
			}
			zr_x = zr_y
			zr_c.pos = zr_after
		}
		zr_used = true
		if zr_k < zr_n {
			zr_res = zr_c.concat(zr_res, zr_has, zr_x)
		} else if zr_unb {
			zr_l := zr_c.loop(zr_x, zr_lazy, true)
			zr_res = zr_c.concat(zr_res, zr_has, zr_l)
		} else {
			zr_o := zr_c.optional(zr_x, zr_lazy)
			zr_res = zr_c.concat(zr_res, zr_has, zr_o)
		}
		zr_has = true
	}
	if zr_has {
		return zr_res, true
	}
	return zr_c.empty(), true // x{0}: the empty text
}

fn (mut zr_c ZRxC) parse_cat() (ZRxFrag, bool) {
	mut zr_res, zr_ok := zr_c.parse_piece()
	if !zr_ok {
		return ZRxFrag{}, false
	}
	for {
		zr_next, zr_nok := zr_c.parse_piece()
		if !zr_nok {
			break
		}
		zr_c.patch(zr_res, zr_next.start)
		zr_res = ZRxFrag{
			start: zr_res.start
			outs:  zr_next.outs
			n:     zr_next.n
		}
	}
	return zr_res, true
}

// (GH-164: an empty alternative is the empty string. `(|a)` answered "nothing here" before
// the `|` was read, so the group misread the rest; `(a|)` dropped the empty side, so it
// meant `(a)`. As the Zig runtime's parseAlt.)
fn (mut zr_c ZRxC) parse_alt() (ZRxFrag, bool) {
	zr_left0, zr_ok := zr_c.parse_cat()
	if zr_c.peek() != int(`|`) {
		if !zr_ok {
			return ZRxFrag{}, false
		}
		return zr_left0, true
	}
	mut zr_left := zr_left0
	if !zr_ok {
		zr_left = zr_c.empty()
	}
	zr_c.pos++
	zr_right0, zr_rok := zr_c.parse_alt()
	mut zr_right := zr_right0
	if !zr_rok {
		zr_right = zr_c.empty()
	}
	zr_sp := zr_c.add(ZRxNode{ kind: zr_rx_k_split, out1: zr_left.start, out2: zr_right.start })
	return zrx_merge(ZRxFrag{
		start: zr_sp
		outs:  zr_left.outs
		n:     zr_left.n
	}, zr_right), true
}

// a compiled pattern (Zebra's Regex)
pub struct ZRegex {
	nodes       []ZRxNode
	start       u32
	ignore_case bool
	multiline   bool
	dot_all     bool
	n_caps      int
}

// Regex.compile(pattern, flags): i, m, s and U (no bound on a counted repeat); any other
// letter is passed over
pub fn zregex_compile(zr_pattern string, zr_flags string) ZRegex {
	mut zr_c := ZRxC{
		pat: zr_pattern
	}
	mut zr_ic := false
	mut zr_ml := false
	mut zr_da := false
	for zr_f in zr_flags {
		if zr_f == `i` {
			zr_ic = true
		} else if zr_f == `m` {
			zr_ml = true
		} else if zr_f == `s` {
			zr_da = true
		} else if zr_f == `U` {
			zr_c.unlimited = true
		}
	}
	zr_frag, zr_ok := zr_c.parse_alt()
	zr_mi := zr_c.add(ZRxNode{ kind: zr_rx_k_match })
	mut zr_start := zr_mi
	if zr_ok {
		zr_c.patch(zr_frag, zr_mi)
		zr_start = zr_frag.start
	}
	return ZRegex{
		nodes:       zr_c.nodes.clone()
		start:       zr_start
		ignore_case: zr_ic
		multiline:   zr_ml
		dot_all:     zr_da
		n_caps:      zr_c.n_caps
	}
}

// A loop iteration that took nothing ENDS the loop: inside one closure no byte is taken,
// so meeting a loop's split a second time means the path came round an empty iteration; it
// goes on at the loop's exit, at the priority of the path that got there.
fn zrx_loop_exit(zr_nd ZRxNode) (u32, bool) {
	if zr_nd.kind != zr_rx_k_split {
		return 0, false
	}
	if zr_nd.slot == 1 {
		return zr_nd.out2, true
	}
	if zr_nd.slot == 2 {
		return zr_nd.out1, true
	}
	return 0, false
}

// does the node take this byte?
fn (zr_re &ZRegex) step(zr_nd ZRxNode, zr_ch u8) bool {
	if zr_nd.kind == zr_rx_k_lit {
		return if zr_re.ignore_case { zrx_lower(zr_nd.c) == zrx_lower(zr_ch) } else { zr_nd.c == zr_ch }
	}
	if zr_nd.kind == zr_rx_k_dot {
		return if zr_re.dot_all { true } else { zr_ch != `\n` }
	}
	if zr_nd.kind == zr_rx_k_cls {
		if zr_re.ignore_case {
			return zrx_cls_match(zr_nd, zr_ch) || zrx_cls_match(zr_nd, zrx_lower(zr_ch))
				|| zrx_cls_match(zr_nd, zrx_upper(zr_ch))
		}
		return zrx_cls_match(zr_nd, zr_ch)
	}
	return false
}

// what holds at a place without taking a byte: a line's start, a line's end, a word's edge (or not one)
fn (zr_re &ZRegex) holds(zr_nd ZRxNode, zr_pos int, zr_in string) bool {
	if zr_nd.kind == zr_rx_k_bol {
		return zr_pos == 0 || (zr_re.multiline && zr_pos > 0 && zr_in[zr_pos - 1] == `\n`)
	}
	if zr_nd.kind == zr_rx_k_eol {
		return zr_pos == zr_in.len || (zr_re.multiline && zr_pos < zr_in.len && zr_in[zr_pos] == `\n`)
	}
	zr_pw := zr_pos > 0 && zrx_is_word(zr_in[zr_pos - 1])
	zr_cw := zr_pos < zr_in.len && zrx_is_word(zr_in[zr_pos])
	return (zr_pw != zr_cw) != zr_nd.neg
}

fn (zr_re &ZRegex) closure(mut zr_cur []u32, mut zr_vis []bool, zr_idx u32, zr_pos int, zr_in string) {
	if zr_idx == zr_rx_none || zr_idx >= u32(zr_re.nodes.len) {
		return
	}
	zr_nd := zr_re.nodes[int(zr_idx)]
	if zr_vis[int(zr_idx)] && zr_nd.kind != zr_rx_k_save {
		zr_ex, zr_has := zrx_loop_exit(zr_nd)
		if zr_has {
			zr_re.closure(mut zr_cur, mut zr_vis, zr_ex, zr_pos, zr_in)
		}
		return
	}
	zr_vis[int(zr_idx)] = true
	if zr_nd.kind == zr_rx_k_split {
		zr_re.closure(mut zr_cur, mut zr_vis, zr_nd.out1, zr_pos, zr_in)
		zr_re.closure(mut zr_cur, mut zr_vis, zr_nd.out2, zr_pos, zr_in)
	} else if zr_nd.kind == zr_rx_k_save {
		zr_re.closure(mut zr_cur, mut zr_vis, zr_nd.out1, zr_pos, zr_in)
	} else if zr_nd.kind == zr_rx_k_bol || zr_nd.kind == zr_rx_k_eol || zr_nd.kind == zr_rx_k_wb {
		if zr_re.holds(zr_nd, zr_pos, zr_in) {
			zr_re.closure(mut zr_cur, mut zr_vis, zr_nd.out1, zr_pos, zr_in)
		}
	} else {
		zr_cur << zr_idx
	}
}

// (the Zig runtime's _RMode) first: the first match by priority. any: the furthest end any
// path reaches (Regex.match). first_nonempty: the first match, by priority, that consumes
// something -- what Python tries after an empty match before stepping on (GH-164).
const zr_rx_m_first = 0
const zr_rx_m_any = 1
const zr_rx_m_first_nonempty = 2

// Where a match begun at zr_from ends, -1 when there is none. Leftmost-first: the threads
// run in priority order and a thread that matches drops every lower one. In the mode any
// nothing is dropped and the furthest end any path reached is the answer. In the mode
// first_nonempty a match that ends where it began is passed over, and the threads below it
// still step.
fn (zr_re &ZRegex) match_at(zr_in string, zr_from int, zr_mode int) int {
	mut zr_cur := []u32{}
	mut zr_vis := []bool{len: zr_re.nodes.len}
	zr_re.closure(mut zr_cur, mut zr_vis, zr_re.start, zr_from, zr_in)
	mut zr_last := -1
	mut zr_pos := zr_from
	for zr_cur.len > 0 {
		mut zr_nxt := []u32{cap: zr_cur.len + 4}
		for zr_k in 0 .. zr_vis.len {
			zr_vis[zr_k] = false
		}
		for zr_si in zr_cur {
			zr_nd := zr_re.nodes[int(zr_si)]
			if zr_nd.kind == zr_rx_k_match {
				if zr_mode == zr_rx_m_first_nonempty && zr_pos == zr_from {
					continue
				}
				zr_last = zr_pos
				if zr_mode != zr_rx_m_any {
					break
				}
				continue
			}
			if zr_pos < zr_in.len && zr_re.step(zr_nd, zr_in[zr_pos]) {
				zr_re.closure(mut zr_nxt, mut zr_vis, zr_nd.out1, zr_pos + 1, zr_in)
			}
		}
		if zr_pos >= zr_in.len {
			break
		}
		unsafe {
			zr_cur = zr_nxt
		}
		zr_pos++
	}
	return zr_last
}

// re.match(s): some path takes ALL of s
pub fn zregex_match(zr_re ZRegex, zr_in string) bool {
	return zr_re.match_at(zr_in, 0, zr_rx_m_any) == zr_in.len
}

// re.test(s): the pattern matches somewhere in s (an empty match counts)
pub fn zregex_test(zr_re ZRegex, zr_in string) bool {
	for zr_i := 0; zr_i <= zr_in.len; zr_i++ {
		if zr_re.match_at(zr_in, zr_i, zr_rx_m_first) >= 0 {
			return true
		}
	}
	return false
}

pub fn zregex_find(zr_re ZRegex, zr_in string) string {
	for zr_i := 0; zr_i <= zr_in.len; zr_i++ {
		zr_e := zr_re.match_at(zr_in, zr_i, zr_rx_m_first)
		if zr_e >= 0 {
			return zr_in[zr_i..zr_e]
		}
	}
	return ''
}

pub fn zregex_find_all(zr_re ZRegex, zr_in string) &ZList[string] {
	mut zr_out := []string{}
	mut zr_i := 0
	// `<=`: the end of the input is a place a match is tried (GH-164, with replace): `b*` on
	// "abbc" finds "", "bb", "", "" as Python's re.findall does
	for zr_i <= zr_in.len {
		zr_e := zr_re.match_at(zr_in, zr_i, zr_rx_m_first)
		if zr_e >= 0 {
			zr_out << zr_in[zr_i..zr_e]
			if zr_e > zr_i {
				zr_i = zr_e
				continue
			}
			// after an empty match, a match that consumes something at the same place comes
			// next, as in Python: `(a|b??)+` on "aab" is "aa", "", "b", ""
			zr_e2 := zr_re.match_at(zr_in, zr_i, zr_rx_m_first_nonempty)
			if zr_e2 >= 0 {
				zr_out << zr_in[zr_i..zr_e2]
				zr_i = zr_e2
				continue
			}
			zr_i++
		} else {
			zr_i++
		}
	}
	return zlist_of[string](zr_out)
}

// re.split(s): the pieces BETWEEN matches (the first and the last may be empty); no match,
// the whole text as one piece
pub fn zregex_split(zr_re ZRegex, zr_in string) &ZList[string] {
	mut zr_out := []string{}
	mut zr_start := 0
	mut zr_i := 0
	for zr_i < zr_in.len {
		zr_e := zr_re.match_at(zr_in, zr_i, zr_rx_m_first)
		if zr_e > zr_i {
			zr_out << zr_in[zr_start..zr_i]
			zr_start = zr_e
			zr_i = zr_e
		} else {
			zr_i++
		}
	}
	zr_out << zr_in[zr_start..]
	return zlist_of[string](zr_out)
}

pub fn zregex_replace(zr_re ZRegex, zr_in string, zr_sub string) string {
	// (GH-164: an empty match keeps the byte it steps over, and the end of the input is a place
	// a match is tried, as Python's re.sub does: `b*` on "abbc" with "_" is "_a__c_". It
	// dropped that byte and never tried the end, "___".)
	mut zr_out := []u8{cap: zr_in.len}
	mut zr_i := 0
	for zr_i <= zr_in.len {
		zr_e := zr_re.match_at(zr_in, zr_i, zr_rx_m_first)
		if zr_e >= 0 {
			zr_out << zr_sub.bytes()
			if zr_e > zr_i {
				zr_i = zr_e
				continue
			}
			// (after an empty match, the match at the same place that consumes something)
			zr_e2 := zr_re.match_at(zr_in, zr_i, zr_rx_m_first_nonempty)
			if zr_e2 >= 0 {
				zr_out << zr_sub.bytes()
				zr_i = zr_e2
				continue
			}
			if zr_i < zr_in.len {
				zr_out << zr_in[zr_i]
			}
			zr_i++
		} else {
			if zr_i == zr_in.len {
				break
			}
			zr_out << zr_in[zr_i]
			zr_i++
		}
	}
	return zr_out.bytestr()
}

// a thread's record of where each group opened and closed, -1 where it has not
struct ZRxSaves {
mut:
	s [20]int
}

struct ZRxThread {
	state u32
	saves ZRxSaves
}

fn zrx_no_saves() ZRxSaves {
	mut zr_s := ZRxSaves{}
	for zr_k in 0 .. zr_rx_slots {
		zr_s.s[zr_k] = -1
	}
	return zr_s
}

// the closure again, each thread carrying its saves; first wins
fn (zr_re &ZRegex) closure_s(mut zr_cur []ZRxThread, mut zr_vis []bool, zr_state u32, zr_saves ZRxSaves, zr_pos int, zr_in string) {
	if zr_state == zr_rx_none || zr_state >= u32(zr_re.nodes.len) {
		return
	}
	zr_nd := zr_re.nodes[int(zr_state)]
	if zr_vis[int(zr_state)] && zr_nd.kind != zr_rx_k_save {
		zr_ex, zr_has := zrx_loop_exit(zr_nd)
		if zr_has {
			zr_re.closure_s(mut zr_cur, mut zr_vis, zr_ex, zr_saves, zr_pos, zr_in)
		}
		return
	}
	zr_vis[int(zr_state)] = true
	if zr_nd.kind == zr_rx_k_split {
		zr_re.closure_s(mut zr_cur, mut zr_vis, zr_nd.out1, zr_saves, zr_pos, zr_in)
		zr_re.closure_s(mut zr_cur, mut zr_vis, zr_nd.out2, zr_saves, zr_pos, zr_in)
	} else if zr_nd.kind == zr_rx_k_save {
		mut zr_ns := zr_saves
		if int(zr_nd.slot) < zr_rx_slots {
			zr_ns.s[int(zr_nd.slot)] = zr_pos
		}
		zr_re.closure_s(mut zr_cur, mut zr_vis, zr_nd.out1, zr_ns, zr_pos, zr_in)
	} else if zr_nd.kind == zr_rx_k_bol || zr_nd.kind == zr_rx_k_eol || zr_nd.kind == zr_rx_k_wb {
		if zr_re.holds(zr_nd, zr_pos, zr_in) {
			zr_re.closure_s(mut zr_cur, mut zr_vis, zr_nd.out1, zr_saves, zr_pos, zr_in)
		}
	} else {
		zr_cur << ZRxThread{
			state: zr_state
			saves: zr_saves
		}
	}
}

// the priority walk of match_at, each thread's saves with it: the groups a backtracking
// engine would report
fn (zr_re &ZRegex) match_saves(zr_in string, zr_from int) (ZRxSaves, bool) {
	mut zr_cur := []ZRxThread{}
	mut zr_vis := []bool{len: zr_re.nodes.len}
	zr_re.closure_s(mut zr_cur, mut zr_vis, zr_re.start, zrx_no_saves(), zr_from, zr_in)
	mut zr_last := ZRxSaves{}
	mut zr_found := false
	mut zr_pos := zr_from
	for zr_cur.len > 0 {
		mut zr_nxt := []ZRxThread{cap: zr_cur.len + 4}
		for zr_k in 0 .. zr_vis.len {
			zr_vis[zr_k] = false
		}
		for zr_t in zr_cur {
			zr_nd := zr_re.nodes[int(zr_t.state)]
			if zr_nd.kind == zr_rx_k_match {
				zr_last = zr_t.saves
				zr_found = true
				break
			}
			if zr_pos < zr_in.len && zr_re.step(zr_nd, zr_in[zr_pos]) {
				zr_re.closure_s(mut zr_nxt, mut zr_vis, zr_nd.out1, zr_t.saves, zr_pos + 1, zr_in)
			}
		}
		if zr_pos >= zr_in.len {
			break
		}
		unsafe {
			zr_cur = zr_nxt
		}
		zr_pos++
	}
	return zr_last, zr_found
}

// re.groups(s): of the first match, ONE entry a group (ten at most), nil for a group that
// took no part in it ("" is a group that matched the empty text); no match, no entries
pub fn zregex_groups(zr_re ZRegex, zr_in string) &ZOptList[string] {
	mut zr_ng := zr_re.n_caps
	if zr_ng > zr_rx_slots / 2 {
		zr_ng = zr_rx_slots / 2
	}
	for zr_start := 0; zr_start <= zr_in.len; zr_start++ {
		zr_saves, zr_ok := zr_re.match_saves(zr_in, zr_start)
		if zr_ok {
			mut zr_out := []?string{cap: zr_ng}
			for zr_g in 0 .. zr_ng {
				zr_s := zr_saves.s[2 * zr_g]
				zr_e := zr_saves.s[2 * zr_g + 1]
				if zr_s >= 0 && zr_e >= zr_s {
					zr_out << ?string(zr_in[zr_s..zr_e])
				} else {
					zr_out << ?string(none)
				}
			}
			return zoptlist_of[string](zr_out)
		}
	}
	return zoptlist_of[string]([]?string{})
}

// ── Csv ─────────────────────────────────────────────────────────────────────
// Csv.parse's table: the rows as read, the first of them the header
pub struct ZCsvTable {
pub mut:
	data [][]string
}

// the Zig runtime's reader (_csv_parse), state for state: 0 at a field's start, 1 inside
// a bare field, 2 inside quotes, 3 after a quote met inside quotes. What it does with
// text RFC 4180 does not describe is the Zig route's: a character after a closing quote
// joins the same field, which goes on bare (GH-159; Python's csv reading); a carriage
// return outside quotes is dropped wherever it stands; a line with no field is no row.
// In state 0 a row that already has a field stands after a comma, so a line end there
// closes an empty field first (GH-159).
pub fn zcsv_parse(zr_src string) ZCsvTable {
	mut zr_rows := [][]string{}
	mut zr_row := []string{}
	mut zr_f := []u8{}
	mut zr_st := 0
	for zr_c in zr_src {
		match zr_st {
			0 {
				if zr_c == `"` {
					zr_st = 2
				} else if zr_c == `,` {
					zr_row << ''
				} else if zr_c == `\r` {
				} else if zr_c == `\n` {
					if zr_row.len > 0 {
						zr_row << ''
						zr_rows << zr_row
						zr_row = []string{}
					}
				} else {
					zr_f << zr_c
					zr_st = 1
				}
			}
			1 {
				if zr_c == `,` {
					zr_row << zr_f.bytestr()
					zr_f = []u8{}
					zr_st = 0
				} else if zr_c == `\r` {
				} else if zr_c == `\n` {
					zr_row << zr_f.bytestr()
					zr_f = []u8{}
					zr_rows << zr_row
					zr_row = []string{}
					zr_st = 0
				} else {
					zr_f << zr_c
				}
			}
			2 {
				if zr_c == `"` {
					zr_st = 3
				} else {
					zr_f << zr_c
				}
			}
			else {
				if zr_c == `"` {
					zr_f << zr_c
					zr_st = 2
				} else if zr_c == `,` {
					zr_row << zr_f.bytestr()
					zr_f = []u8{}
					zr_st = 0
				} else if zr_c == `\r` {
				} else if zr_c == `\n` {
					zr_row << zr_f.bytestr()
					zr_f = []u8{}
					zr_rows << zr_row
					zr_row = []string{}
					zr_st = 0
				} else {
					zr_f << zr_c
					zr_st = 1
				}
			}
		}
	}
	if zr_st != 0 {
		zr_row << zr_f.bytestr()
	} else if zr_row.len > 0 {
		zr_row << ''
	}
	if zr_row.len > 0 {
		zr_rows << zr_row
	}
	return ZCsvTable{
		data: zr_rows
	}
}

// a file that cannot be read is a table of no rows, as on the Zig route
pub fn zcsv_parse_file(zr_path string) ZCsvTable {
	zr_src := os.read_file(zr_path) or { return ZCsvTable{} }
	return zcsv_parse(zr_src)
}

pub fn (zr_t ZCsvTable) row_count() i64 {
	return i64(zr_t.data.len)
}

// the FIRST row's fields, whatever the other rows hold
pub fn (zr_t ZCsvTable) col_count() i64 {
	if zr_t.data.len > 0 {
		return i64(zr_t.data[0].len)
	}
	return 0
}

// a row handed out is the program's own list: adding to it leaves the table as read
fn zcsv_list(zr_r []string) &ZList[string] {
	return zlist_of[string](zr_r.clone())
}

pub fn (zr_t ZCsvTable) header() &ZList[string] {
	if zr_t.data.len > 0 {
		return zcsv_list(zr_t.data[0])
	}
	return new_zlist[string]()
}

// row 0 is the header; a negative index is 0, one past the end an empty list
pub fn (zr_t ZCsvTable) row(zr_n i64) &ZList[string] {
	zr_i := if zr_n < 0 { i64(0) } else { zr_n }
	if zr_i < zr_t.data.len {
		return zcsv_list(zr_t.data[int(zr_i)])
	}
	return new_zlist[string]()
}

pub fn (zr_t ZCsvTable) rows() &ZList[&ZList[string]] {
	mut zr_out := new_zlist[&ZList[string]]()
	for zr_r in zr_t.data {
		zr_out.add(zcsv_list(zr_r))
	}
	return zr_out
}

pub fn (zr_t ZCsvTable) data_rows() &ZList[&ZList[string]] {
	mut zr_out := new_zlist[&ZList[string]]()
	for zr_i, zr_r in zr_t.data {
		if zr_i > 0 {
			zr_out.add(zcsv_list(zr_r))
		}
	}
	return zr_out
}

// the field of zr_row under the header's FIRST column named zr_col; '' when the header
// names no such column or the row is shorter
pub fn (zr_t ZCsvTable) get(zr_row &ZList[string], zr_col string) string {
	if zr_t.data.len == 0 {
		return ''
	}
	for zr_i, zr_h in zr_t.data[0] {
		if zr_h == zr_col {
			if zr_i < zr_row.items.len {
				return zr_row.items[zr_i]
			}
			return ''
		}
	}
	return ''
}

// a CsvWriter is a reference, as a StringBuilder is (the Zig runtime's BUG-541)
@[heap]
pub struct ZCsvWriter {
pub mut:
	buf []u8
}

pub fn new_zcsv_writer() &ZCsvWriter {
	return &ZCsvWriter{}
}

// the Zig runtime's _csv_write_row: a field holding a comma, a quote, a carriage return
// or a line feed is quoted, its quotes doubled; every row ends CR LF
pub fn (mut zr_w ZCsvWriter) write_row(zr_row &ZList[string]) {
	for zr_i, zr_field in zr_row.items {
		if zr_i > 0 {
			zr_w.buf << u8(`,`)
		}
		if zr_field.index_any(',"\r\n') >= 0 {
			zr_w.buf << u8(`"`)
			for zr_c in zr_field {
				if zr_c == `"` {
					zr_w.buf << u8(`"`)
				}
				zr_w.buf << zr_c
			}
			zr_w.buf << u8(`"`)
		} else {
			zr_w.buf << zr_field.bytes()
		}
	}
	zr_w.buf << u8(`\r`)
	zr_w.buf << u8(`\n`)
}

// the text so far, a copy: a row written later does not grow a text built earlier
pub fn (zr_w &ZCsvWriter) build() string {
	return zr_w.buf.bytestr()
}

// ── Shell ───────────────────────────────────────────────────────────────────
// Shell.run(cmd): the text handed to the system's interpreter (`cmd /c` on Windows,
// `sh -c` elsewhere, as the Zig route's emitter writes it), run to its end; the answer is
// what it wrote to standard output followed by what it wrote to standard error, whatever
// it exited with
pub fn zshell_run(zr_cmd string) string {
	mut zr_argv := ['sh', '-c', zr_cmd]
	$if windows {
		zr_argv = ['cmd', '/c', zr_cmd]
	}
	zr_r := zsys_run(zlist_of[string](zr_argv))
	return zr_r.stdout + zr_r.stderr
}

// ── Log ─────────────────────────────────────────────────────────────────────
// The Zig runtime's _log_*: a level (0 debug, 1 info, 2 warn, 3 err; lines under it are
// not written; it starts at info), a stream (standard error unless setOutput("stdout")),
// a stamp (on unless timestamp(false): the second of the Unix clock), and for Log.json a
// file its lines are appended to.
__global (
	zr_log_level  int  = 1
	zr_log_stamps bool = true
	zr_log_stderr bool = true
	zr_log_file   string // Log.setFile's path; '' when none is set
)

// the second of the Unix clock (the clock DateTime.now's epoch_ms reads)
fn zlog_seconds() i64 {
	return time.now().unix_milli() / 1000
}

// one line: `[LEVEL] msg`, or `[LEVEL <seconds>] msg` with the stamp on; the level word is
// padded to five on the right (the Zig runtime's `{s:<5}`)
fn zlog_emit(zr_word string, zr_num int, zr_msg string) {
	if zr_num < zr_log_level {
		return
	}
	mut zr_pad := zr_word
	for zr_pad.len < 5 {
		zr_pad += ' '
	}
	mut zr_line := '[' + zr_pad + '] ' + zr_msg + '\n'
	if zr_log_stamps {
		zr_line = '[' + zr_pad + ' ' + zlog_seconds().str() + '] ' + zr_msg + '\n'
	}
	if zr_log_stderr {
		eprint(zr_line)
	} else {
		print(zr_line)
	}
}

pub fn zlog_debug(zr_msg string) {
	zlog_emit('DEBUG', 0, zr_msg)
}

pub fn zlog_info(zr_msg string) {
	zlog_emit('INFO', 1, zr_msg)
}

pub fn zlog_warn(zr_msg string) {
	zlog_emit('WARN', 2, zr_msg)
}

pub fn zlog_err(zr_msg string) {
	zlog_emit('ERR', 3, zr_msg)
}

pub fn zlog_set_level(zr_n int) {
	zr_log_level = zr_n
}

// Log.setLevel / Log.setOutput with the word held in a variable (zebra-language#156): the Zig
// runtime's _log_level_named / _log_output_named. A literal word is mapped by the emitter and
// an unknown literal refused by the checker; a word that is no level or no stream stops the
// program, naming it and the words there are.
pub fn zlog_level_named(zr_w string) int {
	if zr_w == 'debug' {
		return 0
	}
	if zr_w == 'info' {
		return 1
	}
	if zr_w == 'warn' {
		return 2
	}
	if zr_w == 'err' || zr_w == 'error' {
		return 3
	}
	zbr_panic('Log.setLevel: \'${zr_w}\' is not a level -- the levels are "debug", "info", "warn", "err" (or "error")')
}

pub fn zlog_output_named(zr_w string) bool {
	if zr_w == 'stdout' {
		return false
	}
	if zr_w == 'stderr' {
		return true
	}
	zbr_panic('Log.setOutput: \'${zr_w}\' is not a stream -- it is "stdout" or "stderr"')
}

pub fn zlog_set_output_stderr(zr_on bool) {
	zr_log_stderr = zr_on
}

pub fn zlog_timestamp(zr_on bool) {
	zr_log_stamps = zr_on
}

// Log.setFile(path): the file Log.json's lines are appended to from here on, made now when
// it is not there and never cut short; '' lets the file go. A path that cannot be opened
// sets none, without a word (as the Zig runtime's createFile `catch return`).
pub fn zlog_set_file(zr_path string) {
	zr_log_file = ''
	if zr_path.len == 0 {
		return
	}
	mut zr_f := os.open_append(zr_path) or { return }
	zr_f.close()
	zr_log_file = zr_path
}

// a text inside a JSON string as the Zig runtime's _log_json_esc writes it: the quote, the
// backslash, newline, return and tab escaped, every other byte as it is
fn zlog_json_esc(zr_s string) string {
	mut zr_out := []u8{cap: zr_s.len + 8}
	for zr_c in zr_s {
		match zr_c {
			`"` { zr_out << '\\"'.bytes() }
			`\\` { zr_out << '\\\\'.bytes() }
			`\n` { zr_out << '\\n'.bytes() }
			`\r` { zr_out << '\\r'.bytes() }
			`\t` { zr_out << '\\t'.bytes() }
			else { zr_out << zr_c }
		}
	}
	return zr_out.bytestr()
}

// Log.json(level, msg, data): one line `{"ts":<seconds>,"level":"..","msg":".."}`, with
// `,"data":".."` when data is not empty; the level is written as given. Whatever the level
// and the stream are set to, the line goes to standard error, and to Log.setFile's file
// too when one is set. (That is what the Zig runtime's _log_json is written to do; with a
// file set it writes nothing anywhere on Windows, torial/zebra-language#158.)
pub fn zlog_json(zr_level string, zr_msg string, zr_data string) {
	mut zr_line := '{"ts":' + zlog_seconds().str() + ',"level":"' + zr_level + '","msg":"' + zlog_json_esc(zr_msg)
	if zr_data.len > 0 {
		zr_line += '","data":"' + zlog_json_esc(zr_data)
	}
	zr_line += '"}\n'
	if zr_log_file.len > 0 {
		zlog_append(zr_log_file, zr_line)
	}
	eprint(zr_line)
}

fn zlog_append(zr_path string, zr_text string) {
	mut zr_f := os.open_append(zr_path) or { return }
	zr_f.write_string(zr_text) or {}
	zr_f.close()
}

// ── Uri ─────────────────────────────────────────────────────────────────────
// Uri.parse's result: the parts as they stand in the text (nothing decoded), the port 0
// when the text names none
pub struct ZUriResult {
pub mut:
	scheme string
	host   string
	path   string
	query  string
	port   i64
}

// a UriResult as text (print, a hole, toString(), an element of a printed container): the
// Zig route's `UriResult{scheme: "http", host: "h", path: "/p", query: "q", port: 8}`
pub fn zshow_uri(zr_u ZUriResult) string {
	return 'UriResult{scheme: ' + zshow_q_str(zr_u.scheme) + ', host: ' + zshow_q_str(zr_u.host) + ', path: ' +
		zshow_q_str(zr_u.path) + ', query: ' + zshow_q_str(zr_u.query) + ', port: ' + zr_u.port.str() + '}'
}

// a scheme as std.Uri reads one: an ASCII letter, then letters, digits, '+', '-' and '.'
fn zuri_scheme_ok(zr_s string) bool {
	if zr_s.len == 0 {
		return false
	}
	if !zr_s[0].is_letter() {
		return false
	}
	for zr_c in zr_s[1..] {
		if !(zr_c.is_letter() || zr_c.is_digit() || zr_c == `+` || zr_c == `-` || zr_c == `.`) {
			return false
		}
	}
	return true
}

// the first index at or after zr_from of any byte of zr_any; zr_s.len when there is none
fn zuri_find_any(zr_s string, zr_from int, zr_any string) int {
	for zr_i := zr_from; zr_i < zr_s.len; zr_i++ {
		if zr_any.index_u8(zr_s[zr_i]) >= 0 {
			return zr_i
		}
	}
	return zr_s.len
}

// a port's digits as Zig's std.fmt.parseInt(u16, text, 10) reads them, which is what the
// Zig route's parser calls: one sign may lead ('-' only before zeros), an underscore may
// stand between digits (not first or last), and the number fits sixteen bits; none for
// anything else, the empty text included
fn zuri_port(zr_s string) ?i64 {
	if zr_s.len == 0 {
		return none
	}
	mut zr_neg := false
	mut zr_d := zr_s
	if zr_s[0] == `+` {
		zr_d = zr_s[1..]
	} else if zr_s[0] == `-` {
		zr_neg = true
		zr_d = zr_s[1..]
	}
	if zr_d.len == 0 {
		return none
	}
	if zr_d[0] == `_` || zr_d[zr_d.len - 1] == `_` {
		return none
	}
	mut zr_acc := i64(0)
	for zr_c in zr_d {
		if zr_c == `_` {
			continue
		}
		if zr_c < `0` || zr_c > `9` {
			return none
		}
		zr_digit := i64(zr_c - `0`)
		if zr_neg {
			if zr_digit != 0 {
				return none
			}
			continue
		}
		zr_acc = zr_acc * 10 + zr_digit
		if zr_acc > 65535 {
			return none
		}
	}
	return zr_acc
}

// Uri.parse: the Zig route's parser is Zig's std.Uri.parse (0.17.1), and this is that
// function read line by line, since V's net.urllib decodes and refuses other texts. The
// scheme is what stands before the first ':'. After '//' comes the authority, up to the
// first '/', '?' or '#': the LAST '@' ends the user's part, a host in brackets runs to the
// last ']', and the last ':' outside both begins the port. The path runs to the first
// '?' or '#', the query from '?' to the first '#'. none for a text with no ':', a scheme
// that is not one, '//' with nothing after it but not a '/', a host of no bytes or of more
// than 254, an unclosed bracket, and a port that is not sixteen bits of digits.
pub fn zuri_parse(zr_text string) ?ZUriResult {
	zr_colon := zr_text.index_u8(`:`)
	if zr_colon < 0 {
		return none
	}
	zr_scheme := zr_text[..zr_colon]
	if !zuri_scheme_ok(zr_scheme) {
		return none
	}
	zr_rest := zr_text[zr_colon + 1..]
	mut zr_host := ''
	mut zr_port := i64(0)
	mut zr_i := 0
	if zr_rest.starts_with('//') {
		zr_i = zuri_find_any(zr_rest, 2, '/?#')
		zr_auth := zr_rest[2..zr_i]
		if zr_auth.len == 0 {
			if !zr_rest[2..].starts_with('/') {
				return none
			}
		} else {
			mut zr_start := 0
			zr_at := zr_auth.last_index_u8(`@`)
			if zr_at >= 0 {
				zr_start = zr_at + 1
			}
			// (the user's part alone, `user@`: no host, and the path begins after it)
			if zr_start < zr_auth.len {
				mut zr_end := zr_auth.len
				if zr_auth[zr_start] == `]` {
					return none
				}
				zr_lc := zr_auth.last_index_u8(`:`)
				if zr_auth[zr_start] == `[` {
					zr_rb := zr_auth.last_index_u8(`]`)
					if zr_rb < 0 {
						return none
					}
					zr_end = zr_rb + 1
					if zr_lc >= zr_end {
						zr_port = zuri_port(zr_auth[zr_lc + 1..]) or { return none }
					}
				} else if zr_lc >= zr_start {
					zr_end = zr_lc
					zr_port = zuri_port(zr_auth[zr_lc + 1..]) or { return none }
				}
				if zr_start >= zr_end {
					return none
				}
				zr_host = zr_auth[zr_start..zr_end]
				if zr_host.len > 254 {
					return none
				}
			}
		}
	}
	zr_path_start := zr_i
	zr_i = zuri_find_any(zr_rest, zr_path_start, '?#')
	zr_path := zr_rest[zr_path_start..zr_i]
	mut zr_query := ''
	if zr_i < zr_rest.len && zr_rest[zr_i] == `?` {
		zr_query = zr_rest[zr_i + 1..zuri_find_any(zr_rest, zr_i + 1, '#')]
	}
	return ZUriResult{
		scheme: zr_scheme
		host:   zr_host
		path:   zr_path
		query:  zr_query
		port:   zr_port
	}
}

// ── Mime ────────────────────────────────────────────────────────────────────
// Mime.fromExt: the type of an extension written with its dot, in lower case, as the Zig
// route's _mime_from_ext has it (the same pairs: tools/v_check.sh's mime row reads both
// files); any other text, another letter case and the empty text included, is
// 'application/octet-stream'
pub fn zmime_from_ext(zr_ext string) string {
	return match zr_ext {
		'.html' { 'text/html' }
		'.htm' { 'text/html' }
		'.css' { 'text/css' }
		'.js' { 'text/javascript' }
		'.mjs' { 'text/javascript' }
		'.ts' { 'text/typescript' }
		'.json' { 'application/json' }
		'.xml' { 'application/xml' }
		'.txt' { 'text/plain' }
		'.csv' { 'text/csv' }
		'.md' { 'text/markdown' }
		'.png' { 'image/png' }
		'.jpg' { 'image/jpeg' }
		'.jpeg' { 'image/jpeg' }
		'.gif' { 'image/gif' }
		'.svg' { 'image/svg+xml' }
		'.ico' { 'image/x-icon' }
		'.webp' { 'image/webp' }
		'.pdf' { 'application/pdf' }
		'.zip' { 'application/zip' }
		'.gz' { 'application/gzip' }
		'.tar' { 'application/x-tar' }
		'.mp3' { 'audio/mpeg' }
		'.mp4' { 'video/mp4' }
		'.wav' { 'audio/wav' }
		'.ogg' { 'audio/ogg' }
		'.webm' { 'video/webm' }
		'.wasm' { 'application/wasm' }
		'.ttf' { 'font/ttf' }
		'.woff' { 'font/woff' }
		'.woff2' { 'font/woff2' }
		else { 'application/octet-stream' }
	}
}

// Mime.toExt: the extension of a type, as the Zig route's _mime_to_ext has it; '' for a
// type the table does not carry (the fonts, the archives' x-tar, audio/ogg among them)
pub fn zmime_to_ext(zr_mime string) string {
	return match zr_mime {
		'text/html' { '.html' }
		'text/css' { '.css' }
		'text/javascript' { '.js' }
		'text/plain' { '.txt' }
		'text/csv' { '.csv' }
		'text/markdown' { '.md' }
		'application/json' { '.json' }
		'application/xml' { '.xml' }
		'application/pdf' { '.pdf' }
		'application/zip' { '.zip' }
		'application/gzip' { '.gz' }
		'application/wasm' { '.wasm' }
		'image/png' { '.png' }
		'image/jpeg' { '.jpg' }
		'image/gif' { '.gif' }
		'image/svg+xml' { '.svg' }
		'image/webp' { '.webp' }
		'audio/mpeg' { '.mp3' }
		'audio/wav' { '.wav' }
		'video/mp4' { '.mp4' }
		else { '' }
	}
}

// ── Terminal ────────────────────────────────────────────────────────────────
// Terminal.isTty: is standard output a terminal (false under a pipe or a file)
pub fn zterm_is_tty() bool {
	return os.is_atty(1) > 0
}

// the escape of one of Terminal's nine colour names; '' for any other word
fn zterm_ansi(zr_color string) string {
	return match zr_color {
		'red' { '\x1b[31m' }
		'green' { '\x1b[32m' }
		'yellow' { '\x1b[33m' }
		'blue' { '\x1b[34m' }
		'magenta' { '\x1b[35m' }
		'cyan' { '\x1b[36m' }
		'white' { '\x1b[37m' }
		'dim' { '\x1b[2m' }
		'bold' { '\x1b[1m' }
		else { '' }
	}
}

// Terminal.write / writeln with a colour, as the Zig route's _term_print: the colour's
// escape before the text and a reset after it only when standard output is a terminal and
// a colour word was given; the bare text otherwise (a pipe or a file never gets an escape)
pub fn zterm_print(zr_msg string, zr_color string, zr_newline bool) {
	if zr_color.len > 0 && zterm_is_tty() {
		print(zterm_ansi(zr_color) + zr_msg + '\x1b[0m')
	} else {
		print(zr_msg)
	}
	if zr_newline {
		print('\n')
	}
}

// ── File / Path (over V's os) ──────────────────────────────────────────────
// GH-171: the empty path names nothing -- exists / isFile / isDir / Dir.exists false, size -1,
// modtime nil. Written at each call, not left to what the system answers for "" (Windows'
// NT calls resolve an empty name against the working directory's handle: the Zig route's
// defect, which emptied a working directory through Dir.deleteAll("")).
pub fn zfile_exists(zr_p string) bool {
	return zr_p != '' && os.exists(zr_p)
}

// File.isDir and Dir.exists
pub fn zpath_is_dir(zr_p string) bool {
	return zr_p != '' && os.is_dir(zr_p)
}

pub fn zfile_read(zr_p string) string {
	return os.read_file(zr_p) or { '' }
}

pub fn zfile_write(zr_p string, zr_text string) {
	os.write_file(zr_p, zr_text) or { eprintln('zebra: File.write ${zr_p}: ${err}') }
}

pub fn zfile_append(zr_p string, zr_text string) {
	mut zr_f := os.open_append(zr_p) or {
		eprintln('zebra: File.append ${zr_p}: ${err}')
		return
	}
	zr_f.write_string(zr_text) or { eprintln('zebra: File.append ${zr_p}: ${err}') }
	zr_f.close()
}

pub fn zfile_list_dir(zr_p string) &ZList[string] {
	return &ZList[string]{
		items: zr_list_names('File.listDir', zr_p)
	}
}

// Path.dirname / basename / ext / stem, as Zig's std.fs.path: a path is a root (a leading
// separator; on Windows also a drive `C:` with the separator after it when there is one, a
// UNC `\\server\share\`, a device `\\.\`) and the components after it. dirname is the
// path up to the end of the component before the last, the root when there is only one,
// and "" when there is nothing above ("file.txt", "/", "C:\"): V's os.dir answered ".".
// basename is the last component ("" for a bare root). A separator is `/`, and on Windows
// `\` too.
@[inline]
fn zpath_sep(zr_c u8) bool {
	return zr_c == `/` || (zos_windows() && zr_c == `\\`)
}

fn zos_windows() bool {
	$if windows {
		return true
	}
	return false
}

fn zpath_root_len(zr_p string) int {
	if zr_p.len == 0 {
		return 0
	}
	if !zos_windows() {
		return if zr_p[0] == `/` { 1 } else { 0 }
	}
	if zr_p.len >= 2 && zpath_sep(zr_p[0]) && zpath_sep(zr_p[1]) {
		if zr_p.len >= 3 && (zr_p[2] == `.` || zr_p[2] == `?`) && (zr_p.len == 3 || zpath_sep(zr_p[3])) {
			return if zr_p.len < 4 { zr_p.len } else { 4 }
		}
		mut zr_i := 2
		for zr_i < zr_p.len && !zpath_sep(zr_p[zr_i]) {
			zr_i++
		}
		if zr_i < zr_p.len {
			zr_i++
		}
		for zr_i < zr_p.len && !zpath_sep(zr_p[zr_i]) {
			zr_i++
		}
		if zr_i < zr_p.len {
			zr_i++
		}
		return zr_i
	}
	if zpath_sep(zr_p[0]) {
		return 1
	}
	if zr_p.len >= 2 && zr_p[1] == `:` && ((zr_p[0] >= `a` && zr_p[0] <= `z`) || (zr_p[0] >= `A` && zr_p[0] <= `Z`)) {
		return if zr_p.len >= 3 && zpath_sep(zr_p[2]) { 3 } else { 2 }
	}
	return 0
}

// the last component's [start, end) and the end of the one before it (-1 when none)
fn zpath_last_span(zr_p string) (int, int, int) {
	zr_root := zpath_root_len(zr_p)
	mut zr_end := zr_p.len
	for zr_end > zr_root && zpath_sep(zr_p[zr_end - 1]) {
		zr_end--
	}
	mut zr_start := zr_end
	for zr_start > zr_root && !zpath_sep(zr_p[zr_start - 1]) {
		zr_start--
	}
	mut zr_prev := zr_start
	for zr_prev > zr_root && zpath_sep(zr_p[zr_prev - 1]) {
		zr_prev--
	}
	if zr_prev == zr_root {
		zr_prev = -1
	}
	return zr_start, zr_end, zr_prev
}

pub fn zpath_dirname(zr_p string) string {
	zr_start, zr_end, zr_prev := zpath_last_span(zr_p)
	if zr_start == zr_end {
		return ''
	}
	if zr_prev < 0 {
		return zr_p[..zpath_root_len(zr_p)]
	}
	return zr_p[..zr_prev]
}

pub fn zpath_basename(zr_p string) string {
	zr_start, zr_end, _ := zpath_last_span(zr_p)
	return zr_p[zr_start..zr_end]
}

// Path.ext / extension: of the LAST component, from its last '.', the dot included; "" when
// it has none or begins with its only dot (".bashrc")
pub fn zpath_ext(zr_p string) string {
	zr_name := zpath_basename(zr_p)
	zr_dot := zr_name.last_index_u8(`.`)
	if zr_dot <= 0 {
		return ''
	}
	return zr_name[zr_dot..]
}

// Path.stem: the last component less its extension (".bashrc" is its own stem)
pub fn zpath_stem(zr_p string) string {
	zr_name := zpath_basename(zr_p)
	return zr_name[..zr_name.len - zpath_ext(zr_name).len]
}

// Path.isAbsolute, as std.fs.path.isAbsolute: a leading separator, or on Windows a drive
// letter, a colon and a separator ("C:foo" is relative to a drive's directory)
pub fn zpath_is_absolute(zr_p string) bool {
	zr_root := zpath_root_len(zr_p)
	if zr_root == 0 {
		return false
	}
	// a drive with no separator after it ("C:foo") is relative to that drive's directory
	return !(zr_root == 2 && zr_p[1] == `:`)
}

// Path.absolute: the path resolved against the working directory ("." and ".." taken out)
pub fn zpath_absolute(zr_p string) string {
	return os.abs_path(zr_p)
}

// File.size: the file's bytes, -1 when there is none to ask
pub fn zfile_size(zr_p string) i64 {
	if zr_p == '' {
		return -1 // GH-171
	}
	zr_st := os.stat(zr_p) or { return -1 }
	return i64(zr_st.size)
}

pub fn zfile_is_file(zr_p string) bool {
	return zr_p != '' && os.is_file(zr_p)
}

// File.modtime: when the file was last written, in milliseconds since the Unix epoch; none
// when there is nothing at the path. V's own os.stat answers in whole seconds, so this
// reads the record itself: two files written in one second must not read as written at
// once (the Zig route answers in milliseconds, and a program compares these numbers).
// Windows' WIN32_FILE_ATTRIBUTE_DATA, field for field (three FILETIMEs as two u32 each):
struct ZWinFileAttr {
mut:
	attrs     u32
	create_lo u32
	create_hi u32
	access_lo u32
	access_hi u32
	write_lo  u32
	write_hi  u32
	size_hi   u32
	size_lo   u32
}

fn C.GetFileAttributesExW(zr_name &u16, zr_level int, zr_info voidptr) int

pub fn zfile_modtime(zr_p string) ?i64 {
	$if windows {
		mut zr_d := ZWinFileAttr{}
		if C.GetFileAttributesExW(zr_p.to_wide(), 0, voidptr(&zr_d)) == 0 {
			return none
		}
		// a FILETIME counts 100 ns from 1601; 11644473600000 ms lie between 1601 and 1970
		zr_ft := (u64(zr_d.write_hi) << 32) | u64(zr_d.write_lo)
		return i64(zr_ft / 10000) - 11644473600000
	} $else {
		mut zr_st := C.stat{}
		if unsafe { C.stat(&char(zr_p.str), &zr_st) } != 0 {
			return none
		}
		// The nanoseconds are the C `long` that follows the seconds in every libc's struct
		// stat, but under three names (st_mtim.tv_nsec, st_mtimensec, st_mtimespec.tv_nsec)
		// by libc AND by the feature macros in force: V builds glibc programs in the mode
		// that has no st_mtim, and no one field name compiles everywhere. So it is read by
		// its place. A value that is no count of nanoseconds (a layout this did not foresee)
		// answers in whole seconds, never a wrong time.
		zr_ns := unsafe { i64(*(&isize(voidptr(&zr_st.st_mtime)) + 1)) }
		if zr_ns < 0 || zr_ns > 999999999 {
			return i64(zr_st.st_mtime) * 1000
		}
		return i64(zr_st.st_mtime) * 1000 + zr_ns / 1000000
	}
}

// File.writeLines: each line and a newline after it
pub fn zfile_write_lines(zr_p string, zr_lines &ZList[string]) {
	mut zr_sb := []u8{}
	for zr_l in zr_lines.items {
		zr_sb << zr_l.bytes()
		zr_sb << `\n`
	}
	os.write_file_array(zr_p, zr_sb) or {}
}

// Hash.crc32: CRC-32 (IEEE 802.3, reflected, the zip / png one), as std.hash.Crc32
pub fn zhash_crc32(zr_s string) i64 {
	mut zr_c := u32(0xffffffff)
	for zr_b in zr_s.bytes() {
		zr_c ^= u32(zr_b)
		for _ in 0 .. 8 {
			zr_c = if zr_c & 1 != 0 { (zr_c >> 1) ^ u32(0xedb88320) } else { zr_c >> 1 }
		}
	}
	return i64(zr_c ^ u32(0xffffffff))
}

// Hash.xxHash64: XXH64 with seed 0, as std.hash.XxHash64.hash(0, s); the 64 bits as an int
const zxx_p1 = u64(0x9E3779B185EBCA87)
const zxx_p2 = u64(0xC2B2AE3D27D4EB4F)
const zxx_p3 = u64(0x165667B19E3779F9)
const zxx_p4 = u64(0x85EBCA77C2B2AE63)
const zxx_p5 = u64(0x27D4EB2F165667C5)

@[inline]
fn zxx_rotl(zr_x u64, zr_r u32) u64 {
	return (zr_x << zr_r) | (zr_x >> (u32(64) - zr_r))
}

@[inline]
fn zxx_le64(zr_b []u8, zr_i int) u64 {
	return u64(zr_b[zr_i]) | (u64(zr_b[zr_i + 1]) << 8) | (u64(zr_b[zr_i + 2]) << 16) | (u64(zr_b[
		zr_i + 3]) << 24) | (u64(zr_b[zr_i + 4]) << 32) | (u64(zr_b[zr_i + 5]) << 40) | (u64(zr_b[
		zr_i + 6]) << 48) | (u64(zr_b[zr_i + 7]) << 56)
}

@[inline]
fn zxx_round(zr_acc u64, zr_in u64) u64 {
	return zxx_rotl(zr_acc + zr_in * zxx_p2, 31) * zxx_p1
}

pub fn zhash_xxhash64(zr_s string) i64 {
	zr_b := zr_s.bytes()
	zr_n := zr_b.len
	mut zr_i := 0
	mut zr_h := u64(0)
	if zr_n >= 32 {
		mut zr_v1 := zxx_p1 + zxx_p2
		mut zr_v2 := zxx_p2
		mut zr_v3 := u64(0)
		mut zr_v4 := u64(0) - zxx_p1
		for zr_i + 32 <= zr_n {
			zr_v1 = zxx_round(zr_v1, zxx_le64(zr_b, zr_i))
			zr_v2 = zxx_round(zr_v2, zxx_le64(zr_b, zr_i + 8))
			zr_v3 = zxx_round(zr_v3, zxx_le64(zr_b, zr_i + 16))
			zr_v4 = zxx_round(zr_v4, zxx_le64(zr_b, zr_i + 24))
			zr_i += 32
		}
		zr_h = zxx_rotl(zr_v1, 1) + zxx_rotl(zr_v2, 7) + zxx_rotl(zr_v3, 12) + zxx_rotl(zr_v4, 18)
		zr_h = (zr_h ^ zxx_round(0, zr_v1)) * zxx_p1 + zxx_p4
		zr_h = (zr_h ^ zxx_round(0, zr_v2)) * zxx_p1 + zxx_p4
		zr_h = (zr_h ^ zxx_round(0, zr_v3)) * zxx_p1 + zxx_p4
		zr_h = (zr_h ^ zxx_round(0, zr_v4)) * zxx_p1 + zxx_p4
	} else {
		zr_h = zxx_p5
	}
	zr_h += u64(zr_n)
	for zr_i + 8 <= zr_n {
		zr_h ^= zxx_round(0, zxx_le64(zr_b, zr_i))
		zr_h = zxx_rotl(zr_h, 27) * zxx_p1 + zxx_p4
		zr_i += 8
	}
	if zr_i + 4 <= zr_n {
		zr_w := u64(zr_b[zr_i]) | (u64(zr_b[zr_i + 1]) << 8) | (u64(zr_b[zr_i + 2]) << 16) | (u64(zr_b[
			zr_i + 3]) << 24)
		zr_h ^= zr_w * zxx_p1
		zr_h = zxx_rotl(zr_h, 23) * zxx_p2 + zxx_p3
		zr_i += 4
	}
	for zr_i < zr_n {
		zr_h ^= u64(zr_b[zr_i]) * zxx_p5
		zr_h = zxx_rotl(zr_h, 11) * zxx_p1
		zr_i++
	}
	zr_h ^= zr_h >> 33
	zr_h *= zxx_p2
	zr_h ^= zr_h >> 29
	zr_h *= zxx_p3
	zr_h ^= zr_h >> 32
	return i64(zr_h)
}

// Base64.encode / decode (the standard alphabet, padded) and encodeUrl / decodeUrl (the
// URL-safe alphabet, unpadded), as std.base64's standard and url_safe_no_pad: decode is
// nil for a character outside the alphabet, a wrong length or padding, and leftover bits
// that are not zero.
const zb64_std = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
const zb64_url = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_'

fn zb64_enc(zr_s string, zr_abc string, zr_pad bool) string {
	zr_b := zr_s.bytes()
	mut zr_out := []u8{cap: (zr_b.len + 2) / 3 * 4}
	mut zr_i := 0
	for zr_i + 3 <= zr_b.len {
		zr_w := (u32(zr_b[zr_i]) << 16) | (u32(zr_b[zr_i + 1]) << 8) | u32(zr_b[zr_i + 2])
		zr_out << zr_abc[int((zr_w >> 18) & 63)]
		zr_out << zr_abc[int((zr_w >> 12) & 63)]
		zr_out << zr_abc[int((zr_w >> 6) & 63)]
		zr_out << zr_abc[int(zr_w & 63)]
		zr_i += 3
	}
	zr_rest := zr_b.len - zr_i
	if zr_rest == 1 {
		zr_w := u32(zr_b[zr_i]) << 16
		zr_out << zr_abc[int((zr_w >> 18) & 63)]
		zr_out << zr_abc[int((zr_w >> 12) & 63)]
		if zr_pad {
			zr_out << `=`
			zr_out << `=`
		}
	} else if zr_rest == 2 {
		zr_w := (u32(zr_b[zr_i]) << 16) | (u32(zr_b[zr_i + 1]) << 8)
		zr_out << zr_abc[int((zr_w >> 18) & 63)]
		zr_out << zr_abc[int((zr_w >> 12) & 63)]
		zr_out << zr_abc[int((zr_w >> 6) & 63)]
		if zr_pad {
			zr_out << `=`
		}
	}
	return zr_out.bytestr()
}

fn zb64_dec(zr_s string, zr_abc string, zr_pad bool) ?string {
	mut zr_n := zr_s.len
	if zr_pad {
		if zr_n % 4 != 0 {
			return none
		}
		if zr_n > 0 && zr_s[zr_n - 1] == `=` {
			zr_n--
			if zr_s[zr_n - 1] == `=` {
				zr_n--
			}
		}
	}
	if zr_n % 4 == 1 {
		return none
	}
	mut zr_out := []u8{cap: zr_n / 4 * 3 + 2}
	mut zr_acc := u32(0)
	mut zr_bits := 0
	for zr_i in 0 .. zr_n {
		zr_v := zr_abc.index_u8(zr_s[zr_i])
		if zr_v < 0 {
			return none
		}
		zr_acc = (zr_acc << 6) | u32(zr_v)
		zr_bits += 6
		if zr_bits >= 8 {
			zr_bits -= 8
			zr_out << u8((zr_acc >> u32(zr_bits)) & 0xff)
		}
	}
	if zr_acc & ((u32(1) << u32(zr_bits)) - 1) != 0 {
		return none
	}
	return zr_out.bytestr()
}

pub fn zbase64_encode(zr_s string) string {
	return zb64_enc(zr_s, zb64_std, true)
}

pub fn zbase64_decode(zr_s string) ?string {
	return zb64_dec(zr_s, zb64_std, true)
}

pub fn zbase64_encode_url(zr_s string) string {
	return zb64_enc(zr_s, zb64_url, false)
}

pub fn zbase64_decode_url(zr_s string) ?string {
	return zb64_dec(zr_s, zb64_url, false)
}

pub fn zpath_join(zr_a string, zr_b string) string {
	return os.join_path(zr_a, zr_b)
}

// `raise "msg", details`: the error carries the two apart. err.msg() is the MESSAGE alone --
// what `catch |e|` binds, as on the Zig route -- and the details, already as the text
// `e.details` prints, are read back by zr_err_details. Until 2026-12-22 the emitter wrote
// `error(msg + ': ' + details)`: a detail that is no string did not build, and a string one
// changed what the capture read. An error raised without details, or V's own, has none.
// The PLACE of the raise rides along too (`zr_at`, 'f.zbr:12'; 2026-12-31, #128's raise row):
// every `raise` is a ZRaised now, and an error nothing catches says its place at main's end
// (zr_uncaught), as the Zig route does. The place is in the value, not in a global: it goes
// where the error goes, through every `?`, on any thread, and a caught error leaves nothing
// behind for a later one to wear.
struct ZRaised {
	Error
	zr_message string
	zr_details string
	zr_at      string
}

fn (zr_e ZRaised) msg() string {
	return zr_e.zr_message
}

fn zr_raise_at(zr_message string, zr_details string, zr_at string) IError {
	return IError(ZRaised{
		zr_message: zr_message
		zr_details: zr_details
		zr_at:      zr_at
	})
}

// The words for an error that reached the end of main (QUICKSTART, "An error that reaches the
// end of main ends the program"): `Error at <file>:<line>: <message>` for a `raise`, the line
// of the raise; `Error: <message>` for one that was born in the runtime and has no line. The
// Zig route's words. (Until 2026-12-31 the V route said `V panic: <message>`.)
fn zr_uncaught(zr_e IError) string {
	if zr_e is ZRaised {
		if zr_e.zr_at != '' {
			return 'Error at ' + zr_e.zr_at + ': ' + zr_e.zr_message
		}
	}
	return 'Error: ' + zr_e.msg()
}

// main's `or` block: the words on stderr and exit status 1, the Zig route's. A host built with
// `-d zbr_panic_hook` hears the same words first, as it hears a panic's (zbr_panic).
@[noreturn]
fn zr_main_raised(zr_e IError) {
	zr_text := zr_uncaught(zr_e)
	$if zbr_panic_hook ? {
		zbr_host_panic(zr_text)
	}
	eprintln(zr_text)
	exit(1)
}

fn zr_err_details(zr_e IError) string {
	if zr_e is ZRaised {
		return zr_e.zr_details
	}
	return ''
}

// First-use initialisation of a program's computed module vars and statics (the emitter's
// zgi_<name>(), gUse): the initialisers that are running, oldest first. One asked for while
// it runs needs its own value, so none of the chain can run first: the Zig route's
// `_zbr_init_cycle`, its words and its exit code.
__global (
	zr_init_chain []string
)

fn zr_init_enter(zr_name string) {
	zr_init_chain << zr_name
}

fn zr_init_leave() {
	zr_init_chain.delete_last()
}

@[noreturn]
fn zr_init_cycle(zr_name string) {
	mut zr_from := 0
	for zr_i, zr_n in zr_init_chain {
		if zr_n == zr_name {
			zr_from = zr_i
		}
	}
	mut zr_line := 'error: module initialisation cycle: '
	for zr_i := zr_from; zr_i < zr_init_chain.len; zr_i++ {
		zr_line += zr_init_chain[zr_i] + ' -> '
	}
	eprintln(zr_line + zr_name)
	eprintln('  each initialiser needs the value of the next, so none of them can run first.')
	eprintln('  fix: give one of these variables a value that does not read the others.')
	exit(1)
}

// Every panic the runtime or an emitted program raises (an assert, a raise nothing catches,
// a nil unwrapped, a map fetch of a missing key, a sqlite failure) comes through here. A host
// built with `-d zbr_panic_hook` defines `zbr_host_panic(msg string)` in module main and hears
// it first (the engine's V host: the message to saves/last_panic.txt and the clipboard, the
// window held on a red strip, exit 3 -- its Zig host's root panic handler); without the define
// the branch is not compiled and V's own panic runs, as before 2026-10-21.
@[noreturn]
fn zbr_panic(zr_msg string) {
	$if zbr_panic_hook ? {
		zbr_host_panic(zr_msg)
	}
	panic(zr_msg)
}

// -- zfmt_f: an interpolation of floats as one formatted write (2026-10-23) --
// The emitter takes this path when every hole of an interpolation is a float with an explicit
// one-digit precision (`${x:.4f}`) and there are at most twelve: the printf-shaped format is built
// at emit time (the literal parts with `%` doubled, each hole its `%.Nf`), the values come as one
// array, and the whole string is formatted hole by hole into a stack buffer and copied once. V's
// own interpolation (str_intp) makes a heap string per formatted value: the engine's GUI commands,
// ten floats each and two hundred a frame, cost 30 MB a window that way (the memory-model note,
// §6a). A string the buffer cannot hold is formatted again into a heap buffer of its size.
//
// The spelling is the language's rule since 2026-10-26 (Sean's decision on Opus's and my joint
// recommendation; the Zig backend's _zbr_ffmt is the reference, verified against Python's format()
// over 3,000 outputs): the EXACT binary value rounded at N places with ties to even -- Python's
// digits (2.675 -> 2.67, 0.125 -> 0.12, 2.5 -> 2, 1.45 -> 1.4) -- and nan, -nan, inf, -inf. Until
// that day the Zig backend rounded the shortest digits half away from zero and this runtime
// matched it (2.68). No C runtime takes part: legacy msvcrt (what tcc links on Windows) prints
// only 17 exact significant digits and so rounds a near-tie that sits closer than that to the
// decimal tie as if it were on it (1.45 -> 1.5; 10.35 -> 10.4), and the UCRT differs from it on
// exact halves. zfmt_fixed below takes the double apart (x = m * 2^e) and produces the digits
// itself; it also spells inf as inf where msvcrt says "1.$". V's own `${x:.Nf}` is a third
// spelling (2.67 but +inf, -+inf, and "10" for 1e16 at .0f on 0.5.2), which is why the emitter
// routes every fixed-precision float hole through zfmt_val, in a mixed interpolation too (one
// allocation per hole there, as before, but the language's digits).
//
// Every local and parameter here is prefixed zf_: this file is compiled into the same module as
// the emitted program, and a local that shares a name with one of the program's module consts
// miscompiles silently under V 0.5.2 (an engine module has a const `tmp`; 2026-10-26).


pub fn zfmt_f(zf_fmt string, zf_v []f64) string {
	mut zf_buf := [1024]u8{}
	zf_n := zfmt_into(unsafe { &zf_buf[0] }, 1024, zf_fmt, zf_v)
	if zf_n < 1024 {
		return unsafe { tos_clone(&zf_buf[0]) }
	}
	zf_big := []u8{len: zf_n + 1}
	zfmt_into(&u8(zf_big.data), zf_n + 1, zf_fmt, zf_v)
	return unsafe { tos_clone(&u8(zf_big.data)) }
}

// one float at a precision, as a string (the mixed interpolation's hole)
pub fn zfmt_one(zf_x f64, zf_prec int) string {
	mut zf_buf := [512]u8{}
	zf_n := zfmt_val(unsafe { &zf_buf[0] }, 512, 0, zf_x, zf_prec)
	zf_buf[if zf_n < 511 { zf_n } else { 511 }] = 0
	return unsafe { tos_clone(&zf_buf[0]) }
}

fn zfmt_put(zf_out &u8, zf_cap int, zf_pos int, zf_c u8) {
	if zf_pos < zf_cap - 1 {
		unsafe {
			zf_out[zf_pos] = zf_c
		}
	}
}

// fmt's literal bytes and each `%.Nf` hole's value into out (cap bytes, NUL-terminated at what
// fits); returns the whole's length, as snprintf does
fn zfmt_into(zf_out &u8, zf_cap int, zf_fmt string, zf_v []f64) int {
	mut zf_pos := 0
	mut zf_i := 0
	mut zf_hole := 0
	for zf_i < zf_fmt.len {
		zf_c := zf_fmt[zf_i]
		if zf_c != `%` {
			zfmt_put(zf_out, zf_cap, zf_pos, zf_c)
			zf_pos++
			zf_i++
			continue
		}
		if zf_i + 1 < zf_fmt.len && zf_fmt[zf_i + 1] == `%` {
			zfmt_put(zf_out, zf_cap, zf_pos, `%`)
			zf_pos++
			zf_i += 2
			continue
		}
		if zf_i + 3 < zf_fmt.len && zf_fmt[zf_i + 1] == `.` && zf_fmt[zf_i + 3] == `f` && zf_hole < zf_v.len {
			zf_d := int(zf_fmt[zf_i + 2]) - 48
			if zf_d >= 0 && zf_d <= 9 {
				zf_pos = zfmt_val(zf_out, zf_cap, zf_pos, zf_v[zf_hole], zf_d)
				zf_hole++
				zf_i += 4
				continue
			}
		}
		// any other spec: its bytes as they are (the emitter writes none)
		zfmt_put(zf_out, zf_cap, zf_pos, zf_c)
		zf_pos++
		zf_i++
	}
	zf_end := if zf_pos < zf_cap { zf_pos } else { zf_cap - 1 }
	unsafe {
		zf_out[zf_end] = 0
	}
	return zf_pos
}

fn zfmt_signbit(zf_x f64) bool {
	zf_u := unsafe { *(&u64(&zf_x)) }
	return (zf_u >> 63) != 0
}

fn zfmt_lit(zf_t &u8, zf_s string) int {
	for zf_k in 0 .. zf_s.len {
		unsafe {
			zf_t[zf_k] = zf_s[zf_k]
		}
	}
	return zf_s.len
}

// one value at a precision into out at pos, in Zig's spelling (see above); returns the new pos
fn zfmt_val(zf_out &u8, zf_cap int, zf_pos int, zf_x f64, zf_prec int) int {
	mut zf_tmp := [512]u8{} // the widest: a sign, 309 digits, the point, 99 places = 410
	zf_tp := unsafe { &zf_tmp[0] }
	mut zf_len := 0
	if zf_x != zf_x {
		zf_len = zfmt_lit(zf_tp, if zfmt_signbit(zf_x) { '-nan' } else { 'nan' })
	} else if zf_x > 1.7976931348623157e308 {
		zf_len = zfmt_lit(zf_tp, 'inf')
	} else if zf_x < -1.7976931348623157e308 {
		zf_len = zfmt_lit(zf_tp, '-inf')
	} else {
		zf_len = zfmt_fixed(zf_tp, 512, zf_x, zf_prec)
	}
	if zf_len > 512 {
		zf_len = 512
	}
	for zf_k in 0 .. zf_len {
		zfmt_put(zf_out, zf_cap, zf_pos + zf_k, zf_tmp[zf_k])
	}
	return zf_pos + zf_len
}

// -- zfmt_fixed: the exact fixed-point digits of a double, half to even (2026-10-26) --
// x = m * 2^e with m the 53-bit significand (the hidden bit set for a normal; a subnormal is its
// fraction over 2^1074). The integer part is m << e when e >= 0 (a big integer: up to 2^1024) and
// m >> -e otherwise (under 2^53); the fraction is the low -e bits of m over 2^-e, and its decimal
// digits come one at a time by multiplying that big integer by ten and taking what crosses the
// point. N+1 digits are taken and the remainder's being zero is known, so the rounding at N
// places is exact: up above the half, down below it, to even on it. Every digit is produced here;
// no C runtime, no magnitude bound: 1e300 at .1f is its 301 digits.
const zfmt_limbs = 40 // 40 x 32 bits = 1280: 2^1024 and a 1074-bit fraction both fit

struct ZfBig {
mut:
	limb [zfmt_limbs]u32
}

fn zfbig_is_zero(zf_b &ZfBig) bool {
	for zf_i in 0 .. zfmt_limbs {
		if zf_b.limb[zf_i] != 0 {
			return false
		}
	}
	return true
}

// b = v << s, for v under 2^53 and s under 1100
fn zfbig_set_shifted(mut zf_b ZfBig, zf_v u64, zf_s int) {
	for zf_i in 0 .. zfmt_limbs {
		zf_b.limb[zf_i] = 0
	}
	zf_words := zf_s / 32
	zf_bits := u64(zf_s % 32)
	zf_lo := zf_v & 0xffffffff
	zf_hi := zf_v >> 32
	zf_p0 := zf_lo << zf_bits // under 2^64
	zf_p1 := zf_hi << zf_bits // under 2^53
	if zf_words < zfmt_limbs {
		zf_b.limb[zf_words] = u32(zf_p0 & 0xffffffff)
	}
	if zf_words + 1 < zfmt_limbs {
		zf_b.limb[zf_words + 1] = u32(((zf_p0 >> 32) + (zf_p1 & 0xffffffff)) & 0xffffffff)
	}
	if zf_words + 2 < zfmt_limbs {
		zf_b.limb[zf_words + 2] = u32((((zf_p0 >> 32) + (zf_p1 & 0xffffffff)) >> 32) + (zf_p1 >> 32))
	}
}

// b *= 10
fn zfbig_mul10(mut zf_b ZfBig) {
	mut zf_carry := u64(0)
	for zf_i in 0 .. zfmt_limbs {
		zf_t := u64(zf_b.limb[zf_i]) * 10 + zf_carry
		zf_b.limb[zf_i] = u32(zf_t & 0xffffffff)
		zf_carry = zf_t >> 32
	}
}

// the bits of b at and above position k, as a small number (under 16 here), and those bits cleared
fn zfbig_take_above(mut zf_b ZfBig, zf_k int) int {
	zf_words := zf_k / 32
	zf_bits := zf_k % 32
	mut zf_d := u64(0)
	if zf_words < zfmt_limbs {
		zf_d = u64(zf_b.limb[zf_words]) >> u64(zf_bits)
		zf_b.limb[zf_words] &= u32((u64(1) << u64(zf_bits)) - 1)
	}
	if zf_words + 1 < zfmt_limbs {
		zf_d |= u64(zf_b.limb[zf_words + 1]) << u64(32 - zf_bits)
		zf_b.limb[zf_words + 1] = 0
	}
	return int(zf_d)
}

// the decimal digits of b into out (most significant first), by repeated division by 10^9
fn zfbig_decimal(zf_b ZfBig, zf_out &u8) int {
	mut zf_w := zf_b
	mut zf_n := zfmt_limbs
	for zf_n > 0 && zf_w.limb[zf_n - 1] == 0 {
		zf_n--
	}
	if zf_n == 0 {
		unsafe {
			zf_out[0] = `0`
		}
		return 1
	}
	mut zf_chunks := [40]u32{} // base-10^9 chunks, least significant first
	mut zf_nc := 0
	for zf_n > 0 {
		mut zf_rem := u64(0)
		mut zf_i := zf_n - 1
		for zf_i >= 0 {
			zf_cur := (zf_rem << 32) | u64(zf_w.limb[zf_i])
			zf_w.limb[zf_i] = u32(zf_cur / 1000000000)
			zf_rem = zf_cur % 1000000000
			zf_i--
		}
		zf_chunks[zf_nc] = u32(zf_rem)
		zf_nc++
		for zf_n > 0 && zf_w.limb[zf_n - 1] == 0 {
			zf_n--
		}
	}
	mut zf_len := 0
	mut zf_c := zf_nc - 1
	for zf_c >= 0 {
		mut zf_v := zf_chunks[zf_c]
		mut zf_digits := [9]u8{}
		mut zf_nd := 0
		for zf_v > 0 {
			zf_digits[zf_nd] = u8(48 + zf_v % 10)
			zf_v /= 10
			zf_nd++
		}
		if zf_c == zf_nc - 1 {
			// the top chunk: its own digits, no padding
			mut zf_j := zf_nd - 1
			for zf_j >= 0 {
				unsafe {
					zf_out[zf_len] = zf_digits[zf_j]
				}
				zf_len++
				zf_j--
			}
		} else {
			for _ in 0 .. 9 - zf_nd {   // (an unused loop variable is -prod's error)
				unsafe {
					zf_out[zf_len] = `0`
				}
				zf_len++
			}
			mut zf_j := zf_nd - 1
			for zf_j >= 0 {
				unsafe {
					zf_out[zf_len] = zf_digits[zf_j]
				}
				zf_len++
				zf_j--
			}
		}
		zf_c--
	}
	return zf_len
}

// the exact fixed-point spelling of a finite x at prec places into out (cap bytes); returns the length
fn zfmt_fixed(zf_out &u8, zf_cap int, zf_x f64, zf_prec int) int {
	zf_bits := unsafe { *(&u64(&zf_x)) }
	zf_neg := (zf_bits >> 63) != 0
	zf_expf := int((zf_bits >> 52) & 0x7ff)
	zf_frac := zf_bits & 0xfffffffffffff
	mut zf_m := zf_frac
	mut zf_e := 0
	if zf_expf == 0 {
		zf_e = -1074
	} else {
		zf_m = zf_frac | (u64(1) << 52)
		zf_e = zf_expf - 1075
	}
	// the integer part and the fraction
	mut zf_int := ZfBig{}
	mut zf_fr := ZfBig{}
	mut zf_k := 0 // the fraction's bit count
	if zf_m == 0 {
		// zero: nothing to do
	} else if zf_e >= 0 {
		zfbig_set_shifted(mut zf_int, zf_m, zf_e)
	} else {
		zf_k = -zf_e
		if zf_k < 64 {
			zfbig_set_shifted(mut zf_int, zf_m >> u64(zf_k), 0)
			zfbig_set_shifted(mut zf_fr, zf_m & ((u64(1) << u64(zf_k)) - 1), 0)
		} else {
			zfbig_set_shifted(mut zf_fr, zf_m, 0)
		}
	}
	// the digits: the integer part's, then prec + 1 of the fraction's
	mut zf_digits := [512]u8{} // 309 integer digits, prec + 1 of the fraction (prec is 99 at most), a carry
	mut zf_nint := zfbig_decimal(zf_int, unsafe { &zf_digits[0] })
	mut zf_n := zf_nint
	for _ in 0 .. zf_prec + 1 {
		mut zf_d := 0
		if zf_k > 0 {
			zfbig_mul10(mut zf_fr)
			zf_d = zfbig_take_above(mut zf_fr, zf_k)
		}
		zf_digits[zf_n] = u8(48 + zf_d)
		zf_n++
	}
	// the rounding at prec places: the extra digit and whether anything follows it
	zf_extra := int(zf_digits[zf_n - 1]) - 48
	zf_n--
	zf_rest := zf_k > 0 && !zfbig_is_zero(&zf_fr)
	mut zf_up := false
	if zf_extra > 5 {
		zf_up = true
	} else if zf_extra == 5 {
		if zf_rest {
			zf_up = true
		} else {
			// an exact tie: to even
			zf_last := if zf_n > 0 { int(zf_digits[zf_n - 1]) - 48 } else { 0 }
			zf_up = zf_last % 2 == 1
		}
	}
	if zf_up {
		mut zf_i := zf_n - 1
		for zf_i >= 0 {
			if zf_digits[zf_i] == `9` {
				zf_digits[zf_i] = `0`
				zf_i--
			} else {
				zf_digits[zf_i]++
				break
			}
		}
		if zf_i < 0 {
			// a carry out of the top digit: shift right and lead with a 1
			mut zf_j := zf_n
			for zf_j > 0 {
				zf_digits[zf_j] = zf_digits[zf_j - 1]
				zf_j--
			}
			zf_digits[0] = `1`
			zf_n++
			zf_nint++
		}
	}
	// the spelling: sign, the integer digits, the point, the fraction digits
	mut zf_len := 0
	if zf_neg {
		zfmt_put(zf_out, zf_cap, zf_len, `-`)
		zf_len++
	}
	for zf_i in 0 .. zf_nint {
		zfmt_put(zf_out, zf_cap, zf_len, zf_digits[zf_i])
		zf_len++
	}
	if zf_prec > 0 {
		zfmt_put(zf_out, zf_cap, zf_len, `.`)
		zf_len++
		for zf_i in zf_nint .. zf_n {
			zfmt_put(zf_out, zf_cap, zf_len, zf_digits[zf_i])
			zf_len++
		}
	}
	return zf_len
}

// -- zshow_f: a bare float hole's spelling, the Zig backend's (2026-10-26) --
// A hole with no spec (`${x}`) and a float's toString go through the Zig backend's _zbr_show_float:
// std.fmt's `{d}` -- the shortest digits that read back to the value, never an exponent -- plus
// ".0" when the value is whole and finite; nan, -nan, inf, -inf as they are. V's f64.str() gives the
// same shortest digits but switches to an exponent past a magnitude ("1e+20", "1e-07"), so the
// digits are taken from it and the exponent is expanded into plain digits here. One allocation for
// V's string and one for the result; the fixed-precision holes take zfmt_f, this is parity only.
pub fn zshow_f(zf_x f64) string {
	if zf_x != zf_x {
		return if zfmt_signbit(zf_x) { '-nan' } else { 'nan' }
	}
	if zf_x > 1.7976931348623157e308 {
		return 'inf'
	}
	if zf_x < -1.7976931348623157e308 {
		return '-inf'
	}
	return zshow_fdigits(zf_x.str())
}

// A float32's text (BUG-768): its own shortest digits -- the fewest that read back as the
// same f32 -- laid out as zshow_f lays a float's. Widened to f64 first, 0.1 would read
// 0.10000000149011612, which is the f64 nearest that f32 and not what the Zig route prints.
pub fn zshow_f32(zf_x f32) string {
	if zf_x != zf_x {
		return if zfmt_signbit(f64(zf_x)) { '-nan' } else { 'nan' }
	}
	if zf_x > 3.4028234663852886e38 {
		return 'inf'
	}
	if zf_x < -3.4028234663852886e38 {
		return '-inf'
	}
	return zshow_fdigits(zf_x.str())
}

// V's shortest digits (`1.5`, `2.`, `1.e+20`, `1.2345679e+08`) as the Zig route writes
// them: never an exponent, ".0" on a whole value.
fn zshow_fdigits(zf_s string) string {
	zf_epos := zf_s.index_u8(`e`)
	if zf_epos < 0 {
		// no exponent: V's digits are the plain digits; make sure a whole value ends in ".0"
		if zf_s.index_u8(`.`) < 0 {
			return zf_s + '.0'
		}
		return zf_s
	}
	// d[.ddd]e[+-]NN -> the point moved by NN places
	mut zf_mant := zf_s[..zf_epos]
	zf_exp := zf_s[zf_epos + 1..].int()
	mut zf_neg := false
	if zf_mant.len > 0 && zf_mant[0] == `-` {
		zf_neg = true
		zf_mant = zf_mant[1..]
	}
	mut zf_digits := ''
	mut zf_point := zf_mant.len
	zf_dot := zf_mant.index_u8(`.`)
	if zf_dot >= 0 {
		zf_digits = zf_mant[..zf_dot] + zf_mant[zf_dot + 1..]
		zf_point = zf_dot
	} else {
		zf_digits = zf_mant
	}
	// shortest digits carry no trailing zeros in the fraction; drop any V left ("1.0e+20")
	for zf_digits.len > zf_point && zf_digits[zf_digits.len - 1] == `0` {
		zf_digits = zf_digits[..zf_digits.len - 1]
	}
	zf_newpoint := zf_point + zf_exp
	mut zf_out := ''
	if zf_newpoint <= 0 {
		zf_out = '0.' + '0'.repeat(-zf_newpoint) + zf_digits
	} else if zf_newpoint >= zf_digits.len {
		zf_out = zf_digits + '0'.repeat(zf_newpoint - zf_digits.len) + '.0'
	} else {
		zf_out = zf_digits[..zf_newpoint] + '.' + zf_digits[zf_newpoint..]
	}
	if zf_neg {
		return '-' + zf_out
	}
	return zf_out
}

// -- output claims (docs/design/claims_and_contract_coverage.md, 2026-12-27) --
// `print(x)   # => text` in the root file, under `zebra test` and `--claims` only: the
// emitter makes the printed text once, prints it and hands it here with the site's index.
// A failure is printed where it happens and counted; nothing traps and nothing is raised.
// The Zig route's `_zbr_print_claim` and its summary are the reference, line for line.
__global (
	zr_claim_file   string
	zr_claim_lines  []int
	zr_claim_hits   []int
	zr_claims_n     int
	zr_claims_bad   int
	zr_claims_first string // the first failure line since zr_claims_mark (a test's reason)
	zr_claims_mu    sync.Mutex
)

pub fn zr_claims_sites(zr_file string, zr_lines []int) {
	zr_claim_file = zr_file
	zr_claim_lines = zr_lines.clone()
	zr_claim_hits = []int{len: zr_lines.len}
}

// both sides without the spaces and tabs at their ends (the claim came trimmed)
pub fn zr_claim(zr_site int, zr_want string, zr_text string) {
	zr_got := zr_text.trim(' \t')
	zr_claims_mu.lock()
	zr_claim_hits[zr_site]++
	zr_claims_n++
	if zr_got == zr_want {
		zr_claims_mu.unlock()
		return
	}
	zr_claims_bad++
	zr_said := 'claim failed at ${zr_claim_file}:${zr_claim_lines[zr_site]}: expected `${zr_want}`, got `${zr_got}`'
	if zr_claims_first == '' {
		zr_claims_first = zr_said
	}
	zr_claims_mu.unlock()
	eprintln(zr_said)
}

pub fn zr_claims_mark() {
	zr_claims_mu.lock()
	zr_claims_first = ''
	zr_claims_mu.unlock()
}

pub fn zr_claims_since() ?string {
	if zr_claims_first == '' {
		return none
	}
	return zr_claims_first
}

// the sites never reached, by line, then the summary; nothing for a run with no site.
// What the run owes its exit code: 1 when a claim failed or was never reached.
pub fn zr_claims_end() int {
	if zr_claim_lines.len == 0 {
		return 0
	}
	mut zr_un := []int{}
	for zr_i, zr_h in zr_claim_hits {
		if zr_h == 0 {
			zr_un << zr_claim_lines[zr_i]
		}
	}
	zr_un.sort()
	for zr_l in zr_un {
		eprintln('claim never reached at ${zr_claim_file}:${zr_l}')
	}
	eprintln('claims: ${zr_claims_n} checked, ${zr_claims_n - zr_claims_bad} held, ${zr_claims_bad} failed, ${zr_un.len} never reached')
	if zr_claims_bad > 0 || zr_un.len > 0 {
		return 1
	}
	return 0
}

// main's way out under --claims (a defer: a return from main too)
pub fn zr_claims_done() {
	zr_owed := zr_claims_end()
	if zr_owed != 0 {
		exit(zr_owed)
	}
}

// an error that left main under --claims: its words as zr_main_raised says them, then the
// summary; the run failed either way
@[noreturn]
pub fn zr_claims_raised(zr_e IError) {
	eprintln(zr_uncaught(zr_e))
	zr_claims_end()
	exit(1)
}

// sys.exit under --claims: the summary first; a code the program chose is kept
@[noreturn]
pub fn zr_claims_exit(zr_code int) {
	zr_owed := zr_claims_end()
	if zr_code != 0 {
		exit(zr_code)
	}
	exit(zr_owed)
}
