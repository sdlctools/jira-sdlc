# AGENTS.md — the jira-sdlc workspace

This repository is a **workspace**: it holds no code of its own, only two member
repositories as git submodules, the jira-sdlc configuration they share (`.jst/`), and
these rules. The members are tied together: the web app is driven by the plugin's
scripts and shows the data the plugin's skills produce, so work on one often needs the
other.

| Member | Repository | What it is | Its own rules |
| -- | -- | -- | -- |
| `jira-sdlc-plugin/` | `sdlctools/jira-sdlc-tools` (public) | the jira-sdlc Claude Code plugin marketplace: the assigner, executor and reviewer skills, `jst-install`, and their scripts | `jira-sdlc-plugin/AGENTS.md` |
| `jira-sdlc-web/` | `sdlctools/jira-sdlc-web` | the web control plane (Django + Dagster + React) for every jira-sdlc managed project | `jira-sdlc-web/AGENTS.md`, `jira-sdlc-web/frontend/CLAUDE.md` |

A member's rules bind inside that member. Read them before changing anything there; this
file only covers what spans both.

## The contract between the members

The web app runs the plugin's own scripts from the sibling member
(`jira-sdlc-plugin/plugins/jira-sdlc/skills/_shared/scripts/posix/`; `JSW_PLUGIN_ROOT`
overrides) and parses what they print. These are its interfaces, so a change to one is a
change to both members, made in the same issue:

| Script | How the web app uses it | Where it parses it |
| -- | -- | -- |
| `jira.sh --role <role> raw GET <path>` | the Jira sync: JSON on stdout, non-zero exit with a reason on stderr | `jira-sdlc-web/backend/server/core/jira_sync.py` |
| `statuscheck.sh --role <role>` | the Setup tab's checklist: its markdown table (`check \| status \| detail`, status `OK`/`FAIL`/`WARN`/`INFO`) and the remedies under it | `jira-sdlc-web/backend/server/core/statuscheck.py` |
| `gh.sh` | GitHub calls, per-request `GH_TOKEN` (JST-331): never a `gh auth login` | through statuscheck |
| `skills/_shared/templates/` | onboarding copies `jira-sdlc-tools.local.env.example` into a new project's `.jst/` | `jira-sdlc-web/backend/server/core/jst_config.py` |

Two more things the web app relies on: Claude Code's transcript folders
(`~/.claude/projects/<encoded path>`) and the Muse store, both read by its conversation sync.

**statuscheck is safe to run from the app only from JST-331 on** (plugin `f8f30ed`): before
it, every run logged the machine's `gh` out and in with the project's PAT. The installed
plugin in `~/.claude/plugins/cache/` lags the member; the app never runs that copy.

## Working in the workspace

- **Jira project `JST`** (`.jst/jira-sdlc-tools.env`) tracks work in either member, as it
  tracked the plugin before the workspace existed (its done issues stay where they are). The
  jira-sdlc scripts find the project root as the outermost repository with a `.jst/`, so from
  anywhere in this workspace they use this one; the plugin member's own `.jst/` (also `JST`)
  still applies when the plugin repo is worked on by itself.
- **The skills support members on single-step planned work** (JST-322): the assigner cuts
  the issue branch in each member an issue touches, and the reviewer lands them. Multistep
  and hotfix runs with members aren't supported yet.
- **Push members before the workspace** (`push.recurseSubmodules=check` refuses otherwise):
  a workspace commit must never name a member commit its remote doesn't have.
- **Run the skills from this checkout of the plugin** when testing a plugin change:
  `claude --plugin-dir jira-sdlc-plugin/plugins/jira-sdlc`. The marketplace install is the
  plugin's default branch, which lags `development`.
- **Never read `.jst/jira-sdlc-tools.local.env`** (it holds the Jira role tokens and the
  GitHub PAT); take values from statuscheck's rows, and write it only through the web app's
  secrets form or by hand.
- After pulling the workspace, `git submodule update --init` brings each member to the
  commit the workspace records; a member's own work happens on its branches as usual.
