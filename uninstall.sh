#!/usr/bin/env zsh
# sshify uninstaller — Clean removal of all sshify components
# https://github.com/upgraded-bosphor/sshify

set -euo pipefail

# ─── Colors ───────────────────────────────────────────────────────────────────

readonly RED='\033[0;31m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[0;33m'
readonly CYAN='\033[0;36m'
readonly BOLD='\033[1m'
readonly DIM='\033[2m'
readonly RESET='\033[0m'

# ─── Paths ────────────────────────────────────────────────────────────────────

readonly CONFIG_DIR="${HOME}/.config/sshify"
readonly CONFIG_FILE="${CONFIG_DIR}/config"
readonly SSH_CONFIG="${HOME}/.ssh/config"
readonly INSTALL_BIN="/usr/local/bin/sshify"

readonly MARKER_BEGIN="# --- sshify BEGIN"
readonly MARKER_END="# --- sshify END"

# ─── Helpers ──────────────────────────────────────────────────────────────────

msg()     { printf "${CYAN}▸${RESET} %s\n" "$1" ; }
success() { printf "${GREEN}✓${RESET} %s\n" "$1" ; }
warn()    { printf "${YELLOW}!${RESET} %s\n" "$1" ; }
err()     { printf "${RED}✗${RESET} %s\n" "$1" >&2 ; }

ask_yn() {
  local prompt="$1" default="${2:-y}"
  local yn_hint="[Y/n]"
  [[ "$default" == "n" ]] && yn_hint="[y/N]"
  printf "${CYAN}?${RESET} %s %s " "$prompt" "$yn_hint"
  local answer
  read answer
  answer="${answer:-$default}"
  [[ "$answer" == [yY]* ]]
}

divider() {
  printf "${DIM}────────────────────────────────────────────────────${RESET}\n"
}

# ─── Config parser (minimal, for reading machine info during uninstall) ──────

config_get() {
  local machine="$1" key="$2"
  [[ -f "$CONFIG_FILE" ]] || return 1
  local in_section=false
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line## }" ; line="${line%% }"
    [[ -z "$line" || "$line" == \#* ]] && continue
    if [[ "$line" == \[*\] ]]; then
      local section="${line#\[}" ; section="${section%\]}"
      [[ "$section" == "$machine" ]] && in_section=true || { $in_section && break ; in_section=false ; }
      continue
    fi
    if $in_section && [[ "$line" == ${key}=* ]]; then
      echo "${line#*=}"
      return 0
    fi
  done < "$CONFIG_FILE"
  return 1
}

config_machines() {
  [[ -f "$CONFIG_FILE" ]] || return 0
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line## }" ; line="${line%% }"
    if [[ "$line" == \[*\] ]]; then
      local section="${line#\[}" ; section="${section%\]}"
      echo "$section"
    fi
  done < "$CONFIG_FILE"
}

# ─── Main ─────────────────────────────────────────────────────────────────────

main() {
  printf "\n${CYAN}${BOLD}sshify uninstaller${RESET}\n"
  divider
  echo

  if ! ask_yn "This will remove sshify and its configuration. Continue?"; then
    msg "Cancelled."
    exit 0
  fi

  echo

  # 1. Clean remote .zshrc blocks
  msg "Cleaning remote machine configs..."
  if [[ -f "$CONFIG_FILE" ]]; then
    local machines=("${(@f)$(config_machines)}")
    for m in "${machines[@]}"; do
      [[ -z "$m" ]] && continue
      local host user alias_name
      host=$(config_get "$m" "host" 2>/dev/null) || continue
      user=$(config_get "$m" "user" 2>/dev/null) || continue
      alias_name=$(config_get "$m" "alias" 2>/dev/null) || alias_name="$m"

      if ask_yn "Clean sshify block from remote .zshrc on ${alias_name} (${host})?" "y"; then
        if ssh -o ConnectTimeout=5 -o BatchMode=yes "${user}@${host}" "
          if grep -q '# --- sshify BEGIN ---' ~/.zshrc 2>/dev/null; then
            sed -i '' '/# --- sshify BEGIN ---/,/# --- sshify END ---/d' ~/.zshrc
            echo 'cleaned'
          else
            echo 'not_found'
          fi
        " 2>/dev/null; then
          success "Cleaned remote .zshrc on ${alias_name}"
        else
          warn "Could not reach ${alias_name} — you may need to clean ~/.zshrc manually"
        fi
      fi
    done
  else
    msg "No config file found, skipping remote cleanup"
  fi

  # 2. Remove sshify blocks from ~/.ssh/config
  msg "Cleaning SSH config..."
  if [[ -f "$SSH_CONFIG" ]] && grep -q "$MARKER_BEGIN" "$SSH_CONFIG" 2>/dev/null; then
    sed -i '' "/${MARKER_BEGIN}/,/${MARKER_END}/d" "$SSH_CONFIG"
    # Clean up any resulting double blank lines
    sed -i '' '/^$/N;/^\n$/d' "$SSH_CONFIG"
    success "SSH config cleaned"
  else
    msg "No sshify entries found in SSH config"
  fi

  # 3. Remove sshify config directory
  msg "Removing sshify config..."
  if [[ -d "$CONFIG_DIR" ]]; then
    rm -rf "$CONFIG_DIR"
    success "Removed ${CONFIG_DIR}"
  else
    msg "Config directory not found, skipping"
  fi

  # 4. Remove CLI symlink
  msg "Removing sshify CLI..."
  if [[ -L "$INSTALL_BIN" ]] || [[ -f "$INSTALL_BIN" ]]; then
    if [[ -w "$(dirname "$INSTALL_BIN")" ]]; then
      rm -f "$INSTALL_BIN"
    else
      sudo rm -f "$INSTALL_BIN"
    fi
    success "Removed ${INSTALL_BIN}"
  else
    msg "CLI symlink not found, skipping"
  fi

  # 5. Remove VS Code launcher apps
  msg "Checking for VS Code launcher apps..."
  local found_apps=false
  for app in /Applications/VS\ Code\ Remote\ \(*\).app(N); do
    # Check if it's one of ours by looking at the bundle identifier
    if grep -q "com.sshify" "${app}/Contents/Info.plist" 2>/dev/null; then
      if ask_yn "Remove ${app:t}?"; then
        rm -rf "$app"
        success "Removed ${app:t}"
        found_apps=true
      fi
    fi
  done
  if ! $found_apps; then
    msg "No VS Code launcher apps found"
  fi

  # Done
  printf "\n"
  divider
  success "sshify has been uninstalled."
  printf "\n"
  msg "The following were ${BOLD}not${RESET} removed (they may be used by other tools):"
  printf "  ${DIM}• fzf${RESET}\n"
  printf "  ${DIM}• tmux (on remote machines)${RESET}\n"
  printf "  ${DIM}• SSH keys${RESET}\n"
  printf "\n"
}

# Only run main if executed directly (not sourced)
if [[ "${ZSH_EVAL_CONTEXT:-}" != *:file:* ]] && [[ "${BASH_SOURCE[0]:-$0}" == "$0" ]]; then
  main "$@"
fi
