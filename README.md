# ai-apparatus

Open, opinionated **AI agent** marketplace: shared **skills** (portable agent instructions as `SKILL.md`) and optional **MCP servers** for platform and application teams. It works with **Cursor**, **Claude** (Desktop & Claude Code), **VS Code / GitHub Copilot**, or anything else you point at the same paths. Fork it, strip skills you do not need, and wire in your own secrets file.

## Choose your AI agent

Set **`AI_APPARATUS_AGENT`** before running `scripts/install.sh` (or rely on `~/.config/ai-apparatus/agent` after your first install). Override any path with **`AI_APPARATUS_SKILLS_DIR`**, **`AI_APPARATUS_RULES_DIR`**, or **`AI_APPARATUS_MCP_CONFIG`** if your tool uses a custom layout.

| Preset | Skills & rules | MCP config | Notes |
|--------|----------------|------------|--------|
| `cursor` (default) | `~/.cursor/skills`, `~/.cursor/rules` | `~/.cursor/mcp.json` | Installs a **session hook** so skills stay synced on each agent session. |
| `claude-desktop` | `~/.config/ai-apparatus/skills`, `~/.config/ai-apparatus/rules` | `~/Library/Application Support/Claude/claude_desktop_config.json` (macOS) or `~/.config/Claude/claude_desktop_config.json` (Linux) | Same `mcpServers` JSON shape as other MCP clients. |
| `claude-code` | `~/.claude/skills`, `~/.claude/rules` | `~/.claude.json` | Matches Claude Code’s user-level MCP layout. |
| `vscode` / `copilot` / `github-copilot` | `~/.config/ai-apparatus/skills`, `~/.config/ai-apparatus/rules` | `~/.config/Code/User/mcp.json` (Linux) or `~/Library/Application Support/Code/User/mcp.json` (macOS) | Confirm the MCP file path for **Insiders** or forks if yours differs. |
| `generic` | `~/.config/ai-apparatus/skills`, `~/.config/ai-apparatus/rules` | `~/.config/ai-apparatus/mcp.json` | Neutral layout; point any agent at these directories. |

**Example (Claude Code):**

```bash
export AI_APPARATUS_AGENT=claude-code
~/.local/share/ai-apparatus/scripts/install.sh install
```

**Skills** are markdown instructions (Cursor calls them *skills*; other products may load the same files as custom instructions, slash commands, or manual context). **MCP** uses the standard top-level **`mcpServers`** object everywhere this script writes.

## How It Works

This repo contains skills and MCP servers organized under `marketplace/stable/` and `marketplace/beta/`.

**Skills** — the install script symlinks each skill from this repo into the **skills directory for your agent preset**. Because they're symlinks (not copies), edits in the repo are visible immediately.

**With Cursor**, a **session hook** can keep the clone in sync automatically:

```
1. Someone adds a new skill to this repo and merges to main
2. On your next Cursor agent session, the sessionStart hook runs
3. The hook runs `git pull` on the repo
4. Existing skills are already updated (symlink → repo files)
5. Any new skills get symlinked automatically
6. The skill is available in that session — no manual step
```

**Other agents** do not use Cursor’s hook format: run `~/.local/share/ai-apparatus/scripts/install.sh update` after you `git pull`, or schedule it (cron, login script, etc.).

**MCP servers** are opt-in — you choose which ones to install. Each MCP server runs a background process that gives your coding agent access to external tools (AWS services, code analysis, etc.). The install script merges configs into the **MCP JSON file for your preset**.

## Setup

**Prerequisites:**

```bash
brew install python@3 uv node yq
```

| Package | Why |
|---------|-----|
| `python@3` | Install script uses `python3` for JSON manipulation |
| `uv` | Provides `uvx` to run AWS MCP servers |
| `node` | Provides `npx` to run Node-based MCP servers (e.g. Playwright) |
| `yq` | Reads `~/.config/ai-apparatus/credentials.yml` for MCP token injection |

**One-time install (default: Cursor)**

```bash
git clone https://github.com/gs-init/ai-apparatus.git ~/.local/share/ai-apparatus
~/.local/share/ai-apparatus/scripts/install.sh install
```

This does three things:
1. Clones the repo to `~/.local/share/ai-apparatus`
2. Symlinks all skills and rules into the directories for your **`AI_APPARATUS_AGENT`**
3. On **Cursor only**, installs a `sessionStart` hook that auto-syncs on every new agent session

That's it. You normally do not need to re-run `install` unless you change machines or presets.

### What the session hook does (Cursor only)

The install creates `~/.cursor/hooks/ai-apparatus-sync.json`:

```json
{
 "hooks": {
 "sessionStart": [
 {
 "command": "bash -c 'export AI_APPARATUS_DIR=\"$HOME/.local/share/ai-apparatus\"; \"$HOME/.local/share/ai-apparatus/scripts/install.sh\" update'"
 }
 ]
 }
}
```

Every time you start a new **Cursor** agent session, this hook:
1. Pulls the latest from `main`
2. Creates symlinks for any new skills that were added
3. Refreshes configs for any MCP servers you've already installed (never auto-installs new ones)

To disable auto-sync: `rm ~/.cursor/hooks/ai-apparatus-sync.json`

### IDE marketplace vs install script (Cursor)

**Making a skill available from Cursor’s team marketplace** (adding this repo as a marketplace and marking a plugin required or optional) lets developers **install from the Cursor UI** and get `/create-pr` (and other slash commands) without cloning this repo. The admin enables the skill; the developer installs from the marketplace panel.

**If a slash command doesn’t appear after marketplace install**, Cursor may not install plugin skills into the directory it uses for commands. In that case the **install script is the fallback**: it symlinks each skill into `~/.cursor/skills/`, which Cursor scans for agent instructions.

| Path | Who does it | Result |
|------|-------------|--------|
| **Cursor marketplace** | Admin adds team marketplace; dev installs plugin in Cursor | Ideally: slash commands work with no repo or script. |
| **Install script** | Dev (or automation) runs `install.sh` once | Skills and rules under the configured paths; on Cursor, session hook keeps them in sync. |

Other IDEs and agents use their own discovery rules — use the path overrides above or the `generic` preset and point your tool at `~/.config/ai-apparatus/skills`.

## Available Skills

| Skill | Channel | Description |
|-------|---------|-------------|
| `create-pr` | beta | Create GitHub PRs with conventional commit formatting |

Run `make list` to see all available skills and MCP servers.

## MCP Servers

MCP (Model Context Protocol) servers give your coding agent access to external tools — AWS services, code analysis, documentation search, etc. Unlike skills, MCP servers are **opt-in** because they run background processes and may require prerequisites.

### Prerequisites

Install the required brew packages before using MCP servers:

```bash
brew install uv node python@3 yq
```

| Package | Why |
|---------|-----|
| `uv` | Provides `uvx` to run AWS MCP servers |
| `node` | Provides `npx` for Node-based MCP servers (Playwright, Context7) |
| `python@3` | Used by the install script for JSON manipulation |
| `yq` | Reads `~/.config/ai-apparatus/credentials.yml` credential store |

### Credential store (`~/.config/ai-apparatus/credentials.yml`)

Instead of manually editing your agent’s MCP JSON with tokens, add them once to `~/.config/ai-apparatus/credentials.yml`. The install script reads this file and injects credentials into the configured MCP file automatically — both during `mcp-install` and on each **`install.sh update`** (and on every Cursor session when the hook is enabled).

On first `mcp-install`, the file is created for you with a template. AWS profiles are auto-detected from `aws configure list-profiles`.

```yaml
# `~/.config/ai-apparatus/credentials.yml`
github_pat: "ghp_xxxxxxxxxxxx"
cypress_pat: "cyp_xxxxxxxxxxxx"

atlassian_email: "you@company.com"
atlassian_token: "ATATT3xxxxxxxxx"

mongodb_connection_string: "mongodb+srv://user:pass@cluster.mongodb.net/mydb"

aws:
 default_region: ca-central-1
 profiles:
 - name: dev
 profile: dev-super
 region: ca-central-1
 # - name: stg
 # profile: stg-super
 # region: ca-central-1
```

Each `aws.profiles` entry generates an `aws-<name>` MCP server in your MCP config pointing to that AWS profile. Uncomment the profiles you want, comment out the ones you don't.

### Authentication

Each MCP server authenticates differently. Add tokens to `~/.config/ai-apparatus/credentials.yml` and they're injected automatically.

| Server | Auth method | `~/.config/ai-apparatus/credentials.yml` key | Setup |
|--------|-------------|-----------------|-------|
| **aws-api** | AWS credential chain | `aws.profiles` | Run `aws sso login --profile <profile>`. Add profiles to `~/.config/ai-apparatus/credentials.yml` for multi-account. |
| **github** | GitHub PAT | `github_pat` | Create a [Personal Access Token](https://github.com/settings/tokens) with `repo` scope. |
| **cypress** | Cypress Cloud PAT | `cypress_pat` | Generate from [Cypress Cloud profile](https://cloud.cypress.io/profile) → MCP personal access token. |
| **atlassian** | API token | `atlassian_email` + `atlassian_token` | Create at [id.atlassian.com](https://id.atlassian.com/manage-profile/security/api-tokens). Falls back to OAuth if not set. |
| **context7** | None | — | Works out of the box. |
| **mongodb** | Connection string | `mongodb_connection_string` | Add your MongoDB connection string. Works with Atlas, Community, and Enterprise. |
| **playwright** | None | — | Works out of the box. |
| **code-doc-gen** | AWS credential chain | `aws.profiles` | Same as `aws-api`. |
| **git-repo-research** | AWS credential chain | `aws.profiles` | Same as `aws-api`. |

### Installing MCP servers

```bash
# See what's available
~/.local/share/ai-apparatus/scripts/install.sh mcp-list

# Install one or more
~/.local/share/ai-apparatus/scripts/install.sh mcp-install aws-api
~/.local/share/ai-apparatus/scripts/install.sh mcp-install github playwright cypress

# Install all at once
~/.local/share/ai-apparatus/scripts/install.sh mcp-install --all
```

Or via Make:

```bash
make mcp-list
make mcp-install NAME=aws-api
make mcp-install NAME=--all
```

This merges the server config into your preset’s MCP JSON file and injects credentials from `~/.config/ai-apparatus/credentials.yml`. Restart your IDE or agent (or reload MCP) so it picks up changes.

### Removing MCP servers

```bash
~/.local/share/ai-apparatus/scripts/install.sh mcp-remove github
# or
make mcp-remove NAME=github
```

### Auto-updates

**Cursor (session hook):** On each new agent session, the hook:
1. Refreshes configs for MCP servers you've already installed (e.g., if a server version is bumped in the repo)
2. Re-reads `~/.config/ai-apparatus/credentials.yml` and updates tokens in your MCP file (useful when you rotate a PAT)

It never auto-installs new servers.

**Other agents:** Run `install.sh update` (or your automation) for the same refresh behavior.

## Creating a New Skill

### 1. Create the skill directory

```bash
mkdir -p marketplace/beta/skills/my-skill
```

Start in `beta/`. Move to `stable/` after the team has validated it.

### 2. Write `SKILL.md`

```markdown
---
name: my-skill
description: What this skill does. Use when <trigger scenarios>.
---

# My Skill

## Instructions
Step-by-step guidance for the agent.
```

Required frontmatter fields:
- `name` — lowercase kebab-case, must match the folder name
- `description` — how the agent decides whether to invoke this skill

See `marketplace/beta/skills/create-pr/skills/create-pr/SKILL.md` for a working example.

### 3. Test it

```bash
make lint # Validate frontmatter
make test-skill SKILL=my-skill CHANNEL=beta # Run full check
```

### 4. Try it locally

Symlink into the **skills directory for your agent** (run `~/.local/share/ai-apparatus/scripts/install.sh list` — it prints the path). Example for the default **Cursor** preset:

```bash
ln -sf "$(pwd)/marketplace/beta/skills/my-skill" ~/.cursor/skills/my-skill
```

Open a new agent session in your IDE and exercise the skill the way your product exposes it (e.g. describe the task, slash command, or instruction file).

Clean up when done:

```bash
rm ~/.cursor/skills/my-skill   # or remove from your preset’s skills directory
```

### 5. Open a PR

```bash
git checkout -b feat/my-skill main
git add marketplace/beta/skills/my-skill
git commit -m "feat: add my-skill"
git push -u origin HEAD
```

Once merged to `main`, every team member receives it the next time they run **`install.sh update`** (or the next Cursor session if the hook is installed).

### 6. Promote to stable

After the team has used the skill and it's working well:

```bash
git mv marketplace/beta/skills/my-skill marketplace/stable/skills/my-skill
```

## Adding a New MCP Server

### 1. Create the server directory

```bash
mkdir -p marketplace/beta/mcp-servers/my-server
```

### 2. Add `config.json`

The file must contain exactly one key — the MCP server identifier — with `command`, `args`, and optional `env`:

```json
{
 "my-mcp-server": {
 "command": "uvx",
 "args": ["my-mcp-server@latest"],
 "env": {
 "FASTMCP_LOG_LEVEL": "ERROR"
 }
 }
}
```

### 3. Add `README.md`

Include a description (line 3 is shown in `mcp-list`), prerequisites, and any deployment-specific context:

```markdown
# My MCP Server

Short description of what this server provides.

## Prerequisites

- Required tools and credentials

## Typical usage

How this applies to your services.
```

### 4. Validate and test

```bash
make mcp-lint
~/.local/share/ai-apparatus/scripts/install.sh mcp-install my-server
```

### 5. Open a PR

Once merged to `main`, the server appears in `mcp-list` for all team members.

## Local Development

The fastest way to iterate on a skill:

```bash
# Symlink into the skills dir for your preset (see install.sh list)
ln -sf "$(pwd)/marketplace/beta/skills/my-skill" ~/.cursor/skills/my-skill

# Edit SKILL.md — changes are reflected immediately (it's a symlink)
# Open a new agent session to test

# When done, remove the symlink
rm ~/.cursor/skills/my-skill
```

## Development Workflow

```
branch from main
 │
 ▼
add skill under marketplace/beta/skills/
 │
 ▼
make lint && make test-skill SKILL=name CHANNEL=beta
 │
 ▼
symlink locally, test in your agent
 │
 ▼
open PR → merge to main
 │
 ▼
team gets it automatically on next session
 │
 ▼
promote beta → stable when validated
```

## Testing

```bash
make help # Show all targets
make lint # Validate all skills, MCP servers, and marketplace.json
make test # Run full test suite
make list # List available skills and MCP servers
make sync # Pull latest and re-link skills
make clean # Remove all symlinks created by this marketplace
make mcp-lint # Validate MCP server configs only
make mcp-list # List MCP servers with install status
```

### Testing a specific skill

```bash
make test-skill SKILL=create-pr CHANNEL=stable
```

This validates the frontmatter, checks line count, and simulates the symlink install.

## Repo Structure

```
ai-apparatus/
├── marketplace/
│ ├── stable/
│ │ ├── skills/ # Reviewed and approved skills
│ │ └── mcp-servers/ # Reviewed and approved MCP servers
│ └── beta/
│ ├── skills/ # Skills under development
│ │ └── create-pr/
│ └── mcp-servers/ # MCP servers under development
│ └── aws-cloudwatch/
│ ├── config.json
│ └── README.md
├── scripts/
│ └── install.sh # Clone, symlink, MCP merge, optional Cursor session hook
├── .cursor-plugin/
│ └── marketplace.json # Cursor marketplace plugin manifest (optional for other agents)
├── Makefile
└── README.md
```
