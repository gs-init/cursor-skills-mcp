# MongoDB MCP Server

Official MongoDB MCP server — gives the agent direct access to query, explore, and manage MongoDB databases.

## Prerequisites

- [Node.js](https://nodejs.org/) v20.19+ or v22.12+ (`brew install node`)
- A MongoDB connection string (Atlas, Community, or Enterprise)

## Setup

After installing, add your connection string to ``~/.config/ai-apparatus/credentials.yml``:

```yaml
mongodb_connection_string: "mongodb+srv://user:pass@cluster.mongodb.net/mydb"
```

The install script injects it as `MDB_MCP_CONNECTION_STRING` into your MCP config (see `install.sh mcp-list` for the active file path).

If you don't set a connection string, the server starts without one and the agent can still use Atlas API tools (with service account credentials) or connect on demand.

## Typical usage

Useful for exploring MongoDB collections, reviewing schemas, running aggregation queries, and generating data-access code with accurate schema context instead of hallucinated field names.
