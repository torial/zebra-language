<!--
Thank you for the pull request. The checklist below is what a maintainer checks before review.
It asks for PASTED evidence because the project's gates are the review's first reader: a
change the gates have seen is a change we can reason about. CONTRIBUTING.md#pull-requests
explains each item and gives the commands.
Delete the sections that do not apply (for example "Bug fix" on a docs-only change).
-->

## What and why

<!-- One paragraph: what changes for someone using Zebra, and why. Link the issue. -->

Fixes #

## Kind of change

- [ ] Bug fix
- [ ] New feature or surface change (syntax, CLI, a builtin, a library function)
- [ ] Compiler or runtime change with no user-visible effect (refactor, performance)
- [ ] Docs, tools or CI only (no `selfhost/` change)

## Evidence

### Every pull request

- [ ] CI **gates (quick)** is green on this PR (it runs on its own; nothing to paste).
- [ ] `bash tools/gates.sh --static` passes locally. Terminal line:

```
gates: N/M PASS (static)
```

### Bug fix: the test fails on `main` and passes here

- [ ] The fixture is `test/gh<N>_<short_name>.zbr` (N = the issue number), registered in
  `tools/selfhost_smoke.sh`.
- [ ] The smoke registration asserts the behaviour the bug got wrong, not just "it compiles".
- [ ] CI **red-check (PR)** is green: it builds `main` and this branch and requires each new
  test to fail on `main` and pass here (CONTRIBUTING.md#the-red-check; run it locally with
  `tools/redcheck.sh`). A test that passes on `main` on purpose says why in the file:
  `# redcheck: passes-on-base <reason>`.

### Compiler or runtime change (`selfhost/`)

- [ ] `bash tools/rebuild.sh` was run and the regenerated `selfhost/*.zig` are committed.
- [ ] Running `bash tools/rebuild.sh` a second time changes nothing (`git status` clean).
- [ ] The FULL tier passes. Terminal line:

```
gates: N/M PASS (full)
```

  If you cannot run FULL (it takes 40 minutes to two hours), say so here and a maintainer will.

### Surface change

- [ ] `QUICKSTART.md` describes it (with an example the doc-example gate can parse).
- [ ] `python tools/surface_inventory.py --write` was run and `docs/SURFACE.md` is committed.
- [ ] A new refusal of code that used to compile was measured: say on what corpus, and what it refused.

### Every change a user could notice

- [ ] `CHANGELOG.md` has an entry under **Unreleased** citing `GH-N`.

## Anything a reviewer should know

<!-- Risks, what you could not test (another OS, --release, a GUI backend), follow-up work. -->
