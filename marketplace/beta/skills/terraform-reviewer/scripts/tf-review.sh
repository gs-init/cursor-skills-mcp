#!/usr/bin/env bash
set -euo pipefail

PLAN_FILE="${1:-}"

echo "=========================================="
echo " Terraform Review"
echo " Time: $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
echo "=========================================="

if [[ -n "$PLAN_FILE" && -f "$PLAN_FILE" ]]; then
 echo ""
 echo "--- Analyzing Plan File: $PLAN_FILE ---"

 if command -v terraform &>/dev/null; then
 PLAN_JSON=$(terraform show -json "$PLAN_FILE" 2>/dev/null || true)

 if [[ -n "$PLAN_JSON" ]] && command -v python3 &>/dev/null; then
 echo "$PLAN_JSON" | python3 - << 'PYEOF'
import json, sys

data = json.load(sys.stdin)
changes = data.get("resource_changes", [])

destroys = []
creates = []
updates = []
replaces = []

for change in changes:
 actions = change.get("change", {}).get("actions", [])
 addr = change.get("address", "unknown")
 rtype = change.get("type", "unknown")

 if "delete" in actions and "create" in actions:
 replaces.append((addr, rtype))
 elif "delete" in actions:
 destroys.append((addr, rtype))
 elif "create" in actions:
 creates.append((addr, rtype))
 elif "update" in actions:
 updates.append((addr, rtype))

print(f"\nResources: +{len(creates)} ~{len(updates)} -{len(destroys)} ±{len(replaces)}")

if destroys:
 print("\n[CRITICAL] Resources to be DESTROYED:")
 for addr, rtype in destroys:
 print(f" - {addr} ({rtype})")

if replaces:
 print("\n[CRITICAL] Resources to be REPLACED (destroy + recreate):")
 for addr, rtype in replaces:
 print(f" - {addr} ({rtype})")

CRITICAL_TYPES = {"aws_db_instance", "aws_rds_cluster", "aws_eks_cluster",
 "aws_s3_bucket", "aws_dynamodb_table", "aws_elasticache_cluster"}

for addr, rtype in destroys + replaces:
 if rtype in CRITICAL_TYPES:
 print(f"\n *** DANGER: {rtype} destruction causes data loss or significant downtime ***")

if creates:
 print(f"\nResources to be CREATED: {len(creates)}")
 for addr, rtype in creates:
 print(f" + {addr} ({rtype})")

if updates:
 print(f"\nResources to be UPDATED: {len(updates)}")
 for addr, rtype in updates:
 print(f" ~ {addr} ({rtype})")
PYEOF
 else
 echo "Could not parse plan file as JSON. Showing raw output:"
 terraform show "$PLAN_FILE" 2>/dev/null | head -100
 fi
 else
 echo "terraform CLI not available — cannot parse plan file"
 fi
else
 echo "No plan file provided. Running static analysis on .tf files..."
fi

echo ""
echo "--- Static Analysis of .tf Files ---"

TF_FILES=$(find . -name "*.tf" -not -path "*/.terraform/*" 2>/dev/null || true)

if [[ -z "$TF_FILES" ]]; then
 echo "No .tf files found in current directory."
 exit 0
fi

TF_COUNT=$(echo "$TF_FILES" | wc -l | tr -d ' ')
echo "Found $TF_COUNT Terraform files"

echo ""
echo "--- Security Checks ---"

echo -n "Wildcard IAM actions: "
WILDCARD_IAM=$(grep -rn '"Action": "\*"' --include="*.tf" . 2>/dev/null | wc -l | tr -d ' ')
if [[ "$WILDCARD_IAM" -gt 0 ]]; then
 echo "FOUND ($WILDCARD_IAM occurrences)"
 grep -rn '"Action": "\*"' --include="*.tf" . 2>/dev/null | sed 's/^/ /'
else
 echo "None"
fi

echo -n "Open security groups: "
OPEN_SG=$(grep -rn '0\.0\.0\.0/0' --include="*.tf" . 2>/dev/null | grep -v "# allowed" | wc -l | tr -d ' ')
if [[ "$OPEN_SG" -gt 0 ]]; then
 echo "FOUND ($OPEN_SG occurrences)"
 grep -rn '0\.0\.0\.0/0' --include="*.tf" . 2>/dev/null | grep -v "# allowed" | sed 's/^/ /'
else
 echo "None"
fi

echo -n "Unencrypted resources: "
UNENCRYPTED=$(grep -rn 'encrypted\s*=\s*false' --include="*.tf" . 2>/dev/null | wc -l | tr -d ' ')
if [[ "$UNENCRYPTED" -gt 0 ]]; then
 echo "FOUND ($UNENCRYPTED occurrences)"
 grep -rn 'encrypted\s*=\s*false' --include="*.tf" . 2>/dev/null | sed 's/^/ /'
else
 echo "None"
fi

echo ""
echo "--- Best Practices ---"

echo -n "Variables without description: "
VARS_NO_DESC=$(grep -rn 'variable\s*"' --include="*.tf" . 2>/dev/null | while read -r line; do
 FILE=$(echo "$line" | cut -d: -f1)
 LINE_NUM=$(echo "$line" | cut -d: -f2)
 NEXT_LINES=$(tail -n +$LINE_NUM "$FILE" 2>/dev/null | head -5)
 if ! echo "$NEXT_LINES" | grep -q "description"; then
 echo "$line"
 fi
done | wc -l | tr -d ' ')
echo "$VARS_NO_DESC"

echo -n "Resources without tags: "
NO_TAGS=$(grep -rn 'resource\s*"aws_' --include="*.tf" . 2>/dev/null | while read -r line; do
 FILE=$(echo "$line" | cut -d: -f1)
 if ! grep -q "tags" "$FILE" 2>/dev/null; then
 echo "$line"
 fi
done | wc -l | tr -d ' ')
echo "$NO_TAGS"

echo -n "Missing prevent_destroy: "
grep -rn 'resource\s*"aws_db_instance\|resource\s*"aws_rds_cluster\|resource\s*"aws_s3_bucket\|resource\s*"aws_eks_cluster' --include="*.tf" . 2>/dev/null | while read -r line; do
 FILE=$(echo "$line" | cut -d: -f1)
 if ! grep -q "prevent_destroy" "$FILE" 2>/dev/null; then
 echo "$line"
 fi
done || true
echo ""

echo ""
echo "=========================================="
echo " Review complete"
echo "=========================================="
