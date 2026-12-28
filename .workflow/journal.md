# Task journal

branch: fix/hooks/guard-commit-match
tier: S
command: task
phase: close/check
base: fdae221
started: 2026-12-28T08:35:36Z
verify_red_streak: 0

## Intent

Problem: guard.sh, the PreToolUse hook that refuses a commit or merge typed directly inside a task, refuses harmless commands whose text only mentions one (a grep pattern, an echo, a heredoc that writes a file), and allows a real one when the hook's input passes about 128 KB, since the input goes to Python in one environment variable.

Goal: the guard refuses a git commit or merge exactly where it is a command, whatever the input's size.

Decisions, confirmed by the owner ("confermo tutto"):
- Tier S. The two backlog items below, together; the other guard.sh items stay in the backlog.
- Refused at a command position only: the start, a new line, after `;`, `&&`, `||`, `|`, `(`, also with variable assignments before it (`X=1 git commit`).
- A heredoc's body is text and is ignored, except when the heredoc feeds a shell (`bash <<EOF`), where it runs.
- `bash -c "git commit"` stays refused.
- `git -c key=value commit`, allowed today, is refused too: the same regex, not in the backlog.
- The input reaches Python without an environment variable, so without its limit.

Constraints: tests first, in tests/scripts.test.sh; bash, git and python3 3.8+ standard library only; the hook still fails open on what it cannot read, and starts no Python without a journal; the read guard's behavior does not change.

Backlog items, as written:

- **`guard.sh` matches a commit's words anywhere in a Bash command.** Its regex refuses any command whose text holds `git` then `commit` or `merge`, a heredoc that writes a file included: writing a spec through a Python heredoc was refused. Matching only a command word (at the start, or after `;`, `&&`, `||`, `|`, `(`) would let text through. Source: spec task of `feature/hooks/test-author-read-guard`.

- **`guard.sh`: the hook input in one environment variable.** The whole input goes to Python as `GUARD_INPUT`, capped near 128 KB on Linux: a Bash call with a larger heredoc makes `python3` fail to start and the guard allows the call, a commit typed directly included (fails open; predates the read guard). Passing it on stdin would lift the cap. Source: final review of `feature/hooks/test-author-read-guard` (code-reviewer).

## Open findings

## Lesson candidates

## Backlog candidates

## Log

- 2026-12-28T08:35:36Z opened on fdae221 of main
