#!/usr/bin/env bash
set -euo pipefail

REPO_PATH="${1:-.}"

echo "=========================================="
echo " Dependency Audit"
echo " Path: $(cd "$REPO_PATH" && pwd)"
echo " Time: $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
echo "=========================================="

VULNS=0
OUTDATED=0
WARNINGS=0

cd "$REPO_PATH"

echo ""
echo "--- Detecting Dependency Files ---"

PYTHON_DEPS=$(find . -maxdepth 3 \( -name "requirements.txt" -o -name "requirements*.txt" -o -name "Pipfile" -o -name "pyproject.toml" \) -not -path "*/node_modules/*" -not -path "*/.git/*" -not -path "*/.venv/*" 2>/dev/null || true)
NODE_DEPS=$(find . -maxdepth 3 -name "package.json" -not -path "*/node_modules/*" -not -path "*/.git/*" 2>/dev/null || true)
RUBY_DEPS=$(find . -maxdepth 3 -name "Gemfile" -not -path "*/.git/*" 2>/dev/null || true)

[[ -n "$PYTHON_DEPS" ]] && echo "Python: $(echo "$PYTHON_DEPS" | wc -l | tr -d ' ') files" && echo "$PYTHON_DEPS" | sed 's/^/ /'
[[ -n "$NODE_DEPS" ]] && echo "Node.js: $(echo "$NODE_DEPS" | wc -l | tr -d ' ') files" && echo "$NODE_DEPS" | sed 's/^/ /'
[[ -n "$RUBY_DEPS" ]] && echo "Ruby: $(echo "$RUBY_DEPS" | wc -l | tr -d ' ') files" && echo "$RUBY_DEPS" | sed 's/^/ /'

if [[ -z "$PYTHON_DEPS" && -z "$NODE_DEPS" && -z "$RUBY_DEPS" ]]; then
 echo "No dependency files found."
 exit 0
fi

if [[ -n "$PYTHON_DEPS" ]]; then
 echo ""
 echo "==============================="
 echo " Python Dependencies"
 echo "==============================="

 for req_file in $PYTHON_DEPS; do
 echo ""
 echo "--- $req_file ---"

 echo "Packages: $(grep -cE "^[a-zA-Z]" "$req_file" 2>/dev/null || echo 0)"

 UNPINNED=$(grep -E "^[a-zA-Z]" "$req_file" 2>/dev/null | grep -cvE "==" || true)
 if [[ "$UNPINNED" -gt 0 ]]; then
 echo "[WARNING] $UNPINNED unpinned dependencies (missing ==):"
 grep -E "^[a-zA-Z]" "$req_file" 2>/dev/null | grep -vE "==" | sed 's/^/ /'
 WARNINGS=$((WARNINGS + UNPINNED))
 fi

 GIT_DEPS=$(grep -cE "^(-e\s+)?git\+|^(-e\s+)?https?://" "$req_file" 2>/dev/null || true)
 if [[ "$GIT_DEPS" -gt 0 ]]; then
 echo "[WARNING] $GIT_DEPS git/URL dependencies (fragile, not reproducible):"
 grep -E "^(-e\s+)?git\+|^(-e\s+)?https?://" "$req_file" 2>/dev/null | sed 's/^/ /'
 WARNINGS=$((WARNINGS + GIT_DEPS))
 fi
 done

 if command -v pip-audit &>/dev/null; then
 for req_file in $PYTHON_DEPS; do
 if [[ "$(basename "$req_file")" == "requirements.txt" ]]; then
 echo ""
 echo "--- pip-audit: $req_file ---"
 pip-audit -r "$req_file" 2>&1 || VULNS=$((VULNS + 1))
 fi
 done
 else
 echo ""
 echo "[INFO] pip-audit not installed. Install with: pip install pip-audit"
 fi
fi

if [[ -n "$NODE_DEPS" ]]; then
 echo ""
 echo "==============================="
 echo " Node.js Dependencies"
 echo "==============================="

 for pkg_file in $NODE_DEPS; do
 PKG_DIR=$(dirname "$pkg_file")
 echo ""
 echo "--- $pkg_file ---"

 if command -v python3 &>/dev/null; then
 python3 -c "
import json
with open('$pkg_file') as f:
 data = json.load(f)
deps = len(data.get('dependencies', {}))
dev = len(data.get('devDependencies', {}))
print(f'Dependencies: {deps}, DevDependencies: {dev}')

for name, ver in data.get('dependencies', {}).items():
 if ver == '*' or ver == 'latest':
 print(f' [WARNING] {name}: {ver} (unpinned)')
" 2>/dev/null || true
 fi

 if [[ -f "$PKG_DIR/package-lock.json" ]] && command -v npm &>/dev/null; then
 echo ""
 echo "Running npm audit..."
 (cd "$PKG_DIR" && npm audit --json 2>/dev/null | python3 -c "
import json, sys
try:
 data = json.load(sys.stdin)
 vulns = data.get('vulnerabilities', {})
 if vulns:
 for name, info in vulns.items():
 sev = info.get('severity', 'unknown').upper()
 print(f' [{sev}] {name}: {info.get(\"title\", \"N/A\")}')
 else:
 print(' No vulnerabilities found')
except:
 print(' Could not parse audit results')
" 2>/dev/null) || echo " npm audit not available"
 elif [[ ! -f "$PKG_DIR/package-lock.json" ]]; then
 echo "[WARNING] No package-lock.json — installs are not reproducible"
 WARNINGS=$((WARNINGS + 1))
 fi
 done
fi

if [[ -n "$RUBY_DEPS" ]]; then
 echo ""
 echo "==============================="
 echo " Ruby Dependencies"
 echo "==============================="

 for gemfile in $RUBY_DEPS; do
 GEM_DIR=$(dirname "$gemfile")
 echo ""
 echo "--- $gemfile ---"

 echo "Gems: $(grep -cE "^\s*gem\s" "$gemfile" 2>/dev/null || echo 0)"

 if [[ ! -f "$GEM_DIR/Gemfile.lock" ]]; then
 echo "[WARNING] No Gemfile.lock — installs are not reproducible"
 WARNINGS=$((WARNINGS + 1))
 fi

 if command -v bundle &>/dev/null && command -v bundler-audit &>/dev/null; then
 echo "Running bundler-audit..."
 (cd "$GEM_DIR" && bundle audit check 2>&1) || VULNS=$((VULNS + 1))
 else
 echo "[INFO] bundler-audit not installed. Install with: gem install bundler-audit"
 fi
 done
fi

echo ""
echo "=========================================="
echo " Audit Summary"
echo " Vulnerability issues: $VULNS"
echo " Warnings: $WARNINGS"
echo "=========================================="

if [[ "$VULNS" -gt 0 ]]; then
 exit 2
elif [[ "$WARNINGS" -gt 0 ]]; then
 exit 1
else
 exit 0
fi
