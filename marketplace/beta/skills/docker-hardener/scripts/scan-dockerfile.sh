#!/usr/bin/env bash
set -euo pipefail

DOCKERFILE="${1:-Dockerfile}"

if [[ ! -f "$DOCKERFILE" ]]; then
 echo "ERROR: Dockerfile not found: $DOCKERFILE"
 echo "Usage: $0 [path/to/Dockerfile]"
 exit 1
fi

echo "=========================================="
echo " Docker Security Scan: $DOCKERFILE"
echo " Time: $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
echo "=========================================="

CRITICAL=0
HIGH=0
MEDIUM=0
LOW=0

flag() {
 local severity="$1"
 local message="$2"
 echo " [$severity] $message"
 case "$severity" in
 CRITICAL) CRITICAL=$((CRITICAL + 1)) ;;
 HIGH) HIGH=$((HIGH + 1)) ;;
 MEDIUM) MEDIUM=$((MEDIUM + 1)) ;;
 LOW) LOW=$((LOW + 1)) ;;
 esac
}

CONTENT=$(cat "$DOCKERFILE")

echo ""
echo "--- Security Checks ---"

if ! grep -qE "^USER " "$DOCKERFILE"; then
 flag "CRITICAL" "No USER directive — container runs as root"
fi

if grep -qE "(COPY|ADD).*\.(env|pem|key|crt|p12)" "$DOCKERFILE"; then
 flag "CRITICAL" "Possible secret file being copied into image"
fi

if grep -qiE "ARG.*(PASSWORD|SECRET|TOKEN|API_KEY)" "$DOCKERFILE"; then
 flag "CRITICAL" "Sensitive value passed as build ARG (visible in image history)"
fi

if grep -qE "^FROM .+:latest" "$DOCKERFILE"; then
 flag "HIGH" "Using :latest tag — not reproducible, pin to specific version"
fi

if grep -qE "^FROM [^ ]+$" "$DOCKERFILE" | head -1 && ! grep -qE "^FROM .+:" "$DOCKERFILE" | head -1; then
 flag "HIGH" "Base image has no tag — defaults to :latest"
fi

echo ""
echo "--- Build Optimization ---"

STAGES=$(grep -c "^FROM " "$DOCKERFILE" || true)
if [[ "$STAGES" -lt 2 ]]; then
 flag "MEDIUM" "No multi-stage build — build tools may be in final image"
fi

if grep -qE "^FROM python:[0-9]+\.[0-9]+$" "$DOCKERFILE" 2>/dev/null || \
 grep -qE "^FROM node:[0-9]+$" "$DOCKERFILE" 2>/dev/null || \
 grep -qE "^FROM ruby:[0-9]+\.[0-9]+$" "$DOCKERFILE" 2>/dev/null; then
 flag "MEDIUM" "Using full base image — consider -slim or -alpine variant"
fi

if grep -qE "COPY \. \." "$DOCKERFILE" && grep -qE "pip install|npm install|bundle install" "$DOCKERFILE"; then
 COPY_LINE=$(grep -n "COPY \. \." "$DOCKERFILE" | head -1 | cut -d: -f1)
 INSTALL_LINE=$(grep -nE "pip install|npm install|bundle install" "$DOCKERFILE" | head -1 | cut -d: -f1)
 if [[ -n "$COPY_LINE" && -n "$INSTALL_LINE" && "$COPY_LINE" -lt "$INSTALL_LINE" ]]; then
 flag "MEDIUM" "COPY . . before dependency install — breaks layer caching. Copy dependency files first."
 fi
fi

if grep -qE "apt-get install" "$DOCKERFILE" && ! grep -qE "no-install-recommends" "$DOCKERFILE"; then
 flag "LOW" "apt-get install without --no-install-recommends — installs unnecessary packages"
fi

if grep -qE "apt-get install" "$DOCKERFILE" && ! grep -qE "rm -rf /var/lib/apt/lists" "$DOCKERFILE"; then
 flag "LOW" "apt-get cache not cleaned — increases image size"
fi

echo ""
echo "--- Runtime Hardening ---"

if ! grep -qE "^HEALTHCHECK " "$DOCKERFILE"; then
 flag "MEDIUM" "No HEALTHCHECK instruction — container health not monitored"
fi

if ! grep -qE "^STOPSIGNAL " "$DOCKERFILE"; then
 flag "LOW" "No STOPSIGNAL — may not handle graceful shutdown correctly"
fi

if ! grep -qE "^EXPOSE " "$DOCKERFILE"; then
 flag "LOW" "No EXPOSE instruction — port not documented"
fi

echo ""
echo "--- .dockerignore Check ---"

DOCKERIGNORE_DIR=$(dirname "$DOCKERFILE")
if [[ ! -f "$DOCKERIGNORE_DIR/.dockerignore" ]]; then
 flag "MEDIUM" "No .dockerignore file — .git, node_modules, etc. may be copied into image"
else
 if ! grep -q "\.git" "$DOCKERIGNORE_DIR/.dockerignore"; then
 flag "LOW" ".dockerignore missing .git entry"
 fi
 if ! grep -q "\.env" "$DOCKERIGNORE_DIR/.dockerignore"; then
 flag "LOW" ".dockerignore missing .env entry"
 fi
fi

echo ""
echo "=========================================="
echo " Scan Results"
echo " CRITICAL: $CRITICAL"
echo " HIGH: $HIGH"
echo " MEDIUM: $MEDIUM"
echo " LOW: $LOW"
echo " TOTAL: $((CRITICAL + HIGH + MEDIUM + LOW))"
echo "=========================================="

if [[ "$CRITICAL" -gt 0 ]]; then
 exit 2
elif [[ "$HIGH" -gt 0 ]]; then
 exit 1
else
 exit 0
fi
