# jira-sdlc

**Parallel, Jira-tracked software delivery with Claude Code.** You describe a feature; jira-sdlc plans it into Jira
issues, gives each issue its own git branch, worktree and running copy of the app, has Claude implement the issues
side by side, reviews the set, and lands it, one merge decision for all of its pull requests. Jira and git stay the
system of record; a local web app shows every project it manages, and starts and follows its runs.

This repository is the platform: its two parts as git submodules, at the releases that go together, and the
configuration they share.

<img src="https://raw.githubusercontent.com/sdlctools/plugins/main/assets/claude-code-plugins-eefd438c-7cc4-4ffe-9bae-b429108bef70.jsonl.gif" alt="A replayed Claude Code session: the assigner, executor and reviewer skills at work" width="800">

## What it does

```
    you / a Claude Code session
               │  /jira-sdlc:jira-task-assigner → executor → reviewer
               ▼
  jira-sdlc-plugin   the skills and their scripts
               │ write
               ▼
  the world          Jira issues · git branches and worktrees · GitHub PRs · session transcripts
               │ read (synced every 15 min)                           ▲ runs the plugin's
               ▼                                                      │ scripts
  jira-sdlc-web      Django + Postgres + Dagster + React, at http://127.0.0.1:8790
```

- **Plan.** `/jira-sdlc:jira-task-assigner` turns a request into Jira issues (one issue, or a story of ordered
  features), with a branch and a worktree for each, in every repository the work touches.
- **Implement.** `/jira-sdlc:jira-task-executor`, run in an issue's worktree, starts that worktree's own instance of
  the app, implements and tests the issue, writes a QA plan, and opens its pull requests.
- **Review and land.** `/jira-sdlc:jira-task-reviewer` reviews the set and records its verdict; the landing queue
  merges the set's pull requests in order once CI is green.
- **Watch it all.** The web app syncs Jira, git and the sessions' transcripts (tokens, turns and tools per skill run)
  for every managed project, onboards new ones, and starts and follows skill runs from the browser.

How a task moves from request to merge, phase by phase:
[the task lifecycle](https://sdlctools.github.io/plugins/docs/task-lifecycle).

## Quickstart

You need Linux (or WSL), git, Docker (for Postgres), [uv](https://docs.astral.sh/uv/), Node with Yarn 1 (from
[fnm](https://github.com/Schniz/fnm), or `JSW_NODE_BIN`), and [Claude Code](https://claude.com/claude-code).
`./stack start` checks them first and says what's missing.

```bash
git clone --recurse-submodules https://github.com/sdlctools/jira-sdlc.git
cd jira-sdlc
(cd jira-sdlc-web/frontend && yarn)   # once: the frontend's packages
./stack start                         # Postgres, the venv, migrations, then the API, Dagster and the frontend
# once: the staff user every write needs (registering a project, the Setup tab's forms)
(cd jira-sdlc-web/backend/server && "$PWD/../../venv/bin/python" manage.py createsuperuser)
```

Then open http://127.0.0.1:8790 and **Register a project**: point it at your repository's checkout. Its **Setup**
tab is the onboarding: the project's jira-sdlc settings (`.jst/`), its credentials (written through the app, never
shown), and the healthcheck's rows as a checklist, then its stack, so every issue's worktree gets its own running copy
of your app. Every service listens on loopback only.

Two of these apps in one browser (this computer's, and another's through an SSH tunnel) keep a sign-in each, also on one
host at two ports: each installation's cookies have names of their own.

`./stack help` lists every verb. A worktree runs its own instance (`./stack start --instance auto --kind issue`), and
[AGENTS.md](AGENTS.md) has the rest: how the members fit together and the rules for working across them.

To use only the plugin, without the app: `/plugin marketplace add sdlctools/plugins`, then
`/plugin install jira-sdlc@sdlctools` and `/jira-sdlc:jst-install` in your project
([the plugin's README](https://github.com/sdlctools/plugins#readme)).

## The members

| Member | Repository | What it is |
| -- | -- | -- |
| [`jira-sdlc-plugin/`](https://github.com/sdlctools/plugins) | `sdlctools/plugins` | the Claude Code marketplace with the **jira-sdlc** plugin (the assigner, executor, reviewer and QA skills, `jst-install`, and their scripts) and the **stack** plugin (`/stack:survey` and `/stack:build`: a `./stack` that gives every checkout of a project its own running instance) |
| [`jira-sdlc-web/`](https://github.com/sdlctools/jira-sdlc-web) | `sdlctools/jira-sdlc-web` | the web control plane (Django, Dagster, React) for every project managed with the plugin |

## Releases

Every repository here releases the same way, with the generic release workflows the plugin ships: **Cut release**
(Actions → Cut release) cuts `release/<X.Y.Z>` from `development` with a draft pull request into `main`, and merging
it tags `vX.Y.Z` and publishes the GitHub Release. The version lives only in the tag.

**This repository pins its members at their releases.** Its cut moves each member to that member's latest release,
which must contain the commit `development` pins. Otherwise the cut fails before pushing anything and names each
member to release first. So a release of the platform is the plugin and the web app at released versions that were
developed together, and its release notes list each one. `development` keeps pinning the members' latest work.

Release the members first, then this repository. The first release goes in this order: the plugin (v0.11.0: its
`development` is past v0.10.0), then jira-sdlc-web (v0.1.0, its first), then the cut here. How it works:
[Create a release cycle](https://sdlctools.github.io/plugins/docs/step-by-step-installation/create-a-release-cycle).

## License

[Apache License 2.0](LICENSE) (SPDX `Apache-2.0`), covering this repository. Each member repository carries the same
license in its own `LICENSE`. See also [NOTICE](NOTICE).

Copyright 2026 The sdlctools authors
