# 0002: A spec's telemetry id is an HMAC of its path under a key of the clone

- Status: accepted
- Date: 2026-12-21

## Context

A run record is one per task and session, and nothing in it names the spec: a spec task's records and its build's cannot be tied together, so a spec's cost cannot be set beside its build's. The telemetry never sends the project's file names (README, *Never sent*), and the server accepts every release's records for good (CLAUDE.md), so whatever field ties them is a lasting contract. Spec names follow `<date>-<description>`, which can be guessed.

## Decision

Run records carry `spec_id`: the first 16 bytes of HMAC-SHA256 of the spec's path (relative to the repository's root, without a leading `./`), under a random key kept in the clone's telemetry folder as `spec_key`, formatted as a version-4 UUID. The key never leaves the clone and is written, as `install_id`, only with telemetry on. The id is on every event that sets or uses the spec (the spec's recording, the build's opening, the merge) and on those that open a session's window with a spec in the journal (a command, a resumed or forked session's start), so every session's record of a spec task or a build that runs a command, resumes, forks, opens or merges holds it.

## Alternatives

- **A random id in the spec's frontmatter**: survives a build in another clone, but writes a telemetry value into every project's specs, with telemetry on or off.
- **A plain hash of the path, or one salted with `install_id`**: the server holds `install_id`, and a guessed name hashes to the same id.
- **The spec task's `task_id`, looked up by the build**: the branch's mapping to its task is dropped at the merge, and a build runs in another session.
- **Doing nothing**: spec tasks and builds are paired by hand from transcripts, as the study of 2026-12-21 did.

## Consequences

A spec task and its build are tied only within one clone; a build run in another clone gets another id. Deleting `spec_key` starts new ids, as deleting `install_id` starts a new clone id. A renamed spec gets a new id. The server cannot recover a spec's name from its id.
