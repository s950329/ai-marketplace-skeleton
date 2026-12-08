#!/usr/bin/env bash
set -euo pipefail

# ============================================================
# Plugin Marketplace Install Script
#
# Detects the agent CLIs on this machine and installs the
# plugins of this repo into each of them.
# ============================================================

REPO_DEFAULT=""
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

# --- Colors ---
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
CYAN='\033[0;36m'
NC='\033[0m'

info()  { printf "${CYAN}[INFO]${NC} %s\n" "$*"; }
ok()    { printf "${GREEN}[OK]${NC} %s\n" "$*"; }
warn()  { printf "${YELLOW}[WARN]${NC} %s\n" "$*"; }
err()   { printf "${RED}[ERROR]${NC} %s\n" "$*"; }

# --- Supported CLIs ---
# "<command>|<display name>|<install method>"
#   marketplace : register this repo as a marketplace, then install plugins by name
#   local       : install each plugin from its folder in this checkout
#   package     : install the whole repo as one package (all plugins)
TOOL_TABLE=(
  "claude|Claude Code|marketplace"
  "copilot|GitHub Copilot CLI|marketplace"
  "codex|OpenAI Codex CLI|marketplace"
  "gemini|Gemini CLI|local"
  "agy|Antigravity CLI|local"
  "pi|Pi|package"
)

tool_field() { echo "$1" | cut -d'|' -f"$2"; }

# --- Discover plugins (every plugins/<name>/ with a plugin.json) ---
PLUGINS=()
for dir in "${ROOT_DIR}"/plugins/*/; do
  [[ -f "${dir}plugin.json" ]] && PLUGINS+=("$(basename "$dir")")
done
if [[ ${#PLUGINS[@]} -eq 0 ]]; then
  err "No plugins found under ${ROOT_DIR}/plugins/"
  exit 1
fi

# --- Detect CLI tools ---
TOOLS=()
for entry in "${TOOL_TABLE[@]}"; do
  if command -v "$(tool_field "$entry" 1)" &>/dev/null; then
    TOOLS+=("$entry")
    info "Detected $(tool_field "$entry" 2)"
  fi
done

# --- Resolve repo path ---
REPO=""
REMOTE_URL=$(git -C "$ROOT_DIR" remote get-url origin 2>/dev/null || true)
if [[ -n "$REMOTE_URL" ]]; then
  # Parse owner/repo from git remote URL
  REPO=$(echo "$REMOTE_URL" | sed -E 's#.+[:/]([^/]+/[^/.]+)(\.git)?$#\1#')
  info "Detected repo from git remote: ${REPO}"
fi

if [[ -z "$REPO" ]]; then
  if [[ -n "$REPO_DEFAULT" ]]; then
    echo -n "Enter repo (owner/repo) [${REPO_DEFAULT}]: "
  else
    echo -n "Enter repo (owner/repo): "
  fi
  read -r REPO_INPUT || true
  REPO="${REPO_INPUT:-$REPO_DEFAULT}"
  if [[ -z "$REPO" ]]; then
    err "No repo specified. Please provide a path in owner/repo format."
    exit 1
  fi
fi

if [[ ${#TOOLS[@]} -eq 0 ]]; then
  warn "No supported agent CLI found (claude, copilot, codex, gemini, agy, pi)."
  warn "For any other agent, install the skills with: npx skills add ${REPO}"
  exit 0
fi

# --- Marketplace name: the "name" field of marketplace.json ---
MARKETPLACE_NAME=$(sed -n 's/^[[:space:]]*"name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "${ROOT_DIR}/marketplace.json" | head -n 1)
MARKETPLACE_NAME="${MARKETPLACE_NAME:-${REPO##*/}}"

# --- Selection menus ---
# pick_many <label> <item>... → sets PICKED to the chosen items (default: all)
PICKED=()
pick_many() {
  local label="$1"; shift
  local items=("$@")
  local i choice
  PICKED=()

  echo ""
  echo "========================================="
  echo "  ${label}"
  echo "========================================="
  for i in "${!items[@]}"; do
    echo "  [$((i + 1))] ${items[$i]}"
  done
  echo "  [0] Cancel"
  echo "========================================="
  echo -n "Enter numbers separated by spaces [all]: "
  read -r choice || true

  if [[ -z "$choice" ]]; then
    PICKED=("${items[@]}")
    return
  fi
  for i in $choice; do
    if [[ "$i" == "0" ]]; then
      info "Installation cancelled"
      exit 0
    fi
    if ! [[ "$i" =~ ^[0-9]+$ ]] || (( i < 1 || i > ${#items[@]} )); then
      err "Invalid option: ${i}"
      exit 1
    fi
    PICKED+=("${items[$((i - 1))]}")
  done
}

TOOL_LABELS=()
for entry in "${TOOLS[@]}"; do
  TOOL_LABELS+=("$(tool_field "$entry" 2)")
done

pick_many "Select tools to install into:" "${TOOL_LABELS[@]}"
SELECTED_TOOLS=()
for label in "${PICKED[@]}"; do
  for entry in "${TOOLS[@]}"; do
    [[ "$(tool_field "$entry" 2)" == "$label" ]] && SELECTED_TOOLS+=("$entry")
  done
done

pick_many "Select plugins to install:" "${PLUGINS[@]}"
SELECTED_PLUGINS=("${PICKED[@]}")

# --- Installers ---
FAILED=0

install_marketplace() {
  local cli="$1" label="$2" plugin
  info "[${label}] Registering marketplace: ${REPO} ..."
  if "$cli" plugin marketplace add "$REPO" 2>/dev/null; then
    ok "[${label}] Marketplace registered (name: ${MARKETPLACE_NAME})"
  else
    warn "[${label}] Marketplace may already be registered — continuing installation..."
  fi

  for plugin in "${SELECTED_PLUGINS[@]}"; do
    info "[${label}] Installing ${plugin} ..."
    # Codex uses `plugin add`; Claude Code and Copilot CLI use `plugin install`.
    local verb="install"
    [[ "$cli" == "codex" ]] && verb="add"
    if "$cli" plugin "$verb" "${plugin}@${MARKETPLACE_NAME}"; then
      ok "[${label}] ${plugin} installed successfully"
    else
      err "[${label}] ${plugin} installation failed"
      FAILED=1
    fi
  done
}

install_local() {
  local cli="$1" label="$2" plugin plugin_dir
  for plugin in "${SELECTED_PLUGINS[@]}"; do
    plugin_dir="${ROOT_DIR}/plugins/${plugin}"
    info "[${label}] Installing ${plugin} from ${plugin_dir} ..."
    local cmd=("$cli" plugin install "$plugin_dir")
    [[ "$cli" == "gemini" ]] && cmd=("$cli" extensions install "$plugin_dir")
    if "${cmd[@]}"; then
      ok "[${label}] ${plugin} installed successfully"
    else
      err "[${label}] ${plugin} installation failed"
      FAILED=1
    fi
  done
}

install_package() {
  local cli="$1" label="$2"
  info "[${label}] Installing https://github.com/${REPO} (includes every plugin) ..."
  if "$cli" install "https://github.com/${REPO}"; then
    ok "[${label}] Installed successfully"
  else
    err "[${label}] Installation failed"
    FAILED=1
  fi
}

for entry in "${SELECTED_TOOLS[@]}"; do
  cli="$(tool_field "$entry" 1)"
  label="$(tool_field "$entry" 2)"
  echo ""
  case "$(tool_field "$entry" 3)" in
    marketplace) install_marketplace "$cli" "$label" ;;
    local)       install_local "$cli" "$label" ;;
    package)     install_package "$cli" "$label" ;;
  esac
done

# --- Installation summary ---
echo ""
echo "========================================="
if [[ "$FAILED" -eq 0 ]]; then
  printf "${GREEN}  Installation complete!${NC}\n"
else
  printf "${YELLOW}  Installation finished with errors (see above).${NC}\n"
fi
echo "========================================="
echo ""
echo "Installed skills:"
echo ""

for plugin in "${SELECTED_PLUGINS[@]}"; do
  printf "  ${CYAN}%s${NC}\n" "$plugin"
  for skill_dir in "${ROOT_DIR}/plugins/${plugin}"/skills/*/; do
    [[ -f "${skill_dir}SKILL.md" ]] && echo "    $(basename "$skill_dir")"
  done
  echo ""
done

echo "How to call a skill (example: plugin \"my-plugin\", skill \"my-skill\"):"
echo "  Claude Code / Copilot CLI : /my-plugin:my-skill"
echo "  Codex CLI                 : \$my-plugin:my-skill"
echo "  Antigravity               : /my-skill"
echo "  Gemini CLI                : ask for the skill by name"
echo "  Pi                        : /skill:my-skill"
echo ""
echo "Using another agent (Cursor, OpenCode, Amp, ...)? Run: npx skills add ${REPO}"

exit "$FAILED"
