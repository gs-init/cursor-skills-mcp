---
name: cloudformation-to-terraform
description: Assist migrating AWS CloudFormation stacks to Terraform modules. Use when the user asks to convert CloudFormation to Terraform, migrate IaC, port CFN templates, or modernize infrastructure code.
---

# CloudFormation to Terraform

Assists migrating AWS CloudFormation stacks to Terraform modules. Maps CFN resources to Terraform equivalents, preserves existing infrastructure through import, and follows your organization's Terraform conventions.

## Prerequisites

- CloudFormation template files (YAML or JSON)
- `terraform` CLI installed
- AWS CLI configured with access to the target account
- Existing Terraform repo at `~/src/terraform` (for convention reference)

## Workflow

1. **Gather the CloudFormation source**:
 - Read the template file(s) provided by the user
 - If the user provides a stack name instead, export it:
 ```bash
 aws cloudformation get-template --stack-name <stack-name> --query TemplateBody > cfn-template.yaml
 ```
 - List all resources in the stack:
 ```bash
 aws cloudformation describe-stack-resources --stack-name <stack-name> --query 'StackResources[].{Type:ResourceType,LogicalId:LogicalResourceId,PhysicalId:PhysicalResourceId}' --output table
 ```

2. **Analyze the CloudFormation template**:
 - List all resources, parameters, outputs, and conditions
 - Map dependencies between resources (`DependsOn`, `!Ref`, `!GetAtt`)
 - Identify any custom resources or macros (need special handling)
 - Note any CloudFormation-specific features (StackSets, nested stacks, drift detection)

3. **Map CFN resources to Terraform**:

 Common resource mappings:

 | CloudFormation | Terraform |
 |---------------|-----------|
 | `AWS::EC2::Instance` | `aws_instance` |
 | `AWS::EC2::SecurityGroup` | `aws_security_group` + `aws_security_group_rule` |
 | `AWS::EC2::VPC` | `aws_vpc` |
 | `AWS::ECS::Cluster` | `aws_ecs_cluster` |
 | `AWS::EKS::Cluster` | `aws_eks_cluster` |
 | `AWS::EKS::Nodegroup` | `aws_eks_node_group` |
 | `AWS::ElastiCache::CacheCluster` | `aws_elasticache_cluster` |
 | `AWS::RDS::DBInstance` | `aws_db_instance` |
 | `AWS::S3::Bucket` | `aws_s3_bucket` + policy/versioning/encryption resources |
 | `AWS::IAM::Role` | `aws_iam_role` + `aws_iam_role_policy_attachment` |
 | `AWS::IAM::Policy` | `aws_iam_policy` |
 | `AWS::Lambda::Function` | `aws_lambda_function` |
 | `AWS::Kinesis::Stream` | `aws_kinesis_stream` |
 | `AWS::SQS::Queue` | `aws_sqs_queue` |
 | `AWS::CloudFront::Distribution` | `aws_cloudfront_distribution` |
 | `AWS::Route53::RecordSet` | `aws_route53_record` |
 | `AWS::ElasticLoadBalancingV2::LoadBalancer` | `aws_lb` |
 | `AWS::ElasticLoadBalancingV2::TargetGroup` | `aws_lb_target_group` |
 | `AWS::ElasticLoadBalancingV2::Listener` | `aws_lb_listener` |

4. **Convert parameters to variables**:

 CFN:
 ```yaml
 Parameters:
 Environment:
 Type: String
 Default: production
 AllowedValues: [staging, production]
 ```

 Terraform:
 ```hcl
 variable "environment" {
 type = string
 default = "production"
 description = "Deployment environment"

 validation {
 condition = contains(["staging", "production"], var.environment)
 error_message = "Environment must be staging or production."
 }
 }
 ```

5. **Convert intrinsic functions**:

 | CFN Function | Terraform Equivalent |
 |-------------|---------------------|
 | `!Ref` | `var.<name>` or resource attribute |
 | `!GetAtt` | Resource attribute (`aws_instance.main.id`) |
 | `!Sub` | String interpolation (`"${var.name}"`) |
 | `!Join` | `join()` function |
 | `!Select` | `element()` function |
 | `!Split` | `split()` function |
 | `!If` | Conditional expression (`condition ? true : false`) |
 | `Fn::ImportValue` | `data.terraform_remote_state` or `data.aws_*` |
 | `!FindInMap` | `local` maps with lookups |

6. **Generate Terraform files** following team conventions:
 - `main.tf` — primary resources
 - `variables.tf` — all input variables with descriptions
 - `outputs.tf` — exported values
 - `providers.tf` — AWS provider configuration
 - `backend.tf` — S3 state backend configuration
 - `locals.tf` — local values and computed tags

 Apply standard tags:
 ```hcl
 locals {
 common_tags = {
 Environment = var.environment
 Service = var.service_name
 Team = var.team
 ManagedBy = "terraform"
 MigratedFrom = "cloudformation"
 }
 }
 ```

7. **Generate import commands** for existing resources:
 ```bash
 terraform import aws_s3_bucket.my_bucket <physical-resource-id>
 terraform import aws_iam_role.my_role <role-name>
 ```

 Generate a complete import script:
 ```bash
 #!/bin/bash
 set -euo pipefail
 terraform init
 terraform import aws_s3_bucket.content_bucket example-app-content-bucket
 terraform import aws_iam_role.service_role ingestion-api-role
 # ... one import per resource
 ```

8. **Validate the conversion**:
 ```bash
 terraform fmt -check
 terraform validate
 terraform plan
 ```

 The plan should show NO changes (all resources imported, config matches reality).

9. **Present the migration plan**:
 ```markdown
 ## CloudFormation → Terraform Migration

 **Stack**: <name>
 **Resources**: <count>
 **Complexity**: Low / Medium / High

 ### Resource Mapping
 | CFN Logical ID | CFN Type | Terraform Resource | Import ID |
 |---------------|---------|-------------------|-----------|
 | <id> | <type> | <resource> | <physical-id> |

 ### Manual Steps Required
 - <any resources needing manual intervention>

 ### Import Script
 <generated import commands>

 ### Post-Migration Checklist
 - [ ] `terraform plan` shows no changes
 - [ ] All outputs match CFN stack outputs
 - [ ] Delete CFN stack with `DeletionPolicy: Retain` on all resources
 ```

## Rules

- NEVER delete the CloudFormation stack before Terraform successfully imports all resources
- All CFN resources should have `DeletionPolicy: Retain` before stack deletion
- `terraform plan` MUST show zero changes after import — if it shows changes, the config doesn't match reality
- Always generate import commands — never recreate existing infrastructure
- Custom resources and macros need manual conversion — flag them for the user
- Follow your existing Terraform conventions (check `~/src/terraform` for reference)
- S3 buckets need separate resources in TF (bucket, versioning, encryption, policy) — one CFN resource maps to several TF resources
