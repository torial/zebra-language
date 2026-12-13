#!/usr/bin/env python3
"""edgegen -- find the inputs that make a Zebra function fail, and write them down as tests.

In the spirit of Pex / IntelliTest (Microsoft Research): call each eligible function in a
.zbr file with edge-case arguments and report every input that panics, hangs, or breaks
the function's own `ensure`. A failing `require` of the function UNDER TEST is the input
being refused, not a bug, and is counted, never reported. A `require` failing in a
function it CALLS is a bug in the caller (it passed what its callee refuses) and is.

HOW
  One harness per target file, compiled once (`zebra --emit-exe`). It holds every case as
  an `if start <= k` block and writes `@edgegen k` to stderr before each call, so after a
  panic the last marker names the input. The same binary is re-run from k+1: a file with
  hundreds of cases costs one build. A run that outlives --timeout is a HANG; the rest of
  that function's cases are skipped, since each further hang would cost the same timeout.

ORACLES (no contracts needed; they sharpen it where present)
  runtime traps -- overflow, index, nil unwrap, assert, conversion traps, `unreachable`
  `ensure` / `invariant` failures; a callee's `require` broken by the target
  a timeout (hang); a non-zero exit with no panic text

ELIGIBLE: top-level `def name(p: T, ...): R` on one line, every T in int/float/bool/str,
  not `throws`, not generic. Everything else is listed as SKIPPED with its reason.
  A file that names File/Dir/sockets/processes/sys.exit/zig"..." anywhere is REFUSED
  (generated strings could reach the disk); --allow-effects overrides, and the harness
  always runs in a scratch directory, never in the repo.

CONTROL: every run first checks tools/fixtures/edgegen/planted.zbr, whose functions carry
  their expected verdicts, and REFUSES (exit 2) if any differs: a generator that finds
  nothing on a clean file has proven nothing unless it is seen finding the planted bugs.

USAGE
  python tools/edgegen.py FILE.zbr [--only FN] [--cap N] [--timeout S] [--tests OUT.zbr]
  python tools/edgegen.py --selftest
  --tests writes each finding as a `zebra test` case that fails until the bug is fixed.

CANNOT SEE: functions taking classes, lists, optionals or interfaces (not generated yet);
  methods; wrong-but-not-panicking results (no oracle for those without an ensure);
  behaviour that needs a specific value no edge list contains (no solver: this is boundary
  values plus a deterministic sample, not path exploration).
  A `use` the target resolves on a search path rather than beside it (examples/lsystem's
  `use math`): only modules beside the file are copied, and the harness build says so.

Exit: 0 no findings, 1 findings, 2 the tool could not check (control failed, build failed).
"""
import argparse
import itertools
import os
import pathlib
import random
import re
import shutil
import subprocess
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import zig_pin  # noqa: E402
zig_pin.apply()   # the PINNED zig for anything the compiler runs (hazard_lint H14)

REPO = pathlib.Path(__file__).resolve().parent.parent
ZEBRA = REPO / "zig-out" / "bin" / "zebra.exe"
if not ZEBRA.exists() and ZEBRA.with_suffix("").exists():
    ZEBRA = ZEBRA.with_suffix("")
FIXTURE = REPO / "tools" / "fixtures" / "edgegen" / "planted.zbr"

I64_MAX = "9223372036854775807"
VALUES = {
    "int": ["0", "1", "-1", "2", "-2", "7", "100", "-100", "255", "256", "65535",
            "2147483647", "2147483648", "-2147483648",
            "9223372036854775806", I64_MAX, "-9223372036854775807",
            "(-9223372036854775807 - 1)"],
    "float": ["0.0", "-0.0", "1.0", "-1.0", "0.5", "3.141592653589793",
              "1.0e-300", "1.0e300", "-1.0e300"],
    "bool": ["false", "true"],
    "str": ['""', '"a"', '" "', '"0"', '"-1"', '"abc"', '"\\u00fc"', '"日本語"', '"😀"',
            '"a\\nb"', '"\\""', '"\\\\"', '"' + "x" * 300 + '"'],
}
# \u escapes are not a Zebra spelling we rely on; write the character itself.
VALUES["str"][6] = '"ü"'

EFFECTS = re.compile(r'\b(File|Dir|Tcp|Udp|Ws|Http|HttpRequest|Sqlite|DynLib|SysProcess|Process)\.'
                     r'|\bsys\.(exec|spawn\w*|exit|run\w*|shell|setEnv|chdir|writeStdout)\b'
                     r'|\bzig"')
DEF = re.compile(r'^def\s+([A-Za-z_]\w*)\s*\(([^()]*)\)\s*(?::\s*([^#]+?))?\s*(#.*)?$')
EXPECT = re.compile(r'^#\s*edgegen:\s*expect\s+(clean|trap|ensure|hang|require-by-caller|invariant|exit)'
                    r'(?:\s+"([^"]*)")?\s*$')


def scan(path):
    """Return (eligible, skipped, expectations). eligible: [(name, [(pname, type)], rettype)]."""
    eligible, skipped, expects = [], [], {}
    pending = None
    for line in path.read_text(encoding="utf-8").splitlines():
        m = EXPECT.match(line.strip())
        if m:
            pending = (m.group(1), m.group(2))
            continue
        if re.match(r"^def\s+main\b", line):
            pending = None
            continue
        if not line.startswith("def "):
            if line.strip() and not line.lstrip().startswith("#"):
                pending = None
            continue
        d = DEF.match(line.rstrip())
        if not d:
            skipped.append((line.split("(")[0][4:].strip(), "signature not on one line / unparsed"))
            pending = None
            continue
        name, params, ret = d.group(1), d.group(2).strip(), (d.group(3) or "").strip()
        if pending:
            expects[name] = pending
            pending = None
        if name == "main" or name.startswith("test_"):
            continue
        if re.search(r"\bthrows\b", line.split("#")[0]):
            skipped.append((name, "throws (not generated yet)"))
            continue
        if not params:
            skipped.append((name, "no parameters"))
            continue
        plist, why = [], None
        for p in params.split(","):
            if ":" not in p:
                why = f"untyped parameter '{p.strip()}'"
                break
            pn, pt = (x.strip() for x in p.split(":", 1))
            if "=" in pt:
                why = f"defaulted parameter '{pn}'"
                break
            if pt not in VALUES:
                why = f"parameter type {pt}"
                break
            plist.append((pn, pt))
        if why:
            skipped.append((name, why))
            continue
        eligible.append((name, plist, ret))
    return eligible, skipped, expects


def cases_for(plist, cap, seed):
    """Every combination when it fits under cap; otherwise each parameter varied alone
    around a base, then a deterministic sample of the rest."""
    pools = [VALUES[t] for _, t in plist]
    total = 1
    for p in pools:
        total *= len(p)
    if total <= cap:
        return [list(c) for c in itertools.product(*pools)]
    base = [p[0] for p in pools]
    out, seen = [], set()
    for i, p in enumerate(pools):
        for v in p:
            c = base[:]
            c[i] = v
            if tuple(c) not in seen:
                seen.add(tuple(c))
                out.append(c)
    rng = random.Random(seed)
    tries = 0
    while len(out) < cap and tries < cap * 20:
        tries += 1
        c = [rng.choice(p) for p in pools]
        if tuple(c) not in seen:
            seen.add(tuple(c))
            out.append(c)
    return out[:cap]


def deps_of(path, root, acc):
    """The .zbr files `path` uses, transitively, resolved beside it (the module rule)."""
    for line in path.read_text(encoding="utf-8").splitlines():
        m = re.match(r'^use\s+([A-Za-z_][\w.]*)', line)
        if not m:
            continue
        rel = pathlib.Path(*m.group(1).split(".")).with_suffix(".zbr")
        dep = (path.parent / rel).resolve()
        if dep.exists() and dep not in acc:
            acc.add(dep)
            deps_of(dep, root, acc)
    return acc


def build_harness(work, stem, fns, cap):
    lines = [f"use {stem}", "", "def main", "    var start = sys.args()[1].toInt()"]
    table = []
    for name, plist, ret in fns:
        for args in cases_for(plist, cap, seed=name):
            k = len(table)
            table.append((name, args))
            call = f"{stem}.{name}({', '.join(args)})"
            lines.append(f"    if start <= {k}")
            lines.append(f'        sys.errln("@edgegen {k}")')
            if ret in ("int", "float", "bool", "str"):
                lines.append(f"        var r{k} = {call}")
                lines.append(f'        print("@ret {k} ${{r{k}}}")')
            else:
                lines.append(f"        {call}")
    lines.append('    sys.errln("@edgegen done")')
    (work / "zz_edgegen_harness.zbr").write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    return table


PANIC = re.compile(r'panic: (.*)')
REQ = re.compile(r"require failed at \S+?:\d+: in '(\w+)'")


def classify(fn, stderr_tail, rc, timed_out):
    if timed_out:
        return ("hang", "no result within the timeout")
    m = PANIC.search(stderr_tail)
    if m:
        msg = m.group(1).strip()
        r = REQ.search(msg)
        if r:
            return ("reject", msg) if r.group(1) == fn else ("require-by-caller", msg)
        if msg.startswith("ensure failed"):
            e = re.search(r"in '(\w+)'", msg)
            return ("ensure", msg) if not e or e.group(1) == fn else ("ensure-in-callee", msg)
        if msg.startswith("invariant"):
            return ("invariant", msg)
        return ("trap", msg)
    return ("exit", f"exit code {rc} with no panic text")


def run_cases(exe, work, table, timeout):
    """Yield (k, kind, message) for every case that did not return normally."""
    start, n = 0, len(table)
    while start < n:
        try:
            p = subprocess.run([str(exe), str(start)], cwd=work, capture_output=True,
                               timeout=timeout, encoding="utf-8", errors="replace")
            err, rc, to = p.stderr, p.returncode, False
        except subprocess.TimeoutExpired as e:
            err = (e.stderr or b"")
            err = err.decode("utf-8", "replace") if isinstance(err, bytes) else err
            rc, to = None, True
        marks = [int(x) for x in re.findall(r'^@edgegen (\d+)\s*$', err, re.M)]
        if not to and rc == 0 and "@edgegen done" in err:
            return
        if not marks:
            yield (start, "harness", f"no case marker before failure (rc={rc}); init crash?\n{err[-400:]}")
            return
        k = marks[-1]
        if k < start:
            # the failing case is one this loop already moved past: re-running from k+1
            # would repeat it forever. Refuse rather than spin (a mutant that blamed the
            # case before the crash hung here until this guard existed).
            yield (start, "harness", f"case marker {k} is behind the resume point {start}; "
                   f"the runner cannot make progress")
            return
        fn = table[k][0]
        tail = err[err.rfind(f"@edgegen {k}"):]
        kind, msg = classify(fn, tail, rc, to)
        yield (k, kind, msg)
        start = k + 1
        if kind == "hang":            # skip this function's remaining cases
            while start < n and table[start][0] == fn:
                start += 1


def norm(msg):
    return re.sub(r"\d+", "N", msg)


def explore(target, only=None, cap=120, timeout=20.0, allow_effects=False, quiet=False):
    """Returns (report dict) or raises SystemExit(2) on a tool failure."""
    target = target.resolve()
    deps = deps_of(target, target.parent, set())
    files = [target] + sorted(deps)
    if not allow_effects:
        for f in files:
            m = EFFECTS.search(f.read_text(encoding="utf-8"))
            if m:
                print(f"edgegen: REFUSED {f.name}: it names `{m.group(0)}`, and generated strings "
                      f"could reach the disk or a process. Re-run with --allow-effects to accept that.")
                raise SystemExit(2)
    eligible, skipped, expects = scan(target)
    if only:
        eligible = [e for e in eligible if e[0] in only]
    tmp = pathlib.Path(os.environ.get("ZBR_TMP") or (REPO.parent / ".zebra-tmp" / REPO.name))
    work = tmp / "edgegen" / f"{target.stem}-{os.getpid()}"
    if work.exists():
        shutil.rmtree(work)
    work.mkdir(parents=True)
    for f in files:
        dst = work / f.relative_to(target.parent)
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(f, dst)
    report = {"target": target, "eligible": eligible, "skipped": skipped, "expects": expects,
              "cases": 0, "rejects": {}, "findings": {}, "work": work}
    if not eligible:
        return report
    table = build_harness(work, target.stem, eligible, cap)
    report["cases"] = len(table)
    exe = work / ("h.exe" if os.name == "nt" else "h")
    b = subprocess.run([str(ZEBRA), f"--emit-exe={exe}", "zz_edgegen_harness.zbr"], cwd=work,
                       capture_output=True, encoding="utf-8", errors="replace", timeout=900)
    if b.returncode != 0 or not exe.exists():
        log = work / "build.log"
        log.write_text(b.stdout + b.stderr, encoding="utf-8", newline="\n")
        print(f"edgegen: the harness for {target.name} did not build (rc={b.returncode}); "
              f"log kept at {log}")
        print("\n".join((b.stdout + b.stderr).strip().splitlines()[-12:]))
        raise SystemExit(2)
    for k, kind, msg in run_cases(exe, work, table, timeout):
        fn, args = table[k]
        if kind == "reject":
            report["rejects"][fn] = report["rejects"].get(fn, 0) + 1
            continue
        if kind == "harness":
            print(f"edgegen: {msg}")
            raise SystemExit(2)
        key = (fn, kind, norm(msg))
        f = report["findings"].setdefault(key, {"fn": fn, "kind": kind, "msg": msg, "args": args, "count": 0})
        f["count"] += 1
    return report


def print_report(rep):
    t = rep["target"]
    nf = len(rep["findings"])
    print(f"edgegen: {t.name}: {len(rep['eligible'])} function(s), {rep['cases']} case(s), "
          f"{sum(rep['rejects'].values())} refused by their own require, {nf} finding(s)")
    for (fn, kind, _), f in sorted(rep["findings"].items()):
        print(f"  {kind.upper():18} {fn}({', '.join(f['args'])})  -> {f['msg']}"
              + (f"   [{f['count']} inputs]" if f["count"] > 1 else ""))
    if rep["skipped"]:
        reasons = {}
        for name, why in rep["skipped"]:
            reasons.setdefault(why, []).append(name)
        print(f"  skipped {len(rep['skipped'])}: " +
              "; ".join(f"{why} ({len(v)})" for why, v in sorted(reasons.items())))


def write_tests(rep, out):
    stem = rep["target"].stem
    lines = [f"# Written by tools/edgegen.py from {rep['target'].name}. Each test is one input",
             "# that made the function fail; it fails until the bug is fixed.",
             f"use {stem}", ""]
    for i, ((fn, kind, _), f) in enumerate(sorted(rep["findings"].items())):
        if kind == "hang":
            lines.append(f"# {kind}: {fn}({', '.join(f['args'])}) -- not written as a test (it would hang the run)")
            lines.append("")
            continue
        lines.append(f"# {kind}: {f['msg']}")
        lines.append(f"def test_edgegen_{fn}_{i}()")
        lines.append(f"    {stem}.{fn}({', '.join(f['args'])})")
        lines.append("")
    out.write_text("\n".join(lines), encoding="utf-8", newline="\n")
    print(f"edgegen: wrote {out}")


def selftest(timeout):
    """The planted fixture must classify exactly as its annotations say."""
    rep = explore(FIXTURE, cap=120, timeout=timeout)
    expects = rep["expects"]
    names = {e[0] for e in rep["eligible"]}
    bad = []
    if len(expects) < 8 or names != set(expects):
        bad.append(f"fixture parse: {len(expects)} expectations, eligible {sorted(names)}")
    got = {}
    for (fn, kind, _), f in rep["findings"].items():
        got.setdefault(fn, []).append((kind, f["msg"]))
    for fn, (kind, sub) in sorted(expects.items()):
        kinds = got.get(fn, [])
        if kind == "clean":
            if kinds:
                bad.append(f"{fn}: expected clean, got {kinds}")
        elif not any(k == kind and (not sub or sub in m) for k, m in kinds):
            bad.append(f"{fn}: expected {kind} {sub or ''}, got {kinds or 'nothing'}")
    if rep["rejects"].get("nextUp", 0) == 0:
        bad.append("nextUp: no input was refused by its own require; the reject path is unseen")
    if bad:
        print("edgegen: CONTROL FAILED -- the tool cannot be trusted on this tree:")
        for b in bad:
            print("  " + b)
        raise SystemExit(2)
    return rep


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("file", nargs="?")
    ap.add_argument("--only", action="append")
    ap.add_argument("--cap", type=int, default=120, help="cases per function (default 120)")
    ap.add_argument("--timeout", type=float, default=20.0, help="seconds per run before a HANG")
    ap.add_argument("--tests", help="write findings as a `zebra test` file here")
    ap.add_argument("--allow-effects", action="store_true")
    ap.add_argument("--selftest", action="store_true", help="run only the control")
    ap.add_argument("--keep", action="store_true", help="keep the scratch directory")
    a = ap.parse_args()
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    if not ZEBRA.exists():
        print(f"edgegen: no compiler at {ZEBRA}; build it first (bash tools/rebuild.sh --no-regen)")
        return 2
    srep = selftest(timeout=min(a.timeout, 8.0))
    print(f"edgegen: control passed ({len(srep['expects'])} planted verdicts, "
          f"{srep['cases']} cases, {len(srep['findings'])} findings as expected)")
    if not a.keep:
        shutil.rmtree(srep["work"], ignore_errors=True)
    if a.selftest:
        return 0
    if not a.file:
        ap.error("a FILE.zbr is required (or --selftest)")
    rep = explore(pathlib.Path(a.file), only=a.only, cap=a.cap, timeout=a.timeout,
                  allow_effects=a.allow_effects)
    print_report(rep)
    if a.tests and rep["findings"]:
        write_tests(rep, pathlib.Path(a.tests))
    if not a.keep:
        shutil.rmtree(rep["work"], ignore_errors=True)
    return 1 if rep["findings"] else 0


if __name__ == "__main__":
    sys.exit(main())
