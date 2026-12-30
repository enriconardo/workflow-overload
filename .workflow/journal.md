# Task journal

branch: fix/server/lone-surrogate
tier: S
command: task
phase: close/check
base: b4c2979
started: 2026-12-30T09:08:16Z
verify_red_streak: 0

## Intent

### Intent

Problem: `POST /v1/records` crashes on some malformed records: the sender gets a dropped connection instead of a 400, no refusal is counted, and the server logs a traceback. Reproduced through `App.post_record`:

- a lone surrogate in a defect's `rule`, `phase` or `agent`: `UnicodeEncodeError` in `Store.add`;
- a lone surrogate in `plugin_version`: the same error in `Store.is_blocked`, which runs before `schema.validate`;
- a `kind` that is a list: `TypeError` (unhashable) in `schema.validate`.

A lone surrogate in `what`, `workaround`, `os` or `model` is accepted today (202) and stored.

Goal: each of these answers 400 `malformed`, and the refusal is counted.

- `server/schema.py` refuses a lone surrogate in every text field, of runs and defects.
- `App.post_record` looks up only a well-formed `plugin_version` among the blocked versions. A blocked version still answers 410 even when the rest of its record is not valid.
- A `kind` that is not a string is 400, as the other closed values of a wrong type; an unknown string stays 422.

Constraints: every release's records in `server/fixtures/` stay accepted; standard library only; tests first. `admin.py` keeps stripping surrogates, for the records already stored.

Decisions of the human: tier S; include the `kind` fix ("includi anche il kind"); the server's deploy is outside the task.

Backlog item worked:

- **The server crashes on a lone surrogate in a defect's `rule`, `phase` or `agent`.** `schema.validate` accepts it, then `Store.add` (`server/store.py`) raises `UnicodeEncodeError` when it binds the column: the sender gets a dropped connection instead of a 400, no refusal is counted, and the server logs a traceback. The schema should refuse surrogates in every text field. `admin.py` already strips them from what it prints. Source: final review of `fix/server/admin-robustness` (code-reviewer).

## Open findings

## Lesson candidates

## Backlog candidates

## Log

- 2026-12-30T09:08:16Z opened on b4c2979 of main
