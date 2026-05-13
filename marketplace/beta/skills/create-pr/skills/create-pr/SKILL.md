---
name: create-pr
description: Create well-structured GitHub pull requests with conventional formatting, issue-tracker linking (e.g. Jira), and team-specific context. In multi-repo workspaces, discovers repos with unpushed commits or uncommitted changes, asks which repos should be included, and confirms commit/push decisions per repo. Use when the user asks to create a PR, open a pull request, submit changes for review, or push a branch for review.
---

# Create PR

Automates creating GitHub pull requests with consistent formatting, optional issue keys (Jira-style), meaningful summaries, and team-specific test plans and deployment context.

## Prerequisites

- `gh` CLI installed and authenticated (`gh auth status`)
- Git repository with a remote configured
- Changes committed to a feature branch (not `main` or `develop`)

## Scripts

**pr-multi-repo-scan.sh** — Walks workspace directory trees (skips common vendor folders), finds distinct git repo roots, and reports those on non-protected branches that have **unpushed commits and/or uncommitted changes**. Prints `REPO=`, `BRANCH=`, `UNPUSHED_COMMITS=`, `DIRTY_FILES=` blocks, then `MULTI_REPO_SCAN_COUNT` and `MULTI_REPO_SCAN_ROOTS`. Use this **before** preflight when the workspace may contain multiple repositories.

**pr-preflight.sh** — Validates branch, remote, gh auth, extracts the JIRA ticket, and **resolves the suggested PR base branch from GitHub** (`gh repo view` default branch). On success it prints a machine-readable line:

```text
PR_BASE_BRANCH=<name>
```

Use that value for `gh pr create --base` unless the user overrides. If `gh` is unavailable, it falls back to the first existing branch among `develop`, `main`, `master` (local or `origin/`).

`<skill-path>` is the plugin root (the directory that contains `scripts/` and `skills/`).

```bash
bash <skill-path>/scripts/pr-preflight.sh
```

Execute **pr-multi-repo-scan** (step 0) first when the workspace might have more than one git root; then **pr-preflight** in each PR target repo. If preflight exits non-zero, resolve the reported issues before proceeding.

## Workflow

All steps below apply to **one repository at a time** — the current **PR target**. Step 0 decides which repo(s) become PR targets; if several are chosen, repeat steps 1–9 for **each** target in sequence (finish push + `gh pr create` for one repo before starting the next, unless the user asks otherwise).

0. **Multi-repository workspace — discover candidate repos and confirm targets**

 - **Workspace roots:** Use your editor’s multi-root workspace folders when available (e.g. VS Code, Cursor); otherwise ask the user which top-level paths to scan, or scan from the directory they indicate (e.g. a parent that contains several clones).
 - Run:

 ```bash
 bash <skill-path>/scripts/pr-multi-repo-scan.sh <root1> [root2 ...]
 ```

 With a single-repo workspace, pass that repo’s root (or `pwd`). Parse each `REPO=` / `BRANCH=` / `UNPUSHED_COMMITS=` / `DIRTY_FILES=` block and the final `MULTI_REPO_SCAN_COUNT`.
 - **`MULTI_REPO_SCAN_COUNT` is 0:** No scanned repo has unpushed commits or uncommitted changes on a feature branch. Tell the user, and either stop or fall back to **one** repo: run preflight where they point you (`cd` / `git -C`), or in `pwd` if they confirm a single target.
 - **`MULTI_REPO_SCAN_COUNT` is 1:** That repo is the PR target — `cd` to `REPO` (or use `git -C "$REPO"` for all git/gh commands) for steps 1–9.
 - **`MULTI_REPO_SCAN_COUNT` ≥ 2:** List each repo (path, branch, unpushed commit count, dirty file count) in a short table. **Ask for an explicit include/reject decision for each repo** (or allow a concise "all" / subset by path response, then restate final include/reject mapping). Only run steps 1–9 for repos the user includes.
 - For each included repo with `DIRTY_FILES > 0`, **ask before committing**: "This repo has uncommitted changes. Commit and push these changes before creating the PR?" If yes, collect/suggest a commit message and run `git add` + `git commit`; then continue. If no, skip PR creation for that repo.

1. **Run pre-flight check** (in the PR target repo):

 ```bash
 cd <PR-target-root> # or: git -C <PR-target-root> …
 bash <skill-path>/scripts/pr-preflight.sh
 ```

 If it fails, fix the issues it reports and re-run. Note the JIRA ticket it extracts.

 **Uncommitted changes (working tree not clean):** In a multi-repo workspace, run this check **independently for each included PR target** (after `cd` / `git -C` into that repo). Whether preflight reports them, step 0 already showed `DIRTY_FILES > 0`, or you detect them via `git status --porcelain` in the PR target repo, **stop and ask** the user clearly: do they want to **commit and push these changes, then continue to create the PR**? List the changed paths (or a concise summary if there are many). Do **not** run `git commit` until they say yes. If they confirm:
 1. Ask for a commit message (or suggest one that includes the JIRA ticket when known).
 2. Run `git add` / `git commit` in that repo.
 3. **Then** continue with steps 2–9 for this PR target (gather context, draft body, push, `gh pr create`, etc.).

 If they decline to commit, **skip PR creation for that repo** and continue only with other repos they included (if any). If it is the only repo, stop and ask them to commit or stash when ready.

2. **Determine the JIRA ticket** (for this PR target):
 - The preflight script extracts it from the branch name (e.g. `feature/PROJ-123/add-feature`)
 - If not found, it checks commit messages
 - If still not found, **ask the user** for the ticket number before continuing

3. **Gather context** — use the PR base from preflight (`PR_BASE_BRANCH`, e.g. `main` or `develop`). Prefer `origin/$PR_BASE_BRANCH` if it exists. Run in parallel:
 - `git log --oneline "$(git merge-base HEAD "origin/$PR_BASE_BRANCH")"..HEAD` (or `$(git merge-base HEAD "$PR_BASE_BRANCH")..HEAD` if no remote ref)
 - `git diff "origin/$PR_BASE_BRANCH"...HEAD --stat` for a file-level summary

4. **Detect database/environment changes** — Flag any of these for the Notes section:
 - DB migrations (`db/migrate/`, `alembic/`, `migrations/`)
 - Environment variable changes (`.env.example`, config files)
 - Dockerfile changes
 - Terraform / infrastructure changes
 - Dependency updates (`requirements.txt`, `package.json`, `Gemfile`)
 - API contract changes (new/modified routes, schema changes)
 - Kinesis/MSK consumer/producer changes

5. **Determine the PR base branch for `gh pr create --base`**:
 - **Default (no branch name needed):** Use `PR_BASE_BRANCH` from preflight whenever the user's reply **does not specify a branch**. That includes: no reply yet (when you proceed in the same turn), or replies like **`default`**, **`d`**, **`y`**, **`yes`**, **`go`**, **`ok`** — treat as "use repo default."
 - **Override:** If the user's message names a branch (e.g. `develop`, `main`), use that for `--base` instead.
 - When asking, offer the default explicitly so the user can accept without typing a branch: e.g. "PR base: **main** (repo default). Reply with another branch to override, or say **go** / **yes** to use main."
 - State which base you used: e.g. "Opening PR against **main** (repo default)" or "Opening PR against **develop** (you asked for develop)."

6. **Draft the PR body** — Use JIRA (step 2) for **Ticket Summary**: 2–4 bullets on purpose, context, and goals. Use the diff and commits (step 3) for **Code Summary**: 2–4 bullets on what changed and why. **Output only finished prose** — no placeholders, no reminders to the author, and no lines like “please paste or adjust if JIRA wording differs.” Include **Deployment Notes** only when step 4 applies; use the checklist lines below. Include **Notes** only when there is extra reviewer context; omit the section if empty.

Use this structure (fill every bullet with real content; omit optional sections when not needed):

```markdown
## <TICKET-ID>

## Ticket Summary

- …
- …

## Code Summary

- …
- …

## Deployment Notes

- **DB Migrations**: …
- **New Env Vars**: …
- **Infrastructure Changes**: …
- **Breaking API Changes**: …

## Notes

…
```

7. **Create the PR**:

 **Title convention:** `[<TICKET-ID>] <short description>` — use a 5–8 word description. Examples: `[PROJ-123] add PDF content extraction`, `[PROJ-456] handle null resolver response`.

 **Base branch:** Use the resolved branch from step 5 (usually `PR_BASE_BRANCH` from preflight). Replace `<BASE>` below.

 Then run:

 ```bash
 git push -u origin HEAD

 gh pr create \
 --base <BASE> \
 --title "[<TICKET-ID>] <short description>" \
 --body "$(cat <<'EOF'
 <generated body from template above>
 EOF
 )"
 ```

8. **Return the PR URL** to the user.

9. **Run code review and post as PR comments** — After the PR is created:
 - Invoke the `code-reviewer` skill (or perform a review of the PR diff) to generate review feedback.
 - **Post the review on the PR**: use `gh pr comment --body "<review content>"` to add the generated comments as one or more PR comments. Post a single summary comment, or multiple comments (e.g. one per file or finding) as appropriate.
 - This gives immediate, automated code feedback for early review.


## Rules

- When multiple git roots exist, run **pr-multi-repo-scan** before preflight; include repos with unpushed commits **or** uncommitted changes, and require explicit include/reject decisions before proceeding
- Every PR title and body **must** include the JIRA ticket ID
- The PR body is **reviewer-facing only**: no angle-bracket placeholders, no skill instructions, no reminders such as “please paste or adjust…”, and no JIRA workflow meta-commentary in Ticket Summary or Notes
- Do **not** add “Made with Cursor”, “Created with Cursor”, or any editor/tool branding or footer to the PR title or body
- Never force-push to `main` or `develop`
- Always ensure the branch is pushed before creating the PR
- If there are uncommitted changes, list them and **ask** whether the user wants to **commit and push, then create the PR**; only commit after they confirm; if they refuse, skip that repo
- Keep the summary concise — no more than 4 bullet points
- If no JIRA ticket can be found, ask the user — do not create a PR without one
- If DB migrations are detected, always include a Deployment Notes section
- If Terraform changes are detected, flag for infrastructure review
