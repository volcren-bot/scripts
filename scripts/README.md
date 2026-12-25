# scripts

Scripts meant to be run for real: they do a job in the game from start to finish. Each one is a single
Luau file built on the SDK, required as `@volcren/<module>` (code and docs in the client repo's `sdk/luau`, which `.luaurc` expects beside this repo as `../client`), run from the loader or with
`injector run --script scripts/<name>.luau <pid> < scripts/<name>.luau` (`--script` anchors relative requires; add `--sdk ../client/sdk/luau` to use SDK edits without rebuilding the injector).

A script's settings live in a `manifest.json` beside its entry file, read with `Host.settings()` (see `Host.settings` in `sdk/luau/docs/host.md` for the format). The loader shows them before the script starts, and `injector run` without the loader uses their defaults. The deploy uploads the manifest with the revision, unencrypted, and the site refuses an invalid one. A script marked `queueable` there promises to start from any safe idle state, to wrap up when `Handoff.finishing()` turns true and to report `Handoff.blocked` when it can't go on (`sdk/luau/docs/handoff.md`).

Quest scripts go in `quests/<name>/` at the root of the repo, laid out like a script's folder. In `deploy.json` a quest's key is `quests/<name>` and a script's is its bare folder name; the deploy token secret comes from the key, so `quests/cooks_assistant` uses `DEPLOY_TOKEN_QUESTS_COOKS_ASSISTANT`. The folder has no say in where the site and loader list it: that is the `quests` category on the script's page.

Every quest script is `queueable`. It has to start from anywhere and in any state: whatever is carried or worn, whichever interface is open, and the quest not started, part way or already complete. So it begins with a preparation step that settles the account, banks what the quest doesn't need, fetches what it does and picks up from the quest's current stage. When the account can't do the quest (a missing requirement or item), it reports `Handoff.blocked` with the reason.

The deploy sends the subjects of the commits that touched a script's folder since the last push as the new revision's changelog, which players read on the script page and in the Discord update post, so write those subjects for players.

Probes and small examples that check a feature against a live client go in the client repo's `sdk/luau/examples/` instead.
