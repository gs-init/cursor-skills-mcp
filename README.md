# ai-apparatus

Open, opinionated **Cursor** marketplace: shared **skills** (agent instructions) and optional **MCP servers** for platform and application teams. Fork it, strip skills you do not need, and wire in your own secrets file.

## How It Works

This repo contains skills and MCP servers organized under `marketplace/stable/` and `marketplace/beta/`.

**Skills** are auto-installed for everyone — the install script symlinks each skill into `~/.cursor/skills/` so Cursor picks them up automatically. Because they're symlinks (not copies):

```
1. Someone adds a new skill to this repo and merges to main
2. On your next Cursor session, the sessionStart hook fires
3. The hook runs `git pull` on the repo
4. Existing skills are already updated (symlink → repo files)
5. Any new skills get symlinked automatically
6. The skill is available in your Cursor session — no action needed
```

**MCP servers** are opt-in — you choose which ones to install. Each MCP server runs a background process that gives the Cursor agent access to external tools (AWS services, code analysis, etc). The install script merges your chosen server configs into `~/.cursor/mcp.json`.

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

**One-time install:**

```bash
git clone https://github.com/gs-init/ai-apparatus.git ~/.local/share/ai-apparatus
~/.local/share/ai-apparatus/scripts/install.sh install
```

This does three things:
1. Clones the repo to `~/.local/share/ai-apparatus`
2. Symlinks all skills into `~/.cursor/skills/`
3. Installs a Cursor `sessionStart` hook that auto-syncs on every new session

That's it. You never need to run this again.

### What the session hook does

The install creates `~/.cursor/hooks/ai-apparatus-sync.json`:

```json
{
 "hooks": {
 "sessionStart": [
 {
 "command": "bash -c '$HOME/.local/share/ai-apparatus/scripts/install.sh update'"
 }
 ]
 }
}
```

Every time you start a new Cursor agent session, this hook:
1. Pulls the latest from `main`
2. Creates symlinks for any new skills that were added
3. Refreshes configs for any MCP servers you've already installed (never auto-installs new ones)

To disable auto-sync: `rm ~/.cursor/hooks/ai-apparatus-sync.json`

### Cursor admin vs install script

**Making a skill “available from Cursor admin”** (e.g. adding this repo as a team marketplace and marking a plugin required or optional) is so developers can **install it from the Cursor UI** and get `/create-pr` (and other slash commands) without cloning this repo or running any script. In that world, the admin enables the skill; the developer just installs it from the marketplace panel.

**If `/create-pr` doesn’t appear after installing from the marketplace**, Cursor may not yet install plugin skills into the directory it uses for slash commands. In that case the **install script is the fallback**: it symlinks each skill into `~/.cursor/skills/`, which Cursor always scans, so slash commands work. The script also installs the session hook so that when new skills are added to the repo, they get linked on the next session.

**Summary:**

| Path | Who does it | Result |
|------|-------------|--------|
| **Cursor admin** | Admin adds team marketplace; dev installs plugin in Cursor | Ideally: `/create-pr` works with no repo or script. |
| **Install script** | Dev (or automation) runs `install.sh` once | Guaranteed: skills in `~/.cursor/skills/`, slash commands work; session hook keeps skills in sync. |

So the point of making it available from Cursor admin is that once Cursor’s marketplace install fully supports plugin skills, developers don’t need the repo or the script. Until then, the script is the reliable way to get slash commands and optional auto-sync.

## Available Skills

| Skill | Channel | Description |
|-------|---------|-------------|
| `create-pr` | beta | Create GitHub PRs with conventional commit formatting |

Run `make list` to see all available skills and MCP servers.

## MCP Servers

MCP (Model Context Protocol) servers give the Cursor agent access to external tools — AWS services, code analysis, documentation search, etc. Unlike skills, MCP servers are **opt-in** because they run background processes and may require prerequisites.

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

Instead of manually editing `~/.cursor/mcp.json` with tokens, add them once to `~/.config/ai-apparatus/credentials.yml`. The install script reads this file and injects credentials into `mcp.json` automatically — both during `mcp-install` and on every Cursor session via the hook.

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

Each `aws.profiles` entry generates an `aws-<name>` MCP server in `mcp.json` pointing to that AWS profile. Uncomment the profiles you want, comment out the ones you don't.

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

This merges the server config into `~/.cursor/mcp.json` and injects credentials from `~/.config/ai-apparatus/credentials.yml`. Restart Cursor to activate.

### Removing MCP servers

```bash
~/.local/share/ai-apparatus/scripts/install.sh mcp-remove github
# or
make mcp-remove NAME=github
```

### Auto-updates

The session hook automatically:
1. Refreshes configs for MCP servers you've already installed (e.g., if a server version is bumped in the repo)
2. Re-reads `~/.config/ai-apparatus/credentials.yml` and updates tokens in `mcp.json` (useful when you rotate a PAT)

It never auto-installs new servers.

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

Symlink into your Cursor skills directory:

```bash
ln -sf "$(pwd)/marketplace/beta/skills/my-skill" ~/.cursor/skills/my-skill
```

Open a new Cursor session and test the skill by describing a task it should handle, or invoke it directly with `/my-skill`.

Clean up when done:

```bash
rm ~/.cursor/skills/my-skill
```

### 5. Open a PR

```bash
git checkout -b feat/my-skill main
git add marketplace/beta/skills/my-skill
git commit -m "feat: add my-skill"
git push -u origin HEAD
```

Once merged to `main`, every team member gets it on their next Cursor session automatically.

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
# Symlink your in-progress skill
ln -sf "$(pwd)/marketplace/beta/skills/my-skill" ~/.cursor/skills/my-skill

# Edit SKILL.md — changes are reflected immediately (it's a symlink)
# Open a new Cursor session to test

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
symlink locally, test in Cursor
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
│ └── install.sh # Clone, symlink, MCP install, auto-update hook
├── .cursor-plugin/
│ └── marketplace.json # Plugin manifest
├── Makefile
└── README.md
```
