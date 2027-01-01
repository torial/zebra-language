<!-- doc-status: historical -->
# Zebra — Changelog

All notable changes to Zebra. Most-recent entries first.

**TWO NUMBERINGS, deliberately kept apart (2026-09-14).** The `[0.1]` … `[0.15]` sections
below are the feature MILESTONES the language was built in (April–May 2026): each named a
batch of work, and none was a downloadable release. The first tagged, downloadable release
is **0.9.0** (`v0.9.0-rc1_zig0.16`, 2026-09-11) — numbered for where the language stands
against its 1.0 stability promise, not for where the milestone count had reached. So a
stranger reading "0.9.0-rc2" next to a "[0.15]" heading is looking at two different
scales, and this note is here so that the first issue filed against the release is not
that one. Release sections are headed `## Release X.Y.Z`; milestone sections keep their
original `## [0.N]` headings because this file is append-only history and rewriting them
would falsify it. Everything under a milestone heading is IN every release.

Zebra is a compiled language: changes land in the bootstrap compiler
(`src/`) and the self-hosted compiler (`selfhost/`) together. "Both
compilers" means both are updated and round-trip identical output is
confirmed via `tools/bootstrap_check.sh`.

---

## Unreleased

- **V route on Linux: `File.tryDelete` and `File.delete` leave a directory alone (GH-222).** Given an EMPTY directory, `File.tryDelete` answered `true` with the directory gone, and `File.delete` removed it and went on, where the Zig route answers `false` and stops with `File.delete failed on '<path>': IsDir`. Outside Windows V's `os.rm` is C's `remove()`, which unlinks a file and also removes an empty directory; on Windows the system refuses, so the route was right there. The runtime refuses a real directory before `os.rm` is asked (a link to a directory is still removed as the link it is), and `File.delete`'s words for it are the Zig route's on every system (on Windows they were V's `Failed to remove "...": Permission denied`). `test/bug308_try_delete_test.zbr`, which the V census showed differing on Linux only, answers `bug308: OK` there. `tools/v_check.sh`'s refused-deletes row has the case (`empty_dir`); on Windows it holds the words, and the behaviour was witnessed under WSL.
- **V route: a required read of a JsonValue that fails says the language's words, and a read of the wrong kind raises (GH-220).** `var n: int = j["missing"]?` said `json: no key missing` on the V route where the language says `JSON key 'missing' not found (keys: a)` (QUICKSTART, "The error names the place and what was there"); a program reads those words through `e.message`. And a read by the slot's type did not check the kind at all: an `int` slot took `0` from a string, a `str` slot `"1"` from a number, a `float` slot `1.0` from `true`, where the Zig route raises `JSON key 's': expected int, found string "text"`. The V runtime now has the Zig route's family of messages (a key an object lacks, with its first eight keys; a key on a value that is no object; an index out of range; an index on a value that is no array; `expected <type>, found <what was there>` for a keyed read, an indexed read and a converted value), and the emitter reads a Json value under `?` by the type of the declared local, the assignment or the return it stands in. `return j["k"]?` from a def that returns `bool` did not build on the V route (V's "cannot use `&ZJson` as type `!bool`"); it does. A program that relied on the unchecked conversion now raises, as it always did on the Zig route. Fixture `tools/fixtures/gh220_json_required_read_probe.zbr` (24 reads, compared between the routes by `tools/v_check.sh`).
- **V route: an error nothing catches says `Error at <file>:<line>: <message>` (#128's raise row).** A `raise` that reached the end of `main` ended a V-route program with `V panic: <message>`; it says the language's words (QUICKSTART, "An error that reaches the end of `main` ends the program"), with the line of the `raise`, exit status 1, as the Zig route does; an error born in the runtime says `Error: <message>`. The place rides in the error value, so it is right through every `?`, in a class's static `main`, and after a def-level `catch` raised again. Under `--claims` the same words come before the summary. A host built with `-d zbr_panic_hook` hears the words first. `v-check` row `uncaught-raise`.
- **V route on Windows: what a program printed before it ended abnormally is in its output (GH-219).** With stdout a file or a pipe, a line printed just before a stack overflow (or a crash, or a kill) never appeared, where the Zig route shows it; and in a `2>&1` capture stdout lines came after stderr lines printed later. V means stdout to be unbuffered on Windows, but V 0.5.3 asks with its own `_IONBF`, 2, where the Microsoft C runtime's is 4, so the call is refused (fixed on V's master). The V runtime now asks with the right value itself, before `main`. The price is a write a line: about 7 microseconds a line to a file (300,000 lines: 0.8 s buffered, 3 s unbuffered). `v-check` row `stdout-kept`, which also says whether the V in use still needs it.
- **V route: a list index out of range is refused in the language's words (#128's index row).** `xs[7]` on a list of three said V's text, `array.get: index out of range (i,a.len):7, 3`; it says `index out of range: 7 (length 3)`, as the Zig route, QUICKSTART and the book do, and the message goes through the runtime's panic, so a host's panic hook hears it. `v-check` row `index-bounds` compares the two routes' words.
- **Named arguments and defaults in a call of a mixin's method, and in a bare call of a class's own method (GH-204).** Named arguments to a method a class gets from a mixin were placed in the order written: with `def pad(s: str, left: int = 1, right: int = 2)`, `Label().pad("a", right: 0, left: 3)` printed `0a3`, not `3a0`, with no message; and an omitted default failed inside zig ("member function expected 3 argument(s), found 1"), from outside the class and from its own methods. The emitter looked a method's parameters up in the class's own members only; it now looks in the mixins the class `adds` after them, so a method the class declares itself keeps its own. Found on the way, and wider than the issue: a BARE call of a class's OWN method from another of its methods placed named arguments by position too (`pad("y", right: 0, left: 5)` gave `0y5`, no message, on every earlier compiler); a bare call with named arguments or an omitted default now goes through the same name matching and default filling as a call through a receiver. The V route was right on both. Fixture `test/gh204_mixin_named_args_test.zbr`, which fails on the previous compiler.
- **V route: a local or a capture named like a module var, `is` on an optional union a call returns, and a type two modules declare named by its module's path (GH-216).** Four fixtures of the Zig route's own fixes did not build on the V route, each under "nothing refused". (1) `var total = total + 1` beside a module var `total` read the NEW local in its own initialiser (`mut total_v := i64((total_v + 1))`, V's "undefined variable"): a local is bound once its initialiser is written. (2) After `for item in ["x"]` beside a module `var item = 100` the name was the module's again and still typed by the loop's string (`item = (zr_s(item + 1))`): a name that leaves scope leaves its type too. A capture named like a module var in the forms #134's fixture does not have (`if x is U.v as name`, the same over an optional union) and a `branch` arm's binding were written under the module var's own V name (V: "variable `item` shadows a global variable"): each takes a name of its own and ends with its branch. (3) `fetch(d) is Animal.dog`, where `fetch` returns `Animal?`, was V's bare `is` ("is an Optional, it needs to be unwrapped first"): written through V's guard, which asks the call once and keeps the right side of an `and` unrun when the left is false. (4) A type two modules declare is renamed `<Stem>_<Name>` in each module's source text before the V route parses it, and a use BY PATH was left as written, so `lib.Reg.n` named a type the file no longer had and was emitted `reg.n` (V: "undefined variable"). A name after `<used module's stem>.` is now renamed by that module's own map: a call `lib.Reg(7)`, an annotation `var r: lib.Reg`, a static `lib.Reg.n`, an enum member `lib.Color.red`; a type only the library declares (`lib.Other`) is untouched. Not covered: a file that also declares the stem as a name of its own (a `var lib`, a parameter `lib: T`, a loop's or an `as` binding) -- a text pass has no scopes, so such a stem's uses by path are left alone in the whole file and a by-path use of a colliding type there still fails to build under V (`test/gh216_stem_as_value_test.zbr` holds the other half: in such a file `param.Reg` is the value's member). Only the V route changes (`selfhost/CodeGenV.zbr`, and `vRenameInText` / `vRenameCollisions` in `selfhost/main.zbr`). `test/bug834_local_named_like_fn_test.zbr`, `test/gh134_loop_var_module_shadow_test.zbr`, `test/gh137_optional_union_is_expr_test.zbr` and `test/bug664_same_name_test.zbr` agree on both routes for the first time; new fixtures `test/gh216_capture_shadow_test.zbr`, `test/gh216_type_by_path_test.zbr` (with `test/gh216_type_by_path_lib.zbr`), `test/gh216_stem_as_value_test.zbr` (with `test/gh216_stem_value_lib.zbr`) and, for the V route alone while #218 stands, `test/gh216_arm_binding_test.zbr`; nine rows in `tools/v_check.sh`, watched red by eleven mutants, one for each change. (An `else if ... as` reaches the emitter as an if alone in its else, the plain capture #134 fixed, and the capture fixture holds it; `StmtIf.else_ifs` is filled by nothing, so the emitter's branch for it is left as it was.) Found on the way and not fixed here: the checker keeps a nested block's `var` type for the name after the block (#217), the Zig route does not build a `branch` arm's binding named like a module var (#218), and `List(lib.Reg)()` on the Zig route is #185.
- **V route: module vars and statics are initialised at first use (GH-214).** The language's rule (QUICKSTART 2.1) is that a computed module var or `static var` is initialised once, on its first use, and in any case before `main`, and that initialisers which need each other stop the program naming their chain. The V route set every one in a single sweep in declaration order: an initialiser that read a var declared later read its zero with exit 0 (`var a: int = b * 2` above `var b: int = 40` printed 0 for 80; a static reading a later namespace's var, the same), or a nil container (an access violation at start-up with nothing printed), and a cycle printed its "unreachable" line and exited 0. Now a literal is set before any initialiser runs; each computed var has an initialiser of its own, run by the first statement that reads or writes the var and, for the rest, before `main` in the Zig route's order (a module's vars, then its statics); and one asked for while it runs stops the program with `error: module initialisation cycle: a -> b -> a` and exit 1, the Zig route's words. A typed module var's type is also known before any initialiser is written (`b.len` on a list declared later was V's "no field named `len`" under "nothing refused"). Cost on this route, as on the other: a load and a compare before a statement that names a computed var. Fixtures `test/v_first_use_test.zbr` and `test/v_first_use_cycle_test.zbr`; the V gate's first-use section also runs `bug295_lazy_init_test`, `bug664_cycle_static_test`, `bug295_init_cycle_test` and the two gh22 fixtures on both routes, none of which was a row before. Still apart, each for another reason: `bug664_init_order_test` (classes named `A` and `B`, which this route refuses by name), `bug649_static_container_field_test` (a static container with no initialiser, refused), `bug664_same_name_test` (a dependency's class static read by path, `lib.Reg.n`: V's "undefined variable"; issue #216, open).
- **A static's initialiser names its class's statics bare, and a class in a namespace has its computed statics (GH-22, BUG-859).** `static var dbl: int = base * 2` read a module var `base` when the file had one: codegen emitted a static's initialiser in module context, so with module `base = 100` and the static `base = 7` it was 200, not 14, with no error; with a module `n: str` the program failed inside zig on a string repeat. A bare name there is the class's static now, as in a method, and the emitter types it with the class in scope, as the checker already did. A lambda's own parameter of that name still wins. An INSTANCE field named there is refused by the resolver ("a static's initialiser cannot read the instance field ..."), in every expression form, where it used to reach zig as an undeclared name or silently read a same-named module var; over the 1065 files with an initialised static in this repo, zebra-ide and the GameEngine, `-c` refuses none but the new fixture. Separately, a class inside a namespace never had its computed statics registered: none was set before `main`, and a bare read in one of its methods read undefined memory (`-6148914691236517206`). Such classes are registered at any depth (nested namespaces, `namespace A.B`), forced in the init sweep and read through their first-use accessor, which now names its static qualified by its type: a namespace's members are unprefixed, and `static var later` beside the namespace's `def later()` was "ambiguous reference" to zig. Not covered: a namespace's class named by path from outside the namespace (`Geo.Sq.k`, `Geo.Sq()`), which still fails inside zig (#24); a top-level `Sq` and a namespaced `Sq` whose same-named static is computed in one and constant in the other (keyed by the class name; zig refuses it, never a wrong value); an untyped static read by another static's initialiser (#212); a generic class's statics (#213). Fixtures: `test/gh22_static_init_names_test.zbr`, `test/gh22_namespace_class_statics_test.zbr`, `test/fail_fixtures/gh22_static_init_instance_field_fail.zbr`; each fails on the previous compiler.
- **V route: a container's `count` read as a property, and `Set.copy()`.** `xs.count` with no parentheses, which the Zig route takes as it takes `xs.len`, was written as V's method value: compared with a number it was V's "cannot use `int literal` as `fn () i64`" under "nothing refused". `s.copy()` on a Set was refused by name, the V runtime having no such method. Both are written now (the property as `count()`, typed an int; `ZSet.copy`, shallow like a List's and a HashMap's). `test/container_copy_test.zbr` agrees on both routes for the first time; new fixture `test/v_count_property_test.zbr` (12 lines); two rows in `tools/v_check.sh`, watched red by three mutants.
- **Three fixtures no longer judge a difference of two unmeasured readings (GH-210).** `sys.memStats().arenaBytes` is `-1`, the unmeasured value, on a V build without its collector. `test/bug617_scoped_arena_frees_test.zbr`, `test/sig_borrowed_closure_test.zbr` and `test/bug556_json_parse_arena_test.zbr` subtracted two readings and judged the 0: the first failed its own control on "0 bytes", the second PASSED `grew < 4096` on it (a green from an instrument that measured nothing), the third printed "parsed into the outside". Each now prints an UNMEASURED line on such a build and judges nothing from the difference; the Zig route's output is unchanged. The runtime was right already (it answers -1). One row in `tools/v_check.sh`, watched red with each fixture put back as it was. With the collector the V route has a figure (the collected heap's size): bug556 reads "arena" there, bug617's control fails by name (garbage does not grow a collected heap), and sig_borrowed_closure fails on a real reading, 22.7 MB for 100,000 closures: a closure is never released on the V route (issue #211, open).
- **V route: `<<-` is a deep copy (GH-208).** Inside an `allocate` block the V route copied a string and a List's own storage, deep only for a List of strings, and refused a class instance by name. So a List of class instances and a struct holding a string left their block shallow: the exit freed what they pointed at and the program printed whatever lay there, exit 0 (`item0` came out as five bytes of garbage; `<free` under `-d zbr_region_check`). The Zig route's `<<-` is a structural deep copy. The emitter now writes a copier per type (`coFn`: a class instance and every field of it, a mixin's among them; a struct's strings; a List's items each; an optional's value; 64 links deep at most) and the runtime runs it in the enclosing context (`zr_co_with`), so the copy is the parent block's or the collector's. A string and a List of strings or of plain values are emitted as before. Refused by name, with nothing written: a HashMap or a Set inside the value (the Zig route refuses that too, inside zig), a union, an interface, and a value whose type the emitter does not know (a closure's result: bind it to a typed local first). A cycle stops the program on both routes. `test/allocate_copyout_deep_test.zbr` now emits; new fixture `test/v_copyout_deep_test.zbr` (13 lines, identical on both routes); seven rows in `tools/v_check.sh`, one of which runs both fixtures under `-d zbr_region_check`, where a block's memory is poisoned at its exit and a value that left without its copy says so. Watched red by nine mutants. Found by the same probes on the Zig route and not fixed here: a copied-out union keeps its string in the block's memory and prints garbage with exit 0, and an interface field fails inside zig (issue #209, open).
- **A crowded map is grown, not rebuilt in place, when it removes (Zebra's LRU benchmark 2.6x faster).** GH-97 made every map remove rebuild the table now and then, in place, so a map whose size stays about constant cannot fill with tombstones. A small map stayed crowded that way: a 100-entry cache in its 128-slot table was rebuilt every 16 removes and stayed 78% full, and a lookup for a missing key (90% of the LRU benchmark's lookups) walked most of it. A rebuild now grows a table more than a quarter full, until it is at most a quarter full, while the grown table is under 1 MiB (`_zbr_map_grow_cap`); a bigger map rebuilds in place as before, and a failed allocation does too. Measured on copies differing only in this rule (`-OReleaseFast -lc -mcpu=broadwell`, this repo's host): lru 100 / 500,000 108 -> 41 ms, 1,000 / 3,000,000 385 -> 231 ms (Zig's program: 22 and 109 ms -- at its 100% max load std.HashMap keeps growing, to 16,384 slots for 100 entries). The cost is memory in small maps that remove: up to about four slots per entry, plus outgrown tables an arena does not free. Without the cap, a 1,000,000-entry constant-size map peaked at 140 MB against 72 MB for 15% speed, which is why the cap exists. Fixture `test/map_grow_cap_test.zbr` (red on the previous runtime: capacity 128 for 100 entries; the cap red-checked by raising it, when a 20,000-entry map grows to 131,072 slots); `test/gh97_map_tombstones_test.zbr` now asserts the table grows only until a quarter full instead of not at all.
- **V route: a constructor called through its module's name has its type (GH-207).** `var p = lib.Parcel("q")` left `p` with no type on the V route. `print(p)`, `"${p}"` and `p.toString()` were V's own text for the struct (`&Parcel{` over three lines, where the Zig route prints `Parcel{dest: "q", n: 1}`), a class with `cue toString` printed with V's `&` before its text, and a list literal of such values was refused for having no element type. A typed local, a value a function of the library returns, a field and an enum were right already. The emitter now types `mod.Name(...)` as the class or the struct it constructs. Fixture `test/gh207_qualified_ctor_test.zbr` with `test/gh207_qualified_ctor_lib.zbr` (26 lines, identical on both routes) and a row of this route alone for the list literal, which the Zig route does not build (issue #185, open; the row fails by name on the day it does). Watched red by three emitter mutants (the call typed nowhere; a class taken for nothing; a struct taken for nothing). Found while probing mixins.
- **V route: mixins.** The V route refused every mixin and every class that adds one ("mixins are outside the subset"). It now writes a class that `adds` a mixin of its own file as that class with the mixin's fields and methods among its members, as the Zig route emits it: the fields after the class's own, the methods after the class's own, a mixin's `cue init` not copied, each instance of a generic class with a copy of its own. A copied field stays the mixin's own, which the first runs showed it was not: it stood in the class's printed text and in `Reflect.fieldNames` / `fieldTypes`, and `Json.parseStrict` took it for a key the text must carry; it is left out of all three, as on the Zig route. A mixin's methods satisfy an interface the class implements, a mixin's `toString` is the class's printed text, and a `require` or an `ensure` on a mixin's method stops both routes with the same words. Refused by name, with nothing written: a class that adds a mixin its own file does not declare (one exposed from another module; the Zig route builds such a class without the mixin's members, issue #206, open). Fixture `test/v_mixin_test.zbr` (26 lines, identical on both routes), with `bug089_mixin_method_test`, `bug595_mixin_fields_test`, `bug598_generic_mixin_test`, `bug679_mixin_cue_init_test` and `bug921_mixin_bare_call_test` as compare rows, two trap rows and one refusal row in `tools/v_check.sh`; the refused-emit row there now uses an extension of an interface as its construct refused by design. Watched red by six emitter mutants (a mixin's field printed, reflected, and wanted as a JSON key; its methods not copied; its fields not copied; the refusal taken out); a seventh, the mixins copied after the generic classes are instanced, stayed green. Found on the way and not in the fixture, because the Zig route does not run them: a lambda in a mixin's method that reads the receiver, a parameter or a local fails in both back ends (issue #203, open); a default argument to a mixin's method is not filled on the Zig route and named ones are placed by position, a wrong answer with no message (issue #204, open; the V route places them by name); a mixin in a namespace does not reach its class (issue #205, open). And one of this route's own, fixed by the entry above: `print` of an instance of another module's class printed V's struct text.
- **V route: a lambda in an extension method, and the four `extend` fixtures of GH-192..GH-199.** The front end now walks an extension method's body (the entry below), so a lambda there reaches the V emitter with its captures, as one in a method does, and is written: the receiver is captured `mut self` in an extension of a class or a container (a `mut` parameter of the emitted function) and plain in an extension of `str`, `int`, `float`, `bool` or `char` (a parameter V holds immutable; the closure gets a copy, which is what a value is). Before this the emitter wrote `mut self` for every receiver, and V refused the `str` case of `test/gh195_extend_lambda_capture_test.zbr` ("original `self` is immutable"). The route's own refusal of such a lambda is gone with its three refusal rows, and so is its refusal of a field of `this` assigned in an extension of a struct, which `-c` refuses for both routes (GH-199). The four front-end fixtures are compare rows of `tools/v_check.sh`, identical on both routes: `gh192_extend_char_chain_test`, `gh193_extend_set_map_test` (a `Set` and a `HashMap` as targets, called), `gh195_extend_lambda_capture_test`, `gh196_extend_print_list_test`. Watched red by four emitter mutants: a value's receiver captured `mut self` (gh195: V refuses the file), a `Set` and a `HashMap` no targets (gh193 refused at emit), the `^` lookup taken out (`v_extend_types_test`: V refuses the file), and an extension call's result of no known type (gh192 refused at emit; gh196 prints the runtime struct where the list should be).
- **`extend`: what an extension may do, checked at `-c` (GH-192..GH-199).** Eight issues Fable found attacking `extend`, fixed in the shared front end so the editor and both routes see the same answers. **Refused now** (each passed `-c` and failed in the back end, or silently did the wrong thing): an extension method with the name of a method its target already has, a class's or struct's own or a built-in's (`extend str` / `def upper()`), which replaced it for every call (GH-198, decided by Opus and Fable 2026-12-29: an extension adds methods; the cost, written in QUICKSTART §42, is that a built-in method added in a later release makes an extension of that name an error, fixed by one rename); a field of `this` assigned in an extension of a struct, which receives it as a value (GH-199, the BUG-844 rule's words, naming `return this except ...`); an extension of another module's type, `extend m_lib.Meter`, whose emitted name carried the dot (GH-197); a parameter or a local named `self` in a method or an extension (GH-194, the BUG-497 rule); and an undefined name in an extension method's body, which the resolver never walked. **Working now:** a lambda in an extension method captures `this`, a local or a parameter of the method as one in a method does (GH-195; the resolver now walks extension bodies, and in an extension of a struct a closure reading `this` is refused as in a struct's own method) -- including on a constructor's result, `Tally().addAll(xs)`, which was hoisted to a temporary and called raw; `extend Set(T)` and `extend HashMap(K, V)` calls resolve (GH-193); a `char` method's result (`c.toUpper().code()`, an untyped local from one) and a struct read through a `^` field reach the extension (GH-192: the checker now types `toUpper`/`toLower`/the `is...` five/`toInt` on a char); and `print` of an extension call returning a container shows it as print shows one elsewhere instead of the runtime struct (GH-196). Fixtures `test/gh192_extend_char_chain_test.zbr`, `gh193_extend_set_map_test`, `gh195_extend_lambda_capture_test`, `gh196_extend_print_list_test` and eight refusals in `test/fail_fixtures/` (`gh194_*`, `gh195_*`, `gh197_*`, `gh198_*`, `gh199_*`), each red on the previous compiler. Measured before landing: `-c` with the previous and the new compiler over every tracked `.zbr` of this repo, zebra-ide and the GameEngine.
- **V route: `extend` of `char`, a class, a struct and a List.** The V route wrote an extension of `str`, `int`, `float` and `bool` and refused every other target by name. It now writes an extension of `char`, of a class (an instance of a generic one too: `extend Cell(int)`), of a struct and of a `List(T)`. The receiver is the emitted function's first parameter, so the def and the call go through what every def and call go through: a class or a List is the instance itself (a change through `this` is the caller's), a struct is a value, the receiver is read before the arguments, and named and default arguments, `require` and `ensure` hold as on any def. A struct reached through `^` finds the extension declared for the struct. Still refused there, by name and with nothing written: an interface as the target. (As this landed, a lambda in an extension method that reads `this`, a local or a parameter of the method was refused there too, the front end handing it no capture, and no call to an extension of a `Set` or a `HashMap` could be written on either route: both are fixed by the two entries above.) Fixture `test/v_extend_types_test.zbr` (47 lines, identical on both routes), with `test/bug573_extend_every_target_test.zbr` and `test/gh191_extend_unused_self_test.zbr` as compare rows and four refusal rows in `tools/v_check.sh`. Watched red by four emitter mutants: the `^` lookup taken out (V refuses the fixture's file), `char` no longer a target (the fixture refused), and the lambda's read of a local or a parameter, and of `this`, no longer seen (the refusal rows report the program emitted).
- **GH-191: an extension method that never reads `this` compiles.** Its emitted free function's `self` was neither used nor discarded, so zig refused the program ("unused function parameter") after `-c` passed. `self` is now discarded when neither the body nor an emitted contract reads `this`, as for a class method. Fixture `test/gh191_extend_unused_self_test.zbr` (red on the previous compiler; run plain and with `--turbo`, where a `require` reading `this` is stripped). Found while checking the evaluation-order rule now written in QUICKSTART's named-argument section: arguments are evaluated in the parameters' order, on both routes.
- **V route: `ensure` on an extension method, and `List(ObjectPool(T))`.** The two forms the V route still refused after GH-188 / GH-190. An `ensure` clause on an extension method was refused by name; it is written now as on a free function: a wrapper under the extension's own name checks the `require`, runs the body (emitted after it as `zr_b_<name>`, the receiver handed on first) and checks the `ensure` with `result`, `this` and `old`, and `--turbo` writes neither. A breached clause stops the program with the Zig route's words (`ensure failed at <file>:<line>: in '<method>'`). `List(ObjectPool(Bolt))()` was refused ("a type argument the subset does not spell"): a pool named as a type argument is spelled as the pool's own type is. `test/v_extend_test.zbr` takes back what it had left out while GH-189 was open (a default, named arguments, which are read in the parameters' order on both routes) and gains clauses that hold; `tools/v_check.sh` compares it with `test/gh189_extend_named_args_test.zbr`, `test/gh190_extend_contracts_ok_test.zbr` and `test/gh188_object_pool_type_test.zbr` on both routes, and runs `test/gh190_extend_require_fail_test.zbr` and `test/gh190_extend_ensure_fail_test.zbr` as traps (the same words, and to the end under `--turbo` with no check in the emitted V). Watched red: with the wrapper not written, the route's older guard refuses the def ("an ensure clause on a def the V route does not wrap") and nothing is written, so an ensure cannot go unchecked in silence; without the type argument's spelling the gh188 program is refused as before.
- **GH-190: `require` and `ensure` on an extension method are checked.** They were parsed and passed `-c`, and the Zig emitter never wrote them, so a false clause ran on with exit 0 while the same clause on a free function stopped the program. An extension method now emits its clauses as `genMethod` does: `require failed at <file>:<line>: in '<method>'`, the ensure's `result`, and `--turbo` strips both. A parameter read only by a contract is discarded when the contract is stripped (the BUG-296 rule; before, such a method did not compile at all: "unused function parameter"). Decided between the two seats that the clause is checked; on `--target v` a `require` there was already checked and an `ensure` is still refused by name. Fixtures `test/gh190_extend_require_fail_test.zbr`, `gh190_extend_ensure_fail_test` (each red on the previous compiler: it printed "not reached" and exited 0) and `gh190_extend_contracts_ok_test` (true clauses, run plain and with `--turbo`).
- **GH-189: an extension method's arguments are placed by its parameters.** A call `s.wrap(right: ">", left: "<")` emitted its arguments in source order, so it printed `>x<`, and an omitted argument with a default did not compile ("expected 3 argument(s), found 2", after `-c` passed). The call now goes through the same placement as any def: named by name, the rest in order, an omitted one by its default. Fixture `test/gh189_extend_named_args_test.zbr`.
- **GH-188: `ObjectPool(T)` may be written as a type.** A field, a parameter, a return type, a typed local or a `List` element of `ObjectPool(Bolt)` was refused with "unknown type 'ObjectPool'", so a pool could only be an inferred local. The type checker's list of built-in generics now holds it (it was typed by `typeFromRef` and spelled by the emitter all along), and a `List(ObjectPool(T))()` constructor spells its element type. On `--target v` the four non-`List` positions print what the Zig route prints; a `List(ObjectPool(T))` is refused there by name. Fixture `test/gh188_object_pool_type_test.zbr`.
- **V route: an `except` expression has its base's type.** `var m = p except x = 1` left `m` without a type in the emitter, so the next `m = m except y = 2` was refused ("an `except` on an expression whose type the emitter does not know": `test/except_reassign_test.zbr`). `vTypeOf` now answers the base's type for `base except f = v`. The program is compared on both routes by `tools/v_check.sh`.
- **`extend` on the V route, for `str`, `int`, `float` and `bool`.** An `extend` declaration was refused under `zebra --target v` ("an extend declaration"; `test/extend_test.zbr`). V takes no new method on a type of another module, so an extension method is a free function there (`zext_<module>_<T>_<name>(self, ...)`) and a call `x.name(...)` on a receiver of that type is a call of it, as the Zig route writes `_ext_T_name(x, ...)`. The receiver is read before the arguments, and an extension call is the program's own code to the evaluation-order rules whatever it is named (a built-in's `to...` and `is...` methods are plain reads: an extension `toCounted()` with an effect was not, and under gcc `n.toCounted() + hits` read `hits` first until this was said). An extension belongs to the file that declares it, on both routes: two modules may each give `str` a `shout` of their own, and a call from a file that declares none is refused. Still refused, by the type's name: `extend` of `char`, of a class, a struct or a container (a free function taking the value does the same work), an `ensure` clause on an extension method, and a call of an extension's name on a receiver whose type the emitter does not know. A `require` on an extension method is checked on this route; the Zig route checks neither clause there (issue #190, open). Fixtures `test/v_extend_test.zbr` (calls on a local, a literal, a call's result and an expression; arguments; a chain; evaluation order on both sides of an extension call; a class's own method of the same name) and `test/v_extend_mod_test.zbr` with `test/v_extend_mod_lib.zbr` (two files, two `shout`s), compared on both routes by `tools/v_check.sh` beside the older `extend_test`. Found on the way, on the Zig route: a call of an extension method places NAMED arguments by position, silently, and does not fill a default (issue #189, open); the V route does both as for any def, so the shared fixture uses neither.
- **`ObjectPool(T)` on the V route.** `ObjectPool(Bullet)(n)` was refused under `zebra --target v` ("a call on a call's result"; `test/object_pool_test.zbr`). It is the V runtime's `ZObjectPool[T]` now: n instances made with the pool, `take()` an instance or nil, `give(x)` with the Zig route's two panics in the same words (a double release, an object of another pool), `inUse()`. A pool of anything that is no class instance is refused by name. Fixture `test/v_object_pool_test.zbr` (take, give and the count; two out at once are two instances; a given-back instance comes back with its fields; n and then nil; two pools of one class; a pool of another class; a pool of none), compared on both routes by `tools/v_check.sh` beside the older program. One difference is by design and said in the manual: a fresh instance is zeroed on this route and unset on the Zig route, and neither runs `cue init`. `ObjectPool(T)` as a DECLARED type (a field, a parameter, a typed local) is refused by the type checker on both routes (issue #188, open): the V emitter spells that type, and nothing can reach it yet.
- **The channel arrow on the V route.** `ch <- v` and `x <- ch` were refused under `zebra --target v` ("'<-' is channel send/receive only": the emitter refused every `<-`, a channel's too; `test/chan_smoke_test.zbr`). They are written as `ch.send(v)` and `x = ch.recv()` are, decided as the Zig route decides: by which side is the channel. An arrow with no channel on either side is still refused by that name. Fixture `test/v_chan_arrow_test.zbr` (what was received, in order; a closed channel drained and then nil; the arrow and the methods mixed; a channel of strings), compared on both routes by `tools/v_check.sh` beside the census program.
- **`Crypto.encrypt`, `Crypto.decrypt` and `Crypto.deriveKey` on the V route.** `zebra --target v` refused the three ("randomToken, hashPassword, verifyPassword and equal are mapped; encrypt, decrypt and deriveKey are not"). The runtime's cipher section (`selfhost/zebra_rt.v`, inlined with `import crypto.aes` and `import crypto.hkdf` only when a program names one) writes the Zig route's format: AES-256-GCM under the SHA-256 of the password as the hex of nonce | tag | ciphertext, and HKDF-SHA256 with the info `zebra`, 32 bytes, as hex. `decrypt` answers nil for what is too short, of odd length, not hex, sealed under another password or changed by one bit. Fixture `test/v_cipher_test.zbr`: both routes open two texts sealed by OpenSSL and answer two keys worked by hand from RFC 5869, with the verdicts asserted; `test/crypto_test.zbr` (refused before) is compared beside it. A local named `aes` or `hkdf` is renamed, as the other import names are.
- **`ThreadPool` on the V route.** `zebra --target v` refused the type ("neither the program nor the V runtime declares it": three census programs). The runtime's `ZThreadPool` (`selfhost/zebra_rt.v`) is a queue under a mutex, a semaphore that carries one post a queued task, and a condition `wait` sleeps on; `ThreadPool(n)` starts `n` workers (one at least, as the Zig route's), `submit` queues a closure and returns, `wait` returns when nothing is queued or running, the pool takes more work after a wait, and a task may submit a task. Fixture `test/v_thread_pool_test.zbr` (counts the order of the workers cannot move: every task once, at most two at once on a pool of two, a task after a wait, a task that submits a task, `ThreadPool(0)`), compared on both routes by `tools/v_check.sh` beside two of the three census programs. The third, `threadpool_nocapture_test`, prints from four workers at once and is held on the V route alone (it builds, exits 0, four workers answer): nothing serializes a print across threads on the Zig route (torial/zebra-language#187), and under load two of its prints came out on one line.
- **`sys.spawn` on the V route.** `zebra --target v` refused a program that called `sys.spawn` (`sys.spawnPiped` and `sys.spawnPipedIn` were mapped; the plain one was not). The child has the null device for stdin and stdout and the parent's stderr, as on the Zig route. V's `os.Process` starts a child on the parent's three streams or on three pipes and has no third way, so the runtime starts this one itself (`zsys_spawn` in `selfhost/zebra_rt.v`: `CreateProcessW` with the three handles named on Windows; `fork` and `execvp` elsewhere, with everything the child needs made before the fork). `isRunning()`, `kill()` (the child is ended and waited for; its exit code stays `-1`), `exitCode()` (the whole status on Windows; elsewhere the code, or 128 + the signal) answer as the Zig route's, and on a child without pipes `write` answers false and `readAvailable` / `readErrAvailable` the empty string. **`.pid` on the V route is the process id on every OS**, for a piped child too (it had no `pid` there at all); the Zig route still reads `-1` on Windows. Fixture `test/v_sys_spawn_test.zbr` (the child is the program itself, run again with a word), compared on both routes by `tools/v_check.sh`.
- **Output claims are checked on the V route too.** `zebra --claims --target v F` writes a program that checks the root's `# =>` claims as it runs, and `zebra test --target v F` a test runner that does: the same failure line when a claim fails, the same never-reached lines and summary, the same exit codes (1 after a failed or unreached claim where the program would exit 0, through `sys.exit` and an uncaught error; another code kept), and under test a failed claim fails the test it ran in. A file with no `main` or no claim is refused in the Zig route's words (exit 2, nothing written); a `main` that takes parameters is refused under `--claims` on this route. A plain `--target v` emission carries no check and prints the same. `tools/v_check.sh`'s "output claims" row runs both fixtures and five small programs on both routes and compares the claim lines, the program's own output and the exit code; `tools/cli_check.sh` holds the CLI's part. Not the same on the two routes: the text of an uncaught error itself (#128).
- **Output claims are checked on the Zig route: `zebra test` and the new `zebra --claims F`.** A `# =>` claim on a print in the file being run is checked every time the print runs: the printed text without its newline against the claim, both trimmed of spaces and tabs. A failure never stops the program; it prints ``claim failed at f.zbr:3: expected `H`, got `72` `` on stderr, and the run ends with `claim never reached at f.zbr:L` for each unreached claim and `claims: N checked, H held, F failed, U never reached`. Under `--claims` (which runs `main`) a program that would exit 0 exits 1 after a failed or never-reached claim, through `sys.exit` and an uncaught error too; another exit code is kept. Under `zebra test` a failed claim fails the test it ran in, from a helper too; the test runs on, and its reason is the claim unless it also returned an error. Claims inside the entry a mode does not run are not checked (the runner's `test_*` functions under `--claims`, `main` under test), and only the root file's claims count. `--claims` is refused by name on a file with no `main` or no claim, and with `-c`, `--shared`, `--library-mode`, a GUI backend, and `--single-file`/`--no-runtime-module`. With claims off, and in a test file without claims, the emit is byte-identical (78 files compared against the previous compiler). The semantics were settled with the V route before either was built (design note, "round 2"). Fixtures: `test/claims_run_test.zbr` and `test/claims_test_mode_test.zbr`, compared line for line by `tools/cli_check.sh`, which also covers the exit paths and refusals. QUICKSTART §24a.

- **Output claims, the front-end half: a `# =>` comment is a claim about what a print shows.** `print(text.len())   # => 5` says the line that print writes (docs/design/claims_and_contract_coverage.md, decided 2026-12-27). The lexer keeps a line comment whose text starts `=>` (blanks between `#` and `=>` allowed), and the parser attaches it, trimmed, to the print whose closing `)` is on the same line (`StmtPrint.claim` / `claim_line`). A plain run ignores claims, a wrong one included; checking them under `zebra test` and `--claims` comes next, on both routes. Refused at `-c` with the comment's line and column: a `# =>` where no print ends (a line of its own, after another statement, or the first line of a print that spans lines), one on a print with more than one argument, and an empty one. **A program that already had a `# =>` comment anywhere else is now refused**: none was found in this repo, the GameEngine, the book, zebra-sci or the IDE. Fixtures: `test/claims_plain_run_test.zbr` and five in `test/fail_fixtures/claims_*_test.zbr`.

- **GH-183: an alias whose base is a constrained alias holds both constraints.** `type Small = Pos where value < 10` tested only its own `where`, so `var s: Small = -5` ran through on both routes. The alias's check now runs the base's check first, with the base's words on failure (`type constraint 'Pos' failed`), then its own. An alias with no `where` of its own over a checked base (`type Count = Pos`) is checked as its base; a base with parameters takes its written arguments, which may name the outer alias's parameters (`type Level(top: int) = Bounded(0, top) where value != 3`), and a value of such an alias is an operand of `+`; an imported base is called through its module. `--turbo` drops the base checks with the rest. Both routes, decided between the two seats. Fixtures: `test/v_alias_chain_inner_trap_test.zbr`, `v_alias_chain_bare_trap_test`, `v_alias_chain_param_trap_test` (each must stop with the base's words) and new passing rows in `v_alias_chain_test`. Known limit: an alias argument is carried as the source text of a number literal, so on the V route an argument naming something the V emitter renames is not probed; and a module's alias whose base it imports from a third module is not recorded as checked for its importers.
- **V gate: the alias fixtures of GH-181, GH-182 and #89 are compared on both routes, and an alias whose base is an alias is pinned.** The three fixtures that came with those fixes ran on the Zig route only; `tools/v_check.sh`'s alias row now compares them with the V route (the imported-alias trap among the programs that must stop alike). New: `test/v_alias_chain_test.zbr` (an alias of an alias, with parameters too, as an operand of `+`, beside locals named `value` and like a parameter), `v_alias_chain_trap_test` (the outer `where` broken: both routes stop with `type constraint 'Small' failed`) and `v_alias_chain_inner_test` (only the `where` UNDER the written alias broken; it ran through on both routes, and GH-183 above made it a trap, `v_alias_chain_inner_trap_test`).
- **GH-181: a local of a constrained alias compiles beside a local or parameter named `value`, or named like the alias's parameter.** The check after `var x: Bounded(0, 9) = 3` was an inline block in the function, `{ const lo: i64 = 0; const value = x; ... }`, and zig refuses a name that shadows one of an enclosing scope: `var lo = 1` before it, a parameter named `value`, or the constrained local itself named `value` did not compile (`local constant 'lo' shadows local constant from outer scope`). An alias with a `where` now emits one function in its module, `_zbr_achk_<Name>(value, <parameters>)`, and the declaration calls it, as the V route does. `--turbo` still leaves the call out.
- **GH-182: a local declared with an IMPORTED constrained alias is checked.** With `use lib exposing Bounded`, `var b: Bounded(0, 9) = 41` ran on past the constraint with no word: the check was written only when the alias was declared in the same file. The importer now calls the declaring module's check function. The two routes agree on this program now (the V route already checked it).
- **#89: a value typed as an alias of `int` (or `float`, or a struct) is an operand of `+`.** `def add(a: int, b: Age): int` with `return a + b` was refused at `-c` ("cannot infer the type of `b`, an operand of `+`") while `a * b` passed, and so was `c + 1` for a local declared with an alias that has a `where` or parameters. An alias whose base is a named type is now that type wherever a value is typed. An alias of a `List`, `HashMap` or tuple is still typed by its name.
- **GH-180: a type alias with a `where`, and one with parameters, on the V route.** The emit was refused (`type alias Bounded with parameters or a constraint`, at line 0), so a program with a refinement type had no V build: three corpus programs. The alias is now its base type wherever it is named (`Bounded(0, 100)` too), and a local declared with the alias as its written type is tested once, where it is declared, by one V function per alias (`zr_alias_check_<name>(value, <parameters>)`); a failure stops the program with the Zig route's words, `type constraint '<Alias>' failed`, and `--turbo` leaves the test out. A row in `tools/v_check.sh` holds it (four programs that break a constraint must stop alike on both routes; watched red with the call removed). Two aliases whose names are one name in snake_case are refused by name. Found on the way and open: on the Zig route the inline test does not compile beside a local named `value` or like an alias parameter (#181), and a local of an IMPORTED constrained alias is not tested at all (#182; the V route tests it); `+` on a name typed as an alias of `int` is refused by the checker on both routes (#89).
- **V emitter: the `unsafe` blocks it wrote into plugin code and fn-typed fields where V needs none are gone.** A plugin library and its host were emitted with `unsafe { }` round nil compares, casts of a `voidptr` to a struct reference, the nil default of a fn-typed table field and a reference kept in a struct literal; a sig-typed class field without an initializer was emitted `= unsafe { nil }` (issue #113's fix). They are emitted plain now (`== nil`, `&T(self)`, `= nil`, `lib: l`): the plugin fixture's host goes from 19 lines with a block in its own code to 5, its library from 25 to 3. Found with V master's `v vet -u`; V 0.5.3 builds and runs the result. What stays is what V does ask it for: raw memory read by length (`vstring_with_len`), the nil of a reference-typed field or global, and a reference parameter kept in a field (`self.lib = unsafe { lib }`), which the vetter names in one program and which is a general rule of the emitter's, left alone.
- **GH-176: FTS5 and the R*Tree index on the V route.** A program using FTS5 failed at run time on the V route with `no such module: fts5`: V builds its bundled SQLite with no feature defines, where the Zig route gives its vendored `sqlite3.c` `SQLITE_ENABLE_FTS5` and `SQLITE_ENABLE_RTREE` (BUG-686). A program that names SQLite is now emitted with those two as `#flag` lines, and V builds its SQLite object with them (V keys that object by its flags, so the first build of such a program compiles SQLite once more). Where V links a SQLite it did not build (a `sqlite3` package pkg-config knows, macOS's own library), the modules are that library's: not measured here.
- **GH-177: `SqliteDb.querySegments` on the V route.** The emit was refused (`ZSqliteDb.query_segments`: the V runtime declared no such method). The SQLite the V route links is V's own, which has no stored procedures, so the method now does what the Zig route does on the vanilla SQLite: it prints `this SQLite has no stored procedures` on stderr and returns no rows for any statement, a plain `SELECT` included, and `lastError()` reads the same on both routes. The positive path (zebra-sprocket's fork) is the Zig route's only; the stderr line on the V route says so.
- **V runtime: 41 `unsafe` blocks the V compiler does not need are gone.** `selfhost/zebra_rt.v` wrapped nil compares, pointer casts and reference-field initialisers in `unsafe { }` where V asks for none (94 lines of the file carried one; 54 do now). They were found with V master's `v vet -u`, which names an `unsafe` block the program still compiles without; ten emitted programs that between them carry every optional section of the runtime were vetted, and each named block was read before it went (35 in the common part and the dynamic-library section, 6 in the SQLite section). Nothing a Zebra program does changes: the blocks guarded nothing, and what is left is the code that does need it (C strings read by length, raw memory views, casts across the C boundary). Two things about the vetter for whoever runs it next: it must be given `VFLAGS=-enable-globals` for an emitted program, and when the compiler refuses the file it skips the check with one warning (`skipping `unsafe` block check: the compiler did not accept the file`) and no reason, so a quiet vet is not a clean one. Its verdict is master's; the pinned V 0.5.3 builds and runs the result (the V gate). Not done here: the blocks the emitter itself writes into a plugin host (15 named in one program).

## Release 0.9.2 — 2026-12-27 (everything since 0.9.1)

### Read first: what a 0.9.1 program may see change

Each entry is detailed below, under its issue number.

- **`--` ends the flags (GH-170).** `Arg`'s `flag`, `contains`, `option` and `optionInt` no
  longer read arguments after the first `--`. `prog -v -- -x` used to report `-x` as a flag.
- **New refusals at `-c`.** `orelse` on a value that cannot be nil (GH-160). A field
  `Json.parseStrict` cannot read (GH-166). A `CsvTable` or `CsvWriter` where it would be
  printed, which showed runtime internals (GH-161).
- **New refusals at run time.** A SQLite call given more parameters than its statement has
  placeholders fails with `column index out of range`, code 25; the surplus was dropped
  (GH-87). `zebra build` refuses a target that calls `platform(...)` or `option(...)`, which
  were recorded and never applied (GH-167). `Compress.gunzip` answers nil for a stream whose
  trailer is wrong (GH-169). `HttpResponse.new` checks its status (GH-162).
- **Different values on Windows.** `SysProcess.exitCode()`, `sys.run(...).exit_code` and
  `sys.exec_inherit` read the child's whole status: a crash (0xC0000005) reads `3221225477`,
  not `5`, on both routes (GH-94).
- **Corrected answers.** `print` of a `StringBuilder` shows its text (GH-161). A char's ASCII
  methods ask the code point (GH-148). A char inside a tuple prints as the char (GH-144).
  Nine time zones answer today's offset from the tz database (GH-173; zone history before
  2027 is still open there).
- **Fixed on Windows: `Dir.deleteAll("")` and `Dir.tryDeleteAll("")` emptied the working
  directory** (GH-171, present in 0.9.1). A listing that cannot be made names the path and
  the reason (GH-172).

### Everything since 0.9.1

- **GH-178: dividing a `Math` constant by an integer is float division.** The checker gave `Math.PI`, `E`, `TAU`, `PHI`, `INF`, `NAN`, `SQRT2`, `LN2` and `LN10` no type, so `Math.PI / 2` was lowered to the integer division and printed `1`. On 0.9.1 `Math.sin(Math.PI / 2)` therefore printed `0.8414709848078965`, the sine of 1. After GH-135 the same line was a zig error (`expected integer type, found 'comptime_float'`). The constants are `float` now, unless a local or a class is named `Math`. Found by the book's `stdlib-math-functions.zbr` run against the release commit. Fixture `test/gh178_math_constant_division_test.zbr`.
- **V emitter: `VGen.uses_gui` is set by its init.** The field had no default and the init never set it, so a program that names no `Gui` read an undefined bool when the emitter decided whether the file needs a `--gui-backend` section (found while measuring issue #60, which stays open). No wrong emission was ever seen from it; the init sets it false now. It was the one such field in the emitter's classes (227 fields declared without a default in the generated file, every other one set by its init).
- **V route: `DateTime.inZone` and `DateTime.inCalendar` (GH-174).** Both were refused by name on the V route. `inZone` answers for the same 82 zone names as the Zig route's table (a name outside them is nil; a literal one is refused at `-c` as before) and reads the offset from the tz database: `ZONEINFO` if set, then the system's zone files (not on Windows), then the `zoneinfo.zip` of the V that built the program, then a copy compiled into the program (`import time.tzdata as _`, emitted with the runtime's zones section only for a program that calls `inZone`). So the V route is right for every year the database covers, where the Zig route's table models each zone's current rules (GH-173): the two can differ for a date before those rules, and for a zone changed after a release. A listed zone whose data cannot be read stops the program (`DateTime.inZone failed on '<zone>': <reason>`); nil would say "no such zone". `inCalendar` is the Gregorian view whatever calendar is named, as on the Zig route, with `Calendar.Gregorian` and its four siblings as names. The gate sweeps every change of offset from 1970 through 2037 for the 82 zones (`tools/tz_sweep.v`, V's own time module) and holds both routes against the probes: the V route on all of them, the Zig route on every one dated 2023 or later. The sweep refuses to report unless its control holds (New York's two changes in 2000, none in Phoenix). `tools/walk_links.sh` (GH-172's rule for links, seen in WSL) is a by-hand witness with a control and a red of its own.
- **GH-94: on Windows `SysProcess.exitCode()`, `sys.run(...).exit_code` and `sys.exec_inherit` are the whole status.** Each kept only the status's low byte, so a child that crashed with an access violation (`0xC0000005`) read as exit 5, the same as `sys.exit(5)`, and a stack overflow (`0xC00000FD`) as 253. It reads `3221225477` and `3221225725` now, as Windows records them; a status a program chose (`sys.exit(7)`) is unchanged. The same on the V route, which read the status signed (`-1073741819`). Fixture `test/gh94_exit_code_whole_status_test.zbr` (a cmd.exe child ending with the access violation's status, read all three ways, with plain codes as the control).
- **GH-167: `zebra build` refuses `platform(...)` and `option(...)` instead of ignoring them.** Neither is applied yet -- `zebra build` cannot cross-compile or pass an option through to zig -- and a build file asking for `x86_64-linux` or `ReleaseSafe` produced a Debug binary for this machine and reported success. A target that sets either is now refused by name before any target is built (`build: demo: platform("x86_64-linux") is not applied yet: zebra build cannot cross-compile, ...`; the `option` refusal names `zebra build --release`). A build program run directly as a program still records the calls. Pinned by three `tools/cli_check.sh` legs.
- **GH-87: a SQLite statement given more parameters than it has placeholders is refused.** On the Zig route the bind's answer was discarded, so `d.query("SELECT x FROM t WHERE x > ?", ["1", "2"])` ran as though the second parameter were not there and `lastErrorCode()` was 0. Every bind's answer is checked now: the call prints `sqlite: query failed: column index out of range (code 25)`, answers no rows (an `exec` writes nothing), and keeps the refusal for `lastError()` -- as the V route already did. A list shorter than the placeholders binds NULL for the rest, SQLite's rule, unchanged on both routes. Fixture `test/gh87_sqlite_extra_params_test.zbr`.
- **GH-173 (current offsets): nine zones answered the wrong offset for today.** Measured against the tz database (tzdata 2026f, every transition from 1970 to 2037, 22,218 probes): Vancouver and Winnipeg kept the summer time they began on 8 March 2026, Almaty moved to +05:00 on 29 February 2024, Cairo has summer time again since 2023, Santiago is -04:00 with summer time, not -03:00 all year, and Sydney, Melbourne, Hobart and Adelaide began summer time an hour late in the years 1 October is a Sunday (the month was read from the UTC date, still 30 September). A table row can now change once (`since`, with the previous state before it), and Egypt and Chile have rules of their own. Every zone now agrees with the database from 2027 on; 3,524 probes still differ, all of them years before a zone's current rules (US summer time before 2007, EU before 1996, Mexico, Iran and Fiji before 2022); the rest of GH-173 is that history. Fixture `test/gh173_zone_offsets_now_test.zbr`: 28 probes, each expected value read from the database; on the previous runtime 12 of them are wrong.
- **V route: the empty path and the listings answer as the Zig route does (GH-171, GH-172).** The V route's five deletes return at once for the empty path (`tryDelete` and `tryDeleteAll` answer true), and `File.exists`, `isFile`, `isDir`, `Dir.exists` and `File.size` answer for it by rule (false, -1); until now the route was right only through what each system answers for an empty name. `Dir.list` and `File.listDir` of a directory that is not there returned an empty list on the V route, and `Dir.walk` returned nothing for a missing root and skipped a directory it could not list; all three stop the program now in the Zig route's words (`Dir.list failed on 'data/in': there is no such directory`). `Dir.walk` is the runtime's own walk (V's `os.walk_ext` cannot report a failure), in the same order; it lists regular files only, so a link, a pipe, a socket or a device is no longer listed by its name on the V route (measured on Linux) (the Zig route never listed one; `Dir.list` names every entry). Gate rows: `tools/empty_path_check.sh --v` (six legs), `test/gh172_list_missing_dir_test.zbr` in its six modes on each route, and the GH-148 and GH-144 fixtures compared on both routes.
- **GH-144: a char literal inside a tuple prints as the char.** `print((1.5, c'c', true))` printed `(1.5, 99, true)` on the Zig route: in a Zig tuple a bare character literal is an integer. It prints `(1.5, 'c', true)` now, as a list of chars already did. A char variable in a tuple was right before. Fixture `test/gh144_char_in_tuple_test.zbr`.
- **GH-172: a listing that cannot be made names the path and the reason.** `Dir.list`, `File.listDir` and `Dir.walk` on a directory that cannot be listed stopped with `Dir.list error` and nothing more. They now stop with, for example, `Dir.list failed on 'data/in': there is no such directory` (`it is not a directory`, `access is denied`, or the system's error name otherwise). The empty path is a directory that is not there; on Windows it listed the working directory. An error partway through a listing stops the program in the same words; it used to end the loop and return the entries read so far. Fixture `test/gh172_list_missing_dir_test.zbr`, six command lines.
- **GH-148: a char's ASCII methods ask the code point.** On the Zig route `isAlpha`, `isDigit`, `isWhitespace`, `isUpper`, `isLower`, `toUpper` and `toLower` cut a char to its low byte first, so U+0130 was a digit and upper-cased to `0`, and U+0141 upper-cased to `A`. Past U+007F a char is now none of the five and is its own upper and lower case, as on the V route. ASCII is unchanged. Fixture `test/gh148_char_ascii_codepoint_test.zbr`.
- **GH-171: on Windows, `Dir.deleteAll("")` and `Dir.tryDeleteAll("")` deleted everything in the working directory.** Fixed. Windows resolves an empty name to the working directory, and the Zig route passed the empty path on; 0.9.1 has the defect. `Path.dirname("out.bin")` is `""`, so an empty path is easy to come by. The empty path now names nothing: the five deletes touch nothing (`tryDelete` and `tryDeleteAll` answer true, since nothing is there), `File.exists`, `isFile`, `isDir` and `Dir.exists` are false, `File.size` is -1 and `File.modtime` is nil. On Windows those answered for the working directory, so a program that asks `Dir.exists(Path.dirname(p))` for a bare file name now gets false; use `"."` for the working directory. Pinned by `tools/empty_path_check.sh`, which runs each call in a scratch directory.
- **V route: `File.modtime`, in milliseconds.** `File.modtime(path)` was refused on the V route. It is `int?` there now: milliseconds since the Unix epoch, nil when there is nothing at the path. V's own `os.stat` answers in whole seconds, so the runtime reads the record itself (`GetFileAttributesExW` on Windows; elsewhere the nanoseconds that follow the seconds in `struct stat`, read by their place since no one field name compiles under every libc and feature-macro mode), because a program compares these numbers. `test/v_modtime_test.zbr` (10 lines, the same on both routes); the gate row also reads one file on each route and wants the same number, whose seconds are `stat`'s. Its first comparison found GH-171 (above): on the Zig route on Windows the empty path was the working directory to `File.exists` / `isDir` / `size` / `modtime`. The fixture prints the empty path's line now that both routes answer nil.

- **GH-170: nothing after `--` is a flag.** `Arg`'s `flag`, `contains`, `option` and `optionInt` read only the arguments before the first `--`, which is itself seen by nothing; `positional` counts every argument after it (a later `--` included), and a lone `-` before it. They used to read every argument, so `prog -v -- -x` reported `-x` as a flag. The compiler reads its own flags through `Arg`, so with compile-and-run, `zebra a.zbr -- -c` (or `--target v`, `--out=F`, `--output-dir D`) was taken by the compiler, which then checked, emitted V, refused, or wrote into `D` instead of running the program; the program now gets them. `unknownFlag` already stopped at `--` and is unchanged. Fixture `test/gh170_arg_dashdash_test.zbr`, three command lines. The same rule on the V route (the four `ZArgs` methods in `selfhost/zebra_rt.v`): `tools/v_check.sh`'s arg row runs the fixture on each route with those three lines and two more (an option whose value would be the `--` answers its default; a `--name=value` and a flag after the `--` are positionals), and each route must print the wanted line.
- **V route: the one-name `args.flag("--verbose")`, and `Arg` with a real command line on both routes.** The form QUICKSTART documents did not build on the V route (V's "expected 2 arguments, but got 1"): the runtime's `flag` takes a long and a short name, and only the Zig route filled the short one (BUG-392). The V emitter fills it with `''` now. No gate row had run `Arg` with arguments on either route; `test/v_arg_test.zbr` is run bare and with one command line (flags by one name and by two, `--name=value`, an option given twice, a count and one that is no number, positionals, the first unknown flag) and prints the same 12 lines on both routes. Found on the way and filed: compile-and-run hands the DRIVER an argument after `--` that is spelled like one of its own flags (GH-170).
- **GH-169: `Compress.gunzip` refuses a stream whose trailer is wrong.** A gzip stream whose CRC-32 or length field disagreed with the data it decoded to was read as good text on the Zig route; it is nil now, as on the V route and in Python. Zig's decompressor reads the trailer and leaves comparing it to the caller; the runtime now compares. Fixture `test/gh169_gunzip_trailer_test.zbr`.

- **V route: `Compress.gzip` and `Compress.gunzip`.** They were refused on the V route. They are now the runtime's `zcompress_gzip` / `zcompress_gunzip` over V's own `compress.gzip` (RFC 1952, written in V); the import and the runtime's compress section go into a program only when it names a `Compress` call. The two routes' encoders differ, so a stream's bytes do too; `test/v_compress_test.zbr` compares what comes back (19 lines on both routes: there and back, a stream Python wrote, what is no stream) and `test/compress_test.zbr` is identical on both. A stream with a wrong CRC-32 or length is nil on both routes: the Zig route read both as good until GH-169, which this slice's first comparison found. A call with another argument count is refused by name.

- **V route: a module-level `var`, a `const` and a `static var` take an untyped literal by their written type.** `var seen: List(str) = []` at module level, the same as a `static var`, and `{}` for a `HashMap` or a `Set`, an untyped list literal and the bare `List()` / `HashMap()` were refused on the V route ("a list literal without an element type (write `var xs: List(T) = [...]`)", for a declaration that said exactly that). A local `var` took its written type; a global did not ask for it. One helper (`declLitStr`) now serves both. `test/v_global_lit_test.zbr` prints the same 13 lines on both routes, and `test/gh166_json_strict_ok_test.zbr`, whose `static var` found this, is compared too.

- **An interface method may be named `error`, `align`, `opaque` or any other Zig keyword
  (GH-165).** Such a name was escaped on a class method (BUG-281 E) and written bare in
  the ten places the interface emitter names it: the VTable field, its three initialisers,
  the thunk's and the shims' calls, the forwarding method and its `self.vtable.` call.
  `-c` accepted the program and zig refused it (`expected '.', found ':'`).
  `test/gh165_iface_keyword_methods_test.zbr` calls three such methods through an
  interface value, one of them `throws`. Found by a reader review of the book, whose
  chapter 8 recorded the gap as "BUG to file".

- **`Json.parseStrict` refuses an unsupported field at `-c` (GH-166).** The strict parser
  reads `int`, `float`, `bool` and `str` fields. A class with any other field (`List(str)`,
  say) passed `-c` and the editor, and failed inside zig with "use of undeclared identifier
  '_json_parse_strict_User'": codegen saw the field, skipped the parser and left a
  `@compileError` that zig never reached. The checker refuses it now at the class
  argument, naming the field and pointing at `Json.parse(src)` with `tryList` / `tryObj`.
  The field set is codegen's: a `static` field and an untyped one are not read. A `-c`
  census of the 20 programs that use a strict parse (this repo, zebra-ide, the GameEngine,
  the book) found none refused.

- **V route: GH-164's follow-up mirrored.** After an empty match, `findAll` and `replace` try the match at the same place that consumes something before stepping on, as Python does and as the Zig runtime does since the entry below: the V runtime's `match_at` takes a mode of three (first, any, first that consumes something) where it took a flag. `test/gh164_regex_empty_match_test.zbr` and `test/v_regex_test.zbr` (two patterns added: `a??a??` on `aa` parts "the first by priority" from "the longest") print the same on both routes, and the answers are Python's.

- **V route: GH-162, GH-163 and GH-164 mirrored.** The V runtime's `Regex` is the Zig runtime's engine read line for line, so the two GH-164 fixes are made there too (`replace` and `findAll` try the end of the input and an empty match keeps the byte it steps over; an empty alternative is the empty string): `test/gh164_regex_empty_match_test.zbr`, whose expected values are Python's, passes on both routes. A run-time `HttpResponse` status outside 100..599 stops in the same words on both routes (`HttpResponse.new: 600 is not an HTTP status (100..599)`); the V runtime checked only that a uint16 held it. `Reflect` of an interface value answers with the class it holds, written as one `is` per class of the program that implements the interface, the value evaluated once. Two V rows that the Zig-side change turned red are moved with it: the response fixture's "ends of the range" are 100 and 599 (0 and 65535 are refused at `-c` now), its traps expect the new words, and the text of a `ProgressBar` left the V route's refused fixture for the checker's. The rows went red under eleven planted faults.

- **`HttpResponse.new` checks its status (GH-162).** The status is stored in 16 bits, and
  nothing checked it: a constant past 65535 (`70000`, `69999 + 1`) passed `-c` and failed
  inside zig ("type 'u16' cannot represent integer value '70000'"), and a run-time one
  stopped with zig's "integer does not fit in destination type", naming no call. A
  constant outside the HTTP range 100..599 is refused at the argument; a run-time one
  stops with `HttpResponse.new: 70000 is not an HTTP status (100..599)`. The bare
  constructor `HttpResponse(status, text)` is the same call.

- **`Reflect.className` / `fieldNames` / `fieldTypes` are checked, and answer for an interface value (GH-163).**
  Given a value that is not an object of a class (an `int`, a `str`, a `List`, a struct,
  an enum, an optional), `-c` passed and zig refused the program with its own message
  ("type 'i64' does not support field access"). The checker refuses it now, naming the
  type and pointing at `Reflect.hostKind`, or, for an optional object, at unwrapping it
  first. A program whose only class is generic, or which declares no class, failed inside
  zig ("use of undeclared identifier '_reflect_lookup_name'"): the lookup functions were
  emitted only beside a class that is not generic, and are now emitted wherever a Reflect
  call is. An interface value answers with its class (`Reflect.className(n)` for
  `n: Named` holding a `Pt` is `"Pt"`), reading the class tag through the fat pointer as
  `is` does. What a generic instance answers is still GH-154 (`"unknown"` today).

- **A `ProgressBar` is a runtime object the checker knows (GH-161, from the V route).**
  `Progress.bar(...)` is typed as a `ProgressBar`: showing one as text is refused (a bar
  draws itself on the terminal), and a method other than `tick` or `done` is refused at
  `-c`, naming the two; both passed `-c` before.

- **Regex: an empty match keeps the byte it steps over, and an empty alternative is read (GH-164).**
  `Regex.compile("b*").replace("abbc", "_")` was `___`; it is `_a__c_`, Python's answer:
  an empty match no longer drops the byte after it, and the end of the input is a place a
  match is tried, in `replace` and in `findAll` (`b*` on "abbc" finds four matches). `(|a)`
  returned before reading its `|`, so the group misread the rest of the pattern, and
  `(a|)` meant `(a)`; an empty side of `|` now matches the empty string. Every expected
  value in the fixture was taken from Python's `re`. After an empty match, a match that
  consumes something at the same place is tried before stepping on, as Python does:
  `(a|b??)+` on "aab" finds "aa", "", "b", "" (the `b` was skipped), and `a??` on "aa"
  finds "", "a", "", "a", "". `split` still skips empty matches (BUG-416's choice), where
  Python 3.7 splits on them.

- **V route: `Reflect` and `Progress`.** Both were refused on the V route by their names. `Reflect.className`, `fieldNames` and `fieldTypes` are answered where the program is written, from the class's declaration (its name, its fields in the order declared, static fields left out, their types as written), where the Zig route looks an object's type tag up in three tables; the value asked about is still evaluated. `Reflect.hostKind` is the kind of the value's static type and evaluates nothing (an optional is `nil` whatever it holds, a char an `int`, a struct, an enum and a container a `ref`), as on the Zig route. `Progress.bar(total, label)` with `tick()` and `done()` draws on a terminal's standard error and nowhere else, as the Zig route's `std.Progress` does. `test/v_reflect_test.zbr` and five corpus programs print the same lines on both routes. An instance of a generic class is named by the spelling agreed for both routes in #154 (`Pair(str, int)`, never a backend's name); the Zig route still prints `unknown` there, so that line is held on the V route alone until it does. Refused at emit by name, with nothing written (`test/v_reflect_refused_test.zbr`): `hostKind` of a function value, the fields of an instance of a generic class (the routes have not settled them), the text of a bar, and `Reflect` of a value that is not an object of a class of the program (which the Zig route does not compile: #163). The row went red under eleven planted faults.

- **V route: `Regex`.** Any use of `Regex` was refused on the V route ("the V runtime has no Regex yet"). The V runtime now carries the Zig runtime's engine read line by line (the same parser and Thompson NFA, over bytes; V's own `regex` module is another dialect and none of it is used), so `Regex.compile(pattern)` and `Regex.compile(pattern, flags)`, `match`, `test`, `find`, `findAll`, `split`, `replace` and `groups` answer as on the Zig route: eleven corpus programs and `test/v_regex_test.zbr` (106 patterns chosen where two engines could part: which alternative wins, what a lazy quantifier leaves, an empty loop iteration, a group's number under a counted repeat, classes, word and line edges, the flags, `{` without a number, bytes past 127, an empty match in `findAll`, `split` and `replace`; every method on each) print the same lines on both routes. `groups` returns a list whose elements may be `nil`, which V's generics cannot carry as a type argument (`ZList[?string]`: "cannot use Option type name as concrete type"): on the V route it is a list type of the runtime's own that has what is READ of such a list (`count()`, `.len`, `at(i)`, `[i]`, a `for` loop, `print`, `==`); another `List` method on it, and a declared `List(str?)` to keep it in, are refused by name with nothing written (`test/v_regex_groups_refused_test.zbr`). The row went red under fifteen planted faults. Found by the first program this let through (`test/bug531_chain_runtime_recv_test.zbr`): `StringBuilder().toString()` on a builder made where it is used was V's dump of the runtime's struct (32 bytes where the Zig route has the empty text) while the emit said nothing was refused; it is the builder's text now.

- **A `StringBuilder` shows its text; a `CsvTable` or `CsvWriter` is refused where it would show (GH-161).**
  `print(sb)` and `"${sb}"` showed the builder's bytes as numbers (`[120, 121]` for `xy`):
  a StringBuilder and a `List(byte)` are the same type in the emitted Zig, and the shared
  formatter could not tell them apart. Codegen now chooses from the checked type, so a
  StringBuilder shows the text `sb.build()` returns (with `${sb:>8}` padding it, and `nil`
  for a nil `StringBuilder?`) while a `List(byte)` still shows its bytes. A `CsvTable` or
  `CsvWriter` in `print`, a `${...}` hole, `.toString()` or `.join()` -- itself, or inside a
  list, map, optional, tuple or class field -- is refused at `-c`, naming what to show
  instead (`t.rows()` / `t.get(row, name)`; `w.build()`); it printed the runtime's own struct
  (`_CsvTable{rows: ...}`). A user type of the same name is not affected. A fixed array now
  shows like a list, which is what an `HttpResponse`'s headers are: they printed each name
  and value as bytes and print `[["Content-Type", "text/plain"]]` now. A StringBuilder held
  INSIDE a list or a class field still shows its bytes (the formatter sees only the Zig type
  there; open on GH-161). test/gh161_print_runtime_text_test.zbr and three fail fixtures.
- **V route: `Log.setLevel` / `Log.setOutput` read a word held in a variable (#156's V half).**
  The V runtime maps a held word as the Zig runtime does (`zlog_level_named` /
  `zlog_output_named`, the same words and the same stopping sentence), and `"error"` is
  `"err"`. tools/v_check.sh's Log row compares test/v_log_test.zbr,
  test/gh156_log_word_var_test.zbr and test/gh158_log_set_file_test.zbr on both routes,
  requires the unknown-word stop in the same words, and the two literal-word fail fixtures
  refused by the checker with no `.v` written. QUICKSTART no longer says the V route needs
  a literal.
- **V route: `HttpResponse` is a value a program can build.** `HttpResponse.ok(text)`, `.notFound(text)`, `.err(text)`, `.new(status, text)` (each argument optional, with the Zig route's defaults: `""`, `"Not Found"`, `"Internal Server Error"`, 200) and the bare `HttpResponse(status, text)` were written as calls on a name V does not know while the emit said nothing was refused, so `test/csv_test.zbr` and `test/bug250_httpresponse_ctor_test.zbr` did not build there. They build the runtime's response now; `withHeader(name, value)` answers a new response and leaves the first as it was; `status` is a `uint16` (it was an `i64` in the V runtime) and `text` a `str`; a status outside `uint16` stops the program in the Zig route's words. A program that only builds responses no longer imports `net.http` (the import follows a request). Refused by name: `.headers` (no Zebra type spells a list of pairs) and a response's text (print, a hole, `toString()`). `test/v_http_response_test.zbr` and `test/bug250_httpresponse_ctor_test.zbr` are compared on both routes in the gate; `test/csv_test.zbr` reads a file by a path from the repository's root and is identical on both routes when run from there.

- **V route: a runtime value as text.** `print(x)`, a `${x}` hole and `x.toString()` of a `UriResult` or a `SysRunResult` were V's own dump of the runtime's struct (`ZUriResult{` and a field a line; `Option(ZUriResult{...})` for the optional `Uri.parse` returns) while the emit said nothing was refused. They are now the Zig route's text, `UriResult{scheme: "http", host: "h", path: "/p", query: "q", port: 8}`, with `nil` for an optional that is nil, also as an element of a printed list or map. The text of a runtime HANDLE (`CsvTable`, `CsvWriter`, `StringBuilder`, `Timer`, `Random`, `SqliteDb`, `SqliteRow`, `DynLib`, `SysProcess`, `HttpResponse`) is refused by name at emit: the Zig route writes the runtime's own record there (`_CsvTable{rows: ...}`, a builder's bytes as numbers), which is no part of the language, and the V route wrote a different record. `test/v_runtime_text_test.zbr` is compared on both routes; `test/v_runtime_handle_text_test.zbr` must be refused once per handle (three of the ten are in it).

- **GH-159: `Csv.parse` kept no empty field before a line's end, and put text after a
  closing quote in the wrong column.** `Csv.parse("a,\nb")` read as `[a]` `[b]` where
  `"a,"` at the end of the text read as `[a, ""]`; so `name,note` / `Alice,` gave Alice a
  row of one field, and a row `CsvWriter` wrote with an empty last field (`plain,` CR LF)
  did not read back whole. It is two fields now. And `"ab"c,d` read as `["", "abd"]`:
  the character after the closing quote was dropped and the quoted text joined the next
  field behind an empty one. It reads as `["abc", "d"]` now, the text joining the same
  field, which goes on as a bare one (Python's csv reading). **Both routes, one change:**
  `_csv_parse` in the Zig runtime and `zcsv_parse` in the V runtime. A program that read
  such text gets other rows than before; besides this change's own two fixtures no CSV
  text in the tracked corpus is of either kind (the five tests and one fail fixture that
  call `Csv.parse`, and `test/texts/MAR.csv`, were read for it), and no recorded output
  in `tools/output_baseline.txt` moves. Held by
  `test/gh159_csv_empty_field_test.zbr` (asserts, red on the runtime before the change)
  and by five lines of `test/v_csv_test.zbr` that moved, both compared on both routes in
  `tools/v_check.sh`'s csv row.

- **GH-157 and GH-152 on the V route.** `Math.popcount` / `clz` / `ctz` count the 64-bit
  two's-complement pattern of their argument, as the Zig route does since GH-157: `-1` is
  `64 0 0`, the smallest int `1 0 63`; a narrower signed value is widened with its sign
  first (an `int8` -1 has 64 bits set), an unsigned one by its value (a `uint8` 255 has
  8). Until 2026-12-23 a negative argument stopped this route ("Math.popcount: -1 is
  negative"). Held by the rest-of-Math row of `tools/v_check.sh`:
  `test/gh157_bitcount_negative_test.zbr` and the new `test/v_bitcount_test.zbr` (the
  sized and unsigned arguments) are identical on both routes; with the stop put back, and
  with `clz` counting a 32-bit pattern, they went red while the older Math fixture stayed
  identical. For GH-152: the five guard shapes `test/v_branch_guard_test.zbr` had held
  back until the Zig route had them are in it (a guard on a string arm, a range arm
  beside a guard, a guard that reads its struct arm's binding, a local read only in a
  guard, an all-returning guarded branch with an else), and
  `test/gh152_branch_guard_test.zbr` is compared on both routes. That test found one
  thing here: a `bool` branch with `on true` and `on false` and no else, both arms
  returning, did not build ("missing return at end of function": its match was closed
  with an empty else). Such a branch is now every value on this route too.

- **`Csv` on the V route.** `Csv.parse`, `Csv.parseFile`, the table's `rowCount` /
  `colCount` / `header` / `row` / `rows` / `dataRows` / `get`, and `CsvWriter()` with
  `writeRow` / `build`. Until 2026-12-23 any use of `Csv` was refused ("the V runtime has
  no Csv yet"). The V runtime's reader is the Zig runtime's state machine, state for
  state. Held by `tools/v_check.sh`'s csv row: `test/bug242_csv_roundtrip_test.zbr` and
  the new `test/v_csv_test.zbr` (some forty texts and the rows each reads as, the
  readers, a file, the writer) print the same lines on both routes. Eight faults planted
  in the V runtime each turned the new fixture red while the older test stayed identical
  under all eight. Two things the reader does are faults, kept the same on both routes
  and reported (torial/zebra-language#159): an empty field before a line's end is lost,
  so a row written with an empty last field does not read back whole; and a character
  after a closing quote is dropped, the quoted text joining the next field.
  `test/csv_test.zbr` is not yet through: it also makes an `HttpResponse`, which this
  route cannot make yet (V stops on it; a refusal by name is owed). QUICKSTART's Csv
  table named a method that does not exist (`t.row(i).field(name)`: `-c` refuses it); it
  now lists the calls the runtime has. The census's refused list by an emit sweep: 48 to
  46.

- **`Shell.run` on the V route.** `Shell.run(cmd)` hands the text to the system's
  interpreter (`cmd /c` on Windows, `sh -c` elsewhere) and answers what the command wrote
  to standard output followed by what it wrote to standard error, whatever it exited
  with, as the Zig route does. Until 2026-12-23 any use of `Shell` was refused ("the V
  runtime has no Shell yet"). Held by `tools/v_check.sh`'s shell row: `test/shell_test.zbr`,
  `test/bug245_shell_process_run_test.zbr` and the new `test/v_shell_test.zbr` print the
  same lines on both routes. The new one is what the two older tests let through: with the
  streams joined the other way round, and with standard error dropped, both older tests
  stayed identical and only it went red. The emitted program was also built and run under
  Linux (gcc, WSL) for the `sh -c` branch; the Zig route's side there is CI's to compare.
  One thing the fixture records and does not judge: on Windows a quoted argument reaches
  `cmd` with its quotes backslash-escaped on both routes (`echo "two words"` answers
  `\"two words\"`). The census's refused list by an emit sweep: 50 to 48.

- **`Log` on the V route.** `Log.debug` / `info` / `warn` / `err` (and `error`), `setLevel`,
  `setOutput`, `timestamp`, `json` and `setFile` write what the Zig route writes, where it
  writes it: `[INFO ] msg` with the level word padded to five, `[INFO  <second>] msg` with
  the stamp on, standard error unless `Log.setOutput("stdout")`, a line under the level
  not written, and `Log.json` as `{"ts":..,"level":"..","msg":".."}` (`"data"` when not
  empty; the quote, backslash, newline, return and tab escaped) to standard error whatever
  the level. Until 2026-12-23 any use of `Log` was refused ("the V runtime has no Log
  yet"). Held by `tools/v_check.sh`'s log row: `test/log_test.zbr`,
  `test/log_json_test.zbr` and the new `test/v_log_test.zbr` agree on standard output, and
  the row compares the two routes' standard error as well (stamps masked, and within five
  minutes of each other). Watched red six ways. Three things are not the Zig route's:
  - `Log.setFile(path)`: the V runtime appends every `Log.json` line to the file and
    copies it to standard error, which is what the Zig runtime is written to do; there a
    file once set loses the lines altogether (zebra-language#158). Held on the V side only
    until that is settled.
  - `Log.setLevel("error")`, a level that is not a literal, and a `Log.setOutput` word that
    is not a literal are refused by name at emit. The Zig route passes `-c` on all three
    and then stops in zig on the first two and never reads the third (zebra-language#156);
    the row checks that it still does, so a fix there shows up here.
  The census's refused list by an emit sweep: 51 to 50.

- **`Uri.parse` on the V route.** `Uri.parse(s)` gives the same `UriResult?` as on the Zig
  route: the same five parts (`scheme` `host` `path` `query` as they stand in the text,
  nothing decoded; `port`, 0 when the text names none) and nil for the same texts. The Zig
  route's parser is Zig's `std.Uri.parse`; the V runtime's `zuri_parse` is that function
  read line by line (V's `net.urllib` decodes, and refuses other texts): the last `@` ends
  the user's part, the last `:` outside it and outside a bracketed host begins the port, a
  port is what `parseInt(u16)` reads (one sign, `-` only before zeros; underscores between
  digits), a host is 1 to 254 bytes. `UriResult` may be named as a type, and its fields
  are typed (`u.host.upper()`, `u.port + 1`). Until 2026-12-23 any use of `Uri` was refused
  ("the V runtime has no Uri yet"). Held by `tools/v_check.sh`'s uri row:
  `test/uri_test.zbr` and the new `test/v_uri_test.zbr` (fifty-odd texts where two parsers
  could part ways) print the same lines on both routes; watched red five ways (the first
  `@`, a port of seventeen bits, a host of 255 bytes, a scheme that begins with a digit, a
  port that ends in an underscore). **The Zig route's answers are the pinned zig's**: under
  Zig 0.16 two of those texts answer otherwise (`http://a@b@c:9/` has the host `b@c`, and a
  host of 255 bytes parses), which the row's control checks for by name. The census's
  refused list by an emit sweep: 52 to 51.

- **`Uri.parse` answered two texts differently before the Zig 0.17 toolchain, and no entry
  said so.** On the Zig route `Uri.parse` is the toolchain's `std.Uri.parse`. When the pin
  moved from Zig 0.16 to 0.17.0 (2026-10-04, 0079ced) two answers moved with it: the user's
  part of an authority now ends at the **last** `@`, where it ended at the first
  (`http://a@b@c:9/`: the host was `b@c` and is `c`), and a host of more than 254 bytes is
  now nil, where any length parsed. Found 2026-12-23 by running one fixture under both
  toolchains. QUICKSTART now says which `@`, the 254 bytes and the rest of what the parser
  does, and names `test/v_uri_test.zbr` as the contract on both routes: a toolchain change
  that moves one of its lines is a CHANGELOG entry.

- **`Mime` on the V route.** `Mime.fromExt(".png")` and `Mime.toExt("image/png")` answer
  as on the Zig route: the V runtime has the Zig runtime's two tables (31 extensions, 20
  types), and what the tables do not hold answers the same too (another letter case, an
  extension without its dot and the empty text are `application/octet-stream`; a type with
  no extension in the second table, `font/ttf` among them, is `""`). Until 2026-12-23 any
  use of `Mime` was refused ("the V runtime has no Mime yet"). Held by `tools/v_check.sh`'s
  mime row: `test/mime_test.zbr` and the new `test/v_mime_test.zbr` (every pair of both
  tables by name) print the same lines on both routes, and the two runtimes' tables are
  read from both files and must be the same pairs, so a pair added to one runtime alone is
  refused by the row though no fixture names it. Watched red three ways (a pair's type
  changed, a pair only the V runtime has, the unknown type's answer changed). The census's
  refused list by an emit sweep: 53 to 52.
- **`orelse` on a value that cannot be nil is refused at -c (GH-160).** `f() orelse "b"`
  with `f(): str`, `5 orelse 3`, or `"x".toInt() orelse 0` passed the front end and failed
  inside zig ("expected optional type, found 'str'"). When the left side's type is known to
  be a number, str, bool, list or map and not optional, `-c` refuses it at the operator,
  naming the type: drop the `orelse`, or make the value optional. An unknown type is not
  refused. test/fail_fixtures/gh160_orelse_plain_fail.zbr; the controls are
  test/gh160_orelse_still_handles_test.zbr.
- **`Log.setFile(path)` writes its lines (GH-158).** After `Log.setFile(path)` the file
  was created and stayed empty, and each `Log.json` line was lost from standard error too:
  the write position came from `stat` on a handle opened write-only, which Windows refuses,
  and that failure returned before the standard-error copy. The file is opened readable,
  its size read once, and each line appended; the standard-error copy is never skipped,
  and a path that cannot be opened is said on standard error. QUICKSTART's row claimed
  setFile redirected all log output; it says what it does now: `Log.json` lines go to the
  file as well, `info`/`warn`/`err` lines do not. test/gh158_log_set_file_test.zbr.
- **`Log.setLevel` / `Log.setOutput` with the word in a variable (#156).** The argument
  was never read when it was not a literal: `setLevel(lv)` failed inside zig, and
  `setOutput(o)` wrote to standard error whatever `o` held. Both map a held word at run
  time now, stopping the program with the word named if it is not a level or a stream. A
  literal word that is neither is refused at `-c` (`setLevel("loud")`; `setOutput("stdot")`
  used to mean standard error), and `setLevel("error")` is the same as `"err"`, as
  `Log.error` is `Log.err`. test/gh156_log_word_var_test.zbr and three fixtures.

- **Generic defs on the V route.** `def identity(T)(x: T): T`, called `identity(int)(42)`,
  is now one plain def per instance the program names (`identity_int`, `identity_str`,
  `pair_up_int_str`), by the rewrite that makes a generic class one plain class per
  instance: a def that calls another by its own parameter (`identity(T)(x)`), builds a
  `List(T)` or names `Box(T)` brings those instances with each of its own. A generic def
  no call names is written nowhere and said in a comment, as the Zig route's comptime
  function nobody calls. Until now the DECLARATION was written `fn identity(x T) T`,
  which V does not take, so a program that only declared a generic def failed to build
  under "nothing refused", and a call was refused ("a call on a call's result"). A
  generic def that is a class's member is still refused by name where it names an
  instance by its own parameter. Held in `test/v_generic_defs_test.zbr` (identical on
  both routes under V 0.5.3 and c4dee97; the row red with the instances not written;
  `-prod -check` under both collectors; optimised clang); `generic_fn_test` leaves the
  refused list: 54 to 53. Two checks of the generic classes row used a generic def as
  their refused thing and were moved to things still refused (a member generic def, an
  unmapped Reflect call).

- **Inline function types on the V route, and a call through a function value.** `def(P): R`
  written where a type stands (a parameter, a result, a typed local, a field, a List's
  element, a HashMap's value, nested inside another, with no result) is now V's own
  anonymous function type `fn (P) R`; it was refused ("a type the subset does not spell").
  A call through a value of a function type or of a named `sig` -- a local, a parameter, a
  field -- now has its result's type on the V route. It had none, for a sig as well, so a
  class such a call gave was printed by V's own dump (`&Pt{...}`) where the Zig route
  prints `Pt{x: 7}`: a wrong answer, found by the row's red. And `adder(2)(40)`, a call on
  a call's result, is written when the inner call gives a function (the inner call runs
  before the arguments, as on the Zig route: `fab`, not `abf`, in a logged probe). Held in
  `test/v_fn_type_test.zbr` (identical on both routes under V 0.5.3 and c4dee97; `-prod
  -check` under both collectors; optimised clang). Five census programs leave the refused
  list and run identically (fn_type_annotation / infer / nested, bug233, toplevel name
  collision): 59 to 54. Met on the Zig route while writing the fixture, and worked round
  in it: a closure a function returns cannot read a function-typed name ("whose type is
  not known here"), and a function that captured a value does not go into a List or a
  HashMap of a function type.

- **Enum order on the V route, and backed enums.** Zebra orders enum values by the
  position they are declared at, a backed enum included. On the V route `Color.red <
  Color.green` was written as V's own `<`, which V does not define for an enum ("only `==`
  and `!=` are defined on `enum`": a build failure under "nothing refused"); a bare
  `.sort()` of a List of enum values was refused; and a backed enum (`enum Pri(int)` with
  values) was refused whole. Now every enum gets `zr_pos()`, its declared position, and
  `<` `<=` `>` `>=` and the bare sort are written over it, so a backed enum whose values
  are 5, 1, 3 compares and sorts by position on both routes. A backed enum is written with
  its declared values (`enum Pri as i64 { hi = 5 ... }`), which is what an `extern def`
  sees: it reaches C as its integer on both routes (the row passes 7 through `llabs`).
  Refused by name: an `extern def` taking an enum with no base type (the Zig route's own
  compiler refuses it; V would pass the position) and a chained comparison of enum values
  (`a < b < c`; write it with `and`). `bug609_enum_order_test` and `backed_enum_test` are
  identical on both routes; held in `test/v_enum_order_test.zbr`. The census's refused
  list: 60 to 59.
- **Nine V-route mappings that no program had compared with the Zig route are now held.**
  After `Terminal.write`'s wrong answer (below), every `Namespace.method` the V emitter
  maps (96 of them) was set against the programs that run on both routes: the fixtures of
  `tools/v_check.sh` and the census's identical programs. Fifteen were called by none.
  Nine of them are in `test/v_fs_more_test.zbr` now and agree: `File.copy` / `isDir` /
  `listDir`, `Dir.list` / `walk`, `sys.cwd` / `setenv` / `selfExe` / `writeStdout`. Six
  remain mapped and uncompared, each needing a harness a plain program is not:
  `DynLib.open`, `Http.post`, `sys.err`, `sys.exec_inherit`, `sys.readBytes`,
  `sys.spawnPipedIn`.
- **`Terminal` on the V route: a colour word is no longer printed.**
  `Terminal.write("hello", "green")` was written there as `print('hello' + 'green')`, the
  text and then the WORD green, and the two-argument `writeln` as a `println` of two
  arguments, which V refuses; both under "nothing refused". `isTty`, `width` and `height`
  were refused by name. Now a write with a colour goes through the runtime's `zterm_print`,
  which does what the Zig route's `_term_print` does: the colour's escape before the text
  and a reset after it only when standard output is a terminal and a colour word was
  given, the bare text otherwise. `isTty` asks whether standard output is a terminal;
  `width` and `height` are 80 and 24, the Zig route's own answers (it does not ask the
  terminal). `terminal_test` is identical on both routes. A pipe cannot show the colour
  itself, so the terminal row of `tools/v_check.sh` also holds the two runtimes' tables of
  nine colour words and escapes against each other (watched red with one escape changed).
  The census's refused list: 61 to 60.
- **Tuples of four and five on the V route.** The runtime spelled a tuple of two and of
  three, and the route refused any other ("a tuple of 5 (the runtime spells 2 and 3)").
  It now spells two to five: shown whole, read by index (`t.4`), taken apart
  (`var (a, b, c, d) = quad()`), and a list of them walked by a loop of as many names.
  `bug253_tuple_index_high_test` is identical on both routes; held in
  `test/v_destructure_test.zbr`. One cost, said by name when met: the two new tuples are
  written over two more of V's one-letter parameters, so a `class`, `struct` or `sig` named
  `G` or `H` is refused on this route as `A`, `B` and `D` already were (vlang/v#33210; no
  program of the corpus has one). The type-letter row of `tools/v_check.sh` holds the
  runtime's letters against the emitter's list and refuses a runtime that gains one
  unlisted. The census's refused list: 62 to 61.
- **`m.entries()` as a value on the V route.** Only the two-name loop over it was written
  there; `var e = m.entries()` had no type, and what was then done with `e` was refused
  (".sort (needs the receiver's type or a closure)"). It is now the pairs as a list of
  their own, `List((K, V))`, in the map's order: counted, sorted by a comparator, read by
  index, walked by a two-name loop, and a snapshot (a later change to the map does not
  reach it). `hashmap_entries_test` is identical on both routes; held in
  `test/v_map_entries_test.zbr`. The census's refused list: 63 to 62.
- **A literal takes the type of its place on the V route.** `[]` and the bare `List()` /
  `HashMap()` have no type of their own; a typed `var` and a field's default gave them one,
  and everywhere else the route refused them ("a list literal without an element type",
  "an untyped HashMap() where the emitter does not know the target's type"). They now
  take the type of the place they are written into as a return value (`return []`), an
  argument (`countOf([])`), a named field of a constructor (`Holder(items: [])`) and a
  field assigned (`h.items = []`). `bug239_empty_list_literal_test` and
  `hashmap_init_patterns_test` are identical on both routes; held in
  `test/v_place_literal_test.zbr`. The census's refused list: 65 to 63.
- **`Math.log2`, `log10`, `asin`, `acos`, `atan` and `trunc` on the V route.** The six were
  refused there by name, though the `Math` table has had them from the start. Each is V's
  function of the same name, an integer argument converted to a float first, the result a
  float. `trunc` is exact; the other five are series functions (close, the last digit the
  route's own). `math_test` is identical on both routes; held in
  `test/v_math_more_test.zbr`, the series results printed rounded. The census's refused
  list: 66 to 65.
- **A loop over a list of triples on the V route.** `for n, s, b in triples` was refused
  by count ("for with 3 loop variables"). A loop with as many names as the tuples of the
  list it walks have values now takes each tuple apart for two names or three, `_`
  skipping a value (`for x, _, z in triples`), with a filter that may read the names
  (`for n, _ in pairs if n > 1`); over any other list two names stay the index and the
  element. `for_tuple_test` and `gh63_inferred_tuple_loop_test` are identical on both
  routes; held in `test/v_destructure_test.zbr`. The census's refused list: 67 to 66.
- **Generic classes run on the V route.** A class or an interface with type parameters was
  refused there by name. It is now written as one plain class per instance the program
  names (`class Stack(T)` as `Stack_int` and `Stack_str`), which is what the Zig route's
  comptime instantiation amounts to. It is done as a rewrite of the whole program before any
  pass of the emitter runs (`GxLower` in `selfhost/CodeGenV.zbr`, after the namespaces are
  lowered and before the statics are hoisted): each generic declaration is replaced, where
  it stood, by its instances in the order the program first names them, the type parameters
  replaced by the instance's arguments all through the signatures AND the bodies (as a type,
  `var x: T`, and where an expression stands, `List(T)()`), and every use of an instance
  anywhere in the program -- a type, a constructor `Stack(int)()` -- names the plain class.
  No pass after it knows a generic class exists, so none can read a body under the wrong
  instance. Step 1's walk supplies the instances (a use inside a generic body once per
  instance of that body, to a fixed point). What follows from the shape: a `static var` is
  each instance's own (`Tally(int)` and `Tally(str)` count separately); `x is Stack` with no
  arguments is true of any instance (each is asked in turn; on a value that is not a name it
  is refused, since that would evaluate the value once per instance); a constraint
  (`T where T implements Ranked(T)`) needs nothing at run time, the call being a plain call
  in each instance; a generic declaration nothing instantiates is written nowhere and said
  in a comment of the V file; a print shows an instance by its Zebra spelling,
  `Pair(str, int){left: "a", right: 1}`, never the V name. Refused by name, as before or
  newly: a generic class named with no type arguments (`var s: Stack = ...`), an instance
  named by a type parameter of a def's own (`def f(U)(x: U): Stack(U)?`), an instance whose
  flattened name the program declares, two spellings under one V name, a type argument the
  walk cannot spell. Proof that the rewrite changes nothing it should not: forced onto all
  465 census programs, with a generic class in them or not, the 388 that emit wrote
  byte-identical V and the 77 refused said the same words; with one copied field
  deliberately dropped from the rewrite, 33 programs differed. `test/v_generic_classes_test.zbr`
  and the reworked `test/v_generic_instances_test.zbr` print the same on both routes; the
  generic classes row of `tools/v_check.sh` holds the nine instance names, the statics and
  the printed spelling (a V-only program) and the four refusals, watched red three ways
  (the binding dropped, the statics hoisted first, the V name printed). All nine census
  programs refused for a generic class are identical on both routes
  (`generic_stack_test`, `generic_iface_test`, `generic_constrained_test`, `generic_is_test`,
  `generic_tostring_test`, `generic_invariant_test`, `bug083_generic_implements_test`,
  `bug418_generic_hashmap_field_test`, `tc_iface_generic_match_test`); the census's refused
  list goes from 78 to 67. Three smaller things the nine needed, each a gap of its own: a
  field whose default is a bare constructor takes the field's type
  (`var data: HashMap(K, V) = HashMap()`); a tuple type where an expression stands is
  spelled (`List((int, str))()`); and a two-name loop over a list of pairs takes each pair
  apart as the Zig route does (`for n, s in pairs` was written as index and element, a V
  build failure under "nothing refused" once that constructor was no longer refused:
  `loopvar_types_test`, `bug360_nested_entries_loop_test`; held in
  `test/v_destructure_test.zbr`). Not on the Zig route yet, and so not in a both-routes
  test: a generic class's `static var` does not build there, and a print shows Zig's type
  names (the open issues #155 and #154).
- **Generic classes on the V route, step 1: the instances a program names.** A class or
  an interface with type parameters is still refused on that route, and nothing new is
  emitted. What is new is the walk the rest will stand on (the plan: one concrete V class
  per instance, agreed with the Zebra seat): every type and every constructor call in every
  module is read for `Name(args)` of a generic declaration; a use inside a generic body is
  taken once per instance of that body, to a fixed point (`Cache(str, int)` holding a
  `Stack(V)` brings `Stack(int)`); each instance is known by its Zebra spelling and given a
  flattened V name (`Stack(List(int))` is `Stack_List_int`, `Stack(int?)` is
  `Stack_Opt_int`, `Stack((int, str))` is `Stack_Tup_int_str`). The refusal of a generic
  class now says what was found: "class Stack with type parameters (the program names 2:
  Stack(int) as Stack_int, Stack(str) as Stack_str)", or that the program names no instance
  of it. Refused by name beside it: an instance whose flattened name the program already
  declares, two spellings that flatten to one name, an instance that still names a type
  parameter nothing binds, and a type argument the walk cannot spell. Never renamed
  silently. `test/v_generic_instances_test.zbr` (an ordinary program on the Zig route) and
  the generic instances row of `tools/v_check.sh`, watched red with the fixed point off.
  Over the nine generic programs of the census the walk names 15 instances. (Found on the
  way, the open issue #153: a constructor with a compound type argument does not build on
  the Zig route, `Name(T?)?` loses its argument, and `-c` does not compare two instances'
  arguments.)
- **The static `Random.*` on the V route is the Zig route's stream.** `Random.seed`,
  `randFloat`, `randBool`, `bytes`, `choice`, `shuffle`, `weighted`, `gaussian()` with its
  defaults, and the instance methods `rng.nextBool()` / `rng.bytes(n)` were refused by
  name (or, for `nextBool`, written and not declared), and `Random.randInt` drew from V's
  own generator, so a seeded program could not print the same on both routes. The statics
  now share one `ZRandom` (the generator `Random.new` already handed out: Xoshiro256++
  seeded as Zig's DefaultPrng), seeded by the system on first use or by `Random.seed(n)`,
  and every draw is transcribed from Zig's std: `boolean` is a draw's lowest bit, `bytes`
  is `Xoshiro256.fill` (whole draws low byte first, one more draw for a remainder),
  `choice` indexes by `uintLessThan(len)`, `shuffle` swaps each i but the last with a j in
  [i, len), `weighted` walks one float draw down the weights. The defaults are the Zig
  route's (`randInt(0, 100)`, `bytes(16)`, `seed(0)`, `gaussian(0.0, 1.0)`). `gaussian`
  goes through sqrt, log and cos, so its last digit is the route's own (the open issue
  #149's rule); the test prints it to six places. One difference stays, and QUICKSTART's
  `Random` section says it: the Zig route keeps a stream a thread, this route one a program
  (under a lock: concurrent draws interleave, they do not race). `test/v_random_seeded_test.zbr`: 17 lines,
  the same on both routes; `random_test`, `random_instance_test` and `stdlib_misc_test`
  are identical.
- **A `branch` arm with a guard, and one with a struct pattern, on the V route.**
  `on 7 if x > 5`, `on Shape.circle as r if r > 5.0` and `on Point(x: 0) as q` were refused
  by name. V's `match` has neither form, so a branch that uses one is written as the Zig
  route lowers it: the subject once, then each arm as an `if` under a flag, in order. A
  guard that fails leaves the flag down and the next arm is tried; a binding is bound
  before its guard reads it; several values are alternatives and a range is its two ends;
  an arm's test goes through the emitter's own `==` (a string, an enum member). A subject
  that is an object stays the object (V copies a `mut` parameter's struct on `t := a`, and
  `as d` would then change the copy). With no `else` and no arm matched nothing runs, as
  this route's plain match does today; that case is to be refused at `-c` on both routes
  (QUICKSTART 9: a branch that can match nothing needs an `else`; the open issue #152), so
  no run-time arm is written for it. `test/v_branch_guard_test.zbr`: 10 lines, the same on
  both routes; `branch_guard_test`, `branch_struct_test`, `bug268_branch_int_test` and
  `crossmod_struct_pat_test` are identical. (Five shapes are left out of the test because
  the ZIG route gets them wrong or does not build them, the open issue #152: a guard on a
  string arm, a range arm beside a guard, a struct-pattern guard that reads its binding, a
  local read only in a guard, and a guarded branch with an `else` whose arms all return.
  The V route runs all five.)
- **Destructuring on the V route.** `var (lo, hi) = f()` (a tuple's positions) and
  `var {x, y} = p` (a struct's or a class's fields by name) were refused ("a statement kind
  the subset does not spell (destructure, contract, yield)"). The value is written once,
  into a temporary, and each name is then declared through the function a plain
  `var lo = t.0` / `var x = p.x` goes through, so it gets what any local gets: its type,
  its rename off a function or a module var of the same name, its cell when a lambda
  shares it, and the acknowledgement V wants for a name nothing reads. `_` skips a
  position. A positional destructure of a value the emitter knows is no tuple is refused
  by name. `test/v_destructure_test.zbr`: 13 lines, the same on both routes;
  `tuple_test`, `tuple_smoke_test`, `struct_destruct_test` and
  `struct_destruct_func_test` are identical. (A destructured name that a lambda ASSIGNS
  builds here and prints what a plain local would; the Zig route does not build it, the
  open issue #151, so the test only reads such a name in its lambda.)
- **The list helpers over class objects, and `sortBy` with a comparator, on the V
  route.** `any` / `all` / `find` / `filter` / `map` / `reduce` over a list whose elements
  are references (a class, an interface, a list) were refused by name, and
  `xs.sortBy(def(a, b) = ...)` was refused as "a key of type bool". The runtime's helpers
  take `fn (T) R` with T the reference; V writes a lambda's reference parameter `mut x T`,
  which is another function type. So a lambda handed to one of them takes the reference as
  the helper passes it (`zr_p_x &T`) and rebinds it as its own mutable name on its first
  line; a free def passed by name over such a list goes through a closure of the helper's
  type. The object the lambda sees is the list's own (a change made inside is seen after,
  and `find` / `filter` answer the same objects). `sortBy` with two parameters is the
  comparator sort `sort(cmp)` already had (stable, as `std.mem.sort` is); with one, the
  key's type is the lambda's declared result or its expression's with the parameter read
  as the element (`pts.sortBy(def(p) = p.dist())`). `test/v_list_lambda_refs_test.zbr`: 20
  lines, the same on both routes; `sort_test` and `bug420_423_newcomer_numbers_test` are
  identical.
- **The `DateTime` core on the V route.** It had `DateTime.now()` alone, and a method on
  one was written through as V (`now.timestamp()`), which did not build. Now:
  `DateTime.of(y, m, d)` / `of(y, m, d, h, min, s)`, `fromEpoch(ms)`, `local()`; the fields
  `year`, `month`, `day`, `hour`, `minute`, `second`, `weekday`, `epoch_ms`,
  `offsetMinutes`; `addDays` / `addHours` / `addMinutes` / `addSeconds` / `addMonths` /
  `addYears`; `before` / `after` / `equals` / `daysBetween` / `secondsBetween` (the other
  moment is now when none is given); `timestamp`, `toEpoch`, `toIso8601`, `format`; `==`
  and `<` and their kin by the instant. A transcription of the Zig route's `_dt_*` into
  `zebra_rt.v`, the same integer arithmetic step for step (floor division throughout, so
  a moment before 1970 reads right). `print(dt)` shows what the Zig route shows.
  `dt.inZone(...)` and `dt.inCalendar(...)` are refused by name (zones and calendars are
  not on the V route yet), and so is a member a DateTime does not have.
  `test/v_datetime_core_test.zbr`: 48 lines, the same on both routes (year 1 to 9999, the
  leap years 1900 / 2000 / 2024 / 2100, month ends, ten format patterns);
  `stdlib_additions_test` is identical (it also wanted `Random.gaussian`, new here: one
  Box-Muller deviate from the unseeded generator, as the Zig route's).
- **`Path`, `File.size` / `isFile` / `writeLines`, `Hash.crc32` / `xxHash64` and `Base64`
  on the V route.** Refused until now ("Path.ext", "`zfile_size` (the emitter writes it;
  zebra_rt.v does not define it)", "the V runtime has no Base64 yet"). `Path.ext` /
  `extension` / `isAbsolute` / `absolute` are new there. **Changed:** `Path.dirname`,
  `basename` and `stem` were V's `os.dir` / `os.base` / `file_name`, which are other
  functions (`dirname("file.txt")` was `.` where the Zig route says `""`; `stem(".bashrc")`
  was `""`); they are the runtime's own now, after `std.fs.path`'s root and components (a
  leading separator; on Windows also a drive with the separator after it, a UNC share, a
  device prefix). `Hash.crc32` is the IEEE CRC-32 and `Hash.xxHash64` XXH64 with seed 0,
  both written out in `zebra_rt.v` (the known values: `crc32("hello")` 907060870, XXH64 of
  `""` 0xef46db3751d8e999). `Base64.encode` / `decode` are the padded standard alphabet and
  `encodeUrl` / `decodeUrl` the unpadded URL-safe one; a decode is nil for a character
  outside the alphabet, a wrong length or padding and leftover bits that are not zero, as
  `std.base64`'s is (V's `encoding.base64` decodes garbage without a word, so it is not
  used); `s.encodeBase64()` / `s.decodeBase64()` are the same functions.
  `test/v_path_hash_b64_test.zbr`: 53 lines, the same on both routes (the path cases are the
  portable ones of Zig's own tables); `stdlib_path_test` and `file_io_test` are identical.
- **QUICKSTART says which of `Math` is exact** (the open issue #149; agreed between the
  two seats). Exact, the same double on every route, C compiler and platform: `sqrt`,
  `abs`, `floor`, `ceil`, `round`, `min`, `max`, `clamp`, `lerp`, `toRadians` /
  `toDegrees`, the constants, the integer functions. Only close, the last digit the
  route's own as a map's order is: every series function (`sin` ... `hypot`). The exact
  list is held by `test/v_math_exact_test.zbr` (400 arguments a function from a fixed
  generator, the results folded into one hash a function, the same 13 lines on both
  routes and under optimised clang; with `lerp` written `a + (b - a) * t` the `lerp` line
  alone differs). Measured on those arguments: `tan` differs between the routes for 128
  of 400 and `hypot` for 81, and the V route's `tan` differs between tcc and clang
  `-prod` for 40, which is why the paragraph says "C compiler" too.
- **The rest of `Math`, on the V route.** Refused until now ("Math.sinh", "Math.gcd", ...;
  `Math.E` was written `math_.e`, which V does not know): `sinh` / `cosh` / `tanh` /
  `asinh` / `acosh` / `atanh`, `cbrt`, `log1p`, `expm1`, `hypot`, `isNaN`, `isInf` (V's
  `math`), `lerp` (one fused multiply-add, as Zig's `std.math.lerp`), `toRadians` /
  `toDegrees`, `gcd` / `lcm`, `wrap`, `isPowerOfTwo`, `popcount` / `clz` / `ctz` (the
  runtime's `zmath_*`, each as the Zig route computes it; a negative argument to the bit
  counts and the least int to `gcd` / `lcm` stop by name), and the constants `E`, `TAU`,
  `PHI`, `SQRT2`, `LN2`, `LN10`, `INF`, `NAN`; a constant is typed a float where the
  emitter asks, and one that does not exist is refused by name. **Not the same to the last
  digit:** the functions computed by a series are within about two units in the last
  place of the true value on each route and are not the same function on both (of 60
  arguments each: `hypot` 23, `log1p` 9, `cbrt` 6, `expm1` 6 print differently; so do the
  older `tan` 24, `pow` 31, `atan2` 10, `log` 1; `sin`, `cos`, `exp`, `sqrt`, `cosh` none):
  what the language means there is the open issue #149; the entry's test prints those to
  nine places and everything that is one IEEE operation after another whole. `test/v_math_more_test.zbr`: 38 lines,
  the same on both routes; `stdlib_math_test` is identical.
- **`any`, `all`, `find`, `filter`, `map` and `reduce` on a list, on the V route.** They
  were refused ("`ZList.any_` (the emitter writes it; zebra_rt.v declares no such method)",
  ".map (needs the receiver's type or a closure: the next slices)"). They are the runtime's
  `zlist_*` now, the Zig route's `_zebra_list_*`: in the list's order, `any` / `all` /
  `find` stopping at the first answer, `find` nil when nothing matches, a fold from the
  left. The function is a lambda written at the call (an untyped parameter is the list's
  element; `map`'s result type is the lambda's declared one or its expression's) or a free
  def passed by name. `reduce` with an untyped lambda wants its accumulator to be the
  element type (the checker's own rule); a typed lambda may fold into another type. Refused
  by name: a `map` whose result type is unknown. (Lists of class objects: the entry
  above.) Also: `s.len`
  / `xs.len` has a type (an int) where the emitter asks an expression's, and the runtime's
  `zcell` no longer has a parameter named `v` (a program global of that name did not
  build). `test/v_list_lambda_test.zbr` prints the same 19 lines on both routes;
  `any_all_test`, `list_functional_test`, `list_literal_map_test`, `for_in_guard_test`,
  `bug369_builtin_methods_ok_test`, `bug406_print_containers_test` and
  `bug758_map_filter_result_test` are identical.
- **A str's and a char's ASCII methods on the V route** (twelve census programs stopped at
  "no mapping for `isAlpha` on a V rune" and its neighbours). A char: `isAlpha`, `isDigit`,
  `isWhitespace`, `isUpper`, `isLower`, `toUpper`, `toLower`. A str: `isAlpha`,
  `isAlphanumeric`, `isPrintable` (false for the empty str), `startsWithIgnoreCase`,
  `endsWithIgnoreCase`, `containsIgnoreCase`, `indexOfIgnoreCase`, `indexOfFrom`,
  `toIntBase` (Zig's parseInt: a sign, `_` between digits, base 0 reading a 0b / 0o / 0x
  prefix, and 0 where it fails or the value is past an int), `tokenize` (any of the
  delimiter bytes, empty runs left out), `toHex`, `fromHex`. Each is the Zig route's
  std.ascii definition over bytes, in the runtime (`zstr_*`, `zchar_*`). Two more in the
  same programs: `sep.join(list)` (the separator was written as the list) and a char as the
  fill of `padLeft` / `padRight`. `test/v_str_ascii_test.zbr` prints the same 18 lines on
  both routes; `bug116_char_methods_test`, `for_in_elem_test`, `unicode_test`,
  `bug226_tokenize_forheader_test`, `bug227_tokenize_any_test`, `stdlib_arity_ok_test`,
  `stdlib_str_test` and `string_methods_test` are identical. One difference is left, on
  purpose: a char past U+00FF is none of the predicates and its own case here, where the
  Zig route asks its low byte (the open issue #148).
- **`x is T` for a class, a struct or an interface on the V route.** The route answered
  `is` for a union variant only ("`is` on a class (not a union variant)": six census
  programs). When x's class is known the answer is known at emit and written as `true` /
  `false` (the same class; a class that implements the interface), through the runtime's
  `zis_known(x, answer)` so that x is still read: a local read only by such a test is
  V's "unused variable", an error under `-prod`. When x is an interface
  value it is asked when the program runs, a class behind it or another interface alike,
  written `bool(x is T)`: as the direct condition of an `if`, V takes a bare `x is T` for a
  smart cast and refuses a mutable x. Over an optional, nil is no T; `if x is C as y` over
  an optional C is the nilable's own binding. Refused by name: an operand that is not a
  name, a type the emitter does not know, an interface a class with type parameters
  implements, and `if x is C as y` where x is not an optional C. `test/v_is_class_test.zbr`
  prints the same 14 lines on both routes; `bug274_this_in_expr_variants_test`,
  `if_unwrap_test`, `interface_is_test`, `interface_rtti_test`, `is_not_class_test` and
  `type_check_test` are identical. (The open issue #147 is what the Zig route does not
  build of the same form: `is` on a struct, and on an optional class as an expression.)
- **A type parameter is not an unknown type on the V route.** The refusal for a type nobody
  declares fired for `T` in front of the refusal that names the real reason ("class Box
  with type parameters"): ten census programs read the wrong first refusal for a day.
- **`use foo` reaches a C source or a prebuilt library on the V route** (interop piece 1,
  the driver's half). The V walk looked for a `.zbr` only and stopped at "no foo.zbr beside
  it"; it now asks the one resolution order (`MultiCompiler.useTarget`, what a Zig-route
  compile and the editor ask): `foo.c` or a library, beside the file or on `--module-path`,
  becomes a `#flag <absolute path>` line in the emitted file, so the C compiler takes the
  source as a translation unit of its own or links the library. V writes no prototype for a
  `fn C.name` once a file has an `#include` (the emitted file always has), which clang
  refuses at the call and tcc lets pass; so the driver reads each C source's TOP-LEVEL names
  (`cTopLevelNames`: outside all braces, comments and strings out) and a library's bytes,
  and the emitter writes `@[c_extern]` on exactly the `extern def` names found there. A
  name the source only calls (malloc, free, abs) gets none: forced, V's prototype is a
  second declaration beside the header's and clang refuses the program ("conflicting types
  for 'malloc'"; watched with the scan weakened to "mentions"). The externs for which no
  definition was found are named in one note line on stderr ("taken to be the C library's"),
  so a name the scan misses says so before the C compiler does. An `extern def` call's
  arguments are written bare (a `^T` local was passed as V's `mut`). Refused by name, with
  nothing written: a `.c` with a `.h` beside it (the Zig route reaches its symbols through
  the module name; the V route takes `extern def` only, for now), a `.zig` dependency, and a
  `use` nothing answers -- which now carries the one not-found message naming every place
  and kind of file searched. `test/v_c_dep_test.zbr` + `test/v_c_dep_probe.c`: six lines,
  identical on both routes, and under clang; `test/extern_c_call_test.zbr` (refused on the
  V route until now) is identical too.
- **Dict literals on the V route.** `{k: v, ...}` was refused ("a dict literal (maps are
  next)"); it is now the runtime's map, `zmap_of[K, V]([keys], [values])`, the entries set
  in the order written (a key written twice keeps its last value; keys and values are
  evaluated as written). The key and value types are the declared map's
  (`var m: HashMap(str, float) = {...}`) or the first entry's, as a list literal takes its
  first element's; `{}` for a declared map or a declared `Set` is the empty one; a literal
  whose types cannot be known is refused by name. `test/v_dict_literal_test.zbr` prints the
  same 13 lines on both routes (it prints no map of more than one entry: a map's order is
  each route's own, as QUICKSTART says). Of the six census programs that stopped at the
  refusal, four are identical (`dict_literal_test`, `bug240`, `bug381`, `bug407`) and two
  reach their next refusal (`is` on a class; `.map`). The open issue #146 is what the Zig route does not
  build of the same literals (values that are objects of a class, or list literals).
- **`extern def` on the V route (interop piece 1, the emission half).** An `extern def
  name(params): ret` is V's own declaration of a C function, `fn C.name(params) ret`, and
  a call of it is `C.name(...)`; a `^T` in the signature is the bare pointer `&T`
  (`^byte` is C's `char*`). The route wrote the def as a V function with no body ("missing
  return at end of function `abs_`") under "nothing refused": the three extern programs of
  the census's CFAIL group (`bug265`, `bug269`, `bug270`) are identical now.
  `test/v_extern_libc_test.zbr` calls seven of the C library's functions and prints the
  same 6 lines on both routes (tcc and clang). A `str`, a container or an optional in an
  extern signature is refused by name. NOT yet: `use foo` finding `foo.c` or a prebuilt
  library on the V route (the dependency walk is the driver's; `extern_c_call_test` still
  stops at "no cprobe_add3.zbr beside it").
- **A type the V route has no spelling for is refused by its name.** A named type that
  is none of the program's and none of the runtime's was written out as it stood:
  `def f(req: HttpRequest)` emitted under "nothing refused" and V said "unknown type
  `HttpRequest`" (`bug276_http_request_str_test`, CFAIL in the census). It is now `the type
  HttpRequest (neither the program nor the V runtime declares it)` and nothing is written.
  Two result types a program may name are mapped where they were passed through:
  `SysRunResult` and `HttpResponse` (unseen until now because the declared type of an
  initialised local is not written out). Measured on the census's 316 IDENTICAL and CFAIL
  programs by an emit-only run before and after: 0 refused before, 1 after, the intended
  one. `test/v_unknown_type_test.zbr` and a v_check row hold it, with `sys_run_test` as the
  control that must emit whole.
- **`Json.parse(T, src)` and `Json.parseStrict(T, src)` on the V route.** The two-argument
  parse was written `zjson_parse(point, '...')`, which V did not build ("undefined
  variable: point"), under "nothing refused"; `parseStrict` was refused. Each
  `@reflectable` class parsed this way now gets a parser of its own, written after the
  program, with the Zig route's rules (QUICKSTART section 25): the top level is an object,
  no key that is not a field, every field present with its kind (an int field an integer,
  a float field a float or an integer, a bool a bool, a str a string), else nil. The
  runtime gained `zjson_only_keys` and `zjson_field_is`. A class without `@reflectable`
  and a field of another type are refused by name. `test/v_json_strict_test.zbr` prints
  the same 16 lines on both routes; `json_parse_typed_test` (CFAIL in the census) and the
  two `json_parse_strict` tests (REFUSED) are identical.
- **`p.closeStdin()` closes the child's stdin on the V route.** The V runtime accepted the
  call, said once on stderr that it was not acted on, and did nothing: a piped child that
  waits for EOF (an LSP server, `sort`) never ended, and `sys_spawn_piped_test` failed at
  "server did not exit after stdin EOF". V's `os.Process` has no per-pipe close, but it
  keeps the write end where the runtime can reach it (the handle in its `WProcess` on
  Windows, `stdio_fd[0]` elsewhere); the runtime closes it there and clears the slot, so
  the Process's own close finds nothing to close twice. A write after the close answers
  false. `test/v_close_stdin_test.zbr` (a `sort` child that only EOF can end) prints the
  same 5 lines on both routes; `sys_spawn_piped_test` passes on the V route.
- **GH-142: `xs.reverse()` did nothing on the V route, and a tuple and a union printed as
  V's own dump**, each under "nothing refused". The emitter wrote `xs.reversed()`, a
  reversed copy nobody kept, so the list stayed as it was (`[1, 2, 3]` for `[3, 2, 1]`);
  the runtime has `reverse_in_place` now. `print(t)`, `"${t}"` and `t.toString()` of a
  tuple wrote `ZTuple2[int, string]{ f0: 1 ... }` and of a union
  `Shape(Shape_circle{ payload: 2.0 })`; each tuple type and each union now has a printer,
  written after the program as a class's is, giving the Zig route's `(1, "a")`,
  `circle(2.0)`, `dot`, inside a container and an optional too. A tuple literal carries its
  type arguments when every element's type is known (V inferred `int` from a bare literal:
  `(1, "a")` handed to a def taking `(int, str)` did not build).
  `test/v_show_tuple_union_test.zbr` prints the same 13 lines on both routes;
  `bug408_show_structs_tuples_unions_test`, DIFFERS in the census, is identical.
- **`test/v_namespace_main_test.zbr` is a v_check row** (GH-138's fourth: the entry in a namespace of the root file).
- **GH-138: four silent wrong results on the V route**, each under "nothing refused" and
  with a V build that succeeded. **`for ... else`**: the else was dropped (`found` stayed
  -1 where the Zig route prints 0); the loop now has a flag that a break of THAT loop
  clears, and the else runs under it, for the for-in and the numeric form. **`@once`**: the
  modifier was ignored and the body ran on every call (a counter read 3 for 1); the def's
  own name is now a keeper, the body follows as `zr_o_<name>`, and the cache is two fields
  of the instance (a def that can fail, a static one and one with ensure clauses are
  refused by name). **`Atomic.add` / `sub`** returned the new value; they return the old
  one, as QUICKSTART's table says and the Zig route does. **A `static def main` in a
  namespace of the root file** was never called (the program printed nothing and exited
  0); V's main calls it. `test/v_dropped_forms_test.zbr` prints the same 6 lines on both
  routes and `test/v_namespace_main_test.zbr` is a row of its own; `for_else_test`,
  `bug119_once_method_test`, `atomic_test` and `namespace_main`, DIFFERS in the census,
  are identical. (The open issues #139 and #140 are what the Zig route does not build of the same
  features.)
- **`is` over an optional union on the V route.** `if a is U.v as x` with `a: U?` was written
  as V's `is` on the optional itself ("a is an Optional, it needs to be unwrapped first"),
  under "nothing refused". Nil is no variant: the optional is bound, asked through
  `zis_none`, and unwrapped where it holds a value; a name, a field and a call's result
  alike, and the expression form over a name. `test/v_opt_union_is_test.zbr` prints the
  same 5 lines on both routes; `optional_union_is_test`, which V did not build, is
  identical on both. (The expression form does not build on the Zig route: the open issue #137.)
- **Math's float functions take an int on the V route** (GH-135's other half): `Math.sqrt`,
  `floor`, `ceil`, `sin`, `cos`, `tan`, `pow`, `atan2`, `exp`, `log` and `round` convert an
  integer argument to f64 and write a float argument exactly as before. V's math has no
  conversion ("cannot use `i64` as `f64`"). The 21 other float functions of QUICKSTART's
  Math table are still refused by name on this route.
- **An untyped comparator, and an unreadable binding, on the V route.**
  `xs.sort(def(a, b) = a > b)` was written `fn (a , b ) bool`, which the C compiler refused
  under "nothing refused": a comparator's untyped parameters take the list's element type,
  and one with a block body and no declared return type returns bool. `if x as _` after a
  `var _ = e` in the same def was V's "redefinition of `u_`": the binding takes a V name of
  its own. `test/v_untyped_cmp_test.zbr` prints the same 5 lines on both routes;
  `list_sort_comparator_test` and `fuzz_f6_unused_capture_test`, which V did not build, are
  identical on both.
- **GH-136: shifts are total on the V route.** A shift whose count is a variable at or past
  the operand's width, or negative, answered 0 (`-8 >> 70` is -1 and `-8 << -1` is -4 on the
  Zig route), under "nothing refused": the route wrote V's own `<<` / `>>`. With such a
  count as a literal V refused the program (`shift count for type i64 too large`). The
  runtime has the four total shifts (`zshl_i64`, `zshr_i64`, `zshl_u64`, `zshr_u64`:
  std.math.shl / shr's answers) and every shift goes through them except a literal count
  inside the operand's width; so do `<<=` and `>>=` on a local, a field and an element.
  `test/v_shift_total_test.zbr` prints the same 8 lines on both routes;
  `bitwise_semantics_test`, which V did not build, is identical on both.
- **Five small forms the V route did not build**, each a V error under "nothing refused".
  `"ab" * 3` is the string three times over (the runtime's `zstr_repeat`; a negative count
  traps, as the Zig route's does, where V's own `repeat` answers `''`). A branch whose arms
  are written `lib.Color.red` is counted against the union like `Color.red`, so an arm set
  that covers it no longer keeps an else V refuses. A bare call to a method of the
  enclosing class named like a class is the method (BUG-287's rule on the Zig route); it
  was written as the constructor. A function named and not called (`greet` alone) runs
  nothing, as on the Zig route. `Math.sqrt`, `Math.exp` and `Math.log` of an int take it as
  a float (GH-135 is the same on the Zig route). `test/v_small_forms_test.zbr` prints the
  same 5 lines on both routes; `bug253_frontend_diagnostics_test`, `expressiveness_test`,
  `forgot_parens_test`, `exposing_test` and `bug287_sibling_method_shadow_test`, which V
  did not build, are identical on both routes.
- **GH-133: `x **= e` on the V route.** On a local or a field it assigned the EXPONENT
  (`pw = 10` for `pw **= 10`; 1024 on the Zig route), under "nothing refused": the
  assignment-operator table had no entry for it and answered `=`. On a list's element it
  was V's f64 `math.pow` over ints, which V does not build. All three are
  `x = math.powi(x, e)` in x's own type.
- **Names V will not let a local share.** A loop's variable (`for item in xs`,
  `for idx in 1:4`, `for i, item in xs`) or an `if f() as slot` binding named like a
  module-level var was V's "variable shadows a global variable"; so was a local named like
  a global of V's own builtin module (`total_m`, which V counts allocations in). Such a
  binding takes a V name of its own for as long as it lasts, as a `var` and a parameter
  already did. `Math.sqrt` of an int is the root of the int as a float (V's `math.sqrt` has
  no conversion; the Zig route did not build that call either until GH-135, below).
  `test/v_shadow_pow_test.zbr` prints the same 8 lines on both routes; `fuzzy_match`,
  `fuzzy_selfhost`, `module_var_shadow_test`, `bug320_compound_index_assign_test` and
  `crossmod_types_test`, which V did not build, are identical on both routes. Reading the
  module var again after such a loop, in the same def, is the open issue #134 (the Zig route
  and the type checker; not fixed by this change).
- **Loops and lengths the V route wrote in another container's form.** `for i, x in list`
  was written as a map's walk (`xs.m`); it is the list's index (an i64) and element, by
  index into a mutable local when the element is a reference that is written through.
  `for x in set` was written `s.items`, the set's method where a list has a field; it
  walks the set's elements, bound before the loop (with two element types of set in one
  program V 0.5.3 typed the loop variable by the other one). `.len` of a list or a set
  whose type the emitter did not know was V's field `len`: a class's static's result
  (`Maker.make(5).items.len`) and a set literal (`{1, 2, 3}`) are typed now. Each was a V
  build error under "nothing refused". `test/v_loops_len_test.zbr` prints the same 6 lines
  on both routes; `for_indexed_test`, `set_literal_test`, `set_advanced_test` and
  `escape_field_test`, which V did not build, are identical on both routes.
- **`for k, v in m.entries()` on the V route.** It was written `m.entries().m`: V's "unknown
  method or field: `ZMap[K, V].entries`" under "nothing refused". The two-name loop now
  walks the map itself, as `for k, v in m` does. `test/v_map_entries_test.zbr` (a local
  map, a parameter, a field, a filter) prints the same 5 lines on both routes;
  `bug195_map_param_test`, `bug362_str_method_names_test`,
  `bug365_untyped_str_chain_local_test` and `bug366_str_ternary_receiver_test`, which V
  did not build, are identical on both routes.
- **GH-132: a local alias of `this` was a copy on the V route (a silent wrong result).**
  `var me = this` in a class method was written `mut me := self`, and under V's
  `mut self T` receiver that copies the struct: `me.n = me.n + 1` and `me.bump()` changed
  the copy, and the program went on with the object unchanged -- no error, "nothing
  refused". The typed form (`var me: Counter = this`) and an alias of such an alias were
  lost the same way. The declaration now goes through the pointer cast a named reference
  already took (`mut me := &Counter(self)`). Right before and still: an optional local, an
  assignment to an earlier local, `return this`, a field, a list, an argument, a capture.
  `test/v_this_alias_test.zbr` prints the same 12 lines on both routes (the
  `v_this_alias_test` row of `tools/v_check.sh`); on the emitter before the fix its first
  four lines read 0 0 0 0. Found through `bug487_method_capture_closure_test`, identical
  on both routes now.
- **GH-131: a capture the lambda assigns, on the V route.** `capture var count: int = 0` with
  `count += 1` in the body was captured `[count]`, which V refuses ("the closure copy of
  `count` is immutable") under "nothing refused". Such a capture is now a cell of the
  closure's own under a V name of its own (`mut zc1_count := zcell(i64(0))`, captured
  `[mut zc1_count]`, read and written as `zc1_count.v`): BUG-841's machinery. A capture's
  numeric initial value is cast to its declared type. Why not V's own `[mut count]`: an
  assigned `capture var k = k` needs a second variable beside the def's `k`; and since late
  October 2026 (0.5.2 right; c4dee97, 0.5.3 and master 13dc6af wrong) V loses `x = x + n`
  on such a capture, for + - * / ^ with any operand but x itself, and `-x` (kept: `x += 1`,
  `x << 1`, `x + x`, a call, a float, a string). Most of what this emitter writes is
  kept (checked + - * are calls); `tog = tog ^ 1` is not, and the fixture has that line.
  `test/v_capture_state_test.zbr` prints the same 19 lines on
  both routes (the `v_capture_state_test` row of `tools/v_check.sh`); `mutating_capture_test`,
  `closure_factory_test`, `bug370_returning_sig_closure_test` and the two `bug371_*` slot
  tests, which V did not build, are identical on both routes.
- **GH-130: `raise` on the V route -- details apart, an unmarked raising def, a main that
  can fail.** Three faults, each emitted under "nothing refused". (1) `raise "msg", x` was
  written `error(msg + ': ' + x)`: it did not build for an `x` that is no str (five corpus
  programs), and for a str the catch capture read `msg: x` where the Zig route reads `msg`.
  The runtime's error now carries the two apart (`ZRaised`): the capture is the message
  alone and `e.details` reads the rest, as text. (2) A def with a `raise` or a `?` in its
  body and no `throws` returns a result, by the Zig route's own rule (`bodyHasRaise`); it
  was written with its plain type around a `return error(...)`. (3) `def main() throws` was
  written `fn main() !`, which V refuses; a main that can fail is a body function that V's
  `main` calls, ending the program with the message when an error leaves it.
  `test/v_raise_details_test.zbr` prints the same 15 lines on both routes (the
  `v_raise_details_test` row of `tools/v_check.sh`); `raise_auto`, `throws_raise`,
  `try_catch_err`, `try_catch_full`, `try_outer_vars` and `bug275_try_in_container_test`,
  which V did not build, are identical on both routes. Not changed: the words of an error
  that leaves main uncaught (`Error at f.zbr:3: msg` on Zig, `V panic: msg` on V; #128).
- **#119: `zebra test --target v` writes a test runner.** Until now the V route emitted the
  program's `main`, so a failing test exited 0 (and since 2026-12-21 the command was refused
  by name). The emitted `.v` now runs what the Zig runner runs, in its order and with its
  words: the root's top-level `def test_*()` with no parameters, then each class's `static def
  test_*()`, filtered by `--tag` and `--only` through the same function the Zig runner asks;
  `RUN: <label>` before each test, `PASS: <label>` or `FAIL: <label>: <message>` after it,
  the count line, exit 1 when any test failed. A failed `assert` in a test fails THAT test and
  the run goes on (the Zig route's BUG-386), with the Zig route's text: `assert failed at
  f.zbr:12: left == right -- left: 3, right: 4` for a comparison of two operands of one
  primitive kind, the author's message after the place when there is one, the place alone
  otherwise. The file's own `def main()` is not part of a test build. A root with tests and
  no main, emitted without `zebra test`, gets the same runner (it printed PASS for each and
  let a failed assert end the run). Known difference: where this emitter cannot name both
  operands' kinds (an untyped operand, a class, a container) a failed `==` gives the place
  alone, where the Zig route also prints the two operands in zig's formatting.
  `test/v_test_runner_test.zbr` under `zebra test` gives the same verdict lines and exit code
  on both routes, whole and under `--only` (the `test runner` row of `tools/v_check.sh`).
  `generateV` takes the test mode and the tag; `vTarget` passes them.
- **GH-123: on the V route a def that returns an optional and has a def-level `catch`
  builds.** The body of such a def is emitted as a closure whose errors the catch handles, and
  the closure was typed `!?T`, which V refuses ("the type must be Option or Result") while the
  emitter reported nothing refused. It returns the runtime's `ZOpt[T]` now, as the body of a
  nilable-and-throws def does, and the def unwraps it; the catch clause's own `return nil` is
  the def's. `test/v_opt_catch_test.zbr` prints the same on both routes (a plain value, nil, a
  value already optional, a raise of its own, a propagated one; an int, a str and a class
  behind the `?`; a method), as the `v_opt_catch_test` row of `tools/v_check.sh`.
- **GH-152: a `branch` arm's guard works on every subject, and a branch that can match
  nothing is refused.** On the Zig route a guard on a `str` arm was ignored (`on "hi" if loud`
  ran whether or not `loud` held: a wrong answer with no error), and four guarded shapes did
  not build: a range arm, a struct pattern's guard reading its binding, a local or parameter
  read only in a guard ("pointless discard"), and a guarded branch with an `else` whose arms
  all return. Every guarded branch now takes one lowering (sequential tests under a flag),
  whatever its subject, and the name-use walkers read guards and struct-pattern values.
  Fable's 39-cell grid (five subject kinds by eleven arm features, expected lines from the
  rule, both variants) is 78 of 78 on this compiler and 36 of 78 on the previous one.
  The rule (agreed with the V route): a branch with no `else` must cover every value. An
  enum or union member counts only when an UNGUARDED arm names it, and an arm naming several
  members now counts all of them; a branch on a number, `str`, `char` or struct pattern needs
  an `else`; a `bool` one needs `on true` and `on false`. Before, an int branch failed inside
  Zig ("switch must handle all possibilities"), a `str` branch ran on silently and a guarded
  one trapped. Measured over the 117 files with a `branch` in this repo, zebra-ide and the
  GameEngine: one newly refused, `test/branch_guard_test.zbr` (an int branch, given
  `else` / `pass`; its output unchanged). No live doc example is refused. Fixture:
  `test/gh152_branch_guard_test.zbr`.
- **GH-157: `Math.popcount`, `clz` and `ctz` count a negative int's 64-bit pattern.** They
  cast the argument with `@intCast` to `u64`, so a negative constant failed inside Zig
  ("type 'u64' cannot represent integer value '-1'") and a negative value trapped. They read
  the two's complement now, as C's `popcountll((uint64_t)n)` does: `Math.popcount(-1)` is 64,
  `Math.clz(-1)` and `Math.ctz(-1)` are 0, the minimum int gives 1, 0 and 63, and `0` gives 0,
  64 and 64. A `uint` is read as it is. `Math.isPowerOfTwo` of a negative stays `false`.
  Agreed with the V route, which pins the same values. Fixture:
  `test/gh157_bitcount_negative_test.zbr`.
- **GH-150: `Math.popcount`, `clz`, `ctz`, `isPowerOfTwo` and `wrap` have result types.**
  The checker's Math table had no rows for them, so `g + Math.popcount(a)` was refused at
  `-c` ("cannot infer the type of the result of `.popcount(...)`, an operand of `+`") and
  only worked through a typed local. The bit counts are `int`, `isPowerOfTwo` a `bool`, and
  `wrap` has its first argument's type. The QUICKSTART Math table now lists every member
  the compiler accepts (it had no rows for these five or for `exp2`, `cbrt`, `hypot`, the
  hyperbolic functions, `lerp`, `clamp`, `isNaN`/`isInf` and five constants). Fixture:
  `test/gh150_math_int_results_test.zbr`.
- **GH-145: `except` on a class is refused.** `except` makes a new value with fields
  replaced, which a class, a reference with no value copy, cannot have: on the Zig route
  `p except n = 5` changed `p` itself, so an `ensure` using it changed the result, while the
  V route copied. It is refused at `-c` (and in `zebra diagnostics` and `--target v`), naming
  the alternatives: construct a new instance, or declare the type as a struct. Measured over
  the 57 files using `except` in this repo, zebra-ide and the GameEngine, against the
  previous compiler: the only class uses were two fixtures here, whose cases moved to a struct
  (`test/bug278_ensure_result_walker_test.zbr`, `test/features.zbr`). Fixtures:
  `test/fail_fixtures/gh145_except_on_class_fail.zbr`,
  `test/gh145_except_struct_still_copies_test.zbr` (the struct control).
- **GH-137: `x is U.v` on an optional union builds as an expression.** It failed inside Zig
  ("operator == not allowed for type '?Animal'"). The operand is now evaluated once, checked
  against nil and then unwrapped, so `nil is Animal.dog` is false, as the `if x is U.v as p`
  form already had it. Fixture: `test/gh137_optional_union_is_expr_test.zbr`.

- **GH-140: a local assigned only in a numeric `for`'s `else` builds.** It was emitted as
  a Zig constant ("cannot assign to constant"): three scans visited a `for ... in` loop's
  `else` and not a numeric loop's (the mutation scan, the assigned-name collector and the
  reassignment test). Fixture: `test/gh140_for_num_else_assign_test.zbr`.

- **GH-141: `if x is Union.variant as _` builds.** A discarded binding in an `is` check
  passed `-c` and then failed inside Zig (`'_' used as an identifier`), because the payload
  was bound as `const _ = ...`. It now binds nothing, as `on T.v as _` in a `branch` arm
  already did. Fixture: `test/gh141_is_capture_discard_test.zbr`.

- **GH-134: a loop variable named like a module var shadows it inside the loop only.**
  After the loop (or after the branch, for an `if ... as` capture) the name is the module
  var's again, as any loop variable is out of scope after its loop. A read there did not
  build on the Zig route ("use of undeclared identifier"), and the checker kept the loop
  variable's type ("cannot concatenate 'int' and 'str'"). The inference walker, the checker
  and codegen now drop such a binding once its loop or branch ends. Fixture:
  `test/gh134_loop_var_module_shadow_test.zbr`.

- **GH-135: a Math float function takes an integer argument.** `Math.sqrt(n)` on an `int`
  (or any sized or unsigned integer) passed `-c` and then failed inside Zig ("sqrt not
  implemented for signed integers", "expected type 'f64', found 'i64'"). All 32 functions
  QUICKSTART documents as returning a float did, and `asin`, `acos` and `atan` reported
  "reached unreachable code" from inside Zig. An integer value now goes through
  `@floatFromInt`, so `Math.sqrt(16)` is `4.0` as in Python. The V route converts the same
  way for the 11 of them it implements and refuses the other 21 by name.
  A float argument is emitted exactly as before. Fixture: `test/gh135_math_int_args_test.zbr`.

- **GH-116: four contract faults on the Zig route are fixed.** A `require` or `ensure`
  clause, and an `old` snapshot, now read the parameter or field they name even when the body
  declares a local of the same name later (the clause sits above the body, and used to read
  that local: an undeclared name in zig, or the wrong value). A `return` from a function whose
  `ensure` reads `result` now goes through the same lowerings as any other return, so
  `return Sq()` from a `def f(): Shape` is coerced to the interface rather than reaching zig as
  the class. A function whose body only raises no longer fails in zig with "local variable is
  never mutated" on `_result`. And an early bare `return` in `cue init` now checks the init's
  `ensure` clauses, as falling off the end does: before, it skipped them.
- **GH-122: a `.c` file on `--module-path` is found by `use`.** It is compiled and linked as
  one beside the source is, and the editor's view (`zebra diagnostics`, `zebra lsp`) accepts
  it too. Before, it was never looked for, while the refusal said `.c` had been searched on
  the module path. A file beside the source still wins, and within each place a C source
  wins over a library of the same name. The refusal for a `use` found nowhere now lists what
  was searched in each place (a `.zig` is looked for beside the source only).
- **GH-121: a flag placed before the subcommand no longer hides it.** A flag that takes a
  value in its space form (`--module-path DIR`, `--only T`, `--target v`, `--tag`, ...) put
  before the subcommand made its value the first positional, so the subcommand was never
  seen. `zebra --module-path DIR test F` ran the program's `main` instead of its tests and
  exited 0 on a file whose tests fail; `zebra --target v test F` wrote a `.v` of `main`
  instead of being refused; `zebra diagnostics --module-path DIR F` read DIR as the file and
  panicked. Each now behaves as the subcommand-first form does. The `--also a.zbr`
  space form also works now, where it used to take `a.zbr` for the source.
- **GH-120: `zebra test` with nothing to run is refused, not a Zig error.** A file with no
  tests, or a `--only` / `--tag` that selects none of its tests, failed inside Zig ("local
  variable is never mutated", in a runner the user never wrote). It now exits 2 before
  building and says which case applies: what a test is, or which filter matched nothing and
  that `zebra test --list FILE` prints the tests the file has.
- **`--target v` refuses the flags it cannot honour, by name.** `--release`, `--coverage`,
  `--cpu` and `--library-mode` were accepted and ignored: the `.v` was the same as without
  them, with exit 0. Each now exits 2, says what the V route lacks and how to proceed, and
  writes no `.v`. `zebra test --target v` is refused too (GH-119): it wrote the program's
  `main` rather than its tests, so a file whose test fails exited 0. It is refused until the V
  test runner exists. `--turbo` keeps working with `--target v`.
- **GH-118: `s.split("")` splits into characters instead of reaching `unreachable`.** The
  Zig route emitted `std.mem.splitSequence`, which asserts a non-empty separator: any empty
  separator, literal or not, panicked, and under `--release` was undefined behaviour. An
  empty separator is now one piece per UTF-8 character (`"ab"` is two, `""` is none), as the
  V route already returned and as Go and V split. A non-empty separator is unchanged, empty
  pieces included. Found by edgegen on the GameEngine's `luaSplit`.
- **GH-117: in a struct method, `this` as a value is the struct.** An argument
  (`.dot(this)`), `return this`, `var c = this` and `xs.add(this)` passed `-c` and failed
  inside Zig (`expected type 'V', found '*V'`): the receiver is a pointer and `this` was
  emitted as it. Member access and calls through `this`, and a class's `this`, are unchanged.
  Found by adding contracts to the GameEngine's `Vector3.cross`.
- **`Json.parse` keeps less memory.** The parser's scratch state (the scanner, and a string
  it has to un-escape) now lives in an arena freed when the parse ends, and each array's or
  object's children are gathered there and stored once at exact size. Both used to grow in
  the program arena, where an outgrown buffer is never reused. json-serde on `canada 3`:
  peak working set 106.4 MB -> 67.3 MB (release builds, three alternating runs each,
  identical output); its program arena 100.6 MB -> 63.8 MB by `--census`.
- **GH-114: a type with an `invariant` and no `cue init` checks it whenever a value is
  built.** Only an explicit `cue init` checked it, so `Span2(9, 2)` against `lo <= hi`
  built a broken value, and a class was first checked when a public method returned. Now a
  struct built by position or by name (in its own module or another), a struct updated with
  `except` (a new value), and the synthesized `init` of a class or generic class all check
  it. `--turbo` strips the check with the other contracts.
- **GH-114: a def with a def-level `catch` clause checks its `require` and `ensure`.** The
  clauses were wrapped into the try with the body, where nothing looked for them, so such a
  def checked none of its contract on any exit: `run(7)` against `require n != 7` returned
  normally. They now stay at the top of the def, and `ensure` applies to a return from the
  clause as well as from the body (a caller cannot tell the two apart). A `require` or
  `ensure` anywhere else inside a def -- an `if`, a loop -- was dropped the same way; it is
  now refused, naming the line, with the fix (move it to the top, or write `assert`). No
  file among 3,540 in this repo, zebra-ide and the GameEngine was refused by it. On the V
  route, which does not yet check contracts at all (its contract support is still open), such a def was refused and is
  now emitted like any other def with a contract.
- **GH-112: `Json.parse` no longer scans its whole input before parsing.** The 256-level
  depth limit (BUG-734) was checked by a pass over every byte of the text, which made
  json-serde 9-16% slower in 0.9.1 than 0.9.0 (measured on CI, interleaved runs). The parser
  now refuses the 257th `[` or `{` as it reaches it. The limit is unchanged: 256 levels
  parse, 257 are nil, and brackets inside a string do not count
  (`test/bug734_json_depth_test.zbr`). The V route's pre-scan is not changed by this entry.
- **GH-107: a `DateTime` from `inZone` or `DateTime.local()` names the same instant.** Both
  used to add the zone's offset to `epoch_ms`, so the value kept the local wall clock but
  moved the moment: `toIso8601()` printed New York's 11:07 as `11:07:41Z`, `equals` said
  two views of one moment differ, `secondsBetween` put them five hours apart, and
  `toEpoch()`/`timestamp()` were off by the offset. A `DateTime` now carries its UTC offset
  in a new field, **`offsetMinutes`** (0 unless the value came from `inZone` or `local()`);
  `epoch_ms` is always the instant. The calendar fields, `format`, `inCalendar` and
  `toIso8601` read the local clock, and `toIso8601` labels it with its offset
  (`2026-12-19T11:07:41-05:00`, `Z` for UTC). Comparisons, intervals, `timestamp` and
  `toEpoch` read the instant. `addDays`…`addSeconds` keep the offset; `addMonths` and
  `addYears` count on the local calendar. Programs that measured the machine's offset as
  `DateTime.local().toEpoch() - DateTime.now().toEpoch()` now get about 0 and should read
  `DateTime.local().offsetMinutes`. Fixture `test/gh107_inzone_instant_test.zbr`. The V
  route's DateTime is unchanged by this entry.
- **GH-108: `==`, `!=`, `<`, `<=`, `>`, `>=` on two `DateTime` values compare the instant.**
  They passed `-c` and then failed inside Zig (`operator == not allowed for type
  '_DateTime'`). They now agree with `equals`, `before` and `after`, so two zones' views of
  one moment are `==`.
- **A `DateTime` as a container element** passed `-c` and then failed inside Zig ("use of
  undeclared identifier 'DateTime'") in a set literal, a dict literal and
  `List(DateTime)()`, `Set(DateTime)()`, `HashMap(DateTime, V)()`; only a list literal
  worked. All of them build now. A set member and a map key are the instant, as `==` is.
  Found while fixing GH-107; fixture `test/gh107_datetime_containers_test.zbr`.
- **GH-113 (V route): a field whose type is a `sig` has a value.** `var get_name: Namer`
  with no initializer was emitted as a bare V `fn` field. V 0.5.3 only notes it, later V
  warns, and `-prod` turns the warning into an error, so an optimised build of such a
  program did not compile under V master. The field is emitted `= unsafe { nil }`, the zero
  a class-typed field already has; `cue init` assigns it as before. Found with it: an
  optional field written `= nil` (`var later: Namer? = nil`) was emitted `= none`, which
  `-prod` refuses under every V tried ("unnecessary default value of `none`"); the default
  is now left out, none being the optional's zero (`test/v_fn_field_test.zbr`, three rows in
  `tools/v_check.sh`: the outputs compared, V's own message about a bare `fn` field, and
  `v -prod -check` of the emitted file).
- **The editor refuses a wrong-case `use` and a stem clash, at the `use` line** (BUG-450 and
  the stem clash): `zebra diagnostics` and `zebra lsp` showed a file with `use Geo` beside
  `geo.zbr`, or bringing in a second `util.zbr`, as clean. They now resolve every `use` in the
  compile route's own order (`.zbr`, `--module-path`, `.c`, prebuilt libraries, `.zig`), so a
  C or library dependency is still accepted. `-c`'s "module not found" now names the `use`
  line (`file:3:1: error:`; it named no position before). A `use` that resolves to nothing
  (BUG-428) is still not refused in the editor, which has no `--module-path`: refusing it
  would turn scripts red that build with one.
- **The editor takes a module path, and refuses a `use` that does not resolve** (BUG-428):
  `zebra diagnostics F --module-path DIR`, the LSP's `initializationOptions`
  `{"modulePath": "DIR"}`, and the VS Code setting `zebra.modulePath` (a relative path is
  taken from the first workspace folder). A module found there is read for its types, as
  `zebra -c --module-path` reads it. A `use` that resolves nowhere is now an error in the
  editor at its line, as it is for `-c`; without a module path the message says how to give
  one. **Configure the path**, or every `use` of a module that lives on one (the GameEngine's
  `zbra`) shows as `module not found`. Nothing is guessed from the directory.
- **An editor's squiggle starts at the right character** (`zebra lsp`): `publishDiagnostics`
  sent the compiler's 1-based column as LSP's 0-based `character`, so every diagnostic began
  one character late, and the range of a one-character token (`x`) missed it entirely. The
  column is converted now. `zebra diagnostics` JSON is unchanged (compiler-native, 1-based).
  documentSymbol, definition and reference ranges were already right: a declaration's
  position is stored 0-based, measured for every declaration kind against the source.
- **A `cue init` has a position.** The parser never recorded one, so the editor's outline
  put every `init` at line 0, character 0; an unknown parameter type in an init was
  reported at `0:0` by `-c` and the editor; the V route's refusal of an `@export` class
  whose init takes arguments named `file:0`; and `--print-signatures` gave an init
  `"line": null`. All four now name the init's line. Fixture
  `test/fail_fixtures/init_param_type_line_fail.zbr`.
- **A namespace's functions and vars appear in the editor's outline**, nested under it;
  documentSymbol listed the namespace with no children.
- **GH-110 (V route): `require`, `ensure` and `invariant` are checked.** `--target v`
  dropped every clause and reported "nothing refused", so a program a breached contract
  stops on the Zig route ran on. The checks are emitted now: `require` as the def is
  entered; `ensure` after every exit that is not an error, with `result` the value
  returned and `old x` a snapshot taken at entry (a def with `ensure` clauses is emitted as
  its body, `zr_b_<name>`, and a wrapper under its own name that calls the body and checks:
  the body's `return` is typed by V as before, and a clause reads only what it was declared
  against); the invariant as a method called when a constructor returns and deferred in
  every public instance method. A failure stops the
  program with the Zig route's words (`ensure failed at f.zbr:6: in 'deposit'`), and
  `--turbo` strips the checks on this route too (the flag did not reach the V emitter).
  A clause where the route writes no check (an interface's method, a def without a body) is
  refused by name with nothing written: the emitter counts the clauses declared against the
  clauses a body took. Fixtures `test/v_contracts_test.zbr` (every contract holds, outputs
  compared), six `test/gh110_*_trap_test.zbr` (each stops on both routes with the same
  words, and runs to its end under `--turbo`), `test/gh110_iface_clause_refused.zbr`; the
  gh110 rows of `tools/v_check.sh`. GH-114's two cases hold here as on the Zig route: the
  invariant is checked in a constructor nobody wrote, and a def with a def-level `catch`
  checks its clauses whether its body returns or its catch clause does. A bare `return` in
  a struct's `cue init` is `return self` on this route now (it was `return`, which V
  refuses). Four contract programs that still fail inside zig on the Zig route (an open
  issue) run as the contract reads on this one.

## Release 0.9.1 — 2026-12-19 (everything since 0.9.0)

**0.9.1 carries every change since 0.9.0, not only fixes.** It was cut to put the GH-97 and
GH-98 fixes (map tombstones reclaimed; single-threaded scoped arenas backed by libc) into a
release the public benchmarks can build. It also includes the front-end refusals added since
0.9.0 (GH-105, kind mismatches, among them), so a program that compiled under 0.9.0 can be refused here.
Each refusal names its line and the fix. The entries below are newest first.

- **Fixed: a value of the wrong kind is refused at its line instead of failing inside Zig (GH-105).**
  The checker compared a value against its slot only when both types were primitive, so a `str` slot
  given an `int32`, an `int` parameter given a `StringBuilder` or a tuple, an `int32` slot given a `str`,
  or a `List(int32)` given a `str` passed `-c` and failed in the Zig compiler with a message about code
  the user never wrote. Variable declarations, arguments and returns now compare the KIND
  of both sides (number, bool, str, List, HashMap, Set, a tuple, a function, each runtime type) and
  refuse a difference, naming both types. Kinds that convert legally are left alone: numbers of any
  width, a value into its optional, `nil`, an empty `{}` (a Set or a HashMap, decided by its slot), and
  named, cross-module and `JsonValue` types, which keep their own checks. Measured before landing over
  3,532 files of this repo, zebra-ide and the GameEngine: no new refusal in a file that builds today
  (the one false positive found, `var s: Set(str) = {}`, is fixed and pinned). Fixtures
  `test/gh105_kind_mismatch_fail.zbr` (six refusals) and `test/gh105_kind_ok_test.zbr` (the control).
  A plain `=` assignment is still not compared at all, primitives included; that is a separate issue.
- **Fixed: diagnostics name the type they found instead of printing `?` (GH-103).** A message such as
  `req.header's name must be a str, got ...` printed `?` for a tuple, a function type, a sized integer,
  `StringBuilder`, `JsonValue`, the other runtime types and more, and `??` for a `JsonValue?`. Every
  type now prints as the program writes it (`(int, str)`, `def(int): int`, `int32`, `JsonValue?`). The
  naming is an exhaustive `branch` with no `else`, so a new type kind is a compile error there rather
  than a new `?`. `JsonValue.append` / `put` given a `JsonValue?` (what `Json.parse` returns) now says to
  unwrap it. Many checks still compare only primitive types, so most of these names are reached only
  by a few messages today; the comparison gap is issue #105, still open.
- **Fixed: a map that keeps removing and adding keys no longer slows to a scan of the whole table (GH-97).**
  Zig's hash map marks a removed slot with a tombstone and reclaims tombstones only when the map
  grows, so a map of constant size, such as a cache that evicts one key for each key it adds,
  filled with them. Lookups for missing keys then probed most of the table: an LRU benchmark
  with 1,000 entries went past a 5 s limit that Go, Nim and Odin met in about 100 ms. Map and
  set removes now go through the runtime, which rebuilds the table in place once per
  (capacity - count) / 4 removes from that map. It never does so while a map `for` loop is running, because a
  rebuild moves entries and removing from the map being walked is legal.
- **Fixed: scoped arenas in single-threaded builds no longer go to the OS for every block (GH-98).**
  A single-threaded build backed `allocate Arena()` with the page allocator, which maps and
  unmaps memory for every request, so a program running many short blocks spent most of its
  time in the kernel (binarytrees: 490 of 627 ms of CPU). A single-threaded build that links
  libc, as every `--release` build does, now uses malloc. A single-threaded build without libc
  keeps the page allocator.
- **Fixed: a parameter read only inside `allocate` no longer breaks the build (GH-96).** Codegen decided a parameter was unused when its only read was inside an `allocate` block, on the right of `<<-`, or in a `yield`, emitted `_ = name;`, and zig refused the program ("pointless discard of function parameter"). The walker that decides it (`nameUsedInStmt`) now handles every statement kind and is marked `# stmt-walker: exhaustive`, so `expr-walker` fails if a kind is added without an arm. Found by writing the binarytrees benchmark. Fixture `test/gh96_allocate_param_test.zbr`.
- **New: several targets in one assignment (GH-92).** `a, b = b, a + b` (Python's spelling)
  and `(a, b) = (b, a + b)` (the spelling of `var (x, y) = ...`).
  - The whole right side is evaluated first, then each target is assigned in order, so
    `a, b = b, a` swaps.
  - Targets are names, fields and list elements, so `xs[i], xs[j] = xs[j], xs[i]` works.
    `_` skips a value.
  - The right side is a list of values, a tuple literal, or any expression of tuple type.
  - Refused at `-c`, each at its line and column:
    - a written-out right side whose count differs;
    - a name assigned twice;
    - a nested target;
    - a compound operator;
    - a target that is not a name, field or element;
    - every target `_`;
    - a comma list with no `=`.
  - It was refused with "`,` follows a complete statement" before. `(a, b) = (b, a)` passed
    `-c` and failed inside Zig.
  - **How it is lowered:** AstBuilder turns it into a tuple destructure into hidden names,
    then one plain `=` per target. No walker, checker rule or backend needed a new statement
    kind.
  - **The Resolver** resolves each target in the list, and notes each name as a write. A
    lambda that writes a captured variable this way gets the shared cell BUG-569 gives a
    plain `=`.
  - **V route:** the destructure it lowers to is not in the V subset yet, so `--target v`
    refuses it by name and writes nothing (as it already did for `var (x, y) = ...`).
  - **Found on the way:**
    - `var (x, _) = f()` reached Zig as `const _ = ...`. `_` now binds nothing in a
      destructure.
    - A plain `=` is not type-checked at `-c` (#95), so a mismatched multi-assign also
      builds as far as Zig.
- **`tools/edgegen` builds class, list, optional, enum and struct arguments, and calls
  methods.** It reads a new `types` section of `zebra --print-signatures` (each class,
  struct, enum, union and interface, with its own inits, fields in order with their
  defaults, and members).
  - **Values it builds:**
    - `T?`: nil, then T's values.
    - `List(T)`: empty, one element, two in both orders, a repeat, and 1000 of one.
    - An enum: every member.
    - A struct: from its fields.
    - A class: through each init another module may call, or `C()` when every field has a
      default.
    - Nesting goes up to 3 deep.
  - **Methods and statics are targets now.** A method is called on receivers built the
    same way.
  - **Building is separated from calling.** Each case builds its arguments before a
    `@edgegen-call` marker, so an init's `require` refusing a value is counted as "refused
    while building arguments" and never reported. Any other failure there is reported,
    prefixed "while building the arguments", because the bug is in the init.
  - **A defaulted parameter is now generated** rather than skipped.
  - **Several files in one run share one control.** A file it cannot check is named and
    skipped, and the run exits 2.
  - **The control:** the planted fixture gained twelve expectations, covering lists,
    optionals, an enum, a struct, a method, a static, an init that refuses and an init that
    traps. Four mutants were each refused with exit 2: build refusals read as findings, the
    call marker ignored, no empty list, no nil.
  - **A crash is a finding.** The runtime's crash handler prints "Stack overflow" or
    "Segmentation fault" with no `panic:` line; edgegen now reads that text and reports a
    trap. It used to read the exit code, which on Windows is the low byte of the NTSTATUS
    (issue #94). A thirteenth planted expectation pins this; a mutant that ignores the text
    was refused.
  - **The harness is split into functions of 40 cases.** One `main` holding every case hit
    Zig's comptime branch quota on a file with many `List` parameters (issue #93).
  - A file that cannot be checked keeps its scratch directory, so the build log its refusal
    names is still there. A compiler check that runs past 300 s is retried once and said so.
  - **A timeout is re-run once before it is called a hang.** The timeout bounds a run, which
    goes on from one case until a case fails, so a slow batch of clean cases on a loaded host
    timed out on whichever case it had reached. The sweep that found this reported a clean
    planted function as a hang. A real hang times out on the same case again. The summary
    line counts the re-runs. The control's budget is now fixed at 12 s, and a planted
    function that sleeps 3 x 5 s pins the property; with the re-run removed, the control
    refused.
  - Writing the examples for zebralang.org at the same time found issues #90, #91 and #92.
- **New: `zebra --print-signatures FILE`.** The compiler checks the file, then prints its
  functions' signatures as JSON. That covers top-level `def`s, class and struct methods,
  statics and inits, mixin, `extend` and namespace functions, and type aliases. Each entry
  has its parameters, return type, `throws`, its own and its owner's type parameters and
  contract counts, with types spelled as source spells them and an operator cue under the
  name the source wrote. A missing annotation or an unrecorded line is `null`, never a
  guess. The JSON is printed only where `-c` would succeed, so a file any front-end or
  codegen check refuses prints its diagnostics and no JSON. Combined with a flag or
  subcommand that picks another output (`--target v`, `diagnostics`, ...) it is refused by
  name. `tools/edgegen.zbr`
  now reads its functions from here instead of scanning `def` lines, so it also sees
  signatures split over lines and plain aliases of value types (`type Age = int`). Methods
  and inits are now listed as skipped where the text scan did not see them at all. Gated
  by twelve `cli-surface` legs; the codegen-refusal leg was watched red on a first version
  that printed after the checker. Writing the first leg found issue #89 (a parameter typed
  as an alias of `int` cannot be an operand of `+`; not a regression).
- **Changed: `tools/edgegen` is written in Zebra.** `tools/edgegen.zbr` replaces
  `tools/edgegen.py`. Run it as `bash tools/edgegen.sh FILE.zbr`; the wrapper pins zig and
  builds the tool once into `$ZBR_TMP/edgegen-tool`. The flags, case lists, control fixture,
  report and exit codes are unchanged. The only difference is the seeded sample taken past
  `--cap`, which comes from the tool's own generator, so a function with more combinations
  than the cap is sampled differently than before. Writing the port turned up a front-end
  defect, filed as issue #88 (open).
- **Changed (GH-83): a SqliteRow accessor gives SQLite's answer for each stored type.** A
  `TEXT` or `BLOB` read as a number reads as SQLite reads it (`sqlite3_column_int64` /
  `sqlite3_column_double`, taken at fetch): `'3.7'` as an int is 3 where it was 0, `' 12x'` is
  12, and a blob is read as its bytes (`x'3132'` is 12 and `'12'`, where it was 0 and `''`). A
  `REAL` read as a `str` is the text `print` shows (`3.0`, `4611686018427388000.0`) where it was
  Zig's `{d}` (`3`). `NULL` stays 0 / 0.0 / `""` / `false`, now documented; the new
  `row.isNull(col)` tells it from a stored zero, and `row.has(col)` asks whether the row has the
  column. Two columns of one name read the first. Fixture `test/gh83_row_values_test.zbr`.
- **Changed (GH-83, step B): an accessor naming a column the row does not have traps.** It
  read as a silent zero (`row.asInt("nmae")` was 0, `row.isNull("nmae")` was `false`); now
  `asInt` / `asStr` / `asFloat` / `asBool` / `isNull` stop with
  `no column 'nmae' in this row (columns: id, x, n)`. `row.has(col)` is the question that does
  not trap. No program in the corpus read a missing column. Fixtures
  `test/gh83_missing_column_trap_test.zbr`, `test/gh83_missing_column_isnull_trap_test.zbr`.
- **Fixed (GH-86): `row.asBool(col)` is a `bool`.** It was typed and emitted as `asInt`'s int:
  `if row.asBool(c)` passed `-c` and failed inside zig, `var b: bool = row.asBool(c)` was
  refused, and `"${row.asBool(c)}"` printed `2` for a `REAL` of 2.5. Its value is SQLite's truth
  test, the numeric value not zero (so the text `'true'` is `false`, `'0.5'` is `true`).
  This changes answers on the V route, which read the texts `'1'` and `'true'` as true and
  everything else as false: a column of `'true'` / `'false'` texts now reads `false` for both
  there, and an `INTEGER` 2 reads `true`. Fixture `test/gh86_row_asbool_test.zbr`.
- **Changed (GH-83, GH-86, the V route): a SqliteRow keeps each value as SQLite stored it, and
  a missing column stops.** The V route's row was a map of every column's text: `'3.7'` read
  as an int through V's `'3.7'.i64()`, a `BLOB` or `TEXT` was cut at its first zero byte,
  `asBool` was "the text is `'1'` or `'true'`", a `REAL` read as a `str` was SQLite's text of
  it, and a misspelt column read as 0. The row is now names and values as on the Zig route:
  an `INTEGER` and a `REAL` by their own values, a `TEXT` or `BLOB` with SQLite's own numeric
  reading taken at fetch, `NULL` as the zero value; `row.has(col)` and `row.isNull(col)`
  exist; `asInt` / `asStr` / `asFloat` / `asBool` / `isNull` on a column the row does not
  have stop with the Zig route's words. The gh83 and gh83 traps rows of `tools/v_check.sh`
  run the Zig half's four fixtures on both routes.
- **Fixed (GH-85, the V route): a float inside a string prints as Zebra prints it whatever
  expression it comes from.** `"${row.asFloat("x")}"` and `"${s.toFloat()}"` printed in V's
  float format (`1e+20`, `1e-07`) where the Zig route prints `100000000000000000000.0` and
  `0.0000001`: the emitter had no type for a `SqliteRow`'s accessors or for a `str`'s
  `toFloat`, so the hole was written into the V string as it stood. Both are typed now.
  Values both formatters print alike (`3.0`, `0.1`) hid it. Fixture
  `test/gh85_float_in_interpolation_test.zbr` (both routes); the gh85 row of
  `tools/v_check.sh`.
- **Fixed (GH-81, the V route): a channel's timeout, a `REAL` read as an int, and SIMD types
  by name.** `ch.recvTimeout(secs)` judges `secs` as the Zig route does: a NaN stops with
  `Chan.recvTimeout: the timeout is nan`, one too long for any clock (`inf` included) waits
  with no deadline, a negative one is a zero wait, and the wait is counted in nanoseconds
  where it was cut to whole milliseconds. `row.asInt(col)` reads a `REAL` by its value: it
  truncates toward zero and stops past `int` with `float conversion out of range: 1e300 does
  not fit in int`. Every column used to come back as text, and a `REAL` of 1e300 was read as
  1 with no word; the runtime walks the statement itself now and keeps each `REAL`. A SIMD
  vector type (`u8x16`, `f32x4`) is refused at emit by name (`the type u8x16 (a SIMD vector:
  the V route has no vector types)`); it was written out as it stood and V refused the file.
  And a channel whose type is inferred (`var ch = Chan(int)(1)`) is a channel to the emitter:
  its receives were written as methods V does not have. Fixtures
  `test/gh81_chan_timeouts_test.zbr` and `test/gh81_sqlite_real_reads_test.zbr` (both
  routes); the gh81 rows of `tools/v_check.sh`.
- Fixed (GH-81): conversions into an integer that did not check the value fits. A value
  into an integer SIMD lane (`splat`, `cast`) traps naming the value and the lane type
  (`integer conversion out of range: 300 does not fit in byte`, `float conversion out of
  range: 3e9 does not fit in int32`); a `--release` build used to give lanes of 44 and of
  int32's minimum. `sum()` / `dot()` on integer lanes trap when the total does not fit
  (`integer overflow: sum() is 320, which does not fit in byte`); they wrapped in every
  build mode. `Chan.recvTimeout` waits with no deadline for a timeout too long for any
  clock (`inf` included; Debug trapped inside Zig) and refuses a NaN timeout, which was a
  zero wait. `row.asInt(col)` on a `REAL` past `int` traps as `f.toInt()` does (int's
  minimum in `--release`). Fixtures `test/gh81_*`; the release-mode gate's overflow leg
  carries the `--release` half. Behaviour change: a program that relied on lanes or sums
  wrapping now stops.
- **Fixed (GH-79, the V route): `Math.abs(x)` on an int8, int16 or int32 has the type of `x` and
  stops at that type's minimum** with the Zig route's words, `integer overflow: Math.abs(-128)
  does not fit in int8`. V's own `math.abs` wrapped -128 back to -128 and the program carried on.
  On an unsigned value it is the value.
- **Fixed (GH-80, the V route): a negated suffixed literal at its type's minimum is that
  minimum.** `-128_i8` (and `-32768_i16`, `-2147483648_i32`) stopped the program with `integer
  overflow`: the literal was negated at run time from a cast V had already wrapped. It is one cast
  now.
- **Fixed (GH-79): `Math.abs(x)` on a narrow signed int has the type of `x`.** Bound to a local,
  `var d = Math.abs(n8)` passed `zebra -c` and was refused by zig (`expected type 'i8', found
  'i64'`): the checker typed the result as `int8` and the runtime returned an `int`. An `int128`
  went through `int` too, so any value past int's range stopped with "integer does not fit".
  Now the result keeps the operand's type for every width, and at that type's minimum the
  program stops naming it: `integer overflow: Math.abs(-128) does not fit in int8` (`int` keeps
  its message). Unsigned types and `byte` are the identity.
- **Fixed (GH-78, the V route): a module-level var named like a C library function builds.**
  `var trunc = 5` was emitted under "nothing refused" and then failed in the C compiler
  (`incompatible types for redefinition of 'trunc'`): V writes a global into its C under its bare
  name. The emitter moves such a name aside, as it does a def's.
- **Fixed (GH-75, the V route): `s[i]` on a `str` out of range says the Zig route's words** --
  `index out of range: 3 (length 3)`, where it said V's own `string index out of
  range(idx,s.len):3, 3`. It goes through the same runtime check as `s.charAt(i)`.
- **Fixed (GH-75, the V route): the same six operations stop with the same words under
  `--target v`.** There, `Math.abs(n)` of int min answered int min and the program carried on;
  `sb.appendChar(-1)` appended byte 255 and carried on; `NaN.toInt()` answered int min; a `str`
  slice or `substring` out of range said V's own `substr(1, 9) out of bounds (len=3) s=abc`; a
  float out of range said the Zig route's old text; and `s.charAt(i)` was refused by the emitter.
  Each now goes through the V runtime (`zstr_slice`, `zstr_at`, `zabs_int`, `zfloat_int`,
  `append_char`) and prints the line the Zig route prints, the float in the same shortest digits
  (`1e300`, `-1.5e19`, `inf`, `nan`). `s.charAt(i)` is emitted: the byte at `i`, as `s[i]` is.
- **Fixed (the V route): a def named like a C library function builds.** V writes a
  main-module function into its C under its bare name unless its own library declares the C
  function, so `def trunc(f: float): int` (or `sin`, `exp`, `bind`, `recv`, `link`) was the C
  compiler's `incompatible types for redefinition of 'trunc'` and no program. The emitter moves
  a def of such a name aside, as it does one named like a function of V's builtin module.
- **Fixed (GH-75, siblings): `s.substring(a, b)` and `s.charAt(i)` are checked like `s[a..b]` and
  `s[i]`.** A bad bound printed Zig's text (`index out of bounds: index 9, len 3`, or `integer
  does not fit in destination type` for a negative one); they now say `slice out of range: [1..9]
  (length 3)` and `index out of range: -1 (length 3)`.
- **Fixed (GH-75): `NaN.toInt()` returned a number.** It gave int min in a debug build and 0 or
  int min under `--release`, with exit 0. It now stops the program with `float conversion out of
  range: nan does not fit in int`, as does a float outside the int range (`1e300.toInt()`), in
  every build mode. `release-mode` gained the probe; it is red on the previous compiler.
- **Fixed (GH-75): four runtime traps name the Zebra operation.** They printed Zig's panic text,
  which names none (two of them the same "integer does not fit in destination type"):
  - `s[a..b]` on a `str` past the end, before the start, or with a negative start: `slice out of
    range: [0..1] (length 0)`.
  - `f.toInt()` outside the int range: `float conversion out of range: 1e300 does not fit in int`.
  - `Math.abs(n)` of int min: `integer overflow: Math.abs(-9223372036854775808) does not fit in int`.
  - `sb.appendChar(c)` with `c` outside 0..255: `appendChar: -1 is not a byte (0..255)`.

  Each goes through a runtime helper (`_zbr_str_slice`, `_zbr_float_to_int`, `_zbr_abs_int`,
  `_zbr_char_byte`) that checks explicitly. Found by `tools/edgegen.py`. A `List` slice is
  unchanged (filed separately).
- **Fixed (GH-74):** after a plain `use risky`, `risky.risky(21)` (a function named like its
  module, called through it) is a call. It was emitted as a constructor of a type `risky` and
  refused inside zig, while `-c` passed. BUG-732 had fixed the `exposing` spelling only.
- **New tool, `tools/edgegen.py`:** finds the inputs that make a function fail and writes them
  as `zebra test` cases, in the manner of Pex / IntelliTest. Each eligible top-level function
  (int / float / bool / str parameters) is called with edge values from one compiled harness
  per file; an input that panics, hangs, or breaks the function's own `ensure` is a finding,
  and one its own `require` refuses is not. Every run first checks a planted fixture
  (`tools/fixtures/edgegen/planted.zbr`) and refuses if any verdict differs. A sweep of 208
  test and example files found GH-74. Report-only; not a gate.

- **Fixed (GH-73):** `DynLib.open(path)` has the type `DynLib` and `lib.lookup(IFace, "sym")` the
  type `IFace`, on both routes. An unannotated `var c = lib.lookup(ICalc, "calc")` can now call
  `c.add(...)` and `c.count()`, which were refused as unresolvable List calls. A method `DynLib`
  does not have (`lib.lokup`), a class as `lookup`'s first argument, and a `lookup` without the
  symbol name are refused at the front end by name; they reached the emitter before.

- **Changed:** the VS Code extension is downloadable from the v0.9.0 release
  (`zebra-vscode-0.9.0.vsix`, attached 2026-12-09, checksum in `SHA256SUMS.txt`); every later
  release attaches its own. The README and `install/README-INSTALL.md` say how to install it.
  `vscode-extension.yml` takes a `version` when dispatched, so the release's packaging step can
  run by hand.

- **Added:** on the V route, `--shared` and `@export("sym") class Foo implements IFoo` build a
  plugin library: a C-ABI table of function pointers (ABI 1) with a hash of the interface, a
  singleton instance, and each call registered with the library's collector, so host threads
  can call in. Only `int`, `float`, `bool` and `str` cross; anything else, and a `throws`
  method, is refused at emit naming the method. `--shared` was accepted and ignored on this
  route until now. Gated by
  `tools/v_plugin_check.sh` (`v-plugin-emit`, FAST; `v-plugin`, in `--v`).

- **Added:** on the V route, a program can load a plugin: `DynLib.open(path)`,
  `lib.lookup(IFoo, "sym")` and `lib.close()` (QUICKSTART 44). `lookup` checks the library's
  table (its ABI version, and that it was built against the same `IFoo`) and refuses by name;
  a `str` result is copied into the host; a call after `close()` stops by name. Until now
  the route emitted these three calls as V that could not build, and reported nothing
  refused. The runtime's `dl` section is left out of a program that opens no library.

- **Fixed (GH-69):** `Dir.tryDeleteAll` answers `true` only when nothing is left at the path.
  Given a file the system would not remove (held open by another process without delete
  sharing, or in a read-only directory), both routes answered `true` with the file still there:
  each asked whether a *directory* was left. Now each asks whether anything is (a link counts
  itself, not its target; on the Zig route a path that cannot be examined counts as left, so the
  answer errs toward a retry). Pinned by `tools/try_delete_held_check.sh` (gate
  `try-delete-held`), which makes such a file; red on both routes before the fix.

- **Fixed (GH-71):** on the V route a program that calls `Gui.run` emits again with
  `--gui-backend=libui_ng`. Since 2026-10-30 every one was refused ("the V runtime has no Gui
  yet"): the emitter checks each call into the runtime by name, and Gui's names are the
  libui-ng section's, which was appended after the emitter had run. The section is now read
  first. Without the flag the refusal names it. A Gui method the V section does not define
  (thirteen today, `indent` and `password` among them) is refused at emit by name, where it
  was V's compile error. `g.beginHBox` / `endHBox` / `beginVBox` / `endVBox`, which no emitted
  program could call (the section spelled them otherwise), work. Pinned by the `gui emit` rows
  of `tools/v_check.sh` (emit only) and case 19 of `tools/v_gui_check.sh`.

- **Fixed (GH-70):** on the V route, `File.delete`, `Dir.delete` and `Dir.deleteAll` stop the
  program when the system refuses the delete, as the Zig route does; they carried on silently.
  Fixture `test/v_delete_plain_test.zbr` and a `tools/v_check.sh` row.

- **Fixed (GH-68):** `File.delete`, `File.tryDelete`, `Dir.delete`, `Dir.deleteAll` and
  `Dir.tryDeleteAll` on a name Windows cannot spell treat it as absent: the first, third and
  fourth do nothing, the two `try` forms answer `true`. Each panicked in a Debug build with
  "programmer bug caused syscall status: 0xc0000033 (OBJECT_NAME_INVALID)", and in a release
  build the `try` forms answered `false`, so a retry loop waited on a name that can never exist.
  The five are runtime helpers now (`_zbr_file_delete` and siblings) that ask Windows about the
  name before Zig's delete can panic on it; every other outcome is unchanged.

- **Fixed (GH-67):** `File.exists` on a name Windows cannot spell (`C;C:\x`, `a|b`, `*.zbr`)
  answers `false`. It panicked in a Debug build -- the default for `zebra run`, and the compiler
  itself -- with "programmer bug caused syscall status: 0xc0000033 (OBJECT_NAME_INVALID)": Zig's
  `access()` treats that status as a bug in the caller. The compiler met it through
  `zebra --target v --also=sub/b.zbr,C:/w/c.zbr` run from Git Bash, which reads such a value as a
  path list and rewrites it (`sub\b.zbr,C;C:\Program Files\Git\w\c.zbr`). The entry is now
  refused by name, exit 1, with a note naming the likely cause and the fixes
  (`MSYS_NO_PATHCONV=1`, the absolute entry first, or a relative path). From PowerShell or
  cmd.exe the original command works as it always did.

- **Changed:** the VS Code extension (`editors/vscode/`, now 0.9.0, MIT) colours the language as
  it is. Its grammar had not moved since July: `yield` and `filter` were uncoloured, and 25 words
  the compiler no longer reserves were coloured as keywords -- among them `from`, `defer` and
  `error`, which are ordinary names now. Triple-quoted, raw, `ns"..."`, `zig"..."` and char
  literals each have their own rule; a raw string no longer shows `${...}` as interpolation. The
  README describes the server as it is (references, rename, `use`-following across files) and
  installing from a release.
- **Added:** each release attaches `zebra-vscode-<version>.vsix`, packaged by the new
  `vscode-extension` CI workflow, which also runs on every push: a real TextMate engine tokenizes
  a sample file and checks the scopes, and the package is checked for its contents. The
  `vscode-grammar` gate (STATIC tier) keeps the grammar's keywords equal to the compiler's.

- **Changed:** `for a, b in xs` destructures a list of tuples whose type was INFERRED, as it
  always did a declared one (GH-63, formerly BUG-924). `var pairs = [(1, "x"), (2, "y")]` then
  `for n, s in pairs` bound `n` to the INDEX and `s` to the whole tuple, silently. A tuple
  literal list or a call returning `List((A, B))` took the same wrong reading, and three names
  over an inferred list of 3-tuples failed inside zig. A list whose elements are not tuples keeps
  the `for i, x in xs` reading. Measured first: across this repo's tests and examples, the
  GameEngine's game/ and zbra/ modules, and zebra-ide, no loop relied on the old reading.
- **Changed:** a loop over a list of tuples that names a different number of variables than the
  tuples have fields is refused at `-c` (GH-63): `for a, b in xs` over 3-tuples bound the first
  two fields of a declared list and (index, element) of an inferred one, silently. The message
  writes the fix from the loop's own names, `_` for a field you skip (`for a, b, _ in ...`). The
  same corpus had no such loop.
- **Fixed:** on Linux and macOS, `Http.serve`, `Ws.serve` and `Tcp.serve` can listen again on a port
  whose previous server stopped moments ago (GH-66). They were refused with `AddressInUse` for up to
  a minute, while the old connections sat in TIME_WAIT, and the program exited 1. The runtime now
  sets `SO_REUSEADDR` on POSIX, as Go, Node and Python's servers do. It sets that option alone:
  Zig's own `reuse_address` also sets `SO_REUSEPORT`, which on Linux let a second server come up
  beside a live one on the same port instead of being refused (BUG-727's check caught it in CI
  before release). A second server on an address a live one holds is still refused. Windows was
  not affected.
- **Changed:** Python's inheritance spelling `class Dog(Animal)` is refused at the declaration when
  `Animal` is a type of the module, with the inheritance message `extends` already gets (BUG-914,
  BUG-922). It was read as a type PARAMETER named `Animal`: silent when `Dog` was never built,
  otherwise an "undefined name" for the parent's field or "pass its type argument(s)". Measured over
  3,402 files of this repo, zebra-ide and the GameEngine first: none refused.
- **Changed:** a def declared to return a value whose body can reach its end without `return` is
  refused by `zebra -c` and listed by `zebra diagnostics` (so the editor shows it), not only by a
  build (BUG-918). The analysis refuses only what zig also refuses; measured over 3,429 files: none
  refused that builds.
- **Changed:** `elif` at the start of a statement is refused with "there is no `elif` in Zebra:
  write `else if`" (BUG-915); it pointed at the condition and asked for a missing operator.
  A variable named `elif` is unaffected.
- **Fixed:** a generic class whose type parameter nothing names builds (BUG-923); it failed inside
  zig, "unused function parameter".
- **Fixed:** `for k, _ in m`, `for _, v in m`, `for _, _ in m` and a tuple-list loop with a `_`
  build (BUG-908); zig refused `const _ = ...`.
- **Fixed:** a counted loop with a `uint` bound builds (BUG-885); a bound past int's range traps.
- **Fixed:** an expression lambda declared to return a `sig` whose body is a lambda
  (`def(a: int): IntFn = def(b: int): int = a * 10 + b`) builds (BUG-884); it failed inside zig.
- **Fixed:** `zebra lsp` is listed in `--help` and in docs/SURFACE.md (BUG-916).
- **Changed:** `struct Tag(K)` is refused with "a struct takes no type parameters", naming
  `class` as the fix (BUG-925); it said "expected identifier, got 'Tag'".
- **Docs:** QUICKSTART §1.5's "Loud" table quotes the messages the compiler prints today, each a
  `-c` error (BUG-917).

- **Fixed:** a `mixin` and an `extend` declaration carry their source position, so a refusal that
  names one -- the V route's "mixin Tagged", "an extend declaration" -- points at the line it is
  declared on rather than `file.zbr:0`. Found by Fable. `cli-surface` pins both and that no refusal
  line names line 0.
- **Fixed:** a mixin's method called bare from a method of the class that `adds` it (`log("x")`
  rather than `.log("x")`) resolves to that method, in a plain and a generic class, and a raising
  one needs its `?` as the class's own would (BUG-921). It was refused at `-c` as
  "undefined name: 'log'". A mixin from another module still needs the `.`.
- **Fixed:** a function value passed to a generic class's constructor -- an inline lambda, a
  named function, a capturing lambda -- is converted to the parameter's `def(...)` type, as a plain
  class's constructor argument already was, both for `Box(int)(...)` and for a used module's
  `lib.Box(int)(...)` (BUG-920). It passed `-c` and failed inside zig: "expected
  `_ZbrFn(fn (i64) bool)`, found `fn (i64) bool`".
- **Changed:** `extend` adds methods only, and says so: an `implements`, `is` or `adds` clause
  after its type name is refused by name, with the fix -- wrap the type in a struct that
  implements the interface (BUG-919). It was refused as "must have a body". QUICKSTART §42 had
  documented `extend str is Printable`, which never compiled; the claim is gone and the section
  shows the wrapper. Retroactive conformance was declined for 1.0: extensions are file-scoped,
  so conformance would differ from file to file, and exported it would let two modules make one
  type conform two ways.
- **Changed:** a method on a list's element or a map's entry whose own body grows, shrinks or
  empties that container, or removes its own key, stops the program by name on the Zig route
  too (BUG-910, the Zig half; the V half is below), with the V route's words. On the Zig route
  such a method READ the storage the list had freed (Debug printed `-6148914691236517201`) and
  its write was lost. The check runs after the call -- before a raising method's error goes
  on -- and costs one count and one pointer comparison per method call on an element place.
- **Fixed:** a list or map held in a MODULE-LEVEL `var` can be stored into and read by index on
  the Zig route (BUG-912): `gl[0] = 9`, `gl[1] += 5`, `gm["a"] = 1`, `print(gm["a"])`. These
  passed `-c` and failed inside zig: a module var is unknown to the name registry the store
  path consulted, and the read path's fallback to inference knew a List and not a map.
- **Changed:** V route: a method on a list's element or a map's entry whose own body grows,
  empties or removes from that container stops the program by name (BUG-910, the V half; the
  Zig half follows): "the list was grown or shrunk while a method ran on its element" / "the
  map's entry moved or was removed while a method ran on it". Its receiver was left in the
  storage the container had moved away from, and what it wrote was lost in silence. Checked
  after the call, and before a raising method's error goes on. The rule is the container's
  COUNT (or the element's address, or a key that is gone): a growth that happens to fit the
  room the container had is refused too, so the verdict does not depend on spare capacity.
- **Fixed:** a struct (or tuple) element of a list or map is changed in place on the Zig route
  (BUG-889, BUG-890): `vs[1].x = 7`, `vs[0].bump(10)`, `m["k"].x += 1`, `pairs[1].0 = 30`. These
  failed inside zig. The container and index run first, then the arguments or the value, then the
  element is reached, so an argument that grows the list writes into the list as it then is. An
  absent map key panics "fetch: no such key: <k>". A list literal of tuples can now have its
  elements written (its element type was a tuple of compile-time fields).
- **Changed:** V route: a struct that is a list's element or a map's value is changed IN PLACE
  (BUG-889, BUG-890; the Zig half follows): `vs[1].x = 7` and `vs[0].bump(10)` change the
  element, where this route changed a copy in silence. The index is evaluated in its turn and
  the element is reached after the value or the arguments have run, so
  `vs[0].bump(grow(vs))`, whose argument appends to the list, lands in the list as it then
  is. A map's value follows the same rule with its key (`m[k].x = v`; an absent key refuses
  as `fetch` does), and a tuple on the way is part of the place (`vs[0].t.0 = 9`, which
  reached V as a line no C compiler takes). Read as a value (`var p = vs[1]`) an element is
  still a copy. Also: `m[k] += e` on a map of integers is overflow-checked (the emitter had
  no type for a map's index read).
- **Changed:** a chained comparison is Python's on the Zig route too (BUG-886): `a < b < c`
  runs its operands left to right, each at most once, and stops at the first comparison that
  is false. It used to run every middle operand before comparing anything and read the first
  operand last, so `1 < bump() < bump() < bump()` called `bump` twice and `gm < setG(0, 3)`
  compared the value `setG` had just written.
- **Changed:** V route: a chained comparison is Python's (BUG-886): `a < b < c` runs its
  operands left to right, each at most once, and stops at the first comparison that is
  false. `1 < bump() < bump() < bump()` calls `bump` once where it called it twice; a name
  in the middle of a chain is read once even when a later operand changes it. (The Zig
  route's half is its own entry.)
- **Fixed:** V route: a `catch` capture reads as the raised message wherever a string can
  stand, as on the Zig route, and may be named `err` (BUG-883). `risky() catch |er| er.len`,
  a capture joined to a string or passed as one, and any capture named `err` were V's errors
  under "nothing refused".
- **Fixed:** V route: a struct with a field named like a module-level var builds (it was V's
  "variable shadows a global variable" under "nothing refused").
- **Changed:** a parameter's default is resolved where its def is DECLARED (BUG-867, Sean's
  ruling of 2026-12-02), and checked there: a name that exists nowhere in the declaration's
  scope is refused at the default (it read the CALLER's local of the name), as is a default
  naming its own or a LATER parameter (never an outer name in its place). A default naming an
  EARLIER parameter is refused as not yet supported on either route -- this is new where every
  call passed that argument, since the declaration is now checked when declared. A
  top-level def's default that reads a name is computed by a getter beside the def, so a
  caller's local, field or parameter of that name no longer stands in for it, and a default
  naming its module's var works from another module. Literal defaults are emitted as before.
- **Fixed:** defaults that need each other (`def a(x: int = b())` beside `def b(y: int =
  a())`) overflowed the compiler's stack; they are refused by name, once (BUG-868).
- **Fixed:** V route: the operands of one expression run left to right, as on the Zig route
  (BUG-881; SILENT). V fixes no order inside an expression and its C compiler chooses: under
  gcc `add(note("a"), note("b"))` ran b first, a receiver after its arguments, and under every
  C compiler a module var read to the left of a call that changes it (`g + bump()`) was read
  after the call -- 22 where the Zig route says 12. An operand that has an effect, or reads a
  place a later operand could change, is now bound to a temporary before that later operand
  runs; operands that cannot be seen to move are left as they were. With it: a compound
  assignment reads its target before its value (`g += bump()`); a store into a field of
  something computed evaluates that something first; a numeric range's bound is read once,
  when the loop begins (`for i in 0.to(n)` over a body that grew `n` did not end); and a
  module var's, a static's, a field default's or a const's value that needs a line of its own
  builds (it was V's error under "nothing refused").
- **Fixed:** V route: an `and` / `or` chain of more than thirty terms stops at the term that
  settles it (BUG-882; SILENT, or a panic). Past thirty terms every term was evaluated: 31
  calls where the Zig route makes 2, and `i < xs.count() and xs[i] == 7 and ...` read past the
  end of the list.
- **Added:** `tools/v_order_witness.sh` runs the operand-order fixtures under gcc and clang in
  WSL. The Windows V rows build with tcc, which runs a call's arguments left to right, so they
  cannot see an order that leans on the C compiler; gcc runs them right to left. A witness to
  run after touching the V emitter's operand order, not a gate.
- **Fixed:** V route: an expression that had to bind a temporary bound it on a line before
  its STATEMENT, so from a place that may not run, or runs again, it ran at the wrong times
  (BUG-869; SILENT). `while left() > 0`, with a list argument built in place, built the list
  once and never ended; an untaken arm of `if(c, a, b)`, the fallback of an `orelse` or a
  `catch` that was not needed, and an assert's message each built theirs anyway; a lambda's
  expression body bound its line outside the closure (V's error; BUG-873's first half). Each
  now binds where the expression runs.
- **Fixed:** V route: a counted loop reads its start, its bound and its step once, as the Zig
  route does (SILENT). V's three-part `for` reads the test and the step on every pass, so
  `for i in 0..xs.count()` over a body that adds to xs did not end there, and a bound that
  was a call was called on every pass.
- **Fixed:** V route: a chained comparison reads each operand once (SILENT). `0 < next() < 10`
  called next() twice. The order is the Zig route's: the middle operands first, the last only
  when every comparison before it held.
- **Fixed:** V route: `if if(a, b, c) > 0` (a condition that leads with an if-expression)
  builds; it was V's error under "nothing refused".
- **Added:** `sys.targetOs()` and `sys.targetArch()` return the operating system and CPU
  architecture the program was built for, as Zig names them (`"windows"`, `"linux"`,
  `"macos"`; `"x86_64"`, `"aarch64"`). A run-time value, not a compile-time fence. On the V
  route too, in the same words (`"unknown"` where V names no such target).
- **Changed:** `zebra --target v` on a program with a construct the V subset does not spell
  writes NO file and exits 1 (it wrote the file with a `panic` in the construct's place, exited
  0 and ended on a "run it" line). The refusals are on stderr, and the last line is the verdict.
  A `.v` left by an earlier run is removed and said. **Added:** `--partial` writes the partial
  file all the same (the V route only), says so, and still exits 1 (BUG-855).
- **Fixed:** `--target v` honours `--output-dir` (the `.v` was written beside the source)
  (BUG-857).
- **Added:** V route: `namespace`. A namespace's functions, vars, classes and structs, and
  inner namespaces to any depth, named bare inside it and by path outside it, with the scope
  rule of QUICKSTART §41 (a namespace's own declaration ahead of its parents', its parents'
  ahead of the file's), and the dotted form `namespace Outer.Inner`. It was refused by name.
  Refused by name instead of emitted: a namespace type that shares its name with another
  type of the program; two namespaces (or a namespace and a module) this route would write
  under one name (`Outer.Inner` and `OuterInner`); a namespace def named `main`.
- **Fixed:** V route: a def in one module and a module var in another under one bare name
  (`def count()` and `var count`) are each written under their module's prefix; both were
  written bare, V's "ambiguous call". Two declarations that would come out under one V name
  -- defs, module vars, static vars and defs, constructors (`Outer.innerGet` and
  `Outer.Inner.get`; a var `geoArea` and a prefixed `geo_area`) -- are refused by name. For
  two VARS this was silent: V takes a second `__global` of a name without a word, and the
  program ran with one variable where it declared two. A prefixed def named like a function
  of V's builtin, or like a class's constructor, is moved aside as a bare one is (a private
  builtin's body ran in its place).
- **Fixed:** V route: a type named with one capital letter is refused by name, with the fix
  (BUG-807). V keeps such names for generic parameters: it refuses an enum, a union or an
  interface of one, and a struct, class or sig it takes and then misreads where the runtime's
  generics have a parameter of the name: over `T`, `K`, `V` (its generic functions) it built
  no specialization for an inferred call (vlang/v#33201), and over `A`, `B`, `D` (its tuples)
  it read the type where the tuple's parameter stood (vlang/v#33210: beside `sig A`, `t.0` of
  an `(int, str)` printed as `fn (i64) i64`, silently; beside `struct A`, `print(t.0)` failed
  in the C compiler). Such a program was emitted without a word. All six letters are refused
  for a struct, class or sig, and `sig C` (V's C namespace); a struct or class of any other
  letter builds. So is refused a type of any kind named without a capital
  first (`struct pt`, `enum tone`, `sig fn1`: Zebra takes the name, V does not; a `type n =
  int` is written away and builds).
- **Changed:** V route: a default argument reads its DECLARATION's scope -- the callee's module
  (a namespace's own), its class's statics, an instance method's own fields and methods --
  not the caller's. `def byScale(w: int = scale)` beside a module `scale` of 100, called from
  a def with a local `scale` of 7, got 7; it gets 100. The same holds for a struct field's
  initializer at an implicit constructor. The declaration's scope holds the receiver, the
  parameters declared BEFORE the default and (for a field initializer) the fields before it
  (Sean, 2026-12-02). Three of those this route does not write yet, and refuses by name as
  NOT YET SUPPORTED: the receiver (`by: int = .step`, a bare field, a bare method) on any
  value but the caller's own `this` in a method of the same type (V said "undefined ident:
  `self`", or read the caller's field of the name without a word); an earlier parameter of
  the same def (`b: int = a`); an earlier sibling field in an initializer. Refused by the
  language, and never read as an outer name: a default naming a LATER parameter or itself, an
  initializer naming a later field (`def f(w: int = scale, scale: int = 5)` beside a module
  `scale` read the module's). Refused as before: a name the caller has a local of and V
  would read there; a default that comes back to itself; and, when the receiver's type is
  not known, a method name two types declare with different defaults (the first type's was
  written for both). A default is also converted
  into its parameter's type as a written argument is: a struct default at an interface
  parameter is a copy (it was passed as it stood, and the module's struct changed through the
  parameter), an int default at a float parameter is said. (The Zig route's half of the same
  ruling is open.)
- **Fixed:** a capturing lambda local in one function no longer captures a LATER function's
  bare call of the same name: a sibling method `step()` called after another method declared
  `var step = def ...` failed inside zig ("undeclared identifier '_zbr_l_step'") (BUG-858).
- **Fixed:** V route: a field read through a `this`-rooted chain (`.k.pet`) is typed by its
  own object. It was typed by the ENCLOSING class's field of the last name, so a method on it
  was called by another type's entry (and filled with that type's default).
- **Fixed:** V route: a class's `static var` -- read and written bare inside its class, as
  `Class.name` anywhere -- is one variable of the program; it was emitted as a field of the
  struct and V refused every use (BUG-856).
- **Fixed:** V route: a bare call of a local or parameter holding a function, in a class with a
  method or static of that name, calls the local (it called the method, silently) (BUG-850).
- **Fixed:** V route: a top-level def named like a public function of V's builtin module (`copy`,
  `error`, `free`, ...) builds (BUG-851).
- **Fixed:** V route: `s.len()` on a str or a container (the call form of `.len`).
- **Fixed:** a `namespace` is a scope: its functions, vars, types and inner namespaces are named
  bare inside it, ahead of a top-level declaration of the same name, as QUICKSTART §41 says; a
  namespace var can be read (`Geo.scale` failed inside zig); a positional `Ns.Pt(3)` builds; a
  class or struct declared in a namespace has its bodies resolved. **Narrowed:** a namespace `var`
  takes a literal initial value -- one computed at run time is refused, naming module level and
  `static var` (it was never usable) (BUG-853).
- **Fixed:** a local or parameter named like a method, a static, the constructor or a mixin
  method of its enclosing class or struct, or like a sibling function of its `namespace`,
  failed inside zig ("shadows declaration of ..."); it now takes a reserved Zig spelling, as
  a binder named `call` does (BUG-852, BUG-821).
- **Changed:** a `cue toString` may change only its own atomic fields -- an int, float, bool,
  byte or char, a `str`, an enum, an optional of one (a count, a cached text); changing a
  container, a class or a struct, directly or through a method it calls, is refused at the
  toString. A struct whose toString changes it is no longer shown by value: `print(t)`,
  `"${t}"`, a List of it printed or joined, a struct holding one, each refused naming
  `t.toString()` on a `var` as the fix (each used to fail inside zig) (BUG-849).
- **Fixed:** a local, parameter or loop variable named `call` broke every lambda declared
  where it was visible (zig: "shadows local constant", "duplicate struct member name 'call'")
  (BUG-846); a lambda calling another capturing lambda held in a local failed inside zig with
  "unused function parameter" (BUG-847); and in a class method, a lambda reading only `this`
  could not be called from another lambda (BUG-848).
- **A struct parameter and a `for ... in` variable are refused as constants** (BUG-844):
  assigning a field of one, or calling a method that may change its struct, is refused by
  `-c` naming the fix (`var p2 = p`; in a loop, `.set(i, ...)`). Both passed `-c` and failed
  inside zig ("cannot assign to constant", "expected type '*Rect', found '*const Rect'").
- **Fixed:** a struct method that changes nothing could not be called on a struct parameter
  or a loop element when it built a value (`cue plus` returning `Vec(...)`, so
  `def add(p: Vec, q: Vec) = p + q` did not build), called a method on a number or string
  field (`.x.toString()`), raised, or belonged to a struct with an `invariant` (outside
  `--turbo`). The receiver rule now judges a struct method with the struct's declarations in
  hand: a constructor or top-level call, a call on a primitive, string, container or class
  field, and a raise count only through what they contain, and a call to a sibling method
  only when that sibling changes the struct (BUG-845).

- **`implements` is checked at the declaration** (BUG-817): a class or struct that does not
  provide a method of its interface or of a super-interface -- through itself, a mixin it `adds`,
  or a cue `@derive` writes -- or provides it with another parameter count, is refused by `-c`
  at the `implements` entry, naming the member. It passed `-c` and failed inside zig, or, with no
  conversion anywhere, was never reported. Measured over 3,391 files of four repositories: no
  existing file is refused.
- **Fixed:** `xs[i] = v`, `xs.set(i, v)` and `m[k] = v` into a container of an interface, and a
  lambda with an interface parameter called with a class or struct value, failed inside zig
  ("expected type 'Shape', found '*Circle'"); the value is converted as at every other interface
  slot (BUG-839).
- **Fixed:** a `^T?` field read into a `T?` slot -- an argument, a typed local, a return, an
  assignment, `List(T?).add` -- and a `T?` into a `^T?` slot failed inside zig ("expected type
  '?Node', found '?*Node'"); the value is now dereferenced or boxed through the optional, as the
  non-optional `^T` / `T` pair already was (BUG-825).
- **Fixed:** `xs.parts.set(i, v)` on a list of a non-str type interned `v` as a str, and failed
  inside zig, when the same function also had a local `parts: List(str)` (BUG-826).
- **`struct X implements I`** (Sean): a struct converts to an interface it implements at every
  site a class does -- a local, a parameter, a return, a field and its default, an assignment,
  `List(I).add`, an optional interface, a super-interface, a generic interface, an interface of a
  `use`d module. The interface holds a COPY of the struct in a box: a method called through it
  changes the box, not the original; copies of the interface value share the box; `==` compares
  the structs by value; `iface is S` works, and so does `this` handed on from inside one of the
  struct's methods (a copy too). On the V route (Fable) a value struct meets an interface as the
  conversion of a fresh copy, `I(S{...(e)})`, at an argument, a declared local, an assignment, a
  return, a field default and `List(I).add` / `set`: V itself copies a struct it converts, except
  that one passed `mut` to an interface parameter is moved to the heap and aliased from then on,
  so the struct is never what is passed. A struct that is also taken by reference (`^S`) is still
  refused there by name, its methods panicking with the reason (`v-check` row
  `struct-implements`: three programs against the Zig route under both collectors).
- **V route, a method on a struct parameter (Fable; BUG-840):** `p.name()`, `print(p)`, a `${p}`
  hole or `p[0]` on a parameter of a struct that has a field-assigning method was V's "`p` is
  immutable" under "nothing refused" (every method of such a struct is `mut self` there). The
  call now goes through a by-value copy, anywhere an expression can stand. A method that may
  change its struct called on a parameter, and a field of a parameter assigned, are refused by
  name with the fix (`var p2 = p`): a struct parameter is a constant on both routes (`v-check`
  row `struct-param`).
- **V route, a local shared with a lambda (Fable; BUG-841, BUG-843):** a `var` local that a
  lambda captures and something writes is one variable to both, as on the Zig route. A V
  closure copies what it captures, so `var n = 1` / `var f = def(): int = n + 100` / `n = 2`
  printed 101 there, with nothing refused; the local now lives in a heap cell the closure
  shares. `this` read in a lambda in a class method builds (it was V's "`self` must be
  explicitly listed as inherited variable"). `capture var n = n` of a local another lambda
  shares is refused by name with the fix (`capture var n2 = n`) (`v-check` row
  `shared-capture`).
- **V route, a bare throwing call (Fable; BUG-842):** in a def with a method-level `catch`, a
  throwing call that stands bare inside an expression -- an initialiser, a receiver, an
  argument, a condition, a hole -- was written without V's `!` and did not build, with nothing
  refused. Only the statement form was marked.
- **V route (Fable):** a struct method that changes nothing can be called on a struct parameter
  wherever the Zig route allows it since BUG-845 (`p + q`, a method that raises: both routes
  read one table). `print(mk())` and a `${}` hole of a struct call result build when the
  struct has a field-assigning method (V's "cannot pass expression as `mut`"). A lambda held
  in a local and called with a struct or class value for an interface parameter builds, and
  the struct is copied as at a def's call (the V side of BUG-839).
- **V route, faster list indexing (Fable):** `xs[i]` and `xs[i] = v` check the bounds once and
  reach the element directly, where V's checked access reloaded and multiplied on every access.
  zebra-sci's loops (`a @ b`, `solve`) take 0.33 to 0.65 of their former time, nothing slower;
  an index past either end is still refused in V's words (`v-check` row `index-bounds`).
- **V route:** `List.reserve(n)` works (it was refused: the runtime had no such method). Under
  `-gc none` a list grown by `add` keeps every block it outgrew, so Fable's zebra-sci
  measurement of a million-float list peaked at 1,572 MB growing against 770 MB reserved. A
  negative n traps with the Zig route's words; an n past V's 32-bit array capacity is refused
  by name. `v-check` gains a `reserve` row.
- **Calling a local that holds an int, a float, a bool or a str is refused** (BUG-837):
  `var count = 5` then `count(1)` reports "`count` is a local holding int, not a function" at the
  callee; it used to pass `-c` and fail inside zig. A local whose name is also a free function or
  a class is not refused, since the call may be to that function or class.
- **Fixed:** a call to a free function written before a same-named local is declared, or in that
  local's own initialiser (`var twice = twice(4)`), failed inside zig with "use of undeclared
  identifier"; the same applied to a module variable (`var total = total + 1`) (BUG-834). The
  local's name means the outer thing until its declaration, and again after its block ends.
- **V route (Fable):** `v -prod` builds the emitted program (BUG-830: the runtime's printer, a
  zero field default, unused temporaries); an operand of `+` is evaluated once (BUG-836, a silent
  wrong answer since 2026-11-17); a module-qualified call, function value or global keeps its
  module (BUG-829); a local lambda is called rather than a same-named free function (BUG-833);
  `Timer` reads a monotonic clock (BUG-831); `==` on interface values follows the Zig route's rule
  (BUG-810); a class's own `at` / `last` keeps its return type (BUG-832). `v-check` gains rows for
  each, a cues row, and a `v -prod -check` row with a planted control.
- **A positional argument to an optional parameter is type-checked** (BUG-835): `b.add("x")` for
  `def add(extra: int? = nil)` is refused at the argument ("expected int, got str"); it used to pass
  `-c` and fail inside zig. `nil` and an optional value are accepted as before.
- **Fixed:** a method's positional argument checked against a same-named free function (BUG-827,
  `b.total(1)` beside `def total(b: Box, ...)`); a method reading `this` only in an `assert`, a
  `raise` message, a destructuring `var`, a `for` filter or `<<-` failing inside zig with "pointless
  discard" (BUG-828).
- **Operator and index cues** (QUICKSTART "Operator and index cues"): a class or struct declaring
  `cue plus` / `minus` / `times` / `div` / `rem` / `negate`, their `r`- forms (`2.0 * a`), their
  `Assign` forms (`a += b`) and `cue at` / `cue set` (`a[i, j]`, `a[i, j] = v`) gives the operator a
  meaning. These cues may be overloaded by parameter types; the type checker picks the overload and
  refuses an ambiguous one. `a[i, j]` (a multi-index) parses. Names starting with `zbrop_` are now
  reserved. Refusals added: `throws` or a defaulted parameter on such a cue, a wrong shape, `static`,
  a `def plus` beside `cue plus`, an operator cue on a generic type / interface / `extend` / mixin,
  `a /= b` without `cue divAssign` (never a fallback to `/`), `[i, j]` on a List or str, a struct
  temporary as the receiver of `set` or an Assign cue.
- **A source under a directory whose name contains `.zbr` compiles** (BUG-824): the output file's
  name was taken from the text before the first `.zbr` in the whole path, so
  `x.zbr-dir/hello.zbr` emitted `x.zig` (and `--output-dir` wrote `<out>/.zig` for a
  `.zbr-tmp/` path). The extension is stripped as a suffix now.

- **`~` on an integer literal builds** (BUG-823): `~3` was emitted as Zig's `~3`, which Zig refuses on
  an untyped integer; it is cast to `int` first.
- **Arithmetic on a class or struct value is refused by the type checker** (BUG-822): `a - b`,
  `2 * a`, `-a`, `~a`, `a += b`, `n += a`, `"x" + a` and the other forms on a user type passed
  `-c` and failed inside zig with messages about generated code. They are now refused at the
  operand, by `-c`, `zebra diagnostics` and `--target v` alike. Arithmetic on a user type's fields
  is unchanged; `"x" + a` says to convert with `.toString()` or interpolate. Operator cues, which
  will give these operators a meaning on a type that declares them, are planned
  (`docs/NEXT_STEPS_to_1.0.md`).
- **"cannot infer the type of `x`" is reported by the editor and the V route** (BUG-778, fifth
  rule; BUG-017 / BUG-758 / BUG-805): an untyped name used as an operand of `+`, with `.len`,
  indexed, or as the receiver of a list method is refused by the type checker, so
  `zebra diagnostics` (the LSP) and `--target v` report it at the same line, column and message
  as `-c`. `--allow-inference-guess` still lets the Zig build guess (with a warning); the editor
  and `--target v` refuse either way, since neither has a guess to fall back on. A lambda passed
  to a List's `.map` / `.filter` / `.reduce` takes its parameter types from the list, as the Zig
  build always did; an untyped lambda parameter anywhere else (`run(def(x) = x + 3)`, BUG-805) is
  now reported by the editor too. `+` on a class or struct value said "cannot infer the type"
  of a value whose type is known; it now says `+` has no meaning for that type. 3
  refusal-parity gaps remain, all module resolution in `zebra diagnostics`.
- **`f()?.m()` on a throwing `f`, and a throwing function passed as a value, are reported by the
  editor and the V route** (BUG-778, fourth rule; BUG-729 / BUG-730): both are refused by the
  type checker, so `zebra diagnostics` (the LSP) and `--target v` report them at the same line,
  column and message as `-c`. The function-value rule covers an argument, a var init, an
  assignment, a list-literal element and `List(Sig).add`. 10 refusal-parity gaps remain.
- **"cannot fail, so this `catch` has nothing to handle" is reported by the editor and the V
  route** (BUG-778, third rule; BUG-546 / BUG-764): a `catch` or `?` on a call that cannot
  fail, and a method-level `catch` whose body cannot fail, are refused by the type checker, so
  `zebra diagnostics` (the LSP) and `--target v` report them at the same line and column as
  `-c`. A `catch` on a MIXIN method that cannot fail is now refused in Zebra's words (it
  passed `-c` and zig refused it, "expected error union type"). 12 refusal-parity gaps remain.
- **A `zebra` that cannot find its runtime says which file and where it looked** (BUG-815):
  a copied binary with no `stdlib_preamble.zig` beside it, outside a checkout, panicked
  "File.read error" on every command that compiles, `-c` included. It now exits 1 naming the
  file, the three places tried, and the fix.
- **"throws call needs '?'" is reported by the editor and the V route, with a column**
  (BUG-778, second rule): an unmarked call to a function that can fail is refused by the type
  checker, so `zebra diagnostics` (the LSP) and `--target v` report it too, at the call's
  line AND column (it was `file:9:`, now `file:9:5:`). No program that built before is refused.
  14 refusal-parity gaps remain.
- **A `throws` method on an interface declared in the same module works** (BUG-778): a call
  to it under a method-level `catch` is routed to the catch (it was refused as "nothing in the
  body before this `catch` can fail"), and an unmarked call is refused in Zebra's words (it
  passed `-c` and failed inside zig, "expected type 'i64', found 'anyerror!i64'").
- **A `?` inside a lambda is refused by the editor and the V route too** (BUG-778, first
  rule): the refusal ("this `?` would propagate the error out of a lambda") moved from code
  generation into the type checker, so `zebra diagnostics` (the LSP) and `--target v` report it
  at the same line and column as `-c`. It is now also found in a lambda that initialises a
  module variable or a field default. A new gate, `refusal-parity`, checks every must-reject
  test against all three; 21 known gaps remain, baselined.
- **An optional class fills an optional interface** (BUG-792): `var i: Namer? = md` with
  `md: Dog?`, and the same value passed, returned, assigned, added to a `List(Namer?)` or used
  as a field default. A nil stays nil. It used to pass `-c` and fail inside zig ("expected type
  '?Namer', found '?*Dog'"). Interfaces declared in another module too.
- **A list literal of class values fills a `List(Interface)`** (BUG-809): `var xs: List(Namer) =
  [a, B()]`, and the same literal assigned to a `List(Namer)`, passed to one, returned as one, or
  given as a field default. Each element becomes the interface value. It used to pass `-c` and fail
  inside zig ("expected type 'Namer', found '*A'"). A field default such as `List(float) = [1, 2]`
  now takes its declared element type too.
- **`var n: Namer = mk()` with `def mk(): B` builds** (BUG-811): a typed interface local
  initialised from a function that returns a concrete class. The function's name had been taken
  for the class (zig: "undeclared identifier '_vtable_mk_Namer'").
- **`==` on interface values compares concretely** (BUG-788): the same concrete type, then that
  type's own rule -- its `cue equals`, identity for a class without one, fields for a struct.
  Different concrete types are unequal. The same rule applies between an interface value and a
  class value, through an optional interface, and in `contains` / `in` over a `List(Interface)`.
  It used to pass `-c` and fail inside zig ("operator == not allowed for type"). Zig route; the V
  route is BUG-810.
- **`==` on union values follows the equality rule** (BUG-806): same variant, then the payload
  compared the way a field or `contains` compares it, so a `List` payload compares by elements and
  a class payload with `cue equals` by its cue. Between two union variables or parameters it
  built nothing before (zig: "operator == not allowed"); with a constructor on one side it
  compared container payloads by handle. `x == Sh.none` is unchanged.
- **`contains` / `indexOf` over a `List` of a plain struct builds under Zig 0.17** (BUG-808): the
  runtime's field-by-field comparison used a type-info field 0.17 removed.
- **Calls through an interface receiver** fill an omitted default argument (BUG-798) and wrap a
  class argument passed to an interface parameter (BUG-799); both passed `-c` and failed inside
  zig. A method an interface inherits from one it implements now has a type in the front end
  (BUG-800): `k.tag() + 1` was refused "cannot infer the type". A generic parent interface
  (`implements Comparable(T)`) is not yet searched.
  Named arguments through an interface bind by name (BUG-801), a named `def` into an interface
  method's `sig` parameter is wrapped (BUG-802), and an interface method may name a parameter `f`
  (BUG-803, which shadowed the vtable thunk).
- **`@derive` on anything but a `struct` is refused** at the `@derive` (BUG-791). On a class it
  was accepted and half-applied: `==` stayed identity while the derived `equals` sat unused. The
  message names the cues to write instead.
- **A constructor inside an interpolation hole** (`"${One(4)}"`) builds (BUG-793); it passed `-c`
  and zig refused the struct literal it emitted as a method receiver.
- **`@derive(Debug)` prints a `char` field as the character** (`P(c=q)`), as `print` does, not
  its code point (`P(c=113)`) (BUG-794).
- **`==` decides equality one way wherever it is asked** (BUG-787, BUG-789, BUG-790). A
  `@derive(Eq)` struct compares each field as `==` would, so a nested struct or union, a `str?`
  or a container field no longer fails inside zig. `==` with an optional operand -- either side,
  or both -- is nil-aware (both nil equal, one nil not) and otherwise compares the values,
  through `cue equals` when the type has one; `C == C?` and `K? == K?` failed inside zig and
  `C? == C?` was identity past the cue. `List.contains` / `in` compare each element the same
  way: a struct element compiled nowhere, and a class's `cue equals` was ignored (identity).
  Container `==` also uses an element class's cue now. A class without `cue equals` still
  compares by identity everywhere. One runtime helper, `_zbr_val_eql`, carries the rule.
- **A class converts to an OPTIONAL interface it implements** (BUG-784): `var s: Show? =
  Dog(..)` (or a `Dog`-typed local or call), a `Show?` parameter, a `List(Show?)`'s `add`, and
  a `Show?` assignment, for an interface of this module or a used one. Two non-optional sites
  were broken the same way and are fixed with it: `s = Dog(..)` into a `Show` LOCAL (only a
  field was converted) and a `Show` field's default initialiser. All passed `-c` and failed
  inside zig ("expected type '?Show', found '*Dog'"). A `Dog?` into a `Show?` is BUG-792.
- **An `int` value initialising or assigned to a `float` widens** (BUG-785): `var f: float =
  xs.count()`, `= three()`, `= n` for a runtime `n`, the same into `float?` and `float32`, and
  `g = n`. They passed `-c` and failed inside zig ("expected type 'f64', found 'i64'"); only a
  literal, or a local initialised from one, was converted. `g += n` already widened (BUG-445).
- **`t[1]` on a tuple is refused at `-c`** (BUG-781), naming `.1` for a literal index and
  explaining that a computed index has no single type. It used to pass the front end and fail
  inside zig's std ("Expected pointer, slice, array or vector type"). Read elements with `t.1`.
- **`dt.inZone(name)` returns `DateTime?`; `DateTime.local()` is new** (BUG-711; surface:
  `DateTime +local`, and the 82 IANA zones `inZone` knows are listed in SURFACE.md). A zone the
  runtime does not know was answered in UTC, silently, so a typo printed the UTC time beside the
  zone it asked for. Now a computed unknown name is nil, and a literal one is refused at `-c`
  naming the nearest real zone, as is `inZone()` with no argument. **Breaking:** a caller unwraps
  (`dt.inZone("America/Denver")!`, `if dt.inZone(z) as t`, `dt.inZone(z)?.hour orelse -1`).
  `DateTime.local()` is the current time in the machine's own zone (the OS's offset); a program
  calling it links libc. `DateTime.now()` is documented as UTC, which it always was.
- **`x.hash()` on a builtin is `Hash.fnv64`** (surface: `str +hash`). A user type answers
  `x.hash()` with its `cue hash`; now `str`, every integer width, `char` and `bool` answer it too.
  On a `str` it is `Hash.fnv64(s)`; a `char` hashes as its one-character string
  (`'a'.hash() == "a".hash()`); on an integer or `bool`, FNV-1a 64 of the value as eight
  little-endian bytes of an `int`. Stable across releases, and not the hash a `HashMap` uses internally. This
  reverses BUG-738's removal of `s.hash()`, which never worked; `bool` / `char` `.hash()` failed
  inside zig before (BUG-773). QUICKSTART's `Hash` table also gains `fnv64`, `xxHash64`, `crc32`
  and `hmac512`, which existed and were not documented.
- **`@derive(Hash)` returns an `int`**, as a hand-written `cue hash` does; it returned an
  unsigned value larger than any `int` (BUG-776). Same bits, read as signed.

- **Four more programs refused in Zebra's words instead of inside zig.** A `\u` escape without
  braces (`\u00eb`, the Python spelling) or with an unclosed `\u{` (BUG-705); a `withHeader`
  whose result is dropped -- it returns a new response (BUG-742); a method-level `catch` over a
  body in which nothing can fail (BUG-764); a `?` inside a lambda, which cannot raise (BUG-767).
- **Six programs that passed `-c` and failed inside zig now build.** `.withHeader` on a
  response made with `HttpResponse(status, text)` (BUG-741); a class, struct or container as a
  generic function's type argument (BUG-744); a `= {}` default on a `HashMap` / `Set` field
  (BUG-753); an int literal under `:x` / `:X` / `:b` (BUG-759); a catch binding sharing its
  name with a local, or with an earlier loop variable (BUG-763); `?.count()` and other builtin
  methods on an optional List / str / Set / map (BUG-765). And a user method named `items`
  keeps its declared element type in a `for` loop (BUG-762).
- **A whole float in a spec'd hole keeps its `.0` (BUG-760).** `${2.0:>6}` is `   2.0`,
  `${2.0:06}` is `0002.0` and `${2.0:+}` is `+2.0` (it printed `     2`, `000002`, `2`, and
  warned the `+` was ignored): a float hole with no precision or type letter pads the plain
  hole's text. On the V route too.
- **A value that cannot be nil is refused in a nil comparison; `Uri.parse` is optional
  (BUG-739).** `mk() != nil` with `mk` returning a class, enum or union (or a runtime object
  such as `CsvTable`) is refused at `-c`, as for an `int`. `Uri.parse(s)` returns
  `UriResult?` as documented: nil when the text does not parse, where it returned a result
  of empty fields. Unwrap it (`Uri.parse(s)!`, `if Uri.parse(s) as u`).
- **`s.hash()` is removed from `str` (BUG-738).** It was accepted by the checker and had no
  implementation, so every use failed inside zig. It is refused by name now; hash a string
  with `Hash.fnv64(s)`. Surface: `str: -hash`.
- **A module can expose a name equal to its own (BUG-732).** `use risky exposing risky`,
  `use Shade exposing Shade` and the same for a class or namespace left every reference to
  that name undeclared inside zig. They bind now, and a type or namespace exposed this way is
  what the name means (`Shade.dark` is the enum's member), as for a plain `use Lexer`.
- **An optional list where a list is required is refused at the value; the `else` of
  `if x == nil` narrows (BUG-731).** `for it in f()`, `g(f())` and `var xs: List(T) = f()`
  with `f` returning `List(T)?` passed `-c` and failed inside zig; each is refused now, naming
  `!`, a nil check and `if ... as`. The `else` branch of `if x == nil` (or an or-chain of them)
  treats every name as non-nil, as the then-branch of `!= nil` already did.
- **A function that can fail is refused as a function value (BUG-730).** No `def(...)` type
  can raise, so passing a throwing function as an argument, a var init or a list element was
  refused by zig inside `zebra_rt.zig`, with no `.zbr` line. It is refused at the value now,
  naming the function: handle the error inside it (a method-level `catch`) or call it and pass
  the result. `lib.f` as a function value -- not called -- compiles now; it emitted a name
  zig could not find (BUG-766).
- **Under a method-level `catch`, a throwing call nested in an expression reaches the catch
  (BUG-729).** `for x in f(n)`, `"${f(n).count()}"` and `1 + f(n).count()` emitted Zig that
  did not parse. `f(n)?.count()` on a throwing `f` is refused by name: `?.` is optional
  chaining; write `(f(n)?).count()`. A `print` of an interpolated string now carries its line,
  so a refusal there names it and `zebra debug` can stop on it.
- **A throwing function from another module is a throwing callee (BUG-728).** With
  `use m exposing f`, an unmarked `f()` is refused for want of `?` (zig refused it before, about
  code you never wrote), and under a method-level `catch` its error reaches the catch, as in one
  module.
- **A runtime `int` with a width no longer prints a `+`, and its sign flag is honoured (BUG-725).**
  `${n:>3}` is `  1` (it was ` +1`), `${n:+}` is `+1` and `${n: }` is ` 1` (the flag was dropped),
  as in Python. A float's `+`, and `+` with the `0` flag, are still ignored with a warning.
- **A `ZEBRA_ZIG` that does not exist is refused by name, and a program that cannot start is
  named (BUG-724).** It was a bare `spawn failed`. `sys.run` now reports
  `spawn failed: could not start '<program>' (<error>)`, and `sys.exec_inherit` prints that line
  instead of returning -1 silently.
- **An unannotated `map`/`filter` result is typed, and an index on an untyped receiver is refused
  (BUG-758).** `var ys = xs.filter(f)` is a `List` of the element type and `var ys = xs.map(f)` a
  `List` of what the lambda returns (int, float, bool or str), so `ys[i]`, `ys.len` and `for` work
  without an annotation. `x[i]` on a receiver whose type is unknown is now refused at -c, naming
  it, as `.len` already was -- it used to fail inside zig about runtime code.
- **Lists from `keys()`, `re.split`, `re.findAll` and CSV rows belong to the program (BUG-757).**
  They were built on the page allocator, so in a `--library-mode` host the first `add` freed a
  block through the host's allocator ("Invalid free" under a DebugAllocator), and every call took
  a page nothing returned. CSV's row and header helpers also returned a SHORTER row on an
  allocation failure; they stop with "OOM" now.
- **A name a Zig primitive type owns works in every binding (BUG-755).** `if x as u2`,
  `else if ... as`, `is T as`, a tuple destructure and the value of `for i, v in list` emitted the
  name bare, and zig refused the program ("name shadows primitive") although `-c` passed; they
  are escaped now, like locals and parameters always were.
- **A JsonValue is a shared handle (BUG-751).** Assignment, parameters and fields share it, and
  a value read out of an object or array (`get`, `tryObj`, `v[k]?`, `tryList`'s elements) is a
  handle into it, so a change through it is seen in the parent -- before, a store through a
  second name was seen or not depending on whether the container had room. `put`/`append` of a
  JsonValue still store a copy (BUG-722). Replacing a key leaves an old handle holding the old
  value; the 256-level limit counts from the root of the tree. `put` through a JsonValue
  parameter now compiles (it failed inside zig). Same on the V route.
- **A JsonValue prints as its JSON (BUG-754).** `print(v)`, `"${v}"` and `v.toString()` printed
  std.json's debug form (`object({a: string("b")})`); they now print what `stringify()` does,
  on both routes. A string value prints with its quotes.
- **Growing an outer list inside an `allocate` block is a compile error (BUG-750).** A `List`
  or `StringBuilder` made outside a scoped block and grown inside it (`add`, `append`,
  `reserve`, `appendChar`) grew in the block's memory and lost its buffer at the block's end
  -- wrong values, or a crash for strings, with no error. The call is now refused, naming
  `<<-`: build the list inside the block and `outer <<- inner`. `HashMap` / `Set` and
  `Page()` / `Smp()` / `C()` blocks are not affected. Lexical: growth inside a function called
  from the block is not seen.
- **JSON objects nest through the builder (BUG-722).** `put(k, v)` and `append(v)` take a
  JsonValue and store a snapshot -- a deep copy, so a later change to `v` is not seen; a value
  that would nest deeper than 256 levels stops the program naming the limit. Both used to pass
  `-c` and fail inside zig. Their arguments are typed now (`o.put("n", 5)` is refused naming
  `putInt`), and `put` on a parsed object no longer crashes once it grows ("incorrect
  alignment": the map was grown with an allocator it did not come from). What the builder
  stores outlives an `allocate` block. `put` on anything but an object and `append` on anything
  but an array stop the program naming it (`Json: put on an array -- ...`); they did nothing,
  so the value was silently lost.
- **Running out of memory while printing a value panics ("OOM").** `print`, `${...}` and
  `toString()` used to write `?` in the value's place and carry on, so the output looked
  like the value's text.
- **A class that reaches itself through a field prints (BUG-749).** `print(leaf)` for a class
  with a `next: Leaf?` field did not build ("dependency loop" inside the runtime printer). It
  prints now, and a real cycle is written `Leaf{...}` where it repeats instead of overflowing
  the stack; an object two fields share prints in full both times. Nesting deeper than 256
  classes is cut the same way.
- **`HttpResponse` and `CalendarView` fields have types (BUG-721).** `var u = resp.text` then
  `u.len` was refused ("cannot infer the type of `u`"). `resp.text` is `str`, `resp.status` is
  `uint16` (the runtime's own width), a CalendarView's `year`/`month`/`day`/`weekday` are `int`
  and `monthName`/`era` `str`. `resp.headers` is still untyped.
- **`-c` refuses a wrong value in a class-typed slot (BUG-709).** `html("<p>")` for
  `def html(body: SafeHtml)`, `return name` from a function returning `SafeHtml`,
  `var h: SafeHtml = name`, `html(5)`, `html(Other())`, and a constructor given the wrong type
  (`Pt("a")` for `cue init(x: int)`) all passed `-c` and failed at build as a zig type error.
  Each is now `type mismatch: expected SafeHtml, got str` at the value's column. Constructor
  arguments were not type-checked at all before. A generic `T`, a `sig` parameter, an optional
  slot given `nil` and an interface given an implementing class are unchanged. Measured: no
  file in this repo, zebra-ide or the GameEngine changes verdict.
- **`x.toString()` is the text `print` shows (BUG-743).** On a List, HashMap, Set, a class
  without a `toString` cue, a struct or an enum, `toString()` returned Zig's struct dump --
  `.{ .items = { 1, 2, 3 }, .capacity = 17, ... }`, a map's allocator addresses (different every
  run), a class's `_type_tag`, an enum's `.green`. It now goes through the same formatter as
  `print` and `${x}`: `[1, 2, 3]`, `{a: 1}`, `Pt{x: 1, y: 2}`, `green`. A type with its own
  `toString` cue, a char, int, float, bool and str are unchanged. **Behaviour change** for any
  program that printed or compared those dumps.
- **A server whose port is taken exits 1 (BUG-727 follow-up).** `Tcp.serve`, `Ws.serve` and
  `Http.serve` printed `cannot listen on 127.0.0.1:<port>: AddressInUse` and returned, so a
  program went on past a server that never started. When a Zebra `main` owns the process, it
  now exits 1 after printing that line, on every OS. A `--library-mode` script or a Zig host
  that calls the runtime's serve functions keeps print-and-return: one held port must not end
  a host's process (the GameEngine's NetHost). The runtime tells the two apart at run time by
  `_zbr_main_tid`, which only a non-library entry sets. **Behaviour change:** code after a
  `serve` call no longer runs when the port is taken. `Http.serve(..., restart: true)` is
  unchanged (it already stopped with exit 98).
- **`private` is enforced on methods, and across modules (BUG-708).** A private method was
  callable from anywhere, and a private field was reachable from a module that `use`d its class;
  only a private field within one file was refused. Both are refused at `-c` now, naming the
  member and the class (`'hidden' is private to Vault`); the class's own methods, static methods
  and lambdas inside them still reach every private member. **Source change** for code that
  reached a private member from outside its class: make the member public or go through a
  method.
- **`s.decodeBase64()` returns `str?` (BUG-733).** It panicked ("invalid base64") on any input
  that was not base64, so a server decoding a client value ended on one bad request. It is nil
  there now, like `Base64.decode(s)`. **Source change:** a use that wants the string writes
  `s.decodeBase64()!` (or `orelse`, or `if ... as`).
- **`Json.parse` returns nil past 256 levels of nesting (BUG-734).** It accepted any depth, and
  `Json.stringify` of a value deeper than 256 panicked, so a client's deep JSON body ended a
  server that echoed or stored it. Each `[` or `{` outside a string is a level; 256 parse and
  write back, 257 is nil. The V route's half (the same count) is Fable's, and follows.
- **BUG-701 is closed:** with BUG-733 and 734, no operation the option A sweep applied to request
  data can end a server, and `Http.serve(port, handler, restart: true)` restarts one whose own
  handler panics.
- **`s.chars()` and `s.bytes()` are values (BUG-723).** Bound to a variable, returned or kept
  in a field, `s.chars()` is a `List(char)` of the items `for c in s.chars()` yields
  (codepoints, and an escape char for a byte that is not UTF-8) and `s.bytes()` a
  `List(byte)`. Both passed `-c` and then failed inside zig; the V route already built them.
  `print` of a `List(char)` shows the characters, `['a', 'é']`, where it showed numbers.
  So does `print(c.toLower())` / `print(c.toUpper())`: `a`, where it printed `97`.
  The loop forms are unchanged and still build no list.
- **On Windows a second server can no longer listen on a port another server holds (BUG-727).**
  Zig 0.17 binds through AFD in its shared mode, so a second `Http.serve` / `Ws.serve` /
  `Tcp.serve` on a held port listened silently and the old server went on answering. The
  runtime now opens the listener through winsock with `SO_EXCLUSIVEADDRUSE`: the second server
  prints `cannot listen on ...: AddressInUse` and its serve returns, as on POSIX. A port whose
  server just stopped can still be listened on at once. A host that is not this machine's now
  reports `AddressUnavailable` on Windows and says so outright instead of asking.
- **`Http.serve(port, handler, restart: true)` restarts a server that crashes (BUG-701,
  option B).** The calling process becomes a supervisor and runs the program again as the
  server process. It restarts it after a panic or crash, with a backoff from 100 ms; the sixth
  crash in 60 s stops it with exit 1. A handler's `sys.exit(0)`, Ctrl-C, or a server that
  cannot listen (exit 98) stop it without a restart. The server process runs `main` again
  from the top, so every module-level `var` starts over: a rate limit kept in memory is reset
  by a crash. Killing the supervisor ends the server process too. The call must come from
  `main`'s own thread, once per program; `Ws.serve` and `Tcp.serve` refuse `restart:` by name.
  `serve`'s `host:` and `restart:` are placed by name, in either order.

- **`s.fromHex()` and `Path.dirname(s).len` compile (BUG-737, BUG-740).** Both passed `-c` and
  failed inside zig: every program calling `fromHex` ("value of type '[]u8' ignored"), and a
  member read straight off `Path.dirname(...)`. `fromHex` answers the bytes, or nil for an odd
  length or a character that is not a hex digit.

- **`Http.serve` refuses a request it cannot read as sent, and a response header holding a line
  break (BUG-735, BUG-736).** These used to reach the handler with a value made up in place of
  what the client sent: a request line with no method, target or `HTTP/` version (method "GET",
  path "/"), a target that is not a path or holds a control byte, a header line with no colon or
  a name that is not a token, a bare CR or LF or a NUL in a header, a Content-Length that is not
  digits only (`12abc`, `-5` and an overflow were read as 0, the body dropped), two that
  disagree, and a body that ends short. Each is now answered `400 Bad Request` without calling
  the handler; a `Transfer-Encoding` is answered `501 Not Implemented` (its body was dropped too).
  A connection closed before sending anything gets no answer. A response header whose name is
  not a token or whose value holds CR or LF used to be written as given, so a handler echoing a
  request header could send a header line the client chose; the response is now a `500` and
  stderr names the header. Neither is a panic: the server keeps serving (BUG-701).

- **`Net.resolve` looks names up (BUG-726).** It called a function that only parses an address
  literal, so `Net.resolve("localhost")` answered an empty list, exactly as a name that does not
  exist did, and at most one IPv4 address ever came back. It now asks the system resolver and
  answers every address -- IPv4 first, so `.at(0)` is what it was, then IPv6 -- with duplicates
  dropped; an IP literal (IPv6 included) answers itself. A failed lookup prints
  `net: cannot resolve "host": <reason>` on stderr and answers an empty list: since a lookup that
  succeeds always has an address, empty means failed.

- **`--emit-exe=PATH`: build once, keep the executable, do not run it; `zebra build` uses it
  (BUG-720).** A program that ran could fail to BUILD: `zebra build` compiled each target with
  its own bare `zig build-exe`, which added no sqlite3.c, no libc, no `use`d C sources or
  prebuilt libraries, ran whatever `zig` was first on PATH, and on Windows wrote
  `zig-out/bin/<name>` with no `.exe`. Each target is now built by `zebra --emit-exe`, the run
  path's own compile-and-link with the last step replaced, so a build and a run of the same
  source are the same program (byte-identical on the fast debug backend, checked by
  `cli-surface`). `zebra build --release` / `--turbo` / `--cpu=` / `--single-threaded` reach
  every target; they used to build Debug whatever was asked. `--emit-exe` refuses a missing
  directory, a PATH that is a directory, and the flags that build nothing (`-c`, `--emit-zig`,
  `--shared`, `--target`, `--gui-backend`, `zebra test`), each by name.

- **`Sqlite.open` stops at its first refused pragma (both routes).** Under another connection's
  lock an open with `writeAhead: false` printed `sqlite: open failed: database is locked`
  twice, one per pragma; it prints once, and `lastError()` keeps the first refusal.

- **V route: a refused SQLite statement is reported, not a panic, and `Sqlite.open` takes `busyMs`
  (the V half of BUG-716 / BUG-717).** `db.lastError()`, `db.lastErrorCode()`, the one printed line
  (`sqlite: <what> failed: <message> (code N)` on stderr) and an empty list from a refused query, as
  on the Zig route; until now a refused statement ended a V-route program. `Sqlite.open(path,
  writeAhead:, busyMs:)` places its arguments by name before position there too. `tools/v_check.sh`
  gains a `sqlite` row that runs the Zig smoke's fixture and a second program on both routes.

- **Servers listen on this machine only unless told otherwise (BUG-719).** `Http.serve`,
  `Ws.serve` and `Tcp.serve` listened on every interface (0.0.0.0) with no way to ask for less, so
  a program started on a laptop answered on every network the laptop was on. They now listen on
  `127.0.0.1`; `host: "0.0.0.0"` (every IPv4 interface) or another IPv4 literal names the wider
  address. A hostname is refused rather than resolved, IPv6 is refused as not yet supported, and an
  address the machine does not have is refused with the OS's reason: a literal at `-c`, a value
  computed at run time when the server starts (exit 1). **A program that served other machines
  must now say `host: "0.0.0.0"`.** A host that calls the runtime directly passes the host as a
  third argument: `_ws_serve(port, handler, host)` (likewise `_http_serve`, `_tcp_serve`).

- **A refused SQLite statement is reported (BUG-716).** `exec` discarded the step's answer and a
  `query` refused mid-way answered the rows read so far, so a write refused by a lock wrote nothing
  and said nothing, and a refused read looked like "no rows". Every refusal now prints
  `sqlite: <exec|query|...> failed: <message> (code N)` on stderr, and `db.lastError(): str?` /
  `db.lastErrorCode(): int` (SQLite's primary code) answer for the last call. A refused query
  answers an EMPTY list.

- **`Sqlite.open(path, busyMs: 5000)` (BUG-717).** The open sets SQLite's busy timeout, 5 s by
  default, before its own pragmas, so a second writer waits for the lock instead of being refused
  at once; `busyMs: 0` refuses at once. `Sqlite.open`'s arguments after the path are matched by
  name, then by position.

- **SQLite links when a `use`d module is the one that opens the database (BUG-718).** The link
  decision read only the root module, so a program whose `Sqlite.open` sat in a module failed with
  16 undefined `sqlite3_*` symbols.

- **V route: a `char` is a codepoint, `chars()` yields the Zig route's items, and `"${n:c}"` on an
  int is one byte (BUG-712, BUG-713; the V half of BUG-703).** Until now the V route's `char` was a
  byte: `"aéb".chars()` was four items there and three on the Zig route, and `"${206:c}${184:c}"`
  came out as four bytes instead of the two of `θ`. `zebra_rt.v` carries the agreed decoder (an
  invalid byte is the escape char U+DC00+b; rebuilt text is byte-identical), and `codePointCount`,
  `isValidUtf8`, `toValidUtf8`, `escapedByte`, `reverse`, `upper` / `lower`, `center`, `padLeft` /
  `padRight` with one argument and a width in an interpolation give the Zig route's answers,
  including on valid non-ASCII text where V's own functions differ. `:c` on an int outside 0..255
  traps with the same words on both routes. A byte's `toString()` on the V route is its number
  (it printed the character). `examples/v_poc_utf8.zbr` and `v_check`'s `fmt_c` row are the
  witnesses.

- **`Crypto.randomToken(n)`, `Crypto.hashPassword(pw)`, `Crypto.verifyPassword(pw, phc)`,
  `Crypto.equal(a, b)`.** Session tokens from the OS's secure random source (hex; `Random.bytes`
  follows `Random.seed` and is not for secrets); argon2id password hashes with OWASP's parameters
  as PHC strings, checked against RFC 9106 and OpenSSL, their ~19 MiB of working memory freed
  after each call; `verifyPassword` refuses a stored string asking for over 1 GiB before hashing;
  `equal` compares in time independent of where equal-length strings differ. Surface: `Crypto`
  gains the four. Asked for by Graze.
- **`Http.serve` hardening (BUG-698, BUG-699).** A handler's own `Content-Type` replaces the
  default instead of going out as a second line; 13 more status codes have reason phrases (303,
  422, 413...); a claimed body over 1 MB is answered 413 and an over-long header block 431
  without reading them, so one request can no longer exhaust the server's memory. No read
  deadline yet.
- **BUG-700: `HttpResponse.ok(..).withHeader(..)` builds**, as do `Csv.parse(s).rowCount()` and
  other chains onto a CsvTable / CsvWriter. They passed `-c` and failed inside zig.
- **`chars()` never panics on a str that is not UTF-8 (BUG-703, BUG-714).** A byte that is not
  part of valid UTF-8 is its own escape char (`U+DC00 + byte`) and is written back as that
  byte, so rebuilding a string char by char gives exactly its bytes; it panicked in Debug and
  segfaulted under `--release`, and inside an `Http.serve` handler any client could end the
  server with it. New: `s.toValidUtf8()` (display only) and `c.escapedByte(): int?`.
  `codePointCount()` counts the same items (it answered 0). `${n:c}` on an int is now
  `toUint8()`: a constant outside 0..255 is refused and a runtime one traps (it truncated).
  A surrogate char literal outside `\u{DC80}..\u{DCFF}`, or one above U+10FFFF, is refused.
  A char under a width (`${c:>4}`) is padded; the width was ignored.
- **A TCP peer that leaves can no longer end the program (BUG-715, BUG-704).** A client that sent
  a request and left before the reply ended a `Tcp.serve` server (`panic: WriteFailed`); a
  failed `conn.write` is now dropped and the next `read()` returns `""`. A server that reset the
  connection made the client's `conn.readAll()` panic `ReadFailed`; it now returns what arrived.
- **BUG-706: `zebra prog.zbr` exits with the program's own code.** It exited 1 for any non-zero
  program exit, through both the fast path and `--release`; the note now says the program exited
  N. A build failure still exits 1.
- **BUG-707: a 413 reaches a client that sends its whole body.** The server read at most 1 MB of
  a refused body before closing, so a client that really sent 3 MB was reset before it read the
  answer. It now reads up to what the request claimed (16 MB at most, 10 s at most).
- **BUG-710: `querySegments` reads a depth-2 nested procedure correctly.** Every column came
  back one place off (the first `""`, the second holding the first's value), with no error.
  A layout the reader does not account for now falls back to the walk instead.
- **`Crypto.verifyPassword` reads a cost parameter as digits only**, as the V route does:
  `m=19_456` and `m=+19456` are refused where Zig's integer parser would accept them.

- **`Http.request(method, url, headers: {...}, body: s)` and `req.header(name)`.** The HTTP
  client could not set a header, so no authenticated API was reachable, and it had only GET and
  POST. `Http.request` takes any of GET POST PUT DELETE PATCH HEAD OPTIONS, a `HashMap(str, str)`
  of headers (Host, Authorization, User-Agent, Content-Type, Connection and Accept-Encoding
  replace the client's own) and an optional body; it returns `HttpResponse?` like `Http.get`.
  A bad literal method, a body on GET/HEAD, an unnamed or misspelt argument after the URL and a
  header map of the wrong type are refused at `-c`; a header holding a line break panics. On the
  server, `req.header(name)` returns a request header (case-insensitive) or nil. `Http.serve` no
  longer sends a body in a HEAD response. Surface: `Http` gains `request`, `HttpRequest` gains
  `header`. The V route refuses `Http.request` by name. Asked for by the Pocket Lab manager.
- **BUG-697: `Http.json` / `Http.postJson` return `JsonValue?`** (the parsed body), as the
  runtime always did. They were typed `HttpResponse?`, so the JSON getters were refused at `-c`
  and `.text` failed inside zig. No existing program used either call.

- **`Sqlite.open` uses write-ahead logging by default.** It sets `journal_mode=WAL` +
  `synchronous=NORMAL`, so a commit no longer waits for the disk: a crash loses nothing, and a
  power cut may lose the last commits but never the file. `Sqlite.open(path, writeAhead: false)`
  sets the rollback journal (DELETE + FULL), switching back a file an earlier open left in WAL.
  New `db.journalMode()` returns SQLite's own answer (`"wal"`, `"delete"`, `"memory"`,
  `"unknown"`). Any other argument to `Sqlite.open` is refused at `-c`; a misspelt name would
  otherwise have been dropped. Found by the GameEngine: its 30 s save was a 56 ms frame in the
  rollback journal. Surface: `Sqlite.open` gains `writeAhead`, `SqliteDb` gains `journalMode`.
  The V route follows separately.

- **The V target: the collector is the default; `allocate` and `<<-` are in the subset; `--no-gc`
  added.** `zebra --target v` says its run line with `-gc boehm` (was `-gc none`), and `--no-gc`
  asks for none; `--gc` is still accepted and now unneeded. An `allocate` block is a region --
  the record of what the runtime made while it was open, freed at the block's exit -- and `<<-`
  copies a value out of it; `sys.memStats()` is mapped (arenaBytes is the collector's heap).
  Surface: one flag added (`--no-gc`), none removed. docs/design/memory_model.md §6c.
- **`zebra up` orders versions** (BUG-695). It decided "up to date" by a prefix test, so an
  installed 1.0.1 was up to date against 1.0.10, and a 1.0.0-dev build was offered 0.9.0 as an
  update. A prerelease now sorts before its release, `rc9` before `rc10`, and a build newer
  than the latest release says so and changes nothing.
- **A one-argument `HashMap(V)()` is refused at `-c`** (BUG-694), naming `HashMap(str, V)()`;
  it passed the front end and failed inside zig.
- **`allocate Arena()` / `allocate Debug()` blocks are much cheaper** (BUG-696). Their chunks
  came from the OS one call at a time; they come from a thread-safe general allocator now,
  which still returns large blocks to the OS. One block per item with small temporaries:
  9.8 s -> 0.66 s over 200,000 items, same peak memory. `--single-threaded` builds are
  unchanged.

---

## Release 0.9.0 — 2026-11-09 (everything since rc9)

**0.9.0 is the first release that is not a candidate.** It is "ready for others", not 1.0:
the language surface is not yet frozen (that is the 1.0 promise; see
`docs/NEXT_STEPS_to_1.0.md`), and the rc series has been where the semantics settled. Built
with **Zig 0.17.1**, like rc9. Since rc9: runtime-object types a program can name and that
refuse unknown members (BUG-680), WebSocket and server hardening (BUG-682, 684, 687), a port
in an `int` (BUG-688), typed `Http` client results (BUG-689), FTS5 and RTREE in the bundled
SQLite (BUG-686), an inline `split` accepted wherever a `List(str)` is (BUG-692), the
Scintilla hatch on the default GUI backend (BUG-693, which zebra-ide's headless tests need),
`querySegments` for stored procedures, free-at-sweep for embedding hosts, and V-backend
fixes (BUG-681, 690).

- **A server no longer leaks a handle per connection** (BUG-687). `Tcp.serve`, `Ws.serve`
  and `Http.serve` never detached the thread each connection ran on, so on Windows a
  long-running server held one more handle for every client it had ever accepted.

- **A port in an `int` variable works with every networking call** (BUG-688).
  `Tcp.connect`, `Tcp.serve`, `Ws.serve`, `Http.serve`, `Udp.bind` and `UdpSocket.send`
  took a 16-bit port that only a literal could reach; a computed port failed inside zig.
  They take `int` now, and refuse an out-of-range port by name.

- **`Http.get`/`post`/`json`/`postJson` results are typed** (BUG-689), so a misspelled
  member (`resp.body` for `resp.text`) is refused at `-c` instead of failing inside zig.

- **The bundled SQLite includes FTS5 and RTREE** (BUG-686). The compiler built
  `sqlite3.c` with no feature defines, so full-text search (`USING fts5`) and spatial
  indexes (`USING rtree`) failed at run time with "no such module". Both are enabled now,
  scoped to sqlite3.c; JSON functions were already built in.

- **An inline `split` / `lines()` goes anywhere a `List(str)` does** (BUG-692): as a
  function, method or constructor argument (positional or named, in or across modules),
  assigned to a `List(str)` local, field or container element, or added to a list of lists. It used to compile only as a variable's
  initialiser or a `return` value; elsewhere zig refused the lazy iterator.
- **`CodeEditor.sci` / `sciStr` build on the default backend** (BUG-693), answering 0 as they
  did on tui. Since Zig 0.17 refused `--gui-backend=tui`, the default backend is the headless
  one, and a program using the Scintilla hatch had no backend it could be tested on.
- **`JsonValue.values()` and `JsonValue.entries()` are refused at `-c`** (BUG-691). They were
  in the checker's known-method list but never implemented: a call reached the Map helpers
  and failed inside zig (`union 'json.dynamic.Value' has no member named 'KV'`, or `no
  field named 'items'`). The refusal names the documented forms -- `tryList()` for an
  array's elements, `keys()` and `get(k)` for an object. Neither was ever in QUICKSTART.
- **V backend: `f() catch nil` / `catch |e| ...` / `catch <value>` over a def returning
  `T? throws`** now builds (BUG-690). The option was declared `??T`, and the `or` block
  mixed `?T` with the `ZOpt[T]` wrapper.
- **`SqliteDb.querySegments(sql)` / `querySegments(sql, params)`**: a stored procedure's
  nested result sets as one row list with a leading `_segment` column. Moved from
  zebra-sprocket, whose v4 runtime patch added `query_segments` -- a method the checker
  has refused since runtime types gained member checks (2026-09-15). It needs a SQLite
  built with stored procedures (the sprocket fork); the vanilla SQLite beside the
  compiler has none, and there the call refuses by name and returns no rows. The fork's
  two C functions are declared as weak definitions the fork's own replace at link time,
  and the runtime asks which ones the linker kept. Only the vanilla refusal is tested in
  this repo (`test/sqlite_query_segments_test.zbr`); the positive path is witnessed by
  zebra-sprocket's checks. Needs Zig 0.17 (under 0.16 the fallback is always bound, so
  it refuses even against the fork). Not on the V backend.

- **The V runtime no longer declares `C.snprintf`.** `zebra_rt.v` carried
  `fn C.snprintf(buf &char, n usize, ...)` for the old formatted-write path; the exact
  formatter (2026-10-26) left it with no caller, and V master deprecates `usize`
  (vlang/v fca9fad34), so every program emitted with `--target v` carried one warning
  per file there, with no grace period before it becomes an error. Deleted; the emit's
  output is the same under V 0.5.2 and master, and `tools/v_check.sh` is green under
  both (20 rows each). Found by the brief-4 corpus run (14 of 14 programs identical on
  master; the engine repo's `docs/v_cloud_briefs/`).

- **`_zbr_free_at_sweep(c)` / `_zbr_sweep()`** (runtime functions, not language surface;
  QUICKSTART §28): queue a List, HashMap or Set replaced in a rebuild-and-reassign `release`
  path, and free the queue at a frame boundary the host chooses. Shallow, deduplicated,
  refused inside `allocate`, counted by `--census` (`sweepPending`, `sweepFreed`, `sweeps`,
  `sweepDuplicates` in the JSON totals). A missed alias is a use-after-free -- see QUICKSTART.
  Joint design with the GameEngine session (its F64 server soak: 69 such sites, none freed).
  On `--target v` the calls map to no-ops (V's runtime is collected).
- **BUG-681 (V backend):** a walk over a module list or a field switched to the new list when
  the loop body reassigned it; the for header is now bound once, as on Zig.
- **BUG-682 (runtime):** `ws.close()` from one thread while another was in `ws.recv()` on
  the same connection closed the socket under the read: on Windows an "unexpected NTSTATUS"
  trace, or a panic / silent exit 3 from std's `unreachable` on the cancelled read. The
  handle is now closed only when no read can touch it; the reader returns nil once the peer
  answers the close. Reported by the GameEngine session (F65).
- **BUG-680 (DateTime):** `DateTime` is a type a program can name -- a class field, a
  parameter, a return type, a List element, an optional -- and its fields and methods
  dispatch on all of them. A member it does not have (`dt.epochMs`) is refused at `-c`,
  naming the real ones, instead of failing inside zig. Before, any `DateTime` annotation was
  refused as an unknown type.
- **BUG-680 (the other runtime objects):** CsvTable, CsvWriter, HttpResponse, CalendarView,
  ThreadPool and DynLib refuse a member they do not have at `-c`, naming the real ones.
  `t.rows` on a CsvTable used to compile and return the runtime's internal slices.
  docs/SURFACE.md now lists all of these members.
- **BUG-684 (runtime, hardening):** after the WebSocket close handshake begins, or after a
  read shows the peer gone, `send` (and the automatic pong) write nothing, as RFC 6455
  requires, and a failed write now counts as the peer gone, like a failed read. A
  broadcasting server no longer writes into departing clients' sockets.
- **BUG-685:** an `Http.serve` handler of the wrong shape -- two parameters, no return type,
  or a return type other than HttpResponse -- is refused at `-c`, naming the right form.
  It used to fail inside the runtime's Zig.
- **BUG-683:** `DateTime.fromEpoch(ms)` used as a receiver or argument
  (`DateTime.fromEpoch(0).year`, `dt.after(DateTime.fromEpoch(0))`) and `not dt.before(x)`
  passed `-c` and failed inside zig, and so did `HttpResponse.ok("x").status`. The emits
  are parenthesised now.

---

## Release 0.9.0-rc9 — 2026-11-05 (everything since rc8)

rc9 is built with **Zig 0.17.1** (rc8 was 0.17.0). It carries **semantics changes in
integer arithmetic**, decided 2026-10-30 and 2026-11-02:

- **integer overflow traps in every build, `--release` included** (BUG-667): `--release` is
  ReleaseFast, where Zig's overflow was undefined behaviour and printed a wrong number; a nil
  unwrap and `min % -1` trap there too (BUG-668, BUG-669). Wrapping and saturating
  arithmetic are explicit operators, with Zig's spelling: `+% -% *%` and `-%x`, `+| -| *|`
  and `<<|`, each with a compound form;
- **two integer types join the way `+` joins them**, for `+ - * / %`, `& | ^` and the
  wrapping and saturating operators: the result is the wider type, a signed type wide
  enough for both, or a refusal for `uint` beside a signed int (BUG-674). The result does
  not narrow on its own -- `b = b + n` with a byte `b` and an int `n` is refused, naming
  `.toByte()` (BUG-673) -- and a literal or constant expression beside a sized operand must
  fit it, by value (BUG-672, BUG-675);
- **literal suffixes**: decimal `300_i16`, `5_u8`, `7u` are new, and a suffix now types the
  VARIABLE it initialises, for hex and floats too -- `var b = 0xFF_u8` is a byte (it was
  emitted as an i64);
- the sized conversions `toInt8() .. toUint64()` are CHECKED: a value that does not fit
  stops the program (BUG-534).

Also user-visible: `@[...]` is removed (`x in [a, b]` is the allocation-free membership
test, BUG-565); a `catch` or `?` on a call that cannot fail is refused (BUG-546); regexes
take per-quantifier greedy/lazy with leftmost-first matching (BUG-014); computed module
variables and statics initialise on first use, so declaration order no longer matters
(BUG-664); a float printed with a precision rounds its exact binary value, ties to even;
`HashMap.clear()`; subdirectory modules and `zebra -c --strict` (BUG-449). New tooling:
`zebra --census` (where the memory goes, per source line, with the bytes each site still
keeps; `--census=host` for an embedding host's own window) and `--source-root`. The rest are
front-end refusals of programs that failed inside Zig, each naming the line and the fix --
run `zebra -c` over your code first.

### Tooling

- **The toolchain is Zig 0.17.1** (from 0.17.0). `.zig-version`, the CI and release
  downloads and their sha256 pins (read from ziglang.org's index twice, and agreeing) move
  together. No source change was needed: the FULL tier passed 49/49 in one invocation on a
  cold cache, with `output_sweep` reporting all 466 programs' output identical.
- **`zebra --census=host`: a census window the host opens** (BUG-677, joint with the
  GameEngine). The entry prologue no longer installs the census in such a build; the host
  calls `_zbr_cens_install()` at frame 0 or at its `--census-at` frame and the report counts
  from there. A second `_zbr_cens_install()` -- which is what the engine's `--census-at`
  did, so every "steady state" census it took was really a whole-run one -- now says so on
  stderr, once, naming the entry prologue. A `--census=host` build that never installs says
  so at its report and writes no zebra-census.json. `--census=VALUE` for any other value is
  refused: it was accepted and the build silently had no census at all. Pinned by census_check
  legs 5-7 and two cli_check legs.
- **`--census` reports what each site still KEEPS** (requested by the GameEngine). Every site
  gains the bytes and blocks still live at the report that it allocated or last resized -- a
  resize moves the whole block, so a List's buffer is kept where it last grew -- and the report
  adds a second ranking, top by bytes kept. It also prints frees and resizes of blocks the census
  never saw (expected when a host installs it mid-run, 0 otherwise), frees whose length disagrees
  with the allocation (always 0), and the size of its own tables. `zebra-census.json` is version
  2: per-site `keptCount` / `keptBytes`, totals `keptBytes`, `unseenFrees`, `unseenResizes`,
  `lengthMismatches`, `censusTableBytes`. A site's allocation count no longer includes in-place
  resizes (they add bytes only). Cost in a Debug build: ~3.4 us per allocation, up from ~1.4.
- **A panic inside the census no longer hangs the program** (BUG-676): the runtime's panic
  handler allocated through the program allocator, which under `--census` re-entered the
  census's lock.

### Language

- **Decimal literal suffixes, and every suffix now types its variable.** `300_i16`, `300i16`,
  `5_u8`, `7u`, `1_000_u32` are literals of the type they name (`_i` / `_u` alone are `int` /
  `uint`; widths 8, 16, 32, 64, 128); they lexed before and no parser rule accepted them.
  A suffix is now real for hex and float literals too: `var b = 0xFF_u8` is a byte and
  `var f = 1.5_f32` a `float32` -- they were typed `int` / `float` by the checker and emitted
  `var b: i64 = @as(u8, 0xFF)`, so the variable silently lost the type its literal had.
  A suffixed literal joins like a variable of its type instead of adapting (`b + 5_i8` is an
  `int16`), must fit its type (`300_u8`, `128_i8`, `-5_u8`, `99999999999999999999_i64` are
  refused at the literal; `-128_i8` is emitted `@as(i8, -128)` and fits), and a width with no
  type (`5_i7`, `5_uint8`, `1.5_f16`, `0xFF_7`) is refused by name -- `0xFF_7` used to emit
  `@as(i7, 0xFF)`. A constant expression over a suffixed literal must fit its type too
  (`200_u8 + 100_u8` was "overflow of integer type 'u8'" from inside Zig), and a digit
  separator must sit between two digits (`5_` and `1.5_` were Zig errors). Decimal `300_16`
  is still 30016 -- a separator -- while hex `0xFF_32` is a 32-bit 255. The V route refuses a
  suffixed literal by name. QUICKSTART §3.1b2; pinned by `test/boundary/int_suffix_*`.
  Measured over 3,179 files (this repo, zebra-ide, the GameEngine): no file changed verdict.
- **A constant expression beside a sized integer must fit it too** (BUG-675), and `%` over
  two constants has a type (BUG-678). `k + 100 * 3` and `k + 1_000` on a byte passed the
  front end and failed inside Zig ("type 'u8' cannot represent integer value '300'"); they
  are refused at the constant, naming its value and the range. The value is what counts:
  `k + (300 - 200)` is 100 and compiles. `n + 100 % 7` was refused as "cannot infer the type";
  it is an `int`. No file in this repo, zebra-ide or the GameEngine changed verdict.
- **A literal beside a sized integer must fit it, and `+ - * / %` do not narrow on their
  own** (BUG-672, BUG-673). `k + 300` on a byte, for `+ - * / %`, `& | ^` and their
  compound forms, was a Zig error about generated code (for `%`, at a line inside
  `zebra_rt.zig`); it is refused at the literal, naming the range. `b = b + n` with a byte
  `b` and an int `n` -- and the same value as a `var` initialiser, a `return` or an
  argument -- was `expected type 'u8', found 'i64'` from Zig, while `b += n` was already
  refused; all are refused now, naming `.toByte()` / `.toInt16()` / .... A comparison
  (`k < 300`) still compiles; Zig answers it correctly. A program that built only because
  Zig folded two never-mutated locals at compile time is now refused too.
- **`& | ^` on two different integer types join them as `+` does** (BUG-674). `b & n` with a
  byte and an int is an int (it was typed a byte, and `var c: byte = b & n` failed inside Zig
  with `expected type 'u8', found 'i64'`); `byte & int8` is an `int16`, both operands
  converted (Zig refused it outright); `uint ^ int` is refused, naming the conversion. A
  literal still adapts (`b & 0x0F` is a byte), as does `& | ^` over constants. A constant
  shift does not: `b & (1 << 3)` is an int, so storing it into a byte now asks for
  `.toByte()` where it used to fail inside Zig. No file in this repo, zebra-ide or the
  GameEngine changed verdict.
- **Wrapping and saturating arithmetic, with Zig's operators and spelling.** `a +% b`,
  `a -% b`, `a *% b` and `-%a` wrap around the operand type; `a +| b`, `a -| b`, `a *| b`
  and `a <<| n` clamp at its bounds; each has a compound form (`+%=` ... `<<|=`). Plain
  `+ - *` still trap on overflow. Integers only. Two operand types join exactly as for `+`
  (`byte +% int` is an `int`, and wraps at 64 bits; `uint64` beside a signed int is
  refused), and the result does not narrow on its own (`b +%= n` on a byte is refused like
  `b += n`). A literal must fit the other operand (`b +| 300` on a byte is refused -- BUG-672's half for
  these operators). There is no saturating negation; `-|x` is refused, naming `0 -| x`. Two
  constants compute as an `int`. SIMD integer vectors take the `+ - *` forms lane-wise. On
  the V backend wrapping is mapped for `int` and `byte`, saturating for `int`; the rest is
  refused by name. QUICKSTART §3; pinned by `test/boundary/wrap_sat_probe`.

- **Integer overflow traps in every build (BUG-667), and so does a nil unwrap (BUG-668).**
  A `--release` build used to treat both as undefined behaviour: `x + 1` past the maximum
  printed the maximum, `s!` on nil read garbage, exit 0. Every function the compiler emits
  now opens with `@setRuntimeSafety(true)`, so Zig's own checks run in Zebra's code under a
  ReleaseFast build -- `zebra --release` or a host building the emitted Zig -- and nowhere
  else. The V backend routes `int` arithmetic through checked helpers (V's operators wrap).
  **A program that relied on a release build wrapping silently now stops with
  `integer overflow`.** Explicit wrapping operations are planned.

- **`minimum % -1` traps instead of killing the program silently (BUG-669).** It is the one
  remainder Zig's safety does not check, and x86 faults on it with no message, in Debug too.

- **A struct's method can be used as a value (BUG-596).** `var f = p.move` binds the struct
  VARIABLE `p` by reference: calls through `f` change `p`, a write to `p` is seen by `f`, and
  `f` may be returned or stored (the variable is kept alive for it). The receiver must be a
  `var` local; a parameter, loop variable, `this`, field or temporary is refused by name.
  A class's method has bound to its object since 2026-10-16.

- **`@[...]` is removed (BUG-565).** It worked only right after `in` -- QUICKSTART's own
  `var nums = @[3, 1, 4, 1, 5]` never compiled -- and was a second spelling of the list
  literal. Write `[...]`: `x in [a, b]` with primitive elements is now the same inline,
  allocation-free test `@[...]` gave, and `[a, b]` anywhere else is a List. `@[` is refused
  naming the replacement.

- **A float formatted to a precision rounds its exact binary value, ties to even.**
  `${x:.2f}`, `${x:.2}` and `${x:.2e}` now print Python's digits (and glibc's and the UCRT's):
  `${2.675:.2f}` is `2.67` (the float holds 2.67499999...), `${0.125:.2f}` is `0.12`,
  `${2.5:.0f}` is `2`. They printed `2.68`, `0.13` and `3` before: Zig's `{d:.2}` rounds the
  shortest decimal half away from zero, i.e. a number already rounded once. Checked against
  Python's `format()` over 300 values x 10 specs, all equal; the previous compiler differed on
  106 of the 300. **A behaviour change**: output that formats a near-tie or an exact half with
  a precision prints different digits. Width, fill and alignment are unchanged. (Opus + Fable,
  2026-10-26, under Sean's standing rule for joint agreements.)

- **`HashMap.clear()`** empties a map in place and keeps its capacity, as `List.clear()` and
  `Set.clear()` do -- reuse one map per frame or per line instead of building a fresh one.
  (`List.clear()` already kept its capacity; QUICKSTART now says so.)
- **Checked sized-integer conversions (BUG-534):** `toInt8`, `toInt16`, `toInt32`, `toInt64`,
  `toUint`, `toUint8`, `toUint16`, `toUint32`, `toUint64` on any integer, named for the target
  type -- `strlen(p, text.len.toUint64())`. A value that does not fit stops the program
  ("integer conversion out of range: 300 does not fit in byte"), in `--release` as in Debug.
  A sized integer (`uint64`, `int32`...) also takes `toInt`, `toFloat` and `toString`.

### Fixes

- **A class's own `cue init` is no longer replaced by a mixin's** (BUG-679). A class that
  `adds` a mixin declaring `cue init()` had its constructor call refused as "too many
  arguments ... expected at most 0" -- a regression since BUG-659 made constructors take the
  call arity rule; rc8 compiled such programs. Found by validating the book before tagging.

- **A refused compile leaves no `.zig` in `--output-dir` (BUG-671).** A program refused
  after emission (a throws call without `?`, a type that could not be inferred) or by a
  parse error in a later dependency left every module it had written in the directory,
  so a caller that looked for the `.zig` built a rejected program. The files are removed
  and named on stderr; a zig failure still keeps its `.zig` as evidence (BUG-324).

- **A method call or field read on an optional value is refused (BUG-670).**
  `m.get(k).count()` on a `HashMap(K, List(T))`, `f.get()` or `f.n` on a `Foo?`, and
  `m.get("a").toString()` on an `int?` passed `-c` and failed inside zig; only `str?` was
  refused (BUG-557). Refused at the receiver now, naming `if x != nil`, `x!` and `if x as v`.

- **One statement per line, and commas between call arguments (BUG-643, BUG-644).**
  `var x = 5 6` was `var x = 5` followed by a statement `6`, and `add(5 6)` was `add(5, 6)`;
  both are refused now, naming the missing operator or comma. A branch's `else` takes a statement
  on the same line, as an `on` arm does (`else  pass`); it needed a comma before.

- **`x ?? y` is refused, naming `orelse` (BUG-642).** It passed `-c` and failed inside zig.

- **`var x = lib.f()` is typed (BUG-641).** A qualified call to a used module's function was
  untyped, so `.len` / `.add()` on its result were refused; `lib.f()` now types like the
  exposed `f()`.

- **Computed module variables and `static var`s initialise on first use (BUG-664)**: a
  module var or static whose initialiser read one set LATER in start-up read uninitialised
  memory and usually segfaulted -- `var a: int = b.len + 1` before `b`, a module var
  reading a static (directly or through a function), a static reading a later class's
  static. Each is now initialised once, when first read, and before `main` in any case,
  so declaration order no longer matters. A read of a computed module var or static costs
  a load and a compare (~0.7 ns in `--release`) and can no longer be hoisted out of a loop.

- **An exhaustive `branch` with an `else` compiles in a program with an import cycle
  (BUG-666)**: closing the cycle registered already-compiled modules' unions twice, so the
  `else` was kept and zig refused it ("unreachable else prong").

- **An import cycle among `--module-path` dependencies is reported (BUG-295)**: as a
  warning, once, advising to report it upstream; it was invisible. A cycle reached through
  two `use` lines of the same module is reported once rather than twice.

- **An instance method that reads only static members compiles (BUG-665)**: zig refused
  it with "unused function parameter" (`self`).

- **A module in an import cycle initialises its computed variables on first use (BUG-295)**:
  a dependency's initialiser that read its importer's computed module variable
  (`var total: int = a.count + 1`) read uninitialised memory, because the dependency is
  initialised first. Each such variable is now set when first read, from any module, and
  a write made before its module's own initialisation survives it. Initialisers that need
  each other's values stop the program at start-up naming the chain
  (`error: module initialisation cycle: b.y -> a.x -> b.y`). The cycle warning remains and
  its text now states this rule. `--single-file` builds a program with an import cycle;
  it failed in zig with `use of undeclared identifier '_mod_<root>'`.

- **A statement-form `zig"…"` can assign an existing local (BUG-267)**: `zig"out = 42;"`,
  `out += …`, `out.f = …` or `&out` makes the local `var`; it was emitted `const` and zig
  refused the write. And an escape ending in a block (`zig"if (c) { … }"`) no longer gets
  a `;` appended after it (BUG-663).

- **Regex quantifiers are greedy or lazy each on their own (BUG-014), and matching is
  leftmost-first as in Python.** One `*?` used to make every quantifier lazy, so
  `<.*?>.*>` found `"<a>b>"` in `"<a>b>c>"`. **Behaviour change:** `|` prefers its left
  side instead of the longest alternative -- `a|ab` finds `"a"` in `"ab"` (`re.match`
  still accepts any way of matching the whole input). Also fixed (BUG-662): nested
  quantifiers like `(?:.*|a)+`, `(?:a|b)?`, `x{0,m}` and `x{0}` (both required a copy),
  `x{m,n}?` (the `?` was a literal), and `(a){2}` (reported two groups).

- **Subdirectory modules.** `use pkg.mod` is the file `pkg/mod.zbr` beside the importing
  file (or on `--module-path`), and brings in the module `mod`: `mod.f()`, `mod.T`,
  `use pkg.mod exposing f`. A module's own `use` resolves beside it. Two modules whose files
  share a name cannot both be in one program; the second `use` is refused, naming the first.
  (Until now a dotted `use` was refused, BUG-651.)

- **`HttpRequest(method, path, content: "", query: "")` (BUG-449).** A handler can be tested
  without a server; `HttpRequest.new(...)` is the same constructor, as for `HttpResponse`.

- **`zebra -c --strict`.** The editor's strict view from the command line: also reports an
  annotated local whose initialiser has no type the checker can infer, so the annotation is
  unchecked. Plain `-c` is unchanged and does none of that work.

- **`lib.count` reads and writes a used module's `var` (BUG-660)**; it failed inside zig.

- **Assigning to a module `const` is refused (BUG-661)** -- in its own module, through
  `exposing`, or as `lib.LIMIT`; each reached zig as "cannot assign to constant".

- **A constructor call with the wrong number of arguments is refused (BUG-659).** `Pt(1)`
  for `cue init(x: int, y: int)` compiled and ran with `y = 0`; `Pt(1, 2, 3)` failed inside
  zig. Both are refused at `-c`, as function calls already were.

- **`lib.Color.blue` works (BUG-658).** A used module's enum or union value, named through
  the module without exposing the type, failed inside zig.

- **A top-level `def main()` beside a class `static main` (BUG-657).** Both became an entry
  point and the build failed; the top-level one is the entry.

- **`lib.Pt(...)` fills defaults and honours named arguments (BUG-656).** Constructing a
  dependency's class through its module name passed the given arguments in written order:
  an omitted default failed inside zig, and `lib.Pt(y: 20, x: 1)` built x=20, y=1.

- **Positions after a multi-line `"""` string are right (BUG-655).** One whose text starts on
  its opening line did not count its newlines, so every later diagnostic, debugger marker and
  coverage line was early by that many lines.

- **The editor sees imported types and every error (BUG-653, BUG-654).** `zebra lsp` and
  `zebra diagnostics` knew no type from a `use`d module (two false errors per use, and real
  ones missed), dropped any error without a position (a file that did not compile showed as
  clean), and placed a broken dependency's error on the edited file's line numbers. An `is`
  with a non-type right-hand side (`x is nil`) now says where and what to write.

- **No false "TC gap" errors in the editor (BUG-252).** `x is T`, a field of an
  `if ... is U.v as n` capture (including `else if`), `reduce`, the Gui getters, `Base64.*`,
  `sys.exec_inherit` and an annotated `zig"..."` literal were reported by `zebra lsp` /
  `zebra diagnostics` as untyped. Unannotated locals initialised from them are typed too.

- **An enum, union or class value in a primitive slot is refused at `-c` (BUG-650).**
  `var c: int = Color.red`, `x = Color.red`, `f(Color.red)` for an `int` parameter, and
  `var f: bool = Pt(3)` passed the front end and failed inside zig. A type alias into its base
  type is unaffected.

- **A static method of an imported class named like a string method works (BUG-652).**
  `Util.trim(5)` or `mod.Util.isNumeric(5)`, with `Util` from another module, was compiled as
  the string method of the same name.

- **`use pkg.mod` is refused with the real reason (BUG-651).** Dotted module paths are not
  supported; the message said only that `pkg.mod.zbr` was missing.

- **A `static var` of a container type works (BUG-649).** `static var seen: List(int) = []`
  stopped compiling when containers became references, and one with no initializer (the
  form QUICKSTART documents) was left undefined. Both are built at program start now.

- **`var vals: List(int) = []` as a field or module var builds a `List(int)` (BUG-648).**
  It built a `List(str)` and failed inside zig.

- **An untyped local's `.len` is refused rather than guessed from another class's field
  name (BUG-017).** A local named like some class's List field, or like one of the
  compiler's own AST fields (`args`, `message`...), took the List spelling and failed
  inside zig; it gets the "cannot infer the type" refusal every other name gets.

- **StringBuilder: `sb.len` works, and `list.at(i).append(s)` on a StringBuilder element
  works (BUG-646, BUG-647).** Both passed `-c` and failed inside zig.

- **docs/SURFACE.md no longer lists `StringBuilder.add` (BUG-645).** It was never callable:
  the checker refuses it and suggests `append` (BUG-341). A listing correction, not a removal.

- **`x is Mod.Class` is refused at `-c` (BUG-640).** It passed the front end and failed
  inside zig; the message names `use Mod exposing Class` + `is Class`.

- **A union reached by module qualification works like an exposed one (BUG-237).**
  `on lib.Part.expr_ as e` bound the raw pointer of a `^T` payload, a fully covered qualified
  `branch` with an `else` was refused by zig, and `if x is lib.Part.expr_ as e` did not
  compile at all. All three now behave as they do with `use lib exposing Part`.

- **`use foo exposing bar` works on native deps (BUG-263).** For a C source with a header and
  for a hand-written `.zig` file, an exposed name was bound to nothing (C) or to a symbol the
  file does not have (Zig), and the call failed inside zig. Both now bind the dep's own name.

- **An unknown member of a builtin namespace is refused (BUG-638).** `Random.seeded(3)` or
  `Terminal.clearScreen()` passed `zebra -c` and failed inside zig, often reported as
  "unreachable code"; the front end now names the namespace and lists the members it has. A
  local, parameter, class or module of the same name is unaffected. `Math` stays open (unknown
  names pass through to `std.math`). `Base64` (encode/decode/encodeUrl/decodeUrl) now appears
  in docs/SURFACE.md -- it had been left out by the inventory's pattern, not by the language.

- **A list literal of runtime values compiles (BUG-637).** `[t1, t2]` of CSV tables, `sys.run`
  results, regexes, dates, timers, processes or memory stats passed `zebra -c` and failed in
  zig, because the element type was spelled wrong or guessed as `str`. Element 0's type now
  comes from genType's own table, or from zig when the checker cannot name it.

- **`sys.selfExe()` is a `str` (BUG-639).** `var e = sys.selfExe()` then `e.len()` failed in zig.

- **`sys.run` / `sys.spawn` / `sys.spawnPiped` / `sys.spawnPipedIn` check their arguments
  (BUG-636).** A command given as one string (`sys.run("git status")`), a list of non-strings
  or a missing argument passed `zebra -c` and then failed inside zig, in runtime code. Each is
  now refused at the call, naming the right shape: `sys.run(["git", "status"])`.

- **A WebSocket close frame is sent once (BUG-542).** When the peer closed, `recv()`
  answered its close frame and the handler's `ws.close()` sent a second one into the dropped
  socket; on Windows Zig's std printed an "unexpected NTSTATUS" trace for that write. The
  runtime now records that a close frame went out, or that a read found the peer gone.

- **A `zebra` run inside a clone of the Zebra repo uses its own runtime (BUG-543).** The
  runtime files read at codegen time were looked up in `./selfhost/` before the copy beside
  the binary, so the working directory decided which runtime a program was built against. They
  are found from the binary now: the checkout it was built in, then beside it, then the cwd.

- **Printing more than 64 KiB into a pipe works on Windows (BUG-635).** From Git Bash,
  `prog | grep` (or `zebra --emit-zig f.zbr | ...`) panicked "reached unreachable code" and
  delivered nothing once one write filled the pipe. The runtime now detects the overlapped
  pipe handle such a parent passes and lets the write wait for the reader.

- **A statement-body lambda on a continuation line may indent its body past that line
  (BUG-564), and a call inside a lambda body may span lines (BUG-634).** In
  `add(a,\n    applyTo2(def(x: int): int\n        return x * 3\n    ))` the body is one level
  past the `applyTo2(` line; it had to be one level past the statement, and anything deeper
  failed with "unexpected end of input" at a later line. Both indentations are accepted. A
  multi-line call or literal INSIDE a lambda body no longer ends its statement at the first
  newline. A closer on the body's own last line (`return y))`) is refused by name.

- **`in` on a list of collections compares contents (BUG-633).** `[1, 2] in [[1, 2], [3]]`
  was false (the elements were compared as pointers); it now agrees with `==`.

- **`--source-root DIR`: generated code no longer carries the build machine's paths
  (BUG-547).** Every source path written into the emitted `.zig` -- the `// Source:` header,
  the `// zbr:` markers, assert, contract and raise locations, the coverage record -- was
  spelled as the path was given, so a project emitted with absolute paths committed its
  author's disk layout and differed per machine. With `--source-root DIR` those paths are
  relative to DIR when the source lies under it, and the same source emitted from any
  directory is byte-identical. Explicit only: nothing is made relative to the cwd. Messages
  the compiler prints keep the path as given. A new flag; `docs/SURFACE.md` re-derived.

- **A function value with the wrong signature is refused (BUG-630).** A lambda assigned,
  passed, returned or bound into a `sig` or `def(P): R` slot with a different arity,
  parameter type or return type passed `zebra -c` and failed inside the runtime's
  `_ZbrFn.from`. It is now refused at the value, naming the difference. BUG-626's messages
  now spell `float` rather than the internal `flt`.

- **A list literal passed as an argument takes the parameter's element type (BUG-632).**
  `f([1, 2])` into a `List(float)` built a `List(int)` and failed inside zig; it now builds the
  parameter's list, as `var xs: List(float) = [1, 2]` always did -- for a function, a method
  and a call inside the class, primitive and optional elements.

- **A container with the wrong element type is refused (BUG-626).** A `List(int)` passed for
  a `List(str)`, a `List(int?)` bound to a `List(int)`, a `HashMap(str, int)` into a
  `HashMap(str, str)` -- as an argument, a typed `var`, an assignment, a field store or a
  `return` -- passed `zebra -c` and failed inside zig. It is now refused at the value, naming
  both types. Only element types the compiler knows for certain are compared; a literal takes
  the slot's type.

- **A method that throws by inference needs `?` at its calls (BUG-628).** A `raise` or `?`
  in a body makes a function throw without `throws` written. For a class or struct method,
  a call without `?` passed `zebra -c` and then failed inside zig ("expected type 'i64',
  found 'anyerror!i64'"). It is now refused at the call's line like a call to a declared
  `throws` method.

- **The `0` flag puts the zeros after the sign (BUG-631).** `${-5:04d}` printed `00-5` and
  `${-2.5:06.1f}` printed `00-2.5`; they print `-005` and `-002.5` now, as in Python and C,
  for ints and floats with or without a precision. An explicit fill (`${n:0>4}`) is unchanged.

- **A lambda variable can be reassigned without a type annotation (BUG-629).**
  `var h = def(x: int): int = x + k` then `h = def(x: int): int = x - k` failed inside zig;
  the variable is now a function value as if declared `var h: def(int): int`, also when
  another closure reads it. A lambda whose type cannot be named (no return type on an
  expression lambda, an untyped parameter, or a `def()` body that returns a value without
  declaring it) is refused at the reassignment, naming both fixes.
- **An `int` passed, assigned or returned into a sized integer slot is a compile error naming
  the conversion (BUG-534).** `f(n)` into a `uint64` parameter (an `extern`'s included), `var x:
  int32 = big`, `return u` from an `int` function: each failed inside zig ("expected type 'u64',
  found 'i64'"). Only a widening zig makes on its own (`int32` into `int`) still flows. **A
  variable that zig folded as a constant (`var n = 2` then `f(n)`) is refused too**; add the
  conversion. Arguments to `byte`, `int32`, `uint64`... parameters were not checked at all
  before, so BUG-431's `.toByte()` refusal now reaches call arguments as documented.
- **`u.toInt()` on a `uint64` traps in `--release` when the value does not fit.** It compiled
  to an unchecked cast there, which is undefined behaviour.
- **`allocate Arena()` frees its memory at block exit (BUG-617).** A scoped block was backed by
  the program's own arena, which frees nothing, so the documented way to bound a loop's memory
  freed nothing -- with `<<-` inside the block it used MORE memory than no block at all (a 100 MB
  file: 1009 MB peak against 678 MB). It is backed by an allocator that frees now: 265 MB.
- **A string stored into a field no longer costs a memory page (BUG-618).** Every `str` stored
  into a class field or a container is interned, and each new string was given its own page,
  kept forever: a label rewritten with changing text grew memory by ~4 KB per value (50,000
  values: 202 MB). Interned strings now live in the program's memory (5.2 MB for the same).
- **A `"` inside a raw string compiles (BUG-620).** `r'{"key": "value"}'` -- QUICKSTART's own
  example of the single-quoted raw form -- failed inside zig, as did every raw string holding a
  double quote.
- **`for i, x in` works over iterators (BUG-621).** Over `split`, `lines`, `chars`, `bytes` and
  `n.to(m)`, the indexed form failed inside zig or was refused for an untyped index. `i` is an
  int counting every element, as it is for a List (a `for ... if` guard does not renumber).
- **`f(g(x)?)?` inside a function-level `catch` compiles (BUG-622).** The outer call got two
  catch wrappers and failed inside zig.
- **A `^T` field passes and assigns as a value (BUG-623/624).** `Box(a.e)` and `take(a.e)` into a
  `^T` parameter failed inside zig, and so did `b.e = a.e` or `b.e = Node(7)` on a local `b`.
  Each now boxes a fresh copy: a later change to `a.e` does not show through `b`.
- **A `catch` or `?` on a call that cannot fail is a compile error naming the call (BUG-546).**
  A same-module function or method that does not throw, or a `File.*` call; it failed inside
  zig ("expected error union type").
- **A method chained on `Regex.compile(...)` / `StringBuilder()` in a `var` initializer or an
  assignment compiles (BUG-531).** It failed inside zig; `print` and `return` already worked.
- **`var fns: List(Step) = [def ..., def ...]` compiles and `fns[i](x)` is typed (BUG-563).**
  An unannotated list of lambdas is refused, naming the `sig` form.
- **`List(str?)()` no longer makes the function holding it "throw" (BUG-625)**, and an unknown
  method in a `^T` / `List(T)` / `T?`-typed var's initializer is refused like any other (BUG-627).

---

## Release 0.9.0-rc8 — 2026-10-22 (everything since rc7)

rc8 fixes a **broken download**: rc7's binaries were built for the CPU of the machine that
built them, and the Linux one died with "Illegal instruction" on its first run on some
machines. Release binaries are built for the baseline CPU now.

It carries **two semantics changes**, both closures, both decided 2026-10-21:

- a lambda **shares** the `var` locals it writes with its function, as in C#: QUICKSTART
  §19's `counter += 1` through a closure is seen outside, and closures over one variable see
  one variable (BUG-569). A parameter, loop counter or binding written after a closure reads
  it is refused, naming the fix;
- a closure **value is a reference**: pass a closure that keeps `capture` state to a
  function, store it in a field or copy it to another local, and every holder sees the same
  state (BUG-607). It used to be copied, so its count restarted.

And **enums order by declaration** -- `<` and a bare `.sort()` on an enum work, and
`@unordered` opts an enum out (BUG-609).

The rest are **front-end refusals of programs that failed inside Zig** (or, worse, ran): a
lambda's body is now checked like a method's (BUG-612); an undefined name is caught wherever
it appears (BUG-571) and a misspelled field at its use (BUG-594); two declarations of one name
(BUG-615), a lambda local or binding reusing a visible name (BUG-613), a struct built without
a field that has no default (BUG-591), a generic class without its type argument (BUG-599)
and `x -> .field` (BUG-558) are refused by name. Run `zebra -c` over your code first: each
refusal names the line and the fix. New, as a proof of concept: `zebra --target v`, a V
backend.

### Runtime

- **`sys.readLine()` and `sys.readBytes(n)` read stdin through the buffer (BUG-619, 2026-10-23).**
  They took one read per byte -- 10 MB of stdin cost 18.5 s, in `--release` too -- and every line
  was a list grown from 8 bytes. Now a line that fits in the 4 KB buffer is one exact-size
  allocation; behaviour is unchanged. A 10 MB `readLine` loop: 22 s -> 0.93 s. Gate: `stdin-read`.
- **`zebra --census`: where the memory goes (2026-10-23, memory_model.md §3 item 6).** Every
  allocation is counted under the source line that made it and the function that allocated
  (the first frame outside Zig's std, with the std function underneath as `via`); the report
  goes to stderr at exit and to `zebra-census.json` (`ZEBRA_CENSUS_OUT`). It splits what the
  arena holds into never-freed, freed-but-kept and slack, counts interned strings and scoped
  `allocate` blocks, and names what it cannot count (the runtime's page-allocator escape
  hatches). A `--library-mode` host gets its own allocator wrapped and may call
  `_zbr_cens_flush()` at any time. `sys.memStats()` gains `censusOn`, `allocations`,
  `allocBytes`, `liveBytes` -- `-1` when not measured. Off, nothing is emitted. Gate: `census`.
- **The WebSocket server's handshake is accepted by clients that check it (BUG-611, 2026-10-21).** `_WS_GUID` ended `85B24` where RFC 6455's ends `85B11`, so a browser or V's `net.websocket` refused a `Ws.serve` handshake; only the runtime's own `Ws.connect`, which does not check the accept value, ever connected. Found by the engine's V host joining a Zig-hosted game; `test/bug611_ws_accept_test.zbr` reads the handshake back over raw TCP against the RFC's sample key.

### Targets

- **The V target's panics go through `zbr_panic`, and a host may hear them first (2026-10-21).** Every panic the emitted program or its runtime raises (an assert, a raise nothing catches, a narrowed read of none, a map fetch of a missing key, a sqlite failure) calls `zbr_panic(msg)`; a program built with `-d zbr_panic_hook` defines `zbr_host_panic(msg string)` in module main and hears it before V's own panic (the engine's V host: its error overlay, `saves/last_panic.txt`, exit 3). Without the define the branch is not compiled and nothing changes.
- `zebra --target v --also=a.zbr,b.zbr root.zbr` emits extra modules into the one V file (what a host calls that the root does not use: the engine's physics step for its V host). Collected before the root, so the root's main stays the one emitted; a root's main with parameters is emitted as `script_main` for a host's own `fn main` to call (2026-10-21).
- **`zebra --target v` -- a V backend, a proof of concept (merged 2026-10-15).** It emits a
  Zebra program as one V file over an inlined runtime (`selfhost/zebra_rt.v`), and with
  `--gui-backend=libui_ng` appends the libui-ng section, CodeEditor included. `--gc` asks V
  for its collector; without it nothing is freed, as Zebra's arena. The Zig backend remains
  the default and the only one the gates cover; the V target has its own witnesses
  (`tools/v_gui_check.sh`, `tools/v_ide_check.sh`) and design note,
  `docs/design/v_backend_poc.md`.

### Language

- **A newline inside `[ ]` or `{ }` continues the statement, as one inside `( )` always has
  (BUG-561).** A nested list, a dict or set literal, or an `@[...]` array can now span lines;
  before, each was refused with "unexpected expression token". No program that compiled before
  changes meaning: a newline inside brackets was always an error.

### Fixes
- **Release binaries are built for the baseline CPU** -- they were built for whatever CPU the
  build runner had, so a released `zebra` could die with "Illegal instruction" on a machine
  without those instructions (rc7's Linux binary did, on a GitHub runner, 2026-10-22).

- **A List or map written only by subscript compiles (BUG-562).** `var s = [0, 0]` then
  `s[1] = 5` (or `s[i] += 1`, or `m[k] = v` on a map) was emitted as a Zig `var` and refused
  as "local variable is never mutated", because a container is a reference and the write goes
  through it. The same applied to an `if x as v` binding written by subscript. Such a local is
  now `const`; rebinding (`s = ...`) still makes it `var`.
- **A method chain on a `Math` result compiles (BUG-559).** `Math.floor(x).toInt()` failed
  inside zig ("no member named 'toInt' in 'f64'", or a comptime_float `var` with a literal
  operand): `Math.floor`, `sqrt`, `pow` and the rest had no inferred type, so the chain was
  hoisted into an untyped temporary and its method emitted verbatim. Math results are typed
  now, from what each member emits. And a chain on a struct method's result
  (`a.add(b).scale(2.0)`) no longer leaves `a` const when `add` needs a mutable receiver.
- **`.len` on an imported class's `str` field is a string length (BUG-560),** even when a
  class in the current module has a List field of the same name; it was lowered as the
  List's `.items.len` and refused by zig.
- **A `for` loop variable is typed by its own loop (BUG-566).** `for v in xs` over a List of
  numbers or strings was refused ("cannot infer the type of `v`") when another block of the
  same function declared a different local named `v`, before or after the loop. The loop
  variable now has the element type inside the loop, and the name means the block's local again
  after it.
- **Names like `int8x`, `uint16count` or `int128Digits` are identifiers (BUG-567).** A word
  that began with a sized type name followed by a digit was lexed as that type.
- **A compile error inside a module you `use` is reported at that module's `.zbr` line, in
  Zebra's words (BUG-568),** as one in the main file always was -- it reached you as a raw Zig
  error against a temporary `.zig` file. The missing-`return` message now spells a List
  return type `List(int)`, not Zig's `*array_list.Aligned(i64,null)`.
- **`mc?.bump()` on an optional struct updates `mc` (BUG-570).** A mutating method called
  through `?.` on an optional value struct ran on a copy, so its change was silently lost. And
  a mutating struct method called inside a tuple literal, under `!`, in an `except` or in a
  slice bound no longer leaves its receiver `const` (which zig refused).
- **`extend` works on every target QUICKSTART §42 documents (BUG-573),** not only `str`: an
  extension method on `int`, `float`, `List(T)` or a user class or struct was refused at its
  call site ("'int' has no method 'twice'"), and once accepted it did not compile. And an
  `extend` body is checked like any method (BUG-572) -- `zebra -c` and the editor said nothing
  about an unknown method in one, and the build failed later inside zig. §42's own example
  called `this.toUpper()`; the method is `upper()`.
- **Moving declarations into a module you `use` no longer breaks them** -- found by moving
  every declaration but `main` out of the test programs and comparing output. A class from a
  used module now converts to that module's interface in a `var`, a `^Iface` var, a
  `List.add`, a `return`, and as a generic interface (BUG-574; a call argument and a field
  already did), and `var s: lib.Show = d` is no longer refused "does not implement". A generic
  class from a used module works in an annotation, a return type or a parameter (BUG-575);
  `x is Dog` works with `Dog` from a used module (BUG-576); and an exposed type alias or
  refinement type compiles (BUG-577). `x?.bump()` on an optional struct from a used module
  updates `x` (BUG-570's follow-up). Still open: an exposed namespace (BUG-579), `v is Iface`
  on an interface value (BUG-580), and a closure returned by a used module's factory (BUG-581).
- **...and the rest of that sweep's findings (2026-10-15).** From a used module: an exposed
  namespace (BUG-579); `v is Show` on an interface value, counting this module's classes too
  (BUG-580); a closure from a factory, called repeatedly (BUG-581); a value assigned or passed
  into a `^T` / `^T?` field, also when the module is used without `exposing` (`lib.Holder(
  lib.Pair(1, 2))`) (BUG-584); `[]` passed to a generic function (BUG-585); a mutating struct
  method named like a builtin reader such as `count` (BUG-586); a class named `error` or `try`,
  and a union variant named like a class (BUG-587); and `Json.parse(Point, s)` /
  `Json.parse(lib.Point, s)` (BUG-588). Each failed inside zig before. Still open: an `is
  Iface` test inside the interface's own module misses classes from modules that import it
  (BUG-590).
- **A struct from a used module can be built with fields left out (BUG-519)** -- `R(k: 3)`
  was refused inside zig "expected 3 argument(s), found 1"; its defaults now apply, computed
  by the module that declares them. With it, the move-to-module sweep is clean.
- **Leaving out a struct field that has no default is refused (BUG-591),** naming the field,
  as is a named argument that names no field. Such a field (in a struct with no `cue init`)
  used to be left undefined, so the program read whatever was in memory. A container field
  is still fine to leave out: it starts empty.
- **A block is a scope in the front end too (BUG-589),** as it already was in the program: a
  local declared inside an `if` (or a loop variable, an `as` binding, a catch binding) read
  after its block is reported by `zebra -c` as an undefined name, instead of failing later
  inside zig. And an undefined name inside a numeric `for`, an `allocate` or `in` block, a
  `require` / `ensure`, a `<<-` or a `for ... if` filter is reported too (BUG-593); they were
  never checked.
- **A class's method can be used as a value (BUG-596)** -- `var g = c.add`, `apply(c.add, 5)`,
  `xs.map(c.big)`, a `List` of sigs -- bound to its object, so calls through it share the
  object's state (QUICKSTART §19.5). It failed inside zig. `map` / `filter` / `reduce` / `any`
  / `all` / `find` take any callable now, not only a bare function. A STRUCT's method as a
  value is refused for now, naming why (it waits on BUG-569's capture design).
- **`x -> f` pipes into a function or method named bare (BUG-600)** -- `x -> f` is `f(x)`,
  `x -> c.scale` is `c.scale(x)`, as QUICKSTART's `a + b -> f` example always said. It was
  refused with an internal message and no position; any other right side of `->` is now
  refused at its own position, naming the three accepted forms.
- **A generic class built without its type argument is refused by name (BUG-599)** --
  `Box(41)` for `class Box(T)`, here, through `exposing`, or as `lib.Box(41)`. It failed
  inside zig. The qualified form the refusal suggests, `lib.Box(int)(7)`, compiles now; it
  never had. And `List(Box(int))()` builds a List of a generic class (BUG-601); it emitted a
  bare `Box` zig could not find.
- **A field default may use an operator (BUG-592).** `var bump: int = base() + 2`, `B + 1`,
  even `2 + 3` were refused ("cannot infer the type of ..., an operand of `+`"); they compile
  now, in a struct and in a class. And an undefined name in a field default is reported by
  `zebra -c` (BUG-602) -- it failed inside zig, pointing into the generated file.
- **A `.sortBy` key orders as `<` does (BUG-616)** -- an enum key (by declaration), a class
  key with `cue compare` and a `[]u8` string key failed inside zig; a key with no order (an
  `@unordered` enum, a class without `cue compare`, an interface) is refused by name.
- **Two declarations of one name are refused (BUG-615)** -- two methods, two fields, a field
  and a method, or two top-level functions / types / module vars sharing a name failed inside
  zig. A function and a type may still share a name.
- **A call inside an `assert`, `raise`, `<<-`, destructuring, `require` or `ensure` is checked
  (BUG-614)** -- a wrong argument count there passed `zebra -c` and failed at run time.
- **A lambda's local cannot reuse a name the enclosing function has in scope (BUG-613)** --
  it failed inside zig; it is refused by name, as a block-level reuse already was. This
  covers `var` / `for` variables and the `if x as y`, `branch ... as r` and `catch |e|`
  bindings; a `catch |e|` binding that reuses an enclosing name is refused in any function.
- **A lambda's body is checked (BUG-612)** -- an unknown method, a wrong argument count or a
  type error inside a lambda passed `zebra -c` and failed inside zig.
- **A lambda in a class method reads and changes `this` (BUG-569)** -- `.count += 1` in a
  closure changes the object; in a struct method it is refused, naming the local that works.
- **`@unordered enum`** -- its values have no order: `<` and a bare `.sort()` on it are
  refused, `==` and a comparator still work.
- **String comparisons work whatever the operands' spelling (BUG-610)** -- a literal on the
  left of `<`, or a `toString()` result, failed inside zig.
- **Enums order by declaration (BUG-609)** -- `<` and a bare `.sort()` on an enum work (a
  backed enum too: its declared position decides, not its value); on an interface they are
  refused, naming a comparator. Both failed inside zig.
- **A closure value is a reference (BUG-607)** -- pass a closure that keeps `capture` state to
  a function, store it in a field or assign it to another local, and every holder calls the
  same closure: its count carries on (`1 2 3 4 5`, not `1 2 3 3 3`). Each run of a lambda or a
  factory still makes a new closure. `var b2 = b; b2()` on such a closure failed inside zig.
- **A lambda shares the `var` locals it writes with its function (BUG-569, step 4)** --
  QUICKSTART §19's `counter += 1` through a closure is seen outside, a write outside is seen
  by the closure, and closures over one variable see one variable (C#'s model). A shared
  variable lives in a heap cell. A parameter, loop counter or binding written after a closure
  reads it is still refused, naming the fix (copy it into a `var`).
- **A lambda reads the enclosing function's locals, parameters and loop variables (BUG-569,
  read half)** -- each is copied into the closure when it is made. Only compile-time constants
  worked before; every runtime value failed inside zig. Writing a captured variable is refused
  by name until shared capture lands, and QUICKSTART §19's example changed accordingly.
- **A `capture` closure works as a `sort` / `sortBy` comparator (BUG-606)**, and assigning
  the variable of a `for ... in` loop is refused by name (BUG-608) -- both failed inside zig.
- **A generator can yield over `s.split(sep)` and `s.lines()` (BUG-554)** -- it failed
  inside zig.
- **Five more programs that failed inside zig are refused by `zebra -c`, naming the fix
  (BUG-551, 552, 555, 557)**: `<` or a bare `.sort()` on a type without `cue compare`, `==` on a struct without
  `cue equals` / `@derive(Eq)`, `for` over a type whose `next` is a `def`, `v[0]` on a class or
  struct, and a str method called on a `str?`. And `P(x: 1) == p` compiles (BUG-553).
- **`x -> .field` is refused (BUG-558)**, as the reference always said: a pipeline's right
  side is a call. Write `x.field`, or call a method (`x -> .lower()`).
- **`s.split(sep).len()` compiles (BUG-605)**; the call form failed inside zig while `.len`
  worked.
- **`use M exposing f` means M's `f`, whatever else the program loads (BUG-604).** A
  same-named function in a module loaded only transitively took its place (a false "too many
  arguments"), and a qualified `M.f(...)` could lose its arguments in the emitted code.
- **A name may be declared again, with another type, in a sibling block (BUG-583).** A
  destructure there was refused against the earlier type, and an `is ... as x` capture or a
  re-declared List printed with the earlier type's format.
- **`for i, x in` works over any list (BUG-582)** -- a literal, a field, a call's result.
  Only a named local list worked; the rest failed inside zig.
- **`x is SomeInterface` gives the same answer from every module (BUG-590).** Asked inside
  the interface's own module, it answered `false` for a class declared in a module that uses
  it. An interface value now carries its class's interfaces in its vtable.
- **A struct field default may allocate (BUG-603).** `var s: str = "a" + NAME` or an
  interpolation in a struct failed inside zig ("unable to resolve comptime value"), even when
  every construction gave the field; it is built when the struct is.
- **A generic class can `add` a mixin (BUG-598).** `class Box(T) adds Tagged` was accepted
  and the mixin's methods and state were never emitted, so calling one failed inside zig.
- **A mixin can keep state (BUG-595).** A `var` in a mixin is a field of every class that
  `adds` it, private to the mixin: its methods use it, and the class reaches it through
  them; naming it from outside is refused, saying so. It used to be dropped, and every read
  of it failed inside zig. A mixin's methods are now type-checked too (BUG-597) -- they never
  were, so a mistake in one surfaced inside zig once per class using it.
- **A misspelled field is reported by the front end (BUG-594):** reading or assigning a member
  a class or struct does not have -- `c.nothere`, `c.alsonot = 3` -- is refused by `zebra -c`
  (and so by the editor) naming the type's fields, instead of failing later inside zig.
- **A diagnostic inside a function body is reported once (BUG-578),** not twice.
- **An undefined name is reported by the front end wherever it appears (BUG-571)** -- inside a
  list, dict, set, tuple or `@[...]` literal, an `orelse` or `catch`, a chained comparison, a
  pipeline or a lambda body it was missed by `zebra -c` (and so by the editor) and surfaced only
  as a zig error at build time.

## Release 0.9.0-rc7 — 2026-10-11 (everything since rc6)

rc7 is the first release built on **Zig 0.17** (the tag suffix is `_zig0.17`), and it carries
**one semantics change**: containers are references. `List`, `HashMap`, `Set`,
`StringBuilder` and `CsvWriter` are shared on assignment, as in Python; `var b = a` names the
same container and `a.copy()` makes a new one (BUG-501). The other **breaking changes** each
turn a silent wrong answer or a failure inside Zig into a refusal at your line:

- an expression the compiler could only GUESS the type of is refused, naming what to annotate
  (§28a; `--allow-inference-guess` is the one-release hatch);
- `re.groups(s)` returns `List(str?)`, one entry per capture group, `nil` for a group that
  took no part in the match (BUG-530) -- unwrap an element before using it as a `str`;
- `cue compare` needs `cue equals`, and the parameter of `cue equals` / `cue compare` must be
  the declaring type (BUG-550);
- arithmetic or ordering on an optional value, and a named argument that matches no parameter
  (BUG-540), are refused;
- `--gui-backend=tui` is refused: its zigzag dependency does not support Zig 0.17 yet. Use
  `--gui-backend=libui_ng`.

**One deprecation:** `using`'s entry and exit hooks are cues now, `cue begin()` / `cue end()`.
A class whose `begin` / `end` are `def`s still works this release, with a warning at each
`using`, and will be refused in a later one.

Everything else is a program that failed inside Zig now working, or refused at its line; the
entries follow.

- **`Json.parse` no longer leaks a page per node (BUG-556).** It built the tree with the page
  allocator and never freed it -- 13 MB of JSON committed 13 GB. The tree now lives in the
  program arena (or the enclosing `allocate` block), like every other value.
- **`re.groups(s)` returns `List(str?)` -- one entry per capture group (BUG-530).** It stopped
  at the first group that took no part in the match, so `(a)(x)?(b)` on "ab" gave `["a"]` and
  `(cat)|(dog)` on "dog" gave `[]`. A non-participating group is now `nil` (an empty match is
  `""`). Code that used an element directly as a `str` unwraps it first (`if g as v`).
- **`cue begin` / `cue end` drive `using` (2026-10-11).** A method the compiler calls is a cue,
  so `using`'s entry and exit hooks are now declared `cue begin()` / `cue end()`. A `def` pair
  still works, with a deprecation warning at each `using`; it will be refused later. A
  `def begin()` that no `using` reaches is an ordinary method.
- **`cue compare` needs `cue equals` (2026-10-11),** as `cue hash` already did -- otherwise
  ordering and equality could disagree (`a <= b` and `a >= b` both true, `a == b` false).
- **The parameter of `cue equals` / `cue compare` must be the declaring type (BUG-550).**
  `cue equals(other: int)` was accepted and `==` failed inside zig.
- **Warnings raised while checking a function body are reported** -- the statement walk's
  warnings were dropped (only its errors were carried back); the `using` deprecation was the
  first to need them.
- **Assigning to another module's interface-typed field works inside a method (BUG-527).**
  `h.listener = w`, where `h`'s class comes from another module and the current class has a
  field of the same name, failed inside zig; the assignment is typed by `h`'s own field now.
- **An unknown method inside `${...}` is refused like one outside it (BUG-549).**
  `"${s.trimm()}"` passed `zebra -c` and failed inside zig; it is now refused at the method
  name, for every receiver whose methods are checked by name (str, List, Timer and the rest).
- **A module-level `const` list, set or dict works (BUG-548).** `const TIERS = [0.25, 0.5]`
  failed inside zig ("unable to resolve comptime value"); it is now initialised at start-up
  like a `var`. A const that does not allocate stays a compile-time constant.
- **A module sees the classes it can name, not every class compiled before it (BUG-502).**
  Each module is generated with its own classes and those of the modules it `use`s
  directly. Before, what a bare name meant depended on compile ORDER: a module that never
  imported a class `Widget` but defined a function `Widget` had its own call emitted as
  that class's constructor once the other module happened to compile first. No existing
  program in the corpus or the GameEngine changes.
- **`List.pop()` works (BUG-545):** it returns the last element and THROWS on an empty
  list, so it is written `xs.pop()?` or caught (`xs.pop() catch -1`). It was listed and
  could not be used: the call reached Zig's optional-returning `pop`.
- **`CsvWriter` is a reference (BUG-541),** as `StringBuilder` is: `var b = a` names the same
  writer, and a function can write to a `CsvWriter` it is given. Before, a copy's writes were
  lost and a parameter could not be written.
- **Failures say where (GameEngine request).** `assert c, "msg"`, `require`, `ensure` and
  `invariant` failures read `<kind> failed at <file>:<line>: ...`, and an error that ends
  `main` reads `Error at <file>:<line>: <message>` -- one ` at <file>:<line>:` spelling a
  tool can parse. A caught error's `e.message` is unchanged.
- **Refused in Zebra's words instead of failing inside zig:** a `chars()` element compared
  with a string literal, naming `c'0'` (BUG-517); an unused postfix `catch |e|` capture
  (BUG-526); an untyped instance field, naming the type (BUG-528); an unknown string escape
  such as `\w`, naming `r"..."` (BUG-533). The `extern` `int` refusal now points at the
  extern, not the next declaration (BUG-535).
- **Fixed:** `e.message` in a postfix `catch |e|` (BUG-526); `s.len()` on a `str` (BUG-544).
- **Emitted code no longer spells the pre-reference container shims (BUG-501 cleanup).**
  `_ZbrRefOf`, `_zbr_ref(&x)`, `_zbr_cderef`, `_zbr_unboxed` and a container's `_ZbrBoxOf` /
  `_zbr_boxed` were identities once containers became references (2026-10-06); codegen now
  writes the plain form. No program's behaviour changes -- 466 programs print exactly what
  they did -- but checked-in generated `.zig` (a host that regenerates, like the GameEngine)
  will see those spellings disappear, and a StringBuilder local that is only read is now
  `const`. `_zbr_boxed` remains for a `^T` struct slot. The runtime still defines the old
  helpers until the N-1 reference compiler stops depending on them (BUG-543).
- **Named arguments are checked (BUG-540).** A name that matches none of the callee's
  parameters -- for a class, its `cue init`'s, not its fields -- and a parameter without a
  default that a call by name leaves unfilled are compile errors. Both were silent: the
  argument was dropped / the parameter read as zero.
- **`re.test(s)` works (BUG-532):** true when the pattern matches anywhere in `s` (an empty
  match counts); `re.match(s)` still needs all of it. It was in the surface and could not
  be written (`test` is a keyword) or compiled.
- **Fixed:** a leading `.field = x` on the line after an assigned closure's body (BUG-538);
  a struct-method call on an assignment's right-hand side whose receiver was emitted
  `const` (BUG-537); `.len` straight off `sb.toString()` / `sb.build()` (BUG-520).
- **Every entry point initialises every module it imports (BUG-536, BUG-539).** A program
  whose entry is a class `static def main`, every `zebra test` run, and every program using
  a `--module-path` module whose .zig a host supplies, left those dependencies'
  module-level containers uninitialised -- a crash on first use (a segfault since containers
  became references; `reached unreachable code` before). Only a free `def main` did this
  right (BUG-221). Hosts that embed a `--library-mode` program without calling its `main()`
  still call each module's `_initModuleVars()` themselves. A host build that maps modules
  by name must now map every `--module-path` module the program reaches, not only the
  ones the root names.
- **`StringBuilder` is a reference too, since the same change (BUG-501; noted 2026-10-06).**
  It is spelled through the same runtime name as `List(u8)`, so the switch below reached it:
  `var b = a`, passing it to a function, or storing it in a struct now shares the builder,
  where before an `append` through the copy was lost. The entry below lists only the three
  collections; this was found afterwards, by running the old and new compilers on one program.
- **SEMANTICS CHANGE: containers are references (BUG-501).** `List`, `HashMap` and `Set` now
  behave like classes: `var b = a` shares the container, a returned field is the field,
  storing a list in another container stores that list, and a struct holding a container
  shares it when copied. Before, assignment copied the header but shared the element
  buffer -- a half-copy whose changes leaked one way and not the other. Use `a.copy()` for
  an independent container. Embedding hosts free a Zebra-returned container with
  `_zbr_free`, not `.deinit`. Measured on the corpus before landing: 2 of 466 programs
  changed output -- one runtime bug the switch exposed (fixed first) and one allocation
  count (+1 allocation, 24 bytes, per container).

- **`copy()` on List, HashMap and Set** -- a shallow copy: a new container with the same elements; a nested container is shared (`<<-` remains the deep copy). Once containers become references (BUG-501), `var b = a` shares and `a.copy()` is how to get an independent one.

- **Embedding: `_zbr_free(c)`** frees a List or map that Zebra returned to a host's Zig code, in the runtime's allocator. Hosts should use it instead of `.deinit`, which will leak a 24-byte header per container once containers become references (BUG-501).

- **Fixed: a quote right after an interpolation was silently dropped** -- `"${name}'s"` printed `names` (BUG-529). Single-quoted interpolated strings containing `"` now compile.

- **QUICKSTART corrected:** `re.groups(s)` returns only the groups (the whole match is not element 0), and the FFI limits now teach `^byte` for C strings, not `uint`.

- **Fixed: a branch binding or `catch` capture named like a Zig keyword** (`pub`, `fn`, `switch`, `error`, ... -- 26 words Zig reserves and Zebra does not) no longer fails inside zig (BUG-525).

- **Fixed: on Apple silicon, compiling or running a program took over a minute** (BUG-524): the compiler tried Zig's self-hosted backend, which macOS killed after ~60 s, before falling back to LLVM (4-6 s). The self-hosted backend is now used on x86_64 only, and a debug `zig build` of the compiler works on a Mac.

- **Fixed: under Zig 0.17, programs using `sys.spawn` (and the compiler itself) did not compile on Linux without libc** (BUG-523): `std.os.linux.waitpid` changed its status parameter to `*i32`. Never released.

- **The toolchain is Zig 0.17.0** (step 2 of the move, `docs/design/zig017_migration.md`). `.zig-version` pins it and the repo's tools refuse to run on any other zig (`tools/zig_toolchain.sh`); CI and release builds download 0.17.0, and release tags are `_zig0.17`. The source still builds with 0.16 until step 3.

- **`--gui-backend=tui` is refused, naming the reason**: the terminal backend is built on zigzag, which does not support Zig 0.17 yet. Use `--gui-backend=libui_ng`. It returns when zigzag does.

- **`ZEBRA_GUI_STUB_FRAMES=N`** runs a GUI program's MVU loop for N frames on the stub (test) backend, headless, printing `[gui] frame N` per frame; anything but a positive integer is refused.

- **The compiler and every program it emits build with Zig 0.16 AND 0.17** (step 1 of the move to 0.17, `docs/design/zig017_migration.md`). The toolchain stays 0.16 for now. Visible changes: a `use foo` with `foo.h` now gets `_zbr_c_foo.zig` (the header translated with `zig translate-c`) beside the emitted file instead of an `@cImport`, and `--target node-addon` likewise writes `_zbr_c_napi.zig`. The libui_ng backend pins zig-libui-ng `aede6599`, which builds under both.

- **A container field you never assign starts EMPTY (BUG-501 1c)** -- `var xs: List(int)` with no initialiser held undefined memory, and reading it panicked far from the cause ("integer does not fit in destination type"). Every constructor now builds it.

- **A struct field with a HashMap or Set initialiser works when the construction omits it (BUG-518)** -- it was accepted and then refused inside zig ("unable to resolve comptime value").

- **Each run builds in its own temp directory (BUG-513)** -- concurrent compiles shared `<TEMP>/<stem>.zig` and `zebra_rt.zig` and could rewrite each other mid-build. The directory is removed after a clean run or a front-end error; when the build or the program fails, or with `--keep-temp`, it is kept and its path printed.

- **`Dir.tryDeleteAll(path): bool`** -- a recursive delete that never fails: true iff the
  directory is gone afterwards (already-gone counts), so a caller can wait and retry when a
  file inside is still held -- `File.tryDelete`'s sibling. `Dir.deleteAll` still panics.

- **An optional-operand refusal points at the nil-able operand (BUG-504)** -- it was
  reported at the column of the operator's LEFT operand.

- **A dependency found on `--module-path` that is not compiled is named in a note (BUG-516)**
  -- a standalone build met zig's `FileNotFound` about a file the compiler never wrote. Silent
  under `--library-mode`.

- **Assigning a class to another module's interface-typed field converts it (BUG-515)** --
  optional or not, as passing it to an interface parameter already did.

- **A lambda may ignore a parameter (BUG-514)** -- an unread one is discarded, as for a `def`;
  it failed inside zig as `unused function parameter`.

- **`==` / `!=` on two collections compare contents (BUG-506)** -- List, HashMap and Set;
  strings by content, nested collections recursively, class instances by identity. It was
  accepted and then refused inside zig.

- **`cue init` bodies are checked like method bodies (BUG-512)** -- they were not checked at
  all, in classes or structs. A constructor may now get a Zebra error naming a real problem.
- **A mutated `if x as v` binding on a `^T?` writes through** (BUG-507 follow-up); a read-only
  one is the value.

- **Optional types everywhere a type goes (BUG-509).** `sig H(x: str?): str?`, a lambda's
  `def(x: str?): str?`, a capture's `var t: str?`, and the inline `def(str?): int` fn type
  were refused with "expected identifier, got '?'"; a `def` parameter always took them.
- **`List(C).contains(x)` on a class element compares by identity (BUG-510)** -- it failed
  inside zig (any pointer was taken for a string).

- **`zebra lsp` answers every request a client sent before closing stdin (BUG-511).** Requests
  that arrived during a debounced diagnostics flush were dropped if stdin closed meanwhile.
- **Containers are spelled through one runtime name (BUG-501 Phase 0).** Emitted Zig names a
  List / HashMap / Set as `_ZbrList(T)` / `_ZbrMap(V)` / `_ZbrAutoMap(K, V)`; behaviour is
  unchanged (466 programs print identically). Gate: `container-spelling`.

- **Struct methods are checked like class methods (BUG-508).** Their bodies skipped every
  statement-level check -- an optional used as an operand, an unmarked throws call -- and
  failed inside zig instead. Code that compiled before may now get a Zebra error naming the
  real problem. Fixed with it: a method's parameters and locals no longer leak into the
  methods checked after it, where they shadowed a FIELD of the same name (wrong types or false
  errors in class methods too).
- **`if x as v` on a `^T?` binds the value (BUG-507)**, so `v` can be passed where a `T` is
  expected.
- **`--warn-container-copy`** (a measure for BUG-501, `tools/measure_container_copy.sh`):
  reports every site where a container is copied out of a variable or field -- the sites
  whose meaning changes when containers become references.

- **Inference or error (§28a, the flip).** A `+`, `.len` or List-shaped method call whose
  operand/receiver type cannot be inferred is now a compile error located at that
  expression and naming what to annotate; it used to GUESS (numeric `+`, a string-shaped
  `.len`, List routing by method name). Measured at 0 across the repo corpus, the
  compiler's own source, zebra-ide and the GameEngine (146 files, witnessed with a control
  per kind); the book's 7 sites are fragments naming code defined elsewhere.
  `--allow-inference-guess` is a one-release migration hatch (it warns, naming each site).
- **Early-exit narrowing now works for `var` locals (BUG-505, found by Fable).** The
  rebinding check scanned the whole block, so the `var` declaring a local counted as a
  rebinding and only parameters narrowed; it scans only the statements after the guard now.

- **Nil narrowing follows `and` chains and early exits (Sean, 2026-09-30).** In
  `if a != nil and b != nil`, every conjunct is non-nil in the then-branch. After
  `if a == nil` (or `a == nil or b == nil`) whose body always leaves -- `return`, `raise`,
  `break`, `continue` -- the guarded names are non-nil for the rest of the block. A name
  rebound anywhere later in the block (a nested loop, a branch arm, a catch clause) is not
  narrowed. The checker and codegen share one definition (`AstWalk.nameReassignedIn`).
- **Interfaces work across modules (BUG-490).** A class implementing an interface declared
  in another module converts to it at any call site (the interface builds its own vtable,
  `.from(obj)`), and the `implements` check resolves the interface through its module.
- **A stdlib-named class does not leak into modules that did not expose it (BUG-489).**
  A dependency's `class Random` is the bare name `Random` only where it is declared or
  exposed; elsewhere `Random` is the stdlib type for both field types and `Random.new`.
  `m.Random` still reaches the class.
- **`List(int?)()` constructs a list of optionals (BUG-503)** -- it emitted `(try int)`.

- **A `sig` is a fat pointer, and any callable converts into one (BUG-491, 492, 493;
  found porting the GameEngine).** A `sig` (and `def(P): R`) was a bare function pointer,
  so a capturing closure reached one only through a static pool of 64 trampolines per
  call site, and only when written inline at the call. Three consequences, all gone:
  - a closure returned from a factory could not be passed to a sig parameter (BUG-491);
  - the 65th connection at one call site panicked, per process, with no way to free a
    slot (BUG-492);
  - `a.b().connect(closure)` failed where `var s = a.b(); s.connect(closure)` worked
    (BUG-493).

  A sig is now `_ZbrFn(fn(P) R)`: a context plus a function. A named function, lambda or
  closure converts where it meets a sig-typed parameter, variable, field, capture,
  `List(Sig)` element or `return`. Two sigs with the same signature, and a sig and
  `def(P): R`, are still one type. The trampoline pool is deleted (~650 lines of
  compiler removed, and 64 generated functions per closure call site).

  A closure passed to a same-module function whose sig parameter never escapes its
  body is BORROWED: it lives in a caller-stack copy for the call (`.fromRef`), allocating
  nothing (the first cut of this change heap-copied it on every call: 1.6 MB over 200k
  calls in a loop, against 60 bytes before; `test/sig_borrowed_closure_test.zbr`).

  **For Zig code:** call a sig with `cb.call(args)` and build one with `.from(f)`.
  A sig was never usable across `extern`, and still isn't.
- **A mutating closure that is only handed on is no longer declared `var` (BUG-477).**
  Zig refused the local as never mutated; it is `var` only when something calls it.
- **A `sig` can be imported (BUG-476):** `use m exposing Cb` and `m.Cb` both name the
  type; before, the checker called it unknown and codegen misspelled it.
- **A method called on a call result keeps its arguments (BUG-486) and defaults (BUG-482):**
  `boxes.at(0).contains(x, y)` lost `y` to the List `contains` route, and
  `Builder().then("d")` did not fill `then`'s defaults.
- **A bare `return` in `cue init` returns the instance (BUG-494)**, and **a list mutated
  only by `set()` is `const` (BUG-495)**. Both reached Zig as type errors.
- **Embedding: a `--library-mode` program keeps the host's allocator (BUG-485).** Its
  `main()` replaced the allocator a host installed with `_initAllocator`, so the host's
  first free of Zebra memory was "Invalid free". New gate `library-mode`.
- **A local or parameter may share a used module's name (BUG-483):** the import binding
  is `_zbr_mod_<name>` in the emitted Zig. With it, **a module-qualified call to a
  top-level def (`m.f()`) works** -- it never had -- and **a module may be `use`d twice**
  (plain and `exposing`, BUG-498).
- **`str? == str` compares (BUG-479):** nil never equals a value, nil equals nil.
- **Cross-module throwing calls under a method-level `catch` are routed (BUG-484)**, and a
  bare throwing METHOD call from a non-throwing caller is refused in Zebra (BUG-480).
- **Smaller:** a raw string may end in a backslash (BUG-481); a pure helper method whose
  parameter shadows a field compiles (BUG-478); a method named `self` is refused with the
  fix named (BUG-497).
- **A module-level `var` can have a runtime initializer (BUG-496):** `var s = "X".lower()`,
  `var b = a * 3`, `var xs = [1, 2]`, interpolation and pipelines at top level all reached
  Zig as "unable to resolve comptime value". They run in `_initModuleVars()`, typed by the
  checker, which now also types such vars for every reference to them (§28a).
- **A module-level `var` initializer is resolved and type-checked** like any other
  expression. Neither happened: `var q = undefinedThing + 2` passed `-c` and failed
  inside Zig, as did an operator on an optional at top level, and (BUG-500) an unknown
  method such as `var g = "x".toUpper()`.
- **A class `invariant` is inferred in the class's scope** (`size == items.count()` was a
  §28a guess).
- **A method whose only use of `this` is a capture initialiser compiles (BUG-499).**
- **Calling a callable result:** `handlers.at(0)(x)` and `fs[i](x)` work when the checker
  types the callee as a sig.
- **A `capture` closure inside a method compiles (BUG-487, found porting the GameEngine).**
  Its receiver was named `self` and shadowed the method's; Zig refused it. Also a closure
  made inside another closure.
- **Inference (§28a):** `Hash.*`, `Random.*`, `Reflect.*`, `Dir.*` and `args.usage()`
  results are typed, and a closure's captured variables carry their declared types -- so
  `.len`, `+` and `.at()` on them are no longer codegen guesses; so does an untyped
  `reduce`/`map`/`filter` lambda's parameter (`def(acc, x) = acc + x` takes the list's
  element type and the initial value's type), namespaced classes, `ObjectPool(T)` /
  `Atomic(T)`, `sig`-typed and lambda locals, `old x`, a sibling method named like a
  class, `if p as q` on `^T?`, `m["k"]` on a HashMap, a closure's implicit captures, and a
  module that closes an import cycle. Guess sites across the corpus: **55 -> 0**
  (zebra-ide: 0).
- **An arithmetic or ordering operator on an optional value is refused** -- `x + 1` with
  `x: int?` reached Zig as "invalid operands to binary expression: 'optional'"; the message
  now names the three fixes (`if x != nil`, `x!`, `x orelse 0`). Swept across the corpus,
  examples, zebra-ide and the book (1,638 files): three refusals, all in the book, and all
  three already failed inside Zig.
- **A JSON value converts, not only a keyed read** (Sean, 2026-09-29): `var s: str = elem?`
  (the value becomes the slot's type, or throws: `JSON value: expected int, found string
  "alpha"`) and `elem.tryStr()` / `tryInt()` / ... with no key (nil if it is not that type).
  A list element or a `get()` result no longer needs stringifying. `v?` with no typed slot is
  the value itself; it reached Zig as "expected error union type". Also fixed: `xs?.len` on an
  optional List emitted `.len` on the ArrayList and failed inside Zig.
- **`if x orelse d as n` binds** (Sean, 2026-09-29) -- "take x or a default, and name it".
  It was refused ("requires an optional type"). It always binds, so an `else` on it is dead
  code and warns. Found on the way: `a orelse b` with an OPTIONAL fallback (`b: T?`, or
  `orelse nil`) was typed as a plain `T`, so it could not be bound either and an
  unannotated `var x = a orelse b` reached Zig with the wrong type; it is `T?` now.

## Release 0.9.0-rc6 — 2026-09-29 (everything since rc5)

rc6 has **three breaking changes**, each replacing a silent failure with a refusal or a
message: the JSON getters that answered a missing key with `""` / `0` are gone (read a
required field with `j["k"]?`, an optional one with `tryStr` / `tryInt` / ... `orelse`); an
unmarked call to a throwing function is refused ("throws call needs '?'") instead of
swallowing the error; and `Timer()`-style constructor calls on runtime types are refused,
naming the factory. Everything else is a program that used to fail inside Zig now working,
or being refused at your line -- and an error that reaches the end of `main` now prints its
message and exits 1.

- **JSON reads, redesigned (BUG-331; breaking).** A required field is read with `j["k"]?`,
  which converts to the type the variable names (`var age: int = j["age"]?`) and throws
  naming the key when it is missing or will not convert; `j["a"]["b"]?` and `j["xs"][0]?`
  chain under one `?`. An optional field is read with `has` / `get` / `tryStr` / `tryInt` /
  `tryFloat` / `tryBool` / `tryObj` / `tryList`, which answer `nil` -- `j.tryStr("nick")
  orelse "Bob"`. **Removed:** `getStr`, `getInt`, `getFloat`, `getBool`, `getObj`, `getList`
  and `at`, which answered a missing key with `""` / `0` / an empty object. Refused at
  compile time: `j["k"]` without `?`, an operator on a `JsonValue`, a JSON index converting
  in a call argument. `?.` now works over a `JsonValue?` (`j.tryObj("a")?.tryInt("b")`).
- **Fixed (BUG-475):** calls inside list/set/tuple/dict literals, ternaries, `orelse`,
  `catch`, slices, `?.` chains and chained comparisons are arity- and type-checked again --
  the checks were lost in July.

- **An error that reaches the end of `main` prints its message and exits 1 (BUG-466)** --
  `Error: boom`, not Zig's `error: ZebraError` plus a stack trace; and a `?` inside a
  `print(...)`, a `branch` scrutinee, a destructuring or an `assert` now makes its function
  throwing (it reached Zig as a type error).
- **A method-level `catch` catches a throwing free function's error in every position
  (BUG-467)**, not only `var r = f()`. **BREAKING-ish:** an UNMARKED call to a throwing free
  function is now refused ("throws call needs '?'") as §28b already did for methods -- it
  reached Zig as "error union is ignored", or compiled as `_ = f();` and swallowed the error.
- **`Timer()`, `Random()`, `Regex()`, `DateTime()`, `DynLib()`, `SqliteDb()` and five more
  runtime types are refused as constructors, naming their factory (BUG-469)** -- they
  reached Zig as "undeclared identifier".
- **`var xs: List(int) = List()` works as a field default everywhere (BUG-464).**
- **A function named without `()` as an arithmetic operand is refused (BUG-465)**, naming
  the call form.
- **A container mutated through a chain of calls works (BUG-312)** -- a weight matrix or
  output list passed through a wrapper to a function that writes it reached Zig as
  "expected '*T', found '*const T'".
- **A thread body can assign through a captured variable (BUG-444)** -- in `sys.go` and in
  `ThreadPool.submit`; both reached Zig (the pool form died inside the runtime).
- **`raise "msg", details` refuses details that cannot render (BUG-474)** -- a class with no
  `cue toString`, or an enum, reached Zig; the error names the fix.
- **A tuple of generic containers works (BUG-311)** -- `(List(float), List(float))` as a return
  type reached Zig as "undeclared identifier 'List'".
- **A struct value into a `^S` / `^S?` slot is boxed (BUG-299)** -- as a constructor or
  function argument, or assigned into another value's field; and a tag test / `branch` on
  the unwrapped pointer works (BUG-473).
- **Tuple destructuring: an unused name is fine, and a name you assign is mutable (BUG-472).**
- **An int expression returned from a `float` function widens (BUG-471)**, as a `float`
  `var` init and argument already did.
- **`x in names()` / `x in v.keys()` is list membership (BUG-470)**; it was compiled as a
  substring test and reached Zig as a type error.
- **A `--release` program that crashes says so (BUG-468).** ReleaseFast had turned Zig's crash
  handler off, so a stack overflow or segfault in a shipped binary died silently; it now
  prints `Stack overflow` (or the fault) like a debug build. Measured cost: ~1% on a
  CPU-bound interpreter (within noise), startup unchanged, +2 KB of binary.

## Release 0.9.0-rc5 — 2026-09-27 (everything since rc4)

rc5 is a front-end release: programs that used to pass `zebra -c` and then fail inside Zig
with a message about code you never wrote are now refused in Zebra's words, at your line --
an undeclared type name (BUG-446), a generic called without its type argument (BUG-460), a
name reused inside the scope that declares it (BUG-461). None of the three refuses a program
that could have compiled; each was swept across ~1,660 files first. Generics work where they
did not (generic methods, BUG-457; the declared return type, BUG-462; an empty `[]`
argument, BUG-463), `use foo` finds a Unix-named `libfoo.a` (BUG-459, found by the new Linux
CI), and `--allow-implicit-try` is gone as promised. One **output change**: a whole float
prints `6.0` (was `6`).

- **Output change: a whole float prints with `.0`** -- `print(6.0)` is `6.0`, not `6`
  (Sean's decision, measured first: 10 of 466 corpus programs print differently -- the
  pre-decision measurement's 7 plus three reached through `.toString()` -- and every changed
  line is a whole float gaining `.0`). Applies to `print`, `${...}`, `.toString()`, containers,
  `@derive(Debug)` and `raise` details; non-whole floats, nan/inf and explicit format specs
  (`${x:.2}`) are unchanged. `test/boundary/float_whole_print_probe` was written from the
  rule before the change.
- **BREAKING-ish: a type name declared nowhere is refused in the front end (BUG-446).**
  `def f(x: Foo)`, `List(Foo)`, `var x: Foo` with `Foo` in no module, no `use`d module and
  no type parameter in scope used to pass `-c` and fail inside Zig ("use of undeclared
  identifier"); now it is `unknown type 'Foo'` at your line, with a near-miss hint, and for
  a single capital letter the generic-function spelling (`def f(T)(x: T)`, called
  `f(int)(x)`). Runtime and `zig"..."` types are still accepted.
- **Generic methods work (BUG-457):** `Utils.identity(int)(42)` on a static generic method
  and `b.wrap(int)(7)` on an instance one, the way a top-level `identity(int)(42)` already did.
- **A name reused inside the scope that declares it is refused (BUG-461)** -- a loop
  variable, `as` capture or `var` reusing an enclosing local or parameter failed inside Zig
  ("shadows local constant"); now it names the first declaration's line. Sibling scopes
  may still reuse a name.
- **A generic function or method called without its type argument is refused** (BUG-460),
  showing the explicit form -- it failed inside Zig as "expected 2 arguments".
- **A generic call has its declared return type (BUG-462)**: `count(str)(xs)` returning `int`
  was typed `str`.
- **`total([])` into a `List(int)` parameter compiles (BUG-463)** -- an empty `[]` takes the
  parameter's type instead of defaulting to `List(str)`.
- **`use foo` finds `libfoo.a` / `libfoo.so` / `libfoo.dylib` (BUG-459)**, the Unix
  spelling -- on Linux a prebuilt library built by zig or any C toolchain was missed.
- **`sb.toString()` returns the text (BUG-458)**, the same as `sb.build()`; it printed the
  builder's internal struct.
- **A struct method named like a builtin (`count`, `get`, `at`...) that mutates `self` works
  from a local (BUG-455)** -- the caller follows the method's own receiver, not its name.
- **A cue that calls a field method works as a HashMap/Set key, with `<` and in `sort()`
  (BUG-453)** -- the runtime called cues on by-value operands.
- **`s.split(...)` and `s.lines()` are typed `List(str)` (BUG-448)**, so an untyped
  `var t = s.split("/").at(3)` then `t.toInt()` compiles.
- **`--single-threaded` refuses a thread start in Zebra's words, at your line** (ThreadPool,
  sys.go, Http/Ws/Tcp.serve), instead of a Zig @compileError from inside std/Thread.zig.
- The N-1 regression anchor is now the 0.9.0-rc4 commit (`n1-anchor-2026-09-27`), so
  `divergence` protects everything rc4 compiled.
- **`--help` lists every flag the compiler accepts.** Six were wired and documented in
  QUICKSTART but missing from the usage text: `--cpu`, `--single-threaded`,
  `--module-path`, `--target node-addon`, `--allow-implicit-try`, and the
  `zebra diagnostics <file> [--out F]` subcommand.
- **`--target` other than `node-addon` is refused**, naming what exists. `--target
  x86_64-linux` used to build for the host and say nothing -- a cross-compile that silently
  was not one. Cross-compiling is not supported.
- **BREAKING (as promised): `--allow-implicit-try` is removed.** It was the one-release
  migration hatch for the pre-0.9 implicit error propagation (a throws call without `?`).
  The flag is refused by name with the way forward; compiling without it names every
  unmarked call with its line. Nothing in this repo, the book or zebra-ide used it.
- **`--out` outside `zebra diagnostics` is refused** (it was accepted and ignored); build
  output goes to `--output-dir`.

## Release 0.9.0-rc4 — 2026-09-26 (everything since rc3)

rc4 exists mainly for Linux: with rc3, every `--gui-backend=libui_ng` program that has a code
editor -- zebra-ide included -- aborted at startup ("Illegal instruction" in Scintilla's GTK
signal marshaller). The pinned zig-libui-ng is now b405e2b9. Alongside it, the bugs a
newcomer is likeliest to hit: arithmetic mixing ints and floats (BUG-445), `HashMap(K, V)()`
ignoring a key's `cue hash`/`cue equals` (BUG-454, wrong output), and `use` resolving a
module whose case differs from the file on Windows only (BUG-450). One **breaking** change:
`@derive(Hash)` on a struct holding a float is refused (BUG-447).

- **Mixed numeric arithmetic works, and takes the wider type (BUG-445).** `f + n`, `n * f`,
  `f - n`, `f % n`, `f < n`, `f += n`, `2.0 * n` on RUNTIME values all failed inside Zig
  ("incompatible types: 'f64' and 'i64'") -- only `/` worked -- while the front end accepted
  them; small tests with constant operands hid it. The rule: float with int -> the float's
  type (float32 stays float32); float32 with float -> float; same-sign ints -> the wider;
  signed with a narrower unsigned -> a signed type wide enough for both. **Refused:** signed
  with a 64-bit-or-wider unsigned (convert with `.toInt()`, checked), and `n += f` into an
  int. A float32 division now stays float32 (it was always f64). QUICKSTART §3.
- **`.toInt()` on an unsigned or sized int converts** (checked; traps if it does not fit).
  It emitted a float-to-int conversion and did not compile.
- **`HashMap(K, V)()` and `Set(K)()` use the key's `cue hash` / `cue equals` (BUG-454)** --
  only an annotated local did, so two keys the cues call equal became two entries. Every
  construction path now goes through one runtime selector; a key with `hash` but no
  `equals` (e.g. `@derive(Hash)` alone) hashes by value everywhere.
- **An unsupported format-spec part is ignored WITH A WARNING (BUG-432):** `${d:+.1f}`,
  `${n:,}`, `%`, an unknown type letter. It used to be dropped silently.
- **`h.row.add(x)` on a field of a struct local compiles (BUG-438)** -- the local is now
  emitted mutable.
- **A struct method whose calls are on temporaries keeps a const receiver (BUG-453,
  partly)**, so `cue hash(): int` / `return (.amount * 100.0).toInt()` is callable on a
  local and usable as a map key.
- **A bare `on opt as x` in a branch on a union is refused, naming `on Ty.opt` (BUG-456).**
  Codegen read it as the variant without the `^T` dereference; the checker did not.
- UI_QUICKSTART's CodeEditor section describes the editor as it is: restyled as you type,
  language per editor (BUG-333).

- **`use` is case-sensitive on every OS (BUG-450).** `use Helper` resolved to `helper.zbr` on
  Windows and default macOS and failed on Linux, so code could build for its author and for
  nobody else. The file's name must now match exactly; a case-only mismatch is refused
  everywhere with the real name ("module names are case-sensitive, and the file here is
  helper.zbr; did you mean `use helper`?").
- **BREAKING: `@derive(Hash)` on a struct holding a float is refused by name (BUG-447)**,
  including when `.hash()` is never called. Before, Zig analysed the derived `hash` lazily:
  such a struct compiled as long as nothing hashed it, and failed inside Zig ("unable to
  hash type f64") the moment it became a map key. It reaches floats in `List`s, tuples and
  same-module structs one level down. To migrate: drop `Hash` from the derive list, or
  store the value as an int (e.g. cents). Swept: no file in test/, examples/, the book or
  zebra-ide is affected.
- **`xs.contains(x)` works on a List / HashMap / Set parameter the function also mutates
  (BUG-452).** It failed inside Zig; the runtime's membership test did not dereference the
  pointer such a parameter becomes.
- **`--release` now reaches GUI builds (BUG-451).** `zebra --release --gui-backend=...`
  shipped a Debug binary: the scaffolded `zig build` was never given an optimize mode. The
  tui counter goes from 2034 KB to 832 KB.
- **libui_ng on Linux: a program with a code editor no longer dies at startup.** The pinned
  zig-libui-ng is now b405e2b9, whose GTK Scintilla notify handler has the exact C type the
  signal marshaller calls it through; with the old one, Zig's UBSan function-type check
  trapped on the first editor notification ("Illegal instruction") in every Debug and
  ReleaseSafe build. Found by zebra-ide's new CI, which launches the IDE under Xvfb.

## Release 0.9.0-rc3 — 2026-09-25 (everything since rc2)

rc3 is what the book (*The Zebra Programming Language*) and zebra-ide now target: rc2 lacks
the GUI toolbars, trees, `g.scope`, hotkeys and `g.canvas` they use, and its libui_ng
backend was about to be pinned to a stale zig-libui-ng. This section was headed
"Unreleased (after 0.9.0)" until the tag; some entries dated after rc2 had landed in the
"Release 0.9.0" section below instead (e.g. the 09-17 GUI entry) and are left where they
were written.

- **`--gui-backend=libui_ng` builds again for anyone who has only installed Zebra
  (2026-09-25).** On main, every libui_ng program -- `examples/counter.zbr` included --
  failed to compile unless `ZEBRA_LIBUI_PATH` pointed at a local zig-libui-ng checkout:
  14 errors. The pinned zig-libui-ng commit had been silently reverted to July's
  `93c7f54b` twice (inside `c203114` and `b0e52c3`), while the GUI section had started
  using tree / toolbar / clipboard / tooltip bindings that existed only in unpushed
  zig-libui-ng commits. zig-libui-ng was pushed and the pin moved to `3e02764`. Two new
  gates keep it there: `libui-pin` (FAST) checks the pin is published, agrees between
  `main.zbr` and the generated `main.zig`, and has every binding the section names;
  `libui-pin-build` (DAILY) builds counter.zbr exactly as a stranger would. Neither
  existing libui witness could see this: both compiled against the local checkout.
- **`zebra --check-full` no longer RUNS the program (BUG-439, 2026-09-25).** On its own the
  flag compiled and then ran it -- checking an `Http.serve` program started the server --
  while `--help` called it a "full check". It now means exactly `-c --check-full`: the front
  end plus Zig's analysis, then exit. Anyone who relied on it running should drop the flag.
- **Threaded programs that store strings in objects no longer crash at random (BUG-440).**
  The runtime's string intern pool was an unlocked global map; ThreadPool and `sys.go`
  workers storing a `str` into a class field raced on it (8 of 10 runs of a four-worker
  program panicked). It is locked now, and the lock compiles out under `--single-threaded`.
- **A method with an `ensure` and a final `return` compiles (BUG-441).** It failed inside
  Zig with "unreachable code".
- **The REPL accepts multi-line definitions (BUG-443).** A `def` used to be submitted after
  its first body line; it now waits for the blank line, as `:help` always said.
- **QUICKSTART corrections:** the `Http.serve` example (the documented handler shape did not
  build; the handler returns an `HttpResponse`), `Regex.match` (a whole-string match, not
  "from start"), the libui frame-0 layout rule (removed 09-17), the producer/consumer sum
  (`1..5` excludes 5), `pool.submit(lambda)` (it is `def()`), the `@derive` example (float
  fields cannot be hashed -- BUG-447), and a note that struct auto-boxing into `^T?` is
  BUG-299. Zig 0.16 is the required version, not 0.15.
- **`zebra --help` lists `--release`** (surface: `+zebra --release <source.zbr>`,
  `+--release`). The flag has always worked and is documented in QUICKSTART and gated by
  `release-mode`; the usage text simply never mentioned it.

- **`--coverage`: line coverage from the compiler's own instrumentation (2026-09-23).**
  `zebra --coverage prog.zbr` and `zebra test --coverage file.zbr` write
  `zebra-coverage.json` on exit (`$ZEBRA_COVERAGE_OUT` redirects): one map per source
  file, line -> count, whose key set is the instrumented set -- the denominator, which is
  the half a hit-counter alone gets wrong. genStmt bumps `_zbr_covf.counts[line]` beside
  the `// zbr:` marker it already emits; every module ends with its record; the entry
  prologue attaches them, transitively; `sys.exit` now goes through `_zbr_exit`, which
  flushes first (a `defer` does not run across `std.process.exit` -- the probe ends in
  `sys.exit` for that reason). Nothing to install, every platform. Statement coverage,
  not branch. Gate `coverage-map` (FAST): the oracle is the probe's own `# cov:` labels.
  QUICKSTART §33 "Coverage". The IDE's pane and line colouring read this file.
- **Editable text cells and button cells in tables (2026-09-23).** `g.tableSetupEditColumn(name,
  on)` -- cells are `g.text` as before, committing an edit sends `on(row, text)` and the next
  render shows what the model holds (a declined edit snaps back); `g.tableSetupButtonColumn(name,
  on)` -- cells are the labels, a click sends `on(row)`. libui's `uiTableAppendTextColumn`
  with `AlwaysEditable` and `uiTableAppendButtonColumn`; one of each per table, like the
  check column. The first witness delivered a dangling byte instead of the text: libui frees
  the cell value when `SetCellValue` returns and the message is handled later from the queue,
  so the runtime now owns the text before it crosses. Witnessed on GTK (edit, refused empty
  edit, remove). `examples/table_edit_smoke.zbr`; libui-section.
- **Generic interfaces, the leftovers (2026-09-24).** An interface may implement a
  GENERIC one -- `interface Sortable implements Comparable(Score)`, `interface Ranked(T)
  implements Comparable(T)` -- and a class or a generic class implementing the
  sub-interface gets the parent's vtable through the closure (the sub-interface's
  `__as_Comparable` is typed by the instantiation and its forwarding methods have T
  substituted; the parents of a parent are enqueued with the args substituted). A class
  implementing one generic interface TWICE with different arguments is refused by name
  (one method of a name cannot satisfy two instantiations). And a generic class with no
  `cue init` never compiled: its synthesized init returned the struct by value and left
  the fields `undefined` -- it is the non-generic synthesized init now (a heap instance,
  `.{}`, the field initialisers with the field's type as the hint). Three fixtures. The
  `items = List(T)()` paper cut from the 09-16 note no longer reproduces in a `cue init`
  or a method body; it was this field-initialiser shape.
- **The warning tier, and `@deprecated` (2026-09-24).** A warning is a diagnostic that
  does not fail the build: `file:line:col: warning: ...` on stderr, severity `warning`
  in `zebra diagnostics` and the LSP, exit 0 -- and `--warnings-as-errors` makes any
  warning a failed compile that names the flag. The first warning that fires on ordinary
  code: `@deprecated("use X instead")` on a `def`, a method or a `static def` (the
  directive may now precede `static`) warns at every call site -- a bare call, a member
  call, a static call, a print argument, an init -- in the module and across `use`, with
  the message. The two warnings that already existed (`--warn-non-exhaustive`, a
  function used as a value) ride the same tier; a quiet re-inference adds none, and an
  exact duplicate is dropped the way errors are (BUG-319). This is the mechanism the
  stability policy's "announce, then remove" schedule needs (docs/design/
  stability_policy.md §4). test/deprecated_warning_test (+ _dep); three `cli-surface`
  legs (warns and exits 0; -Werror fails naming the flag; -Werror on a clean file passes).
- **Nested containers have REFERENCE semantics (2026-09-24; BUG-314's other half, Sean's
  2026-09-12 decision).** The inner List / HashMap / Set a List or HashMap holds is
  heap-boxed -- emitted as a pointer element (`std.ArrayList(*std.ArrayList(i64))`) and
  boxed at every store (`add`, `set`, `put`, a literal element; `_zbr_boxed` in the
  runtime) -- so `.at(i)`, `.get(k)`, `.fetch(k)`, a for-in element and an `if m.get(k)
  as row` binding all hand back the parent's own inner container, and a mutation through
  any of them is seen by the parent: the Python / C# / Go answer. Passing one to a
  `def f(xs: List(int))` that mutates it lands too (the arg is already a pointer, the
  BUG-097 three-case logic sees it). A bare `HashMap()` / `List()` stored into a typed
  slot takes the slot's type. The 2026-09-10 refusal is gone; its fixture is a passing
  program and the boundary probe asserts the new meaning; test/nested_container_ref_test
  is the contract (13 shapes, expectations written before the first run). The one
  semantics to know, stated in QUICKSTART: what the parent holds is a box made when the
  value is STORED -- `grid.add(local)` copies `local`'s contents, so a later `local.add`
  does not reach the parent; the alias is what `grid.at(i)` returns, and storing a box
  you already hold shares it.
- **Toolbars -- `g.beginToolbar` / `tool` / `toolIcon` / `toolSeparator` / `toolEnabled` /
  `endToolbar` (2026-09-23).** A native strip under the menubar on every platform of the
  fork: `uiToolbar` in zig-libui-ng (GtkToolbar with icon+label items; ToolbarWindow32 laid
  out by the window across the top of its client area, clicks via NM_CLICK and tips via
  TBN_GETINFOTIP; NSToolbar in the title bar, written blind -- macOS is the fork's second
  tier). An item sends its Msg like a menu item; `toolIcon` takes a built-in or registered
  icon name and a tooltip; `toolEnabled(bool)` applies to the next item. Unlike the menubar
  the set is not frozen at the first render: the section keeps the built list, and a render
  with the same labels/icons/tips refreshes Msg bytes and pushes enabled changes in place,
  anything else clears and re-appends (`uiToolbarClear`). Witnessed on GTK: registered and
  built-in icons, tooltip, Stop enabled only while running, a separator + Clear item
  appearing after the first click and leaving after Clear. Stub prints, TUI a row of
  buttons. `examples/toolbar_smoke.zbr`; libui-section.
- **`Gui.registerIcon(name, w, h, rgba)` -- the program's own tree icons (2026-09-23).**
  Straight-alpha RGBA bytes in a `str` (any size; `StringBuilder.appendChar` builds one, or
  read a raw file), premultiplied by the runtime for libui's `uiImage`; the name then works in
  `treeNodeIcon` / `treeLeafIcon` beside the built-in four, and registering it again replaces
  the image. Registrations before `Gui.run` are queued until `uiInit` -- libui's allocator
  does not exist before it, and the first witness tripped `g_ptr_array_add`'s assertion by
  registering from `main`. No decoder yet: a PNG is the program's to decode. Stub prints,
  TUI ignores; witnessed on GTK (green/red discs with real alpha, a grey square, beside
  the built-in `warn`). `examples/icon_smoke.zbr`; libui-section.
- **`g.canvas(id, w, h, draw, onMouse, onKey)` -- the area with the whole mouse and the
  keyboard (2026-09-23).** `onMouse(ev, x, y, b)` delivers 1 press, 2 release, 3 move (`b` =
  held buttons, so a drag is a move with `b != 0`), 4 enter, 5 leave; `onKey(vk, mods, down)`
  delivers keys in `hotkey`'s VK vocabulary once the canvas has focus. `g.area` is unchanged
  (press only). libui's `uiAreaHandler` already carried every one of these; the section had
  bound the press alone. Stub draws once and prints `[gui] canvas:`; TUI a placeholder;
  witnessed on GTK (drag a dot, arrow keys). `examples/canvas_smoke.zbr`; libui-section.
- **Tabs on the stub backend, and a gate for the class (2026-09-23).** `g.beginTabs` /
  `beginTabPage` / `endTabPage` / `endTabs` had no stub implementation, so a program with a
  tab strip failed INSIDE ZIG under the default backend while both native sections had them
  -- the same shape as `_gui_set_clipboard_text` missing from the scaffold the day before.
  `tools/gui_surface_drift.py` (`gui-surface`, STATIC) now holds the three GUI regions to one
  surface: GuiContext verbs identical across stub/tui/libui, backend fields identical across
  tui/libui, `_gui_*` helpers identical and covering CodeGen's emits, and
  `TypeChecker.guiMethodKnown` equal to the verb set. Found the tabs gap on its first run.
  `examples/tabs_smoke.zbr` is the stub witness; libui-section compiles it too. The examples
  baseline went 36 -> 40: `styler_smoke`, `table_strip_smoke` and `tree_churn_smoke` had been
  failing on the stub for the same reason, unnamed, since tabs landed.
- **Tooltips, the clipboard and tree icons (2026-09-23).** `g.tooltip(text)` names the widget
  emitted just before it; `Gui.clipboardText()` / `Gui.setClipboardText(s)` read and write the
  system clipboard as plain text (statics: there is no widget to hang them on; stub/TUI keep a
  process-local string); `g.treeNodeIcon` / `g.treeLeafIcon` take an icon name from a built-in
  set (`folder`, `file`, `dot`, `warn` -- painted, since the runtime has no image decoder yet).
  In the fork (zig-libui-ng): `uiControlSetTooltip`, `uiClipboardText` / `uiClipboardSetText`,
  and an `Icon` slot on `uiTreeModelHandler` (Windows image list, GTK pixbuf column, macOS
  view-based cells -- blind), on all four backends; the Windows C backend now cross-compiles from
  the container (`zig build -Dtarget=x86_64-windows-gnu`), so only macOS is unverified. All
  three driven on GTK under Xvfb: tooltips appear on hover, Copy/Paste cross the X clipboard,
  the icons render. `examples/tooltip_clipboard_smoke.zbr`; `libui-section` 16/16. One thing
  the witness caught before shipping: `g.tooltip` targeted the most recently CREATED node,
  so after frame 1 every tooltip in a view landed on one label; it targets the most recently
  visited node now.
- **libui: `spinbox`, `combobox`, `radio` and `progressBar` show their label; `##id` labels
  are hidden (2026-09-23).** The four builders set the control bare, so `g.spinbox("Port", ...)`
  had no caption anywhere and no row label inside a `beginForm` -- seen the first time the
  form example was driven on GTK. They go through the same labelled path as `field` and
  `slider` now (caption above; the form's row label under `beginForm`), and a label starting
  `##` -- a key, per UI_QUICKSTART -- draws nothing on any of them. Also in the fork
  (zig-libui-ng): the GTK tree no longer reports a selection nobody made when the view first
  takes focus. All seven of tonight's controls were driven end to end on GTK under Xvfb
  (wiki assets/controls_gtk_witness_2026-09-23.png); the Windows click witness is still a person.
- **The stub backend compiles every `CodeEditor` program again (2026-09-23).** Its
  `render` still called the four-argument `inputMultiline` the §6c cut replaced with the
  message form (`examples/editor_min.zbr`, in the examples baseline, had not compiled on
  the default backend since), and it lacked `forZebra`/`forC`/`forZig`/`forFile`,
  `setLanguage`/`getLanguage`, `restyle`, `hotkey`, `takeKey`, `takeModified`,
  `takeCharAdded` and `takeMarginClick` altogether -- `examples/editor_events_smoke.zbr`
  was libui-only by accident. The stub now carries the tui section's whole surface (no-op
  events, the same language-name normalisation). Found by the book's chapter rewrite
  running its editor example on the stub.
- **`g.beginTree` … `g.endTree` -- a native tree (2026-09-22).** `treeNode(key, label,
  expanded)` / `treeLeaf(key, label)` / `treePop()`, three message closures (select, activate,
  expand). On libui's new `uiTree` (torial fork): SysTreeView32 on Windows, GtkTreeView over a
  hierarchical model on GTK, NSOutlineView on macOS, BOutlineListView on Haiku -- one text
  column, the subset every OS has natively. The view emits the tree each render; the section
  diffs by key and the model drives expansion. GTK verified end to end under Xvfb (open all,
  click-collapse through the model, close all, double-click activate); Windows compiled, the
  click witness is a person; macOS and Haiku written blind. The imgui-era `treeNode(label)`
  bool / `treePop` no-ops are gone. `examples/tree_smoke.zbr`.
- **`g.area(id, w, h, draw, on)` (2026-09-22).** A drawing surface on libui's `uiArea`
  (Direct2D / Cairo / CoreGraphics, one API): `draw: def(c: Gui)` paints with `line`, `rect`,
  `fillRect`, `circle`, `fillCircle`, `drawText`, `canvasWidth/Height`; it runs at paint time,
  captures what it needs from the model, and the area repaints when the captured bytes change.
  `on: def(x, y, button): Msg` on a mouse press. `examples/area_smoke.zbr`; gate
  `gui-scaffold-area`. Codegen: every method on a `Gui` receiver is a closure struct consumer
  now (BUG-358's exemption named three builders; the area's capturing draw closure hit the
  65th-frame pool exhaustion on its first tui run).
- **`g.comboboxEditable(label, items, text, on)` (2026-09-22).** A drop-down that also takes
  typed text, on libui's `uiEditableCombobox`; `on: def(s: str): Msg`, the model drives the
  text. `examples/combobox_editable_smoke.zbr`. Item 6 of the controls plan -- the last coded
  item; 7 (tree view) and 8 (Area drawing) stay deferred by design.
- **REMOVED: `g.panel(label, callback)`, `g.window`, `g.childWindow` (2026-09-22).** The
  callback builders were TUI-only and no-ops on libui-ng; `beginPanel`/`endPanel` (now void, as
  the QUICKSTART example always assumed) and the boxes are the forms. `sameLine`/`spacing`/`indent`
  and `textColored`'s colour stay, documented as cosmetic no-ops on libui-ng. Item 5 of the
  controls plan. (The BUG-358 closure-via-sig shape left with `g.panel`; `panel_smoke` keeps two
  group boxes and its many-frames property.)
- **`g.beginForm` / `g.endForm` (2026-09-22).** The settings-dialog layout on libui's `uiForm`:
  label column left, controls right, aligned; a child widget's own label is its row label.
  Rows follow the model (uiForm has no InsertAt, so a mid-form insertion rebuilds the form).
  A vbox on the other backends. `examples/form_smoke.zbr`. Item 4 of the controls plan.
- **Table checkbox column (2026-09-22).** `g.tableSetupCheckColumn(name, on)` in place of
  `tableSetupColumn`, `g.tableCheck(checked)` in place of `g.text` for its cells; a click sends
  `on(row, checked)` and the model drives the boxes. One per table in this cut.
  `examples/table_check_smoke.zbr`. Item 3 of the controls plan.
- **BUG-437**: `xs.append(v)` on a List is `add` (it passed the checker and emitted
  StringBuilder's `appendSlice`). Also: the stub backend's `tableNextColumn` returns void like
  the sections, so table programs build under the default backend.
- **`g.radio`, `g.password`, `g.search` (2026-09-22).** `g.radio(label, items, selected, on)` is one
  radio button per item on `uiRadioButtons`, `on: def(i: int): Msg`; `g.password` / `g.search` are
  `field` on libui's masked and search-styled entries. All three message-form from birth; the
  model drives each. `examples/radio_smoke.zbr`, `examples/entry_kinds_smoke.zbr` (both in
  `libui-section`). Items 1-2 of the controls plan (wiki `plan_zebra-gui-controls-2026-09-22`).
- **REMOVED: the last value-returning widgets (2026-09-22).** `g.slider`, `g.inputMultiline`,
  `g.combobox` and `g.spinbox` now take a closure that turns the new value into a Msg
  (`g.slider(label, value, min, max, def(v: float): Msg = ...)`, `g.inputMultiline(label, text,
  on)` -- the ignored `w, h` are gone --, `g.combobox(label, items, sel, on)`, `g.spinbox(label,
  value, min, max, on)`), the same shape as `toggle`/`field`; the model drives each widget and a
  message that changes the model moves it. `g.selectable`, a no-op on libui-ng, is removed. No
  widget returns a value any more, which is what §6c set out to reach. `examples/slider_smoke.zbr`;
  `libui-section` compiles the thunks against the real bindings.
- **`List.reserve(n)` asks for what it was told** (2026-09-21): it emitted the non-precise
  `ensureTotalCapacity`, which rounds n up the 1.5x growth ladder, and the runtime arena adds
  another 1.5x to its node -- `reserve(3.9e9)` asked mmap for 8.78 GB and panicked OOM with
  7.4 GB free (found by the Kolakoski ring, measured with strace). Now `Precise`; a 5 GB
  reserve succeeds where 3.9 failed. The arena's own 1.5x remains.
- **`zebra lsp` on Windows: rename/references reach the unopened module again** (BUG-430):
  the disk-resolved modules are spelled the way the client spelled the open document
  (`file://C:/x` or `file:///C:/x`), so a two-slash client no longer drops their edits.
- **Postfix `catch` inside a method-level `catch` block** (BUG-436): `A.f() catch 0` in a method
  that ends in `catch |e|` emitted two catches and zig refused it; one flag in codegen, fixture
  `bug436_catch_in_catch_block_test`.
- **REMOVED: the value-returning widget bridge forms `button(label) -> bool`, `buttonId`,
  `checkbox(label, v) -> bool`, `input(label, v) -> str`; `action` RENAMED `button`
  (2026-09-21, the §6c cut promised in QUICKSTART since 2026-09-17).** `g.button(label,
  msg)`, `g.toggle(label, checked, on)` and `g.field(label, text, on)` carry the message;
  the checker refuses the old names. A button is keyed by its label (the tree matches by
  key and consumes the match, so two buttons with one label are distinct nodes in order --
  `buttonId`'s separate key is not needed). 12 corpus files rewritten, 67 sites, nearly all
  the two-line `if g.button(x)` / `g.send(m)` shape; the three that were not: a text entry
  (`field`), rotating keyed buttons (`button` keyed by label), and the file-dialog example,
  which now uses zebra-ide's idiom (update records the request, the next render shows the
  dialog and sends the answer). `slider`, `selectable` and `inputMultiline` are the LAST
  value-returning widgets, kept because a message form is new plumbing in two backends;
  owed before 1.0. **The stub backend gains the whole message-form family** (`button`,
  `toggle`, `field`, `every`, menus, panels, hotkeys, tab and table queries) as prints and
  no-ops -- until now a program using any of them failed inside zig under the DEFAULT
  backend, which is why no smoke fixture could use them and every example needing them was
  DAILY-only. zebra-ide's `g.action` sites renamed in the same sitting.
- **REMOVED: the frame-callback `Gui.run(title, w, h, frame)` form (2026-09-21).** One closure
  per frame with state in a `capture` block. It existed for the value-returning widgets
  (`if g.button(...)`) and never worked in the libui-ng backend, where the frame is an event.
  `Gui.run` takes the six MVU arguments; a 4-argument (or any other arity) call is refused by
  name with the signature, instead of codegen padding it with `undefined` for zig to report.
  The four corpus programs that used it are MVU now; `test/zebra_ide.zbr`, the ImGui-era IDE
  harness, is deleted (the IDE lives in zebra-ide). Fixture
  `test/fail_fixtures/gui_run_frame_form_test.zbr`; `test/gui_test.zbr` (the counter) now
  RUNS under the smoke, which it never had.
- **MVU components: `g.scope(map, view, model)` (2026-09-18; QUICKSTART §30 "Components").**
  Renders a child component's `view(g, model)` under a message map (`ChildMsg -> Msg`):
  every send the child makes through that `g` -- `send`, `action`, `toggle`, `field`,
  `every`, `menuItem` -- is wrapped by `map` on its way to the app's queue, so a component
  is an MVU triple of its own and the app's `update` sees only its own `Msg`. Elm's
  `Html.map`. Scopes nest; one component mounts many times, told apart by the map. Three
  values, no closure (BUG-358's shape avoided). All three backends; in the retained ones the
  scope's send-wrapper is a per-(parent, map) instance that outlives the view call, because
  a button registered inside the child fires it from a later event. Before this a child's
  `g.send(ChildMsg.x)` was dropped as a size mismatch. Fixture `test/gui_scope_test.zbr`
  (three mounts, one nested, expected order written first); `examples/scope_smoke.zbr`
  under `gui-scaffold-scope` and `libui-section` (DAILY). SURFACE: Gui +`scope`.
- **SIMD comparison masks, select, lane-wise min/max, casts (2026-09-18; QUICKSTART §32).**
  `==`/`!=`/`<`/`<=`/`>`/`>=` on vectors produce a `boolxN` mask; `mask.select(a, b)`,
  `mask.any()`, `mask.all()`, `mask.count()`; `a.min(b)`/`a.max(b)` lane-wise;
  `i16x16.cast(v)` converts lanes between vector types of one width; `T.splat(x)` narrows
  or widens its scalar to the lane type (an `int` into `u8x16` no longer reaches zig's
  "expected u8, found i64", BUG-431's SIMD half). Integer-lane `/` is `@divTrunc`. Vector
  receivers are a closed table (`simdMethodKnown`; SURFACE.md gained the section), split by
  receiver kind: a reduction on a mask or `select` on a numeric vector is refused in the front
  end. Fixture `test/simd_mask_test.zbr` (values derived by hand before the first run) plus
  two refusal fixtures. Not yet: `and`/`or`/`not` on masks, `shuffle`.
- **`int.toByte()`** (BUG-431, first half): the `int` → `byte` narrowing, truncating to the
  low 8 bits.
- **An int VALUE into a byte slot is refused in the front end** (BUG-431, second half,
  2026-09-18): `buf[k] = n`, `var b: byte = n`, a byte parameter or field init fed a named
  int (ident, member, call, index) now says `expected byte, found int` and names
  `.toByte()`, instead of zig's "expected type 'u8', found 'i64'" about generated code.
  Literals and arithmetic on literals still fold as before. Two refusal fixtures.
- **`List.reserve(n)`** (BUG-435): pre-size the backing store without changing `count()`.
  Growth by doubling briefly holds old+new; a 3.5 GB list went OOM on that, and the only
  workaround was a `zig"..."` literal that could not spell `\"`.
- **`Random` as a class field** (BUG-434): `var rng: Random = Random.new(7)` in a class
  declaration; `Random` is a named type in the checker and emits as the runtime struct.
  Fixture `test/bug431_434_435_dogfood_test.zbr` (all three, from the Kolakoski dogfood).

## Release 0.9.0 — rc1 2026-09-11 (`e9b7ef2`), rc2 2026-09-12 (`62b4387`)

The first release meant for someone other than its authors: one folder per platform
(Windows, Linux; macOS experimental) with the compiler, the Zig 0.16 it was built with,
`QUICKSTART.md` and `examples/`, plus `install.ps1` / `install.sh` and `SHA256SUMS.txt`.
`zebra --version` names both versions. Cut by the `release` workflow on a tag matching
`_zbr_version`; the FULL gate tier ran green in CI on the rc2 tree once the Windows CRLF
checkout hazards were pinned (`.gitattributes` `* text=auto eol=lf`).

Contains every milestone below plus the 2026-06 → 2026-09 work that had no milestone
heading: the self-hosted compiler as the shipping compiler (the bootstrap frozen as regen
authority), the N-1 anchor regression witness, the LSP and `zebra debug` DAP relay, the
`tui` and `libui_ng` GUI backends, `zebra test`, `zebra fmt`, `--shared` libraries and
`DynLib`, bitwise operators, `Set(T)`, dict/set literals, the pipeline `->` into
leading-dot methods (BUG-417), always-explicit `?` on throws calls (§28b), refined
diagnostics with positions (BUG-288), and ~180 fixed bugs (BUG-230 … BUG-426; the
ledger is `BUGS_FIXED.md`). rc2 differs from rc1 only in the release/CI fixes.

Post-rc2, on main and headed for 0.9.1 or 1.0: `StringBuilder.build()` non-consuming
(BUG-351); `Math.abs(int)` signed (BUG-424); `extend str` resolves (BUG-425); a
typed-param expression lambda is passable as a `sig` (BUG-426); the derived stable
surface `docs/SURFACE.md` and its `surface-freeze` gate; `test/boundary/trip.zbr`;
**`zebra up`** (`--check`, `--to VER`) — the installed release updates itself: checksum
verified, previous version kept once (surface: +`zebra up`, +`--to`); **`defer` and
`errdefer` freed** as identifiers (surface: −2 keywords; they were reserved, implemented
only in the bootstrap, and refused by the shipping compiler); a parameter named like a
top-level def no longer takes the function's address (BUG-427); macOS builds are no
longer marked experimental (the rc2 smoke ran green on `macos-latest`); **the `String`
alias of `str` is removed** (2026-09-15, Sean: "nuke String") — one type, one spelling;
the parser refuses `String` wherever a type is read and names `str` (rewrite is the one
token; `extend String` → `extend str`); **`b.requires("^1.0")`** — a build.zbr states the
compiler range it was tested against and is refused by name, in the front end, outside it
(surface: +1 Build method); **the runtime object receivers are closed tables** (Timer,
StringBuilder, SysProcess, Build/BuildTarget, Ws/Tcp/Udp conns, Sqlite*, CodeEditor, Gui,
HttpRequest, Chan, Regex): an unknown method is a Zebra refusal naming the set, not a Zig
error (surface: +16 receivers / +133 methods, all derived); it found QUICKSTART's
`t.elapsedMs()` naming a method that never existed (`elapsed()`).
**Bootstrap sunset Step 1** (2026-09-15, `docs/design/bootstrap_sunset.md`): the last three
delegations to `zebra-bootstrap` are retired — `--zig-backend`, `--gui-backend=glfw`
(refused by name; `tui`, `libui_ng` and the default `stub` remain) and `zebra debug --listen` (the DAP relay
is stdio-only) — so the compiler has one pipeline (surface: −2 flags, −2 command forms).
**`guard`, `arena`, `readonly`, `abstract`, `vari` freed as identifiers** (2026-09-15, Sean,
reading the book: guard "feels like it doesn't belong"): `guard` was `if not cond` with a
second spelling and an `else,` comma form; `arena`'s construct had been removed long ago;
`readonly` was parsed into a flag nothing read; `abstract` and `vari` were reserved for
features never built (surface: −5 keywords, 74 now). Rewrite: `guard c else` → `if not c`.
**`assert_eq`, `assert_ne`, `assert_true`, `assert_false` freed** (2026-09-15): one `assert`.
A plain `assert a == b` (any of `== != < <= > >=`) now names both operands on failure —
`assert failed at f.zbr:12: left == right -- left: 3, right: 4` — for every primitive
kind, and for two sides the checker cannot type it decides by type at runtime (so
`assert x == y` on untyped strings compares contents, as `assert_eq` did). Rewrite:
`assert_eq a, b` → `assert a == b`; `assert_true e` → `assert e`; `assert_false e` →
`assert not (e)` (surface: −4 keywords, 70 now).
**`same` freed** (2026-09-16): the undocumented self-typed interface parameter; an interface
names itself (`other: Comparable`) and a class names itself (surface: −1 keyword, 69).
**Generic interfaces** (2026-09-16, Sean: "let's prioritize for 1.0"): `interface Comparable(T)`
/ `class Score implements Comparable(Score)` / `var c: Comparable(Score)`. Emitted as a comptime
type function, one vtable per instantiation with the parameters substituted; the wrong
argument count is refused in the front end. Not yet: a generic class implementing a generic
interface, an interface extending a generic one. QUICKSTART §17.
**Interface values refuse unknown members; `where` constraints enforced** (2026-09-16):
a call through an interface-typed value -- plain or generic, `Comparable(Score)` is now
typed as the interface -- to a method the interface (or one it extends) does not declare
is a front-end error naming the methods; until now it reached zig. `class Sorted(T where
T implements Comparable(T))` is enforced at `Sorted(X)()` and at a `Sorted(X)` annotation
with T substituted; a primitive argument is refused by name. The clause had been parsed
and ignored since it was written.
**Generic classes implement interfaces, and their types are references** (2026-09-16):
`class Box(T) implements Show, Comparable(Box(T))` works, and a `Box(int)` instance
coerces to the interface from an identifier, an argument or a return -- until now only
the inline constructor form did (an identifier reached zig as an undeclared `_vtable_`
symbol). `Box(int)` spelled as a parameter or annotation is now `*Box(i64)` in Zig,
matching what the constructor returns; `def show(b: Box(int))` had refused its own
instances.
**Unused `as` bindings are a front-end error** (2026-09-16): a branch arm that binds a
payload it never reads is refused at the arm, with a position (`unused binding 'r' in
this arm`); it used to surface as Zig's "unused capture" with a line and no column. A
guarded arm and `as _` are exempt. Two emit defects in the if-chain branch form went
with it: a used binding discarded ("pointless discard") and `as _` emitted as `const _`.
**Bootstrap sunset Step 2**: the comparison tooling is retired to `tools/attic/` —
`selfhost-div` and `interp-escape` leave the gate tiers (49 daily / 41 full), `compile_check
--bootstrap` and the parity/scaling probes go, `mutation_check` regenerates via the
selfhost. `zig-test` stays until Step 3 deletes `src/`.
**Bootstrap sunset Step 3** (2026-09-16): `src/` -- the Zig-implemented compiler Zebra was
first written in, 16 files, 37,549 lines -- and the `zebra-bootstrap` build target are
deleted; `build.zig.zon` declares no dependencies (the Earley parser went with it), so a
clean clone builds offline. One compiler, `zebra`, which regenerates itself from its
committed emit (`tools/regen_recover.sh` is the recovery path for any commit in history).
The three gates whose oracle was `src/` retire with it (`zig-test`, `grammar-export` --
`grammar.txt` is frozen at the last export -- and `decl-exhaustive`; 46 daily / 38 full),
and `fuzz/harness.py` and `tools/dogfood` become validity sweeps rather than differential
ones. **`has` freed** as an identifier: only the bootstrap's grammar ever accepted the word
(a Cobra-era class attribute list); the selfhost never parsed it (surface: −1 keyword, 68).
The next release archive no longer contains `zebra-bootstrap`.
**Bootstrap sunset Step 4** (2026-09-16): the dead machinery behind every freed keyword is
gone -- the `defer`/`guard`/`assert_eq..false` statement forms and the `same` type in the
AST, their parser nodes, builder and codegen paths, 13 dead token variants, and two runtime
helpers (`_zebra_assert_cmp`, `_zebra_assert_bool`) that no program has emitted since
2026-09-15. No user-visible change; the sunset is complete.
**Cues** (2026-09-16, Sean: "the intention is for it to be the equivalent of the dunder
methods for python"): `cue` was only ever `init`. It now marks every method the compiler
calls for you -- `cue toString(): str` (print, `${}`), `cue equals(other: T): bool`
(`==`/`!=`, value not identity), `cue hash(): int` (`HashMap`/`Set` keys, through a hash
context that confirms by `equals`; requires `equals`), `cue compare(other: T): int`
(`<`..`>=` and `sort()`), and `cue iter(): I` / `cue next(): E?` (`for x in obj`, on the
object itself or on what `iter()` returns). The set is closed (Parser `CUE_NAMES`; an unknown
cue is refused naming the seven), shapes are checked at the declaration, and writing a cue
name as `def` is refused with the `cue` spelling. `@derive(Eq)` now generates `equals` by
value (was `eql(*const Self)`); the one corpus use of `.eql(` became `.equals(`. Rewrite:
`def toString` → `cue toString`. `cue deinit` is deliberately absent -- end-of-scope
teardown is an open 1.0 decision (NEXT_STEPS_to_1.0). QUICKSTART §5 "Cues"; surface: +1
section, `docs/SURFACE.md` "Cues (7)".
**Generators** (2026-09-16, Sean: "let's do the yield"): a top-level `def f(...): Iter(T)`
whose body uses `yield` is lowered to a class with `cue next` -- a resumable state machine
over the body's control flow (`if`/`while`/`for`, with `break`, `continue`, early `return`
and `for`/`else`), locals kept as fields. `for x in f()`, `f().next()`, and a generator
consuming another generator all go through the cue protocol; nothing is materialised.
`Iter(T)` is a return type only; `yield` outside a generator, a `return` with a value
inside one, and a yield under `branch`/`try`/`with`/`using`/`allocate` or `if x as y` are
refused by name. This is the producer half of the iterators gap (the .NET lazy-splitter
receipt in NEXT_STEPS_to_1.0). QUICKSTART §5 "Generators"; surface: +1 keyword (`yield`,
69).
**GUI, 2026-09-17** (the libui-ng fork grows what the IDE needed): tab pages follow the
view (insert at position, delete, rename via `uiTabSetName`) with `g.tabSelected` /
`g.selectTab`; `g.minSize(id, w, h)` over `uiControlSetMinSize`; window-wide chords
`g.hotkey` / `g.takeKey` over `uiWindowOnKey`; `g.beginTable` is a real `uiTable`
(immediate-mode grid diffed into the model; `tableSelectedRow` / `tableActivatedRow`;
`tableNextColumn` is void now -- nothing had used it). Also fixed: `g.send(<literal>)`
with an int Msg panicked "incorrect alignment" (a comptime_int's address read back as
the Msg type). libui-ng is now a subtree of zig-libui-ng (`libui/`), one repo.

**GUI exit and tui clock** (2026-09-17): the libui section owns its window -- the close
request ends the loop (`should_not_close`) and deinit destroys the window and frees the
table models, so libui's leak check at uiUninit is quiet and no render touches a destroyed
widget; the tui `g.every` clock is `std.Io.Timestamp` (0.16 has no `milliTimestamp`), which
the FAST tier could not have caught -- a tui scaffold compiles only in the DAILY tier.

**Menus and message-carrying widgets** (2026-09-17, `concept_zebra-gui-declarative` §6b):
`g.beginMenu` / `menuItem(label, msg)` / `menuSeparator` / `menuQuit` / `endMenu` declare a
native menubar in the view (the window is now created after the first render, so libui
sees the menus first); `g.action(label, msg)`, `g.toggle(label, checked, on)`,
`g.field(label, text, on)` carry the Msg (or a `def(value): Msg` closure) they send.
Fixed on the way: `g.send(Msg.tick)` on a `union(enum)` passed the one-byte TAG and the
queue read the union's size off it -- worked by the accident of layout; the queue now
builds the payload-less union from a tag. Witness `examples/menu_smoke.zbr` (clicked,
toggled and typed into under Xvfb).

**The GUI section is a tree** (2026-09-17, `concept_zebra-gui-declarative` §6a step 2):
every `g.*` call is a node matched to the retained one by kind + key (`##id`, label) or
position; a miss inserts at the node's position (`uiBoxInsertAt`, the fork's), a node the
view drops is removed when its container closes, a keyed node that moved is moved.
Conditional layout works; the frame-0 rule, hiding, and the positional label counter are
gone. `g.beginPanel` / `g.endPanel` exist now (QUICKSTART had documented them).
Witness: `examples/tree_churn_smoke.zbr` under GTK -- boxes that come and go mid-siblings,
line runs, rotating keyed buttons, a panel, a rotating renaming strip.

**GUI frames are events** (2026-09-17, `concept_zebra-gui-declarative` §6a step 1): the
100 ms poll timer is gone; `view` runs after an event and re-runs while it sends messages
(capped, livelock refused by name); `g.every(ms, msg)` is the timer subscription. Idle
CPU of the table smoke under Xvfb: 29.98 cpu-s per 30 s → 0.82.

**BUG-429** (2026-09-17): a GUI program run by the compiler received no `--` arguments and
no `ZEBRA_COMPILER`; the generated build.zig now forwards `b.args` to its run step and the
GUI run path sets the environment like the other two.

**BUG-428** (2026-09-16): a backslash source path (`zebra src\app.zbr` from PowerShell)
resolved every `use` nowhere and compiled on silently against stale dependency output;
paths are normalised and an unresolvable `use` is now refused by name. `def next` /
`def iter` are ordinary methods again (only `cue next` makes a type iterable; zebra-ide's
DAP client has a `next()` command). Same day: `ZEBRA_LIBUI_PATH` emitted an absolute
`.path` into the scaffold's `build.zig.zon`, which zig refuses ("expected path relative to
build root"); it is now written relative to the scaffold directory -- the override's first
run on Windows.

## [0.15] — 2026-05 (in progress)

### Collection literal syntax `{…}` (§28f)

- **`{a, b, c}` is a set literal** → `Set(T)`, and **`{k: v, ...}` is a dict literal**
  → `HashMap(K, V)`, disambiguated by a `:` after the first element. Element/key/value
  types are inferred (or taken from a `var x: Set(int) =` / `HashMap(str,int) =`
  annotation). **`{}` is an empty dict** — a bare `{}` with no type context is an error,
  so annotate it (`var m: HashMap(str,int) = {}`). Both work in every position their
  collection value does (var-init, return, call arg, nested). See QUICKSTART §10.

### `Set(T)` — generic hash set (§28f)

- **New builtin collection `Set(T)`** — a set of unique, hashable elements, backed
  by a void-valued hash map (`std.StringHashMap(void)` for `str`, `std.AutoHashMap(T,
  void)` otherwise). API: `add(x)`, `contains(x)`, `remove(x)`, `len` / `count()`,
  `items()` → `List(T)`, `clear()`, plus `for x in set` iteration and the `x in set`
  membership operator. Works as a local, a by-pointer mutable parameter, a class
  field, a return value, and nested (`List(Set(int))`). Element type must be
  auto-hashable (same constraint as `HashMap` keys); `==` and `print(set)` are not
  supported. See QUICKSTART §10.

### Error propagation is now always explicit (`?`) — BREAKING

- **An omitted `?` on a `throws` call is a compile error** (§28b step 5). The
  legacy auto-propagation for same-file statement-position calls — the last place
  error propagation was implicit — is removed. Both compilers reject it with a
  source-located `throws call needs '?'` diagnostic (driver-level, after codegen,
  so a valid `try` is still emitted and the message is clean rather than a broken
  Zig compile). This closes the "invisible rule keyed to file boundaries" where
  moving a function between files silently changed call-site semantics.
- **Migration hatch:** `--allow-implicit-try` accepts the old implicit form for
  one release — a bridge for un-updated external code (e.g. a GameEngine build or
  ported scripts). The repository corpus was already fully explicit (441 sites
  swept 2026-07-02; `tools/check_explicit_try.sh` holds it at 0), so nothing
  internal changed. Biggest breaking change since the `arena` keyword removal.

### GUI: libui-ng backend (native OS widgets)

- **File dialogs** — `g.openFile()→str?`, `g.saveFile()→str?`,
  `g.openFolder()→str?`, `g.msgBox(title, msg)`, `g.msgBoxError(title,
  msg)`. The path-returning methods are typed as `str?`; use
  `if g.openFile() as path` to bind. All five backends wired; libui-ng
  uses `ui.Window.OpenFile/SaveFile/OpenFolder/MsgBox/MsgBoxError`.

- **`progressBar(label, f64)`** — 0–100% display widget; retained-mode
  correct via `_LuiMut.pb` cache entry. All five backends.

- **`combobox(label, List(str), int) → int`** — drop-down selector;
  `OnSelected` callback writes `sval`; frame-0 creation with item
  list. All five backends.

- **`spinbox(label, int, int, int) → int`** — integer spinner with
  min/max bounds; `OnChanged` callback. All five backends.

- **`beginPanel(id) / endPanel(id)`** — `uiGroup` titled border with
  inner VBox; retained-mode cached in `_lui_grp_cache`; `using g.hbox()`
  / `g.vbox()` factory methods work inside panels.

- **`beginHBox / endHBox` / `beginVBox / endVBox`** — horizontal and
  vertical layout boxes; `_GuiBackend` fn-ptr slots; stub, TUI, and
  libui-ng backends; `g.hbox(id, stretch)` / `g.vbox(id, stretch)`
  factory methods + `using` desugaring.

- **libui-ng ecosystem** — `torial/libui-ng` rebased onto kojix2 (111 bug
  fixes) + 46 C additions (float spinbox, file dialogs, placeholder text,
  `DrawBitmap` decl); `torial/zig-libui-ng` Zig 0.16 compat (`.c`
  callconv, `comptime` callback fixes); 9 new bindings (Tab.selected,
  Grid.delete/numChildren, Draw.Transform/Clip/Save/Restore,
  Entry/Combobox placeholder).

- **`--gui-backend=libui_ng`** — emits + scaffolds a native libui-ng `zig
  build` project. (Runtime was not actually achievable at this point — the
  upstream dependency did not compile under Zig 0.16. End-to-end runtime —
  `counter.zbr` opens a native Win32 window and its buttons work — was first
  reached 2026-07-27 after the Common-Controls manifest fix; see
  `docs/libui_ng_audit.md`.)

### GUI: MVU architecture

- **`Gui.run(title, w, h, init, update, view)`** — 6-arg MVU form
  replaces the 4-arg frame-callback form. `init()` → initial model,
  `update(model, msg)` → next model, `view(g, model)` → renders and
  calls `g.send(Msg)`. The runtime queues messages, calls `update`, and
  re-renders.

- **`g.send(msg: anytype)`** — type-erased send via `_send_fn`/`_send_ptr`
  fields in `GuiContext`. Can be called from `view()`.

- **ZebraIDE MVU rewrite** — `IDE/ZebraIDE.zbr` rewritten from 454-line
  frame-callback to 365-line MVU; 14-variant `Msg` union; background
  process polling in `view()` via `g.send()`.

### Language syntax cleanup (0.15)

- **`x!` postfix force-unwrap** — `x!` is equivalent to the existing
  `x to!`; supports chaining `x!.method()`. `to!` retained as alias.

- **`with OBJ` contextual self** — `with g` makes bare method calls like
  `text("hello")` desugar to `g.text("hello")`.

- **Removed `try expr` prefix** — this was a Zig syntax leak. Use `expr?`
  error-propagation instead; `try EXPR` still works inside `zig` blocks.

- **Inline single-line `if/else`** — `if x: y` and `if x: y else: z`.
  Colon required; `else if` chaining and next-line `else:` supported.

- **`Scope` interface check for `using`** — TC verifies the object passed
  to `using EXPR` has `def begin()` and `def end()`; structural typing;
  error names the missing method(s).

- **`is not` operator** — precedence documented and tested; `Expr4 > not >
  or` ordering confirmed for both compilers.

- **`using EXPR` scope blocks** — renamed from `in EXPR`; any object with
  `begin()`/`end()` works. Desugars to `{ const _t = EXPR; _t.begin();
  defer _t.end(); body }`. `kw_in` retained for `for`-in loops.

### Stdlib completeness (0.15)

- **`Http.serve(port, handler)`** — `std.http.Server` wrapper; exposes
  response writes; both backends.

- **`ThreadPool(n)`** — erased fn-ptr worker pool; `pool.submit(lambda)` +
  `pool.wait()`; bounded concurrency. Plain named type (not generic).

- **`Atomic(T)`** — wraps `std.atomic.Value(T)`; `add/sub/load/store/swap`
  operations; `Atomic(int)` / `Atomic(bool)`; both backends.

- **`SQLite`** — sqlite3.c amalgamation bundled at build time; `Sqlite.open
  / exec / query / begin / commit / rollback / close`; `row.asInt /
  asStr / asFloat / asBool`; `sqlite_row_list` iterable type.

- **`UDP`** — `Udp.bind(port)` / `Udp.socket()`; `sock.send / recv /
  close`; complement to `Tcp.connect`.

- **`Log` improvements** — `Log.json(level, msg, data)` JSON-lines format;
  `Log.setFile(path)` file sink.

- **`Crypto` additions** — AES-256-GCM `Crypto.encrypt / decrypt`; SHA-256
  key derivation (`Crypto.deriveKey`).

- **`Path.*`** — `join / dirname / basename / ext / extension / stem /
  isAbsolute / absolute`; wraps `std.fs.path`; `extension` is an alias
  for `ext`.

- **`Compress.gzip / gunzip`** — round-trip gzip compression via
  `std.compress.flate`.

- **`Tcp.serve(port, handler)`** — complement to `Tcp.connect`; per-connection
  handler.

### Zig 0.16 migration

- Core APIs: `ArrayList.empty`, `init: std.process.Init`, `_initIo` chain,
  selfhost `genMethod` fix.
- Net migration: TCP / WebSocket / HTTP serve ported from removed
  `std.net` / `std.posix` to `std.Io.net`.
- `_Chan(T)` updated to `std.Io.Mutex` / `Condition`; `_build_new` uses
  `.targets = .empty`.

---

## [0.14] — 2026-05

- **`<-` deep copy-out** — `_zbr_deep_copy` preamble helper; `List` and
  classes inside `allocate` blocks deep-copy on `<-` assignment;
  `HashMap` blocked by design.

- **`allocate` Slice 5** — `is_scoped` flag in copy-out; `allocate_depth`
  counter replaces `arena_depth`; scoped `Arena / Debug / FixedBuffer`
  copy correctly across scope boundaries.

- **`allocate` Slice 6** — `arena` keyword removed (soft deprecation with
  helpful diagnostic); `kw_arena` kept in lexer so the error message can
  guide migration to `allocate Arena()`.

- **`Chan(T)`** — `ch <- val` send, `var v <- ch` receive, `ch.close()`;
  `sys.go(lambda)` fire-and-forget goroutine-style threads; TC inference
  for `recv→?T`, `send/close→void`; QUICKSTART §35.

---

## [0.13] — 2026-05

- **Visibility enforcement** — `private / public / internal / protected`
  parsed and enforced; TC error when a private member is accessed outside
  its owning class; `internal` excluded from cross-module interface
  tables.

- **`^T` boxing edge cases** — `List(^T).add(val)` heap-boxes struct
  values in both compilers; `for item in List(^T)` via Zig auto-deref;
  method-chain temporaries fixed (BUG-027/079).

---

## [0.12] — 2026-05

- **ZebraIDE self-hosted** — `IDE/ZebraIDE.zbr`; Build panel, Debug/Stop
  buttons, background process management via `SysProcess`.

- **Debugger / DAP** — `zebra debug file.zbr` launches LLDB-DAP proxy;
  VS Code and ZebraIDE integration; `--listen PORT` mode for custom
  IDEs.

- **`zebra check` dead-code tool** — reports unused union arms and
  unreachable functions; selfhost has 3 deref workarounds.

- **REPL** — `zebra repl`; accumulate-and-rerun model; sentinel output
  isolation; `:help / :clear / :history / :load / :save`.

---

## [0.11] — 2026-04 / 2026-05

- **JSON auto-inference** — `Json.parse(T, src)` typed overload routes to
  `parseStrict` machinery; `@reflectable` required on the target struct.

- **Tuple / multi-return** — `(T1, T2)` type, `(a, b)` literal, `var (x,
  y) = f()` destructure; `.0` / `.1` index; TC element-type registration.

- **Generic functions** — `def identity(T)(x: T): T`; `comptime T: type`
  Zig emission; call-site flattening `identity(int)(42)` → `identity(i64,
  42)`; TC type-variable inference.

- **ImGui `LowLevel` sub-API** — `g.lowLevel.addLine / addRect /
  addRectFilled / addCircle / addCircleFilled / addText` (DrawList);
  `getWindowPos / Size / getCursorPos / getMousePos` → `(float, float)`
  tuple; `beginGroup / endGroup`.

- **Build system** — `zebra build` + `Build` stdlib module; `--build-file
  / --list-targets / b.target()`; selfhost TC / codegen parity.

---

## [0.10] — 2026-04

- **Self-hosting complete** — `zig-out/bin/zebra.exe` is now the selfhost
  binary compiled from `selfhost/main.zig`; `zig-out/bin/zebra-bootstrap.exe`
  is the Zig reference compiler. `tools/bootstrap_check.sh` verifies
  byte-identical round-trip (5 steps).

- **`@derive(Debug, Eq, Hash)`** — auto-generates `toString / eql / hash`
  on structs; both compilers.

- **WebSocket** — `Ws.connect / serve / send / recv / close` + `wss://`
  TLS; blocking `recv`; graceful close; both backends.

- **`DynLib`** — vtable shims; fat-pointer coercion; `DynLib.open / close /
  lookup`; plugin demo; both backends.

- **Optional chaining `?.`** — `x?.field`, `x?.method()` — short-circuits
  to `null` if `x` is null; both compilers.

- **Type aliases with constraints** — `type Name = BaseType where value > 0`;
  transparent emit; constraint injected after `var` init; `--turbo` strips
  checks.

- **Refinement types (parametric aliases)** — `type Bounded(lo, hi) = int
  where value >= lo and value <= hi`; value params bound into constraint;
  `Bounded(0, 100)` in type position.

- **`Chan(T)` / `sys.go()`** — see 0.14 entry (this was phased across
  0.10 and 0.14).

---

## [0.9] — 2026-04

- **Self-hosting Phase 22** (cutover-ready) — parity runner; error-compat
  fixtures; `zig build selfhost`; MISMATCH 13 → 0, PASS 67 → 86.

- **Named / default parameters** — `def f(x: int, y: int = 0)` and
  call-site `f(x: 1, y: 2)`; selfhost codegen parity.

- **Optional-unwrap `as` binding** — `if x as n`, `if x is T as n`; both
  compilers.

- **String intern pool** — `_str_pool` + `_intern`; auto-intern at
  `List / HashMap / str-field` sinks; eliminates `"" +` workaround in
  selfhost.

- **`for...else`** — list/.items / Zig-native `for…else` (Path 1);
  `while`-based loops use labeled block `_fels_N` (Path 2); both
  compilers.

- **`ensure` + `old` postconditions** — `defer`-based post-conditions;
  `old_` snapshot in selfhost `UnaryOp`; both compilers.

- **`static def / static var`** — renamed from `shared def / shared var`;
  208 files updated; top-level `def main()` + postfix `catch` also
  added.

---

## [0.8] — 2026-04

- **Self-hosting Phase 14–21** — `codegen.zbr` (1,879 lines); round-trip
  zero errors; cross-module struct patterns; `if-is-capture`; source-map
  line threading; Phase 22 parity sprint.

- **`IANA timezone`** — `DateTime.inZone("America/New_York")`; ~75 built-in
  zones; 4 DST rule families (US/EU/AU/NZ); dead-stripped if unused.

- **`allocate` Slices 1–4** — `Allocator` type; `allocate` block; scoped
  arenas; `<-` copy-out (Slice 4).

- **`zebra debug`** — initial DAP integration (see 0.12 for full notes).

---

## [0.7] — 2026-04

- **Self-hosting Phase 7–13** — `codegen.zbr`, `cg_helpers.zbr`,
  `main.zbr`, `astbuilder.zbr`, full multi-file pipeline; corpus 50% →
  100%.

- **`@derive`** — see 0.10 (first landed here, stabilized at 0.10).

- **Generic functions** — first landed here (see 0.11 for final form).

- **`for-loop` destructuring** — `for a, b in list_of_pairs`; arity error;
  `where` clause; both compilers.

- **Optional chaining** — first landed (see 0.10 for final form).

- **DynLib plugin** — first landed (see 0.10 for final form).

---

## [0.6] — 2026-04

- **Self-hosting Phases 1–6** — Token, Lexer, AST, Parser, Resolver,
  TypeChecker in Zebra; `selfhost/*.zbr` sources; ~41 compiler bugs fixed
  along the way.

- **`zebra check`** — dead-code detection; see 0.12.

- **`sys.spawn()` / `SysProcess`** — process launch + I/O capture;
  ZebraIDE Debug/Stop buttons.

- **`remove pro / get / set / body` keywords** — replaced by exposed fields
  and computed properties (commit 1990682).

---

## [0.5] — 2026-04

- **Zebra renamed** — language renamed from Cobra to Zebra (Zig + Cobra
  portmanteau); `.zbr` extension; repo extracted from `cobra-language`
  on 2026-04-16.

- **Visibility keywords** — `private / public / internal / protected`
  parsing added (enforcement in 0.13).

- **`static` keyword** — `static def / static var` class-level declarations.

- **`^T` heap indirection** — `^T` on struct fields auto-boxes on
  assignment, auto-derefs in `branch` arms.

- **`except` struct update** — `this except field = value, ...` immutable
  update idiom.

- **`@reflectable`** — opt-in reflection metadata; required for
  `Json.parse(T, src)`.

- **`Progress` stdlib** — `Progress.bar / tick / done` wraps
  `std.Progress`.

- **`Test` stdlib + `zebra test`** — test subcommand; `Test.pass / fail /
  assert / eq`.

---

## [0.4] — early 2026

- **`zebra repl`** — interactive REPL (first version; see 0.12 for
  polished form).

- **`Http.get / post`** — HTTP client; `HttpResponse.body / status /
  headers`.

- **`WebSocket`** — `Ws.connect / send / recv / close`; first version.

- **`Tcp`** — `Tcp.connect / send / recv / close`.

- **`Hash`** — SHA-256/512, MD5, Blake3, HMAC-SHA256.

- **`Random`** — `randInt / randFloat / randBool / choice / shuffle`;
  secure seed.

- **`DateTime`** — parse, format, `now()`, arithmetic; ISO 8601.

- **String interpolation** — `"Hello, {name}!"` syntax; `{expr:.2f}`
  format specs; `{/` escape.

- **`Arg`** — CLI argument parsing; `flag / option / positional / usage`.

---

## [0.3] — early 2026

- **Regex** — Thompson NFA + Laurikari TNFA; `r"pattern"` raw strings;
  `^/$` anchors; `{n,m}` quantifiers; `(?:...)` non-capturing groups;
  `\b` word boundary; named captures; flags `i/s/m`.

- **HTTP server** — `Http.serve(port, handler)` first version.

- **`Path`** — `join / dirname / basename / ext / isAbsolute`.

- **`File`** — `read / write / append / exists / delete / lines`.

- **`Json`** — `Json.parse / stringify / get / set / object / array`;
  first version.

---

## [0.2] — early 2026

- **JSON stdlib** — see 0.3 (first landed here).

- **`UDP` hostname fix** — DNS resolution for `Udp.send`.

- **String methods** — `padLeft / padRight / center` with fill-char.

---

## [0.1] — early 2026

Initial public language. Compiles `.zbr` source to native executables via
Zig. Features present at 0.1:

- **Core syntax** — `def`, `var`, `if/else`, `for`, `while`, `return`,
  `class`, `struct`, `union`, `branch`, `interface`, `extend`, `namespace`.

- **Type system** — `int / float / bool / str / byte`; `List(T)`;
  `HashMap(K, V)`; optional `T?`; `throws` / `anyerror!T`; `nil`
  tracking.

- **Error model** — `throws / raise / try / catch` exceptions;
  `_error_ctx` message; richer than Zig error enums.

- **`print`** — built-in statement; `println`.

- **`Math`** — trig, `pow / log / exp`, rounding, `abs / min / max /
  clamp`.

- **`Gui` stub backend** — `Gui.run(title, w, h, cb)` 4-arg frame-callback
  form; ImGui backend for native rendering.

- **CLI parsing** — `Arg.parse()`.

- **`sys.run(cmd)`** — shell-out; `SysRunResult.output / exit_code`.
