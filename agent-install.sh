#!/usr/bin/env bash
# agent-install.sh — Install agent environment from plain-text list + config files
# Usage: ./agent-install.sh [options]
#
# Options:
#   --skip-plugins    Skip Claude Code plugin installation
#   --skip-skills     Skip skills installation
#   --skip-configs    Skip config file restoration

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
OUTPUT_DIR="${SCRIPT_DIR}/output"
LIST_FILE="${OUTPUT_DIR}/agent-env.txt"
CONFIGS_DIR="${OUTPUT_DIR}/configs/claude-code"
HOME_DIR="${HOME}"
BACKUP_SUFFIX=".bak.$(date +%Y%m%d%H%M%S)"

# --- parse args ---

SKIP_PLUGINS=false
SKIP_SKILLS=false
SKIP_CONFIGS=false

for arg in "$@"; do
  case "${arg}" in
    --skip-plugins) SKIP_PLUGINS=true ;;
    --skip-skills)  SKIP_SKILLS=true ;;
    --skip-configs) SKIP_CONFIGS=true ;;
    --help|-h)
      sed -n '2,9p' "$0"
      exit 0
      ;;
    -*)
      echo "Unknown option: ${arg}" >&2
      exit 1
      ;;
  esac
done

# --- helpers ---

log() { printf '\033[1;32m[setup]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[warn]\033[0m %s\n' "$*"; }
skip() { printf '\033[1;36m[skip]\033[0m %s\n' "$*"; }
die() { printf '\033[1;31m[error]\033[0m %s\n' "$*" >&2; exit 1; }

# --- validate ---

[[ -f "${LIST_FILE}" ]] || die "List file not found: ${LIST_FILE}"

# --- prerequisites ---

log "Checking prerequisites..."
MISSING=()
command -v jq >/dev/null 2>&1 || MISSING+=("jq")
if [[ "${SKIP_PLUGINS}" == false ]]; then
  command -v claude >/dev/null 2>&1 || MISSING+=("claude")
fi
if [[ "${SKIP_SKILLS}" == false ]]; then
  command -v npx >/dev/null 2>&1 || MISSING+=("npx")
fi
if [[ ${#MISSING[@]} -gt 0 ]]; then
  die "Missing required commands: ${MISSING[*]}"
fi

# --- scan local installed ---

LOCAL_SKILLS=()
SKILL_LOCK="${HOME_DIR}/.agents/.skill-lock.json"
if [[ -f "${SKILL_LOCK}" ]]; then
  while IFS= read -r s; do
    LOCAL_SKILLS+=("${s}")
  done < <(jq -r '[.skills | to_entries[].value.source] | unique | .[]' "${SKILL_LOCK}")
fi

LOCAL_PLUGINS=()
INSTALLED_PLUGINS="${HOME_DIR}/.claude/plugins/installed_plugins.json"
if [[ -f "${INSTALLED_PLUGINS}" ]]; then
  while IFS= read -r p; do
    LOCAL_PLUGINS+=("${p}")
  done < <(jq -r '.plugins | keys | .[]' "${INSTALLED_PLUGINS}")
fi

is_installed() {
  local needle="$1"
  shift
  for item in "$@"; do
    [[ "${item}" == "${needle}" ]] && return 0
  done
  return 1
}

# --- parse list file ---

SKILLS=()
PLUGINS=()
CURRENT_SECTION=""

while IFS= read -r line; do
  # skip empty lines
  [[ -z "${line}" ]] && continue
  # section header
  if [[ "${line}" == "# "* ]]; then
    CURRENT_SECTION="${line#\# }"
    continue
  fi
  case "${CURRENT_SECTION}" in
    skills)              SKILLS+=("${line}") ;;
    claude-code/plugins) PLUGINS+=("${line}") ;;
  esac
done < "${LIST_FILE}"

# --- filter already installed ---

MISSING_SKILLS=()
for repo in "${SKILLS[@]}"; do
  is_installed "${repo}" "${LOCAL_SKILLS[@]+"${LOCAL_SKILLS[@]}"}" || MISSING_SKILLS+=("${repo}")
done

MISSING_PLUGINS=()
for name in "${PLUGINS[@]}"; do
  is_installed "${name}" "${LOCAL_PLUGINS[@]+"${LOCAL_PLUGINS[@]}"}" || MISSING_PLUGINS+=("${name}")
done

SKIPPED_SKILLS=$(( ${#SKILLS[@]} - ${#MISSING_SKILLS[@]} ))
SKIPPED_PLUGINS=$(( ${#PLUGINS[@]} - ${#MISSING_PLUGINS[@]} ))

# --- print plan ---

echo ""
echo "========================================="
echo "  Install Plan"
echo "========================================="
if [[ "${SKIP_SKILLS}" == true ]]; then
  echo "  [SKIP] Skills"
elif [[ ${#MISSING_SKILLS[@]} -eq 0 ]]; then
  echo "  [  OK] Skills — all ${#SKILLS[@]} already installed"
else
  echo "  [  OK] Skills — ${#MISSING_SKILLS[@]} to install (${SKIPPED_SKILLS} already installed)"
fi
if [[ "${SKIP_PLUGINS}" == true ]]; then
  echo "  [SKIP] Claude Code plugins"
elif [[ ${#MISSING_PLUGINS[@]} -eq 0 ]]; then
  echo "  [  OK] Claude Code plugins — all ${#PLUGINS[@]} already installed"
else
  echo "  [  OK] Claude Code plugins — ${#MISSING_PLUGINS[@]} to install (${SKIPPED_PLUGINS} already installed)"
fi
[[ "${SKIP_CONFIGS}" == true ]] && echo "  [SKIP] Config files" || echo "  [  OK] Config files (output/configs/claude-code/)"
echo "========================================="
echo ""

# Nothing to do?
if [[ ${#MISSING_SKILLS[@]} -eq 0 && ${#MISSING_PLUGINS[@]} -eq 0 && "${SKIP_CONFIGS}" == false ]]; then
  log "All skills and plugins already installed. Only config files will be restored."
fi

read -r -p "Proceed? [Y/n] " confirm
if [[ "${confirm}" =~ ^[Nn] ]]; then
  echo "Aborted."
  exit 0
fi

ERRORS=()

# --- 1. Skills ---

if [[ "${SKIP_SKILLS}" == true ]]; then
  skip "Skills"
elif [[ ${#MISSING_SKILLS[@]} -eq 0 ]]; then
  log "Skills: nothing to install"
else
  log "Installing ${#MISSING_SKILLS[@]} skills..."
  local_i=0
  total=${#MISSING_SKILLS[@]}
  for repo in "${MISSING_SKILLS[@]}"; do
    local_i=$((local_i + 1))
    log "  [${local_i}/${total}] ${repo}"
    if ! npx -y skills add "${repo}" -g --all -y; then
      warn "  Failed: ${repo}"
      ERRORS+=("skill: ${repo}")
    fi
  done
fi

# --- 2. Claude Code plugins ---

if [[ "${SKIP_PLUGINS}" == true ]]; then
  skip "Claude Code plugins"
elif [[ ${#MISSING_PLUGINS[@]} -eq 0 ]]; then
  log "Claude Code plugins: nothing to install"
else
  log "Installing ${#MISSING_PLUGINS[@]} Claude Code plugins..."
  local_i=0
  total=${#MISSING_PLUGINS[@]}
  for full_name in "${MISSING_PLUGINS[@]}"; do
    local_i=$((local_i + 1))
    log "  [${local_i}/${total}] ${full_name}"
    if ! claude plugin install "${full_name}"; then
      warn "  Failed: ${full_name}"
      ERRORS+=("plugin: ${full_name}")
    fi
  done
fi

# --- 3. Config files ---

if [[ "${SKIP_CONFIGS}" == true ]]; then
  skip "Config files"
else
  log "Restoring config files..."

  restore_file() {
    local src="$1"
    local dest="$2"

    if [[ ! -f "${src}" ]]; then
      warn "  Source not found: ${src}"
      return
    fi

    mkdir -p "$(dirname "${dest}")"

    if [[ -f "${dest}" ]]; then
      log "  Backing up: ${dest} → ${dest}${BACKUP_SUFFIX}"
      cp "${dest}" "${dest}${BACKUP_SUFFIX}"
    fi

    log "  Writing: ${dest}"
    cp "${src}" "${dest}"
  }

  restore_file "${CONFIGS_DIR}/CLAUDE.md" "${HOME_DIR}/.claude/CLAUDE.md"
  restore_file "${CONFIGS_DIR}/settings.json" "${HOME_DIR}/.claude/settings.json"
fi

# --- summary ---

echo ""
echo "========================================="
echo "  Install Complete"
echo "========================================="

if [[ ${#ERRORS[@]} -gt 0 ]]; then
  echo ""
  echo "  Errors (${#ERRORS[@]}):"
  for err in "${ERRORS[@]}"; do
    echo "    - ${err}"
  done
fi

echo ""
echo "  Restart Claude Code to apply changes."
echo ""
