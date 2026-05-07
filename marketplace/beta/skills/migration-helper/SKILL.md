---
name: migration-helper
description: Review database migrations for safety, performance, and rollback readiness. Use when the user asks to review a migration, check a database change, validate schema changes, or prepare a migration for deployment.
---

# Migration Helper

Reviews database migrations for safety, locking risks, data integrity, and rollback readiness across Rails (ActiveRecord) and Python (Alembic/raw SQL) services.

## Prerequisites

- Access to the repository containing migrations
- Understanding of which database engine is used (PostgreSQL is common)

## Workflow

1. **Locate migration files**:
 ```bash
 # Rails (catalog-api)
 find . -path "*/db/migrate/*.rb" -newer $(git merge-base HEAD develop) 2>/dev/null
 git diff develop...HEAD -- db/migrate/

 # Alembic (Python services)
 find . -path "*/alembic/versions/*.py" -newer $(git merge-base HEAD develop) 2>/dev/null
 find . -path "*/migrations/versions/*.py" -newer $(git merge-base HEAD develop) 2>/dev/null
 git diff develop...HEAD -- alembic/ migrations/

 # Raw SQL
 find . -name "*.sql" -newer $(git merge-base HEAD develop) 2>/dev/null
 git diff develop...HEAD -- '*.sql'
 ```

 Read all new/changed migration files.

2. **Classify the migration type**:

 | Type | Risk Level | Examples |
 |------|-----------|---------|
 | Add column (nullable) | LOW | `add_column :users, :nickname, :string` |
 | Add column (with default) | MEDIUM | Rewrites table on older PostgreSQL |
 | Add index | MEDIUM | Locks table during creation |
 | Add index concurrently | LOW | Non-blocking but takes longer |
 | Remove column | HIGH | Breaks code that references it |
 | Rename column/table | HIGH | Breaks all references simultaneously |
 | Change column type | HIGH | May require table rewrite, data loss |
 | Drop table | CRITICAL | Data loss, irreversible |
 | Add NOT NULL constraint | HIGH | Fails if existing rows have NULLs |
 | Data migration (UPDATE/INSERT) | HIGH | Can lock tables, hard to roll back |
 | Create table | LOW | No existing data affected |

3. **Check for locking operations** — These can cause downtime on large tables:

 ### Dangerous Operations (PostgreSQL)
 - `ADD COLUMN ... DEFAULT <value>` on PG < 11 (full table rewrite)
 - `CREATE INDEX` without `CONCURRENTLY` (locks writes)
 - `ALTER TABLE ... ADD CONSTRAINT ... NOT NULL` (full table scan + lock)
 - `ALTER TABLE ... ALTER COLUMN TYPE` (full table rewrite)
 - `LOCK TABLE` explicitly
 - `UPDATE` on large tables in a single transaction

 ### Safe Alternatives
 | Dangerous | Safe Alternative |
 |-----------|-----------------|
 | `add_index :table, :col` | `add_index :table, :col, algorithm: :concurrently` |
 | `add_column :t, :c, :string, null: false` | Add nullable first, backfill, then add constraint |
 | `rename_column` | Add new column, backfill, deploy code that reads both, drop old |
 | `change_column` | Add new column with new type, migrate data, swap |

4. **Check rollback readiness**:

 ### Rails
 - Does the migration use `change` (auto-reversible) or `up`/`down`?
 - If `up`/`down`, is `down` actually implemented (not just `raise ActiveRecord::IrreversibleMigration`)?
 - Test reversibility mentally: would `rake db:rollback` leave the DB in a valid state?

 ### Alembic
 - Is `downgrade()` implemented?
 - Does it actually reverse the `upgrade()` operations?
 - Are data migrations handled in downgrade? (Often forgotten)

5. **Check data integrity**:
 - New NOT NULL columns: are existing rows handled?
 - Foreign keys: does referenced data exist?
 - Unique constraints: are there existing duplicates?
 - Check constraints: do existing rows satisfy the constraint?
 - Enum changes: are all existing values still valid?

6. **Check migration ordering** (for services with multiple new migrations):
 - Are migrations independent or do they depend on each other?
 - Could they be run in parallel or must they be sequential?
 - Is there a risk of deadlock between migrations?

7. **Check for missing indexes**:
 - New foreign key columns without indexes
 - Columns used in WHERE clauses without indexes
 - Composite queries that would benefit from composite indexes

8. **Generate the review report**:

 ```markdown
 ## Migration Review

 **Service**: <name>
 **Database**: PostgreSQL
 **Migration Files**: <count>

 ### Risk Assessment: LOW / MEDIUM / HIGH / CRITICAL

 ### Operations
 | # | File | Operation | Risk | Locking? |
 |---|------|-----------|------|----------|
 | 1 | <file> | <operation> | <risk> | Yes/No |

 ### Issues Found
 - **[CRITICAL]** <issue>
 - **[HIGH]** <issue>

 ### Rollback Plan
 1. <step to roll back>
 2. <verification step>

 ### Recommendations
 - <suggestion>

 ### Deployment Notes
 - Run migration <before/after> code deploy
 - Estimated execution time: <estimate based on table size>
 - Requires maintenance window: Yes/No
 ```

9. **Generate a rollback plan** for every HIGH/CRITICAL migration:
 - Exact rollback command
 - Data recovery steps (if data migration)
 - Code changes needed for rollback (if column removed/renamed)
 - Verification queries to confirm rollback succeeded

10. **Check deployment order**:
 - Should the migration run BEFORE or AFTER the code deploy?
 - Adding a column → migrate first, then deploy code
 - Removing a column → deploy code first (stop using it), then migrate
 - Renaming → multi-step deploy (add new, deploy dual-read, backfill, deploy new-only, drop old)

## Rules

- NEVER suggest running migrations directly in production — always go through the deployment pipeline
- Always recommend testing migrations against a copy of production data
- Flag any migration that would lock a table for more than a few seconds
- For tables with >1M rows, always suggest `CONCURRENTLY` for index creation
- Data migrations should be batched, not run as a single UPDATE on large tables
- Every migration MUST have a rollback plan before deployment
- If a migration is irreversible (drop table, data truncation), it must be explicitly called out
- Recommend running migrations in staging first and verifying
- Don't approve migrations that mix schema changes and data migrations in a single file — they should be separate
