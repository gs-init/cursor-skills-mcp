---
name: docker-hardener
description: Audit and harden Dockerfiles for security, performance, and best practices. Use when the user asks to review a Dockerfile, harden a Docker image, optimize a Docker build, or improve container security.
---

# Docker Hardener

Audits Dockerfiles for security vulnerabilities, performance issues, and best-practice violations. Applies fixes tailored to your organization's EKS deployment patterns.

## Prerequisites

- A Dockerfile in the current repo or a path provided by the user
- Docker installed for build verification (optional)

## Scripts

**scan-dockerfile.sh** — Static analysis of a Dockerfile for common issues.

```bash
bash <skill-path>/scripts/scan-dockerfile.sh [path/to/Dockerfile]
```

## Workflow

1. **Locate the Dockerfile**:
 - Check the current directory for `Dockerfile`
 - If multiple exist (e.g., `Dockerfile`, `Dockerfile.dev`), ask which to review
 - Read the full Dockerfile content

2. **Run the scan script**:
 ```bash
 bash <skill-path>/scripts/scan-dockerfile.sh <path>
 ```

3. **Analyze for security issues** — Check each category:

 ### Critical Security
 | Issue | What to Look For | Fix |
 |-------|-----------------|-----|
 | Running as root | No `USER` directive | Add `RUN addgroup -S app && adduser -S app -G app` + `USER app` |
 | Secrets in image | `COPY .env`, `ARG PASSWORD`, hardcoded creds | Use runtime env vars or secrets management |
 | Unpinned base image | `FROM python:3.11` (no digest/exact tag) | Pin to specific tag: `FROM python:3.11.7-slim` |
 | Unnecessary privileges | `--privileged`, `SYS_ADMIN` capabilities | Remove or use minimal capabilities |
 | SUID/SGID binaries | No cleanup of setuid binaries | `RUN find / -perm /6000 -type f -exec chmod a-s {} + 2>/dev/null || true` |

 ### Build Optimization
 | Issue | What to Look For | Fix |
 |-------|-----------------|-----|
 | No multi-stage build | Single `FROM` with build tools in final image | Split into builder + runtime stages |
 | Fat base image | `FROM python:3.11` (not slim/alpine) | Use `python:3.11-slim` or `python:3.11-alpine` |
 | Poor layer caching | `COPY . .` before `pip install` | Copy dependency files first, install, then copy code |
 | No .dockerignore | Missing `.dockerignore` file | Create one excluding `.git`, `node_modules`, `__pycache__`, `*.pyc`, `.env` |
 | Unnecessary packages | `apt-get install` without cleanup | Add `--no-install-recommends` and `rm -rf /var/lib/apt/lists/*` |

 ### Runtime Hardening
 | Issue | What to Look For | Fix |
 |-------|-----------------|-----|
 | No health check | Missing `HEALTHCHECK` instruction | Add `HEALTHCHECK CMD curl -f http://localhost:8000/health \|\| exit 1` |
 | No resource hints | Missing memory/CPU hints | Document expected limits for K8s resource requests |
 | Writable filesystem | No `--read-only` consideration | Mark non-essential paths as read-only |
 | Missing signal handling | No `STOPSIGNAL` or `tini` | Add `STOPSIGNAL SIGTERM` or use `tini` as init |

4. **Generate a findings report** categorized by severity:
 - **CRITICAL** — Must fix (security vulnerabilities)
 - **HIGH** — Should fix (significant risk or bloat)
 - **MEDIUM** — Recommended (optimization, best practices)
 - **LOW** — Nice to have (style, minor improvements)

5. **Apply fixes** — For each finding, propose the specific change. Apply them using the edit tools after user confirmation.

6. **Team-specific checks**:
 - Health check path should match the service's actual health endpoint (`/health` for FastAPI, varies for others)
 - Port should match service convention (`8000` for FastAPI, `3000` for Node.js, `3000` for Rails)
 - Base images should align with what's used across the platform for consistency
 - Labels should include `maintainer`, `version`, and `service` for EKS observability
 - Ensure compatibility with ECR push workflow

7. **Verify .dockerignore** — Check or create a `.dockerignore` with at minimum:
 ```
 .git
 .gitignore
 .env
 .env.*
 __pycache__
 *.pyc
 node_modules
 .pytest_cache
 .mypy_cache
 .coverage
 htmlcov
 *.egg-info
 dist
 build
 .terraform
 *.tfstate*
 ```

8. **Verify the build** (if Docker is available):
 ```bash
 docker build -t <service>:hardened-test .
 ```
 Report any build failures and fix them.

9. **Present summary** — Show before/after comparison:
 - Number of issues found by severity
 - Estimated image size reduction
 - Security improvements made
 - Any manual follow-up items

## Hardened Dockerfile Template (FastAPI)

Reference template for FastAPI services:

```dockerfile
FROM python:3.11-slim AS builder

WORKDIR /build
COPY requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

FROM python:3.11-slim

RUN groupadd -r app && useradd -r -g app -d /app -s /sbin/nologin app

COPY --from=builder /install /usr/local
WORKDIR /app
COPY --chown=app:app . .

USER app

EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
 CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://localhost:8000/health')"]

STOPSIGNAL SIGTERM

CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
```

## Rules

- NEVER remove functionality — hardening should not break the build or runtime
- Always verify the build succeeds after applying changes
- Present all findings before making changes — let the user prioritize
- If a base image change is suggested, warn about potential compatibility issues
- Don't blindly switch to Alpine — glibc vs musl can break Python packages
- Keep the `.dockerignore` suggestions additive — don't remove existing entries
- Flag but don't auto-fix secrets in images — the user needs to handle credential management
