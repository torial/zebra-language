<!-- doc-status: live -->
# Security policy

## Reporting a vulnerability

Please do not report security problems in public issues. Use GitHub's private vulnerability
reporting instead: open the repository's **Security** tab and choose **Report a vulnerability**
(https://github.com/torial/zebra-language/security/advisories/new). Only the maintainers can see
the report.

If that button is not there, private reporting has not been switched on yet. In that case open
an ordinary issue titled "Security contact request" that says only that you have something to
report privately, with no details, and a maintainer will reply with a private channel.

Include what a bug report would (see [CONTRIBUTING.md](CONTRIBUTING.md#reporting-a-bug)): the
Zebra version, the platform, a program or input that shows the problem, and what an attacker
gains. We will acknowledge the report, agree on a fix and a disclosure date with you, and credit
you in the advisory unless you prefer not to be named.

## What counts

Zebra is a compiler and a runtime library that is linked into every program it builds. In scope:

- a compiled program whose runtime (strings, containers, JSON, HTTP, files, processes, SQLite)
  lets untrusted input read or write memory it should not, or run code;
- the compiler writing outside the directories it was told to use, or running something it was
  not asked to run;
- the `zebra up` updater or the install scripts fetching or running something other than the
  published release.

Out of scope: a program that is unsafe because of what its author wrote (for example, passing
untrusted input to `sys.run`), and crashes on malformed source code given to the compiler,
which are ordinary bugs and belong in the issue tracker.

## Supported versions

Fixes go into the next release. Zebra is pre-1.0, and only the latest release is supported.
