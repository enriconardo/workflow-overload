# Changelog

What each release of the `overload` plugin changes for the projects that use it, newest first. Releases before 0.8.0 are in the git history only.

## 0.8.0 (2026-12-28)

### Before you update

- `verify.sh` no longer runs `check` when only the backlog, specs, plans or their inputs changed since its last green run. If your `check` reads any of those (a Markdown linter, `prettier --check .`), set `check_workflow_files = true` in `.workflow/config`.
- A plugin older than 0.8.0 refuses a config that sets `check_workflow_files`: a team moves to 0.8.0 before anyone sets it.

### Added

- `verify.sh` also skips `check` on a tree it was already green on, with the same command. `verify.sh --force` runs it anyway, for a change the tree does not show, such as a new dependency.
- The `check_workflow_files` config key, `false` by default.
- A hook refuses the test-author's reads of the source its chunk changes, so that the tests come from the spec.
- With `telemetry` on, run records carry the number of chunks counted for a spec and an id that links a spec to its build without revealing its path.

### Changed

- An L now holds about 10 chunks, up from about 5, and a request is proposed as a plan from about 30 files to change, up from about 15.
- The test-author runs on Sonnet instead of Opus.
- Fewer backlog candidates reach the checkpoint: a defect is proposed only if it happened, or if it can lose work, data or money or open a security hole. Small ones on the lines the task changed are fixed at once; the others are listed in one line each, and you can take any of them back.
- Uncommitted changes inside a submodule no longer block opening, syncing or integrating a task.

### Fixed

- The hook that refuses a typed `git commit` or `git merge` no longer stops commands that only mention one, and now catches forms it missed, such as `git -c <key>=<value> commit` and `bash -c`.
- A submodule that moved is seen by every step, even when git's config or `.gitmodules` ignores it.
- A new task branch no longer inherits the records of a deleted branch of the same name.
- `verify.sh` measures its time correctly when the system clock steps.
- A plan's item number written with digits other than 0 to 9 is refused with a message instead of a crash.
- Run records no longer count the same passing tests more than once, and a count out of range no longer costs the whole record.

### Known issues

- When main moves a submodule while a task is open, the task's next commit can record the old commit again, and its merge then undoes main's move without a word. After main is taken in, run `git submodule update` before you go on.
