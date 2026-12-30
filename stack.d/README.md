# This app's stack

Pattern: `submodule-workspace` with one member as the whole app (`spa-api` plus a Dagster worker, in
`jira-sdlc-web`). The root `./stack` checks the host and hands every verb to `jira-sdlc-web/stack`.
Written by jst-stack on 2026-11-24 from `.jst/STACK.md` at `a48e169`. The human's answers: an
instance's database is a copy of main's, each instance gets its own venv, the plugin's docs site
isn't run, and the trial was run. Moved to stack contract 3 by JSW-133 (from `stack.d/STACK.md`): `./stack` hands out
its own instance numbers (`--instance auto --kind issue|job`), the members come from `stack.d/STACK.md`'s `Members:`
line, the contract's variables are `STACK_*`, and there are no per-checkout hooks. Moved to stack contract 4 by JSW-151:
the members, branches and release decisions in `stack.d/stack.conf` (`STACK.md` is for people only), each member's base
from its own `stack.conf` (`.gitmodules` names no branch), no `resources.conf` of the workspace's own (the root reads
`jira-sdlc-web/stack.d/resources.conf`), `main.sh`, `lib.sh` and the release files copied again.

| File | What it holds |
| -- | -- |
| `../stack` | the contract's wrapper (`# stack-contract: 4`): every instance verb, with its arguments (`--instance N` or `auto`, with `--kind issue` or `--kind job`), goes to `jira-sdlc-web/stack` (`exec`), with `STACK_MAIN_CHECKOUT` set to the member's (`STACK_INSTANCE_HOME` passed as it is); the member checks the host (bootstrap, start) and hands out the numbers. `./stack help` (or an unknown verb) prints every verb, this wrapper's too. Its main checkout's verbs, over `stack.conf`'s `MEMBERS`: `clone <name>`, `discard <name> [--confirm]` and `update`, from `main.sh` with this file's hooks for `update` (`SERVICES`, `update_needs`: `uv pip install`/`yarn install`/`npm ci` for changed pins, the member's own `install_xstate` for `backend/xstate`'s, and a member the pull added checked out, `update_migrate`, `update_running`, `update_busy`: Dagster's one busy check, `jira-sdlc-web/pipeline/busy.py`, JSW-97, never restarting it while a run a restart would kill is queued or running, or while that can't be read, `update_restart`: the member's `restart`); and the workspace's own `land [--push]` (one `land <members>: …` commit moving the gitlinks to the members' pushed commits). Every verb first refuses a bad `resources.conf` (the member's: `check_ranges`); the main checkout is the contract's `main_worktree` (the git common dir's parent), never git's worktree list |
| `check-main-verbs.sh` | the root's `clone`, `discard` and `update` regression checks (JSW-129), in a scratch workspace with a fake member stack and a scratch HOME (the real instance homes untouched): a step's own exit 3, every N taken meanwhile, the folder deleted by hand (a member named unlike its path, commits off the playground branch, a stash, the root detached), a member's other branches, a release tag on no branch (never counted), failed reads, a path git still lists (a failed clone never removes a worktree it didn't make), `WORKTREES_DIR` written with `..`; `update` through the hooks, refused from a worktree; a misaligned range refused before `clone`, `discard`, `update` and `land` touch anything. `bash stack.d/check-main-verbs.sh` from the workspace root |
| `lib.sh` | the stack plugin's example's helpers, unchanged: `read_conf`, `check_ranges`, `main_worktree`, `refuse` (what `main.sh` and the wrapper use), and `alive`, with which `update` reads the member's PID files (the same block as the member's `lib.sh`: `check-main-verbs.sh` compares them) |
| `main.sh` | the main checkout's `clone`, `discard` and `update`, and the members (`members`, the stack plugin's `stackconf_read`): the stack plugin's, copied unchanged (the plugin's fixes reach the workspace by copying it again); the wrapper supplies `update`'s hooks |
| `stack.conf` | the survey's machine-read values (stack contract 4): `MEMBERS`, which every reader takes the members from, this repo's branches, the release's bump and members |
| `STACK.md` | the survey's document, for people: the decisions this stack is built from, and why |
| `../jira-sdlc-web/stack` | the verbs, each a list of named steps (`status`, `start`, `stop [--infra]`, `teardown`, `bootstrap`, `restart [--force]`, `logs`, `new-secret-key`), `--instance auto` (the lowest free N of the kind's range, recorded in its home's `owner` file; `teardown` frees it); `restart dagster` (and `restart all`) is refused (exit 3 busy, 4 unknown) while `pipeline/busy.py` reads work a restart would kill, `--force` restarting anyway |
| `../jira-sdlc-web/stack.d/station.sh` | `./stack autostart` (the app starts with the PC, updated first), the backup before a migrate, the record an update leaves: the root's `update` runs through it, and hands `autostart` to the member. How it works: `jira-sdlc-web/stack.d/README.md`, *Starting with the PC* |
| `../jira-sdlc-web/stack.d/lib.sh` | the helpers (named steps, `read_conf`, the instance numbers, PID files, waits) |
| `../jira-sdlc-web/stack.d/resources.conf` | the host resources, the workspace's too (it has no copy of its own: the root `./stack`, the trial and the web app's Resources page read this one) |
| `../jira-sdlc-web/stack.d/main.sh` | the member's own `clone`, `discard` and `update` (the stack plugin's, unchanged), for the member cloned alone |
| `../jira-sdlc-web/stack.d/compose.instance.yml` | an instance's Postgres |
| `../jira-sdlc-web/ops/docker-compose.yml` | the main checkout's Postgres |

The root's `lib.sh` and `main.sh` are the stack plugin's example's (`/stack:build`'s writing guide: take them
unchanged), not the member's: the member's helpers stay where its stack needs them when the member is cloned by itself.

## Services

| Service | Runs | Main checkout | Instance N | Ready when |
| -- | -- | -- | -- | -- |
| postgres | `postgres:17` in Docker | `jsw-postgres`, 127.0.0.1:53190 | `jsw-i<N>-postgres`, 10.231.N.20:5432 on `jsw-net-i<N>`, no host port | compose healthcheck `pg_isready -h 127.0.0.1 -U jsw -d jsw`: over TCP, which the image's temporary server of a new volume doesn't answer |
| api | `venv/bin/python manage.py runserver 127.0.0.1:<port>` | 127.0.0.1:8590 | `i<N>.localhost:<23000 + 4(N-1)>` | `GET /status/health/` → 200 |
| dagster | `venv/bin/dagster dev -m pipeline.definitions -h 127.0.0.1 -p <port>` | 127.0.0.1:8690 | `i<N>.localhost:<api + 1>` | `GET /server_info` answers |
| frontend | `yarn dev` (Vite, `JSW_BIND_HOST`, `JSW_FRONTEND_PORT`, `JSW_API_ORIGIN`) | 127.0.0.1:8790 | `i<N>.localhost:<api + 2>` | `GET /` → 200 |

## What an instance shares and what it gets

| Asset | Shared or isolated | Why | How |
| -- | -- | -- | -- |
| ports, name | isolated | two processes can't bind one address and port, and cookies are scoped by host, not port | three loopback ports per instance from the `PORT_BASE` block (`PORTS_PER_INSTANCE=4`: the three, rounded up to a power of two), named `i<N>.localhost`, which browsers resolve to loopback. Django answers only to that name, so each instance's sign-in is its own (JSW-30, `../jira-sdlc-web/stack.d/README.md`). Postgres stays on the instance's network |
| `jsw` database | isolated, a copy | the human's choice: real data at once. A branch's migration must not reach main | first start only: `pg_dump` of main's `jsw` restored in one transaction, then `queued`/`running` `StatusCheck` and `SetupAction` rows marked `failed`, then `migrate`. Kept until `teardown` |
| `jsw_dagster` database | isolated, empty | main's run history and queued runs must not run again | created in the instance's Postgres |
| venv | isolated | the human's choice: a requirements change stays in its branch | `uv venv --python 3.14` + `uv pip install -r backend/requirements.txt -r pipeline/requirements.txt` into the checkout's `jira-sdlc-web/venv`. A stamp holds the requirements' hash, so a changed file reinstalls |
| `frontend/node_modules` | isolated, copied | per checkout | `cp -a` from the main checkout when missing. A lockfile change needs `yarn install` in the worktree |
| XState (`jira-sdlc-web/backend/xstate/node_modules`) | isolated | a branch's version stays in its branch | `yarn install --frozen-lockfile` there, by the member's `start` and `restart` (a stamp holds the lockfile's hash) and by `update` when the lockfile changed (`../jira-sdlc-web/stack.d/README.md`) |
| transcript copies (`data/conversations`) | hard links | the copied rows' `copy_path`s point there. The syncs replace a file by unlink + link, never writing through one | `cp -al` from main's `data/conversations` into a temporary name, then `mv`. `data/backups` isn't copied |
| env file, PID files, logs, Dagster home | isolated | per-instance secrets and state | `$H` = `STACK_INSTANCE_HOME`, else `~/.local/state/jsw/i<N>` |
| plugin scripts (`JSW_PLUGIN_ROOT`) | the checkout's own | an issue that changes a script and its parser is tested together | the settings' default: the sibling `jira-sdlc-plugin` member |
| registered projects (checkouts, Jira, GitHub), `~/.claude/projects`, the Muse store | shared | there is one of each | read by the syncs. Written only by a Setup action a tester confirms |

## Seed data

A copy of the main database (real data, confirmed by the human in `stack.d/STACK.md`), with queued and
running jobs marked failed. `jsw_dagster` starts empty.

## Ignored files the app needs

| Path (in the main checkout) | Secret? | How the instance gets it | Per-instance keys rewritten |
| -- | -- | -- | -- |
| `jira-sdlc-web/backend/.env.local` | yes | not copied: the instance writes its own `$H/env` (`0600`) with generated secrets. Only `JSW_UI_CHECK_USER`/`JSW_UI_CHECK_PASSWORD` are read from it, through the environment | all of them (Postgres host/password, `DJANGO_SECRET_KEY`, hosts, origins, URLs, Dagster home) |
| `jira-sdlc-web/frontend/node_modules` | no | copied | none |
| `jira-sdlc-web/data/conversations` | no (transcripts) | hard-linked | none |

## Shared services that must already run

The main checkout's Postgres (`jsw-postgres`), only at an instance's first start (the copy's
source). It's checked with `pg_isready` in the step "Copy the main database" and started with
`./stack start` in the main checkout. After that an instance needs nothing from main. Its port is `SHARED_PORTS`
in `resources.conf`, which the trial checks before it starts anything.

## Host prerequisites

Each row is a check in the step "Check the host" (`jira-sdlc-web/stack`'s, for `bootstrap` and `start`: the root
hands those verbs to it).

| What | Check |
| -- | -- |
| git | `git --version` |
| Docker Engine, usable without sudo | `docker info --format '{{.ServerVersion}}'` |
| Docker Compose v2 | `docker compose version` |
| curl | `curl --version` |
| ss (iproute2) | `ss -V` |
| setsid (util-linux) | `command -v setsid` |
| uv (instance) | `$JSW_UV`, else `~/.local/bin/uv --version` |
| Python 3.14 through uv (instance) | `uv python find 3.14` |
| Node + Yarn through fnm (instance) | `$JSW_NODE_BIN`, else `~/.local/share/fnm/aliases/default/bin/{node,yarn}` exist |
| The main checkout's `frontend/node_modules` (instance) | the directory exists |

## Trial notes

The trial copies main's `jsw` database (about 20 MB), so main's Postgres must be running. While an
instance runs, its Dagster schedules are on. A trial or instance that lives past a quarter hour
syncs the registered projects too: Jira GETs, git and transcript reads.
