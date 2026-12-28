<!-- doc-status: design -->
# Output claims and contract coverage

**Status:** DECIDED, 2026-12-27. Sean agreed to both proposals and answered both questions
(below). Built: the front end (cb355ae) and claims checking on the Zig route (QUICKSTART §24a); the V route's half is Fable's and follows. Contract coverage (Proposal 2) is not started. Sean asked whether Zebra could be made "bouncier", meaning
more bugs bounce off a program before they reach anyone. Two ideas came out of that
conversation, and this note covers both.

## Why these two

The strongest evidence of the last two weeks came from one source: **the book's output
comments.** The book writes what a line prints next to it (`print(x)   # 3`).
`validate_run.py` started checking those comments on 2026-12-22. Since then they have
found three things:

- chapter 6's `# H`, where the program printed `72`;
- GH-178, where `Math.sin(Math.PI / 2)` printed `0.84` on 0.9.1;
- the 0.9.2 regression, where the same line stopped compiling.

No gate in this repo found any of them. Each was found by a comment that said what the
answer should be.

So the cheap, high-yield guard is a **stated expected value at the line it describes.**
Today only the book has that guard, and only through a Python script outside the language.
Proposal 1 makes it part of Zebra.

Contracts (`require` / `ensure` / `invariant`) are the other half, and their weakness
is the opposite one. They are part of the language, but nobody can see how much of a
program they cover, or whether any test ever exercised one. In the contracts-campaign
baseline (2026-12-14) the compiler's own source had 9 `require`, 1 `ensure` and 2
`invariant` across 2,456 functions, and the number became known only because someone
counted it by hand. Proposal 2 makes that count a tool.

## Proposal 1: output claims (`# => value`)

```zebra
def main()
    var text = "Hello"
    print(text.len())              # => 5
    print(Math.sin(Math.PI / 2))   # => 1.0
    # a str index is a byte; chapter 6 once claimed `H` on this line
    print(text[0])                 # => 72
```

The claim is the whole rest of the comment, so a note goes on its own line. Allowing text
after the claim would bring back the cut-point rules (` (`, ` --`, double space) that the
book checker needs.

**Meaning.** A comment that begins with `# =>`, written after a `print(...)` statement
with one argument, claims the line that statement prints. In a normal build it stays a
comment: no code and no cost. Under `zebra test` (and `zebra --claims F` for a program
with no tests), each claim becomes a check:

```
claim failed at f.zbr:3: expected `H`, got `72`
```

The spelling follows the existing rule that every failure says ` at <file>:<line>:`
(QUICKSTART §24). See "Settled with Fable" below for what a failure does next.

**Why `# =>` and not the book's bare `# 3`.** A bare comment is ambiguous: `# Safe to use`
is prose. `validate_run.py` needs a three-way classifier (claim, maybe, unverifiable)
because of that ambiguity, and its first version misread the chapter-6 case. An explicit
marker leaves nothing to guess. The book's checker already strips a leading `=>`, so the
book can move to the marker chapter by chapter without breaking its own gate.

**What is compared.** The printed text, exactly as `print` would write it but without its
newline, against the claim's text. Both are trimmed of spaces and tabs at the ends, so
`print("  5")   # => 5` holds; leading and trailing blanks cannot be claimed either way
(settled 2026-12-27, round 2, item E). Comparing text rather than values keeps it to one rule.
It also means `# => 6.0` checks that a whole float prints as `6.0`, which is a real
property and was a real bug (2026-09-27).

The check runs at the statement, not afterwards against collected output. That avoids the
book checker's "order is not required" weakness: a claim on a print inside a loop is
checked on every iteration.

**Deliberately not in v1:**

- **Approximate claims** (`# => ~0.785`). A tolerance needs a rule. Leave it out until a
  real need shows up.
- **Claims on non-print expressions** (`xs.len()   # => 3` as a bare statement). These
  are attractive, but they turn a comment into an expression with a value, and the
  discard rules for bare expression statements already have history.
- **Multi-line output.** The book's ```text block already covers it.

**Implementation shape.** The isolation layer is the parse tree:

- The lexer keeps a `# =>` comment's text and its line.
- The parser attaches it to the `print` statement on that line as an optional field, so
  `claim: str?` sits on the print node.
- Only codegen in test or claims mode reads that field. The checker, the LSP and every
  other consumer see a print statement exactly as today.
- A `# =>` on any line other than a single-argument print is refused at `-c`, naming the
  line. Refusing it is better than ignoring it, because an ignored claim is a green that
  never ran.

**Both routes.** The Zig route emits the comparison through the runtime's show function.
The V route needs the same field read in `CodeGenV.zbr`, which is Fable's. Nothing about
the claim semantics is backend-specific, and that gives a free benefit: **every claim
becomes a cross-route oracle.** The same comment must hold on Zig and on V, which is
exactly the question `edgegen --vs-v` asks today with much more machinery.

**Red-check before landing.** Use the real cases, not mutations:

- chapter 6's `print(text[0])   # => H`, which must fail with `got 72`. Here the book was
  wrong, not the compiler (indexing a `str` gives a byte), and that is the point: a claim
  catches a wrong statement on either side;
- GH-178's `Math.sin(Math.PI / 2)   # => 1.0`, which must fail on 0.9.1 and pass on 0.9.2.

A control file with one right claim and one wrong one runs in the gate, and the gate
refuses if the wrong one passes.

**Cost.** In a normal build, zero: the field is never read. Under test, one show and one
string compare per claim.

## Proposal 2: contract coverage (`zebra --contracts`)

Two halves. The static half is cheap and comes first.

**Static half (`zebra --contracts F`, front end only, no build).** For each function and
type, the report lists:

- which contracts it has (`require` / `ensure` / `invariant`, with counts);
- whether it is public (a top-level `def`, a non-private method).

It ends with totals ("public functions with no contract: 212 of 240"), a list of those
functions, and JSON next to the text, as `--census` and `--coverage` do.

This is a report, not a gate. A count of contract-free functions is not a defect. It
tells you where a contract would pay. The contracts campaign then has an instrument
instead of a grep: the 9/1/2 baseline becomes one command and can be tracked over time.

**Dynamic half (`zebra test --contracts F`).** Each contract site gets two counters:

- **evaluated:** how many times the test run checked it;
- **seen false:** how many times it failed. That is meaningful only in a test that expects
  the refusal, such as one that asserts the raise.

The report then names two kinds of weak spot:

- **Never evaluated:** no test reached the contract, so the suite does not test it.
- **Evaluated but never seen false:** no test ever showed this contract can refuse. This
  is the repo's own rule, *never trust a check you have not seen fail*, applied to user
  contracts. A `require x > 0` that no test ever violated may be a check that cannot fire.

That last line is the part I'd most want. It turns the measurement discipline in CLAUDE.md
into something a Zebra user gets without having read CLAUDE.md.

**Implementation shape.** This uses the same pattern as `--coverage`: a counter per site
and JSON written on exit, flush included. It is built route-neutral rather than on the Zig
route's coverage plumbing, which has no V counterpart (see "Settled with Fable", point 5). Under
`--turbo` contracts are stripped, so `--contracts` with `--turbo` is refused by name.

## Not proposed here (Sean's decision)

Two ideas from the same conversation change what Zebra *promises*. They are listed so they
are not lost:

- **Boundary contracts survive `--turbo`.** Keep a public function's `require` in a
  shipping build and strip only the internal ones. This changes the contract-stripping
  contract that `contract_mode_check.sh` gates.
- **Range types** (`int in 0..100`). These extend the refinement aliases (`where`). The
  V route just gained them (GH-180) and the Zig route has #181 and #182 open, so this
  should wait until both routes agree on the aliases that already exist.

## Settled with Fable (2026-12-27)

Fable read the note, agreed to both proposals and takes the V half. Five points were
settled before any code. Fable measured the marker as free: `git grep -E '#\s*=>'` over
`*.zbr` gives 0 lines in the compiler repo and 0 in the engine; the same grep over `*.zbr`
and `*.md` gives 0 in the book, zebra-sci and the IDE (2026-12-27, with `# =` finding the
book's `# ==` as the control).

1. **What a failed claim does, the same on both routes.**
   - Under `zebra test`, a failed claim fails the current test the way a failed `assert`
     does, and the runner goes on to the next test.
   - Under `--claims F`, every failure is printed to stderr when it happens, in the line
     format above, and the program keeps running.
   - At the end the run prints `claims: N checked, H held, F failed, U never reached`
     (stderr) and exits 1 if F or U is non-zero. A program that itself exits non-zero
     keeps its own code.
   - A run that ends through `sys.exit` prints the summary first, through the same exit
     path that flushes coverage.
   - A run that ends in a panic has already printed each failure as it happened, so the
     panic costs only the summary line. That run is a failure either way.
   - The cross-route oracle depends on this agreement, so the two routes must match line
     for line.
2. **Zero claims is not a pass.** `--claims F` refuses (exit 2) a file in which no claim
   was checked. The compiler knows the static set of claim sites, so a claim the run never
   reached is named by line (`claim never reached at f.zbr:40`) and counts as U above. A
   claim in a branch nobody runs is exactly the "green that never ran".
3. **Which print.**
   - Only the single-argument, newline form is allowed. A claim on the no-newline form is
     refused at `-c`, because a claim is a line.
   - For a print statement that spans lines, the claim sits on its last line.
   - An empty claim (`# =>` and nothing after it) is refused, naming the reason. Claiming
     an empty line is not supported in v1.
   - The claim is trimmed, and so is the printed text it is compared with (round 2, E).
4. **"Seen false" needs a run that survives the refusal.** A failed contract ends the
   process on both routes (on V through `zbr_panic`), and there is no in-process
   expect-a-refusal form. The dynamic half therefore works the smoke_run_fail way:
   - each run writes its counters, and the panic path flushes them too;
   - the report merges every counter file in a directory;
   - "seen false" means some run in the set ended on that contract.
   An in-process form (contracts raising rather than trapping under test) is the
   alternative. It changes the error model, so it is not chosen here.
5. **Route-neutral from the start.** CodeGenV.zbr has no coverage instrument, and 1.0 is
   going V-only, so the dynamic half must not be built on Zig-only plumbing. Its design:
   - the emitter fills a counter table of `(file, line, kind)` sites;
   - one runtime function per route writes the same JSON schema;
   - it lands on both routes in the same change, or on V first.
   The static half is front-end-only and already route-neutral. Claims can go Zig first,
   since Fable's V half follows at once.

**Interface for the V half:**
- **The field:** `Ast.StmtPrint` gains `claim: str?`, set by the parser from a `# =>`
  comment on the statement's last line.
- **The mode:** it reaches `generateV` as a new `check_claims: bool` parameter beside
  `strip_contracts` / `test_mode`. On the Zig route it goes into CodeGen's existing mode
  flags.

I land the AST field and the parser first, as a commit that emits nothing new. Both
emitters then read it.

## Settled with Fable, round 2 (2026-12-27)

Written before either route's checking half, so both are built to one text. These refine
point 1 and 2 above where they differ.

- **(A) Whose claims.** Only the root file's. A claim in a `use`d module is parsed (and
  refused if misplaced) but not checked in that run; it is checked when that file is the
  root.
- **(B) The site table.** Keyed by `claim_line`, one site per line.
  - Under `--claims F`: the root's claims, minus those inside what the test runner runs —
    a top-level parameterless `def test_*`, and a parameterless `static def test_*` in a
    root class or struct. A `test_` def with parameters, or a non-static method named
    `test_x`, is an ordinary function and its claims are sites.
  - Under `zebra test F`: the root's claims, minus those inside the program's entry — the
    top-level parameterless `main`, and a parameterless `static def main` in a root class.
- **(C) A failure never traps or returns an error.** The runtime prints the failure line
  when it happens and counts it. Under `zebra test` the harness reads the count before and
  after each test, and a test whose count grew fails. Its reason is the first claim failure
  line inside it, unless the test also returned an error, in which case that error is the
  reason. A test runs on after a failed claim (unlike `assert`). One mechanism serves both
  modes, and a claim in a helper or lambda behaves like one in the test body.
- **(D) Counting.** N is the number of checks performed (a claim in a loop counts each
  time), H + F = N, and U is the number of sites never hit.
- **(E) Output, all on stderr.** One line per failing check, when it happens:
  ``claim failed at f.zbr:3: expected `H`, got `72` `` (`got` is the trimmed printed text).
  At the end, after everything the program printed: `claim never reached at f.zbr:L` for
  each unhit site in ascending line order, then
  `claims: N checked, H held, F failed, U never reached`. Under `zebra test` these come
  after the `\nN passed, M failed` line. Nothing at all is printed when the site table is
  empty, so a test run with no claims is unchanged.
- **(F) Exit codes.**
  - `--claims F` on a root with no sites after (B): refused before building, exit 2.
  - `--claims F` on a root with no entry `main`: refused by name, exit 2 ("run `zebra test
    F`, which checks claims"). A flag never changes the mode. A `main` that takes
    parameters (V only) is refused too.
  - Otherwise, a program that exits 0 with F or U non-zero exits 1; a program that exits
    non-zero keeps its code. The summary prints on a normal return and through `sys.exit`
    (Zig: in `_zbr_exit`, because a defer cannot change `main`'s status), and after an
    uncaught error's message.
  - A panic prints no summary; the failure lines already printed are the record.
  - Under `zebra test` claims are always checked (`--claims` is accepted and redundant).
    U does not change the exit, since an `--only` run leaves most sites unhit; F fails its
    tests, which fails the run.
- **CLI.** `--claims` is refused by name with `--library-mode`, `--shared`, `-c`,
  `--single-file` and `--no-runtime-module` (one runtime is needed for one table). `--target
  v` checks claims since the V half landed (2026-12-27): the same two refusals in the same
  words from `vTarget`, read off `VResult`. On the driver, one `check_claims` bool reaches both
  emitters (`generateV`'s trailing default parameter).

## Order, if agreed

1. Static `--contracts` report: small, front end only, no runtime change.
2. Claims on the Zig route, with the control and the two real red-checks.
3. Claims on the V route (Fable), then the cross-route check falls out.
4. Dynamic `--contracts`.
5. The book moves to `# =>` chapter by chapter, and `validate_run.py` keeps working
   through the change.

## Decided by Sean (2026-12-27)

- **Marker spelling:** `# =>`.
- **When claims are checked:** only under `zebra test` and `--claims`. A plain `zebra F` run
  ignores them, so writing a comment never changes what a normal run does.
- **Fable** takes the V half once the AST field and parser land.
