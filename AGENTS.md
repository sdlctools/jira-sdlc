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

The web app runs the plugin's own scripts from the sibling member
(`jira-sdlc-plugin/plugins/jira-sdlc/skills/_shared/scripts/posix/`; `JSW_PLUGIN_ROOT`
overrides) and parses what they print. These are its interfaces, so a change to one is a
change to both members, made in the same issue:

| Script | How the web app uses it | Where it parses it |
| -- | -- | -- |
| `jira.sh --role <role> raw GET <path>` | the Jira sync: JSON on stdout, non-zero exit with a reason on stderr | `jira-sdlc-web/backend/server/core/jira_sync.py` |
| `jira.sh --role <role> issue view <KEY> --fields …`, `issue comment list <KEY>` | an issue's review screen (JSW-17): the issue's JSON (its ADF description converted to Markdown) and its comments' JSON, where the approval marker is read; exit 3 auth, 4 not found, 5 validation, 6 forbidden | `jira-sdlc-web/backend/server/core/issue_review.py` (`_read`, `approval_of`), `core/adf_markdown.py` |
| `jira.sh --role <role> issue edit <KEY> [--summary S] [--adf-file F]`, `issue comment add <KEY> --body-file F` | the review's writes, as `JSW_REVIEW_ROLE` (default `assigner`): only the changed fields; the approval comment, first line `Issue approved by <name> at <UTC>`, `<name>` the approver's as the app records it (a staff user's, or `lead-3 for admin` for the lead under its away box, JSW-55: spaces included, read back up to ` at <UTC>`) | `jira-sdlc-web/backend/server/core/issue_review.py` (`save_edits`, `approve`) |
| `statuscheck.sh --role <role>` | the Setup tab's checklist: its markdown table (`check \| status \| detail`, status `OK`/`FAIL`/`WARN`/`INFO`) and the remedies under it. Its `credentials` row (JSW-37) is where the project's credentials come from, never a value: `project .jst/ (…)`, or `profile <name> (<file>) · via <how> · owners match (<owners>)`; a FAIL (a partial set, a missing or open profile, an owner mismatch, no credentials) names the profile as `profile '<name>'` or by its file | `jira-sdlc-web/backend/server/core/statuscheck.py` (`credential_source`) |
| a credential profile, `<config>/jira-sdlc/profiles/<name>.env` (`$XDG_CONFIG_HOME`, else `~/.config`) | the app's write path for shared credentials (JSW-37): the Profiles page and the Setup tab write it `0600` in a `0700` folder, `NAME = value` lines, the seven keys of the credential group and `PROFILE_GITHUB_OWNERS`; a project names it with `JST_CREDENTIALS` in its team file. The plugin's `_jst_config.sh` is its only reader: one source per group, never per key, used only when its owners cover the project's remotes | `jira-sdlc-web/backend/server/core/credential_profiles.py` |
| `gh.sh` | GitHub calls, per-request `GH_TOKEN` (JST-331): never a `gh auth login` | through statuscheck, and the landing queue's own calls below |
| `gh.sh pr merge <N> -R <slug> --merge [--match-head-commit <sha>]` | the landing queue (JSW-21): merges a PR with a merge commit; non-zero exit = the landing stops, stderr's first line its reason. Pinned (JSW-33) to the head the approval's run ended on (`Run.heads`), so a push after it is refused by GitHub. Run with `JSW_LANDING=<landing id>` for that subprocess only (JSW-44): without it `gh.sh` refuses `pr merge` (exit 5, `jst-gh: gh pr merge refused: merges go through the app (jsw merge)…`, before gh runs), so only the landing queue merges; mistakes, not a hostile caller, are the threat model. A merge by policy's landing then posts `gh.sh pr comment <N> -R <slug> --body …`, who asked and what was checked (a failure is a step, never a failed landing) | `jira-sdlc-web/backend/server/core/landing.py` (`merge`, `land`), `core/merge_policy.py` |
| `gh.sh api "repos/<slug>/actions/runs?head_sha=<sha>&per_page=100"`, then `gh.sh api "repos/<slug>/actions/runs/<id>/jobs?per_page=100"` | the row's check before a merge (JSW-28): the PR head's CI, from GitHub Actions. Per workflow its latest run, then each job a row (`name`, `state`, `link`, its run's name as `workflow`), bucketed as `gh pr checks` does (`pass`/`fail`/`pending`/`skipping`/`cancel`: pending until completed, then by conclusion); a run without jobs (a workflow that failed to start) is a row of its own. No runs = no checks; any non-zero exit (a 403 included) or a non-JSON answer is an error, never "0 checks". Needs the PAT's Actions: read. Not `gh.sh pr checks`: it reads check runs, which need a Checks permission a fine-grained PAT can't have | `core/landing.py` (`_checks`, `_ci_rows`) |
| `gh.sh pr view <N> -R <slug> --json files,additions,deletions,changedFiles,mergeable,mergeStateStatus,headRefOid` | the same check: sensitive paths (`.jst/`, `stack`, `stack.d/`, `.github/workflows/`) among `files`, the size as GitHub shows it; fewer `files` than `changedFiles` is said; `headRefOid` is the commit whose CI is read | `core/landing.py` (`_view`) |
| `gh.sh api repos/<slug>/branches/<base> --jq .commit.sha` | a landed PR's base tip: other worktrees whose branch lacks it are behind | `core/landing.py` (`base_tips`) |
| `repos.sh gate --branch <b>`, in an issue's worktree | the landing queue's decision each round: `phase=` (`review` → merge the OPEN rows; `land` / `review-landing` → run the reviewer, then merge the landing PR; `merged` → done; `conflict` → the issue is paused, stop having merged nothing more; `none` / `stop` → stop with `reason=`) and the PR rows (`repo slug pr state base url`, TSV). The merge check reads it too when a row opens; its last `phase=` is kept on the instance, and `merged` (by the app or by hand on GitHub) means no Merge and no "approved, not merged yet" (JSW-25). `conflict` (JSW-32: the branch conflicts with its base where a merge is still ahead; `reason=` names the repo and files, `conflicts with origin/development in <repo>: <files>`) replaces `review`/`land`/`review-landing` and is the pause: while it is the last phase, Merge, a landing round and every reviewer run are refused. With `conflict`, a `sensitive=` line after `members=` (JSW-33: `<repo>:<path>` the files a human resolves, grant or not, kept as `gate_sensitive`); a `stop` that couldn't read the state says `unknown=prs` or `unknown=conflicts`, and never replaces a remembered `conflict`. A landing round that reads `conflict` leaves the landing `paused` | `core/landing.py` (`parse_gate`, `land`, `merge_check`, `remember_gate`, `paused`), `core/setup_runs.py` (`queue_run`), `core/resolutions.py` (`gate_moved`) |
| `repos.sh conflicts --branch <b> [--against <branch>…]`, in an issue's worktree | merge conflicts (JSW-32): after each landing (the project's other live worktrees), in the instance sync, and on the card's Refresh, each live issue branch against its base and the other live issue branches. TSV `repo against result files sensitive recipe` after its header (JSW-33; the four-column form before it is still read); `against` is `origin/<base>` (a base row) or the other branch; `result` `clean` / `behind` / `conflict` / `gitlink` / `error` (`files` space-separated, `-` when none; an `error`'s `files` is its reason); `sensitive` the conflicted files a human resolves, `recipe` `<recipe>:<path>` (`gitlink`, `migration-number`) the ones a recipe does. Exit 0, or 4 with `error` rows (kept, never read as clean); anything else is a failed read. Only git runs (an `ls-remote` and a fetch per repo, so it needs the SSH agent's variables), no GitHub API. The rows are kept on the instance; a base `conflict` (or an instance already paused) makes the app read the gate, whose `conflict` is the pause, never the rows | `core/conflicts.py` (`parse_conflicts`, `read_conflicts`, `check_project`, `refresh`) |
| `repos.sh resolutions --branch <b>`, in an issue's worktree | not run by the app: the reviewer's resolution review keys on it (JSW-33). TSV `repo commit by files`: the merges on `origin/<b>` its base lacks whose parents, merged again, conflict; `by` `agent` (a `Conflict-Resolved:` trailer) or `hand`; exit 4 with `error` rows | the plugin's `skills/_shared/resolution-review.md` |
| `repos.sh since --branch <b> --repo <r> --commit <sha>`, in an issue's worktree | not run by the app: the reviewer's step 3a (JSW-33). Does an approval of `<sha>` still cover `origin/<b>`? `verdict=approved` (nothing since, or only clean base merges), `resolution-review` (the rest conflict-resolving merges), `full` (any other commit or merge, or a head without `<sha>`: a rebase, a force push), `error` (exit 4); then TSV `commit kind` | the plugin's `jira-task-reviewer/SKILL.md` 3a |
| `repos.sh sync --branch <b>`, then `repos.sh push --branch <b>`, in an issue's worktree | the three-way merge screen (JSW-34), the user's own way out of a pause: `sync` merges each member's `origin/<base>` (the clean ones committed), and its `conflict=<repo>` / `files=` (exit 1) is the member the screen shows next, left mid-merge; `synced=` lists the merged ones; any other non-zero exit is an error (`error=`). The root's merge is the app's own `git merge --no-ff --no-commit origin/<base>`. After the user's commits (no `Conflict-Resolved:` trailer: `resolutions` reads `by=hand`), `push` pushes members first, the root last; non-zero exit = the save stops, `error=` its reason. Then the app reads the gate: only its lift (`conflict` → a phase that reviews) starts the resolution review | `jira-sdlc-web/backend/server/core/merge_screen.py` (`_sync`, `_merge_root`, `save`), `core/resolutions.py` (`gate_moved`, `_lifted`) |
| `/jira-sdlc:jira-task-executor` with the note's first line `mode=resolve-conflicts` (headless) | the merge-conflict card's "Let the agent resolve it", or a grant (JSW-33): the executor's resolve mode, in the issue's worktree (a `sensitive=yes` line when a human chose it for sensitive files). Its last line is its marker, exactly `CONFLICT RESOLVED <repo>@<sha> [<repo>@<sha>…]` (7–40 lowercase hex) or `CONFLICT NOT RESOLVED: <reason>` (a near-miss is no marker; the run's `outcome` `resolved` / `not_resolved`); then the app reads the gate again | `core/resolutions.py` (`start`, `MODE_LINE`, `MARKER_RE`, `resolver_marker`, `run_ended`), `core/setup_runs.py` (`_run_claimed`) |
| `/jira-sdlc:jira-task-reviewer` with the note's first line `mode=resolution-review` (headless) | the resolution review (JSW-33), queued once a resolution (the agent's, or one pushed by hand) lifts the gate's `conflict`: the one review the pause lets start. Its verdict line (`APPROVED — ` / `CHANGES REQUESTED — `, as any review) decides: approved resumes the flow (a paused landing is carried on by a new one), anything else keeps the issue paused with the verdict as its reason. A reviewer run's end also keeps each repo's `origin/<branch>` tip (`Run.heads`): an approval covers only those | `core/resolutions.py` (`queue_review`, `REVIEW_LINE`, `run_ended`, `resume`), `core/setup_runs.py` (`review_verdict`, `reviewed_heads`), `core/landing.py` (`refusal`, `moved_since`, `heads_refusal`) |
| the executor's run report: a line of its own, exactly `QA plan: <path from the worktree root>` (the plan it wrote and committed, `docs/qa/<KEY>.md` in the repo whose UI it checks, e.g. `jira-sdlc-web/docs/qa/JSW-123.md`) or `QA: none, because <reason>` | QA (JSW-51): an executor run (new or a revision, never resolve mode) that ends `done` with a plan queues a `qa` run in its worktree when the project's QA setting isn't off (the `qa` grant: `reported` / `required`) and this station runs QA (Settings → QA); else what it said is kept on the run (`Run.qa`: `none`, `no_plan`, `off`, `no_browser` with a `run.qa_skipped` event, `refused`) and the issue shows it. Its last such line counts; a list marker, bold or code around it is read through | `jira-sdlc-web/backend/server/core/qa.py` (`plan_line`, `plan_refusal`, `executor_ended`) |
| `/jira-sdlc:jira-task-qa` (headless, `claude -p --chrome`, `mcp__claude-in-chrome__*` allowed, `Edit` disallowed) with a note of `key=value` lines | the `qa` run (JSW-51): `plan=<path from the worktree root>`, `evidence=<absolute dir>` (its run's `data/runs/setup-<id>/qa/`; a resume or follow-up keeps its first run's), and on a rerun `previous=<the previous QA run's evidence dir>` and `since=<the sha it checked>`. Its last line is its marker, exactly `QA PASSED <n>/<n>` (every step), `QA FAILED <f>/<n>: <first failure>`, `QA INCOMPLETE <d>/<n>: <reason>` or `QA NOT NEEDED: <reason>` (a near-miss is no marker; `outcome` `qa_passed` / `qa_failed` / `qa_incomplete` / `qa_not_needed`); its report is its final message and `<evidence>/report.md` (the app writes the final message there when the skill didn't). Its end keeps each repo's `origin/<branch>` tip (`Run.heads`). One QA run at a time per station (Dagster's `jsw/browser` tag, limit 1) and per worktree with the executor and the reviewer. The evidence folder is served (images and text only, path-checked) on the run panel | `core/qa.py` (`note_for`, `marker_of`, `ended`, `evidence_files`, `evidence_file`), `core/setup_runs.py` (`command`, `prompt`), `pipeline/setup.py` (`BROWSER_TAG`) |
| the reviewer's note: a line `qa-report=<absolute path to report.md>` | added when a QA run's report covers the worktree's current heads (its `Run.heads`); without it the reviewer reviews as before. Under "QA required" a reviewer run (but a landing's or a resolution's review, or a resume) is refused until the latest QA result for the current heads is `qa_passed` / `qa_not_needed`, or the executor said `QA: none` for them; an agent's merge (`jsw merge`) checks the same against the heads the approval covers. The human's Merge isn't held | `core/qa.py` (`report_line`, `review_refusal`, `merge_refusal`, `clearance`), `core/setup_runs.py` (`queue_run`), `core/merge_policy.py` |
| `jst-survey`, `jst-stack` (headless, `claude -p`) | the Setup tab's runs: the skill's last line is its marker (`STACK DOC WRITTEN <PR url>`, `STACK DOC NOT WRITTEN: <reason>`, `STACK WRITTEN <PR url>`, `STACK WRITTEN, TRIAL NOT RUN: <reason> <PR url>`, `STACK SKIPPED <PR url>`, `STACK NOT WRITTEN: <reason>`), which gives the run's outcome and its PR | `jira-sdlc-web/backend/server/core/setup_runs.py` (`MARKER_RE`, `OUTCOME_OF`) |
| `instance.sh lookup --checkout <worktree>` / `owner <N>` / `list` (`--conf <resources.conf>`) | the Instances tab (slice 5a): an issue worktree's N is its claim (`instance=<N>` and `home=`, or `instance=none`: "no instance yet"; exit 2 `claims=<N>,<M>` when it holds two), its owner and home (`key=value` lines), stale claims (`<N> <live\|stale> <owner>` lines). Never `number <KEY>`, the key's hash, which two keys can share (JSW-31) | `jira-sdlc-web/backend/server/core/instances.py` (`read_instance`) |
| `instance.sh assign <KEY> --checkout <worktree>` / `owner <N>` / `release <N>` (`--conf …`) | the tab's start assigns first: the worktree's claim, else a free N (the key's hash when free, else the next) claimed under a lock; `instance=` and `home=` on success, exit 2 refuses (`full=`, `claims=`; its stderr the op's reason). A stop, teardown or wipe first reads `owner <N>` and refuses unless it is the row's worktree; a teardown or wipe releases N when the worktree still owns it (JSW-31) | `jira-sdlc-web/backend/server/core/instance_ops.py` (`execute`, `claim_refusal`, `wipe`) |
| a project's `./stack status --instance N` (stack contract v1) | the Instances tab's state: its exit code (0 = every service answers, 2 = refused), its output shown as is | `jira-sdlc-web/backend/server/core/instances.py` |
| a project's `./stack start\|stop\|teardown --instance N` (stack contract v1) | the tab's ops (slice 5b): exit 0 done; 2 refused (a bad `--instance` or environment); 3 a teardown refused while a service runs; the last `::step-failed::<step> (exit N)` line names the step a failed op stopped at; a start's last `{"urls": {…}}` line its URLs | `jira-sdlc-web/backend/server/core/instance_ops.py` (`STEP_FAILED_RE`, `parse_urls`) |
| `repos.sh remove-check`, in an issue's worktree | the Instances tab's Wipe (JSW-14): its gate, `safe=yes` (exit 0) or the rows that aren't `ok` (`repo result detail`, TSV) shown as the refusal | `jira-sdlc-web/backend/server/core/instance_ops.py` (`wipe`) |
| `stack-resources.sh check <resources.conf>` (others in `JST_STACK_CONFS`) | the Resources page (slice 5c): statuscheck's table (`check \| status \| detail`), a FAIL row is a clash; exit 2 on a bad conf | `jira-sdlc-web/backend/server/core/resources.py` |
| `skills/_shared/templates/` | onboarding copies `jira-sdlc-tools.local.env.example` into a new project's `.jst/` | `jira-sdlc-web/backend/server/core/jst_config.py` |
| `jsw.sh` (JSW-43), the other way round: a session's command over the app's API, for each call below | its handshake: `GET status/version/`, `{api, events}`; every call stops (exit 7) unless both are the ones it speaks (`JSW_API`, `JSW_EVENTS` in `jsw.sh`). A refusal (400, 403, 409) is `{"error": reason}`, exit 5; 401 exit 3; 404 exit 4 | where the app serves it: `core/version.py` (`API_VERSION`), `core/events.py` (`EVENTS_VERSION`) |
| `jsw.sh login --code C`, `whoami`, the conversation's id on every call (JSW-55) | `POST agent/exchange/` `{code}` → `{token, session}` (the token kept `0600` in `<config>/jira-sdlc/jsw/<URL>.<conversation id>.json`, a file per app URL and conversation, never printed; `<URL>.no-conversation.json` outside one; the per-URL file of before is never read), then `Authorization: Bearer` on every call. **Every call, the exchange included, carries `X-Jsw-Conversation: <CLAUDE_CODE_SESSION_ID>`** (none outside Claude Code): the app binds the session to it at the exchange (`session.conversation_id`) and answers a bound session's token from another conversation, or from none, with a 401 whose reason names the bound one (`lead-3 is bound to conversation <id>: this call comes from …`; `jsw` exit 3). A lead's code is refused (403) without the header, unused. `claude --resume` / `--continue` keep the id (checked on 2.1.332), `--fork-session` doesn't. `GET agent/me/`: `{kind, name, session}`; a lead's `session.away` is its away grant as it stands now, `{on, until, ended, boxes: {merge, done, wipe, approve, answer, permission}, in_force, set_by, set_at}`, read there by the lead before each action a box gates, never from memory | `core/agent_views.py`, `core/agents.py` (`exchange`, `session_for_token`, `conversation_of`, `away`), `core/actors.py`, `core/front_door.py` |
| the lead conversation (JSW-55): the app's Lead view (Settings → Lead) and the plugin's `/jira-sdlc:lead <code>` | the view makes one at `POST agent/lead/` (staff) → `{session, code, command}`, `command` the start line (JSW-56, below), shown once; `GET agent/lead/` is the view (`lead`, `waiting`, `past`, `boxes`, `instructions`, `predecessor`), `PUT agent/lead/away/` `{on?, boxes?, until?}` the user's away grant (staff only: an agent, the lead included, is refused). The skill runs `jsw.sh login --code` (exit 0: bound, and the previous lead ended in the same transaction, its token from then on a 401 naming the handover; 5: the code used, expired, or exchanged outside a conversation), then reads `whoami` (`session.role` `lead`, `state`, `conversation_id`, `away`), `status` (`rows[].group`, `waiting_on`, `latest_run`) and `backlog idea question list`; without a code it goes on only when `whoami` says this conversation is the live lead. A lead has every scope, no lane, no expiry (`expires_at` null); its `plan` writes need no seat taken and the staff session is never refused. What a box gates is refused with a reason naming the box (403), and each use is an `agent.away_used` event | `core/agents.py` (`create_lead`, `exchange`, `set_away`, `lead_payload`, `AWAY_BOXES`), `core/actors.py` (`_check`, `actor_allows`), `core/agent_views.py` (`LeadView`, `LeadAwayView`); the plugin's `skills/lead/SKILL.md` |
| the lead's start line (JSW-56) | `command`, built by `core.lead_start.start_line`: `claude --plugin-dir '<JSW_PLUGIN_ROOT>' --append-system-prompt '<the standing instructions>' '/jira-sdlc:lead <code>` + newline + `<the predecessor's recap>'`, each argument in single quotes, each `'` as `'\''`, newlines kept; no instructions → no `--append-system-prompt`; no predecessor (the live lead when the code is made, else the latest that started) → no recap. The recap is `core.recap.for_line`'s Markdown, under 64,000 bytes (the transcript's turns cut first, then the facts, never the handover, the cut said in its last line). The skills' names are the contract: `/jira-sdlc:lead` reads `$ARGUMENTS`' first word as the code and the rest as the recap, `/jira-sdlc:handover` is what a handover run starts | `core/lead_start.py` (`start_line`, `line_for`, `starting_with`, `LEAD_SKILL`, `HANDOVER_SKILL`), `core/recap.py` (`for_line`); the plugin's `skills/lead/SKILL.md` |
| `jsw.sh lead instructions [--text]`, and `whoami`'s `session.lead` (JSW-56) | `GET agent/lead/instructions/` (anyone): `{version, text, by, at, versions}`; `PUT` `{text}` staff only (a new version; 409 for the current text; an agent, the lead included, 403). `whoami`'s lead session carries `lead: {instructions: {started, current, moved}, handover: {version, how, at} \| null, recap_of: {id, label} \| null, recap_cut}`: the lead reads the text again when `moved`, and re-reads its predecessor's recap after login and after a compaction | `core/lead_start.py` (`save_instructions`, `instructions_state`), `core/agents.py` (`payload`, `_lead_start`), `core/agent_views.py` (`LeadInstructionsView`) |
| `jsw.sh lead handover (--body-file F \| --text T)` (JSW-56), from `/jira-sdlc:handover` | `PUT agent/lead/handover/` `{text}` with the live lead's token only (any other session, the user's included, 403; a token handed over 401): a new `LeadHandover` version on its row, `how` `lead`, an `agent.handover_written` event (the text isn't in it) | `core/lead_start.py` (`write_handover`), `core/agent_views.py` (`LeadHandoverView`); the plugin's `skills/handover/SKILL.md` |
| the late handover run (JSW-56): `POST agent/lead/<id>/handover-run/` (staff; `GET` the estimate) | a `Run` of kind `handover` (`lead` the lead), queued only when the lead has no brief, none is under way and its transcript is on this station (`409` otherwise, the reason said): `claude -p --resume <its conversation id> --fork-session --session-id <a new uuid> … --allowedTools Read Grep Glob --disallowedTools Bash Edit Write NotebookEdit`, stdin `/jira-sdlc:handover mode=late`, in the folder the conversation ran in (its transcript's `cwd`), its model the conversation's. Its final message is stored as the lead's brief (`how` `late`, `by` `run <id>, asked by <user>`); the old conversation stays as it was. The estimate: the transcript's context × its model's 1-hour cache-write price, plus a brief's output | `core/lead_start.py` (`handover_estimate`, `queue_handover_run`, `handover_run_ended`), `core/setup_runs.py` (`_queue_handover`, `command`, `prompt`) |
| `jsw.sh recap [--since T] [--until T] [--session L\|ID] [--conversation ID] [--issue K] [--project S] [--markdown]` (JSW-56) | `GET recap/` with the same query (`as=markdown` → `{markdown}`; read scope, anyone the front door lets in): `window` (`since`, `until`, `session`, `conversation`, `default`: the last 24 hours with no filter), `handover` (a lead's: `{state: present, text, version, how, by, at, run}` or `{state: missing, reason}`), `events` (`id, at, type, by, mine, key, project, subject, summary`, newest 300; `by` counts), `runs` (`id, kind, status, outcome, key, by, report` clipped, `prs, waiting, live`), `live`, `waiting`, `git` (each project's and member's base branch: `git log --first-parent`, read-only), `prs` (`listed` by the window's runs, `merged` by its landings), `jira` (status moves), `transcript` (`turns`, `compaction`, the conversation's last 12), `gaps` (what couldn't be read: never shown as none), `after_handover` (counts; each fact's `after_handover`). Times ISO 8601; 404 an unknown session, conversation or project, 400 a bad time | `core/recap.py` (`recap`, `markdown`, `window`), `core/agent_views.py` (`RecapView`) |
| `jsw.sh status`, `issue`, `run show`, `runs cost` | `GET active/`; `GET issues/<KEY>/work/` (`project.slug`, `shown`: the instance a run goes to, `runs.<kind>[0]` with `revisable` and `followup`); `GET runs/<id>/` (`status`, `asks`, `own_cost_usd`, `session_cost_usd`, …); `GET prices/` (`window_k_usd`); `GET profiles/` (a profile's name → its id) | `core/issue_work.py`, `core/stream_views.py` (`RunDetail`), `core/setup_runs.py` (`payload`, `detail`), `core/run_costs.py` |
| `jsw.sh run executor\|reviewer`, `ask answer`, `approve` | `POST projects/<slug>/instances/<id>/runs/` `{kind, note, profile}`; `POST projects/<slug>/runs/<id>/revise/` `{note}`; `POST projects/<slug>/runs/<run>/asks/<ask>/answer/`, the ask's run and project read from its `ask.created` event: a question card `{answers: [{id, pick}]}`, with `relayed: true` (`--relayed`, JSW-55) when it is the user's own answer given in chat (recorded `human:<user> (relayed by <label>)`, the `ask.answered` event's `relayed` true; the `answer` scope, no away box); a permission card `{allow, note?}` (`--allow` / `--deny`), which the app refuses any agent but the lead under away mode's box, and never with a `scope` (a rule for the run or the project stays the user's). `approve KEY`: `POST projects/<slug>/issues/<KEY>/review/approve/`, the slug from `GET issues/<KEY>/work/` | `core/views.py` (`instance_runs`, `issue_approve`), `core/setup_views.py` (`run_revise`, `run_answer`, `_answer_scope`), `core/asks.py` |
| `jsw.sh wait`, `events` | `GET events/?after=&types=&wait=N` (the long-poll, 0–60 s; `count`, `next` and `results` as every page): `wait` reads `run.*` / `setup_run.*` by their `Run` subject and `ask.*` by `payload.run`. A live run's `run.activity` (JSW-47, one per heartbeat) is left out unless `include=activity`, so `wait` wakes on a run's changes of state only; a usage-limit stop is `status` `failed` with `outcome` `limit_stopped` (and `run.limit_stopped`), and a scheduled resume stays `queued` until its `not_before` | `core/views.py` (`EventViewSet`), `core/events.py`, `jira-sdlc-web/docs/events.md` |
| `jsw.sh backlog` | `projects/<slug>/backlog/items/` (list, add, show, triage) and `…/requests/` (list, make, show, edit as a PATCH, discard, plan `{profile}`) | `core/backlog_views.py` |
| `jsw.sh merge <KEY>` | `POST issues/<KEY>/merge/` (JSW-44); a 404 that isn't the app's JSON refusal is "not in this app yet", exit 5. The app answers 201 with the queued landing, 409 naming the condition that failed (the merge setting, the approval, the gate, the base, the head, CI), 403 without the `merge` scope or off the lane, a JSON 404 without a live worktree | `core/views.py` (`IssueMergeView`), `core/merge_policy.py` |
| a hub reading a station (JSW-45), app to app: the hub's `core/stations.py` calls another machine's app at its entry point (`http://<LAN address>:<API port>`, the station's opt-in `JSW_LAN_BIND`) | `POST api/v1/agent/exchange/` `{code}` → `{token, session}` (open off loopback, throttled; the hub keeps the token only if `session.role` is `station`; it sends no `X-Jsw-Conversation`, so a station session is bound to no conversation, JSW-55), then with `Authorization: Bearer`: `GET status/version/` (`{api, events}`, refused on a mismatch with this hub's, the reason on the row), `status/health/`, `api/v1/agent/me/` (`session.expires_at`), `api/v1/active/` (`live_runs`). The **station** role (`core/agents.py` `STATION_SCOPES`): `read` and `sync` only, no lane, never the lead, the agents' expiry limits. Off loopback a request without a live token or a staff session is a 401 `{"error": reason}` on every URL (`core/front_door.py`, `REMOTE_ADDR` only). The token: `0600` in a `0700` `<config>/jira-sdlc/stations/<name>.json`, never in an answer, an event or a log | `jira-sdlc-web/backend/server/core/stations.py` (`_exchange`, `check`), `core/front_door.py`, `core/agents.py`, `jira-sdlc-web/docs/stations.md` |
| a hub's copies of a station's work (JSW-46, N1), app to app, with the station token above | in a loop (`station_sync`, one Dagster run per station at a time): `GET api/v1/events/?after=<cursor>&limit=100&wait=<s>` (the outbox's page: `results` in id order, `next` when there are more, which is read on with no wait; heartbeats and `run.activity` left out by default), then for each run a page names (`run.*` / `setup_run.*` by their `Run` subject, `ask.*` by `payload.run`, as `jsw wait` reads them) `GET api/v1/runs/<id>/` (`kind`, `status`, `outcome`, `issue_key(s)`, `profile.name`, `model`, `session_cost_usd`, `own_cost_usd`, `report`, `prs`, `asks` with `questions`, the times, `activity`, `limit`, and from JSW-58 `summary`, an ended run's numbers, null from a station before it); a page is stored only when every run it names was read. The handshake (`status/version/`) at each run's start. A 401, 403 or version mismatch stops the pull with its reason; no answer is the station offline, stale after `JSW_STATION_STALE_S`. Renaming one of these fields, or the outbox's paging, is a change to every hub | `jira-sdlc-web/backend/server/core/station_sync.py` (`read_page`, `read_runs`, `run_of`, `copy_fields`), `core/station_copies.py`, `jira-sdlc-web/docs/stations.md` |

Two more things the web app relies on: Claude Code's transcript folders
(`~/.claude/projects/<encoded path>`) and the Muse store, both read by its conversation sync.

**statuscheck is safe to run from the app only from JST-331 on** (plugin `f8f30ed`): before
it, every run logged the machine's `gh` out and in with the project's PAT. The installed
plugin in `~/.claude/plugins/cache/` lags the member; the app never runs that copy.

## Working in the workspace

- **Drive the app through `jsw`, never around it.** `jsw.sh --help`
  (`jira-sdlc-plugin/plugins/jira-sdlc/skills/_shared/scripts/posix/`) is the list of what a session can do:
  `status`, `issue`, `run`, `run show`, `wait RUN --until ask|end`, `ask answer`, `approve`, `backlog`, `events`, `merge`, `recap`, `lead instructions|handover`.
  Start a session that will act on the app with `jsw.sh whoami`; if it answers nobody or a 401 (a manager's token
  expired: 12 h unless the start code asked for more; a conversation that isn't the bound one; a lead handed over),
  ask the user for a start code before anything else, never fall back silently. **The lead is one conversation**
  (JSW-55): the user makes it in Settings → Lead and starts it with the line shown there (JSW-56: the standing
  instructions and the previous lead's recap on it); it has no expiry, plans with the user with no seat to take, and
  reads what it may do in the user's place from `whoami`'s away grant each time, never from its memory or a handoff.
  Its handover is a brief written into the app (`/jira-sdlc:handover`), never a local file. Any other session's token is its own conversation's
  (`jsw` keeps one per conversation), from Settings → Agents.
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
- **The skills support members on single-step planned work** (JST-322): the assigner cuts
  the issue branch in each member an issue touches, and the reviewer lands them. Multistep
  and hotfix runs with members aren't supported yet.
- **One PR per change, based on `development`: never stack PRs.** When one change builds on
  another, open the second PR after the first merges, from a branch cut from the new
  `development`. A PR based on another PR's branch lands there if it is merged before GitHub
  retargets it, which it does only after the first merge deletes that branch: jira-sdlc-web#5
  was merged 23 s after #4 and landed on `feature/onboarding-runs`, and needed #6 to reach
  `development`. (The skills' multistep sub-task PRs into a parent branch are another matter:
  that base is the plan, and the reviewer lands the parent.)
- **Work done through the skills is landed by the reviewer, not by `./stack land`.** After
  the member PRs merge, rerun the reviewer from the issue's worktree: it commits the member
  pointers on the issue branch and opens the workspace's landing PR (JSW-15:
  sdlctools/jira-sdlc#3). Merge that, then `./stack update` in the main checkout. `update`
  pulls the workspace and each member **on the branch it is on**, so switch a member left on
  an issue branch back to `development` first.
- **Member changes made by hand, outside the skills: `./stack update`, then
  `./stack land --push`** (main checkout). `land` commits the members' new pointers
  (`land <members>: …`) and pushes only when every commit ahead is a land commit.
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

## Running and checking

|  | Command | Notes |
| -- | -- | -- |
| Web app | `./stack start` from the workspace root (`status`, `stop`, `logs <svc>`; `./stack help` lists every verb) | API :8590, Dagster :8690, frontend :8790, Postgres :53190 (`stack.d/resources.conf`); data under `jira-sdlc-web/data/` (gitignored: transcript copies, backups) |
| Web tests | `cd jira-sdlc-web/backend/server && ../../venv/bin/pytest -q`; `cd jira-sdlc-web/frontend && yarn test:run && yarn lint && yarn build` | `jira-sdlc-web/README.md` has the rest |
| Plugin checks | `claude plugin validate .`, `bash scripts/check-skill-size.sh`, `check-repos.sh`, `check-doc-links.sh`, … from `jira-sdlc-plugin/` | `jira-sdlc-plugin/AGENTS.md` → *Validating a change* says which to run for what |
| Members' updates | skills' work: rerun the reviewer from the issue's worktree, merge its landing PR, then `./stack update`; by hand: `./stack update`, then `./stack land --push` | `update` runs in the main checkout only: pull, install, migrate, restart what changed. The reviewer (or `land`, for hand-made member changes) records the members' new pointers |
| Driving the app from a session | the lead: Settings → Lead, "New lead conversation", and run the line it shows once (the app's plugin, the standing instructions and the previous lead's recap on it; the skill logs in and shows the state); before the next one, `/jira-sdlc:handover` in the outgoing lead; another session: `bash jira-sdlc-plugin/plugins/jira-sdlc/skills/_shared/scripts/posix/jsw.sh login --code <start code>` (Settings → Agents). Then `jsw.sh status`, `issue`, `run`, `wait`, `ask answer`, `approve`, `backlog`, `events`, `merge`, `recap`, `lead` (`JSW_URL`, default the main app's :8590) | JSON on stdout, a reason on stderr, its exit codes in `jira-api-reference.md` §14; replaces `~/.local/share/jsw-tools/` (`watch-events.sh`, `runstats.py`, `runcost.py`) |
| Backlog (findings, follow-ups) | `cd jira-sdlc-web/backend/server && "$PWD/../../venv/bin/python" manage.py backlog add --project jira-sdlc-web --title … --by "<session>"` (`list`, `show`, `triage`, `merge`, `reject`, `request make`, …) in the main checkout | JSON on stdout, a refusal on stderr and exit 1; its shape is in `jira-sdlc-web/AGENTS.md` (*The backlog from a session*). Findings go there, not into markdown; planning a request is the Backlog tab's Plan it |
| Healthcheck | `bash jira-sdlc-plugin/plugins/jira-sdlc/skills/_shared/scripts/posix/statuscheck.sh --role assigner` from the workspace root | read-only since JST-331; shows the `submodules` strategy and both members |

## Where to look

| Question | Read |
| -- | -- |
| What the plugin does, its concepts, the three skills end to end | `jira-sdlc-plugin/plugins/jira-sdlc/README.md`, `jira-sdlc-plugin/docs/task-lifecycle/` |
| The branching and release process, CI | `jira-sdlc-plugin/docs/process/SDLC.md`, `docs/process/CI.md` |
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

- **The plugin's docs site moved with the repo** (`kantorv` → `sdlctools`): GitHub doesn't
  redirect Pages, so `kantorv.github.io/jira-sdlc-tools/docs/…` 404s, and 42 files (13 in the
  shipped plugin) still name it. Needs a decision (a redirect site, or a custom domain) and an
  issue.
- **The web app reads only a workspace's own git history**, not its members' (this workspace
  shows 2 commits). Its `JSW` project row points at this workspace; its `JST` row still points
  at the old plugin checkout.
- **JST-330** (the assigner's retroactive mode) is filed, not built: the web app's "Promote
  to issue" waits for it.
- Sessions started here keep their own Claude Code memory (keyed by this path), separate from
  the plugin checkout's.
