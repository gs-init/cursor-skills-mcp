#!/usr/bin/env bash
set -euo pipefail

# Pre-flight checks before creating a PR.
# Validates branch, remote, uncommitted changes, and gh CLI.
# Exit code 0 = ready, non-zero = blocked with reason printed.

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

pass() { echo -e " ${GREEN}✓${NC} $1"; }
fail() { echo -e " ${RED}✗${NC} $1"; ERRORS=$((ERRORS + 1)); }
warn() { echo -e " ${YELLOW}!${NC} $1"; }

ERRORS=0

echo "PR Pre-flight Check"
echo "==================="
echo ""

# ── Git repo ─────────────────────────────────────────────────────────────────

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
 fail "Not inside a git repository"
 exit 1
fi
pass "Inside a git repository"

# ── Branch ───────────────────────────────────────────────────────────────────

BRANCH=$(git branch --show-current)
if [ -z "$BRANCH" ]; then
 fail "Detached HEAD — checkout a branch first"
elif [ "$BRANCH" = "main" ] || [ "$BRANCH" = "master" ] || [ "$BRANCH" = "develop" ]; then
 fail "On protected branch '$BRANCH' — create a feature branch first"
else
 pass "On branch: $BRANCH"
fi

# ── Remote + PR base branch (GitHub default) ─────────────────────────────────

if git remote get-url origin >/dev/null 2>&1; then
 pass "Remote 'origin' configured"
else
 fail "No remote 'origin' — push target missing"
fi

# Branch name to pass to gh pr create --base (from GitHub API when possible)
PR_BASE_BRANCH=""
GH_DEFAULT=""
if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
 GH_DEFAULT=$(gh repo view --json defaultBranchRef --jq '.defaultBranchRef.name' 2>/dev/null || true)
 if [ -n "$GH_DEFAULT" ]; then
 PR_BASE_BRANCH="$GH_DEFAULT"
 pass "GitHub default branch (suggested PR base): $PR_BASE_BRANCH"
 fi
fi

if [ -z "$PR_BASE_BRANCH" ]; then
 for candidate in develop main master; do
 if git rev-parse --verify "origin/$candidate" >/dev/null 2>&1 || git rev-parse --verify "$candidate" >/dev/null 2>&1; then
 PR_BASE_BRANCH="$candidate"
 if [ -z "$GH_DEFAULT" ]; then
 warn "Could not read GitHub default via gh — using '$PR_BASE_BRANCH' as PR base"
 fi
 break
 fi
 done
fi

if [ -z "$PR_BASE_BRANCH" ]; then
 fail "Could not determine PR base branch (install gh + auth, or ensure origin has main/develop/master)"
 BASE_REF=""
else
 BASE_REF=""
 if git rev-parse --verify "origin/$PR_BASE_BRANCH" >/dev/null 2>&1; then
 BASE_REF="origin/$PR_BASE_BRANCH"
 elif git rev-parse --verify "$PR_BASE_BRANCH" >/dev/null 2>&1; then
 BASE_REF="$PR_BASE_BRANCH"
 else
 fail "Branch '$PR_BASE_BRANCH' not found locally or as origin/$PR_BASE_BRANCH — run: git fetch origin $PR_BASE_BRANCH"
 fi
fi

if [ -n "$BASE_REF" ]; then
 COMMITS=$(git rev-list --count "$BASE_REF..HEAD" 2>/dev/null || echo 0)
 if [ "$COMMITS" -eq 0 ]; then
 fail "No commits ahead of $PR_BASE_BRANCH ($BASE_REF) — nothing to PR"
 else
 pass "Commits ahead of $PR_BASE_BRANCH: $COMMITS"
 fi
else
 COMMITS=0
fi

# ── Uncommitted changes ─────────────────────────────────────────────────────

DIRTY=$(git status --porcelain | wc -l | tr -d ' ')
if [ "$DIRTY" -gt 0 ]; then
 warn "Uncommitted changes ($DIRTY files) detected."

 MODIFIED_FILES=()
 while IFS= read -r line; do
 file=$(echo "$line" | sed -E 's/^[ MADRCU?!]{2} //')
 MODIFIED_FILES+=("$file")
 done < <(git status --porcelain)

 COUNT=${#MODIFIED_FILES[@]}
 echo "The following files have uncommitted changes:"
 if [ "$COUNT" -le 10 ]; then
 for file in "${MODIFIED_FILES[@]}"; do
 echo " - $file"
 done
 else
 for ((i=0; i<10; i++)); do
 echo " - ${MODIFIED_FILES[$i]}"
 done
 REMAINING=$((COUNT - 10))
 echo " ... ($REMAINING more)"
 fi

 echo ""
 read -p "Would you like to commit these changes now? (y/N): " CONFIRM
 if [[ "$CONFIRM" =~ ^[Yy](es)?$ ]]; then
 read -p "Enter a commit message: " COMMIT_MSG
 if [ -z "$COMMIT_MSG" ]; then
 fail "Commit aborted: commit message required."
 exit 1
 fi
 git add .
 if git commit -m "$COMMIT_MSG"; then
 pass "Changes committed to $BRANCH."
 else
 fail "Failed to commit changes."
 exit 1
 fi
 else
 fail "Please commit or stash your changes before creating a PR."
 exit 1
 fi
else
 pass "Working tree clean"
fi

# ── Push status ──────────────────────────────────────────────────────────────

PUSHED=$(git rev-parse --verify "origin/$BRANCH" 2>/dev/null || echo "")
if [ -n "$PUSHED" ]; then
 LOCAL=$(git rev-parse HEAD)
 REMOTE=$(git rev-parse "origin/$BRANCH")
 if [ "$LOCAL" = "$REMOTE" ]; then
 pass "Branch is pushed and up to date"
 else
 warn "Local branch is ahead of origin — will need to push"
 fi
else
 warn "Branch not yet pushed to origin"
fi

# ── gh CLI ───────────────────────────────────────────────────────────────────

if command -v gh >/dev/null 2>&1; then
 pass "gh CLI installed ($(gh --version | head -1))"
 if gh auth status >/dev/null 2>&1; then
 GH_USER=$(gh api user --jq .login 2>/dev/null || echo "unknown")
 pass "gh CLI authenticated as $GH_USER"
 else
 fail "gh CLI not authenticated — run 'gh auth login'"
 fi
else
 fail "gh CLI not installed — run: brew install gh && gh auth login"
fi

# ── Issue key (e.g. Jira-style PROJ-123) ─────────────────────────────────────
# Tries to extract a ticket key from branch name or commits.

TICKET=""

if [ -n "$BRANCH" ]; then
 TICKET=$(echo "$BRANCH" | grep -oE '[A-Z]+-[0-9]+' | head -1 || true)
fi

if [ -z "$TICKET" ] && [ -n "$BASE_REF" ] && [ "${COMMITS:-0}" -gt 0 ] 2>/dev/null; then
 TICKET=$(git log --oneline "$BASE_REF..HEAD" | grep -oE '[A-Z]+-[0-9]+' | head -1 || true)
fi

if [ -n "$TICKET" ]; then
 pass "Issue key: $TICKET"
else
 warn "No issue key found in branch name or commits"
 warn "Expected format: PROJ-123 (e.g. branch name 'feature/PROJ-123/add-feature')"
fi

# ── Summary ──────────────────────────────────────────────────────────────────

echo ""
if [ "$ERRORS" -gt 0 ]; then
 echo -e "${RED}Blocked: $ERRORS issue(s) must be resolved before creating a PR.${NC}"
 exit 1
else
 echo -e "${GREEN}Ready to create PR.${NC}"
 if [ -n "$PR_BASE_BRANCH" ] && [ -n "$BASE_REF" ]; then
 echo ""
 echo "Summary:"
 echo " Branch: $BRANCH → base $PR_BASE_BRANCH"
 echo " Commits: $COMMITS"
 [ -n "$TICKET" ] && echo " Ticket: $TICKET"
 echo ""
 echo " Commits:"
 git log --oneline "$BASE_REF..HEAD" | sed 's/^/ /'
 echo ""
 echo "# Use this for gh pr create --base (repo default unless user overrides):"
 echo "PR_BASE_BRANCH=$PR_BASE_BRANCH"
 fi
 exit 0
fi
