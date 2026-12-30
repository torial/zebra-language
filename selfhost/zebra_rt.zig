// Zebra selfhost runtime preamble — prepended verbatim to every file the selfhost compiler emits.
// Also embedded by the Zig-compiled backend (zebra-bootstrap.exe) via b.addOptions() in build.zig.
//
// HOW TO ADD A HELPER (non-GUI): edit this file directly, between the STDLIB_PREAMBLE_HELPERS_START
// and STDLIB_PREAMBLE_GUI_START markers.  That is the ONLY change needed — both backends pick it up
// automatically.  Do NOT regenerate from a .zbr emit.
//
// HOW TO ADD A GUI HELPER: edit inside the markers.  The Zig backend keeps the gui section inline
// in CodeGen.zig (conditional stub/glfw dispatch); the selfhost backend reads the whole file.


pub const std     = @import("std");
pub const builtin = @import("builtin");
pub var _io: std.Io = undefined;
pub var _args: std.process.Args = undefined;

// §28j: a minimal thread-safe allocator wrapper — a std.Io.Mutex around a child
// allocator's vtable. (Zig 0.16 dropped std.heap.ThreadSafeAllocator; SmpAllocator is a
// general malloc, wrong fit for our arena's bulk-free-at-end model.) `_allocator` selects
// the wrapper only when NOT `-fsingle-threaded` — the `--single-threaded` commitment
// emits `-fsingle-threaded`, so `builtin.single_threaded` is a comptime true there and
// the wrapper (and its mutex) is compiled out, leaving the bare arena.
pub const _TsAlloc = struct {
    child: std.mem.Allocator,
    mutex: std.Io.Mutex = .init,
    pub const _vt: std.mem.Allocator.VTable = .{ .alloc = _a, .resize = _r, .remap = _m, .free = _f };
    pub fn allocator(self: *_TsAlloc) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &_vt };
    }
    pub fn _a(ctx: *anyopaque, len: usize, al: std.mem.Alignment, ra: usize) ?[*]u8 {
        const self: *_TsAlloc = @ptrCast(@alignCast(ctx));
        self.mutex.lockUncancelable(_io);
        defer self.mutex.unlock(_io);
        return self.child.vtable.alloc(self.child.ptr, len, al, ra);
    }
    pub fn _r(ctx: *anyopaque, mem: []u8, al: std.mem.Alignment, new_len: usize, ra: usize) bool {
        const self: *_TsAlloc = @ptrCast(@alignCast(ctx));
        self.mutex.lockUncancelable(_io);
        defer self.mutex.unlock(_io);
        return self.child.vtable.resize(self.child.ptr, mem, al, new_len, ra);
    }
    pub fn _m(ctx: *anyopaque, mem: []u8, al: std.mem.Alignment, new_len: usize, ra: usize) ?[*]u8 {
        const self: *_TsAlloc = @ptrCast(@alignCast(ctx));
        self.mutex.lockUncancelable(_io);
        defer self.mutex.unlock(_io);
        return self.child.vtable.remap(self.child.ptr, mem, al, new_len, ra);
    }
    pub fn _f(ctx: *anyopaque, mem: []u8, al: std.mem.Alignment, ra: usize) void {
        const self: *_TsAlloc = @ptrCast(@alignCast(ctx));
        self.mutex.lockUncancelable(_io);
        defer self.mutex.unlock(_io);
        return self.child.vtable.free(self.child.ptr, mem, al, ra);
    }
};
// The shared program arena, wrapped so concurrent workers (ThreadPool/sys.go/Chan) can
// allocate without racing. Lifetime unchanged — ONE arena, freed at program end (no
// per-thread free → no cross-thread use-after-free). `_allocator` is re-set the same way
// in main() (see the codegen prologue); this file-scope init keeps the type correct.
pub var _arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
pub var _ts_alloc: _TsAlloc = .{ .child = _arena.allocator() };
// The program allocator: the mutex-wrapped arena by default; the bare arena under
// `-fsingle-threaded` (the `--single-threaded` commitment — comptime-selected, so the
// wrapper compiles out). Used in the file-scope init AND re-set in main() (codegen prologue).
pub fn _prog_alloc() std.mem.Allocator {
    return if (@import("builtin").single_threaded) _arena.allocator() else _ts_alloc.allocator();
}
pub var _allocator: std.mem.Allocator = _prog_alloc();
// String intern pool. The MAP lives on the page allocator (it is resized, and that frees
// an outgrown table); the STRINGS live in the program arena -- see _intern.
// Initialized eagerly so main modules (which never receive an _initAllocator call) can use _intern.
pub var _str_pool = std.StringHashMap([]const u8).init(std.heap.page_allocator);
// BUG-485: a host that embeds Zebra (`--library-mode`) installs its allocator here, and a
// library `main()` must not replace it on entry -- the host later frees Zebra-allocated
// memory with its own allocator ("Invalid free"). The prologue checks this flag.
pub var _host_alloc_set: bool = false;
pub var _host_alloc: std.mem.Allocator = undefined; // BUG-617: the host's, kept apart from `_allocator`
pub fn _initAllocator(a: std.mem.Allocator) void {
    _allocator = a;
    _host_alloc = a;
    _host_alloc_set = true;
}
// BUG-617: what a scoped `allocate Arena()` / `Debug()` block is backed by. It must FREE: the
// block used to be backed by `_allocator` -- the program arena, which frees nothing -- so its
// deinit handed every chunk back to an allocator that kept it, and the documented way to bound
// a loop's memory measured WORSE than doing nothing (1247 MB against 942 MB over a 100 MB file).
// Not `_allocator` for a nested block either: inside an outer block that is the outer scoped
// arena. A host that installed its own allocator (`--library-mode`) gets that one back: the
// host owns the accounting, and it frees.
// BUG-696: and not the page allocator either, which it was until 2026-11-10 -- that is a
// VirtualAlloc and a VirtualFree (mmap / munmap) per arena chunk, so a block per item cost
// several times the item's own work. smp_allocator keeps small freed blocks on per-thread
// freelists for reuse and still maps blocks of 64 KiB and up straight from the OS and hands
// them back on free, so a block still bounds memory. SmpAllocator asserts at comptime that
// the build is multi-threaded, so `--single-threaded` keeps the page allocator (the
// `comptime` keeps the other branch from being analysed at all).
pub fn _zbr_scoped_backing() std.mem.Allocator {
    if (_host_alloc_set) return _host_alloc;
    // GH-98: the page allocator maps and unmaps pages for every request, so a program running
    // many short blocks (an arena per tree in binarytrees) spent most of its time in the
    // kernel. A build that links libc -- every --release build does -- uses malloc, which
    // keeps freed memory for reuse. Only a single-threaded build without libc (the debug
    // fast path with --single-threaded) still goes to the OS.
    if (comptime @import("builtin").single_threaded) {
        if (comptime @import("builtin").link_libc) return std.heap.c_allocator;
        return std.heap.page_allocator;
    }
    return std.heap.smp_allocator;
}
// BUG-356: a shared library (`zebra --shared`) has no main() to hand it an Io, so `_io`
// stayed `undefined` and the first File/print/sleep inside the library faulted. The
// @export factory calls this before constructing the singleton: one Threaded Io owned by
// the library, created on first use. Idempotent; a host that is itself a Zebra program
// has its own runtime copy (statically linked into each side), so nothing is shared.
var _lib_io_threaded: std.Io.Threaded = undefined;
var _lib_inited: bool = false;
pub fn _libInit() void {
    if (_lib_inited) return;
    _lib_inited = true;
    _lib_io_threaded = std.Io.Threaded.init(std.heap.page_allocator, .{});
    _io = _lib_io_threaded.io();
}
pub fn _initIo(io: std.Io) void {
    _io = io;
    // BUG-153: a module's deferred globals (HashMap/Set/Atomic) are assigned here,
    // after both _allocator (set by the preceding _initAllocator) and _io are live.
    // _initModuleVars() removed: per-program, driven from the entry point.
}
// === STDLIB_PREAMBLE_HELPERS_START ===
/// The compiler's version -- the ONE place it is written. `zebra --version` prints it
/// (selfhost/main.zbr versionBanner) and .github/workflows/release.yml refuses a tag
/// that does not spell it (tag = v<_zbr_version>_zig<zig major.minor>). Bump here.
pub const _zbr_version: []const u8 = "1.0.0-dev";
/// NESTED CONTAINERS ARE HEAP-BOXED (2026-09-24, BUG-314's other half): a List's element
/// or a HashMap's value that is itself a List / HashMap / Set is stored as a pointer, so
/// `.at(i)` / `.get(k)` alias the parent's slot. Codegen wraps the value at every STORE
/// site (`add`, `set`, `put`, a literal element) in _zbr_boxed: a container VALUE is
/// copied into a fresh heap box, an existing box (a pointer -- what `.at()` returned)
/// passes through, so `parent.add(other.at(0))` shares rather than copies.
/// BUG-473: the VALUE behind a single pointer, or the value itself. A `^U?` field unwrapped
/// with `if x.f as u` binds a `*U`; Zig auto-dereferences a pointer for FIELD access, so the
/// payload read worked, but a tag comparison (`u == .box`) and a `switch (u)` did not
/// ("incompatible types: '*Shape' and '@EnumLiteral()'"). Every union tag test and every
/// `branch` goes through this; for a non-pointer it is the identity and inlines away.
pub fn _ZbrValOf(comptime T: type) type {
    return switch (@typeInfo(T)) {
        .pointer => |pi| if (pi.size == .one) pi.child else T,
        else => T,
    };
}
pub inline fn _zbr_val(v: anytype) _ZbrValOf(@TypeOf(v)) {
    const ti = @typeInfo(@TypeOf(v));
    if (comptime ti == .pointer and ti.pointer.size == .one) return v.*;
    return v;
}
pub fn _zbr_boxed(v: anytype) _ZbrBoxOf(@TypeOf(v)) {
    const T = @TypeOf(v);
    if (comptime @typeInfo(T) == .pointer) return v;
    const p = _allocator.create(T) catch @panic("OOM");
    p.* = v;
    return p;
}
// BUG-584: the value type a `*T` / `?*T` slot points at -- how a value is boxed into a
// `^T` field of a type declared in ANOTHER module, whose name may not be in scope here
// (`x.s = lib.Shape.dot`: a payload-less variant is an enum literal, so @TypeOf(value)
// would name the tag type, not the union).
pub fn _ZbrSlotChild(comptime S: type) type {
    const P = if (@typeInfo(S) == .optional) @typeInfo(S).optional.child else S;
    return @typeInfo(P).pointer.child;
}
pub fn _ZbrBoxOf(comptime T: type) type {
    return if (@typeInfo(T) == .pointer) T else *T;
}
// BUG-501 1d: which representation a List/HashMap/Set has. false = a value
// (std.ArrayList); true = a pointer to a heap header. The shims that let codegen emit the
// same text under both (`_zbr_ref`, `_zbr_cderef`, `_zbr_unboxed`) were deleted 2026-10-27,
// once the N-1 anchor read its own runtime (BUG-543) and nothing here called them.
pub const _zbr_ref_containers = true;
// sys.sleep(ms): Zig 0.16 removed std.Thread.sleep; sleeping now goes through the
// Io interface.  Cancellation is benign here (we only sleep to pace/poll), so swallow it.
pub fn _sysSleep(ms: i64) void {
    // `.awake` is 0.16's monotonic clock (the old CLOCK_MONOTONIC).
    std.Io.sleep(_io, std.Io.Duration.fromMilliseconds(ms), .awake) catch {};
}
// The intern pool is ONE global map, and interning happens on every store of a `str` into a
// class field -- so a ThreadPool or sys.go worker doing that raced every other worker on an
// unlocked StringHashMap: `panic: reached unreachable code` in 7 of 20 runs of the book's
// ch14c parallel-files example, 20 of 20 with four workers, and 0 of 20 for the same
// program storing an int (2026-09-25). `_allocator` was already mutex-wrapped; this map
// never was. Same rule as `_TsAlloc`: the lock compiles out under `-fsingle-threaded`.
pub var _str_pool_mutex: std.Io.Mutex = .init;
pub fn _intern(s: []const u8) []const u8 {
    const threaded = comptime !@import("builtin").single_threaded;
    if (threaded) _str_pool_mutex.lockUncancelable(_io);
    defer if (threaded) _str_pool_mutex.unlock(_io);
    if (_str_pool.get(s)) |existing| return existing;
    // BUG-618: the copy goes to the PROGRAM arena, which lives until exit like the pool.
    // It was a page-allocator dupe -- a whole page (64 KB of reserve on Windows) for every new
    // string, and codegen interns every str stored into a field or container, so dynamic
    // text (a timer label, an attribute) cost a page per value: 50,000 field stores of
    // ~10-byte strings committed 202 MB. Not `_allocator`: inside an `allocate` block that
    // is the scoped arena, and the pool would then hand out freed memory after the block.
    const owned = _prog_alloc().dupe(u8, s) catch @panic("OOM");
    _str_pool.put(owned, owned) catch @panic("OOM");
    _zbr_cens_intern(owned.len);
    return owned;
}

// Normalize a filesystem path for the host OS.  On Windows, std.Io.Dir's
// createFile rejects an absolute path containing backslashes mixed with
// forward slashes (OBJECT_NAME_INVALID) — e.g. an output dir like
// "C:\dir" joined with "/name.zig".  Forward-slash absolute paths work
// everywhere, so collapse backslashes to forward slashes.  Returns the
// input unchanged when there is nothing to normalize.
pub fn _zbr_norm_path(p: []const u8) []const u8 {
    if (std.mem.indexOfScalar(u8, p, '\\') == null) return p;
    const buf = _allocator.alloc(u8, p.len) catch return p;
    for (p, 0..) |c, i| buf[i] = if (c == '\\') '/' else c;
    return buf;
}

pub const _Stringable = struct {
    ptr:         *anyopaque,
    toString_fn: *const fn (*anyopaque) []const u8,
    pub fn toString(self: _Stringable) []const u8 {
        return self.toString_fn(self.ptr);
    }
};
// `if x orelse d as n`: a non-optional value presented as an optional, so the capture
// form binds it (always). Evaluated once; the type is the value's own.
pub inline fn _zbr_some(v: anytype) ?@TypeOf(v) { return v; }
// `at`: the `<file>:<line>` of the raise that set this, "" when unknown -- kept out of
// `message`, which is the user's own text (a caught `e.message` must not change).
pub const _ZebraErrorCtx = struct { message: []const u8 = "", details: ?_Stringable = null, at: []const u8 = "" };
pub threadlocal var _error_ctx: _ZebraErrorCtx = .{};
// Shifts. A BARE `a << b` DOES NOT COMPILE in Zig: the shift amount must coerce to
// Log2Int(T) -- u6 for a 64-bit operand -- so `a << b` on two i64s is
// `error: expected type 'u6', found 'i64'`. CodeGen carried `.shl => "<<"` for months
// and it had never been type-checked, because no parser rule could reach it.
//
// std.math.shl/shr are TOTAL: no UB and no panic at ANY shift amount. Measured on i64
// -8: shl by 70 -> 0, shr by 70 -> -1 (saturates to the sign bit, which is what Python
// does too). A negative amount shifts the other way.
//
// THE SHIFT KIND FOLLOWS THE OPERAND TYPE, which is the whole reason Zebra needs no
// `>>>`: @TypeOf(a) is i64 for a signed operand (arithmetic shift, sign-extends) and u64
// for an unsigned one (logical shift, zero-fills). Same 64 bits in, different result out
// -- measured: i64 -8 >> 1 = -4, u64 0xFF..F8 >> 1 = 9223372036854775804.
//
// Written as FUNCTIONS rather than an inline labeled block so that nested shifts work:
// Zig forbids shadowing, so `1 << b << b` lowered to nested blocks would collide on the
// temporary's name. A call argument is also evaluated exactly once, so a side-effecting
// left operand stays correct.
// A LITERAL-ONLY shift (`1 << 3`) arrives as comptime_int, which has no Log2Int -- and
// std.math.shl answers that with `comptime unreachable`, i.e. the build dies inside zig's
// own std rather than saying anything about the user's program. Zebra's `int` is i64, so
// a comptime_int operand becomes i64 and everything else keeps its own type.
// Found by test/bitwise_semantics_test.zbr, which shifts literals; the golden-vector
// fixture never would have, because all 24 of its operands are typed `uint` variables.
// BUG-301. `${n:c}` renders one BYTE and Zig's {c} takes a u8, so a computed `int` has to
// narrow. Neither builtin does it alone: @truncate REFUSES a signed source, and @bitCast
// REFUSES a width change (i64 -> u8 is not a bitcast). Hence bitcast to the same-width
// unsigned, then truncate.
//
// A HELPER RATHER THAN AN INLINE EMIT, because the inline form broke the LITERAL case that
// already worked: `@bitCast` cannot take a comptime_int, so `"${206:c}"` became
// `error: cannot @bitCast from 'comptime_int'`. The `@as(i64, x)` here coerces a literal
// and passes a runtime i64 through unchanged, so both paths share one shape.
//
// TRUNCATING, NOT CHECKED: @intCast is undefined behaviour in ReleaseFast, which is what
// `zebra --release` ships, and keeping UB out of the shipping configuration is what
// tools/lint_oom_unreachable.py exists for. Truncation is always defined and matches Go's
// `byte(n)` and Rust's `as u8`. 0x1CE renders as 0xCE; -50 renders as 206.
// ── BUG-313: CHECKED INDEXING ───────────────────────────────────────────────────────────
// `.at(i)` used to lower to raw `items[@intCast(i)]`. Zig checks that in Debug and
// ReleaseSafe and NOT in ReleaseFast, which is what `zebra --release` passes -- so a
// shipped build read out of bounds, INVENTED a value, and carried on. Measured both doors:
// an index past the end returned 0, and a NEGATIVE index (a Python reflex: `xs.at(-1)`)
// wrapped through the @intCast to a huge usize and also returned 0.
//
// Knuth, p.271, citing Wirth and Hoare: "I believe that range checking should be used far
// more often than it currently is, but not everywhere" -- and that a well-designed `for`
// lets even a simple compiler avoid most checks inside loops. This is the "far more often"
// half; the elision half needs the range-`for` to carry a provable bound.
//
// THE CONTAINER IS A PARAMETER, not re-emitted at the use site, so a side-effecting
// receiver (`foo().at(i)`) is evaluated ONCE. Emitting `xs.items[chk(i, xs.items.len)]`
// would evaluate it twice.
//
// THE SIGN TEST MUST COME FIRST: `@intCast` of a negative i64 traps in debug and wraps in
// ReleaseFast, which is the second door itself. Zig's `or` short-circuits, so the cast is
// only reached once the sign is known good.
pub inline fn _zbr_at(xs: anytype, i: i64) std.meta.Elem(@TypeOf(xs)) {
    if (i < 0 or @as(usize, @intCast(i)) >= xs.len)
        std.debug.panic("index out of range: {d} (length {d})", .{ i, xs.len });
    return xs[@intCast(i)];
}
// BUG-889/890: an element as a PLACE -- `vs[i].x = v`, `vs[i].bump(d)` -- is reached through a
// pointer into the list's storage, checked as _zbr_at is. Codegen asks for it only AFTER the
// arguments (or the assigned value) have run, so a call that grew the list writes into the
// storage it has now, never into the buffer it left.
pub inline fn _zbr_at_ptr(xs: anytype, i: i64) *std.meta.Elem(@TypeOf(xs)) {
    if (i < 0 or @as(usize, @intCast(i)) >= xs.len)
        std.debug.panic("index out of range: {d} (length {d})", .{ i, xs.len });
    return &xs[@intCast(i)];
}
// The same for a map's value (`m[k].x = v`). An absent key panics with the words the V route's
// fetch uses.
pub fn _zbr_map_ptr(m: anytype, k: anytype) @TypeOf(m.getPtr(k).?) {
    if (m.getPtr(k)) |p| return p;
    const KI = @typeInfo(@TypeOf(k));
    const is_str = comptime KI == .pointer and (KI.pointer.child == u8 or
        (@typeInfo(KI.pointer.child) == .array and @typeInfo(KI.pointer.child).array.child == u8));
    if (is_str) std.debug.panic("fetch: no such key: {s}", .{k});
    std.debug.panic("fetch: no such key: {any}", .{k});
}
// BUG-910: after a method ran on the place of element i, given the pointer and the count taken
// when the place was reached. A method that grew or shrank its own list (through another name
// for it) may have held a receiver the list moved away from: what it wrote is lost. Named, not
// passed, in every build mode. The COUNT is the rule (both seats, 2026-12-05): whether a growth
// moves the storage depends on the room the list happened to have, and a program must not be
// right by that luck; the address stays for a move the count cannot see. (Not seen: one element
// removed before i and one added in the same method, in room the list had.) The V route's
// ZList.placed / ZMap.placed, the same words.
pub fn _zbr_placed_list(xs: anytype, i: i64, p: anytype, n: usize) void {
    if (xs.len != n or i < 0 or @as(usize, @intCast(i)) >= xs.len or &xs[@intCast(i)] != p)
        std.debug.panic("the list was grown or shrunk while a method ran on its element", .{});
}
// The map's: the count is what it was, the key is still there, and its value is where the
// method's receiver was (a key removed and another added leaves the count and may still move it).
pub fn _zbr_placed_map(m: anytype, k: anytype, p: anytype, n: anytype) void {
    const q = m.getPtr(k);
    if (m.count() != n or q == null or q.? != p)
        std.debug.panic("the map's entry moved or was removed while a method ran on it", .{});
}
pub inline fn _zbr_set(xs: anytype, i: i64, v: std.meta.Elem(@TypeOf(xs))) void {
    if (i < 0 or @as(usize, @intCast(i)) >= xs.len)
        std.debug.panic("index out of range: {d} (length {d})", .{ i, xs.len });
    xs[@intCast(i)] = v;
}

pub inline fn _zbr_byte(x: anytype) u8 {
    return @truncate(@as(u64, @bitCast(@as(i64, x))));
}

// BUG-534: the checked integer conversions (`n.toUint64()`, `u.toInt()`...). Out of range
// TRAPS in every build mode: @intCast there is a panic in Debug but undefined behaviour in
// ReleaseFast, which is what `zebra --release` ships. `name` is the Zebra type, for the message.
pub fn _zbr_int_to(comptime T: type, comptime name: []const u8, x: anytype) T {
    return std.math.cast(T, x) orelse std.debug.panic("integer conversion out of range: {d} does not fit in {s}", .{ x, name });
}

// GH-75: four traps that printed Zig's own panic text, which names no Zebra operation
// ("integer does not fit in destination type" for two different calls). Each checks
// explicitly and panics with the operation and the value, so the words are the same in
// every build mode.
//
// `s[a..b]` on a str. Only a `[]const u8` is taken: returning a slice of a by-value
// array parameter would dangle. The SIGN TESTS COME FIRST, as in _zbr_at: `@intCast` of a
// negative is the very trap being replaced, and `or` short-circuits before the casts.
pub inline fn _zbr_str_slice(s: []const u8, a: i64, b: i64) []const u8 {
    if (a < 0 or b < a or @as(usize, @intCast(b)) > s.len)
        std.debug.panic("slice out of range: [{d}..{d}] (length {d})", .{ a, b, s.len });
    return s[@intCast(a)..@intCast(b)];
}
// `f.toInt()` on a float. Written so NaN FAILS the test (every comparison with NaN is
// false); the bounds are -2^63 (exact, and a valid i64) and 2^63 (exclusive).
pub fn _zbr_float_to_int(f: f64) i64 {
    if (!(f >= -9.223372036854775808e18 and f < 9.223372036854775808e18)) {
        // A NaN's sign bit means nothing to a reader (0.0/0.0 prints "-nan" on x86).
        if (std.math.isNan(f)) std.debug.panic("float conversion out of range: nan does not fit in int", .{});
        std.debug.panic("float conversion out of range: {e} does not fit in int", .{f});
    }
    return @intFromFloat(f);
}
// `Math.abs(n)` for an integer has n's own type (GH-79: the checker types it so, and no
// wider type exists for int128); at that type's minimum it has no value, and says which
// type. Unsigned (byte, uintN) is the identity. A bare literal is an `int`.
fn _ZbrAbsT(comptime T: type) type {
    return if (T == comptime_int) i64 else T;
}
fn _zbr_int_type_name(comptime T: type) []const u8 {
    const info = @typeInfo(T).int;
    if (info.signedness == .unsigned) return if (info.bits == 8) "byte" else std.fmt.comptimePrint("uint{d}", .{info.bits});
    return if (info.bits == 64) "int" else std.fmt.comptimePrint("int{d}", .{info.bits});
}
pub inline fn _zbr_abs_int(x: anytype) _ZbrAbsT(@TypeOf(x)) {
    const T = _ZbrAbsT(@TypeOf(x));
    const v: T = x;
    if (@typeInfo(T).int.signedness == .unsigned) return v;
    return std.math.cast(T, @abs(v)) orelse std.debug.panic("integer overflow: Math.abs({d}) does not fit in {s}", .{ v, comptime _zbr_int_type_name(T) });
}
// GH-148: a char's isAlpha / isDigit / isWhitespace / isUpper / isLower / toUpper / toLower
// ask the CODE POINT. Past 127 it is none of the five and is its own upper and lower case,
// as on the V route. These used to cut the code point to its low byte first, so U+0130 was
// a digit and U+0141 upper-cased to `A`.
pub inline fn _zbr_char_is_alpha(c: anytype) bool { const v: u21 = c; return v < 128 and std.ascii.isAlphabetic(@intCast(v)); }
pub inline fn _zbr_char_is_digit(c: anytype) bool { const v: u21 = c; return v < 128 and std.ascii.isDigit(@intCast(v)); }
pub inline fn _zbr_char_is_space(c: anytype) bool { const v: u21 = c; return v < 128 and std.ascii.isWhitespace(@intCast(v)); }
pub inline fn _zbr_char_is_upper(c: anytype) bool { const v: u21 = c; return v < 128 and std.ascii.isUpper(@intCast(v)); }
pub inline fn _zbr_char_is_lower(c: anytype) bool { const v: u21 = c; return v < 128 and std.ascii.isLower(@intCast(v)); }
pub inline fn _zbr_char_to_upper(c: anytype) u21 { const v: u21 = c; return if (v < 128) std.ascii.toUpper(@intCast(v)) else v; }
pub inline fn _zbr_char_to_lower(c: anytype) u21 { const v: u21 = c; return if (v < 128) std.ascii.toLower(@intCast(v)) else v; }
// `sb.appendChar(c)`: the argument is one byte.
pub inline fn _zbr_char_byte(c: anytype) u8 {
    return std.math.cast(u8, c) orelse std.debug.panic("appendChar: {d} is not a byte (0..255)", .{c});
}

inline fn _zbr_shift_t(comptime T: type) type {
    return if (T == comptime_int) i64 else T;
}
pub inline fn _zbr_shl(a: anytype, b: anytype) _zbr_shift_t(@TypeOf(a)) {
    const T = _zbr_shift_t(@TypeOf(a));
    return std.math.shl(T, @as(T, a), b);
}
pub inline fn _zbr_shr(a: anytype, b: anytype) _zbr_shift_t(@TypeOf(a)) {
    const T = _zbr_shift_t(@TypeOf(a));
    return std.math.shr(T, @as(T, a), b);
}
// `a <<| b`, saturating shift left. Zig's `<<|` refuses a signed amount, so the amount is
// converted here; any non-negative amount saturates (3 <<| 70 is maxInt). A negative
// amount shifts right, as it does for `<<` (std.math.shl), where nothing can saturate.
pub inline fn _zbr_shl_sat(a: anytype, b: anytype) _zbr_shift_t(@TypeOf(a)) {
    const T = _zbr_shift_t(@TypeOf(a));
    const x: T = a;
    if (b < 0) return std.math.shl(T, x, b);
    return x <<| @as(u64, @intCast(b));
}

// SIMD (QUICKSTART §32). Comparison operators on vectors are native Zig and yield
// @Vector(N, bool) -- a `boolxN` in Zebra. These helpers carry the pieces that need a
// comptime type: select, the mask count, lane conversion and a splat whose scalar may be
// wider than the lane (an `int` into u8 lanes -- the BUG-431 shape).
pub inline fn _zbr_vec_select(m: anytype, a: anytype, b: anytype) @TypeOf(a) {
    return @select(@typeInfo(@TypeOf(a)).vector.child, m, a, b);
}
pub inline fn _zbr_vec_count(m: anytype) i64 {
    const n = @typeInfo(@TypeOf(m)).vector.len;
    const ones: @Vector(n, u16) = @splat(1);
    const zeros: @Vector(n, u16) = @splat(0);
    return @as(i64, @reduce(.Add, @select(u16, m, ones, zeros)));
}
// A value into an integer lane that cannot hold it TRAPS, in every build mode, naming the
// value and the lane type: @intCast / @intFromFloat are a panic in Debug but undefined
// behaviour in ReleaseFast, where `u8x16.splat(300)` gave lanes of 44 and a float past
// int32 gave int32's minimum. Same words as `n.toInt8()` / `f.toInt()`.
fn _zbr_lane_float_fits(comptime T: type, f: anytype) bool {
    const info = @typeInfo(T).int;
    const t: f64 = @trunc(@as(f64, @floatCast(f)));
    const hi: f64 = comptime std.math.ldexp(@as(f64, 1.0), if (info.signedness == .signed) info.bits - 1 else info.bits);
    const lo: f64 = if (info.signedness == .signed) -hi else 0.0;
    return t >= lo and t < hi; // NaN fails both
}
pub inline fn _zbr_lane_int(comptime T: type, v: anytype) T {
    return std.math.cast(T, v) orelse std.debug.panic("integer conversion out of range: {d} does not fit in {s}", .{ v, comptime _zbr_int_type_name(T) });
}
pub inline fn _zbr_lane_from_float(comptime T: type, f: anytype) T {
    if (!_zbr_lane_float_fits(T, f)) {
        if (std.math.isNan(f)) std.debug.panic("float conversion out of range: nan does not fit in {s}", .{comptime _zbr_int_type_name(T)});
        std.debug.panic("float conversion out of range: {e} does not fit in {s}", .{ f, comptime _zbr_int_type_name(T) });
    }
    return @intFromFloat(f);
}
pub inline fn _zbr_vec_scalar(comptime T: type, v: anytype) T {
    // a scalar into a lane type: int->int narrows/widens (checked), float<->float with
    // @floatCast, int->float with @floatFromInt, float->int (checked); comptime
    // literals coerce.
    const S = @TypeOf(v);
    if (S == comptime_int or S == comptime_float) return @as(T, v);
    return switch (@typeInfo(T)) {
        .int => switch (@typeInfo(S)) {
            .int => _zbr_lane_int(T, v),
            .float => _zbr_lane_from_float(T, v),
            else => @as(T, v),
        },
        .float => switch (@typeInfo(S)) {
            .int => @as(T, @floatFromInt(v)),
            .float => @as(T, @floatCast(v)),
            else => @as(T, v),
        },
        else => @as(T, v),
    };
}
// `v.sum()` / `a.dot(b)` on integer lanes: the total is taken wider and TRAPS when the
// lane type cannot hold it. `@reduce(.Add)` wraps silently in every build mode (sixteen
// byte lanes of 20 summed to 64), where a scalar or lane-wise `+` traps. Lanes of up to
// 32 bits reduce as a 64-bit vector (no total of <= 2^31 lanes can overflow it); 64-bit
// lanes add in a 128-bit SCALAR loop, because a reduce over a 128-bit vector came back
// as total * 2^64 in ReleaseFast (measured 2026-12-14).
pub inline fn _zbr_vec_sum(comptime what: []const u8, v: anytype) @typeInfo(@TypeOf(v)).vector.child {
    const T = @typeInfo(@TypeOf(v)).vector.child;
    const n = @typeInfo(@TypeOf(v)).vector.len;
    if (@typeInfo(T) != .int or @typeInfo(T).int.bits > 64) return @reduce(.Add, v);
    const signed = @typeInfo(T).int.signedness == .signed;
    const total = if (@typeInfo(T).int.bits <= 32)
        @reduce(.Add, @as(@Vector(n, if (signed) i64 else u64), v))
    else blk: {
        const lanes: [n]T = v;
        var acc: if (signed) i128 else u128 = 0;
        for (lanes) |x| acc += x;
        break :blk acc;
    };
    return std.math.cast(T, total) orelse std.debug.panic("integer overflow: {s} is {d}, which does not fit in {s}", .{ what, total, comptime _zbr_int_type_name(T) });
}
pub inline fn _zbr_vec_splat(comptime V: type, v: anytype) V {
    return @splat(_zbr_vec_scalar(@typeInfo(V).vector.child, v));
}
pub inline fn _zbr_vec_cast(comptime V: type, src: anytype) V {
    // lane-wise conversion between vector types of the same length
    const T = @typeInfo(V).vector.child;
    const S = @typeInfo(@TypeOf(src)).vector.child;
    if (S == T) return src;
    // a lane that does not fit traps, naming the first such lane (see _zbr_lane_int)
    if (@typeInfo(T) == .int) {
        const lanes: [@typeInfo(V).vector.len]S = src;
        for (lanes) |x| _ = _zbr_vec_scalar(T, x);
    }
    return switch (@typeInfo(T)) {
        .int => switch (@typeInfo(S)) {
            .int => @as(V, @intCast(src)),
            .float => @as(V, @intFromFloat(src)),
            else => @compileError("SIMD cast: unsupported source lane type"),
        },
        .float => switch (@typeInfo(S)) {
            .int => @as(V, @floatFromInt(src)),
            .float => @as(V, @floatCast(src)),
            else => @compileError("SIMD cast: unsupported source lane type"),
        },
        else => @compileError("SIMD cast: unsupported target lane type"),
    };
}

// Cues: a `cue compare(other: T): int` / `cue equals` / `cue hash` on a user type is a
// method the compiler calls for you. The comparison helpers and the sort look for them
// by name on the (pointer-unwrapped) type; `_zbr_CueCtx` is the HashMap context that
// routes `hash`/`equals` to the cues.
pub inline fn _zbr_has_cue(comptime T: type, comptime name: []const u8) bool {
    const U = switch (@typeInfo(T)) {
        .pointer => |p| p.child,
        else => T,
    };
    return switch (@typeInfo(U)) {
        .@"struct", .@"union", .@"enum" => @hasDecl(U, name),
        else => false,
    };
}
// BUG-453: a cue whose body calls a field method (`return .amount.toInt()`) takes `*T`,
// and every helper here holds its operand BY VALUE, which a `*T` method cannot bind to.
// So each cue call goes through a local copy; `_ = &c` stops Zig calling the local
// never-mutated when the cue takes `*const T` instead. Same for classes (a copied pointer).
pub fn _zbr_CueCtx(comptime K: type) type {
    return struct {
        pub fn hash(_: @This(), k: K) u64 {
            var kc = k;
            _ = &kc;
            const h = kc.hash();
            return switch (@typeInfo(@TypeOf(h))) {
                .int => |i| if (i.signedness == .signed) @as(u64, @bitCast(@as(i64, h))) else @as(u64, h),
                else => @as(u64, h),
            };
        }
        pub fn eql(_: @This(), a: K, b: K) bool {
            var ac = a;
            _ = &ac;
            return ac.equals(b);
        }
    };
}
// BUG-609: an enum value's position in its declaration. Not @intFromEnum: a backed enum
// (`enum Status(int)` with `hi = 5` before `lo = 1`) would then order by its values, and
// enums order by DECLARATION (Sean, 2026-10-21).
pub fn _zbr_enum_ord(x: anytype) usize {
    const info = @typeInfo(@TypeOf(x)).@"enum";
    const v = @intFromEnum(x);
    if (comptime @hasField(@TypeOf(info), "field_values")) { // Zig 0.17
        inline for (info.field_values, 0..) |fv, i| {
            if (v == fv) return i;
        }
    } else { // Zig 0.16
        inline for (info.fields, 0..) |f, i| {
            if (v == f.value) return i;
        }
    }
    @panic("enum value outside its declaration");
}
// BUG-610: a string operand is any u8 slice or pointer-to-u8-array, not only `[]const u8`:
// a literal on the LEFT (`"x" >= s`) is `*const [N:0]u8`, and `toString()` can return `[]u8`.
// Either fell through to Zig's `<`, which slices do not have. Fields read the same in 0.16
// and 0.17 (`size`, `child`).
pub inline fn _zbr_is_strlike(comptime T: type) bool {
    const i = @typeInfo(T);
    if (i != .pointer) return false;
    if (i.pointer.size == .slice) return i.pointer.child == u8;
    if (i.pointer.size == .one) {
        const c = @typeInfo(i.pointer.child);
        return c == .array and c.array.child == u8;
    }
    return false;
}
pub inline fn _zbr_as_str(x: anytype) []const u8 {
    return x;
}
pub fn _zebra_lt(a: anytype, b: anytype) bool {
    if (comptime _zbr_is_strlike(@TypeOf(a))) return std.mem.lessThan(u8, _zbr_as_str(a), _zbr_as_str(b));
    if (comptime _zbr_has_cue(@TypeOf(a), "compare")) { var ac = a; _ = &ac; return ac.compare(b) < 0; }
    // BUG-609: an enum orders by declaration (Sean, 2026-10-21).
    if (comptime @typeInfo(@TypeOf(a)) == .@"enum") return _zbr_enum_ord(a) < _zbr_enum_ord(b);
    return a < b;
}
pub fn _zebra_le(a: anytype, b: anytype) bool {
    if (comptime _zbr_is_strlike(@TypeOf(a))) return std.mem.order(u8, _zbr_as_str(a), _zbr_as_str(b)) != .gt;
    if (comptime _zbr_has_cue(@TypeOf(a), "compare")) { var ac = a; _ = &ac; return ac.compare(b) <= 0; }
    // BUG-609: an enum orders by declaration (Sean, 2026-10-21).
    if (comptime @typeInfo(@TypeOf(a)) == .@"enum") return _zbr_enum_ord(a) <= _zbr_enum_ord(b);
    return a <= b;
}
// BUG-669: `%` is @rem (BUG-236), and @rem(minInt, -1) is the one remainder Zig does not
// check: x86's idiv faults on it, so the program died with NO message, in Debug too. It
// traps with the overflow message instead, as `minInt / -1` does (Rust panics on it in
// every mode); any other remainder by -1 is 0, which @rem gives. Inline, so a remainder
// of two constants still folds.
pub inline fn _zbr_rem(a: anytype, b: anytype) @TypeOf(a, b) {
    const T = @TypeOf(a, b);
    if (comptime @typeInfo(T) == .int and @typeInfo(T).int.signedness == .signed) {
        if (b == -1 and a == std.math.minInt(T)) @panic("integer overflow");
    }
    return @rem(a, b);
}
pub fn _zebra_gt(a: anytype, b: anytype) bool {
    if (comptime _zbr_is_strlike(@TypeOf(a))) return std.mem.order(u8, _zbr_as_str(a), _zbr_as_str(b)) == .gt;
    if (comptime _zbr_has_cue(@TypeOf(a), "compare")) { var ac = a; _ = &ac; return ac.compare(b) > 0; }
    // BUG-609: an enum orders by declaration (Sean, 2026-10-21).
    if (comptime @typeInfo(@TypeOf(a)) == .@"enum") return _zbr_enum_ord(a) > _zbr_enum_ord(b);
    return a > b;
}
pub fn _zebra_ge(a: anytype, b: anytype) bool {
    if (comptime _zbr_is_strlike(@TypeOf(a))) return std.mem.order(u8, _zbr_as_str(a), _zbr_as_str(b)) != .lt;
    if (comptime _zbr_has_cue(@TypeOf(a), "compare")) { var ac = a; _ = &ac; return ac.compare(b) >= 0; }
    // BUG-609: an enum orders by declaration (Sean, 2026-10-21).
    if (comptime @typeInfo(@TypeOf(a)) == .@"enum") return _zbr_enum_ord(a) >= _zbr_enum_ord(b);
    return a >= b;
}
pub fn _zebra_eq(a: anytype, b: anytype) bool {
    if (comptime @TypeOf(a) == []const u8) return std.mem.eql(u8, a, b);
    return a == b;
}
pub fn _zebra_ne(a: anytype, b: anytype) bool {
    if (comptime @TypeOf(a) == []const u8) return !std.mem.eql(u8, a, b);
    return a != b;
}
pub fn _zbr_is_u8_like(comptime T: type) bool {
    if (T == []const u8 or T == []u8) return true;
    const ai = @typeInfo(T);
    if (ai == .pointer) {
        const ci = @typeInfo(ai.pointer.child);
        if (ci == .array and ci.array.child == u8) return true;
        if (ai.pointer.child == u8) return true;
    }
    return false;
}
/// `assert a == b` on two primitive operands (2026-09-15, the replacement for the freed
/// assert_eq/assert_ne/assert_true/assert_false): the failure names both operands.
fn _zbr_assert_fmt(comptime T: type) []const u8 {
    if (comptime _zbr_is_u8_like(T)) return "\"{s}\"";
    return switch (@typeInfo(T)) {
        .float, .comptime_float => "{d}",
        else => "{any}",
    };
}
pub fn _zbr_assert_cmp_msg(a: anytype, b: anytype, op: []const u8, loc: []const u8) []const u8 {
    const fmt = comptime "assert failed at {s}: left {s} right -- left: " ++ _zbr_assert_fmt(@TypeOf(a)) ++ ", right: " ++ _zbr_assert_fmt(@TypeOf(b));
    return std.fmt.allocPrint(_allocator, fmt, .{ loc, op, a, b }) catch "assert failed";
}
/// `assert a == b` when the checker could not type both sides: decide by TYPE at
/// comptime, the way the freed assert_eq helper (_zebra_assert_cmp, removed 2026-09-16) did.
pub fn _zbr_assert_any_eq(a: anytype, b: anytype) bool {
    if (comptime (_zbr_is_u8_like(@TypeOf(a)) and _zbr_is_u8_like(@TypeOf(b))))
        return std.mem.eql(u8, @as([]const u8, a), @as([]const u8, b));
    return a == b;
}
pub fn _zbr_assert_cmp_panic(a: anytype, b: anytype, op: []const u8, loc: []const u8) noreturn {
    std.debug.panic("{s}\n", .{_zbr_assert_cmp_msg(a, b, op, loc)});
}
pub fn _zbr_assert_cmp_err(ok: bool, a: anytype, b: anytype, op: []const u8, loc: []const u8) anyerror!void {
    if (!ok) {
        _error_ctx = .{ .message = _zbr_assert_cmp_msg(a, b, op, loc) };
        return error.ZebraError;
    }
}
/// BUG-386: a plain `assert` inside a `test_*` fn -- fails the test, not the process.
pub fn _zebra_assert_at(val: bool, msg: []const u8) anyerror!void {
    if (!val) {
        _error_ctx = .{ .message = msg };
        return error.ZebraError;
    }
}
// BUG-510: is T a STRING-shaped pointer -- a byte slice or a string literal's
// `*const [N:0]u8`? `_zebra_in` asked only "is it a pointer", so a CLASS element (`*T`)
// was compared with `std.mem.eql(u8, ...)` and `xs.contains(node)` failed inside zig. A
// class compares by identity (`==`), the answer `==` on two class values already gives.
fn _zbr_is_bytes(comptime T: type) bool {
    const ti = @typeInfo(T);
    if (ti != .pointer) return false;
    if (ti.pointer.child == u8) return true;
    if (ti.pointer.size == .one) {
        const ci = @typeInfo(ti.pointer.child);
        if (ci == .array and ci.array.child == u8) return true;
    }
    return false;
}
// BUG-506: `==` on two containers is STRUCTURAL (docs/design/container_reference_semantics.md
// §6.1, decided 2026-09-30): same length, and element-wise equal -- by content for strings,
// recursively for nested containers, by identity for class instances, `==` otherwise.
// Written against `_zbr_is_container` rather than the value type, so it survives the flip
// to reference semantics (a container reached through a pointer is dereferenced first).
fn _zbr_is_container(comptime T: type) bool {
    return @typeInfo(T) == .@"struct" and
        ((@hasField(T, "items") and @hasField(T, "capacity")) or
        (@hasDecl(T, "KV") and @hasDecl(T, "Entry") and @hasDecl(T, "getOrPut")));
}
fn _zbr_cont_ptr(comptime T: type) bool {
    return @typeInfo(T) == .pointer and @typeInfo(T).pointer.size == .one and
        _zbr_is_container(@typeInfo(T).pointer.child);
}
// Does T (a struct/union, or a single pointer to one -- a class instance) declare `equals`
// (a hand-written `cue equals`, or the one @derive(Eq) writes)?
fn _zbr_has_equals(comptime T: type) bool {
    const ti = @typeInfo(T);
    if (ti == .@"struct" or ti == .@"union") return @hasDecl(T, "equals");
    if (ti == .pointer and ti.pointer.size == .one) {
        const C = ti.pointer.child;
        const ci = @typeInfo(C);
        if (ci == .@"struct" or ci == .@"union") return @hasDecl(C, "equals");
    }
    return false;
}
// `==` on two Zebra values, as the language defines it, whatever the static types are
// (BUG-787/789/790 -- one decision shared by `==` with an optional side, a @derive(Eq)
// field, and `contains`/`in`):
//   - an optional side: both nil -> equal, one nil -> not, else compare the values
//     (either side may be the optional one, or both);
//   - strings by content; containers structurally (BUG-506);
//   - a type declaring `equals` (struct, union, or class) -> its `equals`;
//   - a tagged union -> same tag, then the payloads by this rule;
//   - a struct with no `equals` -> field by field by this rule;
//   - a slice or array -> same length, element-wise;
//   - everything else (numbers, bools, enums, a class with no `equals`) -> `==`, which
//     for a class is identity.
// BUG-788: every interface VTable carries one of these for the concrete type it was
// built for: the type's name (concrete identity) and `==` on two of it, unboxed.
pub const _ZbrIfaceEq = struct {
    tname: []const u8,
    eql: *const fn (a: *anyopaque, b: *anyopaque) bool,
};
pub fn _zbr_iface_eq_of(comptime T: type) _ZbrIfaceEq {
    return .{ .tname = @typeName(T), .eql = struct {
        fn _zbr_eq(a: *anyopaque, b: *anyopaque) bool {
            const x: *T = @ptrCast(@alignCast(a));
            const y: *T = @ptrCast(@alignCast(b));
            // A struct held by an interface is boxed (below): compare the values it holds.
            if (comptime @hasDecl(T, "_zbr_boxed")) return _zbr_val_eql(x.v, y.v);
            // A class is a pointer (its cue, else identity); a struct is a value (its
            // cue, else its fields).
            if (comptime @typeInfo(T) == .@"struct" and @hasField(T, "_type_tag")) return _zbr_val_eql(x, y);
            return _zbr_val_eql(x.*, y.*);
        }
    }._zbr_eq };
}
// `struct S implements I` (2026-11-29): an interface value is a pointer and a vtable, and
// a struct is a value, so converting one COPIES it into a heap box. The box starts with
// the `_type_tag` word every class starts with, which is what `iface is S` reads through
// `.ptr`; the interface's thunks reach the struct's methods through `.v`. The copy is the
// struct's own semantics (it is copied on assignment): a method called through the
// interface changes the box, never the variable it was converted from.
pub fn _ZbrStructBox(comptime S: type) type {
    return struct {
        _type_tag: u64,
        v: S,
        pub const _zbr_boxed = S;
        pub const _zbr_ifaces: []const u64 = if (@hasDecl(S, "_zbr_ifaces")) S._zbr_ifaces else &.{};
        comptime {
            // `is` reads the tag at offset 0; a layout that moved it would read the
            // struct's first field instead, so refuse to build rather than guess.
            if (@offsetOf(@This(), "_type_tag") != 0) @compileError("_ZbrStructBox(" ++ @typeName(S) ++ "): the type tag is not at offset 0");
        }
    };
}
// A pointer to a STRUCT that implements (it declares `_zbr_tag`; a class and a box carry a
// `_type_tag` field instead) is the struct's own `self` -- `this` handed on from inside one
// of its methods. It is copied like a value: storing the pointer aliased the caller's
// variable, and outlived it (Fable's attacker, 2026-11-29).
fn _zbr_is_struct_self_ptr(comptime T: type) bool {
    const ti = @typeInfo(T);
    if (ti != .pointer or ti.pointer.size != .one) return false;
    const C = ti.pointer.child;
    return @typeInfo(C) == .@"struct" and @hasDecl(C, "_zbr_tag") and !@hasField(C, "_type_tag");
}
fn _ZbrIfaceObj(comptime T: type) type {
    if (_zbr_is_struct_self_ptr(T)) return *_ZbrStructBox(@typeInfo(T).pointer.child);
    return if (@typeInfo(T) == .pointer) T else *_ZbrStructBox(T);
}
// What an interface's `from` stores behind `.ptr`: a class pointer as it is, a struct
// value (or a struct's own `self`) boxed as a copy. Anything else is not a Zebra type that
// can implement an interface.
pub fn _zbr_iface_obj(v: anytype) _ZbrIfaceObj(@TypeOf(v)) {
    const T = @TypeOf(v);
    if (comptime _zbr_is_struct_self_ptr(T)) return _zbr_iface_obj(v.*);
    if (comptime @typeInfo(T) == .pointer) return v;
    if (comptime !(@typeInfo(T) == .@"struct" and @hasDecl(T, "_zbr_tag"))) @compileError(@typeName(T) ++ " is neither a class nor a struct that implements an interface");
    const b = _allocator.create(_ZbrStructBox(T)) catch @panic("OOM");
    b.* = .{ ._type_tag = T._zbr_tag, .v = v };
    return b;
}
// BUG-825: a `^T?` (`?*T`) into a `T?` slot, and back. Codegen's optPtrMismatch decides,
// from the checker's types, that one of these applies; a mismatch it misjudged fails here
// at comptime rather than producing a wrong value.
pub fn _zbr_opt_deref(x: anytype) ?@typeInfo(@typeInfo(@TypeOf(x)).optional.child).pointer.child {
    return if (x) |p| p.* else null;
}
pub fn _zbr_opt_box(x: anytype) ?*@typeInfo(@TypeOf(x)).optional.child {
    if (x) |v| {
        const p = _allocator.create(@TypeOf(v)) catch @panic("OOM");
        p.* = v;
        return p;
    }
    return null;
}
fn _ZbrIfaceSelf(comptime T: type) type {
    return if (@hasDecl(T, "_zbr_boxed")) *T._zbr_boxed else *T;
}
// The receiver an interface thunk calls the method on: the struct inside a box, else the
// class instance itself.
pub fn _zbr_iface_self(comptime T: type, p: *anyopaque) _ZbrIfaceSelf(T) {
    const t: *T = @ptrCast(@alignCast(p));
    if (comptime @hasDecl(T, "_zbr_boxed")) return &t.v;
    return t;
}
fn _zbr_is_iface(comptime T: type) bool {
    return @typeInfo(T) == .@"struct" and @hasDecl(T, "VTable") and @hasField(T.VTable, "_eq");
}
fn _zbr_is_class_ptr(comptime T: type) bool {
    const ti = @typeInfo(T);
    if (ti != .pointer or ti.pointer.size != .one) return false;
    const C = ti.pointer.child;
    return @typeInfo(C) == .@"struct" and @hasField(C, "_type_tag");
}
pub fn _zbr_val_eql(x: anytype, y: anytype) bool {
    const T = @TypeOf(x);
    const U = @TypeOf(y);
    if (comptime T == @TypeOf(null)) {
        if (comptime @typeInfo(U) == .optional) return y == null;
        return U == @TypeOf(null);
    }
    if (comptime U == @TypeOf(null)) {
        if (comptime @typeInfo(T) == .optional) return x == null;
        return false;
    }
    if (comptime @typeInfo(T) == .optional) {
        if (x) |xv| return _zbr_val_eql(xv, y);
        if (comptime @typeInfo(U) == .optional) return y == null;
        return false;
    }
    if (comptime @typeInfo(U) == .optional) {
        if (y) |yv| return _zbr_val_eql(x, yv);
        return false;
    }
    if (comptime T == void) return true;
    // BUG-788: two interface values compare CONCRETELY -- the same concrete type, then
    // that type's own rule (its cue, identity for a class without one, a struct's
    // fields); different concrete types are unequal. Widening a value's static type to
    // an interface must not change what `==` answers.
    if (comptime _zbr_is_iface(T) and _zbr_is_iface(U)) {
        if (!std.mem.eql(u8, x.vtable._eq.tname, y.vtable._eq.tname)) return false;
        return x.vtable._eq.eql(x.ptr, y.ptr);
    }
    // ...and an interface value against a class value: the class is the concrete type.
    if (comptime _zbr_is_iface(T) and _zbr_is_class_ptr(U)) {
        if (!std.mem.eql(u8, x.vtable._eq.tname, @typeName(@typeInfo(U).pointer.child))) return false;
        return x.vtable._eq.eql(x.ptr, @ptrCast(@constCast(y)));
    }
    if (comptime _zbr_is_class_ptr(T) and _zbr_is_iface(U)) return _zbr_val_eql(y, x);
    if (comptime _zbr_is_bytes(T)) return std.mem.eql(u8, x, y);
    if (comptime _zbr_is_container(T) or _zbr_cont_ptr(T)) return _zbr_cont_eql(x, y);
    if (comptime _zbr_has_equals(T)) return x.equals(y);
    switch (comptime @typeInfo(T)) {
        .@"union" => |info| {
            if (comptime info.tag_type == null) return std.meta.eql(x, y);
            // BUG-806: a bare no-payload variant is the union's TAG in Zig (`x == Sh.none`).
            if (comptime U == info.tag_type.?) return x == y;
            if (std.meta.activeTag(x) != std.meta.activeTag(y)) return false;
            switch (x) {
                inline else => |xv, tag| return _zbr_val_eql(xv, @field(y, @tagName(tag))),
            }
        },
        .@"struct" => {
            // BUG-808: Zig 0.17's Type.Struct has no `fields`; go through the
            // dual-version helper, as _zbr_enum_ord and _zbr_field_types do.
            inline for (comptime _zbr_field_names(T)) |fname| {
                if (!_zbr_val_eql(@field(x, fname), @field(y, fname))) return false;
            }
            return true;
        },
        .array => {
            for (x, y) |xe, ye| {
                if (!_zbr_val_eql(xe, ye)) return false;
            }
            return true;
        },
        .pointer => |info| {
            if (comptime info.size == .slice) {
                if (x.len != y.len) return false;
                for (x, y) |xe, ye| {
                    if (!_zbr_val_eql(xe, ye)) return false;
                }
                return true;
            }
            return x == y;
        },
        else => return x == y,
    }
}
pub fn _zbr_cont_eql(a: anytype, b: anytype) bool {
    if (comptime _zbr_cont_ptr(@TypeOf(a))) return _zbr_cont_eql(a.*, b);
    if (comptime _zbr_cont_ptr(@TypeOf(b))) return _zbr_cont_eql(a, b.*);
    const A = @TypeOf(a);
    if (comptime @hasField(A, "items")) {
        if (a.items.len != b.items.len) return false;
        for (a.items, b.items) |x, y| {
            if (!_zbr_val_eql(x, y)) return false;
        }
        return true;
    }
    if (a.count() != b.count()) return false;
    var it = a.iterator();
    while (it.next()) |e| {
        const other = b.get(e.key_ptr.*) orelse return false;
        if (!_zbr_val_eql(e.value_ptr.*, other)) return false;
    }
    return true;
}
/// `item in container` — membership test for List, string (substring), HashMap, or @[...] tuple.
pub fn _zebra_in(item: anytype, container: anytype) bool {
    const C = @TypeOf(container);
    const I = @TypeOf(item);
    // BUG-452: a List/HashMap/Set PARAMETER that the function also mutates arrives as a
    // pointer (`*std.ArrayList(..)`); without this it fell through to the string branch
    // below and failed inside Zig. A pointer to a struct is always a container here --
    // a string is a slice, never a single-item pointer to a struct.
    if (comptime @typeInfo(C) == .pointer and @typeInfo(C).pointer.size == .one and
        @typeInfo(@typeInfo(C).pointer.child) == .@"struct")
        return _zebra_in(item, container.*);
    // Tuple/anonymous struct (from @[...] array literal) — inline iterate.
    if (comptime @typeInfo(C) == .@"struct" and @typeInfo(C).@"struct".is_tuple) {
        inline for (container) |elem| {
            if (comptime _zbr_is_bytes(I)) {
                if (std.mem.eql(u8, elem, item)) return true;
            } else {
                // BUG-790: as `==` decides it (a struct, a `cue equals`, an optional).
                if (_zbr_val_eql(elem, item)) return true;
            }
        }
        return false;
    }
    // Named struct types: ArrayList (has .items field) or HashMap (has .contains decl).
    if (comptime @typeInfo(C) == .@"struct") {
        if (comptime @hasField(C, "items")) {
            for (container.items) |elem| {
                if (comptime _zbr_is_bytes(I)) {
                    if (std.mem.eql(u8, elem, item)) return true;
                } else {
                    // `contains` / `in` is `==` on each element: a list of collections
                    // compares contents (BUG-506), a struct field by field or through its
                    // `equals`, a class through its `cue equals` (identity without one),
                    // an optional nil-aware (BUG-790; it was `elem == item`, which zig
                    // refuses on a struct and which skipped a class's cue).
                    if (_zbr_val_eql(elem, item)) return true;
                }
            }
            return false;
        }
        if (comptime @hasDecl(C, "contains")) return container.contains(item);
        return false;
    }
    // Pointer/array types: string substring check (coerce to []const u8).
    return std.mem.indexOf(u8, @as([]const u8, container), @as([]const u8, item)) != null;
}
/// `s + t` — string concatenation.
pub fn _str_concat(a: []const u8, b: []const u8, alloc: std.mem.Allocator) []const u8 {
    return std.mem.concat(alloc, u8, &.{ a, b }) catch @panic("OOM");
}
/// `s * n` — repeat string s n times.
pub fn _str_repeat(s: []const u8, n: anytype, alloc: std.mem.Allocator) []const u8 {
    const count: usize = @intCast(n);
    if (count == 0 or s.len == 0) return "";
    const buf = alloc.alloc(u8, s.len * count) catch @panic("OOM");
    for (0..count) |i| @memcpy(buf[i * s.len ..][0..s.len], s);
    return buf;
}
/// BUG-236's sibling, BUG-234: reverse a string by CODEPOINT, not by byte.
///
/// The old emit was `std.mem.reverse(u8, buf)`, which shreds every multi-byte
/// codepoint: `"世界"` came back as invalid UTF-8 with codePointCount 0, from input
/// that had 2. ASCII was unaffected, which is why the whole corpus was silent.
///
/// Walks the input item by item (`_zbr_utf8_next`, the same items `chars()` yields) and
/// copies each one's bytes, intact and in order, into descending slots of the output -- so
/// byte order within a codepoint is preserved while item order is reversed. A byte that is
/// not part of valid UTF-8 is an item of its own (BUG-703), so it moves as one byte.
pub fn _str_reverse(s: []const u8, alloc: std.mem.Allocator) []const u8 {
    if (s.len == 0) return "";
    const buf = alloc.alloc(u8, s.len) catch @panic("OOM");
    var i: usize = 0;
    var end: usize = s.len;
    while (i < s.len) {
        const start = i;
        _ = _zbr_utf8_next(s, &i);
        const n = i - start;
        end -= n;
        @memcpy(buf[end..][0..n], s[start..i]);
    }
    return buf;
}
// ── BUG-703: decoding a str that may not be UTF-8 (docs/design/str_invalid_utf8.md) ──────
//
// `chars()`, `codePointCount()`, `reverse()` and `toValidUtf8()` all walk a string with
// `_zbr_utf8_next`, so they agree on what the items are. A well-formed sequence (Unicode
// Table 3-7) is one item, its codepoint. Anything else -- a stray continuation byte, a
// truncated sequence, an overlong, an encoded surrogate, a value above U+10FFFF -- yields
// its FIRST byte b as the escape char U+DC00+b and resumes at the next byte (PEP 383's
// surrogateescape). No valid UTF-8 decodes to U+DC80..U+DCFF, so an escape char never
// collides with real text, and `_zbr_char_text` writes it back as the original byte: a
// string rebuilt char by char is byte-identical to its input, for EVERY byte string.
//
// It never panics and never reads past `s`. std's `Utf8View.initUnchecked(...)` iterator,
// which the `chars()` loop used before, decodes with `catch unreachable` inside std --
// a panic in Debug and undefined behaviour in --release, where it segfaulted.
// The V route implements the same rules in zebra_rt.v; v_poc_utf8.zbr diffs the two.
pub const _ZBR_ESC_BASE: u21 = 0xDC00;
pub fn _zbr_utf8_next(s: []const u8, i: *usize) u21 {
    const p = i.*;
    const b0 = s[p];
    if (b0 < 0x80) {
        i.* = p + 1;
        return b0;
    }
    // (length, the second byte's allowed range) by lead byte, per Table 3-7.
    var n: usize = 0;
    var lo: u8 = 0x80;
    var hi: u8 = 0xBF;
    switch (b0) {
        0xC2...0xDF => n = 2,
        0xE0 => { n = 3; lo = 0xA0; },
        0xE1...0xEC, 0xEE...0xEF => n = 3,
        0xED => { n = 3; hi = 0x9F; },
        0xF0 => { n = 4; lo = 0x90; },
        0xF1...0xF3 => n = 4,
        0xF4 => { n = 4; hi = 0x8F; },
        else => {},
    }
    if (n == 0 or p + n > s.len) {
        i.* = p + 1;
        return _ZBR_ESC_BASE + b0;
    }
    const b1 = s[p + 1];
    if (b1 < lo or b1 > hi) {
        i.* = p + 1;
        return _ZBR_ESC_BASE + b0;
    }
    var cp: u21 = @as(u21, b0) & (if (n == 2) @as(u21, 0x1F) else if (n == 3) @as(u21, 0x0F) else @as(u21, 0x07));
    cp = (cp << 6) | (b1 & 0x3F);
    var k: usize = 2;
    while (k < n) : (k += 1) {
        const bk = s[p + k];
        if (bk < 0x80 or bk > 0xBF) {
            i.* = p + 1;
            return _ZBR_ESC_BASE + b0;
        }
        cp = (cp << 6) | (bk & 0x3F);
    }
    i.* = p + n;
    return cp;
}
/// The text a char stands for, written into `buf` (at most 4 bytes). TOTAL over every u21:
/// an escape char (U+DC80..U+DCFF) is its original byte; a valid scalar is its UTF-8; any
/// other surrogate, and 0x110000..0x1FFFFF, get the generalized 3- or 4-byte form WTF-8
/// would write (unreachable today: no int-to-char conversion exists, and the lexer refuses
/// those literals -- the design note binds any future conversion to refuse them or say so).
/// Never U+FFFD, never a panic.
pub fn _zbr_char_text(c: u21, buf: *[4]u8) []const u8 {
    if (c >= 0xDC80 and c <= 0xDCFF) {
        buf[0] = @intCast(c - _ZBR_ESC_BASE);
        return buf[0..1];
    }
    if (c < 0x80) {
        buf[0] = @intCast(c);
        return buf[0..1];
    }
    if (c < 0x800) {
        buf[0] = @intCast(0xC0 | (c >> 6));
        buf[1] = @intCast(0x80 | (c & 0x3F));
        return buf[0..2];
    }
    if (c < 0x10000) {
        buf[0] = @intCast(0xE0 | (c >> 12));
        buf[1] = @intCast(0x80 | ((c >> 6) & 0x3F));
        buf[2] = @intCast(0x80 | (c & 0x3F));
        return buf[0..3];
    }
    buf[0] = @intCast(0xF0 | (c >> 18));
    buf[1] = @intCast(0x80 | ((c >> 12) & 0x3F));
    buf[2] = @intCast(0x80 | ((c >> 6) & 0x3F));
    buf[3] = @intCast(0x80 | (c & 0x3F));
    return buf[0..4];
}
/// `c.toString()`: the char's text, owned.
pub fn _zbr_char_str(c: u21, alloc: std.mem.Allocator) []const u8 {
    var buf: [4]u8 = undefined;
    return alloc.dupe(u8, _zbr_char_text(c, &buf)) catch @panic("OOM");
}
/// A char as a format argument: `"${c}"` and `print(c)` emit `{f}` with this, so they
/// write exactly what `toString()` does. (Zig's `{u}` writes U+FFFD for any surrogate,
/// and ignores a width.)
pub const _ZbrChar = struct {
    c: u21,
    pub fn format(self: _ZbrChar, w: *std.Io.Writer) std.Io.Writer.Error!void {
        var buf: [4]u8 = undefined;
        try w.writeAll(_zbr_char_text(self.c, &buf));
    }
};
pub fn _zbr_ch(c: anytype) _ZbrChar {
    return .{ .c = @intCast(c) };
}
/// `s.codePointCount()`: the number of items `chars()` yields. Never a constant on failure
/// (it was `utf8CountCodepoints(s) catch 0`, BUG-714).
pub fn _zbr_cp_count(s: []const u8) i64 {
    var i: usize = 0;
    var n: i64 = 0;
    while (i < s.len) : (n += 1) _ = _zbr_utf8_next(s, &i);
    return n;
}
/// `s.chars()` as a value (BUG-723): a List(char) of the items `for c in s.chars()` yields --
/// codepoints, and an escape char for each byte that is not UTF-8 (BUG-703). The loop form
/// does not come here; it walks the string without building a list.
pub fn _zbr_chars(s: []const u8) _ZbrList(u21) {
    const out = _zbr_new(_ZbrList(u21));
    var i: usize = 0;
    while (i < s.len) out.append(_allocator, _zbr_utf8_next(s, &i)) catch @panic("OOM");
    return out;
}
/// `s.bytes()` as a value (BUG-723, the same leak): a List(byte), a copy of the bytes.
pub fn _zbr_bytes(s: []const u8) _ZbrList(u8) {
    const out = _zbr_new(_ZbrList(u8));
    out.appendSlice(_allocator, s) catch @panic("OOM");
    return out;
}
/// `c.escapedByte()`: the original byte for an escape char, nil for a real char.
pub fn _zbr_escaped_byte(c: anytype) ?i64 {
    const v: u21 = @intCast(c);
    if (v >= 0xDC80 and v <= 0xDCFF) return @as(i64, v - _ZBR_ESC_BASE);
    return null;
}
/// `s.toValidUtf8()`: the named lossy conversion, for display. Each escaped byte becomes
/// U+FFFD; valid text is unchanged (a valid string comes back as itself, not a copy).
pub fn _zbr_to_valid_utf8(s: []const u8, alloc: std.mem.Allocator) []const u8 {
    if (std.unicode.utf8ValidateSlice(s)) return s;
    var out: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    while (i < s.len) {
        const start = i;
        const c = _zbr_utf8_next(s, &i);
        if (c >= 0xDC80 and c <= 0xDCFF) {
            out.appendSlice(alloc, "\xEF\xBF\xBD") catch @panic("OOM");
        } else {
            out.appendSlice(alloc, s[start..i]) catch @panic("OOM");
        }
    }
    return out.toOwnedSlice(alloc) catch @panic("OOM");
}
/// FNV-1a 32-bit hash — used as the type-arg component of _type_tag.
/// Low 32 bits of _ttag_ClassName hold the class hash; high 32 bits
/// hold the combined type-arg hash for generic instantiations (Phase 3).
/// Also usable as Symbol.hash for fast string identity comparison.
pub fn _zbr_hash(comptime s: []const u8) u32 {
    comptime var h: u32 = 2166136261;
    comptime for (s) |c| { h ^= c; h *%= 16777619; };
    return h;
}fn _Result(comptime T: type, comptime E: type) type {
    return union(enum) {
        ok: T,
        err: E,
        pub fn isOk(self: @This()) bool { return self == .ok; }
        pub fn isErr(self: @This()) bool { return self == .err; }
        pub fn unwrap(self: @This()) T {
            return switch (self) { .ok => |v| v, .err => std.debug.panic("unwrap() on error Result\n", .{}) };
        }
        pub fn unwrapOr(self: @This(), default: T) T {
            return switch (self) { .ok => |v| v, .err => default };
        }
        pub fn okValue(self: @This()) ?T {
            return switch (self) { .ok => |v| v, .err => null };
        }
        pub fn errValue(self: @This()) ?E {
            return switch (self) { .ok => null, .err => |e| e };
        }
        /// map(f) — apply f to the ok value; propagate err unchanged.
        /// f may be a fn pointer or a capture-closure struct with a `call` method.
        pub fn map(self: @This(), f: anytype) _Result(
            @TypeOf(if (comptime _zbr_is_fnlike(@TypeOf(f))) f(@as(T, undefined)) else f.call(@as(T, undefined))), E
        ) {
            const _is_fn = comptime _zbr_is_fnlike(@TypeOf(f));
            return switch (self) {
                .ok  => |v| .{ .ok = if (_is_fn) f(v) else f.call(v) },
                .err => |e| .{ .err = e },
            };
        }
        /// flatMap(f) — apply f to the ok value; f must return Result(U, E).
        pub fn flatMap(self: @This(), f: anytype) @TypeOf(
            if (comptime _zbr_is_fnlike(@TypeOf(f))) f(@as(T, undefined)) else f.call(@as(T, undefined))
        ) {
            const _is_fn = comptime _zbr_is_fnlike(@TypeOf(f));
            return switch (self) {
                .ok  => |v| if (_is_fn) f(v) else f.call(v),
                .err => |e| .{ .err = e },
            };
        }
    };
}
pub fn _pad_fill(fill: anytype) u8 {
    if (comptime @typeInfo(@TypeOf(fill)) == .pointer) return fill[0];
    return @as(u8, @intCast(fill));
}
pub fn _pad_left(s: []const u8, width: usize, fill: anytype, alloc: std.mem.Allocator) []const u8 {
    if (s.len >= width) return s;
    const buf = alloc.alloc(u8, width) catch @panic("OOM");
    @memset(buf[0 .. width - s.len], _pad_fill(fill));
    @memcpy(buf[width - s.len ..], s);
    return buf;
}
pub fn _pad_right(s: []const u8, width: usize, fill: anytype, alloc: std.mem.Allocator) []const u8 {
    if (s.len >= width) return s;
    const buf = alloc.alloc(u8, width) catch @panic("OOM");
    @memcpy(buf[0 .. s.len], s);
    @memset(buf[s.len ..], _pad_fill(fill));
    return buf;
}
pub fn _pad_center(s: []const u8, width: usize, fill: anytype, alloc: std.mem.Allocator) []const u8 {
    if (s.len >= width) return s;
    const pad = width - s.len;
    const lpad = pad / 2;
    const buf = alloc.alloc(u8, width) catch @panic("OOM");
    @memset(buf[0 .. lpad], _pad_fill(fill));
    @memcpy(buf[lpad .. lpad + s.len], s);
    @memset(buf[lpad + s.len ..], _pad_fill(fill));
    return buf;
}
pub fn _zebra_sort_natural(comptime T: type, items: []T) void {
    const _I = struct {
        fn less(_: void, a: T, b: T) bool {
            if (comptime T == []const u8) return std.mem.lessThan(u8, a, b);
            if (comptime _zbr_has_cue(T, "compare")) { var ac = a; _ = &ac; return ac.compare(b) < 0; }
            if (comptime @typeInfo(T) == .@"enum") return _zbr_enum_ord(a) < _zbr_enum_ord(b); // BUG-609
            return a < b;
        }
    };
    std.mem.sort(T, items, {}, _I.less);
}
// BUG-418: the HashMap behind `HashMap(K, V)` when K is a generic class's type parameter --
// only at instantiation is it known whether the key is a str (content-hashed) or not.
// A key type with `cue hash` is hashed through its cue (and compared through `cue equals`).
pub fn _zbr_HashMap(comptime K: type, comptime V: type) type {
    // BUG-501: through the one container spelling, so the flip reaches this too.
    if (K == []const u8) return _ZbrMap(V);
    return _ZbrAutoMap(K, V);
}
// BUG-454: the ONE place that decides how a non-str key is hashed. Every HashMap/Set the
// compiler emits -- annotation, constructor, field, literal -- names this, so they are
// all the same type and all agree. A key type with BOTH `cue hash` and `cue equals`
// (hand-written or @derive(Hash, Eq)) is looked up by content through them; anything
// else hashes by value (AutoHashMap). Before, only an annotated `var m: HashMap(K, V)`
// used the cues and `HashMap(K, V)()` ignored them: two keys the cues call equal became
// two entries. `hash` alone is not enough -- with no `equals` there is nothing to agree
// with it, and @derive(Hash)-only structs keep today's by-value behaviour.
// BUG-501 Phase 0 (docs/design/container_reference_semantics.md §4): emitted code names a
// Zebra container ONLY through these. Today they are exactly the value types they always
// were -- no behaviour changes. Phase 1 (containers become references) changes these
// definitions and the constructors, not ~60 emit sites. `lint_container_spelling.py`
// keeps the raw spellings out of the compiler's emitting code.
pub fn _ZbrList(comptime T: type) type {
    return *std.ArrayList(T);
}
pub fn _ZbrMap(comptime V: type) type {
    return *std.StringHashMap(V);
}
pub fn _ZbrAutoMap(comptime K: type, comptime V: type) type {
    return *_zbr_AutoMap(K, V);
}
// BUG-501 Phase 1a: EVERY construction of a Zebra-visible container goes through here, so
// the flip to references (1d) changes this one function -- allocate the header, return the
// pointer -- instead of ~40 emit sites. Today it returns the value it always did.
pub fn _zbr_new(comptime C: type) C {
    const H = std.meta.Child(C);
    const p = _allocator.create(H) catch @panic("OOM");
    p.* = if (comptime @hasField(H, "items")) H.empty else H.init(_allocator);
    return p;
}
// GH-114: a struct value built without a `cue init` -- a literal construction in another
// module, or `except` -- checks the struct's invariant here. The struct declares
// `_zbr_inv_new` only when it has an invariant and contracts are not stripped (--turbo), so
// for every other type this is the identity, decided at comptime.
pub inline fn _zbr_invariant_ok(v: anytype) @TypeOf(v) {
    const T = @TypeOf(v);
    if (comptime @typeInfo(T) == .@"struct") {
        if (comptime @hasDecl(T, "_zbr_inv_new")) return T._zbr_inv_new(v);
    }
    return v;
}
// BUG-569 step 4: a variable a closure shares with its function (or with other closures)
// lives in a heap cell; the function and every closure hold the pointer, so a write through
// any of them is seen by all. From the program allocator (the arena): the closure may outlive
// the frame -- returned, stored, handed on -- and nothing here knows which (closure_capture.md
// §3.3).
pub fn _zbr_cell(comptime T: type, v: T) *T {
    const p = _allocator.create(T) catch @panic("OOM");
    p.* = v;
    return p;
}
/// Free a Zebra container a HOST owns -- a List or map returned to hand-written Zig --
/// whatever the representation (BUG-501). A container VALUE is deinited; a container
/// REFERENCE (`_zbr_ref_containers`) is deinited and its heap header destroyed. Hosts call
/// this and never `.deinit` directly: under references `deinit` alone frees the items and
/// leaks the 24-byte header (found by the GameEngine witness, several per frame).
/// Pass the value Zebra returned. Everything is freed with the runtime `_allocator`, which is
/// the host's own once it has called `_initAllocator`.
pub fn _zbr_free(c: anytype) void {
    if (comptime @typeInfo(@TypeOf(c)) == .pointer and _zbr_ref_containers) {
        _zbr_deinit_container(c);
        _allocator.destroy(c);
    } else if (comptime @typeInfo(@TypeOf(c)) == .pointer) {
        _zbr_deinit_container(c); // a pointer to a container VALUE: free its storage only
    } else {
        var v = c;
        _zbr_deinit_container(&v);
    }
}
fn _zbr_deinit_container(p: anytype) void {
    const H = @TypeOf(p.*);
    // ArrayList is unmanaged (deinit takes the allocator); the maps are managed.
    if (comptime @hasField(H, "items")) p.deinit(_allocator) else p.deinit();
}
/// FREE-AT-SWEEP (2026-11-07, joint with Fable for the GameEngine's F64 server soak): queue a
/// container to be freed at the next `_zbr_sweep()`, which the host calls at a frame boundary.
/// For the rebuild-and-reassign shape -- `var keep = List(T)() ... ; _doors = keep` in a
/// `release` path -- where the old list cannot be freed at once because the loop that caused
/// the release may still be walking it, and is otherwise never freed.
///
/// IT IS A PROMISE NOBODY CHECKS. Containers are references (BUG-501 1d), so a missed alias --
/// another variable or field holding the old list, a closure that captured it, a caller it was
/// returned to -- is a USE-AFTER-FREE after the sweep, not a leak, and nothing detects it today.
/// The sweep covers exactly one alias: a walk that ends before the frame boundary. Call it only
/// where the caller has established that nothing else holds the container.
///
/// Shallow, like `_zbr_free`: header and storage, never the elements. Freed with the allocator
/// current at THIS call (the program's or the host's). Refused inside an `allocate` block: its
/// arena frees the container when the block ends and the sweep would free it again. Queuing
/// the same container twice is ignored (counted), never a double free. A queue never swept
/// simply holds its containers -- the leak it replaces -- and the census says how many.
/// Under the counted representation (docs/design/memory_model.md §6) this becomes a CHECK that
/// the count reached zero by the sweep. From Zebra: `zig"_zbr_free_at_sweep(${xs})"`.
const _ZbrSweepEntry = struct { ptr: *anyopaque, alloc: std.mem.Allocator, free_fn: *const fn (*anyopaque, std.mem.Allocator) void };
pub var _zbr_sweep_q: std.ArrayList(_ZbrSweepEntry) = .empty;
pub var _zbr_sweep_mu: std.Io.Mutex = .init;
pub var _zbr_sweep_freed: u64 = 0; // containers freed by sweeps, all time
pub var _zbr_sweep_runs: u64 = 0; // sweeps that ran
pub var _zbr_sweep_dupes: u64 = 0; // queueings ignored because the container was already queued
fn _zbr_sweep_lock() void {
    if (comptime !@import("builtin").single_threaded) _zbr_sweep_mu.lockUncancelable(_io);
}
fn _zbr_sweep_unlock() void {
    if (comptime !@import("builtin").single_threaded) _zbr_sweep_mu.unlock(_io);
}
/// True inside a scoped `allocate` block: `_allocator` is then neither the program allocator,
/// the host's, nor the census's root wrapper around one of them.
pub fn _zbr_in_allocate_scope() bool {
    const p = _allocator.ptr;
    if (p == _prog_alloc().ptr) return false;
    if (_host_alloc_set and p == _host_alloc.ptr) return false;
    if (p == @as(*anyopaque, @ptrCast(&_zbr_cens_root))) return false;
    return true;
}
pub fn _zbr_free_at_sweep(c: anytype) void {
    const C = @TypeOf(c);
    if (comptime @typeInfo(C) != .pointer or !_zbr_ref_containers)
        @compileError("_zbr_free_at_sweep takes a Zebra List, HashMap or Set (a container reference), got " ++ @typeName(C));
    if (_zbr_in_allocate_scope())
        @panic("_zbr_free_at_sweep inside an `allocate` block: the block's arena frees this container when the block ends, and the sweep would free it again -- queue it outside the block");
    const F = struct {
        fn free(p: *anyopaque, a: std.mem.Allocator) void {
            const cp: C = @ptrCast(@alignCast(p));
            const H = @TypeOf(cp.*);
            // ArrayList is unmanaged (deinit takes the allocator); the maps carry their own.
            if (comptime @hasField(H, "items")) cp.deinit(a) else cp.deinit();
            a.destroy(cp);
        }
    };
    const ptr: *anyopaque = @ptrCast(@constCast(c));
    _zbr_sweep_lock();
    defer _zbr_sweep_unlock();
    for (_zbr_sweep_q.items) |e| if (e.ptr == ptr) {
        _zbr_sweep_dupes += 1;
        return;
    };
    // The queue's own buffer lives in the program arena: it is cleared, never shrunk, so it
    // costs its high-water mark once.
    _zbr_sweep_q.append(_prog_alloc(), .{ .ptr = ptr, .alloc = _allocator, .free_fn = &F.free }) catch @panic("OOM");
}
/// Free every container queued by `_zbr_free_at_sweep`. Call it where no walk of a queued
/// container can still be in progress -- a frame boundary.
pub fn _zbr_sweep() void {
    _zbr_sweep_lock();
    defer _zbr_sweep_unlock();
    for (_zbr_sweep_q.items) |e| e.free_fn(e.ptr, e.alloc);
    _zbr_sweep_freed += _zbr_sweep_q.items.len;
    _zbr_sweep_runs += 1;
    _zbr_sweep_q.clearRetainingCapacity();
}
/// Containers queued and not yet swept.
pub fn _zbr_sweep_pending() usize {
    _zbr_sweep_lock();
    defer _zbr_sweep_unlock();
    return _zbr_sweep_q.items.len;
}
/// `xs.copy()` -- a SHALLOW copy (BUG-501 §6 decision 2, Sean 2026-09-30): a new container
/// holding the same elements; a nested container is SHARED, not cloned (`<<-` is the deep
/// copy). A cloned value today, a new heap header under references. The receiver may arrive
/// by value or by pointer (a mutated parameter).
pub fn _ZbrCopyOf(comptime C: type) type {
    const H = if (@typeInfo(C) == .pointer) std.meta.Child(C) else C;
    return if (_zbr_ref_containers) *H else H;
}
pub fn _zbr_copy(c: anytype) _ZbrCopyOf(@TypeOf(c)) {
    const C = @TypeOf(c);
    const H = if (comptime @typeInfo(C) == .pointer) std.meta.Child(C) else C;
    const src: *const H = if (comptime @typeInfo(C) == .pointer) c else &c;
    // ArrayList is unmanaged (clone takes the allocator); the maps carry their own.
    const v: H = if (comptime @hasField(H, "items")) (src.clone(_allocator) catch @panic("OOM")) else (src.clone() catch @panic("OOM"));
    if (comptime _zbr_ref_containers) {
        const p = _allocator.create(H) catch @panic("OOM");
        p.* = v;
        return p;
    }
    return v;
}
// A list the runtime or an emitted block uses as SCRATCH and never hands to Zebra code
// (`repeat()`'s builder). It stays a plain value through the flip.
pub fn _ZbrScratch(comptime T: type) type {
    return std.ArrayList(T);
}
// GH-97: std.HashMap marks a removed slot with a tombstone and reclaims tombstones only when
// the map grows. A map whose size stays about constant -- a cache evicting one key per key it
// adds -- never grows, so tombstones replace its empty slots and a lookup for a missing key
// probes most of the table (an LRU benchmark timed out at 1,000 entries). Every Zebra map
// remove goes through `_zbr_map_remove`, which rebuilds the table (in place with `rehash`, or
// by growing it -- below) once per (capacity - count) / 4 removes from that map: O(1) amortised, and at
// least three quarters of the non-entry slots stay empty between rebuilds.
//
// A rebuild of a CROWDED table GROWS it instead (2026-12-30), while the grown table is at most
// `_zbr_map_grow_cap` bytes. A missing-key lookup probes until it finds an empty slot, so a
// table more than a quarter full spends most of a lookup walking entries: rebuilding a
// 100-entry LRU map in its 128-slot table every 16 removes kept it 78% full, and 90% of that
// benchmark's lookups are misses. Growing until count <= capacity / 4 took it from 108 ms to
// 41 ms (1,000 entries: 385 to 231 ms). Zig's own LRU program is fast for the same reason --
// at its 100% max load std.HashMap keeps growing, to 16,384 slots for 100 entries. The cap
// keeps big maps where they were: a 1M-entry constant-size map peaked at 140 MB against 72 MB
// for 15% speed, so past the cap a rebuild stays in place. A small map can therefore hold up
// to ~4x its entries in slots, plus the outgrown tables its allocator keeps (an arena frees
// nothing); only maps that remove are affected. A failed allocation rebuilds in place. A map is a bare
// `*std.HashMap` with no room for a counter, so the count lives in a 256-slot table indexed by
// a hash of the map's address. Two maps that share a slot share a count; the cost is a
// rebuild schedule off by the other map's removes, never a wrong answer. (A single process-wide
// counter tested `count % every`, and with `every` changing on each remove it could pass
// thousands of removes without firing; a small map's frequent rebuilds also reset a big map's
// count.)
//
// A rebuild MOVES entries, and removing from a map while a `for` loop walks it is legal Zebra
// (Zig's own remove never moves anything). So every emitted map `for` loop brackets itself with
// `_zbr_map_iter_begin` / `_zbr_map_iter_end` (via defer), and no rebuild happens while any map
// iteration is in progress anywhere in the process. A loop that never reaches its end (a
// generator abandoned mid-walk) only stops rebuilds: slower, never wrong.
pub var _zbr_map_iters: std.atomic.Value(u32) = .init(0);
pub var _zbr_map_removes: [256]std.atomic.Value(u32) = @splat(.init(0));
pub fn _zbr_map_iter_begin() void {
    _ = _zbr_map_iters.fetchAdd(1, .monotonic);
}
pub fn _zbr_map_iter_end() void {
    _ = _zbr_map_iters.fetchSub(1, .monotonic);
}
pub const _zbr_map_grow_cap: usize = 1 << 20;
fn _zbr_map_slot_bytes(comptime P: type) usize {
    const M = switch (@typeInfo(P)) {
        .pointer => |pi| pi.child,
        else => P,
    };
    return 1 + @sizeOf(M.KV);
}
pub fn _zbr_map_remove(m: anytype, key: anytype) bool {
    const removed = m.remove(key);
    if (removed and _zbr_map_iters.load(.monotonic) == 0) {
        const free = m.capacity() - m.count();
        const every = @max(16, free / 4);
        const a: u64 = @intFromPtr(m);
        const slot = &_zbr_map_removes[@as(u8, @truncate(((a >> 4) *% 0x9E3779B97F4A7C15) >> 56))];
        if (slot.fetchAdd(1, .monotonic) + 1 >= every) {
            slot.store(0, .monotonic);
            if (m.count() * 4 > m.capacity() and
                m.capacity() * 2 * _zbr_map_slot_bytes(@TypeOf(m)) <= _zbr_map_grow_cap)
            {
                // Asking for room for `capacity` entries always grows: count + available is at
                // most the max load (under capacity), and growing rebuilds into the new table.
                m.ensureTotalCapacity(@intCast(m.capacity())) catch m.rehash();
            } else m.rehash();
        }
    }
    return removed;
}
pub fn _zbr_AutoMap(comptime K: type, comptime V: type) type {
    if (comptime _zbr_has_cue(K, "hash") and _zbr_has_cue(K, "equals"))
        return std.HashMap(K, V, _zbr_CueCtx(K), std.hash_map.default_max_load_percentage);
    return std.AutoHashMap(K, V);
}
// BUG-422: `xs.sortBy(def(p) = p.dist())` -- a ONE-argument KEY function (Python's
// `key=`) sorts ascending by the key; a two-argument comparator is unchanged.
// Zig 0.17 reports a fn's parameters struct-of-arrays (`param_types`), 0.16 as
// `params[i].type`; a struct's fields likewise (`field_names`/`field_types` vs `fields`).
// Both spellings, chosen at comptime (the untaken branch is never analysed), until 0.16 is
// retired -- docs/design/zig017_migration.md.
// `allocate StackFallback(N)()`: Zig 0.16's std.heap.stackFallback(N, a) / .get() became
// BufferFirstAllocator.init(buffer, a) / .allocator() in 0.17. Emitted code builds this and
// calls .get(); whichever API the toolchain has is chosen at comptime.
pub fn _ZbrStackFallback(comptime N: usize) type {
    const new_api = @hasDecl(std.heap, "BufferFirstAllocator");
    return struct {
        fallback: std.mem.Allocator,
        buf: if (new_api) [N]u8 else void = undefined,
        inner: if (new_api) std.heap.BufferFirstAllocator else std.heap.StackFallbackAllocator(N) = undefined,
        pub fn get(self: *@This()) std.mem.Allocator {
            if (comptime new_api) {
                self.inner = .init(&self.buf, self.fallback);
                return self.inner.allocator();
            } else {
                self.inner = std.heap.stackFallback(N, self.fallback);
                return self.inner.get();
            }
        }
    };
}
pub fn _zbr_fn_info_arity(comptime I: anytype) usize {
    return if (comptime @hasField(@TypeOf(I), "param_types")) I.param_types.len else I.params.len;
}
pub fn _zbr_fn_info_param(comptime I: anytype, comptime i: usize) type {
    return if (comptime @hasField(@TypeOf(I), "param_types")) I.param_types[i].? else I.params[i].type.?;
}
pub fn _zbr_field_names(comptime T: type) []const []const u8 {
    comptime {
        const info = @typeInfo(T).@"struct";
        if (@hasField(@TypeOf(info), "field_names")) {
            var a: [info.field_names.len][]const u8 = undefined;
            for (info.field_names, 0..) |n, i| a[i] = n;
            const c = a;
            return &c;
        } else {
            var a: [info.fields.len][]const u8 = undefined;
            for (info.fields, 0..) |f, i| a[i] = f.name;
            const c = a;
            return &c;
        }
    }
}
pub fn _zbr_field_types(comptime T: type) []const type {
    comptime {
        const info = @typeInfo(T).@"struct";
        if (@hasField(@TypeOf(info), "field_types")) {
            return info.field_types;
        } else {
            var a: [info.fields.len]type = undefined;
            for (info.fields, 0..) |f, i| a[i] = f.type;
            const c = a;
            return &c;
        }
    }
}
fn _zbr_fn_arity(comptime F: type) ?usize {
    return switch (@typeInfo(F)) {
        .@"fn" => |f| _zbr_fn_info_arity(f),
        .pointer => |p| switch (@typeInfo(p.child)) {
            .@"fn" => |f| _zbr_fn_info_arity(f),
            else => null,
        },
        else => null,
    };
}
pub fn _zebra_sort_by(comptime T: type, cmp: anytype, items: []T) void {
    // BUG-606: a comparator that is a VALUE -- a `capture` closure (a struct with `call`), a
    // sig, a bound method -- cannot be a comptime parameter. It rides in std.mem.sort's
    // context and is called through `.call`. A plain function keeps the comptime path.
    if (comptime !_zbr_is_fnlike(@TypeOf(cmp))) return _zebra_sort_by_value(T, cmp, items);
    _zebra_sort_by_fn(T, cmp, items);
}
fn _zebra_sort_by_value(comptime T: type, cmp: anytype, items: []T) void {
    const C = @TypeOf(cmp);
    const _I = struct {
        fn less(c: C, a: T, b: T) bool {
            var cc = c; // a capture that mutates its state takes `*@This()`
            _ = &cc;
            if (comptime _zbr_fn_info_arity(@typeInfo(@TypeOf(C.call)).@"fn") == 2) {
                const ka = cc.call(a);
                const kb = cc.call(b);
                return _zebra_lt(ka, kb); // BUG-616: a key orders as `<` does (str, cue compare, enum)
            }
            return cc.call(a, b);
        }
    };
    std.mem.sort(T, items, cmp, _I.less);
}
fn _zebra_sort_by_fn(comptime T: type, comptime cmp: anytype, items: []T) void {
    const _I = struct {
        fn less(_: void, a: T, b: T) bool {
            if (comptime (_zbr_fn_arity(@TypeOf(cmp)) orelse 2) == 1) {
                const ka = cmp(a);
                const kb = cmp(b);
                return _zebra_lt(ka, kb); // BUG-616: a key orders as `<` does (str, cue compare, enum)
            }
            return cmp(a, b);
        }
    };
    std.mem.sort(T, items, {}, _I.less);
}
// BUG-596: a list helper's function argument is a function OR a value with a `call` -- a
// method bound to its receiver (`xs.map(c.scale)`), a sig. These six called it directly,
// which only a function survives. The spelling `Result(T).map` already used, shared.
pub inline fn _zbr_apply1(f: anytype, a: anytype) @TypeOf(if (comptime _zbr_is_fnlike(@TypeOf(f))) f(a) else f.call(a)) {
    if (comptime _zbr_is_fnlike(@TypeOf(f))) return f(a);
    return f.call(a);
}
pub inline fn _zbr_apply2(f: anytype, a: anytype, b: anytype) @TypeOf(if (comptime _zbr_is_fnlike(@TypeOf(f))) f(a, b) else f.call(a, b)) {
    if (comptime _zbr_is_fnlike(@TypeOf(f))) return f(a, b);
    return f.call(a, b);
}
// `list: anytype` (2026-09-24): a boxed inner list (`*ArrayList`) reaches these too; `.items` derefs.
pub fn _zebra_list_any(comptime T: type, pred: anytype, list: anytype) bool {
    for (list.items) |item| { if (_zbr_apply1(pred, @as(T, item))) return true; }
    return false;
}
pub fn _zebra_list_all(comptime T: type, pred: anytype, list: anytype) bool {
    for (list.items) |item| { if (!_zbr_apply1(pred, @as(T, item))) return false; }
    return true;
}
pub fn _zebra_list_find(comptime T: type, pred: anytype, list: anytype) ?T {
    for (list.items) |item| { if (_zbr_apply1(pred, item)) return item; }
    return null;
}
pub fn _zebra_list_map(comptime T: type, pred: anytype, list: anytype) _ZbrList(@TypeOf(_zbr_apply1(pred, @as(T, undefined)))) {
    var out = _zbr_new(_ZbrList(@TypeOf(_zbr_apply1(pred, @as(T, undefined)))));
    for (list.items) |item| out.append(_allocator, _zbr_apply1(pred, item)) catch @panic("OOM");
    return out;
}
pub fn _zebra_list_filter(comptime T: type, pred: anytype, list: anytype) _ZbrList(T) {
    var out = _zbr_new(_ZbrList(T));
    for (list.items) |item| { if (_zbr_apply1(pred, item)) out.append(_allocator, item) catch @panic("OOM"); }
    return out;
}
pub fn _zebra_list_reduce(comptime T: type, init_val: anytype, f: anytype, list: anytype) @TypeOf(_zbr_apply2(f, init_val, @as(T, undefined))) {
    // Accumulator type = the fold function's result type (concrete, since it
    // combines with the runtime element T), so a `comptime_int` init like `0`
    // coerces to it instead of leaving the return type comptime-only.
    // (Param named `init_val`, not `init`, so it never shadows a user-emitted
    // top-level `pub fn init` — e.g. an MVU GUI model's `init()` — BUG-184.)
    var acc: @TypeOf(_zbr_apply2(f, init_val, @as(T, undefined))) = init_val;
    for (list.items) |item| acc = _zbr_apply2(f, acc, item);
    return acc;
}
// §28f: HashMap.keys()/values() — snapshot the map's keys/values into a new List.
// Generic over StringHashMap(V)/AutoHashMap(K,V); the K/V types come from the
// map's KV entry struct so no explicit type args are needed at the call site.
// BUG-195: a HashMap passed as a fn PARAMETER arrives as `*HashMap` (Zebra hashmaps are
// pointer-typed), and `.KV` is not a decl on the pointer type — so keys()/values()/
// entries() failed on a map param though they worked on a local. Normalize to the
// underlying map type (deref if pointer) before reading `.KV`.
pub fn _MapKV(comptime T: type) type {
    return if (@typeInfo(T) == .pointer) @typeInfo(T).pointer.child.KV else T.KV;
}
pub fn _zebra_map_keys(map: anytype) _ZbrList(@FieldType(_MapKV(@TypeOf(map)), "key")) {
    var out = _zbr_new(_ZbrList(@FieldType(_MapKV(@TypeOf(map)),"key")));
    var it = map.keyIterator();
    while (it.next()) |k| out.append(_allocator, k.*) catch @panic("OOM");
    return out;
}
pub fn _zebra_map_values(map: anytype) _ZbrList(@FieldType(_MapKV(@TypeOf(map)),"value")) {
    var out = _zbr_new(_ZbrList(@FieldType(_MapKV(@TypeOf(map)),"value")));
    var it = map.valueIterator();
    while (it.next()) |v| out.append(_allocator, v.*) catch @panic("OOM");
    return out;
}
// map.entries() → List((K, V)): a materialized, sortable snapshot of the map's
// pairs (unlike `for k, v in map`, which can't be sorted).  Element type is the
// same anonymous 2-tuple Zebra emits for `(K, V)`.  Because each `struct { K, V }`
// is a distinct Zig type, the result is meant to be used via inference
// (`var e = map.entries()`), not an explicit `List((K,V))` annotation.
pub fn _zebra_map_entries(map: anytype) _ZbrList(struct { @FieldType(_MapKV(@TypeOf(map)),"key"), @FieldType(_MapKV(@TypeOf(map)),"value") }) {
    var out = _zbr_new(_ZbrList(struct { @FieldType(_MapKV(@TypeOf(map)),"key"), @FieldType(_MapKV(@TypeOf(map)),"value") }));
    var it = map.iterator();
    while (it.next()) |e| out.append(_allocator, .{ e.key_ptr.*, e.value_ptr.* }) catch @panic("OOM");
    return out;
}
// §28i: sys.memStats() → current program-arena footprint (bytes the arena
// holds from the OS).  Because the arena bump-allocates and only grows until an
// arena_scope reset, this is the high-water mark for the main allocator.  A
// struct (not a bare int) so fields can be added later without breaking callers.
// The census fields (2026-10-23) are measured only under `--census`; without it they
// are -1, never 0 -- an unmeasured count must not read as "nothing allocated".
pub const MemStats = struct { arenaBytes: i64, censusOn: bool, allocations: i64, allocBytes: i64, liveBytes: i64 };
pub fn _mem_stats() MemStats {
    const on = _zbr_cens_on;
    return .{
        .arenaBytes = @as(i64, @intCast(_arena.queryCapacity())),
        .censusOn = on,
        .allocations = if (on) @intCast(_zbr_cens.allocs) else -1,
        .allocBytes = if (on) @intCast(_zbr_cens.bytes) else -1,
        .liveBytes = if (on) _zbr_cens.live else -1,
    };
}

// `allocate Debug()` allocation-stats reporter.  Wraps a real allocator and
// records, for the lexical block, how many allocations occurred, the cumulative
// bytes requested, and the peak simultaneously-live bytes.  At block exit
// `report()` prints those to stderr.  (Under the arena model, per-allocation
// leak detection — Debug()'s old role — is not meaningful; this profiling view
// is.)  Every op delegates to `parent`, so allocation behavior is unchanged.
pub const _AllocStats = struct {
    parent: std.mem.Allocator,
    count: usize = 0, // number of successful allocations
    bytes: usize = 0, // cumulative bytes requested (allocs + grow-resizes)
    live: usize = 0,  // currently-live bytes
    peak: usize = 0,  // high-water mark of `live`

    pub fn allocator(self: *_AllocStats) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &_alloc_stats_vtable };
    }
    pub fn grow(self: *_AllocStats, delta: usize) void {
        self.bytes += delta;
        self.live += delta;
        if (self.live > self.peak) self.peak = self.live;
    }
    pub fn report(self: *_AllocStats) void {
        std.debug.print(
            "[allocate Debug] {d} allocations, {d} bytes requested, {d} bytes peak live\n",
            .{ self.count, self.bytes, self.peak },
        );
    }
};
pub fn _alloc_stats_alloc(ctx: *anyopaque, len: usize, alignment: std.mem.Alignment, ret_addr: usize) ?[*]u8 {
    const self: *_AllocStats = @ptrCast(@alignCast(ctx));
    const p = self.parent.vtable.alloc(self.parent.ptr, len, alignment, ret_addr);
    if (p != null) {
        self.count += 1;
        self.grow(len);
    }
    return p;
}
pub fn _alloc_stats_resize(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret_addr: usize) bool {
    const self: *_AllocStats = @ptrCast(@alignCast(ctx));
    const ok = self.parent.vtable.resize(self.parent.ptr, memory, alignment, new_len, ret_addr);
    if (ok) {
        if (new_len > memory.len) self.grow(new_len - memory.len)
        else self.live -= (memory.len - new_len);
    }
    return ok;
}
pub fn _alloc_stats_remap(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret_addr: usize) ?[*]u8 {
    const self: *_AllocStats = @ptrCast(@alignCast(ctx));
    const p = self.parent.vtable.remap(self.parent.ptr, memory, alignment, new_len, ret_addr);
    if (p != null) {
        if (new_len > memory.len) self.grow(new_len - memory.len)
        else self.live -= (memory.len - new_len);
    }
    return p;
}
pub fn _alloc_stats_free(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, ret_addr: usize) void {
    const self: *_AllocStats = @ptrCast(@alignCast(ctx));
    self.parent.vtable.free(self.parent.ptr, memory, alignment, ret_addr);
    self.live -= memory.len;
}
pub const _alloc_stats_vtable = std.mem.Allocator.VTable{
    .alloc = _alloc_stats_alloc,
    .resize = _alloc_stats_resize,
    .remap = _alloc_stats_remap,
    .free = _alloc_stats_free,
};
// Environment for children we spawn. `sys.setenv` on POSIX records into
// `_env_overrides` (there is no portable process-wide setenv without libc), so a
// child would otherwise NOT inherit what the program just set -- which is exactly
// how `zebra build` hands ZEBRA_COMPILER to the build program (BUG-327). When
// overrides exist, build an explicit map (inherited environ + overrides) and pass
// it; otherwise null = inherit, the cheap path.
fn _child_env_map() ?*const std.process.Environ.Map {
    if (_env_overrides.count() == 0) return null;
    const m = _allocator.create(std.process.Environ.Map) catch return null;
    m.* = _environ.createMap(_allocator) catch return null;
    var it = _env_overrides.iterator();
    while (it.next()) |e| m.put(e.key_ptr.*, e.value_ptr.*) catch {};
    return m;
}
pub const SysRunResult = struct { exit_code: i64, stdout: []const u8, stderr: []const u8 };
// The account of a child that never started: the program, as given, and the error.
// "spawn failed" stays the first words so a reader (or a grep) still recognises it.
pub fn _sys_spawn_failure(items: anytype, e: anyerror) []const u8 {
    const prog: []const u8 = if (items.len > 0) items[0] else "";
    return std.fmt.allocPrint(_allocator, "spawn failed: could not start '{s}' ({s})\n", .{ prog, @errorName(e) }) catch "spawn failed\n";
}
pub fn _sys_run(argv: anytype) SysRunResult {
    // BUG-219: this used to spawn with two pipes and drain them SEQUENTIALLY —
    // stdout to EOF first, then stderr. A child that fills its stderr buffer blocks
    // writing; blocked, it never exits; so its stdout never reaches EOF; so the
    // parent never finishes read #1 and never starts read #2. Deadlock, with both
    // sides idle. `zebra -c` hit it on any program whose emitted Zig produced more
    // than a pipe buffer of errors — i.e. exactly when check mode had something to
    // report — and that is what the IDE's Check button runs.
    //
    // std.process.run drains both streams concurrently via Io.File.MultiReader, so
    // delegate rather than hand-roll it. Same contract (both streams + exit code),
    // deadlock-free by construction, and maintained upstream.
    //
    // GH-94: std.process.run's own body, kept here so the child's status is read through
    // `_zbr_child_status` -- its Term.exited holds the low byte of a Windows status.
    var child = std.process.spawn(_io, .{
        .argv = argv.items,
        .environ_map = _child_env_map(),
        .stdin = .ignore,
        .stdout = .pipe,
        .stderr = .pipe,
    }) catch |e| return SysRunResult{
        .exit_code = -1,
        .stdout = "",
        // BUG-724: this was the bare text "spawn failed" -- not which program, not the
        // path -- and a mis-spelt ZEBRA_ZIG took six runs to find. Name argv[0] and why.
        .stderr = _sys_spawn_failure(argv.items, e),
    };
    var mr_buf: std.Io.File.MultiReader.Buffer(2) = undefined;
    var mr: std.Io.File.MultiReader = undefined;
    mr.init(_allocator, _io, mr_buf.toStreams(), &.{ child.stdout.?, child.stderr.? });
    defer mr.deinit();
    var read_ok = true;
    while (mr.fill(64, .none)) |_| {} else |err| switch (err) {
        error.EndOfStream => {},
        else => read_ok = false,
    }
    if (read_ok) mr.checkAnyError() catch { read_ok = false; };
    if (!read_ok) {
        child.kill(_io);
        return .{ .exit_code = -1, .stdout = "", .stderr = "sys.run: the child's output could not be read\n" };
    }
    const ec = _zbr_child_status(&child);
    const out = mr.toOwnedSlice(0) catch @panic("OOM");
    const err_text = mr.toOwnedSlice(1) catch @panic("OOM");
    return .{ .exit_code = ec, .stdout = out, .stderr = err_text };
}
// GH-94: a waited-for child's status as a program reads it. On Windows the WHOLE status
// Windows records -- std's Term.exited keeps only its low byte, so an access violation
// (0xC0000005) read as 5, the same as sys.exit(5). Elsewhere the exit code, and -1 for a
// child a signal ended (unchanged). Waits for the child; reaps it on every path.
fn _zbr_child_status(child: *std.process.Child) i64 {
    if (comptime builtin.target.os.tag == .windows) {
        if (child.id) |h| {
            _ = _zbr_win_proc.WaitForSingleObject(h, 0xFFFFFFFF);
            var code: u32 = 0;
            const ok = _zbr_win_proc.GetExitCodeProcess(h, &code).toBool();
            _ = child.wait(_io) catch {};
            return if (ok) @as(i64, code) else -1;
        }
    }
    const term = child.wait(_io) catch return -1;
    return switch (term) {
        .exited => |code| @intCast(code),
        else    => -1,
    };
}
pub fn _sys_exec_inherit(argv: anytype) i64 {
    var child = std.process.spawn(_io, .{
        .argv   = argv.items,
        .environ_map = _child_env_map(),
        .stdin  = .inherit,
        .stdout = .inherit,
        .stderr = .inherit,
    }) catch |e| {
        // BUG-724: a program that could not be started returned -1 and said nothing.
        std.debug.print("{s}", .{_sys_spawn_failure(argv.items, e)});
        return -1;
    };
    return _zbr_child_status(&child);
}
pub const _SysProcess = struct {
    child: std.process.Child,
    alive: bool,
    pid: i64,
    exit_code: i64 = -1,   // -1 until the child has been seen to exit (isRunning/exitCode)
};
pub fn _sys_spawn(argv: anytype) *_SysProcess {
    const p = _allocator.create(_SysProcess) catch @panic("OOM");
    p.* = .{ .child = undefined, .alive = false, .pid = -1 };
    p.child = std.process.spawn(_io, .{
        .argv   = argv.items,
        .environ_map = _child_env_map(),
        .stdin  = .ignore,
        .stdout = .ignore,
        .stderr = .inherit,
    }) catch return p;
    p.alive = true;
    // pid: on POSIX child.id is pid_t; on Windows GetProcessId is not in Zig std so we leave -1.
    if (comptime builtin.target.os.tag != .windows) {
        if (p.child.id) |pid| p.pid = @intCast(pid);
    }
    return p;
}

// ── Piped child process (`sys.spawnPiped`) ────────────────────────────────────
// `sys.spawn` ignores the child's stdin/stdout; `sys.run` collects everything at
// exit. Neither can hold a CONVERSATION with a child — which is what an LSP client
// (zebra-ide, 2026-09-06) or any stdio-protocol host needs: write a request, read
// whatever has arrived so far WITHOUT blocking, from inside a GUI poll tick.
// `_sys_spawn_piped` gives the child pipes on all three streams; `readAvailable`
// / `readErrAvailable` drain only what the OS already holds (poll() on POSIX,
// PeekNamedPipe on Windows) and return "" when nothing is pending; `write` is a
// plain blocking write of a small message; `closeStdin` sends EOF.
pub fn _sys_spawn_piped(argv: anytype) *_SysProcess {
    return _sys_spawn_piped_in(argv, "");
}
// `cwd == ""` inherits the parent's directory (sys.spawnPiped); otherwise the child
// starts there (sys.spawnPipedIn) — a gate runner needs "run tools/x.sh in <repo>".
pub fn _sys_spawn_piped_in(argv: anytype, cwd: []const u8) *_SysProcess {
    const p = _allocator.create(_SysProcess) catch @panic("OOM");
    p.* = .{ .child = undefined, .alive = false, .pid = -1 };
    p.child = std.process.spawn(_io, .{
        .argv   = argv.items,
        .cwd    = if (cwd.len == 0) .inherit else .{ .path = cwd },
        .environ_map = _child_env_map(),
        .stdin  = .pipe,
        .stdout = .pipe,
        .stderr = .pipe,
    }) catch return p;
    p.alive = true;
    if (comptime builtin.target.os.tag != .windows) {
        if (p.child.id) |pid| p.pid = @intCast(pid);
    }
    return p;
}
pub fn _sys_process_write(p: *_SysProcess, data: []const u8) bool {
    if (!p.alive) return false;
    const f = p.child.stdin orelse return false;
    f.writeStreamingAll(_io, data) catch return false;
    return true;
}
pub fn _sys_process_close_stdin(p: *_SysProcess) void {
    if (p.child.stdin) |f| {
        f.close(_io);
        p.child.stdin = null;
    }
}
// Read whatever the pipe already holds (up to 64 KB per call) without blocking.
// Returns "" when nothing is pending or the stream is closed.
fn _sys_pipe_read_available(fo: ?std.Io.File) []const u8 {
    const f = fo orelse return "";
    var out: std.ArrayList(u8) = .empty;
    var chunk: [16384]u8 = undefined;
    var rounds: usize = 0;
    while (rounds < 4) : (rounds += 1) {
        if (comptime builtin.target.os.tag == .windows) {
            const k32 = struct {
                extern "kernel32" fn PeekNamedPipe(h: std.os.windows.HANDLE, buf: ?*anyopaque, n: u32, read: ?*u32, avail: ?*u32, left: ?*u32) callconv(.winapi) std.os.windows.BOOL;
                extern "kernel32" fn ReadFile(h: std.os.windows.HANDLE, buf: [*]u8, n: u32, read: ?*u32, ov: ?*anyopaque) callconv(.winapi) std.os.windows.BOOL;
            };
            var avail: u32 = 0;
            // windows.BOOL is an enum in Zig 0.16: compare against .FALSE, never 0.
            if (k32.PeekNamedPipe(f.handle, null, 0, null, &avail, null) == .FALSE) break; // closed/broken pipe
            if (avail == 0) break;
            var got: u32 = 0;
            const want: u32 = @min(avail, @as(u32, chunk.len));
            if (k32.ReadFile(f.handle, &chunk, want, &got, null) == .FALSE or got == 0) break;
            out.appendSlice(_allocator, chunk[0..got]) catch break;
        } else {
            var pfd = [_]std.posix.pollfd{.{ .fd = f.handle, .events = std.posix.POLL.IN, .revents = 0 }};
            const ready = std.posix.poll(&pfd, 0) catch break;
            if (ready == 0) break;
            if (pfd[0].revents & std.posix.POLL.IN == 0) break; // HUP/ERR with no data
            const n = std.posix.read(f.handle, &chunk) catch break;
            if (n == 0) break;
            out.appendSlice(_allocator, chunk[0..n]) catch break;
        }
    }
    return out.items;
}
// Whatever stdin already holds, without blocking (a relay that must also watch a
// child's pipe cannot afford a blocking read). Bypasses the shared line reader, so
// mixing it with sys.readLine in one program loses data — pick one.
pub fn _sys_stdin_read_available() []const u8 {
    return _sys_pipe_read_available(std.Io.File.stdin());
}
// True once stdin's writer has gone away (pipe closed / broken) and nothing is left
// to read. A relay uses it to pass EOF on to its child instead of spinning.
pub fn _sys_stdin_closed() bool {
    const f = std.Io.File.stdin();
    if (comptime builtin.target.os.tag == .windows) {
        const k32 = struct {
            extern "kernel32" fn PeekNamedPipe(h: std.os.windows.HANDLE, buf: ?*anyopaque, n: u32, read: ?*u32, avail: ?*u32, left: ?*u32) callconv(.winapi) std.os.windows.BOOL;
        };
        var avail: u32 = 0;
        return k32.PeekNamedPipe(f.handle, null, 0, null, &avail, null) == .FALSE;
    } else {
        var pfd = [_]std.posix.pollfd{.{ .fd = f.handle, .events = std.posix.POLL.IN, .revents = 0 }};
        const ready = std.posix.poll(&pfd, 0) catch return false;
        if (ready == 0) return false;
        if (pfd[0].revents & std.posix.POLL.IN != 0) return false;   // data first
        return (pfd[0].revents & (std.posix.POLL.HUP | std.posix.POLL.ERR | std.posix.POLL.NVAL)) != 0;
    }
}
// Raw bytes to stdout, no newline, no formatting (DAP frames must be byte-exact).
pub fn _sys_write_stdout(s: []const u8) void {
    _zbr_stdout().writeStreamingAll(_io, s) catch {};
}
pub fn _sys_process_read_available(p: *_SysProcess) []const u8 {
    return _sys_pipe_read_available(p.child.stdout);
}
pub fn _sys_process_read_err_available(p: *_SysProcess) []const u8 {
    return _sys_pipe_read_available(p.child.stderr);
}
pub fn _sys_process_kill(p: *_SysProcess) void {
    if (!p.alive) return;
    p.child.kill(_io);
    p.alive = false;
}
pub fn _sys_process_is_running(p: *_SysProcess) bool {
    if (!p.alive) return false;
    if (comptime builtin.target.os.tag == .windows) {
        const handle = p.child.id orelse { p.alive = false; return false; };
        var timeout: std.os.windows.LARGE_INTEGER = 0;
        const status = std.os.windows.ntdll.NtWaitForSingleObject(handle, .FALSE, &timeout);
        if (status == .TIMEOUT) return true;
        p.alive = false;
        var info: std.os.windows.PROCESS.BASIC_INFORMATION = undefined;
        p.exit_code = switch (std.os.windows.ntdll.NtQueryInformationProcess(handle, .BasicInformation, &info, @sizeOf(std.os.windows.PROCESS.BASIC_INFORMATION), null)) {
            // GH-94: the whole status, as Windows records it. Cut to its low byte, a crash
            // (0xC0000005, access violation) read as exit 5, the same as sys.exit(5).
            .SUCCESS => @as(i64, @intFromEnum(info.ExitStatus)),
            else => -1,
        };
        return false;
    } else {
        // Zig 0.16 has no std.posix.waitpid; use libc's when linked, else the raw
        // Linux syscall. rc == 0 means "still running" for WNOHANG; anything else
        // (exited, or an error such as ECHILD) means the child is gone.
        const pid = p.child.id orelse { p.alive = false; return false; };
        var status: u32 = 0;
        const rc: isize = if (comptime builtin.link_libc) blk: {
            var st: c_int = 0;
            const r: isize = @intCast(std.c.waitpid(@intCast(pid), &st, std.c.W.NOHANG));
            status = @bitCast(st);
            break :blk r;
        } else if (comptime builtin.target.os.tag == .linux) blk: {
            // The status pointee is *u32 in Zig 0.16 and *i32 in 0.17: take it from the signature.
            var st: std.meta.Child(_zbr_fn_info_param(@typeInfo(@TypeOf(std.os.linux.waitpid)).@"fn", 1)) = 0;
            const r: isize = @bitCast(std.os.linux.waitpid(@intCast(pid), &st, std.os.linux.W.NOHANG));
            status = @bitCast(st);
            break :blk r;
        } else @compileError("sys.spawn: isRunning needs libc on this target");
        if (rc == 0) return true;
        p.alive = false;
        // POSIX wait status: exited → low byte of status>>8; signalled → 128+signal (shell convention)
        if (rc > 0) {
            if ((status & 0x7f) == 0) p.exit_code = @intCast((status >> 8) & 0xff) else p.exit_code = 128 + @as(i64, @intCast(status & 0x7f));
        }
        return false;
    }
}
pub fn _sys_process_exit_code(p: *_SysProcess) i64 {
    if (p.alive) _ = _sys_process_is_running(p);   // reap if it has exited since the last look
    return p.exit_code;
}
// ONE process-wide stdin reader. `readerStreaming` reads AHEAD into its buffer
// (up to the buffer size per syscall), so a reader created per call silently
// discards whatever it pre-fetched beyond the line it returned. On a Windows
// console that is invisible (console reads return one line at a time); on a POSIX
// pipe the first readLine swallowed the whole LSP request and the next call saw
// EOF — `zebra lsp` answered nothing and exited 0 (found on Linux, 2026-09-06).
// Keeping the reader and its buffer alive across calls keeps consecutive reads
// aligned, which is the property the LSP framing depends on.
var _stdin_buf: [4096]u8 = undefined;
var _stdin_rdr: ?std.Io.File.Reader = null;
fn _stdin_reader() *std.Io.File.Reader {
    if (_stdin_rdr == null) _stdin_rdr = std.Io.File.stdin().readerStreaming(_io, &_stdin_buf);
    return &_stdin_rdr.?;
}
// BUG-619 (2026-10-23): both readers took ONE BYTE per `readSliceShort`, and on an empty
// buffer that call reads straight into the caller's 1-byte slice -- a read per byte, so the
// 4 KB buffer was never used: 10 MB of stdin took 18.5 s, ReleaseFast as well as Debug (plain
// Zig, same call: 18.5 s; `takeByte`: 0.09 s). They now scan the buffer itself (`peekGreedy`
// fills it), and a line that fits in it is ONE exact-size allocation instead of a List grown
// from 8 bytes (the census measured 123 bytes allocated per ~50-byte line).
pub fn _sys_readline() ?[]const u8 {
    const r = &_stdin_reader().interface;
    var line: std.ArrayList(u8) = .empty; // only for a line longer than what is buffered
    while (true) {
        const avail = r.peekGreedy(1) catch return _zbr_line_done(&line, null);
        if (std.mem.indexOfScalar(u8, avail, '\n')) |i| {
            const done = _zbr_line_done(&line, avail[0..i]);
            r.toss(i + 1);
            return done;
        }
        line.appendSlice(_allocator, avail) catch return null;
        r.toss(avail.len);
    }
}
// The line without its '\n' and with every '\r' dropped (as before); `tail` is the part
// still in the reader's buffer, copied before the caller tosses it. null = end of input
// with nothing read.
fn _zbr_line_done(line: *std.ArrayList(u8), tail: ?[]const u8) ?[]const u8 {
    if (tail) |t| {
        if (line.items.len == 0) {
            const out = _allocator.alloc(u8, t.len - std.mem.count(u8, t, "\r")) catch return null;
            var j: usize = 0;
            for (t) |c| if (c != '\r') {
                out[j] = c;
                j += 1;
            };
            return out;
        }
        line.appendSlice(_allocator, t) catch return null;
    } else if (line.items.len == 0) return null;
    var j: usize = 0;
    for (line.items) |c| if (c != '\r') {
        line.items[j] = c;
        j += 1;
    };
    return line.items[0..j];
}
// Read EXACTLY `count` bytes from stdin via the shared reader (so read-ahead from
// a preceding readLine is consumed, not lost — LSP Content-Length framing).
// Returns null at clean EOF; a short read at EOF returns what was read.
pub fn _sys_read_bytes(count: i64) ?[]const u8 {
    if (count <= 0) return "";
    const r = &_stdin_reader().interface;
    const want: usize = @intCast(count);
    var out: std.ArrayList(u8) = .empty;
    while (out.items.len < want) {
        const avail = r.peekGreedy(1) catch return if (out.items.len > 0) out.items else null;
        const take = @min(avail.len, want - out.items.len);
        out.appendSlice(_allocator, avail[0..take]) catch return null;
        r.toss(take);
    }
    return out.items;
}
// ── DynLib — platform plugin loader ───────────────────────────────────────────
// Zig 0.16's std.DynLib has NO Windows arm (`@compileError("unsupported platform")`),
// found by the first --daily on Windows after the dynlib gate was registered
// (2026-09-10). The loader is therefore selected here: kernel32 on Windows, std.DynLib
// (dlopen) everywhere else, behind one `lookup`/`close` surface codegen emits against.
pub const _DynLibInner = if (builtin.target.os.tag == .windows) struct {
    handle: std.os.windows.HMODULE,
    extern "kernel32" fn LoadLibraryExW(lpLibFileName: [*:0]const u16, hFile: ?*anyopaque, dwFlags: u32) callconv(.winapi) ?std.os.windows.HMODULE;
    extern "kernel32" fn GetProcAddress(hModule: std.os.windows.HMODULE, lpProcName: [*:0]const u8) callconv(.winapi) ?*anyopaque;
    extern "kernel32" fn FreeLibrary(hModule: std.os.windows.HMODULE) callconv(.winapi) c_int;
    pub fn open(path: []const u8) anyerror!@This() {
        const wide = try std.unicode.wtf8ToWtf16LeAllocZ(_allocator, path);
        const h = LoadLibraryExW(wide.ptr, null, 0) orelse return error.FileNotFound;
        return .{ .handle = h };
    }
    pub fn lookup(self: @This(), comptime T: type, name: [:0]const u8) ?T {
        const p = GetProcAddress(self.handle, name.ptr) orelse return null;
        return @as(T, @ptrCast(@alignCast(p)));
    }
    pub fn close(self: *@This()) void {
        _ = FreeLibrary(self.handle);
    }
} else struct {
    dl: std.DynLib,
    pub fn open(path: []const u8) anyerror!@This() {
        return .{ .dl = try std.DynLib.open(path) };
    }
    pub fn lookup(self: *@This(), comptime T: type, name: [:0]const u8) ?T {
        return self.dl.lookup(T, name);
    }
    pub fn close(self: *@This()) void {
        self.dl.close();
    }
};
pub const _DynLib = struct {
    lib: _DynLibInner,
};
pub fn _dynlib_open(path: []const u8) anyerror!*_DynLib {
    const dl = _allocator.create(_DynLib) catch @panic("OOM");
    errdefer _allocator.destroy(dl);
    dl.lib = try _DynLibInner.open(path);
    return dl;
}
pub fn _dynlib_close(dl: *_DynLib) void {
    dl.lib.close();
}
// ── Chan(T) — thread-safe channel (buffered or rendezvous) ────────────────────
pub fn _Chan(comptime T: type) type {
    return struct {
        mutex:     std.Io.Mutex = .init,
        not_empty: std.Io.Condition = .init,
        not_full:  std.Io.Condition = .init,
        buf:       std.ArrayList(T),
        capacity:  usize,
        closed:    bool = false,

        const Self = @This();
        const _alloc = std.heap.page_allocator;
        const _dio = std.Options.debug_io;

        pub fn init(cap: usize) Self {
            return .{ .buf = .empty, .capacity = cap };
        }

        pub fn send(self: *Self, val: T) void {
            self.mutex.lockUncancelable(_dio);
            defer self.mutex.unlock(_dio);
            if (self.closed) @panic("send on closed channel");
            const eff_cap: usize = if (self.capacity == 0) 1 else self.capacity;
            while (self.buf.items.len >= eff_cap and !self.closed)
                self.not_full.waitUncancelable(_dio, &self.mutex);
            if (self.closed) return;
            self.buf.append(_alloc, val) catch @panic("OOM");
            self.not_empty.signal(_dio);
            // Rendezvous (cap=0): sender blocks until receiver drains the slot.
            if (self.capacity == 0) {
                while (self.buf.items.len > 0 and !self.closed)
                    self.not_full.waitUncancelable(_dio, &self.mutex);
            }
        }

        pub fn recv(self: *Self) ?T {
            self.mutex.lockUncancelable(_dio);
            defer self.mutex.unlock(_dio);
            while (self.buf.items.len == 0 and !self.closed)
                self.not_empty.waitUncancelable(_dio, &self.mutex);
            if (self.buf.items.len == 0) return null;
            const val = self.buf.orderedRemove(0);
            self.not_full.signal(_dio);
            return val;
        }

        // Non-blocking receive: a value if one is ready right now, else null.
        pub fn tryRecv(self: *Self) ?T {
            self.mutex.lockUncancelable(_dio);
            defer self.mutex.unlock(_dio);
            if (self.buf.items.len == 0) return null;
            const val = self.buf.orderedRemove(0);
            self.not_full.signal(_dio);
            return val;
        }

        // Timed receive: a value if one arrives within `seconds`, else null (also
        // null if the channel is closed and drained).  Poll-based so it is
        // correct-by-construction — no lock-ordering or lost-wakeup subtlety —
        // at ~2ms granularity, which is fine for timeouts/debounce.  A future
        // upgrade could use a futex timed-wait (std.Io futexWaitTimeout) to remove
        // the polling entirely; the observable semantics would be unchanged.
        pub fn recvTimeout(self: *Self, seconds: f64) ?T {
            const start: i128 = @intCast(std.Io.Timestamp.now(_io, .awake).nanoseconds);
            // A NaN timeout is no length of time: refused. One too long for any clock to
            // reach (inf included) is a wait with no deadline; @intFromFloat of it trapped
            // in Debug and was undefined behaviour in ReleaseFast.
            if (std.math.isNan(seconds)) std.debug.panic("Chan.recvTimeout: the timeout is nan", .{});
            const budget_ns = @max(seconds, 0.0) * @as(f64, @floatFromInt(std.time.ns_per_s));
            const budget: i128 = if (budget_ns < 9.0e18) @intFromFloat(budget_ns) else std.math.maxInt(i128);
            while (true) {
                self.mutex.lockUncancelable(_dio);
                if (self.buf.items.len > 0) {
                    const val = self.buf.orderedRemove(0);
                    self.not_full.signal(_dio);
                    self.mutex.unlock(_dio);
                    return val;
                }
                const is_closed = self.closed;
                self.mutex.unlock(_dio);
                if (is_closed) return null;
                const now: i128 = @intCast(std.Io.Timestamp.now(_io, .awake).nanoseconds);
                if (now - start >= budget) return null;
                _sysSleep(2);
            }
        }

        pub fn close(self: *Self) void {
            self.mutex.lockUncancelable(_dio);
            defer self.mutex.unlock(_dio);
            self.closed = true;
            self.not_empty.broadcast(_dio);
            self.not_full.broadcast(_dio);
        }
    };
}
pub fn _chan_create(comptime T: type, cap: i64) *_Chan(T) {
    const ch = std.heap.page_allocator.create(_Chan(T)) catch @panic("OOM");
    ch.* = _Chan(T).init(@intCast(@max(cap, 0)));
    return ch;
}
// ── ObjectPool(T) — fixed-capacity recycling pool (§28h) ──────────────────────
// For a class Bullet, T is the instance type `*Bullet` (Zebra classes are
// pointer-typed).  init() pre-allocates `cap` objects; take() hands out a free
// one (null when exhausted); give(obj) returns it.  Objects are RECYCLED — a
// taken object keeps its previous field values, so callers re-initialize on
// take.  Contract-guarded: give() panics on a double-release or an object not
// owned by this pool.  Pooling only makes sense for heap objects (classes);
// `ObjectPool(int)` fails to compile (@typeInfo(T).pointer), which is intended.
pub fn _ObjectPool(comptime T: type) type {
    return struct {
        slots:  []T,
        in_use: []bool,
        const Self = @This();
        const _alloc = std.heap.page_allocator;

        pub fn init(cap: usize) Self {
            const slots  = _alloc.alloc(T, cap) catch @panic("OOM");
            const in_use = _alloc.alloc(bool, cap) catch @panic("OOM");
            for (slots) |*s| s.* = _alloc.create(@typeInfo(T).pointer.child) catch @panic("OOM");
            @memset(in_use, false);
            return .{ .slots = slots, .in_use = in_use };
        }

        pub fn take(self: *Self) ?T {
            for (self.in_use, 0..) |used, i| {
                if (!used) { self.in_use[i] = true; return self.slots[i]; }
            }
            return null; // pool exhausted — every object is checked out
        }

        pub fn give(self: *Self, obj: T) void {
            for (self.slots, 0..) |s, i| {
                if (s == obj) {
                    if (!self.in_use[i])
                        @panic("ObjectPool.give: double release (object was not taken)");
                    self.in_use[i] = false;
                    return;
                }
            }
            @panic("ObjectPool.give: object not owned by this pool");
        }

        pub fn inUse(self: *Self) i64 { // number currently checked out
            var n: i64 = 0;
            for (self.in_use) |used| { if (used) n += 1; }
            return n;
        }
    };
}
pub fn _objpool_create(comptime T: type, cap: i64) *_ObjectPool(T) {
    const p = std.heap.page_allocator.create(_ObjectPool(T)) catch @panic("OOM");
    p.* = _ObjectPool(T).init(@intCast(@max(cap, 0)));
    return p;
}
// File.append(path, content): Zig 0.16 removed File.seekFromEnd, so append is
// read-existing + concat + rewrite (creates the file if absent).
pub fn _file_append(path: []const u8, content: []const u8) void {
    const p = _zbr_norm_path(path);
    // BUG-310. `catch ""` here is deliberate for "the file does not exist yet" -- and was
    // catching EVERYTHING. createFile below TRUNCATES, so an AccessDenied, a
    // SharingViolation or a transient read error left the file holding only the appended
    // fragment: silent data loss. Discriminate, exactly as BUG-307 did for delete. The
    // two lines below already panic on failure, so refusing an unexpected READ error is
    // this function's existing contract rather than a new policy.
    const existing: []const u8 = std.Io.Dir.cwd().readFileAlloc(_io, p, _allocator, .unlimited) catch |_fa_err| switch (_fa_err) {
        error.FileNotFound => "",
        else => @panic("File.append: cannot read existing file (refusing to truncate it)"),
    };
    const combined = _str_concat(existing, content, _allocator);
    const wf = std.Io.Dir.cwd().createFile(_io, p, .{}) catch @panic("File.append error");
    defer wf.close(_io);
    wf.writeStreamingAll(_io, combined) catch @panic("File.append write error");
}
// ── Atomic(T) — lock-free atomic counter / flag ───────────────────────────────
pub fn _Atomic(comptime T: type) type {
    return struct {
        val: std.atomic.Value(T),

        pub fn load(self: *@This()) T {
            return self.val.load(.seq_cst);
        }
        pub fn store(self: *@This(), v: T) void {
            self.val.store(v, .seq_cst);
        }
        pub fn add(self: *@This(), delta: T) T {
            return self.val.fetchAdd(delta, .seq_cst);
        }
        pub fn sub(self: *@This(), delta: T) T {
            return self.val.fetchSub(delta, .seq_cst);
        }
        pub fn swap(self: *@This(), v: T) T {
            return self.val.swap(v, .seq_cst);
        }
        pub fn cas(self: *@This(), expected: T, desired: T) bool {
            return self.val.cmpxchgStrong(expected, desired, .seq_cst, .seq_cst) == null;
        }
    };
}
pub fn _atomic_create(comptime T: type, v: T) *_Atomic(T) {
    const ptr = std.heap.page_allocator.create(_Atomic(T)) catch @panic("OOM");
    ptr.* = .{ .val = std.atomic.Value(T).init(v) };
    return ptr;
}
// ── ThreadPool(n) — bounded worker pool ──────────────────────────────────────
// ── ThreadPool(n) — bounded worker pool ──────────────────────────────────────
pub const _ThreadTask = struct {
    invoke:   *const fn (*anyopaque) void,
    ctx:      *anyopaque,
    free_ctx: *const fn (*anyopaque) void,
    next:     ?*_ThreadTask = null,
};
pub fn _tp_noop_free(ctx: *anyopaque) void { _ = ctx; }
pub const _ThreadPool = struct {
    mutex:     std.Io.Mutex,
    has_work:  std.Io.Condition,
    all_done:  std.Io.Condition,
    head:      ?*_ThreadTask,
    in_flight: usize,
    shutdown:  bool,

    // submit accepts both plain fn()void and Zebra lambda structs (anytype dispatch).
    pub fn submit(self: *_ThreadPool, f: anytype) void {
        const T = @TypeOf(f);
        const pa = std.heap.page_allocator;
        const task = pa.create(_ThreadTask) catch @panic("OOM");
        if (comptime @typeInfo(T) == .@"fn") {
            // A by-value `fn() void` is a comptime-only type, so it can't live in a
            // heap FnBox.  Coerce to the fn-pointer type first (mirrors _ws/_http/_tcp_serve).
            const FnPtr = *const T;
            const fp: FnPtr = f;
            const FnBox = struct { func: FnPtr };
            const box = pa.create(FnBox) catch @panic("OOM");
            box.* = .{ .func = fp };
            const Inv = struct {
                fn invoke(ctx: *anyopaque) void { @as(*FnBox, @ptrCast(@alignCast(ctx))).func(); }
                fn free(ctx: *anyopaque) void { pa.destroy(@as(*FnBox, @ptrCast(@alignCast(ctx)))); }
            };
            task.* = .{ .invoke = Inv.invoke, .ctx = @ptrCast(box), .free_ctx = Inv.free };
        } else {
            const cap = pa.create(T) catch @panic("OOM");
            cap.* = f;
            const Inv = struct {
                fn invoke(ctx: *anyopaque) void { @as(*T, @ptrCast(@alignCast(ctx))).call(); }
                fn free(ctx: *anyopaque) void { pa.destroy(@as(*T, @ptrCast(@alignCast(ctx)))); }
            };
            task.* = .{ .invoke = Inv.invoke, .ctx = @ptrCast(cap), .free_ctx = Inv.free };
        }
        self.mutex.lockUncancelable(_io);
        if (self.head == null) {
            self.head = task;
        } else {
            var t = self.head.?;
            while (t.next) |n| t = n;
            t.next = task;
        }
        self.in_flight += 1;
        self.mutex.unlock(_io);
        self.has_work.signal(_io);
    }

    pub fn wait(self: *_ThreadPool) void {
        self.mutex.lockUncancelable(_io);
        defer self.mutex.unlock(_io);
        while (self.in_flight > 0) {
            self.all_done.waitUncancelable(_io, &self.mutex);
        }
    }

    pub fn worker(self: *_ThreadPool) void {
        const pa = std.heap.page_allocator;
        while (true) {
            self.mutex.lockUncancelable(_io);
            while (self.head == null and !self.shutdown) {
                self.has_work.waitUncancelable(_io, &self.mutex);
            }
            if (self.head == null) {
                self.mutex.unlock(_io);
                return;
            }
            const task = self.head.?;
            self.head = task.next;
            self.mutex.unlock(_io);
            task.invoke(task.ctx);
            task.free_ctx(task.ctx);
            pa.destroy(task);
            self.mutex.lockUncancelable(_io);
            self.in_flight -= 1;
            const was_last = self.in_flight == 0;
            self.mutex.unlock(_io);
            if (was_last) self.all_done.broadcast(_io);
        }
    }
};
pub fn _thread_pool_create(n: i64) *_ThreadPool {
    const pool = std.heap.page_allocator.create(_ThreadPool) catch @panic("OOM");
    pool.* = .{
        .mutex     = .init,
        .has_work  = .init,
        .all_done  = .init,
        .head      = null,
        .in_flight = 0,
        .shutdown  = false,
    };
    const n_threads: usize = @intCast(@max(n, 1));
    for (0..n_threads) |_| {
        const t = std.Thread.spawn(.{}, _ThreadPool.worker, .{pool}) catch @panic("ThreadPool: spawn failed");
        t.detach();
    }
    return pool;
}

// sys.go(lambda) — fire-and-forget thread spawn.
// Accepts either a plain fn() void (no-capture lambda) or a struct with a
// call(self) void method (captured lambda).  Both patterns are produced by
// Zebra's lambda codegen; comptime dispatch selects the right Thread.spawn form.
pub fn _sys_go(f: anytype) void {
    const T = @TypeOf(f);
    const _t = if (comptime @typeInfo(T) == .@"fn")
        std.Thread.spawn(.{}, f, .{}) catch @panic("sys.go: thread spawn failed")
    else
        std.Thread.spawn(.{}, _ZbrGoRun(T).run, .{f}) catch @panic("sys.go: thread spawn failed");
    _t.detach();
}
/// BUG-444: a capture thunk's `call` takes `self: *@This()` when its body assigns through a
/// capture (`c.n = 5`), and spawning `T.call` passed the thunk BY VALUE -- "expected type
/// '*T', found 'T'". The thunk is copied into the new thread's own stack frame here and
/// called there, which fits every receiver form (`@This()`, `*const`, `*`) with no
/// allocation, and gives the thread a copy that no arena rewind in the spawner can free.
fn _ZbrGoRun(comptime T: type) type {
    return struct {
        fn run(v: T) void {
            var local = v;
            _ = &local;
            local.call();
        }
    };
}

// ── Build system ──────────────────────────────────────────────────────────────
pub const _Build_Kind = enum { exe, lib, test_ };
pub const _BuildTarget = struct {
    kind:     _Build_Kind,
    name:     []const u8,
    entry:    []const u8,
    platform: ?[]const u8 = null,
    option:   ?[]const u8 = null,   // GH-167: the first option key, for the refusal
    linked:   ?*_BuildTarget = null,
};
pub const _Build = struct { targets: std.ArrayList(*_BuildTarget) };
pub var _global_build: ?*_Build = null;
pub var _build_ran: bool = false;
pub var _list_targets_mode: bool = false;
pub fn _build_new(alloc: std.mem.Allocator) *_Build {
    const b = alloc.create(_Build) catch @panic("OOM");
    b.* = .{ .targets = .empty };
    _global_build = b;
    return b;
}
pub fn _build_add(b: *_Build, kind: _Build_Kind, name: []const u8, entry: []const u8) *_BuildTarget {
    const t = _allocator.create(_BuildTarget) catch @panic("OOM");
    t.* = .{ .kind = kind, .name = name, .entry = entry };
    b.targets.append(_allocator, t) catch @panic("OOM");
    return t;
}
pub fn _build_target_link_lib(t: *_BuildTarget, dep: *_BuildTarget) *_BuildTarget {
    t.linked = dep; return t;
}
pub fn _build_target_platform(t: *_BuildTarget, p: []const u8) *_BuildTarget {
    t.platform = p; return t;
}
pub fn _build_target_option(t: *_BuildTarget, k: []const u8, v: []const u8) *_BuildTarget {
    _ = v;
    if (t.option == null) t.option = k;
    return t;
}
pub fn _build_dep_stub(_n: []const u8, _v: []const u8) void { _ = _n; _ = _v; }
/// `b.requires("^1.0")`: the version range is checked by the COMPILER's front end (a
/// build program that reached this line was compiled by a compiler in range), so the
/// runtime side is a marker only.
pub fn _build_requires(_b: *_Build, _spec: []const u8) void { _ = _b; _ = _spec; }
pub fn _build_target_by_name(b: *_Build, name: []const u8) *_BuildTarget {
    for (b.targets.items) |t| {
        if (std.mem.eql(u8, t.name, name)) return t;
    }
    std.debug.print("build: no target named '{s}'\n", .{name});
    std.process.exit(1);
}
pub fn _build_list_targets(b: *_Build) void {
    const _stdout = _zbr_stdout();
    _stdout.writeStreamingAll(_io, "{\"targets\":[") catch {};
    for (b.targets.items, 0..) |t, i| {
        if (i > 0) _stdout.writeStreamingAll(_io, ",") catch {};
        const kind_str: []const u8 = switch (t.kind) {
            .exe   => "exe",
            .lib   => "lib",
            .test_ => "test",
        };
        const _s = std.fmt.allocPrint(std.heap.page_allocator, "{{\"name\":\"{s}\",\"kind\":\"{s}\",\"entry\":\"{s}\"}}", .{ t.name, kind_str, t.entry }) catch continue;
        defer std.heap.page_allocator.free(_s);
        _stdout.writeStreamingAll(_io, _s) catch {};
    }
    _stdout.writeStreamingAll(_io, "]}\n") catch {};
}
pub fn _build_auto_run() void {
    if (!_build_ran) {
        if (_global_build) |b| _build_run(b);
    }
}
pub fn _build_run(b: *_Build) void {
    _build_ran = true;
    if (_list_targets_mode) { _build_list_targets(b); return; }
    // BUG-327, BOTH LAYERS.
    //
    // LAYER 1 was a stale API: std.fs.selfExePathAlloc was REMOVED in Zig 0.16, so this
    // could not compile at all and `zebra build` had never worked on this toolchain.
    //
    // LAYER 2 is the one that mattered, and fixing only layer 1 made things WORSE (a fast
    // error became an infinite loop, and that attempt was reverted): asking for OUR OWN
    // executable path answers "where am I?" when the question is "where is the COMPILER?".
    // The running program here is the generated build program, not zebra.exe, so it
    // re-invoked ITSELF forever.
    //
    // The compiler now tells us explicitly, via the environment. `zebra build` sets
    // ZEBRA_COMPILER to its own path before running this program, so the answer comes from
    // the process that actually knows it rather than from a guess about our own identity.
    // An installer can set it too. If it is missing we REFUSE with the reason and the fix,
    // rather than falling back to a guess -- a silent fallback here is what produced the
    // infinite loop.
    const self_exe = _sys_getenv("ZEBRA_COMPILER") orelse {
        std.debug.print(
            \\build: ZEBRA_COMPILER is not set, so this build cannot find the Zebra compiler.
            \\  It is normally set for you by `zebra build`. If you are running a generated
            \\  build program directly, set it to the zebra executable you want it to use.
            \\
        , .{});
        std.process.exit(1);
    };
    defer _allocator.free(self_exe);
    // BUG-720: each exe target is built by the COMPILER, `zebra --emit-exe=zig-out/bin/<name>
    // <entry>` -- the run path's own link step (backend choice, -lc, `use`d C sources and
    // prebuilt libraries, sqlite3.c, the pinned zig). This used to run `--emit-zig` and then a
    // bare `zig build-exe` with none of those: a SQLite program failed to link (16 undefined
    // sqlite3_* symbols), any C dependency was dropped, the zig was whatever PATH found rather
    // than the compiler's, and on Windows the output had no `.exe`. ZEBRA_BUILD_FLAGS carries
    // `zebra build`'s --release / --turbo / --cpu / --single-threaded (set by the compiler).
    const bflags_env = _sys_getenv("ZEBRA_BUILD_FLAGS");
    defer if (bflags_env) |f| _allocator.free(f);
    // GH-167: `platform` and `option` are recorded and NOT applied -- zebra build cannot
    // cross-compile or pass a zig option through -- so a target that sets either is refused
    // before anything is built. Building it anyway made a host Debug binary and reported
    // success, which a user reads as the Linux or ReleaseSafe build they asked for.
    var refused = false;
    for (b.targets.items) |t| {
        if (t.platform) |pl| {
            std.debug.print("build: {s}: platform(\"{s}\") is not applied yet: zebra build cannot cross-compile, so it would build for this machine. Remove the call to build for this machine.\n", .{ t.name, pl });
            refused = true;
        }
        if (t.option) |k| {
            std.debug.print("build: {s}: option(\"{s}\", ...) is not applied yet: zebra build passes no option through to zig. Remove the call; for an optimised build run `zebra build --release`.\n", .{ t.name, k });
            refused = true;
        }
    }
    if (refused) std.process.exit(1);
    std.Io.Dir.cwd().createDirPath(_io, "zig-out/bin") catch {};
    for (b.targets.items) |t| {
        switch (t.kind) {
            .exe => {
                const exe_ext: []const u8 = if (builtin.os.tag == .windows and std.mem.indexOfScalar(u8, t.name, '.') == null) ".exe" else "";
                const out_path  = std.fmt.allocPrint(_allocator, "zig-out/bin/{s}{s}", .{ t.name, exe_ext }) catch @panic("OOM");
                const emit_flag = std.fmt.allocPrint(_allocator, "--emit-exe={s}",     .{out_path})           catch @panic("OOM");
                defer _allocator.free(out_path);
                defer _allocator.free(emit_flag);
                var argv: std.ArrayList([]const u8) = .empty;
                defer argv.deinit(_allocator);
                argv.append(_allocator, self_exe) catch @panic("OOM");
                if (bflags_env) |f| {
                    var it = std.mem.tokenizeScalar(u8, f, ' ');
                    while (it.next()) |flag| argv.append(_allocator, flag) catch @panic("OOM");
                }
                argv.append(_allocator, emit_flag) catch @panic("OOM");
                argv.append(_allocator, t.entry) catch @panic("OOM");
                const bflags_shown: []const u8 = if (bflags_env) |f| f else "";
                std.debug.print("build: {s}: zebra {s}{s}{s} {s}\n", .{ t.name, bflags_shown, if (bflags_shown.len > 0) " " else "", emit_flag, t.entry });
                {
                    var ch = std.process.spawn(_io, .{ .argv = argv.items, .stdin = .ignore, .stdout = .inherit, .stderr = .inherit }) catch { std.debug.print("build: {s}: could not start the compiler ({s})\n", .{ t.name, self_exe }); std.process.exit(1); };
                    const term = ch.wait(_io) catch { std.debug.print("build: {s}: compiler wait failed\n", .{t.name}); std.process.exit(1); };
                    switch (term) { .exited => |c| { if (c != 0) { std.debug.print("build: {s}: the compiler refused {s} (exit {d})\n", .{ t.name, t.entry, c }); std.process.exit(1); } }, else => { std.debug.print("build: {s}: the compiler was terminated\n", .{t.name}); std.process.exit(1); } }
                }
                std.debug.print("build: {s} \xe2\x86\x92 {s}\n", .{ t.name, out_path });
            },
            .lib   => std.debug.print("build: lib targets not yet implemented ({s})\n",  .{t.name}),
            .test_ => std.debug.print("build: test targets not yet implemented ({s})\n", .{t.name}),
        }
    }
}
// GH-107: `epoch_ms` is always the INSTANT (ms since the Unix epoch, UTC). A value from
// inZone / local() also carries the zone's UTC offset at that instant, in minutes; the
// calendar fields, format, inCalendar and toIso8601 read the local wall clock
// (epoch_ms + offset), while comparisons, intervals, timestamp and toEpoch read the instant.
// The offset is fixed: adding hours to a zoned value does not re-read DST.
// Equality, ordering and hashing are the INSTANT's, so `==`, `<`, `in`, a Set member and a
// map key agree with `.equals` / `.before` (Fable's finding: with two fields the generic
// struct arm compared both).
pub const _DateTime = struct {
    epoch_ms: i64,
    offsetMinutes: i64 = 0,
    pub fn equals(self: _DateTime, other: _DateTime) bool { return self.epoch_ms == other.epoch_ms; }
    pub fn hash(self: _DateTime) u64 { return std.hash.Wyhash.hash(0, std.mem.asBytes(&self.epoch_ms)); }
    // GH-108: `<` `<=` `>` `>=` go through _zebra_lt & co., which order by a `compare` cue.
    pub fn compare(self: _DateTime, other: _DateTime) i64 {
        return if (self.epoch_ms < other.epoch_ms) -1 else if (self.epoch_ms > other.epoch_ms) 1 else 0;
    }
};
pub fn _dt_local_ms(dt: _DateTime) i64 { return dt.epoch_ms + dt.offsetMinutes * 60000; }
pub const _CalendarView = struct {
    year: i64, month: i64, day: i64, weekday: i64,
    monthName: []const u8, era: []const u8,
};
pub const _DtG = struct { year: i64, month: i64, day: i64, hour: i64, minute: i64, second: i64 };
pub fn _dt_is_leap(year: i64) bool {
    return @mod(year, 4) == 0 and (@mod(year, 100) != 0 or @mod(year, 400) == 0);
}
pub fn _dt_days_in_month(year: i64, month: i64) i64 {
    const _d = [12]i64{ 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 };
    if (month == 2 and _dt_is_leap(year)) return 29;
    return _d[@intCast(month - 1)];
}
pub fn _dt_to_gregorian(epoch_ms: i64) _DtG {
    const epoch_s   = @divFloor(epoch_ms, 1000);
    const epoch_days = @divFloor(epoch_s, 86400);
    const time_rem  = @mod(epoch_s, 86400);
    // Fliegel-Van Flandern: JDN → civil Gregorian date
    const jd = epoch_days + 2440588;
    var l  = jd + 68569;
    const n  = @divFloor(4 * l, 146097);
    l = l - @divFloor(146097 * n + 3, 4);
    const ii = @divFloor(4000 * (l + 1), 1461001);
    l = l - @divFloor(1461 * ii, 4) + 31;
    const jj = @divFloor(80 * l, 2447);
    const day   = l - @divFloor(2447 * jj, 80);
    l = @divFloor(jj, 11);
    const month = jj + 2 - 12 * l;
    const year  = 100 * (n - 49) + ii + l;
    return .{
        .year = year, .month = month, .day = day,
        .hour   = @divFloor(time_rem, 3600),
        .minute = @divFloor(@mod(time_rem, 3600), 60),
        .second = @mod(time_rem, 60),
    };
}
pub fn _dt_from_gregorian(year: i64, month: i64, day: i64, hour: i64, minute: i64, second: i64) _DateTime {
    // Richards algorithm: civil date → JDN
    const a   = @divFloor(14 - month, 12);
    const y   = year + 4800 - a;
    const m   = month + 12 * a - 3;
    const jdn = day + @divFloor(153 * m + 2, 5) + 365 * y
              + @divFloor(y, 4) - @divFloor(y, 100) + @divFloor(y, 400) - 32045;
    const epoch_days = jdn - 2440588;
    const epoch_s    = epoch_days * 86400 + hour * 3600 + minute * 60 + second;
    return .{ .epoch_ms = epoch_s * 1000 };
}
pub fn _dt_now() _DateTime { return .{ .epoch_ms = @intCast(@divTrunc(std.Io.Timestamp.now(_io, .real).nanoseconds, std.time.ns_per_ms)) }; }
pub fn _dt_weekday(dt: _DateTime) i64 {
    // epoch_days=0 is Thursday (ISO 4); Monday=1 … Sunday=7
    const epoch_days = @divFloor(_dt_local_ms(dt), 86400000);
    return @mod(epoch_days + 3, 7) + 1;
}
pub fn _dt_add_days(dt: _DateTime, n: i64) _DateTime    { return .{ .epoch_ms = dt.epoch_ms + n * 86400000, .offsetMinutes = dt.offsetMinutes }; }
pub fn _dt_add_hours(dt: _DateTime, n: i64) _DateTime   { return .{ .epoch_ms = dt.epoch_ms + n * 3600000, .offsetMinutes = dt.offsetMinutes }; }
pub fn _dt_add_minutes(dt: _DateTime, n: i64) _DateTime { return .{ .epoch_ms = dt.epoch_ms + n * 60000, .offsetMinutes = dt.offsetMinutes }; }
pub fn _dt_add_seconds(dt: _DateTime, n: i64) _DateTime { return .{ .epoch_ms = dt.epoch_ms + n * 1000, .offsetMinutes = dt.offsetMinutes }; }
// The calendar arithmetic works on the local wall clock and keeps the offset.
fn _dt_from_local(local: _DateTime, offset_min: i64) _DateTime {
    return .{ .epoch_ms = local.epoch_ms - offset_min * 60000, .offsetMinutes = offset_min };
}
pub fn _dt_add_months(dt: _DateTime, months: i64) _DateTime {
    const g      = _dt_to_gregorian(_dt_local_ms(dt));
    const total  = (g.month - 1) + months;
    const ny     = g.year + @divFloor(total, 12);
    const nm     = @mod(total, 12) + 1;
    const max_d  = _dt_days_in_month(ny, nm);
    const nd     = if (g.day > max_d) max_d else g.day;
    return _dt_from_local(_dt_from_gregorian(ny, nm, nd, g.hour, g.minute, g.second), dt.offsetMinutes);
}
pub fn _dt_add_years(dt: _DateTime, years: i64) _DateTime {
    const g     = _dt_to_gregorian(_dt_local_ms(dt));
    const ny    = g.year + years;
    const max_d = _dt_days_in_month(ny, g.month);
    const nd    = if (g.day > max_d) max_d else g.day;
    return _dt_from_local(_dt_from_gregorian(ny, g.month, nd, g.hour, g.minute, g.second), dt.offsetMinutes);
}
pub fn _dt_to_iso8601(dt: _DateTime) []const u8 {
    const g = _dt_to_gregorian(_dt_local_ms(dt));
    // GH-107: the wall clock is labelled with its own offset; `Z` only when it is UTC's.
    var zbuf: [8]u8 = undefined;
    const zone: []const u8 = if (dt.offsetMinutes == 0) "Z" else blk: {
        const a: u64 = @abs(dt.offsetMinutes);
        break :blk std.fmt.bufPrint(&zbuf, "{c}{d:0>2}:{d:0>2}",
            .{ @as(u8, if (dt.offsetMinutes < 0) '-' else '+'), a / 60, a % 60 }) catch "Z";
    };
    return std.fmt.allocPrint(_allocator,
        "{d:0>4}-{d:0>2}-{d:0>2}T{d:0>2}:{d:0>2}:{d:0>2}{s}",
        .{ @as(u32, @intCast(g.year)), @as(u8, @intCast(g.month)), @as(u8, @intCast(g.day)),
           @as(u8, @intCast(g.hour)),  @as(u8, @intCast(g.minute)), @as(u8, @intCast(g.second)), zone }) catch "";
}
pub fn _dt_format(dt: _DateTime, pattern: []const u8) []const u8 {
    const g = _dt_to_gregorian(_dt_local_ms(dt));
    const _sm = [_][]const u8{"","Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"};
    const _lm = [_][]const u8{"","January","February","March","April","May","June","July","August","September","October","November","December"};
    const _sw = [_][]const u8{"","Mon","Tue","Wed","Thu","Fri","Sat","Sun"};
    const _lw = [_][]const u8{"","Monday","Tuesday","Wednesday","Thursday","Friday","Saturday","Sunday"};
    var out: std.ArrayList(u8) = .empty;
    var tmp: [32]u8 = undefined;
    var i: usize = 0;
    while (i < pattern.len) {
        const c = pattern[i];
        var cnt: usize = 1;
        while (i + cnt < pattern.len and pattern[i + cnt] == c) cnt += 1;
        const _uy = @as(u32, @intCast(g.year));
        const _um = @as(u8,  @intCast(g.month));
        const _ud = @as(u8,  @intCast(g.day));
        const _uh = @as(u8,  @intCast(g.hour));
        const _umin = @as(u8, @intCast(g.minute));
        const _us = @as(u8,  @intCast(g.second));
        switch (c) {
            'y' => if (cnt >= 4) out.appendSlice(_allocator, std.fmt.bufPrint(&tmp, "{d:0>4}", .{_uy}) catch "") catch {}
                   else out.appendSlice(_allocator, std.fmt.bufPrint(&tmp, "{d:0>2}", .{_uy % 100}) catch "") catch {},
            'M' => if (cnt >= 4) out.appendSlice(_allocator, _lm[@intCast(g.month)]) catch {}
                   else if (cnt >= 3) out.appendSlice(_allocator, _sm[@intCast(g.month)]) catch {}
                   else if (cnt >= 2) out.appendSlice(_allocator, std.fmt.bufPrint(&tmp, "{d:0>2}", .{_um}) catch "") catch {}
                   else out.appendSlice(_allocator, std.fmt.bufPrint(&tmp, "{d}", .{_um}) catch "") catch {},
            'd' => if (cnt >= 2) out.appendSlice(_allocator, std.fmt.bufPrint(&tmp, "{d:0>2}", .{_ud}) catch "") catch {}
                   else out.appendSlice(_allocator, std.fmt.bufPrint(&tmp, "{d}", .{_ud}) catch "") catch {},
            'H' => out.appendSlice(_allocator, std.fmt.bufPrint(&tmp, "{d:0>2}", .{_uh}) catch "") catch {},
            'm' => out.appendSlice(_allocator, std.fmt.bufPrint(&tmp, "{d:0>2}", .{_umin}) catch "") catch {},
            's' => out.appendSlice(_allocator, std.fmt.bufPrint(&tmp, "{d:0>2}", .{_us}) catch "") catch {},
            'E' => { const _wd: usize = @intCast(_dt_weekday(dt)); out.appendSlice(_allocator, if (cnt >= 4) _lw[_wd] else _sw[_wd]) catch {}; },
            else => out.appendNTimes(_allocator, c, cnt) catch {},
        }
        i += cnt;
    }
    return out.toOwnedSlice(_allocator) catch "";
}
pub fn _dt_days_between(a: _DateTime, b: _DateTime) i64    { return @divFloor(b.epoch_ms - a.epoch_ms, 86400000); }
pub fn _dt_seconds_between(a: _DateTime, b: _DateTime) i64 { return @divFloor(b.epoch_ms - a.epoch_ms, 1000); }
pub fn _dt_in_calendar(dt: _DateTime, cal: []const u8) _CalendarView {
    _ = cal; // only Gregorian implemented; future: dispatch on cal
    const g  = _dt_to_gregorian(_dt_local_ms(dt));
    const _lm2 = [_][]const u8{"","January","February","March","April","May","June","July","August","September","October","November","December"};
    return .{
        .year = g.year, .month = g.month, .day = g.day,
        .weekday   = _dt_weekday(dt),
        .monthName = _lm2[@intCast(g.month)],
        .era       = "",
    };
}
pub const Calendar = struct {
    pub const Gregorian = "gregorian";
    pub const Hebrew    = "hebrew";
    pub const Islamic   = "islamic";
    pub const Persian   = "persian";
    pub const Julian    = "julian";
};

// ── IANA Timezone support ─────────────────────────────────────────────────────
// Common IANA zones: UTC offset in minutes (std/dst) and DST rule index.
// DST rules: 0=none, 1=US (2nd Sun Mar → 1st Sun Nov), 2=EU (last Sun Mar → last Sun Oct),
//            3=AU East (1st Sun Oct → 1st Sun Apr), 4=NZ (last Sun Sep → 1st Sun Apr),
//            5=Egypt (since 2023: last Fri Apr → last Thu Oct), 6=Chile (since 2019: Sun>=2 Sep
//            04:00Z → Sun>=2 Apr 03:00Z).
// GH-173: a row can CHANGE once. From `since` (UTC epoch ms) on, std/dst/rule apply; before it,
// prev_std/prev_dst/prev_rule do. A row with no change keeps `since` at its minimum. Every
// value is the tz database's (tzdata 2026f, read transition by transition).
// Dead-stripped by the linker when DateTime.inZone() is never called — zero size if unused.
// BUG-711: a name outside this table is NIL (`inZone` returns `DateTime?`), never UTC; a
// literal one is refused at `-c` (TypeChecker's ianaZones, kept equal by surface_inventory).
pub const _TzEntry = struct {
    name: []const u8,
    std: i16,
    dst: i16,
    rule: u8,
    since: i64 = std.math.minInt(i64),
    prev_std: i16 = 0,
    prev_dst: i16 = 0,
    prev_rule: u8 = 0,
};
pub const _tz_table = [_]_TzEntry{
    .{ .name = "UTC",                         .std = 0,    .dst = 0,    .rule = 0 },
    .{ .name = "Etc/UTC",                     .std = 0,    .dst = 0,    .rule = 0 },
    .{ .name = "Etc/GMT",                     .std = 0,    .dst = 0,    .rule = 0 },
    .{ .name = "America/New_York",            .std = -300, .dst = -240, .rule = 1 },
    .{ .name = "America/Detroit",             .std = -300, .dst = -240, .rule = 1 },
    .{ .name = "America/Indiana/Indianapolis",.std = -300, .dst = -240, .rule = 1 },
    .{ .name = "America/Kentucky/Louisville", .std = -300, .dst = -240, .rule = 1 },
    .{ .name = "America/Toronto",             .std = -300, .dst = -240, .rule = 1 },
    .{ .name = "America/Chicago",             .std = -360, .dst = -300, .rule = 1 },
    // Manitoba kept the DST it began on 2026-03-08 (08:00Z).
    .{ .name = "America/Winnipeg",            .std = -300, .dst = -300, .rule = 0,
       .since = 1772956800000, .prev_std = -360, .prev_dst = -300, .prev_rule = 1 },
    .{ .name = "America/Mexico_City",         .std = -360, .dst = -360, .rule = 0 },
    .{ .name = "America/Denver",              .std = -420, .dst = -360, .rule = 1 },
    .{ .name = "America/Phoenix",             .std = -420, .dst = -420, .rule = 0 },
    .{ .name = "America/Los_Angeles",         .std = -480, .dst = -420, .rule = 1 },
    // British Columbia kept the DST it began on 2026-03-08 (10:00Z).
    .{ .name = "America/Vancouver",           .std = -420, .dst = -420, .rule = 0,
       .since = 1772964000000, .prev_std = -480, .prev_dst = -420, .prev_rule = 1 },
    .{ .name = "America/Anchorage",           .std = -540, .dst = -480, .rule = 1 },
    .{ .name = "America/Adak",               .std = -600, .dst = -540, .rule = 1 },
    .{ .name = "Pacific/Honolulu",            .std = -600, .dst = -600, .rule = 0 },
    .{ .name = "America/Bogota",              .std = -300, .dst = -300, .rule = 0 },
    .{ .name = "America/Lima",                .std = -300, .dst = -300, .rule = 0 },
    .{ .name = "America/Sao_Paulo",           .std = -180, .dst = -180, .rule = 0 },
    .{ .name = "America/Argentina/Buenos_Aires",.std = -180, .dst = -180, .rule = 0 },
    // Chile: -04:00 with summer time since 2019; the row answered -03:00 all year before.
    .{ .name = "America/Santiago",            .std = -240, .dst = -180, .rule = 6,
       .since = 1546300800000, .prev_std = -180, .prev_dst = -180, .prev_rule = 0 },
    .{ .name = "Europe/London",               .std = 0,    .dst = 60,   .rule = 2 },
    .{ .name = "Europe/Dublin",               .std = 0,    .dst = 60,   .rule = 2 },
    .{ .name = "Europe/Lisbon",               .std = 0,    .dst = 60,   .rule = 2 },
    .{ .name = "Europe/Paris",                .std = 60,   .dst = 120,  .rule = 2 },
    .{ .name = "Europe/Berlin",               .std = 60,   .dst = 120,  .rule = 2 },
    .{ .name = "Europe/Amsterdam",            .std = 60,   .dst = 120,  .rule = 2 },
    .{ .name = "Europe/Rome",                 .std = 60,   .dst = 120,  .rule = 2 },
    .{ .name = "Europe/Madrid",               .std = 60,   .dst = 120,  .rule = 2 },
    .{ .name = "Europe/Brussels",             .std = 60,   .dst = 120,  .rule = 2 },
    .{ .name = "Europe/Vienna",               .std = 60,   .dst = 120,  .rule = 2 },
    .{ .name = "Europe/Warsaw",               .std = 60,   .dst = 120,  .rule = 2 },
    .{ .name = "Europe/Prague",               .std = 60,   .dst = 120,  .rule = 2 },
    .{ .name = "Europe/Stockholm",            .std = 60,   .dst = 120,  .rule = 2 },
    .{ .name = "Europe/Oslo",                 .std = 60,   .dst = 120,  .rule = 2 },
    .{ .name = "Europe/Copenhagen",           .std = 60,   .dst = 120,  .rule = 2 },
    .{ .name = "Europe/Zurich",               .std = 60,   .dst = 120,  .rule = 2 },
    .{ .name = "Europe/Athens",               .std = 120,  .dst = 180,  .rule = 2 },
    .{ .name = "Europe/Helsinki",             .std = 120,  .dst = 180,  .rule = 2 },
    .{ .name = "Europe/Bucharest",            .std = 120,  .dst = 180,  .rule = 2 },
    .{ .name = "Europe/Kyiv",                 .std = 120,  .dst = 180,  .rule = 2 },
    .{ .name = "Europe/Istanbul",             .std = 180,  .dst = 180,  .rule = 0 },
    .{ .name = "Europe/Moscow",               .std = 180,  .dst = 180,  .rule = 0 },
    .{ .name = "Europe/Minsk",                .std = 180,  .dst = 180,  .rule = 0 },
    .{ .name = "Asia/Dubai",                  .std = 240,  .dst = 240,  .rule = 0 },
    .{ .name = "Asia/Tehran",                 .std = 210,  .dst = 210,  .rule = 0 },
    .{ .name = "Asia/Kabul",                  .std = 270,  .dst = 270,  .rule = 0 },
    .{ .name = "Asia/Karachi",                .std = 300,  .dst = 300,  .rule = 0 },
    .{ .name = "Asia/Kolkata",                .std = 330,  .dst = 330,  .rule = 0 },
    .{ .name = "Asia/Colombo",                .std = 330,  .dst = 330,  .rule = 0 },
    .{ .name = "Asia/Kathmandu",              .std = 345,  .dst = 345,  .rule = 0 },
    .{ .name = "Asia/Dhaka",                  .std = 360,  .dst = 360,  .rule = 0 },
    // Kazakhstan moved to +05:00 on 2024-02-29 (18:00Z).
    .{ .name = "Asia/Almaty",                 .std = 300,  .dst = 300,  .rule = 0,
       .since = 1709229600000, .prev_std = 360, .prev_dst = 360, .prev_rule = 0 },
    .{ .name = "Asia/Yangon",                 .std = 390,  .dst = 390,  .rule = 0 },
    .{ .name = "Asia/Bangkok",                .std = 420,  .dst = 420,  .rule = 0 },
    .{ .name = "Asia/Ho_Chi_Minh",            .std = 420,  .dst = 420,  .rule = 0 },
    .{ .name = "Asia/Jakarta",                .std = 420,  .dst = 420,  .rule = 0 },
    .{ .name = "Asia/Shanghai",               .std = 480,  .dst = 480,  .rule = 0 },
    .{ .name = "Asia/Hong_Kong",              .std = 480,  .dst = 480,  .rule = 0 },
    .{ .name = "Asia/Singapore",              .std = 480,  .dst = 480,  .rule = 0 },
    .{ .name = "Asia/Taipei",                 .std = 480,  .dst = 480,  .rule = 0 },
    .{ .name = "Asia/Kuala_Lumpur",           .std = 480,  .dst = 480,  .rule = 0 },
    .{ .name = "Asia/Seoul",                  .std = 540,  .dst = 540,  .rule = 0 },
    .{ .name = "Asia/Tokyo",                  .std = 540,  .dst = 540,  .rule = 0 },
    .{ .name = "Australia/Darwin",            .std = 570,  .dst = 570,  .rule = 0 },
    .{ .name = "Australia/Adelaide",          .std = 570,  .dst = 630,  .rule = 3 },
    .{ .name = "Australia/Perth",             .std = 480,  .dst = 480,  .rule = 0 },
    .{ .name = "Australia/Brisbane",          .std = 600,  .dst = 600,  .rule = 0 },
    .{ .name = "Australia/Sydney",            .std = 600,  .dst = 660,  .rule = 3 },
    .{ .name = "Australia/Melbourne",         .std = 600,  .dst = 660,  .rule = 3 },
    .{ .name = "Australia/Hobart",            .std = 600,  .dst = 660,  .rule = 3 },
    .{ .name = "Pacific/Auckland",            .std = 720,  .dst = 780,  .rule = 4 },
    .{ .name = "Pacific/Fiji",                .std = 720,  .dst = 720,  .rule = 0 },
    .{ .name = "Pacific/Guam",                .std = 600,  .dst = 600,  .rule = 0 },
    .{ .name = "Africa/Cairo",                .std = 120,  .dst = 180,  .rule = 5 },
    .{ .name = "Africa/Nairobi",              .std = 180,  .dst = 180,  .rule = 0 },
    .{ .name = "Africa/Johannesburg",         .std = 120,  .dst = 120,  .rule = 0 },
    .{ .name = "Africa/Lagos",                .std = 60,   .dst = 60,   .rule = 0 },
    .{ .name = "Atlantic/Azores",             .std = -60,  .dst = 0,    .rule = 2 },
    .{ .name = "Atlantic/Cape_Verde",         .std = -60,  .dst = -60,  .rule = 0 },
};

// First Sunday on or after epoch_days D (Sundays: epoch_days % 7 == 3).
pub fn _tz_first_sun_on_or_after(d: i64) i64 {
    return d + @mod(3 - d, 7);
}

// Last Sunday on or before epoch_days D.
pub fn _tz_last_sun_on_or_before(d: i64) i64 {
    return d - @mod(d - 3, 7);
}

pub fn _tz_us_dst_active(epoch_ms: i64, std_min: i16) bool {
    // US DST (since 2007): 2nd Sunday March 02:00 LST → 1st Sunday November 02:00 LDT
    const g = _dt_to_gregorian(epoch_ms);
    if (g.year < 2007) return false;
    const std_ms: i64 = @as(i64, std_min) * 60000;
    const dst_ms: i64 = std_ms + 3600000;

    const mar1 = @divFloor(_dt_from_gregorian(g.year, 3, 1, 0, 0, 0).epoch_ms, 86400000);
    const sun1_mar = _tz_first_sun_on_or_after(mar1);
    const sun2_mar = sun1_mar + 7;
    // 02:00 local standard → UTC: subtract std offset (std_ms is negative for West)
    const dst_start = sun2_mar * 86400000 + 7200000 - std_ms;

    const nov1 = @divFloor(_dt_from_gregorian(g.year, 11, 1, 0, 0, 0).epoch_ms, 86400000);
    const sun1_nov = _tz_first_sun_on_or_after(nov1);
    // 02:00 local DST → UTC: subtract dst offset
    const dst_end = sun1_nov * 86400000 + 7200000 - dst_ms;

    return epoch_ms >= dst_start and epoch_ms < dst_end;
}

pub fn _tz_eu_dst_active(epoch_ms: i64) bool {
    // EU DST: last Sunday March 01:00 UTC → last Sunday October 01:00 UTC
    const g = _dt_to_gregorian(epoch_ms);

    const mar31 = @divFloor(_dt_from_gregorian(g.year, 3, 31, 0, 0, 0).epoch_ms, 86400000);
    const last_sun_mar = _tz_last_sun_on_or_before(mar31);
    const dst_start = last_sun_mar * 86400000 + 3600000; // 01:00 UTC

    const oct31 = @divFloor(_dt_from_gregorian(g.year, 10, 31, 0, 0, 0).epoch_ms, 86400000);
    const last_sun_oct = _tz_last_sun_on_or_before(oct31);
    const dst_end = last_sun_oct * 86400000 + 3600000; // 01:00 UTC

    return epoch_ms >= dst_start and epoch_ms < dst_end;
}

pub fn _tz_au_east_dst_active(epoch_ms: i64, std_min: i16) bool {
    // AU Eastern DST: 1st Sunday October 02:00 LST → 1st Sunday April 03:00 LDT
    const std_ms: i64 = @as(i64, std_min) * 60000;
    // GH-173: the month in local standard time, not UTC's (on 30 September UTC it is
    // already 1 October in Sydney when summer time begins).
    const g = _dt_to_gregorian(epoch_ms + std_ms);
    const dst_ms: i64 = std_ms + 3600000;

    // May–September: always standard time
    if (g.month >= 5 and g.month <= 9) return false;

    if (g.month >= 10) {
        const oct1 = @divFloor(_dt_from_gregorian(g.year, 10, 1, 0, 0, 0).epoch_ms, 86400000);
        const sun1_oct = _tz_first_sun_on_or_after(oct1);
        const dst_start = sun1_oct * 86400000 + 7200000 - std_ms;
        return epoch_ms >= dst_start;
    } else {
        // January–April: DST started last October; check if before 1st Sunday April 03:00 LDT
        const apr1 = @divFloor(_dt_from_gregorian(g.year, 4, 1, 0, 0, 0).epoch_ms, 86400000);
        const sun1_apr = _tz_first_sun_on_or_after(apr1);
        const dst_end = sun1_apr * 86400000 + 10800000 - dst_ms; // 03:00 LDT → UTC
        return epoch_ms < dst_end;
    }
}

pub fn _tz_nz_dst_active(epoch_ms: i64, std_min: i16) bool {
    // NZ DST: last Sunday September 02:00 NZST → 1st Sunday April 03:00 NZDT
    const std_ms: i64 = @as(i64, std_min) * 60000;
    // GH-173: the month in local standard time, not UTC's (on 30 September UTC it is
    // already 1 October in Sydney when summer time begins).
    const g = _dt_to_gregorian(epoch_ms + std_ms);
    const dst_ms: i64 = std_ms + 3600000;

    // May–August: always standard time
    if (g.month >= 5 and g.month <= 8) return false;

    if (g.month >= 9) {
        const sep30 = @divFloor(_dt_from_gregorian(g.year, 9, 30, 0, 0, 0).epoch_ms, 86400000);
        const last_sun_sep = _tz_last_sun_on_or_before(sep30);
        const dst_start = last_sun_sep * 86400000 + 7200000 - std_ms;
        return epoch_ms >= dst_start;
    } else {
        const apr1 = @divFloor(_dt_from_gregorian(g.year, 4, 1, 0, 0, 0).epoch_ms, 86400000);
        const sun1_apr = _tz_first_sun_on_or_after(apr1);
        const dst_end = sun1_apr * 86400000 + 10800000 - dst_ms;
        return epoch_ms < dst_end;
    }
}

// GH-173: Egypt, since 2023 (tzdata `Rule Egypt 2023 max`): summer time from the last Friday
// of April 00:00 EET to the last Thursday of October 24:00 EEST, i.e. Thursday 22:00Z to
// Thursday 21:00Z. Before 2023 it answers standard time, as the row always did.
pub fn _tz_egypt_dst_active(epoch_ms: i64) bool {
    const g = _dt_to_gregorian(epoch_ms + 7200000);
    if (g.year < 2023) return false;
    const apr30 = @divFloor(_dt_from_gregorian(g.year, 4, 30, 0, 0, 0).epoch_ms, 86400000);
    const last_fri_apr = apr30 - @mod(apr30 - 1, 7); // Fridays: epoch_days % 7 == 1
    const dst_start = last_fri_apr * 86400000 - 7200000; // 00:00 EET
    const oct31 = @divFloor(_dt_from_gregorian(g.year, 10, 31, 0, 0, 0).epoch_ms, 86400000);
    const last_thu_oct = oct31 - @mod(oct31 - 0, 7); // Thursdays: epoch_days % 7 == 0
    const dst_end = (last_thu_oct + 1) * 86400000 - 10800000; // 24:00 EEST
    return epoch_ms >= dst_start and epoch_ms < dst_end;
}

// GH-173: Chile, since 2019 (tzdata `Rule Chile`): -03:00 from the first Sunday on or after
// 2 September at 04:00Z (the 9th in 2022) to the first Sunday on or after 2 April at 03:00Z.
// The row's `since` keeps the years before 2019 as they were.
pub fn _tz_chile_dst_active(epoch_ms: i64) bool {
    const g = _dt_to_gregorian(epoch_ms - 14400000);
    const apr2 = @divFloor(_dt_from_gregorian(g.year, 4, 2, 0, 0, 0).epoch_ms, 86400000);
    const dst_end = _tz_first_sun_on_or_after(apr2) * 86400000 + 10800000;
    const sep_first: i64 = if (g.year == 2022) 9 else 2;
    const sep = @divFloor(_dt_from_gregorian(g.year, 9, sep_first, 0, 0, 0).epoch_ms, 86400000);
    const dst_start = _tz_first_sun_on_or_after(sep) * 86400000 + 14400000;
    return epoch_ms < dst_end or epoch_ms >= dst_start;
}

pub fn _dt_in_zone(dt: _DateTime, zone: []const u8) ?_DateTime {
    for (&_tz_table) |*entry| {
        if (std.mem.eql(u8, entry.name, zone)) {
            // GH-107: the instant stays; the value carries the zone's offset at that instant.
            // GH-173: before the row's change, its previous state applies.
            const before = dt.epoch_ms < entry.since;
            const z_std = if (before) entry.prev_std else entry.std;
            const z_dst = if (before) entry.prev_dst else entry.dst;
            const z_rule = if (before) entry.prev_rule else entry.rule;
            if (z_std == z_dst or z_rule == 0) {
                return .{ .epoch_ms = dt.epoch_ms, .offsetMinutes = z_std };
            }
            const in_dst = switch (z_rule) {
                1 => _tz_us_dst_active(dt.epoch_ms, z_std),
                2 => _tz_eu_dst_active(dt.epoch_ms),
                3 => _tz_au_east_dst_active(dt.epoch_ms, z_std),
                4 => _tz_nz_dst_active(dt.epoch_ms, z_std),
                5 => _tz_egypt_dst_active(dt.epoch_ms),
                6 => _tz_chile_dst_active(dt.epoch_ms),
                else => false,
            };
            return .{ .epoch_ms = dt.epoch_ms, .offsetMinutes = if (in_dst) z_dst else z_std };
        }
    }
    return null; // BUG-711: an unknown zone has no answer; UTC would be a fabricated one
}

// BUG-711: DateTime.local() -- now, shifted by the machine's own UTC offset. The offset is
// the OS's answer: GetTimeZoneInformation on Windows, libc's localtime_r elsewhere (which
// reads TZ and the zone database, and answers UTC where the system has no zone configured).
// A program calling it links libc and takes the LLVM path (CodeGen's _emitted_libc).
pub fn _dt_local() _DateTime {
    const now = _dt_now();
    return .{ .epoch_ms = now.epoch_ms, .offsetMinutes = @divTrunc(_dt_local_offset_ms(now.epoch_ms), 60000) };
}

/// `File.exists`. GH-67: std's Windows `access()` treats a name NT refuses as malformed
/// (OBJECT_NAME_INVALID, OBJECT_PATH_SYNTAX_BAD, INVALID_PARAMETER) as a programmer bug, and a
/// Debug build -- the default for `zebra run`, and the compiler itself -- PANICS on it. A
/// program's path is data (an argument, a line of a file), so on Windows the query std makes is
/// made here, and any status but success is `false`: a name that cannot be spelled names no
/// file. It asks for ATTRIBUTES rather than opening a handle, as std does, so a directory and a
/// file another process holds open are still found. Elsewhere std's `access()` answers.
///
/// GH-171: THE EMPTY PATH NAMES NOTHING, here and in every query and delete below. NT resolves
/// an empty name against the working directory's handle, so on Windows "" WAS the working
/// directory: it existed, it had a time, and `Dir.deleteAll("")` deleted everything in it. The
/// rule is written in each function rather than left to what the system answers.
/// Pinned by tools/empty_path_check.sh.
pub fn _zbr_file_exists(path: []const u8) bool {
    if (path.len == 0) return false;
    if (comptime builtin.target.os.tag == .windows) {
        if (std.mem.eql(u8, path, ".") or std.mem.eql(u8, path, "..")) return true;
        return _zbr_win_attr(path) == .found;
    } else {
        std.Io.Dir.cwd().access(_io, path, .{}) catch return false;
        return true;
    }
}

/// File.isDir and Dir.exists.
pub fn _zbr_dir_exists(path: []const u8) bool {
    if (path.len == 0) return false; // GH-171
    var d = std.Io.Dir.cwd().openDir(_io, path, .{}) catch return false;
    d.close(_io);
    return true;
}
/// File.isFile.
pub fn _zbr_file_is_file(path: []const u8) bool {
    if (path.len == 0) return false; // GH-171
    const st = std.Io.Dir.cwd().statFile(_io, path, .{}) catch return false;
    return st.kind == .file;
}
/// File.size: -1 when there is nothing there.
pub fn _zbr_file_size(path: []const u8) i64 {
    if (path.len == 0) return -1; // GH-171
    const st = std.Io.Dir.cwd().statFile(_io, path, .{}) catch return -1;
    return @intCast(st.size);
}
/// File.modtime: milliseconds since the epoch, nil when there is nothing there.
pub fn _zbr_file_modtime(path: []const u8) ?i64 {
    if (path.len == 0) return null; // GH-171
    const st = std.Io.Dir.cwd().statFile(_io, path, .{}) catch return null;
    return st.mtime.toMilliseconds();
}

/// GH-172: the three listings. A directory that cannot be opened -- the empty path included
/// (GH-171) -- stops the program naming the call, the path and the reason, as File.delete
/// does; so does an error partway through, which used to end the loop early and hand back a
/// short list that looked complete. A program that expects the directory may be missing asks
/// `Dir.exists(path)` first. The V route stops in the same words (`there is no such directory`).
pub fn _zbr_list_reason(e: anyerror) []const u8 {
    return switch (e) {
        error.FileNotFound => "there is no such directory",
        error.NotDir => "it is not a directory",
        error.AccessDenied, error.PermissionDenied => "access is denied",
        else => @errorName(e),
    };
}
pub fn _zbr_list_open(call: []const u8, path: []const u8) std.Io.Dir {
    if (path.len == 0 or _zbr_win_attr(path) == .malformed)
        std.debug.panic("{s} failed on '{s}': there is no such directory", .{ call, path });
    return std.Io.Dir.cwd().openDir(_io, path, .{ .iterate = true }) catch |e|
        std.debug.panic("{s} failed on '{s}': {s}", .{ call, path, _zbr_list_reason(e) });
}
/// Dir.list and File.listDir: the names in `path`, in the order the system gives them.
pub fn _zbr_dir_list(call: []const u8, path: []const u8) _ZbrList([]const u8) {
    var d = _zbr_list_open(call, path);
    defer d.close(_io);
    var out = _zbr_new(_ZbrList([]const u8));
    var it = d.iterate();
    while (it.next(_io) catch |e| std.debug.panic("{s} failed on '{s}': {s}", .{ call, path, _zbr_list_reason(e) })) |entry| {
        out.append(_allocator, _allocator.dupe(u8, entry.name) catch @panic("OOM")) catch @panic("OOM");
    }
    return out;
}
/// Dir.walk: every file under `root`, as `root/rel/path` with forward slashes.
pub fn _zbr_dir_walk(root: []const u8) _ZbrList([]const u8) {
    var d = _zbr_list_open("Dir.walk", root);
    defer d.close(_io);
    var walker = d.walk(_allocator) catch @panic("OOM");
    defer walker.deinit();
    var out = _zbr_new(_ZbrList([]const u8));
    while (walker.next(_io) catch |e| std.debug.panic("Dir.walk failed under '{s}': {s}", .{ root, _zbr_list_reason(e) })) |entry| {
        if (entry.kind != .file) continue;
        const raw = std.fmt.allocPrint(_allocator, "{s}/{s}", .{ root, entry.path }) catch @panic("OOM");
        for (raw) |*c| if (c.* == '\\') { c.* = '/'; };
        out.append(_allocator, raw) catch @panic("OOM");
    }
    return out;
}

/// What NT says about `path`, asked the way std's Windows `access()` asks (attributes, no
/// handle), so the answer comes back as a status rather than std's programmer-bug panic.
/// `.malformed` is a name NT refuses to parse (OBJECT_NAME_INVALID, OBJECT_PATH_SYNTAX_BAD,
/// INVALID_PARAMETER): such a name cannot exist. `.other` covers absent, denied, and a path std
/// cannot even convert (too long, ...), which std's own calls report as an error, not a panic.
/// Off Windows every name is legal and the answer is always `.other`.
pub const _ZbrWinAttr = enum { found, malformed, other };
pub fn _zbr_win_attr(path: []const u8) _ZbrWinAttr {
    if (comptime builtin.target.os.tag == .windows) {
        const W = std.os.windows;
        const cwd = std.Io.Dir.cwd();
        const pw = std.Io.Threaded.sliceToPrefixedFileW(cwd.handle, path, .{}) catch return .other;
        var name = pw.string();
        const attr: W.OBJECT.ATTRIBUTES = .{
            .RootDirectory = if (std.fs.path.isAbsoluteWindowsWtf16(pw.span())) null else cwd.handle,
            .ObjectName = &name,
        };
        var info: W.FILE.BASIC_INFORMATION = undefined;
        return switch (W.ntdll.NtQueryAttributesFile(&attr, &info)) {
            .SUCCESS => .found,
            .OBJECT_NAME_INVALID, .OBJECT_PATH_SYNTAX_BAD, .INVALID_PARAMETER => .malformed,
            else => .other,
        };
    } else {
        return .other;
    }
}

/// GH-68: the five deletes. std's Windows delete (`dirDeleteWindows`) maps the same three
/// malformed-name statuses to a programmer-bug panic in Debug and `error.Unexpected` in release,
/// so a name NT cannot parse is answered here first: it names nothing, so it is ABSENT -- a
/// no-op for the deletes that tolerate "not found", `true` for the two `try` forms (whose
/// contract is "absent afterwards"). Every other outcome is std's, unchanged.
pub fn _zbr_file_delete(path: []const u8) void {
    if (path.len == 0) return; // GH-171
    if (_zbr_win_attr(path) == .malformed) return;
    // BUG-307/308: already-gone is fine; any other failure names the file and the error.
    std.Io.Dir.cwd().deleteFile(_io, path) catch |e| {
        if (e != error.FileNotFound) std.debug.panic("File.delete failed on '{s}': {s}", .{ path, @errorName(e) });
    };
}
/// BUG-308: TRUE iff the file is absent afterwards (already-gone counts), never panics.
pub fn _zbr_file_try_delete(path: []const u8) bool {
    if (path.len == 0) return true; // GH-171
    if (_zbr_win_attr(path) == .malformed) return true;
    std.Io.Dir.cwd().deleteFile(_io, path) catch |e| return e == error.FileNotFound;
    return true;
}
pub fn _zbr_dir_delete(path: []const u8) void {
    if (path.len == 0) return; // GH-171
    if (_zbr_win_attr(path) == .malformed) return;
    std.Io.Dir.cwd().deleteDir(_io, path) catch |e| {
        if (e != error.FileNotFound) @panic("Dir.delete error");
    };
}
pub fn _zbr_dir_delete_all(path: []const u8) void {
    if (path.len == 0) return; // GH-171: this one emptied the working directory
    if (_zbr_win_attr(path) == .malformed) return;
    std.Io.Dir.cwd().deleteTree(_io, path) catch @panic("Dir.deleteAll error");
}
/// BUG-513: TRUE iff NOTHING is left at `path` afterwards, never panics -- on Windows a
/// just-executed binary inside it can stay locked a moment, and a caller can wait and retry.
/// GH-69: "left" is asked of the PATH, not of a directory. This used to answer by opening a
/// directory there, which fails for a file, so a file the system would not remove (held open
/// without delete sharing, in a read-only directory) answered TRUE while it was still there.
/// Pinned by tools/try_delete_held_check.sh, which makes such a file.
pub fn _zbr_dir_try_delete_all(path: []const u8) bool {
    if (path.len == 0) return true; // GH-171: and so did this one
    if (_zbr_win_attr(path) == .malformed) return true;
    std.Io.Dir.cwd().deleteTree(_io, path) catch {};
    return !_zbr_path_left(path);
}
/// GH-69: is ANYTHING at `path` -- a file, a directory or a link, the link itself, not its
/// target? On Windows NT is asked for attributes, as `_zbr_file_exists` asks (no handle, so a
/// file another process holds open is still seen, and a malformed name is no panic); elsewhere
/// `faccessat` with AT_SYMLINK_NOFOLLOW, so a dangling link counts as left.
pub fn _zbr_path_left(path: []const u8) bool {
    if (comptime builtin.target.os.tag == .windows) {
        return _zbr_win_attr(path) == .found;
    } else {
        std.Io.Dir.cwd().access(_io, path, .{ .follow_symlinks = false }) catch |e| return e != error.FileNotFound;
        return true;
    }
}

pub fn _dt_local_offset_ms(epoch_ms: i64) i64 {
    if (comptime builtin.os.tag == .windows) {
        const SYSTEMTIME = extern struct { y: u16, mo: u16, dow: u16, d: u16, h: u16, mi: u16, s: u16, ms: u16 };
        const TZI = extern struct {
            Bias: i32,
            StandardName: [32]u16,
            StandardDate: SYSTEMTIME,
            StandardBias: i32,
            DaylightName: [32]u16,
            DaylightDate: SYSTEMTIME,
            DaylightBias: i32,
        };
        const K = struct {
            extern "kernel32" fn GetTimeZoneInformation(tzi: *TZI) callconv(.winapi) u32;
        };
        // The CURRENT bias, which is the one in force at `epoch_ms` because local() passes now.
        var tzi: TZI = undefined;
        const id = K.GetTimeZoneInformation(&tzi);
        if (id == 0xFFFFFFFF) @panic("DateTime.local(): the machine's time zone could not be read (GetTimeZoneInformation failed)");
        var bias: i64 = tzi.Bias;
        if (id == 2) bias += tzi.DaylightBias else if (id == 1) bias += tzi.StandardBias;
        return -bias * 60000;
    } else if (comptime builtin.link_libc) {
        const Tm = extern struct {
            tm_sec: c_int, tm_min: c_int, tm_hour: c_int, tm_mday: c_int, tm_mon: c_int,
            tm_year: c_int, tm_wday: c_int, tm_yday: c_int, tm_isdst: c_int,
            tm_gmtoff: c_long, tm_zone: ?[*:0]const u8,
        };
        const C = struct {
            extern "c" fn localtime_r(t: *const std.c.time_t, out: *Tm) ?*Tm;
            extern "c" fn tzset() void;
        };
        C.tzset();
        const t: std.c.time_t = @intCast(@divFloor(epoch_ms, 1000));
        var tm: Tm = undefined;
        if (C.localtime_r(&t, &tm) == null) @panic("DateTime.local(): localtime_r could not convert the current time");
        return @as(i64, tm.tm_gmtoff) * 1000;
    } else {
        // Not a @compileError: cross-sema references every runtime declaration on a no-libc
        // target. A program that calls local() always links libc (emittedNeedsLibc), so only a
        // host that built the runtime by hand without -lc reaches this.
        @panic("DateTime.local() reads the machine's zone through libc (localtime_r), and this program was built without it: link libc (-lc)");
    }
}
// BUG-751 (Sean, 2026-11-15; rules agreed with Fable 2026-11-16, docs in BUGS_FIXED): a
// JsonValue is a SHARED HANDLE -- a pointer to a node. Assignment and parameters share it;
// `get`, `tryObj`, `v[k]?` and the elements of `tryList` are handles INTO the parent (the List
// itself is new); put/append of a JsonValue store a SNAPSHOT (BUG-722). Children are pointers,
// so a handle survives its parent growing. Replacing a key SWAPS the node: a handle to the old
// child keeps it, detached, the root of a tree of its own (its `parent` goes nil). Depth (the
// 256 levels Json.parse holds to) counts from the ROOT through `parent`, so a store through a
// handle deep in a tree cannot get past it. A replaced node is never freed: a handle may still
// hold it. As text a node is its JSON (BUG-754): `toString` makes `print`, `"${j}"` and a
// printed List say what `stringify()` says.
// The payload keeps std.json.Value's tag names and scalar spellings, so parsing and writing
// follow std.json exactly (Value.parseFromNumberSlice, Value.jsonStringify's calls).
pub const _ZbrJsonData = union(enum) {
    null,
    bool: bool,
    integer: i64,
    float: f64,
    number_string: []const u8,
    string: []const u8,
    array: std.ArrayList(*_ZbrJsonNode),
    object: std.array_hash_map.String(*_ZbrJsonNode),
};
pub const _ZbrJsonNode = struct {
    data: _ZbrJsonData,
    /// The container this node is stored in; nil for a root (made, parsed, or detached).
    parent: ?*_ZbrJsonNode = null,
    /// True when a container's storage came from `_json_alloc()` and may grow there. A parsed
    /// container's storage is the parse arena's (BUG-556): growing it with another allocator
    /// freed arena memory (BUG-722), so a full one is copied into `_json_alloc()` instead.
    own: bool = false,
    pub fn toString(self: *_ZbrJsonNode) []const u8 {
        return _json_stringify(self);
    }
};
pub const JsonValue = *_ZbrJsonNode;
/// The deepest JSON document `Json.parse` accepts (BUG-734): the depth `std.json.Stringify`
/// can write back -- its nesting stack is 256 levels and ASSERTS past that in Debug and
/// ReleaseSafe -- so a parsed value can always be stringified. Each `[` or `{` outside a
/// string opens a level; a top-level scalar is level 0. The V route counts the same way.
pub const _json_max_depth: usize = 256;
// GH-112: the parser holds the limit itself (`_json_parse_node`'s `depth`), refusing the
// 257th `[` or `{` as it reaches it. It used to scan the whole text first, which cost
// json-serde 9-16% in 0.9.1; a bracket inside a string is not a token, so it never counts.
// BUG-722: what the BUILDER stores lives in `_zbr_scoped_backing()` -- an allocator that frees
// and outlives every `allocate` block (the host's under --library-mode) -- so a value put
// inside a block survives it, as a JsonValue always has.
fn _json_alloc() std.mem.Allocator {
    return _zbr_scoped_backing();
}
fn _json_new(a: std.mem.Allocator, d: _ZbrJsonData, own: bool) *_ZbrJsonNode {
    const n = a.create(_ZbrJsonNode) catch @panic("OOM");
    n.* = .{ .data = d, .own = own };
    return n;
}
// Json.parse: std.json's Scanner, built straight into nodes -- the same grammar, number rule
// (Value.parseFromNumberSlice), allocated strings and duplicate-key refusal as
// `parseFromSliceLeaky(std.json.Value, ...)`, which this replaced, without building std's tree
// first and copying it. BUG-556: built in `_allocator` -- the program arena, or the enclosing
// `allocate` block's -- like every other value (the page allocator committed 13 GB for the
// GameEngine's 13 MB of scenes).
fn _json_parse_node(sc: *std.json.Scanner, a: std.mem.Allocator, sa: std.mem.Allocator, tok: std.json.Token, max: usize, depth: usize) anyerror!*_ZbrJsonNode {
    switch (tok) {
        .string => |s| return _json_new(a, .{ .string = try a.dupe(u8, s) }, false),
        .number => |s| return _json_new(a, switch (std.json.Value.parseFromNumberSlice(s)) {
            .integer => |i| .{ .integer = i },
            .float => |f| .{ .float = f },
            else => .{ .number_string = try a.dupe(u8, s) },
        }, false),
        .null => return _json_new(a, .null, false),
        .true => return _json_new(a, .{ .bool = true }, false),
        .false => return _json_new(a, .{ .bool = false }, false),
        .allocated_string => |s| return _json_new(a, .{ .string = try a.dupe(u8, s) }, false),
        .allocated_number => |s| return _json_new(a, switch (std.json.Value.parseFromNumberSlice(s)) {
            .integer => |i| .{ .integer = i },
            .float => |f| .{ .float = f },
            else => .{ .number_string = try a.dupe(u8, s) },
        }, false),
        .array_begin => {
            if (depth >= _json_max_depth) return error.SyntaxError;
            const n = _json_new(a, .{ .array = .empty }, false);
            // The children are gathered in the scratch arena and stored once, at exact size:
            // grown by appending in `a`, each outgrown buffer stayed in the program arena
            // (other nodes are allocated between the growths, so nothing is reused) -- 23 MB
            // of json-serde's 86.
            var kids: std.ArrayList(*_ZbrJsonNode) = .empty;
            while (true) {
                const t = try sc.nextAllocMax(sa, .alloc_if_needed, max);
                if (t == .array_end) break;
                const c = try _json_parse_node(sc, a, sa, t, max, depth + 1);
                c.parent = n;
                try kids.append(sa, c);
            }
            if (kids.items.len > 0) {
                n.data.array = try .initCapacity(a, kids.items.len);
                n.data.array.appendSliceAssumeCapacity(kids.items);
            }
            return n;
        },
        .object_begin => {
            if (depth >= _json_max_depth) return error.SyntaxError;
            const n = _json_new(a, .{ .object = .empty }, false);
            // As for an array: the members are gathered in the scratch arena and the map is
            // sized once, so no outgrown table is left in the program arena.
            var keys: std.ArrayList([]const u8) = .empty;
            var vals: std.ArrayList(*_ZbrJsonNode) = .empty;
            while (true) {
                switch (try sc.nextAllocMax(sa, .alloc_if_needed, max)) {
                    .object_end => break,
                    .string, .allocated_string => |k| {
                        const key = try a.dupe(u8, k);
                        const c = try _json_parse_node(sc, a, sa, try sc.nextAllocMax(sa, .alloc_if_needed, max), max, depth + 1);
                        c.parent = n;
                        try keys.append(sa, key);
                        try vals.append(sa, c);
                    },
                    else => return error.SyntaxError,
                }
            }
            if (keys.items.len > 0) {
                try n.data.object.ensureTotalCapacity(a, keys.items.len);
                for (keys.items, vals.items) |key, c| {
                    const gop = n.data.object.getOrPutAssumeCapacity(key);
                    if (gop.found_existing) return error.DuplicateField;
                    gop.value_ptr.* = c;
                }
            }
            return n;
        },
        else => return error.SyntaxError,
    }
}
pub fn _json_parse(src: []const u8) ?JsonValue {
    const a = _allocator;
    // The scanner's own state, and a string it has to un-escape, live in a scratch arena
    // freed when the parse ends; the nodes keep exact-size copies in `a`. Reading straight
    // into `a` left a grown-then-copied buffer per string or number that the program arena
    // could not reuse -- 26 MB of 68 in json-serde.
    var scratch = std.heap.ArenaAllocator.init(_zbr_scoped_backing());
    defer scratch.deinit();
    const sa = scratch.allocator();
    var sc = std.json.Scanner.initCompleteInput(sa, src);
    defer sc.deinit();
    const first = sc.nextAllocMax(sa, .alloc_if_needed, src.len) catch return null;
    const n = _json_parse_node(&sc, a, sa, first, src.len, 0) catch return null;
    const end = sc.next() catch return null;
    if (end != .end_of_document) return null;
    return n;
}
// Object key iteration: with _json_get_opt (`get`), what lets a protocol relay COPY
// fields it does not understand, whatever their type.
pub fn _json_keys(v: JsonValue) _ZbrList([]const u8) {
    var _r = _zbr_new(_ZbrList([]const u8));
    switch (v.data) {
        .object => |o| {
            for (o.keys()) |k| _r.append(_allocator, k) catch @panic("OOM");
        },
        else => {},
    }
    return _r;
}
// Value.jsonStringify's calls, node by node, so the text is byte for byte what std.json wrote.
fn _json_write(s: *std.json.Stringify, v: *const _ZbrJsonNode) std.Io.Writer.Error!void {
    switch (v.data) {
        .null => try s.write(null),
        .bool => |b| try s.write(b),
        .integer => |i| try s.write(i),
        .float => |f| try s.write(f),
        .number_string => |ns| try s.print("{s}", .{ns}),
        .string => |str| try s.write(str),
        .array => |arr| {
            try s.beginArray();
            for (arr.items) |c| try _json_write(s, c);
            try s.endArray();
        },
        .object => |o| {
            try s.beginObject();
            var it = o.iterator();
            while (it.next()) |e| {
                try s.objectField(e.key_ptr.*);
                try _json_write(s, e.value_ptr.*);
            }
            try s.endObject();
        },
    }
}
pub fn _json_stringify(v: JsonValue) []const u8 {
    // Its only error is OutOfMemory (BUG-734 replaced a `catch "{}"`: an answer for a
    // failure). The depth assertion inside cannot fire: `_json_parse` refuses past
    // `_json_max_depth`, and put/append refuse a store that would nest deeper (BUG-722/751).
    var aw: std.Io.Writer.Allocating = .init(std.heap.page_allocator);
    var s: std.json.Stringify = .{ .writer = &aw.writer };
    _json_write(&s, v) catch @panic("OOM");
    return aw.toOwnedSlice() catch @panic("OOM");
}
// A put on anything but an object, or an append on anything but an array, did nothing: the
// value was silently not stored (Sean, 2026-11-15: a store that cannot happen is LOUD).
fn _json_put_not_object(v: JsonValue) noreturn {
    std.debug.panic("Json: put on {s} -- put sets a member of an object; an array takes append(v)", .{_json_kind(v)});
}
fn _json_append_not_array(v: JsonValue) noreturn {
    std.debug.panic("Json: append on {s} -- append adds an element to an array; an object takes put(k, v)", .{_json_kind(v)});
}
fn _json_own_str(s: []const u8) []const u8 {
    return _json_alloc().dupe(u8, s) catch @panic("OOM");
}
// Room for one more child. A container the builder owns grows in place; a parsed one is copied
// into `_json_alloc()` first (BUG-722) and owned from then on. The old storage is left to its
// owner. The NODE does not move, so every handle to it stays good.
fn _json_room(n: *_ZbrJsonNode) void {
    switch (n.data) {
        .array => |*arr| {
            if (arr.items.len < arr.capacity) return;
            if (n.own) {
                arr.ensureUnusedCapacity(_json_alloc(), 1) catch @panic("OOM");
                return;
            }
            var r: std.ArrayList(*_ZbrJsonNode) = .empty;
            r.ensureTotalCapacity(_json_alloc(), @max(8, arr.items.len * 2)) catch @panic("OOM");
            r.appendSliceAssumeCapacity(arr.items);
            arr.* = r;
        },
        .object => |*o| {
            if (o.count() < o.capacity()) return;
            if (n.own) {
                o.ensureUnusedCapacity(_json_alloc(), 1) catch @panic("OOM");
                return;
            }
            var m: std.array_hash_map.String(*_ZbrJsonNode) = .empty;
            m.ensureTotalCapacity(_json_alloc(), @max(8, o.count() * 2)) catch @panic("OOM");
            var it = o.iterator();
            while (it.next()) |e| m.putAssumeCapacity(e.key_ptr.*, e.value_ptr.*);
            o.* = m;
        },
        else => unreachable,
    }
    n.own = true;
}
// Rule 9: a key that is already there keeps its PLACE and gets the new node; the old node is
// detached (its `parent` nil), so a handle to it now holds a tree of its own.
fn _json_obj_set(n: *_ZbrJsonNode, key: []const u8, child: *_ZbrJsonNode) void {
    child.parent = n;
    if (n.data.object.getPtr(key)) |slot| {
        slot.*.parent = null;
        slot.* = child;
        return;
    }
    _json_room(n);
    n.data.object.putAssumeCapacity(_json_own_str(key), child);
}
fn _json_arr_push(n: *_ZbrJsonNode, child: *_ZbrJsonNode) void {
    child.parent = n;
    _json_room(n);
    n.data.array.appendAssumeCapacity(child);
}
fn _json_scalar(d: _ZbrJsonData) *_ZbrJsonNode {
    return _json_new(_json_alloc(), d, true);
}
pub fn _json_object() JsonValue { return _json_new(_json_alloc(), .{ .object = .empty }, true); }
pub fn _json_array() JsonValue  { return _json_new(_json_alloc(), .{ .array = .empty }, true); }
pub fn _json_is_null(v: JsonValue) bool   { return v.data == .null; }
pub fn _json_is_object(v: JsonValue) bool  { return v.data == .object; }
pub fn _json_is_array(v: JsonValue) bool   { return v.data == .array; }
// The builders take the handle or a pointer to it. The emit passes `&o` -- the shape from when
// a JsonValue was a value, kept so the compiler one generation back (which emits this
// compiler's own source against the runtime on disk) still type-checks -- and for a parameter
// that is a `*const JsonValue`, which a handle never needed to be writable for.
fn _json_h(v: anytype) JsonValue {
    return if (comptime @TypeOf(v) == JsonValue) v else v.*;
}
pub fn _json_put_str(v: anytype, key: []const u8, val: []const u8) void {
    const n = _json_h(v);
    if (n.data != .object) _json_put_not_object(n);
    _json_obj_set(n, key, _json_scalar(.{ .string = _json_own_str(val) }));
}
pub fn _json_put_int(v: anytype, key: []const u8, val: i64) void {
    const n = _json_h(v);
    if (n.data != .object) _json_put_not_object(n);
    _json_obj_set(n, key, _json_scalar(.{ .integer = val }));
}
pub fn _json_put_float(v: anytype, key: []const u8, val: f64) void {
    const n = _json_h(v);
    if (n.data != .object) _json_put_not_object(n);
    _json_obj_set(n, key, _json_scalar(.{ .float = val }));
}
pub fn _json_put_bool(v: anytype, key: []const u8, val: bool) void {
    const n = _json_h(v);
    if (n.data != .object) _json_put_not_object(n);
    _json_obj_set(n, key, _json_scalar(.{ .bool = val }));
}
pub fn _json_arr_str(v: anytype, val: []const u8) void {
    const n = _json_h(v);
    if (n.data != .array) _json_append_not_array(n);
    _json_arr_push(n, _json_scalar(.{ .string = _json_own_str(val) }));
}
pub fn _json_arr_int(v: anytype, val: i64) void {
    const n = _json_h(v);
    if (n.data != .array) _json_append_not_array(n);
    _json_arr_push(n, _json_scalar(.{ .integer = val }));
}
pub fn _json_arr_float(v: anytype, val: f64) void {
    const n = _json_h(v);
    if (n.data != .array) _json_append_not_array(n);
    _json_arr_push(n, _json_scalar(.{ .float = val }));
}
pub fn _json_arr_bool(v: anytype, val: bool) void {
    const n = _json_h(v);
    if (n.data != .array) _json_append_not_array(n);
    _json_arr_push(n, _json_scalar(.{ .bool = val }));
}
// BUG-722: put(k, v) / append(v) of a JsonValue store a SNAPSHOT (Sean, 2026-11-15): a deep
// copy, strings included, so a later change to the original is not seen and a value parsed
// inside an `allocate` block outlives the block once stored. Depth counts as Json.parse
// does -- an object or array is a level, a scalar none. The receiver's level counts from its
// ROOT (BUG-751 rule 10): a root is level 1, so a value whose own depth is 256 is refused under
// any key, and one level less is refused under a child.
pub const _json_too_deep_msg = "Json: put/append would nest a value deeper than 256 levels, the limit Json.parse holds to -- store a shallower value, or its text with stringify()";
fn _json_depth(v: *const _ZbrJsonNode) usize {
    return switch (v.data) {
        .object => |o| blk: {
            var d: usize = 0;
            for (o.values()) |x| d = @max(d, _json_depth(x));
            break :blk d + 1;
        },
        .array => |a| blk: {
            var d: usize = 0;
            for (a.items) |x| d = @max(d, _json_depth(x));
            break :blk d + 1;
        },
        else => 0,
    };
}
fn _json_level(v: *const _ZbrJsonNode) usize {
    var l: usize = 1;
    var p = v.parent;
    while (p) |q| : (p = q.parent) l += 1;
    return l;
}
// A deep copy into `a`, its strings and keys included. `own` says whether `a` is
// `_json_alloc()` (then the copy may grow in place); the copy's root has no parent.
fn _json_copy_in(a: std.mem.Allocator, v: *const _ZbrJsonNode, own: bool) *_ZbrJsonNode {
    const d: _ZbrJsonData = switch (v.data) {
        .object => |o| blk: {
            var m: std.array_hash_map.String(*_ZbrJsonNode) = .empty;
            m.ensureTotalCapacity(a, @max(8, o.count())) catch @panic("OOM");
            var it = o.iterator();
            while (it.next()) |e| m.putAssumeCapacity(a.dupe(u8, e.key_ptr.*) catch @panic("OOM"), _json_copy_in(a, e.value_ptr.*, own));
            break :blk .{ .object = m };
        },
        .array => |arr| blk: {
            var r: std.ArrayList(*_ZbrJsonNode) = .empty;
            r.ensureTotalCapacity(a, @max(8, arr.items.len)) catch @panic("OOM");
            for (arr.items) |x| r.appendAssumeCapacity(_json_copy_in(a, x, own));
            break :blk .{ .array = r };
        },
        .string => |s| .{ .string = a.dupe(u8, s) catch @panic("OOM") },
        .number_string => |s| .{ .number_string = a.dupe(u8, s) catch @panic("OOM") },
        else => v.data,
    };
    const n = _json_new(a, d, own);
    switch (n.data) {
        .object => |o| for (o.values()) |c| { c.parent = n; },
        .array => |arr| for (arr.items) |c| { c.parent = n; },
        else => {},
    }
    return n;
}
fn _json_copy(v: JsonValue) JsonValue {
    return _json_copy_in(_json_alloc(), v, true);
}
// `x <<- j` (copy out of an `allocate` block): the tree, copied into the parent allocator.
pub fn _json_copy_out(a: std.mem.Allocator, v: JsonValue) JsonValue {
    return _json_copy_in(a, v, false);
}
pub fn _json_put_val(v: anytype, key: []const u8, val: JsonValue) void {
    const n = _json_h(v);
    if (n.data != .object) _json_put_not_object(n);
    if (_json_level(n) + _json_depth(val) > _json_max_depth) @panic(_json_too_deep_msg);
    // the copy is taken BEFORE the put: `val` may be `v` or hold it (o.put("me", o),
    // kid.put("up", root)), and a copy cannot be part of the tree it is stored in
    _json_obj_set(n, key, _json_copy(val));
}
pub fn _json_arr_val(v: anytype, val: JsonValue) void {
    const n = _json_h(v);
    if (n.data != .array) _json_append_not_array(n);
    if (_json_level(n) + _json_depth(val) > _json_max_depth) @panic(_json_too_deep_msg);
    _json_arr_push(n, _json_copy(val));
}
// Json.parseStrict on a @reflectable class: the object has only these keys ...
pub fn _json_only_keys(v: JsonValue, names: []const []const u8) bool {
    if (v.data != .object) return false;
    for (v.data.object.keys()) |k| {
        var known = false;
        for (names) |nm| {
            if (std.mem.eql(u8, k, nm)) known = true;
        }
        if (!known) return false;
    }
    return true;
}
// ... and each field is present with its kind: "int" an integer, "float" a float or integer,
// "bool" a bool, "str" a string. (The generated parser named std.json's tags itself until
// BUG-751; the representation stays inside the runtime now.)
pub fn _json_field_is(v: JsonValue, key: []const u8, comptime kind: []const u8) bool {
    if (v.data != .object) return false;
    const x = v.data.object.get(key) orelse return false;
    return switch (x.data) {
        .integer => comptime std.mem.eql(u8, kind, "int") or std.mem.eql(u8, kind, "float"),
        .float => comptime std.mem.eql(u8, kind, "float"),
        .bool => comptime std.mem.eql(u8, kind, "bool"),
        .string => comptime std.mem.eql(u8, kind, "str"),
        else => false,
    };
}
// BUG-331: the JSON READ surface. Two forms, and nothing in between:
//   j["k"]?         REQUIRED. Throws naming the key when it is missing or the value will
//                   not convert to the type the slot expects (`var n: int = j["k"]?`).
//   j.get/has/tryX  OPTIONAL. nil (false for has) when missing or the wrong type.
// No getter answers a missing key with "" or 0: a default that reads as a value is the
// lenient-getter design this replaces. Conversions: int takes a whole-valued number
// (30 and 30.0 -- JSON has one number type), float any number, str only a string, bool
// only true/false. A string is never parsed as a number.
fn _json_kind(v: JsonValue) []const u8 {
    return switch (v.data) {
        .null => "null",
        .bool => "bool",
        .integer, .float, .number_string => "number",
        .string => "string",
        .array => "an array",
        .object => "an object",
    };
}
// The MESSAGE outlives the program arena on purpose: a read that fails inside an
// `allocate` scope is caught outside it, after that scope's arena has been rewound. The
// pieces it is built from (_json_where/_json_found/_json_key_list) are consumed by this
// allocPrint immediately, so they use the program allocator.
fn _json_fail(comptime fmt: []const u8, args: anytype) anyerror {
    _error_ctx = .{ .message = std.fmt.allocPrint(std.heap.page_allocator, fmt, args) catch "JSON read failed" };
    return error.ZebraError;
}
fn _json_key_is_str(comptime K: type) bool {
    return switch (@typeInfo(K)) { .pointer => true, else => false };
}
// "key 'age'" / "index 3" -- how a message names the place that failed.
fn _json_where(key: anytype) []const u8 {
    if (comptime _json_key_is_str(@TypeOf(key))) {
        const k: []const u8 = key;
        return std.fmt.allocPrint(_allocator, "key '{s}'", .{k}) catch "key";
    }
    const i: i64 = @intCast(key);
    return std.fmt.allocPrint(_allocator, "index {d}", .{i}) catch "index";
}
// What was actually there, for a type-mismatch message: the value for a scalar (a long
// string is cut at 40 bytes), the kind for a container.
fn _json_found(v: JsonValue) []const u8 {
    const pa = _allocator;
    return switch (v.data) {
        .null => "null",
        .bool => |b| if (b) "bool true" else "bool false",
        .integer => |n| std.fmt.allocPrint(pa, "number {d}", .{n}) catch "a number",
        .float => |f| std.fmt.allocPrint(pa, "number {d}", .{f}) catch "a number",
        .number_string => |s| std.fmt.allocPrint(pa, "number {s}", .{s}) catch "a number",
        .string => |s| if (s.len <= 40)
            (std.fmt.allocPrint(pa, "string \"{s}\"", .{s}) catch "a string")
        else
            (std.fmt.allocPrint(pa, "string \"{s}...\"", .{s[0..40]}) catch "a string"),
        .array => "an array",
        .object => "an object",
    };
}
// The keys an object DOES have, for a not-found message (first 8).
fn _json_key_list(o: std.array_hash_map.String(*_ZbrJsonNode)) []const u8 {
    if (o.count() == 0) return " (the object is empty)";
    var buf: std.ArrayList(u8) = .empty;
    const pa = _allocator;
    buf.appendSlice(pa, " (keys: ") catch return "";
    var n: usize = 0;
    for (o.keys()) |k| {
        if (n == 8) { buf.appendSlice(pa, ", ...") catch {}; break; }
        if (n > 0) buf.appendSlice(pa, ", ") catch {};
        buf.appendSlice(pa, k) catch {};
        n += 1;
    }
    buf.appendSlice(pa, ")") catch {};
    return buf.items;
}
// A chain `j["a"]["b"]?` carries ONE `?`: the inner lookup reaches the outer one as an
// error union, unwrapped here, so its failure propagates through the same `try`.
pub fn _json_unwrap(recv: anytype) anyerror!JsonValue {
    if (@typeInfo(@TypeOf(recv)) == .error_union) return try recv;
    return recv;
}
// A child, as a handle INTO its parent (BUG-751).
pub fn _json_lookup(v: JsonValue, key: anytype) ?JsonValue {
    if (comptime _json_key_is_str(@TypeOf(key))) {
        const k: []const u8 = key;
        return switch (v.data) { .object => |o| o.get(k), else => null };
    }
    const i: i64 = @intCast(key);
    return switch (v.data) {
        .array => |a| if (i >= 0 and i < @as(i64, @intCast(a.items.len))) a.items[@intCast(i)] else null,
        else => null,
    };
}
pub fn _json_idx(recv: anytype, key: anytype) anyerror!JsonValue {
    const v = try _json_unwrap(recv);
    if (_json_lookup(v, key)) |it| return it;
    if (comptime _json_key_is_str(@TypeOf(key))) {
        const k: []const u8 = key;
        return switch (v.data) {
            .object => |o| _json_fail("JSON key '{s}' not found{s}", .{ k, _json_key_list(o) }),
            else => _json_fail("JSON key '{s}': the value is {s}, not an object", .{ k, _json_kind(v) }),
        };
    }
    const i: i64 = @intCast(key);
    return switch (v.data) {
        .array => |a| _json_fail("JSON index {d} out of range (the array has {d} element(s))", .{ i, a.items.len }),
        else => _json_fail("JSON index {d}: the value is {s}, not an array", .{ i, _json_kind(v) }),
    };
}
pub fn _json_as_int(v: JsonValue) ?i64 {
    return switch (v.data) {
        .integer => |n| n,
        .float => |f| if (@floor(f) == f and f >= -9.2233720368547758e18 and f < 9.2233720368547758e18) @as(i64, @intFromFloat(f)) else null,
        .number_string => |s| std.fmt.parseInt(i64, s, 10) catch null,
        else => null,
    };
}
pub fn _json_as_float(v: JsonValue) ?f64 {
    return switch (v.data) {
        .integer => |n| @floatFromInt(n),
        .float => |f| f,
        .number_string => |s| std.fmt.parseFloat(f64, s) catch null,
        else => null,
    };
}
pub fn _json_as_str(v: JsonValue) ?[]const u8 {
    return switch (v.data) { .string => |s| s, else => null };
}
pub fn _json_as_bool(v: JsonValue) ?bool {
    return switch (v.data) { .bool => |b| b, else => null };
}
pub fn _json_as_obj(v: JsonValue) ?JsonValue {
    return switch (v.data) { .object => v, else => null };
}
// A REAL List(JsonValue) (BUG-337), new, in the program allocator; its elements are handles
// into the array (BUG-751 rule 3: adding to the List does not change the JSON).
pub fn _json_as_list(v: JsonValue) ?_ZbrList(JsonValue) {
    switch (v.data) {
        .array => |a| {
            var out = _zbr_new(_ZbrList(JsonValue));
            out.appendSlice(_allocator, a.items) catch @panic("OOM");
            return out;
        },
        else => return null,
    }
}
fn _json_mismatch(key: anytype, comptime want: []const u8, got: JsonValue) anyerror {
    return _json_fail("JSON {s}: expected " ++ want ++ ", found {s}", .{ _json_where(key), _json_found(got) });
}
pub fn _json_idx_int(recv: anytype, key: anytype) anyerror!i64 {
    const it = try _json_idx(recv, key);
    return _json_as_int(it) orelse return _json_mismatch(key, "int", it);
}
pub fn _json_idx_float(recv: anytype, key: anytype) anyerror!f64 {
    const it = try _json_idx(recv, key);
    return _json_as_float(it) orelse return _json_mismatch(key, "float", it);
}
pub fn _json_idx_str(recv: anytype, key: anytype) anyerror![]const u8 {
    const it = try _json_idx(recv, key);
    return _json_as_str(it) orelse return _json_mismatch(key, "str", it);
}
pub fn _json_idx_bool(recv: anytype, key: anytype) anyerror!bool {
    const it = try _json_idx(recv, key);
    return _json_as_bool(it) orelse return _json_mismatch(key, "bool", it);
}
pub fn _json_idx_list(recv: anytype, key: anytype) anyerror!_ZbrList(JsonValue) {
    const it = try _json_idx(recv, key);
    return _json_as_list(it) orelse return _json_mismatch(key, "a list (JSON array)", it);
}
// A JSON VALUE, not a keyed read (2026-09-29): `var s: str = elem?` converts the value
// itself (a list element, a get() result), throwing when it will not; `elem.tryStr()`
// answers nil instead. Same conversion rules as the keyed forms.
fn _json_value_mismatch(comptime want: []const u8, got: JsonValue) anyerror {
    return _json_fail("JSON value: expected " ++ want ++ ", found {s}", .{_json_found(got)});
}
pub fn _json_conv_int(recv: anytype) anyerror!i64 {
    const v = try _json_unwrap(recv);
    return _json_as_int(v) orelse return _json_value_mismatch("int", v);
}
pub fn _json_conv_float(recv: anytype) anyerror!f64 {
    const v = try _json_unwrap(recv);
    return _json_as_float(v) orelse return _json_value_mismatch("float", v);
}
pub fn _json_conv_str(recv: anytype) anyerror![]const u8 {
    const v = try _json_unwrap(recv);
    return _json_as_str(v) orelse return _json_value_mismatch("str", v);
}
pub fn _json_conv_bool(recv: anytype) anyerror!bool {
    const v = try _json_unwrap(recv);
    return _json_as_bool(v) orelse return _json_value_mismatch("bool", v);
}
pub fn _json_conv_list(recv: anytype) anyerror!_ZbrList(JsonValue) {
    const v = try _json_unwrap(recv);
    return _json_as_list(v) orelse return _json_value_mismatch("a list (JSON array)", v);
}
pub fn _json_self_int(v: anytype) ?i64 { return _json_as_int(_json_recv(v) orelse return null); }
pub fn _json_self_float(v: anytype) ?f64 { return _json_as_float(_json_recv(v) orelse return null); }
pub fn _json_self_str(v: anytype) ?[]const u8 { return _json_as_str(_json_recv(v) orelse return null); }
pub fn _json_self_bool(v: anytype) ?bool { return _json_as_bool(_json_recv(v) orelse return null); }
pub fn _json_self_obj(v: anytype) ?JsonValue { return _json_as_obj(_json_recv(v) orelse return null); }
pub fn _json_self_list(v: anytype) ?_ZbrList(JsonValue) { return _json_as_list(_json_recv(v) orelse return null); }
pub fn _json_has(v: JsonValue, key: anytype) bool { return _json_lookup(v, key) != null; }
// The optional reads take a JsonValue OR a JsonValue? receiver: `j.tryObj("a")?.tryInt("b")`
// lowers to one call, nil in, nil out. (An `if (x) |v| f(v) else null` wrapper defeats
// Zig's peer typing once `.items` or `orelse` is taken on the result.)
fn _json_recv(v: anytype) ?JsonValue { return v; }
pub fn _json_get_opt(v: anytype, key: anytype) ?JsonValue { return _json_lookup(_json_recv(v) orelse return null, key); }
pub fn _json_try_int(v: anytype, key: anytype) ?i64 { return _json_as_int(_json_get_opt(v, key) orelse return null); }
pub fn _json_try_float(v: anytype, key: anytype) ?f64 { return _json_as_float(_json_get_opt(v, key) orelse return null); }
pub fn _json_try_str(v: anytype, key: anytype) ?[]const u8 { return _json_as_str(_json_get_opt(v, key) orelse return null); }
pub fn _json_try_bool(v: anytype, key: anytype) ?bool { return _json_as_bool(_json_get_opt(v, key) orelse return null); }
pub fn _json_try_obj(v: anytype, key: anytype) ?JsonValue { return _json_as_obj(_json_get_opt(v, key) orelse return null); }
pub fn _json_try_list(v: anytype, key: anytype) ?_ZbrList(JsonValue) { return _json_as_list(_json_get_opt(v, key) orelse return null); }
pub const HttpResponse = struct { status: u16, text: []const u8, headers: []const [2][]const u8 = &.{} };
// GH-162: the status `HttpResponse.new` / `HttpResponse(status, text)` stores, checked.
// The checker refuses a constant out of range; this stops a run-time one by name.
pub fn _http_status(v: i64) u16 {
    if (v < 100 or v > 599) std.debug.panic("HttpResponse.new: {d} is not an HTTP status (100..599)", .{v});
    return @intCast(v);
}
/// The one HTTP client path. `headers` is a Zebra `HashMap(str, str)` (or null). The six
/// headers Zig's client writes by itself (Host, Authorization, User-Agent, Connection,
/// Accept-Encoding, Content-Type) go to its OVERRIDES, matched case-insensitively -- sent as
/// extra headers they would go out twice; every other name goes out as given. Zig ASSERTS
/// that a header name is non-empty with no ':' and that no name or value holds CR/LF, and a
/// `--release` build compiles those asserts out, so the text is checked HERE and a bad header
/// panics naming itself. That is also what keeps a value read from input from smuggling a
/// second header in.
pub fn _http_request(method: std.http.Method, url: []const u8, headers: ?_ZbrMap([]const u8), payload: ?[]const u8) ?HttpResponse {
    var _std: std.http.Client.Request.Headers = .{};
    var _extra: std.ArrayList(std.http.Header) = .empty;
    defer _extra.deinit(_allocator);
    if (headers) |_hm| {
        var _it = _hm.iterator();
        while (_it.next()) |_e| {
            const _n = _e.key_ptr.*;
            const _v = _e.value_ptr.*;
            if (_n.len == 0 or std.mem.indexOfAny(u8, _n, ":\r\n") != null)
                std.debug.panic("Http.request: header name '{s}' is not a valid header name (empty, or holds ':' or a line break)", .{_n});
            if (std.mem.indexOfAny(u8, _v, "\r\n") != null)
                std.debug.panic("Http.request: the value of header '{s}' holds a line break", .{_n});
            if (std.ascii.eqlIgnoreCase(_n, "host")) { _std.host = .{ .override = _v }; }
            else if (std.ascii.eqlIgnoreCase(_n, "authorization")) { _std.authorization = .{ .override = _v }; }
            else if (std.ascii.eqlIgnoreCase(_n, "user-agent")) { _std.user_agent = .{ .override = _v }; }
            else if (std.ascii.eqlIgnoreCase(_n, "connection")) { _std.connection = .{ .override = _v }; }
            else if (std.ascii.eqlIgnoreCase(_n, "accept-encoding")) { _std.accept_encoding = .{ .override = _v }; }
            else if (std.ascii.eqlIgnoreCase(_n, "content-type")) { _std.content_type = .{ .override = _v }; }
            else _extra.append(_allocator, .{ .name = _n, .value = _v }) catch @panic("OOM");
        }
    }
    var _hc = std.http.Client{ .allocator = _allocator, .io = _io };
    defer _hc.deinit();
    // HEAD, measured against Zig 0.17.1 (2026-11-12): `fetch` WITH a response writer reads
    // through `readerDecompressing`, which -- unlike `Response.reader` -- does not know a HEAD
    // response has no body, so it waits for Content-Length bytes a correct server never
    // sends; `fetch` WITHOUT one takes `Response.reader`, whose HEAD case hands back a reader
    // that `discardRemaining` then writes through -- a segfault. So HEAD keeps the writer and
    // asks for `Connection: close`: the server closes after the headers and the read ends.
    var out_list: std.ArrayList(u8) = .empty;
    var out_aw = std.Io.Writer.Allocating.fromArrayList(std.heap.page_allocator, &out_list);
    const _hr = _hc.fetch(.{ .location = .{ .url = url }, .method = method, .payload = payload,
        .headers = _std, .extra_headers = _extra.items, .keep_alive = method != .HEAD,
        .response_writer = &out_aw.writer }) catch return null;
    out_list = out_aw.toArrayList();
    return .{ .status = @intFromEnum(_hr.status), .text = out_list.toOwnedSlice(std.heap.page_allocator) catch @panic("OOM") };
}
/// `Http.request(method, url, headers:, body:)`. The method is checked against the seven
/// Zebra accepts (std.http.Method also has QUERY/CONNECT/TRACE, which are not offered), and
/// GET/HEAD refuse a body: HTTP gives one no meaning there, and Zig would send it anyway.
/// Both are programming errors, so they panic -- never nil, which reads as "unreachable".
pub fn _http_request_call(method_s: []const u8, url: []const u8, headers: ?_ZbrMap([]const u8), body: ?[]const u8) ?HttpResponse {
    const _m: std.http.Method =
        if (std.mem.eql(u8, method_s, "GET")) .GET
        else if (std.mem.eql(u8, method_s, "POST")) .POST
        else if (std.mem.eql(u8, method_s, "PUT")) .PUT
        else if (std.mem.eql(u8, method_s, "DELETE")) .DELETE
        else if (std.mem.eql(u8, method_s, "PATCH")) .PATCH
        else if (std.mem.eql(u8, method_s, "HEAD")) .HEAD
        else if (std.mem.eql(u8, method_s, "OPTIONS")) .OPTIONS
        else std.debug.panic("Http.request: method '{s}' is not one of GET POST PUT DELETE PATCH HEAD OPTIONS (upper case)", .{method_s});
    if (body != null and (_m == .GET or _m == .HEAD))
        std.debug.panic("Http.request: a {s} request cannot carry a body", .{method_s});
    return _http_request(_m, url, headers, body);
}
pub fn _http_get(url: []const u8) ?HttpResponse { return _http_request(.GET, url, null, null); }
pub fn _http_post(url: []const u8, payload: []const u8) ?HttpResponse { return _http_request(.POST, url, null, payload); }
pub fn _http_json_get(url: []const u8) ?JsonValue { const _r = _http_request(.GET, url, null, null) orelse return null; return _json_parse(_r.text); }
pub fn _http_json_post(url: []const u8, body: []const u8) ?JsonValue {
    var _hc = std.http.Client{ .allocator = _allocator, .io = _io };
    defer _hc.deinit();
    var out_list: std.ArrayList(u8) = .empty;
    var out_aw = std.Io.Writer.Allocating.fromArrayList(std.heap.page_allocator, &out_list);
    _ = _hc.fetch(.{ .location = .{ .url = url }, .method = .POST, .payload = body,
        .extra_headers = &.{ .{ .name = "Content-Type", .value = "application/json" } },
        .response_writer = &out_aw.writer }) catch return null;
    out_list = out_aw.toArrayList();
    return _json_parse(out_list.items);
}
pub fn _http_with_header(resp: HttpResponse, key: []const u8, val: []const u8) HttpResponse {
    var _new = std.heap.page_allocator.alloc([2][]const u8, resp.headers.len + 1) catch return resp;
    @memcpy(_new[0..resp.headers.len], resp.headers);
    _new[resp.headers.len] = .{ key, val };
    return .{ .status = resp.status, .text = resp.text, .headers = _new };
}
// `query` is the RAW text after the first '?', empty when there is none. It is not
// decoded here: percent-decoding is the caller's business, and doing it in the parser
// would make `a=1&b=%26` ambiguous by turning an escaped separator into a real one.
// `_raw_headers` is the header block after the request line ("Name: value\r\n" lines), a
// heap copy that outlives the handler call; `req.header(name)` reads it. A request built
// with `HttpRequest(...)` has none, so every `header()` on it is nil.
pub const HttpRequest = struct { method: []const u8, path: []const u8, content: []const u8, query: []const u8 = "", _raw_headers: []const u8 = "" };
/// `req.header(name)`: the first header with that name, case-insensitively, value trimmed;
/// nil when the request has no such header.
pub fn _http_req_header(req: HttpRequest, name: []const u8) ?[]const u8 {
    var _it = std.mem.splitSequence(u8, req._raw_headers, "\r\n");
    while (_it.next()) |_ln| {
        const _cp = std.mem.indexOfScalar(u8, _ln, ':') orelse continue;
        if (std.ascii.eqlIgnoreCase(std.mem.trim(u8, _ln[0.._cp], " \t"), name))
            return std.mem.trim(u8, _ln[_cp + 1 ..], " \t");
    }
    return null;
}
/// BUG-688: a port arrives as Zebra's `int` (i64); a u16 parameter could not take a runtime
/// one, so zig refused the emit. The range is checked here, once, and an out-of-range port is
/// reported by the call that received it -- never wrapped into a different, valid port.
pub fn _zbr_port(p: i64, what: []const u8) ?u16 {
    return std.math.cast(u16, p) orelse {
        std.debug.print("{s}: port {d} is out of range (0..65535)\n", .{ what, p });
        return null;
    };
}
/// BUG-719: the address a server listens on. Loopback unless the program names another (Sean,
/// 2026-11-13: a broader default can reserve network channels a program was never meant to
/// hold). An IPv4 literal only; "0.0.0.0" is every IPv4 interface. A hostname is refused, not
/// resolved -- a name can widen to addresses nobody read -- and IPv6 is refused as not yet
/// supported. Both exit 1: a server that cannot listen where it was told has nothing to serve.
/// A literal is refused earlier, at -c.
pub fn _zbr_listen_addr(host: []const u8, port: u16, what: []const u8) std.Io.net.IpAddress {
    if (std.mem.indexOfScalar(u8, host, ':') != null) {
        std.debug.print("{s}: host \"{s}\": IPv6 is not supported yet -- give an IPv4 literal: 127.0.0.1 or 0.0.0.0\n", .{ what, host });
        _zbr_exit(1);
    }
    return std.Io.net.IpAddress.parseIp4(host, port) catch {
        std.debug.print("{s}: host \"{s}\" is not an IPv4 address -- give an IPv4 literal: 127.0.0.1 or 0.0.0.0\n", .{ what, host });
        _zbr_exit(1);
    };
}
/// BUG-727: open the listening socket of `Http.serve` / `Ws.serve` / `Tcp.serve`. On Windows
/// Zig 0.17's listen binds through AFD in its shared (REUSE) mode, so a second listen on an
/// address another server holds SUCCEEDS and both stay up, the first answering -- a stale
/// server left running after a rebuild answered in place of the new one, and neither said so.
/// There the socket is opened through winsock with SO_EXCLUSIVEADDRUSE and handed to std, whose
/// accept works on it (measured): a second bind is refused (10048 -> AddressInUse), a std
/// listener of an older Zebra program holding the port refuses ours too, and a port whose
/// closed server left connections in TIME_WAIT can be bound again at once (measured with the
/// server closing first, as Http.serve does). `reuse` (SO_REUSEADDR) is POSIX-only for that
/// reason. Not covered: a layered service provider (some antivirus) that wraps winsock sockets,
/// whose handle std's AFD accept may not take.
/// What Http.serve / Ws.serve / Tcp.serve pass as `reuse`: SO_REUSEADDR on every POSIX target.
/// Without it a server restarted on its port within a minute is refused (AddressInUse): the
/// server closes first (`Connection: close`), so ITS side of each answered connection sits in
/// TIME_WAIT, and a plain bind will not reuse the port until those expire. Go, Node and Python's
/// http.server set the flag on POSIX for that reason. Linux CI was red on it from 2026-11-13 to
/// 2026-12-08 (test/bug697's server bound the port bug698's had just used; bug727's restart leg).
/// SO_REUSEADDR ALONE, never std's `.reuse_address`: Zig 0.17 sets SO_REUSEADDR AND
/// SO_REUSEPORT there (std/Io/Threaded.zig netListenIpPosix), and SO_REUSEPORT lets a second
/// live listener share the port -- the first version of this change used it, and on the Linux
/// CI runner bug727's second tcp/http/ws servers all came up beside the first instead of
/// exiting 1 (2026-12-08). So POSIX opens the socket here, as std does minus that one option.
/// SO_REUSEADDR alone does not let a second listener bind a port a live one holds on Linux; on
/// macOS a listener on a SPECIFIC address can still bind beside one on 0.0.0.0 with the same
/// port, the BSD rule (not measured here: no macOS runner).
/// The parameter stays: a host (the GameEngine) calls `_zbr_listen(&addr, false)` directly.
pub const _zbr_listen_reuse: bool = builtin.target.os.tag != .windows;
pub fn _zbr_listen(addr: *const std.Io.net.IpAddress, reuse: bool) !std.Io.net.Server {
    if (comptime builtin.target.os.tag == .windows) {
        return _zbr_win_listen.open(addr);
    } else {
        return _zbr_posix_listen.open(addr, reuse);
    }
}
const _zbr_posix_listen = if (builtin.target.os.tag != .windows) struct {
    const posix = std.posix;
    // std's own spelling of a closed fd's cleanup; posix.close is not exported in 0.17
    fn closeFd(fd: posix.fd_t) void {
        _ = posix.system.close(fd);
    }
    fn open(addr: *const std.Io.net.IpAddress, reuse: bool) !std.Io.net.Server {
        const a4 = switch (addr.*) {
            .ip4 => |a| a,
            .ip6 => return error.AddressFamilyUnsupported, // _zbr_listen_addr refuses IPv6 first
        };
        const darwin_like = comptime (builtin.target.os.tag.isDarwin() or builtin.target.os.tag == .haiku);
        const flags: u32 = posix.SOCK.STREAM | if (darwin_like) 0 else posix.SOCK.CLOEXEC;
        const fd: posix.fd_t = while (true) {
            const rc = posix.system.socket(posix.AF.INET, flags, 6); // IPPROTO_TCP
            switch (posix.errno(rc)) {
                .SUCCESS => break @intCast(rc),
                .INTR => continue,
                .MFILE => return error.ProcessFdQuotaExceeded,
                .NFILE => return error.SystemFdQuotaExceeded,
                .NOBUFS, .NOMEM => return error.SystemResources,
                .AFNOSUPPORT => return error.AddressFamilyUnsupported,
                else => return error.Unexpected,
            }
        };
        errdefer closeFd(fd);
        if (darwin_like) {
            // no SOCK_CLOEXEC there: not inherited, or a child the server spawns keeps the port
            if (posix.errno(posix.system.fcntl(fd, posix.F.SETFD, @as(usize, posix.FD_CLOEXEC))) != .SUCCESS)
                return error.Unexpected;
        }
        if (reuse) {
            const one: u32 = 1;
            const o: []const u8 = @ptrCast(&one);
            if (posix.errno(posix.system.setsockopt(fd, posix.SOL.SOCKET, posix.SO.REUSEADDR, o.ptr, @intCast(o.len))) != .SUCCESS)
                return error.Unexpected;
        }
        var sa: posix.sockaddr.in = .{ .port = std.mem.nativeToBig(u16, a4.port), .addr = @bitCast(a4.bytes) };
        var len: posix.socklen_t = @sizeOf(posix.sockaddr.in);
        while (true) switch (posix.errno(posix.system.bind(fd, @ptrCast(&sa), len))) {
            .SUCCESS => break,
            .INTR => continue,
            .ADDRINUSE => return error.AddressInUse,
            .ADDRNOTAVAIL => return error.AddressUnavailable,
            .ACCES => return error.AccessDenied,
            .AFNOSUPPORT => return error.AddressFamilyUnsupported,
            .NOMEM => return error.SystemResources,
            else => return error.Unexpected,
        };
        while (true) switch (posix.errno(posix.system.listen(fd, std.Io.net.default_kernel_backlog))) {
            .SUCCESS => break,
            .INTR => continue,
            .ADDRINUSE => return error.AddressInUse,
            else => return error.Unexpected,
        };
        if (posix.errno(posix.system.getsockname(fd, @ptrCast(&sa), &len)) != .SUCCESS) return error.Unexpected;
        const bound: std.Io.net.IpAddress = .{ .ip4 = .{ .bytes = @bitCast(sa.addr), .port = std.mem.bigToNative(u16, sa.port) } };
        return .{ .socket = .{ .handle = fd, .address = bound }, .options = {} }; // AcceptOptions is void off Windows
    }
} else struct {};
const _zbr_win_listen = if (builtin.target.os.tag == .windows) struct {
    const SOCKET = std.os.windows.HANDLE;
    const WSADATA = extern struct { bytes: [512]u8 = undefined };
    const SockaddrIn = extern struct { family: u16 = 2, port: u16, addr: [4]u8, zero: [8]u8 = @splat(0) };
    extern "ws2_32" fn WSAStartup(ver: u16, data: *WSADATA) callconv(.winapi) i32;
    extern "ws2_32" fn WSASocketW(af: i32, ty: i32, proto: i32, pi: ?*anyopaque, g: u32, flags: u32) callconv(.winapi) SOCKET;
    extern "ws2_32" fn setsockopt(s: SOCKET, level: i32, name: i32, val: [*]const u8, len: i32) callconv(.winapi) i32;
    extern "ws2_32" fn bind(s: SOCKET, addr: *const anyopaque, len: i32) callconv(.winapi) i32;
    extern "ws2_32" fn listen(s: SOCKET, backlog: i32) callconv(.winapi) i32;
    extern "ws2_32" fn getsockname(s: SOCKET, addr: *anyopaque, len: *i32) callconv(.winapi) i32;
    extern "ws2_32" fn closesocket(s: SOCKET) callconv(.winapi) i32;
    extern "ws2_32" fn WSAGetLastError() callconv(.winapi) i32;
    const SOL_SOCKET: i32 = 0xffff;
    const SO_EXCLUSIVEADDRUSE: i32 = ~@as(i32, 4); // ~SO_REUSEADDR
    // overlapped (std's I/O expects it); not inherited, or a child the server spawns would keep
    // the port held after the server ends
    const FLAGS: u32 = 0x01 | 0x80;

    fn err() anyerror {
        return switch (WSAGetLastError()) {
            10048 => error.AddressInUse, // WSAEADDRINUSE
            10049 => error.AddressUnavailable, // WSAEADDRNOTAVAIL
            10013 => error.AccessDenied, // WSAEACCES (a reserved or excluded port)
            10047 => error.AddressFamilyUnsupported,
            10024 => error.ProcessFdQuotaExceeded,
            10055 => error.SystemResources,
            10050 => error.NetworkDown,
            else => error.Unexpected,
        };
    }
    fn open(addr: *const std.Io.net.IpAddress) !std.Io.net.Server {
        const a4 = switch (addr.*) {
            .ip4 => |a| a,
            .ip6 => return error.AddressFamilyUnsupported, // _zbr_listen_addr refuses IPv6 first
        };
        var wd: WSADATA = .{};
        // reference-counted, so one call per listen is fine; the servers listen once
        if (WSAStartup(0x0202, &wd) != 0) return error.NetworkDown;
        const s = WSASocketW(2, 1, 6, null, 0, FLAGS); // AF_INET, SOCK_STREAM, IPPROTO_TCP
        if (s == std.os.windows.INVALID_HANDLE_VALUE) return err();
        errdefer _ = closesocket(s);
        const one: i32 = 1;
        if (setsockopt(s, SOL_SOCKET, SO_EXCLUSIVEADDRUSE, @ptrCast(&one), @sizeOf(i32)) != 0) return err();
        var sa: SockaddrIn = .{ .port = std.mem.nativeToBig(u16, a4.port), .addr = a4.bytes };
        if (bind(s, &sa, @sizeOf(SockaddrIn)) != 0) return err();
        if (listen(s, 128) != 0) return err();
        var len: i32 = @sizeOf(SockaddrIn);
        if (getsockname(s, &sa, &len) != 0) return err();
        const bound: std.Io.net.IpAddress = .{ .ip4 = .{ .bytes = sa.addr, .port = std.mem.bigToNative(u16, sa.port) } };
        return .{ .socket = .{ .handle = s, .address = bound }, .options = .{ .mode = .stream, .protocol = .tcp } };
    }
} else struct {};
/// A listen that failed. An address this machine does not have is a refusal of the HOST
/// (exit 1, as above). Any other failure (the port is taken, ...) also exits 1 when a Zebra
/// `main` owns the process -- a server that cannot serve should not let its program go on as if
/// it had (Sean, 2026-11-15, BUG-727's follow-up; it was printed-and-returned until then). When a
/// HOST owns the process it is printed and serve returns, as before: a `--library-mode` script or
/// a Zig host calling `_ws_serve` directly (the GameEngine's NetHost) must not have its process
/// ended by one held port. The discriminator is `_zbr_main_tid`, a RUNTIME fact: every emitted
/// non-library entry (free `main`, class `static main`, the `zebra test` entry) sets it first,
/// and no `--library-mode` emit does, so one zebra_rt.zig serves both kinds of process (Fable:
/// the engine's runtime is shared by its library scripts and ~300 Zebra-main test executables,
/// so a comptime "library build" flag could not be right for both). Pinned from both sides:
/// test/bug727_listen_exclusive_test.zbr (the program exits 1) and tools/library_mode_check.sh
/// leg 4 (a Zig host survives; control: the same host with the flag set does not).
/// Through Zig's own Windows listen a foreign address came back as an NTSTATUS Zig does not map
/// (INVALID_ADDRESS_COMPONENT), i.e. `Unexpected`, and the message ASKS rather than asserts;
/// since BUG-727 the servers bind through winsock there, whose WSAEADDRNOTAVAIL maps to
/// AddressUnavailable. The ask stays for any other unmapped error.
pub fn _zbr_listen_failed(what: []const u8, host: []const u8, port: u16, e: anyerror) void {
    if (_zbr_listen_report(what, host, port, e)) _zbr_exit(1);
    if (_zbr_main_tid != null) _zbr_exit(1);
}
/// Prints why a listen failed; true when the cause is a host that is not this machine's
/// (the program cannot go on). Split from `_zbr_listen_failed` so a supervised Http.serve
/// process can report the cause and then exit with `_HTTP_SERVE_LISTEN_FAILED` instead.
pub fn _zbr_listen_report(what: []const u8, host: []const u8, port: u16, e: anyerror) bool {
    std.debug.print("{s}: cannot listen on {s}:{d}: {s}\n", .{ what, host, port, @errorName(e) });
    if (e == error.AddressUnavailable) {
        std.debug.print("{s}: {s} is not an address of this machine -- 127.0.0.1 is loopback, 0.0.0.0 every IPv4 interface\n", .{ what, host });
        return true;
    }
    if (e == error.Unexpected) {
        std.debug.print("{s}: is {s} an address of this machine? 127.0.0.1 is loopback, 0.0.0.0 every IPv4 interface\n", .{ what, host });
        return true;
    }
    return false;
}
/// BUG-699: the largest request body `Http.serve` will read; a larger Content-Length is
/// answered 413 without reading it. 1 MB, the figure Graze's charter asks for.
pub const _HTTP_MAX_BODY: usize = 1024 * 1024;
/// BUG-707: how much of a refused request `reject` will read and throw away so its answer is
/// not lost to a reset, and for how long.
pub const _HTTP_DRAIN_MAX: usize = 16 * 1024 * 1024;
pub const _HTTP_DRAIN_NS: i128 = 10 * std.time.ns_per_s;
/// RFC 9110 5.6.2 `token`: one or more of ALPHA DIGIT and !#$%&'*+-.^_`|~. A method and a
/// header field name are tokens, so a space, a colon, a CR/LF or an empty name is not one.
pub fn _http_is_token(s: []const u8) bool {
    if (s.len == 0) return false;
    for (s) |c| {
        if (std.ascii.isAlphanumeric(c)) continue;
        if (std.mem.indexOfScalar(u8, "!#$%&'*+-.^_`|~", c) == null) return false;
    }
    return true;
}
/// True when every CR in `s` starts a CRLF and every LF ends one (BUG-735).
pub fn _http_crlf_only(s: []const u8) bool {
    for (s, 0..) |c, i| {
        if (c == '\r' and (i + 1 >= s.len or s[i + 1] != '\n')) return false;
        if (c == '\n' and (i == 0 or s[i - 1] != '\r')) return false;
    }
    return true;
}
/// True when `s` holds a control byte (below 0x20, or DEL). Bytes from 0x80 up are allowed:
/// a path that is not UTF-8 reaches the handler, which checks `isValidUtf8()` (BUG-703).
pub fn _http_has_ctl(s: []const u8) bool {
    for (s) |c| if (c < 0x20 or c == 0x7f) return true;
    return false;
}
/// A Content-Length value: one or more ASCII digits that fit a usize; null otherwise. Checked
/// by hand first because `parseInt` also takes a sign and `_` separators (BUG-735).
pub fn _http_parse_length(s: []const u8) ?usize {
    if (s.len == 0) return null;
    for (s) |c| if (c < '0' or c > '9') return null;
    return std.fmt.parseInt(usize, s, 10) catch null;
}
/// BUG-736: say which response header was refused. The VALUE is not printed (it may be
/// anything a client sent); a name that is not a token is printed with its unprintable bytes
/// escaped, so the message itself cannot carry a line break.
pub fn _http_bad_resp_header(name: []const u8, name_ok: bool) void {
    if (name_ok) {
        std.debug.print("Http.serve: the value of response header '{s}' holds a line break (CR or LF) -- answered 500 Internal Server Error instead\n", .{name});
        return;
    }
    std.debug.print("Http.serve: response header name '", .{});
    for (name) |c| {
        if (c >= 0x20 and c < 0x7f) std.debug.print("{c}", .{c}) else std.debug.print("\\x{x:0>2}", .{c});
    }
    std.debug.print("' is not a valid header name (empty, or holds ':', whitespace or a line break) -- answered 500 Internal Server Error instead\n", .{});
}
// ── Http.serve(port, handler, restart: true): the supervisor (BUG-701 B) ──────────────────
// docs/design/http_serve_recovery.md, "B as built". The process that reaches the call
// re-executes itself as the SERVER process and restarts it when it crashes. The server process
// re-runs `main` from the top and is told what it is by ZEBRA_SERVE_CHILD=<port>:<supervisor
// pid>, honoured only when that pid really is its parent.
/// A supervised server process exits with this when it cannot listen; the supervisor stops.
pub const _HTTP_SERVE_LISTEN_FAILED: u8 = 98;
/// Restarts allowed inside any `_HTTP_SERVE_CRASH_WINDOW_S`; the next crash stops the supervisor.
pub const _HTTP_SERVE_MAX_CRASHES: usize = 5;
pub const _HTTP_SERVE_CRASH_WINDOW_S: i128 = 60;
/// Set by the entry prologue (not under --library-mode): the thread `main` runs on.
pub var _zbr_main_tid: ?std.Thread.Id = null;
var _http_restart_claimed = std.atomic.Value(bool).init(false);
const _HTTP_SERVE_ENV = "ZEBRA_SERVE_CHILD";

const _zbr_win_proc = if (builtin.target.os.tag == .windows) struct {
    const W = std.os.windows;
    extern "kernel32" fn CreateJobObjectW(attrs: ?*anyopaque, name: ?[*:0]const u16) callconv(.winapi) ?W.HANDLE;
    extern "kernel32" fn SetInformationJobObject(job: W.HANDLE, class: c_int, info: *anyopaque, len: u32) callconv(.winapi) W.BOOL;
    extern "kernel32" fn AssignProcessToJobObject(job: W.HANDLE, proc: W.HANDLE) callconv(.winapi) W.BOOL;
    extern "kernel32" fn WaitForSingleObject(h: W.HANDLE, ms: u32) callconv(.winapi) u32;
    extern "kernel32" fn GetExitCodeProcess(h: W.HANDLE, code: *u32) callconv(.winapi) W.BOOL;
    extern "kernel32" fn GetCurrentProcessId() callconv(.winapi) u32;
    // JOBOBJECT_EXTENDED_LIMIT_INFORMATION (winnt.h); only LimitFlags is set.
    const ExtLimit = extern struct {
        per_process_user_time: i64 = 0,
        per_job_user_time: i64 = 0,
        limit_flags: u32 = 0,
        min_ws: usize = 0,
        max_ws: usize = 0,
        active_process_limit: u32 = 0,
        affinity: usize = 0,
        priority_class: u32 = 0,
        scheduling_class: u32 = 0,
        io: [6]u64 = @splat(0),
        process_memory_limit: usize = 0,
        job_memory_limit: usize = 0,
        peak_process_memory: usize = 0,
        peak_job_memory: usize = 0,
    };
    const JobObjectExtendedLimitInformation: c_int = 9;
    const KILL_ON_JOB_CLOSE: u32 = 0x2000;
    const STATUS_CONTROL_C_EXIT: u32 = 0xC000013A;
} else struct {};

fn _zbr_self_pid() u64 {
    if (comptime builtin.target.os.tag == .windows) return _zbr_win_proc.GetCurrentProcessId();
    if (comptime builtin.link_libc) return @intCast(std.c.getpid());
    if (comptime builtin.target.os.tag == .linux) return @intCast(std.os.linux.getpid());
    return 0;
}
fn _zbr_parent_pid() u64 {
    if (comptime builtin.target.os.tag == .windows) {
        const W = std.os.windows;
        var info: W.PROCESS.BASIC_INFORMATION = undefined;
        return switch (W.ntdll.NtQueryInformationProcess(W.GetCurrentProcess(), .BasicInformation, &info, @sizeOf(W.PROCESS.BASIC_INFORMATION), null)) {
            .SUCCESS => info.InheritedFromUniqueProcessId,
            else => 0,
        };
    }
    return @intCast(std.posix.getppid());
}

/// Run at the call. Refuses a call `restart:` cannot honour; returns true in the server process
/// (serve here), and in the supervisor does not return.
fn _http_serve_restart_entry(port: u16) bool {
    const here = std.Thread.getCurrentId();
    if (_zbr_main_tid == null or _zbr_main_tid.? != here) {
        std.debug.print("Http.serve(restart: true) must be called from main's own thread: a restart runs the program again from main, so a call from a sys.go thread (or in a --library-mode build) would repeat whatever main did next. Call it from main, or drop restart:\n", .{});
        _zbr_exit(1);
    }
    if (_http_restart_claimed.swap(true, .seq_cst)) {
        std.debug.print("Http.serve(restart: true) is called a second time in this program: a restart runs the whole program again, so only one server can supervise itself. Drop restart: from all but one call\n", .{});
        _zbr_exit(1);
    }
    // Without both pids a server process could not tell it is one, would supervise in its turn,
    // and every generation would start another: refuse rather than guess.
    if (_zbr_self_pid() == 0 or _zbr_parent_pid() == 0) {
        std.debug.print("Http.serve(restart: true): cannot read this process's id or its parent's on this platform, so a restart cannot be supervised. Drop restart:\n", .{});
        _zbr_exit(1);
    }
    if (_sys_getenv(_HTTP_SERVE_ENV)) |v| {
        if (std.mem.indexOfScalar(u8, v, ':')) |c| {
            const mport = std.fmt.parseInt(u16, v[0..c], 10) catch 0;
            const mpid = std.fmt.parseInt(u64, v[c + 1 ..], 10) catch 0;
            if (mport == port and mpid != 0 and mpid == _zbr_parent_pid()) {
                _http_serve_bind_to_parent(mpid);
                return true;
            }
        }
    }
    _http_serve_supervise(port);
}

/// The server process must not outlive its supervisor: a server left behind holds the port, and
/// the next start of the program finds it taken. Windows: the supervisor's Job object does this.
fn _http_serve_bind_to_parent(ppid: u64) void {
    switch (comptime builtin.target.os.tag) {
        .windows => {},
        .linux => {
            _ = std.os.linux.prctl(@intFromEnum(std.os.linux.PR.SET_PDEATHSIG), @intFromEnum(std.os.linux.SIG.KILL), 0, 0, 0);
            if (_zbr_parent_pid() != ppid) std.process.exit(1); // it went before the prctl
        },
        else => {
            const _Watch = struct {
                fn run(p: u64) void {
                    while (true) {
                        _sysSleep(1000);
                        if (_zbr_parent_pid() != p) std.process.exit(1);
                    }
                }
            };
            if (std.Thread.spawn(.{}, _Watch.run, .{ppid})) |t| t.detach() else |_| {
                std.debug.print("Http.serve: could not start the thread that ends this server with its supervisor; it may outlive it\n", .{});
            }
        },
    }
}

const _HttpServeEnd = union(enum) { exited: u32, signal: u32, unknown };

fn _http_serve_supervise(port: u16) noreturn {
    // The supervisor never returns, and Http.serve may be called inside an `allocate` block
    // whose arena is not the program's; its argv / env / exe path are owned by no scope.
    const pa = std.heap.page_allocator;
    const self_exe = std.process.executablePathAlloc(_io, pa) catch |e| {
        std.debug.print("Http.serve(restart: true): cannot find this program's own executable to restart it ({s})\n", .{@errorName(e)});
        _zbr_exit(1);
    };
    const argv = _args.toSlice(pa) catch {
        std.debug.print("Http.serve(restart: true): cannot read this program's arguments to restart it\n", .{});
        _zbr_exit(1);
    };
    var env = _environ.createMap(pa) catch {
        std.debug.print("Http.serve(restart: true): cannot read this program's environment to restart it\n", .{});
        _zbr_exit(1);
    };
    var ov = _env_overrides.iterator();
    while (ov.next()) |e| env.put(e.key_ptr.*, e.value_ptr.*) catch {};
    const marker = std.fmt.allocPrint(pa, "{d}:{d}", .{ port, _zbr_self_pid() }) catch @panic("OOM");
    env.put(_HTTP_SERVE_ENV, marker) catch @panic("OOM");

    const job = if (comptime builtin.target.os.tag == .windows) blk: {
        const P = _zbr_win_proc;
        const j = P.CreateJobObjectW(null, null);
        if (j) |h| {
            var lim: P.ExtLimit = .{ .limit_flags = P.KILL_ON_JOB_CLOSE };
            if (!P.SetInformationJobObject(h, P.JobObjectExtendedLimitInformation, &lim, @sizeOf(P.ExtLimit)).toBool()) break :blk null;
        }
        break :blk j;
    } else {};

    var crashes: [_HTTP_SERVE_MAX_CRASHES + 1]i128 = undefined; // when each recent crash happened (s)
    var ncrash: usize = 0;
    while (true) {
        const t0: i128 = @intCast(std.Io.Timestamp.now(_io, .awake).nanoseconds);
        var child = std.process.spawn(_io, .{
            .exe = .{ .explicit = .{ .dir = std.Io.Dir.cwd(), .path = self_exe } },
            .argv = argv,
            .environ_map = &env,
            .stdin = .inherit,
            .stdout = .inherit,
            .stderr = .inherit,
        }) catch |e| {
            std.debug.print("Http.serve(restart: true): cannot start the server process ({s})\n", .{@errorName(e)});
            _zbr_exit(1);
        };
        var end: _HttpServeEnd = .unknown;
        if (comptime builtin.target.os.tag == .windows) {
            const P = _zbr_win_proc;
            const h = child.id.?;
            if (job) |j| {
                if (!P.AssignProcessToJobObject(j, h).toBool())
                    std.debug.print("Http.serve(restart: true): could not tie the server process to this one; if this process is killed, the server may keep the port\n", .{});
            } else std.debug.print("Http.serve(restart: true): could not create a Job object; if this process is killed, the server may keep the port\n", .{});
            _ = P.WaitForSingleObject(h, 0xFFFFFFFF);
            var code: u32 = 0;
            if (P.GetExitCodeProcess(h, &code).toBool()) end = .{ .exited = code };
            _ = child.wait(_io) catch {};
        } else {
            const term = child.wait(_io) catch |e| {
                std.debug.print("Http.serve(restart: true): lost track of the server process ({s})\n", .{@errorName(e)});
                _zbr_exit(1);
            };
            end = switch (term) {
                .exited => |c| .{ .exited = c },
                .signal => |s| .{ .signal = @intCast(@intFromEnum(s)) },
                else => .unknown,
            };
        }
        const t1: i128 = @intCast(std.Io.Timestamp.now(_io, .awake).nanoseconds);
        const up_ms: i128 = @divTrunc(t1 - t0, std.time.ns_per_ms);
        switch (end) {
            .exited => |c| {
                if (c == 0) _zbr_exit(0);
                if (c == _HTTP_SERVE_LISTEN_FAILED) {
                    std.debug.print("Http.serve(restart: true): the server could not listen on port {d} (the reason is above); not restarting -- a held port or a wrong host is not cured by trying again\n", .{port});
                    _zbr_exit(_HTTP_SERVE_LISTEN_FAILED);
                }
                if (comptime builtin.target.os.tag == .windows) {
                    if (c == _zbr_win_proc.STATUS_CONTROL_C_EXIT) _zbr_exit(130);
                }
            },
            .signal => |s| {
                if (comptime builtin.target.os.tag != .windows) {
                    if (s == @intFromEnum(std.posix.SIG.INT) or s == @intFromEnum(std.posix.SIG.TERM)) _zbr_exit(128 + @as(i64, s));
                }
            },
            .unknown => {},
        }
        // A crash. Keep the ones inside the window, oldest first.
        const now_s: i128 = @divTrunc(t1, std.time.ns_per_s);
        var keep: usize = 0;
        for (crashes[0..ncrash]) |t| {
            if (now_s - t < _HTTP_SERVE_CRASH_WINDOW_S) {
                crashes[keep] = t;
                keep += 1;
            }
        }
        ncrash = keep;
        crashes[ncrash] = now_s;
        ncrash += 1;
        var how_buf: [64]u8 = undefined;
        const how = switch (end) {
            .exited => |c| if (c > 255) std.fmt.bufPrint(&how_buf, "exit code 0x{X}", .{c}) catch "?" else std.fmt.bufPrint(&how_buf, "exit code {d}", .{c}) catch "?",
            .signal => |s| std.fmt.bufPrint(&how_buf, "signal {d}", .{s}) catch "?",
            .unknown => "an unknown cause",
        };
        if (ncrash > _HTTP_SERVE_MAX_CRASHES) {
            std.debug.print("Http.serve(restart: true): the server process stopped ({s}) for the {d}th time in {d} s; not restarting\n", .{ how, ncrash, _HTTP_SERVE_CRASH_WINDOW_S });
            _zbr_exit(1);
        }
        const backoff_ms: i64 = @as(i64, 100) << @intCast(ncrash - 1);
        std.debug.print("Http.serve(restart: true): the server process stopped ({s}) after {d} ms; restarting in {d} ms (crash {d} of {d} allowed in {d} s)\n", .{ how, up_ms, backoff_ms, ncrash, _HTTP_SERVE_MAX_CRASHES, _HTTP_SERVE_CRASH_WINDOW_S });
        _sysSleep(backoff_ms);
    }
}

pub fn _http_serve(port_in: i64, handler: anytype, host: []const u8, restart: bool) void {
    const port = _zbr_port(port_in, "Http.serve") orelse return;
    // BUG-701 B: `restart: true`. The first process to get here becomes the supervisor and
    // never returns; the server process it starts gets here again and serves (`supervised`).
    const supervised = restart and _http_serve_restart_entry(port);
    const _HFn = *const fn(HttpRequest) HttpResponse;
    const _fn: _HFn = handler;
    const _Ctx = struct {
        conn: std.Io.net.Stream,
        handler_fn: _HFn,
        /// A refusal the server makes itself, before any handler runs (413, 431). The request
        /// it refuses is UNREAD, and closing a socket with unread input sends a TCP reset that
        /// can destroy the response before the client reads it. So: answer, half-close the
        /// sending side (the client's read now ends), then drain what the client sends --
        /// up to `drain_max` bytes and _HTTP_DRAIN_NS of wall clock, so a client streaming a
        /// huge body, or trickling one, cannot hold the thread -- and close.
        /// BUG-707: the drain was 1 MB, and every body a 413 refuses is larger than that, so a
        /// client that really sent its body always left input unread at close: a reset, and
        /// the 413 lost. A 413 now drains what the request CLAIMED, up to _HTTP_DRAIN_MAX.
        /// A client that claims a length and then sends nothing still holds the thread until
        /// it closes: there is no read deadline yet (BUG-699's open half).
        fn reject(ctx: *@This(), rd: *std.Io.Reader, status_line: []const u8, drain_max: usize) void {
            var _wb: [512]u8 = undefined;
            var _w = ctx.conn.writer(_io, &_wb);
            _w.interface.print("HTTP/1.1 {s}\r\nContent-Length: 0\r\nConnection: close\r\n\r\n", .{status_line}) catch {};
            _w.interface.flush() catch {};
            ctx.conn.shutdown(_io, .send) catch {};
            const _t0: i128 = @intCast(std.Io.Timestamp.now(_io, .awake).nanoseconds);
            var _left: usize = drain_max;
            while (_left > 0) {
                const _n = rd.discard(.limited(@min(_left, 64 * 1024))) catch break;
                if (_n == 0) break;
                _left -= @min(_n, _left);
                const _t: i128 = @intCast(std.Io.Timestamp.now(_io, .awake).nanoseconds);
                if (_t - _t0 > _HTTP_DRAIN_NS) break;
            }
        }
        fn run(ctx: *@This()) void {
            defer std.heap.page_allocator.destroy(ctx);
            defer ctx.conn.close(_io);
            const _alloc = std.heap.page_allocator;
            var _srv_rbuf: [4096]u8 = undefined;
            var _srv_rd = ctx.conn.reader(_io, &_srv_rbuf);
            // Read request headers byte-by-byte until \r\n\r\n.
            var _hd: [16384]u8 = undefined;
            var _hl: usize = 0;
            var _hdr_done = false;
            while (_hl < _hd.len - 1) {
                const _b = _srv_rd.interface.takeByte() catch break;
                _hd[_hl] = _b;
                _hl += 1;
                if (_hl >= 4 and _hd[_hl-4] == '\r' and _hd[_hl-3] == '\n' and _hd[_hl-2] == '\r' and _hd[_hl-1] == '\n') { _hdr_done = true; break; }
            }
            // A header block that fills the buffer without ending used to be parsed AS IF it
            // were complete -- a truncated last header handed to the handler as real.
            if (!_hdr_done and _hl >= _hd.len - 1) { ctx.reject(&_srv_rd.interface, "431 Request Header Fields Too Large", _HTTP_MAX_BODY); return; }
            // BUG-735: a request the parser cannot read as the client sent it is answered 400
            // (or 501) and the handler is NOT called. Each case below used to reach the handler
            // with a value made up in its place: method "GET" and path "/" for a request line
            // that had none, an empty body for a Content-Length that did not parse, a short
            // body as if whole, a header value holding a bare line break.
            // A connection closed before it sent a byte is not a request: nothing to answer.
            if (_hl == 0) return;
            // The client stopped before the blank line that ends the headers: it closed, or it
            // ends lines with a bare LF, which this server does not accept (RFC 9112 2.2 lets a
            // server refuse it).
            if (!_hdr_done) { ctx.reject(&_srv_rd.interface, "400 Bad Request", 0); return; }
            const _head = _hd[0.._hl];
            // Every CR must start a CRLF and every LF end one. A bare LF inside a header value
            // reached `req.header()`, and a handler that echoed it into a response header wrote
            // a header line the CLIENT chose (BUG-736).
            if (!_http_crlf_only(_head)) { ctx.reject(&_srv_rd.interface, "400 Bad Request", _HTTP_MAX_BODY); return; }
            // The request line: exactly METHOD SP target SP HTTP/version.
            const _rl_end = std.mem.indexOf(u8, _head, "\r\n") orelse _hl;
            var _rp = std.mem.splitScalar(u8, _head[0.._rl_end], ' ');
            const _method = _rp.next() orelse "";
            const _raw_path = _rp.next() orelse "";
            const _version = _rp.next() orelse "";
            // The target is a path (`/...`), `*` (OPTIONS), or an absolute URL (what a client
            // sends to a proxy), and holds no control byte: `GET ?a=1` reached the handler with
            // path "" and a NUL in a path reached it whole.
            const _target_ok = _raw_path.len > 0 and !_http_has_ctl(_raw_path) and
                (_raw_path[0] == '/' or std.mem.eql(u8, _raw_path, "*") or
                 std.ascii.startsWithIgnoreCase(_raw_path, "http://") or std.ascii.startsWithIgnoreCase(_raw_path, "https://"));
            if (_rp.next() != null or !_http_is_token(_method) or !_target_ok or
                !std.mem.startsWith(u8, _version, "HTTP/"))
            {
                ctx.reject(&_srv_rd.interface, "400 Bad Request", _HTTP_MAX_BODY);
                return;
            }
            // Split ONCE at the first '?' and keep BOTH halves. This used to cut the
            // path and discard the remainder, so a handler could not reach `?q=` at all
            // -- which is why callers reached for `/search/{q}` path-param stand-ins.
            const _q_at = std.mem.indexOfScalar(u8, _raw_path, '?');
            const _path = if (_q_at) |_qi| _raw_path[0.._qi] else _raw_path;
            const _query = if (_q_at) |_qi| _raw_path[_qi + 1 ..] else "";
            // The header lines: each is `name: value` with a token name and no whitespace
            // before the colon (RFC 9112 5.1 says a server MUST refuse that with 400).
            // Content-Length is digits only -- `parseInt .. catch 0` read `12abc`, `-5` and an
            // overflow as 0 and dropped the body -- and two that disagree are refused (RFC 9112
            // 6.3). A transfer coding is not implemented, so its body would have been dropped
            // too: 501.
            var _cl: usize = 0;
            var _cl_seen = false;
            var _bad_hdr = false;
            var _has_te = false;
            var _hdr_it = std.mem.splitSequence(u8, _head, "\r\n");
            _ = _hdr_it.next();
            while (_hdr_it.next()) |_hl_| {
                if (_hl_.len == 0) break;
                const _cp = std.mem.indexOfScalar(u8, _hl_, ':') orelse { _bad_hdr = true; break; };
                const _hn = _hl_[0.._cp];
                if (!_http_is_token(_hn)) { _bad_hdr = true; break; }
                const _hv = std.mem.trim(u8, _hl_[_cp+1..], " \t");
                // RFC 9110 5.5: a field value holding NUL (CR and LF are refused above) is
                // refused, not handed on.
                if (std.mem.indexOfScalar(u8, _hv, 0) != null) { _bad_hdr = true; break; }
                if (std.ascii.eqlIgnoreCase(_hn, "content-length")) {
                    const _n = _http_parse_length(_hv) orelse { _bad_hdr = true; break; };
                    if (_cl_seen and _n != _cl) { _bad_hdr = true; break; }
                    _cl = _n;
                    _cl_seen = true;
                } else if (std.ascii.eqlIgnoreCase(_hn, "transfer-encoding")) {
                    _has_te = true;
                }
            }
            if (_bad_hdr) { ctx.reject(&_srv_rd.interface, "400 Bad Request", _HTTP_MAX_BODY); return; }
            if (_has_te) { ctx.reject(&_srv_rd.interface, "501 Not Implemented", _HTTP_MAX_BODY); return; }
            // BUG-699: the claimed length was allocated as given, so one request claiming
            // gigabytes panicked the process (OOM) before a byte of body arrived. Refused
            // with 413 without reading the body. A fixed limit (_HTTP_MAX_BODY); not settable.
            if (_cl > _HTTP_MAX_BODY) { ctx.reject(&_srv_rd.interface, "413 Content Too Large", @min(_cl, _HTTP_DRAIN_MAX)); return; }
            var _body: []const u8 = "";
            if (_cl > 0) {
                const _bb = _alloc.alloc(u8, _cl) catch @panic("OOM");
                var _bi: usize = 0;
                while (_bi < _cl) {
                    var _slices: [1][]u8 = .{_bb[_bi..]};
                    const _rn = _srv_rd.interface.readVec(&_slices) catch break;
                    if (_rn == 0) break;
                    _bi += _rn;
                }
                // The client closed before the body it announced was complete. Handing the
                // handler the part that came, as if whole, is a made-up body (BUG-735).
                if (_bi < _cl) { _alloc.free(_bb); ctx.reject(&_srv_rd.interface, "400 Bad Request", 0); return; }
                _body = _bb[0.._bi];
            }
            // The header lines, copied out of the stack buffer so `req.header()` stays valid.
            const _hdr_start = @min(_rl_end + 2, _hl);
            const _raw_hdrs = _alloc.dupe(u8, _head[_hdr_start.._hl]) catch @panic("OOM");
            const _req = HttpRequest{ .method = _method, .path = _path, .content = _body, .query = _query, ._raw_headers = _raw_hdrs };
            const _resp = ctx.handler_fn(_req);
            const _st: []const u8 = switch (_resp.status) {
                200 => "OK", 201 => "Created", 202 => "Accepted", 204 => "No Content",
                301 => "Moved Permanently", 302 => "Found", 303 => "See Other",
                304 => "Not Modified", 307 => "Temporary Redirect", 308 => "Permanent Redirect",
                400 => "Bad Request", 401 => "Unauthorized", 403 => "Forbidden",
                404 => "Not Found", 405 => "Method Not Allowed", 409 => "Conflict",
                410 => "Gone", 413 => "Content Too Large", 415 => "Unsupported Media Type",
                422 => "Unprocessable Content", 429 => "Too Many Requests",
                500 => "Internal Server Error", 501 => "Not Implemented", 503 => "Service Unavailable",
                else => "Unknown",
            };
            // BUG-698: the default Content-Type is sent only when the handler set none; a
            // handler's own `withHeader("Content-Type", ..)` used to go out as a SECOND line.
            // BUG-736: a header the handler set is written as given, so a name or value holding
            // CR or LF writes header lines nobody declared -- from a value echoed out of a
            // request, a header line the client chose. Checked before anything is sent: the
            // response is replaced by a 500 and stderr names the header. Not a panic (BUG-701).
            for (_resp.headers) |_kv| {
                if (_http_is_token(_kv[0]) and std.mem.indexOfAny(u8, _kv[1], "\r\n") == null) continue;
                _http_bad_resp_header(_kv[0], _http_is_token(_kv[0]));
                ctx.reject(&_srv_rd.interface, "500 Internal Server Error", 0);
                return;
            }
            var _has_ct = false;
            var _xh: std.ArrayList(u8) = .empty;
            for (_resp.headers) |_kv| {
                if (std.ascii.eqlIgnoreCase(_kv[0], "content-type")) _has_ct = true;
                _xh.appendSlice(_alloc, _kv[0]) catch {}; _xh.appendSlice(_alloc, ": ") catch {}; _xh.appendSlice(_alloc, _kv[1]) catch {}; _xh.appendSlice(_alloc, "\r\n") catch {};
            }
            const _ct_line: []const u8 = if (_has_ct) "" else "Content-Type: text/html; charset=utf-8\r\n";
            // A response to HEAD carries the headers a GET would get (Content-Length
            // included) and NO body: a client that reads one would take it as the start of
            // the next response.
            const _resp_body: []const u8 = if (std.mem.eql(u8, _method, "HEAD")) "" else _resp.text;
            const _out = std.fmt.allocPrint(_alloc,
                "HTTP/1.1 {d} {s}\r\n{s}Content-Length: {d}\r\nConnection: close\r\n{s}\r\n{s}",
                .{ _resp.status, _st, _ct_line, _resp.text.len, _xh.items, _resp_body }) catch @panic("OOM");
            var _srv_wbuf: [4096]u8 = undefined;
            var _srv_wr = ctx.conn.writer(_io, &_srv_wbuf);
            _srv_wr.interface.writeAll(_out) catch {};
            _srv_wr.interface.flush() catch {};
        }
    };
    const _alloc = std.heap.page_allocator;
    const _addr = _zbr_listen_addr(host, port, "Http.serve");
    // A restarted server (supervised or by hand) re-binds a port whose connections are in
    // TIME_WAIT; see `_zbr_listen_reuse`. Windows binds exclusively and needs no flag (BUG-727).
    var _srv = _zbr_listen(&_addr, _zbr_listen_reuse) catch |e| {
        if (supervised) {
            _ = _zbr_listen_report("Http.serve", host, port, e);
            _zbr_exit(_HTTP_SERVE_LISTEN_FAILED);
        }
        _zbr_listen_failed("Http.serve", host, port, e);
        return;
    };
    defer _srv.deinit(_io);
    while (true) {
        const _conn = _srv.accept(_io) catch continue;
        const _ctx = _alloc.create(_Ctx) catch { _conn.close(_io); continue; };
        _ctx.* = .{ .conn = _conn, .handler_fn = _fn };
        // BUG-687: detach, or the thread's handle outlives it -- one leaked handle per
        // accepted connection, for the life of the server (the old `_ =` discarded it).
        if (std.Thread.spawn(.{}, _Ctx.run, .{_ctx})) |_t| _t.detach() else |_| {
            _alloc.destroy(_ctx);
            _conn.close(_io);
        }
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// WebSocket (RFC 6455) — Ws.connect/send/recv/close + Ws.serve
// ─────────────────────────────────────────────────────────────────────────────
// RFC 6455 section 1.3: the accept key is base64(SHA-1(client key + this GUID)).
// Until BUG-611 (2026-10-21) the last two digits read 24, so every client that
// checks the accept value -- a browser, V's net.websocket -- refused a runtime
// server's handshake, and only the runtime's own client (which does not check)
// ever connected. Known answer: the sample key "dGhlIHNhbXBsZSBub25jZQ==" must
// yield "s3pPLMBiTxaQ9kYGzzhZRbK+xOo=".
pub const _WS_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11";
pub const _WS_TLS_BUF = std.crypto.tls.Client.min_buffer_len;

// Heap-allocated TLS state — must not move after _ws_tls_init() is called.
// Internal pointers: tls_client.input = &stream_reader.interface_state,
//                   tls_client.output = &stream_writer.interface.
pub const _WsTlsState = struct {
    stream: std.Io.net.Stream,
    stream_reader: std.Io.net.Stream.Reader,
    stream_writer: std.Io.net.Stream.Writer,
    tls_client: std.crypto.tls.Client,
    rbuf:     [_WS_TLS_BUF]u8,
    wbuf:     [_WS_TLS_BUF]u8,
    sock_rbuf: [4096]u8,
    sock_wbuf: [4096]u8,
};

// Plain-socket state for WebSocket — must live at a stable heap address
// so that the stream reader's @fieldParentPtr vtable calls remain valid.
pub const _WsPlain = struct {
    stream: std.Io.net.Stream,
    rbuf: [4096]u8,
    wbuf: [4096]u8,
    rd: std.Io.net.Stream.Reader,
    wr: std.Io.net.Stream.Writer,
};

pub const _WsConn = struct {
    impl: union(enum) {
        plain: _WsPlain,
        tls:   *_WsTlsState,
    },
    server_side: bool,
    // `close()` was called. Stays a plain bool: a host (the GameEngine's net_host.zig) sets
    // it to keep Ws.serve from closing after its handler. Every step of `_ws_close` after
    // this check is idempotent on its own (BUG-682), so two racing closes are harmless.
    closed: bool = false,
    // BUG-542: a close frame goes out at most once, and never after a read has shown the
    // peer gone. Without it a peer's close was answered by `_ws_recv` AND again by the
    // handler's `ws.close()` (or Ws.serve's fallback); the second write met a socket the
    // peer had already dropped, and on Windows std printed an "unexpected NTSTATUS" trace
    // (LOCAL_DISCONNECT / CONNECTION_ABORTED are unmapped) before our `catch {}` ran.
    // `closed` still means "the stream was closed" -- the two are different events.
    close_sent: std.atomic.Value(bool) = .init(false),
    // BUG-682: the socket HANDLE is closed only when no read can touch it. `close()` used
    // to close it under a reader blocked in `recv()` on another thread; on Windows the
    // reader then read a closed handle (an "unexpected NTSTATUS INVALID_HANDLE" trace) or
    // had its pending read cancelled, which std maps to `unreachable` (exit 3, silent:
    // Fable, GameEngine F65). Now `close()` sends the close frame and shuts down only the
    // SEND side; the reader sees the peer's answering close and returns nil; whoever
    // leaves last closes the handle. One word holds the reader count and two flags so
    // admitting a reader and closing the handle are mutually exclusive (a CAS each).
    ws_state: std.atomic.Value(u32) = .init(0),
    send_shut: std.atomic.Value(bool) = .init(false),

    const _WS_CLOSING: u32 = 1;
    const _WS_RELEASED: u32 = 2;
    const _WS_READER: u32 = 4;

    fn enterRead(self: *_WsConn) bool {
        var st = self.ws_state.load(.seq_cst);
        while (true) {
            if (st & _WS_RELEASED != 0) return false;
            st = self.ws_state.cmpxchgWeak(st, st + _WS_READER, .seq_cst, .seq_cst) orelse return true;
        }
    }

    fn exitRead(self: *_WsConn) void {
        _ = self.ws_state.fetchSub(_WS_READER, .seq_cst);
        self.tryRelease();
    }

    // Close the handle iff close was requested, no reader is in flight, and nobody has.
    fn tryRelease(self: *_WsConn) void {
        var st = self.ws_state.load(.seq_cst);
        while (true) {
            if (st & _WS_RELEASED != 0 or st & _WS_CLOSING == 0 or st >= _WS_READER) return;
            st = self.ws_state.cmpxchgWeak(st, st | _WS_RELEASED, .seq_cst, .seq_cst) orelse {
                self.closeStream();
                return;
            };
        }
    }

    fn requestRelease(self: *_WsConn) void {
        _ = self.ws_state.fetchOr(_WS_CLOSING, .seq_cst);
        self.tryRelease();
    }

    // Ws.serve, after the handler returned: the connection is about to be freed, so the
    // handle is closed now whatever is in flight (a host reading or sending on it from
    // another thread past that point is the host's bug -- QUICKSTART's Ws notes).
    fn forceRelease(self: *_WsConn) void {
        const st = self.ws_state.fetchOr(_WS_CLOSING | _WS_RELEASED, .seq_cst);
        if (st & _WS_RELEASED == 0) self.closeStream();
    }

    fn shutdownSend(self: *_WsConn) void {
        switch (self.impl) {
            .plain => |p| p.stream.shutdown(_io, .send) catch {},
            .tls   => |t| t.stream.shutdown(_io, .send) catch {},
        }
    }

    pub fn readExact(self: *_WsConn, buf: []u8) !void {
        if (!self.enterRead()) return error.ConnectionResetByPeer;
        defer self.exitRead();
        switch (self.impl) {
            .plain => |*p| {
                var remaining = buf;
                while (remaining.len > 0) {
                    var slices: [1][]u8 = .{remaining};
                    const n = p.rd.interface.readVec(&slices) catch return error.ConnectionResetByPeer;
                    remaining = remaining[n..];
                }
            },
            .tls => |t| {
                var slices: [1][]u8 = .{buf};
                t.tls_client.reader.readVecAll(&slices) catch return error.ConnectionResetByPeer;
            },
        }
    }

    pub fn writeAll(self: *_WsConn, buf: []const u8) !void {
        if (self.send_shut.load(.seq_cst)) return error.BrokenPipe;
        // BUG-684: a failed WRITE shows the peer gone as surely as a failed read, so it
        // stops later sends the same way. Without this a broadcast loop kept writing into
        // a reset socket until the reader thread's read failed (Fable: 1.6 extra failed
        // writes per abrupt departure, each one an NTSTATUS trace under Zig 0.16).
        errdefer self.close_sent.store(true, .seq_cst);
        switch (self.impl) {
            .plain => |*p| {
                p.wr.interface.writeAll(buf) catch return error.BrokenPipe;
                p.wr.interface.flush() catch return error.BrokenPipe;
            },
            .tls   => |t| {
                try t.tls_client.writer.writeAll(buf);
                try t.tls_client.writer.flush();
            },
        }
    }

    pub fn closeStream(self: *_WsConn) void {
        switch (self.impl) {
            .plain => |p| p.stream.close(_io),
            .tls   => |t| {
                t.tls_client.end() catch {};
                t.stream.close(_io);
                std.heap.page_allocator.destroy(t);
            },
        }
    }
};

pub fn _ws_tls_init(state: *_WsTlsState, stream: std.Io.net.Stream, host: []const u8) !void {
    state.stream = stream;
    state.stream_reader = stream.reader(_io, &state.sock_rbuf);
    state.stream_writer = stream.writer(_io, &state.sock_wbuf);
    var ca = std.crypto.Certificate.Bundle.empty;
    defer ca.deinit(std.heap.page_allocator);
    ca.rescan(std.heap.page_allocator, _io, std.Io.Timestamp.now(_io, .real)) catch {};
    // 0.16 TLS Options: `ca` became a tagged union whose `.bundle` variant carries the
    // allocator/io/lock alongside the bundle; `entropy` + `realtime_now` are now caller-
    // supplied. The bundle/lock/entropy are only read during the handshake (init), so
    // these locals are sufficient (matches the defer-deinit-after-init lifetime).
    var _ca_lock: std.Io.RwLock = .init;
    var _tls_entropy: [std.crypto.tls.Client.Options.entropy_len]u8 = undefined;
    _io.random(&_tls_entropy);
    state.tls_client = try std.crypto.tls.Client.init(
        &state.stream_reader.interface,
        &state.stream_writer.interface,
        .{
            .host        = .{ .explicit = host },
            .ca          = .{ .bundle = .{
                .gpa = std.heap.page_allocator,
                .io = _io,
                .lock = &_ca_lock,
                .bundle = &ca,
            } },
            .read_buffer = &state.rbuf,
            .write_buffer = &state.wbuf,
            .entropy = &_tls_entropy,
            .realtime_now = std.Io.Timestamp.now(_io, .real),
            .allow_truncation_attacks = true,
        },
    );
}

// The public form keeps its pre-BUG-682 signature: a host calls it as a statement (the
// GameEngine's NetHost.close sends only the close frame and lets the peer close).
pub fn _ws_send_close_frame(conn: *_WsConn) void {
    _ = _ws_send_close_frame_once(conn);
}

// True iff THIS call wrote the close frame; an atomic swap decides, so a reader answering
// the peer's close and a closer on another thread cannot both send one (BUG-682).
fn _ws_send_close_frame_once(conn: *_WsConn) bool {
    if (conn.close_sent.swap(true, .seq_cst)) return false;
    const close_code = [2]u8{ 0x03, 0xe8 }; // 1000 normal closure
    if (!conn.server_side) {
        var mk: [4]u8 = undefined;
        _io.randomSecure(&mk) catch @panic("entropy unavailable");
        const frame = [8]u8{ 0x88, 0x82, mk[0], mk[1], mk[2], mk[3],
            close_code[0] ^ mk[0], close_code[1] ^ mk[1] };
        conn.writeAll(&frame) catch {};
    } else {
        const frame = [4]u8{ 0x88, 0x02, close_code[0], close_code[1] };
        conn.writeAll(&frame) catch {};
    }
    return true;
}

pub fn _ws_send_pong(conn: *_WsConn, payload: []const u8) void {
    if (conn.close_sent.load(.seq_cst)) return; // BUG-684: nothing after the close handshake
    const plen: u8 = @intCast(@min(payload.len, 125));
    if (!conn.server_side) {
        var mk: [4]u8 = undefined;
        _io.randomSecure(&mk) catch @panic("entropy unavailable");
        const hdr = [6]u8{ 0x8a, 0x80 | plen, mk[0], mk[1], mk[2], mk[3] };
        conn.writeAll(&hdr) catch return;
        if (plen > 0) {
            const _pa = std.heap.page_allocator;
            const masked = _pa.alloc(u8, plen) catch return;
            defer _pa.free(masked);
            for (payload[0..plen], 0..) |b, i| masked[i] = b ^ mk[i % 4];
            conn.writeAll(masked) catch {};
        }
    } else {
        const hdr = [2]u8{ 0x8a, plen };
        conn.writeAll(&hdr) catch return;
        if (plen > 0) conn.writeAll(payload[0..plen]) catch {};
    }
}

pub fn _ws_connect(url: []const u8) ?*_WsConn {
    const _pa = std.heap.page_allocator;
    // Parse scheme
    const is_tls = std.mem.startsWith(u8, url, "wss://");
    const rest = if (is_tls) url[6..] else if (std.mem.startsWith(u8, url, "ws://")) url[5..] else return null;
    const default_port: u16 = if (is_tls) 443 else 80;
    // host[:port]/path
    const path_start = std.mem.indexOfScalar(u8, rest, '/') orelse rest.len;
    const host_port = rest[0..path_start];
    const path = if (path_start < rest.len) rest[path_start..] else "/";
    const host: []const u8 = if (std.mem.lastIndexOfScalar(u8, host_port, ':')) |c| host_port[0..c] else host_port;
    const port: u16 = if (std.mem.lastIndexOfScalar(u8, host_port, ':')) |c|
        std.fmt.parseInt(u16, host_port[c+1..], 10) catch default_port else default_port;

    // TCP connect
    const stream = blk: {
        if (std.Io.net.IpAddress.parse(host, port)) |addr| {
            break :blk addr.connect(_io, .{ .mode = .stream }) catch return null;
        } else |_| {}
        const hn = std.Io.net.HostName.init(host) catch return null;
        break :blk hn.connect(_io, port, .{ .mode = .stream }) catch return null;
    };
    const conn: *_WsConn = _pa.create(_WsConn) catch { stream.close(_io); return null; };

    if (is_tls) {
        const ts: *_WsTlsState = _pa.create(_WsTlsState) catch { stream.close(_io); _pa.destroy(conn); return null; };
        _ws_tls_init(ts, stream, host) catch { stream.close(_io); _pa.destroy(ts); _pa.destroy(conn); return null; };
        conn.* = .{ .impl = .{ .tls = ts }, .server_side = false };
    } else {
        // Initialize _WsPlain at its final heap address before setting up reader/writer,
        // because Stream.Reader/Writer use @fieldParentPtr and need a stable address.
        conn.* = .{ .impl = undefined, .server_side = false };
        conn.impl = .{ .plain = .{ .stream = stream, .rbuf = undefined, .wbuf = undefined, .rd = undefined, .wr = undefined } };
        conn.impl.plain.rd = conn.impl.plain.stream.reader(_io, &conn.impl.plain.rbuf);
        conn.impl.plain.wr = conn.impl.plain.stream.writer(_io, &conn.impl.plain.wbuf);
    }

    // Build WebSocket upgrade request
    var key_bytes: [16]u8 = undefined;
    _io.randomSecure(&key_bytes) catch @panic("entropy unavailable");
    var key_b64: [24]u8 = undefined;
    _ = std.base64.standard.Encoder.encode(&key_b64, &key_bytes);

    var req_buf: [1024]u8 = undefined;
    const req = std.fmt.bufPrint(&req_buf,
        "GET {s} HTTP/1.1\r\nHost: {s}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n" ++
        "Sec-WebSocket-Key: {s}\r\nSec-WebSocket-Version: 13\r\n\r\n",
        .{ path, host, key_b64 },
    ) catch { conn.closeStream(); _pa.destroy(conn); return null; };
    conn.writeAll(req) catch { conn.closeStream(); _pa.destroy(conn); return null; };

    // Read HTTP response until \r\n\r\n
    var resp_buf: [4096]u8 = undefined;
    var resp_len: usize = 0;
    while (resp_len + 1 < resp_buf.len) {
        var b: [1]u8 = undefined;
        conn.readExact(&b) catch break;
        resp_buf[resp_len] = b[0];
        resp_len += 1;
        if (resp_len >= 4 and
            resp_buf[resp_len-4] == '\r' and resp_buf[resp_len-3] == '\n' and
            resp_buf[resp_len-2] == '\r' and resp_buf[resp_len-1] == '\n') break;
    }
    if (!std.mem.startsWith(u8, resp_buf[0..resp_len], "HTTP/1.1 101") and
        !std.mem.startsWith(u8, resp_buf[0..resp_len], "HTTP/1.0 101")) {
        conn.closeStream();
        _pa.destroy(conn);
        return null;
    }
    return conn;
}

pub fn _ws_send(conn: *_WsConn, msg: []const u8) void {
    // BUG-684: no data after the close handshake began (RFC 6455 5.5.1: after a Close frame
    // an endpoint MUST NOT send data) or after a read showed the peer gone. A server
    // broadcasting to a departing client kept writing into the dying socket; each write
    // failed, and under Zig 0.16 each failure printed an "unexpected NTSTATUS" trace.
    if (conn.close_sent.load(.seq_cst)) return;
    const len = msg.len;
    var hdr: [14]u8 = undefined;
    hdr[0] = 0x81; // FIN=1, opcode=1 (text)
    var h: usize = 1;
    const mask_bit: u8 = if (!conn.server_side) 0x80 else 0x00;
    if (len <= 125) {
        hdr[h] = mask_bit | @as(u8, @intCast(len)); h += 1;
    } else if (len <= 0xffff) {
        hdr[h] = mask_bit | 126; h += 1;
        hdr[h] = @intCast(len >> 8); h += 1;
        hdr[h] = @intCast(len & 0xff); h += 1;
    } else {
        hdr[h] = mask_bit | 127; h += 1;
        const l64: u64 = @intCast(len);
        var s: u6 = 56;
        while (true) { hdr[h] = @intCast((l64 >> s) & 0xff); h += 1; if (s == 0) break; s -= 8; }
    }
    if (!conn.server_side) {
        var mk: [4]u8 = undefined;
        _io.randomSecure(&mk) catch @panic("entropy unavailable");
        hdr[h] = mk[0]; h += 1; hdr[h] = mk[1]; h += 1;
        hdr[h] = mk[2]; h += 1; hdr[h] = mk[3]; h += 1;
        conn.writeAll(hdr[0..h]) catch return;
        // Write masked payload in 4096-byte chunks (no heap alloc needed)
        var i: usize = 0;
        while (i < len) {
            const end = @min(i + 4096, len);
            var chunk: [4096]u8 = undefined;
            for (msg[i..end], 0..) |b, j| chunk[j] = b ^ mk[(i + j) % 4];
            conn.writeAll(chunk[0..end - i]) catch return;
            i = end;
        }
    } else {
        conn.writeAll(hdr[0..h]) catch return;
        conn.writeAll(msg) catch return;
    }
}

pub fn _ws_recv(conn: *_WsConn, alloc: std.mem.Allocator) ?[]const u8 {
    var msg: std.ArrayList(u8) = .empty;
    defer msg.deinit(alloc);
    while (true) {
        var hdr2: [2]u8 = undefined;
        conn.readExact(&hdr2) catch { conn.close_sent.store(true, .seq_cst); return null; };
        const fin     = (hdr2[0] & 0x80) != 0;
        const opcode  = hdr2[0] & 0x0f;
        const has_mask = (hdr2[1] & 0x80) != 0;
        var plen: u64 = hdr2[1] & 0x7f;
        if (plen == 126) {
            var ext2: [2]u8 = undefined;
            conn.readExact(&ext2) catch { conn.close_sent.store(true, .seq_cst); return null; };
            plen = (@as(u64, ext2[0]) << 8) | ext2[1];
        } else if (plen == 127) {
            var ext8: [8]u8 = undefined;
            conn.readExact(&ext8) catch { conn.close_sent.store(true, .seq_cst); return null; };
            plen = 0;
            for (ext8) |b| plen = (plen << 8) | b;
        }
        var mk: [4]u8 = .{ 0, 0, 0, 0 };
        if (has_mask) conn.readExact(&mk) catch { conn.close_sent.store(true, .seq_cst); return null; };
        // Read payload (cap at 64 MiB)
        const safe: usize = @intCast(@min(plen, 64 * 1024 * 1024));
        const payload = alloc.alloc(u8, safe) catch return null;
        defer alloc.free(payload);
        conn.readExact(payload) catch { conn.close_sent.store(true, .seq_cst); return null; };
        if (has_mask) { for (payload, 0..) |*b, i| { b.* = b.* ^ mk[i % 4]; } }
        switch (opcode) {
            0, 1, 2 => {
                msg.appendSlice(alloc, payload) catch return null;
                if (fin) return msg.toOwnedSlice(alloc) catch null;
            },
            8  => { _ws_send_close_frame(conn); return null; },
            9  => _ws_send_pong(conn, payload),
            0xa => {}, // pong — ignore
            else => return null,
        }
    }
}

pub fn _ws_close(conn: *_WsConn) void {
    if (conn.closed) return;
    conn.closed = true;
    // The OS-level shutdown (a FIN to the peer) only when a reader is in flight -- the case
    // it exists for -- and only when THIS close started the closing handshake. Otherwise
    // the handle is closed below exactly as before BUG-682: a shutdown on a socket the peer
    // already dropped makes Windows report CONNECTION_RESET, which std prints as an
    // "unexpected NTSTATUS" trace (BUG-542's shape; ws_echo_test showed it 4 of 15 runs).
    const started = _ws_send_close_frame_once(conn);
    conn.send_shut.store(true, .seq_cst);
    if (started and conn.ws_state.load(.seq_cst) >= _WsConn._WS_READER) conn.shutdownSend();
    conn.requestRelease();
    // WsConn struct itself not freed here — OK for arena-allocator model
}

// Supports both void-returning and anyerror!void-returning handlers by coercing
// via an anyerror!void wrapper, which lets a void return succeed silently.
pub inline fn _ws_invoke(h: anytype, ws: *_WsConn) void {
    const _Wrap = struct {
        fn call(hh: @TypeOf(h), wws: *_WsConn) anyerror!void { return hh(wws); }
    };
    _Wrap.call(h, ws) catch |e| std.debug.print("Ws.serve: handler error: {s}\n", .{@errorName(e)});
}

// Ws.serve(port, handler, host: "127.0.0.1") — plain TCP; use a reverse proxy for wss://.
// BUG-719: `host` is the third parameter (hosts that call this directly pass it).
pub fn _ws_serve(port_in: i64, handler: anytype, host: []const u8) void {
    const port = _zbr_port(port_in, "Ws.serve") orelse return;
    const _HFn = *const fn(*_WsConn) void;
    const _fn: _HFn = handler;
    const _Ctx = struct {
        conn: std.Io.net.Stream,
        handler_fn: _HFn,
        fn run(ctx: *@This()) void {
            const _pa = std.heap.page_allocator;
            defer _pa.destroy(ctx);
            // Read HTTP upgrade headers byte-by-byte
            var hdr_rbuf: [64]u8 = undefined;
            var hdr_rd = ctx.conn.reader(_io, &hdr_rbuf);
            var hdr_buf: [8192]u8 = undefined;
            var hdr_len: usize = 0;
            while (hdr_len + 1 < hdr_buf.len) {
                const b = hdr_rd.interface.takeByte() catch break;
                hdr_buf[hdr_len] = b; hdr_len += 1;
                if (hdr_len >= 4 and
                    hdr_buf[hdr_len-4] == '\r' and hdr_buf[hdr_len-3] == '\n' and
                    hdr_buf[hdr_len-2] == '\r' and hdr_buf[hdr_len-1] == '\n') break;
            }
            const headers = hdr_buf[0..hdr_len];
            // Extract Sec-WebSocket-Key
            const key_marker = "Sec-WebSocket-Key: ";
            const k0 = std.ascii.findIgnoreCase(headers, key_marker) orelse { ctx.conn.close(_io); return; };
            const k1 = k0 + key_marker.len;
            const k2 = std.mem.indexOfScalarPos(u8, headers, k1, '\r') orelse { ctx.conn.close(_io); return; };
            const client_key = headers[k1..k2];
            // Compute Sec-WebSocket-Accept = base64(SHA1(key + GUID))
            var sha = std.crypto.hash.Sha1.init(.{});
            sha.update(client_key);
            sha.update(_WS_GUID);
            var hash_out: [20]u8 = undefined;
            sha.final(&hash_out);
            var accept_buf: [28]u8 = undefined;
            _ = std.base64.standard.Encoder.encode(&accept_buf, &hash_out);
            // Send 101 response
            var resp_buf: [256]u8 = undefined;
            const resp = std.fmt.bufPrint(&resp_buf,
                "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: {s}\r\n\r\n",
                .{accept_buf},
            ) catch { ctx.conn.close(_io); return; };
            {
                var wr_wbuf: [512]u8 = undefined;
                var wr = ctx.conn.writer(_io, &wr_wbuf);
                wr.interface.writeAll(resp) catch { ctx.conn.close(_io); return; };
                wr.interface.flush() catch { ctx.conn.close(_io); return; };
            }
            // Create WsConn and call handler
            const ws: *_WsConn = _pa.create(_WsConn) catch { ctx.conn.close(_io); return; };
            defer _pa.destroy(ws);
            ws.* = .{ .impl = undefined, .server_side = true };
            ws.impl = .{ .plain = .{ .stream = ctx.conn, .rbuf = undefined, .wbuf = undefined, .rd = undefined, .wr = undefined } };
            ws.impl.plain.rd = ws.impl.plain.stream.reader(_io, &ws.impl.plain.rbuf);
            ws.impl.plain.wr = ws.impl.plain.stream.writer(_io, &ws.impl.plain.wbuf);
            _ws_invoke(ctx.handler_fn, ws);
            // Close if handler didn't (or errored out)
            _ws_close(ws);
            ws.forceRelease();
        }
    };
    const _pa = std.heap.page_allocator;
    const _waddr = _zbr_listen_addr(host, port, "Ws.serve");
    var _srv = _zbr_listen(&_waddr, _zbr_listen_reuse) catch |e| {
        _zbr_listen_failed("Ws.serve", host, port, e);
        return;
    };
    defer _srv.deinit(_io);
    while (true) {
        const _c = _srv.accept(_io) catch continue;
        const _ctx = _pa.create(_Ctx) catch { _c.close(_io); continue; };
        _ctx.* = .{ .conn = _c, .handler_fn = _fn };
        // BUG-687: detach, or the thread's handle outlives it -- one leaked handle per
        // accepted connection, for the life of the server (the old `_ =` discarded it).
        if (std.Thread.spawn(.{}, _Ctx.run, .{_ctx})) |_t| _t.detach() else |_| { _pa.destroy(_ctx); _c.close(_io); }
    }
}

pub const _CsvTable = struct { rows: []const []const []const u8 };
// GH-159: (1) in `.s` a row that already has a field stands after a comma, so a line end
// there closes an EMPTY field first, as the end of the text always did ("a,\nb" read as
// [a][b], and a row the writer wrote with an empty last field did not read back). (2) a
// character after a closing quote joins the SAME field and the field goes on bare, as
// Python's csv reader has it (it was dropped, and the quoted text joined the next field
// behind an empty one: "ab"c,d read as ["", "abd"]).
pub fn _csv_parse(src: []const u8) _CsvTable {
    const _pa = std.heap.page_allocator;
    var _rows: std.ArrayList([]const []const u8) = .empty;
    var _row:  std.ArrayList([]const u8) = .empty;
    var _f:    std.ArrayList(u8) = .empty;
    const _St = enum { s, fld, q, aq };
    var _st: _St = .s;
    for (src) |c| {
        switch (_st) {
            .s => switch (c) {
                '"'  => { _st = .q; },
                ','  => { _row.append(_pa, "") catch {}; },
                '\r' => {},
                '\n' => { if (_row.items.len > 0) { _row.append(_pa, "") catch {}; _rows.append(_pa, _row.toOwnedSlice(_pa) catch &.{}) catch {}; _row = .empty; } },
                else => { _f.append(_pa, c) catch {}; _st = .fld; },
            },
            .fld => switch (c) {
                ',' => { _row.append(_pa, _f.toOwnedSlice(_pa) catch "") catch {}; _f = .empty; _st = .s; },
                '\r' => {},
                '\n' => { _row.append(_pa, _f.toOwnedSlice(_pa) catch "") catch {}; _f = .empty; _rows.append(_pa, _row.toOwnedSlice(_pa) catch &.{}) catch {}; _row = .empty; _st = .s; },
                else => { _f.append(_pa, c) catch {}; },
            },
            .q  => switch (c) {
                '"'  => { _st = .aq; },
                else => { _f.append(_pa, c) catch {}; },
            },
            .aq => switch (c) {
                '"' => { _f.append(_pa, '"') catch {}; _st = .q; },
                ',' => { _row.append(_pa, _f.toOwnedSlice(_pa) catch "") catch {}; _f = .empty; _st = .s; },
                '\r' => {},
                '\n' => { _row.append(_pa, _f.toOwnedSlice(_pa) catch "") catch {}; _f = .empty; _rows.append(_pa, _row.toOwnedSlice(_pa) catch &.{}) catch {}; _row = .empty; _st = .s; },
                else => { _f.append(_pa, c) catch {}; _st = .fld; },
            },
        }
    }
    if (_st == .fld or _st == .aq or _st == .q) {
        _row.append(_pa, _f.toOwnedSlice(_pa) catch "") catch {};
    } else if (_st == .s and _row.items.len > 0) {
        _row.append(_pa, "") catch {};
    }
    if (_row.items.len > 0) _rows.append(_pa, _row.toOwnedSlice(_pa) catch &.{}) catch {};
    return .{ .rows = _rows.toOwnedSlice(_pa) catch &.{} };
}
pub fn _csv_parse_file(path: []const u8) _CsvTable {
    const src = std.Io.Dir.cwd().readFileAlloc(_io, path, std.heap.page_allocator, .unlimited) catch return .{ .rows = &.{} };
    return _csv_parse(src);
}
pub fn _csv_row_count(t: _CsvTable) i64 { return @as(i64, @intCast(t.rows.len)); }
pub fn _csv_col_count(t: _CsvTable) i64 { return if (t.rows.len > 0) @as(i64, @intCast(t.rows[0].len)) else 0; }
// BUG-757: a List handed to the program is the program's: its storage comes from `_allocator`
// (a host's allocator in --library-mode), as every other List-returning helper's does. These
// four, `_json_keys` and `_regex_find_all` / `_regex_split` built it on page_allocator, so the
// program's first `add` freed a page block through `_allocator` ("Invalid free" under a
// host's DebugAllocator); and CSV's `catch {}` returned a SHORTER row on allocation failure.
pub fn _csv_header(t: _CsvTable) _ZbrList([]const u8) {
    var _r = _zbr_new(_ZbrList([]const u8));
    if (t.rows.len > 0) for (t.rows[0]) |f| _r.append(_allocator, f) catch @panic("OOM");
    return _r;
}
pub fn _csv_row(t: _CsvTable, n: i64) _ZbrList([]const u8) {
    var _r = _zbr_new(_ZbrList([]const u8));
    const _i: usize = @intCast(@max(0, n));
    if (_i < t.rows.len) for (t.rows[_i]) |f| _r.append(_allocator, f) catch @panic("OOM");
    return _r;
}
pub fn _csv_rows(t: _CsvTable) _ZbrList(_ZbrList([]const u8)) {
    var _out = _zbr_new(_ZbrList(_ZbrList([]const u8)));
    for (t.rows) |row| { var _r = _zbr_new(_ZbrList([]const u8)); for (row) |f| _r.append(_allocator, f) catch @panic("OOM"); _out.append(_allocator, _r) catch @panic("OOM"); }
    return _out;
}
pub fn _csv_data_rows(t: _CsvTable) _ZbrList(_ZbrList([]const u8)) {
    var _out = _zbr_new(_ZbrList(_ZbrList([]const u8)));
    const _s: usize = if (t.rows.len > 0) 1 else 0;
    for (t.rows[_s..]) |row| { var _r = _zbr_new(_ZbrList([]const u8)); for (row) |f| _r.append(_allocator, f) catch @panic("OOM"); _out.append(_allocator, _r) catch @panic("OOM"); }
    return _out;
}
pub fn _csv_get(t: _CsvTable, row: anytype, col: []const u8) []const u8 {
    if (t.rows.len == 0) return "";
    for (t.rows[0], 0..) |h, i| { if (std.mem.eql(u8, h, col)) return if (i < row.items.len) row.items[i] else ""; }
    return "";
}
// BUG-541: a CsvWriter is a REFERENCE, as a StringBuilder is (BUG-501 1d, §6 decision 4):
// a builder is mutable and readers expect an object. As a value, `var b = a; b.writeRow(r)`
// wrote into a copy `a` never saw, and a `CsvWriter` parameter was `*const` in zig.
pub const _CsvWriterState = struct { buf: std.ArrayList(u8) };
pub const _CsvWriter = *_CsvWriterState;
// BUG-242. `.buf = .{}` predates the Zig 0.16 unmanaged-ArrayList migration: the struct
// literal no longer fills `capacity`, so this failed to compile with "missing struct
// field: capacity". Nothing noticed because no program could reach the CsvWriter path at
// all — the selfhost never emitted a constructor for it.
pub fn _csv_writer_init() _CsvWriter {
    const p = _allocator.create(_CsvWriterState) catch @panic("OOM");
    p.* = .{ .buf = .empty };
    return p;
}
pub fn _csv_write_row(w: _CsvWriter, row: anytype) void {
    const _pa = std.heap.page_allocator;
    for (row.items, 0..) |field, i| {
        if (i > 0) w.buf.append(_pa, ',') catch {};
        const _nq = std.mem.indexOfAny(u8, field, ",\"\r\n") != null;
        if (_nq) {
            w.buf.append(_pa, '"') catch {};
            for (field) |c| { if (c == '"') w.buf.append(_pa, '"') catch {}; w.buf.append(_pa, c) catch {}; }
            w.buf.append(_pa, '"') catch {};
        } else { w.buf.appendSlice(_pa, field) catch {}; }
    }
    w.buf.appendSlice(_pa, "\r\n") catch {};
}
pub fn _csv_build(w: _CsvWriter) []const u8 { return w.buf.items; }
pub const TcpConn = struct { stream: std.Io.net.Stream };
// BUG-303: is this callback DIRECTLY callable -- a function, or a pointer to one?
//
// Every dual-dispatch site in this runtime asks "plain fn, or closure struct with .call?"
// and they all used to ask it by comparing typeInfo against the fn tag. That is true for a
// function VALUE and FALSE for a POINTER to one, so a callback arriving as
// `*const fn(Gui) void` fell through to the `.call` branch and failed to compile:
//
//   error: no field or member function named 'call' in 'fn (zebra_rt.GuiContext) void'
//
// -- and note the error names the POINTEE, which is the tell.
//
// Zebra emitted exactly that pointer shape for a lambda WITH A CAPTURE BLOCK until
// 2026-09-30 (a thunk table of `*const fn(...)`; a sig is a `_ZbrFn` fat pointer now, and
// the struct consumers take the closure struct itself). A capture-free lambda emits a
// closure struct and a top-level `def` emits a function value, and both of those already
// worked -- which is why `examples/counter.zbr` was fine while `examples/panel_smoke.zbr`
// was not.
//
// Widened at every site rather than patched at the failing one: this predicate is a strict
// superset of the old one, so it can only turn a compile error into a working call, never
// the reverse.
inline fn _zbr_is_fnlike(comptime T: type) bool {
    const _i = @typeInfo(T);
    if (_i == .@"fn") return true;
    if (_i == .pointer) return @typeInfo(_i.pointer.child) == .@"fn";
    return false;
}

// A `sig` value (and `def(P): R`) is a FAT POINTER: a context plus a function that
// takes it (2026-09-30, BUG-491/492/493). It used to be a bare `*const fn`, which
// carries no context, so a capturing closure reached a sig slot only through a static
// pool of 64 trampolines per call site (BUG-492: the 65th connection panicked), and
// only when the closure was written INLINE at the call (BUG-491: a factory's closure
// was refused; BUG-493: a hoisted receiver lost the rewrite).
//
// `_ZbrFn(fn(P...) R)` is memoized by Zig, so two sigs with the same signature -- and a
// sig and a `def(P): R` -- are the SAME type, exactly as two `*const fn` were.
// `from` is the one conversion, applied where a value flows INTO a sig slot (codegen
// emits it as the decl literal `.from(x)`, so the slot's type is the target):
//   a sig already            -> itself
//   a function (comptime)    -> no context; the adapter calls it directly
//   a pointer to a function  -> the pointer is the context
//   a closure struct (.call) -> a heap copy is the context (`_allocator`, the same
//                               lifetime the thunk pool's copies had, with no pool)
pub fn _ZbrFn(comptime F: type) type {
    const I = @typeInfo(F).@"fn";
    const R = I.return_type.?;
    const Args = std.meta.ArgsTuple(F);
    return struct {
        const Self = @This();
        ctx: ?*anyopaque,
        f: *const fn (?*anyopaque, Args) R,
        pub const call = switch (_zbr_fn_info_arity(I)) {
            0 => struct { fn c(self: Self) R { return self.f(self.ctx, .{}); } }.c,
            1 => struct { fn c(self: Self, a0: _zbr_fn_info_param(I, 0)) R { return self.f(self.ctx, .{a0}); } }.c,
            2 => struct { fn c(self: Self, a0: _zbr_fn_info_param(I, 0), a1: _zbr_fn_info_param(I, 1)) R { return self.f(self.ctx, .{ a0, a1 }); } }.c,
            3 => struct { fn c(self: Self, a0: _zbr_fn_info_param(I, 0), a1: _zbr_fn_info_param(I, 1), a2: _zbr_fn_info_param(I, 2)) R { return self.f(self.ctx, .{ a0, a1, a2 }); } }.c,
            4 => struct { fn c(self: Self, a0: _zbr_fn_info_param(I, 0), a1: _zbr_fn_info_param(I, 1), a2: _zbr_fn_info_param(I, 2), a3: _zbr_fn_info_param(I, 3)) R { return self.f(self.ctx, .{ a0, a1, a2, a3 }); } }.c,
            5 => struct { fn c(self: Self, a0: _zbr_fn_info_param(I, 0), a1: _zbr_fn_info_param(I, 1), a2: _zbr_fn_info_param(I, 2), a3: _zbr_fn_info_param(I, 3), a4: _zbr_fn_info_param(I, 4)) R { return self.f(self.ctx, .{ a0, a1, a2, a3, a4 }); } }.c,
            6 => struct { fn c(self: Self, a0: _zbr_fn_info_param(I, 0), a1: _zbr_fn_info_param(I, 1), a2: _zbr_fn_info_param(I, 2), a3: _zbr_fn_info_param(I, 3), a4: _zbr_fn_info_param(I, 4), a5: _zbr_fn_info_param(I, 5)) R { return self.f(self.ctx, .{ a0, a1, a2, a3, a4, a5 }); } }.c,
            7 => struct { fn c(self: Self, a0: _zbr_fn_info_param(I, 0), a1: _zbr_fn_info_param(I, 1), a2: _zbr_fn_info_param(I, 2), a3: _zbr_fn_info_param(I, 3), a4: _zbr_fn_info_param(I, 4), a5: _zbr_fn_info_param(I, 5), a6: _zbr_fn_info_param(I, 6)) R { return self.f(self.ctx, .{ a0, a1, a2, a3, a4, a5, a6 }); } }.c,
            8 => struct { fn c(self: Self, a0: _zbr_fn_info_param(I, 0), a1: _zbr_fn_info_param(I, 1), a2: _zbr_fn_info_param(I, 2), a3: _zbr_fn_info_param(I, 3), a4: _zbr_fn_info_param(I, 4), a5: _zbr_fn_info_param(I, 5), a6: _zbr_fn_info_param(I, 6), a7: _zbr_fn_info_param(I, 7)) R { return self.f(self.ctx, .{ a0, a1, a2, a3, a4, a5, a6, a7 }); } }.c,
            else => @compileError("a sig takes at most 8 parameters"),
        };
        pub fn from(v: anytype) Self {
            const T = @TypeOf(v);
            if (T == Self) return v;
            switch (@typeInfo(T)) {
                .@"fn" => return .{ .ctx = null, .f = struct {
                    fn e(_: ?*anyopaque, a: Args) R {
                        return @call(.auto, v, a);
                    }
                }.e },
                .pointer => |pi| {
                    if (@typeInfo(pi.child) != .@"fn") @compileError("not a function or closure: " ++ @typeName(T));
                    return .{ .ctx = @ptrCast(@constCast(v)), .f = struct {
                        fn e(ctx: ?*anyopaque, a: Args) R {
                            const fp: T = @ptrCast(ctx.?);
                            return @call(.auto, fp, a);
                        }
                    }.e };
                },
                .@"struct" => {
                    if (!@hasDecl(T, "call")) @compileError("not a function or closure: " ++ @typeName(T));
                    const by_val = _zbr_fn_info_param(@typeInfo(@TypeOf(T.call)).@"fn", 0) == T;
                    if (@sizeOf(T) == 0) return .{ .ctx = null, .f = struct {
                        fn e(_: ?*anyopaque, a: Args) R {
                            var c: T = undefined;
                            return if (by_val) @call(.auto, T.call, .{c} ++ a) else @call(.auto, T.call, .{&c} ++ a);
                        }
                    }.e };
                    const p = _allocator.create(T) catch @panic("OOM");
                    p.* = v;
                    return .{ .ctx = @ptrCast(p), .f = struct {
                        fn e(ctx: ?*anyopaque, a: Args) R {
                            const c: *T = @ptrCast(@alignCast(ctx.?));
                            return if (by_val) @call(.auto, T.call, .{c.*} ++ a) else @call(.auto, T.call, .{c} ++ a);
                        }
                    }.e };
                },
                else => @compileError("not a function or closure: " ++ @typeName(T)),
            }
        }
        // A BORROWED closure: `p` points at a caller-stack copy that outlives the call,
        // because the callee's parameter never escapes its body (codegen proves that,
        // nameEscapes). No allocation -- a closure passed to such a function in a loop
        // used to grow the arena by its capture size on every call.
        pub fn fromRef(p: anytype) Self {
            const T = @typeInfo(@TypeOf(p)).pointer.child;
            if (@typeInfo(T) != .@"struct" or !@hasDecl(T, "call")) return from(p.*);
            const by_val = _zbr_fn_info_param(@typeInfo(@TypeOf(T.call)).@"fn", 0) == T;
            if (@sizeOf(T) == 0) return from(p.*);
            return .{ .ctx = @ptrCast(p), .f = struct {
                fn e(ctx: ?*anyopaque, a: Args) R {
                    const c: *T = @ptrCast(@alignCast(ctx.?));
                    return if (by_val) @call(.auto, T.call, .{c.*} ++ a) else @call(.auto, T.call, .{c} ++ a);
                }
            }.e };
        }
    };
}

// BUG-596: a METHOD used as a value -- `c.bump`, `xs.map(p.score)` -- bound to its receiver
// (Sean, 2026-10-16: supported, not refused; "refusing would not be good for any functional
// approaches"). The receiver is a class instance, a pointer, so the binding refers to the
// object (by reference). `call`'s parameters are the method's after `self`, read by
// reflection, so codegen spells nothing about the method and a used module's class binds
// the same way. A sig slot takes it through `_ZbrFn.from` (a struct with `.call`); an
// untyped local is called through `_zbr_invoke`.
pub fn _ZbrBound(comptime Recv: type, comptime name: []const u8) type {
    const Base = switch (@typeInfo(Recv)) {
        .pointer => |pi| pi.child,
        else => Recv,
    };
    const I = @typeInfo(@TypeOf(@field(Base, name))).@"fn";
    const R = I.return_type.?;
    const P = struct {
        fn at(comptime k: usize) type {
            return _zbr_fn_info_param(I, k + 1);
        }
    };
    return switch (_zbr_fn_info_arity(I) - 1) {   // dual-version: 0.17 has `param_types`, not `params`
        0 => struct { recv: Recv, pub fn call(self: @This()) R { return @field(Base, name)(self.recv); } },
        1 => struct { recv: Recv, pub fn call(self: @This(), a0: P.at(0)) R { return @field(Base, name)(self.recv, a0); } },
        2 => struct { recv: Recv, pub fn call(self: @This(), a0: P.at(0), a1: P.at(1)) R { return @field(Base, name)(self.recv, a0, a1); } },
        3 => struct { recv: Recv, pub fn call(self: @This(), a0: P.at(0), a1: P.at(1), a2: P.at(2)) R { return @field(Base, name)(self.recv, a0, a1, a2); } },
        4 => struct { recv: Recv, pub fn call(self: @This(), a0: P.at(0), a1: P.at(1), a2: P.at(2), a3: P.at(3)) R { return @field(Base, name)(self.recv, a0, a1, a2, a3); } },
        5 => struct { recv: Recv, pub fn call(self: @This(), a0: P.at(0), a1: P.at(1), a2: P.at(2), a3: P.at(3), a4: P.at(4)) R { return @field(Base, name)(self.recv, a0, a1, a2, a3, a4); } },
        6 => struct { recv: Recv, pub fn call(self: @This(), a0: P.at(0), a1: P.at(1), a2: P.at(2), a3: P.at(3), a4: P.at(4), a5: P.at(5)) R { return @field(Base, name)(self.recv, a0, a1, a2, a3, a4, a5); } },
        else => @compileError("a bound method takes at most 6 parameters: " ++ name),
    };
}
// A class receiver is a reference: a method that does not mutate gets a `*const` self in
// the emit, but the bound call may reach one that does, so the binding holds `*T`.
pub fn _ZbrBindRecv(comptime T: type) type {
    // A STRUCT receiver must arrive as a pointer -- its variable's cell (BUG-596). A struct
    // VALUE here would bind a copy: compiles, runs, and prints stale numbers. Refused instead.
    return switch (@typeInfo(T)) {
        .pointer => |pi| *pi.child,
        .@"struct" => @compileError("internal: a struct method bound by value would bind a copy (BUG-596): " ++ @typeName(T)),
        else => T,
    };
}
pub fn _zbr_bind(recv: anytype, comptime name: []const u8) _ZbrBound(_ZbrBindRecv(@TypeOf(recv)), name) {
    return .{ .recv = if (comptime @typeInfo(@TypeOf(recv)) == .pointer) @constCast(recv) else recv };
}

// BUG-479: `==` between strings where either side is `str?`. Nil never equals a value
// and nil equals nil (Python's answer); `std.mem.eql` on an optional did not compile.
pub fn _zbr_str_opt_eq(a: anytype, b: anytype) bool {
    const A = @TypeOf(a);
    const B = @TypeOf(b);
    if (@typeInfo(A) == .optional) {
        if (a) |av| return _zbr_str_opt_eq(av, b);
        if (@typeInfo(B) == .optional) return b == null;
        return false;
    }
    if (@typeInfo(B) == .optional) {
        if (b) |bv| return std.mem.eql(u8, a, bv);
        return false;
    }
    return std.mem.eql(u8, a, b);
}

// Calling a callable VALUE -- a local, parameter or field holding a sig, a closure or a
// function pointer. One emit for all three: codegen does not have to know which it holds.
pub fn _ZbrInvokeRet(comptime T: type) type {
    const i = @typeInfo(T);
    if (i == .@"fn") return i.@"fn".return_type.?;
    if (i == .pointer) return @typeInfo(i.pointer.child).@"fn".return_type.?;
    return @typeInfo(@TypeOf(T.call)).@"fn".return_type.?;
}
pub inline fn _zbr_invoke(fp: anytype, args: anytype) _ZbrInvokeRet(@TypeOf(fp.*)) {
    const T = @TypeOf(fp.*);
    if (comptime _zbr_is_fnlike(T)) return @call(.auto, fp.*, args);
    if (comptime _zbr_fn_info_param(@typeInfo(@TypeOf(T.call)).@"fn", 0) == T) return @call(.auto, T.call, .{fp.*} ++ args);
    return @call(.auto, T.call, .{fp} ++ args);
}

pub fn _tcp_connect(host: []const u8, port_in: i64) ?TcpConn {
    const port = _zbr_port(port_in, "Tcp.connect") orelse return null;
    const stream = blk: {
        if (std.Io.net.IpAddress.parse(host, port)) |addr| {
            break :blk addr.connect(_io, .{ .mode = .stream }) catch return null;
        } else |_| {}
        const hn = std.Io.net.HostName.init(host) catch return null;
        break :blk hn.connect(_io, port, .{ .mode = .stream }) catch return null;
    };
    return .{ .stream = stream };
}
// BUG-715: a failed write is DROPPED, never a panic. The peer decides when a write fails
// (it left, or reset), and `Tcp.serve` runs every handler inside the server process, so the
// old `@panic` let any client end a server by connecting, sending, and leaving before the
// reply. The caller learns the connection is gone the way it learns of a close: the next
// `read()` returns "". Http.serve's own writes have always been `catch {}` for this reason.
pub fn _tcp_write(conn: TcpConn, data: []const u8) void {
    var _wb: [4096]u8 = undefined;
    var _wt = conn.stream.writer(_io, &_wb);
    _wt.interface.writeAll(data) catch return;
    _wt.interface.flush() catch return;
}
// BUG-251. `read` returns the NEXT AVAILABLE CHUNK; `readAll` drains to EOF. This is Go's
// split (`Conn.Read` vs `io.ReadAll`) and Sean's call, 2026-08-21.
//
// It used to be the other way round -- `read` was the drain -- which silently DEADLOCKED
// the most natural server there is: read a request, write a reply. The server waited for
// the client to close; the client waited for the reply; neither errored. The dangerous
// part was that `read` is what a newcomer reaches for first, so the default spelling was
// the one that hangs.
//
// Returns "" at end of stream rather than raising: a closed peer is an ordinary outcome
// for a chunk read, and the caller distinguishes it by the empty result.
pub fn _tcp_read(conn: TcpConn) []const u8 {
    const _cap: usize = 65536;
    const _buf = std.heap.page_allocator.alloc(u8, _cap) catch @panic("OOM");
    var _rb: [4096]u8 = undefined;
    var _rd = conn.stream.reader(_io, &_rb);
    var _slices: [1][]u8 = .{_buf};
    const _got = _rd.interface.readVec(&_slices) catch return _buf[0..0];
    return _buf[0.._got];
}
// The previous `read`: drain until the peer closes. Correct when the sender hangs up to
// signal the end of a message, wrong for request/response -- see above.
//
// BUG-704: a peer that RESETS instead of closing (any server that closes with unread input
// does) ends the drain like a close does, and `readAll` returns what arrived -- as `read`
// already does. It used to `@panic(ReadFailed)`, so a remote peer could crash a client.
pub fn _tcp_read_all(conn: TcpConn) []const u8 {
    var _rb: [65536]u8 = undefined;
    var _rd = conn.stream.reader(_io, &_rb);
    var out_list: std.ArrayList(u8) = .empty;
    var out_aw = std.Io.Writer.Allocating.fromArrayList(std.heap.page_allocator, &out_list);
    _ = _rd.interface.streamRemaining(&out_aw.writer) catch {};
    out_list = out_aw.toArrayList();
    return out_list.toOwnedSlice(std.heap.page_allocator) catch @panic("OOM");
}
pub fn _tcp_read_line(conn: TcpConn) []const u8 {
    var _buf: std.ArrayList(u8) = .empty;
    var _rb: [1]u8 = undefined;
    var _rd = conn.stream.reader(_io, &_rb);
    while (true) {
        const _b = _rd.interface.takeByte() catch break;
        if (_b == '\n') break;
        if (_b != '\r') _buf.append(std.heap.page_allocator, _b) catch break;
    }
    return _buf.items;
}
pub fn _tcp_read_bytes(conn: TcpConn, n: usize) []const u8 {
    const _buf = std.heap.page_allocator.alloc(u8, n) catch @panic("OOM");
    var _rb: [4096]u8 = undefined;
    var _rd = conn.stream.reader(_io, &_rb);
    var _total: usize = 0;
    while (_total < n) {
        var _slices: [1][]u8 = .{_buf[_total..]};
        const _got = _rd.interface.readVec(&_slices) catch break;
        if (_got == 0) break;
        _total += _got;
    }
    return _buf[0.._total];
}
pub fn _tcp_close(conn: TcpConn) void { conn.stream.close(_io); }
pub fn _tcp_serve(port_in: i64, handler: anytype, host: []const u8) void {
    const port = _zbr_port(port_in, "Tcp.serve") orelse return;
    const _HFn = *const fn(TcpConn) void;
    const _fn: _HFn = handler;
    const _Ctx = struct {
        conn: std.Io.net.Stream,
        handler_fn: _HFn,
        fn run(ctx: *@This()) void {
            defer std.heap.page_allocator.destroy(ctx);
            ctx.handler_fn(.{ .stream = ctx.conn });
        }
    };
    const _alloc = std.heap.page_allocator;
    const _addr = _zbr_listen_addr(host, port, "Tcp.serve");
    var _srv = _zbr_listen(&_addr, _zbr_listen_reuse) catch |e| {
        _zbr_listen_failed("Tcp.serve", host, port, e);
        return;
    };
    defer _srv.deinit(_io);
    while (true) {
        const _conn = _srv.accept(_io) catch continue;
        const _ctx = _alloc.create(_Ctx) catch { _conn.close(_io); continue; };
        _ctx.* = .{ .conn = _conn, .handler_fn = _fn };
        // BUG-687: detach, or the thread's handle outlives it -- one leaked handle per
        // accepted connection, for the life of the server (the old `_ =` discarded it).
        if (std.Thread.spawn(.{}, _Ctx.run, .{_ctx})) |_t| _t.detach() else |_| {
            _alloc.destroy(_ctx);
            _conn.close(_io);
        }
    }
}

pub const _UdpSocketInner = struct {
    inner: std.Io.net.Socket,
    pub fn send_(self: *_UdpSocketInner, host: []const u8, port_in: i64, data: []const u8) void {
        const port = _zbr_port(port_in, "UdpSocket.send") orelse return;
        const dest = std.Io.net.IpAddress.parse(host, port) catch {
            std.debug.print("UDP send: '{s}' is not an IP literal — use an IP address\n", .{host});
            return;
        };
        self.inner.send(_io, &dest, data) catch |e| {
            std.debug.print("UDP send error: {}\n", .{e});
        };
    }
    pub fn recv_(self: *_UdpSocketInner, max_bytes: usize) []const u8 {
        const buf = std.heap.page_allocator.alloc(u8, max_bytes) catch @panic("OOM");
        const msg = self.inner.receive(_io, buf) catch return buf[0..0];
        return msg.data;
    }
    pub fn close_(self: *_UdpSocketInner) void { self.inner.close(_io); }
};
pub const UdpSocket = *_UdpSocketInner;
pub fn _udp_socket() UdpSocket {
    const s = _allocator.create(_UdpSocketInner) catch @panic("OOM");
    const addr = std.Io.net.IpAddress{ .ip4 = .{ .bytes = .{0,0,0,0}, .port = 0 } };
    s.* = .{ .inner = std.Io.net.IpAddress.bind(&addr, _io, .{ .mode = .dgram }) catch @panic("Udp.socket: bind failed") };
    return s;
}
pub fn _udp_bind(port_in: i64) UdpSocket {
    const port = _zbr_port(port_in, "Udp.bind") orelse @panic("Udp.bind: port out of range");
    const s = _allocator.create(_UdpSocketInner) catch @panic("OOM");
    const addr = std.Io.net.IpAddress{ .ip4 = .{ .bytes = .{0,0,0,0}, .port = port } };
    s.* = .{ .inner = std.Io.net.IpAddress.bind(&addr, _io, .{ .mode = .dgram }) catch @panic("Udp.bind: bind failed") };
    return s;
}

// BUG-726: `Net.resolve` asked `IpAddress.resolve`, which only PARSES an address literal --
// it does no lookup -- and turned the failure into an empty list, so `Net.resolve("localhost")`
// answered nothing and a name that does not exist looked the same. It also kept one IPv4
// address. Now: a literal answers itself; a name goes to the system resolver
// (`HostName.lookup`) and answers EVERY address, IPv4 first (so `.at(0)` is what it was), then
// IPv6, duplicates dropped. A failed lookup prints why on stderr and answers an empty list --
// and since a lookup that succeeds always has an address (IPv6 counted), empty means failed.
pub fn _net_resolve(host: []const u8) _ZbrList([]const u8) {
    // A1 (1.0 API freeze): returns List(str), not a raw []str slice, so it shares
    // the .count()/.at()/iterate API with every other string-sequence stdlib call.
    var _result = _zbr_new(_ZbrList([]const u8));
    const net = std.Io.net;
    if (net.IpAddress.resolve(_io, host, 0)) |lit| {
        _result.append(_allocator, _net_addr_text(lit)) catch @panic("OOM");
        return _result;
    } else |_| {}
    const hn = net.HostName.init(host) catch |e| {
        std.debug.print("net: cannot resolve \"{s}\": {s} (not a host name or an IP address)\n", .{ host, @errorName(e) });
        return _result;
    };
    var _buf: [64]net.HostName.LookupResult = undefined;
    var _q: std.Io.Queue(net.HostName.LookupResult) = .init(&_buf);
    const _v6 = _zbr_new(_ZbrList([]const u8));
    var _err: ?anyerror = null;
    hn.lookup(_io, &_q, .{ .port = 0 }) catch |e| {
        _err = e;
    };
    while (_q.getOneUncancelable(_io)) |r| switch (r) {
        .address => |ad| {
            const t = _net_addr_text(ad);
            const into = if (ad == .ip4) _result else _v6;
            var seen = false;
            for (into.items) |x| {
                if (std.mem.eql(u8, x, t)) seen = true;
            }
            if (!seen) into.append(_allocator, t) catch @panic("OOM");
        },
        .canonical_name => {},
    } else |_| {}
    for (_v6.items) |t| _result.append(_allocator, t) catch @panic("OOM");
    if (_result.items.len == 0) {
        std.debug.print("net: cannot resolve \"{s}\": {s}\n", .{ host, if (_err) |e| @errorName(e) else "NoAddressReturned" });
    }
    return _result;
}
// An address as text, no port: `127.0.0.1`, `::1`, `fe80::1%eth0` (a scope only when the
// address has one -- a link-local address without it cannot be connected to).
fn _net_addr_text(ad: std.Io.net.IpAddress) []const u8 {
    switch (ad) {
        .ip4 => |a| return std.fmt.allocPrint(_allocator, "{d}.{d}.{d}.{d}", .{ a.bytes[0], a.bytes[1], a.bytes[2], a.bytes[3] }) catch @panic("OOM"),
        .ip6 => |a| {
            const iname = if (a.interface.isNone()) null else (a.interface.name(_io) catch null);
            const u: std.Io.net.Ip6Address.Unresolved = .{ .bytes = a.bytes, .interface_name = if (iname) |n| n.toSlice() else null };
            return std.fmt.allocPrint(_allocator, "{f}", .{u}) catch @panic("OOM");
        },
    }
}
// ─── Thompson NFA regex engine ───────────────────────────────────────────────
pub const _RNodeKind = enum(u8) { match, lit, dot, cls, split, save, bol, eol_a, wb };
pub const _RNode = struct {
    kind: _RNodeKind, c: u8 = 0, bits: [32]u8 = @as([32]u8, @splat(0)),
    neg: bool = false, slot: u8 = 0, out1: u32 = 0xFFFF_FFFF, out2: u32 = 0xFFFF_FFFF,
};
pub const _RFlags = struct {
    ignore_case: bool = false, multiline: bool = false, dot_all: bool = false, unlimited: bool = false,
};
// BUG-014: how a scan ends. `.first` is leftmost-first (Perl, Python, JS): threads run in
// priority order -- a greedy split prefers the loop, a lazy one the exit, `|` its left
// side -- and once a thread matches, every LOWER-priority thread is dropped, so each
// quantifier's greediness is its own. `.any` drops nothing and reports the furthest end
// any path reached: `re.match(s)` asks whether ANY path consumes all of `s` (`a|ab` must
// match "ab", as Python's fullmatch does). There used to be one global "shortest" flag,
// set by any lazy quantifier, which made every quantifier in the pattern lazy.
// `first_nonempty`: the first match, by priority, that consumes something -- what Python
// tries after an empty match before stepping on (Fable 12-25, with GH-164).
pub const _RMode = enum { first, any, first_nonempty };
pub const _RFrag = struct {
    start: u32, outs: [64]u32 = @as([64]u32, @splat(0xFFFF_FFFF)), n: u8 = 0,
    pub fn one(s: u32, d: u32) _RFrag { var f = _RFrag{ .start = s }; f.outs[0] = d; f.n = 1; return f; }
    pub fn two(s: u32, d1: u32, d2: u32) _RFrag { var f = _RFrag{ .start = s }; f.outs[0] = d1; f.outs[1] = d2; f.n = 2; return f; }
    pub fn merge(a: _RFrag, b: _RFrag) _RFrag {
        var f = _RFrag{ .start = a.start }; var i: u8 = 0;
        for (a.outs[0..a.n]) |o| { f.outs[i] = o; i += 1; }
        for (b.outs[0..b.n]) |o| { f.outs[i] = o; i += 1; }
        f.n = i; return f;
    }
};
pub const _RC = struct {
    pat: []const u8, pos: usize = 0,
    nodes: std.ArrayListUnmanaged(_RNode) = .empty, alloc: std.mem.Allocator, n_caps: u8 = 0, flags: _RFlags = .{},
    pub fn addNode(c: *_RC, n: _RNode) error{OutOfMemory}!u32 {
        const idx: u32 = @intCast(c.nodes.items.len);
        try c.nodes.append(c.alloc, n); return idx;
    }
    pub fn patchFrag(c: *_RC, f: _RFrag, t: u32) void {
        for (f.outs[0..f.n]) |i| {
            if (i & 0x8000_0000 != 0) c.nodes.items[i & 0x7FFF_FFFF].out2 = t
            else c.nodes.items[i].out1 = t;
        }
    }
    pub fn peek(c: *_RC) ?u8 { return if (c.pos < c.pat.len) c.pat[c.pos] else null; }
    pub fn eat(c: *_RC) ?u8 { if (c.pos < c.pat.len) { defer c.pos += 1; return c.pat[c.pos]; } return null; }
    pub fn expect(c: *_RC, ch: u8) bool { if (c.peek() == ch) { c.pos += 1; return true; } return false; }
    pub fn parseClass(c: *_RC) error{OutOfMemory}![32]u8 {
        var bits = @as([32]u8, @splat(0));
        while (c.peek()) |ch| {
            if (ch == ']') break; _ = c.eat();
            if (ch == '\\') { const esc = c.eat() orelse break; _rSetEsc(&bits, esc); }
            else if (c.peek() == '-' and c.pos + 1 < c.pat.len and c.pat[c.pos + 1] != ']') {
                _ = c.eat(); const hi = c.eat() orelse ch;
                var i: u8 = ch; while (true) : (i += 1) { _rSetBit(&bits, i); if (i == hi) break; }
            } else _rSetBit(&bits, ch);
        } return bits;
    }
    pub fn parseAtom(c: *_RC) error{OutOfMemory}!?_RFrag {
        const ch = c.peek() orelse return null;
        switch (ch) {
            '^' => { _ = c.eat(); const idx = try c.addNode(.{ .kind = .bol }); return _RFrag.one(idx, idx); },
            '$' => { _ = c.eat(); const idx = try c.addNode(.{ .kind = .eol_a }); return _RFrag.one(idx, idx); },
            '(' => {
                _ = c.eat();
                // Non-capturing group (?:...)
                if (c.peek() == '?' and c.pos + 1 < c.pat.len and c.pat[c.pos + 1] == ':') {
                    c.pos += 2;
                    if (try c.parseAlt()) |inner| { _ = c.expect(')'); return inner; }
                    _ = c.expect(')'); return null;
                }
                // Capturing group
                const slot: u8 = c.n_caps * 2; c.n_caps += 1;
                const open = try c.addNode(.{ .kind = .save, .slot = slot });
                if (try c.parseAlt()) |inner| {
                    c.patchFrag(inner, try c.addNode(.{ .kind = .save, .slot = slot + 1 }));
                    _ = c.expect(')');
                    const close: u32 = @intCast(c.nodes.items.len - 1);
                    c.nodes.items[open].out1 = inner.start;
                    return _RFrag.one(open, close);
                }
                const close = try c.addNode(.{ .kind = .save, .slot = slot + 1 });
                c.nodes.items[open].out1 = close;
                _ = c.expect(')'); return _RFrag.one(open, close);
            },
            ')', '|' => return null,
            '[' => {
                _ = c.eat(); const neg = c.expect('^');
                const bits = try c.parseClass(); _ = c.expect(']');
                const idx = try c.addNode(.{ .kind = .cls, .bits = bits, .neg = neg });
                return _RFrag.one(idx, idx);
            },
            '.' => { _ = c.eat(); const _di = try c.addNode(.{ .kind = .dot }); return _RFrag.one(_di, _di); },
            '\\' => {
                _ = c.eat(); const esc = c.eat() orelse return null;
                // \b / \B are zero-width word-boundary assertions, not char classes
                if (esc == 'b' or esc == 'B') {
                    const idx = try c.addNode(.{ .kind = .wb, .neg = (esc == 'B') });
                    return _RFrag.one(idx, idx);
                }
                var bits = @as([32]u8, @splat(0));
                const neg = std.ascii.isUpper(esc);
                if (neg) { _rSetEsc(&bits, std.ascii.toLower(esc)); const pb = bits; bits = @as([32]u8, @splat(0)); for (&bits, pb) |*b, p| b.* = ~p; }
                else _rSetEsc(&bits, esc);
                const _ci = try c.addNode(.{ .kind = .cls, .bits = bits, .neg = false });
                return _RFrag.one(_ci, _ci);
            },
            else => { _ = c.eat(); const idx = try c.addNode(.{ .kind = .lit, .c = ch }); return _RFrag.one(idx, idx); },
        }
    }
    // BUG-662: the fragment combinators. An `outs` entry names a dangling exit: a node's
    // out1, or -- with the high bit -- a split's out2; only patchFrag reads that bit.
    pub fn concat(c: *_RC, a: ?_RFrag, b: _RFrag) _RFrag {
        const f = a orelse return b;
        c.patchFrag(f, b.start);
        return .{ .start = f.start, .outs = b.outs, .n = b.n };
    }
    // `f?`: EVERY exit of `f` stays an exit (a `(a|b)?` used to keep only the first).
    pub fn optional(c: *_RC, f: _RFrag, lazy: bool) error{OutOfMemory}!_RFrag {
        const sp = try c.addNode(.{ .kind = .split,
            .out1 = if (lazy) 0xFFFF_FFFF else f.start,
            .out2 = if (lazy) f.start else 0xFFFF_FFFF });
        var r = _RFrag{ .start = sp, .outs = f.outs, .n = f.n };
        if (r.n >= r.outs.len) @panic("regex: pattern too complex");
        r.outs[r.n] = if (lazy) sp else sp | 0x8000_0000; r.n += 1;
        return r;
    }
    // `f*` (from_loop = true starts at the split) and `f+` (starts at `f`).
    // The split is marked as a LOOP (`slot` 1 = greedy, exit on out2; 2 = lazy, exit on
    // out1), which the closures need -- see `_rLoopExit`.
    pub fn loop(c: *_RC, f: _RFrag, lazy: bool, from_loop: bool) error{OutOfMemory}!_RFrag {
        const sp = try c.addNode(.{ .kind = .split, .slot = if (lazy) 2 else 1,
            .out1 = if (lazy) 0xFFFF_FFFF else f.start,
            .out2 = if (lazy) f.start else 0xFFFF_FFFF });
        c.patchFrag(f, sp);
        var r = _RFrag{ .start = if (from_loop) sp else f.start };
        r.outs[0] = if (lazy) sp else sp | 0x8000_0000; r.n = 1;
        return r;
    }
    // Matches the empty string: a save to a slot no group owns, which both closures
    // follow without recording anything.
    pub fn empty(c: *_RC) error{OutOfMemory}!_RFrag {
        const idx = try c.addNode(.{ .kind = .save, .slot = 0xFF });
        return _RFrag.one(idx, idx);
    }
    pub fn parsePieceFixed(c: *_RC) error{OutOfMemory}!?_RFrag {
        const atom_pos = c.pos;
        const caps0 = c.n_caps;
        const atom = try c.parseAtom() orelse return null;
        const q = c.peek() orelse return atom;
        switch (q) {
            '*', '+', '?' => {
                _ = c.eat(); const lazy = c.expect('?');
                return switch (q) {
                    '*' => try c.loop(atom, lazy, true),
                    '+' => try c.loop(atom, lazy, false),
                    else => try c.optional(atom, lazy),
                };
            },
            '{' => {
                _ = c.eat();
                var n: u32 = 0;
                while (c.peek()) |d| { if (d < '0' or d > '9') break; n = n *% 10 +% (d - '0'); _ = c.eat(); }
                var m: u32 = n; var unbounded = false;
                if (c.expect(',')) {
                    if (c.peek() == '}') { unbounded = true; }
                    else { m = 0; while (c.peek()) |d| { if (d < '0' or d > '9') break; m = m *% 10 +% (d - '0'); _ = c.eat(); } }
                }
                _ = c.expect('}');
                const lazy = c.expect('?'); // `x{1,3}?` -- the `?` was read as a literal
                if (!c.flags.unlimited) { if (n > 100) n = 100; if (m > 100) m = 100; }
                if (m < n) m = n;
                const after_q = c.pos;
                // BUG-662: x{n,m} is n copies of x, then m-n optional ones (x* when
                // unbounded). Each copy is a fresh parse of the atom with the group
                // counter rewound, so a capturing group keeps ONE number however many
                // copies there are -- `(a){2}` is group 1, set by the last copy.
                var used = false;
                var res: ?_RFrag = null;
                var k: u32 = 0;
                const copies = n + (if (unbounded) @as(u32, 1) else m - n);
                while (k < copies) : (k += 1) {
                    var x = atom;
                    if (used) {
                        c.pos = atom_pos; c.n_caps = caps0;
                        x = try c.parseAtom() orelse break;
                        c.pos = after_q;
                    }
                    used = true;
                    if (k < n) res = c.concat(res, x)
                    else if (unbounded) res = c.concat(res, try c.loop(x, lazy, true))
                    else res = c.concat(res, try c.optional(x, lazy));
                }
                return res orelse try c.empty(); // x{0} / x{0,0}: the empty string
            },
            else => return atom,
        }
    }
    pub fn parsePiece(c: *_RC) error{OutOfMemory}!?_RFrag { return c.parsePieceFixed(); }
    pub fn parseCat(c: *_RC) error{OutOfMemory}!?_RFrag {
        var result: ?_RFrag = try c.parsePiece();
        while (result != null) {
            const next = try c.parsePiece() orelse break;
            c.patchFrag(result.?, next.start);
            result = _RFrag{ .start = result.?.start, .outs = next.outs, .n = next.n };
        }
        return result;
    }
    // Fable 12-25: an empty alternative is the empty string. `(|a)` returned null before
    // the `|` was read, so the group misread the rest; `(a|)` dropped the empty side, so
    // it meant `(a)`.
    pub fn parseAlt(c: *_RC) error{OutOfMemory}!?_RFrag {
        const left0 = try c.parseCat();
        if (c.peek() != '|') return left0;
        const left = left0 orelse try c.empty();
        _ = c.eat();
        const right = try c.parseAlt() orelse try c.empty();
        const sp = try c.addNode(.{ .kind = .split, .out1 = left.start, .out2 = right.start });
        return _RFrag.merge(_RFrag{ .start = sp, .outs = left.outs, .n = left.n }, right);
    }
};
pub const Regex = struct {
    nodes: []_RNode, start: u32, alloc: std.mem.Allocator, flags: _RFlags = .{}, n_caps: u8 = 0,
    pub fn closure(re: *const Regex, cur: *std.ArrayListUnmanaged(u32), vis: []bool, alloc: std.mem.Allocator, idx: u32, pos: usize, input: []const u8) error{OutOfMemory}!void {
        if (idx == 0xFFFF_FFFF or idx >= re.nodes.len) return;
        if (vis[idx] and re.nodes[idx].kind != .save) {
            if (_rLoopExit(&re.nodes[idx])) |ex| try re.closure(cur, vis, alloc, ex, pos, input);
            return;
        }
        vis[idx] = true;
        const nd = &re.nodes[idx];
        switch (nd.kind) {
            .split => { try re.closure(cur, vis, alloc, nd.out1, pos, input); try re.closure(cur, vis, alloc, nd.out2, pos, input); },
            .save  => try re.closure(cur, vis, alloc, nd.out1, pos, input),
            .bol   => {
                const ok = pos == 0 or (re.flags.multiline and pos > 0 and input[pos - 1] == '\n');
                if (ok) try re.closure(cur, vis, alloc, nd.out1, pos, input);
            },
            .eol_a => {
                const ok = pos == input.len or (re.flags.multiline and pos < input.len and input[pos] == '\n');
                if (ok) try re.closure(cur, vis, alloc, nd.out1, pos, input);
            },
            .wb => {
                const pw = pos > 0 and _rIsWord(input[pos - 1]);
                const cw = pos < input.len and _rIsWord(input[pos]);
                if ((pw != cw) != nd.neg) try re.closure(cur, vis, alloc, nd.out1, pos, input);
            },
            else => try cur.append(alloc, idx),
        }
    }
    pub fn matchAt(re: *const Regex, input: []const u8, from: usize, mode: _RMode) error{OutOfMemory}!?usize {
        const alloc = re.alloc;
        var cur: std.ArrayListUnmanaged(u32) = .empty; var nxt: std.ArrayListUnmanaged(u32) = .empty;
        defer cur.deinit(alloc); defer nxt.deinit(alloc);
        const vis = try alloc.alloc(bool, re.nodes.len); defer alloc.free(vis);
        @memset(vis, false); try re.closure(&cur, vis, alloc, re.start, from, input);
        var last: ?usize = null;
        var pos = from;
        while (cur.items.len > 0) : (pos += 1) {
            nxt.clearRetainingCapacity(); @memset(vis, false);
            for (cur.items) |si| {
                const nd = &re.nodes[si];
                if (nd.kind == .match) {
                    if (mode == .first_nonempty and pos == from) continue;
                    last = pos; if (mode != .any) break; continue;
                }
                if (pos < input.len and _rStep(re, nd, input[pos])) try re.closure(&nxt, vis, alloc, nd.out1, pos + 1, input);
            }
            if (pos >= input.len) break;
            std.mem.swap(std.ArrayListUnmanaged(u32), &cur, &nxt);
        }
        return last;
    }
};
// BUG-662: a loop iteration that consumed nothing ENDS the loop (Python, Perl). Within
// one closure no input is consumed, so reaching a loop's split a second time means the
// path came round an empty iteration; it continues at the loop's exit, at the priority
// of the path that got there, instead of being dropped. Dropping it let a LOWER-priority
// alternative win: `(a|b??)+` on "aab" found "aab" where Python finds "aa". When the
// split was reached twice for another reason, its exit has already been explored and
// the second visit adds nothing. A `save` is never treated as visited: the empty
// iteration of `(.?)+` comes back through the group's closing save before it reaches
// the split, and every epsilon cycle passes through a split, which still is.
pub fn _rLoopExit(nd: *const _RNode) ?u32 {
    if (nd.kind != .split) return null;
    return switch (nd.slot) { 1 => nd.out2, 2 => nd.out1, else => null };
}
// Does the consuming node `nd` accept `ch`? Shared by both simulations.
pub fn _rStep(re: *const Regex, nd: *const _RNode, ch: u8) bool {
    return switch (nd.kind) {
        .lit => if (re.flags.ignore_case) std.ascii.toLower(nd.c) == std.ascii.toLower(ch) else nd.c == ch,
        .dot => if (re.flags.dot_all) true else ch != '\n',
        .cls => if (re.flags.ignore_case) _rClsMatch(nd, ch) or _rClsMatch(nd, std.ascii.toLower(ch)) or _rClsMatch(nd, std.ascii.toUpper(ch)) else _rClsMatch(nd, ch),
        else => false,
    };
}
pub fn _rSetBit(bits: *[32]u8, c: u8) void { bits[c >> 3] |= @as(u8, 1) << @intCast(c & 7); }
pub fn _rGetBit(bits: *const [32]u8, c: u8) bool { return (bits[c >> 3] >> @intCast(c & 7)) & 1 != 0; }
pub fn _rClsMatch(nd: *const _RNode, c: u8) bool { const h = _rGetBit(&nd.bits, c); return if (nd.neg) !h else h; }
pub fn _rIsWord(c: u8) bool { return (c >= 'a' and c <= 'z') or (c >= 'A' and c <= 'Z') or (c >= '0' and c <= '9') or c == '_'; }
pub fn _rSetEsc(bits: *[32]u8, esc: u8) void {
    switch (std.ascii.toLower(esc)) {
        'd' => { var i: u16 = '0'; while (i <= '9') : (i += 1) _rSetBit(bits, @intCast(i)); },
        'w' => { var i: u16 = 'a'; while (i <= 'z') : (i += 1) _rSetBit(bits, @intCast(i)); i = 'A'; while (i <= 'Z') : (i += 1) _rSetBit(bits, @intCast(i)); i = '0'; while (i <= '9') : (i += 1) _rSetBit(bits, @intCast(i)); _rSetBit(bits, '_'); },
        's' => { for (" \t\n\r") |c| _rSetBit(bits, c); },
        'n' => _rSetBit(bits, '\n'), 'r' => _rSetBit(bits, '\r'), 't' => _rSetBit(bits, '\t'),
        else => _rSetBit(bits, esc),
    }
}
pub fn _regex_compile(pattern: []const u8, flags_str: []const u8) Regex {
    const alloc = std.heap.page_allocator;
    var flags = _RFlags{};
    for (flags_str) |f| switch (f) {
        'i' => flags.ignore_case = true, 'm' => flags.multiline = true,
        's' => flags.dot_all = true,     'U' => flags.unlimited = true,
        else => {},
    };
    var c = _RC{ .pat = pattern, .alloc = alloc, .flags = flags };
    const frag_opt = c.parseAlt() catch @panic("regex OOM");
    const match_idx = c.addNode(.{ .kind = .match }) catch @panic("regex OOM");
    if (frag_opt) |frag| {
        c.patchFrag(frag, match_idx);
        return .{ .nodes = c.nodes.toOwnedSlice(alloc) catch @panic("regex OOM"), .start = frag.start, .alloc = alloc, .flags = c.flags, .n_caps = c.n_caps };
    }
    return .{ .nodes = c.nodes.toOwnedSlice(alloc) catch @panic("regex OOM"), .start = match_idx, .alloc = alloc, .flags = c.flags, .n_caps = c.n_caps };
}
pub fn _regex_match(re: Regex, input: []const u8) bool {
    const end = re.matchAt(input, 0, .any) catch return false;
    return end != null and end.? == input.len;
}
// BUG-532: `re.test(s)` -- the pattern matches somewhere in `s` (an empty match counts),
// where `re.match(s)` needs all of it. The same scan as `_regex_find`, stopping at the first.
pub fn _regex_test(re: Regex, input: []const u8) bool {
    var i: usize = 0;
    while (i <= input.len) : (i += 1) {
        if ((re.matchAt(input, i, .first) catch @panic("regex: out of memory")) != null) return true;
    }
    return false;
}
pub fn _regex_find(re: Regex, input: []const u8) []const u8 {
    var i: usize = 0;
    while (i <= input.len) : (i += 1) {
        if (re.matchAt(input, i, .first) catch @panic("regex: out of memory")) |e| return input[i..e];
    }
    return "";
}
pub fn _regex_find_all(re: Regex, input: []const u8) _ZbrList([]const u8) {
    // A1: returns List(str) (see _net_resolve note).
    var out = _zbr_new(_ZbrList([]const u8));
    var i: usize = 0;
    // `<=`: the end of the input is a place a match is tried (Fable 12-25, with replace);
    // `b*` on "abbc" finds "", "bb", "", "" as Python's re.findall does.
    while (i <= input.len) {
        if (re.matchAt(input, i, .first) catch @panic("regex: out of memory")) |e| {
            out.append(_allocator, input[i..e]) catch @panic("OOM");
            if (e > i) { i = e; continue; }
            // After an empty match, a match that consumes something at the same place
            // comes next, as in Python: `(a|b??)+` on "aab" is "aa", "", "b", "".
            if (re.matchAt(input, i, .first_nonempty) catch @panic("regex: out of memory")) |e2| {
                out.append(_allocator, input[i..e2]) catch @panic("OOM");
                i = e2;
                continue;
            }
            i += 1;
        } else i += 1;
    }
    return out;
}
// BUG-416: `re.split(text)` -- the pieces BETWEEN matches (a leading/trailing piece may
// be empty, as in Python's re.split); no match -> the whole input as one piece.
pub fn _regex_split(re: Regex, input: []const u8) _ZbrList([]const u8) {
    var out = _zbr_new(_ZbrList([]const u8));
    var start: usize = 0;
    var i: usize = 0;
    while (i < input.len) {
        if (re.matchAt(input, i, .first) catch @panic("regex: out of memory")) |e| {
            if (e > i) {
                out.append(_allocator, input[start..i]) catch @panic("OOM");
                start = e;
                i = e;
            } else i += 1;
        } else i += 1;
    }
    out.append(_allocator, input[start..]) catch @panic("OOM");
    return out;
}
// Fable 12-25: an empty match keeps the byte it steps over, and the end of the input is a
// place a match is tried, as Python's re.sub does: `b*` on "abbc" with "_" is "_a__c_".
// It used to drop that byte and never try the end ("___").
pub fn _regex_replace(re: Regex, input: []const u8, sub: []const u8) []const u8 {
    var out: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    while (i <= input.len) {
        // At each place: how many times `sub` goes in, whether the byte at `i` is kept,
        // and where the scan resumes. An empty match keeps the byte, unless a non-empty
        // match at the same place follows it (GH-164); then both put `sub` in.
        var subs: u2 = 0;
        var keep = true;
        var next = i + 1;
        if (re.matchAt(input, i, .first) catch @panic("regex: out of memory")) |e| {
            subs = 1;
            if (e > i) {
                keep = false;
                next = e;
            } else if (re.matchAt(input, i, .first_nonempty) catch @panic("regex: out of memory")) |e2| {
                subs = 2;
                keep = false;
                next = e2;
            }
        } else if (i == input.len) break;
        var k: u2 = 0;
        while (k < subs) : (k += 1) out.appendSlice(std.heap.page_allocator, sub) catch @panic("OOM");
        if (keep and i < input.len) out.append(std.heap.page_allocator, input[i]) catch @panic("OOM");
        i = next;
    }
    return out.toOwnedSlice(std.heap.page_allocator) catch @panic("OOM");
}
pub const _MAX_SAVE_SLOTS: usize = 20; // 10 capture groups (open+close slots each)
pub const _RegThread = struct { state: u32, saves: [_MAX_SAVE_SLOTS]usize };
// Epsilon closure that threads per-state save vectors through the NFA.
// First-wins: if a state is already in cur, later paths are ignored
// (leftmost-greedy semantics).
pub fn _re_eclosure_s(
    re: *const Regex, cur: *std.ArrayListUnmanaged(_RegThread),
    vis: []bool, alloc: std.mem.Allocator,
    state: u32, saves: [_MAX_SAVE_SLOTS]usize, pos: usize, input: []const u8,
) std.mem.Allocator.Error!void {
    if (state == 0xFFFF_FFFF or state >= re.nodes.len) return;
    if (vis[state] and re.nodes[state].kind != .save) {
        if (_rLoopExit(&re.nodes[state])) |ex| try _re_eclosure_s(re, cur, vis, alloc, ex, saves, pos, input);
        return;
    }
    vis[state] = true;
    const nd = &re.nodes[state];
    switch (nd.kind) {
        .split => {
            try _re_eclosure_s(re, cur, vis, alloc, nd.out1, saves, pos, input);
            try _re_eclosure_s(re, cur, vis, alloc, nd.out2, saves, pos, input);
        },
        .save => {
            var ns = saves;
            if (nd.slot < _MAX_SAVE_SLOTS) ns[nd.slot] = pos;
            try _re_eclosure_s(re, cur, vis, alloc, nd.out1, ns, pos, input);
        },
        .bol => {
            const ok = pos == 0 or (re.flags.multiline and pos > 0 and input[pos - 1] == '\n');
            if (ok) try _re_eclosure_s(re, cur, vis, alloc, nd.out1, saves, pos, input);
        },
        .eol_a => {
            const ok = pos == input.len or (re.flags.multiline and pos < input.len and input[pos] == '\n');
            if (ok) try _re_eclosure_s(re, cur, vis, alloc, nd.out1, saves, pos, input);
        },
        .wb => {
            const pw = pos > 0 and _rIsWord(input[pos - 1]);
            const cw = pos < input.len and _rIsWord(input[pos]);
            if ((pw != cw) != nd.neg) try _re_eclosure_s(re, cur, vis, alloc, nd.out1, saves, pos, input);
        },
        else => try cur.append(alloc, .{ .state = state, .saves = saves }),
    }
}
pub fn _re_match_with_saves(re: *const Regex, input: []const u8, from: usize) ?[_MAX_SAVE_SLOTS]usize {
    const alloc = std.heap.page_allocator;
    const empty: [_MAX_SAVE_SLOTS]usize = @as([_MAX_SAVE_SLOTS]usize, @splat(0xFFFF_FFFF_FFFF_FFFF));
    var cur: std.ArrayListUnmanaged(_RegThread) = .empty;
    defer cur.deinit(alloc);
    var nxt: std.ArrayListUnmanaged(_RegThread) = .empty;
    defer nxt.deinit(alloc);
    const vis = alloc.alloc(bool, re.nodes.len) catch return null;
    defer alloc.free(vis);
    @memset(vis, false);
    _re_eclosure_s(re, &cur, vis, alloc, re.start, empty, from, input) catch return null;
    // BUG-014: the same priority walk as `matchAt(.first)`, carrying each thread's saves, so
    // the groups reported are the ones a backtracking engine (Python's) would report.
    var last: ?[_MAX_SAVE_SLOTS]usize = null;
    var pos = from;
    while (cur.items.len > 0) : (pos += 1) {
        nxt.clearRetainingCapacity(); @memset(vis, false);
        for (cur.items) |t| {
            const nd = &re.nodes[t.state];
            if (nd.kind == .match) { last = t.saves; break; }
            if (pos < input.len and _rStep(re, nd, input[pos])) _re_eclosure_s(re, &nxt, vis, alloc, nd.out1, t.saves, pos + 1, input) catch {};
        }
        if (pos >= input.len) break;
        std.mem.swap(std.ArrayListUnmanaged(_RegThread), &cur, &nxt);
    }
    return last;
}
pub fn _regex_groups(re: Regex, input: []const u8) _ZbrList(?[]const u8) {
    // A1: returns List(str?) (see _net_resolve note). BUG-530 (Sean, 2026-10-11): ONE entry
    // per capture group, `nil` for a group that took no part in the match -- the loop used
    // to stop at the first unset slot, so `(a)(x)?(b)` on "ab" lost `b` and `(cat)|(dog)` on
    // "dog" returned nothing. `nil`, not "": an empty string is a group that matched empty.
    const alloc = std.heap.page_allocator;
    // Group k owns save slots 2k (open) and 2k+1 (close).
    var ngroups: usize = re.n_caps;
    if (ngroups > _MAX_SAVE_SLOTS / 2) ngroups = _MAX_SAVE_SLOTS / 2;
    var start: usize = 0;
    while (start <= input.len) : (start += 1) {
        if (_re_match_with_saves(&re, input, start)) |saves| {
            var out = _zbr_new(_ZbrList(?[]const u8));
            var g: usize = 0;
            while (g < ngroups) : (g += 1) {
                const s = saves[2 * g]; const e = saves[2 * g + 1];
                if (s != 0xFFFF_FFFF_FFFF_FFFF and e != 0xFFFF_FFFF_FFFF_FFFF and e >= s) {
                    out.append(alloc, input[s..e]) catch {};
                } else {
                    out.append(alloc, null) catch {};
                }
            }
            return out;
        }
    }
    // BUG-501 1d: built through _zbr_new like every other container -- a bare `.empty` is a
    // VALUE and stops compiling the day containers are references. On the flipped runtime
    // every program calling groups() failed to build; output_sweep caught it through
    // regex_groups_test (smoke does not run that file), cross-sema's declarations leg names it.
    return _zbr_new(_ZbrList(?[]const u8));
}
// ── Deep copy-out: `lhs <- rhs` inside `allocate` blocks ────────────────────
// Detects ArrayList by method presence, not field names, to avoid false-positives
// on user structs that happen to have `items`/`capacity` fields.
pub fn _zbr_is_arraylist(comptime T: type) bool {
    return @hasDecl(T, "initCapacity") and @hasDecl(T, "append");
}

pub fn _zbr_deep_copy(comptime T: type, alloc: std.mem.Allocator, src: T, depth: u8) anyerror!T {
    if (depth > 64) @panic("_zbr_deep_copy: cycle or excessive depth (>64)");
    if (comptime T == []const u8) return try alloc.dupe(u8, src);
    // BUG-751: a JsonValue is a pointer to a node in a tree; the pointer arm below would copy
    // one node and follow its `parent` UP. Copy the tree below it instead, into `alloc`.
    if (comptime T == JsonValue) return _json_copy_out(alloc, src);
    if (comptime std.mem.containsAtLeast(u8, @typeName(T), 1, "HashMap")) {
        @compileError("HashMap copy-out via <- is not supported; iterate and rebuild manually");
    }
    switch (@typeInfo(T)) {
        .optional => |opt| {
            if (src) |v| return try _zbr_deep_copy(opt.child, alloc, v, depth + 1);
            return null;
        },
        .pointer => |ptr| {
            if (ptr.size == .slice) {
                const copy = try alloc.alloc(ptr.child, src.len);
                for (src, 0..) |item, i|
                    copy[i] = try _zbr_deep_copy(ptr.child, alloc, item, depth + 1);
                return copy;
            }
            // Single-item *T: allocate a new node and recurse into its fields.
            const copy = try alloc.create(ptr.child);
            copy.* = try _zbr_deep_copy(ptr.child, alloc, src.*, depth + 1);
            return copy;
        },
        .@"struct" => {
            if (comptime _zbr_is_arraylist(T)) {
                const Elem = std.meta.Elem(@TypeOf(src.items));
                var copy = try T.initCapacity(alloc, src.items.len);
                for (src.items) |item|
                    try copy.append(alloc, try _zbr_deep_copy(Elem, alloc, item, depth + 1));
                return copy;
            }
            var out: T = undefined;
            inline for (comptime _zbr_field_names(T), comptime _zbr_field_types(T)) |f_name, f_type|
                @field(out, f_name) = try _zbr_deep_copy(f_type, alloc, @field(src, f_name), depth + 1);
            return out;
        },
        else => return src,
    }
}

// ─── SQLite ───────────────────────────────────────────────────────────────────
pub const _sqlite3      = opaque {};
pub const _sqlite3_stmt = opaque {};
pub const _SQLITE_OK      = 0;
pub const _SQLITE_ROW     = 100;
pub const _SQLITE_DONE    = 101;
pub const _SQLITE_INTEGER = 1;
pub const _SQLITE_FLOAT   = 2;
pub const _SQLITE_TEXT    = 3;
pub const _SQLITE_BLOB    = 4;
pub const _SQLITE_NULL    = 5;
// SQLITE_TRANSIENT (-1 cast to ptr) — tells SQLite to copy strings before use
pub const _SQLITE_TRANSIENT: ?*anyopaque = @ptrFromInt(@as(usize, @bitCast(@as(isize, -1))));

extern fn sqlite3_open(filename: [*:0]const u8, ppDb: **_sqlite3) c_int;
extern fn sqlite3_close_v2(db: *_sqlite3) c_int;
extern fn sqlite3_errmsg(db: *_sqlite3) [*:0]const u8;
extern fn sqlite3_busy_timeout(db: *_sqlite3, ms: c_int) c_int;
extern fn sqlite3_prepare_v2(db: *_sqlite3, sql: [*:0]const u8, nByte: c_int, ppStmt: **_sqlite3_stmt, pzTail: ?*?[*:0]const u8) c_int;
extern fn sqlite3_step(stmt: *_sqlite3_stmt) c_int;
extern fn sqlite3_finalize(stmt: *_sqlite3_stmt) c_int;
extern fn sqlite3_column_count(stmt: *_sqlite3_stmt) c_int;
extern fn sqlite3_column_name(stmt: *_sqlite3_stmt, N: c_int) [*:0]const u8;
extern fn sqlite3_column_type(stmt: *_sqlite3_stmt, iCol: c_int) c_int;
extern fn sqlite3_column_int64(stmt: *_sqlite3_stmt, iCol: c_int) i64;
extern fn sqlite3_column_double(stmt: *_sqlite3_stmt, iCol: c_int) f64;
extern fn sqlite3_column_text(stmt: *_sqlite3_stmt, iCol: c_int) ?[*:0]const u8;
extern fn sqlite3_column_blob(stmt: *_sqlite3_stmt, iCol: c_int) ?*const anyopaque;
extern fn sqlite3_column_bytes(stmt: *_sqlite3_stmt, iCol: c_int) c_int;
extern fn sqlite3_bind_int64(stmt: *_sqlite3_stmt, idx: c_int, val: i64) c_int;
extern fn sqlite3_bind_double(stmt: *_sqlite3_stmt, idx: c_int, val: f64) c_int;
extern fn sqlite3_bind_text(stmt: *_sqlite3_stmt, idx: c_int, txt: [*:0]const u8, n: c_int, destructor: ?*anyopaque) c_int;
extern fn sqlite3_bind_null(stmt: *_sqlite3_stmt, idx: c_int) c_int;

pub const _SqliteParam = union(enum) {
    int:   i64,
    float: f64,
    text:  []const u8,
    null_: void,
};
// GH-83: a row's value, kept as SQLite stored it. A TEXT or BLOB also keeps SQLite's own
// numeric reading of it (sqlite3_column_int64 / sqlite3_column_double, taken at fetch while
// the statement is alive), so asInt / asFloat / asBool on text give SQLite's answer and
// nothing here re-implements its parser: '3.7' as an int is 3, 'abc' is 0.
pub const _SqliteBytes = struct { s: []const u8, i: i64, f: f64 };
pub const _SqliteVal = union(enum) {
    int:   i64,
    float: f64,
    text:  _SqliteBytes,
    blob:  _SqliteBytes,
    null_: void,
};

// The per-type rule (GH-83, shared with the V route): where SQLite defines the value, it is
// SQLite's. NULL reads as 0 / 0.0 / "" / false. A REAL read as an int truncates and traps
// past int (GH-81); a REAL read as a str is the text `print` shows (it round-trips through
// toFloat). asBool is SQLite's truth test: the numeric value is not zero.
pub const _SqliteRow = struct {
    names: []const []const u8,
    vals:  []const _SqliteVal,
    fn _find(self: _SqliteRow, name: []const u8) ?_SqliteVal {
        for (self.names, self.vals) |n, v| {
            if (std.mem.eql(u8, n, name)) return v;   // two columns of one name: the first
        }
        return null;
    }
    // GH-83 B: an accessor naming a column the row does not have TRAPS, naming the column
    // and the columns the row has -- a misspelt name used to read as a silent zero. has()
    // is the question that does not trap.
    fn _need(self: _SqliteRow, name: []const u8) _SqliteVal {
        return self._find(name) orelse self._missing(name);
    }
    fn _missing(self: _SqliteRow, name: []const u8) noreturn {
        var buf: [512]u8 = undefined;
        var n: usize = 0;
        for (self.names, 0..) |c, k| {
            const sep: []const u8 = if (k == 0) "" else ", ";
            if (n + sep.len + c.len > buf.len - 3) {
                @memcpy(buf[n .. n + 3], "...");
                n += 3;
                break;
            }
            @memcpy(buf[n .. n + sep.len], sep);
            n += sep.len;
            @memcpy(buf[n .. n + c.len], c);
            n += c.len;
        }
        const cols: []const u8 = if (self.names.len == 0) "none" else buf[0..n];
        std.debug.panic("no column '{s}' in this row (columns: {s})", .{ name, cols });
    }
    pub fn int_(self: _SqliteRow, name: []const u8) i64 {
        const v = self._need(name);
        return switch (v) {
            .int   => |i| i,
            .float => |f| _zbr_float_to_int(f), // a REAL past int traps, as f.toInt() does
            .text, .blob => |b| b.i,
            .null_ => 0,
        };
    }
    pub fn str_(self: _SqliteRow, name: []const u8) []const u8 {
        const v = self._need(name);
        return switch (v) {
            .text, .blob => |b| b.s,
            .int   => |i| std.fmt.allocPrint(_allocator, "{d}", .{i}) catch @panic("OOM"),
            .float => |f| _zbr_show(f),
            .null_ => "",
        };
    }
    pub fn float_(self: _SqliteRow, name: []const u8) f64 {
        const v = self._need(name);
        return switch (v) {
            .float => |f| f,
            .int   => |i| @as(f64, @floatFromInt(i)),
            .text, .blob => |b| b.f,
            .null_ => 0.0,
        };
    }
    // GH-83: a stored NULL reads as the zero value, so these say what was stored
    pub fn has_(self: _SqliteRow, name: []const u8) bool { return self._find(name) != null; }
    pub fn isNull_(self: _SqliteRow, name: []const u8) bool {
        const v = self._need(name);
        return v == .null_;
    }
    pub fn bool_(self: _SqliteRow, name: []const u8) bool {
        const v = self._need(name);
        return switch (v) {
            .int   => |i| i != 0,
            .float => |f| f != 0.0,
            .text, .blob => |b| b.f != 0.0,
            .null_ => false,
        };
    }
};

// ── querySegments: stored-procedure result sets (2026-11-08, from zebra-sprocket) ──
// The SQLite beside the compiler is vanilla, which has no stored procedures; the
// sprocket fork adds them, and two C functions the segment walk needs. They are
// declared here as WEAK DEFINITIONS: when the fork's sqlite3.c is linked its strong
// definitions win, and when it is not these fallbacks satisfy the link. `linked()`
// asks which one the linker kept, by address, so a program never runs the walk on a
// fallback value -- querySegments refuses by name instead. (A weak REFERENCE,
// `@extern(.weak)`, was tried first: on Windows it reads non-null when absent and
// the call segfaults.) The exports sit in this struct so only a program that calls
// querySegments carries them. CANNOT DETECT: the fork linked from a prebuilt
// archive -- the fallback satisfies the reference first, so it reports "absent".
const _SqliteProcs = struct {
    fn absentSegment(stmt: *_sqlite3_stmt) callconv(.c) c_int { _ = stmt; return -1; }
    fn absentNext(stmt: *_sqlite3_stmt) callconv(.c) c_int { _ = stmt; return 1; } // SQLITE_ERROR
    comptime {
        @export(&absentSegment, .{ .name = "sqlite3_proc_current_segment", .linkage = .weak, .visibility = .hidden });
        @export(&absentNext, .{ .name = "sqlite3_proc_next_resultset", .linkage = .weak, .visibility = .hidden });
    }
    extern fn sqlite3_proc_current_segment(stmt: *_sqlite3_stmt) c_int;
    extern fn sqlite3_proc_next_resultset(stmt: *_sqlite3_stmt) c_int;
    fn linked() bool {
        return @intFromPtr(&sqlite3_proc_current_segment) != @intFromPtr(&absentSegment) and
            @intFromPtr(&sqlite3_proc_next_resultset) != @intFromPtr(&absentNext);
    }
};

pub const _SqliteDbInner = struct {
    db: *_sqlite3,
    // BUG-716: the last call's refusal, asked with db.lastError() / db.lastErrorCode() --
    // null and 0 after a call that succeeded. Cleared at the start of each PUBLIC call
    // (exec, query, querySegments, begin, commit, rollback), never inside the shared runners:
    // the open runs two pragmas through them, and a clear there would erase the first one's
    // refusal. The code is SQLite's primary result code (SQLITE_BUSY = 5, ...).
    last_err: ?[]const u8 = null,
    last_code: i64 = 0,

    fn _clearErr(self: *_SqliteDbInner) void {
        self.last_err = null;
        self.last_code = 0;
    }
    // Record a refusal and print it the one way every refusal is printed:
    // `sqlite: <what> failed: <SQLite's message> (code N)`.
    fn _fail(self: *_SqliteDbInner, what: []const u8, rc: c_int) void {
        const msg = std.mem.sliceTo(sqlite3_errmsg(self.db), 0);
        const code: i64 = @as(i64, rc) & 0xFF;
        self.last_err = _allocator.dupe(u8, msg) catch "(the message was lost: out of memory)";
        self.last_code = code;
        std.debug.print("sqlite: {s} failed: {s} (code {d})\n", .{ what, msg, code });
    }

    // GH-87: each bind's answer is SQLite's, and the first refusal is returned (SQLITE_OK
    // when every parameter was bound). A parameter past the statement's placeholders is
    // SQLITE_RANGE ("column index out of range"); it was discarded, so the statement ran as
    // though the surplus were not there. Fewer parameters than placeholders bind NULL for
    // the rest, which is SQLite's rule, the same on the V route.
    pub fn _bind(stmt: *_sqlite3_stmt, params: []const _SqliteParam) c_int {
        for (params, 0..) |p, i| {
            const idx: c_int = @as(c_int, @intCast(i)) + 1;
            const rc: c_int = switch (p) {
                .int   => |v| sqlite3_bind_int64(stmt, idx, v),
                .float => |v| sqlite3_bind_double(stmt, idx, v),
                .text  => |v| blk: {
                    const cz = _allocator.dupeSentinel(u8, v, 0) catch @panic("OOM");
                    defer _allocator.free(cz);
                    break :blk sqlite3_bind_text(stmt, idx, cz, -1, _SQLITE_TRANSIENT);
                },
                .null_ => sqlite3_bind_null(stmt, idx),
            };
            if (rc != _SQLITE_OK) return rc;
        }
        return _SQLITE_OK;
    }
    // BUG-716: the step's answer was discarded, so a write refused by a lock, a constraint
    // or a full disk reported nothing at all.
    pub fn _run(self: *_SqliteDbInner, sql: []const u8, params: []const _SqliteParam, what: []const u8) void {
        const csql = _allocator.dupeSentinel(u8, sql, 0) catch return;
        defer _allocator.free(csql);
        var stmt: *_sqlite3_stmt = undefined;
        const prc = sqlite3_prepare_v2(self.db, csql, -1, &stmt, null);
        if (prc != _SQLITE_OK) {
            self._fail(what, prc);
            return;
        }
        defer _ = sqlite3_finalize(stmt);
        const brc = _bind(stmt, params);
        if (brc != _SQLITE_OK) {
            self._fail(what, brc);
            return;
        }
        const rc = sqlite3_step(stmt);
        if (rc != _SQLITE_DONE and rc != _SQLITE_ROW) self._fail(what, rc);
    }
    // BUG-716: a step refused mid-way (BUSY, IOERR, ...) answered the rows read so far, so a
    // refused read was indistinguishable from "no rows". It now answers an EMPTY list -- never
    // a partial one -- with the refusal printed and kept for lastError().
    pub fn _fetch(self: *_SqliteDbInner, sql: []const u8, params: []const _SqliteParam) _ZbrList(_SqliteRow) {
        var rows = _zbr_new(_ZbrList(_SqliteRow));
        const csql = _allocator.dupeSentinel(u8, sql, 0) catch return rows;
        defer _allocator.free(csql);
        var stmt: *_sqlite3_stmt = undefined;
        const prc = sqlite3_prepare_v2(self.db, csql, -1, &stmt, null);
        if (prc != _SQLITE_OK) {
            self._fail("query", prc);
            return rows;
        }
        defer _ = sqlite3_finalize(stmt);
        const brc = _bind(stmt, params);
        if (brc != _SQLITE_OK) {
            self._fail("query", brc);
            return rows;
        }
        const ncols = sqlite3_column_count(stmt);
        var rc = sqlite3_step(stmt);
        while (rc == _SQLITE_ROW) : (rc = sqlite3_step(stmt)) {
            var names = std.ArrayList([]const u8).empty;
            var vals  = std.ArrayList(_SqliteVal).empty;
            var ci: c_int = 0;
            while (ci < ncols) : (ci += 1) {
                const col_name = std.mem.sliceTo(sqlite3_column_name(stmt, ci), 0);
                names.append(_allocator, _allocator.dupe(u8, col_name) catch col_name) catch {};
                vals.append(_allocator, _colVal(stmt, ci)) catch {};
            }
            rows.append(_allocator, .{ .names = names.items, .vals = vals.items }) catch {};
        }
        if (rc != _SQLITE_DONE) {
            self._fail("query", rc);
            return _zbr_new(_ZbrList(_SqliteRow));
        }
        return rows;
    }
    pub fn exec_(self: *_SqliteDbInner, sql: []const u8) void { self._clearErr(); self._run(sql, &.{}, "exec"); }
    pub fn exec_p_(self: *_SqliteDbInner, sql: []const u8, params: []const _SqliteParam) void { self._clearErr(); self._run(sql, params, "exec"); }
    pub fn query_(self: *_SqliteDbInner, sql: []const u8) _ZbrList(_SqliteRow) { self._clearErr(); return self._fetch(sql, &.{}); }
    pub fn query_p_(self: *_SqliteDbInner, sql: []const u8, params: []const _SqliteParam) _ZbrList(_SqliteRow) { self._clearErr(); return self._fetch(sql, params); }
    pub fn lastError_(self: *_SqliteDbInner) ?[]const u8 { return self.last_err; }
    pub fn lastErrorCode_(self: *_SqliteDbInner) i64 { return self.last_code; }
    // ── querySegments: one row per result-set row of a stored procedure, each with a
    // leading "_segment" column (0 = the parent rows, k = the k-th nested table). Two
    // transports: the engine's own merge, "CALL p(...) WITH INTERLEAVED", renamed per
    // segment from PRAGMA proc_info (DISJOINT layout: segment k's payload starts after
    // `_segment` and one key column per nesting level, plus the arities before it --
    // BUG-710); and, when the engine refuses that (different-key
    // siblings, several result sets), the walk over sqlite3_proc_next_resultset. Rows
    // arrive interleaved (parent, then its children) from the first and
    // segment-major from the second; parent rows carry fold columns only from the walk.
    fn _colVal(stmt: *_sqlite3_stmt, ci: c_int) _SqliteVal {
        return switch (sqlite3_column_type(stmt, ci)) {
            _SQLITE_INTEGER => .{ .int   = sqlite3_column_int64(stmt, ci) },
            _SQLITE_FLOAT   => .{ .float = sqlite3_column_double(stmt, ci) },
            _SQLITE_TEXT    => blk: {
                // the text first (and copied): SQLite documents the numeric getters as safe on
                // TEXT, and the copy keeps this independent of what they do to the value
                const raw = sqlite3_column_text(stmt, ci) orelse break :blk .null_;
                const n: usize = @intCast(sqlite3_column_bytes(stmt, ci));
                const t = _allocator.dupe(u8, raw[0..n]) catch @panic("OOM");
                break :blk .{ .text = .{ .s = t, .i = sqlite3_column_int64(stmt, ci), .f = sqlite3_column_double(stmt, ci) } };
            },
            _SQLITE_BLOB    => blk: {
                // the type first (above), then the pointer, then its length: SQLite's order
                const p = sqlite3_column_blob(stmt, ci);
                const n: usize = @intCast(sqlite3_column_bytes(stmt, ci));
                const t: []const u8 = if (p == null or n == 0) "" else
                    _allocator.dupe(u8, @as([*]const u8, @ptrCast(p.?))[0..n]) catch @panic("OOM");
                break :blk .{ .blob = .{ .s = t, .i = sqlite3_column_int64(stmt, ci), .f = sqlite3_column_double(stmt, ci) } };
            },
            else => .null_,
        };
    }
    fn _segInterSql(sql: []const u8) ?[:0]const u8 {
        // "CALL name(args) [RETURNING ...]" -> "CALL name(args) WITH INTERLEAVED"
        var cut: usize = sql.len;
        var i: usize = 0;
        while (i + 11 <= sql.len) : (i += 1) {
            if (std.ascii.eqlIgnoreCase(sql[i .. i + 11], " returning ")) { cut = i; break; }
        }
        return std.fmt.allocPrintSentinel(_allocator, "{s} WITH INTERLEAVED", .{sql[0..cut]}, 0) catch null;
    }
    fn _segProcName(sql: []const u8) ?[]const u8 {
        var i: usize = 0;
        while (i < sql.len and sql[i] == ' ') i += 1;
        if (i + 5 > sql.len or !std.ascii.eqlIgnoreCase(sql[i .. i + 5], "call ")) return null;
        i += 5;
        while (i < sql.len and sql[i] == ' ') i += 1;
        const start = i;
        while (i < sql.len and (std.ascii.isAlphanumeric(sql[i]) or sql[i] == '_')) i += 1;
        if (i == start) return null;
        return sql[start..i];
    }
    // Per-segment column names: index 0 = the parent's VALUE columns (an empty
    // decltype marks a nested column, which the interleaved payload does not carry),
    // index k = child k's columns.
    fn _segNames(self: *_SqliteDbInner, proc: []const u8) ?[]const []const []const u8 {
        const psql = std.fmt.allocPrintSentinel(_allocator, "PRAGMA proc_info({s})", .{proc}, 0) catch return null;
        defer _allocator.free(psql);
        var stmt: *_sqlite3_stmt = undefined;
        if (sqlite3_prepare_v2(self.db, psql, -1, &stmt, null) != _SQLITE_OK) return null;
        defer _ = sqlite3_finalize(stmt);
        var segs = std.ArrayList(std.ArrayList([]const u8)).empty;
        while (sqlite3_step(stmt) == _SQLITE_ROW) {
            const set = sqlite3_column_int64(stmt, 0);
            if (set < 1) continue;               // set 0 is the parameters
            const idx: usize = @intCast(set - 1);
            while (segs.items.len <= idx) segs.append(_allocator, std.ArrayList([]const u8).empty) catch return null;
            const raw = sqlite3_column_text(stmt, 2) orelse continue;
            const decl = sqlite3_column_text(stmt, 3);
            // BUG-710: a nested column is skipped in EVERY segment, not only the parent's: a
            // depth-2 procedure's middle table has one too, and counting it shifted every
            // later segment's columns by one.
            if (decl == null or decl.?[0] == 0) continue;
            const nm = _allocator.dupe(u8, std.mem.sliceTo(raw, 0)) catch return null;
            segs.items[idx].append(_allocator, nm) catch return null;
        }
        if (segs.items.len == 0) return null;
        const out = _allocator.alloc([]const []const u8, segs.items.len) catch return null;
        for (segs.items, 0..) |seg, k| out[k] = seg.items;
        return out;
    }
    fn _segInterleaved(self: *_SqliteDbInner, sql: []const u8, params: []const _SqliteParam) ?_ZbrList(_SqliteRow) {
        const proc = _segProcName(sql) orelse return null;
        const names = self._segNames(proc) orelse return null;
        const isql = _segInterSql(sql) orelse return null;
        defer _allocator.free(isql);
        var stmt: *_sqlite3_stmt = undefined;
        if (sqlite3_prepare_v2(self.db, isql, -1, &stmt, null) != _SQLITE_OK) return null;
        defer _ = sqlite3_finalize(stmt);
        // a refused bind: the walk below binds again and reports it
        if (_bind(stmt, params) != _SQLITE_OK) return null;
        const bases = _allocator.alloc(usize, names.len) catch return null;
        // BUG-710: the payload starts after `_segment` and ONE key column per nesting level
        // (`_key` at depth 1; `_k1`, `_k2`... deeper), not always after two. They are counted
        // from the column names. If the segment arities then do not account for exactly every
        // column, the layout is not what this reader assumes: return null and let the walk
        // serve the query, never read shifted columns.
        const total: usize = @intCast(sqlite3_column_count(stmt));
        var acc: usize = 1;
        while (acc < total) : (acc += 1) {
            const cn = std.mem.sliceTo(sqlite3_column_name(stmt, @intCast(acc)), 0);
            const is_key = std.mem.eql(u8, cn, "_key") or
                (cn.len >= 3 and cn[0] == '_' and cn[1] == 'k' and std.ascii.isDigit(cn[2]));
            if (!is_key) break;
        }
        for (names, 0..) |segn, k| { bases[k] = acc; acc += segn.len; }
        if (acc != total) return null;
        var rows = _zbr_new(_ZbrList(_SqliteRow));
        var rc = sqlite3_step(stmt);
        while (rc == _SQLITE_ROW) : (rc = sqlite3_step(stmt)) {
            const seg64 = sqlite3_column_int64(stmt, 0);
            if (seg64 < 0 or seg64 >= names.len) return null;   // shape drift: the walk serves it
            const seg: usize = @intCast(seg64);
            var rnames = std.ArrayList([]const u8).empty;
            var vals = std.ArrayList(_SqliteVal).empty;
            rnames.append(_allocator, "_segment") catch return null;
            vals.append(_allocator, .{ .int = seg64 }) catch return null;
            for (names[seg], 0..) |nm, j| {
                rnames.append(_allocator, nm) catch return null;
                vals.append(_allocator, _colVal(stmt, @intCast(bases[seg] + j))) catch return null;
            }
            rows.append(_allocator, .{ .names = rnames.items, .vals = vals.items }) catch return null;
        }
        // BUG-716: a refusal here is the query's answer. Returning null would hand the query to
        // the walk, which would run it again and could hide this refusal behind its own result.
        if (rc != _SQLITE_DONE) {
            self._fail("querySegments", rc);
            return _zbr_new(_ZbrList(_SqliteRow));
        }
        return rows;
    }
    fn _segWalk(self: *_SqliteDbInner, sql: []const u8, params: []const _SqliteParam) _ZbrList(_SqliteRow) {
        var rows = _zbr_new(_ZbrList(_SqliteRow));
        const csql = _allocator.dupeSentinel(u8, sql, 0) catch return rows;
        defer _allocator.free(csql);
        var stmt: *_sqlite3_stmt = undefined;
        const prc = sqlite3_prepare_v2(self.db, csql, -1, &stmt, null);
        if (prc != _SQLITE_OK) {
            self._fail("querySegments", prc);
            return rows;
        }
        defer _ = sqlite3_finalize(stmt);
        const brc = _bind(stmt, params);
        if (brc != _SQLITE_OK) {
            self._fail("querySegments", brc);
            return rows;
        }
        while (true) {
            const ncols = sqlite3_column_count(stmt);   // re-read: each segment has its own shape
            var rc = sqlite3_step(stmt);
            while (rc == _SQLITE_ROW) : (rc = sqlite3_step(stmt)) {
                const seg = _SqliteProcs.sqlite3_proc_current_segment(stmt);
                var names = std.ArrayList([]const u8).empty;
                var vals = std.ArrayList(_SqliteVal).empty;
                names.append(_allocator, "_segment") catch {};
                vals.append(_allocator, .{ .int = @as(i64, seg) }) catch {};
                var ci: c_int = 0;
                while (ci < ncols) : (ci += 1) {
                    const col_name = std.mem.sliceTo(sqlite3_column_name(stmt, ci), 0);
                    names.append(_allocator, _allocator.dupe(u8, col_name) catch col_name) catch {};
                    vals.append(_allocator, _colVal(stmt, ci)) catch {};
                }
                rows.append(_allocator, .{ .names = names.items, .vals = vals.items }) catch {};
            }
            if (rc != _SQLITE_DONE) {
                self._fail("querySegments", rc);
                return _zbr_new(_ZbrList(_SqliteRow));
            }
            if (_SqliteProcs.sqlite3_proc_next_resultset(stmt) != _SQLITE_OK) break;
        }
        return rows;
    }
    pub fn _fetchSegments(self: *_SqliteDbInner, sql: []const u8, params: []const _SqliteParam) _ZbrList(_SqliteRow) {
        if (!_SqliteProcs.linked()) {
            std.debug.print("SQLite querySegments error: this SQLite has no stored procedures -- " ++
                "querySegments needs one built with them (zebra-sprocket's sqlite3.c beside the compiler, " ++
                "in vendor/sqlite/); use query() for an ordinary statement\n", .{});
            self.last_err = "this SQLite has no stored procedures (querySegments needs zebra-sprocket's sqlite3.c)";
            self.last_code = 1; // SQLITE_ERROR
            return _zbr_new(_ZbrList(_SqliteRow));
        }
        if (self._segInterleaved(sql, params)) |r| return r;
        return self._segWalk(sql, params);
    }
    pub fn querySegments_(self: *_SqliteDbInner, sql: []const u8) _ZbrList(_SqliteRow) { self._clearErr(); return self._fetchSegments(sql, &.{}); }
    pub fn querySegments_p_(self: *_SqliteDbInner, sql: []const u8, params: []const _SqliteParam) _ZbrList(_SqliteRow) { self._clearErr(); return self._fetchSegments(sql, params); }
    pub fn begin_(self: *_SqliteDbInner) void    { self._clearErr(); self._run("BEGIN",    &.{}, "begin"); }
    pub fn commit_(self: *_SqliteDbInner) void   { self._clearErr(); self._run("COMMIT",   &.{}, "commit"); }
    pub fn rollback_(self: *_SqliteDbInner) void { self._clearErr(); self._run("ROLLBACK", &.{}, "rollback"); }
    pub fn close_(self: *_SqliteDbInner) void    { _ = sqlite3_close_v2(self.db); }
    // The first column of the first row a statement answers, or null when it answers no row.
    // A `PRAGMA journal_mode=...` answers a row, so it goes through here, not through `_run`.
    // `record`: a refusal is printed and kept for lastError() (the open's own pragma);
    // journalMode() passes null -- it answers "unknown" and leaves the last error alone.
    fn _answer(self: *_SqliteDbInner, sql: [:0]const u8, record: ?[]const u8) ?[]const u8 {
        var stmt: *_sqlite3_stmt = undefined;
        const prc = sqlite3_prepare_v2(self.db, sql, -1, &stmt, null);
        if (prc != _SQLITE_OK) {
            if (record) |what| self._fail(what, prc);
            return null;
        }
        defer _ = sqlite3_finalize(stmt);
        const rc = sqlite3_step(stmt);
        if (rc != _SQLITE_ROW) {
            if (rc != _SQLITE_DONE) if (record) |what| self._fail(what, rc);
            return null;
        }
        const raw = sqlite3_column_text(stmt, 0) orelse return null;
        return _allocator.dupe(u8, std.mem.sliceTo(raw, 0)) catch null;
    }
    // Write-ahead is the default (Sqlite.open): WAL + synchronous=NORMAL -- a crash loses no
    // commit, a power cut may lose the last few, never the file. `writeAhead: false` SETS the
    // rollback journal (DELETE + FULL) rather than leaving the mode alone, because WAL is
    // stored in the file: a file an earlier open put in WAL would otherwise stay there.
    // Whatever SQLite answered is what journalMode() reports; nothing is assumed.
    pub fn _setWriteAhead(self: *_SqliteDbInner, on_: bool) void {
        _ = self._answer(if (on_) "PRAGMA journal_mode=WAL" else "PRAGMA journal_mode=DELETE", "open");
        // One open, one refusal: under a lock the second pragma would only repeat the first's
        // "database is locked" line, and overwrite lastError() with the same text (Fable, 2026-11-14).
        if (self.last_err != null) return;
        self._run(if (on_) "PRAGMA synchronous=NORMAL" else "PRAGMA synchronous=FULL", &.{}, "open");
    }
    // SQLite's own answer, read live: "wal", "delete", "memory" (a :memory: db), ... --
    // "unknown" when it answered no row. Never the mode that was asked for.
    pub fn journalMode_(self: *_SqliteDbInner) []const u8 {
        return self._answer("PRAGMA journal_mode", null) orelse "unknown";
    }
};

pub const SqliteDb  = *_SqliteDbInner;
pub const SqliteRow = _SqliteRow;

// BUG-717: `busy_ms` is how long a statement waits for another connection's lock before it is
// refused (SQLite's busy timeout); 0 refuses at once. It is set BEFORE the open's own pragmas,
// which are statements too and were refused under load ("database is locked") when it came
// after. A refused pragma leaves the connection open with lastError() set.
pub fn _sqlite_open(path: []const u8, write_ahead: bool, busy_ms_in: i64) ?SqliteDb {
    if (busy_ms_in < 0) {
        std.debug.print("Sqlite.open: busyMs {d} is negative -- it is the wait in milliseconds, 0 to refuse at once\n", .{busy_ms_in});
        return null;
    }
    const busy_ms = std.math.cast(c_int, busy_ms_in) orelse {
        std.debug.print("Sqlite.open: busyMs {d} is too large (at most {d})\n", .{ busy_ms_in, std.math.maxInt(c_int) });
        return null;
    };
    const cpath = _allocator.dupeSentinel(u8, path, 0) catch return null;
    defer _allocator.free(cpath);
    var db_raw: *_sqlite3 = undefined;
    if (sqlite3_open(cpath, &db_raw) != _SQLITE_OK) {
        std.debug.print("Sqlite.open error: {s}\n", .{sqlite3_errmsg(db_raw)});
        _ = sqlite3_close_v2(db_raw);
        return null;
    }
    const s = _allocator.create(_SqliteDbInner) catch {
        _ = sqlite3_close_v2(db_raw);
        return null;
    };
    s.* = .{ .db = db_raw };
    _ = sqlite3_busy_timeout(db_raw, busy_ms);
    s._setWriteAhead(write_ahead);
    return s;
}

// === STDLIB_PREAMBLE_GUI_START ===
// ─── GUI: backend isolation ──────────────────────────────────────────────────
// _GuiBackend is an fn-ptr struct.  Swap `_gui_active_backend` to change
// the renderer without touching user code or GuiContext.
pub const _GuiVec2 = struct { f64, f64 };
pub const _GuiBackend = struct {
    initFn:        *const fn (title: []const u8, width: i64, height: i64) anyerror!void,
    deinitFn:      *const fn () void,
    newFrameFn:    *const fn () bool,
    endFrameFn:    *const fn () void,
    textFn:        *const fn (s: []const u8) void,
    separatorFn:   *const fn () void,
    sameLineFn:    *const fn () void,
    spacingFn:     *const fn () void,
    indentFn:      *const fn () void,
    unindentFn:    *const fn () void,
    buttonFn:      *const fn (label: []const u8) bool,
    buttonIdFn:    *const fn (id: []const u8, label: []const u8) bool,
    checkboxFn:    *const fn (label: []const u8, value: bool) bool,
    sliderFn:      *const fn (label: []const u8, value: f64, min: f64, max: f64) f64,
    inputFn:       *const fn (label: []const u8, value: []const u8) []const u8,
    passwordFn:    *const fn (label: []const u8, value: []const u8) void,
    searchFn:      *const fn (label: []const u8, value: []const u8) void,
    inputMultilineFn: *const fn (label: []const u8, value: []const u8, width: f64, height: f64) []const u8,
    beginPanelFn:       *const fn (label: []const u8) void,
    endPanelFn:         *const fn () void,
    beginFormFn:        *const fn (id: []const u8) void,
    endFormFn:          *const fn () void,
    textColoredFn:      *const fn (r: f32, gv: f32, b_: f32, a: f32, s: []const u8) void,
    beginTableFn:       *const fn (id: []const u8, cols: i64) bool,
    tableSetupColumnFn: *const fn (label: []const u8) void,
    areaFn:         *const fn (id: []const u8, w: i64, h: i64) void,
    canvasWidthFn:  *const fn () f64,
    canvasHeightFn: *const fn () f64,
    lineFn:         *const fn (x1: f64, y1: f64, x2: f64, y2: f64, color: i64, thickness: f64) void,
    rectFn:         *const fn (x: f64, y: f64, w: f64, h: f64, color: i64, thickness: f64) void,
    fillRectFn:     *const fn (x: f64, y: f64, w: f64, h: f64, color: i64) void,
    circleFn:       *const fn (cx: f64, cy: f64, r: f64, color: i64, thickness: f64) void,
    fillCircleFn:   *const fn (cx: f64, cy: f64, r: f64, color: i64) void,
    drawTextFn:     *const fn (x: f64, y: f64, s: []const u8, color: i64, size: f64) void,
    tableSetupCheckColumnFn: *const fn (label: []const u8) void,
    tableSetupEditColumnFn: *const fn (label: []const u8) void,
    tableSetupButtonColumnFn: *const fn (label: []const u8) void,
    tableCheckFn: *const fn (checked: bool) void,
    tableHeadersRowFn:  *const fn () void,
    tableNextRowFn:     *const fn () void,
    tableNextColumnFn:  *const fn () void,
    endTableFn:         *const fn () void,
    beginTreeFn:   *const fn (id: []const u8) void,
    treeNodeFn:    *const fn (key: []const u8, label: []const u8, expanded: bool) void,
    treeLeafFn:    *const fn (key: []const u8, label: []const u8) void,
    treeNodeIconFn: *const fn (key: []const u8, label: []const u8, expanded: bool, icon: []const u8) void,
    treeLeafIconFn: *const fn (key: []const u8, label: []const u8, icon: []const u8) void,
    tooltipFn:     *const fn (text: []const u8) void,
    clipboardTextFn:    *const fn () []const u8,
    setClipboardTextFn: *const fn (text: []const u8) void,
    registerIconFn:     *const fn (name: []const u8, w: i64, h: i64, rgba: []const u8) void,
    treePopFn:     *const fn () void,
    endTreeFn:     *const fn () void,
    setColorFn:         *const fn (role: []const u8, r: f32, g: f32, b: f32, a: f32) void,
    setColorsDarkFn:    *const fn () void,
    setStyleFloatFn:    *const fn (name: []const u8, value: f32) void,
    setVec2Fn:          *const fn (name: []const u8, x: f32, y: f32) void,
    scaleAllSizesFn:      *const fn (scale: f32) void,
    getDpiFn:             *const fn () f32,
    ll_addLineFn:         *const fn (x1: f64, y1: f64, x2: f64, y2: f64, col: i64, thickness: f64) void,
    ll_addRectFn:         *const fn (x1: f64, y1: f64, x2: f64, y2: f64, col: i64, thickness: f64) void,
    ll_addRectFilledFn:   *const fn (x1: f64, y1: f64, x2: f64, y2: f64, col: i64) void,
    ll_addCircleFn:       *const fn (cx: f64, cy: f64, r: f64, col: i64, thickness: f64) void,
    ll_addCircleFilledFn: *const fn (cx: f64, cy: f64, r: f64, col: i64) void,
    ll_addTextFn:         *const fn (x: f64, y: f64, col: i64, text: []const u8) void,
    ll_getWindowPosFn:    *const fn () _GuiVec2,
    ll_getWindowSizeFn:   *const fn () _GuiVec2,
    ll_getCursorPosFn:    *const fn () _GuiVec2,
    ll_getMousePosFn:     *const fn () _GuiVec2,
    ll_beginGroupFn:      *const fn () void,
    ll_endGroupFn:        *const fn () void,
    beginHBoxFn: *const fn (id: []const u8, stretch: bool) void,
    endHBoxFn:   *const fn () void,
    beginVBoxFn: *const fn (id: []const u8, stretch: bool) void,
    endVBoxFn:   *const fn () void,
    progressBarFn: *const fn (label: []const u8, value: f64) void,
    comboboxFn:    *const fn (label: []const u8, items: []const []const u8, selected: i64) i64,
    radioFn:       *const fn (label: []const u8, items: []const []const u8, selected: i64) void,
    comboboxEditableFn: *const fn (label: []const u8, items: []const []const u8, text: []const u8) void,
    spinboxFn:     *const fn (label: []const u8, value: i64, min: i64, max: i64) i64,
    openFileFn:    *const fn () ?[]const u8,
    saveFileFn:    *const fn () ?[]const u8,
    openFolderFn:  *const fn () ?[]const u8,
    msgBoxFn:      *const fn (title: []const u8, description: []const u8) void,
    msgBoxErrorFn: *const fn (title: []const u8, description: []const u8) void,
};
pub const _LowLevel = struct {
    _b: *const _GuiBackend,
    pub fn addLine(ll: _LowLevel, x1: f64, y1: f64, x2: f64, y2: f64, col: i64, thickness: f64) void {
        ll._b.ll_addLineFn(x1, y1, x2, y2, col, thickness);
    }
    pub fn addRect(ll: _LowLevel, x1: f64, y1: f64, x2: f64, y2: f64, col: i64, thickness: f64) void {
        ll._b.ll_addRectFn(x1, y1, x2, y2, col, thickness);
    }
    pub fn addRectFilled(ll: _LowLevel, x1: f64, y1: f64, x2: f64, y2: f64, col: i64) void {
        ll._b.ll_addRectFilledFn(x1, y1, x2, y2, col);
    }
    pub fn addCircle(ll: _LowLevel, cx: f64, cy: f64, r: f64, col: i64, thickness: f64) void {
        ll._b.ll_addCircleFn(cx, cy, r, col, thickness);
    }
    pub fn addCircleFilled(ll: _LowLevel, cx: f64, cy: f64, r: f64, col: i64) void {
        ll._b.ll_addCircleFilledFn(cx, cy, r, col);
    }
    pub fn addText(ll: _LowLevel, x: f64, y: f64, col: i64, text: []const u8) void {
        ll._b.ll_addTextFn(x, y, col, text);
    }
    pub fn getWindowPos(ll: _LowLevel) _GuiVec2 { return ll._b.ll_getWindowPosFn(); }
    pub fn getWindowSize(ll: _LowLevel) _GuiVec2 { return ll._b.ll_getWindowSizeFn(); }
    pub fn getCursorPos(ll: _LowLevel) _GuiVec2 { return ll._b.ll_getCursorPosFn(); }
    pub fn getMousePos(ll: _LowLevel) _GuiVec2 { return ll._b.ll_getMousePosFn(); }
    pub fn beginGroup(ll: _LowLevel) void { ll._b.ll_beginGroupFn(); }
    pub fn endGroup(ll: _LowLevel) void { ll._b.ll_endGroupFn(); }
    pub fn sameLine(ll: _LowLevel) void { ll._b.sameLineFn(); }
};
pub const GuiContext = struct {
    _b: *const _GuiBackend,
    lowLevel: _LowLevel,
    _send_fn: ?*const fn(*anyopaque, *const anyopaque) void = null,
    _send_ptr: ?*anyopaque = null,
    pub fn send(self: GuiContext, msg: anytype) void {
        if (self._send_fn) |f| f(self._send_ptr.?, @ptrCast(&msg));
    }
    // MVU HIERARCHY (2026-09-18, QUICKSTART §30 "Components"): the stub-backend twin of the
    // sections' GuiContext.scope -- a child view rendered under a message MAP (ChildMsg ->
    // Msg), Elm's Html.map. Three values, no closure. The stub queue is untyped-by-size
    // (send carries no length), so the wrapper reads the child message directly.
    pub fn scope(self: GuiContext, map: anytype, view: anytype, model: anytype) void {
        const _W = _ScopeWrap(@TypeOf(map));
        var cg = GuiContext{ ._b = self._b, .lowLevel = self.lowLevel };
        if (self._send_fn) |pf| {
            cg._send_fn = _W.send;
            cg._send_ptr = @ptrCast(_W.get(pf, self._send_ptr.?, map));
        }
        if (comptime _zbr_is_fnlike(@TypeOf(view))) view(cg, model) else { var _v = view; _v.call(cg, model); }
    }
    pub fn text(self: GuiContext, s: []const u8) void { self._b.textFn(s); }
    pub fn separator(self: GuiContext) void { self._b.separatorFn(); }
    pub fn sameLine(self: GuiContext) void { self._b.sameLineFn(); }
    pub fn spacing(self: GuiContext) void { self._b.spacingFn(); }
    pub fn indent(self: GuiContext) void { self._b.indentFn(); }
    pub fn unindent(self: GuiContext) void { self._b.unindentFn(); }
    pub fn slider(self: GuiContext, label: []const u8, value: f64, min: f64, max: f64, on: anytype) void { _ = on; _ = self._b.sliderFn(label, value, min, max); }
    pub fn inputMultiline(self: GuiContext, label: []const u8, initial: []const u8, on: anytype) void { _ = on; _ = self._b.inputMultilineFn(label, initial, 0, 0); }
    pub fn textColored(self: GuiContext, r: f64, gv: f64, b_: f64, a: f64, s: []const u8) void {
        self._b.textColoredFn(@floatCast(r), @floatCast(gv), @floatCast(b_), @floatCast(a), s);
    }
    pub fn beginTable(self: GuiContext, id: []const u8, cols: i64) bool { return self._b.beginTableFn(id, cols); }
    pub fn tableSetupColumn(self: GuiContext, label: []const u8) void { self._b.tableSetupColumnFn(label); }
    pub fn tableSetupCheckColumn(self: GuiContext, label: []const u8, on: anytype) void { _ = on; self._b.tableSetupCheckColumnFn(label); }
    pub fn tableSetupEditColumn(self: GuiContext, label: []const u8, on: anytype) void { _ = on; self._b.tableSetupEditColumnFn(label); }
    pub fn tableSetupButtonColumn(self: GuiContext, label: []const u8, on: anytype) void { _ = on; self._b.tableSetupButtonColumnFn(label); }
    pub fn tableCheck(self: GuiContext, checked: bool) void { self._b.tableCheckFn(checked); }
    pub fn tableHeadersRow(self: GuiContext) void { self._b.tableHeadersRowFn(); }
    pub fn tableNextRow(self: GuiContext) void { self._b.tableNextRowFn(); }
    pub fn tableNextColumn(self: GuiContext) void { self._b.tableNextColumnFn(); }
    pub fn endTable(self: GuiContext) void { self._b.endTableFn(); }
    pub fn beginTree(self: GuiContext, id: []const u8, onSelect: anytype, onActivate: anytype, onExpand: anytype) void { _ = onSelect; _ = onActivate; _ = onExpand; self._b.beginTreeFn(id); }
    pub fn treeNode(self: GuiContext, key: []const u8, label: []const u8, expanded: bool) void { self._b.treeNodeFn(key, label, expanded); }
    pub fn treeLeaf(self: GuiContext, key: []const u8, label: []const u8) void { self._b.treeLeafFn(key, label); }
    // 2026-09-23: a node with an icon from the built-in set ("folder", "file", "dot", "warn";
    // any other name draws none), a tooltip on the widget emitted just before, and the clipboard.
    pub fn treeNodeIcon(self: GuiContext, key: []const u8, label: []const u8, expanded: bool, icon: []const u8) void { self._b.treeNodeIconFn(key, label, expanded, icon); }
    pub fn treeLeafIcon(self: GuiContext, key: []const u8, label: []const u8, icon: []const u8) void { self._b.treeLeafIconFn(key, label, icon); }
    pub fn tooltip(self: GuiContext, tip: []const u8) void { self._b.tooltipFn(tip); }
    pub fn treePop(self: GuiContext) void { self._b.treePopFn(); }
    pub fn endTree(self: GuiContext) void { self._b.endTreeFn(); }
    pub fn setColor(self: GuiContext, role: []const u8, r: f64, g: f64, b: f64, a: f64) void {
        self._b.setColorFn(role, @floatCast(r), @floatCast(g), @floatCast(b), @floatCast(a));
    }
    pub fn setColorsDark(self: GuiContext) void { self._b.setColorsDarkFn(); }
    pub fn setStyleFloat(self: GuiContext, name: []const u8, value: f64) void {
        self._b.setStyleFloatFn(name, @floatCast(value));
    }
    pub fn setVec2(self: GuiContext, name: []const u8, x: f64, y: f64) void {
        self._b.setVec2Fn(name, @floatCast(x), @floatCast(y));
    }
    pub fn scaleAllSizes(self: GuiContext, scale: f64) void {
        self._b.scaleAllSizesFn(@floatCast(scale));
    }
    pub fn getDpi(self: GuiContext) f64 { return @floatCast(self._b.getDpiFn()); }
    // ── message-carrying forms, stub twins (2026-09-21) ──────────────────────────
    // The stub backend is one frame that prints what the view declares and never fires an
    // event, so a message-carrying widget prints its label and drops the message. Until
    // 2026-09-21 the stub had none of these: a program using `button(label, msg)` (then
    // `action`), `toggle`, `field`, a menu or `every` compiled under the front end and
    // failed inside zig under the DEFAULT backend, which is why no smoke fixture could
    // use them. The value-returning `button`/`buttonId`/`checkbox`/`input` are gone.
    pub fn button(self: GuiContext, label: []const u8, msg: anytype) void { _ = msg; _ = self._b.buttonFn(label); }
    pub fn toggle(self: GuiContext, label: []const u8, checked: bool, on: anytype) void { _ = on; _ = self._b.checkboxFn(label, checked); }
    pub fn field(self: GuiContext, label: []const u8, initial: []const u8, on: anytype) void { _ = on; _ = self._b.inputFn(label, initial); }
    pub fn password(self: GuiContext, label: []const u8, initial: []const u8, on: anytype) void { _ = on; self._b.passwordFn(label, initial); }
    pub fn search(self: GuiContext, label: []const u8, initial: []const u8, on: anytype) void { _ = on; self._b.searchFn(label, initial); }
    pub fn every(self: GuiContext, ms: i64, msg: anytype) void { _ = self; _ = msg; std.debug.print("[gui] every: {d} ms\n", .{ms}); }
    pub fn beginMenu(self: GuiContext, name: []const u8) void { _ = self; std.debug.print("[gui] menu: {s}\n", .{name}); }
    pub fn menuItem(self: GuiContext, label: []const u8, msg: anytype) void { _ = self; _ = msg; std.debug.print("[gui] menuItem: {s}\n", .{label}); }
    pub fn menuSeparator(self: GuiContext) void { _ = self; std.debug.print("[gui] menuSeparator\n", .{}); }
    pub fn menuQuit(self: GuiContext) void { _ = self; std.debug.print("[gui] menuQuit\n", .{}); }
    pub fn endMenu(self: GuiContext) void { _ = self; }
    pub fn beginToolbar(self: GuiContext) void { _ = self; std.debug.print("[gui] toolbar\n", .{}); }
    pub fn tool(self: GuiContext, label: []const u8, msg: anytype) void { _ = self; _ = msg; std.debug.print("[gui] tool: {s}\n", .{label}); }
    pub fn toolIcon(self: GuiContext, label: []const u8, icon: []const u8, tip: []const u8, msg: anytype) void { _ = self; _ = msg; _ = tip; std.debug.print("[gui] tool: {s} [{s}]\n", .{ label, icon }); }
    pub fn toolSeparator(self: GuiContext) void { _ = self; std.debug.print("[gui] toolSeparator\n", .{}); }
    pub fn toolEnabled(self: GuiContext, enabled: bool) void { _ = self; _ = enabled; }
    pub fn endToolbar(self: GuiContext) void { _ = self; }
    pub fn beginPanel(self: GuiContext, label: []const u8) void { self._b.beginPanelFn(label); }
    pub fn beginForm(self: GuiContext, id: []const u8) void { self._b.beginFormFn(id); }
    pub fn endForm(self: GuiContext, id: []const u8) void { _ = id; self._b.endFormFn(); }
    pub fn endPanel(self: GuiContext, label: []const u8) void { _ = label; self._b.endPanelFn(); }
    pub fn hotkey(self: GuiContext, vk: i64, mods: i64) void { _ = self; _ = vk; _ = mods; }
    pub fn takeKey(self: GuiContext) i64 { _ = self; return 0; }
    pub fn tableSelectedRow(self: GuiContext, id: []const u8) i64 { _ = self; _ = id; return -1; }
    pub fn tableActivatedRow(self: GuiContext, id: []const u8) i64 { _ = self; _ = id; return -1; }
    pub fn minSize(self: GuiContext, id: []const u8, width: i64, height: i64) void { _ = self; _ = id; _ = width; _ = height; }
    // A drawing surface: `draw: def(g: Gui)` paints with the verbs below; `on: def(x: float,
    // y: float, button: int): Msg` on a mouse press. The stub calls draw once, so the verbs print.
    pub fn area(self: GuiContext, id: []const u8, w: i64, h: i64, draw: anytype, on: anytype) void {
        _ = on;
        self._b.areaFn(id, w, h);
        if (comptime _zbr_is_fnlike(@TypeOf(draw))) draw(self) else { var _c = draw; _c.call(self); }
    }
    // A canvas (2026-09-23): an area that also gets mouse move/release/enter/leave and keys
    // (`onMouse: def(ev, x, y, b): Msg`, `onKey: def(vk, mods, down): Msg`). The stub draws once.
    pub fn canvas(self: GuiContext, id: []const u8, w: i64, h: i64, draw: anytype, onMouse: anytype, onKey: anytype) void {
        _ = onMouse; _ = onKey;
        std.debug.print("[gui] canvas: {s} {d}x{d}\n", .{ id, w, h });
        if (comptime _zbr_is_fnlike(@TypeOf(draw))) draw(self) else { var _c = draw; _c.call(self); }
    }
    // ── drawing, valid inside an area's draw closure (no-ops elsewhere) ──
    // colours are 0xRRGGBB ints; coordinates are floats in the area's own pixels.
    pub fn canvasWidth(self: GuiContext) f64 { return self._b.canvasWidthFn(); }
    pub fn canvasHeight(self: GuiContext) f64 { return self._b.canvasHeightFn(); }
    pub fn line(self: GuiContext, x1: f64, y1: f64, x2: f64, y2: f64, color: i64, thickness: f64) void { self._b.lineFn(x1, y1, x2, y2, color, thickness); }
    pub fn rect(self: GuiContext, x: f64, y: f64, w: f64, h: f64, color: i64, thickness: f64) void { self._b.rectFn(x, y, w, h, color, thickness); }
    pub fn fillRect(self: GuiContext, x: f64, y: f64, w: f64, h: f64, color: i64) void { self._b.fillRectFn(x, y, w, h, color); }
    pub fn circle(self: GuiContext, cx: f64, cy: f64, r: f64, color: i64, thickness: f64) void { self._b.circleFn(cx, cy, r, color, thickness); }
    pub fn fillCircle(self: GuiContext, cx: f64, cy: f64, r: f64, color: i64) void { self._b.fillCircleFn(cx, cy, r, color); }
    pub fn drawText(self: GuiContext, x: f64, y: f64, s: []const u8, color: i64, size: f64) void { self._b.drawTextFn(x, y, s, color, size); }
    // Tabs on the stub (2026-09-23): prints, like the rest of the message-form family. Found by
    // tools/gui_surface_drift.py on its first run -- a program with g.beginTabs failed inside zig
    // under the DEFAULT backend while both native sections had them.
    pub fn beginTabs(self: GuiContext, id: []const u8, stretch: bool) void { _ = self; _ = stretch; std.debug.print("[gui] tabs: {s}\n", .{id}); }
    pub fn beginTabPage(self: GuiContext, id: []const u8, label: []const u8) void { _ = self; _ = id; std.debug.print("[gui] tab: {s}\n", .{label}); }
    pub fn endTabPage(self: GuiContext) void { _ = self; }
    pub fn endTabs(self: GuiContext) void { _ = self; std.debug.print("[gui] ---\n", .{}); }
    pub fn tabSelected(self: GuiContext, id: []const u8) i64 { _ = self; _ = id; return 0; }
    pub fn selectTab(self: GuiContext, id: []const u8, index: i64) void { _ = self; _ = id; _ = index; }
    pub fn beginHBox(self: GuiContext, id: []const u8, stretch: bool) void { self._b.beginHBoxFn(id, stretch); }
    pub fn endHBox(self: GuiContext) void { self._b.endHBoxFn(); }
    pub fn beginVBox(self: GuiContext, id: []const u8, stretch: bool) void { self._b.beginVBoxFn(id, stretch); }
    pub fn endVBox(self: GuiContext) void { self._b.endVBoxFn(); }
    pub fn vbox(self: GuiContext, id: []const u8, stretch: bool) _GuiVBox { return .{ ._b = self._b, ._id = id, ._stretch = stretch }; }
    pub fn hbox(self: GuiContext, id: []const u8, stretch: bool) _GuiHBox { return .{ ._b = self._b, ._id = id, ._stretch = stretch }; }
    pub fn progressBar(self: GuiContext, label: []const u8, value: f64) void { self._b.progressBarFn(label, value); }
    pub fn combobox(self: GuiContext, label: []const u8, items: anytype, selected: i64, on: anytype) void { _ = on; _ = self._b.comboboxFn(label, items.items, selected); }
    pub fn radio(self: GuiContext, label: []const u8, items: anytype, selected: i64, on: anytype) void { _ = on; self._b.radioFn(label, items.items, selected); }
    pub fn comboboxEditable(self: GuiContext, label: []const u8, items: anytype, initial: []const u8, on: anytype) void { _ = on; self._b.comboboxEditableFn(label, items.items, initial); }
    pub fn spinbox(self: GuiContext, label: []const u8, value: i64, min: i64, max: i64, on: anytype) void { _ = on; _ = self._b.spinboxFn(label, value, min, max); }
    pub fn openFile(self: GuiContext) ?[]const u8 { return self._b.openFileFn(); }
    pub fn saveFile(self: GuiContext) ?[]const u8 { return self._b.saveFileFn(); }
    pub fn openFolder(self: GuiContext) ?[]const u8 { return self._b.openFolderFn(); }
    pub fn msgBox(self: GuiContext, title: []const u8, description: []const u8) void { self._b.msgBoxFn(title, description); }
    pub fn msgBoxError(self: GuiContext, title: []const u8, description: []const u8) void { self._b.msgBoxErrorFn(title, description); }
};
pub const _GuiVBox = struct {
    _b: *const _GuiBackend,
    _id: []const u8,
    _stretch: bool,
    pub fn begin(self: _GuiVBox) void { self._b.beginVBoxFn(self._id, self._stretch); }
    pub fn end(self: _GuiVBox) void { self._b.endVBoxFn(); }
};
pub const _GuiHBox = struct {
    _b: *const _GuiBackend,
    _id: []const u8,
    _stretch: bool,
    pub fn begin(self: _GuiHBox) void { self._b.beginHBoxFn(self._id, self._stretch); }
    pub fn end(self: _GuiHBox) void { self._b.endHBoxFn(); }
};
pub const Gui = GuiContext;
// Stub-backend twin of the sections' _ScopeWrap (see the tui section for the argument):
// one heap instance per (parent send, parent queue, map), found again on re-render.
fn _ScopeWrap(comptime MapT: type) type {
    const is_fn = _zbr_is_fnlike(MapT);
    const ChildMsg = if (is_fn) _zbr_fn_info_param(@typeInfo(MapT).@"fn", 0) else _zbr_fn_info_param(@typeInfo(@TypeOf(MapT.call)).@"fn", 1);
    const SendFn = *const fn (*anyopaque, *const anyopaque) void;
    const MapStore = if (is_fn) *const MapT else MapT;
    return struct {
        parent_fn: SendFn,
        parent_ptr: *anyopaque,
        map: MapStore,
        next: ?*@This(),
        var head: ?*@This() = null;
        fn get(pf: SendFn, pp: *anyopaque, map: MapT) *@This() {
            const ms: MapStore = map;
            var it = head;
            while (it) |w| : (it = w.next) {
                if (w.parent_fn == pf and w.parent_ptr == pp and (!is_fn or w.map == ms)) {
                    if (!is_fn) w.map = ms;
                    return w;
                }
            }
            const w = _allocator.create(@This()) catch @panic("OOM");
            w.* = .{ .parent_fn = pf, .parent_ptr = pp, .map = ms, .next = head };
            head = w;
            return w;
        }
        fn send(ctx: *anyopaque, mp: *const anyopaque) void {
            const w: *@This() = @ptrCast(@alignCast(ctx));
            const cm: ChildMsg = (@as(*const ChildMsg, @ptrCast(@alignCast(mp)))).*;
            const pm = if (comptime is_fn) w.map(cm) else blk: { var m = w.map; break :blk m.call(cm); };
            w.parent_fn(w.parent_ptr, @ptrCast(&pm));
        }
    };
}
pub fn _gui_mvu_run(title: []const u8, width: i64, height: i64, _mvu_init: anytype, _mvu_update: anytype, _mvu_view: anytype) void {
    _gui_active_backend.initFn(title, width, height) catch @panic("gui init failed");
    defer _gui_active_backend.deinitFn();
    const MsgType = comptime blk: {
        if (_zbr_is_fnlike(@TypeOf(_mvu_update)))
            break :blk _zbr_fn_info_param(@typeInfo(@TypeOf(_mvu_update)).@"fn", 1)
        else
            break :blk _zbr_fn_info_param(@typeInfo(@TypeOf(@TypeOf(_mvu_update).call)).@"fn", 2);
    };
    const _MvuQueue = struct { buf: [32]MsgType = undefined, len: usize = 0 };
    var _pq = _MvuQueue{};
    const _sfn = struct {
        fn send(ctx: *anyopaque, mp: *const anyopaque) void {
            const q: *_MvuQueue = @ptrCast(@alignCast(ctx));
            if (q.len < 32) { q.buf[q.len] = (@as(*const MsgType, @ptrCast(@alignCast(mp)))).* ; q.len += 1; }
        }
    }.send;
    var _model = if (comptime _zbr_is_fnlike(@TypeOf(_mvu_init))) _mvu_init() else blk: { var _m = _mvu_init; break :blk _m.call(); };
    const _g = GuiContext{ ._b = &_gui_active_backend, .lowLevel = .{ ._b = &_gui_active_backend }, ._send_fn = _sfn, ._send_ptr = &_pq };
    while (_gui_active_backend.newFrameFn()) {
        if (comptime _zbr_is_fnlike(@TypeOf(_mvu_view))) _mvu_view(_g, _model) else { var _mv = _mvu_view; _mv.call(_g, _model); }
        for (_pq.buf[0.._pq.len]) |msg| {
            if (comptime _zbr_is_fnlike(@TypeOf(_mvu_update)))
                _model = _mvu_update(_model, msg)
            else { var _mu = _mvu_update; _model = _mu.call(_model, msg); }
        }
        _pq.len = 0;
        _gui_active_backend.endFrameFn();
    }
}
// ─── CodeEditor widget — text buffer stub (no native editor) ─────────────────
// The whole CodeEditor surface, so a program that compiles on tui/libui compiles
// here too (2026-09-23: examples/editor_events_smoke.zbr found `hotkey` missing --
// the stub had the ten methods of 2026-08 and none of the language/event ones).
pub const _CodeEditor = struct { text: []const u8, read_only: bool, lang: []const u8 = "zebra" };
pub fn _code_editor_new() *_CodeEditor {
    const _ed = _allocator.create(_CodeEditor) catch @panic("OOM");
    _ed.* = .{ .text = "", .read_only = false };
    return _ed;
}
pub fn _code_editor_new_lang(name: []const u8) *_CodeEditor { const _ed = _code_editor_new(); _ed.lang = _stub_lang_norm(name); return _ed; }
pub fn _code_editor_new_for_file(path: []const u8) *_CodeEditor {
    const _ed = _code_editor_new();
    var i = path.len;
    while (i > 0) : (i -= 1) { if (path[i - 1] == '.') { _ed.lang = _stub_lang_norm(path[i..]); break; } if (path[i - 1] == '/' or path[i - 1] == '\\') break; }
    return _ed;
}
// Same name normalisation as the tui and libui backends, so getLanguage() agrees.
pub fn _stub_lang_norm(n: []const u8) []const u8 {
    if (std.mem.eql(u8, n, "zebra") or std.mem.eql(u8, n, "zbr")) return "zebra";
    if (std.mem.eql(u8, n, "c") or std.mem.eql(u8, n, "h") or std.mem.eql(u8, n, "cpp") or std.mem.eql(u8, n, "cxx") or std.mem.eql(u8, n, "cc") or std.mem.eql(u8, n, "hpp")) return "c";
    if (std.mem.eql(u8, n, "zig") or std.mem.eql(u8, n, "zon")) return "zig";
    return "text";
}
pub fn _code_editor_set_language(_ed: *_CodeEditor, name: []const u8) void { _ed.lang = _stub_lang_norm(name); }
pub fn _code_editor_get_language(_ed: *_CodeEditor) []const u8 { return _ed.lang; }
pub fn _code_editor_restyle(_ed: *_CodeEditor) void { _ = _ed; }
pub fn _code_editor_take_modified(_ed: *_CodeEditor) bool { _ = _ed; return false; }
pub fn _code_editor_take_char_added(_ed: *_CodeEditor) i64 { _ = _ed; return 0; }
pub fn _code_editor_take_margin_click(_ed: *_CodeEditor) i64 { _ = _ed; return -1; }
pub fn _code_editor_hotkey(_ed: *_CodeEditor, vk: i64, mods: i64) void { _ = _ed; _ = vk; _ = mods; }
pub fn _code_editor_take_key(_ed: *_CodeEditor) i64 { _ = _ed; return 0; }
pub fn _code_editor_set_text(_ed: *_CodeEditor, text: []const u8) void { _ed.text = text; }
pub fn _code_editor_get_text(_ed: *_CodeEditor) []const u8 { return _ed.text; }
pub fn _code_editor_set_readonly(_ed: *_CodeEditor, v: bool) void { _ed.read_only = v; }
pub fn _code_editor_render(_ed: *_CodeEditor, _g: GuiContext, id: []const u8, w: f64, h: f64) void {
    // Through the backend table, not the message-form `GuiContext.inputMultiline`
    // (which takes a closure since the §6c cut and passes 0x0): the stub's
    // editor is a text buffer, so the width/height still reach the print.
    const _r = _g._b.inputMultilineFn(id, _ed.text, w, h);
    if (!_ed.read_only) { _ed.text = _r; }
}
pub fn _code_editor_set_error_markers(_ed: *_CodeEditor, _m: anytype) void { _ = _ed; _ = _m; }
pub fn _code_editor_get_cursor_line(_ed: *_CodeEditor) i64 { _ = _ed; return 1; }
pub fn _code_editor_get_cursor_col(_ed: *_CodeEditor) i64 { _ = _ed; return 1; }
pub fn _code_editor_set_cursor_position(_ed: *_CodeEditor, line: i64, col: i64) void { _ = _ed; _ = line; _ = col; }
// No Scintilla on the stub: the hatch answers 0 for every message, as the tui section did
// (BUG-693 -- the stub is the headless backend since Zig 0.17 refused tui).
pub fn _code_editor_sci(_ed: *_CodeEditor, msg: i64, wparam: i64, lparam: i64) i64 { _ = _ed; _ = msg; _ = wparam; _ = lparam; return 0; }
pub fn _code_editor_sci_str(_ed: *_CodeEditor, msg: i64, wparam: i64, text: []const u8) i64 { _ = _ed; _ = msg; _ = wparam; _ = text; return 0; }
// ─── Stub backend (single frame, prints to stderr) ───────────────────────────
pub fn _stub_init(title: []const u8, width: i64, height: i64) anyerror!void {
    _ = title; _ = width; _ = height;
}
pub fn _stub_deinit() void {}
pub var _stub_frame_count: u32 = 0;
var _stub_frames_wanted: u32 = 0;
// Frames the stub renders before Gui.run returns: 1, or $ZEBRA_GUI_STUB_FRAMES. The knob
// lets a gate drive the MVU loop headless past per-frame resource limits (BUG-358's
// 65th-frame closure-pool exhaustion) -- the tui backend did that until it was dropped with
// the Zig 0.17 move (gui_scaffold_check.sh). A value that is not a positive integer is
// refused, never read as 1: a gate asking for 100 frames must not silently get one.
fn _stub_frames() u32 {
    if (_stub_frames_wanted == 0) {
        _stub_frames_wanted = 1;
        if (_sys_getenv("ZEBRA_GUI_STUB_FRAMES")) |s| {
            const n = std.fmt.parseInt(u32, s, 10) catch 0;
            if (n == 0) @panic("ZEBRA_GUI_STUB_FRAMES must be a positive integer");
            _stub_frames_wanted = n;
        }
    }
    return _stub_frames_wanted;
}
pub fn _stub_new_frame() bool {
    if (_stub_frame_count >= _stub_frames()) return false;
    _stub_frame_count += 1;
    // Only under the knob: a gate counts these to prove the loop really ran N frames.
    if (_stub_frames() > 1) std.debug.print("[gui] frame {d}\n", .{_stub_frame_count});
    return true;
}
pub fn _stub_end_frame() void {}
pub fn _stub_text(s: []const u8) void { std.debug.print("[gui] text: {s}\n", .{s}); }
pub fn _stub_separator() void { std.debug.print("[gui] ---\n", .{}); }
pub fn _stub_same_line() void { std.debug.print("[gui] sameLine\n", .{}); }
pub fn _stub_spacing() void { std.debug.print("[gui] spacing\n", .{}); }
pub fn _stub_indent() void { std.debug.print("[gui] indent\n", .{}); }
pub fn _stub_unindent() void { std.debug.print("[gui] unindent\n", .{}); }
pub fn _stub_button_id(id: []const u8, label: []const u8) bool { _ = id; return _stub_button(label); }
fn _stub_button(label: []const u8) bool {
    std.debug.print("[gui] button: {s}\n", .{label});
    return false;
}
pub fn _stub_checkbox(label: []const u8, value: bool) bool {
    std.debug.print("[gui] checkbox: {s} = {}\n", .{ label, value });
    return value;
}
pub fn _stub_slider(label: []const u8, value: f64, min: f64, max: f64) f64 {
    std.debug.print("[gui] slider: {s} = {d} [{d}, {d}]\n", .{ label, value, min, max });
    return value;
}
pub fn _stub_input(label: []const u8, value: []const u8) []const u8 {
    std.debug.print("[gui] input: {s} = {s}\n", .{ label, value });
    return value;
}
pub fn _stub_input_multiline(label: []const u8, value: []const u8, width: f64, height: f64) []const u8 {
    std.debug.print("[gui] inputMultiline: {s} ({d}x{d})\n", .{ label, width, height });
    return value;
}
pub fn _stub_begin_panel(label: []const u8) void {
    std.debug.print("[gui] panel: {s}\n", .{label});
}
pub fn _stub_end_panel() void {}
pub fn _stub_begin_form(id: []const u8) void { std.debug.print("[gui] form: {s}\n", .{id}); }
pub fn _stub_end_form() void {}
pub fn _stub_text_colored(r: f32, gv: f32, b_: f32, a: f32, s: []const u8) void { _ = r; _ = gv; _ = b_; _ = a; std.debug.print("[gui] textColored: {s}\n", .{s}); }
pub fn _stub_begin_table(id: []const u8, cols: i64) bool { std.debug.print("[gui] beginTable: {s} cols={d}\n", .{ id, cols }); return true; }
pub fn _stub_area(id: []const u8, w: i64, h: i64) void { std.debug.print("[gui] area: {s} {d}x{d}\n", .{id, w, h}); }
pub fn _stub_canvas_w() f64 { return 0; }
pub fn _stub_canvas_h() f64 { return 0; }
pub fn _stub_line(x1: f64, y1: f64, x2: f64, y2: f64, color: i64, t: f64) void { std.debug.print("[gui] line ({d:.0},{d:.0})-({d:.0},{d:.0}) #{x:0>6} t={d:.1}\n", .{x1, y1, x2, y2, @as(u32, @intCast(color & 0xffffff)), t}); }
pub fn _stub_rect(x: f64, y: f64, w: f64, h: f64, color: i64, t: f64) void { std.debug.print("[gui] rect ({d:.0},{d:.0}) {d:.0}x{d:.0} #{x:0>6} t={d:.1}\n", .{x, y, w, h, @as(u32, @intCast(color & 0xffffff)), t}); }
pub fn _stub_fill_rect(x: f64, y: f64, w: f64, h: f64, color: i64) void { std.debug.print("[gui] fillRect ({d:.0},{d:.0}) {d:.0}x{d:.0} #{x:0>6}\n", .{x, y, w, h, @as(u32, @intCast(color & 0xffffff))}); }
pub fn _stub_circle(cx: f64, cy: f64, r: f64, color: i64, t: f64) void { std.debug.print("[gui] circle ({d:.0},{d:.0}) r={d:.0} #{x:0>6} t={d:.1}\n", .{cx, cy, r, @as(u32, @intCast(color & 0xffffff)), t}); }
pub fn _stub_fill_circle(cx: f64, cy: f64, r: f64, color: i64) void { std.debug.print("[gui] fillCircle ({d:.0},{d:.0}) r={d:.0} #{x:0>6}\n", .{cx, cy, r, @as(u32, @intCast(color & 0xffffff))}); }
pub fn _stub_draw_text(x: f64, y: f64, s: []const u8, color: i64, size: f64) void { std.debug.print("[gui] drawText ({d:.0},{d:.0}) \"{s}\" #{x:0>6} size={d:.0}\n", .{x, y, s, @as(u32, @intCast(color & 0xffffff)), size}); }
pub fn _stub_table_setup_check_column(label: []const u8) void { std.debug.print("[gui] tableSetupCheckColumn: {s}\n", .{label}); }
pub fn _stub_table_setup_edit_column(label: []const u8) void { std.debug.print("[gui] tableSetupEditColumn: {s}\n", .{label}); }
pub fn _stub_table_setup_button_column(label: []const u8) void { std.debug.print("[gui] tableSetupButtonColumn: {s}\n", .{label}); }
pub fn _stub_table_check(checked: bool) void { std.debug.print("[gui] tableCheck: {}\n", .{checked}); }
pub fn _stub_table_setup_column(label: []const u8) void { std.debug.print("[gui] tableSetupColumn: {s}\n", .{label}); }
pub fn _stub_table_headers_row() void {}
pub fn _stub_table_next_row() void {}
pub fn _stub_table_next_column() void {}
pub fn _stub_end_table() void {}
var _stub_tree_depth: usize = 0;
pub fn _stub_begin_tree(id: []const u8) void { std.debug.print("[gui] beginTree: {s}\n", .{id}); _stub_tree_depth = 0; }
pub fn _stub_tree_node(key: []const u8, label: []const u8, expanded: bool) void { std.debug.print("[gui] tree d={d} {s} {s} ({s})\n", .{ _stub_tree_depth, if (expanded) "v" else ">", label, key }); _stub_tree_depth += 1; }
pub fn _stub_tree_leaf(key: []const u8, label: []const u8) void { std.debug.print("[gui] tree d={d} - {s} ({s})\n", .{ _stub_tree_depth, label, key }); }
pub fn _stub_tree_node_icon(key: []const u8, label: []const u8, expanded: bool, icon: []const u8) void { std.debug.print("[gui] tree d={d} {s} {s} ({s}) [{s}]\n", .{ _stub_tree_depth, if (expanded) "v" else ">", label, key, icon }); _stub_tree_depth += 1; }
pub fn _stub_tree_leaf_icon(key: []const u8, label: []const u8, icon: []const u8) void { std.debug.print("[gui] tree d={d} - {s} ({s}) [{s}]\n", .{ _stub_tree_depth, label, key, icon }); }
pub fn _stub_tooltip(text: []const u8) void { std.debug.print("[gui] tooltip: {s}\n", .{text}); }
// The stub's clipboard is a process-local string, so a copy-then-paste program prints the
// same text it copied. Every backend's clipboardTextFn hands back bytes the caller owns for
// the frame; the stub's live until the next set.
pub var _stub_clip: []const u8 = "";
pub fn _stub_clipboard_text() []const u8 { return _stub_clip; }
pub fn _stub_set_clipboard_text(text: []const u8) void { _stub_clip = _allocator.dupe(u8, text) catch ""; std.debug.print("[gui] clipboard: {s}\n", .{text}); }
pub fn _gui_clipboard_text() []const u8 { return _gui_active_backend.clipboardTextFn(); }
pub fn _gui_set_clipboard_text(text: []const u8) void { _gui_active_backend.setClipboardTextFn(text); }
// Gui.registerIcon(name, w, h, rgba) (2026-09-23): straight-alpha RGBA bytes, w*h*4 of them, under a
// name treeNodeIcon/treeLeafIcon then accept beside the built-in set. The stub prints; TUI ignores.
pub fn _stub_register_icon(name: []const u8, w: i64, h: i64, rgba: []const u8) void { std.debug.print("[gui] registerIcon: {s} {d}x{d} ({d} bytes)\n", .{ name, w, h, rgba.len }); }
pub fn _gui_register_icon(name: []const u8, w: i64, h: i64, rgba: []const u8) void { _gui_active_backend.registerIconFn(name, w, h, rgba); }
pub fn _stub_tree_pop() void { if (_stub_tree_depth > 0) _stub_tree_depth -= 1; }
pub fn _stub_end_tree() void {}
pub fn _stub_set_color(role: []const u8, r: f32, g: f32, b: f32, a: f32) void { _ = role; _ = r; _ = g; _ = b; _ = a; }
pub fn _stub_set_colors_dark() void {}
pub fn _stub_set_style_float(name: []const u8, value: f32) void { _ = name; _ = value; }
pub fn _stub_set_vec2(name: []const u8, x: f32, y: f32) void { _ = name; _ = x; _ = y; }
pub fn _stub_scale_all_sizes(scale: f32) void { _ = scale; }
pub fn _stub_get_dpi() f32 { return 1.0; }
pub fn _stub_ll_add_line(x1: f64, y1: f64, x2: f64, y2: f64, col: i64, thickness: f64) void { _ = x1; _ = y1; _ = x2; _ = y2; _ = col; _ = thickness; }
pub fn _stub_ll_add_rect(x1: f64, y1: f64, x2: f64, y2: f64, col: i64, thickness: f64) void { _ = x1; _ = y1; _ = x2; _ = y2; _ = col; _ = thickness; }
pub fn _stub_ll_add_rect_filled(x1: f64, y1: f64, x2: f64, y2: f64, col: i64) void { _ = x1; _ = y1; _ = x2; _ = y2; _ = col; }
pub fn _stub_ll_add_circle(cx: f64, cy: f64, r: f64, col: i64, thickness: f64) void { _ = cx; _ = cy; _ = r; _ = col; _ = thickness; }
pub fn _stub_ll_add_circle_filled(cx: f64, cy: f64, r: f64, col: i64) void { _ = cx; _ = cy; _ = r; _ = col; }
pub fn _stub_ll_add_text(x: f64, y: f64, col: i64, text: []const u8) void { _ = x; _ = y; _ = col; _ = text; }
pub fn _stub_ll_get_window_pos() _GuiVec2 { return .{ 0, 0 }; }
pub fn _stub_ll_get_window_size() _GuiVec2 { return .{ 800, 600 }; }
pub fn _stub_ll_get_cursor_pos() _GuiVec2 { return .{ 0, 0 }; }
pub fn _stub_ll_get_mouse_pos() _GuiVec2 { return .{ 0, 0 }; }
pub fn _stub_ll_begin_group() void {}
pub fn _stub_ll_end_group() void {}
pub fn _stub_begin_hbox(id: []const u8, stretch: bool) void { _ = id; _ = stretch; }
pub fn _stub_end_hbox() void {}
pub fn _stub_begin_vbox(id: []const u8, stretch: bool) void { _ = id; _ = stretch; }
pub fn _stub_end_vbox() void {}
pub fn _stub_progressbar(_l: []const u8, _v: f64) void { std.debug.print("[gui] progressBar: {s} {d:.1}%\n", .{_l, _v * 100.0}); }
pub fn _stub_combobox(_l: []const u8, _items: []const []const u8, _sel: i64) i64 { std.debug.print("[gui] combobox: {s} sel={d}/{d}\n", .{_l, _sel, _items.len}); return _sel; }
pub fn _stub_password(_l: []const u8, _v: []const u8) void { std.debug.print("[gui] password: {s} ({d} chars)\n", .{_l, _v.len}); }
pub fn _stub_search(_l: []const u8, _v: []const u8) void { std.debug.print("[gui] search: {s} = {s}\n", .{_l, _v}); }
pub fn _stub_combobox_editable(_l: []const u8, _items: []const []const u8, _t: []const u8) void { std.debug.print("[gui] comboboxEditable: {s} = {s} ({d} items)\n", .{_l, _t, _items.len}); }
pub fn _stub_radio(_l: []const u8, _items: []const []const u8, _sel: i64) void { std.debug.print("[gui] radio: {s} sel={d}/{d}\n", .{_l, _sel, _items.len}); }
pub fn _stub_spinbox(_l: []const u8, _v: i64, _min: i64, _max: i64) i64 { std.debug.print("[gui] spinbox: {s} val={d} [{d},{d}]\n", .{_l, _v, _min, _max}); return _v; }
pub fn _stub_open_file() ?[]const u8 { std.debug.print("[gui] openFile (no window)\n", .{}); return null; }
pub fn _stub_save_file() ?[]const u8 { std.debug.print("[gui] saveFile (no window)\n", .{}); return null; }
pub fn _stub_open_folder() ?[]const u8 { std.debug.print("[gui] openFolder (no window)\n", .{}); return null; }
pub fn _stub_msg_box(_t: []const u8, _m: []const u8) void { std.debug.print("[gui] msgBox: {s}: {s}\n", .{_t, _m}); }
pub fn _stub_msg_box_error(_t: []const u8, _m: []const u8) void { std.debug.print("[gui] msgBoxError: {s}: {s}\n", .{_t, _m}); }
pub const _gui_stub_backend = _GuiBackend{
    .initFn             = _stub_init,
    .deinitFn           = _stub_deinit,
    .newFrameFn         = _stub_new_frame,
    .endFrameFn         = _stub_end_frame,
    .textFn             = _stub_text,
    .separatorFn        = _stub_separator,
    .sameLineFn         = _stub_same_line,
    .spacingFn          = _stub_spacing,
    .indentFn           = _stub_indent,
    .unindentFn         = _stub_unindent,
    .buttonFn           = _stub_button,
    .buttonIdFn         = _stub_button_id,
    .checkboxFn         = _stub_checkbox,
    .sliderFn           = _stub_slider,
    .inputFn            = _stub_input,
    .inputMultilineFn   = _stub_input_multiline,
    .beginPanelFn       = _stub_begin_panel,
    .endPanelFn         = _stub_end_panel,
    .beginFormFn        = _stub_begin_form,
    .endFormFn          = _stub_end_form,
    .textColoredFn      = _stub_text_colored,
    .beginTableFn       = _stub_begin_table,
    .tableSetupColumnFn = _stub_table_setup_column,
    .tableSetupCheckColumnFn = _stub_table_setup_check_column,
    .tableSetupEditColumnFn = _stub_table_setup_edit_column,
    .tableSetupButtonColumnFn = _stub_table_setup_button_column,
    .areaFn         = _stub_area,
    .canvasWidthFn  = _stub_canvas_w,
    .canvasHeightFn = _stub_canvas_h,
    .lineFn         = _stub_line,
    .rectFn         = _stub_rect,
    .fillRectFn     = _stub_fill_rect,
    .circleFn       = _stub_circle,
    .fillCircleFn   = _stub_fill_circle,
    .drawTextFn     = _stub_draw_text,
    .tableCheckFn = _stub_table_check,
    .tableHeadersRowFn  = _stub_table_headers_row,
    .tableNextRowFn     = _stub_table_next_row,
    .tableNextColumnFn  = _stub_table_next_column,
    .endTableFn         = _stub_end_table,
    .beginTreeFn        = _stub_begin_tree,
    .treeNodeFn         = _stub_tree_node,
    .treeLeafFn         = _stub_tree_leaf,
    .treeNodeIconFn     = _stub_tree_node_icon,
    .treeLeafIconFn     = _stub_tree_leaf_icon,
    .tooltipFn          = _stub_tooltip,
    .clipboardTextFn    = _stub_clipboard_text,
    .setClipboardTextFn = _stub_set_clipboard_text,
    .registerIconFn     = _stub_register_icon,
    .treePopFn          = _stub_tree_pop,
    .endTreeFn          = _stub_end_tree,
    .setColorFn         = _stub_set_color,
    .setColorsDarkFn    = _stub_set_colors_dark,
    .setStyleFloatFn    = _stub_set_style_float,
    .setVec2Fn          = _stub_set_vec2,
    .scaleAllSizesFn      = _stub_scale_all_sizes,
    .getDpiFn             = _stub_get_dpi,
    .ll_addLineFn         = _stub_ll_add_line,
    .ll_addRectFn         = _stub_ll_add_rect,
    .ll_addRectFilledFn   = _stub_ll_add_rect_filled,
    .ll_addCircleFn       = _stub_ll_add_circle,
    .ll_addCircleFilledFn = _stub_ll_add_circle_filled,
    .ll_addTextFn         = _stub_ll_add_text,
    .ll_getWindowPosFn    = _stub_ll_get_window_pos,
    .ll_getWindowSizeFn   = _stub_ll_get_window_size,
    .ll_getCursorPosFn    = _stub_ll_get_cursor_pos,
    .ll_getMousePosFn     = _stub_ll_get_mouse_pos,
    .ll_beginGroupFn      = _stub_ll_begin_group,
    .ll_endGroupFn        = _stub_ll_end_group,
    .beginHBoxFn = _stub_begin_hbox,
    .endHBoxFn   = _stub_end_hbox,
    .beginVBoxFn = _stub_begin_vbox,
    .endVBoxFn   = _stub_end_vbox,
    .progressBarFn = _stub_progressbar,
    .comboboxFn    = _stub_combobox,
    .radioFn       = _stub_radio,
    .comboboxEditableFn = _stub_combobox_editable,
    .passwordFn    = _stub_password,
    .searchFn      = _stub_search,
    .spinboxFn     = _stub_spinbox,
    .openFileFn    = _stub_open_file,
    .saveFileFn    = _stub_save_file,
    .openFolderFn  = _stub_open_folder,
    .msgBoxFn      = _stub_msg_box,
    .msgBoxErrorFn = _stub_msg_box_error,
};
pub const _gui_active_backend: _GuiBackend = _gui_stub_backend;
// === STDLIB_PREAMBLE_GUI_END ===
pub fn _hex_encode(bytes: []const u8) []const u8 {
    const _hx = "0123456789abcdef";
    var out = _allocator.alloc(u8, bytes.len * 2) catch return "";
    for (bytes, 0..) |b, i| { out[i*2] = _hx[b >> 4]; out[i*2+1] = _hx[b & 0xf]; }
    return out;
}
pub fn _hash_sha256(data: []const u8) []const u8 {
    var out: [std.crypto.hash.sha2.Sha256.digest_length]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(data, &out, .{});
    return _hex_encode(&out);
}
pub fn _hash_sha512(data: []const u8) []const u8 {
    var out: [std.crypto.hash.sha2.Sha512.digest_length]u8 = undefined;
    std.crypto.hash.sha2.Sha512.hash(data, &out, .{});
    return _hex_encode(&out);
}
pub fn _hash_md5(data: []const u8) []const u8 {
    var out: [std.crypto.hash.Md5.digest_length]u8 = undefined;
    std.crypto.hash.Md5.hash(data, &out, .{});
    return _hex_encode(&out);
}
pub fn _hash_blake3(data: []const u8) []const u8 {
    var out: [std.crypto.hash.Blake3.digest_length]u8 = undefined;
    std.crypto.hash.Blake3.hash(data, &out, .{});
    return _hex_encode(&out);
}
pub fn _hash_hmac256(key: []const u8, data: []const u8) []const u8 {
    var out: [std.crypto.auth.hmac.sha2.HmacSha256.mac_length]u8 = undefined;
    std.crypto.auth.hmac.sha2.HmacSha256.create(&out, data, key);
    return _hex_encode(&out);
}
// thread-local: each thread lazily seeds its own PRNG, so concurrent
// Random.* calls from sys.go / ThreadPool tasks can't data-race the shared
// state (A3, pre-1.0 API audit). Single-threaded behavior is unchanged.
pub threadlocal var _rng_inst: std.Random.DefaultPrng = undefined;
pub threadlocal var _rng_ready: bool = false;
pub fn _rng() std.Random {
    if (!_rng_ready) {
        var seed: u64 = 0;
        _io.randomSecure(std.mem.asBytes(&seed)) catch @panic("entropy unavailable");
        _rng_inst = std.Random.DefaultPrng.init(seed);
        _rng_ready = true;
    }
    return _rng_inst.random();
}
pub fn _random_int(mn: i64, mx: i64) i64 { return _rng().intRangeAtMost(i64, mn, mx); }
pub fn _random_float() f64               { return _rng().float(f64); }
pub fn _random_bool() bool               { return _rng().boolean(); }
pub fn _random_bytes(n: i64) []const u8 {
    const len: usize = @intCast(if (n < 0) 0 else n);
    const buf = _allocator.alloc(u8, len) catch return "";
    _rng().bytes(buf);
    return _hex_encode(buf);
}
pub fn _random_seed(s: i64) void {
    _rng_inst = std.Random.DefaultPrng.init(@bitCast(s));
    _rng_ready = true;
}
// Random instance form (A3): `var rng = Random.new(seed)` → an independent,
// seedable PRNG stream that doesn't touch the process-global state. The PRNG
// lives behind a pointer so methods take `self` by value (a pointer copy) yet
// still advance the stream — this keeps `const rng = Random.new(..)` legal
// (no `&rng` needed at the call site).
pub const _Random = struct {
    prng: *std.Random.DefaultPrng,
    pub fn init(seed: i64) _Random {
        const p = _allocator.create(std.Random.DefaultPrng) catch @panic("OOM");
        p.* = std.Random.DefaultPrng.init(@bitCast(seed));
        return .{ .prng = p };
    }
    pub fn nextInt(self: _Random, mn: i64, mx: i64) i64 { return self.prng.random().intRangeAtMost(i64, mn, mx); }
    pub fn nextFloat(self: _Random) f64 { return self.prng.random().float(f64); }
    pub fn nextBool(self: _Random) bool { return self.prng.random().boolean(); }
    pub fn bytes(self: _Random, n: i64) []const u8 {
        const len: usize = @intCast(if (n < 0) 0 else n);
        const buf = _allocator.alloc(u8, len) catch return "";
        self.prng.random().bytes(buf);
        return _hex_encode(buf);
    }
};
// ── Crypto.encrypt / Crypto.decrypt — AES-256-GCM ────────────────────────────
// Wire format (hex-encoded): 12-byte nonce | 16-byte tag | N-byte ciphertext
pub const _AESGCM = std.crypto.aead.aes_gcm.Aes256Gcm;
pub fn _crypto_key32(password: []const u8) [32]u8 {
    var k: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(password, &k, .{});
    return k;
}
pub fn _crypto_encrypt(password: []const u8, plaintext: []const u8) []const u8 {
    var nonce: [_AESGCM.nonce_length]u8 = undefined;
    _io.randomSecure(&nonce) catch @panic("entropy unavailable");
    const key = _crypto_key32(password);
    const ct_buf = _allocator.alloc(u8, plaintext.len) catch return "";
    defer _allocator.free(ct_buf);
    var tag: [_AESGCM.tag_length]u8 = undefined;
    _AESGCM.encrypt(ct_buf, &tag, plaintext, "", nonce, key);
    // encode: nonce + tag + ciphertext → hex
    const raw_len = nonce.len + tag.len + ct_buf.len;
    const raw = _allocator.alloc(u8, raw_len) catch return "";
    defer _allocator.free(raw);
    @memcpy(raw[0..nonce.len], &nonce);
    @memcpy(raw[nonce.len .. nonce.len + tag.len], &tag);
    @memcpy(raw[nonce.len + tag.len ..], ct_buf);
    return _hex_encode(raw);
}
/// BUG-398: `Crypto.deriveKey(password, salt)` was in the docs and the checker and
/// had no codegen (a @compileError). HKDF-SHA256, 32-byte output, hex-encoded.
pub fn _crypto_derive_key(password: []const u8, salt: []const u8) []const u8 {
    const Hkdf = std.crypto.kdf.hkdf.HkdfSha256;
    const prk = Hkdf.extract(salt, password);
    var out: [32]u8 = undefined;
    Hkdf.expand(&out, "zebra", prk);
    return _hex_encode(&out);
}
pub fn _crypto_decrypt(password: []const u8, hex_ciphertext: []const u8) ?[]const u8 {
    const min_hex = (_AESGCM.nonce_length + _AESGCM.tag_length) * 2;
    if (hex_ciphertext.len < min_hex or hex_ciphertext.len % 2 != 0) return null;
    const raw_len = hex_ciphertext.len / 2;
    const raw = _allocator.alloc(u8, raw_len) catch return null;
    defer _allocator.free(raw);
    _ = std.fmt.hexToBytes(raw, hex_ciphertext) catch return null;
    const nonce = raw[0.._AESGCM.nonce_length].*;
    const tag   = raw[_AESGCM.nonce_length .. _AESGCM.nonce_length + _AESGCM.tag_length].*;
    const ct    = raw[_AESGCM.nonce_length + _AESGCM.tag_length ..];
    const key = _crypto_key32(password);
    const pt_buf = _allocator.alloc(u8, ct.len) catch return null;
    _AESGCM.decrypt(pt_buf, ct, tag, "", nonce, key) catch {
        _allocator.free(pt_buf);
        return null;
    };
    return pt_buf;
}
// ── Crypto.randomToken / hashPassword / verifyPassword / equal (2026-11-12) ──────────────
// For session tokens and stored passwords (Graze). `Random.bytes` is NOT a substitute: it is
// the PRNG `Random.seed` resets, so a seeded program repeats it exactly.
/// n bytes from the OS CSPRNG (`_io.randomSecure`), hex-encoded (2n chars). n < 1 is a
/// programming error and panics rather than handing back an empty token.
pub fn _crypto_random_token(n: i64) []const u8 {
    if (n < 1) std.debug.panic("Crypto.randomToken: n must be at least 1 (got {d})", .{n});
    const buf = _allocator.alloc(u8, @intCast(n)) catch @panic("OOM");
    defer _allocator.free(buf);
    _io.randomSecure(buf) catch @panic("Crypto.randomToken: entropy unavailable");
    return _hex_encode(buf);
}
pub const _ARGON2 = std.crypto.pwhash.argon2;
/// argon2id with OWASP's parameters (m=19 MiB, t=2, p=1), as a PHC string that carries its own
/// salt and parameters. The ~19 MiB of working memory comes from an allocator that FREES
/// (`_zbr_scoped_backing`): through the program arena, every login in a long-running server
/// would keep 19 MiB for good. Checked against RFC 9106 and OpenSSL 3.5 before it was used.
pub fn _crypto_hash_password(pw: []const u8) []const u8 {
    var buf: [128]u8 = undefined;
    const s = _ARGON2.strHash(pw, .{ .allocator = _zbr_scoped_backing(), .params = _ARGON2.Params.owasp_2id }, &buf, _io) catch |e|
        std.debug.panic("Crypto.hashPassword: {s}", .{@errorName(e)});
    return _allocator.dupe(u8, s) catch @panic("OOM");
}
/// The cost parameters are read out of the STORED string, so a corrupt one could ask for any
/// amount of memory -- an OOM panic, which in an Http.serve handler ends the server (BUG-701).
/// A string whose m, t or p is missing or above these ceilings is refused before any KDF runs.
pub const _CRYPTO_PW_MAX_M: u64 = 1024 * 1024; // KiB, i.e. 1 GiB
pub const _CRYPTO_PW_MAX_T: u64 = 100;
pub const _CRYPTO_PW_MAX_P: u64 = 64;
fn _crypto_phc_params_ok(phc: []const u8) bool {
    var it = std.mem.splitScalar(u8, phc, '$');
    while (it.next()) |seg| {
        if (!std.mem.startsWith(u8, seg, "m=")) continue;
        var m: ?u64 = null;
        var t: ?u64 = null;
        var p: ?u64 = null;
        var kv = std.mem.splitScalar(u8, seg, ',');
        while (kv.next()) |f| {
            if (f.len < 3 or f[1] != '=') return false;
            // Digits only, as the V route reads them: parseInt alone would also take
            // `19_456` and `+19456`, so the two backends would disagree on what is well-formed.
            for (f[2..]) |c| if (c < '0' or c > '9') return false;
            const v = std.fmt.parseInt(u64, f[2..], 10) catch return false;
            switch (f[0]) { 'm' => m = v, 't' => t = v, 'p' => p = v, else => return false }
        }
        const mm = m orelse return false;
        const tt = t orelse return false;
        const pp = p orelse return false;
        return mm <= _CRYPTO_PW_MAX_M and tt <= _CRYPTO_PW_MAX_T and pp <= _CRYPTO_PW_MAX_P;
    }
    return false;
}
/// true only when `phc` is a well-formed argon2 PHC string (within the ceilings above) for `pw`.
/// A malformed string is false, and reads the same as a wrong password.
pub fn _crypto_verify_password(pw: []const u8, phc: []const u8) bool {
    if (!_crypto_phc_params_ok(phc)) return false;
    _ARGON2.strVerify(phc, pw, .{ .allocator = _zbr_scoped_backing() }, _io) catch return false;
    return true;
}
/// Constant-time over the bytes when the lengths match (std.crypto.timing_safe.eql's method,
/// which takes only comptime-sized arrays); a length mismatch returns false at once.
pub fn _crypto_equal(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    var acc: u8 = 0;
    for (a, b) |x, y| acc |= x ^ y;
    std.mem.doNotOptimizeAway(acc);
    return @as(u1, @truncate((@as(u9, acc) -% 1) >> 8)) == 1;
}
pub const ArgResult = struct {
    _raw: []const []const u8,
    // GH-170: nothing after the first argument that is exactly `--` is a flag. flag, contains
    // and option (both value forms) read only the arguments before it, and the `--` itself is
    // seen by nothing; positional counts every argument after it. The compiler reads its own
    // flags through this type, so before this `zebra a.zbr -- -c` was taken as `-c`. The V
    // route's ZArgs (zebra_rt.v) follows the same rule.
    fn _flags(self: ArgResult) []const []const u8 {
        for (self._raw, 0..) |a, i| {
            if (std.mem.eql(u8, a, "--")) return self._raw[0..i];
        }
        return self._raw;
    }
    pub fn flag(self: ArgResult, long: []const u8, short: []const u8) bool {
        for (self._flags()) |a| { if (std.mem.eql(u8, a, long)) return true; if (std.mem.eql(u8, a, short)) return true; }
        return false;
    }
    pub fn contains(self: ArgResult, name_: []const u8) bool {
        for (self._flags()) |a| { if (std.mem.eql(u8, a, name_)) return true; }
        return false;
    }
    pub fn option(self: ArgResult, name_: []const u8, default_val: []const u8) []const u8 {
        const fl = self._flags();
        // --flag=value form
        for (fl) |a| {
            if (std.mem.startsWith(u8, a, name_) and a.len > name_.len and a[name_.len] == '=') {
                return a[name_.len + 1..];
            }
        }
        // --flag value form (space-separated); `--name --` is the default, never "--"
        var i: usize = 0;
        while (i + 1 < fl.len) : (i += 1) {
            if (std.mem.eql(u8, fl[i], name_)) return fl[i + 1];
        }
        return default_val;
    }
    pub fn optionInt(self: ArgResult, name_: []const u8, default_val: i64) i64 {
        const s = self.option(name_, "");
        if (s.len == 0) return default_val;
        return std.fmt.parseInt(i64, s, 10) catch default_val;
    }
    // BUG-323: report the first argument that LOOKS like a flag and is not in `known`
    // (a space-separated list). Returns "" when everything is recognised.
    //
    // THIS LIVES HERE RATHER THAN IN ZEBRA because ArgResult deliberately exposes no raw
    // argv -- `contains` can only answer about flags you already know, which is exactly
    // the wrong shape for finding one you do not. Doing the scan in one place also keeps
    // the definition of "looks like a flag" in one place.
    //
    // A token is compared with any =VALUE suffix stripped, so `--cpu=x86_64` is matched
    // against `--cpu`, and the ORIGINAL token is returned so the message can quote what
    // the user actually typed.
    pub fn unknownFlag(self: ArgResult, known: []const u8) []const u8 {
        for (self._raw) |a| {
            if (a.len < 2 or a[0] != '-') continue;      // positional, or a bare "-"
            if (std.mem.eql(u8, a, "--")) break;         // end-of-flags marker: nothing after it is ours
            const name = if (std.mem.indexOfScalar(u8, a, '=')) |i| a[0..i] else a;
            var it = std.mem.tokenizeScalar(u8, known, ' ');
            var found = false;
            while (it.next()) |k| {
                if (std.mem.eql(u8, k, name)) { found = true; break; }
            }
            if (!found) return a;
        }
        return "";
    }
    pub fn positional(self: ArgResult, idx: i64) ?[]const u8 {
        // GH-170: before the first `--`, an operand is a word not starting with `-`, or a lone
        // `-` (standard input, by convention); after it, every argument is one, a later `--`
        // included. A value written `--name value` counts too: nothing here knows which flags
        // take values, so a program that reads positionals writes values as `--name=value`.
        var pos: usize = 0;
        var after = false;
        for (self._raw) |a| {
            if (!after and std.mem.eql(u8, a, "--")) { after = true; continue; }
            if (after or !std.mem.startsWith(u8, a, "-") or a.len == 1) {
                if (pos == @as(usize, @intCast(idx))) return a;
                pos += 1;
            }
        }
        return null;
    }
    pub fn usage(_: ArgResult) []const u8 { return "Usage: program [options]"; }
};
pub fn _arg_parse() ArgResult {
    const _argv = _args.toSlice(_allocator) catch return ArgResult{ ._raw = &.{} };
    const _raw_slice = if (_argv.len > 1) _argv[1..] else _argv[0..0];
    var _out = _allocator.alloc([]const u8, _raw_slice.len) catch return ArgResult{ ._raw = &.{} };
    for (_raw_slice, 0..) |a, i| _out[i] = a;
    return ArgResult{ ._raw = _out };
}
pub fn _term_is_tty() bool {
    return _zbr_stdout().isTty(_io) catch false;
}
pub fn _term_width() i64 { return 80; }
pub fn _term_height() i64 { return 24; }
pub fn _term_ansi(color: []const u8) []const u8 {
    if (std.mem.eql(u8, color, "red"))     return "\x1b[31m";
    if (std.mem.eql(u8, color, "green"))   return "\x1b[32m";
    if (std.mem.eql(u8, color, "yellow"))  return "\x1b[33m";
    if (std.mem.eql(u8, color, "blue"))    return "\x1b[34m";
    if (std.mem.eql(u8, color, "magenta")) return "\x1b[35m";
    if (std.mem.eql(u8, color, "cyan"))    return "\x1b[36m";
    if (std.mem.eql(u8, color, "white"))   return "\x1b[37m";
    if (std.mem.eql(u8, color, "dim"))     return "\x1b[2m";
    if (std.mem.eql(u8, color, "bold"))    return "\x1b[1m";
    return "";
}
// BUG-318: Zebra's `print` used to lower to `std.debug.print`, which writes to STDERR.
// Every program's output therefore vanished under `> file` or `| grep`, with exit code 0
// and nothing to indicate a problem. That it was a defect rather than a design is settled
// by `sys.errln` existing as the documented "write to stderr" API -- redundant if `print`
// were already stderr -- and by QUICKSTART documenting `--emit-zig` as writing to stdout.
//
// Errors are swallowed (`catch {}`), matching `_term_print` below and `std.debug.print`
// before it. That is a deliberate match to the surrounding convention, not an endorsement:
// a print that silently does nothing on a full disk is the same shape as the bug being
// fixed here, one level down. Left as-is because making `print` fallible is a LANGUAGE
// change, not a codegen one.
//
// One syscall per print, where std.debug.print was also unbuffered but lock-protected.
// Not measured. If a print-heavy program regresses, buffering belongs here, not at the
// call site -- but measure before assuming, per FINDINGS.
// BUG-635: Zig's `File.stdout()` / `File.stderr()` assume a SYNCHRONOUS handle. A parent
// may hand the program an ASYNCHRONOUS (overlapped) pipe -- Git Bash does -- and then a
// write that cannot complete at once (the 64 KiB pipe buffer is full: `prog | grep` on a
// large output) returns PENDING, which std's blocking path treats as `unreachable`
// (Io/Threaded.zig: "wrong File nonblocking flag"): a panic, the output lost. Ask Windows
// how the handle was opened, once, and mark an asynchronous one `nonblocking`, so std takes
// its path that waits for the write to finish.
var _zbr_std_mode_checked: bool = false;
var _zbr_stdout_async: bool = false;
var _zbr_stderr_async: bool = false;
fn _zbr_handle_is_async(h: std.os.windows.HANDLE) bool {
    const w = std.os.windows;
    var iosb: w.IO_STATUS_BLOCK = undefined;
    // FileModeInformation (class 16) as a raw ULONG: FILE_SYNCHRONOUS_IO_ALERT is 0x10,
    // _NONALERT 0x20; neither means the handle was opened for overlapped I/O. Raw, because
    // 0.16 and 0.17 spell the struct and the enum differently (dual-version tree).
    var mode: u32 = 0;
    const st = w.ntdll.NtQueryInformationFile(h, &iosb, &mode, @sizeOf(u32), @enumFromInt(16));
    if (st != .SUCCESS) return false;
    return (mode & 0x30) == 0;
}
fn _zbr_std_mode_check() void {
    if (_zbr_std_mode_checked) return;
    _zbr_std_mode_checked = true;
    if (comptime builtin.os.tag == .windows) {
        _zbr_stdout_async = _zbr_handle_is_async(std.Io.File.stdout().handle);
        _zbr_stderr_async = _zbr_handle_is_async(std.Io.File.stderr().handle);
    }
}
pub fn _zbr_stdout() std.Io.File {
    var f = std.Io.File.stdout();
    _zbr_std_mode_check();
    if (_zbr_stdout_async) f.flags.nonblocking = true;
    return f;
}
pub fn _zbr_stderr() std.Io.File {
    var f = std.Io.File.stderr();
    _zbr_std_mode_check();
    if (_zbr_stderr_async) f.flags.nonblocking = true;
    return f;
}

pub fn _zbr_print(comptime fmt: []const u8, args: anytype) void {
    var buf: [4096]u8 = undefined;
    const s = std.fmt.bufPrint(&buf, fmt, args) catch {
        // Too long for the stack buffer: fall back to an allocation rather than truncating.
        // Truncating would be the fabrication this bug is about.
        const heap = std.fmt.allocPrint(_allocator, fmt, args) catch return;
        defer _allocator.free(heap);
        _zbr_stdout().writeStreamingAll(_io, heap) catch {};
        return;
    };
    _zbr_stdout().writeStreamingAll(_io, s) catch {};
}

pub fn _term_print(msg: []const u8, color: []const u8, newline: bool) void {
    const _f = _zbr_stdout();
    if (_term_is_tty() and color.len > 0) {
        const _s = std.fmt.allocPrint(_allocator, "{s}{s}\x1b[0m", .{ _term_ansi(color), msg }) catch return;
        defer _allocator.free(_s);
        _f.writeStreamingAll(_io, _s) catch {};
    } else {
        _f.writeStreamingAll(_io, msg) catch {};
    }
    if (newline) _f.writeStreamingAll(_io, "\n") catch {};
}
pub var _log_level: u8 = 1;        // default: info
pub var _log_timestamps: bool = true;
pub var _log_to_stderr: bool = true;
pub fn _log_ts() []const u8 {
    const sec: i64 = @intCast(@divTrunc(std.Io.Timestamp.now(_io, .real).nanoseconds, std.time.ns_per_s));
    const s = sec - 62135596800; // offset from Unix epoch to .NET epoch (unused here)
    _ = s;
    return std.fmt.allocPrint(_allocator, "{d}", .{sec}) catch "?";
}
pub fn _log_emit(level_str: []const u8, level_num: u8, msg: []const u8) void {
    if (level_num < _log_level) return;
    const _f = if (_log_to_stderr) _zbr_stderr() else _zbr_stdout();
    if (_log_timestamps) {
        const _s = std.fmt.allocPrint(_allocator, "[{s:<5} {s}] {s}\n", .{ level_str, _log_ts(), msg }) catch return;
        defer _allocator.free(_s);
        _f.writeStreamingAll(_io, _s) catch {};
    } else {
        const _s = std.fmt.allocPrint(_allocator, "[{s:<5}] {s}\n", .{ level_str, msg }) catch return;
        defer _allocator.free(_s);
        _f.writeStreamingAll(_io, _s) catch {};
    }
}
pub fn _log_debug(msg: []const u8) void { _log_emit("DEBUG", 0, msg); }
pub fn _log_info(msg: []const u8) void  { _log_emit("INFO",  1, msg); }
pub fn _log_warn(msg: []const u8) void  { _log_emit("WARN",  2, msg); }
pub fn _log_err(msg: []const u8) void   { _log_emit("ERR",   3, msg); }
pub fn _log_set_level(l: u8) void { _log_level = l; }
// GH-156: Log.setLevel / Log.setOutput with the word in a variable. A literal word is
// mapped by the compiler (and an unknown literal refused by the checker); these map one
// held in a variable, and an unknown word stops the program naming it and the words there are.
pub fn _log_level_named(w: []const u8) u8 {
    if (std.mem.eql(u8, w, "debug")) return 0;
    if (std.mem.eql(u8, w, "info")) return 1;
    if (std.mem.eql(u8, w, "warn")) return 2;
    if (std.mem.eql(u8, w, "err") or std.mem.eql(u8, w, "error")) return 3;
    std.debug.panic("Log.setLevel: '{s}' is not a level -- the levels are \"debug\", \"info\", \"warn\", \"err\" (or \"error\")", .{w});
}
pub fn _log_output_named(w: []const u8) bool {
    if (std.mem.eql(u8, w, "stdout")) return false;
    if (std.mem.eql(u8, w, "stderr")) return true;
    std.debug.panic("Log.setOutput: '{s}' is not a stream -- it is \"stdout\" or \"stderr\"", .{w});
}
pub fn _log_set_output_stderr(v: bool) void { _log_to_stderr = v; }
pub fn _log_timestamp(v: bool) void { _log_timestamps = v; }
// Log.setFile / Log.json — file sink + JSON lines format
// GH-158: the file is opened READABLE (Windows refuses `stat` on a write-only handle, and
// that failure used to drop the line and its standard-error copy with it), its size is read
// once at open, and each line is appended at `_log_file_pos`. A path that cannot be opened,
// or a size that cannot be read, is said on standard error: setFile has no way to fail.
pub var _log_file_opt: ?std.Io.File = null;
pub var _log_file_pos: u64 = 0;
pub fn _log_set_file(path: []const u8) void {
    if (_log_file_opt) |old| { old.close(_io); _log_file_opt = null; }
    _log_file_pos = 0;
    if (path.len == 0) return;
    const f = std.Io.Dir.cwd().createFile(_io, path, .{ .truncate = false, .read = true }) catch |e| {
        _log_set_file_note(path, @errorName(e));
        return;
    };
    const st = f.stat(_io) catch |e| {
        f.close(_io);
        _log_set_file_note(path, @errorName(e));
        return;
    };
    _log_file_pos = st.size;
    _log_file_opt = f;
}
fn _log_set_file_note(path: []const u8, why: []const u8) void {
    const _s = std.fmt.allocPrint(_allocator, "Log.setFile: cannot write to '{s}' ({s}); Log.json lines go to standard error only\n", .{ path, why }) catch return;
    defer _allocator.free(_s);
    _zbr_stderr().writeStreamingAll(_io, _s) catch {};
}
pub fn _log_json_esc(s: []const u8, out: *std.ArrayList(u8)) void {
    for (s) |c| switch (c) {
        '"'  => out.appendSlice(_allocator, "\\\"") catch {},
        '\\' => out.appendSlice(_allocator, "\\\\") catch {},
        '\n' => out.appendSlice(_allocator, "\\n")  catch {},
        '\r' => out.appendSlice(_allocator, "\\r")  catch {},
        '\t' => out.appendSlice(_allocator, "\\t")  catch {},
        else => out.append(_allocator, c)            catch {},
    };
}
pub fn _log_json(level: []const u8, msg: []const u8, data: []const u8) void {
    const ts: i64 = @intCast(@divTrunc(std.Io.Timestamp.now(_io, .real).nanoseconds, std.time.ns_per_s));
    var buf: std.ArrayList(u8) = .empty;
    defer buf.deinit(_allocator);
    const ts_s = std.fmt.allocPrint(_allocator, "{d}", .{ts}) catch return;
    defer _allocator.free(ts_s);
    buf.appendSlice(_allocator, "{\"ts\":") catch return;
    buf.appendSlice(_allocator, ts_s) catch return;
    buf.appendSlice(_allocator, ",\"level\":\"") catch return;
    buf.appendSlice(_allocator, level) catch return;
    buf.appendSlice(_allocator, "\",\"msg\":\"") catch return;
    _log_json_esc(msg, &buf);
    if (data.len > 0) {
        buf.appendSlice(_allocator, "\",\"data\":\"") catch return;
        _log_json_esc(data, &buf);
    }
    buf.appendSlice(_allocator, "\"}\n") catch return;
    if (_log_file_opt) |f| {
        if (f.writePositionalAll(_io, buf.items, _log_file_pos)) |_| {
            _log_file_pos += buf.items.len;
        } else |_| {}
    }
    _zbr_stderr().writeStreamingAll(_io, buf.items) catch {};
}
pub const UriResult = struct {
    scheme: []const u8,
    host:   []const u8,
    path:   []const u8,
    query:  []const u8,
    port:   i64,
};
pub fn _uri_parse(url: []const u8) ?UriResult {
    // BUG-739: text that does not parse is nil, as documented (`UriResult?`) -- not a
    // UriResult of empty fields, a made-up value no caller could tell from a real one.
    const _u = std.Uri.parse(url) catch return null;
    const _host: []const u8 = if (_u.host) |h| switch (h) {
        .raw => |r| r, .percent_encoded => |p| p,
    } else "";
    const _path: []const u8 = switch (_u.path) {
        .raw => |r| r, .percent_encoded => |p| p,
    };
    const _query: []const u8 = if (_u.query) |q| switch (q) {
        .raw => |r| r, .percent_encoded => |p| p,
    } else "";
    return UriResult{
        .scheme = _u.scheme,
        .host   = _host,
        .path   = _path,
        .query  = _query,
        .port   = if (_u.port) |p| @intCast(p) else 0,
    };
}
pub fn _compress_gzip(data: []const u8) []const u8 {
    // Upper bound: gzip header(10) + footer(8) + ~0.03% per-block overhead for incompressible data.
    const out_capacity = data.len + data.len / 100 + 100;
    const out_buf = _allocator.alloc(u8, out_capacity) catch return "";
    var flate_w: std.Io.Writer = .fixed(out_buf);
    var deflate_buf: [std.compress.flate.max_window_len * 2]u8 = undefined;
    var comp = std.compress.flate.Compress.init(&flate_w, &deflate_buf, .gzip, .default) catch {
        _allocator.free(out_buf);
        return "";
    };
    comp.writer.writeAll(data) catch {
        _allocator.free(out_buf);
        return "";
    };
    comp.finish() catch {
        _allocator.free(out_buf);
        return "";
    };
    const written = flate_w.end;
    const result = _allocator.realloc(out_buf, written) catch return out_buf[0..written];
    return result;
}
pub fn _compress_gunzip(data: []const u8) ?[]const u8 {
    var _in = std.Io.Reader.fixed(data);
    var _window: [std.compress.flate.max_window_len]u8 = undefined;
    var _decomp = std.compress.flate.Decompress.init(&_in, .gzip, &_window);
    const _out = _decomp.reader.allocRemaining(_allocator, .unlimited) catch return null;
    // GH-169: the decoder reads the trailer's CRC-32 and length into container_metadata and
    // leaves comparing them to the caller. A stream whose trailer disagrees with what it
    // decodes to is damaged: nil, as Python's gzip and the V route refuse it.
    const _meta = _decomp.container_metadata.gzip;
    if (_meta.crc != std.hash.Crc32.hash(_out) or _meta.count != @as(u32, @truncate(_out.len))) {
        _allocator.free(_out);
        return null;
    }
    return _out;
}
pub fn _mime_from_ext(ext: []const u8) []const u8 {
    const _map = [_]struct { []const u8, []const u8 }{
        .{ ".html",  "text/html" },          .{ ".htm",   "text/html" },
        .{ ".css",   "text/css" },
        .{ ".js",    "text/javascript" },    .{ ".mjs",   "text/javascript" },
        .{ ".ts",    "text/typescript" },
        .{ ".json",  "application/json" },
        .{ ".xml",   "application/xml" },
        .{ ".txt",   "text/plain" },
        .{ ".csv",   "text/csv" },
        .{ ".md",    "text/markdown" },
        .{ ".png",   "image/png" },
        .{ ".jpg",   "image/jpeg" },         .{ ".jpeg",  "image/jpeg" },
        .{ ".gif",   "image/gif" },
        .{ ".svg",   "image/svg+xml" },
        .{ ".ico",   "image/x-icon" },
        .{ ".webp",  "image/webp" },
        .{ ".pdf",   "application/pdf" },
        .{ ".zip",   "application/zip" },
        .{ ".gz",    "application/gzip" },
        .{ ".tar",   "application/x-tar" },
        .{ ".mp3",   "audio/mpeg" },
        .{ ".mp4",   "video/mp4" },
        .{ ".wav",   "audio/wav" },
        .{ ".ogg",   "audio/ogg" },
        .{ ".webm",  "video/webm" },
        .{ ".wasm",  "application/wasm" },
        .{ ".ttf",   "font/ttf" },
        .{ ".woff",  "font/woff" },
        .{ ".woff2", "font/woff2" },
    };
    for (_map) |e| if (std.mem.eql(u8, e[0], ext)) return e[1];
    return "application/octet-stream";
}
pub fn _mime_to_ext(mime: []const u8) []const u8 {
    const _map = [_]struct { []const u8, []const u8 }{
        .{ "text/html",        ".html" },
        .{ "text/css",         ".css"  },
        .{ "text/javascript",  ".js"   },
        .{ "text/plain",       ".txt"  },
        .{ "text/csv",         ".csv"  },
        .{ "text/markdown",    ".md"   },
        .{ "application/json", ".json" },
        .{ "application/xml",  ".xml"  },
        .{ "application/pdf",  ".pdf"  },
        .{ "application/zip",  ".zip"  },
        .{ "application/gzip", ".gz"   },
        .{ "application/wasm", ".wasm" },
        .{ "image/png",        ".png"  },
        .{ "image/jpeg",       ".jpg"  },
        .{ "image/gif",        ".gif"  },
        .{ "image/svg+xml",    ".svg"  },
        .{ "image/webp",       ".webp" },
        .{ "audio/mpeg",       ".mp3"  },
        .{ "audio/wav",        ".wav"  },
        .{ "video/mp4",        ".mp4"  },
    };
    for (_map) |e| if (std.mem.eql(u8, e[0], mime)) return e[1];
    return "";
}
pub const TimerHandle = struct {
    _start_ns: i128,
    pub fn elapsed(self: *const TimerHandle) f64 {
        const _ns: i128 = std.Io.Timestamp.now(_io, .awake).nanoseconds - self._start_ns;
        return @as(f64, @floatFromInt(_ns)) / 1_000_000.0;
    }
    pub fn elapsedMicros(self: *const TimerHandle) i64 {
        const _ns: i128 = std.Io.Timestamp.now(_io, .awake).nanoseconds - self._start_ns;
        return @intCast(@divFloor(_ns, 1000));
    }
    pub fn reset(self: *TimerHandle) void {
        self._start_ns = std.Io.Timestamp.now(_io, .awake).nanoseconds;
    }
};
pub fn _timer_start() TimerHandle { return .{ ._start_ns = std.Io.Timestamp.now(_io, .awake).nanoseconds }; }
// ── Progress stdlib ──────────────────────────────────────────────────────────
pub var _progress_root_started: bool = false;
pub var _progress_root: std.Progress.Node = undefined;
pub fn _progress_ensure_root() void {
    // Zig 0.16: `pub fn start(io: Io, options: Options) Node` — the Io parameter is not
    // optional. Omitting it made every program that touches `Progress.` fail to build,
    // and nothing noticed for months because test/progress_test.zbr carried no smoke
    // registration and a never-passing file cannot regress a baseline (BUG-241).
    if (!_progress_root_started) { _progress_root = std.Progress.start(_io, .{}); _progress_root_started = true; }
}
pub const ProgressBar = struct {
    _node: std.Progress.Node,
    pub fn tick(self: ProgressBar) void { self._node.completeOne(); }
    pub fn done(self: ProgressBar) void { self._node.end(); }
};
pub fn _progress_bar(total: i64, label: []const u8) ProgressBar {
    _progress_ensure_root();
    const _total_u: usize = @intCast(if (total < 0) @as(i64, 0) else total);
    return ProgressBar{ ._node = _progress_root.start(label, _total_u) };
}
// ── Profile stdlib ────────────────────────────────────────────────────────────
pub const _ProfileEntry = struct { total_ns: i128, call_count: u64 };
pub var _profile_entries = std.StringHashMap(_ProfileEntry).init(std.heap.page_allocator);
pub var _profile_name_stack: std.ArrayList([]const u8) = .empty;
pub var _profile_time_stack: std.ArrayList(i128) = .empty;
pub fn _profile_start(name: []const u8) void {
    _profile_name_stack.append(std.heap.page_allocator, name) catch @panic("OOM");
    _profile_time_stack.append(std.heap.page_allocator, std.Io.Timestamp.now(_io, .awake).nanoseconds) catch @panic("OOM");
}
// ── line coverage (2026-09-23) ──────────────────────────────────────────────────
// `--census` (2026-10-23, memory_model.md §3 item 6): who allocates, where, how much.
// Codegen sets `_zbr_site` beside each statement's `// zbr:` marker and saves/restores it
// around every function, constructor and statement lambda, so an allocation made after a
// call returns is charged to the CALLER's line, not to the callee's last one. The entry
// prologue wraps whatever `_allocator` is at that moment (the program arena, or a host's
// allocator in --library-mode) with `_ZbrCensAlloc`, and every scoped `allocate` block wraps
// its own; each allocation is counted under (source line, return address). The return
// address names the KIND -- `_str_concat`, `ensureTotalCapacityPrecise` (container growth),
// `Parser.init` -- once symbolised at report time from the binary's debug info; a build
// without debug info (--release) prints the address and says the kind is unresolved.
// `_zbr_cens_flush` prints the report on stderr and writes zebra-census.json
// ($ZEBRA_CENSUS_OUT) at exit; a host can call it any time. NOT counted: the runtime's
// page-allocator escape hatches (JSON values, raise messages, HTTP buffers, the pool
// headers) -- the report says so rather than letting their absence read as zero.
pub const _ZbrSite = struct { path: []const u8 = "<init>", line: u32 = 0 };
pub threadlocal var _zbr_site: _ZbrSite = .{};
pub var _zbr_cens_on: bool = false;
// A row is (site, return address). The innermost frame is usually a std function
// (`concatMaybeSentinel`, `ensureTotalCapacityPrecise`), so the first time a row is seen the
// census walks the stack and keeps its first frames; the report names the first frame OUTSIDE
// std as the kind and the innermost one as `via`. Walking only on a row's FIRST allocation is
// what makes the census affordable: a walk costs ~6 us on Windows, measured, and a loop makes
// the same row hundreds of thousands of times. (So a row's frames are those of its first
// allocation; the line and the return address pin all but a std-internal path.)
const _zbr_cens_depth = 12;
const _ZbrCensKey = struct { path: usize, line: u32, ra: usize };
// `kept_*` (2026-11-04): the blocks still live at report time that this row allocated or last
// resized. Each wrapper keeps a pointer map (address -> row, length): an allocation enters it, a
// free takes it out and credits its row, a resize MOVES the whole block to the resizing row (so a
// row's kept can exceed what it requested -- a List grown at line 40 keeps its whole buffer
// there), and a scoped block's release credits everything it held. The maps live on the page
// allocator, outside every count, and the report says so.
const _ZbrCensVal = struct { path: []const u8, frames: [_zbr_cens_depth]usize = @splat(0), count: u64 = 0, bytes: u64 = 0, kept_count: u64 = 0, kept_bytes: u64 = 0 };
const _ZbrCensLive = struct { key: _ZbrCensKey, len: usize };
var _zbr_cens_map: std.AutoHashMapUnmanaged(_ZbrCensKey, _ZbrCensVal) = .empty;
var _zbr_cens_mu: std.Io.Mutex = .init;
pub const _ZbrCensTotals = struct {
    allocs: u64 = 0, // successful allocations
    bytes: u64 = 0, // bytes requested: allocations plus in-place growth
    frees: u64 = 0,
    freed: u64 = 0, // bytes handed back (an arena keeps most of them -- see the gap)
    live: i64 = 0, // requested minus handed back: under the arena, everything never freed
    peak: i64 = 0,
    interned: u64 = 0, // strings the intern pool copied (they bypass `_allocator`)
    interned_bytes: u64 = 0,
    released_scopes: u64 = 0, // scoped `allocate` blocks that ended (their arena freed at once)
    unseen_frees: u64 = 0, // frees of a block the wrapper never saw allocated (a census installed mid-run)
    unseen_resizes: u64 = 0,
    len_mismatch: u64 = 0, // a free or resize whose length differs from the one recorded: a bug somewhere
};
pub var _zbr_cens: _ZbrCensTotals = .{};
fn _zbr_cens_lock() void {
    if (comptime !@import("builtin").single_threaded) _zbr_cens_mu.lockUncancelable(_io);
}
fn _zbr_cens_unlock() void {
    if (comptime !@import("builtin").single_threaded) _zbr_cens_mu.unlock(_io);
}
const _ZbrCensRowRef = struct { key: _ZbrCensKey, row: *_ZbrCensVal };
/// The row for (site, return address), made on first use. Caller holds the lock. The pointer is
/// valid until the next insertion into `_zbr_cens_map`.
fn _zbr_cens_row(site: _ZbrSite, ra: usize) ?_ZbrCensRowRef {
    const key: _ZbrCensKey = .{ .path = @intFromPtr(site.path.ptr), .line = site.line, .ra = ra };
    const gop = _zbr_cens_map.getOrPut(std.heap.page_allocator, key) catch return null;
    if (!gop.found_existing) {
        gop.value_ptr.* = .{ .path = site.path };
        const st = std.debug.captureCurrentStackTrace(.{ .first_address = ra }, &gop.value_ptr.frames);
        if (st.return_addresses.len == 0) gop.value_ptr.frames[0] = ra; // no unwinder: the one address we have
    }
    return .{ .key = key, .row = gop.value_ptr };
}
/// Takes a block out of `w`'s pointer map and off its row's kept figures. Caller holds the lock.
/// False when the wrapper never saw the block allocated.
fn _zbr_cens_drop(w: *_ZbrCensAlloc, p: usize, len: usize) bool {
    const kv = w.ptrs.fetchRemove(p) orelse return false;
    if (kv.value.len != len) _zbr_cens.len_mismatch += 1;
    if (_zbr_cens_map.getPtr(kv.value.key)) |row| {
        row.kept_count -= 1;
        row.kept_bytes -= kv.value.len; // what was added, whatever length the caller claims now
    }
    return true;
}
fn _zbr_cens_note(w: *_ZbrCensAlloc, p: [*]u8, len: usize, ra: usize) void {
    const site = _zbr_site;
    _zbr_cens_lock();
    defer _zbr_cens_unlock();
    w.live += @intCast(len);
    _zbr_cens.allocs += 1;
    _zbr_cens.bytes += len;
    _zbr_cens.live += @intCast(len);
    if (_zbr_cens.live > _zbr_cens.peak) _zbr_cens.peak = _zbr_cens.live;
    const r = _zbr_cens_row(site, ra) orelse return;
    r.row.count += 1;
    r.row.bytes += len;
    w.ptrs.put(std.heap.page_allocator, @intFromPtr(p), .{ .key = r.key, .len = len }) catch return;
    r.row.kept_count += 1;
    r.row.kept_bytes += len;
}
fn _zbr_cens_shrink(w: *_ZbrCensAlloc, p: usize, len: usize) void {
    _zbr_cens_lock();
    defer _zbr_cens_unlock();
    w.live -= @intCast(len);
    w.freed += len;
    _zbr_cens.frees += 1;
    _zbr_cens.freed += len;
    _zbr_cens.live -= @intCast(len);
    if (!_zbr_cens_drop(w, p, len)) _zbr_cens.unseen_frees += 1;
}
pub fn _zbr_cens_intern(len: usize) void {
    if (!_zbr_cens_on) return;
    _zbr_cens_lock();
    defer _zbr_cens_unlock();
    _zbr_cens.interned += 1;
    _zbr_cens.interned_bytes += len;
}
/// A counting wrapper over `child`. `live` is this wrapper's own share, so a scoped block's
/// arena -- freed all at once by deinit, with no per-allocation free -- can be released in one
/// step (`_zbr_cens_release`).
pub const _ZbrCensAlloc = struct {
    child: std.mem.Allocator,
    live: i64 = 0,
    freed: u64 = 0, // bytes this wrapper handed back to its child
    ptrs: std.AutoHashMapUnmanaged(usize, _ZbrCensLive) = .empty, // the live blocks it made
    pub const _vt: std.mem.Allocator.VTable = .{ .alloc = _a, .resize = _r, .remap = _m, .free = _f };
    pub fn allocator(self: *_ZbrCensAlloc) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &_vt };
    }
    fn _a(ctx: *anyopaque, len: usize, al: std.mem.Alignment, ra: usize) ?[*]u8 {
        const self: *_ZbrCensAlloc = @ptrCast(@alignCast(ctx));
        const p = self.child.vtable.alloc(self.child.ptr, len, al, ra) orelse return null;
        _zbr_cens_note(self, p, len, ra);
        return p;
    }
    fn _r(ctx: *anyopaque, mem: []u8, al: std.mem.Alignment, new_len: usize, ra: usize) bool {
        const self: *_ZbrCensAlloc = @ptrCast(@alignCast(ctx));
        if (!self.child.vtable.resize(self.child.ptr, mem, al, new_len, ra)) return false;
        self._moved(@intFromPtr(mem.ptr), @intFromPtr(mem.ptr), mem.len, new_len, ra);
        return true;
    }
    fn _m(ctx: *anyopaque, mem: []u8, al: std.mem.Alignment, new_len: usize, ra: usize) ?[*]u8 {
        const self: *_ZbrCensAlloc = @ptrCast(@alignCast(ctx));
        const p = self.child.vtable.remap(self.child.ptr, mem, al, new_len, ra) orelse return null;
        self._moved(@intFromPtr(mem.ptr), @intFromPtr(p), mem.len, new_len, ra);
        return p;
    }
    fn _f(ctx: *anyopaque, mem: []u8, al: std.mem.Alignment, ra: usize) void {
        const self: *_ZbrCensAlloc = @ptrCast(@alignCast(ctx));
        self.child.vtable.free(self.child.ptr, mem, al, ra);
        _zbr_cens_shrink(self, @intFromPtr(mem.ptr), mem.len);
    }
    /// A resize or remap that succeeded: `oldp` (old bytes) is now `newp` (new bytes). Growth is
    /// requested bytes, not a new allocation. The WHOLE block moves to the resizing row: the old
    /// row's kept loses the old length, this row's gains the new one, and `bytes` above took only
    /// the difference. A shrink in place follows the same rule with a negative difference (the
    /// block now belongs to the line that shrank it -- `toOwnedSlice` hands a buffer to its caller).
    fn _moved(self: *_ZbrCensAlloc, oldp: usize, newp: usize, old: usize, new: usize, ra: usize) void {
        const site = _zbr_site;
        _zbr_cens_lock();
        defer _zbr_cens_unlock();
        if (new > old) {
            self.live += @intCast(new - old);
            _zbr_cens.bytes += new - old;
            _zbr_cens.live += @intCast(new - old);
            if (_zbr_cens.live > _zbr_cens.peak) _zbr_cens.peak = _zbr_cens.live;
        } else if (old > new) {
            self.live -= @intCast(old - new);
            self.freed += old - new;
            _zbr_cens.freed += old - new;
            _zbr_cens.live -= @intCast(old - new);
        }
        if (oldp == newp) {
            // In place (the common case: an ArrayList growing or `toOwnedSlice` shrinking): the
            // map entry is rewritten, not removed and re-inserted.
            const ent = self.ptrs.getPtr(oldp) orelse return self._unseenResize(site, old, new, ra);
            if (ent.len != old) _zbr_cens.len_mismatch += 1;
            const was = ent.*;
            const r = _zbr_cens_row(site, ra) orelse {
                _ = _zbr_cens_drop(self, oldp, was.len);
                return;
            };
            if (new > old) r.row.bytes += new - old;
            if (std.meta.eql(was.key, r.key)) {
                r.row.kept_bytes = r.row.kept_bytes - was.len + new;
            } else {
                if (_zbr_cens_map.getPtr(was.key)) |orow| {
                    orow.kept_count -= 1;
                    orow.kept_bytes -= was.len;
                }
                r.row.kept_count += 1;
                r.row.kept_bytes += new;
            }
            ent.* = .{ .key = r.key, .len = new };
            return;
        }
        if (!_zbr_cens_drop(self, oldp, old)) return self._unseenResize(site, old, new, ra);
        const r = _zbr_cens_row(site, ra) orelse return;
        if (new > old) r.row.bytes += new - old;
        self.ptrs.put(std.heap.page_allocator, newp, .{ .key = r.key, .len = new }) catch return;
        r.row.kept_count += 1;
        r.row.kept_bytes += new;
    }
    /// A block from before the census was resized: its growth is counted, it is not kept.
    fn _unseenResize(self: *_ZbrCensAlloc, site: _ZbrSite, old: usize, new: usize, ra: usize) void {
        _ = self;
        _zbr_cens.unseen_resizes += 1;
        if (new <= old) return;
        const r = _zbr_cens_row(site, ra) orelse return;
        r.row.bytes += new - old;
    }
};
pub var _zbr_cens_root: _ZbrCensAlloc = .{ .child = undefined };
var _zbr_cens_root_is_arena: bool = false;
/// BUG-677: who installed the census, so a second install can say so; and whether the
/// program was built with --census=host, so a report with no install can say so.
var _zbr_cens_by_entry: bool = false;
var _zbr_cens_again_noted: bool = false;
var _zbr_cens_host: bool = false;
/// The entry prologue of a plain --census build.
pub fn _zbr_cens_install_entry() void {
    _zbr_cens_install();
    _zbr_cens_by_entry = true;
}
/// The entry prologue of a --census=host build: nothing is counted until the host installs.
pub fn _zbr_cens_mark_host() void {
    _zbr_cens_host = true;
}
/// Wrap the allocator in force NOW (the arena, or a library host's). A second call changes
/// nothing, and says so once (BUG-677: a host's late install was silently a whole-run census).
pub fn _zbr_cens_install() void {
    if (_zbr_cens_on) {
        if (!_zbr_cens_again_noted) {
            _zbr_cens_again_noted = true;
            const msg = if (_zbr_cens_by_entry)
                "zebra census: _zbr_cens_install() called again -- the entry prologue installed the census (built with --census), so counts still run from start-up. Build with --census=host to open the window yourself.\n"
            else
                "zebra census: _zbr_cens_install() called again -- an earlier call installed the census, so counts still run from then.\n";
            _zbr_stderr().writeStreamingAll(_io, msg) catch {};
        }
        return;
    }
    _zbr_cens_on = true;
    _zbr_cens_root_is_arena = !_host_alloc_set;
    _zbr_cens_root = .{ .child = _allocator };
    _allocator = _zbr_cens_root.allocator();
}
/// A scoped `allocate` block's wrapper, emitted as a local: `.child` is the block's own
/// allocator; on exit the block's arena frees everything it held at once.
pub fn _zbr_cens_release(w: *_ZbrCensAlloc) void {
    _zbr_cens_lock();
    defer _zbr_cens_unlock();
    var it = w.ptrs.iterator();
    while (it.next()) |e| if (_zbr_cens_map.getPtr(e.value_ptr.key)) |row| {
        row.kept_count -= 1;
        row.kept_bytes -= e.value_ptr.len;
    };
    w.ptrs.deinit(std.heap.page_allocator);
    w.ptrs = .empty;
    if (w.live <= 0) return;
    _zbr_cens.freed += @intCast(w.live);
    _zbr_cens.live -= w.live;
    _zbr_cens.released_scopes += 1;
    w.live = 0;
}
const _ZbrCensRow = struct { path: []const u8, line: u32, frames: [_zbr_cens_depth]usize, count: u64, bytes: u64, kept_count: u64, kept_bytes: u64 };
const _ZbrCensSym = struct { name: ?[]const u8, in_std: bool };
const _ZbrCensKind = struct { kind: ?[]const u8, via: ?[]const u8 };
const _ZbrCensOut = struct { path: []const u8, line: u32, kind: ?[]const u8, via: ?[]const u8, f0: usize, count: u64, bytes: u64, kept_count: u64, kept_bytes: u64 };
fn _zbr_cens_sym(ra: usize, cache: *std.AutoHashMapUnmanaged(usize, _ZbrCensSym), syms: *std.ArrayList(std.debug.Symbol), text: std.mem.Allocator) _ZbrCensSym {
    if (cache.get(ra)) |c| return c;
    var r: _ZbrCensSym = .{ .name = null, .in_std = false };
    if (std.debug.getSelfDebugInfo()) |si| {
        syms.clearRetainingCapacity();
        if (si.getSymbols(_io, std.heap.page_allocator, text, ra -| 1, false, syms)) |_| {
            for (syms.items) |s| if (s.name) |n| {
                const file: []const u8 = if (s.source_location) |sl| sl.file_name else "";
                r = .{ .name = n, .in_std = std.mem.indexOf(u8, file, "lib/std/") != null or std.mem.indexOf(u8, file, "lib\\std\\") != null };
                break;
            };
        } else |_| {}
    } else |_| {}
    cache.put(text, ra, r) catch {};
    return r;
}
fn _zbr_cens_kind(frames: [_zbr_cens_depth]usize, cache: *std.AutoHashMapUnmanaged(usize, _ZbrCensSym), syms: *std.ArrayList(std.debug.Symbol), text: std.mem.Allocator) _ZbrCensKind {
    var via: ?[]const u8 = null;
    for (frames, 0..) |ra, i| {
        if (ra == 0) break;
        const s = _zbr_cens_sym(ra, cache, syms, text);
        const n = s.name orelse return .{ .kind = null, .via = via };
        if (!s.in_std) return .{ .kind = n, .via = via };
        if (i == 0) via = n;
    }
    return .{ .kind = via, .via = null }; // every frame we kept is std: name the innermost
}
fn _zbr_cens_mb(b: anytype) f64 {
    return @as(f64, @floatFromInt(b)) / (1024.0 * 1024.0);
}
fn _zbr_cens_json_str(out: *std.ArrayList(u8), a: std.mem.Allocator, s: []const u8) void {
    out.append(a, '"') catch return;
    for (s) |c| {
        switch (c) {
            '"' => out.appendSlice(a, "\\\"") catch return,
            '\\' => out.appendSlice(a, "\\\\") catch return,
            else => if (c < 0x20) {} else out.append(a, c) catch return,
        }
    }
    out.append(a, '"') catch return;
}
/// The census report: stderr summary + top sites, and the JSON file. Safe to call more than
/// once (a host can dump mid-run); allocates only from the page allocator, so it does not
/// count itself.
pub fn _zbr_cens_flush() void {
    if (!_zbr_cens_on) {
        // BUG-677: no report is not an empty report -- say which it is
        if (_zbr_cens_host) _zbr_stderr().writeStreamingAll(_io, "zebra census: built with --census=host and never installed (_zbr_cens_install() was not called), so nothing was counted -- no report, no zebra-census.json.\n") catch {};
        return;
    }
    const pa = std.heap.page_allocator;
    var text_arena = std.heap.ArenaAllocator.init(pa);
    defer text_arena.deinit();
    const ta = text_arena.allocator();
    _zbr_cens_lock();
    const t = _zbr_cens;
    var rows: std.ArrayList(_ZbrCensRow) = .empty;
    var it = _zbr_cens_map.iterator();
    while (it.next()) |e| rows.append(ta, .{ .path = e.value_ptr.path, .line = e.key_ptr.line, .frames = e.value_ptr.frames, .count = e.value_ptr.count, .bytes = e.value_ptr.bytes, .kept_count = e.value_ptr.kept_count, .kept_bytes = e.value_ptr.kept_bytes }) catch break;
    // The census's own tables, approximately (slots x entry + a metadata byte); page memory.
    const table_bytes: usize = _zbr_cens_map.capacity() * (@sizeOf(_ZbrCensKey) + @sizeOf(_ZbrCensVal) + 1) + _zbr_cens_root.ptrs.capacity() * (@sizeOf(usize) + @sizeOf(_ZbrCensLive) + 1);
    _zbr_cens_unlock();
    // Name each row's kind, then merge rows that differ only in deeper frames: the report is
    // about (line, kind, via), and three callers of the same growth path are one row to a reader.
    var syms: std.ArrayList(std.debug.Symbol) = .empty;
    var sym_cache: std.AutoHashMapUnmanaged(usize, _ZbrCensSym) = .empty;
    var merged: std.StringHashMapUnmanaged(usize) = .empty;
    var outs: std.ArrayList(_ZbrCensOut) = .empty;
    var unresolved: usize = 0;
    for (rows.items) |r| {
        const k = _zbr_cens_kind(r.frames, &sym_cache, &syms, ta);
        const key = std.fmt.allocPrint(ta, "{x}\x00{d}\x00{s}\x00{s}\x00{x}", .{ @intFromPtr(r.path.ptr), r.line, k.kind orelse "", k.via orelse "", if (k.kind == null) r.frames[0] else 0 }) catch continue;
        const gop = merged.getOrPut(ta, key) catch continue;
        if (gop.found_existing) {
            outs.items[gop.value_ptr.*].count += r.count;
            outs.items[gop.value_ptr.*].bytes += r.bytes;
            outs.items[gop.value_ptr.*].kept_count += r.kept_count;
            outs.items[gop.value_ptr.*].kept_bytes += r.kept_bytes;
        } else {
            gop.value_ptr.* = outs.items.len;
            outs.append(ta, .{ .path = r.path, .line = r.line, .kind = k.kind, .via = k.via, .f0 = r.frames[0], .count = r.count, .bytes = r.bytes, .kept_count = r.kept_count, .kept_bytes = r.kept_bytes }) catch continue;
            if (k.kind == null) unresolved += 1;
        }
    }
    const _Cmp = struct {
        fn gt(_: void, x: _ZbrCensOut, y: _ZbrCensOut) bool {
            return if (x.bytes != y.bytes) x.bytes > y.bytes else x.count > y.count;
        }
    };
    std.mem.sort(_ZbrCensOut, outs.items, {}, _Cmp.gt);
    var kept_total: u64 = 0;
    var kept_blocks: u64 = 0;
    var kept_sites: usize = 0;
    for (outs.items) |r| {
        kept_total += r.kept_bytes;
        kept_blocks += r.kept_count;
        if (r.kept_bytes > 0) kept_sites += 1;
    }
    var err: std.ArrayList(u8) = .empty;
    const w = struct {
        fn p(o: *std.ArrayList(u8), a: std.mem.Allocator, comptime f: []const u8, args: anytype) void {
            const s = std.fmt.allocPrint(a, f, args) catch return;
            o.appendSlice(a, s) catch {};
        }
    };
    w.p(&err, ta, "── Allocation census (--census) ─────────────────────────────────\n", .{});
    w.p(&err, ta, "  allocations {d}, {d:.2} MB requested; {d} frees, {d:.2} MB handed back; {d:.2} MB never freed (peak {d:.2} MB)\n", .{ t.allocs, _zbr_cens_mb(t.bytes), t.frees, _zbr_cens_mb(t.freed), _zbr_cens_mb(t.live), _zbr_cens_mb(t.peak) });
    w.p(&err, ta, "  interned strings: {d} ({d:.2} MB, outside the counts above)\n", .{ t.interned, _zbr_cens_mb(t.interned_bytes) });
    if (t.released_scopes > 0) w.p(&err, ta, "  scoped allocate blocks ended: {d} (their arenas returned what they held)\n", .{t.released_scopes});
    w.p(&err, ta, "  free-at-sweep: {d} containers queued and not yet swept, {d} freed by {d} sweeps, {d} duplicate queueings ignored\n", .{ _zbr_sweep_q.items.len, _zbr_sweep_freed, _zbr_sweep_runs, _zbr_sweep_dupes });
    if (_zbr_cens_root_is_arena) {
        // What the arena holds = what was never freed + what was freed and KEPT (an arena
        // returns only its newest allocation: outgrown List/map/builder buffers land here) +
        // slack (the unused end of its newest chunk, alignment, chunk headers).
        const cap: i64 = @intCast(_arena.queryCapacity());
        const held: i64 = _zbr_cens_root.live + @as(i64, @intCast(t.interned_bytes));
        const kept: i64 = @intCast(_zbr_cens_root.freed);
        w.p(&err, ta, "  program arena holds {d:.2} MB from the OS: {d:.2} MB never freed, {d:.2} MB freed but kept (outgrown buffers), {d:.2} MB slack (chunk tail, alignment)\n", .{ _zbr_cens_mb(cap), _zbr_cens_mb(held), _zbr_cens_mb(kept), _zbr_cens_mb(@max(cap - held - kept, 0)) });
    } else {
        w.p(&err, ta, "  allocator: the host's (--library-mode); the arena line does not apply\n", .{});
    }
    w.p(&err, ta, "  NOT counted: the runtime's page-allocator escape hatches (JSON values, raise messages, HTTP buffers, pool headers), nor the census's own tables (~{d:.2} MB)\n", .{_zbr_cens_mb(table_bytes)});
    w.p(&err, ta, "  kept (still live now, charged to the site that allocated or last resized each block): {d} blocks, {d:.2} MB\n", .{ kept_blocks, _zbr_cens_mb(kept_total) });
    w.p(&err, ta, "  blocks the census never saw allocated: {d} frees, {d} resizes (expected when the census was installed after the program started -- an embedding host, --census-at; otherwise a block freed through an allocator that did not make it)\n", .{ t.unseen_frees, t.unseen_resizes });
    w.p(&err, ta, "  frees or resizes with a length other than the one allocated: {d}\n", .{t.len_mismatch});
    w.p(&err, ta, "  {d} sites; top by bytes requested:\n    {s:<28} {s:<48} {s:>10}  {s:>13}  {s:>13}\n", .{ outs.items.len, "site", "kind", "allocs", "requested", "kept" });
    const _Row = struct {
        fn line(o: *std.ArrayList(u8), a: std.mem.Allocator, r: _ZbrCensOut) void {
            const loc = std.fmt.allocPrint(a, "{s}:{d}", .{ std.fs.path.basename(r.path), r.line }) catch return;
            const k: []const u8 = if (r.kind) |kk|
                (if (r.via) |v| (std.fmt.allocPrint(a, "{s} (via {s})", .{ kk, v }) catch kk) else kk)
            else
                std.fmt.allocPrint(a, "?0x{x}", .{r.f0}) catch "?";
            const s = std.fmt.allocPrint(a, "    {s:<28} {s:<48} {d:>10}  {d:>10.3} MB  {d:>10.3} MB\n", .{ loc, k, r.count, _zbr_cens_mb(r.bytes), _zbr_cens_mb(r.kept_bytes) }) catch return;
            o.appendSlice(a, s) catch {};
        }
    };
    for (outs.items[0..@min(outs.items.len, 25)]) |r| _Row.line(&err, ta, r);
    // The second ranking: what is still held, which is what a leak or a cache looks like.
    const by_kept = ta.dupe(_ZbrCensOut, outs.items) catch outs.items[0..0];
    const _CmpK = struct {
        fn gt(_: void, x: _ZbrCensOut, y: _ZbrCensOut) bool {
            return if (x.kept_bytes != y.kept_bytes) x.kept_bytes > y.kept_bytes else x.kept_count > y.kept_count;
        }
    };
    std.mem.sort(_ZbrCensOut, by_kept, {}, _CmpK.gt);
    w.p(&err, ta, "  top by bytes kept ({d} of {d} sites hold anything):\n", .{ kept_sites, outs.items.len });
    for (by_kept[0..@min(kept_sites, 15)]) |r| _Row.line(&err, ta, r);
    if (unresolved > 0) w.p(&err, ta, "  {d} of {d} sites have an UNRESOLVED kind: this binary carries no debug info for that address (a --release build has none) -- shown as ?0x<address>\n", .{ unresolved, outs.items.len });
    _zbr_stderr().writeStreamingAll(_io, err.items) catch {};

    var out: std.ArrayList(u8) = .empty;
    w.p(&out, ta, "{{\"version\": 2, \"keptNote\": \"keptBytes is what is still live at this report and was allocated or last resized at the site; a resize moves the whole block, so it can exceed the bytes the site requested\", \"totals\": {{\"allocations\": {d}, \"bytes\": {d}, \"frees\": {d}, \"freed\": {d}, \"live\": {d}, \"peak\": {d}, \"interned\": {d}, \"internedBytes\": {d}, \"releasedScopes\": {d}", .{ t.allocs, t.bytes, t.frees, t.freed, t.live, t.peak, t.interned, t.interned_bytes, t.released_scopes });
    w.p(&out, ta, ", \"keptBytes\": {d}, \"keptCount\": {d}, \"unseenFrees\": {d}, \"unseenResizes\": {d}, \"lengthMismatches\": {d}, \"censusTableBytes\": {d}", .{ kept_total, kept_blocks, t.unseen_frees, t.unseen_resizes, t.len_mismatch, table_bytes });
    w.p(&out, ta, ", \"sweepPending\": {d}, \"sweepFreed\": {d}, \"sweeps\": {d}, \"sweepDuplicates\": {d}", .{ _zbr_sweep_q.items.len, _zbr_sweep_freed, _zbr_sweep_runs, _zbr_sweep_dupes });
    if (_zbr_cens_root_is_arena) w.p(&out, ta, ", \"arenaCapacity\": {d}, \"arenaFreedKept\": {d}", .{ _arena.queryCapacity(), _zbr_cens_root.freed });
    w.p(&out, ta, "}}, \"sites\": [", .{});
    for (outs.items, 0..) |r, i| {
        if (i > 0) out.appendSlice(ta, ", ") catch {};
        out.appendSlice(ta, "{\"file\": ") catch {};
        _zbr_cens_json_str(&out, ta, r.path);
        w.p(&out, ta, ", \"line\": {d}, \"kind\": ", .{r.line});
        if (r.kind) |k| _zbr_cens_json_str(&out, ta, k) else out.appendSlice(ta, "null") catch {};
        out.appendSlice(ta, ", \"via\": ") catch {};
        if (r.via) |v| _zbr_cens_json_str(&out, ta, v) else out.appendSlice(ta, "null") catch {};
        w.p(&out, ta, ", \"count\": {d}, \"bytes\": {d}, \"keptCount\": {d}, \"keptBytes\": {d}}}", .{ r.count, r.bytes, r.kept_count, r.kept_bytes });
    }
    out.appendSlice(ta, "]}\n") catch {};
    const path: []const u8 = _sys_getenv("ZEBRA_CENSUS_OUT") orelse "zebra-census.json";
    const _f = std.Io.Dir.cwd().createFile(_io, path, .{}) catch return;
    defer _f.close(_io);
    _f.writeStreamingAll(_io, out.items) catch {};
}
// Each module compiled with `--coverage` ends with a `_zbr_covf` record: its path, the
// sorted instrumented source lines (the denominator) and a counter per source line;
// genStmt bumps the counter beside the `// zbr:` marker. The entry prologue attaches
// every module's record here and `_zbr_cov_flush` writes zebra-coverage.json on exit
// (a defer in main; `sys.exit` goes through `_zbr_exit` so the defer is not skipped).
// Path: $ZEBRA_COVERAGE_OUT, else zebra-coverage.json in the cwd. One map per file,
// keyed by line, value the count -- the key set IS the instrumented set, so a consumer
// needs no second list and a line absent from the map is not code.
pub const _ZbrCovFile = struct { path: []const u8, lines: []const u32, counts: []u32, next: ?*_ZbrCovFile = null, attached: bool = false };
pub var _zbr_cov_head: ?*_ZbrCovFile = null;
pub fn _zbr_cov_attach(f: *_ZbrCovFile) void {
    if (f.attached) return;
    f.attached = true;
    f.next = _zbr_cov_head;
    _zbr_cov_head = f;
}
pub fn _zbr_cov_flush() void {
    var f = _zbr_cov_head orelse return;
    var out = std.ArrayList(u8).empty;
    defer out.deinit(_allocator);
    out.appendSlice(_allocator, "{\"version\": 1, \"files\": {") catch return;
    var first_file = true;
    while (true) {
        if (!first_file) out.appendSlice(_allocator, ", ") catch return;
        first_file = false;
        const head = std.fmt.allocPrint(_allocator, "\"{s}\": {{\"lines\": {{", .{f.path}) catch return;
        out.appendSlice(_allocator, head) catch return;
        for (f.lines, 0..) |ln, i| {
            if (i > 0) out.appendSlice(_allocator, ", ") catch return;
            const c: u32 = if (ln < f.counts.len) f.counts[ln] else 0;
            const cell = std.fmt.allocPrint(_allocator, "\"{d}\": {d}", .{ ln, c }) catch return;
            out.appendSlice(_allocator, cell) catch return;
        }
        out.appendSlice(_allocator, "}}") catch return;
        f = f.next orelse break;
    }
    out.appendSlice(_allocator, "}}\n") catch return;
    const path: []const u8 = _sys_getenv("ZEBRA_COVERAGE_OUT") orelse "zebra-coverage.json";
    const _f = std.Io.Dir.cwd().createFile(_io, path, .{}) catch return;
    defer _f.close(_io);
    _f.writeStreamingAll(_io, out.items) catch {};
}
// sys.exit: flush coverage first (a defer does not run across process.exit), then the
// C-style truncation BUG-326 chose: -1 -> 255, 256 -> 0.
/// BUG-466: an error that propagates out of `main` (a `?` with no catch above it) ends the
/// program the way an uncaught exception does -- its message on stderr, exit status 1 --
/// instead of Zig's `error: ZebraError` plus a stack trace into generated code. Called from
/// an `errdefer` in a throwing free `main`, and from the class-`main` wrapper; exits through
/// `_zbr_exit` so a --coverage run still writes its file.
pub fn _zbr_uncaught(e: anyerror) noreturn {
    if (e == error.ZebraError and _error_ctx.message.len > 0) {
        if (_error_ctx.at.len > 0) {
            std.debug.print("Error at {s}: {s}\n", .{ _error_ctx.at, _error_ctx.message });
        } else {
            std.debug.print("Error: {s}\n", .{_error_ctx.message});
        }
    } else {
        std.debug.print("Error: {s}\n", .{@errorName(e)});
    }
    _zbr_exit(1);
}
/// BUG-545: `xs.pop()` -- the last element, or a Zebra error on an empty list (the call is
/// written `xs.pop()?` or caught, like any throws call).
pub fn _ZbrPopOf(comptime L: type) type {
    return @typeInfo(@FieldType(std.meta.Child(L), "items")).pointer.child;
}
pub fn _zbr_list_pop(xs: anytype) anyerror!_ZbrPopOf(@TypeOf(xs)) {
    if (xs.pop()) |v| return v;
    _error_ctx = .{ .message = "pop from an empty list" };
    return error.ZebraError;
}
/// A `test_*` fn's `assert c, "msg"`: the failure text carries the location first.
pub fn _zbr_assert_msg_at(loc: []const u8, msg: []const u8) []const u8 {
    return std.fmt.allocPrint(_allocator, "assert failed at {s}: {s}", .{ loc, msg }) catch msg;
}
pub fn _zbr_exit(code: i64) noreturn {
    // Output claims: the summary prints on the sys.exit path too, and a program that
    // would exit 0 with a failed or (under --claims) never-reached claim exits 1.
    var c = code;
    if (_zbr_claims_finish() and c == 0) c = 1;
    _zbr_cov_flush();
    _zbr_cens_flush();
    std.process.exit(@truncate(@as(u64, @bitCast(c))));
}
// Output claims (docs/design/claims_and_contract_coverage.md, settled with the V route
// in its "round 2"): a `# =>` comment after a print states the line it prints. Under
// `zebra test` and `--claims`, codegen emits each claimed print in the ROOT module as
// `_zbr_print_claim(line, expected, fmt, args)` and the root carries a table of its claim
// sites, sorted by line. A failure is printed when it happens and counted; nothing traps.
// The test harness compares the count before and after each test. At the end (normal
// return, sys.exit, an uncaught error) the never-reached sites and one summary line go to
// stderr. Not thread-safe: the counters are plain globals, so claims in code run on
// several threads at once may miscount.
pub const _ZbrClaimSite = struct { line: u32, hit: bool = false };
var _zbr_claim_loc: []const u8 = "";
var _zbr_claim_sites: ?[]_ZbrClaimSite = null;
var _zbr_claim_strict: bool = false; // --claims: a never-reached site fails the run
var _zbr_claim_n: u64 = 0;
var _zbr_claim_fail: u64 = 0;
var _zbr_claim_unhit: u64 = 0;
var _zbr_claim_mark: u64 = 0;
var _zbr_claim_reason: []const u8 = "";
var _zbr_claim_done: bool = false;
pub fn _zbr_claims_install(loc: []const u8, sites: []_ZbrClaimSite, strict: bool) void {
    _zbr_claim_loc = loc;
    _zbr_claim_sites = sites;
    _zbr_claim_strict = strict;
}
pub fn _zbr_print_claim(line: u32, expected: []const u8, comptime fmt: []const u8, args: anytype) void {
    const full = std.fmt.allocPrint(_allocator, fmt, args) catch @panic("OOM");
    defer _allocator.free(full);
    _zbr_stdout().writeStreamingAll(_io, full) catch {};
    const sites = _zbr_claim_sites orelse return;
    var got: []const u8 = full;
    if (got.len > 0 and got[got.len - 1] == '\n') got = got[0 .. got.len - 1];
    got = std.mem.trim(u8, got, " \t");
    for (sites) |*st| {
        if (st.line == line) {
            st.hit = true;
            break;
        }
    }
    _zbr_claim_n += 1;
    if (std.mem.eql(u8, got, expected)) return;
    _zbr_claim_fail += 1;
    const msg = std.fmt.allocPrint(_allocator, "claim failed at {s}:{d}: expected `{s}`, got `{s}`", .{ _zbr_claim_loc, line, expected, got }) catch "claim failed";
    std.debug.print("{s}\n", .{msg});
    if (_zbr_claim_fail == _zbr_claim_mark + 1) _zbr_claim_reason = msg;
}
/// Prints the never-reached sites and the summary once; true when the claims fail the run.
pub fn _zbr_claims_finish() bool {
    const sites = _zbr_claim_sites orelse return false;
    if (sites.len == 0) return false;
    if (!_zbr_claim_done) {
        _zbr_claim_done = true;
        for (sites) |st| {
            if (!st.hit) {
                _zbr_claim_unhit += 1;
                std.debug.print("claim never reached at {s}:{d}\n", .{ _zbr_claim_loc, st.line });
            }
        }
        std.debug.print("claims: {d} checked, {d} held, {d} failed, {d} never reached\n", .{ _zbr_claim_n, _zbr_claim_n - _zbr_claim_fail, _zbr_claim_fail, _zbr_claim_unhit });
    }
    return _zbr_claim_fail > 0 or (_zbr_claim_strict and _zbr_claim_unhit > 0);
}
/// `--claims`: a defer in the entry, so a normal return of `main` reports and fails.
pub fn _zbr_claims_end() void {
    if (_zbr_claims_finish()) _zbr_exit(1);
}
/// `zebra test`: around each test.
pub fn _zbr_claim_test_begin() void {
    _zbr_claim_mark = _zbr_claim_fail;
    _zbr_claim_reason = "";
}
pub fn _zbr_claim_test_failed() bool {
    return _zbr_claim_fail > _zbr_claim_mark;
}
pub fn _zbr_claim_test_reason() []const u8 {
    return _zbr_claim_reason;
}
/// BUG-295: a computed module var in an import cycle is initialised on FIRST USE, by
/// `_zbr_mvref_<name>()` in its defining module. Each initialiser in progress is one
/// frame here (the frame lives on the accessor's stack), so an initialiser that needs
/// its own value -- a genuine cycle -- can name the whole chain. No fixed capacity.
pub const _ZbrInitFrame = struct { name: []const u8, prev: ?*const _ZbrInitFrame };
pub var _zbr_init_head: ?*const _ZbrInitFrame = null;
fn _zbr_init_print_from(f: *const _ZbrInitFrame, name: []const u8) void {
    if (!std.mem.eql(u8, f.name, name)) {
        if (f.prev) |p| _zbr_init_print_from(p, name);
    }
    std.debug.print("{s} -> ", .{f.name});
}
/// `shared` is false when each module carries its own runtime copy (--no-runtime-module):
/// then this list holds only this module's frames, and printing it would present a
/// fragment as the whole chain (it read `lib.y -> lib.y` for an x/y cycle).
pub fn _zbr_init_cycle(name: []const u8, shared: bool) noreturn {
    var found = false;
    var f = _zbr_init_head;
    while (f) |fr| : (f = fr.prev) {
        if (std.mem.eql(u8, fr.name, name)) found = true;
    }
    if (shared and found) {
        std.debug.print("error: module initialisation cycle: ", .{});
        _zbr_init_print_from(_zbr_init_head.?, name);
        std.debug.print("{s}\n", .{name});
    } else {
        std.debug.print("error: module initialisation cycle reaching {s}\n", .{name});
        std.debug.print("  (the chain is not available: each module of this program has its own runtime copy, --no-runtime-module)\n", .{});
    }
    std.debug.print("  each initialiser needs the value of the next, so none of them can run first.\n", .{});
    std.debug.print("  fix: give one of these variables a value that does not read the others.\n", .{});
    _zbr_exit(1);
}
pub fn _profile_end() void {
    const start_ns = _profile_time_stack.pop() orelse return;
    const elapsed_ns = std.Io.Timestamp.now(_io, .awake).nanoseconds - start_ns;
    var key_buf: std.ArrayList(u8) = .empty;
    defer key_buf.deinit(std.heap.page_allocator);
    for (_profile_name_stack.items, 0..) |n, i| {
        if (i > 0) key_buf.append(std.heap.page_allocator, ';') catch @panic("OOM");
        key_buf.appendSlice(std.heap.page_allocator, n) catch @panic("OOM");
    }
    _ = _profile_name_stack.pop();
    if (_profile_entries.getPtr(key_buf.items)) |e| {
        e.total_ns += elapsed_ns;
        e.call_count += 1;
    } else {
        const owned_key = std.heap.page_allocator.dupe(u8, key_buf.items) catch @panic("OOM");
        _profile_entries.put(owned_key, .{ .total_ns = elapsed_ns, .call_count = 1 }) catch @panic("OOM");
    }
}
pub fn _profile_report() void {
    const _ProfEntry = struct { key: []const u8, total_ns: i128, calls: u64 };
    var list: std.ArrayList(_ProfEntry) = .empty;
    defer list.deinit(std.heap.page_allocator);
    var it = _profile_entries.iterator();
    while (it.next()) |e| {
        list.append(std.heap.page_allocator, .{ .key = e.key_ptr.*, .total_ns = e.value_ptr.total_ns, .calls = e.value_ptr.call_count }) catch @panic("OOM");
    }
    const _Cmp = struct {
        fn lt(_: void, a: _ProfEntry, b: _ProfEntry) bool { return a.total_ns > b.total_ns; }
    };
    std.mem.sort(_ProfEntry, list.items, {}, _Cmp.lt);
    const _stdout = _zbr_stdout();
    _stdout.writeStreamingAll(_io, "── Profile report ───────────────────────────────────────────────\n") catch {};
    for (list.items) |e| {
        const ms = @as(f64, @floatFromInt(e.total_ns)) / 1_000_000.0;
        const _s = std.fmt.allocPrint(std.heap.page_allocator, "  {s:<40}  {:>8}  {d:.3} ms\n", .{ e.key, e.calls, ms }) catch continue;
        defer std.heap.page_allocator.free(_s);
        _stdout.writeStreamingAll(_io, _s) catch {};
    }
}
pub fn _profile_dump_folded() void {
    const _stdout = _zbr_stdout();
    var it = _profile_entries.iterator();
    while (it.next()) |e| {
        const us: i64 = @intCast(@divFloor(e.value_ptr.total_ns, 1000));
        const _s = std.fmt.allocPrint(std.heap.page_allocator, "{s} {d}\n", .{ e.key_ptr.*, us }) catch continue;
        defer std.heap.page_allocator.free(_s);
        _stdout.writeStreamingAll(_io, _s) catch {};
    }
}
pub fn _profile_reset() void {
    _profile_entries.clearRetainingCapacity();
    _profile_name_stack.clearRetainingCapacity();
    _profile_time_stack.clearRetainingCapacity();
}
// ── Base64 stdlib ─────────────────────────────────────────────────────────────
pub fn _base64_encode(s: []const u8) []const u8 {
    const enc = std.base64.standard.Encoder;
    const out = _allocator.alloc(u8, enc.calcSize(s.len)) catch @panic("OOM");
    return enc.encode(out, s);
}
pub fn _base64_decode(s: []const u8) ?[]const u8 {
    const dec = std.base64.standard.Decoder;
    const out_len = dec.calcSizeForSlice(s) catch return null;
    const out = _allocator.alloc(u8, out_len) catch @panic("OOM");
    dec.decode(out, s) catch return null;
    return out;
}
pub fn _base64_encode_url(s: []const u8) []const u8 {
    const enc = std.base64.url_safe_no_pad.Encoder;
    const out = _allocator.alloc(u8, enc.calcSize(s.len)) catch @panic("OOM");
    return enc.encode(out, s);
}
pub fn _base64_decode_url(s: []const u8) ?[]const u8 {
    const dec = std.base64.url_safe_no_pad.Decoder;
    const out_len = dec.calcSizeForSlice(s) catch return null;
    const out = _allocator.alloc(u8, out_len) catch @panic("OOM");
    dec.decode(out, s) catch return null;
    return out;
}
// ── Hash fast (non-crypto) hashes ────────────────────────────────────────────
pub fn _hash_crc32(s: []const u8) i64 {
    return @as(i64, @intCast(std.hash.Crc32.hash(s)));
}
pub fn _hash_fnv64(s: []const u8) i64 {
    return @as(i64, @bitCast(std.hash.Fnv1a_64.hash(s)));
}
pub fn _hash_xxhash64(s: []const u8) i64 {
    return @as(i64, @bitCast(std.hash.XxHash64.hash(0, s)));
}
// BUG-773: `x.hash()` on an integer or bool -- FNV-1a 64 (`Hash.fnv64`) of the value as the
// eight little-endian bytes of its two's-complement i64 (a bool is 0 / 1), so equal values
// hash alike at every width. `s.hash()` on a str is `_hash_fnv64(s)` itself, and a char hashes
// as the one-character string it stands for (`_zbr_hash_char`, Sean 2026-11-17), so
// `'a'.hash() == "a".hash()`. None of these is the hash a HashMap uses internally.
pub fn _zbr_hash_char(c: u21) i64 {
    var buf: [4]u8 = undefined;
    return _hash_fnv64(_zbr_char_text(c, &buf));
}
pub fn _zbr_hash_int(v: anytype) i64 {
    const T = @TypeOf(v);
    const w: i64 = if (T == bool)
        @intFromBool(v)
    else if (T == comptime_int)
        v
    else if (@typeInfo(T).int.bits <= 64)
        @truncate(@as(i128, v))
    else
        @bitCast(@as(u64, @truncate(@as(u128, @bitCast(v)))));
    const bytes = std.mem.toBytes(std.mem.nativeToLittle(i64, w));
    return _hash_fnv64(&bytes);
}
pub fn _hash_hmac512(key: []const u8, data: []const u8) []const u8 {
    var out: [std.crypto.auth.hmac.sha2.HmacSha512.mac_length]u8 = undefined;
    std.crypto.auth.hmac.sha2.HmacSha512.create(&out, data, key);
    return _hex_encode(&out);
}
// ── Random extended ───────────────────────────────────────────────────────────
pub fn _random_gaussian(mean: f64, stddev: f64) f64 {
    const _gu1 = _rng().float(f64);
    const _gu2 = _rng().float(f64);
    const _gz = @sqrt(-2.0 * @log(_gu1)) * @cos(2.0 * std.math.pi * _gu2);
    return mean + stddev * _gz;
}
pub fn _random_weighted(items: anytype, weights: anytype) []const u8 {
    if (items.items.len == 0) return "";
    var total: f64 = 0.0;
    for (weights.items) |w| total += w;
    var r = _rng().float(f64) * total;
    for (items.items, 0..) |item, i| {
        r -= if (i < weights.items.len) weights.items[i] else 0.0;
        if (r <= 0.0) return item;
    }
    return items.items[items.items.len - 1];
}
// ── File extended ─────────────────────────────────────────────────────────────
/// BUG-387: `s.lines()` and `File.readLines`. Splits on '\n', drops a trailing '\r'
/// from each line (Windows text), keeps interior blank lines, and does NOT yield the
/// empty segment after a final newline -- so `"a\nb\n".lines()` is two lines and
/// `"".lines()` is none (Python's splitlines). Same `next()` shape as SplitIterator.
pub const _ZbrLines = struct {
    rest: []const u8,
    done: bool,
    pub fn next(self: *_ZbrLines) ?[]const u8 {
        if (self.done) return null;
        if (self.rest.len == 0) { self.done = true; return null; }
        var line: []const u8 = undefined;
        if (std.mem.indexOfScalar(u8, self.rest, '\n')) |i| {
            line = self.rest[0..i];
            self.rest = self.rest[i + 1 ..];
        } else {
            line = self.rest;
            self.rest = self.rest[self.rest.len..];
            self.done = true;
        }
        if (line.len > 0 and line[line.len - 1] == '\r') line = line[0 .. line.len - 1];
        return line;
    }
};
pub fn _zbr_lines(s: []const u8) _ZbrLines {
    return .{ .rest = s, .done = false };
}
/// GH-118: `s.split(sep)`. A non-empty `sep` splits as std.mem.splitSequence does (every
/// piece, the empty ones included: `"a,,b"` is three, `""` is one empty piece). An EMPTY
/// `sep` is one piece per UTF-8 character, as Go's strings.Split and V's split do: `"ab"`
/// is two, `""` is none. splitSequence asserts a non-empty delimiter, so `split("")`
/// reached `unreachable` (undefined behaviour under --release). A byte that does not begin
/// a valid sequence is a piece of one byte, never an error. Same `next()` shape as
/// SplitIterator, which every split site calls and nothing else.
pub const _ZbrSplit = struct {
    buf: []const u8,
    sep: []const u8,
    at: ?usize,
    pub fn next(self: *_ZbrSplit) ?[]const u8 {
        const start = self.at orelse return null;
        if (self.sep.len == 0) {
            if (start >= self.buf.len) {
                self.at = null;
                return null;
            }
            const n = std.unicode.utf8ByteSequenceLength(self.buf[start]) catch 1;
            const end = @min(start + n, self.buf.len);
            self.at = end;
            return self.buf[start..end];
        }
        if (std.mem.indexOfPos(u8, self.buf, start, self.sep)) |i| {
            self.at = i + self.sep.len;
            return self.buf[start..i];
        }
        self.at = null;
        return self.buf[start..];
    }
};
pub fn _zbr_split(s: []const u8, sep: []const u8) _ZbrSplit {
    return .{ .buf = s, .sep = sep, .at = 0 };
}
// ── _zbr_show: the text a value prints as (2026-09-10) ──────────────────────────
// `print(xs)` / `"${xs}"` on a List, HashMap, Set, enum or optional used to fall to
// Zig's `{any}`, which prints the CONTAINER'S INTERNALS (`.{ .items = { 1, 2 },
// .capacity = 17 }`, a HashMap's allocator vtable, `.green` for an enum). This is
// what a newcomer's first `print(list)` produced. Python-shaped instead:
// `[1, 2]`, `{a: 1, b: 2}`, `{1, 2}`, `green`, `nil`; strings inside a container
// are quoted so `["a", "b"]` and `[a, b]` are not the same thing. Anything this does
// not know keeps the `{any}` rendering, so it can never be worse than before.
// BUG-423: `xs.join(",")` on a List of anything -- strings are joined as they are; every
// other element renders the way `print` shows it (`[1, 2].join("-")` is "1-2").
pub fn _zbr_list_join(sep: []const u8, items: anytype) []const u8 {
    const E = std.meta.Child(@TypeOf(items));
    if (comptime E == []const u8) return std.mem.join(_allocator, sep, items) catch @panic("OOM");
    var out: std.ArrayList(u8) = .empty;
    for (items, 0..) |it, i| {
        if (i > 0) out.appendSlice(_allocator, sep) catch @panic("OOM");
        out.appendSlice(_allocator, _zbr_show(it)) catch @panic("OOM");
    }
    return out.items;
}
fn _zbr_show_float(sb: *std.ArrayList(u8), x: anytype) error{OutOfMemory}!void {
    try _zbr_show_fmt(sb, "{d}", .{x});
    if (std.math.isFinite(x) and @floor(x) == x) try sb.appendSlice(_allocator, ".0");
}

// ── _zbr_ffmt: a float formatted to a precision (2026-10-26) ────────────────────────────
// `${x:.2f}` / `${x:.2}` / `${x:.2e}` round the EXACT BINARY VALUE, ties to even -- Python's
// digits and the UCRT's printf (the legacy msvcrt rounds exact halves away). So 2.675 (stored
// as 2.67499999...) prints 2.67, 0.125 prints 0.12, 2.5 at .0f prints 2. Zig's own `{d:.2}`
// rounds the SHORTEST decimal half away from zero (2.68, 0.13, 3): it rounds a number that
// was already rounded, and the printed digits then claim a value the float does not hold.
// Decided jointly (Opus + Fable) under Sean's standing rule; QUICKSTART "Format specifiers".
//
// No heap: the value is m * 2^e, the integer part and the fraction numerator F (over 2^k)
// live in fixed limb arrays, and fraction digits come from F*10 one at a time. A double's
// expansion is finite (at most 1074 fraction digits), so once F is zero every later digit is
// 0 and nothing rounds. Width, fill and alignment are applied here, with Zig's defaults
// (right-aligned, the same padding split), because `{f}` hands the writer to us unpadded.
const _ZbrFfmtBig = struct {
    limbs: [40]u32 = @splat(0),
    len: usize = 0,
    fn fromU64(v: u64) _ZbrFfmtBig {
        var b: _ZbrFfmtBig = .{};
        b.limbs[0] = @truncate(v);
        b.limbs[1] = @truncate(v >> 32);
        b.len = 2;
        b.norm();
        return b;
    }
    fn norm(b: *_ZbrFfmtBig) void {
        while (b.len > 0 and b.limbs[b.len - 1] == 0) b.len -= 1;
    }
    fn isZero(b: *const _ZbrFfmtBig) bool {
        return b.len == 0;
    }
    fn bit(b: *const _ZbrFfmtBig, i: usize) bool {
        const li = i / 32;
        if (li >= b.len) return false;
        return (b.limbs[li] >> @intCast(i % 32)) & 1 == 1;
    }
    fn shl(b: *_ZbrFfmtBig, n: usize) void {
        if (b.len == 0) return;
        const ls = n / 32;
        const bs: u5 = @intCast(n % 32);
        var i: usize = b.len + ls + 1;
        while (i > 0) {
            i -= 1;
            var v: u32 = 0;
            if (i >= ls) {
                const src = i - ls;
                if (src < b.len) v = if (bs == 0) b.limbs[src] else b.limbs[src] << bs;
                if (bs != 0 and src >= 1 and src - 1 < b.len) v |= b.limbs[src - 1] >> @intCast(32 - @as(u6, bs));
            }
            b.limbs[i] = v;
        }
        b.len = b.len + ls + 1;
        b.norm();
    }
    fn mulSmall(b: *_ZbrFfmtBig, m: u32) void {
        var carry: u64 = 0;
        for (b.limbs[0..b.len]) |*l| {
            const t = @as(u64, l.*) * m + carry;
            l.* = @truncate(t);
            carry = t >> 32;
        }
        if (carry != 0) {
            b.limbs[b.len] = @truncate(carry);
            b.len += 1;
        }
    }
    fn divSmall(b: *_ZbrFfmtBig, d: u32) u32 {
        var rem: u64 = 0;
        var i: usize = b.len;
        while (i > 0) {
            i -= 1;
            const cur = (rem << 32) | b.limbs[i];
            b.limbs[i] = @intCast(cur / d);
            rem = cur % d;
        }
        b.norm();
        return @intCast(rem);
    }
    // F*10, then the digit is the bits at and above k, and F keeps the bits below k.
    fn nextDigit(b: *_ZbrFfmtBig, k: usize) u8 {
        b.mulSmall(10);
        var d: u8 = 0;
        var j: usize = 0;
        while (j < 4) : (j += 1) {
            if (b.bit(k + j)) d |= @as(u8, 1) << @intCast(j);
        }
        const li = k / 32;
        if (li < b.len) {
            const off: u5 = @intCast(k % 32);
            b.limbs[li] &= if (off == 0) 0 else (@as(u32, 1) << off) - 1;
            for (b.limbs[li + 1 .. b.len]) |*l| l.* = 0;
            b.len = li + 1;
            b.norm();
        }
        return d;
    }
    // Compare F / 2^k against one half: -1 below, 0 exactly, 1 above.
    fn cmpHalf(b: *const _ZbrFfmtBig, k: usize) i8 {
        if (k == 0 or !b.bit(k - 1)) return -1;
        var i: usize = 0;
        while (i < k - 1) : (i += 1) {
            if (b.bit(i)) return 1;
        }
        return 0;
    }
};

pub const _ZbrFfmt = struct {
    x: f64,
    prec: usize,
    emode: bool,
    fill: []const u8,
    alignc: u8,
    width: usize,

    pub fn format(self: _ZbrFfmt, w: *std.Io.Writer) std.Io.Writer.Error!void {
        var head: [1800]u8 = undefined; // sign + kept digits + point: at most 1 + 309 + 1 + 1074
        var hl: usize = 0;
        var zeros: usize = 0; // digits past the exact expansion: all 0, written after head
        var suffix: [8]u8 = undefined;
        var sl: usize = 0;
        const x = self.x;
        const neg = std.math.signbit(x);
        if (std.math.isNan(x) or std.math.isInf(x)) {
            if (neg) {
                head[0] = '-';
                hl = 1;
            }
            const word = if (std.math.isNan(x)) "nan" else "inf";
            @memcpy(head[hl .. hl + 3], word);
            hl += 3;
            return _pad(self, w, head[0..hl], 0, "");
        }
        if (neg) {
            head[0] = '-';
            hl = 1;
        }
        // x = m * 2^e
        const bits: u64 = @bitCast(x);
        const be: i32 = @intCast((bits >> 52) & 0x7ff);
        const frac: u64 = bits & ((@as(u64, 1) << 52) - 1);
        const m: u64 = if (be == 0) frac else frac | (@as(u64, 1) << 52);
        const e: i32 = if (be == 0) -1074 else be - 1075;
        var ip: _ZbrFfmtBig = undefined;
        var f: _ZbrFfmtBig = .{};
        var k: usize = 0;
        if (m == 0) {
            ip = .{};
        } else if (e >= 0) {
            ip = _ZbrFfmtBig.fromU64(m);
            ip.shl(@intCast(e));
        } else {
            k = @intCast(-e);
            ip = _ZbrFfmtBig.fromU64(if (k < 64) m >> @intCast(k) else 0);
            f = _ZbrFfmtBig.fromU64(if (k < 64) m & ((@as(u64, 1) << @intCast(k)) - 1) else m);
        }
        // the integer part's decimal digits
        var idig: [320]u8 = undefined;
        var il: usize = 0;
        if (ip.isZero()) {
            idig[0] = '0';
            il = 1;
        } else {
            var chunks: [40]u32 = undefined;
            var nc: usize = 0;
            while (!ip.isZero()) {
                chunks[nc] = ip.divSmall(1_000_000_000);
                nc += 1;
            }
            var ci: usize = nc;
            while (ci > 0) {
                ci -= 1;
                var tmp9: [9]u8 = undefined;
                var v = chunks[ci];
                var t: usize = 9;
                while (t > 0) {
                    t -= 1;
                    tmp9[t] = @intCast('0' + v % 10);
                    v /= 10;
                }
                if (ci == nc - 1) {
                    var s: usize = 0;
                    while (s < 8 and tmp9[s] == '0') s += 1;
                    @memcpy(idig[il .. il + 9 - s], tmp9[s..9]);
                    il += 9 - s;
                } else {
                    @memcpy(idig[il .. il + 9], tmp9[0..9]);
                    il += 9;
                }
            }
        }
        const int_is_zero = il == 1 and idig[0] == '0';
        // kept digits go into `dig`; `tail` is the rounding verdict for what follows them
        var dig: [1500]u8 = undefined;
        var dl: usize = 0;
        var tail: i8 = -1;
        var exp10: i32 = 0;
        if (!self.emode) {
            @memcpy(dig[0..il], idig[0..il]);
            dl = il;
            var i: usize = 0;
            while (i < self.prec) : (i += 1) {
                if (f.isZero()) {
                    zeros = self.prec - i;
                    break;
                }
                dig[dl] = '0' + f.nextDigit(k);
                dl += 1;
            }
            if (zeros == 0) tail = f.cmpHalf(k);
        } else {
            const need = self.prec + 1;
            if (m == 0) {
                dig[0] = '0';
                dl = 1;
                zeros = self.prec;
            } else if (!int_is_zero) {
                exp10 = @intCast(il - 1);
                if (need <= il) {
                    @memcpy(dig[0..need], idig[0..need]);
                    dl = need;
                    const rest = idig[need..il];
                    if (rest.len == 0) {
                        tail = f.cmpHalf(k);
                    } else if (rest[0] > '5') {
                        tail = 1;
                    } else if (rest[0] < '5') {
                        tail = -1;
                    } else {
                        tail = 0;
                        for (rest[1..]) |c| {
                            if (c != '0') tail = 1;
                        }
                        if (!f.isZero()) tail = 1;
                    }
                } else {
                    @memcpy(dig[0..il], idig[0..il]);
                    dl = il;
                    while (dl < need) {
                        if (f.isZero()) {
                            zeros = need - dl;
                            break;
                        }
                        dig[dl] = '0' + f.nextDigit(k);
                        dl += 1;
                    }
                    if (zeros == 0) tail = f.cmpHalf(k);
                }
            } else {
                var z: i32 = 0;
                var d0 = f.nextDigit(k);
                while (d0 == 0) {
                    z += 1;
                    d0 = f.nextDigit(k);
                }
                exp10 = -(z + 1);
                dig[0] = '0' + d0;
                dl = 1;
                while (dl < need) {
                    if (f.isZero()) {
                        zeros = need - dl;
                        break;
                    }
                    dig[dl] = '0' + f.nextDigit(k);
                    dl += 1;
                }
                if (zeros == 0) tail = f.cmpHalf(k);
            }
        }
        // round: above half up; exactly half to even
        if (tail > 0 or (tail == 0 and (dig[dl - 1] - '0') % 2 == 1)) {
            var j: usize = dl;
            var carry = true;
            while (carry and j > 0) {
                j -= 1;
                if (dig[j] == '9') {
                    dig[j] = '0';
                } else {
                    dig[j] += 1;
                    carry = false;
                }
            }
            if (carry) {
                if (self.emode) {
                    // 9.99 -> 10.0: one more power of ten, the same number of digits
                    dig[0] = '1';
                    exp10 += 1;
                } else {
                    std.mem.copyBackwards(u8, dig[1 .. dl + 1], dig[0..dl]);
                    dig[0] = '1';
                    dl += 1;
                    il += 1;
                }
            }
        }
        // assemble
        if (!self.emode) {
            @memcpy(head[hl .. hl + il], dig[0..il]);
            hl += il;
            if (self.prec > 0) {
                head[hl] = '.';
                hl += 1;
                @memcpy(head[hl .. hl + (dl - il)], dig[il..dl]);
                hl += dl - il;
            }
        } else {
            head[hl] = dig[0];
            hl += 1;
            if (self.prec > 0) {
                head[hl] = '.';
                hl += 1;
                @memcpy(head[hl .. hl + (dl - 1)], dig[1..dl]);
                hl += dl - 1;
            }
            suffix[0] = 'e';
            // |exp10| <= 324, so at most 4 characters with the sign; 7 are free
            const es = std.fmt.bufPrint(suffix[1..], "{d}", .{exp10}) catch suffix[1..1];
            sl = 1 + es.len;
        }
        return _pad(self, w, head[0..hl], zeros, suffix[0..sl]);
    }

    fn _pad(self: _ZbrFfmt, w: *std.Io.Writer, head: []const u8, zeros: usize, suffix: []const u8) std.Io.Writer.Error!void {
        const total = head.len + zeros + suffix.len;
        const pad = if (self.width > total) self.width - total else 0;
        if (self.alignc == '=') {
            // the `0` flag (BUG-631): the sign first, the fill between it and the digits
            var body = head;
            if (body.len > 0 and (body[0] == '-' or body[0] == '+')) {
                try w.writeByte(body[0]);
                body = body[1..];
            }
            try w.splatBytesAll(self.fill, pad);
            try w.writeAll(body);
            try w.splatByteAll('0', zeros);
            return w.writeAll(suffix);
        }
        const left = switch (self.alignc) {
            '<' => 0,
            '^' => pad / 2,
            else => pad,
        };
        try w.splatBytesAll(self.fill, left);
        try w.writeAll(head);
        try w.splatByteAll('0', zeros);
        try w.writeAll(suffix);
        try w.splatBytesAll(self.fill, pad - left);
    }
};

pub fn _zbr_ffmt(x: anytype, prec: usize, emode: bool, fill: []const u8, alignc: u8, width: usize) _ZbrFfmt {
    return .{ .x = @as(f64, x), .prec = prec, .emode = emode, .fill = fill, .alignc = alignc, .width = width };
}

// BUG-631. `${n:04d}` / `${x:06}`: a number zero-padded to a width with the sign FIRST
// (`-005`), as Python and C do. Zig's `{d:0>4}` pads before the whole text (`00-5`), so
// CodeGen's zeroPadArgs routes such a hole here through `{f}`. The digits are Zig's own
// `{d}` -- the same text the hole printed before, only the zeros move. 512 bytes holds any
// i128 and the longest `{d}` of an f64.
pub const _ZbrZpad = struct {
    buf: [512]u8,
    len: usize,
    width: usize,

    pub fn format(self: _ZbrZpad, w: *std.Io.Writer) std.Io.Writer.Error!void {
        var body: []const u8 = self.buf[0..self.len];
        const pad = if (self.width > body.len) self.width - body.len else 0;
        if (body.len > 0 and (body[0] == '-' or body[0] == '+')) {
            try w.writeByte(body[0]);
            body = body[1..];
        }
        try w.splatByteAll('0', pad);
        try w.writeAll(body);
    }
};

pub fn _zbr_zpad(x: anytype, width: usize) _ZbrZpad {
    var r: _ZbrZpad = .{ .buf = undefined, .len = 0, .width = width };
    const s: []const u8 = std.fmt.bufPrint(&r.buf, "{d}", .{x}) catch "";
    r.len = s.len;
    return r;
}

// BUG-725: a signed integer's text for a hole with a width or a sign flag. Zig's `{d:>3}`
// writes `+` for a runtime value >= 0 whenever a width is given; this writes the sign only
// for a negative value or when the spec asked for one (`+` -> "+1", ' ' -> " 1"), and the
// hole pads the result as text.
//
// BUG-760: a float hole with a width or sign and no type char comes here too. Its text is
// the plain hole's (`_zbr_show`, so a whole float keeps its `.0`), with the asked-for sign
// put in front unless the text already has a minus (`-0.0`, `-2.5`).
pub fn _zbr_itext(x: anytype, sign: u8) []const u8 {
    const ti = @typeInfo(@TypeOf(x));
    if (comptime ti == .float or ti == .comptime_float) {
        // a literal is comptime_float; an f32 stays f32 (widening would print its binary noise)
        const xf = if (comptime ti == .comptime_float) @as(f64, x) else x;
        const t = _zbr_show(xf);
        if (sign == '-' or (t.len > 0 and t[0] == '-')) return t;
        return std.fmt.allocPrint(_allocator, "{c}{s}", .{ sign, t }) catch @panic("OOM");
    } else {
        const v: i128 = x;
        const s = if (v < 0 or sign == '-')
            std.fmt.allocPrint(_allocator, "{d}", .{v})
        else
            std.fmt.allocPrint(_allocator, "{c}{d}", .{ sign, v });
        return s catch @panic("OOM");
    }
}

// BUG-760: `${2.0:06}` -- a zero-padded float with no type char pads the plain hole's text,
// so a whole float keeps its `.0` (`0002.0`), as `_zbr_show_float` does for `${x}`.
pub fn _zbr_zpad_shown(x: anytype, width: usize) _ZbrZpad {
    var r = _zbr_zpad(x, width);
    const xf: f64 = x;
    if (std.math.isFinite(xf) and @floor(xf) == xf and r.len + 2 <= r.buf.len) {
        r.buf[r.len] = '.';
        r.buf[r.len + 1] = '0';
        r.len += 2;
    }
    return r;
}

pub fn _zbr_show(x: anytype) []const u8 {
    var sb: std.ArrayList(u8) = .empty;
    // Out of memory is LOUD (Sean, 2026-11-15): a "?" in place of a value reads as the
    // value's text, and the program would carry on printing a lie.
    _zbr_show_into(&sb, x, false) catch @panic("OOM");
    return sb.toOwnedSlice(_allocator) catch @panic("OOM");
}
// GH-161: a StringBuilder shows its text in `print` and `${...}`. Its Zig type is the same
// `*std.ArrayList(u8)` a `List(byte)` has, so _zbr_show cannot tell the two apart and showed
// the bytes (`[120]`); codegen, which knows the checked type, calls this instead.
pub fn _zbr_sb_text(sb: anytype) []const u8 {
    if (comptime @typeInfo(@TypeOf(sb)) == .optional) {
        return if (sb) |v| v.items else "nil";
    }
    return sb.items;
}
fn _zbr_show_type_name(full: []const u8) []const u8 {
    // "z._zbr_ty_Raw" -> "Raw"; "main._zbr_ty_Pt" -> "Pt".
    var t = full;
    if (std.mem.lastIndexOfScalar(u8, t, '.')) |i| t = t[i + 1 ..];
    if (std.mem.startsWith(u8, t, "_zbr_ty_")) t = t["_zbr_ty_".len..];
    return t;
}
fn _zbr_show_fmt(sb: *std.ArrayList(u8), comptime fmt: []const u8, args: anytype) error{OutOfMemory}!void {
    const t = try std.fmt.allocPrint(_allocator, fmt, args);
    try sb.appendSlice(_allocator, t);
}
// BUG-749: the objects on the path being printed (see the pointer arm). Per thread: two
// threads printing at once must not see each other's path.
threadlocal var _zbr_show_path: [256]usize = undefined;
threadlocal var _zbr_show_path_len: usize = 0;
// BUG-749: an EXPLICIT error set. Inferred, a class reaching itself through a field (`next: Leaf?`)
// made each instantiation wait on its own error set -- zig refused the program with "dependency
// loop". Every fallible call here is an allocation.
fn _zbr_show_into(sb: *std.ArrayList(u8), x: anytype, quote_str: bool) error{OutOfMemory}!void {
    const T = @TypeOf(x);
    const info = @typeInfo(T);
    if (comptime _zbr_is_u8_like(T)) {
        if (quote_str) try sb.append(_allocator, '"');
        try sb.appendSlice(_allocator, @as([]const u8, x));
        if (quote_str) try sb.append(_allocator, '"');
        return;
    }
    // A Zebra `char` is the only u21 a program has (its integer widths are 8..128 by powers of
    // two): its text, single-quoted inside a container -- `['a', 'é']`, not `[97, 233]`
    // (BUG-723, once `s.chars()` became a value). An escape char shows the byte it holds.
    if (comptime T == u21) {
        var buf: [4]u8 = undefined;
        if (quote_str) try sb.append(_allocator, '\'');
        try sb.appendSlice(_allocator, _zbr_char_text(x, &buf));
        if (quote_str) try sb.append(_allocator, '\'');
        return;
    }
    switch (info) {
        .optional => {
            if (x) |v| try _zbr_show_into(sb, v, quote_str) else try sb.appendSlice(_allocator, "nil");
        },
        .@"enum" => try sb.appendSlice(_allocator, @tagName(x)),
        .bool => try sb.appendSlice(_allocator, if (x) "true" else "false"),
        .int, .comptime_int => try _zbr_show_fmt(sb, "{d}", .{x}),
        // A whole float prints WITH `.0` (Sean, 2026-09-27): a value whose type is float
        // must not print like an int. Non-whole values keep `{d}`'s shortest round-trip
        // form; nan/inf are left alone. A comptime_float (a folded `1.0 / 3.0`) is
        // taken as f64 first, or `{d}` prints its exact 34-digit expansion (BUG-414);
        // an f32 stays f32, since widening shows its binary error (`0.1` -> 0.100000001...).
        .float => try _zbr_show_float(sb, x),
        .comptime_float => try _zbr_show_float(sb, @as(f64, x)),
        .pointer => |p| {
            if (p.size == .one) {
                const C = p.child;
                if (@typeInfo(C) == .@"struct" and @hasDecl(C, "toString")) {
                    try sb.appendSlice(_allocator, x.toString());
                } else if (@typeInfo(C) == .@"struct") {
                    // BUG-749: a class reached again on the path being printed (`a.next = b;
                    // b.next = a`) is written `Name{...}` -- following it recursed until the
                    // stack overflowed. Only the current PATH counts, so an object shared by
                    // two fields (a diamond, not a cycle) prints in full both times. Past
                    // the stack's depth the value is cut the same way, never left unprinted.
                    const addr = @intFromPtr(x);
                    var seen = _zbr_show_path_len >= _zbr_show_path.len;
                    for (_zbr_show_path[0..@min(_zbr_show_path_len, _zbr_show_path.len)]) |a| {
                        if (a == addr) seen = true;
                    }
                    if (seen) {
                        try sb.appendSlice(_allocator, _zbr_show_type_name(@typeName(C)));
                        try sb.appendSlice(_allocator, "{...}");
                    } else {
                        _zbr_show_path[_zbr_show_path_len] = addr;
                        _zbr_show_path_len += 1;
                        defer _zbr_show_path_len -= 1;
                        try _zbr_show_into(sb, x.*, quote_str);
                    }
                } else {
                    try _zbr_show_fmt(sb, "{any}", .{x});
                }
            } else if (p.size == .slice) {
                try sb.append(_allocator, '[');
                for (x, 0..) |e, i| {
                    if (i > 0) try sb.appendSlice(_allocator, ", ");
                    try _zbr_show_into(sb, e, true);
                }
                try sb.append(_allocator, ']');
            } else {
                try _zbr_show_fmt(sb, "{any}", .{x});
            }
        },
        .@"union" => |u| {
            // A Zebra union: `square(2)`, or `dot` for a payload-less variant.
            if (u.tag_type) |_| {
                try sb.appendSlice(_allocator, @tagName(x));
                switch (x) {
                    inline else => |payload| {
                        if (@TypeOf(payload) != void) {
                            try sb.append(_allocator, '(');
                            try _zbr_show_into(sb, payload, true);
                            try sb.append(_allocator, ')');
                        }
                    },
                }
            } else {
                try _zbr_show_fmt(sb, "{any}", .{x});
            }
        },
        .@"struct" => |st| {
            if (st.is_tuple) {
                // A Zebra tuple: `(1, "a")`.
                try sb.append(_allocator, '(');
                inline for (x, 0..) |e, i| {
                    if (i > 0) try sb.appendSlice(_allocator, ", ");
                    try _zbr_show_into(sb, e, true);
                }
                try sb.append(_allocator, ')');
            } else if (@hasField(T, "items") and @hasField(T, "capacity")) {
                // std.ArrayList
                try sb.append(_allocator, '[');
                for (x.items, 0..) |e, i| {
                    if (i > 0) try sb.appendSlice(_allocator, ", ");
                    try _zbr_show_into(sb, e, true);
                }
                try sb.append(_allocator, ']');
            } else if (@hasDecl(T, "KV") and @hasDecl(T, "iterator")) {
                // std.HashMap / StringHashMap (a Set is a map to void)
                try sb.append(_allocator, '{');
                var it = x.iterator();
                var i: usize = 0;
                while (it.next()) |kv| : (i += 1) {
                    if (i > 0) try sb.appendSlice(_allocator, ", ");
                    try _zbr_show_into(sb, kv.key_ptr.*, false);
                    if (@TypeOf(kv.value_ptr.*) != void) {
                        try sb.appendSlice(_allocator, ": ");
                        try _zbr_show_into(sb, kv.value_ptr.*, true);
                    }
                }
                try sb.append(_allocator, '}');
            } else if (@hasDecl(T, "toString")) {
                try sb.appendSlice(_allocator, x.toString());
            } else {
                // A Zebra class or struct without toString(): `Raw{y: 1}` -- the type
                // name without the reserved prefix, the user's fields, not the
                // runtime's (`_type_tag`, vtables) which start with `_`.
                try sb.appendSlice(_allocator, _zbr_show_type_name(@typeName(T)));
                try sb.append(_allocator, '{');
                comptime var shown: usize = 0;
                inline for (comptime _zbr_field_names(T)) |f_name| {
                    if (comptime f_name.len > 0 and f_name[0] != '_') {
                        if (shown > 0) try sb.appendSlice(_allocator, ", ");
                        try sb.appendSlice(_allocator, f_name);
                        try sb.appendSlice(_allocator, ": ");
                        try _zbr_show_into(sb, @field(x, f_name), true);
                        shown += 1;
                    }
                }
                try sb.append(_allocator, '}');
            }
        },
        // GH-161: a fixed array shows like a list -- an HttpResponse's headers are
        // `[2][]const u8` pairs, and `{any}` printed each name and value as its bytes.
        .array => {
            try sb.append(_allocator, '[');
            for (x, 0..) |e, i| {
                if (i > 0) try sb.appendSlice(_allocator, ", ");
                try _zbr_show_into(sb, e, true);
            }
            try sb.append(_allocator, ']');
        },
        else => try _zbr_show_fmt(sb, "{any}", .{x}),
    }
}
pub fn _file_write_lines(path: []const u8, lines: anytype) void {
    var content = std.ArrayList(u8).empty;
    defer content.deinit(_allocator);
    for (lines.items) |line| {
        content.appendSlice(_allocator, line) catch return;
        content.append(_allocator, '\n') catch return;
    }
    const _f = std.Io.Dir.cwd().createFile(_io, path, .{}) catch return;
    defer _f.close(_io);
    _f.writeStreamingAll(_io, content.items) catch {};
}
// ── sys extended ──────────────────────────────────────────────────────────────
// Process environment, handed in by main() from std.process.Init (Zig 0.16 has no
// global getenv on POSIX). `.empty` until main runs; `_sys_getenv` tolerates that.
pub var _environ: std.process.Environ = .empty;
// setenv on POSIX without libc cannot touch the real environment block, so writes
// are kept here and consulted first by `_sys_getenv` — same observable semantics
// on every platform (set, then get, sees the value).
var _env_overrides: std.StringHashMapUnmanaged([]const u8) = .empty;
// BUG-468: keep Zig's crash handler in every build mode. `--release` is ReleaseFast, which
// turns it off, so a shipped binary that overflowed its stack (or hit a segfault) died
// SILENTLY -- no message, a raw OS status -- while the Debug build of the same program said
// "Stack overflow". Measured 2026-09-27 on a CPU-bound interpreter, ReleaseFast, 20
// interleaved runs: minimum +1.0% (medians swing +-6% on noise alone), process startup
// unchanged, +2 KB of binary. The handler is registered once at startup and runs only on
// a crash, so there is no per-instruction cost to find. The inline shape reads this from
// the root file directly; the module shape re-exports it from the root (CodeGen).
pub const std_options: std.Options = .{ .enable_segfault_handler = true };

// Zebra's panic handler for emitted programs (root decl `pub const panic` is emitted
// by codegen). Prints the same one-line header Zig prints ("thread N panic: msg") and
// exits 1 — WITHOUT the Zig stack trace, whose frames point at the emitted .zig and
// std/start.zig rather than at the user's program. Windows never printed the trace;
// Linux/macOS did (test/bug259_runtime_exit_code_test.zbr caught it), so this makes the
// platforms agree. ZEBRA_PANIC_TRACE=1 restores the full Zig trace for compiler work.
// The handler must not allocate through `_allocator`: under --census that is the counting
// wrapper, and a panic raised while the census holds its lock (an accounting underflow) re-entered
// the lock through `_sys_getenv`'s Windows allocation and hung with nothing printed (BUG-676).
pub fn _zebra_panic(msg: []const u8, first_trace_addr: ?usize) noreturn {
    const want_trace = if (comptime builtin.target.os.tag == .windows) blk: {
        const environ: std.process.Environ = .{ .block = .global };
        break :blk (environ.getAlloc(std.heap.page_allocator, "ZEBRA_PANIC_TRACE") catch null) != null;
    } else _sys_getenv("ZEBRA_PANIC_TRACE") != null; // POSIX: no allocation
    if (want_trace) std.debug.defaultPanic(msg, first_trace_addr);
    std.debug.print("thread {d} panic: {s}\n", .{ std.Thread.getCurrentId(), msg });
    std.process.exit(1);
}
pub fn _sys_setenv(key: []const u8, val: []const u8) void {
    if (comptime builtin.target.os.tag == .windows) {
        const key_w = std.unicode.utf8ToUtf16LeAllocZ(_allocator, key) catch return;
        defer _allocator.free(key_w);
        const val_w = std.unicode.utf8ToUtf16LeAllocZ(_allocator, val) catch return;
        defer _allocator.free(val_w);
        const _k32 = struct {
            // 0.16 dropped SetEnvironmentVariableW from std.os.windows.kernel32 — declare it.
            extern "kernel32" fn SetEnvironmentVariableW(name: [*:0]const u16, value: ?[*:0]const u16) callconv(.winapi) std.os.windows.BOOL;
        };
        _ = _k32.SetEnvironmentVariableW(key_w.ptr, val_w.ptr);
    } else {
        const k = _allocator.dupe(u8, key) catch return;
        const v = _allocator.dupe(u8, val) catch return;
        _env_overrides.put(_allocator, k, v) catch {};
        if (comptime builtin.link_libc) {
            const c = struct { extern "c" fn setenv(name: [*:0]const u8, value: [*:0]const u8, overwrite: c_int) c_int; };
            const kz = _allocator.dupeSentinel(u8, key, 0) catch return;
            defer _allocator.free(kz);
            const vz = _allocator.dupeSentinel(u8, val, 0) catch return;
            defer _allocator.free(vz);
            _ = c.setenv(kz.ptr, vz.ptr, 1);
        }
    }
}
pub fn _sys_getenv(key: []const u8) ?[]const u8 {
    if (comptime builtin.target.os.tag == .windows) {
        const environ: std.process.Environ = .{ .block = .global };
        return environ.getAlloc(_allocator, key) catch null;
    } else {
        if (_env_overrides.get(key)) |v| return v;
        return _environ.getPosix(key);
    }
}
pub fn _sys_self_exe() []const u8 {
    return std.process.executablePathAlloc(_io, _allocator) catch "";
}
