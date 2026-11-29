# Agent operations: the official way to do each thing, and the way until there is one

This is the map a session reads before it acts on the jira-sdlc app: for each operation, the **official route** (a `jsw`
verb, an API call, a project command) and, where there is none yet, the **route used until then**, said out loud. It
serves the agent-first rule: everything a session does goes through an interface that checks its rights and records it
as the agent's, and every operation that doesn't yet is a known gap with a backlog item, not a private workaround.

`jsw.sh --help` (`jira-sdlc-plugin/plugins/jira-sdlc/skills/_shared/scripts/posix/jsw.sh`) is the truth for the verbs;
AGENTS.md's contract table is the truth for what the app parses. This file is the index between them.

## How to keep it

- **Before you act**, find the operation here. Use the official route. If it's a `gap`, use the route in *Until then*
  and say so in your reply.
- **You did something by hand that isn't here** (a `manage.py shell` call, `curl`, the browser, a script): add its row
  in the same session, and a backlog item if it's a gap (`jsw backlog add …`).
- **An issue that adds a verb or an endpoint** updates its row to `jsw` or `API` in the same PR. The reviewer treats a
  new verb or endpoint without its row as a finding.
- **`user` is not a gap.** Those are the user's on purpose (`USER_ONLY` in `core/actors.py`, or a secret). A session
  asks; it never works around one, in the browser or the shell.

| Status | Meaning |
| -- | -- |
| `jsw` | a verb does it: use it |
| `API` | an endpoint does it and an agent's scope allows it, but `jsw` has no verb yet (a gap in `jsw`) |
| `cmd` | an official command of the project or the plugin (`./stack`, `jira.sh`, `gh.sh`, `repos.sh`, `statuscheck.sh`) |
| `gap` | no official route for an agent yet: use *Until then*, say so, and link the item |
| `user` | the user's, by design: ask |

*Until then* routes run in the main checkout's `jira-sdlc-web/backend/server` with
`"$PWD/../../venv/bin/python" manage.py shell`, as `claude-for-admin`. Never hide stderr on a write.

## Session

| Operation | Official route | Status | Until then | Item |
| -- | -- | -- | -- | -- |
| Log in as an agent | `jsw.sh login --code C`, then `jsw.sh whoami` at each session start | `jsw` | | |
| Make a start code | Settings → Agents (`settings`) | `user` | ask the user; tokens last 12 h unless asked for more (≤ 168) | 49 |
| Take or release the lead seat (needed to triage, make, edit or plan a request) | `POST agent/lead-seat/` with the agent's own token | `gap` | none for a session: `jsw` has no verb, and the token is never handled outside `jsw`; the user does those steps on the Backlog tab | 47 |
| What `jsw` and the app speak | `jsw.sh version` | `jsw` | | |

## Issues, runs and cards

| Operation | Official route | Status | Until then | Item |
| -- | -- | -- | -- | -- |
| Issues in flight, what waits on whom | `jsw status [--project P]`; across stations `/jst-status` (local prototype) | `jsw` | | 15 |
| An issue's whole picture | `jsw issue KEY` | `jsw` | | |
| Start an executor or reviewer run | `jsw run executor\|reviewer KEY [--note F] [--profile N]` | `jsw` | | |
| Revise a run, or resume its session after a usage-limit stop | `jsw run … KEY --revise --note F`; `POST projects/<p>/runs/<id>/resume/` | `jsw` | | |
| Start a QA run by hand | `POST projects/<p>/instances/<id>/runs/` `{kind: "qa", note}`, the note's lines `plan=…`, `evidence=…` (`run`) | `API` | the issue's QA button (as the user) | |
| Cancel a run | `POST projects/<p>/runs/<id>/cancel/` (`run`) | `API` | | |
| Wait until a run asks, ends or changes | `jsw wait RUN… --until ask\|end\|change` | `jsw` | never poll the database | |
| A run's outcome, report, PRs, cost | `jsw run show RUN`, `jsw runs cost RUN…` | `jsw` | | |
| Answer a question card (as the agent) | `jsw ask answer ASK --option LABEL…` / `--recommended` | `jsw` | | |
| Relay the user's own answer to a card | none: `jsw ask answer` records the agent | `gap` | `asks.answer_question(ask, by="admin (relayed by …)", answers=[{"id": "q1", "pick": [label]}])` (pick is a list) | |
| Decide a permission card | the card, by the user (`permission`) | `user` | give a verdict and ask | |
| Events, the outbox | `jsw events [--after N] [--types T] …` | `jsw` | | |

## Backlog and planning

| Operation | Official route | Status | Until then | Item |
| -- | -- | -- | -- | -- |
| Add, list, show items | `jsw backlog add\|list\|show …` (`manage.py backlog` also allowed, records a free-text `--by`) | `jsw` | | |
| Triage an item | `jsw backlog triage ID` (`plan` and the lead seat; refused with "the lead seat is the user's" otherwise) | `jsw` | the user triages on the Backlog tab | 47 |
| Make, edit, discard a request | `jsw backlog request make\|edit\|discard …` (`plan` and the lead seat) | `jsw` | the user, on the Backlog tab | 47 |
| Plan a request (the assigner) | `jsw backlog request plan ID` (`plan`, the lead seat) | `jsw` | | |
| Edit an issue on its review screen | `PATCH projects/<p>/issues/<KEY>/review/` (`plan`) | `API` | | |
| Approve an issue | the review screen (`approve`) | `user` | | |

## Ideas (the stage before the backlog)

The writes are `plan`: a staff session needs no seat for them (as a triage), but **an agent needs `plan` and the lead
seat** (`core.actors.refusal`: `seat=False` frees only a staff session), so a lead session without the seat is refused
"the lead seat is the user's" (item 47). Until then a session uses `manage.py backlog idea …` (allowed; it records a
free-text `--by`, the session's label). The reads are anyone's. An answer is `answer`'s, no seat: an agent sends
`relayed: true` (the user's own words). The API underneath (JSW-52): `projects/<p>/ideas/`
(`PATCH …/ideas/<id>/`, `…/status/`, `…/promote/`, `…/questions/`, `…/questions/<n>/answer/`, `…/withdraw/`) and
`GET ideas/questions/`.

| Operation | Official route | Status | Until then | Item |
| -- | -- | -- | -- | -- |
| List, show ideas | `jsw backlog idea list [--status S] [--q T]`, `jsw backlog idea show ID` | `jsw` | | |
| Add an idea (the user's words, a design body) | `jsw backlog idea add --title T [--words-file F] [--body-file F] …` (`plan` and the lead seat) | `jsw` | without the seat: `manage.py backlog idea …` with `--by <label>` | 47 |
| Edit an idea, its refs and links | `jsw backlog idea edit ID …` (`plan` and the lead seat) | `jsw` | without the seat: `manage.py backlog idea …` with `--by <label>` | 47 |
| Explore, shape, park or drop an idea | `jsw backlog idea status ID S [--reason R]` (`plan` and the lead seat; dropped needs a reason) | `jsw` | without the seat: `manage.py backlog idea …` with `--by <label>` | 47 |
| Promote an idea into backlog items | `jsw backlog idea promote ID (--item T… \| --item-file F)` (`plan` and the lead seat) | `jsw` | without the seat: `manage.py backlog idea …` with `--by <label>` | 47 |
| Ask or withdraw a question on an idea | `jsw backlog idea question add\|withdraw …` (`plan` and the lead seat) | `jsw` | without the seat: `manage.py backlog idea …` with `--by <label>` | 47 |
| The open questions across every idea ("waiting on you") | `jsw backlog idea question list [--status S]` | `jsw` | | |
| Relay the user's answer to an idea's question | `jsw backlog idea question answer ID N (--answer A \| --answer-file F) --relayed` (`answer`) | `jsw` | | |
| Amend an answered question (the user refines an answer later) | none: an answer is accepted once (`ideas.answer` refuses a question that isn't open) | `gap` | append, never overwrite, a dated addition that says it was written by hand: `manage.py shell`, `IdeaQuestion.objects.select_for_update().get(idea_id=I, number=N)`, `q.answer = q.answer.rstrip() + addition`, `q.save(update_fields=["answer"])`, `Idea.objects.filter(pk=I).update(updated=timezone.now())`, in one transaction. No event is emitted. Idea 1's question 3, 2026-11-29 | 62 |

## Merging, landing, conflicts

| Operation | Official route | Status | Until then | Item |
| -- | -- | -- | -- | -- |
| Merge by the project's policy | `jsw merge KEY` (`merge`) | `jsw` | | |
| The Merge button, cancel a landing | the issue's Landing tab (`land`) | `user` | | |
| Read the gate, the conflicts | `cmd`: `repos.sh gate --branch B`, `repos.sh conflicts --branch B` in the worktree | `cmd` | | |
| Re-check conflicts (the card's Refresh) | `POST projects/<p>/instances/<id>/conflicts/refresh/` (`sync`) | `API` | `conflicts.refresh(instance)` | |
| Let the agent resolve a conflict | `POST projects/<p>/instances/<id>/resolution/` (`run`) | `API` | | |
| Resolve a conflict by hand, the merge screen | the merge screen (`merge-screen`) | `user` | | |
| Set or clear a grant | the issue's grants (`grant`) | `user` | | |
| Move an issue to Done | Jira, by the user; or a per-issue `done` grant (`GRANTED`) | `user` | | |
| Update the stations after a landing | `./stack update` in each main checkout, no run live (PC2: `ssh pc2 'bash -lc "…"'`) | `cmd` | | |

## Instances

| Operation | Official route | Status | Until then | Item |
| -- | -- | -- | -- | -- |
| Read an instance, its N, its owner | `cmd`: `instance.sh lookup --checkout W --conf C`; the Instances tab | `cmd` | | |
| Refresh the instances | `POST projects/<p>/instances/` (`sync`) | `API` | | |
| Start, stop, tear down | `POST projects/<p>/instances/<id>/ops/` `{action}` (`command`) | `API` | `instance_ops.queue_op(row, "stop", by=…)` | 40 |
| Wipe a landed issue's instance | the same, `{action: "wipe"}`: `command` and a per-issue `wipe` grant | `gap` | stop first, then `instance_ops.queue_op(row, "wipe", by=…)`, at the user's ask | 40 |
| Remove a setup run's leftover worktree | none | `gap` | check clean, pushed, merged, no claim; `git worktree remove`, `git branch -d` | 45 |

## Jira

| Operation | Official route | Status | Until then | Item |
| -- | -- | -- | -- | -- |
| Read or change an issue | `jira.sh --role R issue view\|edit\|transition …` | `cmd` | | |
| Sync Jira into the app now | none (every 15 min at :05/:20/:35/:50) | `gap` | `sync_project_jira(Project.objects.get(slug=…))` | 37 |
| Import a repo's own board into Jira, numbers kept | none | `gap` | a script over `jira.sh issue create`, in id order, stop on the first mismatched key (CVJ, 2026-11-29) | 40 |

## Onboarding a project

Writes here are `settings`, the user's for agents today; `backlog/onboarding-by-agent.md` proposes a per-project
`onboard` grant (secret values stay the user's).

| Operation | Official route | Status | Until then | Item |
| -- | -- | -- | -- | -- |
| Register a project | `POST projects/inspect/`, `POST projects/register/` | `gap` | the user, in the UI | 40 |
| Read the checklist | `GET projects/<p>/setup/check/` | `API` | | |
| Run the checklist | `POST projects/<p>/setup/check/` (`sync`) | `API` | | |
| Read the Jira projects and statuses | `GET …/setup/jira-projects/`, `…/setup/jira-statuses/?key=K` (`settings`) | `gap` | `jira.sh raw GET /project/search`, `/project/K/statuses` | 40 |
| Write the team config | `PUT …/setup/team-config/` | `gap` | the Setup form, in the browser as the user | 40 |
| Choose a credential profile | `POST …/setup/credentials/` `{profile}` | `gap` | the Setup form | 40 |
| Write a secret value | `POST …/setup/secrets/` | `user` | | |
| WORKTREES_DIR (and its folder) | the secrets form | `gap` | `mkdir -p`; the user writes the key | 40 |
| Workflow trial | `POST …/setup/actions/` `{kind: "workflow_trial"}` | `gap` | the Stack tab | 40 |
| Survey and stack runs, their cards | `POST …/setup/runs/` `{kind}` | `gap` | the Stack tab; cards relayed as above | 40 |
| Worker profile defaults | `PUT projects/<p>/profiles/` | `gap` | the Workers tab | 40 |
| Tool rules (what runs may use without asking) | `POST projects/<p>/tool-rules/` | `user` | | |
| Commit the new `.jst/` | none | `gap` | the user decides: a PR, or straight to the base | 39 |

## Stations and settings

| Operation | Official route | Status | Until then | Item |
| -- | -- | -- | -- | -- |
| Pair or re-pair a station | Settings → Stations, with the station's start code | `user` | | |
| Check a station | `POST stations/<id>/check/` (`sync`) | `API` | | |
| Read the stations, their pulls | `GET stations/` | `API` | | |
| The usage window | `jsw runs cost`, `/jst-status` | `jsw` | | |
| QA setting, prices, credential profiles, agent sessions | Settings (`settings`) | `user` | | |
| The instances' UI-check staff user (QA signs in as it) | none yet: Settings → QA "Create", `manage.py qa_user` | `gap` | at the user's ask: in each station's main checkout, add `JSW_UI_CHECK_USER=ui-check` and `JSW_UI_CHECK_PASSWORD=<generated, e.g. secrets.token_urlsafe(24)>` to `jira-sdlc-web/backend/.env.local` with a script that checks the keys are missing, appends them, keeps the file `0600` and never prints the value (never read the file into the chat); then `./stack start --instance N` in the worktree, which creates the user (its step "Create the UI-check staff user"; a later start keeps the instance's database). `./stack restart api` doesn't. It is `is_staff` (every app write), never superuser (nothing checks it), never `admin` (the copy's admin would get this password). Done on the hub and PC2, 2026-11-29 | 53 |

## Changes

- 2026-11-29: written from the hub session's onboarding of conversationjs and its audit of what it did by hand.
- 2026-11-29: JSW-54, the ideas rows (`jsw backlog idea …`). The card relay row above is about a run's question card
  and stays a gap. JSW-52's API row (Backlog and planning) is folded into the Ideas section.
- 2026-11-29: the lead seat (triage and requests need it; no verb to take it, item 47); the UI-check user's workaround (item 53).
- 2026-11-29: the ideas' writes need the lead seat for an agent (the section said otherwise), `manage.py backlog idea`
  until then; amending an answer (a gap, item 62); the UI-check user is created by `./stack start`, not `restart api`.
