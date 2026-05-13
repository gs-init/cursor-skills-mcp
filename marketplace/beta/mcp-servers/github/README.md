# GitHub MCP Server (Remote)

GitHub's official MCP server for repository management, issues, PRs, and code search.

## Prerequisites

- A GitHub Personal Access Token (PAT) with `repo` scope

## Setup

1. Create a PAT: [GitHub Settings > Developer settings > Personal access tokens > Tokens (classic)](https://github.com/settings/tokens) — generate a new token with `repo` scope.

2. Install the server:

```bash
~/.local/share/ai-apparatus/scripts/install.sh mcp-install github
```

3. Update the token in your MCP JSON (path depends on `AI_APPARATUS_AGENT`; run `install.sh mcp-list`).

```json
"Authorization": "Bearer ghp_your_actual_token_here"
```

4. Restart your IDE or agent.

## Typical usage

Enables your coding agent to search code, manage PRs, create issues, and browse repositories across your GitHub organization from chat.
