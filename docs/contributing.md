---
type: Guide
title: Contributing
description: Repository standards, local checks, pull requests, and compatibility commitments.
status: stable
generated: { by: openai-codex/gpt-6.1-sol, at: 2026-10-06T21:13:24Z }
---

# Contributing

CommandZero maintains and releases tless as a fork of jless. We can depart from
upstream conventions, but must preserve the upstream license and attribution.

## Standards and scope

Follow the applicable Rust, Bash, CLI, preflight, updates, versioning, and release
guidance in the shared [repo-man bundle](../../repo-man/index.md), including its
draft recommendations. If the link is unavailable, clone CommandZero/repo-man
beside this checkout or use `~/.agents/memory/repo-man/`.
The TUI and release-target guidance is incomplete. Use the platform contract
documented below and the README's user-facing guidance to determine what tless supports.

Keep one application crate and put codec integration in the TOON module.
Use nix wrappers for Unix terminal calls and borrowed or owned file descriptors.
Keep any unsafe code in test setup small and document its safety requirements.
Test terminal behavior. Passing a type check does not replace behavior tests.

## Local checks

Install rustup and Rust 1.97.1 with rustfmt and Clippy. You also need ShellCheck,
jq, actionlint 1.7.12, okf 0.2.7, Node.js 20.19 or newer, and OpenSpec 1.11.0.
Linux clipboard builds use arboard's Rust X11 backend and need no libxcb
development packages. Linux preflight also requires `xvfb-run`, `Xvfb`, `xauth`,
`xclip`, and `less` for native clipboard, help-pager, and terminal-restoration tests
(on Ubuntu: `sudo apt-get install xvfb xauth xclip less`). macOS needs no X11 tools.
Scripts target Bash 3.2 and use the language's own tools. They do not require RTK.

```sh
rustup toolchain install 1.97.1 --profile minimal --component clippy --component rustfmt
npm install --global @fission-ai/openspec@1.11.0
scripts/preflight.sh
rustup toolchain install 1.87.0 --profile minimal
TLESS_TOOLCHAIN=1.87.0 scripts/preflight.sh test
```

Preflight checks formatting, runs all-target Clippy for minimal and combined
features, and validates shell scripts and workflows. It also runs release and
OpenSpec gate regression tests, the OpenSpec completion check for the PR, and
the five feature-profile tests. On Linux it then explicitly selects the native
clipboard, help-pager, and malformed-input tests under a fresh authenticated Xvfb
display with default features; missing native tools fail that check.
The clipboard test requires preflight's isolation marker
and private Xauthority file before any clipboard writes. Never enable the marker
against a desktop display. This tests Linux X11 only, not the macOS clipboard
backend or desktop/XWayland integration.

The root crate has no library target, so it has no library doctests.

Tests use disposable files and isolated pseudoterminals. If a test fails because
it lacks terminal access, rerun it with access. Do not skip it.
Use `std::io::pipe()` for ordinary subprocess I/O fixtures.
For deliberate broken-pipe failures, create the pipe and close its reader in
the child's `pre_exec` setup after fork, before exec. Restrict that setup to
async-signal-safe syscalls, connect the writer to stdout, and close its original
descriptor. The reader then cannot be retained by another concurrent fork,
including the window before close-on-exec takes effect.
PTY tests pace synthetic input and bound application-response waits separately
from typing time. Keep prompt, redraw, and exit waits bounded; do not impose a
fixed budget on an entire script whose length includes literal temporary paths.
For persistent print commands, wait for the continue prompt and the PTY's
raw-mode restoration before sending the resume key; early input can be echoed
into the printed payload while the terminal is temporarily in cooked mode.
See [TOON acceptance](toon-acceptance.md) for automated native checks and evidence
scope. Record the automated native results; there is no manual acceptance gate.

### Match the hosted jobs locally

The `ci` workflow runs on PRs, pushes to main, and manual dispatches. Use its
preflight modes to reproduce the jobs on a clean checkout of the same source.

| Job | Local equivalent |
| --- | --- |
| `policy` | Run `scripts/ci-scope.sh origin/main` for a PR diff and run `PR_TITLE="ci: validate the branch" OPENSPEC_BASE=origin/main OPENSPEC_PR_BODY="$(cat /tmp/pr-description.md)" scripts/preflight.sh pr` with the actual title, body, and target ref. |
| `preflight` | Run `scripts/preflight.sh source` on Ubuntu 24.04 x86-64 with the pinned tools above. This covers the pinned compiler, full documentation validation, and native X11 checks. |
| `docs` | Run `scripts/preflight.sh docs` or `scripts/validate-docs.sh`. This validates the complete bundle with okf 0.2.7 and checks filenames. |
| `compatibility` | Run `TLESS_TOOLCHAIN=1.87.0 scripts/preflight.sh test` on Ubuntu 24.04 x86-64 with the X11 prerequisites, and `scripts/preflight.sh test` on macOS. |
| `required` | Run `scripts/ci-test.sh` for the scope and result fixtures. `scripts/ci-required-check.sh` takes the scope and the results of policy, preflight, docs, and compatibility in that order. GitHub reports the required check using actual job results. |

Every PR runs the title and OpenSpec contract checks. If the diff is confined
to `docs/`, `README.md`, and `AGENTS.md`, the only source check is documentation
validation. All other paths, including workflows, validator scripts, and
OpenSpec artifacts, select full preflight and compatibility. A rename across
the documentation boundary uses both paths. Pushes to main and manual CI
dispatches run the full suite.

On a PR metadata edit, CI can reuse validation from the latest completed
successful run for that PR, base commit, and head commit. A retargeted PR
reselects checks from its new diff. If the prior result is missing, unsuccessful,
or unavailable via the API, CI selects checks from the diff. The fixtures
simulate those GitHub responses. GitHub provides the events, prior results, and
required status used for merging.

## Pull requests

Use Conventional Commit PR titles, such as `fix(cli): report input errors on stderr`.
Allowed types are feat, fix, docs, refactor, perf, test, build, ci, chore, and revert.
Add a scope when it helps and `!` for a breaking change. Temporary branch commits
need not follow this convention.

Describe behavior changes and how you checked them. Add notable user-facing
changes to the Unreleased changelog, with upgrade instructions for breaking
changes. Pure maintenance needs no changelog entry. Preserve upstream commit and
release history.

Resolve review conversations, pass the `required` CI check, and get maintainer
review before squash merging into main. Dependabot checks for action and Cargo
dependency updates weekly.

## OpenSpec completion gate

Keep OpenSpec planning artifacts in `openspec/`, outside the `docs/` OKF bundle.
Run OpenSpec commands with `OPENSPEC_TELEMETRY=0`. Planning workflows create
artifacts but do not implement their tasks.

Before merging an implementation PR associated with an OpenSpec change:

1. Complete and verify its implementation tasks.
2. Apply its delta requirements to the main specs and archive its artifacts.
   Deleting the active change directory does not count as archiving.
3. Validate the affected changes, specs, and archived tasks with the pinned
   OpenSpec CLI used during implementation.
4. Compare every delta with the main specs. Check additions, modifications,
   removals, renames, and scenarios. Syntax validation and an archive directory
   do not establish that the specs match the change or the implementation.
5. Run the PR's completion check. It selects changes from added, edited, deleted,
   and renamed Git paths, plus associations declared in the PR description.
   Unrelated active changes must not block the PR.

Commit your changes and fetch the target branch before running the check:

```sh
OPENSPEC_BASE=origin/main OPENSPEC_PR_BODY="$(cat /tmp/pr-description.md)" scripts/openspec-check.sh
```

Preflight calls this script too. CI supplies the PR's target commit and body.
Locally, the target defaults to `origin/main`. The script compares committed
`HEAD` with the merge base of the target branch. It checks both paths of a rename
and changes to active or archived artifacts. It excludes unrelated active
changes and historical archives. If no changes are associated with the PR, it
reports that the check does not apply.

Declare changes whose artifacts are absent from the diff in the PR description.
Every selected change also needs a synchronization review statement:

```text
OpenSpec-Change: toon-only-rendering
OpenSpec-Sync-Reviewed: toon-only-rendering
```

Repeat these fields for each change. Add `OpenSpec-Sync-Reviewed` only after
comparing its archived deltas with the current main specs. A maintainer must
confirm that review before merging. CI checks for the statement but cannot judge
whether the specs match. Missing review statements fail the check, including
when archiving skipped synchronization. Specs that already match need no edit.

For a change without deltas, explain why in the PR description and set
`skip_specs: true` in its metadata. Implementation without artifacts still needs
an `OpenSpec-Change` declaration so the gate can find its associated change.

The gate reads committed `HEAD` and stages only the associated archives and
affected main specs. It validates archived deltas with OpenSpec's change
validator, checks task completion with `validate --archived`, and validates the
main specs. All validation uses OpenSpec 1.11.0 in strict mode.

The repository's checks require proposal and task files and preserve each
artifact from the base change at its relative path in the archive. They enforce
change selection, preservation, archival, and review requirements. OpenSpec
handles syntax and task validation. The gate does not synchronize or archive
anything for you. Run `scripts/openspec-test.sh` to test it against fixtures with
the pinned CLI.

## Compatibility and release ownership

CommandZero maintainers own releases and the public CLI/TUI contract.
During 0.x, use the next minor version for incompatible changes and a patch
version for compatible fixes. Raising the minimum Rust version also requires a
minor release and dependency and feature validation.

The manifest defines the version. Release checks compare it with the lockfile,
tag, changelog, and extracted binary. Tags use `vX.Y.Z` or `vX.Y.Z-rc.N`.

The tless release history starts at 0.1.0, which introduced the executable name,
TOON support, input limit, and tested platform minimums. The upstream jless
package, tags, and download URLs remain unchanged. Recheck consumers before
publication and follow [the release checklist](release-checklist.md).

## Platform contract

| Target | Release test host and support floor |
| --- | --- |
| aarch64-apple-darwin | Native macOS 15 arm64 |
| x86_64-apple-darwin | Native macOS 15 Intel |
| x86_64-unknown-linux-gnu | Native Ubuntu 24.04, glibc 2.39 |
| aarch64-unknown-linux-gnu | Native Ubuntu 24.04 arm64, glibc 2.39 |

Before publishing a release, run native tests and smoke-test the extracted binary
on all four hosts. Record the results for that release.
Other Linux distributions and older operating systems are unverified.
Windows and musl are unsupported. Linux clipboard access requires a working X11
or XWayland display session.
