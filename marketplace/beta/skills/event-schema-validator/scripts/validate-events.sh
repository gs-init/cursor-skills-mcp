#!/usr/bin/env bash
set -euo pipefail

REPO_PATH="${1:-.}"

echo "=========================================="
echo " Event Schema Validation"
echo " Path: $(cd "$REPO_PATH" && pwd)"
echo " Time: $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
echo "=========================================="

cd "$REPO_PATH"

echo ""
echo "--- Detecting Event Producers ---"
echo "Kinesis put_record calls:"
grep -rn "put_record\|put_records" --include="*.py" --include="*.js" . 2>/dev/null | grep -v test | grep -v node_modules | grep -v __pycache__ | sed 's/^/ /' || echo " None found"

echo ""
echo "Kafka producer calls:"
grep -rn "producer\.send\|\.produce(" --include="*.py" --include="*.js" . 2>/dev/null | grep -v test | grep -v node_modules | grep -v __pycache__ | sed 's/^/ /' || echo " None found"

echo ""
echo "--- Detecting Event Consumers ---"
echo "Kinesis get_records calls:"
grep -rn "get_records\|process_records\|kinesis.*handler" --include="*.py" --include="*.js" . 2>/dev/null | grep -v test | grep -v node_modules | grep -v __pycache__ | sed 's/^/ /' || echo " None found"

echo ""
echo "Kafka consumer calls:"
grep -rn "consumer\.\|\.consume\|\.subscribe" --include="*.py" --include="*.js" . 2>/dev/null | grep -v test | grep -v node_modules | grep -v __pycache__ | sed 's/^/ /' || echo " None found"

echo ""
echo "--- Event Type References ---"
grep -rn "event_type\|eventType\|event\.type" --include="*.py" --include="*.js" --include="*.ts" . 2>/dev/null | grep -v test | grep -v node_modules | grep -v __pycache__ | sed 's/^/ /' || echo " None found"

echo ""
echo "--- Event Schema Definitions ---"
grep -rn "class.*Event\|EventSchema\|event_schema\|schema.*=.*{" --include="*.py" --include="*.js" . 2>/dev/null | grep -v test | grep -v node_modules | grep -v __pycache__ | sed 's/^/ /' || echo " None found"

echo ""
echo "--- Changed Event-Related Files ---"
git diff develop...HEAD --name-only 2>/dev/null | grep -iE "(event|producer|consumer|kinesis|kafka|stream)" | sed 's/^/ /' || echo " No event changes in current branch"

echo ""
echo "=========================================="
echo " Review the above to identify event contracts"
echo "=========================================="
