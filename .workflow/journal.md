# Task journal

branch: fix/hooks/grep-glob-patterns
tier: S
command: task
phase: close/write
base: 7c689c5
started: 2026-12-30T13:15:42Z
verify_red_streak: 0

## Intent

### Intent

**Problem.** `guard.sh` refuses the test-author's content Grep that may print its chunk's source, but `glob_hits` reads some globs otherwise than Claude Code's Grep, and lets them pass.

Probed on Claude Code 2.1.332 and 2.1.358, Linux:
- Grep splits `glob` on whitespace, then on commas (2.1.358: commas outside braces; 2.1.332: a word with braces is not split). Each pattern is a ripgrep `--glob`, in order: the last that matches decides; with none matching, the file is searched only if no pattern is positive. The guard reads the whole as one literal pattern: `*.py,*.md`, `*.py *.md`, `!a.py *.py` pass.
- ripgrep runs from the folder searched, so a glob with a slash is anchored there, as the guard already does: `path: src` with `glob: src/*.py` finds nothing. The backlog's first hole does not exist.
- A glob with a slash is matched on the path only, never on the bare name: `!/a.py` from the root should exclude only the root's `a.py`, while the guard takes `src/a.py` as excluded and lets it pass. By gitignore's rule; to try on the real Grep first.

**Goal.** `glob_hits` splits the glob as 2.1.358 does, applies the patterns in order, the last match deciding, and matches a glob with a slash on the path only. The anchoring stays, fixed by a test. The probe goes in `docs/probes/2026-12-30-grep-glob.md`; the backlog item is removed.

**Constraints.** Linux only is probed; platforms where ripgrep may start from another folder are not covered. Tests first, in `tests/scripts.test.sh`.

**The owner's decisions.** "confermo S e il perimetro, compreso `!/a.py`".

**Backlog item worked**, as `.workflow/backlog.md` writes it:

- **`guard.sh`: a content Grep whose `glob` the guard reads otherwise than ripgrep.** Two globs that may print the source of the test-author's chunk pass `glob_hits`. One with a slash is matched below the folder searched, while ripgrep anchors it to its working directory: `path: src` with `glob: src/*.py` passes, and so does the root's absolute parent. One with several patterns (`*.py,*.md`, `*.py *.md`) is read as one literal pattern, which matches nothing. Both reproduced on the guard, the first also with ripgrep 14.1.1 by hand; not on Claude Code's Grep. To start by probing it: whether it runs ripgrep from the project's root with `path` unchanged, and whether it splits the patterns. Then match the glob against the path from the root too, and split it as the tool does. Source: final review of `fix/hooks/grep-above-root` (code-reviewer).

**Widened at the checkpoint.** The owner: "invece di aggiungere questi candidati al backlog non puoi risolverli tu direttamente qui?". So this branch also fixes the glob defects the first reviews left (a backslash as an escape, `**` inside a name, an empty brace alternative, the split of braces of 2.1.332: what either version prints is refused, a needless refusal on 2.1.358 accepted), and the backlog's item *A step back of the clock can cost a run's record* whole: the floor at zero in `phases()`, the order of the held defect reports, the clock of the blocked version's test. Both backlog items are removed after the owner's go.

## Open findings

## Lesson candidates

## Backlog candidates

- fixed (b75a00d): a third test red once from the likely clock step back: `test_telemetry_defects_are_shown_dropped_and_sent_on_the_go`, held reports listed by the time in their file name, came out reversed; green 3 times alone on the branch and on main, and in the next full verify. Matches the backlog's item on the clock: add it there. Source: main agent; happened.
- fixed: a folder's exclusion not applied to its files (`*.py !src/`); a pattern starting with `#` is a comment. Source: code-reviewer; reproduced; 5aac2fb.
- fixed (af1c095): on 2.1.332 a word with braces is not split, so `!*.{py,md},*.txt` prints the source and passes. Source: code-reviewer; reproduced with ripgrep. Tell the owner: the triage message said the old version would only see needless refusals, which is wrong for this glob.
- fixed (af1c095): `**` inside a path component crosses `/` in the guard (`!src/**.py` passes). Source: code-reviewer; reproduced.
- fixed (af1c095): an empty brace alternative, which ripgrep drops (`!{a,}*.py` passes). Source: code-reviewer; reproduced.

- fixed (af1c095): a backslash outside a class is an escape for ripgrep, literal for the guard (`*\.py` passes). Source: code-reviewer; reproduced.
- fixed (af1c095): the probe's line on slashes leaves out that one at the end does not anchor. Source: code-reviewer; cleanup.

- fixed: two regressions of af1c095, `e2e**` in tests_glob and `{src/**,lib/**}.py`; `!{**,x}/m.py` with them. Source: code-reviewer; reproduced.
- dropped: POSIX classes, which ripgrep lacks (`![[:alpha:]].py` passes). Source: code-reviewer; reproduced.
- dropped: escaped braces or commas, a stray `}`, a star glued to a brace holding `**` (`*{pkg/**,**/m}.py`). Source: code-reviewer, main agent; reproduced.

## Log

- 2026-12-30T13:15:42Z opened on 7c689c5 of main
- 2026-12-30T13:24:05Z close-review-f3bc79a6e77d: .git/overload/kept/fix/hooks/grep-glob-patterns/close-review-f3bc79a6e77d.md
- 2026-12-30T13:24:05Z final review round 1 on f3bc79a6e77d2ed645d392be8d8a097c125a7b0b: 1 blocking
- 2026-12-30T13:28:42Z small fixes: 5aac2fb3b6acd07f215104190825bca5052eda9c
- 2026-12-30T13:30:27Z close-review-5aac2fb3b6ac: .git/overload/kept/fix/hooks/grep-glob-patterns/close-review-5aac2fb3b6ac.md
- 2026-12-30T13:30:27Z final review round 2 on 5aac2fb3b6acd07f215104190825bca5052eda9c: 0 blocking
- 2026-12-30T13:36:04Z checkpoint, the owner: "invece di aggiungere questi candidati al backlog non puoi risolverli tu direttamente qui?": the glob defects dropped and the third clock test are fixed on this branch
- 2026-12-30T13:48:47Z close-review-b75a00d97db6: .git/overload/kept/fix/hooks/grep-glob-patterns/close-review-b75a00d97db6.md
- 2026-12-30T13:48:47Z final review round 1 on b75a00d97db674848297637e37063caa4e15ad72: 0 blocking
- 2026-12-30T13:50:18Z small fixes: b94d34bf2917eb784eccce2378caa17de00a70ab, two regressions of af1c095, compared with ripgrep on 914 globs and git on 500, seen by no review round
- 2026-12-30T14:07:46Z the owner, at the checkpoint: "sì, togli le due voci dal backlog e fai il merge"
