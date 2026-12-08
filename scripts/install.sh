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
  "pi|Pi (always installs every plugin)|package"
)

tool_field() { echo "$1" | cut -d'|' -f"$2"; }

# --- Discover plugins (every plugins/<name>/ with a plugin.json) ---
PLUGINS=()
for dir in "${ROOT_DIR}"/plugins/*/; do
  [[ -f "${dir}plugin.json" ]] && PLUGINS+=("$(basename "$dir")")
done

# --- Detect CLI tools ---
TOOLS=()
for entry in "${TOOL_TABLE[@]}"; do
  if command -v "$(tool_field "$entry" 1)" &>/dev/null; then
    TOOLS+=("$entry")
    info "Detected $(tool_field "$entry" 2)"
  fi
done

# --- Resolve repo path (owner/repo) ---
# Only tools that install from GitHub need it, so it is asked for on demand.
REPO=""
REMOTE_URL=$(git -C "$ROOT_DIR" remote get-url origin 2>/dev/null || true)
if [[ -n "$REMOTE_URL" ]]; then
  # Parse owner/repo from git remote URL
  REPO=$(echo "$REMOTE_URL" | sed -E 's#.+[:/]([^/]+/[^/.]+)(\.git)?$#\1#')
  info "Detected repo from git remote: ${REPO}"
fi

require_repo() {
  [[ -n "$REPO" ]] && return
  if [[ -n "$REPO_DEFAULT" ]]; then
    echo -n "Enter repo (owner/repo) [${REPO_DEFAULT}]: "
  else
    echo -n "Enter repo (owner/repo): "
  fi
  read -r REPO_INPUT || { echo ""; err "No input — nothing was installed."; exit 1; }
  REPO="${REPO_INPUT:-$REPO_DEFAULT}"
  if [[ -z "$REPO" ]]; then
    err "No repo specified. Please provide a path in owner/repo format."
    exit 1
  fi
}

if [[ ${#TOOLS[@]} -eq 0 ]]; then
  warn "No supported agent CLI found (claude, copilot, codex, gemini, agy, pi)."
  warn "For any other agent, install the skills with: npx skills add ${REPO:-<owner/repo>}"
  exit 0
fi

# --- Marketplace name: the "name" field of marketplace.json ---
MARKETPLACE_JSON="${ROOT_DIR}/marketplace.json"
MARKETPLACE_NAME=""
if command -v python3 &>/dev/null; then
  MARKETPLACE_NAME=$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1])).get("name") or "")' "$MARKETPLACE_JSON" 2>/dev/null || true)
elif command -v jq &>/dev/null; then
  MARKETPLACE_NAME=$(jq -r '.name // empty' "$MARKETPLACE_JSON" 2>/dev/null || true)
fi

# --- Selection menus ---
# pick_many <label> <skip label or ""> <item>... → sets PICKED to the chosen
# items (default: all). With a skip label, "s" is offered and leaves PICKED empty.
PICKED=()
pick_many() {
  local label="$1" skip_label="$2"; shift 2
  local items=("$@")
  local i n p choice picked_before
  PICKED=()

  echo ""
  echo "========================================="
  echo "  ${label}"
  echo "========================================="
  for i in "${!items[@]}"; do
    echo "  [$((i + 1))] ${items[$i]}"
  done
  [[ -n "$skip_label" ]] && echo "  [s] ${skip_label}"
  echo "  [0] Cancel"
  echo "========================================="
  echo -n "Enter numbers separated by spaces [all]: "
  # End of input (Ctrl-D, closed stdin) is not an answer: stop before installing.
  read -r choice || { echo ""; err "No input — nothing was installed."; exit 1; }

  if [[ -z "$choice" ]]; then
    PICKED=("${items[@]}")
    return
  fi
  if [[ -n "$skip_label" && ( "$choice" == "s" || "$choice" == "S" ) ]]; then
    return
  fi
  for i in $choice; do
    if ! [[ "$i" =~ ^[0-9]{1,4}$ ]]; then
      err "Invalid option: ${i}"
      exit 1
    fi
    n=$((10#$i))  # always decimal, so "08" is 8
    if (( n == 0 )); then
      info "Installation cancelled"
      exit 0
    fi
    if (( n > ${#items[@]} )); then
      err "Invalid option: ${i}"
      exit 1
    fi
    # Ignore an item that was already picked.
    picked_before=0
    for p in ${PICKED[@]+"${PICKED[@]}"}; do
      [[ "$p" == "${items[$((n - 1))]}" ]] && picked_before=1
    done
    (( picked_before )) || PICKED+=("${items[$((n - 1))]}")
  done
}

TOOL_LABELS=()
for entry in "${TOOLS[@]}"; do
  TOOL_LABELS+=("$(tool_field "$entry" 2)")
done

pick_many "Select tools to install into:" "" "${TOOL_LABELS[@]}"
SELECTED_TOOLS=()
for label in "${PICKED[@]}"; do
  for entry in "${TOOLS[@]}"; do
    [[ "$(tool_field "$entry" 2)" == "$label" ]] && SELECTED_TOOLS+=("$entry")
  done
done

# Plugins that live in other repos (marketplace entries with a remote source)
# are not listed here: register the marketplace, then install them by name.
if [[ ${#PLUGINS[@]} -eq 0 ]]; then
  info "No plugin folders in this checkout — only registering the marketplace."
  PICKED=()
else
  pick_many "Select plugins to install:" "Skip — only register the marketplace" "${PLUGINS[@]}"
fi
SELECTED_PLUGINS=(${PICKED[@]+"${PICKED[@]}"})
SKIP_PLUGINS=0
[[ ${#SELECTED_PLUGINS[@]} -eq 0 ]] && SKIP_PLUGINS=1

# --- Collect everything the selected tools need before installing anything ---
NEEDS_REPO=0
NEEDS_MARKETPLACE=0
for entry in "${SELECTED_TOOLS[@]}"; do
  case "$(tool_field "$entry" 3)" in
    marketplace) NEEDS_REPO=1; NEEDS_MARKETPLACE=1 ;;
    package)     [[ "$SKIP_PLUGINS" -eq 0 ]] && NEEDS_REPO=1 ;;
  esac
done
[[ "$NEEDS_REPO" -eq 1 ]] && require_repo
if [[ "$NEEDS_MARKETPLACE" -eq 1 && -z "$MARKETPLACE_NAME" ]]; then
  MARKETPLACE_NAME="${REPO##*/}"
  warn "Could not read \"name\" from marketplace.json — using the repo name: ${MARKETPLACE_NAME}"
fi

# --- Installers ---
FAILED=0

install_marketplace() {
  local cli="$1" label="$2" plugin
  info "[${label}] Registering marketplace: ${REPO} ..."
  if "$cli" plugin marketplace add "$REPO"; then
    ok "[${label}] Marketplace registered (name: ${MARKETPLACE_NAME})"
  elif "$cli" plugin marketplace list 2>/dev/null | grep -qE "(^|[^A-Za-z0-9_-])${MARKETPLACE_NAME}([^A-Za-z0-9_-]|\$)"; then
    warn "[${label}] Marketplace is already registered — continuing installation..."
  else
    err "[${label}] Could not register the marketplace (see the message above)"
    FAILED=1
    return
  fi

  for plugin in ${SELECTED_PLUGINS[@]+"${SELECTED_PLUGINS[@]}"}; do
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
  for plugin in ${SELECTED_PLUGINS[@]+"${SELECTED_PLUGINS[@]}"}; do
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
  [[ "$SKIP_PLUGINS" -eq 1 ]] && return
  label="Pi"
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
if [[ "$SKIP_PLUGINS" -eq 1 ]]; then
  if [[ "$FAILED" -eq 0 ]]; then
    echo "No plugins were installed. Marketplace name: ${MARKETPLACE_NAME}"
  fi
  exit "$FAILED"
fi

echo "Skills in the selected plugins:"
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
echo "Using another agent (Cursor, OpenCode, Amp, ...)? Run: npx skills add ${REPO:-<owner/repo>}"

exit "$FAILED"
