# Task journal

branch: fix/hooks/grep-glob-patterns
tier: S
command: task
phase: close/review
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

## Open findings

## Lesson candidates

## Backlog candidates

## Log

- 2026-12-30T13:15:42Z opened on 7c689c5 of main
- 2026-12-30T13:24:05Z close-review-f3bc79a6e77d: .git/overload/kept/fix/hooks/grep-glob-patterns/close-review-f3bc79a6e77d.md
- 2026-12-30T13:24:05Z final review round 1 on f3bc79a6e77d2ed645d392be8d8a097c125a7b0b: 1 blocking
