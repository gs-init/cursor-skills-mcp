---
name: service-scaffolder
description: Scaffold new microservices with standard project structure and boilerplate. Use when the user asks to create a new service, scaffold a microservice, bootstrap a project, or start a new API.
---

# Service Scaffolder

Scaffolds new microservices following the platform's established patterns — standard directory structure, Dockerfile, Makefile, health checks, CI/CD configuration, and boilerplate code.

## Prerequisites

- Python 3.11+ installed (for FastAPI services)
- Docker installed
- Access to your GitHub organization

## Scripts

**scaffold-service.sh** — Creates the full service directory structure with boilerplate files.

```bash
bash <skill-path>/scripts/scaffold-service.sh <service-name> [stack]
```

Supported stacks: `fastapi` (default), `node`, `rails`

## Workflow

1. **Ask the user** for:
 - Service name (kebab-case, e.g. `analytics-api`)
 - Service purpose (one-sentence description)
 - Stack: FastAPI (default), Node.js, or Rails
 - Does it need a database? (PostgreSQL, Redis, both, neither)
 - Does it consume events? (Kinesis, MSK, neither)
 - Does it expose a public API or internal only?

2. **Run the scaffold script**:
 ```bash
 bash <skill-path>/scripts/scaffold-service.sh <service-name> <stack>
 ```

3. **Generate the project structure** based on stack:

 ### FastAPI Service (default — typical `service-*` or domain-prefixed name)

 ```
 <service-name>/
 ├── app/
 │ ├── __init__.py
 │ ├── main.py # FastAPI app, health endpoint, CORS
 │ ├── config.py # Pydantic settings from env vars
 │ ├── routes/
 │ │ ├── __init__.py
 │ │ └── health.py
 │ ├── models/
 │ │ └── __init__.py
 │ ├── services/
 │ │ └── __init__.py
 │ └── utils/
 │ └── __init__.py
 ├── tests/
 │ ├── __init__.py
 │ ├── conftest.py # Pytest fixtures
 │ └── test_health.py
 ├── Dockerfile
 ├── Makefile
 ├── requirements.txt
 ├── requirements-dev.txt
 ├── .env.example
 ├── .dockerignore
 ├── .gitignore
 └── README.md
 ```

4. **Write the core files**:

 **app/main.py** — Standard FastAPI entrypoint:
 ```python
 from fastapi import FastAPI
 from fastapi.middleware.cors import CORSMiddleware
 from app.config import settings
 from app.routes import health

 app = FastAPI(title=settings.service_name, version="0.1.0")

 app.add_middleware(
 CORSMiddleware,
 allow_origins=settings.allowed_origins,
 allow_methods=["*"],
 allow_headers=["*"],
 )

 app.include_router(health.router)
 ```

 **app/config.py** — Pydantic settings:
 ```python
 from pydantic_settings import BaseSettings

 class Settings(BaseSettings):
 service_name: str = "<service-name>"
 environment: str = "development"
 debug: bool = False
 port: int = 8000
 allowed_origins: list[str] = ["*"]

 class Config:
 env_file = ".env"

 settings = Settings()
 ```

 **app/routes/health.py** — Health check (matches platform convention):
 ```python
 from fastapi import APIRouter

 router = APIRouter()

 @router.get("/health")
 async def health_check():
 return {"status": "healthy"}
 ```

 **Dockerfile** — Hardened, multi-stage (follows docker-hardener standards):
 ```dockerfile
 FROM python:3.11-slim AS builder
 WORKDIR /build
 COPY requirements.txt .
 RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

 FROM python:3.11-slim
 RUN groupadd -r app && useradd -r -g app -d /app -s /sbin/nologin app
 COPY --from=builder /install /usr/local
 WORKDIR /app
 COPY --chown=app:app . .
 USER app
 EXPOSE 8000
 HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
 CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://localhost:8000/health')"]
 CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
 ```

 **Makefile** — Standard targets:
 ```makefile
 .PHONY: run test lint build

 run:
 	uvicorn app.main:app --reload --port 8000

 test:
 	pytest tests/ -v

 lint:
 	ruff check app/ tests/
 	mypy app/

 build:
 	docker build -t <service-name>:latest .
 ```

5. **Add optional components** based on user answers:

 **Database (PostgreSQL)**:
 - Add `sqlalchemy`, `asyncpg`, `alembic` to `requirements.txt`
 - Create `app/database.py` with async session factory
 - Initialize Alembic: `alembic init migrations`
 - Add database URL to config and `.env.example`

 **Cache (Redis / ElastiCache)**:
 - Add `redis`, `aioredis` to `requirements.txt`
 - Create `app/cache.py` with Redis client wrapper
 - Add Redis URL to config and `.env.example`

 **Event Consumer (Kinesis)**:
 - Add `boto3` to `requirements.txt`
 - Create `app/consumers/kinesis.py` with consumer boilerplate
 - Add stream name and AWS config to `.env.example`

 **Event Consumer (MSK/Kafka)**:
 - Add `aiokafka` to `requirements.txt`
 - Create `app/consumers/kafka.py` with consumer boilerplate
 - Add broker and topic config to `.env.example`

6. **Write tests** — Create a basic test suite:
 ```python
 # tests/conftest.py
 import pytest
 from httpx import AsyncClient, ASGITransport
 from app.main import app

 @pytest.fixture
 async def client():
 async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as ac:
 yield ac

 # tests/test_health.py
 import pytest

 @pytest.mark.anyio
 async def test_health(client):
 response = await client.get("/health")
 assert response.status_code == 200
 assert response.json()["status"] == "healthy"
 ```

7. **Write the README** with:
 - Service name and description
 - How to run locally (`make run`)
 - How to run tests (`make test`)
 - Environment variables table
 - Docker build instructions

8. **Verify the scaffold**:
 ```bash
 cd <service-name>
 pip install -r requirements.txt -r requirements-dev.txt
 make test
 make build
 ```

9. **Present the summary** — Show what was created and next steps.

## Rules

- Follow your naming conventions (e.g. prefix services for discoverability)
- Default to FastAPI for new Python services — it's the platform standard
- Every service MUST have a `/health` endpoint
- Every service MUST have a Dockerfile
- Never include real secrets in `.env.example` — use placeholder values
- Hardened Dockerfile from day one (non-root user, multi-stage, health check)
- Include at least one passing test in the scaffold
- README must document all environment variables
