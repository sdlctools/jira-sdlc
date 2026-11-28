# Shipped: the agent interface (A0a)

28 November 2026

On 28 November 2026 jira-sdlc shipped its agent interface, A0a: coding assistants now operate the system through a
front door of their own, with their own identity, a live event stream, a command, and a merge rule the server
enforces.

The web app was built for a human clicking through a browser. Agents were driving it anyway, through the side door:
Django shell calls, polling scripts and transcript files. A0a gives them a real interface without giving them more
power than you grant, and it makes every surface, the browser included, live.

Four pieces landed, as four issues:

| Issue | What it adds | Landed |
| --- | --- | --- |
| JSW-41 | **Agent identity**: start codes, tokens, roles (lead, manager), scopes, lanes, one actor model | web #47, workspace #36 |
| JSW-42 | **The live event stream**: a documented event contract, a pushed wait, server-sent events, a UI with no polling, each run's report on its row | web #48, workspace #37 |
| JSW-43 | **`jsw`**, a command over the app's API, in the plugin beside `jira.sh` | plugin #312, web #50, workspace #38 |
| JSW-44 | **Merge by policy**: a per-project setting, every merge through the landing queue, `gh.sh` refusing merges outside it | plugin #311, web #49, workspace #39 |

In short:

- `jsw` drives the app from any session that has a shell.
- Settings → Agents creates agent sessions, each acting for you and recorded as such.
- The event stream makes the UI live with no polling.
- The Setup tab has the merge policy, on "You merge" by default.

## Before: the flow lived in the session's head

On 27 November a session drove JSW-23 through the whole flow: the assigner, the approval, the executor, a lost run,
three revisions, two reviews, a landing. The decisions were easy; the mechanics took most of the effort.

| Need | How it was done | What it cost |
| --- | --- | --- |
| Start a run | `manage.py shell -c "from core.setup_runs import queue_executor; …"` | reading the code for names and signatures; about 3 s of Django startup per call |
| Wait for a run | a `watch.sh` polling the database every 15 s | lived in `/tmp`, lost on a reboot |
| Read a run's result | parsing `stream.jsonl` for the result and the usage | no report on the row |
| An issue's state | the database, `git worktree list`, `gh pr list`, the issue read, Dagster's GraphQL | five sources, five tools |
| Who did it | every run queued from the session said "started by admin" | the session's actions couldn't be told from yours |
| Your reserved steps | merge, Done and wipe kept by a rule in the handoff | nothing on the server enforced them for an agent |

The web UI polled too: 8 views re-fetched on timers every 2.5 to 5 seconds, whether anything had changed or not.

The user's brief, 27 November: "We want to build this system agentic first, also controllable by humans from the web
interface, but coding assistants should be able to operate it from internal interfaces and get everything they need
the shortest way."

## The big picture

![Browsers and agents use one API and see one live stream](images/architecture.png)

You and an agent come in through the same API and the same check; every change becomes an event, and the stream
carries it back to every tab and every waiting agent. Only the landing queue merges.

## Agent identity: every action has an author (JSW-41)

An agent now signs in with a token of its own, bound to a role, a lane and scopes, and every row and event it writes
names it: "manager-2 for admin".

**The roles**, decided 2026-11-28 (`agent-team.md` questions 1–3):

- **You**, the human: every power a staff session had before, plus the reserved steps (approve, merge, Done, wipe by
  default).
- **The lead seat**, one at a time: you or a lead agent. It triages, plans and runs the assigner. Taking the seat is
  explicit, and you take it back with one click.
- **Managers**, several: each drives the issues in its **lane**, a list of issue keys.
- **The app**: its own automatic events.

**Signing in.** On Settings → Agents you create a session: role, optional lane, scopes, a label, an expiry (12 hours by
default). The app shows a **start code** once; it works once and only for 10 minutes. The agent trades it at
`POST agent/exchange/` for a bearer token. The app keeps only a SHA-256 hash of each, and a revoked or expired token
gets 401 on every endpoint, reads included.

![Settings → Agents, with the hub session's lead agent live](images/settings-agents.jpg)

![A start code becomes a token, and every call is checked and signed](images/sign-in-and-check.png)

The code is the only secret you hand over, and it dies after one use or 10 minutes; from then on every call carries
the token and meets the same check.

**One check for every write.** Each write endpoint asks one function, `actor_allows(request, scope, issue)`, instead
of the old staff-only check. A refusal is a 403 with its reason, such as `manager-2 has no plan scope`.

| Scope | Lets an agent | Notes |
| --- | --- | --- |
| `read` | read everything an issue or run shows | |
| `run` | start executor and reviewer runs, revisions | issues in its lane only |
| `answer` | answer a run's **question** cards | by run kind: an assigner's needs `plan`, an onboarding run's are yours |
| `sync`, `command` | refresh syncs; instance ops except wipe | |
| `plan` | edit and plan backlog requests, run the assigner | only while it holds the lead seat |
| `merge` | ask for a merge by policy (JSW-44) | the server's checks decide |

**Never an agent's, whatever its scopes:** approving an issue, a permission card, settings, grants, tool rules, worker
profiles, the merge screen, onboarding, managing agent sessions. Done and wipe need a per-issue grant from you.

No Keycloak for now: one actor model in the app, so an identity provider can replace the human login later without
touching these rules.

## The live event stream: one write path, every surface live (JSW-42)

Every change, by whoever and on whichever machine, now reaches the browser and every agent within about a second, and
nothing polls.

The app already wrote a transactional outbox: each state change emits a typed event in the same transaction, in commit
order. JSW-42 turns it into the agents' data channel.

![A commit wakes the tab and the waiting agent within a second](images/event-path.png)

The notification is sent inside the same transaction as the change, so a reader is woken only for something that
committed; both waiters read after their own cursor, so nothing is skipped or seen twice.

- **A documented contract.** `docs/events.md` lists every event type, about 90, with its subject and payload, at
  version 1. A test fails if the code emits a type the document doesn't list; it caught JSW-41's four `agent.*` events
  the moment the two branches met.
- **Each event knows its issue.** A new `issue` column, backfilled on the existing events, so an issue's history is one
  query.
- **A pushed wait.** `emit` sends a Postgres `NOTIFY` inside its transaction, delivered only at commit.
  `GET events/?wait=` listens first, then reads after its cursor, so nothing slips between the two. It also re-reads
  at least every 5 seconds, so a lost notification only delays a reader.
- **Heartbeats hidden.** The 15-minute sync events (94% of all events on a copy of the main database) are left out
  unless a reader asks with `include=sync`. Filters: `types=` (with `run.*` prefixes), `subject=`, `issue=`.
- **Server-sent events.** `GET events/stream/` streams events as they commit, opens with a `ready` message carrying its
  cursor, and resumes from `Last-Event-ID` after a reconnect with nothing lost.
- **The UI stops polling.** All 8 polling views moved to the stream and re-read only what an event names. The 3
  elapsed-time clocks stay. A view falls back to its old timer only while the stream is down.
- **One connection per tab.** A run panel's live transcript lines ride the tab's own stream. A hidden tab closes it and
  resumes from its last event when shown again: with 8 tabs hidden, a 9th tab got its first answer in 560 ms.
- **The run's report on its row.** When a run ends, its final text and the PR links in it are kept, and
  `GET runs/<id>/` returns them with its cost, usage and asks. Nobody parses a stream file again.

No new service and no new dependency: `LISTEN/NOTIFY` is Postgres, and the stream is a Django streaming response.
Debezium and a broker were considered and set aside (`agent-interface.md`): the outbox is already the shape they
would relay.

## `jsw`: the command over the app's API (JSW-43)

Any assistant with a shell now drives the app with one command, `jsw.sh`, which lives in the plugin beside `jira.sh`
and `gh.sh` and follows their house style: JSON on stdout, a reason on stderr, fixed exit codes.

| Verb | Does |
| --- | --- |
| `login --code C`, `logout`, `whoami`, `version` | trade a start code for a token (kept `0600`, never printed or put on a command line); who am I; the version handshake |
| `status`, `issue <KEY>` | issues in flight; one issue's whole picture |
| `run executor\|reviewer <KEY> [--revise\|--fresh] [--note F]` | start a run; without either flag it shows what resuming and a fresh run would each cost |
| `wait <run>… [--until ask\|end\|change]` | block until a run asks, ends or changes; returns the event and a cursor |
| `run show <run>`, `runs cost <run>…` | outcome, report, PRs, own cost, share of the 5-hour window |
| `ask answer <ask> --option O \| --recommended` | answer a **question** card; a permission card is refused before anything is sent |
| `backlog …`, `backlog request make\|edit\|plan` | the backlog, headless; `plan` needs the lead seat |
| `events [--after N] [--types …] [--follow]` | read the event stream |
| `merge <KEY>` | ask for a merge by policy (JSW-44) |

Exit codes: 0 ok, 2 usage, 3 auth, 4 not found, 5 refused (with the server's reason), 6 app unreachable, 7 version
mismatch. The test file runs 117 checks against a stub server in about 10 seconds.

**First live use, 28 November.** The hub session signed in as a lead agent with `read`, `run` and `answer`:

```
$ jsw whoami            → "name": "hub-session for admin", "role": "lead"
$ jsw runs cost 149 152 → run 152 own_cost_usd 1.85 of a 9.33 session; run 149 10.7% of the window
$ jsw backlog request plan 4 → jsw: hub-session has no plan scope            (exit 5)
$ jsw merge JSW-44      → jsw: this app has no merge by policy yet …        (exit 5)
$ jsw run reviewer JSW-44 --revise --note jsw-44-rereview-note.md
                        → run 166 queued, revises 164, requested_by "hub-session for admin"
$ jsw wait 166 --until change → woke on run.started within a second
```

Run 166 then approved JSW-44, which you merged. The session never touched `manage.py shell`, a stream file or Dagster
for it.

## Merge by policy: one place merges, and `main` is always yours (JSW-44)

Merges now happen in exactly one place, the app's landing queue, and an agent can ask for one only where a project
allows it.

**One setting per project**, on the Setup tab beside the grants, with an override on the issue view:

| Into `development` | Into `main` |
| --- | --- |
| **You merge** (the default) · **Agents, when approved and checks are green** · **Agents, when approved** (for projects without CI) | **Always you.** Not a setting. |

![The Setup tab's merge setting, on You merge](images/setup-merge-policy.jpg)

**`POST issues/<KEY>/merge/`**, for an agent with the `merge` scope, checks in order:

1. the project's (or the issue's) setting allows agents;
2. the reviewer's APPROVED, with no run or push since;
3. the gate: never paused on a merge conflict;
4. the base: `development` or a parent branch, never `main`;
5. each PR's head is the head the reviewer approved;
6. CI is green, when the setting asks for it.

Then it queues the existing landing. A refusal names the condition that failed. Before each merge, the queued landing
locks its row and reads the setting again, so switching back to "You merge" stops it.

**The record.** The landing's event and a comment on each merged PR name the agent and what was checked.

**Only the landing queue merges.** The app sets `JSW_LANDING` for its own `gh.sh pr merge` call only, never in a skill
run's environment. Without it, `gh.sh` and its PowerShell twin refuse with exit 5, before `gh` runs and before the
token is read: "merges go through the app". The threat model is mistakes, not a hostile agent. GitHub's page and
plain `gh` still work, and `JSW_LANDING=manual` is a deliberate override.

**Merged outside the app.** When the gate reads a PR as merged that no landing merged, the app emits an event and shows
a "Merged outside the app" card.

![Four ways a merge can start, and only the landing queue merges](images/merge-paths.png)

An agent's request and your click meet in the same queue; a run that tries to merge on its own is stopped at `gh.sh`,
and a merge made around the app is noticed.

The Merge button you click is not held to the setting: it does what it always did.

## How it was built: four issues, two stations, one evening

A0a went from an answered design question to four landed issues in under three hours (18:55 to 21:48 UTC), built by
the jira-sdlc skills themselves on two machines, for about $59 API-equivalent.

![Four issues landed in under three hours, with one 18-minute usage-limit stop](images/build-timeline.png)

JSW-41 and JSW-42 ran side by side; JSW-44 started on PC2 the moment JSW-41 landed, and JSW-43 the moment JSW-42 did.

- **Planned from the backlog.** The request (backlog item 22) went to the assigner as one text; it filed JSW-41 to
  JSW-44 with their branches and worktrees in 5 minutes ($1.56).
- **In parallel.** JSW-41 and JSW-42 were independent and ran side by side on the hub. JSW-44 needed only JSW-41, so it
  ran on the second station, PC2, on its own subscription, while JSW-42 was still being fixed. JSW-43 started the
  moment JSW-42 landed.
- **Reviewed before landing.** Every issue went through at least one round of changes requested. The reviews found real
  problems: an agent could answer an assigner's question cards through an empty lane check (JSW-41); one stream per
  tab, held even in background tabs, would hit the browser's 6-connection limit at about 6 tabs (JSW-42); web CI
  pinned a plugin commit older than the merge refusal (JSW-44).
- **Conflicts handled by the app.** JSW-41 and JSW-42 both added migration `0031` and edited the same views. When
  JSW-41 landed, the conflict check paused JSW-42; its fix merged `development`, renumbered to `0032`, and a
  resolution review approved the merge.
- **A usage-limit stop, resumed.** At 19:53 UTC the hub hit 100% of its 5-hour window and both reviews in flight
  stopped ("You've hit your 5-hour limit · resets 8:10pm"). After the reset they resumed their own sessions, still
  warm, rather than starting over. Backlog item 23 makes such stops visible in the timeline.
- **Landed through the queue.** Nine PRs, each merged at its reviewed head with green CI; the last, JSW-44, by your own
  click on Merge.

| Issue | Runs (own cost) | Total |
| --- | --- | --- |
| JSW-41 | build $7.48, review $1.21, fix $1.85, re-reviews $0.62, landing review $0.31 | $11.47 |
| JSW-42 | build $14.02, reviews $1.41, fix $5.96, resolution review $0.73, re-review $0.77, landing review $0.30 | $23.19 |
| JSW-43 | build $7.71, review $0.93, landing review $0.33 | $8.97 |
| JSW-44 | build on PC2 $9.69, review $1.23, fix on PC2 $2.39, re-review $0.32, landing review $0.35 | $13.98 |
| Planning | the assigner | $1.56 |

Costs are API-equivalent estimates from each run's tokens; on the subscription each dollar took about 1.4% of a
5-hour window (K = $0.70 per 1%).

## What's next

A0a is the floor the agent team stands on; the next slices build on it, in this order unless triage says otherwise.

- **Stations, N0 and N1.** A registry of machines and their sync, so the hub sees PC2's runs without SSH. Waiting on one
  decision: each station owns its data (option 1) or one shared database on the LAN (option 2).
- **A0b.** `next` per issue (the system says what's next and who decides), `doctor` and named repairs.
- **Timelines** (backlog 24): an issue's and a project's, every step and when the worker was last seen; usage-limit
  stops in them (backlog 23).
- **Station caps** (backlog 26): parallel runs, live instances and a pause, set on a Settings → Station page, no
  restart.
- **The lead and the managers** (M1): agents holding the seat and the lanes that A0a's tokens already describe, with
  the group chat.

Follow-ups from the reviews are in the backlog (item 25: hand merges of unapproved issues, the landing PR's CI under
"approved and green"), and the two bugs this evening hit twice (item 20: a conflict pause or a resolution that doesn't
move on by itself).

Sources: the design docs `backlog/agent-interface.md` and `backlog/agent-team.md` (local, not in the repository); the
PRs and run reports named above. The editable copy of this article is a Claude doc; the diagrams here are its
renders.
