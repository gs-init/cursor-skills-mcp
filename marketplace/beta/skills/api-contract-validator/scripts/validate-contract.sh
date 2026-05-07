#!/usr/bin/env bash
set -euo pipefail

BASE_BRANCH="${1:-develop}"

echo "=========================================="
echo " API Contract Validation"
echo " Base: $BASE_BRANCH"
echo " Time: $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
echo "=========================================="

echo ""
echo "--- Detecting API Definitions ---"

GRAPHQL_FILES=$(find . -maxdepth 5 \( -name "*.graphql" -o -name "*.gql" \) -not -path "*/node_modules/*" -not -path "*/.git/*" 2>/dev/null || true)
OPENAPI_FILES=$(find . -maxdepth 5 \( -name "openapi.*" -o -name "swagger.*" \) -not -path "*/node_modules/*" -not -path "*/.git/*" 2>/dev/null || true)
ROUTE_FILES=$(find . -maxdepth 5 \( -path "*/routes/*.py" -o -path "*/routers/*.py" -o -name "routes.rb" \) -not -path "*/node_modules/*" -not -path "*/.git/*" 2>/dev/null || true)

[[ -n "$GRAPHQL_FILES" ]] && echo "GraphQL schemas:" && echo "$GRAPHQL_FILES" | sed 's/^/ /'
[[ -n "$OPENAPI_FILES" ]] && echo "OpenAPI specs:" && echo "$OPENAPI_FILES" | sed 's/^/ /'
[[ -n "$ROUTE_FILES" ]] && echo "Route files:" && echo "$ROUTE_FILES" | sed 's/^/ /'

echo ""
echo "--- Changed API Files ---"
CHANGED_API=$(git diff --name-only "$BASE_BRANCH"...HEAD 2>/dev/null | grep -E "(\.graphql|\.gql|openapi|swagger|routes|routers|controllers|serializers|resolvers)" || true)

if [[ -z "$CHANGED_API" ]]; then
 echo " No API definition changes detected."
 exit 0
fi

echo "$CHANGED_API" | sed 's/^/ /'

echo ""
echo "--- API Changes Diff ---"
for f in $CHANGED_API; do
 echo ""
 echo "=== $f ==="
 git diff "$BASE_BRANCH"...HEAD -- "$f" 2>/dev/null | head -80
done

echo ""
echo "--- Breaking Change Detection ---"

REMOVALS=$(git diff "$BASE_BRANCH"...HEAD -- $CHANGED_API 2>/dev/null | grep "^-" | grep -vE "^---" | grep -iE "(def |route|path|field|type |query |mutation )" || true)
if [[ -n "$REMOVALS" ]]; then
 echo " [WARNING] Potential removals detected (review for breaking changes):"
 echo "$REMOVALS" | head -20 | sed 's/^/ /'
else
 echo " No obvious removals detected."
fi

echo ""
echo "=========================================="
echo " Review the changes above for breaking changes"
echo "=========================================="
