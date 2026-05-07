---
name: log-analyzer
description: Analyze application logs to identify error patterns, correlate across internal services, and suggest fixes. Use when the user asks to check logs, investigate errors, find error patterns, debug a service, or analyze CloudWatch or EKS logs.
---

# Log Analyzer

Parses and analyzes logs from internal services — identifies error patterns, correlates issues across microservices, and suggests targeted fixes.

## Prerequisites

- `kubectl` configured for EKS cluster access (for pod logs)
- AWS CLI configured (for CloudWatch logs)
- Or: local log files to analyze

## Scripts

**collect-logs.sh** — Gathers recent error logs from a service via kubectl or CloudWatch.

```bash
bash <skill-path>/scripts/collect-logs.sh <service-name> [namespace] [minutes-back]
```

## Example logging conventions

| Service Stack | Log Format | Location |
|--------------|-----------|----------|
| FastAPI (`service-*`) | JSON structured (uvicorn) | stdout → CloudWatch via Fluent Bit |
| Rails (`catalog-api`) | Rails logger (text) | stdout → CloudWatch |
| Node.js (`graphql-gateway`, etc.) | JSON structured | stdout → CloudWatch |
| Kinesis consumers | JSON structured | stdout → CloudWatch |

## Workflow

1. **Determine the log source**:
 - **Live pods**: `kubectl logs -n <ns> <pod> --tail=500`
 - **CloudWatch**: `aws logs filter-log-events --log-group-name <group>`
 - **Local file**: read the file directly
 - Ask the user which source to use

2. **Run the collection script** (for EKS logs):
 ```bash
 bash <skill-path>/scripts/collect-logs.sh <service-name> <namespace> 30
 ```

3. **Collect logs** from the appropriate source:

 **EKS pods** (most common):
 ```bash
 # Get all pods for the service
 kubectl get pods -n <ns> -l app=<service> --no-headers

 # Tail error logs from all pods
 for pod in $(kubectl get pods -n <ns> -l app=<service> -o jsonpath='{.items[*].metadata.name}'); do
 echo "=== $pod ==="
 kubectl logs -n <ns> "$pod" --tail=200 --since=30m 2>/dev/null | grep -iE "(error|exception|traceback|fatal|critical|warn)"
 done
 ```

 **CloudWatch**:
 ```bash
 aws logs filter-log-events \
 --log-group-name "/eks/<cluster>/<service>" \
 --filter-pattern "ERROR" \
 --start-time $(date -d '30 minutes ago' +%s000 2>/dev/null || date -v-30M +%s000) \
 --limit 100
 ```

4. **Parse and categorize errors**:

 Group errors by type and frequency:
 ```
 | Error Type | Count | First Seen | Last Seen | Example |
 |-----------|-------|-----------|----------|---------|
 | ConnectionRefusedError | 42 | 10:15 | 10:45 | redis://cache:6379 |
 | TimeoutError | 15 | 10:20 | 10:40 | POST /api/recommend |
 ```

5. **Identify common organization-specific error patterns**:

 | Pattern | Likely Cause | Service(s) | Fix |
 |---------|-------------|-----------|-----|
 | `ConnectionRefusedError: redis` | ElastiCache down or connection pool exhausted | `recommendation-api`, `ingestion-api` | Check ElastiCache status, connection pool config |
 | `botocore.exceptions.ClientError` | AWS API error (permissions, throttling, resource not found) | Python / AWS workloads | Check IAM role, API limits, resource existence |
 | `asyncio.TimeoutError` | Downstream service slow or unreachable | FastAPI services | Check downstream health, increase timeout |
 | `sqlalchemy.exc.OperationalError` | Database connection failed or pool exhausted | Services with DB | Check RDS status, connection pool size |
 | `openai.error.RateLimitError` | OpenAI API rate limit hit | `llm-gateway` | Check rate limit config, implement backoff |
 | `kafka.errors.NoBrokersAvailable` | MSK cluster unreachable | `event-processor` | Check MSK status, security groups |
 | `ActiveRecord::ConnectionNotEstablished` | PostgreSQL down or pool exhausted | `catalog-api` | Check RDS, connection pool (puma threads) |
 | `GraphQLError` | Schema mismatch or resolver failure | `graphql-gateway` | Check downstream service schema |
 | `OOMKilled` | Container exceeded memory limit | Any | Increase memory limits or fix memory leak |
 | `CrashLoopBackOff` | Startup failure (missing env var, bad config) | Any | Check pod events, recent deploys |

6. **Correlate across services**:
 If errors suggest cross-service issues (e.g., federation timeout → downstream 5xx):
 ```bash
 # Check the downstream service at the same time window
 kubectl logs -n <ns> -l app=<downstream-service> --since=30m | grep -iE "error|exception" | tail -50
 ```

 Build a correlation timeline:
 ```
 10:15 — recommendation-api: ConnectionRefusedError to Redis
 10:15 — graphql-gateway: TimeoutError calling recommendation-api
 10:16 — web-frontend: GraphQL error "recommendations unavailable"
 ```

7. **Analyze error trends**:
 - Is the error rate increasing, stable, or decreasing?
 - Did it start at a specific time? (correlate with deployments)
 - Is it affecting all pods or just one? (pod-specific vs systemic)
 - Is it intermittent or continuous?

8. **Generate the analysis report**:

 ```markdown
 ## Log Analysis Report

 **Service**: <name>
 **Time Window**: <start> — <end>
 **Log Source**: EKS / CloudWatch / file

 ### Error Summary
 | Error | Count | Severity | Trend |
 |-------|-------|----------|-------|
 | <type> | <n> | HIGH | Increasing |

 ### Root Cause Analysis
 <description of what's likely happening>

 ### Cross-Service Correlation
 <timeline if multiple services affected>

 ### Recommendations
 1. <immediate action>
 2. <follow-up investigation>
 3. <monitoring improvement>
 ```

## Rules

- NEVER expose sensitive data from logs (PII, tokens, passwords) — redact before presenting
- Always include timestamps when reporting errors — timing is critical for correlation
- If error volume is very high (>1000 lines), sample and summarize rather than listing every line
- Correlate with recent deployments — ask `kubectl rollout history` for the service
- If the user provides a log file, analyze it without requiring cluster access
- Suggest monitoring/alerting improvements for any new error pattern discovered
