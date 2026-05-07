---
name: release-prep
description: Prepare releases for internal services with changelog generation, pre-flight checks, and deployment checklists. Use when the user asks to prepare a release, cut a release, generate a changelog, or get ready for deployment.
---

# Release Prep

Automates release preparation for microservices — gathers changes, generates changelogs, detects risky changes, and produces deployment checklists.

## Prerequisites

- Git repository with tags following semver (e.g., `v1.2.3`)
- `gh` CLI installed and authenticated
- Access to the service's deployment pipeline

## Scripts

**release-preflight.sh** — Gathers commits since last tag, detects migrations, env var changes, Dockerfile changes, and Terraform changes.

```bash
bash <skill-path>/scripts/release-preflight.sh [base-tag]
```

## Workflow

1. **Identify what's being released**:
 - Detect the current repo/service from `pwd`
 - Find the last release tag: `git describe --tags --abbrev=0 2>/dev/null || echo "no-previous-tag"`
 - If no tags exist, ask the user for the base reference (commit or branch)

2. **Run the pre-flight script**:
 ```bash
 bash <skill-path>/scripts/release-preflight.sh
 ```

3. **Gather all changes** since the last release:
 ```bash
 git log --oneline <last-tag>..HEAD
 git diff <last-tag>..HEAD --stat
 ```

4. **Categorize commits** into groups:
 - **Features** (`feat:`) — new capabilities
 - **Bug Fixes** (`fix:`) — corrections
 - **Refactoring** (`refactor:`) — code improvements
 - **Chores** (`chore:`) — dependencies, CI, config
 - **Docs** (`docs:`) — documentation
 - **Tests** (`test:`) — test additions/changes

5. **Detect risky changes** — Flag any of these for the deployment checklist:

 | Change Type | How to Detect | Risk |
 |-------------|--------------|------|
 | DB migrations | Files in `migrations/`, `db/migrate/`, `alembic/` | Data loss, downtime |
 | Env var changes | Diff of `.env.example`, `docker-compose.yml`, `env` references | Service won't start |
 | Dockerfile changes | Diff of `Dockerfile*` | Build/runtime issues |
 | Terraform changes | Files in `terraform/`, `*.tf` | Infrastructure impact |
 | Dependency updates | Diff of `requirements.txt`, `package.json`, `Gemfile` | Compatibility issues |
 | API changes | New/modified route definitions, schema changes | Consumer breakage |
 | Kinesis/MSK changes | Consumer/producer config changes | Event pipeline impact |

6. **Generate changelog** using this format:

 ```markdown
 # Release <version> — <service-name>

 **Date**: <today>
 **Previous Release**: <last-tag>
 **Commits**: <count>

 ## Features
 - <TICKET-ID> <description> (@<author>)

 ## Bug Fixes
 - <TICKET-ID> <description> (@<author>)

 ## Chores
 - <description> (@<author>)

 ## Risk Assessment
 - [ ] DB migrations: <yes/no — details>
 - [ ] Env var changes: <yes/no — details>
 - [ ] Dockerfile changes: <yes/no — details>
 - [ ] Terraform changes: <yes/no — details>
 - [ ] API changes: <yes/no — details>
 ```

7. **Determine the next version** — suggest based on changes:
 - Breaking changes or migrations → **major** bump
 - New features → **minor** bump
 - Bug fixes only → **patch** bump
 - Ask the user to confirm

8. **Generate deployment checklist** tailored to the service type:

 **FastAPI services** (`service-*`, `llm-gateway`, `warehouse-sync`):
 - [ ] All PRs merged to `develop`
 - [ ] CI pipeline green
 - [ ] Docker image builds successfully: `docker build -t <service>:<version> .`
 - [ ] Health endpoint responds: `curl /health`
 - [ ] Run DB migrations (if any) before deploying
 - [ ] Verify new env vars are set in all environments
 - [ ] Smoke test critical endpoints post-deploy

 **Rails service** (`catalog-api`):
 - [ ] `bundle exec rake db:migrate` runs cleanly
 - [ ] `bundle exec rspec` passes
 - [ ] Asset precompilation succeeds
 - [ ] Migration is reversible: `bundle exec rake db:rollback STEP=1`

 **Node.js services** (`graphql-gateway`, `media-service`, `proxy`):
 - [ ] `npm test` passes
 - [ ] No new high/critical vulnerabilities: `npm audit`
 - [ ] Federation schema stitching validated (for `graphql-gateway`)

 **Terraform changes**:
 - [ ] `terraform plan` reviewed — no unexpected destroys
 - [ ] Changes applied to staging first
 - [ ] State file backed up

9. **Create the release**:
 ```bash
 git tag -a v<version> -m "Release v<version>"
 git push origin v<version>
 ```
 Or create a GitHub release:
 ```bash
 gh release create v<version> --title "v<version>" --notes-file <changelog-file>
 ```

10. **Present the summary** to the user with:
 - Changelog
 - Deployment checklist
 - Any warnings about risky changes
 - Suggested rollback plan

## Rules

- NEVER create a tag or release without explicit user confirmation
- Always show the changelog and checklist for review before proceeding
- If DB migrations are detected, prominently warn and ask about rollback strategy
- Extract issue keys (e.g. Jira-style ABC-123) from commit messages and branch names for the changelog
- If the repo has no tags, ask the user how to determine the release scope
- Default base branch is often `develop` or `main` — match your org
- Include rollback instructions for any risky changes
