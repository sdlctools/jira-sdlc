# Stack: sdlctools/jira-sdlc

Written by jst-survey on 2026-11-24 from `development` at `9d89b35` (members at their recorded
commits: `jira-sdlc-web` `93fc703`, `jira-sdlc-plugin` `baff073`). Moved from `.jst/STACK.md` to
`stack.d/STACK.md` for stack contract 3 (JSW-133); its values in `stack.d/stack.conf` since stack contract 4 (JSW-151).

## What it is

The jira-sdlc workspace. It holds no code of its own, only its members. `jira-sdlc-plugin` is
the jira-sdlc Claude Code plugin: skills plus the bash/PowerShell scripts (`jira.sh`,
`statuscheck.sh`, `gh.sh`, `repos.sh`). It is a toolchain with nothing listening. `jira-sdlc-web`
is the web control plane: Django + DRF on Postgres (the read model), Dagster (syncs every
15 min and a sensor that runs Setup actions), and a React/Vite frontend that proxies `/api`,
`/admin` and `/static` to Django. The web app runs the sibling plugin member's scripts (`JSW_PLUGIN_ROOT`)
and parses what they print. It reads every registered project's git, Jira and Claude Code / Muse
transcripts.
`jira-sdlc-machines` (Settle, the state machines' engine and tools) was a third member until JSW-141 removed it.

## Project type

A workspace of git submodules, run as the `submodule-workspace` pattern. Its members (`stack.d/stack.conf`'s `MEMBERS`)
are every submodule in `.gitmodules`: `jira-sdlc-plugin` (the plugin, a toolchain: it runs nothing, but an instance
uses its scripts) and `jira-sdlc-web` (the web app, all the services: `spa-api` plus a Dagster worker).

## Branches

Features and landings merge into `development`, and `main` is released, by Release all's cut or a hotfix's landing
(`stack.d/stack.conf`'s `BASE_BRANCH` and `PRODUCTION_BRANCH`). Each member's branches are its own `stack.d/stack.conf`'s,
never named here (one record per repo): `jira-sdlc-plugin`'s and `jira-sdlc-web`'s both record `development` and
`main`. Release all reads them at the commits this workspace pins; a checkout reads them in the member's folder
(`.github/release/release.sh branches <member>`), and so does `./stack clone`, to cut each member's playground branch
from its own base (`.gitmodules` names no branch). Hotfixes: `hotfix/<name>` is cut from the production branch and its
pull request goes into it; the merge is a patch release (`release.yml` tags it), merged back into the base.

## Components

| Component | What it does | Runs as | Listens on (main) | Ready when |
| -- | -- | -- | -- | -- |
| postgres | the `jsw` database (read model, events, setup actions) and `jsw_dagster` (Dagster's storage) | Docker, `jira-sdlc-web/ops/docker-compose.yml` (main), `stack.d/compose.instance.yml` (instance), `postgres:17` | 127.0.0.1:53190 | compose healthcheck `pg_isready -U jsw -d jsw` |
| api | Django + DRF, the admin, Swagger | `venv/bin/python manage.py runserver <bind>:8590` in `backend/server`, `DJANGO_SETTINGS_MODULE=server.settings_local` | 127.0.0.1:8590 | `GET /status/health/` → 200 |
| dagster | 4 schedules (git, Jira, Jira full nightly, conversations), the `setup_queue` sensor | `venv/bin/dagster dev -m pipeline.definitions -h <bind> -p 8690`, `DAGSTER_HOME` with `pipeline/dagster.yaml` copied in on every start | 127.0.0.1:8690 | `GET /server_info` answers (any HTTP code) |
| frontend | the React UI (Vite dev server) | `yarn dev` in `frontend/`, Node from `JSW_NODE_BIN` (default `~/.local/share/fnm/aliases/default/bin`), reads `JSW_BIND_HOST` and `JSW_API_ORIGIN` | 127.0.0.1:8790 (`strictPort`) | `GET /` → 200 |
| plugin scripts | `jira.sh`, `statuscheck.sh`, `gh.sh` run by the api/dagster as subprocesses | not a service | none | not run by the stack |
| docs site | `jira-sdlc-plugin/website` (Docusaurus, built from `docs/`) | `npm start` / `npm run build` by hand, CI `docs.yml` | none | not run by the stack (decided) |

The stack exists: `jira-sdlc-web/stack` (`# stack-contract: 4` since JSW-151, 3 since JSW-133, first copied from
controlfreak@ada8bed) with `stack.d/lib.sh`, `stack.d/main.sh`, `stack.d/resources.conf`,
`stack.d/compose.instance.yml` and its own `stack.d/stack.conf` (`MEMBERS=none`). It has `status`, `start`,
`stop [--infra]`, `teardown`, `bootstrap`, `restart`, `logs`, each with `--instance N|auto`, and the member's own
`clone`, `discard` and `update`. An instance's `start` ends with `{"instance": N, "urls": {…}}` on stdout. The root
`./stack` (contract 4) delegates every instance verb to it (see *What the stack needs from the host*), and has the
workspace's own `clone`, `discard`, `update` and `land`. No per-checkout hook: `.jst/bootstrap.sh` and
`.jst/teardown.sh` went with JSW-133, and a host runs `./stack start --instance auto --kind issue` itself.

## Resources in two places

| Resource | Main checkout | Issue worktree (instance N) | Why |
| -- | -- | -- | -- |
| Postgres `jsw` (app DB) | container `jsw-postgres`, 127.0.0.1:53190, volume `jsw_pgdata` | **own copy**: container `jsw-i<N>-postgres` at 10.231.N.20:5432 (no host port), volume `jsw-i<N>_pgdata`, generated password. At the first start it is filled with a **copy of the main `jsw` database** (`pg_dump` from `jsw-postgres`). Copied `StatusCheck` and `SetupAction` rows in `queued` or `running` are marked `failed` before Dagster starts, then the branch's migrations run. Kept until `teardown` | the user's choice: an instance shows real data at once. Own container, because a branch's migration must not reach the main data. The queued rows are cleared because the instance's `setup_queue` sensor would otherwise run them again (a `git push`, a Jira scratch issue) |
| Postgres `jsw_dagster` | in `jsw-postgres` | **own copy**, in the instance's Postgres, **empty** (not copied) | main's run history and queued runs must not run again in an instance |
| Ports | 127.0.0.1: 8590 api, 8690 dagster, 8790 frontend, 53190 postgres | **own copy** (JSW-30): three loopback ports from the `PORT_BASE` block (four per instance, one spare), named `i<N>.localhost`. Postgres is only on the instance network | browsers resolve `*.localhost` to loopback themselves, and a name per instance keeps its session cookie its own (until JSW-30: the same port numbers on the network's gateway 10.231.N.1) |
| Docker network | none (host) | **own copy**: bridge `jsw-net-i<N>`, 10.231.N.0/24, gateway 10.231.N.1 | the instance's Postgres lives on it |
| Env file | `jira-sdlc-web/backend/.env.local` (ignored, from `backend/.env.local.example`) | **own copy**: `$H/env` (`H=~/.local/state/jsw/i<N>`, or `STACK_INSTANCE_HOME`), written by the stack: generated `POSTGRES_PASSWORD` and `DJANGO_SECRET_KEY` once (kept until `teardown`), and the instance's hosts and origins (the address keys) rewritten at every start, every other line kept. Only `JSW_UI_CHECK_USER`/`_PASSWORD` are read from main's `.env.local` (through the environment, never argv) | no secret is shared, and the values are the instance's own |
| UI-check staff user | in main's DB if made by hand | created or updated at every start from main's `JSW_UI_CHECK_*` (skipped when unset) | a browser check can log in |
| Python venv | `jira-sdlc-web/venv` (Python 3.14, `uv venv`) | **own copy**: the worktree's `jira-sdlc-web/venv`, made at bootstrap with `uv venv --python 3.14` and `uv pip install -r backend/requirements.txt -r pipeline/requirements.txt` (hard links from uv's cache) | the user's choice: a branch that changes a requirements file must not touch main's venv |
| `frontend/node_modules` | installed with `yarn` | **copied in** from main (`cp -a`) at bootstrap, when missing | cheap, and a lockfile change gets its own install in the worktree |
| Dagster home | `jira-sdlc-web/pipeline/.dagster_home` | **own copy**: `$H/dagster_home` | per-instance daemon state |
| PID files and logs | `jira-sdlc-web/logs/stack/` | **own copy**: `$H/run`, `$H/logs` (logs kept after teardown) |  |
| Data root (`JSW_DATA_ROOT`, transcript copies) | `jira-sdlc-web/data/` (≈2.7 GB: `conversations/`, `backups/`) | **copied in**: the worktree's `jira-sdlc-web/data/` (the default, `REPO_DIR/data`). At the first start `data/conversations/` is hard-linked from main's (`cp -al`). `backups/` is not copied | the copied `Conversation` rows' `copy_path` points into it. The syncs replace a file by unlink + link (or copy), never writing through a link, so main's files are safe. Same filesystem (`/`) |
| `JSW_INSTANCES_HOME`, `JSW_RUNS_ROOT` | unset | **own copy**: `$H/instances`, `$H/runs` (set by the stack, not read by the app yet) |  |
| Plugin scripts (`JSW_PLUGIN_ROOT`) | the workspace's `jira-sdlc-plugin/plugins/jira-sdlc` (the settings' default: the sibling member) | **own copy**: the worktree's own `jira-sdlc-plugin` member (the same default resolves there), on the issue branch when the issue touches it, else on the workspace's recorded commit | an issue that changes a script and its parser is tested together. The installed copy in `~/.claude/plugins/cache/` is never used |
| Registered projects' checkouts, their Jira sites and GitHub repos | read by the syncs | **shared**: the copied DB registers the same projects, so the instance's syncs read the same checkouts and call Jira with each project's own `.jst/` tokens (GETs only). They are written only by a Setup action a tester confirms in the instance UI (`git push` of a base branch, a Jira scratch issue) | these are the real projects, and there is only one of each |
| `~/.claude/projects`, the Muse store (`~/.local/share/muse/sessions`) | read by the conversation syncs | **shared**, read-only | the transcripts on this machine |
| Docker daemon | used | **shared** |  |
| Plugin `website/node_modules` | not installed by the stack | **absent** | the docs site is not run by the stack |

## Diagram

```mermaid
flowchart LR
  subgraph main["Main checkout (127.0.0.1)"]
    m_web["frontend :8790"] --> m_api["api :8590"]
    m_dag["dagster :8690"]
    m_api --> m_db[("jsw-postgres :53190")]
    m_dag --> m_db
    m_api --> m_plugin["jira-sdlc-plugin scripts"]
    m_dag --> m_plugin
  end
  subgraph inst["Issue worktree (instance N, iN.localhost)"]
    i_web["frontend :23000+4(N-1)+2"] --> i_api["api :23000+4(N-1)"]
    i_dag["dagster :23000+4(N-1)+1"]
    i_api --> i_db[("own Postgres, copy of main jsw")]
    i_dag --> i_db
    i_api --> i_plugin["worktree plugin scripts"]
    i_dag --> i_plugin
  end
  m_db -. "pg_dump at first start" .-> i_db
  projects["registered projects: checkouts, Jira, GitHub"]
  transcripts[("~/.claude/projects and Muse store")]
  m_plugin --> projects
  i_plugin --> projects
  m_dag --> transcripts
  i_dag --> transcripts
```

## Instances and ports

The project's decisions, which `jira-sdlc-web/stack.d/resources.conf` holds (and this workspace's copy of it); JSW-136
moved them to the stack plugin's defaults (JSW-135).

| Decision | Value | Why |
| -- | -- | -- |
| Issues' worktrees | `16-31` | the default: sixteen at once |
| Playgrounds | `8-15` | the default |
| Jobs | `4-7` | the default: the app's job environments |
| Trials | `2-3` | the default |
| Long-running services | 3: api, dagster, frontend | what an instance reaches by address on the host; its Postgres is on the instance's own network, no host port |
| Ports per instance | 4 | 3 rounded up to a power of two: one spare for a service added later |

## What the stack needs from the host

- **The values**, from `jira-sdlc-web/stack.d/resources.conf`: `NAME_PREFIX=jsw`, `DB_PORT=53190`,
  `API_PORT=8590`, `DAGSTER_PORT=8690`, `FRONTEND_PORT=8790`, `SUBNET=10.231.0.0/16`,
  `ISSUE_RANGE=16-31`, `PLAYGROUND_RANGE=8-15`, `JOB_RANGE=4-7`, `TRIAL_RANGE=2-3` (stack contract 4:
  aligned blocks, one CIDR each), `PORT_BASE=23000`, `PORT_COUNT=128`, `PORTS_PER_INSTANCE=4`
  (*Instances and ports*), `SHARED_PORTS=53190` (the main Postgres an instance's first start copies).
  Chosen clear of ControlFreak (10.229/16, 21000-), CTA (20000-), THS (22000-) and sublimationapp
  (10.222.x) (`docs/architecture.md` §7, §10).
- **Per instance** (JSW-30): the services on 127.0.0.1 at `23000 + 4(N-1)` (api), `+1` (Dagster),
  `+2` (frontend), `+3` spare, named `i<N>.localhost`. Postgres on its own /24 (10.231.N.0/24) at .20:5432, no
  host port. `./stack` hands out N itself (stack contract 4): an issue worktree's is the lowest free N of
  `ISSUE_RANGE` (`./stack start --instance auto --kind issue`, the executor), a job's of `JOB_RANGE` (`--kind job`, the
  app), a playground's of `PLAYGROUND_RANGE` (`./stack clone`). N's home's owner file is the one record of it, read
  back with `./stack status --instance auto` and by the app, never recomputed from the key.
- **Names it makes**. Main: compose project `jsw`, container `jsw-postgres`, volume `jsw_pgdata`.
  Instance N: compose project `jsw-i<N>`, container `jsw-i<N>-postgres`, volume
  `jsw-i<N>_pgdata`, network `jsw-net-i<N>`, home `~/.local/state/jsw/i<N>`.
- **The root `./stack`** (stack contract 4) has the main checkout's verbs (`clone`, `discard` and `update`: the stack
  plugin's `stack.d/main.sh`, unchanged, with the root's hooks for `update`; and the workspace's own `land`), over the
  members in `stack.d/stack.conf`'s `MEMBERS`, reads `jira-sdlc-web/stack.d/resources.conf` (the workspace has no copy
  of its own), and delegates every other verb to `jira-sdlc-web/stack` in the same checkout,
  passing `STACK_MAIN_CHECKOUT=<workspace main checkout>/jira-sdlc-web` (from its own `STACK_MAIN_CHECKOUT`, else the
  contract's `main_worktree`: the git common dir's parent). `STACK_INSTANCE_HOME` reaches the member as it is.
- **Prerequisites** (the member's step "Check the host"): git, Docker with compose v2, `curl`, `ss`, `setsid`, Python
  3.14 and `uv` (`~/.local/bin/uv`), Node and `yarn` under `JSW_NODE_BIN` (default
  `~/.local/share/fnm/aliases/default/bin`). Main's
  `frontend/node_modules` installed. The worktrees folder on the same filesystem as main's
  `jira-sdlc-web/data/` (hard links). Both are on `/` today.
- **Shared services the main checkout must have running**: `jsw-postgres`, but only at an
  instance's first start (the `pg_dump` source). Checked before the copy, and the start fails
  with a clear message when it is down. After that an instance needs nothing from main at
  runtime. Its port is `SHARED_PORTS`, which the trial checks before it starts anything.

## What can be checked with nothing running

The checks need the worktree's venv and `node_modules`, which `./stack bootstrap --instance auto --kind issue` provides
without starting a service.

- `jira-sdlc-web`: `cd backend/server && ../../venv/bin/pytest -q` (settings_pytest: in-memory
  SQLite, no Postgres). `DAGSTER_HOME=$(mktemp -d) venv/bin/dagster definitions validate -m pipeline.definitions`.
  `ruff check . --exclude venv` (ruff from PATH, not in the venv). `cd frontend && yarn test:run && yarn lint && yarn build`.
- `jira-sdlc-plugin` (from the member): `claude plugin validate .`, `bash scripts/check-skill-size.sh`,
  `bash scripts/check-repos.sh`, `bash scripts/check-ensure-local-env.sh`, `check-doc-links.sh`.
  The docs site: `cd website && npm ci && npm run build`. The plugin's `AGENTS.md` → *Validating a
  change* says which to run for what.
- **Need the instance running**: anything through the browser or the API (a screen, the Setup
  tab's statuscheck run, a sync triggered from Dagster). Nothing in the test suites needs a service.

## Changes to the existing stack

| Today | Decided | Why |
| -- | -- | -- |
| an instance's `jsw` database starts empty and is migrated | at the first start (no volume yet), restore a `pg_dump` of main's `jsw` from `jsw-postgres`. Mark `queued`/`running` `StatusCheck` and `SetupAction` rows `failed` (copied from main, not run here). Then migrate. `jsw_dagster` stays empty. Later starts keep the instance's data | the user's choice. Clearing the rows keeps the instance's `setup_queue` sensor from repeating main's pushes and Jira writes |
| no transcript copies in an instance: its data root is the worktree's empty `jira-sdlc-web/data/` | at the first start, `cp -al` main's `data/conversations/` into the worktree's `jira-sdlc-web/data/conversations/` (not `backups/`) | the copied DB's `copy_path`s point there |
| an instance runs main's `venv/bin/python` and `venv/bin/dagster` (`PY="$MAIN/venv/…"`) | bootstrap makes the worktree's own `jira-sdlc-web/venv` (`uv venv --python 3.14`, `uv pip install -r backend/requirements.txt -r pipeline/requirements.txt`). `PY` and `DAGSTER_BIN` point there | the user's choice: requirements changes stay in their branch |
| `main_worktree()` takes the git common dir's parent only when it is named `.git`. Inside a member (`<ws>/.git/modules/jira-sdlc-web`, or `<ws>/.git/worktrees/<wt>/modules/jira-sdlc-web` in an issue worktree) it returns nothing, so `start --instance N` refuses unless `STACK_MAIN_CHECKOUT` is set | the root `./stack` always passes `STACK_MAIN_CHECKOUT=<workspace main>/jira-sdlc-web`. The member's own fallback stays for the member cloned alone | a plain bug in the submodule layout |
| ranges issues 64-127, playgrounds 128-191, jobs 192-223, the trial 224-239; `PORTS_PER_INSTANCE=3`, `PORT_COUNT=1000` | *Instances and ports*: the stack plugin's default ranges (2-31), 4 ports per instance, a block of 128 (23000-23127, `PORT_BASE` kept); a checkout already holding an N outside them keeps it until its teardown | sixteen issues at once is plenty on one machine, and a small block leaves the port range to other projects (JSW-134) |
| stack contract 2: the jira-sdlc executor picks an issue's N with the plugin's own helper (`64 + key mod 64`), `.jst/bootstrap.sh` starts it and `.jst/teardown.sh` tears it down; the stacks read `CF_*` | stack contract 3 (JSW-133): `./stack start --instance auto` with `--kind issue` or `--kind job` takes the lowest free N; `teardown` frees it; `STACK_INSTANCE_HOME`, `STACK_MAIN_CHECKOUT`, `STACK_WORKTREES_DIR`; the members from this document's `Members:` line; the hooks removed | the stack plugin's contract: `./stack` needs no host |

## Before the build

none

## Open questions

none

## Notes

- **An instance's Dagster schedules are on from the start**, and with a copied DB they sync
  every registered project. Each running instance adds its own Jira GETs (every 15 min and a
  nightly full sync) with each project's executor token, plus git and transcript reads. Stop an
  instance when you're done with it. A Setup action confirmed in an instance's UI reaches the real
  project (a `git push`, a Jira scratch issue), exactly as from main.
- `jira-sdlc-web/README.md` says `JSW_PLUGIN_ROOT` defaults to `~/src/skills-dev/claude-code-plugins`.
  The settings now default to the sibling workspace member and use that path only outside the
  workspace.
- The README's quickstart doesn't say how `venv/` is made, only "Python 3.14, made with `uv venv`"
  and the two requirements files. `ruff` isn't in the venv (it's on PATH).
- Playgrounds (`docs/architecture.md` §7: `./stack clone <name>`, no issue) are built since item 410: they draw
  from their own range, `PLAYGROUND_RANGE`, and `./stack discard <name>` removes one.
- `frontend/node_modules` is copied from main only when missing. A branch that changes
  `package.json`/`yarn.lock` needs `yarn install` in the worktree.

## Release

Written by /stack:release's decisions (JSW-143); `.github/release/release.sh release-config` (`release-all.yml`) reads
them from `stack.d/stack.conf` (`RELEASE_BUMP`, `RELEASE_MEMBERS`).

| Decision | Value | Why |
| -- | -- | -- |
| Default bump | `minor` | the release workflows' default; a Release all run may name another |
| Members released with the workspace | `jira-sdlc-plugin jira-sdlc-web`, in that order | the plugin first: the web app's contract tests read its contracts at the pin (AGENTS.md, *Releases*) |
| Credential | `RELEASE_MEMBERS_TOKEN`: Contents and Pull requests write, Actions read, on the members and the workspace | Release all cuts each member itself (pushes its release branch, opens and merges its PR) in another repo, which the built-in token can't; it starts no member workflow, so no Actions write; the workspace's release PR is then opened with it, so its Contracts check runs on the released set |
| Workflows | `cut-release.yml`, `release.yml`, `release-all.yml` here; the pair in each member | copied unchanged from the stack plugin's templates (`check-release.sh --copies`) |

## Changes

- 2026-11-24 jst-survey: written. Asked: the instance DB (a copy of main's), the venv (own per
  instance), the docs site (not run by the stack).
- 2026-12-13 JSW-133: moved to `stack.d/STACK.md` for stack contract 3, its `Members:` line added (every
  submodule), the hooks gone.
- 2026-12-13 JSW-133 (review of run 722): the root's `clone`, `discard` and `update` are the stack plugin's
  `stack.d/main.sh` with the root's hooks, the main checkout found by `main_worktree`; `SHARED_PORTS`; the host check is
  the member's.
- 2026-12-14 JSW-136: *Instances and ports*, the stack plugin's defaults: ranges 2-31, 4 ports per instance, a block
  of 128.
- 2026-12-14 JSW-140: the plugin repo is `sdlctools/plugins`, its docs site `sdlctools.github.io/plugins`: the
  docs-site 404 note is gone from *Notes*.
- 2026-12-15 JSW-143: the *Release* section (/stack:release's decisions), and `release-all.yml` beside the pair.
- 2026-12-16 JSW-147: *Branches*, this repo's base and production branch, which the release workflows read
  (`.github/release/release.sh branches`); the copies name no branch any more. Each member records its own, in its own
  document (one record per repo).
- 2026-12-16 JSW-151 (stack contract 4): the members, branches and release decisions move to `stack.d/stack.conf`;
  this document is prose. `.gitmodules` names no branch (each member's base is its own `stack.conf`'s), and the
  workspace's copy of `stack.d/resources.conf` is gone (its callers read `jira-sdlc-web/stack.d/resources.conf`). The
  two lines below stay only until the main checkout runs a plugin, a web app and a root `./stack` with JSW-151
  (`./stack update` after it lands): those older ones read the members and this repo's branches from them.

## Transitional (JSW-151)

Members: jira-sdlc-plugin jira-sdlc-web

Branches: . base=development production=main
