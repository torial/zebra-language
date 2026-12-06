<!-- doc-status: historical -->
# Zebra Compiler — Bug Tracker (Open)

**Last bug number generated: BUG-921. Next new bug: BUG-922.** (BUG-804 reserved 2026-11-18 for Fable's V-route entry: an expression lambda with no declared return type passed to a `sig` parameter is emitted with no return type. BUG-805 WITHDRAWN as a duplicate of BUG-778: its shape is added there.)

> **Numbering correction 2026-08-05.** Two different bugs were both filed as
> BUG-260 by sessions working in parallel. The query-param one below was filed
> first (`5717d80`) and keeps the number; the C-dependency one was filed later
> (`fcd9c7c`) and is **renumbered BUG-261**. Commit `fcd9c7c`'s message still
> says "BUG-260" — that is the record of what was written at the time and is
> left alone; look for BUG-261 in the ledgers.
>
> No gate could see this: `doc_lint` D4 only checks that a cited BUG-NNN exists
> *somewhere*, so a duplicate satisfies it twice over.

> ### FILING PRACTICE — read this before adding an entry
>
> **1. Leave the workaround in the CALLING code, with the bug number beside it.**
> A bug report says what broke. A workaround comment says what the author did
> *instead* — and that is the measurable cost of the defect, in a form nothing else
> captures. Receipt (2026-08-26): three entries in `C:/Projects/tinylm`'s Zebra sources
> — BUG-311, BUG-312 and one unfiled quirk — recorded that the author could not return a
> tuple of containers, could not share a generic `matvec` helper, and could not put
> functions in a class. Reading those three comments established in minutes that the
> code's whole shape was dictated by our defects rather than chosen, which no amount of
> reading the ledger would have shown. Prefer `# BUG-NNN: <what I had to do instead>`
> next to the distorted code.
>
> **2. A workaround also dates the defect's cost.** When the bug is fixed, the comment
> is the test: remove the workaround and see whether the natural form now works. Without
> it nobody knows which code was bent, so nobody straightens it and the tax is paid
> forever.
>
> **3. Reproduce before filing, and say so if you could not.** The same session tried to
> file that third quirk and *could not reproduce it* — top-level `def` and `static def`
> both mutated a list parameter correctly, nested `List(List(float))` included. It was
> NOT filed. An unreproducible entry costs a future reader more than a missing one, and
> "I could not reproduce this, here is exactly what I tried" is a legitimate thing to
> write in the ledger.
>
> **4. Measure both build modes for anything touching memory or arithmetic.** Every gate
> here builds Debug. BUG-313 is invisible in Debug and silently fabricates a value in
> `--release`; BUG-228 shipped Debug binaries from `--release` for four days under 19
> green gates. If an entry claims a safety property, it must say which mode it was
> measured in.

---

### BUG-921: a mixin's method called BARE from a method of the class that adds it is "undefined name"

- **Status:** OPEN (found 2026-12-05 updating the book's chapter 9 against 0.9.0; the book has
  carried it as a workaround since 2026-09, unfiled).
- **Repro** (`C:/Projects/.zebra-tmp/book/m1.zbr`): `mixin Cacheable` with `cache_get` / `cache_set`,
  `mixin Loggable` with `log`; `class UserService adds Loggable, Cacheable` whose `lookup` calls
  `cache_get(id)` and `log(...)` bare. `-c` refuses: "undefined name: 'cache_get'" (20:19) and
  "undefined name: 'log'" (23:9). With `this.` on each call (`m2.zbr`) it runs: a miss, then a hit.
  An outside caller (`svc.cache_get(...)`) resolves either way.
- **Expected:** a mixin's members are the class's own ("as if declared on C directly", the book and
  QUICKSTART), so a bare call resolves as a bare call to one of the class's own methods does.
- **Control when fixing:** the repro runs and prints the same as `m2.zbr`; a bare call to a name
  that is neither the class's nor an added mixin's is still "undefined name".

### BUG-920: a lambda passed inline to a GENERIC class's constructor passes `-c` and fails inside zig

- **Status:** OPEN (found 2026-12-05 rewriting the book's chapter 13 ValidatedBox solution).
- **Repro** (`C:/Projects/.zebra-tmp/book/p5.zbr`): `class GenBox(T)` with `var validator: def(T): bool`
  and `cue init(validator: def(T): bool)`; `GenBox(int)(def(x: int): bool = x > 0)`. `-c` passes; the
  build fails "p5.zbr:22: error: expected type 'zebra_rt._ZbrFn(fn (i64) bool)', found
  'fn (i64) bool'". The same class without the type parameter (`IntBox`, same file) builds and runs,
  and so does the generic one when the lambda is first bound to a typed local
  (`var v: def(int): bool = def(...) ...`, `p3.zbr`): the argument conversion that wraps a lambda in
  `_ZbrFn` is not applied to a generic class's constructor arguments.
- **Control when fixing:** `p5.zbr` prints `true` twice; `p3.zbr` unchanged.

### BUG-919: QUICKSTART documents `extend str is Printable`, and the parser reads nothing after `extend`'s type name

- **Status:** OPEN -- a DECISION as much as a bug (implement it, or take it out of QUICKSTART).
  Found 2026-12-05: the book's chapter 10b repeated QUICKSTART's claim.
- **Repro** (`C:/Projects/.zebra-tmp/book/e1.zbr`): `interface Printable` with `show(): str`, then
  `extend str is Printable` with a `show` body. `-c`: "e1.zbr:4:12: error: extend 'str' must have a
  body" -- `parseExtendDecl` (selfhost/Parser.zbr) eats the type name and expects the indented body,
  so `is Printable` reads as junk and the body is never reached. Without `is Printable` (`e2.zbr`) it
  builds. QUICKSTART's `extend` section says "`extend` can also implement an interface or include a
  mixin" and shows this exact block; it came in with 4953c60 (the bootstrap era) and no fixture has
  ever compiled it.
- **At least:** the message should name the clause ("`extend` takes no `is` / `adds` clause") rather
  than "must have a body", whichever way the decision goes.
- **The book** (chapter 10b) now says `extend` adds methods only, as of 0.9.0.

### BUG-918: a def that can fall off its end without `return` passes `-c` and `zebra diagnostics`; only a build reports it

- **Status:** OPEN (found 2026-12-05 by Opus checking QUICKSTART §1.5's table for the website;
  dev compiler `1.0.0-dev`, `aeeb3e7`).
- **Repro:** `def f(n: int): int` whose body is `if n > 0` / `return 1` / `else if n < 0` /
  `return -1`, called from `main`. `zebra -c` exits 0; `zebra diagnostics` prints `[]`; a build
  fails `q_noret.zbr:1: error: this def is declared to return int but can reach the end of its
  body without a `return` -- every path needs one` (line, no column).
- **Cause:** it is not a front-end check. The message is Zig's "function with non-void return
  type implicitly returns", rewritten by `remapZigErrors` (main.zbr, BUG-410/568). So the editor
  never shows it, and QUICKSTART §1.5 lists it among the "loud" errors that `-c` does not raise.
- **Control when fixing:** the repro refused by `-c` and listed by `zebra diagnostics` at the
  def; a chain ending in `else` with a `return` in every arm, a body ending in `raise`, and a
  `while true` with no `break` all still accepted.

### BUG-917: QUICKSTART §1.5's "Loud" table quotes messages the compiler no longer prints, and one row the compiler does not refuse

- **Status:** OPEN (doc; found 2026-12-05 by Opus while writing zebralang.org's Python page,
  checked row by row with `-c` on `aeeb3e7`).
- **Stale rows:** `1 if c else 2` quotes `expected ':', got 'else'`; the compiler now prints
  "there is no `a if c else b` in Zebra: the conditional expression is the call form
  `if(c, a, b)`". `elif` quotes `unexpected end of input while parsing an expression`; the
  compiler prints the BUG-915 message. `var x: int = None` quotes the int-cannot-hold-nil
  message; with `None` the compiler says "undefined name: 'None'" (the quoted message is what
  `= nil` gets).
- **Wrong rows:** `class Dog(Animal)` claims "Zebra has no class inheritance"; it is accepted
  (BUG-914). The missing-`return` row is raised by a build, not by `-c` (BUG-918).
- **Fix:** re-derive each row's quoted message from the compiler, and say which rows are
  front-end (`-c`) errors and which appear only on a build.

### BUG-916: `zebra lsp` is not in `--help`, and so not in docs/SURFACE.md's command forms

- **Status:** OPEN (found 2026-12-05 by Opus listing 0.9.0's commands for the website; true on
  `v0.9.0_zig0.17` and on `aeeb3e7`).
- **Repro:** `zebra --help | grep -ci lsp` prints 0, while `zebra lsp` runs the server
  (`lsp-smoke` and `lsp-workspace` gate it). `surface_inventory.py` derives command forms from
  main.zbr's usage text, so the surface-freeze gate does not cover `lsp` either.
- **Control when fixing:** `--help` lists `zebra lsp`; `surface_inventory.py --write` adds it to
  SURFACE.md, and `--check` fails if the usage line is removed again.

### BUG-915: `elif` is refused with a message that does not mention `else if`

- **Status:** OPEN (found 2026-12-05 by Opus while writing zebralang.org's Python page).
- **Repro:** `if n == 1` / `print("one")` / `elif n == 2` / `print("two")`. `zebra -c`:
  ``zz_elif.zbr:5:10: error: `n` follows a complete statement on the same line -- one statement
  per line (is an operator or a comma missing before it?)``. `elif` is read as a name, so the
  error points at the condition and suggests a missing operator.
- **Wanted:** the shape QUICKSTART §1.5's other Python habits get, e.g. "there is no `elif` in
  Zebra: write `else if` (QUICKSTART §1.5)", at the `elif`. This is the habit a Python
  programmer hits first.
- **Control when fixing:** a variable named `elif` used as a value (`var elif = 1` / `print(elif)`)
  stays legal if it is legal today; the message fires only for `elif` at the start of a line
  after an `if` block.

### BUG-914: `class Dog(Animal)` is accepted as a GENERIC class whose type parameter is named `Animal`, shadowing the class

- **Status:** OPEN (found 2026-12-05 by Opus while writing zebralang.org's Python page).
- **Repro** (`C:/Projects/.zebra-tmp/site/bugs/zz_inherit.zbr`): `class Animal` with a field,
  then `class Dog(Animal)` with a field. `zebra -c` exits 0. Using it: `Dog()` is refused "`Dog`
  is a generic class: pass its type argument(s) first", and `d.name` "'Dog' has no field
  'name'". So the Python inheritance spelling is silently a different declaration, and the
  errors that follow never mention inheritance.
- **Parser.zbr:1792** already has the right message ("Zebra has no class inheritance: share
  behaviour with a mixin ... and get polymorphism from an interface") but it does not fire for
  this shape.
- **Fix:** a class's type parameter that names an existing type (a class, struct, interface,
  union, or a builtin) is refused with that message. A type parameter is a fresh name, so
  shadowing a type is never what was meant.
- **Control when fixing:** `class Box(T)` and `class Pair(K, V)` unchanged; `class Dog(Animal)`
  refused at the parameter with the inheritance message.

### BUG-913: `?` on a call to a builtin method that cannot fail passes `-c` and fails inside zig

- **Status:** OPEN (found 2026-12-05 by Opus writing the website's errors example).
- **Repro** (`C:/Projects/.zebra-tmp/site/bugs/zz_toint_q.zbr`): `var n = s.toInt()?`. `zebra -c`
  exits 0 and `zebra diagnostics` prints `[]`; `--check-full` and a build fail inside zig:
  `zz_toint_q.zbr:3: error: expected error union type, found 'i64'`.
- **The user-function case is already refused:** `def f(): int` and `f()?` gives "`f` cannot fail
  (it does not throw), so this `?` has nothing to handle: drop the `?`". The builtin receiver
  methods do not reach that check.
- **Control when fixing:** `s.toInt()?` refused with the same message; a builtin method that does
  throw still takes `?` (pick one from the dispatch's throwing set when writing the fixture).

### BUG-911: a `^T` field read through an `if ... as` binding of an optional struct is passed as the pointer -- passes `-c`

- **Status:** OPEN (found 2026-12-04 by Fable building the V route's `placeRoot`, which returns
  `ExprIndex?`; reproduced on c44984f's compiler).
- **Repro** (`C:/Projects/.zebra-tmp/b855/h6/probe/as_ptr_field.zbr`, 29 lines): `union Node` with `pair: ^Pair`, `struct Pair`
  with `left: ^Node`; `pick(n): Pair?`; `if pick(n) as q` then `val(q.left)` where `val(n: Node)`.
  `zebra -c` exits 0; the build fails inside zig: "as_ptr_field.zbr:29: error: expected type 'T',
  found '*T'". The field's `^Node` reaches the call as the pointer where the value is wanted.
- **Workaround:** bind the unwrapped value to a local of declared type first (`var q2: Pair = q`);
  the V route's emitter carries it at two sites, citing this number.
- **Control when fixing:** the repro prints 1; the same read through a local of declared type,
  and through a `branch ... on X as p` binding, unchanged.

### BUG-910: a method on a list or map element that grows the same container keeps a receiver into storage that has moved

- **Status:** OPEN (found 2026-12-04 by Fable, as the limit of BUG-889/890's in-place rule: the rule
  orders the arguments, not the method's own body).
- **Repro** (`C:/Projects/.zebra-tmp/b855/h6/probe/self_grow_test.zbr`): a method on `gl[0]` that adds fifty elements to `gl` (through
  a module var), then `.x = .x + d`. The V route prints "6 1 51" under tcc (both collectors), gcc
  and clang: the return value is right and the WRITE IS LOST -- it went to the buffer the list left.
  A defined answer would be "6 6 51". The Zig route, once BUG-889/890 made an element a place
  (2026-12-04), prints "-6148914691236517201 1 51" in Debug: the method READS the buffer the list
  freed (Debug fills it with 0xAA) and returns garbage, and its write is lost. Before that the Zig
  route refused the call inside zig ("expected type '*T', found '*const T'").
- **Agreed (both seats, 2026-12-04, pre-approved under Sean's standing rule):** not a defined
  answer but a named TRAP, on in every build mode like the overflow traps, one comparison per such
  call. After the method returns: for a list, `i < len` and the element's address is the one taken
  before, or panic "the list was grown or shrunk while a method ran on its element"; for a map,
  the key is looked up again and must be present at the same address, or panic "the map's entry
  moved or was removed while a method ran on it" (absent and moved may say so separately).
- **Residual, stated rather than claimed covered:** an insert or remove BEFORE index i that shifts
  the elements without moving the storage leaves the address equal while it now names another
  element; the check cannot see that.
- **DECIDED (both seats, 2026-12-05), replacing the check above:** trap when ANY holds after the
  method: the container's count changed; the element's address changed; the key is gone.
  Measured on the V route under the address alone: one `add` on a 3-element list from inside
  the method ran ("6 6 4") where fifty stopped, one key added to a 2-key map ran where two
  thousand stopped. Spare capacity is each route's own, so the same program could run on one
  route and stop on the other; the count gives one verdict on every route and allocator, at
  the price of refusing a growth that happened to be safe ("a program that only works
  because of spare capacity is correct by luck"). The address stays for a move the count
  cannot see (a key removed and another added). And a method that RAISES is checked too,
  before its error goes on: the trap wins over the error on both routes.
- **Order:** after BUG-889/890 land on both routes; V side first as its own commit (with the
  repro as a runfail fixture), the Zig side with the same messages.
- **Control when fixing:** the repro panics with the list message on both routes; a method on an
  element that adds to a DIFFERENT list, and one that grows the same list within its capacity
  (no move), run as before.
- **V route: done** (2026-12-05, Fable): `ZList.placed` / `ZMap.placed` in the runtime, called by
  every place helper after the method. A method that RAISES is checked too, before its error
  goes on (`... or { zplc_l.placed(i, p); return err }`): what it wrote before raising is as
  lost. v_check's `element-moved` row: a list grown by fifty, by one in room it had, its last
  element removed, emptied, a void method, a raising method, a map key removed, a map key
  added, each stopping with the message having printed nothing, and a control that leaves
  its containers in place (both collectors). The Zig half is open, and so is this entry.
- **For the Zig half:** the row's control stores into an element of a MODULE-level list and
  reaches a MODULE-level map's entry as a place, which the Zig route refuses inside zig today
  (BUG-912, open; the same at the previous pin). The control becomes a `compare` row when
  BUG-912 and the Zig half of this entry are both in.

### BUG-909: an instance field with no initializer that no `cue init` sets is read as undefined memory -- passes `-c`

- **Status:** OPEN (found 2026-12-04 building BUG-867: two new `str` fields of CodeGen, declared
  without a value and not set in its `cue init`, made the compiler segfault on every default --
  `_intern` hashing a slice of undefined bytes).
- **Repro** (`C:/Projects/.zebra-tmp/b846/leak/l3.zbr`): `class C` with `var name: str` and `var n: int`; `cue init()` sets only
  `.n`. `print(c.name.len)` passes `-c` and the program panics "integer does not fit in destination
  type" (a `str` field's length is undefined bytes). An `int` field read the same way prints
  whatever the bytes held (BUG-859's related note saw `-6148914691236517206` for a static).
- **Fix shape:** at `-c`, an instance field with no initializer must be assigned on every path of
  every `cue init` (or the class has none and its implicit constructor takes it), or it is refused
  at the field, naming it and both fixes (an initializer, or a line in the init). Measure the
  corpus and the compiler's own classes first.
- **Control when fixing:** the repro refused at its field; the same class with `var name: str = ""`
  runs; a field every init sets is unchanged.

### BUG-908: `for k, _ in m` (a discarded map value) passes `-c` and fails inside zig

- **Status:** OPEN (found 2026-12-04 building BUG-867: the compiler's own Resolver.zbr wrote
  `for sk, _ in seen`).
- **Repro** (`C:/Projects/.zebra-tmp/b846/leak/l1.zbr`): `for k, _ in m` over a `HashMap(str, int)` emits `const _ =
  _ent.value_ptr.*;` and zig refuses it ("'_' used as an identifier without @\"_\" syntax"). BUG-151
  fixed the same shape for `var _ = ...`; the loop binding was not covered.
- **Control when fixing:** the repro prints `2`; `for _, v in m` and a tuple loop with `_` build too.

### BUG-907: a method-level capture read inside a postfix catch within its own catch clause fails inside zig

- **Status:** OPEN (found 2026-12-03 by Fable's BUG-883 attack program, `C:/Projects/.zebra-tmp/b855/b883/`).
- **Shape** (Fable's reconstruction, not re-run; no file holds it): in `def wrapped`'s `catch |e|`
  clause (`C:/Projects/.zebra-tmp/b855/b883/a1/a1.zbr` lines 51-56), `var inner = word(0) catch |er| er + "/" + e` -- zig
  "use of undeclared identifier 'e'". Reproduce before working it.
- **Control when fixing:** the outer capture is readable there, and prints the outer message.

### BUG-906: a capture read inside a lambda in a catch fallback is refused by `-c`, or fails inside zig

- **Status:** OPEN (found 2026-12-03 by Fable's BUG-883 attack program, `C:/Projects/.zebra-tmp/b855/b883/`).
- **Repro** (`C:/Projects/.zebra-tmp/b855/b883/a1/a1.zbr` line 70): `var c = risky(0) catch |er| apply(def(n: int): int =
  n + er.message.len, 10)` passes `-c` and zig reports an unused function parameter; with `er.len`
  in the lambda, `-c` refuses ("cannot infer the type of `er`"). `a2/a2.zbr` is the program without it.
- **Control when fixing:** both spellings build and print the message length, as on the V route.

### BUG-905: a method-level `catch |e|` capture cannot be read as a string, and QUICKSTART §12 says `"${e}"` is the error's NAME

- **Status:** OPEN (found 2026-12-03 by Fable writing BUG-883's V fix).
- **Repro** (`C:/Projects/.zebra-tmp/b855/b883/r4`): `e.len` in a method-level `catch |e|` is refused by the checker
  ("cannot infer the type of `e`") while the postfix `catch |er| er.len` passes; QUICKSTART
  §12 says `"${e}"` prints the error's name where the Zig route prints the raised MESSAGE.
- **Control when fixing:** both forms read the message the same way; QUICKSTART says what prints.

### BUG-904: a postfix capture read as a string, with a LATER local of the same name in the def, fails inside zig

- **Status:** OPEN (found 2026-12-03 by Fable).
- **Repro** (`C:/Projects/.zebra-tmp/b855/b883/r5`): `catch |er| er.len` and later `var er = ...` -- passes `-c`, zig "type
  'anyerror' does not support field access".
- **Control when fixing:** the repro prints the message length.

### BUG-903: an outer capture's `.message` read inside an inner `catch |e2|` fallback fails inside zig

- **Status:** OPEN (found 2026-12-03 by Fable).
- **Repro** (`C:/Projects/.zebra-tmp/b855/b883/r1`): passes `-c`, zig "type 'anyerror' does not support field access".
- **Control when fixing:** the repro prints the outer message.

### BUG-902: an outer capture's message read AFTER an inner raise gives the INNER's message -- SILENT

- **Status:** OPEN (found 2026-12-03 by Fable).
- **Repro** (`C:/Projects/.zebra-tmp/b855/b883/r2` f1): `risky(-1) catch |err| (risky(0) catch 1) + err.message.len` is 4
  (1 + "abc") where it should be 9 (1 + "negative"). The message is read from a shared slot the
  inner raise overwrites. The V route binds it at the block's top and says 9.
- **Control when fixing:** 9 on both routes.

### BUG-901: five shapes pass `-c` and fail inside zig (or panic, or disagree with the V route)

- **Status:** OPEN (found 2026-12-03 by Fable attacking BUG-881's fix (054922b)). One entry for a set of small refusals the front end does not make;
  split each into its own number when it is picked up if the causes differ.
- **Shapes:** (a) `fs.set(i, pick(...))` on a List of `sig` values; (b) an int expression passed to
  a `float` parameter; (c) `const K: int = add(note(..), note(..))` at module level; (d) `static var
  count: int` with no initializer PANICS; (e) a float32 `.toFloat(...)` is `-c` exit 1 while
  `--target v` reports "nothing refused" -- the two consumers disagree (refusal-parity's subject).
- **Repros:** under `C:/Projects/.zebra-tmp/b855/adv6/` and `C:/Projects/.zebra-tmp/b855/adv7/`.
- **Control when fixing:** each either builds and prints the V route's answer, or is refused by `-c`
  at its line with a reason, the same on both routes.

### BUG-900: a class field default with an effect runs TWICE per construction on the Zig route -- SILENT

- **Status:** OPEN (found 2026-12-03 by Fable attacking BUG-881's fix (054922b)).
- **Repro** (find_10, c2_fieldinit under `C:/Projects/.zebra-tmp/b855/adv6/`, `adv7/`): a field default that logs runs twice
  for one `C()`.
- **Control when fixing:** once per construction, counted; a field given by the constructor's
  argument does not run its default at all.

### BUG-899: `gs.repeat(chgn(2))` / `gs.substring(chgn(0), 5)` read the receiver AFTER an argument that changes it -- SILENT

- **Status:** OPEN (found 2026-12-03 by Fable attacking BUG-881's fix (054922b)).
- **Repro** (a1 r7, r8): the receiver is a module var the argument reassigns; the Zig route reads
  the new value. Receiver first, left to right, as every other call.
- **Control when fixing:** the repro prints the old receiver's result.

### BUG-898: `[..].join(sep)` evaluates the separator BEFORE the list -- SILENT

- **Status:** OPEN (found 2026-12-03 by Fable attacking BUG-881's fix (054922b)).
- **Repro** (a3_hand h18): logs `cab` where left to right is `abc`.
- **Control when fixing:** `abc`.

### BUG-897: `s.repeat(n)` evaluates its receiver and its count once per repetition -- SILENT

- **Status:** OPEN (found 2026-12-03 by Fable attacking BUG-881's fix (054922b)).
- **Repro** (a3_hand h17): logs `acbcbcbcbc` where once each is `abc`.
- **Control when fixing:** each operand once; the result string unchanged.

### BUG-896: three V-route refusals found together: an indexed `for i, x in <List>`, `"x" * n`, a module var named `log`

- **Status:** OPEN (found 2026-12-03 by Fable attacking BUG-881's fix (054922b); V route; Fable's).
- **Repro** (find_8): `for i, x in <a List>` written as a map walk; `"x" * n`; a module var `log`
  beside `Math.*` (V "ambiguous call").
- **Control when fixing:** each prints what the Zig route prints.

### BUG-895: a three-tuple read by position fails in C on the V route

- **Status:** OPEN (found 2026-12-03 by Fable attacking BUG-881's fix (054922b); V route; Fable's).
- **Repro** (b2_stmts): tcc `field not found: f2` on ZTuple3.
- **Control when fixing:** the repro prints the Zig route's line.

### BUG-894: a struct built by named fields runs effectful arguments and effectful defaults in declaration order on V -- SILENT

- **Status:** OPEN (found 2026-12-03 by Fable attacking BUG-881's fix (054922b); V route; Fable's).
- **Repro:** logs `mnopy` where the Zig route logs `ymnop`. The order to match is the Zig
  route's (BUG-881's rule: arguments in parameter order); note BUG-900 on the Zig side.
- **Control when fixing:** both routes log the same.

### BUG-893: a struct in a plain place used as a receiver, whose argument changes that struct, reads the changed value on V -- SILENT

- **Status:** OPEN (found 2026-12-03 by Fable attacking BUG-881's fix (054922b); V route; Fable's).
- **Control when fixing:** the V route prints the Zig route's line.

### BUG-892: a reference-typed name read to the LEFT of a call that REASSIGNS it reads the new value on V -- SILENT

- **Status:** OPEN (found 2026-12-03 by Fable attacking BUG-881's fix (054922b); V route; Fable's; next in its queue).
- **Repros** (find_4; a1_recvvol l1/l5/l6/t3): `cnt(gl, reset(0))`, `gl.at(reset(0))`,
  `gl[reset(0)]`, `cnt(.items, .swapItems(0))`.
- **Plan (Fable):** a kind "w" for a reference place some code assigns outside its initializer, so
  it is bound before a later effect like a read of changeable state.
- **Control when fixing:** each prints the Zig route's line.

### BUG-891: an index assignment `gl[0] = 5` to a MODULE-level List passes `-c` and fails inside zig

- **Status:** OPEN (found 2026-12-03 by Fable on 96f4c4c).
- **Repro** (`C:/Projects/.zebra-tmp/b855/adv5/z1/`): zig error in `_zbr_set` (`std.meta.Elem` on `*array_list.Aligned(i64,null)`).
  The V route prints 5; `gl.set(0, 5)` works on both routes, and a LOCAL list takes `xs[0] = 5`.
- **Control when fixing:** the repro prints 5 on the Zig route.

### BUG-888: a chained comparison whose last operand is a `bool` passes `-c` and fails inside zig

- **Status:** OPEN (found 2026-12-03 by Fable attacking BUG-869's fix (96f4c4c)).
- **Repro:** `note("a", 1) < 5 == (0 < n < 5)` -- zig "incompatible types: 'comptime_int' and
  'bool'". The checker does not type a chain's operands pairwise, so `int == bool` inside a chain
  reaches zig.
- **Control when fixing:** `-c` refuses the chain at the `==`, naming the two types; a chain of
  ints and a parenthesised bool compared with `==` to a bool are unchanged.

### BUG-887: a compound assignment evaluates its target's index (and the object it indexes) more than once -- SILENT, both routes

- **Status:** OPEN (found 2026-12-03 by Fable attacking BUG-869's fix (96f4c4c)). Both routes agree with each other, so no differential gate sees it.
- **Repro** (`C:/Projects/.zebra-tmp/b855/adv5/t76_twice/`): `xs[at(1)] += 5` calls `at()` twice; `box(b).xs[at(0)] += 7` calls
  `box()` twice and `at()` four times. A field target (`box(b).v += 4`) is read once.
- **Control when fixing:** each call in a compound target runs once (counted in the fixture), and
  the stored value is unchanged.

### BUG-885: a counted loop whose bound is a `uint` passes `-c` and fails inside zig

- **Status:** OPEN (found 2026-12-03 by Fable attacking BUG-869's fix (96f4c4c)).
- **Repro** (`C:/Projects/.zebra-tmp/b855/adv5/t71_uintfor/`): zig "expected type 'i64', found 'u64'". The V route prints `u1 6`.
- **Control when fixing:** the repro prints `u1 6` on the Zig route.

### BUG-884: a lambda whose expression is a lambda passes `-c` and fails inside zig

- **Status:** OPEN (found 2026-12-03 by Fable attacking BUG-869's fix (96f4c4c)).
- **Repro** (`C:/Projects/.zebra-tmp/b855/adv5/t70_curry/`): zig "expected type '_ZbrFn(fn (i64) i64)', found ...call__struct".
  The V route prints `m7 34 56`.
- **Control when fixing:** the repro prints `m7 34 56` on the Zig route.

### BUG-880: tuple `==` is refused inside zig on the Zig route

- **Status:** OPEN (found 2026-12-02 by Fable on 822e050, re-run that day, while probing BUG-807's type letters).
- **Repro:** two `(int, str)` tuples compared with `==` -- zig "operator == not allowed for type
  'struct { A, B }'". Either a front-end refusal by name or an element-wise comparison; the
  equality row (BUG-789) is the place to decide which.
- **Control when fixing:** equal and unequal tuples print the right answers, or the refusal names `==`.

### BUG-879: tuples on the V route print as V structs, and `List((A, B))` is refused

- **Status:** OPEN (found 2026-12-02 by Fable on 822e050, re-run that day; V route; Fable's to fix).
- **Repro:** `print(t)` of a tuple prints V's struct text, not the Zig route's tuple text; a
  `List((A, B))` is refused as "a type argument the subset does not spell".
- **Control when fixing:** both routes print a tuple the same way; a list of tuples builds.

### BUG-878: a bare call `hook(1)` in a method, with a fn-typed FIELD `hook` and a module def `hook`, means different things on the two routes

- **Status:** OPEN (found 2026-12-02 by Fable on 822e050, re-run that day).
- **Ruling (Sean, 2026-12-03):** the FIELD. "Nearness from a scope acts as implicit shadowing":
  the class body is nearer than the module, so a member shadows a module name of the same spelling.
- **Repro** (`C:/Projects/.zebra-tmp/b855/adv4/t54d_fieldctl/`): the V route calls the module's def (prints 1001); the Zig
  route takes the field and fails inside zig ("not a function").
- **So:** the Zig route owes a call through the field; the V route a different lookup order (Fable's).
- **Control when fixing:** the repro prints the field's answer on both routes; a method with no such
  field still calls the module def.

### BUG-877: a module-qualified call `lib.viaTri()` beside a caller parameter named like a def of that module fails on both routes

- **Status:** OPEN (found 2026-12-02 by Fable on 822e050, re-run that day).
- **Repro** (`C:/Projects/.zebra-tmp/b855/adv4/t55_modcall/`): zig "use of undeclared identifier 't55_lib2'"; V "ambiguous
  call". A qualified call must not be resolved through the caller's locals.
- **Control when fixing:** the repro prints its value on both routes.

### BUG-876: a bare method call inside a block lambda fails on both routes

- **Status:** OPEN (found 2026-12-02 by Fable on 822e050, re-run that day).
- **Repro** (`C:/Projects/.zebra-tmp/b855/adv4/t02d_barelam/`): a method declares a block lambda that calls a sibling method
  bare. Zig: '"self" not accessible from inner function'; V: 'must be explicitly listed as inherited
  variable'. Either the lambda captures `this` (as a `.field` read inside one already must) or the
  front end refuses it by name.
- **Control when fixing:** the repro prints its value, or is refused at the call with a reason.

### BUG-875: a reference temporary in a module-level or static initializer lands outside any function on the V route

- **Status:** OPEN (found 2026-12-02 by Fable on 822e050, re-run that day; V route; Fable's to fix).
- **Repro** (`C:/Projects/.zebra-tmp/b855/adv4/t32_ginit/`): the Zig route prints `ginit 13 23 33 43 4`; V fails to build.
- **Control when fixing:** both routes print the Zig line.

### BUG-874: a default of a `sig`-typed parameter is not filled at a call through the value; a method name two types declare with different parameter names drops its default

- **Status:** OPEN (found 2026-12-02 by Fable on 822e050, re-run that day).
- **Repros:** `C:/Projects/.zebra-tmp/b855/adv3/e_sig/` -- V "expected 2 arguments, but got 1"; the Zig route does not build
  the file either ("pointless discard of local constant" at its line 15), so neither route is a
  control yet. Second shape: a method name two types declare with different PARAMETER NAMES is
  called by position and its default is not filled (V route).
- **Note:** whether a `sig` may carry a default at all is a language question; refusing it by name
  at the `sig` is a fix too.
- **Control when fixing:** the repro prints its value on both routes, or the `sig` default is refused.

### BUG-873: an argument binding a temporary inside an expression-bodied lambda is hoisted out of the closure; a lambda parameter's default naming a caller local is not captured

- **Status:** OPEN -- the SECOND half only. The first half (V only: the temporary's line outside
  the closure) was fixed 2026-12-03 with BUG-869, whose fixture holds it (`l1`, `l2`, `l4`, `m6`).
  Found 2026-12-02 by Fable on 822e050. The second half is both routes.
- **Repros:** `C:/Projects/.zebra-tmp/b855/z_lam_tmp.zbr` (V: the temp's line lands outside the lambda);
  `C:/Projects/.zebra-tmp/b855/adv4/t56c_lamnest/` -- a lambda's own parameter default naming a caller local, called from
  inside another lambda, is not captured: the Zig route fails inside `zebra_rt.zig` ("expected 1
  argument(s), found 0"). The second half is BUG-867's subject (where a default is resolved) reached
  through a lambda.
- **Control when fixing:** both repros print their values on both routes.

### BUG-872: a binder that is not a `var` (loop variable, `if x as y`, arm binding) named like a module var is not renamed on the V route

- **Status:** OPEN (found 2026-12-02 by Fable on 822e050, re-run that day; V route; Fable's to fix).
- **Repros:** `C:/Projects/.zebra-tmp/b855/adv3/a_arm/`, `a_forin/`, `a_fornum/`, `a_ifas/` -- V "variable shadows a global
  variable". A `var` of the same name is renamed already.
- **Control when fixing:** the four print what the Zig route prints.

### BUG-871: a name bound a second time in a sibling block keeps the first binding's type on the V route -- SILENT

- **Status:** OPEN (found 2026-12-02 by Fable on 822e050, re-run that day; V route; Fable's to fix). Silent: a wrong value, exit 0.
- **Repros:** `C:/Projects/.zebra-tmp/b855/adv4/t44_stale/`, `t44b_stalefor/`, `t44c_staleas/`.
- **Control when fixing:** each prints what the Zig route prints.

### BUG-870: a lambda local that shadows a def is typed by the def's return on the V route -- SILENT

- **Status:** OPEN (found 2026-12-02 by Fable on 822e050, re-run that day; V route; Fable's to fix). Silent.
- **Repro** (`C:/Projects/.zebra-tmp/b855/adv4/t29_lamret/`): Dog's `grow()` is filled with Cat's default.
- **Related:** BUG-858 (the Zig route's closure state leaking across functions) -- a different
  table, the same lesson: a local is a fact about one scope.
- **Control when fixing:** the repro prints what the Zig route prints.

### BUG-867: a default argument is evaluated in the CALLER's scope on the Zig route

- **Status:** OPEN, PARTLY FIXED 2026-12-04 (found 2026-12-02 by Fable writing the V route's namespaces (efe4977), reproduced on that compiler, whose Zig route is 0164f2c's). The V route's half is Fable's 822e050 (declaration scope; cases 1, 2 and 4 refused as not yet supported there, 3 refused).
- **Done 2026-12-04 (Zig route and front end):**
  - every def's defaults (top-level, method, init, namespace) are RESOLVED where the def is
    declared, before any call: a name declared nowhere there is "undefined name" at the default;
    case 3 (a later parameter or the parameter itself) is refused by name; case 2 (an earlier
    parameter) is refused as "not yet supported" on both routes until both build it;
  - a TOP-LEVEL def's default that reads a name or makes a call is computed by a getter emitted
    beside the def (`_zbr_dflt_<def>__<param>`), called where the argument is left out, through the
    def's module alias from another module -- so a caller's local, field or parameter of the name no
    longer stands in for it (the original repro prints 100). Literal defaults are inlined as before.
  - fixtures: `test/bug867_default_decl_scope_test.zbr` (+ `_lib`), four `test/fail_fixtures/bug867_*`;
    `tools/v_check.sh`'s six `ds_*` front-end rows (red-checked against 8848f28's compiler: all six).
- **Still open:** a METHOD's, an INIT's or a NAMESPACE def's default that reads a name is still
  emitted at the call site, so case 1 (`def grow(by: int = step)` called from another class with a
  `step`) and the caller-local shape through a method still read the caller's name, and a caller's
  same-named local consumed only by the inline default fails inside zig ("pointless discard of local
  constant"; `C:/Projects/.zebra-tmp/b846/seg/m1.zbr`). The getter there needs the receiver, read
  once and in order (BUG-881's rule). Case 4 (field initializers) is untouched. Case 2 needs the
  getter to take the earlier parameters (agreed with Fable: lifted on both routes in one hash).
- **Ruling (Sean, 2026-12-02):** a default is part of the function's signature and is resolved
  where the function is DECLARED, never in the caller. Four further cases, decided the same day:
  1. a default may read a field of the RECEIVER (`def bump(by: int = .step)`): the callee's
     receiver, whoever calls;
  2. a default may read an EARLIER parameter (`def f(a: int, b: int = a)`);
  3. a default naming a LATER parameter, or its own (`def f(w: int = scale, scale: int = 5)`,
     `def f(a: int = a)`), is REFUSED by name -- never the outer name in its place;
  4. a field initializer may read an EARLIER sibling field (`var h: int = w` after `w`); a later
     one is refused, as 3.
- **Repro** (`C:/Projects/.zebra-tmp/b855/z_default_scope2.zbr`): module `var scale = 100`, `def byScale(w: int = scale)`,
  `main` with a local `var scale = 7` calls `byScale()` -- prints 7 (should be 100). With the
  caller a method of a class with a field `scale` (`C:/Projects/.zebra-tmp/b855/z_default_scope.zbr`), the Zig route fails
  inside zig ("pointless discard of function parameter"). Case 4 today fails inside zig ("unable
  to resolve comptime value", `C:/Projects/.zebra-tmp/b855/adv4/t35b_fieldparam/`).
- **Why:** the default expression is emitted at the call site, by the caller's emitter.
- **The checker half** (Fable's (r), `C:/Projects/.zebra-tmp/b855/adv3/b_undef/`): `-c` accepts a default that names
  NOTHING in the declaration's scope (`def f(b: int = zz)`); the Zig route then reads the caller's
  local `zz`, and with no such local fails inside zig ("use of undeclared identifier"). Resolving
  defaults where they are declared refuses it at the default.
- **Oracle** (Fable's (t)): the `default-scope` row of `tools/v_check.sh` -- sixteen hand-worked
  lines; its line says what the Zig route does today. The (3)-cases are `ds_later` / `ds_selfp` /
  `ds_fieldlater` there. Move them into a Zig fixture with the fix.
- **Control when fixing:** both repros print 100; cases 1, 2, 4 build and print the ruled values;
  3 is refused at the default with the same words as the V route.

### BUG-866: a field read off a struct built in place in an argument, `print(Pt(5).w)`, fails inside zig

- **Status:** OPEN (found 2026-12-02 by Fable writing the V route's namespaces (efe4977), reproduced on that compiler, whose Zig route is 0164f2c's, while writing BUG-807's fixture).
- **Repro** (`C:/Projects/.zebra-tmp/b855/z_ctor_field.zbr`): `struct Pt` with `var w: int`; `print(Pt(5).w)` -- zig
  "expected ',' after initializer". The V route prints 5.
- **Related:** CLAUDE.md's language notes say expression-position chains on struct temporaries
  are not materialized; a field READ is the case to cover first.
- **Control when fixing:** the repro prints 5; `var p = Pt(5)` then `p.w` unchanged.

### BUG-865: a module var of a `sig` type called bare fails inside zig

- **Status:** OPEN (found 2026-12-02 by Fable writing the V route's namespaces (efe4977), reproduced on that compiler, whose Zig route is 0164f2c's).
- **Repro** (`C:/Projects/.zebra-tmp/b855/adv2/r2_varcall0.zbr`): `sig IntFn(x: int): int`, `def twice`, module
  `var pick: IntFn = twice`, `print("${pick(3)}")` -- zig "type '_ZbrFn(...)' not a function".
  A LOCAL of a sig type called bare works (it goes through `_zbr_invoke`).
- **Control when fixing:** the repro prints 6.

### BUG-864: a loop variable or lambda parameter named like a lowercase namespace fails inside zig

- **Status:** OPEN (found 2026-12-02 by Fable writing the V route's namespaces (efe4977), reproduced on that compiler, whose Zig route is 0164f2c's).
- **Repro** (`C:/Projects/.zebra-tmp/b855/adv/adv_lower.zbr`): `namespace stats` beside `class Stats`; `for stats in xs`
  and `def(stats: Stats)` -- zig "capture shadows declaration of 'stats'". BUG-852's reserved
  spelling covers members of the ENCLOSING container, not a top-level namespace's name.
- **Control when fixing:** the repro prints its three lines; `stats.mean()` outside the loop still
  calls the namespace.

### BUG-863: a module's own `var count`, read in that module, resolves to ANOTHER module's `def count`

- **Status:** OPEN (found 2026-12-02 by Fable writing the V route's namespaces (efe4977), reproduced on that compiler, whose Zig route is 0164f2c's).
- **Repro** (`C:/Projects/.zebra-tmp/b855/adv2/r2_zig_varfn/` -- three files): `lc` declares `def count()`, `ld` declares
  `var count: int = 9` and `var twice: int = count * 2`; the main file uses both. `-c` refuses
  `ld`'s own read: "`count` is a function -- to use its result, call it". A module's names are
  looked up in another module's table.
- **Control when fixing:** the main file prints `6 18 13 3 9`.

### BUG-862: the checker types a namespace's members against TOP-LEVEL declarations of the same name

- **Status:** OPEN (found 2026-12-02 by Fable writing the V route's namespaces (efe4977), reproduced on that compiler, whose Zig route is 0164f2c's). Beside BUG-854 (namespace bodies are not checked at all); fix
  together.
- **Repros:**
  - (a) `C:/Projects/.zebra-tmp/b855/z_ns_type_shadow.zbr`: top-level `struct Pt` (x) and `namespace Geo` with its own
    `struct Pt` (x, y); `Geo.origin()` returns `Pt(0, 0)`. `-c` reads the TOP-LEVEL type: "'Pt'
    has no field 'y'". `C:/Projects/.zebra-tmp/b855/ns_clash_type.zbr` (no `.y`) fails inside zig ("expected field
    initializer"). The V route refuses the shape by name; the Zig route's answer is BUG-853's
    rule (the namespace's own type, bare inside it).
  - (b) `C:/Projects/.zebra-tmp/b855/adv/adv_iface.zbr`: a namespaced class implementing a TOP-LEVEL interface -- `-c`:
    "type mismatch: expected Named, found Cat (which does not implement Named)".
- **Control when fixing:** both repros build; (a) prints `1`.

### BUG-861: a namespace's types and defs reached BY PATH fail on the Zig route

- **Status:** OPEN (found 2026-12-02 by Fable writing the V route's namespaces (efe4977), reproduced on that compiler, whose Zig route is 0164f2c's). Every repro passes `-c` and fails inside zig; the V route builds
  every one. Not yet diagnosed -- filed as one entry because each is a `Ns.X` (or `Ns.X.Y`) path
  the Zig emitter does not resolve to the member BUG-853 made a scope; split it if the causes
  turn out separate.
- **Repros** (all under `C:/Projects/.zebra-tmp/b855/`):
  - (a) `z_ns_iface.zbr` -- an interface in a namespace + `implements`: "use of undeclared
    identifier 'Shape'" (V prints 4).
  - (b) `z_ns_enum.zbr` -- `Geo.Color.green`: "struct 'Geo' has no member named 'Color'".
  - (c) `z_ns_static.zbr` -- `Geo.Sq.howMany()` / `Geo.Sq.made`: "struct 'Geo' has no member
    named 'Sq'" (V prints 1, 1).
  - (d) `z_ns_pt.zbr` -- `Geo.Pt(1, 2)` on a two-field struct: "type 'Geo.Pt' does not support
    array initialization syntax"; `List(Geo.Pt)()`: "no member named 'Pt'" (V prints 3, 7, 3).
  - (e) `z_ns_default.zbr` -- a namespace def with a defaulted parameter, called without it:
    "expected 1 argument(s), found 0" (and its default must read the namespace's `scale`, per
    BUG-867's ruling).
  - (f) `z_ns_all.zbr` -- a def named `all` three namespaces deep, called by path: "expected 1
    argument(s), found 0" -- read as the builtin. Two deep works.
  - (g) `adv/adv_nsmain.zbr` -- a namespace def named `main`: "expected 1 argument(s), found 0" at
    the program's own `main` (the V route refuses the def by name).
  - (h) `adv2/r2_dotblock.zbr` -- `namespace Outer` beside `namespace Outer.Inner`: "duplicate
    struct member name".
  - (i) `adv2/r2_zig_ambig.zbr` -- a module var `inner` beside a child `namespace inner`:
    "ambiguous reference".
- **Control when fixing:** each repro prints what the V route prints; Fable's v_check namespace row
  holds (a)-(e) against hand-written lines with a branch that switches to the Zig run as the
  control the day it builds -- move those into the fixture then.

### BUG-859: a `static var` initializer that reads a sibling static bare reads a same-named MODULE var instead

- **Status:** OPEN (found 2026-12-02 by Fable, writing BUG-856's V-route fixture).
- **Repro** (`C:/Projects/.zebra-tmp/b855/z_static_init.zbr`):
  ```zebra
  var n: int = 900

  class Reg
      static var n: int = 3
      static var twice: int = n * 2

      static def bare(): int
          return n

  def main()
      print("twice ${Reg.twice}  bare ${Reg.bare()}  module ${n}")
  ```
  Zig route prints `twice 1800  bare 3  module 900`: the initializer reads the module's `n`,
  every method body of the same class reads the static's. One name, two answers in one class.
  The V route prints `twice 6  bare 3`.
- **Ruling (Sean, 2026-12-02):** the static's. A class body is a nearer scope than the module,
  as it already is in every method body.
- **Related:** Fable's `adv/adv_initorder2.zbr` -- a computed static initializer in a NAMESPACED
  class reads undefined memory on the Zig route (prints `-6148914691236517206`, exit 0). Same
  subject (where and when a static initializer is evaluated); check it with this fix.
- **Control when fixing:** the repro prints `twice 6  bare 3  module 900`; a static initializer
  that names `Reg.n` and one that names the module var through a module alias are unchanged.

### BUG-860: a `static var` initializer `make() + Reg.base` (a bare static call in an operand) is refused on the Zig route

- **Status:** OPEN (found 2026-12-02 by Fable, beside BUG-859).
- **Repro** (`C:/Projects/.zebra-tmp/b855/z_static_init2.zbr`):
  ```zebra
  class Reg
      static var base: int = 4
      static var made: int = make() + Reg.base

      static def make(): int
          return 500

  def main()
      print("made ${Reg.made}")
  ```
  `zebra` refuses at 7:28: "cannot infer the type of the result of `make(...)`, an operand of
  `+`". `make()` alone as the initializer builds; the same sum inside a method builds. The V
  route prints `made 504`.
- **Likely cause:** the initializer is typed outside its class's scope, so the bare `make` does
  not resolve to the class's static def. If so it is BUG-859's root; fix them together.
- **Control when fixing:** the repro prints `made 504`.

### BUG-854: the checker never checks a namespace's bodies -- a type error inside one passes `-c` and `zebra diagnostics`

- **Status:** OPEN (found 2026-12-01 while fixing BUG-853).
- **Repro:**
  ```zebra
  namespace Geo
      def area(w: int): int
          var s: str = w          # -c: accepted; diagnostics: []
          return w * 2

  def main()
      print(Geo.area(3))
  ```
  The build then fails inside zig. A class declared in a namespace is the same: an undefined
  name in its method passed `-c` and was reported after emitting, by codegen ("cannot infer the
  type of `nosuchname`") -- BUG-853 moved that one to the resolver; type errors are still unseen.
- **Why:** `checkDecl` (TypeChecker.zbr) has arms for classes, structs, mixins, methods and vars,
  and none for `Decl.namespace_`, so nothing inside a namespace reaches the statement checks.
  Every front-end refusal is therefore missing there -- on the Zig route the user meets zig's
  message about the generated file, and on the V route nothing may refuse at all.
- **Fixing it needs:** a namespace arm that checks each inner declaration with the namespace's
  members typed in scope (its vars, its functions' signatures, its types -- the names BUG-853
  made resolvable bare), so a bare `scale` or `area(w)` is not "cannot infer". Measure the
  new refusals over this repo, zebra-ide and the GameEngine before landing: no namespace body
  has ever been checked, so the corpus may hold errors nothing reported.
- **Control when fixing:** the repro above refused at its line under `-c` and `diagnostics`;
  `test/bug853_namespace_scope_test.zbr` still clean (bare and qualified members typed).

---

### BUG-820: a method named `std` makes the emitted `std` ambiguous inside its class
- **Status:** OPEN (filed 2026-11-28; found by Fable building zebra-sci -- NumPy's `a.std()` -- and
  narrowed here)
- **Repro:** `class A` with `var v: float = 4.0`, `def std(): float` / `return Math.sqrt(this.v)`;
  `a.std()`. `-c` exits 0; zig: "ambiguous reference", reported at the line of `Math.sqrt`. A method
  `std` in a class whose code emits nothing through `std.` builds fine, and a top-level `def std`
  did NOT reproduce, so the collision is the method declaration against the file's
  `const std = @import("std")` inside the struct's scope.
- **Fix shape:** emit runtime references inside a struct through a name no user member can take
  (e.g. `@import("std")` bound once as `_zbr_std`, or the method name mangled when it is `std`), not
  a checker refusal: `std` is a reasonable method name for a numeric library.
- **Control when fixing:** the repro prints 2.0; a class without a `std` member emits unchanged.

---

### BUG-819: a defaulted parameter is not filled when the receiver's type is written through its module
- **Status:** OPEN (filed 2026-11-28; found by Fable building zebra-sci, reproduced on fe5a48c)
- **Repro:** `pm.zbr` declares `class NDArray` with `def item(i: int? = nil, j: int? = nil): int`;
  the program does `use pm`, `var a = pm.NDArray()`, `var t: pm.NDArray = a`, `t.item(0)`. `-c`
  exits 0; zig: "member function expected 2 argument(s), found 1". With `use pm exposing NDArray`
  and `var t: NDArray` it builds: the default fill finds the method's signature for a bare type
  name and not for a qualified one.
- **Fix shape:** resolve a `mod.Type` annotation to the same dep type the bare name reaches before
  the call's defaults are filled (and check the other per-type lookups -- throws, return type --
  for the same qualified-name gap).
- **Control when fixing:** the repro prints 5; a missing required argument through `pm.NDArray` is
  still refused.

---

### BUG-818: a namespace inside a module is not reachable through the module's name
- **Status:** OPEN (filed 2026-11-28; found by Fable building zebra-sci, reproduced on fe5a48c)
- **Repro:** `pm.zbr` holds `namespace linalg` with `def norm(x: int): int`; the program does
  `use pm` then `pm.linalg.norm(3)`. `-c` exits 0; zig: "root source file struct 'pm' has no member
  named 'linalg'". `use pm exposing linalg` then `linalg.norm(3)` works.
- **Fix shape:** either emit the namespace so the qualified path reaches it, or refuse
  `pm.linalg` in the checker naming `exposing linalg`. Emitting is the one a Python port wants
  (`np.linalg.norm`).
- **Control when fixing:** the repro prints 6; `pm.nope.norm(3)` is refused by name.

---

### BUG-838: `if iface is C as c` and `branch iface` / `on C as c` pass `-c` and fail inside zig
- **Status:** OPEN (filed 2026-11-29; found writing `struct S implements I`, but the shape is a class's)
- **Repro:** `interface Shape` / `def area(): float`; `class Circle implements Shape`;
  `var s: Shape = Circle(1.0)`, then `if s is Circle as c` / `print(c.r)`. `-c` exits 0; zig: "expected
  optional type, found 'Shape'" -- the binding is emitted as an optional unwrap (`if (s) |c|`). The
  same program with `branch s` / `on Circle as cc` emits `switch (_zbr_val(s))` with a `.Circle` arm.
- **What works:** `s is Circle` as a bool (it reads the type tag through `.ptr`).
- **Fix shape:** either downcast (`c` bound to the `*Circle` behind `.ptr` when the tag matches; for a
  struct the box's `.v`, a copy) or refuse both forms at the `as` with the bool form named. A downcast
  is a language decision -- ask Sean which.
- **Control when fixing:** both repros either run or are refused by `-c` and `zebra diagnostics`;
  `s is Circle` stays a bool.

---

### BUG-816: a type from a `use`d module that is not exposed, named bare, passes `-c` and fails inside zig
- **Status:** OPEN (filed 2026-11-26; found writing BUG-778 step 3 -- the compiler's own
  TypeChecker.zbr named `ExprOptChain`, which its `use Ast exposing ...` list does not hold, and the
  front end let it through to zig)
- **Repro:** `zzmod.zbr` declares `struct Pt` and `struct Other`; `use zzmod exposing Pt, mk` (or a
  plain `use zzmod`), then `def show(o: Other): int`. `-c` exits 0 and `zebra diagnostics` answers
  `[]`; a build fails inside zig, "use of undeclared identifier 'Other'", with a line and no column.
  A name declared NOWHERE is refused at the annotation ("unknown type 'Nope': not declared here, in a
  `use`d module, or as a type parameter in scope") -- the check counts any type a used module
  declares, exposed or not.
- **Fix shape:** at the annotation, refuse a bare type name that only a used module declares and
  this file does not take with `exposing`, naming the module and both fixes (add it to the
  `exposing` list, or qualify it if qualified type names are accepted there). Measure `-c` over the
  corpus first: a file that relies on the leniency today does not build, so nothing should move but
  fixtures -- but a GUI or generated-code path may name runtime types bare.
- **Control when fixing:** the repro refused at 3:13 by `-c` and `zebra diagnostics`; the same file
  with `exposing Pt, Other, mk` builds and runs; an undeclared name keeps its message.
- **Struck again 2026-12-01 (BUG-853):** the compiler's own Resolver.zbr named `PNamespace` in a
  parameter without taking it from `use Parser exposing ...`; `-c` passed and the regeneration
  stopped inside zig ("use of undeclared identifier 'PNamespace'").
- **Struck a third time 2026-12-04 (BUG-867):** Resolver.zbr named `PCall` in a new helper's
  parameter without exposing it; `-c` passed and the regeneration stopped inside zig. Repro with a
  struct: `C:/Projects/.zebra-tmp/b846/leak/l2/`.

---

### BUG-814: a throwing method reached through a type alias or an `extend` is not resolved
- **Status:** OPEN (filed 2026-11-26; found red-checking BUG-778 step 2b)
- **Repro (alias):** `class R` with `def risky(k: int): int throws`; `type RA = R`;
  `def viaAlias(r: RA, k: int): int` / `return r.risky(k)`. `-c` exits 0; zig: `expected
  type 'i64', found 'anyerror!i64'`, line only. With a method-level `catch` added, `-c`
  refuses it as "nothing in the body before this `catch` can fail ... drop the `catch`" --
  false, and following it gives the zig error.
- **Repro (extend):** `extend str` / `def firstLen(): int throws` (raises on empty), then
  `return s.firstLen()` in a plain function: the same zig error; under a method-level `catch`
  the same false refusal. `s.firstLen()?` works.
- **Cause:** neither codegen (genMemberCall's `isClassMethodThrows` on the receiver's class)
  nor the checker (TypeChecker resolveCallFail) resolves the callee: the receiver's type is
  the alias's name, or `str`. The two agree, so the BUG-778 tripwire stays quiet and the
  implicit-try refusal never fires.
- **Fix shape:** resolve an alias to its target and an `extend` method to its extension (the
  checker knows both) in ONE place both sides read -- resolveCallFail is the checker half --
  and route the call; then the alias / extend shapes join `test/bug778_cannot_fail_ok_test.zbr`,
  where they also become the attacker for its "unresolved never reads as cannot-fail" guard
  (today that guard is observable only in `zebra diagnostics`: mutated out, diagnostics
  printed the false "nothing can fail" on the alias repro; in place, nothing).
- **Control when fixing:** both repros refused unmarked by `-c`, `diagnostics` and
  `--target v` at the call with a column; with `?` or a method-level `catch` they build and
  the catch runs.

---

### BUG-813: a throwing method called through `?.` passes `-c` and fails inside zig
- **Status:** OPEN (filed 2026-11-26; found writing BUG-778 step 2b's BUG-764 counter)
- **Repro:** `class R` with `def risky(k: int): int throws`, then in a plain function
  `var v = r?.risky(k)` (`r: R?`). `-c` exits 0; zig: `expected type '?i64', found
  'anyerror!i64'` at the line, no column. Under a method-level `catch` the same call is not
  routed either, so that catch is refused as "nothing in the body before this `catch` can
  fail" (codegen counts label uses; the `?.` arm never takes the catch-break wrapper).
- **Not BUG-729:** that is a throwing call as the BASE of `?.` (`f()?.m()`); here the method
  reached through `?.` is the one that throws.
- **Open question (semantics):** what `x?.m()` means when `m` can fail. Proposal: as with any
  call that can fail, it needs handling -- `x?.m()` unmarked is refused ("throws call needs
  '?'"), the error propagates with `(x?.m())?`... except that form is already BUG-729's
  spelling for a throwing BASE. A simpler rule: refuse `?.` on a throwing method outright and
  ask for `if x != nil` + an ordinary call, which every consumer can check today.
- **Control when fixing:** the repro refused (or routed) by `-c`, `diagnostics` and
  `--target v` alike; a method-level `catch` around it either routes it or the refusal names
  the `?.` call, not "nothing can fail". The BUG-778 checker counts every `?.` call as "might
  fail" (TypeChecker checkCallsInExpr), so it never claims that catch on its own.

---

### BUG-812: a throwing call in a lambda inside a handled context passes `-c` and fails inside zig
- **Status:** OPEN (filed 2026-11-25; found writing BUG-778's accept fixture)
- **Repro:** a lambda built inside a method-level `catch` body, or inside the operand of a
  postfix `catch` / `?`, whose body calls a throwing function unmarked:
  `var r = apply(def(x: int): int = risky(x), 3) catch -1` with `risky(...): int throws`.
  `-c` exits 0 and `zebra diagnostics` answers `[]`; zig refuses: "expected type 'i64', found
  'anyerror!i64'" (the `catch` operand), "mutable '_try_err' not accessible from here" (a
  method-level `catch`, `var f = def(x: int): int = x + .bump()`).
- **Cause:** the lambda is emitted as its own function, but codegen's handled state
  (`try_block_label`, `in_try_expr`) is INHERITED into its body (`withLambdaReturnType` keeps
  both), so the call is neither routed nor refused. BUG-778's checker rule mirrors that
  inheritance on purpose (`call_handled` is not reset in a lambda) so the step changed no answer.
- **Fix shape:** reset `call_handled` on entering a lambda body (checker) and the two flags in
  `withLambdaReturnType` (codegen). The refusal there must not say "add '?'": a `?` in a lambda
  is refused too (BUG-767), so it reads "handle it inside the lambda (`catch` on the call)".
  Measure `-c` before and after over the five corpora: every newly refused file fails inside
  zig today.
- **Control when fixing:** both repros refused at the call by `-c`, `diagnostics` and `--target v`;
  `def(x: int): int = risky(x) catch 0` in the same positions builds and runs.
- **Exposure (Fable, 2026-11-26):** not met in the GameEngine as far as Fable recalls. No search
  was run. But the engine's emitted tree compiles under zig at its pin (37154b3), so the engine
  holds no live instance; a workaround written without a filing is possible and not recalled.
  The V route's output for the shape is untested (Fable will try it in zebra-vdev).

---

### BUG-702: `b.toInt()` on a byte from `s.bytes()` passes `-c` and fails inside zig
- **Status:** OPEN (filed 2026-11-12; found by Fable in Graze's percent-decoder, reproduced on the
  batch's compiler)
- **Repro:** `for b in "AB".bytes()` then `var n: int = b.toInt()`. `-c` exits 0; the build fails
  `error: expected float type, found 'u8'` -- the call is lowered as a float-to-int conversion.
- **Workaround:** `var n: int = b` (a byte widens to int), which Graze uses.
- **Fix shape:** the receiver's numeric kind decides the lowering: an integer receiver of any
  width is `@as(i64, b)`, never `@intFromFloat`.
- **Control when fixing:** the repro prints 65 and 66; `3.7.toInt()` keeps truncating.

---

### BUG-782: `@derive` is not read on the V route
- **Status:** OPEN, parts (a) and (b) RESOLVED (filed 2026-11-17; reported by Fable, who is fixing it
  on the V route; parts are closed one commit each as BUG-782a..d; the entry closes when all four are)
- **(a) RESOLVED 2026-11-17 (Fable, picked as 875253c):** the `hash()` that only `@derive(Hash)`
  writes is refused on V by name, naming the struct and the way out (a `cue hash(): int`); a
  struct with its own cue is written. Pinned by v-check's `hash` row.
- **(b) RESOLVED 2026-11-18 (Fable, with BUG-786):** `a.equals(b)` on a `@derive(Eq)` struct is
  the route's equality helper for the struct, field by field by the Zig runtime's rule (a List
  field by content, a class field by its `cue equals` or identity). Pinned by v-check's
  `eq_rule` row (the eq_derive program, seventeen lines written by hand).
- **Repro:** (a) `@derive(Hash)`'s `hash()` is emitted as a call to a method the struct does not
  have, and V refuses the file (test/bug776's and bug447_ok's fixtures); (b) `a.equals(b)` on a
  `@derive(Eq)` struct, the same (`a == b` works); (c) `@derive(Debug)` prints `P{x: 1, s: "a"}`
  on V and `P(x=1, s=a)` on Zig -- a silent difference; (d) a `HashMap(K, int)` keyed by a
  `@derive(Eq, Hash)` struct with a List field: Zig does not find an equal-content key built with
  a different list (as its `==` says), V does. All four are "nothing refused" on V today.
- **Fix direction (Fable):** (a) refused on V by name -- Wyhash is not ported, so the derived hash
  VALUE stays the Zig route's; (b)-(d) made to agree with the Zig route.
- **Control when fixing:** each part's program agrees on both routes or is refused on V by name.

---

### BUG-780: `g.text(s)` on libui_ng cuts the text at 511 bytes, silently
- **Status:** OPEN (filed 2026-11-17; reported by Fable porting the GameEngine's GUI client, whose
  33,000-character line showed its first 511 characters)
- **Repro:** an MVU `view` calling `g.text(s)` with `s` over 511 bytes, `--gui-backend=libui_ng`:
  the label shows the first 511 bytes and nothing says it was cut.
- **Cause:** `_lui_text` (selfhost/gui_libui_ng_section.zig ~1963) formats into
  `var _tb: [512]u8` through `_lui_z`. Old behaviour (the May 2026 runtime cut at 510); not a
  regression. Check `_lui_text_colored` and every other `[N]u8` + `_lui_z` site for the same cut,
  and whether a cut can land inside a UTF-8 sequence.
- **Fix shape:** allocate the zero-terminated copy at the text's length (or keep the buffer and
  fall back to an allocation past it); if a cap is kept on purpose, it is documented and the cut
  is marked (an ellipsis) rather than silent.
- **Control when fixing:** a 33,000-byte label shown whole (or visibly marked as cut); a short
  label unchanged. Only a human run proves rendering; a section test can prove the copy.

---

### BUG-779: a `Gui` method call with an argument missing passes `-c` and fails inside zig
- **Status:** OPEN (filed 2026-11-17; reported by Fable porting game/devtools.zbr; reproduced here
  on the stub backend at d283723)
- **Repro:** an MVU `view` with `g.beginHBox("x")` / `g.text("hi")` / `g.endHBox()` (QUICKSTART
  §30 documents `g.beginHBox("row", stretch: false)`). `-c` exits 0; the build fails inside zig,
  "member function expected 2 argument(s), found 1", against `pub fn beginHBox(self: GuiContext,
  id: []const u8, stretch: bool)` -- on the stub backend and on libui_ng.
- **Cause:** the checker knows Gui's method NAMES (`guiMethodKnown`, BUG-369; `'Gui' has no method
  'panel'`) but not their arity or argument types.
- **Fix shape:** derive each verb's parameter list from GuiContext's `pub fn` signatures (the
  table `gui_surface_drift.py` already reads and holds identical across the three regions) and
  check the count -- and the primitive argument types -- at the call, naming the documented
  form. Deriving it keeps the checker from being a fourth hand-kept copy of the surface.
- **Control when fixing:** the repro refused at its line naming `beginHBox(id, stretch)`; every
  GUI example and fixture unchanged (sweep `-c` over examples/, test/ and zebra-ide first).

---

### BUG-778: a refusal made in CodeGen reaches neither `--target v` nor `zebra diagnostics`
- **Status:** OPEN (filed 2026-11-17; found by Fable writing BUG-777, which runs the checker on the
  V route: eight files `-c` refuses are still written by `--target v`)
- **Repro:** the eight -- `bug467`, `bug728`, `bug729_nested` (a throws call needs `?`),
  `bug729_optchain`, `bug730`, `bug764`, `bug767`, `infer_guess_hatch`. Each is refused by
  `zebra -c` and `zebra file.zbr`; `--target v` writes the `.v` (after BUG-777 too), and
  `zebra diagnostics` -- the strict view the LSP shares -- answers `[]`, so the editor shows no
  error on a file that will not build.
- **A ninth (2026-11-18, Fable, filed as BUG-805 and folded in here):** `run(def(x) = x + 3)` with
  `def run(g: Fn): int` -- an untyped lambda parameter as an operand of `+`. `-c` refuses it ("cannot
  infer the type of `x`, an operand of `+`", rc 1) and `--target v` writes `fn (x) {...}` under
  "nothing refused". It is the `infer_guess_hatch` rule, at a lambda.
- **Cause:** those rules are checked in CodeGen.zbr at emit time (`-c` runs the Zig emit to see
  them), not in the checker, so a consumer that runs only the front end never sees them. BUG-764
  and BUG-767 (2026-11-17) were added there, which grew the set.
- **Fix shape:** move each rule into the checker (a rule there reaches all three consumers); do not
  copy CodeGen's rules into the V route. Measure each with `-c` before and after over test/,
  examples/, selfhost/, zebra-ide and the GameEngine.
- **Control when fixing:** each of the eight refused by `--target v` and listed by
  `zebra diagnostics` at the same line and column as `-c`; a clean file unchanged on all three.
- **The whole inventory, measured (2026-11-25):** `tools/refusal_parity_check.sh` (gate
  `refusal-parity`, QUICK) runs every must-reject fixture through all three consumers. Its
  run with the pre-change compiler found **23** gaps among 288 fixtures, not 8. After
  BUG-767's rule moved, **21** remain among the same 288 (the two lambda-`?` fixtures are refused by all three),
  baselined in `tools/refusal_parity_baseline.txt` (which only shrinks). Red-checked with
  the pre-change compiler as the attacker: both lambda-`?` fixtures NEW, a planted line for
  a fixture all three refuse reported CLOSED, rc 1:
  - **the throw rules** (implicit try, BUG-467/480/545/628/728/729, BUG-546/764's cannot-fail,
    BUG-730): all rest on CodeGen's "does this call throw" -- move that ONE predicate into the
    checker, not each rule;
  - **the inference-guess rules** (`infer_guess_*`, BUG-017's `len` names, BUG-758);
  - **module resolution, diagnostics only** (BUG-428, BUG-450, `subdir_stem_clash`): `-c`
    refuses an unresolved or case-wrong `use` and `--target v` does too, but `zebra
    diagnostics` (sideDepTypes) says nothing.
- **Done so far:** BUG-767's lambda `?` -- refused in the checker's shadowing walk, which now
  also visits a module var's initializer and a field default (the tripwire found both
  unwalked). CodeGen keeps its detection as a TRIPWIRE: reaching it prints "internal: the
  checker missed ... (BUG-778)", never a silent pass. Fixture
  `test/bug778_lambda_question_decl_test.zbr`.
- **Done, step 2a (2026-11-25): the unmarked throwing call** (BUG-467/480/545/628/728/729's
  nested half, `implicit_try_rejected`). The checker's call walk (`checkCallsInExpr`) asks
  `callMayFail`, which resolves the callee in codegen's order -- owner method, then (unless a
  local shadows it) this module's def, then an `exposing` import; `mod.f()`; `xs.pop()` on a
  List; a method of the receiver's inferred class or `Cls.m()` -- and answers through ONE
  predicate, `ClassTypes.methodFails` (declared `throws`, or `raise` / `?` in the body), with
  `bodyHasRaise` / `exprHasTry` moved from CgHelpers to AstWalk so both sides read one
  definition. "Handled" (`call_handled`) is set where codegen's `in_try_expr` /
  `try_block_label` are: the operand of `?`, the operand of a postfix `catch`, a method-level
  `catch` body, and the base of a `?.` (BUG-729's own refusal still answers there). A lambda
  INHERITS it, as codegen does -- that inheritance is BUG-812. The nine codegen sites are a
  tripwire now (main.zbr: "internal: the checker missed a throws call ... (BUG-778)").
  - **Measured:** `-c` over 3298 files (test/examples/selfhost, zebra-ide, the GameEngine),
    HEAD vs the change: only the seven fixtures' lines differ, each gaining a column (`9:` ->
    `9:5:`); 1910 accepted in both; 0 tripwire hits. Refusal parity 21 -> **14**: all seven
    close on BOTH consumers, BUG-728 included (diagnostics resolves the `exposing` import).
  - **Found on the way:** a `throws` method on THIS module's interface was never registered
    (`throws_methods` was filled from classes and structs; another module's interface was read
    from dep_types and worked). An unmarked call passed `-c` and failed inside zig, and the same
    call under a method-level `catch` was refused as "nothing can fail". Both fixed (codegen
    registers interface methods declared `throws`; the checker reads the interface's table).
  - BUG-628's fixture no longer prints its `26:21` cannot-fail line under `-c`: the checker's
    errors stop the build before codegen. The cannot-fail rule is step 2b (BUG-546/764).
  - Fixtures: `test/bug778_throws_resolution_ok_test.zbr` (the calls that must NOT be refused:
    a local named like the function, an interface without `throws`, `catch` / method-level
    `catch` routing, a `throws` interface method under a `catch`; red-checked with the
    local-shadow guard mutated out -> refused at 43:12), `test/bug778_iface_unmarked_test.zbr`.
- **Done, step 2b (2026-11-26): the cannot-fail family** (BUG-546's `catch` / `?` on a call
  that cannot fail; BUG-764's method-level `catch` over a body that cannot fail).
  `callMayFail` became ONE resolver, `resolveCallFail` -> `CallFail{known, fails, name}`, read
  by all three rules, so they cannot disagree about which function a call reaches. A
  "cannot fail" claim needs `name` (a resolved class/struct method, this module's def but not
  a `test_*`, an `exposing` or `mod.f()` def, `File.*`); owner dispatch, interfaces and
  anything unresolved make no claim. BUG-764: `checkCallsInExpr` counts every call short of
  "certainly cannot fail" (and every `x?.m(...)`, the one call that is not an `Expr.call`); a
  catch whose body leaves the count unchanged and has no `raise` / `?` is refused. Codegen's
  BUG-546 site is a tripwire; its BUG-764 site still refuses what the checker leaves to it.
  - **Measured:** `-c` over 3300 files, 90773c2 vs the change: 1915 accepted in both; ONE row
    differs -- bug628's fixture regains its `26:21` cannot-fail line (lost in step 2a); 0
    tripwire hits. Refusal parity 14 -> **12** (bug546, bug764 close on both consumers).
    A `catch` on a MIXIN method that cannot fail is now refused in Zebra's words (codegen
    scanned only the class's own members; it reached zig) -- no corpus file had one.
  - **Red-check, and its limit:** with the "unresolved counts as might-fail" guard mutated
    out, `-c` changed for nothing -- today every callee the checker cannot resolve is one
    codegen does not route either (BUG-813 `?.`, BUG-814 alias / `extend`), so both refuse
    the catch. The difference shows in `zebra diagnostics`: mutated, it printed the false
    "nothing can fail" on BUG-814's alias repro; in place, nothing. BUG-814's fix makes it an
    `-c` attacker.
  - Fixtures: `test/bug778_cannot_fail_ok_test.zbr` (bodies that must NOT be refused: owner
    dispatch, only a `raise`, List.pop, a generic class's method, a `throws` interface method,
    a body mixing safe and failing calls), `test/fail_fixtures/bug778_cannot_fail_fail.zbr`
    (mixin method, static method, a catch over a body of safe CALLS).
- **Done, step 3 (2026-11-26): throwing calls in value positions** (BUG-729's `f()?.m()` on a
  throwing `f`; BUG-730's throwing function passed as a value). `checkOptChainThrows` reads
  the same `resolveCallFail` as step 2; `checkFnValueThrows` refuses a throwing function in
  every function-typed slot codegen's `genSigValue` covered -- argument, var init,
  assignment, a list-literal element in a `List(Sig)` var, `List(Sig).add`, a method
  argument. A slot is function-typed when it is a `def(...)` type or a `sig`, optional or
  not; a name that resolves to a local or an owner-class method is a value, not the function.
  Both codegen sites are tripwires.
  - **Measured:** `-c` over 3302 files (this repo, zebra-ide, GameEngine), bed0466 vs the
    change: 1916 accepted in both, **0 rows differ**, 0 tripwire hits. Refusal parity 12 ->
    **10** (bug729, bug730 close). The new fixture's five refusals are at the same
    coordinates under HEAD's `-c`; HEAD's `zebra diagnostics` showed none of them.
  - **Red-check:** with both call sites mutated to `pass`, diagnostics on the fixture is `[]`
    and `-c` reaches codegen, where the tripwires print "internal: the checker missed".
  - **Found on the way:** BUG-816 (an unexposed type from a `use`d module, named bare, fails
    inside zig) -- the first draft named `ExprOptChain` in TypeChecker without it.
  - Fixtures: `test/bug778_throw_values_test.zbr` (method `?.`, cross-module `?.`, a list
    element, `List.add`, an assignment), `test/bug778_throw_values_ok_test.zbr` (safe
    functions in every slot, a parameter named like a throwing function, `?.` with `orelse`,
    `(f(...)?).m()`).
- **Done, step 4 (2026-11-28): the §28a inference-guess rules** (`infer_guess_*`, BUG-017's
  `len` names, BUG-758's index, and BUG-805's untyped lambda parameter). The checker refuses an
  untyped NAME -- a local whose type is `unknown_` / `unresolved` -- as an operand of `+`, as
  the receiver of `.len`, of `[...]`, and of a list-shaped method (`listShapedMethodName`,
  which CodeGen's `isListShapedMethodName` now calls, so the two cannot drift), with codegen's
  messages and coordinates. `+` on a class or struct operand says "`+` has no meaning for
  `Vec`" -- it said "cannot infer the type of `a`" about a value whose type is known (Fable's
  report). `--allow-inference-guess` sets `allow_guess` on the Zig compile path only; the
  editor and `--target v` refuse either way. CodeGen's four `recordInferenceGuess` sites stay
  as the backstop for what the rule does not name (a non-name operand, "this expression").
  - **Probed first:** codegen's guesses and the checker's view at the same coordinates, over
    the 3302-file corpus. Every one of codegen's 8 guesses had an unknown checker type there -- the rule cannot miss one of those -- but the checker's
    unknowns were a much larger set (inference it does not do), so the rule is narrowed to
    untyped names. **The probe missed a class:** untyped LAMBDA parameters in `.reduce` /
    `.map` lambdas, which codegen types from the list (`genTrioLambdaArg`'s `lam_hint`). The
    first sweep refused six accepted files for it. A blanket lambda-parameter exemption
    reopened BUG-805 in diagnostics, so the checker now mirrors `lam_hint`
    (`trioLambdaHints`: `.map` / `.filter` arg 0, `.reduce` arg 1 with the initial value's
    type; consumed by the next lambda, so a nested one gets none, as in codegen).
  - **A cascade, found by the measurement:** a local whose initializer is itself refused
    (`var xs = List(int).new()`, BUG-377's fixture) was then reported at every use, BEFORE the
    real error, saying "annotate it". `guess_poisoned` marks a local whose declaration produced
    an error (`errorMark`: reported errors plus those quiet mode dropped) and left its type
    unknown; the rule skips it. Pinned by `smoke_tc_fail_without` on BUG-377/389/398/694's
    fixtures (the forbidden cascade is the absence; the real error is required first).
  - **Measured:** `-c` over 3304 files (this repo, zebra-ide, GameEngine), 506e2c7 vs the
    change: **0 rc changes**. 12 already-refused GameEngine `ported_scripts/` files list more
    errors (+1 to +6: untyped names, e.g. a def parameter `currentTime` used with `+`, that
    the Zig emit would have refused once the checker's errors before them were fixed), and
    one lists fewer: 0544 had two errors at one coordinate, codegen's "this expression" and
    `origin`; it keeps the second. (`subdir_stem_clash`'s path spelling differs from the
    step-3 binary's, not from HEAD's.) `-c` on CodeGen.zbr: 10.5 s before and after,
    alternated.
  - Refusal parity 10 -> **3** (both infer_guess fixtures, the hatch, both BUG-017 names,
    BUG-758); the three left are module resolution in `zebra diagnostics`. `zebra
    diagnostics` is clean on all 28 `selfhost/*.zbr`.
  - Fixtures: `test/fail_fixtures/bug778_class_plus_fail.zbr`,
    `test/fail_fixtures/bug805_lambda_param_fail.zbr` (the `sig` lambda refused; the `.reduce`
    / `.map` lambdas beside it not).
  - **Still codegen-only, and invisible to the parity gate:** an operand that is not a NAME.
    `var o = zig"_zbr_rt"` then `print(o.f + 1)` is refused by `-c` after emission and `zebra
    diagnostics` answers `[]`. No must-reject fixture has this shape, so an empty
    refusal-parity baseline will not mean codegen has stopped refusing. cli-surface's BUG-671
    leg uses this shape now: its `.len`-on-a-name fixture became a pre-emit refusal with
    this step, and the leg went red in the FULL tier.
  - The FULL tier also caught a stranded `# expr-walker: exhaustive` marker. The new helpers
    had gone in between `checkCallsInExpr`'s marker and its `def`, which is the 2026-10-21
    shape again.

---

### BUG-775: an `extend str` method that does not use its receiver fails inside zig
- **Status:** OPEN (filed 2026-11-17; found writing BUG-773's `extend str` control)
- **Repro:** `extend str` / `def foo(): int` / `return 42`, then `print("a".foo())`. `-c` exits 0;
  zig: "unused function parameter" at `fn _ext_str_foo(self: []const u8) i64`.
- **Fix shape:** the extension's emitted function discards `self` (`_ = self;`) when the body
  does not reference the receiver, as a method that does not use `this` already does.
- **Control when fixing:** the repro prints 42; an extension that uses `.len()` is unchanged.
  Check `extend int` / `extend List(T)` for the same shape.

---

### BUG-774: `HashMap(float, V)` passes `-c` and fails inside zig
- **Status:** OPEN (filed 2026-11-17; found choosing BUG-773's receivers)
- **Repro:** `var m = HashMap(float, int)()` / `m[1.5] = 2`. `-c` exits 0; zig: "unable to hash
  type f64" in std/hash/auto_hash.zig. An empty map with no put compiles.
- **Fix shape:** refuse a float key type (and a Set(float) element) at the constructor and at an
  annotation, naming why -- the BUG-447 reasoning for `@derive(Hash)` on a float field (`0.0 ==
  -0.0` with different bits, `NaN != NaN`) -- and the fix (key on an int or str form).
- **Control when fixing:** the repro refused at its line; `HashMap(int, int)` unchanged.

---

### BUG-772: an unknown method after `?.` on a builtin receiver passes `-c` and fails inside zig
- **Status:** OPEN (filed 2026-11-17; found writing BUG-765's fixture, which first called
  `?.toUpper()`; reproduced on the pre-batch compiler and on the BUG-765 fix)
- **Repro:** `def name(n: int): str?` and `var u = name(1)?.bogus()`. `-c` exits 0; zig: "no field
  or member function named 'bogus' in 'str'". The same name on a plain `str` receiver is refused
  at `-c` ("'str' has no method 'bogus' (see QUICKSTART §14 ...)").
- **Fix shape:** the checker runs the receiver's method-name check (the `*MethodKnown`
  predicates, BUG-369) on the unwrapped type of an opt-chain call.
- **Control when fixing:** the repro refused at its line with the plain receiver's message;
  `name(1)?.upper()` unchanged.

---

### BUG-769: a `float32` receiver's methods are untyped by the checker; `-c` passes, zig refuses
- **Status:** OPEN (filed 2026-11-17; found by Fable while fixing BUG-768 on the V route.
  Zig route; mine.)
- **Repro:** `var n = sys.args().count()` / `var one: float32 = n.toFloat32()` /
  `var w = one.toFloat() * 2` / `print(w)`. `-c` exits 0; zig: "a.zbr:4: error: expected type
  'i64', found 'f64'". `print((one.toFloat() * 2).toFloat32())` fails the same way ("expected
  integer type, found 'f64'"). `${one.toFloat()}` alone in a hole works.
- **Where:** TypeChecker's member typing has an arm for `Type_.float_` (~5041) and none for
  `float_n`, so a sized float's `toFloat()` comes back unknown and the `* 2` is typed as int.
- **Fix shape:** the `float_` arm's methods for `float_n` too (or a shared predicate), with the
  receiver's own width where the method keeps it.
- **Control when fixing:** the repro prints 2.0 (or the arg count times 2); the same program
  with `var one: float` unchanged.

---

### BUG-770: a constant float expression folds at comptime_float precision, unlike the same sum at run time
- **Status:** OPEN (filed 2026-11-17; found by Fable comparing the routes. Zig route; mine.)
- **Repro:** `var a = 0.1` / `print(0.1 + 0.2)` / `print(a + 0.2)` / `print(0.1 + 0.2 == a + 0.2)`
  prints `0.3`, `0.30000000000000004`, `false`. Zig folds a literal-only expression as an
  arbitrary-precision `comptime_float` and rounds once at the end; the run-time sum rounds each
  operand to f64 first. The V route prints `0.30000000000000004` twice and `true` (C folds in
  double), so v_check cannot compare this shape until the routes agree.
- **Why it matters:** `float` is documented as f64, and a program's answer should not depend on
  whether an operand happened to be a literal. An `==` that is false between two spellings of
  one sum is the worst form of it.
- **Fix shape (to measure first):** type float literals as `f64` at an arithmetic operator
  (`@as(f64, 0.1) + 0.2`), so folding happens in f64. Needs an emit sweep and an output_sweep
  diff before landing: any baselined program printing a literal-only float expression moves.
- **Control when fixing:** the repro prints the same value twice and `true`; an int constant
  expression and a `const` float used as a comptime value unchanged.

---

### BUG-771: `var g: float32 = 16777217` passes `-c` and is refused by zig
- **Status:** OPEN (filed 2026-11-17; found by Fable. Zig route; mine. Minor.)
- **Repro:** `var g: float32 = 16777217`. `-c` exits 0; zig: "type 'f32' cannot represent
  integer value '16777217'", at the .zbr line. The words are good; the refusal is the back
  end's, so `-c` and the LSP do not see it.
- **Fix shape:** the front end refuses an int literal assigned to `float32` (or `float16`) that
  the float type cannot represent exactly, naming the nearest values; same check in a call
  argument and a return.
- **Control when fixing:** the repro refused at its line; `16777216` and `0.1` into a
  `float32` unchanged.

---

### DESIGN-001: Throws auto-propagation scope — nested expression calls require `?`
- **Not a bug** — by design
- **Description:** Throws auto-propagation emits `try` for direct self-method calls and statement-level calls whose receiver is a `throws` method. It does NOT auto-propagate for:
  - `localVar.method()` — receiver is a local variable
  - `this.field.method()` — chained member access through a field
  - Calls nested inside compound expressions
- **Required action:** Use explicit `?` suffix for these cases: `localVar.method()?`, `this.field.method()?`

---

### DESIGN-002: `collectAndEmitOldSnapshots` (selfhost) missing `Expr` arms
- **Status:** Fixed — `selfhost/codegen.zbr` `collectAndEmitOldSnapshots`; `test/contract_old_compound_test.zbr` covers the `array_lit` case; 31/31 smoke, bootstrap 5/5.
- **Was:** `selfhost/codegen.zbr` `collectAndEmitOldSnapshots` fell through to `else: pass` for 8 compound Expr variants. An `old expr` nested inside any of these produced an undeclared-identifier Zig compile error: the `defer` block referenced `_old_N` but no snapshot was ever emitted.
- **Confirmed failing test:** `ensure val in @[old val, n]` — `old val` inside `array_lit` — produced `error: use of undeclared identifier '_old_0'` before the fix.
- **Fixed arms added:**
  - `array_lit` — iterate `elems`, recurse each
  - `list_lit` — iterate `elems`, recurse each
  - `tuple_lit` — iterate `elems`, recurse each
  - `dict_lit` — iterate `entries`, recurse `entry.key` and `entry.value`
  - `string_interp` — iterate `parts`; recurse only `StringPart.expr_` arms
  - `type_check` — recurse into `tc.expr`
  - `slice` — recurse `sl.object`; recurse `sl.start to!` and `sl.stop_ to!` if non-nil
  - `except_` — recurse `ex.base`; recurse each `f.value` in `ex.fields`
  - `lambda` — left as no-op (correct: `old` inside a lambda body is semantically unsound)
  - Leaf nodes — left as `else: pass` (correct: can't contain `old_`)
- **Note on slice optional fields:** `ExprSlice.start: ^Expr?` uses `!= nil` + `to!` (not `if x as s`) — consistent with the existing `genExpr` slice handling in the selfhost.
- **Files:** `selfhost/codegen.zbr` (`collectAndEmitOldSnapshots`), `test/contract_old_compound_test.zbr` (new), `tools/selfhost_smoke.sh` (new smoke entry).


---

### INFRA-001: --update non-idempotence on first run after certain bootstrap states
- **Not a bug** — cosmetic only; both output forms compile and round-trip correctly
- **Symptom:** The first `bash tools/bootstrap_check.sh --update` (or `zig build update-selfhost`)
  after a full bootstrap or manual `/tmp/bs-zig` copy can produce `selfhost/*.zig` files with
  the header `// Generated by the Zebra compiler.` (bootstrap style) rather than the expected
  `// Generated by zebra-selfhost.` (selfhost style). Subsequent `--update` runs are stable and
  idempotent on the selfhost-style output.
- **What to do:** If you see bootstrap-style headers after `--update`, just run `--update` once
  more. The second run will produce the correct selfhost-style headers and stay there.
- **Root cause (partial):** `codegen.zbr` line 808 (`generateFullWithDeps`) and line 831
  (`generateDepWith`) both emit `"// Generated by zebra-selfhost.\n"`, so selfhost-A should
  always produce selfhost-style output. The first-run anomaly may be a stale `zebra-selfhost.exe`
  binary that predates step 2's rebuild, or Zig build-cache reuse in step 2 that skips the
  recompile when source timestamps haven't changed. Not fully traced.
- **Where this is also documented:** Comment in `tools/bootstrap_check.sh` update-mode header.
