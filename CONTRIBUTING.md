<!-- doc-status: live -->
# Contributing to Zebra

Zebra's compiler is written in Zebra (`selfhost/`), and the repository carries a ladder of
gates that check it. Most of this document is about evidence: what a bug report needs so that
someone else can reproduce it, and what a pull request needs so that a reviewer can trust it.
Both exist for the same reason: the person reading your report or your change did not see what
you saw, and the evidence is how they get to.

- [Reporting a bug](#reporting-a-bug)
- [Proposing a feature](#proposing-a-feature)
- [Building and testing](#building-and-testing)
- [Pull requests](#pull-requests)
- [The red-check](#the-red-check)
- [Bug numbers: `GH-N` and the old `BUG-NNN`](#bug-numbers-gh-n-and-the-old-bug-nnn)

## Reporting a bug

Bugs are GitHub issues: https://github.com/torial/zebra-language/issues. Use the **Bug report**
form; it asks for everything below. Security problems go through [SECURITY.md](SECURITY.md)
instead, never a public issue.

What makes a report one we can act on the same day:

1. **A complete, minimal program.** Paste the whole `.zbr` file, not a fragment. Then shrink it:
   if deleting a line keeps the bug, delete the line. A ten-line repro gets fixed; a project
   that "fails somewhere" gets a question back.
2. **The exact command and the full output.** Paste the error text as printed. Paraphrased
   errors lose the line and column, and the column is often the clue.
3. **`zebra --version`, your OS and CPU, and how you installed.** The compiler emits Zig and
   builds it, so the platform matters more than it would for an interpreter.
4. **What `zebra -c file.zbr` says.** `-c` runs only the front end (parser, resolver, type
   checker). If `-c` accepts a program that then fails to build — especially with an error that
   names a `.zig` file — that is a front-end gap: Zebra should have refused it with a Zebra
   message. Saying which side of that line the failure is on halves the search.
5. **Which backend and build mode.** The default backend is Zig; `--target v` is the second.
   For anything involving memory, arithmetic or a crash, run it both in the default (Debug)
   mode and with `--release`, and say which shows the bug. Some defects exist in only one mode.
6. **Expected, and why.** Point at the QUICKSTART section or the rule you relied on. "Python
   does X" is useful too; Zebra borrows a lot from Python and differs on purpose in places.

Two habits the project's own maintainers follow, which make a report better:

- **Reproduce before filing**, from a clean file, and say so. If you could not reproduce it a
  second time, say that instead; an intermittent bug is still worth filing, labelled as such.
- **Keep the workaround, and put the issue number beside it.** When you write around a bug,
  leave a comment at the workaround (`# GH-N: written this way because ...`). It records what
  the bug cost, and when the issue closes, the comment tells you which code can go back to its
  natural form. Two of the old ledger's entries (BUG-311, BUG-312) were found that way, from
  workarounds a port had quietly accumulated.

## Proposing a feature

Use the **Feature or language proposal** form. Start from a program you wanted to write and
could not, or could write only awkwardly. Zebra is working toward a 1.0 stability promise, so
new syntax is weighed carefully, while library functions, CLI options and better error
messages are easier to take.

## Building and testing

You need **Zig 0.17.1** (the version in `.zig-version`) and Bash (Git Bash on Windows). Nothing
else: the repository builds with `zig` alone.

```bash
zig build                                   # build the compiler -> zig-out/bin/zebra
zig build run -- path/to/file.zbr           # compile and run a Zebra file
```

The repository's tools pin the Zig version and refuse to run under a different one. They look
for it in `$ZEBRA_ZIG_DIR`, then in a `zvm` install (`~/.zvm/0.17.1/`), then on `PATH`.

**Changing the compiler.** Edit `selfhost/*.zbr`, never the generated `selfhost/*.zig`, and
rebuild with:

```bash
bash tools/rebuild.sh                       # regenerate selfhost/*.zig from *.zbr, then build
bash tools/rebuild.sh --module CodeGen      # faster inner loop: regenerate one module
```

Before committing, run the full `rebuild.sh` (not `--module`). If your change alters code the
compiler emits for its own source, run it a second time: the second run must change nothing.

**The gates.** `tools/gates.sh` runs the checks in cumulative tiers:

| tier | command | time | run it when |
|---|---|---|---|
| static | `bash tools/gates.sh --static` | about 2 min | you changed docs, tools or ledgers |
| fast | `bash tools/gates.sh --fast` | a few minutes | mid-change |
| quick | `bash tools/gates.sh` | 10–20 min | after any `selfhost/` edit; CI runs this on every PR |
| full | `bash tools/gates.sh --full` | 40 min – 2 h | before submitting a compiler or runtime change |

`bash tools/gates.sh --list` prints what each tier runs and what each gate cannot see. A run
ends with one terminal line, `gates: N/M PASS (tier)` or `gates: N FAILED — names`; that line is
the evidence a pull request pastes. `bash tools/doctor.sh` tells you whether the tree is in a
state where results can be trusted (a stale build, a leftover process holding a lock).

## Pull requests

The [pull request template](.github/PULL_REQUEST_TEMPLATE.md) is the checklist. What it asks
for, and why:

- **CI `gates (quick)` green.** It runs automatically on Linux and Windows.
- **The static tier, run locally**, with its terminal line pasted. It takes a couple of minutes
  and catches documentation and tooling drift that would otherwise fail CI later.
- **A bug fix comes with a test that fails without it.** Add `test/gh<N>_<short_name>.zbr`
  (N = the issue number) and register it in `tools/selfhost_smoke.sh`:
  - `smoke_run test/gh<N>_x.zbr "expected output"` — the program must run and print that text;
  - `smoke_tc_fail test/fail_fixtures/gh<N>_x.zbr "expected message"` — the compiler must refuse it
    with that message.

  Make the expected text the thing the bug got wrong. A test that only checks "it compiles" can
  pass while the bug is still there. CI then runs [the red-check](#the-red-check) on it.
- **A compiler or runtime change passes the full tier.** Paste its terminal line. If you cannot
  run it (it is long, and CI runs it on a schedule rather than per PR), say so in the PR and a
  maintainer will run it before merging.
- **The regenerated `selfhost/*.zig` are committed**, and a second `rebuild.sh` leaves the tree
  unchanged.
- **A surface change updates the docs:** `QUICKSTART.md` for syntax and semantics, and
  `python tools/surface_inventory.py --write` to regenerate `docs/SURFACE.md` (the `surface-freeze`
  gate fails until you do).
- **A new refusal is measured.** If the compiler now refuses something it used to accept, say
  what corpus you ran it over and what it refused. Breaking working programs needs a reason.
- **`CHANGELOG.md`** gets an entry under *Unreleased* that cites the issue as `GH-N`. That entry
  is how the project records a fix: the `bug-fixture` gate reads it and requires a test that
  runs for every `GH-N` it cites.
- **`Fixes #N`** in the PR description, so merging closes the issue.

## The red-check

A test proves a fix only if it fails without the fix. The **red-check (PR)** job checks that on
every pull request: it builds the compiler from the PR's base branch and from the PR, and runs
`tools/redcheck.sh` over every `test/*.zbr` the PR adds. Each of the test's registrations in
`tools/selfhost_smoke.sh` must **fail on the base and pass on the PR**, judged by the smoke
suite's own helpers, so the expected output is the one you registered.

Run the same check locally before pushing. A second worktree keeps the two builds apart; each
compiler reads its runtime files from its own checkout, so the `main` build really is the old
compiler, runtime included:

```bash
git fetch origin
git worktree add ../zebra-main origin/main
(cd ../zebra-main && zig build)
bash tools/rebuild.sh
bash tools/redcheck.sh --base ../zebra-main/zig-out/bin/zebra --head zig-out/bin/zebra --since origin/main   # compares COMMITS: commit first
git worktree remove ../zebra-main
```

If a test passes on the base, it does not test your change: change the test, not the fix. The one
exception is a test that pins behaviour which already worked — a control showing that a new
refusal leaves valid code alone, for example. Say so on any line of the fixture:
`# redcheck: passes-on-base <reason>`. The reason is required, and a reviewer will read it.

## Bug numbers: `GH-N` and the old `BUG-NNN`

Until 2026-12-08 the project kept its own ledger, [BUGS.md](BUGS.md), with numbers `BUG-NNN`.
That ledger is frozen. Its open entries became GitHub issues whose titles keep the old number
(`BUG-702: ...`), and [tools/bug_issue_map.tsv](tools/bug_issue_map.tsv) maps each one to its
issue. Fixed entries remain in [BUGS_FIXED.md](BUGS_FIXED.md).

- New references use **`GH-N`** (the issue number): in code comments, in fixtures
  (`test/gh<N>_*.zbr`), in `CHANGELOG.md`.
- `BUG-NNN` references already in the code stay valid; look them up in the ledgers or the map.
- Use `Fixes #N` in a commit message or PR only when it really fixes the issue, since GitHub
  closes the issue on merge.
