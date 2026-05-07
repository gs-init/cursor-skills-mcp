#!/usr/bin/env bash
set -euo pipefail

SKILL_NAME="${1:-}"
CATEGORY="${2:-workflow}"
MARKETPLACE_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || echo "${AI_APPARATUS_DIR:-$HOME/.local/share/ai-apparatus}")"
SKILL_DIR="$MARKETPLACE_ROOT/marketplace/beta/skills/$SKILL_NAME"
MANIFEST="$MARKETPLACE_ROOT/.cursor-plugin/marketplace.json"

if [[ -z "$SKILL_NAME" ]]; then
 echo "ERROR: Skill name is required."
 echo "Usage: $0 <skill-name> [category]"
 echo "Example: $0 my-new-skill workflow"
 exit 1
fi

if [[ ! "$SKILL_NAME" =~ ^[a-z][a-z0-9-]*$ ]]; then
 echo "ERROR: Skill name must be kebab-case (lowercase letters, numbers, hyphens)."
 echo "Got: $SKILL_NAME"
 exit 1
fi

if [[ -d "$SKILL_DIR" ]]; then
 echo "ERROR: Skill directory already exists: $SKILL_DIR"
 exit 1
fi

echo "Creating skill: $SKILL_NAME"
echo " Directory: $SKILL_DIR"
echo " Category: $CATEGORY"

mkdir -p "$SKILL_DIR/scripts"

cat > "$SKILL_DIR/SKILL.md" << 'TEMPLATE'
---
name: SKILL_NAME_PLACEHOLDER
description: TODO — Describe what this skill does. Use when <trigger scenarios>.
---

# SKILL_NAME_PLACEHOLDER

TODO — One-sentence description of what this skill automates.

## Prerequisites

- TODO — List required tools, auth, repos

## Workflow

1. **Step one**: TODO
2. **Step two**: TODO

## Rules

- TODO — Define constraints and guardrails
TEMPLATE

sed -i '' "s/SKILL_NAME_PLACEHOLDER/$SKILL_NAME/g" "$SKILL_DIR/SKILL.md" 2>/dev/null || \
 sed -i "s/SKILL_NAME_PLACEHOLDER/$SKILL_NAME/g" "$SKILL_DIR/SKILL.md"

if [[ -f "$MANIFEST" ]]; then
 if command -v python3 &>/dev/null; then
 python3 - "$MANIFEST" "$SKILL_NAME" "$CATEGORY" << 'PYEOF'
import json, sys

manifest_path, skill_name, category = sys.argv[1], sys.argv[2], sys.argv[3]

with open(manifest_path, 'r') as f:
 data = json.load(f)

for plugin in data.get('plugins', []):
 if plugin['name'] == skill_name:
 print(f"Skill '{skill_name}' already registered in marketplace.json")
 sys.exit(0)

data['plugins'].append({
 "name": skill_name,
 "source": f"marketplace/beta/skills/{skill_name}",
 "description": "TODO — Add description",
 "version": "1.0.0",
 "category": category,
 "tags": []
})

with open(manifest_path, 'w') as f:
 json.dump(data, f, indent=2)
 f.write('\n')

print(f"Registered '{skill_name}' in marketplace.json")
PYEOF
 else
 echo "WARNING: python3 not found — skipping marketplace.json registration."
 echo "Manually add an entry for '$SKILL_NAME' to $MANIFEST"
 fi
fi

echo ""
echo "Skill scaffolded successfully!"
echo ""
echo "Next steps:"
echo " 1. Edit $SKILL_DIR/SKILL.md with your skill instructions"
echo " 2. Add helper scripts to $SKILL_DIR/scripts/ (optional)"
echo " 3. Update the description in marketplace.json"
echo " 4. Run: make lint"
echo " 5. Run: make test-skill SKILL=$SKILL_NAME CHANNEL=beta"
