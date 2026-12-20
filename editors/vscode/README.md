# Zebra for VS Code

Language support for [Zebra](https://github.com/torial/zebra-language) (`.zbr`) files. The
extension is a thin client: everything except syntax colouring comes from the compiler's built-in
language server, `zebra lsp`, so the editor follows the compiler you have installed.

- **Diagnostics** as you type: the compiler's own front end (parse, resolve, type check) on the
  buffer. They are the errors `zebra -c` reports.
- **Hover**: the signature of the symbol under the cursor.
- **Go to definition** (F12), **find references** (Shift+F12) and **rename** (F2). These follow
  `use` into the modules your file imports, and the modules that import it, read from disk even
  when they are not open.
- **Completion**: keywords and the program's declarations; after `.`, the receiver's members.
- **Signature help** while typing a call.
- **Outline and breadcrumbs** from the document's declarations.
- **Formatting** with `zebra fmt` (turn on `editor.formatOnSave` to format on save).
- **Syntax colouring** for the language's keywords, types, numbers, comments and string forms
  (`"..."` with `${...}`, `"""..."""`, raw `r"..."`, `ns"..."`, `zig"..."`, char literals `c'x'`).
- Comment toggling, bracket matching, indentation after a block opener.

## Install

1. Install Zebra itself (see the [install instructions](https://github.com/torial/zebra-language#installing)),
   so that `zebra --version` works in a new terminal.
2. Download `zebra-vscode-<version>.vsix` from the same
   [release](https://github.com/torial/zebra-language/releases/latest) as your compiler.
3. In VS Code: **Extensions** view, `...` menu, **Install from VSIX...**, and pick the file.
   Or from a terminal: `code --install-extension zebra-vscode-<version>.vsix`.

Open a `.zbr` file. If the status bar or the **Output** panel (**Zebra Language Server**) says the
server could not start, VS Code could not find `zebra`; set its path (below).

## Settings

| setting | default | meaning |
|---|---|---|
| `zebra.serverPath` | `zebra` | The `zebra` executable. Set an absolute path when it is not on `PATH`, e.g. a local build: `C:/Projects/zebra-language/zig-out/bin/zebra.exe`. |
| `zebra.modulePath` | (empty) | The directory your build passes as `--module-path` (for example `zbra`). The server resolves a `use` of a module there as `zebra -c --module-path` does; without it, such a `use` is reported as `module not found`. A relative path is taken from the first workspace folder. |
| `zebra.trace.server` | `off` | `messages` or `verbose` logs the JSON-RPC traffic to **Output, Zebra Language Server**. |

## Debugging

The extension does not start debug sessions yet. `zebra debug` is a debug adapter that maps
breakpoints and stack frames between your `.zbr` and the generated code; until the extension
registers it, see [docs/DEBUGGING.md](https://github.com/torial/zebra-language/blob/main/docs/DEBUGGING.md)
for the CodeLLDB route.

## Limits

- Hover, completion and definition resolve names by declaration, not by full scope analysis:
  a local that shadows a declaration is not told apart from it.
- Completion after `.` knows the receiver's type when it is written down (an annotation, a
  constructor call, `this`); a receiver whose type is only inferred from an expression gets no
  member list.
- `zebra fmt` normalises whitespace (tabs, trailing spaces, runs of spaces between tokens) and
  leaves strings and comments byte for byte. It does not re-indent.

## Working on the extension

From `editors/vscode/` (Node.js 20 or later):

```
npm ci                    # the client library and the test/packaging tools, from the lockfile
npm run test:grammar      # tokenize test/sample.zbr with the grammar through a real TextMate engine
npm run package           # build zebra-language-<version>.vsix
```

Press **F5** with this folder open to start an Extension Development Host with the extension
loaded. `python tools/vscode_grammar_check.py` (from the repository root; also a STATIC gate)
checks that the grammar colours exactly the compiler's keywords. The `vscode-extension` CI
workflow runs both checks and the packaging on every push, and a release attaches the `.vsix` it
built.

- `extension.js` starts a `vscode-languageclient` client that runs `zebra lsp` over stdio.
- `syntaxes/zebra.tmLanguage.json` is the TextMate grammar; `language-configuration.json` holds
  comments, brackets and indentation rules.
- The server lives in the compiler (`selfhost/main.zbr`); its protocol is tested by the
  `lsp-smoke` and `lsp-workspace` gates.
