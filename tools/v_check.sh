#!/bin/bash
# pins: GH-123 on the V route a def that returns an optional and has a def-level catch builds and answers as the Zig route does: its body's closure returns the runtime's ZOpt[T] (it was typed `!?T`, no V type, refused by V under "nothing refused") (the opt catch row: test/v_opt_catch_test.zbr)
# pins: GH-83 / GH-86 on the V route a SqliteRow keeps each value as SQLite stored it (a TEXT or BLOB read as a number is SQLite's reading, a REAL as a str is print's text, asBool is the numeric value not zero), row.has / row.isNull exist, two columns of one name read the first, and an accessor naming a column the row does not have stops with the Zig route's words -- the gh83 and gh83 traps rows
# pins: GH-110 on the V route require / ensure / invariant are checked with the Zig route's words (they were dropped under "nothing refused"), --turbo strips them, and a clause the route writes no check for is refused (the gh110 rows)
# pins: GH-222 on the V route File.tryDelete answers false for an empty directory and leaves it, and File.delete stops with the Zig route's words (`File.delete failed on '<path>': IsDir`): outside Windows V's os.rm is C's remove(), which took the directory (the refused deletes row's third case, empty_dir)
# pins: GH-219 on the V route a line printed before a stack overflow is in stdout when stdout is a file (on Windows V 0.5.3 left stdout block buffered: its own _IONBF is 2 where the Microsoft runtime's is 4, so its unbuffering call was refused); the runtime asks with the right value itself, and the row says whether the V in use still needs it
# pins: GH-220 on the V route a required read of a JsonValue that fails says the Zig route's words (a key not found with the keys listed, an index out of range, a value that is no object / no array) and a read by the slot's type raises when the value is of another kind, in a declared local, an assignment and a return (it converted without a check: 0 from a string, "1" from a number, 1.0 from true): row gh220_json_required_read
# pins: GH-113 on the V route a sig-typed field without an initializer is emitted with a value (`= nil`): a bare `fn` struct field is noted by V 0.5.3 and refused by later V under -prod (the fn field rows: test/v_fn_field_test.zbr, V's own messages read, a planted bare field as the control)
# pins: GH-79 on the V route Math.abs(x) of an int8 / int16 / int32 has x's type and stops at that type's minimum with the Zig route's words (the gh79 row: test/gh79_abs_narrow_test.zbr whole, test/gh79_abs_int8_min_trap_test.zbr as a trap, the emitted V reaching zabs_narrow); V's math.abs at i8 answered -128 for -128
# pins: GH-85 on the V route a float inside a string prints as Zebra prints it whatever expression it comes from: a SqliteRow's accessors and a str's toFloat have their types in the emitter (untyped, the hole was written into the V string as it stood: 1e+20, 1e-07) -- the gh85 row
# pins: GH-81 on the V route Chan.recvTimeout judges its timeout as the Zig route does (a NaN stops with "Chan.recvTimeout: the timeout is nan", inf / 1e30 s is a wait with no deadline, a negative one a zero wait), a channel whose type is inferred is a channel (`var ch = Chan(int)(2)`), row.asInt reads a REAL by its value and stops past int with f.toInt()'s words (it was the REAL's text: 1.0e+300 read as 1), and a SIMD vector type is refused by name at emit (it was V's `undefined variable: u8x16`) -- the gh81 rows
# pins: GH-80 on the V route a negated suffixed literal at its type's minimum (`-128_i8`) is that minimum, written as one cast; it was the run-time negation of `i8(128)` and stopped with "integer overflow" (the gh80 row: test/gh80_neg_min_literal_test.zbr)
# pins: GH-78 a module-level var named like a C library function (`var trunc = 5`) builds on the V route: V writes a __global into its C under its bare name, and the emitter moves such a name aside (the gh78 row: test/gh78_module_var_c_name_test.zbr, with the name written back bare as its control)
# pins: GH-75 on the V route six runtime traps say the Zig route's words: a str slice and substring out of range, charAt and `s[i]` out of range (charAt refused there until now, `s[i]` V's own text), a float's toInt() out of range and of a NaN, Math.abs of int min (which answered int min and carried on) and appendChar of a value that is no byte (which kept the low eight bits and carried on) (the gh75 row: the eight test/gh75_* fixtures on both routes; the float32 row's nine conversions)
# pins: GH-75 a def named like a C library function (`def trunc`, `sin`, `bind`) builds on the V route: V writes a main-module function into its C under its bare name, and the emitter moves such a name aside (the clib names row: test/v_clib_names_test.zbr, 61 defs)
# pins: GH-130 on the V route `raise "msg", details` carries the details apart (the catch capture is the message alone, `e.details` the rest), a def that raises or propagates without `throws` returns a result, and a main that can fail builds (the raise details row: test/v_raise_details_test.zbr)
# pins: GH-131 on the V route a capture the lambda assigns is the closure's own state between calls: a cell, not V's `[mut x]`, which loses `x = x ^ 1` since V 0.5.3 (the capture state row: test/v_capture_state_test.zbr)
# pins: GH-132 on the V route a local alias of `this` is the same object, never a copy: `var me = this` then a write through `me` reaches the object (the this alias row: test/v_this_alias_test.zbr)
# pins: BUG-832 on the V route a class's own method named like a List method (`at`, `last`) has the class's return type: its result prints as the Zig route prints it, not as V's `&...` (the own methods row: test/v_own_method_names_test.zbr)
# pins: BUG-810 `==` / `!=` on interface values on the V route is the Zig route's rule (BUG-788): the same concrete type, then that type's own rule; two different concrete types unequal; contains() over a List of them, an interface against a class value and an optional interface follow it (the eq_rule row: eq_iface held on both routes, test/bug788_iface_eq_test.zbr compared)
# pins: BUG-829 on the V route a name reached through a module (`lib.solve(n)`, `lib.level`) is the module's own, whatever the root, the enclosing class or a local declares under that name (the module names row: test/v_module_names_test.zbr, and the emitted text names v_module_names_lib_twice)
# pins: BUG-833 on the V route a bare call of a local declared with a lambda calls the local, also when a free function has its name (the module names row prints "local lib")
# pins: BUG-830 `v -prod` accepts what the V route emits: the runtime's printer reads its map with `or {}`, a field default that is the type's zero is left out, and an operand of `+` binds its temporary once (the prod row: `v -prod -check` over the emitted examples and tests, with a planted bare map read as its control)
# pins: BUG-836 on the V route an operand of `+` is evaluated once: a call inside a concatenation runs as often as the source calls it (the render once row: test/v_render_once_test.zbr, make() counted in the emitted main; found by the prod row, whose unused temporaries were its trace)
# pins: BUG-831 Timer on the V route reads the monotonic clock: a short timing is no whole number of milliseconds (the timer row: test/v_timer_resolution_test.zbr)
# pins: BUG-777 `--target v` runs the type check: a program -c refuses is refused there in the compile's words with no .v written, its well-typed twin is written, partial files are merged and a `use` is found by its exact name (the typecheck row)
# pins: BUG-773 x.hash() on a str, an integer, a bool and a char, and Hash.fnv64, answer the Zig route's FNV-1a 64 on the V route, held to values computed outside both; a derived or untyped hash() is refused by name (the hash row)
# pins: BUG-795 a class value into an interface-typed field default (plain or optional, class or struct) or a declared plain interface local is cast to the interface on the V route: the field compiles, the local takes another implementing class, and the cast shares the object (the iface_slot row)
# pins: BUG-797 the V route's nested emitter (a statement-bodied lambda's body, an `else if` condition) shares the outer one's printer helpers, own-toString / field / derived-hash tables and module-variable spellings: a container, a class and a colliding module variable inside print what they print outside (the nested_emit row)
# pins: BUG-796 on the V route a method called on an interface value that is not a name (a call's result, an element, a method's result) goes through a by-value helper: it compiles, shares the object, and keeps a short-circuit and a loop condition in order (the iface_recv row)
# pins: BUG-804 on the V route an expression lambda with no declared return type returns its expression's type, and a lambda's parameters are typed inside its body (one that shadows an outer local is not that local) (the lam_ret row)
# pins: BUG-786 `==` on the V route is the Zig runtime's rule (identity for a class, its `cue equals` when it has one, containers and structs by content, an optional side nil-aware, a union by variant and payload), in `==` / `!=` / `in` / contains / indexOf; `==` on two interface values is refused by name (the eq_rule row)
# pins: BUG-782 part (b): `.equals()` on a @derive(Eq) struct answers the rule field by field on the V route (the eq_rule row's eq_derive program)
# pins: BUG-783 a declared optional local keeps its `?` on the V route whatever its initialiser; module-level and field optionals, a plain local and a nil-initialised optional unchanged (the optlocal row)
# pins: BUG-681 a V walk over a module list or field reassigned mid-walk ends over the old list (sweep_v row)
# pins: BUG-690 `catch nil` / `catch |e| v` / `catch v` over a nilable-and-throws def (examples/v_poc5.zbr, diffed against a fresh Zig run)
# pins: BUG-712 a char on the V route is a codepoint, and chars() yields the Zig route's items (examples/v_poc_utf8.zbr; the fmt_c row's text line)
# pins: BUG-713 `${n:c}` on an int is one byte on the V route, and traps out of 0..255 with the Zig route's words (the fmt_c row)
# pins: BUG-716 a refused SQLite statement is printed and kept on the V route as on the Zig route, where it panicked (the sqlite row)
# pins: BUG-717 busyMs on the V route, placed by name before position (the sqlite row: `Sqlite.open(p, busyMs: 0)` leaves write-ahead on)
# pins: GH-176 FTS5 and RTREE are compiled into the V route's SQLite as into the Zig route's (the bug686 row: test/bug686_sqlite_features_test.zbr on both routes)
# pins: GH-177 SqliteDb.querySegments on the V route refuses by name and answers no rows, as the Zig route does on a SQLite without stored procedures (the querySegments row)
# pins: GH-180 a type alias with a `where`, and one with parameters, is taken on the V route and a local declared with it is tested once, with the Zig route's words (the alias_where row: test/v_alias_check_test.zbr compared, four programs that break a constraint stop alike on both routes)
# pins: BUG-726 Net.resolve on the V route answers what the Zig route answers, and refuses text that is no host name in the same words (the net row)
# pins: BUG-723 a container printed, interpolated or joined on the V route is the Zig route's text, and s.chars() / s.bytes() are values there too (the show row)
# pins: BUG-734 Json.parse answers nil past 256 levels of nesting on the V route as on the Zig route (the show row's jd_fix)
# pins: BUG-743 a container's toString() on the V route is the text print gives, as on the Zig route (the show row's show_more)
# pins: BUG-745 on the V route a struct built with fewer arguments than fields takes each missing field's default, and a class's list or class field keeps its declared default (the show row's show_types and show_fix2)
# pins: BUG-746 a class or struct as text on the V route is the Zig route's (`Name{field: value}`, or its own toString with no `&` before it in a hole), and so is an optional of one (`nil` or the value) (the show row's show_types, show_fix2 and show_opt)
# pins: BUG-749 on the V route a class met again on the path being printed is `Name{...}`, a shared object prints in full, the cut is at 256 levels and the path is each thread's own (the show row's show_fix3 and show_cycle)
# pins: BUG-752 a class, struct or function whose V name is a private function of V's builtin (`class Node` -> new_node, vlang/v#32404) is moved aside, and the emitter's list covers the V in use (the names row)
# pins: BUG-722 on the V route put/append of a JsonValue store a snapshot, an object's members keep the order they were stored in, and a wrong kind or a 257th level stops the program with the Zig route's message (the json row's four test/bug722 fixtures)
# pins: BUG-751 on the V route a JsonValue is a shared handle -- assignment, a parameter and every value read out share, put / append store a snapshot, a replaced key detaches the old node, the 256 levels count from the root -- as on the Zig route (the json row's three test/bug751 fixtures against the Zig run)
# pins: BUG-756 on the V route Json.parse reads an integer exactly, writes a float in plain digits, keeps a number that fits neither type as its text and refuses a duplicate key, as the Zig route does (the json row's json_edges, test/json_edges_test.zbr, 84 lines)
# pins: BUG-748 the V route's net.http checks certificates by default (the certs row: every validate bool in vlib/net/http/http.v and request.v defaults to true)
# pins: on the V route `for k, v in m.entries()` walks the map (the map entries row: test/v_map_entries_test.zbr)
# pins: on the V route `m.entries()` where a value stands is the pairs as a list of their own: counted, sorted by a comparator, read by index, walked, and a snapshot (the map entries row: test/v_map_entries_test.zbr)
# pins: on the V route `for i, x in list`, `for x in set`, and `.len` through a static call or of a set literal build and answer as the Zig route does (the loops and lengths row: test/v_loops_len_test.zbr)
# pins: GH-133 on the V route `x **= e` is the power on a local, a field and an element, and a loop variable, an `as` binding or a local named like a global builds (the shadow and power row: test/v_shadow_pow_test.zbr)
# pins: on the V route string repetition, a covered branch over a module-qualified union, a sibling method named like a class, a bare function name and Math of an int build and answer as the Zig route does (the small forms row: test/v_small_forms_test.zbr)
# pins: GH-136 on the V route a shift past the width or by a negative count answers as the Zig route does, signed, unsigned and sized, binary and assigned (the total shifts row: test/v_shift_total_test.zbr)
# pins: on the V route a comparator with untyped parameters and `if x as _` after `var _ = e` build and answer as the Zig route does (the untyped comparator row: test/v_untyped_cmp_test.zbr)
# pins: on the V route `if a is U.v as x` over an optional union builds and treats nil as no variant (the optional union row: test/v_opt_union_is_test.zbr)
# pins: GH-138 on the V route a for-else runs its else unless the loop broke, an @once def runs once an instance, Atomic add / sub return the old value (the dropped forms row: test/v_dropped_forms_test.zbr)
# pins: GH-138 on the V route a static main in a namespace of the root file is the entry (the namespace main row: test/v_namespace_main_test.zbr)
# pins: GH-142 on the V route a tuple and a union print as the Zig route writes them and xs.reverse() is in place (the tuple / union text row: test/v_show_tuple_union_test.zbr)
# pins: on the V route closeStdin closes the piped child stdin: a child waiting for EOF ends (the close stdin row: test/v_close_stdin_test.zbr)
# pins: on the V route sys.spawn starts a child on the null device for stdin and stdout: its output is not ours, its read ends at once, kill ends it (the spawn row: test/v_sys_spawn_test.zbr)
# pins: on the V route a ThreadPool runs every task once, at most n at once, takes work after a wait and from a task (the thread pool row: test/v_thread_pool_test.zbr)
# pins: on the V route an `extend` of str, int, float, bool or char, of a class (an instance of a generic one too), of a struct, of a List, of a Set or of a HashMap is a free function whose first parameter is the receiver and `x.name(...)` a call of it (a class or a container is the instance itself, a struct a value), found on a char method's result and on a struct read through `^` too; a lambda in an extension method captures the receiver, a local or a parameter of the method as one in a method does (GH-195); an extension of an interface is refused by name with nothing written; an extension call is the program's own code to the evaluation order whatever its name; an extension belongs to the file that declares it; an extension method takes named and default arguments and holds its require and ensure as any def does, a breached clause stopping both routes in the same words (the extend rows: test/v_extend_test.zbr, test/v_extend_mod_test.zbr, test/v_extend_types_test.zbr, test/bug573_extend_every_target_test.zbr, test/gh191_extend_unused_self_test.zbr, test/gh189_extend_named_args_test.zbr, test/gh190_extend_contracts_ok_test.zbr, test/gh192_extend_char_chain_test.zbr, test/gh193_extend_set_map_test.zbr, test/gh195_extend_lambda_capture_test.zbr, test/gh196_extend_print_list_test.zbr, and test/gh190_extend_require_fail_test.zbr and test/gh190_extend_ensure_fail_test.zbr as traps)
# pins: on the V route a class that `adds` a mixin of its own file is that class with the mixin's fields and methods among its members: the mixin's fields are its own (not in the class's printed text, not in Reflect's lists, no key of Json.parseStrict), its methods satisfy an interface and hold their require and ensure, a generic class gets a copy per instance; a class that adds another file's mixin is refused by name with nothing written (the mixin rows: test/v_mixin_test.zbr, test/bug089_mixin_method_test.zbr, test/bug595_mixin_fields_test.zbr, test/bug598_generic_mixin_test.zbr, test/bug679_mixin_cue_init_test.zbr, test/bug921_mixin_bare_call_test.zbr)
# pins: on the V route `mod.Name(...)`, a constructor called through its module's name, makes a value of the class or struct: a local initialised so prints, interpolates and compares as one written `Name(...)` in the module does, and a list literal of such values has its element type (GH-207; the qualified constructor rows: test/gh207_qualified_ctor_test.zbr with test/gh207_qualified_ctor_lib.zbr)
# pins: GH-208 on the V route `target <<- value` inside an allocate block is a deep copy of whatever the value holds of the block's memory -- a class instance and every field of it, a struct's strings, a List's items each, an optional's value -- made in the enclosing context; a value it cannot copy (a HashMap or a Set, a union, an interface, a value of a type the emitter does not know) is refused by name, and a cycle stops the program (the copy-out rows: test/v_copyout_deep_test.zbr, also run under -d zbr_region_check)
# pins: GH-214 on the V route a computed module var or static is initialised at first use and a literal before any initialiser, in the Zig route's order, and a cycle of initialisers stops with exit 1 naming its chain (the first-use section: v_first_use_test, v_first_use_cycle_test and five fixtures of the Zig route's rule)
# pins: GH-216 on the V route a local named like a module var reads the module's in its own initialiser and the name is the module's again, with the module's type, after the loop that declared the local; a capture named like a module var (`if x is U.v as name`, over an optional union too, an else-if's `as`) is the capture in its branch and the module's var after it; `e is U.v` on an optional union a call returns asks the call once; and a type two modules declare, named by its module's path, is that module's (the GH-216 section: bug834_local_named_like_fn_test, gh134_loop_var_module_shadow_test, gh137_optional_union_is_expr_test, bug664_same_name_test, gh216_capture_shadow_test, gh216_type_by_path_test, gh216_stem_as_value_test, and gh216_arm_binding_test on the V route alone)
# pins: GH-210 a fixture that subtracts two sys.memStats().arenaBytes readings says UNMEASURED when the build has no figure (-1: the V route without its collector) and judges nothing from the difference, which is 0 for two unmeasured readings (the arenaBytes row: test/bug617_scoped_arena_frees_test.zbr, test/sig_borrowed_closure_test.zbr, test/bug556_json_parse_arena_test.zbr)
# pins: on the V route `xs.count` read as a property of a List, a HashMap and a Set is the count, as `xs.len` and `xs.count()` are, and a Set has copy() (the count property rows: test/v_count_property_test.zbr, test/container_copy_test.zbr)
# pins: on the V route ObjectPool(T)(n) hands out n distinct instances and then nil, takes one back, and counts those out, and a pool may be written as a type, a List's element included (the object pool row: test/v_object_pool_test.zbr, test/gh188_object_pool_type_test.zbr)
# pins: on the V route `ch <- v` sends and `x <- ch` receives, as ch.send(v) and x = ch.recv() do (the channel arrow row: test/v_chan_arrow_test.zbr)
# pins: on the V route Crypto.encrypt / decrypt / deriveKey write and read the Zig route's format: OpenSSL's sealed texts open, RFC 5869's keys are answered (the cipher row: test/v_cipher_test.zbr)
# pins: on the V route Json.parse(T, src) / Json.parseStrict build a @reflectable class or answer nil by the Zig route rules (the strict JSON row: test/v_json_strict_test.zbr)
# pins: on the V route a seeded static Random stream is the Zig route's draw for draw: randInt, randFloat, randBool, bytes, choice, shuffle and weighted print the same after Random.seed(n) (the seeded random row: test/v_random_seeded_test.zbr)
# pins: on the V route a branch arm with a guard and one with a struct pattern choose the arm the Zig route chooses, a failed guard passing the value to the next arm (the branch guard row: test/v_branch_guard_test.zbr)
# pins: on the V route `var (a, b) = f()` and `var {x, y} = p` declare their names as the Zig route does, the value evaluated once (the destructure row: test/v_destructure_test.zbr)
# pins: on the V route any / all / find / filter / map / reduce / sort / sortBy over a list of class objects, interface values and lists answer as the Zig route does, and sortBy takes a comparator (the list lambda refs row: test/v_list_lambda_refs_test.zbr)
# pins: on the V route the DateTime core (of, fromEpoch, the calendar fields, weekday, add*, before / after / equals, the intervals, toIso8601, format, == and <) answers as the Zig route does (the datetime row: test/v_datetime_core_test.zbr)
# pins: on the V route Path (dirname, basename, ext, stem, isAbsolute, absolute), File.size / isFile / writeLines, Hash.crc32 / xxHash64 and Base64 answer as the Zig route does (the path / hash / base64 row: test/v_path_hash_b64_test.zbr)
# pins: the Math functions QUICKSTART calls exact (sqrt, abs, floor, ceil, round, min, max, clamp, lerp, toRadians, toDegrees, the constants) give the same double on both routes for 400 arguments each (the exact-math row: test/v_math_exact_test.zbr)
# pins: GH-157 on the V route Math.popcount / clz / ctz count the 64-bit two's-complement pattern of a negative, a sized and an unsigned argument, as the Zig route does (the rest-of-Math row: test/gh157_bitcount_negative_test.zbr, test/v_bitcount_test.zbr)
# pins: GH-152 on the V route the five guard shapes the Zig route gained answer the same, and a bool branch with both arms and no else is every value (the branch guard row: test/v_branch_guard_test.zbr, test/gh152_branch_guard_test.zbr)
# pins: on the V route the rest of Math (hyperbolic, cbrt, log1p, expm1, hypot, lerp, toRadians, gcd, lcm, wrap, isPowerOfTwo, popcount, clz, ctz and the constants) answers as the Zig route does, the series functions to nine places (the math row: test/v_math_more_test.zbr)
# pins: on the V route a module's generic def is one plain def per instance the program names and a call `name(T)(args)` names the instance; one no call names is written nowhere (the generic defs row: test/v_generic_defs_test.zbr)
# pins: on the V route an inline function type `def(P): R` is V's anonymous function type wherever a type stands, a call through a function value or a sig has its result's type, and a call on a call's result is written (the fn type row: test/v_fn_type_test.zbr)
# pins: on the V route Math.log2, log10, asin, acos, atan and trunc answer as the Zig route does, an int argument converted first (the math row: test/v_math_more_test.zbr)
# pins: on the V route enum values compare and sort by declared position, a backed enum too (its values kept, never compared); a backed enum reaches an extern def as its declared value; an extern with an unbacked enum and a chain of enum comparisons are refused by name (the enum-order row: test/v_enum_order_test.zbr)
# pins: on the V route File.copy / isDir / listDir, Dir.list / walk and sys.cwd / setenv / selfExe / writeStdout answer as the Zig route does (the fs-more row: test/v_fs_more_test.zbr)
# pins: on the V route Terminal.write / writeln with a colour word print the text (coloured only on a terminal, never the word), and isTty / width / height answer as the Zig route does; the two runtimes' colour tables are the same nine (the terminal row: test/terminal_test.zbr)
# pins: on the V route Mime.fromExt / Mime.toExt answer as the Zig route does for every pair of both tables and for what the tables do not hold, and the two runtimes' tables are the same pairs (the mime row: test/mime_test.zbr, test/v_mime_test.zbr)
# pins: on the V route Uri.parse splits and refuses a text as the Zig route does (the pinned zig's std.Uri.parse: the last `@`, the last `:`, a bracketed host, a port as parseInt(u16) reads one, a host of at most 254 bytes) (the uri row: test/uri_test.zbr, test/v_uri_test.zbr)
# pins: on the V route Log writes the Zig route's lines on the Zig route's streams (the level word padded to five, the stamp a Unix second, Log.json's escapes), a set file holds Log.json's lines (as the Zig route since zebra-language#158), a level or stream word held in a variable is read when the program runs and one that is neither stops it in the Zig route's words (#156), and a literal that is neither is the checker's refusal (the log row: test/log_test.zbr, test/log_json_test.zbr, test/v_log_test.zbr, test/gh158_log_set_file_test.zbr, test/gh156_log_word_var_test.zbr)
# pins: on the V route print, a hole and toString() of a UriResult or a SysRunResult are the Zig route's text, and the text of a StringBuilder is refused by name (a CsvTable's and a CsvWriter's by the front end on both routes since GH-161) (the runtime-text row: test/v_runtime_text_test.zbr identical on both routes, test/v_runtime_handle_text_test.zbr refused once with nothing written; NO-CONTROL when the Zig route does not print the fixture's lines)
# pins: on the V route HttpResponse is a value the program builds (ok / notFound / err / new, the bare constructor, withHeader, status as a uint16, text) as on the Zig route (the http-response row: test/v_http_response_test.zbr and test/bug250_httpresponse_ctor_test.zbr identical on both routes; no net.http import without a request; a status outside uint16 traps on both routes; .headers and a response's text refused by name; NO-CONTROL when the Zig route does not print or trap so)
# pins: on the V route Csv.parse, Csv.parseFile and CsvWriter read and write as the Zig route does (the csv row: test/bug242_csv_roundtrip_test.zbr and test/v_csv_test.zbr identical on both routes; the V runtime's reader is the Zig runtime's state machine; since GH-159 an empty field before a line's end is kept and text after a closing quote joins the same field, on both routes: test/gh159_csv_empty_field_test.zbr)
# pins: on the V route Regex is the Zig runtime's engine read into the V runtime (the regex row: eleven corpus programs and test/v_regex_test.zbr identical on both routes, every method of a pattern on 106 patterns chosen where two engines could part); the list groups returns is read as on the Zig route and refused by name where it would be changed or kept as a List(str?) (test/v_regex_groups_refused_test.zbr); a StringBuilder made in place gives its text, not V's dump (test/bug531_chain_runtime_recv_test.zbr)
# pins: on the V route Reflect.className / fieldNames / fieldTypes / hostKind and Progress.bar answer as the Zig route does (the reflect row: test/v_reflect_test.zbr and five corpus programs identical on both routes); an instance of a generic class is named by the spelling agreed in GH-154 (V only until the Zig route prints it); hostKind of a function value, the fields of a generic instance and a bar's text are refused by name (test/v_reflect_refused_test.zbr)
# pins: the V runtime mirrors GH-162 and GH-164 and the emitter GH-163 (2026-12-25): a run-time status outside 100..599 stops by the call's name on both routes (the http response row: 65536, -1, 600, 99), Regex replace / findAll try the end of the input and keep the byte an empty match steps over and an empty alternative is read (the regex row: test/gh164_regex_empty_match_test.zbr), and Reflect of an interface value answers with the class it holds, evaluated once (the reflect row: test/v_reflect_test.zbr's interface section, test/gh163_reflect_lookup_test.zbr)
# pins: GH-164's follow-up on the V route (2026-12-25): after an empty match findAll and replace try the match at the same place that consumes something (the regex row: `(a|b??)+` on `aab` is `aa`, ``, `b`, `` and `____`; `a??a??` on `aa` is ``, `a`, ``, `a`, ``, the first by priority and not the longest)
# pins: a module-level var, a const and a static var with a written container type take `[]`, `{}`, an untyped list literal and a bare `List()` / `HashMap()` on the V route as a local var does (the global-lit row; refused until 2026-12-25 with advice to write what was written)
# pins: Compress.gzip / Compress.gunzip on the V route are V's compress.gzip (the compress row: test/v_compress_test.zbr and test/compress_test.zbr identical on both routes, a stream Python wrote read alike, the import and the runtime section only in a program that names Compress); a stream with a wrong CRC-32 or length is nil on both routes (GH-169, found here: the Zig route read both as good)
# pins: Arg.parse() answers the same on both routes with a real command line (the arg row: test/v_arg_test.zbr run with one line of flags, options, a count, positionals and an unknown flag), and the documented one-name `args.flag("--x")` builds on the V route (the short name filled with '', as the Zig route's BUG-392)
# pins: GH-170 in a program's own arguments nothing after the first `--` is a flag or an option, every argument after it is a positional and a lone `-` is one anywhere, on both routes (the arg row: test/gh170_arg_dashdash_test.zbr with five command lines, each route printing the wanted line)
# pins: on the V route File.modtime is `int?` in MILLISECONDS since the epoch (not V's whole seconds), nil when there is nothing at the path, and one file reads as the same number on both routes (the modtime row: test/v_modtime_test.zbr)
# pins: on the V route Shell.run hands its text to the system's interpreter and answers standard output followed by standard error whatever the exit code, as the Zig route does (the shell row: test/shell_test.zbr, test/bug245_shell_process_run_test.zbr, test/v_shell_test.zbr)
# pins: on the V route `[]` and the bare `List()` / `HashMap()` take the type of the place they are written into: a return value, an argument, a named field of a constructor, a field assigned (the place-literal row: test/v_place_literal_test.zbr)
# pins: on the V route xs.any / all / find / filter / map / reduce with a lambda or a named def answer as the Zig route does over a list of values (the list lambda row: test/v_list_lambda_test.zbr)
# pins: on the V route the ASCII methods of a str and a char, indexOfFrom, toIntBase, tokenize and hex answer as the Zig route does (the str / char methods row: test/v_str_ascii_test.zbr)
# pins: on the V route `x is T` for a class or an interface is known at emit or asked at run time, and nil is no T (the class is row: test/v_is_class_test.zbr)
# pins: on the V route `use foo` that finds foo.c hands it to the C compiler and forces a prototype for exactly the functions it defines (the C dependency row: test/v_c_dep_test.zbr)
# pins: on the V route a dict literal is the runtime map with its entries set in the order written (the dict literal row: test/v_dict_literal_test.zbr)
# pins: on the V route an extern def is a C function declaration and a call of it reaches the C function (the extern row: test/v_extern_libc_test.zbr)
# pins: on the V route a type neither the program nor the runtime declares is refused by its name at emit, and a runtime type a program may name (SysRunResult) is not (the unknown type row: test/v_unknown_type_test.zbr)
# pins: on the V route a class or interface with type parameters is one plain class per instance the program names, under the V name agreed (found through an alias, a return type, compound arguments and another generic class's body); a flattened name that is taken is refused by name (the generic classes row: test/v_generic_instances_test.zbr)
# pins: on the V route a generic class's body is written per instance with its arguments in the parameters' places (as a type and as an expression), a static var is each instance's own, `x is Name` with no arguments is true of any instance, and a print shows the Zebra spelling `Pair(str, int){...}` (the generic classes row: test/v_generic_classes_test.zbr)
# pins: on the V route a tuple has two to five values: shown whole, read by index, taken apart, and a list of them walked by a loop of as many names (the destructure row: test/v_destructure_test.zbr)
# pins: on the V route a loop with two or three names over a list of pairs or triples takes each tuple apart, `_` skipping a value, as the Zig route does (the destructure row: test/v_destructure_test.zbr)
# pins: GH-171 on the V route the empty path names nothing: the queries false / -1 / nil, the five deletes touching nothing, the try forms true (the empty path row: tools/empty_path_check.sh --v, six legs behind its control)
# pins: GH-172 on the V route Dir.list, File.listDir and Dir.walk of a directory that cannot be listed stop the program in the Zig route's words (the listings row: test/gh172_list_missing_dir_test.zbr in its six modes on each route)
# pins: GH-148 GH-144 on the V route a char's ASCII methods ask the code point and a char in a tuple prints as the char (the two compare rows after the listings row)
# pins: GH-174 on the V route DateTime.inZone answers for the Zig table's names with the tz database's offsets, and inCalendar is the Gregorian view (the zones section: seven compare rows and the `zones` row -- the two name lists, the section only where asked for, tools/tz_sweep.v's probes on both routes)
# pins: GH-119 `zebra test --target v` emits the test runner: the Zig runner's RUN / PASS / FAIL lines, its count line and its exit code, a failed assert failing its own test (the test runner row: test/v_test_runner_test.zbr whole and under --only, each against its fresh Zig run)
# The V target's check (2026-10-20; the docket's item 3, tooling parity): the
# V side's drift alarm and suites in one run, as `regen_selfhost.sh --check`
# and the Zig suites are for the Zig side.
#
#   tools/v_check.sh [--v <v.exe>]           (the V pin by default; V=<path> too)
#
# What it does, each from the checkout's own zebra.exe:
#   1. the seven examples/v_poc*.zbr: emitted to V, built and run under the
#      given V, and diffed against a FRESH Zig control (the same program
#      through the Zig backend, run now -- never a stored file); an example
#      with a refusal fails (the examples are the subset by definition);
#   2. the five selfhost dumps (lexer, parser, ast, resolver, codegen): the
#      same, run from selfhost/ as the compiler's own tests do;
#   3. the route's modules (CodeGen, Checker, main): emitted, the refusals
#      counted against the baseline below (the route's known stubs), and
#      `v -check` must pass;
#   4. the four engine roots the pipeline carried (signal, instance, tween,
#      health) are the engine ladder's (tools/v_engine_check.py), not here.
# A control the Zig run left empty is NO CONTROL and a failure: a diff
# against nothing is not a pass. Exit 0 only when every row passed.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/zig_toolchain.sh"   # the PINNED zig, also standalone (hazard_lint H14)
WT=$(cd "$(dirname "$0")/.." && pwd)
ZEBRA="$WT/zig-out/bin/zebra.exe"
# the pin (the V 0.5.3 release, c53fad0, since 2026-12-27; master c4dee97 from 2026-11-15,
# b399a50 from 11-08), as tools/gates.sh passes it: the crypto row needs V's crypto.argon2, which 0.5.2 (the default here until
# 2026-11-12) lacks, and the certs row needs net.http's certificate check on by default,
# which b399a50 lacks
V=${V:-/c/Projects/v-0.5.3/v.exe}
[ "${1:-}" = "--v" ] && V=$2
# V master retries a build whose C does not compile with a cached V 0.5.2 ("retrying with
# `...v1-fallback/0.5.2/v.exe`"): a row could then be judged by a compiler it does not name.
# Switched off here (the name says macOS; cmd/v/v.v reads it on every OS), and the last row
# refuses any run whose stderr says the retry happened all the same.
export V_MACOS_V3_NO_FALLBACK=1
OUT=${OUT:-$WT/.zig-cache/v_check}
ROUTE_REFUSALS_BASELINE=${ROUTE_REFUSALS_BASELINE:-2}   # main.zbr's two zig literals (Zig-backend code by definition): more is a regression
mkdir -p "$OUT/scratch"
[ -x "$ZEBRA" ] || { echo "v_check: no $ZEBRA (build the checkout)"; exit 2; }
[ -x "$V" ] || { echo "v_check: no V at $V"; exit 2; }
cp "$WT/selfhost/zebra_rt.v" "$WT/zig-out/bin/zebra_rt.v" 2>/dev/null
cp "$WT/selfhost/gui_libui_ng_section.v" "$WT/zig-out/bin/gui_libui_ng_section.v" 2>/dev/null
echo "v_check: $("$V" version), emitter $ZEBRA"
fail=0; rows=0
# refusal_lines <emit-output>...: the emitter's refusal lines, which are the four-space lines of
# its REFUSAL -- from the line that counts them ("N construct(s) the subset does not spell:")
# to the verdict that closes it ("...: refused (...)", BUG-855: a refused emit writes no file
# and says what it refused last). Since BUG-777 the type check's warnings are printed before
# that, each with its source line and its caret, and a source line is indented too: counted
# over the whole output, a warning read as a refusal (v_format_specs_test, on the day the
# check landed). Several files: each has its own report.
refusal_lines() { awk 'FNR == 1 { on = 0 } /^zebra --target v: .* construct\(s\) the subset does not spell:$/ { on = 1; next } /^zebra --target v: .*: refused \(/ { on = 0 } on && /^    /' "$@"; }
# its own control, before it judges anything: a warning's source line ahead of the report is
# no refusal, a refusal's line is one (the verdict that repeats the first is not a second),
# and a second file starts afresh.
printf 'x.zbr:1:1: warning: w\n        print(x)\n        ^\nzebra --target v: wrote x.v\n  nothing refused: the whole file is in the subset\n' > "$OUT/refusal_lines_warn.txt"
printf 'y.zbr:1:1: warning: w\n        print(x)\nzebra --target v: y.zbr: 1 construct(s) the subset does not spell:\n    a thing (y.zbr:3)\nzebra --target v: y.zbr: refused (1 construct(s), listed above; the first: a thing (y.zbr:3)): nothing written\n' > "$OUT/refusal_lines_ref.txt"
if [ "$(refusal_lines "$OUT/refusal_lines_warn.txt" | wc -l)" != 0 ] || [ "$(refusal_lines "$OUT/refusal_lines_ref.txt" | wc -l)" != 1 ] || [ "$(refusal_lines "$OUT/refusal_lines_ref.txt" "$OUT/refusal_lines_warn.txt" | wc -l)" != 1 ]; then
  echo "v_check: refusal_lines cannot tell a warning's source line from a refusal line: nothing judged"; exit 3
fi
# compare <name> <emit-dir> <zbr-path-relative-to-emit-dir> <control-file> <v-file>
compare() {
  local name=$1 dir=$2 zbr=$3 ctl=$4 vfile=$5
  rows=$((rows + 1))
  (cd "$dir" && "$ZEBRA" "$zbr" > "$ctl" 2> "$OUT/${name}_zig_err.txt"); local zrc=$?
  # the emitted file is THIS run's or it is not there: one left by an earlier run would pass
  # the `-f` test below for an emit that wrote nothing, and be built, run and compared
  rm -f "$vfile"
  (cd "$dir" && "$ZEBRA" --target v "$zbr" > "$OUT/${name}_emit.txt" 2>&1)
  local refusals; refusals=$(refusal_lines "$OUT/${name}_emit.txt" | wc -l)
  if [ ! -f "$vfile" ]; then echo "$name: EMIT FAILED"; grep -E "error" "$OUT/${name}_emit.txt" | head -2 | cut -c1-160; fail=1; return; fi
  if [ "$refusals" != 0 ]; then echo "$name: REFUSED $refusals (an example or a dump is the subset by definition)"; refusal_lines "$OUT/${name}_emit.txt" | head -3 | cut -c1-160; fail=1; return; fi
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$vfile" > "$OUT/${name}_v_out.txt" 2> "$OUT/${name}_v_err.txt"); local vrc=$?
  if [ ! -s "$ctl" ]; then echo "$name: NO CONTROL (the Zig run exited $zrc and printed nothing; nothing compared)"; grep -m2 "error" "$OUT/${name}_zig_err.txt" | cut -c1-160; fail=1; return; fi
  if [ "$vrc" != 0 ]; then echo "$name: V FAILED (exit $vrc)"; grep -E "error|panic" "$OUT/${name}_v_err.txt" | head -3 | cut -c1-160; fail=1; return; fi
  # a program const named like a runtime local: V 0.5.2 warns and may miscompile silently (v_backend_poc.md item 22); the lane refuses it
  if grep -q "duplicate of a const name" "$OUT/${name}_v_err.txt"; then echo "$name: CONST SHADOW (a runtime local shares a name with the program's const; item 22)"; grep "duplicate of a const name" "$OUT/${name}_v_err.txt" | head -3 | cut -c1-160; fail=1; return; fi
  if diff -q "$OUT/${name}_v_out.txt" "$ctl" > /dev/null; then echo "$name: IDENTICAL ($(wc -l < "$ctl") lines)"; else echo "$name: DIFFERS"; diff "$OUT/${name}_v_out.txt" "$ctl" | head -6 | cut -c1-160; fail=1; fi
}
echo "── the examples ──"
for f in "$WT"/examples/v_poc*.zbr; do
  b=$(basename "$f" .zbr)
  compare "$b" "$WT" "examples/$b.zbr" "$OUT/control_$b.txt" "$WT/examples/$b.v"
done
echo "── import names a program may use, and Crypto / Hash.hmac256, on both routes (2026-11-12) ──"
# v_import_names: locals, parameters and fields named after every symbol the emitted file's
# imports bind (a local `sync` broke the engine's V game). v_crypto: lengths and verdicts
# only, over hashes made by OpenSSL, by the Zig route and by the V route.
for t in v_import_names_test v_crypto_test; do
  compare "$t" "$WT" "test/$t.zbr" "$OUT/control_$t.txt" "$WT/test/${t}_prog.v"
done
echo "── raise with details, an unmarked def that raises, a main that can fail (GH-130; 2026-12-22) ──"
# v_raise_details: `raise "msg", x` was written `error(msg + ': ' + x)`: no build for an x
# that is no str (five corpus programs), and for a str the catch capture read "msg: x" where
# the Zig route reads "msg". The runtime's ZRaised carries the two apart. Beside it: a def
# with a raise or a `?` in its body and no `throws` returns a result (the Zig route's
# methodEmitsErrorUnion), and `def main() throws` is a body function V's main calls.
compare v_raise_details_test "$WT" test/v_raise_details_test.zbr "$OUT/control_v_raise_details_test.txt" "$WT/test/v_raise_details_test_prog.v"
echo "── a local alias of this is the same object (GH-132; 2026-12-22) ──"
# v_this_alias: `var me = this` was written `mut me := self`, which under V's `mut self T`
# receiver COPIES the struct: every write through the alias was lost, with no error (the
# first four lines read 0 0 0 0 where the Zig route reads 1 11 12 112). Beside them the ways
# `this` leaves a method that were right already, so that a fix of one cannot break another.
compare v_this_alias_test "$WT" test/v_this_alias_test.zbr "$OUT/control_v_this_alias_test.txt" "$WT/test/v_this_alias_test_prog.v"
echo "── a capture the lambda assigns keeps its value between calls (GH-131; 2026-12-22) ──"
# v_capture_state: `capture var count: int = 0` / `count += 1` was captured `[count]`, which V
# refuses (five corpus programs). The capture is a cell under a V name of its own. V's own
# `[mut count]` builds, and since V 0.5.3 loses `x = x ^ 1` and its like (an integer + - * /
# ^ of the capture and anything else): an emitter gone back to it prints `xor with a
# literal: 1 1 1` (measured by undoing the cells in the emitted file by hand, 2026-12-22;
# every other line of the fixture came out right that way, since checked + - * are calls).
compare v_capture_state_test "$WT" test/v_capture_state_test.zbr "$OUT/control_v_capture_state_test.txt" "$WT/test/v_capture_state_test_prog.v"
echo "── a two-name loop over m.entries() (2026-12-22) ──"
# v_map_entries: `for k, v in m.entries()` was written `m.entries().m`, a method the runtime's
# map does not have (four corpus programs did not build). It walks the map itself.
compare v_map_entries_test "$WT" test/v_map_entries_test.zbr "$OUT/control_v_map_entries_test.txt" "$WT/test/v_map_entries_test_prog.v"
echo "── an indexed list loop, a set loop, a length the emitter had no type for (2026-12-22) ──"
# v_loops_len: `for i, x in list` was written as a map's walk (`xs.m`), `for x in set` as a
# list's field (`s.items`, the set's METHOD), and `.len` of a list or set the emitter could not
# type (a class's static's result, a set literal) as V's field `len`: four corpus programs did
# not build. The set of strings beside the set of ints is the pair V 0.5.3 mistyped when the
# set's element list was not bound before the loop.
compare v_loops_len_test "$WT" test/v_loops_len_test.zbr "$OUT/control_v_loops_len_test.txt" "$WT/test/v_loops_len_test_prog.v"
echo "── names a local may not share with a global; x **= e (GH-133; 2026-12-22) ──"
# v_shadow_pow: a loop's variable or an `as` binding named like a module var, and a local
# named like a global of V's own builtin module (`total_m`), were V's "shadows a global
# variable"; `x **= e` on a local or a field assigned the exponent (GH-133: 2 **= 10 was 10)
# and on a list's element was V's f64 power, which did not build.
compare v_shadow_pow_test "$WT" test/v_shadow_pow_test.zbr "$OUT/control_v_shadow_pow_test.txt" "$WT/test/v_shadow_pow_test_prog.v"
echo "── five small forms V did not build (2026-12-22) ──"
# v_small_forms: `"ab" * 3`, a branch over a module-qualified union whose arms cover it, a
# method named like a class called bare from a sibling (BUG-287's rule), a function named and
# not called, Math.sqrt / exp / log of an int: each was a V build error under "nothing refused".
compare v_small_forms_test "$WT" test/v_small_forms_test.zbr "$OUT/control_v_small_forms_test.txt" "$WT/test/v_small_forms_test_prog.v"
echo "── shifts are total (GH-136; 2026-12-22) ──"
# v_shift_total (GH-136): a shift by a variable count at or past the width, or by a negative
# count, answered 0 on the V route (-8 >> 70 is -1; -8 << -1 is -4), under "nothing refused";
# a literal such count did not build. Shifts are total, as on the Zig route.
compare v_shift_total_test "$WT" test/v_shift_total_test.zbr "$OUT/control_v_shift_total_test.txt" "$WT/test/v_shift_total_test_prog.v"
echo "── an untyped comparator; an unreadable binding (2026-12-22) ──"
# v_untyped_cmp: `xs.sort(def(a, b) = a > b)` was written `fn (a , b ) bool` (the C compiler
# refused it), and `if x as _` after a `var _ = e` in the same def was V's "redefinition of
# `u_`": both under "nothing refused".
compare v_untyped_cmp_test "$WT" test/v_untyped_cmp_test.zbr "$OUT/control_v_untyped_cmp_test.txt" "$WT/test/v_untyped_cmp_test_prog.v"
echo "── is over an optional union (2026-12-22) ──"
# v_opt_union_is: `if a is U.v as x` over an OPTIONAL union (nil is no variant) was V's
# "a is an Optional, it needs to be unwrapped first", under "nothing refused".
compare v_opt_union_is_test "$WT" test/v_opt_union_is_test.zbr "$OUT/control_v_opt_union_is_test.txt" "$WT/test/v_opt_union_is_test_prog.v"
echo "── for-else, @once, Atomic add / sub (GH-138; 2026-12-22) ──"
# v_dropped_forms (GH-138): three silent ones, each with a V build that succeeded -- a
# `for ... else` whose else was DROPPED, an `@once` def whose body ran on every call, and
# Atomic add / sub returning the new value where fetch-and-add returns the old.
compare v_dropped_forms_test "$WT" test/v_dropped_forms_test.zbr "$OUT/control_v_dropped_forms_test.txt" "$WT/test/v_dropped_forms_test_prog.v"
echo "── the entry in a namespace (GH-138; 2026-12-22) ──"
# v_namespace_main (GH-138): the entry is a class's static main inside a namespace of the root
# file; V's main never called it and the program printed nothing.
compare v_namespace_main_test "$WT" test/v_namespace_main_test.zbr "$OUT/control_v_namespace_main_test.txt" "$WT/test/v_namespace_main_test_prog.v"
echo "── a tuple and a union as text; reverse in place (GH-142; 2026-12-22) ──"
# v_show_tuple_union (GH-142): a tuple and a union as text are the Zig route's `(1, "a")`,
# `circle(2.0)`, `dot` in a print, a hole, toString(), a container and an optional (they were
# V's own dump); and `xs.reverse()` is in place (it was a copy nobody kept).
compare v_show_tuple_union_test "$WT" test/v_show_tuple_union_test.zbr "$OUT/control_v_show_tuple_union_test.txt" "$WT/test/v_show_tuple_union_test_prog.v"
echo "── closeStdin ends a child that waits for EOF (2026-12-22) ──"
# v_close_stdin: `p.closeStdin()` closes the child's stdin for real (the V runtime accepted
# it and did nothing: a child waiting for EOF never ended). The child is `sort`.
compare v_close_stdin_test "$WT" test/v_close_stdin_test.zbr "$OUT/control_v_close_stdin_test.txt" "$WT/test/v_close_stdin_test_prog.v"
echo "── sys.spawn: a child nobody talks to (2026-12-28) ──"
# v_sys_spawn: the V route refused sys.spawn (the piped two were mapped). The child is the
# program itself run again with a word: one prints on stdout and exits 7 (the line must not
# be among ours), one reads stdin and exits 11 when there was nothing (the null device), one
# sleeps and is killed. The pid is not printed: the Zig route reads -1 on Windows.
compare v_sys_spawn_test "$WT" test/v_sys_spawn_test.zbr "$OUT/control_v_sys_spawn_test.txt" "$WT/test/v_sys_spawn_test_prog.v"
if grep -q "must not be seen" "$OUT/v_sys_spawn_test_v_out.txt" "$OUT/control_v_sys_spawn_test.txt" 2>/dev/null; then echo "v_sys_spawn_test: THE CHILD'S STDOUT REACHED OURS"; fail=1; fi
if ! grep -q "exit code 11 " "$OUT/v_sys_spawn_test_v_out.txt" 2>/dev/null; then echo "v_sys_spawn_test: the child's stdin was not the null device on the V route (no exit code 11)"; fail=1; fi
echo "── ThreadPool: a fixed set of workers and a queue (2026-12-28) ──"
# v_thread_pool: the V route refused the type ThreadPool. The fixture's lines are counts the
# order of the workers cannot move (a sum over a hundred tasks; six sleeping tasks on two
# workers, never three at once; a task after a wait; a task that submits a task;
# ThreadPool(0)). Beside it two of the three census programs that were refused for the type.
for t in v_thread_pool_test thread_pool_test thread_alloc_stress_test; do
  compare "$t" "$WT" "test/$t.zbr" "$OUT/control_$t.txt" "$WT/test/${t}_prog.v"
done
# The third, threadpool_nocapture_test, prints from its four workers at once, and nothing
# serializes a print across threads on the Zig route (torial/zebra-language#187; read there as
# a short write, not two writes): the whole gate of 2026-12-28, on a loaded host, read
# "worker done acc=149997worker done acc=149997" and an empty line where the V route had two
# lines. The routes' bytes cannot be compared, so it is held on the V route alone by what
# the workers' order cannot move: it builds, exits 0, four workers answer and the last line
# is there.
rows=$((rows + 1))
rm -f "$WT/test/threadpool_nocapture_test_prog.v"
(cd "$WT" && "$ZEBRA" --target v test/threadpool_nocapture_test.zbr > "$OUT/threadpool_nocapture_emit.txt" 2>&1)
if [ ! -f "$WT/test/threadpool_nocapture_test_prog.v" ]; then
  echo "threadpool_nocapture_test: EMIT FAILED"; grep -E "error" "$OUT/threadpool_nocapture_emit.txt" | head -2 | cut -c1-160; fail=1
else
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$WT/test/threadpool_nocapture_test_prog.v" > "$OUT/threadpool_nocapture_v_out.txt" 2> "$OUT/threadpool_nocapture_v_err.txt"); nc_rc=$?
  nc_workers=$(grep -o "worker done acc=149997" "$OUT/threadpool_nocapture_v_out.txt" | wc -l | tr -d ' ')
  if [ "$nc_rc" = 0 ] && [ "$nc_workers" = 4 ] && grep -q "threadpool_nocapture_test OK" "$OUT/threadpool_nocapture_v_out.txt"; then
    echo "threadpool_nocapture_test: V RAN (4 workers answered, the last line is there)"
  else
    echo "threadpool_nocapture_test: V WRONG (exit $nc_rc, $nc_workers workers of 4)"; head -3 "$OUT/threadpool_nocapture_v_err.txt" | cut -c1-160; fail=1
  fi
fi
echo "── Crypto.encrypt / decrypt / deriveKey: one format on both routes (2026-12-28) ──"
# v_cipher: the V route refused the three. The fixture prints lengths and verdicts (a sealed
# text carries a fresh nonce), opens two texts OpenSSL sealed and answers two HKDF keys worked
# by hand, all asserted, so the two routes cannot be wrong alike. Beside it the census program.
for t in v_cipher_test crypto_test; do
  compare "$t" "$WT" "test/$t.zbr" "$OUT/control_$t.txt" "$WT/test/${t}_prog.v"
done
# the third party's text opened on BOTH routes, or the compare above agreed about a refusal
if [ "$(grep -c "^third party opened \[Hello, Zebra!\]$" "$OUT/v_cipher_test_v_out.txt" 2>/dev/null)" != 1 ]; then echo "v_cipher_test: the V route did not open the text OpenSSL sealed"; fail=1; fi
echo "── extend: methods added to str, int, float, bool and char, a class, a struct, a List, a Set and a HashMap (2026-12-29) ──"
# v_extend: an `extend` declaration was refused. Watched red against these fixtures: the
# call no longer marked as the program's own code (`hits + n.toCounted()` printed 9 for 8);
# the key without its module (the library's calls took the program's `shout`: B!, CC!, D!!);
# and, under gcc in WSL only, an extension call judged a plain read by its `to...` name
# (`n.toCounted() + hits` printed 10 for 11: this row's compiler orders the two as written).
# 2026-12-29, after GH-189 / GH-190: named and default arguments, and contracts. An `ensure`
# on an extension method was refused here by name; it is a wrapper under the def's own name
# now (the body follows as zr_b_<name>, the receiver handed on first). Watched red: the
# wrapper not written -- the route's older guard refuses the def ("an ensure clause on a def
# the V route does not wrap"), nothing written, so no ensure can go unchecked in silence.
# 2026-12-29, the targets: char, a class (an instance of a generic one too), a struct and a
# List were refused by name. The receiver is the function's first PARAMETER now (`self`, of
# the target's type), so the def and the call go through what every def and call go through:
# a class or a List is passed `mut` (the instance itself: a change through `this` is the
# caller's), a struct by value, the receiver read before the arguments, named and default
# arguments placed by the signature. A struct reached through `^` finds the extension
# declared for the struct (its V type there is `&Name`: `n.sumAll()` was written as a method
# call V refused, under "nothing refused"). Watched red by four emitter mutants: the `^`
# lookup taken out (v_extend_types_test: V FAILED), char no longer a target (EMIT FAILED).
# 2026-12-29, after GH-192..GH-199 (the front end walks an extension method's body): a
# lambda there arrives with its captures, as one in a method does, and is written -- the
# receiver captured `mut self` for a class or a List (a `mut` parameter) and plain for str,
# int, float, bool and char (a value V holds immutable). This route refused such a lambda
# by name while no capture reached it; the three refusal rows went with the refusal, and
# gh195's fixture compares the lambdas. Set and HashMap targets are called (gh193), an
# extension is found on a char method's result and on a struct read through `^` (gh192),
# and print of an extension call that returns a List prints the list (gh196).
# Watched red by four emitter mutants, each against this section: a value's receiver
# captured `mut self` (gh195: V FAILED, "original `self` is immutable"); a Set and a
# HashMap no targets (gh193: EMIT FAILED); the `^` lookup taken out (v_extend_types_test:
# V FAILED; gh192 stayed identical, so its `^` reads do not go through that lookup); an
# extension call's result of no known type (gh192 and three older rows: EMIT FAILED;
# gh196: DIFFERS, the runtime struct printed where the list should be).
for t in v_extend_test v_extend_mod_test v_extend_types_test bug573_extend_every_target_test extend_test gh189_extend_named_args_test gh190_extend_contracts_ok_test gh191_extend_unused_self_test gh192_extend_char_chain_test gh193_extend_set_map_test gh195_extend_lambda_capture_test gh196_extend_print_list_test; do
  compare "$t" "$WT" "test/$t.zbr" "$OUT/control_$t.txt" "$WT/test/${t}_prog.v"
done
# a clause that fails: both routes stop with the same words, and --turbo runs both to the end
xt_bad=""
for t in require ensure; do
  rows=$((rows + 1))
  case $t in
    require) xt_want="require failed at xt_require.zbr:6: in 'halve'" ;;
    ensure)  xt_want="ensure failed at xt_ensure.zbr:5: in 'shorter'" ;;
  esac
  cp "$WT/test/gh190_extend_${t}_fail_test.zbr" "$OUT/xt_$t.zbr"
  (cd "$OUT" && "$ZEBRA" xt_$t.zbr > "$OUT/xt_${t}_zig_out.txt" 2> "$OUT/xt_${t}_zig_err.txt"); xt_zrc=$?
  rm -f "$OUT/xt_$t.v"
  (cd "$OUT" && "$ZEBRA" --target v xt_$t.zbr > "$OUT/xt_${t}_emit.txt" 2>&1)
  if [ ! -f "$OUT/xt_$t.v" ]; then xt_bad="$xt_bad $t(nothing emitted: $(refusal_lines "$OUT/xt_${t}_emit.txt" | head -1 | cut -c1-90))"; continue; fi
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/xt_$t.v" > "$OUT/xt_${t}_v_out.txt" 2> "$OUT/xt_${t}_v_err.txt"); xt_vrc=$?
  xt_zmsg=$(grep -o 'panic: .*' "$OUT/xt_${t}_zig_err.txt" | head -1 | sed 's/^panic: //' | tr -d '\r')
  xt_vmsg=$(grep -o 'V panic: .*' "$OUT/xt_${t}_v_err.txt" | head -1 | sed 's/^V panic: //' | tr -d '\r')
  if [ "$xt_zrc" = 0 ] || [ "$xt_zmsg" != "$xt_want" ] || grep -q 'not reached' "$OUT/xt_${t}_zig_out.txt" || ! grep -qx 'before' <(tr -d '\r' < "$OUT/xt_${t}_zig_out.txt"); then xt_bad="$xt_bad $t(NO CONTROL: zig exit $xt_zrc said '$xt_zmsg')"
  elif [ "$xt_vrc" = 0 ] || grep -q 'not reached' "$OUT/xt_${t}_v_out.txt" || ! grep -qx 'before' <(tr -d '\r' < "$OUT/xt_${t}_v_out.txt") || [ "$xt_vmsg" != "$xt_zmsg" ]; then xt_bad="$xt_bad $t(v exit $xt_vrc said '$xt_vmsg', zig said '$xt_zmsg')"; fi
  (cd "$OUT" && "$ZEBRA" --turbo xt_$t.zbr > "$OUT/xt_${t}_zigt_out.txt" 2> "$OUT/xt_${t}_zigt_err.txt"); xt_ztrc=$?
  rm -f "$OUT/xt_$t.v"
  (cd "$OUT" && "$ZEBRA" --target v --turbo xt_$t.zbr > "$OUT/xt_${t}_emit_t.txt" 2>&1)
  if [ ! -f "$OUT/xt_$t.v" ]; then xt_bad="$xt_bad $t(--turbo: nothing emitted)"; continue; fi
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/xt_$t.v" > "$OUT/xt_${t}_vt_out.txt" 2> "$OUT/xt_${t}_vt_err.txt"); xt_vtrc=$?
  if [ "$xt_ztrc" != 0 ] || ! grep -qx 'not reached' <(tr -d '\r' < "$OUT/xt_${t}_zigt_out.txt"); then xt_bad="$xt_bad $t(--turbo NO CONTROL: zig exit $xt_ztrc)"
  elif [ "$xt_vtrc" != 0 ] || ! grep -qx 'not reached' <(tr -d '\r' < "$OUT/xt_${t}_vt_out.txt") || grep -q "failed at xt_$t.zbr" "$OUT/xt_$t.v"; then xt_bad="$xt_bad $t(--turbo: v exit $xt_vtrc, $(grep -c "failed at xt_$t.zbr" "$OUT/xt_$t.v") check(s) still in the file)"; fi
done
if [ -n "$xt_bad" ]; then echo "extend contracts: FAILED -- a clause on an extension method is not held alike on both routes:$xt_bad"; fail=1
else echo "extend contracts: ok -- a breached require and a breached ensure on an extension method stop both routes with the same words, and each program runs to its end under --turbo on both with no check in the emitted V"; fi
# What stays refused, by name and with nothing written: an interface as the target. (A
# field of `this` assigned in an extension of a struct, and a closure there that reads
# `this`, are refused at -c for both routes since GH-199 and GH-195: the front end's
# fail fixtures hold them, and this route's own refusal of the first is gone.)
xr_src() {
  case $1 in
    iface)     printf 'interface Named\n    def name(): str\n\nextend Named\n    def loud(): str\n        return this.name() + "!"\n\ndef main()\n    print("x")\n' ;;
  esac
}
xr_bad=""
for t in iface; do
  rows=$((rows + 1))
  case $t in
    iface) xr_want='^    extend Named (this route writes an extension of str, int, float, bool, char, a class, a struct, a List, a HashMap or a Set' ;;
  esac
  xr_src $t > "$OUT/xr_$t.zbr"; rm -f "$OUT/xr_$t.v"
  (cd "$OUT" && "$ZEBRA" --target v xr_$t.zbr > "$OUT/xr_${t}_emit.txt" 2>&1); xr_rc=$?
  xr_named=$(refusal_lines "$OUT/xr_${t}_emit.txt" | grep -c "$xr_want")
  xr_all=$(refusal_lines "$OUT/xr_${t}_emit.txt" | wc -l)
  if [ "$xr_rc" = 0 ] || [ -f "$OUT/xr_$t.v" ]; then xr_bad="$xr_bad $t(emitted, exit $xr_rc: V would refuse the file)"
  elif [ "$xr_named" != 1 ] || [ "$xr_all" != 1 ]; then xr_bad="$xr_bad $t($xr_named of $xr_all refusal line(s) name it: $(refusal_lines "$OUT/xr_${t}_emit.txt" | head -1 | cut -c1-100))"; fi
done
if [ -n "$xr_bad" ]; then echo "extend refused: FAILED --$xr_bad"; fail=1
else echo "extend refused: ok -- an extension of an interface is refused once by name with nothing written"; fi
echo "── mixins: a class that adds a mixin of its own file (2026-12-30) ──"
# Until 2026-12-30 a mixin, and every class that adds one, was refused by name ("mixins are
# outside the subset"). The emitter now copies a mixin's fields and methods into each class
# of the mixin's file that adds it, before the generic classes are instanced (lowerMixins),
# as the Zig route emits it; a mixin's `cue init` is not copied. What the first runs showed
# and the fixture holds: a copied field is the mixin's own -- it appeared in the class's
# printed text and in Reflect.fieldNames (three names where the Zig route prints one), and
# Json.parseStrict took it for a key the text must carry (nil where the Zig route parses).
# Watched red by six emitter mutants, each against this section: a mixin's field in the
# printed text, in Reflect's lists, and a key of parseStrict (v_mixin_test: DIFFERS, three
# times, at the lines that hold each); a mixin's methods not copied, and its fields not
# copied (v_mixin_test and the bug089 / bug595 / bug598 / bug921 rows: V FAILED); the
# refusal of another file's mixin taken out ("mixin refused: FAILED -- emitted, exit 0").
# A seventh, the mixins copied AFTER the generic classes are instanced, stayed green: the
# order of the two passes is not what gives an instance its copy.
# Not in the fixture, because the Zig route does not run them (issues #203, #204, #205,
# open): a lambda in a mixin's method that reads the receiver, a parameter or a local; a
# default or a named argument to a mixin's method (#204: the Zig route places named ones
# by position); a mixin in a namespace.
for t in v_mixin_test bug089_mixin_method_test bug595_mixin_fields_test bug598_generic_mixin_test bug679_mixin_cue_init_test bug921_mixin_bare_call_test; do
  compare "$t" "$WT" "test/$t.zbr" "$OUT/control_$t.txt" "$WT/test/${t}_prog.v"
done
# a clause on a mixin's method that fails: both routes stop with the same words
mt_src() {
  case $1 in
    require) printf 'mixin Bounded\n    var at: int = 0\n\n    def step(by: int): int\n        require\n            by > 0\n        .at += by\n        return .at\n\nclass Dial adds Bounded\n    var name: str = "d"\n\ndef main()\n    var d = Dial()\n    print("before")\n    print(d.step(0))\n    print("not reached")\n' ;;
    ensure)  printf 'mixin Bounded\n    var at: int = 0\n\n    def step(by: int): int\n        ensure\n            result <= 3\n        .at += by\n        return .at\n\nclass Dial adds Bounded\n    var name: str = "d"\n\ndef main()\n    var d = Dial()\n    print("before")\n    print(d.step(5))\n    print("not reached")\n' ;;
  esac
}
mt_bad=""
for t in require ensure; do
  rows=$((rows + 1))
  mt_want="$t failed at mt_$t.zbr:6: in 'step'"
  mt_src $t > "$OUT/mt_$t.zbr"
  (cd "$OUT" && "$ZEBRA" mt_$t.zbr > "$OUT/mt_${t}_zig_out.txt" 2> "$OUT/mt_${t}_zig_err.txt"); mt_zrc=$?
  rm -f "$OUT/mt_$t.v"
  (cd "$OUT" && "$ZEBRA" --target v mt_$t.zbr > "$OUT/mt_${t}_emit.txt" 2>&1)
  if [ ! -f "$OUT/mt_$t.v" ]; then mt_bad="$mt_bad $t(nothing emitted: $(refusal_lines "$OUT/mt_${t}_emit.txt" | head -1 | cut -c1-90))"; continue; fi
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/mt_$t.v" > "$OUT/mt_${t}_v_out.txt" 2> "$OUT/mt_${t}_v_err.txt"); mt_vrc=$?
  mt_zmsg=$(grep -o 'panic: .*' "$OUT/mt_${t}_zig_err.txt" | head -1 | sed 's/^panic: //' | tr -d '\r')
  mt_vmsg=$(grep -o 'V panic: .*' "$OUT/mt_${t}_v_err.txt" | head -1 | sed 's/^V panic: //' | tr -d '\r')
  if [ "$mt_zrc" = 0 ] || [ "$mt_zmsg" != "$mt_want" ] || grep -q 'not reached' "$OUT/mt_${t}_zig_out.txt" || ! grep -qx 'before' <(tr -d '\r' < "$OUT/mt_${t}_zig_out.txt"); then mt_bad="$mt_bad $t(NO CONTROL: zig exit $mt_zrc said '$mt_zmsg')"
  elif [ "$mt_vrc" = 0 ] || grep -q 'not reached' "$OUT/mt_${t}_v_out.txt" || ! grep -qx 'before' <(tr -d '\r' < "$OUT/mt_${t}_v_out.txt") || [ "$mt_vmsg" != "$mt_zmsg" ]; then mt_bad="$mt_bad $t(v exit $mt_vrc said '$mt_vmsg', zig said '$mt_zmsg')"; fi
done
if [ -n "$mt_bad" ]; then echo "mixin contracts: FAILED -- a clause on a mixin's method is not held alike on both routes:$mt_bad"; fail=1
else echo "mixin contracts: ok -- a breached require and a breached ensure on a mixin's method stop both routes with the same words"; fi
# What is refused, by name and with nothing written: a class that adds a mixin its own file
# does not declare (one exposed from another module). The Zig route compiles the class
# without the mixin's members (the control below: it runs and prints the class's own field;
# a call of the mixin's method is refused at -c), which this route does not imitate.
rows=$((rows + 1))
mr_bad=""
printf 'mixin Stamped\n    var stamp: int = 7\n\n    def stamped(): int\n        return .stamp\n' > "$OUT/mr_lib.zbr"
printf 'use mr_lib exposing Stamped\n\nclass Letter adds Stamped\n    var dest: str = "x"\n\ndef main()\n    var l = Letter()\n    print(l.dest)\n' > "$OUT/mr_root.zbr"
rm -f "$OUT/mr_root.v"
(cd "$OUT" && "$ZEBRA" mr_root.zbr > "$OUT/mr_zig_out.txt" 2> "$OUT/mr_zig_err.txt"); mr_zrc=$?
(cd "$OUT" && "$ZEBRA" --target v mr_root.zbr > "$OUT/mr_emit.txt" 2>&1); mr_rc=$?
mr_named=$(refusal_lines "$OUT/mr_emit.txt" | grep -c '^    class Letter adds a mixin its own file does not declare (')
mr_all=$(refusal_lines "$OUT/mr_emit.txt" | wc -l)
if [ "$mr_zrc" != 0 ] || ! grep -qx 'x' <(tr -d '\r' < "$OUT/mr_zig_out.txt"); then mr_bad=" NO CONTROL(the Zig route does not run it: exit $mr_zrc)"
elif [ "$mr_rc" = 0 ] || [ -f "$OUT/mr_root.v" ]; then mr_bad=" emitted, exit $mr_rc"
elif [ "$mr_named" != 1 ] || [ "$mr_all" != 1 ]; then mr_bad=" $mr_named of $mr_all refusal line(s) name it: $(refusal_lines "$OUT/mr_emit.txt" | head -1 | cut -c1-100)"; fi
if [ -n "$mr_bad" ]; then echo "mixin refused: FAILED --$mr_bad"; fail=1
else echo "mixin refused: ok -- a class that adds another file's mixin is refused once by name with nothing written"; fi
echo "── a constructor called through its module's name (GH-207, 2026-12-30) ──"
# `var p = lib.Parcel("q")` left p with no type on this route: print(p), "${p}" and
# p.toString() were V's own text for the struct (`&Parcel{` over three lines), a class with
# `cue toString` printed with V's `&` before its text, and `[p, p]` was refused for having no
# element type -- found while probing mixins, where a library's class printed its mixin's
# field that way. The fixture is every shape the Zig route builds; the list literal is a row
# of this route alone, the Zig route failing it inside zig (issue #185, open: its control
# below must still fail there, or the row says the fixture can take the literal in).
# Watched red by three emitter mutants, each against this section: the call typed nowhere,
# and a class taken for nothing (the fixture DIFFERS from its first line, and the literal
# row says "nothing emitted ... a list literal without an element type"); a struct taken
# for nothing (the fixture DIFFERS at `Pt{`). A fourth edit, the same question put to the
# declaration's own typing as well, changed no row and no probe and was taken out.
for t in gh207_qualified_ctor_test; do
  compare "$t" "$WT" "test/$t.zbr" "$OUT/control_$t.txt" "$WT/test/${t}_prog.v"
done
rows=$((rows + 1))
ql_bad=""
printf 'class Parcel\n    var dest: str = "p"\n    var n: int = 1\n\n    cue init(dest: str)\n        .dest = dest\n' > "$OUT/ql_lib.zbr"
printf 'use ql_lib\n\ndef main()\n    var p = ql_lib.Parcel("q")\n    var xs = [p, ql_lib.Parcel("r")]\n    print(xs)\n    print(xs.count())\n' > "$OUT/ql_root.zbr"
rm -f "$OUT/ql_root.v"
(cd "$OUT" && "$ZEBRA" ql_root.zbr > "$OUT/ql_zig_out.txt" 2> "$OUT/ql_zig_err.txt"); ql_zrc=$?
(cd "$OUT" && "$ZEBRA" --target v ql_root.zbr > "$OUT/ql_emit.txt" 2>&1); ql_rc=$?
if [ ! -f "$OUT/ql_root.v" ]; then ql_bad=" nothing emitted (exit $ql_rc): $(refusal_lines "$OUT/ql_emit.txt" | head -1 | cut -c1-100)"
else
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/ql_root.v" > "$OUT/ql_v_out.txt" 2> "$OUT/ql_v_err.txt"); ql_vrc=$?
  ql_got=$(tr -d '\r' < "$OUT/ql_v_out.txt" | tr '\n' '|')
  if [ "$ql_vrc" != 0 ] || [ "$ql_got" != '[Parcel{dest: "q", n: 1}, Parcel{dest: "r", n: 1}]|2|' ]; then ql_bad=" v exit $ql_vrc printed '$(echo "$ql_got" | cut -c1-120)'"
  elif [ "$ql_zrc" = 0 ]; then
    if [ "$(tr -d '\r' < "$OUT/ql_zig_out.txt" | tr '\n' '|')" = "$ql_got" ]; then ql_bad=" the Zig route builds the literal now and agrees: move it into test/gh207_qualified_ctor_test.zbr and drop this row"
    else ql_bad=" the Zig route builds the literal now and DIFFERS: '$(tr -d '\r' < "$OUT/ql_zig_out.txt" | tr '\n' '|' | cut -c1-120)'"; fi
  fi
fi
if [ -n "$ql_bad" ]; then echo "qualified list literal: FAILED --$ql_bad"; fail=1
else echo "qualified list literal: ok -- a list literal of values made by mod.Name(...) is written with its element type and prints the two parcels (the Zig route does not build it: issue 185)"; fi
echo "── \`<<-\` of a value that holds the block's memory (2026-12-30) ──"
# The Zig route's `<<-` is a structural deep copy. This route copied a string and a List's
# own storage, deep only for a List of strings, and refused a class instance: a List of
# class instances and a struct holding a string left their block SHALLOW, the exit freed
# what they pointed at, and the program printed whatever lay there with exit 0 (`item0`
# came out as `P\x01\x8a\x04`). The emitter now writes a copier per type (coFn) and the
# runtime runs it in the enclosing context (zr_co_with).
# A plain run reads freed memory when a copy is shallow, and what it reads is not fixed; the
# second row runs the same emitted programs under -d zbr_region_check, where a block's exit
# POISONS instead of freeing: a value that left without its copy reads `<freed at SITE>`.
# Watched red by nine mutants, each against this section. Emitter: a List of class instances
# through the runtime's shallow copy again, and a list's items not copied (the fixture DIFFERS
# and the region check reads `[Item{name: "<freed a"`); an optional's value passed through
# (the fixture DIFFERS at `note4`, the region check reads `<f <f <f`, and the cycle row's V
# run exits 0); no depth guard (the cycle row: "V panic: stack overflow"); a class instance
# copied by its handle (the region check reads `<freed a` for item0); the HashMap refusal
# and the unknown-type refusal taken out (their rows: "emitted, exit 0", and "0 of 1
# refusal line(s) name it"); a string inside a value not copied (V FAILED: that mutant
# writes a call of no name, so it is red by a build failure, not by what it reads).
# Runtime: the copier run in the block's own context (allocate_copyout_deep_test DIFFERS:
# "Test 3 FAIL: head name").
for t in v_copyout_deep_test allocate_copyout_deep_test; do
  compare "$t" "$WT" "test/$t.zbr" "$OUT/control_$t.txt" "$WT/test/${t}_prog.v"
done
rows=$((rows + 1))
cd_bad=""
for t in v_copyout_deep_test allocate_copyout_deep_test; do
  if [ ! -f "$WT/test/${t}_prog.v" ] || [ ! -s "$OUT/control_$t.txt" ]; then cd_bad="$cd_bad $t(NOT JUDGED: no emitted program or no control)"; continue; fi
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals -d zbr_region_check run "$WT/test/${t}_prog.v" > "$OUT/cd_${t}_chk_out.txt" 2> "$OUT/cd_${t}_chk_err.txt"); cd_rc=$?
  if [ "$cd_rc" != 0 ]; then cd_bad="$cd_bad $t(exit $cd_rc: $(grep -m1 -E 'panic|error' "$OUT/cd_${t}_chk_err.txt" | cut -c1-100))"
  elif ! diff -q <(tr -d '\r' < "$OUT/cd_${t}_chk_out.txt") <(tr -d '\r' < "$OUT/control_$t.txt") > /dev/null; then cd_bad="$cd_bad $t(differs: $(diff <(tr -d '\r' < "$OUT/cd_${t}_chk_out.txt") <(tr -d '\r' < "$OUT/control_$t.txt") | sed -n 2p | cut -c1-110))"; fi
done
if [ -n "$cd_bad" ]; then echo "copy-out under the region check: FAILED -- a copied-out value reads what its block's exit poisoned:$cd_bad"; fail=1
else echo "copy-out under the region check: ok -- both fixtures print the Zig route's lines with every block's memory poisoned at its exit"; fi
# a cycle: both routes stop, each in its own words (the copy is 64 links deep at most)
rows=$((rows + 1))
cy_bad=""
printf 'class Ring\n    var name: str\n    var next: Ring?\n\n    cue init(name: str)\n        .name = name\n        .next = nil\n\ndef main()\n    var kept: Ring? = nil\n    print("before")\n    allocate Arena()\n        var a = Ring("a")\n        var b = Ring("b")\n        a.next = b\n        b.next = a\n        kept <<- a\n    print("not reached")\n    print(kept)\n' > "$OUT/cy_ring.zbr"
rm -f "$OUT/cy_ring.v"
(cd "$OUT" && "$ZEBRA" cy_ring.zbr > "$OUT/cy_zig_out.txt" 2> "$OUT/cy_zig_err.txt"); cy_zrc=$?
(cd "$OUT" && "$ZEBRA" --target v cy_ring.zbr > "$OUT/cy_emit.txt" 2>&1)
if [ ! -f "$OUT/cy_ring.v" ]; then cy_bad=" nothing emitted: $(refusal_lines "$OUT/cy_emit.txt" | head -1 | cut -c1-100)"
else
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/cy_ring.v" > "$OUT/cy_v_out.txt" 2> "$OUT/cy_v_err.txt"); cy_vrc=$?
  if [ "$cy_zrc" = 0 ] || ! grep -q 'panic: _zbr_deep_copy: cycle or excessive depth' "$OUT/cy_zig_err.txt" || grep -q 'not reached' "$OUT/cy_zig_out.txt"; then cy_bad=" NO CONTROL(zig exit $cy_zrc: $(grep -m1 -o 'panic: .*' "$OUT/cy_zig_err.txt" | cut -c1-80))"
  elif [ "$cy_vrc" = 0 ] || grep -q 'not reached' "$OUT/cy_v_out.txt" || ! grep -qx 'before' <(tr -d '\r' < "$OUT/cy_v_out.txt") || ! grep -q 'V panic: copy-out: a cycle, or a value more than 64 links deep' "$OUT/cy_v_err.txt"; then cy_bad=" v exit $cy_vrc said '$(grep -m1 -o 'V panic: .*' "$OUT/cy_v_err.txt" | cut -c1-90)'"; fi
fi
if [ -n "$cy_bad" ]; then echo "copy-out of a cycle: FAILED --$cy_bad"; fail=1
else echo "copy-out of a cycle: ok -- two instances that hold each other stop both routes at the copy, after the line before it"; fi
# What is refused, by name and with nothing written. The Zig route's answer to each is the
# control: a HashMap inside the value fails there too, inside zig ("HashMap copy-out via <-
# is not supported"); a union it assigns as it is (its `<<-` copies no union: `n3` printed
# from the block's memory); a closure's result it copies (`f3`), where this route does not
# know the result's type and so cannot know what to copy.
co_src() {
  case $1 in
    map)     printf 'class Shelf\n    var title: str\n    var counts: HashMap(str, int)\n\n    cue init(title: str)\n        .title = title\n        .counts = HashMap(str, int)()\n\ndef main()\n    var kept: Shelf = Shelf("none")\n    allocate Arena()\n        var k = 3\n        var s = Shelf("shelf" + k.toString())\n        kept <<- s\n    print(kept.title)\n' ;;
    union)   printf 'union Shape\n    circle: int\n    named: str\n\ndef main()\n    var kept: Shape = Shape.circle(1)\n    allocate Arena()\n        var k = 3\n        var s: Shape = Shape.named("n" + k.toString())\n        kept <<- s\n    branch kept\n        on Shape.circle as c\n            print(c)\n        on Shape.named as n\n            print(n)\n' ;;
    closure) printf 'def main()\n    var kept = ""\n    var f = def(n: int): str = "f" + n.toString()\n    allocate Arena()\n        var k = 3\n        kept <<- f(k)\n    print(kept)\n' ;;
  esac
}
for t in map union closure; do
  rows=$((rows + 1))
  case $t in
    map)     co_want='^    a copy-out of a HashMap or a Set, or of a value that holds one ('; co_zig='fails: HashMap copy-out via <- is not supported' ;;
    union)   co_want='^    a copy-out of a Shape, or of a value that holds one ('; co_zig='prints: n3' ;;
    closure) co_want='^    a copy-out of a value whose type this route does not know ('; co_zig='prints: f3' ;;
  esac
  co_bad=""
  co_src $t > "$OUT/co_$t.zbr"
  rm -f "$OUT/co_$t.v"
  (cd "$OUT" && "$ZEBRA" co_$t.zbr > "$OUT/co_${t}_zig_out.txt" 2> "$OUT/co_${t}_zig_err.txt"); co_zrc=$?
  (cd "$OUT" && "$ZEBRA" --target v co_$t.zbr > "$OUT/co_${t}_emit.txt" 2>&1); co_rc=$?
  co_named=$(refusal_lines "$OUT/co_${t}_emit.txt" | grep -c "$co_want")
  co_all=$(refusal_lines "$OUT/co_${t}_emit.txt" | wc -l)
  case "$co_zig" in
    fails:*)  if [ "$co_zrc" = 0 ] || ! grep -q "${co_zig#fails: }" "$OUT/co_${t}_zig_err.txt"; then co_bad=" NO CONTROL(the Zig route was to fail with '${co_zig#fails: }': exit $co_zrc)"; fi ;;
    prints:*) if [ "$co_zrc" != 0 ] || ! grep -qx "${co_zig#prints: }" <(tr -d '\r' < "$OUT/co_${t}_zig_out.txt"); then co_bad=" NO CONTROL(the Zig route was to print '${co_zig#prints: }': exit $co_zrc)"; fi ;;
  esac
  if [ -n "$co_bad" ]; then :
  elif [ "$co_rc" = 0 ] || [ -f "$OUT/co_$t.v" ]; then co_bad=" emitted, exit $co_rc"
  elif [ "$co_named" != 1 ] || [ "$co_all" != 1 ]; then co_bad=" $co_named of $co_all refusal line(s) name it: $(refusal_lines "$OUT/co_${t}_emit.txt" | head -1 | cut -c1-100)"; fi
  if [ -n "$co_bad" ]; then echo "copy-out refused ($t): FAILED --$co_bad"; fail=1
  else echo "copy-out refused ($t): ok -- refused once by name with nothing written (the Zig route ${co_zig%%:*} here)"; fi
done
echo "── arenaBytes where the build has no figure (GH-210, 2026-12-30) ──"
# sys.memStats().arenaBytes is -1, the unmeasured value, on this route without its collector
# (which is how every row here is built). Three fixtures subtracted two readings and judged
# the 0: bug617's control failed on "0 bytes", sig_borrowed_closure's `grew < 4096` PASSED
# on it (a green from an instrument that measured nothing), and bug556 printed "parsed into
# the outside". Each now says UNMEASURED on such a build; the Zig route's line is unchanged
# and is the control here.
# Watched red three times, one fixture put back as it was each time: bug617 ("v exit 1 ...
# V panic: assert failed ... control: the same work outside a block m"), sig_borrowed_closure
# ("v exit 0 printed 'sig_borrowed_closure: OK'") and bug556 ("printed 'bug556: parsed into
# the outside, 200 items'").
rows=$((rows + 1))
ab_bad=""
for ab in "bug617_scoped_arena_frees_test|bug617: OK|bug617: UNMEASURED -- sys.memStats().arenaBytes is -1 on this build, so nothing is judged" \
          "sig_borrowed_closure_test|sig_borrowed_closure: OK|sig_borrowed_closure: growth UNMEASURED -- sys.memStats().arenaBytes is -1 on this build" \
          "bug556_json_parse_arena_test|bug556: parsed into the arena, 200 items|bug556: UNMEASURED -- sys.memStats().arenaBytes is -1 on this build; 200 items parsed"; do
  ab_t=${ab%%|*}; ab_rest=${ab#*|}; ab_zig=${ab_rest%%|*}; ab_v=${ab_rest#*|}
  (cd "$WT" && "$ZEBRA" "test/$ab_t.zbr" > "$OUT/ab_${ab_t}_zig_out.txt" 2> "$OUT/ab_${ab_t}_zig_err.txt"); ab_zrc=$?
  rm -f "$WT/test/${ab_t}_prog.v"
  (cd "$WT" && "$ZEBRA" --target v "test/$ab_t.zbr" > "$OUT/ab_${ab_t}_emit.txt" 2>&1)
  if [ "$ab_zrc" != 0 ] || [ "$(tr -d '\r' < "$OUT/ab_${ab_t}_zig_out.txt")" != "$ab_zig" ]; then ab_bad="$ab_bad $ab_t(NO CONTROL: the Zig route exit $ab_zrc printed '$(tr -d '\r' < "$OUT/ab_${ab_t}_zig_out.txt" | head -1 | cut -c1-70)')"; continue; fi
  if [ ! -f "$WT/test/${ab_t}_prog.v" ]; then ab_bad="$ab_bad $ab_t(nothing emitted: $(refusal_lines "$OUT/ab_${ab_t}_emit.txt" | head -1 | cut -c1-90))"; continue; fi
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$WT/test/${ab_t}_prog.v" > "$OUT/ab_${ab_t}_v_out.txt" 2> "$OUT/ab_${ab_t}_v_err.txt"); ab_vrc=$?
  if [ "$ab_vrc" != 0 ] || ! grep -qxF -- "$ab_v" <(tr -d '\r' < "$OUT/ab_${ab_t}_v_out.txt"); then ab_bad="$ab_bad $ab_t(v exit $ab_vrc printed '$(tr -d '\r' < "$OUT/ab_${ab_t}_v_out.txt" | head -1 | cut -c1-90)' $(grep -m1 -o 'V panic: .*' "$OUT/ab_${ab_t}_v_err.txt" | cut -c1-110))"
  elif [ "$ab_t" != sig_borrowed_closure_test ] && grep -qxF -- "$ab_zig" <(tr -d '\r' < "$OUT/ab_${ab_t}_v_out.txt"); then ab_bad="$ab_bad $ab_t(says UNMEASURED and ALSO '$ab_zig')"; fi
done
if [ -n "$ab_bad" ]; then echo "arenaBytes unmeasured: FAILED -- a fixture judges a difference of two unmeasured readings:$ab_bad"; fail=1
else echo "arenaBytes unmeasured: ok -- bug617, sig_borrowed_closure and bug556 say UNMEASURED on a build with no figure, and the Zig route prints each fixture's own line"; fi
echo "── module vars and statics at first use (GH-214, 2026-12-30) ──"
# The language's rule (QUICKSTART 2.1): a computed module var or static is initialised once,
# on its first use, and in any case before main; a literal is set when the program loads;
# initialisers that need each other stop the program naming their chain. This route set
# every one in a single sweep in declaration order, so an initialiser that read a var
# declared LATER read its zero with exit 0 (`var a: int = b * 2` above `var b: int = 40`: 0
# for 80; gh22_namespace_class_statics_test: "inside: 6 0"), or a nil container (an access
# violation at start-up, nothing printed: bug295_lazy_init_test, bug664_cycle_static_test),
# and a cycle printed "unreachable" and exited 0. None of the five programs was a row here.
# v_first_use_test is bug664_init_order_test under names this route takes (that fixture's
# classes are `A` and `B`, which the route refuses by name), with a literal read by an
# initialiser above it and each initialiser saying its name as it runs: the ORDER is the
# Zig route's too (a module's vars, then its statics; one another needs, when it is needed).
# Watched red by eight mutants (2026-12-30), the tree put back by bytes after each: no
# first-use call written (five of the seven fail: the sweep's order again, and both cycles
# print "unreachable" with exit 0); a literal set in the sweep in its place, not before
# every initialiser (v_first_use_test "5 5 3 3 8" for "5 5 43 3 8", bug295_lazy_init_test
# "0 1 0", gh22_namespace_class_statics_test panics); a static forced where its class stands
# ("init Reg.mark" first of the three); a running initialiser asked for again returning in
# silence (both cycle rows); a typed module var's type not known before the initialisers are
# written (v_first_use_test does not build); the chain said from where the walk began
# ("a -> b -> c -> b"); a finished initialiser left in the chain ("b -> fine -> c -> b");
# an initialiser never marked done ("init tail" printed again and again).
for t in v_first_use_test bug295_lazy_init_test bug664_cycle_static_test gh22_namespace_class_statics_test gh22_static_init_names_test; do
  compare "$t" "$WT" "test/$t.zbr" "$OUT/control_$t.txt" "$WT/test/${t}_prog.v"
done
# a cycle: both routes stop with exit 1, nothing on stdout, and the same chain line
for fu_t in v_first_use_cycle_test bug295_init_cycle_test; do
  rows=$((rows + 1))
  (cd "$WT" && "$ZEBRA" "test/$fu_t.zbr" > "$OUT/fu_${fu_t}_zig_out.txt" 2> "$OUT/fu_${fu_t}_zig_err.txt"); fu_zrc=$?
  rm -f "$WT/test/${fu_t}_prog.v"
  (cd "$WT" && "$ZEBRA" --target v "test/$fu_t.zbr" > "$OUT/fu_${fu_t}_emit.txt" 2>&1)
  fu_zline=$(tr -d '\r' < "$OUT/fu_${fu_t}_zig_err.txt" | grep -a -m1 "^error: module initialisation cycle: ")
  if [ "$fu_zrc" != 1 ] || [ -z "$fu_zline" ]; then echo "$fu_t: NO CONTROL (the Zig route exited $fu_zrc and named no cycle; nothing compared)"; fail=1; continue; fi
  if [ ! -f "$WT/test/${fu_t}_prog.v" ]; then echo "$fu_t: EMIT FAILED"; refusal_lines "$OUT/fu_${fu_t}_emit.txt" | head -2 | cut -c1-160; fail=1; continue; fi
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$WT/test/${fu_t}_prog.v" > "$OUT/fu_${fu_t}_v_out.txt" 2> "$OUT/fu_${fu_t}_v_err.txt"); fu_vrc=$?
  fu_vline=$(tr -d '\r' < "$OUT/fu_${fu_t}_v_err.txt" | grep -a -m1 "^error: module initialisation cycle: ")
  if [ "$fu_vrc" != 1 ] || [ "$fu_vline" != "$fu_zline" ] || [ -s "$OUT/fu_${fu_t}_v_out.txt" ]; then
    echo "$fu_t: DIFFERS -- v exit $fu_vrc, printed '$(tr -d '\r' < "$OUT/fu_${fu_t}_v_out.txt" | head -1 | cut -c1-80)', said '$fu_vline'; the Zig route exit 1 said '$fu_zline'"; fail=1
  else echo "$fu_t: IDENTICAL (exit 1; ${fu_zline#error: module initialisation cycle: })"; fi
done
echo "── a shadowing local, an optional union a call returns, a type by its module's path (GH-216, 2026-12-31) ──"
# Four fixtures of the Zig route's own fixes did not build here, each under "nothing
# refused", and none was a row. (1) `var total = total + 1` beside a module var `total`:
# the new local was bound before its initialiser was written, so it read ITSELF
# (`mut total_v := i64((total_v + 1))`, V's "undefined variable"). (2) After `for item in
# ["x"]` beside a module `var item = 100` the name was the module's again but still typed
# by the loop's string (`item = (zr_s(item + 1))`). A capture of the forms gh134 does not
# have -- `if x is U.v as name`, the same over an optional union -- was
# written under the module var's own name (V: "variable `item` shadows a global variable"):
# gh216_capture_shadow_test. A branch arm's binding had the same fault and is fixed with
# them; the Zig route does not build that shape (#218), so its row below is the V route's
# alone, against lines worked out by hand. There is no row at all for a `var` of a nested
# block over a module var of another type, which the checker refuses (#217). (3) `fetch(d) is Animal.dog`
# where fetch returns `Animal?` was written as V's bare `is` ("is an Optional, it needs to
# be unwrapped first"): V's guard binds it once, as an expression, so the right side of an
# `and` still runs only when the left holds. (4) A type two modules declare is renamed
# `<Stem>_<Name>` in each module's source text (main.zbr), and a use BY PATH was left as
# written: `lib.Reg.n` named a type the file no longer had and was emitted `reg.n`.
# gh216_stem_as_value_test is that rename's hole, held: a file whose parameter is named like
# the used module reads the VALUE's member `Reg` there, so the stem is left alone in it.
# Watched red by eleven mutants, each a rebuild and this section (2026-12-31): the local
# bound before its initialiser (bug834), the type left behind (gh134), the bare `is`
# (gh137), no rename by path (bug664 and gh216_type_by_path), the own-stem guard off
# (gh216_stem_as_value), every name after a dot renamed (gh216_type_by_path), the two
# capture forms each (gh216_capture_shadow), and the arm's binding in the match form, in
# the flag form and left a local after its arm (gh216_arm_binding). An `else if ... as`
# reaches the emitter as an if alone in its else (StmtIf.else_ifs is filled by nothing).
for t in bug834_local_named_like_fn_test gh134_loop_var_module_shadow_test gh137_optional_union_is_expr_test bug664_same_name_test gh216_capture_shadow_test gh216_type_by_path_test gh216_stem_as_value_test; do
  compare "$t" "$WT" "test/$t.zbr" "$OUT/control_$t.txt" "$WT/test/${t}_prog.v"
done
# a branch arm's binding named like a module var: the V route alone (#218: no control)
rows=$((rows + 1))
rm -f "$WT/test/gh216_arm_binding_test_prog.v"
(cd "$WT" && "$ZEBRA" --target v test/gh216_arm_binding_test.zbr > "$OUT/gh216_arm_emit.txt" 2>&1)
if [ ! -f "$WT/test/gh216_arm_binding_test_prog.v" ]; then
  echo "gh216_arm_binding_test: EMIT FAILED"; grep -E "error" "$OUT/gh216_arm_emit.txt" | head -2 | cut -c1-160; fail=1
elif [ "$(refusal_lines "$OUT/gh216_arm_emit.txt" | wc -l)" != 0 ]; then
  echo "gh216_arm_binding_test: REFUSED"; refusal_lines "$OUT/gh216_arm_emit.txt" | head -2 | cut -c1-160; fail=1
else
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$WT/test/gh216_arm_binding_test_prog.v" > "$OUT/gh216_arm_v_out.txt" 2> "$OUT/gh216_arm_v_err.txt"); g216a_rc=$?
  g216a_out=$(tr -d '\r' < "$OUT/gh216_arm_v_out.txt" | tr '\n' ' ')
  if [ "$g216a_rc" = 0 ] && [ "$g216a_out" = "102 105 7 100 gh216-arm: OK " ]; then echo "gh216_arm_binding_test: V RAN (102 105 7 100, the lines worked out by hand)"
  else echo "gh216_arm_binding_test: V WRONG (exit $g216a_rc, printed '$g216a_out', want '102 105 7 100 gh216-arm: OK ')"; grep -E "error|panic" "$OUT/gh216_arm_v_err.txt" | head -2 | cut -c1-160; fail=1; fi
fi
# the control of (4): a type only the library declares, named by path in the same file,
# is written as it always was -- its own name, no `<Stem>_` before it
rows=$((rows + 1))
g216_v="$WT/test/gh216_type_by_path_test_prog.v"
if [ ! -f "$g216_v" ]; then echo "gh216 by-path control: NO CONTROL (no emitted file)"; fail=1
else
  g216_other=$(grep -c "^struct Other {" "$g216_v"); g216_moved=$(grep -c "Gh216_type_by_path_lib_Other" "$g216_v"); g216_reg=$(grep -c "^struct Gh216_type_by_path_lib_Reg {" "$g216_v")
  if [ "$g216_other" = 1 ] && [ "$g216_moved" = 0 ] && [ "$g216_reg" = 1 ]; then echo "gh216 by-path control: ok -- the library's Reg is Gh216_type_by_path_lib_Reg, its Other is Other"
  else echo "gh216 by-path control: FAILED -- struct Other $g216_other (want 1), a renamed Other $g216_moved (want 0), struct Gh216_type_by_path_lib_Reg $g216_reg (want 1)"; fail=1; fi
fi
echo "── a container's count as a property, and a Set's copy (2026-12-30) ──"
# `xs.count` (no parentheses) was written as V's method value: compared with a number it was
# V's "cannot use `int literal` as `fn () i64`" under "nothing refused"; and `s.copy()` on a
# Set was refused by name, the runtime having no such method. container_copy_test (BUG-501's
# shallow copy of all three containers) met both and was never a row here.
# Watched red by three mutants, each against this section: the property form written as
# V's method value again (both rows V FAILED: "cannot use `fn () i64` as type `i64`"), the
# property given no type (v_count_property_test: EMIT FAILED, its lambda with no result
# type written), and a Set's copy made the set itself (the fixture DIFFERS at its `set`
# line; container_copy_test: V FAILED on its assert).
for t in v_count_property_test container_copy_test; do
  compare "$t" "$WT" "test/$t.zbr" "$OUT/control_$t.txt" "$WT/test/${t}_prog.v"
done
echo "── ObjectPool(T)(n): a fixed set of instances (2026-12-28) ──"
# v_object_pool: `ObjectPool(Bullet)(n)` was refused (a call on a call's result). Four
# mutants of the runtime were watched red against this fixture (one instance handed out
# for every slot, a give that takes nothing back, a count of the free ones, a pool one
# short); none of them lets take hand out for ever, since the fixture drains in a loop.
# The two panics of give are not in a row: a panicking program is not compared here.
# gh188 is the pool WRITTEN AS A TYPE (GH-188: a field, a parameter, a return, a typed local,
# a List's element). The first four were spelled all along; `List(ObjectPool(T))` was refused
# ("a type argument the subset does not spell") until the type argument was given its spelling.
for t in v_object_pool_test object_pool_test gh188_object_pool_type_test; do
  compare "$t" "$WT" "test/$t.zbr" "$OUT/control_$t.txt" "$WT/test/${t}_prog.v"
done
echo "── the channel arrow: ch <- v and x <- ch (2026-12-28) ──"
# v_chan_arrow: the V route refused every `<-`. The fixture prints what was received, in
# order (a send dropped reads `1 30`, a receive dropped `1 nil`: both seen by hand-made
# mutants of the emitted file), and asserts it. Beside it the census program.
for t in v_chan_arrow_test chan_smoke_test; do
  compare "$t" "$WT" "test/$t.zbr" "$OUT/control_$t.txt" "$WT/test/${t}_prog.v"
done
echo "── an except expression has its base's type (2026-12-28) ──"
# except_reassign: `var m = p except x = 1` then `m = m except y = 2` was refused on the V
# route (the first left m untyped). The census program, compared as it stands.
compare except_reassign_test "$WT" test/except_reassign_test.zbr "$OUT/control_except_reassign_test.txt" "$WT/test/except_reassign_test_prog.v"
echo "── Json.parse(T, src) and Json.parseStrict (2026-12-22) ──"
# v_json_strict: Json.parse(T, src) / Json.parseStrict(T, src) build a @reflectable class
# from JSON text or answer nil, by the Zig route's rules (the two-argument parse did not
# build on V; parseStrict was refused).
compare v_json_strict_test "$WT" test/v_json_strict_test.zbr "$OUT/control_v_json_strict_test.txt" "$WT/test/v_json_strict_test_prog.v"
echo "── a type the route has no spelling for is refused by name (2026-12-22) ──"
# v_unknown_type: `def f(req: HttpRequest)` was written out as it stood and V said "unknown
# type", under "nothing refused". The emit must fail, write nothing, and name the type in
# every refusal. The control is a program that NAMES a type the runtime does have
# (`var r: SysRunResult = sys.run(argv)`): it must emit whole.
rows=$((rows + 1))
cp "$WT/test/v_unknown_type_test.zbr" "$OUT/unk_type.zbr"; cp "$WT/test/sys_run_test.zbr" "$OUT/unk_type_ctl.zbr"; rm -f "$OUT/unk_type.v" "$OUT/unk_type_ctl.v"
(cd "$OUT" && "$ZEBRA" --target v unk_type.zbr > "$OUT/unk_type_emit.txt" 2>&1); unk_rc=$?
(cd "$OUT" && "$ZEBRA" --target v unk_type_ctl.zbr > "$OUT/unk_type_ctl_emit.txt" 2>&1); unk_ctl_rc=$?
unk_named=$(refusal_lines "$OUT/unk_type_emit.txt" | grep -c '^    the type HttpRequest (neither the program nor the V runtime declares it)')
unk_other=$(refusal_lines "$OUT/unk_type_emit.txt" | grep -vc 'HttpRequest')
if [ "$unk_ctl_rc" != 0 ] || [ ! -f "$OUT/unk_type_ctl.v" ] || [ "$(refusal_lines "$OUT/unk_type_ctl_emit.txt" | wc -l)" != 0 ]; then echo "unknown type: FAILED -- NO CONTROL: a program that names SysRunResult was not emitted whole (exit $unk_ctl_rc): $(refusal_lines "$OUT/unk_type_ctl_emit.txt" | head -1 | cut -c1-120)"; fail=1
elif [ "$unk_rc" = 0 ] || [ -f "$OUT/unk_type.v" ]; then echo "unknown type: FAILED -- a def that takes an HttpRequest was emitted (exit $unk_rc): V would refuse the file"; fail=1
elif [ "$unk_named" != 1 ] || [ "$unk_other" != 0 ]; then echo "unknown type: FAILED -- the refusal does not name the type alone ($unk_named line(s) name it, $unk_other name something else): $(refusal_lines "$OUT/unk_type_emit.txt" | head -2 | cut -c1-120)"; fail=1
else echo "unknown type: ok -- HttpRequest refused by name, nothing written; a program that names SysRunResult emits whole"; fi
echo "── extern def reaches the C library (2026-12-22) ──"
# v_extern_libc: `extern def` is V's declaration of a C function (`fn C.name`) and a call of
# it `C.name(...)`; the def was written as a V function with no body, which V did not build.
compare v_extern_libc_test "$WT" test/v_extern_libc_test.zbr "$OUT/control_v_extern_libc_test.txt" "$WT/test/v_extern_libc_test_prog.v"
echo "── a dict literal (2026-12-22) ──"
# v_dict_literal: `{k: v, ...}` is the runtime's map, entries set in the order written (the
# route refused every dict literal: "maps are next"). Nothing in it depends on a map's order.
compare v_dict_literal_test "$WT" test/v_dict_literal_test.zbr "$OUT/control_v_dict_literal_test.txt" "$WT/test/v_dict_literal_test_prog.v"
echo "── use foo reaches a C source (2026-12-22) ──"
# v_c_dep: `use foo` that finds foo.c beside the file hands the source to the C compiler (a
# `#flag` line) and forces V's prototype (`@[c_extern]`) for exactly the functions it defines.
compare v_c_dep_test "$WT" test/v_c_dep_test.zbr "$OUT/control_v_c_dep_test.txt" "$WT/test/v_c_dep_test_prog.v"
# The row above passes under tcc with no prototype forced at all (tcc lets a call of an
# undeclared function pass), so what the emitted file DECLARES is asked here: `@[c_extern]`
# stands before each function the C source defines and before none it only calls. Then the
# three refusals, each by its reason with nothing written: a `use` nothing answers (the one
# not-found message, with every kind of file it looked for), a .zig dependency, and a C
# source with a header beside it.
rows=$((rows + 1))
cdep_v="$WT/test/v_c_dep_test_prog.v"
cdep_forced=$(grep -A1 '^@\[c_extern\]$' "$cdep_v" 2>/dev/null | grep -c '^fn C\.zebra_dep_\(add3\|wide\|half\)(')
cdep_all=$(grep -c '^@\[c_extern\]$' "$cdep_v" 2>/dev/null)
cdep_flag=$(grep -c '^#flag .*/test/v_c_dep_probe\.c$' "$cdep_v" 2>/dev/null)
cdep_lib=$(grep -c '^fn C\.\(malloc\|free\|abs\|llabs\)(' "$cdep_v" 2>/dev/null)
# the note that names what the scan found no definition for (a miss must name itself)
(cd "$WT" && "$ZEBRA" --target v --output-dir "$OUT/cdep_note" test/v_c_dep_test.zbr > "$OUT/cdep_note.txt" 2>&1)
cdep_note=$(grep -c 'note: no definition of abs, llabs, malloc, free found in v_c_dep_probe.c' "$OUT/cdep_note.txt")
mkdir -p "$OUT/cdep"; rm -f "$OUT/cdep/"*.v
printf 'use v_cdep_nosuch\n\ndef main()\n    print(1)\n' > "$OUT/cdep/nf.zbr"
printf 'pub fn two() i32 { return 2; }\n' > "$OUT/cdep/v_cdep_onlyzig.zig"
printf 'use v_cdep_onlyzig\n\ndef main()\n    print(1)\n' > "$OUT/cdep/zg.zbr"
printf 'int v_cdep_hdr_f(void) { return 1; }\n' > "$OUT/cdep/v_cdep_hdr.c"; printf 'int v_cdep_hdr_f(void);\n' > "$OUT/cdep/v_cdep_hdr.h"
printf 'use v_cdep_hdr\n\ndef main()\n    print(1)\n' > "$OUT/cdep/hd.zbr"
(cd "$OUT/cdep" && "$ZEBRA" --target v nf.zbr > nf.txt 2>&1); cdep_nf=$?
(cd "$OUT/cdep" && "$ZEBRA" --target v zg.zbr > zg.txt 2>&1); cdep_zg=$?
(cd "$OUT/cdep" && "$ZEBRA" --target v hd.zbr > hd.txt 2>&1); cdep_hd=$?
if [ "$cdep_flag" != 1 ] || [ "$cdep_lib" != 4 ]; then echo "C dependency: FAILED -- NO CONTROL: the emitted file has $cdep_flag #flag line(s) for the C source (1 wanted) and declares $cdep_lib of malloc, free, abs, llabs (4 wanted)"; fail=1
elif [ "$cdep_forced" != 3 ] || [ "$cdep_all" != 3 ]; then echo "C dependency: FAILED -- @[c_extern] stands before $cdep_forced of the 3 functions the C source defines, and before $cdep_all declarations in all (3 and 3 wanted: clang refuses a call with no prototype, and a second prototype for a function a header declares)"; fail=1
elif [ "$cdep_note" != 1 ]; then echo "C dependency: FAILED -- the emit does not name the externs it found no definition for (abs, llabs, malloc, free wanted, and none of the three the source defines): $(grep 'note:' "$OUT/cdep_note.txt" | head -1 | cut -c1-160)"; fail=1
elif [ "$cdep_nf" = 0 ] || [ -f "$OUT/cdep/nf.v" ] || ! grep -q 'module not found -- no v_cdep_nosuch.zbr, v_cdep_nosuch.c, a library (' "$OUT/cdep/nf.txt"; then echo "C dependency: FAILED -- a use nothing answers (exit $cdep_nf) was not refused with every kind of file searched: $(tail -1 "$OUT/cdep/nf.txt" | cut -c1-140)"; fail=1
elif [ "$cdep_zg" = 0 ] || [ -f "$OUT/cdep/zg.v" ] || ! grep -q "found v_cdep_onlyzig.zig, and this is the V route" "$OUT/cdep/zg.txt"; then echo "C dependency: FAILED -- a .zig dependency (exit $cdep_zg) was not refused by name: $(tail -1 "$OUT/cdep/zg.txt" | cut -c1-140)"; fail=1
elif [ "$cdep_hd" = 0 ] || [ -f "$OUT/cdep/hd.v" ] || ! grep -q 'has a header beside it (v_cdep_hdr.h)' "$OUT/cdep/hd.txt"; then echo "C dependency: FAILED -- a C source with a header beside it (exit $cdep_hd) was not refused by name: $(tail -1 "$OUT/cdep/hd.txt" | cut -c1-140)"; fail=1
else echo "C dependency: ok -- a prototype forced for the 3 functions the source defines and for none it calls, the 4 it found no definition for named in a note; a missing module, a .zig and a C source with a header each refused by name, nothing written"; fi
echo "── is on a class or an interface (2026-12-22) ──"
# v_is_class: `x is T` for a class or an interface: known at emit when x's class is known,
# asked at run time (`bool(x is T)`) when x is an interface value; nil is no T.
compare v_is_class_test "$WT" test/v_is_class_test.zbr "$OUT/control_v_is_class_test.txt" "$WT/test/v_is_class_test_prog.v"
echo "── the ASCII methods of a str and a char (2026-12-22) ──"
# v_str_ascii: a char's ASCII predicates and cases, a str's isAlpha / isAlphanumeric /
# isPrintable, the case-blind searches, indexOfFrom, toIntBase, tokenize, toHex / fromHex.
compare v_str_ascii_test "$WT" test/v_str_ascii_test.zbr "$OUT/control_v_str_ascii_test.txt" "$WT/test/v_str_ascii_test_prog.v"
echo "── any, all, find, filter, map, reduce on a list (2026-12-22) ──"
# v_list_lambda: xs.any / all / find / filter / map / reduce with a lambda or a named def, over
# a list of values: in order, stopping at the first answer, an untyped parameter the element.
compare v_list_lambda_test "$WT" test/v_list_lambda_test.zbr "$OUT/control_v_list_lambda_test.txt" "$WT/test/v_list_lambda_test_prog.v"
echo "── Terminal: a colour word colours a terminal and is never printed (2026-12-23) ──"
# terminal: `Terminal.write("hello", "green")` was written `print('hello' + 'green')` on the
# V route -- the text and then the WORD green -- and the two-argument writeln as a println
# of two arguments, both under "nothing refused"; isTty / width / height were refused.
# Held: test/terminal_test.zbr prints the same lines on both routes (under a pipe: the
# bare text). What a pipe cannot show is the colour itself, so the two tables are held
# against each other: the nine words and their escapes in the V runtime are the nine of
# the Zig runtime, read from both files (NO-CONTROL when either reads as fewer than nine).
compare terminal_test "$WT" test/terminal_test.zbr "$OUT/control_terminal_test.txt" "$WT/test/terminal_test_prog.v"
term_bad=""
term_zig=$(grep -oE 'color, "[a-z]+"\)\) +return "\\x1b\[[0-9]+m"' "$WT/selfhost/stdlib_preamble.zig" | sed -E 's/color, "([a-z]+)"\)\) +return "(.*)"/\1 \2/' | LC_ALL=C sort)
term_v=$(grep -oE "^\s+'[a-z]+' \{ '\\\\x1b\[[0-9]+m' \}" "$WT/selfhost/zebra_rt.v" | sed -E "s/^\s+'([a-z]+)' \{ '(.*)' \}/\1 \2/" | LC_ALL=C sort)
[ "$(printf '%s\n' "$term_zig" | grep -c .)" = 9 ] || term_bad="$term_bad NO-CONTROL(the-Zig-runtime's-colour-table-reads-as-$(printf '%s\n' "$term_zig" | grep -c .)-words-not-nine)"
[ "$(printf '%s\n' "$term_v" | grep -c .)" = 9 ] || term_bad="$term_bad NO-CONTROL(the-V-runtime's-colour-table-reads-as-$(printf '%s\n' "$term_v" | grep -c .)-words-not-nine)"
[ "$term_zig" = "$term_v" ] || term_bad="$term_bad the-two-runtimes'-colour-tables-differ"
grep -q "zterm_print('hello', 'green', false)" "$WT/test/terminal_test_prog.v" 2>/dev/null || term_bad="$term_bad a-write-with-a-colour-is-not-the-runtime's-zterm_print"
if [ -n "$term_bad" ]; then echo "terminal: FAILED --$term_bad"; fail=1
else echo "terminal: ok -- a write with a colour goes through the runtime (the colour word is never printed), and the nine colour words and their escapes are the same in both runtimes"; fi
echo "── Csv: the same rows read, the same text written (2026-12-23) ──"
# csv: any use of Csv was refused on the V route ("the V runtime has no Csv yet"). Held:
# test/bug242_csv_roundtrip_test.zbr and test/v_csv_test.zbr print the same lines on both
# routes. The second is some forty texts and the rows each reads as, the readers (header,
# row, rows, dataRows, get, the two counts), a file and a file that is not there, and the
# writer (what is quoted, the line end, one writer under two names, a text built earlier
# left as it was). The V runtime's reader is the Zig runtime's state machine, state for
# state. GH-159 (the same day) mended two faults of that reader in both runtimes at once:
# an empty field before a line's end is kept, and text after a closing quote joins the
# same field. test/gh159_csv_empty_field_test.zbr asserts both and is compared here too;
# NO-CONTROL when the Zig route does not answer them.
compare bug242_csv_roundtrip_test "$WT" test/bug242_csv_roundtrip_test.zbr "$OUT/control_bug242_csv_roundtrip_test.txt" "$WT/test/bug242_csv_roundtrip_test_prog.v"
compare v_csv_test "$WT" test/v_csv_test.zbr "$OUT/control_v_csv_test.txt" "$WT/test/v_csv_test_prog.v"
compare gh159_csv_empty_field_test "$WT" test/gh159_csv_empty_field_test.zbr "$OUT/control_gh159_csv_empty_field_test.txt" "$WT/test/gh159_csv_empty_field_test_prog.v"
csv_bad=""
grep -q "zcsv_parse(" "$WT/test/v_csv_test_prog.v" 2>/dev/null || csv_bad="$csv_bad parse-is-not-the-runtime's-zcsv_parse"
grep -q "new_zcsv_writer()" "$WT/test/v_csv_test_prog.v" 2>/dev/null || csv_bad="$csv_bad CsvWriter()-is-not-the-runtime's-new_zcsv_writer"
# (the control saw the cases: a quoted field with a comma and a doubled quote, a line feed
# kept inside quotes, a writer that quotes what needs it and ends a row CR LF)
grep -qF '"he said ""hi""",z => 1x2 [he said "hi"|z]' "$OUT/control_v_csv_test.txt" 2>/dev/null || csv_bad="$csv_bad NO-CONTROL(the-Zig-route-does-not-read-a-doubled-quote)"
grep -qF '"two<LF>lines",z => 1x2 [two<LF>lines|z]' "$OUT/control_v_csv_test.txt" 2>/dev/null || csv_bad="$csv_bad NO-CONTROL(the-Zig-route-does-not-keep-a-line-feed-inside-quotes)"
grep -qF 'one row: [plain,"with,comma","with ""quote""","two<LF>lines","cr<CR>here",, spaced <CR><LF>]' "$OUT/control_v_csv_test.txt" 2>/dev/null || csv_bad="$csv_bad NO-CONTROL(the-Zig-route's-writer-does-not-quote-as-the-fixture-expects)"
grep -qF "one writer under two names and through a parameter: [x,y<CR><LF>1,2<CR><LF>x,y<CR><LF>] same true" "$OUT/control_v_csv_test.txt" 2>/dev/null || csv_bad="$csv_bad NO-CONTROL(the-Zig-route's-writer-is-not-one-writer-under-two-names)"
grep -qF "a,<LF>b => 2x2 [a|][b]" "$OUT/control_v_csv_test.txt" 2>/dev/null || csv_bad="$csv_bad NO-CONTROL(the-Zig-route-loses-an-empty-field-before-a-line's-end)"
grep -qF '"ab"c,d => 1x2 [abc|d]' "$OUT/control_v_csv_test.txt" 2>/dev/null || csv_bad="$csv_bad NO-CONTROL(the-Zig-route-does-not-join-text-after-a-closing-quote-to-its-field)"
if [ -n "$csv_bad" ]; then echo "csv: FAILED --$csv_bad"; fail=1
else echo "csv: ok -- Csv.parse and CsvWriter go through the runtime, and the rows read and the text written are the Zig route's"; fi
echo "── a runtime value as text (2026-12-23) ──"
# rtext: print, a hole and toString() of a UriResult or a SysRunResult were V's own dump of
# the runtime's struct (ZUriResult{ and a field a line; Option(ZUriResult{...}) for the
# optional Uri.parse returns), under "nothing refused". Held: test/v_runtime_text_test.zbr
# prints the same lines on both routes (the value, the optional as nil or the value, a hole,
# toString(), an element of a printed list and map). The text of a runtime HANDLE (a
# CsvTable, a CsvWriter, a StringBuilder) is the runtime's own record on the Zig route and
# was V's dump of another on this one: test/v_runtime_handle_text_test.zbr (a StringBuilder,
# whose text is its text on the Zig route since GH-161) must be refused once by name, and
# nothing written. A CsvTable's and a CsvWriter's text are refused by the front end on both
# routes since GH-161, so they left the handle program. NO-CONTROL when the Zig route does not
# print the lines the comparison stands on, or does not run the handle program.
compare v_runtime_text_test "$WT" test/v_runtime_text_test.zbr "$OUT/control_v_runtime_text_test.txt" "$WT/test/v_runtime_text_test_prog.v"
rows=$((rows + 1))
rtext_bad=""
grep -q "zshow_uri(" "$WT/test/v_runtime_text_test_prog.v" 2>/dev/null || rtext_bad="$rtext_bad a-UriResult's-text-is-not-the-runtime's-zshow_uri"
grep -q "zshow_run(" "$WT/test/v_runtime_text_test_prog.v" 2>/dev/null || rtext_bad="$rtext_bad a-SysRunResult's-text-is-not-the-runtime's-zshow_run"
grep -qF 'a hole: UriResult{scheme: "http", host: "host", path: "/a/b", query: "x=1&y=2", port: 8080} and after' "$OUT/control_v_runtime_text_test.txt" 2>/dev/null || rtext_bad="$rtext_bad NO-CONTROL(the-Zig-route-does-not-print-a-UriResult-in-a-hole-as-the-fixture-has-it)"
grep -qF 'refused: nil' "$OUT/control_v_runtime_text_test.txt" 2>/dev/null || rtext_bad="$rtext_bad NO-CONTROL(the-Zig-route-does-not-print-a-nil-UriResult-as-nil)"
grep -qF 'a hole: SysRunResult{exit_code: 0, stdout: "from the child' "$OUT/control_v_runtime_text_test.txt" 2>/dev/null || rtext_bad="$rtext_bad NO-CONTROL(the-Zig-route-does-not-print-a-SysRunResult-in-a-hole-as-the-fixture-has-it)"
cp "$WT/test/v_runtime_handle_text_test.zbr" "$OUT/rtext_handle.zbr"; rm -f "$OUT/rtext_handle.v" "$OUT/rtext_handle.exe"
(cd "$OUT" && "$ZEBRA" rtext_handle.zbr > "$OUT/rtext_handle_zig.txt" 2> "$OUT/rtext_handle_zig_err.txt"); rtext_zig_rc=$?
(cd "$OUT" && "$ZEBRA" --target v rtext_handle.zbr > "$OUT/rtext_handle_emit.txt" 2>&1); rtext_rc=$?
[ "$rtext_zig_rc" = 0 ] && grep -qF "v_runtime_handle_text_test: ran" "$OUT/rtext_handle_zig.txt" || rtext_bad="$rtext_bad NO-CONTROL(the-handle-program-does-not-run-on-the-Zig-route:-exit-$rtext_zig_rc)"
if [ "$rtext_rc" = 0 ] || [ -f "$OUT/rtext_handle.v" ]; then rtext_bad="$rtext_bad a-program-that-prints-runtime-handles-was-emitted(exit-$rtext_rc)"; fi
for rtext_h in StringBuilder; do
  [ "$(refusal_lines "$OUT/rtext_handle_emit.txt" | grep -c "^    the text of a $rtext_h (print, a ")" = 1 ] || rtext_bad="$rtext_bad the-text-of-a-$rtext_h-is-not-refused-once-by-name"
done
[ "$(refusal_lines "$OUT/rtext_handle_emit.txt" | grep -vc '^    the text of a ')" = 0 ] || rtext_bad="$rtext_bad the-handle-program-is-refused-for-something-else:$(refusal_lines "$OUT/rtext_handle_emit.txt" | grep -v '^    the text of a ' | head -1 | cut -c1-80 | tr ' ' '-')"
if [ -n "$rtext_bad" ]; then echo "runtime text: FAILED --$rtext_bad"; fail=1
else echo "runtime text: ok -- a UriResult and a SysRunResult print as on the Zig route (value, optional, hole, toString, container); a StringBuilder is refused by name where its text is asked for (a CsvTable and a CsvWriter by the front end, both routes)"; fi
echo "── HttpResponse: a value the program builds (2026-12-23) ──"
# resp: HttpResponse.ok / .notFound / .err / .new and the bare HttpResponse(status, text)
# were written as calls on a name V does not know, under "nothing refused" (the struct sat
# in the runtime's http section with an i64 status). Held: test/v_http_response_test.zbr
# and test/bug250_httpresponse_ctor_test.zbr print the same lines on both routes
# (test/csv_test.zbr, the third program this unblocked, reads test/texts/MAR.csv by a path
# from the repository's root, which the V side of a compare does not run in: it is held by
# the corpus sweep, not here); a program that only BUILDS responses imports no net.http; a run-time status
# outside 100..599 dies on both routes in the Zig route's words, which name the call since GH-162
# (2026-12-25; until then it was the uint16 conversion's trap, and a constant one is the checker's to
# refuse now), and never prints its SURVIVED line: four of them, two that a uint16 does not hold and two
# that it does (99, 600: the ones a runtime that only checked the conversion would let through); and so
# does the PRODUCT of two statuses, which does not fit a uint16 (the field's
# type is the checker's, not an i64; it was a sum of two 40000s until a status had a range); .headers (no Zebra type spells it) and the text of a response are refused
# by name. NO-CONTROL when the Zig route does not print the fixture's lines or does not
# trap.
compare v_http_response_test "$WT" test/v_http_response_test.zbr "$OUT/control_v_http_response_test.txt" "$WT/test/v_http_response_test_prog.v"
compare bug250_httpresponse_ctor_test "$WT" test/bug250_httpresponse_ctor_test.zbr "$OUT/control_bug250_httpresponse_ctor_test.txt" "$WT/test/bug250_httpresponse_ctor_test_prog.v"
compare gh162_http_status_test "$WT" test/gh162_http_status_test.zbr "$OUT/control_gh162_http_status_test.txt" "$WT/test/gh162_http_status_test_prog.v"
rows=$((rows + 1))
resp_bad=""
grep -q "zresp_new(" "$WT/test/v_http_response_test_prog.v" 2>/dev/null || resp_bad="$resp_bad a-response-is-not-built-by-the-runtime's-zresp_new"
grep -q "\.with_header(" "$WT/test/v_http_response_test_prog.v" 2>/dev/null || resp_bad="$resp_bad withHeader-is-not-the-runtime's-with_header"
if grep -q "^import net\.http" "$WT/test/v_http_response_test_prog.v" 2>/dev/null; then resp_bad="$resp_bad a-program-that-only-builds-responses-imports-net.http"; fi
grep -qxF 'notFound(): 404 [Not Found]' "$OUT/control_v_http_response_test.txt" 2>/dev/null || resp_bad="$resp_bad NO-CONTROL(the-Zig-route-does-not-give-notFound()-its-default-text)"
grep -qxF 'the first, as it was: 200 [body]' "$OUT/control_v_http_response_test.txt" 2>/dev/null || resp_bad="$resp_bad NO-CONTROL(the-Zig-route-does-not-print-the-response-withHeader-was-called-on)"
grep -qxF 'status plus one: 201 true true true' "$OUT/control_v_http_response_test.txt" 2>/dev/null || resp_bad="$resp_bad NO-CONTROL(the-Zig-route-does-not-compute-with-a-status)"
cat > "$OUT/resp_trap_high.zbr" <<'ZBR'
def big(): int
    return 65536

def main()
    print("before")
    var r = HttpResponse.new(big(), "x")
    print("SURVIVED ${r.status}")
ZBR
cat > "$OUT/resp_trap_neg.zbr" <<'ZBR'
def neg(): int
    return 0 - 1

def main()
    print("before")
    var r = HttpResponse(neg(), "x")
    print("SURVIVED ${r.status}")
ZBR
cat > "$OUT/resp_trap_600.zbr" <<'ZBR'
def over(): int
    return 600

def main()
    print("before")
    var r = HttpResponse.new(over(), "x")
    print("SURVIVED ${r.status}")
ZBR
cat > "$OUT/resp_trap_99.zbr" <<'ZBR'
def under(): int
    return 99

def main()
    print("before")
    var r = HttpResponse(under(), "x")
    print("SURVIVED ${r.status}")
ZBR
cat > "$OUT/resp_trap_sum.zbr" <<'ZBR'
def top(): int
    return 599

def main()
    var r = HttpResponse.new(top(), "x").withHeader("A", "b")
    print("before")
    var w = r.status * r.status
    print("SURVIVED ${w}")
ZBR
for resp_t in resp_trap_high resp_trap_neg resp_trap_600 resp_trap_99 resp_trap_sum; do
  case "$resp_t" in
    resp_trap_high) resp_msg="HttpResponse.new: 65536 is not an HTTP status (100..599)" ;;
    resp_trap_neg)  resp_msg="HttpResponse.new: -1 is not an HTTP status (100..599)" ;;
    resp_trap_600)  resp_msg="HttpResponse.new: 600 is not an HTTP status (100..599)" ;;
    resp_trap_99)   resp_msg="HttpResponse.new: 99 is not an HTTP status (100..599)" ;;
    *)              resp_msg="integer overflow" ;;
  esac
  rm -f "$OUT/$resp_t.v"
  (cd "$OUT" && "$ZEBRA" "$resp_t.zbr" > "$OUT/${resp_t}_zig_out.txt" 2> "$OUT/${resp_t}_zig_err.txt" < /dev/null); resp_zrc=$?
  (cd "$OUT" && "$ZEBRA" --target v "$resp_t.zbr" > "$OUT/${resp_t}_emit.txt" 2>&1)
  (cd "$OUT" && "$V" -gc none -enable-globals run "$resp_t.v" > "$OUT/${resp_t}_v_out.txt" 2> "$OUT/${resp_t}_v_err.txt" < /dev/null); resp_vrc=$?
  if [ "$resp_zrc" = 0 ] || ! grep -qxF "before" "$OUT/${resp_t}_zig_out.txt" || grep -q "SURVIVED" "$OUT/${resp_t}_zig_out.txt" || ! grep -qF "$resp_msg" "$OUT/${resp_t}_zig_err.txt"; then resp_bad="$resp_bad NO-CONTROL($resp_t:-the-Zig-route-does-not-trap-as-the-row-has-it,-exit-$resp_zrc)"; fi
  if [ "$resp_vrc" = 0 ] || ! grep -qxF "before" "$OUT/${resp_t}_v_out.txt" || grep -q "SURVIVED" "$OUT/${resp_t}_v_out.txt" || ! grep -qF "$resp_msg" "$OUT/${resp_t}_v_err.txt"; then resp_bad="$resp_bad $resp_t:-the-V-route-does-not-trap-in-the-Zig-route's-words(exit-$resp_vrc)"; fi
done
cat > "$OUT/resp_refuse.zbr" <<'ZBR'
def main()
    var r = HttpResponse.ok("x").withHeader("A", "b")
    print(r.headers)
    print(r)
ZBR
rm -f "$OUT/resp_refuse.v"
(cd "$OUT" && "$ZEBRA" --target v resp_refuse.zbr > "$OUT/resp_refuse_emit.txt" 2>&1); resp_rc=$?
if [ "$resp_rc" = 0 ] || [ -f "$OUT/resp_refuse.v" ]; then resp_bad="$resp_bad a-program-that-reads-headers-and-prints-a-response-was-emitted(exit-$resp_rc)"; fi
[ "$(refusal_lines "$OUT/resp_refuse_emit.txt" | grep -c "^    HttpResponse\.headers (a response's fields are status and text")" = 1 ] || resp_bad="$resp_bad .headers-is-not-refused-once-by-name"
[ "$(refusal_lines "$OUT/resp_refuse_emit.txt" | grep -c "^    the text of a HttpResponse (print, a ")" = 1 ] || resp_bad="$resp_bad the-text-of-a-response-is-not-refused-once-by-name"
[ "$(refusal_lines "$OUT/resp_refuse_emit.txt" | wc -l)" = 2 ] || resp_bad="$resp_bad the-refusing-program-has-$(refusal_lines "$OUT/resp_refuse_emit.txt" | wc -l)-refusals-not-two"
if [ -n "$resp_bad" ]; then echo "http response: FAILED --$resp_bad"; fail=1
else echo "http response: ok -- the constructors, the bare constructor, withHeader and the two fields are the Zig route's; no net.http for a program that only builds responses; a run-time status outside 100..599 stops by the call's name on both routes, and a product of two statuses traps as a uint16; .headers and a response's text are refused by name"; fi
echo "── Shell.run: standard output, then standard error (2026-12-23) ──"
# shell: any use of Shell was refused on the V route ("the V runtime has no Shell yet").
# Held: test/shell_test.zbr, test/bug245_shell_process_run_test.zbr and
# test/v_shell_test.zbr print the same lines on both routes. The third is what an
# implementation could get wrong and still pass the first two: the two streams joined
# standard output first (not as they were written), a command that exits with 3 still
# answering, a quoted argument reaching the interpreter as the Zig route passes it.
compare shell_test "$WT" test/shell_test.zbr "$OUT/control_shell_test.txt" "$WT/test/shell_test_prog.v"
compare bug245_shell_process_run_test "$WT" test/bug245_shell_process_run_test.zbr "$OUT/control_bug245_shell_process_run_test.txt" "$WT/test/bug245_shell_process_run_test_prog.v"
compare v_shell_test "$WT" test/v_shell_test.zbr "$OUT/control_v_shell_test.txt" "$WT/test/v_shell_test_prog.v"
sh_bad=""
grep -q "zshell_run(" "$WT/test/v_shell_test_prog.v" 2>/dev/null || sh_bad="$sh_bad run-is-not-the-runtime's-zshell_run"
# (the control saw the cases: both streams came back, the error line after the output lines)
grep -qE "^three lines, the error line last: \[one\|three\|two ?\|\]$" "$OUT/control_v_shell_test.txt" 2>/dev/null || sh_bad="$sh_bad NO-CONTROL(the-Zig-route-does-not-answer-standard-output-then-standard-error)"
if [ -n "$sh_bad" ]; then echo "shell: FAILED --$sh_bad"; fail=1
else echo "shell: ok -- Shell.run goes through the runtime and answers standard output then standard error, as the Zig route does"; fi
echo "── Log: the same lines on the same streams (2026-12-23) ──"
# log: any use of Log was refused on the V route ("the V runtime has no Log yet"). Held:
# test/log_test.zbr, test/log_json_test.zbr and test/v_log_test.zbr print the same standard
# output on both routes, and -- what compare does not read -- the same lines on standard
# error: the first line (the default stream), a stamped line and every Log.json line, with
# the digits of the stamps masked and the two routes' stamps within five minutes of each
# other (the same clock, not a local one). NO-CONTROL when the Zig route's standard error
# reads as fewer than six such lines.
# Log.setFile with a path: both routes append Log.json's lines to the file and copy them to
# standard error (the Zig route since torial/zebra-language#158; the V runtime was written to
# what the Zig runtime meant). Held twice: test/gh158_log_set_file_test.zbr prints the same
# lines on both routes, and the V side by its own output (the lines appended and copied to
# standard error, a second setFile on the same path cutting nothing, setFile("") letting the
# file go).
# A level or a stream WORD (zebra-language#156): a literal one is mapped where the call is
# written ("error" is "err"), one held in a variable when the program runs
# (test/gh156_log_word_var_test.zbr, the same lines on both routes); a word that is no level
# stops the program naming it, on both routes in the same words
# (test/gh156_log_level_unknown_run_test.zbr); a LITERAL that is no level or no stream is the
# checker's refusal on the V route too, and no V file is written.
compare log_test "$WT" test/log_test.zbr "$OUT/control_log_test.txt" "$WT/test/log_test_prog.v"
compare log_json_test "$WT" test/log_json_test.zbr "$OUT/control_log_json_test.txt" "$WT/test/log_json_test_prog.v"
compare v_log_test "$WT" test/v_log_test.zbr "$OUT/control_v_log_test.txt" "$WT/test/v_log_test_prog.v"
compare gh158_log_set_file_test "$WT" test/gh158_log_set_file_test.zbr "$OUT/control_gh158_log_set_file_test.txt" "$WT/test/gh158_log_set_file_test_prog.v"
compare gh156_log_word_var_test "$WT" test/gh156_log_word_var_test.zbr "$OUT/control_gh156_log_word_var_test.txt" "$WT/test/gh156_log_word_var_test_prog.v"
log_bad=""
log_lines() { grep -a -E '^(\[[A-Z]+ *( [0-9]+)?\] |\{"ts":[0-9]+,)' "$1" | tr -d '\r'; }
log_mask() { sed -E 's/^(\[[A-Z]+ +)[0-9]+\]/\1N]/; s/^\{"ts":[0-9]+,/{"ts":N,/'; }
log_zig=$(log_lines "$OUT/v_log_test_zig_err.txt" | log_mask)
log_v=$(log_lines "$OUT/v_log_test_v_err.txt" | log_mask)
[ "$(printf '%s\n' "$log_zig" | grep -c .)" -ge 6 ] || log_bad="$log_bad NO-CONTROL(the-Zig-route's-standard-error-reads-as-$(printf '%s\n' "$log_zig" | grep -c .)-log-lines-not-six)"
printf '%s\n' "$log_zig" | grep -qxF '[INFO  N] stamped' || log_bad="$log_bad NO-CONTROL(the-Zig-route-wrote-no-stamped-line)"
[ "$log_zig" = "$log_v" ] || log_bad="$log_bad the-lines-on-standard-error-differ($(printf '%s\n' "$log_v" | head -2 | tr '\n' '|' | tr ' ' '_' | cut -c1-90))"
log_tz=$(log_lines "$OUT/v_log_test_zig_err.txt" | sed -n -E 's/^\[INFO +([0-9]+)\] stamped$/\1/p' | head -1)
log_tv=$(log_lines "$OUT/v_log_test_v_err.txt" | sed -n -E 's/^\[INFO +([0-9]+)\] stamped$/\1/p' | head -1)
if [ -n "$log_tz" ] && [ -n "$log_tv" ]; then
  log_dt=$((log_tv - log_tz)); [ "$log_dt" -lt 0 ] && log_dt=$((0 - log_dt))
  [ "$log_dt" -le 300 ] || log_bad="$log_bad the-two-routes'-stamps-are-${log_dt}-seconds-apart"
else log_bad="$log_bad a-stamp-could-not-be-read(zig:${log_tz:-none},v:${log_tv:-none})"; fi
grep -q "zlog_set_level(0)" "$WT/test/v_log_test_prog.v" 2>/dev/null || log_bad="$log_bad the-level-word-is-not-its-number-in-the-V-file"
{ grep -q "zlog_set_level(zlog_level_named(" "$WT/test/v_log_test_prog.v" && grep -q "zlog_set_output_stderr(zlog_output_named(" "$WT/test/v_log_test_prog.v"; } 2>/dev/null || log_bad="$log_bad a-held-word-is-not-mapped-by-the-runtime-in-the-V-file"
{ grep -qxF '[ERR  ] shown under a held error' "$OUT/control_v_log_test.txt" && grep -qxF '[DEBUG] shown under a held debug' "$OUT/control_v_log_test.txt" && ! grep -q 'not shown' "$OUT/control_v_log_test.txt"; } 2>/dev/null || log_bad="$log_bad NO-CONTROL(the-Zig-route-does-not-read-a-held-level-word)"
rm -f "$OUT/lg_file.v" "$OUT/scratch/lg_file_tmp.jsonl"
cat > "$OUT/lg_file.zbr" <<'ZBR'
def main()
    var path: str = "lg_file_tmp.jsonl"
    Log.setLevel("err")
    Log.setFile(path)
    print("made at once: ${File.exists(path)}")
    Log.json("info", "one", "")
    Log.info("never to the file")
    Log.setFile("")
    Log.json("info", "let go: standard error only", "")
    Log.setFile(path)
    Log.json("warn", "two", "k=v")
    Log.setFile("")
    var lines: List(str) = File.readLines(path)
    for line in lines
        if line.len > 0
            var at: int = line.indexOf(",\"level\"")
            print(line.substring(at, line.len))
    File.delete(path)
ZBR
printf 'made at once: true\n,"level":"info","msg":"one"}\n,"level":"warn","msg":"two","data":"k=v"}\n' > "$OUT/lg_file_want.txt"
(cd "$OUT" && "$ZEBRA" --target v lg_file.zbr > "$OUT/lg_file_emit.txt" 2>&1)
if [ -f "$OUT/lg_file.v" ]; then
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/lg_file.v" > "$OUT/lg_file_v_out.txt" 2> "$OUT/lg_file_v_err.txt")
  tr -d '\r' < "$OUT/lg_file_v_out.txt" | diff -q - "$OUT/lg_file_want.txt" > /dev/null || log_bad="$log_bad the-file-does-not-hold-the-two-json-lines($(head -3 "$OUT/lg_file_v_out.txt" | tr '\n' '|' | tr ' ' '_' | cut -c1-90))"
  [ "$(log_lines "$OUT/lg_file_v_err.txt" | grep -c '^{"ts":')" = 3 ] || log_bad="$log_bad the-three-json-lines-are-not-all-on-standard-error"
else log_bad="$log_bad the-setFile-program-is-refused($(refusal_lines "$OUT/lg_file_emit.txt" | head -1 | cut -c1-80 | tr ' ' '_'))"; fi
# (the control saw the cases: the word in a variable moved the level and the stream)
{ grep -qF 'shown at warn' "$OUT/control_gh156_log_word_var_test.txt" && grep -qF 'shown at error' "$OUT/control_gh156_log_word_var_test.txt" && ! grep -q 'hidden' "$OUT/control_gh156_log_word_var_test.txt"; } 2>/dev/null || log_bad="$log_bad NO-CONTROL(the-Zig-route-does-not-print-the-two-shown-lines-on-standard-output-and-hide-the-two-hidden-ones)"
# the word that is no level: both routes stop, in the same words, before the next line
(cd "$WT" && "$ZEBRA" test/gh156_log_level_unknown_run_test.zbr > "$OUT/lg_unknown_zig_out.txt" 2> "$OUT/lg_unknown_zig_err.txt"); lg_unk_zrc=$?
rm -f "$WT/test/gh156_log_level_unknown_run_test_prog.v"
(cd "$WT" && "$ZEBRA" --target v test/gh156_log_level_unknown_run_test.zbr > "$OUT/lg_unknown_emit.txt" 2>&1)
lg_unk_z=$(grep -a -o "Log.setLevel: 'loud' is not a level.*" "$OUT/lg_unknown_zig_err.txt" | head -1 | tr -d '\r')
{ [ "$lg_unk_zrc" != 0 ] && [ -n "$lg_unk_z" ] && ! grep -q unreached "$OUT/lg_unknown_zig_out.txt"; } || log_bad="$log_bad NO-CONTROL(the-Zig-route-does-not-stop-on-a-level-word-that-is-no-level)"
if [ -f "$WT/test/gh156_log_level_unknown_run_test_prog.v" ]; then
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$WT/test/gh156_log_level_unknown_run_test_prog.v" > "$OUT/lg_unknown_v_out.txt" 2> "$OUT/lg_unknown_v_err.txt"); lg_unk_vrc=$?
  lg_unk_v=$(grep -a -o "Log.setLevel: 'loud' is not a level.*" "$OUT/lg_unknown_v_err.txt" | head -1 | tr -d '\r')
  { [ "$lg_unk_vrc" != 0 ] && [ "$lg_unk_v" = "$lg_unk_z" ] && ! grep -q unreached "$OUT/lg_unknown_v_out.txt"; } || log_bad="$log_bad a-level-word-that-is-no-level-does-not-stop-the-V-program-in-the-Zig-route's-words(exit-${lg_unk_vrc},v:$(printf '%s' "$lg_unk_v" | tr ' ' '_' | cut -c1-60))"
else log_bad="$log_bad the-unknown-level-program-is-refused($(refusal_lines "$OUT/lg_unknown_emit.txt" | head -1 | cut -c1-80 | tr ' ' '_'))"; fi
# a LITERAL that is no level or no stream: the checker's refusal on the V route too, and no V file
for lg_f in gh156_log_level_word_fail:"'loud' is not a level" gh156_log_output_word_fail:"'stdot' is not a stream"; do
  lg_n=${lg_f%%:*}; lg_w=${lg_f#*:}
  rm -f "$WT/test/fail_fixtures/${lg_n}.v" "$WT/test/fail_fixtures/${lg_n}_prog.v"
  (cd "$WT" && "$ZEBRA" --target v "test/fail_fixtures/${lg_n}.zbr" > "$OUT/${lg_n}_emit.txt" 2>&1); lg_rc=$?
  { [ "$lg_rc" != 0 ] && grep -qF "error: $lg_w" "$OUT/${lg_n}_emit.txt" && [ ! -f "$WT/test/fail_fixtures/${lg_n}.v" ] && [ ! -f "$WT/test/fail_fixtures/${lg_n}_prog.v" ]; } || log_bad="$log_bad ${lg_n}-is-not-refused-by-the-checker-on-the-V-route(exit-${lg_rc})"
done
if [ -n "$log_bad" ]; then echo "log: FAILED --$log_bad"; fail=1
else echo "log: ok -- the lines on standard error are the same on both routes with the stamps masked (and ${log_dt} s apart); on the V side a set file holds its json lines and standard error has them too; a set file's lines and a level or a stream word held in a variable are the Zig route's (gh158, gh156); a word that is no level stops both routes in the same words; a literal that is no level or no stream is the checker's refusal and no V file is written"; fi
echo "── Regex: the same engine, the same answers (2026-12-24) ──"
# regex: any use of Regex was refused on the V route ("the V runtime has no Regex yet",
# "the type Regex"). The V runtime's engine is the Zig runtime's Thompson NFA read line by
# line (V's own regex module is another dialect with other answers, so none of it is
# used): the same parser, the same two simulations, bytes and not runes. Held: the corpus's
# regex programs print the same lines on both routes, and so does test/v_regex_test.zbr,
# about a hundred patterns where two engines could part (which alternative wins, what a
# lazy quantifier leaves, an empty loop iteration, a group's number under a counted
# repeat, classes, word and line edges, the flags, `{` without a number, bytes past 127,
# and what findAll, split and replace do with an empty match), every method on each.
compare regex_test "$WT" test/regex_test.zbr "$OUT/control_regex_test.txt" "$WT/test/regex_test_prog.v"
compare regex_groups_test "$WT" test/regex_groups_test.zbr "$OUT/control_regex_groups_test.txt" "$WT/test/regex_groups_test_prog.v"
compare regex_flags_test "$WT" test/regex_flags_test.zbr "$OUT/control_regex_flags_test.txt" "$WT/test/regex_flags_test_prog.v"
compare regex_anchors_test "$WT" test/regex_anchors_test.zbr "$OUT/control_regex_anchors_test.txt" "$WT/test/regex_anchors_test_prog.v"
compare raw_string_test "$WT" test/raw_string_test.zbr "$OUT/control_raw_string_test.txt" "$WT/test/raw_string_test_prog.v"
compare bug014_regex_priority_test "$WT" test/bug014_regex_priority_test.zbr "$OUT/control_bug014_regex_priority_test.txt" "$WT/test/bug014_regex_priority_test_prog.v"
compare bug309_regex_oom_test "$WT" test/bug309_regex_oom_test.zbr "$OUT/control_bug309_regex_oom_test.txt" "$WT/test/bug309_regex_oom_test_prog.v"
compare bug416_regex_split_test "$WT" test/bug416_regex_split_test.zbr "$OUT/control_bug416_regex_split_test.txt" "$WT/test/bug416_regex_split_test_prog.v"
compare bug530_regex_groups_nil_test "$WT" test/bug530_regex_groups_nil_test.zbr "$OUT/control_bug530_regex_groups_nil_test.txt" "$WT/test/bug530_regex_groups_nil_test_prog.v"
compare bug531_chain_runtime_recv_test "$WT" test/bug531_chain_runtime_recv_test.zbr "$OUT/control_bug531_chain_runtime_recv_test.txt" "$WT/test/bug531_chain_runtime_recv_test_prog.v"
compare bug532_regex_test_method_test "$WT" test/bug532_regex_test_method_test.zbr "$OUT/control_bug532_regex_test_method_test.txt" "$WT/test/bug532_regex_test_method_test_prog.v"
# (GH-164, 2026-12-25: an empty match keeps the byte it steps over and the end of the input is
# tried; an empty alternative is the empty string. The Zig runtime's fix and this runtime's,
# the test's expected values from Python.)
compare gh164_regex_empty_match_test "$WT" test/gh164_regex_empty_match_test.zbr "$OUT/control_gh164_regex_empty_match_test.txt" "$WT/test/gh164_regex_empty_match_test_prog.v"
compare v_regex_test "$WT" test/v_regex_test.zbr "$OUT/control_v_regex_test.txt" "$WT/test/v_regex_test_prog.v"
rows=$((rows + 1))
rx_bad=""
grep -q "zregex_compile(" "$WT/test/v_regex_test_prog.v" 2>/dev/null || rx_bad="$rx_bad compile-is-not-the-runtime's-zregex_compile"
grep -q "zregex_groups(" "$WT/test/v_regex_test_prog.v" 2>/dev/null || rx_bad="$rx_bad groups-is-not-the-runtime's-zregex_groups"
grep -q "import regex" "$WT/test/v_regex_test_prog.v" 2>/dev/null && rx_bad="$rx_bad the-program-imports-V's-own-regex-module"
# (the control saw the cases)
# (since GH-164, 2026-12-25, findAll and replace try the end of the input, keep the byte an empty match
# steps over and, after an empty match, try the match at the same place that consumes something: `all
# [aa||b|]` and `sub [____]`, which are Python's ['aa', '', 'b', ''] and '____'; this line had `[aa|]` and
# `[__]` before. The second line is the pattern that parts "the first by priority that consumes something"
# from "the longest": Python's ['', 'a', '', 'a', ''].)
grep -qxF '/(a|b??)+/ on [aab]: match true test true find [aa] all [aa||b|] split [|b] sub [____] groups <>' "$OUT/control_v_regex_test.txt" 2>/dev/null || rx_bad="$rx_bad NO-CONTROL(an empty loop iteration)"
grep -qF '/a??a??/ on [aa]: match true test true find [] all [|a||a|] split [aa] sub [_____]' "$OUT/control_v_regex_test.txt" 2>/dev/null || rx_bad="$rx_bad NO-CONTROL(after-an-empty-match-the-first-by-priority-that-consumes-something)"
grep -qxF '/abc/i on [xAbCx]: match false test true find [AbC] all [AbC] split [x|x] sub [x_x] groups ' "$OUT/control_v_regex_test.txt" 2>/dev/null || rx_bad="$rx_bad NO-CONTROL(the i flag)"
grep -qxF '/(a)?(b)/ on [b]: match true test true find [b] all [b] split [|] sub [_] groups -,<b>' "$OUT/control_v_regex_test.txt" 2>/dev/null || rx_bad="$rx_bad NO-CONTROL(a group that took no part is nil)"
grep -qxF 'len 3 count 3 whole ["a", nil, "b"]' "$OUT/control_v_regex_test.txt" 2>/dev/null || rx_bad="$rx_bad NO-CONTROL(the list groups returns, printed)"
grep -qxF 'same true other false empty false' "$OUT/control_v_regex_test.txt" 2>/dev/null || rx_bad="$rx_bad NO-CONTROL(two groups lists compared)"
# The list groups returns holds optionals, which V's generics cannot carry as a type
# argument: it is the runtime's ZOptList, with what is read of such a list. Another List
# method on it, and a declared List(str?) to keep it in, are refused by name and nothing
# is written (test/v_regex_groups_refused_test.zbr, which runs on the Zig route).
cp "$WT/test/v_regex_groups_refused_test.zbr" "$OUT/rx_refused.zbr"; rm -f "$OUT/rx_refused.v"
(cd "$OUT" && "$ZEBRA" rx_refused.zbr > "$OUT/rx_refused_zig.txt" 2> "$OUT/rx_refused_zig_err.txt"); rx_zig_rc=$?
(cd "$OUT" && "$ZEBRA" --target v rx_refused.zbr > "$OUT/rx_refused_emit.txt" 2>&1); rx_rc=$?
[ "$rx_zig_rc" = 0 ] && grep -qF "v_regex_groups_refused_test: ran 0 2" "$OUT/rx_refused_zig.txt" || rx_bad="$rx_bad NO-CONTROL(the-refused-program-does-not-run-on-the-Zig-route:-exit-$rx_zig_rc)"
if [ "$rx_rc" = 0 ] || [ -f "$OUT/rx_refused.v" ]; then rx_bad="$rx_bad a-program-that-changes-a-groups-list-was-emitted(exit-$rx_rc)"; fi
for rx_m in ".add with 1 argument(s) on the list Regex.groups returns" ".clear with 0 argument(s) on the list Regex.groups returns" "a List of an optional (?string)"; do
  [ "$(refusal_lines "$OUT/rx_refused_emit.txt" | grep -cF "    $rx_m")" = 1 ] || rx_bad="$rx_bad not-refused-once-by-name:$(echo "$rx_m" | cut -c1-40 | tr ' ' '-')"
done
[ "$(refusal_lines "$OUT/rx_refused_emit.txt" | wc -l)" = 3 ] || rx_bad="$rx_bad the-refused-program-has-other-refusals"
grep -q "new_zstring_builder().build()" "$WT/test/bug531_chain_runtime_recv_test_prog.v" 2>/dev/null || rx_bad="$rx_bad a-builder-made-in-place-is-not-read-by-build()"
if [ -n "$rx_bad" ]; then echo "regex: FAILED --$rx_bad"; fail=1
else echo "regex: ok -- Regex goes through the runtime's own engine, every pattern of the fixture answers as the Zig route's does, and the list groups returns is read as there and refused by name where it would be changed"; fi
echo "── Reflect and Progress: answered where the program is written (2026-12-25) ──"
# reflect: Reflect and Progress were refused on the V route by their names. Reflect is
# answered where the program is written, from the class's declaration (its name, its
# fields in the order declared, their types as written), where the Zig route looks an
# object's type tag up in three tables; the value asked about is still evaluated, and
# hostKind evaluates nothing (the kind of the static type). A progress bar draws on a
# terminal's standard error and nowhere else, as std.Progress does. Held: the corpus's
# programs and test/v_reflect_test.zbr print the same lines on both routes. An instance
# of a generic class is named by the spelling agreed on 2026-12-23 (GH-154: `Pair(str,
# int)`), which the Zig route does not print yet ("unknown"): held on the V route alone
# against the lines wanted, and when the Zig route prints them these lines belong in the
# compared fixture. Refused by name with nothing written (test/v_reflect_refused_test.zbr,
# which runs on the Zig route): hostKind of a function value, the fields of an instance
# of a generic class, the text of a bar. NO-CONTROL when the Zig route does not print
# the lines the comparison stands on, or does not run the refused program.
compare v_reflect_test "$WT" test/v_reflect_test.zbr "$OUT/control_v_reflect_test.txt" "$WT/test/v_reflect_test_prog.v"
compare reflect_test "$WT" test/reflect_test.zbr "$OUT/control_reflect_test.txt" "$WT/test/reflect_test_prog.v"
compare hostkind_test "$WT" test/hostkind_test.zbr "$OUT/control_hostkind_test.txt" "$WT/test/hostkind_test_prog.v"
compare bug090_reflect_fieldnames_test "$WT" test/bug090_reflect_fieldnames_test.zbr "$OUT/control_bug090_reflect_fieldnames_test.txt" "$WT/test/bug090_reflect_fieldnames_test_prog.v"
compare progress_test "$WT" test/progress_test.zbr "$OUT/control_progress_test.txt" "$WT/test/progress_test_prog.v"
compare bug241_progress_io_test "$WT" test/bug241_progress_io_test.zbr "$OUT/control_bug241_progress_io_test.txt" "$WT/test/bug241_progress_io_test_prog.v"
# (GH-163, 2026-12-25: an interface value answers with the class it holds)
compare gh163_reflect_lookup_test "$WT" test/gh163_reflect_lookup_test.zbr "$OUT/control_gh163_reflect_lookup_test.txt" "$WT/test/gh163_reflect_lookup_test_prog.v"
rows=$((rows + 1))
rf_bad=""
grep -q "zreflect_str(" "$WT/test/v_reflect_test_prog.v" 2>/dev/null || rf_bad="$rf_bad className-is-not-written-through-zreflect_str"
grep -q "zreflect_list(" "$WT/test/v_reflect_test_prog.v" 2>/dev/null || rf_bad="$rf_bad the-field-lists-are-not-written-through-zreflect_list"
grep -q "fn (zr_v Shape) string { if zr_v is Square { return 'Square' }; if zr_v is Dot { return 'Dot' }; return 'unknown' }(" "$WT/test/v_reflect_test_prog.v" 2>/dev/null || rf_bad="$rf_bad an-interface-value's-class-is-not-asked-of-each-class-that-implements-it,-in-the-order-declared"
for rf_l in 'Square:side;tag;:int;?str;' 'Dot::' 'name: Square then Dot' 'made: 4'; do
  grep -qxF "$rf_l" "$OUT/control_v_reflect_test.txt" 2>/dev/null || rf_bad="$rf_bad NO-CONTROL(the-Zig-route-does-not-print:$(echo "$rf_l" | tr ' ' '_'))"
done
grep -q "new_zprogress_bar(" "$WT/test/v_reflect_test_prog.v" 2>/dev/null || rf_bad="$rf_bad a-bar-is-not-the-runtime's-new_zprogress_bar"
grep -qxF 'types: int;float;?str;List(str);HashMap(str, List(int));int;bool;' "$OUT/control_v_reflect_test.txt" 2>/dev/null || rf_bad="$rf_bad NO-CONTROL(the-field-types-as-written)"
grep -qxF 'made: 2 fields 7' "$OUT/control_v_reflect_test.txt" 2>/dev/null || rf_bad="$rf_bad NO-CONTROL(the-value-asked-about-is-evaluated)"
grep -qxF 'optional nil and one that holds a value nil' "$OUT/control_v_reflect_test.txt" 2>/dev/null || rf_bad="$rf_bad NO-CONTROL(an-optional's-kind-is-its-type's)"
grep -qxF 'char int' "$OUT/control_v_reflect_test.txt" 2>/dev/null || rf_bad="$rf_bad NO-CONTROL(a-char-is-an-int-to-hostKind)"
# (a bar draws on a terminal only: the label must be in neither run's standard error here)
grep -q "v_reflect_bar_label" "$OUT/v_reflect_test_v_err.txt" 2>/dev/null && rf_bad="$rf_bad a-bar-drew-on-a-standard-error-that-is-no-terminal"
grep -q "v_reflect_bar_label" "$OUT/v_reflect_test_zig_err.txt" 2>/dev/null && rf_bad="$rf_bad NO-CONTROL(the-Zig-route-draws-a-bar-off-a-terminal)"
[ -f "$OUT/v_reflect_test_v_err.txt" ] || rf_bad="$rf_bad the-V-run-of-the-fixture-left-no-standard-error-file"
rm -f "$OUT/rf_vonly.v" "$OUT/rf_refused.v"
cat > "$OUT/rf_vonly.zbr" <<'ZBR'
class Crate(T)
    var count: int
    var items: List(T)

class Pair(A, B)
    var left: int

var made = 0

def makeCrate(): Crate(str)
    made = made + 1
    return Crate(str)()

def main()
    print("name: " + Reflect.className(Crate(int)()))
    print("name: " + Reflect.className(Pair(str, int)()))
    print("name: " + Reflect.className(Crate(Crate(int))()))
    print("name: " + Reflect.className(makeCrate()) + " made ${made}")
    print("kind: " + Reflect.hostKind(Crate(int)()))
ZBR
cat > "$OUT/rf_vonly_want.txt" <<'TXT'
name: Crate(int)
name: Pair(str, int)
name: Crate(Crate(int))
name: Crate(str) made 1
kind: ref
TXT
(cd "$OUT" && "$ZEBRA" --target v rf_vonly.zbr > "$OUT/rf_vonly_emit.txt" 2>&1)
if [ -f "$OUT/rf_vonly.v" ]; then
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/rf_vonly.v" > "$OUT/rf_vonly_v_out.txt" 2> "$OUT/rf_vonly_v_err.txt")
  diff -q "$OUT/rf_vonly_v_out.txt" "$OUT/rf_vonly_want.txt" > /dev/null || rf_bad="$rf_bad an-instance-of-a-generic-class-is-not-named-by-the-agreed-spelling($(head -2 "$OUT/rf_vonly_v_out.txt" | tr '\n' '|' | cut -c1-60 | tr ' ' '_'))"
else rf_bad="$rf_bad the-generic-instance-program-is-refused($(refusal_lines "$OUT/rf_vonly_emit.txt" | head -1 | cut -c1-80 | tr ' ' '_'))"; fi
cp "$WT/test/v_reflect_refused_test.zbr" "$OUT/rf_refused.zbr"
(cd "$OUT" && "$ZEBRA" rf_refused.zbr > "$OUT/rf_refused_zig.txt" 2> "$OUT/rf_refused_zig_err.txt"); rf_zig_rc=$?
(cd "$OUT" && "$ZEBRA" --target v rf_refused.zbr > "$OUT/rf_refused_emit.txt" 2>&1); rf_rc=$?
[ "$rf_zig_rc" = 0 ] && grep -qF "v_reflect_refused_test: ran Plain 4" "$OUT/rf_refused_zig.txt" || rf_bad="$rf_bad NO-CONTROL(the-refused-program-does-not-run-on-the-Zig-route:-exit-$rf_zig_rc)"
if [ "$rf_rc" = 0 ] || [ -f "$OUT/rf_refused.v" ]; then rf_bad="$rf_bad the-refused-program-was-emitted(exit-$rf_rc)"; fi
for rf_m in "Reflect.fieldNames of an instance of a generic class (Crate(int))" "Reflect.fieldTypes of an instance of a generic class (Crate(int))"; do
  [ "$(refusal_lines "$OUT/rf_refused_emit.txt" | grep -cF "    $rf_m")" = 1 ] || rf_bad="$rf_bad not-refused-once-by-name:$(echo "$rf_m" | cut -c1-44 | tr ' ' '-')"
done
# (a function value twice: one whose type the emitter does not know, one of a function type)
[ "$(refusal_lines "$OUT/rf_refused_emit.txt" | grep -cF "    Reflect.hostKind of a value whose type the emitter does not know, or of a function value")" = 2 ] || rf_bad="$rf_bad hostKind-of-a-function-value-is-not-refused-at-both-places"
# (the text of a ProgressBar was the fifth until the checker refused it for both routes on 2026-12-25)
[ "$(refusal_lines "$OUT/rf_refused_emit.txt" | wc -l)" = 4 ] || rf_bad="$rf_bad the-refused-program-has-other-refusals"
if [ -n "$rf_bad" ]; then echo "reflect: FAILED --$rf_bad"; fail=1
else echo "reflect: ok -- Reflect answers as the Zig route does for a class of the program and names an instance of a generic class by the agreed spelling; a progress bar draws nothing off a terminal; what the route cannot answer is refused by name"; fi
echo "── Uri.parse: the same parts and the same refusals as std.Uri (2026-12-23) ──"
# uri: any use of Uri was refused on the V route ("the V runtime has no Uri yet"). The Zig
# route's parser is Zig's std.Uri.parse; the V runtime's zuri_parse is that function read
# line by line (V's net.urllib decodes, and refuses other texts). Held: test/uri_test.zbr
# and test/v_uri_test.zbr print the same lines on both routes -- the second is fifty-odd
# texts where two parsers could part ways (which `@` ends the user's part, which `:` begins
# the port, a bracketed address, a port's sign, underscores and sixteen bits, an empty
# authority, no scheme, a host of 254 and of 255 bytes). The control is the PINNED zig's
# std: under Zig 0.16 two of those texts answer otherwise (the first `@`, no host limit).
compare uri_test "$WT" test/uri_test.zbr "$OUT/control_uri_test.txt" "$WT/test/uri_test_prog.v"
compare v_uri_test "$WT" test/v_uri_test.zbr "$OUT/control_v_uri_test.txt" "$WT/test/v_uri_test_prog.v"
uri_bad=""
grep -q "zuri_parse(" "$WT/test/uri_test_prog.v" 2>/dev/null || uri_bad="$uri_bad parse-is-not-the-runtime's-zuri_parse"
# (the control saw the cases: a refused text, a port with an underscore, the last `@`)
grep -qxF "http://h:8_0/ => http|h|/||80" "$OUT/control_v_uri_test.txt" 2>/dev/null || uri_bad="$uri_bad NO-CONTROL(the-Zig-route-does-not-print-the-underscored-port-as-80)"
grep -qxF "http://a@b@c:9/ => http|c|/||9" "$OUT/control_v_uri_test.txt" 2>/dev/null || uri_bad="$uri_bad NO-CONTROL(the-Zig-route-does-not-end-the-user's-part-at-the-last-at-sign:-is-the-zig-the-pinned-one)"
grep -qxF "255: nil" "$OUT/control_v_uri_test.txt" 2>/dev/null || uri_bad="$uri_bad NO-CONTROL(the-Zig-route-does-not-refuse-a-host-of-255-bytes)"
if [ -n "$uri_bad" ]; then echo "uri: FAILED --$uri_bad"; fail=1
else echo "uri: ok -- Uri.parse goes through the runtime, and every text of the fixture splits or is refused as the pinned std.Uri does it"; fi
echo "── Mime: the two tables are the Zig runtime's (2026-12-23) ──"
# mime: any use of Mime was refused on the V route ("the V runtime has no Mime yet").
# Held: test/mime_test.zbr and test/v_mime_test.zbr (every pair of both tables by name,
# and what the tables do not hold: another letter case, no dot, the empty text, a type
# with no extension) print the same lines on both routes. The fixture names the pairs it
# was written with, so a pair ADDED to one runtime alone would pass it: the two tables are
# also read from both files and must be the same pairs (NO-CONTROL when either reads as
# fewer than twenty and fifteen, which is fewer than either has ever held).
compare mime_test "$WT" test/mime_test.zbr "$OUT/control_mime_test.txt" "$WT/test/mime_test_prog.v"
compare v_mime_test "$WT" test/v_mime_test.zbr "$OUT/control_v_mime_test.txt" "$WT/test/v_mime_test_prog.v"
mime_bad=""
mime_zig_from=$(sed -n '/^pub fn _mime_from_ext(/,/^pub fn _mime_to_ext(/p' "$WT/selfhost/stdlib_preamble.zig" | grep -oE '\.\{ "[^"]+", +"[^"]+" *\}' | sed -E 's/\.\{ "([^"]+)", +"([^"]+)" *\}/\1 \2/' | LC_ALL=C sort)
mime_zig_to=$(sed -n '/^pub fn _mime_to_ext(/,/^pub const TimerHandle/p' "$WT/selfhost/stdlib_preamble.zig" | grep -oE '\.\{ "[^"]+", +"[^"]+" *\}' | sed -E 's/\.\{ "([^"]+)", +"([^"]+)" *\}/\1 \2/' | LC_ALL=C sort)
mime_v_from=$(sed -n '/^pub fn zmime_from_ext(/,/^}/p' "$WT/selfhost/zebra_rt.v" | grep -oE "'[^']+' \{ '[^']+' \}" | sed -E "s/'([^']+)' \{ '([^']+)' \}/\1 \2/" | LC_ALL=C sort)
mime_v_to=$(sed -n '/^pub fn zmime_to_ext(/,/^}/p' "$WT/selfhost/zebra_rt.v" | grep -oE "'[^']+' \{ '[^']+' \}" | sed -E "s/'([^']+)' \{ '([^']+)' \}/\1 \2/" | LC_ALL=C sort)
[ "$(printf '%s\n' "$mime_zig_from" | grep -c .)" -ge 20 ] || mime_bad="$mime_bad NO-CONTROL(the-Zig-runtime's-fromExt-table-reads-as-$(printf '%s\n' "$mime_zig_from" | grep -c .)-pairs)"
[ "$(printf '%s\n' "$mime_zig_to" | grep -c .)" -ge 15 ] || mime_bad="$mime_bad NO-CONTROL(the-Zig-runtime's-toExt-table-reads-as-$(printf '%s\n' "$mime_zig_to" | grep -c .)-pairs)"
[ "$(printf '%s\n' "$mime_v_from" | grep -c .)" -ge 20 ] || mime_bad="$mime_bad NO-CONTROL(the-V-runtime's-fromExt-table-reads-as-$(printf '%s\n' "$mime_v_from" | grep -c .)-pairs)"
[ "$(printf '%s\n' "$mime_v_to" | grep -c .)" -ge 15 ] || mime_bad="$mime_bad NO-CONTROL(the-V-runtime's-toExt-table-reads-as-$(printf '%s\n' "$mime_v_to" | grep -c .)-pairs)"
[ "$mime_zig_from" = "$mime_v_from" ] || mime_bad="$mime_bad the-two-runtimes'-fromExt-tables-differ"
[ "$mime_zig_to" = "$mime_v_to" ] || mime_bad="$mime_bad the-two-runtimes'-toExt-tables-differ"
grep -q "zmime_from_ext('.png')" "$WT/test/mime_test_prog.v" 2>/dev/null || mime_bad="$mime_bad fromExt-is-not-the-runtime's-zmime_from_ext"
grep -q "zmime_to_ext('image/png')" "$WT/test/mime_test_prog.v" 2>/dev/null || mime_bad="$mime_bad toExt-is-not-the-runtime's-zmime_to_ext"
if [ -n "$mime_bad" ]; then echo "mime: FAILED --$mime_bad"; fail=1
else echo "mime: ok -- fromExt and toExt go through the runtime, and both tables are the same pairs in the two runtimes ($(printf '%s\n' "$mime_v_from" | grep -c .) and $(printf '%s\n' "$mime_v_to" | grep -c .))"; fi
echo "── enum values are ordered by declared position, a backed enum too (2026-12-23) ──"
# v_enum_order: `<` `<=` `>` `>=` on two values of an enum, a bare sort of a List of them
# and a comparator over them go by the position each value is declared at -- for a backed
# enum too, whose values here are 5, 1, 3 (by value the answers are other ones). On the V
# route a comparison was V's own error ("only `==` and `!=` are defined on `enum`") under
# "nothing refused", a bare sort was refused, and a backed enum was refused whole. Beside
# the fixture: an extern def taking a BACKED enum passes its declared value on both routes
# (llabs of the value 7); one taking an enum with no base is refused by name (the Zig
# route's own compiler refuses it; V would pass the position); a CHAIN of enum comparisons
# is refused by name (the Zig route runs it: the control).
compare v_enum_order_test "$WT" test/v_enum_order_test.zbr "$OUT/control_v_enum_order_test.txt" "$WT/test/v_enum_order_test_prog.v"
en_bad=""
rm -f "$OUT/en_ext.v" "$OUT/en_extp.v" "$OUT/en_chain.v"
printf 'enum Mode(int)\n    off = 0\n    high = 7\n\nextern def llabs(n: Mode): int64\n\ndef main()\n    print(llabs(Mode.high))\n' > "$OUT/en_ext.zbr"
printf 'enum Lvl\n    low\n    mid\n    top\n\nextern def llabs(n: Lvl): int64\n\ndef main()\n    print(llabs(Lvl.top))\n' > "$OUT/en_extp.zbr"
printf 'enum Color\n    red\n    green\n    blue\n\ndef main()\n    var g = Color.green\n    print(Color.red < g < Color.blue, Color.blue < g < Color.red)\n' > "$OUT/en_chain.zbr"
(cd "$OUT" && "$ZEBRA" en_ext.zbr > en_ext_zig_out.txt 2> en_ext_zig_err.txt)
grep -qxF '7' "$OUT/en_ext_zig_out.txt" || en_bad="$en_bad NO-CONTROL(the-Zig-route-does-not-pass-a-backed-enum's-value-to-an-extern)"
(cd "$OUT" && "$ZEBRA" en_chain.zbr > en_chain_zig_out.txt 2> en_chain_zig_err.txt)
grep -qxF 'true false' "$OUT/en_chain_zig_out.txt" || en_bad="$en_bad NO-CONTROL(the-Zig-route-does-not-run-the-chain-of-enum-comparisons)"
(cd "$OUT" && "$ZEBRA" -c en_extp.zbr > en_extp_c.txt 2>&1) || en_bad="$en_bad NO-CONTROL(the-extern-with-an-unbacked-enum-does-not-pass--c)"
(cd "$OUT" && "$ZEBRA" --target v en_ext.zbr > en_ext_emit.txt 2>&1)
(cd "$OUT" && "$ZEBRA" --target v en_extp.zbr > en_extp_emit.txt 2>&1); en_prc=$?
(cd "$OUT" && "$ZEBRA" --target v en_chain.zbr > en_chain_emit.txt 2>&1); en_crc=$?
if [ -f "$OUT/en_ext.v" ]; then
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/en_ext.v" > "$OUT/en_ext_v_out.txt" 2> "$OUT/en_ext_v_err.txt")
  grep -qxF '7' "$OUT/en_ext_v_out.txt" || en_bad="$en_bad a-backed-enum-does-not-reach-an-extern-as-its-declared-value($(head -1 "$OUT/en_ext_v_out.txt" | cut -c1-40 | tr ' ' '_'))"
else en_bad="$en_bad the-extern-with-a-backed-enum-is-refused($(refusal_lines "$OUT/en_ext_emit.txt" | head -1 | cut -c1-80 | tr ' ' '_'))"; fi
{ [ "$en_prc" != 0 ] && [ ! -f "$OUT/en_extp.v" ] && [ "$(refusal_lines "$OUT/en_extp_emit.txt" | grep -cF 'the enum type Lvl, which has no base type')" = 1 ]; } || en_bad="$en_bad an-extern-with-an-unbacked-enum-is-not-refused-by-name"
{ [ "$en_crc" != 0 ] && [ ! -f "$OUT/en_chain.v" ] && [ "$(refusal_lines "$OUT/en_chain_emit.txt" | grep -cF 'a chained comparison of enum values')" -ge 1 ]; } || en_bad="$en_bad a-chain-of-enum-comparisons-is-not-refused-by-name"
{ grep -q '^enum Pri as i64 {$' "$WT/test/v_enum_order_test_prog.v" && grep -qx '	hi = 5' "$WT/test/v_enum_order_test_prog.v"; } 2>/dev/null || en_bad="$en_bad a-backed-enum-is-not-written-with-its-declared-values"
if [ -n "$en_bad" ]; then echo "enum-order: FAILED --$en_bad"; fail=1
else echo "enum-order: ok -- a backed enum keeps its declared values and reaches an extern as one (7 on both routes); an extern with an unbacked enum and a chain of enum comparisons are refused by name"; fi
echo "── File, Dir and sys calls that were mapped and never compared (2026-12-23) ──"
# v_fs_more: File.copy / isDir / listDir, Dir.list / walk, sys.cwd / setenv / selfExe /
# writeStdout. Each had a mapping on the V route and no program that ran it on both routes
# (the list came from setting every `Namespace.method` the emitter maps against the
# fixtures of this script and the census's identical programs). All nine agree; this
# keeps them so.
compare v_fs_more_test "$WT" test/v_fs_more_test.zbr "$OUT/control_v_fs_more_test.txt" "$WT/test/v_fs_more_test_prog.v"
echo "── generic defs: one plain def per instance the program names (2026-12-23) ──"
# v_generic_defs: `def name(T)(x: T): T` called `name(int)(42)` is one plain def per instance
# (identity_int, identity_str, ...), by the rewrite that makes a generic class one plain
# class per instance; a def no call names is written nowhere. The declaration was written
# `fn identity(x T) T`, which V does not take (a build failure for any program that only
# DECLARED one), and the call was refused.
compare v_generic_defs_test "$WT" test/v_generic_defs_test.zbr "$OUT/control_v_generic_defs_test.txt" "$WT/test/v_generic_defs_test_prog.v"
gd_bad=""
gd_v="$WT/test/v_generic_defs_test_prog.v"
grep -q "^fn identity_int(" "$gd_v" || gd_bad="$gd_bad no-identity_int"
grep -q "^fn pair_up_int_str(" "$gd_v" || gd_bad="$gd_bad no-two-parameter-instance"
grep -q "^fn unused" "$gd_v" && gd_bad="$gd_bad an-unnamed-generic-def-was-written"
grep -q "(def unused has type parameters and the program names no instance of it" "$gd_v" || gd_bad="$gd_bad the-dropped-def-is-not-said"
grep -q "^fn [a-z_]*(x T) T" "$gd_v" && gd_bad="$gd_bad a-type-parameter-reached-V"
if [ -n "$gd_bad" ]; then echo "generic-defs: FAILED --$gd_bad"; fail=1
else echo "generic-defs: ok -- one def per instance, the unnamed one written nowhere and said"; fi
rows=$((rows + 1))
echo "── an inline function type, and a call through a function value (2026-12-23) ──"
# v_fn_type: `def(P): R` written where a type stands (a parameter, a result, a typed local, a
# field, a List's element, a HashMap's value, nested, with no result) is V's own anonymous
# function type; it was refused ("a type the subset does not spell"). A call through a value
# of one, or of a named sig, has its result's type (it had none: a float so given was shown
# by V's own rules), and `adder(2)(40)`, a call on a call's result, is written.
compare v_fn_type_test "$WT" test/v_fn_type_test.zbr "$OUT/control_v_fn_type_test.txt" "$WT/test/v_fn_type_test_prog.v"
echo "── a literal takes the type of its place (2026-12-23) ──"
# v_place_literal: `[]` and the bare `List()` / `HashMap()` as a return value, an argument,
# a named field of a constructor and assigned to a field take the place's type. Outside a
# typed var and a field's default they were refused ("a list literal without an element
# type", "an untyped HashMap() where the emitter does not know the target's type").
compare v_place_literal_test "$WT" test/v_place_literal_test.zbr "$OUT/control_v_place_literal_test.txt" "$WT/test/v_place_literal_test_prog.v"
echo "── the rest of Math (2026-12-22) ──"
# v_math_more: the Math functions and constants beside the first set (hyperbolic, cbrt,
# log1p, expm1, hypot, lerp, toRadians / toDegrees, gcd / lcm, wrap, isPowerOfTwo,
# popcount / clz / ctz, isNaN / isInf; E, TAU, PHI, SQRT2, LN2, LN10, INF, NAN).
compare v_math_more_test "$WT" test/v_math_more_test.zbr "$OUT/control_v_math_more_test.txt" "$WT/test/v_math_more_test_prog.v"
# GH-157: popcount / clz / ctz read an int as its 64-bit two's-complement pattern (a negative
# stopped this route until 2026-12-23). The seat's test, and the sized and unsigned arguments
# beside it: an int8 -1 is 64 bits set, a uint8 255 is 8, the largest uint is all 64.
compare gh157_bitcount_negative_test "$WT" test/gh157_bitcount_negative_test.zbr "$OUT/control_gh157_bitcount_negative_test.txt" "$WT/test/gh157_bitcount_negative_test_prog.v"
compare v_bitcount_test "$WT" test/v_bitcount_test.zbr "$OUT/control_v_bitcount_test.txt" "$WT/test/v_bitcount_test_prog.v"
bc_bad=""
# (the control saw the cases: the pattern counted, a narrower value widened with its sign)
grep -qxF "64 0 0" "$OUT/control_gh157_bitcount_negative_test.txt" 2>/dev/null || bc_bad="$bc_bad NO-CONTROL(the-Zig-route-does-not-count-minus-one-as-64-bits)"
grep -qxF "int8 -1: 64 0 0" "$OUT/control_v_bitcount_test.txt" 2>/dev/null || bc_bad="$bc_bad NO-CONTROL(the-Zig-route-does-not-widen-an-int8-with-its-sign)"
grep -qxF "uint max: 64 0 0" "$OUT/control_v_bitcount_test.txt" 2>/dev/null || bc_bad="$bc_bad NO-CONTROL(the-Zig-route-does-not-take-the-largest-uint)"
if [ -n "$bc_bad" ]; then echo "bitcount: FAILED --$bc_bad"; fail=1
else echo "bitcount: ok -- the Zig route counts the 64-bit pattern of a negative, a sized and an unsigned argument, and the fixtures above compare the V route with it"; fi
echo "── the exact part of Math (2026-12-22) ──"
# v_math_exact: the Math functions QUICKSTART calls exact give the same double on both
# routes (400 arguments a function, folded into a hash a function; watched red with lerp
# written as two roundings: only the lerp line changes).
compare v_math_exact_test "$WT" test/v_math_exact_test.zbr "$OUT/control_v_math_exact_test.txt" "$WT/test/v_math_exact_test_prog.v"
echo "── Path, File.size, crc32, xxHash64, Base64 (2026-12-22) ──"
# v_path_hash_b64: Path.ext / isAbsolute / absolute, File.size / isFile / writeLines,
# Hash.crc32 / xxHash64, Base64 (strict decode), and dirname / basename / stem by Zig's
# components (dirname("file.txt") is "", not V's ".").
compare v_path_hash_b64_test "$WT" test/v_path_hash_b64_test.zbr "$OUT/control_v_path_hash_b64_test.txt" "$WT/test/v_path_hash_b64_test_prog.v"
echo "── the DateTime core (2026-12-22) ──"
# v_datetime_core: DateTime.of / fromEpoch / local, the calendar fields, weekday, add*,
# before / after / equals, the intervals, toIso8601, format, == and < (inZone and
# inCalendar have their own section, GH-174).
compare v_datetime_core_test "$WT" test/v_datetime_core_test.zbr "$OUT/control_v_datetime_core_test.txt" "$WT/test/v_datetime_core_test_prog.v"
echo "── generic classes: one plain class per instance the program names (2026-12-23) ──"
# The V route writes a class with type parameters as one plain class per instance the program
# names (`Stack(int)` as `Stack_int`): the type parameters replaced by the instance's arguments
# all through the signatures and the bodies, before any pass of the emitter runs (the wiki's
# project_v-route-generic-classes_2026-12-22; CodeGenV.zbr, GxWalk / gxResolve / GxLower).
# v_generic_instances: every way an instance can be named (an alias, a return type, a class
# argument, an instance of an instance, an optional, a tuple and a list as arguments, and
# Stack(int), which no line of the program writes: Cache(str, int) brings it).
# v_generic_classes: what the rewrite must get right in a body (a constraint, the parameter
# as a type and as an expression, a method that returns another instance of its own class,
# a field's bare-constructor default, instances held by a plain class, `is` with no arguments).
compare v_generic_instances_test "$WT" test/v_generic_instances_test.zbr "$OUT/control_v_generic_instances_test.txt" "$WT/test/v_generic_instances_test_prog.v"
compare v_generic_classes_test "$WT" test/v_generic_classes_test.zbr "$OUT/control_v_generic_classes_test.txt" "$WT/test/v_generic_classes_test_prog.v"
# Held beside them: the V file of the instances test declares exactly the nine instances by
# the names agreed, and nothing for the generic declarations themselves or for the one the
# program never instantiates (which is said in a comment); a static var is each instance's
# own, and a print shows an instance by its Zebra spelling, `Pair(str, int){...}` (a V-only
# program: the Zig route does not build a generic class's static yet, and prints the Zig
# type names -- the open issues #154 and #155); an instance that flattens to a declared name, two
# spellings that flatten alike, a def that names an instance by a type parameter of its own,
# and a generic class named with no arguments are each refused by name; a refusal inside a
# generic class's body names the source line of the DECLARATION (once an instance), never
# line 0 or the line that names the instance. The control is a program with no generic
# class: emitted whole, with no word of this kind.
rows=$((rows + 1))
gi_bad=""
gi_v="$WT/test/v_generic_instances_test_prog.v"
if [ -f "$gi_v" ]; then
  for want in Stack_float Stack_str Stack_Tag Stack_Stack_Tag Stack_Tup_int_str Stack_List_int Stack_int Cache_str_int Holder_Opt_int; do
    n=$(grep -c "^struct $want {\$" "$gi_v")
    [ "$n" = 1 ] || gi_bad="$gi_bad $n-declaration(s)-of-$want-where-one-is-owed"
  done
  n=$(grep -cE '^struct (Stack|Cache|Holder|Unused)[_A-Za-z0-9]* \{$' "$gi_v")
  [ "$n" = 9 ] || gi_bad="$gi_bad $n-classes-written-for-the-generic-declarations-where-the-nine-instances-are-owed"
  n=$(grep -cF '// (class Unused has type parameters and the program names no instance of it: nothing is written for it)' "$gi_v")
  [ "$n" = 1 ] || gi_bad="$gi_bad the-uninstantiated-class-is-not-said-once-in-the-file($n)"
else gi_bad="$gi_bad NO-CONTROL(the-instances-test-left-no-V-file)"; fi
cp "$WT/test/v_destructure_test.zbr" "$OUT/gi_ctl.zbr"; rm -f "$OUT/gi_ctl.v" "$OUT/gi_clash.v" "$OUT/gi_vonly.v" "$OUT/gi_open.v" "$OUT/gi_bare.v" "$OUT/gi_pos.v"
cat > "$OUT/gi_vonly.zbr" <<'ZBR'
class Tally(T)
    static var made: int = 0
    var v: T
    cue init(v: T)
        .v = v
        made = made + 1
    def count(): int
        return made

class Box(T)
    var value: T
    var n: int
    cue init(v: T)
        .value = v
        .n = 2

class Pair(L, R)
    var left: L
    var right: R
    cue init(left: L, right: R)
        .left = left
        .right = right

def main()
    var t1 = Tally(int)(1)
    var t2 = Tally(int)(2)
    var t3 = Tally(str)("x")
    print("statics:", t1.count(), t2.count(), t3.count())
    print(Box(int)(42))
    print(Pair(str, int)("a", 1))
    var boxes = List(Box(str))()
    boxes.add(Box(str)("hi"))
    print(boxes)
ZBR
cat > "$OUT/gi_vonly_want.txt" <<'TXT'
statics: 2 2 1
Box(int){value: 42, n: 2}
Pair(str, int){left: "a", right: 1}
[Box(str){value: "hi", n: 2}]
TXT
cat > "$OUT/gi_clash.zbr" <<'ZBR'
class Stack(T)
    var items: List(T)
    cue init()
        .items = List(T)()

class Pair(L, R)
    var n: int
    cue init()
        .n = 0

class Stack_int
    var n: int
    cue init()
        .n = 1

class Tag_Tag
    var n: int
    cue init()
        .n = 2

class Tag
    var n: int
    cue init()
        .n = 3

def main()
    var a = Stack(int)()
    var b = Stack_int()
    var p = Pair(Tag_Tag, Tag)()
    var q = Pair(Tag, Tag_Tag)()
    print(a.items.count(), b.n, p.n, q.n)
ZBR
cat > "$OUT/gi_open.zbr" <<'ZBR'
class Stack(T)
    var items: List(T)
    cue init()
        .items = List(T)()
    def size(): int
        return .items.count()

class Maker
    def none(U)(x: U): Stack(U)?
        return nil

def main()
    var s = Stack(int)()
    var m = Maker()
    print(s.size(), m.none(int)(3) == nil)
ZBR
cat > "$OUT/gi_bare.zbr" <<'ZBR'
class Stack(T)
    var items: List(T)
    cue init()
        .items = List(T)()
    def size(): int
        return .items.count()

def mk(): Stack(int)
    return Stack(int)()

def main()
    print(mk() is Stack)
    var s: Stack = mk()
    print(s.size())
ZBR
cat > "$OUT/gi_pos.zbr" <<'ZBR'
def same(U)(x: U): U
    return x

class Box(T)
    var value: T
    cue init(v: T)
        .value = v
    def plus(n: int): int
        return "x{}".format(n).len + n

def main()
    var a = Box(int)(1)
    var b = Box(str)("x")
    print(a.plus(2), b.plus(3))
ZBR
(cd "$OUT" && "$ZEBRA" --target v gi_ctl.zbr > "$OUT/gi_ctl_emit.txt" 2>&1); gi_ctl_rc=$?
(cd "$OUT" && "$ZEBRA" --target v gi_pos.zbr > "$OUT/gi_pos_emit.txt" 2>&1); gi_pos_rc=$?
(cd "$OUT" && "$ZEBRA" --target v gi_vonly.zbr > "$OUT/gi_vonly_emit.txt" 2>&1)
(cd "$OUT" && "$ZEBRA" --target v gi_clash.zbr > "$OUT/gi_clash_emit.txt" 2>&1); gi_clash_rc=$?
(cd "$OUT" && "$ZEBRA" --target v gi_open.zbr > "$OUT/gi_open_emit.txt" 2>&1); gi_open_rc=$?
(cd "$OUT" && "$ZEBRA" --target v gi_bare.zbr > "$OUT/gi_bare_emit.txt" 2>&1); gi_bare_rc=$?
for gi_p in gi_clash gi_open gi_bare gi_pos; do
  (cd "$OUT" && "$ZEBRA" -c "$gi_p.zbr" > "$OUT/${gi_p}_c.txt" 2>&1) || gi_bad="$gi_bad NO-CONTROL($gi_p-does-not-pass--c)"
done
{ [ "$gi_ctl_rc" = 0 ] && [ -f "$OUT/gi_ctl.v" ] && ! grep -q 'type parameters\|generic instances\|names a type parameter' "$OUT/gi_ctl_emit.txt"; } || gi_bad="$gi_bad NO-CONTROL(a-program-with-no-generic-class-was-not-emitted-whole-and-silent)"
if [ -f "$OUT/gi_vonly.v" ]; then
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/gi_vonly.v" > "$OUT/gi_vonly_v_out.txt" 2> "$OUT/gi_vonly_v_err.txt")
  diff -q "$OUT/gi_vonly_v_out.txt" "$OUT/gi_vonly_want.txt" > /dev/null || gi_bad="$gi_bad a-static-is-not-each-instance's-own-or-an-instance-is-not-printed-by-its-Zebra-spelling($(head -2 "$OUT/gi_vonly_v_out.txt" | tr '\n' '|' | cut -c1-70 | tr ' ' '_')$(grep -m1 error "$OUT/gi_vonly_v_err.txt" | cut -c1-80 | tr ' ' '_'))"
else gi_bad="$gi_bad the-statics-and-printing-program-is-refused($(refusal_lines "$OUT/gi_vonly_emit.txt" | head -1 | cut -c1-80 | tr ' ' '_'))"; fi
{ [ "$gi_clash_rc" != 0 ] && [ ! -f "$OUT/gi_clash.v" ]; } || gi_bad="$gi_bad the-clash-program-was-emitted"
refusal_lines "$OUT/gi_clash_emit.txt" | grep -qF 'generic instances: Stack(int) flattens to Stack_int, a name the program declares' || gi_bad="$gi_bad a-declared-name-taken-by-an-instance-is-not-refused-by-name"
refusal_lines "$OUT/gi_clash_emit.txt" | grep -qF 'generic instances: Pair(Tag_Tag,Tag) and Pair(Tag,Tag_Tag) both flatten to the V name Pair_Tag_Tag_Tag' || gi_bad="$gi_bad two-spellings-under-one-V-name-are-not-refused-by-name"
{ [ "$gi_open_rc" != 0 ] && [ ! -f "$OUT/gi_open.v" ] && [ "$(refusal_lines "$OUT/gi_open_emit.txt" | grep -cF 'the instance Stack(U) names a type parameter nothing here binds')" = 1 ]; } || gi_bad="$gi_bad an-instance-named-by-a-member-def's-own-type-parameter-is-not-refused-once-by-name"
{ [ "$gi_bare_rc" != 0 ] && [ ! -f "$OUT/gi_bare.v" ] && [ "$(refusal_lines "$OUT/gi_bare_emit.txt" | grep -cF 'Stack, which has type parameters, named with no type arguments')" = 1 ] && [ "$(refusal_lines "$OUT/gi_bare_emit.txt" | grep -cF 'on a value that is not a name, where Stack has type parameters')" = 1 ]; } || gi_bad="$gi_bad a-generic-class-named-with-no-arguments-is-not-refused-once-by-name"
# (the refused construct is str.format, which this route has no mapping for and refuses with its line: line 9 of
# the program above. It was Reflect.className until 2026-12-25, when the route gained Reflect and this leg went
# red for having nothing refused: the construct is this leg's instrument, not its subject.)
{ [ "$gi_pos_rc" != 0 ] && [ "$(refusal_lines "$OUT/gi_pos_emit.txt" | wc -l | tr -d ' ')" = 2 ] && [ "$(refusal_lines "$OUT/gi_pos_emit.txt" | grep -cF '(gi_pos.zbr:9)')" = 2 ]; } || gi_bad="$gi_bad a-refusal-inside-a-generic-body-does-not-name-the-declaration's-line-once-an-instance($(refusal_lines "$OUT/gi_pos_emit.txt" | head -1 | cut -c1-70 | tr ' ' '_'))"
if [ -n "$gi_bad" ]; then echo "generic classes: FAILED --$gi_bad"; fail=1
else echo "generic classes: ok -- the instances test's V file declares its nine instances by name and nothing else for them; a static is each instance's own and a print shows the Zebra spelling (V only); a taken name, two spellings under one name, an unbound parameter and a head with no arguments are each refused by name, and a refusal inside a generic body names the declaration's line; a program with no generic class emits whole"; fi
echo "── the list helpers over class objects; sortBy with a comparator (2026-12-22) ──"
# v_list_lambda_refs: any / all / find / filter / map / reduce / sort / sortBy over a list of
# class objects, interface values and lists; sortBy with a comparator.
compare v_list_lambda_refs_test "$WT" test/v_list_lambda_refs_test.zbr "$OUT/control_v_list_lambda_refs_test.txt" "$WT/test/v_list_lambda_refs_test_prog.v"
echo "── destructuring (2026-12-22) ──"
# v_destructure: `var (lo, hi) = f()` and `var {x, y} = p`: the value once, each name a
# local as a plain `var` declares it (`_` skips a position).
compare v_destructure_test "$WT" test/v_destructure_test.zbr "$OUT/control_v_destructure_test.txt" "$WT/test/v_destructure_test_prog.v"
echo "── branch arms with a guard or a struct pattern (2026-12-22) ──"
# v_branch_guard: a branch arm with a guard or a struct pattern, tried in order as ifs
# under a flag (V's match has neither).
compare v_branch_guard_test "$WT" test/v_branch_guard_test.zbr "$OUT/control_v_branch_guard_test.txt" "$WT/test/v_branch_guard_test_prog.v"
# GH-152 (2026-12-23): the five shapes the fixture above held back are in it now (a guard on
# a string arm, a range arm beside a guard, a guard that reads its struct arm's binding, a
# local read only in a guard, an all-returning guarded branch with an else), and the seat's
# own test of the rule is compared too: a bool branch with `on true` and `on false` and no
# else is every value on this route as well (its match was closed with an empty else, and V
# refused the def: "missing return at end of function").
compare gh152_branch_guard_test "$WT" test/gh152_branch_guard_test.zbr "$OUT/control_gh152_branch_guard_test.txt" "$WT/test/gh152_branch_guard_test_prog.v"
bg_bad=""
grep -qxF "HI greeting other" "$OUT/control_v_branch_guard_test.txt" 2>/dev/null || bg_bad="$bg_bad NO-CONTROL(the-Zig-route-does-not-read-a-guard-on-a-string-arm)"
grep -qxF "one two many" "$OUT/control_v_branch_guard_test.txt" 2>/dev/null || bg_bad="$bg_bad NO-CONTROL(the-Zig-route-does-not-build-an-all-returning-guarded-branch)"
if [ -n "$bg_bad" ]; then echo "branch guard: FAILED --$bg_bad"; fail=1
else echo "branch guard: ok -- the Zig route answers the five held-back shapes, and the fixtures above compare the V route with it"; fi
echo "── the static Random stream, seeded (2026-12-22) ──"
# v_random_seeded: after Random.seed(n) the static stream is the Zig route's draw for draw
# (ints, floats, bools, bytes, choice, shuffle, weighted); rng.nextBool / rng.bytes.
compare v_random_seeded_test "$WT" test/v_random_seeded_test.zbr "$OUT/control_v_random_seeded_test.txt" "$WT/test/v_random_seeded_test_prog.v"
echo "── an untyped const is its value's type; Math.clamp of ints; Hash.md5 / sha512 / blake3 / hmac512 (2026-12-18) ──"
# v_untyped_const: `const WIDTH = 60` was V's int, so Math.min(WIDTH, left) did not build.
# v_hashes: digests of fixed inputs, asserted against published vectors and printed; its
# locals named md5 / sha512 / blake3 are the new imports' symbols.
for t in v_untyped_const_test v_hashes_test; do
  compare "$t" "$WT" "test/$t.zbr" "$OUT/control_$t.txt" "$WT/test/${t}_prog.v"
done
echo "── zebra test on the V route: the Zig runner's lines and its exit code (#119; 2026-12-22) ──"
# v_test_runner: `zebra test --target v` emitted the PROGRAM's main until 2026-12-22, so a
# failing test exited 0 (then it was refused by name). One fixture under `zebra test` on both
# routes, whole and under --only: the verdict lines (RUN / PASS / FAIL with its message, the
# count) and the exit code must be the Zig runner's. Its own controls: the whole run must
# FAIL on both routes with the count the fixture states (a runner that passes everything, or
# runs nothing, is not this), the file's main must not have run, and the --only run must be
# shorter than the whole one (a filter that selects everything is no filter).
rows=$((rows + 1))
tr_lines() { grep -E '^(RUN|PASS|FAIL): |^[0-9]+ passed, [0-9]+ failed$' "$1"; }
tr_bad=""
for tr_case in all only; do
  tr_args=""; [ "$tr_case" = only ] && tr_args="--only test_passes,test_raises,Suite.test_last"
  # shellcheck disable=SC2086
  (cd "$WT" && "$ZEBRA" test $tr_args test/v_test_runner_test.zbr > "$OUT/tr_${tr_case}_zig_out.txt" 2> "$OUT/tr_${tr_case}_zig_err.txt"); tr_zrc=$?
  rm -rf "$OUT/tr_$tr_case"; mkdir -p "$OUT/tr_$tr_case"
  # shellcheck disable=SC2086
  (cd "$WT" && "$ZEBRA" test --target v $tr_args --output-dir "$OUT/tr_$tr_case" test/v_test_runner_test.zbr > "$OUT/tr_${tr_case}_emit.txt" 2>&1)
  tr_v=$(ls "$OUT/tr_$tr_case"/*.v 2>/dev/null | head -1)
  if [ -z "$tr_v" ]; then tr_bad="$tr_bad [$tr_case: nothing emitted: $(grep -m1 -E 'zebra|error' "$OUT/tr_${tr_case}_emit.txt" | cut -c1-120)]"; continue; fi
  if [ "$(refusal_lines "$OUT/tr_${tr_case}_emit.txt" | wc -l)" != 0 ]; then tr_bad="$tr_bad [$tr_case: refused: $(refusal_lines "$OUT/tr_${tr_case}_emit.txt" | head -1 | cut -c1-120)]"; continue; fi
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals -o "$OUT/tr_$tr_case/prog.exe" "$tr_v" > "$OUT/tr_${tr_case}_v_build.txt" 2>&1)
  if [ ! -x "$OUT/tr_$tr_case/prog.exe" ]; then tr_bad="$tr_bad [$tr_case: V did not build it: $(grep -m1 'error' "$OUT/tr_${tr_case}_v_build.txt" | cut -c1-140)]"; continue; fi
  "$OUT/tr_$tr_case/prog.exe" > "$OUT/tr_${tr_case}_v_out.txt" 2> "$OUT/tr_${tr_case}_v_err.txt"; tr_vrc=$?
  tr_lines "$OUT/tr_${tr_case}_zig_err.txt" > "$OUT/tr_${tr_case}_zig_lines.txt"
  tr_lines "$OUT/tr_${tr_case}_v_err.txt" > "$OUT/tr_${tr_case}_v_lines.txt"
  [ -s "$OUT/tr_${tr_case}_zig_lines.txt" ] || { tr_bad="$tr_bad [$tr_case: NO CONTROL, the Zig runner printed no verdict line (exit $tr_zrc)]"; continue; }
  diff -q "$OUT/tr_${tr_case}_zig_lines.txt" "$OUT/tr_${tr_case}_v_lines.txt" > /dev/null || tr_bad="$tr_bad [$tr_case: the lines differ: $(diff "$OUT/tr_${tr_case}_zig_lines.txt" "$OUT/tr_${tr_case}_v_lines.txt" | sed -n 2,3p | tr '\n' ' ' | cut -c1-200)]"
  [ "$tr_zrc" = "$tr_vrc" ] || tr_bad="$tr_bad [$tr_case: exit $tr_vrc on V, $tr_zrc on Zig]"
  grep -q "main ran" "$OUT/tr_${tr_case}_v_out.txt" "$OUT/tr_${tr_case}_zig_out.txt" && tr_bad="$tr_bad [$tr_case: the file's own main ran]"
  if [ "$tr_case" = all ]; then
    [ "$tr_vrc" = 1 ] || tr_bad="$tr_bad [all: the V runner exited $tr_vrc with tests failing (1 is the runner's)]"
    grep -qx "7 passed, 7 failed" "$OUT/tr_all_v_lines.txt" || tr_bad="$tr_bad [all: the count line is not the fixture's 7 passed, 7 failed: $(tail -1 "$OUT/tr_all_v_lines.txt")]"
    "$V" -gc boehm -enable-globals -prod -check "$tr_v" > "$OUT/tr_all_prod.txt" 2>&1 || tr_bad="$tr_bad [all: v -prod -check refuses the runner: $(grep -m1 'error' "$OUT/tr_all_prod.txt" | cut -c1-140)]"
  fi
done
if [ -z "$tr_bad" ] && [ "$(wc -l < "$OUT/tr_only_v_lines.txt")" -ge "$(wc -l < "$OUT/tr_all_v_lines.txt")" ]; then tr_bad=" [--only ran as many lines as the whole run: no filter]"; fi
if [ -z "$tr_bad" ]; then
  echo "test runner: ok -- $(wc -l < "$OUT/tr_all_v_lines.txt") verdict lines whole (7 passed, 7 failed, exit 1) and $(wc -l < "$OUT/tr_only_v_lines.txt") under --only, each the Zig runner's with its exit code; the file's main not run; -prod -check accepts the runner"
else
  echo "test runner: FAILED --$tr_bad"; fail=1
fi
echo "── output claims on the V route (# =>; docs/design/claims_and_contract_coverage.md; 2026-12-27) ──"
# `print(x)  # => text` claims the line a one-argument print writes. Checked under `zebra
# test` and under `--claims`, never in a plain run. Both routes must say the same claim
# lines in the same order with the same exit code, over the fixtures the Zig half's
# cli_check legs use. Its own controls: the run fixture must FAIL with the count it states
# (a checker that holds everything is not this), a plain emission must carry no check at
# all, and the program's own output must be the same with and without the checks.
rows=$((rows + 1))
cl_lines() { grep -E '^(claim |claims:|RUN:|PASS:|FAIL:|[0-9]+ passed)' "$1"; }
# the calls an emission makes to the checker (the runtime's own `fn zr_claim(` is in every program)
cl_calls() { grep -v 'fn zr_claim(' "$1" | grep -c 'zr_claim('; }
cl_bad=""
rm -rf "$OUT/cl"; mkdir -p "$OUT/cl/src"
cp "$WT/test/claims_run_test.zbr" "$WT/test/claims_test_mode_test.zbr" "$OUT/cl/src/"
printf 'def main()\n    print(2)  # => 1\n    sys.exit(0)\n' > "$OUT/cl/src/clexit0.zbr"
printf 'def main()\n    print(1)  # => 1\n    sys.exit(3)\n' > "$OUT/cl/src/clexit3.zbr"
printf 'class App\n    static def main()\n        print(1)  # => 1\n' > "$OUT/cl/src/clclass.zbr"
printf 'def main()\n    print(2)  # => 1\n    raise "boom"\n' > "$OUT/cl/src/clraise.zbr"
printf 'def test_a()\n    print(1)  # => 1\n' > "$OUT/cl/src/clnomain.zbr"
printf 'def main()\n    print(1)\n' > "$OUT/cl/src/clnone.zbr"

# cl_go <name> <file> [zebra args...]: the file on both routes. Leaves
# $OUT/cl/<name>_{zig,v}_{out,err}.txt, cl_zrc, cl_vrc, cl_v (the emitted program); returns 1
# (with the reason added to cl_bad) when the V side could not be built.
cl_go() {
  cl_n=$1; cl_f=$2; shift 2
  (cd "$OUT/cl/src" && "$ZEBRA" "$@" "$cl_f" > "$OUT/cl/${cl_n}_zig_out.txt" 2> "$OUT/cl/${cl_n}_zig_err.txt" < /dev/null); cl_zrc=$?
  rm -rf "$OUT/cl/$cl_n"; mkdir -p "$OUT/cl/$cl_n"
  (cd "$OUT/cl/src" && "$ZEBRA" "$@" --target v --output-dir "$OUT/cl/$cl_n" "$cl_f" > "$OUT/cl/${cl_n}_emit.txt" 2>&1); cl_erc=$?
  cl_v=$(ls "$OUT/cl/$cl_n"/*.v 2>/dev/null | grep -v zebra_rt | head -1)
  if [ "$cl_erc" != 0 ] || [ -z "$cl_v" ]; then cl_bad="$cl_bad [$cl_n: not emitted (exit $cl_erc): $(grep -m1 -E 'zebra|error' "$OUT/cl/${cl_n}_emit.txt" | cut -c1-140)]"; return 1; fi
  if [ "$(refusal_lines "$OUT/cl/${cl_n}_emit.txt" | wc -l)" != 0 ]; then cl_bad="$cl_bad [$cl_n: refused: $(refusal_lines "$OUT/cl/${cl_n}_emit.txt" | head -1 | cut -c1-120)]"; return 1; fi
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals -o "$OUT/cl/$cl_n/prog.exe" "$cl_v" > "$OUT/cl/${cl_n}_v_build.txt" 2>&1)
  if [ ! -x "$OUT/cl/$cl_n/prog.exe" ]; then cl_bad="$cl_bad [$cl_n: V did not build it: $(grep -m1 'error' "$OUT/cl/${cl_n}_v_build.txt" | cut -c1-140)]"; return 1; fi
  "$OUT/cl/$cl_n/prog.exe" > "$OUT/cl/${cl_n}_v_out.txt" 2> "$OUT/cl/${cl_n}_v_err.txt" < /dev/null; cl_vrc=$?
  cl_lines "$OUT/cl/${cl_n}_zig_err.txt" > "$OUT/cl/${cl_n}_zig_lines.txt"
  cl_lines "$OUT/cl/${cl_n}_v_err.txt" > "$OUT/cl/${cl_n}_v_lines.txt"
  return 0
}
# cl_same <name>: the two routes' claim lines and exit codes are the same, and the Zig side said something.
cl_same() {
  [ -s "$OUT/cl/${1}_zig_lines.txt" ] || { cl_bad="$cl_bad [$1: NO CONTROL, the Zig route printed no claim line (exit $cl_zrc)]"; return; }
  diff -q "$OUT/cl/${1}_zig_lines.txt" "$OUT/cl/${1}_v_lines.txt" > /dev/null || cl_bad="$cl_bad [$1: the lines differ: $(diff "$OUT/cl/${1}_zig_lines.txt" "$OUT/cl/${1}_v_lines.txt" | grep -m2 '^[<>]' | tr '\n' ' ' | cut -c1-220)]"
  [ "$cl_zrc" = "$cl_vrc" ] || cl_bad="$cl_bad [$1: exit $cl_vrc on V, $cl_zrc on Zig]"
}

# 1. --claims over the run fixture: a wrong claim, a loop claim failing on one turn, a claim never reached.
if cl_go run claims_run_test.zbr --claims; then
  cl_same run
  [ "$cl_vrc" = 1 ] || cl_bad="$cl_bad [run: exit $cl_vrc on V with claims failed (1 is the rule)]"
  [ "$(tail -1 "$OUT/cl/run_v_lines.txt")" = "claims: 6 checked, 4 held, 2 failed, 1 never reached" ] || cl_bad="$cl_bad [run: the summary is not the fixture's: $(tail -1 "$OUT/cl/run_v_lines.txt")]"
  diff -q "$OUT/cl/run_zig_out.txt" "$OUT/cl/run_v_out.txt" > /dev/null || cl_bad="$cl_bad [run: the program's own output differs between the routes]"
  grep -q 'claims run: done' "$OUT/cl/run_v_out.txt" || cl_bad="$cl_bad [run: a failed claim stopped the program]"
  "$V" -gc boehm -enable-globals -prod -check "$cl_v" > "$OUT/cl/run_prod.txt" 2>&1 || cl_bad="$cl_bad [run: v -prod -check refuses it: $(grep -m1 'error' "$OUT/cl/run_prod.txt" | cut -c1-140)]"
  [ "$(cl_calls "$cl_v")" = 6 ] || cl_bad="$cl_bad [run: NO CONTROL, the --claims emission shows $(cl_calls "$cl_v") claim checks (the fixture has six sites): the plain leg's count of none would mean nothing]"
  cp "$OUT/cl/run_v_out.txt" "$OUT/cl/run_claims_stdout.txt"
fi
# 2. a plain run of the same file: no check emitted, no claim line, exit 0, the same output.
if cl_go plain claims_run_test.zbr; then
  [ "$cl_vrc" = 0 ] && [ "$cl_zrc" = 0 ] || cl_bad="$cl_bad [plain: exit $cl_vrc on V, $cl_zrc on Zig (0 is a plain run's)]"
  [ -s "$OUT/cl/plain_v_lines.txt" ] && cl_bad="$cl_bad [plain: a plain run said a claim line: $(head -1 "$OUT/cl/plain_v_lines.txt")]"
  [ "$(cl_calls "$cl_v")" = 0 ] || cl_bad="$cl_bad [plain: the plain emission carries $(cl_calls "$cl_v") claim check(s)]"
  [ -f "$OUT/cl/run_claims_stdout.txt" ] && { diff -q "$OUT/cl/run_claims_stdout.txt" "$OUT/cl/plain_v_out.txt" > /dev/null || cl_bad="$cl_bad [plain: the output differs from the --claims run's (a check changed what the program prints)]"; }
fi
# 3. zebra test: a claim failing fails the test it ran in; main's claim is no site.
if cl_go tmode claims_test_mode_test.zbr test; then
  cl_same tmode
  [ "$cl_vrc" = 1 ] || cl_bad="$cl_bad [test: exit $cl_vrc on V with tests failing]"
  grep -qx '1 passed, 2 failed' "$OUT/cl/tmode_v_lines.txt" || cl_bad="$cl_bad [test: the count is not the fixture's 1 passed, 2 failed]"
  [ "$(tail -1 "$OUT/cl/tmode_v_lines.txt")" = "claims: 3 checked, 1 held, 2 failed, 0 never reached" ] || cl_bad="$cl_bad [test: the summary is not the fixture's (or not last): $(tail -1 "$OUT/cl/tmode_v_lines.txt")]"
  grep -q 'FAIL: test_assert_and_claim: assert failed' "$OUT/cl/tmode_v_lines.txt" || cl_bad="$cl_bad [test: a test that failed its claim AND returned an error does not give the error as its reason]"
  grep -q 'ran on after the failed claim' "$OUT/cl/tmode_v_out.txt" || cl_bad="$cl_bad [test: a failed claim stopped the test]"
  "$V" -gc boehm -enable-globals -prod -check "$cl_v" > "$OUT/cl/tmode_prod.txt" 2>&1 || cl_bad="$cl_bad [test: v -prod -check refuses the runner: $(grep -m1 'error' "$OUT/cl/tmode_prod.txt" | cut -c1-140)]"
fi
# 4. the exits: sys.exit(0) with a failed claim is 1; a program's own 3 is kept; a class main; an uncaught raise.
if cl_go exit0 clexit0.zbr --claims; then cl_same exit0; [ "$cl_vrc" = 1 ] || cl_bad="$cl_bad [sys.exit(0) with a failed claim exits $cl_vrc on V (1)]"; fi
if cl_go exit3 clexit3.zbr --claims; then cl_same exit3; [ "$cl_vrc" = 3 ] || cl_bad="$cl_bad [sys.exit(3) exits $cl_vrc on V under --claims (3 is kept)]"; fi
if cl_go class clclass.zbr --claims; then cl_same class; [ "$cl_vrc" = 0 ] || cl_bad="$cl_bad [a class main whose claims hold exits $cl_vrc on V]"; fi
if cl_go raise clraise.zbr --claims; then
  cl_same raise
  [ "$cl_vrc" = 1 ] || cl_bad="$cl_bad [an uncaught raise under --claims exits $cl_vrc on V (1)]"
  # the ORDER is the rule here; the raise's own words are row uncaught-raise's (the same on both routes since 2026-12-31).
  cl_ord=$(grep -n -E '^claim failed|boom|^claims:' "$OUT/cl/raise_v_err.txt" | sed -E 's/^[0-9]+:(claim failed|claims:).*/\1/; s/^[0-9]+:.*boom.*/boom/' | tr '\n' ' ')
  [ "$cl_ord" = "claim failed boom claims: " ] || cl_bad="$cl_bad [raise: the order on V is [$cl_ord], not the failure, the message, the summary]"
fi
# 5. the refusals, by name, before anything is built.
for cl_r in "clnomain.zbr:--claims runs the program" "clnone.zbr:has no claim to check"; do
  (cd "$OUT/cl/src" && "$ZEBRA" --claims --target v --output-dir "$OUT/cl/refused" "${cl_r%%:*}" > "$OUT/cl/refused.txt" 2>&1); cl_rrc=$?
  [ "$cl_rrc" = 2 ] && grep -q -- "${cl_r#*:}" "$OUT/cl/refused.txt" || cl_bad="$cl_bad [${cl_r%%:*}: not refused by name with exit 2 on V (exit $cl_rrc: $(head -1 "$OUT/cl/refused.txt" | cut -c1-120))]"
done
# this row's logs sit in their own folder, which the fallback row at the end does not read
cl_fb=$(grep -l 'retrying with' "$OUT"/cl/*_v_build.txt "$OUT"/cl/*_prod.txt 2>/dev/null | head -3 | xargs -r -n1 basename | tr '\n' ' ')
[ -n "$cl_fb" ] && cl_bad="$cl_bad [V retried with its fallback compiler in: $cl_fb]"
if [ -z "$cl_bad" ]; then
  echo "output claims: ok -- $(wc -l < "$OUT/cl/run_v_lines.txt") claim lines under --claims (6 checked, 4 held, 2 failed, 1 never reached, exit 1) and $(wc -l < "$OUT/cl/tmode_v_lines.txt") under zebra test (1 passed, 2 failed), each the Zig route's with its exit; a plain emission carries no check and prints the same; sys.exit, a class main and an uncaught raise keep the rules; two refusals by name"
else
  echo "output claims: FAILED --$cl_bad"; fail=1
fi
echo "── a sig-typed field has a value on the V route (GH-113; 2026-12-19) ──"
# v_fn_field: a sig-typed field without an initializer was a bare `fn` struct field. V notes
# it, later V warns, -prod refuses (the engine's optimised host, for one field). The second
# row reads V's own messages about the emitted file, after proving on a planted file that
# this V says the words at all: a V that says nothing of a bare fn field cannot judge.
compare v_fn_field_test "$WT" test/v_fn_field_test.zbr "$OUT/control_v_fn_field_test.txt" "$WT/test/v_fn_field_test_prog.v"
rows=$((rows + 1))
fnf_words='uninitialized `fn` struct fields'
printf 'type F = fn () string\n\nstruct S {\nmut:\n\tf F\n}\n\nfn main() {\n\ts := S{}\n\t_ = s\n}\n' > "$OUT/fn_field_ctl.v"
(cd "$OUT/scratch" && "$V" -gc none run "$OUT/fn_field_ctl.v" > /dev/null 2> "$OUT/fn_field_ctl_err.txt")
if ! grep -qF "$fnf_words" "$OUT/fn_field_ctl_err.txt"; then
  echo "fn field: NOT JUDGED (this V says nothing of a bare fn field in a planted file: the row cannot see)"; fail=1
elif [ ! -f "$OUT/v_fn_field_test_v_err.txt" ]; then
  echo "fn field: NOT JUDGED (the emitted file was not built: the row above says why)"; fail=1
elif grep -qF "$fnf_words" "$OUT/v_fn_field_test_v_err.txt"; then
  echo "fn field: BARE ($(grep -cF "$fnf_words" "$OUT/v_fn_field_test_v_err.txt") emitted fn field(s) without a value; V -prod refuses them)"
  grep -F "$fnf_words" "$OUT/v_fn_field_test_v_err.txt" | head -3 | cut -c1-120; fail=1
else
  echo "fn field: ok -- V says nothing of an uninitialized fn field in the emitted file (and does of a planted one)"
fi
# ... and the emitted file passes V's check as an OPTIMISED build would see it: -prod makes
# V's warnings errors, which is where a field default V calls unnecessary (`later ?Namer =
# none`, from `var later: Namer? = nil`) is refused. The planted file is the control again:
# its `= none` field must be refused, or this V's -prod check sees nothing.
rows=$((rows + 1))
printf 'struct S {\nmut:\n\ta ?int = none\n}\n\nfn main() {\n\ts := S{}\n\t_ = s\n}\n' > "$OUT/fn_field_prod_ctl.v"
(cd "$OUT/scratch" && "$V" -gc none -prod -check "$OUT/fn_field_prod_ctl.v" > "$OUT/fn_field_prod_ctl.txt" 2>&1); fnf_ctl_rc=$?
if [ "$fnf_ctl_rc" = 0 ] || ! grep -q "unnecessary default value" "$OUT/fn_field_prod_ctl.txt"; then
  echo "fn field -prod: NOT JUDGED (this V's -prod check accepts a planted \`= none\` field default: the row cannot see)"; fail=1
elif [ ! -f "$WT/test/v_fn_field_test_prog.v" ]; then
  echo "fn field -prod: NOT JUDGED (no emitted file)"; fail=1
else
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals -prod -check "$WT/test/v_fn_field_test_prog.v" > "$OUT/fn_field_prod.txt" 2>&1); fnf_rc=$?
  if [ "$fnf_rc" = 0 ]; then echo "fn field -prod: ok -- the emitted file passes V's -prod check (a planted \`= none\` default does not)"
  else echo "fn field -prod: REFUSED (exit $fnf_rc)"; grep -m3 "error:" "$OUT/fn_field_prod.txt" | cut -c1-160; fail=1; fi
fi
echo "── an optional-returning def with a def-level catch builds on the V route (GH-123; 2026-12-22) ──"
# v_opt_catch: the body of such a def is a closure whose errors the catch handles; typed `!?T` it was
# V's "the type must be Option or Result" on a file the emitter called whole. A plain value, nil, a
# value already optional, a raise of its own and a propagated one; int, str and a class; a method.
compare v_opt_catch_test "$WT" test/v_opt_catch_test.zbr "$OUT/control_v_opt_catch_test.txt" "$WT/test/v_opt_catch_test_prog.v"
echo "── require / ensure / invariant are checked on the V route (GH-110; 2026-12-19) ──"
# Until GH-110 the clauses were dropped under "nothing refused": a program a breached
# contract stops on the Zig route ran on. v_contracts_test holds every contract (the outputs
# compared); five programs each breach one and must stop on BOTH routes after "before",
# before "not reached", with the same words; --turbo must strip the checks on both; a clause
# where no check is emitted (an interface's method) must be refused by name, nothing written.
compare v_contracts_test "$WT" test/v_contracts_test.zbr "$OUT/control_v_contracts_test.txt" "$WT/test/v_contracts_test_prog.v"
rows=$((rows + 1))
g110_want() {
  case $1 in
    require)     printf "require failed at g110_require.zbr:3: in 'clamp'" ;;
    ensure)      printf "ensure failed at g110_ensure.zbr:6: in 'deposit'" ;;
    invariant)   printf "invariant failed at g110_invariant.zbr:5: in 'Account'" ;;
    ensure_void) printf "ensure failed at g110_ensure_void.zbr:5: in 'bump'" ;;
    init)        printf "invariant failed at g110_init.zbr:6: in 'Span2'" ;;
    catch)       printf "ensure failed at g110_catch.zbr:8: in 'guarded'" ;;
  esac
}
g110_bad=""; g110_n=0
for t in require ensure invariant ensure_void init catch; do
  g110_n=$((g110_n + 1))
  cp "$WT/test/gh110_${t}_trap_test.zbr" "$OUT/g110_$t.zbr"
  (cd "$OUT" && "$ZEBRA" g110_$t.zbr > "$OUT/g110_${t}_zig_out.txt" 2> "$OUT/g110_${t}_zig_err.txt"); zrc=$?
  rm -f "$OUT/g110_$t.v"
  (cd "$OUT" && "$ZEBRA" --target v g110_$t.zbr > "$OUT/g110_${t}_emit.txt" 2>&1)
  if [ ! -f "$OUT/g110_$t.v" ]; then g110_bad="$g110_bad $t(nothing emitted: $(refusal_lines "$OUT/g110_${t}_emit.txt" | head -1 | cut -c1-90))"; continue; fi
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/g110_$t.v" > "$OUT/g110_${t}_v_out.txt" 2> "$OUT/g110_${t}_v_err.txt"); vrc=$?
  zmsg=$(grep -o 'panic: .*' "$OUT/g110_${t}_zig_err.txt" | head -1 | sed 's/^panic: //' | tr -d '\r')
  vmsg=$(grep -o 'V panic: .*' "$OUT/g110_${t}_v_err.txt" | head -1 | sed 's/^V panic: //' | tr -d '\r')
  if [ "$zrc" = 0 ] || [ "$zmsg" != "$(g110_want $t)" ] || grep -q 'not reached' "$OUT/g110_${t}_zig_out.txt" || ! grep -qx 'before' <(tr -d '\r' < "$OUT/g110_${t}_zig_out.txt"); then g110_bad="$g110_bad $t(NO CONTROL: zig exit $zrc said '$zmsg')"
  elif [ "$vrc" = 0 ] || grep -q 'not reached' "$OUT/g110_${t}_v_out.txt" || ! grep -qx 'before' <(tr -d '\r' < "$OUT/g110_${t}_v_out.txt") || [ "$vmsg" != "$zmsg" ]; then g110_bad="$g110_bad $t(v exit $vrc said '$vmsg', zig said '$zmsg')"; fi
  # --turbo: the same program runs to its last line on both routes, and the emitted V has no check
  (cd "$OUT" && "$ZEBRA" --turbo g110_$t.zbr > "$OUT/g110_${t}_zigt_out.txt" 2> "$OUT/g110_${t}_zigt_err.txt"); ztrc=$?
  rm -f "$OUT/g110_$t.v"
  (cd "$OUT" && "$ZEBRA" --target v --turbo g110_$t.zbr > "$OUT/g110_${t}_emit_t.txt" 2>&1)
  if [ ! -f "$OUT/g110_$t.v" ]; then g110_bad="$g110_bad $t(--turbo: nothing emitted)"; continue; fi
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/g110_$t.v" > "$OUT/g110_${t}_vt_out.txt" 2> "$OUT/g110_${t}_vt_err.txt"); vtrc=$?
  if [ "$ztrc" != 0 ] || ! grep -qx 'not reached' <(tr -d '\r' < "$OUT/g110_${t}_zigt_out.txt"); then g110_bad="$g110_bad $t(--turbo NO CONTROL: zig exit $ztrc)"
  elif [ "$vtrc" != 0 ] || ! grep -qx 'not reached' <(tr -d '\r' < "$OUT/g110_${t}_vt_out.txt") || grep -q "failed at g110_$t.zbr" "$OUT/g110_$t.v"; then g110_bad="$g110_bad $t(--turbo: v exit $vtrc, $(grep -c "failed at g110_$t.zbr" "$OUT/g110_$t.v") check(s) still in the file)"; fi
done
# a clause where the route writes no check is refused, and nothing is written
cp "$WT/test/gh110_iface_clause_refused.zbr" "$OUT/g110_iface.zbr"; rm -f "$OUT/g110_iface.v"
(cd "$OUT" && "$ZEBRA" --target v g110_iface.zbr > "$OUT/g110_iface_emit.txt" 2>&1); g110_irc=$?
g110_n=$((g110_n + 1))
if [ "$g110_irc" = 0 ] || [ -f "$OUT/g110_iface.v" ] || ! grep -q "1 of 1 require / ensure / invariant clause(s) are declared where the V route emits no check" "$OUT/g110_iface_emit.txt"; then g110_bad="$g110_bad iface(exit $g110_irc, $( [ -f "$OUT/g110_iface.v" ] && echo 'a file WRITTEN' || echo 'no file' ): $(refusal_lines "$OUT/g110_iface_emit.txt" | head -1 | cut -c1-90))"; fi
rows=$((rows + g110_n))
if [ -n "$g110_bad" ]; then echo "gh110: FAILED -- a contract is not held alike on both routes:$g110_bad"; fail=1
else echo "gh110: ok -- 6 programs that breach a require, an ensure (a method's, a void def's, one a def-level catch clause returns through), an invariant (a method's, a cue init's) stop on both routes with the same words, each runs to its end under --turbo on both with no check in the emitted V, and a clause on an interface's method is refused with nothing written"; fi
echo "── a type alias with a where, and one with parameters, on the V route (2026-12-27) ──"
# Until this row the V route refused every alias with a `where` or with parameters ("type alias
# Bounded with parameters or a constraint", at line 0), so a program with one had no V build:
# three corpus programs. The type is the base's wherever it is named; a local DECLARED as the
# alias is checked once, there, by a function of the value and the alias's parameters
# (zr_alias_check_<name>), where the Zig route writes the same test inline. v_alias_check_test
# holds the shapes (the outputs compared); two of the corpus programs ride beside it; four
# programs each declare a local that breaks its constraint and must stop on BOTH routes after
# "before", before "not reached", with the same words; --turbo must strip the check on both.
# Since GH-181 / GH-182 / #89 (37cc2ca) the Zig route's check is a function too, an imported alias is
# tested and an alias-typed name is an operand of `+`: the three fixtures of that commit are compared
# here on both routes (gh182's imports its aliases from gh182_alias_lib), and so is the chain -- an
# alias whose base is an alias (v_alias_chain_test). #183: such an alias holds the constraint of every
# checked alias under it, the innermost tested first: beside the trap that breaks the outer `where`
# stand three that break only what is UNDER the written alias (a `where` under a `where`, the base of an
# alias with no `where` of its own, a base with parameters given the outer alias's parameter), and the
# words are the base's.
for t in v_alias_check_test refinement_type_test type_alias_test gh89_alias_operand_add_test gh181_alias_check_shadow_test gh182_imported_alias_test v_alias_chain_test; do
  compare "$t" "$WT" "test/$t.zbr" "$OUT/control_$t.txt" "$WT/test/${t}_prog.v"
done
al_want() {
  case $1 in
    plain)  printf "type constraint 'PositiveInt' failed" ;;
    param)  printf "type constraint 'Bounded' failed" ;;
    str)    printf "type constraint 'NonEmptyStr' failed" ;;
    struct) printf "type constraint 'ValidRange' failed" ;;
    chain)  printf "type constraint 'Small' failed" ;;
    chain_inner) printf "type constraint 'Pos' failed" ;;
    chain_bare)  printf "type constraint 'Pos' failed" ;;
    chain_param) printf "type constraint 'Bounded' failed" ;;
    imported) printf "type constraint 'Bounded' failed" ;;
  esac
}
al_file() {
  case $1 in
    imported) printf 'gh182_imported_alias_trap_test' ;;
    *)        printf 'v_alias_%s_trap_test' "$1" ;;
  esac
}
al_bad=""; al_n=0
cp "$WT/test/gh182_alias_lib.zbr" "$OUT/gh182_alias_lib.zbr"   # the module the imported trap takes its alias from
for t in plain param str struct chain chain_inner chain_bare chain_param imported; do
  al_n=$((al_n + 1))
  cp "$WT/test/$(al_file $t).zbr" "$OUT/al_$t.zbr"
  (cd "$OUT" && "$ZEBRA" al_$t.zbr > "$OUT/al_${t}_zig_out.txt" 2> "$OUT/al_${t}_zig_err.txt"); zrc=$?
  rm -f "$OUT/al_$t.v"
  (cd "$OUT" && "$ZEBRA" --target v al_$t.zbr > "$OUT/al_${t}_emit.txt" 2>&1)
  if [ ! -f "$OUT/al_$t.v" ]; then al_bad="$al_bad $t(nothing emitted: $(refusal_lines "$OUT/al_${t}_emit.txt" | head -1 | cut -c1-90))"; continue; fi
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/al_$t.v" > "$OUT/al_${t}_v_out.txt" 2> "$OUT/al_${t}_v_err.txt"); vrc=$?
  zmsg=$(grep -o 'panic: .*' "$OUT/al_${t}_zig_err.txt" | head -1 | sed 's/^panic: //' | tr -d '\r')
  vmsg=$(grep -o 'V panic: .*' "$OUT/al_${t}_v_err.txt" | head -1 | sed 's/^V panic: //' | tr -d '\r')
  if [ "$zrc" = 0 ] || [ "$zmsg" != "$(al_want $t)" ] || grep -q 'not reached' "$OUT/al_${t}_zig_out.txt" || ! grep -qx 'before' <(tr -d '\r' < "$OUT/al_${t}_zig_out.txt"); then al_bad="$al_bad $t(NO CONTROL: zig exit $zrc said '$zmsg')"
  elif [ "$vrc" = 0 ] || grep -q 'not reached' "$OUT/al_${t}_v_out.txt" || ! grep -qx 'before' <(tr -d '\r' < "$OUT/al_${t}_v_out.txt") || [ "$vmsg" != "$zmsg" ]; then al_bad="$al_bad $t(v exit $vrc said '$vmsg', zig said '$zmsg')"; fi
  # --turbo: the same program runs to its last line on both routes, and the emitted V has no check
  (cd "$OUT" && "$ZEBRA" --turbo al_$t.zbr > "$OUT/al_${t}_zigt_out.txt" 2> "$OUT/al_${t}_zigt_err.txt"); ztrc=$?
  rm -f "$OUT/al_$t.v"
  (cd "$OUT" && "$ZEBRA" --target v --turbo al_$t.zbr > "$OUT/al_${t}_emit_t.txt" 2>&1)
  if [ ! -f "$OUT/al_$t.v" ]; then al_bad="$al_bad $t(--turbo: nothing emitted)"; continue; fi
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/al_$t.v" > "$OUT/al_${t}_vt_out.txt" 2> "$OUT/al_${t}_vt_err.txt"); vtrc=$?
  if [ "$ztrc" != 0 ] || ! grep -qx 'not reached' <(tr -d '\r' < "$OUT/al_${t}_zigt_out.txt"); then al_bad="$al_bad $t(--turbo NO CONTROL: zig exit $ztrc)"
  elif [ "$vtrc" != 0 ] || ! grep -qx 'not reached' <(tr -d '\r' < "$OUT/al_${t}_vt_out.txt") || grep -q "zr_alias_check_" "$OUT/al_$t.v"; then al_bad="$al_bad $t(--turbo: v exit $vtrc, $(grep -c "zr_alias_check_" "$OUT/al_$t.v") line(s) of the check left)"; fi
done
rows=$((rows + al_n))
if [ -n "$al_bad" ]; then echo "alias_where: FAILED -- a constraint is not held alike on both routes:$al_bad"; fail=1
else echo "alias_where: ok -- 9 programs whose local breaks its alias's constraint (an int, an int under an alias with parameters, a str, a struct, an alias whose base is an alias: its own where, the where under it, the base of an alias with none of its own, a base with parameters; an alias another module declares) stop on both routes with the same words, and each runs to its end under --turbo on both, the V file without the check"; fi
echo "── a name that is not there: the deletes and File.exists on both routes (GH-67, GH-68; 2026-12-09) ──"
# The try forms answer TRUE iff the name is absent afterwards. The V route's answered false
# for a name that was never there and for one Windows cannot spell (os.rm and os.rmdir_all
# report both as errors, and the runtime took every error for a failure to delete); with
# zebra_rt.v as it was, gh68 and v_delete_absent read DIFFERS here.
for t in gh68_delete_bad_name_test gh67_file_exists_bad_name_test v_delete_absent_test; do
  compare "$t" "$WT" "test/$t.zbr" "$OUT/control_$t.txt" "$WT/test/${t}_prog.v"
done
echo "── the plain deletes: what is there goes, and a delete the system refuses stops the program (GH-70; 2026-12-09) ──"
# File.delete, Dir.delete and Dir.deleteAll were `os.rm(p) or {}` and its rmdir kin on the V
# route: a delete the system refused was ignored and the program carried on as though the name
# were gone, where the Zig route stops. v_delete_plain is the half that must still work (each
# delete that should succeed does). The refused half is generated here, one program a case,
# since a program that stops prints nothing after: File.delete of a directory, Dir.delete of a
# directory with something in it. Each must stop on BOTH routes without reaching its last
# line, and the V route must name the call and the path. With the emitter as it was, both V
# programs print SURVIVED. NOT witnessed: a refused Dir.deleteAll (nothing portable makes a
# tree undeletable from inside one program) and a file held open by another process.
# GH-222 (2026-12-31): the third case is an EMPTY directory given to File.tryDelete and then
# File.delete. Outside Windows V's os.rm is C's remove(), which removes one: on Linux the V
# route answered true, took the directory and went on. On Windows the system refuses either
# way, so there this case holds the WORDS (the Zig route's `...: IsDir`, which the runtime
# says itself; it was V's `Failed to remove "...": Permission denied`); the behaviour is
# witnessed on Linux.
compare v_delete_plain_test "$WT" test/v_delete_plain_test.zbr "$OUT/control_v_delete_plain_test.txt" "$WT/test/v_delete_plain_test_prog.v"
gh70_body() {
  case $1 in
    fdel_dir)  printf '    Dir.createAll("_gh70_fd/sub")\n    File.delete("_gh70_fd")\n' ;;
    ddel_full) printf '    Dir.createAll("_gh70_dd")\n    File.write("_gh70_dd/f.txt", "x")\n    Dir.delete("_gh70_dd")\n' ;;
    empty_dir) printf '    Dir.create("_gh70_ed")\n    if File.tryDelete("_gh70_ed")\n        print("TRY TOOK IT")\n    File.delete("_gh70_ed")\n' ;;
  esac
}
gh70_bad=""; gh70_n=0
for p in fdel_dir ddel_full empty_dir; do
  gh70_n=$((gh70_n + 1)); rows=$((rows + 1))
  case $p in
    fdel_dir)  zwant="File.delete failed on '_gh70_fd'"; vwant="File.delete failed on '_gh70_fd'" ;;
    ddel_full) zwant="Dir.delete error";                 vwant="Dir.delete failed on '_gh70_dd'" ;;
    empty_dir) zwant="File.delete failed on '_gh70_ed': IsDir"; vwant="File.delete failed on '_gh70_ed': IsDir" ;;
  esac
  rm -rf "$OUT"/_gh70_fd "$OUT"/_gh70_dd "$OUT"/_gh70_ed "$OUT"/scratch/_gh70_fd "$OUT"/scratch/_gh70_dd "$OUT"/scratch/_gh70_ed
  { printf 'def main()\n'; gh70_body $p; printf '    print("SURVIVED %s")\n' $p; } > "$OUT/gh70_$p.zbr"
  (cd "$OUT" && "$ZEBRA" gh70_$p.zbr > "$OUT/gh70_${p}_zig_out.txt" 2> "$OUT/gh70_${p}_zig_err.txt"); zrc=$?
  rm -f "$OUT/gh70_$p.v"
  (cd "$OUT" && "$ZEBRA" --target v gh70_$p.zbr > "$OUT/gh70_${p}_emit.txt" 2>&1)
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/gh70_$p.v" > "$OUT/gh70_${p}_v_out.txt" 2> "$OUT/gh70_${p}_v_err.txt"); vrc=$?
  if [ "$zrc" = 0 ] || grep -q SURVIVED "$OUT/gh70_${p}_zig_out.txt" || ! grep -qF "$zwant" "$OUT/gh70_${p}_zig_err.txt"; then gh70_bad="$gh70_bad $p(zig exit $zrc, no '$zwant': NO CONTROL)"
  elif [ ! -f "$OUT/gh70_$p.v" ]; then gh70_bad="$gh70_bad $p(the V emit wrote nothing: $(grep -m1 -i error "$OUT/gh70_${p}_emit.txt" | cut -c1-120))"
  elif grep -q "TRY TOOK IT" "$OUT/gh70_${p}_zig_out.txt"; then gh70_bad="$gh70_bad $p(the Zig route's tryDelete answered true for a directory: NO CONTROL)"
  elif grep -q "TRY TOOK IT" "$OUT/gh70_${p}_v_out.txt"; then gh70_bad="$gh70_bad $p(the V route's File.tryDelete answered true for a directory)"
  elif grep -q SURVIVED "$OUT/gh70_${p}_v_out.txt"; then gh70_bad="$gh70_bad $p(the V program went on past the refused delete)"
  elif [ "$vrc" = 0 ] || ! grep -qF "$vwant" "$OUT/gh70_${p}_v_err.txt"; then gh70_bad="$gh70_bad $p(v exit $vrc, wanted '$vwant': $(grep -m1 -E 'panic|error' "$OUT/gh70_${p}_v_err.txt" | cut -c1-140))"
  elif [ ! -d "$OUT/scratch/_gh70_${p:0:1}d" ]; then gh70_bad="$gh70_bad $p(the refused delete took the directory anyway)"; fi
  rm -rf "$OUT"/_gh70_fd "$OUT"/_gh70_dd "$OUT"/_gh70_ed "$OUT"/scratch/_gh70_fd "$OUT"/scratch/_gh70_dd "$OUT"/scratch/_gh70_ed
done
if [ -n "$gh70_bad" ]; then echo "refused deletes: FAILED -- a delete the system refuses must stop the program on both routes:$gh70_bad"; fail=1
else echo "refused deletes: ok -- $gh70_n cases stop on both routes, the V route naming the call and the path (File.delete of a directory, Dir.delete of a full one, File.tryDelete and File.delete of an empty directory; a refused Dir.deleteAll is not witnessed)"; fi
echo "── a Gui program emits with its section (GH-71, 2026-12-09) ──"
# pins: GH-71 the three gui-emit rows below: every GUI example must emit with the libui-ng section,
# pins: GH-71 the flag-less emit must be refused naming the flag, a method the section lacks by its name
# The emitter checks every call into the runtime by name (0128b24, 2026-10-30), and Gui's
# names are the libui-ng section's, which the emit appended AFTER the emitter had run: from
# that day every `Gui.run` was refused ("the V runtime has no Gui yet") with the flag given,
# and nothing said so for six weeks -- tools/v_gui_check.sh and v_ide_check.sh need a libui-ng
# checkout and a mingw clang, so no gate runs them. This row needs neither: it only EMITS.
#   - every example tools/v_gui_check.sh builds (the list is read from that script, not kept
#     twice) must emit with --gui-backend=libui_ng: exit 0, the section said and in the file
#     exactly once;
#   - without the flag the counter is refused, nothing written, and the refusal names the flag;
#   - a Gui method the type checker knows and this section does not define (`indent`) is
#     refused by its name and the section's, where it used to be V's compile error -- this is
#     also the control that the section's names are being read at all.
# The section must be the worktree's own (copied beside the compiler above).
ge_dir="$OUT/gui_emit"; rm -rf "$ge_dir"; mkdir -p "$ge_dir"
cp "$WT/examples/sci.zbr" "$ge_dir/sci.zbr" 2>/dev/null   # (gui_modules_smoke uses it)
ge_bad=""; ge_n=0
ge_list=$(grep -oE 'build_and_run [a-z_]+ examples/[a-z_]+\.zbr' "$WT/tools/v_gui_check.sh" | awk '{print $3}' | sort -u)
for ex in $ge_list; do
  n=$(basename "$ex" .zbr); ge_n=$((ge_n + 1))
  cp "$WT/$ex" "$ge_dir/$n.zbr"
  (cd "$ge_dir" && "$ZEBRA" --target v --gui-backend=libui_ng "$n.zbr" > "$n.emit.txt" 2>&1); rc=$?
  if [ $rc != 0 ] || [ ! -f "$ge_dir/$n.v" ]; then ge_bad="$ge_bad $n(exit $rc: $(grep -m1 -E '^    |error' "$ge_dir/$n.emit.txt" | cut -c1-140))"
  elif ! grep -q "the libui_ng section" "$ge_dir/$n.emit.txt"; then ge_bad="$ge_bad $n(the emit does not say the section was appended)"
  elif [ "$(grep -c '^pub const gui = Gui{}' "$ge_dir/$n.v")" != 1 ]; then ge_bad="$ge_bad $n(the section is in the file $(grep -c '^pub const gui = Gui{}' "$ge_dir/$n.v") times, wanted once)"; fi
done
rows=$((rows + 1))
[ "$ge_n" -ge 10 ] || ge_bad="$ge_bad list(only $ge_n examples read from tools/v_gui_check.sh: the list was not found)"
rm -f "$ge_dir/counter.v"
(cd "$ge_dir" && "$ZEBRA" --target v counter.zbr > counter.noflag.txt 2>&1); rc=$?
if [ $rc = 0 ] || [ -f "$ge_dir/counter.v" ] || ! grep -q "pass --gui-backend=libui_ng" "$ge_dir/counter.noflag.txt"; then
  ge_bad="$ge_bad noflag(exit $rc, wrote $([ -f "$ge_dir/counter.v" ] && echo a file || echo nothing): the refusal must name --gui-backend=libui_ng)"; fi
rows=$((rows + 1))
printf 'union Msg\n    inc\n\nclass Model\n    var n: int\n    cue init(n: int)\n        .n = n\n\ndef init(): Model\n    return Model(0)\n\ndef update(m: Model, msg: Msg): Model\n    return Model(m.n + 1)\n\ndef view(g: Gui, m: Model)\n    g.indent()\n    g.button("+", Msg.inc)\n\ndef main()\n    Gui.run("Probe", 300, 200, init, update, view)\n' > "$ge_dir/ge_missing.zbr"
(cd "$ge_dir" && "$ZEBRA" --target v --gui-backend=libui_ng ge_missing.zbr > ge_missing.txt 2>&1); rc=$?
if [ $rc = 0 ] || [ -f "$ge_dir/ge_missing.v" ] || ! grep -q '`Gui.indent`.*the GUI section' "$ge_dir/ge_missing.txt"; then
  ge_bad="$ge_bad missing(exit $rc: a Gui method the section lacks must be refused by its name and the section's: $(grep -m1 '^    ' "$ge_dir/ge_missing.txt" | cut -c1-140))"; fi
rows=$((rows + 1))
if [ -n "$ge_bad" ]; then echo "gui emit: FAILED --$ge_bad"; fail=1
else echo "gui emit: ok -- $ge_n GUI examples emit with the libui-ng section (once each); without the flag the refusal names it; a method the section lacks is refused by name (no V build, no libui-ng: tools/v_gui_check.sh is the run)"; fi
echo "── Dir.tryDeleteAll on a file the system will not remove, V route (GH-69, 2026-12-09) ──"
# tools/try_delete_held_check.sh (the Zebra seat's; gate try-delete-held runs its Zig leg) makes a
# file the system refuses to delete -- held open by another process without delete sharing on
# Windows, in a read-only directory elsewhere -- and wants "said false left true" after a control
# file that must delete. Its `--v` leg builds the same probe through this route. The V runtime
# answered true with the file still there until 8eec747 (it asked whether a DIRECTORY was left).
# The script exits 2 when it REFUSES (its holder held nothing, or the probe did not build): that
# is no pass here, and is said apart from a wrong answer.
rows=$((rows + 1))
tdh_out=$(V="$V" ZEBRA="$ZEBRA" bash "$WT/tools/try_delete_held_check.sh" --v 2>&1); tdh_rc=$?
if [ "$tdh_rc" = 0 ] && printf '%s\n' "$tdh_out" | grep -qF "try-delete-held: 2/2 (v route)"; then
  echo "try-delete held: ok -- on the V route a held file is answered false and left, an ordinary one deleted"
elif [ "$tdh_rc" = 2 ]; then echo "try-delete held: FAILED -- the check REFUSED to judge (exit 2: no verdict is no pass): $(printf '%s\n' "$tdh_out" | tail -1 | cut -c1-220)"; fail=1
else echo "try-delete held: FAILED -- exit $tdh_rc: $(printf '%s\n' "$tdh_out" | grep -m1 -E 'FAILED|REFUSING' | cut -c1-220)"; fail=1; fi
echo "── a name reached through a module is the module's (2026-11-28) ──"
# v_module_names: `lib.solve(n)` in a root with its own `solve`, inside a class with a
# method of the name, beside a function-typed local of the name, and a module-level var
# two modules declare. The route emitted the CURRENT scope's declaration for each: V refused
# the call when the signatures differed and called the wrong function when they did not
# (`twice`: 14 from the module, 700 from the root). Compared with the Zig route, and the
# emitted text must name the module's own function at the silent case.
compare v_module_names_test "$WT" test/v_module_names_test.zbr "$OUT/control_v_module_names_test.txt" "$WT/test/v_module_names_test_prog.v"
rows=$((rows + 1))
if ! grep -qxF 'twice 700 14' "$OUT/control_v_module_names_test.txt" || ! grep -qxF 'v_module_names: OK' "$OUT/control_v_module_names_test.txt"; then echo "module names: FAILED -- NO CONTROL: the Zig run did not print the root's 700 beside the module's 14"; fail=1
elif ! grep -qF 'v_module_names_lib_twice(7)' "$WT/test/v_module_names_test_prog.v"; then echo "module names: FAILED -- the emitted V does not call the module's own twice (v_module_names_lib_twice)"; fail=1
elif grep -qF 'theirs := i64(v_module_names_test_twice(7))' "$WT/test/v_module_names_test_prog.v"; then echo "module names: FAILED -- lib.twice(7) is emitted as the root's twice"; fail=1
else echo "module names: ok -- lib.twice(7) is v_module_names_lib_twice(7), and the run printed the module's 14 beside the root's 700"; fi
echo "── a class's own method named like a List method (2026-11-29) ──"
# v_own_method_names: `g.at(0)` on a class with `def at(i: int): Row`. The route typed
# any `.at(x)` as a list's element, so a class's own was a value of no known type and V
# printed it itself: `&row[4, 5, 6]` where the Zig route prints `row[4, 5, 6]`, under
# "nothing refused". Compared with the Zig route; no line of either may begin with V's
# reference mark.
compare v_own_method_names_test "$WT" test/v_own_method_names_test.zbr "$OUT/control_v_own_method_names_test.txt" "$WT/test/v_own_method_names_test_prog.v"
rows=$((rows + 1))
if ! grep -qxF 'row[4, 5, 6]' "$OUT/control_v_own_method_names_test.txt" || ! grep -qxF 'v_own_method_names: OK' "$OUT/control_v_own_method_names_test.txt"; then echo "own methods: FAILED -- NO CONTROL: the Zig run did not print row[4, 5, 6]"; fail=1
elif grep -q '&row' "$OUT/v_own_method_names_test_v_out.txt" 2>/dev/null; then echo "own methods: FAILED -- the V run prints a class value with V's reference mark"; grep -m2 '&row' "$OUT/v_own_method_names_test_v_out.txt"; fail=1
else echo "own methods: ok -- g.at(0) and g.last() print row[...] on both routes, straight, through a local and in a hole"; fi
echo "── operator and index cues on both routes (2026-11-28) ──"
# cue_ops: `a + b`, `2.0 * a`, `a += b`, `a[i, j]`, `a[i, j] = v` on a user type, overloads
# told apart by parameter types. The cues landed with no row here: the V route printed the
# Zig route's 21 lines when asked by hand, and this row is what asks from now on. Its
# control is the test's own hand-derived .expected file: the Zig run must be that text.
compare cue_ops_test "$WT" test/cue_ops_test.zbr "$OUT/control_cue_ops_test.txt" "$WT/test/cue_ops_test_prog.v"
rows=$((rows + 1))
if diff -q "$OUT/control_cue_ops_test.txt" "$WT/test/cue_ops_test.expected" > /dev/null 2>&1; then echo "cues: ok -- the Zig control is the hand-derived cue_ops_test.expected ($(wc -l < "$WT/test/cue_ops_test.expected") lines), and the row above holds the V route to it"
else echo "cues: FAILED -- NO CONTROL: the Zig run of test/cue_ops_test.zbr is not its .expected text"; fail=1; fi
echo "── an operand of + is evaluated once (2026-11-29) ──"
# v_render_once: a call inside a concatenation. The emitter rendered the operands of
# every arithmetic operator to ask whether they were integers, and a str `+` rendered
# them again: each rendering bound the call to a temporary, so `make()` ran five times
# in a chain of four where the Zig route runs it once. Compared with the Zig route, and
# the emitted file must call make() exactly as often as the source does.
compare v_render_once_test "$WT" test/v_render_once_test.zbr "$OUT/control_v_render_once_test.txt" "$WT/test/v_render_once_test_prog.v"
rows=$((rows + 1))
# (counted inside main, comment lines left out)
ro_src=$(awk '/^def main/{on=1} on' "$WT/test/v_render_once_test.zbr" | grep -v '^ *#' | grep -o 'make()' | wc -l); ro_v=$(awk '/^fn main/{on=1} on' "$WT/test/v_render_once_test_prog.v" 2>/dev/null | grep -o 'make()' | wc -l)
if ! grep -qxF 'n=1 made=1!' "$OUT/control_v_render_once_test.txt"; then echo "render once: FAILED -- NO CONTROL: the Zig run did not print n=1 made=1!"; fail=1
elif [ "$ro_src" -lt 4 ] || [ "$ro_v" != "$ro_src" ]; then echo "render once: FAILED -- main calls make() $ro_src times in the source and $ro_v times in the emitted V"; fail=1
else echo "render once: ok -- make() is called $ro_v times in the emitted main, as in the source, and the run printed made=1 after the first concatenation"; fi
echo "── Timer reads a clock finer than a millisecond (2026-11-28) ──"
# v_timer_resolution: 300 short timings, of which at least one must be no whole number of
# milliseconds, and none may run backwards. The runtime kept time.now(), the wall clock,
# which on Windows moves in whole milliseconds: every reading was a multiple of 1000.
compare v_timer_resolution_test "$WT" test/v_timer_resolution_test.zbr "$OUT/control_v_timer_resolution_test.txt" "$WT/test/v_timer_resolution_test_prog.v"
echo "── v -prod accepts what the route emits (2026-11-28) ──"
# V refuses under -prod what it only warns of otherwise (an index into a map whose values
# hold pointers, without `or {}`: five of them in the runtime's printer left EVERY emitted
# program without an optimised build from BUG-743 until this row, and nothing asked, since
# every other row builds without -prod). `-check` stops before the C compiler, so the row
# needs none: each example's emitted file, as the examples row left it, and the emitted
# file of each program the rows above compared (a class field with a default of 0 -- V's
# "unnecessary default value" -- was in none of the examples and in the cues' own test;
# a temporary bound and never read -- V's "unused variable" -- was the trace of an operand
# rendered more than once, which is the render-once row's bug), must pass. Its control is a file that carries such a read: -prod must refuse it, or the
# row cannot see.
# UNDER BOTH COLLECTORS (2026-11-29, Fable's request): V checks code inside `$if gcboehm ?`
# only under `-gc boehm` and its `$else` only without it, so a check under one collector
# leaves the other branch unchecked -- the engine's own build gate caught a `usize` in its
# host file that way. Every program and the control are checked under `-gc none` and
# `-gc boehm`. A SECOND control makes the two legs prove they differ: a bare read guarded
# by `$if gcboehm` must pass under none and be refused under boehm, or the boehm leg is
# not seeing what only it can.
rows=$((rows + 1))
printf 'fn main() {\n\tmut m := map[u64][]voidptr{}\n\tm[1] = []voidptr{}\n\tprintln(m[1].len)\n}\n' > "$OUT/scratch/prod_control.v"
printf 'fn main() {\n\t$if gcboehm ? {\n\t\tmut m := map[u64][]voidptr{}\n\t\tm[1] = []voidptr{}\n\t\tprintln(m[1].len)\n\t} $else {\n\t\tprintln(0)\n\t}\n}\n' > "$OUT/scratch/prod_gc_control.v"
prod_ctl_bad=""
for gc in none boehm; do
  (cd "$OUT/scratch" && "$V" -prod -gc $gc -check prod_control.v > "$OUT/prod_control_${gc}_check.txt" 2>&1); rc=$?
  { [ "$rc" != 0 ] && grep -qF 'or {}' "$OUT/prod_control_${gc}_check.txt"; } || prod_ctl_bad="$prod_ctl_bad -gc $gc accepted the bare read (exit $rc);"
done
(cd "$OUT/scratch" && "$V" -prod -gc none -check prod_gc_control.v > "$OUT/prod_gc_control_none_check.txt" 2>&1) || prod_ctl_bad="$prod_ctl_bad -gc none refused the read inside \$if gcboehm, so the two legs check the same code;"
(cd "$OUT/scratch" && "$V" -prod -gc boehm -check prod_gc_control.v > "$OUT/prod_gc_control_boehm_check.txt" 2>&1); rc=$?
{ [ "$rc" != 0 ] && grep -qF 'or {}' "$OUT/prod_gc_control_boehm_check.txt"; } || prod_ctl_bad="$prod_ctl_bad -gc boehm accepted the read inside \$if gcboehm (exit $rc);"
prod_bad=""; prod_n=0
# One program of the list is compared by a row BELOW this one (eq_rule), so nothing above
# has written its emitted file: the row emits it itself, afresh. Until 2026-11-29 it read
# whatever an earlier run of this script had left in the checkout -- green in a tree that
# had been checked before, `not-emitted` in a fresh one, and in the first case the file
# judged was an older compiler's.
rm -f "$WT/test/bug788_iface_eq_test_prog.v"
(cd "$WT" && "$ZEBRA" --target v test/bug788_iface_eq_test.zbr > "$OUT/bug788_iface_eq_test_prod_emit.txt" 2>&1)
for f in "$WT"/examples/v_poc*.v "$WT/test/v_module_names_test_prog.v" "$WT/test/v_timer_resolution_test_prog.v" "$WT/test/cue_ops_test_prog.v" "$WT/test/v_own_method_names_test_prog.v" "$WT/test/bug788_iface_eq_test_prog.v" "$WT/test/v_render_once_test_prog.v" "$WT/test/v_import_names_test_prog.v" "$WT/test/v_crypto_test_prog.v"; do
  [ -f "$f" ] || { prod_bad="$prod_bad$(basename "$f"):not-emitted "; continue; }
  b=$(basename "$f" .v); prod_n=$((prod_n + 1))
  for gc in none boehm; do
    (cd "$OUT/scratch" && "$V" -prod -gc $gc -enable-globals -check "$f" > "$OUT/${b}_prod_${gc}_check.txt" 2>&1) || prod_bad="$prod_bad$b@$gc "
  done
done
if [ -n "$prod_ctl_bad" ]; then echo "prod: FAILED -- NO CONTROL: $("$V" version):$prod_ctl_bad so the row cannot see the refusal it is for"; fail=1
elif [ "$prod_n" -lt 10 ]; then echo "prod: FAILED -- only $prod_n emitted programs to check (the examples and eight tests are 20)"; fail=1
elif [ -n "$prod_bad" ]; then echo "prod: FAILED -- v -prod refuses the emitted (program@collector): $prod_bad"; for e in $prod_bad; do [ -f "$OUT/${e%@*}_prod_${e##*@}_check.txt" ] && grep -m2 ': error:' "$OUT/${e%@*}_prod_${e##*@}_check.txt" | cut -c1-200; done; fail=1
else echo "prod: ok -- v -prod -check accepts all $prod_n emitted programs (the examples and eight tests) under -gc none and -gc boehm, refuses the control's bare map read under both, and sees a read inside \$if gcboehm only under boehm"; fi
echo "── format specs in a hole, on both routes (2026-11-16) ──"
# V's own interpolation knows no `>`, `<`, `^`, no fill character and no space sign, and it
# DROPS a spec that carries one without a word (`'${n:>3}'` prints "1", vlang/v#32420): until
# this row 21 of 37 holes differed from the Zig route, and `${f:8.2f}` did not compile. Every
# spec'd hole of a known type now goes through the runtime (CodeGenV.vSpecHole, read by the
# Zig route's own parseFmtSpec). v_format_specs: the holes over ints, bytes, floats, strs
# and chars, printed and compared line for line. (test/bug725_int_width_sign_test.zbr joined
# the lane with BUG-761, in the `sized` row below: its holes are over an int8 and a local
# bound to a count, which this route did not type before.) The refusals: what this route
# cannot write, each by name, never a spliced spec.
compare v_format_specs_test "$WT" test/v_format_specs_test.zbr "$OUT/control_v_format_specs_test.txt" "$WT/test/v_format_specs_test_prog.v"
rows=$((rows + 1))
cat > "$OUT/fmt_refuse.zbr" <<'ZBR'
def main()
    var n = sys.args().count()
    var k: int = n + 0
    var f: float = n * 1.5
    print("${f:.2e}")
    print("${f:.100f}")
    print("${f:.05f}")
    print("${k:.2f}")
    print("${f:x}")
ZBR
(cd "$OUT" && "$ZEBRA" --target v fmt_refuse.zbr > "$OUT/fmt_refuse_emit.txt" 2>&1)
fmt_refused=$(grep -cE '^    a format spec \((\.2e|\.100f|\.05f|\.2f|x)\): ' "$OUT/fmt_refuse_emit.txt")
# the controls: the Zig run printed a padded int (a program with no spec'd hole would compare
# clean), and the emitted V reaches the runtime's pad over the sign text
if ! grep -qxF 'i >3    [  1] [ -1] [  0] [1234567]' "$OUT/control_v_format_specs_test.txt"; then echo "fmt: FAILED -- NO CONTROL: the Zig run did not print the padded ints the row is about"; fail=1
elif ! grep -q 'zfmt_pad(zfmt_itext(' "$WT/test/v_format_specs_test_prog.v"; then echo "fmt: FAILED -- the emitted V does not reach zfmt_pad over zfmt_itext: the comparison ran V's own interpolation"; fail=1
elif [ "$fmt_refused" != 5 ]; then echo "fmt: FAILED -- $fmt_refused of 5 unwritable specs refused by name (an exponent type, a precision over 99, a precision with a leading zero, a precision on an int, x on a float)"; grep -E '^    |error' "$OUT/fmt_refuse_emit.txt" | head -5 | cut -c1-160; fail=1
else echo "fmt: ok (the Zig control printed padded ints; the emitted V reaches zfmt_pad over zfmt_itext; 5 unwritable specs refused by name)"; fi
echo "── the sized integers and byte, on both routes (BUG-761, 2026-11-17) ──"
# Until this row the V route passed `int8`, `uint64`, `byte` through as written (unknown
# types in V), typed an int8 local as V's int, and had no mapping for a suffixed literal or
# a checked conversion. They are V's i8..u64 now; an operation on two of them is carried out
# in the checker's join and checked there, and a conversion traps as the Zig route's does.
# v_sized_ints: 40 lines over every mapped width (printing, arithmetic, joins, comparisons,
# bitwise, conversions, wrapping, compound assignment, suffixed literals, format specs,
# fields, lists, maps, sets, optionals, tuples, a module var, loops). The six fixtures after
# it are the compiler's own tests of these rules, which did not build as V before, and
# BUG-725's, the entry's stated control. Then the ATTACKERS: a matching printout proves
# nothing about a result that does not fit, so eighteen programs each overflow or convert
# out of range once, and each must die on BOTH routes with the Zig route's message and
# never print its SURVIVED line. (Written first as a comparison alone, the row was green
# while eight of these wrapped silently on V: a conversion's result had no type there, so
# the sum beside it went unchecked.)
compare v_sized_ints_test "$WT" test/v_sized_ints_test.zbr "$OUT/control_v_sized_ints_test.txt" "$WT/test/v_sized_ints_test_prog.v"
for t in bug534_sized_conversions_test bug672_673_join_fits_test bug674_bitwise_join_test numeric_types_test bug725_int_width_sign_test; do
  compare "$t" "$WT" "test/$t.zbr" "$OUT/control_$t.txt" "$WT/test/${t}_prog.v"
done
rows=$((rows + 1))
sz_body() {   # <name> -> the statements after `var n` (1 at run time); each leaves a `y`
  case $1 in
    i8add)    printf '    var a: int8 = (n * 127).toInt8()\n    var y: int8 = a + n.toInt8()\n' ;;
    u8sub)    printf '    var k: byte = n.toUint8()\n    var y: byte = k - (n * 2).toUint8()\n' ;;
    i16mul)   printf '    var s: int16 = (n * 300).toInt16()\n    var y: int16 = s * s\n' ;;
    u32add)   printf '    var u: uint32 = (n * 4000000000).toUint32()\n    var y: uint32 = u + u\n' ;;
    u64add)   printf '    var h: uint64 = 18446744073709551615\n    var y: uint64 = h + n.toUint64()\n' ;;
    u64sub)   printf '    var h: uint64 = n.toUint64()\n    var y: uint64 = h - (n * 2).toUint64()\n' ;;
    u64mul)   printf '    var h: uint64 = (n * 5000000000).toUint64()\n    var y: uint64 = h * h\n' ;;
    i8neg)    printf '    var a: int8 = (0 - n * 128).toInt8()\n    var y: int8 = -a\n' ;;
    i8pluseq) printf '    var y: int8 = 127\n    y += n.toInt8()\n' ;;
    i8div)    printf '    var a: int8 = (0 - n * 128).toInt8()\n    var y: int8 = a / (0 - n).toInt8()\n' ;;
    elem)     printf '    var xs: List(int8) = []\n    xs.add(127)\n    xs[0] += n.toInt8()\n    var y: int8 = xs.at(0)\n' ;;
    field)    printf '    var c = Cell(v: 65535)\n    c.v = c.v + n.toUint16()\n    var y: uint16 = c.v\n' ;;
    conv8)    printf '    var y: int8 = (n * 300).toInt8()\n' ;;
    convneg)  printf '    var y: uint64 = (0 - n).toUint64()\n' ;;
    convbyte) printf '    var y: byte = (n * 256).toUint8()\n' ;;
    convdown) printf '    var h: uint64 = (n * 70000).toUint64()\n    var y: uint16 = h.toUint16()\n' ;;
    convint)  printf '    var h: uint64 = 18446744073709551615\n    var y: int = h.toInt() + n\n' ;;
    convi8u)  printf '    var a: int8 = (0 - n).toInt8()\n    var y: uint32 = a.toUint32()\n' ;;
  esac
}
sz_bad=""; sz_n=0; sz_msgs=""
for p in i8add u8sub i16mul u32add u64add u64sub u64mul i8neg i8pluseq i8div elem field conv8 convneg convbyte convdown convint convi8u; do
  sz_n=$((sz_n + 1))
  { printf 'struct Cell\n    var v: uint16\n\ndef main()\n    var n: int = sys.args().count()\n'; sz_body $p; printf '    print("SURVIVED %s: " + y.toString())\n' $p; } > "$OUT/sz_$p.zbr"
  (cd "$OUT" && "$ZEBRA" sz_$p.zbr > "$OUT/sz_${p}_zig_out.txt" 2> "$OUT/sz_${p}_zig_err.txt"); zrc=$?
  rm -f "$OUT/sz_$p.v"
  (cd "$OUT" && "$ZEBRA" --target v sz_$p.zbr > "$OUT/sz_${p}_emit.txt" 2>&1)
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/sz_$p.v" > "$OUT/sz_${p}_v_out.txt" 2> "$OUT/sz_${p}_v_err.txt"); vrc=$?
  zmsg=$(grep -o 'panic: .*' "$OUT/sz_${p}_zig_err.txt" | head -1 | sed 's/^panic: //' | tr -d '\r')
  case $p in conv*) want='integer conversion out of range' ;; *) want='integer overflow' ;; esac
  if [ "$zrc" = 0 ] || [ "${zmsg#"$want"}" = "$zmsg" ]; then sz_bad="$sz_bad $p(zig exit $zrc, no '$want' trap: NO CONTROL)"
  elif [ "$vrc" = 0 ] || grep -q SURVIVED "$OUT/sz_${p}_v_out.txt" || ! grep -qF "$zmsg" "$OUT/sz_${p}_v_err.txt"; then sz_bad="$sz_bad $p(v exit $vrc, wanted '$zmsg': $(head -c 90 "$OUT/sz_${p}_v_out.txt" | tr '\n' ' '))"
  elif ! grep -qE '^  0 integer operation' "$OUT/sz_${p}_emit.txt"; then sz_bad="$sz_bad $p(the emit left an integer operation unchecked: $(grep 'not overflow-checked' "$OUT/sz_${p}_emit.txt"))"; fi
  case $p in conv*) sz_msgs="$sz_msgs; ${zmsg#integer conversion out of range: }" ;; esac
done
# what this route cannot write is refused by name: a 128-bit type, and a conversion on a
# value whose type the emitter does not know (it would have guessed a V method). The
# untyped value is the result of calling a lambda held in a local (until 2026-12-22 it was a
# str's `.len` bound to an unannotated local, which the emitter types since the list
# helpers); on the day the emitter types that, this leg needs another untyped value, not a
# weaker check.
cat > "$OUT/sz_refuse.zbr" <<'ZBR'
def wide(x: int128): int128
    return x

def main()
    var bump = def(x: int) = x + 1
    var first = bump(2)
    print(first.toInt16())
    print(wide(5))
ZBR
(cd "$OUT" && "$ZEBRA" --target v sz_refuse.zbr > "$OUT/sz_refuse_emit.txt" 2>&1)
sz_ref128=$(grep -cE '^    the type int128 \(V has no 128-bit integer\)' "$OUT/sz_refuse_emit.txt")
sz_refconv=$(grep -cE '^    `toInt16\(\)` on a value whose type this route does not know' "$OUT/sz_refuse_emit.txt")
if [ -n "$sz_bad" ]; then echo "sized: FAILED -- did not trap alike on both backends:$sz_bad"; fail=1
elif ! grep -qxF 'join  100 4999930000 9000000000 5000000200 30000 60200' "$OUT/control_v_sized_ints_test.txt"; then echo "sized: FAILED -- NO CONTROL: the Zig run did not print the joined sums the row is about"; fail=1
elif ! grep -qE '^  0 integer operation' "$OUT/v_sized_ints_test_emit.txt"; then echo "sized: FAILED -- the fixture's emit left an integer operation unchecked: $(grep 'not overflow-checked' "$OUT/v_sized_ints_test_emit.txt")"; fail=1
elif ! grep -q 'zfit(zadd(' "$WT/test/v_sized_ints_test_prog.v" || ! grep -q 'zuadd(' "$WT/test/v_sized_ints_test_prog.v"; then echo "sized: FAILED -- the emitted V does not reach zfit over zadd, or zuadd: the comparison ran V's own wrapping operators"; fail=1
elif [ "$sz_ref128" = 0 ] || [ "$sz_refconv" = 0 ]; then echo "sized: FAILED -- not refused by name: int128 ($sz_ref128 lines), a conversion on an untyped value ($sz_refconv lines)"; grep -E '^    |error' "$OUT/sz_refuse_emit.txt" | head -4 | cut -c1-160; fail=1
else echo "sized: ok -- $sz_n programs that overflow or convert out of range die on both backends with the Zig route's message, none survives and none has an unchecked operation (the conversions said:${sz_msgs#;}); int128 and a conversion on an untyped value are refused by name"; fi
echo "── float32, and a float's edges, on both routes (BUG-768, 2026-11-17) ──"
# Until this row the V route passed `float32` through as written (no V type), knew one float
# type in arithmetic, wrote V's `%` on a float (which V refuses) and V's cast for a float's
# toInt() (which answers i64's minimum for a value no int holds, where the Zig route traps).
# float32 is V's f32 now; an operation with a float operand is written in the checker's join
# with each operand cast to it; `%` is the runtime's zfmod; toInt() is the runtime's checked
# zfloat_int; a float32's text is its own shortest digits (zshow_f32), in a hole, in print(x)
# and in toString(). v_float32: 51 lines chosen so that float32 and float arithmetic print
# different digits and so that a float32 reaches a print through every position the emitter
# types separately. bug445 is the entry's stated control; bug471 returns an int from a
# float32 function. Then the EDGES, each its own program: five float-to-int conversions out
# of range must die on both routes with the Zig route's message, and a remainder by zero
# must print the same NaN on both (the sign differed: V's fmod answers nan, the Zig route's
# compiler-rt -nan on this machine).
compare v_float32_test "$WT" test/v_float32_test.zbr "$OUT/control_v_float32_test.txt" "$WT/test/v_float32_test_prog.v"
for t in bug445_mixed_numeric_test bug471_return_int_as_float_test; do
  compare "$t" "$WT" "test/$t.zbr" "$OUT/control_$t.txt" "$WT/test/${t}_prog.v"
done
rows=$((rows + 1))
fl_body() {   # <name> -> the expression bound to `y`
  case $1 in
    toint32)  printf '(one * 1.0e30).toInt()' ;;
    toint64)  printf '(d * 1.0e30).toInt()' ;;
    tointtop) printf '(d * 9223372036854775807.0).toInt()' ;;
    tointlow) printf '(d * -9223372036854777856.0).toInt()' ;;
    tointinf) printf '(d / dz).toInt()' ;;
    tointninf) printf '((dz - d) / dz).toInt()' ;;
    tointnan) printf '(dz / dz).toInt()' ;;
    tointbig) printf '(d * 1.0e300).toInt()' ;;
    tointmid) printf '(d * -1.5e19).toInt()' ;;
    mod32)    printf 'one %% zero' ;;
    mod64)    printf 'd %% dz' ;;
    modinf)   printf '(d / dz) %% d' ;;
  esac
}
fl_bad=""; fl_n=0; fl_said=""
for p in toint32 toint64 tointtop tointlow tointinf tointninf tointnan tointbig tointmid mod32 mod64 modinf; do
  fl_n=$((fl_n + 1))
  { printf 'def main()\n    var n = sys.args().count()\n    var one: float32 = n.toFloat32()\n    var zero: float32 = one - one\n    var d: float = n * 1.0\n    var dz: float = d - d\n    var y = '; fl_body $p; printf '\n    print("SURVIVED %s: ${y}")\n' $p; } > "$OUT/fl_$p.zbr"
  (cd "$OUT" && "$ZEBRA" fl_$p.zbr > "$OUT/fl_${p}_zig_out.txt" 2> "$OUT/fl_${p}_zig_err.txt"); zrc=$?
  rm -f "$OUT/fl_$p.v"
  (cd "$OUT" && "$ZEBRA" --target v fl_$p.zbr > "$OUT/fl_${p}_emit.txt" 2>&1)
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/fl_$p.v" > "$OUT/fl_${p}_v_out.txt" 2> "$OUT/fl_${p}_v_err.txt"); vrc=$?
  case $p in
    toint*)
      zmsg=$(grep -o 'panic: .*' "$OUT/fl_${p}_zig_err.txt" | head -1 | sed 's/^panic: //' | tr -d '\r')
      # GH-75: the Zig route names the conversion and the value (`{e}`: the shortest digits,
      # `1e30`); the V route's text must be that line whole, digits and all
      zval=${zmsg#float conversion out of range: }; zval=${zval% does not fit in int}
      vmsg=$(grep -o 'V panic: .*' "$OUT/fl_${p}_v_err.txt" | head -1 | sed 's/^V panic: //' | tr -d '\r')
      if [ "$zrc" = 0 ] || [ "$zmsg" != "float conversion out of range: $zval does not fit in int" ] || [ -z "$zval" ]; then fl_bad="$fl_bad $p(zig exit $zrc, no conversion trap: NO CONTROL)"
      elif [ "$vrc" = 0 ] || grep -q SURVIVED "$OUT/fl_${p}_v_out.txt" || [ "$vmsg" != "$zmsg" ]; then fl_bad="$fl_bad $p(v exit $vrc said '$vmsg', wanted '$zmsg': $(head -c 90 "$OUT/fl_${p}_v_out.txt" | tr '\n' ' '))"
      else fl_said="$fl_said $zval"; fi ;;
    mod*)
      if [ "$zrc" != 0 ] || ! grep -q 'SURVIVED .*nan' "$OUT/fl_${p}_zig_out.txt"; then fl_bad="$fl_bad $p(zig exit $zrc and no NaN printed: NO CONTROL)"
      elif [ "$vrc" != 0 ] || ! diff -q "$OUT/fl_${p}_zig_out.txt" "$OUT/fl_${p}_v_out.txt" > /dev/null; then fl_bad="$fl_bad $p(v exit $vrc printed '$(head -c 60 "$OUT/fl_${p}_v_out.txt" | tr -d '\r\n')', zig '$(head -c 60 "$OUT/fl_${p}_zig_out.txt" | tr -d '\r\n')')"; fi ;;
  esac
done
# what this route cannot write the Zig route's way is refused by name: a 16-bit float, and
# Math.* on a float32 argument (the Zig route's builtins compute in the argument's type;
# this route's math is f64, and its digits would differ).
cat > "$OUT/fl_refuse.zbr" <<'ZBR'
def small(x: f16): f16
    return x

def main()
    var n = sys.args().count()
    var one: float32 = n.toFloat32()
    print(Math.sqrt(one))
    print(small(1.5))
ZBR
(cd "$OUT" && "$ZEBRA" --target v fl_refuse.zbr > "$OUT/fl_refuse_emit.txt" 2>&1)
fl_ref16=$(grep -cE '^    the type f16 \(V has no 16-bit float\)' "$OUT/fl_refuse_emit.txt")
fl_refmath=$(grep -cE '^    Math\.sqrt on a float32 argument' "$OUT/fl_refuse_emit.txt")
if [ -n "$fl_bad" ]; then echo "float32: FAILED -- an edge did not behave alike on both backends:$fl_bad"; fail=1
elif ! grep -qxF 'sum   0.3 0.30000000000000004 true 0.33333334' "$OUT/control_v_float32_test.txt"; then echo "float32: FAILED -- NO CONTROL: the Zig run did not print a float32 sum beside the float sum of the same operands"; fail=1
elif ! grep -qE '^  0 integer operation' "$OUT/v_float32_test_emit.txt"; then echo "float32: FAILED -- the fixture's emit left an integer operation unchecked: $(grep 'not overflow-checked' "$OUT/v_float32_test_emit.txt")"; fail=1
elif ! grep -q 'zshow_f32(' "$WT/test/v_float32_test_prog.v" || ! grep -q 'f32(zfmod(' "$WT/test/v_float32_test_prog.v" || ! grep -q 'zfloat_int(' "$WT/test/v_float32_test_prog.v"; then echo "float32: FAILED -- the emitted V does not reach zshow_f32, zfmod in f32 or zfloat_int: the comparison ran something else"; fail=1
elif [ "$fl_ref16" = 0 ] || [ "$fl_refmath" = 0 ]; then echo "float32: FAILED -- not refused by name: f16 ($fl_ref16 lines), Math.sqrt on a float32 ($fl_refmath lines)"; grep -E '^    |error' "$OUT/fl_refuse_emit.txt" | head -4 | cut -c1-160; fail=1
elif [ "$(echo $fl_said | wc -w)" != 9 ] || [ "${fl_said#* nan}" = "$fl_said" ] || [ "${fl_said#* -inf}" = "$fl_said" ]; then echo "float32: FAILED -- the nine conversions did not each name their value, a nan and a -inf among them (said:$fl_said)"; fail=1
else echo "float32: ok -- $fl_n edge programs behave alike on both backends (nine float-to-int conversions out of range, a NaN among them, die with the Zig route's line whole, the values said:$fl_said; three remainders with no value print the same NaN); f16 and Math.* on a float32 are refused by name"; fi
echo "── GH-75: the runtime traps that name the Zebra operation, on both routes (2026-12-13) ──"
# The Zig route's four traps (and substring / charAt, their siblings) say the operation and
# the value since ac46d24 / 4970acc. On the V route, until this row: a str slice and
# substring said V's own `substr(1, 9) out of bounds (len=3) s=abc`; Math.abs(int min)
# answered int min and CARRIED ON; appendChar(-1) appended byte 255 and CARRIED ON; charAt
# was refused by the emitter; a NaN's toInt() answered int min. Each fixture is the Zig
# smoke's own (one trap a program, since nothing prints after one): both routes must stop
# before "not reached" with the SAME line, and the Zig run's line must be the agreed words
# or there is NO CONTROL. gh75_trap_messages is the in-range side, compared whole.
compare gh75_trap_messages_test "$WT" test/gh75_trap_messages_test.zbr "$OUT/control_gh75_trap_messages_test.txt" "$WT/test/gh75_trap_messages_test_prog.v"
rows=$((rows + 1))
g75_want() {
  case $1 in
    slice_past_end) printf 'slice out of range: [0..1] (length 0)' ;;
    slice_negative) printf 'slice out of range: [-1..2] (length 3)' ;;
    substring)      printf 'slice out of range: [1..9] (length 3)' ;;
    charat)         printf 'index out of range: -1 (length 3)' ;;
    index)          printf 'index out of range: 3 (length 3)' ;;
    toint_nan)      printf 'float conversion out of range: nan does not fit in int' ;;
    abs_min)        printf 'integer overflow: Math.abs(-9223372036854775808) does not fit in int' ;;
    abs_int8_min)   printf 'integer overflow: Math.abs(-128) does not fit in int8' ;;
    appendchar)     printf 'appendChar: -1 is not a byte (0..255)' ;;
  esac
}
g75_bad=""; g75_n=0
for t in slice_past_end slice_negative substring charat index toint_nan abs_min abs_int8_min appendchar; do
  g75_n=$((g75_n + 1))
  # GH-79's trap rides this loop under its own file name (the int128 one is the Zig route's
  # alone: this route refuses int128 by name)
  if [ "$t" = abs_int8_min ]; then cp "$WT/test/gh79_abs_int8_min_trap_test.zbr" "$OUT/g75_$t.zbr"; fi
  # `s[i]` one past the end: written here (the Zig route's words for it are older than
  # GH-75; on the V route it said `string index out of range(idx,s.len):3, 3` until it went
  # through zstr_at beside charAt)
  if [ "$t" = index ]; then printf 'def pick(s: str, i: int): str\n    return "${s[i]}"\ndef main()\n    print("before")\n    print(pick("abc", 3))\n    print("not reached")\n' > "$OUT/g75_$t.zbr"
  elif [ "$t" != abs_int8_min ]; then cp "$WT/test/gh75_${t}_trap_test.zbr" "$OUT/g75_$t.zbr"; fi
  (cd "$OUT" && "$ZEBRA" g75_$t.zbr > "$OUT/g75_${t}_zig_out.txt" 2> "$OUT/g75_${t}_zig_err.txt"); zrc=$?
  rm -f "$OUT/g75_$t.v"
  (cd "$OUT" && "$ZEBRA" --target v g75_$t.zbr > "$OUT/g75_${t}_emit.txt" 2>&1)
  if [ ! -f "$OUT/g75_$t.v" ]; then g75_bad="$g75_bad $t(nothing emitted: $(refusal_lines "$OUT/g75_${t}_emit.txt" | head -1 | cut -c1-90))"; continue; fi
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/g75_$t.v" > "$OUT/g75_${t}_v_out.txt" 2> "$OUT/g75_${t}_v_err.txt"); vrc=$?
  zmsg=$(grep -o 'panic: .*' "$OUT/g75_${t}_zig_err.txt" | head -1 | sed 's/^panic: //' | tr -d '\r')
  vmsg=$(grep -o 'V panic: .*' "$OUT/g75_${t}_v_err.txt" | head -1 | sed 's/^V panic: //' | tr -d '\r')
  if [ "$zrc" = 0 ] || [ "$zmsg" != "$(g75_want $t)" ] || grep -q 'not reached' "$OUT/g75_${t}_zig_out.txt" || ! grep -qx 'before' <(tr -d '\r' < "$OUT/g75_${t}_zig_out.txt"); then g75_bad="$g75_bad $t(zig exit $zrc said '$zmsg': NO CONTROL)"
  elif [ "$vrc" = 0 ] || grep -q 'not reached' "$OUT/g75_${t}_v_out.txt" || ! grep -qx 'before' <(tr -d '\r' < "$OUT/g75_${t}_v_out.txt") || [ "$vmsg" != "$zmsg" ]; then g75_bad="$g75_bad $t(v exit $vrc said '$vmsg', wanted '$zmsg'; printed: $(head -c 60 "$OUT/g75_${t}_v_out.txt" | tr '\r\n' '  '))"; fi
done
if [ -n "$g75_bad" ]; then echo "gh75: FAILED -- a trap did not stop alike on both backends:$g75_bad"; fail=1
elif ! grep -q 'zstr_slice(' "$OUT/g75_substring.v" || ! grep -q 'zstr_at(' "$OUT/g75_charat.v" || ! grep -q 'zstr_at(s, i)' "$OUT/g75_index.v" || ! grep -q 'zabs_int(' "$OUT/g75_abs_min.v"; then echo "gh75: FAILED -- the emitted V does not reach zstr_slice, zstr_at (for charAt and for s[i]) or zabs_int: the comparison ran something else"; fail=1
else echo "gh75: ok -- $g75_n programs stop on both backends before their last line with the same words (a str slice past the end and from a negative start, substring, charAt, s[i], a NaN's toInt, Math.abs of int min and of int8 min, appendChar of -1); the in-range side is identical"; fi
echo "── GH-79 and GH-80: Math.abs by width, and a negated literal at its type's minimum (2026-12-13) ──"
# GH-79: Math.abs(x) has x's type on both routes. On this one V's own math.abs at i8 wrapped
# -128 back to -128 and carried on; it goes through zabs_narrow (computed in an i64, held to
# the type's range, the trap naming the Zebra type). The run fixture is compared whole; its
# trap is in the gh75 loop above (abs_int8_min). GH-80 was found by that trap fixture: its
# `-128_i8` stopped with "integer overflow" before Math.abs was reached.
compare gh79_abs_narrow_test "$WT" test/gh79_abs_narrow_test.zbr "$OUT/control_gh79_abs_narrow_test.txt" "$WT/test/gh79_abs_narrow_test_prog.v"
compare gh80_neg_min_literal_test "$WT" test/gh80_neg_min_literal_test.zbr "$OUT/control_gh80_neg_min_literal_test.txt" "$WT/test/gh80_neg_min_literal_test_prog.v"
rows=$((rows + 2))
g79_v="$WT/test/gh79_abs_narrow_test_prog.v"; g80_v="$WT/test/gh80_neg_min_literal_test_prog.v"
if ! grep -qxF 'gh79: OK' <(tr -d '\r' < "$OUT/control_gh79_abs_narrow_test.txt"); then echo "gh79: FAILED -- NO CONTROL: the Zig run did not print the fixture's last line"; fail=1
elif [ ! -f "$g79_v" ] || [ "$(grep -c "zabs_narrow(i64(.*'int\(8\|16\|32\)')" "$g79_v")" != 3 ]; then echo "gh79: FAILED -- the emitted V does not send the int8, int16 and int32 values through zabs_narrow ($(grep -c "zabs_narrow(i64(.*'int\(8\|16\|32\)')" "$g79_v" 2>/dev/null) of 3): the comparison ran something else"; fail=1
elif [ ! -f "$OUT/g75_abs_int8_min.v" ] || ! grep -q "zabs_narrow(i64(x), -128, 127, 'int8')" "$OUT/g75_abs_int8_min.v"; then echo "gh79: FAILED -- the trap program's emitted V does not reach zabs_narrow at int8"; fail=1
else echo "gh79: ok -- Math.abs of an int8, int16 and int32 just above its minimum keeps its type and prints the same on both routes (through zabs_narrow), int and byte and float with it; the int8 minimum's trap is in the gh75 row"; fi
if ! grep -qxF 'gh80: OK' <(tr -d '\r' < "$OUT/control_gh80_neg_min_literal_test.txt"); then echo "gh80: FAILED -- NO CONTROL: the Zig run did not print the fixture's last line"; fail=1
elif [ ! -f "$g80_v" ] || ! grep -q 'i8(-128)' "$g80_v" || ! grep -q 'i16(-32768)' "$g80_v" || ! grep -q 'i32(-2147483648)' "$g80_v"; then echo "gh80: FAILED -- the three minimum literals are not each one cast in the emitted V"; fail=1
elif grep -q 'i8(128)\|i16(32768)\|i32(2147483648)' "$g80_v"; then echo "gh80: FAILED -- the emitted V still casts a positive value its type cannot hold (the form V wraps)"; fail=1
elif ! grep -q 'zneg(zadd(k, 3))' "$g80_v" || ! grep -q 'zfit(zneg(i64(g)), -128, 127)' "$g80_v"; then echo "gh80: FAILED -- a negated expression no longer goes through the checked negation: the rule reached more than a literal"; fail=1
else echo "gh80: ok -- -128_i8, -32768_i16 and -2147483648_i32 are each one cast and print the same on both routes; a negated expression and a negated narrow variable still go through the checked negation"; fi
echo "── GH-81: a channel's timeout, a REAL read as an int, SIMD lanes by name (2026-12-15) ──"
# The Zig half made these trap or wait rightly (5b5b69e); this is the V route's half.
# recvTimeout was `i64(secs * 1000.0) * time.millisecond`: a NaN's cast is the C compiler's
# guess. row.asInt read every column through its text, so a REAL of 1e300 was 1 and no
# word. A SIMD type was written out as it stood and V refused the file. And a channel
# whose type was inferred was no channel to the emitter: `ch.recv_timeout` in the V.
compare gh81_chan_timeouts_test "$WT" test/gh81_chan_timeouts_test.zbr "$OUT/control_gh81_chan_timeouts_test.txt" "$WT/test/gh81_chan_timeouts_test_prog.v"
compare gh81_sqlite_real_reads_test "$WT" test/gh81_sqlite_real_reads_test.zbr "$OUT/control_gh81_sqlite_real_reads_test.txt" "$WT/test/gh81_sqlite_real_reads_test_prog.v"
rows=$((rows + 3))
g81_chan_v="$WT/test/gh81_chan_timeouts_test_prog.v"
if ! grep -qxF 'gh81 chan: OK' <(tr -d '\r' < "$OUT/control_gh81_chan_timeouts_test.txt") || ! grep -qxF 'gh81 reads: OK' <(tr -d '\r' < "$OUT/control_gh81_sqlite_real_reads_test.txt"); then echo "gh81: FAILED -- NO CONTROL: a Zig run did not print its fixture's last line"; fail=1
elif ! grep -qxF '3: x 4611686018427387904 n 4611686018427387904 x/2 2305843009213693952 n/2 2305843009213693952' <(tr -d '\r' < "$OUT/control_gh81_sqlite_real_reads_test.txt"); then echo "gh81: FAILED -- NO CONTROL: the Zig run's row of 2^62 is not the exact one the row is there to compare"; fail=1
elif [ ! -f "$g81_chan_v" ] || [ "$(grep -c 'zchan_recv_timeout\[i64\](ch, ' "$g81_chan_v")" != 10 ]; then echo "gh81: FAILED -- the inferred channel's ten receives do not each go through zchan_recv_timeout in the emitted V ($(grep -c 'zchan_recv_timeout\[i64\](ch, ' "$g81_chan_v" 2>/dev/null))"; fail=1
else echo "gh81: ok -- a channel of inferred type waits as the Zig route's does for a queued value, a negative, zero, short, infinite and 1e30 s timeout, open and closed; a REAL, an INTEGER, a NULL and a REAL expression read with asInt are the same on both routes, 2^62 and int's minimum exactly"; fi
# the two traps: stopped on both routes with the same words, the line after never printed
g81_bad=""
for t in chan_nan sqlite_real; do
  case $t in
    chan_nan)    g81_want='Chan.recvTimeout: the timeout is nan' ;;
    sqlite_real) g81_want='float conversion out of range: 1e300 does not fit in int' ;;
  esac
  cp "$WT/test/gh81_${t}_trap_test.zbr" "$OUT/g81_$t.zbr"
  (cd "$OUT" && "$ZEBRA" g81_$t.zbr > "$OUT/g81_${t}_zig_out.txt" 2> "$OUT/g81_${t}_zig_err.txt"); zrc=$?
  rm -f "$OUT/g81_$t.v"
  (cd "$OUT" && "$ZEBRA" --target v g81_$t.zbr > "$OUT/g81_${t}_emit.txt" 2>&1)
  if [ ! -f "$OUT/g81_$t.v" ]; then g81_bad="$g81_bad $t(nothing emitted: $(refusal_lines "$OUT/g81_${t}_emit.txt" | head -1 | cut -c1-90))"; continue; fi
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/g81_$t.v" > "$OUT/g81_${t}_v_out.txt" 2> "$OUT/g81_${t}_v_err.txt"); vrc=$?
  zmsg=$(grep -o 'panic: .*' "$OUT/g81_${t}_zig_err.txt" | head -1 | sed 's/^panic: //' | tr -d '\r')
  vmsg=$(grep -o 'V panic: .*' "$OUT/g81_${t}_v_err.txt" | head -1 | sed 's/^V panic: //' | tr -d '\r')
  if [ "$zrc" = 0 ] || [ "$zmsg" != "$g81_want" ] || grep -q 'SURVIVED' "$OUT/g81_${t}_zig_out.txt"; then g81_bad="$g81_bad $t(zig exit $zrc said '$zmsg': NO CONTROL)"
  elif [ "$vrc" = 0 ] || grep -q 'SURVIVED' "$OUT/g81_${t}_v_out.txt" || [ "$vmsg" != "$zmsg" ]; then g81_bad="$g81_bad $t(v exit $vrc said '$vmsg', wanted '$zmsg'; printed: $(head -c 60 "$OUT/g81_${t}_v_out.txt" | tr '\r\n' '  '))"
  elif ! diff -q <(tr -d '\r' < "$OUT/g81_${t}_v_out.txt") <(tr -d '\r' < "$OUT/g81_${t}_zig_out.txt") > /dev/null; then g81_bad="$g81_bad $t(the lines before the stop differ: v '$(head -c 60 "$OUT/g81_${t}_v_out.txt" | tr '\r\n' '  ')', zig '$(head -c 60 "$OUT/g81_${t}_zig_out.txt" | tr '\r\n' '  ')')"; fi
done
if [ -n "$g81_bad" ]; then echo "gh81 traps: FAILED -- a trap did not stop alike on both backends:$g81_bad"; fail=1
elif ! grep -qxF 'gh81 sqlite: 3' <(tr -d '\r' < "$OUT/g81_sqlite_real_v_out.txt"); then echo "gh81 traps: FAILED -- the REAL of 3.7 was not read as 3 before the stop"; fail=1
elif ! grep -q 'return zfloat_int(zr_v.f)' "$OUT/g81_sqlite_real.v" || ! grep -q 'zchan_recv_timeout\[i64\](ch, ' "$OUT/g81_chan_nan.v"; then echo "gh81 traps: FAILED -- the emitted V does not reach zfloat_int from the row, or zchan_recv_timeout from the channel: the comparison ran something else"; fail=1
else echo "gh81 traps: ok -- a NaN timeout and a REAL of 1e300 read with asInt stop on both backends with the same words, the same lines printed before, the last line never"; fi
# SIMD: refused at emit by the type's name, nothing written, nothing else refused. The
# control is a program whose names only LOOK like vector types: it must emit whole.
g81_simd_bad=""; g81_simd_n=0
for f in lane_narrow_trap lane_float_trap vec_sum_trap lanes_in_range; do
  cp "$WT/test/gh81_${f}_test.zbr" "$OUT/g81s_$f.zbr"; rm -f "$OUT/g81s_$f.v"
  (cd "$OUT" && "$ZEBRA" --target v g81s_$f.zbr > "$OUT/g81s_${f}_emit.txt" 2>&1); erc=$?
  n_simd=$(refusal_lines "$OUT/g81s_${f}_emit.txt" | grep -cE '^    the type (f16|f32|f64|i8|i16|i32|i64|u8|u16|u32|u64|bool)x[0-9]+ \(a SIMD vector: the V route has no vector types\)')
  n_all=$(refusal_lines "$OUT/g81s_${f}_emit.txt" | wc -l)
  g81_simd_n=$((g81_simd_n + n_simd))
  if [ "$erc" = 0 ] || [ -f "$OUT/g81s_$f.v" ]; then g81_simd_bad="$g81_simd_bad $f(emitted: exit $erc)"
  elif [ "$n_simd" = 0 ] || [ "$n_simd" != "$n_all" ]; then g81_simd_bad="$g81_simd_bad $f($n_simd of $n_all refusals name a SIMD type: $(refusal_lines "$OUT/g81s_${f}_emit.txt" | grep -v 'a SIMD vector' | head -1 | cut -c1-90))"; fi
done
printf 'class Box2\n    var n: int = 0\n    cue init(n: int)\n        .n = n\n    def twice(): int\n        return .n * 2\ndef main()\n    var i8x: int = 3\n    var f32x: List(int) = [1, 2]\n    var box2x4: Box2 = Box2(4)\n    print("${i8x} ${f32x.count()} ${box2x4.twice()}")\n' > "$OUT/g81s_names.zbr"; rm -f "$OUT/g81s_names.v"
(cd "$OUT" && "$ZEBRA" --target v g81s_names.zbr > "$OUT/g81s_names_emit.txt" 2>&1); g81_names_rc=$?
if [ "$g81_names_rc" != 0 ] || [ ! -f "$OUT/g81s_names.v" ] || [ "$(refusal_lines "$OUT/g81s_names_emit.txt" | wc -l)" != 0 ]; then echo "gh81 simd: FAILED -- NO CONTROL: a program whose names only look like vector types (i8x, f32x, box2x4) was not emitted whole (exit $g81_names_rc): $(refusal_lines "$OUT/g81s_names_emit.txt" | head -1 | cut -c1-120)"; fail=1
elif [ -n "$g81_simd_bad" ]; then echo "gh81 simd: FAILED -- a program with SIMD lanes was not refused by the type's name alone:$g81_simd_bad"; fail=1
else echo "gh81 simd: ok -- four programs with SIMD lanes are refused at emit, nothing written, $g81_simd_n refusals each naming the vector type and no other; names that only look like one (i8x, f32x, box2x4) emit whole"; fi
echo "── GH-83 / GH-86: a SqliteRow's value per stored type, has / isNull, a missing column (2026-12-16) ──"
# The Zig half (f2cf2bc, fec56c8) keeps each value as SQLite stored it and stops on a column
# the row does not have; this is the V route's half. Its row was a map of every column's
# TEXT (and the REALs beside it): '3.7' read as an int was V's '3.7'.i64(), a blob was cut
# at its first zero byte, asBool was "the text is '1' or 'true'", and a misspelt column
# read as 0. The row is now names and values, each value SQLite's own per stored type.
compare gh83_row_values_test "$WT" test/gh83_row_values_test.zbr "$OUT/control_gh83_row_values_test.txt" "$WT/test/gh83_row_values_test_prog.v"
compare gh86_row_asbool_test "$WT" test/gh86_row_asbool_test.zbr "$OUT/control_gh86_row_asbool_test.txt" "$WT/test/gh86_row_asbool_test_prog.v"
rows=$((rows + 1))
g83_c="$OUT/control_gh83_row_values_test.txt"; g83_v="$WT/test/gh83_row_values_test_prog.v"
if ! grep -qxF 'gh83 values: OK' <(tr -d '\r' < "$g83_c") || ! grep -qxF "text 3.7 | int 3 | float 3.7 | str '3.7' | bool true" <(tr -d '\r' < "$g83_c") || ! grep -qxF 'zero byte: text 3 blob 3' <(tr -d '\r' < "$g83_c") || ! grep -qxF 'x true i true s false not-i false' <(tr -d '\r' < "$OUT/control_gh86_row_asbool_test.txt"); then echo "gh83: FAILED -- NO CONTROL: a Zig run did not print the lines the row is there to compare (a TEXT of 3.7 read as 3, a zero byte kept, the text 'true' read as false)"; fail=1
elif [ ! -f "$g83_v" ] || ! grep -q 'row\.is_null(' "$g83_v" || ! grep -q 'row\.has(' "$g83_v" || ! grep -q 'fn zsqlite_col_val(' "$g83_v"; then echo "gh83: FAILED -- the emitted V does not call the row's is_null / has, or carries no zsqlite_col_val: the comparison ran something else"; fail=1
else echo "gh83: ok -- an INTEGER, a REAL, a TEXT, a BLOB and a NULL read with asInt / asFloat / asStr / asBool are the same on both routes (a TEXT and a BLOB by SQLite's own reading, a zero byte kept), isNull and has answer alike, asBool is a bool and the numeric test"; fi
# the two traps: stopped on both routes with the same words, the line after never printed
g83_bad=""
for t in missing_column missing_column_isnull; do
  case $t in
    missing_column)        g83_want="no column 'nmae' in this row (columns: id, x, n)" ;;
    missing_column_isnull) g83_want="no column 'c' in this row (columns: a, b)" ;;
  esac
  cp "$WT/test/gh83_${t}_trap_test.zbr" "$OUT/g83_$t.zbr"
  (cd "$OUT" && "$ZEBRA" g83_$t.zbr > "$OUT/g83_${t}_zig_out.txt" 2> "$OUT/g83_${t}_zig_err.txt"); zrc=$?
  rm -f "$OUT/g83_$t.v"
  (cd "$OUT" && "$ZEBRA" --target v g83_$t.zbr > "$OUT/g83_${t}_emit.txt" 2>&1)
  if [ ! -f "$OUT/g83_$t.v" ]; then g83_bad="$g83_bad $t(nothing emitted: $(refusal_lines "$OUT/g83_${t}_emit.txt" | head -1 | cut -c1-90))"; continue; fi
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/g83_$t.v" > "$OUT/g83_${t}_v_out.txt" 2> "$OUT/g83_${t}_v_err.txt"); vrc=$?
  zmsg=$(grep -o 'panic: .*' "$OUT/g83_${t}_zig_err.txt" | head -1 | sed 's/^panic: //' | tr -d '\r')
  vmsg=$(grep -o 'V panic: .*' "$OUT/g83_${t}_v_err.txt" | head -1 | sed 's/^V panic: //' | tr -d '\r')
  if [ "$zrc" = 0 ] || [ "$zmsg" != "$g83_want" ] || grep -q 'SURVIVED' "$OUT/g83_${t}_zig_out.txt"; then g83_bad="$g83_bad $t(zig exit $zrc said '$zmsg': NO CONTROL)"
  elif [ "$vrc" = 0 ] || grep -q 'SURVIVED' "$OUT/g83_${t}_v_out.txt" || [ "$vmsg" != "$zmsg" ]; then g83_bad="$g83_bad $t(v exit $vrc said '$vmsg', wanted '$zmsg'; printed: $(head -c 60 "$OUT/g83_${t}_v_out.txt" | tr '\r\n' '  '))"
  elif ! diff -q <(tr -d '\r' < "$OUT/g83_${t}_v_out.txt") <(tr -d '\r' < "$OUT/g83_${t}_zig_out.txt") > /dev/null; then g83_bad="$g83_bad $t(the lines before the stop differ: v '$(head -c 60 "$OUT/g83_${t}_v_out.txt" | tr '\r\n' '  ')', zig '$(head -c 60 "$OUT/g83_${t}_zig_out.txt" | tr '\r\n' '  ')')"; fi
done
rows=$((rows + 1))
if [ -n "$g83_bad" ]; then echo "gh83 traps: FAILED -- a missing column did not stop alike on both backends:$g83_bad"; fail=1
elif ! grep -qxF 'has name false has n true' <(tr -d '\r' < "$OUT/g83_missing_column_v_out.txt") || ! grep -qxF 'isNull a true' <(tr -d '\r' < "$OUT/g83_missing_column_isnull_v_out.txt"); then echo "gh83 traps: FAILED -- the lines before the stop (has on a missing and a present column, isNull on a stored NULL) were not printed on the V route"; fail=1
else echo "gh83 traps: ok -- asInt and isNull naming a column the row does not have stop on both backends with the same words (the column and the row's columns), has answered false before, the last line never"; fi
echo "── GH-85: a float inside a string, whatever expression it comes from (2026-12-15) ──"
# An expression the emitter has no type for is written into the V string as it stands, and V
# formats a float its own way (1e+20, 1e-07). Two such were found: a SqliteRow's accessors
# and a str's toFloat. The fixture prints a large and a small float from every kind of
# expression the sweep tried; values both formatters print alike would hide a third.
compare gh85_float_in_interpolation_test "$WT" test/gh85_float_in_interpolation_test.zbr "$OUT/control_gh85_float_in_interpolation_test.txt" "$WT/test/gh85_float_in_interpolation_test_prog.v"
rows=$((rows + 1))
g85_v="$WT/test/gh85_float_in_interpolation_test_prog.v"; g85_c="$OUT/control_gh85_float_in_interpolation_test.txt"
if ! grep -qxF 'gh85: OK' <(tr -d '\r' < "$g85_c") || ! grep -qxF 'row 100000000000000000000.0 41 a twice 200000000000000000000.0' <(tr -d '\r' < "$g85_c") || ! grep -qxF 'parse 100000000000000000000.0 0.0000001 sum 200000000000000000000.0' <(tr -d '\r' < "$g85_c"); then echo "gh85: FAILED -- NO CONTROL: the Zig run did not print the large and small floats in Zebra's form"; fail=1
elif [ ! -f "$g85_v" ] || ! grep -qF "'row \${zshow_f(" "$g85_v" || ! grep -qF "'parse \${zshow_f('1e20'.f64())} \${zshow_f('1e-7'.f64())}" "$g85_v"; then echo "gh85: FAILED -- a row's asFloat (hoisted or not) or a str's toFloat does not reach the runtime's float formatter in the emitted V: the hole is left to V's format"; fail=1
else echo "gh85: ok -- a large and a small float print alike on both routes from a row's accessors, a str's toFloat, a call, a method, a field, a list, a map, Math, arithmetic, a conversion, JSON, a tuple and an optional; no accessor or toFloat hole is left to V's formatter"; fi
echo "── GH-78: a module-level var named like a C library function, on both routes (2026-12-13) ──"
# The var-side sibling of the clib names row below. A module var is a V __global, and V
# writes a global into its C under its bare name: `var trunc = 5` was the C compiler's
# "incompatible types for redefinition of 'trunc'" under "nothing refused". gspell moves
# such a name aside. The control is in the emitted text: with `trunc_` written back as
# `trunc` the same V must refuse the file. A local of such a name stays as written (the
# fixture has a `floor`), which the row reads in the emitted V.
compare gh78_module_var_c_name_test "$WT" test/gh78_module_var_c_name_test.zbr "$OUT/control_gh78_module_var_c_name_test.txt" "$WT/test/gh78_module_var_c_name_test_prog.v"
rows=$((rows + 1))
g78_v="$WT/test/gh78_module_var_c_name_test_prog.v"
if [ -f "$g78_v" ]; then
  sed 's/\btrunc_\b/trunc/g' "$g78_v" > "$OUT/gh78_red.v"
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/gh78_red.v" > "$OUT/gh78_red_out.txt" 2>&1); g78rc=$?
else g78rc=-1; fi
if ! grep -qxF 'gh78: OK' <(tr -d '\r' < "$OUT/control_gh78_module_var_c_name_test.txt"); then echo "gh78: FAILED -- NO CONTROL: the Zig run did not print the fixture's last line"; fail=1
elif [ ! -f "$g78_v" ] || [ "$(grep -cE '^\s+(trunc|sin|exp|bind|index|link)_ i64$' "$g78_v")" != 6 ]; then echo "gh78: FAILED -- the six module vars are not each a __global moved aside in the emitted V ($(grep -cE '^\s+(trunc|sin|exp|bind|index|link)_ i64$' "$g78_v" 2>/dev/null) of 6)"; fail=1
elif ! grep -q 'mut floor := ' "$g78_v"; then echo "gh78: FAILED -- the local named floor is not written as itself: the rule reached a local"; fail=1
elif [ "$g78rc" = 0 ] || ! grep -q "trunc" "$OUT/gh78_red_out.txt"; then echo "gh78: FAILED -- the control did not fail: with trunc_ written back as trunc this V built the file (exit $g78rc), so the row no longer shows a collision"; fail=1
else echo "gh78: ok -- six module vars named like C library functions are moved aside and the program prints the same on both routes; a local of such a name is untouched; with one global written back bare this V refuses the file ($(grep -o "redefinition of '[a-z]*'" "$OUT/gh78_red_out.txt" | head -1))"; fi
echo "── a def named like a C library function, on both routes (2026-12-13) ──"
# V writes a main-module function into its C under its BARE name unless vlib declares
# `C.<name>` (then `main__<name>`): `def trunc(f: float): int` -- GH-75's own fixtures have
# one -- was the C compiler's "incompatible types for redefinition of 'trunc'" and no
# program. The emitter moves a def of such a name aside (CodeGenV.zbr cLibFnNames). The
# fixture's 61 defs take two ints, which no C function of their names does, so none builds
# by agreeing with a header. Its control is in the emitted text: with `trunc_` written back
# as `trunc`, the same V must refuse the file, or this V no longer collides and the row
# proves nothing about the list.
compare v_clib_names_test "$WT" test/v_clib_names_test.zbr "$OUT/control_v_clib_names_test.txt" "$WT/test/v_clib_names_test_prog.v"
rows=$((rows + 1))
if [ -f "$WT/test/v_clib_names_test_prog.v" ]; then
  sed 's/\btrunc_(/trunc(/g' "$WT/test/v_clib_names_test_prog.v" > "$OUT/clib_red.v"
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/clib_red.v" > "$OUT/clib_red_out.txt" 2>&1); clrc=$?
else clrc=-1; fi
if ! grep -qxF 'v_clib_names: OK' <(tr -d '\r' < "$OUT/control_v_clib_names_test.txt"); then echo "clib names: FAILED -- NO CONTROL: the Zig run did not print the fixture's last line"; fail=1
elif [ "$(grep -c '^fn [a-z0-9_]*_(a i64, b i64) i64' "$WT/test/v_clib_names_test_prog.v")" != 61 ]; then echo "clib names: FAILED -- $(grep -c '^fn [a-z0-9_]*_(a i64, b i64) i64' "$WT/test/v_clib_names_test_prog.v") of the fixture's 61 defs are moved aside in the emitted V; left bare: $(grep -o '^fn [a-z0-9_]*(a i64, b i64) i64' "$WT/test/v_clib_names_test_prog.v" | grep -v '_(' | cut -d'(' -f1 | cut -c4- | tr '\n' ' ')"; fail=1
elif [ "$clrc" = 0 ] || ! grep -q "trunc" "$OUT/clib_red_out.txt"; then echo "clib names: FAILED -- the control did not fail: with trunc_ written back as trunc this V built the file (exit $clrc), so the row no longer shows a collision"; fail=1
else echo "clib names: ok -- 61 defs named like C library functions are moved aside, and the program prints the same on both routes; with one written back bare this V refuses the file ($(grep -o "redefinition of '[a-z]*'" "$OUT/clib_red_out.txt" | head -1))"; fi
echo "── a builtin receiver's method through ?. and beside a class's of the same name (2026-11-17) ──"
# BUG-765 made the Zig route build `xs?.contains(5)`; its fixture was the first comparison of
# one, and it differed: the V route had no type for a builtin receiver's predicate, so the
# option of one was shown as V's `Option(true)`. Three things in CodeGenV since: a builtin
# receiver's predicate is a bool (vBuiltinBoolMethod); a string's isEmpty() is `.len == 0`
# (it was `.is_empty()`, no V string method: the V did not compile); and a builtin receiver's
# method is never typed by a declaration of the program's with the same name (with a class
# that has `def contains(...): str`, a list's contains was typed `string` and the V did not
# compile). v_optchain_bool has that class as its control: its own contains / indexOf answer
# a str on both routes, the string's and the containers' their own types.
for t in bug765_optchain_builtin_method_test v_optchain_bool_test; do
  compare "$t" "$WT" "test/$t.zbr" "$OUT/control_$t.txt" "$WT/test/${t}_prog.v"
done
rows=$((rows + 1))
if ! grep -qxF 'idx  2 nil 4 1 nil 42' "$OUT/control_v_optchain_bool_test.txt" || ! grep -qxF 'own  top:cup nil cup@top' "$OUT/control_v_optchain_bool_test.txt"; then echo "optchain: FAILED -- NO CONTROL: the Zig run did not print the string's indexOf beside the class's of the same name"; fail=1
elif ! grep -qF '.len == 0)' "$WT/test/v_optchain_bool_test_prog.v" || ! grep -qF 'zlist_contains(' "$WT/test/v_optchain_bool_test_prog.v"; then echo "optchain: FAILED -- the emitted V reaches neither the string's length test nor the list's contains: the comparison ran something else"; fail=1
elif grep -qF 'Option(' "$OUT/v_optchain_bool_test_v_out.txt" "$OUT/bug765_optchain_builtin_method_test_v_out.txt"; then echo "optchain: FAILED -- an option printed as V's own text"; fail=1
else echo "optchain: ok -- an optional predicate, an optional index and a string's isEmpty print alike on both backends, beside a class whose methods share the names"; fi
echo "── a declared optional local keeps its ? whatever its initialiser (BUG-783) ──"
# `var o: str? = "a"` was emitted `mut o := 'a'`: V types a `:=` by its value, so the local
# was a plain string, and `if o as s`, `o = nil` and `o orelse d` did not compile as V under
# "nothing refused". A declared optional local with a value that is not nil is cast to its
# declared type now (`?string('a')`, `?i64(i64(5))`). optlocal_shapes: the value as a
# literal of each scalar type, a sized int, a typed call, a value that is an option already
# (some and nil), two values the emitter has no type for (a lambda's result, a map's value
# by index), a class reference, an interface, a list, another optional local; then the
# local read by `as`, `orelse` and `!`, set to nil and set again. optlocal_more: a negative
# literal, a sum, a char, a uint8, an interpolation, an enum, a struct, a union's variant,
# a parsed JsonValue, a `catch`, an int literal for a float, a comparison, a toString(),
# a local declared inside a loop, a string's `.len` and a list's count(). optlocal_sum: a
# value the emitter has no type for that IS an option already, of a sum type (a class's own
# `at(): Tree?` on a receiver bound by `on ... as`, the compiler's `var te: Type_? =
# tupt.at(i)`): V refuses the cast of such an option to itself, and the first draft of the
# fix wrote that cast (the compiler's own four route files stopped building; this program
# was written right before the fix and must stay so). optlocal_mod is the
# control of what was right before and must stay so: a module-level optional and a field
# with a default, each with a value and with nil. Both routes' printouts are held to the
# lines written here by hand, and the emitted V is asked that a local declared without `?`
# and a nil-initialised optional are written as they were.
cat > "$OUT/optlocal_shapes.zbr" <<'ZBR'
interface Namer
    def name(): str

class Dog implements Namer
    var n: str
    cue init(n: str)
        .n = n
    def name(): str
        return .n

def mk(s: str): str
    return s + "!"

def maybe(s: str): str?
    if s == ""
        return nil
    return s

def show(o: str?): str
    if o as s
        return "some " + s
    return "none"

def main()
    var o: str? = "a"
    if o as s
        print("str [${s}]")
    var n: int? = 5
    if n as k
        print("int [${k + 1}]")
    var fl: float? = 1.5
    if fl as f
        print("float [${f + 1.0}]")
    var b: bool? = true
    if b as bb
        print("bool [${bb}]")
    var s8: int8? = 3
    if s8 as e8
        print("int8 [${e8}]")
    var c: str? = mk("x")
    print("call [${show(c)}]")
    var d: str? = maybe("y")
    print("opt [${show(d)}]")
    var e: str? = maybe("")
    print("optnil [${show(e)}]")
    var lam = def(x: str): str = x + "?"
    var u: str? = lam("z")
    print("lambda [${show(u)}]")
    var m = HashMap(str, str)()
    m["k"] = "v"
    var w: str? = m["k"]
    print("mapget [${show(w)}]")
    var r: Dog? = Dog("rex")
    if r as dog
        print("class [${dog.name()}]")
    var i0: Namer = Dog("ifc")
    var i: Namer? = i0
    if i as nm
        print("iface [${nm.name()}]")
    var xs: List(int)? = [1, 2]
    if xs as l
        print("list [${l.count()}]")
    var q: int? = n
    if q as qq
        print("copy [${qq}]")
    print("orelse [${o orelse "none"}] [${e orelse "none"}]")
    print("unwrap [${o!}]")
    o = nil
    print("nil [${o == nil}] [${show(o)}]")
    o = "again"
    print("again [${show(o)}] [${o != nil}]")
    var z: str? = nil
    print("znil [${z == nil}]")
    z = "set"
    print("zset [${show(z)}]")
    var p: str = "plain"
    print("plain [${p}]")
ZBR
compare optlocal_shapes "$OUT" optlocal_shapes.zbr "$OUT/control_optlocal_shapes.txt" "$OUT/optlocal_shapes.v"
cat > "$OUT/optlocal_mod.zbr" <<'ZBR'
var g: str? = "g"
var gn: int? = 4
var gz: str? = nil

class Holder
    var f: str? = "f"
    var k: int? = 2
    var z: str? = nil
    cue init()
        pass

def main()
    if g as s
        print("g [${s}]")
    if gn as k
        print("gn [${k + 1}]")
    print("gz [${gz == nil}]")
    g = nil
    print("gnil [${g == nil}]")
    gz = "set"
    if gz as t
        print("gzset [${t}]")
    var h = Holder()
    if h.f as hf
        print("field [${hf}]")
    if h.k as hk
        print("fieldn [${hk + 1}]")
    print("fieldz [${h.z == nil}]")
    h.f = nil
    print("fieldnil [${h.f == nil}]")
ZBR
compare optlocal_mod "$OUT" optlocal_mod.zbr "$OUT/control_optlocal_mod.txt" "$OUT/optlocal_mod.v"
cat > "$OUT/optlocal_more.zbr" <<'ZBR'
enum Color
    red
    green

struct P
    var x: int
    var s: str

union Shape
    circle: int
    label: str

def risky(n: int): int throws
    if n < 0
        raise "neg"
    return n * 2

def main()
    var neg: int? = -1
    if neg as a
        print("neg [${a}]")
    var x = 3
    var y = 4
    var sum: int? = x + y
    if sum as b
        print("sum [${b}]")
    var ch: char? = 'q'
    if ch as c
        print("char [${c}]")
    var u8v: uint8? = 200
    if u8v as d
        print("u8 [${d}]")
    var it: str? = "x${x}"
    if it as e
        print("interp [${e}]")
    var col: Color? = Color.green
    if col as f
        print("enum [${f == Color.green}]")
    var st: P? = P(1, "p")
    if st as g
        print("struct [${g.x}] [${g.s}]")
    var sh: Shape? = Shape.circle(2)
    if sh as h
        branch h
            on Shape.circle as r
                print("union [${r}]")
            on Shape.label as l
                print("union label [${l}]")
    var j: JsonValue? = Json.parse("{\"k\": 1}")
    if j as jv
        print("json [${jv.toString()}]")
    var tr: int? = risky(2) catch 0
    if tr as k
        print("catch [${k}]")
    var fn: float? = 2
    if fn as m
        print("floatlit [${m}]")
    var cmp: bool? = x < y
    if cmp as n
        print("cmp [${n}]")
    var txt: str? = x.toString()
    if txt as o
        print("tostr [${o}]")
    for q in 0..2
        var inl: int? = q
        if inl as w
            print("loop [${w}]")
    var ln: int? = "abc".len
    if ln as lk
        print("len [${lk + 1}]")
    var ys = [1, 2, 3]
    var cnt: int? = ys.count()
    if cnt as ck
        print("count [${ck}]")
ZBR
compare optlocal_more "$OUT" optlocal_more.zbr "$OUT/control_optlocal_more.txt" "$OUT/optlocal_more.v"
cat > "$OUT/optlocal_sum.zbr" <<'ZBR'
class Kids
    var items: List(Tree)
    cue init(items: List(Tree))
        .items = items
    def at(i: int): Tree?
        if i < 0 or i >= .items.count()
            return nil
        return .items[i]

union Tree
    leaf: int
    kids: Kids

def describe(t: Tree): str
    branch t
        on Tree.leaf as n
            return "leaf ${n}"
        on Tree.kids as ks
            var k0: Tree? = ks.at(0)
            var k9: Tree? = ks.at(9)
            var tail: str = " ninth none"
            if k9 as ninth
                tail = " ninth (" + describe(ninth) + ")"
            if k0 as first
                return "first (" + describe(first) + ")" + tail
            return "first none" + tail

def main()
    var xs = List(Tree)()
    xs.add(Tree.leaf(7))
    xs.add(Tree.leaf(8))
    print("sumat [${describe(Tree.kids(Kids(xs)))}]")
ZBR
compare optlocal_sum "$OUT" optlocal_sum.zbr "$OUT/control_optlocal_sum.txt" "$OUT/optlocal_sum.v"
rows=$((rows + 1))
ol_bad=""
for o in "$OUT/control_optlocal_shapes.txt" "$OUT/optlocal_shapes_v_out.txt"; do
  [ -f "$o" ] || { ol_bad="$ol_bad no-$(basename "$o")"; continue; }
  for want in 'str [a]' 'int [6]' 'float [2.5]' 'bool [true]' 'int8 [3]' 'call [some x!]' 'opt [some y]' 'optnil [none]' \
              'lambda [some z?]' 'mapget [some v]' 'class [rex]' 'iface [ifc]' 'list [2]' 'copy [5]' 'orelse [a] [none]' \
              'unwrap [a]' 'nil [true] [none]' 'again [some again] [true]' 'znil [true]' 'zset [some set]' 'plain [plain]'; do
    grep -qxF "$want" "$o" || ol_bad="$ol_bad $(basename "$o"):$(echo "$want" | cut -d' ' -f1)"
  done
  [ "$(wc -l < "$o")" = 21 ] || ol_bad="$ol_bad $(basename "$o"):$(wc -l < "$o")-lines-not-21"
done
for o in "$OUT/control_optlocal_mod.txt" "$OUT/optlocal_mod_v_out.txt"; do
  [ -f "$o" ] || { ol_bad="$ol_bad no-$(basename "$o")"; continue; }
  for want in 'g [g]' 'gn [5]' 'gz [true]' 'gnil [true]' 'gzset [set]' 'field [f]' 'fieldn [3]' 'fieldz [true]' 'fieldnil [true]'; do
    grep -qxF "$want" "$o" || ol_bad="$ol_bad $(basename "$o"):$(echo "$want" | cut -d' ' -f1)"
  done
done
for o in "$OUT/control_optlocal_more.txt" "$OUT/optlocal_more_v_out.txt"; do
  [ -f "$o" ] || { ol_bad="$ol_bad no-$(basename "$o")"; continue; }
  for want in 'neg [-1]' 'sum [7]' 'char [q]' 'u8 [200]' 'interp [x3]' 'enum [true]' 'struct [1] [p]' 'union [2]' 'json [{"k":1}]' \
              'catch [4]' 'floatlit [2.0]' 'cmp [true]' 'tostr [3]' 'loop [0]' 'loop [1]' 'len [4]' 'count [3]'; do
    grep -qxF "$want" "$o" || ol_bad="$ol_bad $(basename "$o"):$(echo "$want" | cut -d' ' -f1)"
  done
done
for o in "$OUT/control_optlocal_sum.txt" "$OUT/optlocal_sum_v_out.txt"; do
  [ -f "$o" ] || { ol_bad="$ol_bad no-$(basename "$o")"; continue; }
  grep -qxF 'sumat [first (leaf 7) ninth none]' "$o" || ol_bad="$ol_bad $(basename "$o"):sumat"
done
# the two controls of the entry, asked of the emitted V: a local declared without `?` is not
# cast to an option, and a nil-initialised optional is written as it was
if [ -f "$OUT/optlocal_shapes.v" ]; then
  grep -qxF "	mut p := 'plain'" "$OUT/optlocal_shapes.v" || ol_bad="$ol_bad plain-local-not-written-as-before"
  grep -qxF '	mut z := ?string(none)' "$OUT/optlocal_shapes.v" || ol_bad="$ol_bad nil-optional-not-written-as-before"
  # and the witness that the row looks at the declarations at all: the first one carries its `?`
  grep -qF 'mut o := ?string(' "$OUT/optlocal_shapes.v" || ol_bad="$ol_bad the-optional-local-is-not-declared-as-an-option"
else ol_bad="$ol_bad no-optlocal_shapes.v"; fi
if [ -n "$ol_bad" ]; then echo "optlocal: FAILED --$ol_bad"; fail=1
else echo "optlocal: ok -- a declared optional local is an option on the V route for thirty-two initialisers (scalars and their edges, a call, an option, an untyped value, a class, an interface, a struct, an enum, a union, a list, a JsonValue, a catch, an untyped option of a sum type, another optional, inside a loop), read by as / orelse / !, set to nil and set again; module-level and field optionals, a plain local and a nil-initialised optional unchanged; both routes print the lines written by hand"; fi
echo "── a class value into an interface-typed field default or declared local (BUG-795) ──"
# Found running BUG-784's fixture on this route. `var k: Namer? = Dog("d")` as a FIELD
# default (plain `Namer` too, in a class or a struct) was written `k ?Namer = new_dog(..)`,
# which V refuses ("field is not reference but default value is reference"); and a DECLARED
# plain interface local, `var p: Namer = Dog("a")`, was written `mut p := new_dog(..)`, a
# &Dog to V, so the next `p = Cat("b")` did not compile -- both under "nothing refused".
# The value is cast to the slot's interface. iface_slot: a declared local from a
# constructor and from a named object (which the interface must SHARE: the object is
# renamed through its own name and read through the interface), each then given another
# implementing class; field defaults plain and optional in a class and plain in a struct,
# reassigned; a declared local inside a function returned as the interface; a module-level
# interface variable (unchanged: it was right); a list of the interface filled from one
# local holding two classes in turn. Both routes are held to lines written by hand.
cat > "$OUT/iface_slot.zbr" <<'ZBR'
interface Namer
    def name(): str

class Dog implements Namer
    var nm: str
    cue init(nm: str)
        .nm = nm
    def name(): str
        return "dog " + .nm

class Cat implements Namer
    var nm: str
    cue init(nm: str)
        .nm = nm
    def name(): str
        return "cat " + .nm

class Box
    var j: Namer = Dog("plainfield")
    var k: Namer? = Dog("optfield")
    var e: Namer? = nil

struct Pair
    var a: Namer = Cat("structfield")
    var n: int = 0

var top: Namer = Dog("top")

def pick(first: bool): Namer
    var r: Namer = Dog("picked")
    if not first
        r = Cat("picked")
    return r

def main()
    var p: Namer = Dog("first")
    var s1 = p.name()
    p = Cat("second")
    print("local [${s1}] [${p.name()}]")
    var d = Dog("ident")
    var q: Namer = d
    d.nm = "shared"
    var s2 = q.name()
    q = Cat("third")
    d.nm = "renamed"
    print("ident [${s2}] [${q.name()}] [${d.name()}]")
    var bx = Box()
    var s3 = bx.j.name()
    bx.j = Cat("j2")
    var s4 = "none"
    if bx.k as kv
        s4 = kv.name()
    bx.k = Cat("k2")
    var s5 = "none"
    if bx.k as kv2
        s5 = kv2.name()
    print("field [${s3}] [${bx.j.name()}] [${s4}] [${s5}] [${bx.e == nil}]")
    var pr = Pair()
    print("struct [${pr.a.name()}] [${pr.n}]")
    var r1 = pick(true)
    var r2 = pick(false)
    print("call [${r1.name()}] [${r2.name()}]")
    var t1 = top.name()
    top = Cat("top2")
    print("module [${t1}] [${top.name()}]")
    var xs = List(Namer)()
    var w: Namer = Dog("listed")
    xs.add(w)
    w = Cat("listed")
    xs.add(w)
    for x in xs
        print("walk [${x.name()}]")
ZBR
compare iface_slot "$OUT" iface_slot.zbr "$OUT/control_iface_slot.txt" "$OUT/iface_slot.v"
rows=$((rows + 1))
is_bad=""
for o in "$OUT/control_iface_slot.txt" "$OUT/iface_slot_v_out.txt"; do
  [ -f "$o" ] || { is_bad="$is_bad no-$(basename "$o")"; continue; }
  while IFS= read -r want; do
    grep -qxF "$want" "$o" || is_bad="$is_bad $(basename "$o"):$(echo "$want" | cut -d'[' -f1 | tr ' ' '_')"
  done <<'WANT'
local [dog first] [cat second]
ident [dog shared] [cat third] [dog renamed]
field [dog plainfield] [cat j2] [dog optfield] [cat k2] [true]
struct [cat structfield] [0]
call [dog picked] [cat picked]
module [dog top] [cat top2]
walk [dog listed]
walk [cat listed]
WANT
  [ "$(wc -l < "$o")" = 8 ] || is_bad="$is_bad $(basename "$o"):$(wc -l < "$o")-lines-not-8"
done
if [ -n "$is_bad" ]; then echo "iface_slot: FAILED --$is_bad"; fail=1
else echo "iface_slot: ok -- a class value into an interface-typed field default (plain and optional, class and struct) and into a declared plain interface local is the interface on the V route: eight lines written by hand, the local taking another implementing class and sharing the object it was made from"; fi
echo "── a lambda's body and an else-if condition share the outer emitter's tables (BUG-797) ──"
# The V emitter writes a statement-bodied lambda's body, and probes an `else if` condition,
# through a nested emitter (CodeGenV.cloneContext). It did not share the printer helpers
# (BUG-723's zshow_hN, numbered by a table), the own-toString / field-list / derived-hash
# tables or the module variables' deduplicated spellings. Inside, a helper was numbered from
# 0 again and its text dropped: V refused the file ("unknown function: zshow_h0") -- or,
# when the outer function had already made helper 0 for another type, ran THAT one, and a
# list of strings printed as addresses; and a module variable whose snake-case spelling a
# sibling's collides with read the sibling. All under "nothing refused".
# nested_silent is the two SILENT shapes alone (it compiled before the fix and printed
# `in [[[4822296], ...]] [1] [1]`): only a line written by hand catches those.
# nested_emit: a list of lists of str and of int, a class with its own toString, a list of a
# class without one, an optional, a map of lists and the two colliding module variables,
# each inside a lambda; a nested list in an `else if` condition; the outer function's own
# prints before and after. A derived hash() inside a lambda is refused by name, as outside
# (BUG-782a), where V met a method that does not exist.
cat > "$OUT/nested_silent.zbr" <<'ZBR'
var myVal: int = 1
var my_val: int = 2

def main()
    var xss = [[1, 2], [3]]
    print("out [${xss}] [${myVal}] [${my_val}]")
    var yss = [["a"], ["b", "c"]]
    var f = def(): str
        var s = "in [${yss}] [${myVal}] [${my_val}]"
        return s
    print(f())
ZBR
cat > "$OUT/nested_emit.zbr" <<'ZBR'
class Dog
    var nm: str
    cue init(nm: str)
        .nm = nm
    cue toString(): str
        return "Dog<${.nm}>"

class Cat
    var nm: str
    var age: int
    cue init(nm: str, age: int)
        .nm = nm
        .age = age

var myVal: int = 1
var my_val: int = 2

def pick(xss: List(List(int)), n: int): str
    if n < 0
        return "neg"
    else if "${xss}" == "[[1, 2]]"
        return "pair"
    return "other"

def main()
    var xss = [[1, 2], [3]]
    print("outer [${xss}]")
    var yss = [["a"], ["b", "c"]]
    var f = def(): str
        var s = "strs [${yss}]"
        return s
    print(f())
    var g = def(): str
        var s = "ints [${xss}]"
        return s
    print(g())
    var d = Dog("rex")
    var cs = [Cat("a", 1), Cat("b", 2)]
    var h = def(): str
        var s = "own [${d}] [${d.toString()}] [${cs}]"
        return s
    print(h())
    var o: int? = 5
    var m = HashMap(str, List(int))()
    m.set("k", [1])
    var j = def(): str
        var s = "opt [${o}] [${m}]"
        return s
    print(j())
    var q = def(): str
        var s = "module [${myVal}] [${my_val}]"
        return s
    print(q())
    print("elif [${pick([[1, 2]], 1)}] [${pick([[3]], 1)}]")
    print("after [${yss}] [${xss}]")
ZBR
cat > "$OUT/nested_dhash.zbr" <<'ZBR'
@derive(Hash)
struct Key
    var a: int

def main()
    var k = Key(3)
    var f = def(): bool
        var h = k.hash()
        return h == h
    print(f())
ZBR
compare nested_silent "$OUT" nested_silent.zbr "$OUT/control_nested_silent.txt" "$OUT/nested_silent.v"
compare nested_emit "$OUT" nested_emit.zbr "$OUT/control_nested_emit.txt" "$OUT/nested_emit.v"
rows=$((rows + 1))
ne_bad=""
for o in "$OUT/control_nested_silent.txt" "$OUT/nested_silent_v_out.txt"; do
  [ -f "$o" ] || { ne_bad="$ne_bad no-$(basename "$o")"; continue; }
  while IFS= read -r want; do
    grep -qxF "$want" "$o" || ne_bad="$ne_bad $(basename "$o"):$(echo "$want" | cut -d'[' -f1 | tr ' ' '_')"
  done <<'WANT'
out [[[1, 2], [3]]] [1] [2]
in [[["a"], ["b", "c"]]] [1] [2]
WANT
  [ "$(wc -l < "$o")" = 2 ] || ne_bad="$ne_bad $(basename "$o"):$(wc -l < "$o")-lines-not-2"
done
for o in "$OUT/control_nested_emit.txt" "$OUT/nested_emit_v_out.txt"; do
  [ -f "$o" ] || { ne_bad="$ne_bad no-$(basename "$o")"; continue; }
  while IFS= read -r want; do
    grep -qxF "$want" "$o" || ne_bad="$ne_bad $(basename "$o"):$(echo "$want" | cut -d'[' -f1 | tr ' ' '_')"
  done <<'WANT'
outer [[[1, 2], [3]]]
strs [[["a"], ["b", "c"]]]
ints [[[1, 2], [3]]]
own [Dog<rex>] [Dog<rex>] [[Cat{nm: "a", age: 1}, Cat{nm: "b", age: 2}]]
opt [5] [{k: [1]}]
module [1] [2]
elif [pair] [other]
after [[["a"], ["b", "c"]]] [[[1, 2], [3]]]
WANT
  [ "$(wc -l < "$o")" = 8 ] || ne_bad="$ne_bad $(basename "$o"):$(wc -l < "$o")-lines-not-8"
done
(cd "$OUT" && "$ZEBRA" --target v nested_dhash.zbr > "$OUT/nested_dhash_emit.txt" 2>&1)
grep -qF 'the hash() that @derive(Hash) writes for Key' "$OUT/nested_dhash_emit.txt" || ne_bad="$ne_bad derived-hash-in-a-lambda-not-refused"
if [ -n "$ne_bad" ]; then echo "nested_emit: FAILED --$ne_bad"; fail=1
else echo "nested_emit: ok -- inside a lambda's body and an else-if condition a container, a class, an optional and a colliding module variable print what they print outside: ten lines written by hand on both routes, and a derived hash() there is refused by name"; fi
echo "── a method on an interface value that is not a name (BUG-796) ──"
# An interface's methods are all under V's `mut:` (a class's methods are `mut self`), so V
# refuses one on a value that is no lvalue: `pick(x).name()`, `xs[0].name()`,
# `k.get().name()` -- "cannot pass expression as `mut`", twenty-two times in this program,
# under "nothing refused". Each such call goes through a helper that takes the interface by
# value (one per interface method, made at its first use, after the program). A line bound
# before the statement, which is what a mutating call on a class gets, would have run the
# receiver ahead of a short-circuit: the `short` line walks i up to xs.count() INCLUSIVE with
# `i < xs.count() and xs[i].name() == ..` (an element read at i == count traps), and the
# `skipped` line counts the calls a false left side must not make. Also: the receiver as an
# element by [] and by at(), a method's result, a call's result in a statement, an `if`, a
# `while` condition, a concatenation, an `else if` condition and a lambda's body; a void
# method that renames the object (read back through its own name: the helper shares it); an
# optional and a throwing return; an interface-typed argument; a method the interface
# embeds from another; an optional interface local narrowed by `if opn != nil` (its read is
# an unwrap expression). Both routes are held to lines written by hand.
cat > "$OUT/iface_recv.zbr" <<'ZBR'
interface Namer
    def name(): str
    def rename(nn: str)
    def greet(times: int): str
    def find(key: str): str?
    def risky(key: str): str throws
    def meet(other: Namer): str

interface Pet implements Namer
    def legs(): int

class Dog implements Pet
    var nm: str
    cue init(nm: str)
        .nm = nm
    def name(): str
        return "dog " + .nm
    def rename(nn: str)
        .nm = nn
    def greet(times: int): str
        var out = ""
        for i in 0..times
            out = out + "woof"
        return out
    def find(key: str): str?
        if key == .nm
            return "found " + key
        return nil
    def risky(key: str): str throws
        if key == "bad"
            raise "bad key"
        return "ok " + key
    def meet(other: Namer): str
        return .nm + " meets " + other.name()
    def legs(): int
        return 4

class Kennel
    var d: Namer
    cue init()
        .d = Dog("kept")
    def get(): Namer
        return .d

var picks: int = 0

def pick(s: str): Namer
    picks = picks + 1
    return Dog(s)

def pet(s: str): Pet
    return Dog(s)

def chain(n: int): str
    if n < 0
        return "neg"
    else if pick("e").name() == "dog e"
        return "elif"
    return "other"

def main()
    var xs = List(Namer)()
    xs.add(pick("a"))
    xs.add(pick("b"))
    print("index [${xs[0].name()}] [${xs.at(1).name()}]")
    var k = Kennel()
    print("method [${k.get().name()}] [${k.get().greet(1)}] [${k.get().greet(2)}]")
    var s = pick("stmt").name()
    print("stmt [${s}]")
    if pick("c").name() == "dog c"
        print("cond ok")
    var hits = ""
    var i = 0
    while i <= xs.count()
        if i < xs.count() and xs[i].name() == "dog b"
            hits = hits + "b@${i} "
        i = i + 1
    print("short [${hits}] [${i}]")
    var before = picks
    if i < 0 and pick("never").name() == "dog never"
        print("wrong")
    print("skipped [${picks - before}]")
    var n = 0
    while pick("w").name().len > n
        n = n + 1
    print("while [${n}]")
    print("arg [" + pick("arg").name() + "]")
    var d = Dog("own")
    var held = List(Namer)()
    held.add(d)
    held[0].rename("renamed")
    print("shared [${d.name()}] [${held[0].name()}]")
    print("opt [${pick("q").find("q") orelse "none"}] [${pick("q").find("z") orelse "none"}]")
    var r1 = pick("t").risky("good") catch "caught"
    var r2 = pick("t").risky("bad") catch "caught"
    print("throws [${r1}] [${r2}]")
    var dn: Namer = d
    print("refarg [${pick("x").meet(dn)}]")
    print("embed [${pet("p").name()}] [${pet("p").legs()}]")
    print("elif [${chain(1)}]")
    var f = def(t: str): str
        var inner = pick(t).name()
        return inner
    print("lambda [${f("lam")}]")
    var opn: Namer? = pick("n")
    if opn != nil
        print("narrow [${opn.name()}]")
ZBR
compare iface_recv "$OUT" iface_recv.zbr "$OUT/control_iface_recv.txt" "$OUT/iface_recv.v"
rows=$((rows + 1))
ir_bad=""
for o in "$OUT/control_iface_recv.txt" "$OUT/iface_recv_v_out.txt"; do
  [ -f "$o" ] || { ir_bad="$ir_bad no-$(basename "$o")"; continue; }
  while IFS= read -r want; do
    grep -qxF "$want" "$o" || ir_bad="$ir_bad $(basename "$o"):$(echo "$want" | cut -d'[' -f1 | tr ' ' '_')"
  done <<'WANT'
index [dog a] [dog b]
method [dog kept] [woof] [woofwoof]
stmt [dog stmt]
cond ok
short [b@1 ] [3]
skipped [0]
while [5]
arg [dog arg]
shared [dog renamed] [dog renamed]
opt [found q] [none]
throws [ok good] [caught]
refarg [x meets dog renamed]
embed [dog p] [4]
elif [elif]
lambda [dog lam]
narrow [dog n]
WANT
  [ "$(wc -l < "$o")" = 16 ] || ir_bad="$ir_bad $(basename "$o"):$(wc -l < "$o")-lines-not-16"
done
# the helpers are made only where such a call is written: a program without one carries none
grep -q "^fn zifc_" "$OUT/iface_recv.v" 2>/dev/null || ir_bad="$ir_bad no-helper-in-iface_recv.v"
grep -q "^fn zifc_" "$OUT/iface_slot.v" 2>/dev/null && ir_bad="$ir_bad a-helper-in-iface_slot.v-which-calls-none"
if [ -n "$ir_bad" ]; then echo "iface_recv: FAILED --$ir_bad"; fail=1
else echo "iface_recv: ok -- a method on an interface value that is not a name compiles and answers on the V route: sixteen lines written by hand, the short-circuit and the loop condition in order, the object shared, and no helper in a program that makes no such call"; fi
echo "── an expression lambda with no declared return type; a lambda's parameters typed in its body (BUG-804) ──"
# `run(def(x: int) = x + 1)` was written `Fn(fn (x i64) { return (x + 1) })`: no return type,
# and V refuses it ("unexpected argument, current function does not return anything"), under
# "nothing refused". The lambda takes its expression's type when it declares none. For that
# the parameters had to be in the emitter's type table while the body is written -- they
# were names only, so a parameter was typed as whatever outer local shared its name:
# `var x = "outer"` / `def(x: int) = x + 10` wrote a string concatenation. lam_ret: such a
# lambda returning an int, a bool and a str, passed to a sig-typed parameter of a function
# and of a method, and bound to a local; the shadowing parameter; a captured local; a
# declared return type (the control); a lambda inside a lambda whose parameter shadows the
# outer lambda's under another type. Both routes are held to lines written by hand.
cat > "$OUT/lam_ret.zbr" <<'ZBR'
sig Fn(x: int): int
sig Pred(s: str): bool
sig Mk(n: int): str

def run(g: Fn): int
    return g(4)

def check(p: Pred, s: str): bool
    return p(s)

def make(m: Mk): str
    return m(3)

class Sq
    def apply(g: Fn): int
        return g(5)

def main()
    print("fn [${run(def(x: int) = x + 1)}] [${Sq().apply(def(x: int) = x * 2)}]")
    print("pred [${check(def(s: str) = s.len > 2, "abc")}] [${check(def(s: str) = s == "no", "abc")}]")
    print("str [${make(def(n: int) = "n${n}")}]")
    var x = "outer"
    var f = def(x: int) = x + 10
    print("shadow [${f(1)}] [${x}]")
    var k = 7
    var g = def(a: int) = a + k
    print("capture [${g(1)}]")
    var h = def(a: int): int = a - 1
    print("declared [${h(1)}]")
    var outerf = def(n: int): int
        var innerf = def(n: str) = n + "!"
        return n + innerf("a").len
    print("nested [${outerf(2)}] [${f(2)}]")
ZBR
compare lam_ret "$OUT" lam_ret.zbr "$OUT/control_lam_ret.txt" "$OUT/lam_ret.v"
rows=$((rows + 1))
lr_bad=""
for o in "$OUT/control_lam_ret.txt" "$OUT/lam_ret_v_out.txt"; do
  [ -f "$o" ] || { lr_bad="$lr_bad no-$(basename "$o")"; continue; }
  while IFS= read -r want; do
    grep -qxF "$want" "$o" || lr_bad="$lr_bad $(basename "$o"):$(echo "$want" | cut -d'[' -f1 | tr ' ' '_')"
  done <<'WANT'
fn [5] [10]
pred [true] [false]
str [n3]
shadow [11] [outer]
capture [8]
declared [0]
nested [4] [12]
WANT
  [ "$(wc -l < "$o")" = 7 ] || lr_bad="$lr_bad $(basename "$o"):$(wc -l < "$o")-lines-not-7"
done
if [ -n "$lr_bad" ]; then echo "lam_ret: FAILED --$lr_bad"; fail=1
else echo "lam_ret: ok -- an expression lambda with no declared return type returns its expression's type on the V route, and a parameter that shadows an outer local is its own: seven lines written by hand on both routes"; fi
echo "── == on the V route is the one rule the Zig runtime decides it by (BUG-786, BUG-782b) ──"
# The Zig route decides `==` one way wherever it is asked (BUG-787/789/790, _zbr_val_eql):
# an optional side -- both nil equal, one nil not, else the values; a str by content; a
# container structurally, each element by the rule; a class or struct that declares
# `cue equals` by it; a struct without one field by field (what @derive(Eq) writes); a
# class without one by IDENTITY; a union by its variant, then the payload by the rule.
# The V route wrote V's own `==`, which is another rule, and said "nothing refused":
# two references were dereferenced and compared field by field (two distinct objects
# with equal fields were equal, and a `cue equals` was never called), an optional beside
# a class value was always false, a list of lists never equal; `x in xs` and a derived
# struct's `.equals()` did not compile. A type V's `==` gets wrong now goes through a
# helper per type (CodeGenV.eqFn), written after the program.
# eq_silent is the SILENT shapes alone: it compiled before the fix and printed nine of
# its fourteen answers wrong, so only lines written by hand catch it. eq_cls: identity,
# a `cue equals`, contains / `in` over both, an optional side, an enum (V's own, the
# control). eq_cont: lists, nested lists, maps, sets, a map of lists, a list of objects.
# eq_struct: a derived struct with a list field, a reference field, a `cue equals` field
# in a list and in an optional; contains, an optional side, `.equals()`, a struct's own
# `cue equals`. eq_derive: `.equals()` on a derived struct from every position a call is
# written in (BUG-782b). eq_union: a union's variant, a str and a reference payload, a
# union in a derived struct's field and in a list. eq_param: the needle of contains / `in`
# or a side of `==` is a PARAMETER -- a class one is `mut x C` on this route, and V infers
# a generic helper's type from it as C where the list holds &C, so the helper calls carry
# their type argument (the first build of the rule failed 52 of the engine's roots on this,
# and no program of this row had a parameter for a needle). Every line is held on both routes to
# lines written by hand. eq_union_rule is two shapes the ZIG route answers wrong today
# (BUG-806: a direct `==` on two union values with a container or a `cue equals`
# payload): the V route alone is held, and the row says when the Zig route joins it.
# An interface value: a List of them answers contains() by identity (eq_iface_has) -- held
# on the V route alone as well, since under the pinned Zig (0.17.1) the Zig route does not
# compile it (the runtime's struct branch reads `info.fields`); it runs under Zig 0.16 and
# prints the same line. `==` on two of them is the Zig route's rule since BUG-810 (BUG-788:
# the same concrete type, then that type's own rule; two different concrete types are
# unequal): eq_iface is held on both routes, and test/bug788_iface_eq_test.zbr -- a class
# with a `cue equals`, an interface against a class value, an optional interface, a
# parameter, a List -- is compared. Until BUG-810 this row held the REFUSAL, and tripped
# the day the Zig route began to run the program (2026-11-25), which is what it was for.
eq_bad=""
eq_hold() {   # <name> <lines> [v]: the hand-written lines on stdin, held whole on both routes (v: the V route alone)
  local name=$1 n=$2 only=${3:-} want="$OUT/eq_want_$1.txt" o
  cat > "$want"
  [ "$(wc -l < "$want")" = "$n" ] || eq_bad="$eq_bad $name:the-row-holds-$(wc -l < "$want")-lines-not-$n"
  for o in "$OUT/control_$name.txt" "$OUT/${name}_v_out.txt"; do
    [ "$only" = v ] && [ "$o" = "$OUT/control_$name.txt" ] && continue
    [ -f "$o" ] || { eq_bad="$eq_bad no-$(basename "$o")"; continue; }
    diff -q "$want" "$o" > /dev/null || eq_bad="$eq_bad $(basename "$o"):$(diff "$want" "$o" | grep -c '^<')-of-$n-lines-differ"
  done
}
cat > "$OUT/eq_silent.zbr" <<'ZBR'
class Dog
    var nm: str
    cue init(nm: str)
        .nm = nm

class Tag
    var id: int
    var note: str
    cue init(id: int, note: str)
        .id = id
        .note = note
    cue equals(other: Tag): bool
        return .id == other.id

def main()
    var a = Dog("a")
    var b = Dog("a")
    var c = a
    print("identity [${a == b}] [${a == c}] [${a != b}]")
    var t1 = Tag(1, "x")
    var t2 = Tag(1, "y")
    var t3 = Tag(2, "x")
    print("cue [${t1 == t2}] [${t1 == t3}] [${t1 != t2}] [${t1.equals(t2)}]")
    var o: Tag? = t1
    var n: Tag? = nil
    print("opt [${o == t2}] [${o == t3}] [${n == t1}] [${t2 == o}]")
    var xss = [[1], [2, 3]]
    var yss = [[1], [2, 3]]
    var zss = [[1], [2, 4]]
    print("nested [${xss == yss}] [${xss == zss}] [${xss != yss}]")
ZBR
cat > "$OUT/eq_cls.zbr" <<'ZBR'
class Dog
    var nm: str
    cue init(nm: str)
        .nm = nm

class Tag
    var id: int
    var note: str
    cue init(id: int, note: str)
        .id = id
        .note = note
    cue equals(other: Tag): bool
        return .id == other.id

enum Color
    red
    green

def main()
    var a = Dog("a")
    var b = Dog("a")
    var c = a
    print("identity [${a == b}] [${a == c}] [${a != b}]")
    var t1 = Tag(1, "x")
    var t2 = Tag(1, "y")
    var t3 = Tag(2, "x")
    print("cue [${t1 == t2}] [${t1 == t3}] [${t1 != t2}] [${t1.equals(t2)}]")
    var ds = [a]
    print("has [${ds.contains(a)}] [${ds.contains(b)}] [${a in ds}] [${b in ds}]")
    var ts = [t1]
    print("hascue [${ts.contains(t2)}] [${ts.contains(t3)}] [${t2 in ts}]")
    var o: Tag? = t1
    var n: Tag? = nil
    print("opt [${o == t2}] [${o == t3}] [${n == t1}] [${t2 == o}]")
    print("enum [${Color.red == Color.red}] [${Color.red == Color.green}]")
ZBR
cat > "$OUT/eq_cont.zbr" <<'ZBR'
class Dog
    var nm: str
    cue init(nm: str)
        .nm = nm

def main()
    var xs = [1, 2, 3]
    var ys = [1, 2, 3]
    var zs = [1, 2]
    print("ints [${xs == ys}] [${xs == zs}] [${xs != ys}]")
    var ss = ["a", "b"]
    var st = ["a", "b"]
    print("strs [${ss == st}]")
    var xss = [[1], [2, 3]]
    var yss = [[1], [2, 3]]
    var zss = [[1], [2, 4]]
    print("nested [${xss == yss}] [${xss == zss}]")
    var m1 = HashMap(str, int)()
    m1.set("a", 1)
    var m2 = HashMap(str, int)()
    m2.set("a", 1)
    var m3 = HashMap(str, int)()
    m3.set("a", 2)
    print("maps [${m1 == m2}] [${m1 == m3}]")
    var d = Dog("a")
    var d1 = [d]
    var d2 = [d]
    var d3 = [Dog("a")]
    print("objs [${d1 == d2}] [${d1 == d3}]")
    print("in [${[1] in xss}] [${[9] in xss}] [${xss.contains([2, 3])}]")
    var s1 = Set(int)()
    s1.add(1)
    s1.add(2)
    var s2 = Set(int)()
    s2.add(2)
    s2.add(1)
    var s3 = Set(int)()
    s3.add(3)
    print("sets [${s1 == s2}] [${s1 == s3}]")
    var ml1 = HashMap(str, List(int))()
    ml1.set("k", [1, 2])
    var ml2 = HashMap(str, List(int))()
    ml2.set("k", [1, 2])
    var ml3 = HashMap(str, List(int))()
    ml3.set("k", [1, 9])
    print("maplists [${ml1 == ml2}] [${ml1 == ml3}] [${ml1 != ml2}]")
ZBR
cat > "$OUT/eq_struct.zbr" <<'ZBR'
class Dog
    var nm: str
    cue init(nm: str)
        .nm = nm

class Tag
    var id: int
    var note: str
    cue init(id: int, note: str)
        .id = id
        .note = note
    cue equals(other: Tag): bool
        return .id == other.id

@derive(Eq)
struct P
    var x: int
    var s: str

@derive(Eq)
struct L
    var x: int
    var xs: List(int)

@derive(Eq)
struct R
    var d: Dog
    var p: P

@derive(Eq)
struct Tg
    var t: Tag
    var ts: List(Tag)
    var o: Tag?

struct Kd
    var id: int
    var note: str
    cue equals(other: Kd): bool
        return .id == other.id

def mk(x: int): P
    return P(x, "a")

def main()
    print("plain [${P(1, "a") == P(1, "a")}] [${P(1, "a") == P(1, "b")}] [${P(1, "a") != P(1, "a")}]")
    print("list field [${L(1, [1, 2]) == L(1, [1, 2])}] [${L(1, [1, 2]) == L(1, [1, 3])}]")
    var d = Dog("a")
    print("ref field [${R(d, P(1, "a")) == R(d, P(1, "a"))}] [${R(d, P(1, "a")) == R(Dog("a"), P(1, "a"))}] [${R(d, P(1, "a")) == R(d, P(2, "a"))}]")
    var t1 = Tg(Tag(1, "x"), [Tag(2, "a")], Tag(3, "p"))
    var t2 = Tg(Tag(1, "y"), [Tag(2, "b")], Tag(3, "q"))
    var t3 = Tg(Tag(1, "x"), [Tag(9, "a")], Tag(3, "p"))
    var t4 = Tg(Tag(1, "x"), [Tag(2, "a")], nil)
    var t5 = Tg(Tag(1, "z"), [Tag(2, "c")], nil)
    print("cue field [${t1 == t2}] [${t1 == t3}] [${t4 == t5}] [${t1 == t4}]")
    var ps = [P(0, "z"), P(1, "a")]
    print("has [${ps.contains(P(1, "a"))}] [${ps.contains(P(2, "a"))}] [${P(1, "a") in ps}]")
    var o: P? = P(1, "a")
    var n: P? = nil
    print("opt [${o == P(1, "a")}] [${o == P(1, "b")}] [${n == P(1, "a")}] [${P(1, "a") == o}] [${o != P(1, "a")}]")
    print("equals [${P(1, "a").equals(P(1, "a"))}] [${L(1, [1, 2]).equals(L(1, [1, 3]))}] [${mk(1).equals(mk(1))}]")
    var k1 = Kd(1, "x")
    var k2 = Kd(1, "y")
    var ks = [k1]
    print("struct cue [${k1 == k2}] [${k1 == Kd(2, "x")}] [${ks.contains(k2)}] [${[k1] == [k2]}]")
    var pss = [[P(1, "a")], [P(2, "b")]]
    print("nested [${pss == [[P(1, "a")], [P(2, "b")]]}] [${pss == [[P(1, "a")], [P(2, "c")]]}]")
ZBR
cat > "$OUT/eq_derive.zbr" <<'ZBR'
enum Color
    red
    green

class Dog
    var name: str
    cue init(name: str)
        .name = name

@derive(Eq)
struct P
    var x: int
    var s: str
    def twin(o: P): bool
        return this.equals(o)
    def twin2(o: P): bool
        return .equals(o)

@derive(Eq)
struct F
    var f: float
    var b: bool
    var c: char
    var n: int8

@derive(Eq)
struct L
    var x: int
    var xs: List(int)
    var m: HashMap(str, int)
    var st: Set(int)

@derive(Eq)
struct R
    var x: int
    var d: Dog
    var n: int?
    var c: Color

struct Kd
    var id: int
    var note: str
    cue equals(other: Kd): bool
        return .id == other.id

class Holder
    var p: P
    cue init(p: P)
        .p = p
    def has(o: P): bool
        return .p.equals(o)

def mk(x: int): P
    return P(x, "a")

def both(a: P, b: P): bool
    return a.equals(b)

def main()
    var a = P(1, "a")
    var b = P(1, "a")
    var c = P(2, "a")
    var d = P(1, "b")
    print("op [${a == b}] [${a == c}] [${a != d}] [${a != b}]")
    print("eq [${a.equals(b)}] [${a.equals(c)}] [${a.equals(d)}] [${not a.equals(b)}]")
    print("lit [${a.equals(P(1, "a"))}] [${P(1, "a").equals(a)}] [${P(1, "a").equals(P(1, "b"))}]")
    if a.equals(b) and not a.equals(c)
        print("cond ok")
    print("method [${a.twin(b)}] [${a.twin(c)}] [${a.twin2(b)}] [${a.twin2(d)}]")
    print("param [${both(a, b)}] [${both(a, c)}]")
    print("call [${mk(1).equals(a)}] [${a.equals(mk(2))}]")
    var h = Holder(a)
    print("field [${h.has(b)}] [${h.has(c)}] [${h.p.equals(b)}] [${h.p.equals(d)}]")
    var ps = [a, c]
    print("elem [${ps[0].equals(b)}] [${ps[1].equals(b)}] [${b.equals(ps[0])}]")
    for it in ps
        print("loop [${it.equals(b)}]")
    var po: P? = a
    if po as pp
        print("narrowed [${pp.equals(b)}] [${pp.equals(c)}]")
    var f1 = F(1.5, true, 'q', 3)
    var f2 = F(1.5, true, 'q', 3)
    var f3 = F(1.5, false, 'q', 3)
    var f4 = F(2.5, true, 'q', 3)
    var f5 = F(1.5, true, 'r', 3)
    var f6 = F(1.5, true, 'q', 4)
    print("scalars [${f1.equals(f2)}] [${f1.equals(f3)}] [${f1.equals(f4)}] [${f1.equals(f5)}] [${f1.equals(f6)}]")
    var one = [1, 2]
    var two = [1, 2]
    var m1 = HashMap(str, int)()
    var m2 = HashMap(str, int)()
    var s1 = Set(int)()
    var s2 = Set(int)()
    var l1 = L(1, one, m1, s1)
    print("containers [${l1.equals(L(1, one, m1, s1))}] [${l1.equals(L(1, two, m1, s1))}] [${l1.equals(L(1, one, m2, s1))}] [${l1.equals(L(1, one, m1, s2))}]")
    var d1 = Dog("rex")
    var d2 = Dog("rex")
    var r1 = R(1, d1, 2, Color.red)
    print("refs [${r1.equals(R(1, d1, 2, Color.red))}] [${r1.equals(R(1, d2, 2, Color.red))}] [${r1.equals(R(1, d1, nil, Color.red))}] [${r1.equals(R(1, d1, 3, Color.red))}] [${r1.equals(R(1, d1, 2, Color.green))}]")
    var rn = R(1, d1, nil, Color.red)
    print("nils [${rn.equals(R(1, d1, nil, Color.red))}] [${rn.equals(r1)}]")
    var k1 = Kd(1, "a")
    var k2 = Kd(1, "zzz")
    var k3 = Kd(2, "a")
    print("own cue [${k1.equals(k2)}] [${k1.equals(k3)}]")
ZBR
cat > "$OUT/eq_union.zbr" <<'ZBR'
class Dog
    var nm: str
    cue init(nm: str)
        .nm = nm

class Tag
    var id: int
    var note: str
    cue init(id: int, note: str)
        .id = id
        .note = note
    cue equals(other: Tag): bool
        return .id == other.id

union Sh
    circle: int
    square: int
    named: str
    many: List(int)
    pet: Dog
    tagged: Tag

@derive(Eq)
struct U
    var x: int
    var s: Sh

def main()
    print("tag [${Sh.circle(2) == Sh.circle(2)}] [${Sh.circle(2) == Sh.square(2)}] [${Sh.circle(2) == Sh.circle(3)}] [${Sh.circle(2) != Sh.circle(2)}]")
    print("str [${Sh.named("a") == Sh.named("a")}] [${Sh.named("a") == Sh.named("b")}]")
    var l12: List(int) = [1, 2]
    var m12: List(int) = [1, 2]
    var l13: List(int) = [1, 3]
    var d = Dog("a")
    print("ref [${Sh.pet(d) == Sh.pet(d)}] [${Sh.pet(d) == Sh.pet(Dog("a"))}]")
    var a = U(1, Sh.many(l12))
    var b = U(1, Sh.many(m12))
    var c = U(1, Sh.circle(1))
    var e = U(1, Sh.many(l13))
    print("field [${a == b}] [${a == c}] [${a == e}]")
    var us: List(Sh) = [Sh.circle(1), Sh.many(l12)]
    print("has [${us.contains(Sh.many(m12))}] [${us.contains(Sh.many(l13))}] [${Sh.circle(1) in us}]")
ZBR
cat > "$OUT/eq_union_rule.zbr" <<'ZBR'
class Dog
    var nm: str
    cue init(nm: str)
        .nm = nm

class Tag
    var id: int
    var note: str
    cue init(id: int, note: str)
        .id = id
        .note = note
    cue equals(other: Tag): bool
        return .id == other.id

union Sh
    circle: int
    square: int
    named: str
    many: List(int)
    pet: Dog
    tagged: Tag

@derive(Eq)
struct U
    var x: int
    var s: Sh

def main()
    var l12: List(int) = [1, 2]
    var m12: List(int) = [1, 2]
    var l13: List(int) = [1, 3]
    print("list [${Sh.many(l12) == Sh.many(m12)}] [${Sh.many(l12) == Sh.many(l13)}] [${Sh.many(l12) == Sh.many(l12)}]")
    print("cue [${Sh.tagged(Tag(1, "x")) == Sh.tagged(Tag(1, "y"))}] [${Sh.tagged(Tag(1, "x")) == Sh.tagged(Tag(2, "x"))}]")
ZBR
cat > "$OUT/eq_iface_has.zbr" <<'ZBR'
interface Namer
    def name(): str

class Dog implements Namer
    var nm: str
    cue init(nm: str)
        .nm = nm
    def name(): str
        return .nm

class Cat implements Namer
    var nm: str
    cue init(nm: str)
        .nm = nm
    def name(): str
        return .nm

def main()
    var d = Dog("a")
    var x: Namer = d
    var y: Namer = d
    var z: Namer = Dog("a")
    var w: Namer = Cat("a")
    var ns = List(Namer)()
    ns.add(x)
    print("has [${ns.contains(y)}] [${ns.contains(z)}]")
ZBR
cat > "$OUT/eq_iface.zbr" <<'ZBR'
interface Namer
    def name(): str

class Dog implements Namer
    var nm: str
    cue init(nm: str)
        .nm = nm
    def name(): str
        return .nm

class Cat implements Namer
    var nm: str
    cue init(nm: str)
        .nm = nm
    def name(): str
        return .nm

def main()
    var d = Dog("a")
    var x: Namer = d
    var y: Namer = d
    var z: Namer = Dog("a")
    var w: Namer = Cat("a")
    print("iface [${x == y}] [${x == z}] [${x == w}] [${x != y}]")
    var ns = List(Namer)()
    ns.add(x)
    print("has [${ns.contains(y)}] [${ns.contains(z)}]")
ZBR
cat > "$OUT/eq_param.zbr" <<'ZBR'
class Dog
    var nm: str
    cue init(nm: str)
        .nm = nm

class Tag
    var id: int
    var note: str
    cue init(id: int, note: str)
        .id = id
        .note = note
    cue equals(other: Tag): bool
        return .id == other.id

@derive(Eq)
struct P
    var x: int
    var s: str

class Reg
    var dogs: List(Dog)
    var tags: List(Tag)
    var ps: List(P)
    var rows: List(List(int))
    cue init()
        .dogs = List(Dog)()
        .tags = List(Tag)()
        .ps = List(P)()
        .rows = List(List(int))()
    def hasDog(d: Dog): bool
        return .dogs.contains(d)
    def dogIn(d: Dog): bool
        return d in .dogs
    def hasTag(t: Tag): bool
        return .tags.contains(t)
    def tagIn(t: Tag): bool
        return t in .tags
    def hasP(p: P): bool
        return .ps.contains(p)
    def hasRow(r: List(int)): bool
        return .rows.contains(r)
    def sameDog(a: Dog, b: Dog): bool
        return a == b
    def sameTag(a: Tag, b: Tag): bool
        return a == b
    def otherDog(a: Dog, b: Dog): bool
        return a != b

def anyDog(ds: List(Dog), d: Dog): bool
    return ds.contains(d) or d in ds

def anyOpt(ts: List(Tag), t: Tag?): bool
    if t == nil
        return false
    return ts.contains(t)

def main()
    var r = Reg()
    var a = Dog("a")
    var b = Dog("a")
    r.dogs.add(a)
    print("class [${r.hasDog(a)}] [${r.hasDog(b)}] [${r.dogIn(a)}] [${r.dogIn(b)}]")
    var t1 = Tag(1, "x")
    var t2 = Tag(1, "y")
    var t3 = Tag(2, "x")
    r.tags.add(t1)
    print("cue [${r.hasTag(t2)}] [${r.hasTag(t3)}] [${r.tagIn(t2)}] [${r.tagIn(t3)}]")
    r.ps.add(P(1, "a"))
    print("struct [${r.hasP(P(1, "a"))}] [${r.hasP(P(1, "b"))}]")
    r.rows.add([1, 2])
    print("list [${r.hasRow([1, 2])}] [${r.hasRow([2, 1])}]")
    print("eq [${r.sameDog(a, a)}] [${r.sameDog(a, b)}] [${r.otherDog(a, b)}] [${r.sameTag(t1, t2)}] [${r.sameTag(t1, t3)}]")
    var ds = [a]
    print("free [${anyDog(ds, a)}] [${anyDog(ds, b)}]")
    var ts = [t1]
    var none: Tag? = nil
    print("opt [${anyOpt(ts, t2)}] [${anyOpt(ts, t3)}] [${anyOpt(ts, none)}]")
ZBR
for p in eq_silent eq_cls eq_cont eq_struct eq_derive eq_union eq_param; do
  compare "$p" "$OUT" "$p.zbr" "$OUT/control_$p.txt" "$OUT/$p.v"
done
# the compiler's own fixture of the rule (BUG-787/789/790), which answered six of its
# verdicts wrong on this route
compare bug789_equality_paths_test "$WT" test/bug789_equality_paths_test.zbr "$OUT/control_bug789_equality_paths_test.txt" "$WT/test/bug789_equality_paths_test_prog.v"
rows=$((rows + 1))
eq_hold eq_silent 4 <<'WANT'
identity [false] [true] [true]
cue [true] [false] [false] [true]
opt [true] [false] [false] [true]
nested [true] [false] [false]
WANT
eq_hold eq_cls 6 <<'WANT'
identity [false] [true] [true]
cue [true] [false] [false] [true]
has [true] [false] [true] [false]
hascue [true] [false] [true]
opt [true] [false] [false] [true]
enum [true] [false]
WANT
eq_hold eq_cont 8 <<'WANT'
ints [true] [false] [false]
strs [true]
nested [true] [false]
maps [true] [false]
objs [true] [false]
in [true] [false] [true]
sets [true] [false]
maplists [true] [false] [false]
WANT
eq_hold eq_struct 9 <<'WANT'
plain [true] [false] [false]
list field [true] [false]
ref field [true] [false] [false]
cue field [true] [false] [true] [false]
has [true] [false] [true]
opt [true] [false] [false] [true] [false]
equals [true] [false] [true]
struct cue [true] [false] [true] [true]
nested [true] [false]
WANT
eq_hold eq_derive 17 <<'WANT'
op [true] [false] [true] [false]
eq [true] [false] [false] [false]
lit [true] [true] [false]
cond ok
method [true] [false] [true] [false]
param [true] [false]
call [true] [false]
field [true] [false] [true] [false]
elem [true] [false] [true]
loop [true]
loop [false]
narrowed [true] [false]
scalars [true] [false] [false] [false] [false]
containers [true] [true] [true] [true]
refs [true] [false] [false] [false] [false]
nils [true] [false]
own cue [true] [false]
WANT
eq_hold eq_union 5 <<'WANT'
tag [true] [false] [false] [false]
str [true] [false]
ref [true] [false]
field [true] [false] [false]
has [true] [false] [true]
WANT
eq_hold eq_param 7 <<'WANT'
class [true] [false] [true] [false]
cue [true] [false] [true] [false]
struct [true] [false]
list [true] [false]
eq [true] [false] [true] [true] [false]
free [true] [false]
opt [true] [false] [false]
WANT
# the programs the Zig route does not answer by the rule today: the V route alone is held
# to it; the Zig run is only read, and the row says when it prints the same lines
eq_vonly() {
  local name=$1
  (cd "$OUT" && "$ZEBRA" "$name.zbr" > "$OUT/control_$name.txt" 2> "$OUT/${name}_zig_err.txt")
  (cd "$OUT" && "$ZEBRA" --target v "$name.zbr" > "$OUT/${name}_emit.txt" 2>&1)
  if [ ! -f "$OUT/$name.v" ] || [ "$(refusal_lines "$OUT/${name}_emit.txt" | wc -l)" != 0 ]; then eq_bad="$eq_bad $name:not-emitted-whole"
  else (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/$name.v" > "$OUT/${name}_v_out.txt" 2> "$OUT/${name}_v_err.txt") || eq_bad="$eq_bad $name:V-exit-$?"; fi
}
eq_vonly eq_union_rule
eq_hold eq_union_rule 2 v <<'WANT'
list [true] [false] [true]
cue [true] [false]
WANT
eq_vonly eq_iface_has
eq_hold eq_iface_has 1 v <<'WANT'
has [true] [false]
WANT
eq_ifh="the Zig route does not compile contains() over interface values under the pinned Zig"
diff -q "$OUT/eq_want_eq_iface_has.txt" "$OUT/control_eq_iface_has.txt" > /dev/null 2>&1 && eq_ifh="the Zig route answers contains() over interface values now: move eq_iface_has into the compared programs"
eq_806="the Zig route does not answer the two BUG-806 shapes by the rule yet"
diff -q "$OUT/eq_want_eq_union_rule.txt" "$OUT/control_eq_union_rule.txt" > /dev/null 2>&1 && eq_806="the Zig route answers the two BUG-806 shapes by the rule now: move eq_union_rule into the compared programs"
# `==` on two interface values (BUG-810): one object under two names, a second object with
# the same field (a class without `cue equals`: identity), another class -- on both routes
eq_vonly eq_iface
eq_hold eq_iface 2 <<'WANT'
iface [true] [false] [false] [false]
has [true] [false]
WANT
compare bug788_iface_eq_test "$WT" test/bug788_iface_eq_test.zbr "$OUT/control_bug788_iface_eq_test.txt" "$WT/test/bug788_iface_eq_test_prog.v"
grep -qxF '788 cue: TFF' "$OUT/control_bug788_iface_eq_test.txt" && grep -qxF '788 opt: TTTFF' "$OUT/control_bug788_iface_eq_test.txt" || eq_bad="$eq_bad bug788:NO-CONTROL-the-Zig-run-did-not-print-the-cue-and-opt-lines"
diff -q "$OUT/control_bug788_iface_eq_test.txt" "$OUT/bug788_iface_eq_test_v_out.txt" > /dev/null 2>&1 || eq_bad="$eq_bad bug788:the-V-route-does-not-print-the-Zig-route's-seven-lines"
# the mechanism: the interface's helper asks each side's concrete type
grep -q "if zr_a is Dog {" "$OUT/eq_iface.v" 2>/dev/null || eq_bad="$eq_bad no-concrete-type-test-in-eq_iface.v"
# the mechanism: a program that compares a class carries a helper, one that compares only
# numbers and strs carries none
grep -q "^fn zeq_h" "$OUT/eq_cls.v" 2>/dev/null || eq_bad="$eq_bad no-helper-in-eq_cls.v"
grep -q "^fn zeq_h" "$OUT/lam_ret.v" 2>/dev/null && eq_bad="$eq_bad a-helper-in-lam_ret.v-which-compares-no-ruled-type"
if [ -n "$eq_bad" ]; then echo "eq_rule: FAILED --$eq_bad"; fail=1
else echo "eq_rule: ok -- == on the V route answers by the Zig runtime's rule: fifty-six lines written by hand over seven programs on both routes, three more on the V route alone ($eq_806; $eq_ifh), == on two interface values by their concrete type on both routes (two lines held, and the Zig route's seven of bug788_iface_eq_test), and no helper in a program that compares no class, struct or container"; fi
echo "── x.hash() on a builtin and Hash.fnv64 are FNV-1a 64 on both backends; a hash() the route cannot answer is refused by name (BUG-773) ──"
# BUG-773 gave str, every integer width, char and bool a `hash()` (Hash.fnv64: a str's bytes,
# an integer or a bool as the eight little-endian bytes of its i64, a char as its
# one-character string). The V route refused all of them and Hash.fnv64 itself; they are
# zebra_rt.v's zhash_fnv64 / zhash_int / zhash_bool / zhash_char now. The compiler's own
# fixture is compared, and both routes' printout is held to values computed OUTSIDE both
# (a Python FNV-1a 64 over the same bytes; "a" is the published vector 0xaf63dc4c8601ec8c
# read as an int): a matching pair of wrong hashes would otherwise be IDENTICAL.
# hash_shapes: the receiver as a call's result, a list's element three ways, a map's key, a
# walked item, a comparison, a sum and a concatenation, a class's own `cue hash` beside
# them (its 7 is the program's, never FNV), and the widths' edges: a uint64 above an int's
# range and an int8 of -1 hash as the int -1 does (the same 64 bits), a uint32 as its value.
# Two refusals, each with its control. A struct's hash() that only @derive(Hash) writes: the
# Zig route's is Wyhash over the fields and this route writes no method, so the emitted V
# named a method the struct did not have under "nothing refused" (test/bug776's fixture); a
# struct with @derive(Hash) AND its own `cue hash` is the program's and is written clean. A
# receiver whose type the emitter does not know: a V string has a `hash()` of its own (an
# int, not Zebra's), so the call passed through could be V's without a word. Those cases
# are held to the property, not to today's gaps: refused by name OR what the Zig route
# prints.
compare bug773_builtin_hash_test "$WT" test/bug773_builtin_hash_test.zbr "$OUT/control_bug773_builtin_hash_test.txt" "$WT/test/bug773_builtin_hash_test_prog.v"
cat > "$OUT/hash_shapes.zbr" <<'ZBR'
class Tag
    var name: str
    cue init(name: str)
        .name = name
    cue equals(o: Tag): bool
        return .name == o.name
    cue hash(): int
        return 7

def pick(xs: List(str), i: int): str
    return xs.at(i)

def first(xs: List(Tag)): Tag
    return xs.at(0)

def main()
    var xs = ["a", "b"]
    var ts = List(Tag)()
    ts.add(Tag("x"))
    var m = HashMap(str, int)()
    m["a"] = 1
    print("call [${pick(xs, 0).hash()}] at [${xs.at(1).hash()}] idx [${xs[0].hash()}]")
    print("tag [${first(ts).hash()}] [${ts.at(0).hash()}] [${ts[0].hash()}]")
    for k in m.keys()
        print("key [${k.hash()}]")
    for x in xs
        print("item [${x.hash()}]")
    print("cmp [${(1 < 2).hash()}]")
    print("sum [${(2 + 3).hash()}]")
    print("cat [${("a" + "b").hash()}]")
    print("fnv [${Hash.fnv64("ab")}]")
    var big: uint64 = 18446744073709551615
    var s8: int8 = -1
    var neg: int = -1
    var w: uint32 = 4000000000
    print("wide [${big.hash() == neg.hash()}] [${s8.hash() == neg.hash()}] [${big.hash()}] [${w.hash() == 4000000000.hash()}]")
ZBR
compare hash_shapes "$OUT" hash_shapes.zbr "$OUT/control_hash_shapes.txt" "$OUT/hash_shapes.v"
rows=$((rows + 1))
hash_bad=""
for o in "$OUT/control_bug773_builtin_hash_test.txt" "$OUT/bug773_builtin_hash_test_v_out.txt"; do
  [ -f "$o" ] || { hash_bad="$hash_bad no-$(basename "$o")"; continue; }
  grep -qxF 'str [-5808556873153909620] [-6615550055289275125] [-3750763034362895579] [true]' "$o" || hash_bad="$hash_bad $(basename "$o"):str"
  grep -qxF 'int [1000385178204227360] [-8289690350564177859] [-8064062821143829734] [true] [true]' "$o" || hash_bad="$hash_bad $(basename "$o"):int"
  grep -qxF 'char [-5808556873153909620] [true] [true] [true] [false]' "$o" || hash_bad="$hash_bad $(basename "$o"):char"
  grep -qxF 'bool [-6284781860667377211] [true]' "$o" || hash_bad="$hash_bad $(basename "$o"):bool"
  grep -qxF 'user [7]' "$o" || hash_bad="$hash_bad $(basename "$o"):user"
done
for o in "$OUT/control_hash_shapes.txt" "$OUT/hash_shapes_v_out.txt"; do
  [ -f "$o" ] || { hash_bad="$hash_bad no-$(basename "$o")"; continue; }
  grep -qxF 'tag [7] [7] [7]' "$o" || hash_bad="$hash_bad $(basename "$o"):tag"
  grep -qxF 'cat [620445648566982762]' "$o" || hash_bad="$hash_bad $(basename "$o"):cat"
  grep -qxF 'fnv [620445648566982762]' "$o" || hash_bad="$hash_bad $(basename "$o"):fnv"
  grep -qxF 'wide [true] [true] [-8289690350564177859] [true]' "$o" || hash_bad="$hash_bad $(basename "$o"):wide"
done
# the derived hash(): refused by name; with the struct's own cue beside the derive, written and run
(cd "$WT" && "$ZEBRA" --target v test/bug776_derive_hash_int_test.zbr > "$OUT/hash_derived_emit.txt" 2>&1)
grep -qF 'the hash() that @derive(Hash) writes for P' "$OUT/hash_derived_emit.txt" || hash_bad="$hash_bad derived-hash-not-refused"
rm -f "$WT/test/bug776_derive_hash_int_test_prog.v"
printf '@derive(Eq, Hash)\nstruct Q\n    var x: int\n    cue hash(): int\n        return .x + 40\n\ndef main()\n    print("own [${Q(2).hash()}]")\n' > "$OUT/hash_own_cue.zbr"
compare hash_own_cue "$OUT" hash_own_cue.zbr "$OUT/control_hash_own_cue.txt" "$OUT/hash_own_cue.v"
grep -qxF 'own [42]' "$OUT/hash_own_cue_v_out.txt" 2>/dev/null || hash_bad="$hash_bad own-cue-not-42"
# a receiver of unknown type: refused by name, or the Zig route's own answer. Three found
# untyped on 2026-11-17: a string's .len (V refuses the call written: an int has no hash), and
# two STRINGS -- a lambda's result and a map's value by index -- where the call written
# compiles as V's own string.hash and prints another number without a word
hash_unknown=""
unk() {   # <name> <the Zig route's line> ; the program is $OUT/hash_unk_<name>.zbr
  local n=$1 want=$2
  (cd "$OUT" && "$ZEBRA" "hash_unk_$n.zbr" > "$OUT/control_hash_unk_$n.txt" 2> "$OUT/hash_unk_${n}_zig_err.txt")
  (cd "$OUT" && rm -f "hash_unk_$n.v" && "$ZEBRA" --target v "hash_unk_$n.zbr" > "$OUT/hash_unk_${n}_emit.txt" 2>&1)
  if ! grep -qxF "$want" "$OUT/control_hash_unk_$n.txt"; then hash_bad="$hash_bad unknown-$n:NO-CONTROL(the-Zig-run-did-not-print-the-value-computed-outside)"
  elif grep -qF 'hash() on a receiver whose type the emitter does not know' "$OUT/hash_unk_${n}_emit.txt"; then hash_unknown="$hash_unknown $n=refused"
  elif [ -n "$(refusal_lines "$OUT/hash_unk_${n}_emit.txt")" ]; then hash_bad="$hash_bad unknown-$n:refused-in-other-words"
  else
    (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/hash_unk_$n.v" > "$OUT/hash_unk_${n}_v_out.txt" 2> "$OUT/hash_unk_${n}_v_err.txt")
    if diff -q "$OUT/hash_unk_${n}_v_out.txt" "$OUT/control_hash_unk_$n.txt" > /dev/null; then hash_unknown="$hash_unknown $n=typed-and-the-Zig-answer"
    elif [ -s "$OUT/hash_unk_${n}_v_out.txt" ]; then hash_bad="$hash_bad unknown-$n:WRITTEN-RAN-AND-PRINTED-ANOTHER-HASH($(head -1 "$OUT/hash_unk_${n}_v_out.txt" | cut -c1-40))"
    else hash_bad="$hash_bad unknown-$n:written-and-V-refused-it"; fi
  fi
}
printf 'def main()\n    print("len [${"abc".len.hash()}]")\n' > "$OUT/hash_unk_len.zbr"
printf 'def main()\n    var f = def(x: str): str = x + "!"\n    print("lambda [${f("a").hash()}]")\n' > "$OUT/hash_unk_lambda.zbr"
printf 'def main()\n    var m = HashMap(str, str)()\n    m["k"] = "v"\n    print("mapget [${m["k"].hash()}]")\n' > "$OUT/hash_unk_mapget.zbr"
unk len 'len [-4052466453699787802]'
unk lambda 'lambda [620374180311149047]'
unk mapget 'mapget [-5808540380479486455]'
if [ -n "$hash_bad" ]; then echo "hash: FAILED --$hash_bad"; fail=1
else echo "hash: ok -- both routes print the values computed outside them; a class's own cue hash is the program's; @derive(Hash)'s hash() is refused by name and a struct's own cue beside the derive answers 42; a receiver of unknown type:$hash_unknown"; fi
echo "── the V target runs the type check (BUG-777, 2026-11-17) ──"
# Until BUG-777 `--target v` ran the parser and the resolver and never checkModule: a program
# `-c` refuses for a type mismatch was written out with "nothing refused" and could run (a
# List's `isEmpty()`, which the language does not have, printed `true`). vTarget checks every
# collected module now, as written, with the context a compile gives the checker. Six
# programs the checker refuses -- in the root, in a module beside it, against a module found
# on --module-path, a warning under --warnings-as-errors, a gap under --strict, a method the
# receiver does not have -- must each exit 1 with the checker's own line and the refusal
# line, and leave NO .v. The controls: the same shapes well typed must be written (the row
# can see a pass), `-c` must agree with every verdict, and the warning and the gap must be
# WRITTEN without their flag (the flags are what refuses them).
# Two things a compile does before it checks, which this route did not: the partial sibling
# files (Foo.extra.zbr) are merged into the module -- they were never read here, so a method
# declared in one was an unknown function to V; partial_test and partial_shared_test are
# compared now -- and a `use` is found by its exact name (BUG-450: `use Dep_ok` found
# dep_ok.zbr on a filesystem that ignores case, and nowhere else).
# NOT covered, and said in the doc: the refusals the Zig emitter makes at emit time (BUG-546,
# BUG-764, BUG-767 ...) are not the checker's and do not reach this route.
for t in partial_test partial_shared_test; do
  compare "$t" "$WT" "test/$t.zbr" "$OUT/control_$t.txt" "$WT/test/${t}_prog.v"
done
rows=$((rows + 1))
TC="$OUT/tc777"; rm -rf "$TC"; mkdir -p "$TC/lib"
printf 'def half(n: int): int\n    return n / 2\n\nclass Box\n    var w: int = 3\n    def area(k: int): int\n        return .w * k\n' > "$TC/dep_ok.zbr"
printf 'def half(n: int): int\n    var s: str = n\n    return n / 2\n' > "$TC/dep_bad.zbr"
printf 'def far(n: int): str\n    return "far${n}"\n' > "$TC/lib/farmod.zbr"
printf 'use dep_ok exposing half, Box\n\ndef main()\n    print(half(8))\n    print(Box().area(2))\n' > "$TC/ok_root.zbr"
printf 'use farmod exposing far\n\ndef main()\n    print(far(2))\n' > "$TC/ok_mp.zbr"
printf 'use dep_ok exposing half, Box\n\ndef main()\n    print(half("eight"))\n    print(Box().area("two"))\n' > "$TC/bad_call.zbr"
printf 'use dep_bad exposing half\n\ndef main()\n    print(half(8))\n' > "$TC/bad_dep.zbr"
printf 'use farmod exposing far\n\ndef main()\n    var n: int = far(2)\n    print(n)\n' > "$TC/bad_mp.zbr"
printf 'def main()\n    var xs = List(int)()\n    print(xs.isEmpty())\n' > "$TC/bad_method.zbr"
printf 'use Dep_ok exposing half\n\ndef main()\n    print(half(8))\n' > "$TC/bad_case.zbr"
printf '@deprecated("use g2")\ndef g(): int\n    return 1\ndef main()\n    print(g())\n' > "$TC/warned.zbr"
printf 'def main()\n    var x: int = Math\n    print(x)\n' > "$TC/gap.zbr"
tc_bad=""; tc_n=0
# tc_case <name> <want: refused|written> <expected text in the output, "" for none> [flags...]
tc_case() {
  local name=$1 want=$2 text=$3; shift 3
  tc_n=$((tc_n + 1))
  rm -f "$TC/$name.v"
  (cd "$TC" && "$ZEBRA" -c "$@" "$name.zbr" > "$TC/${name}_c.txt" 2>&1); local crc=$?
  (cd "$TC" && "$ZEBRA" --target v "$@" "$name.zbr" > "$TC/${name}_v.txt" 2>&1); local vrc=$?
  if [ "$want" = refused ]; then
    [ "$crc" != 0 ] || tc_bad="$tc_bad $name(NO-CONTROL:-c-accepts-it)"
    [ "$vrc" = 1 ] || tc_bad="$tc_bad $name(exit-$vrc-not-1)"
    [ ! -f "$TC/$name.v" ] || tc_bad="$tc_bad $name(a-.v-was-written)"
    grep -qF 'nothing written' "$TC/${name}_v.txt" || tc_bad="$tc_bad $name(no-refusal-line)"
    grep -qF "$text" "$TC/${name}_v.txt" || tc_bad="$tc_bad $name(not-the-checker's-line)"
  else
    [ "$crc" = 0 ] || tc_bad="$tc_bad $name(NO-CONTROL:-c-refuses-it)"
    [ "$vrc" = 0 ] && [ -f "$TC/$name.v" ] || tc_bad="$tc_bad $name(not-written:exit-$vrc)"
    if [ -n "$text" ]; then grep -qF "$text" "$TC/${name}_v.txt" || tc_bad="$tc_bad $name(lost:$text)"; fi
  fi
}
tc_case ok_root    written ""
tc_case ok_mp      written "" --module-path lib
tc_case warned     written "warning: 'g' is deprecated"
tc_case gap        written ""
tc_case bad_call   refused "bad_call.zbr:4:16: error: type mismatch"
tc_case bad_dep    refused "dep_bad.zbr:2:18: error: type mismatch"
tc_case bad_mp     refused "bad_mp.zbr:4:18: error: type mismatch" --module-path lib
tc_case bad_method refused "'List' has no method 'isEmpty'"
tc_case bad_case   refused "module names are case-sensitive, and the file here is dep_ok.zbr"
tc_case warned     refused "warning(s) with --warnings-as-errors" --warnings-as-errors
tc_case gap        refused "strict check" --strict
if [ -n "$tc_bad" ]; then echo "typecheck: FAILED --$tc_bad"; fail=1
else echo "typecheck: ok -- $tc_n cases: six programs the checker refuses and a module used in the wrong case are refused by --target v with the compile's own line and nothing written; their well-typed twins, and the warning and the gap without their flags, are written; -c agrees with each"; fi
echo "── the selfhost dumps ──"
for d in lexer_dump parser_dump ast_dump resolver_dump codegen_dump; do
  compare "$d" "$WT/selfhost" "$d.zbr" "$OUT/control_$d.txt" "$WT/selfhost/$d.v"
done
echo "── the route (refusals against the baseline, v -check) ──"
for m in CodeGen Checker main; do
  rows=$((rows + 1))
  # (--partial: main.zbr's two zig literals are refused, and V's own check -- and the LSP row's
  # build -- read the file all the same; without the flag a refused emit writes none, BUG-855)
  rm -f "$WT/selfhost/$m.v"
  (cd "$WT" && "$ZEBRA" --target v --partial "selfhost/$m.zbr" > "$OUT/${m}_emit.txt" 2>&1)
  refusals=$(refusal_lines "$OUT/${m}_emit.txt" | wc -l)
  "$V" -check -enable-globals "$WT/selfhost/$m.v" > "$OUT/${m}_check.txt" 2>&1; crc=$?
  errs=$(grep -c 'error:' "$OUT/${m}_check.txt")
  verdict="ok"
  if [ "$m" = main ] && [ "$refusals" -gt "$ROUTE_REFUSALS_BASELINE" ]; then verdict="MORE REFUSALS than the baseline $ROUTE_REFUSALS_BASELINE"; fail=1; fi
  if [ "$m" != main ] && [ "$refusals" != 0 ]; then verdict="REFUSED"; fail=1; fi
  if [ "$crc" != 0 ]; then verdict="$verdict, v -check FAILED ($errs error lines)"; fail=1; fi
  echo "$m: refusals $refusals, v -check exit $crc -- $verdict"
  [ "$fail" = 1 ] && { refusal_lines "$OUT/${m}_emit.txt" | sed -E 's/ \([^)]*:[0-9]+\)//' | sort | uniq -c | sort -rn | head -4; grep "error:" "$OUT/${m}_check.txt" | head -3 | cut -c1-160; }
done
echo "── a nil unwrapped names its place (the Zig side's runtime faults do; the V side's did not until 2026-10-20) ──"
rows=$((rows + 1))
printf 'def main()\n    var x: int? = nil\n    if sys.args().count() > 100\n        x = 5\n    print(x!.toString())\n' > "$OUT/nil_at.zbr"
(cd "$OUT" && "$ZEBRA" nil_at.zbr > "$OUT/nil_at_zig_out.txt" 2> "$OUT/nil_at_zig_err.txt"); zrc=$?
(cd "$OUT" && "$ZEBRA" --target v nil_at.zbr > "$OUT/nil_at_emit.txt" 2>&1)
(cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/nil_at.v" > "$OUT/nil_at_v_out.txt" 2> "$OUT/nil_at_v_err.txt"); vrc=$?
if [ "$zrc" = 0 ] || [ "$vrc" = 0 ]; then echo "nil_at: FAILED -- a nil unwrapped must die on both backends (zig exit $zrc, v exit $vrc)"; fail=1
elif grep -q 'nil unwrapped at nil_at.zbr:5' "$OUT/nil_at_v_err.txt"; then echo "nil_at: ok -- V says: $(grep -m1 -o 'nil unwrapped at nil_at.zbr:5' "$OUT/nil_at_v_err.txt") (zig exit $zrc, v exit $vrc)"
else echo "nil_at: FAILED -- V died without naming the place:"; head -3 "$OUT/nil_at_v_err.txt" | cut -c1-160; fail=1; fi
echo "── integer overflow TRAPS on both backends (BUG-667, Sean 2026-10-30: trap, not wrap; V's operators wrap) ──"
rows=$((rows + 1))
# every operand from sys.args().count() (1), so nothing folds at compile time; each must die
# with Zig's message on BOTH backends and never print its SURVIVED line; the in-range control
# must print the same on both, and its emit must report no unchecked integer operation.
ov_body() {   # <name> -> the statements after `var n`
  case $1 in
    add)    printf '    var x: int = 9223372036854775807\n    var y: int = x + n\n' ;;
    sub)    printf '    var x: int = 0 - 9223372036854775807\n    var y: int = x - n - n\n' ;;
    mul)    printf '    var x: int = 5000000000000000000\n    var y: int = x * (n + 1)\n' ;;
    neg)    printf '    var x: int = 0 - 9223372036854775807 - n\n    var y: int = -x\n' ;;
    pluseq) printf '    var y: int = 9223372036854775807\n    y += n\n' ;;
    div)    printf '    var x: int = 0 - 9223372036854775807 - n\n    var y: int = x / (0 - n)\n' ;;
    mod)    printf '    var x: int = 0 - 9223372036854775807 - n\n    var y: int = x %% (0 - n)\n' ;;
  esac
}
ov_bad=""
for p in add sub mul neg pluseq div mod; do
  { printf 'def main()\n    var n: int = sys.args().count()\n'; ov_body $p; printf '    print("SURVIVED %s: " + y.toString())\n' $p; } > "$OUT/ov_$p.zbr"
  (cd "$OUT" && "$ZEBRA" ov_$p.zbr > "$OUT/ov_${p}_zig_out.txt" 2> "$OUT/ov_${p}_zig_err.txt"); zrc=$?
  (cd "$OUT" && "$ZEBRA" --target v ov_$p.zbr > "$OUT/ov_${p}_emit.txt" 2>&1)
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/ov_$p.v" > "$OUT/ov_${p}_v_out.txt" 2> "$OUT/ov_${p}_v_err.txt"); vrc=$?
  if [ "$zrc" = 0 ] || ! grep -q 'integer overflow' "$OUT/ov_${p}_zig_err.txt"; then ov_bad="$ov_bad $p(zig exit $zrc, no trap)"
  elif [ "$vrc" = 0 ] || grep -q SURVIVED "$OUT/ov_${p}_v_out.txt" || ! grep -q 'integer overflow' "$OUT/ov_${p}_v_err.txt"; then ov_bad="$ov_bad $p(v exit $vrc: $(head -c 80 "$OUT/ov_${p}_v_out.txt" "$OUT/ov_${p}_v_err.txt" | tr '\n' ' '))"; fi
done
printf 'def main()\n    var n: int = sys.args().count()\n    var x: int = 9223372036854775806 + n\n    var y: int = 0 - x\n    y -= n\n    print(x.toString() + " " + y.toString() + " " + (x * n).toString() + " " + (x / (0 - n)).toString() + " " + (x %% 7).toString() + " " + (y + x).toString())\n' > "$OUT/ov_ok.zbr"
(cd "$OUT" && "$ZEBRA" ov_ok.zbr > "$OUT/ov_ok_zig_out.txt" 2> "$OUT/ov_ok_zig_err.txt")   # stdout only: the compiler's progress goes to stderr
(cd "$OUT" && "$ZEBRA" --target v ov_ok.zbr > "$OUT/ov_ok_emit.txt" 2>&1)
(cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/ov_ok.v" > "$OUT/ov_ok_v_out.txt" 2> "$OUT/ov_ok_v_err.txt")   # stdout only: V prints notices on stderr
if [ -n "$ov_bad" ]; then echo "overflow: FAILED -- did not trap on both backends:$ov_bad"; fail=1
elif [ ! -s "$OUT/ov_ok_zig_out.txt" ]; then echo "overflow: FAILED -- the in-range control printed nothing on Zig (NO CONTROL)"; fail=1
elif ! diff -q "$OUT/ov_ok_v_out.txt" "$OUT/ov_ok_zig_out.txt" > /dev/null; then echo "overflow: FAILED -- the in-range control differs:"; diff "$OUT/ov_ok_v_out.txt" "$OUT/ov_ok_zig_out.txt" | head -4; fail=1
elif ! grep -q 'not overflow-checked' "$OUT/ov_ok_emit.txt"; then echo "overflow: FAILED -- the V report printed no overflow count for the control (the line is printed at zero too, so its absence means the report is not being read)"; fail=1
elif ! grep -qE '^  0 integer operation' "$OUT/ov_ok_emit.txt"; then echo "overflow: FAILED -- the control's emit left an integer operation unchecked: $(grep 'not overflow-checked' "$OUT/ov_ok_emit.txt")"; fail=1
else echo "overflow: ok -- + - * neg += / % trap on both backends with Zig's message; the in-range control agrees ($(cat "$OUT/ov_ok_zig_out.txt"))"; fi
echo "── \${n:c} on an int is ONE byte, and out of 0..255 it TRAPS with the same words on both backends (BUG-703 / 713) ──"
rows=$((rows + 1))
# The trap fixture is the Zig smoke's own (test/bug703_fmt_c_runtime_trap_test.zbr: 300 from
# sys.args().count() + 299, so nothing folds). The control prints two in-range bytes that
# are one character together -- the pair BUG-713 wrote as four bytes here -- as hex.
FC_MSG='integer conversion out of range: 300 does not fit in byte'
cp "$WT/test/bug703_fmt_c_runtime_trap_test.zbr" "$OUT/fmtc_trap.zbr"
(cd "$OUT" && "$ZEBRA" fmtc_trap.zbr > "$OUT/fmtc_trap_zig_out.txt" 2> "$OUT/fmtc_trap_zig_err.txt"); fzrc=$?
(cd "$OUT" && "$ZEBRA" --target v fmtc_trap.zbr > "$OUT/fmtc_trap_emit.txt" 2>&1)
(cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/fmtc_trap.v" > "$OUT/fmtc_trap_v_out.txt" 2> "$OUT/fmtc_trap_v_err.txt"); fvrc=$?
# Its later lines are what examples/v_poc_utf8.zbr cannot tell apart on this route, because
# its vectors there are all single-byte items or symmetric: VALID multi-byte text reversed
# (V's own reverse() is by byte), an ODD centre (which side takes the spare byte), a width
# over a str in an interpolation (V counts visible characters), and the case of a
# non-ASCII letter (V's to_upper changes it; the Zig route's is ASCII-only).
cat > "$OUT/fmtc_ok.zbr" <<'ZBR'
def hexOf(s: str): str
    var sb = StringBuilder()
    for b in s.bytes()
        var k: int = b
        sb.append("${k:x} ")
    return sb.build()

def main()
    var n: int = sys.args().count()
    var s = "${n + 205:c}${n + 183:c}"
    print(hexOf(s) + "len ${s.len} items ${s.codePointCount()}")
    var t = "aé世"
    print("reverse " + hexOf(t.reverse()) + "| upper " + hexOf(t.upper()) + "| lower " + hexOf("AÉZ".lower()))
    print("center [" + "abc".center(8) + "] [" + "é".center(5) + "] width [${t:>8}] [${t:<8}] [${t:^9}] [${t:2}]")
    var items = 0
    for c in t.chars()
        items = items + 1
    print("items ${items} of ${t.len} bytes")
ZBR
(cd "$OUT" && "$ZEBRA" fmtc_ok.zbr > "$OUT/fmtc_ok_zig_out.txt" 2> "$OUT/fmtc_ok_zig_err.txt")
(cd "$OUT" && "$ZEBRA" --target v fmtc_ok.zbr > "$OUT/fmtc_ok_emit.txt" 2>&1)
(cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/fmtc_ok.v" > "$OUT/fmtc_ok_v_out.txt" 2> "$OUT/fmtc_ok_v_err.txt")
if [ "$fzrc" = 0 ] || grep -q SURVIVED "$OUT/fmtc_trap_zig_out.txt" || ! grep -qF "$FC_MSG" "$OUT/fmtc_trap_zig_err.txt"; then echo "fmt_c: FAILED -- the Zig run did not trap with the agreed words (exit $fzrc): NO CONTROL"; fail=1
elif [ "$fvrc" = 0 ] || grep -q SURVIVED "$OUT/fmtc_trap_v_out.txt" || ! grep -qF "$FC_MSG" "$OUT/fmtc_trap_v_err.txt"; then echo "fmt_c: FAILED -- the V run did not trap with the Zig run's words (exit $fvrc): $(head -c 160 "$OUT/fmtc_trap_v_out.txt" "$OUT/fmtc_trap_v_err.txt" | tr '\n' ' ')"; fail=1
elif [ "$(head -1 "$OUT/fmtc_ok_zig_out.txt")" != "ce b8 len 2 items 1" ] || [ "$(wc -l < "$OUT/fmtc_ok_zig_out.txt")" != 4 ]; then echo "fmt_c: FAILED -- the in-range control is not four lines beginning with two bytes and one item on Zig (NO CONTROL): $(head -c 200 "$OUT/fmtc_ok_zig_out.txt" "$OUT/fmtc_ok_zig_err.txt" | tr '\n' ' ')"; fail=1
elif ! diff -q "$OUT/fmtc_ok_v_out.txt" "$OUT/fmtc_ok_zig_out.txt" > /dev/null; then echo "fmt_c: FAILED -- the in-range control differs (V, then Zig):"; diff "$OUT/fmtc_ok_v_out.txt" "$OUT/fmtc_ok_zig_out.txt" | head -6 | cut -c1-200; grep -E "error" "$OUT/fmtc_ok_v_err.txt" "$OUT/fmtc_ok_emit.txt" | head -3 | cut -c1-200; fail=1
else echo "fmt_c: ok -- 300 under :c traps on both backends (zig exit $fzrc, v exit $fvrc: $FC_MSG); 206 and 184 are two bytes, one item; valid text reversed, centred, padded and cased alike ($(wc -l < "$OUT/fmtc_ok_zig_out.txt") lines)"; fi
echo "── a refused SQLite statement is reported the same way on both backends, and busyMs is the busy timeout wherever it is named (BUG-716 / 717) ──"
rows=$((rows + 1))
# Two programs, each run on both routes. The first is the Zig smoke's own fixture
# (test/bug716_717_sqlite_refusals_test.zbr): a constraint, a statement SQLite cannot read,
# a write and a read under another connection's lock with busyMs: 0, the default wait, a
# negative busyMs. The second is what that fixture does not reach: begin / commit /
# rollback refused by name, a query refused on its SECOND row (no rows, not one), a refusal
# with bound parameters, the open's own pragma refused under a lock (the connection comes
# back carrying it), and writeAhead / busyMs given by position and by name in both orders.
# Compared: stdout whole, and stderr's `sqlite: ...` and `Sqlite.open: ...` lines -- the
# agreed words, which stdout alone does not carry.
cp "$WT/test/bug716_717_sqlite_refusals_test.zbr" "$OUT/sq_fix.zbr"
cat > "$OUT/sq_more.zbr" <<'ZBR'
def clean(p: str)
    File.delete(p)
    File.delete(p + "-wal")
    File.delete(p + "-shm")

def say(what: str, db: SqliteDb)
    print(what + ": code " + db.lastErrorCode().toString() + " " + (db.lastError() orelse "nil"))

def main()
    var path: str = "zz_v_sqlite_more.db"
    clean(path)
    var a: SqliteDb = Sqlite.open(path, false, 0)!
    print("positional false, 0: " + a.journalMode())
    a.exec("CREATE TABLE t (id INTEGER PRIMARY KEY, v TEXT NOT NULL)")
    a.exec("INSERT INTO t (id, v) VALUES (1, 'one')")
    a.exec("INSERT INTO t (id, v) VALUES (?, ?)", [2, "two"])
    say("three good statements", a)
    a.exec("INSERT INTO t (id, v) VALUES (?, ?)", [2, "again"])
    say("a duplicate key, with parameters", a)
    a.exec("SELEC (1)")
    say("an exec SQLite cannot read", a)
    a.commit()
    say("commit with none open", a)
    a.begin()
    say("begin", a)
    a.begin()
    say("begin inside one", a)
    a.rollback()
    say("rollback", a)
    a.rollback()
    say("rollback with none open", a)
    var part = a.query("SELECT CASE WHEN id = 2 THEN abs(-9223372036854775807 - 1) ELSE id END AS n FROM t ORDER BY id")
    print("rows ${part.count()}")
    say("a query refused on its second row", a)
    var whole = a.query("SELECT id FROM t ORDER BY id")
    print("rows ${whole.count()}")
    say("the next query", a)
    a.exec("BEGIN EXCLUSIVE")
    var tm = Timer.start()
    var b: SqliteDb = Sqlite.open(path, writeAhead: false, busyMs: 0)!
    say("an open under another's lock", b)
    b.exec("INSERT INTO t (id, v) VALUES (9, 'nine')")
    say("a write under it", b)
    # a busyMs ignored for the default would refuse just the same, five seconds later each
    print("busyMs: 0 refused at once: ${tm.elapsed() < 2500.0}")
    a.exec("COMMIT")
    b.exec("INSERT INTO t (id, v) VALUES (3, 'three')")
    say("its first statement after the lock went", b)
    a.close()
    b.close()
    var c: SqliteDb = Sqlite.open(path, busyMs: 0, writeAhead: true)!
    print("named, busyMs first: " + c.journalMode())
    say("a clean open", c)
    c.close()
    var d: SqliteDb = Sqlite.open(path, writeAhead: false)!
    print("named false: " + d.journalMode() + ", rows ${d.query("SELECT id FROM t").count()}")
    d.close()
    var neg: int = 0 - sys.args().count() - 6
    var e: SqliteDb? = Sqlite.open(path, busyMs: neg)
    print("negative busyMs answers nil: ${e == nil}")
    clean(path)
    print("sq_more: OK")
ZBR
sq_bad=""
for p in sq_fix sq_more; do
  (cd "$OUT" && "$ZEBRA" $p.zbr > "$OUT/${p}_zig_out.txt" 2> "$OUT/${p}_zig_err.txt"); zrc=$?
  (cd "$OUT" && "$ZEBRA" --target v $p.zbr > "$OUT/${p}_emit.txt" 2>&1)
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/$p.v" > "$OUT/${p}_v_out.txt" 2> "$OUT/${p}_v_err.txt"); vrc=$?
  grep -E '^(sqlite: |Sqlite\.open: )' "$OUT/${p}_zig_err.txt" > "$OUT/${p}_zig_said.txt"
  grep -E '^(sqlite: |Sqlite\.open: )' "$OUT/${p}_v_err.txt" > "$OUT/${p}_v_said.txt"
  if [ "$zrc" != 0 ] || ! tail -1 "$OUT/${p}_zig_out.txt" | grep -q ': OK$'; then sq_bad="$sq_bad $p(NO CONTROL: the Zig run exited $zrc: $(tail -c 160 "$OUT/${p}_zig_err.txt" | tr '\n' ' '))"
  elif [ "$(refusal_lines "$OUT/${p}_emit.txt" | wc -l)" != 0 ]; then sq_bad="$sq_bad $p(REFUSED: $(refusal_lines "$OUT/${p}_emit.txt" | head -1 | cut -c1-140))"
  elif [ "$vrc" != 0 ]; then sq_bad="$sq_bad $p(v exit $vrc: $(grep -m2 -E 'error|panic|assert' "$OUT/${p}_v_err.txt" | cut -c1-200 | tr '\n' ' '))"
  elif ! diff -q "$OUT/${p}_v_out.txt" "$OUT/${p}_zig_out.txt" > /dev/null; then sq_bad="$sq_bad $p(stdout differs, V then Zig: $(diff "$OUT/${p}_v_out.txt" "$OUT/${p}_zig_out.txt" | head -4 | cut -c1-160 | tr '\n' ' '))"
  elif ! diff -q "$OUT/${p}_v_said.txt" "$OUT/${p}_zig_said.txt" > /dev/null; then sq_bad="$sq_bad $p(the refusal lines differ, V then Zig: $(diff "$OUT/${p}_v_said.txt" "$OUT/${p}_zig_said.txt" | head -4 | cut -c1-160 | tr '\n' ' '))"; fi
done
# the controls of the comparison itself: the Zig run must have SAID refusals (an empty list
# equals an empty list), a lock refusal and the negative-busyMs words among them
if [ -n "$sq_bad" ]; then echo "sqlite: FAILED --$sq_bad"; fail=1
elif ! grep -qF 'sqlite: exec failed: database is locked (code 5)' "$OUT/sq_fix_zig_said.txt" || ! grep -qF 'sqlite: open failed: ' "$OUT/sq_more_zig_said.txt" || ! grep -qF 'is negative -- it is the wait in milliseconds, 0 to refuse at once' "$OUT/sq_more_zig_said.txt"; then echo "sqlite: FAILED -- the Zig run did not say the refusals the comparison rests on (NO CONTROL): $(cat "$OUT/sq_fix_zig_said.txt" "$OUT/sq_more_zig_said.txt" | head -4 | cut -c1-120 | tr '\n' ' ')"; fail=1
else echo "sqlite: ok -- both programs alike on both backends: stdout ($(wc -l < "$OUT/sq_fix_zig_out.txt") + $(wc -l < "$OUT/sq_more_zig_out.txt") lines) and the refusal lines on stderr ($(wc -l < "$OUT/sq_fix_zig_said.txt") + $(wc -l < "$OUT/sq_more_zig_said.txt"))"; fi
echo "── Net.resolve asks the system resolver on both backends, and refuses what is no host name in the same words (BUG-726) ──"
rows=$((rows + 1))
# The V route had no Net at all until 2026-11-14 (a program naming it was refused). Two
# programs, each through both backends: the Zig route's own fixture for BUG-726, and one
# with the refusals written out and a local named `net` (the emitted V file imports a module
# of that name). Compared: stdout whole, and stderr's refusals of text that is no host name
# -- the words both routes agree on. A lookup that FAILS says the resolver's own reason,
# which differs by backend and by machine, so no such host is in either program.
cp "$WT/test/bug726_net_resolve_test.zbr" "$OUT/nr_fix.zbr"
cat > "$OUT/nr_more.zbr" <<'ZBR'
def main()
    var net = Net.resolve("localhost")
    print("localhost: ${net.len > 0}, first ${net.at(0)}")
    print("an IPv4 literal: " + Net.resolve("192.0.2.7").join(" "))
    print("an IPv6 literal: " + Net.resolve("::1").join(" "))
    var bad: List(str) = ["bad host", "", "-lead.example", "a..b", "trail-.example", "under_score.example", "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.example"]
    for b in bad
        var got = Net.resolve(b)
        print("no host name '" + b + "': ${got.len == 0}")
    var grown = Net.resolve("127.0.0.1")
    grown.add("more")
    print("a list like any other: ${grown.len} " + grown.join(" "))
    print("nr_more: OK")
ZBR
nr_bad=""
for p in nr_fix nr_more; do
  (cd "$OUT" && "$ZEBRA" $p.zbr > "$OUT/${p}_zig_out.txt" 2> "$OUT/${p}_zig_err.txt"); zrc=$?
  (cd "$OUT" && "$ZEBRA" --target v $p.zbr > "$OUT/${p}_emit.txt" 2>&1)
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/$p.v" > "$OUT/${p}_v_out.txt" 2> "$OUT/${p}_v_err.txt"); vrc=$?
  grep -E '^net: cannot resolve ".*": [A-Za-z]+ \(not a host name or an IP address\)' "$OUT/${p}_zig_err.txt" > "$OUT/${p}_zig_said.txt"
  grep -E '^net: cannot resolve ".*": [A-Za-z]+ \(not a host name or an IP address\)' "$OUT/${p}_v_err.txt" > "$OUT/${p}_v_said.txt"
  if [ "$zrc" != 0 ] || ! tail -1 "$OUT/${p}_zig_out.txt" | grep -q ': OK$'; then nr_bad="$nr_bad $p(NO CONTROL: the Zig run exited $zrc: $(tail -c 160 "$OUT/${p}_zig_err.txt" | tr '\n' ' '))"
  elif [ "$(refusal_lines "$OUT/${p}_emit.txt" | wc -l)" != 0 ]; then nr_bad="$nr_bad $p(REFUSED: $(refusal_lines "$OUT/${p}_emit.txt" | head -1 | cut -c1-140))"
  elif [ "$vrc" != 0 ]; then nr_bad="$nr_bad $p(v exit $vrc: $(grep -m2 -E 'error|panic|assert' "$OUT/${p}_v_err.txt" | cut -c1-200 | tr '\n' ' '))"
  elif ! diff -q "$OUT/${p}_v_out.txt" "$OUT/${p}_zig_out.txt" > /dev/null; then nr_bad="$nr_bad $p(stdout differs, V then Zig: $(diff "$OUT/${p}_v_out.txt" "$OUT/${p}_zig_out.txt" | head -4 | cut -c1-160 | tr '\n' ' '))"
  elif ! diff -q "$OUT/${p}_v_said.txt" "$OUT/${p}_zig_said.txt" > /dev/null; then nr_bad="$nr_bad $p(the refusal lines differ, V then Zig: $(diff "$OUT/${p}_v_said.txt" "$OUT/${p}_zig_said.txt" | head -4 | cut -c1-160 | tr '\n' ' '))"; fi
done
# the controls of the comparison itself: the Zig run must have SAID the refusals (an empty
# list equals an empty list), seven of them in the second program, and the V file must have
# been built WITH the net section (a program that named no znet_ call would diff clean)
if [ -n "$nr_bad" ]; then echo "net: FAILED --$nr_bad"; fail=1
elif [ "$(wc -l < "$OUT/nr_more_zig_said.txt")" != 7 ] || ! grep -qF 'net: cannot resolve "bad host": InvalidHostName (not a host name or an IP address)' "$OUT/nr_fix_zig_said.txt"; then echo "net: FAILED -- NO CONTROL: the Zig runs did not say the refusals the comparison is about ($(wc -l < "$OUT/nr_fix_zig_said.txt") and $(wc -l < "$OUT/nr_more_zig_said.txt") lines, wanted 1 and 7)"; fail=1
elif ! grep -q 'znet_resolve(' "$OUT/nr_more.v" || ! grep -q '^import net$' "$OUT/nr_more.v"; then echo "net: FAILED -- the emitted V names no znet_resolve or does not import net: the row compared something else"; fail=1
else echo "net: ok -- both programs alike on both backends: stdout ($(wc -l < "$OUT/nr_fix_zig_out.txt") + $(wc -l < "$OUT/nr_more_zig_out.txt") lines) and the refusals of what is no host name ($(wc -l < "$OUT/nr_fix_zig_said.txt") + $(wc -l < "$OUT/nr_more_zig_said.txt") lines)"; fi
echo "── the V this runs with verifies HTTPS certificates by default (the V route's Http.get is V's http.get) ──"
rows=$((rows + 1))
# zebra_rt.v's zhttp_get / zhttp_post call V's http.get / http.post with no config, so the V
# route's answer to a certificate nobody signed is V's default. Until vlang/v 40774847a9
# (2026-11-08) that default was NOT to check: under the pin before this one (b399a50) http.get
# answered 200 from a self-signed host and from an expired one, where the Zig route refuses
# both. A test of the behaviour needs the network, which no gate has; this leg reads the
# default out of the V it was given instead. Every `validate bool` field in the two files must
# say `= true`. A file that is missing, or that has no such field any more, is REFUSED too:
# when the shape changes this leg can no longer tell, and must not read that as a pass.
cert_root=$(dirname "$V"); cert_bad=""
for f in vlib/net/http/http.v vlib/net/http/request.v; do
  if [ ! -f "$cert_root/$f" ]; then cert_bad="$cert_bad $f(not found beside $V: nothing was read)"; continue; fi
  cert_fields=$(grep -cE '^[[:space:]]+validate[[:space:]]+bool' "$cert_root/$f")
  cert_on=$(grep -cE '^[[:space:]]+validate[[:space:]]+bool[[:space:]]*=[[:space:]]*true' "$cert_root/$f")
  if [ "$cert_fields" = 0 ]; then cert_bad="$cert_bad $f(no \`validate bool\` field: the file's shape changed and this leg can no longer tell)"
  elif [ "$cert_on" != "$cert_fields" ]; then cert_bad="$cert_bad $f($cert_on of $cert_fields \`validate\` fields default to true)"; fi
done
if [ -n "$cert_bad" ]; then echo "certs: FAILED -- this V does not verify HTTPS certificates by default, or it cannot be told:$cert_bad -- use a V at or after vlang/v 40774847a9 (the pin, /c/Projects/v-0.5.3/v.exe)"; fail=1
else echo "certs: ok -- FetchConfig.validate and Request.validate default to true in $cert_root/vlib/net/http"; fi
echo "── a container printed, interpolated or joined is the Zig route's text; Json.parse stops at 256 levels (BUG-723, BUG-734) ──"
rows=$((rows + 1))
# Three programs through both backends, stdout compared whole, and a fourth that must be
# REFUSED. show_fix and jd_fix are the Zig route's own fixtures (test/bug723_chars_value_test.zbr:
# s.chars() and s.bytes() as values, printed, counted, joined; test/bug734_json_depth_test.zbr:
# arrays, objects and mixed nesting at 256 and 257, 100,000 levels, brackets inside strings).
# show_more is what the first does not reach: every element kind the V route prints, in a
# print, a hole and a join, empty, nested three deep, as a map's value, through a field.
# Until BUG-723 a container in a print or a hole was V's own str() of the boxed type
# (`&ZList[rune]{ items: [...] }`). A map and a set are printed with ONE entry: their order
# is promised on neither route. A container's toString() is the same text (BUG-743: the Zig
# route printed Zig's own struct dump there until 718330a; this row's first run found it).
# show_fix2 is the Zig route's fixture for that (test/bug743_tostring_show_test.zbr), which
# also asks for a class, a struct and an enum as text and writes a set literal. show_types
# is what IT does not reach, and what it found on this route: a class without its own
# toString printed V's dump and one with its own printed `&Named(own)` in a hole (BUG-746);
# a struct built with fewer arguments than fields got zero, not the field's default, and a
# class's list or class field with a declared default started empty or nil (BUG-745).
# show_fix3 is the Zig route's fixture for a class that reaches itself (BUG-749,
# test/bug749_show_self_ref_test.zbr: one met again on the path being printed is
# `Name{...}`, a shared one prints in full). show_cycle is what it does not reach: the way
# back through a list, a map and a struct, the cut at 256 levels, and four threads printing
# one cyclic object at once (the path is each thread's own). show_opt is an optional as text:
# printed and in a hole it was still V's own (`Option(none)`, V's dump of the class inside).
cp "$WT/test/bug723_chars_value_test.zbr" "$OUT/show_fix.zbr"
cp "$WT/test/bug734_json_depth_test.zbr" "$OUT/jd_fix.zbr"
cp "$WT/test/bug743_tostring_show_test.zbr" "$OUT/show_fix2.zbr"
cp "$WT/test/bug749_show_self_ref_test.zbr" "$OUT/show_fix3.zbr"
cat > "$OUT/show_cycle.zbr" <<'ZBR'
# What the Zig route's BUG-749 fixture does not reach: a cycle that passes through a list,
# a map, a struct and an optional on its way back; the cut at 256 levels; and the path being
# each thread's own (four threads print one cyclic object at once: a path shared between
# them would write `Node{...}` for an object another thread is in the middle of).

class Node
    var name: str = "n"
    var kids: List(Node) = List(Node)()
    var by: HashMap(str, Node) = HashMap(str, Node)()

struct Slot
    var held: Link? = nil

class Link
    var id: int = 0
    var slot: Slot = Slot()
    var next: Link? = nil

var failures: int = 0

def check(what: str, got: str, want: str)
    if got == want
        print("${what}: ok")
    else
        print("  WRONG: ${what}: got '${got}', want '${want}'")
        failures += 1

def count(hay: str, needle: str): int
    var n: int = 0
    var at: int = hay.indexOf(needle)
    while at >= 0
        n += 1
        var rest: str = hay.substring(at + needle.len, hay.len)
        var nx: int = rest.indexOf(needle)
        if nx < 0
            at = -1
        else
            at = at + needle.len + nx
    return n

def main()
    var root = Node()
    root.name = "root"
    root.kids.add(root)
    check("through-a-list", root.toString(), "Node{name: \"root\", kids: [Node{...}], by: {}}")

    var m = Node()
    m.name = "m"
    m.by.set("me", m)
    check("through-a-map", "${m}", "Node{name: \"m\", kids: [], by: {me: Node{...}}}")

    var a = Link()
    a.id = 1
    var b = Link()
    b.id = 2
    a.slot = Slot(held: b)
    b.next = a
    check("through-a-struct", a.toString(), "Link{id: 1, slot: Slot{held: Link{id: 2, slot: Slot{held: nil}, next: Link{...}}}, next: nil}")

    # 300 links in a line: 256 are written, the 257th is cut
    var head = Link()
    var tail = head
    for i in 1..300
        var nx = Link()
        nx.id = i
        tail.next = nx
        tail = nx
    var deep: str = head.toString()
    check("deep-written", count(deep, "Link{id:").toString(), "256")
    check("deep-cut", count(deep, "Link{...}").toString(), "1")
    # and the path is empty again after it: the same value prints the same
    check("deep-again", (head.toString() == deep).toString(), "true")
    check("after-deep", root.toString(), "Node{name: \"root\", kids: [Node{...}], by: {}}")

    # four threads, one cyclic object, 500 prints each
    var want: str = root.toString()
    var done: Chan(int) = Chan(int)(8)
    for t in 0..4
        sys.go(def()
            capture
                var r: Node = root
                var w: str = want
                var d: Chan(int) = done
            var bad: int = 0
            for k in 0..500
                if r.toString() != w
                    bad += 1
            d.send(bad)
        )
    var wrong: int = 0
    for t in 0..4
        var got: int? = done.recv()
        if got as g
            wrong += g
        else
            wrong += 1000
    check("four-threads", wrong.toString(), "0")

    if failures == 0
        print("show_cycle: OK")
    else
        print("show_cycle: ${failures} WRONG")
ZBR
cat > "$OUT/show_types.zbr" <<'ZBR'
# BUG-745 / BUG-746, the V half: a class, a struct and an enum as text -- printed,
# in a hole, from toString(), inside a container, as a field of another -- and a
# struct built with fewer arguments than it has fields.

class Leaf
    var name: str = "leaf"
    var n: int = 2
    var note: str? = nil
    var count: int? = 5

class Tagged
    var t: str = "own"
    cue toString(): str
        return "Tagged(${.t})"

struct Rgb
    var r: int = 3
    var g: int = 4

enum Hue
    warm
    cold

class Box
    var hue: Hue = Hue.cold
    var rgb: Rgb = Rgb()
    var tags: List(str) = ["a"]
    var tagged: Tagged = Tagged()

def main()
    # a class without its own toString: Name{field: value, ...}, a string field quoted
    var lf = Leaf()
    print(lf)
    print("hole: ${lf}")
    print("toString: " + lf.toString())
    var two = Leaf()
    two.name = "two"
    two.note = "noted"
    two.count = nil
    print(two)

    # a class with its own: that text, with no `&` before it in a hole
    var tg = Tagged()
    print(tg)
    print("hole: ${tg}")
    print("toString: " + tg.toString())

    # a struct with no cue init: a missing argument is the field's default (BUG-745)
    var none_given = Rgb()
    print(none_given)
    var one_given = Rgb(9)
    print(one_given)
    var both_given = Rgb(7, 8)
    print("hole: ${both_given} toString: " + both_given.toString())
    print("fields: ${none_given.r} ${none_given.g} ${one_given.r} ${one_given.g}")

    # an enum, and all of them as fields of a class
    var h = Hue.warm
    print(h)
    print("hole: ${h} toString: " + h.toString())
    var bx = Box()
    print(bx)

    # inside containers
    var leaves: List(Leaf) = [lf]
    print(leaves)
    var tgs: List(Tagged) = [tg]
    print(tgs)
    var hues: List(Hue) = [Hue.warm, Hue.cold]
    print(hues)
    var rgbs: List(Rgb) = [none_given, one_given]
    print("hole: ${rgbs}")
    var by_name: HashMap(str, Leaf) = HashMap(str, Leaf)()
    by_name.set("k", lf)
    print(by_name)

    # a set literal
    var st: Set(int) = {4}
    print(st)
    var words: Set(str) = {"w"}
    print("hole: ${words} count ${words.count()}")
    print("show_types: OK")
ZBR
cat > "$OUT/show_more.zbr" <<'ZBR'
# BUG-723, the V half: what the Zig fixture does not reach. A container printed
# by print, by an interpolation hole and by toString(), for every element kind
# the V route prints, nested, empty, and as a map's value. A map and a set are
# printed with ONE entry only: their order is not promised on either route.

class Shelf
    var names: List(str)
    var counts: HashMap(str, int)

    cue init()
        .names = ["a", "b"]
        .counts = HashMap(str, int)()
        .counts.set("only", 7)

    def show(): str
        return "${.names} ${.counts}"

def main()
    var ints: List(int) = [1, 2, 3]
    var strs: List(str) = ["a", "b c", ""]
    var floats: List(float) = [1.0, 2.5, 0.1]
    var bools: List(bool) = [true, false]
    var cs: List(char) = "aéb".chars()
    var bs: List(byte) = "hi".bytes()
    print(ints)
    print(strs)
    print(floats)
    print(bools)
    print(cs)
    print(bs)
    print("holes: ${ints} ${strs} ${floats} ${bools} ${cs} ${bs}")
    print("two args:", ints, strs)
    print("toString: " + ints.toString() + " " + strs.toString() + " " + cs.toString() + " " + floats.toString())
    # joins of what is not a list of strings
    print("joins: " + ints.join("+") + " " + floats.join(" ") + " " + bools.join("/") + " " + cs.join("-") + " " + bs.join(","))

    # empty ones
    var none: List(str) = List(str)()
    print(none)
    print("empty hole: ${none}")

    # nested
    var grid: List(List(int)) = [[1, 2], [3], List(int)()]
    print(grid)
    print("grid hole: ${grid}")
    var words: List(List(str)) = [["a"], ["b", "c"]]
    print(words)
    var deep: List(List(List(int))) = [[[1], [2, 3]], [[4]]]
    print(deep)

    # a map and a set, one entry each
    var m: HashMap(str, int) = HashMap(str, int)()
    m.set("a", 1)
    print(m)
    print("map hole: ${m}")
    var ms: HashMap(str, str) = HashMap(str, str)()
    ms.set("k", "v")
    print(ms)
    var ml: HashMap(str, List(str)) = HashMap(str, List(str))()
    ml.set("k", ["x", "y"])
    print(ml)
    var mi: HashMap(int, List(int)) = HashMap(int, List(int))()
    mi.set(4, [5])
    print(mi)
    var empty_map: HashMap(str, int) = HashMap(str, int)()
    print(empty_map)
    var s: Set(str) = Set(str)()
    s.add("x")
    print(s)
    var si: Set(int) = Set(int)()
    si.add(9)
    print("set hole: ${si}")
    var lm: List(HashMap(str, int)) = [m]
    print(lm)
    print("map toString: " + m.toString() + " " + ml.toString() + " set: " + s.toString() + " nested: " + grid.toString())

    # through fields
    var sh = Shelf()
    print(sh.show())
    print(sh.names)

    # a char and a string OUTSIDE a container are bare, as they always were
    print(cs.at(1))
    print(strs.at(1))
    print("show_more: OK")
ZBR
cat > "$OUT/show_refuse.zbr" <<'ZBR'
interface Labelled
    def label(): str

class Tag implements Labelled
    var t: str = "x"
    def label(): str
        return .t

def main()
    var os: List(int?) = [1, nil]
    print("${os}")
    var ls: List(Labelled) = [Tag()]
    print(ls)
ZBR
cat > "$OUT/show_opt.zbr" <<'ZBR'
# An optional as text (BUG-746's ground): printed and in a hole, `nil` or the value as the Zig
# route writes it -- never V's `Option(none)` / `&Option(&nil)` or its dump of a class inside.
# The last lines are a cycle that goes round through a cue toString's own hole (`"${.b}"`):
# V's dump recursed there until the stack ended.

class Leaf
    var name: str = "leaf"

struct Rgb
    var r: int = 1

enum Hue
    warm
    cold

class Holder
    var l: Leaf? = nil
    var n: int? = nil
    def show(): str
        return "l=${.l} n=${.n}"

class Owner
    var b: Held? = nil
    cue toString(): str
        return "Owner<${.b}>"

class Held
    var o: Owner? = nil

def main()
    var a: int? = 5
    var b: int? = nil
    var s: str? = "hi"
    var t: str? = nil
    var f: float? = 2.0
    var k: bool? = true
    var c: char? = c'x'
    var l: Leaf? = Leaf()
    var m: Leaf? = nil
    var r: Rgb? = Rgb()
    var h: Hue? = Hue.cold
    var xs: List(int)? = [1, 2]
    print("int ${a} ${b}")
    print("str ${s} ${t}")
    print("float ${f} bool ${k} char ${c}")
    print("class ${l} ${m}")
    print("struct ${r} enum ${h}")
    print("list ${xs}")
    print(a)
    print(s)
    print(l)
    print(m)
    print(xs)
    var hd = Holder()
    print(hd.show())
    hd.l = Leaf()
    hd.n = 3
    print(hd.show())
    var ow = Owner()
    var held = Held()
    ow.b = held
    held.o = ow
    print(ow.toString())
    print("${held}")
    print("show_opt: OK")
ZBR
show_bad=""
for p in show_fix jd_fix show_more show_fix2 show_types show_fix3 show_cycle show_opt; do
  (cd "$OUT" && "$ZEBRA" $p.zbr > "$OUT/${p}_zig_out.txt" 2> "$OUT/${p}_zig_err.txt"); zrc=$?
  (cd "$OUT" && "$ZEBRA" --target v $p.zbr > "$OUT/${p}_emit.txt" 2>&1)
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/$p.v" > "$OUT/${p}_v_out.txt" 2> "$OUT/${p}_v_err.txt"); vrc=$?
  if [ "$zrc" != 0 ] || ! tail -1 "$OUT/${p}_zig_out.txt" | grep -q ': OK$'; then show_bad="$show_bad $p(NO CONTROL: the Zig run exited $zrc and ended '$(tail -1 "$OUT/${p}_zig_out.txt" | cut -c1-80)': $(tail -c 160 "$OUT/${p}_zig_err.txt" | tr '\n' ' '))"
  elif [ "$(refusal_lines "$OUT/${p}_emit.txt" | wc -l)" != 0 ]; then show_bad="$show_bad $p(REFUSED: $(refusal_lines "$OUT/${p}_emit.txt" | head -1 | cut -c1-140))"
  elif [ "$vrc" != 0 ]; then show_bad="$show_bad $p(v exit $vrc: $(grep -m2 -E 'error|panic|assert' "$OUT/${p}_v_err.txt" | cut -c1-200 | tr '\n' ' '))"
  elif ! diff -q "$OUT/${p}_v_out.txt" "$OUT/${p}_zig_out.txt" > /dev/null; then show_bad="$show_bad $p(stdout differs, V then Zig: $(diff "$OUT/${p}_v_out.txt" "$OUT/${p}_zig_out.txt" | head -4 | cut -c1-160 | tr '\n' ' '))"; fi
done
# the refusals: a container of an optional (V's generics take no option type: named where the
# type is spelled, where until BUG-746's work it reached V and failed there), and an interface
# value printed -- each by name, never V's str()
(cd "$OUT" && "$ZEBRA" --target v show_refuse.zbr > "$OUT/show_refuse_emit.txt" 2>&1)
show_refused=$(grep -cE '^    (a List of an optional \(\?i64\)|printing a Labelled )' "$OUT/show_refuse_emit.txt")
# the controls of the comparison itself: the Zig run must have printed the containers the
# row is about (the spelling the V side is held to), the emitted V must reach the runtime's
# printers and a nested helper (a program that printed no container would diff clean), and
# the depth fixture's V file must call the scan
if [ -n "$show_bad" ]; then echo "show: FAILED --$show_bad"; fail=1
elif ! grep -qxF "['a', 'é', 'b']" "$OUT/show_more_zig_out.txt" || ! grep -qxF '{k: ["x", "y"]}' "$OUT/show_more_zig_out.txt" || ! grep -qxF '[[[1], [2, 3]], [[4]]]' "$OUT/show_more_zig_out.txt"; then echo "show: FAILED -- NO CONTROL: the Zig run did not print the containers the comparison is about"; fail=1
elif ! grep -q 'zshow_list(' "$OUT/show_more.v" || ! grep -q '^fn zshow_h[0-9]' "$OUT/show_more.v" || ! grep -q 'zjoin_with(' "$OUT/show_more.v" || ! grep -q 'zshow_map(' "$OUT/show_more.v"; then echo "show: FAILED -- the emitted V names no zshow_list / zshow_map / zjoin_with or no nested helper: the row compared something else"; fail=1
elif ! grep -q 'if zjson_too_deep(zr_s)' "$OUT/jd_fix.v"; then echo "show: FAILED -- the depth fixture's V file does not call the scan"; fail=1
elif ! grep -qxF 'Box{hue: cold, rgb: Rgb{r: 3, g: 4}, tags: ["a"], tagged: Tagged(own)}' "$OUT/show_types_zig_out.txt" || ! grep -qxF 'Rgb{r: 9, g: 4}' "$OUT/show_types_zig_out.txt" || ! grep -qxF 'hole: Tagged(own)' "$OUT/show_types_zig_out.txt"; then echo "show: FAILED -- NO CONTROL: the Zig run did not print the class, struct and default lines show_types is about"; fail=1
elif ! grep -qE '^fn zshow_h[0-9]+\(zr_e &Leaf\) string' "$OUT/show_types.v" || ! grep -q 'zset_of\[' "$OUT/show_types.v"; then echo "show: FAILED -- the emitted V has no class printer or no set literal: show_types compared something else"; fail=1
elif ! grep -qxF 'class Leaf{name: "leaf"} nil' "$OUT/show_opt_zig_out.txt" || ! grep -qxF 'Owner<Held{o: Owner<Held{...}>}>' "$OUT/show_opt_zig_out.txt"; then echo "show: FAILED -- NO CONTROL: the Zig run did not print the optional and the cue-toString cycle show_opt is about"; fail=1
elif ! grep -q 'if !zshow_enter(voidptr(zr_e))' "$OUT/show_cycle.v" || ! grep -q 'if !zshow_enter(voidptr(zr_e))' "$OUT/show_fix3.v"; then echo "show: FAILED -- the emitted class printers do not ask the path (zshow_enter): the cycle programs compared something else"; fail=1
elif [ "$show_refused" != 2 ]; then echo "show: FAILED -- a list of an optional and a printed interface must each be refused by name ($show_refused of 2): $(refusal_lines "$OUT/show_refuse_emit.txt" | head -2 | cut -c1-120 | tr '\n' ' ')"; fail=1
else echo "show: ok -- eight programs alike on both backends ($(wc -l < "$OUT/show_fix_zig_out.txt") + $(wc -l < "$OUT/jd_fix_zig_out.txt") + $(wc -l < "$OUT/show_more_zig_out.txt") + $(wc -l < "$OUT/show_fix2_zig_out.txt") + $(wc -l < "$OUT/show_types_zig_out.txt") + $(wc -l < "$OUT/show_fix3_zig_out.txt") + $(wc -l < "$OUT/show_cycle_zig_out.txt") + $(wc -l < "$OUT/show_opt_zig_out.txt") lines); a list of an optional and a printed interface refused by name"; fi
echo "── a program name V's builtin module keeps privately is moved aside (vlang/v#32404: class Node was built by the sorted map's new_node) ──"
rows=$((rows + 1))
# V master gives a program function the BODY of a private builtin function of the same name
# and signature, silently: `fn new_node() &Node` returned a mapnode, so a `class Node` came
# back with no field defaults and a nil list. CodeGenV carries the private names and writes
# such a name with a trailing `_`. Three legs: the program below is alike on both routes;
# its V names the moved constructor (a program that met no such name would diff clean);
# and the emitter's list still covers the private names of the V in use, read from the
# vlib beside it -- a pin move that adds one fails here, by name, before it bites.
# The PUBLIC half (2026-11-30, Fable): a top-level def named like a public function of
# builtin -- `def copy`, `error`, `free`, `malloc`, `intMax`, `atExit` -- was V's "cannot
# redefine builtin public function" under "nothing refused". CodeGenV.freeFnName moves such a
# def aside (`copy_`), and a def used as a value follows it. Its legs are the private half's:
# names_pub.zbr alike on both routes, its V naming the moved defs, and the emitter's public
# list (vBuiltinPublicNames) covering every `pub fn name(` of the V in use. Only a free
# function collides: the program also has a method, a field and a local of such names, which
# must stay as written. Red-checked with the emitter rebuilt not to move the def: the V
# build fails on `copy`.
# CANNOT SEE: a public builtin function the pinned V declares only for another OS or under
# a compile-time flag in a file this glob does not read (vlib/builtin/*/).
cp "$WT/test/bug851_v_builtin_public_names_test.zbr" "$OUT/names_pub.zbr"   # (a tracked fixture: the smoke suite runs it on the Zig route)
cat > "$OUT/names.zbr" <<'ZBR'
# Names V's builtin module keeps privately (vlang/v#32404): a class Node's constructor is
# `new_node`, which V master silently swaps for its sorted map's. Each shape a program can
# write such a name in -- a class with defaults, a class with an init, a struct, a function,
# a method, a field, a local -- must behave as on the Zig route.

class Node
    var name: str = "n"
    var kids: List(Node) = List(Node)()

class MapInit
    var size: int
    cue init(size: int)
        .size = size
    def newNode(): int
        return .size + 1

struct MapData
    var cap: int = 4
    var newMap: int = 9

def isTerminal(): bool
    return true

def newDenseArray(a: int, b: int): int
    return a * 10 + b

def main()
    var root = Node()
    root.kids.add(root)
    print("node: ${root.name} ${root.kids.count()}")
    var sm = MapInit(3)
    print("map init: ${sm.size} ${sm.newNode()}")
    var da = MapData()
    print("map data: ${da.cap} ${da.newMap}")
    var d2 = MapData(cap: 6)
    print("map data 2: ${d2.cap} ${d2.newMap}")
    print("def: ${isTerminal()} ${newDenseArray(4, 2)}")
    var vqsort: int = 5
    var abs64: int = vqsort + 1
    print("locals: ${vqsort} ${abs64}")
    print("names: OK")
ZBR
(cd "$OUT" && "$ZEBRA" names.zbr > "$OUT/names_zig_out.txt" 2> "$OUT/names_zig_err.txt"); zrc=$?
(cd "$OUT" && "$ZEBRA" --target v names.zbr > "$OUT/names_emit.txt" 2>&1)
(cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/names.v" > "$OUT/names_v_out.txt" 2> "$OUT/names_v_err.txt"); vrc=$?
names_root=$(dirname "$V")
ls "$names_root"/vlib/builtin/*.v 2>/dev/null | grep -v '_test\.v$' | xargs -r grep -hoE '^fn [a-z_0-9]+\(' 2>/dev/null | sed -E 's/^fn //; s/\($//' | grep -vxE 'main|init' | LC_ALL=C sort -u > "$OUT/names_v_private.txt"
grep -A3 '^def vBuiltinPrivateNames' "$WT/selfhost/CodeGenV.zbr" | grep -oE 'return " [^"]*"' | tr ' ' '\n' | grep -E '^[a-z_0-9]+$' | LC_ALL=C sort -u > "$OUT/names_emitter.txt"
names_missing=$(LC_ALL=C comm -23 "$OUT/names_v_private.txt" "$OUT/names_emitter.txt" | tr '\n' ' ')
(cd "$OUT" && "$ZEBRA" names_pub.zbr > "$OUT/names_pub_zig_out.txt" 2> "$OUT/names_pub_zig_err.txt"); pzrc=$?
(cd "$OUT" && "$ZEBRA" --target v names_pub.zbr > "$OUT/names_pub_emit.txt" 2>&1)
(cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/names_pub.v" > "$OUT/names_pub_v_out.txt" 2> "$OUT/names_pub_v_err.txt"); pvrc=$?
ls "$names_root"/vlib/builtin/*.v 2>/dev/null | grep -v '_test\.v$' | xargs -r grep -hoE '^pub fn [a-z_0-9]+(\[[^]]*\])?\(' 2>/dev/null | sed -E 's/^pub fn ([a-z_0-9]+).*/\1/' | LC_ALL=C sort -u > "$OUT/names_v_public.txt"
grep -A1 '^def vBuiltinPublicNames' "$WT/selfhost/CodeGenV.zbr" | grep -oE 'return " [^"]*"' | tr ' ' '\n' | grep -E '^[a-z_0-9]+$' | LC_ALL=C sort -u > "$OUT/names_emitter_public.txt"
names_pub_missing=$(LC_ALL=C comm -23 "$OUT/names_v_public.txt" "$OUT/names_emitter_public.txt" | tr '\n' ' ')
if [ "$zrc" != 0 ] || ! tail -1 "$OUT/names_zig_out.txt" | grep -qx 'names: OK'; then echo "names: FAILED -- NO CONTROL: the Zig run exited $zrc and ended '$(tail -1 "$OUT/names_zig_out.txt" | cut -c1-80)'"; fail=1
elif [ "$(refusal_lines "$OUT/names_emit.txt" | wc -l)" != 0 ]; then echo "names: FAILED -- REFUSED: $(refusal_lines "$OUT/names_emit.txt" | head -1 | cut -c1-140)"; fail=1
elif [ "$vrc" != 0 ]; then echo "names: FAILED -- v exit $vrc: $(grep -m2 -E 'error|panic|Unhandled' "$OUT/names_v_err.txt" | cut -c1-200 | tr '\n' ' ')"; fail=1
elif ! diff -q "$OUT/names_v_out.txt" "$OUT/names_zig_out.txt" > /dev/null; then echo "names: FAILED -- stdout differs, V then Zig: $(diff "$OUT/names_v_out.txt" "$OUT/names_zig_out.txt" | head -4 | cut -c1-160 | tr '\n' ' ')"; fail=1
elif ! grep -q '^fn new_node_() &Node' "$OUT/names.v" || ! grep -q '^fn is_terminal_() bool' "$OUT/names.v"; then echo "names: FAILED -- the emitted V does not move new_node / is_terminal aside: the program met no private name and compared nothing"; fail=1
elif ! grep -qx 'new_node' "$OUT/names_v_private.txt" || [ "$(wc -l < "$OUT/names_v_private.txt")" -lt 100 ]; then echo "names: FAILED -- cannot read builtin's private functions beside this V ($names_root/vlib/builtin: $(wc -l < "$OUT/names_v_private.txt") names, new_node not among them or too few): the emitter's list cannot be checked against it"; fail=1
elif [ -n "$names_missing" ]; then echo "names: FAILED -- this V's builtin has private functions the emitter's list (vBuiltinPrivateNames in CodeGenV.zbr) lacks: $(echo "$names_missing" | cut -c1-200)"; fail=1
elif [ "$pzrc" != 0 ] || ! tail -1 "$OUT/names_pub_zig_out.txt" | grep -qx 'names_pub: OK'; then echo "names: FAILED -- NO CONTROL for the public half: the Zig run exited $pzrc and ended '$(tail -1 "$OUT/names_pub_zig_out.txt" | cut -c1-80)'"; fail=1
elif [ "$(refusal_lines "$OUT/names_pub_emit.txt" | wc -l)" != 0 ]; then echo "names: FAILED -- the public half REFUSED: $(refusal_lines "$OUT/names_pub_emit.txt" | head -1 | cut -c1-140)"; fail=1
elif [ "$pvrc" != 0 ]; then echo "names: FAILED -- the public half: v exit $pvrc: $(grep -m2 -E 'error|panic|Unhandled' "$OUT/names_pub_v_err.txt" | cut -c1-200 | tr '\n' ' ')"; fail=1
elif ! diff -q "$OUT/names_pub_v_out.txt" "$OUT/names_pub_zig_out.txt" > /dev/null; then echo "names: FAILED -- the public half's stdout differs, V then Zig: $(diff "$OUT/names_pub_v_out.txt" "$OUT/names_pub_zig_out.txt" | head -4 | cut -c1-160 | tr '\n' ' ')"; fail=1
elif ! grep -q '^fn copy_(n i64) i64' "$OUT/names_pub.v" || ! grep -q '^fn malloc_(n i64) i64' "$OUT/names_pub.v" || ! grep -q 'mut f := copy_$' "$OUT/names_pub.v"; then echo "names: FAILED -- the emitted V does not move the defs copy / malloc aside, or the def used as a value does not follow: the program met no public name and compared nothing"; fail=1
elif ! grep -q ') copy() i64' "$OUT/names_pub.v"; then echo "names: FAILED -- the METHOD copy was renamed too: only a free function collides with builtin"; fail=1
elif ! grep -qx 'malloc' "$OUT/names_v_public.txt" || [ "$(wc -l < "$OUT/names_v_public.txt")" -lt 60 ]; then echo "names: FAILED -- cannot read builtin's public functions beside this V ($names_root/vlib/builtin: $(wc -l < "$OUT/names_v_public.txt") names, malloc not among them or too few): the emitter's public list cannot be checked"; fail=1
elif [ -n "$names_pub_missing" ]; then echo "names: FAILED -- this V's builtin has public functions the emitter's list (vBuiltinPublicNames in CodeGenV.zbr) lacks: $(echo "$names_pub_missing" | cut -c1-200)"; fail=1
else echo "names: ok -- a class Node, a struct, a function, a field and a local named like builtin's private functions are alike on both backends ($(wc -l < "$OUT/names_zig_out.txt") lines); the emitter's list covers all $(wc -l < "$OUT/names_v_private.txt") private names of $names_root/vlib/builtin; defs named like its public functions are moved aside and alike on both backends ($(wc -l < "$OUT/names_pub_zig_out.txt") lines), the public list covering all $(wc -l < "$OUT/names_v_public.txt")"; fi
echo "── a JsonValue is a shared handle (BUG-751); put / append store a snapshot and refuse a wrong kind or a 257th level (BUG-722) ──"
rows=$((rows + 1))
# Until 2026-11-16 a JsonValue was x.json2's Any BY VALUE on this route and `j.put(k, v)` was
# rewritten `j = zjson_put(j, k, v)`: a second name, a parameter and a value read out with
# get were each a copy, an object's members came out in ALPHABETICAL order (json2's encoder),
# put on an array silently made an object of it, and nothing held the builder to 256 levels.
# It is `&ZJson` now, a node of the runtime's own tree. Two halves:
#  - BUG-722's four fixtures (test/), alike on both routes: the nest fixture line for line,
#    and the three that must STOP -- both routes exit non-zero with the same `Json: ...`
#    message and neither prints SURVIVED.
#  - BUG-751's three fixtures (test/), alike on both routes: the handle fixture line for line
#    (both routes took the flip together, 2026-11-16), the two depth refusals stopped by the
#    same message. A JsonValue as text is its JSON text on both (BUG-754, the fixture's last
#    three checks and its print).
json_both() {
  (cd "$OUT" && "$ZEBRA" "$1.zbr" > "$OUT/$1_zig_out.txt" 2> "$OUT/$1_zig_err.txt"); echo $? > "$OUT/$1_zig_rc.txt"
  json_v "$1"
}
json_v() {
  rm -f "$OUT/$1.v"
  (cd "$OUT" && "$ZEBRA" --target v "$1.zbr" > "$OUT/$1_emit.txt" 2>&1)
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/$1.v" > "$OUT/$1_v_out.txt" 2> "$OUT/$1_v_err.txt"); echo $? > "$OUT/$1_v_rc.txt"
}
cp "$WT/test/bug722_json_nest_test.zbr" "$OUT/json_nest.zbr"
cp "$WT/test/bug722_json_too_deep_test.zbr" "$OUT/json_deep.zbr"
cp "$WT/test/bug722_json_wrong_kind_test.zbr" "$OUT/json_kind.zbr"
cp "$WT/test/bug722_json_wrong_kind2_test.zbr" "$OUT/json_kind2.zbr"
cp "$WT/test/bug751_json_handle_test.zbr" "$OUT/json_handle.zbr"
cp "$WT/test/bug751_json_handle_depth_test.zbr" "$OUT/json_hdepth.zbr"
cp "$WT/test/bug751_json_detached_depth_test.zbr" "$OUT/json_detached.zbr"
# json_edges: what Json.parse accepts, what a number is, and what stringify writes, alike on
# both routes line for line. Until 2026-11-16 this route read through x.json2, which made every
# number an f64 -- an integer past 2^53 came back changed (9223372036854775807 read
# 9223372036854776000 and was no int at all), a float was written with an exponent (1e+21,
# 1e-7) where the Zig route writes plain digits, a number too big for either type was lost
# (1e400 was nil), and a DUPLICATE KEY was accepted, the last one kept, where the Zig route
# answers nil. The runtime parses for itself now, by std.json's rules (BUG-756). The program is
# test/json_edges_test.zbr, which the Zig route's suite holds to a golden file: one source for
# both parsers.
cp "$WT/test/json_edges_test.zbr" "$OUT/json_edges.zbr"
for p in json_nest json_deep json_kind json_kind2 json_edges json_handle json_hdepth json_detached; do json_both $p; done
# the nest fixture again under the region check mode: a string a tree kept but did not copy is
# POISONED at its block's end there ("<freed at ..."), where the plain run reads it right
# whenever the allocator has not reused the bytes yet -- seen: with the copy taken out the
# plain run said OK and this one said WRONG
(cd "$OUT/scratch" && "$V" -gc none -enable-globals -d zbr_region_check run "$OUT/json_nest.v" > "$OUT/json_nest_chk_out.txt" 2> "$OUT/json_nest_chk_err.txt"); echo $? > "$OUT/json_nest_chk_rc.txt"
json_bad=""
# the nest fixture: alike, and both say OK
if [ "$(cat "$OUT/json_nest_zig_rc.txt")" != 0 ] || ! tail -1 "$OUT/json_nest_zig_out.txt" | grep -qx 'bug722_json_nest: OK'; then json_bad="$json_bad json_nest(NO CONTROL: the Zig run did not end 'bug722_json_nest: OK')"
elif [ "$(cat "$OUT/json_nest_v_rc.txt")" != 0 ]; then json_bad="$json_bad json_nest(v exit $(cat "$OUT/json_nest_v_rc.txt"): $(grep -m1 -E 'error|panic' "$OUT/json_nest_v_err.txt" | cut -c1-120))"
elif ! diff -q "$OUT/json_nest_v_out.txt" "$OUT/json_nest_zig_out.txt" > /dev/null; then json_bad="$json_bad json_nest(differs: $(diff "$OUT/json_nest_v_out.txt" "$OUT/json_nest_zig_out.txt" | head -3 | cut -c1-140 | tr '\n' ' '))"; fi
if [ "$(cat "$OUT/json_nest_chk_rc.txt")" != 0 ] || ! grep -qx 'bug722_json_nest: OK' "$OUT/json_nest_chk_out.txt"; then json_bad="$json_bad json_nest(under -d zbr_region_check: $(grep -m1 -E 'WRONG|error|panic' "$OUT/json_nest_chk_out.txt" "$OUT/json_nest_chk_err.txt" | cut -c1-160))"; fi
if [ "$(cat "$OUT/json_edges_zig_rc.txt")" != 0 ] || [ "$(wc -l < "$OUT/json_edges_zig_out.txt")" -lt 80 ] || ! grep -qxF 'i64-max: 9223372036854775807 [int 9223372036854775807]' "$OUT/json_edges_zig_out.txt" || ! grep -qxF 'dup-key: nil' "$OUT/json_edges_zig_out.txt" || ! grep -qxF 'tiny: 0.0000001 [float 0.0000001]' "$OUT/json_edges_zig_out.txt" || ! grep -qxF 'exp-overflow: 1e400 [float inf]' "$OUT/json_edges_zig_out.txt"; then json_bad="$json_bad json_edges(NO CONTROL: the Zig run did not print the eighty-odd lines, or not the exact i64, the refused duplicate key, the plain-digit float and the kept number text the program is about)"
elif [ "$(cat "$OUT/json_edges_v_rc.txt")" != 0 ]; then json_bad="$json_bad json_edges(v exit $(cat "$OUT/json_edges_v_rc.txt"): $(grep -m1 -E 'error|panic' "$OUT/json_edges_v_err.txt" | cut -c1-140))"
elif ! diff -q "$OUT/json_edges_v_out.txt" "$OUT/json_edges_zig_out.txt" > /dev/null; then json_bad="$json_bad json_edges(differs, V then Zig: $(diff "$OUT/json_edges_v_out.txt" "$OUT/json_edges_zig_out.txt" | head -3 | cut -c1-160 | tr '\n' ' '))"; fi
# the five that must stop: the same message on both routes, the same lines before it
for p in json_deep json_kind json_kind2 json_hdepth json_detached; do
  zmsg=$(grep -m1 -oE 'Json: .*' "$OUT/${p}_zig_err.txt" | tr -d '\r')
  vmsg=$(grep -m1 -oE 'Json: .*' "$OUT/${p}_v_err.txt" | tr -d '\r')
  if [ "$(cat "$OUT/${p}_zig_rc.txt")" = 0 ] || [ -z "$zmsg" ]; then json_bad="$json_bad $p(NO CONTROL: the Zig run did not stop with a Json: message)"
  elif [ "$(cat "$OUT/${p}_v_rc.txt")" = 0 ]; then json_bad="$json_bad $p(the V run was not stopped: $(tail -1 "$OUT/${p}_v_out.txt" | cut -c1-80))"
  elif [ "$zmsg" != "$vmsg" ]; then json_bad="$json_bad $p(the message differs, V then Zig: '$vmsg' / '$zmsg')"
  elif grep -q SURVIVED "$OUT/${p}_v_out.txt" "$OUT/${p}_zig_out.txt"; then json_bad="$json_bad $p(SURVIVED printed)"
  elif ! diff -q "$OUT/${p}_v_out.txt" "$OUT/${p}_zig_out.txt" > /dev/null; then json_bad="$json_bad $p(the lines before the stop differ)"; fi
done
# BUG-751's handle fixture: the Zig run ends OK after its checks and its print, the V run is
# the same text, and the emitted V calls the runtime on the value (no rebind left)
if [ "$(cat "$OUT/json_handle_zig_rc.txt")" != 0 ] || ! tail -1 "$OUT/json_handle_zig_out.txt" | grep -qx 'bug751_json_handle: OK' || [ "$(grep -c ': ok$' "$OUT/json_handle_zig_out.txt")" -lt 20 ] || ! grep -qxF '{"a":"b","n":2}' "$OUT/json_handle_zig_out.txt"; then json_bad="$json_bad json_handle(NO CONTROL: the Zig run did not end 'bug751_json_handle: OK' after twenty checks and a value printed as its JSON text)"
elif [ "$(cat "$OUT/json_handle_v_rc.txt")" != 0 ]; then json_bad="$json_bad json_handle(v exit $(cat "$OUT/json_handle_v_rc.txt"): $(grep -m1 -E 'error|panic' "$OUT/json_handle_v_err.txt" | cut -c1-140))"
elif ! diff -q "$OUT/json_handle_v_out.txt" "$OUT/json_handle_zig_out.txt" > /dev/null; then json_bad="$json_bad json_handle(differs, V then Zig: $(diff "$OUT/json_handle_v_out.txt" "$OUT/json_handle_zig_out.txt" | head -3 | cut -c1-160 | tr '\n' ' '))"
elif grep -qE '^[[:space:]]*[A-Za-z_.0-9]+ = zjson_(put|append)' "$OUT/json_handle.v" || ! grep -q 'zjson_put_str(' "$OUT/json_handle.v"; then json_bad="$json_bad json_handle(the emitted V still rebinds a put, or calls none)"; fi
# the two depth refusals are the DEPTH message (the loop above held them to the same one on
# both routes), and the first starts from the 256-level tree it says it built
for p in json_hdepth json_detached; do
  if ! grep -q 'Json: put/append would nest a value deeper than 256 levels' "$OUT/${p}_zig_err.txt"; then json_bad="$json_bad $p(NO CONTROL: the Zig run was not stopped by the depth message)"; fi
done
if ! grep -qxF 'stored 255 levels under the root: tree is 256' "$OUT/json_hdepth_zig_out.txt"; then json_bad="$json_bad json_hdepth(NO CONTROL: the 256-level tree it starts from was not built)"; fi
json_refused=$(refusal_lines "$OUT"/json_*_emit.txt | wc -l)
if [ -n "$json_bad" ]; then echo "json: FAILED --$json_bad"; fail=1
elif [ "$json_refused" != 0 ]; then echo "json: FAILED -- REFUSED: $(refusal_lines "$OUT"/json_*_emit.txt | head -1 | cut -c1-140)"; fail=1
else echo "json: ok -- parse, numbers and stringify alike on both backends over $(wc -l < "$OUT/json_edges_zig_out.txt") edge lines; BUG-722's nest fixture alike on both backends ($(wc -l < "$OUT/json_nest_zig_out.txt") lines; right under the region check mode too) and its three refusals stopped by the same message on both; BUG-751's handle fixture alike on both ($(grep -c ': ok$' "$OUT/json_handle_zig_out.txt") checks) and its two depth refusals stopped by the same message on both"; fi
echo "── three shapes the engine's ladder met: a capture's name declared again, a class's own pop(), the free-at-sweep queue ──"
rows=$((rows + 1))
# The four engine tests that stood red on this route until 2026-11-16 (tools/v_engine_check.py:
# instance_test and wire_build_test did not build, signal_test and door_block_test failed an
# assert), as one program alike on both routes:
#  1. a lambda's capture is declared in the ENCLOSING V scope and outlives the lambda there, so a
#     later local of that name in the same function was V's "redefinition"; the later local is
#     declared under a name of its own (genLocal), and a second lambda capturing it gets that one.
#  2. a zero-argument pop() was typed as the List's (a result) whatever the receiver, so a class's
#     own `pop(): str` as a statement was emitted with a `!`.
#  3. the free-at-sweep queue was a constant 0 here; the runtime keeps it now (a container once
#     however often queued, emptied by the sweep, nothing freed: V's collector does that).
# The emitted V must show each shape was met (a renamed local, the bare pop statement, the
# queue call), or the program compared nothing.
cat > "$OUT/ladder.zbr" <<'ZBR'
sig VoidCallback()

class Counter
    var n: int = 0
    def bump()
        .n = .n + 1

class Bell
    var handlers: List(VoidCallback)
    cue init()
        .handlers = List(VoidCallback)()
    def connect(h: VoidCallback)
        .handlers.add(h)
    def ring()
        for h in .handlers
            h()

class Sink
    var sent: List(str)
    cue init()
        .sent = List(str)()
    def push(s: str)
        .sent.add(s)
    def pop(): str
        if .sent.count() == 0
            return ""
        var last = .sent.at(.sent.count() - 1)
        var keep = List(str)()
        var i = 0
        while i < .sent.count() - 1
            keep.add(.sent.at(i))
            i = i + 1
        .sent = keep
        return last

def main()
    # 1. a capture's name declared again as a local, later in the same function
    var bell = Bell()
    var counter = Counter()
    bell.connect(def(): void
        capture
            var c: Counter = counter
        c.bump()
    )
    bell.ring()
    var c = "a later local of the capture's name"
    print(c + " / " + counter.n.toString())
    c = c + "!"
    print(c)
    # and a second lambda that captures the later local itself
    bell.connect(def(): void
        capture
            var c: str = c
        print("captured: " + c)
    )
    bell.ring()
    print("bumped ${counter.n}")
    # 2. a class's own pop() as a statement (not a List's, which may fail)
    var s = Sink()
    s.push("one")
    s.push("two")
    s.pop()
    print(s.pop())
    var xs = List(int)()
    xs.add(4)
    xs.add(5)
    var top: int = xs.pop() catch -1
    print("list pop ${top}")
    # 3. the free-at-sweep queue: queued once however often asked, emptied by the sweep
    var pend0: int = zig"@as(i64, @intCast(_zbr_sweep_pending()))"
    var stale = List(int)()
    stale.add(1)
    var other = List(int)()
    zig"_zbr_free_at_sweep(stale)"
    zig"_zbr_free_at_sweep(stale)"
    var pend1: int = zig"@as(i64, @intCast(_zbr_sweep_pending()))"
    zig"_zbr_free_at_sweep(other)"
    var pend2: int = zig"@as(i64, @intCast(_zbr_sweep_pending()))"
    zig"_zbr_sweep()"
    var pend3: int = zig"@as(i64, @intCast(_zbr_sweep_pending()))"
    print("pending ${pend0} ${pend1} ${pend2} ${pend3}")
    print("ladder: OK")
ZBR
(cd "$OUT" && "$ZEBRA" ladder.zbr > "$OUT/ladder_zig_out.txt" 2> "$OUT/ladder_zig_err.txt"); zrc=$?
(cd "$OUT" && "$ZEBRA" --target v ladder.zbr > "$OUT/ladder_emit.txt" 2>&1)
(cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/ladder.v" > "$OUT/ladder_v_out.txt" 2> "$OUT/ladder_v_err.txt"); vrc=$?
if [ "$zrc" != 0 ] || ! tail -1 "$OUT/ladder_zig_out.txt" | grep -qx 'ladder: OK'; then echo "ladder: FAILED -- NO CONTROL: the Zig run exited $zrc and ended '$(tail -1 "$OUT/ladder_zig_out.txt" | cut -c1-80)'"; fail=1
elif ! grep -qxF 'pending 0 1 2 0' "$OUT/ladder_zig_out.txt" || ! grep -qxF 'bumped 2' "$OUT/ladder_zig_out.txt" || ! grep -qxF 'one' "$OUT/ladder_zig_out.txt"; then echo "ladder: FAILED -- NO CONTROL: the Zig run did not print the queue's four counts, the two bumps and the popped text the row is about"; fail=1
elif [ "$(refusal_lines "$OUT/ladder_emit.txt" | wc -l)" != 0 ]; then echo "ladder: FAILED -- REFUSED: $(refusal_lines "$OUT/ladder_emit.txt" | head -1 | cut -c1-140)"; fail=1
elif [ "$vrc" != 0 ]; then echo "ladder: FAILED -- v exit $vrc: $(grep -m2 -E 'error|panic|Unhandled' "$OUT/ladder_v_err.txt" | cut -c1-200 | tr '\n' ' ')"; fail=1
elif ! diff -q "$OUT/ladder_v_out.txt" "$OUT/ladder_zig_out.txt" > /dev/null; then echo "ladder: FAILED -- stdout differs, V then Zig: $(diff "$OUT/ladder_v_out.txt" "$OUT/ladder_zig_out.txt" | head -4 | cut -c1-160 | tr '\n' ' ')"; fail=1
elif ! grep -qE '^[[:space:]]*mut c_r[0-9]+ := ' "$OUT/ladder.v"; then echo "ladder: FAILED -- the emitted V declares no renamed local c_rN: the later local met no capture of its name and the row compared nothing"; fail=1
elif ! grep -qE '^[[:space:]]*s\.pop\(\)$' "$OUT/ladder.v"; then echo "ladder: FAILED -- the emitted V has no bare s.pop() statement (a class's own pop, no result mark)"; fail=1
elif [ "$(grep -c 'zsweep_queue(voidptr(' "$OUT/ladder.v")" -lt 3 ] || ! grep -q 'zsweep_pending()' "$OUT/ladder.v"; then echo "ladder: FAILED -- the emitted V does not queue through the runtime (zsweep_queue at the three queueings, zsweep_pending at the reads)"; fail=1
else echo "ladder: ok -- a capture's name declared again as a local, a class's own pop() as a statement and the free-at-sweep queue's counts are alike on both backends ($(wc -l < "$OUT/ladder_zig_out.txt") lines)"; fi
echo "── a name the V runtime does not define is REFUSED by name, not reported clean (2026-10-30: 152 'clean' census files did not build) ──"
rows=$((rows + 1))
# three shapes: a stdlib namespace the emitter does not map, a ZList method zebra_rt.v
# does not declare, a Zebra method passed through onto a V string; and a control that
# is fully mapped and must stay clean (a refusal there is a false positive)
# (2026-12-22: `xs.any` and `s.tokenize` were this row's unmapped names until the route gained
# both, and no List method the checker accepts is unmapped any more. The string leg is
# `s.format`, which has no mapping. The METHOD net is now attacked directly: the compiler
# copied out of its checkout, as an install is, beside a runtime whose `ZList.count` is
# renamed away -- the mapped control itself must then be refused by that name, and with the
# whole runtime beside the same copy it must emit clean.)
# (2026-12-25: the unmapped namespace was Regex until the route gained it. It is Udp now, and
# moves again the day the route gains Udp.)
printf 'def main()\n    var r = Udp.bind(9)\n    print("x{}".format(1))\n' > "$OUT/rt_names.zbr"
printf 'def main()\n    var xs = [1, 2, 3]\n    print(xs.count().toString() + " " + "banana".count("na").toString())\n' > "$OUT/rt_names_ok.zbr"
(cd "$OUT" && "$ZEBRA" --target v rt_names.zbr > "$OUT/rt_names_emit.txt" 2>&1)
(cd "$OUT" && "$ZEBRA" --target v rt_names_ok.zbr > "$OUT/rt_names_ok_emit.txt" 2>&1)
missing=""
grep -q 'Udp.bind (the V runtime has no Udp' "$OUT/rt_names_emit.txt" || missing="$missing Udp"
grep -q 'string.format (no mapping' "$OUT/rt_names_emit.txt" || missing="$missing str.format"
rm -rf "$OUT/rt_inst"; mkdir -p "$OUT/rt_inst"
cp "$ZEBRA" "$OUT/rt_inst/zebra.exe"; cp "$WT/selfhost/stdlib_preamble.zig" "$OUT/rt_inst/"; cp "$OUT/rt_names_ok.zbr" "$OUT/rt_inst/"
cp "$WT/selfhost/zebra_rt.v" "$OUT/rt_inst/zebra_rt.v"
(cd "$OUT/rt_inst" && ./zebra.exe --target v rt_names_ok.zbr > "$OUT/rt_inst_whole_emit.txt" 2>&1)
grep -q 'nothing refused' "$OUT/rt_inst_whole_emit.txt" || missing="$missing NO-CONTROL(the-copied-compiler-does-not-emit-the-control-with-the-whole-runtime)"
sed 's/^pub fn (zr_l &ZList\[T\]) count() i64 {/pub fn (zr_l \&ZList[T]) count_gone() i64 {/' "$WT/selfhost/zebra_rt.v" > "$OUT/rt_inst/zebra_rt.v"
grep -q 'count_gone' "$OUT/rt_inst/zebra_rt.v" || missing="$missing NO-CONTROL(the-runtime-has-no-ZList.count-to-rename)"
rm -f "$OUT/rt_inst/rt_names_ok.v"
(cd "$OUT/rt_inst" && ./zebra.exe --target v rt_names_ok.zbr > "$OUT/rt_inst_cut_emit.txt" 2>&1)
{ grep -q '`ZList.count` (the emitter writes it; zebra_rt.v declares no such method)' "$OUT/rt_inst_cut_emit.txt" && [ ! -f "$OUT/rt_inst/rt_names_ok.v" ]; } || missing="$missing ZList.count(with-the-method-renamed-away-in-the-runtime)"
if [ -n "$missing" ]; then echo "rt_names: FAILED -- not refused:$missing"; grep -E '^  |^    ' "$OUT/rt_names_emit.txt" | head -5 | cut -c1-160; fail=1
elif ! grep -q 'nothing refused' "$OUT/rt_names_ok_emit.txt"; then echo "rt_names: FAILED -- the mapped control was refused (a false positive):"; refusal_lines "$OUT/rt_names_ok_emit.txt" | head -3 | cut -c1-160; fail=1
else echo "rt_names: ok -- Udp.bind and str.format refused by name, the mapped control clean, and the same control refused as ZList.count once the runtime beside a copied compiler lacks that method"; fi
echo "── free-at-sweep on V (the GameEngine's release paths): the three runtime calls mapped, a list rebuilt mid-walk walked to the end (BUG-681), an unknown zig literal still refused ──"
rows=$((rows + 1))
# The walk reassigns the MODULE list it is walking (release(5) at x == 2): Zig evaluates the
# for header once and sums the old list (45); V's C re-read the global's .items every
# iteration and summed the new one (40) until the header was bound to a temporary.
printf 'var _xs = List(int)()\n\ndef release(k: int)\n    var keep = List(int)()\n    for x in _xs\n        if x != k\n            keep.add(x)\n    var old = _xs\n    zig"_zbr_free_at_sweep(old)"\n    _xs = keep\n\nclass Holder\n    var ys: List(int) = List(int)()\n    def fill()\n        var i = 0\n        while i < 6\n            .ys.add(i)\n            i = i + 1\n    def walk(): int\n        var t = 0\n        for y in .ys\n            if y == 1\n                .ys = List(int)()\n            t = t + y\n        return t\n\ndef main()\n    var i = 0\n    while i < 10\n        _xs.add(i)\n        i = i + 1\n    var s = 0\n    for x in _xs\n        if x == 2\n            release(5)\n        s = s + x\n    zig"_zbr_sweep()"\n    var n: int = zig"@as(i64, @intCast(_zbr_sweep_pending()))"\n    var h = Holder()\n    h.fill()\n    print(s.toString() + " " + _xs.count().toString() + " " + n.toString() + " " + h.walk().toString())\n' > "$OUT/sweep_v.zbr"
printf 'def main()\n    zig"_zbr_not_a_runtime_call()"\n' > "$OUT/sweep_v_bad.zbr"
(cd "$OUT" && "$ZEBRA" sweep_v.zbr > "$OUT/sweep_v_zig_out.txt" 2> "$OUT/sweep_v_zig_err.txt")
(cd "$OUT" && "$ZEBRA" --target v sweep_v.zbr > "$OUT/sweep_v_emit.txt" 2>&1)
(cd "$OUT" && "$ZEBRA" --target v sweep_v_bad.zbr > "$OUT/sweep_v_bad_emit.txt" 2>&1)
(cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/sweep_v.v" > "$OUT/sweep_v_v_out.txt" 2> "$OUT/sweep_v_v_err.txt")   # stdout only: V prints notices on stderr
if ! grep -qx '45 9 0 15' "$OUT/sweep_v_zig_out.txt"; then echo "sweep_v: NO CONTROL -- the Zig run did not print '45 9 0 15': $(head -c 120 "$OUT/sweep_v_zig_out.txt" "$OUT/sweep_v_zig_err.txt" | tr '\n' ' ')"; fail=1
elif [ -n "$(refusal_lines "$OUT/sweep_v_emit.txt")" ]; then echo "sweep_v: FAILED -- the V emit refused something:"; refusal_lines "$OUT/sweep_v_emit.txt" | head -3 | cut -c1-160; fail=1
elif ! diff -q "$OUT/sweep_v_v_out.txt" "$OUT/sweep_v_zig_out.txt" > /dev/null; then echo "sweep_v: DIFFERS (V vs Zig):"; diff "$OUT/sweep_v_v_out.txt" "$OUT/sweep_v_zig_out.txt" | head -4 | cut -c1-160; fail=1
elif ! grep -q 'a zig literal (Zig-backend code; no V for it)' "$OUT/sweep_v_bad_emit.txt"; then echo "sweep_v: FAILED -- an unknown zig literal was not refused (the mapping is too wide)"; fail=1
else echo "sweep_v: ok -- the free-at-sweep calls map, a rebuilt module list and field are walked to the end on both backends ($(cat "$OUT/sweep_v_zig_out.txt")), an unknown zig literal is still refused"; fi
echo "── stdin polled without blocking (the debugger bridge's readStdinAvailable / stdinClosed): the same bytes and the same hang-up on both backends ──"
rows=$((rows + 1))
printf 'def main()\n    var got: str = ""\n    var spins = 0\n    while true\n        var a = sys.readStdinAvailable()\n        if a != ""\n            got = got + a\n        else if sys.stdinClosed()\n            break\n        else\n            spins = spins + 1\n            sys.sleep(5)\n            if spins > 400\n                print("gave up")\n                break\n    print("got [" + got + "] closed " + sys.stdinClosed().toString())\n' > "$OUT/poll_in.zbr"
printf 'hello from a pipe' > "$OUT/poll_input.txt"
# a pipe, not a redirected file: a file handle on stdin reads as closed (PeekNamedPipe fails on it) on both backends, as it does for the bridge
poll_zig() {   # the program's status, not cat's: PIPESTATUS (H10)
  cd "$OUT" && cat "$OUT/poll_input.txt" | "$ZEBRA" poll_in.zbr > "$OUT/poll_zig_out.txt" 2> "$OUT/poll_zig_err.txt"
  return "${PIPESTATUS[1]}"
}
poll_v() {
  cd "$OUT" && cat "$OUT/poll_input.txt" | timeout 30 "$OUT/poll_in.exe" > "$OUT/poll_v_out.txt" 2> "$OUT/poll_v_err.txt"
  return "${PIPESTATUS[1]}"
}
(poll_zig); zrc=$?
(cd "$OUT" && "$ZEBRA" --target v poll_in.zbr > "$OUT/poll_emit.txt" 2>&1)
(cd "$OUT/scratch" && "$V" -gc none -enable-globals -o "$OUT/poll_in.exe" "$OUT/poll_in.v" > "$OUT/poll_build.txt" 2>&1)
if [ ! -f "$OUT/poll_in.exe" ]; then echo "poll_in: FAILED -- the V build:"; grep -E 'error' "$OUT/poll_build.txt" | head -3 | cut -c1-160; fail=1
else
  (poll_v); vrc=$?
  if [ "$zrc" != 0 ] || [ "$vrc" != 0 ]; then echo "poll_in: FAILED (zig exit $zrc, v exit $vrc)"; head -2 "$OUT/poll_v_err.txt" | cut -c1-160; fail=1
  elif ! grep -q 'got \[hello from a pipe\] closed true' "$OUT/poll_zig_out.txt"; then echo "poll_in: NO CONTROL -- the Zig run did not read the pipe: $(cat "$OUT/poll_zig_out.txt")"; fail=1
  elif diff -q "$OUT/poll_v_out.txt" "$OUT/poll_zig_out.txt" > /dev/null; then echo "poll_in: ok -- both say: $(cat "$OUT/poll_zig_out.txt")"
  else echo "poll_in: DIFFERS"; diff "$OUT/poll_v_out.txt" "$OUT/poll_zig_out.txt" | head -4 | cut -c1-160; fail=1; fi
fi
echo "── List.reserve on the V route: every element kind, both collectors, a negative n traps in the Zig route's words ──"
rows=$((rows + 1))
# The V route refused `reserve` until 2026-11-29 (zebra_rt.v declared no such method; Fable
# measured what it cost: under -gc none a list grown by `add` keeps every block it outgrew).
# One program through both backends: reserve on a float list inside a function and alone in
# another, on a call's result, and on int, str, class and struct lists, with n below, at
# and past the count. (The emitter counts reserve as a writer, as it does add and clear, so a
# call's result is bound to a `mut` local first; V took `fresh().reserve(3)` unbound too,
# measured 2026-11-29, so this row cannot tell that entry from its absence.) Its stdout is
# compared whole under both collectors. Run with eight arguments it reserves a NEGATIVE n,
# which must stop both backends with the Zig route's `@intCast` words. The CAPACITY leg reads
# what nothing in Zebra can: a second program's emitted V gets one line printing each list's
# `items.cap`, which must be EXACTLY what was reserved, as the Zig route's
# ensureTotalCapacityPrecise is (V's grow_cap gave 16384 for 10000, 196608 for 160000 -- the
# red, 2026-11-29, Fable). CANNOT SEE: an n past V's 32-bit capacity (refused by name, not
# exercised).
cat > "$OUT/rsv.zbr" <<'ZBR'
class P
    var x: int
    cue init(x: int)
        .x = x

struct Q
    var a: int

def fill(xs: List(float), n: int)
    xs.reserve(n)
    for i in 0 : n
        xs.add(i * 0.5)

def prep(xs: List(int), n: int)
    xs.reserve(n)

def fresh(): List(int)
    return [5]

def main()
    var fs: List(float) = []
    fill(fs, 1000)
    print("floats ${fs.count()} ${fs.at(999)}")
    var ns: List(int) = [1, 2, 3]
    prep(ns, 8)
    fresh().reserve(3)   # no name: V takes a writer on an lvalue only, so the emitter binds one
    ns.reserve(2)
    ns.reserve(0)
    ns.reserve(50)
    ns.add(4)
    print("ints ${ns.count()} " + ns.join(","))
    var ss: List(str) = []
    ss.reserve(10)
    ss.add("a")
    print("strs ${ss.count()} " + ss.join(","))
    var ps: List(P) = []
    ps.reserve(4)
    ps.add(P(7))
    print("objs ${ps.count()} ${ps.at(0).x}")
    var qs: List(Q) = []
    qs.reserve(3)
    qs.add(Q(a: 9))
    print("structs ${qs.count()} ${qs.at(0).a}")
    var neg: int = 0 - sys.args().count() - 1
    if sys.args().count() > 5
        ns.reserve(neg)
    print("rsv: OK")
ZBR
rsv_bad=""
rsv_neg="a b c d e f g h"
(cd "$OUT" && "$ZEBRA" rsv.zbr > "$OUT/rsv_zig_out.txt" 2> "$OUT/rsv_zig_err.txt"); zrc=$?
(cd "$OUT" && "$ZEBRA" rsv.zbr -- $rsv_neg > "$OUT/rsv_neg_zig_out.txt" 2> "$OUT/rsv_neg_zig_err.txt"); znrc=$?
rm -f "$OUT/rsv.v"   # this run's emit or none: an earlier run's file would be judged in its place
(cd "$OUT" && "$ZEBRA" --target v rsv.zbr > "$OUT/rsv_emit.txt" 2>&1)
if [ "$zrc" != 0 ] || ! tail -1 "$OUT/rsv_zig_out.txt" | grep -q '^rsv: OK$'; then rsv_bad="$rsv_bad (NO CONTROL: the Zig run exited $zrc: $(tail -c 160 "$OUT/rsv_zig_err.txt" | tr '\n' ' '))"
elif [ "$znrc" = 0 ] || ! grep -qF 'integer does not fit in destination type' "$OUT/rsv_neg_zig_err.txt" || grep -q '^rsv: OK$' "$OUT/rsv_neg_zig_out.txt"; then rsv_bad="$rsv_bad (NO CONTROL: the Zig run with a negative n exited $znrc without its trap: $(tail -c 160 "$OUT/rsv_neg_zig_err.txt" | tr '\n' ' '))"
elif [ ! -f "$OUT/rsv.v" ]; then rsv_bad="$rsv_bad (the emit wrote no rsv.v: $(tail -2 "$OUT/rsv_emit.txt" | cut -c1-140 | tr '\n' ' '))"
elif [ "$(refusal_lines "$OUT/rsv_emit.txt" | wc -l)" != 0 ]; then rsv_bad="$rsv_bad (REFUSED: $(refusal_lines "$OUT/rsv_emit.txt" | head -1 | cut -c1-140))"
elif [ "$(grep -c '\.reserve(' "$OUT/rsv.v")" -lt 10 ]; then rsv_bad="$rsv_bad (the emitted V calls reserve $(grep -c '.reserve(' "$OUT/rsv.v") times, not the program's 10)"
else
  for gc in none boehm; do
    (cd "$OUT/scratch" && "$V" -gc $gc -enable-globals run "$OUT/rsv.v" > "$OUT/rsv_${gc}_v_out.txt" 2> "$OUT/rsv_${gc}_v_err.txt"); vrc=$?
    (cd "$OUT/scratch" && "$V" -gc $gc -enable-globals run "$OUT/rsv.v" $rsv_neg > "$OUT/rsv_neg_${gc}_v_out.txt" 2> "$OUT/rsv_neg_${gc}_v_err.txt"); vnrc=$?
    if [ "$vrc" != 0 ]; then rsv_bad="$rsv_bad $gc(v exit $vrc: $(grep -m2 -E 'error|panic' "$OUT/rsv_${gc}_v_err.txt" | cut -c1-200 | tr '\n' ' '))"
    elif ! diff -q "$OUT/rsv_${gc}_v_out.txt" "$OUT/rsv_zig_out.txt" > /dev/null; then rsv_bad="$rsv_bad $gc(stdout differs, V then Zig: $(diff "$OUT/rsv_${gc}_v_out.txt" "$OUT/rsv_zig_out.txt" | head -4 | cut -c1-160 | tr '\n' ' '))"
    elif [ "$vnrc" = 0 ] || ! grep -qF 'integer does not fit in destination type' "$OUT/rsv_neg_${gc}_v_err.txt"; then rsv_bad="$rsv_bad $gc(a negative n: v exit $vnrc, without the trap: $(grep -m1 -E 'panic|error' "$OUT/rsv_neg_${gc}_v_err.txt" | cut -c1-160))"
    elif ! diff -q "$OUT/rsv_neg_${gc}_v_out.txt" "$OUT/rsv_neg_zig_out.txt" > /dev/null; then rsv_bad="$rsv_bad $gc(a negative n: stdout before the trap differs, V then Zig: $(diff "$OUT/rsv_neg_${gc}_v_out.txt" "$OUT/rsv_neg_zig_out.txt" | head -4 | cut -c1-160 | tr '\n' ' '))"; fi
  done
fi
cat > "$OUT/rsv_cap.zbr" <<'ZBR'
class P
    var x: int
    cue init(x: int)
        .x = x

def main()
    var a: List(float) = []
    a.reserve(10000)
    var b: List(int) = [1, 2, 3]
    b.reserve(160000)
    var c: List(str) = ["x"]
    c.reserve(2)
    var d: List(P) = []
    d.add(P(1))
    d.reserve(7)
    print("b " + b.join(",") + " c " + c.join(",") + " d ${d.at(0).x}")
ZBR
rm -f "$OUT/rsv_cap.v"
(cd "$OUT" && "$ZEBRA" --target v rsv_cap.zbr > "$OUT/rsv_cap_emit.txt" 2>&1)
if [ ! -f "$OUT/rsv_cap.v" ] || [ "$(grep -c "^	println(" "$OUT/rsv_cap.v")" != 1 ]; then rsv_bad="$rsv_bad cap(the emit has no rsv_cap.v or not ONE println in it to append the reading to: $(grep -c "^	println(" "$OUT/rsv_cap.v" 2>/dev/null))"
else
  sed -i 's|^\tprintln(\(.*\)$|\tprintln(\1\n\tprintln("caps ${a.items.cap} ${b.items.cap} ${c.items.cap} ${d.items.cap} lens ${a.items.len} ${b.items.len} ${c.items.len} ${d.items.len}")|' "$OUT/rsv_cap.v"
  for gc in none boehm; do
    (cd "$OUT/scratch" && "$V" -gc $gc -enable-globals run "$OUT/rsv_cap.v" > "$OUT/rsv_cap_${gc}_v_out.txt" 2> "$OUT/rsv_cap_${gc}_v_err.txt"); vrc=$?
    if [ "$vrc" != 0 ]; then rsv_bad="$rsv_bad cap-$gc(v exit $vrc: $(grep -m1 -E 'error|panic' "$OUT/rsv_cap_${gc}_v_err.txt" | cut -c1-160))"
    elif ! grep -qx 'caps 10000 160000 2 7 lens 0 3 1 1' "$OUT/rsv_cap_${gc}_v_out.txt" || ! grep -qx 'b 1,2,3 c x d 1' "$OUT/rsv_cap_${gc}_v_out.txt"; then rsv_bad="$rsv_bad cap-$gc(want 'caps 10000 160000 2 7 lens 0 3 1 1' and the contents kept, got: $(tr '\n' '|' < "$OUT/rsv_cap_${gc}_v_out.txt" | cut -c1-160))"; fi
  done
fi
if [ -n "$rsv_bad" ]; then echo "reserve: FAILED --$rsv_bad"; fail=1
else echo "reserve: ok -- $(wc -l < "$OUT/rsv_zig_out.txt") lines alike under -gc none and -gc boehm, a negative n stops both backends after $(wc -l < "$OUT/rsv_neg_zig_out.txt") with the Zig route's trap, and the capacity is exactly what was reserved on both collectors"; fi
echo "── a list index past either end is refused on the V route, read and written, every element kind, both collectors ──"
rows=$((rows + 1))
# ZList.at / set check the bounds THEMSELVES since 2026-11-29 (Fable, 1b29dd4): one unsigned
# compare, then the element under @[direct_array_access], where V's own checked access had
# reloaded pointer and length and multiplied every time (zebra-sci's loops took 0.33-0.65 of
# their time). A guard written by hand is a guard that can be dropped, so the attacker is run
# here: one past the end and one before the start, read and written, on float, int, str and
# class lists. Each must exit non-zero, print NOTHING (a read past the end under direct access
# prints whatever is there -- the red), and say the operation, the index and the length in V's
# words. The in-range run must match a fresh Zig run, and the Zig route must refuse the same
# six (the control that each really is out of range).
cat > "$OUT/oob.zbr" <<'ZBR'
class P
    var x: int
    cue init(x: int)
        .x = x

def main()
    var mode = "ok"
    var args = sys.args()
    if args.count() > 0
        mode = args.at(args.count() - 1)
    var xs: List(float) = [1.5, 2.5, 3.5]
    var ns: List(int) = [10, 20, 30]
    var ss: List(str) = ["a", "b", "c"]
    var ps: List(P) = [P(7), P(8)]
    var n = xs.count()
    var neg = 0 - 1
    if mode == "ok"
        xs[2] = 9.5
        ns[0] = 11
        ss[1] = "z"
        print("ok ${xs[0]} ${xs[2]} ${ns[0]} ${ns[2]} " + ss[1] + " ${ps[1].x}")
        print("oob: OK")
    else if mode == "rend"
        print("read ${xs[n]}")
    else if mode == "rbeg"
        print("read ${xs[neg]}")
    else if mode == "wend"
        xs[n] = 1.0
        print("wrote")
    else if mode == "wbeg"
        ns[neg] = 1
        print("wrote")
    else if mode == "rstr"
        print("read " + ss[n])
    else if mode == "robj"
        print("read ${ps[2].x}")
    print("SURVIVED " + mode)
ZBR
oob_bad=""
oob_cases="rend:get:3:3 rbeg:get:-1:3 wend:set:3:3 wbeg:set:-1:3 rstr:get:3:3 robj:get:2:2"
rm -f "$OUT/oob.v"
(cd "$OUT" && "$ZEBRA" oob.zbr -- ok > "$OUT/oob_zig_out.txt" 2> "$OUT/oob_zig_err.txt"); zrc=$?   # the mode always named: with no argument sys.args() holds the program path
(cd "$OUT" && "$ZEBRA" --target v oob.zbr > "$OUT/oob_emit.txt" 2>&1)
if [ "$zrc" != 0 ] || ! grep -qx 'oob: OK' "$OUT/oob_zig_out.txt"; then oob_bad="$oob_bad (NO CONTROL: the Zig run exited $zrc)"
elif [ ! -f "$OUT/oob.v" ]; then oob_bad="$oob_bad (the emit wrote no oob.v: $(tail -1 "$OUT/oob_emit.txt" | cut -c1-140))"
elif [ "$(refusal_lines "$OUT/oob_emit.txt" | wc -l)" != 0 ]; then oob_bad="$oob_bad (REFUSED: $(refusal_lines "$OUT/oob_emit.txt" | head -1 | cut -c1-140))"
else
  for c in $oob_cases; do
    m=${c%%:*}
    (cd "$OUT" && "$ZEBRA" oob.zbr -- $m > "$OUT/oob_${m}_zig_out.txt" 2> "$OUT/oob_${m}_zig_err.txt"); r=$?
    if [ "$r" = 0 ] || ! grep -qF 'index out of range' "$OUT/oob_${m}_zig_err.txt"; then oob_bad="$oob_bad zig-$m(NO CONTROL: the Zig route did not refuse it, exit $r)"; fi
  done
  for gc in none boehm; do
    rm -f "$OUT/scratch/oob_$gc.exe"
    (cd "$OUT/scratch" && "$V" -gc $gc -enable-globals -o "oob_$gc.exe" "$OUT/oob.v" > "$OUT/oob_${gc}_build.txt" 2>&1)
    if [ ! -f "$OUT/scratch/oob_$gc.exe" ]; then oob_bad="$oob_bad $gc(no build: $(grep -m1 error "$OUT/oob_${gc}_build.txt" | cut -c1-160))"; continue; fi
    "$OUT/scratch/oob_$gc.exe" ok > "$OUT/oob_ok_${gc}_v_out.txt" 2> "$OUT/oob_ok_${gc}_v_err.txt"; vrc=$?
    if [ "$vrc" != 0 ] || ! diff -q "$OUT/oob_ok_${gc}_v_out.txt" "$OUT/oob_zig_out.txt" > /dev/null; then oob_bad="$oob_bad $gc-ok(exit $vrc, or stdout differs from Zig: $(diff "$OUT/oob_ok_${gc}_v_out.txt" "$OUT/oob_zig_out.txt" | head -3 | cut -c1-120 | tr '\n' ' '))"; fi
    for c in $oob_cases; do
      m=${c%%:*}; rest=${c#*:}; op=${rest%%:*}; rest=${rest#*:}; ix=${rest%%:*}; ln=${rest#*:}
      "$OUT/scratch/oob_$gc.exe" $m > "$OUT/oob_${m}_${gc}_v_out.txt" 2> "$OUT/oob_${m}_${gc}_v_err.txt"; vrc=$?
      if [ "$vrc" = 0 ] || [ -s "$OUT/oob_${m}_${gc}_v_out.txt" ]; then oob_bad="$oob_bad $gc-$m(GOT THROUGH: exit $vrc, stdout $(tr '\n' '|' < "$OUT/oob_${m}_${gc}_v_out.txt" | cut -c1-80))"
      else
        # the language's words, which are the Zig route's (#128's index row): both are read, and each must be the words written here
        oob_vmsg=$(grep -o 'V panic: .*' "$OUT/oob_${m}_${gc}_v_err.txt" | head -1 | sed 's/^V panic: //' | tr -d '\r')
        oob_zmsg=$(grep -o 'panic: .*' "$OUT/oob_${m}_zig_err.txt" | head -1 | sed 's/^panic: //' | tr -d '\r')
        if [ "$oob_zmsg" != "index out of range: $ix (length $ln)" ]; then oob_bad="$oob_bad zig-$m(NO CONTROL: the Zig route's words are [$oob_zmsg], not 'index out of range: $ix (length $ln)')"
        elif [ "$oob_vmsg" != "$oob_zmsg" ]; then oob_bad="$oob_bad $gc-$m(refused, but not in the Zig route's words: V [$(printf '%s' "$oob_vmsg" | cut -c1-120)], Zig [$oob_zmsg])"; fi
      fi
    done
  done
fi
if [ -n "$oob_bad" ]; then echo "index-bounds: FAILED --$oob_bad"; fail=1
else echo "index-bounds: ok -- 6 out-of-range reads and writes (float, int, str, class) refused in the Zig route's words (index out of range: I (length N)) under -gc none and -gc boehm with nothing printed, and the in-range run identical to Zig"; fi
echo "── GH-219: a line printed before a stack overflow is in stdout when stdout is a file (on Windows V 0.5.3 left stdout block buffered) ──"
rows=$((rows + 1))
# The attacker is the end that flushes nothing: V's stack-overflow handler ends the process with
# TerminateProcess on Windows. Controls: the program must END ABNORMALLY (a non-zero exit, and the
# line after the recursion never printed), or the row says NO CONTROL. On Windows the row also asks
# the V in use for its own _IONBF: 4 means V unbuffers stdout by itself and the runtime's call only
# repeats it; anything else means the runtime's call is what does it.
cp "$WT/tools/fixtures/gh219_print_before_overflow_probe.zbr" "$OUT/g219.zbr"
rm -f "$OUT/g219.v" "$OUT/scratch/g219.exe"
(cd "$OUT" && "$ZEBRA" --target v g219.zbr > "$OUT/g219_emit.txt" 2>&1)
g219_bad=""; g219_v=""
if [ ! -f "$OUT/g219.v" ]; then g219_bad=" (nothing emitted: $(refusal_lines "$OUT/g219_emit.txt" | head -1 | cut -c1-120))"
else
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals -o g219.exe "$OUT/g219.v" > "$OUT/g219_build.txt" 2>&1)
  if [ ! -f "$OUT/scratch/g219.exe" ]; then g219_bad=" (no build: $(grep -m1 error "$OUT/g219_build.txt" | cut -c1-160))"
  else
    "$OUT/scratch/g219.exe" > "$OUT/g219_v_out.txt" 2> "$OUT/g219_v_err.txt"; vrc=$?
    if [ "$vrc" = 0 ] || grep -q 'not reached' "$OUT/g219_v_out.txt"; then g219_bad=" (NO CONTROL: the program did not end abnormally: exit $vrc, stdout $(tr '\n' '|' < "$OUT/g219_v_out.txt" | cut -c1-80))"
    elif ! grep -qx 'before' <(tr -d '\r' < "$OUT/g219_v_out.txt"); then g219_bad=" (the line printed before the overflow is NOT in stdout: exit $vrc, stdout [$(tr '\n' '|' < "$OUT/g219_v_out.txt" | cut -c1-80)], stderr [$(head -1 "$OUT/g219_v_err.txt" | cut -c1-80)])"; fi
  fi
  case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*)
      printf 'fn main() {\n\tprintln(int(C._IONBF))\n}\n' > "$OUT/scratch/g219_mode.v"
      g219_mode=$(cd "$OUT/scratch" && "$V" -gc none run g219_mode.v 2> "$OUT/g219_mode_err.txt" | tr -d '\r')
      case "$g219_mode" in
        4) g219_v="; this V's own _IONBF is 4, so V unbuffers stdout by itself and the runtime's call repeats it" ;;
        [0-9]*) g219_v="; this V's own _IONBF is $g219_mode where the Microsoft runtime's is 4, so the runtime's call is what unbuffers stdout" ;;
        *) g219_bad="$g219_bad (the V in use did not say its _IONBF: $(head -1 "$OUT/g219_mode_err.txt" | cut -c1-120))" ;;
      esac ;;
    *) g219_v="; not Windows: V's own call holds here, and the runtime makes none" ;;
  esac
fi
if [ -n "$g219_bad" ]; then echo "stdout-kept: FAILED --$g219_bad"; fail=1
else echo "stdout-kept: ok -- the program ended abnormally (exit $vrc) and the line it printed first is in its stdout, a file$g219_v"; fi
echo "── an error nothing catches says the Zig route's words at main's end: Error at <file>:<line of the raise>: <message> (#128's raise row) ──"
rows=$((rows + 1))
# Five ways an error reaches the end of main: raised in main; raised two calls down and passed up
# by `?`; raised with details (which the words do not carry); from a class's static main; raised
# again, reworded, in a def-level catch. Each on both routes: the Zig route must say the words
# written here (else NO CONTROL), and the V route must say the same line, exit alike, print the
# same stdout and say no `V panic`. Until 2026-12-31 the V route said `V panic: <message>`.
mkdir -p "$OUT/ur"
cat > "$OUT/ur/ur_plain.zbr" <<'ZBR'
def main()
    print("before")
    raise "boom"
ZBR
cat > "$OUT/ur/ur_deep.zbr" <<'ZBR'
def load(n: int): int throws
    if n < 0
        raise "negative"
    return n

def twice(n: int): int throws
    return load(n)? * 2

def main()
    print("before")
    print(twice(3)?)
    print(twice(-1)?)
    print("not reached")
ZBR
cat > "$OUT/ur/ur_details.zbr" <<'ZBR'
def load(n: int): int throws
    if n < 0
        raise "negative", n
    return n

def main()
    print("before")
    print(load(-5)?)
    print("not reached")
ZBR
cat > "$OUT/ur/ur_class.zbr" <<'ZBR'
class App
    static def main() throws
        print("before")
        raise "from a class main"
ZBR
cat > "$OUT/ur/ur_rewrap.zbr" <<'ZBR'
def load(n: int): int throws
    if n < 0
        raise "negative"
    return n

def guarded(n: int): int throws
    return load(n)?
catch |e|
    raise "wrapped: " + e.message

def main()
    print("before")
    print(guarded(-1)?)
    print("not reached")
ZBR
ur_want() {
  case "$1" in
    plain)   printf 'Error at ur_plain.zbr:3: boom' ;;
    deep)    printf 'Error at ur_deep.zbr:3: negative' ;;
    details) printf 'Error at ur_details.zbr:3: negative' ;;
    class)   printf 'Error at ur_class.zbr:4: from a class main' ;;
    rewrap)  printf 'Error at ur_rewrap.zbr:9: wrapped: negative' ;;
  esac
}
ur_bad=""; ur_n=0
for t in plain deep details class rewrap; do
  ur_n=$((ur_n + 1))
  (cd "$OUT/ur" && "$ZEBRA" ur_$t.zbr > "$OUT/ur/${t}_zig_out.txt" 2> "$OUT/ur/${t}_zig_err.txt"); zrc=$?
  rm -f "$OUT/ur/ur_$t.v"
  (cd "$OUT/ur" && "$ZEBRA" --target v ur_$t.zbr > "$OUT/ur/${t}_emit.txt" 2>&1)
  zmsg=$(grep -m1 '^Error' <(tr -d '\r' < "$OUT/ur/${t}_zig_err.txt"))
  if [ "$zrc" = 0 ] || [ "$zmsg" != "$(ur_want $t)" ] || grep -q 'not reached' "$OUT/ur/${t}_zig_out.txt" || ! grep -qx 'before' <(tr -d '\r' < "$OUT/ur/${t}_zig_out.txt"); then ur_bad="$ur_bad $t(NO CONTROL: the Zig route exited $zrc saying [$(printf '%s' "$zmsg" | cut -c1-100)], not [$(ur_want $t)])"; continue; fi
  if [ ! -f "$OUT/ur/ur_$t.v" ]; then ur_bad="$ur_bad $t(nothing emitted: $(refusal_lines "$OUT/ur/${t}_emit.txt" | head -1 | cut -c1-90))"; continue; fi
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/ur/ur_$t.v" > "$OUT/ur/${t}_v_out.txt" 2> "$OUT/ur/${t}_v_err.txt"); vrc=$?
  vmsg=$(grep -m1 '^Error' <(tr -d '\r' < "$OUT/ur/${t}_v_err.txt"))
  if [ "$vrc" != "$zrc" ]; then ur_bad="$ur_bad $t(exit $vrc on V, $zrc on Zig)"
  elif grep -q 'V panic' "$OUT/ur/${t}_v_err.txt"; then ur_bad="$ur_bad $t(the V route says a panic: $(grep -m1 'V panic' "$OUT/ur/${t}_v_err.txt" | cut -c1-100))"
  elif [ "$vmsg" != "$zmsg" ]; then ur_bad="$ur_bad $t(V says [$(printf '%s' "$vmsg" | cut -c1-100)], Zig [$zmsg])"
  elif ! diff -q <(tr -d '\r' < "$OUT/ur/${t}_v_out.txt") <(tr -d '\r' < "$OUT/ur/${t}_zig_out.txt") > /dev/null; then ur_bad="$ur_bad $t(stdout differs: $(diff <(tr -d '\r' < "$OUT/ur/${t}_v_out.txt") <(tr -d '\r' < "$OUT/ur/${t}_zig_out.txt") | head -2 | tr '\n' '|' | cut -c1-100))"; fi
done
if [ -n "$ur_bad" ]; then echo "uncaught-raise: FAILED --$ur_bad"; fail=1
else echo "uncaught-raise: ok -- $ur_n programs (raised in main, two calls down through ?, with details, from a class main, reworded in a def-level catch) end with the Zig route's line, Error at <file>:<line of the raise>: <message>, the same exit and stdout, and no V panic"; fi
echo "── a required read of a JsonValue that fails: the Zig route's words, and a read of the wrong kind raises (GH-220; 2026-12-31) ──"
# gh220_json_required_read: 24 reads, each printing e.message from a def-level catch: a key
# an object lacks (its keys listed, the first 8; "the object is empty"), a key on a value
# that is no object, an index past the array and below it, an index on an object, a read by
# the slot's type of the wrong kind in a declared local, an assignment and a return (int /
# float / str / bool / List(JsonValue)), a value converted (`var s: str = elem?`), a long
# string cut at 40 bytes, a number kept as its text, and three reads that succeed (a whole
# float as an int, an int as a float, a list). The V runtime had four short messages of its
# own (`json: no key missing`) and a read of the wrong kind did not raise: an int slot took
# 0 from a string, a str slot "1" from a number, a float slot 1.0 from true.
# The fixture is under tools/fixtures (no smoke registration of its own): it runs from a copy.
cp "$WT/tools/fixtures/gh220_json_required_read_probe.zbr" "$OUT/g220.zbr"
compare gh220_json_required_read "$OUT" g220.zbr "$OUT/control_gh220_json_required_read.txt" "$OUT/g220.v"
echo "── struct S implements I on the V route: a struct meets an interface as a COPY (the Zig route's rule); one taken by reference is refused by name ──"
rows=$((rows + 1))
# The Zig route converts a struct to an interface by COPYING it into a box that copies of the
# interface value share (a8713f8). V converts a struct value by copying too, until the struct
# is passed `mut` to an interface parameter -- which is how the route passes every interface
# argument: V then moves the struct to the heap, and the parameter and every LATER conversion
# alias the caller's variable (the seat's finding, e8e7bad; 3 of the probe's 18 lines wrong,
# silently). The route was refused by name from e8e7bad until it wrote the conversion of a
# fresh copy, `I(S{...(e)})`, at every place a value struct meets an interface (CodeGenV.zbr
# ifaceBox: an argument, a declared local, an assignment, a return, a field default,
# List(I).add / set), so the struct itself is never what is passed.
#   - three programs through both backends, stdout compared whole under -gc none and boehm:
#     the probe (every coercion site), the attacker (a callee or a later step changes the
#     interface's copy at every place a struct LVALUE can meet one, and the line prints the
#     source) and the types attacker (lvalues whose type the emitter must infer). Each emit
#     must refuse nothing and must WRITE the copy (a program that never reached the code under
#     test would pass a comparison).
#   - a struct that implements an interface AND is taken by reference (`^Rect`) is a heap
#     struct on this route and would be shared: refused by name, its methods stubbed, the run
#     stopping with the reason before it prints.
#   - the seat's control: a struct with no `implements` stays clean and matches its Zig run.
# Red-checked 2026-11-29 with the emitter rebuilt to return the text uncopied: the probe
# differed in the seat's 3 lines, the attacker (less its parameter section, which then no
# longer builds) in 15 of 17, under both collectors.
#   - the receiver handed on as an interface (`bump(this)`, `return this`), the fourth program:
#     the Zig route aliased it until 2026-11-29 (the runtime now copies a struct's own `self`),
#     the V route copied; the two agree since.
#   - BUG-839's four forms, the attacker's lines 15 to 19 (added 2026-11-30): `xs[i] = r`,
#     `xs.set(i, r)` and `m[k] = r` into a container of the interface, and a lambda whose
#     parameter is the interface, called with the struct and with a class value. The fourth
#     did not build on this route before (V's "function `lam` parameter 1 is `mut`" under
#     "nothing refused": a call through a lambda local took its arguments as written). The
#     emit must WRITE the copy at both list stores and the `mut` argument at the lambda call.
#     Red-checked with the emitter rebuilt to call a lambda local by position again: the
#     attacker no longer builds.
# CANNOT SEE: a struct whose type the emitter cannot infer at the site (none found: the types
# attacker is the search); a lambda reached some other way than a local declared with it (a
# parameter of a function type goes by its `sig`; a lambda in a field or a container is
# called by position still).
cat > "$OUT/sif_ref.zbr" <<'ZBR'
interface Shape
    def area(): int
    def grow()

struct Rect implements Shape
    var w: int
    var h: int
    def area(): int
        return .w * .h
    def grow()
        .w = .w + 1

def peek(r: ^Rect): int
    return r.w

def main()
    var r = Rect(2, 3)
    var s: Shape = r
    s.grow()
    print("s ${s.area()} r ${r.area()}")
ZBR
cat > "$OUT/sif_off.zbr" <<'ZBR'
struct Rect
    var w: int
    var h: int
    def area(): int
        return .w * .h
    def grow()
        .w = .w + 1

def main()
    var r = Rect(2, 3)
    var c = r
    c.grow()
    print("c ${c.area()} r ${r.area()}")
    print("sif_off: OK")
ZBR
sif_bad=""
sif_why='struct Rect implements an interface and is taken by reference (^Rect), which the V route does not convert yet'
for p in v_struct_implements_probe_test v_struct_implements_test v_struct_implements_types_test v_struct_implements_this_test; do
  ok_line="${p%_test}: OK"   # (a *_test.zbr is emitted as <name>_prog.v: V reads a _test.v as a test file)
  cp "$WT/test/$p.zbr" "$OUT/$p.zbr"; rm -f "$OUT/${p}_prog.v"
  (cd "$OUT" && "$ZEBRA" $p.zbr > "$OUT/${p}_zig_out.txt" 2> "$OUT/${p}_zig_err.txt"); pzrc=$?
  (cd "$OUT" && "$ZEBRA" --target v $p.zbr > "$OUT/${p}_emit.txt" 2>&1)
  if [ "$pzrc" != 0 ] || [ "$(tail -1 "$OUT/${p}_zig_out.txt")" != "$ok_line" ]; then sif_bad="$sif_bad $p(NO CONTROL: the Zig run exited $pzrc without '$ok_line': $(tail -c 160 "$OUT/${p}_zig_err.txt" | tr '\n' ' '))"
  elif [ ! -f "$OUT/${p}_prog.v" ]; then sif_bad="$sif_bad $p(the emit wrote no .v: $(tail -1 "$OUT/${p}_emit.txt" | cut -c1-140))"
  elif [ "$(refusal_lines "$OUT/${p}_emit.txt" | wc -l)" != 0 ]; then sif_bad="$sif_bad $p(REFUSED: $(refusal_lines "$OUT/${p}_emit.txt" | head -1 | cut -c1-140))"
  elif ! grep -qF '(Rect{...(' "$OUT/${p}_prog.v"; then sif_bad="$sif_bad $p(the emitted V writes no copy of the struct at a conversion: the code under test was not reached)"
  else
    for gc in none boehm; do
      (cd "$OUT/scratch" && "$V" -gc $gc -enable-globals run "$OUT/${p}_prog.v" > "$OUT/${p}_${gc}_v_out.txt" 2> "$OUT/${p}_${gc}_v_err.txt"); pvrc=$?
      if [ "$pvrc" != 0 ]; then sif_bad="$sif_bad $p-$gc(v exit $pvrc: $(grep -m1 -E 'error|panic' "$OUT/${p}_${gc}_v_err.txt" | cut -c1-160))"
      elif ! diff -q "$OUT/${p}_${gc}_v_out.txt" "$OUT/${p}_zig_out.txt" > /dev/null; then sif_bad="$sif_bad $p-$gc(stdout differs, V then Zig: $(diff "$OUT/${p}_${gc}_v_out.txt" "$OUT/${p}_zig_out.txt" | head -4 | cut -c1-160 | tr '\n' ' '))"; fi
    done
  fi
done
if [ -f "$OUT/v_struct_implements_test_prog.v" ]; then
  for mk in 'ys.set(0, Shape(Rect{...(r2)}))' 'ys.set(1, Shape(Rect{...(r2)}))' 'lam(mut '; do
    if ! grep -qF "$mk" "$OUT/v_struct_implements_test_prog.v"; then sif_bad="$sif_bad (the attacker's emit does not write '$mk': BUG-839's forms were not reached)"; fi
  done
fi
# (--partial: the refused program's file is RUN below, and since BUG-855 a refused emit writes none unless asked)
for p in sif_ref sif_off; do rm -f "$OUT/$p.v"; (cd "$OUT" && "$ZEBRA" --target v --partial $p.zbr > "$OUT/${p}_emit.txt" 2>&1); done
(cd "$OUT" && "$ZEBRA" sif_off.zbr > "$OUT/sif_off_zig_out.txt" 2> "$OUT/sif_off_zig_err.txt"); zrc=$?
if [ ! -f "$OUT/sif_ref.v" ] || [ ! -f "$OUT/sif_off.v" ]; then sif_bad="$sif_bad (an emit wrote no .v: $(tail -1 "$OUT/sif_ref_emit.txt" "$OUT/sif_off_emit.txt" | tr '\n' ' ' | cut -c1-160))"
elif ! refusal_lines "$OUT/sif_ref_emit.txt" | grep -qF 'struct Rect implements an interface and is taken by reference (^Rect) somewhere (the V route would alias the struct'; then sif_bad="$sif_bad (the emit did not refuse the struct taken by reference by name: $(refusal_lines "$OUT/sif_ref_emit.txt" | head -1 | cut -c1-140))"
elif [ "$(refusal_lines "$OUT/sif_off_emit.txt" | wc -l)" != 0 ]; then sif_bad="$sif_bad (the control was refused: $(refusal_lines "$OUT/sif_off_emit.txt" | head -1 | cut -c1-140))"
elif [ "$zrc" != 0 ] || ! tail -1 "$OUT/sif_off_zig_out.txt" | grep -q '^sif_off: OK$'; then sif_bad="$sif_bad (NO CONTROL: the Zig run of the control exited $zrc)"
else
  for gc in none boehm; do
    (cd "$OUT/scratch" && "$V" -gc $gc -enable-globals run "$OUT/sif_ref.v" > "$OUT/sif_ref_${gc}_v_out.txt" 2> "$OUT/sif_ref_${gc}_v_err.txt"); vrc=$?
    (cd "$OUT/scratch" && "$V" -gc $gc -enable-globals run "$OUT/sif_off.v" > "$OUT/sif_off_${gc}_v_out.txt" 2> "$OUT/sif_off_${gc}_v_err.txt"); vcrc=$?
    if [ "$vrc" = 0 ] || ! grep -qF "$sif_why" "$OUT/sif_ref_${gc}_v_err.txt" || [ -s "$OUT/sif_ref_${gc}_v_out.txt" ]; then sif_bad="$sif_bad $gc(the by-reference run did not stop with the reason before printing: exit $vrc, stdout $(wc -c < "$OUT/sif_ref_${gc}_v_out.txt") bytes, $(grep -m1 -E 'panic|error' "$OUT/sif_ref_${gc}_v_err.txt" | cut -c1-140))"
    elif [ "$vcrc" != 0 ]; then sif_bad="$sif_bad $gc(the control: v exit $vcrc: $(grep -m1 -E 'error|panic' "$OUT/sif_off_${gc}_v_err.txt" | cut -c1-160))"
    elif ! diff -q "$OUT/sif_off_${gc}_v_out.txt" "$OUT/sif_off_zig_out.txt" > /dev/null; then sif_bad="$sif_bad $gc(the control's stdout differs, V then Zig: $(diff "$OUT/sif_off_${gc}_v_out.txt" "$OUT/sif_off_zig_out.txt" | head -4 | cut -c1-160 | tr '\n' ' '))"; fi
  done
fi
if [ -n "$sif_bad" ]; then echo "struct-implements: FAILED --$sif_bad"; fail=1
else echo "struct-implements: ok -- the probe, the attacker, the types attacker and the receiver attacker ($(cat "$OUT/v_struct_implements_probe_test_zig_out.txt" "$OUT/v_struct_implements_test_zig_out.txt" "$OUT/v_struct_implements_types_test_zig_out.txt" "$OUT/v_struct_implements_this_test_zig_out.txt" | wc -l) lines) identical to their fresh Zig runs under -gc none and -gc boehm, each emit writing the copy and refusing nothing, the attacker writing BUG-839's stores and the mut argument at the lambda call; a struct taken by reference refused by name with the run stopping on the reason; a struct with no implements clean"; fi
echo "── a local shared with a lambda, and a bare throwing call under a method-level catch, on the V route (BUG-841, BUG-842) ──"
rows=$((rows + 1))
# BUG-841. Zebra shares a `var` local between its function and every lambda that captures it
# implicitly when something writes it (QUICKSTART §19; the Zig route's heap cell, BUG-569
# step 4). A V closure holds a COPY of what it captures, made where the closure is written:
# `var k = 1` / `var f = def(): int = k` / `k = 5` printed 1 on this route and 5 on that one,
# under "nothing refused" (three of the Zig route's own bug569_shared_* tests printed a stale
# value here; two more did not build: V's "the closure copy of `counter` is immutable").
# Such a local is now a cell on this route too (zebra_rt.v ZCell, `mut k := zcell(..)`, read
# and written as `k.v`, captured `[mut k]`), chosen by the Zig route's own scan
# (CodeGen.boxInfoStmts, shared on purpose) with the decision made at the declaration.
#   - test/boundary/bv_closure_capture_shared.zbr: every WRITE CHANNEL of §19, in both
#     directions (`=`, `+=`, `<<-`, a struct's field and mutating method, a nested lambda, two
#     closures over one variable, a returned closure, a local declared in a loop's body and
#     one declared outside it).
#   - test/bug841_v_shared_capture_test.zbr: what DECIDES a cell (a class instance and a list
#     changed through their reference need none -- the emit must write `mut b := new_box(k)`
#     -- and need one once something rebinds them; a value struct changed through a FIELD's
#     method, which the scan does not see, needs one), and the places a cell's name is
#     written (a narrowed read, a call through a function-typed local, a method's body with
#     `this` read and written through the closure, a body under a method-level catch, a
#     lambda's own parameter of the same name, an explicit capture under another name).
#   - `capture var n = n` of a local another lambda shares: refused by name with the fix (the
#     capture is a snapshot of its own, and this route would hand it the shared cell).
# BUG-842. In a def whose method-level catch handles it a throwing call may stand bare. Only
# the STATEMENT form was written with V's `!`; a `var` initialiser, a receiver, an argument,
# a condition, a hole were V's "should have either an `or {}` block, or `!` at the end" under
# "nothing refused".
#   - test/bug842_v_bare_throwing_call_test.zbr: every position, each def called where the
#     call succeeds and where it raises, beside the forms that open the result themselves
#     (`?`, `catch`, `orelse`, a statement), which must not be marked twice.
# Each program through both backends, stdout compared whole under -gc none and boehm; the
# emit must refuse nothing, and the two fixtures must WRITE what is under test (a `zcell(`;
# `risky(k)!.str()`, the receiver form, which only the bare path writes).
# CANNOT SEE: a local written only inside an escape (`zig"..."`); a destructured name
# (`var (a, b) = ...`) shared with a lambda, which this route does not declare as a cell.
# (A struct PARAMETER changed inside a lambda is no cell and is refused by name: the
# struct-param row's sp_lam leg.)
cat > "$OUT/sc_explicit.zbr" <<'ZBR'
def main()
    var n = sys.args().len
    var bump = def()
        n = n + 1
    var snap = def(): int
        capture
            var n: int = n
        return n
    bump()
    print("explicit ${snap()} ${n}")
ZBR
sc_bad=""
sc_why='`capture var n = n`: an explicit capture of a local another lambda shares'
for sc in "boundary/bv_closure_capture_shared||" "bug841_v_shared_capture_test|bug841_v_shared_capture: OK|zcell(" "bug842_v_bare_throwing_call_test|bug842_v_bare_throwing_call: OK|risky(k)!.str()"; do
  sc_path="${sc%%|*}"; sc_rest="${sc#*|}"; sc_ok="${sc_rest%%|*}"; sc_must="${sc_rest#*|}"
  p=$(basename "$sc_path")
  cp "$WT/test/$sc_path.zbr" "$OUT/$p.zbr"; rm -f "$OUT/$p.v" "$OUT/${p}_prog.v"
  (cd "$OUT" && "$ZEBRA" $p.zbr > "$OUT/${p}_zig_out.txt" 2> "$OUT/${p}_zig_err.txt"); pzrc=$?
  (cd "$OUT" && "$ZEBRA" --target v $p.zbr > "$OUT/${p}_emit.txt" 2>&1)
  pv="$OUT/$p.v"; if [ ! -f "$pv" ]; then pv="$OUT/${p}_prog.v"; fi
  if [ "$pzrc" != 0 ] || [ ! -s "$OUT/${p}_zig_out.txt" ]; then sc_bad="$sc_bad $p(NO CONTROL: the Zig run exited $pzrc: $(tail -c 160 "$OUT/${p}_zig_err.txt" | tr '\n' ' '))"
  elif [ -n "$sc_ok" ] && [ "$(tail -1 "$OUT/${p}_zig_out.txt")" != "$sc_ok" ]; then sc_bad="$sc_bad $p(NO CONTROL: the Zig run did not end with '$sc_ok')"
  elif [ ! -f "$pv" ]; then sc_bad="$sc_bad $p(the emit wrote no .v: $(tail -1 "$OUT/${p}_emit.txt" | cut -c1-140))"
  elif [ "$(refusal_lines "$OUT/${p}_emit.txt" | wc -l)" != 0 ]; then sc_bad="$sc_bad $p(REFUSED: $(refusal_lines "$OUT/${p}_emit.txt" | head -1 | cut -c1-140))"
  elif [ -n "$sc_must" ] && ! grep -qF "$sc_must" "$pv"; then sc_bad="$sc_bad $p(the emitted V writes no '$sc_must': the code under test was not reached)"
  elif [ "$p" = bug841_v_shared_capture_test ] && ! grep -qF 'mut b := new_box(k)' "$pv"; then sc_bad="$sc_bad $p(a class instance nothing rebinds is no longer declared plain, 'mut b := new_box(k)')"
  else
    for gc in none boehm; do
      (cd "$OUT/scratch" && "$V" -gc $gc -enable-globals run "$pv" > "$OUT/${p}_${gc}_v_out.txt" 2> "$OUT/${p}_${gc}_v_err.txt"); pvrc=$?
      if [ "$pvrc" != 0 ]; then sc_bad="$sc_bad $p-$gc(v exit $pvrc: $(grep -m1 -E 'error|panic' "$OUT/${p}_${gc}_v_err.txt" | cut -c1-160))"
      elif ! diff -q "$OUT/${p}_${gc}_v_out.txt" "$OUT/${p}_zig_out.txt" > /dev/null; then sc_bad="$sc_bad $p-$gc(stdout differs, V then Zig: $(diff "$OUT/${p}_${gc}_v_out.txt" "$OUT/${p}_zig_out.txt" | head -4 | cut -c1-160 | tr '\n' ' '))"; fi
    done
  fi
done
q=sc_explicit
# (--partial: the refused program's file is RUN below; BUG-855)
rm -f "$OUT/$q.v"; (cd "$OUT" && "$ZEBRA" --target v --partial $q.zbr > "$OUT/${q}_emit.txt" 2>&1)
if [ ! -f "$OUT/$q.v" ]; then sc_bad="$sc_bad $q(the emit wrote no .v: $(tail -1 "$OUT/${q}_emit.txt" | cut -c1-140))"
elif ! refusal_lines "$OUT/${q}_emit.txt" | grep -qF "$sc_why"; then sc_bad="$sc_bad $q(the emit did not refuse it by name: $(refusal_lines "$OUT/${q}_emit.txt" | head -1 | cut -c1-140)$(grep -m1 'nothing refused' "$OUT/${q}_emit.txt" | cut -c1-60))"
elif ! refusal_lines "$OUT/${q}_emit.txt" | grep -qF 'Capture it under another name: `capture var n2 = n`'; then sc_bad="$sc_bad $q(the refusal does not name the fix)"
else
  for gc in none boehm; do
    (cd "$OUT/scratch" && "$V" -gc $gc -enable-globals run "$OUT/$q.v" > "$OUT/${q}_${gc}_v_out.txt" 2> "$OUT/${q}_${gc}_v_err.txt"); qvrc=$?
    if [ "$qvrc" = 0 ] || ! grep -qF "$sc_why" "$OUT/${q}_${gc}_v_err.txt" || [ -s "$OUT/${q}_${gc}_v_out.txt" ]; then sc_bad="$sc_bad $q-$gc(the run did not stop with the reason before printing: exit $qvrc, stdout $(wc -c < "$OUT/${q}_${gc}_v_out.txt") bytes: $(head -1 "$OUT/${q}_${gc}_v_out.txt" | cut -c1-60) $(grep -m1 -E 'panic|error' "$OUT/${q}_${gc}_v_err.txt" | cut -c1-120))"; fi
  done
fi
if [ -n "$sc_bad" ]; then echo "shared-capture: FAILED --$sc_bad"; fail=1
else echo "shared-capture: ok -- every write channel of a shared local ($(wc -l < "$OUT/bv_closure_capture_shared_zig_out.txt") lines), what decides a cell and where its name is written ($(wc -l < "$OUT/bug841_v_shared_capture_test_zig_out.txt") lines) and a bare throwing call in every position under a method-level catch ($(wc -l < "$OUT/bug842_v_bare_throwing_call_test_zig_out.txt") lines), each identical to its fresh Zig run under -gc none and -gc boehm with nothing refused; an explicit same-name capture of a shared local refused by name with the fix, the run stopping on the reason"; fi
echo "── a method on a struct PARAMETER on the V route (BUG-840): through a by-value copy when the method cannot change the struct, refused by name when it may ──"
rows=$((rows + 1))
# A struct one of whose methods assigns a field has EVERY method `mut self` on this route, and
# V holds a parameter immutable: any method on a parameter of such a struct -- `p.name()`,
# `print(p)`, `p[0]` through a cue -- was V's "`p` is immutable" under "nothing refused"
# (found writing the struct-implements attacker, 2026-11-29). A parameter is a constant on the
# Zig route too, so the call goes through a function that takes the struct by value and calls
# the method on its own copy (CodeGenV.zbr structHelper, `zsm_<struct>_<method>`).
#   - test/bug840_v_struct_param_test.zbr through both backends, stdout compared whole under -gc none
#     and boehm: a def's, a method's, a static's, a constructor's and a lambda's parameter, a
#     parameter a lambda captures, in a loop's condition, an else-if and a short circuit, as
#     text (print, a hole, toString()), under `==` and an index cue, with a reference argument,
#     inside a def with a method-level catch, handed on, copied to a local and changed there
#     (and changed there by a lambda: the fix the refusals name), and the caller's struct
#     printed last; then Vec, whose methods the route's first rule took for changing ones
#     and refused on a parameter (BUG-845's list: a cue that builds a value, a toString
#     through a field's toString, a method that raises, one that assigns a LOCAL, one that
#     calls a read-only sibling), and the text of a struct that is no variable
#     (`print(vecAdd(a, b))`: V's "cannot pass expression as `mut`" until 2026-11-30). The
#     emit must refuse nothing and must WRITE the helper calls (a program that never reached
#     the code under test would pass a comparison).
#   - a method that MAY CHANGE its struct, called on a parameter, and a field of a parameter
#     assigned: since BUG-844 (2026-11-30) the CHECKER refuses both at -c, for both routes, in
#     these words and naming the fix, so `--target v` writes no .v. (Before it, this route
#     refused them in the emit and the Zig route failed inside zig. The emit's may-change test
#     in structHelper stays: it is what stops a helper being written for a changing method.)
#   - what the checker lets by, refused by the EMIT in the checker's words, the run stopping
#     on the reason before it prints: an enclosing def's parameter changed inside a lambda's
#     body, by a field, by a method that assigns and by one that changes its struct only
#     through a sibling (the table's answer: this route's own floor does not see that one)
#     -- the Zig route refuses those in its own emitter, BUG-569; the text of a parameter, and of a call's result, whose toString changes its
#     struct (the Zig route fails inside zig on both: reported to the Zebra seat 2026-11-30).
#     Should the checker come to refuse one of these at -c, its leg accepts that instead
#     (the reason by name, no .v written).
# "May change" is AstWalk.structRecvTable since 2026-11-30 (BUG-845's table, the checker's own
# call), with this route's bodyAssignsField under it. Red-checked with the emitter rebuilt to
# answer "may change" for every method again (the coarse rule's effect): Vec's five lines are
# refused by name; with the table's "+" not read: the sibling leg is not refused; with the
# text helper limited to parameters again: the emit no longer writes
# zsm_vec_str(vec_add(a, b)) (behind that marker, V's "cannot pass expression as `mut`");
# with the field refusal and the no-variable text refusal each turned off: sp_lam's and
# sp_text's legs say which was not refused. (C:/Projects/.zebra-tmp/b841/reds2.py, Fable.)
# Red-checked 2026-11-30 with the emitter rebuilt twice: the helper call turned off (the
# attacker no longer builds: V's own "`p` is immutable") and the may-change test turned off
# (the refused call is written through the helper and the run prints "inside rect 2x3": the
# two grows lost, with nothing said).
# CANNOT SEE: the text of a VARIABLE whose toString changes its struct (a local, a for-in
# variable, an `as` binding): written `x.str()` as before, and it has no control -- the Zig
# route fails inside zig on print or a hole of such a struct, whatever holds it (only an
# explicit `t.toString()` on a `var` builds there; reported 2026-11-30).
# (A `var` local of a struct read inside a lambda is the shared-capture row's: a cell since
# BUG-841/843.)
cat > "$OUT/sp_call.zbr" <<'ZBR'
struct Rect
    var w: int
    var h: int

    def name(): str
        return "rect ${.w}x${.h}"

    def grow()
        .w = .w + 1

def bump(p: Rect): str
    p.grow()
    p.grow()
    return "inside " + p.name()

def main()
    var r = Rect(2, 3)
    print(bump(r))
    print("after " + r.name())
ZBR
cat > "$OUT/sp_field.zbr" <<'ZBR'
struct Rect
    var w: int
    var h: int

    def name(): str
        return "rect ${.w}x${.h}"

def widen(p: Rect): str
    p.w = 9
    return "inside " + p.name()

def main()
    var r = Rect(2, 3)
    print(widen(r))
    print("after " + r.name())
ZBR
cat > "$OUT/sp_lam.zbr" <<'ZBR'
struct Rect
    var w: int
    var h: int

    def name(): str
        return "rect ${.w}x${.h}"

    def grow()
        .w = .w + 1

    def growTwice()
        .grow()
        .grow()

def viaField(p: Rect): str
    var f = def(): int
        p.w = 9
        return p.w
    return "field ${f()} " + p.name()

def viaCall(p: Rect): str
    var f = def(): int
        p.grow()
        return p.w
    return "call ${f()} " + p.name()

def viaSibling(p: Rect): str
    var f = def(): int
        p.growTwice()
        return p.w
    return "sibling ${f()} " + p.name()

def main()
    var r = Rect(2, 3)
    print(viaField(r))
    print(viaCall(r))
    print(viaSibling(r))
    print("after " + r.name())
ZBR
cat > "$OUT/sp_text.zbr" <<'ZBR'
struct Tally
    var n: int

    cue toString(): str
        .n = .n + 1
        return "tally ${.n}"

def show(p: Tally): str
    print(p)
    return "shown"

def mk(): Tally
    return Tally(5)

def main()
    var t = Tally(0)
    print(show(t))
    print(mk())
ZBR
sp_bad=""
sp_call_why='`grow` called on the parameter `p`: a struct parameter is a constant, and Rect.grow may change its struct'
sp_field_why='a field of the parameter `p` assigned (`p.w`): a struct parameter is a constant'
p=bug840_v_struct_param_test
ok_line="${p%_test}: OK"
cp "$WT/test/$p.zbr" "$OUT/$p.zbr"; rm -f "$OUT/${p}_prog.v"
(cd "$OUT" && "$ZEBRA" $p.zbr > "$OUT/${p}_zig_out.txt" 2> "$OUT/${p}_zig_err.txt"); pzrc=$?
(cd "$OUT" && "$ZEBRA" --target v $p.zbr > "$OUT/${p}_emit.txt" 2>&1)
if [ "$pzrc" != 0 ] || [ "$(tail -1 "$OUT/${p}_zig_out.txt")" != "$ok_line" ]; then sp_bad="$sp_bad $p(NO CONTROL: the Zig run exited $pzrc without '$ok_line': $(tail -c 160 "$OUT/${p}_zig_err.txt" | tr '\n' ' '))"
elif [ ! -f "$OUT/${p}_prog.v" ]; then sp_bad="$sp_bad $p(the emit wrote no .v: $(tail -1 "$OUT/${p}_emit.txt" | cut -c1-140))"
elif [ "$(refusal_lines "$OUT/${p}_emit.txt" | wc -l)" != 0 ]; then sp_bad="$sp_bad $p(REFUSED: $(refusal_lines "$OUT/${p}_emit.txt" | head -1 | cut -c1-140))"
elif ! grep -qF 'zsm_rect_name(p)' "$OUT/${p}_prog.v"; then sp_bad="$sp_bad $p(the emitted V writes no by-value call zsm_rect_name(p): the code under test was not reached)"
elif ! grep -qF 'zsm_vec_zbrop_plus_vec(p, q)' "$OUT/${p}_prog.v" || ! grep -qF 'zsm_vec_checked(p, limit)!' "$OUT/${p}_prog.v" || ! grep -qF 'zsm_vec_tag(p)' "$OUT/${p}_prog.v" || ! grep -qF 'zsm_vec_doubled(p)' "$OUT/${p}_prog.v"; then sp_bad="$sp_bad $p(the emitted V writes no by-value call for one of Vec's read-only methods on a parameter -- plus, checked, tag, doubled: the receiver table was not read)"
elif ! grep -qF 'zsm_vec_str(vec_add(a, b))' "$OUT/${p}_prog.v"; then sp_bad="$sp_bad $p(the emitted V does not write the text of a call's result through the by-value helper, zsm_vec_str(vec_add(a, b)))"
else
  for gc in none boehm; do
    (cd "$OUT/scratch" && "$V" -gc $gc -enable-globals run "$OUT/${p}_prog.v" > "$OUT/${p}_${gc}_v_out.txt" 2> "$OUT/${p}_${gc}_v_err.txt"); pvrc=$?
    if [ "$pvrc" != 0 ]; then sp_bad="$sp_bad $p-$gc(v exit $pvrc: $(grep -m1 -E 'error|panic' "$OUT/${p}_${gc}_v_err.txt" | cut -c1-160))"
    elif ! diff -q "$OUT/${p}_${gc}_v_out.txt" "$OUT/${p}_zig_out.txt" > /dev/null; then sp_bad="$sp_bad $p-$gc(stdout differs, V then Zig: $(diff "$OUT/${p}_${gc}_v_out.txt" "$OUT/${p}_zig_out.txt" | head -4 | cut -c1-160 | tr '\n' ' '))"; fi
  done
fi
for q in sp_call sp_field; do
  rm -f "$OUT/$q.v"
  (cd "$OUT" && "$ZEBRA" -c $q.zbr > "$OUT/${q}_c.txt" 2>&1); qcrc=$?
  (cd "$OUT" && "$ZEBRA" --target v $q.zbr > "$OUT/${q}_emit.txt" 2>&1); qvrc=$?
  why="$sp_call_why"; if [ "$q" = sp_field ]; then why="$sp_field_why"; fi
  if [ "$qcrc" = 0 ] || ! grep -F ': error: ' "$OUT/${q}_c.txt" | grep -qF "$why"; then sp_bad="$sp_bad $q(-c did not refuse it by name: exit $qcrc, $(grep -m1 'error' "$OUT/${q}_c.txt" | cut -c1-140))"
  elif ! grep -F ': error: ' "$OUT/${q}_c.txt" | grep -qF 'Copy the parameter to a local first: `var p2 = p`'; then sp_bad="$sp_bad $q(the refusal does not name the fix)"
  elif [ "$qvrc" = 0 ] || [ -f "$OUT/$q.v" ]; then sp_bad="$sp_bad $q(--target v went past the refusal: exit $qvrc, a .v $( [ -f "$OUT/$q.v" ] && echo written || echo 'not written'))"
  elif ! grep -qF "$why" "$OUT/${q}_emit.txt"; then sp_bad="$sp_bad $q(--target v stopped for another reason: $(grep -m1 'error' "$OUT/${q}_emit.txt" | cut -c1-140))"; fi
done
# what the checker lets by: refused by the emit in the checker's words (or by the checker, should it come to)
sp_lam_field_why='a field of the parameter `p` assigned (`p.w`): a struct parameter is a constant. Copy the parameter to a local first: `var p2 = p`'
sp_lam_call_why='`grow` called on the parameter `p`: a struct parameter is a constant, and Rect.grow may change its struct. Copy the parameter to a local first: `var p2 = p`'
sp_lam_sibling_why='`growTwice` called on the parameter `p`: a struct parameter is a constant, and Rect.growTwice may change its struct. Copy the parameter to a local first: `var p2 = p`'
sp_text_param_why='the text of the parameter `p` (print, a `${}` hole or toString()): a struct parameter is a constant, and Tally.toString may change its struct. Copy the parameter to a local first: `var p2 = p`'
sp_text_value_why='Tally.toString may change its struct, and there is no variable for it to change. Bind the value to a local first: `var t = ...`'
for q in sp_lam sp_text; do
  rm -f "$OUT/$q.v"
  (cd "$OUT" && "$ZEBRA" -c $q.zbr > "$OUT/${q}_c.txt" 2>&1); qcrc=$?
  # (--partial: the refused program's file is RUN below; BUG-855. A program -c refuses writes none either way.)
  (cd "$OUT" && "$ZEBRA" --target v --partial $q.zbr > "$OUT/${q}_emit.txt" 2>&1)
  why1="$sp_lam_field_why"; why2="$sp_lam_call_why"; if [ "$q" = sp_text ]; then why1="$sp_text_param_why"; why2="$sp_text_value_why"; fi
  runwhy='a struct parameter is a constant'; if [ "$q" = sp_text ]; then runwhy='Tally.toString may change its struct'; fi
  if [ "$qcrc" != 0 ]; then
    # the checker refuses it now: by name, and nothing written
    if [ -f "$OUT/$q.v" ]; then sp_bad="$sp_bad $q(-c refuses it and --target v wrote a .v all the same)"
    elif ! grep -F ': error: ' "$OUT/${q}_c.txt" | grep -qF 'may change its struct' && ! grep -F ': error: ' "$OUT/${q}_c.txt" | grep -qF 'is a constant'; then sp_bad="$sp_bad $q(-c refuses it for another reason: $(grep -m1 'error' "$OUT/${q}_c.txt" | cut -c1-140))"; fi
  elif [ ! -f "$OUT/$q.v" ]; then sp_bad="$sp_bad $q(the emit wrote no .v: $(tail -1 "$OUT/${q}_emit.txt" | cut -c1-140))"
  elif ! refusal_lines "$OUT/${q}_emit.txt" | grep -qF "$why1"; then sp_bad="$sp_bad $q(the emit did not refuse the first by name: $(refusal_lines "$OUT/${q}_emit.txt" | head -1 | cut -c1-140)$(grep -m1 'nothing refused' "$OUT/${q}_emit.txt" | cut -c1-60))"
  elif ! refusal_lines "$OUT/${q}_emit.txt" | grep -qF "$why2"; then sp_bad="$sp_bad $q(the emit did not refuse the second by name: $(refusal_lines "$OUT/${q}_emit.txt" | sed -n 2p | cut -c1-140))"
  elif [ "$q" = sp_lam ] && ! refusal_lines "$OUT/${q}_emit.txt" | grep -qF "$sp_lam_sibling_why"; then sp_bad="$sp_bad $q(the emit did not refuse the method that changes its struct only through a sibling -- the receiver table's answer, the floor does not see it: $(refusal_lines "$OUT/${q}_emit.txt" | sed -n 3p | cut -c1-140))"
  else
    for gc in none boehm; do
      (cd "$OUT/scratch" && "$V" -gc $gc -enable-globals run "$OUT/$q.v" > "$OUT/${q}_${gc}_v_out.txt" 2> "$OUT/${q}_${gc}_v_err.txt"); qvrc=$?
      if [ "$qvrc" = 0 ] || ! grep -qF "$runwhy" "$OUT/${q}_${gc}_v_err.txt" || [ -s "$OUT/${q}_${gc}_v_out.txt" ]; then sp_bad="$sp_bad $q-$gc(the run did not stop with the reason before printing: exit $qvrc, stdout $(wc -c < "$OUT/${q}_${gc}_v_out.txt") bytes: $(head -1 "$OUT/${q}_${gc}_v_out.txt" | cut -c1-60) $(grep -m1 -E 'panic|error' "$OUT/${q}_${gc}_v_err.txt" | cut -c1-120))"; fi
    done
  fi
done
if [ -n "$sp_bad" ]; then echo "struct-param: FAILED --$sp_bad"; fail=1
else echo "struct-param: ok -- the attacker ($(wc -l < "$OUT/${p}_zig_out.txt") lines) identical to its fresh Zig run under -gc none and -gc boehm, the emit writing the by-value call and refusing nothing; a method that may change its struct called on a parameter, and a field of a parameter assigned, each refused by the checker at -c (BUG-844) by name with the fix, --target v writing no .v; a parameter changed inside a lambda's body (a field, a method) and the text of a parameter and of a call's result whose toString changes its struct, each refused by name with the fix, the run stopping on the reason"; fi
echo "── a refused emit is exit 1, no file, the refusals LAST; --partial keeps the file; --output-dir is where it goes (BUG-855, BUG-857) ──"
# Until BUG-855 a refused emit wrote the partial file, listed its refusals near the top and
# closed with the counts and "run it: v ..." under exit 0: read by its END (a person, `tail -3`,
# a script that asks only whether a .v came out) it was an emit that worked, and the file was
# built into V's error about code this route had refused by name. Judged here as a hurried
# reader judges: the exit code, whether the file is there, and the LAST THREE LINES -- a grep
# of the whole output found the refusal before the fix too. bad.zbr is two things the route
# refuses by design (an extension of an interface -- a mixin until 2026-12-30, when this route
# began to write one; Math.sqrt of a float32, BUG-768) in a program the Zig route runs.
rows=$((rows + 1))
RF="$OUT/refused_emit"; rm -rf "$RF"; mkdir -p "$RF/o1"
printf 'def main()\n    print("ok program")\n' > "$RF/good.zbr"
printf 'interface Named\n    def name(): str\n\nextend Named\n    def loud(): str\n        return this.name() + "!"\n\ndef main()\n    var f: float32 = 2.0\n    var g = Math.sqrt(f)\n    print("bad program ${g > 1.0}")\n' > "$RF/bad.zbr"
rf_bad=""
(cd "$RF" && "$ZEBRA" bad.zbr > bad_zig.txt 2> bad_zig_err.txt)
grep -qxF 'bad program true' "$RF/bad_zig.txt" || rf_bad="$rf_bad NO-CONTROL(the-Zig-route-does-not-run-bad.zbr)"
(cd "$RF" && "$ZEBRA" --target v good.zbr > good_emit.txt 2>&1); grc=$?
{ [ "$grc" = 0 ] && [ -f "$RF/good.v" ] && tail -1 "$RF/good_emit.txt" | grep -q 'run it: v '; } || rf_bad="$rf_bad NO-CONTROL(a-good-emit:exit-$grc)"
(cd "$RF" && "$ZEBRA" --target v bad.zbr > bad_emit.txt 2>&1); brc=$?
[ "$brc" = 1 ] || rf_bad="$rf_bad refused-emit-exit-$brc(want-1)"
[ ! -f "$RF/bad.v" ] || rf_bad="$rf_bad refused-emit-left-bad.v"
tail -3 "$RF/bad_emit.txt" > "$RF/bad_tail3.txt"
tail -1 "$RF/bad_emit.txt" | grep -qF 'refused (2 construct(s), listed above; the first: extend Named' || rf_bad="$rf_bad last-line-is-not-the-verdict"
tail -1 "$RF/bad_emit.txt" | grep -qF 'nothing written' || rf_bad="$rf_bad last-line-does-not-say-nothing-written"
grep -qF '    Math.sqrt on a float32 argument' "$RF/bad_tail3.txt" || rf_bad="$rf_bad the-second-refusal-is-not-in-the-last-three-lines"
grep -q 'run it' "$RF/bad_emit.txt" && rf_bad="$rf_bad a-refused-emit-says-run-it"
[ "$(refusal_lines "$RF/bad_emit.txt" | wc -l)" = 2 ] || rf_bad="$rf_bad refusal_lines-reads-$(refusal_lines "$RF/bad_emit.txt" | wc -l)-of-2"
# a .v an earlier run left under the name is not left to be built
if [ -f "$RF/good.v" ]; then cp "$RF/good.v" "$RF/bad.v"; fi
(cd "$RF" && "$ZEBRA" --target v bad.zbr > bad_stale.txt 2>&1)
[ ! -f "$RF/bad.v" ] || rf_bad="$rf_bad a-stale-bad.v-survives-a-refused-emit"
tail -1 "$RF/bad_stale.txt" | grep -qF 'left by an earlier run, was removed' || rf_bad="$rf_bad the-removal-is-not-said"
# --partial: the file, said, and still exit 1; refused by name off this route
rm -f "$RF/bad.v"
(cd "$RF" && "$ZEBRA" --target v --partial bad.zbr > bad_partial.txt 2>&1); prc=$?
{ [ "$prc" = 1 ] && [ -f "$RF/bad.v" ] && tail -1 "$RF/bad_partial.txt" | grep -qF 'was written PARTIAL because --partial asked'; } || rf_bad="$rf_bad --partial(exit-$prc)"
(cd "$RF" && "$ZEBRA" --partial good.zbr > partial_zig.txt 2>&1); pzrc=$?
{ [ "$pzrc" = 2 ] && grep -qF -- '--partial only applies to --target v' "$RF/partial_zig.txt"; } || rf_bad="$rf_bad --partial-without---target-v(exit-$pzrc)"
# BUG-857: --output-dir is where the file goes (it was accepted and ignored)
rm -f "$RF/good.v" "$RF/bad.v"
(cd "$RF" && "$ZEBRA" --target v --output-dir o1 good.zbr > od1.txt 2>&1); o1rc=$?
{ [ "$o1rc" = 0 ] && [ -f "$RF/o1/good.v" ] && [ ! -f "$RF/good.v" ] && grep -qF 'run o1/good.v' "$RF/od1.txt"; } || rf_bad="$rf_bad --output-dir(exit-$o1rc;in-o1:$([ -f "$RF/o1/good.v" ] && echo yes || echo no);beside-the-source:$([ -f "$RF/good.v" ] && echo yes || echo no))"
(cd "$RF" && "$ZEBRA" --target v --output-dir o2/deep good.zbr > od2.txt 2>&1); o2rc=$?
{ [ "$o2rc" = 0 ] && [ -f "$RF/o2/deep/good.v" ] && grep -qF 'created output directory o2/deep' "$RF/od2.txt"; } || rf_bad="$rf_bad --output-dir-missing(exit-$o2rc)"
(cd "$RF" && "$ZEBRA" --target v --output-dir o1 bad.zbr > od3.txt 2>&1); o3rc=$?
{ [ "$o3rc" = 1 ] && [ ! -f "$RF/o1/bad.v" ] && [ ! -f "$RF/bad.v" ]; } || rf_bad="$rf_bad refused-with---output-dir(exit-$o3rc)"
if [ -n "$rf_bad" ]; then echo "refused-emit: FAILED --$rf_bad"; tail -3 "$RF/bad_emit.txt" | cut -c1-200; fail=1
else echo "refused-emit: ok -- a refused emit exits 1 and writes nothing (a stale .v removed, and said), its last line the verdict with the first refusal in it, its last three lines the refusals, no 'run it'; --partial writes the file, says so, exits 1, and is refused off this route; --output-dir is where the .v goes (made when missing, and said) and a refused emit writes nothing there"; fi
echo "── a class's static var on the V route (BUG-856): one variable of the program, bare inside its class, Class.name anywhere ──"
# The emitter wrote a static var as a FIELD of the struct: `Reg.n` was `reg.n`, a bare `n` in a
# method was `n`, both V's "undefined ident" under "nothing refused" -- every program with a
# static var. test/bug856's fixture reads and writes one bare (a static method, an instance
# method, the constructor, a lambda), as Reg.n (inside, outside, above the class), beside a
# module var of the same name, under a parameter and a local of the name, a list and a str,
# and in a sibling's initializer. Compared with the Zig route under both collectors. A static
# var whose V name is already a module var's is refused by name, never renamed quietly.
compare bug856_v_static_var_test "$WT" test/bug856_v_static_var_test.zbr "$OUT/control_bug856_v_static_var_test.txt" "$WT/test/bug856_v_static_var_test_prog.v"
rows=$((rows + 1))
sv_bad=""
{ grep -qxF 'start 3 8 500 900' "$OUT/control_bug856_v_static_var_test.txt" && grep -qxF 'outside write 50 50 module 900' "$OUT/control_bug856_v_static_var_test.txt" && grep -qxF 'bug856: OK' "$OUT/control_bug856_v_static_var_test.txt"; } || sv_bad="$sv_bad NO-CONTROL(the-Zig-run-did-not-print-the-static-beside-the-module-var)"
if [ -f "$WT/test/bug856_v_static_var_test_prog.v" ]; then
  (cd "$OUT/scratch" && "$V" -gc boehm -enable-globals run "$WT/test/bug856_v_static_var_test_prog.v" > "$OUT/bug856_boehm_v_out.txt" 2> "$OUT/bug856_boehm_v_err.txt")
  diff -q "$OUT/bug856_boehm_v_out.txt" "$OUT/control_bug856_v_static_var_test.txt" > /dev/null || sv_bad="$sv_bad differs-under-boehm"
  grep -qE '^[[:space:]]+reg_n i64$' "$WT/test/bug856_v_static_var_test_prog.v" || sv_bad="$sv_bad no-global-reg_n-declared"
else sv_bad="$sv_bad not-emitted"; fi
printf 'var reg_n: int = 1\n\nclass Reg\n    static var n: int = 3\n\ndef main()\n    print("${reg_n} ${Reg.n}")\n' > "$OUT/sv_clash.zbr"
(cd "$OUT" && "$ZEBRA" sv_clash.zbr > sv_clash_zig_out.txt 2> sv_clash_zig_err.txt)
grep -qxF '1 3' "$OUT/sv_clash_zig_out.txt" || sv_bad="$sv_bad NO-CONTROL(the-Zig-route-does-not-run-the-clash)"
(cd "$OUT" && "$ZEBRA" --target v sv_clash.zbr > sv_clash_emit.txt 2>&1); svrc=$?
{ [ "$svrc" = 1 ] && refusal_lines "$OUT/sv_clash_emit.txt" | grep -qF 'static var Reg.n: its V name `reg_n` is already a module-level var'; } || sv_bad="$sv_bad a-clashing-name-is-not-refused-by-name(exit-$svrc)"
if [ -n "$sv_bad" ]; then echo "static-var: FAILED --$sv_bad"; fail=1
else echo "static-var: ok -- every read and write of a static var ($(wc -l < "$OUT/control_bug856_v_static_var_test.txt") lines) as the Zig route's under both collectors, declared as one global; a static whose V name is a module var's is refused by name"; fi
echo "── Arg.parse() with a real command line on both routes; the one-name args.flag ──"
# `args.flag("--verbose")`, the form QUICKSTART documents, did not build on the V route
# (V's "expected 2 arguments, but got 1": the runtime's flag takes a long and a short name,
# and only the Zig route filled the short one, BUG-392). Beside the fix: no row ran Arg with
# arguments at all, on either route (the corpus's programs are run bare). test/v_arg_test.zbr
# is run bare by `compare`, then built once on each route and run with one command line that
# has a flag by each name, `--dest=a.bin`, an option given twice, a count, a count that is no
# number, three positionals and a flag the known list may or may not hold.
# GH-170 (found writing this row: the driver took `--out=a.bin` for itself after its `--`):
# in a program's own arguments nothing after the first `--` is a flag or an option, every
# argument after it is a positional, and a lone `-` is a positional anywhere. The fix is in
# Arg itself, on both routes (the compiler reads its own flags through it).
# test/gh170_arg_dashdash_test.zbr is compared bare, then run on each route with the three
# command lines tools/selfhost_smoke.sh holds it to; each route must print the wanted line.
compare v_arg_test "$WT" test/v_arg_test.zbr "$OUT/control_v_arg_test.txt" "$WT/test/v_arg_test_prog.v"
compare arg_test "$WT" test/arg_test.zbr "$OUT/control_arg_test.txt" "$WT/test/arg_test_prog.v"
compare bug392_stdlib_str_returns_test "$WT" test/bug392_stdlib_str_returns_test.zbr "$OUT/control_bug392_stdlib_str_returns_test.txt" "$WT/test/bug392_stdlib_str_returns_test_prog.v"
compare gh170_arg_dashdash_test "$WT" test/gh170_arg_dashdash_test.zbr "$OUT/control_gh170_arg_dashdash_test.txt" "$WT/test/gh170_arg_dashdash_test_prog.v"
rows=$((rows + 1))
ag_bad=""
ag_line='in.txt --verbose -q --dest=a.bin --name left --count 12 --bad twelve second -x --name right'
grep -qxF 'flag one name: false false' "$OUT/control_v_arg_test.txt" 2>/dev/null || ag_bad="$ag_bad NO-CONTROL(the-Zig-route-run-bare-does-not-print-the-absent-flags)"
# shellcheck disable=SC2086
(cd "$WT" && "$ZEBRA" test/v_arg_test.zbr -- $ag_line > "$OUT/ag_zig.txt" 2> "$OUT/ag_zig_err.txt"); ag_zrc=$?
for ag_l in 'flag one name: true false' 'flag two names: true false' 'optionInt: 12 7 9' 'positional 0: [in.txt]' 'v_arg_test: OK'; do
  grep -qxF "$ag_l" "$OUT/ag_zig.txt" 2>/dev/null || ag_bad="$ag_bad NO-CONTROL(the-Zig-route-with-the-command-line-does-not-print:$(echo "$ag_l" | tr ' ' '_'))"
done
if [ -f "$WT/test/v_arg_test_prog.v" ]; then
  grep -qF ".flag('--verbose', '')" "$WT/test/v_arg_test_prog.v" || ag_bad="$ag_bad the-one-name-flag-is-not-given-an-empty-short-name"
  # shellcheck disable=SC2086
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$WT/test/v_arg_test_prog.v" $ag_line > "$OUT/ag_v.txt" 2> "$OUT/ag_v_err.txt"); ag_vrc=$?
  [ "$ag_vrc" = 0 ] || ag_bad="$ag_bad the-V-run-with-the-command-line-exits-$ag_vrc"
  diff -q "$OUT/ag_v.txt" "$OUT/ag_zig.txt" > /dev/null || ag_bad="$ag_bad with-the-command-line-the-routes-differ($(diff "$OUT/ag_v.txt" "$OUT/ag_zig.txt" | grep '^[<>]' | head -2 | tr '\n' '|' | cut -c1-110 | tr ' ' '_'))"
else ag_bad="$ag_bad not-emitted"; fi
# GH-170's command lines (the fixture's three and two more: an option whose value would be
# the `--`, and a `--name=value` and a flag AFTER it): a tag, the wanted line, the arguments
# (word-split on purpose)
ag_dd_n=0
if [ -f "$WT/test/gh170_arg_dashdash_test_prog.v" ]; then
  # (an executable, not `v run`: V's own `run` must not get a say in a `--` or a `-v`)
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals -o "$OUT/ag_dd.exe" "$WT/test/gh170_arg_dashdash_test_prog.v" > "$OUT/ag_dd_build.txt" 2>&1) || ag_bad="$ag_bad the-gh170-fixture-does-not-build-under-V"
  while IFS='@' read -r ag_tag ag_want ag_args; do
    [ -n "$ag_tag" ] || continue
    # shellcheck disable=SC2086
    (cd "$WT" && "$ZEBRA" test/gh170_arg_dashdash_test.zbr -- $ag_args > "$OUT/ag_dd_zig_$ag_tag.txt" 2> "$OUT/ag_dd_zig_err_$ag_tag.txt")
    grep -qxF "$ag_want" "$OUT/ag_dd_zig_$ag_tag.txt" 2>/dev/null || ag_bad="$ag_bad NO-CONTROL(the-Zig-route-with-$ag_tag:$(head -1 "$OUT/ag_dd_zig_$ag_tag.txt" 2>/dev/null | cut -c1-90 | tr ' ' '_'))"
    if [ -f "$OUT/ag_dd.exe" ]; then
      # shellcheck disable=SC2086
      (cd "$OUT/scratch" && "$OUT/ag_dd.exe" $ag_args > "$OUT/ag_dd_v_$ag_tag.txt" 2> "$OUT/ag_dd_v_err_$ag_tag.txt")
      grep -qxF "$ag_want" "$OUT/ag_dd_v_$ag_tag.txt" 2>/dev/null || ag_bad="$ag_bad the-V-route-with-$ag_tag-prints:$(head -1 "$OUT/ag_dd_v_$ag_tag.txt" 2>/dev/null | cut -c1-90 | tr ' ' '_')"
    fi
    ag_dd_n=$((ag_dd_n + 1))
  done <<'AG_DD'
dashdash@gh170: v=true c=false out=a.bin target= x=false dd=false pos=-x|-|y|--|z|@-v --out=a.bin -- -x - y -- z
lonedash@gh170: v=false c=false out= target= x=false dd=false pos=-|in.txt|@- in.txt
driverflags@gh170: v=false c=true out= target=v x=false dd=false pos=v|@-c --target v
valueisdashdash@gh170: v=false c=false out= target= x=false dd=false pos=--out|@--target -- --out
afterdd@gh170: v=false c=false out= target= x=false dd=false pos=--out=late|-v|@-- --out=late -v
AG_DD
  [ "$ag_dd_n" = 5 ] || ag_bad="$ag_bad the-gh170-table-ran-$ag_dd_n-of-5"
  rm -f "$OUT/ag_dd.exe"
else ag_bad="$ag_bad the-gh170-fixture-is-not-emitted"; fi
if [ -n "$ag_bad" ]; then echo "arg: FAILED --$ag_bad"; fail=1
else echo "arg: ok -- Arg.parse() answers the same on both routes bare and with a command line ($(wc -l < "$OUT/ag_zig.txt") lines: flags by one name and by two, --name=value, an option given twice, a count and one that is no number, positionals, the first unknown flag); the one-name flag is given an empty short name; GH-170: five command lines with a double dash or a lone dash print the wanted line on each route"; fi
echo "── File.modtime on the V route: milliseconds since the epoch, nil for nothing; the same number as the Zig route's ──"
# `File.modtime(path)` was refused on the V route. It is the runtime's zfile_modtime: `int?`,
# milliseconds since the Unix epoch, nil when there is nothing at the path. V's own os.stat
# answers in whole seconds, so the runtime reads the record itself (GetFileAttributesExW on
# Windows; the nanoseconds beside struct stat's seconds elsewhere), because a program
# compares these numbers and two files written in one second are not written at once.
# test/v_modtime_test.zbr prints yes and no (a file has a time near the clock, a missing
# path and a deleted file have none, eight files 30 ms apart are not all on a whole second,
# a rewrite moves the time forward, a directory has one). Then one file is read by a small
# program on each route: the two numbers must be the same, and their seconds must be what
# `stat` says. The empty path is nil on both routes (GH-171: until 0.9.2 the Zig route on
# Windows answered with the working directory's time, and the line was held on the V route
# alone); the fixture prints it, and the small program asks it of each route again.
compare v_modtime_test "$WT" test/v_modtime_test.zbr "$OUT/control_v_modtime_test.txt" "$WT/test/v_modtime_test_prog.v"
# (test/modtime_optional_test.zbr, the corpus's other user, reads QUICKSTART.md by a path
# relative to the repository root, and this script runs a V program elsewhere: it is not
# compared here. It emits, and run from the root it prints the Zig route's one line.)
rows=$((rows + 1))
mt_bad=""; mt_note=""
for mt_l in 'a file has a time: true' 'within a minute of the clock: true' 'nothing at the path: nil true' 'the empty path: nil true' 'sub-second: true' 'later files are never earlier: true' 'a rewrite moves it forward: true' 'a directory has a time: true' 'deleted: nil true' 'v_modtime_test: OK'; do
  grep -qxF "$mt_l" "$OUT/control_v_modtime_test.txt" 2>/dev/null || mt_bad="$mt_bad NO-CONTROL(the-Zig-route-does-not-print:$(echo "$mt_l" | tr ' ' '_'))"
done
if [ -f "$WT/test/v_modtime_test_prog.v" ]; then
  grep -q 'zfile_modtime(' "$WT/test/v_modtime_test_prog.v" || mt_bad="$mt_bad modtime-is-not-the-runtime's-zfile_modtime"
else mt_bad="$mt_bad not-emitted"; fi
# one file, read on each route: the same number, and its seconds are stat's
rm -f "$OUT/mt_num.v" "$OUT/mt_empty.v" "$OUT/mt_two.v"
printf 'written by the modtime row\n' > "$OUT/mt_probe.txt"
printf 'def main()\n    if File.modtime("mt_probe.txt") as t\n        print("${t}")\n    else\n        print("nil")\n    if File.modtime("") as e\n        print("the empty path: a time")\n    else\n        print("the empty path: nil")\n    var d = File.modtime("mt_probe.txt")! - File.modtime("mt_probe.txt")!\n    print("apart: ${d}")\n' > "$OUT/mt_num.zbr"
(cd "$OUT" && "$ZEBRA" mt_num.zbr > "$OUT/mt_num_zig.txt" 2> "$OUT/mt_num_zig_err.txt")
(cd "$OUT" && "$ZEBRA" --target v mt_num.zbr > "$OUT/mt_num_emit.txt" 2>&1)
[ -f "$OUT/mt_num.v" ] && (cd "$OUT" && "$V" -gc none -enable-globals run "$OUT/mt_num.v" > "$OUT/mt_num_v.txt" 2> "$OUT/mt_num_v_err.txt")
mt_z=$(sed -n 1p "$OUT/mt_num_zig.txt" 2>/dev/null | tr -d '\r'); mt_v=$(sed -n 1p "$OUT/mt_num_v.txt" 2>/dev/null | tr -d '\r')
mt_s=$(stat -c %Y "$OUT/mt_probe.txt" 2>/dev/null)
case "$mt_s" in ''|*[!0-9]*) mt_bad="$mt_bad NO-CONTROL(stat-gave-no-seconds:$mt_s)";; esac
case "$mt_z" in ''|*[!0-9]*) mt_bad="$mt_bad NO-CONTROL(the-Zig-route-read-no-number:$mt_z)";;
  *) [ "$((mt_z / 1000))" = "$mt_s" ] || mt_bad="$mt_bad NO-CONTROL(the-Zig-route's-$mt_z-is-not-stat's-second-$mt_s)";; esac
case "$mt_v" in ''|*[!0-9]*) mt_bad="$mt_bad the-V-route-read-no-number:$mt_v";;
  *) [ "$mt_v" = "$mt_z" ] || mt_bad="$mt_bad the-routes-read-different-times($mt_v-against-$mt_z)";; esac
# the emitter knows the call's type (`?i64`): arithmetic on an unwrapped time is overflow-checked
# like any int's, which the emit's own tally says (without the type it counts one unknown operand)
grep -qF '  0 integer operation(s) on an operand of unknown type' "$OUT/mt_num_emit.txt" 2>/dev/null || mt_bad="$mt_bad the-emitter-does-not-know-modtime's-type($(grep -m1 'integer operation' "$OUT/mt_num_emit.txt" 2>/dev/null | cut -c1-60 | tr ' ' '_'))"
[ "$(sed -n 3p "$OUT/mt_num_v.txt" 2>/dev/null | tr -d '\r')" = 'apart: 0' ] || mt_bad="$mt_bad one-file's-time-less-itself-is-not-0-on-the-V-route"
# the empty path: nil on both routes (GH-171)
mt_ve=$(sed -n 2p "$OUT/mt_num_v.txt" 2>/dev/null | tr -d '\r'); mt_ze=$(sed -n 2p "$OUT/mt_num_zig.txt" 2>/dev/null | tr -d '\r')
[ "$mt_ve" = 'the empty path: nil' ] || mt_bad="$mt_bad on-the-V-route-the-empty-path-reads:$(echo "$mt_ve" | tr ' ' '_')"
[ "$mt_ze" = 'the empty path: nil' ] || mt_bad="$mt_bad NO-CONTROL(on-the-Zig-route-the-empty-path-reads:$(echo "$mt_ze" | tr ' ' '_'))"
# a call the runtime does not spell is refused, nothing written
printf 'def main()\n    var t = File.modtime("a.txt", 1)\n    print("x")\n' > "$OUT/mt_two.zbr"
(cd "$OUT" && "$ZEBRA" --target v mt_two.zbr > "$OUT/mt_two_emit.txt" 2>&1); mt_rc=$?
if [ "$mt_rc" = 0 ] || [ -f "$OUT/mt_two.v" ]; then mt_bad="$mt_bad a-two-argument-modtime-was-emitted(exit-$mt_rc)"; fi
if [ -n "$mt_bad" ]; then echo "modtime: FAILED --$mt_bad"; fail=1
else echo "modtime: ok -- File.modtime answers as the Zig route does ($(wc -l < "$OUT/control_v_modtime_test.txt") lines: a time near the clock, nil for a missing and a deleted file, sub-second, forward on a rewrite, a directory, nil for the empty path), one file reads as the same number on both routes ($mt_v, whose seconds are stat's), a two-argument call is refused$mt_note"; fi
echo "── the empty path names nothing on the V route: the queries and the five deletes (GH-171; 2026-12-26) ──"
# tools/empty_path_check.sh --v: the probe built on the V route and started once a mode in a
# fresh scratch directory holding a sentinel (a fixture cannot hold this: one that failed
# would delete the directory it ran in). Its control (Dir.deleteAll("sub") removes sub/ and
# nothing else) must pass or it refuses; then the queries of "" answer false / -1 / nil and
# the five deletes of "" touch nothing, the two try forms answering true. The runtime says so
# at each call (zebra_rt.v, "GH-171"). NOT a red on Windows: with the guards taken out the
# six legs still pass here, since GetFileAttributesW refuses "" -- the guards are the rule
# written down, where before it was what one system happened to answer.
rows=$((rows + 1))
ep_out=$(V="$V" ZEBRA="$ZEBRA" bash "$WT/tools/empty_path_check.sh" --v 2>&1); ep_rc=$?
ep_last=$(tail -1 <<<"$ep_out" | tr -d '\r')
if [ "$ep_rc" = 0 ] && [ "$ep_last" = 'empty-path: 6/6 (v route)' ] && grep -q '^control: ok' <<<"$ep_out"; then
  echo "empty path: ok -- $ep_last; its control removed sub/ and nothing else"
else echo "empty path: FAILED -- tools/empty_path_check.sh --v exited $ep_rc: $(tail -3 <<<"$ep_out" | tr '\n' ' ' | cut -c1-300)"; fail=1; fi
echo "── a listing that cannot be made stops the program: the call, the path, the reason (GH-172; 2026-12-26) ──"
# Dir.list and File.listDir of a directory that is not there returned an EMPTY LIST on the V
# route (`os.ls(p) or { []string{} }`), and Dir.walk (os.walk_ext) returned nothing for a
# missing root and skipped a directory it could not list: each reads as "nothing is in
# there". They stop the program now, in the Zig route's words. test/gh172_list_missing_dir_test.zbr
# is run in its six modes on each route from the repository root (its `ok` mode lists test/):
# `ok` prints the same line on both; the four missing-directory modes stop on both with the
# SAME line after `panic: `; the `file` mode (a path that is a file) stops on both naming the
# call and the path, and the two reasons are shown, not required to be the same words.
rows=$((rows + 1))
g2_bad=""; g2_n=0; g2_file=""
g2_fx="test/gh172_list_missing_dir_test.zbr"
g2_v="$WT/test/gh172_list_missing_dir_test_prog.v"
rm -f "$g2_v" "$OUT/gh172_prog.exe" "$OUT/gh172_prog"
(cd "$WT" && "$ZEBRA" --target v "$g2_fx" > "$OUT/gh172_emit.txt" 2>&1)
if [ ! -f "$g2_v" ]; then g2_bad=" not-emitted($(grep -m1 -i error "$OUT/gh172_emit.txt" | cut -c1-120 | tr ' ' '_'))"
elif ! "$V" -gc none -enable-globals -o "$OUT/gh172_prog" "$g2_v" > "$OUT/gh172_build.txt" 2>&1; then g2_bad=" V-did-not-build-it($(grep -m1 -i error "$OUT/gh172_build.txt" | cut -c1-120 | tr ' ' '_'))"
else
  g2_exe="$OUT/gh172_prog.exe"; [ -x "$g2_exe" ] || g2_exe="$OUT/gh172_prog"
  for g2_m in ok list listdir walk empty file; do
    g2_n=$((g2_n + 1))
    case $g2_m in
      ok)      g2_want="gh172 ok: true" ;;
      list)    g2_want="Dir.list failed on 'gh172_no_such_dir': there is no such directory" ;;
      listdir) g2_want="File.listDir failed on 'gh172_no_such_dir': there is no such directory" ;;
      walk)    g2_want="Dir.walk failed on 'gh172_no_such_dir': there is no such directory" ;;
      empty)   g2_want="Dir.list failed on '': there is no such directory" ;;
      file)    g2_want="Dir.list failed on '$g2_fx': " ;;
    esac
    # the Zig route's driver says what it compiles on stderr: the program's own line is stdout's
    (cd "$WT" && "$ZEBRA" "$g2_fx" -- $g2_m > "$OUT/gh172_${g2_m}_zig.txt" 2> "$OUT/gh172_${g2_m}_zig_err.txt"); g2_zrc=$?
    (cd "$WT" && "$g2_exe" $g2_m > "$OUT/gh172_${g2_m}_v.txt" 2>&1); g2_vrc=$?
    if [ $g2_m = ok ]; then
      g2_z=$(tr -d '\r' < "$OUT/gh172_ok_zig.txt"); g2_w=$(tr -d '\r' < "$OUT/gh172_ok_v.txt")
      if [ "$g2_zrc" != 0 ] || [ "$g2_z" != "$g2_want" ]; then g2_bad="$g2_bad ok(NO-CONTROL:the-Zig-route-exited-$g2_zrc-and-printed:$(head -1 <<<"$g2_z" | cut -c1-100 | tr ' ' '_'))"
      elif [ "$g2_vrc" != 0 ] || [ "$g2_w" != "$g2_want" ]; then g2_bad="$g2_bad ok(the-V-route-exited-$g2_vrc-and-printed:$(head -1 <<<"$g2_w" | cut -c1-100 | tr ' ' '_'))"; fi
      continue
    fi
    # the line that says why each stopped, from `panic: ` on
    g2_z=$(grep -h -m1 -F "failed on" "$OUT/gh172_${g2_m}_zig_err.txt" "$OUT/gh172_${g2_m}_zig.txt" | head -1 | tr -d '\r'); g2_z=${g2_z##*panic: }
    g2_w=$(grep -m1 -F "failed on" "$OUT/gh172_${g2_m}_v.txt" | tr -d '\r'); g2_w=${g2_w##*panic: }
    if [ "$g2_zrc" = 0 ] || grep -q "gh172 got" "$OUT/gh172_${g2_m}_zig.txt"; then g2_bad="$g2_bad $g2_m(NO-CONTROL:the-Zig-route-went-on,exit-$g2_zrc)"
    elif [ "$g2_vrc" = 0 ] || grep -q "gh172 got" "$OUT/gh172_${g2_m}_v.txt"; then g2_bad="$g2_bad $g2_m(the-V-program-went-on-with-a-list,exit-$g2_vrc:$(head -1 "$OUT/gh172_${g2_m}_v.txt" | tr -d '\r' | cut -c1-60 | tr ' ' '_'))"
    elif [ $g2_m = file ]; then
      case "$g2_z" in "$g2_want"?*) ;; *) g2_bad="$g2_bad file(NO-CONTROL:the-Zig-route-says:$(cut -c1-120 <<<"$g2_z" | tr ' ' '_'))" ;; esac
      case "$g2_w" in "$g2_want"?*) ;; *) g2_bad="$g2_bad file(the-V-route-says:$(cut -c1-120 <<<"$g2_w" | tr ' ' '_'))" ;; esac
      g2_file="a path that is a file: '${g2_z#"$g2_want"}' on the Zig route, '${g2_w#"$g2_want"}' on the V route"
    elif [ "$g2_z" != "$g2_want" ]; then g2_bad="$g2_bad $g2_m(NO-CONTROL:the-Zig-route-says:$(cut -c1-120 <<<"$g2_z" | tr ' ' '_'))"
    elif [ "$g2_w" != "$g2_want" ]; then g2_bad="$g2_bad $g2_m(the-V-route-says:$(cut -c1-120 <<<"$g2_w" | tr ' ' '_'))"; fi
  done
fi
if [ -n "$g2_bad" ]; then echo "listings: FAILED -- a listing that cannot be made must stop the program on both routes in the same words:$g2_bad"; fail=1
else echo "listings: ok -- $g2_n modes on each route: one listing made, four of a directory that is not there (Dir.list, File.listDir, Dir.walk, the empty path) stopping with the same line; $g2_file"; fi
echo "── a char's ASCII methods ask the code point; a char in a tuple prints as the char (GH-148, GH-144; 2026-12-26) ──"
# Both were the Zig route's defects (a char cut to its low byte before isAlpha and its kin; a
# char literal in a tuple shown as its number). The V route had neither; these two rows hold
# it to the Zig route's fixed answers, line for line.
for t in gh148_char_ascii_codepoint_test gh144_char_in_tuple_test; do
  compare "$t" "$WT" "test/$t.zbr" "$OUT/control_$t.txt" "$WT/test/${t}_prog.v"
done
echo "── DateTime.inZone and inCalendar on the V route: the Zig route's zone names, the tz database's offsets (GH-174; 2026-12-26) ──"
# The V route refused both by name until now. inZone answers for the names of the Zig route's
# table (`_tz_table`: a name one route knows the other knows) with the offset V's zone
# database gives; inCalendar is the Gregorian view, as the Zig route's is. Where the database
# is read from is V's order -- ZONEINFO, the system's zone files (off Windows), the
# zoneinfo.zip of the V that built the program, the copy compiled in -- so every row here
# sets ZONEINFO to THIS V's zip: the rows' answers are the build's, not the machine's.
zn_zip="$(dirname "$V")/vlib/time/tzdata/zoneinfo.zip"
export ZONEINFO="$zn_zip"
# The fixtures the Zig route already had, line for line (gh173_zone_offsets_now_test is the
# nine zones the table had wrong for today, its expected values the database's).
for t in datetime_inzone_test bug711_inzone_nil_test gh107_inzone_instant_test gh107_datetime_containers_test datetime_test bug721_runtime_fields_test gh173_zone_offsets_now_test; do
  compare "$t" "$WT" "test/$t.zbr" "$OUT/control_$t.txt" "$WT/test/${t}_prog.v"
done
# One row for what no fixture's lines can say:
#  (1) the V runtime's list of names IS the Zig table's, in its order;
#  (2) the zones section and `import time.tzdata as _` are in a program that calls inZone and
#      in no other (datetime_test calls inCalendar and no zone);
#  (3) the whole range: tools/tz_sweep.v (V's own time module, not the emitted runtime) reads
#      the table's names and finds every change of offset from 1970 through 2037 in this V's
#      zip, proving first that it sees New York's two changes in 2000 and none for Phoenix.
#      tools/fixtures/tz_diff.zbr then asks each route for the offset at every probe (the
#      second before and the first second of each change, and two days of every year). The
#      V route must agree on ALL of them. The Zig route's table is a model of today's rules
#      (GH-173): it must agree on every probe dated 2023 or later, and the count of earlier
#      ones it differs on must not grow past zn_bound (it falls by itself as the table is
#      extended back: lower the number then).
rows=$((rows + 1))
zn_bound=3524
zn_t=$'\t'
zn_bad=""; zn_total=0; zn_k="?"
zn_z=$(sed -n '/^pub const _tz_table/,/^};/p' "$WT/selfhost/stdlib_preamble.zig" | grep -o '\.name = "[^"]*"' | cut -d'"' -f2)
zn_v=$(sed -n '/^const zr_zone_names = \[/,/^\]/p' "$WT/selfhost/zebra_rt.v" | grep -o "'[^']*'" | tr -d "'")
zn_n=$(printf '%s\n' "$zn_z" | grep -c .)
if [ "$zn_n" = 0 ]; then zn_bad="$zn_bad NO-CONTROL(no-name-was-read-from-_tz_table)"
elif [ "$zn_z" != "$zn_v" ]; then zn_bad="$zn_bad names($(diff <(printf '%s\n' "$zn_z") <(printf '%s\n' "$zn_v") | grep -c '^[<>]')-lines-differ-between-_tz_table-and-zr_zone_names)"; fi
if ! grep -q '^import time\.tzdata as _$' "$WT/test/datetime_inzone_test_prog.v" 2>/dev/null; then zn_bad="$zn_bad no-tzdata-import-in-a-program-that-calls-inZone"; fi
if [ ! -f "$WT/test/datetime_test_prog.v" ]; then zn_bad="$zn_bad NO-CONTROL(datetime_test-was-not-emitted)"
elif grep -q 'time\.tzdata\|zr_zone_names' "$WT/test/datetime_test_prog.v"; then zn_bad="$zn_bad the-zones-section-is-in-a-program-that-asks-for-no-zone"; fi
rm -rf "$OUT/tz"; mkdir -p "$OUT/tz"
zn_probes="$OUT/tz/probes.tsv"
if [ ! -f "$zn_zip" ]; then zn_bad="$zn_bad NO-CONTROL(no-zoneinfo.zip-beside-this-V:$zn_zip)"
elif ! "$V" -o "$OUT/tz/tz_sweep" "$WT/tools/tz_sweep.v" > "$OUT/tz/sweep_build.txt" 2>&1; then zn_bad="$zn_bad NO-CONTROL(tools/tz_sweep.v-did-not-build:$(grep -m1 -i error "$OUT/tz/sweep_build.txt" | cut -c1-100 | tr ' ' '_'))"
else
  zn_exe="$OUT/tz/tz_sweep.exe"; [ -x "$zn_exe" ] || zn_exe="$OUT/tz/tz_sweep"
  "$zn_exe" "$WT/selfhost/stdlib_preamble.zig" "$OUT/tz" > "$OUT/tz/sweep.txt" 2>&1; zn_rc=$?
  if [ $zn_rc != 0 ] || ! grep -q '^control: ok' "$OUT/tz/sweep.txt" || [ ! -s "$zn_probes" ]; then zn_bad="$zn_bad NO-CONTROL(the-sweep-exited-$zn_rc:$(grep -m1 -i -E 'refus|control|error' "$OUT/tz/sweep.txt" | cut -c1-100 | tr ' ' '_'))"
  else
    zn_total=$(grep -c . "$zn_probes")
    # the V route: every probe
    (cd "$WT" && "$ZEBRA" --target v --output-dir "$OUT/tz" tools/fixtures/tz_diff.zbr > "$OUT/tz/diff_emit.txt" 2>&1)
    if [ ! -f "$OUT/tz/tz_diff.v" ]; then zn_bad="$zn_bad tz_diff-not-emitted($(grep -m1 -i -E 'refused|error' "$OUT/tz/diff_emit.txt" | cut -c1-100 | tr ' ' '_'))"
    elif ! "$V" -gc none -enable-globals -o "$OUT/tz/tz_diff_v" "$OUT/tz/tz_diff.v" > "$OUT/tz/diff_build.txt" 2>&1; then zn_bad="$zn_bad V-did-not-build-tz_diff($(grep -m1 -i error "$OUT/tz/diff_build.txt" | cut -c1-100 | tr ' ' '_'))"
    else
      zn_dexe="$OUT/tz/tz_diff_v.exe"; [ -x "$zn_dexe" ] || zn_dexe="$OUT/tz/tz_diff_v"
      "$zn_dexe" "$zn_probes" > "$OUT/tz/diff_v.txt" 2> "$OUT/tz/diff_v_err.txt"; zn_vrc=$?
      zn_vlast=$(tail -1 "$OUT/tz/diff_v.txt" | tr -d '\r')
      if [ $zn_vrc != 0 ] || [ "$zn_vlast" != "#${zn_t}$zn_total probes read${zn_t}0 listed" ]; then zn_bad="$zn_bad the-V-route-differs-from-its-own-database(exit-$zn_vrc:$(tr '\t ' '__' <<<"$zn_vlast"):first:$(head -1 "$OUT/tz/diff_v.txt" | tr -d '\r' | tr '\t ' '__' | cut -c1-90))"; fi
    fi
    # the Zig route: every probe from 2023 on, and no more of the earlier ones than before
    (cd "$WT" && "$ZEBRA" tools/fixtures/tz_diff.zbr -- "$zn_probes" > "$OUT/tz/diff_zig.txt" 2> "$OUT/tz/diff_zig_err.txt"); zn_zrc=$?
    zn_zlast=$(tail -1 "$OUT/tz/diff_zig.txt" | tr -d '\r')
    case "$zn_zlast" in
      "#${zn_t}$zn_total probes read${zn_t}"*" listed") zn_k=${zn_zlast##*read${zn_t}}; zn_k=${zn_k% listed} ;;
      *) zn_bad="$zn_bad NO-CONTROL(the-Zig-route-exited-$zn_zrc-and-ended:$(tr '\t ' '__' <<<"$zn_zlast" | cut -c1-80))" ;;
    esac
    zn_late=$(tr -d '\r' < "$OUT/tz/diff_zig.txt" | awk -F'\t' '$1 !~ /^#/ && $3 >= "2023"' | wc -l)
    if [ "$zn_late" != 0 ]; then zn_bad="$zn_bad the-Zig-route-differs-from-the-database-on-$zn_late-probes-dated-2023-or-later(first:$(tr -d '\r' < "$OUT/tz/diff_zig.txt" | awk -F'\t' '$1 !~ /^#/ && $3 >= "2023"' | head -1 | tr '\t ' '__' | cut -c1-90))"; fi
    case "$zn_k" in ''|*[!0-9]*) ;; *) if [ "$zn_k" -gt "$zn_bound" ]; then zn_bad="$zn_bad the-Zig-route-differs-on-$zn_k-probes,-more-than-the-$zn_bound-it-did"; fi ;; esac
  fi
fi
unset ZONEINFO
if [ -n "$zn_bad" ]; then echo "zones: FAILED -- the V route must answer every probe as the tz database does, under the Zig route's names:$zn_bad"; fail=1
else echo "zones: ok -- $zn_n names, the same list on both routes; the zones section only where a zone is asked for; $zn_total probes of this V's zone database, 1970 through 2037: the V route agrees on every one, the Zig route's table on all but $zn_k (bound $zn_bound), none of them dated 2023 or later"; fi
echo "── a SQLite statement given more parameters than placeholders is refused (GH-87; 2026-12-26) ──"
# The Zig route discarded the bind's answer and ran the statement without the surplus; the V
# route refused it (SQLITE_RANGE). The row holds the two to one answer, with the controls: the
# right count runs, and a shorter list binds NULL for the rest.
compare gh87_sqlite_extra_params_test "$WT" test/gh87_sqlite_extra_params_test.zbr "$OUT/control_gh87_sqlite_extra_params_test.txt" "$WT/test/gh87_sqlite_extra_params_test_prog.v"
echo "── a child's exit status is read whole on Windows (GH-94; 2026-12-26) ──"
# The Zig route kept the status's low byte (0xC0000005 read as 5), the V route read it signed
# (-1073741819); both read 3221225477 now, through exitCode(), sys.run and sys.exec_inherit.
compare gh94_exit_code_whole_status_test "$WT" test/gh94_exit_code_whole_status_test.zbr "$OUT/control_gh94_exit_code_whole_status_test.txt" "$WT/test/gh94_exit_code_whole_status_test_prog.v"
echo "── a Math constant divided by an integer is float division (GH-178; 2026-12-26) ──"
# The checker gave Math.PI and its siblings no type, so the Zig route lowered `Math.PI / 2`
# to @divTrunc (1). CodeGenV types every Math member f64 and always divided as floats; the
# row holds the two routes to one answer.
compare gh178_math_constant_division_test "$WT" test/gh178_math_constant_division_test.zbr "$OUT/control_gh178_math_constant_division_test.txt" "$WT/test/gh178_math_constant_division_test_prog.v"
echo "── FTS5 and RTREE in the V route's SQLite (GH-176; 2026-12-26) ──"
# V builds its SQLite with no feature defines: `no such module: fts5` at run time. A program
# that names SQLite is emitted with `#flag -DSQLITE_ENABLE_FTS5` and `-DSQLITE_ENABLE_RTREE`,
# the Zig route's two (BUG-686). Where V links a system SQLite instead of building one, the
# row asks what that library has, which is not the emitter's to give.
compare bug686_sqlite_features_test "$WT" test/bug686_sqlite_features_test.zbr "$OUT/control_bug686_sqlite_features_test.txt" "$WT/test/bug686_sqlite_features_test_prog.v"
if ! grep -q '^#flag -DSQLITE_ENABLE_FTS5$' "$WT/test/bug686_sqlite_features_test_prog.v" 2>/dev/null || ! grep -q '^#flag -DSQLITE_ENABLE_RTREE$' "$WT/test/bug686_sqlite_features_test_prog.v" 2>/dev/null; then echo "bug686: FAILED -- the emitted program does not carry the two SQLite defines"; fail=1; fi
echo "── SqliteDb.querySegments on a SQLite without stored procedures: refused by name, no rows (GH-177; 2026-12-26) ──"
# The emit was refused (`ZSqliteDb.query_segments`: the runtime declared no such method). V's
# own SQLite has no stored procedures, so the V route's answer is the Zig route's on the
# vanilla SQLite: a refusal on stderr, no rows for any statement, a plain SELECT included.
compare sqlite_query_segments_test "$WT" test/sqlite_query_segments_test.zbr "$OUT/control_sqlite_query_segments_test.txt" "$WT/test/sqlite_query_segments_test_prog.v"
if ! grep -q 'this SQLite has no stored procedures -- querySegments needs one built with them' "$OUT/sqlite_query_segments_test_v_err.txt" 2>/dev/null; then echo "querySegments: FAILED -- the V program did not say the refusal on stderr"; fail=1; fi
echo "── Compress.gzip / gunzip on the V route: V's own gzip; what comes back, what is refused, another encoder's stream ──"
# `Compress.gzip(text)` and `Compress.gunzip(bytes)` were refused on the V route. They are
# the runtime's zcompress_gzip / zcompress_gunzip over V's compress.gzip (RFC 1952, written in
# V), whose import and section go into a program only when it names a Compress call. The two
# routes have different encoders, so no fixture prints a stream's bytes: what is compared is
# what comes back (the empty text, a tab and a line feed, 12,400 bytes, digits), that the
# long text shrinks, a stream PYTHON wrote (held as base64), and what is no stream (text,
# nothing, two bytes of a header, a trailer four bytes short). Locals named `gzip`,
# `compress` and `deflate` build. A stream whose CRC-32 or length is wrong is nil on both
# routes (the Zig route read both as good until GH-169, found by this row's first run; the
# two lines were held on the V route alone for the hours between).
compare v_compress_test "$WT" test/v_compress_test.zbr "$OUT/control_v_compress_test.txt" "$WT/test/v_compress_test_prog.v"
compare compress_test "$WT" test/compress_test.zbr "$OUT/control_compress_test.txt" "$WT/test/compress_test_prog.v"
# (GH-169's own fixture: three streams and a round trip)
compare gh169_gunzip_trailer_test "$WT" test/gh169_gunzip_trailer_test.zbr "$OUT/control_gh169_gunzip_trailer_test.txt" "$WT/test/gh169_gunzip_trailer_test_prog.v"
rows=$((rows + 1))
cz_bad=""
for cz_l in 'empty: true 0 header true' 'twelve thousand bytes: true 12400 header true' 'shrinks: true' 'python: [hello from another gzip' '] 24' 'plain text: nil' 'empty: nil' 'two bytes of a header: nil' 'its last four bytes gone: nil' 'a wrong check sum: nil' 'a wrong length: nil' 'abc abc abc 2 true' 'v_compress_test: OK'; do
  grep -qxF "$cz_l" "$OUT/control_v_compress_test.txt" 2>/dev/null || cz_bad="$cz_bad NO-CONTROL(the-Zig-route-does-not-print:$(echo "$cz_l" | tr ' ' '_'))"
done
if [ -f "$WT/test/v_compress_test_prog.v" ]; then
  grep -qx 'import compress.gzip' "$WT/test/v_compress_test_prog.v" || cz_bad="$cz_bad the-program-does-not-import-compress.gzip"
  grep -q 'zcompress_gunzip(' "$WT/test/v_compress_test_prog.v" || cz_bad="$cz_bad gunzip-is-not-the-runtime's-zcompress_gunzip"
else cz_bad="$cz_bad not-emitted"; fi
# a program that names no Compress call carries neither the import nor the section
rm -f "$OUT/cz_none.v" "$OUT/cz_two.v"
printf 'def main()\n    print("no compress here")\n' > "$OUT/cz_none.zbr"
(cd "$OUT" && "$ZEBRA" --target v cz_none.zbr > "$OUT/cz_none_emit.txt" 2>&1)
if [ -f "$OUT/cz_none.v" ]; then
  grep -q 'import compress.gzip' "$OUT/cz_none.v" && cz_bad="$cz_bad a-program-without-Compress-imports-compress.gzip"
  grep -q 'fn zcompress_gzip' "$OUT/cz_none.v" && cz_bad="$cz_bad a-program-without-Compress-carries-the-section"
  grep -q 'the compress section is left out' "$OUT/cz_none.v" || cz_bad="$cz_bad the-left-out-section-is-not-said"
else cz_bad="$cz_bad the-program-without-Compress-is-not-emitted"; fi
# each route reads the stream the OTHER wrote: one program writes a stream as base64 on each
# route, a second program holding both reads them on each route
rm -f "$OUT/cz_w.v" "$OUT/cz_r.v"
printf 'def main()\n    print(Base64.encode(Compress.gzip("one route writes and the other reads; one route writes and the other reads")))\n' > "$OUT/cz_w.zbr"
(cd "$OUT" && "$ZEBRA" cz_w.zbr > "$OUT/cz_w_zig.txt" 2> "$OUT/cz_w_zig_err.txt")
(cd "$OUT" && "$ZEBRA" --target v cz_w.zbr > "$OUT/cz_w_emit.txt" 2>&1)
[ -f "$OUT/cz_w.v" ] && (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/cz_w.v" > "$OUT/cz_w_v.txt" 2> "$OUT/cz_w_v_err.txt")
cz_zb=$(head -1 "$OUT/cz_w_zig.txt" 2>/dev/null | tr -d '\r'); cz_vb=$(head -1 "$OUT/cz_w_v.txt" 2>/dev/null | tr -d '\r')
cz_same=""
if [ -z "$cz_zb" ]; then cz_bad="$cz_bad NO-CONTROL(the-Zig-route-wrote-no-stream)"
elif [ -z "$cz_vb" ]; then cz_bad="$cz_bad the-V-route-wrote-no-stream"
else
  [ "$cz_zb" = "$cz_vb" ] && cz_same=" (the two encoders wrote the same bytes this time)"
  printf 'def read(label: str, b64: str)\n    var d = Base64.decode(b64)\n    if d as bytes\n        var r = Compress.gunzip(bytes)\n        if r as text\n            print("${label}: ${text}")\n        else\n            print("${label}: nil")\n\ndef main()\n    read("the Zig route wrote", "%s")\n    read("the V route wrote", "%s")\n' "$cz_zb" "$cz_vb" > "$OUT/cz_r.zbr"
  printf 'the Zig route wrote: one route writes and the other reads; one route writes and the other reads\nthe V route wrote: one route writes and the other reads; one route writes and the other reads\n' > "$OUT/cz_r_want.txt"
  (cd "$OUT" && "$ZEBRA" cz_r.zbr > "$OUT/cz_r_zig.txt" 2> "$OUT/cz_r_zig_err.txt")
  diff -q "$OUT/cz_r_zig.txt" "$OUT/cz_r_want.txt" > /dev/null || cz_bad="$cz_bad the-Zig-route-does-not-read-both-streams($(tr '\n' '|' < "$OUT/cz_r_zig.txt" | cut -c1-70 | tr ' ' '_'))"
  (cd "$OUT" && "$ZEBRA" --target v cz_r.zbr > "$OUT/cz_r_emit.txt" 2>&1)
  if [ -f "$OUT/cz_r.v" ]; then
    (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/cz_r.v" > "$OUT/cz_r_v.txt" 2> "$OUT/cz_r_v_err.txt")
    diff -q "$OUT/cz_r_v.txt" "$OUT/cz_r_want.txt" > /dev/null || cz_bad="$cz_bad the-V-route-does-not-read-both-streams($(tr '\n' '|' < "$OUT/cz_r_v.txt" | cut -c1-70 | tr ' ' '_'))"
  else cz_bad="$cz_bad the-reading-program-is-not-emitted"; fi
fi
# a call the runtime does not spell is refused by name, nothing written
printf 'def main()\n    var z = Compress.gzip("a", 3)\n    print(z.len)\n' > "$OUT/cz_two.zbr"
(cd "$OUT" && "$ZEBRA" --target v cz_two.zbr > "$OUT/cz_two_emit.txt" 2>&1); cz_rc=$?
if [ "$cz_rc" = 0 ] || [ -f "$OUT/cz_two.v" ]; then cz_bad="$cz_bad a-two-argument-gzip-was-emitted(exit-$cz_rc)"; fi
[ "$(refusal_lines "$OUT/cz_two_emit.txt" | grep -cF '    Compress.gzip with 2 argument(s) (Compress.gzip(text) and Compress.gunzip(bytes))')" = 1 ] || cz_bad="$cz_bad a-two-argument-gzip-is-not-refused-once-by-name"
if [ -n "$cz_bad" ]; then echo "compress: FAILED --$cz_bad"; fail=1
else echo "compress: ok -- gzip and gunzip through V's compress.gzip: $(wc -l < "$OUT/control_v_compress_test.txt") lines as the Zig route's (there and back, a stream Python wrote, what is no stream, a wrong CRC-32 and a wrong length), each route reading the stream the other wrote$cz_same, the import and the section only in a program that names Compress, a two-argument call refused by name"; fi
echo "── a module-level var, a const and a static var take an untyped literal by their written type ──"
# `var seen: List(str) = []` at module level (and `static var`, and `const`) was refused on the V
# route: "a list literal without an element type (write `var xs: List(T) = [...]`)", for a
# declaration that said exactly that; `{}` for a HashMap or a Set and the bare `List()` /
# `HashMap()` likewise. A local `var` took the type; the global did not ask for it. Found by a
# fixture the Zig side added (test/gh166_json_strict_ok_test.zbr has a `static var seen:
# List(str) = []`), which is compared here too. One helper serves the local and the global now.
compare v_global_lit_test "$WT" test/v_global_lit_test.zbr "$OUT/control_v_global_lit_test.txt" "$WT/test/v_global_lit_test_prog.v"
rows=$((rows + 1))
compare gh166_json_strict_ok_test "$WT" test/gh166_json_strict_ok_test.zbr "$OUT/control_gh166_json_strict_ok_test.txt" "$WT/test/gh166_json_strict_ok_test_prog.v"
gl_bad=""
{ grep -qxF 'v_global_lit: OK' "$OUT/control_v_global_lit_test.txt" && [ "$(wc -l < "$OUT/control_v_global_lit_test.txt")" = 13 ]; } 2>/dev/null || gl_bad="$gl_bad NO-CONTROL(the-Zig-route-does-not-print-the-13-lines)"
if [ -f "$WT/test/v_global_lit_test_prog.v" ]; then
  grep -qE '^[[:space:]]+seen &ZList\[string\]$' "$WT/test/v_global_lit_test_prog.v" || gl_bad="$gl_bad the-module-var-is-not-declared-by-its-written-type"
  grep -qE '^[[:space:]]+reg_hits &ZMap\[string, i64\]$' "$WT/test/v_global_lit_test_prog.v" || gl_bad="$gl_bad the-static-var-is-not-declared-by-its-written-type"
else gl_bad="$gl_bad not-emitted"; fi
if [ -n "$gl_bad" ]; then echo "global-lit: FAILED --$gl_bad"; fail=1
else echo "global-lit: ok -- an empty or untyped literal and a bare constructor take the written type of a module var, a const and a static var (13 lines as the Zig route's), each declared by that type"; fi
echo "── a line bound from a place that may not run, or runs again (BUG-869; BUG-873's first half) ──"
# A reference argument built in place (`total(mk())`, a default that builds a list) wants a
# variable here, and the variable was bound on a line BEFORE the statement: once for a `while`
# condition that runs every pass (`while left() > 0` never ended), always for an arm, a
# fallback or an assert's message that may not run, and outside the closure for a lambda's
# expression body (V's error). test/bug869's fixture counts the lists built at every such
# place, with `continue`, `break`, nested loops, both sides of `and` / `or`, a default inside
# a default, and an `if` whose condition leads with an if-expression. Against the Zig route
# under both collectors; three lines of the control are worked by hand below.
compare bug869_v_lazy_places_test "$WT" test/bug869_v_lazy_places_test.zbr "$OUT/control_bug869_v_lazy_places_test.txt" "$WT/test/bug869_v_lazy_places_test_prog.v"
rows=$((rows + 1))
lz_bad=""
# w1: left() is 3 - hits; three lists built, two passes. l1: a lambda made once and called
# three times builds three. c2: the fallback of a catch that was needed builds one, after c1's none.
{ grep -qxF 'w1 2 3' "$OUT/control_bug869_v_lazy_places_test.txt" && grep -qxF 'l1 4 5 6 3' "$OUT/control_bug869_v_lazy_places_test.txt" && grep -qxF 'c1 50 0' "$OUT/control_bug869_v_lazy_places_test.txt" && grep -qxF 'c2 3 1' "$OUT/control_bug869_v_lazy_places_test.txt" && grep -qxF 'bug869: OK' "$OUT/control_bug869_v_lazy_places_test.txt"; } || lz_bad="$lz_bad NO-CONTROL(the-Zig-run-did-not-print-the-hand-worked-lines)"
if [ -f "$WT/test/bug869_v_lazy_places_test_prog.v" ]; then
  (cd "$OUT/scratch" && "$V" -gc boehm -enable-globals run "$WT/test/bug869_v_lazy_places_test_prog.v" > "$OUT/bug869_boehm_v_out.txt" 2> "$OUT/bug869_boehm_v_err.txt")
  diff -q "$OUT/bug869_boehm_v_out.txt" "$OUT/control_bug869_v_lazy_places_test.txt" > /dev/null || lz_bad="$lz_bad differs-under-boehm"
else lz_bad="$lz_bad not-emitted"; fi
if [ -n "$lz_bad" ]; then echo "lazy-places: FAILED --$lz_bad"; fail=1
else echo "lazy-places: ok -- a line bound from a loop's condition, an arm, a fallback, a lambda's expression or an assert's message runs where the expression runs ($(wc -l < "$OUT/control_bug869_v_lazy_places_test.txt") lines as the Zig route's, under both collectors)"; fi
echo "── read once: a counted loop's start, bound and step; a chained comparison's operands ──"
# V's three-part `for` reads its test and its step on every pass, and the emitter wrote the
# bound and the step into it: `for i in 0..xs.count()` over a body that adds to xs never ended
# (3 passes on the Zig route), a bound that was a call was called every pass. And `0 < next()
# < 10` spelled next() twice. test/v_read_once's fixture counts the calls. Hand-worked: f1 (a
# bound of 3 the body raises: 3 passes, the bound 6 after), f3 (start, bound, step called once
# each: 0 + 2 + 4), k1 (the middle operand once). k7 is BUG-886's rule: a chain stops at
# the first comparison that is false (`1 < bump() < bump() < bump()` calls bump once).
compare v_read_once_test "$WT" test/v_read_once_test.zbr "$OUT/control_v_read_once_test.txt" "$WT/test/v_read_once_test_prog.v"
rows=$((rows + 1))
ro_bad=""
{ grep -qxF 'f1 3 6' "$OUT/control_v_read_once_test.txt" && grep -qxF 'f2 3 6' "$OUT/control_v_read_once_test.txt" && grep -qxF 'f3 6 3' "$OUT/control_v_read_once_test.txt" && grep -qxF 'k1 true 1' "$OUT/control_v_read_once_test.txt" && grep -qxF 'k7 false 1' "$OUT/control_v_read_once_test.txt" && grep -qxF 'read_once: OK' "$OUT/control_v_read_once_test.txt"; } || ro_bad="$ro_bad NO-CONTROL(the-Zig-run-did-not-print-the-hand-worked-lines)"
if [ -f "$WT/test/v_read_once_test_prog.v" ]; then
  (cd "$OUT/scratch" && "$V" -gc boehm -enable-globals run "$WT/test/v_read_once_test_prog.v" > "$OUT/read_once_boehm_v_out.txt" 2> "$OUT/read_once_boehm_v_err.txt")
  diff -q "$OUT/read_once_boehm_v_out.txt" "$OUT/control_v_read_once_test.txt" > /dev/null || ro_bad="$ro_bad differs-under-boehm"
else ro_bad="$ro_bad not-emitted"; fi
if [ -n "$ro_bad" ]; then echo "read-once: FAILED --$ro_bad"; fail=1
else echo "read-once: ok -- a counted loop reads its start, bound and step once and a chained comparison each operand at most once ($(wc -l < "$OUT/control_v_read_once_test.txt") lines, under both collectors)"; fi
echo "── operands left to right, whatever one of them binds first (BUG-881); a long and/or chain keeps its short circuit (BUG-882) ──"
# BUG-881: a temporary the V route must bind on a line of its own (a list argument built in
# place) was bound before the STATEMENT, so before every operand standing to its left: `note("a",
# 1) - push(mk("b"), 2)` logged "ba". Each site with more than one operand now opens them in
# order, and the first line written while any is open binds the open ones first. Six
# fixtures whose every line prints the order its operands ran in: the kinds of place
# (operators, arguments in PARAMETER order, receivers, index reads and stores, literals,
# interpolation), the statements and hand-written forms, receivers and fallbacks, and reads
# of a place standing left of a call that changes it -- which V leaves to the C compiler (in V
# itself `g + bump()` is 22 under tcc, 12 under clang), so the emitter binds the read.
# Hand-worked below: b1 (1 - 4, "ab"), c2 (named arguments run in parameter order), c3 (a
# default that builds a list runs last: "abd"), v2 (1 + 11 + 4), e1 (an else-if not reached
# logs nothing), w1 (both operands every pass), q10 / q11 (a fallback runs only when needed),
# q17 (a lambda's own operands: 1 + 25 + 35), r1 (1 + 11, not 22), o4 ("b!" + "-" + "b!!").
# The fifth: what an assignment and a range put in order -- c1 (`g += bump()` reads g first:
# 1 + 11), c5 (12 - (22 - 1)), t2 (a store's object before its value), r1 (a string receiver
# read before its argument changes it: the o at 4), f2 (a range's bound is fixed when the
# loop begins: three passes), f3 (two passes over a list the body grows to 4). The sixth: a
# value with no statement of its own (a module var's, a static's, a field default's), whose
# bound lines landed at the file's top level or in a struct's body: V's error under "nothing
# refused" -- lg ("abcdefgh": the module vars in order, each value's calls left to right).
oo_bad=""
for t in bug881_v_operand_order_test bug881_v_operand_places_test bug881_v_operand_receivers_test bug881_v_reads_before_calls_test bug881_v_stores_and_ranges_test bug881_v_no_statement_test; do
  compare "$t" "$WT" "test/$t.zbr" "$OUT/control_$t.txt" "$WT/test/${t}_prog.v"
  if [ -f "$WT/test/${t}_prog.v" ]; then
    (cd "$OUT/scratch" && "$V" -gc boehm -enable-globals run "$WT/test/${t}_prog.v" > "$OUT/${t}_boehm_v_out.txt" 2> "$OUT/${t}_boehm_v_err.txt")
    diff -q "$OUT/${t}_boehm_v_out.txt" "$OUT/control_$t.txt" > /dev/null || oo_bad="$oo_bad $t-differs-under-boehm"
  else oo_bad="$oo_bad $t-not-emitted"; fi
done
rows=$((rows + 1))
{ grep -qxF 'b1 -3 ab' "$OUT/control_bug881_v_operand_order_test.txt" && grep -qxF 'c2 6 abc' "$OUT/control_bug881_v_operand_order_test.txt" && grep -qxF 'c3 6 abd' "$OUT/control_bug881_v_operand_order_test.txt" && grep -qxF 'v2 16 b' "$OUT/control_bug881_v_operand_order_test.txt" && grep -qxF 'operand_order: OK' "$OUT/control_bug881_v_operand_order_test.txt" \
  && grep -qxF 'e1 a!' "$OUT/control_bug881_v_operand_places_test.txt" && grep -qxF 'w1 wx.wx.wx' "$OUT/control_bug881_v_operand_places_test.txt" && grep -qxF 'operand_places: OK' "$OUT/control_bug881_v_operand_places_test.txt" \
  && grep -qxF 'q10 6 ab' "$OUT/control_bug881_v_operand_receivers_test.txt" && grep -qxF 'q11 5 abc' "$OUT/control_bug881_v_operand_receivers_test.txt" && grep -qxF 'q17 61 opqrpqr' "$OUT/control_bug881_v_operand_receivers_test.txt" && grep -qxF 'operand_receivers: OK' "$OUT/control_bug881_v_operand_receivers_test.txt" \
  && grep -qxF 'r1 12' "$OUT/control_bug881_v_reads_before_calls_test.txt" && grep -qxF 'o4 b!-b!!' "$OUT/control_bug881_v_reads_before_calls_test.txt" && grep -qxF 'reads_before_calls: OK' "$OUT/control_bug881_v_reads_before_calls_test.txt" \
  && grep -qxF 'c1 12' "$OUT/control_bug881_v_stores_and_ranges_test.txt" && grep -qxF 'c5 -9' "$OUT/control_bug881_v_stores_and_ranges_test.txt" && grep -qxF 't2 4 ab' "$OUT/control_bug881_v_stores_and_ranges_test.txt" && grep -qxF 'r1 4' "$OUT/control_bug881_v_stores_and_ranges_test.txt" && grep -qxF 'f2 3 1' "$OUT/control_bug881_v_stores_and_ranges_test.txt" && grep -qxF 'f3 2 4' "$OUT/control_bug881_v_stores_and_ranges_test.txt" && grep -qxF 'stores_and_ranges: OK' "$OUT/control_bug881_v_stores_and_ranges_test.txt" \
  && grep -qxF 'g1 3 7 5-6 [1, 2, 3]' "$OUT/control_bug881_v_no_statement_test.txt" && grep -qxF 'lg abcdefgh' "$OUT/control_bug881_v_no_statement_test.txt" && grep -qxF 'f1 3 3 7 8' "$OUT/control_bug881_v_no_statement_test.txt" && grep -qxF 'no_statement: OK' "$OUT/control_bug881_v_no_statement_test.txt"; } || oo_bad="$oo_bad NO-CONTROL(the-Zig-run-did-not-print-the-hand-worked-lines)"
if [ -n "$oo_bad" ]; then echo "operand-order: FAILED --$oo_bad"; fail=1
else echo "operand-order: ok -- operands run left to right whatever one binds first, and a read stands before a call that changes it ($(cat "$OUT/control_bug881_v_operand_order_test.txt" "$OUT/control_bug881_v_operand_places_test.txt" "$OUT/control_bug881_v_operand_receivers_test.txt" "$OUT/control_bug881_v_reads_before_calls_test.txt" "$OUT/control_bug881_v_stores_and_ranges_test.txt" "$OUT/control_bug881_v_no_statement_test.txt" | wc -l) lines over six fixtures as the Zig route's, under both collectors)"; fi
# BUG-882: over thirty terms, an `and` / `or` chain was handed to a helper as a LIST of its
# terms, every one evaluated. Hand-worked: l1 / l2 (the second term settles it: two calls of
# thirty-one), l4 (the guard is false, so index nine of a list of three is never read).
compare bug882_v_long_chain_test "$WT" test/bug882_v_long_chain_test.zbr "$OUT/control_bug882_v_long_chain_test.txt" "$WT/test/bug882_v_long_chain_test_prog.v"
rows=$((rows + 1))
lc_bad=""
{ grep -qxF 'l1 true 2' "$OUT/control_bug882_v_long_chain_test.txt" && grep -qxF 'l2 false 2' "$OUT/control_bug882_v_long_chain_test.txt" && grep -qxF 'l4 false' "$OUT/control_bug882_v_long_chain_test.txt" && grep -qxF 'long_chain: OK' "$OUT/control_bug882_v_long_chain_test.txt"; } || lc_bad="$lc_bad NO-CONTROL(the-Zig-run-did-not-print-the-hand-worked-lines)"
if [ -f "$WT/test/bug882_v_long_chain_test_prog.v" ]; then
  (cd "$OUT/scratch" && "$V" -gc boehm -enable-globals run "$WT/test/bug882_v_long_chain_test_prog.v" > "$OUT/bug882_boehm_v_out.txt" 2> "$OUT/bug882_boehm_v_err.txt")
  diff -q "$OUT/bug882_boehm_v_out.txt" "$OUT/control_bug882_v_long_chain_test.txt" > /dev/null || lc_bad="$lc_bad differs-under-boehm"
  grep -qE 'zany\(|zall\(' "$WT/test/bug882_v_long_chain_test_prog.v" && lc_bad="$lc_bad the-eager-helper-is-still-called"
else lc_bad="$lc_bad not-emitted"; fi
if [ -n "$lc_bad" ]; then echo "long-chain: FAILED --$lc_bad"; fail=1
else echo "long-chain: ok -- an and/or chain of more than thirty terms stops at the term that settles it ($(wc -l < "$OUT/control_bug882_v_long_chain_test.txt") lines as the Zig route's, under both collectors)"; fi
# BUG-883: a catch capture reads as the raised MESSAGE on the Zig route (`er.len`, `"<${er}>"`,
# `er + "!"`); this route bound V's IError, so each of those was V's error under "nothing
# refused", and a capture NAMED `err` was V's "redefinition of err". Hand-worked: b1 (the
# length of "negative"), d1 (the capture shown), m3 (a method-level capture named err, joined).
compare bug883_v_catch_capture_test "$WT" test/bug883_v_catch_capture_test.zbr "$OUT/control_bug883_v_catch_capture_test.txt" "$WT/test/bug883_v_catch_capture_test_prog.v"
rows=$((rows + 1))
cc_bad=""
{ grep -qxF 'b1 8' "$OUT/control_bug883_v_catch_capture_test.txt" && grep -qxF 'd1 <abcde>' "$OUT/control_bug883_v_catch_capture_test.txt" && grep -qxF 'm3 abc!' "$OUT/control_bug883_v_catch_capture_test.txt" && grep -qxF 'g1 12' "$OUT/control_bug883_v_catch_capture_test.txt" && grep -qxF 'catch_capture: OK' "$OUT/control_bug883_v_catch_capture_test.txt"; } || cc_bad="$cc_bad NO-CONTROL(the-Zig-run-did-not-print-the-hand-worked-lines)"
if [ -f "$WT/test/bug883_v_catch_capture_test_prog.v" ]; then
  (cd "$OUT/scratch" && "$V" -gc boehm -enable-globals run "$WT/test/bug883_v_catch_capture_test_prog.v" > "$OUT/bug883_boehm_v_out.txt" 2> "$OUT/bug883_boehm_v_err.txt")
  diff -q "$OUT/bug883_boehm_v_out.txt" "$OUT/control_bug883_v_catch_capture_test.txt" > /dev/null || cc_bad="$cc_bad differs-under-boehm"
else cc_bad="$cc_bad not-emitted"; fi
if [ -n "$cc_bad" ]; then echo "catch-capture: FAILED --$cc_bad"; fail=1
else echo "catch-capture: ok -- a catch capture reads as the raised message and may be named err ($(wc -l < "$OUT/control_bug883_v_catch_capture_test.txt") lines as the Zig route's, under both collectors)"; fi
# a struct field named like a module-level var: the implicit constructor's parameter took the
# field's name, V's "variable `total` shadows a global variable" under "nothing refused"
# (found beside BUG-883). Hand-worked: s1 (field + field + the module var), s4 (the module
# var assigned, the field unchanged).
compare v_struct_field_global_name_test "$WT" test/v_struct_field_global_name_test.zbr "$OUT/control_v_struct_field_global_name_test.txt" "$WT/test/v_struct_field_global_name_test_prog.v"
rows=$((rows + 1))
fg_bad=""
{ grep -qxF 's1 51' "$OUT/control_v_struct_field_global_name_test.txt" && grep -qxF 's4 45 5' "$OUT/control_v_struct_field_global_name_test.txt" && grep -qxF 'field_global_name: OK' "$OUT/control_v_struct_field_global_name_test.txt"; } || fg_bad="$fg_bad NO-CONTROL(the-Zig-run-did-not-print-the-hand-worked-lines)"
if [ -f "$WT/test/v_struct_field_global_name_test_prog.v" ]; then
  (cd "$OUT/scratch" && "$V" -gc boehm -enable-globals run "$WT/test/v_struct_field_global_name_test_prog.v" > "$OUT/field_global_boehm_v_out.txt" 2> "$OUT/field_global_boehm_v_err.txt")
  diff -q "$OUT/field_global_boehm_v_out.txt" "$OUT/control_v_struct_field_global_name_test.txt" > /dev/null || fg_bad="$fg_bad differs-under-boehm"
else fg_bad="$fg_bad not-emitted"; fi
if [ -n "$fg_bad" ]; then echo "field-global-name: FAILED --$fg_bad"; fail=1
else echo "field-global-name: ok -- a struct field named like a module-level var builds, and each keeps its own value ($(wc -l < "$OUT/control_v_struct_field_global_name_test.txt") lines as the Zig route's, under both collectors)"; fi
echo "── a chained comparison is Python's: left to right, each operand at most once, stopping at the first false (BUG-886) ──"
# Until BUG-886 both routes read every MIDDLE operand before comparing anything. Hand-worked
# (every line of the fixture is, in its comments): c1 (`1 < bump() < bump() < bump()`: one
# call), c4 (a, b, c and never d), c6 and c7 (a NAME read once, before a later operand changes
# it), c15 (a middle operand that builds a list is not built behind a false comparison), c19
# (a loop's condition: 3 passes, 4 calls).
compare bug886_chained_cmp_order_test "$WT" test/bug886_chained_cmp_order_test.zbr "$OUT/control_bug886_chained_cmp_order_test.txt" "$WT/test/bug886_chained_cmp_order_test_prog.v"
rows=$((rows + 1))
ch_bad=""
{ grep -qxF 'c1 false 1' "$OUT/control_bug886_chained_cmp_order_test.txt" && grep -qxF 'c4 false abc' "$OUT/control_bug886_chained_cmp_order_test.txt" && grep -qxF 'c6 true 10' "$OUT/control_bug886_chained_cmp_order_test.txt" && grep -qxF 'c7 false 0' "$OUT/control_bug886_chained_cmp_order_test.txt" && grep -qxF 'c15 false a' "$OUT/control_bug886_chained_cmp_order_test.txt" && grep -qxF 'c19 3 4' "$OUT/control_bug886_chained_cmp_order_test.txt" && grep -qxF 'chained_cmp_order: OK' "$OUT/control_bug886_chained_cmp_order_test.txt"; } || ch_bad="$ch_bad NO-CONTROL(the-Zig-run-did-not-print-the-hand-worked-lines)"
if [ -f "$WT/test/bug886_chained_cmp_order_test_prog.v" ]; then
  (cd "$OUT/scratch" && "$V" -gc boehm -enable-globals run "$WT/test/bug886_chained_cmp_order_test_prog.v" > "$OUT/bug886_boehm_v_out.txt" 2> "$OUT/bug886_boehm_v_err.txt")
  diff -q "$OUT/bug886_boehm_v_out.txt" "$OUT/control_bug886_chained_cmp_order_test.txt" > /dev/null || ch_bad="$ch_bad differs-under-boehm"
else ch_bad="$ch_bad not-emitted"; fi
if [ -n "$ch_bad" ]; then echo "chained-cmp: FAILED --$ch_bad"; fail=1
else echo "chained-cmp: ok -- a chained comparison runs its operands left to right, each at most once, and stops at the first false ($(wc -l < "$OUT/control_bug886_chained_cmp_order_test.txt") lines as the Zig route's, under both collectors)"; fi
echo "── a struct that is a list's element or a map's value is changed in place; the element is reached after the arguments (BUG-889, BUG-890) ──"
# Until BUG-889/890 `vs[1].x = 7` and `vs[0].bump(10)` changed a COPY on this route, in
# silence (and `vs.at(0).t.f0 = 9` reached V under "nothing refused"). Hand-worked (every line
# of the fixture is, in its comments): e1 (a field of an element), e10 (THE STALE PLACE: the
# argument appends fifty elements before the method lands), e13 (the index is a name the
# argument changes: read first), e17 (a method that changes nothing sees the element after its
# argument), e19 (a compound reads first, writes last), e23 (a map's entry, forty keys put in
# by the argument), e28 (a tuple that is the element).
compare bug889_struct_element_place_test "$WT" test/bug889_struct_element_place_test.zbr "$OUT/control_bug889_struct_element_place_test.txt" "$WT/test/bug889_struct_element_place_test_prog.v"
rows=$((rows + 1))
sp_bad=""
{ grep -qxF 'e1 7 1' "$OUT/control_bug889_struct_element_place_test.txt" && grep -qxF 'e10 6 6 51' "$OUT/control_bug889_struct_element_place_test.txt" && grep -qxF 'e13 6 2' "$OUT/control_bug889_struct_element_place_test.txt" && grep -qxF 'e17 17' "$OUT/control_bug889_struct_element_place_test.txt" && grep -qxF 'e19 2' "$OUT/control_bug889_struct_element_place_test.txt" && grep -qxF 'e23 15 15 41' "$OUT/control_bug889_struct_element_place_test.txt" && grep -qxF 'e28 30 4 1' "$OUT/control_bug889_struct_element_place_test.txt" && grep -qxF 'struct_element_place: OK' "$OUT/control_bug889_struct_element_place_test.txt"; } || sp_bad="$sp_bad NO-CONTROL(the-Zig-run-did-not-print-the-hand-worked-lines)"
if [ -f "$WT/test/bug889_struct_element_place_test_prog.v" ]; then
  (cd "$OUT/scratch" && "$V" -gc boehm -enable-globals run "$WT/test/bug889_struct_element_place_test_prog.v" > "$OUT/bug889_boehm_v_out.txt" 2> "$OUT/bug889_boehm_v_err.txt")
  diff -q "$OUT/bug889_boehm_v_out.txt" "$OUT/control_bug889_struct_element_place_test.txt" > /dev/null || sp_bad="$sp_bad differs-under-boehm"
else sp_bad="$sp_bad not-emitted"; fi
if [ -n "$sp_bad" ]; then echo "element-place: FAILED --$sp_bad"; fail=1
else echo "element-place: ok -- a struct in a list or a map is changed in place, its index in order and the element reached after the arguments ($(wc -l < "$OUT/control_bug889_struct_element_place_test.txt") lines as the Zig route's, under both collectors)"; fi
# The edges of the same rule, written by both seats (each ran the other's on its own route
# first). Hand-worked (every line of the fixture is, in its comments): g2 (a throwing method
# caught at the call, nothing changed), g3 (it changed the element BEFORE raising: the change
# stays), g7 (a CLASS element is the reference it was), g9 (a map entry's method inside an
# interpolation), g10 (a method-level `catch` around an element call), g11 (named arguments
# out of order through the receiver).
compare bug889_struct_element_edges_test "$WT" test/bug889_struct_element_edges_test.zbr "$OUT/control_bug889_struct_element_edges_test.txt" "$WT/test/bug889_struct_element_edges_test_prog.v"
rows=$((rows + 1))
se_bad=""
{ grep -qxF 'g2 -7 1' "$OUT/control_bug889_struct_element_edges_test.txt" && grep -qxF 'g3 5 4' "$OUT/control_bug889_struct_element_edges_test.txt" && grep -qxF 'g7 3 7 7' "$OUT/control_bug889_struct_element_edges_test.txt" && grep -qxF 'g9 6 6' "$OUT/control_bug889_struct_element_edges_test.txt" && grep -qxF 'g10 caught negative 4' "$OUT/control_bug889_struct_element_edges_test.txt" && grep -qxF 'g11 8 8' "$OUT/control_bug889_struct_element_edges_test.txt" && grep -qxF 'edges: OK' "$OUT/control_bug889_struct_element_edges_test.txt"; } || se_bad="$se_bad NO-CONTROL(the-Zig-run-did-not-print-the-hand-worked-lines)"
if [ -f "$WT/test/bug889_struct_element_edges_test_prog.v" ]; then
  (cd "$OUT/scratch" && "$V" -gc boehm -enable-globals run "$WT/test/bug889_struct_element_edges_test_prog.v" > "$OUT/bug889_edges_boehm_v_out.txt" 2> "$OUT/bug889_edges_boehm_v_err.txt")
  diff -q "$OUT/bug889_edges_boehm_v_out.txt" "$OUT/control_bug889_struct_element_edges_test.txt" > /dev/null || se_bad="$se_bad differs-under-boehm"
else se_bad="$se_bad not-emitted"; fi
if [ -n "$se_bad" ]; then echo "element-edges: FAILED --$se_bad"; fail=1
else echo "element-edges: ok -- a throwing method on an element, default and named arguments through the receiver, a class element, a map entry's method in an interpolation, a method-level catch ($(wc -l < "$OUT/control_bug889_struct_element_edges_test.txt") lines as the Zig route's, under both collectors)"; fi
echo "── a method on an element whose own body moves the container is a named trap (BUG-910, the V half) ──"
# BUG-889/890 order a call's arguments; they say nothing of the method's own body. A method on
# `gl[0]` that adds fifty elements to `gl` held a receiver in the storage the list had left:
# it returned the right value and its WRITE WAS LOST, in silence ("6 1 51"). Agreed by both
# seats (2026-12-04): not a defined answer but a named trap after the call, on in every build.
# The V half: `placed()` in the runtime, called by every place helper after the method, and
# before the method's own error goes on when it raises. Each program below ends the process:
# it must stop with the message having printed NOTHING. The control (b910_kept) leaves its
# containers where they were (another list grown, another element written, another entry
# written, a raise that touched nothing) and must print its hand-worked lines.
# THE ZIG ROUTE TOO since 2026-12-05 (BUG-912 fixed, the Zig half of the trap built): every
# program below also runs through the Zig route, which must stop with the same words having
# printed nothing, and the control must print the same hand-worked lines there -- so the two
# routes agree with each other through the expected file. Three of them are smoke fixtures as
# well (test/bug910_*).
cat > "$OUT/b910_kept.zbr" <<'ZBR'
var gl: List(Pt) = List(Pt)()
var other: List(Pt) = List(Pt)()
var gm: HashMap(str, Pt) = HashMap(str, Pt)()

struct Pt
    var x: int

    # grows ANOTHER list: this element's own list is not touched
    def growOther(d: int): int
        var i: int = 0
        while i < 50
            other.add(Pt(0))
            i = i + 1
        .x = .x + d
        return .x

    # writes ANOTHER element of its own list: no element added, none removed
    def pokeNext(d: int): int
        gl[1] = Pt(40)
        .x = .x + d
        return .x

    # writes ANOTHER entry of its own map: no key added, none removed
    def pokeOther(d: int): int
        gm["b"] = Pt(100)
        .x = .x + d
        return .x

    # raises having touched nothing
    def refuse(d: int): int throws
        if d < 0
            raise "negative"
        .x = .x + d
        return .x

def main()
    gl.add(Pt(1))
    gl.add(Pt(2))
    gl.add(Pt(3))
    # k1: 1 + 5, and fifty in the other list
    var r1 = gl[0].growOther(5)
    print("k1 ${r1} ${gl[0].x} ${other.count()}")
    # k2: 6 + 1; the neighbour is 40; three elements still
    var r2 = gl[0].pokeNext(1)
    print("k2 ${r2} ${gl[0].x} ${gl[1].x} ${gl.count()}")
    # k3: a map's entry: 1 + 4; the other entry is 100; two keys still
    gm["a"] = Pt(1)
    gm["b"] = Pt(2)
    var r3 = gm["a"].pokeOther(4)
    var a3 = gm["a"]
    var b3 = gm["b"]
    print("k3 ${r3} ${a3.x} ${b3.x} ${gm.count()}")
    # k4: a raise that changed nothing, caught: -9, and the element is 40 still
    var r4 = gl[1].refuse(-1) catch -9
    print("k4 ${r4} ${gl[1].x}")
    print("element_place_kept: OK")
ZBR
printf 'k1 6 6 50\nk2 7 7 40 3\nk3 5 5 100 2\nk4 -9 40\nelement_place_kept: OK\n' > "$OUT/b910_kept_expected.txt"
cat > "$OUT/b910_grow.zbr" <<'ZBR'
var gl: List(Pt) = List(Pt)()

struct Pt
    var x: int

    def m(d: int): int
        var i: int = 0
        while i < 50
            gl.add(Pt(0))
            i = i + 1
        .x = .x + d
        return .x

def main()
    gl.add(Pt(1))
    var r = gl[0].m(5)
    print("${r} ${gl[0].x} ${gl.count()}")
ZBR
cat > "$OUT/b910_clear.zbr" <<'ZBR'
var gl: List(Pt) = List(Pt)()

struct Pt
    var x: int

    def m(d: int): int
        gl.clear()
        .x = .x + d
        return .x

def main()
    gl.add(Pt(1))
    var r = gl[0].m(5)
    print("${r} ${gl.count()}")
ZBR
cat > "$OUT/b910_void.zbr" <<'ZBR'
var gl: List(Pt) = List(Pt)()

struct Pt
    var x: int

    def m(d: int)
        var i: int = 0
        while i < 50
            gl.add(Pt(0))
            i = i + 1
        .x = .x + d

def main()
    gl.add(Pt(1))
    gl[0].m(5)
    print("${gl[0].x} ${gl.count()}")
ZBR
cat > "$OUT/b910_raise.zbr" <<'ZBR'
var gl: List(Pt) = List(Pt)()

struct Pt
    var x: int

    def m(d: int): int throws
        var i: int = 0
        while i < 50
            gl.add(Pt(0))
            i = i + 1
        .x = .x + d
        raise "after"

def main()
    gl.add(Pt(1))
    var r = gl[0].m(5) catch -1
    print("${r} ${gl[0].x} ${gl.count()}")
ZBR
cat > "$OUT/b910_mremove.zbr" <<'ZBR'
var gm: HashMap(str, Pt) = HashMap(str, Pt)()

struct Pt
    var x: int

    def m(d: int): int
        gm.remove("a")
        .x = .x + d
        return .x

def main()
    gm["a"] = Pt(1)
    gm["b"] = Pt(2)
    var r = gm["a"].m(5)
    print("${r} ${gm.count()}")
ZBR
# The COUNT's own attackers (the rule decided 2026-12-05): one element added in room the list
# had, the LAST element removed, one key added to a map. None moves the storage, each printed
# its lines under the address check alone ("6 6 4", "6 6 2", "6 6 3"), and whether a growth
# moves is the allocator's and the route's own business: the count refuses them all alike.
cat > "$OUT/b910_grow1.zbr" <<'ZBR'
var gl: List(Pt) = List(Pt)()

struct Pt
    var x: int

    def m(d: int): int
        gl.add(Pt(0))
        .x = .x + d
        return .x

def main()
    gl.add(Pt(1))
    gl.add(Pt(2))
    gl.add(Pt(3))
    var r = gl[0].m(5)
    print("${r} ${gl[0].x} ${gl.count()}")
ZBR
cat > "$OUT/b910_droplast.zbr" <<'ZBR'
var gl: List(Pt) = List(Pt)()

struct Pt
    var x: int

    def m(d: int): int
        gl.remove(gl.count() - 1)
        .x = .x + d
        return .x

def main()
    gl.add(Pt(1))
    gl.add(Pt(2))
    gl.add(Pt(3))
    var r = gl[0].m(5)
    print("${r} ${gl[0].x} ${gl.count()}")
ZBR
cat > "$OUT/b910_mgrow1.zbr" <<'ZBR'
var gm: HashMap(str, Pt) = HashMap(str, Pt)()

struct Pt
    var x: int

    def m(d: int): int
        gm["z"] = Pt(9)
        .x = .x + d
        return .x

def main()
    gm["a"] = Pt(1)
    gm["b"] = Pt(2)
    var r = gm["a"].m(5)
    var a = gm["a"]
    print("${r} ${a.x} ${gm.count()}")
ZBR
b9_bad=""
b9_list='the list was grown or shrunk while a method ran on its element'
b9_map="the map's entry moved or was removed while a method ran on it"
for q in b910_kept b910_grow b910_grow1 b910_droplast b910_clear b910_void b910_raise b910_mremove b910_mgrow1; do
  rm -f "$OUT/$q.v" "$OUT/${q}_prog.v"; (cd "$OUT" && "$ZEBRA" --target v $q.zbr > "$OUT/${q}_emit.txt" 2>&1)
  qv="$OUT/$q.v"; if [ ! -f "$qv" ]; then qv="$OUT/${q}_prog.v"; fi
  if [ ! -f "$qv" ]; then b9_bad="$b9_bad $q(the emit wrote no .v: $(tail -1 "$OUT/${q}_emit.txt" | cut -c1-140))"; continue; fi
  if [ "$(refusal_lines "$OUT/${q}_emit.txt" | wc -l)" != 0 ]; then b9_bad="$b9_bad $q(REFUSED: $(refusal_lines "$OUT/${q}_emit.txt" | head -1 | cut -c1-140))"; continue; fi
  if ! grep -qF 'zplc_l.placed(zplc_i, zplc_p, zplc_n)' "$qv"; then b9_bad="$b9_bad $q(the emitted V has no check after the call: the code under test was not reached)"; continue; fi
  b9_why="$b9_list"; if [ "$q" = b910_mremove ] || [ "$q" = b910_mgrow1 ]; then b9_why="$b9_map"; fi
  (cd "$OUT" && "$ZEBRA" $q.zbr > "$OUT/${q}_zig_out.txt" 2> "$OUT/${q}_zig_err.txt"); qzrc=$?
  if [ "$q" = b910_kept ]; then
    if [ "$qzrc" != 0 ]; then b9_bad="$b9_bad $q-zig(exit $qzrc: $(grep -m1 -E 'error|panic' "$OUT/${q}_zig_err.txt" | cut -c1-160))"
    elif ! diff -q <(tr -d '\r' < "$OUT/${q}_zig_out.txt") "$OUT/b910_kept_expected.txt" > /dev/null; then b9_bad="$b9_bad $q-zig(not the hand-worked lines: $(head -2 "$OUT/${q}_zig_out.txt" | tr '\n' ';' | cut -c1-80))"; fi
  elif [ "$qzrc" = 0 ] || ! grep -qF "$b9_why" "$OUT/${q}_zig_err.txt" || [ -s "$OUT/${q}_zig_out.txt" ]; then b9_bad="$b9_bad $q-zig(the run did not stop with the reason before printing: exit $qzrc, stdout $(wc -c < "$OUT/${q}_zig_out.txt") bytes: $(head -1 "$OUT/${q}_zig_out.txt" | cut -c1-60) $(grep -m1 -E 'panic|error' "$OUT/${q}_zig_err.txt" | cut -c1-120))"; fi
  for gc in none boehm; do
    (cd "$OUT/scratch" && "$V" -gc $gc -enable-globals run "$qv" > "$OUT/${q}_${gc}_v_out.txt" 2> "$OUT/${q}_${gc}_v_err.txt"); qvrc=$?
    if [ "$q" = b910_kept ]; then
      if [ "$qvrc" != 0 ]; then b9_bad="$b9_bad $q-$gc(v exit $qvrc: $(grep -m1 -E 'error|panic' "$OUT/${q}_${gc}_v_err.txt" | cut -c1-160))"
      elif ! diff -q <(tr -d '\r' < "$OUT/${q}_${gc}_v_out.txt") "$OUT/b910_kept_expected.txt" > /dev/null; then b9_bad="$b9_bad $q-$gc(not the hand-worked lines: $(head -2 "$OUT/${q}_${gc}_v_out.txt" | tr '\n' ';' | cut -c1-80))"; fi
    elif [ "$qvrc" = 0 ] || ! grep -qF "$b9_why" "$OUT/${q}_${gc}_v_err.txt" || [ -s "$OUT/${q}_${gc}_v_out.txt" ]; then b9_bad="$b9_bad $q-$gc(the run did not stop with the reason before printing: exit $qvrc, stdout $(wc -c < "$OUT/${q}_${gc}_v_out.txt") bytes: $(head -1 "$OUT/${q}_${gc}_v_out.txt" | cut -c1-60) $(grep -m1 -E 'panic|error' "$OUT/${q}_${gc}_v_err.txt" | cut -c1-120))"; fi
  done
done
rows=$((rows + 1))
if [ -n "$b9_bad" ]; then echo "element-moved: FAILED --$b9_bad"; fail=1
else echo "element-moved: ok -- a method on an element that grows (by fifty, or by one in room the list had), shrinks or empties its own list (returning, void, or raising), or adds to or removes from its own map, stops with the named trap having printed nothing; the control that leaves its containers in place prints its $(wc -l < "$OUT/b910_kept_expected.txt") hand-worked lines (V under both collectors, and the Zig route)"; fi
echo "── a local or parameter holding a function is called before a method or static of its name (BUG-850); closures that call closures (BUG-847, BUG-848) ──"
# BUG-850: `step()` beside `var step = def() ...` in a class with a method `step` was written
# `self.step()` -- the wrong callee, silently, once it built. The fixture prints which callee
# ran at every site (a local over a method, over a static, over a free function, a parameter,
# inside a second lambda, a call above the local's declaration, each alone). BUG-847 / 848
# are the Zig route's fixtures, which this route must print alike.
for t in bug850_fn_local_before_member_test bug847_closure_calls_captured_closure_test bug848_this_lambda_called_by_lambda_test; do
  compare "$t" "$WT" "test/$t.zbr" "$OUT/control_$t.txt" "$WT/test/${t}_prog.v"
done
rows=$((rows + 1))
if ! grep -qxF 'local over method 3' "$OUT/control_bug850_fn_local_before_member_test.txt" || ! grep -qxF 'method alone 100' "$OUT/control_bug850_fn_local_before_member_test.txt" || ! grep -qxF 'before 100 after 6' "$OUT/control_bug850_fn_local_before_member_test.txt"; then echo "fn-local: FAILED -- NO CONTROL: the Zig run did not print the local's 3 beside the method's 100"; fail=1
elif ! grep -qxF 'local over method 3' "$OUT/bug850_fn_local_before_member_test_v_out.txt"; then echo "fn-local: FAILED -- the V run called another callee: $(grep -m1 'local over method' "$OUT/bug850_fn_local_before_member_test_v_out.txt")"; fail=1
else echo "fn-local: ok -- the local is the callee where one is declared (3, not the method's 100), the method above the declaration and where there is none"; fi
echo "── a namespace on the V route: a scope, lowered to a module of its own (BUG-853's half on this route) ──"
# Until 2026-12-02 a namespace was refused by name here. Each is lowered, before any pass of
# the emitter, to a module under its own stem (`Geo`, `OuterInner`) that sees its parents and
# then its file, nearest first -- so the emitter's rule for a used module (a bare name is the
# current module's when it declares one; `Mod.name` is that module's; a name two declare is
# written `<stem>_<name>`) is the namespace's scope. Two fixtures against the Zig route under
# both collectors: the Zig route's own (bug853) and this route's attacker (v_namespace_scope).
# A third, v_namespace_names (with its helper module), is what an adversarial pass over the
# lowering got wrong the same day: a module var of another scope named like a namespace, an
# exposed name against a parent namespace's own, the dotted form, a def and a var of one name,
# a namespace whose snake name is its file's stem -- and, from a second pass over those fixes,
# an exposed var named like the file's namespace, a bare var under a prefixed var's V name, a
# prefixed def under a V builtin's or a constructor's name.
# ns_ahead is what this route emits and the Zig route does not build yet: held to lines written
# by hand, and to the Zig run's as soon as there is one. Refused by name: a namespace type that
# shares its name with another type, two namespaces this route would write under one stem, two
# defs or two vars it would write under one V name, a namespace def named `main`.
compare bug853_namespace_scope_test "$WT" test/bug853_namespace_scope_test.zbr "$OUT/control_bug853_namespace_scope_test.txt" "$WT/test/bug853_namespace_scope_test_prog.v"
compare v_namespace_scope_test "$WT" test/v_namespace_scope_test.zbr "$OUT/control_v_namespace_scope_test.txt" "$WT/test/v_namespace_scope_test_prog.v"
compare v_namespace_names_test "$WT" test/v_namespace_names_test.zbr "$OUT/control_v_namespace_names_test.txt" "$WT/test/v_namespace_names_test_prog.v"
rows=$((rows + 3))
ns_bad=""
{ grep -qxF 'bug853: OK' "$OUT/control_bug853_namespace_scope_test.txt" && [ "$(wc -l < "$OUT/control_bug853_namespace_scope_test.txt")" = 17 ]; } || ns_bad="$ns_bad NO-CONTROL(the-Zig-run-of-bug853-is-not-its-17-lines)"
{ grep -qxF 'fromSea 1132' "$OUT/control_v_namespace_scope_test.txt" && grep -qxF 'inner 61 6 67 161' "$OUT/control_v_namespace_scope_test.txt" && grep -qxF 'after 53 56 file k 7000 pick 12' "$OUT/control_v_namespace_scope_test.txt" && grep -qxF 'v_namespace_scope: OK' "$OUT/control_v_namespace_scope_test.txt"; } || ns_bad="$ns_bad NO-CONTROL(the-Zig-run-of-the-attacker-does-not-print-the-lines-worked-by-hand)"
# (each line of the names fixture is one of the pass's findings: the values are worked by hand)
for want in 'shadow 10 1 7' 'dotted 10 9 1' 'kinds 42 4 4 5 42 84' 'stem 1 2 3 4' 'exposed 234 2 1 30' 'lib 7 1' 'exposed var 1 1' 'two vars 500 4' 'two vars 501 4' 'builtin true false ctor 1 2 1 param 13' 'v_namespace_names: OK'; do
  grep -qxF "$want" "$OUT/control_v_namespace_names_test.txt" || ns_bad="$ns_bad NO-CONTROL(the-Zig-run-of-the-names-fixture-lacks:$(echo "$want" | tr ' ' '_'))"
done
for p in bug853_namespace_scope_test v_namespace_scope_test v_namespace_names_test; do
  if [ -f "$WT/test/${p}_prog.v" ]; then
    (cd "$OUT/scratch" && "$V" -gc boehm -enable-globals run "$WT/test/${p}_prog.v" > "$OUT/${p}_boehm_v_out.txt" 2> "$OUT/${p}_boehm_v_err.txt")
    diff -q "$OUT/${p}_boehm_v_out.txt" "$OUT/control_$p.txt" > /dev/null || ns_bad="$ns_bad $p-differs-under-boehm"
  else ns_bad="$ns_bad $p-not-emitted"; fi
done
if [ -f "$WT/test/v_namespace_scope_test_prog.v" ]; then
  # a name the file and a namespace both declare carries its stem; an inner namespace is said by its path
  grep -q '^fn sea_helper() i64' "$WT/test/v_namespace_scope_test_prog.v" || ns_bad="$ns_bad no-fn-sea_helper"
  grep -qF '// -- namespace Outer.Inner.Deep (' "$WT/test/v_namespace_scope_test_prog.v" || ns_bad="$ns_bad the-inner-namespace-is-not-said-by-its-path"
fi
cat > "$OUT/ns_ahead.zbr" <<'ZBR'
# Namespace shapes the V route emits and the Zig route does not build yet (2026-12-02: an
# interface and an enum declared in a namespace, a namespaced class's statics named through
# the namespace, a two-field struct built through it, the type as a generic argument, a
# defaulted parameter). The expected lines are written by hand below, in v_check's row.

namespace Geo
    var scale: int = 3

    interface Shape
        def area(): int

    class Sq implements Shape
        var w: int
        static var made: int = 0
        cue init(w: int)
            .w = w
            Sq.made = Sq.made + 1
        def area(): int
            return .w * .w * scale
        static def howMany(): int
            return made

    enum Color
        red
        green

    struct Pt
        var x: int
        var y: int
        def sum(): int
            return .x + .y

    def total(shapes: List(Shape)): int
        var t: int = 0
        for sh in shapes
            t += sh.area()
        return t

    def name(c: Color): str
        branch c
            on Color.red
                return "red"
            on Color.green
                return "green"

    def scaled(w: int = 5): int
        return w * scale

def main()
    var shapes = List(Geo.Shape)()
    shapes.add(Geo.Sq(2))
    shapes.add(Geo.Sq(3))
    print("total ${Geo.total(shapes)}")
    print("statics ${Geo.Sq.howMany()} ${Geo.Sq.made}")
    print("enum ${Geo.name(Geo.Color.green)} ${Geo.name(Geo.Color.red)}")
    var p: Geo.Pt = Geo.Pt(3, 4)
    var ps = List(Geo.Pt)()
    ps.add(p)
    ps.add(Geo.Pt(10, 20))
    print("struct ${p.sum()} ${ps.at(1).sum()} ${ps.count()}")
    print("default ${Geo.scaled()} ${Geo.scaled(2)}")
    print("ns_ahead: OK")
ZBR
cat > "$OUT/ns_ahead_expected.txt" <<'TXT'
total 39
statics 2 2
enum green red
struct 7 30 2
default 15 6
ns_ahead: OK
TXT
rm -f "$OUT/ns_ahead.v"
(cd "$OUT" && "$ZEBRA" ns_ahead.zbr > ns_ahead_zig_out.txt 2> ns_ahead_zig_err.txt); nazrc=$?
(cd "$OUT" && "$ZEBRA" --target v ns_ahead.zbr > ns_ahead_emit.txt 2>&1); naerc=$?
ns_zig_note="the Zig route does not build it yet"
if [ "$nazrc" = 0 ]; then
  # the day the Zig route builds it, its run is the control (and the shapes can move into the fixture)
  ns_zig_note="the Zig route builds it now and agrees: move its shapes into test/v_namespace_scope_test.zbr"
  diff -q "$OUT/ns_ahead_zig_out.txt" "$OUT/ns_ahead_expected.txt" > /dev/null || ns_bad="$ns_bad the-Zig-route-builds-ns_ahead-and-prints-other-lines-than-the-hand-written($(diff "$OUT/ns_ahead_zig_out.txt" "$OUT/ns_ahead_expected.txt" | sed -n 2p | cut -c1-80 | tr ' ' '_'))"
fi
if [ "$naerc" != 0 ] || [ ! -f "$OUT/ns_ahead.v" ]; then ns_bad="$ns_bad ns_ahead-not-emitted($(tail -1 "$OUT/ns_ahead_emit.txt" | cut -c1-120 | tr ' ' '_'))"
else
  for gc in none boehm; do
    (cd "$OUT/scratch" && "$V" -gc $gc -enable-globals run "$OUT/ns_ahead.v" > "$OUT/ns_ahead_${gc}_v_out.txt" 2> "$OUT/ns_ahead_${gc}_v_err.txt")
    diff -q "$OUT/ns_ahead_${gc}_v_out.txt" "$OUT/ns_ahead_expected.txt" > /dev/null || ns_bad="$ns_bad ns_ahead-$gc-is-not-the-hand-written-lines($(head -1 "$OUT/ns_ahead_${gc}_v_out.txt" | cut -c1-60 | tr ' ' '_')$(grep -m1 -E 'error|panic' "$OUT/ns_ahead_${gc}_v_err.txt" | cut -c1-100 | tr ' ' '_'))"
  done
fi
cat > "$OUT/ns_clash_type.zbr" <<'ZBR'
# A namespace's type that shares its name with a top-level type: this route writes a type
# under its own name, so it is refused by name. (Neither -c nor the Zig route keeps the two
# apart yet either: reported 2026-12-02.)

struct Pt
    var x: int

namespace Geo
    struct Pt
        var x: int
        var y: int
    def origin(): Pt
        return Pt(0, 0)

def main()
    print(Pt(1).x + Geo.origin().x)
ZBR
cat > "$OUT/ns_clash_stem.zbr" <<'ZBR'
# Two namespaces this route would write under one name (`OuterInner`): refused by name.

namespace Outer
    namespace Inner
        def get(): int
            return 1

namespace OuterInner
    def get(): int
        return 2

def main()
    print(Outer.Inner.get() + OuterInner.get())
ZBR
rm -f "$OUT/ns_clash_type.v" "$OUT/ns_clash_stem.v"
(cd "$OUT" && "$ZEBRA" --target v ns_clash_type.zbr > ns_clash_type_emit.txt 2>&1); nctrc=$?
{ [ "$nctrc" = 1 ] && [ ! -f "$OUT/ns_clash_type.v" ] && refusal_lines "$OUT/ns_clash_type_emit.txt" | grep -qF 'namespace Geo: its type `Pt` shares its name with another type of the program'; } || ns_bad="$ns_bad a-namespace-type-named-like-another-type-is-not-refused-by-name(exit-$nctrc)"
(cd "$OUT" && "$ZEBRA" ns_clash_stem.zbr > ns_clash_stem_zig_out.txt 2> ns_clash_stem_zig_err.txt)
grep -qxF '3' "$OUT/ns_clash_stem_zig_out.txt" || ns_bad="$ns_bad NO-CONTROL(the-Zig-route-does-not-run-the-two-namespaces-of-one-stem)"
(cd "$OUT" && "$ZEBRA" --target v ns_clash_stem.zbr > ns_clash_stem_emit.txt 2>&1); ncsrc=$?
{ [ "$ncsrc" = 1 ] && [ ! -f "$OUT/ns_clash_stem.v" ] && refusal_lines "$OUT/ns_clash_stem_emit.txt" | grep -qF 'namespace OuterInner: a module or another namespace of the program is already written as `OuterInner`'; } || ns_bad="$ns_bad two-namespaces-of-one-stem-are-not-refused-by-name(exit-$ncsrc)"
# two defs under one V name (each contested, so each prefixed: `outer` + `inner_get`, `outer_inner` + `get`)
printf 'def innerGet(): int\n    return 1\n\ndef get(): int\n    return 2\n\nnamespace Outer\n    def innerGet(): int\n        return 10\n\n    namespace Inner\n        def get(): int\n            return 20\n\ndef main()\n    print("${innerGet()} ${get()} ${Outer.innerGet()} ${Outer.Inner.get()}")\n' > "$OUT/ns_clash_def.zbr"
printf 'namespace App\n    def main(): int\n        return 5\n\ndef main()\n    print(App.main())\n' > "$OUT/ns_main.zbr"
rm -f "$OUT/ns_clash_def.v" "$OUT/ns_main.v"
(cd "$OUT" && "$ZEBRA" ns_clash_def.zbr > ns_clash_def_zig_out.txt 2> ns_clash_def_zig_err.txt)
grep -qxF '1 2 10 20' "$OUT/ns_clash_def_zig_out.txt" || ns_bad="$ns_bad NO-CONTROL(the-Zig-route-does-not-run-the-two-defs-of-one-V-name)"
(cd "$OUT" && "$ZEBRA" --target v ns_clash_def.zbr > ns_clash_def_emit.txt 2>&1); ncdrc=$?
{ [ "$ncdrc" = 1 ] && [ ! -f "$OUT/ns_clash_def.v" ] && refusal_lines "$OUT/ns_clash_def_emit.txt" | grep -qF 'the def Outer.innerGet and the def Outer.Inner.get are both written `outer_inner_get` on this route'; } || ns_bad="$ns_bad two-defs-of-one-V-name-are-not-refused-by-name(exit-$ncdrc)"
# two VARS under one V name: V takes the second __global without a word, so until 2026-12-02
# this program printed `1 2 300 300 300` / `301 301` under "nothing refused"
printf 'var k: int = 1\nvar innerK: int = 2\n\nnamespace Outer\n    var innerK: int = 20\n    namespace Inner\n        var k: int = 300\n        def get(): int\n            return k\n\ndef main()\n    print("${k} ${innerK} ${Outer.innerK} ${Outer.Inner.k} ${Outer.Inner.get()}")\n    Outer.innerK += 1\n    print("${Outer.innerK} ${Outer.Inner.k}")\n' > "$OUT/ns_clash_var.zbr"
rm -f "$OUT/ns_clash_var.v"
(cd "$OUT" && "$ZEBRA" ns_clash_var.zbr > ns_clash_var_zig_out.txt 2> ns_clash_var_zig_err.txt)
{ grep -qxF '1 2 20 300 300' "$OUT/ns_clash_var_zig_out.txt" && grep -qxF '21 300' "$OUT/ns_clash_var_zig_out.txt"; } || ns_bad="$ns_bad NO-CONTROL(the-Zig-route-does-not-run-the-two-vars-of-one-V-name)"
(cd "$OUT" && "$ZEBRA" --target v ns_clash_var.zbr > ns_clash_var_emit.txt 2>&1); ncvrc=$?
{ [ "$ncvrc" = 1 ] && [ ! -f "$OUT/ns_clash_var.v" ] && refusal_lines "$OUT/ns_clash_var_emit.txt" | grep -qF 'the var Outer.innerK and the var Outer.Inner.k are both written `outer_inner_k` on this route'; } || ns_bad="$ns_bad two-vars-of-one-V-name-are-not-refused-by-name(exit-$ncvrc)"
(cd "$OUT" && "$ZEBRA" --target v ns_main.zbr > ns_main_emit.txt 2>&1); nmrc=$?
{ [ "$nmrc" = 1 ] && [ ! -f "$OUT/ns_main.v" ] && refusal_lines "$OUT/ns_main_emit.txt" | grep -qF 'namespace App: a def named `main`'; } || ns_bad="$ns_bad a-namespace-def-named-main-is-not-refused-by-name(exit-$nmrc)"
if [ -n "$ns_bad" ]; then echo "namespace: FAILED --$ns_bad"; fail=1
else echo "namespace: ok -- the Zig route's fixture (17 lines) and this route's attacker ($(wc -l < "$OUT/control_v_namespace_scope_test.txt") lines) as the Zig run's under both collectors; the names fixture (a var, an exposed name, a library's var, a file stem against a namespace's name; the dotted form) the same; six shapes ahead of the Zig route print the lines written by hand ($ns_zig_note); a namespace type named like another type, two namespaces of one stem, two defs and two vars of one V name and a namespace def named main are refused by name"; fi
echo "── a type named with one capital letter is refused by name (BUG-807, vlang/v#33201) ──"
# V keeps a one-capital-letter name for a generic parameter: an enum, a union or an interface
# of such a name it refuses itself; a struct or a class it takes, and builds no specialization
# of a generic function whose parameter has the name when the call infers it (vlang/v#33201)
# -- which is how this route calls its runtime. Until 2026-12-02 the fixture was emitted
# without a word and failed in the C compiler. Held: the five refusals by name and no sixth
# (`struct S`: no generic of the runtime is written over S, and V takes it); the same file
# with the five names lengthened, as its own Zig run under both collectors; the emitter's
# list of letters against the letters of the runtime's generic FUNCTIONS (K, T, V: the fault
# is in a function's inferred call), beside its list of the letters only the runtime's tuples
# carry (A, B, D: V reads a type of the name where the generic struct's parameter stands,
# vlang/v#33210) -- a struct, class or sig of either list is refused. And NOTES, never failures: whether this V
# still refuses a one-letter enum, and whether #33201 still reproduces -- the day either
# builds, the row's line says which refusal can be looked at again. Also held (the adversarial
# pass of 2026-12-02): a `sig` over one of the runtime's letters, and a type of any kind named
# without a capital first, which Zebra takes and V does not.
rows=$((rows + 1)); tl_bad=""; tl_note=""
cp "$WT/test/bug807_v_type_letter_test.zbr" "$OUT/tl.zbr"; rm -f "$OUT/tl.v"
(cd "$OUT" && "$ZEBRA" tl.zbr > tl_zig_out.txt 2> tl_zig_err.txt)
grep -qxF 'bug807: OK' "$OUT/tl_zig_out.txt" || tl_bad="$tl_bad NO-CONTROL(the-Zig-route-does-not-run-the-fixture)"
(cd "$OUT" && "$ZEBRA" --target v tl.zbr > tl_emit.txt 2>&1); tlrc=$?
{ [ "$tlrc" = 1 ] && [ ! -f "$OUT/tl.v" ]; } || tl_bad="$tl_bad the-fixture-is-not-refused(exit-$tlrc)"
for want in 'struct T: a name the runtime of this route' 'class K: a name the runtime of this route' 'enum E: a name of one capital letter' 'union U: a name of one capital letter' 'interface I: a name of one capital letter'; do
  refusal_lines "$OUT/tl_emit.txt" | grep -qF "$want" || tl_bad="$tl_bad not-refused-by-name:$(echo "$want" | cut -d: -f1 | tr ' ' '_')"
done
refusal_lines "$OUT/tl_emit.txt" | grep -qF 'vlang/v#33201' || tl_bad="$tl_bad the-refusal-does-not-name-the-V-issue"
tln=$(refusal_lines "$OUT/tl_emit.txt" | wc -l | tr -d ' ')
[ "$tln" = 5 ] || tl_bad="$tl_bad $tln-refusals-where-five-are-owed(struct-S-is-not-one)"
sed -E 's/\bT\b/Tee/g; s/\bK\b/Kay/g; s/\bE\b/Eee/g; s/\bU\b/Uuu/g; s/\bI\b/Iii/g' "$OUT/tl.zbr" > "$OUT/tl_long.zbr"
{ grep -q '^struct Tee$' "$OUT/tl_long.zbr" && grep -q '^interface Iii$' "$OUT/tl_long.zbr" && grep -q '^struct S$' "$OUT/tl_long.zbr"; } || tl_bad="$tl_bad the-sed-did-not-lengthen-the-names"
compare tl_long "$OUT" tl_long.zbr "$OUT/control_tl_long.txt" "$OUT/tl_long.v"
grep -qxF 'bug807: OK' "$OUT/control_tl_long.txt" || tl_bad="$tl_bad NO-CONTROL(the-lengthened-file-does-not-run-on-the-Zig-route)"
if [ -f "$OUT/tl_long.v" ]; then
  (cd "$OUT/scratch" && "$V" -gc boehm -enable-globals run "$OUT/tl_long.v" > "$OUT/tl_long_boehm_v_out.txt" 2> "$OUT/tl_long_boehm_v_err.txt")
  diff -q "$OUT/tl_long_boehm_v_out.txt" "$OUT/control_tl_long.txt" > /dev/null || tl_bad="$tl_bad the-lengthened-file-differs-under-boehm"
else tl_bad="$tl_bad the-lengthened-file-is-not-emitted"; fi
# the emitter's letters against the runtime's own text: the letters of its generic FUNCTIONS
# (a method's too). The letters only a generic struct carries are held apart, and must build.
rt_letters=$(LC_ALL=C grep -oE '^(pub )?fn (\([^)]*\) )?[a-z_0-9]+\[[A-Z](, [A-Z])*\]' "$WT/selfhost/zebra_rt.v" | grep -oE '\[[A-Z, ]+\]$' | tr -d '[], ' | fold -w1 | LC_ALL=C sort -u | tr -d '\n')
all_letters=$(LC_ALL=C grep -oE '\[[A-Z](, [A-Z])*\]' "$WT/selfhost/zebra_rt.v" | tr -d '[], ' | fold -w1 | LC_ALL=C sort -u | tr -d '\n')
em_letters=$(grep -A1 '^def runtimeGenericLetters' "$WT/selfhost/CodeGenV.zbr" | grep -oE '"[A-Z]+"' | tr -d '"')
{ [ -n "$rt_letters" ] && [ "$rt_letters" = "$em_letters" ]; } || tl_bad="$tl_bad the-emitter-holds-the-letters-[$em_letters]-and-zebra_rt.v's-generic-functions-are-written-over-[$rt_letters]"
[ "$all_letters" = "ABDGHKTV" ] || tl_bad="$tl_bad zebra_rt.v-writes-generics-over-[$all_letters]-where-the-row-knows-ABDGHKTV(put-the-new-letter-in-tl_abd-or-in-the-emitter's-list)"
# `struct A`, `class B`, `struct D`, and `struct G`, `struct H` since tuples of four and five
# (2026-12-23) (the letters of the runtime's TUPLES): refused by name. V
# reads a type of the name where the generic struct's parameter stands (vlang/v#33210), so
# beside them a tuple of OTHER types fails where an element is used by its type: `print(q.0)`
# was a C error under "nothing refused". (2026-12-02: these three were let through for a
# day's build on a matrix of 120 programs that never printed such an element; this is the
# program that matrix lacked.) Held: the three refusals, and the same file with the three
# names lengthened as its Zig run's under both collectors -- the names are all that is wrong.
tp_letters=$(grep -A1 '^def runtimeTupleLetters' "$WT/selfhost/CodeGenV.zbr" | grep -oE '"[A-Z]+"' | tr -d '"')
[ "$(printf '%s%s' "$em_letters" "$tp_letters" | fold -w1 | LC_ALL=C sort -u | tr -d '\n')" = "$all_letters" ] || tl_bad="$tl_bad the-emitter's-two-lists-[$em_letters]+[$tp_letters]-are-not-the-runtime's-letters-[$all_letters]"
cat > "$OUT/tl_abd.zbr" <<'ZBR'
struct A
    var n: int

class B
    var n: int
    cue init(n: int)
        .n = n

struct D
    var n: int

struct G
    var n: int

struct H
    var n: int

def other(): (int, str)
    return (4, "x")

def other3(): (str, float, int)
    return ("y", 1.5, 6)

def twice(n: int): int
    return n * 2

def shout(s: str): str
    return s + "!"

def main()
    var a = A(1)
    var b = B(2)
    var d = D(3)
    var g4 = G(4)
    var h5 = H(5)
    var q = other()
    var r = other3()
    print(q.0)
    print(q.1)
    print(r.2)
    var xs = List(int)()
    xs.add(q.0)
    xs.add(r.2)
    var ss = [q.1, r.0]
    var o: int? = q.0
    var os: str? = q.1
    var m = HashMap(str, int)()
    m.set(q.1, q.0)
    print("l ${xs} ${ss} ${xs.contains(q.0)} ${ss.contains(q.1)}")
    print("c ${twice(q.0)} ${shout(q.1)} ${q.0.toString()} ${q.1.len} ${q.0 == 4} ${q.1 == "x"} ${r.1 > 1.0}")
    print("o ${o orelse 0} ${os orelse "none"} ${m.get("x") orelse 0}")
    var f = q.0
    var g = q.1
    var h = r.2
    print(f)
    print(g)
    print(h)
    print("k ${a.n} ${b.n} ${d.n} ${g4.n} ${h5.n}")
ZBR
rm -f "$OUT/tl_abd.v"
(cd "$OUT" && "$ZEBRA" --target v tl_abd.zbr > tl_abd_emit.txt 2>&1); tlbrc=$?
tlbn=$(refusal_lines "$OUT/tl_abd_emit.txt" | grep -cF 'a name the runtime of this route writes a parameter of its tuples under')
{ [ "$tlbrc" = 1 ] && [ ! -f "$OUT/tl_abd.v" ] && [ "$tlbn" = 5 ] && [ "$(refusal_lines "$OUT/tl_abd_emit.txt" | wc -l | tr -d ' ')" = 5 ] && refusal_lines "$OUT/tl_abd_emit.txt" | grep -qF 'struct A: ' && refusal_lines "$OUT/tl_abd_emit.txt" | grep -qF 'class B: ' && refusal_lines "$OUT/tl_abd_emit.txt" | grep -qF 'struct D: ' && refusal_lines "$OUT/tl_abd_emit.txt" | grep -qF 'struct G: ' && refusal_lines "$OUT/tl_abd_emit.txt" | grep -qF 'struct H: '; } || tl_bad="$tl_bad struct-A-class-B-struct-D-are-not-refused-by-name(exit-$tlbrc,$tlbn-of-3)"
refusal_lines "$OUT/tl_abd_emit.txt" | grep -qF 'vlang/v#33210' || tl_bad="$tl_bad the-tuple-letter-refusal-does-not-name-the-V-issue"
sed -E 's/\bA\b/Aaa/g; s/\bB\b/Bee/g; s/\bD\b/Dee/g; s/\bG\b/Gee/g; s/\bH\b/Hee/g' "$OUT/tl_abd.zbr" > "$OUT/tl_abd_long.zbr"
{ grep -q '^struct Aaa$' "$OUT/tl_abd_long.zbr" && grep -q '^class Bee$' "$OUT/tl_abd_long.zbr" && grep -q '^struct Dee$' "$OUT/tl_abd_long.zbr" && grep -q '^struct Gee$' "$OUT/tl_abd_long.zbr" && grep -q '^struct Hee$' "$OUT/tl_abd_long.zbr"; } || tl_bad="$tl_bad the-sed-did-not-lengthen-A-B-D"
compare tl_abd_long "$OUT" tl_abd_long.zbr "$OUT/control_tl_abd_long.txt" "$OUT/tl_abd_long.v"
printf '4\nx\n6\nl [4, 6] ["x", "y"] true true\nc 8 x! 4 1 true true true\no 4 x 4\n4\nx\n6\nk 1 2 3 4 5\n' > "$OUT/tl_abd_want.txt"
diff -q "$OUT/control_tl_abd_long.txt" "$OUT/tl_abd_want.txt" > /dev/null 2>&1 || tl_bad="$tl_bad NO-CONTROL(the-Zig-route-does-not-print-the-ten-lines-of-the-lengthened-A-B-D-file)"
if [ -f "$OUT/tl_abd_long.v" ]; then
  (cd "$OUT/scratch" && "$V" -gc boehm -enable-globals run "$OUT/tl_abd_long.v" > "$OUT/tl_abd_long_boehm_v_out.txt" 2> "$OUT/tl_abd_long_boehm_v_err.txt")
  diff -q "$OUT/tl_abd_long_boehm_v_out.txt" "$OUT/tl_abd_want.txt" > /dev/null || tl_bad="$tl_bad the-lengthened-A-B-D-file-differs-under-boehm"
  diff -q "$OUT/tl_abd_long_v_out.txt" "$OUT/tl_abd_want.txt" > /dev/null 2>&1 || tl_bad="$tl_bad the-lengthened-A-B-D-file-does-not-print-its-ten-lines"
else tl_bad="$tl_bad the-lengthened-A-B-D-file-is-not-emitted"; fi
# ... and a SIG of a tuple's letter the same: a V alias is read where the parameter stands
# (`sig A` beside a `(int, str)`: `t.0` printed as `fn (i64) i64`, silently)
printf 'sig A(x: int): int\nsig B(x: int): int\nsig D(x: int): int\n\ndef pair(): (int, str)\n    return (4, "x")\n\ndef run(f: A, g: B, h: D): int\n    return f(1) + g(2) + h(3)\n\ndef main()\n    var f: A = def(x: int): int = x + 1\n    var g: B = def(x: int): int = x + 1\n    var h: D = def(x: int): int = x + 1\n    var t = pair()\n    print("sigabd ${run(f, g, h)} ${t.0} ${t.1}")\n' > "$OUT/tl_sigabd.zbr"
rm -f "$OUT/tl_sigabd.v"
(cd "$OUT" && "$ZEBRA" tl_sigabd.zbr > tl_sigabd_zig_out.txt 2> tl_sigabd_zig_err.txt)
grep -qxF 'sigabd 9 4 x' "$OUT/tl_sigabd_zig_out.txt" || tl_bad="$tl_bad NO-CONTROL(the-Zig-route-does-not-run-the-sig-A-B-D-file)"
(cd "$OUT" && "$ZEBRA" --target v tl_sigabd.zbr > tl_sigabd_emit.txt 2>&1); tlarc=$?
tlan=$(refusal_lines "$OUT/tl_sigabd_emit.txt" | grep -cF 'a name the runtime of this route writes a parameter of its tuples under')
{ [ "$tlarc" = 1 ] && [ ! -f "$OUT/tl_sigabd.v" ] && [ "$tlan" = 3 ] && [ "$(refusal_lines "$OUT/tl_sigabd_emit.txt" | wc -l | tr -d ' ')" = 3 ]; } || tl_bad="$tl_bad sig-A-B-D-are-not-refused-by-name(exit-$tlarc,$tlan-of-3)"
# what V itself does today, said and never failed on
printf 'struct A {\n\tn int\n}\n\nstruct Box[A] {\n\tv A\n}\n\nfn main() {\n\tb := Box[f64]{\n\t\tv: 4.5\n\t}\n\tprintln(b.v)\n}\n' > "$OUT/tl_v_33210s.v"
if (cd "$OUT/scratch" && "$V" -gc none run "$OUT/tl_v_33210s.v" > "$OUT/tl_v_33210s_out.txt" 2>&1) && grep -qxF '4.5' "$OUT/tl_v_33210s_out.txt"; then tl_note="$tl_note; NOTE: vlang/v#33210's struct case no longer reproduces under this V -- the refusal of a struct or class named A, B or D can be looked at again"; fi
printf 'type A = int\n\nstruct Box[A] {\n\tv A\n}\n\nfn main() {\n\tb := Box[f64]{\n\t\tv: 4.5\n\t}\n\tprintln(b.v)\n}\n' > "$OUT/tl_v_33210a.v"
if (cd "$OUT/scratch" && "$V" -gc none run "$OUT/tl_v_33210a.v" > "$OUT/tl_v_33210a_out.txt" 2>&1) && grep -qxF '4.5' "$OUT/tl_v_33210a_out.txt"; then tl_note="$tl_note; NOTE: vlang/v#33210's alias case no longer reproduces under this V -- the refusal of a sig named A, B or D can be looked at again"; fi
printf 'enum E {\n\ta\n}\n\nfn main() {\n\tprintln(E.a)\n}\n' > "$OUT/tl_v_enum.v"
if (cd "$OUT/scratch" && "$V" -gc none run "$OUT/tl_v_enum.v" > "$OUT/tl_v_enum_out.txt" 2>&1); then tl_note="$tl_note; NOTE: this V builds a one-letter enum -- the refusal of enum, union and interface can be looked at again"; fi
printf 'struct T {\n\tx int\n}\n\nfn id[T](x T) T {\n\treturn x\n}\n\nfn main() {\n\ta := id(T{\n\t\tx: 3\n\t})\n\tprintln(a.x)\n}\n' > "$OUT/tl_v_33201.v"
if (cd "$OUT/scratch" && "$V" -gc none run "$OUT/tl_v_33201.v" > "$OUT/tl_v_33201_out.txt" 2>&1); then tl_note="$tl_note; NOTE: vlang/v#33201 no longer reproduces under this V -- the refusal of a struct or class named over the runtime's letters can be lifted"; fi
# a sig is a type too (`sig T`: V's "cannot use `f64` as `fn (i64) i64`" inside the runtime;
# `sig K`: a C error) -- refused over the runtime's letters, built over any other
printf 'sig T(x: int): int\nsig K(x: int): int\n\ndef run(f: T, g: K): int\n    return f(1) + g(2)\n\ndef main()\n    var f: T = def(x: int): int = x + 1\n    var g: K = def(x: int): int = x * 2\n    print("sig ${run(f, g)}")\n' > "$OUT/tl_sig.zbr"
rm -f "$OUT/tl_sig.v"
(cd "$OUT" && "$ZEBRA" tl_sig.zbr > tl_sig_zig_out.txt 2> tl_sig_zig_err.txt)
grep -qxF 'sig 6' "$OUT/tl_sig_zig_out.txt" || tl_bad="$tl_bad NO-CONTROL(the-Zig-route-does-not-run-the-sig-file)"
(cd "$OUT" && "$ZEBRA" --target v tl_sig.zbr > tl_sig_emit.txt 2>&1); tlsrc=$?
tlsn=$(refusal_lines "$OUT/tl_sig_emit.txt" | wc -l | tr -d ' ')
{ [ "$tlsrc" = 1 ] && [ ! -f "$OUT/tl_sig.v" ] && [ "$tlsn" = 2 ] && refusal_lines "$OUT/tl_sig_emit.txt" | grep -qF 'sig T: a name the runtime of this route' && refusal_lines "$OUT/tl_sig_emit.txt" | grep -qF 'sig K: a name the runtime of this route'; } || tl_bad="$tl_bad sig-T-and-sig-K-are-not-refused-by-name(exit-$tlsrc,$tlsn-refusals)"
# (`sig C`: V keeps `C` for its C namespace where a type is declared -- "expected name")
sed -E 's/\bT\b/C/g; s/\bK\b/J/g' "$OUT/tl_sig.zbr" > "$OUT/tl_sigc.zbr"
rm -f "$OUT/tl_sigc.v"
(cd "$OUT" && "$ZEBRA" --target v tl_sigc.zbr > tl_sigc_emit.txt 2>&1); tlcrc=$?
{ [ "$tlcrc" = 1 ] && [ ! -f "$OUT/tl_sigc.v" ] && [ "$(refusal_lines "$OUT/tl_sigc_emit.txt" | wc -l | tr -d ' ')" = 1 ] && refusal_lines "$OUT/tl_sigc_emit.txt" | grep -qF 'sig C: the name V keeps for its C namespace'; } || tl_bad="$tl_bad sig-C-is-not-refused-by-name(exit-$tlcrc)"
sed -E 's/\bT\b/F/g; s/\bK\b/J/g' "$OUT/tl_sig.zbr" > "$OUT/tl_sigf.zbr"   # (J: G became a tuple's letter on 2026-12-23)
compare tl_sigf "$OUT" tl_sigf.zbr "$OUT/control_tl_sigf.txt" "$OUT/tl_sigf.v"
grep -qxF 'sig 6' "$OUT/control_tl_sigf.txt" || tl_bad="$tl_bad NO-CONTROL(sig-F-and-sig-J-do-not-run-on-the-Zig-route)"
# ... and V takes a type's name only with a capital first, where Zebra takes any: refused by
# name for every kind V writes a type for (a `type n = int` is written away, and builds)
printf 'enum tone\n    low\n    high\n\nstruct pt\n    var n: int = 1\n\nclass box\n    var n: int\n    cue init()\n        .n = 2\n\ninterface shape\n    def area(): int\n\nunion val\n    num: int\n    word: str\n\nsig fn1(x: int): int\n\ntype n = int\n\ndef main()\n    var p = pt()\n    var b = box()\n    var k: n = 3\n    var v = val.num(4)\n    var f: fn1 = def(x: int): int = x + 1\n    branch v\n        on val.num as i\n            print("lower ${p.n} ${b.n} ${k} ${i} ${f(4)} ${tone.low == tone.low}")\n        else\n            print("else")\n' > "$OUT/tl_lower.zbr"
rm -f "$OUT/tl_lower.v"
(cd "$OUT" && "$ZEBRA" tl_lower.zbr > tl_lower_zig_out.txt 2> tl_lower_zig_err.txt)
grep -qxF 'lower 1 2 3 4 5 true' "$OUT/tl_lower_zig_out.txt" || tl_bad="$tl_bad NO-CONTROL(the-Zig-route-does-not-run-the-lowercase-file:$(grep -m1 -oE 'error: .*' "$OUT/tl_lower_zig_err.txt" | cut -c1-60 | tr ' ' '_'))"
(cd "$OUT" && "$ZEBRA" --target v tl_lower.zbr > tl_lower_emit.txt 2>&1); tllrc=$?
tlln=$(refusal_lines "$OUT/tl_lower_emit.txt" | grep -cF 'a type name that does not begin with a capital letter')
{ [ "$tllrc" = 1 ] && [ ! -f "$OUT/tl_lower.v" ] && [ "$tlln" = 6 ] && [ "$(refusal_lines "$OUT/tl_lower_emit.txt" | wc -l | tr -d ' ')" = 6 ]; } || tl_bad="$tl_bad the-six-lowercase-types-are-not-refused-by-name(exit-$tllrc,$tlln-of-6)"
if [ -n "$tl_bad" ]; then echo "type-letter: FAILED --$tl_bad"; fail=1
else echo "type-letter: ok -- struct T, class K, enum E, union U and interface I are refused by name (five, and not struct S); the same file with the names lengthened is its Zig run's under both collectors; sig T, sig K and sig C are refused and sig F, sig J build; struct A, class B, struct D, struct G, struct H and sig A, sig B, sig D (the letters of the runtime's tuples, vlang/v#33210) are refused by name, and the struct file with the five names lengthened prints its ten lines under both collectors; six types named without a capital first are refused by name (an alias is not); the emitter's letters [$em_letters] are the runtime's$tl_note"; fi
echo "── a default argument is written in its DECLARATION's scope (the ruling of 2026-12-02; this route's half) ──"
# A default is part of the signature: its names are the declaration's -- the callee's module (a
# namespace's own), its class's statics -- never the caller's. It is written at the call, and
# until 2026-12-02 it was written in the CALLER's scope on both routes: `def byScale(w: int =
# scale)` beside a module `scale` of 100, called from a def with a local `scale` of 7, got 7.
# This route now renders a default by an emitter that stands where the declaration stands.
# The program below has a local, a field, a parameter and a module var of the caller under
# every name a default reads; each line is worked by hand (100 is the declaring module's
# scale, 3 the namespace's unit, 4 the library's rate). The Zig route's half of the ruling is
# open, so its run is no control here: the row SAYS what the Zig route does with the program
# and never fails on it, and the day it prints these lines the program belongs in a fixture of
# both routes. The POSITION stays the caller's: a default in a `while` condition is read on
# every turn (`while 3`: the first cut hoisted its line out of the loop and the loop ran to its
# guard), and a caller's local that lives in a cell is the caller's (`cell`: the first cut wrote
# the module var's read as the cell's). The RECEIVER is the type's: an instance method's
# default names its fields and methods, and from a method of the same type on its own `this`
# the text is right (`receiver`: `.grow()` and `grow()` with `by: int = .step`, a bare field
# past a module var of its name, a bare method). Everything else a call cannot give a default
# is refused once, by name, and never by reading the rendered text: the receiver on another
# value (V said "undefined ident: `self`", or read the CALLER's field of the name from a method
# of another type, without a word); a parameter of the same def; a caller's local of a name the
# default's text would meet; a default that comes back to itself; the shared `.name` entry of a
# method when the receiver's type is not known and two types' defaults differ (a Dog's `grow()`
# was filled with Cat's). And what looks like one of these and is none runs: a module var named
# `self`, a lambda local the emitter renamed beside the def a default calls, a typed receiver.
# The second adversarial pass added: a CALL of a parameter is naming it (`n: int = h(1)` called
# the module's `h`); a struct field's initializer that names a sibling field is refused in the
# program's words (it said "the parameter h of new_box"); an inner default's receiver is the
# inner's refusal alone (the outer def was refused beside it, for a receiver it never named); a
# constructor's body has a `this` (`.n = .grow()` was refused as "another value"); a default is
# an ARGUMENT, converted into its parameter's type as a written one is (a struct default at an
# interface parameter was passed uncopied and the module's struct changed; an int default at a
# float parameter was V's "cannot use i64 as f64"); and a `this`-rooted chain is typed by its
# own object (`.k.pet.grow()` took the default of the ENCLOSING class's `pet`).
rows=$((rows + 1)); ds_bad=""; ds_zig_note=""
rm -rf "$OUT/ds"; mkdir -p "$OUT/ds"
cat > "$OUT/ds/ds.zbr" <<'ZBR'
use ds_lib exposing priced, taxed

var scale: int = 100
var unit: int = 900
var rate: int = 9000

def base(): int
    return 40

def byScale(w: int = scale): int
    return w

def plus(n: int = base() + 2): int
    return n

def mix(a: int, b: int = scale, c: int = 2): int
    return a + b + c

def lit(a: int = 3, s: str = "s", ok: bool = true): str
    return "${a} ${s} ${ok}"

namespace Geo
    var unit: int = 3
    def side(n: int = unit): int
        return n
    def twice(n: int = side() * 2): int
        return n

class Box
    static var made: int = 5
    var n: int
    cue init(n0: int = scale)
        .n = n0
    static def bump(by: int = made): int
        return by + 1
    def grow(by: int = scale): int
        return .n + by

struct Rgb
    var r: int = scale
    var g: int = 2

class Caller
    var scale: int
    var unit: int
    cue init()
        .scale = 55
        .unit = 66
    def run(): str
        return "${byScale()} ${Geo.side()} ${mix(1)} ${Box().n}"

def viaParam(scale: int): int
    return byScale() + scale

def filled(xs: List(int), extra: int): int
    xs.add(4)
    return xs.count() + extra

def size(n: int = filled(List(int)(), scale)): int
    return n

def both(a: int = filled(List(int)(), 1), b: int = filled(List(int)(), 2)): int
    return a * 10 + b

var tick: int = 60

def byTick(t: int = tick): int
    return t

class Node
    var val: int
    cue init(v: int)
        .val = v

var cur: Node? = Node(3)

def valOf(n: int = cur?.val orelse 0): int
    return n

class Tank
    var step: int
    var n: int
    var scale: int
    cue init(s: int)
        .step = s
        .n = 0
        .scale = 5
    def grow(by: int = .step): int
        .n = .n + by
        return .n
    def twice(): int
        return .grow() + grow()
    def wide(by: int = scale): int
        return by
    def wider(): int
        return .wide() + wide()
    def half(by: int = halfStep()): int
        return by
    def halfStep(): int
        return .step / 2
    def halves(): int
        return .half() + half()

def main()
    var scale = 7
    var unit = 8
    var rate = 9
    var made = 10
    var base = 11
    print("local ${byScale()} ${scale}")
    print("field ${Caller().run()}")
    print("param ${viaParam(1)}")
    print("namespace ${Geo.side()} ${Geo.twice()} ${unit}")
    print("call ${plus()} ${base}")
    print("named ${mix(1)} ${mix(1, c: 5)} ${mix(1, 2)} ${mix(1, b: 20, c: 30)}")
    print("literal ${lit()}")
    print("static ${Box.bump()} ${made}")
    var b = Box()
    print("ctor ${b.n} ${b.grow()} ${Box(1).grow(2)}")
    var c = Rgb()
    var c9 = Rgb(9)
    print("struct ${c.r} ${c.g} ${c9.r}")
    print("module ${priced(10)} ${ds_lib.priced(10)} ${taxed(100)} ${rate}")
    print("temporary ${size()} ${size(9)} ${both()} ${both(1)}")
    var steps = 0
    while valOf() > 0 and steps < 10
        steps = steps + 1
        if cur as nd
            if nd.val > 1
                cur = Node(nd.val - 1)
            else
                cur = nil
    print("while ${steps}")
    var tick = 1
    var bump = def(): int
        tick = tick + 1
        return tick
    print("cell ${bump()} ${byTick()} ${tick}")
    var tk = Tank(4)
    print("receiver ${tk.twice()} ${tk.wider()} ${tk.halves()}")
    print("default_scope: OK")
ZBR
cat > "$OUT/ds/ds_lib.zbr" <<'ZBR'
var rate: int = 4

def half(n: int): int
    return n / 2

def priced(n: int, r: int = rate): int
    return n * r

def taxed(n: int, t: int = half(rate)): int
    return n + t
ZBR
cat > "$OUT/ds_expected.txt" <<'TXT'
local 100 7
field 100 3 103 100
param 101
namespace 3 6 8
call 42 11
named 103 106 5 51
literal 3 s true
static 6 10
ctor 100 200 3
struct 100 2 9
module 40 40 102 9
temporary 101 9 23 13
while 3
cell 2 60 2
receiver 12 10 4
default_scope: OK
TXT
(cd "$OUT/ds" && "$ZEBRA" ds.zbr > "$OUT/ds_zig_out.txt" 2> "$OUT/ds_zig_err.txt"); dszrc=$?
(cd "$OUT/ds" && "$ZEBRA" --target v ds.zbr > "$OUT/ds_emit.txt" 2>&1); dserc=$?
if [ "$dszrc" = 0 ] && [ -s "$OUT/ds_zig_out.txt" ]; then
  if diff -q "$OUT/ds_zig_out.txt" "$OUT/ds_expected.txt" > /dev/null; then ds_zig_note="the Zig route prints the same lines NOW: move the program into a fixture of both routes"
  else ds_zig_note="the Zig route builds the program and prints other lines, its half being open (first: $(diff "$OUT/ds_zig_out.txt" "$OUT/ds_expected.txt" | sed -n 2p | cut -c3-60))"; fi
else ds_zig_note="the Zig route does not build the program yet ($(grep -m1 -oE 'error: .*' "$OUT/ds_zig_err.txt" | cut -c1-70))"; fi
if [ "$dserc" != 0 ] || [ ! -f "$OUT/ds/ds.v" ]; then ds_bad="$ds_bad the-program-is-not-emitted($(tail -1 "$OUT/ds_emit.txt" | cut -c1-120 | tr ' ' '_'))"
else
  for gc in none boehm; do
    (cd "$OUT/scratch" && "$V" -gc $gc -enable-globals run "$OUT/ds/ds.v" > "$OUT/ds_${gc}_v_out.txt" 2> "$OUT/ds_${gc}_v_err.txt")
    diff -q "$OUT/ds_${gc}_v_out.txt" "$OUT/ds_expected.txt" > /dev/null || ds_bad="$ds_bad $gc-is-not-the-hand-worked-lines($(diff "$OUT/ds_${gc}_v_out.txt" "$OUT/ds_expected.txt" | sed -n 2p | cut -c1-60 | tr ' ' '_')$(grep -m1 -E 'error|panic' "$OUT/ds_${gc}_v_err.txt" | cut -c1-100 | tr ' ' '_'))"
  done
fi
# a default that names the receiver: there is none where a default is written
printf 'class Tank\n    var step: int\n    var n: int\n    cue init(s: int)\n        .step = s\n        .n = 0\n    def grow(by: int = .step): int\n        .n = .n + by\n        return .n\n\ndef main()\n    var t = Tank(5)\n    print(t.grow())\n' > "$OUT/ds_recv.zbr"
rm -f "$OUT/ds_recv.v"
(cd "$OUT" && "$ZEBRA" --target v ds_recv.zbr > ds_recv_emit.txt 2>&1); dsrrc=$?
{ [ "$dsrrc" = 1 ] && [ ! -f "$OUT/ds_recv.v" ] && refusal_lines "$OUT/ds_recv_emit.txt" | grep -qF 'the default of the parameter by of' && refusal_lines "$OUT/ds_recv_emit.txt" | grep -qF 'names the receiver'; } || ds_bad="$ds_bad a-default-that-names-the-receiver-is-not-refused-by-name(exit-$dsrrc)"
# ... and the same def called WITH its argument is no refusal: the default is never written
printf 'class Tank\n    var step: int\n    var n: int\n    cue init(s: int)\n        .step = s\n        .n = 0\n    def grow(by: int = .step): int\n        .n = .n + by\n        return .n\n\ndef main()\n    var t = Tank(5)\n    print(t.grow(2))\n' > "$OUT/ds_recv_arg.zbr"
rm -f "$OUT/ds_recv_arg.v"
(cd "$OUT" && "$ZEBRA" --target v ds_recv_arg.zbr > ds_recv_arg_emit.txt 2>&1)
if [ -f "$OUT/ds_recv_arg.v" ]; then
  (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/ds_recv_arg.v" > "$OUT/ds_recv_arg_v_out.txt" 2> "$OUT/ds_recv_arg_v_err.txt")
  [ "$(cat "$OUT/ds_recv_arg_v_out.txt")" = 2 ] || ds_bad="$ds_bad the-def-called-with-its-argument-does-not-print-2"
else ds_bad="$ds_bad the-def-called-with-its-argument-is-refused-too"; fi
# what else a call cannot give a default: each refused ONCE and by name; then the look-alikes
ds_case() {   # ds_case <name> <needle>: $OUT/ds_<name>.zbr is refused, once, by the needle
  rm -f "$OUT/ds_$1.v"
  (cd "$OUT" && "$ZEBRA" --target v "ds_$1.zbr" > "ds_$1_emit.txt" 2>&1); local rc=$?
  local n; n=$(refusal_lines "$OUT/ds_$1_emit.txt" | wc -l | tr -d ' ')
  { [ "$rc" = 1 ] && [ ! -f "$OUT/ds_$1.v" ] && [ "$n" = 1 ] && refusal_lines "$OUT/ds_$1_emit.txt" | grep -qF "$2"; } || ds_bad="$ds_bad $1-is-not-refused-once-by-name(exit-$rc,$n-refusals)"
}
ds_front() {   # ds_front <name> <needle> <line>: the FRONT END refuses $OUT/ds_<name>.zbr -- once, at <line>, by the needle
  # BUG-867 (2026-12-03): a default is resolved where it is declared, so a later or earlier
  # parameter, an unknown name and a default that needs itself are refused before either
  # emitter runs -- `-c` and `--target v` alike, in one error line, and no .v is written.
  # The V route prefixes its line with `zebra --target v: `; `-c` writes it bare. Both are anchored.
  rm -f "$OUT/ds_$1.v"
  (cd "$OUT" && "$ZEBRA" --target v "ds_$1.zbr" > "ds_$1_emit.txt" 2>&1); local rc=$?
  (cd "$OUT" && "$ZEBRA" -c "ds_$1.zbr" > "ds_$1_c.txt" 2>&1); local crc=$?
  local n; n=$(grep -c 'error: ' "$OUT/ds_$1_emit.txt" | tr -d ' ')
  { [ "$rc" = 1 ] && [ "$crc" = 1 ] && [ ! -f "$OUT/ds_$1.v" ] && [ "$n" = 1 ] && grep 'error: ' "$OUT/ds_$1_emit.txt" | grep -qE "^(zebra --target v: )?ds_$1[.]zbr:$3:" && grep 'error: ' "$OUT/ds_$1_c.txt" | grep -qE "^ds_$1[.]zbr:$3:" && grep 'error: ' "$OUT/ds_$1_emit.txt" | grep -qF "$2" && grep 'error: ' "$OUT/ds_$1_c.txt" | grep -qF "$2"; } || ds_bad="$ds_bad $1-is-not-refused-once-by-the-front-end(exit-$rc/-c-$crc,$n-errors:$(grep -m1 'error: ' "$OUT/ds_$1_emit.txt" | cut -c1-90 | tr ' ' '_'))"
}
ds_runs() {   # ds_runs <name> <line>: $OUT/ds_<name>.zbr is emitted whole and prints the line
  rm -f "$OUT/ds_$1.v"
  (cd "$OUT" && "$ZEBRA" --target v "ds_$1.zbr" > "ds_$1_emit.txt" 2>&1)
  if [ -f "$OUT/ds_$1.v" ]; then
    (cd "$OUT/scratch" && "$V" -gc none -enable-globals run "$OUT/ds_$1.v" > "$OUT/ds_$1_v_out.txt" 2> "$OUT/ds_$1_v_err.txt")
    [ "$(cat "$OUT/ds_$1_v_out.txt")" = "$2" ] || ds_bad="$ds_bad $1-does-not-print-its-line($(head -1 "$OUT/ds_$1_v_out.txt" | cut -c1-40 | tr ' ' '_')$(grep -m1 error "$OUT/ds_$1_v_err.txt" | cut -c1-80 | tr ' ' '_'))"
  else ds_bad="$ds_bad $1-is-refused($(refusal_lines "$OUT/ds_$1_emit.txt" | head -1 | cut -c1-80 | tr ' ' '_'))"; fi
}
cat > "$OUT/ds_other.zbr" <<'ZBR'
class Tank
    var step: int
    cue init(s: int)
        .step = s
    def grow(by: int = step): int
        return by

class Pump
    var step: int
    var t: Tank
    cue init()
        .step = 9
        .t = Tank(5)
    def run(): int
        return .t.grow()

def main()
    print(Pump().run())
ZBR
cat > "$OUT/ds_param.zbr" <<'ZBR'
def f(a: int, b: int = a): int
    return a + b

def main()
    var a = 50
    print("earlier ${f(1)} ${a}")
ZBR
cat > "$OUT/ds_outer.zbr" <<'ZBR'
def f(b: int = zz): int
    return b

def main()
    var zz = 50
    print("undef ${f()} ${zz}")
ZBR
cat > "$OUT/ds_outerfn.zbr" <<'ZBR'
def base(): int
    return 40

def plus(n: int = base() + 2): int
    return n

def viaParam(base: int): int
    return plus() + base

def main()
    print("paramfn ${viaParam(1)}")
ZBR
cat > "$OUT/ds_rec.zbr" <<'ZBR'
def a(x: int = b()): int
    return x

def b(y: int = a()): int
    return y

def main()
    print("rec ${a()}")
ZBR
cat > "$OUT/ds_shared.zbr" <<'ZBR'
class Cat
    var n: int
    cue init()
        .n = 1
    def grow(by: int = 5): int
        return .n + by

class Dog
    var n: int
    cue init()
        .n = 1
    def grow(by: int = 50): int
        return .n + by

def main()
    var mk = def(): Dog = Dog()
    print("shared ${mk().grow()}")
ZBR
cat > "$OUT/ds_paramcall.zbr" <<'ZBR'
sig F(x: int): int

def h(x: int): int
    return x + 1000

def f(h: F, n: int = h(1)): int
    return n

def main()
    var dbl = def(x: int): int = x * 2
    print("paramcall ${f(dbl)}")
ZBR
cat > "$OUT/ds_field.zbr" <<'ZBR'
var w: int = 9

struct Box
    var w: int = 2
    var h: int = w + 1

def main()
    var b = Box()
    print("field ${b.w} ${b.h}")
ZBR
cat > "$OUT/ds_inner.zbr" <<'ZBR'
class Dog
    var step: int
    cue init()
        .step = 3
    def grow(by: int = .step): int
        return by + 1

var d0: Dog = Dog()

def f(n: int = d0.grow()): int
    return n

def main()
    print("inner ${f()}")
ZBR
ds_case other 'of Tank.grow (ds_other.zbr:5) names the receiver'
ds_front paramcall 'the default of the parameter n names the parameter h of the same def: not yet supported' 6
ds_case field 'the initializer of the field h of Box (ds_field.zbr:5) names the field w of the same struct'
ds_case inner 'of Dog.grow (ds_inner.zbr:5) names the receiver'
ds_front param 'the default of the parameter b names the parameter a of the same def: not yet supported' 1
ds_front outer "undefined name: 'zz'" 1
ds_case outerfn 'of plus (ds_outerfn.zbr:4) names base, and the def that makes this call has a local of that name'
ds_front rec 'the default of the parameter x of a needs itself' 1
ds_case shared 'of the method grow: Cat, Dog each declare a method of this name'
# Sean's decision of 2026-12-02 on what a declaration's scope holds: the receiver, an EARLIER
# parameter and an EARLIER sibling field are the language's (their refusal here says NOT YET
# SUPPORTED on this route, never that the program is wrong); a LATER parameter or field is
# refused by the language, and never read as the outer name (`scale` read the module's 100).
for nys in recv other inner field; do
  refusal_lines "$OUT/ds_${nys}_emit.txt" | grep -qF 'not yet supported on this route' || ds_bad="$ds_bad the-refusal-of-$nys-does-not-say-not-yet-supported"
done
for nys in param paramcall; do   # the front end's, for both routes (BUG-867)
  grep 'error: ' "$OUT/ds_${nys}_emit.txt" | grep -qF 'not yet supported' || ds_bad="$ds_bad the-refusal-of-$nys-does-not-say-not-yet-supported"
done
printf 'var scale: int = 100\n\ndef f(w: int = scale, scale: int = 5): int\n    return w + scale\n\ndef main()\n    print(f())\n' > "$OUT/ds_later.zbr"
ds_front later 'the default of the parameter w names the parameter scale of the same def, which is not declared before it' 3
printf 'def f(a: int = a): int\n    return a\n\ndef main()\n    print(f())\n' > "$OUT/ds_selfp.zbr"
ds_front selfp 'the default of the parameter a names the parameter a of the same def, which is not declared before it' 1
printf 'var w: int = 100\n\nstruct Box\n    var h: int = w\n    var w: int = 2\n\ndef main()\n    var b = Box()\n    print(b.h + b.w)\n' > "$OUT/ds_fieldlater.zbr"
ds_case fieldlater 'the initializer of the field h of Box (ds_fieldlater.zbr:4) names the field w of the same struct, which is not declared before it'
for fin in later selfp fieldlater; do   # later / selfp are the front end's error line (BUG-867); fieldlater CodeGenV's
  { refusal_lines "$OUT/ds_${fin}_emit.txt"; grep 'error: ' "$OUT/ds_${fin}_emit.txt"; } | grep -qF 'not yet supported' && ds_bad="$ds_bad the-refusal-of-$fin-says-not-yet-supported(it-is-the-language's-refusal)"
done
cat > "$OUT/ds_selfname.zbr" <<'ZBR'
var self: int = 3

def a(n: int = self + 1): int
    return n

def say(s: str = "self.x ${self}"): str
    return s

def main()
    print("selfname ${a()} ${say()} ${self}")
ZBR
cat > "$OUT/ds_lamlocal.zbr" <<'ZBR'
def base(): int
    return 40

def plus(n: int = base() + 2): int
    return n

def main()
    var base = def(): int = 11
    print("lamlocal ${plus()} ${base()}")
ZBR
cat > "$OUT/ds_typed.zbr" <<'ZBR'
class Cat
    static var made: int = 5
    var n: int
    cue init()
        .n = 1
    def grow(by: int = made): int
        return .n + by
    def same(by: int = 2): int
        return .n + by

class Dog
    static var made: int = 50
    var n: int
    cue init()
        .n = 1
    def grow(by: int = made): int
        return .n + by
    def same(by: int = 2): int
        return .n + by

def main()
    var mk = def(): Dog = Dog()
    var d: Dog = mk()
    var c = Cat()
    print("typed ${d.grow()} ${c.grow()} ${mk().same()} ${mk().grow(1)}")
ZBR
cat > "$OUT/ds_ctorself.zbr" <<'ZBR'
var scale: int = 100

class Dog
    var step: int
    var n: int
    cue init(s: int = scale)
        .step = s
        .n = .grow()
    def grow(by: int = .step * 2): int
        return by + 1

def main()
    var scale = 7
    print("ctorself ${Dog().n} ${Dog(4).n} ${scale}")
ZBR
cat > "$OUT/ds_asarg.zbr" <<'ZBR'
interface Animal
    def noise(): int
    def bump()

struct Ant implements Animal
    var n: int = 3
    def noise(): int
        return .n
    def bump()
        .n = .n + 1

var ant: Ant = Ant()
var scale: int = 100

def hearAnt(a: Animal = ant): int
    a.bump()
    return a.noise()

def half(x: float = scale): float
    return x / 2.0

def main()
    print("asarg ${hearAnt()} ${ant.n} ${half()}")
ZBR
cat > "$OUT/ds_chain.zbr" <<'ZBR'
class Cat
    var n: int
    cue init()
        .n = 1
    def grow(by: int = 10): int
        return .n + by

class Dog
    var n: int
    cue init()
        .n = 1
    def grow(by: int = 500): int
        return .n + by

class Kennel
    var pet: Dog
    cue init()
        .pet = Dog()

class Home
    var pet: Cat
    var k: Kennel
    cue init()
        .pet = Cat()
        .k = Kennel()
    def run(): str
        return "${.pet.grow()} ${.k.pet.grow()}"

def main()
    print("chain ${Home().run()}")
ZBR
ds_runs ctorself 'ctorself 201 9 7'
ds_runs asarg 'asarg 4 3 50.0'
ds_runs chain 'chain 11 501'
ds_runs selfname 'selfname 4 self.x 3 3'
ds_runs lamlocal 'lamlocal 42 11'
ds_runs typed 'typed 51 6 3 2'
if [ -n "$ds_bad" ]; then echo "default-scope: FAILED --$ds_bad"; fail=1
else echo "default-scope: ok -- sixteen lines worked by hand under both collectors: a default reads its declaration's module, namespace and statics past a caller's local, field, parameter and module var of the name; one that binds a temporary keeps its line, two of them two names; in a while condition it is read every turn; a caller's cell stays the caller's; an instance method's default names its own fields and methods on the caller's own this. Refused once and by name (twelve programs): the receiver on another value, an earlier parameter of the same def named or called and an earlier sibling field in an initializer (each as NOT YET SUPPORTED: the language allows them), a later parameter, a default naming itself and a later sibling field (the language's refusal, and never the outer name), a caller's local of the name, a default that needs itself, two types' differing defaults on an untyped receiver. Six look-alikes run: a constructor's own this, a default converted as an argument, a this-rooted chain typed by its own object, a module var named self, a renamed lambda local, a typed receiver; $ds_zig_note"; fi
echo "── sys.targetOs() / sys.targetArch() on the V route: the Zig route's words, against uname ──"
# The target the program was built for, spelled as Zig spells it on both routes (zebra_rt.v
# maps V's $if names). The expected words come from `uname`, the oracle outside both
# compilers, as the smoke registration's do; an unmapped host fails loudly.
compare sys_target_test "$WT" test/sys_target_test.zbr "$OUT/control_sys_target_test.txt" "$WT/test/sys_target_test_prog.v"
rows=$((rows + 1))
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) zt_os=windows;; Linux) zt_os=linux;; Darwin) zt_os=macos;; *) zt_os="UNMAPPED-HOST-$(uname -s)";; esac
case "$(uname -m)" in x86_64|amd64) zt_arch=x86_64;; aarch64|arm64) zt_arch=aarch64;; *) zt_arch="UNMAPPED-HOST-$(uname -m)";; esac
if ! grep -qxF "target: $zt_os $zt_arch str=true" "$OUT/sys_target_test_v_out.txt" 2>/dev/null; then echo "target: FAILED -- the V run did not print uname's words ($zt_os $zt_arch): $(head -1 "$OUT/sys_target_test_v_out.txt" 2>/dev/null | cut -c1-80)"; fail=1
else echo "target: ok -- the V run prints '$zt_os $zt_arch', uname's words and the Zig run's"; fi
echo "── the V-built compiler answers the LSP (initialize, shutdown, exit over stdin: the goroutine, the channel, the atomic, readBytes) ──"
rows=$((rows + 1))
lsp_frames() {   # the three requests, Content-Length framed
  local b1='{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"capabilities":{}}}'
  local b2='{"jsonrpc":"2.0","id":2,"method":"shutdown","params":{}}'
  local b3='{"jsonrpc":"2.0","method":"exit","params":{}}'
  printf 'Content-Length: %d\r\n\r\n%s' "${#b1}" "$b1"; printf 'Content-Length: %d\r\n\r\n%s' "${#b2}" "$b2"; printf 'Content-Length: %d\r\n\r\n%s' "${#b3}" "$b3"
}
lsp_answers() {   # <exe> -> "<responses> <capabilities 0/1> <shutdown 0/1> <exit>"
  lsp_frames > "$OUT/lsp_in.txt"
  (cd "$WT" && timeout 30 "$1" lsp < "$OUT/lsp_in.txt" > "$OUT/lsp_out.txt" 2> "$OUT/lsp_err.txt"); local rc=$?   # no pipe: the status is the compiler's (H10)
  local n; n=$(grep -c 'Content-Length' "$OUT/lsp_out.txt")
  local caps=0; grep -q capabilities "$OUT/lsp_out.txt" && caps=1
  local sd=0; grep -q '"id":2' "$OUT/lsp_out.txt" && sd=1
  echo "$n $caps $sd $rc"
}
rm -f "$OUT/zebra_v.exe"
"$V" -cc tcc -gc none -enable-globals -o "$OUT/zebra_v.exe" "$WT/selfhost/main.v" > "$OUT/zebra_v_build.txt" 2>&1
if [ ! -f "$OUT/zebra_v.exe" ]; then echo "lsp: FAILED -- the route did not build under $V:"; grep -E 'error' "$OUT/zebra_v_build.txt" | head -3 | cut -c1-160; fail=1
else
  zig_ans=$(lsp_answers "$ZEBRA"); v_ans=$(lsp_answers "$OUT/zebra_v.exe")
  if [ "$zig_ans" = "2 1 1 0" ] && [ "$v_ans" = "2 1 1 0" ]; then echo "lsp: ok -- both answer initialize (capabilities) and shutdown, and exit on exit (zig: $zig_ans, v: $v_ans)"
  else echo "lsp: FAILED -- responses capabilities shutdown exit: zig [$zig_ans] v [$v_ans] (want [2 1 1 0] on both)"; head -3 "$OUT/lsp_err.txt" | cut -c1-160; fail=1; fi
fi
echo "── no run was handed to V's fallback compiler ──"
rows=$((rows + 1))
# V master's retry with a cached 0.5.2 is switched off at the top; this reads what the runs
# of THIS invocation said (the outputs are rewritten by every row) and refuses the retry's
# own words, in case the switch is renamed under a later pin
fallback_hits=$(grep -l 'retrying with' "$OUT"/*_v_err.txt "$OUT"/*_build.txt "$OUT"/*_check.txt 2>/dev/null | head -5 | xargs -r -n1 basename | tr '\n' ' ')
if [ -n "$fallback_hits" ]; then echo "fallback: FAILED -- V retried with its fallback compiler in: $fallback_hits(a row judged by a compiler it does not name)"; fail=1
elif [ "$(ls "$OUT"/*_v_err.txt 2>/dev/null | wc -l)" -lt 10 ]; then echo "fallback: FAILED -- fewer than ten V error logs under $OUT: nothing to read"; fail=1
else echo "fallback: ok -- none of $(ls "$OUT"/*_v_err.txt | wc -l) V runs says 'retrying with'"; fi
echo "── the engine's roots: tools/v_engine_check.py (not run here) ──"
if [ "$fail" = 0 ]; then echo "v_check: ok -- $rows rows, every example and dump identical to its fresh Zig control, the route within its baseline"; exit 0; fi
echo "v_check: FAILED (see the rows above; outputs under $OUT)"; exit 1
