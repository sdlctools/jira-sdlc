---
name: away
description: Away mode for this workspace's jira-sdlc sessions. "/away on [what you may do]" records the user's grant, repeats it back, asks the known decisions now, tests the push, checks the jsw sessions outlive the absence, and starts watching the runs; "/away off" ends the grant and writes the away report. Use when the user types /away, or says they're leaving, going to sleep, stepping away for hours, or back.
---

# Away mode

The user is away; runs keep going. This skill holds the rules for that, so they are the same every time. It gives
instructions only: the app's server checks rights (scopes, merge policy, per-issue grants), and a rule here never
widens them. Read `AGENTS.md` and `docs/agent-operations.md` first; drive everything through `jsw`.

The grant lives in **`backlog/AWAY.md`** (local, gitignored): `/away on` writes it, every step while away reads it,
`/away off` closes it. If the file says `on`, away mode is on, even in a new session after a crash.

## /away on [scope]

Do these in order, in one go; stop and say so if one fails.

1. **The grant, in the user's words.** Take the scope they wrote; if none, offer the usual one and get a yes:
   - merge PRs into `development` only (never `main`), at the reviewed head with green CI, through the landing queue
     (`jsw merge KEY`) where the project's policy allows it, else on GitHub;
   - answer **question cards** with the card's recommended option, and say so in the report;
   - approve issues it plans, plan the backlog items it names, use both stations;
   - **never**: permission cards (a verdict and a push, never the click), anything into `main`, secrets, new
     dependencies, moving issues to Done unless named, deleting anything a wipe's checks would refuse.
   Ask for a **budget** (dollars, or a share of the usage windows) and a **stop rule** ("stop at 90% of a 5-hour
   window", "stop after N landings"). Then **repeat the grant back** in one short block and wait for the yes.
2. **Ask now what can be asked now.** List the decisions the queued work will need (new dependencies, product
   choices, a merge order, Done or not on each issue) and get each answered or given a default. Answers go in the file.
3. **Test the push.** Load `PushNotification` (ToolSearch) and send one: "Away mode test: reply 'got it' when this
   reaches you." If it says it wasn't sent (terminal active, Remote Control off), tell the user how it reaches the
   phone (`docs/remote-control-mobile.md`) and get a yes that they'll be reachable, or that they won't.
4. **The jsw sessions outlive the absence.** `jsw.sh whoami` on the hub, and on each station it will use (`ssh pc2
   'bash -lc "… jsw.sh whoami"'`). A session ending before the user is back needs a new start code now, with hours to
   cover it (up to 168). Check the usage windows (`/jst-status`): note when each resets.
5. **What the server should enforce.** Grants that are the user's to set in the app (the project's merge policy on
   Setup → Merging, a per-issue `done` or `wipe` grant): list the ones the scope needs and ask the user to set them
   before leaving. A merge the policy refuses stays refused; don't work around it.
6. **Write `backlog/AWAY.md`:** `state: on`, when (UTC), until (if said), the scope as granted, the budget and stop
   rule, the answers from step 2, the push status, each session's expiry, and an empty log. Add one line to
   `backlog/HANDOFF.md`'s *How we work*: "Away grant from <time>: <scope>. See backlog/AWAY.md."
7. **Start watching.** For every live run: `jsw wait RUN… --until ask --timeout 30m` in the background. Each time it
   returns (an ask, an end, or the timeout as a heartbeat), act, log it, and **re-arm it in the same turn**. A wait
   left un-armed after an ask is how a card sat unseen for 3 hours (2026-11-28).

## While away

- **Every event** goes into `backlog/AWAY.md`'s log: time, run, what happened, what you did, cost.
- **Question card:** the recommended option through the map's route; the card and the log say it was the default.
  A card asking for something outside the grant (a new dependency, Done when not named, `main`): don't answer it;
  push the user, and do what doesn't depend on it.
- **Permission card:** read the full command, check what it touches (which database, files outside the worktree,
  GitHub, Jira). Push the verdict in one line with the link (`http://127.0.0.1:8790/issues/<KEY>/executor`). Never
  click it. If the user then allows that one card in chat, relay it with a note saying so; never on your own judgement.
- **Merging, within the grant:** only approved PRs, at the head the approval covers, CI green, the order the plan set.
  Comment on each PR you merge: "Merged by the hub session for <user> under the away grant of <time> (<scope>)." A
  landing PR the same way; then `./stack update` on each station with no run live.
- **Push** once per blocking event (under 200 characters, what they must act on first), never for routine progress.
- **The stop rule or the budget is hit:** stop starting new runs, let live ones finish, push, and log it.
- A usage-limit stop: resume the run after its window resets (`jsw run … --revise`), as the log says.

## /away off

1. Stop the background waits that are only for away mode (live runs keep their own).
2. Write the **away report**, in chat and at the end of `backlog/AWAY.md`: a timeline; every action taken (merges,
   answers, runs started, landings, wipes); the cost against the budget and the windows; every card answered with
   the default; what waits on the user now, first.
3. Set `state: off` with the time; in `backlog/HANDOFF.md` mark the grant **ended**. The grant doesn't carry over: the
   next absence starts with `/away on` again.
