#!/usr/bin/env bash
set -euo pipefail

SCAN_PATH="${1:-.}"
SCAN_HISTORY="${2:-}"

echo "=========================================="
echo " Secret Scanner"
echo " Path: $SCAN_PATH"
echo " History: ${SCAN_HISTORY:-current files only}"
echo " Time: $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
echo "=========================================="

CRITICAL=0
HIGH=0
MEDIUM=0

flag() {
 local severity="$1"
 local file="$2"
 local type="$3"
 echo " [$severity] $file — $type"
 case "$severity" in
 CRITICAL) CRITICAL=$((CRITICAL + 1)) ;;
 HIGH) HIGH=$((HIGH + 1)) ;;
 MEDIUM) MEDIUM=$((MEDIUM + 1)) ;;
 esac
}

cd "$SCAN_PATH"

echo ""
echo "--- Scanning Current Files ---"

echo ""
echo "AWS Access Keys:"
RESULTS=$(grep -rn "AKIA[A-Z0-9]\{16\}" --include="*.py" --include="*.js" --include="*.ts" --include="*.rb" --include="*.yaml" --include="*.yml" --include="*.json" --include="*.env" --include="*.tf" --include="*.tfvars" --include="*.sh" --include="*.cfg" --include="*.conf" . 2>/dev/null | grep -v node_modules | grep -v .git | grep -v test || true)
if [[ -n "$RESULTS" ]]; then
 echo "$RESULTS" | while read -r line; do
 FILE=$(echo "$line" | cut -d: -f1)
 flag "CRITICAL" "$FILE" "AWS Access Key ID"
 done
else
 echo " None found"
fi

echo ""
echo "OpenAI API Keys:"
RESULTS=$(grep -rn "sk-[a-zA-Z0-9]\{48\}" --include="*.py" --include="*.js" --include="*.ts" --include="*.yaml" --include="*.yml" --include="*.json" --include="*.env" . 2>/dev/null | grep -v node_modules | grep -v .git | grep -v ".env.example\|.env.sample" || true)
if [[ -n "$RESULTS" ]]; then
 echo "$RESULTS" | while read -r line; do
 FILE=$(echo "$line" | cut -d: -f1)
 flag "CRITICAL" "$FILE" "OpenAI API Key"
 done
else
 echo " None found"
fi

echo ""
echo "GitHub PATs:"
RESULTS=$(grep -rn "ghp_[a-zA-Z0-9]\{36\}" --include="*.py" --include="*.js" --include="*.ts" --include="*.yaml" --include="*.yml" --include="*.json" --include="*.env" . 2>/dev/null | grep -v node_modules | grep -v .git || true)
if [[ -n "$RESULTS" ]]; then
 echo "$RESULTS" | while read -r line; do
 FILE=$(echo "$line" | cut -d: -f1)
 flag "CRITICAL" "$FILE" "GitHub Personal Access Token"
 done
else
 echo " None found"
fi

echo ""
echo "Private Keys:"
RESULTS=$(grep -rn "BEGIN.*PRIVATE KEY" --include="*.py" --include="*.js" --include="*.ts" --include="*.rb" --include="*.yaml" --include="*.yml" --include="*.json" --include="*.pem" --include="*.key" . 2>/dev/null | grep -v node_modules | grep -v .git || true)
if [[ -n "$RESULTS" ]]; then
 echo "$RESULTS" | while read -r line; do
 FILE=$(echo "$line" | cut -d: -f1)
 flag "CRITICAL" "$FILE" "Private Key"
 done
else
 echo " None found"
fi

echo ""
echo "Connection Strings with Passwords:"
RESULTS=$(grep -rn "://[^:]*:[^@]*@" --include="*.py" --include="*.js" --include="*.ts" --include="*.rb" --include="*.yaml" --include="*.yml" --include="*.json" --include="*.env" . 2>/dev/null | grep -v node_modules | grep -v .git | grep -v ".env.example\|.env.sample\|test\|spec\|changeme\|localhost" || true)
if [[ -n "$RESULTS" ]]; then
 echo "$RESULTS" | while read -r line; do
 FILE=$(echo "$line" | cut -d: -f1)
 flag "HIGH" "$FILE" "Connection string with embedded credentials"
 done
else
 echo " None found"
fi

echo ""
echo "Hardcoded Passwords:"
RESULTS=$(grep -rn -iE "password\s*=\s*[\"'][^\"']{8,}" --include="*.py" --include="*.js" --include="*.ts" --include="*.rb" . 2>/dev/null | grep -v node_modules | grep -v .git | grep -v "test\|spec\|example\|changeme\|placeholder\|your-" || true)
if [[ -n "$RESULTS" ]]; then
 echo "$RESULTS" | while read -r line; do
 FILE=$(echo "$line" | cut -d: -f1)
 flag "HIGH" "$FILE" "Hardcoded password"
 done
else
 echo " None found"
fi

echo ""
echo "--- .gitignore Audit ---"
if [[ -f ".gitignore" ]]; then
 for pattern in ".env" "*.pem" "*.key" "credentials.json" "*.tfvars"; do
 if grep -q "$pattern" .gitignore 2>/dev/null; then
 echo " OK: $pattern is gitignored"
 else
 echo " [WARNING] $pattern is NOT gitignored"
 MEDIUM=$((MEDIUM + 1))
 fi
 done
else
 echo " [WARNING] No .gitignore found"
 MEDIUM=$((MEDIUM + 1))
fi

if [[ "$SCAN_HISTORY" == "--history" ]]; then
 echo ""
 echo "--- Git History Scan ---"
 echo "Searching for secrets in git history (this may take a while)..."

 for pattern in "AKIA" "sk-" "ghp_" "BEGIN.*PRIVATE KEY"; do
 HITS=$(git log -p --all -S "$pattern" -- '*.py' '*.js' '*.yaml' '*.env' '*.json' 2>/dev/null | grep -c "^+" || true)
 if [[ "$HITS" -gt 0 ]]; then
 echo " [WARNING] Pattern '$pattern' found in $HITS historical additions"
 fi
 done
fi

echo ""
echo "=========================================="
echo " Scan Results"
echo " CRITICAL: $CRITICAL"
echo " HIGH: $HIGH"
echo " MEDIUM: $MEDIUM"
echo "=========================================="

[[ "$CRITICAL" -gt 0 ]] && exit 2
[[ "$HIGH" -gt 0 ]] && exit 1
exit 0
