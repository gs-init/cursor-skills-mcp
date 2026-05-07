---
name: secret-scanner
description: Deep scan repositories for leaked secrets, API keys, tokens, and credentials. Use when the user asks to scan for secrets, check for leaked credentials, audit security, find hardcoded passwords, or verify no secrets are committed.
---

# Secret Scanner

Deep scans repositories for leaked secrets, API keys, tokens, and credentials — including git history. Covers common cloud provider patterns, third-party service keys, and internal credentials.

## Prerequisites

- Git repository access
- `git` CLI for history scanning

## Scripts

**scan-secrets.sh** — Scans current files and git history for secret patterns.

```bash
bash <skill-path>/scripts/scan-secrets.sh [path] [--history]
```

## Workflow

1. **Determine scan scope**:
 - Current files only (fast, catches current state)
 - Git history (slower, catches previously committed secrets)
 - Ask the user which scope they want

2. **Scan current files** for secret patterns:

 ```bash
 # High-confidence patterns
 grep -rn --include="*.py" --include="*.js" --include="*.ts" --include="*.rb" \
 --include="*.yaml" --include="*.yml" --include="*.json" --include="*.env" \
 --include="*.tf" --include="*.tfvars" --include="*.sh" \
 -E "(AKIA[A-Z0-9]{16}|aws_secret_access_key|sk-[a-zA-Z0-9]{48}|ghp_[a-zA-Z0-9]{36}|glpat-[a-zA-Z0-9\-]{20}|xox[bporas]-[a-zA-Z0-9-]+)" \
 . 2>/dev/null | grep -v node_modules | grep -v .git
 ```

3. **Check for secret patterns** by category:

 ### AWS Credentials
 | Pattern | Regex | Severity |
 |---------|-------|----------|
 | Access Key ID | `AKIA[A-Z0-9]{16}` | CRITICAL |
 | Secret Access Key | `[a-zA-Z0-9/+=]{40}` near `secret` | CRITICAL |
 | Session Token | `FwoG...` long base64 | CRITICAL |

 ### API Keys & Tokens
 | Pattern | Regex | Severity |
 |---------|-------|----------|
 | OpenAI API Key | `sk-[a-zA-Z0-9]{48}` | CRITICAL |
 | GitHub PAT | `ghp_[a-zA-Z0-9]{36}` | CRITICAL |
 | GitLab PAT | `glpat-[a-zA-Z0-9\-]{20,}` | CRITICAL |
 | Slack Token | `xox[bporas]-[a-zA-Z0-9-]+` | HIGH |
 | Stripe Key | `sk_live_[a-zA-Z0-9]{24,}` | CRITICAL |
 | SendGrid | `SG\.[a-zA-Z0-9\-]{22}\.[a-zA-Z0-9\-]{43}` | HIGH |
 | Twilio | `SK[a-f0-9]{32}` | HIGH |

 ### Certificates & Private Keys
 | Pattern | Regex | Severity |
 |---------|-------|----------|
 | RSA Private Key | `-----BEGIN RSA PRIVATE KEY-----` | CRITICAL |
 | Generic Private Key | `-----BEGIN PRIVATE KEY-----` | CRITICAL |
 | Certificate | `-----BEGIN CERTIFICATE-----` | MEDIUM |

 ### Database & Service URLs
 | Pattern | Regex | Severity |
 |---------|-------|----------|
 | Connection string with password | `://[^:]+:[^@]+@` | HIGH |
 | PostgreSQL URL | `postgres://.*:.*@` | HIGH |
 | Redis URL with password | `redis://:[^@]+@` | HIGH |
 | MongoDB URL | `mongodb(\+srv)?://[^:]+:[^@]+@` | HIGH |

 ### Generic Secrets
 | Pattern | Context | Severity |
 |---------|---------|----------|
 | `password\s*=\s*["'][^"']+` | Hardcoded password | HIGH |
 | `secret\s*=\s*["'][^"']+` | Hardcoded secret | HIGH |
 | `token\s*=\s*["'][^"']+` | Hardcoded token (check if placeholder) | MEDIUM |
 | High-entropy strings (>4.5 Shannon entropy, >20 chars) | Possible secret | LOW |

4. **Scan git history** (if requested):
 ```bash
 # Check all commits for secret patterns
 git log --all --diff-filter=A --name-only --pretty=format:"%H %s" | head -500

 # Search git history for specific patterns
 git log -p --all -S "AKIA" -- '*.py' '*.js' '*.yaml' '*.env' | head -200
 git log -p --all -S "sk-" -- '*.py' '*.js' '*.yaml' '*.env' | head -200
 git log -p --all -S "BEGIN RSA PRIVATE KEY" | head -200
 ```

5. **Check .gitignore** for proper exclusions:
 - [ ] `.env` is gitignored (not `.env.example`)
 - [ ] `*.pem`, `*.key`, `*.p12` are gitignored
 - [ ] `credentials.json`, `service-account.json` are gitignored
 - [ ] `*.tfvars` with secrets are gitignored
 - [ ] `.aws/` directory is gitignored

6. **Check for secrets in Docker/CI**:
 - [ ] No `COPY .env` in Dockerfile
 - [ ] No secrets in `docker-compose.yml` (use env_file or external secrets)
 - [ ] No hardcoded secrets in CI pipeline configs
 - [ ] Build args don't contain secrets (`ARG SECRET_KEY` is visible in image layers)

7. **Reduce false positives**:
 - Skip files in `test/`, `spec/`, `__tests__/` that use obvious test values
 - Skip `.env.example` files with placeholder values (`changeme`, `your-key-here`, `xxx`)
 - Skip documentation and README files
 - Check if the "secret" is actually an environment variable reference (`${VAR}`, `os.environ`)

8. **Generate the scan report**:

 ```markdown
 ## Secret Scan Report

 **Repository**: <name>
 **Scan Scope**: Current files / Including git history
 **Date**: <today>

 ### Findings

 | # | Severity | Type | File | Line | Status |
 |---|----------|------|------|------|--------|
 | 1 | CRITICAL | AWS Access Key | <file> | <line> | Active / Rotated? |

 ### .gitignore Audit
 - <findings>

 ### Remediation Steps
 1. **Rotate** all exposed credentials immediately
 2. **Remove** from git history: `git filter-branch` or BFG Repo-Cleaner
 3. **Add** to .gitignore to prevent future commits
 4. **Move** to AWS Secrets Manager or SSM Parameter Store

 ### Prevention Recommendations
 - Install pre-commit hook for secret detection
 - Use environment variables or AWS Secrets Manager
 - Never commit .env files
 ```

9. **Suggest remediation** for each finding:
 - Rotate the credential immediately (it must be assumed compromised)
 - Remove from git history using BFG Repo-Cleaner
 - Move to a secret management solution

## Rules

- NEVER display actual secret values in the report — mask them (e.g., `AKIA****XXXX`)
- CRITICAL findings require immediate action — the secret should be rotated NOW
- Secrets in git history are just as dangerous as secrets in current files
- False positives are expected — verify before recommending rotation
- Test/example values (`changeme`, `test123`, `your-key-here`) are not secrets
- If a CRITICAL secret is found, recommend rotating it before doing anything else
- Pre-commit hooks are the best prevention — always recommend installing one
