# Cypress Cloud MCP Server

Access Cypress Cloud test results, flaky test detection, and failure details directly from Cursor.

## Prerequisites

- A [Cypress Cloud](https://cloud.cypress.io/) account with MCP integration enabled by an org admin
- A personal access token (PAT) generated from your [Cypress Cloud profile](https://cloud.cypress.io/profile)

## What it does

- Query test run statuses and summaries
- Identify flaky tests across runs
- Retrieve failure details including stack traces and Test Replay links
- Scoped to your user permissions — the agent only sees projects you have access to

## Authentication

1. Sign in to [Cypress Cloud](https://cloud.cypress.io/)
2. Go to your profile → **MCP personal access token** → **Generate token**
3. Copy the token (shown only once)
4. Add it to ``~/.config/ai-apparatus/credentials.yml``:

```yaml
cypress_pat: "cyp_xxxxxxxxxxxxxxxx"
```

The install script injects the token into `~/.cursor/mcp.json` automatically.

## Rate limits

100 tool requests per hour on all plans (including free Starter).

## Typical usage

Ask the agent to check CI run status, triage test failures, or audit flaky tests across your Cypress test suites without leaving the editor.
