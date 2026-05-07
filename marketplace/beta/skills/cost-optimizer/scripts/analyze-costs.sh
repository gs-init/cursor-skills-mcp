#!/usr/bin/env bash
set -euo pipefail

TARGET="${1:-.}"

echo "=========================================="
echo " Cost Optimization Analysis"
echo " Path: $TARGET"
echo " Time: $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
echo "=========================================="

FINDINGS=0

echo ""
echo "--- Terraform Resource Analysis ---"

TF_FILES=$(find "$TARGET" -name "*.tf" -not -path "*/.terraform/*" 2>/dev/null || true)
if [[ -n "$TF_FILES" ]]; then
 echo ""
 echo "Instance types in use:"
 grep -rn 'instance_type\|instance_class\|node_type' --include="*.tf" "$TARGET" 2>/dev/null | grep -v "variable\|description" | sed 's/^/ /' || echo " None found"

 echo ""
 echo "EBS volume types:"
 grep -rn 'volume_type' --include="*.tf" "$TARGET" 2>/dev/null | sed 's/^/ /' || echo " None found"

 GP2=$(grep -rn 'gp2' --include="*.tf" "$TARGET" 2>/dev/null | wc -l | tr -d ' ')
 if [[ "$GP2" -gt 0 ]]; then
 echo " [SAVING] $GP2 GP2 volumes found — GP3 is cheaper and faster"
 FINDINGS=$((FINDINGS + GP2))
 fi

 echo ""
 echo "S3 lifecycle policies:"
 if grep -rq 'lifecycle_rule\|lifecycle_configuration' --include="*.tf" "$TARGET" 2>/dev/null; then
 echo " Lifecycle rules found"
 else
 S3_BUCKETS=$(grep -rn 'aws_s3_bucket"' --include="*.tf" "$TARGET" 2>/dev/null | wc -l | tr -d ' ')
 if [[ "$S3_BUCKETS" -gt 0 ]]; then
 echo " [SAVING] $S3_BUCKETS S3 buckets without lifecycle policies"
 FINDINGS=$((FINDINGS + 1))
 fi
 fi

 echo ""
 echo "VPC endpoints:"
 VPC_ENDPOINTS=$(grep -rn 'aws_vpc_endpoint' --include="*.tf" "$TARGET" 2>/dev/null | wc -l | tr -d ' ')
 echo " VPC endpoints defined: $VPC_ENDPOINTS"
 if [[ "$VPC_ENDPOINTS" -eq 0 ]]; then
 echo " [SAVING] No VPC endpoints — S3/DynamoDB traffic goes through NAT gateway (expensive)"
 FINDINGS=$((FINDINGS + 1))
 fi

 echo ""
 echo "Multi-AZ / HA configuration:"
 MULTI_AZ=$(grep -rn 'multi_az\s*=\s*true' --include="*.tf" "$TARGET" 2>/dev/null || true)
 [[ -n "$MULTI_AZ" ]] && echo "$MULTI_AZ" | sed 's/^/ /' || echo " No multi-AZ resources found"
else
 echo "No Terraform files found"
fi

echo ""
echo "--- Kubernetes Resource Analysis ---"

K8S_FILES=$(find "$TARGET" \( -name "*.yaml" -o -name "*.yml" \) -not -path "*/.git/*" 2>/dev/null | xargs grep -l "kind: Deployment" 2>/dev/null || true)
if [[ -n "$K8S_FILES" ]]; then
 echo ""
 echo "Resource requests/limits:"
 for f in $K8S_FILES; do
 echo " $f:"
 grep -A2 "requests:\|limits:" "$f" 2>/dev/null | sed 's/^/ /' || echo " No resources defined"
 done

 echo ""
 echo "Replica counts:"
 for f in $K8S_FILES; do
 REPLICAS=$(grep "replicas:" "$f" 2>/dev/null | head -1 | grep -oE "[0-9]+" || echo "?")
 echo " $f: $REPLICAS replicas"
 done

 HPA_COUNT=$(find "$TARGET" \( -name "*.yaml" -o -name "*.yml" \) 2>/dev/null | xargs grep -l "HorizontalPodAutoscaler" 2>/dev/null | wc -l | tr -d ' ')
 echo ""
 echo "HPA configured: $HPA_COUNT"
 if [[ "$HPA_COUNT" -eq 0 ]]; then
 echo " [SAVING] No HPA — pods won't scale down during low traffic"
 FINDINGS=$((FINDINGS + 1))
 fi
else
 echo "No Kubernetes deployment manifests found"
fi

echo ""
echo "=========================================="
echo " Cost optimization findings: $FINDINGS"
echo "=========================================="
