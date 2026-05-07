#!/usr/bin/env bash
set -euo pipefail

SERVICE_NAME="${1:-}"
STACK="${2:-fastapi}"

if [[ -z "$SERVICE_NAME" ]]; then
 echo "ERROR: Service name is required."
 echo "Usage: $0 <service-name> [stack]"
 echo " stack: fastapi (default), node, rails"
 exit 1
fi

if [[ ! "$SERVICE_NAME" =~ ^[a-z][a-z0-9-]*$ ]]; then
 echo "ERROR: Service name must be kebab-case."
 exit 1
fi

if [[ -d "$SERVICE_NAME" ]]; then
 echo "ERROR: Directory already exists: $SERVICE_NAME"
 exit 1
fi

echo "Scaffolding service: $SERVICE_NAME ($STACK)"

case "$STACK" in
 fastapi)
 mkdir -p "$SERVICE_NAME"/{app/{routes,models,services,utils},tests}

 touch "$SERVICE_NAME/app/__init__.py"
 touch "$SERVICE_NAME/app/routes/__init__.py"
 touch "$SERVICE_NAME/app/models/__init__.py"
 touch "$SERVICE_NAME/app/services/__init__.py"
 touch "$SERVICE_NAME/app/utils/__init__.py"
 touch "$SERVICE_NAME/tests/__init__.py"

 cat > "$SERVICE_NAME/app/main.py" << 'EOF'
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
EOF

 cat > "$SERVICE_NAME/app/config.py" << PYEOF
from pydantic_settings import BaseSettings


class Settings(BaseSettings):
 service_name: str = "$SERVICE_NAME"
 environment: str = "development"
 debug: bool = False
 port: int = 8000
 allowed_origins: list[str] = ["*"]

 class Config:
 env_file = ".env"


settings = Settings()
PYEOF

 cat > "$SERVICE_NAME/app/routes/health.py" << 'EOF'
from fastapi import APIRouter

router = APIRouter()


@router.get("/health")
async def health_check():
 return {"status": "healthy"}
EOF

 cat > "$SERVICE_NAME/tests/conftest.py" << 'EOF'
import pytest
from httpx import ASGITransport, AsyncClient

from app.main import app


@pytest.fixture
async def client():
 async with AsyncClient(
 transport=ASGITransport(app=app), base_url="http://test"
 ) as ac:
 yield ac
EOF

 cat > "$SERVICE_NAME/tests/test_health.py" << 'EOF'
import pytest


@pytest.mark.anyio
async def test_health(client):
 response = await client.get("/health")
 assert response.status_code == 200
 assert response.json()["status"] == "healthy"
EOF

 cat > "$SERVICE_NAME/requirements.txt" << 'EOF'
fastapi>=0.109.0
uvicorn>=0.27.0
pydantic-settings>=2.1.0
EOF

 cat > "$SERVICE_NAME/requirements-dev.txt" << 'EOF'
pytest>=8.0.0
anyio>=4.0.0
httpx>=0.27.0
ruff>=0.2.0
mypy>=1.8.0
EOF

 cat > "$SERVICE_NAME/Dockerfile" << 'EOF'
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
EOF

 cat > "$SERVICE_NAME/Makefile" << 'MAKEOF'
.PHONY: run test lint build

run:
	uvicorn app.main:app --reload --port 8000

test:
	pytest tests/ -v

lint:
	ruff check app/ tests/
	mypy app/

build:
	docker build -t $(shell basename $(CURDIR)):latest .
MAKEOF

 cat > "$SERVICE_NAME/.env.example" << ENVEOF
SERVICE_NAME=$SERVICE_NAME
ENVIRONMENT=development
DEBUG=true
PORT=8000
ENVEOF

 cat > "$SERVICE_NAME/.dockerignore" << 'EOF'
.git
.gitignore
.env
.env.*
__pycache__
*.pyc
.pytest_cache
.mypy_cache
.coverage
htmlcov
*.egg-info
dist
build
.terraform
*.tfstate*
EOF

 cat > "$SERVICE_NAME/.gitignore" << 'EOF'
__pycache__/
*.pyc
.env
.pytest_cache/
.mypy_cache/
.coverage
htmlcov/
*.egg-info/
dist/
build/
.venv/
EOF

 SERVICE_NAME_UPPER=$(echo "$SERVICE_NAME" | tr '[:lower:]-' '[:upper:]_')
 cat > "$SERVICE_NAME/README.md" << READEOF
# $SERVICE_NAME

TODO — Describe what this service does.

## Quick Start

\`\`\`bash
pip install -r requirements.txt -r requirements-dev.txt
cp .env.example .env
make run
\`\`\`

## Environment Variables

| Variable | Description | Default |
|----------|-------------|---------|
| SERVICE_NAME | Service identifier | $SERVICE_NAME |
| ENVIRONMENT | Deployment environment | development |
| DEBUG | Enable debug mode | true |
| PORT | Server port | 8000 |

## Commands

| Command | Description |
|---------|-------------|
| \`make run\` | Start dev server with hot reload |
| \`make test\` | Run test suite |
| \`make lint\` | Run linter and type checker |
| \`make build\` | Build Docker image |

## API

- \`GET /health\` — Health check endpoint

READEOF
 ;;

 node)
 mkdir -p "$SERVICE_NAME"/{src/{routes,middleware},tests}

 cat > "$SERVICE_NAME/package.json" << PKGEOF
{
 "name": "$SERVICE_NAME",
 "version": "0.1.0",
 "private": true,
 "scripts": {
 "start": "node src/index.js",
 "dev": "nodemon src/index.js",
 "test": "jest"
 },
 "dependencies": {
 "express": "^4.18.0",
 "cors": "^2.8.5"
 },
 "devDependencies": {
 "jest": "^29.0.0",
 "nodemon": "^3.0.0",
 "supertest": "^6.3.0"
 }
}
PKGEOF

 cat > "$SERVICE_NAME/src/index.js" << 'EOF'
const express = require('express');
const cors = require('cors');

const app = express();
const port = process.env.PORT || 3000;

app.use(cors());
app.use(express.json());

app.get('/health', (req, res) => {
 res.json({ status: 'healthy' });
});

app.listen(port, () => {
 console.log(`Service listening on port ${port}`);
});

module.exports = app;
EOF

 cat > "$SERVICE_NAME/README.md" << READEOF
# $SERVICE_NAME

TODO — Describe what this service does.

## Quick Start

\`\`\`bash
npm install
npm run dev
\`\`\`
READEOF
 ;;

 *)
 echo "ERROR: Unknown stack: $STACK"
 echo "Supported: fastapi, node, rails"
 exit 1
 ;;
esac

echo ""
echo "Service scaffolded: $SERVICE_NAME/"
echo ""
find "$SERVICE_NAME" -type f | sort | sed 's/^/ /'
echo ""
echo "Next steps:"
echo " cd $SERVICE_NAME"
echo " # Install dependencies and start developing"
