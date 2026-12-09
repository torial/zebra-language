#!/usr/bin/env python3
"""THE VS CODE GRAMMAR GATE (static, no build): the extension's TextMate grammar colours exactly
the compiler's keywords.

RECEIPT (2026-12-08): editors/vscode/syntaxes/zebra.tmLanguage.json had not moved since 2026-07-11.
It did not colour `yield` or `filter`, and coloured 25 words as keywords that are not -- removed
features (`aspect`, `weaves`, `lock`, `trace`, `expect`), retired keywords (`arena`, `guard`,
`readonly`, `abstract`, `vari`, the `assert_*` four, `same`, `has`, `protected`, `internal`), the
removed `String` alias, Python's `elif`, and words freed as identifiers (`defer`, `errdefer`,
`error`, `from`), so a variable named `from` was painted as a keyword. Nothing compared the
grammar with the compiler; this does.

ORACLE: tools/zbr_vocab.py's vocabulary() -- the keyword set read from the compiler's own sources,
the same one surface-freeze and keyword-coverage use. A grammar word that is not a keyword must be
in NOT_KEYWORDS below, with its reason.

Checks:
  1. every compiler keyword appears in a word list of the grammar (missing = uncoloured);
  2. every word in a grammar word list is a keyword or in NOT_KEYWORDS (stale = a retired word);
  3. every word in language-configuration.json's indentation rules is a keyword.

CANNOT SEE: whether a rule's regex tokenizes correctly (strings, interpolation, nesting) -- the
extension's own test (editors/vscode/test/grammar_test.js, run by the vscode-extension CI
workflow) drives a real TextMate engine for that.
"""
import json
import os
import re
import sys

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(REPO, "tools"))
import zbr_vocab  # noqa: E402

GRAMMAR = os.path.join(REPO, "editors", "vscode", "syntaxes", "zebra.tmLanguage.json")
LANGCONF = os.path.join(REPO, "editors", "vscode", "language-configuration.json")

# Coloured on purpose although the compiler does not reserve them.
NOT_KEYWORDS = {
    "str": "the string type; a type name, not a reserved word",
    "byte": "the byte type (u8)",
    "void": "the empty return type (`def f(): void`)",
}

# `\b(a|b|c)\b` or `\b(a|b)\s+...`: a plain alternation of words directly after \b.
WORDS = re.compile(r"\\b\(([A-Za-z_][A-Za-z0-9_|]*)\)")
FLOOR = 60  # the grammar carries ~70 words; fewer means the extraction stopped matching


def grammar_words(obj):
    out = set()
    if isinstance(obj, dict):
        for k, v in obj.items():
            if k == "match" and isinstance(v, str):
                for grp in WORDS.findall(v):
                    out.update(w for w in grp.split("|") if w)
            else:
                out |= grammar_words(v)
    elif isinstance(obj, list):
        for x in obj:
            out |= grammar_words(x)
    return out


def indent_words(conf):
    out = set()
    for pat in (conf.get("indentationRules") or {}).values():
        for grp in re.findall(r"\(([A-Za-z_][A-Za-z0-9_|]*)\)", pat):
            out.update(w for w in grp.split("|") if w)
    return out


def findings(gwords, iwords, keywords):
    out = []
    for kw in sorted(keywords - gwords):
        out.append(f"keyword `{kw}` is not coloured: add it to a word list in the grammar")
    for w in sorted(gwords - keywords - set(NOT_KEYWORDS)):
        out.append(f"`{w}` is coloured as a keyword but the compiler does not reserve it: remove it "
                   f"(or add it to NOT_KEYWORDS with a reason)")
    for w in sorted(iwords - keywords):
        out.append(f"`{w}` in language-configuration.json's indentation rules is not a keyword")
    return out


def selftest():
    """Both directions on synthetic input; False if the checker stopped discriminating."""
    kws = {"if", "yield", "def"}
    g_ok = {"match": "\\b(if|yield)\\b", "x": [{"match": "\\b(def)\\s+(\\w+)"}, {"match": "\\b(str)\\b"}]}
    g_missing = {"match": "\\b(if)\\b", "y": {"match": "\\b(def)\\b"}}
    g_stale = {"match": "\\b(if|yield|def|aspect)\\b"}
    ok = findings(grammar_words(g_ok), {"if"}, kws) == []
    miss = any("`yield` is not coloured" in f for f in findings(grammar_words(g_missing), set(), kws))
    stale = any("`aspect` is coloured" in f for f in findings(grammar_words(g_stale), set(), kws))
    ind = any("`elif`" in f for f in findings(grammar_words(g_ok), {"elif"}, kws))
    return ok and miss and stale and ind


def main():
    if not selftest():
        print("[vscode-grammar] REFUSING: the self-test stopped discriminating "
              "(a planted missing / stale / indentation word was not reported, or a clean grammar was)")
        return 2
    keywords = set(zbr_vocab.vocabulary())
    with open(GRAMMAR, encoding="utf-8") as f:
        gwords = grammar_words(json.load(f))
    with open(LANGCONF, encoding="utf-8") as f:
        iwords = indent_words(json.load(f))
    if len(gwords) < FLOOR:
        print(f"[vscode-grammar] REFUSING: extracted only {len(gwords)} word(s) from the grammar "
              f"(floor {FLOOR}) -- the extraction pattern stopped matching")
        return 2
    found = findings(gwords, iwords, keywords)
    for f in found:
        print("  " + f)
    if found:
        print(f"[vscode-grammar] {len(found)} finding(s): {len(keywords)} compiler keywords, "
              f"{len(gwords)} grammar words")
        return 1
    print(f"[vscode-grammar] CLEAN: {len(keywords)} compiler keywords all coloured, {len(gwords)} grammar "
          f"words ({len(NOT_KEYWORDS)} non-keyword types), {len(iwords)} indentation words")
    return 0


if __name__ == "__main__":
    sys.exit(main())
