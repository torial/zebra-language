#!/usr/bin/env python3
"""hazard_lint.py -- static gate over the REPO'S OWN TOOLING (static, instant, no build).

Every other lint in `tools/` looks at Zebra code.  This one looks at the scripts we use
to measure Zebra code, because that is where the expensive mistakes of 2026-07/08 were:
five bugs in `tools/mutation_check.py` in two days, **none of which crashed, warned, or
exited non-zero.**  Each produced a confident, plausible, wrong number, and two of them
were published before being caught.

The rule this file exists to make mechanical is in `docs/testing_strategy.md` 3b:

    Prose is not a control.  CLAUDE.md documents the CRLF trap in a section of its own,
    and that did not stop the author who had read it that week from writing it.

So a hazard with a receipt does not get a paragraph.  It gets a check that fails.

Every hazard below cites the incident that earned it.  A hazard with no receipt does not
belong here -- speculative rules train people to suppress the tool.

Suppression
-----------
Put `# hazard-ok: <reason>` (or `# hazard-ok:H2 <reason>`) on the flagged line.  A reason
is required; a bare marker is itself reported, because an unexplained suppression is how
a gate goes quiet.

Self-test
---------
`--selftest` runs every check against embedded known-bad snippets and fails if any check
does NOT fire.  It runs automatically before every real scan, and a scan REFUSES to report
"clean" if a control did not fire -- the point of the whole exercise being that a checker
which has stopped checking must never look like a checker that found nothing.

Historical control (the reason to believe this tool at all)
----------------------------------------------------------
A self-test proves the checks fire on defects *written to be found by them*, which is
circular.  The non-circular check is to run this against the revision that actually
shipped the bugs.  `--rev 7156d3e` does that, and reports:

    :301 [H1] write_text() without newline="\n"        <- bug 3, the 241 fabricated detections
    :185 [H3] constant fallback inside emit_fingerprint <- bug 5, the "0 survivors" headline
    :184 [H4] compiler-SPECIFIC emit header             <- bug 5's root cause

Three of the five two-day bugs, statically, in milliseconds, on the commit that published
them.  Bugs 1 (worktree could not build) and 2 (WSL `bash`) are not visible to a static
checker in that revision -- 2 was fixed before it was ever committed, and 1 is an
environment fact, not a text pattern.  Both are covered instead by the harness's own
baseline control, which is the other half of the discipline.

Exit status: 0 = clean, 1 = at least one hazard, 2 = the checker itself is not working.
"""
import ast
import re
import sys
import pathlib

REPO = pathlib.Path(__file__).resolve().parent.parent

# Files this tool scans.  Deliberately the tooling, not the whole repo.
SCAN_GLOBS = ["tools/*.py", "tools/*.sh", "fuzz/*.py", "*.py"]

SUPPRESS = re.compile(r"#\s*hazard-ok(?::(\w+))?\s*(.*)$")


class Hazard:
    def __init__(self, code, path, line, msg):
        self.code, self.path, self.line, self.msg = code, path, line, msg

    def __str__(self):
        rel = self.path
        return f"{rel}:{self.line}: [{self.code}] {self.msg}"


def suppressed(src_lines, lineno, code):
    """A `# hazard-ok` on the flagged line, WITH a reason.  Bare markers are reported."""
    if not (1 <= lineno <= len(src_lines)):
        return False
    m = SUPPRESS.search(src_lines[lineno - 1])
    if not m:
        return False
    want, reason = m.group(1), (m.group(2) or "").strip()
    if want and want != code:
        return False
    return bool(reason)


def bare_suppression(src_lines, lineno):
    m = SUPPRESS.search(src_lines[lineno - 1]) if 1 <= lineno <= len(src_lines) else None
    return bool(m) and not (m.group(2) or "").strip()


# --------------------------------------------------------------------------- H1
# RECEIPT: mutation_check.py restored a mutated .zbr with
#     src.write_text(original, encoding="utf-8")        # no newline="\n"
# On Windows that writes CRLF; the Zebra tokenizer rejects a lone CR.  The source stayed
# corrupt for the rest of the run, every later regeneration failed for that reason alone,
# and the harness scored 241 of 300 mutants as "the bootstrap refused this mutant".  The
# conclusion drawn from it (self-hosting is a strong safety net) was published and then
# retracted.  The APPLY site three lines above had newline="\n"; the restore did not.
#
# Scope note: this fires on any text write in a file that mentions `.zbr` anywhere,
# because the failing write was `src.write_text(...)` where `src` came from a module-level
# TARGETS list far away.  Dataflow-precise detection would not have caught the real bug.
def check_h1(path, text, lines, tree):
    if ".zbr" not in text:
        return []
    hits = []
    for node in ast.walk(tree):
        if not isinstance(node, ast.Call):
            continue
        kwargs = {k.arg for k in node.keywords if k.arg}
        what = None
        if isinstance(node.func, ast.Attribute) and node.func.attr == "write_text":
            what = "write_text()"
        elif isinstance(node.func, ast.Name) and node.func.id == "open":
            mode = ""
            if len(node.args) > 1 and isinstance(node.args[1], ast.Constant):
                mode = str(node.args[1].value)
            for k in node.keywords:
                if k.arg == "mode" and isinstance(k.value, ast.Constant):
                    mode = str(k.value.value)
            # The target must NAME a .zbr. An open() handed straight to subprocess as a
            # stdout handle does no Python-level newline translation, so a file-level
            # guard alone produces noise here -- tools/attic/scaling_probe.py:59 opening a
            # '.zig' redirect target was the false positive that established this.
            target = ast.get_source_segment(text, node.args[0]) if node.args else ""
            if ("w" in mode or "a" in mode) and "b" not in mode and "zbr" in (target or ""):
                what = f"open(..., {mode!r})"
        if what and "newline" not in kwargs:
            hits.append(Hazard("H1", path, node.lineno,
                               f"{what} without newline=\"\\n\" in a script that touches "
                               f".zbr files -- Windows writes CRLF and the Zebra tokenizer "
                               f"rejects a lone CR (error.UnexpectedCharacter)"))
    return hits


# --------------------------------------------------------------------------- H2
# RECEIPT: mutation_check.py invoked the boundary detector as ["bash", "tools/..."].
# On this machine bare `bash` resolves to WSL, which translates paths to /mnt/c and runs
# a different filesystem view; the detector silently failed and every mutant looked
# detected.  Caught by the harness's own baseline check -- i.e. by a positive control,
# which is the only reason it was not a third published wrong number.
# Also: CLAUDE.md/memory record that wsl-prefixed commands prompt Sean interactively.
def prose_lines(text):
    """1-based line numbers spanned by a MULTI-LINE string literal.

    Prose EXPLAINING a hazard must not be reported AS the hazard -- the same reasoning
    that makes H4 skip `#` comments. A checker that punishes the documentation teaches
    people to delete the documentation, and the docstring is where the receipt lives.
    Found when H2 flagged its own explanation inside tools/doc_lint.py.

    Only MULTI-line strings are skipped, so a real single-line `["bash", ...]` argument
    list is still checked. tokenize rather than a delimiter scanner: it gets raw strings,
    f-strings and nesting right, and it cannot be confused by a quote inside a comment.
    """
    import io
    import tokenize
    inside = set()
    try:
        for tok in tokenize.generate_tokens(io.StringIO(text).readline):
            if tok.type == tokenize.STRING and tok.end[0] > tok.start[0]:
                inside.update(range(tok.start[0], tok.end[0] + 1))
    except (tokenize.TokenError, IndentationError, SyntaxError):
        pass          # an unparseable file is H0's problem, not this helper's
    return inside


BASH_CONST = re.compile(r"""["'](?:bash|sh)["']""")
WSL_CALL = re.compile(r"""(^|[\s"'\[(=])wsl(\.exe)?[\s"']""")


def check_h2(path, text, lines, tree=None):
    hits = []
    prose = prose_lines(text) if path.endswith(".py") else set()
    for i, ln in enumerate(lines, 1):
        if i in prose:
            continue
        stripped = ln.split("#")[0]
        if BASH_CONST.search(stripped) and ("subprocess" in text or "run(" in text):
            hits.append(Hazard("H2", path, i,
                               'bare "bash"/"sh" as a command -- resolves to WSL on this '
                               'machine (path translation to /mnt/c). Use the Git Bash '
                               r'path: r"C:\Program Files\Git\bin\bash.exe"'))
        if WSL_CALL.search(stripped):
            hits.append(Hazard("H2", path, i,
                               "wsl-prefixed command -- prompts interactively on this "
                               "machine and must not appear in an unattended tool"))
    return hits


# --------------------------------------------------------------------------- H3
# RECEIPT: mutation_check.py's emit_fingerprint() did
#     h.update((out[out.index(m):] if m in out else f"<FAIL {rc}>").encode())
# The marker was never found (H4), so the sentinel was hashed EVERY time and the
# fingerprint was a constant.  Every mutant compared equal to the baseline, was filed
# NO-EFFECT, and the run reported "0 survivors" having never looked at emitted code.
#
# The class, stated generally: a silent constant fallback on a path that feeds a
# comparison always biases toward "nothing changed" -- the answer that ends the
# investigation.  A function that cannot compute its answer must return None or raise.
FINGERPRINT_FN = re.compile(r"finger|hash|digest|checksum|signature", re.I)


def _yields_constant(node):
    if isinstance(node, (ast.Constant, ast.JoinedStr)):
        return True
    if isinstance(node, ast.Call) and isinstance(node.func, ast.Attribute):
        return node.func.attr == "format" and isinstance(node.func.value, ast.Constant)
    return False


def check_h3(path, text, lines, tree):
    hits = []
    for fn in ast.walk(tree):
        if not isinstance(fn, (ast.FunctionDef, ast.AsyncFunctionDef)):
            continue
        body = ast.dump(fn)
        if not (FINGERPRINT_FN.search(fn.name) or "hashlib" in body or "sha1" in body
                or "md5" in body or "sha256" in body):
            continue
        for node in ast.walk(fn):
            if isinstance(node, ast.IfExp) and _yields_constant(node.orelse):
                hits.append(Hazard("H3", path, node.lineno,
                                   f"constant fallback inside `{fn.name}` -- a sentinel on "
                                   f"a path that feeds a comparison makes the comparison "
                                   f"always-equal. Return None (and let the caller treat "
                                   f"that as the interesting verdict) instead"))
            if isinstance(node, ast.ExceptHandler):
                for st in node.body:
                    if isinstance(st, ast.Return) and st.value is not None \
                            and _yields_constant(st.value):
                        hits.append(Hazard("H3", path, st.lineno,
                                           f"`except:` in `{fn.name}` returns a constant -- "
                                           f"a failure that hashes to a fixed value is "
                                           f"indistinguishable from an unchanged input"))
    return hits


# --------------------------------------------------------------------------- H4
# RECEIPT: the same emit_fingerprint() searched for "// Generated by the Zebra compiler."
# while running the SELFHOST, which emits "// Generated by zebra-selfhost." (plus
# "-selfhost (node-addon)" and "-selfhost (single-file)" variants).  Two compilers, two
# headers, and the literal was checked against neither emitter.
#
# `// Generated by` is the common prefix.  Use it unless you specifically intend to tell
# the two compilers apart -- and if you do, suppress with a reason saying so.
FULL_HEADERS = re.compile(
    r"//\s*Generated by (?:the Zebra compiler|zebra-selfhost)")


def check_h4(path, text, lines, tree=None):
    hits = []
    for i, ln in enumerate(lines, 1):
        if ln.lstrip().startswith("#"):
            continue      # a comment EXPLAINING the two headers is the fix, not the bug
        if FULL_HEADERS.search(ln):
            hits.append(Hazard("H4", path, i,
                               "compiler-SPECIFIC emit header. The bootstrap writes "
                               "'// Generated by the Zebra compiler.', the selfhost "
                               "'// Generated by zebra-selfhost.'. Match the common prefix "
                               "'// Generated by' unless distinguishing them is the point"))
    return hits


# --------------------------------------------------------------------------- H5
# RECEIPT: recorded as a standing hazard before this tool existed -- an `--emit-zig`
# corpus sweep pollutes the tree with generated files, and `git checkout -- .` next to
# uncommitted work destroys it.  Safe inside a throwaway worktree, which is what the
# suppression reason is for.
GIT_NUKE = re.compile(r"""git["'\s,\]]+checkout["'\s,\]]+--["'\s,\]]+\.""")


def check_h5(path, text, lines, tree=None):
    return [Hazard("H5", path, i,
                   "`git checkout -- .` discards ALL uncommitted work in the tree. Scope it "
                   "to explicit paths, or suppress with a reason if this runs in a "
                   "throwaway worktree")
            for i, ln in enumerate(lines, 1) if GIT_NUKE.search(ln)]



# --------------------------------------------------------------------------- H6
# RECEIPT: mutation_check.py chose mutation sites with candidate_sites(REPO / rel) and
# then applied the resulting (line, col_start, col_end) to wt / rel -- the WORKTREE copy.
# Two different files: the worktree sits at the commit it was created from, the main
# checkout carries uncommitted work, and this repo regularly has a parallel session
# editing selfhost/*.zbr. CodeGen.zbr was 16,539 lines in one and 16,521 in the other;
# line 14831 was `if args.len > 0` here and `else` there. Mutations landed on unrelated
# lines, corrupted the source, and the bootstrap's refusal was scored as a RESULT --
# 18 of the first 43 mutants, all fabricated.
#
# The class: the SAME relative path resolved against TWO different roots in one module is
# almost always a mistake, and it is a silent one, because both paths exist and both open
# successfully. Nothing errors; you just read A and write B.
ROOT_HINT = re.compile(r"^(repo|root|wt|worktree|base|src_?dir|dest|target)", re.I)


def check_h6(path, text, lines, tree):
    joins = {}          # rel-name -> {root-name: lineno}
    for node in ast.walk(tree):
        if not (isinstance(node, ast.BinOp) and isinstance(node.op, ast.Div)):
            continue
        if not (isinstance(node.left, ast.Name) and isinstance(node.right, ast.Name)):
            continue
        root, rel = node.left.id, node.right.id
        if not ROOT_HINT.match(root):
            continue
        joins.setdefault(rel, {}).setdefault(root, node.lineno)
    hits = []
    for rel, roots in joins.items():
        if len(roots) < 2:
            continue
        where = ", ".join(f"{r} (line {ln})" for r, ln in sorted(roots.items(),
                                                                key=lambda kv: kv[1]))
        hits.append(Hazard("H6", path, min(roots.values()),
                           f"`{rel}` is resolved against {len(roots)} different roots -- "
                           f"{where}. Reading one and writing the other is silent: both "
                           f"paths exist and both open fine. If deliberate, suppress with "
                           f"a reason saying which is authoritative"))
    return hits


# --------------------------------------------------------------------------- H10
# RECEIPT (2026-08-26, three times in one session): `gates.sh --daily 2>&1 | tee log |
# tail -60` reported exit 0 while the tier had FAILED. A pipeline's status is the LAST
# command's, so `$?` after one is `tail`'s. The daily was read as green and its three red
# gates missed; the same mistake then hid a failed rebuild and a failed release-mode check.
#
# CLAUDE.md already warned that gates.sh has two terminal lines. This is the other half:
# even a correct grep cannot help if the exit code was thrown away before you looked.
PIPE_RC = re.compile(r"\$\?")


def check_h10(path, text, lines, tree=None):
    out = []
    for i, ln in enumerate(lines, 1):
        if not PIPE_RC.search(ln):
            continue
        before = ln.split("$?")[0]
        prev = lines[i - 2] if i >= 2 else ""
        # a pipeline on this line before the $?, or on the line above -- but the line above
        # only when this line has not run a command of its own first. `exe > log; local
        # rc=$?` and `out=$(...); rc=$?` read THAT command's status, whatever the previous
        # line piped: the V GUI check scripts were flagged for a `| head` on the line above
        # (2026-10-15). A command ends at `;` or `&&`; `rc=$?` or `if [ $? -ne 0 ]` alone on
        # a line still read the line above, and stay flagged.
        own_cmd = ";" in before or "&&" in before
        cand = before if "|" in before else ("" if own_cmd else prev)
        cand = re.sub(r"\|\|", "", cand)                  # || is not a pipeline
        cand = re.sub(r"#.*$", "", cand)
        if re.search(r"[^|>]\|[^|]", cand):
            out.append(Hazard("H10", path, i,
                              "`$?` after a PIPELINE is the LAST command's status, not the "
                              "one you meant. Capture it without a pipe "
                              "(`cmd > log; rc=$?`) or use PIPESTATUS"))
    return out


# --------------------------------------------------------------------------- H11
# RECEIPT (2026-08-26): full_sweep's positive-set leg compared a list sorted in the DEFAULT
# locale against pass.txt, which is built with `LC_ALL=C sort`. `comm` then fabricated a
# failure list naming seven must-pass fixtures that all compile clean, with "comm: file 2 is
# not in sorted order" buried above them. The same defect had been fixed in that file's
# baseline leg THE SAME MORNING -- three comm calls, one fixed.
#
# "Sorted" is not a property of a file; it is a property of a file AND a collation. Anything
# that consumes ordering must pin it, and so must everything that produced the input.
COLLATION_TOOL = re.compile(r"(?<![\w-])(comm|join)\s")


# 2026-11-17: the word inside a quoted STRING is data, not a command -- BUG-761's smoke line
# and v_check row grep for a printed `join  100 ...` and were flagged. A string that holds a
# command substitution (`"$(comm -23 a b)"`) still runs the command, so it is kept.
def _strip_shell_strings(s):
    def keep_subst(m):
        return m.group(0) if "$(" in m.group(0) or "`" in m.group(0) else '""'
    s = re.sub(r'"(?:[^"\\]|\\.)*"', keep_subst, s)
    return re.sub(r"'[^']*'", "''", s)


def check_h11(path, text, lines, tree=None):
    out = []
    for i, ln in enumerate(lines, 1):
        s = _strip_shell_strings(re.sub(r"#.*$", "", ln))
        if not COLLATION_TOOL.search(s):
            continue
        if "LC_ALL=C" in s:
            continue
        out.append(Hazard("H11", path, i,
                          "`comm`/`join` depends on COLLATION, not just on sortedness. Pin "
                          "it (`LC_ALL=C comm ...` and `LC_ALL=C sort` on every input), or "
                          "it silently fabricates differences"))
    return out


# --------------------------------------------------------------------------- H12
# pins: BUG-521 a fixed /tmp scratch path in tools is shared by every checkout on the machine
# RECEIPT (2026-10-03, BUG-521): bootstrap_check/rebuild used /tmp/bs-zig and /tmp/bs-pre
# for EVERY checkout. A rebuild in the main tree cleared a worktree's regen mid-run, and the
# worktree's failure path then RESTORED its selfhost/*.zig from the main tree's snapshot --
# silently, into generated files. gates.sh's start-up `rm $GATES_LOG_DIR/*.log` did the same
# to another tier's failure logs. Scratch must be per-checkout (`${ZBR_BS}-*`, from
# tools/scratch_paths.sh) or per-process (`$$`, mktemp, os.getpid()).
FIXED_TMP = re.compile(r"(?<![\w$.])(?:[A-Za-z]:)?/tmp/[A-Za-z_][\w.-]*")
TMP_OK = ("$$", "mktemp", "ZBR_BS", "BASHPID", "os.getpid", "tempfile", "_TREE_ID", "$(date")


def check_h12(path, text, lines, tree=None):
    out = []
    for i, ln in enumerate(lines, 1):
        s = re.sub(r"#.*$", "", ln) if not path.endswith(".py") else re.sub(r"(^|\s)#.*$", "", ln)
        if not FIXED_TMP.search(s) or any(t in s for t in TMP_OK):
            continue
        out.append(Hazard("H12", path, i,
                          "a FIXED /tmp path is shared by every checkout on the machine: two "
                          "runs in two trees clobber (or restore) each other's files. Use "
                          "`${ZBR_BS}-name` (tools/scratch_paths.sh) or a per-process name"))
    return out


# --------------------------------------------------------------------------- H13
# RECEIPT (2026-10-16): two smoke registrations expected a diagnostic quoting a field name in
# backticks -- "no value for field `x` of struct 'P'..." -- inside DOUBLE quotes, where a
# backtick is a command substitution. `x` ran as a command, the expectation became
# "no value for field  of struct 'P'...", and the FULL tier went red on a correct compiler.
# Its sibling was worse: "...has no field named `z`" lost its tail and still MATCHED, so the
# registration silently asserted less than it said. Escape it (\`) or single-quote the text.
def _dq_backticks(line):
    """True when an unescaped backtick sits inside "..." (single quotes and comments respected)."""
    dq = sq = esc = False
    for i, ch in enumerate(line):
        if esc:
            esc = False
            continue
        if ch == "\\" and not sq:
            esc = True
            continue
        if ch == "'" and not dq:
            sq = not sq
            continue
        if ch == '"' and not sq:
            dq = not dq
            continue
        if ch == "#" and not dq and not sq and (i == 0 or line[i - 1] in " \t"):
            return False
        if ch == "`" and dq:
            return True
    return False


def check_h13(path, text, lines, tree=None):
    out = []
    for i, ln in enumerate(lines, 1):
        if _dq_backticks(ln):
            out.append(Hazard("H13", path, i,
                              "an unescaped backtick inside \"...\" is a COMMAND SUBSTITUTION: "
                              "the text between the backticks runs and is replaced by its "
                              "output (usually nothing). Escape it (\\`) or use single quotes"))
    return out


# --------------------------------------------------------------------------- H14
# RECEIPT (2026-10-19): the compiler and every `zig` a tool runs are whatever is first on PATH,
# and on this machine that is the SHARED ~/.zvm/bin default (Zig 0.16), not the repo's pin
# (0.17, .zig-version). gates.sh sources tools/zig_toolchain.sh, so a tool run UNDER a tier is
# pinned -- and the same tool run STANDALONE is not. BUG-596's runtime read a field 0.17 does
# not have (`std.builtin.Type.Fn.params`): a standalone selfhost_smoke.sh passed 748/748 on
# 0.16 while the FULL tier failed the fixture on 0.17, and the first failure was written off
# as "non-reproducing". A tool that runs zig or the compiler sources the pin itself
# (`source "$REPO/tools/zig_toolchain.sh"`). Flagged once per file, at the first such line;
# suppress THERE with a reason (a stub-zig check, a library whose callers pin).
ZIG_RUN = re.compile(r"(?<![\w./$-])zig\s+(?:build|build-exe|build-obj|build-lib|test|fetch|run|"
                     r"env|version|translate-c|ast-check|fmt)\b")
# Spelled in PIECES: gates.sh's static-purity check greps every --static gate's source for the
# compiler's path and the build command, and this file only NAMES them (it runs neither).
_COMPILER_PATH = "zig" + "-out/bin/zebra"
_ZIG_BUILD = "zig" + " build"
COMPILER_RUN = re.compile(re.escape(_COMPILER_PATH) + r"\b")
PIN_SOURCED = re.compile(r"^\s*(?:source|\.)\s+[^#\n]*zig_toolchain\.sh", re.M)
# The Python half (2026-10-20): a tool spells the compiler path in SEGMENTS
# (`REPO / <out> / "bin" / <the exe>`, `os.path.join(ROOT, <out>, ...)`) and runs zig
# from an argv list or a variable; it pins by importing tools/zig_pin.py.
COMPILER_RUN_PY = re.compile("zig" + r"""-out['"]?\s*[,/]\s*['"]?bin['"]?\s*[,/]\s*\(?\s*['"]?zebra""")
ZIG_RUN_PY = re.compile(r"""[\[(,]\s*['"]zig(?:\.exe)?['"]\s*,|which\(\s*['"]zig['"]\s*\)|=\s*['"]zig(?:\.exe)?['"]\s*$""")
PIN_IMPORTED = re.compile(r"^\s*(?:import\s+zig_pin\b|from\s+zig_pin\s+import)", re.M)


def check_h14(path, text, lines, tree=None):
    py = path.endswith(".py")
    if path.endswith(("zig_toolchain.sh", "zig_pin.py", "hazard_lint.py")):
        return []
    if (PIN_IMPORTED if py else PIN_SOURCED).search(text):
        return []
    run, comp = (ZIG_RUN_PY, COMPILER_RUN_PY) if py else (ZIG_RUN, COMPILER_RUN)
    fix = ("`import zig_pin` (tools/) and call `zig_pin.apply()` before the first use" if py else
           "`source \"$REPO/tools/zig_toolchain.sh\"` before the first use")
    for i, ln in enumerate(lines, 1):
        code = re.sub(r"(^|\s)#.*$", "", ln)
        if run.search(code) or comp.search(code):
            return [Hazard("H14", path, i,
                           "runs zig or the compiler without the PINNED toolchain: standalone it "
                           "gets whatever zig is first on PATH (the shared 0.16 here), so it can "
                           "pass what the tier fails. Add " + fix)]
    return []


# --------------------------------------------------------------------------- H15
# RECEIPT (2026-10-20): fuzz/leakgen.py, fuzz/harness.py and tools/mutation_check.py NAMED the
# machine's shared zvm default -- `...\.zvm\bin\zig.exe`, 0.16 here -- as a literal: harness
# and mutation_check used it even UNDER a tier, where the pin is on PATH, because a hard-coded
# path beats PATH. A fallback that names one machine's DEFAULT toolchain is a constant that
# reads as an answer (the pin moved to 0.17 on 2026-10-04 and these never did). Resolve the pin
# (tools/zig_pin.py, tools/zig_toolchain.sh) instead.
SHARED_ZIG = re.compile(r"\.zvm[\\/]+bin\b")


def check_h15(path, text, lines, tree=None):
    out = []
    for i, ln in enumerate(lines, 1):
        code = re.sub(r"(^|\s)#.*$", "", ln)
        if SHARED_ZIG.search(code):
            out.append(Hazard("H15", path, i,
                              "a hard-coded path into the shared zvm `bin` (the machine's DEFAULT "
                              "zig, not the repo's pin): it wins over PATH even under a tier. "
                              "Resolve the pin (zig_pin.apply() / zig_toolchain.sh)"))
    return out


# --------------------------------------------------------------------------- H16
# RECEIPT (2026-12-08): Linux CI QUICK was red on `smoke` for weeks with no FAIL line. The
# harness runs under `set -euo pipefail`, and a run-and-expect-failure helper did
# `got=$(timeout ... "$ZEBRA" "$zbr" 2>&1); rc=$?`. When the program failed -- the case the
# helper exists for -- errexit ended the WHOLE SCRIPT on the assignment, before `rc=$?` ran,
# and the suite stopped mid-list having reported nothing about why. `rc=$?` after a capture
# is correct without errexit, which is why it reads as fine. Write `rc=0; x=$(cmd) || rc=$?`.
# CANNOT SEE: a $(...) that spans lines, or a script that turns errexit off around the site
# (suppress those with a reason), or errexit inherited from a caller that sources the file.
ERREXIT = re.compile(r"^\s*set\s+(-[a-zA-Z]*e[a-zA-Z]*\b|-o\s+errexit\b)", re.M)
CAPTURE = re.compile(r"^\s*(?:local\s+|export\s+|declare\s+)?[A-Za-z_]\w*=\$\(")
READS_RC = re.compile(r"\$\?")


def check_h16(path, text, lines, tree=None):
    if not ERREXIT.search(text):
        return []
    out = []
    for i, ln in enumerate(lines, 1):
        code = re.sub(r"(^|\s)#.*$", "", ln)
        if not CAPTURE.match(code) or "||" in code:
            continue
        _, sep, tail = code.partition(";")
        nxt = re.sub(r"(^|\s)#.*$", "", lines[i]) if i < len(lines) else ""
        if sep and READS_RC.search(tail):
            hit = i                                    # `x=$(cmd); rc=$?`
        elif READS_RC.search(nxt):
            hit = i + 1                                # `rc=$?` / `[ $? -ne 0 ]` on the next line
        else:
            continue
        out.append(Hazard("H16", path, hit,
                          "`x=$(cmd)` then `$?` under `set -e`: a failing capture exits the "
                          "script before `$?` is read, silently. Write `rc=0; x=$(cmd) || rc=$?`"))
    return out


# --------------------------------------------------------------------------- H17
# RECEIPT (2026-12-11): the FULL tier on f383e22 printed `smoke FAIL  selfhost smoke:
# 1566/1566 passed` with smoke exiting 0. gates.sh matched with `echo "$out" | grep -qF`
# under `set -o pipefail`: grep -q exits at its FIRST match, echo is killed writing the
# rest (SIGPIPE, 141), and pipefail reports the pipeline as failed -- "no match". The
# fixture name `bug477_passed_closure_test_run` put "passed" 13 KB before the end. The
# NEGATED form is worse: `! echo "$got" | grep -q "\.zig:"` reads a present leak as
# absent (20/20 with ~180 KB after the match). Write `grep -q PAT <<<"$x"` (no producer
# process) or `[[ $x == *lit* ]]`.
# CANNOT SEE: a COMMAND piped into grep -q (`"$ZEBRA" t.zbr | grep -q X`) -- its own exit
# status is part of what such a line asserts, so each needs judgement, not a rewrite; and
# a script that inherits pipefail from a caller that sources it.
PIPEFAIL = re.compile(r"^\s*set\s+(?:-[a-zA-Z]+\s+)*-[a-zA-Z]*o\s+pipefail\b|^\s*set\s+-o\s+pipefail\b"
                      r"|^\s*set\s+-[a-zA-Z]*euo\b", re.M)
STR_INTO_GREPQ = re.compile(r"""(?:\becho|\bprintf\s+['"]%s['"])\s+"[^"]*"\s*\|\s*grep\s+(?:-[a-zA-Z]*q[a-zA-Z]*|--quiet)\b""")


def check_h17(path, text, lines, tree=None):
    if "pipefail" not in text or not PIPEFAIL.search(text):
        return []
    out = []
    for i, ln in enumerate(lines, 1):
        code = re.sub(r"(^|\s)#.*$", "", ln)
        if STR_INTO_GREPQ.search(code):
            out.append(Hazard("H17", path, i,
                              "`echo \"$x\" | grep -q` under pipefail: an EARLY match kills echo "
                              "(SIGPIPE) and the pipeline reads as no-match -- a false FAIL, or a "
                              "false PASS when negated. Write `grep -q PAT <<<\"$x\"`"))
    return out


PY_CHECKS = [check_h1, check_h2, check_h3, check_h4, check_h5, check_h6, check_h12, check_h14, check_h15]
SH_CHECKS = [check_h2, check_h4, check_h5, check_h10, check_h11, check_h12, check_h13, check_h14, check_h15,
             check_h16, check_h17]


def scan_text(path, text):
    lines = text.splitlines()
    hits = []
    if path.endswith(".py"):
        try:
            tree = ast.parse(text)
        except SyntaxError as e:
            return [Hazard("H0", path, e.lineno or 1, f"cannot parse: {e.msg}")]
        for chk in PY_CHECKS:
            hits.extend(chk(path, text, lines, tree))
    else:
        for chk in SH_CHECKS:
            hits.extend(chk(path, text, lines))
    out = []
    for h in hits:
        if suppressed(lines, h.line, h.code):
            continue
        out.append(h)
    for i, ln in enumerate(lines, 1):
        if bare_suppression(lines, i):
            out.append(Hazard("H9", path, i,
                              "`# hazard-ok` with no reason -- an unexplained suppression "
                              "is how a gate goes quiet. State why it is safe"))
    return out


# ------------------------------------------------------------------ positive controls
# One planted defect per check.  If a check stops firing on its own control, the scan is
# not allowed to report "clean" -- see docs/testing_strategy.md 3b rule 1.
CONTROLS = {
    "H1": ("ctl_h1.py", 'import pathlib\n'
                        'p = pathlib.Path("selfhost/CodeGen.zbr")\n'
                        'p.write_text("x", encoding="utf-8")\n'),
    "H1open": ("ctl_h1open.py", 'f = open("selfhost/Parser.zbr", "w")\n'
                                'f.write("x")\n'),
    "H2": ("ctl_h2.py", 'import subprocess\n'
                        'subprocess.run(["bash", "tools/gates.sh"])\n'),
    "H3": ("ctl_h3.py", 'import hashlib\n'
                        'def fingerprint(out, rc):\n'
                        '    h = hashlib.sha1()\n'
                        '    h.update((out if "M" in out else "<FAIL>").encode())\n'
                        '    return h.hexdigest()\n'),
    "H4": ("ctl_h4.py", 'MARKER = "// Generated by the Zebra compiler."\n'),
    "H5": ("ctl_h5.sh", 'git checkout -- .\n'),
    "H6": ("ctl_h6.py", 'REPO = 1\nwt = 2\nrel = "a.zbr"\n'
                        'a = REPO / rel\nb = wt / rel\n'),
    "H9": ("ctl_h9.py", 'import pathlib  # hazard-ok\n'),
    "H10": ("ctl_h10.sh", 'bash gates.sh | tail -5\nrc=$?\n'),
    "H11": ("ctl_h11.sh", 'comm -23 a.txt b.txt\n'),
    "H11subst": ("ctl_h11s.sh", 'x="$(comm -23 a.txt b.txt)"\n'),
    "H12": ("ctl_h12.sh", 'BS_PRE=/tmp/bs-pre\nrm -rf "$BS_PRE"\n'),
    "H13": ("ctl_h13.sh", 'smoke_tc_fail t.zbr "has no field named `z`"\n'),
    "H14": ("ctl_h14.sh", 'ZEBRA="$REPO/' + _COMPILER_PATH + '.exe"\n"$ZEBRA" t.zbr\n' + _ZIG_BUILD + '-exe x.zig\n'),
    "H14py": ("ctl_h14.py", 'import os, subprocess\nZEBRA = os.path.join(ROOT, "zig' + '-out", "bin", "zebra" + ".exe")\n'),
    "H14pyzig": ("ctl_h14z.py", 'import subprocess\nsubprocess.run(["zig", "env"])\n'),
    "H15": ("ctl_h15.sh", 'ZIG=/c/Users/x/.zvm/bin/zig.exe\n'),
    "H15py": ("ctl_h15.py", "ZIG = os.environ.get('ZIG', r'C:\\Users\\x\\.zvm\\bin\\zig.exe')\n"),
    # the 2026-12-08 smoke shape, on two lines and on one
    "H16": ("ctl_h16.sh", 'set -euo pipefail\ngot=$(timeout 60 "$ZEBRA" t.zbr 2>&1)\nrc=$?\n'),
    "H16same": ("ctl_h16s.sh", 'set -e\nout=$(false); rc=$?\n'),
    # the 2026-12-11 gates.sh matcher, and smoke's negated leak check
    "H17": ("ctl_h17.sh", 'set -uo pipefail\nif echo "$out" | grep -qF "$expect"; then ok=1; fi\n'),
    "H17neg": ("ctl_h17n.sh", 'set -euo pipefail\n! printf \'%s\' "$got" | grep -q "\\.zig:"\n'),
}


def selftest(verbose=False):
    """Returns the set of codes that FAILED to fire on their own planted defect."""
    dead = set()
    for code, (name, src) in CONTROLS.items():
        fired = {h.code for h in scan_text(name, src)}
        # Some controls exercise a distinct ARM of a check and share its code.
        want = re.match(r"H\d+", code).group(0)   # `H3open`, `H14py`: an arm of a check shares its code
        if want not in fired:
            dead.add(code)
        if verbose:
            mark = "ok  " if code not in dead else "DEAD"
            print(f"  [{mark}] {code} control -> fired {sorted(fired) or 'nothing'}")
    # The other direction, for a check whose likely failure is a FALSE POSITIVE: a clean input
    # must stay clean, or a too-wide pattern gets "fixed" by suppressing it everywhere.
    for code, name, src in CLEAN_CONTROLS:
        fired = {h.code for h in scan_text(name, src)}
        if code in fired:
            dead.add(code + "-clean:" + name)
        if verbose:
            mark = "ok  " if code not in fired else "DEAD"
            print(f"  [{mark}] {code} clean control {name} -> fired {sorted(fired) or 'nothing'}")
    return dead


CLEAN_CONTROLS = [
    # the word inside a quoted string is data (BUG-761's smoke line and v_check row)
    ("H11", "ctl_h11_string.sh", 'smoke_run t.zbr "join  100 4999930000"\ngrep -qxF \'join  100\' f.txt\n'),
    # the planted H14 lines, with the pin sourced first
    ("H14", "ctl_h14_pinned.sh",
     'source "$REPO/tools/zig_toolchain.sh"\nZEBRA="$REPO/' + _COMPILER_PATH + '.exe"\n"$ZEBRA" t.zbr\n' + _ZIG_BUILD + '-exe x.zig\n'),
    # the spelling zig_toolchain.sh's own header documents (a space inside the $(...)):
    # the first version of this check read it as unpinned and flagged full_sweep.sh
    ("H14", "ctl_h14_dirname.sh",
     'source "$(dirname "${BASH_SOURCE[0]}")/zig_toolchain.sh"\n' + _ZIG_BUILD + '-exe x.zig\n'),
    # unpinned, but zig is only named in comments -- it runs nothing
    ("H14", "ctl_h14_comment.sh", '# rebuild first: ' + _ZIG_BUILD + '\necho ok  # ' + _COMPILER_PATH + '.exe is not run here\n'),
    # Python, pinned by importing zig_pin
    ("H14", "ctl_h14_pinned.py",
     'import zig_pin\nzig_pin.apply()\nZEBRA = REPO / "zig' + '-out" / "bin" / "zebra" + ".exe"\nsubprocess.run(["zig", "env"])\n'),
    # the PIN's own directory (~/.zvm/<version>) and a comment naming the shared default are fine
    ("H15", "ctl_h15_clean.sh", 'D="$HOME/.zvm/$ZIG_PIN"   # never the shared ~/.zvm/bin default\n'),
    # the fixed form, and the same capture in a script without errexit (correct there)
    ("H16", "ctl_h16_fixed.sh", 'set -euo pipefail\nrc=0; got=$(false) || rc=$?\n'),
    ("H16", "ctl_h16_noerrexit.sh", 'got=$(false)\nrc=$?\n'),
    # a capture followed by an unrelated line, and `set -x` (no e) is not errexit
    ("H16", "ctl_h16_unrelated.sh", 'set -eu\nv=$(zig version)\necho "$v"\n'),
    ("H16", "ctl_h16_setx.sh", 'set -x\ngot=$(false)\nrc=$?\n'),
    # the fixed forms; the same pipe with no pipefail (status is grep's alone); a comment
    ("H17", "ctl_h17_fixed.sh", 'set -uo pipefail\ngrep -qF "$expect" <<<"$out" && ok=1\n[[ $out == *x* ]]\n'),
    ("H17", "ctl_h17_nopipefail.sh", 'set -eu\nif echo "$out" | grep -qF x; then :; fi\n'),
    ("H17", "ctl_h17_comment.sh", 'set -o pipefail\n# was: echo "$out" | grep -qF "$expect"\n'),
]


def main():
    argv = sys.argv[1:]
    if "--selftest" in argv:
        print("hazard_lint self-test (each check against its own planted defect):")
        dead = selftest(verbose=True)
        if dead:
            print(f"\n[hazard-lint] SELF-TEST FAILED: {sorted(dead)} did not fire")
            return 2
        print(f"\n[hazard-lint] self-test OK: {len(CONTROLS)} controls all fired")
        return 0

    dead = selftest()
    if dead:
        print(f"[hazard-lint] REFUSING TO REPORT: checks {sorted(dead)} no longer fire on "
              f"their own controls. A scan now would look clean because the checker is "
              f"broken, not because the tree is. Run --selftest.")
        return 2

    if "--rev" in argv:
        # Falsifiable historical control: lint a past revision of the tooling and show
        # what this checker would have said on the day the bug shipped.
        import subprocess
        rev = argv[argv.index("--rev") + 1]
        paths = [a for a in argv if not a.startswith("-") and a != rev] or \
                ["tools/mutation_check.py"]
        total = 0
        for rel in paths:
            try:
                src = subprocess.run(["git", "show", f"{rev}:{rel}"], cwd=str(REPO),
                                     capture_output=True, check=True).stdout.decode(
                                         "utf-8", "replace")
            except subprocess.CalledProcessError:
                print(f"{rel}: not present at {rev}")
                continue
            hits = scan_text(f"{rev}:{rel}", src)
            for h in hits:
                print(h)
            total += len(hits)
        print(f"\n[hazard-lint] {total} hazard(s) at revision {rev}")
        return 0

    pats = [a for a in argv if not a.startswith("-")]
    files = []
    for pat in (pats or SCAN_GLOBS):
        files.extend(sorted(REPO.glob(pat)))

    hits = []
    for f in files:
        if f.name == "hazard_lint.py":
            continue           # the controls above are deliberate known-bad text
        try:
            text = f.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        hits.extend(scan_text(f.relative_to(REPO).as_posix(), text))

    for h in sorted(hits, key=lambda h: (h.code, h.path, h.line)):
        print(h)
    print(f"\n[hazard-lint] {len(hits)} hazard(s) across {len(files)} file(s); "
          f"{len(CONTROLS)} controls fired")
    return 1 if hits else 0


if __name__ == "__main__":
    sys.exit(main())
