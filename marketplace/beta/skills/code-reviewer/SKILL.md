---
name: code-reviewer
description: Perform thorough code reviews across your multi-stack codebase. Use when the user asks to review code, review a PR, check code quality, audit changes, or look for issues in a diff.
---

# Code Reviewer

Performs structured code reviews across polyglot codebases — Python/FastAPI, Ruby/Rails, Node.js, React, and Terraform. Knows stack-specific anti-patterns and team conventions.

## Prerequisites

- `gh` CLI installed and authenticated (for PR reviews)
- Access to the repository being reviewed

## Workflow

1. **Gather the changes to review**:

 If reviewing a PR:
 ```bash
 gh pr diff <pr-number>
 gh pr view <pr-number> --json title,body,files
 ```

 If reviewing local changes:
 ```bash
 git diff develop...HEAD
 git diff develop...HEAD --stat
 ```

 If reviewing specific files, read them directly.

2. **Identify the tech stack** from file extensions and paths:
 - `.py` → Python/FastAPI checks
 - `.rb`, `Gemfile` → Ruby/Rails checks
 - `.js`, `.jsx`, `.ts`, `.tsx` → Node.js/React checks
 - `.tf` → Terraform checks
 - `Dockerfile` → Docker checks
 - `.yml`, `.yaml` in CI paths → Pipeline checks

3. **Run the universal checks** (all stacks):

 ### Security
 - [ ] No hardcoded secrets, API keys, passwords, tokens
 - [ ] No SQL injection vectors (raw string interpolation in queries)
 - [ ] No XSS vectors (unescaped user input in HTML/templates)
 - [ ] No path traversal vulnerabilities
 - [ ] Proper input validation on user-facing endpoints
 - [ ] Sensitive data not logged

 ### Code Quality
 - [ ] No dead code or commented-out code blocks
 - [ ] Functions/methods are reasonably sized (< ~50 lines)
 - [ ] Error handling is present and meaningful (not bare `except:`)
 - [ ] No TODO/FIXME/HACK without a tracked issue reference
 - [ ] Variable/function names are descriptive
 - [ ] No duplicated logic that should be extracted

 ### Testing
 - [ ] New code has corresponding tests
 - [ ] Edge cases are covered (null, empty, boundary values)
 - [ ] Tests are deterministic (no time-dependent or order-dependent tests)
 - [ ] No tests that test implementation details instead of behavior

4. **Run stack-specific checks**:

 ### Python / FastAPI (`service-*`, `llm-gateway`, `warehouse-sync`, `event-processor`)
 - [ ] Async endpoints use `async def`, not `def` (blocks the event loop)
 - [ ] `await` is not missing on async calls
 - [ ] Pydantic models used for request/response validation
 - [ ] No bare `except Exception` — catch specific exceptions
 - [ ] Database connections/sessions are properly closed (context managers)
 - [ ] No synchronous I/O in async code paths (use `aiohttp` not `requests`)
 - [ ] Type hints present on function signatures
 - [ ] No mutable default arguments
 - [ ] f-strings or `.format()` used instead of `%` formatting

 ### Ruby / Rails (`catalog-api`)
 - [ ] No N+1 queries — check for `.includes()` / `.eager_load()` on associations
 - [ ] Strong parameters used in controllers (`params.require().permit()`)
 - [ ] No `find_by_sql` with string interpolation
 - [ ] Migrations are reversible (`change` method or `up`/`down` pair)
 - [ ] Scopes and validations in models, not controllers
 - [ ] No business logic in views/templates
 - [ ] ActiveRecord callbacks used sparingly — prefer service objects

 ### Node.js / React (`graphql-gateway`, `media-service`, `web-frontend`, `proxy`)
 - [ ] Promises are properly handled (no unhandled rejections)
 - [ ] `async/await` used consistently (not mixing with `.then()`)
 - [ ] React hooks follow rules of hooks (no conditional hooks)
 - [ ] No unnecessary re-renders (missing `useMemo`, `useCallback`, `React.memo`)
 - [ ] GraphQL resolvers handle errors gracefully (for `graphql-gateway`)
 - [ ] No `any` type in TypeScript files — use proper typing
 - [ ] Dependencies checked for known vulnerabilities

 ### Terraform
 - [ ] No hardcoded values — use variables with descriptions
 - [ ] Resources have appropriate tags (Name, Environment, Service, Team)
 - [ ] IAM policies follow least privilege
 - [ ] Security groups are not overly permissive (no `0.0.0.0/0` ingress on non-public ports)
 - [ ] State-sensitive resources have `lifecycle { prevent_destroy = true }`
 - [ ] Modules are versioned

5. **Assess overall risk**:
 - **Low**: Style changes, docs, test additions, internal refactors
 - **Medium**: New features with tests, dependency updates (patch/minor)
 - **High**: DB migrations, API changes, auth changes, dependency updates (major)
 - **Critical**: Infrastructure changes, security-related code, data pipeline modifications

6. **Format the review** — Present findings organized by severity:

 ```markdown
 ## Code Review Summary

 **Risk Level**: Low / Medium / High / Critical
 **Files Changed**: <count>
 **Stack(s)**: <detected stacks>

 ### Critical Issues (must fix)
 - **[file:line]** <description>

 ### Suggestions (should fix)
 - **[file:line]** <description>

 ### Nits (nice to have)
 - **[file:line]** <description>

 ### Positive Notes
 - <things done well>
 ```

7. **If reviewing a PR**, optionally submit the review:
 ```bash
 gh pr review <pr-number> --comment --body "<review>"
 ```
 Ask the user before submitting.

## Rules

- Be constructive — pair every criticism with a suggestion
- Focus on correctness and security first, style second
- Don't nitpick formatting if a linter/formatter is configured
- Always note positive aspects — good code deserves recognition
- If you're unsure about a pattern, say so rather than giving bad advice
- Never approve a PR with critical or security issues
- For large diffs (>500 lines), focus on the most impactful files first
- Always consider the blast radius of changes (what could break downstream)
- Check if tests exist and are meaningful — passing tests that don't assert anything are worse than no tests
