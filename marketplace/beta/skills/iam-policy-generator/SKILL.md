---
name: iam-policy-generator
description: Generate least-privilege IAM policies by analyzing service code for AWS SDK calls. Use when the user asks to create IAM policies, review IAM permissions, generate least-privilege policies, or audit service permissions.
---

# IAM Policy Generator

Generates least-privilege AWS IAM policies by analyzing service code for AWS SDK calls. Maps SDK method calls to the minimal IAM actions required.

## Prerequisites

- Access to the service source code
- Understanding of which AWS resources the service accesses

## Scripts

**analyze-aws-calls.sh** — Scans Python/Node.js code for AWS SDK calls and maps them to IAM actions.

```bash
bash <skill-path>/scripts/analyze-aws-calls.sh [path-to-repo]
```

## Workflow

1. **Identify AWS SDK usage** in the codebase:

 Python (boto3):
 ```bash
 grep -rn "boto3\.\|\.client(\|\.resource(" --include="*.py" . 2>/dev/null | grep -v test | grep -v __pycache__
 ```

 Node.js (AWS SDK):
 ```bash
 grep -rn "AWS\.\|@aws-sdk\|new S3\|new SQS\|new Kinesis" --include="*.js" --include="*.ts" . 2>/dev/null | grep -v node_modules | grep -v test
 ```

2. **Extract all AWS API calls** per service:

 Python boto3 patterns:
 ```bash
 grep -rn "\.\(put_object\|get_object\|list_objects\|delete_object\|send_message\|receive_message\|put_record\|get_records\|describe_\|create_\|delete_|update_\)" --include="*.py" . 2>/dev/null | grep -v test
 ```

3. **Map SDK calls to IAM actions** using this reference:

 ### S3
 | SDK Call | IAM Action |
 |----------|-----------|
 | `put_object` | `s3:PutObject` |
 | `get_object` | `s3:GetObject` |
 | `list_objects_v2` | `s3:ListBucket` |
 | `delete_object` | `s3:DeleteObject` |
 | `head_object` | `s3:GetObject` |
 | `copy_object` | `s3:GetObject` (source) + `s3:PutObject` (dest) |
 | `generate_presigned_url` (GET) | `s3:GetObject` |
 | `generate_presigned_url` (PUT) | `s3:PutObject` |

 ### Kinesis
 | SDK Call | IAM Action |
 |----------|-----------|
 | `put_record` | `kinesis:PutRecord` |
 | `put_records` | `kinesis:PutRecords` |
 | `get_records` | `kinesis:GetRecords` |
 | `get_shard_iterator` | `kinesis:GetShardIterator` |
 | `describe_stream` | `kinesis:DescribeStream` |
 | `list_shards` | `kinesis:ListShards` |

 ### SQS
 | SDK Call | IAM Action |
 |----------|-----------|
 | `send_message` | `sqs:SendMessage` |
 | `receive_message` | `sqs:ReceiveMessage` |
 | `delete_message` | `sqs:DeleteMessage` |
 | `get_queue_url` | `sqs:GetQueueUrl` |

 ### Secrets Manager
 | SDK Call | IAM Action |
 |----------|-----------|
 | `get_secret_value` | `secretsmanager:GetSecretValue` |
 | `create_secret` | `secretsmanager:CreateSecret` |

 ### SSM Parameter Store
 | SDK Call | IAM Action |
 |----------|-----------|
 | `get_parameter` | `ssm:GetParameter` |
 | `get_parameters` | `ssm:GetParameters` |
 | `put_parameter` | `ssm:PutParameter` |

 ### CloudWatch
 | SDK Call | IAM Action |
 |----------|-----------|
 | `put_metric_data` | `cloudwatch:PutMetricData` |
 | `put_log_events` | `logs:PutLogEvents` |

4. **Identify resource ARNs** — scope permissions to specific resources:
 - Check config files for bucket names, stream names, queue URLs
 - Check environment variables for resource references
 - Use wildcards only where the resource is dynamic

 ```
 arn:aws:s3:::example-app-content-* (scoped to PF buckets)
 arn:aws:kinesis:us-east-1:ACCOUNT:stream/pf-* (scoped to PF streams)
 ```

5. **Generate the IAM policy**:

 ```json
 {
 "Version": "2012-10-17",
 "Statement": [
 {
 "Sid": "S3ContentAccess",
 "Effect": "Allow",
 "Action": [
 "s3:GetObject",
 "s3:PutObject"
 ],
 "Resource": "arn:aws:s3:::example-app-content-bucket/*"
 },
 {
 "Sid": "KinesisEventPublish",
 "Effect": "Allow",
 "Action": [
 "kinesis:PutRecord",
 "kinesis:PutRecords"
 ],
 "Resource": "arn:aws:kinesis:*:*:stream/example-events-stream"
 }
 ]
 }
 ```

6. **Compare against existing policy** (if available):
 ```bash
 aws iam get-role-policy --role-name <role> --policy-name <policy>
 aws iam list-attached-role-policies --role-name <role>
 ```

 Identify:
 - Permissions granted but never used (over-privileged)
 - Permissions needed but not granted (under-privileged)
 - Wildcard actions that can be scoped down

7. **Generate the Terraform equivalent**:

 ```hcl
 resource "aws_iam_policy" "service_policy" {
 name = "${var.service_name}-policy"
 description = "Least-privilege policy for ${var.service_name}"

 policy = jsonencode({
 Version = "2012-10-17"
 Statement = [
 {
 Sid = "S3ContentAccess"
 Effect = "Allow"
 Action = ["s3:GetObject", "s3:PutObject"]
 Resource = "arn:aws:s3:::${var.content_bucket}/*"
 }
 ]
 })
 }
 ```

8. **Present the policy** with documentation:

 ```markdown
 ## IAM Policy for <service-name>

 ### AWS Services Used
 | Service | Operations | Resource |
 |---------|-----------|----------|
 | S3 | Read, Write | content-bucket |
 | Kinesis | Write | events-stream |

 ### Generated Policy
 <JSON policy>

 ### Terraform Resource
 <HCL code>

 ### Notes
 - <any resource ARNs that need to be confirmed>
 - <any permissions that might be conditional>
 ```

## Rules

- NEVER grant `*` actions unless absolutely justified — always scope to specific actions
- NEVER grant `*` resources unless the service genuinely needs access to all resources of that type
- Always add `Sid` descriptions to each statement for auditability
- Separate read and write permissions into different statements
- If the code uses a broadly-permissioned SDK client, only grant what's actually called
- Cross-reference with the service's actual resource names (from config/env vars)
- Include a condition key where appropriate (e.g., `aws:RequestedRegion` for region locking)
- Generated policies should be validated with `aws iam simulate-custom-policy` when possible
