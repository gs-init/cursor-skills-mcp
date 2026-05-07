---
name: runbook-generator
description: Generate operational runbooks for internal services with health checks, escalation paths, and troubleshooting steps. Use when the user asks to create a runbook, document operations procedures, write on-call docs, or create troubleshooting guides.
---

# Runbook Generator

Creates operational runbooks for internal services — health checks, common failure modes, troubleshooting steps, escalation paths, and recovery procedures. Reduces tribal knowledge and speeds up on-call response.

## Prerequisites

- Access to the service source code
- Understanding of the service's infrastructure (EKS namespace, AWS resources)

## Workflow

1. **Gather service information**:

 Ask the user for:
 - Service name
 - EKS namespace
 - Team/owner
 - On-call contact or escalation channel

 Then analyze the codebase:
 ```bash
 # Detect health endpoints
 grep -rn "health\|readiness\|liveness" --include="*.py" --include="*.js" --include="*.rb" --include="*.yaml" . 2>/dev/null | head -20

 # Detect dependencies
 grep -rn "redis\|postgres\|kinesis\|s3\|sqs\|openai\|snowflake" --include="*.py" --include="*.js" --include="*.rb" . 2>/dev/null | grep -v test | grep -v node_modules | head -30

 # Detect environment variables
 cat .env.example 2>/dev/null || grep -rn "os\.environ\|process\.env\|ENV\[" --include="*.py" --include="*.js" --include="*.rb" . 2>/dev/null | head -20
 ```

2. **Generate the runbook** using this template:

 ```markdown
 # <Service Name> — Operational Runbook

 **Owner**: <team>
 **On-Call**: <contact/channel>
 **Namespace**: <EKS namespace>
 **Last Updated**: <date>

 ---

 ## Service Overview

 <1-2 sentences about what this service does>

 **Stack**: <language/framework>
 **Port**: <port>
 **Health Endpoint**: <path>

 ---

 ## Health Checks

 ### Quick Health Check
 ```bash
 kubectl exec -n <ns> <pod> -- curl -s localhost:<port>/health
 ```

 ### Pod Status
 ```bash
 kubectl get pods -n <ns> -l app=<service>
 kubectl top pods -n <ns> -l app=<service>
 ```

 ### Expected Healthy State
 - Pods: <N> replicas running
 - CPU: < <X>m average
 - Memory: < <X>Mi average
 - Health endpoint returns: `{"status": "healthy"}`

 ---

 ## Dependencies

 | Dependency | Type | Health Check | Impact if Down |
 |-----------|------|-------------|---------------|
 | PostgreSQL | Database | `pg_isready -h <host>` | Service non-functional |
 | Redis | Cache | `redis-cli -h <host> ping` | Degraded performance |
 | S3 | Storage | `aws s3 ls <bucket>` | Content unavailable |
 | <upstream> | Service | `curl <url>/health` | Feature X broken |

 ---

 ## Common Issues & Troubleshooting

 ### Issue: Pods in CrashLoopBackOff
 **Symptoms**: Pod restarts repeatedly, service unavailable
 **Diagnosis**:
 ```bash
 kubectl describe pod <pod> -n <ns>
 kubectl logs <pod> -n <ns> --previous
 ```
 **Common Causes**:
 - Missing environment variable → check ConfigMap/Secret
 - Database unreachable → check RDS status
 - Bad deploy → check recent rollout
 **Resolution**:
 ```bash
 # Rollback to previous version
 kubectl rollout undo deployment/<service> -n <ns>
 ```

 ### Issue: High Error Rate (5xx)
 **Symptoms**: Elevated 5xx responses, users seeing errors
 **Diagnosis**:
 ```bash
 kubectl logs -n <ns> -l app=<service> --tail=100 | grep -i error
 ```
 **Common Causes**:
 - Downstream service unavailable
 - Database connection pool exhausted
 - OOM kills (check memory usage)
 **Resolution**:
 - Check downstream dependencies
 - Scale up: `kubectl scale deployment/<service> -n <ns> --replicas=<N>`
 - If OOM: increase memory limits

 ### Issue: High Latency
 **Symptoms**: Slow API responses, timeouts
 **Diagnosis**:
 ```bash
 kubectl top pods -n <ns> -l app=<service>
 kubectl logs -n <ns> -l app=<service> --tail=100 | grep -i "slow\|timeout"
 ```
 **Common Causes**:
 - Database slow queries
 - Cache miss storm (Redis down/cold)
 - CPU throttling
 **Resolution**:
 - Check database query performance
 - Verify Redis connectivity
 - Scale horizontally or increase CPU limits

 ### Issue: Out of Memory (OOM)
 **Symptoms**: Pods killed with OOMKilled status
 **Diagnosis**:
 ```bash
 kubectl get events -n <ns> --field-selector reason=OOMKilling
 kubectl describe pod <pod> -n <ns> | grep -A5 "Last State"
 ```
 **Resolution**:
 - Increase memory limits in deployment manifest
 - Investigate memory leak if recurring

 ---

 ## Scaling

 ### Manual Scale
 ```bash
 kubectl scale deployment/<service> -n <ns> --replicas=<N>
 ```

 ### Verify HPA
 ```bash
 kubectl get hpa -n <ns>
 ```

 ---

 ## Deployment

 ### Check Current Version
 ```bash
 kubectl get deployment/<service> -n <ns> -o jsonpath='{.spec.template.spec.containers[0].image}'
 ```

 ### Rollback
 ```bash
 kubectl rollout undo deployment/<service> -n <ns>
 kubectl rollout status deployment/<service> -n <ns>
 ```

 ### View Rollout History
 ```bash
 kubectl rollout history deployment/<service> -n <ns>
 ```

 ---

 ## Escalation

 | Level | Contact | When |
 |-------|---------|------|
 | L1 | On-call engineer | First response |
 | L2 | Team lead | > 15 min unresolved |
 | L3 | Platform team | Infrastructure issue |

 ---

 ## Monitoring & Alerts

 | Alert | Condition | Action |
 |-------|----------|--------|
 | High Error Rate | > 5% 5xx for 5 min | Check logs, scale, rollback |
 | High Latency | p99 > 5s for 5 min | Check dependencies, scale |
 | Pod Restarts | > 3 restarts in 10 min | Check logs, rollback |
 | Memory > 90% | For 5 min | Scale or increase limits |
 ```

3. **Customize for the specific service** based on code analysis:
 - Add service-specific endpoints and their expected behavior
 - Add service-specific failure modes (e.g., OpenAI rate limits for llm-gateway)
 - Add data recovery procedures for stateful services
 - Add dependency-specific troubleshooting

4. **Add service-specific sections** for internal services:

 **For `ingestion-api` / `metadata-api`**: Add content pipeline troubleshooting (S3 events, processing queue)
 **For `recommendation-api` / `ml-serving`**: Add model serving issues (stale models, cache invalidation)
 **For `analytics-edge` / `event-processor`**: Add event pipeline troubleshooting (Kinesis lag, consumer checkpoints)
 **For `integrations-api`**: Add integration troubleshooting (external API failures, rate limits)
 **For `llm-gateway`**: Add LLM-specific issues (OpenAI outages, prompt failures, token limits)
 **For `catalog-api`**: Add Rails-specific issues (migration locks, asset compilation)
 **For `graphql-gateway`**: Add GraphQL-specific issues (schema stitching, resolver timeouts)

5. **Present the runbook** and ask if the user wants to:
 - Save it as a file in the repo (`docs/runbook.md`)
 - Add more service-specific troubleshooting sections
 - Generate runbooks for additional services

## Rules

- Runbooks must be actionable — every issue should have copy-pasteable diagnostic commands
- Include both diagnosis AND resolution steps for every common issue
- Commands should work as-is (with placeholder values clearly marked as `<value>`)
- Escalation paths are mandatory — on-call should never be stuck without a next step
- Keep the runbook focused on operations — not development or architecture docs
- Test all kubectl commands against the actual namespace naming convention
- Update the "Last Updated" date whenever the runbook is regenerated
- If the service has known recurring issues, those should be the first troubleshooting entries
