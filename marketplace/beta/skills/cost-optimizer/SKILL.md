---
name: cost-optimizer
description: Analyze Terraform and Kubernetes configurations for AWS cost savings opportunities. Use when the user asks to reduce cloud costs, optimize spend, right-size resources, find idle resources, or review AWS billing.
---

# Cost Optimizer

Analyzes Terraform and Kubernetes configurations to identify cost reduction opportunities — right-sizing, reserved capacity, spot instances, idle resources, and architectural improvements.

## Prerequisites

- Access to Terraform files (`~/src/terraform`) or K8s manifests
- AWS CLI configured (for current resource utilization data, optional)
- `kubectl` configured (for live cluster metrics, optional)

## Scripts

**analyze-costs.sh** — Scans Terraform and K8s configs for cost optimization opportunities.

```bash
bash <skill-path>/scripts/analyze-costs.sh [path]
```

## Workflow

1. **Determine the scope**:
 - Single service or platform-wide?
 - Terraform (infrastructure) or K8s (workload) or both?
 - Ask the user for any known cost pain points

2. **Analyze Terraform configurations**:

 ### Compute (EC2, EKS)
 - [ ] Instance types are right-sized (not over-provisioned)
 - [ ] Reserved Instances or Savings Plans for stable workloads
 - [ ] Spot instances for fault-tolerant workloads (batch, CI/CD)
 - [ ] EKS managed node groups use mixed instance types
 - [ ] Auto-scaling is configured (not static large fleet)

 Check for over-provisioned instances:
 ```bash
 grep -rn 'instance_type' --include="*.tf" . 2>/dev/null
 ```

 Flag expensive instance types without justification:
 | Instance | Monthly ~Cost | Better Alternative |
 |----------|-------------|-------------------|
 | m5.xlarge | $140 | m5.large if <50% CPU |
 | r5.2xlarge | $365 | r5.xlarge if <50% memory |
 | c5.4xlarge | $490 | Consider Graviton (c6g) for 20% savings |

 ### Storage (S3, EBS)
 - [ ] S3 lifecycle policies for old objects (move to IA, Glacier)
 - [ ] S3 Intelligent-Tiering for unpredictable access patterns
 - [ ] EBS volumes are GP3 (not GP2 — GP3 is cheaper and faster)
 - [ ] Unused EBS snapshots are cleaned up
 - [ ] CloudFront caching reduces S3 request costs

 ### Database (RDS, ElastiCache)
 - [ ] RDS instances are right-sized
 - [ ] RDS Reserved Instances for production databases
 - [ ] ElastiCache node types are appropriate
 - [ ] Read replicas only where needed
 - [ ] Multi-AZ only for production (not staging)

 ### Data Transfer
 - [ ] VPC endpoints for S3, DynamoDB (avoid NAT gateway costs)
 - [ ] CloudFront for content delivery (cheaper than direct S3)
 - [ ] Cross-region transfer minimized

 ### Serverless vs Always-On
 - [ ] Low-traffic services could move to Lambda/Fargate
 - [ ] Scheduled workloads use EventBridge + Lambda (not 24/7 EC2)

3. **Analyze Kubernetes workload costs**:

 If `kubectl` is available:
 ```bash
 kubectl top nodes
 kubectl top pods --all-namespaces --sort-by=memory
 ```

 Check for over-provisioned pods:
 ```bash
 kubectl get pods --all-namespaces -o json | python3 -c "
 import json, sys
 data = json.load(sys.stdin)
 for pod in data['items']:
 name = pod['metadata']['name']
 ns = pod['metadata']['namespace']
 for c in pod['spec'].get('containers', []):
 res = c.get('resources', {})
 req = res.get('requests', {})
 lim = res.get('limits', {})
 if req:
 print(f'{ns}/{name}: requests={req}, limits={lim}')
 "
 ```

 Common K8s cost issues:
 - [ ] Pods requesting much more CPU/memory than they use
 - [ ] Replicas count higher than needed (especially in staging)
 - [ ] No HPA — static replica count for variable-load services
 - [ ] PVC storage over-provisioned

4. **Analyze Kinesis/MSK costs**:
 - [ ] Kinesis shard count matches throughput needs
 - [ ] On-demand mode for variable throughput (vs provisioned)
 - [ ] MSK broker count and instance size are appropriate
 - [ ] Data retention period is not unnecessarily long

5. **Analyze Snowflake costs** (`warehouse-sync`):
 - [ ] Warehouse auto-suspend is configured
 - [ ] Warehouse size matches query complexity
 - [ ] Queries are optimized (no full table scans)
 - [ ] Materialized views for repeated expensive queries

6. **Generate the optimization report**:

 ```markdown
 ## Cost Optimization Report

 **Scope**: <service or platform-wide>
 **Date**: <today>

 ### Summary
 | Category | Current Est. | Optimized Est. | Savings |
 |----------|-------------|---------------|---------|
 | Compute | $X,XXX/mo | $X,XXX/mo | XX% |
 | Storage | $X,XXX/mo | $X,XXX/mo | XX% |
 | Database | $X,XXX/mo | $X,XXX/mo | XX% |
 | Data Transfer | $XXX/mo | $XXX/mo | XX% |

 ### Quick Wins (< 1 day effort)
 1. <change> — saves ~$XXX/mo

 ### Medium Effort (1-5 days)
 1. <change> — saves ~$XXX/mo

 ### Strategic Changes (1+ sprints)
 1. <change> — saves ~$X,XXX/mo

 ### Recommendations by Priority
 | # | Change | Effort | Monthly Savings | Risk |
 |---|--------|--------|----------------|------|
 | 1 | <desc> | Low | $XXX | Low |
 ```

7. **Present findings** with effort-to-savings ratio, prioritized by quick wins first.

## Rules

- NEVER make changes that could cause downtime to save costs — availability is priority #1
- Always distinguish between production and non-production recommendations (staging can be more aggressive)
- Cost estimates are approximate — flag that to the user
- Right-sizing should be based on actual utilization data, not guesswork
- Reserved Instances require commitment — present the break-even analysis
- Spot instances are only appropriate for stateless, fault-tolerant workloads
- Graviton (ARM) instances save ~20% but require application compatibility testing
