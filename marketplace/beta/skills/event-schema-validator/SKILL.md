---
name: event-schema-validator
description: Validate Kinesis and MSK event schemas for producer/consumer compatibility in your event pipeline. Use when the user asks to validate event schemas, check event compatibility, review Kinesis or Kafka message formats, or document event contracts.
---

# Event Schema Validator

Validates event schemas across your Kinesis and MSK event pipeline — checks producer/consumer compatibility, documents event contracts, and flags breaking changes.

## Prerequisites

- Access to producer and consumer code
- Understanding of the event pipeline topology

## Scripts

**validate-events.sh** — Extracts event schemas from producer/consumer code and checks compatibility.

```bash
bash <skill-path>/scripts/validate-events.sh [path]
```

## Example event pipeline

```
Producers Streams Consumers
ingestion-api ──┐
analytics-edge ──┼──► Kinesis ──► event-processor ──► Snowflake (warehouse-sync)
integrations-api ──┘
web-frontend ──────► MSK ──────► recommendation-api
 ► ml-serving
```

Key streams:
| Stream | Producer(s) | Consumer(s) | Event Types |
|--------|-----------|------------|------------|
| visitor-events | `analytics-edge`, `web-frontend` | `event-processor` | page_view, content_engage, form_submit |
| content-events | `ingestion-api` | `metadata-api`, `ml-serving` | content_created, content_updated, content_deleted |
| integration-events | `integrations-api` | `event-processor` | crm_sync, map_sync, lead_update |
| recommendation-events | `recommendation-api` | `warehouse-sync` | recommendation_served, recommendation_clicked |

## Workflow

1. **Identify event changes** in the current diff:
 ```bash
 git diff develop...HEAD -- '*.py' '*.js' '*.ts' | grep -E "(put_record|send_message|produce|publish|event_type|schema|payload)" | head -30
 ```

2. **Extract event schemas from producer code**:

 Look for event construction patterns:

 Python (boto3 Kinesis):
 ```python
 # Pattern: constructing event dicts before put_record
 event = {
 "event_type": "content_created",
 "timestamp": ...,
 "payload": { ... }
 }
 kinesis.put_record(Data=json.dumps(event), ...)
 ```

 Python (Kafka):
 ```python
 producer.send("topic", value={ ... })
 ```

 Read the code around these patterns to extract the full schema.

3. **Extract event schemas from consumer code**:

 Look for event parsing patterns:
 ```python
 event = json.loads(record["Data"])
 event_type = event["event_type"]
 payload = event["payload"]
 content_id = payload["content_id"] # required field
 ```

 The consumer's field access reveals what it expects.

4. **Check producer/consumer compatibility**:

 | Change | Breaking? | Impact |
 |--------|----------|--------|
 | Remove field from event | YES | Consumer accessing it will fail |
 | Rename field | YES | Consumer using old name will fail |
 | Change field type | YES | Consumer parsing will fail |
 | Add required field (no default) | MAYBE | Old events in stream lack it |
 | Add optional field | NO | Consumer ignores unknown fields |
 | Add new event type | NO | Consumer should handle unknown types gracefully |

5. **Validate event schema structure** against best practices:

 Recommended event envelope:
 ```json
 {
 "event_id": "uuid",
 "event_type": "content_created",
 "version": "1.0",
 "timestamp": "2024-01-15T10:30:00Z",
 "source": "ingestion-api",
 "correlation_id": "uuid",
 "payload": {
 // event-specific data
 }
 }
 ```

 Checklist:
 - [ ] Every event has `event_type` for routing
 - [ ] Every event has `timestamp` in ISO 8601
 - [ ] Every event has `version` for schema evolution
 - [ ] Every event has `event_id` for idempotency
 - [ ] Every event has `source` for tracing
 - [ ] Payload is nested under a `payload` key (not top-level)
 - [ ] No PII in events unless encrypted

6. **Check for schema evolution safety**:
 - New fields should have defaults or be optional
 - Consumers should handle unknown event types gracefully (skip, not crash)
 - Consumers should handle unknown fields gracefully (ignore, not crash)
 - Version field allows consumers to handle multiple schema versions
 - Old events still in the stream must be processable

7. **Check consumer error handling**:
 - [ ] Malformed events are logged and skipped (not crash the consumer)
 - [ ] Dead letter queue (DLQ) for events that fail processing
 - [ ] Idempotent processing (same event processed twice = same result)
 - [ ] Checkpoint/offset tracking (no missed or duplicate events)

8. **Generate the compatibility report**:

 ```markdown
 ## Event Schema Validation

 **Stream**: <name>
 **Producer**: <service>
 **Consumer(s)**: <services>

 ### Schema Changes
 | Field | Change | Breaking? | Affected Consumers |
 |-------|--------|----------|-------------------|
 | <field> | <change> | YES/NO | <consumers> |

 ### Event Contract
 <documented schema for each event type>

 ### Compatibility: COMPATIBLE / BREAKING
 <details>

 ### Recommendations
 - <migration strategy for breaking changes>
 ```

9. **If breaking changes are found**, recommend migration:
 - Deploy consumer first with support for both old and new schema
 - Deploy producer with new schema
 - After stream drains old events, remove old schema handling from consumer

## Rules

- Breaking event schema changes MUST have a migration plan
- Consumers MUST handle unknown fields and event types gracefully
- Never assume events arrive in order — design for out-of-order processing
- Every event type should be documented with its full schema
- Removing fields is always breaking — even if "no one uses it"
- Test schema changes by producing test events and verifying consumer behavior
- Events with PII must be flagged for compliance review
