# Agent operations: the official way to do each thing, and the way until there is one

This is the map a session reads before it acts on the jira-sdlc app: for each operation, the **official route** (a `jsw`
verb, an API call, a project command) and, where there is none yet, the **route used until then**, said out loud. It
serves the agent-first rule: everything a session does goes through an interface that checks its rights and records it
as the agent's, and every operation that doesn't yet is a known gap with a backlog item, not a private workaround.

`jsw.sh --help` (`jira-sdlc-plugin/plugins/jira-sdlc/skills/_shared/scripts/posix/jsw.sh`) is the truth for the verbs;
the plugin's contract files (`jira-sdlc-plugin/plugins/jira-sdlc/skills/_shared/contracts/`) are the truth for what the
app parses of the plugin, and `jira-api-reference.md` §14 (*The app's side, call by call*) for what the app answers.
This file is the index between them.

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
| Start the lead conversation | the line the Lead view shows once (Settings → Lead, "New lead conversation"): `claude --plugin-dir <the app's plugin> --append-system-prompt '<the standing instructions>' '/jira-sdlc:lead <code>` + newline + `<the predecessor's handover brief>'`, every argument quoted by the app; no recap on it (JSW-59). While the predecessor has no brief the app makes no code: the view offers its `/jira-sdlc:handover` (live; the view waits for the brief), a late one, or starting without it (`{without_brief: true}`, chosen by the user; the line then says so). The skill logs in (`jsw.sh login --code`), which binds the lead to that conversation and ends the previous lead (the handover), reads the brief again only when `whoami`'s `session.lead.brief.moved` says it was rewritten (`jsw lead brief`), then shows `whoami`, the state and what waits on the user. A resumed conversation (`claude --resume`, `--continue`) keeps its id and is still the lead: `/jira-sdlc:lead` with no code | `jsw` |  | 70, 71 (closed) |
| Write the lead's handover brief | `/jira-sdlc:handover` in the live lead conversation, run by the user: it writes the brief with `jsw lead handover --body-file F` (the live lead's token only; a new version each time; as long as it needs to be, only one a start line can't carry, 100,000 bytes, is refused). It first brings the app's list of open threads up to date (the next row), and holds, word for word, the last message that still waits for the user's answer: the next lead shows both and starts, resumes and files nothing before the user answered | `jsw` |  | 72 (closed) |
| The open threads: what was agreed with or promised to the user, isn't finished, and no other record says | the lead: `jsw lead thread add --text T --waits-on user\|lead\|WHAT [--ref R]`, `edit ID`, `close ID --ending T`, `reopen ID` (`plan`, the live lead's), in the turn it is agreed or done; the user: Settings → Lead, "Open threads". Any session reads them: `jsw lead thread list [--status open\|closed\|all]` (`read`). What the user changed is told to the lead on stderr by whatever `jsw` it runs, until it confirms it: it reads the list's `changed`, acts on it, then `jsw lead thread read N…` with the changes' numbers (listing marks nothing read; a number that isn't an unread change is refused). Until then its own edit, close and reopen of that thread are refused, with the user's words. The app never closes one; it says "may be finished" when what it hangs on is done | `jsw` / `user` |  | 992 |
| Make a handover for a lead that has none | the Lead view, on "New lead conversation": "Make the handover" (`POST agent/lead/<id>/handover-run/`, staff: a headless fork of its conversation, the cost shown first; a final message too long for a start line isn't stored, the run says why), or start without it | `user` |  |  |
| Read a lead's handover brief | `jsw lead brief [--of ID] [--version N] [--text]` (`GET agent/lead/<id>/brief/`, `read`): the brief alone, never the recap; without `--of`, the lead this one started after. A lead reads it when `whoami`'s `session.lead.brief.moved` is true, and after a compaction | `jsw` |  |  |
| The standing instructions | read: `jsw lead instructions [--text]`, and `whoami`'s `session.lead.instructions.moved` says when to; change: Settings → Lead (`settings`, each save a version) | `jsw` / `user` |  | 71 (closed) |
| What happened in a window (a recap) | `jsw recap [--since T] [--until T] [--session L] [--conversation ID] [--issue K] [--project S] [--markdown]`: scripted by the app from its records (no model), a lead's with its handover brief or why it is missing (`read`). On demand only: no start line carries it (JSW-59) | `jsw` |  | 73 (closed) |
| Sign in as another agent (a manager) | `jsw.sh login --request [--label L] [--scopes S,…] [--lane KEY,…] [--hours H]`: show the user the `link` and the `check` code it prints, then `jsw.sh login --wait` in the background, which ends signed in, or with exit 8 (denied) or 9 (nobody answered in 10 minutes). With a start code from the user instead: `jsw.sh login --code C`. `jsw.sh whoami` at each session start. The token is this conversation's only (a file per app URL and conversation) | `jsw` |  | 49 |
| Sign in again before a session ends | `jsw.sh login --request --again`, then `login --wait`: the same label, rights, lane and hours, and the runs stay its own. `whoami`'s `session.ends_soon` and a line on stderr say when; it works after the end too | `jsw` |  | 49 |
| Allow or deny a sign-in | the page its link opens (`/allow/<id>`), also reached from the notice on every page and Waiting on you: compare the check code, untick what it doesn't need, Allow or Deny. Never an agent's | `user` |  | 49 |
| Stay signed in to two of these apps in one browser (this computer's and a station's) | sign in to each once, at any address: each installation's cookies have names of their own, also on one host at two ports. After the update that brought this, everybody signs in once more | `user` |  | 36 |
| Make a start code | the lead's: Settings → Lead, "New lead conversation"; a manager's or a station's: Settings → Agents (`settings`; a station reads only, JSW-100; tick `backlog` for a manager that files findings) | `user` | a manager needs none: it signs in by a link (above); its token lasts 12 h unless asked for more (≤ 168), a lead conversation has no expiry |  |
| The lead seat | nothing to take (JSW-55): the live lead conversation shares it with the user, so its triage, requests, plans and ideas' writes go through `jsw` as they are, and the user is never refused. A token that isn't the live lead conversation's is refused `plan` | `jsw` |  | 47 (closed) |
| Read the away grant (what the user lets the lead do in their place) | `jsw.sh whoami` → `session.away`: `on`, `until`, `ended`, `boxes`, and `in_force`, the boxes usable now (`merge`, `done`, `wipe`, `approve`, `answer`, `permission`, `land-story`). Before each action a box gates, every time: never from memory, a handoff or what the user said earlier | `jsw` |  |  |
| Switch away mode, tick its boxes, set its end | Settings → Lead (`settings`) | `user` |  |  |
| Revoke a lead conversation or an agent session | Settings → Lead, Settings → Agents (`settings`) | `user` |  |  |
| What `jsw` and the app speak | `jsw.sh version` | `jsw` |  |  |

## Issues, runs and cards

| Operation | Official route | Status | Until then | Item |
| -- | -- | -- | -- | -- |
| Issues in flight, what waits on whom | `jsw status [--project P]`; across stations `/jst-status` (local prototype) | `jsw` |  | 15 |
| An issue's whole picture | `jsw issue KEY` | `jsw` |  |  |
| Start an executor or reviewer run | `jsw run executor\|reviewer KEY [--note F] [--profile N]` | `jsw` |  |  |
| Ask for changes on a run that finished | `jsw run … KEY --revise --note F` (one that stopped too: it goes on, told how it stopped); a session with little room left before its context limit is refused with how much, unless `--anyway`; one at its limit always (the next row) | `jsw` |  |  |
| Go on from a run that reached its context limit (`outcome` `context_limit`) | `jsw run show RUN` for its report (what it did, what is left), then `jsw run … KEY --fresh --note F` with it; the page: Start fresh with its report | `jsw` | by hand on purpose: whether the app hands over by itself is undecided | 286 |
| Set how long a kind of run works before its one notice, and how large its conversation may get | the project's Setup → Workers → Run limits (staff; `POST projects/<p>/run-limits/` `{kind, minutes}` or `{kind, tokens}`): a change counts at once, for live runs too | `user` |  | 286 |
| Go on with a run that stopped (cancelled, failed, lost, on the usage limit) | `jsw run resume RUN [--note F] [--anyway]` (JSW-177): the same session, told how it stopped, and the note if there is one; `jsw run show RUN`'s `go_on` says beforehand how, from which run, or why not. Of one that ended more than a day ago `jsw` says so on stderr (and that its issue is Done, or its request had failed) and goes on; the page asks once. For a playground's chat: `jsw playground say`. The page: Continue in the run's box. **After the usage limit** it waits for the reset (refused when its resume is queued already), or `--now` (at once: the user's word that the usage window is open, so every run of the station waiting for it goes too; a stop after it brings the hold back), a job's run too (`run`: staff, the lead; JSW-65); the run's limit notice: Resume after the reset, Resume now | `jsw` |  | 108, 128 |
| Start a QA run by hand | `POST projects/<p>/instances/<id>/runs/` `{kind: "qa", note}`, the note's lines `plan=…`, `evidence=…` (`run`) | `API` | the issue's QA button (as the user) |  |
| Cancel a run | `jsw run cancel RUN` (JSW-177), recorded under the caller's name; its session is kept, so it can go on. Who, by its kind: `run` on its issue (an executor, a reviewer, QA, a chat turn), `plan` (an assigner, a Convert to issue; a job's run, its manager run included: the job's cancel rule, JSW-100), the user alone (the Stack tab's steps, a handover). A command it had detached lives on | `jsw` |  |  |
| Wait until a run asks, ends or changes; until a landing ends | `jsw wait RUN… --until ask\|end\|change`, each form woken by a run's notices too (`woke` `notice`: past its minutes, near or at its context limit; wait again from `after`); the lead's watch over every run it started: `jsw wait --mine` (JSW-111: the app keeps the session's runs, a run queued meanwhile joins; a lead's are the seat's, an earlier lead's live runs included, JSW-115, armed at the lead's start; the lead skill's §4 loop, in the background, re-armed after each wake). Its landings are in it too (JSW-116): the one `jsw merge KEY` queues (it prints its `id`) and the user's Merge on an issue one of its runs worked. Any other landing: `jsw wait --landing KEY\|ID --until end\|change` (at once, `end`, if it has ended, whatever `--until` says, with its `status` and `error`; else `end` on its end, `change` on each step) | `jsw` | never poll the database, never a list of runs kept by hand; never `jsw events --follow` as a watch without `--first` or `--until-type T` (`--limit` caps a page, not a follow: the task never ends) |  |
| A run's outcome, report, PRs, cost, the subagents it went on without | `jsw run show RUN`, `jsw runs cost RUN…` | `jsw` |  |  |
| Read a finished run's record from the world again (an assigner's issues from Jira, then its backlog request moves on; an executor's or a reviewer's PRs from GitHub), for a run whose record its end missed (a report worded otherwise, before JSW-128; Jira or GitHub down at its end) | `jsw run relink RUN` (`plan`: staff, the lead; JSW-128), when the run's `error` says its issues or PRs couldn't be read, never because its outcome is empty right after it ended: an assigner's `run.finished` carries its final outcome, its `issue_keys` saved with it (JSW-144), and `keys_kept_at` null in `jsw run show` means its issues aren't read yet (the app keeps them itself once Jira answers). Never fix a run's keys or PRs, or move its request, by hand | `jsw` |  |  |
| Answer a question card (as the agent) | `jsw ask answer ASK --option LABEL…` / `--recommended` (`answer`; the lead only under away mode's "Answer question cards" box, an assigner's card always: it is `plan`) | `jsw` |  |  |
| Relay the user's own answer to a card | `jsw ask answer ASK --option LABEL… --relayed` (`answer`, no away box): recorded as the user's, `admin (relayed by lead-3)` | `jsw` |  |  |
| Decide a permission card | the card, by the user (`permission`); the lead under away mode's "Answer permission cards" box: `jsw ask answer ASK --allow\|--deny [--note T]`, that call only, never a rule for the run or the project | `user` | give a verdict and ask |  |
| Events, the outbox | `jsw events [--after N] [--types T] …`; following them: `--follow [--timeout D]`, which stops on its first match with `--first` or on a type with `--until-type T` (JSW-116) | `jsw` |  |  |

## Playgrounds (JSW-122, JSW-124)

A playground is a worktree with no issue (`playground/<name>` in every repo), live work first and an issue after.

| Operation | Official route | Status | Until then | Item |
| -- | -- | -- | -- | -- |
| List the live playgrounds | `jsw playground list [--project P]` (`GET active/`'s `playgrounds`) | `jsw` |  |  |
| Make or discard a playground | New playground: `POST projects/<p>/playgrounds/` `{name}` (`command`); Discard: `POST projects/<p>/instances/<id>/ops/` `{action: "wipe", confirm: true}` after reading `GET …/instances/<id>/changes/` (`wipe`) | `API` | the playground's page, as the user; or, from a session, `bash jira-sdlc-plugin/plugins/jira-sdlc/skills/_shared/scripts/posix/repos.sh playground <name>` in the main checkout (the `cmd` row below): the app adopts it at its next instances sync and records no maker, so say so | 705 |
| Send a playground's session a message | `jsw playground say ID (--note-file F \| --text T) [--fresh] [--anyway]` (`POST playgrounds/<id>/chat/` `{message, chat?, fresh?, profile?, subagents?, anyway?}`, `run`; a session with a lane is refused): the next turn, queued in its worktree, committing on its branch, never pushing. A playground has several chats: the message goes on with the one Claude last answered in, or with `--fresh` starts a new one. By the API, `chat` (an id from the read's `chats`) goes on with that one, however old, and `profile` (a worker profile's id, not a retired one) sets the model from this message on, the session kept; `subagents` (a profile's id, or `"same"`: as the chat) fixes the model and effort every subagent of the chat runs on from this message on, whatever the chat asks for; `chat` with `fresh` is refused. One turn at a time in the worktree, whichever chat it is in. It prints the turn: `jsw wait <its id> --until end`, then read the reply. Its cards are any run's (`jsw ask answer`) | `jsw` | `jsw` has no option for `chat`, `profile` or `subagents`: the API | 945 |
| Link a subagent the lead started to the playground it works in | `jsw playground agent ID AGENT [--session SID]` (`POST playgrounds/<id>/agents/` `{agent, session?}`, `run`), as soon as the Agent tool answers with the id: the page's Subagents tab shows it under the message that led to it and adds its cost, and a message, Convert to issue and Discard wait for it while it works (409 with the reason; `jsw playground say --anyway`, or `anyway: true` in the API's body, goes on beside it). Only the calling lead's own; an older lead's with `--session <its conversation's id>`, while its transcript exists. A chat's own subagents need no link | `jsw` | the page's Subagents tab offers a lead's that edited files there, with Link it |  |
| Read a playground's subagents | `GET playgrounds/<id>/agents/`: by who started them (`callers`: a chat, or a lead) and by message, each with its model, time, context, tokens, cost, state and what it is doing, and each caller's own context; `unlinked`; the playground's `cost`, each dollar once. One's conversation: `GET playgrounds/<id>/agents/<agent>/?session=<its session>&after=<offset>` | `API` |  |  |
| Send pictures with a message to a playground's session | `POST playgrounds/<id>/chat/` as `multipart/form-data` (`run`): `message` (text, may be empty when there are pictures), `fresh` (text, `true` or `false`; optional), `chat`, `profile` and `subagents` (text, an id each, `subagents` also `same`; optional) and an `images` part per picture: PNG, JPEG, GIF or WebP, up to 10 MB each and 5 a message. All or nothing: a 409 says why and keeps no picture. The turn's prompt names each picture's path for claude to open. `jsw playground say` has no option for it yet | `API` |  | 924 |
| Read a playground's chats | `jsw playground chat ID [--full]` (`GET playgrounds/<id>/chat/`): every chat's turns, each with its message, its reply and the subagents that stopped or failed in it and never finished (`unfinished_subagents`), the one live, the session the next message resumes (`resume`: its id, turns, last context; null when it starts one), and why a message can't be sent now. With `--full` also each turn's `chat`, `chats` (each chat's first words, turns, cost, context, model, what its subagents are fixed to (`subagents`, null = the same as the chat) and the turn under way) and `default_profile`, what a new one runs on. One chat alone, by the API: `?chat=<id>` or `?chat=latest` (404 for an unknown one). Kept, read only, after Convert to issue | `jsw` | one chat alone: the API | 945 |
| Ask a session to resume its subagents that the usage limit stopped (the run or the turn went on without them: `unfinished_subagents` with `state` `limit` in `jsw run show RUN`, `jsw playground chat ID`) | `POST projects/<p>/runs/<id>/subagents/resume/` (the run's revise scope): the app writes the message, a chat's next turn or another run's revision; 400 with why not (with little room left it takes `little_room: true`, as the button sends once the page has said so). A run that stopped on the limit itself needs none: `jsw run resume RUN` asks the same | `API` |  | 1024 |
| Read the pictures sent in a playground's chat | each turn's `files` (`id`, `name`, `type`, `size`, `url`, `missing`) in `GET playgrounds/<id>/chat/`, then `GET playgrounds/<id>/chat/files/<file>/`, a file's `url`, for the picture itself (404 for a file not of this chat, or `missing`: its bytes aren't on this machine). `jsw playground chat ID` shows the `files` with `--full` only, so without it a turn of pictures alone reads as an empty message; no verb fetches a picture yet | `API` |  | 924 |
| See a copied run's transcript in an instance (a playground's or an issue's page in the copy) | none: `./stack start --instance N` copies the database and the conversations, not `data/runs/` | `gap` | copy each run's folder you need, read-only, from the main checkout to the worktree: `cp -r jira-sdlc-web/data/runs/setup-<id> <worktree>/jira-sdlc-web/data/runs/` (the copy's own runs are untouched); say so | 706 |
| Look at an instance's page signed in (screenshots, headless) | none: no shared script | `gap` | a headless Playwright script kept outside the repos (Playwright from `~/projects/chess-app/chessapp-analyze-v1/node_modules`, as `jira-sdlc-web/frontend/CLAUDE.md` says) that signs in at `/login` as the instance's UI-check user: a wrapper reads `JSW_UI_CHECK_USER`/`JSW_UI_CHECK_PASSWORD` from the main checkout's `jira-sdlc-web/backend/.env.local` into the script's environment only (never printed, never read into the chat); a script that signs in without the page takes the CSRF cookie's name from `GET auth/session/`'s `csrf_cookie` (each installation's own), never a fixed one; for a whole page, grow the viewport to `<main>`'s scrolling element's `scrollHeight`, then cut it with `convert x.png -crop 1600x2000 +repage s-%d.png`. lead-45's is `/tmp/lead45-ui/run.sh <path> <out.png> <width> <height> <full 0\|1>` | 707 |
| Build a page live with the user (a UI iterated on together) | none written | `gap` | 1. a playground of the project that owns the page (row above), its instance's copy at its frontend URL (`./stack status --instance N`); 2. the runs' transcripts the page shows (row above); 3. a first version from the user's words, then rounds: each round's words recorded on the idea (`jsw backlog idea question add` + `answer --relayed`), the change built in the worktree (the playground's chat, or a subagent editing the worktree directly when the user says so), committed on `playground/<name>`, never pushed; the frontend's dev server reloads by itself, a backend change needs `./stack restart api --instance N`; 4. screenshots from the row above shown to the user each round; 5. when it's right, Convert to issue (the user's). A process is stopped only through the worktree's own `./stack` or a PID from it, never by name | 707 |

## Backlog and planning

| Operation | Official route | Status | Until then | Item |
| -- | -- | -- | -- | -- |
| Add, list, show items | `jsw backlog add\|list\|show …`: adding is the `backlog` scope (JSW-100: the lead's, a manager's whose start code ticked it, a job's manager run's own token; never a station's, nor an executor's or a reviewer's run: what a run found is filed afterwards, by the lead or a job that re-reads it); each item records who added it from the token (`added_by`). `manage.py backlog` also allowed, records a free-text `--by` (`added_by.kind` `command`) | `jsw` |  |  |
| See the project's tags, tag an item, list by tag | `jsw backlog tags` (each tag, how many open items it has); `jsw backlog add … --tag T…`, `jsw backlog edit ID --tag T… --no-tag T…` (an item in any state), `jsw backlog list --tag T…` (the items with all of them): the `backlog` scope, whoever may add an item (backlog 1020). An unknown tag is refused with the closest one | `jsw` |  |  |
| Change the list of tags | `jsw backlog tags add NAME… \| rename NAME NEW \| merge NAME --into NAME \| remove NAME` (`plan`: the lead conversation), or the Backlog tab's Tags…; a rename, a merge and a removal change every item that has the tag. A new tag only when none fits | `jsw` |  |  |
| Tag the items from before the tags | the user's, once per project, in the main checkout (`jira-sdlc-web/backend/server`): `manage.py backlog tags suggest --project P --out F [--words TAG=WORD,WORD]…`, look the file through and change it, `manage.py backlog tags apply --project P --file F --by B`. Nothing is tagged before the user has looked | `user` |  |  |
| Triage an item | `jsw backlog triage ID` (`plan`: the lead conversation) | `jsw` |  |  |
| Edit an item (its text, refs, urgency) | `jsw backlog edit ID [--title T] [--what-file F] [--why-file F] [--urgency U] [--impact I] [--ref R]… [--no-refs]` (staff and the lead; JSW-127): `--ref` adds to its refs, `--no-refs` clears them first (`--no-refs --ref X` leaves exactly `X`) | `jsw` |  |  |
| Merge, reject, reopen an item | `jsw backlog merge ID --into ID`, `jsw backlog reject ID --reason R`, `jsw backlog reopen ID` (`plan`: the lead conversation; JSW-127). A rejected item keeps its text, refs and history; reopen undoes a merge or a reject | `jsw` |  |  |
| Close an item as done by an issue | `jsw backlog done ID --issue KEY` (`plan`: the lead conversation; JSW-127): planned with `KEY` in its issue keys, the issue's Done-ness read from Jira like any planned item's; refused in a request, merged or rejected (reopen first) | `jsw` |  |  |
| Make, edit, discard a request | `jsw backlog request make\|edit\|discard …` (`plan`: the lead conversation) | `jsw` |  |  |
| This station's teams (each role's profile, the default, the built-in) | `jsw teams` (`GET teams/`, anyone) | `jsw` |  |  |
| Plan a request (the assigner) | `jsw backlog request plan ID [--team NAME] [--profile NAME]` (`plan`: the lead conversation). The lead lists `jsw teams` and asks the user "which team?" first, naming each team's four profiles; it never picks one. Without `--team`, the station's default team; `--profile` is the assigner run's own | `jsw` |  |  |
| Plan a new issue from a prompt (a request of the text alone, no items) | the project page's **New issue** tab (JSW-145); its route `POST projects/<p>/backlog/requests/prompt/` `{text, epic?, team?, profile?}` (`plan`: staff, the lead): made and planned at once, titled by the text's first line, on `epic` (an epic's key of the project); a refusal leaves no request. No `jsw` verb: the lead makes a request of items (`jsw backlog request make`) as before | `API` |  |  |
| Change a planned request's team | `jsw backlog request team ID NAME` (`plan`): its runs not yet queued take the new team; a queued or running run keeps its profile | `jsw` |  |  |
| Edit an issue on its review screen | `PATCH projects/<p>/issues/<KEY>/review/` (`plan`) | `API` |  |  |
| Approve an issue | the review screen (`approve`); the lead under away mode's "Approve an issue" box: `jsw approve KEY` | `user` |  |  |

## Ideas (the stage before the backlog)

The writes are `plan`: a staff session's, or **the live lead conversation's, with no seat to take** (JSW-55,
`core.actors`): each is recorded under its author's name (`lead-3 for admin`). Another session (a manager, a run) is
refused them and leaves them to the lead or the user; `manage.py backlog idea …` is no longer a route for the lead
(it checks no rights and records a free-text `--by`). The reads are anyone's. An answer is `answer`'s: an agent sends
`relayed: true` (the user's own words). The API underneath (JSW-52): `projects/<p>/ideas/`
(`PATCH …/ideas/<id>/`, `…/status/`, `…/promote/`, `…/questions/`, `…/questions/<n>/answer/`, `…/withdraw/`) and
`GET ideas/questions/`.

| Operation | Official route | Status | Until then | Item |
| -- | -- | -- | -- | -- |
| List, show ideas | `jsw backlog idea list [--status S] [--q T]`, `jsw backlog idea show ID` | `jsw` |  |  |
| Add an idea (the user's words, a design body) | `jsw backlog idea add --title T [--words-file F] [--body-file F] …` (`plan`: the lead conversation) | `jsw` |  |  |
| Edit an idea, its refs and links | `jsw backlog idea edit ID …` (`plan`: the lead conversation) | `jsw` |  |  |
| Explore, shape, park or drop an idea | `jsw backlog idea status ID S [--reason R]` (`plan`: the lead conversation; dropped needs a reason) | `jsw` |  |  |
| Promote an idea into backlog items | `jsw backlog idea promote ID (--item T… \| --item-file F)` (`plan`: the lead conversation) | `jsw` |  |  |
| Ask or withdraw a question on an idea | `jsw backlog idea question add\|withdraw …` (`plan`: the lead conversation) | `jsw` |  |  |
| The open questions across every idea ("waiting on you") | `jsw backlog idea question list [--status S]` | `jsw` |  |  |
| Relay the user's answer to an idea's question | `jsw backlog idea question answer ID N (--answer A \| --answer-file F) --relayed` (`answer`) | `jsw` |  |  |
| Amend an answered question (the user refines an answer later) | none: an answer is accepted once (`ideas.answer` refuses a question that isn't open) | `gap` | append, never overwrite, a dated addition that says it was written by hand: `manage.py shell`, `IdeaQuestion.objects.select_for_update().get(idea_id=I, number=N)`, `q.answer = q.answer.rstrip() + addition`, `q.save(update_fields=["answer"])`, `Idea.objects.filter(pk=I).update(updated=timezone.now())`, in one transaction. No event is emitted. Idea 1's question 3, 2026-11-29 | 62 |

## Epics (JSW-76)

An epic is a Jira Epic holding a whole topic: its issues and stories are its children in Jira; the app links the rest
of the topic to it (ideas, backlog items, requests, jobs, refs) and counts what is done and what is left. Writes are
`plan` (the lead conversation, or the user on the Epics tab and the epic's page). The API underneath:
`projects/<p>/epics/`, `epics/<KEY>/` (`…/jira/`, `…/links/`).

| Operation | Official route | Status | Until then | Item |
| -- | -- | -- | -- | -- |
| List a project's epics, with done and left | `jsw epic list --project P` | `jsw` |  |  |
| Read an epic: each kind with its state, done and left | `jsw epic show KEY` (its description as Jira holds it: the epic's page, read live) | `jsw` |  |  |
| Make a new epic | `jsw epic add --project P --summary S [--description-file F]` (`plan`): made in Jira by the app, as the assigner | `jsw` |  |  |
| Link or unlink an idea, item, request, job or ref | `jsw epic link\|unlink KEY KIND TARGET` (`plan`); or the epic's page, or the thing's own page | `jsw` |  |  |
| File an issue or a story under an epic | a request on the epic (its assigner gets `Epic: <KEY>`); an existing one: `cmd`: `jira.sh --role assigner issue edit KEY --parent EPIC` (`--no-parent` takes it off) | `cmd` |  |  |

## Jobs (JSW-62, JSW-63)

A project's job: a kind's skill, or a prompt, run as a manager in steps and its agents, all app runs
(`jira-api-reference.md` §14). A kind is a skill the user added in the app (Jobs → Kinds) with its card and
defaults; `--skill` went with JSW-63. The first real one is architecture review 02, from the Architecture review kind;
the skill uses these verbs instead of sub-agents.

| Operation | Official route | Status | Until then | Item |
| -- | -- | -- | -- | -- |
| List the job kinds (each a skill added on purpose, its card, its skill's check) | `jsw job kinds`; the Jobs section's Kinds tab | `jsw` |  |  |
| Add, edit or remove a job kind | Jobs → Kinds: Add kind (the skill's name as invoked, `plugin:skill`, or its folder's path; Check first), Edit, Remove (staff, `settings`) | `user` |  |  |
| Start a job the app drives | Jobs → New job (picks the project) or the project's Jobs tab, New job (staff): a kind, its defaults filled in, or a prompt; or `jsw job start --project P (--kind NAME \| --prompt-file F) [--args T] [--title T] [--drive fresh\|continue] [--team NAME] [--environment main\|worktree\|instance] [--tools shell,web,write]` (`plan`, JSW-100: staff and the lead; a kind's defaults fill what isn't given, its environment included; the boxes only with a dedicated environment, JSW-101) | `jsw` |  |  |
| Run a job from this conversation (terminal) | `jsw job start --project P (--kind NAME \| --prompt-file F) --drive terminal`, then the skill's steps through `jsw job plan --propose F`, show the plan in chat, the user runs it on the job page's plan card (this conversation is refused `job plan --run` and `--revise` on its job, whatever session it holds and after a Take over too, JSW-100), `jsw job wait --until change`, `jsw job agent start --node ID` per node, `jsw job wait --until agents`, `jsw job report F` (or `-`, the text on stdin). This conversation's own jsw session drives it; starting it is `plan`, so it is the lead | `jsw` |  |  |
| Read a job, its plan, its nodes' runs, its report | `jsw job show JOB` (a prompt job's instruction: `prompt`), `jsw job list --project P`; a node's run in full: `jsw run show RUN`; every project's jobs: the Jobs section; the ones in flight: Active | `jsw` |  |  |
| Answer an app job's plan card | the job page (staff): merge, drop, add, Run, or Revise with a note; the lead relays the user's answer: `jsw job plan JOB --run [--edits F]` / `--revise --note T` (`plan`; never on a job whose conversation it is, JSW-100) | `user` |  |  |
| Wait on a job | `jsw job wait JOB --until plan\|agents\|end\|change` (a stopped, done or cancelled job ends every wait) | `jsw` | never poll the database |  |
| Carry a stopped job on, or cancel it | `jsw job retry JOB`, `jsw job cancel JOB` (`plan`, JSW-100: staff and the lead); the job page's Retry and Cancel | `jsw` |  |  |
| Resume a job paused on the usage limit now | `jsw job resume JOB` (`plan`, JSW-100: staff and the lead): the user's word that the window is open; its held nodes go now, a limit-stopped node's session resumes (JSW-65); the job page's and its row's Resume now | `jsw` |  | 108, 128 |
| Hand a terminal job to the app | the job page's Take over, once that conversation has gone quiet (`settings`: the user's) | `user` |  |  |
| A job's manager run's own calls | `bash <the plugin's jsw.sh> <verb> …` by that absolute path, with the run's `JSW_TOKEN` and `JSW_JOB` (set by the app): only its job's verb of its step, from its own session, and `jsw backlog add` on its job's project (JSW-100), recorded as the run. The app allows only that command shape (plain words and quoted strings; `job`, `run show` and `backlog add`; no option before the verb, no `--url`; every file operand `-`, its stdin: `--propose -`, `--edits -`, `--brief-file -`, `--what-file -`, `--why-file -`, `job report JOB -`, never a path, which would carry any file it can read into the app; at most one quoted here-document for that text): any other shell command, and any tool but Read, Grep, Glob and AskUserQuestion, is refused without a card (JSW-101). Claude Code's own read-only commands (`ls`, `cat`, `git log`) still run without reaching the app, and an allow rule in a Claude Code settings file would too | `jsw` |  |  |
| Wipe an ended job's dedicated environment (its worktree, branch and instance) | the user's: the job page's Wipe; the lead only when the user said so, under its away mode's Wipe box or the user's wipe grant on the project: `jsw job wipe JOB`; never another agent or a job's run. Refused while the job runs, and while the worktree holds uncommitted or unpushed work (`repos.sh remove-check`, as the Instances tab's Wipe). The environment is made at the job's start and released (an instance stopped, the worktree kept) at its end, by the app (JSW-101) | `jsw` |  |  |
| List the machines (jobs version 2: a state machine decides the steps), what each starts as | `jsw machine list` | `jsw` |  |  |
| Start a job on a machine | `jsw machine start NAME --project P [--set PATH=VALUE]… [--input-file F]` (`plan`: staff and the lead): the model, effort and tools (`web`, `project`) of each role are its input. No page yet | `jsw` |  |  |
| Read a machine's job, its agents' runs, its card, its report | `jsw machine show JOB`, `jsw machine jobs [--project P] [--waiting]`; an agent's run in full: `jsw run show RUN`; the Waiting list shows those with a card to answer | `jsw` |  |  |
| Answer a machine's card | the user's: a session relays the answer they gave in chat, `jsw machine answer CARD ANSWER [--note T] [--data-file F] --relayed` (`plan`, so the lead's), recorded as theirs; refused without `--relayed` | `jsw` |  |  |
| Wait on a machine's job | `jsw machine wait JOB [--until card\|end\|change]` (an ended or stuck job ends every wait) | `jsw` | never poll the database |  |
| Cancel a machine's job, or try a stuck one again | `jsw machine cancel JOB`, `jsw machine retry JOB` (`plan`) | `jsw` |  |  |
| Resume a machine's agent stopped on the usage limit now | its run's: `jsw run resume RUN --now` (`plan`): the user's word that the window is open; without it the job resumes it after the reset by itself | `jsw` |  |  |

## Merging, landing, conflicts

| Operation | Official route | Status | Until then | Item |
| -- | -- | -- | -- | -- |
| Merge by the project's policy | `jsw merge KEY` (`merge`; the lead only under away mode's "Merge by policy" box; then the project's setting and its conditions decide). It prints the landing the app queued (`status` `queued`), or, when the app doesn't answer in time, the one queued since it asked, or says "asked, not confirmed yet" with exit 10 (JSW-179) and the command that waits for it, `jsw wait --landing KEY --queued-after N`, which never answers with a landing from before the question: run that before asking again; asked twice it is still one landing. A landing that gets no answer from GitHub asks again by itself, up to 6 times, and its tab says so: don't merge again meanwhile | `jsw` |  |  |
| The Merge button, cancel a landing | the issue's Landing tab (`land`) | `user` |  |  |
| Read a story: its plan, features, order, steps | `jsw story KEY` (`read`): the story as the machine last read it (`repos.sh story`, JSW-92: state, next action and who, each feature's); `jsw story KEY read` (`sync`) reads it again | `jsw` |  |  |
| Edit a story's order (a feature depends on another, or no longer) | the lead: `jsw story KEY depends FEATURE ON [--remove]` (`plan`: dependencies are planning, the user's decision "Lead can edit", JSW-92 round 5): the app writes Jira's Blocks link and refuses a cycle or a new dependency of a started feature. The user: the story page's order (the user's `relink`, run by the plugin through the app's confirmed entry, under the same refusals), or `user.sh relink` headless. A manager, a station or a run has no `plan` scope (403) | `jsw` |  |  |
| Start a ready feature of a story | `jsw story KEY start FEATURE` (`run`): its branch and worktree from the story's branch, its executor in its own instance. Or the story page's Start; automatic under the `start-features` grant (the user's) | `jsw` |  |  |
| Land a story into development | `jsw merge STORY` (the `land-story` scope: `merge`, and the lead only under away mode's "Land a story" box; then the project's setting and its conditions decide). The story page's "Land into development" is the user's | `jsw` |  |  |
| Land an issue's member pointers (JSW-88) | the landing queue runs the lander through `repos.sh merge` (Merge, `jsw merge KEY`; JSW-92: the app's confirmed entry, `JSW_ENTRY`, one per merge call, never a session's); headless, `cmd`: `repos.sh land KEY --role <r>` (or `repos.sh advance KEY`) from any checkout, after the member PRs merge, then merge the landing PR once green. Never `./stack land` for skills' work: that is for hand-made member changes | `jsw` |  |  |
| Prove a commit is the lander's | `cmd`: `repos.sh land --check --commit SHA` (`covers=`: what a review must cover) | `cmd` |  |  |
| Read an issue's state and next action, the conflicts | `cmd`: `repos.sh next KEY --role <r>` (the story machine, every kind of issue: `state=`, `action=`, `who=`; `conflict` with its files; JSW-93 deleted `gate`), `repos.sh conflicts --branch B` in the worktree | `cmd` |  |  |
| Refresh a branch from its parent (JSW-89) | `cmd`: `repos.sh refresh [KEY] --role <r>` (R6, by hand: a feature from its story's branch, an issue or a story from development, members first, pushed in plumbing, an approval kept; a real conflict pushes nothing, and on a story creates its refresh feature). `repos.sh advance` runs it at R1, R2 and R4, `repos.sh land` at R5, the executor's step 2 at R3. Never in a worktree a run has leased | `cmd` |  |  |
| Record a story's QA result (JSW-90) | `cmd`: the QA run, from the story's worktree: `repos.sh record qa passed\|failed\|incomplete --plan FEATURE\|findings --role reviewer` (the round's `jsw/qa` posted once every plan has a result; without `--plan`, a whole round) | `cmd` |  |  |
| Record a finding on a story (JSW-90) | `cmd`: a run on a story's feature that notices a problem outside it: `repos.sh record finding STORY --text "…" --role <r>` (once per text; the run never fixes it) | `cmd` |  |  |
| Confirm a failed QA round's fixes feature, dismiss a finding, land without passing QA, release a stopped story's landing hold, re-point a dependency (JSW-90, JSW-113, JSW-91) | the user's, headless: `user.sh confirm-fixes STORY [--findings ids] [--leave-out ids] [--part n]`, `user.sh dismiss STORY --finding ID --reason "…"`, `user.sh override STORY --reason "…"`, `user.sh release-hold STORY --reason "…"` (a stopped or abandoned story's hold on the landing lock under `JST_STORY_QA_ON_REFRESH=hold`: the reason on the story as "Releasing the landing hold", then "Landing hold released" once it is), `user.sh relink B --drop A\|--add A`: each behind its permission prompt (the project's "always ask" rule), and it refuses inside an app run. In the app: the story page's buttons (JSW-92 round 4: Dismiss, Confirm fixes, Land without passing QA, the order; round 5: Release the hold, shown while `repos.sh story`'s `hold=` line says the landing lock is held for the story), the user's clicks, which the plugin runs through the app's confirmed entry (`JSW_ENTRY`, contracts/user-entry.txt); `POST stories/KEY/commands/` refuses every session and run (403). The `repos.sh` verbs under them (`fixes`, `dismiss`, `record qa override`, `release-hold`, `merge`, `relink`) refuse unless `user.sh` runs them or the app's confirmed entry does, and inside an app run. No session runs them on its own | `user` |  |  |
| Merge an issue's PRs, land a story, with no app (JSW-91, D7) | the user's: on GitHub, in the order the reviewer's report lists; or the user says "you merge" and the session runs `user.sh merge KEY` (a story: `user.sh land STORY`), behind its permission prompt: only commits a `jsw/review` success covers, in the machine's order (members, the lander, the root's last), then advance (ready for Done at once). It refuses inside an app run: there, `jsw merge`. The app's landing runs the same `repos.sh merge` through the app's confirmed entry (JSW-92: `JSW_ENTRY` with that entry's secret, one per merge call, which the app confirms; a session can't use it) | `user` |  |  |
| Move an issue to Done | the user's, by hand or the project's automation: nothing moves it, nor asks to (D9); `repos.sh advance KEY` prints `notice=KEY ready-for-done` once merged, and reconciles In Progress and In Review | `user` |  |  |
| Read a story's state, its features' readiness (JSW-72) | `cmd`: `repos.sh story STORY --role <r>` (the skills'; `plan` was deleted in JSW-93); a session acting on the app reads it with `jsw story KEY`, above | `cmd` |  |  |
| Cut a story's ready feature, its branch, or its worktree once every feature merged (JSW-72) | `cmd`: `repos.sh advance STORY --role <r>` cuts what is due (the reviewer runs it as features land), `repos.sh cut KEY --role <r>` one cut by `next`'s answer (refused while blocked, stopped, unknown or merged); a session starts a ready feature with `jsw story KEY start FEATURE`, above | `cmd` |  |  |
| Add or remove a story's "depends on" edge (JSW-72) | `cmd`: `jira.sh --role assigner issue link add\|remove B --blocked-by A` (the assigner's, while it plans the story); once the story is in the app, the user's on the story page, above | `cmd` |  |  |
| Re-check conflicts (the card's Refresh) | `POST projects/<p>/instances/<id>/conflicts/refresh/` (`sync`) | `API` | `conflicts.refresh(instance)` |  |
| Let the agent resolve a conflict | `POST projects/<p>/instances/<id>/resolution/` (`run`) | `API` |  |  |
| Resolve a conflict by hand, the merge screen | the merge screen (`merge-screen`) | `user` |  |  |
| Set or clear a grant | the issue's grants (`grant`) | `user` |  |  |
| Move an issue to Done | Jira, by the user; an agent with the user's per-issue `done` grant (`GRANTED`), or the lead under away mode's "Done" box: `jira.sh --role R issue transition KEY --to <Done>`, after reading the box in `whoami` (the app has no endpoint for it, so nothing but that read checks it) | `user` |  |  |
| Update the stations after a landing | `./stack update` in each main checkout (PC2: `ssh pc2 'bash -lc "…"'`), a stack contract verb (item 410): it fetches first and, while a service the new code needs restarted runs work a restart would kill (Dagster: JSW-97, `pipeline/busy.py`: syncs, liveness, statuscheck and stations' pulls don't count; skill runs, instance ops, setup/story actions and landings do, queued too), pulls nothing and exits 3 naming it (`{"busy": …}`; 4 when that can't be read): run it again once that is done. Otherwise it pulls, installs, migrates and restarts what needs it; its last line is `{"updated": …}` | `cmd` |  |  |
| Start the app with the PC, on current code | `./stack autostart on` / `off` / `status` in the station's main checkout: at the PC's start it runs `./stack update`, then `./stack start`. Off by default; at the user's ask, since `on` needs `sudo loginctl enable-linger <user>` from them once | `cmd` |  |  |
| Bring the app's database back (the page says it is down; `jsw` prints it and exits 1) | the command the page and the API's 503 name (`{error, reason: "database_down", start}`): `./stack start` in that checkout, `--instance auto` in a worktree. It touches no service that runs. When Docker restarts it comes back by itself, unless it was stopped with `./stack stop`. A run that ended meanwhile is recorded within two minutes: don't start it again before | `cmd` |  | 1147 |
| Read how a station's last update or start with the PC went | `./stack autostart status` there (the reason, the last database backup), `./stack logs autostart`; from the hub, `GET stations/` (`update`) | `cmd` |  |  |
| Give an app a secret key of its own (`start`, `restart`, `update` and `status` say in one line that it is public) | the user's word first, everybody signs in once more: `./stack new-secret-key` in that app's main checkout, `--instance auto` in a worktree. It writes a random key, never shows it, and restarts the api; agents' tokens go on. Never read or type a key | `cmd` |  | 1105 |
| Put a database backup back | by hand, by the user: `jira-sdlc-web/stack.d/README.md`, *Starting with the PC* | `user` |  |  |
| Make or remove a playground from a terminal | `./stack clone <name>` / `./stack discard <name> [--confirm]` in the main checkout (item 410: no plugin, no app), or `repos.sh playground <name>`, which runs the clone, adds jira-sdlc's part and starts the instance (`./stack start --instance N`, JSW-133); the app's instances sync adopts a terminal's playground (its page, chat, Convert, Discard) and marks one discarded from a terminal gone | `cmd` |  |  |

## Instances

| Operation | Official route | Status | Until then | Item |
| -- | -- | -- | -- | -- |
| Read an instance, its N, its owner | `cmd`: `./stack status --instance auto` in the worktree (stack contract 3, JSW-133: its first line, `instance: N (owner: <path>)` or `instance: none`); the Instances tab | `cmd` |  |  |
| Give a worktree its instance, or free it, from a terminal | `cmd`: `./stack start --instance auto --kind issue` (or `job`) in the worktree takes the lowest free N of the kind's range (the one it holds, on a rerun); `./stack stop --instance auto`, then `./stack teardown --instance auto`, frees it. No claim or release verb, no hook for a stack project: the executor's step 1a and the reviewer's cleanup run these | `cmd` |  |  |
| Refresh the instances | `POST projects/<p>/instances/` (`sync`) | `API` |  |  |
| Start, stop, tear down | `POST projects/<p>/instances/<id>/ops/` `{action}` (`command`) | `API` | `instance_ops.queue_op(row, "stop", by=…)` | 40 |
| Stop a landed issue's instance | none needed: the app does it, once per landing, as the landing's last step, or at the next read of the instances for a merge made another way or a worktree that was busy. Started again on purpose, it is kept. To free a landed instance now, stop it (the row above) | `API` |  | 181 |
| Wipe a landed issue's instance | the same, `{action: "wipe"}`: `command`, and a per-issue `wipe` grant or, for the lead, away mode's "Wipe" box | `gap` | stop first, then `instance_ops.queue_op(row, "wipe", by=…)`, at the user's ask | 40 |
| Make a playground (a worktree with no issue, its instance started) | `POST projects/<p>/playgrounds/` `{name}` (`command`); the Instances tab's or `/active`'s New playground (JSW-122) | `API` |  |  |
| Convert a playground to an issue (one Jira issue, its branches renamed and pushed, its PRs, the row the issue's) | `POST projects/<p>/instances/<id>/convert/` `{note?}` (`plan`; the playground's page's Convert to issue, JSW-123): a `convert` run, the assigner's playground mode in its worktree; follow it as any run (`jsw run show`, `jsw wait`), its cards answered as any run's. `GET` the same path reads its convert runs. Refused on an instance | `API` |  |  |
| Read what a worktree changed, per repo (a playground's page) | `GET projects/<p>/instances/<id>/changes/` (`repos.sh diff`, read now) | `API` |  |  |
| Discard a playground (its instance, worktree and branches, unpushed work included) | `POST projects/<p>/instances/<id>/ops/` `{action: "wipe", confirm: true}`: `command`, and the project's `wipe` grant or, for the lead, away mode's "Wipe" box; refused without `confirm` (its answer says what goes). Read `changes/` first and tell the user what is lost | `API` |  |  |
| Remove a setup run's leftover worktree | none | `gap` | check clean, pushed, merged, no claim; `git worktree remove`, `git branch -d` | 45 |

## Jira

| Operation | Official route | Status | Until then | Item |
| -- | -- | -- | -- | -- |
| Read or change an issue | `jira.sh --role R issue view\|edit\|transition …` | `cmd` |  |  |
| Sync Jira into the app now | none (every 15 min at :05/:20/:35/:50) | `gap` | `sync_project_jira(Project.objects.get(slug=…))` | 37 |
| Import a repo's own board into Jira, numbers kept | none | `gap` | a script over `jira.sh issue create`, in id order, stop on the first mismatched key (CVJ, 2026-11-29) | 40 |

## Onboarding a project

Writes here are `settings`, the user's for agents today; `backlog/onboarding-by-agent.md` proposes a per-project
`onboard` grant (secret values stay the user's).

| Operation | Official route | Status | Until then | Item |
| -- | -- | -- | -- | -- |
| Register a project | `POST projects/inspect/`, `POST projects/register/` | `gap` | the user, in the UI | 40 |
| Read the checklist | `GET projects/<p>/setup/check/` | `API` |  |  |
| Run the checklist | `POST projects/<p>/setup/check/` (`sync`) | `API` |  |  |
| Read the Jira projects and statuses | `GET …/setup/jira-projects/`, `…/setup/jira-statuses/?key=K` (`settings`) | `gap` | `jira.sh raw GET /project/search`, `/project/K/statuses` | 40 |
| Write the team config | `PUT …/setup/team-config/` | `gap` | the Setup form, in the browser as the user | 40 |
| Choose a credential profile | `POST …/setup/credentials/` `{profile}` | `gap` | the Setup form | 40 |
| Write a secret value | `POST …/setup/secrets/` | `user` |  |  |
| WORKTREES_DIR (and its folder) | the secrets form | `gap` | `mkdir -p`; the user writes the key | 40 |
| Workflow trial | `POST …/setup/actions/` `{kind: "workflow_trial"}` | `gap` | the Stack tab | 40 |
| Survey, stack and release runs, their cards (JSW-132: the stack plugin's `/stack:survey` and `/stack:build`, and `/stack:release`, JSW-143; they never push, the app delivers the step's own branch, `stack/survey`, `stack/build` or `stack/release`, at the run's end with `repos.sh deliver` (which takes no other), its PRs the run's; a failed trial is a failed run, its branch kept undelivered) | `POST …/setup/runs/` `{kind}` | `gap` | the Stack tab; cards relayed as above. From a terminal: run the skill (`claude --plugin-dir jira-sdlc-plugin/plugins/stack`), then deliver its branch from the main checkout, `repos.sh deliver --branch stack/survey --title … --body-file …` | 40 |
| Teams: make, edit, the station's default (JSW-61; replaced the per-project worker profile defaults) | Settings → Teams (`settings`) | `user` |  |  |
| Tool rules (what runs may use without asking) | `POST projects/<p>/tool-rules/` | `user` |  |  |
| Run time limits, per kind (JSW-114: a run takes its kind's at its start; reading is anyone's, `GET projects/<p>/run-limits/`) | `POST projects/<p>/run-limits/` `{kind, minutes}`, `POST …/run-limits/<kind>/clear/` | `user` |  |  |
| Commit the new `.jst/` | none | `gap` | the user decides: a PR, or straight to the base | 39 |

## Stations and settings

| Operation | Official route | Status | Until then | Item |
| -- | -- | -- | -- | -- |
| Pair or re-pair a station | Settings → Stations, with the station's start code | `user` |  |  |
| Check a station | `POST stations/<id>/check/` (`sync`) | `API` |  |  |
| Read the stations, their pulls, whether each is ready | `GET stations/`: `ready` (`{state, detail}`), `repos` (how far each is from the hub's code), `update`, `renew_error` | `API` |  |  |
| Read this machine as a hub does | `GET station/`: its commits, its Dagster, its last update | `API` |  |  |
| Renew a pairing | nothing to do: the hub renews it itself at its check (`stations.md`); past its end, re-pair | `API` |  |  |
| Update a station from the hub | none: `./stack update` on the station (the row above) | `gap` | `ssh` to it |  |
| The usage window | `jsw runs cost`, `/jst-status` | `jsw` |  |  |
| QA setting, prices, credential profiles, agent sessions, lead conversations, away mode | Settings (`settings`) | `user` |  |  |
| The instances' UI-check staff user (QA signs in as it) | none yet: Settings → QA "Create", `manage.py qa_user` | `gap` | at the user's ask: in each station's main checkout, add `JSW_UI_CHECK_USER=ui-check` and `JSW_UI_CHECK_PASSWORD=<generated, e.g. secrets.token_urlsafe(24)>` to `jira-sdlc-web/backend/.env.local` with a script that checks the keys are missing, appends them, keeps the file `0600` and never prints the value (never read the file into the chat); then `./stack start --instance N` in the worktree, which creates the user (its step "Create the UI-check staff user"; a later start keeps the instance's database). `./stack restart api` doesn't. It is `is_staff` (every app write), never superuser (nothing checks it), never `admin` (the copy's admin would get this password). Done on the hub and PC2, 2026-11-29 | 53 |

## Changes

- 2026-11-29: written from the hub session's onboarding of conversationjs and its audit of what it did by hand.
- 2026-11-29: JSW-54, the ideas rows (`jsw backlog idea …`). The card relay row above is about a run's question card
  and stays a gap. JSW-52's API row (Backlog and planning) is folded into the Ideas section.
- 2026-11-29: the lead seat (triage and requests need it; no verb to take it, item 47); the UI-check user's workaround (item 53).
- 2026-11-29: the ideas' writes need the lead seat for an agent (the section said otherwise), `manage.py backlog idea`
  until then; amending an answer (a gap, item 62); the UI-check user is created by `./stack start`, not `restart api`.
- 2026-11-29: JSW-55, lead conversations. The lead is one conversation, started with `/jira-sdlc:lead <code>` and bound
  to its id; it shares the seat, so the seat row closes (item 47) and the triage, request and idea rows lose their
  `manage.py` route. New rows: the away grant (read from `whoami`), switching it (the user's). Relaying the user's answer
  to a run's card is a verb now (`--relayed`); deciding a permission card and approving an issue are the lead's under
  their away boxes (`ask answer --allow|--deny`, `approve`), the user's otherwise.
- 2026-11-29: starting the lead until items 70 and 71: `--plugin-dir` and `docs/lead-instructions.md` on the start line.
- 2026-11-29: JSW-56. The Lead view's line carries the plugin, the standing instructions (a field in the Lead view now,
  versioned) and the predecessor's recap, so *Start the lead conversation* loses its *Until then* route (items 70, 71).
  New rows: the handover brief (`/jira-sdlc:handover`, `jsw lead handover`), a late handover (the user's, in the Lead
  view), the instructions (`jsw lead instructions`), the recap (`jsw recap`).
- 2026-11-30: JSW-59. The lead's start line carries the predecessor's brief, not its recap, and the Lead view makes no
  code while the predecessor has none (its `/jira-sdlc:handover`, a late one, or starting without it). The brief has a
  budget (8,000 characters). New row: reading a brief alone (`jsw lead brief`); the recap is on demand only.
- 2026-11-30: JSW-61, teams: `jsw teams`, `request plan --team`, `request team`; the worker profile defaults row goes
  (Settings → Teams, the user's). Editing an item, and merging, rejecting or reopening one, are gaps (items 93, 96).
- 2026-12-01: JSW-65, resume now: `jsw run resume RUN [--now]` replaces the resume row's API-only route (items 108,
  128), and `jsw job resume JOB` resumes a paused job now.
- 2026-12-02: JSW-88, the lander: `repos.sh land` (the landing queue runs it) and `land --check`; no more landing by
  hand for the skills' work.
- 2026-12-03: JSW-89, refresh: `repos.sh refresh` (R1 to R6, members first, refresh features); no more hand merges of
  a parent into an issue branch, the executor's step 2 included.
- 2026-12-07: JSW-90, story QA: `repos.sh record qa` (per plan, the round posted once), `record finding`, and the
  user's `fixes`, `dismiss` and `record qa override` (user.sh calls them from step 4, JSW-91).
- 2026-12-08: JSW-113, the user's `repos.sh release-hold` added to the user's row (JSW-90's command, which had no row).
- 2026-12-08: JSW-92 round 1, the app on the story machine: `jsw story KEY` shows `repos.sh story`'s answer (no more
  `repos.sh plan` in the app); the story-read row names `story`.
- 2026-12-08: JSW-92 round 4: one app-confirmed entry for every user command the app triggers (`jsw.sh entry check`,
  `JSW_ENTRY`; the landing's is one case of it); the story page's commands are the user's clicks, `jsw story KEY depends` refused to sessions.
- 2026-12-08: JSW-92 round 5: `jsw story KEY depends` is the lead's again (`plan`, the user's decision "Lead can
  edit"); the story page's Release the hold.
- 2026-12-08: JSW-92 round 3: the app's landing is `repos.sh merge` through its landing entry, which the app confirms
  (`jsw.sh landing check`, the landing job's alone); no landing pauses; merge runs advance once merged.
- 2026-12-08: JSW-91, the user's commands: `user.sh` (merge, land, relink, confirm-fixes, dismiss, override,
  release-hold) replaces the user's `repos.sh` calls in that row; merging with no app and Done get rows of their own.
  Round 2: the `repos.sh` verbs under them refuse unless `user.sh` runs them (and inside an app run).
- 2026-12-09: JSW-116, waiting on a landing: `jsw wait --landing KEY|ID`, and `wait --mine` covers the session's
  landings (`jsw merge` prints the landing's id); `jsw events --follow --first` / `--until-type T` end a follow. The
  lead's interim route (a background loop polling `jsw events --after N --types landing.finished`) goes.
- 2026-12-01: JSW-73, stories in the app: `jsw story KEY` (`read`, `depends`, `start`), and landing a story with
  `jsw merge STORY` under its own scope and away box ("Land a story").
- 2026-12-09: JSW-93, the old commands deleted: `repos.sh plan` and `gate` go (the state is `repos.sh next`, a story
  `repos.sh story`, the due cuts `repos.sh advance`; `cut` decides by `next`), and so does the reviewer's verdict line
  (the verdict is the `jsw/review` status, `repos.sh record review`).
- 2026-12-12: JSW-127, the lead's backlog writes through `jsw`: `jsw backlog edit`, `merge`, `reject`, `reopen` close
  the gaps (items 93, 96; `manage.py backlog` is no longer their route), and `jsw backlog done ID --issue KEY` is a new
  row (item 436). An edit's `--ref` adds, `--no-refs` clears first, in `manage.py backlog edit` too (item 427).
- 2026-12-12: JSW-128, a run's record from the world: `jsw run relink RUN` is a new row (an assigner's issues read
  from Jira again, its request moved on; an executor's or a reviewer's PRs from GitHub). Run 665 (request 75) is
  relinked with it once it lands.
- 2026-12-16: JSW-144, an assigner run's end reads its issues: its `run.finished` carries its final outcome, so the
  relink row is for a run whose `error` says its issues or PRs couldn't be read, not for an empty outcome right after
  `jsw wait --until end` (runs 767, 774 and 781 were relinked only because they were read too early).
- 2026-12-22: JSW-154, pictures in a playground's chat: two new rows, sending them with a message and reading them back,
  both the API's until `jsw playground` takes and shows them (item 924).
- 2026-12-22: a playground's chats (backlog 930, 934): the rows for sending and reading say how to go on with an older chat
  and pick its model, by the API until `jsw playground` takes both (item 945).
- 2026-12-23: a playground's subagents: two new rows, linking a lead's (`jsw playground agent`) and reading them; `say` takes
  `--anyway`, beside a linked subagent at work.
- 2026-12-23: the model of a playground chat's subagents: the rows for sending and reading name `subagents`, by the API until
  `jsw playground` takes it with `profile` (item 945).
- 2026-12-23: autostart, a station's readiness and its renewing pairing (playground station-ready).
- 2026-12-25: a landed issue's instance stops by itself (item 181): a new row under Instances.
- 2026-12-25: subagents the usage limit stopped (item 1024): `unfinished_subagents` in the rows for a run and a playground's
  chat, and a new row, asking a session to resume them, by the API.
- 2026-12-25: the lead's open threads are the app's (item 992): a new row under Session, and the handover's row no longer
  puts them in the brief. The lead confirms the user's changes by their numbers (`lead thread read N…`, JSW-169).
- 2026-12-26: a run's limits (item 286): time is one notice, never a stop, and wakes every `jsw wait`; a new row for going on
  from a run that reached its context limit, and one for setting both limits.
- 2026-12-26: tags on backlog items (item 1020): three new rows under Backlog and planning.
- 2026-12-30: JSW-177, a run that stopped can always go on: `jsw run cancel RUN` replaces the cancel row's API-only route,
  and `jsw run resume RUN` is the way on after a cancel, a failure or a lost run too, with a note.
