# AWS API MCP Server

Execute and explore AWS CLI commands from your coding agent. Supports all AWS services.

## Prerequisites

- [uv](https://docs.astral.sh/uv/) (`brew install uv`)
- AWS credentials configured (`~/.aws/credentials` or `aws sso login`)

## What it does

- Executes any AWS CLI command with validation and error handling
- Suggests AWS CLI commands from natural language queries
- Covers all AWS services including those released after the model's knowledge cutoff
- Read-only mode available via `READ_OPERATIONS_ONLY=true` env var

## Configuration

Optional env vars you can add to your MCP JSON after installing:

| Variable | Default | Description |
|----------|---------|-------------|
| `AWS_REGION` | `us-east-1` | Default AWS region |
| `AWS_API_MCP_PROFILE_NAME` | `default` | AWS profile to use |
| `READ_OPERATIONS_ONLY` | `false` | Restrict to read-only operations |

## Multiple AWS accounts

You can add one instance per AWS profile to work across multiple accounts. After running `mcp-install aws-api`, manually add extra entries to your MCP JSON for each profile:

```json
{
 "mcpServers": {
 "aws-dev": {
 "command": "uvx",
 "args": ["awslabs.aws-api-mcp-server@latest"],
 "env": {
 "AWS_API_MCP_PROFILE_NAME": "dev-super",
 "AWS_REGION": "ca-central-1"
 }
 },
 "aws-stg": {
 "command": "uvx",
 "args": ["awslabs.aws-api-mcp-server@latest"],
 "env": {
 "AWS_API_MCP_PROFILE_NAME": "stg-super",
 "AWS_REGION": "ca-central-1"
 }
 },
 "aws-prd": {
 "command": "uvx",
 "args": ["awslabs.aws-api-mcp-server@latest"],
 "env": {
 "AWS_API_MCP_PROFILE_NAME": "prd-super",
 "AWS_REGION": "ca-central-1"
 }
 }
 }
}
```

Each entry gets its own name (e.g. `aws-dev`, `aws-stg`, `aws-prd`) and points to a different AWS profile via `AWS_API_MCP_PROFILE_NAME`. The agent can then target the right account when you say things like "list EC2 instances in dev" or "check CloudWatch alarms in production".

Make sure you've run `aws sso login --profile <profile>` for each profile before starting your agent session.

## Typical usage

Covers common AWS operations. Ask the agent to list EKS clusters, check CloudWatch alarms, inspect S3 buckets, describe RDS instances, review IAM policies, and more.
