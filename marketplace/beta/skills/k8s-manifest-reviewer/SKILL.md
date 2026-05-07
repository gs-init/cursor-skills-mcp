---
name: k8s-manifest-reviewer
description: Review Kubernetes manifests for production readiness, resource configuration, and best practices. Use when the user asks to review K8s manifests, check deployment configs, validate Kubernetes YAML, or audit EKS workloads.
---

# Kubernetes Manifest Reviewer

Reviews Kubernetes manifests for production readiness — resource limits, health probes, security context, disruption budgets, and autoscaling. Tailored to typical EKS deployment patterns.

## Prerequisites

- Kubernetes manifest files (YAML) in the repo
- `kubectl` for live cluster validation (optional)

## Scripts

**review-manifests.sh** — Scans K8s YAML files for common misconfigurations.

```bash
bash <skill-path>/scripts/review-manifests.sh [path-to-manifests]
```

## Workflow

1. **Locate manifest files**:
 ```bash
 find . -name "*.yaml" -o -name "*.yml" | xargs grep -l "apiVersion\|kind:" 2>/dev/null | grep -v node_modules | grep -v .git
 ```

 Also check for Helm charts:
 ```bash
 find . -name "Chart.yaml" -o -name "values.yaml" 2>/dev/null
 ```

2. **Read all manifest files** and categorize by kind (Deployment, Service, Ingress, ConfigMap, etc.)

3. **Review Deployments** (most critical):

 ### Resource Management
 - [ ] `resources.requests` defined for CPU and memory
 - [ ] `resources.limits` defined for CPU and memory
 - [ ] Requests and limits are reasonable (not 10m CPU for a FastAPI service)
 - [ ] Memory limit is not dramatically higher than request (causes node overcommit)

 Recommended defaults for internal services:
 | Service Type | CPU Request | CPU Limit | Memory Request | Memory Limit |
 |-------------|------------|----------|---------------|-------------|
 | FastAPI (`service-*`) | 250m | 1000m | 256Mi | 512Mi |
 | Rails (`catalog-api`) | 500m | 2000m | 512Mi | 1Gi |
 | Node.js (federation, proxy) | 250m | 1000m | 256Mi | 512Mi |
 | ML inference (`ml-serving`) | 500m | 2000m | 1Gi | 2Gi |

 ### Health Probes
 - [ ] `livenessProbe` configured (restarts unhealthy pods)
 - [ ] `readinessProbe` configured (controls traffic routing)
 - [ ] `startupProbe` configured for slow-starting services
 - [ ] Probe paths match actual health endpoints (`/health` for FastAPI)
 - [ ] `initialDelaySeconds` is sufficient for service startup
 - [ ] `periodSeconds` and `timeoutSeconds` are reasonable
 - [ ] Liveness and readiness probes are DIFFERENT (readiness can be stricter)

 ### Replica & Availability
 - [ ] `replicas` >= 2 for production workloads
 - [ ] `strategy.type` is `RollingUpdate` (not `Recreate` unless necessary)
 - [ ] `maxUnavailable` and `maxSurge` are configured
 - [ ] Pod anti-affinity spreads replicas across nodes
 - [ ] `topologySpreadConstraints` for zone distribution

 ### Security Context
 - [ ] `runAsNonRoot: true`
 - [ ] `readOnlyRootFilesystem: true` (where possible)
 - [ ] `allowPrivilegeEscalation: false`
 - [ ] `capabilities.drop: ["ALL"]`
 - [ ] `seccompProfile.type: RuntimeDefault`
 - [ ] Service account with minimal permissions (not `default`)

4. **Review Services**:
 - [ ] Correct `targetPort` matches container port
 - [ ] `type` is appropriate (ClusterIP for internal, LoadBalancer only when needed)
 - [ ] Labels/selectors match the deployment

5. **Review Ingress/Networking**:
 - [ ] TLS configured for external endpoints
 - [ ] Rate limiting annotations present
 - [ ] CORS configured where needed
 - [ ] Path-based routing is correct

6. **Review HPA (Horizontal Pod Autoscaler)**:
 - [ ] Min replicas >= 2 for production
 - [ ] Max replicas have a sensible ceiling
 - [ ] Scaling metric is appropriate (CPU, memory, or custom)
 - [ ] `scaleDown.stabilizationWindowSeconds` prevents flapping

7. **Review PDB (Pod Disruption Budget)**:
 - [ ] PDB exists for all production deployments
 - [ ] `minAvailable` or `maxUnavailable` allows rolling updates
 - [ ] PDB doesn't block node draining (maxUnavailable >= 1)

8. **Review ConfigMaps and Secrets**:
 - [ ] No hardcoded secrets in ConfigMaps
 - [ ] Secrets reference external secret stores (AWS Secrets Manager, ExternalSecrets)
 - [ ] ConfigMaps are mounted as volumes or env vars (not both inconsistently)

9. **Generate the review report**:

 ```markdown
 ## Kubernetes Manifest Review

 **Files Reviewed**: <count>
 **Resources**: <count by kind>

 ### Critical Issues (must fix)
 - <issue>

 ### Warnings (should fix)
 - <issue>

 ### Suggestions
 - <suggestion>

 ### Production Readiness: READY / NOT READY
 <reasoning>
 ```

## Rules

- Every production Deployment MUST have resource limits, health probes, and a PDB
- Never approve manifests with `privileged: true` unless there's a documented exception
- Running as root is a CRITICAL finding
- Missing readiness probes cause traffic to be sent to unready pods — treat as HIGH
- Resource limits that are too low cause OOM kills; too high waste cluster capacity
- Always check that the container port, service targetPort, and probe port are consistent
- For these services, health check paths should be `/health` (FastAPI) or `/healthz`
