#!/usr/bin/env bash
set -euo pipefail

# List git repository roots under the given directories that have:
# - unpushed commits, and/or
# - uncommitted working-tree changes
# on non-protected branches.
#
# Usage: bash pr-multi-repo-scan.sh [DIR ...]
# With no arguments, scans the current working directory only.
#
# Prints one block per matching repo, then MULTI_REPO_SCAN_COUNT=N and MULTI_REPO_SCAN_ROOTS="path1|path2|..."
# Machine-readable keys: REPO=, BRANCH=, UNPUSHED_COMMITS=, DIRTY_FILES=, ---

unpushed_count() {
 local repo="$1"
 local br
 br=$(git -C "$repo" branch --show-current 2>/dev/null || true)
 if [ -z "$br" ]; then
 echo 0
 return
 fi
 if [ "$br" = "main" ] || [ "$br" = "master" ] || [ "$br" = "develop" ]; then
 echo 0
 return
 fi
 if git -C "$repo" rev-parse --verify "origin/$br" >/dev/null 2>&1; then
 git -C "$repo" rev-list --count "origin/$br..HEAD" 2>/dev/null || echo 0
 return
 fi
 if git -C "$repo" rev-parse "@{u}" >/dev/null 2>&1; then
 git -C "$repo" rev-list --count "@{u}..HEAD" 2>/dev/null || echo 0
 return
 fi
 local def=""
 for c in develop main master; do
 if git -C "$repo" rev-parse --verify "origin/$c" >/dev/null 2>&1; then
 def="origin/$c"
 break
 fi
 done
 if [ -n "$def" ]; then
 git -C "$repo" rev-list --count "$def..HEAD" 2>/dev/null || echo 0
 else
 git -C "$repo" rev-list --count HEAD 2>/dev/null || echo 0
 fi
}

dirty_file_count() {
 local repo="$1"
 git -C "$repo" status --porcelain 2>/dev/null | wc -l | tr -d ' '
}

collect_toplevels() {
 local root="$1"
 [ -d "$root" ] || return
 find "$root" \( -name node_modules -o -name .venv -o -name vendor -o -name .cargo \) -prune -o \
 \( -type d -name .git -o -type f -name .git \) -print 2>/dev/null \
 | while IFS= read -r g; do
 d=$(dirname "$g")
 git -C "$d" rev-parse --show-toplevel 2>/dev/null || true
 done
}

if [ "$#" -eq 0 ]; then
 set -- "$(pwd)"
fi

TMP=$(mktemp)
trap 'rm -f "$TMP"' EXIT

for arg in "$@"; do
 root=$(cd "$arg" 2>/dev/null && pwd || true)
 [ -n "$root" ] || continue
 collect_toplevels "$root"
done | sort -u > "$TMP"

COUNT=0
ROOTS=()

while IFS= read -r REPO; do
 [ -n "$REPO" ] || continue
 git -C "$REPO" rev-parse --is-inside-work-tree >/dev/null 2>&1 || continue
 BR=$(git -C "$REPO" branch --show-current 2>/dev/null || true)
 [ -n "$BR" ] || continue
 if [ "$BR" = "main" ] || [ "$BR" = "master" ] || [ "$BR" = "develop" ]; then
 continue
 fi
 UNPUSHED=$(unpushed_count "$REPO")
 DIRTY=$(dirty_file_count "$REPO")
 if [ "${UNPUSHED:-0}" -gt 0 ] 2>/dev/null || [ "${DIRTY:-0}" -gt 0 ] 2>/dev/null; then
 echo "REPO=$REPO"
 echo "BRANCH=$BR"
 echo "UNPUSHED_COMMITS=$UNPUSHED"
 echo "DIRTY_FILES=$DIRTY"
 echo "---"
 COUNT=$((COUNT + 1))
 ROOTS+=("$REPO")
 fi
done < "$TMP"

IFS='|'
ROOTS_JOINED="${ROOTS[*]-}"
unset IFS

echo "MULTI_REPO_SCAN_COUNT=$COUNT"
echo "MULTI_REPO_SCAN_ROOTS=$ROOTS_JOINED"
