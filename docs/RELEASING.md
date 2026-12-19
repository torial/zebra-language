<!-- doc-status: live -->
# Cutting a release

Written 2026-09-10 for the first public release, `0.9.0_zig0.16` (public 0.9 = internal
1.0; the suffix names the Zig the binary was built and tested with -- see `docs/README.md`).

## The pieces

| what | where |
|---|---|
| the version, ONE place | `_zbr_version` in `selfhost/stdlib_preamble.zig`; `zebra --version` prints it |
| the tag convention | `v<version>_zig<zig major.minor>` -- `_zig0.17` since the Zig 0.17 move (2026-10-03; releases before it are `_zig0.16`), e.g. `v0.9.0_zig0.17`; the workflow refuses a mismatch or a `-dev` version. A test build is a semver PRE-RELEASE, `v0.9.0-rc1_zig0.16` (`_zbr_version = "0.9.0-rc1"`), which sorts BEFORE `0.9.0` -- not `0.89`, which sorts AFTER it (89 > 9) |
| the workflow | `.github/workflows/release.yml` -- on a `v*` tag: Windows, Linux, macOS (experimental) builds, each with the pinned Zig bundled, smoke-tested, zipped, attached to the GitHub release with the VS Code extension (`zebra-vscode-<version>.vsix`, built by `vscode-extension.yml`) and `SHA256SUMS.txt` covering all of them. The v0.9.0 `.vsix` predates this job and was built by dispatching `vscode-extension.yml` with `version=0.9.0`, then attached by hand (2026-12-09) |
| how the binary finds Zig | `zigExe()` in `selfhost/main.zbr`: `$ZEBRA_ZIG`, then `<exe dir>/zig/zig`, then PATH. A `ZEBRA_ZIG` path that does not exist is refused naming the variable (exit 2, BUG-724); a bare name is a PATH lookup |
| installers | `install/install.sh`, `install/install.ps1`, `install/README-INSTALL.md` (shipped in the archive as `INSTALL.md`) |

## Checklist

1. `--daily` green on the commit you will tag (Windows: `bash tools/gates.sh --daily`;
   the container cannot run the git-dependent static gates -- they need the real tree).
2. Bump `_zbr_version` from `x.y.z-dev` to `x.y.z`; regenerate (`bash tools/rebuild.sh`,
   the preamble is embedded); commit "release: x.y.z". If the version leaves its
   major.minor line (0.9.1 was cut from a `1.0.0-dev` main), also move the caret, tilde and
   exact pins in `test/build_requires_test.zbr` to the new line: they are pinned to the
   current line on purpose, and smoke and full_sweep both fail on them otherwise (both did
   on 0.9.1's first gate run). Move them back with step 6.
3. `CHANGELOG.md`: a section for the version.
4. Tag: `git tag v0.9.0_zig0.17 && git push origin main --tags`. The workflow runs; the
   first job fails fast if the tag and `_zbr_version` disagree.
5. When the release page has the three archives: on a clean machine (or a fresh user),
   run the installer for your platform and `zebra examples/hello.zbr`. That is the
   release test; nothing in CI stands in for it.
6. Bump `_zbr_version` to the next `-dev` and commit.

**If the release workflow fails for a reason outside the tagged sources** (a runner image
change, a network fetch), fix the workflow on main and re-run it for the SAME tag:
`gh workflow run release.yml --ref main -f tag=v0.9.1_zig0.17`. That builds the tag's
sources with main's workflow file. Never move a pushed tag. A tag-push run always uses the
workflow at the tagged commit, so re-running the failed run cannot pick up the fix.
Receipt: 0.9.1's first Windows job died on `unzip: command not found` (windows-2025-vs2026
no longer ships it), 2026-12-19.

## Known gaps on 2026-09-10

- ~~No LICENSE file in the repo.~~ **MIT, added 2026-09-10 (Sean's call)**; `LICENSE` is
  copied into every release zip.
- The Zig checksums for all three platforms are pinned in `release.yml` (the 0.17.1
  values from `ziglang.org/download/index.json`, read 2026-11-05; Windows
  `b03f477a…`, Linux `3581863e…`, macOS-aarch64 `75f1bc7a…`). A new platform may
  start as `sha: index` (verified against the index at run time) until its value has
  been seen once; then pin it. Bumping the Zig version means re-pinning all three.
- macOS has never built Zebra; its job is `continue-on-error` until a smoke is green there.
- `winget` / `scoop` / Homebrew manifests are an hour each once the first release exists;
  not started.
- The `zebra-bootstrap` binary shipped in rc1/rc2 because `zig-out/bin` is copied whole.
  Gone from the build since 2026-09-16 (docs/design/bootstrap_sunset.md Step 3), so the
  next release's archive is `zebra[.exe]`, the preamble + GUI sections, and sqlite3.c.
