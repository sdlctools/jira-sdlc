# jira-sdlc

The workspace for the jira-sdlc tools: the plugin and the web app that runs it, as git
submodules, with the jira-sdlc configuration they share.

```bash
git clone --recurse-submodules https://github.com/sdlctools/jira-sdlc.git
```

| Member | |
| -- | -- |
| [`jira-sdlc-plugin/`](https://github.com/sdlctools/jira-sdlc-tools) | the jira-sdlc Claude Code plugin: plan a feature into Jira issues and git worktrees, implement each piece, review the set |
| [`jira-sdlc-web/`](https://github.com/sdlctools/jira-sdlc-web) | the local web control plane for every project managed with the plugin |

How the two fit together, and the rules for working across them: [AGENTS.md](AGENTS.md).
