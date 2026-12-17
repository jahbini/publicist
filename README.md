# publicist — on the octopus runner

This is the publicist: campaigns run on the fused `pipe_ui_runner` octopus
node from `@jahbini/pipeline`. It was migrated in Dec 2026 from an older
in-repo forked runner to this shared-runner / per-pipe layout. See
[`GPT/publicist_draft_agent/octopus_migration.md`](GPT/publicist_draft_agent/octopus_migration.md)
for what moved and how it's wired.

- **Recipe** `config/publicist_draft_agent.yaml` (22 steps, campaign-neutral);
  steps in `scripts/publicist/`; sqlite schema in `db/publicist/`.
- **Pipes** (each a campaign under `pipes/<name>/`, differing only in
  `override.yaml` + `source/`):
  - `rankin` — Doug Rankin "Island Paintings Project" (the live campaign; a
    pipe now, not the repo root)
  - `celarien` — Celarien Resonance Studio
  - `spacestruts` — SpaceStruts Orbital Frames
  - `nobody`, `publicist` — placeholder / template
  - `chat-notes` — `chat_notes_ite` KAG ingest (deferred)
  - `sample` — the shipped model-free test pipeline

Run one headless: `cd pipes/rankin && PIPELINE_RUN=1 npx pipeline`
(produces `out/review_packet.md`). Or `npm run ui` and pick a pipe.

The runner comes straight from the published `@jahbini/pipeline`
(`run-first.sh` installs it); no local symlink or checkout is required.

## Using the publicist

The publicist turns a short campaign brief into **reviewed outreach drafts** —
one draft per audience — plus a research/contact workflow. It is
**draft-only by default: nothing is ever sent, posted, or (on a normal run)
fetched from the network.** A human reviews everything before anything leaves
the building.

### What one run produces

`publicist_draft_agent` (22 steps) reads the campaign inputs and writes
artifacts to the pipe's `out/`. The chain, in plain terms:

1. **load_material** — reads `source/publicist_source.txt`; its first ~4
   sentences become the quoted "highlights" in every draft.
2. **suggest_audiences / identify_audiences** — turn `priority_audiences`
   (+ `audience_overrides`) from `source/publicist_campaign.yaml` into
   audience profiles.
3. **build_contact_ledger → draft_messages** — one reviewed outreach draft
   per audience, with your signature and call-to-action.
4. **init_review_decisions / init_outreach_log** — seed the human review +
   outreach tracking state.
5. **research / targets / contact-discovery** (`plan_research_requests`,
   `fetch_research`, `extract_targets`, `qualify_targets`,
   `plan_contact_discovery`, `fetch_contact_pages`, merges) — these only hit
   the network for requests a human has explicitly **approved** (see below).
6. **write_review_packet** — `out/review_packet.md`, the single human-facing
   summary to read.

Key outputs in `pipes/<name>/out/`:
`review_packet.md` (read this first), `message_drafts.yaml` (the drafts),
`contact_ledger.yaml`, `review_decisions.yaml`, `research_requests.yaml`,
`target_candidates.yaml`, `outreach_log.yaml`.

### Starting a new campaign

```sh
npm run pipe:new mycampaign publicist_draft_agent
```

Then edit three things under `pipes/mycampaign/`:

- **`source/publicist_source.txt`** — the campaign brief, as prose. Lead with
  strong sentences (the first ~4 are quoted verbatim as proof points). Do
  *not* put `campaign:`/`brand:`/`city:` header lines here — set identity in
  the override instead.
- **`source/publicist_campaign.yaml`** — `priority_audiences:` (a list) and
  optional `audience_overrides:` (per-audience `label` / `angle` /
  `rationale`). One draft is produced per audience.
- **`override.yaml`** — the human layer merged over the neutral recipe:

  ```yaml
  pipeline: publicist_draft_agent
  run:
    campaign_name: My Campaign
    brand_name: My Brand
    launch_city: Somewhere
  load_material:
    announcement_date: "2026-12-17"
    review_goal: Prepare reviewed outreach drafts only.
  draft_messages:
    signature_name: "Your Name (you@example.com)"
    call_to_action: "The specific thing you're asking recipients to do."
  ```

`pipes/rankin/` is the worked example — copy its shape. The recipe in
`config/` stays campaign-neutral; everything campaign-specific lives in the
pipe.

### Running and reviewing

- **Headless:** `cd pipes/mycampaign && PIPELINE_RUN=1 npx pipeline`, then read
  `out/review_packet.md`.
- **Interactive:** `npm run ui` → open http://127.0.0.1:4300 → pick the pipe in
  the selector → **Run**. The custom publicist UI gives you:
  - **Contact Folders** (`#contact-folders`) — one folder per contact/target
    showing its research, review, discovery, draft, and outreach state
    together. This is the main review surface.
  - **Advanced / Raw** (`#advanced-raw`) — the raw artifact panes and campaign
    setup (edit source, add audiences) for debugging and cross-checking.
  The UI's edit/approve actions write back to the pipe's `out/*.yaml`
  (review decisions, draft edits, research/discovery approvals, outreach log).

### Draft-only safety and approving research

`fetch_research` and `fetch_contact_pages` make **no network calls** unless a
request in `out/research_requests.yaml` / `out/contact_discovery_requests.yaml`
is explicitly marked `status: approved_for_research` **and** has a non-empty
`allowed_domains:` list. First runs leave every request `planned_only`, so a
clean run touches nothing external. Approve requests (via the UI or by editing
the YAML) only when you want that specific, domain-limited fetch to happen.

Human edits you make to `out/*.yaml` drafts survive re-runs: steps re-derive
from the source only when the source hash changes, so re-running won't clobber
your review edits.

> **Running the UI by hand:** a pipe switch makes the node exit and relaunch,
> which relies on a supervisor (launchd in production). Running `npm run ui`
> directly has none, so use a respawn loop if you'll switch pipes, and make
> sure a project-root `state/` directory exists (the switch writes
> `state/current_pipe.txt`).

---

The rest of this file is the generic `pipeline-pipes` starter documentation.

## pipeline-pipes

A multi-pipe starter for [`@jahbini/pipeline`](https://github.com/jahbini/pipeline).
Sister project to [`pipeline-demo`](https://github.com/jahbini/pipeline-demo):
where pipeline-demo is one project = one pipeline, **pipeline-pipes is
one project with a shared model + many applications**.

```
pipeline-pipes/
  build/           ← shared model lives here (downloaded once, quantized once)
  .venv/           ← shared Python venv (created once)
  pipes/
    sample/        ← one application — its own override, state, logs
      override.yaml
      .venv → ../../.venv
    my_lora_run/   ← another application — its own override, etc.
      ...
```

Each pipe is its own working directory: separate `state/`, `logs/`,
`out/`. The model in `build/` is shared. The Python venv in `.venv/`
is shared (each pipe symlinks to it). The UI is served by the
`@jahbini/pipeline` package — there is no project-owned UI server to
maintain.

## Prerequisites

- **Node 20+**
- **Python 3.10+** (for MLX)
- **macOS with Apple Silicon** (MLX is ARM-only)
- **~10 GB free disk** if you'll download a real model

## First run, in two commands

```sh
git clone https://github.com/jahbini/pipeline-pipes my-project
cd my-project
./run-first.sh
```

`run-first.sh` installs the runner (`@jahbini/pipeline`, pinned as
`github:jahbini/pipeline` in `package.json`), creates the shared `.venv` with MLX, and scaffolds
`pipes/sample/` (a working application that runs the shipped `test`
pipeline). After it finishes, four entry points are available:

| command | what it does |
|--|--|
| `npm run model -- Qwen/Qwen3-4B-Instruct-2507` | Runs the shipped `download_model` recipe headless: fetches the model + quantizes it into `build/model/` and `build/model4/`. Self-contained — no further HF traffic to use it. |
| `cd pipes/sample && PIPELINE_RUN=1 npx pipeline` | Runs the sample pipe **headless** — the 9-step test pipeline, no model required. `PIPELINE_RUN=1` uses the recipe named in that pipe's `override.yaml`. Ends with the `step9_handoff` banner. |
| `npm run pipe:new my_experiment [pipeline-name]` | Scaffolds a new pipe under `pipes/<name>/` with a symlink to the shared venv and a fresh `override.yaml`. Default pipeline is `test`. |
| `npm run ui` | Boots the fused UI + runner node on `http://127.0.0.1:4300` (set `UI_PORT` to change). The pipe-switcher lists every pipe under `pipes/`; picking one re-points the node at that pipe as its working directory. |

## Headless vs the UI

A recipe runs one of two ways:

- **Headless** — `PIPELINE_RUN=1 npx pipeline` (recipe from `override.yaml`)
  or `PIPELINE_RUN=<recipe> npx pipeline`. The runner executes to
  completion and exits. This is what `npm run model` and per-pipe runs
  use; good for scripts and CI.
- **Interactive** — `npm run ui` boots the one fused node (UI service +
  DAG runner in a single process, sharing an in-process memo). Open the
  browser, use the pipe-switcher to select a pipe, and Run; it executes
  in-process and streams steps/logs/outputs live.

## Workflow

A typical session:

```sh
# 1. Bootstrap once.
./run-first.sh

# 2. Get a model into shared build/ (one-time, ~5 min for a 4B model).
npm run model -- Qwen/Qwen3-4B-Instruct-2507

# 3. Spin up an application.
npm run pipe:new diary_experiment diary_ite
# (creates pipes/diary_experiment/override.yaml with pipeline: diary_ite)

# 4. Run it (headless).
cd pipes/diary_experiment && PIPELINE_RUN=1 npx pipeline

# 5. Spin up another — uses the same model & venv.
cd ../..
npm run pipe:new lora_experiment lora_ite
cd pipes/lora_experiment && PIPELINE_RUN=1 npx pipeline
```

Each pipe accumulates its own `state/`, `logs/`, `out/`, `runtime.sqlite`
— all gitignored. The pipe directory (`pipes/<name>/override.yaml`) is
the one thing worth committing per pipe, alongside any pipe-specific
scripts you write.

## How `npm run model` actually works

`npm run model -- <org/name>` is a thin shell wrapper. It writes
`override.yaml` at the project root selecting `pipeline: download_model`
and naming the model, then runs the recipe headless
(`PIPELINE_RUN=download_model npx pipeline`). The work happens inside
the runner's shipped `download_model` recipe (two steps:
`download_model` → `quantize_model`).

The recipe-based approach matters because:

1. **No HF-cache surprises.** A raw `huggingface-cli download` can leave
   the local directory holding cache symlinks that need network to
   resolve later. The recipe's `quantize_model` step runs
   `mlx_lm.convert`, producing a self-contained MLX directory
   (`build/model4`) with real weight files — load it offline forever.
2. **Customizable via override.yaml.** Open the generated
   `override.yaml`; tweak `q_bits`, `download_dir`, `quantized_dir`, or
   set `skip_quantize: true` for the raw download only.
3. **Restartable.** If the download is interrupted, `restart_here` works
   just like for any other pipeline step.

By hand, the same thing:

```sh
cat > override.yaml <<EOF
pipeline: download_model
download_model:
  model: Qwen/Qwen3-4B-Instruct-2507
EOF
PIPELINE_RUN=download_model npx pipeline
```

Any existing project-root `override.yaml` is backed up to
`override.yaml.YYYY-MM-DD_HH-MM-SS.bak` before the wrapper replaces it.
Per-pipe override files under `pipes/*/` are untouched.

## Using the shared model in a pipe

Pipes are working dirs *under* the project root. Inside
`pipes/<name>/override.yaml`, a relative path to the quantized model:

```yaml
pipeline: diary_ite

quantize_model:
  quantized_model_dir: ../../build/model4
```

The `../../` walks up out of `pipes/<name>/` to the project root, then
into `build/model4/`. Every pipe sees the same model.

## Customizing the UI

The UI is served by `@jahbini/pipeline` (the fused `pipe_ui_runner`
node) — nothing to copy into your project. To add project-specific
panels or routes, drop a `ui/project.coffee` plugin in the project
root; the package mounts its routes and panels alongside the shared
shell. The pipe-switcher drives each pipe by re-pointing the fused node
at `pipes/<name>/` as its working directory (the `/pipe/<name>`
deep-link), so one running node serves whichever pipe you select.

## Resetting

```sh
npm run clean    # wipes .venv, build/*, every pipe's runtime artifacts
./run-first.sh
```

`npm run clean` does NOT remove `pipes/<name>/override.yaml` or custom
scripts under `pipes/<name>/scripts/` — those are content, not cache.

## Relation to pipeline-demo

| | pipeline-demo | pipeline-pipes |
|--|--|--|
| Shape | one project, one pipeline | one project, many applications |
| Model | not required | shared `build/`, downloaded once |
| State | at project root | per-pipe under `pipes/<name>/` |
| Use case | "kick the tires" on the runner | iterate on multiple experiments against one model |

Start with pipeline-demo if you're new to the runner; graduate to
pipeline-pipes when you have a model and want to run several
experiments side-by-side.

## License

ISC.
