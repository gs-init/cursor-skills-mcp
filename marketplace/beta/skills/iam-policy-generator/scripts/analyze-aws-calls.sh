#!/usr/bin/env bash
set -euo pipefail

REPO_PATH="${1:-.}"

echo "=========================================="
echo " AWS SDK Call Analysis"
echo " Path: $(cd "$REPO_PATH" && pwd)"
echo " Time: $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
echo "=========================================="

cd "$REPO_PATH"

echo ""
echo "--- Detecting AWS SDK Usage ---"

echo ""
echo "Python (boto3) clients:"
grep -rn "boto3\.\(client\|resource\)" --include="*.py" . 2>/dev/null | grep -v test | grep -v __pycache__ | grep -v .venv | sed 's/^/ /' || echo " None found"

echo ""
echo "Node.js (AWS SDK) clients:"
grep -rn "new AWS\.\|@aws-sdk/" --include="*.js" --include="*.ts" . 2>/dev/null | grep -v node_modules | grep -v test | sed 's/^/ /' || echo " None found"

echo ""
echo "--- S3 Operations ---"
grep -rn "\.\(put_object\|get_object\|list_objects\|delete_object\|head_object\|copy_object\|upload_file\|download_file\|generate_presigned\)" --include="*.py" . 2>/dev/null | grep -v test | grep -v __pycache__ | sed 's/^/ /' || echo " None found"

echo ""
echo "--- Kinesis Operations ---"
grep -rn "\.\(put_record\|put_records\|get_records\|get_shard_iterator\|describe_stream\|list_shards\)" --include="*.py" . 2>/dev/null | grep -v test | grep -v __pycache__ | sed 's/^/ /' || echo " None found"

echo ""
echo "--- SQS Operations ---"
grep -rn "\.\(send_message\|receive_message\|delete_message\|get_queue_url\|purge_queue\)" --include="*.py" . 2>/dev/null | grep -v test | grep -v __pycache__ | sed 's/^/ /' || echo " None found"

echo ""
echo "--- Secrets Manager / SSM Operations ---"
grep -rn "\.\(get_secret_value\|get_parameter\|get_parameters\|put_parameter\)" --include="*.py" . 2>/dev/null | grep -v test | grep -v __pycache__ | sed 's/^/ /' || echo " None found"

echo ""
echo "--- CloudWatch Operations ---"
grep -rn "\.\(put_metric_data\|put_log_events\|describe_log_groups\)" --include="*.py" . 2>/dev/null | grep -v test | grep -v __pycache__ | sed 's/^/ /' || echo " None found"

echo ""
echo "--- Other AWS Operations ---"
grep -rn "\.\(describe_\|create_\|delete_\|update_\|list_\)" --include="*.py" . 2>/dev/null | grep "boto3\|client\|resource" | grep -v test | grep -v __pycache__ | head -30 | sed 's/^/ /' || echo " None found"

echo ""
echo "--- Resource References (bucket names, stream names, etc.) ---"
grep -rn "bucket\|stream_name\|queue_url\|table_name\|secret_id" --include="*.py" --include="*.yaml" --include="*.env.example" . 2>/dev/null | grep -v test | grep -v __pycache__ | grep -v node_modules | head -20 | sed 's/^/ /' || echo " None found"

echo ""
echo "=========================================="
echo " Analysis complete — use findings to build IAM policy"
echo "=========================================="
