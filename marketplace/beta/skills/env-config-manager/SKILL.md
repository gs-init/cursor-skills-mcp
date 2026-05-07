---
name: env-config-manager
description: Validate environment variable configurations across internal services. Use when the user asks to check env vars, compare environments, find missing config, validate .env files, or debug a service that won't start due to config issues.
---

# Env Config Manager

Validates `.env` files against `.env.example`, detects missing variables across environments, and generates environment diff reports for internal services.

## Prerequisites

- Access to the repository or repositories to validate
- `.env.example` or equivalent config reference file in the repo

## Scripts

**validate-env.sh** — Compares `.env` against `.env.example` and flags missing/extra variables.

```bash
bash <skill-path>/scripts/validate-env.sh [path-to-repo]
```

## Workflow

1. **Locate config files** in the current repo:
 ```bash
 find . -maxdepth 3 \( -name ".env" -o -name ".env.*" -o -name ".env.example" -o -name ".env.sample" -o -name "docker-compose*.yml" \) -not -path "*/.git/*" -not -path "*/node_modules/*"
 ```

2. **Run the validation script**:
 ```bash
 bash <skill-path>/scripts/validate-env.sh
 ```

3. **Compare .env against .env.example**:
 - Extract variable names from both files (strip values, comments, empty lines)
 - Report variables in `.env.example` but missing from `.env` (will cause runtime failures)
 - Report variables in `.env` but not in `.env.example` (undocumented config)
 - Check for empty values on required variables

4. **Check docker-compose.yml** for environment references:
 - Extract all `${VAR}` and `$VAR` references
 - Cross-reference against `.env` and `.env.example`
 - Flag any referenced variable not defined in either file

5. **Detect sensitive values** that should NOT be committed:
 - Variables matching patterns: `*_KEY`, `*_SECRET`, `*_TOKEN`, `*_PASSWORD`, `*_CREDENTIALS`
 - Flag if `.env` is not in `.gitignore`
 - Flag if any `.env` files (not `.env.example`) are tracked by git

6. **Cross-service comparison** (when auditing multiple repos):
 Scan your services for shared config patterns:
 ```bash
 for dir in ~/src/service-* ~/src/api ~/src/frontend; do
 if [ -f "$dir/.env.example" ]; then
 echo "=== $(basename $dir) ==="
 grep -v "^#" "$dir/.env.example" | grep -v "^$" | cut -d= -f1 | sort
 fi
 done
 ```

 Report shared variables with inconsistent naming:
 - `DB_HOST` vs `DATABASE_HOST` vs `POSTGRES_HOST`
 - `REDIS_URL` vs `REDIS_HOST`+`REDIS_PORT`
 - `AWS_REGION` vs `AWS_DEFAULT_REGION`

7. **Generate config documentation**:
 ```markdown
 ## Environment Variables — <service-name>

 | Variable | Required | Default | Description |
 |----------|----------|---------|-------------|
 | <VAR> | Yes/No | <val> | <inferred> |
 ```

8. **Present findings** organized as:
 - **CRITICAL**: Missing required variables (service will fail to start)
 - **WARNING**: Undocumented variables, naming inconsistencies
 - **INFO**: Suggestions for standardization

## Rules

- NEVER display actual secret values — only show variable names
- NEVER commit `.env` files — only `.env.example` with placeholder values
- If `.env` contains what looks like real credentials, warn the user immediately
- When generating `.env.example`, use placeholder values like `your-api-key-here`, `changeme`, `localhost`
- Cross-service comparison requires access to multiple repos — confirm with the user first
