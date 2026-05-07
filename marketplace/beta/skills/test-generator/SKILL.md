---
name: test-generator
description: Generate tests for existing code across Python, Ruby, and JavaScript stacks. Use when the user asks to add tests, generate test cases, improve test coverage, write unit tests, or create integration tests.
---

# Test Generator

Generates targeted tests for existing code — pytest for Python/FastAPI, rspec for Ruby/Rails, and jest for Node.js/React. Focuses on edge cases, error paths, and untested code.

## Prerequisites

- Access to the source code to generate tests for
- Test framework installed in the project

## Workflow

1. **Identify what needs tests**:
 - If the user specifies files/functions, use those
 - Otherwise, find untested code:
 ```bash
 # Python — find files without corresponding test files
 find app/ src/ -name "*.py" -not -name "__init__.py" | while read f; do
 test_file="tests/test_$(basename $f)"
 [ ! -f "$test_file" ] && echo "UNTESTED: $f"
 done

 # Ruby — find files without specs
 find app/ -name "*.rb" | while read f; do
 spec_file="spec/$(echo $f | sed 's/app\///' | sed 's/\.rb$/_spec.rb/')"
 [ ! -f "$spec_file" ] && echo "UNTESTED: $f"
 done

 # JavaScript — find files without test files
 find src/ -name "*.js" -o -name "*.ts" -o -name "*.jsx" -o -name "*.tsx" | grep -v "test\|spec\|__test__" | while read f; do
 base=$(echo "$f" | sed 's/\.\(js\|ts\|jsx\|tsx\)$//')
 ls "${base}.test."* "${base}.spec."* 2>/dev/null || echo "UNTESTED: $f"
 done
 ```

2. **Read and understand the source code**:
 - Read the target file completely
 - Identify all public functions/methods/endpoints
 - Map out dependencies (imports, injected services, database calls)
 - Understand the expected behavior from function names, docstrings, type hints

3. **Determine the test strategy**:

 | Code Type | Test Type | What to Test |
 |-----------|----------|-------------|
 | API endpoint | Integration | Request/response, status codes, validation |
 | Service/business logic | Unit | Input/output, edge cases, error handling |
 | Database queries | Integration | CRUD operations, constraints, transactions |
 | Utility functions | Unit | All input combinations, boundary values |
 | Event consumers | Integration | Message processing, error handling, idempotency |
 | React components | Component | Rendering, user interactions, state changes |

4. **Generate tests by stack**:

 ### Python / FastAPI (`service-*`, `llm-gateway`, `warehouse-sync`)

 **Test structure**:
 ```python
 import pytest
 from httpx import ASGITransport, AsyncClient
 from unittest.mock import AsyncMock, patch

 from app.main import app


 @pytest.fixture
 async def client():
 async with AsyncClient(
 transport=ASGITransport(app=app), base_url="http://test"
 ) as ac:
 yield ac


 class TestEndpointName:
 @pytest.mark.anyio
 async def test_success_case(self, client):
 response = await client.get("/endpoint")
 assert response.status_code == 200

 @pytest.mark.anyio
 async def test_validation_error(self, client):
 response = await client.post("/endpoint", json={})
 assert response.status_code == 422

 @pytest.mark.anyio
 async def test_not_found(self, client):
 response = await client.get("/endpoint/nonexistent-id")
 assert response.status_code == 404
 ```

 **What to always cover**:
 - Happy path with valid input
 - Validation errors (missing required fields, wrong types)
 - Not found cases (invalid IDs)
 - Authentication/authorization (if applicable)
 - External service failures (mock and test error handling)
 - Empty collections / null values

 ### Ruby / Rails (`catalog-api`)

 **Test structure**:
 ```ruby
 require 'rails_helper'

 RSpec.describe MyService do
 describe '#method_name' do
 context 'with valid input' do
 it 'returns expected result' do
 result = described_class.new.method_name(valid_input)
 expect(result).to eq(expected)
 end
 end

 context 'with invalid input' do
 it 'raises an error' do
 expect { described_class.new.method_name(nil) }
 .to raise_error(ArgumentError)
 end
 end
 end
 end
 ```

 **What to always cover**:
 - Model validations and associations
 - Scope queries return correct records
 - Controller actions with authorized/unauthorized access
 - Service objects with success/failure paths
 - ActiveRecord callbacks and side effects

 ### JavaScript / React (`web-frontend`, `graphql-gateway`, `media-service`)

 **Test structure**:
 ```javascript
 import { render, screen, fireEvent } from '@testing-library/react';
 import MyComponent from './MyComponent';

 describe('MyComponent', () => {
 it('renders correctly', () => {
 render(<MyComponent />);
 expect(screen.getByText('Expected Text')).toBeInTheDocument();
 });

 it('handles user interaction', () => {
 const onAction = jest.fn();
 render(<MyComponent onAction={onAction} />);
 fireEvent.click(screen.getByRole('button'));
 expect(onAction).toHaveBeenCalledTimes(1);
 });
 });
 ```

5. **Apply edge case patterns** for every function:
 - **Null/undefined/empty**: What happens with missing input?
 - **Boundary values**: Min, max, zero, negative, very large
 - **Type mismatches**: String where number expected, etc.
 - **Concurrent access**: Race conditions (for async code)
 - **Timeout/failure**: External dependency unavailable
 - **Idempotency**: Same operation run twice

6. **Mock external dependencies**:
 - Database calls → mock the repository/ORM
 - HTTP calls to other services → mock the HTTP client
 - AWS services (S3, Kinesis) → mock boto3 clients
 - OpenAI API → mock the client with canned responses
 - Redis/cache → mock the cache client

7. **Write the test file** and verify it runs:
 ```bash
 # Python
 pytest tests/test_<module>.py -v

 # Ruby
 bundle exec rspec spec/<path>_spec.rb

 # JavaScript
 npx jest <path>.test.js
 ```

8. **Present a summary** of generated tests:
 ```markdown
 ## Tests Generated

 **File**: tests/test_<module>.py
 **Tests**: <count>
 **Coverage**: <functions/endpoints covered>

 | Test | What It Verifies |
 |------|-----------------|
 | test_success_case | Happy path with valid input |
 | test_validation_error | Rejects invalid input |
 ```

## Rules

- Generated tests MUST be runnable — verify syntax and imports
- Mock external dependencies — tests should not require databases, APIs, or network
- Each test should test ONE behavior — no mega-tests
- Use descriptive test names that explain what is being verified
- Always include at least one negative/error test for every positive test
- Follow the project's existing test conventions (file naming, fixtures, helpers)
- If the project has no test infrastructure, set it up first (conftest.py, rails_helper, jest.config)
- Never generate tests that pass trivially (e.g., `assert True`)
- For async Python code, use `@pytest.mark.anyio` not `@pytest.mark.asyncio` (team convention)
