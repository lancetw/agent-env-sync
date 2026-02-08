#!/usr/bin/env bash
# agent-export.sh — Scan agent environment and export a plain-text list + config files
# Usage: ./agent-export.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
OUTPUT_DIR="${SCRIPT_DIR}/output"
LIST_FILE="${OUTPUT_DIR}/agent-env.txt"
CONFIGS_DIR="${OUTPUT_DIR}/configs/claude-code"
HOME_DIR="${HOME}"

# --- helpers ---

log() { printf '\033[1;34m[scan]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[warn]\033[0m %s\n' "$*"; }
die() { printf '\033[1;31m[error]\033[0m %s\n' "$*" >&2; exit 1; }

command -v jq >/dev/null 2>&1 || die "Required command not found: jq"

# --- 1. Scan skill repos ---

SKILL_LOCK="${HOME_DIR}/.agents/.skill-lock.json"
SKILL_LINES=""

if [[ -f "${SKILL_LOCK}" ]]; then
  SKILL_LINES=$(jq -r '[.skills | to_entries[].value.source] | unique | sort | .[]' "${SKILL_LOCK}")
  SKILL_COUNT=$(echo "${SKILL_LINES}" | grep -c . || true)
  log "Skills: found ${SKILL_COUNT} repos"
else
  warn "Skill lock file not found: ${SKILL_LOCK}"
fi

# --- 2. Scan Claude Code plugins ---

INSTALLED_PLUGINS="${HOME_DIR}/.claude/plugins/installed_plugins.json"
PLUGIN_LINES=""

if [[ -f "${INSTALLED_PLUGINS}" ]]; then
  PLUGIN_LINES=$(jq -r '.plugins | keys | sort | .[]' "${INSTALLED_PLUGINS}")
  PLUGIN_COUNT=$(echo "${PLUGIN_LINES}" | grep -c . || true)
  log "Claude Code plugins: found ${PLUGIN_COUNT}"
else
  warn "Installed plugins file not found: ${INSTALLED_PLUGINS}"
fi

# --- 3. Write agent-env.txt ---

mkdir -p "${OUTPUT_DIR}"
mkdir -p "${CONFIGS_DIR}"

{
  echo "# skills"
  if [[ -n "${SKILL_LINES}" ]]; then
    echo "${SKILL_LINES}"
  fi
  echo ""
  echo "# claude-code/plugins"
  if [[ -n "${PLUGIN_LINES}" ]]; then
    echo "${PLUGIN_LINES}"
  fi
} > "${LIST_FILE}"

log "List written: ${LIST_FILE}"

# --- 4. Copy config files ---

copy_config() {
  local src="$1"
  local dest_name="$2"
  if [[ -f "${src}" ]]; then
    cp "${src}" "${CONFIGS_DIR}/${dest_name}"
    log "  Copied: output/configs/claude-code/${dest_name}"
  else
    warn "  Not found: ${src}"
  fi
}

log "Config files:"
copy_config "${HOME_DIR}/.claude/CLAUDE.md" "CLAUDE.md"
copy_config "${HOME_DIR}/.claude/settings.json" "settings.json"

# --- summary ---

echo ""
echo "========================================="
echo "  Export Complete"
echo "========================================="
echo ""
echo "  Skills:      ${SKILL_COUNT:-0}"
echo "  Plugins:     ${PLUGIN_COUNT:-0}"
  echo "  Configs:     output/configs/claude-code/"
echo ""
echo "  Files:"
echo "    ${LIST_FILE}"
echo "    ${CONFIGS_DIR}/"
echo ""
