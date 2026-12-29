# Study: the chunk's verify on the chunk's tests, the whole check at the close

After each chunk's code, and again after each correction a review asks for, `verify.sh` runs the config's whole `check`, then every test file recorded on the branch. In one build of 10 chunks that took 3966 s in 32 runs. This study asks whether a chunk could be verified on its own tests and those of the files it changes, with the whole `check` left to `close/check`; what would then slip to the close, and what fixing it there would cost; and whether a correction that touches only tests needs more than those tests.

In short: no. In 386 verifies the whole `check` never found a chunk that broke another area's tests, but moving it to the close saves about 6% of a build's active time and gives up a green commit per chunk. About 4% goes to something that finds nothing: `verify.sh` runs the recorded tests a second time, right after a `check` that has just run them.

## Sample and method

- **Transcripts**: the Claude Code sessions, read locally and not committed. **Project A** is the one the runs come from, named here by nothing but numbers: 20 sessions with chunk verifies, 2026-11-25 to 2026-12-17, plugin 0.6.0 to 0.7.0. **Project B** is this repository: 7 sessions, 2026-12-09 to 2026-12-29, 0.7.0 and 0.8.0. The four run records the backlog entry cites match four of A's sessions by their verifies' seconds.
- **A verify** is each result line of `verify.sh` in a chunk's phase, `--integrate` left out: 320 in A, 66 in B. Its kind comes from the agents that ran since the previous one: the **first** of a chunk; a **code correction** (the implementer ran again); a **test correction** (only the test-author did); the **tick** (nothing but the spec's `- [x]` changed, right before the commit); the one **after a red**.
- **Active time**: a session's time from its first to its last event, without the gaps of over 5 minutes in which no tool ran.
- **`check` against the recorded tests**: `verify.sh` prints one time for both. At a tick `check` answers almost wholly from A's build cache, so the tick's seconds, less 2 for the cached `check` (the median of the 7 ticks that ran no recorded test), stand for the recorded tests' in that chunk, and the rest of the chunk's other verifies for `check`. One verify could be compared: of its 303 s, `check` reported 135, which leaves about 165 for the recorded tests, against 154 s at that chunk's tick.
- **Reds**: all 15 read, with their output and how the main agent settled them.

## Findings

### 1. The time is real in one build, small in the others

| kind | A: verifies | A: seconds | A: reds | B: verifies | B: seconds | B: reds |
|---|---|---|---|---|---|---|
| first | 111 | 4366 | 7 | 21 | 4902 | 1 |
| code correction | 47 | 1005 | 0 | 14 | 3474 | 0 |
| test correction | 42 | 1914 | 4 | 9 | 1971 | 1 |
| tick | 108 | 1575 | 1 | 19 | 4079 | 1 |
| after a red | 12 | 774 | 0 | 3 | 410 | 0 |
| all | 320 | 9634 | 12 | 66 | 14836 | 3 |

In A the chunk verifies take 10.5% of the active time, a median of 235 s a session. One build, b06f3110, holds 3865 of the 9634 s, 23% of its active time: its tests open a database and grew with every chunk.

B's seconds are mostly history. Its `check` took 205 to 321 s until it was made parallel on 2026-12-28, and takes 43 to 90 s since. The one build on 0.8.0 spent 510 s in 10 chunk verifies, 8% of its active time, and its three ticks 0 s.

### 2. About two fifths of A's verify time runs the same tests twice

After a green `check`, `verify.sh` runs every test file recorded on the branch, those of the earlier chunks included, through `run_tests`. In A, `check` has just run the same files. The second run is about 3970 of the 9634 s, 41%. Without the three builds, in whole or in part, whose recorded files include end-to-end tests that `check` does leave out, about 3650 s are repeats: 4.0% of the active time, and 1825 s, 11%, in b06f3110. There the tick grew from 19 s at chunk 1 to 154 s at chunk 7, and took about 100 s after it.

- **0.8.0 does not remove it.** At a tick, `check` is now skipped, but the recorded tests still run (ADR 0004). A's ticks were already almost only that, so most of their 1575 s would stay.
- **It found nothing.** Three reds came from the recorded tests. Two were unstable tests, one of which had passed in `check` a few minutes before, in the same verify. The third was an end-to-end test, outside `check`.
- **Its reason has moved.** It was added on 2026-11-17 for the tests `check` leaves out. Two days later `integrate_tests_glob` came to name exactly those, with a command of their own. The files outside that glob are, by the config's own definition, in `check`.

B has no `run_tests`, so it repeats nothing.

### 3. What the whole check caught: no other area's test

| cause of the red | reds | found by the chunk's own tests? |
|---|---|---|
| unstable: a timeout or a race under load, a clock that steps | 9 | not a fault of the chunk's code |
| a new test, asked for by the step review, that found a fault in the code | 2 | yes |
| a type error, a formatting error, a build that fails, all in what the chunk changed | 3 | **no** |
| the environment: a variable the container lacked | 1 | not a fault of the chunk |
| a chunk that broke another area's test | 0 | |

The three that the chunk's tests would miss all came at a chunk's first verify, 3 of 132. All three are static: no test shows them, but a type check, a format check and a build of the package do. The implementer had already seen the failed build and reported it.

This count is what remains after the implementer's own runs. Its rules ask for "the project's other tests the change can touch", and 125 of its 167 runs on code (95 of 133 in A, 30 of 34 in B) ran at least the package's whole suite. Five times, in four of those runs, a test failed in a file the chunk had not recorded, always in the same package, and it was fixed before verify. So the whole `check` is the second net for this, not the first.

### 4. What would slip to the close would be cheap to fix, but not harmless

Three defects in 27 sessions. Fixing one at the close takes an implementer's run (median $0.07, 37 s), a verify and another round of the final review (a `code-reviewer` run: median $0.79, 155 s): about $1 and 5 minutes. In dollars it does not matter.

What it gives up is that **every commit is green**. A type error would sit under every chunk built after it. The failed build would never have shown at the close: the next chunk brought the missing plugin, and history would keep a commit that does not build. It would also undo what `commit.sh` guarantees, that a committed tree was checked.

### 5. A correction that touches only tests

51 verifies followed one, and 5 were red: 2 on the new tests themselves, 3 on unstable tests. After the 61 code corrections, none was red. So in 112 corrections the whole `check` found nothing that the tests just written or changed would not have found. With none in 112, the true rate is probably below 3%.

The tests alone still leave out the format, lint and types of the test file, which only `check` covers. A correction can go to its review on the tests alone, but the tree to commit needs the whole `check`.

### 6. What each design would save

In A, whose verifies can be split. All are estimates, with the error *Limits* gives. Those of **b.** and **c.** also leave out the time of the chunk's own tests, which would still run, so the real savings are smaller.

| design | seconds | of the active time | median a session | in b06f3110 | what it loses |
|---|---|---|---|---|---|
| **a. No second run**: after `check`, only the recorded tests it leaves out | 3650 | 4.0% | 54 s | 1825 s, 11% | the per-test judgment of the recorded files `check` runs |
| **b. `check` once a chunk**, before its commit; the chunk's tests until then; on top of a. | 1880 | 2.0% | 56 s | 899 s, 5% | the step review reads code whose types and format are unchecked |
| **c. `check` only at the close**, on top of a. | 5440 | 5.9% | 158 s | 2020 s, 12% | green commits (4.) |

- **a.** loses little: `check` is red when one of those tests fails, and `commit.sh` refuses a recorded file that changed. Two gaps to settle in its design:
  - the second run is what shows, by name, that a recorded test ran. The red check shows it too, but not for a chunk of tests only, nor always for a test added after the code;
  - tests outside `check` that a project's `integrate_tests_glob` does not name would no longer run at each chunk.
- **b.** gains only on chunks verified again before their tick, after a correction or a red: 71 of 111 in A. Keeping the whole `check` at the first verify too would leave a gain only on the 21 chunks verified again twice or more: about 610 s, 0.7%.
- In B, **a.** saves nothing. **b.** would save at most 269 s of the 0.8.0 build, 4%, and needs a `run_tests`, which B lacks.

Running `check` beside the step review, which works in a copy, would hide its time altogether. But load already causes most reds, and the reviewer's mutants would add to it.

## Recommendation

1. **Do not leave the whole `check` to the close.** It saves little more than **a.**, and pays with commits that may not build.
2. **Stop running twice the recorded tests that `check` runs.** `verify.sh` runs after `check`, or after its skip, only the recorded files of `integrate_tests_glob`. A tick then takes no time in a project without such files. The change touches `verify.sh` with its tests, ADR 0004, which says the recorded tests are never skipped, `l-chunk.md`, the README, and the setup, which must make sure the glob names every test `check` leaves out. It changes what a project sees, so it is likely an L.
3. **Keep b. aside.** About 2% in A and at most 4% in B do not pay for a second kind of verified tree. It is worth another look for a project whose `check` takes minutes even after **a.**
4. **Look at the red check next.** In A it took about 4300 s in 153 runs, as much as the repeats of **a.**, and 1749 s in b06f3110. It runs a file that exists in `HEAD` twice, once as `HEAD` has it. This study measured it and did not look into it.
5. **Unstable tests cost more than what `check` finds**: 9 of the 15 reds, each with a verify to run again and a cause to look for. That is for each project to fix; here, it is the backlog's *An intermittent red*.

## Limits

- Two projects and one user. 386 verifies show that a break of another area's tests is rare here, not that it is rare in a project whose parts depend more on one another.
- The split between `check` and the recorded tests is an estimate, compared with a measured one only once. The 2 s taken off for the cached `check` are a median of 1 to 7: with none, **a.** saves 4.6% and **c.** 5.5%; with 3, 3.7% and 6.1%. The order of the designs does not change. The cache also makes A's `check` cheaper than it would be without.
- The kinds come from which agents ran, not from the trees: a test correction in which the main agent also changed code would be miscounted.
- The implementers' failures outside the chunk are those their output shows. Many commands kept only the last lines, so the five are a lower bound.
- No design was tried: the savings of 6. are computed on past builds.

## Sources

Run records: b06f3110-311e-566f-898f-90bfa617ee03, d04dddf6-4739-599b-8011-0d3bd735bcdc, 6d415887-8b68-5f2f-9aaa-579538f78919, a8e42f02-e72a-5d2f-bf82-c7d46b786da8.

Transcripts: the two projects' sessions, read locally, not committed.
