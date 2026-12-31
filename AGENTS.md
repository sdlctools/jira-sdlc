# AGENTS.md — the jira-sdlc workspace

This repository is a **workspace**: it holds no code of its own, only its member
repositories as git submodules, the jira-sdlc configuration they share (`.jst/`), and
these rules. The members are tied together: the web app is driven by the plugin's
scripts and shows the data the plugin's skills produce, so work on one often needs the
other.

| Member | Repository | What it is | Its own rules |
| -- | -- | -- | -- |
| `jira-sdlc-plugin/` | `sdlctools/plugins` (public) | the Claude Code plugin marketplace with two plugins: **jira-sdlc** (`plugins/jira-sdlc/`: the assigner, executor and reviewer skills, `jst-install`, and their scripts) and **stack** (`plugins/stack/`, JSW-131: `/stack:survey` and `/stack:build`, which give any project a `./stack` under stack contract 3, with or without jira-sdlc; see *The stack* below; and `/stack:release`, JSW-143, its release workflows: see *Releases*) | `jira-sdlc-plugin/AGENTS.md`, `plugins/stack/README.md` |
| `jira-sdlc-web/` | `sdlctools/jira-sdlc-web` | the web control plane (Django + Dagster + React) for every jira-sdlc managed project | `jira-sdlc-web/AGENTS.md`, `jira-sdlc-web/frontend/CLAUDE.md` |

A member's rules bind inside that member. Read them before changing anything there; this
file only covers what spans both. (Settle, the state machines' engine and tools in `sdlctools/jira-sdlc-machines`, was
a third member until JSW-141 removed it for the first release; it can come back with a machine editor adopted for the
platform.)

## The system at a glance

```
            you / a coding assistant session
                         │  /jira-sdlc:jira-task-assigner → executor → reviewer
                         ▼
 jira-sdlc-plugin   skills + scripts (jira.sh, gh.sh, statuscheck.sh, repos.sh)
                         │ write
                         ▼
 the world          Jira issues · git branches and worktrees · GitHub PRs ·
                    session transcripts (~/.claude/projects, the Muse store)
                         │ read (Dagster syncs, every 15 min)        ▲ runs the plugin's
                         ▼                                           │ scripts (onboarding)
 jira-sdlc-web      Django + Postgres (read model, events) ─ React UI (:8790)
```

- **The plugin** is the process: the assigner plans a request into Jira issues, branches and
  worktrees; the executor implements one issue in its worktree and opens its PR; the reviewer
  reviews and lands the set. `jst-install` sets a project up. Every project-specific value
  comes from that project's `.jst/` (never hardcoded in a skill).
- **The web app** is a read model plus a launcher: Jira and git stay the system of record; it
  syncs them, profiles the sessions' transcripts (tokens, turns, tools per skill run), and
  shows every managed project together. Onboarding writes a project's `.jst/` and shows
  statuscheck as its checklist. Next on its build order: instances, then starting and
  following skill runs from the browser (`jira-sdlc-web/docs/architecture.md` §11).

## The contract between the members

The web app runs the plugin's scripts (from the sibling member; `JSW_PLUGIN_ROOT` overrides) and parses what they
and its skills print. **Each interface it parses is a contract file** in
`jira-sdlc-plugin/plugins/jira-sdlc/skills/_shared/contracts/` (its README is the format), and the source carries a
`contract: <name>` line: a change to one is a change to both members, made in one issue, with its file. CI checks
them: the plugin's `scripts/check-contracts.sh`, the web's `core/tests/test_contracts.py` at its pin
(`JSW_PLUGIN_REF`), and this workspace's `.github/workflows/contracts.yml` on the landing PR, at the recorded pair
(the landing queue merges the landing PR only once it is green, JSW-88)
(secret `JSW_WEB_READ_TOKEN`). The app's API as `jsw.sh` calls it is `jira-api-reference.md` §14; hub to station,
`jira-sdlc-web/docs/stations.md`. The app also reads Claude Code's transcript folders
(`~/.claude/projects/<encoded path>`) and the Muse store, in its conversation sync.

## The stack: this workspace's instances

Every checkout of this workspace runs its own copy of the app through `./stack`, the stack plugin's contract 4
(`jira-sdlc-plugin/plugins/stack/skills/_shared/contract.md`; this workspace moved to contract 3 with JSW-133, to 4 with
JSW-151):

- **`./stack`** (the root) hands every instance verb to `jira-sdlc-web/stack` (the whole app is that member, which has
  its own `./stack` and `stack.d/`, contract 4 too, for the member cloned alone; it checks the host, and its
  `stack.d/resources.conf` is the only one: the workspace has no copy, its callers read the member's). The root has the
  main checkout's verbs, over the members: `clone <name>` / `discard <name>` (a playground) and `update`, the stack
  plugin's `stack.d/main.sh` copied unchanged with the root's hooks, and the workspace's own `land`.
  `stack.d/README.md` says what it decided; `stack.d/check-main-verbs.sh` checks clone, discard and update.
- **`stack.d/stack.conf`** holds the values scripts read (stack contract 4, JSW-151): `MEMBERS`, the one place
  `./stack`, the trial, `/stack:build`, `repos.sh`, statuscheck and the web app read the members from (`.jst/`'s
  `JST_MEMBERS` is retired), the branches and the release decisions; each member has its own (`MEMBERS=none`, its own
  branches: `./stack clone` cuts each member's playground branch from it; `.gitmodules` names no branch).
  **`stack.d/STACK.md`** is the survey's document, for people (under `.jst/` until JSW-133): the decisions the stack is
  built from, and why.
- **Instance numbers are `./stack`'s own.** In an issue worktree, `./stack start --instance auto --kind issue` takes the
  lowest free N of `ISSUE_RANGE` (16-31) and records it (N's home's `owner` file, `~/.local/state/jsw/i<N>`);
  `./stack status --instance auto` names it; `./stack stop --instance auto` then `./stack teardown --instance auto`
  frees it. Without `--instance` a verb is the main checkout's, and refused in a worktree; an N another existing checkout
  holds is stopped only from there. A job takes `--kind job` (4-7), a playground its N from `clone` (8-15). There are no hooks: the
  executor's step 1a, the reviewer's cleanup, the QA skill and the web app run these verbs themselves
  (`.jst/bootstrap.sh` and `.jst/teardown.sh` are gone).
- **`/stack:survey` and `/stack:build`** regenerate it (and **`/stack:release`** the release workflows, JSW-143): run them from this checkout's plugin
  (`claude --plugin-dir jira-sdlc-plugin/plugins/stack`), or from the app's Stack tab. They never push: each commits on
  a local branch (`stack/survey`, `stack/build`, `stack/release`, members first), which jira-sdlc delivers (`repos.sh deliver`, the
  Stack tab's runs do it) as PRs into `development`. `/stack:build` ends with the trial (the stack plugin's
  `stack-trial.sh --ref <sha>`, from the main checkout): the instance's whole lifecycle, then clone, discard and update
  in a scratch main checkout.

## Working in the workspace

- **Drive the app through `jsw`, never around it.** `jsw.sh --help`
  (`jira-sdlc-plugin/plugins/jira-sdlc/skills/_shared/scripts/posix/`) is the list of what a session can do:
  `status`, `issue`, `run`, `run show`, `run cancel` and `run resume` (the way on for any run that stopped, JSW-177), `run relink` (a finished run's record read from the world again, JSW-128), `wait RUN --until ask|end`, `ask answer`, `approve`, `backlog`, `epic`, `events`, `merge`, `recap`, `lead instructions|handover|brief|thread` (`thread`: the open threads the app keeps for the lead, backlog 992), `playground list|chat|say` (a playground's live session, JSW-124).
  Start a session that will act on the app with `jsw.sh whoami`; if it answers nobody or a 401 (a manager's token
  expired: 12 h unless it was made for more; a conversation that isn't the bound one; a lead handed over),
  sign in before anything else, never fall back silently: `jsw.sh login --request [--scopes read,run,…]` prints a link
  and a check code, show the user both in the chat, and `jsw.sh login --wait` in the background gets the token once they
  allow it (nothing to copy; `--again` asks for the rights this conversation had, also when `jsw` says its session ends
  soon). The lead alone has its own start line instead. **The lead is one conversation**
  (JSW-55): the user makes it in Settings → Lead and starts it with the line shown there (JSW-56: the standing
  instructions and the previous lead's handover brief on it, JSW-59: no code while that lead has none, unless the user starts without it); it has no expiry, plans with the user with no seat to take, and
  reads what it may do in the user's place from `whoami`'s away grant each time, never from its memory or a handoff.
  Its handover is a brief written into the app (`/jira-sdlc:handover`), never a local file. Any other session's token is its own conversation's
  (`jsw` keeps one per conversation), from the link the user allows, or a start code from Settings → Agents.
  **[`docs/agent-operations.md`](docs/agent-operations.md) maps every operation to its official route** (a verb, an
  API call, a project command) or, for a gap, the route to use until there is one, with its backlog item; read it
  before acting by hand. Don't poll the database, answer cards or read runs through `manage.py shell`: it skips every
  rights check and records only a free-text name. A session that does something by hand says so, and adds the row
  (and a backlog item for a gap) if it's missing; an issue that adds a verb or an endpoint updates its row. A tip in
  a handoff or a memory that names a manual route may predate the verb that replaced it: check the map first.
- **Jira project `JSW`** (`.jst/jira-sdlc-tools.env`) tracks work started here, in either
  member. The jira-sdlc scripts find the project root as the outermost repository with a
  `.jst/`, so from anywhere in this workspace they use this one, not the plugin member's own
  `.jst/` (`JST`, which still applies when the plugin repo is worked on by itself, and holds
  the plugin's history).
- **The skills support members on planned work, single issues and stories** (JST-322,
  JSW-72): the assigner cuts the issue branch in each member an issue touches; the member
  pointers are moved by the lander (JSW-88, below). A story's branch is cut in the workspace and each member it touches;
  its features are cut from it once the story machine reads them ready (`repos.sh next`; `repos.sh advance`
  cuts them), land into it, and the story lands into `development` once
  (`jira-sdlc-plugin/plugins/jira-sdlc/skills/_shared/stories-spec.md`, §19 the skills' part). A hotfix with members
  (JSW-149) is cut in the workspace and each member it touches from that repo's own production branch (each
  `stack.d/STACK.md`'s), each member's PR targets it, and the lander pins their merge commits on the workspace's hotfix
  branch, whose landing PR goes into the workspace's production (`jira-sdlc-plugin/docs/process/SDLC.md` §4); the
  back-merge into `development` stays `release.yml`'s.
- **One PR per change, based on `development`: never stack PRs.** When one change builds on
  another, open the second PR after the first merges, from a branch cut from the new
  `development`. A PR based on another PR's branch lands there if it is merged before GitHub
  retargets it, which it does only after the first merge deletes that branch: jira-sdlc-web#5
  was merged 23 s after #4 and landed on `feature/onboarding-runs`, and needed #6 to reach
  `development`. (A story's features' PRs into the story's branch are another matter: that base
  is the plan: a story's features land into its branch, the story once into `development`.)
- **Work done through the skills lands through the lander** (JSW-88). The reviewer only
  reviews and records (`jsw/review`, JSW-87). An issue's set is its member PRs plus, when the
  workspace has commits of its own, the workspace's PR (open it with the rest: it merges
  **last**). One merge decision covers the set: the app's landing queue (Merge, or `jsw merge`)
  merges the member PRs, runs the lander (`repos.sh land <KEY>`: the members' new pointers as
  one commit on the workspace's issue branch, `jsw/land` on it, the landing PR opened when there
  is none), waits for the landing PR's checks (the workspace's Contracts job on the recorded
  pair), then merges it. That job tests the recorded pair and nothing else, so before the members merge its red says
  nothing about the set: `.jst/`'s `JST_CI_AFTER_LAND` declares it (JSW-178), and it holds no member back; it is judged on
  the lander's commit. A workflow that also checks the workspace's own files is never named there. Headless: the user's `user.sh merge <KEY>` (a story: `user.sh land <STORY>`; JSW-91, behind its
  permission prompt, refused inside an app run) does it all in order; or by hand: merge the member PRs, `repos.sh land <KEY> --role reviewer` (or `repos.sh advance <KEY>`) from any checkout, then merge the landing PR once green. Then,
  in the main checkout, `./stack update` (it pulls each member **on the branch it is on**: switch
  a member left on an issue branch back to `development` first).
- **Member changes made by hand, outside the skills: `./stack update`, then
  `./stack land --push`** (main checkout). `land` commits the members' new pointers
  (`land <members>: …`) and pushes only when every commit ahead is a land commit.
- **Releases** (JSW-141, JSW-143): the workspace and each member run the stack plugin's generic release pair
  (`.github/workflows/cut-release.yml` and `release.yml`, the logic in `.github/release/release.sh`), and the workspace
  `release-all.yml` too: copies of `jira-sdlc-plugin/plugins/stack/skills/_shared/release/`, never edited here
  (`/stack:release` copies them again; `bash jira-sdlc-plugin/scripts/check-release.sh --copies . jira-sdlc-web` checks
  them). **Actions → Release all** ships the set: each member of `stack.d/STACK.md`'s `Release members:` line whose pin
  isn't released is cut by release-all itself (its `release/X.Y.Z` pushed, its release PR opened and merged, which
  starts the member's own `release.yml`) and its tag awaited (a released one is skipped, a failure stops it, a failed
  `release.yml` named by its run); it starts no workflow in a member, so a member's first release works too. Then the
  workspace's cut opens its release PR, listing each member's version, for you to merge. It needs the
  `RELEASE_MEMBERS_TOKEN` secret (Contents and Pull requests: write, Actions: read, on the members and the workspace),
  with which the release PR is also opened, so its Contracts check runs. By hand: release the members first
  (Actions → Cut release in each, then merge its draft PR): the workspace's cut pins each member at its
  latest `vX.Y.Z` tag, which must contain the commit `development` pins, or fails before pushing anything and names each
  member to release first. The app's Stack tab shows each repo's latest release and the members a workspace release
  pinned (read-only). The first release's order: the plugin (v0.11.0: its `development` is past v0.10.0 once
  JSW-141 lands), then jira-sdlc-web (v0.1.0), then the workspace's cut. Both members are public, so the cut reads their
  tags with no token; a `RELEASE_MEMBERS_TOKEN` secret that can read them is needed only once a member repo is private.
  The back-merge keeps `development`'s pins.
  The version lives only in tags: no version field or file anywhere. **The branches** live only in each repo's
  `stack.d/stack.conf` (JSW-147, JSW-151), one record per repo: `BASE_BRANCH` and `PRODUCTION_BRANCH`, and the
  workspace's names no member's. `release.sh` reads them (`branches <member>` in a checkout's member folder; Release
  all at the commit the workspace pins, refusing a member that records none), and the copies name no branch. jira-sdlc
  reads the same file (JSW-148: its skills, `repos.sh`, `pr_base`, statuscheck's `base_branch`/`production_branch` rows
  and the web app; a member's base is its own file's, not `.gitmodules`'): it reads no branch from `.jst/`, and a
  project with no record FAILs statuscheck, naming `/stack:survey` (each managed project is surveyed once: the app's
  Stack tab, or `jst-install`).
- **Push members before the workspace** (`push.recurseSubmodules=check` refuses otherwise):
  a workspace commit must never name a member commit its remote doesn't have. `land` pins only
  commits already on a member's origin.
- **Run the skills from this checkout of the plugin** when testing a plugin change:
  `claude --plugin-dir jira-sdlc-plugin/plugins/jira-sdlc`. The marketplace install is the
  plugin's default branch, which lags `development`.
- **Never read `.jst/jira-sdlc-tools.local.env` or a credential profile**
  (`~/.config/jira-sdlc/profiles/`, JSW-37): they hold the Jira role tokens and the GitHub
  PAT. Take values from statuscheck's rows (`credentials` names the source), and write them
  only through the web app (the secrets form, Settings → Credential profiles) or by hand.
  `.claude/settings.json` denies reading the profiles (the Read tool and the usual shell
  readers); it can't cover every command, so the rule still holds. This workspace names the
  `sdlctools` profile (`JST_CREDENTIALS` in `.jst/jira-sdlc-tools.env`); while a local env still
  sets the credential keys, those win.
- After pulling the workspace, `git submodule update --init` brings each member to the
  commit the workspace records; a member's own work happens on its branches as usual.
- **Git over SSH.** The members' and the workspace's remotes are private repos in the
  `sdlctools` org; on this machine git over HTTPS uses `gh`'s own login, which can't read
  them, so this clone's `origin` is `git@github.com:sdlctools/jira-sdlc.git` and the relative
  member URLs in `.gitmodules` resolve to SSH too.
- **CI through the Actions API.** The agents' GitHub PAT is fine-grained, and fine-grained
  tokens have no Checks permission: `gh pr checks` and `statusCheckRollup` fail with
  "Resource not accessible by personal access token". Read a PR's CI by its head commit:
  `gh.sh api "repos/<slug>/actions/runs?head_sha=<sha>"`, then the run's jobs (the `gh`
  contract file; the app's `core/landing.py` reads it the same way). The PAT stays as it is.

## Running and checking

|  | Command | Notes |
| -- | -- | -- |
| Web app | `./stack start` from the workspace root (`status`, `stop`, `logs <svc>`; `./stack help` lists every verb); in a worktree, `./stack start --instance auto --kind issue` (*The stack*, above) | API :8590, Dagster :8690, frontend :8790, Postgres :53190 (`stack.d/resources.conf`); data under `jira-sdlc-web/data/` (gitignored: transcript copies, backups) |
| Web tests | `cd jira-sdlc-web/backend/server && ../../venv/bin/pytest -q`; `cd jira-sdlc-web/frontend && yarn test:run && yarn lint && yarn build` | The backend's, `test_contracts.py` too, run XState in Node: `yarn --cwd jira-sdlc-web/backend/xstate install --frozen-lockfile` once (`./stack bootstrap` and `start` do it). `jira-sdlc-web/README.md` has the rest |
| Plugin checks | `claude plugin validate .`, `bash scripts/check-skill-size.sh`, `check-contracts.sh`, `check-repos.sh`, `check-machine.sh` (the story machine, JSW-86; `--bash32` reruns it under bash 3.2 in Docker), `check-doc-links.sh`, … from `jira-sdlc-plugin/` | `jira-sdlc-plugin/AGENTS.md` → *Validating a change* says which to run for what. On the hub, `check-mermaid.sh` and `render-diagrams.sh` fail every block (mermaid-cli's puppeteer has no Chrome of its own there): run them with `PUPPETEER_EXECUTABLE_PATH=/usr/bin/google-chrome` |
| Members' updates | skills' work: the lander (above), then `./stack update`; by hand: `./stack update`, then `./stack land --push` | `update` runs in the main checkout only: pull, install, migrate, restart what changed. `./stack land` records hand-made member changes' pointers (`land <members>: …`: not lander commits, `repos.sh land --check` refuses them) |
| Driving the app from a session | the lead: Settings → Lead, "New lead conversation", and run the line it shows once (the app's plugin, the standing instructions and the previous lead's brief on it; the skill logs in and shows the state); before the next one, `/jira-sdlc:handover` in the outgoing lead; another session: `bash jira-sdlc-plugin/plugins/jira-sdlc/skills/_shared/scripts/posix/jsw.sh login --request`, whose link the user opens and allows, then `jsw.sh login --wait` in the background (or `login --code <start code>`, Settings → Agents). Then `jsw.sh status`, `issue`, `run`, `wait`, `ask answer`, `approve`, `backlog`, `epic`, `events`, `merge`, `recap`, `lead` (`JSW_URL`, default the main app's :8590) | JSON on stdout, a reason on stderr, its exit codes in `jira-api-reference.md` §14; replaces `~/.local/share/jsw-tools/` (`watch-events.sh`, `runstats.py`, `runcost.py`) |
| Backlog (findings, follow-ups) | a session: `jsw.sh backlog add --project jira-sdlc-web --title …` (`list`, `show`; the triage, every other write on an item (`edit`, `merge`, `reject`, `reopen`, `done --issue KEY`, JSW-127) and requests are the lead's), which checks the `backlog` scope (JSW-100: the lead's, a manager's whose start code ticked it, a job's manager run's; never an executor's or a reviewer's run: what a run found is filed afterwards, by the lead or a job that re-reads it). `manage.py backlog` (main checkout, `jira-sdlc-web/backend/server`) stays the user's: it checks no rights and records a free-text `--by` | JSON on stdout, a refusal on stderr; its shape is in `jira-sdlc-web/AGENTS.md` (*The backlog from a session*). Findings go there, not into markdown; planning a request is the Backlog tab's Plan it |
| Healthcheck | `bash jira-sdlc-plugin/plugins/jira-sdlc/skills/_shared/scripts/posix/statuscheck.sh --role assigner` from the workspace root | read-only since JST-331; shows the `submodules` strategy and both members |

## Where to look

| Question | Read |
| -- | -- |
| This workspace's stack, its instances, regenerating it, its release workflows | *The stack* above, `stack.d/STACK.md`, `stack.d/README.md`, `jira-sdlc-plugin/plugins/stack/README.md` and its `skills/_shared/contract.md` |
| What the plugin does, its concepts, the three skills end to end | `jira-sdlc-plugin/plugins/jira-sdlc/README.md`, `jira-sdlc-plugin/docs/task-lifecycle/` |
| The branching and release process, CI | `jira-sdlc-plugin/docs/process/SDLC.md`, `docs/process/CI.md`; the release workflows: `docs/STEP-BY-STEP-INSTALLATION/first-tasks/create-a-release-cycle.md` |
| A project's `.jst/` keys, reading config safely | `jira-sdlc-plugin/plugins/jira-sdlc/skills/_shared/project-config.md` |
| `jira.sh`, branch naming, PR bases | `jira-sdlc-plugin/plugins/jira-sdlc/skills/_shared/jira-api-reference.md` |
| Workspaces with member repos (this layout) | `jira-sdlc-plugin/docs/submodules/` (`SUBMODULES.md`, `repos-sh.md`, `troubleshooting.md`) |
| Writing or changing a skill | `jira-sdlc-plugin/AGENTS.md`, `docs/contributing/skill-development-considerations.md` |
| Other coding assistants (Codex, OpenCode, …) | `jira-sdlc-plugin/INTEGRATIONS.md` |
| The web app's design, entities, syncs, onboarding, build order, decisions | `jira-sdlc-web/docs/architecture.md` |
| The web UI's design system and its rules | `jira-sdlc-web/frontend/CLAUDE.md`, `frontend/docs/design/README.md`, the gallery at `/dev/design` |
| The published plugin docs | the site built from `jira-sdlc-plugin/docs/` (URL scheme in `jira-sdlc-plugin/AGENTS.md`) |
| Following a session from the phone, push notifications when Claude is blocked | `docs/remote-control-mobile.md` |
| How a session does each operation on the app: the official route, or the one until there is one | `docs/agent-operations.md` |

## Outside this workspace (read-only references)

- `~/projects/controlfreak`: the multi-agent orchestrator the web app's stack, design system,
  event outbox and transcript parsing were copied from (files say `controlfreak@<sha>`). Its
  `docs/architecture.md` and its instances (`stack.d/`, stack contract 1) are the model for the
  web app's next steps.
- `~/src/lectures/github-101/gh-viewer-backend-app/github-web-viewer`: the earlier viewer
  spike; the web app imported its history once (`manage.py import_viewer`) and replaces it.
- `~/src/skills-dev/claude-code-plugins`: the plugin's checkout from before the workspace;
  its `JST-worktrees/` hold work in flight there. Retire it once those are done.

## Known gaps and open work

- **The web app reads only a workspace's own git history**, not its members' (this workspace
  shows 2 commits). Its `JSW` project row points at this workspace; its `JST` row still points
  at the old plugin checkout.
- **A playground converted from a terminal stays a playground row in the app** (JST-330, JSW-121): the assigner
  run in a playground's worktree converts it to one issue and its PRs, ending on `CONVERTED <KEY> <PR urls>`
  (`jira-sdlc-plugin/plugins/jira-sdlc/skills/_shared/playground-to-issue.md`), but only the app's own Convert to issue
  (the playground's page, JSW-123) moves the row to the issue: convert from the app.
- Sessions started here keep their own Claude Code memory (keyed by this path), separate from
  the plugin checkout's.
