The lead conversation's standing instructions live in the app now (JSW-56): **Settings → Lead, "Standing
instructions"**, a text the user edits there, versioned (who changed it, when). This file's last content was their
first version.

- The Lead view's start line carries them inline in `--append-system-prompt`, quoted by the app, so the line shows
  exactly what goes into the session.
- Each lead records the version it started with; `jsw whoami` (`session.lead.instructions`) says when it moved, and
  `jsw lead instructions --text` reads the current text.
- Routes stay in `docs/agent-operations.md`: the instructions point at it.
- The handoff the last line used to name (`backlog/HANDOFF.md`) is replaced by the recap on the line and the
  predecessor's handover brief (`/jira-sdlc:handover`, `jsw recap`).
