#!/usr/bin/env python3
"""loud_table_check.py -- QUICKSTART §1.5's "Loud" table must stay true.

The table lists Python habits that Zebra refuses, each with the error message the compiler
prints. It was found stale twice (BUG-917, 2026-12-07): messages the compiler no longer printed,
and one row the compiler did not refuse at all. Nothing checked it, because a table row is
prose. This makes it an instrument.

Each row has a probe in tools/fixtures/loud_table/, a program carrying the Python habit and a
header line `# loud-row: <the row's Python cell, backticks removed>`. A row may have more than
one probe (the optional row quotes two messages from two programs). For each row:

  - every probe must be REFUSED by `zebra -c` (non-zero exit, an `error:` line);
  - every message the row quotes (a code span starting `error:`) must appear in the output of
    one of its probes. `...` in a quoted message elides text: the pieces must appear in order.

It fails on a row with no probe, a probe naming no row, a row that quotes no message, a probe
the compiler accepts, and a quoted message nobody prints.

Controls, run first, or it REFUSES (exit 2): the table must yield at least 15 rows; the matcher
must accept an elided match and reject a missing piece; and a clean program must be ACCEPTED by
`zebra -c` -- without that, a compiler that refuses everything (or a broken invocation) would
satisfy every row.

CANNOT SEE: whether the Zebra column's suggested fix is right, or rows in the SILENT table
(those compile; boundary probes are the place for them).

Exit: 0 clean, 1 findings, 2 the checker cannot check.
"""
import pathlib
import re
import subprocess
import sys
import tempfile

import zig_pin  # noqa: E402
zig_pin.apply()   # the PINNED zig for anything the compiler runs (hazard_lint H14)

REPO = pathlib.Path(__file__).resolve().parent.parent
QUICKSTART = REPO / "QUICKSTART.md"
PROBES = REPO / "tools" / "fixtures" / "loud_table"
ZEBRA = REPO / "zig-out" / "bin" / "zebra.exe"
if not ZEBRA.exists() and ZEBRA.with_suffix("").exists():
    ZEBRA = ZEBRA.with_suffix("")

SPAN = re.compile(r"``\s?(.+?)\s?``|`([^`]+)`")


def norm(cell):
    return re.sub(r"\s+", " ", cell.replace("`", "")).strip()


def table_rows(text):
    """[(python_cell_key, [quoted messages], line_no)] from the Loud table."""
    lines = text.split("\n")
    start = next((i for i, l in enumerate(lines) if l.startswith("### Loud")), None)
    if start is None:
        return None
    rows = []
    for i in range(start + 1, len(lines)):
        l = lines[i]
        if l.startswith("#"):
            break
        if not l.startswith("|") or set(l.replace("|", "").strip()) <= set("-: "):
            continue
        cells = [c.strip() for c in l.strip().strip("|").split("|")]
        if len(cells) != 3 or cells[0] == "Python":
            if cells[0] != "Python":
                rows.append(("<unparseable>", [], i + 1))
            continue
        msgs = []
        for m in SPAN.finditer(cells[2]):
            body = (m.group(1) or m.group(2)).strip()
            if body.startswith("error:"):
                msgs.append(body[len("error:"):].strip())
        rows.append((norm(cells[0]), msgs, i + 1))
    return rows


def matches(msg, output):
    """True when the pieces of `msg` (split at `...`) appear in order in `output`."""
    pos = 0
    for piece in [p.strip() for p in msg.split("...") if p.strip()]:
        at = output.find(piece, pos)
        if at < 0:
            return False
        pos = at + len(piece)
    return True


def check(path):
    r = subprocess.run([str(ZEBRA), "-c", str(path)], capture_output=True, text=True,
                       encoding="utf-8", errors="replace", timeout=120)
    return r.returncode, r.stdout + r.stderr


def main():
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass
    if not ZEBRA.is_file():
        print(f"REFUSING: {ZEBRA} is not built; nothing could be checked")
        return 2
    rows = table_rows(QUICKSTART.read_text(encoding="utf-8"))
    if rows is None or len(rows) < 15:
        print(f"REFUSING: the Loud table yielded {0 if rows is None else len(rows)} rows "
              f"(expected 15+): the parser, not the table, is broken")
        return 2
    if not matches("a ... c", "a b c") or matches("a ... c", "a b") or matches("x", "y"):
        print("REFUSING: the message matcher does not discriminate")
        return 2
    with tempfile.TemporaryDirectory() as td:
        clean = pathlib.Path(td) / "clean.zbr"
        clean.write_text('def main()\n    print("ok")\n', encoding="utf-8", newline="\n")
        rc, out = check(clean)
        if rc != 0:
            print(f"REFUSING: control failed -- `zebra -c` refused a clean program (rc={rc}): "
                  f"{out.strip()[:200]}")
            return 2

    probes = {}
    findings = []
    for p in sorted(PROBES.glob("*.zbr")):
        first = p.read_text(encoding="utf-8").split("\n", 1)[0]
        m = re.match(r"#\s*loud-row:\s*(.+)$", first)
        if not m:
            findings.append(f"{p.name}: no `# loud-row:` header on line 1")
            continue
        probes.setdefault(norm(m.group(1)), []).append(p)

    keys = {k for k, _, _ in rows}
    for k, ps in probes.items():
        if k not in keys:
            findings.append(f"{', '.join(p.name for p in ps)}: names a row the table does not "
                            f"have: {k!r}")
    checked = 0
    for key, msgs, line in rows:
        where = f"QUICKSTART.md:{line}"
        if key == "<unparseable>":
            findings.append(f"{where}: the row does not have three cells")
            continue
        if not msgs:
            findings.append(f"{where}: row {key!r} quotes no `error: ...` message, so it "
                            f"cannot be checked -- quote what the compiler prints")
        ps = probes.get(key)
        if not ps:
            findings.append(f"{where}: row {key!r} has no probe in {PROBES.relative_to(REPO)}")
            continue
        outs = []
        for p in ps:
            rc, out = check(p)
            checked += 1
            if rc == 0 or "error:" not in out:
                findings.append(f"{where}: {p.name} is ACCEPTED by `zebra -c` -- the row says "
                                f"the compiler refuses it")
            outs.append(out)
        for msg in msgs:
            if not any(matches(msg, o) for o in outs):
                got = " | ".join(next((l for l in o.splitlines() if "error:" in l), "(no error line)")
                                 for o in outs)
                findings.append(f"{where}: row {key!r} quotes `error: {msg}`, which no probe "
                                f"prints. Printed: {got[:220]}")

    for f in findings:
        print("  " + f)
    # Verdict LAST (gates.sh shows the final line). CLEAN is a word, not a count, so the
    # gate's expected substring cannot be satisfied by "10 finding(s)".
    verdict = "CLEAN" if not findings else f"{len(findings)} finding(s)"
    print(f"[loud-table] {verdict}: {len(rows)} rows, {checked} probes run, "
          f"{sum(len(m) for _, m, _ in rows)} quoted messages")
    return 1 if findings else 0


if __name__ == "__main__":
    sys.exit(main())
