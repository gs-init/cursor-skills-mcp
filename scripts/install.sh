#!/usr/bin/env bash
set -euo pipefail

REPO_URL="https://github.com/gs-init/ai-apparatus.git"
BRANCH="main"
REPO_DIR="${AI_APPARATUS_DIR:-$HOME/.local/share/ai-apparatus}"
CREDENTIALS_FILE="${AI_APPARATUS_CREDENTIALS:-$HOME/.config/ai-apparatus/credentials.yml}"
AGENT_STATE_DIR="$HOME/.config/ai-apparatus"
AGENT_STATE_FILE="$AGENT_STATE_DIR/agent"

# Installed paths (set by _agent_resolve_paths)
SKILLS_DIR=""
RULES_DIR=""
MCP_CONFIG=""

GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m'

ok() { echo -e "${GREEN}[ai-apparatus]${NC} $1"; }
info() { echo -e "${BLUE}[ai-apparatus]${NC} $1"; }
err() { echo -e "${RED}[ai-apparatus]${NC} $1"; }

_persist_agent() {
 mkdir -p "$AGENT_STATE_DIR"
 printf '%s\n' "${AI_APPARATUS_AGENT:-cursor}" > "$AGENT_STATE_FILE"
}

_load_persisted_agent() {
 if [ -n "${AI_APPARATUS_AGENT:-}" ]; then
 return 0
 fi
 if [ -f "$AGENT_STATE_FILE" ]; then
 local v
 v="$(head -1 "$AGENT_STATE_FILE" | tr -d '\r\n' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
 [ -n "$v" ] && AI_APPARATUS_AGENT="$v"
 fi
}

_uname_s() {
 uname -s 2>/dev/null || printf '%s' "Linux"
}

# shellcheck disable=SC2034
_agent_resolve_paths() {
 local agent="${AI_APPARATUS_AGENT:-cursor}"
 local skills="" rules="" mcp="" os
 os=$(_uname_s)

 case "$agent" in
 cursor)
 skills="$HOME/.cursor/skills"
 rules="$HOME/.cursor/rules"
 mcp="$HOME/.cursor/mcp.json"
 ;;
 claude-desktop)
 skills="${HOME}/.config/ai-apparatus/skills"
 rules="${HOME}/.config/ai-apparatus/rules"
 if [ "$os" = "Darwin" ]; then
 mcp="${HOME}/Library/Application Support/Claude/claude_desktop_config.json"
 else
 mcp="${HOME}/.config/Claude/claude_desktop_config.json"
 fi
 ;;
 claude-code)
 skills="${HOME}/.claude/skills"
 rules="${HOME}/.claude/rules"
 mcp="${HOME}/.claude.json"
 ;;
 vscode|copilot|github-copilot)
 skills="${HOME}/.config/ai-apparatus/skills"
 rules="${HOME}/.config/ai-apparatus/rules"
 if [ "$os" = "Darwin" ]; then
 mcp="${HOME}/Library/Application Support/Code/User/mcp.json"
 else
 mcp="${HOME}/.config/Code/User/mcp.json"
 fi
 ;;
 generic)
 skills="${HOME}/.config/ai-apparatus/skills"
 rules="${HOME}/.config/ai-apparatus/rules"
 mcp="${HOME}/.config/ai-apparatus/mcp.json"
 ;;
 *)
 info "Unknown AI_APPARATUS_AGENT='$agent'; using generic paths under ~/.config/ai-apparatus/"
 AI_APPARATUS_AGENT="generic"
 skills="${HOME}/.config/ai-apparatus/skills"
 rules="${HOME}/.config/ai-apparatus/rules"
 mcp="${HOME}/.config/ai-apparatus/mcp.json"
 ;;
 esac

 SKILLS_DIR="${AI_APPARATUS_SKILLS_DIR:-$skills}"
 RULES_DIR="${AI_APPARATUS_RULES_DIR:-$rules}"
 MCP_CONFIG="${AI_APPARATUS_MCP_CONFIG:-$mcp}"
}

_agent_init() {
 _load_persisted_agent
 AI_APPARATUS_AGENT="${AI_APPARATUS_AGENT:-cursor}"
 _agent_resolve_paths
}

_restart_hint() {
 case "${AI_APPARATUS_AGENT:-cursor}" in
 cursor)
 info "Restart Cursor to apply MCP changes."
 ;;
 claude-desktop)
 info "Restart Claude Desktop to apply MCP changes."
 ;;
 claude-code)
 info "Restart Claude Code or reload MCP in your session to apply changes."
 ;;
 vscode|copilot|github-copilot)
 info "Reload VS Code (or restart) to apply MCP changes."
 ;;
 *)
 info "Restart your editor or agent to apply MCP changes."
 ;;
 esac
}

_agent_init

# ── Clone ────────────────────────────────────────────────────────────────────

clone() {
 if [ -d "$REPO_DIR/.git" ]; then
 info "Already cloned at $REPO_DIR"
 return 0
 fi
 info "Cloning ai-apparatus..."
 mkdir -p "$(dirname "$REPO_DIR")"
 git clone --branch "$BRANCH" "$REPO_URL" "$REPO_DIR"
 ok "Cloned to $REPO_DIR"
}

# ── Pull ─────────────────────────────────────────────────────────────────────

pull() {
 info "Pulling latest from $BRANCH..."
 git -C "$REPO_DIR" fetch origin "$BRANCH" --quiet
 git -C "$REPO_DIR" reset --hard "origin/$BRANCH" --quiet
 ok "Up to date."
}

# ── Symlink skills ───────────────────────────────────────────────────────────
#
# For each skill in marketplace/{stable,beta}/skills/<name>/SKILL.md:
# - Create a symlink at ~/.cursor/skills/<name> → repo path
# - If the symlink already exists and points to the right place, skip it
# - If a real directory exists (from a previous copy-based install), replace it
#

link_skills() {
 mkdir -p "$SKILLS_DIR"
 local count=0

 for channel in stable beta; do
 local src="$REPO_DIR/marketplace/$channel/skills"
 [ -d "$src" ] || continue

 for skill_dir in "$src"/*/; do
 local name
 name=$(basename "$skill_dir")
 # Support both root SKILL.md and conventional skills/<name>/SKILL.md (for marketplace discovery)
 if [ -f "$skill_dir/SKILL.md" ]; then
 :
 elif [ -f "$skill_dir/skills/$name/SKILL.md" ]; then
 :
 else
 continue
 fi
 local target="$SKILLS_DIR/$name"
 local real_src
 real_src=$(cd "$skill_dir" && pwd)

 if [ -L "$target" ]; then
 local current
 current=$(readlink "$target")
 if [ "$current" = "$real_src" ]; then
 continue
 fi
 rm "$target"
 elif [ -d "$target" ]; then
 rm -rf "$target"
 fi

 ln -s "$real_src" "$target"
 ok "Linked skill: $name → $real_src"
 count=$((count + 1))
 done
 done

 if [ "$count" -eq 0 ]; then
 info "All skills already linked."
 else
 ok "Linked $count new skill(s)."
 fi
}

# ── Symlink rules ────────────────────────────────────────────────────────────
#
# For each .mdc file in marketplace/{stable,beta}/rules/:
# - Create a symlink at ~/.cursor/rules/<name>.mdc → repo path
# - Rules with alwaysApply: true are injected into every agent turn
#

link_rules() {
 mkdir -p "$RULES_DIR"
 local count=0

 for channel in stable beta; do
 local src="$REPO_DIR/marketplace/$channel/rules"
 [ -d "$src" ] || continue

 for rule_file in "$src"/*.mdc; do
 [ -f "$rule_file" ] || continue
 local name
 name=$(basename "$rule_file")
 local target="$RULES_DIR/$name"
 local real_src
 real_src=$(cd "$(dirname "$rule_file")" && pwd)/"$name"

 if [ -L "$target" ]; then
 local current
 current=$(readlink "$target")
 if [ "$current" = "$real_src" ]; then
 continue
 fi
 rm "$target"
 elif [ -f "$target" ]; then
 rm "$target"
 fi

 ln -s "$real_src" "$target"
 ok "Linked rule: $name → $real_src"
 count=$((count + 1))
 done
 done

 if [ "$count" -eq 0 ]; then
 info "All rules already linked."
 else
 ok "Linked $count new rule(s)."
 fi
}

# ── Session hook (Cursor only) ────────────────────────────────────────────────
#
# Cursor reads ~/.cursor/hooks/*.json and runs sessionStart before each agent
# session. Other products should run `install.sh update` from cron, a git hook,
# or your own launcher.
#

install_hook() {
 if [ "${AI_APPARATUS_AGENT:-cursor}" != "cursor" ]; then
 info "Skipping session hook (Cursor-only). For ${AI_APPARATUS_AGENT:-unknown}, re-run: ${REPO_DIR}/scripts/install.sh update after pulls."
 return 0
 fi

 local hooks_dir="$HOME/.cursor/hooks"
 local hooks_file="$hooks_dir/ai-apparatus-sync.json"

 mkdir -p "$hooks_dir"
 cat > "$hooks_file" <<HOOK
{
 "hooks": {
 "sessionStart": [
 {
 "command": "bash -c 'export AI_APPARATUS_DIR=\"${REPO_DIR}\"; \"${REPO_DIR}/scripts/install.sh\" update 2>/dev/null || true'"
 }
 ]
 }
}
HOOK

 ok "Session hook installed at $hooks_file"
 info "Skills will auto-sync on each new Cursor agent session."
}

# ── List ─────────────────────────────────────────────────────────────────────

list() {
 info "Agent: ${AI_APPARATUS_AGENT:-cursor} — skills dir: $SKILLS_DIR"
 for channel in stable beta; do
 local src="$REPO_DIR/marketplace/$channel/skills"
 [ -d "$src" ] || continue

 echo -e "\n${BLUE}[$channel]${NC}"
 for skill_dir in "$src"/*/; do
 local name
 name=$(basename "$skill_dir")
 if [ -f "$skill_dir/SKILL.md" ] || [ -f "$skill_dir/skills/$name/SKILL.md" ]; then
 :
 else
 continue
 fi
 local linked="no"
 if [ -L "$SKILLS_DIR/$name" ]; then linked="yes"; fi
 echo -e " $name (installed: $linked)"
 done
 done
}

# ── Credential store (~/.config/ai-apparatus/credentials.yml) ─────────────────────
#
# Default path: ~/.config/ai-apparatus/credentials.yml (override with AI_APPARATUS_CREDENTIALS).
# Holds PATs, API tokens, and AWS profile mappings for MCP injection.
# mcp-install creates the file (with auto-detected AWS profiles) if missing.
# Tokens are merged into your agent's MCP config (see AI_APPARATUS_AGENT).
# The Cursor session hook (when installed) re-applies credentials on each session.
#

_credentials_ensure() {
 mkdir -p "$(dirname "$CREDENTIALS_FILE")"
 [ -f "$CREDENTIALS_FILE" ] && return 0

 if ! command -v yq >/dev/null 2>&1; then
 info "yq not found — skipping credential store. Run: brew install yq"
 return 1
 fi

 info "Creating $CREDENTIALS_FILE..."

 cat > "$CREDENTIALS_FILE" <<'HEADER'
# ai-apparatus — MCP credential store (keep this file private; do not commit)
# Tokens here are merged into your MCP config on mcp-install and refresh
# (Cursor: also on each session when the hook is installed).
#
# After editing, run: ~/.local/share/ai-apparatus/scripts/install.sh mcp-install --all

github_pat: ""
cypress_pat: ""

atlassian_email: ""
atlassian_token: ""

mongodb_connection_string: ""

aws:
 default_region: ca-central-1
 profiles:
HEADER

 local profiles=""
 if command -v aws >/dev/null 2>&1; then
 profiles=$(aws configure list-profiles 2>/dev/null || true)
 fi

 if [ -n "$profiles" ]; then
 local first=1
 while IFS= read -r p; do
 [ -z "$p" ] && continue
 if [ "$first" -eq 1 ]; then
 printf ' - name: %s\n profile: %s\n region: ca-central-1\n' "$p" "$p" >> "$CREDENTIALS_FILE"
 first=0
 else
 printf ' # - name: %s\n # profile: %s\n # region: ca-central-1\n' "$p" "$p" >> "$CREDENTIALS_FILE"
 fi
 done <<< "$profiles"
 else
 cat >> "$CREDENTIALS_FILE" <<'EXAMPLE'
 # - name: dev
 # profile: dev-super
 # region: ca-central-1
EXAMPLE
 fi

 ok "Created $CREDENTIALS_FILE"
 info "Edit the file to add your tokens and AWS profiles, then re-run mcp-install."
 return 1
}

_credentials_apply() {
 [ -f "$CREDENTIALS_FILE" ] || return 0
 [ -f "$MCP_CONFIG" ] || return 0
 command -v yq >/dev/null 2>&1 || return 0

 local applied
 applied=$(python3 -c "
import json, sys, subprocess, base64, os

pf = sys.argv[1]
mcp = sys.argv[2]

def yq(expr):
 r = subprocess.run(['yq', expr, pf], capture_output=True, text=True)
 v = r.stdout.strip()
 return v if v and v != 'null' else ''

def read_mcp(path):
 if not os.path.isfile(path):
 return {}
 raw = open(path, encoding='utf-8').read().strip()
 if not raw:
 return {}
 try:
 d = json.loads(raw)
 except json.JSONDecodeError as e:
 print(f'[ai-apparatus] Warning: {path} is not valid JSON ({e}); skipping credential merge.', file=sys.stderr)
 return {}
 return d if isinstance(d, dict) else {}

data = read_mcp(mcp)

servers = data.get('mcpServers', {})
applied = []

pat = yq('.github_pat')
if pat and 'github' in servers:
 servers['github'].setdefault('headers', {})['Authorization'] = f'Bearer {pat}'
 applied.append('github')

pat = yq('.cypress_pat')
if pat and 'cypress' in servers:
 servers['cypress'].setdefault('headers', {})['Authorization'] = f'Bearer {pat}'
 applied.append('cypress')

email = yq('.atlassian_email')
token = yq('.atlassian_token')
if email and token and 'atlassian' in servers:
 cred = base64.b64encode(f'{email}:{token}'.encode()).decode()
 servers['atlassian'].setdefault('headers', {})['Authorization'] = f'Basic {cred}'
 applied.append('atlassian')

mdb_conn = yq('.mongodb_connection_string')
if mdb_conn and 'mongodb' in servers:
 servers['mongodb'].setdefault('env', {})['MDB_MCP_CONNECTION_STRING'] = mdb_conn
 applied.append('mongodb')

if 'awslabs.aws-api-mcp-server' in servers:
 count_raw = yq('.aws.profiles | length')
 count = int(count_raw) if count_raw else 0
 default_region = yq('.aws.default_region') or 'us-east-1'
 n = 0
 for i in range(count):
 name = yq(f'.aws.profiles[{i}].name')
 profile = yq(f'.aws.profiles[{i}].profile')
 region = yq(f'.aws.profiles[{i}].region') or default_region
 if name and profile:
 servers[f'aws-{name}'] = {
 'command': 'uvx',
 'args': ['awslabs.aws-api-mcp-server@latest'],
 'env': {
 'AWS_API_MCP_PROFILE_NAME': profile,
 'AWS_REGION': region,
 'FASTMCP_LOG_LEVEL': 'ERROR'
 }
 }
 n += 1
 if n:
 applied.append(f'aws ({n} profile(s))')
 if default_region:
 servers['awslabs.aws-api-mcp-server'].setdefault('env', {})['AWS_REGION'] = default_region

with open(mcp, 'w', encoding='utf-8') as f:
 json.dump(data, f, indent=2)
 f.write('\n')

print(', '.join(applied))
" "$CREDENTIALS_FILE" "$MCP_CONFIG")

 if [ -n "$applied" ]; then
 ok "Applied credentials from $CREDENTIALS_FILE: $applied"
 fi
}

# ── MCP helpers ──────────────────────────────────────────────────────────────

_mcp_server_dirs() {
 for channel in stable beta; do
 local src="$REPO_DIR/marketplace/$channel/mcp-servers"
 [ -d "$src" ] || continue
 for d in "$src"/*/; do
 [ -f "$d/config.json" ] || continue
 echo "$d"
 done
 done
}

_mcp_server_key() {
 python3 -c "import json,sys; print(list(json.load(open(sys.argv[1], encoding='utf-8')).keys())[0])" "$1"
}


# ── MCP list ─────────────────────────────────────────────────────────────────

_mcp_is_installed() {
 python3 -c "
import json, sys, os
path = sys.argv[1]
key = sys.argv[2]
if not os.path.isfile(path):
 print('no'); sys.exit()
raw = open(path, encoding='utf-8').read().strip()
if not raw:
 print('no'); sys.exit()
try:
 data = json.loads(raw)
except json.JSONDecodeError:
 print('no'); sys.exit()
if not isinstance(data, dict):
 print('no'); sys.exit()
print('yes' if key in data.get('mcpServers', {}) else 'no')
" "$MCP_CONFIG" "$1"
}

mcp_list() {
 info "MCP config file: $MCP_CONFIG"
 for channel in stable beta; do
 local src="$REPO_DIR/marketplace/$channel/mcp-servers"
 [ -d "$src" ] || continue
 local found=0
 local header_printed=0

 for d in "$src"/*/; do
 [ -f "$d/config.json" ] || continue
 found=1
 if [ "$header_printed" -eq 0 ]; then
 echo -e "\n${BLUE}[$channel] MCP Servers${NC}"
 header_printed=1
 fi
 local name
 name=$(basename "$d")
 local key
 key=$(_mcp_server_key "$d/config.json")
 local installed
 installed=$(_mcp_is_installed "$key")
 local desc=""
 if [ -f "$d/README.md" ]; then
 desc=$(sed -n '3p' "$d/README.md" | head -c 80)
 fi
 echo -e " $name (installed: $installed) $desc"
 done

 if [ "$found" -eq 0 ]; then
 echo -e "\n${BLUE}[$channel] MCP Servers${NC}"
 echo " (none)"
 fi
 done
}

# ── MCP install ──────────────────────────────────────────────────────────────

mcp_install() {
 if [ $# -eq 0 ]; then
 err "Usage: $(basename "$0") mcp-install <name|--all>"
 return 1
 fi

 _credentials_ensure || true

 local targets=()

 if [ "$1" = "--all" ]; then
 while IFS= read -r d; do
 targets+=("$d")
 done < <(_mcp_server_dirs)
 if [ ${#targets[@]} -eq 0 ]; then
 info "No MCP servers found locally. Pulling latest..."
 pull
 while IFS= read -r d; do
 targets+=("$d")
 done < <(_mcp_server_dirs)
 fi
 if [ ${#targets[@]} -eq 0 ]; then
 err "No MCP servers found in marketplace. Check $REPO_DIR/marketplace/*/mcp-servers/"
 return 1
 fi
 else
 for arg in "$@"; do
 local found=""
 for channel in stable beta; do
 local candidate="$REPO_DIR/marketplace/$channel/mcp-servers/$arg"
 if [ -f "$candidate/config.json" ]; then
 found="$candidate/"
 break
 fi
 done
 if [ -z "$found" ]; then
 info "MCP server '$arg' not found locally. Pulling latest..."
 pull
 for channel in stable beta; do
 local candidate="$REPO_DIR/marketplace/$channel/mcp-servers/$arg"
 if [ -f "$candidate/config.json" ]; then
 found="$candidate/"
 break
 fi
 done
 if [ -z "$found" ]; then
 err "MCP server not found: $arg"
 return 1
 fi
 fi
 targets+=("$found")
 done
 fi

 local count=0

 for d in "${targets[@]}"; do
 local name
 name=$(basename "$d")

 python3 -c "
import json, sys, os
mcp_path = sys.argv[1]
entry_path = sys.argv[2]

def read_mcp(p):
 if not os.path.isfile(p):
 return {}
 raw = open(p, encoding='utf-8').read().strip()
 if not raw:
 return {}
 try:
 d = json.loads(raw)
 except json.JSONDecodeError as e:
 print(f'[ai-apparatus] Warning: {p} is not valid JSON ({e}); re-initializing.', file=sys.stderr)
 return {}
 return d if isinstance(d, dict) else {}

data = read_mcp(mcp_path)
entry = json.load(open(entry_path, encoding='utf-8'))
key = list(entry.keys())[0]
data.setdefault('mcpServers', {})[key] = entry[key]
with open(mcp_path, 'w', encoding='utf-8') as f:
 json.dump(data, f, indent=2)
 f.write('\n')
" "$MCP_CONFIG" "$d/config.json"

 local key
 key=$(_mcp_server_key "$d/config.json")
 ok "Installed MCP server: $name ($key)"
 count=$((count + 1))
 done

 ok "Updated $MCP_CONFIG ($count server(s) added)."
 _credentials_apply
 _restart_hint
}

# ── MCP remove ───────────────────────────────────────────────────────────────

mcp_remove() {
 if [ $# -eq 0 ]; then
 err "Usage: $(basename "$0") mcp-remove <name> [name...]"
 return 1
 fi

 local count=0

 for arg in "$@"; do
 local found=""
 for channel in stable beta; do
 local candidate="$REPO_DIR/marketplace/$channel/mcp-servers/$arg"
 if [ -f "$candidate/config.json" ]; then
 found="$candidate/"
 break
 fi
 done
 if [ -z "$found" ]; then
 err "MCP server not found in marketplace: $arg"
 continue
 fi

 local key
 key=$(_mcp_server_key "$found/config.json")

 local result
 result=$(python3 -c "
import json, sys, os
mcp_path = sys.argv[1]
key = sys.argv[2]
if not os.path.isfile(mcp_path):
 print('missing'); sys.exit()
raw = open(mcp_path, encoding='utf-8').read().strip()
if not raw:
 print('missing'); sys.exit()
try:
 data = json.loads(raw)
except json.JSONDecodeError:
 print('missing'); sys.exit()
if not isinstance(data, dict):
 print('missing'); sys.exit()
if key not in data.get('mcpServers', {}):
 print('not_installed'); sys.exit()
del data['mcpServers'][key]
with open(mcp_path, 'w', encoding='utf-8') as f:
 json.dump(data, f, indent=2)
 f.write('\n')
print('removed')
" "$MCP_CONFIG" "$key")

 case "$result" in
 removed) ok "Removed MCP server: $arg ($key)"; count=$((count + 1)) ;;
 not_installed) info "MCP server not installed: $arg ($key)" ;;
 missing) info "No MCP config file found at $MCP_CONFIG" ;;
 esac
 done

 if [ "$count" -gt 0 ]; then
 ok "Removed $count server(s) from $MCP_CONFIG."
 _restart_hint
 fi
}

# ── MCP update (refresh configs for already-installed servers) ───────────────

mcp_update() {
 [ -f "$MCP_CONFIG" ] || return 0

 local count=0

 while IFS= read -r d; do
 local key
 key=$(_mcp_server_key "$d/config.json")
 [ "$(_mcp_is_installed "$key")" = "yes" ] || continue

 python3 -c "
import json, sys, os
mcp_path = sys.argv[1]
entry_path = sys.argv[2]

def read_mcp(p):
 if not os.path.isfile(p):
 return {}
 raw = open(p, encoding='utf-8').read().strip()
 if not raw:
 return {}
 try:
 d = json.loads(raw)
 except json.JSONDecodeError as e:
 print(f'[ai-apparatus] Warning: {p} is not valid JSON ({e}); re-initializing.', file=sys.stderr)
 return {}
 return d if isinstance(d, dict) else {}

data = read_mcp(mcp_path)
entry = json.load(open(entry_path, encoding='utf-8'))
key = list(entry.keys())[0]
data.setdefault('mcpServers', {})[key] = entry[key]
with open(mcp_path, 'w', encoding='utf-8') as f:
 json.dump(data, f, indent=2)
 f.write('\n')
" "$MCP_CONFIG" "$d/config.json"
 count=$((count + 1))
 done < <(_mcp_server_dirs)

 if [ "$count" -gt 0 ]; then
 ok "Refreshed $count MCP server config(s)."
 fi
 _credentials_apply
}

# ── Remove symlinks managed by this repo ─────────────────────────────────────

clean_links() {
 local removed=0
 local t

 if [ -d "$SKILLS_DIR" ]; then
 for link in "$SKILLS_DIR"/*; do
 [ -e "$link" ] || continue
 [ -L "$link" ] || continue
 t=$(readlink "$link" || true)
 case "$t" in
 "$REPO_DIR"/*)
 rm "$link"
 ok "Removed skill link: $(basename "$link")"
 removed=$((removed + 1))
 ;;
 esac
 done
 fi

 if [ -d "$RULES_DIR" ]; then
 for link in "$RULES_DIR"/*.mdc; do
 [ -e "$link" ] || continue
 [ -L "$link" ] || continue
 t=$(readlink "$link" || true)
 case "$t" in
 "$REPO_DIR"/*)
 rm "$link"
 ok "Removed rule link: $(basename "$link")"
 removed=$((removed + 1))
 ;;
 esac
 done
 fi

 if [ "$removed" -eq 0 ]; then
 info "No ai-apparatus skill or rule symlinks found under $SKILLS_DIR / $RULES_DIR"
 else
 ok "Removed $removed symlink(s). MCP entries are unchanged; use mcp-remove if needed."
 fi
}

# ── Main ─────────────────────────────────────────────────────────────────────

usage() {
 cat <<EOF
Usage: $(basename "$0") <command>

Commands:
 install Clone repo, link skills, install session hook (first-time setup)
 update Pull latest, re-link skills, refresh MCP configs (session hook)
 list Show available skills and install status
 hook Install the Cursor session hook only
 clean-links Remove skill and rule symlinks created from this repo (MCP untouched)

MCP Servers:
 mcp-list Show available MCP servers and install status
 mcp-install Install MCP server(s): mcp-install <name> [name...] | --all
 mcp-remove Remove MCP server(s): mcp-remove <name> [name...]

Environment:
 AI_APPARATUS_AGENT Agent preset: cursor | claude-desktop | claude-code | vscode | copilot | generic
 AI_APPARATUS_DIR Override repo location (default: ~/.local/share/ai-apparatus)
 AI_APPARATUS_CREDENTIALS Override secrets YAML (default: ~/.config/ai-apparatus/credentials.yml)
 AI_APPARATUS_SKILLS_DIR / AI_APPARATUS_RULES_DIR / AI_APPARATUS_MCP_CONFIG
 Override install paths (optional; bypasses preset layout)

A successful install persists AI_APPARATUS_AGENT to ~/.config/ai-apparatus/agent
so non-interactive updates (e.g. Cursor hook) use the same layout.
EOF
}

main() {
 case "${1:-install}" in
 install) clone && pull && link_skills && link_rules && install_hook && _persist_agent ;;
 update) pull && link_skills && link_rules && mcp_update && _persist_agent ;;
 list) list ;;
 mcp-list) mcp_list ;;
 mcp-install) shift; mcp_install "$@" ;;
 mcp-remove) shift; mcp_remove "$@" ;;
 hook) install_hook ;;
 clean-links) clean_links ;;
 -h|--help|help) usage ;;
 *) err "Unknown command: $1"; usage; exit 1 ;;
 esac
}

main "$@"
