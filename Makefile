.PHONY: help lint test test-skill list sync clean mcp-list mcp-lint mcp-install mcp-remove

MARKETPLACE := marketplace
STABLE := $(MARKETPLACE)/stable/skills
BETA := $(MARKETPLACE)/beta/skills
STABLE_MCP := $(MARKETPLACE)/stable/mcp-servers
BETA_MCP := $(MARKETPLACE)/beta/mcp-servers

help: ## Show available targets
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2}'

lint: ## Validate all skill and MCP server manifests
	@echo "==> Validating marketplace.json..."
	@python3 -c "import json; json.load(open('.cursor-plugin/marketplace.json'))" \
		&& echo "    OK" || (echo "    INVALID" && exit 1)
	@echo ""
	@echo "==> Validating skills..."
	@$(MAKE) --no-print-directory _lint-channel DIR=$(STABLE) CH=stable
	@$(MAKE) --no-print-directory _lint-channel DIR=$(BETA) CH=beta
	@echo ""
	@echo "==> Validating MCP servers..."
	@$(MAKE) --no-print-directory _lint-mcp-channel DIR=$(STABLE_MCP) CH=stable
	@$(MAKE) --no-print-directory _lint-mcp-channel DIR=$(BETA_MCP) CH=beta
	@echo ""
	@echo "All checks passed."

_lint-channel:
	@if [ -d "$(DIR)" ]; then \
		found=0; \
		for d in $(DIR)/*/; do \
			name=$$(basename "$$d"); \
			if [ -f "$$d/SKILL.md" ]; then skill_md="$$d/SKILL.md"; \
			elif [ -f "$$d/skills/$$name/SKILL.md" ]; then skill_md="$$d/skills/$$name/SKILL.md"; \
			else continue; fi; \
			found=1; \
			head -1 "$$skill_md" | grep -q '^---$$' \
				|| (echo "    FAIL [$(CH)] $$name — missing frontmatter" && exit 1); \
			grep -q '^name:' "$$skill_md" \
				|| (echo "    FAIL [$(CH)] $$name — missing name field" && exit 1); \
			grep -q '^description:' "$$skill_md" \
				|| (echo "    FAIL [$(CH)] $$name — missing description field" && exit 1); \
			lines=$$(wc -l < "$$skill_md" | tr -d ' '); \
			if [ "$$lines" -gt 500 ]; then \
				echo "    WARN [$(CH)] $$name — $$lines lines (recommended < 500)"; \
			fi; \
			echo "    OK   [$(CH)] $$name ($$lines lines)"; \
		done; \
		if [ "$$found" -eq 0 ]; then echo "    (none)"; fi; \
	fi

test: lint test-skill ## Run all checks

test-skill: ## Test a skill (SKILL=create-pr CHANNEL=stable)
	@SKILL=$${SKILL:-create-pr}; \
	CH=$${CHANNEL:-stable}; \
	DIR="$(MARKETPLACE)/$$CH/skills/$$SKILL"; \
	if [ -f "$$DIR/SKILL.md" ]; then SKILL_MD="$$DIR/SKILL.md"; \
	elif [ -f "$$DIR/skills/$$SKILL/SKILL.md" ]; then SKILL_MD="$$DIR/skills/$$SKILL/SKILL.md"; \
	else SKILL_MD=""; fi; \
	echo "==> Testing skill: $$SKILL [$$CH]"; \
	echo ""; \
	[ -d "$$DIR" ]          || (echo "    FAIL — $$DIR not found" && exit 1); \
	[ -n "$$SKILL_MD" ]     || (echo "    FAIL — missing SKILL.md (checked $$DIR/SKILL.md and $$DIR/skills/$$SKILL/SKILL.md)" && exit 1); \
	head -1 "$$SKILL_MD" | grep -q '^---$$' \
		|| (echo "    FAIL — missing frontmatter" && exit 1); \
	grep -q '^name:' "$$SKILL_MD" \
		|| (echo "    FAIL — missing name" && exit 1); \
	grep -q '^description:' "$$SKILL_MD" \
		|| (echo "    FAIL — missing description" && exit 1); \
	LINES=$$(wc -l < "$$SKILL_MD" | tr -d ' '); \
	echo "    SKILL.md: $$LINES lines"; \
	echo ""; \
	TMP=$$(mktemp -d); \
	ln -s "$$(cd "$$DIR" && pwd)" "$$TMP/$$SKILL"; \
	echo "    Simulated symlink: $$TMP/$$SKILL → $$DIR"; \
	(ls "$$TMP/$$SKILL/SKILL.md" >/dev/null 2>&1 || ls "$$TMP/$$SKILL/skills/$$SKILL/SKILL.md" >/dev/null 2>&1) && echo "    Cursor would discover SKILL.md"; \
	rm -rf "$$TMP"; \
	echo ""; \
	echo "    PASS"

list: ## List all available skills and MCP servers
	@echo "Skills:"
	@for ch in stable beta; do \
		dir="$(MARKETPLACE)/$$ch/skills"; \
		[ -d "$$dir" ] || continue; \
		echo "  [$$ch]"; \
		for d in "$$dir"/*/; do \
			name=$$(basename "$$d"); \
			[ -f "$$d/SKILL.md" ] || [ -f "$$d/skills/$$name/SKILL.md" ] || continue; \
			echo "    $$name"; \
		done; \
	done
	@echo ""
	@echo "MCP Servers:"
	@for ch in stable beta; do \
		dir="$(MARKETPLACE)/$$ch/mcp-servers"; \
		[ -d "$$dir" ] || continue; \
		echo "  [$$ch]"; \
		found=0; \
		for d in "$$dir"/*/; do \
			[ -f "$$d/config.json" ] || continue; \
			found=1; \
			echo "    $$(basename "$$d")"; \
		done; \
		if [ "$$found" -eq 0 ]; then echo "    (none)"; fi; \
	done

sync: ## Sync skills to ~/.cursor/skills via symlinks
	@bash scripts/install.sh update

clean: ## Remove symlinks created by this marketplace
	@echo "Removing symlinked skills..."
	@for ch in stable beta; do \
		for d in $(MARKETPLACE)/$$ch/skills/*/; do \
			[ -d "$$d" ] || continue; \
			name=$$(basename "$$d"); \
			target="$$HOME/.cursor/skills/$$name"; \
			if [ -L "$$target" ]; then \
				rm "$$target" && echo "  Removed: $$name"; \
			fi; \
		done; \
	done
	@echo "Done."

# ── MCP server targets ──────────────────────────────────────────────────────

_lint-mcp-channel:
	@if [ -d "$(DIR)" ]; then \
		found=0; \
		for d in $(DIR)/*/; do \
			[ -f "$$d/config.json" ] || continue; \
			found=1; \
			name=$$(basename "$$d"); \
			python3 -c "import json; d=json.load(open('$$d/config.json')); assert len(d)==1, 'expected exactly 1 key'" \
				|| (echo "    FAIL [$(CH)] $$name — invalid config.json" && exit 1); \
			[ -f "$$d/README.md" ] \
				|| (echo "    FAIL [$(CH)] $$name — missing README.md" && exit 1); \
			echo "    OK   [$(CH)] $$name"; \
		done; \
		if [ "$$found" -eq 0 ]; then echo "    (none)"; fi; \
	fi

mcp-lint: ## Validate all MCP server configs
	@echo "==> Validating MCP servers..."
	@$(MAKE) --no-print-directory _lint-mcp-channel DIR=$(STABLE_MCP) CH=stable
	@$(MAKE) --no-print-directory _lint-mcp-channel DIR=$(BETA_MCP) CH=beta
	@echo ""
	@echo "All MCP checks passed."

mcp-list: ## List MCP servers with install status
	@bash scripts/install.sh mcp-list

mcp-install: ## Install an MCP server (NAME=aws-cloudwatch)
	@if [ -z "$(NAME)" ]; then \
		echo "Usage: make mcp-install NAME=<server-name>"; \
		echo "       make mcp-install NAME=--all"; \
		exit 1; \
	fi
	@bash scripts/install.sh mcp-install $(NAME)

mcp-remove: ## Remove an MCP server (NAME=aws-cloudwatch)
	@if [ -z "$(NAME)" ]; then \
		echo "Usage: make mcp-remove NAME=<server-name>"; \
		exit 1; \
	fi
	@bash scripts/install.sh mcp-remove $(NAME)
