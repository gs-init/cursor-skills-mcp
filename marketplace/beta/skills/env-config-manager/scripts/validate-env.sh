#!/usr/bin/env bash
set -euo pipefail

REPO_PATH="${1:-.}"

echo "=========================================="
echo " Environment Config Validation"
echo " Path: $(cd "$REPO_PATH" && pwd)"
echo " Time: $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
echo "=========================================="

cd "$REPO_PATH"

ISSUES=0

extract_vars() {
 grep -v "^#" "$1" 2>/dev/null | grep -v "^$" | grep "=" | cut -d= -f1 | sed 's/^[[:space:]]*//' | sort
}

EXAMPLE_FILES=$(find . -maxdepth 3 \( -name ".env.example" -o -name ".env.sample" \) -not -path "*/.git/*" 2>/dev/null || true)
ENV_FILES=$(find . -maxdepth 3 -name ".env" -not -name ".env.example" -not -name ".env.sample" -not -path "*/.git/*" 2>/dev/null || true)

echo ""
echo "--- Config Files Found ---"
[[ -n "$EXAMPLE_FILES" ]] && echo "Example files: $(echo "$EXAMPLE_FILES" | wc -l | tr -d ' ')" && echo "$EXAMPLE_FILES" | sed 's/^/ /'
[[ -n "$ENV_FILES" ]] && echo "Env files: $(echo "$ENV_FILES" | wc -l | tr -d ' ')" && echo "$ENV_FILES" | sed 's/^/ /'

for example in $EXAMPLE_FILES; do
 DIR=$(dirname "$example")
 ENV_FILE="$DIR/.env"

 echo ""
 echo "--- Validating: $example ---"

 if [[ ! -f "$ENV_FILE" ]]; then
 echo " [WARNING] No .env file found alongside $example"
 ISSUES=$((ISSUES + 1))
 continue
 fi

 EXPECTED=$(extract_vars "$example")
 ACTUAL=$(extract_vars "$ENV_FILE")

 MISSING=$(comm -23 <(echo "$EXPECTED") <(echo "$ACTUAL") 2>/dev/null || true)
 EXTRA=$(comm -13 <(echo "$EXPECTED") <(echo "$ACTUAL") 2>/dev/null || true)

 if [[ -n "$MISSING" ]]; then
 echo " [CRITICAL] Missing variables (in .env.example but not in .env):"
 echo "$MISSING" | sed 's/^/ - /'
 ISSUES=$((ISSUES + $(echo "$MISSING" | wc -l)))
 else
 echo " All required variables present"
 fi

 if [[ -n "$EXTRA" ]]; then
 echo " [INFO] Undocumented variables (in .env but not in .env.example):"
 echo "$EXTRA" | sed 's/^/ - /'
 fi

 EMPTY=$(grep "=" "$ENV_FILE" 2>/dev/null | grep -v "^#" | grep "=$" || true)
 if [[ -n "$EMPTY" ]]; then
 echo " [WARNING] Empty values:"
 echo "$EMPTY" | cut -d= -f1 | sed 's/^/ - /'
 ISSUES=$((ISSUES + $(echo "$EMPTY" | wc -l)))
 fi
done

echo ""
echo "--- .gitignore Check ---"
if [[ -f ".gitignore" ]]; then
 if grep -q "^\.env$\|^\.env\b" .gitignore 2>/dev/null; then
 echo " .env is gitignored"
 else
 echo " [CRITICAL] .env is NOT in .gitignore — secrets may be committed!"
 ISSUES=$((ISSUES + 1))
 fi
else
 echo " [WARNING] No .gitignore file found"
 ISSUES=$((ISSUES + 1))
fi

TRACKED_ENV=$(git ls-files "*.env" 2>/dev/null | grep -v "example\|sample" || true)
if [[ -n "$TRACKED_ENV" ]]; then
 echo " [CRITICAL] .env files tracked by git:"
 echo "$TRACKED_ENV" | sed 's/^/ - /'
 ISSUES=$((ISSUES + 1))
fi

echo ""
echo "--- Sensitive Variable Check ---"
for env_file in $ENV_FILES; do
 SENSITIVE=$(grep -iE "(PASSWORD|SECRET|TOKEN|API_KEY|PRIVATE_KEY|CREDENTIALS)=" "$env_file" 2>/dev/null | cut -d= -f1 || true)
 if [[ -n "$SENSITIVE" ]]; then
 echo " Sensitive variables in $env_file:"
 echo "$SENSITIVE" | sed 's/^/ - /'
 fi
done

echo ""
echo "=========================================="
echo " Issues found: $ISSUES"
echo "=========================================="

[[ "$ISSUES" -gt 0 ]] && exit 1 || exit 0
