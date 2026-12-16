# publicist2 — octopus (pipeline-pipes) migration

Date: 2026-12-16. This repo (`publicist2`) is the **up-to-date publicist**:
the publicist campaigns rebuilt on the fused `pipe_ui_runner` octopus node
shipped by `@jahbini/pipeline`, replacing the old forked runner in
`~/claude_zone/publicist` (`pipeline_runner.coffee.fork-may2026`).

Supersedes `modernization_shared_pipeline.md` (the first, forked-runner-era
pass). That doc's "Known step drift" (the `init_sqlite_memory` schema path)
is **fixed here** — see below.

## Shape (pipeline-pipes convention)

One project, one shared model + venv at the root, many application pipes:

```
publicist2/
  config/
    publicist_draft_agent.yaml   # the 22-step draft recipe (campaign-neutral)
    chat_notes_ite.yaml          # KAG ingest of a ChatGPT export (experimental)
  scripts/
    publicist/*.coffee           # the 22 publicist step scripts (BASE/scripts)
    kag_oracle_ite/*.coffee       # chat_notes steps (shadow the package copies)
  db/publicist/schema.sql        # publicist sqlite-memory schema (project content)
  pipes/
    rankin/      # Doug Rankin — Island Paintings Project (the real campaign)
    celarien/    # Celarien Resonance Studio
    spacestruts/ # SpaceStruts Orbital Frames
    nobody/      # placeholder / scratch
    publicist/   # placeholder / default template
    chat-notes/  # chat_notes_ite pipe (deferred)
    sample/      # the shipped test pipeline (model-free smoke test)
  .venv/         # shared MLX venv (run-first.sh; gitignored)
  node_modules/  # @jahbini/pipeline + axios + cheerio (gitignored)
```

Each pipe is a working directory. Its **content** = `control_override.yaml`
+ `override.yaml` + `source/`. Everything else under a pipe
(`state/ out/ params/ runtime/ env/ logs/ experiment.yaml`) is runtime,
regenerated each run, and gitignored.

**Rankin is now a pipe, not the main directory.** In the old `publicist`
repo the root itself doubled as a pipe (root `source/`, `out/`,
`control_override.yaml`), and `run_rankin.sh` drove `pipes/rankin` with the
in-repo fork runner (`EXEC=repo`, `CWD=pipe`, glob-dodging the instance
guard). Here there is no special root pipe: rankin is just
`pipes/rankin/`, selected like any other.

## What the migration actually changed

The recipes were already fused-node-compatible (top-level `artifacts:`,
per-step `run:`/`needs:`/`makes:`/`depends_on:`, the `L.need`/`L.make`/
`L.done` StepLedger contract). Only wiring moved:

1. **`run:` paths → logical-under-`scripts/`.** Old recipe used
   `run: ../agents/publicist/<step>.coffee`; here it is
   `run: publicist/<step>.coffee`, resolved by the runner against
   `CWD/scripts/ → BASE/scripts/ → EXEC/scripts/`. The step scripts moved
   from `agents/publicist/` to `scripts/publicist/` accordingly.
   `chat_notes_ite.yaml` already used logical paths (`kag_oracle_ite/...`)
   and was copied verbatim; its two package-absent steps
   (`seed_chat_sqlite`, `prepare_kag_segments_sqlite`) are shadowed from
   `BASE/scripts/kag_oracle_ite/`.

2. **`init_sqlite_memory` schema resolution (the fix).** The old step rooted
   `schema_path` at `env/EXEC`. Under the shared runner `EXEC` is the package
   dir (`node_modules/@jahbini/pipeline`), which has no project `db/`, so it
   threw `Missing schema file`. The step now resolves a relative `schema_path`
   against the **project root** derived from its own location
   (`path.resolve(__dirname, '..', '..')` = `<project>/`), landing on
   `<project>/db/publicist/schema.sql`. Absolute `schema_path` still honored.
   No other step reads `env/EXEC`; the per-pipe `runtime.sqlite` resolves
   against `CWD` (the pipe) as before.

3. **Runtime deps.** The steps `require 'axios'` and `'cheerio'`
   (`fetch_research`, `fetch_contact_pages`). These were in the old repo's
   `node_modules`; they are now declared in `package.json` so
   `run-first.sh`'s `npm install` provides them at `BASE/node_modules`.

4. **`.gitignore`.** Ignores per-pipe runtime dirs but KEEPS each pipe's
   `control_override.yaml` / `override.yaml` / `source/` — the rankin
   campaign brief is content worth committing, not cache.

## Runner wiring

The runner comes from the published `@jahbini/pipeline` (pinned
`github:jahbini/pipeline` in `package.json`), installed by `run-first.sh`.
No local symlink or `~/pipeline` checkout is required.

> History: between 2026-12-11 and the 2026-12-16 push, the published package
> was stale (pre-fused `pipeline_runner.coffee`, no `pipe_ui_runner.coffee`),
> so this project temporarily symlinked `node_modules/@jahbini/pipeline` →
> `~/pipeline`. That push shipped the fused `pipe_ui_runner.coffee`
> (`main`/`bin` → it, headless `PIPELINE_RUN` mode), so the symlink is gone.
> Verified: `rm -rf node_modules/@jahbini/pipeline && npm install`, then
> `cd pipes/rankin && PIPELINE_RUN=1 npx pipeline` → 22/22 against the clean
> install.

## Verified (2026-12-16)

Full headless run of the rankin pipe on the fused node:

```sh
cd pipes/rankin && PIPELINE_RUN=1 coffee ../../node_modules/@jahbini/pipeline/pipe_ui_runner.coffee
```

→ **22/22 steps `done`**, no halt sentinel, `✅ headless run done`.
`out/review_packet.md` (≈39 KB) generated with the Rankin identity,
signature, and call-to-action flowing from `pipes/rankin/override.yaml`
and `source/`. The sqlite-memory chain (`init/write/query_sqlite_memory`)
passed, confirming the schema-path fix.
