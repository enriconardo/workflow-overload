# Probe: session hooks for telemetry

2026-12-03. Claude Code 2.1.334 on Linux (WSL2), interactive sessions in a terminal. The probe step of the 0.7.0 telemetry design: it answers the unknowns of the design's *Measuring tokens and time*, before branch 2. All in throwaway folders, removed afterwards.

## Setup

A throwaway plugin loaded with `claude --plugin-dir <folder>`, run in a throwaway git repository:

- `SessionStart`, `SessionEnd` and `SubagentStop` hooks, one Python script, that save their stdin, their `CLAUDE*` environment, their process chain and their run time to a log folder, and print nothing;
- `SessionStart` appends `export PROBE_SESSION=<session_id>` to `CLAUDE_ENV_FILE`;
- `SessionEnd` starts a worker with `subprocess.Popen(start_new_session=True)`, stdin, stdout and stderr on `/dev/null`. At 0, 2, 5, 15, 60 and 180 s the worker records whether the `claude` process is alive, the transcript's size, mtime and last timestamp, and the session's `subagents/` folder.

Ten sessions, run by hand:

| # | What was done | `SessionStart` | `SessionEnd` |
| --- | --- | --- | --- |
| 1 | start, a message, `/clear`, a message, `/exit` | A `startup`; B `clear`, new id, same process | A `clear`; B `prompt_input_exit` |
| 2 | `--continue` | B `resume`, same id, same transcript file | `prompt_input_exit` |
| 3 | `--resume` of A | A `resume`, same id | `prompt_input_exit` |
| 4a | `--continue --fork-session` | C `fork`, new id, new process | `prompt_input_exit` |
| 4b | start, a message, `/branch`, a message, `/exit` | D `startup`; E `fork`, new id, same process | D `resume` at the `/branch`; E `prompt_input_exit` |
| 4c | start, a message, `/fork say ok`, `/exit` | F `startup`; G `fork`, in another process: Claude Code's background daemon (`bg-pty-host`, `CLAUDE_CODE_SESSION_ATTENDED=0`) | F `prompt_input_exit`; G none until `claude stop`, then `other` |
| 5 | a subagent printing its Bash's environment | `startup` | `prompt_input_exit` |
| 6 | a background subagent running `sleep 90`, `/exit` right after its launch | H `startup`; I `fork` in the daemon, at H's exit | H `prompt_input_exit`; I none until `claude stop`, then `other` |
| 7 | start, a message, `kill -9` of `claude` | `startup` | **none** |
| 8 | start, a message, terminal window closed | `startup` | `other` |
| 9 | start, a message, Ctrl+C twice | `startup` | `prompt_input_exit` |
| 10 | Bash's environment before `/clear`, after it, after `/branch` | `startup`, `clear`, `fork` | `clear`, `resume`, `prompt_input_exit` |

Each hook ran in 1 to 7 ms, the worker's start included.

## The unknowns

### Does a worker detached by `SessionEnd` outlive Claude Code's exit, and how long does the transcript lag?

**It outlives it.** All 13 workers reached their 180 s mark, reparented, while `claude` was gone within 2 s of the hook. The closed window (8) included.

**The transcript does not lag in what the worker reads.** At `SessionEnd`, every assistant entry with its `usage` is already in the file. In 12 of 13 ends the file did not change afterwards. After `/branch`, 573 bytes of entries with no timestamp (session metadata) came within 6 s.

*Design:* no change. The worker's wait of a few seconds is enough, and 5 s is plenty.

### Does a crash or a closed terminal fire `SessionEnd`?

**A closed terminal does**, with `reason: other`, and its worker survives. **`kill -9` does not**: the session leaves its transcript and no end. Ctrl+C twice gives `prompt_input_exit`.

Two more ends the reference's list does not spell out. `/branch` ends the session it leaves with `reason: resume`. A session of the background daemon (4c, 6) has no end while it idles: it ends with `other` only when stopped.

*Design:* the rule for crashed sessions (events, no `pending/` file, 6 idle hours) is needed, for `kill -9` only. An idle daemon session can match it too and be taken before its own `SessionEnd`. The `record_id` below keeps that from making two records.

### Does a plugin's `SessionStart` receive `CLAUDE_ENV_FILE`, and does its variable reach the subagents' Bash?

**Yes, both.** A plugin's `SessionStart` gets a file of its own per session (`~/.claude/session-env/<session>/sessionstart-hook-0.sh`). `SessionEnd` and `SubagentStop` get none. The `export` reached the main agent's Bash and a subagent's Bash with the parent's session id. After `/clear` and after `/branch` it carried the new session's id (10).

**Claude Code already puts `CLAUDE_CODE_SESSION_ID` there**, with `CLAUDE_PID`. It is in the main agent's Bash and a subagent's, the parent's id in both, and it follows `/clear` and `/branch` the same way (10).

*Design:* the design's `export OVERLOAD_TELEMETRY_SESSION` works as written. `CLAUDE_CODE_SESSION_ID` does the same with no line in `CLAUDE_ENV_FILE`, though the design cites nothing that promises it. The owner chose the variable (below).

### Do `--resume`, `--continue` and a fork keep the session id?

- **`--resume` and `--continue` keep it**, with `source: resume`. They append to the same transcript file, and each run ends with its own `SessionEnd`.
- **A fork takes a new id**, with `source: fork` and a new transcript that copies the history: `--fork-session` (new process), `/branch` (same process, the old session ended with `resume`), `/fork` (a background session in the daemon, the old one going on).
- The copy keeps the message ids: 2 of the fork's 3 calls in 4a, 1 of 2 in 4b and 4c, 2 of 2 in 6.
- `/clear` takes a new id in the same process.

*Design:*
- Counting each call once by its message id across the task's transcripts (`seen/`) is needed, and it works.
- **The `record_id` has to change.** A UUID5 of install, session, task and kind gives a resumed session (2, 3) the `record_id` of its first run. The server would store the second run as a duplicate of the first and lose it. The id needs something that tells one run of a session from the next and stays the same for two workers of one run. The proposal: the time of the run's first event, the first line of the events file the worker claims.

### How is a background subagent that ends after its session counted?

**In this version, it does not end after its session.** In 6, the subagent started `sleep 90` as a background command, then its turn ended while it waited: `SubagentStop` fired 22 s before the `/exit`, and its `.meta.json` says `finished: true`.

At the `/exit`, with work in flight, Claude Code wrote a `continued-in` entry in the transcript naming a new session. It started that session in its daemon (`source: fork`, its state "blocked, needs a prompt"), where the history is copied with its message ids. The background command did not survive: its file was never written. No entry reached the old session's transcript or its subagent's after `SessionEnd`.

Also seen: in an interactive session, a subagent asked for in the foreground ran with `requestShape: background`, as the 0.6.0 probe found.

*Design:* a subagent's tokens are in its session's transcript by `SessionEnd`. Work carried on goes to a new session with its own start, end and transcript, counted as any session: `seen/` drops the copied calls. If it runs no command, its window has no task and is dropped.

### Does the subagents' layout that `transcript-costs.py` reads still hold?

**Yes.** It is `<session>/subagents/agent-<id>.jsonl`, each with a `.meta.json` holding `agentType` and `toolUseId`. New fields: `requestShape` (`background` or `foreground`), `finished`, `spawnDepth`, `model`, `launchedWithDefaults`.

The transcripts gain entry types (`api-request`, `api-request-shape`, `cost-state`, `continued-in`, `data-flow-records` …) that the script ignores. It ran on the probe's transcripts without an error. An assistant entry still carries `message.id` and `usage`, and one id can span several entries (7 entries for 5 ids in 5).

*Design:* no change. `tokens_error` stays for the next format change.

### The size of the longest task's run record

A run record of the design's fields, built with the numbers of the 0.6.0 probe's item 6 after its `/clear`, the build: 5 chunks, 7 step rounds and 1 final round, 5 agents beside the main one, 2 refusals. Each phase entry is `{"phase","active_s","wall_s"}`, with six-digit seconds and seven- to eight-digit token counts.

| Record | Phase entries | Compact JSON | Phases aggregated by name |
| --- | --- | --- | --- |
| item 6's build | 60 | 5.6 KB | 4.9 KB (43 phases) |
| padded: 12 chunks, 3 loops a chunk, every agent of the plugin, 20 refusals | 202 | 16.1 KB | 10.2 KB (92 phases) |

The phase list, which "each phase entered, in order" makes grow with each loop of a review, is most of the size.

*Design:* the design's cap, twice the longest task's record, gives 12 KB, and that refuses the padded record. Two ways: keep the phases in order and cap at 32 KB, twice the padded case, or aggregate them by name and cap at 24 KB. The owner chose the second (below).

## What changes in the design

1. **`record_id`** (*Plugin side*, *What is collected*): a UUID5 of install, session, task, kind **and the time of the run's first event**, so that a resumed session's second run is a record of its own, and two workers of one run still make one.
2. **The body cap** (*Server*, *Against abuse*): the owner chose, on 2026-12-03, the phases aggregated by name (each with its entries, active and wall seconds, in the order first entered) and a cap of 24 KB. The 12-day figure at 8 KB is recomputed with it.
3. **The session tag** (*Task, session and window*): the owner chose, on 2026-12-03, less code. The scripts read `CLAUDE_CODE_SESSION_ID`, and `SessionStart` writes nothing to `CLAUDE_ENV_FILE`. The variable is not in what the design cites: a Claude Code release that drops it would leave events with no session, which the tests of branch 3 should show.
4. **Ends of a session** (*Known from the hooks reference*):
   - `/branch` ends the session with `reason: resume`, then starts one with `source: fork` in the same process, as `/clear` does. The design's handling of the two workers covers it.
   - `kill -9` fires no end.
   - A closed terminal fires `other`.
   - `/fork` and an exit with work in flight start sessions in Claude Code's background daemon, which end only when stopped.
5. Unchanged: the detached worker, its wait, the subagents' layout, `CLAUDE_ENV_FILE` for a plugin's `SessionStart`, the rule for crashed sessions, the dedup by message id.
