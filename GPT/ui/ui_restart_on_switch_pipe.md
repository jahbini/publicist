# Pipe switching + UI restart (v1.0.0)

The pre-1.0 "Switch Pipe UI" button — which relaunched a project-owned
`ui_server.coffee` in the target pipe's CWD — is **gone** with the split-runner
retirement. This note records the v1.0.0 behaviour.

## Switching pipes

`GET /pipe/<name>` re-points the fused node at `pipes/<name>/`: it respawns
itself (`require.main.filename` = `pipe_ui_runner.coffee`) with `CWD=<pipe dir>`
on the same port — the parent exits, the child binds in ~1s. A fused node can't
`chdir`, so the pipe context travels via the respawn, not a mutation in place.
One running node serves whichever pipe you select; there is no project server to
relaunch and no "switch in place vs. switch to pipe" distinction to maintain.

## Activating code/UI changes

The served page does not hot-reload. To pick up edits:

- **Package code** (`pipe_ui_runner.coffee`, `meta/ui.coffee`, `ui/index.html`,
  `ui/project.coffee`): restart the node. Under launchd that's
  `launchctl kickstart -k gui/$(id -u)/com.jahbini.pipe-ui-<role>`; run by hand,
  stop and re-run `npm run ui`. Never restart while a run is active
  (`ui/run.status == running`).
- **Recipes / step scripts** (`config/*.yaml`, `scripts/*.coffee`): read per-run,
  so no restart needed — they take effect on the next launch.

## Kill vs. restart

There is no "kill the runner, keep the UI" split anymore — they are one process.
Lifecycle is expressed as memo STATE (`/api/kill` writes `pipeline:shutdown`,
which the DAG tick honours), not a SIGKILL of a separate runner.
