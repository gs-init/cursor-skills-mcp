#!/usr/bin/env bash
set -euo pipefail

SERVICE="${1:-}"
NAMESPACE="${2:-default}"
MINUTES="${3:-30}"

if [[ -z "$SERVICE" ]]; then
 echo "ERROR: Service name is required."
 echo "Usage: $0 <service-name> [namespace] [minutes-back]"
 exit 1
fi

echo "=========================================="
echo " Log Collection: $SERVICE"
echo " Namespace: $NAMESPACE"
echo " Window: last ${MINUTES} minutes"
echo " Time: $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
echo "=========================================="

if ! command -v kubectl &>/dev/null; then
 echo "ERROR: kubectl not found"
 exit 1
fi

PODS=$(kubectl get pods -n "$NAMESPACE" -l "app=$SERVICE" -o jsonpath='{.items[*].metadata.name}' 2>/dev/null || true)

if [[ -z "$PODS" ]]; then
 PODS=$(kubectl get pods -n "$NAMESPACE" 2>/dev/null | grep "$SERVICE" | awk '{print $1}' || true)
fi

if [[ -z "$PODS" ]]; then
 echo "No pods found for $SERVICE in namespace $NAMESPACE"
 exit 1
fi

echo ""
echo "--- Pods ---"
echo "$PODS" | tr ' ' '\n' | sed 's/^/ /'

TOTAL_ERRORS=0

for pod in $PODS; do
 echo ""
 echo "=== $pod ==="

 echo "--- Error/Exception lines (last ${MINUTES}m) ---"
 ERRORS=$(kubectl logs -n "$NAMESPACE" "$pod" --since="${MINUTES}m" 2>/dev/null | grep -ciE "(error|exception|traceback|fatal|critical)" || true)
 echo "Error lines: $ERRORS"
 TOTAL_ERRORS=$((TOTAL_ERRORS + ERRORS))

 if [[ "$ERRORS" -gt 0 ]]; then
 echo ""
 kubectl logs -n "$NAMESPACE" "$pod" --since="${MINUTES}m" 2>/dev/null | grep -iE "(error|exception|traceback|fatal|critical)" | tail -30
 fi

 echo ""
 echo "--- Warning lines ---"
 kubectl logs -n "$NAMESPACE" "$pod" --since="${MINUTES}m" 2>/dev/null | grep -ciE "warn" || echo "0"
done

echo ""
echo "=========================================="
echo " Total error lines across pods: $TOTAL_ERRORS"
echo "=========================================="

[[ "$TOTAL_ERRORS" -gt 0 ]] && exit 1 || exit 0
