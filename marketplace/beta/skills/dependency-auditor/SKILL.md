---
name: dependency-auditor
description: Audit dependencies for vulnerabilities, outdated versions, and cross-service version drift. Use when the user asks to check dependencies, audit packages, find vulnerabilities, update dependencies, or check for version drift.
---

# Dependency Auditor

Scans service dependencies for known vulnerabilities, severely outdated versions, and version inconsistencies across the microservices platform.

## Prerequisites

- Access to the repository or repositories to audit
- For Python: `pip` or `pip-audit` installed
- For Node.js: `npm` installed
- For Ruby: `bundler` installed

## Scripts

**audit-deps.sh** — Runs vulnerability scans and version checks for detected dependency files.

```bash
bash <skill-path>/scripts/audit-deps.sh [path-to-repo]
```

## Workflow

1. **Detect dependency files** in the current repo:
 ```bash
 find . -maxdepth 3 \( -name "requirements.txt" -o -name "requirements*.txt" -o -name "Pipfile" -o -name "pyproject.toml" -o -name "package.json" -o -name "package-lock.json" -o -name "Gemfile" -o -name "Gemfile.lock" \) -not -path "*/node_modules/*" -not -path "*/.git/*"
 ```

2. **Run the audit script**:
 ```bash
 bash <skill-path>/scripts/audit-deps.sh
 ```

3. **Audit by ecosystem**:

 ### Python (`requirements.txt`, `Pipfile`, `pyproject.toml`)

 Check for vulnerabilities:
 ```bash
 pip-audit -r requirements.txt 2>&1 || pip install pip-audit && pip-audit -r requirements.txt
 ```

 Check for outdated packages:
 ```bash
 pip list --outdated --format=json 2>/dev/null | python3 -c "
 import json, sys
 for p in json.load(sys.stdin):
 print(f\"{p['name']}: {p['version']} → {p['latest_version']}\")
 "
 ```

 Check for unpinned dependencies:
 - Flag any line in `requirements.txt` without `==` version pinning
 - Flag `>=` with no upper bound

 ### Node.js (`package.json`)

 Check for vulnerabilities:
 ```bash
 npm audit --json 2>/dev/null | python3 -c "
 import json, sys
 data = json.load(sys.stdin)
 for vuln_id, vuln in data.get('vulnerabilities', {}).items():
 print(f\"[{vuln['severity'].upper()}] {vuln_id}: {vuln.get('title', 'N/A')}\")
 "
 ```

 Check for outdated packages:
 ```bash
 npm outdated --json 2>/dev/null
 ```

 ### Ruby (`Gemfile`)

 Check for vulnerabilities:
 ```bash
 bundle audit check 2>&1 || gem install bundler-audit && bundle audit check
 ```

 Check for outdated gems:
 ```bash
 bundle outdated 2>/dev/null
 ```

4. **Categorize findings** by severity:

 | Severity | Criteria | Action |
 |----------|----------|--------|
 | CRITICAL | Known exploitable CVE, actively exploited | Upgrade immediately |
 | HIGH | Known CVE with public exploit | Upgrade within sprint |
 | MEDIUM | Known CVE, no public exploit | Plan upgrade |
 | LOW | Outdated (2+ major versions behind) | Track for upgrade |
 | INFO | Minor version behind, no CVE | Optional upgrade |

5. **Cross-service version drift analysis** (when auditing multiple repos):

 If the user asks to audit across services, scan your multi-repo workspace:
 ```bash
 for dir in ~/src/service-* ~/src/api ~/src/data-pipeline; do
 if [ -f "$dir/requirements.txt" ]; then
 echo "=== $(basename $dir) ==="
 cat "$dir/requirements.txt"
 fi
 done
 ```

 Then compare versions of shared dependencies:
 - `boto3` / `botocore` — should be consistent across services
 - `fastapi` / `uvicorn` — should be on the same major version
 - `pydantic` — v1 vs v2 is a breaking change
 - `sqlalchemy` — v1 vs v2 is a breaking change
 - `redis` — should be consistent

 Report any drift:
 ```markdown
 | Package | ingestion-api | metadata-api | recommendation-api | analytics-edge |
 |---------|-----------|---------|-------------|-----------|
 | boto3 | 1.28.0 | 1.34.2 | 1.28.0 | 1.34.2 |
 | fastapi | 0.104.1 | 0.109.0 | 0.104.1 | 0.109.0 |
 ```

6. **Check for problematic patterns**:
 - Dependencies installed from git URLs (fragile, not reproducible)
 - `*` version ranges in `package.json`
 - Missing lock files (`package-lock.json`, `Gemfile.lock`, `Pipfile.lock`)
 - Dev dependencies in production requirements
 - Duplicate packages (same package, different names)

7. **Generate the audit report**:

 ```markdown
 ## Dependency Audit Report

 **Service**: <name>
 **Date**: <today>
 **Files Scanned**: <list>

 ### Vulnerabilities
 | Severity | Package | Version | CVE | Fix Version |
 |----------|---------|---------|-----|-------------|
 | CRITICAL | <pkg> | <ver> | <cve> | <fix-ver> |

 ### Outdated Dependencies
 | Package | Current | Latest | Behind By |
 |---------|---------|--------|-----------|
 | <pkg> | <cur> | <lat> | <N> major |

 ### Version Drift (cross-service)
 <drift table if applicable>

 ### Recommendations
 1. <prioritized upgrade recommendations>
 ```

8. **Suggest upgrade commands** for confirmed upgrades:

 Python:
 ```bash
 pip install <package>==<new-version>
 pip freeze > requirements.txt
 ```

 Node.js:
 ```bash
 npm install <package>@<new-version>
 ```

 Ruby:
 ```bash
 bundle update <gem>
 ```

## Rules

- NEVER auto-upgrade dependencies without user confirmation
- Always show the full impact of an upgrade before proceeding
- Major version upgrades need extra caution — flag breaking changes
- For `pydantic` v1→v2, `sqlalchemy` v1→v2: these are platform-wide migrations, not per-service upgrades. Warn the user.
- When reporting CVEs, include the CVE ID and a brief description
- Differentiate between dev and production dependencies
- If `pip-audit` or `bundle audit` isn't installed, install it first then run
- Cross-service drift analysis requires access to multiple repos — confirm with the user
