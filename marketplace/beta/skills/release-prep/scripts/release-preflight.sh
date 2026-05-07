#!/usr/bin/env bash
set -euo pipefail

BASE_TAG="${1:-}"
REPO_NAME=$(basename "$(git rev-parse --show-toplevel 2>/dev/null)" 2>/dev/null || basename "$(pwd)")

if [[ -z "$BASE_TAG" ]]; then
 BASE_TAG=$(git describe --tags --abbrev=0 2>/dev/null || true)
fi

echo "=========================================="
echo " Release Pre-flight: $REPO_NAME"
echo " Base: ${BASE_TAG:-<no previous tag>}"
echo " Time: $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
echo "=========================================="

if [[ -z "$BASE_TAG" ]]; then
 echo ""
 echo "WARNING: No previous tags found."
 echo "Using the initial commit as the base."
 BASE_REF=$(git rev-list --max-parents=0 HEAD 2>/dev/null | head -1)
else
 BASE_REF="$BASE_TAG"
fi

echo ""
echo "--- Commits Since Last Release ---"
COMMIT_COUNT=$(git rev-list --count "$BASE_REF"..HEAD 2>/dev/null || echo "0")
echo "Total commits: $COMMIT_COUNT"
echo ""
git log --oneline "$BASE_REF"..HEAD 2>/dev/null || echo "No commits found"

echo ""
echo "--- Change Summary ---"
git diff "$BASE_REF"..HEAD --stat 2>/dev/null || echo "No diff available"

echo ""
echo "--- Commit Categories ---"
echo "Features: $(git log --oneline "$BASE_REF"..HEAD 2>/dev/null | grep -ciE "^[a-f0-9]+ feat" || echo 0)"
echo "Fixes: $(git log --oneline "$BASE_REF"..HEAD 2>/dev/null | grep -ciE "^[a-f0-9]+ fix" || echo 0)"
echo "Refactors: $(git log --oneline "$BASE_REF"..HEAD 2>/dev/null | grep -ciE "^[a-f0-9]+ refactor" || echo 0)"
echo "Chores: $(git log --oneline "$BASE_REF"..HEAD 2>/dev/null | grep -ciE "^[a-f0-9]+ chore" || echo 0)"
echo "Other: $(git log --oneline "$BASE_REF"..HEAD 2>/dev/null | grep -cviE "^[a-f0-9]+ (feat|fix|refactor|chore|docs|test)" || echo 0)"

echo ""
echo "--- Risk Detection ---"

RISKS=0

echo -n "DB Migrations: "
MIGRATIONS=$(git diff --name-only "$BASE_REF"..HEAD 2>/dev/null | grep -cE "(db/migrate|alembic/versions|migrations/versions)" || true)
if [[ "$MIGRATIONS" -gt 0 ]]; then
 echo "FOUND ($MIGRATIONS files)"
 git diff --name-only "$BASE_REF"..HEAD 2>/dev/null | grep -E "(db/migrate|alembic/versions|migrations/versions)" | sed 's/^/ /'
 RISKS=$((RISKS + 1))
else
 echo "None"
fi

echo -n "Env Var Changes: "
ENV_CHANGES=$(git diff --name-only "$BASE_REF"..HEAD 2>/dev/null | grep -cE "(\.env\.example|\.env\.sample|docker-compose)" || true)
if [[ "$ENV_CHANGES" -gt 0 ]]; then
 echo "FOUND ($ENV_CHANGES files)"
 git diff --name-only "$BASE_REF"..HEAD 2>/dev/null | grep -E "(\.env\.example|\.env\.sample|docker-compose)" | sed 's/^/ /'
 RISKS=$((RISKS + 1))
else
 echo "None"
fi

echo -n "Dockerfile Changes: "
DOCKER_CHANGES=$(git diff --name-only "$BASE_REF"..HEAD 2>/dev/null | grep -cE "Dockerfile" || true)
if [[ "$DOCKER_CHANGES" -gt 0 ]]; then
 echo "FOUND ($DOCKER_CHANGES files)"
 RISKS=$((RISKS + 1))
else
 echo "None"
fi

echo -n "Terraform Changes: "
TF_CHANGES=$(git diff --name-only "$BASE_REF"..HEAD 2>/dev/null | grep -cE "\.tf$" || true)
if [[ "$TF_CHANGES" -gt 0 ]]; then
 echo "FOUND ($TF_CHANGES files)"
 RISKS=$((RISKS + 1))
else
 echo "None"
fi

echo -n "Dependency Changes: "
DEP_CHANGES=$(git diff --name-only "$BASE_REF"..HEAD 2>/dev/null | grep -cE "(requirements.*\.txt|package\.json|Gemfile)" || true)
if [[ "$DEP_CHANGES" -gt 0 ]]; then
 echo "FOUND ($DEP_CHANGES files)"
 git diff --name-only "$BASE_REF"..HEAD 2>/dev/null | grep -E "(requirements.*\.txt|package\.json|Gemfile)" | sed 's/^/ /'
 RISKS=$((RISKS + 1))
else
 echo "None"
fi

echo ""
echo "--- Issue keys (Jira-style) ---"
git log --oneline "$BASE_REF"..HEAD 2>/dev/null | grep -oE "[A-Z]{2,10}-[0-9]+" | sort -u || echo "No issue keys found in commit messages"

echo ""
echo "=========================================="
if [[ "$RISKS" -gt 0 ]]; then
 echo " RISKS DETECTED: $RISKS categories flagged"
 echo " Review carefully before releasing."
else
 echo " No risky changes detected."
fi
echo "=========================================="
