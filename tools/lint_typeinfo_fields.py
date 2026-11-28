"""lint_typeinfo_fields.py -- THE DUAL-VERSION REFLECTION LINT: a `@typeInfo` field the two
pinned Zigs spell differently must be read through a guarded branch.

WHY (BUG-808, 2026-11-18). Zig 0.17 replaced `@typeInfo(T).@"struct".fields` with
`field_names` / `field_types` (and an enum's `fields` with `field_values`, a fn's `params`
with `param_types`). The runtime is dual-version, so every such read sits in an
`if (@hasField(@TypeOf(info), "field_names")) ... else ...` branch, or goes through the
helpers that do (`_zbr_field_names`, `_zbr_field_types`, `_zbr_fn_info_arity`,
`_zbr_fn_info_param`, `_zbr_enum_ord`). `_zbr_val_eql`'s struct branch did not. It read
`info.fields` bare and failed to compile under 0.17, and nothing saw it because the code is
generic: Zig analyses it only when a program instantiates it, and no fixture did
(cross-sema's declaration leg instantiates the non-generic helpers only).

THE RULE. In selfhost/stdlib_preamble.zig and the GUI sections, a line that reads `.fields`
or `.params` (comments stripped, not a struct-init `.params = ...`) must be in a function
that also tests `@hasField(..., "field_names" | "field_types" | "field_values" |
"param_types")`. It is checked per FUNCTION, not per branch: one guarded read lets an
unguarded read in the same function through. That is the price of not parsing Zig. A
finding names the line; to accept one deliberately, end the line with
`// typeinfo-ok: <reason>` (a reason is required).

COST. Nothing at run time or in a program's compile time: the rule only asks that a read go
through code the runtime already has, and those helpers are `comptime`. The lint itself
scans about 13,000 lines in about 20 ms (measured 2026-11-28; ~170 ms wall with Python's
start-up).

CONTROLS, run before every scan:
- a planted unguarded read must be found;
- a guarded read must not be;
- a struct-init `.params = x` must not be;
- an accepted line must not be, and one accepted without a reason must be.
It refuses (exit 2) if a control stops discriminating, or if the runtime has no guarded read
at all, which would mean the guard pattern had stopped matching.
Red-checked with the real attacker: the preamble at 96230ae (before BUG-808's fix) is
reported at `_zbr_val_eql`'s `inline for (info.fields) |f|`.

    python tools/lint_typeinfo_fields.py        # 0 = clean, 1 = findings, 2 = refused
"""
import pathlib
import re
import sys

REPO = pathlib.Path(__file__).resolve().parent.parent
FILES = ["selfhost/stdlib_preamble.zig", "selfhost/gui_libui_ng_section.zig",
         "selfhost/gui_tui_section.zig"]

FN = re.compile(r"^\s*(pub\s+)?(inline\s+)?fn\s+(\w+)")
USE = re.compile(r"\.(fields|params)\b(?!\s*=[^=])")
GUARD = re.compile(r'@hasField\(.*?"(field_names|field_types|field_values|param_types)"')
OK = re.compile(r"//\s*typeinfo-ok:\s*(\S.*)?$")


def scan(text):
    """Return (findings, guarded_reads): findings are (line_no, fn_name, text)."""
    lines = text.split("\n")
    starts = [(i, m.group(3)) for i, l in enumerate(lines) if (m := FN.match(l))]
    spans = [(0, None)] + starts + [(len(lines), None)]
    findings, guarded = [], 0
    for k in range(len(spans) - 1):
        a, name = spans[k]
        b = spans[k + 1][0]
        is_guarded = bool(GUARD.search("\n".join(lines[a:b])))
        for j in range(a, b):
            raw = lines[j]
            code = raw.split("//")[0]
            if not USE.search(code):
                continue
            ok = OK.search(raw)
            if ok and ok.group(1):
                continue
            if is_guarded and not ok:
                guarded += 1
                continue
            findings.append((j + 1, name, raw.strip()))
    return findings, guarded


def controls():
    bad = 'pub fn f(comptime T: type) usize {\n    return @typeInfo(T).@"struct".fields.len;\n}\n'
    good = ('pub fn g(comptime T: type) usize {\n    const info = @typeInfo(T).@"struct";\n'
            '    if (@hasField(@TypeOf(info), "field_names")) return info.field_names.len;\n'
            '    return info.fields.len;\n}\n')
    init = 'pub fn h() void {\n    x(.{ .params = P.default });\n}\n'
    accepted = 'pub fn k(comptime T: type) usize {\n    return @typeInfo(T).@"struct".fields.len; // typeinfo-ok: 0.16-only path\n}\n'
    no_reason = 'pub fn m(comptime T: type) usize {\n    return @typeInfo(T).@"struct".fields.len; // typeinfo-ok:\n}\n'
    checks = [
        ("planted unguarded read is found", len(scan(bad)[0]) == 1),
        ("guarded read is not flagged", scan(good)[0] == [] and scan(good)[1] == 1),
        ("struct-init .params = is not flagged", scan(init)[0] == []),
        ("accepted line with a reason is not flagged", scan(accepted)[0] == []),
        ("accepted line WITHOUT a reason is flagged", len(scan(no_reason)[0]) == 1),
    ]
    failed = [n for n, ok in checks if not ok]
    return len(checks), failed


def main():
    n, failed = controls()
    if failed:
        print(f"[typeinfo-fields] REFUSED: control(s) stopped discriminating: {failed}")
        return 2
    total_lines, total_guarded, findings = 0, 0, []
    for rel in FILES:
        p = REPO / rel
        if not p.exists():
            print(f"[typeinfo-fields] REFUSED: cannot read {rel}")
            return 2
        text = p.read_text(encoding="utf-8")
        total_lines += text.count("\n")
        f, g = scan(text)
        total_guarded += g
        findings += [(rel,) + x for x in f]
    if total_guarded == 0:
        print("[typeinfo-fields] REFUSED: no guarded @typeInfo read found anywhere -- "
              "the guard pattern has stopped matching, so every finding would be noise")
        return 2
    for rel, ln, name, txt in findings:
        print(f"  {rel}:{ln}: in `{name}`: `{txt}` reads a field Zig 0.16 and 0.17 spell "
              f"differently, outside an @hasField branch -- use _zbr_field_names / "
              f"_zbr_field_types / _zbr_fn_info_* or branch on @hasField")
    print(f"[typeinfo-fields] {len(FILES)} files, {total_lines} lines, {total_guarded} guarded "
          f"read(s), {n} controls fired; {len(findings)} unguarded")
    return 1 if findings else 0


if __name__ == "__main__":
    sys.exit(main())
