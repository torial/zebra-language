<!-- doc-status: historical -->
# Zebra Compiler — Bug Ledger (FROZEN 2026-12-08)

**Bugs are tracked as GitHub issues: https://github.com/torial/zebra-language/issues.**
File a new one with the bug-report form there; see [CONTRIBUTING.md](CONTRIBUTING.md).

This file is the old ledger, frozen on 2026-12-08 when Zebra 0.9 went public. Every entry
that was still open moved to a GitHub issue whose title keeps its old number
(`BUG-702: ...`), and each heading below now points at its issue. The full mapping is
[tools/bug_issue_map.tsv](tools/bug_issue_map.tsv). Fixed entries stay in
[BUGS_FIXED.md](BUGS_FIXED.md), also frozen.

`BUG-NNN` references in code comments, fixtures and docs stay valid: look the number up
here or in the map. New references use `GH-N`, and new fixtures are named
`test/gh<N>_*.zbr`.

**Last bug number generated: BUG-925.** No further BUG numbers are allocated. (BUG-804 was
reserved 2026-11-18 for Fable's V-route entry; BUG-805 was withdrawn as a duplicate of
BUG-778.)

> **Numbering correction 2026-08-05.** Two different bugs were both filed as
> BUG-260 by sessions working in parallel. The query-param one was filed
> first (`5717d80`) and keeps the number; the C-dependency one was filed later
> (`fcd9c7c`) and is **renumbered BUG-261**. Commit `fcd9c7c`'s message still
> says "BUG-260" — that is the record of what was written at the time and is
> left alone; look for BUG-261 in the ledgers.

The ledger's filing practice (workaround comments beside the bent code, reproduce before
filing, measure both build modes) moved to CONTRIBUTING.md, where it now applies to issues.

---

### BUG-924: `for a, b in xs` over a list of tuples whose type is INFERRED iterates (index, element) -- SILENT

Moved to GitHub issue #63 -- GH-63 (https://github.com/torial/zebra-language/issues/63).

### BUG-913: `?` on a call to a builtin method that cannot fail passes `-c` and fails inside zig

Moved to GitHub issue #62 -- GH-62 (https://github.com/torial/zebra-language/issues/62).

### BUG-911: a `^T` field read through an `if ... as` binding of an optional struct is passed as the pointer -- passes `-c`

Moved to GitHub issue #61 -- GH-61 (https://github.com/torial/zebra-language/issues/61).

### BUG-909: an instance field with no initializer that no `cue init` sets is read as undefined memory -- passes `-c`

Moved to GitHub issue #60 -- GH-60 (https://github.com/torial/zebra-language/issues/60).

### BUG-907: a method-level capture read inside a postfix catch within its own catch clause fails inside zig

Moved to GitHub issue #59 -- GH-59 (https://github.com/torial/zebra-language/issues/59).

### BUG-906: a capture read inside a lambda in a catch fallback is refused by `-c`, or fails inside zig

Moved to GitHub issue #58 -- GH-58 (https://github.com/torial/zebra-language/issues/58).

### BUG-905: a method-level `catch |e|` capture cannot be read as a string, and QUICKSTART §12 says `"${e}"` is the error's NAME

Moved to GitHub issue #57 -- GH-57 (https://github.com/torial/zebra-language/issues/57).

### BUG-904: a postfix capture read as a string, with a LATER local of the same name in the def, fails inside zig

Moved to GitHub issue #56 -- GH-56 (https://github.com/torial/zebra-language/issues/56).

### BUG-903: an outer capture's `.message` read inside an inner `catch |e2|` fallback fails inside zig

Moved to GitHub issue #55 -- GH-55 (https://github.com/torial/zebra-language/issues/55).

### BUG-902: an outer capture's message read AFTER an inner raise gives the INNER's message -- SILENT

Moved to GitHub issue #54 -- GH-54 (https://github.com/torial/zebra-language/issues/54).

### BUG-901: five shapes pass `-c` and fail inside zig (or panic, or disagree with the V route)

Moved to GitHub issue #53 -- GH-53 (https://github.com/torial/zebra-language/issues/53).

### BUG-900: a class field default with an effect runs TWICE per construction on the Zig route -- SILENT

Moved to GitHub issue #52 -- GH-52 (https://github.com/torial/zebra-language/issues/52).

### BUG-899: `gs.repeat(chgn(2))` / `gs.substring(chgn(0), 5)` read the receiver AFTER an argument that changes it -- SILENT

Moved to GitHub issue #51 -- GH-51 (https://github.com/torial/zebra-language/issues/51).

### BUG-898: `[..].join(sep)` evaluates the separator BEFORE the list -- SILENT

Moved to GitHub issue #50 -- GH-50 (https://github.com/torial/zebra-language/issues/50).

### BUG-897: `s.repeat(n)` evaluates its receiver and its count once per repetition -- SILENT

Moved to GitHub issue #49 -- GH-49 (https://github.com/torial/zebra-language/issues/49).

### BUG-896: three V-route refusals found together: an indexed `for i, x in <List>`, `"x" * n`, a module var named `log`

Moved to GitHub issue #48 -- GH-48 (https://github.com/torial/zebra-language/issues/48).

### BUG-895: a three-tuple read by position fails in C on the V route

Moved to GitHub issue #47 -- GH-47 (https://github.com/torial/zebra-language/issues/47).

### BUG-894: a struct built by named fields runs effectful arguments and effectful defaults in declaration order on V -- SILENT

Moved to GitHub issue #46 -- GH-46 (https://github.com/torial/zebra-language/issues/46).

### BUG-893: a struct in a plain place used as a receiver, whose argument changes that struct, reads the changed value on V -- SILENT

Moved to GitHub issue #45 -- GH-45 (https://github.com/torial/zebra-language/issues/45).

### BUG-892: a reference-typed name read to the LEFT of a call that REASSIGNS it reads the new value on V -- SILENT

Moved to GitHub issue #44 -- GH-44 (https://github.com/torial/zebra-language/issues/44).

### BUG-888: a chained comparison whose last operand is a `bool` passes `-c` and fails inside zig

Moved to GitHub issue #43 -- GH-43 (https://github.com/torial/zebra-language/issues/43).

### BUG-887: a compound assignment evaluates its target's index (and the object it indexes) more than once -- SILENT, both routes

Moved to GitHub issue #42 -- GH-42 (https://github.com/torial/zebra-language/issues/42).

### BUG-880: tuple `==` is refused inside zig on the Zig route

Moved to GitHub issue #41 -- GH-41 (https://github.com/torial/zebra-language/issues/41).

### BUG-879: tuples on the V route print as V structs, and `List((A, B))` is refused

Moved to GitHub issue #40 -- GH-40 (https://github.com/torial/zebra-language/issues/40).

### BUG-878: a bare call `hook(1)` in a method, with a fn-typed FIELD `hook` and a module def `hook`, means different things on the two routes

Moved to GitHub issue #39 -- GH-39 (https://github.com/torial/zebra-language/issues/39).

### BUG-877: a module-qualified call `lib.viaTri()` beside a caller parameter named like a def of that module fails on both routes

Moved to GitHub issue #38 -- GH-38 (https://github.com/torial/zebra-language/issues/38).

### BUG-876: a bare method call inside a block lambda fails on both routes

Moved to GitHub issue #37 -- GH-37 (https://github.com/torial/zebra-language/issues/37).

### BUG-875: a reference temporary in a module-level or static initializer lands outside any function on the V route

Moved to GitHub issue #36 -- GH-36 (https://github.com/torial/zebra-language/issues/36).

### BUG-874: a default of a `sig`-typed parameter is not filled at a call through the value; a method name two types declare with different parameter names drops its default

Moved to GitHub issue #35 -- GH-35 (https://github.com/torial/zebra-language/issues/35).

### BUG-873: an argument binding a temporary inside an expression-bodied lambda is hoisted out of the closure; a lambda parameter's default naming a caller local is not captured

Moved to GitHub issue #34 -- GH-34 (https://github.com/torial/zebra-language/issues/34).

### BUG-872: a binder that is not a `var` (loop variable, `if x as y`, arm binding) named like a module var is not renamed on the V route

Moved to GitHub issue #33 -- GH-33 (https://github.com/torial/zebra-language/issues/33).

### BUG-871: a name bound a second time in a sibling block keeps the first binding's type on the V route -- SILENT

Moved to GitHub issue #32 -- GH-32 (https://github.com/torial/zebra-language/issues/32).

### BUG-870: a lambda local that shadows a def is typed by the def's return on the V route -- SILENT

Moved to GitHub issue #31 -- GH-31 (https://github.com/torial/zebra-language/issues/31).

### BUG-867: a default argument is evaluated in the CALLER's scope on the Zig route

Moved to GitHub issue #30 -- GH-30 (https://github.com/torial/zebra-language/issues/30).

### BUG-866: a field read off a struct built in place in an argument, `print(Pt(5).w)`, fails inside zig

Moved to GitHub issue #29 -- GH-29 (https://github.com/torial/zebra-language/issues/29).

### BUG-865: a module var of a `sig` type called bare fails inside zig

Moved to GitHub issue #28 -- GH-28 (https://github.com/torial/zebra-language/issues/28).

### BUG-864: a loop variable or lambda parameter named like a lowercase namespace fails inside zig

Moved to GitHub issue #27 -- GH-27 (https://github.com/torial/zebra-language/issues/27).

### BUG-863: a module's own `var count`, read in that module, resolves to ANOTHER module's `def count`

Moved to GitHub issue #26 -- GH-26 (https://github.com/torial/zebra-language/issues/26).

### BUG-862: the checker types a namespace's members against TOP-LEVEL declarations of the same name

Moved to GitHub issue #25 -- GH-25 (https://github.com/torial/zebra-language/issues/25).

### BUG-861: a namespace's types and defs reached BY PATH fail on the Zig route

Moved to GitHub issue #24 -- GH-24 (https://github.com/torial/zebra-language/issues/24).

### BUG-859: a `static var` initializer that reads a sibling static bare reads a same-named MODULE var instead

Moved to GitHub issue #22 -- GH-22 (https://github.com/torial/zebra-language/issues/22).

### BUG-860: a `static var` initializer `make() + Reg.base` (a bare static call in an operand) is refused on the Zig route

Moved to GitHub issue #23 -- GH-23 (https://github.com/torial/zebra-language/issues/23).

### BUG-854: the checker never checks a namespace's bodies -- a type error inside one passes `-c` and `zebra diagnostics`

Moved to GitHub issue #21 -- GH-21 (https://github.com/torial/zebra-language/issues/21).

### BUG-820: a method named `std` makes the emitted `std` ambiguous inside its class

Moved to GitHub issue #19 -- GH-19 (https://github.com/torial/zebra-language/issues/19).

### BUG-819: a defaulted parameter is not filled when the receiver's type is written through its module

Moved to GitHub issue #18 -- GH-18 (https://github.com/torial/zebra-language/issues/18).

### BUG-818: a namespace inside a module is not reachable through the module's name

Moved to GitHub issue #17 -- GH-17 (https://github.com/torial/zebra-language/issues/17).

### BUG-838: `if iface is C as c` and `branch iface` / `on C as c` pass `-c` and fail inside zig

Moved to GitHub issue #20 -- GH-20 (https://github.com/torial/zebra-language/issues/20).

### BUG-816: a type from a `use`d module that is not exposed, named bare, passes `-c` and fails inside zig

Moved to GitHub issue #16 -- GH-16 (https://github.com/torial/zebra-language/issues/16).

### BUG-814: a throwing method reached through a type alias or an `extend` is not resolved

Moved to GitHub issue #15 -- GH-15 (https://github.com/torial/zebra-language/issues/15).

### BUG-813: a throwing method called through `?.` passes `-c` and fails inside zig

Moved to GitHub issue #14 -- GH-14 (https://github.com/torial/zebra-language/issues/14).

### BUG-812: a throwing call in a lambda inside a handled context passes `-c` and fails inside zig

Moved to GitHub issue #13 -- GH-13 (https://github.com/torial/zebra-language/issues/13).

### BUG-702: `b.toInt()` on a byte from `s.bytes()` passes `-c` and fails inside zig

Moved to GitHub issue #2 -- GH-2 (https://github.com/torial/zebra-language/issues/2).

### BUG-782: `@derive` is not read on the V route

Moved to GitHub issue #12 -- GH-12 (https://github.com/torial/zebra-language/issues/12).

### BUG-780: `g.text(s)` on libui_ng cuts the text at 511 bytes, silently

Moved to GitHub issue #11 -- GH-11 (https://github.com/torial/zebra-language/issues/11).

### BUG-779: a `Gui` method call with an argument missing passes `-c` and fails inside zig

Moved to GitHub issue #10 -- GH-10 (https://github.com/torial/zebra-language/issues/10).

### BUG-778: a refusal made in CodeGen reaches neither `--target v` nor `zebra diagnostics`

Moved to GitHub issue #9 -- GH-9 (https://github.com/torial/zebra-language/issues/9).

### BUG-775: an `extend str` method that does not use its receiver fails inside zig

Moved to GitHub issue #8 -- GH-8 (https://github.com/torial/zebra-language/issues/8).

### BUG-774: `HashMap(float, V)` passes `-c` and fails inside zig

Moved to GitHub issue #7 -- GH-7 (https://github.com/torial/zebra-language/issues/7).

### BUG-772: an unknown method after `?.` on a builtin receiver passes `-c` and fails inside zig

Moved to GitHub issue #6 -- GH-6 (https://github.com/torial/zebra-language/issues/6).

### BUG-769: a `float32` receiver's methods are untyped by the checker; `-c` passes, zig refuses

Moved to GitHub issue #3 -- GH-3 (https://github.com/torial/zebra-language/issues/3).

### BUG-770: a constant float expression folds at comptime_float precision, unlike the same sum at run time

Moved to GitHub issue #4 -- GH-4 (https://github.com/torial/zebra-language/issues/4).

### BUG-771: `var g: float32 = 16777217` passes `-c` and is refused by zig

Moved to GitHub issue #5 -- GH-5 (https://github.com/torial/zebra-language/issues/5).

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
