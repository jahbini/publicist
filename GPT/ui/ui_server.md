Area: the UI (v1.0.0 fused node)

Purpose:
- the UI for selecting recipes, editing overrides, launching runs, and
  inspecting outputs/logs.

Who serves it (v1.0.0):
- the `@jahbini/pipeline` package serves the UI from the **fused node**
  (`pipe_ui_runner.coffee` + the `meta/ui` device). The UI service and the DAG
  runner are the SAME process sharing one in-process memo — there is no separate
  `ui_server.coffee` and no spawned runner. (The pre-1.0 split `ui_server.coffee`
  + `pipeline_runner.coffee` model is retired.)
- start it with `npm run ui` → `http://127.0.0.1:4300` (set `UI_PORT`). It serves
  until stopped.

Deployment posture (human directive):
- DEVELOPMENT-ONLY. Endpoints are intentionally UNAUTHENTICATED — whoever can
  reach `UI_PORT` is the trusted developer. Do not add auth / CSRF / confirm
  dialogs on "production safety" grounds; out of scope.

Customizing it:
- do NOT copy a UI server into the project. Drop a `ui/project.coffee` plugin;
  the package mounts its routes + panels alongside the shared `index.html`
  shell. `augmentStatus(status, ctx)` enriches `/api/status`; `routes` add
  `/api/*` endpoints; `panels` add dashboard panels.

Recipe UI fields (unchanged contract):
- the active recipe YAML can carry inline directives the UI renders as a form:
  `UI_checkbox`, `UI_dropdown`, `UI_textarea`. Values persist to the pipe's
  memo/override and materialize into `control_override.yaml` at launch.
- human overrides are recipe-scoped: `override/<recipe>.yaml`. Legacy
  `override.yaml` is a fallback/bootstrap source only.

Running a recipe:
- interactive: pick a recipe in the selector and click Run — the fused node runs
  it in-process; status/steps/logs stream over SSE (`/api/events`).
- headless (scripts/CI): `PIPELINE_RUN=<recipe>` (or `=1` to use the
  `override.yaml` `pipeline:`) → the node runs to completion and exits instead of
  serving.

Switching pipes:
- the `/pipe/<name>` deep-link re-points the fused node at `pipes/<name>/` by
  respawning itself in that CWD on the same port (parent exits, child binds in
  ~1s). One running node serves whichever pipe you select — no project-owned
  server to relaunch.

Pitfalls:
- never reintroduce a project-local `ui_server.coffee` (a separate server) —
  the fused node is the only server. NOTE (publicist): this project *does* ship
  a project-local `ui/index.html` + `ui/project.coffee` on purpose — it is the
  restored bespoke publicist page (Contact Folders / Advanced-Raw) served via
  the supported plugin path (same as puppeteer/writer). A project `ui/index.html`
  shadows the package's shared shell by design here; keep its `ui/project.coffee`
  endpoints in sync with what the page fetches.
- don't treat `control_override.yaml` as a substitute for `override/<recipe>.yaml`.
- for freeform UI text, prefer a `UI_textarea` directive over a bespoke endpoint.
