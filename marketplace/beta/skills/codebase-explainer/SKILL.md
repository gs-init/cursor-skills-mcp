---
name: codebase-explainer
description: Generate architecture documentation, service interaction diagrams, and onboarding guides from your codebase. Use when the user asks to explain a codebase, document architecture, create onboarding docs, generate service maps, or help a new team member understand a repo.
---

# Codebase Explainer

Generates architecture documentation, service interaction diagrams, and onboarding guides by analyzing source code. Helps new engineers ramp up and existing engineers understand unfamiliar services.

## Prerequisites

- Access to the repository or repositories to document
- No special tools required — works from source code analysis

## Workflow

1. **Determine the scope**:
 - Single service deep dive?
 - Multi-service interaction overview?
 - Full platform architecture?
 - Ask the user what level of detail they need

2. **For a single service**, analyze these components:

 **Project structure**:
 ```bash
 find . -type f -not -path "*/.git/*" -not -path "*/node_modules/*" -not -path "*/__pycache__/*" -not -path "*/.venv/*" | head -80
 ```

 **Tech stack detection**:
 ```bash
 ls -la requirements*.txt Pipfile pyproject.toml package.json Gemfile Dockerfile docker-compose*.yml Makefile 2>/dev/null
 ```

 **Entry points**:
 - FastAPI: `app/main.py` — read the app initialization and router includes
 - Rails: `config/routes.rb` — read all route definitions
 - Node.js: `src/index.js` or `server.js` — read the server setup
 - GraphQL: schema files — read type definitions

 **API surface**:
 - Read all route/controller/resolver files
 - List every endpoint with method, path, and purpose

 **Data layer**:
 - Database models/schemas
 - External service calls (HTTP clients, AWS SDK)
 - Event producers/consumers

 **Configuration**:
 - Environment variables (`.env.example`)
 - Config files

3. **Generate the service documentation**:

 ```markdown
 # <Service Name>

 ## Overview
 <1-2 paragraph description of what this service does and why it exists>

 ## Tech Stack
 - **Language**: Python 3.11 / Ruby 2.7 / Node.js 18
 - **Framework**: FastAPI / Rails 6.1 / Express
 - **Database**: PostgreSQL / Redis / none
 - **Message Broker**: Kinesis / MSK / none
 - **Cloud Services**: S3, CloudWatch, ...

 ## Architecture
 <How the service is structured internally>

 ```
 app/
 ├── main.py # FastAPI app entry point
 ├── config.py # Environment-based configuration
 ├── routes/ # API endpoint handlers
 ├── services/ # Business logic layer
 ├── models/ # Data models / schemas
 └── utils/ # Shared utilities
 ```

 ## API Endpoints
 | Method | Path | Description |
 |--------|------|-------------|
 | GET | /health | Health check |
 | POST | /api/v1/... | ... |

 ## Dependencies
 ### Upstream (services that call this)
 - <service> — <why>

 ### Downstream (services this calls)
 - <service> — <why>

 ### External
 - <AWS service / third-party API> — <why>

 ## Data Flow
 <How data moves through this service>

 ## Environment Variables
 | Variable | Required | Description |
 |----------|----------|-------------|
 | <VAR> | Yes | <description> |

 ## Running Locally
 ```bash
 <steps to run the service locally>
 ```

 ## Common Tasks
 - **Add a new endpoint**: <where and how>
 - **Add a database migration**: <where and how>
 - **Run tests**: <command>
 ```

4. **For multi-service interactions**, trace the data flow:

 Read the caller service to find HTTP clients, gRPC calls, event producers:
 ```bash
 grep -rn "requests\.\|httpx\.\|fetch(\|axios\.\|aiohttp" --include="*.py" --include="*.js" --include="*.ts" . 2>/dev/null | grep -v test | grep -v node_modules
 ```

 Build a service interaction diagram (text-based):
 ```
 User Request
 │
 ▼
 proxy (routing)
 │
 ▼
 graphql-gateway (GraphQL)
 ├── GET /api/content → catalog-api
 ├── GET /api/recommend → recommendation-api
 │ └── reads ml-serving artifacts
 ├── GET /api/visitor → analytics-edge
 │ └── writes to Kinesis → event-processor → Snowflake
 └── GET /api/media → media-service
 └── reads S3 via CloudFront
 ```

5. **For full platform architecture**:

 Use your service map:

 ```
 External clients
      │
      ▼
 edge-proxy ──► graphql-gateway (GraphQL)
      │              │
      │              ├──► catalog-api (example REST)
      │              ├──► recommendation-api ──► ml-serving
      │              ├──► media-service (CDN / objects)
      │              └──► analytics-edge ──► streams ──► event-processor ──► warehouse
      │
 web-frontend (SPA)
      │
      ▼
 data stores (Postgres, Redis, object storage — as applicable)

 integrations-api (third parties)     llm-gateway (LLM / agents)
 ```

Replace names above with **the reader’s actual** services; this is only a layout template.

6. **Generate onboarding guide** for new engineers:
 ```markdown
 # Engineering onboarding

 ## Architecture Overview
 <platform diagram and explanation>

 ## Getting Started
 1. Clone the repos you'll work on
 2. Set up local environment
 3. Understand the service you're assigned to
 4. Run the service locally
 5. Make your first change

 ## Key Concepts
 - <domain concept 1>
 - <domain concept 2>

 ## Common Workflows
 - Creating a PR: use the `create-pr` skill
 - Preparing a release: use the `release-prep` skill
 - Debugging production: use the `incident-responder` skill
 ```

7. **Present the documentation** to the user and ask if they want:
 - More detail on any section
 - A diagram exported as text/mermaid
 - The docs saved to a file in the repo

## Rules

- Generate documentation from actual code, not assumptions
- Always verify endpoint lists by reading route files (don't guess)
- Service interactions should be traced through actual HTTP calls, not inferred
- Keep diagrams text-based (ASCII or Mermaid) so they render in markdown
- Don't document internal implementation details unless the user asks for a deep dive
- If a service has a README, read it but verify it's up to date against the code
- Documentation should be useful to someone who has never seen the codebase
