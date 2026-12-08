"""bug_fixture_check.py — A1: every FIXED bug must be pinned by a test that RUNS.

SQLite's discipline is "a regression test for every reported bug." That works as a habit
right up until the day someone is in a hurry, and then it fails silently: the bug is
fixed, the fix is committed, nothing pins it, and a year later it comes back and looks
brand new. This makes the habit mechanical.

WHAT "PINNED" MEANS HERE — deliberately stricter than "a file exists"
--------------------------------------------------------------------
A fixture that is not registered in `tools/selfhost_smoke.sh` is never executed by any
gate, so it pins nothing. It is a file that looks like coverage. This tool therefore
reports three states, not two:

    PINNED           fixture exists AND is registered in smoke      <- actually protects
    FIXTURE-NOT-RUN  fixture exists, nothing runs it                <- looks like coverage
    UNPINNED         no fixture at all

A bug is matched to a fixture by filename (`test/bug224_*.zbr`) or by any test file
MENTIONING it (`BUG-224` in a comment), because some fixtures legitimately cover a bug
under a different name.

DEBT IS BASELINED, NOT IGNORED
------------------------------
There are ~139 fixed bugs and this project is old enough that many predate the fixture
convention; some (tooling bugs, doc bugs, build-script bugs) cannot have a .zbr fixture at
all. Failing on all of them would make the gate useless on day one and it would be
switched off. So the current debt is recorded in a baseline and the gate fails only on
NEW debt — the same shape as full_sweep_baseline. The debt COUNT is printed every run so
it stays visible instead of becoming invisible.

    python tools/bug_fixture_check.py                    # report
    python tools/bug_fixture_check.py --gate             # fail on NEW unpinned fixed bugs
    python tools/bug_fixture_check.py --update-baseline  # merge current debt into the baseline

--update-baseline keeps every existing line for a still-unpinned bug BYTE FOR BYTE (the
reason column is often hand-written: why no .zbr can pin it, which gate does), appends
newly unpinned bugs with their ledger title, and drops -- printing each in full -- the
lines for bugs that became pinned. gate_selfcheck.sh plants all three cases.
"""
import pathlib
import re
import sys

REPO = pathlib.Path(__file__).resolve().parent.parent
BASELINE = REPO / "tools" / "bug_fixture_baseline.txt"
SMOKE = REPO / "tools" / "selfhost_smoke.sh"
# Written only when no baseline exists; an existing file keeps its own header.
BASELINE_HEADER = (
    "# Maintained by tools/bug_fixture_check.py --update-baseline, which MERGES: existing\n"
    "# lines are kept verbatim (their reason may be hand-written -- edit it freely), newly\n"
    "# unpinned bugs are appended with their ledger title, newly pinned ones are dropped.\n"
    "# Fixed bugs that are NOT pinned by a test that actually runs. This is DEBT,\n"
    "# recorded so the gate can fail on NEW debt without failing on the backlog.\n"
    "# Shrinking this list is good; it should never grow.\n")


def key_sort(k):
    pre, _, n = k.partition("-")
    return (pre, int(n))


def changelog_claims() -> dict:
    """GH-N -> the CHANGELOG entry that cites it.

    Since 2026-12-08 bugs are GitHub issues and the frozen ledgers stop growing, so a fix
    is recorded by closing the issue and adding a CHANGELOG entry that cites `GH-N`. A
    closed issue is not visible offline, and a gate that read only the ledgers would see
    no newly fixed bug again -- and print green forever. The CHANGELOG is the in-repo
    record of the claim, so it is the oracle: every entry citing GH-N claims N resolved,
    and needs a test that runs (or a `# pins: GH-N` gate), exactly as a ledger entry did.
    """
    p = REPO / "CHANGELOG.md"
    out = {}
    if not p.exists():
        return out
    entry = []
    def flush():
        text = " ".join(entry)
        for n in re.findall(r"\bGH-0*(\d+)\b", text):
            out.setdefault(f"GH-{int(n)}", re.sub(r"\s+", " ", text)[:70])
    for line in p.read_text(encoding="utf-8").splitlines():
        if re.match(r"^\s*[-*] ", line) or line.startswith("#") or not line.strip():
            flush()
            entry = [line.strip()] if re.match(r"^\s*[-*] ", line) else []
        else:
            entry.append(line.strip())
    flush()
    return out


def fixed_bugs() -> dict:
    """key ("BUG-N" / "GH-N") -> short title, for every bug recorded as FIXED."""
    out = {}
    # BUGS.md carries both open and fixed; the status marker decides.
    p = REPO / "BUGS.md"
    if p.exists():
        for line in p.read_text(encoding="utf-8").splitlines():
            m = re.match(r"^#+\s*BUG-(\d+)\s*:?\s*(.*)$", line)
            if m and ("FIXED" in line or "✅" in line):
                out[f"BUG-{int(m.group(1))}"] = m.group(2)[:70]
    # BUGS_FIXED.md is the archive — everything in it is fixed by definition.
    p = REPO / "BUGS_FIXED.md"
    if p.exists():
        for line in p.read_text(encoding="utf-8").splitlines():
            m = re.match(r"^#+\s*BUG-(\d+)\s*:?\s*(.*)$", line)
            if m:
                out.setdefault(f"BUG-{int(m.group(1))}", m.group(2)[:70])
    out.update(changelog_claims())
    return out


def tracked(subdir, ext="zbr"):
    """Files git TRACKS directly in `subdir` -- not whatever is on disk.

    This gate decides whether a reported bug has a regression fixture by looking for
    test/bug<N>_*.zbr. With a filesystem glob, an UNTRACKED file could satisfy that and
    turn the gate GREEN by appearing to supply a fixture that exists for nobody else.
    That is the worst shape in the family: the other globbing sites could only add noise,
    this one could hide debt. See tools/corpus_ls.sh.
    """
    import subprocess
    out = subprocess.run(["git", "-C", str(REPO), "ls-files", "--", subdir],
                         capture_output=True, check=True).stdout.decode("utf-8", "replace")
    pre = subdir.rstrip("/") + "/"
    names = [ln for ln in out.split("\n")
             if ln.startswith(pre) and "/" not in ln[len(pre):] and ln.endswith("." + ext)]
    return sorted((REPO / n) for n in names if (REPO / n).is_file())


def main() -> int:
    # Windows defaults stdout to cp1252 when it is REDIRECTED, so printing a check mark —
    # or echoing a bug title containing the ✅ status emoji — raises UnicodeEncodeError and
    # the tool exits 1. That is indistinguishable from "the gate failed", which made the
    # first falsification run of this very tool ambiguous. Force UTF-8 with replacement so
    # a verdict is always a verdict.
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding="utf-8", errors="replace")
        except (AttributeError, ValueError):
            pass

    bugs = fixed_bugs()
    if not bugs:
        # A tool that finds nothing to check is reporting on itself, not on the repo.
        sys.stderr.write("no FIXED bugs parsed from BUGS.md / BUGS_FIXED.md — the parser "
                         "is broken or the files moved. Refusing to report all-clear.\n")
        return 2

    # test/boundary/*.zbr counts too. A1 (this gate) and A3 (the boundary suite) were
    # built a day apart and did not know about each other: a boundary probe pinning
    # BUG-NNN is a real, running fixture, but this glob was non-recursive so three
    # genuinely-guarded bugs were reported as "no fixture at all" the moment they were
    # marked FIXED. A gate that cries wolf gets switched off, and this one is supposed
    # to make fixes stick.
    # test/fail_fixtures/*.zbr too (2026-09-18): the smoke suite's must-reject fixtures
    # live there, three of them bug-named, and this gate reported BUG-433's as "no fixture
    # at all" the day it was filed FIXED. The registration regex below had the same
    # blindness must_reject_set.sh once had -- a flat-path pattern -- so it is widened in
    # step; a directory the gate enumerates but cannot see registered is worse than one it
    # ignores, because the file then reads as unexercised debt.
    tests = tracked("test") + tracked("test/boundary") + tracked("test/fail_fixtures")
    by_name, mentions = {}, {}
    for t in tests:
        m = re.match(r"^(bug|gh)0*(\d+)[_.]", t.name)
        if m:
            pre = "BUG" if m.group(1) == "bug" else "GH"
            by_name.setdefault(f"{pre}-{int(m.group(2))}", []).append(t.name)
    for t in tests:
        try:
            body = t.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        for pre, num in set((p, int(x)) for p, x in re.findall(r"\b(BUG|GH)-0*(\d+)", body)):
            mentions.setdefault(f"{pre}-{num}", []).append(t.name)

    # "Exercised" is broader than "named in selfhost_smoke.sh", and getting this wrong
    # makes the gate cry wolf — which is how a gate stops being read. Three legitimate
    # ways a fixture runs without being smoke-registered by name:
    #   1. another registered test `use`s it as a module (bug082_lib, bug221_*_leaf);
    #   2. a different tool drives it deliberately (bug099_unresolved_test is
    #      compile_check's known-bad witness, and is unregistered ON PURPOSE);
    #   3. it is referenced by any other gate script.
    smoke_text = SMOKE.read_text(encoding="utf-8") if SMOKE.exists() else ""
    registered = set(re.findall(r"test/(?:fail_fixtures/)?([A-Za-z0-9_]+)\.zbr", smoke_text))

    tool_text = ""
    for pat in ("*.sh", "*.py"):
        for f in (REPO / "tools").glob(pat):
            if f.name == pathlib.Path(__file__).name:
                continue  # this file names bugs it is REPORTING on, not driving
            try:
                tool_text += f.read_text(encoding="utf-8", errors="replace")
            except OSError:
                pass
    driven = set(re.findall(r"test/(?:fail_fixtures/)?([A-Za-z0-9_]+)\.zbr", tool_text))

    # Boundary probes are driven as a DIRECTORY, not by name: boundary_check.sh globs
    # test/boundary/*.zbr and runs every one. So the per-name regex above can never see
    # them, and matching on the directory is the honest encoding of how they run --
    # exactly the "a different tool drives it deliberately" case in the list above.
    # Guarded rather than assumed: only counted if that glob is really in the runner,
    # so deleting or narrowing it does not silently leave these looking exercised.
    boundary_runner = (REPO / "tools" / "boundary_check.sh")
    if boundary_runner.exists() and 'test/boundary' in boundary_runner.read_text(
            encoding="utf-8", errors="replace"):
        driven |= {t.stem for t in tracked("test/boundary")}

    # Transitive: a module imported by something already exercised is itself exercised.
    stems = {t.stem for t in tests}
    exercised = set(registered) | driven
    for _ in range(4):  # fixpoint; import chains here are shallow
        grew = set()
        for t in tests:
            if t.stem not in exercised:
                continue
            try:
                body = t.read_text(encoding="utf-8", errors="replace")
            except OSError:
                continue
            for used in re.findall(r"^\s*use\s+([A-Za-z0-9_]+)", body, re.M):
                if used in stems and used not in exercised:
                    grew.add(used)
        if not grew:
            break
        exercised |= grew
    registered = exercised

    # A fourth legitimate way a fix is pinned, added 2026-08-06: a SELF-CONTAINED gate
    # script -- one that BUILDS its own subject instead of running a corpus file. There
    # is no `test/*.zbr` for the regex above to find, because there is no test file at
    # all. tools/ffi_lib_check.sh is the case: it compiles a library at check time
    # precisely so a binary need not be committed to the corpus.
    #
    # THE DECLARATION IS EXPLICIT, AND THAT IS THE WHOLE POINT. Crediting any script that
    # merely NAMES a bug would be far too loose in the long run -- a number in a comment
    # is not a test, and a gate that accepts prose as evidence is how a gate goes quiet.
    # So a script must claim it deliberately, in the form
    #
    #     # pins: BUG-266 <why this script is the regression test>
    #
    # and the claim only counts if the script is REGISTERED IN gates.sh, i.e. it actually
    # runs. Same shape as `# hazard-ok:<code> <reason>` and `<!-- doc-lint-ok: reason -->`
    # elsewhere in this repo: deliberate, attributable, and impossible to trip over by
    # accident.
    #
    # Measured before adopting: 104 bugs are named somewhere in the 26 registered gate
    # scripts, and crediting mere mentions would have flipped exactly ONE baseline entry
    # -- so the loose version was not tempting for its yield, only for its convenience.
    gates_text = (REPO / "tools" / "gates.sh").read_text(encoding="utf-8", errors="replace") \
        if (REPO / "tools" / "gates.sh").exists() else ""
    gate_scripts = set(re.findall(r"tools/([A-Za-z0-9_]+\.(?:sh|py))", gates_text))
    script_pinned = {}
    for name in sorted(gate_scripts):
        f = REPO / "tools" / name
        if not f.exists():
            continue
        try:
            body = f.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        # int(), not the raw string: `bugs` is keyed by INT, so a str key here matches
        # nothing and the whole mechanism silently does nothing — which is exactly what
        # the first version did. It was caught only because the "does the real claim get
        # credited?" control was run alongside the "is a bogus claim refused?" one.
        # A one-sided control would have reported success: the bogus claim was correctly
        # refused, because EVERY claim was being refused.
        for pre, num in re.findall(r"^\s*#\s*pins:\s*(BUG|GH)-(\d+)\b", body, re.M):
            script_pinned.setdefault(f"{pre}-{int(num)}", []).append(name)

    pinned, not_run, unpinned = [], [], []
    for num in sorted(bugs, key=key_sort):
        files = by_name.get(num, []) + [f for f in mentions.get(num, [])
                                        if f not in by_name.get(num, [])]
        if num in script_pinned:
            pinned.append(num)
        elif not files:
            unpinned.append(num)
        elif any(f[:-4] in registered for f in files):
            pinned.append(num)
        else:
            not_run.append((num, files[0]))

    debt = set(unpinned) | {n for n, _ in not_run}

    print(f"fixed bugs: {len(bugs)}   pinned by a test that RUNS: {len(pinned)}")
    print(f"  fixture exists but nothing runs it: {len(not_run)}")
    print(f"  no fixture at all:                  {len(unpinned)}")

    if "--update-baseline" in sys.argv:
        # A MERGE, not a regeneration (2026-10-04). The reason column of an existing line
        # is often HAND-WRITTEN -- "a CLI property; PINNED BY GATE check-mode leg 1b (no
        # .zbr can express 'must not run')" -- and it is the only record of WHY that bug
        # has no fixture. The first version rewrote the whole file from the ledger titles,
        # so every run silently replaced those reasons with whatever BUGS.md's heading said
        # that day (seven lines on 2026-10-04, BUG-439 among them). Now: a line whose bug is
        # still debt is kept BYTE FOR BYTE, in place; a newly unpinned bug is appended with
        # its ledger title; a line whose bug became pinned is dropped and PRINTED IN FULL,
        # since dropping a reason is the one lossy step. Comments and blank lines stay put.
        old_lines = BASELINE.read_text(encoding="utf-8").split("\n") \
            if BASELINE.exists() else BASELINE_HEADER.rstrip("\n").split("\n")
        if old_lines and old_lines[-1] == "":
            old_lines.pop()  # the final newline, re-added on write
        kept, dropped, seen = [], [], set()
        for ln in old_lines:
            if not ln.strip() or ln.startswith("#"):
                kept.append(ln)
                continue
            num, tab, _ = ln.partition("\t")
            if not tab or not re.fullmatch(r"\d+|GH-\d+", num):
                # Neither keep nor drop silently: either guess loses or invents a reason.
                sys.stderr.write(f"baseline line is not `<number>\\t<reason>`: {ln!r}\n"
                                 "Refusing to rewrite tools/bug_fixture_baseline.txt; fix "
                                 "the line by hand.\n")
                return 2
            n = f"BUG-{int(num)}" if num.isdigit() else num
            if n in debt and n not in seen:
                kept.append(ln)
                seen.add(n)
            else:
                dropped.append(ln)
        added = [f"{n[4:] if n.startswith('BUG-') else n}\t{bugs[n]}"
                 for n in sorted(debt - seen, key=key_sort)]
        BASELINE.write_text("\n".join(kept + added) + "\n", encoding="utf-8", newline="\n")
        for ln in dropped:
            print(f"  dropped (pinned now, or not a fixed bug): {ln}")
        for ln in added:
            print(f"  added (newly unpinned):                   {ln}")
        print(f"baseline updated: {len(debt)} unpinned, {len(seen)} kept verbatim, "
              f"{len(added)} added, {len(dropped)} dropped -> {BASELINE.name}")
        return 0

    if "--gate" in sys.argv:
        if not BASELINE.exists():
            sys.stderr.write("no baseline — run: python tools/bug_fixture_check.py "
                             "--update-baseline\n")
            return 2
        known = set()
        for l in BASELINE.read_text(encoding="utf-8").splitlines():
            if l.strip() and not l.startswith("#"):
                k = l.split("\t")[0]
                known.add(f"BUG-{int(k)}" if k.isdigit() else k)
        new_debt = sorted(debt - known, key=key_sort)
        fixed_debt = sorted(known - debt, key=key_sort)
        if fixed_debt:
            print(f"· newly pinned since baseline ({len(fixed_debt)}): "
                  + ", ".join(fixed_debt[:12]))
            print("  (run --update-baseline to lock the improvement in)")
        if new_debt:
            sys.stderr.write(
                f"\nbug-fixture gate FAIL — {len(new_debt)} newly FIXED bug(s) with no test "
                f"that runs:\n")
            for n in new_debt:
                where = dict(not_run).get(n)
                why = f"fixture {where} exists but is not registered in smoke" if where \
                      else "no fixture at all"
                sys.stderr.write(f"  {n}: {bugs[n]}\n      -> {why}\n")
            sys.stderr.write("\nA fix without a fixture is a fix that can silently come "
                             "back. Add test/gh<N>_*.zbr and register it with smoke_run (or a\n"
                             "`# pins: GH-N` line in a gate script that runs).\n")
            return 1
        print(f"✓ bug-fixture gate PASS — no new unpinned fixed bugs "
              f"(known debt: {len(known)})")
        return 0

    if not_run:
        print("\nfixture exists but NOTHING RUNS IT (looks like coverage, isn't):")
        for n, f in not_run[:20]:
            print(f"  {n}: {f}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
