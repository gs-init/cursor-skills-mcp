---
name: incident-responder
description: Guide structured incident triage and response for internal services. Use when the user reports a production incident, outage, service degradation, high error rate, or asks for help debugging a live issue.
---

# Incident Responder

Guides structured incident triage, diagnosis, and resolution for microservices platforms. Knows the service map, common failure modes, and how to gather diagnostic information.

## Prerequisites

- AWS CLI configured with appropriate credentials (`aws sts get-caller-identity`)
- `kubectl` configured for the relevant EKS cluster
- Access to CloudWatch, EKS, and relevant AWS services

## Scripts

**triage.sh** — Gathers health status, recent pod restarts, and error logs for a given service.

```bash
bash <skill-path>/scripts/triage.sh <service-name> [namespace]
```

## Example service map (customize for your estate)

Use this to identify which service(s) are likely affected:

| Domain | Services | Dependencies |
|--------|----------|-------------|
| Content ingestion & processing | `ingestion-api`, `metadata-api` | S3, Kinesis, ElastiCache |
| Content recommendations | `recommendation-api`, `ml-serving` | ElastiCache, ML models, S3 |
| Visitor tracking & analytics | `analytics-edge`, `event-processor` | Kinesis, MSK, Snowflake |
| Integrations (CRM/MAP) | `integrations-api` | External APIs, SQS |
| Content library & UI | `catalog-api`, `web-frontend` | PostgreSQL, Redis |
| API gateway | `graphql-gateway` | All downstream services |
| Media & assets | `media-service` | S3, CloudFront |
| Chat / conversational AI | `llm-gateway` | OpenAI, LangChain, Redis |
| Data warehouse | `warehouse-sync` | Snowflake, S3 |
| Routing | `proxy` | CloudFront, upstream services |

## Workflow

1. **Classify the incident** — Ask the user:
 - What symptoms are they seeing? (errors, latency, downtime, data issues)
 - When did it start?
 - Which environment? (production, staging)
 - Any recent deployments?

2. **Identify affected service(s)** — Using the service map above, narrow down which service(s) are likely involved based on symptoms:
 - "Content not appearing" → `ingestion-api`, `media-service`, `catalog-api`
 - "Recommendations broken" → `recommendation-api`, `ml-serving`
 - "Tracking not working" → `analytics-edge`, `event-processor`, Kinesis
 - "API errors / 5xx" → `graphql-gateway`, then check downstream
 - "Integration failures" → `integrations-api`
 - "Chat not responding" → `llm-gateway`
 - "Analytics missing" → `warehouse-sync`, `event-processor`, Snowflake
 - "Assets not loading" → `media-service`, CloudFront, S3

3. **Run triage script** for each suspected service:
 ```bash
 bash <skill-path>/scripts/triage.sh <service-name>
 ```

4. **Check recent deployments**:
 ```bash
 kubectl -n <namespace> rollout history deployment/<service-name>
 kubectl -n <namespace> describe deployment/<service-name> | grep -A5 "Events"
 ```

5. **Check infrastructure dependencies**:
 - **EKS pods**: `kubectl get pods -n <namespace> | grep <service>`
 - **Pod logs**: `kubectl logs -n <namespace> <pod-name> --tail=200`
 - **Pod events**: `kubectl describe pod <pod-name> -n <namespace>`
 - **Node pressure**: `kubectl top nodes`
 - **ElastiCache**: `aws elasticache describe-cache-clusters --show-cache-node-info`
 - **Kinesis lag**: `aws kinesis describe-stream --stream-name <stream>`

6. **Check application health endpoints**:
 All FastAPI services expose `/health`. Test with:
 ```bash
 kubectl exec -n <namespace> <pod-name> -- curl -s localhost:8000/health
 ```

7. **Analyze error patterns** — Look for:
 - OOM kills: `kubectl get events -n <namespace> --field-selector reason=OOMKilling`
 - CrashLoopBackOff: `kubectl get pods -n <namespace> | grep CrashLoop`
 - Connection refused / timeouts to dependencies
 - Rate limiting from external APIs (`integrations-api`)

8. **Determine root cause** and present findings:
 - What failed and why
 - Blast radius (which users/features are affected)
 - Whether it's a code issue, infra issue, or dependency issue

9. **Suggest remediation**:
 - **Bad deploy** → rollback: `kubectl -n <namespace> rollout undo deployment/<service>`
 - **Resource exhaustion** → scale: `kubectl -n <namespace> scale deployment/<service> --replicas=<N>`
 - **Dependency failure** → check upstream service or external API status
 - **Data issue** → identify scope and whether manual correction is needed

10. **Generate incident report** using this template:

```markdown
## Incident Report

**Date**: <date>
**Duration**: <start> - <end>
**Severity**: P1 / P2 / P3
**Affected Services**: <list>
**Impact**: <user-facing impact>

### Timeline
- HH:MM — <event>
- HH:MM — <event>

### Root Cause
<description>

### Resolution
<what was done to fix it>

### Action Items
- [ ] <preventive measure>
- [ ] <monitoring improvement>
- [ ] <follow-up task>
```

## Common Failure Patterns

| Pattern | Likely Cause | Quick Fix |
|---------|-------------|-----------|
| Pods in CrashLoopBackOff | Bad deploy, missing env var, OOM | Rollback deployment |
| 5xx from federation | Downstream service unhealthy | Check federation → downstream |
| Kinesis consumer lag growing | Consumer crash or slow processing | Check `event-processor`, restart consumers |
| Content not indexing | `ingestion-api` processing failure | Check S3 events, processing queue |
| Stale recommendations | `ml-serving` not updating | Check model training pipeline |
| Chat timeouts | OpenAI rate limits or outage | Check OpenAI status, rate limit config |

## Rules

- NEVER run destructive commands (delete pods, drop databases, truncate queues) without explicit user confirmation
- Always check recent deployments first — the most common cause is a bad deploy
- Present findings before suggesting remediation — let the user decide
- If the issue is in production, prioritize speed: rollback first, investigate later
- Always suggest adding monitoring/alerting as a follow-up action item
- Log all commands run during triage for the incident report
- If unsure about blast radius, assume the worst and communicate that
