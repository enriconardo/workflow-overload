# Task journal

branch: fix/scripts/verify-clock
tier: S
command: task
phase: close/write
base: 65b549c
started: 2026-12-28T14:03:56Z
verify_red_streak: 0

## Intent

Problem: three follow-ups of `feature/scripts/verify-skip-check`, in the backlog.
Goal: close the three, one commit each, each commit removing its item from the backlog.

1. `verify.sh` times itself with the wall clock. Decided: python3's `time.monotonic()`, since `/proc/uptime` does not exist on macOS and a floor at 0 would hide only backward steps; a test that fakes `date`, red before the fix.
2. `--ignore-submodules=none` in `verify.sh` has no test and no comment. Decided: a test with `diff.ignoreSubmodules = all` and a moved submodule, where `check` must run, and a comment that says why the flag is there.
3. Comments that say "checked" of a tree a skip only recorded, in `commit.sh` and `integrate.sh`. Decided: the two error messages that say "the last green verify checked" (commit.sh:53, integrate.sh:51) become "recorded" too.

Constraints: no other behavior changes. Left out: the multi-line `OVERLOAD_CHECK` item (its behavior is to be decided, an L), and the intermittent `test_telemetry_end_sends_the_task_s_tokens`, whose cause is unknown: its item stays, and takes the pointer to the clock's steps that item 1 holds today.

The human confirmed the three items, the tier S, `time.monotonic()` and the corrected messages: "si".

Backlog items, as the file writes them:

- **`verify.sh` times itself with the wall clock.** It subtracts two `date +%s`, and the dev container's clock steps (measured on 2026-12-28 against the monotonic clock: -1.3 s and +4.1 s within 40 s), so a verify can print `green in -1s` and give the telemetry a negative `seconds`; it turned `test_verify_skips_check_when_only_workflow_files_changed` red once, on its message. To use a monotonic source (`/proc/uptime`, or python3's `time.monotonic`), or at least a floor at 0, with a test that fakes `date`. The same steps may explain the intermittent `test_telemetry_end_sends_the_task_s_tokens`: not checked. Source: verify of chunk 2 of `feature/scripts/verify-skip-check`.
- **`--ignore-submodules=none` in `verify.sh` has no test and no comment.** `only_workflow_files` needs it: with `diff.ignoreSubmodules = all`, `git diff` without the flag hides a moved submodule, and `check` would be skipped. A test, or a comment that says why the flag is there. Source: final review of `feature/scripts/verify-skip-check` (code-reviewer).
- **Comments that say "checked" of a tree a skip only recorded.** `commit.sh` (its header and the check of the verified tree) and `integrate.sh` still say the tree "the last green verify checked"; since `verify.sh` can skip `check`, it is the tree it recorded, as `lib.sh` says. Source: final review of `feature/scripts/verify-skip-check` (code-reviewer).

## Open findings

## Lesson candidates

## Backlog candidates

- `verify.sh:279`: the `git diff` that lists the files `check` changed has no `--ignore-submodules=none`: with `diff.ignoreSubmodules = all`, a `check` that moves a submodule passes as green. Read, not run. Source: code-reviewer.
- Old wording "checked" left in `verify.sh:4-5`, `README.md:17`, `shared/close.md:9`. Source: code-reviewer.

## Log

- 2026-12-28T14:03:56Z opened on 65b549c of main
- 2026-12-28T14:10:02Z close-review-179c6880e7d1: .git/overload/kept/fix/scripts/verify-clock/close-review-179c6880e7d1.md
- 2026-12-28T14:10:02Z final review round 1 on 179c6880e7d11c9b7d1a0ffac6d2e1a5192eb843: 0 blocking
- 2026-12-28T14:14:29Z go at the checkpoint: "sì, aggiungi la voce sul submodule e fai il merge"; the wording candidate stays out
