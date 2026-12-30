# Task journal

branch: fix/repo/tests-clock-steps
tier: S
command: task
phase: close/write
base: e8ad027
started: 2026-12-30T09:49:58Z
verify_red_streak: 0

## Intent

Problem: two tests go red now and then because the dev container's clock steps (measured: -1.2 s within 30 s). Each such red costs a verify and can fail the CI.
- test_telemetry_end_sends_the_task_s_tokens (tests/scripts.test.sh): the scripts' events and the simulated calls take their times from the real clock; moving the scripts' clock by -4 s or +4 s reproduces the red.
- test_defects_packet.Groups (tests/test_defects_packet.py): README.md is rewritten with the same size; with the same time too, git sees no change and `git commit` exits 1 with "nothing to commit". Reproduced with core.trustctime=false.

Goal: neither test depends on the real clock's steps.
- Telemetry test: a fake clock that advances one second at each reading, used by the scripts and by the simulated calls; the 1.1 s sleep goes.
- test_defects_packet: each file written gets a different, increasing modification time.
- Remove the two entries from the backlog.

Constraints: tests and backlog only, no change to the plugin. The human confirmed ("sì, confermo, procedi come task S") that the real telemetry's exposure to clock steps stays out of the task. Other tests were not checked for the same exposure.

Backlog items worked, as the file writes them:

- **An intermittent red: `test_telemetry_end_sends_the_task_s_tokens`.** This test of `tests/scripts.test.sh` failed in 1 of 11 full runs of `tests/check.sh`, and never in 160 runs alone, up to 30 at a time; it may be the red of the shell tests seen once in 21 earlier runs, whose test's name was lost. The cause is unknown, and so is whether running in parallel introduced it or only exposes it. Each such red costs a verify, adds to the red streak and can fail the CI. Two more reds on 2026-12-29, one in a verify and one in 5 runs alone, then none in 32 runs alone, half of them on main: so it does not need the parallel check. Both failed the first of its three assertions, the calls per phase: once every call was counted in `close/checkpoint` instead of `s/implement`, once a call of `main` and the reviewer's were missing. The dev container's clock steps (measured on 2026-12-28 against the monotonic clock: -1.3 s and +4.1 s within 40 s) would explain both, a step falling between the calls and the phase's change: not proved. To start by stepping the clock in the test on purpose. Source: final review of `chore/repo/parallel-check` (code-reviewer); build of `fix/scripts/submodule-moved-by-main` (main agent).
- **A second intermittent red: `test_defects_packet.Groups`.** Its `setUpClass` failed once in `tests/check.sh`, on 2026-12-29, with two checks running at once: `git commit -m "touch the readme"` exited 1 right after the file was written and added; green on the next run. Exit 1 with no error is git's "nothing to commit", which a clock that steps back could cause, as in *An intermittent red*: not proved. Source: close of `docs/repo/red-check-study` (main agent).

## Open findings

## Lesson candidates

## Backlog candidates

- dropped: tests/test_runs_start.py:53, a same-size rewrite exposed to clock steps as test_defects_packet was (code-reviewer, reproduced)

## Log

- 2026-12-30T09:49:58Z opened on e8ad027 of main
- 2026-12-30T09:55:54Z close-review-785f92b4e96b: .git/overload/kept/fix/repo/tests-clock-steps/close-review-785f92b4e96b.md
- 2026-12-30T09:55:54Z final review round 1 on 785f92b4e96bd03697ffc801026d4c564873d6b9: 0 blocking
- 2026-12-30T10:03:56Z the human at the checkpoint: "sì, correggi anche test_runs_start.py e poi fai il merge"
- 2026-12-30T10:06:21Z close-review-7a2bf53077fc: .git/overload/kept/fix/repo/tests-clock-steps/close-review-7a2bf53077fc.md
- 2026-12-30T10:06:21Z final review round 2 on 7a2bf53077fcfc68f76c54a5af0439a4729ce2f2: 0 blocking
