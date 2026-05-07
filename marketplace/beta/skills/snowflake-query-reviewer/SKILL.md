---
name: snowflake-query-reviewer
description: Review Snowflake SQL queries for performance, cost, and best practices. Use when the user asks to optimize Snowflake queries, review SQL performance, reduce warehouse costs, or improve warehouse-sync queries.
---

# Snowflake Query Reviewer

Reviews Snowflake SQL queries in your `warehouse-sync` and analytics code for performance, cost efficiency, and best practices.

## Prerequisites

- Access to the repository containing Snowflake queries (`warehouse-sync`)
- Understanding of the Snowflake data model (optional — can infer from code)

## Workflow

1. **Locate Snowflake queries** in the codebase:
 ```bash
 find . -maxdepth 5 \( -name "*.py" -o -name "*.sql" \) -not -path "*/.git/*" -not -path "*/node_modules/*" | xargs grep -l -iE "(SELECT|INSERT|CREATE TABLE|MERGE|snowflake)" 2>/dev/null
 ```

 Read all files containing SQL queries.

2. **Extract and analyze each query** for these categories:

 ### Performance Anti-Patterns
 - [ ] `SELECT *` instead of specific columns (reads all micro-partitions)
 - [ ] Missing `WHERE` clause on large tables (full table scan)
 - [ ] `ORDER BY` without `LIMIT` on large result sets
 - [ ] Functions on columns in `WHERE` clause (prevents pruning): `WHERE YEAR(created_at) = 2024` → `WHERE created_at >= '2024-01-01'`
 - [ ] Cartesian joins (missing join condition)
 - [ ] `UNION` where `UNION ALL` would suffice (UNION deduplicates = expensive sort)
 - [ ] Subqueries where CTEs or joins would be more efficient
 - [ ] `NOT IN` with subquery (use `NOT EXISTS` or `LEFT JOIN ... IS NULL`)
 - [ ] Excessive `FLATTEN` operations on semi-structured data

 ### Cost Patterns
 - [ ] Queries that scan very large tables without partition pruning
 - [ ] Queries running on oversized warehouses
 - [ ] Materialized views missing for frequently-run expensive queries
 - [ ] No `LIMIT` on exploratory queries
 - [ ] Large `INSERT ... SELECT` without clustering optimization

 ### Snowflake-Specific Optimizations
 - [ ] Clustering keys defined on large, frequently-filtered tables
 - [ ] `RESULT_CACHE` leveraged (identical queries within 24 hours)
 - [ ] `COPY INTO` for bulk loads instead of row-by-row `INSERT`
 - [ ] Semi-structured data (VARIANT) properly accessed with `:` notation
 - [ ] `QUALIFY` used instead of subquery for window function filtering
 - [ ] `LATERAL FLATTEN` for array/object expansion

3. **Check query patterns in Python code** (`warehouse-sync`):

 - [ ] Parameterized queries used (no f-string SQL injection)
 - [ ] Connection management (connections opened and closed properly)
 - [ ] Query timeout configured
 - [ ] Error handling for query failures
 - [ ] Result set size bounded (pagination or LIMIT)
 - [ ] Async query execution for long-running queries

 Flag SQL injection risks:
 ```python
 # BAD — SQL injection
 query = f"SELECT * FROM users WHERE id = '{user_id}'"

 # GOOD — parameterized
 query = "SELECT * FROM users WHERE id = %s"
 cursor.execute(query, (user_id,))
 ```

4. **Analyze warehouse usage**:
 - Is the warehouse auto-suspend configured?
 - Is the warehouse size appropriate for the query complexity?
 - Could queries be routed to different warehouse sizes based on complexity?

 | Warehouse Size | Good For | Monthly ~Cost (per hr) |
 |---------------|---------|----------------------|
 | X-Small | Simple lookups, metadata queries | ~$2/hr |
 | Small | Standard analytics, API queries | ~$4/hr |
 | Medium | Complex joins, aggregations | ~$8/hr |
 | Large | Heavy ETL, large scans | ~$16/hr |

5. **Review data model** (if schema is available):
 - [ ] Tables have appropriate clustering keys
 - [ ] Partitioning aligns with common query patterns
 - [ ] Transient tables used for staging/temp data (no Time Travel cost)
 - [ ] Data retention periods are appropriate
 - [ ] Views abstract complex joins for API consumers

6. **Suggest query rewrites** for each issue found:

 Provide the original query and the optimized version side-by-side:
 ```markdown
 **Before** (full table scan):
 SELECT * FROM events WHERE YEAR(event_date) = 2024

 **After** (partition pruning):
 SELECT event_id, event_type, event_date
 FROM events
 WHERE event_date >= '2024-01-01' AND event_date < '2025-01-01'
 ```

7. **Generate the review report**:

 ```markdown
 ## Snowflake Query Review

 **Service**: <name>
 **Queries Reviewed**: <count>

 ### Performance Issues
 | # | Query/File | Issue | Impact | Fix |
 |---|-----------|-------|--------|-----|
 | 1 | <file:line> | SELECT * | High scan cost | Select specific columns |

 ### Security Issues
 | # | File | Issue |
 |---|------|-------|
 | 1 | <file> | SQL injection via f-string |

 ### Cost Optimization
 - Estimated current cost: <estimate>
 - Estimated optimized cost: <estimate>
 - <specific recommendations>

 ### Recommended Query Rewrites
 <before/after for each optimization>
 ```

## Rules

- SQL injection is always CRITICAL — parameterized queries are non-negotiable
- `SELECT *` in production API code is always a finding (acceptable in ad-hoc exploration)
- Cost estimates are approximate — based on data volume and warehouse size
- Always suggest `UNION ALL` over `UNION` unless deduplication is explicitly needed
- For large tables (>1B rows), missing clustering keys is a HIGH finding
- Recommend materialized views for queries that run frequently with the same pattern
- Never suggest changes that alter query semantics (results must be identical)
