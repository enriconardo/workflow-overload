---
status: approved
branch: fix/scripts/submodule-moved-by-main
inputs: none
depends_on: plugins/overload/scripts/lib.sh, plugins/overload/scripts/branch.sh, plugins/overload/scripts/sync.sh, plugins/overload/scripts/restart.sh, plugins/overload/scripts/commit.sh, plugins/overload/scripts/verify.sh, plugins/overload/scripts/integrate.sh, plugins/overload/scripts/red-check.sh, plugins/overload/scripts/suite.sh, plugins/overload/scripts/status.sh, plugins/overload/scripts/journal.sh, plugins/overload/shared/close.md, plugins/overload/skills/task/phases/s-path.md, plugins/overload/skills/task/phases/l-plan.md, README.md, tests/helpers.sh, tests/scripts.test.sh, tests/plan.test.sh, .workflow/backlog.md
---

# A task no longer undoes a submodule move that main made

## Why

When main moves a submodule, git moves the pointer the project records and leaves the submodule's checkout at the old commit. The task's scripts stage what the checkout holds, so the next commit records the old commit again, and the task's merge undoes main's move: nothing is said and verify is green, since the verified tree and the commit hold the same old pointer.

Seen in the final review of `fix/scripts/submodule-status-and-stale-refs`, which reproduced it through `sync.sh` and through `branch.sh`'s pull; `CHANGELOG.md` lists it as a known issue of 0.8.0. The probe of this spec (git 2.51.1) confirmed git's side of it: after `git merge`, `git pull --ff-only` and `git switch --force -C`, the index holds main's commit, the checkout the old one, and `git add -A` puts the old one back. The last of the three is `restart.sh`'s.

## What

Terms: a submodule's **pointer** is the commit a tree or the index holds for it (mode 160000); its **checkout** is the commit its folder is at. A submodule **has a checkout** when `git rev-parse --resolve-git-dir <path>/.git` succeeds and `git -C <path> rev-parse -q --verify HEAD` does too; the first is always tested first, since without a `.git` there git answers for the project itself.

### Who moved it

| Moved by | What the scripts do |
|---|---|
| main alone | bring the checkout to main's commit |
| the task alone | leave the checkout, which is committed as today |
| both, to the same commit | nothing |
| both, forward, one commit containing the other | take the later one, which holds both moves, and say so in one line |
| both, to divergent commits, or one of them back to an earlier commit | stop: the human chooses |
| one moved it, the other removed it | stop: the human chooses |

A submodule without a checkout stays without one, and nothing is downloaded for it: when main alone moved it, main's pointer is recorded. When both moved it, git compares the two commits only if it still has the submodule's repository, as after a `deinit`; otherwise the script stops as for divergent ones.

### Bringing a checkout to a commit

`git submodule update --checkout --recursive -- <path>`, never with `--init` or `--force`. It succeeded only when it exits 0 and the checkout, read again, is at the pointer: git also exits 0 when it did nothing, and fails after moving the submodule when one nested in it cannot be updated. A checkout already at the pointer is not touched. The update may fetch from the submodule's remote.

A failure names the submodule, the commit it should be at, git's last error line if any, and the command to run once the cause is settled: the update above, or, when it exited 0 without moving the submodule, as for one git's config does not register, `git -C <path> checkout <commit>`. Local changes in the way are kept: git refuses the update.

`branch.sh`'s pull and the fetch of `main_from_upstream` get `--recurse-submodules=no`. Without it both fail with git's own error when a submodule's remote cannot be reached, before any script can say what to do. The update is then the step that contacts that remote, apart from the fetch of `sync.sh` below.

### `sync.sh`

- **Main removes a submodule that has a checkout here** (or puts something else at its path): refused before the merge, with nothing changed but the local main brought up to its upstream. Git would leave the folder, and the next commit would add it back. The message names the path and says to empty its folder, keeping what is needed from it: `git submodule deinit -- <path>` does it and refuses on local changes, but deletes the files the submodule ignores; with no entry in `.gitmodules` it does nothing, and the folder is emptied by hand.
- **Before the merge**, for a submodule both moved whose checkout lacks main's commit, `git fetch` runs in the submodule: without that commit git cannot tell that one contains the other. A fetch that fails does not stop the sync: git then reports a conflict, and the message says that main's commit could not be fetched and the two not compared, with `git -C <path> fetch` to run before the choice, or `sync.sh --abort` and a new sync once the remote is back.
- **After the merge**, each submodule whose merged pointer is not the branch's is updated, also when other files conflict. One where git took the later of two commits is named in one line, with the commit taken. Then the script exits 1, the merge left under way, if an update failed or a submodule is in conflict. For a conflict the message gives the path, main's commit and the task's, `removed` in place of the commit of the side that removed it, and the commands that record a choice (below). Conflicts on other files are listed as today, in the same output.
- **A submodule main added or moved that has no checkout** is named in one line, with `git submodule update --init -- <path>`, and does not stop the sync.
- **`--abort`**, after the merge is undone, brings each submodule whose checkout is at the commit of the main being merged (`MERGE_HEAD`, read before the undo), and whose pointer on the branch is another, back to the branch's. One at a third commit is left there and named; so is the folder of a submodule main added that was initialized meanwhile, which the next commit would add. When an update fails, the sync is still undone in full, journal included, and the script then exits 1 with the failure's message.

The commands that record a choice of commit X:

| State | Command |
|---|---|
| in conflict, with a checkout | `git -C <path> checkout X`, then `git add -- <path>` |
| in conflict, without a checkout | `git update-index --cacheinfo 160000,X,<path>` |
| moved by one, removed by the other: removed | `git rm -- <path>` |
| moved by one, removed by the other: kept | `git update-index --cacheinfo 160000,X,<path>`, and its section in `.gitmodules`, put back if the merge dropped it |

`git -C <path>` is never advised for a submodule without a checkout, where it would act on the project. For one in conflict whose folder does not exist, as when the task removed it, `sync.sh` creates the folder, empty, as git has it for any submodule without a checkout: without it `git add -A` would drop the choice.

### `verify.sh` and `commit.sh`, while a sync is under way

On a task's branch with a merge under way, both refuse, before anything else they do, when for a submodule:

- its pointer is in conflict in the index;
- the index's pointer differs from HEAD's, it has a checkout, and the checkout is not at the index's pointer;
- HEAD holds its pointer, the index does not, and its folder still has a checkout.

The message names each path and how to settle it: for a conflict, the table above; for a checkout that is not at the index's pointer, the update, or `git -C <path> checkout <commit>` when git's config does not register the submodule, to take main's commit, and `git add -- <path>` to keep the checkout's commit instead of main's; for a removed one, emptying its folder, or `git add -- <path>` to keep it. So a stop of `sync.sh` that nobody settled cannot become a commit. The refusal of `verify.sh` is not a red: it adds nothing to the red streak and records no verify.

### The tree verify records

For a submodule without a checkout whose folder exists, `work_tree_hash` takes the pointer from the real index, none when the index has none, instead of HEAD's. Today it takes HEAD's while `commit.sh` stages the index's, so that a sync which moved or added such a submodule would be refused by `commit.sh` at each try. A folder that does not exist still counts as a removal, as in `git add -A`.

### `branch.sh`

After the pull, each submodule with a checkout whose pointer the pull changed is updated. Then the clean check that ran before the pull runs again, with the same exception for a first config. A failed update, or anything uncommitted (the folder of a submodule main removed is one), refuses the task: no branch and no journal, main brought up to its upstream, and a message that names the submodule and what to do. For a folder left by a removal that is moving it out of the project: `deinit` no longer knows it, and when its `.git` is a directory rather than a file, the message says that it holds the submodule's whole repository, commits included. A submodule without a checkout that the pull moved or added is named as in `sync.sh`.

### `restart.sh`

After the branch is recreated from main, each submodule whose checkout was at the pointer of the attempt's last commit, or of the main whose sync was aborted, and whose pointer on main is another, is updated: the attempt's committed move goes with its code, and main's is taken. One that the attempt moved without committing stays as it is, as today.

What it prints as still in the working tree is read after this, no longer before the branch is recreated, so that it also names the folder of a submodule that main or the attempt's end removed. A failed update does not stop the restart: it ends, exits 0, prints the failure's message and logs it in the journal as an instruction, "before the next commit, run <command>", which a later session finds. The same holds for the sync it aborts first: when `sync.sh --abort` undid the merge but could not bring a submodule back, the restart goes on, without passing on the abort's command, which names the attempt's commit: its own update follows, and any failure it prints and logs names main's; when the merge could not be undone, it stops as today.

### Out of scope

- Initializing a submodule, or deleting a folder.
- Moves made outside the scripts. A main pulled by hand with a stale checkout is already refused by `branch.sh` as uncommitted work.
- Uncommitted changes inside a submodule, which go on blocking nothing.
- `integrate.sh`: it merges commits already made, and stages no checkout.
- The version bump and the section of `CHANGELOG.md`, which are the release's.

## Decisions

- **The human: main's moves are taken by updating the checkout**, never with `--force`; a failed update stops and names the command; one not initialized stays so, with main's commit recorded; no initialization and no folder deleted. It is the main agent's proposal, which they confirmed with "sì, procedi con il task L". Against: always refusing, simpler and without the network, but a manual step at each move; doing nothing, which leaves a silent loss of integrated work.
- **The human: of two commits, one containing the other, the later is taken; only divergent ones stop**: "sì, prendi il più avanzato e fermati solo se divergenti". When both moved forward, the later commit holds both moves, so nobody's work goes. Against: stopping each time, which adds a question with an obvious answer and needs a state file, since git leaves no trace of the case where the task's commit is the later.
- **The human: when one side moved the submodule back, the script stops too**, though one commit contains the other. The later commit would undo the move back, which may be a deliberate return to a good version; git itself reports a conflict there. An exception to the rule above that the main agent proposed and they approved: "sì, approvo la spec con l'eccezione".
- **`restart.sh` ends in spite of a failed update.** The human's rule is to stop, but there the attempt is already gone and a second run would be refused, the task being L by then. Accepted cost: no merge is under way afterwards, so no script refuses the next commit, which would record the old commit if nobody acted. What guards it is the message, the journal's line, worded as an instruction, and `s-path.md` and `l-plan.md`, which have it settled before the next commit.
- **A check in `verify.sh` and `commit.sh`, not only a stop in `sync.sh`.** The merge stays under way after the stop, and `git add -A` would settle it with the checkout's commit in silence. `commit.sh` needs its own: with a stale checkout the working tree can equal the one verified before the sync, so that it would commit without a new verify. The index says what was chosen, so no state file is needed.
- **A removal is refused before the merge.** After it, git leaves the folder and no longer knows it as a submodule, so `deinit` cannot empty it.
- **Accepted costs of the update.** It overwrites a file the submodule ignores when the new commit tracks it, as any git checkout does; it leaves the submodule on a detached HEAD, its branch untouched; it overrides a `submodule.<name>.update` set in git's config, `none` included, since a checkout left behind is what this change removes.
- **Settled by the probe** (git 2.51.1, throwaway repositories): `submodule update` goes to the index's pointer during a merge; it exits 128 or 1 and keeps the checkout and the local changes when it cannot fetch or would overwrite them; it exits 0 and does nothing on a submodule not registered, one without a `.gitmodules` entry included; `--checkout` overrides `submodule.<name>.update`; `merge --abort` leaves an updated checkout ahead, and going back needs no network; `submodule.recurse=true` changes nothing in a merge, and makes pull, switch and abort update on their own, which the read of the checkout takes as done. A pull or a fetch of the project exits 1 when a submodule's new commit cannot be fetched, and `--recurse-submodules=no` avoids it, whatever `submodule.recurse` and `fetch.recurseSubmodules` say. `submodule update` skips a submodule in conflict and exits 0. In a conflict, `git add -A` takes the checkout's commit in silence. Other git versions were not tried.

The decision that outlives the task is in `docs/adr/0005-a-submodule-main-moved-is-updated-never-staged-back.md`.

## Test cases

Real submodules, added from a local repository; the tests allow git's `file` transport through the environment. "Task" is an open S task.

`sync.sh`, `verify.sh`, `commit.sh`:

1. Main moves the submodule, the task does not: after the sync the checkout is at main's commit; after verify, commit and integrate, main still holds it.
2. The same with the new commit missing from the submodule and its remote reachable: fetched and updated.
3. The same with main behind its upstream and the submodule's remote gone: exit 1, the message names the path, the commit and the command; the merge is under way; `verify.sh` and `commit.sh` refuse, the red streak unchanged; once the remote is back and the checkout updated by hand, both pass.
4. A local change in the submodule in the way of the update: exit 1, the change kept.
5. The task alone moved the submodule, main another file: the task's commit is kept through sync and commit.
6. Both moved it, to divergent commits: exit 1 with both commits; `verify.sh` refuses; after `checkout` and `git add` of either one, verify and commit pass and hold the chosen one.
7. Both moved it, main's commit containing the task's and not yet fetched in the submodule: exit 0, one line, the checkout and the commit at main's.
8. Both moved it, the task's commit containing main's: exit 0, one line, the task's commit kept.
9. Both moved it to the same commit: no stop, no line.
10. Main moves the submodule and changes a file the task changed too: the submodule is updated and the file is listed as a conflict.
11. No checkout, main moves the submodule: exit 0, one line names it, nothing cloned, the commit passes and holds main's pointer.
12. Main adds a submodule: the same, the new pointer recorded.
13. No checkout, main removes the submodule: the sync and the commit pass, and it is gone.
14. Never initialized, both moved it: exit 1; after `update-index --cacheinfo`, verify and commit pass and hold the chosen commit.
15. Main removes a submodule with a checkout, or puts a file at its path: refused, HEAD, the index and the journal unchanged; after `deinit`, the sync and the commit pass and the submodule is gone.
16. The task moved it, main removed it: after `deinit`, the sync exits 1; after `git rm`, verify and commit pass and it is gone.
17. The task removed it, main moved it: exit 1, the message says `removed` for the task; after `git rm`, it stays removed; after `update-index --cacheinfo`, verify and commit pass and hold main's commit.
18. Main moved it forward, the task back to an earlier commit: exit 1, `verify.sh` refuses.
19. Both moved it forward, main's commit containing the task's, the submodule's remote gone and main's commit missing: exit 1, the message says it could not be fetched; after `--abort`, with the remote back, a new sync takes main's commit.
20. A submodule with no `.gitmodules` entry, moved by main: exit 1; the command advised by `sync.sh`, and by `verify.sh`'s refusal, once run, lets verify pass with main's commit.
21. `--abort` after an updated sync: checkout back at the branch's commit, clean status, journal's base restored.
22. `--abort` with the checkout at a third commit: left there and named; the same for the folder of a submodule main added, initialized during the sync.
23. `submodule.recurse=true`: cases 1 and 21 give the same result.

`branch.sh`:

24. The upstream moved the submodule: the task opens with the checkout updated and a clean tree.
25. The same with the submodule's remote gone: no branch, no journal, main brought up, exit 1 with the command; after the update by hand, the same call opens the task.
26. The upstream removed the submodule: refused, the folder named and still there.
27. No checkout, moved by the upstream: the task opens, one line names it.

`restart.sh`:

28. Main moved the submodule, the attempt did not: updated to main's commit, nothing printed as left.
29. The attempt committed a move: the checkout is at main's commit.
30. The attempt moved it without committing: left where it is and printed, as today.
31. The update fails: exit 0, tier L, the message printed and in the journal's log.
32. A sync under way whose abort cannot bring the submodule back: the restart still ends, exit 0, and the command printed and logged names main's commit, not the attempt's.

The existing submodule tests stay green unchanged.

## Docs

- `plugins/overload/shared/close.md` step 1: a submodule `sync.sh` could not settle goes to the human like a conflict, and how a choice is recorded; while one is unsettled, no `git add -A` by hand, which would settle it in silence.
- `plugins/overload/skills/task/phases/s-path.md`, *Turning L*: a submodule or folder printed as still in the working tree may be main's move not taken, not only the attempt's; the update the journal's log asks for is settled before the next commit.
- `plugins/overload/skills/task/phases/l-plan.md` step 1: a log line "before the next commit, run …" that a restart left is settled first.
- `README.md`: the close's step 1, and the sentence on `restart.sh`'s moved submodule.
- The header comments of the scripts changed.
- `.workflow/backlog.md`: the entry *A task reverts a submodule that main moved* goes, at the build's close.

## Plan revisions

None.

## Chunks

- [ ] 1. Take main's submodule moves in the sync, undo them on abort, and refuse to commit a stale checkout (test-first): plugins/overload/scripts/lib.sh, plugins/overload/scripts/sync.sh, plugins/overload/scripts/verify.sh, plugins/overload/scripts/commit.sh, tests/scripts.test.sh, tests/helpers.sh; cases: 1, 2, 3, 4, 5, 10, 11, 12, 13, 20, 21, 22, 23
- [ ] 2. Settle submodules that both sides moved or removed (test-first): plugins/overload/scripts/sync.sh, plugins/overload/scripts/lib.sh, tests/scripts.test.sh, plugins/overload/shared/close.md, README.md (the close's step 1); cases: 6, 7, 8, 9, 14, 15, 16, 17, 18, 19
- [ ] 3. Take main's submodule moves when branch.sh pulls and restart.sh recreates the branch (test-first): plugins/overload/scripts/branch.sh, plugins/overload/scripts/restart.sh, plugins/overload/scripts/lib.sh, tests/scripts.test.sh, plugins/overload/skills/task/phases/s-path.md, plugins/overload/skills/task/phases/l-plan.md, README.md (the sentence on restart.sh's moved submodule); cases: 24, 25, 26, 27, 28, 29, 30, 31, 32
