---
name: api-contract-validator
description: Validate API contract changes for backward compatibility across internal services. Use when the user asks to check API changes, validate schema compatibility, review OpenAPI or GraphQL changes, or check if an API change will break consumers.
---

# API Contract Validator

Validates OpenAPI and GraphQL schema changes for backward compatibility. Detects breaking changes that could affect downstream consumers in a federated architecture.

## Prerequisites

- Access to the repository with API definitions
- For GraphQL: schema files (`.graphql`, `.gql`) or introspection access
- For REST: OpenAPI/Swagger specs (`.yaml`, `.json`)

## Scripts

**validate-contract.sh** — Compares API schemas between branches and flags breaking changes.

```bash
bash <skill-path>/scripts/validate-contract.sh [base-branch]
```

## Example API topology

Understanding the consumer chain is critical for impact analysis:

```
External Clients
 └── proxy (routing)
 └── graphql-gateway (GraphQL gateway)
 ├── catalog-api (Rails REST)
 ├── ingestion-api (FastAPI)
 ├── metadata-api (FastAPI)
 ├── recommendation-api (FastAPI)
 ├── analytics-edge (FastAPI)
 ├── integrations-api (FastAPI)
 ├── media-service (Node REST)
 └── llm-gateway (FastAPI)
```

## Workflow

1. **Detect API definition files**:
 ```bash
 find . -maxdepth 5 \( -name "*.graphql" -o -name "*.gql" -o -name "openapi.*" -o -name "swagger.*" -o -name "schema.*" \) -not -path "*/node_modules/*" -not -path "*/.git/*"
 ```

 Also detect FastAPI routes (auto-generated OpenAPI):
 ```bash
 find . -path "*/routes/*.py" -o -path "*/routers/*.py" -o -path "*/api/*.py" | head -20
 ```

2. **For GraphQL changes** (`graphql-gateway`, services exposing GraphQL):

 Compare schema between branches:
 ```bash
 git diff develop...HEAD -- '*.graphql' '*.gql'
 ```

 Check for breaking changes:
 | Change | Breaking? | Impact |
 |--------|----------|--------|
 | Remove field | YES | Consumers querying that field will fail |
 | Remove type | YES | All queries using that type break |
 | Change field type | YES | Consumers expecting old type get errors |
 | Make nullable field non-nullable | YES | Consumers not handling errors will break |
 | Add required argument | YES | Existing queries missing the arg will fail |
 | Add optional field | NO | Existing queries unaffected |
 | Add optional argument | NO | Existing queries unaffected |
 | Deprecate field | NO | Consumers warned but not broken |

3. **For REST/FastAPI changes**:

 Compare route definitions between branches:
 ```bash
 git diff develop...HEAD -- '*/routes/*' '*/routers/*' '*/api/*'
 ```

 Check for breaking changes:
 | Change | Breaking? | Impact |
 |--------|----------|--------|
 | Remove endpoint | YES | Consumers calling it get 404 |
 | Change URL path | YES | Consumers using old path get 404 |
 | Remove request field | YES | Consumers sending it may get errors |
 | Change response shape | YES | Consumers parsing old shape break |
 | Add required request field | YES | Existing requests missing it fail |
 | Change HTTP method | YES | Consumers using old method get 405 |
 | Add optional request field | NO | Existing requests unaffected |
 | Add response field | NO | Consumers ignoring unknown fields unaffected |
 | Add new endpoint | NO | No existing consumers |

4. **For Rails API changes** (`catalog-api`):
 ```bash
 git diff develop...HEAD -- config/routes.rb app/controllers/ app/serializers/
 ```

5. **Identify affected consumers** using the topology above:
 - If `ingestion-api` API changes → check `graphql-gateway` resolvers
 - If `graphql-gateway` schema changes → check `web-frontend` GraphQL queries
 - If `catalog-api` API changes → check `graphql-gateway` data sources

6. **Generate compatibility report**:

 ```markdown
 ## API Contract Review

 **Service**: <name>
 **API Type**: REST / GraphQL
 **Files Changed**: <count>

 ### Breaking Changes
 - **[BREAKING]** <endpoint/field>: <description>
 - **Consumers affected**: <list>
 - **Migration**: <what consumers need to change>

 ### Non-Breaking Changes
 - **[SAFE]** <endpoint/field>: <description>

 ### Deprecations
 - **[DEPRECATED]** <endpoint/field>: <sunset date/version>

 ### Recommendation
 <SAFE TO DEPLOY / NEEDS CONSUMER MIGRATION / COORDINATE WITH TEAMS>
 ```

7. **Suggest migration strategy** for breaking changes:
 - Add new endpoint/field alongside old one
 - Deploy consumers first to read from both
 - Remove old endpoint/field in a follow-up release
 - Version the API if the change is significant

## Rules

- Breaking changes are NEVER acceptable without a migration plan
- Always identify which consumers are affected before approving
- For `graphql-gateway` schema changes, the blast radius is the entire frontend — treat with extra care
- Recommend additive changes (add new, deprecate old) over in-place modifications
- If a breaking change is unavoidable, require coordinated deployment with all consumers
- GraphQL field deprecation should use the `@deprecated` directive with a reason
