#!/usr/bin/env bash
set -euo pipefail

SERVICE="${1:-}"
NAMESPACE="${2:-default}"

if [[ -z "$SERVICE" ]]; then
 echo "ERROR: Service name is required."
 echo "Usage: $0 <service-name> [namespace]"
 echo ""
 echo "Example services (replace with your map):"
 echo " ingestion-api, metadata-api, integrations-api, ml-serving, recommendation-api, analytics-edge"
 echo " llm-gateway, warehouse-sync, event-processor"
 echo " catalog-api, graphql-gateway, media-service"
 echo " proxy, web-frontend"
 exit 1
fi

echo "=========================================="
echo " Incident Triage: $SERVICE"
echo " Namespace: $NAMESPACE"
echo " Time: $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
echo "=========================================="

check_command() {
 if ! command -v "$1" &>/dev/null; then
 echo "WARNING: $1 not found — skipping $1 checks"
 return 1
 fi
 return 0
}

echo ""
echo "--- Pod Status ---"
if check_command kubectl; then
 kubectl get pods -n "$NAMESPACE" -l "app=$SERVICE" 2>/dev/null || \
 kubectl get pods -n "$NAMESPACE" 2>/dev/null | grep "$SERVICE" || \
 echo "No pods found for $SERVICE in namespace $NAMESPACE"

 echo ""
 echo "--- Recent Pod Events ---"
 kubectl get events -n "$NAMESPACE" --sort-by='.lastTimestamp' 2>/dev/null | grep -i "$SERVICE" | tail -20 || \
 echo "No events found"

 echo ""
 echo "--- Pod Restarts (last hour) ---"
 kubectl get pods -n "$NAMESPACE" -l "app=$SERVICE" -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{range .status.containerStatuses[*]}{.restartCount}{" restarts"}{end}{"\n"}{end}' 2>/dev/null || \
 echo "Could not fetch restart counts"

 echo ""
 echo "--- Recent Logs (last 50 lines, errors only) ---"
 POD=$(kubectl get pods -n "$NAMESPACE" -l "app=$SERVICE" -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)
 if [[ -n "$POD" ]]; then
 kubectl logs -n "$NAMESPACE" "$POD" --tail=50 2>/dev/null | grep -iE "(error|exception|fatal|critical|traceback)" || \
 echo "No error lines found in recent logs"
 else
 echo "No running pod found to fetch logs from"
 fi

 echo ""
 echo "--- Resource Usage ---"
 kubectl top pods -n "$NAMESPACE" -l "app=$SERVICE" 2>/dev/null || \
 echo "Metrics not available (metrics-server may not be installed)"
else
 echo "kubectl not available — skipping Kubernetes checks"
fi

echo ""
echo "--- Recent Deployments ---"
if check_command kubectl; then
 kubectl rollout history deployment/"$SERVICE" -n "$NAMESPACE" 2>/dev/null | tail -5 || \
 echo "No deployment history found"
fi

echo ""
echo "=========================================="
echo " Triage complete for: $SERVICE"
echo "=========================================="
