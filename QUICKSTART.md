<!-- doc-status: live -->
# Zebra Language Quick Reference

This file is the **agent-facing quick reference** for the Zebra language (.zbr files).
It covers syntax, semantics, and idioms needed to read and write Zebra without
scanning the full compiler source. For the compiler's own implementation see `selfhost/`.

> **Reading order:** New to Zebra? Start with the **Getting Started** section
> below, then §1–§14 for everyday syntax.  §15–§23 are reference for specialised
> features.  §24–§25 cover contracts and reflection.  §26 is idioms; §27 is
> gotchas.  §28–§31 are memory/build/GUI/stdlib.  §32–§40 cover advanced and
> newer features (SIMD, Test, tuples, channels, type aliases, refinements,
> `using`, `with`, SQLite).  §41–§44 cover `namespace`, `extend`, `@derive`,
> and `DynLib` (dynamic library plugins).

---

## Getting Started

### What is Zebra?

Zebra is a statically-typed, compiled programming language in the Python / Cobra / Eiffel
family. The name is a portmanteau of **Zig** and **Cobra** — `.zbr` source files compile
to native executables via a Zig backend.

**Design goals:**

- **Safe by default.** Nil tracking, optional types, and Design-by-Contract (`require`,
  `ensure`, `invariant`) make precondition violations visible at compile time rather than
  as runtime crashes.
- **Readable.** Python-style indentation, no semicolons, no boilerplate class scaffolding,
  `print("hello")` without import.
- **Fast native output.** The Zig backend gives C-level performance and a simple,
  deterministic memory model (arena allocator by default).
- **Self-hosting.** The compiler is being progressively rewritten in Zebra itself
  (see `selfhost/`).

Zebra is not a scripting language — programs are compiled ahead of time. It is also not
a Zig wrapper; Zig is an implementation detail you can usually ignore unless you need to
call C libraries via `zig"..."` escape hatches (§23).

---

### Installation

**Requirements:** Zig **0.17.1** -- the version releases are built and tested with (a
release archive bundles it, so this matters only when building from source). The
recommended way to install Zig on Windows or Linux is
[zvm](https://github.com/tristanisham/zvm) (Zig Version Manager):

```bash
# Install zvm (follow instructions at https://github.com/tristanisham/zvm)
# Then install Zig 0.17.1:
zvm install 0.17.1
zvm use 0.17.1
```

**Clone and build:**

```bash
git clone https://github.com/torial/zebra-language.git
cd zebra-language
zig build
```

This produces `zig-out/bin/zebra` (or `zebra.exe` on Windows).

**Add to PATH** so you can invoke `zebra` from anywhere:

```bash
# Bash / Git Bash (Windows):
export PATH="$PWD/zig-out/bin:$PATH"

# Or add to your shell profile (~/.bashrc, ~/.zshrc, etc.) permanently.
```

**Verify:**

```bash
zebra --version        # prints the compiler version
zig build test         # runs the test suite (~150 tests)
```

> **Note:** The Zig compiler itself must also be on your PATH. If you used zvm, run
> `export PATH="$HOME/.zvm/bin:$PATH"` (or the Windows equivalent) before building.

---

### Hello, World

Save the following as `hello.zbr`:

```zebra
def main
    print("Hello, Zebra!")
```

Compile and run:

```bash
zebra hello.zbr
```

Output:

```
Hello, Zebra!
```

**What just happened?**

- `def main` declares a top-level function named `main`. No class required.
- `print` is a built-in statement (not a function call) — parentheses are optional.
- Indentation defines blocks — no braces or `begin`/`end`.
- A statement continues across lines inside `( )`, `[ ]` and `{ }`: a newline there does not
  end it, and the continuation lines' indentation is free. That is how a long call, a nested
  list or a dict literal is written over several lines. A statement-body lambda inside one
  indents its body one level past the line its `def(` is on (or, equally, one level past the
  statement), and a call or literal inside that body may itself continue over several lines.
  Outside brackets a newline ends the statement (a multi-line pipeline needs parentheses, §3).

**A slightly larger example** — reading command-line arguments:

```zebra
def main
    var args = sys.args()          # args.at(0) is the program; user args follow
    if args.len < 2
        print("Usage: hello <name>")
    else
        print("Hello, ${args.at(1)}!")
```

```bash
zebra hello.zbr World
# → Hello, World!
```

**Compiler subcommands:**

| Command | What it does |
|---------|-------------|
| `zebra file.zbr` | Compile and run (default backend) |
| `zebra repl` | Interactive REPL (`:help` for commands) |
| `zebra test file.zbr` | Run test suite (§33) |
| `zebra build` | Project build system (§29) |
| `zebra check file.zbr` | Dead-code analysis |
| `zebra debug file.zbr` | Launch with LLDB-DAP debugger |
| `zebra --emit-zig file.zbr` | Emit Zig source without running |
| `zebra --emit-exe=app file.zbr` | Build once and keep the executable (`app.exe` on Windows); do not run it |
| `zebra --turbo file.zbr` | Strip contract checks (§24) |
| `zebra --single-threaded file.zbr` | Commit to no threads → drops the allocator's mutex (faster). Spawning a thread (`ThreadPool`/`sys.go`) then becomes a compile error. |
| `zebra --gui-backend=libui_ng f.zbr` | GUI with native OS controls (§30) |

---

## 1. File structure

```zebra
# line comment — extends to end of line

print(xs.len())   # => 3        output claim: `# =>` after a one-argument print states the
                                # line it prints; checked only under `zebra test` and
                                # `zebra --claims f.zbr` (§24a). A `# =>` on any other line is
                                # refused at -c.

/# block comment — may span multiple lines #/

/#
   Block comments support nesting:
   /# inner comment #/
   still inside outer comment
#/

use ast exposing Decl, TypeRef        # import from module, expose names into scope
use codegen                            # import module (access via codegen.Name)

# top-level functions
def helper(x: int): str
    return x.toString()

# top-level class / struct / enum / union
class Foo
    ...

struct Bar
    ...
```

- `.zbr` files are modules. The module name is the file stem (`codegen.zbr` → module `codegen`).
- `use path/to/module` makes `module.Name` available.
- `use path/to/module exposing A, B` also binds `A` and `B` directly in scope.
- No explicit `main` — programs use either a `class Main` with `static def main`,
  or a top-level `def main()`.

---

## 1.5 Coming from Python — what looks valid but isn't

Zebra draws on Python, so Python habits mostly transfer. The cases below are where they
do **not**, split by how the mistake announces itself. Everything in this section was
verified against the compiler, not recalled.

### Loud — these are compile errors, so the compiler catches them for you

Every row is a front-end error: `zebra -c` and the editor report it, and the quoted message is
what the compiler prints (re-derived 2026-12-07, BUG-917). The `loud-table` gate keeps it that
way: each row has a probe in `tools/fixtures/loud_table/`, and the gate fails when a probe stops
being refused or the message quoted here stops being printed.

| Python | Zebra | what you get if you write the Python |
|---|---|---|
| `1 if c else 2` | **`if(c, 1, 2)`** — call form | `` error: there is no `a if c else b` in Zebra: the conditional expression is the call form `if(c, a, b)` `` |
| `len(s)` | `s.len` (a **field**, not a call) | `error: undefined name: 'len'` |
| `elif` | `else if` | `` error: there is no `elif` in Zebra: write `else if` `` |
| `range(3)` | `0..3` (stop is **exclusive**) | `error: undefined name: 'range'` |
| `None` / `True` / `False` | `nil` / `true` / `false` | `error: undefined name: 'None'` |
| `class Dog(Animal)` | `class Dog adds Barking` / `implements Animal` | `` error: `Dog(Animal)` declares a type parameter named `Animal`, which hides the type `Animal` ... Zebra has no class inheritance `` |
| `s[::-1]` | `s.reverse()` | no step syntax: `error: unexpected expression token: ':'` |
| `s[1:3]` | `s[1..3]` | `..` not `:`: `error: expected ']', got ':'` |
| `if x:` / `for x in xs:` | header, then indent — no colon | `error: a block header ends ... with no colon` |
| `def f() -> T` | `def f(): T` | `error: the return type is written with a colon` |
| `f"n={x}"` | `"n=${x}"` (every string interpolates) | `` error: no `f"..."` prefix: every Zebra string interpolates `` |
| `n == "3"` (int vs str) | convert one side | `error: cannot compare 'int' with 'str'` |
| `xs.length` | `xs.len` / `xs.count()` | `error: 'List' has no property 'length'` |
| `x: int = None` (an optional) | `var x: int? = nil` | `None` is `error: undefined name: 'None'`; with `nil`, `error: 'x' is declared int and cannot hold nil` |
| `obj.methd()` (a typo) | the method the class has | `error: 'Counter' has no method 'methd' (methods: bump/value)` |
| a `def f(): int` whose `if`/`else if` chain has no final `return` | end every path with `return` | `` error: this def is declared to return int but can reach the end of its body without a `return` `` |
| 6-space or tab indentation | 4 spaces per level | `error: indentation is 6 space(s); Zebra indents by multiples of 4` |
| `xs.map(x => x * 2)` / `lambda x: x * 2` | `xs.map(def(x) = x * 2)` | `` error: there is no `x => expr` arrow lambda in Zebra `` |

The ternary is the one worth memorising, because `1 if c else 2` *reads* like it should
work. Zebra's form is **`if(cond, then_value, else_value)`** — an expression, usable
anywhere a value is.

### SILENT — these compile and give a DIFFERENT ANSWER

These are the dangerous ones. No error, no warning, just a different number.

| expression | Zebra | Python | why |
|---|---|---|---|
| `-7 / 2` | **-3** | `-7 // 2` is **-4** | Zebra **truncates toward zero**; Python **floors** |
| `7 / 2` | **3** (int) — `7.0 / 2` or `7 / 2.0` is **3.5** | `3.5` | `/` on two ints is integer division; one float operand makes it float division |
| `-7 % 2` | **-1** | **1** | remainder takes the sign of the **dividend**; Python's takes the **divisor** |
| `s[0]` | a **byte** (`97`-ish) | `'a'`, a 1-char `str` | Zebra indexes **bytes**; see below |

**Division and modulo** follow C, Zig, Java and Go rather than Python. The pair is
self-consistent — `(a/b)*b + (a%b) == a` holds — but it disagrees with Python on every
negative operand. If you are porting arithmetic that relies on Python's floor behaviour,
that is the line to check. (Until 2026-07-31 Zebra's `%` floored while `/` truncated, so
the identity was false for negatives — BUG-236.)

**Indexing** looks identical for ASCII and diverges for everything else: `s[i]` yields a
**byte**, so on non-ASCII text it hands you half a character. Iterate `.chars()` when you
mean characters, and see "Bytes, codepoints, and graphemes" below. (`s[i]` is typed
`byte` as of BUG-225, and agrees with `charAt(i)`, which has returned `byte` since
BUG-223.)

---

## 2. Variables

```zebra
var x = 42                     # inferred type (int)
var name: str = "hello"        # explicit type annotation
var flag: bool                 # declaration without init (must assign before use)
var opt: int? = nil            # optional int, initially nil
```

- `var` is always mutable.  Local declarations use `var` only — there is no
  `let`, and `const` is not used for locals.
- The compiler emits `const` or `var` in Zig based on mutation analysis — you
  don't control this (for locals).
- Type annotations use `: Type` (colon) syntax, not `as Type`.  `as` is reserved
  for binding clauses (`if x as n`, `branch on V as r`, `if x is T as r`) — see §11, §13, §21.
- **Inference or error (§28a, 2026-09-30).** Where the meaning of an operation depends on
  a type the compiler could not infer -- `+` (join strings or add numbers?), `.len`, a
  List-shaped method such as `.add` -- it refuses rather than guessing:
  "f.zbr:6:11: error: cannot infer the type of x, an operand of + ... annotate it".
  Annotate the variable (`var x: int = ...`) and the error goes away. In practice this is
  rare -- the standard library, your classes and closures are all typed -- and the usual
  cause is a value from a `zig"..."` expression. `--allow-inference-guess` restores the
  old guess, with a warning, for ONE release while code is migrated. It applies to the
  Zig build only: `zebra diagnostics` (the editor) and `--target v` still report the
  error, because neither has a guess to fall back on. A lambda passed to a List's
  `.map` / `.filter` / `.reduce` takes its parameter types from the list (and `reduce`'s
  initial value), so `xs.reduce(0, def(acc, x) = acc + x)` needs no annotation; anywhere
  else, give the parameter a type (`def(x: int) = x + 3`).

### §2.1 Module-level `var` / `const`

A `.zbr` file may declare **module-scope** variables and constants at the top
level, alongside `def` / `class` / `struct` / `enum` / `use`:

```zebra
var counter = 0                # module-scope mutable state (Zig `pub var`)
const MAX = 100                # named constant (Zig `pub const`)
const LABEL = "config"

def bump()
    counter += 1               # any function in the file may read/mutate it

def main()
    bump()
    bump()
    print("${LABEL}: ${counter}/${MAX}")   # → config: 2/100
```

- A module-level binding is **one file-scope value**, shared by every function
  and method in the file — not a per-call copy. `bump()` mutating `counter` is
  observable from `main()`.
- Bare references resolve from any scope in the file (free functions and class
  methods alike); no `self.` / qualifier is needed.
- `var` emits a Zig `pub var`; `const` emits a `pub const`. Untyped literal
  inits are given a concrete type (`var n = 10` → `pub var n: i64 = 10`) so they
  are not left as `comptime_int`. The emitted Zig name carries a reserved
  `_zbr_mv_` prefix (so `var n` → `pub var _zbr_mv_n`); the prefix is internal —
  your source always uses the bare name.
- **Collision-safe:** because of that prefix, a module var may share its name
  with a function-local or parameter anywhere in the file. A local of the same
  name simply shadows the module var within that function (and keeps its own
  value); the module var is unaffected.
- **The reserved emit prefixes, in one place**, for anyone who ever reads the
  generated Zig: `_zbr_mv_` (module vars), `_zbr_fn_` (top-level `def`s) and
  `_zbr_ty_` (classes, structs, enums, unions). All three are internal, all three
  exist so a Zebra name can never collide with a Zig keyword or another
  file-scope symbol, and **none of them is a spelling to write by hand** — inside
  a `zig"…"` literal use `${TypeName}` (§23) and let the compiler supply it.
- Unlike locals, module-scope `const` is a real keyword here: use it for named
  constants, `var` for shared mutable state.
- **Initialisation order does not matter.** A module var with a constant initialiser
  (`var n = 0`) is set when the program loads. One whose initialiser is computed -- a
  container (`var seen: List(int) = []`), a call, a read of another module var or a
  `static var` -- is initialised once, on its **first use**, and in any case before
  `main` runs. So `var a: int = b.len + 1` may come before `var b: List(int) = [1, 2]`,
  and an initialiser may call a function that reads another computed variable. The same
  holds for a class's computed `static var` (§5) and across modules, import cycles
  included (§15). Initialisers that need each other's values cannot be ordered: the
  program stops at start-up with `error: module initialisation cycle: a -> b -> a` and
  exit code 1. Cost: reading a computed module var or static is a load and a compare
  (~0.7 ns in `--release`), and the optimiser cannot hoist such a read out of a loop.

---

## 3. Primitive types

| Zebra           | Zig                  | Notes                                |
|-----------------|----------------------|--------------------------------------|
| `int`           | `i64`                | default integer                      |
| `uint`          | `u64`                |                                      |
| `byte`          | `u8`                 | semantic alias for `uint8`           |
| `float`         | `f64`                | default float                        |
| `bool`          | `bool`               |                                      |
| `char`          | `u21`                | Unicode codepoint                    |
| `str`           | `[]const u8`         | immutable string slice               |
| `int8…128`      | `i8…i128`            | sized signed integers                |
| `uint8…128`     | `u8…u128`            | sized unsigned integers              |
| `float16…128`   | `f16…f128`           | sized floats                         |
| `StringBuilder` | `*std.ArrayList(u8)` | growable string buffer; a reference, like `List` |
| `void`          | `void`               |                                      |

`str` has exactly one spelling. (`String` was an alias until 2026-09-15; the compiler now refuses it and names `str`.)

Optionals: `T?` → `?T` in Zig.  `nil` → `null`.

Float suffix literals: `1.5_f32` is a `float32`, `2.5_f64` a `float` (`0.5f32` and `3.0f64`
without the `_`); integer suffixes are `300_i16`, `5_u8`, `7u` -- §3.1b2.

**Mixed numeric arithmetic takes the wider type** (`+ - * / %`, `& | ^` on integers, and comparisons):

| operands | result |
|---|---|
| `float` with `int` (or a float literal with an int) | `float` |
| `float32` with any int | `float32` -- the float's width wins (ints above 2^24 lose exactness) |
| `float32` with `float` | `float` |
| two ints of the same signedness | the wider (`int32` with `int` -> `int`) |
| signed with a narrower unsigned | a signed type wide enough for both (`byte` with `int8` -> `int16`, `uint32` with `int` -> `int`) |
| signed with `uint` / `uint64` / wider unsigned | **refused**: no signed type holds every value -- convert first (`u.toInt()`, which traps if it does not fit) |

An int literal adapts to the other side (`u + 1` on a `uint64` is fine), and so does
arithmetic made only of literals (`b + 3 * 4`). **It must fit there**: `k + 300` on a byte
is refused, for `+ - * / %`, `& | ^` and their compound forms (`k += 300`), and so is a
constant expression by its VALUE (`k + 100 * 3` is 300, refused; `k + (300 - 200)` is 100,
fine) and a literal with digit separators (`k + 1_000`). A comparison is not refused: `k < 300` compiles and is `true`. `int / int` is still integer division. The result
does not narrow on its own, so `b = b + n` with a byte `b` and an int `n` is refused, as
`b += n` is -- convert it (`(b + n).toByte()`, `.toInt16()`, ...). A compound assignment
stores the result back, so `f += n` (float with int) is fine and `n += f` is refused -- the
result would be a float. An int value initialising or assigned to a float widens the same
way: `var f: float = xs.count()`, `f = n`, and into a `float?` or `float32` (BUG-785).

**Integer overflow TRAPS, in every build** (BUG-667, decided 2026-10-30). `+ - *`, unary
`-`, the compound forms, `minimum / -1` and `minimum % -1` panic with `integer overflow`
when the true result does not fit the type -- in a `--release` build too, and on the V
backend, whose own operators wrap. A program never carries on with a wrapped or invented
value. (A byte counts: `b - 2` on a `byte` holding 1 traps. On the V backend the check
covers `int` so far; `--target v` reports how many integer operations it could not check.)

**Code that means to wrap or clamp says so with an operator** (Zig's, spelled as in Zig,
2026-11-02). `%` wraps around the type; `|` saturates at its bounds:

| wrapping | saturating | on a `byte` holding 250 |
|---|---|---|
| `a +% b` | `a +\| b` | `b +% 10` is `4`, `b +\| 10` is `255` |
| `a -% b` | `a -\| b` | on a byte holding 5: `z -% 10` is `251`, `z -\| 10` is `0` |
| `a *% b` | `a *\| b` | `b *% 2` is `244`, `b *\| 2` is `255` |
| `-%a` | -- | `0 -% a`: the minimum negates to itself |
| -- | `a <<\| n` | `3 <<\| 7` on a byte is `255`; a negative `n` shifts right, as for `<<` |

Each has a compound form (`+%=`, `-%=`, `*%=`, `+\|=`, `-\|=`, `*\|=`, `<<\|=`). There is no
saturating negation; write `0 -\| a`. They are **integers only**. Two operand types
**join exactly as they do for `+`**, and the result wraps or clamps at the joined type:
`byte +% int` is an `int`, `int16 *% byte` an `int16` (so `300 *% 200` there is `-5536`),
and `uint64` beside a signed int is refused as it is for `+`. The result does not narrow on
its own, so `b +%= n` with a byte `b` and an int `n` is refused like `b += n`. An int
literal adapts to the other operand when it fits there (`b +% 10`); `b +\| 300` on a byte is
refused. Two
constants are computed as an `int` (`9223372036854775807 +% 1` is the minimum). On SIMD
vectors the `+ - *` forms work lane-wise on integer lanes. On the V backend wrapping is
mapped for `int` and `byte` and saturating for `int`; anything else, and `<<\|`, is
refused by name.

### §3.1 Operator precedence (highest → lowest)

| Level | Operators | Notes |
|-------|-----------|-------|
| 1 — postfix | `x!`  `x?`  `.method()`  `[i]`  `?.` | Force-unwrap, optional-chain |
| 2 — unary | `not`  `-x`  `-%x`  `~x` | Logical not; negation (`-%` wraps); bitwise complement |
| 3 — multiplicative | `*`  `/`  `%`  `*%`  `*\|` | `*%` wraps, `*\|` saturates (§3) |
| 4 — additive | `+`  `-`  `+%`  `-%`  `+\|`  `-\|` | String concat is also `+` |
| 5 — shift | `<<`  `>>`  `<<\|` | `a << -b` **needs the space** — see below |
| 6 — bitwise and | `&` | |
| 7 — bitwise xor | `^` | |
| 8 — bitwise or | `\|` | |
| 9 — comparison | `<`  `<=`  `>`  `>=`  `is`  `in` | `is`: type check; `in`: containment |
| 10 — equality | `==`  `!=` | |
| 11 — logical and | `and` | Short-circuits |
| 12 — logical or | `or` | Short-circuits |
| 13 — nil/error fallback | `orelse`  `catch` | `orelse`: `T?`; `catch`: error union |
| 14 — pipeline | `->` | Left-to-right chaining |

Comparisons chain as in Python (BUG-886): `0 < x < 10` is `0 < x and x < 10`, and
`3 >= a > b <= c` mixes operators the same way. The operands run left to right, each at
most once, and evaluation stops at the first comparison that is false: in
`1 < bump() < bump()` the first `bump()` returns 1, `1 < 1` is false, and the second
`bump()` never runs.

### §3.1b Hex literals

```zebra
def main()
    print(0xFF)                              # 255
    print(0xDEADBEEF & 0xFF)                 # 239

    var golden: uint = 0x9E3779B97F4A7C15    # above i64 max -- annotate
    print(golden)                            # 11400714819323198485
```

### §3.1b2 Literal suffixes

A suffix gives a literal its type, and the type is real: `var b = 5_u8` is a byte, so
`b +% 255_u8` wraps at 255 and `b` can be passed where a byte is expected.

| literal | type | note |
|---|---|---|
| `300_i16`, `300i16` | `int16` | decimal: `_i` / `_u` with 8, 16, 32, 64 or 128 bits; the `_` is optional |
| `7u`, `7_u`, `7_i` | `uint`, `uint`, `int` | no width: the 64-bit type |
| `1_000_u32` | `uint32` | separators before a suffix are fine |
| `0xFF_u8`, `0xFF_u` | `byte`, `uint` | hex: `_u` as for decimal |
| `0xFF_32` | `int32` | hex: a bare size is the SIGNED type |
| `300_16` | `int`, value 30016 | decimal: a bare `_16` is a digit separator, not a size |
| `1.5_f32`, `0.5f32`, `2.5_f64` | `float32`, `float32`, `float` | floats |

The literal must fit its type -- `300_u8`, `128_i8` and `-5_u8` are refused at the literal,
naming the range; `-128_i8` is int8's minimum and is fine (the sign belongs to the literal).
A width with no Zebra type (`5_i7`, `5_uint8`, `1.5_f16`) is refused by name. A suffixed
literal does NOT adapt to the other operand the way a plain one does (`b + 3` is a byte for a
byte `b`): it joins like a variable of its type, so `b + 5_i8` is an `int16`, as `byte`
with `int8` always is.

### §3.1b′ Float literals

`3.14`, `1.0`, and scientific notation — `1e3`, `2.5e-3`, `6.02e+23` — are floats
(BUG-420). `7 / 2` is `3`; make either operand a float (`7.0 / 2`) for `3.5`.

**A whole float prints with `.0`** (2026-09-27): `print(6.0)`, `"${x}"`, `x.toString()`,
a float in a list or struct, and `@derive(Debug)` all show `6.0`, so a float never prints
like an int -- `print(1 + 2.0)` is `3.0`. Other values print in the shortest form that reads
back as the same number (`2.5`, `0.1`, `1.0 / 3.0` is `0.3333333333333333`); `nan` and `inf`
print as they are. An explicit format spec wins: `"${x:.2}"` is `6.00`. A spec with a width,
alignment, sign or `0` flag and no precision or type letter pads that same text: `${x:>6}` is
`   6.0`, `${x:06}` is `0006.0`, `${x:+}` is `+6.0` (BUG-760).

### §3.1c Compound assignment

All twelve, on any type the underlying operator accepts:

| | |
|---|---|
| arithmetic | `+=`  `-=`  `*=`  `/=`  `//=`  `%=`  `**=` |
| bitwise | `&=`  `\|=`  `^=`  `<<=`  `>>=` |

`+=` on a `str` (a local or a field, `this.log += line`) is concatenation — `s += "x"` is
`s = s + "x"` (BUG-412).

```zebra
def main()
    var h: uint = 0xCBF29CE484222325
    h ^= 0xFF
    h <<= 5
    h >>= 2
    print(h)
```

`/=` follows the operand type the same way `/` does — integers truncate toward zero,
floats do not (`7.0 /= 2.0` is `3.5`). `>>=` follows the operand type exactly as `>>`
does: arithmetic on `int`, logical on `uint`.

> **`x op= y` evaluates `x` twice for `/=`, `%=`, `//=`, `**=`, `<<=` and `>>=`, and for
> EVERY compound operator when `x` is a List or str index** (BUG-320: `xs[i] += 1` is
> `xs[i] = xs[i] + 1`), because those lower to `x = x op y`. It matters only when the target
> itself has side effects — `a[next()] += 1` calls `next()` twice (measured 2026-11-28).
> Hoist the index first if that bites. A user type's `a[i] op= v` (its index cues) evaluates
> the index once.

### §3.2 Bitwise operators

`&` `|` `^` `~` `<<` `>>` operate on any integer type. **The result keeps the operand's type**, which
is the rule worth remembering — it is why Zebra needs no separate unsigned-shift operator.

When `&` `|` `^` combine two DIFFERENT integer types, they join exactly as `+` does (the
*Mixed numeric arithmetic* table in §3): the
wider type wins, a narrow unsigned beside a signed type goes to a signed type that holds both
(`byte & int8` is an `int16`), and a `uint` beside an `int` is refused. So `b & n` with a byte
and an int is an int, and does not narrow back into a byte on its own (`(b & n).toByte()`). A
literal adapts to the other operand, so `b & 0x0F` stays a byte. A shift's result is always its
LEFT operand's type.

```zebra
def main()
    var flags: int = 12
    print(flags & 1)          # 0
    print(flags | 3)          # 15
    print(flags ^ 5)          # 9
    print(~flags)             # -13  (signed operand -> signed result)

    var bits: uint = 12
    print(~bits)              # 18446744073709551603  (same 64 bits, read unsigned)
```

**Precedence follows Python, not C.** `x & 1 == 0` means `(x & 1) == 0`. In C it would mean
`x & (1 == 0)` — a mistake Ritchie acknowledged but could not fix once `&&` existed. Zebra
binds `&` `^` `|` tighter than comparison so the obvious reading is the right one. Among
themselves the order is the conventional one: `&` tighter than `^` tighter than `|`, so
`1 | 2 ^ 3 & 6` is `1 | (2 ^ (3 & 6))`.

### Shifts

`<<` and `>>` bind tighter than `&` and looser than `+`, so `1 << 2 + 1` is `1 << 3`.

**`>>` follows the operand's type**, which is why Zebra has no separate `>>>`:

```zebra
def main()
    var neg: int = -8                     # 0xFFFF_FFFF_FFFF_FFF8
    print(neg >> 1)                       # -4  — ARITHMETIC: sign bit extends

    var pos: uint = 18446744073709551608  # the SAME 64 bits, read unsigned
    print(pos >> 1)                       # 9223372036854775804  — LOGICAL: zeros in
```

Java needs `>>>` because it has no unsigned type. Zebra has `uint`, so the type carries
the distinction. Keep hash and mask work in `uint` and shifts do the right thing; an
accumulator that drifts into `int` gets an arithmetic shift and a silently wrong result,
which is the one way to get this wrong quietly.

**Shifts are total.** Any shift amount is defined — no undefined behaviour, no panic:

| expression | result |
|---|---|
| `x << n` where `n` ≥ 64 | `0` |
| `x >> n` where `n` ≥ 64 | `0` for `uint`; `-1` or `0` for `int` (saturates to the sign bit) |
| `x << -n` | shifts the other way |

C leaves out-of-range shifts undefined; Zebra does not.

> **`a << -b` needs the space.** `<<-` is the arena deep-copy-out operator and wins the
> longest match, so `a<<-b` lexes as `a` `<<-` `b`. Write `a << -b`.

A non-integer operand is refused by name:

```
error: bitwise '&' requires integer operands, got 'float'
```

`orelse` and `catch` have the same precedence (level 9); they associate left-to-right.
`->`  (pipeline) is the lowest non-assignment operator, so `a + b -> f` means `f(a + b)`.
Its right side is a call — `x -> f(y)` is `f(x, y)` —, a function or method named bare —
`x -> f` is `f(x)`, `x -> c.scale` is `c.scale(x)` (BUG-600) — or a leading-dot method
call — `x -> .lower()` is `x.lower()`, chains included: `text -> .lower() -> .split(" ") -> .at(0)`
(BUG-417). Anything else is refused at its position. A multi-line pipeline needs parentheses.

---

## 4. Functions (top-level `def`)

```zebra
def add(a: int, b: int): int
    return a + b

def greet(name: str)             # void return — no annotation
    print("Hello, ${name}")

def divide(a: int, b: int): int throws
    if b == 0
        raise "division by zero"
    return a / b
```

- `throws` makes the function return `anyerror!T` in Zig.
- `raise "msg"` creates an error with `_error_ctx.message = "msg"`.
- Calls always need parentheses: `add(1, 2)`.  A bare `add` is a function reference.
- Top-level `def main()` is allowed in addition to `class Main` + `static def main`.

### Named and default arguments

```zebra
def open(path: str, mode: str = "r", buffered: bool = true)
    ...

# Call sites:
open("data.txt")                        # mode and buffered take defaults
open("data.txt", mode: "w")             # named arg; buffered defaults
open("data.txt", buffered: false)       # skip mode (uses default)
open(path: "data.txt", mode: "w")       # all named
```

**Rules:**

- Defaults appear after the type annotation: `name: T = expr`.
- Any parameter with a default can be skipped at the call site, regardless of position.
  Non-contiguous skipping is allowed — `open("f.txt", buffered: false)` skips `mode`.
- At a call site, all positional arguments must come before the first named argument:
  `open("data.txt", mode: "w")` is fine; `open(mode: "w", "data.txt")` is a parse error.
- Named args after the last positional may appear in **any order**:
  `open("f.txt", buffered: false, mode: "w")` is the same as `open("f.txt", mode: "w", buffered: false)`.
- Arguments are **evaluated in the parameters' order**, not the order they are written:
  with `def span(lo: int, hi: int)`, `span(hi: tick(), lo: tick())` gives `lo` the first
  `tick()`. The same holds for a method, an extension method and on `--target v`.
- A default is evaluated **each time a call leaves the argument out** (not once at definition
  time), so runtime values work as defaults:
  ```zebra
  def show(msg: str, width: int = Terminal.width())
      ...
  ```
- A default is part of the def's signature, and its names mean what they mean **where the def is
  declared**, never in the caller (Sean's ruling, BUG-867): `def byScale(w: int = scale)` reads the
  module's `scale` even when the caller has a local `scale`. A name declared nowhere there is
  refused at the default. A default may not name a LATER parameter or its own -- that is refused
  by name, never resolved to an outer name in its place. Naming an EARLIER parameter
  (`def f(a: int, b: int = a)`) is ruled legal but **not yet supported**: it is refused, saying so,
  on both routes. Defaults that need each other (`def a(x: int = b())` beside `def b(y: int = a())`)
  are refused. *Known gap (BUG-867):* on the Zig route a method's, `cue init`'s or namespace def's
  default that reads a name is still emitted at the call, so a caller's same-named local can stand
  in for it; top-level defs are fixed.
- Type annotation on the default is required — `name = "r"` without `: str` is a
  parser error.
- Methods on classes use the same syntax; `cue init` constructors also support
  named/default args.
- A name must be one of the callee's PARAMETERS -- for a class that is its `cue init`'s
  parameter names, not its field names -- and every parameter without a default must be
  given, by name or by position. Both are compile errors since BUG-540 (2026-10-07); they
  used to drop the argument / pass a silent zero.
- **Struct construction** uses named arg syntax too: `Point(x: 1, y: 2)` — see §6.

---

## 5. Classes (reference types)

Classes are heap-allocated.  Variables hold a pointer (`*ClassName` in Zig).
Assigning a class variable copies the pointer, not the object.

A field (class or struct) carries its type: `var hits: int = 0`, not `var hits = 0` --
the untyped form is a compile error naming the type to write (BUG-528). A `static var`
may infer its type from its initializer.

```zebra
class Counter
    var count: int

    cue init()                        # constructor
        count = 0

    def increment
        count += 1

    def value(): int                  # instance method
        return count

    def name(): str                   # a "getter" is an ordinary method; there is no
        return "Counter"              # property syntax (`def name: str` is refused, §18)

    static
        def create(): Counter         # static method — group form
            return Counter()
```

- `cue init(params...)` is the constructor.  No return type.
- `static def` declares a type-associated method (no `this`).  The `static`
  group form (a `static` line, indented members below) is preferred for >1 static.
- Field access inside methods uses the **leading-dot shorthand**: `.count`
  reads/writes the field, even when a local variable shadows the name.  Bare
  `count` is also legal but only when no local shadows it — `.count` is the
  shadow-resilient default.  External: `obj.count`.  See §26 for the idiom
  table.
- Constructor call: `Counter()` or `Counter(arg1, arg2)`.

### Cues — methods the compiler calls for you

`cue` marks a method that the **compiler** calls, not (only) your code — Python's
dunder methods, without the underscores. `init` is one; the full set is closed:

| cue | shape | the compiler calls it for |
|-----|-------|---------------------------|
| `cue init(...)` | no return type | `T(...)` construction |
| `cue toString(): str` | no params | `print(x)`, `"${x}"`, `x.toString()` |
| `cue equals(other: T): bool` | one param | `x == y`, `x != y` |
| `cue hash(): int` | no params; needs `equals` | `HashMap(T, V)` / `Set(T)` keys |
| `cue compare(other: T): int` | negative / zero / positive; needs `equals` | `<` `<=` `>` `>=`, `list.sort()` |
| `cue iter(): I` | `I` declares `cue next` | `for x in obj` |
| `cue next(): E?` | `nil` when exhausted | `for x in obj` (on `obj` itself or its `iter()`) |
| `cue begin()` / `cue end()` | no params, no return | `using obj` -- on entry and on exit (§38) |

`T` in `equals` / `compare` is the declaring type -- `==` and `<` call them with one
(BUG-550). `compare` needs `equals` on the same type, as `hash` does: otherwise `a <= b`
and `a >= b` could both hold while `a == b` is false.

```zebra
class Money
    var cents: int
    cue init(cents: int)
        .cents = cents
    cue toString(): str
        return "${.cents / 100}.${.cents % 100}"
    cue equals(other: Money): bool
        return .cents == other.cents
    cue hash(): int
        return .cents
    cue compare(other: Money): int
        return .cents - other.cents

class Countdown
    var n: int
    cue init(n: int)
        .n = n
    cue next(): int?          # a type with `cue next` is its own iterator
        if .n <= 0: return nil
        .n = .n - 1
        return .n + 1

def main()
    var a = Money(150)
    print(a)                  # 1.50           (toString)
    print(a == Money(150))    # true           (equals — value, not identity)
    var tally: HashMap(Money, int) = HashMap()
    tally.put(a, 1)           # hashed by `hash`, confirmed by `equals`
    print(a < Money(999))     # true           (compare)
    for i in Countdown(3)     # 3 2 1          (next)
        print(i)
```

- `def toString` (or `def equals`, `hash`, `compare`) is refused with a message naming
  the `cue` spelling — those four are found by name, so one spelling keeps them honest.
  `def next` / `def iter` stay ordinary methods (a DAP client's `next()` is a debugger
  command, not an iterator); only `cue next` makes a type iterable. `cue somethingElse`
  is refused too — anything not in the table is a `def`.
- Shapes are checked at the declaration (`cue compare` returning `bool` is an error
  there, not inside the emitted Zig). `cue hash` without `cue equals` is refused: a
  key is found by hash and *confirmed* by equals.
- A `cue hash` over a `str` (or `int`, `char`, `bool`) field calls the field's own
  `.hash()`, which is `Hash.fnv64` (§ `Hash`): `cue hash(): int` / `return .name.hash()`.
  A user type's `x.hash()` calls its `cue hash` directly, the same spelling.
- Structs get the same cues, by value. `@derive(Debug, Eq, Hash)` (§43) writes
  `toString` / `equals` / `hash` for you — a hand-written cue wins over the derived one.
  A derived `equals` compares each field as `==` would (a nested struct or union, a `str?`,
  a container, a type with its own cue -- BUG-787).
- **A `cue toString` may change only its own atomic fields** (Sean, 2026-11-30; BUG-849):
  an int, float, bool, byte or char, a `str`, an enum, an optional of one. A count of how
  often it was shown, or a cached text, is fine. Changing a container (`.log.add(x)`), a
  class (`.parent.visit()`) or a struct (`.box.n = 1`), directly or through a method it
  calls, is refused at the toString, naming what it changes.
- **A struct whose toString changes it is not shown by value.** `print(t)`, `"${t}"`,
  a `List(T)` printed or `.join()`ed, a struct holding one: each hands the formatter a
  COPY, which the change could not reach, so each is refused. Call it on a `var`:
  `var s = t.toString()`. A class has no copy, so `print(c)` works and the count sticks.
  ```zebra
  struct Tally
      var n: int
      cue init(n: int)
          .n = n
      cue toString(): str
          .n += 1                   # legal: an int field of its own
          return "t" + .n.toString()

  def main()
      var t = Tally(0)
      print(t.toString())           # t1  -- and t.n is now 1
      # print(t)                    # refused: print shows a copy
  ```
- `==` with an OPTIONAL operand, on either side or both (`ko == k`, `k == ko`, `ko == ko2`):
  both nil are equal, one nil is not, otherwise the two values compare as above -- through
  the cue when the type has one, by identity for a class without (BUG-789).
- `==` on INTERFACE values compares what they hold: the same concrete class, then that
  class's rule (its `cue equals`, identity without one); different concrete classes are
  unequal. An interface value against a class value works the same way, so widening a
  value's type to an interface never changes the answer. `contains` / `in` on a
  `List(Namer)` use the same rule (BUG-788).
- There is **no `cue deinit`** in 1.0 (decided 2026-10-10, `docs/design/stability_policy.md`
  §6): every cue has a syntactic call site, and end-of-scope teardown would need a lifetime
  rule the memory model does not give. A resource with a release step uses `using` (§38).

### Operator and index cues — `a + b`, `a[i, j]` on your own types

A class or struct gives the arithmetic operators and `[...]` a meaning by declaring the
matching cue (2026-11-28, for NumPy / pandas / PyTorch-shaped APIs). These are the only
members that may be **overloaded**: one per list of parameter types, and the operator picks
the overload by the types of its operands.

| cue | shape | the compiler calls it for |
|-----|-------|---------------------------|
| `cue plus(o: X): R` / `minus` / `times` / `div` / `rem` | one param, returns a value | `a + o`, `a - o`, `a * o`, `a / o`, `a % o` with `a` on the left |
| `cue rplus(o: X): R` / `rminus` / `rtimes` / `rdiv` / `rrem` | one param, returns a value | `o + a` ... when the LEFT operand has no matching cue |
| `cue negate(): R` | no params | `-a` |
| `cue plusAssign(o: X)` / `minusAssign` / `timesAssign` / `divAssign` / `remAssign` | one param, returns nothing | `a += o` ... (changes `a`) |
| `cue at(i: I, ...): R` | one param per index | `a[i]`, `a[i, j]` |
| `cue set(i: I, ..., v: V)` | the indices, then the value; returns nothing | `a[i] = v`, `a[i, j] = v` |

```zebra
class Vec
    var x: float
    var y: float
    cue init(x: float, y: float)
        .x = x
        .y = y
    cue plus(o: Vec): Vec
        return Vec(.x + o.x, .y + o.y)
    cue plus(k: float): Vec                # an overload: told apart by the parameter type
        return Vec(.x + k, .y + k)
    cue rtimes(k: float): Vec              # `2.0 * v`: the float has no `times(Vec)`
        return Vec(.x * k, .y * k)
    cue negate(): Vec
        return Vec(0.0 - .x, 0.0 - .y)
    cue plusAssign(o: Vec)
        .x = .x + o.x
        .y = .y + o.y

class Grid
    var w: int
    var cells: List(float)
    cue init(w: int, h: int)
        .w = w
        .cells = List(float)()
        for i in 0..(w * h)
            .cells.add(0.0)
    cue at(r: int, c: int): float
        return .cells.at(r * .w + c)
    cue set(r: int, c: int, v: float)
        .cells.set(r * .w + c, v)

def main()
    var u = Vec(1.0, 2.0)
    var w = u + Vec(3.0, 5.0)              # plus(Vec)
    w = w + 0.5                            # plus(float)
    w = 2.0 * -w                           # negate, then rtimes
    w += u                                 # plusAssign -- never `w = w + u`
    var g = Grid(3, 2)
    g[1, 2] = 7.5                          # set(1, 2, 7.5)
    g[1, 2] += 1.0                         # at, then +, then set; the indices evaluated once
    print(g[1, 2])                         # 8.5
```

- **Resolution**: `a + b` tries `a`'s `plus` taking `b`'s type, then `b`'s `rplus` taking
  `a`'s type. An exact parameter type beats an int (literal or variable) widened to a
  float; two overloads that fit equally well are refused as ambiguous, never picked. The
  index's type chooses an `at` overload too: `df[["a", "b"]]` can call
  `at(cols: List(str)): Frame` beside `at(col: str): Series`.
- `a op= b` calls the **Assign** cue and nothing else: a type with `cue div` and no
  `cue divAssign` refuses `a /= b`, naming `divAssign` -- it is never silently `a = a / b`.
- `a[i] op= v` reads the element with `at`, applies `op=` to it (the element type's own
  Assign cue when it is a user type, the number's operator otherwise), and stores it back
  with `set` -- the base and each index evaluated **once**. (A List evaluates the index
  twice in `xs[next()] += 1`, §3.1c; a user type does not.)
- A **struct** receiver of `set` or an Assign cue must be a variable or field: a struct
  temporary would be changed and thrown away, so `make()[0] = v` is refused.
- `a.plus(b)` and `a.at(i)` by name resolve exactly like the operators.
- `+` with a `str` on either side is always concatenation: `str` cannot be a parameter of
  `plus` / `rplus`, and `"x" + v` asks for `v.toString()` or interpolation.
- Refused at the declaration: `throws`, a defaulted parameter (it would make two overloads
  match one call), a wrong shape (`negate` with a parameter, an Assign cue or `set` that
  returns a value, an operator cue that returns nothing), `static`, `cue plus` beside a
  `def plus`, and -- in the first cut -- an operator cue on a generic type, in an
  interface, an `extend` block or a mixin.
- Comparison is unchanged: `compare` / `equals`. `//` and `**` are not Zebra operators, so
  there is no `floorDiv` / `pow` cue (`Math.pow`); `~` and the bitwise operators have no cue.
- Names starting with `zbrop_` are reserved: the cues are emitted under them.

### Generators — `yield` writes the iterator for you

A top-level `def` whose return type is `Iter(T)` is a **generator**: its body runs
lazily, one `yield` at a time, and the compiler turns it into a class with `cue next`.
So `for x in f()` and `f().next()` work exactly as they do for a hand-written iterator,
and nothing is materialised.

```zebra
def evens(limit: int): Iter(int)
    var i = 0
    while i < limit
        yield i
        i = i + 2

def longWords(words: List(str), n: int): Iter(str)
    for w in words
        if w.len > n
            yield w

def main()
    for x in evens(7)            # 0 2 4 6
        print(x)
    var it = evens(4)
    print(it.next()!)            # 0
    print(it.next()!)            # 2
    for sq in evens(100)         # a generator can consume a generator, and stop early
        if sq > 6: break
        print(sq * sq)
```

- `yield v` produces a value; a bare `return` finishes early (a generator cannot
  `return` a value). The last statement finishing is the end too.
- Locals live across yields: `i` above is a field of the generated class, so an
  unbounded producer (`while true: yield n`) is fine as long as the consumer stops.
- `Iter(T)` is only a **return type** — bind the call (`var it = evens(4)`) and the
  type is inferred; it cannot annotate a variable or a parameter.
- The lowering splits `if` / `while` / `for` around a yield. A `for` that yields
  iterates a List, a range (`a.to(b)`, `a : b`), or anything with `cue next`/`cue iter`
  (another generator included), with one loop variable and no `if` filter.
  `s.split(sep)` and `s.lines()` count as Lists here (they are collected first). A yield
  under `branch`, `try`, `with`, `using` or `allocate`, or under `if x as y`, is refused
  by name — restructure with an `if` chain, or bind the value first. Statements with no
  yield inside them are unaffected.
- Generators are top-level `def`s for now; a method cannot yield.

### Static members (`static def` / `static var`)

`static def` and `static var` declare members that belong to the **type**, not to
any particular instance.  They are accessed via `ClassName.member`, never via an object.

```zebra
class Registry
    static var count: int         # class-level variable; shared across all instances
    static var instances: List(Registry)

    cue init()
        Registry.count += 1       # access static vars with ClassName.
        Registry.instances.append(this)

    static
        def total(): int          # group form: multiple statics under one `static` block
            return Registry.count

        def reset()
            Registry.count = 0
            Registry.instances = List(Registry)()

    def id(): int
        return Registry.count     # instance method can read static var

# Usage:
var r1 = Registry()
var r2 = Registry()
print(Registry.total())            # → 2
```

**Two forms of static declaration:**

```zebra
class Foo
    # Inline form — one member at a time:
    static def hello()
        print("hello from Foo")

    static var greeting: str = "hi"

    # Group form — preferred when there are multiple statics:
    static
        def bye()
            print("bye")
        var farewell: str = "goodbye"
```

**Key points:**

- `static var` is initialized **once**: a constant initialiser when the program loads, a
  computed one (a container, a call, a read of another static or module var) on its
  first use and in any case before `main` -- the module-var rule of §2.1. There is no
  per-instance copy.
- `static def` has no `this` / no leading-dot access — it cannot read or write instance
  fields.  If you need `this`, the method is not static.
- Static and instance members share the same namespace; you cannot have a static `def foo`
  and an instance `def foo` in the same class.
- `static` members are accessed cross-module as `Module.ClassName.member` (note the two
  dots of qualification).

### Method modifiers (`@once`, `@profile`, `@tag`, `@deprecated`)

Prefix a `def` declaration with an `@modifier` to alter its behaviour:

```zebra
class Config
    @once
    def load(): str        # body runs at most once; result is cached on the instance
        return File.read("config.json")

    @profile
    def heavyWork()        # body is wrapped with Profile.start/end automatically
        # ...

    @tag("unit", "fast")
    static def test_defaults()   # tagged for selective test runs
        assert .load() == "{}"
```

- **`@once`** — the first call executes the body and stores the result in a hidden
  field (`_once_cache_<name>` + `_once_done_<name>`).  Subsequent calls return the
  cached value without re-running the body.  Works for any non-void return type.
  If the method returns `void`, the body is suppressed after the first call.
- **`@profile`** — wraps the body with `Profile.start("ClassName.method")`
  and `defer Profile.end(...)`.  Requires the `Profile` module (stdlib).
- **`@tag("label", ...)`** — attaches one or more string tags to a test method for
  use with `zebra test --tag <label>`.  See §33 for full details.
- **`@deprecated("use X instead")`** (2026-09-24) — on a `def`, a method or a
  `static def` (the directive may precede `static`): every call site gets a WARNING,
  `file:line:col: warning: 'Counter.inc' is deprecated: use X instead`, in the module
  and across `use`. The message is optional. A warning never fails a build on its own;
  `zebra --warnings-as-errors` makes any warning a failed compile. Warnings reach
  `zebra diagnostics` and the LSP with severity `warning`. This is the mechanism the
  1.0 stability policy's "announce, then remove" schedule runs on
  (docs/design/stability_policy.md §4).

> **Note (0.13 sweep):** `def name: T` (no parens at decl) is being removed
> from the grammar — see BUG-112.  Always use `def name(): T`.  Callers
> always write parens (`obj.name()`) regardless.

---

## 6. Structs (value types)

Structs are copied on assignment.  Methods take `self: *StructType` in Zig, or
`*const StructType` when the method cannot change the struct.

```zebra
struct Point
    var x: int
    var y: int

    cue init(x: int = 0, y: int = 0)  # default params allowed on cue init
        .x = x                        # leading-dot shorthand: param `x` shadows field `x`
        .y = y

    def distSq(): int
        return .x * .x + .y * .y

    def withX(nx: int): Point         # returns a modified copy
        var p = this except
            x = nx
        return p

# Call sites — named args and defaults work on constructors too:
var p1 = Point()                  # x=0, y=0 (all defaults)
var p2 = Point(y: 5)              # x=0 (default), y=5 (named)
var p3 = Point(3, 4)              # positional — x=3, y=4
```

- **A struct with no `cue init` is built from its fields** — positionally in declaration
  order, or by name. A field may be left out only if construction supplies it: it has a
  default (`var name: str = "r"`), or it is a container (`List`, `HashMap`, `Set`,
  `StringBuilder`), which starts empty. Leaving out any other field is refused — `no value
  for field 'k' of struct 'R', which has no default` — and so is a name that is not a field.
  The same holds when the struct comes from a module you `use`; its defaults are computed in
  the module that declares them.

- `.field` is the canonical receiver-field access (works regardless of local
  shadowing).  Bare `field` is legal when no local shadows it but is more
  fragile to future edits.  `this.field` is non-canonical — see §26.
- `this` itself (no dot) is the whole struct value, used in
  `this except field = value, ...` — the immutable-update idiom.
- Method-chaining on struct temporaries works in `var`-init, `return`, and
  assignment positions (the compiler auto-materialises the temporary).
  Expression-position chains (call args, compound expressions) still need a
  manual temp — see §27.
- **A struct may implement an interface** (`struct Rect implements Shape`); converting it
  copies the value into a box the interface holds -- §16.
- **A struct parameter is a constant, and so is a `for ... in` variable** (a copy of the
  element). Assigning a field of one (`p.w = 9`, also through a struct-valued field), or
  calling a method that may change its struct (`p.grow()`), is refused at `-c` with the fix:
  copy it to a local first (`var p2 = p`), or, in a loop, change the element through its index
  (`xs[i].w = 9`, next item) or the list with `.set(i, ...)`.
  A method that changes nothing -- it reads fields, builds a new value (`cue plus` returning
  `Vec(...)`), calls a method on a number or string field, or raises -- can be called on
  either. "May change" is judged from the method's body: it assigns a field, calls a
  sibling method that does, or calls a method on a struct-valued field (BUG-844, BUG-845).
- **A struct element of a list or map is a PLACE** (BUG-889, BUG-890). `vs[1].x = 7`,
  `vs[0].bump(10)`, `m["k"].x += 1` and `pairs[1].0 = 30` change the element in the container,
  through any `.field` or tuple `.N` steps. Read as a value -- `var p = vs[1]`, an argument, a
  `for ... in` element -- it is a copy, as above. The order is fixed: the container and the
  index (or key) run first, then the arguments or the assigned value, and only then is the
  element reached, so an argument that adds to the list writes into the list as it then is.
  A compound (`vs[0].x += f()`) reads the field before `f()` runs. An absent map key panics
  `fetch: no such key: k`. Not covered: a method whose own body grows the container it was
  called through (BUG-910). Its receiver is left in the storage the container moved away
  from, so what it reads and writes after the growth is wrong. On the V route the program
  stops after such a call with "the list was grown or shrunk while a method ran on its
  element" (or "the map's entry moved or was removed while a method ran on it"); on the Zig
  route the check is not built yet and there is no error. Don't grow, empty or remove from a
  container inside a method running on one of its elements.
- **Empty / marker types are legal.** A body-less `struct` or `class` is a valid
  instantiable marker type (type tags, phantom types):
  ```zebra
  struct Marker            # no body — a marker struct
  class Tag                # a marker class

  var m: Marker = Marker()
  ```
  Note: this is a self-hosted-compiler feature; the legacy Zig bootstrap does not
  accept empty bodies. `interface`/`mixin`/`extend`/`enum` still require a body.

---

## 7. `struct except` — context forking

```zebra
struct Config
    var indent:  int
    var owner:   str
    var verbose: bool

    def indented(): Config
        var c = this except
            indent = indent + 1
        return c

    def withOwner(name: str): Config
        var c = this except
            owner = name
        return c
```

`this except` produces a new value with the listed fields overridden; all other
fields are copied.

`except` is for **structs** only. On a class it is refused at `-c` (GH-145): a class is
a reference with no value copy, so there is no "new value" to make. Construct a new
instance (`P(n: 5)`), or declare the type as a `struct`.

Two forms — the indented block above, or an inline comma list on one line:

```zebra
var c = this except indent = indent + 1, verbose = true
```

Works as a var-init (`var c = base except …`) or a reassignment
(`c = base except …`).

---

## 8. Enums

```zebra
enum Color
    red
    green
    blue

enum Status(int)              # backed by int
    ok = 0
    err = 1
```

Usage: `Color.red`, `Status.ok`.

**Order:** enum values compare by their **declaration order** -- `Color.red < Color.blue`,
and a bare `.sort()` on a `List(Color)` sorts red, green, blue. That holds for a backed enum
too: its declared position decides, not its value.

**`@unordered`** on the line before `enum` says the values have no order (suits, colours,
states): `<`, `<=`, `>` and `>=` on them, and a bare `.sort()` on a `List` of them, are
refused. `==` and `!=` work as before, and `.sort(def(a, b) = ...)` sorts by whatever the
comparator says. On anything other than an `enum` the directive is refused.

```zebra
@unordered
enum Suit
    hearts
    spades
```

**Type inference:** The type checker recognises enum names as types, so
`Color.red` infers as `Color` and exhaustiveness checking works without an
explicit type annotation.  Cross-module enums (imported via `use`) are
tracked the same way.

---

## 9. Unions (tagged unions)

```zebra
union Expr
    int_:  int
    str_:  str
    void_                     # payload-less variant
    node_: ^Node              # heap-indirection payload (^T only valid for structs/primitives/unions)

# Construction:
var e = Expr.int_(42)
var v = Expr.void_()

# Pattern matching:
branch e
    on Expr.int_ as n
        print("int: ${n}")
    on Expr.str_ as s
        print("str: ${s}")
    on Expr.void_
        print("void")
    else
        pass
```

- `^T` payload: the pointer is transparent — the branch-binding variable has
  type `T`, not `*T`.
- `^T` is valid only for struct / primitive / union payloads.  Using
  `^ClassName` where `ClassName` is a class is a **compile error** (BUG-078):
  classes are already reference types; `^ClassName` would double-box to `**T`.
  Use `item: ClassName` directly.
- `else` with `pass` is required for non-exhaustive branches.

```zebra
# Single-variant check with payload binding:
var e = Expr.int_(42)
if e is Expr.int_ as n
    print("got int: ${n}")     # n is the int payload
else
    print("not int")

# Standalone `is` check (no binding):
var ok  = e is Expr.int_      # true — union variant check
var ok2 = e is MyClass        # true — class type-tag check

# Negated check — `is not`:
var not_int = e is not Expr.int_     # true when e is any variant except int_
if e is not Expr.str_
    print("not a string")
```

**Precedence of `is not`:** `is not` and `not in` are comparisons (higher precedence
than `not`, `and`, `or`).  Compound boolean expressions parse as you'd expect:

```zebra
x is not Foo or y is not Bar   # → (x is not Foo) or (y is not Bar)
not x is not Foo               # → not (x is not Foo)  ≡  x is Foo
```

**Style rule — `if … is … as` vs `branch`:**
- Use `if x is Union.Variant as r` when checking a **single variant** and
  binding its payload.  Reads naturally: "if x is a member expression, bind it as m".
- Use `branch x` when dispatching across **multiple variants**.  `branch` is
  exhaustive-by-default; cover the rest with `else`.

```zebra
# ✓ Single-variant: use if-is
if e is Expr.member as m
    genMember(m)

# ✓ Multi-variant: use branch
branch e
    on Expr.int_ as n    print("int: ${n}")
    on Expr.str_ as s    print("str: ${s}")
    else                 pass
```

---

## 10. Collections

**Containers are references (2026-10-06, BUG-501).** Primitives, `str`, structs, tuples,
enums and unions are values; classes and containers (`List`, `HashMap`, `Set`, `StringBuilder`) are
references -- the Python / Cobra model. So `var b = a` shares the list (`b.add(x)` is seen
through `a`), a method returning a field returns that field, `outer.set(k, local)` stores the
same list, and a struct holding a container copies as a value whose container FIELD is
shared. When you want an independent container, say so: `a.copy()` is a shallow copy (a
nested container inside it is still shared; `<<-` is the deep copy).

`==` and `!=` on two collections (`List`, `HashMap`, `Set`) compare their CONTENTS: same
size, and element-wise equal -- each pair compared as `==` compares it: strings by content,
nested collections recursively, a class or struct with `cue equals` through it, a class without
one by identity (BUG-506, BUG-790). `contains` and `in` use the same rule.

**A container's element type is part of its type.** A `List(int)` cannot go where a
`List(str)` is declared, nor a `List(int?)` where a `List(int)` is -- an argument, a typed
`var`, an assignment, a field store or a `return` is refused naming both types:
`type mismatch: expected List(str), got List(int)`. A literal takes the slot's element type,
so `var xs: List(float) = [1, 2]` is fine (2026-10-26, BUG-626).

```zebra
# List
var items = List(int)()              # empty list, constructor form
items.add(1)
items.add(2)
# Or — list literal `[…]` builds the same thing in one expression:
var nums = [1, 2, 3]                 # type inferred from the first element
var labels = ["alpha", "beta"]       # → List(str)
var empty: List(int) = []            # empty literal needs an annotation
var n = items.count()                # length
var x = items[0]                     # index (bounds-checked in every build) -- the idiomatic form
var y = items.at(0)                  # method form; kept because a pipeline needs it: xs -> .at(0)
items[1] = 42                        # in-place element update (idiomatic); items.set(1, 42) is the method form
items.remove(0)                      # remove by index
var last = items.pop()?              # remove and return the LAST element; THROWS on an empty
                                     # list ("pop from an empty list"), so it takes `?` or a
                                     # catch: `items.pop() catch -1` (BUG-545, 2026-10-09)
var found = items.any(def(x) = x > 2)  # true if any element matches predicate
```

The annotation serves wherever the declaration stands: a local, a module-level `var` or
`const`, a field's default and a `static var` (`static var seen: List(str) = []`), and the
same for `{}` as an empty `HashMap` or `Set` and for the bare `List()` / `HashMap()`. (On the
V route the module-level and `static` forms were refused until 2026-12-25.)

> **Indexing is bounds-checked in every build, including `--release` (BUG-313, fixed
> 2026-08-26).** `.at()`, `list[i]`, `.set()` and string indexing all refuse an out-of-range
> or negative index with `index out of range: N (length M)`. This previously read
> "(bounds-checked) — preferred", which was true in debug builds and NOT in `--release`,
> where an out-of-range read returned a fabricated value. A string slice `s[a..b]` is
> checked the same way: a negative start, an end past the length or an end before the
> start stops with `slice out of range: [a..b] (length M)` (GH-75), and so are
> `s.substring(a, b)` and `s.charAt(i)`.
>
> A negative index is an error, not a from-the-end index: `xs.at(-1)` refuses rather than
> returning the last element.

```zebra
var ok  = items.all(def(x) = x > 0)  # true if every element matches predicate
var f   = items.find(def(x) = x > 2) # first match or nil (returns T?)

# Functional trio — the lambda param is typed as the element type, so
# arithmetic bodies (x * 2) type-check without an explicit `def(x: int)`.
var doubled: List(int) = items.map(def(x) = x * 2)      # new List, each element transformed
var evens: List(int)   = items.filter(def(x) = x % 2 == 0)  # new List, matching elements only
var total = items.reduce(0, def(acc, x) = acc + x)      # fold to a scalar; result type = init's type
# Note: map/filter return a NEW List. An unannotated binding is typed (BUG-758):
# filter's result is a List of the element type, map's a List of what the lambda
# returns when that is int, float, bool or str. Anything else (a struct, a call to
# a named function) stays unknown -- annotate it (`var ps: List(Pt) = …`), or
# `ps[i]` and `ps.len` are refused with "cannot infer the type".

# Sorting — in place. sort() takes an OPTIONAL comparator:
items.sort()                         # natural ascending (numeric / lexicographic)
items.sort(def(a, b) = a > b)        # custom comparator (descending here); same as sortBy
items.sortBy(def(x) = x.score)     # ONE-argument KEY function: ascending by the key (BUG-422)
                                     # The key orders as `<` does: numbers, strings, an enum by
                                     # declaration, a class by its `cue compare` (BUG-616). A key
                                     # with no order (an `@unordered` enum, a class without
                                     # `cue compare`, an interface) is refused.
items.reverse()                      # in place (2026-09-10)
items.clear()                        # empty it, KEEPING its capacity: refill it next frame or
                                     # next line without allocating again -- reuse one list
                                     # instead of building a fresh one per iteration
var snap = items.copy()              # a SHALLOW copy: a new list, the same elements (a nested
                                     # container is shared, not cloned; `<<-` is the deep copy).
                                     # HashMap and Set have copy() too (BUG-501, 2026-10-06).
items.reserve(100000)                # pre-size the backing store; count() unchanged (BUG-435, 2026-09-18).
                                     # Worth it when the final size is known and large -- growth by
                                     # doubling briefly holds old+new, which was a 3.5 GB list going OOM.

# NESTED containers have REFERENCE semantics (2026-09-24): the inner List / HashMap /
# Set a List or HashMap holds is heap-boxed, so `.at(i)` / `.get(k)` / `.fetch(k)` hand
# back the parent's own inner container and a mutation through it is seen by the parent
# -- the Python / C# / Go answer. A for-in element and an `if m.get(k) as row` binding
# alias the same way, and passing one to a `def f(xs: List(int))` that mutates it lands.
#   var grid: List(List(int)) = List(List(int))()
#   grid.add(List(int)())
#   grid.at(0).add(1)                # the parent sees it
#   var row = grid.at(0)
#   row.add(2)                       # so does this: row IS grid's first list
#   for r in grid
#       r.add(3)                     # and this
# Since containers became references (2026-10-06), storing one shares it too:
# `grid.add(local)` puts THAT list in the grid, so a later `local.add(x)` is seen
# through `grid.at(i)`. Store `local.copy()` when the grid should get its own.

# HashMap — construct with HashMap(K,V)() or a dict literal `{k: v, ...}`:
var m = HashMap(str, int)()
var scores = {"a": 1, "b": 2}        # dict literal → HashMap(str, int) (K/V inferred)
var byId: HashMap(int, str) = {}     # empty dict — type from the annotation
m.set("a", 1)
var v = m.get("a")                   # returns int? (optional)
var present = m.contains("a")        # bool
m.remove("a")
m.clear()                            # empty it, keeping its capacity (as List / Set clear())
var ks: List(str) = m.keys()         # snapshot of keys as a new List(K)
var vs: List(int) = m.values()       # snapshot of values as a new List(V)
for val in m.values()                # or iterate the snapshot directly
    print(val)
# As with map/filter, annotate the binding (`var ks: List(str) = …`) to call
# List methods on the result; direct `for x in m.keys()` iteration is also fine.

# entries() → List((K, V)): a materialized, SORTABLE snapshot of the pairs.
# Unlike `for k, v in m` (unordered), an entries() list can be sorted — e.g.
# rank a word-count map by frequency.  Use it via inference (no annotation):
var e = m.entries()                  # List((str, int))
e.sort(def(a: (str, int), b: (str, int)) = a.1 > b.1)   # by value, descending
for k, v in e                        # k: str, v: int
    print("${k}: ${v}")
for k, v in m.entries()              # direct iteration also works
    print("${k}=${v}")

# Set(T) — a hash set of unique, hashable elements. Backed by a void-valued
# hash map (StringHashMap(void) for str, AutoHashMap(T, void) otherwise).
var seen = Set(int)()
seen.add(1)
seen.add(1)                          # duplicate — no effect
var has1 = seen.contains(1)          # bool
seen.remove(1)
var n = seen.len                     # element count (int); seen.count() also works
var xs: List(int) = seen.items()     # snapshot of elements as a new List(T)
for x in seen                        # direct iteration over elements
    print(x)
if 2 in seen                         # membership operator
    print("has 2")
seen.clear()
# Construct four ways:
var a = Set(int)()                   # explicit constructor
var b: Set(int) = Set()              # bare ctor (element type from annotation)
var c = {1, 2, 3, 2}                 # set literal → Set(int) (deduped to {1,2,3})
var d: Set(str) = {"x", "y"}         # typed set literal
# `{a, b, c}` (comma-separated, no colons) is a set literal; `{k: v, ...}` is a
# dict literal (→ HashMap, see below). `{}` is an empty dict — a bare `{}` with no
# type context errors, so annotate it: `var m: HashMap(str,int) = {}`.
#
# Element type T must be auto-hashable (int/uint/enum/str/pointer). A struct
# with slice fields is not auto-hashable and will fail to compile — same
# constraint HashMap keys have. Set equality (`==`) is a compile error (as with
# HashMap). `print(set)` dumps the raw backing-map struct (again, same as
# `print(someHashMap)`) — not human-readable; iterate `items()` to display.

# Iteration
for item in items
    print(item)

# Indexed iteration over a List — first var is the index (int), second the element.
for i, item in items
    print("${i}: ${item}")

for k, v in m
    print("${k} = ${v}")

# Tuple list destructuring — `for a, b in list_of_pairs`
# Any list of tuples with as many fields as the loop has names: declared, inferred
# (`var pairs = [(1, "one")]`), a literal or a call result. A list of non-tuples keeps the
# `for i, x in xs` reading (index, element).
var pairs: List((int, str)) = List((int, str))()
pairs.add((1, "one"))
for n, s in pairs           # n: int, s: str
    print("${n}: ${s}")
for n, s in [(2, "two"), (3, "three")]
    print("${n}: ${s}")
for n, s in pairs if n > 0 # where clause supported
    print(n)

# Membership in a literal: `x in [a, b, c]`. With primitive elements no List is built --
# the test is checked inline, so it costs nothing in a loop. (`@[...]` was this form's old
# spelling; it was removed 2026-10-27, BUG-565.) Elements that are collections compare by
# contents, as `==` does.
if 3 in [3, 1, 4, 1, 5]
    print("three is present")
```

Field declarations use the type without an initializer; the constructor (or
`var x = expr` in a method body) does the actual init — see §27 gotcha #4.

---

## 11. Optional types and nil

```zebra
var x: int? = nil
var y: int? = 42

# Nil check — `x` is AUTO-NARROWED to non-optional inside the block:
if x != nil
    print(x)                          # x used as non-optional (compiles to x.?)
    print(x + 1)                      # arithmetic on the narrowed value
# `x!` (explicit force-unwrap) also still works and is equivalent here:
if x != nil
    print(x!)

# Both names narrow in an `and` chain, and an early exit narrows the rest of the block:
def area(w: int?, h: int?): int
    if w == nil or h == nil
        return 0
    return w * h                      # w and h are int here

# An optional cannot be an operand: `x + 1` with `x: int?` is refused ("'x' may be nil
# here") -- narrow it (above), unwrap it (`x!`), or default it (`x orelse 0`). The same
# holds for an optional list as a `for` operand or passed where a `List(T)` is wanted.
#
# Auto-narrowing scope: applies to a LOCAL (or parameter) that is NOT rebound in the
# narrowed region -- a `x = ...` anywhere in it, even in a nested loop, branch arm or
# catch clause, turns narrowing off for that name.
#   - `if x != nil`: the whole then-block.
#   - `if x != nil and y != nil` (2026-09-30): every conjunct, in the then-block.
#   - EARLY EXIT (2026-09-30): after `if x == nil` (or `x == nil or y == nil`) with no
#     else, whose body always leaves (ends in `return`, `raise`, `break` or `continue`),
#     the names are non-optional for the REST of the enclosing block.
#   - `if x == nil` / `else` (BUG-731): the else-block, and every name of an
#     `x == nil or y == nil` chain -- when there is no `else if`.
# NOT narrowed -- use explicit `x!` for these:
#   - inside the condition itself: `if x != nil and x.ok` (write `x!.ok`)
#   - an `else if` after `if x == nil`; non-local receivers (`if obj.field != nil`)
# A narrowed name is not optional, so comparing it with nil again is refused.

# Optional-unwrap binding form (also non-optional inside):
if y as n
    print("y is ${n}")                # n is non-optional int

# With a fallback it always binds -- "take y or a default, and name it":
if y orelse 0 as n
    print("n is ${n}")                # an `else` here would never run (warned)

# Combined with type check (LHS must be optional):
var maybeUser: User? = lookup()
if maybeUser is User as u            # binds u: User (non-optional)
    print(u.name)

# Nil-coalescing with orelse:
var z = x orelse 0                   # use 0 if nil (also works on error unions)

# Optional chaining:
var n = node?.next                   # nil if node is nil
var s = node?.toString()             # method call — nil if node is nil
var v = node?.value! + 1             # unwrap result of optional chain
```

- `x!` is the force-unwrap operator.  Panics if nil.
- `x orelse fallback` — evaluates `fallback` when `x` is nil (for `T?`) or an error
  (for `anyerror!T`).  This is the Zebra equivalent of Zig's `orelse`.  There is no
  `??` operator in Zebra.
- `?.` is optional member/method access — propagates nil.  Result type is `T?`.
  If the accessed member is already `T?`, the result is still `T?` (flattened, not `T??`).
  Chain multiple accesses: `a?.b?.c` propagates nil through each step.
- `if x as n` (when `x: T?`) binds `n: T` in the then-branch.
- **Boxed-optional edge case:** `if x as n` on a `^T?` (heap-indirected optional) binds
  `n: ^T` (the pointer), not `T` (the value).  If you need the value, use
  `if x != nil` + `x!` — the `!` operator unwraps *and* dereferences.
- **`orelse` vs `catch`**: use `orelse` on optionals (`T?`), use `catch` on error
  results (`throws`).  Both can appear in the same expression for chained recovery.

---

## 12. Error handling

```zebra
def divide(a: int, b: int): int throws
    if b == 0
        raise "division by zero"
    return a / b

def caller(): int throws
    var r = divide(10, 2)?           # `?` propagates the error to the caller
    return r

# Method-level catch (catch clauses after the method body):
def risky()
    var r = divide(10, 0)
    print(r)
catch |e|
    print("Error: ${e.message}")
# In the catch, `e` is the error even if the method has a local named `e` (BUG-763).
# A method-level catch over a body in which nothing can fail is refused at the `catch`
# (BUG-764): it would never run.

# Inline postfix catch — fallback value on error:
var safe = divide(10, 0) catch 0

# Explicit propagation with `?`:
var got = someObj.method()?          # propagates if method throws

# `try expr` prefix was removed in 0.15 — use `expr?` instead:
# OLD: var r = try divide(10, 2)
# NEW: var r = divide(10, 2)?
```

- `throws` on a `def` makes it return `anyerror!T`. So does a `raise` or a `?` in its
  body, with no `throws` written: such a function or method is a throwing callee like a
  declared one, and the `?` rule below applies to its calls too (BUG-628, 2026-10-26).
- **Write `?` on every call to a `throws` function.** As of §28b step 5
  (2026-07-15) the legacy auto-propagation is a **compile error**: an omitted
  `?` on a throws call is rejected with `throws call needs '?'` in both
  compilers. Use explicit `?` everywhere — same-file, cross-module, and calls on
  local variables alike. (The one-release migration flag, `--allow-implicit-try`, was
  removed in 0.9.0-rc5; the compiler names every unmarked call with its line.)
- **Migration note**: The `try expr` prefix form was removed in 0.15.
  Replace every `try f()` with `f()?`; the semantics are identical.
- `raise "msg"` creates an error string; `raise "msg", obj` attaches a
  `_Stringable` details object.
- `catch` clauses appear after the method body at the same indent as `def`;
  they wrap the entire body.  Multiple `catch` clauses are allowed; each has an
  optional `|binding|` and typed variant `|e: ErrorType|`. Inside the body a throwing
  call needs no `?` -- its error goes to the catch wherever the call sits (a bare
  statement, a `var` init, a `print` argument, a `for` operand, a receiver of `.m()`;
  BUG-467, BUG-729).
- **`f()?.m()` is optional chaining, not `?` then `.m()`.** On a throwing `f` it is a
  compile error naming the fix: write `(f()?).m()` to propagate and then call (BUG-729).
- **Postfix `catch |e|`** binds the error: `var n = f() catch |e| e.message.len` reads the
  raised message, and `"${e}"` the error's name. A capture the fallback never reads is a
  compile error at the `catch` -- write `catch 0`, or `catch |_| 0` (2026-10-09, BUG-526).
- **A `catch` or `?` needs a call that can fail.** On a function or method that does not
  throw (no `throws`, no `raise` or `?` in its body), or on a `File.*` call (these panic on
  failure rather than raise), it is a compile error naming the call: ``` `three` cannot fail
  (it does not throw) ... drop the `catch` ``` (2026-10-25, BUG-546). Calls the compiler
  cannot see into -- another module's functions, a value of a `sig` type -- are not checked.
- **An error that reaches the end of `main` ends the program** like an uncaught
  exception: `Error at <file>:<line>: <message>` on stderr -- the line of the `raise` --
  and exit status 1 (2026-09-28, BUG-466; the location since 2026-10-09). A caught error's
  `e.message` is the message alone. So
  `print(load(path)?)` in `main` is a complete program; add a method-level `catch` to
  `main` to handle the error yourself instead.

---

## 13. Control flow

```zebra
# if / else if / else (block form)
if x > 0
    print("positive")
else if x < 0
    print("negative")
else
    print("zero")

# Inline single-line if: `if cond: stmt` — colon required
if x > 0: print("positive")

# Inline with else (same line or next line)
if x > 0: label = "pos" else: label = "non-pos"

if x > 0: label = "pos"
else: label = "non-pos"

# Inline else-if chain
if grade >= 90: letter = "A" else if grade >= 80: letter = "B" else: letter = "F"

# Inline if with return (common idiom)
def sign(n: int): str
    if n > 0: return "pos"
    else if n < 0: return "neg"
    else: return "zero"

# Notes:
#   - Colon (`:`) is required before the inline body
#   - No capture binding (`as`) in inline form — use block form for that
#   - Control structures (while, for, branch) still require block form

# `if cond: a else: b` is a STATEMENT form (assign inside each branch, above).
# For an if that produces a VALUE in expression position (var init, call args),
# use the ternary call-form `if(cond, then_value, else_value)`:
var label = if(score >= 60, "pass", "fail")
print(if(ready, "yes", "no"))
var abs_n: int = if(n >= 0, n, 0 - n)
# The ternary takes exactly three args; for grades/ranges, use the statement
# form and assign into each branch (or nest `if(...)` calls).
```

- **Expression position uses the ternary `if(cond, a, b)`** — three arguments, both
  value branches the same type.  (The colon-form `if c: a else: b` is a *statement*
  only; it does not currently parse in expression position — use the ternary there.)
- The statement colon-form supports `else if` chains; the ternary does not (nest it).

```zebra

# while
var i = 0
while i < 10
    print(i)
    i += 1

# while with bind-and-guard — `while var NAME = EXPR, GUARD`.  The comma is
# required: it separates the per-iteration binding from the loop condition.
# (`while var x = f() != nil` — no comma — does NOT parse.)
while var line = reader.readLine(), line != nil
    process(line!)

# for-in (list)
for item in items
    print(item)

# for-in with index -- over a List, and over split/lines/chars/bytes/n.to(m) too;
# `i` counts every element (an `if` guard skips, it does not renumber)
for i, item in items
    print("${i}: ${item}")
for i, word in line.split(" ")
    print("${i}: ${word}")

# for-in with numeric range — three equivalent spellings, all i64 counters,
# stop is EXCLUSIVE (0..10 iterates 0-9); negative bounds work
for i in 0 : 10                      # canonical: for_num loop
    print(i)
for i in 0..10                       # `..` is an alias for `:` (no step form)
    print(i)
for i in 0 : 10 : 2                  # with step (colon form only)
    print(i)
for i in 0.to(10)                    # method form (composes with expressions)
    print(i)

# ternary expression — call-form `if(cond, then_val, else_val)`
var label = if(n > 0, "pos", "non-pos")
var d = (if(a < 0, 1, 2) + 5)        # composes inside expressions; arms may be literals

# for-in with inline guard (filter condition; skip non-matching elements)
for item in items if item > 0
    totals.add(item)

# for-in guard also works on split, chars, and range iterators
for p in text.split(",") if p != ""
    parts.add(p)
for i in 0.to(100) if i % 2 == 0
    evens.add(i)

# for-else (else runs when loop completes without break)
for item in items
    if item == target
        found = item
        break
else
    found = default

# branch — pattern matching on unions
branch expr
    on Expr.int_ as n
        return n
    on Expr.str_ as s
        return s.len
    else
        pass

# branch with struct field patterns (0.7+)
branch p
    on Point(x: 0, y: 0)             # exact field match
        print("origin")
    on Point(x: 0)                   # partial — only x must equal 0
        print("on Y axis")
    else
        print("elsewhere")
```

- `for x in list if cond` — the inline guard skips non-matching elements via
  `continue`; works on all iterator forms (list, split, chars, range, HashMap).
- The variable of a `for ... in` is read-only (`x = ...` is refused; bind a new local).
  A range's counter (`for i in 0.to(n)`, `for i in 0 : n`) is the exception: assigning it
  steers the loop.
- `for-else` is fully supported on list `.items` iteration; HashMap /
  string-split / chars iterators silently drop the `else` block (deferred).
- `branch` struct patterns match by field value; the type name must be a
  struct in scope.  An optional `as binding` clause binds the whole struct.
- **Guards.** An arm may carry a guard: `on "hi" if loud`, `on 1..3 if n % 2 == 1`,
  `on Shape.circle as r if r > 5.0`, `on Point(x: 0) as q if q.y < 0`. Arms are tried in
  order; the first whose value matches *and* whose guard holds runs, else the `else`. A
  guard may read the arm's binding.
- **When `else` is required.** A branch with no `else` must cover every value. An enum or
  union branch must name every member in an arm *without* a guard (a guard can fail); a
  branch on a number, a `str`, a `char` or a struct pattern can never be exhaustive and
  always needs an `else`; a `bool` branch needs `on true` and `on false`. Anything else is
  refused at `-c` (GH-152), naming the uncovered member or the subject. Write
  `else` / `pass` when nothing should happen.

---

## 14. String operations

```zebra
var s = "hello"
var t = "world"
var u = s + ", " + t                 # concatenation
var n = s.len                        # length (int)
var c = s[0]                         # the BYTE at index 0 (see BUG-225 below)
var sub = s[1..3]                    # substring slice
var up = s.upper()
var lo = s.lower()
var trimmed = s.trim()
var b   = s.startsWith("hel")        # bool
var b2  = s.endsWith("lo")           # bool
var idx = s.indexOf("ll")            # int (-1 if not found)
var parts  = s.split(",")            # List(str)
var joined = items.join(", ")        # str

# String interpolation — basic
var msg = "Hello, ${name}!  You have ${count} items."

# Format specifiers: ${expr:spec}  spec = [fill][align][width][.prec][type]
var hex  = "${n:08x}"               # 000000ff  (zero-padded 8-digit hex)
var flt  = "${fval:.2f}"            # 3.14      (2 decimal places)
var rpad = "${greeting:>20}"        #                hello  (right-align, width 20)
var lpad = "${tag:-<15}"            # ok-------------       (left-align, fill '-')
var cpt  = "${some_char:c}"         # a `char` value -> its codepoint, UTF-8 encoded (an escape char: its byte)
var byte = "${206:c}"               # an `int` value  -> ONE BYTE, 0..255 (see the note below)
# align chars: < left  > right  ^ center
# type chars:  x/X hex  o octal  b binary  f float  e/E scientific  s string

# StringBuilder
var sb = StringBuilder()
sb.append("hello")
sb.append(" world")
var result = sb.build()              # str; the builder keeps its text (clear() to reuse)
print(sb)                            # hello world: print and ${sb} show the text (Zig route; the V route refuses it until it follows, GH-161)
```

> **`:c` depends on the ARGUMENT'S TYPE, and the difference matters.** On a `char`
> (a `u21` codepoint) it emits the codepoint UTF-8-encoded — one to four bytes. On an
> `int` it emits **exactly one byte**, like `n.toUint8()`: a constant outside 0..255 is
> refused, and a runtime one traps (`integer conversion out of range: 300 does not fit in
> byte`). It used to truncate silently (BUG-703); `n.toByte()` still truncates, by name.
> The char and int behaviours are deliberate, and they are the same split Go (`string(rune)` vs `byte(n)`), Rust
> (`char::from_u32` vs `as u8`) and Python (`chr` vs `bytes([n])`) make with two
> different spellings; Zebra keys it off the type instead.
>
> This is what lets you assemble UTF-8 a byte at a time — a percent-decoder wants the
> BYTE form, because `%CE%B8` is two bytes that together are one codepoint:
>
> ```zebra
> var sb = StringBuilder()
> sb.append("${206:c}")            # 0xCE
> sb.append("${184:c}")            # 0xB8
> print(sb.build())                # θ  — one codepoint, two bytes
> ```
>
> Taking 206 as a *codepoint* instead would give `Î`, silently corrupting the text. The
> documentation used to describe `:c` as "Unicode scalar as character", which is the
> codepoint reading and is wrong for an `int`.
>
> A **runtime** `int` works too (BUG-301, closed 2026-08-23), so a decoder can build its
> byte from hex digits: with `var n = 65`, `"${n:c}"` is `A`.

- `in` operator: `if "needle" in haystack` — substring test.
- Inside `${…}`, non-string values get an implicit `.toString()` call.
- **What a value prints as** (`print(x)` and `${x}` agree, BUG-406): a List `[1, 2]`, a
  HashMap `{a: 1, b: 2}` (in the map's own order, not insertion order), a Set `{3}`, an
  enum member by name (`green`), an optional as its value or `nil`, a class with a
  `toString()` through it and one without as `Name{field: value, ...}`, a tuple
  `(1, "a")`, a union member `circle(2)` / `dot`; strings *inside* a container are
  quoted (`["a", "b"]`), a bare string is not. `x.toString()` returns that same text
  (BUG-743; it used to return Zig's struct dump for a container, class, struct or enum).
  A class reached again while it is being printed (a cycle: `a.next = b`, `b.next = a`) is
  written `Leaf{...}` at the point it repeats; an object two fields share prints in full each
  time. Nesting deeper than 256 classes is cut the same way (BUG-749).
- **Format specifiers** — `${expr:spec}` where `spec` follows
  `[fill][align][width][.precision][type]`.  Fill is any character; align is
  `<` (left), `>` (right), or `^` (center); type chars: `x`/`X` hex, `o`
  octal, `b` binary, `f` float, `e`/`E` scientific, `c` char-or-byte (below), `s`
  string.  Examples: `${n:08x}` → `000000ff`, `${v:.2f}` → `3.14`,
  `${s:>20}` right-aligns in a 20-char field, `${s:-<15}` left-aligns with
  `-` fill.  A `0` before the width is the zero-pad flag, and it puts the zeros after
  the sign: `${-5:04d}` → `-005`, `${-2.5:06.1f}` → `-002.5`. An explicit fill and
  alignment is a plain fill: `${-5:0>4}` → `00-5`.  On an `int`, a sign flag is honoured
  and a width never adds one: `${n:>3}` → `  1`, `${n:+}` → `+1`, `${n: }` → ` 1`, `${-1:>3}` →
  ` -1` (BUG-725).  A float with no precision or type letter is the plain hole's text, padded:
  `${2.0:>6}` → `   2.0`, `${2.0:+}` → `+2.0`, `${2.0:06}` → `0002.0` (BUG-760).  A part the
  formatter does not support -- a sign (`+`) on a float with a precision or type letter, or with
  the `0` flag, `#`, digit
  grouping (`,` `_`), the `%` type, an unknown type letter -- is **ignored with a
  compile-time warning** naming it (`${d:+.1f}` prints `65.0` and says so).
- **How a float is rounded to a precision** (`.2f`, `.2`, `.2e`): Zebra rounds the
  *exact binary value* the float holds, and an exact half goes to the even digit. These are
  the digits Python's `%`/`format`, glibc and the Windows UCRT's `printf`, and .NET 10's
  `ToString("F2")` print. `2.675` is stored as `2.67499999…`, so `${2.675:.2f}` is `2.67`;
  `0.125` and `2.5` are exact halves, so `${0.125:.2f}` is `0.12`, `${2.5:.0f}` is `2` and
  `${-2.5:.0f}` is `-2`, while `${1.5:.0f}` is `2`. A negative value that rounds to zero
  prints `-0`, as in C and Python. (Until 2026-10-26 Zebra rounded the shortest decimal half
  away from zero -- `2.68`, `0.13`, `3` -- which printed digits the stored value does not
  have. The legacy msvcrt `printf` rounds exact halves away from zero, so "what C prints"
  depends on the C runtime.)
- To include a literal `${` in a string, escape the dollar sign: `"\${"`.
- The escapes are `\n \r \t \\ \" \' \$ \xNN \u{N}`. Any other backslash pair (`"\w"`, `"\d"`)
  is a compile error at its column -- for a regex, write a raw string, `r"\w+"`
  (2026-10-09, BUG-533). `\u` takes braces: `"caf\u{00eb}"`. The Python / JSON spelling
  `\u00eb`, and a `\u{` without hex digits and a closing `}`, are refused at the escape
  (BUG-705).

### String method reference

A method not in this reference is a **front-end refusal** (`'str' has no method 'x'`, BUG-369),
not a Zig error from the build — the same holds for `List` (`'List' has no method 'first'`).
An `extend str` block adds methods the checker then accepts.

**Returns `str`:**

| Method | Signature | Description |
|--------|-----------|-------------|
| `upper()` | `(): str` | All characters uppercased |
| `lower()` | `(): str` | All characters lowercased |
| `trim()` | `(): str` | Strip leading and trailing whitespace |
| `trimLeft()` | `(): str` | Strip leading whitespace |
| `trimRight()` | `(): str` | Strip trailing whitespace |
| `reverse()` | `(): str` | Reverse the string **by codepoint** (UTF-8 safe) |
| `replace(from, to)` | `(str, str): str` | Replace all occurrences of `from` with `to` |
| `repeat(n)` | `(int): str` | Repeat the string `n` times |
| `padLeft(width, fill)` | `(int, str): str` | Pad on the left to `width` characters with `fill` |
| `padRight(width, fill)` | `(int, str): str` | Pad on the right to `width` characters |
| `center(width, fill)` | `(int, str): str` | Center within `width` characters |
| `concat(other)` | `(str): str` | Append `other` (same as `+`) |
| `format(args...)` | variadic | `std.fmt.allocPrint`-style format. **Specifiers are Zig's**, so a `str` argument needs `{s}` — `{}` on a string is a compile error. Ints take `{}`. |
| `join(sep)` | `(str): str` | Join list elements — called on a List (any element type; non-strings render as `print` shows them, BUG-423), not a single `str` |
| `substring(start, end)` | `(int, int): str` | Slice from `start` to `end` (same as `s[start..end]`) |
| `toHex()` | `(): str` | Hex-encode bytes |
| `fromHex()` | `(): str?` | Decode hex string to bytes; `nil` if it is not hex |
| `encodeBase64()` | `(): str` | Base64-encode |
| `decodeBase64()` | `(): str?` | Base64-decode; `nil` if it is not base64, like `Base64.decode` (BUG-733) |
| `lines()` | `(): List(str)` | Split into lines: no empty line after a final `\n`, `\r` stripped, interior blank lines kept, `""` → none (BUG-387) |
| `replaceAll(from, to)` | `(str, str): str` | Alias of `replace` |
| `toString()` | `(): str` | Identity; lets `str` satisfy a `toString`-shaped call |

**Returns `int`:**

| Method | Signature | Description |
|--------|-----------|-------------|
| `len` | (field) | Byte length |
| `charAt(i)` | `(int): byte` | The **byte** at index `i`. Returns `byte`, not `str` — it was typed `str` (and so unusable) until BUG-223. For characters, iterate `.chars()`. |
| `indexOf(sub)` | `(str): int` | First occurrence index; `-1` if not found |
| `lastIndexOf(sub)` | `(str): int` | Last occurrence index; `-1` if not found |
| `indexOfFrom(sub, from)` | `(str, int): int?` | Search starting at `from` |
| `indexOfIgnoreCase(sub)` | `(str): int?` | Case-insensitive `indexOf` |
| `count(sub)` | `(str): int` | Number of non-overlapping occurrences |
| `toInt()` | `(): int` | Parse as decimal integer (**0** on bad input — use `tryInt` to detect failure) |
| `toIntBase(base)` | `(int): int` | Parse with given base (2, 8, 10, 16) |
| `tryInt()` | `(): int?` | Parse as decimal integer; **nil** on bad input |
| `tryFloat()` | `(): float?` | Parse as float; **nil** on bad input |
| `codePointCount()` | `(): int` | Count the items `chars()` yields: codepoints, plus one per byte that is not UTF-8 |
| `hash()` | `(): int` | `Hash.fnv64(s)` -- FNV-1a 64 of the bytes (see `Hash`) |
| `toFloat()` | `(): float` | Parse as float (**0.0** on bad input — use `tryFloat`) |

> `toFloat()` / `toInt()` return `0.0` / `0` on unparseable input (they cannot
> signal failure); prefer `tryFloat()` / `tryInt()` (which return `nil`) when a
> string might not be numeric — e.g. tokenizers and input validators.

**Returns `bool`:**

| Method | Signature | Description |
|--------|-----------|-------------|
| `contains(sub)` | `(str): bool` | Substring presence check |
| `startsWith(pre)` | `(str): bool` | Prefix check |
| `endsWith(suf)` | `(str): bool` | Suffix check |
| `isEmpty()` | `(): bool` | True when `len == 0` |
| `isAlpha()` | `(): bool` | **ASCII** letters only — see the note below |
| `isNumeric()` | `(): bool` | **ASCII** decimal digits only |
| `isAlphanumeric()` | `(): bool` | **ASCII** letters or digits only |
| `isPrintable()` | `(): bool` | **ASCII** printable characters only |
| `isValidUtf8()` | `(): bool` | Valid UTF-8 byte sequence -- ask it where text enters |
| `toValidUtf8()` | `(): str` | For DISPLAY: each byte that is not UTF-8 becomes U+FFFD; valid text unchanged. One U+FFFD per byte, so it differs from a browser's decoder on a truncated sequence (`E2 82` is two here, one there). Never compare or store through it |

> **`reverse()` operates on CODEPOINTS, not bytes.** `"世界".reverse()` is `"界世"`,
> and the result is always valid UTF-8 if the input was — byte order *within* a
> codepoint is preserved while codepoint order reverses. (It reversed bytes until
> 2026-07-31, which silently produced invalid UTF-8; BUG-234.) Note that a codepoint
> is still not a grapheme, so a combining accent reverses away from its base letter —
> see "Bytes, codepoints, and graphemes" below.

> **The four `is…` predicates are ASCII-only, and the empty string is `false`.**
> Corrected 2026-07-30 after the boundary suite found the documentation and the
> implementation disagreeing: these lower to `std.ascii.*`, so `"é".isAlpha()` and
> `"Ω".isAlpha()` are **`false`** despite both being letters. If you need Unicode
> letter classification, iterate `.chars()` and classify the codepoints yourself.
>
> A `char` has the same ASCII methods (`isAlpha`, `isDigit`, `isWhitespace`, `isUpper`,
> `isLower`, `toUpper`, `toLower`), asked of its code point: past U+007F a char is none of
> the five and is its own upper and lower case (GH-148). `c'Ł'.toUpper()` is `c'Ł'`.
>
> They also return **`false` for the empty string** rather than being vacuously true —
> deliberately, matching Python (`"".isalpha()` is `False`). Guard with `.isEmpty()`
> first if you want the other convention.
| `eqlIgnoreCase(other)` | `(str): bool` | Case-insensitive equality |
| `startsWithIgnoreCase(pre)` | `(str): bool` | Case-insensitive prefix |
| `endsWithIgnoreCase(suf)` | `(str): bool` | Case-insensitive suffix |
| `containsIgnoreCase(sub)` | `(str): bool` | Case-insensitive contains |

**Returns sequence:**

| Method | Signature | Description |
|--------|-----------|-------------|
| `split(sep)` | `(str): List(str)` | Split on `sep` string; an empty `sep` gives one piece per character |
| `tokenize(seps)` | `(str): List(str)` | Split on ANY character in `seps`, dropping empties. **BUG-227: currently splits on the whole `seps` SEQUENCE, not on any character** — so multi-character `seps` does not yet behave as documented. Single-character `seps` is unaffected. |
| `chars()` | `(): List(char)` | Unicode codepoints (`u21`); a byte that is not UTF-8 is an escape char (below). `for c in s.chars()` walks the string without building a list; as a value (`var cs = s.chars()`) it is a `List(char)` of the same items, and `print(cs)` shows `['a', 'é']` (BUG-723 -- it used to fail inside zig). |
| `bytes()` | `(): List(byte)` | Bytes (`u8`). `for b in s.bytes()` walks them; as a value it is a `List(byte)`, a copy (BUG-723). |

### Bytes, codepoints, and graphemes

Zebra follows **Go's string model**, and it is worth stating explicitly because the
alternative (Swift's) leads to different expectations:

* **`str` is a sequence of bytes** holding UTF-8. `s.len` is a **byte** count.
* **`char` is a decoded Unicode codepoint** (`u21`), which is what `for c in s.chars()`
  yields and what a `c'x'` literal denotes.
* **`byte` is a single `u8`**, which is what `for b in s.bytes()` yields.

**`chars()` never refuses, and never panics** (BUG-703, 2026-11-13). A str can hold any
bytes -- a request path, a file, a database column -- and not all of them are UTF-8. Each
byte that is not part of valid UTF-8 comes out of `chars()` as its own **escape char**,
`U+DC00 + byte` (U+DC80..U+DCFF, which no valid text decodes to), and turning a char back
into text writes the original byte. So rebuilding a string char by char gives back exactly
its bytes, and two different invalid inputs never compare equal. `c.escapedByte()` is that
byte (`int?`, nil for a real char), and a literal `c'\u{DCFF}'` compares against one.
Validity is a separate question, asked with `s.isValidUtf8()` where text enters your
program: an allow-list validator ("only these characters") rejects an escape char, while a
deny-list one ("no control characters") passes it. `s.toValidUtf8()` is the lossy view for
display. (The rule is Python's PEP 383; docs/design/str_invalid_utf8.md has the decoder.)

The two layers are deliberately distinct: byte operations are O(1) and codepoint
operations require decoding. Use `.len` when you mean storage, `.codePointCount()` when
you mean characters, and `.chars()` when you need to look at characters one at a time.

> **A codepoint is not a user-perceived character.** `é` may be one codepoint (U+00E9)
> or two (`e` + U+0301) depending on normalisation; a flag or a family emoji is several.
> Neither form is "wrong" — they are different encodings of the same text. So
> `.codePointCount()` is a codepoint count, **not** a count of what a reader would call
> characters, and `.chars()` can split a grapheme cluster in half.
>
> Zebra makes the same choice as Go and Rust here: expose codepoints, and document the
> limit rather than hide it. Swift went the other way and made its `Character` a
> grapheme cluster, which is friendlier for display code and costlier for everything
> else. If you are measuring text for *layout*, neither `.len` nor `.codePointCount()`
> is the number you want — you need grapheme segmentation, which Zebra does not provide.

### `s[i]` yields a BYTE — the rule, and why

**`s[i]` returns the byte at offset `i`, not the character.** This is a deliberate
commitment as of 2026-08-03, not an accident, and it puts Zebra in the same company as
most systems languages: **Go** indexes a string to a byte and never pretends otherwise;
**Rust** forbids `str` indexing entirely for exactly this reason. A UTF-8 string has no
O(1) "i-th character", so any language offering one is either lying or copying.

```zebra
var s = "eéx"
print(s.len.toString())              # 4  — BYTES
print(s.codePointCount().toString()) # 3  — characters
print(s[1].toString())               # NOT "é" — s[1] is the first byte of é
for c in s.chars()                   # e é x — the honest way to read characters
    print(c.toString())
```

**The rule: index for bytes, iterate for characters.** Use `for c in s.chars()` whenever
the text may be non-ASCII. `.len`, `.codePointCount()`, `.chars()` and `.charAt()` are all
honest today.

**Retyped 2026-09-05 (BUG-225).** `s[i]` is typed `byte`, so the type now matches the
value. Until then it was typed `char` (u21) while holding a byte, and `.toString()`
UTF-8-encoded that byte as though it were a codepoint — `"eéx"[1].toString()` printed
`Ã`, a character that is not in the string. It prints `195` now, which is the byte.
`s[i]` and `charAt(i)` finally agree; before this, `s[0]` printed `h` and
`s.charAt(0)` printed `104` for the same string.

**The retype had been deferred to 1.x, and the reason turned out not to hold.** The
objection was that it required defining `byte`/`char` comparison, because the selfhost
lexer is built on it (~104 subscript sites, 559 `c'x'` literals, 61 of the form
`src[pos] == c'\n'`). That definition was never needed: Zig resolves a `u8` against a
`u21` char literal by peer type resolution, so every one of those comparisons survives
the retype untouched — Go's untyped-constant rule arriving for free rather than being
built. The compiler's own round-trip is what proved it, not an argument.
See `docs/archive/QUALITY_AUDIT_2026-08-03.md` §5c for the options that were weighed.

### String ownership: what borrows and what owns

Every `str` in Zebra is a slice. Some operations hand back a slice **pointing into the
receiver**, and others hand back a **freshly allocated** copy. Under the default program
arena the difference is invisible, because nothing is freed until the program ends. It
becomes load-bearing in exactly two places: inside an `allocate` scope, and across
threads.

* **BORROW** — the result aliases the receiver's bytes. It dies when the receiver does.
  Never store one past the lifetime of what it points into. `trim`, `substring`, `s[a..b]`.
* **OWN** — freshly allocated in the program arena, independent of the receiver.
  `upper`, `lower`, `replace`, `concat`, `repeat`, `format`, `join`, the pad family.

**The case that catches people: an owned container of borrowed elements.** `split`,
`lines`, and `tokenize` return a `List(str)` that *you own*, whose elements are
subslices *borrowed from the receiver*:

```zebra
# WRONG — parts survives the scope; the bytes it points into do not.
var parts: List(str) = List(str)()
allocate
    var line: str = readLine()
    parts = line.split(",")     # the List is yours; every element points into `line`

# RIGHT — build the list inside the block and copy it out with `<<-`, which copies the
# list AND every string in it into the memory outside the block.
allocate
    var line: str = readLine()
    var got: List(str) = List(str)()
    for p in line.split(",")
        got.add(p)
    parts <<- got               # replaces `parts`; to add to it, `<<-` into a fresh list
                                # and add that list's elements to `parts` after the block
```

Holding the container is not enough; the lifetime that matters is that of the
**receiver**, not of the list.

**Growing an outer list inside the block is a compile error** (BUG-750, 2026-11-16). A
`List` or `StringBuilder` made outside a scoped `allocate` block (`Arena()`, `Debug()`, a bare
`allocate`, ...) and grown inside it with `add`, `append`, `reserve` or `appendChar` would
grow in the block's memory and lose its buffer when the block ends, so the call is refused
and the message names `<<-`. A `HashMap` or `Set` is not affected (it keeps the allocator it
was made with), nor is a `Page()` / `Smp()` / `C()` block (its memory is not freed). The
check is lexical: a function that grows a list it was handed, called inside the block, is not
seen -- build what you keep inside the block and `<<-` it out.

**The authoritative per-operation table is [`docs/design/str_ownership.md`](docs/design/str_ownership.md).**
It is *generated from real compiler output* by `tools/str_ownership_extract.py` — each row
carries the emitted Zig it was classified from — and gated, so it cannot drift from the
compiler without failing a build gate. Consult it rather than a copy; a second hand-maintained
table is exactly how this kind of documentation goes stale.

### Raw strings (`r'…'` / `r"…"`)

The `r` prefix makes backslashes literal and disables `${…}` interpolation.
Two quote forms are available — pick the one whose quote character is not in
your content:

```zebra
var re   = r"\d+\.\d+"              # r"…" — backslash literal; no ${} expansion
var path = r"C:\Users\Sean\docs"    # Windows path — four literal backslashes

# Use r'…' when your content contains double quotes:
var json_tmpl = r'{"key": "value"}'   # double-quotes inside single-quoted raw

# Use r"…" when your content contains single quotes:
var sql_frag  = r"WHERE name = 'Alice'"
```

**What raw strings do and don't do:**

| Feature | `r"…"` / `r'…'` |
|---------|-----------------|
| Backslashes are literal (`\` stays `\`) | ✅ |
| `${…}` interpolation | ✗ disabled |
| Escape sequences (`\n`, `\t`, etc.) | ✗ not processed |
| Spans multiple lines | ✗ single line only |
| Can contain `"` (double-quote) | only in `r'…'` form |
| Can contain `'` (single-quote) | only in `r"…"` form |

The closing quote terminates the string — there is no way to escape it inside a
raw string.  If you need both quote types in one string, use triple-quoted
(`"""…"""`) or a regular string with `\'` / `\"` escapes.

### Triple-quoted strings (`"""…"""`)

Multi-line literals.  No `${…}` interpolation; backslashes are literal.

**Single-line form** — content between the `"""` delimiters on the same line:

```zebra
var sql = """SELECT * FROM users WHERE name = 'Alice' AND status = "active" """
# Result: SELECT * FROM users WHERE name = 'Alice' AND status = "active"
# (trailing space before """ is stripped)
```

**Multiline form** — `"""` on its own line, content indented, closing `"""` on
its own line:

```zebra
var html = """
    <html>
        <body>Hello</body>
    </html>
    """
# Result (exact bytes):
# "    <html>\n        <body>Hello</body>\n    </html>\n"
#  ^^^^ 4 spaces preserved — content indentation is NOT dedented
```

**Stripping rules** (applied in this order):
1. Strip the opening `"""` and closing `"""` delimiters.
2. Strip exactly one leading `\n` (the newline immediately after the opening `"""`).
3. Strip trailing spaces and tabs only — the whitespace before the closing `"""`.
   A trailing newline is NOT stripped (only the indent-spaces after it).

**What this means in practice:**

```zebra
var a = """
    line one
    line two
"""
# → "    line one\n    line two\n"
#   Leading 4-space indent preserved; trailing \n kept; no spaces after \n

var b = """
    line one
    line two
    """
# → "    line one\n    line two\n"
#   Same result — trailing "    " (the indent of closing """) is stripped

var c = """line one"""
# → "line one"
```

**What triple-quoted strings can contain:**

| | `"""…"""` |
|---|---|
| Single quotes `'` | ✅ freely |
| Double quotes `"` or `""` | ✅ freely |
| Three consecutive `"""` | ✗ terminates the string |
| `${…}` interpolation | ✗ not available |
| Backslash sequences | treated as literal (e.g. `\n` stays two chars) |
| Multi-line content | ✅ |

> **To get both interpolation and multi-line**, build the string with `+` and
> a regular `"…"` string:
> ```zebra
> var name = "Alice"
> var body = "    <p>Hello, ${name}</p>\n    <p>Welcome.</p>\n"
> ```

---

## 15. Modules and cross-module usage

```zebra
# file: math_utils.zbr
def square(x: int): int
    return x * x

struct Vec2
    var x: float
    var y: float

    def length(): float
        return Math.sqrt(x*x + y*y)
```

```zebra
# file: main.zbr
use math_utils exposing square, Vec2

def main
    var n = square(5)                # direct call
    var v = Vec2(3.0, 4.0)
    print(v.length())
```

```zebra
# Without exposing — qualified access:
use math_utils

def main
    var n = math_utils.square(5)
    var v = math_utils.Vec2(3.0, 4.0)
```

**Cross-module type annotation:**
```zebra
var v: math_utils.Vec2 = math_utils.Vec2(1.0, 2.0)
# OR with exposing:
var v: Vec2 = Vec2(1.0, 2.0)
```

A module may expose a name equal to its own (`use Shade exposing Shade`). A type or
namespace exposed that way is what the name means -- `Shade.dark` is the enum's member --
exactly as `use Lexer` (no `exposing`) means the class `Lexer` when the module declares one.
A function exposed that way is called bare, and `risky.other()` still names the module.

**Subdirectory modules** — a dotted `use` names a file in a subdirectory, relative to
the importing file (or to `--module-path`):

```zebra
# file: main.zbr, beside a directory geo/ holding shapes.zbr
use geo.shapes                       # the file geo/shapes.zbr
use geo.deep.util exposing clamp     # geo/deep/util.zbr

def main
    var a = shapes.area(3, 4)        # the module is called `shapes`: the LAST segment
    var b: shapes.Box = shapes.Box(2, 5)
    shapes.count = shapes.count + 1  # a module's top-level var, read and written through it
```

A module's own `use` lines resolve beside *that* file, so `geo/shapes.zbr` reaches its
sibling `geo/helpers.zbr` with a plain `use helpers`. A module is known by its file name
everywhere after the `use`, so two files with the same name (`a/util.zbr`, `b/util.zbr`)
cannot both be in one program; the second `use` is refused, naming the first.

**In the editor** — `zebra lsp` and `zebra diagnostics` resolve a `use` exactly as the build
does, so a `use` the build cannot resolve is an error there too, at its line. A module that
lives on your build's `--module-path` needs that path given to the editor: `zebra diagnostics
F --module-path DIR`, or the LSP's `initializationOptions` `{"modulePath": "DIR"}` (the VS
Code setting `zebra.modulePath`). Nothing is guessed from the directory.

**Import cycles** — two modules may `use` each other (`a` uses `b`, `b` uses `a`). The
compiler warns, naming the cycle, and builds it. Each module is still ONE instance shared by
every importer, and each of its module-level variables is set before it is first read: a
variable whose initialiser is computed (it calls something, or reads another module) is
initialised on its first use, wherever that comes from. So `b`'s
`var total: int = a.count + 1` sees `a.count` set even though `b` is initialised first.
Initialisers that need each other's values (`a.x = b.y + 1`, `b.y = a.x + 1`) cannot be
ordered; the program stops at start-up with
`error: module initialisation cycle: b.y -> a.x -> b.y` and exit code 1. A class's
computed `static var` follows the same rule (§2.1).

**Partial files** — `Foo.zbr` is the primary; `Foo.json.zbr`, `Foo.ui.zbr`
etc. are partials whose `class Foo` members merge into the primary.

---

## 16. Interfaces and mixins

```zebra
interface Printable
    def show(): str

mixin Describable
    def describe(): str
        return "Describable instance"

class Dog implements Printable adds Describable
    var name: str

    cue init(name: str)
        .name = name

    def show(): str
        return "Dog(${name})"

# `is` check:
if obj is Printable
    print(obj.show())
```

- `implements` declares interface conformance, checked at the declaration (BUG-817): every
  method of the interface and of its super-interfaces must be a method of the type, of a mixin
  it `adds`, or a cue `@derive` writes, with as many parameters, or `-c` refuses it at the
  `implements` entry, naming the member and the interface that requires it. Parameter TYPES
  are still checked only by zig.
- **A struct implements an interface the same way** (`struct Rect implements Shape, Named`),
  and converts at every site a class does. A struct is a value, so the conversion **copies** it
  into a box the interface holds: a method called through the interface changes that box, never
  the variable it came from; two interface values made from one conversion (`var s2: Shape = s`)
  share the box, as two holding one class instance share it; `==` compares the held structs by
  value. `iface is Rect` works; `iface is Rect as r` does not yet, for a class either (BUG-838).
  ```zebra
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

  var r = Rect(2, 3)
  var s: Shape = r      # a copy of r
  s.grow()              # s holds 3x3; r is still 2x3
  ```
- A class instance converts to an interface it implements wherever one is expected -- a
  local, a parameter, a return, a field and its default, an assignment, `List(I).add` --
  and the same holds for the interface held optionally (`var s: Printable? = Dog("rex")`,
  BUG-784). A `Dog?` into a `Printable?` slot is not converted yet (BUG-792).
- `adds Mixin` includes methods from a mixin declaration. A generic class `adds` one the
  same way (`class Box(T) adds Tagged`); each instantiation has its own copy of the state.
  Inside the class's methods a mixin's method is called like one of the class's own: bare
  (`log("x")`), or as `.log("x")` / `this.log("x")` (bare since BUG-921; a mixin from another
  module still needs the `.`).
- **A mixin may keep state.** A `var` in a mixin becomes a field of every class that `adds`
  it, and it is PRIVATE to the mixin: only the mixin's own methods name it (`.label`,
  `this.label`, or a bare `label` the method does not declare itself). The class, and code
  outside it, reach that state through the mixin's methods; naming the field directly is
  refused (`field 'label' belongs to mixin 'Tagged' and is private to it`). A mixin has no
  constructor, so each field needs a default -- except a container, which starts empty:
  ```zebra
  mixin Tagged
      var label: str = "none"
      var history: List(str)

      def tag(t: str)
          .history.add(.label)
          .label = t

      def describe(): str
          return "${.label} after ${.history.count()} tag(s)"

  class Box adds Tagged
      var w: int = 1
  ```
  A mixin's methods are checked once on their own and once as each class that adds them, so
  a method of the host they call resolves, and another mixin's private field does not.
- On `--target v` a class that `adds` a mixin of its own file is written (the mixin's fields
  and methods become members of the class, as above; a mixin's field is in no printed text,
  no `Reflect` list and no key of `Json.parseStrict`, as on the Zig route). A class that adds
  a mixin exposed from another module is refused there by name.
- `is Iface` checks interface conformance.  For a statically-typed value this is
  resolved at compile time (interfaces are structurally verified at `implements`):
  an interface-typed value satisfies its own interface, and a concrete class
  satisfies exactly the interfaces it implements.  (A true runtime test over a
  heterogeneous value is a planned extension.)

---

## 17. Generics

```zebra
class Stack(T)
    var items: List(T)

    cue init()
        items = List(T)()

    def push(item: T)
        .items.add(item)

    def pop(): T?
        if .items.count() == 0
            return nil
        var last = .items.at(.items.count() - 1)
        .items.remove(.items.count() - 1)
        return last

# Constrained generic — T must implement Comparable(T):
class SortedList(T where T implements Comparable(T))
    ...

# Usage:
var s = Stack(int)()
s.push(1)
s.push(2)
var top = s.pop()
```

- Generic class instantiation: `Stack(int)()` — type arg, then constructor args. The type
  argument is not inferred: `Box(41)` for a generic `Box(T)` is refused, naming `Box(int)(...)` (BUG-599).
- The constraint clause is `T where T implements InterfaceName` (full form, not
  the shorthand `T where Comparable`). Enforced at instantiation and at an annotation
  (2026-09-16): `SortedList(Plain)()` is refused unless `Plain implements Comparable(Plain)`,
  and a primitive argument is refused by name.

### Generic functions and methods

A function or method takes its type parameters in a first parameter list, and the caller
passes the type explicitly -- there is no inference from the arguments:

```zebra
def firstItem(T)(items: List(T)): T
    return items.at(0)

class Utils
    static
        def identity(T)(value: T): T
            return value

print(firstItem(int)([9, 8]))          # 9
print(Utils.identity(str)("hi"))       # hi
```

An instance method is the same (`b.wrap(int)(7)`). A type name used without being
declared -- `def total(items: List(T)): int` with no `(T)` -- is refused as
`unknown type 'T'`, with this spelling as the hint (BUG-446).

### Generic interfaces

An interface can take type parameters (2026-09-16); the implementing class passes the
arguments, and every spelling of one instantiation is one type:

```zebra
interface Comparable(T)
    def compareTo(other: T): int

interface Converter(A, B)
    def convert(x: A): B

class Score implements Comparable(Score)
    var value: int
    cue init(v: int)
        value = v
    def compareTo(other: Score): int
        return value - other.value

def bigger(a: Comparable(Score), b: Score): bool
    return a.compareTo(b) > 0

var c: Comparable(Score) = Score(3)
print(c.compareTo(Score(1)))       # 2
```

This is how a class refers to itself in an interface signature (the old `same`
keyword, removed the same day, did this for one case). `implements Comparable` on a
generic interface, or with the wrong number of arguments, is a front-end error naming the
count. A value of type `Comparable(Score)` is typed as the interface: a method it does
not declare is refused (`interface 'Comparable' has no method ...`), and a call through
it has the method's return type -- except a method returning one of the interface's own
type parameters (`def convert(x: A): B`), which is untyped at the call. A generic *class*
may implement a plain or a generic interface (`class Box(T) implements Show,
Comparable(Box(T))`), and its instances coerce to the interface from an identifier, a
constructor, an argument or a return; a generic class type is a reference wherever it is
spelled (`def show(b: Box(int))`), as a named class is. Not yet: an interface extending a
generic one.

---

## 18. Properties

There is no special property / getter syntax in Zebra.  The
`prop` / `get` / `set` / `body` / `post` keywords were removed.

Use ordinary methods for computed state:

```zebra
class Circle
    var radius: float

    def diameter(): float
        return .radius * 2.0

    def area(): float
        return Math.PI * .radius * .radius

# Use:
var c = Circle(5.0)
print(c.radius)                    # field access — no parens
print(c.area())                    # method call — parens required
```

**Field visibility** — use `public` or `private` on fields and methods.
`private` restricts the member to the owning class and excludes it from
cross-module interface tables.  Default (no keyword) is equivalent to `public`.
The class's own methods, its static methods and lambdas inside them may read,
write and call a private member; anything else -- another class, a free
function, another module -- is refused at `-c`, naming the member and the class
(`'balance' is private to Wallet`). This holds for fields and methods alike, in
the declaring module and in every module that `use`s it (BUG-708; before
2026-11-15 a private method was callable anywhere, and a private field was
reachable from another module).

There is no `internal` and no `protected`.  `internal` named a middle level
(hidden cross-module, visible within the module) but the two compilers disagreed
about it and nothing had ever used it; both were removed on 2026-08-29 (BUG-315,
BUG-316) so the names are available to your programs.

There is no `protected`, and there is no class-from-class inheritance for one to
refer to: reuse comes from `adds` (mixins) and `extend`, conformance from
`implements`.  The keyword existed until 2026-08-29, behaved identically to
`private`, and was removed (BUG-315) so the name is available to your programs.

```zebra
class Wallet
    private var balance: float     # only Wallet methods can access this
    public def deposit(n: float)
        .balance = .balance + n
    public def getBalance(): float
        return .balance
```

---

## 19. Lambda / closures

```zebra
# Expression lambda (`def(params) = expr` — there is no `->` arrow form):
var double = def(x: int) = x * 2

# Statement-body lambda:
var consume = def(x: int)
    print("got ${x}")
    log("seen", x)

# Implicit closure capture -- a lambda reads the enclosing function's variables:
var step = 2
var bumpBy = def(x: int): int = x + step     # reads `step`

# ...and SHARES a `var` it writes with the function (test/bug569_shared_written_test.zbr):
var counter = 0
var bump = def()
    counter += 1
bump()
bump()
print(counter)                               # 2
```

- A lambda reads the enclosing function's locals, parameters and loop variables without
  a `capture` block, and **shares** the function's `var` locals with it, as C# does: a
  write through the closure is seen by the function, a write by the function is seen by
  the closure, and every closure that names the variable sees the same one -- also after
  the function returns (a returned closure keeps it alive). A `var` declared inside a
  loop body is one variable per iteration; one declared before the loop is shared by every
  iteration's closures. (BUG-569; `docs/design/closure_capture.md`.)
- Parameters, loop variables and `as` / `catch` bindings are read as a COPY made when the
  closure is created, so a closure made in a loop sees that iteration's value. Changing
  one of them after a closure has read it is refused, with the fix: copy it into a `var`
  first. A class instance or a container is a reference, so a copy shares the object.
- Cost: a shared `var` lives in a heap cell from the program arena -- one small
  allocation each time its declaration runs. A variable no one writes after the closure
  exists is copied and costs nothing.
- Inside a **class** method a lambda reads `this` too (`.count`, `this.name`, `.label()`),
  and may change the object through it: an instance is a reference, so the closure and the
  method share it. Inside a **struct** method that is refused (a struct is a value): bind
  what the closure needs to a local first (`var n = .n`).
- A lambda handed to `sys.go` names what it uses in a `capture` block (§19.1).
- A lambda variable may be REASSIGNED with another lambda of the same signature
  (`h = def(x: int): int = x - k`, or `h = other`, or a function): it is then a function
  value, as if declared `var h: def(int): int`. That needs the signature to be nameable --
  every parameter typed, and a return type (a statement lambda without one is void) --
  otherwise the reassignment is refused with both fixes named. (BUG-629.)
- An explicit `capture` block at the top of a lambda body declares persistent
  per-instance state — see §19.1 below.

### §19.1 `capture` blocks — persistent per-closure state

A `capture` block declares variables that are **private to one closure instance** and
persist across calls.

**Without `capture`:** a lambda is emitted as a plain function pointer (no wrapper struct).
It can reference module-level variables, but has no private persistent state of its own.

**With `capture`:** the lambda is wrapped in an anonymous struct.  Each creation of the
lambda allocates a fresh instance of that struct with its own independent fields.

```zebra
# A closure with its own persistent, mutable state:
var counter = def(): int
    capture
        var count: int = 0
    count += 1
    return count

print(counter())   # → 1
print(counter())   # → 2  (state persists across calls)
print(counter())   # → 3
```

A closure VALUE is a reference to its state, as a C# delegate is (BUG-607): pass
`counter` to a function, store it in a field, or assign it to another local, and every
holder calls the SAME closure -- the count carries on. Each separately-created closure
(each run of the lambda expression, each call of a factory) has its own state. The
binding need not be `var`.

### §19.2 Closure factories — returning a stateful closure

A function may `return` a capture closure — a **closure factory**.  Because a
capture closure is an anonymous struct (not a plain function pointer), the factory
declares its return type as a **function type** — either a named `sig` or the
inline form `def(P): R` (see §19.3).  The compiler hoists the concrete closure
struct to a module-level named type and returns that.

```zebra
def makeCounter(start: int): def(): int   # inline function-type return
    return def(): int
        capture
            var count: int = start   # capture needs an explicit type
        count += 1
        return count

var c = makeCounter(10)
var d = makeCounter(100)
print(c())   # → 11
print(c())   # → 12
print(d())   # → 101   (independent state)
print(c())   # → 13
```

The caller writes `var c = makeCounter(...)` and calls `c()`.  **Captures in a returned closure
need explicit types** — the hoisted struct lives at module scope, so a bare
`@TypeOf(init)` referencing an enclosing-scope name would not resolve.

**How it works:** The `capture` block's variables become fields of an anonymous Zig
struct.  Each call to the factory allocates a fresh instance.  The struct's `call` method
is invoked on each call to the closure.  For a factory, that struct is lifted to a named
`_ZbrClosure_<fn>` type so the function signature can name it.

**Changed state:** a `capture` variable the body changes (`count += 1`, a struct's field
or mutating method) lives in a heap cell that the closure holds a pointer to, so every
copy of the closure shares it and calling the closure never writes the closure itself
(`self: @This()`). A class instance or a container is already a reference and is held
directly.

**Rules:**

- `capture` must be the first statement in the lambda body (before any other code).
- Declarations inside `capture` use the same `var name: Type = init` syntax as regular
  variables.  The initializer runs **once**, when the closure is created.
- Captured variables are mutable: `count += 1` in the example above works.
- Closures with a `capture` block are passed around as values of any `sig` type whose
  signature matches — written inline, bound to a local, or returned from a factory.
  Converting one into a `sig` copies its state to the heap (a `sig` value is a context
  plus a function, §20), so each conversion has its own state, and there is no limit on
  how many exist (until 2026-09-30 a call site held at most 64, BUG-492).
- **GUI use case**: `capture` is the idiomatic way to hold per-widget state in GUI
  callbacks without a global variable:

```zebra
def view(g: Gui, model: Model)
    var click_count = def(): void
        capture
            var clicks: int = 0
        clicks += 1
        print("Clicked ${clicks} times")
    click_count()
    g.text("rendered")
```

### §19.3 Function types — `def(P): R`

A function type may be written inline as `def(ParamTypes): ReturnType`, the
anonymous equivalent of a named `sig` — the SAME type as a `sig` with that signature
(both are the fat pointer `_ZbrFn(fn(P) R)`, §20) — and can
appear anywhere a type is expected — a return annotation, a parameter type, or a
variable type:

```zebra
def add(a: int, b: int): int
    return a + b

def pickOp(useAdd: bool): def(int, int): int   # inline fn-type return
    if useAdd
        return add
    return mul

var op: def(int, int): int = add               # inline fn-type variable
print(op(3, 4))                                 # → 7
```

As a **closure factory's** return type (§19.2), `def(): R` also accepts a returned
capture closure — the compiler hoists the closure struct and returns it.  A named
`sig` and the inline `def(): R` form are interchangeable in that position.

A function type cannot raise. A function that can fail -- declared `throws`, or raising in
its body, or calling a throwing function with `?` -- is refused as a function value, at the
value, with both fixes named: handle the error inside it with a method-level `catch` (§12),
or call it and pass the result. A used module's function is passed qualified, `lib.f`.
(BUG-730, BUG-766.) For the same reason a `?` inside a lambda's body is refused: the error
would propagate out of the lambda. Handle it there (`f(n) catch -1`, or a `catch |e|` on the
call) (BUG-767).

### §19.4 Lambda as a call argument

A statement-body lambda can be passed **directly as a call argument** without first
assigning it to a variable.  The indentation of the lambda body is relative to the
`def` keyword, and the closing `)` of the call sits at the outer indent level:

```zebra
# Single lambda argument — inline sort comparator:
sort(items, def(a: int, b: int): int
    return a - b
)

# Lambda with multiple statements — sort descending:
items.sortBy(def(a: int, b: int): bool
    return a > b
)

# Nested lambdas as call arguments are supported:
result = outer(def()
    inner(def()
        pass
    )
)
```

**Rules:**
- The `def(params)` keyword starts the lambda; its body is the indented block that follows.
- The call's closing `)` must be dedented to the level of the **call site** (not the lambda body).
- Nesting is unlimited — each inner `def(` starts its own indented body.
- On a continuation line of a multi-line call, the body goes one level past **that line**
  (or one level past the statement, the older form; both are accepted):
  ```zebra
  var t = add(first,
      applyTo2(def(x: int): int
          return x * 3
      ))
  ```
- The body's last line cannot also close the call (`return y))`): put the closer on its own
  line.
- Named keyword arguments work the same way: `f(key: def() body )`.

### §19.5 A method as a value — bound to its object

A class's method read without calling it is a function bound to that object: call it later,
store it, pass it, or hand it to `map` / `filter` / `reduce`. It refers to the object, so
calls through it and calls on the object see one state.

```zebra
sig StepFn(n: int): int

class Counter
    var n: int = 0
    def add(k: int): int
        .n += k
        return .n

def apply(f: StepFn, x: int): int
    return f(x)

def main()
    var c = Counter()
    var g = c.add                   # bound -- nothing runs yet
    g(10)
    print(apply(c.add, 5))          # 15: the same counter
    print([1, 2, 3].map(c.add))     # [16, 18, 21]
```

A STRUCT's method binds the struct VARIABLE it is read from, by reference: the variable and
the bound value see each other's changes, and the bound value may outlive the function (the
variable is kept alive for it).

```zebra
sig IntFn(): int

struct P
    var x: int
    def move(): int
        .x += 1
        return .x

def main()
    var p = P(x: 1)
    var f: IntFn = p.move
    f()
    f()
    print(p.x)                      # 3: the calls moved p
    p.x = 10
    print(f())                      # 11: the binding sees the write
```

So the receiver must be a `var` local of the function. A parameter, a loop variable, `this`,
a field (`h.p.move`) or a temporary (`P(x: 1).move`) is refused: copy it into a `var` first,
call the method in place, or make the type a class.

---

## 20. `sig` — function type aliases

`sig` declares a named function type (a fat pointer: context + function). Use it to pass functions and closures as
arguments or store them in variables:

```zebra
sig Comparator(a: int, b: int): int
sig Predicate(item: str): bool
sig Callback()                       # void return — no return type needed

def sort(items: List(int), cmp: Comparator)
    pass

static def ascending(a: int, b: int): int
    return a - b

def main
    var nums = [3, 1, 4, 1, 5]
    sort(nums, ascending)
```

### How sigs work

- `sig` resolves to `pub const Name = _ZbrFn(fn(T1, T2, ...) R)` in Zig (exported as
  `pub` so it can be imported from other modules): a **fat pointer**, a context plus a
  function. Any named function, lambda or `capture` closure converts into one where it
  meets a sig-typed slot — a parameter, a typed variable or field, a `List(Sig)` element,
  a `return`. Two sigs with the same signature are the same type. At most 8 parameters.
- **The signature must match.** A lambda (or bound method) whose arity, parameter types or
  return type differ from the slot's is refused where it meets the slot, naming the
  difference: `a function cannot go into 'o': its parameter 1 is str where int is expected`.
  The same holds for an inline `def(P): R` type (2026-10-26, BUG-630). Parameter NAMES may
  differ; a type the compiler cannot see on either side is not compared.
- **From Zig** (a `zig"..."` block or a host program): call one as `cb.call(args)` and
  build one with the decl literal `.from(f)` (`f` a function, a function pointer, or a
  closure struct). A sig is not a C function pointer and cannot cross an `extern`
  boundary.
- **Cross-module export:** `sig` types declared at module scope are importable with
  `use module exposing SigType`.  A module that consumes a callback type from another
  module does not need to redeclare it:

```zebra
# callbacks.zbr
sig OnReady()
sig OnError(msg: str)

# main.zbr
use callbacks exposing OnReady, OnError
def run(cb: OnReady)
    cb()
```

- **Structural typing:** any `static def` or lambda with a matching parameter list and
  return type is compatible — no explicit `implements` required.
- **Calling through a `sig` variable:**

```zebra
sig Transform(x: int): int

static def double(x: int): int
    return x * 2

static def negate(x: int): int
    return -x

def applyAll(items: List(int), fn: Transform): List(int)
    var out = List(int)()
    for v in items
        out.add(fn(v))    # call through the sig — plain call syntax
    return out

def main
    var ns = [1, 2, 3]
    var doubled = applyAll(ns, double)
    var negated = applyAll(ns, negate)
```

- **Lambda assignment:** a lambda whose signature matches is assignment-compatible with a
  `sig` variable:

```zebra
sig Callback()

var cb: Callback = def()
    print("called")

cb()    # invoke the stored callback
```

- **A list of functions** names its element type with a sig; each element converts,
  and a call through one is typed as the sig's return (2026-10-25, BUG-563). Without
  the annotation the literal is refused -- a lambda's own type has no name to infer:

```zebra
sig Step(x: int): int

var fns: List(Step) = [def(x: int) = x + 1, def(x: int) = x * 10]
var total = fns[0](4) + fns[1](4)    # 45
```

- **`sig` in `class` fields:** you can store callbacks as fields — useful for
  event-driven patterns:

```zebra
class Button
    var onClick: Callback? = nil

    def click()
        if .onClick as cb
            cb()
```

---

## 21. Type checks and unwrapping

```zebra
# Runtime type check (returns bool):
if obj is Dog
    print("is a dog")                  # `obj` is still typed as the original

# Force-unwrap optional:
var x: int? = 42
var y = x!                            # panics if nil

# Combined type check + binding (requires LHS to be optional):
var maybe: Animal? = lookup()
if maybe is Animal as a
    print(a.name)                      # `a: Animal` (non-optional)

# Numeric conversions are methods, not cast operators:
var i = 3
var f = i.toFloat()                   # int → float
var s = i.toString()                  # int → str
```

There is no `expr as T` cast operator in current Zebra.  Where you'd reach for
a cast in another language:
- For optional / union / class **downcasts**, use `if x is T as binding`.
  The `as` here is a binding clause, not a cast expression.
- For **numeric conversions**, use the typed `.toFloat()` / `.toInt()` /
  `.toString()` methods on the source value; `int.toByte()` narrows to a `byte`
  (truncating to the low 8 bits, like `${n:c}`; BUG-431, 2026-09-18). An int
  VALUE flowing into a byte slot without it -- `buf[i] = n`, `var b: byte = n`,
  a byte parameter -- is refused by the checker naming `.toByte()`; a literal or
  arithmetic on literals (`buf[i] = 2`) still folds, as before.
- For the other **sized integers**, convert with the method named for the target:
  `toInt8` `toInt16` `toInt32` `toInt64` `toUint` `toUint8` `toUint16` `toUint32`
  `toUint64`, on any integer (BUG-534). These are CHECKED: a value that does not fit stops
  the program -- `integer conversion out of range: 300 does not fit in byte` -- in
  `--release` too. (`toByte` is the one that truncates.) A named int flowing into a sized
  slot on its own -- `f(text.len)` with a `uint64` parameter, `var x: int32 = n` -- is
  refused naming the conversion; only a widening (`int32` into `int`, `byte` into `uint32`)
  flows by itself. A sized integer converts back with `.toInt()` (checked the same way),
  and has `.toFloat()` / `.toString()`.
  ```zebra
  extern def write_n(p: ^byte, n: uint64): int32
  def send(buf: ^byte, text: str): int
      return write_n(buf, text.len.toUint64()).toInt()
  ```
- For raw bit-pattern conversions, drop into `zig"…"` (§23).

---

## 22. `^T` heap-indirection (recursive types only)

Used to break recursive struct/union cycles — the **only** reason to reach for `^T`.

```zebra
struct Node
    var value: int
    var next:  ^Node?                 # heap-boxed optional pointer

# Construction — boxing is automatic:
var a = Node(1, nil)
var b = Node(2, nil)
a.next = b                            # auto-boxes: allocates *Node, copies b in
```

### Rules

- `^T` in a field type → `*T` in Zig; `^T?` → `?*T`.
- **Auto-boxing:** assigning a value of type `T` to a `^T` field allocates a heap copy
  automatically.  No explicit `new` or `box(…)` call is needed.
- **A `^T` field reads as a value**, so it is copied like one: `b.e = a.e`, `Box(a.e)` and
  `take(a.e)` (a `^Node` parameter) each box a fresh copy, and a later `a.e.v = 5` does not
  show through `b` (BUG-623/624).
- **Transparent in `branch`:** inside a `branch` arm that binds a `^T` union payload, the
  binding has type `T` — the pointer indirection is stripped for you.
- **`^ClassName` is a compile error** — classes already have reference semantics;
  double-boxing is rejected.

### `^T?` fields and nil

```zebra
struct TreeNode
    var value: int
    var left:  ^TreeNode?
    var right: ^TreeNode?

# Inserting a child — auto-boxes:
var root = TreeNode(value: 5, left: nil, right: nil)
var child = TreeNode(value: 3, left: nil, right: nil)
root.left = child                     # allocates *TreeNode, copies child into it

# Nil check:
if root.left as n
    print(n.value)                     # n: TreeNode (deref'd — pointer transparent)
```

### Union with `^T` payload

Union variants carry a **single** payload (`variant: T`), so recursion uses a
single `^Union` payload — a binary node needs a struct/class payload holding
both children rather than two variant fields.

```zebra
union Expr
    num: int
    neg: ^Expr                     # recursive: a single ^Expr child

def eval(e: Expr): int
    branch e
        on Expr.num as n
            return n
        on Expr.neg as inner       # inner: Expr (transparent — ^Expr auto-deref'd)
            return 0 - eval(inner)

var e = Expr.neg(Expr.num(5))      # eval(e) == -5
```

### Iterating `List(^T)`

When a `List` holds `^T` elements, the for-in binding has type `T` (the pointer is
stripped):

```zebra
var nodes: List(^Node) = List(^Node)()
# ... populate
for n in nodes
    print(n.value)    # n: Node (not ^Node)
```

---

## 23. `zig"…"` escape hatch

Inline Zig code, for stdlib wrappers or patterns Zebra doesn't support:

```zebra
def rawMemset(ptr: uint, size: uint)
    zig"@memset(@as([*]u8, @ptrFromInt(ptr))[0..size], 0);"
```

`zig"…"` is **statement-level only** — it cannot declare a top-level symbol.  To
declare a foreign function, use `extern` (next section).

### Naming a Zebra type inside a `zig"…"` literal

Use `${TypeName}` and the compiler substitutes that type's emitted Zig spelling:

```zebra
struct Point
    var x: int = 0
    var y: int = 0

def main()
    var p: Point = zig"${Point}{ .x = 3, .y = 4 }"
    print(p.x + p.y)
```

**Do not write the Zig spelling directly — as of 2026-08-13 it no longer works.** A Zebra
type is emitted under a reserved prefix (`struct Point` becomes `_zbr_ty_Point`), so
`zig"Point{}"` now fails with `use of undeclared identifier 'Point'`. That spelling is
**private and may change again**; because the compiler cannot read inside a `zig"…"`
literal, no tool here can warn you about a hard-coded one. `${Point}` asks instead of
guessing, and it kept working across exactly this change.

The name must be a class, struct, enum, union or type alias visible from the current
module — including one from a `use`d dependency. Anything else is a compile error naming
the word:

```
error: no Zebra type named 'Countr' — '${Countr}' in a zig literal must name a
       class, struct, enum or union in scope
```

`${…}` is only special for type names; every other character in the literal passes
through untouched, so ordinary Zig braces (`.{ .x = 1 }`) need no escaping.

---

## 23a. `extern` — calling C (FFI)

`extern def` declares a function that lives outside Zebra.  It has no body; the
definition comes from a C file you link in.

```zebra
extern def zebra_probe_add3(a: int32, b: int32, c: int32): int32
```

To supply the definition, put a `.c` file beside your source (or in a directory
given as `--module-path`) and `use` it by name.  The compiler discovers it, hands
it to `zig`, and links the result — one command, no build script. A file beside
the source is found first:

```zebra
use cprobe_add3

extern def zebra_probe_add3(a: int32, b: int32, c: int32): int32

def main()
    print(zebra_probe_add3(20, 20, 2))    # 42
```

with `cprobe_add3.c` alongside it:

```c
int zebra_probe_add3(int a, int b, int c) { return a + b + c; }
```

If the C file has a matching `.h`, the header is imported instead and its
symbols are reached through the module name (`cprobe_add3.some_fn(...)`) — no
`extern def` needed for those.

### Linking a prebuilt library

Most real dependencies are not source you can compile — they are a binary
someone else built.  `use` finds those too: put `foo.lib` (or `.a`, `.so`,
`.dylib`) beside your source, or on `--module-path`, and it is linked in.

```zebra
use python311                      # python311.lib beside the source

extern def Py_IsInitialized(): int32
extern def Py_Initialize()

def main()
    print(Py_IsInitialized())      # 0
    Py_Initialize()
    print(Py_IsInitialized())      # 1
```

That is a real, MSVC-built DLL being called from Zebra in one command.  No
calling-convention annotation and no library-name syntax are needed: on x86-64
the C convention is the platform convention.

A source dep wins over a binary one — if both `foo.c` and `foo.lib` exist, the
`.c` is compiled.

### The ABI rule — read this one, it fails silently

**Zebra's `int` is 64-bit; C's `int` is not.**  Declaring a parameter as `int`
against a C `int` is a mismatch that links cleanly and corrupts the call: you
get a green build and a wrong answer.  Use the explicitly-sized types, which
map straight onto the C ones:

| C | Zebra |
|---|---|
| `int` | `int32` |
| `long long` | `int64` |
| `unsigned char` | `uint8` |
| `float` / `double` | `float32` / `float64` |

### Limits

- The C symbol name **is** the Zebra name — there is no renaming, so a symbol
  that is not a legal Zebra identifier cannot be reached.
- **A C string is `^byte`, not `str`.**  Zebra's `str` is a slice (pointer +
  length) and C's `char*` is a bare pointer, so `str` in an `extern` signature is
  *refused* (BUG-269), with a message naming `^byte`.  Convert at the boundary:

  ```zebra
  extern def library_name(): ^byte
  extern def count_vowels(s: ^byte): int32

  # char* -> str: measures up to the NUL; the bytes still belong to C.
  def from_c_string(p: ^byte): str
      return zig"std.mem.span(@as([*:0]const u8, @ptrCast(p)))"

  # str -> char*: a str has no terminator, so append a NUL byte first.
  def to_c_string(s: str): ^byte
      var z = s + "${0:c}"
      return zig"@ptrCast(@constCast(z.ptr))"
  ```

  Use the **expression** form, as above — the value comes back out of the escape
  and Zebra binds it normally.  A local read only inside the escape is counted as
  used, so it needs no dummy reference.

  The *statement* form (`zig"out = …;"`) can assign an existing local: a name the
  escape assigns (`out = …`, `out += …`, `out.f = …`) or takes the address of
  (`&out`) makes the local `var` (BUG-267, 2026-10-28).  Like the read side, the scan
  is textual: it does not skip Zig strings or comments, and an index write
  (`out[i] = …`) does not count.  A `;` is appended unless the escape already ends
  in one or ends in a block (`if (c) { … }`, `while … { … }`, `blk: { … }`) -- BUG-663.
- The library must sit beside the source or on `--module-path`; there is no
  system-library search path and no `-l` flag.
- `extern` applies to `def` only — not to variables, types, or classes.
- No varargs, no struct-by-value across the boundary.

---

## 24. Contracts (`require` / `ensure` / `invariant`)

Contracts are Zebra's identity feature.  They emit runtime checks by default
and can be stripped via `--turbo`.

```zebra
def sqrt(x: float): float
    require
        x >= 0.0                     # pre-condition
    ensure
        result >= 0.0                # post-condition (uses `result` keyword)
        result * result <= x + 1e-9
    if x == 0.0
        return 0.0
    var g = x / 2.0
    while abs(g*g - x) > 1e-9
        g = (g + x/g) / 2.0
    return g
```

- `require` clauses run at function entry; failure panics with a clear message that names
  the clause's place -- `require failed at f.zbr:12: in 'sqrt'` -- as `ensure` and
  `invariant` failures do, and as `assert` does (`assert failed at f.zbr:30: <your message>`
  for `assert c, "msg"`). Every failure kind spells its location ` at <file>:<line>:`, so one
  pattern finds it (2026-10-09).
- `ensure` clauses run at function exit (any successful return path).  The
  `result` keyword inside `ensure` refers to the return value — its type is
  the function's declared return type, so `result.len`, `result.startsWith(…)`,
  etc. all work as expected.
- Both clause lists may contain multiple expressions (one per indented line).
- `ensure` does **not** fire on the error path of a `throws` function — only
  on successful return.

### `old` snapshots in `ensure`

```zebra
class Account
    var balance: int = 0

    def deposit(amount: int)
        ensure
            balance == old balance + amount   # `balance` BEFORE the method ran
        balance = balance + amount
```

`old expr` snapshots `expr` at function entry; the snapshot is referenced by
the post-condition.  It earns its keep on **state the method mutates** — a
field, or anything else whose value at exit differs from its value at entry.

**`old` on a parameter is a compile error, deliberately.**  A parameter cannot
change between entry and exit: Zebra rejects both ways of trying (`n = 999` is
*cannot assign to constant*; `var n = 999` is *shadows function parameter*).  So
`old n` would be exactly `n`, and a post-condition written that way passes under
any implementation of `old` — including a broken one.

```zebra
# error: 'old n' is always equal to 'n' — a parameter cannot change between
#        entry and exit. Use 'old' on state the method mutates (a field), or drop it
def increment(n: int): int
    ensure
        result == old n + 1
    return n + 1
```

This section used to *demonstrate* `old` with exactly that inert example, which
is how the gap was found (BUG-292): the canonical illustration of the feature sat
in the one position where it provably cannot do anything.

### Class invariants

```zebra
class Counter
    var count: int

    cue init()
        count = 0

    invariant
        count >= 0                   # checked at end of init and exit of every public method

    def decrement
        count -= 1
```

The invariant is verified after `cue init` completes and after every public
method returns.  A violation panics with the offending class name + condition.

### `--turbo` flag

`zebra --turbo file.zbr` strips `require` / `ensure` / `invariant` from
codegen, producing release-style binaries with no contract overhead.  Use
during normal development without `--turbo` so contracts catch bugs early.

### On the V route

`zebra --target v` emits the same checks (GH-110): a breached `require`, `ensure` or
`invariant` stops the program with the words the Zig route prints (`require failed at
f.zbr:12: in 'clamp'`), and `--turbo` strips them there too. A clause in a place the route
writes no check for (an interface's method, a def without a body) is refused by name and
nothing is written; a clause is never dropped silently.

---

## 24a. Output claims (`# =>`)

A comment starting `# =>` on the line where a one-argument `print(...)` ends states the
line that print writes. A plain run ignores it. `zebra test f.zbr` and `zebra --claims f.zbr`
check it.

```zebra
def main()
    var text = "Hello"
    print(text.len())   # => 5
    print(text[0])      # => 72
```

- **What is compared:** the printed text without its newline, and the claim. Both are
  trimmed of spaces and tabs at the ends. The check runs every time the print runs, so a
  claim inside a loop is checked on each pass.
- **A failure never stops the program.** It prints, on stderr, when it happens:
  ``claim failed at f.zbr:4: expected `H`, got `72` `` (had line 4 claimed `H`). At the end come
  `claim never reached at f.zbr:L` for each claim the run did not reach, then
  `claims: N checked, H held, F failed, U never reached`. Nothing is printed for a file
  with no claims.
- **`zebra --claims f.zbr`** runs `main`. If a claim failed or was never reached and the
  program would exit 0, the exit is 1; a program that exits with another code keeps it.
  This holds through `sys.exit` too. A file with no `main`, or with no claim to check, is
  refused (exit 2). Claims inside the `test_*` functions the test runner runs are not
  checked here.
- **`zebra test f.zbr`** checks claims in every test, including in helpers a test calls. A
  failed claim fails its test, which runs on to its end; the claim's line is the reason,
  unless the test also failed an `assert` or raised. Claims in `main` are not checked
  under test, and a claim no test reached is listed but does not fail the run.
- **Only the file you run is checked.** Claims in a `use`d module count when that module
  is the file run.
- **Refused at `-c`:** a `# =>` where no print ends (on a print that spans lines, the claim
  goes on its last line), one on a print with more than one argument, and an empty one.
- **Not supported:** `--claims` with `-c`, `--shared`, `--library-mode`, a GUI backend,
  `--single-file` or `--no-runtime-module`.
- **On `--target v`** the checks, the lines and the exit codes are the same. `zebra --claims
  --target v f.zbr` writes the program that checks its claims when it runs, and `zebra test
  --target v f.zbr` the test runner that does; a plain `--target v` writes neither. There a
  `main` that takes parameters is refused under `--claims`. An uncaught error's line is the
  same too (`Error at <file>:<line>: <message>`, since 2026-12-31); the summary follows it.

---

## 25. Reflection (`Reflect.*` and `@reflectable`)

Two tiers are supported:

### Tier 1 — `Reflect.className` / `fieldNames` / `fieldTypes`

Static field/type-name arrays for any class — emitted as `_reflect_<T>_*`
const arrays in `.rodata`.  Linker dead-strips them when unreferenced (zero
cost when unused):

```zebra
class User
    var name: str = ""
    var age:  int = 0

class Main
    static
        def main
            var u = User()
            u.name = "Ada"                     # NB: reference the instance — the
            print(u.name)                      # Reflect calls resolve from its
            print(Reflect.className(u))        # TYPE at comptime, so a value used
            for name in Reflect.fieldNames(u)  # ONLY in Reflect.* reads as an
                print(name)                    # unused local otherwise. "User"; "name","age"
```

The argument is an object of a class, or an interface value, which answers with the
class it holds (GH-163). Anything else -- an `int`, a `str`, a `List`, a struct, an enum,
an optional -- is refused at `-c`, naming the type; `Reflect.hostKind(x)` names the kind
of any value, and an optional object is unwrapped first (`if p as obj`). A generic
instance answers `"unknown"` for now (GH-154).

### Tier 3 — `@reflectable` + `Json.parseStrict(T, src): ?T`

For type-safe JSON deserialization, mark a class `@reflectable` and call
`Json.parseStrict`:

```zebra
@reflectable
class User
    var name: str = ""
    var age:  int = 0
    var rate: float = 0.0
    var ok:   bool = false

class Main
    static
        def main
            var src = "{\"name\":\"Alice\",\"age\":30,\"rate\":1.5,\"ok\":true}"
            if Json.parseStrict(User, src) as u
                print(u.name)                  # "Alice"
            else
                print("parse failed")
```

**Why `@reflectable` is required:** The annotation is an explicit opt-in signal to the
codegen to emit per-field lookup tables (`_reflect_<T>_field_names`,
`_reflect_<T>_field_types`).  Without it the tables are not emitted, keeping binary size
minimal.  A call to `Json.parseStrict(NonAnnotatedClass, …)` is a hard compile-time error
that names the missing annotation.

**Strict semantics:**
- Missing required key → `nil`.
- Type mismatch (`{"age":"30"}`) → `nil`.
- Extra key (`{…,"surprise":1}`) → `nil`.
- Top-level not an object → `nil`.
- Float field accepts integer JSON values (`5` → `5.0`).

**Hard-error gates at codegen time:**
- `Json.parseStrict(NotAClass, …)` →
  `'NotAClass' is not a class declared in this module`.
- `Json.parseStrict(NonReflectable, …)` →
  `Json.parseStrict requires '@reflectable class NonReflectable' — add the annotation to NonReflectable's declaration`.
- Field with non-primitive type (e.g. `var tags: List(int)`) → refused by the checker, so
  by `-c` and the editor too, at the class argument (GH-166; until 1.0 this reached zig as
  "use of undeclared identifier '_json_parse_strict_User'"):
  ``Json.parseStrict on User: field 'tags' is `List(int)`, and the strict parser reads only int, float, bool and str fields -- ...``.
  A `static` field and a field declared without a type are not fields of the object and
  are not read.

**Scope-1 (current):** only `int` / `float` / `bool` / `str`
fields.  `T?`, `List(T)`, sized numerics, and nested `@reflectable` classes are deferred
— attempting to use them gives the hard-error above at compile time.

---

## 26. Key idioms summary

| Pattern              | Zebra                          | Notes                                    |
|----------------------|--------------------------------|------------------------------------------|
| Force-unwrap optional | `x!`                          | panics if nil |
| Nil-coalescing       | `x orelse default`             | also works on error unions               |
| Optional unwrap bind | `if x as n`                    | `n: T` when `x: T?`                      |
| Type-check + bind    | `if obj is Dog as d`           | combined `is` + `as`                     |
| Substring test       | `"needle" in str`              | preferred over `.contains`               |
| Optional chain       | `obj?.field`                   | propagates nil                           |
| Error propagation    | `expr?`                        | explicit in cross-module / local-var calls |
| Error propagation    | `expr?`                        | explicit everywhere (implicit auto-try is a compile error) |
| Struct update copy   | `this except field = val`      | `this` (no dot) = the whole value        |
| Class downcast       | `if x is Dog as d`             | requires `x: Dog?`; binds `d: Dog`        |
| Int-to-float         | `x.toFloat()`                  | explicit conversion (to `float`/f64)     |
| Narrow to f32        | `x.toFloat32()`                | `float`/int/`str` → `float32` (feeds `f32x8` lanes) |
| Float-to-int         | `x.toInt()`                    | explicit conversion (drops fraction); NaN or a value outside the int range traps: `float conversion out of range: nan does not fit in int` (GH-75) |
| Number-to-string     | `x.toString()`                 | on int/float/bool; or `"${x}"` interp    |
| String-to-number     | `s.toInt()` / `s.toFloat()`    | 0 on bad input; `tryInt`/`tryFloat` to detect |
| Divide integers      | `int` division (truncates toward zero) | `%` — remainder, sign of the DIVIDEND |
| Field access (self)  | `.field`                       | leading-dot shorthand; shadow-resilient  |

> **`/` and `%` both truncate toward zero, and the division identity holds.**
> `-7 / 2` is `-3`, `-7 % 2` is `-1`, `7 % -2` is `1`, and
> **`(a/b)*b + (a%b) == a`** is true for every pair. This matches C, Zig, Java and Go;
> it is *not* Python's convention (Python floors, giving `-4` and `1`). Until
> 2026-07-31 `%` floored while `/` truncated, so the identity was false for negatives
> — BUG-236.

---

## 27. Common gotchas

1. **`else` + `pass` must be on separate lines:**
   ```zebra
   # WRONG:
   else pass
   # RIGHT:
   else
       pass
   ```

2. **`if` inline form requires a colon — the colon is not optional:**
   ```zebra
   # WRONG (no colon):
   if x > 0 return x
   # RIGHT (block form):
   if x > 0
       return x
   # RIGHT (inline form — colon required):
   if x > 0: return x
   ```

3. **Multi-line `use` — all names must be on one line (no continuation):**
   ```zebra
   use ast exposing Decl, DeclEnum, DeclUnion, DeclStruct, TypeRef
   ```

4. **Method-body locals: `List(T)()` required — call the constructor:**
   ```zebra
   def foo()
       var items = List(int)()       # correct — init required for locals
       var items: List(int)          # ERROR — collection locals must be initialized
   ```

5. **Struct/class FIELD declarations use `var x: List(T)` (no init) — init goes in `cue init`:**
   ```zebra
   class Foo
       var items: List(int)          # field declaration, no init here
       cue init()
           items = List(int)()       # init here

   struct Bar
       var parts: List(str)
       cue init(parts: List(str))
           .parts = parts             # leading-dot shorthand
   ```
   The rule: `var X = List(T)()` is for **method bodies**.
   `var X: List(T)` is for **field declarations**.

6. **`StringBuilder` field → use `= StringBuilder()` in `cue init`.**
   The compiler special-cases `StringBuilder()` to allocate an empty builder
   (`_zbr_new(_ZbrList(u8))`).

7. **Method chaining on struct temporaries** works in `var`-init, `return`,
   and assignment positions (auto-materialised).  Expression-position chains
   (call args, compound expressions) still need a manual temp:
   ```zebra
   # OK — var init:
   var c = makeConfig().indented().withOwner("Foo")
   # OK — return:
   return makeConfig().indented()
   # NEEDS TEMP — call argument position:
   var c0 = makeConfig().indented()
   process(c0.withOwner("Foo"))
   ```

8. **`print` is a function:** `print("hello")` — the bare `print "hello"` statement
   form was removed (§28). Multiple arguments are printed space-separated:
   `print("a", b, "c")` → `a b c`.

9. **Keyword escaping** — Zig keywords used as Zebra field names get a
   trailing-underscore convention: `type_`, `void_`.

10. **`cue init` with explicit params needs `.field` when param shadows field:**
    ```zebra
    cue init(x: int, y: int)
        .x = x                       # leading-dot shorthand: param `x` shadows field `x`
        .y = y
    ```
    Bare `x = x` would be self-assignment of the parameter; `.x = x` reaches the field.

11. **`for-else` on HashMap / string-split / chars iterators:** the `else` block
    is silently dropped (deferred work).  Only list `.items` iteration is fully
    supported.

12. **`allocate` block — strings/slices allocated inside a scoped block do NOT survive it:**
    ```zebra
    allocate Arena()
        var src = File.read("data.txt")
        var words = src.split(" ")
        process(words)
    # src and words are gone here — the sub-arena was freed
    ```
    Copy values you need to survive using assignment to outer variables
    (string concat, List addition, etc. all allocate into the outer arena):
    ```zebra
    var summary = ""
    allocate Arena()
        var src = File.read("data.txt")
        summary = summarise(src)     # copies result into outer arena
    print(summary)                    # safe
    ```
    The old `arena { }` keyword is removed.  Use `allocate Arena()` instead
    (the compiler will print a helpful error if you use the old form).

13. **CRLF line endings crash the tokenizer.**  `.zbr` files must use LF only.
    A `\r` produces `unexpected '\r' (CRLF line endings — convert to LF)`.

---

## 28. Memory model and `allocate` blocks

Zebra uses a single program-wide `ArenaAllocator`.  All allocations (strings,
lists, class instances) live until program exit.  You never free individual
values; the arena cleans up everything at once.  This makes memory management
invisible for typical programs.

`sys.memStats()` reports the arena's current footprint (`.arenaBytes`, the
high-water mark for the main allocator) — handy for a bytes-per-frame delta:
`var a = sys.memStats().arenaBytes; …; print(sys.memStats().arenaBytes - a)`.

### Where the memory goes: `--census` (2026-10-23)

```bash
zebra --census prog.zbr                      # run, then print the census on stderr
ZEBRA_CENSUS_OUT=out.json zebra --census prog.zbr
```

With `--census` every allocation is counted under the source line that made it and the
function that allocated, and the program prints a report on stderr at exit (including
`sys.exit`) and writes `zebra-census.json`:

```
── Allocation census (--census) ─────────────────────────────────
  allocations 1369, 0.06 MB requested; 30 frees, 0.05 MB handed back; live 0.01 MB (peak 0.02 MB)
  interned strings: 301 (0.00 MB, outside the counts above)
  program arena holds 0.05 MB from the OS; 0.04 MB of it is not live (outgrown buffers and frees an arena cannot honour)
  NOT counted: the runtime's page-allocator escape hatches (JSON values, raise messages, HTTP buffers, pool headers), nor the census's own tables (~0.09 MB)
  kept (still live now, charged to the site that allocated or last resized each block): 1139 blocks, 0.01 MB
  blocks the census never saw allocated: 0 frees, 0 resizes (expected when the census was installed after the program started -- ...)
  frees or resizes with a length other than the one allocated: 0
  21 sites; top by bytes requested:
    site                         kind                                             allocs      requested           kept
    helper.zbr:6                 _zbr_fn_build_list (via ensureTotalCapacityPrecise)   8   0.019 MB       0.007 MB
    main.zbr:29                  _str_concat (via concatMaybeSentinel)           200       0.001 MB       0.001 MB
  top by bytes kept (16 of 21 sites hold anything):
    ...
```

- **The line** is the statement running when the allocation happened. A call does not
  move it: an allocation after `f()` returns is charged to the caller's line, not to
  `f`'s last one. Module-variable initialisers are charged to `<init>`.
- **The kind** is the first allocating function outside Zig's standard library -- a
  runtime helper (`_str_concat`), a constructor (`Point.init`), or your own function --
  and `via` names the std function underneath (`ensureTotalCapacity` is a List or map
  growing). Kinds come from the binary's debug info, so a `--census` build always takes
  the LLVM backend; with `--release` they print as `?0x<address>`.
- **The arena line** is the gap between what the arena holds from the OS and what is
  live: memory a freeing allocator would have returned.
- Inside a scoped `allocate` block the block's allocator is counted too, and released in
  one step when the block ends.
- **Kept** (2026-11-04) is what is still live at the report, charged to the site that
  allocated each block -- or last RESIZED it: a resize moves the whole block, so a List that
  grows at line 40 keeps its whole buffer there, and a site's kept can exceed what it
  requested. A freed or outgrown buffer leaves its row; a scoped block's release credits
  everything it held. The second ranking, by bytes kept, is what a leak or a cache looks like.
  `allocs` counts allocations only; a resize adds bytes, not an allocation.
- **Blocks the census never saw** are frees and resizes of memory allocated before the
  census was installed. A program's own `--census` run reports 0; a host that installs the
  census mid-run (the GameEngine's `--census-at`) will see many, and they are expected. A
  length mismatch (a free claiming a different size than was allocated) should always be 0.
- Tracking kept costs a pointer-map entry per LIVE block (about 54 bytes, page memory, shown
  as "the census's own tables") and roughly 2 us of CPU per allocation in the Debug build a
  census uses (measured: 0.39 us an allocation without the census, 1.37 before kept, 3.44 with
  it, on a loop that only allocates). An arena program that never frees is the worst case: 800k
  live strings of 5 MB needed 43 MB of tables. A program that frees keeps the map to what is live.

`sys.memStats()` gains `.censusOn`, `.allocations`, `.allocBytes` and `.liveBytes`; the
three counts are `-1` (not measured) unless the program was built with `--census`.
`--census` needs the default runtime-module shape: it is refused with
`--no-runtime-module`, `--target node-addon` and `--target v`. A `--library-mode` host
can call `_zbr_cens_flush()` whenever it wants a report.

**A window instead of the whole run: `--census=host`** (BUG-677, 2026-11-05). The census is
compiled in but the entry prologue does not install it: the program, or the host embedding
a `--library-mode` build, calls `_zbr_cens_install()` when the window should open, and the
report counts only what comes after. Such a library's `main` writes no report when it
returns (that is before a host's window opens); the host calls `_zbr_cens_flush()`. A
`--census=host` build that is never installed says so at its report -- "never installed",
no `zebra-census.json` -- so no report is never mistaken for an empty one. A second
`_zbr_cens_install()` changes nothing, and says so once, naming who installed first. Any
other `--census=VALUE` is refused.

**Freeing a replaced container at a frame boundary: `_zbr_free_at_sweep` / `_zbr_sweep`**
(runtime functions, 2026-11-07, for the GameEngine). A module list rebuilt in a `release`
path -- build `keep`, then `_doors = keep` -- leaves the old list unfreed, and it cannot be
freed on the spot because the loop that caused the release may still be walking it. Queue it,
and let the host free the queue where no walk can be in progress:

```zebra
def release(obj: Door)
    var keep = List(Door)()
    for d in _doors
        if d != obj
            keep.add(d)
    var old = _doors
    zig"_zbr_free_at_sweep(old)"      # pass a LOCAL: a module var's emitted name is not its Zebra name
    _doors = keep
```

The host (or the program) calls `_zbr_sweep()` at the frame boundary -- `zig"_zbr_sweep()"`
from Zebra, `rt._zbr_sweep()` from a Zig host. Shallow: the container's header and storage
are freed, never its elements. **It is a promise nothing checks:** containers are
references, so if anything else still holds the old list -- another variable or field, a
closure that captured it, a caller it was returned to -- that holder reads freed memory after
the sweep. The sweep covers exactly one alias, a walk that ends before the frame boundary.
Queuing the same container twice frees it once; queuing inside an `allocate` block is refused
by name (the block's arena would free it too); a queue never swept just keeps its
containers. `_zbr_sweep_pending()` counts what is queued, and a `--census` report prints
pending / freed / sweeps. Deliberately not a language method: the `zig"..."` call sites are a
grep-able list of where a program relies on this contract. Under counted containers (the
memory model's direction) the same call becomes a check that nothing else held the container.
On `--target v` the three calls (`_zbr_free_at_sweep(<local>)`, `_zbr_sweep()`, and
`_zbr_sweep_pending()` bare or as `@as(i64, @intCast(...))`) map to no-ops and `0`: V's
runtime is collected.

### Recycling churny objects: `ObjectPool(T)`

For a high-churn workload (bullets, particles) where the arena would otherwise
grow without bound, `ObjectPool(T)` recycles a fixed set of objects instead of
allocating fresh ones:

```zebra
var pool = ObjectPool(Bullet)(1024)   # pre-allocates 1024 Bullets
if pool.take() as b                    # ^Bullet?, nil when the pool is exhausted
    b.x = spawn_x                       # objects are RECYCLED — reset fields on take
    b.y = spawn_y
    # ... use b for a while ...
    pool.give(b)                        # return it; the slot is free again
var live = pool.inUse()                 # how many are currently checked out
```

`take()` returns nil when all objects are checked out (bounded — never grows).
`give(x)` is contract-guarded: giving an object twice, or one not owned by the
pool, panics. Taken objects keep their previous field values, so re-initialize
on `take`. Pooling only makes sense for class objects.

On `--target v` the pool is the same in everything a program may rely on: the same
three calls, the same two panics in the same words. A FRESH instance differs: it is
zeroed memory there and unset memory on the Zig route, and the pool runs no `cue init`
on either, so set a field before reading it. `ObjectPool(Bullet)` may be written as
a type -- a field, a parameter, a return type, a typed local, a `List` element (GH-188).
On `--target v` all five print what the Zig route prints.

### When you need bounded-scope memory: `allocate`

The `allocate <expr>` block redirects `_allocator` to any `AllocatorSource`-
compatible value for the duration of a lexical scope.  On exit the allocator
is cleaned up (if scoped) and `_allocator` reverts to the parent.

```zebra
allocate Arena()
    var src = File.read("big_file.txt")
    var parsed = parse(src)
    result = extract_summary(parsed)  # copies into parent arena
# big_file.txt buffer + all parse temporaries freed here
```

**Named allocator wrappers** (all implement `AllocatorSource`):

| Name | Zig backing | Scoped? | Notes |
|------|-------------|---------|-------|
| `Arena()` | `std.heap.ArenaAllocator` | ✓ | general sub-arena; most common choice |
| `Debug()` | scoped arena + stats observer | ✓ | frees on exit like `Arena()`; **prints allocation count / bytes / peak-live at block exit** |
| `Page()` | `std.heap.page_allocator` | ✗ | singleton; no cleanup needed |
| `Smp()` | `std.heap.smp_allocator` | ✗ | thread-safe singleton; no cleanup |
| `C()` | `std.heap.c_allocator` | ✗ | libc malloc/free; no cleanup |
| `FixedBuffer(buf)` | `std.heap.FixedBufferAllocator` | ✓ | `buf` is a `[]byte` |
| `ThreadSafe(inner)` | `std.heap.ThreadSafeAllocator` | ✓ | wraps another `AllocatorSource` |
| `Pool(T)()` | `std.heap.MemoryPool(T)` | ✓ | single-type pool |
| `StackFallback(N)()` | `std.heap.stackFallback(N, _allocator)` | ✓ | stack-first, spills to parent |

You can also pass any class that implements `AllocatorSource` (`def allocator(): Allocator` + `def deinit()`).

Typical uses:
- **Large file processing in a loop** — `allocate Arena()` each iteration to discard
  temporaries before reading the next file. Only what is allocated INSIDE the block is
  freed: a line read in the loop header (`while var line = sys.readLine(), ...`) lives in
  the program's memory, so a 100 MB file still costs ~250 MB for its lines (measured; the
  body's work on top of that is freed per iteration). Keep what you need with `<<-`.
- **Allocation profiling during development** — swap in `allocate Debug()` to
  print how many allocations a block made, the cumulative bytes requested, and
  the peak simultaneously-live bytes (to stderr, at block exit).  It behaves
  like `Arena()` otherwise (scoped; frees on exit).  Example line:
  `[allocate Debug] 5 allocations, 1929 bytes requested, 1776 bytes peak live`.
- **Stack-local scratch** — `allocate StackFallback(4096)()` avoids heap for small work.
- **Any batch operation** where you want to bound peak memory usage.

### What does NOT survive a scoped `allocate` block

Any `str`, `List`, or class instance allocated inside a scoped block is freed when
the block exits.  If you store a reference to it in an outer variable, that
reference becomes dangling.

```zebra
# Safe pattern:
var name = ""
allocate Arena()
    var src = File.read("config.txt")
    name = parse_name(src)            # _str_concat call copies into outer arena

# Unsafe — DO NOT DO THIS:
var ptr_into_block: str
allocate Arena()
    var src = File.read("config.txt")
    ptr_into_block = src              # WRONG: src freed when block exits
print(ptr_into_block)                  # dangling slice — undefined behaviour
```

Non-scoped wrappers (`Page()`, `Smp()`, `C()`) do not free on exit, so values
allocated inside survive naturally; `<<-` degenerates to plain assignment for these.

### `<<-` copy-out operator

The `<<-` operator deep-copies a value from the inner allocator into the parent
allocator and assigns it to an outer variable — surviving the block's deinit:

```zebra
var result: str = ""
allocate Arena()
    var src = File.read("big_file.txt")
    var summary = process(src)
    result <<- summary           # deep-copies 'summary' into the parent allocator
# src + all temporaries freed here; 'result' is safe

# Outside any allocate block: <<- is a plain assignment (no copy needed)
var x: str = ""
x <<- "hello"                    # equivalent to x = "hello"

# List copy-out
var words: List(str) = List()
allocate Arena()
    var inner: List(str) = List()
    inner.add("hello")
    inner.add("world")
    words <<- inner              # deep-copies all elements into the parent allocator

# Class instance copy-out (including recursive ^T? fields)
var head: ^Node? = nil
allocate Arena()
    var n = Node("a", Node("b", nil))
    head <<- n                   # recursively copies the entire linked list
```

- **`str`:** duplicated into the parent allocator via `alloc.dupe`.
- **`List(T)`:** a new ArrayList is allocated in the parent; each element is deep-copied.
- **Class/struct:** each field is recursively deep-copied (handles `^T?` linked lists).
- **Primitives (`int`, `float`, `bool`, `char`):** plain assignment — no heap involved.
- **`HashMap`:** not supported — `HashMap` copy-out is a compile error. Iterate and rebuild manually.
- **Outside a scoped block (or with a non-scoped wrapper):** plain assignment.
- **`--target v`:** the same deep copy, made by a copier the emitter writes per type. A union, an interface and a value whose type the emitter cannot name (a closure's result) are refused by name there, as a `HashMap` is; bind the value to a typed local first, or build it outside the block.

### Why individual `free` calls are absent

Unlike Zig or C, Zebra never emits `defer allocator.free(x)` for local string
variables.  With `ArenaAllocator`, individual frees are either a no-op (middle
of the arena) or dangerous (last allocation — Zig 0.15 rewinds the bump
pointer, corrupting any sub-slice still in use).  `allocate Arena()` is the
correct, safe mechanism for bounded reclaim.

---

## 29. Build and run

### Compiler subcommands

```bash
zebra file.zbr                        # compile and run (default backend)
zebra repl                            # interactive REPL
zebra test file.zbr                   # run test suite (see §33)
zebra build                           # project build system (see below)
zebra check file.zbr                  # dead-code analysis
zebra debug file.zbr                  # launch with LLDB-DAP debugger
zebra --emit-zig file.zbr             # emit Zig source without running
zebra --emit-exe=app file.zbr         # build once, keep the executable, do not run it
zebra --turbo file.zbr                # strip contract checks (faster)
zebra --gui-backend=libui_ng f.zbr    # GUI with native OS controls
zebra --print-signatures file.zbr     # check, then print the functions' signatures as JSON
```

`--print-signatures` is for tools that would otherwise scrape `def` lines. It checks
exactly what `-c` checks, codegen's refusals included. A file `-c` refuses prints its
diagnostics and no JSON (exit 1); one it accepts prints a single object:
`{"zebra_signatures": 1, "file", "functions", "types", "aliases", "not_listed"}`.

- **`functions`:** each top-level `def` (`kind` `"fn"`), each class or struct method
  (`"method"`, `"static"`), each `cue init` (`"init"`), and the methods of a mixin or an
  `extend` (`"mixin"`, `"extend"`), and the functions of a namespace (`"namespace"`). Each
  entry carries `name`, `owner`, `cue`, `line`, `type_params`, `owner_type_params` (a generic
  class's, which its methods' types may name), `params` (`name`, `type`, `variadic`,
  `default`), `returns`, `throws`, the `requires` / `ensures` / `invariants` counts,
  `private`, `static` and `test`. An operator cue is listed under the name the source wrote
  (`plus`), not the one it is built under.
- **`types`:** each class, struct, enum, union and interface, with what a tool needs to
  build a value of it: `kind`, `line`, `type_params`, `inits` (the type's own `cue init`s,
  whose parameters are under `functions`), `mixins`, `fields` (the instance fields in
  order, each with `name`, `type` and whether it has a `default`), and `members` (an enum's
  members, a union's variants).
- **Type spellings** follow the source: `int?`, `List(str)`, `def(int): str`.
- **`null` means unknown:** a missing annotation is `null`, and so is a line the compiler
  did not record (a `cue init` or a type alias, today). It is never a guessed type or a 0.
- **`not_listed`** names the declaration kinds PRESENT in this file that this version
  leaves out (a `sig` type), so silence about them is not read as absence.
- **Scope:** only the root file is listed, not the modules it `use`s.
- **Alone:** combined with a flag or subcommand that picks another output (`--target`,
  `--emit-zig`, `--emit-exe`, `test`, `diagnostics`, ...) it is refused by name, rather than
  one of the two being ignored. Flags that shape the check (`--strict`, `--module-path`) stay.

### From the repository

```bash
# From repo root:
zig build run -- path/to/file.zbr            # compile and run
zig build test                                # run test suite
zig-out/bin/zebra.exe --emit-zig file.zbr     # selfhost compiler — Zig source to stdout
zig-out/bin/zebra-bootstrap.exe --emit-zig f  # Zig-implemented compiler (escape hatch)
zig build update-selfhost                     # regenerate selfhost/*.zig from *.zbr
```

The compiler resolves `use module_name` by looking for `module_name.zbr` in
the same directory as the input file, then in `selfhost/`, `test/`, and
stdlib paths.

### `zebra build` — project build system

Place a `build.zbr` file in your project root and run `zebra build`.
The `Build` module is a built-in; no `use` import is needed.

```python
def main()
    var b = Build.new()

    # exe(name, entry_source) → BuildTarget
    var app = b.exe("myapp", "src/main.zbr")
    # app.platform("x86_64-linux")    # not applied yet: `zebra build` refuses it (no cross-compiling)
    # app.option("optimize", "Debug")  # not applied yet: refused -- use `zebra build --release`

    # lib(name, entry_source) → BuildTarget
    var lib = b.lib("mylib", "src/lib.zbr")

    # linkLib(other: BuildTarget) — record a dependency edge
    app.linkLib(lib)

    # b.dependency(name, version) — post-1.0 package manager stub (no-op now)
    b.dependency("some-pkg", "0.1.0")

    # b.run() — build every exe target (zebra --emit-exe)
    b.run()
```

**Declarative style (recommended):** omit the `b.run()` call entirely.
`zebra build` automatically calls it after `main()` returns — the same pattern
as Zig's own `build.zig`.  Calling `b.run()` explicitly still works (imperative
style); the auto-run is a no-op if the explicit call already ran.

```python
def main()
    var b = Build.new()
    b.exe("myapp", "src/main.zbr")
    # no b.run() needed — zebra build calls it automatically
```

**How `b.run()` works:** for each `exe` target it runs
`zebra --emit-exe=zig-out/bin/<name> <entry>` -- the same compile-and-link a run uses (C
sources and prebuilt libraries a module `use`s, SQLite when the program opens a database,
libc), so a program that runs builds too (BUG-720). On Windows the file is
`zig-out/bin/<name>.exe`. `zebra build --release` (and `--turbo`, `--cpu=`,
`--single-threaded`) applies to every target. `.option(...)` and `.platform(...)` are not
applied yet, so `zebra build` refuses a target that sets either, naming it, before it builds
anything (GH-167: it used to build such a target for this machine in Debug and report
success). `lib` and `test_` targets are stubs that print a "not yet implemented"
message.

**One program, no build file:** `zebra --emit-exe=PATH file.zbr` builds it once and keeps the
executable at PATH without running it, with the same flags as a run (`--release` for an
optimised one). On Windows `.exe` is added when PATH has no extension; the line `wrote PATH`
names the file. A directory that does not exist, or a PATH that is a directory, is refused by
name. The executable needs nothing beside it -- SQLite and the runtime are linked in. On
Windows a build that goes through LLVM -- `--release`, or one that compiles C, such as a program
using SQLite -- also writes a `.pdb` of the same name (debug symbols for a debugger) next to it;
the program runs without it.

**BuildTarget chain methods** all return `self`, so they can be chained:

```python
b.exe("app", "src/main.zbr").linkLib(b.lib("core", "src/core.zbr"))
```

| Method | Effect |
|---|---|
| `b.exe(name, entry)` | Add an executable target |
| `b.lib(name, entry)` | Add a library target (stub) |
| `b.run()` | Compile all registered targets |
| `target.platform(str)` | Not applied yet: `zebra build` refuses it by name (no cross-compiling) |
| `target.option(key, val)` | Not applied yet: refused by name; `zebra build --release` for an optimised build |
| `target.linkLib(other)` | Record a lib dependency edge |
| `b.dependency(name, ver)` | Stub for future package manager |
| `b.requires(range)` | Refuse to build under a compiler outside `range` (see below) |

**`b.requires("^1.0")` — the version a project was tested against.** The compiler that
compiles `build.zbr` checks its own version against the literal range *in the front end*
(so `zebra -c build.zbr` sees it and no build program ever runs under the wrong compiler)
and refuses by name: `` this project requires Zebra ^1.0 but this compiler is 0.9.0 -- run
`zebra up` ``. Ranges: `^X.Y[.Z]` same major, at least X.Y.Z (major 0: same minor);
`~X.Y[.Z]` same major.minor; `>=X.Y[.Z]`; `X.Y[.Z]` exact. A prerelease tag on the
installed compiler is ignored (0.9.0-rc2 satisfies `^0.9`). The argument must be a string
literal.

### `zebra repl` — interactive REPL

Launch with `zebra repl`.  Enter Zebra statements and expressions one at a time.
Multi-line input is supported.

```
$ zebra repl
Zebra REPL 0.15 — type :help for commands
>>> var x = 10 + 5
>>> print x
15
>>> def double(n: int): int
...     return n * 2
>>> double(x)
30
```

**REPL commands** (prefix with `:`):

| Command | Action |
|---------|--------|
| `:help` | Print list of REPL commands |
| `:clear` | Clear the accumulated history (start fresh) |
| `:history` | Show all statements entered in this session |
| `:load <file>` | Load and run a `.zbr` file into the REPL environment |
| `:save <file>` | Save the current session history to a file |
| `:exit` / Ctrl-D | Exit the REPL |

**Multi-line input:** If a line ends with an indent (i.e. starts a block), the REPL
shows `...` and waits for the block body.  Complete the block with a blank line or
a dedented line to execute.

**Accumulation model:** Each input is appended to the session. Redefining a function
or variable runs the re-defined version but does not remove the old one from history
(`:clear` resets everything).

### `zebra check` — dead-code analysis

`zebra check file.zbr` reports:
- **Unused union arms** — union variants never matched in any `branch` expression.
- **Unreachable functions** — top-level `def` declarations never called anywhere in
  the module graph.

```bash
zebra check selfhost/codegen.zbr
# → warning: union arm 'Type_.str_slice' never matched
# → warning: def 'genDebugPrint' never called
```

Output goes to stdout, one warning per line.  Exit code 0 = no warnings.

### `zebra debug` — DAP integration

`zebra debug file.zbr` compiles the program and launches it under `lldb-dap`, exposing
the Debug Adapter Protocol on its own stdio (native since 2026-09-07; the `--listen PORT`
TCP mode was retired with the bootstrap on 2026-09-15).  IDE clients (VS Code, ZebraIDE)
drive that stdio for breakpoints, stepping, and variable inspection.

What a client sends, as `zebra-ide/src/dap.zbr` does it (2026-09-07): <!-- doc-lint-ok: a path in the zebra-ide repo, not this one --> `initialize` →
`launch{program}` where `program` is the exe `zig build-exe` wrote to the **current
directory** (`<stem>` / `<stem>.exe`) → `setBreakpoints{source.path: the .zbr,
breakpoints:[{line}]}` → `configurationDone` → `stopped` event → `stackTrace` (frames
come back with the `.zbr` path and line) → `next`/`continue`… → `disconnect`. The
`setBreakpoints` *response* still names the `.zig`; only `stackTrace` is remapped back.
lldb has no Zig language plugin, so the Locals scope is empty (Globals and Registers
work). Headless control: `zebra src/dap_client_test.zbr` in zebra-ide. <!-- doc-lint-ok: a path in the zebra-ide repo, not this one -->

See `docs/DEBUGGING.md` for:
- VS Code launch configuration
- ZebraIDE's built-in Debug button
- driving the relay from a custom IDE (stdio)
- LLDB-DAP discovery / `LLDB_DISABLE_PYTHON` workarounds

### Error reporting

The compiler reports **all parse errors** in a file, not just the first.
After a parse failure it advances to the next top-level declaration (at
column 0: `class`, `struct`, `def`, `use`, `namespace`, etc.) and
continues parsing.  All accumulated errors are printed together so you
can fix a whole file in one pass.

Type-checker and resolver errors are also collected across the file.
`zebra typecheck-merge` (the merge-safety subcommand) surfaces TC errors
from both compilers in a structured format.

### Compiler flags reference

| Flag | Effect |
|------|--------|
| `--emit-zig` | Write Zig source to stdout instead of compiling |
| `--emit-exe=PATH` | Build the executable at PATH and do not run it (`.exe` added on Windows when PATH has no extension) |
| `--output-dir DIR` | Write generated Zig files to `DIR/` |
| `--turbo` | Strip all contract checks (`require`/`ensure`/`invariant`) |
| `--cpu=VALUE` | Pass `-mcpu=VALUE` to Zig (e.g. `native`, `x86_64+avx2`) — see §32 |
| `--gui-backend=libui_ng` | Use native OS controls |
| `--gui-backend=tui` | Refused on Zig 0.17: the terminal backend's zigzag dependency does not support it yet |

---

## 30. GUI programming

Zebra has a built-in GUI API with an **MVU (Model-View-Update)** architecture.
One backend is available: native OS controls via **libui-ng**. The terminal UI backend
(**ZigZag TUI**) is unavailable on Zig 0.17 -- zigzag has no 0.17 support yet -- and
`--gui-backend=tui` is refused with that reason; it returns when zigzag moves. (A third, Dear ImGui via OpenGL/GLFW, was removed on
2026-08-29 -- see NEXT_STEPS "RETIRE THE IMGUI GUI BACKEND".)

### Running a GUI program

```bash
zebra --gui-backend=libui_ng myapp.zbr  # Native OS controls (Win32/GTK3/Cocoa) — recommended
zebra myapp.zbr                         # Default: stub backend (prints to stderr, for tests)
```

The compiler auto-scaffolds a `zig build` project next to the generated `.zig`
file (e.g. `myapp_gui_libui_ng/`, `myapp_gui_tui/`, `myapp_gui/`) and invokes
`zig build run`.  The project directory is reused on subsequent runs.

**libui-ng backend notes:**
- Native controls: Win32 on Windows, GTK3 on Linux, Cocoa on macOS.
- Retained-mode internally: each render's widgets are matched by key against the
  existing native tree, so conditional layout works -- widgets can appear, disappear and
  move between renders (the old "fixed on frame 0, order must be stable" rule was removed
  2026-09-17).
- `sameLine()`, `spacing()`, `indent()`, `textColored()`'s colour and the style
  setters are cosmetic no-ops (use `beginHBox` for horizontal layout). Tables and
  trees work (§30 table).
- Low-level draw calls (`ll.*`) are no-ops.

**TUI backend notes:**
- Renders in the terminal using ANSI escape codes (alternate screen).
- Press `q`, `Q`, or `Escape` to quit.
- `sameLine()` has no visual effect (widgets stack vertically).
- Low-level draw calls (`ll.*`) are no-ops.

### `Gui.run` — MVU form (recommended)

<!-- doc-example-ok: an API SIGNATURE, not a call — `title: str` names parameter TYPES. Not runnable by design. -->
```zebra
Gui.run(title: str, width: int, height: int, init, update, view)
```

**MVU (Model-View-Update)** keeps state explicit and transitions testable.

```zebra
struct Counter
    var count: int

union Msg
    inc
    dec
    reset

def makeCounter(): Counter
    return Counter(count: 0)

def update(model: Counter, msg: Msg): Counter
    branch msg
        on Msg.inc   return Counter(count: model.count + 1)
        on Msg.dec   return Counter(count: model.count - 1)
        on Msg.reset return Counter(count: 0)

def view(g: Gui, model: Counter)
    g.text("Count: " + model.count.toString())
    g.separator()
    g.button("+", Msg.inc)
    g.button("-", Msg.dec)
    g.button("Reset", Msg.reset)

def main()
    Gui.run("Counter", 400, 200, makeCounter, update, view)
```

- `init` — called once, returns the initial model value
- `update(model, msg)` — pure function: old model + message → new model
- `view(g, model)` — renders widgets; call `g.send(msg)` to queue messages
- Messages are queued during `view` and processed after it returns

### Components — `g.scope(map, view, model)` (2026-09-18)

A component is an MVU triple of its own -- a model struct, a `Msg` union, an
`update` and a `view` -- that knows nothing about the app that mounts it. The app
holds the component's model in a field, gives its `Msg` union a variant that carries
the component's message, and mounts the view with `g.scope`:

```zebra
union CounterMsg
    inc
    dec

struct Counter
    var n: int

def counterUpdate(m: Counter, msg: CounterMsg): Counter
    branch msg
        on CounterMsg.inc return Counter(n: m.n + 1)
        on CounterMsg.dec return Counter(n: m.n - 1)

def counterView(g: Gui, m: Counter)
    g.text("count: ${m.n}")
    g.button("+", CounterMsg.inc)      # sends CounterMsg -- the counter never sees Msg
    g.button("-", CounterMsg.dec)

union Msg
    left: CounterMsg                   # the app's Msg carries the child's
    right: CounterMsg

struct Model
    var a: Counter
    var b: Counter

def wrapLeft(cm: CounterMsg): Msg
    return Msg.left(cm)

def wrapRight(cm: CounterMsg): Msg
    return Msg.right(cm)

def update(model: Model, msg: Msg): Model
    branch msg
        on Msg.left as cm  return model except a = counterUpdate(model.a, cm)
        on Msg.right as cm return model except b = counterUpdate(model.b, cm)

def view(g: Gui, model: Model)
    g.scope(wrapLeft, counterView, model.a)     # same component, mounted twice;
    g.scope(wrapRight, counterView, model.b)    # the map is what tells them apart
```

`g.scope(map, view, model)` renders `view(g', model)` with a `g'` whose every send --
`g.send`, `g.button`, `g.toggle`, `g.field`, `g.every`, `g.menuItem` -- passes the
child's message through `map` (`ChildMsg -> Msg`) on its way to the app's queue. It is
Elm's `Html.map`. `map` and `view` are top-level `def`s or lambdas; scopes nest (a
component may `g.scope` its own children, and its `update` routes the same way). A
message the child sends is delivered to the app's `update` as `Msg.left(cm)`; the app
does not need to know the child's variants. Three values and no closure, deliberately:
a closure built per render is the shape that exhausted the old per-site sig pool
(BUG-358, and the pool itself is gone since BUG-492).

Before `g.scope` a child view could call `g.send(CounterMsg.inc)` and the message was
silently DROPPED (a size mismatch against the app's `Msg`, reported on stderr) -- there was
no way to hand a message up a level. Example: `examples/scope_smoke.zbr`.

### The frame-callback form is gone (2026-09-21)

`Gui.run(title, w, h, frame)` -- one closure called every frame, state kept in a
`capture` block -- was retired. It existed for the value-returning widgets (`if
g.button(...)`), which never worked in the libui-ng backend (events, not frames), and it
went with them. A four-argument `Gui.run` is refused by name with the MVU signature. To
port: the `capture` variables become the model struct, each `if g.button(...)` becomes a
message, and the body becomes `view`.

> **Changed 2026-08-29 with the imgui removal.** Low-level draw calls (`g.ll.*`) were
> imgui-only and are **gone** -- there is no replacement. The `CodeEditor` widget is
> NOT gone and never depended on this form: `libui_ng` provides a real Scintilla-backed
> editor, while `tui` and `stub` carry a text-buffer stub. This section previously said
> both were ImGui-only, which was wrong about the editor.

### Widget reference

| Call                                       | Returns  | Notes                                      |
|--------------------------------------------|----------|--------------------------------------------|
| `g.text(s)`                                | void     | Text label                                 |
| `g.button(label, msg)`                     | void     | A button that sends `msg` when clicked. Keyed by its label; two buttons with one label are told apart by order. (Was `action` until 2026-09-21; the value-returning `button(label) -> bool`, `buttonId`, `checkbox` and `input` are gone -- `toggle`/`field` carry the message.) |
| `g.password(label, text, on)`              | void     | `field` on a masked entry: what is typed shows as dots. Same `on`. (2026-09-22) |
| `g.search(label, text, on)`                | void     | `field` on a search-styled entry (a clear button where the platform has one). Same `on`. (2026-09-22) |
| `g.slider(label, value, min, max, on)`     | void     | Drag slider (float range); `on` is `def(v: float): Msg`, called as it moves. The model drives the widget: pass the model's value, and a message that changes it moves the knob. (Message form since 2026-09-22; no widget returns a value any more.) |
| `g.inputMultiline(label, text, on)`        | void     | Multi-line text area; `on` is `def(s: str): Msg` on every change. A model change that differs from what the entry shows is pushed; keystrokes never disturb the caret. |
| `g.progressBar(label, value)`              | void     | Progress bar; `value` is 0.0–1.0           |
| `g.combobox(label, items, selected, on)`   | void     | Drop-down; `items: List(str)`, `on` is `def(i: int): Msg` with the chosen index |
| `g.spinbox(label, value, min, max, on)`    | void     | Integer spinner with bounds; `on` is `def(n: int): Msg` |
| `g.comboboxEditable(label, items, text, on)` | void   | A drop-down that also takes typed text (recent files, "or enter your own"); `on` is `def(s: str): Msg` on a pick or a keystroke. The model drives the text (2026-09-22). |
| `g.radio(label, items, selected, on)`      | void     | One radio button per item, exactly one selected; `items: List(str)`, `on` is `def(i: int): Msg`. Pick-one-of-N that a combobox would hide behind a click (2026-09-22). |
| `g.separator()`                            | void     | Horizontal rule                            |
| `g.sameLine()`                             | void     | Cosmetic, TUI only; a no-op on libui-ng (use `beginHBox`). |
| `g.spacing()`                              | void     | Cosmetic, TUI only; a no-op on libui-ng.   |
| `g.indent()` / `g.unindent()`             | void     | Cosmetic, TUI only; a no-op on libui-ng.   |
| `g.beginPanel(id)` / `g.endPanel(id)`     | void     | Titled group box (libui `uiGroup`; an indented heading on the TUI). The one panel form since 2026-09-22: the callback `g.panel`, `g.window` and `g.childWindow` are removed. |
| `g.beginTree(id, onSelect, onActivate, onExpand)` … `g.endTree()` | void | A native single-column tree (2026-09-22; libui `uiTree`: SysTreeView32 / GtkTreeView / NSOutlineView / BOutlineListView). Between them `g.treeNode(key, label, expanded)` opens a node whose children follow until `g.treePop()`, `g.treeLeaf(key, label)` is a childless node. The view emits the whole tree each render; the section diffs by key. The model drives expansion: pass its `expanded`, and `onExpand: def(key: str, open: bool): Msg` is where a click reports so the model decides. `onSelect`/`onActivate: def(key: str): Msg` on selection / double-click. Keys are the app's stable names (paths). `examples/tree_smoke.zbr` |
| `g.treeNodeIcon(key, label, expanded, icon)` / `g.treeLeafIcon(key, label, icon)` | void | `treeNode`/`treeLeaf` with an icon from the built-in set -- `"folder"`, `"file"`, `"dot"`, `"warn"`; any other name draws none (2026-09-23). Stub prints `[icon]`; TUI ignores it. |
| `g.tooltip(text)`                          | void     | The tooltip for the widget emitted just before it, on any backend that has hover (2026-09-23; libui: a per-control tooltip on Windows, `gtk_widget_set_tooltip_text`, NSView toolTip). Stub prints it; TUI ignores it. `examples/tooltip_clipboard_smoke.zbr` |
| `Gui.registerIcon(name, w, h, rgba)` | void | The program's own tree icon (2026-09-23): straight-alpha RGBA bytes in a `str`, any size; the name then works in `treeNodeIcon` / `treeLeafIcon` beside the built-in four. Queued if called before `Gui.run`. Stub prints; TUI ignores. `examples/icon_smoke.zbr` |
| `Gui.clipboardText(): str` / `Gui.setClipboardText(s)` | str / void | The system clipboard's plain text, read and written (2026-09-23). Statics on `Gui` because there is no widget to hang them on; call them from `update`. Stub and TUI keep a process-local string, so a copy-then-paste program behaves the same everywhere. |
| `g.area(id, w, h, draw, on)`               | void     | A drawing surface (2026-09-22; libui `uiArea` -- Direct2D / Cairo / CoreGraphics). `draw: def(c: Gui)` paints with `c.line/rect/fillRect/circle/fillCircle/drawText` and `c.canvasWidth()/canvasHeight()`; it runs at paint time and captures what it needs from the model (`capture` block), and the area repaints when those captured values change. `on: def(x: float, y: float, button: int): Msg` on a mouse press. Colours are `0xRRGGBB`. Stub prints the verbs; TUI shows a placeholder. `examples/area_smoke.zbr` |
| `g.canvas(id, w, h, draw, onMouse, onKey)` | void  | The area with the whole mouse and the keyboard (2026-09-23). `onMouse: def(ev: int, x: float, y: float, b: int): Msg` -- ev 1 press (b = button), 2 release, 3 move (b = held buttons as a bitmask; 0 while hovering), 4 enter, 5 leave (x, y = -1). `onKey: def(vk: int, mods: int, down: bool): Msg` -- vk in `hotkey`'s vocabulary (letters uppercase ASCII, digits, F-keys 0x70.., arrows 0x25..0x28, Enter 0x0D, Esc 0x1B), mods 1 Ctrl 2 Shift 4 Alt; keys reach the canvas once it has focus (a click gives it). Every event is a message, so `update` sees every move. `examples/canvas_smoke.zbr` |
| `g.beginForm(id)` / `g.endForm(id)`       | void     | A form (2026-09-22): labels left, controls right, aligned (libui `uiForm`). Each child widget's own label is its row label -- `g.field("Host", ...)` inside a form is a `Host` row. A plain vbox on the other backends. `examples/form_smoke.zbr` |
| `g.beginTabs(id, stretch)` / `g.endTabs()` | void    | Tab control (libui-ng `uiTab`); pages go between `g.beginTabPage(id, label)` / `g.endTabPage()`. TUI backend: no-op |
| `g.tabSelected(id)` / `g.selectTab(id, i)` | int / void | Selected page index in emission order (-1 with no pages) / select from the model. TUI backend: -1 / no-op |
| `g.minSize(id, w, h)`                      | void     | Minimum-size hint (points, 0 = none) for the id-keyed widget: a box, tab strip, panel, editor, button or input. Applied on top of the natural minimum; how a side pane gets a width. TUI backend: no-op |
| `g.beginTable(id, cols)` … `g.endTable()`  | bool / void | A list (libui-ng `uiTable`, one text column per `cols`): `tableSetupColumn(name)` per column, `tableHeadersRow()` to show the header, then per row `tableNextRow()` and per cell `tableNextColumn()` + `g.text(cell)`. Rows are diffed frame to frame. `g.tableSelectedRow(id)` is the selected row (-1 none), `g.tableActivatedRow(id)` the row double-clicked since the last call (-1 none). TUI backend: no-op / -1 |
| `g.tableSetupCheckColumn(name, on)` / `g.tableCheck(checked)` | void | A checkbox column (2026-09-22): set it up in place of `tableSetupColumn`, write its cell with `tableCheck(checked)` in place of `g.text`; a click sends `on(row, checked)` -- `on: def(row: int, checked: bool): Msg`. The model drives the boxes: a message that changes it re-renders the rows and the diff flips them. One check column per table in this cut. `examples/table_check_smoke.zbr` |
| `g.tableSetupEditColumn(name, on)` / `g.tableSetupButtonColumn(name, on)` | void | An editable text column and a button column (2026-09-23), the check column's shape: set up in place of `tableSetupColumn`, cells are `g.text` as usual (a button column's cells are the labels). Committing an edit sends `on(row, text)` -- `def(row: int, text: str): Msg` -- and the next render shows what the model now holds, so a declined edit snaps back; a click sends `on(row)`. One of each per table. `examples/table_edit_smoke.zbr` |
| `g.toggle(label, checked, on)`             | void     | A checkbox; `on` is `def(b: bool): Msg`, called when it flips. The model drives the widget: pass the model's value. |
| `g.field(label, text, on)`                 | void     | A text entry; `on` is `def(s: str): Msg`, called on every change. A model change that differs from what the entry shows is pushed; keystrokes never disturb the caret. |
| `g.beginMenu(name)` … `g.endMenu()`        | void     | A native menubar menu, declared in the view: `g.menuItem(label, msg)`, `g.menuSeparator()`, `g.menuQuit()`. libui fixes the menubar when the window is created, so the FIRST render decides which menus and items exist; declare them in every render. TUI: a row of buttons. |
| `g.beginToolbar()` … `g.endToolbar()`      | void     | A native toolbar under the menubar (2026-09-23; GtkToolbar / ToolbarWindow32 / NSToolbar in the title bar): `g.tool(label, msg)`, `g.toolIcon(label, icon, tip, msg)` with a built-in or `Gui.registerIcon` name and a tooltip, `g.toolSeparator()`, and `g.toolEnabled(bool)` for the NEXT item (resets to true). Declared every render like the menus, but the set may CHANGE: same labels/icons/tips means an in-place update, anything else a rebuild. TUI: a row of buttons. `examples/toolbar_smoke.zbr` |
| `g.every(ms, msg)`                         | void     | Subscribe to time: `msg` is sent every `ms` milliseconds while the view keeps declaring it. **The frame is an event** (2026-09-17): `view` runs after a click, a change, a queued `g.send`, or a subscribed timer — never on its own. A `g.send` from view on every pass is a livelock and is dropped after 8 passes with a warning naming `every`. |
| `g.hotkey(vk, mods)` / `g.takeKey()`       | void / int | Window-wide key chords, the `CodeEditor.hotkey/takeKey` convention at the window: a claimed chord is consumed wherever the focus is and queued; `takeKey` pops `(mods << 16) \| vk`, or 0. Mods: 1 ctrl, 2 shift, 4 alt; `vk` the Windows virtual-key code. TUI backend: 0 |
| `g.textColored(s, r, g, b, a)`            | void     | Colored text label; plain text on libui-ng. |
| `g.send(msg)`                              | void     | Dispatch a message (MVU only)              |
| `g.scope(map, view, model)`                | void     | Render a child component's `view(g, model)` with every message it sends passed through `map` (ChildMsg -> Msg). Components, above. |

### Layout boxes (libui-ng / stub / TUI)

```zebra
g.beginHBox("row", stretch: false)
    g.button("Left", Msg.left)
    g.button("Right", Msg.right)
g.endHBox()

# With `using` desugaring:
using g.hbox("row", false)
    g.button("Left", Msg.left)
    g.button("Right", Msg.right)
```

| Call                                | Notes                                  |
|-------------------------------------|----------------------------------------|
| `g.beginHBox(id, stretch)` / `g.endHBox()` | Horizontal container           |
| `g.beginVBox(id, stretch)` / `g.endVBox()` | Vertical container             |
| `g.hbox(id, stretch)` / `g.vbox(id, stretch)` | Factory for `using` desugaring |

### Panels / group boxes (libui-ng)

`g.beginPanel(id)` / `g.endPanel(id)` draw a titled group box around their
contents (the libui-ng `uiGroup` widget; an indented heading on the TUI).

```zebra
g.beginPanel("Settings")
    g.toggle("Enable logging", m.logging, def(b: bool): Msg = Msg.set_logging(b))
    g.slider("Volume", m.volume, 0.0, 100.0, def(v: float): Msg = Msg.set_volume(v))
g.endPanel("Settings")   # id must match begin
```

### Forms (libui-ng)

`g.beginForm(id)` / `g.endForm(id)` lay their children out as a settings
dialog: the label column on the left, aligned, the control on the right. A
widget's own label is its row label, so the view reads the same as it would in a
vbox; only the geometry changes. Rows may come and go with the model (a
conditional widget inserts or removes its row).

```zebra
g.beginForm("settings")
    g.field("Host name", m.name, def(s: str): Msg = Msg.set_name(s))
    g.spinbox("Port", m.port, 1, 65535, def(n: int): Msg = Msg.set_port(n))
    g.toggle("Use TLS", m.tls, def(b: bool): Msg = Msg.set_tls(b))
g.endForm("settings")
```

### Trees (libui-ng; an indented list on the TUI)

The one native tree every OS has is a single text column with expanders, selection and
activation -- Win32's `SysTreeView32` has no columns, so that is the subset. The view
emits the whole tree each render and the model holds what is open:

```zebra
g.beginTree("files", def(k: str): Msg = Msg.select(k), def(k: str): Msg = Msg.open(k), def(k: str, o: bool): Msg = Msg.expand(Toggle(key: k, open: o)))
g.treeNode("src", "src/", m.open.contains("src"))
g.treeLeaf("src/main.zbr", "main.zbr")
g.treePop()
g.treeLeaf("README.md", "README.md")
g.endTree()
```

A click on an expander does not open the node; it sends `onExpand(key, open)`, `update`
puts the key in (or out of) the model, and the next render's `expanded` opens it -- so
"Open all" is a message like any other. Keys must be stable across renders (a path is
the natural key). `g.treeNodeIcon(key, label, expanded, icon)` / `g.treeLeafIcon(key, label,
icon)` take an icon name from the built-in set (`folder`, `file`, `dot`, `warn`) or one the
program registered: `Gui.registerIcon(name, w, h, rgba)` takes straight-alpha RGBA bytes
(`w * h * 4` of them, in a `str` -- `StringBuilder.appendChar(n)` builds one a byte at a
time, or read a raw `.rgba` file) and the name then works wherever a built-in one does.
Call it before `Gui.run` (main is the natural place; registrations are queued until the
toolkit is up) or from `update`; registering a name again replaces its image. There is no
image decoder yet, so a PNG has to be decoded by the program. Not yet: columns,
drag-and-drop, editing, the tui's keyboard. `examples/icon_smoke.zbr`.

### Tooltips and the clipboard (2026-09-23)

`g.tooltip(text)` names the widget emitted just before it -- a button, a field, a tree --
and shows on hover where the backend has a pointer (libui on all three desktops). The
clipboard is two statics, `Gui.clipboardText(): str` and `Gui.setClipboardText(s)`,
because there is no widget to hang them on; call them from `update` when a message asks:

```zebra
def update(m: Model, msg: Msg): Model
    branch msg
        on Msg.copy
            Gui.setClipboardText(m.text)
            return m
        on Msg.paste
            return m except pasted = Gui.clipboardText()
```

Plain text only. The stub and the TUI keep a process-local string, so the program above
prints the same on every backend. `examples/tooltip_clipboard_smoke.zbr`.

### Drawing (libui-ng; a placeholder on the TUI)

`g.area(id, w, h, draw, on)` is a canvas. The draw closure is called by the toolkit at
paint time, not by `view`, so it must `capture` what it reads from the model; the runtime
keeps the closure's bytes and repaints only when they change (a message that changes a
captured value repaints, one that does not, does not). Coordinates are the area's own
pixels; `w, h` are a minimum size.

```zebra
g.area("board", 240, 240, def(c: Gui)
    capture
        var cells: List(int) = m.cells
    c.fillRect(0.0, 0.0, 240.0, 240.0, 0xFAFAF0)
    c.line(80.0, 0.0, 80.0, 240.0, 0x333333, 2.0)
    c.fillCircle(40.0, 40.0, 28.0, 0x2A6EBB)
    c.drawText(6.0, 218.0, "click a cell", 0x777777, 12.0)
, def(x: float, y: float, button: int): Msg = Msg.press((y / 80.0).toInt() * 3 + (x / 80.0).toInt()))
```

The verbs: `line(x1, y1, x2, y2, color, thickness)`, `rect(x, y, w, h, color, thickness)`,
`fillRect(x, y, w, h, color)`, `circle(cx, cy, r, color, thickness)`, `fillCircle(cx, cy, r,
color)`, `drawText(x, y, s, color, size)` (size 0 = the control font), `canvasWidth()`,
`canvasHeight()`. Outside a draw closure they do nothing.

`g.canvas(id, w, h, draw, onMouse, onKey)` is the same surface with the rest of the input:
`onMouse(ev, x, y, b)` gets 1 press, 2 release, 3 move (`b` = held buttons, so a drag is a
move with `b != 0`), 4 enter, 5 leave; `onKey(vk, mods, down)` gets keys in `hotkey`'s
vocabulary once the canvas has focus. A draggable dot is `press near it -> dragging = true`,
`move while dragging -> x, y`, `release -> false` -- three arms of one `update`, and the
colour while dragging is the draw closure reading the captured flag
(`examples/canvas_smoke.zbr`). Not yet: images, gradients, transforms -- libui has them;
bind when something needs one.

### File dialogs (libui-ng only; stub/TUI return nil)

A dialog needs the window, so it belongs to the view, and a button only sends a
message: `update` records that a dialog was asked for, the next render shows it and
sends the answer, and `update` clears the request (`examples/file_dialog_smoke.zbr`).

```zebra
def view(g: Gui, m: Model)
    g.button("Open…", Msg.ask_open)
    if m.want_open                      # set by update on Msg.ask_open
        var p = g.openFile()
        if p as path
            g.send(Msg.opened(path))    # update clears want_open
        else
            g.send(Msg.cancelled)
```

| Call                               | Returns | Notes                                  |
|------------------------------------|---------|----------------------------------------|
| `g.openFile()`                     | `str?`  | System open-file dialog; nil on cancel |
| `g.saveFile()`                     | `str?`  | System save-file dialog; nil on cancel |
| `g.openFolder()`                   | `str?`  | System open-folder dialog              |
| `g.msgBox(title, msg)`             | void    | Modal informational dialog             |
| `g.msgBoxError(title, msg)`        | void    | Modal error dialog                     |

File dialogs must be **button-gated** — call them only when a button press has
been detected, never unconditionally from `view()`.

### `CodeEditor` widget

```zebra
var editor = CodeEditor.forZebra()        # factory — Zebra syntax preset
var ced    = CodeEditor.forC()            # C (// and /* */ comments, #preprocessor, 'c' chars)
var zed    = CodeEditor.forZig()          # Zig (\\ multiline strings, @builtins)
var any    = CodeEditor.forFile(path)     # by extension: .zbr .c .h .cpp .zig .zon; unknown → plain
editor.setLanguage("zig")                 # switch spec and restyle now
editor.getLanguage()                      # "zebra" | "c" | "zig" | "text"
editor.restyle()                          # force a whole-buffer restyle
editor.takeModified()                     # bool: text changed since last take (SCN_MODIFIED)
editor.takeCharAdded()                    # int: last typed char (0 = none); 10 = Enter → auto-indent hook
editor.takeMarginClick()                  # int: clicked line in a sensitive margin, or -1 (bookmarks/breakpoints)
editor.hotkey(0x53, 1)                    # claim Ctrl+S (vk, mods: 1 Ctrl, 2 Shift, 4 Alt); claimed chords never reach Scintilla
editor.takeKey()                          # int: next claimed chord as (mods << 16) | vk, or 0 — poll from tick
editor.setText(File.read("main.zbr"))
editor.setReadOnly(false)

# Inside view():
editor.render(g, "##editor", 700, 500)
var src = editor.getText()
editor.setErrorMarkers(diags)             # diags: List(IDEDiagnostic)
```

**Syntax styling** is one tokenizer reading a per-language *spec* (comment
forms, string forms, keyword list) — no Lexilla, see the comment block above
`_CE_KW_ZEBRA` in `selfhost/gui_libui_ng_section.zig`. Styles go to Scintilla in
one `SCI_SETSTYLINGEX` per restyle. There is no modify event (libui-ng routes no
`WM_NOTIFY`), so `render()` polls `SCI_GETENDSTYLED` each frame and restyles when
Scintilla has moved that watermark back — highlighting follows typing within one
tick. Headless test of the tokenizer: `bash tools/styler_test.sh` (extracts the
pure block from the section and runs `zig test`). Semantic compile of the whole
libui section without Windows: `bash tools/libui_section_check.sh`.

**Events** come through zig-libui-ng's notify shim (`uiScintillaOnNotify`, routed by
libui-ng's own per-HWND `WM_NOTIFY` table — nothing was subclassed). The backend only
*records* them; the program *takes* them from its tick with the three `take*` methods
above, which keeps MVU's rule that the model changes only in `update()`. On the `tui`
backend, and against a zig-libui-ng older than the shim, they simply never fire
(`@hasDecl` guard), so programs must keep working without them — zebra-ide polls
`getText()` every 10th tick as that fallback.

**Raw Scintilla hatch.** Everything the widget does not wrap is one message away:

```zebra
use sci exposing SCI_GOTOLINE, SCI_GETLENGTH, SCI_SETTEXT   # constants live in zebra-ide/src/sci.zbr
var n = editor.sci(SCI_GETLENGTH, 0, 0)         # (msg, wParam, lParam) -> int, the raw sptr_t
editor.sci(SCI_GOTOLINE, 41, 0)
editor.sciStr(SCI_SETTEXT, 0, "def main()\n")  # lParam is a NUL-terminated copy of the str
```

`sci` and `sciStr` are the escape hatch the IDE (`C:\Projects\zebra-ide`) builds
on — markers, indicators, annotations, folding, search-in-target — so the widget
API stays small. Unknown message ids return 0. On the `tui` backend both return 0
and do nothing, so a program using them still compiles and runs headless.

**Menus.** Declared in the view like everything else; the window is created after the
first render precisely so libui sees the menus first.

```zebra
def view(g: Gui, m: Model)
    g.beginMenu("File")
    g.menuItem("Open…", Msg.open_file)
    g.menuItem("Save", Msg.save_file)
    g.menuSeparator()
    g.menuQuit()
    g.endMenu()
    g.button("Build", Msg.build)                      # a button that sends
    g.toggle("Verbose", m.verbose, def(b: bool): Msg
        return Msg.set_verbose(b)
    )
    g.field("find", m.find_text, def(s: str): Msg
        return Msg.find_changed(s)
    )
```

Smoke: `examples/menu_smoke.zbr`.

**Tables.** Immediate-mode over a retained `uiTable`: the view emits the whole
grid every frame and the section diffs it into the model (changed cells, added
and removed rows), so a list that changes per tick costs only the rows that did.

```zebra
if g.beginTable("##refs", 2)
    g.tableSetupColumn("line")
    g.tableSetupColumn("text")
    g.tableHeadersRow()
    for r in m.refs
        g.tableNextRow()
        g.tableNextColumn()
        g.text(r.line.toString())
        g.tableNextColumn()
        g.text(r.text)
    g.endTable()
var go: int = g.tableActivatedRow("##refs")     # double-click: jump there
```

Smoke: `examples/table_strip_smoke.zbr` (also the strip, `minSize`, window hotkeys).

**Tabs.** Retained-mode open/close pairs like `beginPanel`:

```zebra
g.beginTabs("##docs", true)
g.beginTabPage("##p1", "main.zbr")
m.editors.at(0).render(g, "##e1", 0, 0)
g.endTabPage()
g.beginTabPage("##p2", "util.c")
m.editors.at(1).render(g, "##e2", 0, 0)
g.endTabPage()
g.endTabs()
```

A page is inserted at its position in the view the first frame it is emitted,
removed the frame the view stops emitting it, and re-inserted (same box) when it
comes back — so the page order is the view's order. A page's label follows the
view too: pass `"main.zbr *"` when the buffer is dirty and the tab renames (this
needs the torial libui-ng fork's `uiTabSetName`; upstream fixes a label at append).
`g.tabSelected(id)` returns the index (in emission order) of the page the user has
selected, or -1 with no pages; `g.selectTab(id, index)` selects one from the model.
A tab can be a bare STRIP — pages holding nothing, the content below the tab in
the same vbox, `tabSelected` driving the model — which is how zebra-ide keeps one
Scintilla control for all its documents. TUI backend: `tabSelected` is -1,
`selectTab` a no-op. Smoke: `examples/tabs_sci_smoke.zbr` (builds under
`--gui-backend=tui` as the compile control).

### A CodeEditor in the model

```zebra
struct Model
    var editor: CodeEditor

def makeModel(): Model
    var ed = CodeEditor.forZebra()
    ed.setText(File.read("main.zbr"))
    return Model(editor: ed)

def view(g: Gui, m: Model)
    m.editor.render(g, "##ed", 800, 600)
```

### Backend isolation

The GUI layer uses a `_GuiBackend` fn-pointer struct internally.  Swap the
backend by implementing the fn-ptr slots and changing `_gui_active_backend`
— no changes to user Zebra code required.

Available backends: `stub` (no-op, for tests; `ZEBRA_GUI_STUB_FRAMES=N` runs N frames
headless), `libui_ng` (native OS controls). `tui` (ZigZag terminal) is unavailable on
Zig 0.17.

---

## 31. Standard library API reference

### `sys` — process / OS

| Call                | Returns           | Notes                                        |
|---------------------|-------------------|----------------------------------------------|
| `sys.args()`        | `List(str)`       | Raw command-line arguments. With compile-and-run, the program's own arguments go after `--`: `zebra prog.zbr -- a b` |
| `sys.exit(code)`    | noreturn          | Exit with given code                         |
| `sys.err(msg)`      | void              | Write to stderr (no newline)                 |
| `sys.errln(msg)`    | void              | Write to stderr + newline                    |
| `sys.getenv(name)`  | `str?`            | Environment variable or nil                  |
| `sys.cwd()`         | `str`             | Current working directory (absolute path)    |
| `sys.targetOs()`    | `str`             | The OS the program was BUILT FOR, as Zig names it: `"windows"`, `"linux"`, `"macos"`, `"freebsd"`, ... A cross-compiled program reports its target, not the machine it runs on. A run-time value, not a compile-time fence: both branches of an `if` on it must compile for every target. On the V route a target V does not name reads `"unknown"` (V's `solaris` reads `"illumos"`) |
| `sys.targetArch()`  | `str`             | The CPU architecture built for, as Zig names it: `"x86_64"`, `"aarch64"`, `"riscv64"`, ... Same rules as `targetOs` |
| `sys.run(argv)`     | `SysRunResult`    | Spawn subprocess; `{stdout, stderr, exit_code}` (`exit_code` is read as `exitCode()` below: the whole status on Windows). `argv` is a `List(str)`, one element per argument -- `sys.run(["git", "status"])`; no shell splits a string (the same for every `argv` below) |
| `sys.sleep(ms)`     | void              | Sleep for `ms` milliseconds                  |
| `sys.readLine()`    | `str?`            | Read one line from stdin (strips `\n`); nil on EOF |
| `sys.spawn(argv)`   | `SysProcess`      | Start a child (stdin/stdout ignored: the null device; stderr is the parent's); `.isRunning()`, `.kill()` (ends the child and waits for it), `.pid` (the process id; `-1` for a child that never started, and on the Zig route on Windows, which cannot tell it yet: the V route can) |
| `sys.spawnPiped(argv)` | `SysProcess`   | Start a child with **pipes** on stdin/stdout/stderr, for stdio protocols (an LSP or DAP server, a REPL). `.write(s): bool`, `.readAvailable(): str` and `.readErrAvailable(): str` return what the OS already holds **without blocking** ("" if nothing), `.closeStdin()` sends EOF; plus `.isRunning()` / `.kill()`. Poll from a loop or a GUI tick; see `test/sys_spawn_piped_test.zbr`, which talks to `zebra lsp` |
| `sys.readStdinAvailable()` | `str` | What stdin already holds, without blocking (`""` if nothing). Bypasses the line reader — do not mix with `sys.readLine` in one program |
| `sys.stdinClosed()` | `bool`   | True once stdin's writer has hung up and nothing is left to read (relays pass EOF on) |
| `sys.writeStdout(s)` | void    | Raw bytes to stdout, no newline (byte-exact protocol frames) |
| `sys.spawnPipedIn(argv, cwd)` | `SysProcess` | As `spawnPiped`, but the child starts in `cwd` (a gate runner's "run tools/x.sh in <repo>"). `""` = inherit |
| `proc.exitCode()`   | `int`             | Exit status once the child has ended (`-1` while running or unknown); POSIX signal → 128+n; on Windows the whole status, so a crash is its NTSTATUS (`3221225477` = `0xC0000005`, an access violation), never a small code (GH-94). Any `SysProcess` |
| `sys.memStats()`    | `MemStats`        | Program-arena footprint; `.arenaBytes` (int). High-water for the main allocator. Delta across a frame: `b.arenaBytes - a.arenaBytes`. Under `--census` also `.allocations`, `.allocBytes`, `.liveBytes` (int; `-1` when `.censusOn` is false) |

### `File` — file I/O (static)

| Call                          | Returns       | Notes                                         |
|-------------------------------|---------------|------------------------------------------------|
| `File.read(path)`             | `str`         | Read entire file as string                     |
| `File.write(path, data)`      | void          | Write string to file (creates or truncates)    |
| `File.append(path, data)`     | void          | Append string to file                          |
| `File.readLines(path)`        | `List(str)`   | Read file as list of lines (same rules as `.lines()`) |
| `File.exists(path)`           | `bool`        | True if file or directory exists; false for a name the OS cannot spell |
| `File.delete(path)`           | void          | Delete file (no-op if missing, or if the OS cannot spell the name) |
| `File.tryDelete(path)`        | `bool`        | Delete without ever failing; true iff the file is gone afterwards (retry on false) |
| `File.rename(src, dst)`       | void          | Rename/move file                               |
| `File.copy(src, dst)`         | void          | Copy file                                      |
| `File.listDir(path)`          | `List(str)`   | Entry names in a directory; stops the program if it cannot be listed, as `Dir.list` |
| `File.modtime(path)`          | `int?`        | Modification time (ms since epoch); nil if missing — unwrap with `if File.modtime(p) as t` |

The empty path names nothing (GH-171): `File.exists("")`, `isFile`, `isDir` and `Dir.exists` are
false, `size` is -1, `modtime` is nil, and the deletes touch nothing. The working directory is
`"."`; note that `Path.dirname("a.txt")` is `""`.

`File.modtime` answers in milliseconds on both routes, so two files written in the same second
compare as written one after the other.

### `Dir` — directory operations (static)

| Call                  | Returns | Notes                                      |
|-----------------------|---------|--------------------------------------------|
| `Dir.create(path)`    | void    | Create directory (no-op if exists)         |
| `Dir.createAll(path)` | void    | Create directory tree                      |
| `Dir.delete(path)`    | void    | Delete empty directory                     |
| `Dir.deleteAll(path)` | void    | Delete directory tree recursively          |
| `Dir.tryDeleteAll(path)` | `bool` | Delete a tree without ever failing; true iff it is gone afterwards (retry on false) |
| `Dir.exists(path)`    | `bool`  | True if directory exists                   |
| `Dir.list(path)`      | `List(str)` | Entry names, in the order the system gives them |
| `Dir.walk(root)`      | `List(str)` | Every file under `root`, as `root/sub/name` with `/` separators |

A listing that cannot be made stops the program, naming the call, the path and the reason
(GH-172): `Dir.list failed on 'data/in': there is no such directory`. The empty path is such a
directory. So is an error partway through: there is no short list that looks complete. When the
directory may be missing, ask `Dir.exists(path)` first.

`Dir.walk` lists regular files only. A link, to a file or a directory, is neither followed nor
listed, so a walk cannot loop; nor is a pipe, socket or device. `Dir.list` names every entry,
links included.

### `Arg` — command-line argument parsing

```zebra
var args = Arg.parse()
var path     = args.positional(0)            # str? — nth positional (0-based)
var verbose  = args.flag("--verbose")        # bool
var output   = args.option("--out", "")      # str with default
var present  = args.contains("--dry-run")    # bool
```

`args.flag(long, short)` takes a short name too (`args.flag("--verbose", "-v")`); the one-name
form is the same call with no short name, on both routes (the V route since 2026-12-25).
`test/v_arg_test.zbr` holds what each call answers for one command line.

Nothing after the first `--` is a flag (GH-170). `flag`, `contains` and `option` read only the
arguments before it, and the `--` itself is seen by none of them. `positional(n)` counts
everything after it, a later `--` included, and before it the words that do not start with `-`,
plus a lone `-`. So `prog -v -- -x in.txt` has the flag `-v` and the positionals `-x` and
`in.txt`. An option's value written with a space (`--name left`) also counts as a positional:
nothing knows which flags take values, so a program that reads positionals should ask for
`--name=left`. With compile-and-run, `zebra prog.zbr -- args` hands `args` to the program
whatever they are spelled like: `zebra prog.zbr -- -c` runs the program, which sees `-c`.

### `Math` — mathematics

| Call                            | Returns  |
|---------------------------------|----------|
| `Math.sin/cos/tan(x)`           | float    |
| `Math.asin/acos/atan(x)`        | float    |
| `Math.atan2(y, x)`              | float    |
| `Math.sqrt/exp/log/log2/log10(x)` | float  |
| `Math.floor/ceil/round/trunc(x)` | float   |
| `Math.pow(x, y)`                | float    |
| `Math.exp2/cbrt/log1p/expm1(x)` | float    |
| `Math.sinh/cosh/tanh(x)`, `Math.asinh/acosh/atanh(x)` | float |
| `Math.hypot(x, y)`              | float    |
| `Math.toRadians(d)` / `Math.toDegrees(r)` | float |
| `Math.lerp(a, b, t)`            | float: `a + (b - a) * t` |
| `Math.clamp(x, lo, hi)`         | the type of `x` |
| `Math.isNaN(x)` / `Math.isInf(x)` | bool   |
| `Math.abs(x)`                   | numeric; the result has the type of `x` (an `int8` stays an `int8`), and at that type's minimum it traps naming the type (`Math.abs(-128_i8)`: "does not fit in int8"). Unsigned is the identity |
| `Math.min(a, b)` / `Math.max(a, b)` | numeric |
| `Math.gcd(a, b)` / `Math.lcm(a, b)` | int |
| `Math.popcount/clz/ctz(n)`      | int: set bits, leading zeros, trailing zeros of `n`'s 64-bit pattern; a negative `n` counts its two's complement (`Math.popcount(-1)` is `64`, `Math.clz(0)` is `64`) |
| `Math.isPowerOfTwo(n)`          | bool     |
| `Math.wrap(x, r)`               | the type of `x`: the modulo that is never negative (`Math.wrap(-1, 5)` is `4`) |
| `Math.PI`, `Math.E`, `Math.TAU`, `Math.PHI`, `Math.SQRT2`, `Math.LN2`, `Math.LN10`, `Math.INF`, `Math.NAN` | float constants |

The float functions take an integer argument too, converted to a float first: `Math.sqrt(16)` is `4.0` (GH-135).

**Which results are exact, and which are only close.** Some of `Math` is *exact*: the
same double on every route, C compiler and platform. That is `sqrt`, `abs`, `floor`,
`ceil`, `round`, `min`, `max`, `clamp`, `lerp` (one fused multiply-add: `a + (b - a) * t`
rounded once), `toRadians` / `toDegrees` (a multiplication, then a division), the
constants, and every integer function (`gcd`, `lcm`, `wrap`, `popcount`, ...). A program
may compare these with `==` and print them whole. `test/v_math_exact_test.zbr` holds the
list: 400 arguments a function, the same doubles on both routes.

The *series* functions are only close: `sin`, `cos`, `tan`, `asin`, `acos`, `atan`,
`atan2`, `exp`, `log`, `log2`, `log10`, `pow`, `sinh`, `cosh`, `tanh`, `asinh`, `acosh`,
`atanh`, `cbrt`, `log1p`, `expm1`, `hypot`. Each is within about two units in the last
place of the true value, and **its last digit is the route's own**, as a map's order is:
the Zig route and the V route compute them with different code, and the V route's own
result can change with the C compiler and its optimisation level. (Measured 2026-12-22,
400 arguments: `tan` differs between the routes for 128 of them and `hypot` for 81; the V
route's `tan` differs between tcc and optimised clang for 40.) So do not compare a series
result with `==`, do not key anything on its text, and where two machines must agree
(a save file, a network peer) send the result, not the argument. A test prints one
rounded: `Math.round(x * 1000000000.0) / 1000000000.0`.

### `Json` — JSON values

| Call                                 | Returns       | Notes                                   |
|--------------------------------------|---------------|-----------------------------------------|
| `Json.parse(src)`                    | `JsonValue?`  | Parse JSON to a value (a shared handle, below); `nil` if malformed, a key appears twice, or nested deeper than 256 levels (BUG-734) |
| `Json.parseStrict(T, src)`           | `?T`          | Strict parse to `@reflectable class T`  |
| `Json.stringify(v)` / `v.stringify()` | `str`        | Serialise a JsonValue; `print(v)`, `"${v}"` and `v.toString()` give the same text |
| `Json.object()` / `Json.array()`     | `JsonValue`   | Empty object/array constructors         |
| `v[k]?`                              | the slot's type | REQUIRED read; throws if `k` is missing or will not convert (below) |
| `v.has(k)`                           | `bool`        | Is `k` present? (true for a stored JSON `null`) |
| `v.get(k)`                           | `JsonValue?`  | The value at `k` whatever its type; `nil` if absent |
| `v.tryStr/tryInt/tryFloat/tryBool(k)` | `T?`         | `nil` if absent OR not that type        |
| `v.tryObj(k)` / `v.tryList(k)`       | `JsonValue?` / `List(JsonValue)?` | `nil` if absent or not an object / array |
| `v?` (into a typed slot)             | the slot's type | the VALUE itself converted; throws if it will not (`var s: str = elem?`) |
| `v.tryStr()` / `tryInt()` / ... (no key) | `T?`      | the VALUE itself; `nil` if it is not that type |
| `v.keys()`                          | `List(str)`   | Object keys, in insertion order          |
| `v.isNull()` / `isObject()` / `isArray()` | `bool`  | What kind of value `v` is               |
| `v.put(k, x)` / `putInt` / `putFloat` / `putBool` | `void` | Set member `k` of an object; `put` takes a `str` or a `JsonValue` (stored as a snapshot, below) |
| `v.append(x)` / `appendInt` / `appendFloat` / `appendBool` | `void` | Add an element to an array; `append` takes a `str` or a `JsonValue` |

`k` is a `str` (an object member) or an `int` (an array element).

**Building nests by copying** (BUG-722, 2026-11-15). `put(k, v)` and `append(v)` with a
JsonValue store a SNAPSHOT -- a deep copy -- so a later change to `v` is not seen in the
container, and appending an array to itself appends what it held before the call. What the
builder stores (a copied value, a `str`) lives outside any `allocate` block, so a value parsed
inside one outlives it once stored. A store that would nest deeper than 256 levels -- the limit
`Json.parse` holds to, so every JsonValue can be stringified -- stops the program naming the
limit, and so does `put` on anything but an object or `append` on anything but an array
(`Json: put on an array -- ...`): a value that cannot be stored is never dropped silently.

```zebra
var msg = Json.object()
msg.put("role", "user")
var body = Json.object()
body.put("model", "m")
var messages = Json.array()
messages.append(msg)                           # a copy of msg as it is now
body.put("messages", messages)
print(body.stringify())                        # {"model":"m","messages":[{"role":"user"}]}
```

**A JsonValue is a shared handle** (BUG-751, 2026-11-16), like a `List`. Every name for a
value sees every change made through any of them: `var q = p`, a parameter, a field. A value
read out of an object or array -- `get`, `tryObj`, `v[k]?` left as a JsonValue, and each element
of `tryList` -- is a handle INTO it, so a change through it is seen in the parent, and it stays
good however much the parent grows. The `List` that `tryList` returns is new: adding to it does
not change the JSON array. `put`/`append` of a JsonValue is the one operation that copies
(above). Replacing a key puts the new value in the same place; a handle to the OLD value keeps
it, now a tree of its own. The 256-level limit counts from the top of the tree a value lives in,
so a store through a handle deep in a document is checked against the whole document. As text a
JsonValue is its JSON -- `print(v)`, `"${v}"`, `v.toString()`, inside a printed `List` -- and a
string value prints with its quotes (`"b"`; `tryStr()` gets the string). A JsonValue sent over
a `Chan` or captured by a thread is shared the same way, not copied.

```zebra
if Json.parse("{\"user\":{\"name\":\"a\"}}") as doc
    if doc.get("user") as u
        u.put("name", "b")                     # changes doc
    print(doc)                                 # {"user":{"name":"b"}}
```

**Two ways to read, and nothing in between** (BUG-331, 2026-09-28). A key the program
REQUIRES is read with `v[k]?`; one that MAY be absent with `get`/`tryX`. No read answers a
missing key with `""` or `0` -- a default that looks like a value is the design this
replaced (`getStr`/`getInt`/... are gone).

```zebra
var j = Json.parse(src)!
var name: str = j["name"]?                     # throws: JSON key 'name' not found (keys: ...)
var age: int = j["user"]["age"]?               # one `?` covers the chain
var tags: List(JsonValue) = j["tags"]?
var first: str = j["tags"][0]?                 # an int indexes an array
var nick = j.tryStr("nickname") orelse "Bob"   # optional, with the default in view
if j.get("args") as args                       # optional, bound
    print(args.keys().len)
var x = j.tryObj("args")?.tryInt("x") orelse 0 # optional through a chain: nil in, nil out
for elem in j.tryList("tags") orelse List(JsonValue)()
    var tag: str = elem?                       # a VALUE converts the same way: str, or throw
    var n = elem.tryInt() orelse 0             # ...or nil, with no key
```

- **`v[k]?` converts to the type the slot names** -- an annotated `var`, an assignment to a
  typed variable, or a `return`. Lookup and conversion are one step, so the one `?` covers
  both failures. With no annotation (`var sub = j["args"]?`) it stays a `JsonValue`.
- **Conversions:** `int` takes a whole-valued number (`30` and `30.0` -- JSON has one number
  type; `30.5` is an error, never truncated); `float` any number; `str` only a string;
  `bool` only `true`/`false`; `List(JsonValue)` only an array. A string is never parsed
  as a number. The `tryX` reads use the same rules and answer `nil` where `v[k]?` throws.
- **The error names the place and what was there:** `JSON key 'age': expected int, found
  string "thirty"`, `JSON key 'nick': expected int, found null`, `JSON index 5 out of range
  (the array has 3 element(s))`.
- **Refused at compile time:** `v[k]` without `?`; an operator on a `JsonValue`
  (`j["n"]? + 1` -- read it into a typed variable first); `v[k]?` as a call argument that
  wants a primitive (bind it first); a `JsonValue` into an `int`/`str`/... slot.
- **Missing vs `null`:** `has(k)` is true for a stored `null` and false for an absent key;
  `get(k)` is `nil` when absent and a value whose `isNull()` is true when the JSON said
  `null`. No third "missing" value exists.

### `Hash` — hashing

| Call                              | Returns | Notes                              |
|-----------------------------------|---------|-------------------------------------|
| `Hash.sha256(s)`                  | `str`   | Hex digest                          |
| `Hash.sha512(s)`                  | `str`   |                                     |
| `Hash.md5(s)`                     | `str`   |                                     |
| `Hash.blake3(s)`                  | `str`   |                                     |
| `Hash.hmac256(key, msg)`          | `str`   | HMAC-SHA256 hex. KEY FIRST (pinned to RFC 4231 in test/hash_test.zbr) |
| `Hash.hmac512(key, msg)`          | `str`   | HMAC-SHA512 hex. Key first          |
| `Hash.fnv64(s)`                   | `int`   | FNV-1a 64, its 64 bits as an `int` (may be negative). Fast, not cryptographic |
| `Hash.xxHash64(s)`                | `int`   | xxHash64, seed 0, as an `int`. Fast, not cryptographic |
| `Hash.crc32(s)`                   | `int`   | CRC-32 (IEEE), 0 .. 2^32-1          |

**`x.hash()` on a builtin is `Hash.fnv64`** (BUG-773), the same call a user type answers
with its `cue hash`: `s.hash()` on a `str` is `Hash.fnv64(s)`; on an integer of any width,
or a `bool` (0 / 1) it is FNV-1a 64 of the value as the eight little-endian bytes of an
`int`, so `b.hash() == 255.hash()` for a `byte` 255; a `char` hashes as the one-character
string it stands for, so `c'é'.hash() == "é".hash()`. The values
are stable across releases. Neither is the hash a `HashMap` uses internally. `float` has no
`hash()` (and is not a `HashMap` key). In a `cue hash`, hash a `str` field with `.name.hash()`.

### `Random` — random numbers

Process-global statics (backed by a thread-local PRNG, so concurrent
`sys.go`/`ThreadPool` tasks don't race):

After `Random.seed(n)` the statics draw the same values in the same order on both routes
(the same generator and the same reductions, transcribed: `test/v_random_seeded_test.zbr`).
One difference between the routes: on the Zig route each THREAD has its own stream, so
`Random.seed` seeds the calling thread's; on the V route the program has one stream, under
a lock, and draws from several threads interleave in it. A program that needs a repeatable
sequence on a worker gives the worker its own `Random.new(seed)`, which is the same on both.

| Call                              | Returns | Notes                              |
|-----------------------------------|---------|-------------------------------------|
| `Random.randInt(low, high)`       | int     | `[low, high]`, inclusive            |
| `Random.randFloat()`              | float   | `[0.0, 1.0)`                        |
| `Random.randBool()`               | bool    |                                     |
| `Random.bytes(n)`                 | `str`   | n PRNG bytes as 2n hex chars. NOT for secrets: the same PRNG `Random.seed` resets, so a seeded program repeats it exactly. For secrets use `Crypto.randomToken(n)` |
| `Random.seed(s)`                  | void    | Seed the PRNG                       |

Instance form — `Random.new(seed)` returns an **independent**, seedable PRNG
stream. Use this to seed a deterministic sub-computation without disturbing
global state, or to give each worker its own stream:

| Call                              | Returns | Notes                              |
|-----------------------------------|---------|-------------------------------------|
| `Random.new(seed)`                | Random  | New PRNG stream seeded with `seed`  |
| `rng.nextInt(low, high)`          | int     | `[low, high]`, inclusive            |
| `rng.nextFloat()`                 | float   | `[0.0, 1.0)`                        |
| `rng.nextBool()`                  | bool    |                                     |
| `rng.bytes(n)`                    | str     | `n` random bytes, hex-encoded       |

```
var rng = Random.new(42)
var roll = rng.nextInt(1, 6)        # same seed → same sequence, every run
```

`Random` is an ordinary type name, so a stream can live in a class field (BUG-434,
fixed 2026-09-18):

```zebra
class Stream
    var rng: Random = Random.new(7)
    def roll(): int
        return this.rng.nextInt(1, 6)
```

### `Regex` — regular expressions

| Call                              | Returns        | Notes                              |
|-----------------------------------|----------------|-------------------------------------|
| `Regex.compile(pattern)`          | `Regex`        | Compile a pattern (Thompson NFA)    |
| `re.match(s)`                     | bool           | True only if the pattern matches ALL of `s` |
| `re.test(s)`                      | bool           | True if the pattern matches ANYWHERE in `s` (an empty match counts) -- JavaScript's `RegExp.test` (BUG-532, 2026-10-07) |
| `re.find(s)`                      | str            | First matching substring            |
| `re.findAll(s)`                   | `[]str`        | All non-overlapping matches         |
| `re.replace(s, repl)`             | str            | Replace all matches with `repl`     |
| `re.split(s)`                     | `[]str`        | The pieces between matches (BUG-416) |
| `re.groups(s)`                    | `[]str?`       | The capture groups of the FIRST match, group 1 at index 0 (the whole match is not included), ONE entry per group: `nil` for a group that took no part in the match, `""` for one that matched empty. No match gives `[]`. Unwrap an element (`if g as v`) before using it as a `str` |

**Which match is found.** Matching is leftmost-first, as in Python, Perl and JavaScript:
of the matches starting at the leftmost position, the one the pattern prefers wins. Each
quantifier decides for itself: `*`, `+`, `?` and `{m,n}` prefer more, their lazy forms
`*?`, `+?`, `??` and `{m,n}?` prefer fewer, and `|` prefers its left side. So
`<.*?>.*>` finds all of `"<a>b>c>"`, and `a|ab` finds `"a"` in `"ab"`. `re.match(s)` asks
whether ANY way of matching covers all of `s` (`a|ab` matches `"ab"`). A loop iteration
that matches nothing ends the loop (BUG-014 / BUG-662). One known difference from Python:
when a loop whose body can match the empty string is nested inside another such loop,
`groups()` may report a different (empty vs non-empty) last iteration for an inner group.
The match itself agrees: 15,000 random patterns compared against Python's `re`, 0
disagreements in `find` and `match`.

**Empty matches (GH-164).** `findAll` and `replace` treat an empty match as Python's
`re.findall` and `re.sub` do: it is found (and replaced) at every position, the end of the
string included, and after one, a match that consumes something at the same position comes
next: `b*` on `"abbc"` finds `""`, `"bb"`, `""`, `""`, and `replace` gives `"_a__c_"`;
`(a|b??)+` on `"aab"` finds `"aa"`, `""`, `"b"`, `""`. `split` is the one that differs on
purpose (BUG-416): it splits only where a match consumes something, so `b*` splits
`"abbc"` into `"a"` and `"c"`, where Python 3.7+ also splits at the empty matches.

**On the V route** (`--target v`, since 2026-12-25) the engine is this one, read into the V
runtime line by line, and a program prints the same lines on both routes. One limit there:
the list `re.groups(s)` returns can be READ (`count()`, `.len`, `at(i)`, `[i]`, a `for`
loop, `print`, `==`) but not changed or kept in a declared `List(str?)`. V's generics take
no optional type, so that list is a type of the runtime's own, and the emit refuses the
rest by name: copy what is wanted into a `List(str)`.

### `DateTime` — date/time

**Constructors**

| Call                              | Returns    | Notes                               |
|-----------------------------------|------------|--------------------------------------|
| `DateTime.now()`                  | `DateTime` | Current time, in UTC                 |
| `DateTime.local()`                | `DateTime` | Current time, with the machine's own UTC offset |
| `DateTime.fromEpoch(ms)`          | `DateTime` | From milliseconds since Unix epoch   |
| `DateTime.of(y,m,d)`             | `DateTime` | Midnight UTC on that date            |
| `DateTime.of(y,m,d,h,min,s)`     | `DateTime` | Full UTC date+time                   |

`DateTime` is also a type you can name: a class field (`var when: DateTime`), a parameter,
a return type, `List(DateTime)`, `DateTime?`. A member it does not have is refused at `-c`.

A `DateTime` is an instant (`epoch_ms`, milliseconds since the Unix epoch, always UTC) plus
the UTC offset it is shown in (`offsetMinutes`: 0 except for a value from `inZone` or
`local()`). The calendar fields, `format`, `inCalendar` and `toIso8601` read the local clock
(the instant shifted by the offset); `equals`, `before`, `after`, `daysBetween`,
`secondsBetween`, `timestamp` and `toEpoch` read the instant, so two zones' views of one
moment are equal. So do `==`, `!=`, `<`, `<=`, `>`, `>=`, `in`, a `Set(DateTime)` member and
a `HashMap(DateTime, V)` key.

**Field access** (the local clock)

| Field        | Returns | Notes               |
|--------------|---------|----------------------|
| `dt.year`    | int     | Gregorian year       |
| `dt.month`   | int     | 1–12                 |
| `dt.day`     | int     | 1–31                 |
| `dt.hour`    | int     | 0–23                 |
| `dt.minute`  | int     | 0–59                 |
| `dt.second`  | int     | 0–59                 |
| `dt.weekday` | int     | 1=Mon … 7=Sun (ISO)  |
| `dt.offsetMinutes` | int | UTC offset shown in: −300 for New York in winter |
| `dt.epoch_ms` | int    | the instant, as `toEpoch()` |

**Methods**

| Call                              | Returns        | Notes                                        |
|-----------------------------------|----------------|-----------------------------------------------|
| `dt.inZone(zone)`                 | `DateTime?`    | The same instant in a named IANA zone (below) |
| `dt.inCalendar(cal)`              | `CalendarView` | Calendar-specific lens (Gregorian, Hebrew, …) |
| `dt.addDays(n)`                   | `DateTime`     | `addDays`…`addSeconds` move the instant and keep the offset |
| `dt.addHours(n)`                  | `DateTime`     |                                               |
| `dt.addMinutes(n)`                | `DateTime`     |                                               |
| `dt.addSeconds(n)`                | `DateTime`     |                                               |
| `dt.addMonths(n)`                 | `DateTime`     | months and years count on the local calendar  |
| `dt.addYears(n)`                  | `DateTime`     |                                               |
| `dt.toEpoch()`                    | int            | Milliseconds since Unix epoch                 |
| `dt.toIso8601()`                  | str            | `"2024-03-15T14:30:45Z"`; `…T10:30:45-04:00` in a zone |
| `dt.format(pattern)`              | str            | `"yyyy-MM-dd HH:mm:ss"` etc.                  |
| `dt.daysBetween(other)`           | int            |                                               |
| `dt.secondsBetween(other)`        | int            |                                               |

**`dt.inZone(zone)` — IANA timezone support**

Returns the same instant shown in the named IANA zone: `epoch_ms` is unchanged and
`offsetMinutes` is the zone's UTC offset at that instant, accounting for DST rules where
applicable.  The value carries an OFFSET, not the zone: `addHours` across a DST change
keeps it, and a December New York value plus `addMonths(6)` still prints `-05:00` in June,
so call `inZone` again on the result to re-read the zone.  The result is a
`DateTime?`: **nil for a zone the runtime's table does not hold**, never a silent
UTC answer.  A literal name outside the table is refused at `-c`, naming the
nearest real zone (`inZone("America/Phonix")` -> did you mean "America/Phoenix"?),
and so is a call with no argument; a name computed at run time is nil instead.
The offsets are the tz database's for today and later (tzdata 2026f): a zone that changed
its rules recently, such as Vancouver keeping summer time from 8 March 2026 or Almaty moving
to +05:00 in 2024, answers the new offset from the instant of the change. Earlier years are
modelled only as far back as each zone's current rules (US summer time since 2007, EU since
1996), so a date before that can be an hour off (GH-173).

**On the V route** the zone names are the same table's, and the offset is read from the tz
database itself: `ZONEINFO` if it is set (a folder of zone files or a `zoneinfo.zip`), then
the system's zone files (not on Windows), then the `zoneinfo.zip` of the V that built the
program, then a copy compiled into the program. A V-route program therefore answers from the
machine's own zone data where it has some. It is right for every year the database covers,
so the two routes can differ for a date before the table's rules, and for a zone whose
government changed it after the release's table was written. A zone in the table whose data
cannot be read stops the program, naming the zone; nil is only ever "no such zone".
The table's zones are listed in `docs/SURFACE.md`.  It is dead-stripped by the
linker when `inZone` is never called — **zero binary-size cost if unused**.

```zebra
var epoch = DateTime.fromEpoch(0)
var ny    = epoch.inZone("America/New_York")!   # a literal known zone: unwrap
print(ny.year)   # 1969
print(ny.hour)   # 19   (UTC-5 winter)
print(ny.toIso8601())        # 1969-12-31T19:00:00-05:00
print(ny.equals(epoch))      # true: the same instant

var summer = DateTime.of(2024, 7, 4, 12, 0, 0)
if summer.inZone("America/New_York") as ny_edt
    print(ny_edt.hour)   # 8   (UTC-4 summer DST)

def hourIn(dt: DateTime, zone: str): int
    return dt.inZone(zone)?.hour orelse -1   # a computed name may be unknown
```

**`DateTime.local()`** is the current instant with the machine's own UTC offset, as the OS
reports it (`GetTimeZoneInformation` on Windows, libc's `localtime_r` elsewhere,
which honours `TZ`; a system with no zone configured answers UTC).  A program that
calls it links libc.  `DateTime.now()` is UTC.

Supported DST rules: US (post-2007 EESA), EU, AU Eastern, New Zealand.
Representative zones (≈ 75 total):

| Zone                    | Std offset | DST          |
|-------------------------|------------|---------------|
| `"UTC"`                 | UTC+0      | no DST        |
| `"America/New_York"`    | UTC-5      | US DST (−4)   |
| `"America/Chicago"`     | UTC-6      | US DST (−5)   |
| `"America/Denver"`      | UTC-7      | US DST (−6)   |
| `"America/Los_Angeles"` | UTC-8      | US DST (−7)   |
| `"Europe/London"`       | UTC+0      | EU DST (+1)   |
| `"Europe/Paris"`        | UTC+1      | EU DST (+2)   |
| `"Asia/Tokyo"`          | UTC+9      | no DST        |
| `"Australia/Sydney"`    | UTC+10     | AU DST (+11)  |
| `"Pacific/Auckland"`    | UTC+12     | NZ DST (+13)  |

### `Http` / `HttpResponse`

| Call                                          | Returns         |
|-----------------------------------------------|-----------------|
| `Http.get(url)`                               | `HttpResponse?` |
| `Http.post(url, body)`                        | `HttpResponse?` |
| `Http.request(method, url, headers: {...}, body: s)` | `HttpResponse?` |
| `Http.json(url)` — GET, body parsed           | `JsonValue?`    |
| `Http.postJson(url, json)` — POST, reply parsed | `JsonValue?`  |
| `HttpResponse.ok(body)` / `.notFound(body)` / `.err(body)` | `HttpResponse` |
| `HttpResponse.new(status, body)` — **any status code** | `HttpResponse` |
| `r.status / r.text / r.headers`               | mixed           |
| `req.method / req.path / req.content / req.query` (handler arg) | `str` |
| `req.header(name)` (handler arg)              | `str?`          |
| `HttpRequest(method, path, content: "", query: "")` / `HttpRequest.new(...)` | `HttpRequest` |

Every client call returns nil when the request never completed (no connection, DNS,
TLS). An HTTP error status is not nil: a 404 is a response with `status == 404`.
On a client response `r.headers` is **not captured** -- it is always empty, whatever
the server sent; only the status and the body come back.

`Http.request` is the general call: any method, any headers, an optional body.

```zebra
var key = "..."
var r = Http.request("GET", "http://openai.api.tiiny/v1/models",
                     headers: {"Authorization": "Bearer " + key})
var s = Http.request("POST", "http://example.test/items", body: "{\"n\": 1}",
                     headers: {"Content-Type": "application/json"})
if r as resp
    print(resp.status)
```

- `method` is one of `GET POST PUT DELETE PATCH HEAD OPTIONS`, upper case. A literal
  outside that set is refused at `-c`; a computed one panics naming the method.
- After the URL every argument is named: `headers:` (a `HashMap(str, str)`, usually a
  dict literal) and `body:` (a `str`), either one without the other.
- A body on `GET` or `HEAD` is refused at `-c` for a literal method, and panics otherwise.
- `Host`, `Authorization`, `User-Agent`, `Content-Type`, `Connection` and
  `Accept-Encoding` REPLACE the values the client would send by itself (names match
  case-insensitively); every other header is added. A header name that is empty or holds
  `:` or a line break, or a value that holds a line break, panics naming the header --
  so text read from input cannot add a header of its own.
- A `HEAD` response has no body: `text` is `""`.

On the server side, `req.header(name)` returns the first header with that name
(case-insensitively), or nil. A request built with `HttpRequest(...)` has no headers,
so `header()` on it is always nil.

`HttpResponse.new(status, body)` is how you build a response with a status the
named factories do not cover — a 405, a 302, a 422:

```zebra
var r = HttpResponse.new(405, "method not allowed")
```

It was reachable but undocumented until 2026-08-08, and a framework author
shipped a 404 in place of a 405 for want of this line.  The bare-constructor
form `HttpResponse(405, "…")` is the same call (BUG-250, fixed 2026-08-20).

`Http.serve`'s handler receives an `HttpRequest` whose `method`, `path`,
`content` and `query` are ordinary `str`, so they compare with `==` like any other string.

A handler can be tested without starting a server by building the request yourself:
`HttpRequest(method, path, content: "", query: "")`. `method` and `path` are required;
the others default to `""`. `HttpRequest.new(...)` is the same constructor, matching
`HttpResponse.new`.

```zebra
def route(req: HttpRequest): HttpResponse
    if req.path == "/hello"
        return HttpResponse.ok("hi ${req.query}")
    return HttpResponse.notFound("no ${req.path}")

def main()
    var r = route(HttpRequest("GET", "/hello", query: "name=zebra"))
    assert r.status == 200
```

### `Ws` — WebSocket client and server

`Ws.connect(url)` opens a WebSocket connection to `ws://` or `wss://` URLs.
`Ws.serve(port, handler)` runs a plain-TCP WebSocket server on `port`, calling
`handler` once per accepted connection. `recv()` blocks on the calling thread.

```zebra
# ── client ──────────────────────────────────────────────────────────────────
var conn = Ws.connect("ws://echo.example.com/ws")
if conn as ws
    ws.send("hello")
    var msg = ws.recv()
    if msg as m
        print(m)
    ws.close()

# ── server ───────────────────────────────────────────────────────────────────
Ws.serve(8765, def(ws: WsConn)
    var msg = ws.recv()
    if msg as m
        ws.send("echo: " + m)
    ws.close()
)
```

| Call                              | Returns      | Notes                                        |
|-----------------------------------|--------------|-----------------------------------------------|
| `Ws.connect(url)`                 | `WsConn?`    | `ws://` or `wss://`; nil on handshake failure |
| `Ws.serve(port, handler)`         | void         | Accepts in a loop; calls `handler(WsConn)` per client. Listens on 127.0.0.1; `host: "0.0.0.0"` for every interface |
| `ws.send(msg)`                    | void         | Send a UTF-8 text frame (RFC 6455)            |
| `ws.recv()`                       | `str?`       | Block until a message arrives; nil on close/error |
| `ws.close()`                      | void         | Send close frame and shut down the connection |

**Notes:**
- `wss://` (TLS) is supported for `Ws.connect`; `Ws.serve` uses plain TCP (put a reverse proxy for TLS serving).
- Client→server frames are automatically masked (RFC 6455 §5.3).
- Pings from the server are answered automatically with pong.
- `Ws.serve` frees the `WsConn` when the handler returns. If another thread sends on that
  connection, make sure no send is in flight when the handler returns. For example, put the
  client's "alive" flag and every `send` under one mutex, and clear the flag under it before
  returning. Otherwise a failed write lands in freed memory.
- `close()` may be called while another thread is in `recv()` on the same connection: the
  close frame goes out, and the reader returns nil once the peer answers it (BUG-682). A
  peer that never answers keeps that reader waiting.

### Networking — `Tcp`, `Udp`, `Net`

| Call                              | Returns         | Notes                              |
|-----------------------------------|-----------------|-------------------------------------|
| `Tcp.connect(host, port)`         | `TcpConn?`      |                                     |
| `Tcp.serve(port, handler)`        | void            | Accepts in a loop; calls `handler(TcpConn)` per client. Listens on 127.0.0.1; `host: "0.0.0.0"` for every interface |

**A server listens on this machine only, unless it names another address** (BUG-719). The
three servers -- `Http.serve`, `Ws.serve`, `Tcp.serve` -- take an optional `host:` and listen on
`127.0.0.1` without one, so a program started on a laptop is not reachable from the networks the
laptop is on. To be reachable, say so:

```zebra
Http.serve(8080, handle, host: "0.0.0.0")      # every IPv4 interface
Tcp.serve(9000, onConn, host: "192.168.1.20")  # one address of this machine
```

`host` is an IPv4 literal. A hostname is refused rather than resolved (a name can widen to
addresses nobody read), and IPv6 is refused as not supported yet: a literal at `-c`, a value
computed at run time when the server starts (it prints why and exits 1). An address this
machine does not have is refused the same way, with the OS's reason.

**A port one server holds is not shared with a second** (BUG-727). Starting a second server on
it prints `cannot listen on 127.0.0.1:<port>: AddressInUse` and the program **exits 1**; the
first keeps answering. That is the rule whenever a Zebra `main` owns the process. A
`--library-mode` script, or a Zig host calling the runtime's `_tcp_serve` / `_ws_serve` /
`_http_serve` itself, prints the same line and its `serve` **returns** instead, so a held port
never ends a host's process. The runtime tells them apart by `_zbr_main_tid`, which every
emitted non-library entry (`main`, a class `static main`, `zebra test`) sets first and no
library-mode emit sets. A port whose server has just stopped can be listened on again at once. (On
Windows the runtime binds exclusively; before this a second listen there succeeded silently and
the old server went on answering.)

A port is an ordinary `int` in every networking call (`Tcp`, `Ws.serve`, `Http.serve`,
`Udp`). One outside 0..65535 is refused by name and the call does nothing: `connect`
returns nil, a server returns, `send` skips, and `Udp.bind` stops the program (BUG-688).
| `Net.resolve(host)`               | `List(str)`     | Every address of `host`, IPv4 first, then IPv6; an IP literal answers itself. A failed lookup prints `net: cannot resolve "host": <reason>` and answers an empty list |

On a `TcpConn`:

| Call                    | Returns | Notes                                                     |
|-------------------------|---------|-----------------------------------------------------------|
| `conn.write(s)`         | void    | A write the peer refuses (it left, or reset) is dropped; the next `read()` returns `""` |
| `conn.read()`           | `str`   | Next available chunk; blocks until ≥1 byte, `""` at EOF    |
| `conn.readAll()`        | `str`   | Drains until the peer closes or resets; returns what arrived |
| `conn.readLine()`       | `str`   | Up to `\n` (strips `\r\n`) — delimiter-framed protocols     |
| `conn.readBytes(n)`     | `str`   | Exactly `n` bytes — length-framed protocols                |
| `conn.close()`          | void    |                                                           |

> **`read` vs `readAll` is the same split Go makes** (`Conn.Read` vs `io.ReadAll`), and
> the difference matters for servers. `read()` gives you the next chunk that arrived;
> `readAll()` waits for the peer to hang up. So the ordinary request/response shape is
> just:
>
> ```zebra
> def handler(conn: TcpConn)
>     var req = conn.read()
>     conn.write("reply: " + req)
>     conn.close()
> ```
>
> Reach for `readAll()` only when the sender closing IS the end-of-message signal — a
> client draining a response, say. Using it in a server deadlocks: it waits for the client
> to close while the client waits for the reply, and neither side errors.
>
> **A chunk is not a message.** `read()` returns what has arrived, which may be a partial
> message or several concatenated — TCP is a byte stream. When the protocol has a shape,
> frame it: `readLine()` for delimiter-framed, `readBytes(n)` for length-framed.
>
> `test/tcp_echo_roundtrip_test.zbr` exercises all four.

> **Concurrency caveat (`Tcp.serve`).** Each accepted connection is handled on its
> **own thread**, so handlers run *concurrently*. The handler is a non-capturing
> `fn(TcpConn)`, so the only state it can touch is module-global — and a
> module-global `Atomic`/`Mutex`/`HashMap` can't be initialized yet (see BUG-153).
> Until that lands, write handlers that are **stateless** or touch only
> single-writer state (i.e. drive the server with one client at a time). Sharing
> mutable state across concurrent connections will race. (BUG-154.)

#### `Udp` — datagram sockets

```zebra
# Send side: unbound socket (OS picks ephemeral port)
var s: UdpSocket = Udp.socket()
s.send("127.0.0.1", 9000, "hello")
s.close()

# Receive side: bind to a known port
var r: UdpSocket = Udp.bind(9000)
var data: str = r.recv(4096)   # returns up to 4096 bytes as str
r.close()
```

| Call                              | Returns     | Notes                                     |
|-----------------------------------|-------------|-------------------------------------------|
| `Udp.socket()`                    | `UdpSocket` | Unbound; OS picks ephemeral source port   |
| `Udp.bind(port)`                  | `UdpSocket` | Bound to `port` on all interfaces         |
| `sock.send(host, port, data)`     | void        | `host` must be an IP literal, not a name  |
| `sock.recv(max_bytes)`            | str         | Blocks until a datagram arrives           |
| `sock.close()`                    | void        |                                           |

- `Udp.socket()` and `Udp.bind()` both return a `UdpSocket`; the difference is whether the OS binds a listening port.
- `send` requires an IP-address literal (`"127.0.0.1"`, `"::1"`); use `Net.resolve` first if you have a hostname.

### `Csv` — RFC 4180 CSV

| Call                                     | Returns           | Notes                                              |
|------------------------------------------|-------------------|----------------------------------------------------|
| `Csv.parse(src)` / `Csv.parseFile(path)` | `CsvTable`        | Row 0 is the header; a file that cannot be read is a table of no rows |
| `t.rowCount()` / `t.colCount()`          | int               | The rows read, the header among them; the **first** row's fields |
| `t.header()` / `t.row(i)`                | `List(str)`       | The program's own copy. `row(0)` is the header; a negative `i` is 0, one past the end an empty list |
| `t.rows()` / `t.dataRows()`              | `List(List(str))` | Every row; every row but the header                |
| `t.get(row, name)`                       | str               | `row`'s field under the header's first column `name`; `""` when the header has none or the row is shorter |
| `CsvWriter()`                            | `CsvWriter`       | A reference, as a `StringBuilder` is: two names are one writer |
| `w.writeRow(fields)` / `w.build()`       | void / str        | A field holding `,` `"` CR or LF is quoted and its quotes doubled; every row ends CR LF |

A `CsvTable` or `CsvWriter` has no text of its own: `print(t)`, a `${w}` hole, `.toString()`
and `.join()` refuse one at `-c` (also inside a list, map, optional or class field), naming
what to show instead -- `t.rows()` or `t.get(row, name)`, `w.build()` (GH-161).

**What the reader does with text RFC 4180 does not describe**, held by `test/v_csv_test.zbr`
on both routes: a line with no field is no row; a carriage return outside quotes is dropped
wherever it stands, and kept inside them; a quote inside a bare field is an ordinary
character (`a"b` is one field); a quoted field that never closes runs to the end of the
text; text after a closing quote joins the same field, which goes on as a bare one
(`"ab"c,d` is `abc` and `d`, as Python's csv reader has it). An empty field before a
line's end is a field (`a,` then a line feed is two fields), so a row the writer wrote
reads back whole. Those last two are GH-159: until 2026-12-23 the empty field was lost and
the text after the quote landed in the next column.

### `Mime`, `Uri`, `Terminal`, `Timer`

| Call                              | Returns      | Notes                                       |
|-----------------------------------|--------------|----------------------------------------------|
| `Mime.fromExt(".png")`            | str          | MIME type by extension (with the dot)        |
| `Mime.toExt("image/png")`         | str          | Extension for a MIME type                    |
| `Uri.parse(s)`                    | `UriResult?` | nil if `s` does not parse; fields `scheme` `host` `path` `query` (str), `port` (int, 0 when absent) |
| `Terminal.isTty()` / `.width()` / `.height()` | bool / int | Is stdout a terminal; its size  |
| `Terminal.write(s)` / `.writeln(s)` | void       | Write to the terminal                        |
| `Timer.start()`                   | `Timer`      | `t.elapsed()` ms as float; `t.elapsedMicros()` int; `t.reset()` |

**What `Uri.parse` takes apart, and what it refuses.** The scheme is what stands before the
first `:` (an ASCII letter, then letters, digits, `+`, `-`, `.`); a text with no `:` or with
another scheme is nil. After `//` comes the authority, up to the first `/`, `?` or `#`. In
it the **last** `@` ends the user's part, so `http://a@b@c:9/` has the host `c`; a host in
brackets runs to the last `]` (`[::1]`, brackets kept); the last `:` after the user's part
and outside the brackets begins the port, so `http://h:80:90/` has the host `h:80` and the
port 90. A host is **1 to 254 bytes**: 255 is nil, and so is no host before a port
(`http://:80/`). An authority of nothing is allowed only before a path (`file:///etc/hosts`
has the host `""`; `http://` is nil). The port is a number of at most 65535, read as the
runtime's integer parser reads one: `+80` and `8_0` are 80, `-0` is 0, and no digits, a
letter, `_80`, `80_`, `-1` or 65536 make the whole text nil. The path runs to the first `?`
or `#`, the query from that `?` to the first `#`; the user's part and the fragment are not
kept. Nothing is decoded and no letter's case is changed.
`test/v_uri_test.zbr` is the contract, on both routes: it holds every answer above. On the
Zig route the parser is the building toolchain's `std.Uri.parse`, so a toolchain move can
move an answer (0.16 to 0.17 moved two: the `@` and the host's limit); when the fixture
moves, that is a CHANGELOG entry, not a silent change. The V route's parser is the
runtime's own.

### `Compress` — gzip compression

| Call                    | Returns      | Notes                              |
|-------------------------|--------------|------------------------------------|
| `Compress.gzip(data)`   | `str`        | gzip compress a string (bytes in a `str`) |
| `Compress.gunzip(data)` | `str?`       | gzip decompress; nil if the input is not gzip |

**On the V route** (`--target v`, since 2026-12-25) the two calls are V's own `compress.gzip`,
whose import and runtime section go into a program only when it names a `Compress` call. The
encoders differ, so the BYTES of a stream differ between the routes; the format is the same,
and each route reads the other's stream and any other encoder's (`test/v_compress_test.zbr`
reads one Python wrote). On both routes a stream whose CRC-32 or length field disagrees with
what it decodes to is nil (GH-169), as Python's `gzip` refuses it.

### `Log` — structured logging

| Call                              | Returns | Notes                                        |
|-----------------------------------|---------|----------------------------------------------|
| `Log.info(msg)`                   | void    | Timestamped info line to stderr              |
| `Log.warn(msg)`                   | void    |                                              |
| `Log.error(msg)`                  | void    |                                              |
| `Log.json(level, msg, data)`      | void    | JSON-lines format: `{"level":…,"msg":…,…}`   |
| `Log.setFile(path)`               | void    | Append each later `Log.json` line to `path` too (created if absent; the line still goes to stderr). `info`/`warn`/`err` lines are not written there. `""` closes it; a path that cannot be opened is said on stderr |

Also there, and held by `test/v_log_test.zbr` on both routes: `Log.debug(msg)` and
`Log.err(msg)` (`Log.error` is the same call); `Log.setLevel("debug" | "info" | "warn" |
"err")` (`"error"` is `"err"`), under which lower lines are not written (it starts at
`"info"`); `Log.setOutput("stdout" | "stderr")`; `Log.timestamp(false)` for lines without
the stamp. A line is `[INFO ] msg`, or `[INFO  1798037471] msg` with the stamp, the Unix
second. A literal word that is not a level or a stream is refused at `-c`; a word held in
a variable is read at run time, and one that is neither stops the program naming it, on
both routes.

### `Crypto` — cryptographic primitives

| Call                                      | Returns | Notes                             |
|-------------------------------------------|---------|-----------------------------------|
| `Crypto.encrypt(key, plaintext)`          | str     | AES-256-GCM; hex-encoded nonce+tag+ciphertext (key FIRST — test/crypto_test.zbr). One format on both routes: `--target v` opens what the Zig route sealed and the reverse (test/v_cipher_test.zbr opens OpenSSL's) |
| `Crypto.decrypt(key, ciphertext)`         | `str?`  | Returns nil on auth failure        |
| `Crypto.deriveKey(password, salt)`        | str     | HKDF-SHA256; 32-byte key as 64 hex chars (implemented 2026-09-10, BUG-398) |
| `Crypto.randomToken(n)`                   | str     | n bytes from the OS's secure random source, as 2n hex chars. For session tokens and CSRF tokens; `Random.bytes` is NOT (a seeded program repeats it). n < 1 panics |
| `Crypto.hashPassword(pw)`                 | str     | argon2id, OWASP parameters (19 MiB, 2 passes, 1 lane), as a PHC string `$argon2id$v=19$m=19456,t=2,p=1$<salt>$<hash>` carrying its own random salt. Store the whole string. ~35 ms in a `--release` build, ~10x that in Debug |
| `Crypto.verifyPassword(pw, phc)`          | bool    | true when `phc` is that password's hash. Verifies standard argon2 PHC strings from other implementations too (pinned against OpenSSL). A malformed string, or one asking for over 1 GiB / 100 passes / 64 lanes, is `false` -- the same as a wrong password, and refused before any hashing |
| `Crypto.equal(a, b)`                      | bool    | Compares in time that does not depend on WHERE two equal-length strings differ: use it for tokens and MACs, not `==`. Different lengths return false at once |

```zebra
var stored = Crypto.hashPassword(pw)            # at sign-up; keep `stored`
if Crypto.verifyPassword(attempt, stored)      # at login
    var sid = Crypto.randomToken(32)           # 64 hex chars, for the session cookie
```

The working memory of a password hash (~19 MiB) is freed after each call, so a server
hashing on every login does not grow. One limit inherited from Zig 0.17's argon2: the
final comparison inside `verifyPassword` is not constant-time (the salted hash it compares
is not something an attacker can steer).

### `Atomic(T)` — lock-free atomic cells

```zebra
var counter = Atomic(int)(0)
counter.add(1)
var v = counter.load()
```

| Call                   | Returns | Notes                           |
|------------------------|---------|---------------------------------|
| `Atomic(T)(init)`      | `Atomic(T)` | Create cell with initial value |
| `a.load()`             | T       | Atomic read (seq-cst)           |
| `a.store(v)`           | void    | Atomic write (seq-cst)          |
| `a.add(n)` / `sub(n)`  | T       | Fetch-and-add; returns **old** value |
| `a.swap(v)`            | T       | Atomic exchange; returns old    |

Supported types: `int`, `bool`.

All operations use **sequentially-consistent** memory ordering (Zig
`.seq_cst`).  This is the safest and least surprising choice; for
high-throughput scenarios where relaxed ordering would suffice, use `zig"…"`
to call Zig's `@atomicRmw` directly.

**`Atomic` vs `Chan`:**

| | `Atomic(T)` | `Chan(T)` |
|---|---|---|
| Best for | Shared counters, flags, one-shot signals | Producer/consumer pipelines |
| Blocking | Never | `send` blocks when full; `recv` blocks when empty |
| Ordering | Implicit seq-cst | Message order preserved |

```zebra
# One-shot "done" flag — VERIFIED WORKING 2026-08-03:
var done = Atomic(bool)(false)
sys.go(def()
    capture
        var done: Atomic(bool) = done
    doWork()
    done.store(true)
)
while not done.load()
    sys.sleep(10)
```

> **Corrected 2026-08-03.** These examples were written as `sys.go(lambda …)`; `lambda`
> is **not a Zebra keyword** and none of them compiled. The form is `def(params)`, and
> captures must be declared in an explicit `capture` block — see the `sys.go()` section
> below for the full correction.
>
> A **shared-counter** example using `total.add(1)` was removed rather than repaired: an
> `Atomic(T)` used through an UNANNOTATED local once mis-resolved `.add()` to
> `.append()` (BUG-246, fixed 2026-08-26). Both `var a = Atomic(int)(0)` and the
> annotated form work.
> (**BUG-246**). `store`/`load` are unaffected, which is why the flag example above stands.
> For accumulating across threads, use `Chan(T)` and sum on the receiving side.

### `ThreadPool(n)` — bounded worker pool

```zebra
var pool = ThreadPool(4)
pool.submit(def() = doWork())   # single-line lambda body needs `=`
pool.wait()                    # blocks until all submitted tasks complete
```

| Call                    | Notes                                         |
|-------------------------|-----------------------------------------------|
| `ThreadPool(n)`         | Create pool with `n` worker threads           |
| `pool.submit(def() ...)` | Queue a zero-parameter function for async execution |
| `pool.wait()`           | Block until all queued tasks finish           |

### `Path` — path utilities

| Call                          | Returns | Notes                              |
|-------------------------------|---------|-------------------------------------|
| `Path.join(a, b)`             | str     | Join path segments (OS separator)   |
| `Path.dirname(p)`             | str     | Parent directory component          |
| `Path.basename(p)`            | str     | Filename without directory          |
| `Path.ext(p)` / `extension(p)` | str   | Extension including dot (e.g. `.zig`) |
| `Path.stem(p)`                | str     | Basename without extension          |
| `Path.isAbsolute(p)`          | bool    |                                     |
| `Path.absolute(p)`            | str     | Resolve relative path to absolute   |

### `Http.serve` — HTTP server

```zebra
def handle(req: HttpRequest): HttpResponse
    if req.path == "/hello"
        return HttpResponse.ok("Hello, Zebra!")
    return HttpResponse.notFound("not found")

def main()
    Http.serve(8080, handle)      # http://127.0.0.1:8080/ -- this machine only
```

`Http.serve` listens on 127.0.0.1 unless given `host:` -- `Http.serve(8080, handle, host:
"0.0.0.0")` to answer on every interface (BUG-719; the rules are under "Networking" above).

The handler takes the request and RETURNS the response (`-c` refuses any other shape,
BUG-685): `HttpResponse.ok(body)`,
`HttpResponse.notFound(body)`, or `HttpResponse.new(status, body)` for any other status.
`resp.withHeader(name, value)` returns a NEW response with one more header line (the
response is a value; the original is unchanged), e.g.
`return HttpResponse.new(303, "").withHeader("Location", "/tasks")`, on a local or chained
onto the constructor (BUG-700, fixed 2026-11-12); `HttpResponse(status, body)` is the same
constructor as `HttpResponse.new` (BUG-741). Because the original is unchanged, a
`r.withHeader(..)` standing alone as a statement would drop the header and is refused:
write `r = r.withHeader(..)` or `return r.withHeader(..)` (BUG-742). The server sends
`Content-Type: text/html; charset=utf-8` unless the handler sets its own Content-Type
(BUG-698). Read a request header with `req.header(name)`.

The server refuses some requests itself, before the handler runs: a request
claiming a body over **1 MB** gets `413 Content Too Large`, and a header block over 16 KB
gets `431 Request Header Fields Too Large` (BUG-699). A request it cannot read as sent gets
`400 Bad Request` (BUG-735): a request line that is not `METHOD target HTTP/version`, a target
that does not start with `/` (or is not `*` or an absolute URL) or holds a control byte, a
header line with no colon or with a space before it, a bare CR or LF or a NUL in a header, a
Content-Length that is not digits only, two Content-Lengths that disagree, a body shorter
than its Content-Length, and lines ended by a bare LF. A `Transfer-Encoding` (chunked bodies)
gets `501 Not Implemented`. A response header whose name is not a token or whose value holds
CR or LF is never written: the client gets `500 Internal Server Error` and stderr names the
header (BUG-736). The 1 MB limit is fixed. There is no read
deadline yet: each connection runs on its own thread, and a client that sends slowly
holds that thread. A handler that panics ends the whole server process, unless the
server was started with `restart: true` (below). Bytes that are not UTF-8 no longer crash
it (`chars()` yields escape chars, BUG-703), but a handler that treats a path as text should
still check `s.isValidUtf8()` on the path, query and body first and answer 400.

#### `restart: true` -- start the server again when it crashes

```zebra
def main()
    Http.serve(8080, handle, restart: true)              # host: may come before or after
```

The process that makes this call becomes a **supervisor**: it never listens, and runs the
program again as the **server process**, restarting it when it crashes (BUG-701). The client
whose request crashed it gets a closed connection, not an answer; the next connections reach
the new server process after a short delay. What to know before relying on it:

- **The server process runs `main` again from the top.** Everything before the call runs once
  in the supervisor and again in every server process, so keep it to setup that may repeat
  (opening a database, building routes).
- **Every module-level `var` starts over on each restart**: caches, counters, and anything a
  handler accumulates. A **rate limit** or a failed-sign-in count kept in memory is reset by
  anyone who can crash the server -- keep it in Sqlite, which survives the restart.
- Call it from `main`'s own thread, once per program. A call from a `sys.go` thread, a second
  call, or a `--library-mode` build is refused at run time with the reason.
- **When it stops instead of restarting:** a handler's `sys.exit(0)` stops the supervisor with
  exit 0; a server that cannot listen (a held port, a host that is not this machine's) stops it
  with **exit 98** after printing why; Ctrl-C stops both. Any other end -- a panic, a crash,
  another exit code -- restarts it, after 100 ms, doubling per crash. The sixth crash inside
  60 s stops the supervisor with exit 1. Each restart is printed on stderr with the exit code
  and how long the server ran.
- Killing the supervisor ends the server process too (on Windows a Job object, on Linux
  `PR_SET_PDEATHSIG`, on macOS within a second), so the port is not left held.
- `sys.args()` and the environment are passed through unchanged, plus `ZEBRA_SERVE_CHILD`,
  which marks the server process; a handler that calls `sys.exit(98)` stops the supervisor as
  if the port were held.

`Ws.serve` and `Tcp.serve` take no `restart:`. Design and rules:
`docs/design/http_serve_recovery.md`.
(Corrected 2026-09-25: this section showed a `def(req, res)` handler writing into `res`,
which does not build.)

### `Progress` — terminal progress bars

```zebra
var pb = Progress.bar(100, "loading")
for item in items
    pb.tick()
pb.done()
```

### `Reflect` — Tier 1 reflection

```zebra
Reflect.className(obj)               # str — class name
Reflect.fieldNames(obj)              # []str — field names
Reflect.fieldTypes(obj)              # []str — field type strings
Reflect.hostKind(x)                  # str — substrate category of x's static type
```

`Reflect.hostKind(x)` returns the language-neutral Zig substrate category of `x`'s
compile-time type: `"nil" | "bool" | "int" | "float" | "string" | "function" |
"ref"`. Resolved at comptime via `@typeInfo(@TypeOf(x))` (zero runtime cost;
`@TypeOf` does not evaluate its operand, so a call expression is side-effect-safe).
It's the substrate primitive for dynamic-language interop — per-language type-name
mappings (Luau's `"number"`/`"table"`/…, JS's …) live in the *consumer*, keeping
the compiler free of any source-language knowledge. See `docs/design/dynamic_interop.md`.

See §25 for `@reflectable` + `Json.parseStrict` (Tier 3).

**On the V route** (`--target v`, since 2026-12-25) `Reflect` is answered where the program
is written, from the class's declaration, and a `Progress` bar draws on a terminal's standard
error and nowhere else; a program prints the same lines on both routes. An instance of a
generic class is named by its Zebra spelling (`Pair(str, int)`), the spelling agreed for
both routes, which the Zig route does not print yet (it answers `unknown`). An interface
value answers with the class it holds, as on the Zig route. Refused at emit by name:
`hostKind` of a function value and the fields of an instance of a generic class. (The text
of a bar and `Reflect` of a value that is not an object are the checker's to refuse, for
both routes.)

---

## 32. SIMD vector types

Zebra supports SIMD vector types using the `{elemType}x{lanes}` naming
convention (Rust portable-simd style).  They compile directly to Zig
`@Vector(N, T)` and are supported on x86-64 (SSE2/AVX2/AVX-512) and
AArch64 (NEON) via Zig's automatic LLVM lowering.

### Type names

| Zebra type   | Zig type          | Typical width      |
|--------------|-------------------|--------------------|
| `f32x4`      | `@Vector(4, f32)` | 128-bit (SSE/NEON) |
| `f32x8`      | `@Vector(8, f32)` | 256-bit (AVX2)     |
| `f32x16`     | `@Vector(16, f32)`| 512-bit (AVX-512)  |
| `f16x8`      | `@Vector(8, f16)` |                    |
| `i32x4`      | `@Vector(4, i32)` | 128-bit            |
| `i16x16`     | `@Vector(16, i16)`|                    |
| `u8x32`      | `@Vector(32, u8)` | 256-bit            |
| `i64x2`      | `@Vector(2, i64)` |                    |

Element types: `f16`, `f32`, `f64`, `i8`, `i16`, `i32`, `i64`,
`u8`, `u16`, `u32`, `u64`.  Any positive lane count is accepted.

### Operations

```zebra
# Constructor — list each lane value
var a: f32x8 = f32x8(1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0)

# Splat — broadcast a scalar to all lanes
var zero: f32x8 = f32x8.splat(0.0)

# Load N lanes from a List at an offset (the hot-loop form)
var vec = List(f32)()            # …filled with at least offset+N elements
var v: f32x8 = f32x8.load(vec, offset)
# 1-arg form loads offset 0 from an already-sliceable value:  f32x8.load(slice)

# Native arithmetic — element-wise, same type
var b: f32x8 = a + zero
var c: f32x8 = a * a
var d: f32x8 = a - b
var e: f32x8 = a / f32x8.splat(2.0)

# Reduction — collapse to scalar
var s:  float32 = a.sum()          # @reduce(.Add, a)
var mx: float32 = a.max_element()  # @reduce(.Max, a)
var mn: float32 = a.min_element()  # @reduce(.Min, a)

# Dot product
var dp: float32 = a.dot(b)         # @reduce(.Add, a * b)

# Type annotations use the SIMD type name directly
var iv: i32x4 = i32x4(10, 20, 30, 40)
var isum: int32 = iv.sum()

# Comparison → a MASK, `boolxN` (@Vector(N, bool)); lane-wise, native Zig
var m: boolx4 = iv > i32x4.splat(15)      # {false, true, true, true}
var n: int = m.count()                    # lanes that are true → 3
var some: bool = m.any()                  # @reduce(.Or)
var every: bool = m.all()                 # @reduce(.And)
var picked: i32x4 = m.select(iv, i32x4.splat(0))   # where m take iv, else 0

# Lane-wise min / max between two vectors (the reductions above are max_element/min_element)
var lo: i32x4 = iv.min(i32x4.splat(25))
var hi: i32x4 = iv.max(i32x4.splat(25))

# Lane conversion between vector types of the same width: i16x16.cast(u8vec)
# (int↔int narrows/widens, float↔float, int→float, float→int)
var wide: i16x16 = i16x16.cast(u8x16.splat(200))

# A splat narrows or widens its scalar to the lane type, so an `int` variable
# splats into u8 lanes (until 2026-09-18 that was zig's "expected u8, found i64")
var seven: int = 7
var s8: u8x16 = u8x16.splat(seven)
```

A value that does not fit an integer lane **traps**, in every build mode, as `n.toInt8()` and
`f.toInt()` do: `u8x16.splat(300)` stops with `integer conversion out of range: 300 does not fit
in byte`, a lane of 3e9 cast to `i32x4` with `float conversion out of range: 3e9 does not fit in
int32`. A float lane truncates toward zero when it fits (`-1.5` → `-1`). `sum()` and `dot()` on
integer lanes trap when the total does not fit the lane type (`integer overflow: sum() is 320,
which does not fit in byte`), as a scalar `+` does. Until GH-81 these were unchecked: wrong
lanes in a `--release` build, and a sum that wrapped in every build.

The V route (`--target v`) has no vector types: a program that names one is refused at emit
by the type's name (`the type u8x16 (a SIMD vector: the V route has no vector types)`) and
nothing is written.

Integer-lane `/` truncates (`@divTrunc`), as for scalars. A vector receiver is a
**closed table**: an unknown method (`v.summ()`) is refused in the front end, and the mask
methods (`select/any/all/count`) belong to `boolxN` while the reductions and `min`/`max`
belong to the numeric vectors -- calling one on the other is refused too.

### Feeding computed data into SIMD

`f32x8` lanes are `f32`, so computed `float` (f64) values must be narrowed. Store
vectors in `List(float32)` (or `List(f32)`) and build lanes from them:

```zebra
var vec = List(float32)()        # or List(f32)
for x in raw_f64_values
    vec.add(x.toFloat32())       # f64 → f32 (also works on int / str)

# load 8 lanes from the list at an offset (pad the list to a multiple of 8)
var v: f32x8 = f32x8.load(vec, o)
var dot: float32 = v.dot(v)
var back: float = dot.toFloat()  # f32 → f64 widening
```

`.toFloat32()` narrows a `float`/int/`str` to `f32`; `.toFloat()` widens an `f32`
back to `float` (f64). A reduction (`.sum()`/`.dot()`) works on an un-annotated
`var v = f32x8(...)` too — the annotation is optional.

### Notes

- SIMD types use Zig/C short names (`f32`, `i16`) not Zebra long names
  (`float32`, `int16`) as the element prefix. Both spellings now work as
  `List` element types (`List(f32)` ≡ `List(float32)`).
- Arithmetic operators (`+`, `-`, `*`, `/`) are element-wise; comparison operators
  (`== != < <= > >=`) are element-wise too and produce a `boolxN` mask (2026-09-18).
- Not yet supported: `and`/`or`/`not` on masks (use `select`), and `shuffle`/permutes.
- Selfhost parity (for `selfhost/*.zbr` round-trip) is tracked as a future sprint.

### CPU target and SIMD width

By default Zebra compiles for the SSE2 baseline (`x86_64` generic target), which
runs on any x86-64 machine but limits SIMD operations to 128-bit (`f32x4`, `i32x4`).
Wider types like `f32x8` or `f32x16` compile and run at baseline, but LLVM
decomposes them into multiple narrower instructions — correct, but not optimal.

Use `--cpu` to control the target CPU:

```bash
zebra file.zbr                       # SSE2 baseline — always correct
zebra --cpu=native file.zbr          # host CPU features — fastest, but host-only binary
zebra --cpu=x86_64+avx2 file.zbr     # explicit AVX2 — optimal f32x8; runs on any AVX2 machine
zebra --cpu=x86_64+avx512f file.zbr  # AVX-512 — SIGILL on AVX2/SSE2 machines
```

**SIGILL hazard**: compiling with a wide CPU target (`+avx512f`) and running on a
narrower machine (AVX2 or SSE2) produces `SIGILL` at runtime — Zig/LLVM bakes the
instruction set into the binary at compile time.  `--cpu native` is safe only when
the binary will run on the same machine (or an identical micro-architecture) that
compiled it.

Runtime CPU dispatch (detect features at startup, select best kernel) is a post-1.0
item tracked in `NEXT_STEPS.md §9`.

## 33. Test module — `zebra test`

Zebra has a built-in test runner invoked with `zebra test <file.zbr>`.

### Writing tests

Any top-level zero-parameter function whose name starts with `test_` is
automatically discovered and run:

```zebra
def test_addition()
    assert 1 + 1 == 2
    assert 0 != 1

def test_strings()
    assert "hello" == "hello"
    assert "foo" != "bar"

def test_booleans()
    assert 5 > 3
    assert not (1 > 2)
```

### Assert statements

One statement, `assert <expr>` (optionally `assert <expr>, "message"`). When the
expression is a comparison (`== != < <= > >=`) the failure names both sides:

```
FAIL: test_addition: assert failed at math_test.zbr:2: left == right -- left: 3, right: 2
```

Inside a `test_*` function a failing assert is that test's verdict (`error.ZebraError`,
the run continues); elsewhere it panics with the same text. Test functions are
automatically typed `anyerror!void` — no `throws` needed. (`assert_eq`, `assert_ne`,
`assert_true`, `assert_false` were keywords until 2026-09-15; they are ordinary
identifiers now — rewrite `assert_eq a, b` as `assert a == b`.)

### Running tests

```bash
zebra test path/to/test_file.zbr
```

Output (on stderr):
```
RUN: test_addition
PASS: test_addition
RUN: test_strings
PASS: test_strings
RUN: test_booleans
FAIL: test_booleans: assert failed at test_file.zbr:11: left > right -- left: 1, right: 2

2 passed, 1 failed
```

Exit code is `0` on all-pass, `1` if any test failed. Every assertion form fails
the TEST, not the process: the `assert_*` family and — inside a `test_*` fn — a
plain `assert` too (`FAIL: name: assert failed at file.zbr:NN`, or the message
you gave it: `assert cond, "why"`), so the run continues to the next test and
prints the summary. (Until BUG-386, 2026-09-09, a plain `assert` in a test
panicked the whole run at the first failure.) Outside a test fn `assert` is still
the process-ending check it always was.

```bash
zebra test --list  file.zbr             # label<TAB>line per test that would run; no build
zebra test --only test_a,Calc.test_b file.zbr   # run only the named tests
```

`--list` uses the harness's own inclusion rule, so it prints exactly what a run
would execute (a `def test_x(n: int)` has a parameter and is not a test; a
non-static `test_*` method inside a class is not one either). `--only` takes a
comma-separated list of printed labels (`Calc.test_b`) or bare names (`test_b`)
and composes with `--tag`. Both exist for the IDE's tests pane.

### Coverage (2026-09-23)

```bash
zebra test --coverage file.zbr        # run the tests, then write zebra-coverage.json
zebra --coverage prog.zbr             # the same for a program's own run
ZEBRA_COVERAGE_OUT=out.json zebra --coverage prog.zbr
```

Line coverage from the compiler's own instrumentation: with `--coverage` every statement
bumps a counter beside the `// zbr:` source-map marker codegen already emits, and the
program writes the counts on exit -- including `sys.exit`, and including every module it
`use`s. Nothing to install, every platform. The file is one map per source file, keyed
by line, value the count; the key set is the instrumented set, so a line absent from
the map is not a statement:

```json
{"version": 1, "files": {"helper.zbr": {"lines": {"3": 3, "6": 0}},
                         "main.zbr": {"lines": {"4": 1, "5": 0, "7": 1}}}}
```

Statement coverage, not branch coverage: an arm's first statement is what tells you the
arm ran. The IDE reads this file for its Coverage pane and line colouring. Each run
overwrites the file (no merging across `--only` runs yet).

### Filtering tests with `@tag`

Apply one or more string tags to a test function:

```zebra
@tag("unit", "math")
def test_addition()
    assert 1 + 1 == 2

@tag("integration")
def test_database()
    assert db_ping()
```

Run only the tests whose tags include a given value:

```bash
zebra test --tag unit path/to/test_file.zbr
```

**Automatic tags** are applied without any annotation:

| Auto-tag | Applies to |
|----------|-----------|
| File stem | All tests in the file (e.g. `foo_test` for `foo_test.zbr`) |
| Class/struct name | `static def test_*()` methods inside that class/struct |

So given a file `math_test.zbr` containing:

```zebra
class Arithmetic
    @tag("unit")
    static def test_add()
        assert 2 + 2 == 4
```

Running `zebra test --tag math_test` runs every test in the file; running
`--tag Arithmetic` runs only tests inside the `Arithmetic` class; running
`--tag unit` runs only tests explicitly tagged `"unit"`.

### Notes

- Test files should not define `def main()` — the test runner generates its
  own entry point automatically.
- `def main()` is silently suppressed when compiling in test mode.

## 34. Tuple / multi-return

Functions can return multiple values via a tuple return type.

```zebra
def minmax(a: int, b: int): (int, int)
    if a < b
        return (a, b)
    return (b, a)

def main()
    # Positional destructure
    var (lo, hi) = minmax(7, 3)
    print(lo)   # 3
    print(hi)   # 7

    # Hold as a tuple value, then index
    var t = minmax(1, 9)
    print(t.0)  # 1
    print(t.1)  # 9
```

### Rules

- Tuple return type: `(T1, T2, …)` with two or more elements.
- Tuple literal: `(expr1, expr2, …)` — same syntax as grouped-expression but with a comma.
- Positional destructure: `var (x, y) = f()` — binds each name to the matching element.
- Index access: `t.0`, `t.1` — integer literal after `.`, zero-based. `t[1]` is refused at
  compile time (BUG-781): each element has its own type, so there is no `[...]`, literal or computed.
- Mixed types are supported: `(str, int)`, `(float, bool)`, etc.
- `List((T1, T2))` stores tuples in a list; iterate with `for a, b in list` (see §10).
  - Declared or inferred, the loop destructures (GH-63; until 2026-12-08 an INFERRED tuple list
    silently iterated (index, element)).
  - Name every field: with 3-tuples, `for a, b in list` is refused at `-c` ("the tuples in this
    list have 3 fields and the loop names 2"), and so is naming more names than fields. `_` skips
    a field you do not need: `for a, b, _ in list`.

### Several targets at once (GH-92)

```zebra
def fib(n: int): int
    var a = 0
    var b = 1
    for i in 0..n
        a, b = b, a + b        # Python's spelling
    return a

def main()
    var xs = [10, 20, 30]
    xs[0], xs[2] = xs[2], xs[0]
    var lo = 0
    var hi = 0
    (lo, hi) = (hi, lo)        # the spelling of `var (x, y) = ...`
    var n = 0
    n, _ = (fib(10), 0)
    print(n)                   # 55
```

- The whole right side is evaluated first, then each target is assigned in order, so
  `a, b = b, a` swaps. An element target's index is read after the right side:
  `i, ys[i] = 1, 9` sets `ys[1]`.
- Targets are names, fields (`p.x`, `.x`) and elements (`xs[i]`). `_` skips a value.
- The right side is a list of values (`b, a + b`), a tuple literal, or any expression of tuple
  type, such as a call that returns `(int, int)`. A written-out list needs one value per target.
- These are refused at `-c`, each naming the place:
  - a name assigned twice;
  - a nested target (`a, (b, c) = ...`);
  - a compound operator (`a, b += 1, 2`);
  - a target that is not a name, field or element;
  - every target `_`.
- `var (x, _) = f()` skips a value the same way (it reached Zig as `const _` before).
- It is lowered to `var (t0, t1) = <right side>` with hidden names, then `a = t0`, `b = t1`, so
  every rule for a plain `=` (`const`, parameters) applies to each target. One gap comes with it:
  a plain `=` is not type-checked at `-c` yet (#95). A mismatched value builds as far as Zig,
  which refuses it at the Zebra line.

### Zig mapping

`(T1, T2)` maps to `struct { T1, T2 }` (Zig anonymous tuple struct).
`(a, b)` maps to `.{ a, b }`.
`t.0` maps to `t.@"0"`.

## 35. Channels and threads — `Chan(T)` + `sys.go()`

### Chan(T)

`Chan(T)` is a thread-safe buffered channel. Construct with a capacity:

```zebra
var ch: Chan(int) = Chan(int)(4)   # capacity 4
```

| Method | Returns | Description |
|--------|---------|-------------|
| `ch.send(val)` | `void` | Send a value; blocks when full |
| `ch.recv()` | `int?` | Receive a value; blocks when empty; `nil` when closed + empty |
| `ch.tryRecv()` | `int?` | Non-blocking receive: a value if one is ready now, else `nil` |
| `ch.recvTimeout(secs)` | `int?` | Receive within `secs` (a float); `nil` on timeout (or closed + empty). A negative `secs` is a zero wait, one too long for any clock (`inf` included) waits with no deadline, and a NaN `secs` traps (`Chan.recvTimeout: the timeout is nan`) |
| `ch.close()` | `void` | Signal no more values; recv drains remaining then returns nil |

`tryRecv` and `recvTimeout` let a receiver stay responsive instead of blocking
forever. A common pattern — merge a work channel with a timer tick so a loop
wakes on *either* a message or a deadline (e.g. debounced processing):

```zebra
var ch: Chan(int) = Chan(int)(8)
while true
    var msg: int? = ch.recvTimeout(0.2)   # wake on a message OR after 200ms
    if msg as m
        handle(m)
    else
        onIdleTick()                       # timed out — no message this window
```

`recvTimeout` is poll-based (~2ms granularity), which is ideal for timeouts and
debouncing; it is not meant for sub-millisecond latency.

For channels, the `<-` operator is syntactic sugar (`<-` is channel
send/receive ONLY since 2026-07-02; arena copy-out uses `<<-`):

```zebra
ch <- 42          # send: ch.send(42)
var v: int? = nil
v <- ch           # recv: v = ch.recv()
```

### sys.go()

`sys.go(def() …)` spawns a fire-and-forget background thread.

> **Corrected 2026-08-03.** This section previously wrote every example as
> `sys.go(lambda …)`. **`lambda` is not a Zebra keyword** and none of these compiled —
> `sys.go(lambda  var _ = t.add(1))` fails with *"'var' is a statement keyword and can't
> be used as an expression here"*, and the block form fails at `lambda` itself. The
> anonymous-function syntax is `def(params)`. Verified by running each form; the working
> shape is also what `test/chan_thread_test.zbr` has always used.

```zebra
sys.go(def()
    capture
        var ch: Chan(int) = ch
    ch.send(1)
    ch.send(2)
    ch.close()
)
```

**Captures must be declared explicitly** in a `capture` block, contrary to what this
section used to claim. Implicit capture is a compile error here:

```zebra
var t = Atomic(int)(0)
sys.go(def()
    var _ = t.add(1)      # error: 't' not accessible from inner function
)
```

A capture copies the **variable** into the thread closure at spawn time. For a value (`int`,
`float`, `bool`, `str`, a struct, a tuple) that is an independent copy; for a **reference**
-- a class instance, a `List`, `HashMap` or `Set` -- the thread gets the same object, shared
with the spawner (since containers became references, 2026-10-06). Shared means visible
both ways and **unsynchronised**: only a `Chan`, `ThreadPool.wait()` or an `Atomic` orders a
write before a read (`docs/design/memory_model.md`). Capture `xs.copy()` for an independent container. Re-declaring with
the same name (`var ch: Chan(int) = ch`) is the standard idiom.

> **Fixed 2026-08-26 (BUG-246):** an `Atomic(T)` in an UNANNOTATED local used to
> mis-resolve `.add()` to `.append()`
> (`no field or member function named 'append' in '_Atomic(i64)'`) — the BUG-120 rewrite
> heuristic firing inside a `capture` block. See **BUG-246**. Use `Chan(T)` for
> thread-to-thread values until it is fixed, as the producer/consumer example below does.

### Producer / consumer pattern

```zebra
var ch: Chan(int) = Chan(int)(4)

sys.go(def()
    capture
        var ch: Chan(int) = ch
    for i in 1..5
        ch.send(i)
    ch.close()
)

var sum: int = 0
var done: bool = false
while not done
    var v: int? = ch.recv()
    if v as n
        sum = sum + n
    else
        done = true
# sum == 10  (1..5 is 1, 2, 3, 4 -- the upper bound is excluded)
```

### Notes

- `Chan(T)` uses page-allocator; do not use inside short-lived `allocate` blocks.
- Closing an already-closed channel is a no-op.
- Sending to a closed channel panics at runtime. A sender already BLOCKED on a full
  channel when it is closed returns without delivering its value.
- A capacity of `0` is a rendezvous: `send` returns only after a receiver has taken the
  value.
- A class instance or container sent on a channel is the **same object** on the receiving
  side, not a copy -- send `xs.copy()` (shallow) or a `<<-` deep copy for an independent
  one. A reference received this way still points into the SENDER's allocator, so do not
  send one allocated inside an `allocate` block that ends before the receiver is done.
- `sys.go()` accepts any zero-parameter lambda (with or without captures).
- Threads are detached — no join mechanism yet; use a channel to signal completion.

### ThreadPool

`ThreadPool` runs a bounded set of worker threads and distributes submitted tasks among them.

```zebra
var pool: ThreadPool = ThreadPool(4)   # 4 worker threads
var counter: Atomic(int) = Atomic(int)(0)

var i: int = 0
while i < 8
    pool.submit(def()
        capture
            var counter: Atomic(int) = counter
        var _: int = counter.add(1)
    )
    i = i + 1

pool.wait()              # blocks until all submitted tasks complete
print(counter.load())     # 8
```

**Notes:**
- `ThreadPool` is a plain type (not generic); the thread count is a constructor argument.
- `pool.submit(def() ...)` accepts any zero-parameter function literal; variables it uses
  from outside must be declared in its `capture` block, as with `sys.go`.
- `pool.wait()` blocks until all in-flight tasks finish.
- **Submit after `wait` is supported** — calling `submit` after `wait` returns queues more
  work; a subsequent `wait` blocks on those new tasks.  The pool is reusable.
- Workers are spawned at construction and run until the program exits; there is no
  shutdown or join (Zebra has no garbage collector).
- `ThreadPool` uses `page_allocator`; do not use inside short-lived `allocate` blocks.
- **On `--target v`** the pool keeps the same promises (a fixed set of workers, a queue without a bound, `wait` and then more
  work, a task that submits a task): its workers are V threads and a task is a V closure. `ThreadPool(0)` has one worker on
  both routes.
- **A panic in a task ends the whole program**, exactly as a panic anywhere does -- `wait()`
  never returns. (Corrected 2026-10-06: this note said only the worker thread terminated;
  a task indexing past the end of a list was run and the process exited with the panic.)
  Validate inputs before submitting.

**`ThreadPool` vs `sys.go()`:**

| | `ThreadPool(n)` | `sys.go(lambda)` |
|---|---|---|
| Worker count | Fixed `n` | Unbounded (new thread per call) |
| Backpressure | None — `submit` queues without limit; at most `n` tasks run at once | None — each call spawns immediately |
| Result collection | Via `Atomic` or `Chan` | Via `Chan` |
| Best for | CPU-bound parallel work | Fire-and-forget I/O tasks |

```zebra
# Pattern: ThreadPool + Chan to collect results
var ch: Chan(int) = Chan(int)(8)
var pool: ThreadPool = ThreadPool(4)

for i in 0..8
    pool.submit(def()
        capture
            var idx: int = i
            var ch: Chan(int) = ch
        ch.send(idx * idx)
    )

pool.wait()
ch.close()

var sum = 0
var done = false
while not done
    var v: int? = ch.recv()
    if v as n
        sum = sum + n
    else
        done = true
print(sum)    # 0+1+4+9+16+25+36+49 = 140
```

## 36. Type aliases with constraints

A `type` declaration creates a named alias for a base type, optionally with a runtime constraint.

```zebra
type PositiveInt  = int   where value > 0
type NonEmptyStr  = str   where value.len > 0
type Ratio        = float where value >= 0.0 and value <= 1.0
type UncheckedInt = int                # no constraint
```

### Transparency

The alias is **transparent** — it maps to the same Zig type as its base. No wrapper struct is created. `PositiveInt` variables hold `i64` and are interchangeable with `int` in arithmetic, assignments, and function calls.

```zebra
type PositiveInt = int where value > 0

var count: PositiveInt = 42   # OK — 42 > 0
var doubled: int = count * 2  # fine — transparent
```

### Constraint syntax

The constraint uses the keyword `value` as the implicit binding for the variable being declared:

```zebra
type Name = BaseType where <expr-using-value>
```

The constraint expression has access to all the methods and operators of the base type. For `str`, `value.len`, `value.startsWith(...)`, etc. are all valid.

### Runtime check

After each `var x: AliasType = expr` declaration, the compiler emits a call of the alias's
check function, which the alias's own module defines once:

```zig
pub fn _zbr_achk_AliasType(value: Base) bool { return constraint; }
...
if (!_zbr_achk_AliasType(x)) std.debug.panic("type constraint 'AliasType' failed\n", .{});
```

The check fires at runtime when the variable is initialized, not when the alias is declared.

Both routes write the test as one function per alias, called after the declaration with the
local and the alias's parameters (`_zbr_achk_<Name>(x, ...)` on the Zig route,
`zr_alias_check_<name>(x, ...)` on V), so a local named `value` or like a parameter is fine,
and an alias imported from another module is checked by that module's function. A value of
an alias is its base type everywhere else: `b + 1` on `b: Age` is integer addition.

An alias whose base is a constrained alias holds both constraints (#183): the base is
checked first, with the base's name in the message, then the alias's own `where`.

```zebra
type Pos = int where value > 0
type Small = Pos where value < 10     # a Small is a Pos that is under 10
type Count = Pos                      # no `where` of its own: checked as a Pos

var s: Small = -5    # panics: type constraint 'Pos' failed
var c: Count = 0     # panics: type constraint 'Pos' failed
```

A base with parameters takes its written arguments, which may name the outer alias's own
parameters: `type Level(top: int) = Bounded(0, top) where value != 3`.

### --turbo strips checks

Pass `--turbo` to compile with contracts and type-alias checks stripped.

`--turbo` and `--release` are **independent and compose**. `--turbo` removes the contract
code at emit time; `--release` optimises. Neither implies the other:

| | `require`/`ensure`/`invariant` | `assert` | binary (hello-scale) |
|---|---|---|---|
| *(default)* | fire | fires | ~20 MB |
| `--release` | **fire** | fires | ~830 KB |
| `--turbo` | stripped | **fires** | ~20 MB |
| `--release --turbo` | stripped | **fires** | ~830 KB |

So a shipping build is `--release --turbo`. A plain `--release` build keeps every contract
and pays for them — that is deliberate, not an oversight (BUG-257).

`assert` survives `--turbo` on purpose: a contract is a proof obligation the caller must
meet, while an `assert` is a runtime check the author wrote to run. Stripping the second
along with the first would silently remove checks nobody asked to have removed.

### Notes

- Only `var` declarations with an explicit alias type annotation trigger checks. Function return values or implicit coercions do not.
- The `where` clause is optional — `type RawInt = int` is a valid unconstrained alias.
- Aliases do not participate in the type system beyond name transparency; there is no alias-coercion error.

## 37. Refinement types (parametric aliases)

A type alias can carry **value parameters** that are bound into the constraint expression.  This lets the same alias family describe a whole range of bounds without repeating the constraint.

```zebra
type Bounded(lo: int, hi: int) = int where value >= lo and value <= hi

var score: Bounded(0, 100) = 85    # OK
var neg:   Bounded(-50, 50) = -20  # OK
# var bad: Bounded(0, 100) = 150   # runtime panic: "type constraint 'Bounded' failed"
```

### Declaration syntax

```
type AliasName(param1: T1, param2: T2, ...) = BaseType where <expr-using-value-and-params>
```

The parameters are available in the `where` expression alongside `value`:

```zebra
type Temperature(min: int, max: int) = int where value >= min and value <= max

var temp: Temperature(-273, 1000) = 37   # body temperature — OK
```

### Struct base types

The base type can be a struct. The constraint can inspect struct fields through `value.field`:

```zebra
struct Range
    var lo: int
    var hi: int

type ValidRange = Range where value.lo < value.hi

var r: ValidRange = Range(lo: 0, hi: 10)   # OK — lo < hi
```

(Struct aliases do not support value parameters in v1.)

### Transparency

Refinement types are transparent like plain aliases — `Bounded(0, 100)` variables hold `i64` in the generated Zig and are interchangeable with `int`.

### Generated check

Each alias with a `where` becomes one function in its module, and a declaration calls it.
For `type Bounded(lo: int, hi: int) = int where value >= lo and value <= hi` the compiler emits
(the comparison helpers elided):

```zig
pub fn _zbr_achk_Bounded(value: i64, lo: i64, hi: i64) bool {
    return (value >= lo and value <= hi);
}
```

and after `var score: Bounded(0, 100) = 85`:

```zig
if (!_zbr_achk_Bounded(score, 0, 100)) std.debug.panic("type constraint 'Bounded' failed\n", .{});
```

Because the check is its own function, a local or parameter named `value` or like an alias
parameter cannot collide with it (GH-181), and an alias imported from another module is checked
by calling that module's function (GH-182). The V route emits the same shape (`zr_alias_check_<name>`).

### --turbo

`--turbo` strips all alias constraint checks, including refinement type checks.

---

## 38. `using EXPR` — resource scope blocks

`using EXPR` executes a block with a resource that has a `begin()` / `end()` lifecycle. A
Zebra class declares them as **cues** -- `cue begin()` and `cue end()` -- because the
compiler calls them, not your code (§5; decided 2026-10-11). No interface declaration is
required. A class whose `begin` / `end` are `def`s still works for now, with a deprecation
warning at each `using`; it will be refused in a later release. A `def begin()` that no
`using` touches is an ordinary method, as `def next()` is when nothing iterates it.

```zebra
class CountGroup
    var entered: int
    var exited: int
    cue init()
        .entered = 0
        .exited  = 0
    cue begin(): void
        .entered = .entered + 1
    cue end(): void
        .exited  = .exited + 1

def main(): void
    var g = CountGroup()
    using g
        print("inside")
    # g.entered == 1, g.exited == 1 here
```

### Desugaring

```
using EXPR
    body...
```

expands to:

```zebra
{
    const _in_N = EXPR
    _in_N.begin()
    defer _in_N.end()
    body...
}
```

`EXPR` is evaluated exactly once.  `end()` fires only if `begin()` completes — if `begin()` raises, `end()` is not called.

### GUI layout groups

The GUI stdlib uses `using` for layout containers:

```zebra
using g.vbox("##main", true)       # vertical box (stretch = true)
    using g.hbox("##row", false)   # horizontal box inside
        g.button("OK", .ok)
        g.button("Cancel", .cancel)
    g.text("Status: ready")
```

`g.vbox(id, stretch)` and `g.hbox(id, stretch)` return layout group objects with `begin()` / `end()`.

### Rules and gotchas

- The `using EXPR` header and the first body line must be on adjacent lines — no blank line between them.
- Nesting is supported (`using outer` containing `using inner`).
- `using` is unambiguous: the infix `in` operator (e.g. `"x" in list`) is a separate token and unaffected.
- The type used in `using EXPR` must declare `cue begin()` and `cue end()` — the compiler enforces this at compile time (a `def` pair still compiles in 0.9, with a deprecation warning).

---

## 39. `with` — contextual self

`with obj` makes `obj` the implicit receiver for bare-name assignments and bare method
calls inside the block.  It is a compile-time textual rewrite — no runtime cost.

```zebra
with g
    text("Status: ready")          # → g.text("Status: ready")
    button("OK", .ok)              # → g.button("OK", .ok)
    x = 5                          # → g.x = 5
```

**What is rewritten (top-level statements only):**

| Source | After rewrite |
|--------|--------------|
| `method(args)` | `obj.method(args)` |
| `field = val` | `obj.field = val` |

**What is NOT rewritten:**

- Statements nested inside `if`, `for`, `while`, `branch`, etc. inside the `with` block.
  Those require the full `obj.method(...)` form.
- Expressions (the rewrite only targets statement positions).
- `return`, `var`, and other statement forms that aren't bare calls or assignments.

**Nested `with`:**

```zebra
with builder
    begin("container")         # → builder.begin("container")
    with inner_builder
        text("hello")          # → inner_builder.text("hello")
    end()                      # → builder.end()  (outer with is still active)
```

The inner `with` takes precedence for its own block.  The outer `with` resumes when the
inner block closes.

**Interaction with captures:**

Inside a `with` block, captured variables and local variables take precedence over
bare-name rewriting.  If `text` is a local variable, `text = val` assigns the local, not
`obj.text = val`.

**Top-level-only rule:**

The rewrite applies only to statements directly inside the `with` block:

```zebra
with g
    text("hello")                   # rewritten → g.text("hello")
    if someCondition
        text("inside if")           # NOT rewritten (nested) — use g.text(...)
    for item in items
        button(item.name, item.id)  # NOT rewritten (nested) — use g.button(...)
```

**Primary use case:** GUI `view()` functions with many widget calls — avoids repeating
the `g.` prefix on every call.  See §30 for GUI examples.

---

## 40. SQLite — embedded relational database

Zebra ships with a bundled SQLite amalgamation (`sqlite3.c`). The compiler injects it automatically when any SQLite API is used — no build flags needed.

**Setup**: the `vendor/sqlite/sqlite3.c` file must be present alongside the compiler binary (`{exe_dir}/vendor/sqlite/sqlite3.c`).

**Modules compiled in**: FTS5 full-text search (`CREATE VIRTUAL TABLE t USING fts5(...)`, `WHERE t MATCH '...'`),
the R*Tree spatial index (`USING rtree(...)`), and the JSON functions (`json_extract` and the rest), on top of the
SQLite defaults. A program cannot add others yet.

On the V route (`--target v`) the same two modules are asked for: the emitted program carries
`#flag -DSQLITE_ENABLE_FTS5` and `#flag -DSQLITE_ENABLE_RTREE`, which reach the SQLite V builds
from its bundled amalgamation (Windows, and Linux without a `sqlite3` pkg-config package). Where V
links a SQLite it did not build (a `sqlite3` package pkg-config knows, or macOS's own library),
the modules are whatever that library was built with.

### Opening a database

```zebra
var db: SqliteDb? = Sqlite.open("myapp.db")   # nil on failure
var mem: SqliteDb? = Sqlite.open(":memory:")   # in-memory database
```

`Sqlite.open` returns `SqliteDb?` — always check for nil before use.

**Write-ahead logging is the default.** `Sqlite.open(path)` sets `journal_mode=WAL` and
`synchronous=NORMAL`. A commit no longer waits for the disk, so a program that saves often
does not stall each time. A crash loses nothing. A power cut can lose the last few commits,
but never corrupts the file. While the database is open, SQLite keeps two files beside it,
`<path>-wal` and `<path>-shm`. A clean `close()` removes them; they stay if the database is
never closed.

To use the rollback journal instead, pass `writeAhead: false`. This sets `journal_mode=DELETE`
and `synchronous=FULL`, so every commit is on disk before it returns. It *sets* the mode rather
than leaving it alone, because WAL is stored in the database file, so a file an earlier open put
in WAL is switched back:

```zebra
var safe: SqliteDb? = Sqlite.open("ledger.db", writeAhead: false)
```

`db.journalMode()` returns the mode SQLite actually reports: `"wal"`, `"delete"`, `"memory"`
(an in-memory database reports this whatever was asked for), or `"unknown"` if it reported no
mode. SQLite cannot always honour the request: WAL needs shared memory, which some network
filesystems lack, and leaving WAL fails while another connection holds the file. Check it if
you depend on the mode:

```zebra
var d: SqliteDb = Sqlite.open("app.db")!
if d.journalMode() != "wal"
    print("note: running in " + d.journalMode() + " mode")
```

**A statement waits up to 5 seconds for another connection's lock** (BUG-717). With WAL, two
writers at once is ordinary (each `Http.serve` request runs on its own thread), so the open sets
SQLite's busy timeout before anything else: a write that finds the database locked waits for
the lock rather than being refused at once. `busyMs:` changes the wait, and `busyMs: 0`
refuses at once. A negative constant is refused at `-c`; a negative value computed at run time
makes `open` print why and return nil.

```zebra
var quick: SqliteDb? = Sqlite.open("app.db", busyMs: 0)             # never wait
var both: SqliteDb? = Sqlite.open("app.db", writeAhead: false, busyMs: 20000)
```

The open's own pragmas are statements too. If one is refused, the open stops there -- one
`sqlite: open failed` line, not one per pragma -- and the connection stays open with
`lastError()` set (below): ask `lastError()` straight after `open` if you need to know the mode
took. `journalMode()` is the live answer either way.

### Executing statements

```zebra
d.exec("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)")
d.exec("INSERT INTO users VALUES (?, ?)", [1, "alice"])   # parameterised
d.exec("UPDATE users SET name=? WHERE id=?", ["bob", 1])
```

Parameters are bound positionally via `[...]` list literals. Supported types: `int`, `str`, `float`.

### Querying rows

```zebra
var rows = d.query("SELECT * FROM users ORDER BY id")
for row in rows
    print(row.asInt("id").toString() + " " + row.asStr("name"))
```

`db.query(sql)` returns a snapshot list; `for row in rows` iterates over it.

Row accessor methods:

| Method | Return type | Notes |
|---|---|---|
| `row.asInt(col)` | `int` | An `INTEGER` as stored; a `REAL` truncates toward zero, and one past `int` traps as `f.toInt()` does; `TEXT`/`BLOB` as SQLite reads it (`'3.7'` is 3, `'abc'` 0); `NULL` is 0 |
| `row.asStr(col)` | `str` | `TEXT`/`BLOB` as stored; an `INTEGER` in decimal; a `REAL` as `print` shows it (`3.0`); `NULL` is `""` |
| `row.asFloat(col)` | `float` | `REAL`/`INTEGER` as a float; `TEXT`/`BLOB` as SQLite reads it; `NULL` is 0.0 |
| `row.asBool(col)` | `bool` | SQLite's truth test: the numeric value is not zero (so the text `'true'` is `false`); `NULL` is `false` |
| `row.has(col)` | `bool` | Does the row have a column of that name |
| `row.isNull(col)` | `bool` | Is the stored value `NULL` (which the accessors read as the zero value) |

`col` is the column name string; when two result columns share a name, the first is read. A
name the row does not have **traps**, naming it and the columns the row has
(`no column 'nmae' in this row (columns: id, x, n)`): every accessor above except `row.has(col)`,
which is how to ask without trapping. A misspelt column name is a bug in the program, not a
value, so it stops there rather than reading as a zero.

Where SQLite defines how a stored value reads as another type, the accessors give SQLite's answer
(GH-83): text and blobs read as numbers the way `sqlite3_column_int64` / `sqlite3_column_double`
read them, which takes the longest numeric prefix (`' 12x'` is 12, `'1e300'` as an int is 1) and
saturates an integer past `int`. `NULL` reads as the zero value; `row.isNull(col)` tells it from
a stored zero. Two cells follow Zebra instead of SQLite: a stored `REAL` read as an int traps past
`int` (SQLite saturates), and a `REAL` read as a `str` is Zebra's float text (SQLite's drops
digits). In one line: **a stored number converts by Zebra's rule, a stored text by SQLite's.**

`asBool` on text is a numeric test, not a word test: a column holding the texts `'true'` and
`'false'` reads `false` for both. Compare the text instead (`row.asStr("flag") == "true"`), or
store `1` / `0`.

### Transactions

```zebra
d.begin()
d.exec("INSERT INTO users VALUES (?, ?)", [3, "carol"])
d.commit()      # or d.rollback() to discard
```

### When SQLite refuses a statement

A statement SQLite refuses -- a constraint, a lock held past the busy timeout, a full disk,
SQL it cannot read, more parameters than it has placeholders (`column index out of range`,
code 25, GH-87) -- is printed on stderr and kept for the program to ask (BUG-716):

```text
sqlite: exec failed: NOT NULL constraint failed: users.name (code 19)
```

| Call | Returns | Notes |
|---|---|---|
| `db.lastError()` | `str?` | SQLite's message for the last call's refusal; nil after a call that succeeded |
| `db.lastErrorCode()` | `int` | SQLite's primary result code (`5` BUSY, `19` CONSTRAINT, `13` FULL, `1` ERROR, ...); 0 when `lastError()` is nil |

A list shorter than the placeholders binds NULL for the rest, as SQLite does.

Each of `exec`, `query`, `querySegments`, `begin`, `commit` and `rollback` clears both at its
start. **A refused `query` answers an empty list** -- never the rows read before the refusal --
so check `lastError()` when "no rows" and "refused" must be told apart:

```zebra
var rows = d.query("SELECT id FROM users WHERE name = ?", ["alice"])
if d.lastError() as why
    print("could not read users: " + why)
else if rows.count() == 0
    print("no such user")
```

A connection is one object: if two threads share one, each can see the other's refusal.
Open a connection per thread (the busy timeout is what lets them share the file).

### Stored procedures: `querySegments`

```zebra
var rows = d.querySegments("CALL atlas()")          # or (sql, [params])
for row in rows
    if row.asInt("_segment") == 0
        print(row.asStr("title"))                     # a parent row
```

For a SQLite built with stored procedures -- zebra-sprocket's fork, whose `sqlite3.c`
replaces the one in `vendor/sqlite/` beside the compiler. A procedure that returns
nested tables comes back as one flat list: every row carries a leading `_segment`
column, 0 for the parent rows and k for the k-th nested table, and the rest of its
columns by name. The result is typed like `query()`'s.

On the vanilla SQLite that ships with Zebra, `querySegments` prints
`this SQLite has no stored procedures` on stderr and returns no rows -- for any
statement, including a plain `SELECT`, so its rows are never mistaken for an answer.
Use `query()` there. The fork must be linked from its `.c` source: a prebuilt archive
is reported as absent. It also needs Zig 0.17 (the version the compiler pins): under
Zig 0.16 the runtime always binds its own fallback, so `querySegments` refuses even
with the fork linked.

On the V route (`--target v`) the SQLite is V's own, which has no stored procedures
either: `querySegments` makes the same refusal there and returns no rows, and
`lastError()` reads the same. The fork is linked on the Zig route only.

### Closing

```zebra
d.close()
```

### Typical pattern

```zebra
def main()
    var maybe_db: SqliteDb? = Sqlite.open("app.db")
    if maybe_db == nil
        print("could not open database")
        return
    var db: SqliteDb = maybe_db!
    db.exec("CREATE TABLE IF NOT EXISTS notes (id INTEGER, body TEXT)")
    db.exec("INSERT INTO notes VALUES (?, ?)", [1, "hello world"])
    var rows = db.query("SELECT * FROM notes")
    for row in rows
        print(row.asInt("id").toString() + ": " + row.asStr("body"))
    db.close()
```

---

## 41. `namespace` — grouping declarations

`namespace` wraps a block of top-level declarations (classes, structs, enums, functions,
variables) under a named scope.  It is the Zebra equivalent of a Zig `const Foo = struct { ... }`.

```zebra
namespace Colors
    struct Rgb
        var r: int
        var g: int
        var b: int

    def fromHex(hex: int): Rgb
        return Rgb(r: (hex >> 16) & 0xFF, g: (hex >> 8) & 0xFF, b: hex & 0xFF)

# Usage:
var red = Colors.Rgb(r: 255, g: 0, b: 0)
var blue = Colors.fromHex(0x0000FF)
```

- All declarations inside the `namespace` block are accessed with `Name.Member` syntax.
- Methods inside a namespace can call each other without the namespace prefix.
- `namespace` bodies use the same indentation rules as `class` bodies.
- `namespace` supports: `def`, `var`, `class`, `struct`, `enum` declarations.
- Inside a namespace its own declarations -- functions, vars, types, inner namespaces -- are
  named bare (`area(w)`, `scale`, `Rgb(...)`), and they come before a top-level declaration of
  the same name. A local or parameter of that name is the local.
- A namespace `var` takes a **literal** initial value (a number, string, char, bool or `nil`).
  One computed at run time (`var names: List(str) = [...]`, `var n = f()`) is refused for now:
  declare it at module level, or as a `static var` of a class.

**Practical use:** namespaces group related helpers that don't belong in a class —
utility functions, type collections, constants.

```zebra
namespace MathUtils
    var PI: float = 3.14159265358979

    def circleArea(r: float): float
        return PI * r * r

    def clamp(x: int, lo: int, hi: int): int
        if x < lo: return lo
        if x > hi: return hi
        return x
```

### Nested namespaces

Two equivalent syntaxes for nested namespaces are supported:

**Dotted path** — `namespace Outer.Inner { ... }`:
```zebra
namespace Outer.Inner
    static def greet(): str
        return "hi"

def main()
    print(Outer.Inner.greet())   # prints "hi"
```

**Nested body** — `namespace Outer { namespace Inner { ... } }`:
```zebra
namespace Outer
    namespace Inner
        static def greet(): str
            return "hi"

def main()
    print(Outer.Inner.greet())   # prints "hi"
```

Both emit identical Zig — nested `pub const` structs:
```zig
pub const Outer = struct {
    pub const Inner = struct {
        pub fn greet() []const u8 { ... }
    };
};
```

**Practical use:** dotted syntax is concise for a single leaf; nested syntax is
better when the outer namespace also has direct members:
```zebra
namespace Sql
    static def version(): str
        return "1.0"

    namespace Sqlite
        static def open(path: str): int
            pass

    namespace Postgres
        static def connect(url: str): int
            pass

# Usage:
print(Sql.version())
var db = Sql.Sqlite.open("mydb.db")
var pg = Sql.Postgres.connect("postgresql://localhost/mydb")
```

---

## 42. `extend` — adding methods to existing types

`extend` adds new methods to a type that is already defined — including built-in types
like `str` and `int`.  The added methods are called with the same `.method()` syntax as
built-in ones.

```zebra
extend str
    def shout(): str
        return this.upper() + "!"

    def wordCount(): int
        return this.split(" ").len

# Usage (after the extend block):
var s = "hello world"
print(s.shout())       # → HELLO WORLD!
print(s.wordCount())   # → 2
```

- `this` inside an `extend` body refers to the receiver value.
- The extended type can be a built-in (`str`, `int`, `float`, `bool`, `char`, `List(T)`,
  `Set(T)`, `HashMap(K, V)`) or a user-defined `class` or `struct` of the same module.
  Another module's type (`extend m_lib.Meter`) is refused at `-c` (GH-197): write a function
  that takes one.
- An extension **adds** methods; it cannot replace one. A method with the name of one its
  target already has (the class's or struct's own, or a built-in's: `extend str` /
  `def upper()`) is refused at `-c`, naming both (GH-198). The cost: a later release that
  gives a built-in type a new method makes an extension of that name an error, loudly, and
  the fix is one rename.
- An extension of a struct receives it as a value: assigning a field of `this` is refused
  at `-c` (GH-199). Return a changed copy (`return this except a = this.a + 1`), or make
  the method the struct's own.
- Extension methods are resolved at compile time — the compiler emits a standalone
  function `_ext_TypeName_methodName(self, ...)` and rewrites call sites.
- `extend` adds methods only: it takes no `implements` or `adds` clause, and `-c` refuses
  one by name (BUG-919). To use an existing type where an interface is expected, wrap it in a
  struct that implements the interface:
  ```zebra
  interface Printable
      def show(): str

  struct Text implements Printable
      var s: str
      def show(): str
          return .s

  var p: Printable = Text("hello")
  print(p.show())        # → hello
  ```
- Extensions are scoped to the file where they appear.  They are not exported across
  module boundaries.
- On `--target v` an extension of `str`, `int`, `float`, `bool` or `char`, of a class (an
  instance of a generic one too), of a struct, or of a `List`, a `Set` or a `HashMap` is
  written (as a free function the call sites are rewritten to, as above). An `extend` of
  an interface is refused there by name: a free function taking the value does the same
  work on both routes.
- A lambda inside an extension method captures what it reads -- `this`, a local, a
  parameter of the method -- as one in a method does (GH-195), on both routes. In an
  extension of a struct a closure reading `this` is refused, as in a struct's own method
  (bind what it needs to a local first).
- `self` is the receiver's name in the generated code: a parameter or a local named `self`
  in a method or an extension is refused at `-c` (GH-194), as a method of that name is.
- An extension method takes named and default arguments as any def does:
  `s.wrap(right: ">", left: "<")` places each by its name, and an omitted argument
  takes its default (GH-189).
- A `require` or an `ensure` on an extension method is checked as on a free function,
  and `--turbo` strips both (GH-190), on both routes: a breached clause stops the program
  with the same words under `--target v`.

**Common use cases:**

```zebra
extend int
    def isEven(): bool
        return this % 2 == 0

    def abs(): int
        if this < 0: return -this
        return this

extend List(str)
    def joinWith(sep: str): str
        return this.join(sep)
```

---

## 43. `@derive(Debug, Eq, Hash)` — auto-generated methods

`@derive` placed on a `struct` declaration writes the cues you didn't (§5 "Cues"):
`toString`, `equals`, and/or `hash`, field by field.

```zebra
@derive(Debug, Eq, Hash)
struct Point
    var x: int
    var y: int

# Generated automatically — no need to write these:
#   cue toString(): str    → "Point(x=1, y=2)"
#   cue equals(other: Point): bool
#   cue hash(): int
```

> **`Hash` needs hashable fields.** A `float` field cannot be hashed (`-0.0 == 0.0` but
> their bits differ, and `NaN != NaN`), so `@derive(Hash)` on a struct holding one -- directly,
> in a `List`, or one struct down -- is refused, naming the field. Store the value as an
> `int` (e.g. cents), or derive `Debug, Eq` only.

**What each trait generates:**

| Trait | Cue generated | Behavior |
|-------|---------------|----------|
| `Debug` | `cue toString(): str` | `"TypeName(field1=val1, field2=val2)"` format |
| `Eq` | `cue equals(other: Self): bool` | Field-by-field equality; `==` / `!=` route through it |
| `Hash` | `cue hash(): int` | Wyhash over all fields (deep); makes the struct a `HashMap` / `Set` key |

**Usage:**

```zebra
@derive(Debug, Eq, Hash)
struct Color
    var r: int
    var g: int
    var b: int

def main()
    var red   = Color(r: 255, g: 0,   b: 0)
    var red2  = Color(r: 255, g: 0,   b: 0)
    var green = Color(r: 0,   g: 255, b: 0)

    print(red.toString())          # → Color(r=255, g=0, b=0)
    print(red == red2)             # → true   (Eq rewires `==` to call equals)
    print(red == green)            # → false

    var seen = HashMap(Color, bool)()
    seen.set(red, true)
    print(seen.get(red))           # → true  (uses derived hash + equals)
```

**Notes:**

- Any subset of `(Debug, Eq, Hash)` may be specified.
- If you write your own `cue toString` / `cue equals` / `cue hash`, the `@derive`
  version for that trait is suppressed — your cue takes precedence.
- `Eq` also rewires the `==` operator on the struct so `a == b` calls `a.equals(b)`.
- `Hash` requires all fields to have a hash-able type.  Fields that are themselves
  structs must also carry `@derive(Hash)`.
- `@derive` applies only to `struct` — not `class`, `enum`, or `union`; anywhere else it is refused at the `@derive` (BUG-791). On a class, write `cue equals` / `cue hash` / `cue toString` yourself.

---

## 44. `DynLib` — dynamic library plugins

`DynLib` loads shared libraries (`.dll` / `.so` / `.dylib`) at runtime and calls their
functions through a Zebra interface.  This is the plugin/extension point for code that
lives outside the main binary.

### Opening and closing

```zebra
var lib = DynLib.open("myplugin.dll")   # returns *_DynLib (panics if not found)
lib.close()                             # unloads the library
```

### Calling functions via an interface

Define an `interface` matching the plugin's methods, then call `.lookup`:

```zebra
interface IGreeter
    def greet(name: str): str
    def version(): int

var lib = DynLib.open("greeter.dll")
var g = lib.lookup(IGreeter, "greeter")   # "greeter" = factory symbol name
print(g.greet("World"))
print(g.version())
lib.close()
```

`lib.lookup(IFace, "sym")` looks up `sym` in the DLL as a **factory function**
`fn() *IFace`.  It calls the factory to get the fat-pointer, then returns it.
The returned value satisfies the `interface` type — call its methods with
normal `.method()` syntax.

### Writing a plugin in Zebra — `@export class`

Use `@export("sym") class Foo implements IFace` to make Zebra emit the factory
function automatically.  The compiler generates `pub export fn sym() *IFace` that
wraps a module-static singleton of `Foo` in the interface fat-pointer:

```zebra
# greeter.zbr — compile with: zebra --shared greeter.zbr
interface IGreeter
    def greet(name: str): str

@export("greeter")
class HelloGreeter implements IGreeter
    def greet(name: str): str
        return "Hello, " + name
```

Compile the producer with `zebra --shared greeter.zbr` to produce a shared
library **next to the source** (`libgreeter.so` / `greeter.dll` / `libgreeter.dylib`;
`--release` for an optimised build).  The consumer loads it with `DynLib.open` +
`lib.lookup(IGreeter, "greeter")`.  A `use`d module of the library is compiled in;
its own `@export` factories are exported too.

The library has no `main()`, so the factory initialises the runtime on first call
(its own Io, the module's deferred globals) — `print`, `sys.sleep`, `File` and module
vars all work inside library code.  What it does NOT have: the host's arguments or
environment (`sys.args()` is empty), and each side owns its own allocator — a `str`
returned from the library is memory the library's arena owns, valid until `lib.close()`.

**Requirements:**
- The class must implement at least one interface.  The factory wraps the **first**
  listed interface.
- The class init must take no arguments (the factory calls `ClassName.init()` internally).
- The round trip is gated (`tools/dynlib_roundtrip_check.sh`, FULL tier, BUG-356).

**On the V route** (`zebra --target v --shared greeter.zbr`, 2026-12-09) the library side
emits a plugin TABLE rather than an interface pointer: a C-ABI table of function pointers
carrying an ABI version and a hash of the interface, so a host built against a different
interface refuses by name at `lookup` instead of calling through the wrong slot. What differs
from the Zig route, each said where it applies:
- Only `int`, `float`, `bool` and `str` cross: each side has its own collector, so a `List`,
  a class or a map handed across could be freed under the other side. Any other parameter
  or result, and a `throws` method, is refused at emit naming the method. A `str` is copied
  on the way in and on the way out.
- `--no-gc` is refused with an `@export` class (the table needs V's collector).
- On Windows, build the library AND the host with `-cc clang` (the build line says so): V's
  tcc drops the export, and a tcc host cannot call a clang library.
- A library of one route is not a library of the other: a Zig-built host cannot load a
  V-route plugin, nor the reverse.

**A host on the V route** (2026-12-09) is the same source: `DynLib.open(path)`,
`lib.lookup(IGreeter, "greeter")`, `lib.close()`; `DynLib` is also a type a parameter or a
field may have. `lookup` calls the library's factory for its table and checks it before
answering: a symbol that is not there, a table of another ABI version, and a table built
against another `IGreeter` (its methods or their types differ) each stop the program by name.
What it answers is an `IGreeter` whose methods call through the table. What differs from the
Zig route:
- The same types cross, and the same refusals are made at emit, naming the method: a
  `lookup` of an interface with any other parameter or result type, a `throws` method, or an
  interface that is generic or extends another.
- A `str` a method answers is the host's own copy, so it stays valid after `lib.close()`.
- A method called after `lib.close()`, and a `lookup` after it, stop the program naming
  the method and the library (the Zig route does not check). Closing twice is closing once.
- `DynLib.open` on a library that cannot be loaded stops the program with the path and the
  loader's reason, in a `throws` def too (the Zig route raises there).
- The emit says `loads plugins as: IGreeter`; on Windows build the host with `-cc clang`.

Both sides are gated by `tools/v_plugin_check.sh`.

### Simple C-callable exports — `export def`

For individual functions with C-compatible types, use `export def`:

```zebra
export def addOne(x: int): int
    return x + 1
```

Emits `pub export fn addOne(x: i64) i64` — callable from C or any language with
FFI support.  Types must be C-compatible (primitives only — `str` is a Zig slice,
not a C pointer, so `str` parameters are not directly C-callable).

### Notes

- `DynLib` is a class; `DynLib.open` returns `*_DynLib`.  Assign to a typed `var` for
  clarity: `var lib: *_DynLib = DynLib.open(...)`.
- The compiler tracks `DynLib.open` result variables and rewrites `.close()` and
  `.lookup()` calls to the correct Zig intrinsics.
- Load-time failure (library not found) panics at runtime — no error return.  Wrap in
  `try`/`catch` via a `throws` wrapper if you need graceful failure.
- Platform note: the library path follows the OS convention.  On Windows, `.dll`; on
  Linux, `lib*.so`; on macOS, `*.dylib`.  Use `sys.getenv("PLUGIN_PATH")` to resolve
  paths at runtime.

## 45. `@node_export` — Node.js native addons (`--target node-addon`)

Compile a `.zbr` to a Node.js native addon (`.node`). Annotate a top-level `def`
— or a class method inside a `static` block — with `@node_export`:

```zebra
# math.zbr
@node_export
def add(a: int, b: int): int
    return a + b

@node_export
def greet(name: str): str
    return "Hello, " + name + "!"

# Class methods: put @node_export inside a `static` block.
# (`@node_export static def …` inline does not parse — use the block form.)
class Calc
    static
        @node_export
        def square(n: int): int
            return n * n
```

```bash
zebra --target node-addon math.zbr
```

Produces three files alongside the source:

- `math.node` — the loadable addon (a shared library Node `dlopen`s directly).
- `math.js`   — a `require('./math.node')` shim.
- `math.d.ts` — TypeScript declarations for each export.

```js
const m = require('./math.js');     // or require('./math.node')
m.add(2, 3);          // 5
m.greet('Zebra');     // "Hello, Zebra!"
```

### Exportable types (1.0)

The JS export name is the method name; a name used by more than one
`@node_export` function is a compile-time error.

| Zebra        | JS          |
|--------------|-------------|
| `int` (any width) | `number` |
| `float` (any width) | `number` |
| `bool`       | `boolean`   |
| `str`        | `string`    |
| `void` (return only) | `undefined` |

Any other type, a `throws` method, an instance method, or a method with no body
is a **compile-time error** — exports are never silently dropped.

### Finding Node

Headers and (on Windows) the `node.lib` import library come from the node-gyp
cache. Populate it once:

```bash
npx --yes node-gyp install
```

Override the locations with `ZEBRA_NODE_INCLUDE` (path to `include/node`) and,
on Windows, `ZEBRA_NODE_LIB` (path to `node.lib`).

### Limitations

String arguments/returns currently allocate in the global arena and are not yet
reclaimed per call (numeric/bool exports do not allocate). Async, JS→Zebra
callbacks, class-instance handles, and collection marshaling are out of scope
for 1.0.
