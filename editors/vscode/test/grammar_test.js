// Tokenizes test/sample.zbr with the extension's own grammar through a real TextMate engine
// (vscode-textmate + vscode-oniguruma, what VS Code itself uses) and checks the scope of chosen
// tokens. tools/vscode_grammar_check.py compares the grammar's WORD LISTS with the compiler; it
// cannot see whether a rule's regex tokenizes right (a string that never closes, interpolation
// inside a raw string, a retired word still coloured through some other rule). This can.
//
// Every expectation names a line, the text to look at (its first occurrence on that line, or the
// Nth with `nth`), scopes it must HAVE and scopes it must LACK. An engine that loaded nothing
// tokenizes every line as plain `source.zebra`, so every `has` fails: the test cannot pass on
// silence. Run: `npm run test:grammar` in editors/vscode.
"use strict";
const fs = require("fs");
const path = require("path");
const vsctm = require("vscode-textmate");
const oniguruma = require("vscode-oniguruma");

const root = path.join(__dirname, "..");
const grammarPath = path.join(root, "syntaxes", "zebra.tmLanguage.json");
const samplePath = path.join(__dirname, "sample.zbr");

const EXPECT = [
  { line: 1, text: "#", has: ["comment.line"] },
  { line: 1, text: "yield", has: ["comment.line"], lacks: ["keyword"] },
  { line: 2, text: "def", has: ["storage.type.function"] },
  { line: 2, text: "gen", has: ["entity.name.function"] },
  { line: 2, text: "int", has: ["storage.type.primitive"] },
  // `from` was a keyword until it was freed; it is an ordinary name now
  { line: 3, text: "from", lacks: ["keyword", "storage", "constant"] },
  { line: 4, text: "${", has: ["string.quoted.double", "punctuation.section.interpolation.begin"] },
  { line: 4, text: "n}", has: ["meta.interpolation"] },
  // a raw string has no interpolation and no escapes
  { line: 5, text: "${x}", has: ["string.quoted.double.raw"], lacks: ["meta.interpolation"] },
  { line: 5, text: "\\d", has: ["string.quoted.double.raw"], lacks: ["constant.character.escape"] },
  // a triple-quoted string holds plain double quotes and still interpolates
  { line: 6, text: "hi", has: ["string.quoted.triple"] },
  { line: 6, text: "${", has: ["string.quoted.triple", "meta.interpolation"] },
  // the string ends at its closing """: what follows on the next line is code again
  { line: 7, text: "var", has: ["keyword.other"] },
  { line: 7, text: "${kept}", has: ["string.quoted.double.nosub"], lacks: ["meta.interpolation"] },
  { line: 8, text: "c'x'", has: ["constant.character"] },
  { line: 9, text: "${", has: ["string.quoted.double.zig", "meta.interpolation"] },
  { line: 10, text: "for", has: ["keyword.control"] },
  { line: 10, text: "in", has: ["keyword.control"] },
  { line: 11, text: "yield", has: ["keyword.control"] },
  { line: 12, text: "from", lacks: ["keyword"] },
];

function nthIndex(hay, needle, nth) {
  let at = -1;
  for (let i = 0; i <= (nth || 0); i++) {
    at = hay.indexOf(needle, at + 1);
    if (at < 0) return -1;
  }
  return at;
}

async function main() {
  const wasm = fs.readFileSync(require.resolve("vscode-oniguruma/release/onig.wasm")).buffer;
  await oniguruma.loadWASM(wasm);
  const registry = new vsctm.Registry({
    onigLib: Promise.resolve({
      createOnigScanner: (sources) => new oniguruma.OnigScanner(sources),
      createOnigString: (s) => new oniguruma.OnigString(s),
    }),
    loadGrammar: async (scopeName) =>
      scopeName === "source.zebra"
        ? vsctm.parseRawGrammar(fs.readFileSync(grammarPath, "utf8"), grammarPath)
        : null,
  });
  const grammar = await registry.loadGrammar("source.zebra");
  if (!grammar) {
    console.log("grammar test: REFUSING -- the grammar did not load");
    process.exit(2);
  }
  const lines = fs.readFileSync(samplePath, "utf8").replace(/\r\n/g, "\n").split("\n");
  const tokens = [];
  let stack = vsctm.INITIAL;
  for (const ln of lines) {
    const r = grammar.tokenizeLine(ln, stack);
    tokens.push(r.tokens);
    stack = r.ruleStack;
  }
  let failed = 0;
  for (const e of EXPECT) {
    const ln = lines[e.line - 1];
    const at = ln === undefined ? -1 : nthIndex(ln, e.text, e.nth);
    if (at < 0) {
      console.log(`  FAIL line ${e.line}: \`${e.text}\` is not in the sample -- the sample and the test disagree`);
      failed++;
      continue;
    }
    const tok = tokens[e.line - 1].find((t) => t.startIndex <= at && at < t.endIndex);
    const scopes = tok ? tok.scopes.join(" ") : "";
    const missing = (e.has || []).filter((s) => !scopes.includes(s));
    const present = (e.lacks || []).filter((s) => scopes.includes(s));
    if (missing.length || present.length) {
      failed++;
      console.log(`  FAIL line ${e.line} \`${e.text}\`: scopes [${scopes}]` +
        (missing.length ? ` lack ${missing.join(", ")}` : "") +
        (present.length ? ` but have ${present.join(", ")}` : ""));
    }
  }
  if (failed) {
    console.log(`grammar test: ${failed} of ${EXPECT.length} FAILED`);
    process.exit(1);
  }
  console.log(`grammar test: PASS -- ${EXPECT.length} token expectations over ${lines.length} lines`);
}

main().catch((err) => {
  console.log(`grammar test: REFUSING -- ${err && err.stack ? err.stack : err}`);
  process.exit(2);
});
