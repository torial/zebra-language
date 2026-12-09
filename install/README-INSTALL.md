# Installing Zebra

A release is one folder: the `zebra` compiler, the Zig toolchain it was built and tested
with (`zig/`), the language guide (`QUICKSTART.md`), and `examples/`. Nothing else is
required -- Zebra compiles your program to Zig and builds it with the bundled `zig`.

## Windows

```powershell
irm https://raw.githubusercontent.com/torial/zebra-language/main/install/install.ps1 | iex
```

Installs to `%USERPROFILE%\.zebra\current` and adds it to your user PATH. Open a new
terminal, then:

```
zebra --version
zebra examples\hello.zbr
```

## Linux and macOS

```sh
curl -fsSL https://raw.githubusercontent.com/torial/zebra-language/main/install/install.sh | sh
```

Installs to `~/.zebra/current` and prints the `export PATH=...` line to add to your shell
profile. macOS (Apple Silicon) is a first-class platform since 0.9.0-rc2: the release
workflow builds it, smokes it, and refuses to publish if that leg is red.

## Editor support (VS Code)

Each release also carries the VS Code extension, `zebra-vscode-<version>.vsix`: syntax
colouring, plus diagnostics, hover, go-to-definition, references, rename, completion and
formatting from the compiler's own language server (`zebra lsp`). With Zebra installed as
above, download the `.vsix` from the
[latest release](https://github.com/torial/zebra-language/releases/latest), then in VS Code:
**Extensions** view, `...` menu, **Install from VSIX...**. Or from a terminal:

```
code --install-extension zebra-vscode-<version>.vsix
```

It runs the `zebra` on your PATH; to point it elsewhere, and for what it does not do yet, see
[editors/vscode/README.md](https://github.com/torial/zebra-language/blob/main/editors/vscode/README.md).

## Updating

```
zebra up            # download the latest release, verify its SHA-256, swap it in
zebra up --check    # just say whether a newer release exists
zebra up --to 0.9.0-rc2_zig0.16   # a specific version
```

`up` manages the layout the installers create (`~/.zebra/current`); the replaced
version is kept once as `~/.zebra/previous`, so a bad update is one rename away from
undone. On Windows the swap happens the moment `zebra` exits (a running executable pins
its folder), so open a new terminal afterwards. A source build (`zig-out/bin`) is refused
by name: `git pull && zig build` is its update. Needs `tar` on PATH (Windows 10 1803+
ships one).

## Manual

Download the archive for your platform from the Releases page, unpack it anywhere, and
put that folder on your PATH. `zebra` finds the bundled Zig by looking for `zig/` next
to itself; to use a different Zig, set `ZEBRA_ZIG=/path/to/zig`.

## From source

Zig 0.17 on PATH (the version in `.zig-version`), then `git clone https://github.com/torial/zebra-language && cd
zebra-language && zig build`. The compiler is `zig-out/bin/zebra` (`.exe` on Windows).
`docs/LINUX_BUILD.md` has the container recipe.
