---
name: cursor-skill-generator
description: Scaffold and create new marketplace skills (SKILL.md) for ai-apparatus. Use when the user asks to create a new skill, scaffold a skill, add a skill to the marketplace, or build an agent skill.
---

# Skill generator (marketplace)

Scaffolds, validates, and registers new **skills** (`SKILL.md`) in this marketplace for Cursor, Claude Code, or any agent that loads the same instruction layout.

## Prerequisites

- The ai-apparatus repo is cloned at `~/.local/share/ai-apparatus`
- `make` is available for running lint/test targets

## Scripts

**scaffold.sh** — Creates the skill directory structure, writes a starter `SKILL.md`, and registers the skill in `marketplace.json`.

```bash
bash <skill-path>/scripts/scaffold.sh <skill-name> [category]
```

## Workflow

1. **Ask the user** for:
 - Skill name (kebab-case, e.g. `my-new-skill`)
 - One-sentence description of what the skill does
 - When the agent should invoke it (trigger phrases)
 - Whether it needs helper scripts

2. **Run the scaffold script**:
 ```bash
 bash <skill-path>/scripts/scaffold.sh <skill-name>
 ```
 This creates the directory under `marketplace/beta/skills/<skill-name>/` with a starter `SKILL.md`.

3. **Write the SKILL.md** — Replace the starter content with a well-structured skill file following these guidelines:

 **Required frontmatter** (YAML between `---` delimiters):
 ```yaml
 ---
 name: <skill-name>
 description: <What this skill does>. Use when <trigger scenarios>.
 ---
 ```

 **Body structure** — Include these sections as appropriate:
 - `# Title` — what the skill does in a sentence
 - `## Prerequisites` — required tools, auth, repos
 - `## Scripts` — helper scripts bundled with the skill (if any)
 - `## Workflow` — numbered step-by-step instructions the agent follows
 - `## Rules` — constraints, guardrails, things to never do

 **Writing effective agent instructions**:
 - Be specific and imperative: "Run this command", "Check this file", "Ask the user for X"
 - Include exact commands, file paths, and templates the agent should use
 - Define clear decision trees: "If X, do Y. Otherwise, do Z."
 - Include team-specific context (repo names, service patterns, branch conventions)
 - Keep total file under 500 lines

4. **Create helper scripts** (if needed):
 - Place in `marketplace/beta/skills/<skill-name>/scripts/`
 - Reference from SKILL.md using `<skill-path>/scripts/<script-name>`
 - Make scripts defensive: check for required tools, validate inputs, exit with helpful messages
 - Use `set -euo pipefail` at the top of bash scripts

5. **Register in marketplace.json**:
 The scaffold script handles this, but verify the entry in `.cursor-plugin/marketplace.json`:
 ```json
 {
 "name": "<skill-name>",
 "source": "marketplace/beta/skills/<skill-name>",
 "description": "<description>",
 "version": "1.0.0",
 "category": "<category>",
 "tags": ["<relevant>", "<tags>"]
 }
 ```

6. **Validate**:
 ```bash
 cd ~/.local/share/ai-apparatus
 make lint
 make test-skill SKILL=<skill-name> CHANNEL=beta
 ```
 Fix any issues reported.

7. **Test locally** — symlink into your agent’s skills directory (see `install.sh list` for the path). Example for the default Cursor preset:
 ```bash
 ln -sf "$(pwd)/marketplace/beta/skills/<skill-name>" ~/.cursor/skills/<skill-name>
 ```
 Open a new agent session, trigger the skill, verify it works. Then clean up (remove that symlink).

8. **Create a PR** using the `create-pr` skill or manually:
 ```bash
 git checkout -b feat/<skill-name> main
 git add marketplace/beta/skills/<skill-name> .cursor-plugin/marketplace.json
 git commit -m "feat: add <skill-name> skill to marketplace"
 ```

## Skill Quality Checklist

Present this checklist to the user before finalizing:

- [ ] Frontmatter has both `name` and `description` fields
- [ ] Name is kebab-case and matches the directory name
- [ ] Description includes trigger phrases ("Use when...")
- [ ] Workflow steps are numbered and specific
- [ ] Commands use `<skill-path>` placeholder for script references
- [ ] Rules section defines guardrails and constraints
- [ ] Total SKILL.md is under 500 lines
- [ ] `make lint` passes
- [ ] Registered in `marketplace.json`

## Rules

- Skill names MUST be kebab-case and match the directory name exactly
- Always create in `marketplace/beta/skills/` — never directly in `stable/`
- Frontmatter `name` and `description` are mandatory — the linter enforces this
- Keep SKILL.md under 500 lines
- Scripts must be idempotent and safe to re-run
- Never hardcode user-specific paths — use `<skill-path>` and `~` conventions
- Follow conventional commits for the PR: `feat: add <skill-name> skill`
