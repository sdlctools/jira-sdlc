# Connect a Claude Code session to the mobile app

2026-11-26 · copy of the doc at https://claude.ai/artifact/P2yEf2NbhhJELitBHsSDJt

Three settings link a running Claude Code terminal session to the Claude mobile app: `/remote-control` in the
terminal, two push toggles in `/config`, and a sign-in on the phone. Once linked, you can follow and answer the session
from the phone, and get a push when Claude is blocked by a permission check or waits on a decision (for example, a
jira-sdlc reviewer's question card in the web app). Pushes reach the phone only while Remote Control is connected, and
are skipped while you're at the terminal.

## Before you start

| Need | Detail |
| --- | --- |
| Login | Claude Code signed in with a claude.ai account (`/login`). API keys, Bedrock, Vertex and Foundry are not supported. |
| Plan | Pro, Max, Ultra, Team or Enterprise. On Team or Enterprise, an Owner enables Remote Control in the admin settings. |
| Phone | The Claude app for iOS or Android. `/mobile` in the terminal shows a QR code for the right store. |
| Account | The same claude.ai account, and organization, on the phone as in Claude Code. |

## Step 1: connect the terminal session

1. In the running Claude Code session, type `/remote-control` (short form `/rc`). To give it a name:
   `/remote-control jira-sdlc`.
2. The first time, accept the **Enable Remote Control** dialog. Esc or "Never mind" means it asks again next time.
3. Check the terminal shows `/rc active`. The session keeps running locally.
4. Type `/remote-control` again to see the status panel with the session URL and a QR code, or to disconnect.

To start a new session already connected, use `claude --remote-control` (or `claude --rc`).

## Step 2: turn on push notifications

Type `/config` in the terminal, then type `push` in its search box: that filters the list down to the two toggles.
Switch on both:

| Toggle | What pushes |
| --- | --- |
| Push when Claude decides | Notifications Claude sends itself: a long task finished, or "my action was blocked, needs you". |
| Push when actions required | Claude Code's own alerts for permission prompts and questions, sent without Claude having to remember. |

If `/config` shows **No mobile registered**, open the Claude app once: it refreshes its push token, and the warning
clears the next time Remote Control connects.

## Step 3: set up the phone

1. Sign in to the Claude app with the same claude.ai account and organization.
2. Tap **Code** in the app's navigation. The session shows with a computer icon, and a green dot while it's online. You
   can also scan the QR code from the terminal's `/remote-control` panel, or open its URL at claude.ai/code.
3. Allow notifications for the Claude app in the phone's settings.
   - iOS: check that no Focus mode or notification summary holds them back.
   - Android: exempt the Claude app from battery optimization.

## Step 4: test it

1. On the phone, open the session under **Code** and check the conversation matches the terminal's.
2. Step away from the terminal: pushes are skipped while you're focused on it.
3. From the phone, ask Claude to send a test notification. A push should arrive within seconds.
4. To test the alert that matters most, leave a step that waits on you (a permission prompt, or a skill run's question
   card), and check that a push arrives.

## Troubleshooting and known limits

| Symptom | What to check |
| --- | --- |
| No push while at the PC | Expected: pushes are skipped while you're focused on the connected terminal. To extend that to any time you're at the machine, set `CLAUDE_CLIENT_PRESENCE_FILE` to a marker file. |
| `/config` says No mobile registered | Open the Claude app once, then let Remote Control reconnect. |
| Session missing under Code | Same account and organization on both sides; `/rc active` shows in the terminal; on Team or Enterprise, Remote Control is enabled by an Owner. |
| Pushes never arrive | The phone's notification permission, Focus modes (iOS), battery optimization (Android). Unofficial reports say pushes sometimes don't arrive even when paired; report it with `/feedback`. |

Claude only sends its own push while it's working (for example, while it watches a run). When it has ended its turn
and waits for your reply, only the **Push when actions required** alert can reach you.

## Sources

- [Remote Control](https://code.claude.com/docs/en/remote-control.md): start a session, connect from another device,
  mobile push notifications.
- [Claude Code on mobile](https://code.claude.com/docs/en/mobile.md): get the app, continue a local session, get push
  notifications.
