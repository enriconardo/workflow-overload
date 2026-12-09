# 0001: Deleting and blocking need a terminal

- Status: accepted
- Date: 2026-12-09

## Context

The telemetry's admin client, `server/admin.py`, moves defect reports between states and reads run records. Two of its commands act on the server beyond any report's state: `purge`, which deletes records for good, and `block`, which refuses a version's records from now on. Project skills (`/defects`, `/runs`) are to drive the client through the model's Bash, on data that comes from an open endpoint and is untrusted: a report's text could ask the model to run either command.

A deny rule in `.claude/settings.json` matches the start of a command only: `python3 ./server/admin.py purge` or a variable in the path gets past `Bash(python3 server/admin.py purge:*)`.

## Decision

`admin.py purge` and `admin.py block` refuse, and call nothing on the server, when stdin is not a terminal. The model's Bash has none, so a plain call, made by mistake or prompted by a report, fails. `purge` and `block` still require `--yes`. The deny rules in `.claude/settings.json` stay, as a second layer.

It is a guard, not a boundary. The model's Bash runs as the same user: it can get a pseudo-terminal (`python3 -c "import pty; ..."`, `script -qc`), and it can read the admin token and call the API without `admin.py`. That risk is accepted (the owner: "a"): the skills run only when the owner types them, the owner sees their commands, and the server holds only telemetry, which no user of the plugin depends on.

## Alternatives

- **Deny rules only**: bypassed by any other spelling of the command.
- **A confirmation prompt read from stdin**: the answer can be piped in, a weaker check than the terminal's.
- **A token without the power to delete or block on this machine, the full token on the server only**: a real boundary, but a change of the server and its deploy, for a risk that needs a model working against its instructions. Not now.
- **Doing nothing**: a single injected instruction followed literally deletes records.

## Consequences

The two commands cannot be scripted (cron, CI) without a pseudo-terminal: none is needed today. Their tests patch the terminal check. A new command that deletes records or refuses them gets the same check. Moving a report between states (`reject`, `resolve`, `release`) does not: the skills do it by design.
