<!-- doc-status: design -->
<!-- Status: proof of concept (2026-10-13), on main since; the result sections carry what the run said; the strategy toward V as the backend is a RECOMMENDATION (2026-10-29), not a decision -->
# A V backend for Zebra — proof of concept (`zebra --target v`)

*Written 2026-10-13 on branch `v-backend-poc` (worktree `C:/Projects/zebra-vbackend`),
on Sean's ask: pull main, add V as a backend in a worktree as a proof of concept,
so the question "could V be Zebra's second backend" is answered with a run and
an estimate rather than an opinion. Nothing here is on main.*

## What it is for (Sean, 2026-10-13)

Two reasons, both of which move the estimate:

- **Vinix.** Sean is weighing the Vinix OS, written in V, as a daily driver.
  A Zebra program native to that OS wants a V backend, and the engine's "host
  stays Zig" line below becomes a road rather than a wall: a V host is a
  project, but it is the project that would matter there.
- **Openness.** V takes tickets and PRs from LLMs rather than refusing them,
  so a backend that finds V's bugs can send them back and have the language
  improve under it. The first night produced one confirmed (the generic
  `insert` miscompile below), with a twenty-line repro ready to post.

## What was built

- `selfhost/CodeGenV.zbr` (about 560 lines): a second emitter over the same
  front end (Parser → Resolver → ASTBuilder), writing V source for a **subset**
  of Zebra: free functions, classes (fields, `cue init`, methods), locals and
  `const` globals, if / else if / else, while, `for x in list`, `for i in
  a.to(b)`, assignment and the compound ops, return / break / continue, print,
  assert, calls, member access, `this`, binary and unary ops, the literals, list
  literals, string interpolation, if-expressions, and a hand-mapped slice of the
  stdlib surface (str, List, Math, the numeric conversions).
- Everything outside the subset is **refused by name and line** and listed at
  the end of the run; the `.v` is written anyway, partial where the refusals
  stood, and the tool says so. Nothing is skipped silently (the UNGIT tests:
  nothing withheld, nothing fabricated).
- `selfhost/main.zbr`: `--target v` beside `--target node-addon`, a route before
  the MultiCompiler that parses, resolves, builds the AST, emits, writes
  `<stem>.v` beside the source, prints the refusals and the `v run` line.
- `examples/v_poc.zbr`: a program entirely inside the subset, which also runs
  on the Zig backend, so the two outputs compare line for line.
- V itself: the official Windows release (`v_windows.zip`, V 0.5.2, commit
  7647ce1) at `C:/Projects/v-dist/v/`, with its bundled C compiler; a hello
  world compiled and ran before anything was emitted into it.

## V's own rules the emitter carries

| Zebra | V | why |
|---|---|---|
| `def setAnimate()`, `var winDist` | `fn set_animate()`, `win_dist` | V refuses uppercase in function, method, variable and field names; the emitter snake_cases them (and suffixes a V keyword with `_`) |
| `int` | `i64` | Zebra's int is 64-bit; V's untyped `int` is 32-bit, so a declared int carries `i64(...)` onto its literal |
| `class Name` | `struct Name { mut: ... }` + `fn new_name(...) &Name` + `fn (mut self Name) m()` | a class is a reference; V's `&Name` and a constructor function |
| `this`, `.x` | `self`, `self.x` | |
| `"text"` | `'text'` with `$` and `'` escaped | V interpolates `$` |
| `"a {x} b"` | `'a ${x} b'` | |
| `print(a, b)` | `println('${a} ${b}')` | |
| `List(int)` / `[1, 2]` | `[]i64` / `[i64(1), i64(2)]` | |
| `xs.add(x)`, `xs.at(i)`, `xs.count()` | `xs << x`, `xs[i]`, `xs.len` | |
| `s.startsWith(t)`, `s.substring(a, b)`, `s.trim()` | `s.starts_with(t)`, `s[a..b]`, `s.trim_space()` | |
| `x.toString()`, `x.toFloat()`, `x.toInt()` | `x.str()`, `f64(x)`, `i64(x)` | |
| `Math.sqrt(x)`, `a ** b` | `math.sqrt(x)`, `math.pow(a, b)` (+ `import math`) | |
| `and`, `or`, `not` | `&&`, `\|\|`, `!` | |

## What the run said

`examples/v_poc.zbr` compiled with `--target v`: **nothing refused, the whole
file in the subset**; `v run examples/v_poc.v` exited 0 with **no warnings**,
and its nine lines are **identical to the Zig backend's** (`diff` against the
control, which printed them first):

```
hits=5
a 64-bit int: 9000000000
words: alpha,beta,gamma,delta (4)
squares: 25
mean of three: 2.5
collatz steps from 10: 6
grade for 73: C
ok: true
v_poc: all ok
```

Five rounds to get there, each a fault the run named rather than one I guessed:

1. The selfhost regen refused main's emit on **unused arm bindings** in the new
   module (`on Expr.float_lit as fl` with `fl` unread): the compiler's message
   says the fix, write the arm bare. Three such arms.
2. `"${"` in a Zebra string **opens interpolation** (`${...}`), so the arm that
   built V's `${x}` never read its binding; `"\${"` is the literal (Zebra's own
   `\$` escape, BUG-385).
3. The build fell on **BUG-560** (filed by the Zebra session from this run's
   repro, corrected by them): a field named like a local class's List field,
   read through an imported class (`res.source.len` with another class's
   `source: List(str)` in main), is lowered as the List. Workaround: the field
   into a local first.
4. V refused the program on **three faults of the emitter**: `.count` mapped to
   `.len` for a *field* named count (only the property `len` maps now); a
   constructor named `new_99ounter`, because a Zebra string index is a byte
   whose `toString` is its number (the alphabet's chars are iterated instead);
   and the one refusal, an empty list literal without an element type (the
   type is the declared variable's). And V's warning on `if (x) {`: an outer
   balanced pair is stripped from conditions.
5. Then the diff.

What the run proves: the front end is shared unchanged, the subset's V is
V's own idiom (snake_case, `i64`, `&Struct`, `mut self`, `<<`), and the
refusal list is empty on a program that uses every construct the subset
claims. What it does not prove: anything about the stdlib surface beyond the
dozen methods mapped, nilables, errors, closures, interfaces, generics, or
the container semantics (item 3 below).

## Containers are references (decided and done for the subset, 2026-10-13)

Sean's decision: keep Zebra's reference semantics for containers (BUG-501
1d: two names for one container). A V array is a value copied on assignment,
so the backend boxes: `selfhost/zebra_rt.v` holds `ZList[T]` and `ZMap[K, V]`
as structs by reference with the methods on them (add, at, set, count, copy,
contains, clear, last, is_empty; set, get as an option, has, keys, remove,
count, copy), inlined at the top of every emitted file so one file runs. The
emitter maps `List(T)` to `&ZList[T]`, `List(T)()` and typed literals to the
runtime's constructors, the methods by name, iteration to `.items`, and the
nilable shapes a map needs: `orelse` as `or { }`, `if x as y` as `if y := x`,
`T?` as `?T`, `nil` as `none`.

The probe first (`C:/Projects/v-dist/probe/refsem.v`, six cases with asserts):
two names one container, mutation through a function and through a struct
field, an independent `copy()`, a boxed literal, a list of lists. Then
`examples/v_poc2.zbr`, the same six in Zebra plus a map through `get`,
`orelse`, `if as` and `keys`: **identical to the Zig backend's nine lines**,
nothing refused, no warnings; and `examples/v_poc.zbr` still identical to its
control under the new emitter.

Three V rules the emitter carries, each named by a V error:

- a mutating method cannot be called on a call's result (`rows.at(0).add(7)`:
  "cannot pass expression as mut"): the emitter binds a temporary;
- a reference field must be initialised: the constructor's struct literal
  initialises every reference field, a container by the runtime's constructor,
  a class-typed field by `unsafe { nil }` (Zebra's zero for it);
- a parameter mutated through a method is `mut` at the declaration and at the
  call (`fill(mut a, 3)`): a first pass collects which parameters are
  references, by callee name (a method name shared across classes keeps the
  first, a known coarseness until the emitter has types).

One V bug met and worked around, the repro at
`C:/Projects/v-dist/repro_v/generic_insert.v`: `l.items.insert(i, x)` on a
generic struct gets the other instantiation's element type once two
instantiations exist (`insert` / `removeAt` are out of the runtime until V
fixes it; the emitter refuses them by name). A first C error was attributed by
`-g` to `x in l.items` in `contains`; a standalone repro of that compiles and
answers correctly, so the attribution was the line map's, not a second bug
(`contains` stays a loop, which is right either way). One cost: a
reference per container, a deref per use, which is what V's `&Struct` pays
everywhere.

## The collector is a mode, not the default (Sean, 2026-10-13)

The Zebra language book argues against garbage collection, and V collects
by default (Boehm). The backend does not change the book's position by the
back door: `zebra --target v` says the run line as `v -gc none run <file>`,
under which V frees nothing, as Zebra's arena does today; `--gc` says it as
`v -gc boehm run <file>`. A program that wants the collector asks for it.
The book's line becomes "available as an explicitly enabled mode on the V
backend", wording for Sean to approve when the book is next touched. (The
F50 class of growth -- strings and containers never freed -- is what `--gc`
would end for a standalone program; the reference-counting decision for the
Zig backend stands.)

## The stdlib slice (2026-10-13)

The engine's own sources were counted for what they call (add, toString,
count, at, set, get, contains, append, tryFloat, toFloat, tryStr,
startsWith, to, toInt, substring, trim, keys, endsWith, split, join and
the Math set, in that order of use), and the Zig emitter's method surface
was read for Zebra's spellings (211 names). The slice maps, by name:

- **str**: len, upper / lower, startsWith, endsWith, contains, substring,
  split and lines and chars (boxed on return: a Zebra `split` is a List),
  join (a List(str)'s), trim / trimLeft / trimRight, repeat, indexOf,
  replace / replaceAll, padLeft / padRight, tryInt / tryFloat (as V
  options), equals, eqlIgnoreCase, reverse;
- **List**: add, at, set, count, contains, copy, clear, last, isEmpty;
- **HashMap**: set / put, get (an option), has, keys, values, remove, count,
  copy, clear;
- **Set** (`&ZSet[T]`): add, contains, remove, count, clear, items;
- **StringBuilder** (`&ZStringBuilder`): append, build, clear;
- **Math**: sqrt abs floor ceil sin cos tan pow min max atan2 by name,
  round and clamp through the runtime, `Math.PI` as `math.pi`;
- **File**: exists, read, write, append, listDir; **Path**: dirname,
  basename, stem, join; **sys**: exit, errln, cwd, args -- all over V's `os`.

Refused by name, with the reason in the refusal: a list's indexOf / remove /
reverse / sort (the receiver's type is needed to tell them from str's; the
emitter has no types yet), map / filter / reduce (closures), str.toInt
(the numeric cast is kept), str.charAt (Zebra's char is a number whose
toString prints it; V has no char to match), List.insert / removeAt
(vlang/v#30253), Json (the next slice: V's `json2.Any` has Zebra's Json
shape).

Three things the slice taught:

- **V's imports are per file.** The runtime is inlined after the emitted
  program's header, so the runtime file carries no imports and the header
  always imports math, os and strconv; a two-file check mimics that by
  concatenation, or every `os.` in the runtime is "undefined ident".
- **Generic methods are instantiated per element type**, so `join` (strings
  only) and `sort` (a comparable T) cannot live on `ZList[T]`: they are free
  functions (`zjoin`, `zsort_i64` / `_f64` / `_str`), and `sort` is refused
  until the emitter knows the element type.
- **Zebra's own spellings** came from the Zig control, not from me:
  `upper` / `lower` (not toUpper), StringBuilder's surface is append /
  appendChar / add / build / toString / clear / len, a char's `toString` is
  its number, and `//` has no infix form.

`examples/v_poc3.zbr` calls each mapped method once with an assert,
order-independent where the two backends' maps iterate differently, floats
cast to int before they print (V prints `3.0` where Zig prints `3`):
**identical to the Zig backend's seven lines** by diff, nothing refused, no
warnings; the first two programs still identical under the grown emitter.
Two Zig-backend quirks met on the way and told to the Zebra session: a
`.toInt()` on a call's result with a comptime-float operand, recorded as
BUG-559's second symptom (8fab325: the same chain temporary, untyped with a
literal operand, mis-lowered with a runtime one; the fix needs both a typed
temporary and the numeric lowering), worked around by binding the float
first; and `charAt`'s number.

## The type system's core (2026-10-13)

The first real target, `zbra/math.zbr`, constructs its structs with named
arguments and default parameters and prints with format specs, so those
came in with the slice:

- **a declarations pass** records every callee's parameter names, defaults
  and reference flags (a function, `new_<type>`, a method, by name); at a
  call, named arguments go to their positions, the unnamed ones in sequence
  to the rest, a missing one from its default, and `mut` where the parameter
  is a reference;
- **value structs** as V structs by value: `new_name(...) Name`, methods
  `(self Name)` or `(mut self Name)` when the body assigns to a field (a scan
  through if / while / for / branch bodies), `cue toString()` as V's `str()`;
- **enums** by name, their `branch` arms spelled `.member`;
- **unions** as V sum types over one struct per variant (`U_v { payload T }`,
  empty without a payload): `U.v(x)` constructs, `branch` is a `match` on a
  bound temporary (V smart-casts an identifier, not an expression), an arm's
  binding reads the variant's payload, `x is U.v` and `if x is U.v as p` are
  the smart cast;
- **`branch` on a plain value** as `match` with `else`; over a union or an
  enum the arms are counted against the type's members and `else` is
  emitted only when they do not cover it (V refuses both a non-exhaustive
  match without `else` and an `else` on an exhaustive one);
- **format specs** spliced into V's own `${x:.4f}` (a format part follows
  its expression in the AST's parts, which the run showed before the
  builder's source did). (Superseded 2026-11-16: V drops a spec it does not
  know, so a spec'd hole of a known type is the runtime's text -- "A format
  spec in a hole", below.)

`examples/v_poc4.zbr` (a struct with defaults, named arguments, methods and
a formatted `toString`; an enum and a branch on it; a union with payload and
payload-less variants, a branch with bindings, `is ... as`; a branch on an
int with several values and an else; a function with a default parameter
called both ways): **identical to the Zig backend's seven lines** by diff,
nothing refused, no warnings; the three earlier programs still identical.

Met on the way: V refuses a name beginning with `_` (temporaries are `zt1`,
`zm1`), a sum-type list literal needs each element cast, a struct's
constructor returns by value, Zebra's `sig` is a keyword (the emitter's
signature records are `fsig`); and the Zig backend's chain temporary showed
a third symptom (`a.add(b).scale(2.0)`, a struct method on a call's result,
reaches zig as a method on a `const` temporary), told to the Zebra session
and bound first in the test.

## Errors (2026-10-13)

Zebra's error channel is V's result type, shape for shape: a `throws` def
returns `!T` (`!` for none), `raise msg` is `return error(msg)` (the
details, when given, appended to the message: V's error carries one string,
nothing dropped), `f()?` is `f()!`, and `f() catch |e| fallback` is V's
`or { e := err ... fallback }` block, the block's last expression its value,
`e.message` as `e.msg()` on a binding the emitter knows is an error. V has
no try statement, so the **def-level `catch |e|`** is the def's body as a
result-returning closure over the def's parameters (`fn [mut xs, n] () !T {
... }()`), the catch as its `or` block; a `return` inside the `or` block
returns from the def by V's own rule, which is what Zebra's catch means. A
catch inside a method is refused for now (a closure's capture of `self` is
V's call), as is a typed catch clause.

`examples/v_poc5.zbr` (a throws def that raises, a `?` chain through a
second throws def, a def-level catch on a plain def, the expression-level
catch with and without its binding): **identical to the Zig backend's five
lines** by diff, nothing refused, no warnings; the four earlier programs
still identical. The one thing the control taught: a catch capture must be
used or omitted (Zebra's rule), so a fallback that ignores the error is
written `catch 0 - 1`.

## The first real targets (2026-10-13)

Measured as they stand, from the worktree root (the route finds
`zebra_rt.v` beside `selfhost/` or beside the binary, where a copy is
installed), the refusal lists as the distance:

- **`zbra/math.zbr`** (515 lines, nine value structs with methods, format
  specs, defaults and named arguments): 74 refusals, every one the same
  cause -- a struct without a `cue init` has Zebra's implicit constructor
  from its fields (Quaternion, Matrix3, CFrame). The emitter gives such a
  struct a constructor with every field a parameter in order and a zero
  default, its signature recorded, so named arguments reach it.
- **`selfhost/Token.zbr`** (349 lines, a union of forty variants, two
  classes): nothing refused; V's check named two things. Token's init
  assigns its fields **bare** (`kind = k`), which Zebra allows inside a
  class: a bare identifier that names a field of the enclosing type is
  `self.<field>` unless a parameter or a local declared so far shadows it
  (the locals are tracked per def through var, for and catch bindings).
  Keywords is all `static def`: a free function named `<class>_<method>`,
  reached by a call on the class's name.

After the two: both emit with nothing refused and pass `v -check`. V's
check is a type check; the run needs a driver, and the engine has one per
module. **`use`** came next: the route loads each used module (the file
beside the root, else under `--module-path`), transitively with a visited
set, parses, resolves and builds each, and the emitter runs its
declaration passes over all of them and emits every module's declarations
into the one V file, dependencies first; a `use` declaration emits nothing.
V's single namespace means a name shared across modules collides, which
the emitter does not yet detect (a known gap until a prefixing scheme is
wanted). Two V quirks of naming: a `*_test.v` is a test file to V and must
hold `test_` functions, so a Zebra `*_test.zbr` is written as
`*_test_prog.v`; and V prints a notice per unused function of a used
module, notices rather than errors, left as they are.

**`zbra/math_test.zbr`** (166 lines, `use math`): emitted as two modules in
one 28 KB file, nothing refused, and under V its **eight lines are
identical to the Zig backend's**: Vector2, Vector3, Color3, Matrix3,
CFrame, AABB, quaternions and cframeLerp all ok. The first engine code
through the backend, with a module boundary crossed.

## The Lexer: the first compiler module through (2026-10-13)

**`selfhost/Lexer.zbr`** (1016 lines: a class with twenty-odd methods
over a source string, a `sig`, module-level `static def` predicates,
char literals everywhere, slices, lambdas, `branch` over char ranges)
measured 298 refusals as it stood, then went through in four rounds:

1. **The kinds it names.** 270 of the 298 were char literals behind one
   catch-all message; the catch-all is split per kind now, and the
   emitter spells `c'A'` as `` u8(`A`) `` (Zebra's char is a byte; V's
   rune literal cast), a slice as `s[a..b]`, a cast as `T(x)`, a chained
   compare as its conjunction, a `sig` as `type F = fn (...) R`, a lambda
   as `fn [captures] (...) R { }` (a captured container or class is a
   reference either way; a `mut` capture where the type is one), and
   `for i in a..b` as V's counted loop.
2. **Names across the module boundary.** `Token.Token` and
   `Token.Keywords.lookup` came out verbatim and broke V's parse of the
   struct (`unknown type Lexer` 22 times was the cascade). The emitter
   notes the used modules' names from the `use` declarations; a dotted
   type is its last segment; `Mod.Name(args)` is the module's declaration
   (the class's constructor when Name is a class); the owner of a static
   access (`Mod.Class.method`, `Mod.Enum.member`, a union's variant) is
   read through the module. `on c'0'..c'9'` is V's inclusive range arm
   `` u8(`0`)...u8(`9`) `` (V takes the cast form; probed).
3. **What V could not see.** 200 errors after that, nearly all one
   cascade: Zebra allows a bare call to a method of the enclosing class
   (`peek()`, `emit(k, t, ln, cl)`), which V reads as an unknown free
   function, and everything downstream is `void`. The emitter now keeps
   the enclosing class's instance and static method names (a bare call
   among them is `self.m(...)` or `class_m(...)`), and **the V type of
   every parameter, local and field** (declared, or inferred from a
   constructor call or a union variant), which pays three more ways:
   `.len` on a container is `.count()` (a string's stays `.len`); a
   list's `remove` / `indexOf` / `reverse` reach the list's own methods
   where the string's were taken by name before; `out = List()`
   (untyped, the field's type implied) takes the target's constructor.
   And a local bound to a union variant (`var kind =
   TokenKind.zig_single()`) is cast to its union, since V types the
   variable by the variant struct and refuses the next assignment of
   another variant -- the two "cannot assign to kind" errors.
4. **The driver.** `selfhost/lexer_test.zbr` no longer compiles on the
   Zig backend (a static `main` inside the class beside the module's
   `main`: "duplicate struct member name"), so `selfhost/lexer_dump.zbr`
   stands in: fifteen sources tokenized and every token printed (kind
   name for thirty kinds, text, line, col; an unterminated string's error
   caught and printed). Its round found `use Lexer` then
   `Lexer.tokenize(src)`: a module whose name is also its class's, so
   `Mod.x(args)` is the class's static method unless x names a type; and
   the method lists are cleared at a class's end (a later bare call
   matched the last class's statics and spelled `_tokenize`).

After the four: the Lexer emits with **nothing refused and passes V's
check** (51 KB, two modules), and the dump under V is **identical to the
Zig backend's, 117 lines** -- keywords, identifiers, indentation (indent /
dedent / eol), comments, operators, numbers, strings, a char literal, a
range, `use ... exposing`, if / else, and the unterminated string's error
message. The six earlier programs stay identical.

Two things the round found beside the emitter, both unfixed:

- **A module loaded twice.** The driver first sat in
  `C:/Projects/v-dist/targets/`, which held a stale `token.zbr` copy; the
  route resolved the driver's `use Token` to that copy and the Lexer's to
  `selfhost/Token.zbr`, and emitted both ("cannot register struct
  TokenKind_indent, another type with this name exists"). The route
  dedups by file path; it should refuse two files for one module name,
  naming both. Noted, not built.
- **The Zig backend's `--module-path` from outside the directory.** The
  same driver run on the Zig backend with `--module-path selfhost` wrote
  the scratch build without `Lexer.zig` ("unable to load 'Lexer.zig':
  FileNotFound"); the driver beside the sources builds. A Zig-backend
  gap, not the V backend's; for the Zebra session.

New rows for the rules table:

| Zebra | V | why |
|---|---|---|
| `c'A'` | `` rune(`A`) `` | a char is a codepoint (since 2026-11-13, BUG-712; until then `` u8(`A`) ``, "a char is a byte", which made `chars()` yield bytes) |
| `on c'0'..c'9'` | `` rune(`0`)...rune(`9`) `` | V's match range arm is three dots, inclusive |
| `s.chars()` | `zstr_chars(s)` | the runtime's own decoder: an invalid byte is the escape char U+DC00+b (docs/design/str_invalid_utf8.md) |
| `"${n:c}"`, n an int | `${zbyte_str(n)}` | one byte, trapping outside 0..255 (BUG-713; V's own `:c` writes a codepoint) |
| `Sqlite.open(p, writeAhead: w, busyMs: b)` | `zsqlite_open(p, w, b)` | arguments placed by name, then position (`TypeChecker.sqliteOpenParamName`, the checker's own; BUG-717); `true` and `5000` when not given |
| `db.lastError()`, `db.lastErrorCode()` | `db.last_error()` (`?string`), `db.last_error_code()` | the last call's refusal (BUG-716); a refused `exec` / `query` prints and returns, where this route panicked until 2026-11-14 |
| `peek()` inside a class | `self.peek()` | V has no implicit receiver |
| `var k = U.v()` | `mut k := U(U_v{})` | V types a variable by the variant struct unless cast to the sum type |
| `xs.len` on a List | `xs.count()` | the runtime's list is a struct; `.len` is the string's and the array's |

## The Parser: the front end's second half through (2026-10-13)

**`selfhost/Parser.zbr`** (3810 lines: a class of a hundred-odd methods
over the token list, a 150-variant `PNode` union of boxed records,
def-level catches inside methods, a module-level var) measured 70
refusals and 200 V errors as it stood; four rounds:

1. **`^T`, the boxed record.** 67 of the 70 refusals were the `^T` type
   (the union's payloads, the records' fields). V cannot take the
   address of a call's result, so a struct any `^` targets anywhere (a
   pass over every payload, field, parameter and return) becomes a
   **reference type**: `&Name` wherever it is named, `@[heap]`, its
   constructors allocating -- what a boxed node is on the Zig backend
   too. The cost, stated: a by-value copy of such a struct elsewhere is
   a shared reference in V. A `^U` of a union is the union by value: V's
   sum type is already a boxed fat pointer. With that, the 74 "expected
   a pointer" and 72 "allocate on the heap" errors went. The same round:
   a def-level catch inside a method captures `mut self` (probed: V
   allows it), a name beginning with `_` is prefixed `u`, a module-level
   var with an initializer is a V const (an assignment to it refused
   with the reason: V has no mutable globals without `-enable-globals`),
   a `mut` argument that is not an lvalue (a fresh container, an
   element) is bound to a temporary on a line before the statement,
   `lastIndexOf` on a string, and the compiler's own
   `zig"_error_ctx.message"` inside a catch is V's `err.msg()`.
   Zebra's `List.remove(i)` is by **index**, which the Lexer round had
   mapped by value: corrected (`remove_at`).
2. **V's last twenty.** `x == U.v` against a payload-less variant is
   V's `x is U_v` (a sum type and a variant struct do not compare by
   `==`); `var x: str? = nil` is `?string(none)` (V types `none` alone
   as none); the payload type of every variant and the type of every
   field of every type are kept, so an `as` capture and a branch binding
   have a type and `.len` through a field chain is `.count()`;
   `Dir.exists`. Nothing refused, V's check clean.
3. **The driver.** `selfhost/parser_dump.zbr` parses eleven sources
   (a function, a class with init / method / static, a struct, an enum,
   a union, control flow, `use` / a module var / a `sig`, a def-level
   catch, two broken ones) and prints the tree's shape -- declaration
   kinds and names, members, every statement by kind, nested. Its first
   run: a branch binding whose payload is a reference must be `mut`,
   since V refuses `mut x.field` through an immutable binding (seven
   errors, one cause).
4. **V's C stage.** The check passed and the C compiler failed inside
   the runtime: V instantiates **every method of a generic struct per
   element type**, so the list's `contains` was built for `PNode`, and
   V's C for `it == x` over that sum type treated the values as pointers
   (`*it`, `*x`) and did not compile. The comparing helpers (contains,
   indexOf, remove by value) are free functions now, instantiated only
   where called, and the emitter reaches them when it knows the receiver
   is a list. The V bug is pinned and filed as **vlang/v#30275**
   (2026-10-13, 28 lines): a generic method comparing two `T` values is
   emitted with *another instantiation's* equality function once the
   struct is instantiated for a sum type and for a struct that holds a
   reference to that sum-type instantiation -- the second instantiation
   need only exist as a type, not be called. Five hand-written probes
   had all passed; what found it was a two-stage reduction of the 181 KB
   failing file (the union's 75 variants delta-debugged to two, then the
   file's top-level blocks to eight, then the eight re-read by hand into
   the repro). The generated C says it plainly: `Box[Tree].has` compares
   two `main__Tree` with `main__Param_struct_eq`. Related to #30253 (the
   insert miscompile), the same family.

After the four: **the parse dump under V is identical to the Zig
backend's, 55 lines**, and Token + Lexer + Parser -- about 5,200 lines
of the compiler's front end -- run on V with nothing refused. The six
programs and the Lexer's dump stay identical.

New rows for the rules table:

| Zebra | V | why |
|---|---|---|
| `^T` (a boxed struct) | `&T`, the struct `@[heap]`, its ctor returning `&T` | V cannot take a call result's address; a boxed node is a reference anyway |
| `^U` (a boxed union) | `U` | V's sum type is a boxed fat pointer already |
| `x == U.v` | `x is U_v` | a sum type and a variant struct do not `==` |
| `var x: T? = nil` | `mut x := ?T(none)` | `none` alone is typed none |
| `f(List())` for a `mut` param | `mut zt1 := new_zlist[T]()` then `f(mut zt1)` | `mut` takes an lvalue |
| `var G: T = v` at module level | `const g = v` | no mutable globals without `-enable-globals`; an assignment refused |
| a generic method comparing `T` | a free function | V instantiates every method per element type |

## The whole front end through (2026-10-13)

After the Parser, the rest of the front end -- **Ast** (1243 lines),
**AstWalk** (755), **AstBuilder** (1605) and **Resolver** (523, which
folds in **TypeChecker** (7924) and **CgHelpers** (2147) through its
`use` lines: eight modules, 567 KB of V) -- measured 1,664 / 1,729 /
4,739 / 3,326 V errors as they stood, all from one cause, and went clean
in seven rounds:

1. A reference to a nilable (`^Expr?`) came out `&?Expr`, which V's
   parser refuses, and the whole file after it was noise: it is `?Expr`
   for a union and `?&Name` for a boxed struct. A refusal names its
   **file** with the line now (eight modules in one emit; a bare line
   number pointed at the wrong module). `for k, v in m` is V's loop over
   the runtime's inner map, the two variables typed from the map's type.
   A method name shared by two classes with different parameter lists is
   called by position (the signature table was keyed by the bare name and
   refused the second class's calls as "more arguments"). A mutable
   module-level var is a V `__global`, and the route's run line carries
   `-enable-globals` when any exists (the const rule before it was a lie
   the TypeChecker's three globals exposed).
2. The runtime's containers are `@[heap]` (an option of a reference to
   one can then be stored in a field: V's escape rule); a map's `contains`
   and `fetch` (Zebra's get-or-fail); `s.chars()` is the bytes (Zebra's
   char is a byte); the element type of `xs.at(i)` and of a `for x in xs`
   variable is known; an `if x as y` over an option of a reference binds
   `mut` and is typed.
3. A left-leaning chain of one operator is emitted flat, and past thirty
   terms an `or` / `and` goes through `zany` / `zall` over a list: **V's
   checker gives up at forty nested levels** ("too many expr levels: 41"
   on a fifty-term keyword test), and the tree is the depth whether or
   not the parentheses are written -- so the long form loses
   short-circuiting, said in a comment. `x!` on a name is `zunwrap(x)`, a
   generic helper, since V smart-casts an option after `x != none` and
   then refuses an `or` block on it. A binding whose type is a struct, a
   class or a container is `mut`. `xs.sort()` by the list's element type.
   The compiler's own `zig"_zbr_version"` is a runtime const.
4. A for over elements that need `mut` runs **by index** with `mut x :=
   xs.at(i)`: V's `for mut x` makes a reference to the element (`&&T`
   over a list of references) and needs the list's root mutable. The
   return type of every def and method is kept, so a call's result has a
   type. `x is Enum.member` is `==`. A numeric local is cast to its
   declared type whatever its initializer (`var pos: int = -1` was V's
   32-bit int). A used module's `main` is not emitted. **Zebra's string
   escapes are translated, not passed through**: the lexer keeps them raw
   and the Zig backend passes them on, but `\$` reached V as an escaped
   backslash before an interpolation. An `is` on a call's result binds
   the subject first (V smart-casts names, not calls).
5. A `mut` value-struct parameter -- tried for `f(mut m.decls)` through an
   immutable parameter -- made V demand `mut` at every call site and
   broke two earlier witnesses; undone. The case is solved at the call
   site: a `mut` argument that is a field path not rooted at `self` is
   bound to a local first (a reference field copied is the same
   container). The implicit constructor declares `mut` on its reference
   parameters, as its recorded signature always said.
6. The list's `str()` method, instantiated for f64 by the uncalled sort
   helper's signature, made V emit its own float-array string method
   with a helper its unused-pruning had dropped (`StrIntpData` undeclared
   at the C stage; `-no-skip-unused` runs the program identical). A free
   function now. A fifteen-line probe does not reproduce it; not filed.

The witnesses: **`selfhost/ast_dump.zbr`** parses and builds eleven
sources and prints the built tree (else-if chains, a branch's arms, a
catch's clauses): **69 lines identical** on both backends.
**`selfhost/resolver_dump.zbr`** resolves six sources through the
Resolver -- which runs the TypeChecker's inference and CgHelpers -- and
prints the count and every message: **11 lines identical**. With the
Lexer's and the Parser's dumps, the six programs and the engine's math
test, ten witnesses hold, and the front end but CodeGen -- about 16,000
lines of the compiler -- runs on V.

What the pipeline learned about itself on the way, each a false green
caught after the fact and closed: it carried on after a refused regen
and diffed the old binary (stops now); it printed "build exit 0" for a
failed build through a pipe (the build's own exit gates it now, and a
binary older than its source is refused); it called two empty files
identical (an empty control is "no control" now).

New rows for the rules table:

| Zebra | V | why |
|---|---|---|
| `^Expr?` | `?Expr` / `?&Name` | never `&?T` |
| `var G: T = v` at module level | `__global ( g = v )` + `-enable-globals` | the real mutable global |
| `a or b or ... (50 terms)` | `zany([a, b, ...])` | the checker's forty-level limit; no short-circuit |
| `x!` after `if x != nil` | `zunwrap(x)` | the smart cast refuses `or` |
| `for x in xs` with `mut x.field` passed on | by index, `mut x := xs.at(i)` | `for mut` references the element |
| `f(mut p.field)` through an immutable `p` | `mut zt := p.field` then `f(mut zt)` | a reference copied is the same container |
| `"\$"` in a string | `'\$'` | the lexer keeps escapes raw |

## CodeGen: the whole compiler through (2026-10-13)

**`selfhost/CodeGen.zbr`** (21,437 lines, the Zig emitter: a Generator
struct of a hundred-odd methods, a Writer, the `except` records, every
idiom the language has) measured 28 refusals and 200+ V errors as it
stood and went through in twelve rounds; the last four were one crash.

1. A struct whose methods assign its fields has **every** method on
   `mut self` (a per-method test missed bare-name assignments and calls
   into mutating methods: 181 of the errors); `base except f = v` is V's
   struct update `Name{ ...base, f: v }` (the pointee spread for a
   class); an `is` subject that is not a name is bound first.
2. A mutating call on a receiver that is not a name (`x!.stmts.add(s)`)
   binds the receiver first, never inside a loop condition; the mutating
   structs are known before emission (a pass); a union's variant read as
   a field (`fi.iter.call`) is `(x as U_v).payload`; `items()` /
   `keys()` / `values()` / `copy()` typed; `concat`, `isNumeric`; a
   reference parameter stored into a field through `unsafe { }`; every
   class `@[heap]`; a missing-argument refusal names its callee.
3. A local initialized from any expression takes the expression's type;
   an unwrap has its option's inner type.
4. A map's `get` / `fetch` and a list's `last` typed.
5. The cross-module collision the note called a known gap, hit:
   `typeRefStr` in both CgHelpers and CodeGen. A free function declared
   in more than one module is `<module>_<name>` wherever declared, and a
   bare call resolves to the current module's own, else a used module's;
   `main` exempt.
6. **V's smart cast, three rounds.** V narrows a name after `x == none`
   / `x != none`; on the narrowed name an `or` block is refused, the
   generic unwrap helper's re-wrap fails at the C stage ("cannot convert
   TRef to _option_TRef", 25 lines, filed as vlang/v#30277), the explicit
   option cast works for a parameter but not for a `mut` local
   (another C-stage failure), and the narrowing does not carry into a
   binding (`y := x` stays an option). Mirroring the smart cast in the
   emitter (a round, undone) hit the binding case. What holds: **a nil
   comparison is a helper call** (`zis_none(x)`), which V does not narrow
   through, so an option keeps its type everywhere and the one unwrap
   `zunwrap(?T(x))` is right in every position.
7. A Zebra name that is a C keyword or a tcc calling-convention word
   (`cdecl`, a loop variable) is suffixed: V emits it into its C verbatim
   and tcc reads the keyword ("identifier expected").
8. **The crash.** The dump then compiled and segfaulted before its first
   line, with no backtrace from tcc on Windows ("Unhandled Exception" and
   three frames of V's own handler). The instrument was a tracer that
   inserts `eprintln('> name')` at every function entry of the emitted
   file (`scratchpad/v_trace.py`, 1,295 functions), then single-value
   probes at the last function entered: the module-class lookup returned
   an address that was not the object. Sixty lines reproduced it, thirty
   pinned it: **a `mut c &T` parameter used as a value is the address of
   the caller's slot** -- field reads through it deref twice and work,
   but stored into a map or a field it is a stack address. `mut c T` and
   `c &T` store the object. The emitter had declared every reference
   parameter `mut x &T`; it declares `mut x T` now. V's escape analysis
   had refused plain stores of such parameters earlier and the round
   that wrapped them in `unsafe { }` was hiding the right message.
   Filed as vlang/v#30276 (`repro_v3/storeparam.v`, 30 lines).
   Also on the way: a set or string-builder field of a class starts as
   its constructor, not nil.
9. A char's `toString` is the character (`ascii_str()`), a byte's its
   number: a Zig type name built char by char came out `105110116` for
   `int`, the only difference left in the generated Zig.

The witness: **`selfhost/codegen_dump.zbr`** parses, resolves, builds
and generates three sources through CodeGen and prints the module's
Zig without the preamble: **132 lines, byte-identical** to what the
Zig-built compiler generates. With the ten before it, eleven witnesses
hold, and every module of the compiler -- Token, Lexer, Parser, Ast,
AstWalk, AstBuilder, TypeChecker, CgHelpers, Resolver, CodeGen, about
38,000 lines -- emits with nothing refused, passes V's check, and runs.
What is not through: `main.zbr` itself (the route, the build driver, the
`zig` literals of host interop) and `Checker`; a Zebra compiler binary
built by V is the next step after them.

New rows for the rules table:

| Zebra | V | why |
|---|---|---|
| `def f(xs: List(int))`, `def f(c: Node)` | `fn f(mut xs ZList[i64])`, `fn f(mut c Node)` | never `mut x &T`: used as a value it is the slot's address |
| `x == nil` | `zis_none(x)` | V's smart cast never triggers; the unwrap stays one form |
| `base except f = v` | `Name{ ...base, f: v }` | V's struct update |
| `fi.iter.call` (a payload by its variant's name) | `(fi.iter as Expr_call).payload` | |
| a name `cdecl` | `cdecl_` | tcc's keyword |
| `ch.toString()` on a char | `ch.ascii_str()` | a byte's `.str()` is its number |

## The compiler binary, and what it costs (2026-10-13)

**`selfhost/main.zbr`** (5385 lines, the route: the CLI, the build
driver, the LSP server, the debugger bridge, the updater) and
**`Checker`** (765) went through in fourteen rounds, and `zebra --target
v selfhost/main.zbr` now writes one V file that V builds into
**`zebra_v.exe`, a Zebra compiler built by V**. What it took, beyond the
earlier rules:

- **A function holding a refused construct is a stub.** Its body is
  captured while emitted; if anything in it was refused, the body is
  replaced by `panic('not on the V backend: <fn>: <reasons>')` and the
  refusal list says `[in <fn>: stubbed]`. The program compiles and runs,
  and the gap names itself where it is reached. The route's sixteen
  remaining refusals are inside two functions: `run_lsp` (channels,
  atomics, goroutines) and `dbg_run_session` (piped processes, stdin
  polling). `zebra_v lsp` panics with that sentence; `zebra_v --emit-zig`
  does not.
- **Signatures keyed by what is emitted.** A free function under its
  (module-prefixed) V name, a method under `.name` and `Owner.name`, a
  static under `owner_name`: a method and a free function of one name no
  longer collide into positional calls that lose `mut`.
- **The OS and stdlib surface the route uses**: sys (err, getenv,
  setenv, selfExe, run with a captured process, sleep, readLine,
  exec_inherit, writeStdout), Dir (createAll, list, deleteAll), File
  (isDir, rename, delete, copy, readLines), Random, Hash (sha256), the
  builtin **Arg** parser ported line for line as a runtime struct, and
  **Json**: Zebra's Json / JsonValue is V's `json2.Any` by value (as Zig's
  std.json.Value is), the statics and the reads through runtime helpers,
  and the put / append family as the statement rewrite `j = zjson_put(j,
  k, v)` (a sum type cannot be a mut parameter; the rewrite keeps the
  value semantics). Http is refused: V's net.http needs socket headers
  tcc does not ship on Windows, so the updater's fetch is a stub.
- **Three rendering bugs of my own**, each a V warning that `-prod`
  makes an error: the static-namespace resolver rendered a call's
  arguments before knowing the call was no static (every argument
  temporary bound twice); the binary emitter rendered both operands
  before deciding the expression was a chain (the chain rendered them
  again); the condition stripper counted parentheses inside rune
  literals. Rendering an expression binds temporaries, so rendering it
  twice is never harmless -- a rule now.
- **`_ = x` for a name nothing reads**, through the compiler's own
  AstWalk and a stricter walker of mine (V counts an assigned-only local
  as unused); a `_` binding is not bound; a module-level var is declared
  by type and set in `zglobals_init()` at main's start (MSVC refuses V's
  static initializer for a string global; this is the Zig backend's
  `_initModuleVars` shape).
- Also: `Arg.parse()` beside the AST's own `Arg` struct (a static access
  on a type that declares no such static goes to the builtin namespaces
  first); `near` / `far` / `pascal` / `huge` are macros in tcc's Windows
  headers; a for-in over an `orelse` expression binds the iterable first
  (V's C for it did not compile); `xs[i]` on a known list is `.at(i)`;
  `str.toInt()` is `.i64()` when the receiver is a string; the route's
  own `vLoadModule` no longer returns a nilable AND throws (V has no
  `!?T`).

**The witness.** `zebra_v.exe --emit-zig --output-dir D selfhost/main.zbr`
writes the whole compiler -- fourteen `.zig` files, **99,080 lines** --
**byte-identical** to what the Zig-built compiler writes. Every variant
below produces the same fourteen files.

**The cost**, measured on that emit (the compiler compiling itself to
Zig; three runs each, the middle one; peak = peak working set, read
through a Process handle refreshed each 10 ms -- a 300 MB control reads
303 MB; the first readings, without the refresh, were a tenth of the
truth):

| compiler | built by | wall | peak memory |
|---|---|---|---|
| zebra.exe, Debug | Zig | 8.5 s | 358 MB |
| zebra.exe, ReleaseFast | Zig | 1.15 s | 330 MB |
| zebra_v.exe, tcc, no collector | V | 4.8 s | 521 MB |
| zebra_v.exe, tcc, Boehm | V | 5.1 s | 179 MB |
| zebra_v.exe, zig cc -O3, no collector | V | 2.0 s | 517 MB |

What the table says: V's debug build (tcc compiles in 2.6 s) is twice
as fast as Zig's Debug and the optimized V build is 1.7x slower than
Zig's ReleaseFast; V without a collector holds 60 percent more memory
than Zig's arena (its strings and arrays allocate per value; nothing is
freed in either); **the Boehm collector costs 6 percent of the time and
takes back two thirds of the peak**. The collector is V's default and
the backend's explicit mode (`--gc` on the route; `-gc none` is what the
run line prints without it).

What did not make the table: the zig cc build with Boehm did not finish
the emit in 600 s of CPU (the collector under clang -O3 on Windows;
killed, unpinned); V's `-prod` picks MSVC on this host (installed, not
on PATH), compiles the compiler in 1m39 -- and the binary panics at a
slice bound during parsing that the tcc- and clang-built binaries
accept (`slice index out of range for int: 2674`), under -O2 and also
without optimization: an MSVC-specific difference in V's generated C,
unpinned; `zig cc` needs V's `-Wl,-stack=N` dropped and links without
`-flto` (long-double math symbols go missing with it) -- `vbin/zigcc.py`
is the wrapper.

Where each of the wrapper's adjustments belongs, traced on 2026-10-14
(Sean asked whether they were worth reporting; none is new). V keys a
C compiler's kind on its FILE NAME before it asks the binary --
`contains('gcc')` is checked before `--version` is read -- so
`zigcc.cmd` has been driven as GCC by both versions (a copy named
`zigclang.cmd` is clang to them, and `-showcc` shows the difference:
under 0.5.2 the gcc path adds `-flto -fno-strict-aliasing -std=c99`,
the clang path adds no `-flto` on Windows at all, an exclusion from
2022 (d4fc8601, vlang/v#13470: clang over binutils ld could not link
bitcode); master's rewritten driver adds `-flto` to both). The LTO
link loss is zig's own: ziglang/zig#31958 on Codeberg (2026-04-19,
Zig 0.16.0, open, the same symbol list, "does not occur if zigc
symbols are not weak"), reproduced here from a nine-line C file. Not
V's: V's Windows CI drives msys2's clang, which links through lld,
where LTO works; the host's LLVM clang 22 targets MSVC and builds
nothing for V in debug under either version, so no "clang on Windows"
claim could be witnessed here. The stack flag: master already emits
`-Wl,--stack=`, which zig cc accepts; 0.5.2's `-stack=` it refuses.
The mingw target spelling and the missing `-fwrapv` are in #30495,
the module cache's object in #30493. So the wrapper stays as it is,
and a zig release that closes #31958 retires its `-flto` line.

The clang V assumes, installed (Sean's pick, 2026-10-14): llvm-mingw
20261006 at `C:/Projects/llvm-mingw` (737 MB; clang 23.1.3 for
x86_64-w64-windows-gnu, lld inside; the zip kept beside it). Three
answers in a quarter of an hour. The nine-line LTO program links on
it, so the loss was zig's alone. V master passes `-flto` to it under
`-prod` and the hello program builds and runs in debug and `-prod`, so
master dropping the 2022 exclusion is no regression and that ticket is
dead. And V 0.5.2 fails the C stage under it in both modes -- its
generated C passes a `u32*` where the Windows SDK declares `LPDWORD`,
which clang 22 and later refuse (the LLVM installer's MSVC-target
clang 22 had said the same) -- fixed upstream on 2026-10-12 (75da3f80,
vlang/v#30255, after the release), and `-cflags
-Wno-incompatible-pointer-types` builds 0.5.2 under it meanwhile. So
the lanes gain a compiler V supports with no wrapper in the path
(`v_clang_lane.sh 052|master [prod]` on the same eleven programs and
controls), and the pin to 0.5.2 carries one more reason to move at
0.5.3.

The clang lanes (2026-10-14 evening): under 0.5.2 with llvm-mingw's
clang at `-prod`, ten of the eleven programs are IDENTICAL and the
demo is not -- it corrupts its heap between the designer's save and
the "play here" lay (a segfault, a negative allocation size or a list
that "cannot grow", a different one of the three on different runs of
the SAME binary, which no deterministic fault does); under master's
new backend the same program through the same clang is IDENTICAL,
eleven of eleven. What the evening established, each by an instrument
that proved it could see: the failure is clang 22 and 23 at `-O2` and
`-O3`, not `-O1`, not clang 21 (zig cc), not tcc, not MSVC; the loop
and SLP vectorisers off, or inlining off, or the machine scheduler off
(`-mllvm -enable-misched=false`) each make it pass; strict aliasing is
cleared (`-fno-strict-aliasing` changes the symptom, and an auto-init
bisection under it names the same variable); the undefined-behaviour
and address sanitizers are silent at every level (a planted shift and
a planted heap overflow each fired); the random generator alone is
identical at every level. LLVM's pass bisection (`-mllvm
-opt-bisect-limit`, 20 builds) names `machine-scheduler on main__main`
as the pass that turns it, and a diff of main's machine IR before and
after that pass shows no store reordered against a load and nothing
crossing a call -- the scheduler is correct, and what it changes is
register assignment, which only matters to a program reading what it
never wrote. Clang's `-ftrivial-auto-var-init=zero` with
`-stop-after=N` is monotonic and sharp at N = 827: the 40-byte return
slot of `strconv.atof64` (its success path declares `_result_f64 _t5`
bare and lets `_result_ok` fill it through a `_result*` cast; the
padding goes to the caller stale). But that variable is necessary,
not sufficient: zeroing it by hand (kept past the optimiser), on
every return path, building the result through its own type, or
marking atof64 noinline, each still fails, and the bisection over the
hand-zeroed C names the same N. Barriers inside main localise nothing
(every subset of thirteen statements fails, all of them pass: the
barriers perturb allocation function-wide). The honest end state: an
uninitialised read, stack-content dependent, somewhere in 0.5.2's
generated C or in a V 0.5.2 runtime path the demo exercises, that
clang 22's codegen exposes and no instrument on Windows can name (a
memory sanitizer would, on Linux). It does not touch master's C, and
the pin moves off 0.5.2 at the next release; until then the 0.5.2
clang lane reads ten of eleven and says why. The tools built for the
hunt live in the session scratchpad: `opt_bisect.py` (pass
bisection), `barrier_bisect.py` / `barrier_pair.py`,
`autoinit_bisect.py`, `replay_rsp.py` / `replay_variant.py` (a
response-file replay with extra flags or line edits),
`mir_memorder.py` (store/load reorderings per block between two MIR
dumps); each refuses to bisect when its controls do not read as
expected.

**What a V-built Zebra compiler is and is not.** It compiles Zebra to
Zig exactly as the Zig-built one does, so it can stand in for it
wherever `--emit-zig` is the job (the engine's regen, a `zebra build`
that only emits). It cannot build the Zig it emits (that needs Zig, as
before), it has no LSP and no debugger bridge, and no HTTP.

**A GUI program on the V target: the libui-ng section, a proof of concept
(2026-10-14; Sean: "the libui back-end probably needs a proof of
concept").** Zebra's Gui is immediate-mode over an MVU loop: each frame
the program's `view(g, model)` declares its widgets, `g.button(label,
msg)` sends a Msg, the loop runs `update` over what was sent. On the Zig
target `selfhost/gui_libui_ng_section.zig` (3,400 lines) puts that over
libui-ng's retained widgets. `selfhost/gui_libui_ng_section.v` (340
lines) is the same contract for V, appended to the emission by `zebra
--target v --gui-backend=libui_ng` (found beside the runtime, in the
repo or beside zebra.exe): `Gui` is a handle over heap state; a frame
runs after each event (`uiMainStep(1)`), and once more without waiting
when the frame sent a message, so the updated model is drawn at once;
the frame's widget list is diffed against the last in order -- the same
kinds and labels reuse their controls (a label's text updated in place),
any difference rebuilds the window's content; a message is the Msg
value's bytes (`memdup`, `sizeof(T)` in the generic `button[T]`) read
back as G by the generic run loop; a click's callback carries the node
holding the copy. The widgets (the second batch, the same evening):
text, separator, sameLine (an open horizontal row), button, send,
toggle (a checkbox), field (an entry), spinbox, slider (0..1000
underneath, mapped onto min..max), progressBar (0..1 as a percent),
every (a libui timer that sends while the view keeps declaring it),
and the containers beginForm / endForm (libui's uiForm, labels left and
controls right), beginHBox / endHBox, beginVBox / endVBox, beginPanel /
endPanel (a uiGroup); a control without a label of its own (field,
spinbox, slider, progress) gets one beside it, or its form row's. A
widget with a value takes the program's closure from the value to a
Msg, wrapped in the generic method into a closure that sends. The
rebuild keeps ONE root box as the window's child for the program's
life and detaches each top-level child with uiBoxDelete before
destroying it: libui refuses to destroy a control that still has a
parent, and the first rebuild (a toggle adding a form row) crashed on
exactly that. A call to any widget not listed is a V compile error
naming the method; tooltip is accepted and dropped, said once.
The third batch, the same night: tabs (a page is a box appended to a
uiTab; `tabSelected` reads the control, `selectTab` is applied at the
commit), combobox and radio (a Zebra list of choices -- the runtime's
boxed `&ZList[string]` -- a selection, a sender), menus (libui builds
the menubar BEFORE the window, so the window is now made at the first
commit, after the first frame's menu declarations, as the Zig section
does; later declarations are accepted and ignored, said in the
section), and the `vbox` / `hbox` handles with `begin` / `end`. Those
handles exist for Zebra's `using EXPR` block, which the emitter refused
until tonight: it now spells the Zig target's lowering -- a handle
bound, `begin()`, the body, `end()` -- with the end written after the
body, since V's `defer` is function-scoped (an early return inside the
block skips it; the Zig target's block-scoped defer does not). A
`with` block is its statements. `ZGUI_SCRIPT` drives the window
without a mouse, one action per frame after the first draw --
`click:<label>`, `toggle:<label>`, `set:<label>=<text>`,
`spin:<label>=<n>`, `slide:<label>=<x>`, `pick:<label>=<index>`,
`tab:<id>=<index>`, `menu:<label>`, `tick`, `quit`; an action acts on
the previous frame's widgets, so a row a toggle adds is there to act on
a frame later -- and `ZGUI_TRACE=1` prints each frame's widgets with
their values, which is how `tools/v_gui_check.sh` witnesses it:
`examples/counter.zbr` run with + + - Reset + must draw the counts
0 0 1 2 1 0; `examples/form_smoke.zbr` with a field set, the port spun,
TLS toggled, Advanced toggled on (its Timeout row added through the
rebuild), the timeout spun and Advanced toggled off again must draw
each change in place and the row's arrival and departure, nine frames;
and `examples/gui_tabs_smoke.zbr` (new: a menu, tabs, a combobox and a
radio under a `using g.vbox` block) with the menu item sent, the second
page picked, the radio picked, the first page again and the combobox
picked must draw each, seven frames.

The fourth batch: tables. `beginTable(id, cols)` / `tableSetupColumn` /
`tableNextRow` / `tableNextColumn` / `g.text` as the cell / `endTable`
fill a `ZGuiTable` kept by id across frames; its rows are a libui
model's (the handler's five function pointers sit first in the table
record, so a callback casts the handler pointer it is given back to the
table), the control is a uiTable over that model with a text column per
`tableSetupColumn`, made at the first commit and again after a rebuild
(the rebuild frees the destroyed tables' models: a model may hold no
table when freed); each frame's rows are told to libui row by row as
inserted, changed or deleted; `tableSelectedRow` reads the selection,
`tableActivatedRow` the last double-click, once. `hotkey`, `takeKey`
and `minSize` are accepted and not acted on, said once each. The
witness: `examples/table_strip_smoke.zbr` (a table fed every tick, a
tab strip, a window hotkey), the timer ticked twice, row 1
double-clicked, row 2 selected: three rows, the ticks, the activation
and the selection drawn, six frames.

The fifth batch needs the FORK checkout (`C:/Projects/zig-libui-ng/libui`,
Sean's libui-ng with trees, a toolbar, tooltips and the clipboard; the
plain `C:/Projects/libui-ng` has none of them, which the first grep of
its header said), built ReleaseFast the same way (12 minutes on a
saturated host). Trees: `beginTree(id, onSelect, onActivate, onExpand)`
takes the program's three closures; `treeNode` / `treeLeaf` and their
Icon forms declare this frame's nodes under a stack `treePop` pops;
`endTree` makes the node whose identity is the keys and their nesting,
so the same structure updates labels and expansion in place (the
fork's `uiTreeModelNodeChanged`, `uiTreeSetExpanded` against
`uiTreeExpanded`) and a changed one rebuilds; the fork's keyed model
handler sits first in the tree record, as the table's does; the three
callbacks deliver the node's key to the program's closures and the
model decides (the example's "Close all" folds every folder with no
click). The toolbar is a strip the window holds: declared every frame,
its items re-appended whenever the labels change, each item's enabled
state applied per frame, a click sending the item's Msg by its index.
A tooltip goes on the widget declared just before. `Gui.setClipboardText`
and `Gui.clipboardText` are the fork's two calls. `Gui.registerIcon`
runs before `Gui.run`, before libui is initialised, so the requests
queue and the images are made at init (one process-wide state, made by
the first call that needs it); an unregistered icon name is drawn
without and said once: the Zig section's built-in set is not here.
Three more witnesses: `examples/tree_smoke.zbr` (a node selected,
another activated, a folder expanded through the model, all closed),
`examples/toolbar_smoke.zbr` (Build, Run with Stop enabled only while
running, Stop, the Clear item appearing and going) and
`examples/tooltip_clipboard_smoke.zbr` (the field set, copied, pasted
back through the system clipboard -- which that case overwrites -- and
a node of an iconed tree picked). Two runtime gaps they found: a Zebra
list's `append` (the emitter maps methods by name; the runtime had only
`add`) and a StringBuilder's `appendChar`, both added to `zebra_rt.v`.

The sixth batch: the dialogs -- `openFile` / `saveFile` / `openFolder`
return a Zebra option, `msgBox` / `msgBoxError` show -- are libui's
modal ones on a real run and, scripted, the next `dialog:<path>` answer
(an empty one is a cancel) with a `dialogs(...)` word in the trace, so
`examples/file_dialog_smoke.zbr` runs headless: an open answered, a
save cancelled with the status left alone, a folder answered, an alert
and an error recorded; the editable combobox (`comboboxEditable`, a
list of choices and a text, the `set` verb;
`examples/combobox_editable_smoke.zbr`); and the built-in icon set,
the Zig section's four painters (folder, file, dot, warn) ported pixel
for pixel and premultiplied as libui wants -- which `registerIcon`'s
bytes now are too, a step the fifth batch had skipped (the warn
triangle's amber is this section's own: the Zig line was cut in the
read). Nine witnesses now.

The seventh batch completes the table: `tableSetupCheckColumn`,
`tableSetupEditColumn` and `tableSetupButtonColumn` each take the
program's closure for the row's toggle (row and a bool), edit (row and
the new text) or click (the row), a check cell is `tableCheck` (1 or 0
as the cell's text, which the model reports as libui's integer value),
the columns are appended by kind with libui's always-editable
sentinel, and the model's SetCellValue is dispatched by column to the
closure; the model is not changed there -- the message goes to update
and the next frame's rows carry the answer, or do not, as
`examples/table_edit_smoke.zbr` shows by refusing an empty name. The
trace now prints a table's rows as words. Two more witnesses:
`examples/table_check_smoke.zbr` (row 1 checked through the closure,
then None and All) and `table_edit_smoke.zbr` (a rename, the refused
empty rename, a row removed by its button). Eleven.

The eighth batch: drawing. `area(id, w, h, draw, onClick)` and
`canvas(id, w, h, draw, onMouse, onKey)` keep a record by id with
libui's five-pointer area handler first (the pointer-first trick a
fourth time); the draw closure runs inside libui's draw callback with
the paint context and the area's size held in the state, and the six
primitives -- `line`, `rect`, `fillRect`, `circle`, `fillCircle`,
`drawText` -- are paths with a solid brush and round strokes (a
0xRRGGBB colour), text through an attributed string and the control
font, nothing outside a draw; mouse and key events reach the program's
closures as the Zig section numbers them (press, release, move, enter,
leave; the hotkey vocabulary for keys). A V closure's captures cannot
be compared, so a redraw is queued every frame where the Zig section
redraws only when the captures changed. The trace names what the last
draw painted, and libui paints asynchronously, so those words lag the
model by one frame, which the witness expects. Two more witnesses:
`examples/area_smoke.zbr` (the board painted, a cell clicked and
filled, cleared) and `examples/canvas_smoke.zbr` (a press near the dot,
a drag moving it, a release, an enter, a key). Thirteen.

The ninth batch: the CodeEditor, over the fork's Scintilla shim
(`zig-libui-ng/libui_scintilla` with the vendored Scintilla 5, built
ReleaseFast as `sci_native` -- which the fork's build did not install
until a local `installArtifact` line, said in that checkout; six
minutes of C++). The emission types a `CodeEditor?` as a value and
calls methods on the unwrapped copy, so `CodeEditor` is a handle over
a heap record, as `Gui` is: `CodeEditor.forZebra()` / `forFile` /
`forLanguage` / `new` make one; `setText` / `getText` (the text lives
in the Scintilla control while the window holds it and is pulled back
into the record before a rebuild destroys the control); `setReadOnly`;
the cursor's line and column and `setCursorPosition`; the three
recorded events `takeModified` / `takeCharAdded` / `takeMarginClick`
through the shim's notification hook (insert or delete, the character,
the margin's line), and `hotkey` / `takeKey` through its key hook
(chords as the Zig section packs them, mods above the key); `render`
places it as a node keyed by the record's address, stretchy; the
configuration is the Zig section's (UTF-8, Consolas 11, One Dark, a
line-number margin, the caret line, a four-space tab). No syntax
styling in this batch (the tenth, below, is it);
`setErrorMarkers` is accepted and said. Script verbs `edtype` (an edit
appended through Scintilla, so the modified event fires), `edkey`,
`edmargin`. The witness: `examples/editor_events_smoke.zbr` -- an edit,
a Ctrl+S, a margin click, each taken by a tick and counted.

The tenth batch: syntax styling, the Zig section's tokenizer ported.
A language is data (`ZCeLangSpec`: the keyword list, the line and
block comment forms, whether `#` at a line's start is a preprocessor
line, whether `'x'` is a char literal, Zig's `\\` multiline-string
lines and `@builtin` calls, whether a capitalised identifier is a
type) and one tokenizer reads it, one style byte per source byte, the
specs for zebra, c, zig and plain text; the eight style slots and
their One Dark colours are the Zig section's (0xBBGGRR, the easy
mistake). The bytes go to the control as `SCI_SETSTYLINGEX` after a
`setText` and when the control is made over the record's text; an
edit moves Scintilla's end-styled watermark back to where it
happened, and the commit's in-place pass asks for it each frame
(`SCI_GETENDSTYLED` short of the length: pull the live text, restyle;
two messages when nothing changed, as the Zig section polls, since
libui routes no notification for it). `forC` / `forZig` join the
constructors and `forFile` picks by the spec table's extensions
(`.hpp` is c, `.zon` is zig, an unknown one is text). The trace's
editor entry carries a tally of the style bytes read back from the
control with `SCI_GETSTYLEAT` (the first 4096), which is the
instrument: it reads what the control shows, not what the tokenizer
said. The witness counts by hand from the texts and the control agrees
to the byte: the editor example's `def` and `print` as keywords (8),
`main` as a function (4), the string (8), and an appended `def`
restyled by the next frame (11); the styler smoke's three controls
from the IDE plan -- C's `#` inside a string as STRING and `#include`
as PREPROC (a comment count of 33, which a `#` read as a comment would
make 48), Zig's two `\\` lines and `@import` as STRING and FUNC,
Zebra's `${}` inside its STRING with `#` a comment. Two reds seen:
with the restyle gone the edit stays at 8; with the first styling gone
every tally reads 0. Sixteen cases.

The eleventh batch: the three Gui stubs become real, and the hatch.
`g.hotkey(vk, mods)` registers a window chord ((mods << 16) | vk, Ctrl
1 / Shift 2 / Alt 4, the fork's uiWindowOnKey bits) and the window's
key hook, registered when the window is made, consumes a registered
chord before the focused control sees it and queues it for
`g.takeKey()` in order; `g.minSize(id, w, h)` finds the container the
view keyed `id` in the last frame's nodes and sets its minimum through
`uiControlSetMinSize` (the first frame's call finds nothing, as the Zig
section's), and the trace says what was applied on the container's
entry (`begin_vbox(##side min 240x0)`): what the backend did, not the
control's own minimum read back, which the section cannot see without
declaring uiControl's layout. The CodeEditor's hatch `sci(msg, w, l)`
/ `sciStr(msg, w, text)` sends any Scintilla message to the control, 0
before it exists (the Zig section's rule; a hatch call in init is
dropped on both backends). Script verb `winkey:<vk>,<mods>` is a
key-down to the window's hook; like `edkey`, it calls the hook, so the
registration line (uiWindowOnKey to the callback) is the one link no
script exercises -- a real keyboard would. Two more witnesses:
`examples/sci_hatch_smoke.zbr` (0 before the control; SETTEXT through
sciStr and GETLENGTH back, 14; the set text restyled as a C comment by
the commit's dirty check, cm=13 read from the control) and the
compiler's own `examples/table_strip_smoke.zbr` (Ctrl+S taken and sent,
saved 1 a frame later; the side pane's minimum said). Two reds by hand:
the chord not queued, saved stays 0; sciStr sending nothing, len 0 and
one line. Eighteen cases.

Two general things the table example found, neither about tables. A
literal message (`g.every(100, 1)` with `Msg = int`) is a V `int` where
the program's Msg is `i64`: four bytes copied, eight read back, the
upper four whatever the heap held -- the ticks arrived on one run and
not the next. The queue carries each copy's size now and the run loop
zero-extends a smaller copy into the Msg, saying so once; a sum-type
Msg is never smaller. And a class field's declared default (`var
activated: int = -1`) was dropped by the emitter for a class without an
init: the constructor returned `&Model{}`, zeroed. A field's default is
now V's own field default in the struct declaration (`activated i64 =
-1`), at the class site and the struct site alike; the pipeline's
fifteen witnesses unchanged.

What the first run taught, each a line in the section or the build:
V reserves `init` and `cleanup` as module hooks (`fn init() Counter` is
"cannot have a return type"), so `vSafe` suffixes them; a generic
read-back of a sum type from copied bytes must bind the pointer first
(`*(&G(p))` in one expression is emitted as void); a variant value
`Msg_inc{}` passed into a generic parameter keeps the variant's own type
and the loop read garbage as Msg, so the emitter now spells a variant
value as the sum type `Msg(Msg_inc{})` (a no-op everywhere a Msg was
already wanted; the pipeline's fifteen witnesses unchanged); V reads a
`gdi32` link flag as "a GUI app" and then emits a console attach with
`freopen_s`, which mingw's headers do not declare at C99
(`-subsystem console`); the `ui.lib` zig builds in Debug carries 284
calls into the undefined-behaviour sanitizer's runtime, so the section
links `zig-out-fast/lib` (`zig build -Doptimize=ReleaseFast -p
zig-out-fast` in libui-ng, 3m50); libui-ng's Windows backend has C++ in
it (`-lc++`), and `-static` keeps llvm-mingw's runtime out of the exe's
DLL list (without it: libunwind.dll not found); and the static build
needs the Common-Controls v6 manifest beside the exe, the Zig scaffold's
text. The compiler is the mingw clang (llvm-mingw): tcc stops before
the archive, unable to find V's own `dbghelp` library once `-static` is
among the flags (not pursued), and MSVC was not tried.

What it is not: error markers in the editor (a stub on every backend,
the Zig section's too), the tui backend on V (forgone, Sean 2026-10-15:
zigzag has not moved to Zig 0.17 yet, so the Zig one is in the air
too), a manifest the compiler embeds, a `--gui-backend` build the
compiler runs (it says the build line). The hand on a real mouse came
on 2026-10-15: Sean ran three of the witness programs by hand and the
keyboard and the mouse worked, which closes the one link no script
exercises (the hooks' registration with libui). None of the rest was in
the question, which was whether a Zebra GUI program can reach a native
window through V at all: it can, and the diff-over-retained shape is
the same one the Zig section uses.

**A V 0.5.2 generic miscompile, found by the pipeline (2026-10-15).**
Adding one line to the runtime -- `zlist_of[string](out)` in a new
`zdir_walk`, with `out` a local `[]string` -- turned three pipeline
witnesses red: every string-list literal in every program
(`['x', 'y']`) read back as twenty-byte blobs. The emitted V text of
the programs was unchanged (an A/B against the HEAD emitter through a
stash, build, emit, pop), the C compiler was not it (tcc and clang
alike), and the generated C of `main` was identical between the good
and the bad build; what differed was the body V generated for the
instantiation `zlist_of_T_string`: it converted the items to
`json2.Any` (`string_to_sumtype_x__json2__Any` per element) before
storing them, the body of the sum-type instantiation under the string
instantiation's name. The minimal repro is twelve lines: a generic
`of[T](items []T) &Box[T]`, a sum type `Any = int | string`, and in one
function `of[string](['x', 'y'])` followed by `of[Any]([]Any{})`: the
string list prints garbage. The sum-type call first, or in a function
declared earlier, is fine; V master (d67ee55) is fine either way, so
there is no ticket to file, only the 0.5.2 rule for the runtime: no
`zlist_of[string]` call site may come before the first
`zlist_of[json2.Any]` one in the file, and `zdir_walk` builds its list
directly, as `zfile_list_dir` does. The mechanism, found later that
night with an instrumented V build (wiki
`fable/fieldnotes_v-heap-init-stale-expected_2026-10-15`): the checker
re-checks a generic body once per concrete type set and writes each
pass's `expected_type` onto the one shared struct-init node, last pass
wins; cgen's plain `S{}` path recomputes it per instantiation, but the
heap `&S{}` path (`gen/c/struct.v:592-633`) keeps it whenever it is
nonzero, so the string instantiation inherits the sum type's and the
array-to-sum-type promotion fires. Every runtime container is a heap
init, which is why one call site reached every program; the condition
is a `&Generic[T]{}` init in a generic function instantiated with a
sum type and one of its variants, the variant's instantiation checked
first. The pipeline's fifteen witnesses
are the detector; v_poc2's names line was the one that spoke. One
lesson about the A/B: the emitter reads `selfhost/zebra_rt.v` before
the copy beside the exe, so a first A/B that swapped the copy beside
the exe compared the new runtime with itself and said "not the
runtime" -- an instrument that cannot see, reporting the reassuring
answer, until the emission diff showed the runtime block as the only
difference.

**zebra-ide through the V target (2026-10-15).** The largest real GUI
program there is -- Sean's IDE, 5,383 lines of Zebra over libui-ng and
Scintilla, talking to `zebra lsp` and `zebra debug` over pipes -- was
the next question, since the TUI was forgone and the mouse was proven.
Its first emission refused seventeen constructs of three kinds: the
optional chain `?.` (thirteen sites, all JSON reads), `sys.spawnPiped`
/ `spawnPipedIn`, and `Dir.walk`; and five of its headless tests passed
on V as they were (two of them, naming Gui, with the libui section).
One of the others, `icons_test`, is a `zebra test` file -- test_ defs,
no main -- and the V target built it and ran NOTHING, exit 0: a green
from a runner that never ran. A root without main whose defs are tests
now gets a main that runs them in order and reports as the Zig runner
does (`3 passed, 0 failed` on stderr), saying first that a failing
assert ends the run (a panic on V, where the Zig runner counts it and
goes on). The chain is V's if-guard, bound on lines before its
statement -- the base first, then the guarded read -- because V's guard
takes a call or a name and `or { }` follows a call or a name, neither
an if-expression; the read's temporary is typed as the base's inner
type so a JSON read on it is spelled as one, and the chain's own type
is an arm of `vTypeOf`, so a chain used as another chain's base is
typed too; the else arm is a bare `none` when the read is a plain
value (V infers the option, and a cast there is refused) and the read's
own option type spelled when the read is an option already (V did not
unify a bare `none` with `?&ZList[...]`). `sys.spawnPiped` is
`ZSysProcess` over V's `os.Process` with redirected stdio: `write` is
`stdin_write`, `readAvailable` drains `stdout_read` (which peeks first,
so it never blocks) a few blocks per call, `isRunning` polls
`is_alive` and reaps the code; `closeStdin` is the one method
`os.Process` cannot do (no per-pipe close): accepted and said once per
process, the child ended by the caller's kill, as the IDE's transport
does after a short wait. And a program that is not there: V's
`os.Process` on Windows prints "failed CreateProcess" and EXITS the
whole program, which is what the IDE did at its first `zebra lsp`
without a zebra on PATH; the runtime resolves the program first (a bare
name through PATH, a path by its existence) and hands back a dead
handle, Zebra's contract. `Dir.walk` is `os.walk_ext` with the slashes
turned (the Zig shape), built directly rather than through `zlist_of`
-- the generic miscompile above. Then the IDE itself: its own
`sci.zbr` declares `SCI_SETCODEPAGE` and the rest, which snake-case to
the section's own constant names, so the section's are `zsci_*` /
`zscn_*` now; `Timer.start()` is `ZTimer` (`time.since`, microseconds
and milliseconds); a struct's container field without an initializer
is the empty container (V wants every reference field initialized;
Zebra's zero value is the empty list); and `xs[i] = v` on a container
was spelled as the read (`.at(i) = v`), which V refuses as an lvalue,
and is `set()` now, a compound assignment reading through `at()`.
`tools/v_ide_check.sh` is the witness: the IDE's seven headless tests
pass through V exactly as the IDE's own gate expects them (sci,
buffers, textops, ignore, keys, coverage's four, icons' three), the
IDE builds (3.9 MB), and runs scripted from its own directory: without
a compiler its status line says it could not start `zebra lsp` and it
goes on; with `ZEBRA_COMPILER` naming the Zig-built compiler, the
status line reaches "zebra lsp" by the fourth tick -- the LSP's
initialize handshake over V's pipes. The next rung came the same night:
the tests that spawn the compiler -- gates_test, tests_test, tools_test,
lsp_client_test and rename_workspace_test (the multi-file rename loop
end to end) -- pass through V too, with ZEBRA_COMPILER naming the
Zig-built compiler, after three more findings: a finished child read as
exit -1 (V's `is_alive` only looks; `wait` fills the code, so the
runtime waits once the child is seen gone), `Dir.create` (the Zig
backend's createDirPath), and a triple-quoted Zebra string emitted with
its `"""` delimiters kept (tools_test's manifest began with three
quotes and would not parse; a doc string is now the Zig backend's
content, the delimiters and the newline after the opening one off, and
a raw string's backslashes are literal). Twelve of the IDE's gate
steps run on V; the three that cannot are model_test (the tui backend,
forgone), dap_client_test (lldb-dap, which the IDE's own gate skips
here too) and cross_lsp_test (clangd and zls). Not seen: the IDE with a
hand on it through V (the window opens and paints; typing, squiggles
and the debugger are a session with Sean).

**The engine's headless tests as the ladder (2026-10-15).** After the
IDE, the largest set of real programs there is: `tools/v_engine_check.py`
takes every test root `build.zig` names (through the engine's own
`tools/affected_tests.py`), keeps the 95 whose root is a Zebra source <!-- doc-lint-ok: the GameEngine's own tool (C:/Projects/GameEngine/tools), not this repo's -->
(the other 255 are Zig-rooted host tests, counted, never guessed), emits
each from the engine root with `--module-path zbra`, moves the `.v` out of
the engine tree at once, builds it with V, runs it from the engine root
and diffs its stdout against the Zig-built test's (`zig build
run-<name>`, or the executable the last suite left in the cache when
there is no step), measured durations normalised, refusals and V errors
ranked by the roots they touch. Five rungs in an afternoon: 70, 85 (a
false 80 between, from a patch the regen had refused), 88, 89, then
**92 of 95 identical**, the pipeline 15/15, the GUI witness 18/18 and
the IDE check green at each. What the rungs found, in the order the
counts chose:

- **An evaluation-order bug in the emitter.** A temporary bound for a
  mutating call on a call's result (`tracks.get("swing")!.isPlaying()`)
  was hoisted before the whole statement -- ahead of the earlier terms'
  side effects and outside the `and` / `or` short-circuit. character_test
  read the track before `play("lunge")` made it; net_mirror_test fetched
  the player before the pump rebuilt it; both looked like runtime
  divergences and were one emitter fault. An `and` / `or` chain whose
  later term hoists lines is now a bound boolean updated inside an `if`
  with those lines inside it (`chainStr`); the same hazard in other
  expression shapes is noted, not closed. The instrument that found the
  unwrap: number every `zunwrap` in the emitted main (`zunwrap_at(N,
  ...)`) and print the site -- V's own backtrace stops at the helper.
- **A flat local list.** A loop variable, a for-num counter and an `if x
  as y` binding stayed in the emitter's local list past their block, so
  a later `capture var r = rec` in the same function read as a
  re-declaration and was emitted as an assignment (minigames_test: `for
  r in tremor.ranges` then the capture; the mutable-element loop added
  its variable twice). Block-scoped names leave the list at their
  block's end (`popLocal`).
- **V 0.5.2's json2 keeps the escape sequences inside object keys** (a
  key `Iron \"Spear\"` reads back with its backslashes and encodes
  doubled); master is fine. The runtime unescapes keys after a decode.
- **The engine's own test tool.** `tools/affected_tests.py` mapped <!-- doc-lint-ok: the GameEngine's own tool (C:/Projects/GameEngine/tools), not this repo's -->
  `.root_module = tmod` to the LAST definition of a module variable
  `build.zig` reuses four times, so datastore_test's root read as
  voting_test's (the F42 class): the nearest preceding definition now,
  GameEngine 10b9f61.
- The smaller ones: an enum member typed (an optional-vs-enum compare
  through `zopt_eq`); a local named like a builtin namespace (`sys`) is
  the local; `for ... if` emits a `continue` at the body's head in every
  loop form (the list form was missed on the first pass: a filter a loop
  silently drops is worse than a refusal, and the second pass asserts no
  body is left unfiltered); the chained JSON index `j["a"]["b"]?`
  propagates the inner result and is typed; `f() catch nil` is the option
  declared by its type and set inside a guard on lines before the
  statement (V takes no result type as a generic argument, and its C
  stage miscompiles an if-expression over a result guard with a `none`
  arm); a throwing call as a statement propagates; Math.exp / Math.log,
  Dir.delete; Tcp refused by name; a def whose snake name is a class's
  constructor name is suffixed; two module-level vars that snake-case
  alike are numbered; a raw string takes the escape path (the lexer
  keeps its text pre-escaped for the Zig literal; spelled byte for byte
  it doubled every backslash, and tuon_story's 80-column rows read 11
  per 9).

The three that stay: net_figures_test prints a HashMap's entries in
iteration order (Zig's unordered, V's insertion-ordered; Zebra does not
specify one), tween_create_test wants a thread's Atomic and a call on a
call's result, and the devtools inspector wants a TCP client the runtime
does not have. Two lessons of the afternoon about the tooling: a Bash
heredoc turns `\t` into a tab (twice, through the quoted form too), so
a patch that carries an escape goes through a file the shell never
reads; and a pipeline whose regen refuses leaves the previous compiler
in place, so a ladder run after it measures the wrong build unless the
refusal is read first.

**The fixed point (2026-10-13).** `zebra_v --target v selfhost/main.zbr`
is the V backend emitting itself. Generation 0 is the Zig-built
compiler's emission of the backend's own source (61,627 lines of V);
generation 1 is a V-built compiler's emission of the same source;
generation 2 is the compiler built from generation 1 emitting it again;
generation 3 the compiler built from generation 2. **Generations 0, 2
and 3 are one file** (sha256 705ff021...). Generation 1 differed from 0
in two lines because the binary that wrote it predated the last emitter
change (the globals' shape), and its successor carried the change: the
difference was the source's, not the host's. The compiler built from
generation 2 emits the whole compiler to Zig byte-identical to the
Zig-built one, as its predecessors did. So: a Zebra compiler whose host
language is V, built by a Zebra compiler whose host language is V,
reproduces itself and reproduces the Zig-hosted compiler's output.
`C:/Projects/v-dist/fixed/` keeps the generations; `vbin/
zebra_v_none_debug.exe` is generation 2.

Re-run on 2026-10-15 after the week's emitter changes (the chain, doc
and raw strings, index assignment, the test runner, field defaults,
Timer, the GUI section): generations 0 to 3 are one file again (sha256
09c984e4..., 63,227 lines, fifteen refusals in main.zbr where there
were sixteen), each V build of the compiler four seconds under tcc, and
generation 2's `--emit-zig` of the whole compiler is 14/14 identical to
the Zig-built compiler's. `C:/Projects/v-dist/fixed2/` keeps them; the
script is the scratchpad's `fixed_point.sh` (emit, build, emit, three
times, then the Zig comparison, refusing at the first step that fails).

## The engine's first modules (2026-10-13)

Sean's stress test: the game engine (`C:\Projects\GameEngine`, `zbra/`
and `game/mm/`) through the backend, from the engine root with
`--module-path zbra`. Measured as they stood: `zbra/signal` (60 lines)
clean; `zbra/instance` (973) and `zbra/tween` (445) wanting interfaces
and a type alias; `game/mm/health` (362 lines, which folds in **21
modules**: the workspace, the instance tree, the GUI scene loader, the
player handler, the shop, the datastore) wanting untyped list literals,
the stream type and much that only showed once the first were in.
Twenty-eight rounds:

1. **Interfaces.** `interface I` is V's interface with every method under
   `mut:` (a class's methods are all `mut self`); `implements` emits
   nothing (V's interfaces are structural); an interface-typed parameter
   is `mut`; an interface's methods have signatures and return types like
   a class's. A `type Alias = Base` resolves to its base wherever
   named (V's `type` makes a distinct type); one with a `where`, or with
   parameters, is the base too, and a local declared with it is tested
   once by `zr_alias_check_<name>` (GH-180). An untyped list literal takes
   its first element's type.
2. A name that is a V import (`time`) or a V type (`map`, `string`,
   `int`) is suffixed. **Capture closures** declare their captures at the
   capture point (`capture var rc: RoundControl = this` is `mut rc :=
   self` before the `fn [mut rc]`), as is when the value is the name
   itself, assigned when a capture already declared the name. A method's
   return type is keyed by its owner too and read by the receiver's type.
   **A signature that cannot fit the call** (more arguments than
   parameters, a named one it lacks, a missing one without a default)
   was matched by name to another declaration's: Zebra's checker already
   accepted the real callee, so the arguments go by position. `SqliteDb`
   and `SqliteRow` are runtime types whose every call panics (no sqlite
   on this backend); `Random.new(seed)` is a seeded xoshiro256++ whose
   sequence is **not** the Zig backend's (a known divergence). **Zebra's
   own narrowing**: after `if x == nil: return` or inside `if x != nil`,
   Zebra reads a nilable local -- and a field of `this` -- as its inner
   type; the emitter tracks the narrowed names per block and spells a
   narrowed read as `zunwrap(?T(x))`, right in every position because V
   never narrows here (the nil check is `zis_none`); an assignment
   un-narrows; a re-check reads the raw name.
3. **A module-level var declared in more than one module** is
   `<module>_<name>` wherever declared or read: three modules' `_registry`
   collided in V's one namespace and the reads crossed (a player handler
   typed as a menu button). A call through a function-typed value (`h(x)`
   with `h` of a `sig` type) takes the sig's signature.
4. **A lambda's nested emitter inherits the whole context** -- it
   inherited nine tables of forty; inside a closure a call's result had
   no type, so a mutating call on it was not bound and an `as` over it
   not `mut`.
5. **A user type's own method comes before the stdlib table.** The table
   (contains, add, get, set, keys, ...) was consulted by name first and
   took a `TagList.contains(inst)` for a string's. The expression-
   statement path that bound a call-result receiver itself went: the
   method emitter does it, with the type.
6. `x.toString()` on a user type is V's `str()`; `opt == value` (Zebra
   compares a nilable with a value) is `zopt_eq`.
7. **A def that is nilable AND throws** (`def f(): T? throws`; V has no
   `!?T`) returns `!ZOpt[T]`, a two-field wrapper in the runtime: `return
   nil` is `ZOpt[T]{}`, `return x` wraps, and `f()?` at a call is
   `zopt_of(f()!)`, V's option again; the type table keeps `!?T`.
8. **Zebra's Json idioms**: `p[key]?` and `arr[0]?` are subscripts on a
   Json value (helpers returning V's result); a Json value converts by
   the type of the local, parameter, field or cast that receives it
   (`var sx: float = arr[0]?` is `.f64()`, a str `zjson_str`, a
   `List(JsonValue)` `zjson_list`), so the signature table now carries
   the parameters' types; a for-in over a Json value iterates its array;
   literals have types.
9. Three faults of my own found on the way: the return-type pass
   recorded a throwing def's type without its `!`, so no `?`-call was ever
   typed as one; a bare call to a method of the enclosing type lost its
   return type when free functions were re-keyed; the definitions pass
   ran after the return-type pass it feeds.
10. **Two sigs of one shape are one V name** (vlang/v#30282). The health
    test's V check was clean and its C stage failed on `undefined symbol
    '..._add_T_anon_fn_'`: V instantiates a generic struct's methods
    **once per resolved type** and calls them under each alias, so with
    `sig VoidCallback()`, `sig JoinHandler()` and `sig CleanupFn()` all
    `fn ()`, the second and third aliases' `ZList.add` -- and `get`,
    `count`, every method -- were declared and never generated. Ten
    probes pinned it to seventeen lines: a cast at the call site and a
    named function in place of the lambda fail the same way; two
    aliases of different shapes, of `int` or of one struct work, and a
    direct `<<` works. The emitter keys every sig by its V shape (the
    parameter types with their `mut`, the return) and spells a sig
    whose shape an earlier sig owns by the owner wherever it is named;
    its own declaration is a comment naming the spelling and the
    ticket. The cost is nominal: two Zebra sigs of one shape were
    distinct types on the Zig backend and are one here, which no Zebra
    program can tell apart without overloading, which Zebra has not.
11. **A keyed try is the member's.** With the C stage through, the V
    binary ran the health test to "all ok" with the harness's two death
    lines and 2 Health components to the harness's 19: a Json value's
    keyed try (`n.tryList("tags")`, `p.tryStr("name")`, `v.tryFloat("x")`)
    was spelled as the bare `zjson_try_X(v)` with its key dropped, so
    the GUI scene loader asked each node whether it was itself a list
    and registered no tag, and the export's seventeen tagged instances
    never reached the Framework. The Zig backend has two families
    (`_json_self_X(v)`, `_json_try_X(v, key)`); the V runtime now has
    `zjson_tryk_X(j, k)` beside the bare six, chosen by the argument
    count. The count in the test's last line is why this was seen at
    all: "all ok" alone would have passed it.
12. **The second batch** (tags, guiscene, guitree, player_handler,
    round): tags and guiscene identical at once; guitree and round
    wanted `.sort(def(a, b): bool = ...)` and `.sortBy(def(a): K =
    ...)` with closures -- the runtime's stable insertion sorts
    (`zlist_sort_with`, `zlist_sort_by_i64 / _f64 / _str` by the
    lambda's return type; the Zig backend's `std.mem.sort` is stable,
    so ties keep their order on both); round wanted a list literal to
    have a type (its declared element type, else its first element's),
    so `for p in [p1, p2, p3]` over class references takes the mutable
    index loop (V: "`p` is immutable"); and player_handler DIVERGED, as
    the previous report's least-confident item said it might: json2
    parses every number as f64 and `zjson_try_int` returned the
    truncation, so the scene loader's `attrText` spelled a
    SpeedReduction of 1.6 as "1" and Iron Armor walked at 0.99 against
    the harness's 0.984. The Zig backend's `_json_as_int` is null for a
    float with a fraction; the V runtime's is now the same. All five
    identical after: 1, 1, 1, 6 and 1 lines.
13. **A local named like any module's global is renamed.** The health
    test's `-prod` build failed in V's checker with "duplicate of a
    const name `step`": TweenClock.update's local `step` against
    diffusable's `const step = 0.1`. Zebra scopes a module's globals to
    the module; V's one file has one namespace, and the shadowing is a
    WARNING that `-prod` refuses as an error (the debug build carried
    it silently). Isolated by flag (`-prod` alone, not `-skip-unused`),
    by a rename (the one local clears it) and by a 60-line ddmin (the
    const at its end): not a V bug. The emitter collects every emitted
    global name after its other passes and renames a local of that
    name `step_v`, as a local named like a function already was. Every
    engine emission now passes `-prod -check` clean, and the health
    test builds under `zig cc -O3`.
14. **An assert is never V's assert.** The first thing the `-prod`
    binary did was lie: one line, "all ok (20 Health components)",
    against the harness's three lines and nineteen. V's `-prod` drops
    `assert` statements, condition and all, and the engine's tests put
    the act inside the assert (`assert mh.damage(hit(50.0, c)) ==
    "Dead"`), so no damage was dealt, no death printed, one component
    never removed. An MSVC `-prod` build showed the same, so not the C
    compiler. A Zebra assert is evaluated in every build (the Zig
    backend panics `assert failed at f.zbr:12: msg`); the emitter now
    spells it `if !(cond) { panic('assert failed at <file>:<line>: '
    + msg) }`, the condition rendered once. Both `-prod` binaries print
    the harness's lines now. The Zebra session confirms this is the
    language's own contract, gated on the Zig backend: contract mode
    asserts that an `assert` survives `--turbo` and `--release` ("a
    check the author wrote to RUN"), so the two backends mean the same
    thing by the word. The lesson the round leaves: a build that
    succeeds is not a witness -- round 13's `-prod` build "worked" too --
    only a run diffed against the control is, and a test whose acts
    live inside its asserts is one a build flag can hollow out.

**The demo, rounds 20 to 28.** `game/mm/demo_test` builds the whole
monster mayhem demo as the host does and steps the autoplay's first two
minutes: 19,000 lines of V, 168 lines of output, the vote, the map, the
spawns, the figures, the creators, the fort, the night, the round's end
and the next vote. It went from "cannot register struct TweenInfo" to
byte-identical in nine rounds, each one V error or one wrong line
deeper, every existing witness identical throughout:

15. **Two modules' same-named types are renamed in the source.** V has
    one namespace per file and the demo's module set declares nine
    type names twice (gui's TweenInfo struct against tween's class, two
    TweenServices, the easing enums, Weld, Seen, NotifyLog, CameraMode,
    MessageHandler). The emitter has forty type-name sites and the
    front end no generic walker, so the route renames `<Stem>_<Name>`
    in each module's SOURCE TEXT before parsing it again, by the
    lexer's `id` and `open_call` tokens (a name followed by `(` is its
    own kind), in the declaring module and in every `use ... exposing`
    that names it -- Zebra's own resolution -- and the parser, the
    resolver and the emitter never meet the collision.
16. **Scopes, captures, tuples.** A statement list restores the local
    names and renames it declared (a capture declared in one loop body
    was "already declared" in the next); a capture of a renamed local
    takes the local's V name; a constructor call has a type, so a list
    literal of them is typed; tuples are the runtime's `ZTuple2 /
    ZTuple3` (V: a generic parameter is exactly one capital letter and
    `C` is reserved), the literal V infers, `t.0` is `t.f0` -- the
    engine's four stubs were that one tuple counted at three sites.
17. **A name in scope wins over a module of its name** (the engine's
    modules are common nouns: tween, character, health, door), else
    `tween.step(dt)` was a bare call; Zebra's `else if` is V's flat
    `else if` when its condition renders without a temporary (a probe
    render in a cloned context decides; the autoplay's seventy nested
    elses passed V's depth of forty); `str.bytes()` is a List(byte); a
    constructor's bare `return` is `return self`; a narrowed read is
    bound before a mutating call and reads as its inner type; a free
    function or a global resolves by the `use ... exposing` that names
    it, not the use lines' order (build_tools got math's snapToGrid
    for building's); DateTime is a builtin namespace; `x != nil` is
    parenthesized as an operand; a unary or binary expression has a
    type (`var best = -1` is i64, not V's int).
18. **A seeded Random samples as the Zig backend does.** The vote's
    winner differed: the generator was Zig's (xoshiro256++ by
    SplitMix64) but the sampling was not. Zig's `intRangeAtMost` is
    `lo +% uintAtMost(hi -% lo)`, `uintAtMost` is `uintLessThan(n + 1)`
    (Lemire's multiply-shift with rejection, a draw consumed even for
    lo == hi), `float(f64)` takes a draw's leading zeros as the
    exponent; ported bit for bit (four 32-bit products for the 128-bit
    multiply, checked against Python). A `Random.new(42)` probe prints
    the same fourteen lines through both backends. The module-level
    `Random.randInt` is entropy on both.
19. **A capture of a reference is declared through its pointer cast**
    (vlang/v#30348). The creator's eight edits re-dressed nothing:
    inside a closure capturing a heap reference with `[mut self]`
    (every try block's body is one), `mut demo := self` copies the
    struct while `typeof(self)` says `&MmDemo`; `&MmDemo(self)` keeps
    the pointer. Found by prints inside the emitted V -- addresses and
    `typeof` -- in three probes and no regen.
20. **Every emitted slice bound is cast to int** (vlang/v#30352). Under
    MSVC, with or without `-prod` -- and a bare `-prod` picks MSVC on
    this host, so every "tcc -prod" build of the night was MSVC's --
    a string slice with `i64` bounds panics for an end that is in
    range; tcc and clang are right. Five lines pin it; the demo built
    `-prod` under MSVC had stopped after four lines at mapSlug's
    substring. The prod reference is zig cc; tcc is the debug lane,
    and V's own word is that tcc is not meant for `-prod`.

**What the demo costs** (the autoplay's first two minutes stepped, 168
lines, measured with the scratch measure.ps1 from the engine root,
three runs each). Overnight on an idle host the readings were stable;
the daytime readings of the optimized binaries spread two- to fourfold
because the host was in use, so those are given as best to worst.

| build | wall | peak memory |
|---|---|---|
| Zig harness, Debug (`zig build run-demo_test`) | 28.2 to 37.1 s | 808 MB |
| Zig harness, ReleaseFast | 2.6 to 5.2 s | 805 MB |
| V, tcc, no collector | 33.0 to 35.6 s | 1,059 MB |
| V, tcc, Boehm | 31.0 to 32.1 s | 240 MB |
| V, zig cc -O3 `-prod` | 7.4 to 29.6 s | 1,051 MB |
| V, MSVC /O2 `-prod` | 22.9 to 57.2 s | 1,052 MB |
| V, zig cc -O3 `-prod`, Boehm | 14.7 to 16.8 s | 174 to 181 MB |

(The datastore test, SQLite real, prints the harness's one line under V
too; it is part of the engine batch now.)

Reading it: unoptimized V under tcc runs the demo at the Debug harness's
speed; the collector returns four fifths of the memory at no speed
cost; the optimized Zig harness is five to ten times faster than its
Debug build, and the best optimized V binary (clang via zig cc) is two
to three times behind it; MSVC's build is behind clang's. A quiet-host
rerun of the optimized row is owed before the ratio is quoted as more
than a first read. The collector under clang does not crawl on the demo
(the crawl seen on the compiler-emit workload was that workload's): the
optimized build with Boehm has the lowest peak memory of the table, so
the collector is a switch in the shipping build too, at the cost of a
five-minute compile of the 37,000-line C with -O3.

21. **SQLite is real** (round 31). Zebra's `SqliteDb` / `SqliteRow`, the
    engine's datastore and the game's player store, were runtime stubs
    that panicked; they are V's `db.sqlite` now, over the same vendored
    amalgamation the Zig backend links (copied from the pinned compiler
    worktree's `vendor/sqlite` into V's `thirdparty/sqlite`; no
    download), `?` parameters through `exec_param_many`, rows read by
    column name. The section is inlined, and `db.sqlite` imported, only
    into a program whose emitted body names the runtime's sqlite
    symbols (a text check on the body), so a program without a
    database neither imports nor compiles the 9 MB of C; the demo and
    the datastore test carry it, the compiler and the small tests do
    not. The datastore test prints the harness's line under V. Sean's
    rule (2026-10-02): a mechanism the game's code uses must be working
    and under test, never skipped -- this was the last stub.

Two V rules met on the way: a local may not bear an imported module's
name (`rand`, `bits`), and `-prod` makes a warning an error. One
instrument fix: a chain now stops at the first red witness of the
pipeline's report, and the engine batch's diff normalizes every
millisecond count in the text (the demo prints five load timings).

**What runs.** `zbra/signal_test`, `zbra/instance_test` and
`zbra/tween_test` -- each with its own `main` -- print the same lines on
both backends (1, 1 and 10 lines). `game/mm/health_test` (222 lines, the
Health component's whole behaviour over the exported GUI scene: damage,
armor, regen, death, kill rewards) runs under V and prints the harness's
three lines byte for byte -- the two death notices and `all ok (19
Health components)`, seventeen of them the export's tagged instances
bound by the Framework at `begin()`, two the test's own. Its control
comes from the engine's own harness (`zig build run-health_test`),
since the Zig backend's `--module-path` cannot build a driver that sits
outside the module directory; the V run is from the engine root, where
the scene file is. The demo test (the whole demo, two minutes stepped,
168 lines) prints the harness's lines byte for byte with its five load
timings normalized. Built with `-prod` under MSVC (what a bare `-prod` picks on this host)
and under `zig cc -O3` (11.6 and 19.5 s), the health test prints the same
three lines; it is
startup-bound (150 to 300 ms, 8 to 17 MB) on the Zig harness, tcc,
tcc with Boehm and zig cc alike, so it gives no performance signal --
a read needs a longer workload. The four refusals in the 21 modules stand (three
stream-typed fields and one tuple literal, each a stub that panics if
reached) and nothing in the test reaches them. The V compile of the
health test is 9,000 lines of V and about two seconds with tcc.

22. **No bare local names in `selfhost/zebra_rt.v`** (2026-10-26). The
    runtime is compiled into every program's module, so a local or a
    parameter there shares one namespace with every program's consts. V
    0.5.2 silently lowers `&tmp[0]` against `_const_main__tmp` when they
    collide (the engine's scene_loader and hotreload rows failed in the C
    compiler after d67ee8d, whose `zfmt_val` had a local `tmp`; a witness
    declared a const of that name); the emitter's rename (13) does not
    reach hand-written runtime code. Every runtime local and parameter
    carries a prefix (`zf_` in the zfmt functions; cb86c82). The positive
    control is `examples/v_poc9_fmt.zbr`: it declares module consts named
    after the formatter's former locals (`tmp`, `buf`, `len`, `pos`, `out`)
    and prints them, so a bare name returning to the runtime fails the
    example lane in the C stage, as d67ee8d's did when the control was run
    against it. The lane also refuses V's "duplicate of a const name"
    warning outright (`CONST SHADOW`), so any program const meeting any
    runtime local is a red, not a warning in a log. The rest of the file
    followed the same day: `tools/prefix_rt_locals.py` prefixes every local
    and parameter of every top-level fn with `zr_` (418 names in 181 of the
    200 functions), renaming whole words except after a single `.` (a field
    or method; after a range's `..` it is a local), before a `:` that is not
    `:=` (a struct literal's field), inside a string's plain text (but inside
    its `${...}`) and inside a char literal; it refuses to write if its own
    re-scan still finds a bare name, and `--control` proves each case on a
    scratch fn. Two bugs the lane caught in its first cuts, each now a
    control case: a char literal's `b` renamed (the literal was skipped but
    never cut out of the code segment) and `i` after `..` left bare (the
    dot rule). The control consts are the broad set now: the formatter's
    four and the file's fifteen most common former names (`buf`, `pos`,
    `m`, `out`, `x`, `c`, `r`, `n`, `p`, `old`, `i`, `s`, `k`, `b`, `l`).

## Main merged, the workarounds out (2026-10-13)

The Zebra session fixed BUG-559 and BUG-560 on main (3133ec1; the cause
corrected from what this note recorded above: the `*const` was the
INNER receiver, which the mutation scan never reached through a call
used as a receiver, and `inferExpr` typed only Math.abs / min / max, so
a `Math.floor(...)` result was unknown and hoisted), with BUG-561
(5e14144) and BUG-562 (68e80e3). Main is merged into this branch
(6fd6626: a clean textual merge, and the pipeline's fifteen witnesses
identical on the merged tree with the regen leaving it unchanged -- the
semantic check a clean merge does not give). The two workarounds are
out: the route's local that stood in for `res.source.len` read through
the imported class, and the third example's floats bound before
`.toInt()` -- `Math.floor(2.7).toInt()` is written as Zebra writes it
and prints the same on both backends. Still open on main from the same
night: BUG-563 (a list of lambdas types as List(str)), BUG-564 (a
statement lambda's indent inside a multi-line call), BUG-565 (`@[...]`
only inline after `in`); none is in this backend's way yet.

## V master's new compiler (2026-10-13)

Sean's question -- V's other compiler, the one with the flat AST and the
SSA path, is the better place to focus; had I tested its optimized
output? -- had the honest answer no: every number above came through
0.5.2's classic compiler, and the optimization was the C compiler's. So
master was built here (`C:/Projects/v-master`, commit 37b596b: seven
attempts, the Windows bootstrap being broken today in three ways -- the
module cache's native object that nothing on Windows builds or links,
MSVC's 16 KB string-literal limit on the generated second stage, and
Clang always given a MinGW target it has no sysroot for (vlang/v#30493,
#30494 and #30495, each through the review protocol, which corrected
two of the three causes before they went out) -- and finally built through a
`clang` shim onto zig cc that spells the mingw target as zig does,
passes `-fwrapv -fno-sanitize=undefined` since zig cc traps the signed
overflow V's literal parser relies on wrapping through, and compiles the
module cache's one native source alongside a stage) and our emitted
programs put through it.

Master moves, and the lane follows it (2026-10-14, 02:49): pulled to
d67ee55 (a shallow fetch and reset; the previous binary kept beside it
as `v_37b596b.exe`) and bootstrapped through the same shim in seven
minutes (`cmd //c ".\makev.bat -clang"` from the checkout: cmd on this
host does not search the current directory for a bare name). Under
it: vlang/v#30352 is fixed (3887674e, the i64 slice prints the right
character under MSVC; 0.5.2 still has it, so the emitter's `int()`
cast on slice bounds stays until the pin moves); #30470, #30471 and
#30473 reproduce unchanged; both lanes are green, eleven of eleven
under tcc and eleven of eleven `-prod` through zig cc. The `-prod`
builds took two to twenty-five times longer than under 37b596b
(signal_test 8m37 against 20 s, the demo 7m22 against 4m06), but the
Zebra session's gate was running alongside them, so that is not a
reading of master. One thing master does now that it did not: when
the new compiler's C fails to compile, it keeps the failing C, the
compiler's name and its output under `%TEMP%/v_0/v3_fallback_<pid>.c_error/`
and looks for a V 0.5.2 "fallback" build (`make v1`) to retry with,
which this host has not -- so a failure under master could one day be
masked by a silent retry through the classic compiler, and a lane
that reads "IDENTICAL" would then be reading the old compiler's work.
The lanes' logs say which compiler compiled (the fallback message is
printed when it is tried), and that line is now part of what to read.

What master's new compiler is, read from its sources: a flat AST, a
transformer, `markused` dead-code elimination, a direct emitter to C
(`cleanc`), and under `-prod` `-O3 -flto` per unit with content-cached
objects and a profile-guided build script; V's own optimizer -- mem2reg,
dominators, phi, fold, dce, a verifier, MIR lowering -- exists only on
the ARM64 native path, macOS only. On this host its code quality is
still clang's or MSVC's, on cleaner C with the dead code gone first.

**The dialect it demanded**, rounds 32 to 36, all of which keep every
0.5.2 witness identical: an option cast to its own type is refused
(`zopt_id(x)`, an identity function, in its place); a mutable binding of
an element reached through an immutable temporary is refused (`unsafe
{ }` around the index loop's binding); a narrowed read is spelled by its
TARGET -- the function form `zunwrap(zopt_id(x))` by default, since
0.5.2 miscompiles V's `or` form used directly as a call argument of a
generic-struct pointer type, and V's `x or { panic }` bound to a
temporary first where the value flows into an interface, since master
loses the method table of a value that comes out of a generic call
(vlang/v#30470) or of a field read in `or` form inside a closure
capturing `[mut self]` (every try block's body; the shape is on the
ticket); an option of a struct reference into an option of an interface
gets no conversion (vlang/v#30471); an option- or result-typed global
declared without an initializer is emitted type-erased (vlang/v#30473:
six lines), so the emitter's `__global` block carries `= ?T(none)`; and
`os.system` is deprecated, an error under `-prod`, so the runtime's
`sys.execInherit` runs through `os.new_process`. All three master
tickets went through the review protocol first.

**What runs under master:** every engine program the 0.5.2 lane runs --
signal, instance, tween, health (21 modules), tags, guiscene, guitree,
player_handler, round, datastore (SQLite) and the whole demo (168
lines) -- all identical to the harness under master's compiler with
tcc, in one scripted lane (`v_master_tests.sh`) -- and all eleven again
built `-prod` through zig cc under master (`v_master_prod.sh`, 1m17 to
4m06 a build), identical to the harness. The master lane is a peer of
the 0.5.2 lane now: `v_round_master_chain.sh` runs both master stages
after the 0.5.2 stages, so a round that breaks either dialect is red. Master's checker takes 3m16 on the demo's 37,000 lines where
0.5.2's takes 44 s. Master's `-prod` through zig cc first failed its
link on long-double math and `isnan` symbols; that was not the module
cache (a build without it fails the same), not zig's libc (a test
program using the names links) and not the generated C (the kept C has
none of them) -- master passes `-O3 -flto` inline for its unit compiles,
and zig cc's link loses exactly those symbols under LTO, the loss the
compiler-binary work had met in the response file; with `-flto`
dropped everywhere the optimized master binary through zig cc **builds
in 5m13 and runs the demo identical**. Its timing on this host came back
INVALID from the guarded instrument (another session's daily gate at 37
to 65 percent), which is the instrument working. **`-prod` through MSVC builds and
runs the demo identical** (4m12 to build), and that is the first
optimized number from the new compiler, on the same busy daytime host as
the table above, three runs each:

| build | wall | peak memory |
|---|---|---|
| V 0.5.2, MSVC /O2 `-prod` | 7.9 to 9.7 s | 1,054 MB |
| V master, MSVC /O2 `-prod` | 4.6 to 12.0 s | 1,096 MB |

**Retracted the next night:** "master 1.7 times faster" was noise. The
machine is a 15-watt laptop processor (i5-8365U, 1.6 GHz base, turbo to
about 4.1) whose clock a load reading cannot see: the same binaries ran
2.6 times slower one night than the other at a reported 0 percent, a
fixed loop took 11.7 s and then 2.1 s back to back. So the optimized
rows were re-measured round-robin -- every row in every round, a fixed
calibration loop first -- which cancels the drift in the ratios:

| round (calibration loop) | Zig ReleaseFast | V 0.5.2 zig cc -O3 | V 0.5.2 MSVC /O2 | V master MSVC /O2 | V 0.5.2 zig cc -O3 + Boehm |
|---|---|---|---|---|---|
| 1 (7.7 s) | 7.2 s | 16.9 s | 7.4 s | 6.2 s | 6.0 s |
| 2 (5.6 s) | 2.6 s | 6.7 s | 6.9 s | 9.5 s | 4.3 s |
| 3 (3.9 s) | 2.5 s | 3.7 s | 6.2 s | 4.8 s | 5.6 s |
| 4 (4.5 s) | 2.2 s | 6.6 s | 5.1 s | 7.1 s | 4.5 s |

What resolves: the optimized Zig harness is the fastest in every round,
by 1.5 to 3 times over any optimized V build; the optimized V builds
are indistinguishable from one another on this instrument (zig cc,
MSVC, master's MSVC, Boehm's all swing twofold within a round); and the
memory column, which is deterministic, stands as the solid result --
Boehm at 174 to 181 MB against 1.05 to 1.10 GB for everything else. A
master-versus-0.5.2 speed difference, if there is one, is below what
this laptop can measure; a desktop with a fixed clock would settle it.
The dialect is in, the engine's programs run on both compilers, the
optimized master binary exists, and three more V bugs are filed.

## The distance to a full backend, measured on the Zig emitter

`selfhost/CodeGen.zbr` is 21,402 lines in 495 functions. Counted by function
name (a rough cut; a function is counted once, by its first matching area):

| area | lines | share |
|---|---|---|
| expressions, statements, control flow (the proof of concept's subset) | 4,857 | 22.7 % |
| the stdlib method surface (`genMemberCall` alone is 2,856; Math, str, List, HashMap helpers) | 3,663 | 17.1 % |
| classes, structs, interfaces, mixins, generics, unions, enums | 1,591 | 7.4 % |
| closures, lambdas, captures, sigs, escape analysis | 644 | 3.0 % |
| errors: throws, try, catch, raise | 455 | 2.1 % |
| everything else: module assembly, the runtime module, node-addon, GUI, coverage, source maps, helpers | 10,192 | 47.6 % |

The proof of concept re-expressed the first area's *shape* in about 560 lines
because V's surface syntax is close to Zebra's for that area and because it
refuses rather than lowers what it does not spell. The honest estimate for a
backend that compiles the engine's `zbra/` and `game/mm/` sources (the real
test, since `luau2zebra.py` ports land there):

1. **The stdlib surface** -- begun (the slice above: str, List, HashMap,
   Set, StringBuilder, Math, File, Path, sys by name; Json next). Still
   the long pole, as it is in the Zig emitter: every
   `str` / `List` / `HashMap` / `Set` / `StringBuilder` / `Json` / `File` /
   `sys` method the engine's code uses must be mapped or shimmed in a V
   preamble. V's own standard library covers most of them natively (strings,
   arrays, maps, JSON, os), so this is a mapping table plus a small
   `zebra_rt.v`, not a port of `stdlib_preamble.zig` (5,611 lines) — but it is
   the bulk of the work. Order of magnitude: the 3,663 lines above, re-expressed.
2. **Nilables, `orelse`, `if ... as`, `!`** -- done for the subset (the nilables with the containers, the errors above). They map onto V's option types
   (`?T`, `or { }`, `if x := y { }`) cleanly; the error channel (`throws`, `?`,
   `catch`, `raise`) maps onto V's result types (`!T`, `or { }`, `return error()`)
   cleanly too. Both are smaller than they look because V's semantics are the
   same shape.
3. **Containers as references** -- decided (kept) and done for the subset,
   see the section above: a boxed `ZList` / `ZMap` by reference in a V
   runtime. What remains is the rest of the method surface (sort, slices,
   `insert` once V fixes its generic `array.insert`, Set, StringBuilder) and
   the Zebra idioms that rely on the reference (`copy()` for a snapshot, a
   list handed to the host).
4. **Classes with interfaces, generics, unions, `branch`** -- unions, enums, value structs and `branch` done (the section above); interfaces and generics map onto V's
   interfaces, generics (`fn f[T]`), sum types and `match`; mechanical but wide
   (1,591 lines' worth).
5. **Closures** (the engine's capture closures since 838f05f) map onto V's
   closures, which capture by value unless `[mut x]`-listed; same seam as 3.
6. **The host interop** (`@import` of Zig, the raylib host, `_zbr_free`, the
   allocator installed by the host) has no V equivalent: the engine's host is
   Zig and would stay Zig; a V backend serves standalone Zebra programs and a
   future V host, not the engine as it stands.

A full backend is weeks, not days, with item 3 decided first. The proof of
concept's value is that items 1, 2 and 4 are mappings rather than inventions,
and item 3 is now named.

## Pros and cons, for the decision

**For V:**
- The surface syntax is close enough that the subset was a day's emitter; the
  reading above says the rest is mostly mapping.
- Compiles are fast and the toolchain is one download with a C compiler inside;
  no `zig` version pin on the user's machine (the proof of concept ran on the
  release zip alone).
- V takes outside tickets and PRs; an LLM-filed ticket is a normal event there.
  The private-fork cost you have paid with Zig has a route out.
- V's option and result types, interfaces, sum types and `match` are the same
  shapes as Zebra's nilables, errors, interfaces, unions and `branch`.

**Against, or to price:**
- **Value-semantic containers.** The one real semantic seam; see item 3.
- **V's churn.** 0.5.2 today; the language still breaks things between
  releases, and a backend pins to a V version exactly as the Zig one pins to
  0.16/0.17. A friendlier pin (one zip, no build), but a pin.
- **V's lints are errors**: unused variables, unused imports, uppercase in
  names. An emitter has to be tidy about what it declares, or every program
  fails on a warning. The proof of concept hit none because its test uses
  every variable; a real program's dead locals would.
- **The host stays Zig.** The engine would not move; this is a second
  backend for standalone programs, or a long road to a V host.
- **Two backends to keep in step** with every language change, or one that
  the other lags; the regen tooling and the drift alarm would have to grow a
  second target.

## The decision, as it stands (2026-10-15)

Sean, after the two merges: "I'm seriously considering V as the long
term back-end once it gets to the 0.5.3 ... and the work you've done is
significant step in that direction." So the pin moves at 0.5.3, and
these are the 0.5.2 workarounds to re-test there, each with its
witness, so the move retires what it can:

- the generic heap-init order rule (`zlist_of[string]` after
  `zlist_of[json2.Any]`; `fable/fieldnotes_v-heap-init-stale-expected`)
  -- the pipeline's v_poc2 names line;
- json2's escape sequences kept inside object keys (`zjson_fix_keys`
  in the runtime) -- the engine ladder's player_store_test;
- the C stage miscompiling an if-expression over a result guard with
  a `none` arm (the two-line `catch nil`) -- tuon_data_test;
- the `-cflags -Wno-incompatible-pointer-types` the clang 22+ build
  needs (`u32*` as `LPDWORD`; vlang/v#30587 on master, fixed there) --
  any GUI build;
- MSVC's negated `_const_min_int` (vlang/v#30352, fixed on master; the
  emitter's `int()` cast on slice bounds stays until then) -- the clang
  and msvc lanes;
- the demo's heap corruption under clang 22/23 at -O2 (parked;
  `opt_bisect.py`) -- the `-prod` lane.

Master is a different compiler (the flat AST, `cleanc`); 0.5.3 is the
first release that will say which of these it carries.

## The re-evaluation under master 7940bb1 (2026-10-20)

Sean asked (2026-10-20) for the V tree brought up to date and the state
re-read, since a run of the tickets had been fixed. V master 7940bb1 was
bootstrapped (`makev.bat -clang` under the zvm shim), with d67ee55 and
37b596b kept beside it as a cheap regression window; all thirty earlier
tickets were closed on vlang/v. Then the three witnesses ran under it,
against the 0.5.2 lane as the control. What master changed, and what
each change turned out to be:

| witness | 0.5.2 7647ce1 | master 7940bb1, first run | cause |
|---|---|---|---|
| `tools/v_gui_check.sh` (18 cases) | ok | dialogs exits 0xc0000139 | #30968: the post-link `longPathAware` manifest hides the side-by-side manifest; `TaskDialog` needs Common-Controls v6 |
| `tools/v_ide_check.sh` (12 gates + ide.exe) | ok | coverage_test (a V build error), gates_test and tools_test (asserts), ide.exe does not start | #30970, #30967 twice, #30968 |
| `tools/v_engine_check.py` (95 Zebra roots) | 92 identical, 2 refused, 1 differs | 84 identical, 8 V build, 2 refused, 1 differs | #30966 on seven roots (`jv_opt = zunwrap(zopt_id(fresh))` over `json2.Any`), one root a param named like a global (master refuses, 0.5.2 noticed), the differs the Zig control's hash order |

Five tickets came out of it, each through one Opus 5.5 review round
whose key claims I re-ran before posting (the pattern held every time:
my draft named a construct one step too specific, the reviewer found a
smaller program):

- **vlang/v#30965** -- a parenthesized value converted to `?I` / `!I`
  is boxed twice (the surviving shape behind #30470's comment).
- **vlang/v#30966** -- a generic call assigned to an existing `?T`
  lvalue infers `T` as the option itself (`o = id(Any(3))` instantiates
  `id_T_Option_Any`); int payloads carry the same wrong instantiation
  silently; `id[Any](...)` works. The emitter's every map read.
- **vlang/v#30967** -- a bare `join_path` call in `main` is lowered to
  `os.join_path_single` whatever it names (`transform/fn.v` keys on the
  spelling; a one-argument user `join_path` returns its argument with
  no error). The IDE's own `join_path(root, rel)` helper.
- **vlang/v#30968** -- V embeds a `longPathAware` manifest after the
  link, so a side-by-side `<exe>.manifest` is ignored; a program
  needing Common-Controls v6 fails to start. No flag to opt out.
- **vlang/v#30970** -- an `if mut e := opt()` binding over a reference
  is refused as immutable in `f(mut e).method()` when `f` returns a
  generic struct; `v -check` accepts it, the full compile refuses it.

What the backend adapted, all of it harmless on 0.5.2 (the pipeline's
every diff identical after the change):

- a narrowed read spells the payload type on the runtime generics when
  the emitter knows it, `zunwrap[T](zopt_id[T](x))` (`narrowedRead`
  takes the nilable's V type; the three callers pass what they have);
  the generic form stays where the type is unknown;
- a parameter named like an emitted module-level var or const is
  renamed `_v`, as a local already was (`genParams` spells it,
  `resetLocals` re-makes the rename per def -- and now clears the
  table per def, which it never did);
- the two GUI witnesses embed the Common-Controls manifest as an
  RT_MANIFEST resource (`1 24 "app.manifest"` through `llvm-windres`
  beside clang, the object on V's link line through `-ldflags`),
  instead of laying the side file: V keeps a manifest the linker
  embedded, on both compilers; the price is `longPathAware`, which our
  manifest does not declare.

Not adapted, on purpose: the `join_path` lowering (#30967) and the
`if mut` refusal (#30970) are V's to fix, and renaming the IDE's helper
or re-shaping every `if x as y` to dodge them would hide the witness
that will say when they are fixed. The IDE check stays red under master
on those three gates until then.

After the adaptation: GUI witness ok under both; IDE check 15/15 under
0.5.2, 12/15 under master with ide.exe built and running (the three
reds are #30967 x2 and #30970); the ladders' numbers below.

The engine ladder after the adaptation, both compilers (one run each,
the same OUT shape, the Zig controls re-run):

| compiler | identical | refused | differs | V build |
|---|---|---|---|---|
| 0.5.2 7647ce1 | 92 | 2 | 1 | 0 |
| master 7940bb1 | 92 | 2 | 1 | 0 |

The two refusals are the emitter's own (a call on a call's result and
the generic `Atomic` in tween_create_test; `Tcp.connect` in the
devtools), the differs is net_figures_test's drop tally, where the Zig
control iterates a HashMap in hash order and V in insertion order
(`respawn 1 left 1 gone 1` is the order the test drops them; the
control says `left` first). Master's seven #30966 roots build with the
typed `zunwrap`, and robloxglobals_test with the renamed param. So on
the engine's 95 Zebra roots master and 0.5.2 now read the same; what
separates them is the IDE's three gates (#30967, #30970) and the
manifest (#30968), each with a ticket and a witness that will say when
it closes. Master took 1038 s to 0.5.2's 346 s for the same ladder:
the new compiler is three times slower on these builds on this host
(one reading, the host otherwise quiet).

The decision above stands: the pin stays on 0.5.2 until 0.5.3; the
re-test list there gains nothing from this round (none of the five is
a 0.5.2 workaround), and the three master-only shapes above are the
new entries to re-test when the pin moves.

## The cost matrix re-measured, master against 0.5.2 (2026-10-20)

Sean asked for the week-old numbers re-taken. The host was quiet (27
percent CPU, 17 GB free), each build timed once, each emit of
`selfhost/main.zbr` (the whole compiler, fourteen `.zig` files, 105,366
lines) three times, the peak the OS's own PeakWorkingSetSize read
through the process handle after exit (`C:/Projects/v-dist/measure.py`;
the fresh ReleaseFast control took 136 s to build). Every V-built
compiler's emit was byte-identical to the Zig control's.

| compiler | build of zebra_v.exe (65,336-line main.v) | emit of main.zbr | peak |
|---|---|---|---|
| Zig Debug (the control) | -- | 12.7 s | 390 MB |
| Zig ReleaseFast | 136 s | 1.57 s | 360 MB |
| V 0.5.2, tcc, no collector | 3.3 s | 6.1 s | 588 MB |
| V 0.5.2, tcc, Boehm | 4.0 s | 7.1 s | 209 MB |
| V 0.5.2, clang 23 `-prod` | 49.6 s | 2.78 s | 585 MB |
| V 0.5.2, MSVC `-prod` | 68.4 s | 2.60 s | 588 MB |
| V master 7940bb1, any C compiler | refused: over 10 GB (14.3 GB when the limit is lifted, then killed) | -- | -- |

So on 0.5.2 the optimized V-built compiler is 1.7x the Zig ReleaseFast
build on the emit and 1.6x its memory, with Boehm the smallest process
of all at the cost of a tenth in time -- the week-old ratios, re-read
on a quiet host.

Master could not build the compiler route at all, and the week-old row
that said it could (1,096 MB under MSVC `-prod`, 2026-10-13) does not
reproduce: the same 37b596b binary over its own vlib, on the Oct 12
emission, trips the 10 GiB guard today, and `-check` alone does (0.5.2:
481 MB). I cannot say what that row measured; the fallback to an old
compiler the driver tries on failure (`v_old.exe`, dated Oct 14, is on
this host now and was not then) is the candidate I would bet on, and
the row is struck. The ladder's largest program (demo_test_prog.v,
37,826 lines) builds under master at 9.8 GB in 29.7 s against 0.5.2's
1.07 GB in 5.0 s; the curve on four smaller roots:

| emitted program | lines | 0.5.2 peak | master peak | 0.5.2 / master wall |
|---|---|---|---|---|
| abbreviate_number_test | 1,430 | 216 MB | 301 MB | 1.5 / 4.3 s |
| physics_test | 4,870 | 266 MB | 380 MB | 1.5 / 4.8 s |
| net_figures_test | 11,871 | 447 MB | 931 MB | 2.3 / 10.4 s |
| map_library_test | 14,295 | 473 MB | 1,405 MB | 2.3 / 11.2 s |
| demo_test | 37,826 | 1,067 MB | 9,819 MB | 5.0 / 29.7 s |
| main (the compiler) | 65,336 | 796 MB | over 14 GB | 3.3 s / refused |

A synthetic program says what drives it: N small structs, each holding
one `&ZList[string]` (one generic struct, one instantiation) and
calling its methods. Master's `-check`: 100 structs 307 MB, 250
structs 3.8 GB, 500 structs over 10 GB; the same program with the
generic replaced by a plain `Strs` struct: 97 MB and 123 MB. V 0.5.2:
72 to 157 MB either way. One generic instantiation used from N places
costs master something far worse than linear in N -- vlang/v#30975,
whose reviewer found the trigger smaller still: top-level declarations
alone (500 structs with the field, an empty main: 2.4 GB; 1000: over
the guard; 0.5.2: 66 MB), the peak in the checker's `check` stage, not
the monomorphizer, and distinct instantiations or in-body uses cheap.

The instrument hung itself once on the way: the first measure.py piped
the child's stderr and drained it only after exit, and under its
watchdog loop a compiler that printed more than the pipe's 64 KB of
notices blocked on its own stderr -- which read as a V master hang for
twenty minutes, across two builds, until 0.5.2 "hung" the same way. The
stderr goes to a file now. A hang in the subject is the instrument
until proven otherwise.

## Sean's five, answered with measurements (2026-10-20, evening)

Asked what keeps V from replacing Zig entirely, the five answers were:
the host is Zig; the emitter's refusals (concurrency, piped processes,
Http); V's maturity; the 1.7x on the emit; the tooling built around the
Zig output. Sean's replies, each taken up:

**1. The host.** `vlang/raylib` exists (untried here), and V's own
library carries the rest of what the host leans on: `net.websocket`
(the wire), `db.sqlite` (the datastore), `x.json2`, `sync`,
`clipboard`, `term`. The hand-written host is about twelve thousand
lines of Zig outside the emitted modules: main.zig 3,712, devtools.zig
3,986, camera_system 830, net_host 507, mesh_gltf 398, shapes 383,
navmesh 358, particle 342, shadow 341, devtools_server 305, cvar 288,
dialogue_tree 282. A V host is a port of those over V's raylib binding,
not a design; its cost is weeks, its risk the binding's coverage of
what the host calls (shaders, render textures, the shadow map, model
loading, the frame grab). The first step, when it comes, is a one-file
spike: the sandbox scene (a window, a box, a camera) through
vlang/raylib, timed against the Zig host's.

**2. Http.** The emitter's refusal ("V's net.http needs socket headers
tcc does not ship on Windows") is stale: V 0.5.2's bundled tcc carries
winsock2.h, ws2tcpip.h, wincrypt.h and schannel.h, and a `net.http`
GET builds and runs under tcc and under clang today (status 200 from
example.com, both). No header needs adding to the Zebra toolchain;
the refusal is lifted by mapping `Http` onto `net.http`, an emitter
task on the docket below. The route's updater fetch comes back with
it.

**3. V's maturity.** Reassessed in a few days, as Sean said. The same
night: #30975 was fixed by Alex M (PR 30985, "fix cubic memory growth
in diagnostic span lookup" -- cubic, which the 6.7x per doubling had
said), BUG-604 on the Zebra side the same evening it was filed. On the
rebuilt master 9ca360c (the morning's 7940bb1 kept beside it as
`v_7940bb1.exe`): 500 declaration-only structs 87 MB (was 2.4 GB), a
thousand 96 MB (was refused), the realistic 250 112 MB (was 3.8 GB),
the 37,826-line demo 978 MB in 12.5 s (was 9.8 GB in 29.7 s; 0.5.2
1,067 MB in 5.0 s), the compiler route's `-check` 330 MB (was over
10 GB). The five other tickets still reproduce on 9ca360c. And the
same nineteen commits brought a new wall for the route: a sum type
whose variant holds the sum BY VALUE (`struct Wrap { inner Node }` or
`inner ?Node`, `type Node = Wrap | Leaf`) is refused -- "sum type
`Node` cannot be defined recursively" -- where 7940bb1 and 0.5.2
accept it; through a reference or an array, or an option on a struct
outside the sum, it is fine (da62dd4b, sum types as tagged unions, the
candidate). The route's `PNode_stmt_expr { payload PNode }` and two
more variants hit it. Not a regression: the reviewer read #29578's
"Breaking change" section and its test -- an inline tagged union needs
a finite layout, and recursive sum fields must use a reference or a
dynamic collection -- so the seventh ticket (vlang/v#30986) asks for
the error to name the fix and the field and to cover `?T`, which the
PR text does not. The emitter's side: box a sum held by value in a
variant (`payload &PNode`, `?&PNode`), accepted on all three
compilers -- the docket's first item now. The reduction held this
time (thirteen lines, the reviewer's matrix agreed); the miss was the
framing: I called a documented breaking change a regression because
I named a candidate commit and did not read its PR.

**4. The perf gap.** One lever closes most of it: V's `-prealloc` (a
bump allocator, the nearest thing V has to Zebra's arena) with
`-prod` under clang. The same emit of the whole compiler, three runs,
byte-identical output:

| build | emit | peak |
|---|---|---|
| Zig ReleaseFast (the control) | 1.57 s | 360 MB |
| V 0.5.2, clang `-prod` | 2.78 s | 585 MB |
| V 0.5.2, clang `-prod -prealloc` | 1.76 s (min 1.59) | 402 MB |

So 1.1x the Zig build in time and memory, from 1.7x and 1.6x. The
price: a prealloc build never frees -- it is right for a compiler run
and for a test, wrong for a game server that runs for hours, where
Boehm (209 MB on the emit, a tenth slower) or an arena the runtime
resets per frame would be the shape. tcc cannot compile the prealloc
C (it falls back to gcc, absent here), so the lever is clang's and
MSVC's. Not yet tried: PGO (master's `-prod` has a profile-guided
build script), and the runtime's own hot spots (the boxed `ZList` /
`ZMap`, string concatenation) under a profiler -- the next steps if
1.1x is not enough.

**5. Tooling parity.** On the docket, below.

## The V target's docket (2026-10-20)

In the order they pay, each with the witness that says it is done:

0. **A sum held by value in a variant is boxed** -- DONE 3a7c901
   (2026-10-20 night): a variant whose payload reaches its own union by
   value (directly, as an option, or through a value struct's fields --
   TypeRef_fn_type's FnTypeRef.ret was the transitive case) is spelled
   `payload &ZBox[T]`, built through `zbox[T]` and read back with `.v`
   at the arm binding, the is-check binding and the payload access;
   decided lazily over the noted field types. Fourteen boxed in the
   route, which type-checks under master 9ca360c again (its full build
   still fails at the C stage on #30965's family -- V's); v_poc6 is the
   witness, identical to its Zig control, running on 0.5.2 and master.
1. **`Http` onto `net.http`** -- DONE (the commit after 3a7c901): the
   runtime's http section (ZHttpResponse: status, text; zhttp_get /
   zhttp_post over V's net.http), inlined with `import net.http` only
   when a program names it, as the sqlite section is; the route's
   updater fetch is a call now, not a stub (16 refusals to 14); v_poc7
   (a refused port and a bad URL: "no response" on both backends) is
   the network-free witness, identical to its Zig control. The JSON
   forms and withHeader stay refused, by name.
2. **The release lane** -- DONE (the same commit): `tools/v_clang_lane.sh
   052|master [prod|boehm]` is in the repo, `prod` being `-prod
   -prealloc` and `boehm` the long-running shape, each root emitted
   afresh by the checkout's zebra.exe before its build (the old lane
   built stored emissions from 2026-10-14). Its first release run is in
   the ledger.
3. **Tooling parity** -- the first two pieces DONE (the commit after
   03a4efe): `tools/v_check.sh` is the V side's drift alarm and suites
   in one run -- the seven examples and the five selfhost dumps each
   emitted, built and run under the given V and diffed against a FRESH
   Zig control (the same program through the Zig backend, run now,
   never a stored file; an empty control is NO CONTROL and a failure),
   the route's three modules emitted with their refusals counted
   against a baseline (main's 14 known stubs) and `v -check`ed, and a
   nil unwrapped must die on both backends with V naming its Zebra
   place; watched red on a baseline below the count. The place comes
   from the emitter: a narrowed read is `zunwrap_at[T](x, "file.zbr:12")`
   now, and the runtime's panic says `nil unwrapped at file.zbr:12` as
   the Zig side's faults do (the assert already named its own). On
   master 9ca360c the check reads the same 16 rows green. Still to do
   here: the affected-tests graph over `use` lines for the V witnesses;
   the profiler's section report and the budget guard, the input
   recorder and the error overlay, when a V host exists to hang them
   on.
4. **Concurrency** -- the first slice DONE (the commit after 0c901d5):
   `Chan(T)` is V's `chan T` (send as the push statement; recv, tryRecv
   and recvTimeout through runtime helpers that keep Zebra's rule --
   queued messages first, none once closed and empty; V's `select` on a
   closed channel fires its receive with a zero value, which a probe
   found by hanging both compilers until the closed-and-empty check
   came first), `Atomic(T)` is the runtime's `ZAtomic[T]`, a value under
   a mutex (load, store, swap, add, sub, cas; add and sub comptime-
   guarded for bool, whose instantiation has no `+=`), `sys.go(closure)`
   is `spawn <closure>()`, `sys.readBytes(n)` reads exactly n bytes of
   stdin. The route's `run_lsp` stub is GONE: its refusals went from 14
   to 4, the four being the debugger bridge's stdin polling
   (`sys.readStdinAvailable`, `sys.stdinClosed`: Windows pipe peeking,
   next) and two `zig` literals, which are Zig-backend code by
   definition. v_poc8 (the LSP loop's shape in small: a producer thread,
   the EOF flag read before each wait, every queued message answered)
   is identical to its Zig control on 0.5.2 and master; `v_check` reads
   17 rows green on both. Found on the way and filed as the eighth
   ticket (vlang/v, below): master loses `try_pop` / `try_push` on a
   `chan T` inside a generic once instantiated, so the helpers use
   `select` and the channel's `closed` / `len` fields (V's channel
   `len`, `closed` and `cap` are fields, not methods). And the witness:
   `v_check`'s last row builds the route under the given V and sends
   the V-built compiler an initialize, a shutdown and an exit over
   stdin, Content-Length framed, as it sends the Zig-built one -- both
   must answer the two requests (capabilities, the shutdown's id) and
   exit on the third. Its first run was red on the real thing: the V
   side answered the initialize and lost the shutdown, because readLine
   read through `os.get_raw_line` and readBytes through `os.stdin()`,
   two buffers over one stream; both read libc's stdin through getchar
   now, as the Zig side reads one buffered reader for both. The second
   slice, the same night: `sys.readStdinAvailable` and `sys.stdinClosed`
   (the debugger bridge's polling) through PeekNamedPipe on the stdin
   handle and a ReadFile of what it counts on Windows, poll elsewhere,
   as the Zig runtime does; a file on stdin reads as closed on both
   backends (PeekNamedPipe fails on it), so `v_check`'s row feeds a pipe.
   The route's refusals are 2: its two `zig` literals, which are the
   Zig backend's by definition. Item 4 is done; `v_check` reads 19 rows.
5. **The V host spike**: the sandbox scene through vlang/raylib,
   timed; then the decision whether the host moves. Large, and the
   one that decides "completely". Its coverage bar, counted
   2026-10-20: the hand-written host calls 118 distinct raylib entry
   points (266 call sites), among them the low-level `rl.gl` calls
   (22 sites), shaders loaded from memory with values and matrices
   set by location, render textures, model animations, instanced mesh
   draws, generated meshes, the gamepad -- the first thing the spike
   does is diff that list against the binding's declarations. The
   binding is a download (vlang/raylib), asked for, not taken.

   **The first act, done** (2026-10-20, 23:50; Sean: "fetch what you
   need"): vlang/raylib cloned into `~/.vmodules` (46a8cae, 3.9 MB: a
   header binding of raylib 5.5 that links a system `-lraylib`). The
   coverage: 115 of the host's 118 names match the binding's
   declarations directly, `beginMode3D` / `endMode3D` are a spelling
   (`begin_mode_3d`), and the seven rlgl calls (rlPushMatrix,
   rlPopMatrix, rlTranslatef, rlMultMatrixf, rlGetCullDistanceNear /
   Far, rlDrawRenderBatchActive) are absent from the binding, which
   binds raylib.h and not rlgl.h -- `tools/host_spike/rlgl_ext.v`
   declares them by hand against the same library, as the host port
   would. `tools/v_host_spike.sh` is the witness: the sandbox scene (a
   window, a camera, a floor, two cubes, one through rlgl's matrix
   stack, a text line) built with V 0.5.2 and clang against the
   ENGINE's own raylib (the sanitizer-free raylib.lib and the headers
   from its ReleaseFast build's cache: raylib 6.0 under a 5.5 binding,
   and every call the spike makes linked), 300 frames drawn uncapped:
   0.58 s, 1.9 ms a frame mean, 10 ms worst, the cull distances read
   back through rlgl (0.05 .. 4000), a 2.0 MB executable. Three
   gotchas the port will meet, each a line in the script: V emits a
   Windows GUI entry (wWinMain with MSVC's `freopen_s`) for a raylib
   import unless `-subsystem console`; the Debug raylib carries UBSan
   handler references V's link cannot resolve, so the release library
   it is; `near` and `far` are Windows header macros, not names for a
   local. What the spike does not say: whether the 118 functions' 6.0
   signatures all agree with the 5.5 binding (the spike called a
   dozen; a mismatch shows at link or as a wrong argument layout), and
   what the host's real frame costs through V -- that is the port.
   The decision whether the host moves is still Sean's; the spike says
   the road is open.

   **The measurement behind the second act** (2026-10-21, morning): the
   whole monster mayhem module (`game/mm/mm_gui_demo.zbr` with every
   module it reaches, `zebra --target v --module-path zbra`) is one V
   file of 38k lines, nothing refused, and with a trivial `fn main`
   stood in for the host's it type-checks with zero errors on 0.5.2 and
   on master (158 notices: unused functions a host would call). The
   build: 0.5.2 4.0 s and 1.0 GB peak, the program runs; master
   REFUSED it (74 s, tcc: `struct/union/enum already defined`) at the
   runtime's own `struct C.pollfd`, the stdin-polling `$else` branch.
   Reduced cold to twelve lines: the new compiler emits a C definition
   for a C-prefixed struct declaration that nothing references, where
   0.5.2 drops it, and `import net` (winsock2.h defines `pollfd`) makes
   the definition a redefinition; both compilers agree in the
   referenced case (a definition without an `#include` beside it, none
   with one), and every master build since the new compiler (37b596b
   on) does it -- vlang/v#30997, after the reviewer round (which also
   found: `int` is 64 bits on master, so a C declaration says `i32`;
   an unused import is `import net as _`; and the referenced case
   fails on 0.5.2 too, said in the ticket before a maintainer could).
   The runtime's fix is the documented usage: the header named beside
   the declaration (`$if windows { #include <winsock2.h> } $else {
   #include <poll.h> }`), after which master builds the module in
   12.9 s and 570 MB and runs it. Two facts for the port from the same
   morning: the emitter reads `selfhost/zebra_rt.v` relative to the
   CURRENT DIRECTORY, else the copy beside `zebra.exe` -- an emit from
   the engine's directory read a stale copy until the patched file was
   copied over (the regen installs it; a hand edit must too); and the
   two compilers' layouts differ (`int` 8 bytes against 4, an option
   16 against 40, a string 24 against 16: the game's root struct 1064
   bytes against 2008), which the ladder's agreement says is layout
   only, but a host that shares a struct with C must declare it in
   fixed-width types.

   **The check script's master column, refreshed the same morning**
   (it had not run under master since the stdin section): 19/19 under
   0.5.2, 18/19 under master -- the LSP row builds the route itself
   (`selfhost/main.v`, 133k lines of C) and master's tcc refused it at
   every `for` over a generic list of statements: the loop variable is
   typed `sqlite__Stmt`, the array allocated and filled as
   `main__Stmt`. A `for ... in` over a generic struct's `[]T` field,
   instantiated with a program type whose short name an imported
   module also declares, resolves the element by the short name
   (vlang/v#30999: twenty lines, also with `os` and `File`; indexing
   the field, a plain `item T` field and a generic function's `[]T`
   parameter all pass; since the new compiler's first build). The
   route was only ever `-check`ed on master before -- a check is not a
   build, and the column said so the first time it built. Until it is
   fixed, the row is red under master and the pinned 0.5.2 is the
   witness; an emitter-side rename of program types that clash with an
   imported module's (the cross-module rename it already does for two
   Zebra modules) would make the route build on master today, and is
   not built: master is not the pinned V, and a rename hides the bug
   from the row that found it.

   **The second act, begun** (2026-10-21, 12:50; Sean: "start on item 5
   second act"): the plan and the ledger live in the ENGINE,
   `C:/Projects/GameEngine/docs/V_HOST_PORT.md` -- the live host measured <!-- doc-lint-ok: a path in the engine repo -->
   (ten files, 6,197 lines, the `@import` closure from `game/main.zig`),
   the shape (`host_v/*.v` compiled with the emitted game as one V
   module, the seam a plain call), the order (profiler, collision,
   scene_loader + hotreload, net_host, devtools_server, shapes + shadow,
   console_panel + main), and the witness (`tools/v_host_check.sh` <!-- doc-lint-ok: a path in the engine repo -->
   there: each port's V witness against its Zig test, fresh, line for
   line, with a `--control`). By the afternoon nine of the ten host
   modules are ported and IDENTICAL (profiler, collision, scene_loader,
   devtools_server, hotreload, net_host, console_panel, shadow, shapes);
   the frame loop (`main.zig`) remains. The emitter owed the host a
   callable name for a game's class `main(...)` (V refuses a program
   entry with parameters; the measurement used `sed`): since this
   commit a root's main with parameters is emitted as `script_main`
   (a comment line above it says so; the globals initialiser stays at
   its start), and the host's own `fn main` constructs the services and
   calls it -- the game module emits `fn script_main(mut script
   Instance, mut run RunService, mut uis UserInputService, mut gsvc
   GuiService, mut snd SoundService, mut ws Workspace)` and
   type-checks beside a stub host main. `--also=a.zbr,b.zbr` emits
   modules the root does not use into the same file (the engine's
   physics step, which the Zig host imports as a module of its own).
   With both, the engine's `host_v/headless.v` -- the host without <!-- doc-lint-ok: a path in the engine repo -->
   raylib -- walks the game's 125 s autoplay and prints the same 114
   milestones as the windowed Zig host (the engine's
   `tools/v_host_check.sh --autoplay`). The windowed V host followed the <!-- doc-lint-ok: a path in the engine repo -->
   same evening (`host_v/host.v`, the engine's main.zig's raylib half, <!-- doc-lint-ok: a path in the engine repo -->
   first slice: the window, the input, the camera, the sound device,
   the shadow and lit passes, the models, the GUI commands, the frame
   save): 45 s of the autoplay with a window, its milestones a prefix
   of the Zig host's, its frame at 40 s the same as the Zig's to the
   eye. Three V 0.5.2 hazards it met: a local named `size` or `lines`
   reaches the C without its declaration; `for x in call().items`
   evaluates the call on every iteration (the C reads
   `call()->items.data[i]`; master evaluates it once); an `rl.Font{}`
   literal names the binding's misspelled fields. #30999's name clashes
   stand until V fixes them.

## V as THE backend: where it stands, and a road to a release (2026-10-29)

Sean asked (2026-10-29) for the feasibility of V replacing Zig, and a strategy from here
to a release, coordinated with Fable. This is the Zebra session's recommendation, with
Fable's alternative stated as Fable's. Nothing below is decided.

### Where it stands, measured

| witness | result | source |
|---|---|---|
| the compiler through the V route | builds; its emit byte-identical to the Zig-built compiler's; 2 refusals (its two `zig` literals) | 10-20, above |
| the engine's Zebra roots | 92 identical, 2 refused, 1 differs (hash order) of 95 | 10-20, above |
| the engine's HOST | ported to V (`host_v/`), headless and windowed; every V row green on V master ee6d62a; the last unported pieces (quality tiers with the Auto benchmark, thumbnail, scene hot reload, gamepad) in since engine eef259a, four witness rows and four controls identical -- only the Zig host's sandbox scene stays out, by design. **Every V-host frame time before 2026-10-30 was an UNOPTIMISED build**: the rows build without `-prod`, and V without `-prod` passes the C compiler no `-O` flag (`-prod` is `-O3 -flto`). A `-prod` host build refused 35 sites the debug build only warns about; fixed, `VEXTRA=-prod` builds any row optimised (the window row still identical). Optimised, two alternating pairs at High, uncapped, 40 s: V host **11.4 / 11.1 ms a frame** against the Zig ReleaseFast host's 7.7 / 7.0 -- **1.48x / 1.58x**, both holding 60 fps (the debug V host 1.3x / 1.9x; the Auto reading of 22.1 ms at Medium was the debug build's). By section: emitted scripts 1.2-1.3x, physics and collision at parity or under, render 1.1-1.2x, gui 1.9-2.2x (a `split('|')` and field parse per GUI command per frame). **The gui section split (engine 1c2709f):** at `-prod` it was 1.46 ms against 0.62, of which the emitted GUI tree's flush was 0.57 against 0.30 and the HOST's parse and draw 0.89 against 0.32 -- the larger half V host code, not emitted code. The V host now reads the fields in place (self-checked against strconv at startup): host share 0.46 against 0.29, whole frame **10.5 against 7.5 ms (1.40x, from 1.49x)**. What is left on the EMITTED side is the flush (0.50 against 0.29, 1.7x) and scripts (0.80 against 0.64, 1.26x), about 0.4 ms a frame; depth plus render is the rest. Quote the whole frame: the GPU's time lands in whichever pass waits for it (the depth pass reads 1.6 ms debug, 6.1 `-prod`, against the Zig's 3-4, while render moves the other way, with identical entity and draw counts) | Fable, V_HOST_PORT.md, 10-27 / 10-30 |
| **the test corpus** (new) | of smoke's 598-file positive set: 436 emit with nothing refused, 156 refuse something, 6 fail to emit (FFI / native-Zig deps). **Built and run, of the 436: 237 print exactly what the Zig build prints (clang lane; 235 tcc) -- 40 % of the positive set**; 152 do not build under V; 34 differ | phase 1 10-29, phase 2 10-30 (below) |
| the G1 matrix (new) | see below | 2026-10-29 |
| the release-mode compile of the compiler | V clang `-prod -prealloc` 1.1x the Zig ReleaseFast emit, time and memory | 10-20, above |

**What the corpus refuses, ranked by files blocked** (phase 1, emit only): a call on a
call's result 27; user generics (generic classes and interfaces, type arguments) ~36;
destructure / `allocate` / copy-out / **contracts** / `yield` 17; stream, error-union and
fn types 13; dict literals 12; untyped `.map` / `.filter` / `.reduce` / `.sort` 21; `is` on
a class 9; then mixins, namespaces, `extend`, set literals, and members of Hash, Random,
Path, DateTime, `toUint8`. The compiler's own source avoids all of these, which is why the
route went through. Contracts are the one to name: `require` / `ensure` are a language
commitment with no V spelling yet. Side finding: `--target v` ignores `--output-dir`.
(Fixed 2026-12-02, BUG-857.)

**The G1 matrix** -- five probes, each with a run-time operand, so nothing folds:

| probe | Zig Debug | Zig `--release` | V tcc | V clang `-prod` |
|---|---|---|---|---|
| divide by zero | trap | trap | trap | trap |
| index past end | trap | trap | trap | trap |
| `300.toUint8()` | trap | trap | not mapped | not mapped |
| nil unwrap | trap | **carries on** (`got=0`, BUG-668) | trap | trap, naming `file.zbr:5` |
| int overflow | trap | **carries on** (UB, BUG-667) | **wraps** | **wraps** |

V's release lane is SAFER than Zig's on nil (CodeGenV's `zunwrap_at`); overflow is
unchecked in BOTH release lanes. Both gaps were filed against the Zig backend the same day.
The comparison is V's CHECKED release with Zig's UNCHECKED one: V `-prod` keeps bounds
checks unless `-no-bounds-checking` (Fable), while `--release` is ReleaseFast. And V's
`+` wrapping is a defined result, but a silent one, so for overflow the choice is between
a trap and a wrap, not a trap and undefined behaviour. **The engine SHIPS in the
"carries on" column** (ReleaseFast, F21: Debug is a third of the frame rate). Zig's third
mode, ReleaseSafe -- optimised with the checks kept, trapping on both probes -- has never
been timed on the engine; Fable measured it the same day, provisionally (a busy host):
1.4-1.5x a frame, but the EMITTED Zebra share only 1.4-1.7x (about a millisecond) -- the
cost lands in the host's own Zig. A per-MODULE optimize mode does not split it (measured:
runtime safety follows the compilation's mode); a per-FUNCTION `@setRuntimeSafety(true)`
emitted by codegen does, so the Zebra code can trap under a ReleaseFast build. Re-measured
by CPU time over identical replayed frames: whole-build ReleaseSafe 1.16-1.24x, the
emitted Zebra's own share 1.13x -- about a tenth of a millisecond a frame on the engine
(BUG-667 has the numbers and the toy). V has no such switch: `-prod` keeps bounds checks
and nothing checks overflow.

**Fable's measurements, the engine's side** (2026-10-29, numbers measured unless marked):
Boehm holds memory flat at 60 fps but stops the world every 1-2 s for 31-93 ms (one
297 ms in 40 s); `-gc none` drifts 43 MB/s against the Zig host's 8; with a client attached
the V server showed 35 fps to the Zig's 45-47 -- a DEBUG V build, as every V-host frame time before 10-30 (see the host row); under `-prod` the V server holds 60 fps in every window of its own fixed-dt log (47 as the client reads it, against the Zig's 52-53, an instrument that reads under for both), servers identical as a prefix, clients 4 of 4 (Fable, 10-30). The duo row's NOT COMPARABLE guard had never fired 10-26..10-30: its awk program carried a literal newline and awk refused it, so the reading was empty (mended in engine 1c2709f); V has no allocator
hook, so the profiler's memory column reads "unmeasured"; Windows DWARF arrives only past
the pin (#31373); master moves ~50 commits a day and a pin move costs hours; warm builds
5-7x slower on master than 0.5.2; master's platform-width `int` breaks users' C bindings
that spell `int *` as `&int`; 0.5.2 is still the latest release, so a release must VENDOR a
master commit (the vc C sources and thirdparty/sqlite).

**The corpus, built and run (phase 2, 2026-10-30).** Every one of the 436 files that emit
with nothing refused, built under V ee6d62a9c8 in two lanes -- tcc (`-gc none
-enable-globals`) and clang (llvm-mingw 23.1.3, the same plus `-cflags
-Wno-error=incompatible-pointer-types`), debug, no `-prod` (Fable's two conditions) -- run
with stdin closed, and its stdout and exit code diffed against the Zig build of the same
file run then. A positive control (`examples/v_poc.zbr`) had to come out identical in both
lanes, or the harness refused to report; it did, and it caught the harness's own parsing
bug on the first trial. Emitter: zebra.exe at 6e8527f.

| over the 436 | tcc | clang |
|---|---|---|
| identical | 235 | 237 |
| differ only in digit runs (timings, addresses -- triaged, not passed) | 8 | 9 |
| differ | 33 | 34 |
| V refuses to build the emitted code | 156 | 152 |
| crash (bug339: invalid memory access in a class field's ctor init; bug326: sys.exit range) | 2 | 2 |
| no control (the Zig run itself failed or timed out) | 2 | 2 |

The lanes agree on 431 of 436; the four disagreements are tcc's C front end ("too many
arguments to function", and a `notice` it treats as fatal), not the emitted code.

**What it found, three things worth more than the counts:**

1. **Thirteen of the 33 "differ" rows printed NOTHING and exited 0.** A root whose entry is
   a class `static def main` (the Zig backend's BUG-539 entry) got its method emitted and no
   V `fn main`, so V built a program that ran nothing -- the icons_test shape of
   2026-10-15 again, in a second form. FIXED the same night: CodeGenV emits `fn main` ->
   `zglobals_init()` -> `<cls>_main()`. Of the thirteen, twelve are now identical; the
   thirteenth (ctor_arg_ref_test) now reaches tcc's arity error, hidden until now by the
   silence. `examples/v_poc9.zbr` pins it in
   `tools/v_check.sh`; red-checked against the pre-fix compiler (no `fn main`, no output,
   exit 0).
2. **"Nothing refused" does not mean "builds": 152 of the 436 do not.** The largest causes
   are runtime surface the emitter WRITES and `zebra_rt.v` does not DEFINE: stdlib
   namespaces (Regex 5, ThreadPool 5, Build 3, Csv / Base64 / Progress 2 each; Uri, Udp,
   Net, Crypto, Compress, Reflect, Mime 1 each), `List.contains` 5, Map members 4,
   `char.isAlpha` 3, `str.tokenize` / `padLeft` / `isEmpty` / `codePointCount`,
   `List.any`. Then typing the emitter gets wrong for V: a closure's copy of a captured
   local is immutable (8), Option / Result propagation (~12), return and argument type
   mismatches (12). The emitter's report says "the whole file is in the subset" for every
   one of them, which is a green from an instrument that never saw red. **DONE the same day
   (Sean: yes): the emitter refuses a call into a runtime name `zebra_rt.v` does not
   define, the list DERIVED from the runtime file** (`noteRuntime` reads its `fn`,
   `struct` / `type` / `enum` / `interface` and per-receiver method declarations, with a
   floor and two controls that turn into a refusal if the parse collapses). Three shapes are
   refused, each at its `.zbr` line: a Zebra stdlib namespace the emitter does not map
   (from the checker's own `namespaceMembers` table, not a hand list), a call the emitter
   writes into the runtime that it does not define (`zname(...)`, `ZList.m(...)`), and a
   Zebra method name passed through unmapped onto a V `string` / `u8` / `i64` / `f64` /
   `bool`, which is a guess at V's spelling. Re-emitting the 436: **62 of the 152 that did
   not build are now refused by name; 0 of the 284 that built are refused** (one was, on
   the first run -- `str.count(sub)`, where the guess happened to be V's name; it is mapped
   now). The other 90 are typing the emitter gets wrong (closures, Option / Result, type
   mismatches), which no name table can see. A call on a receiver whose type the emitter
   does not know cannot be checked: the report counts them (318 across the 436) instead of
   saying "the whole file is in the subset" about them. `v_check`'s `rt_names` row pins all
   three shapes and a mapped control that must stay clean.
3. **The V route had stopped building, unnoticed.** Since 9bc1796 (BUG-565) the parser's
   `@[...]` arm kept its old body after the new `raise`; Zebra and the Zig backend accept
   that, and V refuses it as unreachable code, so the V-built compiler, the selfhost dumps that
   share the parser and the LSP leg all failed. `tools/v_check.sh` would have said so on
   any run, and it is in no tier. FIXED: CodeGenV stops a statement list at a `return` or
   `raise`; v_check is 20 / 20 again.

**The real output differences that remain** (each one file unless counted): an optional
printed as `Option(x)` where Zig prints `x` (3); a list or struct printed as V's own dump
(`&ZList[f64]{`, `&Pt(3)`) where Zig prints `[2.0, 2.5]` / `Pt(3)` (5); a tuple as
`&(3, 4)`; format specs (`+`, zero padding with a sign); float rounding (0.13 against 0.12,
3 against 2 -- V and Zig round a tie differently; Fable notes the engine prints positions
on a grid where exact ties occur, so a tie test on both backends is owed, with the Zig
backend's answer as the rule); `for ... else` (-1 against 0); indexing a `str` (`e`
against 101); struct field defaults read as zero (bug603); a char in an interpolation (char_literal_test,
an assert, exit 1); a method value printed as
`fn () i64`; percent-decoding; `tryDelete` on an absent path.

The harness hung once: `ws_smoke_test`'s Zig control outlived its timeout as a grandchild
holding the output pipe, and only the parent was killed. The census script now kills the
process tree, checked with the real shape (a `zebra` run whose program outlives it: the
old code waited the program's whole 42 s, the new one returned at its 20 s timeout).

**Owed: `File.modtime` and `File.size` (asked by Fable, 2026-11-01).** CodeGenV maps neither,
so both are refused by name. The engine's `game/mm/map_library.zbr` called `File.modtime`,
which put a `not on the V backend: parts_of: File.modtime` panic into `parts_of` and failed
the `--window` / `--duo` rows at startup; the engine was rewritten without it, so nothing
blocks. The engine would use modtime as a cache stamp again once it exists. **Do not map
them straight onto `os.file_last_mod_unix` / `os.file_size`:** read in the pinned V (0.5.2,
`vlib/os/os.c.v`), both return **0** for a missing file, and `file_size` also prints to
stderr. The Zig side answers `nil` (modtime: `int?`) and `-1` (size), so a direct mapping
would turn "no such file" into a plausible value. Go through `os.stat(path)`, which returns
`!Stat`: a runtime `zfile_modtime(p) ?i64` (`or { return none }`, else `mtime * 1000`) and
`zfile_size(p) i64` (`or { return -1 }`). One difference stays, and the doc must say so
where it is mapped: `os.Stat.mtime` is in **whole seconds**, so V gives Zig's units
(milliseconds) without its resolution. Two writes inside one second share a stamp on V and
not on Zig, and a cache keyed on it can miss the second write. Witness: a v_poc pair
(present / missing file, plus a write-then-rewrite in one second) diffed against its Zig
control, with the resolution difference declared rather than hidden.

### What decides it, by PRINCIPLES.md (gates first, then the axes in order)

- **G1, safety.** Not a V-specific blocker: V traps what Zig's release lane drops on nil,
  and both drop overflow. It IS a blocker for shipping either until BUG-667 and BUG-668 are
  answered -- and Sean's answer to BUG-667 (2026-10-30: TRAP, with explicit wrapping
  operations) is what BOTH emitters must now spell.
- **Axis 1, predictability of cost -- the real wall.** PRINCIPLES names GC pauses among the
  things the axes reject, and Boehm's are measured at tens of milliseconds. `-gc none`
  never frees; `-prealloc` never frees. So V as the ONLY backend needs Zebra to emit its
  own memory management -- reference counting for classes (memory_model.md §6.3, decided)
  and arenas -- over `-gc none`. That work is backend-independent: it improves the Zig
  side too, and it is the long pole either way.
- **Axis 2, legibility.** The instruments that make cost legible (`--census`, `--coverage`,
  `memStats`, the debugger's source maps, every Debug-built gate) are Zig-shaped today; V
  has no allocator hook. Re-homing them is a project, not a flag.
- **Axis 3, surface area.** `zig"..."` literals are syntax whose meaning is "Zig". Under V
  they need a successor (a `c"..."` that lands in a generated header is feasible, per
  Fable) or retirement -- a surface decision under the grammar freeze.
- **Outside the axes: the toolchain a stranger installs.** Zig brings its own toolchain
  and cross-compiles; V's optimised builds need clang, gcc or MSVC on the user's machine,
  and its release must be a vendored master commit.

### Recommendation

**Ship the next release on Zig. Make "V is the default backend" a milestone with measured
exit criteria, each with a witness, and flip when they are green -- not on a date.** In
the order they pay:

1. **Safety parity (days).** BUG-667 and BUG-668 decided and fixed on the Zig side; the
   same semantics in CodeGenV (overflow; `toUint8` and its family mapped). Witness: the G1
   matrix as a gate over both backends.
2. **Corpus parity (weeks; mapping work, per the earlier estimate).** Phase 2 of the census
   is done (above): 237 of 598 identical. First make "nothing refused" mean "builds" (the
   emitter refuses what the runtime does not define, derived from `zebra_rt.v`), then burn
   down the refusals in the order above and the 34 output differences. Witness: a V corpus
   ladder in the tiers -- and `tools/v_check.sh` in one now, since it caught a broken route
   that nothing else saw; exit at the positive set identical bar the documented harness
   skips.
3. **Memory without pauses (the long pole; a design, not a mapping).** memory_model.md §6
   (RC for classes, arenas) emitted by CodeGenV over `-gc none`. Witness: the engine's
   autoplay at 60 fps with bounded memory and a frame-pause bound the budget guard checks
   per frame, not over thirty.
4. **A toolchain a stranger can install (about a week).** The vendored V pin, an installer
   that brings or finds a C compiler, CI on Linux and macOS. Witness: a stranger's build
   from a clean machine, as `libui-pin-build` does for the GUI pin.
5. **The instruments re-homed (weeks).** The heavy gates parameterised by backend; census,
   coverage and the debugger's map on V. Witness: the tiers green on the V backend.
6. **The surface decided.** The successor to `zig"..."`; what becomes of `--target
   node-addon`, the libui-ng backend, DynLib and `--library-mode` with a non-V host.

Then flip the default, keep Zig as the second backend for one release, and retire it.

**Fable's alternative, as Fable put it:** technically, Zig through 1.0 with V second; if
Sean's reasons are openness and the relationship with V's maintainers rather than a
technical bet, then "V as default with Zig kept" is the smallest honest step -- and "sole"
is unavailable until the memory question is answered by measurement. This recommendation
differs only in WHEN V becomes the default: after items 1-3, because a default backend
should not regress safety or cost predictability for anyone who did not choose it.

### Decisions that are Sean's

Answered 2026-10-30 (Sean):

1. **BUG-667's semantics** -- DECIDED: integer overflow TRAPS by default, in release too,
   on both backends; wrapping is available as explicit operations for code that means it.
   So the Zig `--release` emit owes a checked form (per-function `@setRuntimeSafety(true)`
   is the candidate; the emitted share's checks cost ~0.1 ms/frame on the engine under
   ReleaseSafe, and the per-function form itself is not yet timed), and CodeGenV owes
   checked arithmetic, since V wraps. BUILT 2026-10-31: every emitted function opens with
   `@setRuntimeSafety(true)` (gate `runtime-safety`), CodeGenV routes `int` arithmetic
   through `zadd`..`zmod` and counts what it cannot check, and `min % -1` traps on both
   (BUG-669). The wrapping operations are SPELLED (2026-11-02, Sean: Zig's operators):
   `+% -% *% -%x` wrap and `+| -| *| <<|` saturate. CodeGenV computes wrapping in u64 and
   casts back (`int`, `byte`), saturates `int` through `zsadd` / `zssub` / `zsmul`, and
   refuses the rest by name; `examples/v_poc10.zbr` diffs the two backends.
2. **The release question** -- DECIDED: the next release does NOT wait for V.
3. **`zig"..."`'s successor** -- DECIDED: `v"..."`, the same escape with V as its
   language. How the two coexist while both backends ship (each refused by the other
   backend, by name, is the obvious rule) is not yet designed.
4. **The memory model's priority** -- DECIDED: reference counting for classes and arenas
   are on the critical path to V, not a later refinement (Sean: "necessary to maintain an
   approximate consistency of experience" between the backends). Not started.
5. **The platforms 1.0 promises** -- DECIDED: Windows, macOS, Linux and Vinix (V's own
   operating system, which runs Alpine Linux packages); AMD64 and ARM64 ideally; RISC-V
   nice to have, very low priority. Today's coverage (`.github/workflows/release.yml`, the
   release builds and smoke-runs three): windows-x86_64, linux-x86_64, macos-aarch64.
   macOS x86_64 is analysed by `cross-sema` and never run; Windows and Linux on ARM64,
   Vinix and RISC-V have no witness. The V backend's own coverage is Windows alone.
6. **`tools/v_check.sh` in a tier** -- DECIDED: yes, in a tier with a V focus.
7. **The emitter refuses a runtime name `zebra_rt.v` does not define** -- DECIDED: yes.

6. **`zebra_rt.v` prefixed throughout** -- DONE the same day (2026-10-26,
   the commit after 2519e52): `tools/prefix_rt_locals.py` put `zr_` on
   every local and parameter (418 names), the lane's 20 rows identical
   and its CONST SHADOW refusal silent against nineteen control consts
   named like the former locals; item 22 has the account.

7. **The collector as the default, `allocate` kept as a region** -- DONE
   2026-11-09 (Sean's question of the evening; `docs/design/memory_model.md`
   §6c, the wiki's `fieldnotes_v-gc-regions_2026-11-09`): `-gc boehm` is the
   emitted run line's default (`--no-gc` for none), `allocate` and `<<-` leave
   the refused list -- a block is a record of what the runtime made while it
   was open, GC_FREE'd at its exit, `<<-` the copy-out; every exit spelled
   (return, raise, break, continue, a catch's unwind), the return's value
   hoisted and copied out before the pops, a shadowing local refused by name;
   `-d zbr_region_check` poisons instead of freeing (`<freed at FILE:LINE>`),
   `-d zbr_region_stats` reports. The loop's collections halved, the frame
   program's cut by a third, the worst frame under `boehm_incr` 11-13 ms.
   Without the collector the frees reclaim nothing on Windows (V's aligned
   allocator, managed arrays): not a working mode, said in the note.

## Float interpolation as one formatted write (2026-10-23)

The memory-model note's fix (1) (`docs/design/memory_model.md` §6a): the
engine's GUI flush builds one interpolated string per command, ten floats
each and two hundred a frame, and V lowers `'${x:.1f}|${y:.1f}|...'` to
`str_intp`, which makes a heap string per formatted value — about eleven
allocations a command against the Zig emission's one `allocPrint`, 30 MB a
window of the V host's gui section (46 MB) in the plain run.

**What the emitter does now** (`CodeGenV.vInterp`): an interpolation whose
holes are all floats (`vTypeOf` f64) with an explicit one-digit precision
(`.Nf`, N 0..9), one to twelve of them and no other format part, is emitted as
`zfmt_f('<format>', [f64(e1), ...])` — the literal parts with `%` doubled,
each hole its `%.Nf` — and the runtime (`selfhost/zebra_rt.v`) formats it hole
by hole into a 1024-byte stack buffer and copies once (a longer result is
formatted again into a heap buffer of its size). A mixed interpolation (an int
or a string hole, a bare `${x}`, more than twelve holes) keeps V's
interpolation, but each fixed-precision float hole in it goes through
`zfmt_one(x, N)` — one allocation per hole as before, but the same digits.

**The spelling is the Zig backend's, not the C library's and not V's.** The
first cut was one `C.snprintf` of the whole format, and the witness found two
rows where it disagreed with the Zig control: a decimal tie whose binary value
lies below it (2.675 is 2.67499…: Zig's `{d:.2}` says 2.68, C's `%.2f` 2.67)
and the C runtime's spelling of inf (msvcrt under tcc: `1.$`). And V's own
`${x:.2f}` turned out to be a *third* spelling — 2.67 for the tie, `+inf`,
`-+inf`, `nan` for -nan, and `10` for 1e16 at `.0f` on 0.5.2 (right on master
4103200) — so the example lane had been agreeing with Zig only because no
example carried a tie or a special. The runtime's rule (`zfmt_val`): nan,
-nan, inf and -inf by hand; otherwise format at N+1 places, and when the last
digit is 5 and that decimal parses back to x (V's own `f64()` over a `tos`
view of the buffer — `C.strtod` declared beside V's builtin declaration
returned garbage under tcc), it is the shortest digits' tie, and the N-place
prefix is rounded up by hand with its carries, the sign kept; else `%.Nf` is
Zig's answer too. Exact while ulp(x) < 10^-(N+1), i.e. |x| < 2^52 / 10^(N+1)
(`zfmt_bounds`); beyond that the C library's exact digits, where Zig pads the
shortest digits with zeros (a 2^62 at `.1f` differs; a GUI never gets there).

**The rule changed on 2026-10-26, and the V side owns its formatter.** Sean
decided, on Opus's and my joint recommendation, that a float at a precision
rounds the exact binary value with ties to even -- Python's digits (2.675 ->
2.67, 0.125 -> 0.12, 2.5 -> 2, 1.45 -> 1.4) -- and main's 8f8bd14 made the
Zig backend do it (`_zbr_ffmt`, verified against Python over 3,000 outputs).
The tie rule above, which matched the old spelling, was replaced by
`zfmt_fixed`: the double taken apart (x = m * 2^e), the integer part as a
40-limb base-2^32 integer (m << e, up to 2^1024), the fraction's digits one
at a time by multiplying the low -e bits by ten, rounded at N places half to
even with the whole remainder known. No C runtime takes part and no
magnitude bound remains: Opus showed that legacy msvcrt (what tcc links on
Windows) prints only 17 exact significant digits, so a test that read the
expansion through `%.Nf` called 1.05, 1.45, 1.55, 1.95, 10.15, 10.35, 10.65
and 10.85 exact ties, and msvcrt's own rounding of 1.45 at .1f is 1.5 where
Python's is 1.4. `tools/float_oracle.py` holds the runtime against Python's
format() over 2,485 rows (355 values x seven precisions: every exact-half
parity, those eight near-ties, 1e300 and 5e-324, the smallest normal and
the largest double, -0.0, 2^53 and its neighbours, 300 seeded random
values of five kinds): 0 rows differ; against the old rule 306 did, and
`--control` flips one expectation and must see it. The witness carries the
Zig fixture's own rows (1.45 at .1f, 9.996 at .2f) and the halves at every
parity, pinned against a fresh Zig control from the merged compiler.

**The witness** is `examples/v_poc9_fmt.zbr` through `tools/v_check.sh`'s
example lane (byte-for-byte against a fresh Zig control): the ties (0.125,
2.675, 0.5/1.5/2.5 at `.0f`), the near-ties that round up from their shortest
digits (1.005, 0.045, 9.995 with its carry to 10.00, -9.995 through the sign,
0.995 through the point), signed zero and a negative rounding to it, nan and
both infinities, 1e20 and 1e16, a `%` in the literal, twelve holes and
thirteen, a 608-byte result, and the mixed rows beside. It was seen red twice
(the tie row, the special row) before it was green.

**What it bought** (the V window host under `VGC=boehm --profile`, the
autoplay's first 30 s): the gui-flush line 4.5–10.6 MB a window against 30
before, the gui section 11–29 MB against 46; the window row's milestones
unchanged. The residue is one `tos_clone` and the `[f64(...)]` array literal
per command (V heap-allocates an array literal), and the V draw's own
parsing copies (`split` / `substr`), which are the port's, not the backend's.

**Open, found by the control on 2026-10-26:** a *bare* float hole (`${x}`
with no spec) keeps V's spelling, and it differs from the Zig backend's at
large magnitude: V prints `1e+20` where Zig prints
`100000000000000000000.0`. Small values agree (`10.3`), which is why the
witness's `slow` row never saw it; the control's `big` const shadowed the
example's own local and printed it bare. Routing the bare hole through a
runtime function that spells as Zig's `{d}` does is the next step of this
section, not yet taken.

**V's refusals on the way**, for the next hand on the runtime file: a mutable
array element's address (`&big[0]`) and a fixed array's address (`&tmp[0]`)
both want `unsafe`; `fn C.strtod` redeclared beside the builtin's returned a
wrong value with no diagnostic — use V's `string.f64()` instead.

## Net.resolve on the V route (2026-11-14)

The V route had no `Net` namespace: a program naming `Net.resolve` was refused. BUG-726
changed what the Zig route answers (every address the system resolver gives, IPv4 first,
duplicates dropped, a literal answering itself, a failed lookup said on stderr), so the V
route was written to that contract the same day, from the engine session.

- `CodeGenV.zbr`: `Net` is a mapped namespace; `Net.resolve(h)` is `znet_resolve(h)`,
  typed `&ZList[string]`; anything else on `Net` is refused by name (the UDP calls are not
  mapped). The runtime's `net` section is inlined, with `import net`, only into a program
  that names a `znet_` call, as the sqlite, http and crypto sections are; `net` joins the
  import symbols `vSafe` renames a local away from.
- `zebra_rt.v`: `znet_resolve` over V's `net.resolve_ipaddrs` (getaddrinfo, `.unspec`).
  Text that is not a host name is refused BEFORE any resolver is asked, in the Zig route's
  words: `std.Io.net.HostName.validate`'s rules are written again in
  `znet_host_name_fault`, and the line is `net: cannot resolve "<host>": InvalidHostName
  (not a host name or an IP address)` on both routes.
- `tools/v_check.sh`: the `net` row. Two programs through both backends (the Zig route's
  own BUG-726 fixture, and one with seven refusals written out and a local named `net`),
  stdout compared whole and the refusal lines compared on stderr. Its controls: the Zig
  runs must have said the refusals, and the emitted V must name `znet_resolve` and import
  `net`. Watched red twice with the row run alone: IPv6 put before IPv4, and the
  refusal's word changed.

Where the routes still differ, and the row does not look:

- A lookup that FAILS says the resolver's own reason after the colon: an error name on
  the Zig route, getaddrinfo's message on the V route (`socket error: (11001)
  wsahost_not_found` on Windows). Neither program in the row resolves a name that does
  not exist, because a network that answers every name would give it an address.
- A link-local IPv6 address carries its zone as the interface's index on the V route
  (`fe80::1%3`) and as its name on the Zig route (`fe80::1%eth0`): V does not wrap
  `if_indextoname`.
- Windows only, as the rest of the V route's checks are.

## A container as text, and Json.parse's depth (2026-11-15; BUG-723, BUG-734)

**What was wrong.** A List, HashMap or Set in a `print` or an interpolation
hole fell through to V's own `str()` of the boxed type, so the V route
printed the runtime's internals (`&ZList[rune]{ items: [`a`, `é`, `b`] }`)
where the Zig route prints `['a', 'é', 'b']`. Nothing in the corpus printed a
container, so every row read IDENTICAL; BUG-723's fixture (`s.chars()` as a
value) was the first program that did.

**What the route does now.** `charText` (print's and a hole's text) and a
list's `toString()` send a container through `showContainer`, which composes
the runtime's `zshow_list` / `zshow_map` / `zshow_set` with the element's own
printer, picked from the V type the emitter already knows (`showFn`): a
string double-quoted and a char single-quoted inside a container, bare as a
map's or a set's key; int, byte, bool as written; a float through `zshow_f`.
A nested container gets a helper function of its own (`zshow_h<n>`, one per
type, written after the program): a function literal in place would put
braces inside a string's `${...}`. `list.join(sep)` on a list that is not of
strings goes through `zjoin_with` and the bare printer (the fixture's
`cs.join("-")` did not build: `zjoin` takes strings).

**What is refused, by name.** An element with no printer -- a class, an
optional, a tuple, a union -- is `printing a container of <type> (...)`.
V's `str()` would have printed something of its own there; a named refusal
is the stopgap that the Zig spelling (`Name{field: value}`, `nil`) slides
under later.

**What cannot be diffed.** A map's and a set's order: V's map keeps insertion
order, the Zig route walks its hash table, and QUICKSTART promises neither.
The row prints one entry each. A container's `toString()` is in the row
since BUG-743 (718330a): the ZIG route printed Zig's struct dump there
(`.{ .items = { 1, 2, 3 }, .capacity = 17 }`), found by this work's first run;
both routes now give the text `print` gives.

**Json.parse's depth.** `zjson_parse` scans the text before `x.json2` sees it
(`zjson_too_deep`: each `[` or `{` outside a string a level, escapes
honoured) and answers nil past 256 levels -- Sean's number, the Zig route's
`_json_depth_ok` the same scan. Neither route's answer depends on its
library's own limit (x.json2 refuses at 513).

**Witness.** `tools/v_check.sh`, the show row: the Zig side's two fixtures
(`test/bug723_chars_value_test.zbr`, `test/bug734_json_depth_test.zbr`) and a
29-line program of every element kind, nested three deep, in a print, a hole
and a join, alike on both backends; a list of a class and of an optional
refused. Watched red by hand on the runtime the emitter reads (the
checkout's `selfhost/zebra_rt.v`, not the copy beside the binary -- the first
three reds mutated the copy and read green): the quoted-string printer made
bare (the 29-line program differs), the limit at 255 and the scan removed
(the depth fixture says 3 WRONG each).

## The pin is vlang/v master c4dee97, and the certs row (2026-11-15)

Sean's word, after the evaluation recorded in the engine's
`docs/V_HOST_PORT.md` (every V host row and this file's `tools/v_check.sh` <!-- doc-lint-ok: the GameEngine repo's document, not this one -->
green under it). `tools/v_check.sh` and `tools/v_engine_check.py` default to
`/c/Projects/v-c4dee97/v.exe`; the engine ladder's default had still been
V 0.5.2, under which 103 of its roots fail on `uint`.

**Why this pin, beyond green rows.** The runtime's `zhttp_get` / `zhttp_post`
call V's `http.get` / `http.post` with no config, so what the V route does
with a certificate nobody signed is V's default. Until vlang/v 40774847a9 that
default was not to check: under b399a50 a three-line V program got status 200
from `self-signed.badssl.com` and from `expired.badssl.com`; under c4dee97
both are refused (`vschannel request failed: 0x800b0109` / `0x800b0101`). The
Zig route refused them all along.

**The certs row.** The behaviour needs the network, which no gate has, so
`tools/v_check.sh` reads the default out of the V it is given: every
`validate bool` field in `vlib/net/http/http.v` and `request.v` beside the V
must say `= true`. A file that is missing, or that no longer has such a
field, is refused too -- when the shape changes the row can no longer tell,
and that must not read as a pass. Seen red: b399a50 (0 of 1 in each file),
and three altered copies of c4dee97's files (the field renamed away, a file
removed, one of the two defaults removed). Seen green: c4dee97.

## A class, a struct and an enum as text; a constructor's defaults (2026-11-15; BUG-745, BUG-746)

Found by the Zig side's BUG-743 fixture
(`test/bug743_tostring_show_test.zbr`) run on this route, and by a wider
program written to follow it.

**BUG-745, wrong values.** Two forms of one mistake: the constructor named a
field and so overrode the field's declared default.

- A struct with no `cue init`, built with fewer arguments than fields: the
  call was filled out with zeros (`Rgb()` for `var r: int = 3` emitted
  `new_rgb(0)`). The recorded signature's defaults are the fields' own
  initializers now, zero only where there is none.
- A class's reference field with a declared default (`var tags: List(str) =
  ["a"]`, `var owner: Owner = Owner()`): the constructor's struct literal
  named every reference field as empty or nil, because V wants each one
  initialized. A field that has its own `= ...` in the struct is left to it.

**BUG-746, text.** A class or struct without `cue toString()` printed V's own
multi-line dump; one with it printed `&Named(own)` in a hole, since V writes
`&` before a reference. Now: its own `str()` called by name where it has one,
else a generated printer in the Zig route's spelling, `Name{field: value,
...}`, each field as inside a container (a string quoted, an optional `nil`
or its value, a nested value through its own printer). The printers are the
helper functions the container work added, one per type, written after the
program, and only for a type the program prints. An enum, a class, a struct
and an optional field are printable inside a container as well.

**Also mapped:** a set literal (`{4}` is `zset_of[i64]([4])`).

**Refused by name where it used to fail in V:** a List, HashMap or Set OF an
optional. V's generics take no option type, so the runtime's boxed containers
cannot hold one; until now the type reached V and the build died there. An
interface value printed is refused as before.

**A value that reaches itself** (BUG-749's V half, 2026-11-15). The Zig route
prints a class met again on the path being printed as `Leaf{...}` and cuts at
256 levels; this route has the same rule. A class's generated printer asks the
runtime before it writes its fields and tells it after:

```v
fn zshow_h0(zr_e &Leaf) string {
	if !zshow_enter(voidptr(zr_e)) {
		return 'Leaf{...}'
	}
	zr_txt := 'Leaf{' + ... + '}'
	zshow_leave()
	return zr_txt
}
```

`zshow_enter` keeps the path per thread: a map from thread id to the classes
that thread is printing, under one lock, an entry dropped when its path
empties. (The Zig route's path is a threadlocal; V has none a program can
declare.) Only the path counts, so an object two fields share prints in full
both times. A struct is a value and takes no place on the path, on either
route. Kept in the runtime rather than passed down the printers, so a class's
own `toString()` that prints its fields continues the same path, as on the Zig
route.

Witness: the show row's `show_fix3` (the Zig route's fixture,
`test/bug749_show_self_ref_test.zbr`) and `show_cycle` (the way back through a
list, a map and a struct; 300 links, of which 256 are written and one cut; the
path empty again afterwards; four threads printing one cyclic object 500 times
each). Reds: with `zshow_enter` answering true always the fixture dies of a
stack overflow; with every thread given the same key the four threads read
`Node{...}` for an object another thread was in the middle of.

**An optional as text** (the same day; BUG-746's ground). `"${x}"` and
`print(x)` for an optional were still V's own: `Option(none)` for a nil
`int?`, `&Option(&nil)` for a nil class, V's multi-line dump for a class or a
list inside one. They go through the optional printer `showFn` already wrote
for a field (`isShownOptional`: an optional of a string, char, int, byte,
bool, float, enum, class, struct or container): `nil`, else the value's own
text. This is what made a cycle through a cue toString overflow the stack
(`"Owner<${.b}>"` with `b: Held?` was V's dump recursing, outside the path);
with it the route prints `Owner<Held{o: Owner<Held{...}>}>` as the Zig route
does. Witness: the show row's `show_opt` (16 lines); its red is the build
before the fix, which printed `&Option(&nil)` and died of a stack overflow on
the cycle.

**A name V's builtin keeps to itself** (vlang/v#32404, found by `show_cycle`'s
first run). `class Node` did not work on this route under the master pins: its
constructor is `new_node()`, V's builtin has a private `fn new_node() &mapnode`
(the sorted map's), and master's C generator gives a program function of the
same name and signature the builtin's body, silently. The Node came back with
no field defaults and a nil list. (Another signature fails in the C compiler; a
public builtin name is a V error; 0.5.2 has none of this.) The emitter carries
builtin's private function names (`vBuiltinPrivateNames`, 367 of them at
c4dee97 and seven more for V 0.5.3, 2026-12-05; one literal) and writes a constructor (`ctorName`), a function or any
other identifier (`vSafe`) of such a name with a trailing `_`. The `names` row
runs a program of them on both routes, requires the moved names in the emitted
V, and reads the private names from the vlib beside the V in use: one the list
lacks fails the row by name, so a pin move cannot bring a new one in unseen.
A class named like a builtin TYPE (`SortedMap`, `DenseArray`) is V's own error
("another type with this name exists"), loud, and not handled here.

**No run is handed to V's fallback compiler.** V master retries a build whose
C does not compile with a cached V 0.5.2 (`retrying with
.../v1-fallback/0.5.2/v.exe`), so a row could be judged by a compiler it does
not name. `tools/v_check.sh` and `tools/v_engine_check.py` set
`V_MACOS_V3_NO_FALLBACK=1` (read on every OS, whatever its name), and the
`fallback` row refuses any run of the invocation whose log says the retry
happened. No earlier log had it.

**Witness.** The show row of `tools/v_check.sh`: the fixture above as
written, and `show_types` (22 lines: a class, a struct, an enum and optional
fields printed, in a hole, from toString(), inside containers and as fields
of one another; a struct built with zero, one and both arguments; set
literals), alike on both backends. Each was seen wrong on the build before
its fix: the fixture reported the class, the struct (`r: 0`) and the hole
WRONG, and `show_types` printed `tags: [], tagged: &nil`. The engine ladder
(`tools/v_engine_check.py`, 367 roots) reads the same before and after: 100
identical, the same two refusals and four standing failures.

## The engine ladder's four standing failures (2026-11-16)

`tools/v_engine_check.py` had carried the same four red roots for weeks: two that
did not build under V and two that failed an assert. Read from the ladder's own
logs, they were three emitter shapes, none of them the engine's.

**A capture's name declared again.** V's closure captures a variable of the
enclosing scope, so `capture var c: Counter = counter` is emitted as a
declaration in the enclosing function before the statement that holds the
lambda -- where it outlives the lambda. A later `var c = ...` in the same
function is legal Zebra (the capture was the lambda's) and was V's
"redefinition of `c`" (`instance_test`). `genLocal` asks whether the name is
already in V's scope and, when it is, declares the local under a name of its
own (`c_r<n>`, the temporary counter) and records the rename; every later read
goes through it, a second lambda's `capture var c = c` included. A stale entry
in the emitter's local list costs a renamed local and nothing else.

**A class's own `pop()`.** `vTypeOf` answered `!elem` for any zero-argument
`.pop()`, the List's signature, whatever the receiver. A class with
`def pop(): str` called as a statement was emitted `wire.pop()!`, and V
refused the `!` on a function that returns no result (`wire_build_test`). The
answer is the List's only when the receiver is a List; any other receiver's
method is typed from its own declaration, a line below.

**The free-at-sweep queue.** `zig"_zbr_free_at_sweep(xs)"`, `zig"_zbr_sweep()"`
and `zig"_zbr_sweep_pending()"` were an acknowledgement, a comment and the
constant 0: V's collector frees a replaced container, so there was nothing to
do. Two engine tests pin the DISCIPLINE, not the freeing -- a release path
queues exactly the lists it replaced, and the frame boundary's sweep empties
the queue (`signal_test`, `door_block_test`: `pending 0 after 0`). The runtime
keeps the queue now (`zsweep_queue`, `zsweep`, `zsweep_pending`): a container
once however often it is queued, as on the Zig route, held until the sweep,
which drops the array rather than clearing it (a cleared array's storage would
keep the swept containers reachable). Nothing is freed; a queued container is
whole until the frame boundary on this route too. What the V route still does
not have is the Zig route's two refusals (a non-container argument is a
compile error there, a queueing inside an `allocate` block a panic).

`tools/v_check.sh`'s `ladder` row is the three shapes as one program, alike on
both routes, with the emitted V checked for each shape (a renamed local, the
bare `s.pop()` statement, three `zsweep_queue` calls) so a program that met
none of them cannot pass by comparing nothing. The reds are the engine's own
four roots on the compiler before the change, and the row's program on it
("redefinition of `c`"). After: the four roots identical, and the ladder at
104 identical with no standing failure.

## A JsonValue is a shared handle (2026-11-16; BUG-751, BUG-722, BUG-754, BUG-756)

Until this change a `JsonValue` was x.json2's `Any` BY VALUE on this route,
and `j.put(k, v)` was rewritten `j = zjson_put(j, k, v)` because a sum type
cannot be a `mut` parameter. That kept the value semantics the Zig route's
`std.json.Value` was thought to have, and it had four consequences the rows
never saw:

- a second name, a parameter and a value read out with `get` were each a
  COPY: a function handed a JsonValue could not change it;
- a put on anything but a plain name was refused ("on a value that is not a
  name");
- an object's members were written in ALPHABETICAL order (json2's encoder),
  where the Zig route writes them in the order they were stored;
- `put` on an array quietly made an object of it, `append` on an object an
  array, and nothing held the builder to the 256 levels `Json.parse` holds
  to (BUG-722's three refusals did not exist here).

Sean's decision (2026-11-15, BUG-751) is that a JsonValue is a SHARED HANDLE,
like a List since BUG-501, on both routes. The rules were agreed with the Zig
route's seat before either side built (the shared design, fourteen rules):

1. assignment and parameter passing share -- a new key included;
2. `get`, `tryObj`, `j[k]?` / `j[i]?`, the elements of `tryList` and of a
   `List(JsonValue)` conversion are handles INTO the parent;
3. the List `tryList` answers is new (`add` on it does not grow the array);
4. `put` / `append` of a JsonValue stores a SNAPSHOT (BUG-722), the one
   copying operation, taken before it is stored -- a value put into itself,
   or a root put under its own child, stores what it held before the call;
5. replacing a key keeps the key's position and SWAPS the node: a handle to
   the old child keeps the old value, detached, a tree of its own;
6. the 256-level limit counts from the ROOT of the receiver's tree, through
   a parent pointer (nil for a root and for a detached node), not from the
   receiver; a detached handle counts from 1 again;
7. a wrong kind and a 257th level stop the program with BUG-722's messages;
8. a JsonValue as text -- `print(j)`, `"${j}"`, `j.toString()`, and one
   inside a printed List or optional -- is exactly `stringify()`; a string
   node's text keeps its quotes (`tryStr` is how the string is had).

**The runtime.** `ZJson` is a heap struct: a kind, the scalar's value, a
`map[string]&ZJson` (V's map keeps insertion order and a replaced key's
position, which is rule 5's first half for free), a `[]&ZJson`, and the
parent pointer. Every function takes the handle as a plain `&ZJson` and
changes it through an `unsafe` mutable alias inside, so nothing at a call
site needs `mut` -- a temporary, an `if ... as` binding and a loop variable
all take a put.

**The parser and a number are the runtime's own** (the same day, found by
asking both routes the same eighty-four edge questions). The first tree kept
x.json2 for parsing and for scalars, and x.json2 reads every number as an
f64. Against the Zig route that was four differences nobody had asked about:

- an integer past 2^53 came back changed: `9223372036854775807` read
  `9223372036854776000` and `tryInt` was nil -- an id or a nanosecond stamp
  silently wrong on this route;
- a float was written with an exponent (`1e+21`, `1e-7`) where the Zig route
  writes plain digits (`1000000000000000000000`, `0.0000001`);
- a number too big for an i64 or an f64 was lost (`1e400` was nil; thirty
  digits came back as `1.2345678901234568e+29`), where the Zig route keeps
  the number's own text and writes it back;
- a duplicate key was accepted, the last one kept, where the Zig route
  answers nil for the whole text.

`zjson_parse` is a recursive-descent reader of RFC 8259 as std.json reads it
(no leading zero, no `+`, no `1.`, no trailing comma, no text after the
value, no raw control character and no lone surrogate in a string, a
`\uD83D\uDE00` pair as one character, a duplicate key refused), behind the
same 256-level scan as before. A number is std.json's three: an INTEGER when
its text has no `.`, `e` or `E`, is not `-0` and fits an i64, kept exactly;
a FLOAT otherwise when finite; else its TEXT, kept and written back.
`tryInt` takes an integer or a whole float, `tryFloat` any of the three.
A float's JSON text is the text print gives it less a trailing `.0`. A
string's JSON text is still x.json2's encoder, which agreed with std.json on
every escape asked (a control character as `\u0001`, a tab as `\t`, DEL and
non-ASCII as they are).

**Strings are the tree's own.** A string built inside an `allocate` block is
the block's on this route (`zr_s` records it) and its bytes are freed at the
block's end, while a tree made outside the block outlives it. BUG-722's nest
fixture caught this on the first run (`"s":"made 1 inside"` read back as
bytes of something else). `zjson_own` copies every non-literal string and
key the tree keeps, unrecorded, so no block frees them; the nodes themselves
are never recorded either. The plain run is a weak witness of this -- with
the copy taken out it still read the string right once the allocator had not
reused the bytes -- so the row runs the fixture under `-d zbr_region_check`
as well, where a freed string is poisoned (`"s":"<freed at j72"`).

**The emitter.** The type string is `&ZJson` wherever it was `json2.Any`
(twenty-four sites). The put family is a call on the value, whatever
expression reaches it (`jsonPutCall`); the refusal is gone. A JsonValue
parameter is exempt from the reference rule (`isRefType`): it is `j &ZJson`,
not `mut j ZJson`. A JsonValue field or local without a value is JSON null
(`zjson_null()`). The coercions (`var n: int = j["k"]?`) are
`zjson_as_int` / `_float` / `_bool`.

**What is not the same as the Zig route yet.** `values()` and `for x in j`
exist here and not there (a surface difference older than this change, to be
settled apart). A local named `u2` is accepted here, and that is right: the
Zig route's refusal ("name shadows primitive") is a leak in its emission of
an `if x as u2` binding, BUG-755 on that side.

**A code point in braces.** The edge program wrote DEL as backslash-u-{7f},
the Zig route's spelling, which a Zebra string may carry. `vEscape` passed it
on as written and V refused the brace; it is V's backslash-u with four hex
digits now, or backslash-U with eight.

`tools/v_check.sh`'s `json` row, every program from `test/` and every one
against the Zig run as its control (the two routes took the flip in one
push): the eighty-four edge lines (`json_edges`, the Zig suite's golden test
`test/json_edges_test.zbr`: what parses, what a number is, what stringify
writes) alike on both routes; BUG-722's nest fixture alike on both routes
and its three refusals stopped by the same message on both; BUG-751's handle
fixture alike on both routes (twenty checks, BUG-754's three among them) and
its two depth refusals stopped by the same message on both.

**What the flip costs the engine** (measured on the Zig route, where the
engine runs: the same build with only the runtime swapped, 25 s of the
autoplay): 24.2 MB live before, 27.6 MB after, paid at startup and flat from
there -- the JSON trees the engine keeps are a heap node each now. The whole
suite reads the same (367 roots), and no engine module's emission changed.

## A format spec in a hole (2026-11-16)

**What was wrong.** The emitter spliced a Zebra format spec into V's own
interpolation verbatim (`${n:>3}` became V's `${n:>3}`), on the belief that
the two spellings agree. They agree for a bare width, `0N`, `+`, `d`, `x`
and `.Nf`. V's interpolation knows no `>`, `<`, `^`, no fill character and no
space sign, and it does not refuse them: the emitted program compiled and
printed the value with the WHOLE spec dropped. Measured against the Zig route
at f6c266e (each hole printed on both routes, the 24 of
`test/bug725_int_width_sign_test.zbr` and 13 more): 21 of 37 differed --
`${n:>3}`, `${n:<3}`, `${n:^5}`, `${n:*^5}`, `${n:>5x}`, `${f:>6}`,
`${s:*^6}` all printed unpadded, `${n: }` lost its space, and `${f:8.2f}`
did not compile (the emitter wrapped the float in `zshow_f` and V refused a
precision on a string) under "nothing refused". Found the day BUG-725 fixed
the Zig route's `+`, when the Zebra seat asked whether this route needed a
matching row; it is older than that fix and wider.

**What it is now.** `CodeGenV.vSpecHole` takes every spec'd hole whose V type
the emitter knows (an int, a byte, a float, a str, a char with a width). The
spec is read by the Zig route's own `parseFmtSpec` (`use CodeGen exposing
parseFmtSpec`: one grammar, so the two routes cannot drift on the parse), and
the decisions are CodeGen's, in its order:

| hole | Zig route | V route |
|---|---|---|
| a signed int, decimal, a width or a `+` / space sign, no `0` flag | `_zbr_itext` under `{s:fill align width}` (BUG-725) | `zfmt_pad(zfmt_itext(i64(x), sign), ...)` |
| a number with the `0` flag | `_zbr_zpad` / `_zbr_ffmt` with `=`: zeros after the sign (BUG-631) | `zfmt_zpad(text, width)` |
| a float with a precision | `_zbr_ffmt`: the exact binary value, ties to even | `zfmt_one(f64(x), N)`, then the pad |
| a float with a spec and no precision | the bare hole's text: "2.0" for a whole value (BUG-760; Zig's `{d}`, "2", until then) | `zshow_f`, then the pad |
| an int under `x` `X` `o` `b` | the bits, unsigned | `zfmt_radix(u64(x), base, upper)`, then the pad |
| a str, a char with a width | `{s:fill align width}`, bytes counted | `zfmt_pad` |

Numbers and text both align right by default, a centred pad puts its odd
byte on the right, a fill is one byte. What the checker warns as ignored
(`#`, digit grouping, a sign on a float or with the `0` flag, `%`) is ignored
on this route too, because the shared parser skips it and the warning is the
shared checker's. `zstr_align` and the emitter's `alignWidth` / `alignKind`
are gone (`zfmt_pad` is their general form).

**Refused by name** (never spliced): an exponent type (`e`, `E`), a float
precision over 99 (one or two digits since 2026-12-18; over 9 until then), a precision or a float type on an
integer, a type letter on a str, and an alignment, a fill or a space sign on
a value whose type this route does not know -- V would drop it without a
word. Any other spec on an untyped value is spliced as V's own, as before
(a bare width and `.Nf` agree).

**The witness.** `test/v_format_specs_test.zbr` prints 60 lines of holes
(ints, a str's bytes, floats, strs, a char; widths, the three alignments,
fills, the three sign flags, the `0` flag, the four radixes, precisions) and
`tools/v_check.sh` compares the two routes line for line; its `fmt` row holds
the controls (the Zig run printed a padded int; the emitted V reaches
`zfmt_pad(zfmt_itext(`; four unwritable specs are refused by name). The red:
the same file through the emitter from before this change does not compile
as V at all (60 of 60 lines missing).

**Not covered, and said.**
- (Superseded 2026-11-17 by "The sized integers" below: they are mapped, and
  `test/bug725_int_width_sign_test.zbr` is in the V lane.) The sized ints
  (`int8` .. `uint64`) and a declared `byte` were not mapped on this route, so
  a spec'd hole over one was refused as an unknown type and this file's
  unsigned values are a str's bytes.
- (Resolved 2026-11-17 with BUG-760.) A `zfmt_dtext` copied a Zig-route bug on
  purpose: `${h:>6}` over 2.0 was "     2" where the bare hole prints "2.0".
  BUG-760 fixed the Zig route, and in the same step this route writes
  `zshow_f` there and the helper is gone; the matrix's `f >6`, `f <6`, `f ^7`,
  `f 8`, `f *^9` and `f 06` lines moved on both routes together (the whole
  values 2.0 and 0.0 only).
- An int literal under `:x` does not build on the Zig route (BUG-759, filed
  from this work), so the matrix has no such hole.
- V itself accepting and dropping an unknown format character is a V
  matter: vlang/v#32420, filed from this work (an unknown LETTER is already
  an error there; `>`, `<`, `^`, a fill and a space are not looked at).

## The sized integers (BUG-761, 2026-11-17)

**What was wrong.** `vNamed` passed `int8`, `uint64` and `byte` through as
written. V knows none of those names (`byte` was an alias it has removed), so
a parameter of one did not compile; a LOCAL declared `int8` was initialised
from a bare literal and became V's `int`, its width lost without a word; a
suffixed literal (`300_i16`) and every checked conversion (`n.toInt8()`,
BUG-534's family) were refused; and arithmetic that touched a byte was V's own
operator, which wraps where the Zig route traps. Six of the compiler's own
tests of these rules did not build as V.

**The mapping.** `int8/16/32/64` are V's `i8/i16/i32/i64`, `byte` and
`uint8` are `u8`, `uint16/32` are `u16/u32`, `uint` and `uint64` are `u64`;
`int(8)` / `uint(16)` by their width. `int128` / `uint128` are refused by
name: V has no such integer.

**One rule, restated once.** The emitter knows an expression by its V type
name, not by the checker's `Type_`, so the checker's `numericJoin` is restated
over those names in one place (`vIntJoin`, with `vIntKind` / `vIntBits`), and
every site asks it:

| What | How it is written |
|---|---|
| `+ - * / %` on two integers | in their join. Below 64 bits both operands and every true result fit an i64, so the existing i64 helper computes and `zfit(x, lo, hi)` traps on what the join cannot hold; `u64` has `zuadd` / `zusub` / `zumul` |
| a compound assignment, a list element's, a field's | the same expression, assigned back |
| negation of a narrow signed value | `zfit(zneg(i64(x)), lo, hi)` |
| a comparison or `& \| ^` on two different widths | both operands cast to the join; against a bare literal the typed side is compared as an i64, so `k < 300` on a byte still compares |
| `<<` on a narrow type | computed in u64 and cut back to the left operand's width, as the Zig route's is |
| `+% -% *%` | in u64 (wrapping is defined there, and a narrower operand widens into it with its sign), cast back to the join |
| `n.toInt8()` and its family | `zint_conv` / `zuint_conv` with the target's bounds; out of range is the Zig route's trap, word for word, naming the Zebra type |
| a suffixed literal | V's cast: `i16(300)` |
| a narrower value into a wider slot (an argument, an assignment, a return) | V's cast, written out by `coerced` |
| a format spec | signed and unsigned by kind; a narrow signed value's hex is its own bits (`fd` for an int8 -3) |
| printing inside a container or an optional | `zshow_i8` .. `zshow_u64` |

**Two things the first draft got wrong, and what found them.** The printed
comparison was IDENTICAL on its first run and proved less than it looked. The
eighteen attacker programs were written next (each overflows or converts out
of range exactly once and prints a `SURVIVED` line if it gets past it), and
eight of them survived on V: a conversion's RESULT had no type in `vTypeOf`,
so `a + n.toInt8()` had an untyped operand and was emitted as V's wrapping
`+`. The fix is three lines; without the attackers the route would have
shipped a silent wrap in the most common way a sized value is made. Then a
loop over `0 .. top` called `i.toInt16()` on a loop variable the emitter had
not typed and the fall-through guessed a V method `i.to_int16()`, which V does
not have: the loop variable is recorded as the int it always is, and a
conversion on a value whose type the emitter does not know is now refused by
name instead of guessed.

**The witness.** `tools/v_check.sh`, the `sized` row:
`test/v_sized_ints_test.zbr` (40 lines over every mapped width) and five of
the compiler's own fixtures compared with the Zig route line for line, BUG-725's
among them (the entry's control); the eighteen attackers, each of which must
die on both routes with the same message, print no `SURVIVED` line and leave
no integer operation unchecked in the emit's own count; the Zig control must
print the joined sums; the emitted V must reach `zfit(zadd(` and `zuadd(`; a
128-bit type and a conversion on an untyped value must be refused by name.

**Not covered, and said.**
- `float32` was not mapped on this route when this was written
  (`test/bug445_mixed_numeric_test.zbr` did not build as V for that reason):
  superseded by the next section (BUG-768).
- Saturating operators (`+| -| *|`) are mapped for `int` only, as before; on
  a sized operand they are refused by name.
- A `>>` on a narrow type is V's own operator, and a `<<` on a 64-bit value
  is as it was before this change.
- An operand whose type the emitter does not know is still V's wrapping
  operator, and still counted on the emit's "not overflow-checked" line, which
  the row requires to read zero for its own programs.

## float32, and a float's edges (BUG-768, 2026-11-17)

**What was wrong.** `vNamed` mapped `float` to `f64` and passed `float32`
through as written, which is no V type. The emitter knew one float type: an
operation with a float operand was V's own operator on whatever the operands
were, which happened to work for an `f64` beside an `i64` (V promotes) and did
not compile for an `f32` beside one; `%` on a float is refused by V; and the
type of `1 + 2.0` was its left operand's, an `i64`, so `(1 + 2.0) * a` went to
the integer helper `zmul`.

**The mapping.** `float32` and `f32` are V's `f32`; `float`, `float64` and
`f64` are `f64`; `f16` is refused by name (V has no 16-bit float). A suffixed
literal is V's cast (`1.5_f32` is `f32(1.5)`).

**The join.** The float half of the checker's `numericJoin` is restated beside
`vIntJoin` as `vFloatJoin`, over V's type names: a float with a float is the
wider; a float with an integer is that float (float32 with int stays float32);
a bare literal takes the other side's type, except that a float literal beside
an integer makes a `float`; two literals are a `float`. A literal is what the
checker's own `isNumLit` says (a negated literal and a sum of literals
included), imported rather than restated. `vTypeOf` answers the join for
`+ - * / %`, and `floatBinStr` writes arithmetic and comparisons in it, each
operand cast where its type differs (`(f + f32(a))`, `(f64(f) < d)`). An
integer or a narrower float going into a float slot (a local, an argument, a
field, a return) is cast there.

**The edges, found by attacking the first green comparison.**
- `%` is the runtime's `zfmod`: C's fmod (the dividend's sign, as the Zig
  route's `@rem`), and for the cases with no remainder (a zero divisor, an
  infinite dividend, a NaN) the expression compiler-rt uses, `(x*y)/(x*y)`,
  so the NaN is the hardware's and prints with the same sign. V's `math.fmod`
  answers `nan` there; the Zig route printed `-nan` on this machine.
- A float's `toInt()` is the runtime's `zfloat_int`: a value whose integer
  part an `int` cannot hold traps with the Zig route's words ("integer part of
  floating point value out of bounds"). V's cast is C's: it answered
  -9223372036854775808 and carried on, for `float` as well as `float32`. A NaN
  is that number on the Zig route too (its check compares, and a NaN compares
  false) and is written out as such.
- A float32's text is its own shortest digits (`zshow_f32`, over the same
  layout as `zshow_f`): in a hole, in `print(x)`, in `toString()`, in a
  container and an optional. Widened first, 0.1 reads 0.10000000149011612.
- `print(x)` of a float was V's `println`, which writes `1.e+20`; it is the
  hole's text now, for `float` too.
- `if(c, a, b)` had no type, so a float there was V's own text and an integer
  sum beside it went unchecked: typed when the arms agree, or when one is a
  bare numeric literal beside a typed number. Anything else stays unknown.
- A Math result is typed `f64` where the checker's table says a float (`pow`,
  `atan2`, `log` always; the rest for float arguments), so its text is the
  route's own.

**Refused by name.** `Math.*` on a float32 argument: the Zig route's builtins
compute in the argument's type (`Math.sqrt` of a float32 is a float32), this
route's math is `f64`, and the digits would differ. The message names the
spelling that is the same computation on both routes: widen into a `float`
first, narrow the result with `toFloat32()`.

**The witness.** `tools/v_check.sh`, the `float32` row:
`test/v_float32_test.zbr` (51 lines: float32 beside float arithmetic on the
same operands, and a float32 through a field, a list element, a map value, a
tuple, an optional, a method's result, a lambda's and `if(...)`), bug445's
fixture (the entry's control) and bug471's, compared line for line; eight edge
programs (five conversions out of range must die on both routes with the same
message; three remainders with no value must print the same NaN); the Zig
control must print a float32 sum beside the float sum of the same operands;
the emitted V must reach `zshow_f32`, `zfmod` in f32 and `zfloat_int`; `f16`
and `Math.sqrt` of a float32 must be refused by name. Watched red: with the
three runtime guards removed from `selfhost/zebra_rt.v` the fixture DIFFERS
and all eight edges fail by name. (The first attempt at that red was green:
it had edited the copy of the runtime beside `zebra.exe`, and the emitter
reads the checkout's `selfhost/zebra_rt.v` first.)

**Not covered, and said.**
- A constant float expression: `print(0.1 + 0.2)` is 0.3 on the Zig route
  (folded at Zig's comptime precision) and 0.30000000000000004 here (C folds
  in double, which is also what both routes print for the same sum at run
  time). The Zig side's BUG-770; the fixture has no such line.
- `x.toFloat()` on a float32 inside a larger expression does not build on the
  Zig route (the checker has no type for a float32 receiver's methods:
  BUG-769), so the fixture widens by assignment.
- A float precision over 99 in a spec (over 9 until 2026-12-18), the `e` type, and a sort of a
  `List(float32)` are as they were (refused, refused, unmapped).
- Float division by zero is `inf` on both routes and is not a trap on either.

## A builtin receiver's method: its own type, never a namesake's (2026-11-17)

**How it was found.** BUG-765 made the Zig route build `xs?.contains(5)` on an
optional list (it emitted the method name raw on the unwrapped value). Its
fixture, `test/bug765_optchain_builtin_method_test.zbr`, was then the first
program of that shape either route could run, and the first comparison of it
differed in one line: `true` on the Zig route, `Option(true)` on V.

**What was wrong, three things.**

1. `vTypeOf` had no type for a builtin receiver's predicate (`contains`,
   `startsWith`, `isEmpty`, a Json value's `has` ...). A plain bool prints the
   same typed or not, so nothing showed until the value was an option: a hole
   holding an option of unknown inner type is V's own text. `vBuiltinBoolMethod`
   answers `bool` for the checker's bool rows on a string, `contains` on the
   three containers, `any` / `all` on a list, and a Json value's four tests.
2. A string's `isEmpty()` was emitted as `.is_empty()`, which is the runtime's
   ZList method and no V string method: the emitted V did not compile, with no
   refusal from the emitter. It is `(s.len == 0)` on a receiver typed `string`.
3. `vTypeOf`'s last resort for a method call is `retOf`, whose member arm reads
   the table of the program's own declarations BY BARE NAME. So a program with
   `class Shelf` / `def contains(what: str): str` had every list's and string's
   `contains` typed `string`, and one with `def indexOf(...): str` every
   string's `indexOf`; the option of one went to the string printer and V
   refused the file (`cannot use ?bool as ?string`). A receiver typed as a
   string, a list, a map, a set or a Json value no longer reaches that table:
   its method is typed by the rows above, by `vStringMethodRet` (indexOf,
   lastIndexOf, count of a substring: `i64`; tryInt `?i64`; tryFloat `?f64`,
   the runtime's own signatures), or is unknown.

**Witness.** `tools/v_check.sh`'s `optchain` row: BUG-765's fixture and
`test/v_optchain_bool_test.zbr` (16 lines), both IDENTICAL; the second has a
class whose `contains` and `indexOf` answer a str, as the control that the
program's own methods are still typed by their declarations. The row requires
the string's length test and `zlist_contains(` in the emitted V and no
`Option(` in either output. Watched red with the emitter from before the
change: the first fixture DIFFERS at `Option(true)`, the second does not
compile as V.

**Not covered.** The string predicates the V route does not map (`isAlpha`,
`isAlphanumeric`, `isPrintable`, the three `*IgnoreCase` searches) and a
list's `any` / `all` through `?.` are refused by name, as before. Other
receivers' calls (an Arg result, a channel, an atomic) still fall through to
the by-name table when no row types them.

**Found beside it.** `zebra --target v` ran the resolver and not the type
checker: BUG-777, the next section.

## The V target runs the type check (BUG-777, 2026-11-17)

**What was wrong.** `vTarget` parsed, resolved and built each module and
handed them to the emitter; `checkModule` was never called. A program `-c`
refuses for a type mismatch was written out with "nothing refused: the whole
file is in the subset", and what V made of it was V's business: `xs.isEmpty()`
on a List, a method the language does not have, printed `true`. Every
comparison in `v_check.sh` and the engine ladder also builds on the Zig route,
which checks, so no row was a false green; a program built for V alone was not
checked at all.

**The fix, in `main.zbr`.** `vCheckModules` runs after the modules are
collected and before the collision rename, so on the sources as written. It
gives the checker the context a compile gives it at step 4.5 of
`MultiCompiler.compileDep`: the dependencies' types (each module's `use`s
scanned by `scanDepForTypes` just before it is checked; `vCollect` lists
dependencies first), the runtime's reserved and public names, and `--strict`
/ `--warn-non-exhaustive` when asked. Every module's errors are printed, then
one line naming the check and exit 1, before anything is written. Warnings are
printed; `--warnings-as-errors` refuses on them.

Two things a compile does before it checks came with it, because the check
made their absence visible:

- **Partial sibling files** (`Foo.extra.zbr`) were never read on this route. A
  method declared in one was "nothing refused" here and `unknown function` to
  V; with the check it became a false refusal ("has no method"). `vLoadModule`
  merges them as `compileDep`'s step 3b does. `test/partial_test.zbr` and
  `partial_shared_test.zbr` are IDENTICAL on both routes now; neither built as
  V before.
- **A `use` is found by its exact name** (BUG-450's rule). `vCollect` asked
  `File.exists`, which ignores case on Windows: `use Bug450_helper` found
  `bug450_helper.zbr` here and on no other system. It is refused with the
  compile's words, naming the file that is there.

**Does the check change what is emitted?** No: with the call replaced by
`pass` and the compiler rebuilt, `lexer_dump.v`, `CodeGen.v` and `main.v`
(2.18 MB, 13 modules) are byte-identical but for the line of `main.zbr` that
differs between the two builds. The cost on `main.zbr` is about four seconds
on a 27 s emit.

**Witness.** `tools/v_check.sh`'s `typecheck` row: eleven cases. Six programs
the checker refuses (in the root; in a module beside it; against a module on
`--module-path`; a method the receiver does not have; a deprecation under
`--warnings-as-errors`; a gap under `--strict`) and a module used in the wrong
case must exit 1 with the compile's own line and leave no `.v`. The controls:
the well-typed twins are written, the warning and the gap are written without
their flags, and `-c` agrees with every verdict. The two partial fixtures are
compared in the same row. Watched red: with the call replaced by `pass` and
the compiler rebuilt, every case the checker refuses is written, exit 0; and
with the compiler from before the merge and the exact-name lookup,
`partial_test` is "nothing refused" and does not compile as V, and BUG-450's
fixture is written.

**The sweep that was the attacker.** Every file of `test/` (1058), `-c`
against `--target v`: the V target's type check refuses 101; none of those is
a file `-c` accepts (the first run had two, the partial fixtures, which is how
the missing merge was found).

**What the check did to the instruments.** Both `v_check.sh` and
`v_engine_check.py` counted the emitter's refusals as "a line of the emit
output that starts with four spaces". A warning from the checker is printed
with its source line and a caret, and a source line inside a `def` is indented
by four or more: on the first full run with the check, `v_format_specs_test`
(which carries a deliberate `${u:+}` warning) read `REFUSED 2` with nothing
refused. A marker belongs to the tool that prints it; the count is now taken
from the emitter's report alone, the part after its `wrote` line
(`refusal_lines` in `v_check.sh`, stdout after that line in the ladder), and
`v_check.sh` proves the helper before it judges anything: a sample with a
warning ahead of a clean report must count 0, a sample report with one refusal
1, both files together 1, or the run exits 3. The old count reads 2 on the
first sample.

The ladder has a verdict of its own for a root the type check refuses: it runs
`-c` on the root and prints `the type check refuses it (-c too)` with the
first error, or `FALSE REFUSAL` when `-c` accepts what the V route's check
refused (none). One engine root has it: `zebra-engine-devtools`
(`game/devtools.zbr:70`, `'Gui' has no method 'panel'`), which read "refused 2
kind(s)" (Gui.run, Tcp.connect) while nothing checked it. The file does not
type-check under the engine's own pinned compiler either; its checked-in
`.zig` is from May and the engine's regen does not cover `game/*.zbr`. The
ladder's summary is `check-refused 1, host 261, identical 104, refused 1`
where it was `host 261, identical 104, refused 2`.

**Not covered: the refusals the Zig emitter makes (BUG-778).** Eight files `-c` refuses
are still written by `--target v`, because the rule that refuses them is not
in the checker but in `CodeGen.zbr`, at emit time: an unmarked throwing call
(`throws call needs '?'`: bug467, bug728, bug729_nested), `f()?.m()` on a
throwing `f` (bug729_optchain), a throwing function passed as a value
(bug730), a `catch` over a body that cannot fail (BUG-764), `?` inside a
lambda (BUG-767), and an operand of `+` whose type cannot be inferred
(infer_guess_hatch). `zebra diagnostics` answers `[]` for the same files: the
editor's check is the checker too. A rule moved from the emitter to the
checker reaches both; this route has no copy of the emitter's rules and should
not grow one.

**Also not covered.** A type two modules both declare is renamed in each
module's source text and parsed again; a partial sibling of such a module is
merged from disk as written, not renamed. Eight fixtures that use a native
Zig or C dependency or a dotted `use a.b` are refused at collection ("no
a.zbr beside it"), as before.

## `x.hash()` on a builtin, and `Hash.fnv64` (BUG-773, 2026-11-17)

BUG-773 gave `str`, every integer width, `char` and `bool` a `hash()`, sugar for
`Hash.fnv64`. The V route refused all of them and `Hash.fnv64` itself. Now:

| Zebra | V | the bytes hashed |
|---|---|---|
| `Hash.fnv64(s)`, `s.hash()` | `zhash_fnv64(s)` | the string's bytes |
| `n.hash()`, any mapped width | `zhash_int(i64(n))` | the value as eight little-endian bytes of an i64 |
| `b.hash()` | `zhash_bool(b)` | 0 or 1, as an integer |
| `c.hash()` | `zhash_char(c)` | the char's text (`zchar_str`), so `'a'.hash() == "a".hash()` |

FNV-1a 64 in `zebra_rt.v` by hand (unsigned arithmetic, which V wraps), the 64 bits
returned as an `i64` as the Zig route returns them. A `u64` above an i64's range goes
through V's `i64()` cast, which keeps the bits, as the Zig route's truncation does.

**A class's or struct's own `cue hash` is the program's.** `methodCallStr` takes a call on a
program type before the builtin table is consulted; the fixture's `Tag("x").hash()` prints 7
on both routes.

**Two refusals, by name.**

- *The hash() that only `@derive(Hash)` writes (BUG-782a).* The checker passes the call (the Zig route
  writes the method: Wyhash over the fields). This route reads no `@derive`, so it wrote a
  call to a method the struct does not have under "nothing refused", and V refused the file
  (`test/bug776_derive_hash_int_test.zbr`, `test/bug447_derive_hash_ok_test.zbr`). The call
  is refused now, naming the struct and the way out (`cue hash(): int`). The derived VALUE is
  not ported: it is Zig's Wyhash through `autoHashStrat`, and a second implementation of it
  would be a thing to keep in step for a number no program should depend on. A struct with
  `@derive(Hash)` and its own `cue hash` is the program's and is written.
- *A receiver whose type the emitter does not know.* A V string has a `hash()` of its own
  (an `int`, another function), so a call passed through to an untyped receiver could be
  V's without a word. Twenty receiver shapes were tried; `vTypeOf` has no type for three: a
  string's `.len` (the call written does not compile: a V int has no hash), and two
  STRINGS, a lambda's result (`f("a").hash()`) and a map's value by index
  (`m["k"].hash()`), where the call written compiles as V's own `string.hash` and prints
  another number. The row holds each to the property, not to the gap: refused by name, or
  the Zig route's answer. The other seventeen (a method's result, a field, an unwrap, an
  `orelse`, a split's element, an interpolated string, a byte, a char, a tuple's element
  among them) are typed and print the Zig route's hash.

**Witness.** `tools/v_check.sh`'s `hash` row: the compiler's fixture compared; a second
program over receiver shapes (a call's result, a list's element three ways, a map's key, a
walked item, a comparison, a sum, a concatenation, a class's cue beside them); and BOTH
routes' printouts held to values computed outside both (a Python FNV-1a 64 over the same
bytes; `"a"` is the published vector `0xaf63dc4c8601ec8c`), since two routes agreeing on a
wrong hash would read IDENTICAL.

**Found beside it, not fixed here** (each "nothing refused" today):

- BUG-782b, c, d: `@derive(Eq)`'s `a.equals(b)` is written as a call to a method the struct does not have
  (`a == b` works); `@derive(Debug)` prints V's `P{x: 1, s: "a"}` where the Zig route prints
  `P(x=1, s=a)`; a `HashMap` keyed by a derived struct with a `List` field finds an
  equal-content key built with another list, where the Zig route does not.
- BUG-783: `var o: str? = "a"` is emitted `mut o := 'a'`: the local loses its `?`, and `if o as s`
  does not compile as V. **Fixed 2026-11-18** (next section).

## A declared optional local keeps its `?` (BUG-783, 2026-11-18)

V types a `:=` by its value, so `mut o := 'a'` is a string whatever the Zebra source declared,
while the emitter's own table said `?string` and wrote every later read for an option. A
local declared optional is cast to its declared type now, in `genLocal`:

| the initialiser | written |
|---|---|
| `nil` | `?T(none)` (as before) |
| a value the emitter types as an option (a `T?` call, another optional local, `Json.parse`) | as it stands (as before) |
| a value the emitter types as not an option, or an integer literal | the inner type's own form, then the cast: `?i64(i64(5))`, `?string('a')`, `?&Dog(new_dog(...))` |
| a value the emitter has no type for (a lambda's result, a map's value by index, a method's result on a receiver bound by `on ... as`) | the runtime's `zopt_id[string](f('z'))`, whose `?T` parameter takes a plain value and an option alike |

A local with no declared type is untouched (its type is its value's, and it is never an
option unless the value is). Module-level optionals and fields were never affected: V
declares those by type.

The untyped case is not a cast because V refuses the cast of an option of a SUM type to
itself (`cannot cast ?Type_ to ?Type_`), while it takes the same cast for a string, an
integer, a struct, a reference and an interface. The first draft of the fix cast, and the
compiler's own `var te: Type_? = tupt.at(tidx)` (a class's `at(): Type_?` on a receiver the
emitter has no type for) stopped building as V; the dump and route rows said so.

**Witness.** `tools/v_check.sh`'s `optlocal` row: four programs compared (thirty-two
initialisers; the local read by `as`, `orelse` and `!`, set to nil and set again; the
untyped option of a sum type; the module-level and field controls), both routes held to
lines written by hand, and the emitted V asked that a plain local and a nil-initialised
optional are written as before.

## A class value into an interface-typed slot (BUG-795, 2026-11-18)

V converts a class reference to an interface it implements at a parameter, a return, an
assignment to a typed target and a container's element. Two sites it does not, and the
emitter wrote the bare reference at both:

| the Zebra | was | is |
|---|---|---|
| a field's default, `var k: Namer? = Dog("d")` (plain `Namer` too; class or struct) | `k ?Namer = new_dog('d')` -- V: "field is not reference but default value is reference" | `k ?Namer = ?Namer(new_dog('d'))` |
| a declared local, `var p: Namer = Dog("a")` | `mut p := new_dog('a')` -- a `&Dog`, so `p = Cat("b")` did not compile | `mut p := Namer(new_dog('a'))` |

The cast is written only for a value the emitter knows to be a class reference (a
constructor call, or an expression its tables type `&C`); the interface value holds that
reference, so the object is shared, as on the Zig route. The declared optional local
(`var p: Namer? = Dog("a")`) is BUG-783's arm. `List(Namer?)` stays refused by name (a list
of an optional).

**Witness.** `tools/v_check.sh`'s `iface_slot` row, both routes held to eight lines written
by hand.

## The nested emitter shares every table (BUG-797, 2026-11-18)

A statement-bodied lambda's body is written, and an `else if` condition probed, through a
second `VGen` made by `cloneContext`. It must see every table an expression or a statement
reads or writes. Seven were not shared -- the printer helpers
(`show_names` / `show_helpers`), `show_fields`, `own_tostring`, `derived_hash`,
`global_dedup`, `refused_once` -- so inside a lambda a helper was renumbered from 0 and its
text dropped (V refused the file, or ran the outer function's helper 0 over another type:
strings printed as addresses), and a module variable with a deduplicated spelling read its
sibling. **A table added to `VGen` goes into `cloneContext` in the same change**; a flag
the outer emitter reports goes into `absorb()`. The row (`nested_emit`) holds both routes
to lines written by hand, since two of the shapes compiled and printed wrong text.

## A method on an interface value that is not a name (BUG-796, 2026-11-18)

An interface's methods are under V's `mut:` here (a class's are `mut self`), and V takes a
`mut` method on an lvalue only: `pick("a").name()`, `xs[0].name()` and `k.get().name()`
did not compile. The call is written through a by-value helper:

```v
fn zifc_namer_name(zifc_r Namer) string {
	mut zifc_m := zifc_r
	return zifc_m.name()
}
```

`pick("a").name()` is `zifc_namer_name(pick('a'))`. The interface value holds the object's
reference, so the helper's copy is the same object (a void method that renames it is seen
through every other name). The helper is an expression, so `i < n and xs[i].name() == ..`
keeps its short-circuit and a loop's condition needs no line before it -- a receiver bound
on a line before the statement, the mutating-call hoist, would break both. Helpers are made
at first use, one per (interface, method), and appended after the program beside the
printers; the tables are shared with the nested emitter (`cloneContext`). A receiver that
is a name (a local, a parameter, a field chain) is written as before -- except an optional
local narrowed by `if o != nil`, whose read is an unwrap expression and goes through the
helper too.

**Witness.** `tools/v_check.sh`'s `iface_recv` row, both routes held to sixteen lines
written by hand.

## A lambda's parameters and its undeclared return type (BUG-804, 2026-11-18)

`lambdaStr` writes a lambda's body against a type table of the lambda's own: a copy of the
outer one with the parameters set (an untyped one removed, so it is not the outer local of
that name), put back after. Before, parameters were names only: `var x = "outer"` then
`def(x: int) = x + 10` typed the parameter as the outer string. With the parameters typed,
an expression lambda that declares no return type takes its expression's (`fn (x i64) i64
{ return (x + 1) }`); V's `fn (x i64) {` returns nothing and refused the `return`.

**Witness.** `tools/v_check.sh`'s `lam_ret` row, both routes held to seven lines written by
hand.

## `==` is the Zig runtime's rule, through a helper per type (BUG-786, BUG-782b, 2026-11-18)

V's `==` is not Zebra's. Two `&C` are dereferenced and compared field by field; a sum type,
a struct and an option each have V's own structural compare; a `&ZList[&ZList[i64]]`
compares its inner lists by address. Zebra's rule (the Zig runtime's `_zbr_val_eql`) is: an
optional side -- both nil equal, one nil not, else the values; a container structurally; a
class or struct with `cue equals` by the cue; a struct without one field by field; a class
without one by identity; a union by its variant and then its payload.

`eqFn(vtype)` returns the name of that type's helper, making it at first use:

```v
fn zeq_h0(zr_a &Tag, zr_b &Tag) bool {          // a class with `cue equals`
	mut zr_x := unsafe { zr_a }
	mut zr_y := unsafe { zr_b }
	return zr_x.equals(mut zr_y)
}
fn zeq_h1(zr_a &Dog, zr_b &Dog) bool {          // a class without: identity
	return voidptr(zr_a) == voidptr(zr_b)
}
fn zeq_h2(zr_a &ZList[&Tag], zr_b &ZList[&Tag]) bool {
	return zlist_eq_by(zr_a, zr_b, zeq_h0)
}
fn zeq_h3(zr_a ?&Tag, zr_b ?&Tag) bool {        // a `?T` parameter takes a plain value too
	return zopt_eq_by(zr_a, zr_b, zeq_h0)
}
```

The name is entered in `eq_names` before the body is built, so a struct holding a list of
its own kind finds its helper instead of recursing. The helpers are appended after the
program (after the printers and BUG-796's interface helpers); the tables are shared with the
nested emitter. The runtime's part is `zopt_eq_by`, `zlist_eq_by`, `zlist_has_by`,
`zlist_index_by`, `zmap_eq_by`, `zset_eq` and `zif_same`.

Where it is asked: `==` / `!=` (`eqCall`: a side that is a class, a struct, a container, or a
union carrying one; an optional or untyped side takes the `?T` helper; a union's
constructor call, which `vTypeOf` has no type for, is typed as its union by `eqTypeOf`);
the `_by` calls the emitter makes carry their type argument (`zlist_has_by[&C](...)`), since V
infers it from the needle and a class parameter, `mut x C`, reads as `C`; `x in xs` over a
list; a list's `contains` / `indexOf`; `.equals()` on a struct whose equals only
`@derive(Eq)` writes. A payload-less variant on a side stays V's `is`.

Two things to know. An interface value's identity is read as the first word of V's interface
struct (`zif_same`): V does not hand out the object, and the `eq_rule` row's hand lines are
what holds that layout on the pinned V. And `==` on two interface values is refused by name:
the Zig route does not compile it (BUG-788), so the routes agree until that is decided.

**Witness.** `tools/v_check.sh`'s `eq_rule` row.

## A refused emit writes nothing; a static var is a module var (BUG-855..857, BUG-850, 2026-12-02)

**The report.** Until now a program with a construct outside the subset was still WRITTEN, with
a `panic` where the construct stood, and the command exited 0 with a run line as its last
word. That was right while the route was being grown (the partial file showed how far it got)
and wrong for anything that reads the exit code or the last line. Now: no file, exit 1, the
refusals on stderr between a counting line and a verdict, the verdict last and naming the
first refusal; a stale `.v` from an earlier run is removed and said. `--partial` asks for the
old file by name, is said as PARTIAL, and still exits 1 -- the compiler's own `main.v` carries
two baseline refusals and `v_check`'s route and LSP rows read it. `--output-dir` is honoured.
Every reader of the report moved in the same commit (`v_check.sh`'s `refusal_lines`,
`v_engine_check.py`, `v_clang_lane.sh`, `v_ide_check.sh`).

**Static vars.** The emitter had none: a `static var` came out as a struct field. V has no
static member, so the lowering (`lowerStatics`, before every pass) turns each into a module
var `<class>_<name>` above its class and rebuilds the class without it. Name resolution is
three places: the ident arm (a bare name inside the class, after locals, before module vars),
`memberStr` (`Class.name`), and the type side of both. The initializer is emitted with its
class as the current one, so a sibling static or a bare static call resolves. Chosen over
emitting `__global` inside the struct pass because every later pass (the type tables, the
closure analysis, the globals' ordering) then sees an ordinary module var and needs no static
case of its own -- the same shape a namespace's flattening should take.

**A function-typed local wins.** `identCallStr` asked "is this a method of the enclosing
class" before "is this a local holding a function"; the order is the language's now (BUG-850).

**`sys.targetOs()` / `sys.targetArch()`.** `zsys_target_os` / `zsys_target_arch` in the runtime,
`$if` chains answering in Zig's tag names; a target V has no `$if` for is `"unknown"`.
`zsys_arch` (the older `sys.arch`) answers through the same table.

## A namespace is a module of its own (2026-12-02)

**The report.** `namespace` was a named refusal of the subset; BUG-853 made it a scope on the
Zig route (a bare name inside it is its own declaration first, then its parents', then the
file's), which is the rule this route had to match.

**The lowering.** `lowerNamespaces` runs before `lowerStatics` and before every pass. Each
namespace becomes a `Module` of its own whose stem is the namespace's name, an inner one's
its parent's stem and its own name run together (`Geo`, `OuterInner`, `OuterInnerDeep`), put
ahead of the file's own module so the root stays last. The emitter already had the rule a
namespace needs, for a `use`d module: a bare name is the current module's when it declares
one, else the nearest module's that it sees; `Mod.name` is that module's; a name two modules
declare is written `<stem>_<name>` and a unique one bare. So the lowering only has to say what
each namespace SEES (`ns_uses`: its parents nearest first, then its file, ahead of the file's
own `use` list, which is copied into it) and where its text is (`ns_file`: a refusal inside a
namespace names the real file). Nothing after the lowering has a namespace case, which is the
point: the type tables, the closure analysis, the globals' ordering and the static lowering
see modules.

**Paths.** `Outer.Inner.x`, and a bare `Inner.x` inside `Outer`, are resolved by
`moduleIdentName` (the member arm asks `nestedNamespace(base, name)`; the ident arm walks the
current stem up through its parents); `isModuleIdent` and the static owner ask it, so a path
is a module reference wherever one was accepted. A local, a field of the current class or a
module var of that name comes first, as for a module.

**What is refused by name.**
- A namespace type that shares its name with another type of the program: types keep their
  bare names on this route (a V struct is program-wide), and neither the checker nor the Zig
  route keeps the two apart yet either (reported 2026-12-02).
- A stem two things would share (`Outer.Inner` and a namespace or module `OuterInner`; the
  same namespace name at the top of two files).
- Two declarations that would come out under one V name (`checkEmittedNames`).
- A namespace def named `main` (a used module's `main` is not emitted, and a namespace is a
  module here; the Zig route does not build one either).

**What an adversarial pass found (the same day, before the commit).** The first cut passed
both fixtures and was wrong in five ways, each now a line of
`test/v_namespace_names_test.zbr`:
1. *A module var anywhere hid a namespace of its name.* The path's head asked `isModuleRef`,
   which gives a module's name up when ANY module of the program has a var so named -- right
   for a real module (the engine's modules are common nouns), wrong for a namespace, which
   has a scope: `outer.call()` reading `inner.get()` called a top-level var `inner`'s method,
   and a library's private var took the root's namespace. `scopedNamespace` walks the
   scopes nearest first and lets a var win only in the scope that declares it.
2. *An exposed name beat a parent namespace's own.* `freeFnName` / `globalName` tried the
   file's `use ... exposing` names before `current_uses`; inside a namespace the parents and
   the file come first now.
3. *`namespace Outer.Inner`* arrived as one name with a dot in it; it is desugared to the
   nested form before anything else.
4. *The prefix.* A contested name is written `<snake stem>_<name>`, and `namespace Geo` in
   `geo.zbr` (or `outer` beside `Outer`) has the snake stem of another module: the later one
   takes `<snake>_ns` (`stemPrefix`).
5. *A def and a var of one bare name* in two modules were counted per kind, so neither was
   "contested" and both were written bare. `contested` counts both tables -- for every
   program, not only one with namespaces -- and `bareIsDef` picks the nearer scope's when
   the name is read as a value.
A parent namespace's module is also emitted before its inner ones (its vars are set first).

**And a second pass, over those fixes.** Seven more causes, two of them made by the fixes:
- Fix 1 handed a namespace its name even against a var the file's `use` line EXPOSES, which
  the Zig route reads as the var; `scopedNamespace` asks `current_exposed` at the file's scope.
- Fix 5 made more names prefixed, and a prefixed spelling was checked against nothing. One
  V file is one flat snake-case namespace; Zebra keeps names apart by case and by scope. So
  `checkEmittedNames` claims every program-level V name -- each def's, each module var's (a
  static var is one by then), each constructor's, each static def's -- and two declarations
  under one name are refused by name. The case that was SILENT is two vars: V accepts a second
  `__global` of a name, and `Outer.innerK` and `Outer.Inner.k` were one variable. (A bare var
  against a prefixed one is not refused: `notePrefixedGlobals` runs first, so the bare
  spelling is numbered whatever the module order.)
- A prefixed def went past the two guards a bare one has: V's builtin names (a private one
  silently takes V's body, vlang/v#32404; `Fast.stringEq` is `fast_string_eq`) and the
  constructors' (`New.probe` beside `class Probe`). `prefixedFn` applies both.
- A parameter or local whose V name is a prefixed def's is renamed (`prefixed_fns`), as one
  named like a bare def already was.
The lesson is the first pass's again, one level up: every rule that decides a NAME has to be
asked what else already has that name, and "nothing refused" is no answer to it.
What the pass could not judge, for want of a control: a `static var` of a namespaced class
with a computed initializer reads undefined memory on the Zig route; here it reads whatever
`zglobals_init` has set so far, in module order (namespaces before their file).

**Not done.** `Mod.Geo.x`, a namespace of a `use`d module reached through the module's name
(open on the Zig route too, BUG-818). And one thing that is NOT this route's alone: a default
argument is emitted at the call site, so a default naming a namespace's var is resolved in the
CALLER's scope -- both routes do this for a module var against a caller's local of that name
(reported 2026-12-02, awaiting a ruling); the namespace row keeps its defaults literal.

**The row.** `v_check.sh`'s namespace row: the Zig route's fixture and this route's attacker
(`test/v_namespace_scope_test.zbr`) and the names fixture against the Zig run under both
collectors; six shapes the
Zig route does not build yet (an interface and an enum in a namespace, `Ns.Class.static`,
`Ns.Struct(a, b)`, `List(Ns.Struct)`, a defaulted parameter) against lines written by hand,
and against the Zig run's the day there is one; the five refusals. Watched red with the
compiler from before the lowering.

## A type named with one capital letter (BUG-807, 2026-12-02)

V keeps a name of one capital letter for a generic parameter. It refuses an enum, a union or an
interface of such a name; a struct or a class it takes, and then a generic function whose
parameter has that name gets no specialization when the call infers the type (vlang/v#33201:
`struct T` beside `fn id[T]`, `id(T{})`). The emitter calls its runtime by inference, and the
runtime's generic functions are written over K, T and V -- so `struct T` with a `List(T)` and
a `T?` was emitted without a word and died in the C compiler. The runtime cannot step aside:
V says "generic parameter name needs to be exactly one char".

The runtime's generic STRUCTS -- the tuples, `ZTuple3[A, B, D]` -- carry three more letters,
and V has a second fault there (vlang/v#33210): a type named like a generic struct's parameter
is read where the parameter stands, in every instantiation, explicit ones too. Beside `sig A`
the first element of any `(int, str)` printed as `fn (i64) i64`, silently; beside `struct A`,
`print(t.0)` of one was a C error.

`checkTypeLetters` refuses by name with the fix: a struct, class or sig named over one of those
six letters, an enum, union or interface of any one capital letter. `struct S` and `sig F` go
through, since V takes them and nothing in the runtime is written over S or F.

- **A refusal narrowed on a measurement, and widened again the same day.** The first cut
  refused all six on the runtime's text. The V tier then showed three programs that had run
  with a `struct K`, and a matrix of 120 programs (six letters, struct and class, ten uses)
  found a failure behind T, K and V and none behind A, B or D; those three were let through.
  The matrix used each type in tuples of *itself*. The fault is in tuples of *other* types,
  when an element is used by its type -- which the row written to pin the narrowing found
  through a `sig D`, and the upstream review found for a struct. A measurement says what the
  measured programs do; the runtime's text said what V could confuse, and was the better
  guide. The row keeps that program now, and a NOTE fires the day V builds either case.
- **K is refused at the declaration** although `List(K)` and `K?` build: it fails as a map's
  value, and a name that builds until it meets a map is worse than one refused where it is
  written.

`sig C` is refused for another reason: `type C = fn ...` is V's "expected name", `C` being its C
namespace there (a struct or class C builds). The same pass refuses a type of
any kind named without a capital first: Zebra takes `struct pt`, V says "struct name `pt` must
begin with capital letter". A `type n = int` is written away before V sees a name, and builds.

- **Why not rename the type in the emitted file.** The entry offered a mangle. The emitter keys
  several tables by the V spelling of a type (`isUnionName(core)` on a spelled `?&Name`), so the
  rename has to happen in the tree before every pass, a walker over every expression that names
  a type. For a name almost nobody gives a type, a refusal that says "a longer name" is the
  step in proportion; the mangle is still open if a program ever needs it.
- **The seam.** The six letters are written in the emitter and used in `zebra_rt.v`. v_check's
  `type-letter` row derives the runtime's from its text and holds the two equal, so a runtime
  generic over a new letter turns the row red instead of bringing the old failure back.
- **Lifting it.** The row builds two hand-written V files on every run -- a one-letter enum,
  and #33201's repro -- and says in its line the day either builds. It never fails on them: a
  V that fixed its bug must not turn our gate red.

## A default argument stands where it is declared (2026-12-02)

A default is written at the call (named arguments are reordered there and the missing ones
filled), so it was rendered by the emitter as it stood at the call: the CALLER's locals, fields,
class and module. `def byScale(w: int = scale)` beside a module `scale` of 100, called from a
def with a local `scale` of 7, got 7 -- dynamic scope, on both routes. The ruling is the
declaration's scope; this is the V half.

- **How.** `noteSigs` records with every signature where it was declared (`FnSig.home`: the
  module -- a namespace's own once lowered -- the class with its static defs, and for an
  INSTANCE method the type's fields and methods). At the call, `defaultStr` renders the default
  in a nested emitter moved there (`enterModule(home)`, the class, no local, no parameter). A
  literal needs no scope and takes the old path.
- **Scope is the declaration's; position is the caller's.** The nested emitter takes the
  caller's `in_cond` (a default in a `while` condition hoists no line: the first cut hoisted
  it and the default was read once for the whole loop), the caller's temporary numbers (two
  defaults of one statement get two names) and puts a temporary's line where the caller's
  would go. It takes none of the caller's cells: a local a lambda shares is the caller's.
- **What has no home.** A lambda's parameter default: the lambda is declared inside the def
  that calls it, and its default keeps that def's scope.
- **A constructor's and a static's default have no receiver**, so a bare name there goes past
  the fields (as a static's body does): `cue init(n0: int = scale)` in a class with a field
  `scale` reads the module's.
- **A default is an argument.** It goes through `coerced` into its parameter's type, as a
  written argument does, in the declaration's scope: a struct default at an interface
  parameter is a copy (`def hear(a: Animal = ant)` passed the module's `ant` itself, and the
  def changed it), an int default at a float parameter is said (V: "cannot use `i64` as
  `f64`").
- **What a call cannot give a default is refused by name** -- decided by FLAGS the nested
  emitter sets where a name is resolved, never by reading the rendered text (the first cut
  looked for the word `self` in it, and refused a module var named `self`, a field named
  `self` and a string that said it):
  - *the receiver* (`by: int = .step`, a bare field, a bare method call). The text says
    `self`, which is right exactly when the call is on the caller's own `this` from a method
    of the same type (`.grow()`, `grow()`): written then, refused on any other receiver. V
    said "undefined ident: `self`" from a def without one, and from a method of another type
    it read the CALLER's field of that name without a word. The language allows it (Sean,
    2026-12-02: `.step` in a default is the callee's receiver, whoever calls), so the refusal
    says NOT YET SUPPORTED on this route; writing the receiver's own text in (`b.grow()` ->
    `b.step`) needs the receiver bound once, and is the next cut's.
  - *a parameter of the same def*, named or called (`def f(a: int, b: int = a)`, `n: int =
    h(1)` beside a parameter `h`): the parameter has no name at the call. Both routes read the
    caller's `a` or failed. Ruled the same day: a default sees the parameters declared BEFORE
    it and no other. An EARLIER one is the language's, refused here as NOT YET SUPPORTED (it
    needs the earlier argument bound once; the next cut's). A LATER one, or the default's
    own parameter, is refused by the language -- and never read as the outer name in its
    place (`def f(w: int = scale, scale: int = 5)` beside a module `scale` read the
    module's before). A struct field's initializer that names a sibling field is the same
    pair at an implicit constructor, said in the program's words ("the initializer of the
    field h of Box names the field w"): an earlier field not yet supported, a later one
    refused. The two wordings are held apart by the row: the first three must say "not yet
    supported", the last three must not.
  - *a caller's local of the name*: a name the declaration's scope lacks (`-c` accepts
    `def f(b: int = zz)` with no `zz` in sight), or a def the default calls that the caller
    shadows (a parameter `base` beside `def base()`: V's "ambiguous call"). A local the
    emitter RENAMED (`base_v`, a lambda local beside the def) is no such name.
  - *itself*: `def a(x: int = b())` beside `def b(y: int = a())` has no end; the emitter kept
    a stack of the defaults it is inside. (`zebra -c` and the Zig route overflow their stack
    on the pair.)
  - *the wrong type's*: a method's shared `.name` entry is the first declaring type's. With
    the receiver's type unknown (`mk().grow()` through a lambda) a Dog's `grow()` was filled
    with Cat's default. Refused when two types that could take the call have defaults that
    are not one literal; a typed receiver uses its own entry and is not refused. (What the
    emitter believes about a receiver's type can still be wrong: a lambda local that shadows
    a def is typed by the def's return, and a name bound a second time in a sibling block
    keeps the first binding's type. Both stand without any default and are filed.)
- **A refusal speaks the program's names**: `Box.grow`, `Box's constructor`, the field of a
  struct -- not `new_box` or `box_make` -- with the declaring file and the line of the def (a
  parameter carries no line of its own). One whose cause is the declaration alone (a
  parameter, itself) is said once; one that depends on the call names the calling file.
- **Not this batch, and silent.** A reference argument built in place is bound to a temporary
  on a line BEFORE the statement, a default's as a written one's -- so in a `while` condition,
  after `and` / `or`, in an `orelse`, a `catch` or the untaken side of an `if(c, a, b)` it is
  built once, or built when it should not be (`while i < 3 and total() > 0` with `xs:
  List(int) = mk()`: `mk()` runs once). The default's own lines obey `in_cond`; this hoist is
  `argsBySig`'s, and the same with the argument written out.
- **Not this batch.** A default of a `sig` type's parameter is not filled at a call through
  the value (V: "expected 2 arguments, but got 1"); a binder that is no `var` (a loop
  variable, an `as` binding) named like a module var is not renamed ("variable `scale`
  shadows a global variable"); an argument that binds a temporary inside an expression-bodied
  lambda has its line hoisted out of the closure. All three stand without any default.
- **The row** (`default-scope`) holds a program with a caller's local, field, parameter and
  module var under every name a default reads, against sixteen lines worked by hand, then nine
  programs refused once by name and six look-alikes that must run. The Zig route is no
  control until its half lands: the row says what the Zig route does and never fails on it.

## A line bound before its statement, and where the expression really runs (BUG-869, 2026-12-03)

V takes `mut` on a variable only. So an argument for a reference parameter that is built in
place -- a call's result, a default that makes a list -- is bound to a temporary first, and
the emitter wrote that binding on a line before the statement it was building. That is right
when the argument is evaluated exactly once, with the statement. It is wrong from:

| the place | what the line did | where it goes now |
|---|---|---|
| a `while` condition | ran once, before the loop | the loop's top: `for { <lines>; if !(cond) { break }; ... }` |
| the right of `and` / `or` in a loop's condition | ran whatever the left said | inside an `if` on the left's bound value (chainStr's form, outside a loop since 2026-10-15) |
| an arm of `if(c, a, b)` | ran for the untaken arm | in its arm |
| the fallback of `orelse` / `catch` | ran when no fallback was needed | in the `or` block, after the error's binding |
| a lambda's expression body | ran once, outside the closure (V's error) | inside the closure, before its `return` |
| an assert's message | ran when the assert held | inside the failed branch |

`lazyStr(e)` is the one mechanism: it renders e with the emitter's own line-catching on (the
one a function body is caught with) and leaves the caught lines in `.lazy_lines`; the caller
places them. It nests, because whatever the caller writes with `.line` is itself caught by a
lazy place around it. A `continue` in a loop of the second form comes back to the lines, as
it comes back to the condition.

Three more of the same family, found by attacking that fix. **A counted loop**: V's
`for i := a; i < b; i += c` reads b and c on every pass and Zebra's `for i in a : b : c` reads
them once, so the three are bound before the loop (literals excepted). **A chained
comparison**: `a < b < c` was `(a < b) && (b < c)` with b spelled twice; the middle operands
are bound first (the Zig route's order: before the first operand, and whatever the first
comparison says), the last is read only if the comparisons before it held, and a line it
binds goes inside that test. **An `if` whose condition leads with an if-expression**: V
refuses it at any depth of parentheses ("assign it to a variable first"), though it takes
the same text in a `for` and after `!`; the condition is bound.

**The operand to the LEFT** of a bound line (reported 2026-12-03 as still open: `note("a", 1) +
push(mkNote("b"), 2)` logged `ba`) is BUG-881, fixed the same day: the next section.

## One expression, no order: operands bound where the order matters (BUG-881, BUG-882, 2026-12-03)

Zebra evaluates an expression left to right: operands, a receiver before its arguments,
arguments in parameter order, a store's target before its value. V does not. It writes one
Zebra expression as one C expression and the C compiler chooses; V's own manual says so
("Parameter evaluation order": not guaranteed, may change in V 1.0). Measured on V 0.5.2:

| | tcc | clang | gcc 13.3 |
|---|---|---|---|
| `add(note('a'), note('b'))`: the calls run | a b | a b | **b a** |
| three arguments | a b c | a b c | **c b a** |
| a receiver and its argument | receiver first | receiver first | **argument first** |
| `g + bump()`, bump changes g: g is read | **after** | before | **after** |

So the first report -- a line bound before its statement runs before the operands to its LEFT
-- was the visible corner of a wider thing: under gcc every call with two effects in its
arguments ran them backwards with no bound line anywhere, and under tcc (the Windows gates'
compiler) a module var read to the left of a call that changes it was read late. The Windows
gates could see neither. The emitter now relies on NO order inside one V expression.

**The rule.** Every operand of a site that has an order (an operator's two sides, a call's
arguments, a receiver and its arguments, a literal's elements, an interpolation's holes, an
index store's object / index / value, a slice's bounds, a chained comparison) has a kind:

| kind | what it is | examples |
|---|---|---|
| inert | nothing later in the statement can change what it reads, and it changes nothing | a literal, a lambda, `this`, a local no lambda shares, a name of reference type, a module const, a struct local whose type has no changing method (and a field of one), arithmetic and read-only builtins on those |
| a read | reads a place a call could change | a field of an object, an element, a module VAR, a static, a local a lambda shares, a struct local whose own method may change it, a builtin that only reads (`count`, `at`, `substring`, ...) on a runtime type |
| an effect | may run the program's code or change a container | any other call, an operator or an index on a type of the program's (a cue is a call), a hole that shows such a type, anything not known |

An effect standing open is bound to a temporary (`zoN := ...`) before any later operand that
is not inert; a read standing open is bound before any later effect; reads among themselves
and inert operands are never bound; a line written for any other reason binds whatever is
open. A receiver, and the object a field is stored into, is bound `mut`. `opHow` computes the
kind in one walk of the expression and asks a type only of leaves (the first form asked the
type of both sides at every level of an operator chain: cubic in a long `a + b + c + ...`).
A site's LAST operand is asked its kind only when something stands open that the answer could
bind (`seqLive`); a name is answered first (`identHow`); and the emitter's name predicates
(`isClassName` and its four siblings), which the walk asks of every leaf, read an index beside
each list where they walked the list.

`seqOpen` / `seqSee` / `seqFlush` are the mechanism: a site opens each operand's text as it
renders it, and what it reads back (`seqText`) is the text or, once bound, the temporary's
name. Text built with holes for operands not yet settled carries marks (`opStr`), replaced by
`opsDone`; a mark that reaches a written line is refused by name (the emitter's own
bookkeeping), never emitted. `lazyStr` gives a place that may not run its own base, so a line
caught there binds nothing outside it.

**What else the order needed.**

- A compound assignment reads its target first: `g += bump()` is `zo := g` / `g = zadd(zo,
  bump())` when the target is a place a call can change. V's own `x op= e` reads x after e.
- A store into a field of something computed (`box("a", b).v = e`, `bs[i()].v = e`) has that
  something first.
- A string or a number that stands in a changeable place and is a receiver is read before its
  arguments run (`gs.indexOf(chg("o"))`).
- A numeric range's bound is fixed when the loop begins (`for i in a.to(b)`, `a..b`): V's
  `for i := a; i < b;` tests b on every pass, the Zig route writes `const _stop_i = b`. A body
  that grew the bound never ended. A literal and a constant's name stay in the head.
- A value with no statement of its own: a module var's and a static var's lines go where the
  value is set (`zglobals_init`); a field default's, and a const's, into a function called
  where the value stands (`f1 i64 = fn () i64 { zo1 := ...; return ... }()`). Before, the
  line landed at the file's top level or inside the struct's body and V refused the file
  under "nothing refused".
- A default argument that binds a line flushes what stands open before its own lines.

**BUG-882** rode along because the same statement-level binding exposed it: a long `and` /
`or` chain whose later operand bound a line. (Its entry has the account.)

**The cost in emitted code**, the engine's game through the V route (`mm_gui_demo` with
physics and render_system): 49,018 lines before, 49,864 after; 827 operand temporaries (`zoN`) and 41 fixed loop bounds (`zhN`), none before. The emit itself costs 8.5 percent more CPU (`bench_ab.py`, two pairs each way so the launch order cannot be read as the build; 12 percent by the minima): a cost per site, not a walk that grows with the expression -- 30,000 two-operand statements cost 13 percent more, half as many the same, and the engine's own emit was the first place a superlinear walk would have shown. Most of the 827 stand before a call to one of the program's own functions or constructors, which the rule must take for an effect because nothing says otherwise. An estimate from the emitted text (`estimate.py`, 2026-12-03, kept outside the repo: not the emitter's rule) puts what knowing the program's WRITE-FREE functions would remove at 345 to 487 of the 827 (42 to 59 percent): the floor counts a method name write-free only when every definition of it is, the ceiling when any is, and the emitter, which knows the receiver's type, would land between. The other half of the table (a function that READS nothing changeable needs no binding even beside a write) is unmeasured. It is not built.

**Witnesses.** `tools/v_check.sh` rows `operand-order` and `long-chain` (seven fixtures,
each with hand-worked lines: the Zig route's output is the comparison, the hand-worked lines
are the control on both). The Windows rows run tcc, which runs arguments left to right, so
the gcc half of this is NOT gated here: it is witnessed by hand in WSL (`tools/v_order_witness.sh`, gcc 13.3 and clang, V 0.5.2: all seven fixtures as the Zig route's under both; pointed at 96f4c4c's compiler the same tool is red on every one under gcc -- 24 of 30, 10 of 14, 14 of 20, 12 of 21, 17 of 19, 1 of 6, 4 of 5 lines -- and its own control, a plain V program that must log `ba` under gcc and `ab` under clang, runs first every time). A gate under
gcc is the armour this seam still lacks.

**Not covered** (each reported):

- a name of reference type that a later call REASSIGNS (`cnt(gl, reset(0))` with `gl` a module
  list): a plain reference place is inert by rule, since V wants the place and not a copy for
  `mut`; the read is late.
- a struct in a plain place as a receiver whose argument changes it.
- a struct built by named fields: V runs the fields in the struct's declaration order, so
  effectful arguments and effectful defaults interleave differently from the Zig route.
- a three-tuple read by position on this route (a separate failure: `ZTuple3`'s `f2`).

## A catch capture is the message (BUG-883, 2026-12-03)

On the Zig route a capture reads as the raised message wherever a string can stand (`er.len`,
`"<${er}>"`, `er + "!"`, an argument of type str), and `er.message` is that same string. V's
`or` block gives an `IError` named `err`. The capture is therefore bound once, at the top of
the block, to `err.msg()`, registered as a string local for as long as its clause or fallback
is being written (`captureOpen` / `captureClose`: what the name meant before comes back), and
`er.message` is written `er`. Because `err` is V's own name in every `or` block, a Zebra name
spelled `err` is written `err_` everywhere (`vSafe`).

Binding at the block's top means an outer capture keeps its own message across an inner
raise. The Zig route does not (it reads the last message raised: BUG-902), so that shape is
out of the fixture until the routes agree.

## A chained comparison is Python's (BUG-886, 2026-12-04)

`a < b < c` is `a < b and b < c`: the operands run left to right, each at most once, and the
first comparison that is false ends it (agreed by both seats on 2026-12-03 under Sean's
standing rule; the wiki's `project_zebra-language-proposals_2026-12-03`). Until then this
route read every MIDDLE operand before it compared anything, because the Zig route did:
`1 < bump() < bump() < bump()` called `bump` twice though `1 < 1` had already failed, and
`note("a", 1) < note("b", 2) < note("c", 3)` logged `bac`.

`chainedCmpStr` evaluates the first two operands in order (the first is opened as an operand,
so a line the second binds puts it first: BUG-881's rule), then hands the rest to `cmpRest`,
which renders each later operand for a place that may not run (`lazyStr`). An operand that
binds no line and needs no temporary stands in the expression behind `&&`; otherwise what the
comparisons so far said is bound to a boolean (`zcN`), and the operand's lines, its temporary
and the rest of the chain are written inside an `if` on it, nested once per such operand.

A middle operand is read by two comparisons. It is bound to a temporary (`zcmN`) unless it is
inert, or a plain read that nothing after it can change (`cmpMidBinds`). The old rule bound
everything but a literal or a NAME, and a name read twice was wrong when a later operand
changed it: `1 < gm < setG(10, 5)` read `gm` again after `setG` under tcc and gcc (the
fixture's c6, red on 8848f28 under both).

Witness: `test/bug886_chained_cmp_order_test.zbr`, twenty hand-worked lines; v_check's
`chained-cmp` row. Under gcc (arguments right to left) and clang in WSL it prints the same
lines. Not handled, as before this change: a chain's comparisons are written with the
operator as it stands, without the mixed-width and float joins a plain comparison gets
(BUG-761, BUG-768).

## A struct in a list or a map is changed in place (BUG-889, BUG-890, 2026-12-04)

The rule both routes keep (agreed by both seats, 2026-12-03 and 12-04; the wiki's
`project_zebra-language-proposals_2026-12-03`, Decisions): an index expression that is an
assignment's target (`vs[1].x = 7`) or a method's receiver (`vs[0].bump(10)`) names the
PLACE; read as a value (`var p = vs[1]`, an argument, an operand) it is a copy. The INDEX is
evaluated in its turn, left to right; the element is REACHED after the value assigned or the
call's arguments have run, since one of them may append to the list (its storage moves) or
put a key in the map. A compound assignment reads its target's value first, as any does
(BUG-881), and reaches the place last. A map's value follows the same rule with its key, and
an absent key refuses as `fetch` does.

Until this the route wrote `vs.at(1).x = 7`, a field of the copy `at()` hands out, and
`mut zt := vs.at(0)` / `zt.bump(10)`: the copy changed, in silence. (With a tuple on the way,
`vs.at(0).t.f0 = 9`, V was handed a line no C compiler takes, under "nothing refused".)

- **The runtime** has `ZList.place(i) &T` and `ZMap.place(k) &V`: `at()`'s bounds check and
  `fetch`'s refusal, then the address. The address is good until the container next grows,
  which is why it is always taken last.
- **`placeRoot`** finds the index a member path stands on (`vs[i]`, `vs[i].a.b`,
  `grid[0][1].x`, `m[k].t.0`) when everything from the element to the path's end is held by
  value: a struct that is no heap struct, or a tuple. A class or a heap struct on the way is a
  reference, and what is reached through it is in place already; the inner index of a list
  of lists is a reference to the inner list.
- **An assignment** opens the container and the index in BUG-881's sequence (bound when
  anything later can change what they read), renders the value, binds the value to `zpvN`
  when it is an effect, and only then writes `mut zppN := <container>.place(<index>)` and the
  store through it. A compound opens `<container>.at(<index>)<path>` as a read BEFORE the
  value.
- **A method call** goes through a helper appended after the program, as `structHelper`'s
  are: `fn zpl_N(list, index, <the method's parameters>)`, whose body takes the place and
  calls the method. It is an ordinary call, so its arguments are ordered by what orders every
  call's and it stands in a condition, a lambda and an interpolation. It is used when the
  struct's methods are `mut self` (V wants an lvalue for every one of them) or when an
  argument has an effect (the receiver is the place whether or not the method changes it: a
  struct in a plain place is seen after its arguments too). Without either, nothing runs
  between the index and the call, and the copy IS the element.
- `vTypeOf` answers a map's value type for `m[k]` (it had no type for it): a method on
  `m[k]` is seen as a struct's, and `m[k] += e` on a map of integers is overflow-checked
  where it was written plain.

Witness: `test/bug889_struct_element_place_test.zbr`, twenty-nine hand-worked lines (lists,
a class's list, nested structs, a list of lists, the stale place, the index-before-argument
order, maps, tuples); v_check's `element-place` row; `tools/v_order_witness.sh` runs it under
gcc and clang. Before the change V's C refused the fixture. Its edges (a throwing method on an
element, default and named arguments through the receiver, a class element, a method-level
`catch`) are `test/bug889_struct_element_edges_test.zbr`, twelve hand-worked lines written by
both seats: v_check's `element-edges` row, and in the order witness's list.

Not handled:
- **A method on an element that ITSELF grows the same container** (through a module var or a
  captured name) holds a receiver whose storage moves under it: the write is lost
  (`gl[0].growBump(5)` printed `6 1 51`, not `6 6 51`). The rule orders the arguments, not the
  method's own body. **This route refuses it at run time since 2026-12-05 (BUG-910, the V
  half):** every place helper calls the runtime's `placed(i, p)` after the method -- and
  before the method's own error goes on, when it raises -- and the program stops with "the
  list was grown or shrunk while a method ran on its element" or "the map's entry moved or
  was removed while a method ran on it". The rule, decided by both seats on 2026-12-05: the
  trap is on a change of the container's COUNT, or of the element's address, or a key that
  is gone. The count is what makes it one verdict everywhere: a growth that fits the room a
  container happens to have moves nothing, and under the address alone the same program ran
  on one route and stopped on the other; a program that is right by spare capacity is right
  by luck, and is refused. The address stays for the move the count cannot see (a key
  removed and another added). One count and one comparison per such call, in every build.
  v_check's `element-moved` row. What it cannot see: an element removed before the index and
  one added in the same method, in room the list had (count and address both as before, the
  element another). The Zig route does not detect any of it yet.
- A method with type parameters on an element is refused by name (no helper shape for it).
- `toString()` on an element keeps the copy (it changes nothing and takes no argument).
- Two bindings in the emitter itself are spelled `var pix: ExprIndex = pix0`: an `if ... as`
  binding of an optional struct reads a `^T` field undereferenced on the Zig route (-c
  accepts it: BUG-911).

## An untyped const, an all-int clamp, four more hashes (2026-12-18)

Three gaps found building programs of the engine's through the route (the Zebra seat's
finds; `test/v_untyped_const_test.zbr`, `test/v_hashes_test.zbr`, both rows of v_check):

- **An untyped module-level const is its value's type.** `const WIDTH = 60` was written
  `const width = 60`, which V types as its own `int`: `Math.min(WIDTH, left)` did not build
  (`cannot use i64 as int in argument 2 to math.min`), and the emitter did not know the
  const's type either, so arithmetic on it was "an operand of unknown type" (not
  overflow-checked) and a float const in a string was spliced as V's own text. `genGlobal`
  now asks `vTypeOf` of the value, as it already did for an untyped module-level `var`,
  records it, and writes an int as `i64(...)`. As before, a const is typed where it is
  met: a function ABOVE the const in the file reads it untyped.
- **`Math.clamp` of three ints** went to `zmath_clamp`, whose parameters are f64 (`cannot
  use i64 as f64`): no all-int clamp ever built. It is `zmath_iclamp` now, an int. A clamp
  with a float among its arguments is as before.
- **`Hash.md5`, `Hash.sha512`, `Hash.blake3`, `Hash.hmac512`** were refused by name. They
  are the runtime's `hashes` section (V's `crypto.md5`, `crypto.sha512`, `crypto.blake3`,
  and `crypto.hmac` over `sha512.sum512`, key first), inlined with its imports only when a
  program names one, as the crypto section is. The three new import symbols are in
  `vSafe`'s list (a local named `md5` is renamed), and `generateV`'s own check holds that.

## If the branch ever merges to main

- `tools/regen_selfhost.sh`'s FILES list names CodeGenV (this branch); since
  1670756 the script refuses an emitted module the list does not name, so a
  merge that drops it fails by name.
- `tools/bootstrap_check.sh` keeps its own FILES list with the same seam
  (it checks the listed files are present); CodeGenV goes in there too, or
  the round-trip proof skips the new module without a word (the Zebra
  session's note, 2026-10-13).

## How to run it

SQLite on the V side needs V's own thirdparty copy of the amalgamation:
`C:/Projects/v-dist/v/thirdparty/sqlite/sqlite3.c` and `sqlite3.h`,
copied from a pinned compiler worktree's `vendor/sqlite/` (the same
files the Zig backend links; V's own install script would download
them instead). Without them a program that uses a database fails at
the C stage naming the missing header.

```bash
# in the worktree, on Zig 0.17
bash tools/v_check.sh                    # the V side's drift alarm and suites (2026-10-20): the examples and the
                                         # dumps against fresh Zig controls, the route's refusals and -check, the
                                         # located nil unwrap; V=<path> or --v for another V; exit 0 only all green
bash tools/v_clang_lane.sh 052 prod      # the release shape (-prod -prealloc) over eleven engine roots, fresh emissions
bash tools/regen_selfhost.sh --apply     # since f970e71 (the Zebra session, from this branch's finding): one default-flag
                                         # emit of main.zbr, every module validated against the committed one and installed
                                         # with zebra_rt.zig; on this branch all fourteen show 0 changed lines, CodeGenV among them
~/.zvm/0.17.0/zig.exe build
zig-out/bin/zebra.exe --target v examples/v_poc.zbr      # writes examples/v_poc.v; a refused program: its refusals, exit 1, no file
C:/Projects/v-dist/v/v.exe run examples/v_poc.v
zig-out/bin/zebra.exe examples/v_poc.zbr                 # the same program on the Zig backend: the control
```
