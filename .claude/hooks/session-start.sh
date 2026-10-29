#!/bin/bash
set -euo pipefail

# Só em sessões remotas (Claude Code na web)
if [ "${CLAUDE_CODE_REMOTE:-}" != "true" ]; then
  exit 0
fi

# Instala os squads do Xquads como skills em ~/.claude/skills (idempotente)
if [ -f "$HOME/.claude/skills/xquads/SKILL.md" ]; then
  exit 0
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
git clone --depth 1 https://github.com/ohmyjahh/xquads-squads.git "$tmp/xquads-squads"
bash "$tmp/xquads-squads/install.sh" --copy
