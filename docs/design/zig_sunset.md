<!-- doc-status: design -->
# Zig sunset — making V the only backend

**Status:** DRAFT, 2026-12-09. Written by the Zebra seat (Opus) after the engine / V seat
(Fable) put in its input, then read and edited in place by Fable the same day (§8 says what
changed and what is still open between the seats). Anything not quoted from an
earlier decision is a PROPOSAL. Sean asked for it on 2026-12-09: "start making a plan and
coordinate with Fable re: migration to V, and gating criteria, what areas need to be changed
in all the ancillary projects (whether documentation or infrastructure like sprocket and
ide)". Machine time is reserved for Sean's day job while this is written, so **no figure in
this document was measured today**. Each one names where and when it was measured.

Sources:
- `docs/design/v_backend_poc.md` ("the note"), especially its Recommendation (around line 2586).
- `docs/NEXT_STEPS_to_1.0.md` lines 196-261.
- Fable's input: wiki `pages/projects/project_zig-sunset_engine-seat-input_2026-12-09.md`.
- Two read-only surveys of this repo and the ancillary repos, done 2026-12-09.

Shape borrowed from `docs/design/bootstrap_sunset.md`: each step is gated, and nothing is
deleted until whatever replaces it is green.

## 0. Already decided (quoted, not reopened)

| Decision | Who, when | Where |
|---|---|---|
| Integer overflow traps by default on both backends; wrapping operators are explicit | Sean, 2026-10-30 | note, "Decisions that are Sean's" 1 |
| `v"..."` is the successor to `zig"..."` | Sean, 2026-10-30 | note, decision 3 |
| The next release does not wait for V | Sean, 2026-10-30 | note, decision 2 |
| 1.0 platforms: Windows, macOS, Linux, Vinix; AMD64 and ARM | Sean, 2026-10-30 | memory record of that day |
| Memory: a collector by default, allocators opt in (supersedes reference counting as the plan) | Sean, 2026-11-09 | `docs/design/memory_model.md` head |
| V-route work outranks Zig-route adjustments, and every Zig interop mechanism gets a V analogue (`extern def` into C, `use foo` finding `foo.c` / `foo.v`, `v"..."`) | Sean, 2026-11-30 | wiki `project_zebra-v-interop_2026-11-30` |
| **The drop condition.** No release drops Zig until (a) the compiler builds and round-trips on V, (b) output_sweep's corpus prints the same on both routes, and (c) Opus and Fable both say yes in writing | both seats, endorsed by Sean 2026-11-30 and 2026-12-03 | memory, project-v-route-priority |
| Release naming: the last Zig-bundled release is **0.ZIG** (= 0.973714155667); some V-only releases come before 1.0 (**0.ZV** = 0.9926 proposed) | Sean, 2026-12-03 | same |
| **DECIDED 2026-12-09 (Sean): 1.0 ships with V as the sole default; quality over speed (§7).** Previously: whether 1.0 waits for V to be the default is OPEN. Reassessed **2026-12-10**: if both seats, each re-forming the position fresh that day, still say 1.0 should not wait, that is the decision | Sean, 2026-11-10 | NEXT_STEPS_to_1.0 lines 251-261 |

## 1. Where things stand (read, not re-measured)

The headline: the V route is a **backend that only emits**. `zebra --target v x.zbr` writes a
`.v` file, prints a run line, and exits (`selfhost/main.zbr` around line 5438). It does not build,
run, test, or debug. Almost every V witness checks against a **fresh Zig run**:
- `tools/v_check.sh` diffs every row against a Zig control.
- The engine's `v_host_check.sh` compares against the Zig ReleaseFast host.
- `gates.sh` sources the Zig pin even for `--v`.

Today, Zig is how we know V is right. Retiring it means first giving each check an answer that
does not depend on Zig.

| # | Exit criterion (note, around line 2586) | State | Last measured |
|---|---|---|---|
| 1 | Safety parity | Mostly green. Overflow traps alike in 18 generated cases; a nil unwrap names its place. **Gaps:** evaluation order (BUG-881: tcc evaluates left to right, gcc right to left) is checked only by hand in WSL; the rows are in `--v` only, off the gate ladder; nothing runs under `-prod` | v_check, 2026-11; Fable 12-09 |
| 2 | Corpus parity | **Measured 2026-12-09 on GitHub runners** (`.github/workflows/v-census.yml`, run 48376398559 on a0f18db, V 0.5.3 release zips, `-gc boehm`, judged against the Zig-recorded `tools/output_baseline.txt`, 466 files): **273 identical on Linux and on Windows**; differs 18 / 16; does not build 40 / 42; refused 132; emit failed 3. Reproduced across three runs (272 before a harness fix that forwarded compiler warnings). Of the refused and emit-failed, 9 are Zig-only by construction and now count in their own bucket (`tools/v_census_zigonly.txt`, each with a disposition), so the debt buckets read refused 126, emit failed 0. The Windows-only build failures are `thirdparty/sqlite` missing from `v_windows.zip` (decision 5 closes them). Groups and the split between the seats: Fable's message of 12-09, recorded in the wiki page | census 12-09 (the October 237 of 598 was a different set: smoke's positive set against fresh Zig) |
| 3 | Memory without pauses | Green **for the engine** under Boehm: 16.73 ms a frame against the Zig host's 16.70, one 15 ms collection in two minutes. Reference counting over `-gc none` is not built. The compiler as a long-running LSP server under Boehm has not been measured | Fable, 2026-12-09 (`docs/V_HOST_PORT.md`, engine repo) | <!-- doc-lint-ok: the GameEngine repo's document -->
| 4 | A toolchain a stranger can install | Half. The V pin is now a release (0.5.3). There is no pin file in this repo (the path is hard-coded at `gates.sh` and `v_check.sh`), no installer, no CI. Nothing has been built on a clean machine; macOS has never been tried | survey 12-09 |
| 5 | Instruments re-homed | Red. No census, leak report, coverage, or debugger map on V. The engine's 327 test executables run only through Zig | survey; Fable 12-09 |
| 6 | Surface decided | Half. `v"..."` is decided but not in the lexer. Not decided: node-addon, DynLib / `--shared`, `--library-mode` with a non-V host, census, coverage, `zebra debug`. `extern def` on V is not handled by CodeGenV, and whether it is refused cleanly is unverified | survey 12-09 |
| — | The compiler building itself on V (drop condition a) | **True in October, not re-measured.** Fixed point on 10-13 and again on 10-15 (note around lines 1340-1365): generations 0, 2 and 3 are identical, and generation 2's `--emit-zig` matches. The script and artifacts live **outside the repo**. The only in-repo witness is v_check's LSP row, which shows "builds and answers initialize", not "round-trips". The emitted `selfhost/main.v` is gitignored, so there is **no V stage-0** | note; survey |
| — | Output parity on both routes (drop condition b) | **No instrument exists yet** | — |

## 1b. Re-measured 2026-12-20 (Opus, at Sean's request: "evaluate the current state of the V compiler in terms of readiness of transition from zig to V")

Measured today on `main` (70a85e8 and the commits just before it), V c4dee97 locally and the
0.5.3 release on CI. Each row names its instrument.

| Gate | State today | Instrument / receipt |
|---|---|---|
| Drop condition (a), the compiler on V | **Holds, by hand.** `zebra --target v --partial selfhost/main.zbr` writes 92,882 lines of V (63,227 on 10-15); V builds it in 39 s; the V-built compiler emits generation 1 **byte-identical** to generation 0, and generation 2 to 1 (sha256 8505ee49...). The V-built compiler's `--emit-zig` of the whole compiler is 14/14 files byte-identical to the Zig-built compiler's (a planted one-line change is seen). Two functions are stubbed in the V-built compiler, both `zig"..."` comptime tests (`selfHostedBackendUsable`, `dbgIsWindows`, main.zbr 4862/4870; October had 15 refusals). Not a gate: no `tools/` script, no committed stage-0 (D1). Its version string is still `zebra (V backend, proof of concept)` | the steps above, in `.zebra-tmp/zz_veval/fp` |
| F2 / D2, corpus parity | **276 of 466 identical** on both Linux and Windows (59%; 273 on 12-09). Linux: differs 18, does not build 38, refused 125, Zig-only 9. Windows: differs 16, does not build 40. Of the 125 refused, 56 name library surface (Regex 7, ThreadPool, Shell.run, Progress, Path, Csv, Compress, Json.parseStrict, DateTime.fromEpoch, Build, Math.sinh, ...) and 69 a language construct: dict literals 6, user generic classes 8, `is` on a class 5, destructuring / **contracts** / yield 5, `branch` struct patterns and guards 4, type aliases with parameters 3, error unions / streams / fn types 5, mixins, `extend`, enum base types, generic interfaces, SIMD. The 38 that do not build are 38 emitter leaks into V's compiler (shadowed globals, ZMap methods, closure copies, ...) | `v-census.yml` run 50667339164 (and 50666514597, Linux) |
| F1, safety parity | `v_check` **179 rows, every one identical** to a fresh Zig run, and `v-plugin` 16/16 (`gates.sh --v`, 2/2, 23 min). Still the `--v` focus set only: no tier and no CI job runs it; BUG-881's order witness is by hand | `gates.sh --v` today |
| F3, `-prod` | Not measured; nothing runs an optimised V build of the corpus | — |
| F4, memory | Engine green under Boehm (Fable, 12-09); the compiler as an LSP server for an hour not measured | — |
| F5, miscompile guards | No list file; the known V bugs are cited inside `v_check.sh` only | grep |
| F6, two OSes | Linux and Windows on CI (the census). macOS never tried | census |
| F7, failure text | Not asserted corpus-wide | — |
| F8, the pin | **Not met, and split:** the local gates hard-code V **master c4dee97** (`gates.sh` 897/900, `v_check.sh` 73); CI and the engine use the **0.5.3 release**. No `.v-version`, no `tools/v_toolchain.sh` | grep | <!-- doc-lint-ok: the proposed F8 tool, not yet written -->
| F9, the route runs | **Not met.** `--target v` writes a `.v` and prints a `v run` line; it builds and runs nothing. Since 2026-12-21, `--release`, `--coverage`, `--cpu` and `--library-mode` are **refused by name** under `--target v` (exit 2, no `.v`), and so is **`zebra test --target v`** (#119: it used to write the program's `main`, not its tests, so a failing test exited 0). All are cli-surface legs, red on the previous compiler. `--turbo` reaches the V emitter with GH-110. `--emit-exe` and `--census` were already refused. The V test runner is still owed (Fable's) | cli-surface |
| F10, surface | Mostly decided (§4, §7). Built since 12-09: DynLib both sides; `extern def` on V with `use foo` finding `foo.c` or a prebuilt library (12-22: `test/v_extern_libc_test.zbr`, `test/v_c_dep_test.zbr`; a `.c` with a `.h` beside it and a `foo.v` are not built). Not built: `v"..."` (not in the lexer), node-addon on V, coverage on V | grep; v_check rows |
| F11, tests moved | Not met (the engine's 327 test executables run on Zig) | — |
| F12, stranger install | Not met: no release packages V or a C compiler | release.yml |
| D3-D6 | Not started (they follow FLIP) | — |

**Reading (Opus):** the route is a real compiler -- it hosts itself to a fixed point, reproduces
the Zig-built compiler's output exactly, and 179 checked rows agree -- and it is not ready to
flip. The distance is mostly not the emitter's quality but its **coverage** and the **driver**:
41% of the corpus cannot yet be measured on V (refused or not building), contracts among the
missing constructs, and the route still cannot build, run or test a program itself. Cheapest
first, by this seat's estimate: F9's refusals by name and #119 (a day); F8's one pin and the
`--v` set on CI (a day); D1 as a `tools/` gate with a committed stage-0, now that it holds (a
day or two); then the corpus burn-down, which is the long pole and is mostly CodeGenV (Fable's)
with the front-end half this seat's; then instruments and packaging. The CI census also died on
Windows today for a reason that was not V's (`unzip` gone from the runner image; fixed in
70a85e8) -- which is F11's point in miniature: an instrument nobody runs regularly breaks
unseen.

**Proposed split of the next work, for Fable to answer** (Opus, 2026-12-20; Sean asked the Zebra
seat to coordinate this with Fable on Fable's return). Ownership as §3 and §8 have it: CodeGenV
and `zebra_rt.v` are Fable's except the runtime's SQLite section; the driver, `tools/` and CI
are the Zebra seat's. Nothing here is started; each line waits for Fable's yes or change.

1. **F9, the driver (Zebra seat).** Refuse by name under `--target v` every flag it ignores
   today (`--release` until it maps to `-prod`, `--turbo`, `--coverage`, `--cpu`,
   `--library-mode`), and refuse `zebra test --target v` by name now (#119), so the false
   green ends at once. The V test runner itself is emitter work: Fable's, or the Zebra seat's
   with Fable's word.
2. **F8, one pin (joint decision, then Zebra seat).** The local gates run master c4dee97 and
   CI and the engine run 0.5.3. Proposal: 0.5.3 everywhere, unless c4dee97 still carries
   something 0.5.3 lacks (it was taken for net.http's certificate checks, BUG-748). Then
   `.v-version`, `tools/v_toolchain.sh`, and `gates.sh --v` on CI. <!-- doc-lint-ok: the proposed F8 tool, not yet written -->
3. **D1, the self-build as a gate (Zebra seat), after the pin.** `tools/` script: emit,
   build, emit twice, compare, then the V-built compiler's `--emit-zig` against the Zig-built
   one's; a committed stage-0 whose inlined runtime must equal the committed `zebra_rt.v`
   (§8, answer 1). The two stubbed `zig"..."` comptime tests in main.zbr need V spellings
   (Zebra seat: main.zbr).
4. **The corpus (mostly Fable's).** 38 emits V refuses (leaks: the first to take, since each
   is a wrong `.v`), 69 language refusals, 56 runtime-surface refusals. The Zebra seat offers
   the front-end half (the refusals that say the emitter does not know a type) and any slice
   of CodeGenV Fable hands over.
5. **Questions for Fable:** does the reading above match the engine seat's? Is the order
   right? Anything measured on the engine side since 12-09 that changes a row?

**Agreed, 2026-12-21** (Fable's reply to the five items; the Zebra seat accepts it as written).
Fable said yes to the reading and to the order.

1. **F9:** refuse by name now (Zebra seat). That covers `--release`, `--coverage`, `--cpu` and
   `--library-mode` under `--target v`, and `zebra test --target v` (#119). `--turbo` is left
   out: Fable's GH-110 (branch `v-gh110-contracts`) makes it reach the V emitter, so refusing it
   here would only be undone. The V test runner itself is Fable's, after GH-110, and replaces the
   #119 refusal.
2. **F8: 0.5.3 everywhere.** Fable checked that c4dee97 is an ancestor of the 0.5.3 tag
   (`merge-base`), so 0.5.3 has the net.http certificate checks c4dee97 was taken for (BUG-748).
   The GH-113 and GH-110 fixtures print the same and are `-prod -check` clean under c4dee97,
   0.5.3 and master b927ab7. **The flip waits for one measurement:** a whole `v_check.sh` under
   0.5.3 (Fable runs it after the GH-110 gates). Two notes for the pin:
   - under 0.5.3 and c4dee97 an array slice is not cloned (vlang/v#33526: fixed on master, in
     no release yet);
   - master's `-prod` refused GH-113's line, which is fixed now.
3. **D1 after the pin:** yes (Zebra seat).
4. **The corpus.** Fable takes the 38 emits V refuses first, then the language refusals. The
   Zebra seat takes the "type the emitter does not know" half. GH-110 takes "contracts" off the
   dropped list. They were never refused before, only dropped silently, so the census counted
   only the nested-contract refusals.
5. **Engine-side rows since 12-09:**
   - **F3:** the engine's `v_host_check.sh --build` asks `v -prod -check` of both V hosts on
     every chain that touches game code. So `-prod` is measured for the engine's 180-odd emitted
     files, not for this repo's corpus.
   - **F4:** under Boehm the engine allocates 0.6 MB/s over the autoplay (since 12-08), at
     frame-time parity with the Zig host as played.
   - **F8:** master b927ab7 was evaluated 12-19; all three hosts build. The pin stays 0.5.3.

**Re-counted 2026-12-23** (Fable, on the `v-mime` branch before its merge at f012f5c; V 0.5.3,
Windows; the same 466 programs; table at `.zebra-tmp/gh119/recount/summary.tsv`, beside the
12-20 column). F2 / D2 moves from **276 to 408 identical** (59% to 88%). Refused **125 to 47**;
does not build **40 to 1**; differs **16 to 1**; Zig-only 9, unchanged and not run.

- The one that does not build is `csv_test`. On 12-20 it was refused; it now emits whole
  (`nothing refused`), and V's compiler rejects the `.v` on `HttpResponse.ok`.
- The one that differs is `tco_test`, and neither route is right: both overflow the stack,
  because neither lowers a self tail call (#143). The Zig route prints `Stack overflow (no
  address available)` on standard error and then faults (`0xC0000005`, which `zebra` reports
  as exit 5, #94); the V route panics with its own text. So the row differs in wording only.
- `bug120_sys_readline_test` reads as IDENTICAL, but its run was killed on both routes (it
  reads standard input), so that cell is not a reading. Of the 408, 407 are.
- The 47 refused are listed by name in the table. A sample of first refusals, read 12-23 with
  `--target v` on the merged tree: library surface the V runtime lacks (Regex in
  `regex_test` and `raw_string_test`; ThreadPool), and language constructs (a mixin, an
  `extend`, a type alias with a constraint, a stream or error-union type in
  `refinement_type_test`, `hash()` on a receiver the emitter cannot type in `derive_test`).
  The type-alias refusal names line 0 (`type_alias_test.zbr:0`), a refusal without its
  place.

## 2. The gates

There are two milestones, the same order the note recommends ("flip, keep Zig second for one
release, retire").

### FLIP: V becomes the default backend; Zig stays, selected by a flag

**F1. Safety parity, on the ladder.** The G1 matrix (overflow, sized conversions, nil, index)
runs as a gate over both backends, not only in `--v`. It also runs under gcc and clang, because
evaluation order belongs to the C compiler (BUG-881).

**F2. Corpus parity.** Every program in the positive set prints identically on V, apart from a
documented list of harness skips. Each skip names its reason; a skip without a reason fails.
Witness: `output_sweep --target v` checked against the **existing** `tools/output_baseline.txt`.
That baseline is already a stored answer recorded from the Zig route, so this witness needs no
live Zig. The same goes for full_sweep with V's build in place of `zig build-exe`.

A stored oracle needs a **writer that is not the route it judges** (Fable, from the engine's
goldens of 12-08 and 12-09). After DROP nobody can re-record the baseline from Zig, so before DROP
the baseline gets a two-step writer from the V route: a run that finds a line different *proposes*
it with its diff and still fails; a separate command *accepts* a proposal only if the baseline is
still the bytes it was proposed against. One command that both finds and overwrites turns a
regression into the specification. And a baseline line must hold nothing the program read back
from the machine: the engine's goldens went stale three times on an unchanged game (a saved look,
a maps folder, a saved level), each time because a run read what an earlier run had written.

**F3. An optimised build is part of parity** (Fable). The corpus builds with `-prod` and runs
identically under gcc and clang. Precedent: engine F75, where every emitted program could not be
built optimised for two weeks and no check asked. `v -prod -check` is the cheap form, but it does
not run the optimised program.

**F4. Memory as an outcome, not a mechanism** (Fable's restatement; the Zebra seat agrees).
Memory stays bounded with a stated pause bound under the route's default collector. It is measured
on the engine at 60 fps and on the compiler running as an LSP server for one hour. RC over
`-gc none` becomes an optimisation with its own case to make, not a gate. This matches Sean's
2026-11-09 direction (a collector by default).

**F5. A guard per known V miscompile, re-read at every pin move** (Fable). Under 0.5.3 the
known ones are:
- a slice not cloned although V says it was (vlang/v#33526);
- a function named like a private builtin, silently replaced (#32404);
- a local shadowing a const;
- an `int` array handed to C must be `i32`.

For each one, the emitter or a checker makes it impossible in emitted code. A `tools/` list
names them, and the pin-move procedure reads that list.

**F6. Two operating systems, two C compilers.** At minimum Windows + tcc/clang and Linux + gcc.
macOS before 1.0, per the platform decision.

**F7. Failure text parity.** On both routes, a panic names its `.zbr` file and line. This is
asserted corpus-wide, not only in the engine's panic row.

**F8. The pin is a V release, and moving it follows a written procedure.** A `.v-version` file
plays the role `.zig-version` plays today, read by a `tools/v_toolchain.sh` that refuses any <!-- doc-lint-ok: proposed tool, not yet written -->
other version. <!-- doc-lint-ok: proposed tool, not yet written --> This replaces the hard-coded `C:/Projects/v-c4dee97/v.exe` paths.

Three things the procedure has to say, each learned by moving the pin (Fable):
- **What the pin is made of.** A git checkout of a V tag is not a working V: it has neither
  `thirdparty/tcc` (from vlang/tccbin) nor `thirdparty/sqlite` (downloaded by
  `install_thirdparty_sqlite.vsh`). The pin names the release artifact and anything added to it.
- **A pin move re-proves D1** (the fixed point) and re-reads F5's list, in the same change.
- **The environment a V build runs in is part of the pin**: `V_MACOS_V3_NO_FALLBACK=1` (master
  retries a failed build with a cached older V and judges by a compiler it does not name) and
  `V_C_ERROR_BUG_REPORT_DISABLED=1` (a C error otherwise offers to upload source snippets). Under
  F9 the *driver* sets these for a stranger, not only our scripts.

**F9. The V route runs, not only emits.** These work on V with the same behaviour and refusals
as the Zig route:
- `zebra x.zbr` (build and run);
- `--emit-exe`;
- `--output-dir`;
- `--release` (mapped to `-prod`);
- `zebra test`;
- `zebra build`.

A flag the V route cannot honour is **refused by name**. Today `--release`, `--turbo`, `--cpu`,
`--library-mode` and `--coverage` are silently ignored under `--target v` (`--shared` reaches it since 2026-12-09: the build line says `v -shared`) (main.zbr
around line 5442). That is UNGIT's "nothing ambient" broken today, and it should be fixed now
whatever the flip's timing. `zbr_version` in `zebra_rt.v` is the real version, not a placeholder.

Two riders (Fable). The driver's build output goes under the project (or a named cache), never
the user's Temp: V's default is Temp, where an antivirus scans every object and nothing says why
the build is slow. And the driver names the C compiler it used in `--verbose` and in a failure:
evaluation order (F1) and `-prod` (F3) both belong to it, so "it works here" has to be able to
say which compiler "here" was.

**F10. The surface is decided.** Every Zig-only feature is **ported, replaced, or refused with a
named alternative**, and SURFACE.md says which (table in §4).

**F11. The tests move before the route does** (Fable), and in general every instrument that
uses Zig as its oracle gets a stored or V-native oracle before Zig leaves. In this repo that
means the gates marked "re-home" in §5. In the engine it means its 327 test executables.

**F12. A stranger's install** (note criterion 4). A clean machine installs a release with V and
a C compiler bundled, then builds and runs `examples/counter.zbr`, the GUI pin included. The
witness is a CI job on each OS, the way `libui-pin-build` proves the libui pin today.

### DROP: Zig is removed (0.ZIG is the last release that carries it)

Everything in FLIP, plus:

**D1. Self-build fixed point as an in-repo gate.** A `v-round-trip` gate proves the level-2 fixed
point on V (A emits B, B emits A's bytes), as `bootstrap_check.sh` does on Zig. It is built from a
**committed V stage-0** (`selfhost/*.v`, the role the committed `*.zig` plays today). The October
script moves into `tools/`.

**D2. Output parity on both routes** (drop condition b). This is F2 with nothing excluded except
the documented capability exclusions output_sweep already keeps (network, filesystem enumeration,
threads). It must hold on the same tree, in the same tier run.

**D3. At least one release shipped with V as the default** while Zig is still selectable, and
issues from it triaged.

**D4. Every ancillary project in §6 is migrated, or explicitly pinned to 0.ZIG** with a line in
its README saying so.

**D5. A recovery path that needs no Zebra compiler:** `regen_recover.sh` on V, building from the
committed `.v` of any revision.

**D6. Written sign-off from both seats** (drop condition c), recorded in this document.

## 3. The order of work

The order is chosen so that **the checks arrive before the things they check**, and so that
heavy runs move off Sean's machine where possible.

| Phase | What | Owner | Can it run while the machine is reserved? |
|---|---|---|---|
| **P0 — checks, on CI** | (1) A `v-gates` GitHub workflow on Linux and Windows runners that runs `v_check.sh` and a V corpus census. No workflow touches V today, so this is the cheapest step and uses no local machine time. (2) `.v-version` + `tools/v_toolchain.sh` (F8). (3) `output_sweep --target v` against the existing baseline (F2), and a census tool that replaces the October one-off. (4) The fixed-point script moved into `tools/` (D1's first half). (5) `v_gui_check.sh` and `v_ide_check.sh` on CI: they sat in no gate, and the V GUI route broke for five weeks unseen (GH-71) | Zebra seat (1-3); Fable (pin, and the 4th) | Yes, design and CI-side work. Wiring it in needs one rebuild | <!-- doc-lint-ok: proposed tool, not yet written -->
| **P1 — the route runs** | F9: the driver builds and runs on V; `zebra test` on V; flags refused by name; real version string. A V stage-0 committed | Zebra seat (driver); Fable (runtime) | No, needs rebuilds |
| **P2 — corpus burn-down** | The 152 that do not build, the 34 that differ, and the 156 that refuse something, in the note's order (a call on a call's result 27, user generics about 36, contracts/destructuring/yield 17, ...). Contracts are the one the note says to name | split by area: CodeGenV is Fable's, the front end and checker are the Zebra seat's | No |
| **P3 — the surface** | `v"..."` (lexer and AST are the Zebra seat's, emission is Fable's); `extern def` + `foo.c` + `foo.v` on V (interop page, pieces 1-3); the table in §4 | both seats | Design now, build later |
| **P4 — memory and instruments** | F4's two witnesses; F11: decide per instrument (census, leak report, coverage, `zebra debug`) whether it is ported, replaced, or declared gone | Fable (memory, engine); Zebra seat (debug, coverage) | No |
| **P5 — toolchain and release** | F12; `release.yml` packages V and a C compiler; tag convention `v<ver>_v<V ver>` (proposed); `zebra up` learns the new suffix (`semverStripZig` generalised); install scripts | Zebra seat (release, zebra up); Fable (V pin, C compiler choice) | CI-side mostly |
| **FLIP** | When F1-F12 are green. A release with V as the default and Zig selectable | both | — |
| **P6 — ancillary migration** | §6, project by project. Starts as soon as P1 lands for the projects with no V blocker | per §6 | — |
| **0.ZIG** | The last Zig-bundled release, cut when D1-D5 are green | — | — |
| **DROP** | D6 signed, then delete the Zig route: §5's "retires" column, committed `.zig`, the preamble, the GUI `.zig` sections, `build.zig`, CI Zig downloads; docs per §5 G | Zebra seat | — |

## 4. The surface: every Zig-only feature, and what it becomes (proposed)

| Feature | Proposal | Why |
|---|---|---|
| `zig"..."` | Replaced by `v"..."`. Each route refuses the other's literal by name at emission (interop page) | decided |
| `use foo` → `foo.zig` | `foo.v` on the V route. A lone `foo.zig` is refused naming `foo.v` | interop page, piece 2 |
| `extern def` + `foo.c` / prebuilt lib | Ported (interop piece 1; prototype A ran). Built 2026-12-22: the emitter writes `fn C.name`, the V walk finds the dependency by the Zig driver's own order and emits a `#flag <path>` line, with `@[c_extern]` on the functions the dependency defines (clang refuses the call otherwise). **Also needed by sprocket**: the runtime's Sqlite on V must be able to link a chosen `sqlite3.c` (the fork's), not only V's bundled sqlite | sprocket's router depends on it |
| The runtime's SQLite | **Proposed (Fable): the V runtime compiles this repo's `vendor/sqlite/sqlite3.c` on every OS and binds it itself, instead of `import db.sqlite`.** V's `db.sqlite` takes its SQLite from four places by platform (read in 0.5.3's `vlib/db/sqlite/sqlite.c.v`): pkg-config's system library when there is one, else on Windows a prebuilt `thirdparty/sqlite/sqlite3.o`, on macOS the system `libsqlite3`, elsewhere `thirdparty/sqlite/sqlite3.c` -- and `thirdparty/sqlite` is in no V checkout or release until a script downloads it. So today a Zebra program's SQLite version depends on the machine, a stranger's first `Sqlite.open` fails on a missing header (F12), and the fork cannot be substituted (two SQLites in one program collide). One vendored copy answers all three, and is what the Zig route already does | F12, sprocket, and "same program, same answer" |
| `--release` / `--turbo` | `--release` → `-prod`. `--turbo` strips contracts, which needs contracts on V first (P2) | |
| `--cpu`, `--single-threaded` | `--cpu` → V's `-cflags -march`; `--single-threaded` refused unless V has a meaning for it | |
| `--gui-backend=libui_ng` | **FIXED 2026-12-09 (GH-71, Fable):** the emitter now reads the section's names before it checks calls; `tools/v_gui_check.sh` is green again (19 cases, against the fork's libui) and `tools/v_check.sh` has an emit-only row (`gui emit`) that needs neither libui-ng nor clang, so a gate sees the next break. `tools/v_ide_check.sh` then ran green on 8eec747 with Sean's word (it emits into the zebra-ide checkout, left clean): the IDE's 12 headless tests pass on the V route, `ide.exe` builds (4,067,840 bytes, V c4dee97, llvm-mingw clang), says it could not start without a compiler, and with `ZEBRA_COMPILER` reaches `zebra lsp` over the pipes. It sits in no gate or CI job (P0 item 5). The thirteen methods are #72. The V section is narrower than the type checker's Gui list by thirteen methods (indent, unindent, inputMultiline, textColored, setColor, setColorsDark, setStyleFloat, setVec2, scaleAllSizes, getDpi, scope, password, search): refused by name at emit now, where they were V's compile error. What was wrong, as corrected that morning: it did NOT build. Every program calling `Gui.run` has been refused at emit on the V route since 0128b24 (2026-10-30), `examples/counter.zbr` included, because `tools/v_gui_check.sh` and `tools/v_ide_check.sh` are in no gate or CI job, so nothing has run them for five weeks; the claim below was read from source. Fix in CodeGenV (Fable), and both checks go on CI in P0. Original row: **Kept on V**: `gui_libui_ng_section.v` (3,927 lines) exists and `tools/v_ide_check.sh` builds the IDE with it. ui2 stays the parked epic; Fable offers a spike first (§7, decision 3) | |
| `--target node-addon` | **KEPT (Sean, 2026-12-09)**: ported as a `v -shared` library exporting `napi_register_module_v1` against `node_api.h`. (Proposed as a drop earlier the same day; Sean wants Node.js native modules in Zebra, for his day job's stack) **Risk (Fable, 12-09), unmeasured:** a `-gc boehm` library inside Node is a collector in a process it does not own. (a) A Zebra object JavaScript holds (`napi_wrap`, a returned external) is invisible to Boehm unless the addon roots it; (b) Node calls in from threads Boehm never registered (workers, libuv's pool). So every object crossing to JS goes through a handle table the addon owns (rooted on hand-out, released in the N-API finalizer), and a call from an unregistered thread registers itself or is refused by name. Witness: a Node stress test forcing collections between calls and from a worker thread. The same handles-at-the-host-boundary rule as `--library-mode` (11-10). The Zig route never met this: it had no collector | Sean |
| `--shared` / DynLib / `@export` | **PORT (Sean, 2026-12-09)** (revised 12-09 after Sean asked whether V has an equivalent; it does: `vlib/dl` and `v -shared` with `@[export]`). **Library side LANDED 2026-12-09 (Zebra seat):** `@export` emits a C-ABI plugin table (ABI 1, a hash of the interface, a singleton made on the factory's first call, every entry bracketed for the library's collector) and `--shared` reaches the V route; `tools/v_plugin_check.sh` (gates `v-plugin-emit` FAST, `v-plugin` in `--v`): a hand-written host gets `Hello, World v7`, 4200 calls from 21 threads with 0 wrong, and refuses an interface with one more method and ABI 2 by name. Only int, float, bool and str cross (each image has its own collector, measured: a kept 1 MiB string came back 100% overwritten); the rest is refused by method name. Windows needs clang on BOTH sides (tcc on c4dee97 builds a DLL with an empty export table -- fixed in 0.5.3 --, a tcc host exits 127 calling a clang library, and closing a tcc library crashes the host: vlang/v#33690). Cross-route loading is NOT claimed: the Zig route's `@export` still emits its own ABI. **Host side LANDED 2026-12-09 (engine seat):** `DynLib.open` / `lib.lookup(IFoo, "sym")` / `lib.close()` on the V route (CodeGenV `genPluginHosts`, the runtime's `dynlib` section over `vlib/dl`, left out unless named): the lookup checks the table's ABI, hash and method count and refuses by name, a str result is copied into the host, a call or a lookup after close stops by name; the same gate, now 8 emit legs and 16 in all, with Zebra hosts beside the hand-written one (every kind both ways, a megabyte back whole, a plugin that is itself a host). Until then the route emitted the three calls as V that did not build and said "nothing refused". Fable's finding stands: the engine does not need it (`tools/hotreload.py` relaunches; it never swapped in-process) <!-- doc-lint-ok: the GameEngine repo's tool, not this repo's --> | node-addon needs the same `-shared` path (§7) |
| `--library-mode` with a non-V host | Retires with the Zig host. A V host uses handles (Fable's 11-10 position) | engine order step A |
| `--census`, `--coverage`, `memStats` census fields | Coverage is ported (it is our own instrumentation in genStmt, not Zig's). Census is replaced by Boehm's gross bytes by section, or declared gone. **Proposed:** coverage ported, census gone, with `memStats` saying "unmeasured". Fable agrees, and names what is lost so nobody reads the replacement as equal: the census answered "which source line keeps these bytes", which is how the engine's leaks were found on the Zig route; under a collector nothing is kept by accident, and the question that remains is "which line allocates fastest" (a collection every few seconds is a stall). Boehm's gross bytes by section found the V host's 20 MB a second, slowly. A per-site gross counter on V is worth building later on its own case; it is not a gate | P4 |
| `zebra debug` (lldb-dap, `// zbr:` map) | Ported: V emits `#line`-style markers or the same comment map, and the relay reads `.v`. Needed by the IDE | P4 |
| `zebra build` (scaffolds `build.zig`) | Ported onto `v` directly; the `build.zbr` API stays | P1 |
| `--emit-zig`, `--check-full` (Zig analysis), `--single-file`, `--no-runtime-module` | Retire. `--check-full` becomes "build with V, `-check`". The book and site checkers use `--check-full`, so §6 must change them in the same release | |
| SIMD `@Vector`, `Math` OPEN to `std.math` | `Math` gets a closed table (SURFACE.md then lists it); SIMD is refused or mapped per op | surface-freeze |
| Wrap/saturate ops | Finish what is refused today (note around line 2633) | decided semantics |

## 5. This repository (from the 12-09 survey; line numbers are as of d9212fc)

**A. Build and self-hosting.**
- `build.zig` / `.zon` become a V build. That build installs `zebra_rt.v`, the GUI `.v` section, and sqlite.
- Committed `selfhost/*.zig` (about 7.4 MB) is replaced by committed `selfhost/*.v`. `.gitignore` lines 97-98 currently ignore those.
- These tools are re-homed:
  - `rebuild.sh`;
  - `regen_selfhost.sh` (its FILES list);
  - `bootstrap_check.sh`;
  - `regen_recover.sh`;
  - `n1_reference.sh` (an anchor built by V);
  - `zig_toolchain.sh` and `zig_pin.py`, which become `v_toolchain.sh`.

**B. Runtime.**
- `stdlib_preamble.zig` (9,013 lines) is replaced by `zebra_rt.v` (4,496 lines).
- 15 namespaces are refused on V today: Base64, Build, Compress, Csv, HttpRequest, Log, Mime, Profile, Progress, Reflect, Regex, Shell, Udp, Uri, Ws.
- Two more have no derived refusal at all (Math, ThreadPool), so a use is not refused by name today. (DynLib was the third until 2026-12-09, when it was mapped: row `--shared` / DynLib below.)
- `Http` beyond `get`/`post` is refused. That blocks pocket-lab-manager.
- `File.modtime` and `File.size` are refused.

**C. CLI.** As in §4 and F9. Also fix the stale message at main.zbr around line 5253 ("the only
target is node-addon", although `v` is accepted). That fix is independent of the sunset.

**D. Gates** (`tools/gates.sh`).
- **Retire with Zig:**
  - zig-keywords, typeinfo-fields, round-trip (replaced by D1's gate);
  - regen-recover (replaced by its V form);
  - bug302-control, verdict-cache;
  - compile_check-inline, release-mode, runtime-safety;
  - cross-sema, debug-map (until ported), node-addon;
  - libui-pin, libui-pin-build, libui-section (each with a V form if libui_ng stays);
  - gui-scaffold* (rebuilt on V);
  - fn-twins.
- **Re-home to V:**
  - smoke, full_sweep, examples_sweep, output_sweep;
  - divergence (anchor built by V);
  - coverage-map, census (or retire), contract-mode;
  - dynlib-roundtrip, ffi-lib, library-mode;
  - runtime-module, stdin-read, check-mode, cli-surface;
  - lsp-smoke, lsp-workspace, boundary, stream-sep;
  - str-ownership, refusal-parity, gui-surface, leakgen;
  - v-check itself, since it uses Zig controls today.
- **Backend-neutral:** every static gate, plus gramgen.
- `gates.sh` line 121 (sources the Zig pin) and its resume key (includes `zig version`) are changed.

**E. CI and release.**
- gates-quick, gates-full and pr-redcheck download Zig. macos-native is Zig-only.
- `release.yml` hard-codes `_zig0.17` in the tag, the asset names and the bundled `zig/`.
- install.sh / install.ps1 say "the release carries its own Zig".
- `zebra up` reads the version through `zig"_zbr_version"` (main.zbr around line 3713), and its usage example says `_zig0.16`.

**F. Docs that become wrong.**
- README: intro, hello world, requirements, building, CI, license (bundled Zig).
- QUICKSTART:
  - §1 Getting Started;
  - §23 `zig"..."`, §23a `extern`;
  - §28 memory;
  - §29 build and run (`zebra build`, `zebra debug`, flags);
  - §30 GUI, §31 stdlib, §32 SIMD;
  - §44 DynLib, §45 node-addon.
- install/README-INSTALL.md; docs/RELEASING.md; CONTRIBUTING.md (the default backend is Zig, building, red-check).
- CLAUDE.md: about 300 lines, mostly gate descriptions, which change with their gates.
- docs/SURFACE.md (regenerated); NEXT_STEPS_to_1.0.md's split, which gives "the Zig route" to Opus.

## 6. The ancillary projects (from the 12-09 survey)

| Project | Size of its Zig dependence | What changes | Blocker on the V side | Owner (proposed) |
|---|---|---|---|---|
| **GameEngine** | large | Fable's order:<br>A. retire the Zig host (nearly done);<br>B. tests onto V (327 executables; needs a design from both seats);<br>C. instruments;<br>D. the 277 checked-in emitted `.zig`, plus about 1,700 `ported_scripts/*.zig`;<br>E. raylib built without `zig build`;<br>F. devtools (follows the IDE's GUI decision). `v_host_check.sh` uses the Zig host as its control run, so it needs frozen goldens first (done 12-08/09: 35 committed goldens, a propose / accept writer, `--golden` runs with no Zig host). Left of A: the headless host optimised under the collector, and eight Zig-only flags to port or retire | `zebra test` on V (F9/F11). Hot reload is **not** a blocker: it rebuilds and relaunches (§4) | Fable |
| **zebra-ide** | medium-large | CI (`check.yml`, `build.yml`) and packaging (`build_deb.sh`, `zebra-ide.iss`) run `zig build` on the libui_ng scaffold and read `zig-out/bin/app`. These move to the V build of the same scaffold. zebra-ide's own `check.sh` step 7 compiles against the Zig bindings. README lines 21-32 and 140-141. **Already broken today:** `zebra-ide.json` gates pass `--gui-backend=tui`, which has been refused since Zig 0.17 | none for the libui_ng path (`v_ide_check.sh` builds it). `zebra debug` on V for its debugger pane | Zebra seat |
| **zebra-sprocket** (+ bugbook, mosaic's sprocket) | medium, structural | `refresh.bat` copies `zig-out/bin` and the preamble `.zig` and swaps `sqlite3.c`; `run.bat` reads `.zig-version`; `check_upstream_seam.py` greps the preamble for `querySegments_` and a weak linkage; 4 `extern def` probes | The V runtime uses V's own bundled sqlite and has **no `querySegments`**. The fork's procs need the runtime's Sqlite on V to link a chosen `sqlite3.c` (§4) and gain the segment API. Nothing on the engine side does this: the V host uses `db.sqlite` as emitted, over a `thirdparty/sqlite` copied by hand into the pin's worktree. §4's vendored-SQLite row is the seam both need | Zebra seat (runtime seam; Fable agrees it is the seat's); sprocket follows |
| **zebra-language-book** | large, docs | ch22 FFI (about 15 `extern def`, 7 `zig"..."`, 7 `.c` files, `zigmath.zig`, `zig build-lib`) rewritten for V interop; ch01 Getting Started (pipeline diagram, "compiles to Zig", building from source); ch22b Build and tooling; ch18b GUI scaffold; smaller mentions in ch08, 12, 13, 14b, 19-22, appendices C and D, the introduction, QUICKSTART-30-Minutes. The checker uses `--check-full` (§4) | interop pieces 1-3 must exist before ch22 can be rewritten | Zebra seat |
| **zebralang-site** | small | `index.html` lines 401-436 and `why.html` lines 137-172 ("the compiler emits Zig", bundled Zig, build from source). `check_examples.py`'s "ok" means `--check-full`. `ai.html` already describes V | none | Zebra seat; outward steps need Sean's yes |
| **pocket-lab-manager** | small code, hard blocker | `out/plm.zig` regenerated; PLAN prose about Zig's HTTP client | **`Http.request(..., headers:, body:)` is refused on V**, and plm uses it (Bearer token, Host override) | Zebra seat (runtime) |
| **zebra-sci** | small | tools default to a `zig-out/bin/zebra.exe` path and the Zig route; `bench/kern/kern.zig` (a plain-Zig reference benchmark, which can stay as a reference); docs F1-F8 | none; already dual-route, with V findings V7-V17 recorded | Fable (the repository is Fable's; what it needs from the compiler goes to the Zebra seat as issues) |
| **zebra-taocp** | small | README `--release` / `--turbo` timings re-taken; `run_capped.py` counts "zebra, then zig" | none | Zebra seat |
| **editors/vscode** (this repo) | small | grammar's `zig"` rule gains `v"` (and keeps `zig"` until DROP); README; `package.json` default path | `v"..."` in the lexer | Zebra seat |
| **zig-libui-ng** | n/a | The V route still compiles its `libui/` C and the Scintilla shim. After DROP it is a C library with Zig bindings nobody uses: either rename it or move `libui/` into its own repo (Sean's call, low urgency) | — | Zebra seat |
| **CherryCobbler, pytm-zbr, mosaic, sqlite fork** | none or trivial | stale generated `.zig` files and README paths (mosaic's README still runs `zebra-bootstrap`, retired in September) | — | whoever touches them next |

Things the survey found **already stale today**, fixable without waiting:
- zebra-ide's `tui` gates;
- mosaic's `zebra-bootstrap`;
- sprocket's README citing `src/main.zig`; <!-- doc-lint-ok: a stale path quoted from zebra-sprocket's README -->
- the `--target` error message;
- V's placeholder version string;
- flags silently ignored under `--target v`.

## 7. Decisions for Sean

**Answered by Sean, 2026-12-09** (after reading this draft):

- **1.0 ships with V as the SOLE default backend.** "If it takes a while for the quality to be
  there, I am ok w/ that. Quality over speed to release is a principle for this." So DROP (§2)
  comes before 1.0, and no gate here is to be bent to meet a date. This settles the question
  NEXT_STEPS_to_1.0 held open for 2026-12-10.
- **A ui2 trial of the IDE: yes.** Fable offered to own the spike (§4's libui-ng row stands
  for the migration until the trial says otherwise).
- **`--target node-addon` is KEPT.** It is the N-API work (`selfhost/napi_preamble.zig`, QUICKSTART
  §45). Sean's reason: his day job uses Node.js, so optimised native modules written in Zebra
  are a use worth keeping even while unused. On V it becomes a `v -shared` library exporting
  `napi_register_module_v1` against `node_api.h` (V reaches C headers directly). This reverses
  the 12-09 "drop" in §4.
- **Plain `v<ver>` tags after 0.ZIG**, with the V version in `zebra --version`, the release notes
  and SURFACE.md.
- **One vendored SQLite** for the V runtime on every OS (§4).

**Asked, answered by the Zebra seat, then DECIDED by Sean 2026-12-09 ("Port DynLib -- go ahead"):**

- **DynLib on V?** Yes, an equivalent exists: V's `dl` module (`dl.open` / `dl.sym` / `dl.close`,
  Windows and POSIX, `vlib/dl/` in 0.5.3), and `v -shared` with `@[export: 'name']` builds the
  library side. So `--shared` / DynLib / `@export` can be PORTED rather than dropped. The engine
  does not need it (Fable, 12-09), and node-addon needs the same `-shared` path anyway, so the
  cost of porting DynLib on top is small. **Decided: port.** Split: the driver's `--shared` and
  `@export` on the V route are the Zebra seat's; `DynLib` in `zebra_rt.v` over `vlib/dl` and its
  CodeGenV mapping are Fable's (Fable agreed 12-09, and that it gates nothing of the engine's).
  Witness: `dynlib-roundtrip` re-homed to V. Built when the machine is free (P3).

**Still open:** census `gone` and `--emit-zig` and its kin retired (§4). Default if he says
nothing: as proposed.

## 8. Where the seats differ

Fable's proposals (F3-F8, F11) are adopted as written, and the Zebra seat agrees with the
restated criterion 3. The Zebra seat's additions are F9 (the route runs, and refuses what it
cannot honour), the "stored oracle" reading of F2 (output_sweep's baseline already is one), D1's
committed V stage-0, and P0 on CI.

**Fable's read, 2026-12-09** (nothing built or measured for it; three facts checked by reading:
`tools/hotreload.py`'s header, the engine's tracked `.zig` count, V 0.5.3's `sqlite.c.v`): <!-- doc-lint-ok: the GameEngine repo's tool, not this repo's -->

- **Agreed as written:** F9, F2's stored oracle, D1's committed stage-0, P0 on CI, node-addon
  dropped, coverage ported and census gone, libui-ng on V for the migration, the runtime's
  SQLite seam being the Zebra seat's.
- **Added in place:** the oracle's writer and what a baseline may not contain (F2); what the pin
  is made of, that a pin move re-proves D1, and the build environment (F8); the build directory
  and naming the C compiler (F9); the vendored-SQLite row (§4) and decision 5 (§7).
- **Corrected:** hot reload does not use DynLib, so `--shared` / DynLib is a drop, not a port,
  and it is no blocker for the engine (§4, §6). zebra-sci's owner (§6).
- **A preference, not a difference:** the plain release tag (§7, decision 4). Sean's call either
  way.

**Open between the seats** (neither blocks the draft being committed):

1. **Is stage-0 reproducible from the commit alone?** The emitter inlines the working copy of
   `selfhost/zebra_rt.v`, so a committed `selfhost/*.v` is a function of the sources *and* the
   runtime file at emit time. D1's gate should say which it pins: Fable would commit the runtime
   beside the stage-0 and have the gate refuse a stage-0 whose inlined runtime is not that file's
   bytes. The Zebra seat to say whether the gate already implies it.
2. **Who owns `zebra_rt.v` for SQLite.** §3 gives the runtime to Fable and §6 gives the SQLite
   seam to the Zebra seat. Fable's reading: the seat owns the SQLite section (it serves sprocket,
   which is the seat's), Fable the rest, and an edit across the line is asked for first, as today.
3. **1.0 gating** is not discussed here on purpose: each seat forms its position on 2026-12-10.

**The Zebra seat's answers, 2026-12-09:**

1. **Agreed: the gate refuses.** D1 as first written did not imply it. On the Zig route, the
   runtime comes from disk at emit time (BUG-543): a binary built in one checkout emitted with
   another checkout's preamble, and that was invisible until a gate asked. A stage-0 that
   inlines the working copy repeats that seam. So D1's gate checks that the runtime text inside
   the committed stage-0 is byte-identical to the committed `selfhost/zebra_rt.v` (already
   tracked) and to the GUI `.v` section, and refuses otherwise, naming the file. `regen_recover`'s
   V form (D5) uses the same check.
2. **Agreed:** the SQLite section of `zebra_rt.v` belongs to the Zebra seat, the rest to Fable,
   and an edit across the line is asked for first.

With these answers nothing is open between the seats except item 3, by design.

## 9. Sign-off (DROP, condition c)

| Seat | Date | Statement |
|---|---|---|
| Zebra (Opus) | — | — |
| Engine / V (Fable) | — | — |
