#!/usr/bin/env bash
set -euo pipefail

MANIFEST_PATH="${1:-.}"

echo "=========================================="
echo " Kubernetes Manifest Review"
echo " Path: $MANIFEST_PATH"
echo " Time: $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
echo "=========================================="

CRITICAL=0
HIGH=0
MEDIUM=0
LOW=0

flag() {
 local severity="$1"
 local file="$2"
 local message="$3"
 echo " [$severity] $file: $message"
 case "$severity" in
 CRITICAL) CRITICAL=$((CRITICAL + 1)) ;;
 HIGH) HIGH=$((HIGH + 1)) ;;
 MEDIUM) MEDIUM=$((MEDIUM + 1)) ;;
 LOW) LOW=$((LOW + 1)) ;;
 esac
}

K8S_FILES=$(find "$MANIFEST_PATH" \( -name "*.yaml" -o -name "*.yml" \) -not -path "*/.git/*" -not -path "*/node_modules/*" 2>/dev/null | xargs grep -l "kind:" 2>/dev/null || true)

if [[ -z "$K8S_FILES" ]]; then
 echo "No Kubernetes manifests found."
 exit 0
fi

echo ""
echo "--- Files Found ---"
echo "$K8S_FILES" | wc -l | tr -d ' '
echo "$K8S_FILES" | sed 's/^/ /'

echo ""
echo "--- Deployment Checks ---"

DEPLOYMENTS=$(echo "$K8S_FILES" | xargs grep -l "kind: Deployment" 2>/dev/null || true)

for f in $DEPLOYMENTS; do
 echo ""
 echo "Checking: $f"

 if ! grep -q "resources:" "$f" 2>/dev/null; then
 flag "HIGH" "$f" "No resource requests/limits defined"
 fi

 if ! grep -q "livenessProbe:" "$f" 2>/dev/null; then
 flag "HIGH" "$f" "No liveness probe configured"
 fi

 if ! grep -q "readinessProbe:" "$f" 2>/dev/null; then
 flag "HIGH" "$f" "No readiness probe configured"
 fi

 if grep -q "runAsRoot: true\|privileged: true" "$f" 2>/dev/null; then
 flag "CRITICAL" "$f" "Container runs as root or privileged"
 fi

 if ! grep -q "runAsNonRoot: true" "$f" 2>/dev/null; then
 flag "MEDIUM" "$f" "runAsNonRoot not explicitly set"
 fi

 REPLICAS=$(grep "replicas:" "$f" 2>/dev/null | head -1 | grep -oE "[0-9]+" || echo "1")
 if [[ "$REPLICAS" -lt 2 ]]; then
 flag "MEDIUM" "$f" "Single replica (replicas: $REPLICAS) — no redundancy"
 fi

 if ! grep -qE "imagePullPolicy: (Always|IfNotPresent)" "$f" 2>/dev/null; then
 flag "LOW" "$f" "imagePullPolicy not explicitly set"
 fi
done

echo ""
echo "--- PDB Check ---"
PDBS=$(echo "$K8S_FILES" | xargs grep -l "kind: PodDisruptionBudget" 2>/dev/null || true)
if [[ -z "$PDBS" ]] && [[ -n "$DEPLOYMENTS" ]]; then
 flag "MEDIUM" "(global)" "No PodDisruptionBudgets found for any deployment"
fi

echo ""
echo "--- HPA Check ---"
HPAS=$(echo "$K8S_FILES" | xargs grep -l "kind: HorizontalPodAutoscaler" 2>/dev/null || true)
if [[ -z "$HPAS" ]] && [[ -n "$DEPLOYMENTS" ]]; then
 flag "LOW" "(global)" "No HorizontalPodAutoscalers found"
fi

echo ""
echo "=========================================="
echo " Review Results"
echo " CRITICAL: $CRITICAL"
echo " HIGH: $HIGH"
echo " MEDIUM: $MEDIUM"
echo " LOW: $LOW"
echo " TOTAL: $((CRITICAL + HIGH + MEDIUM + LOW))"
echo "=========================================="

[[ "$CRITICAL" -gt 0 ]] && exit 2
[[ "$HIGH" -gt 0 ]] && exit 1
exit 0
