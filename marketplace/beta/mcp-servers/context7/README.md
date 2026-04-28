# Context7 MCP Server

Live library documentation fetched directly into Cursor context -- eliminates hallucinated APIs.

## Prerequisites

- [Node.js](https://nodejs.org/) v18 or newer (`brew install node`)

## Setup

Works out of the box with no API key. For higher rate limits, get a free key at https://context7.com/dashboard and add to `~/.cursor/mcp.json`:

```json
"env": {
 "CONTEXT7_API_KEY": "your-key-here"
}
```

## Typical usage

Gives the agent accurate, up-to-date docs for any library in your stack (React, FastAPI, Rails, Terraform, etc.) instead of relying on training data that may be outdated.
