#!/usr/bin/env zsh
# sshify installer — Interactive setup for Tailscale + SSH + tmux workflow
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

readonly SCRIPT_DIR="${0:A:h}"
readonly CONFIG_DIR="${HOME}/.config/sshify"
readonly CONFIG_FILE="${CONFIG_DIR}/config"
readonly SSH_CONFIG="${HOME}/.ssh/config"
readonly INSTALL_BIN="/usr/local/bin/sshify"

# Marker comments for blocks we add to files
readonly MARKER_BEGIN="# --- sshify BEGIN ---"
readonly MARKER_END="# --- sshify END ---"

# ─── Helpers ──────────────────────────────────────────────────────────────────

msg()     { printf "${CYAN}▸${RESET} %s\n" "$1" ; }
success() { printf "${GREEN}✓${RESET} %s\n" "$1" ; }
warn()    { printf "${YELLOW}!${RESET} %s\n" "$1" ; }
err()     { printf "${RED}✗${RESET} %s\n" "$1" >&2 ; }
die()     { err "$1" ; exit 1 ; }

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

step() {
  local num="$1" text="$2"
  printf "\n${CYAN}${BOLD}[%s]${RESET} ${BOLD}%s${RESET}\n" "$num" "$text"
}

divider() {
  printf "${DIM}────────────────────────────────────────────────────${RESET}\n"
}

# ─── Pre-flight checks ───────────────────────────────────────────────────────

preflight() {
  printf "\n${CYAN}${BOLD}sshify installer${RESET}\n"
  divider
  msg "This will set up your Tailscale + SSH + tmux workflow."
  echo

  # 1. macOS check
  step 1 "Checking macOS"
  if [[ "$(uname)" != "Darwin" ]]; then
    die "sshify currently supports macOS only. Linux support is planned."
  fi
  success "Running macOS $(sw_vers -productVersion)"

  # 2. Tailscale check
  step 2 "Checking Tailscale"
  if ! command -v tailscale >/dev/null 2>&1; then
    die "Tailscale is not installed. Get it at https://tailscale.com/download"
  fi
  if ! tailscale status >/dev/null 2>&1; then
    die "Tailscale is not running. Start it from the menu bar or run: sudo tailscale up"
  fi
  success "Tailscale is running"

  # 3. Homebrew check
  step 3 "Checking Homebrew"
  if ! command -v brew >/dev/null 2>&1; then
    die "Homebrew is not installed. Get it at https://brew.sh"
  fi
  success "Homebrew found"
}

# ─── Install fzf if missing ──────────────────────────────────────────────────

install_fzf() {
  step 4 "Checking fzf"
  if command -v fzf >/dev/null 2>&1; then
    success "fzf already installed"
    return
  fi

  if ask_yn "fzf is required for the session picker. Install via Homebrew?"; then
    msg "Installing fzf..."
    brew install fzf
    success "fzf installed"
  else
    die "fzf is required. Install it manually: brew install fzf"
  fi
}

# ─── Pick a Tailscale peer ───────────────────────────────────────────────────

pick_peer() {
  step 5 "Selecting remote machine"

  msg "Fetching Tailscale peers..."

  # Get peers (skip the header line and the local machine)
  local peers_raw
  peers_raw=$(tailscale status | tail -n +2 | grep -v ' - $' || true)

  if [[ -z "$peers_raw" ]]; then
    die "No Tailscale peers found. Make sure the remote machine is on your tailnet."
  fi

  # Build a picker-friendly list: "IP  hostname  OS"
  local peer_list=""
  while IFS= read -r line; do
    # tailscale status format: IP  hostname  user  OS  ...
    local ip=$(echo "$line" | awk '{print $1}')
    local hostname=$(echo "$line" | awk '{print $2}')
    local os=$(echo "$line" | awk '{print $5}')
    # Skip if it looks like the current machine (self entry has "-" as status)
    [[ -z "$ip" ]] && continue
    peer_list+="${ip}  ${hostname}  ${os}"$'\n'
  done <<< "$peers_raw"

  if [[ -z "$peer_list" ]]; then
    die "No Tailscale peers found."
  fi

  msg "Pick the machine you want to connect to:"
  local pick
  pick=$(echo "$peer_list" | fzf --height=~15 --reverse --no-info \
    --header="Tailscale peers" \
    --header-first \
    --prompt="› " \
    --pointer="▶" \
    --color="header:cyan,pointer:cyan,prompt:cyan,hl+:yellow") || true

  [[ -z "$pick" ]] && die "No machine selected."

  PEER_IP=$(echo "$pick" | awk '{print $1}')
  PEER_HOSTNAME=$(echo "$pick" | awk '{print $2}')

  if [[ ! "$PEER_IP" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    die "Invalid IP address: $PEER_IP"
  fi

  success "Selected: ${PEER_HOSTNAME} (${PEER_IP})"

  # Ask for SSH username
  local default_user
  default_user=$(whoami)
  printf "${CYAN}?${RESET} SSH username on the remote machine [${default_user}]: "
  local remote_user
  read remote_user
  REMOTE_USER="${remote_user:-$default_user}"

  if [[ ! "$REMOTE_USER" =~ ^[a-zA-Z0-9_.-]+$ ]]; then
    die "Invalid username: contains unsafe characters"
  fi

  # Ask for an alias
  printf "${CYAN}?${RESET} Short alias for this machine [${PEER_HOSTNAME}]: "
  local alias_name
  read alias_name
  MACHINE_ALIAS="${alias_name:-$PEER_HOSTNAME}"

  # Machine name for config (sanitized hostname)
  MACHINE_NAME="${PEER_HOSTNAME//[^a-zA-Z0-9_-]/_}"
}

# ─── Test SSH connectivity ───────────────────────────────────────────────────

test_ssh() {
  step 6 "Testing SSH connection"

  msg "Connecting to ${REMOTE_USER}@${PEER_IP}..."

  if ssh -o ConnectTimeout=5 -o BatchMode=yes "${REMOTE_USER}@${PEER_IP}" "true" 2>/dev/null; then
    success "SSH connection successful (key auth working)"
    SSH_KEY_NEEDED=false
  else
    warn "SSH key auth not set up yet — we'll fix that next."
    SSH_KEY_NEEDED=true
  fi
}

# ─── Set up SSH key auth ─────────────────────────────────────────────────────

setup_ssh_keys() {
  step 7 "Setting up SSH key auth"

  if [[ "$SSH_KEY_NEEDED" == "false" ]]; then
    success "SSH key auth already working, skipping"
    return
  fi

  # Generate key if none exists
  if [[ ! -f "${HOME}/.ssh/id_ed25519" ]] && [[ ! -f "${HOME}/.ssh/id_rsa" ]]; then
    msg "No SSH key found. Generating one..."
    ssh-keygen -t ed25519 -f "${HOME}/.ssh/id_ed25519" -N "" -C "sshify-$(hostname -s)"
    success "SSH key generated"
  fi

  msg "Copying SSH key to ${PEER_HOSTNAME}..."
  msg "You may be prompted for the remote password."
  ssh-copy-id "${REMOTE_USER}@${PEER_IP}"

  # Verify
  if ssh -o ConnectTimeout=5 -o BatchMode=yes "${REMOTE_USER}@${PEER_IP}" "true" 2>/dev/null; then
    success "SSH key auth configured successfully"
  else
    die "SSH key auth still failing. Check the remote machine's SSH settings."
  fi
}

# ─── Install tmux on remote ──────────────────────────────────────────────────

install_remote_tmux() {
  step 8 "Checking tmux on remote"

  local has_tmux
  has_tmux=$(ssh -o ConnectTimeout=5 "${REMOTE_USER}@${PEER_IP}" 'command -v /opt/homebrew/bin/tmux 2>/dev/null || echo "missing"')

  if [[ "$has_tmux" != "missing" ]]; then
    success "tmux already installed on remote"
    return
  fi

  if ask_yn "tmux is not installed on ${PEER_HOSTNAME}. Install via Homebrew?"; then
    msg "Installing tmux on remote (this may take a minute)..."
    ssh "${REMOTE_USER}@${PEER_IP}" '/opt/homebrew/bin/brew install tmux'
    success "tmux installed on remote"
  else
    die "tmux is required on the remote machine. Install it manually: brew install tmux"
  fi
}

# ─── Configure remote .zshrc ─────────────────────────────────────────────────

configure_remote_zshrc() {
  step 9 "Configuring remote shell"

  # Check if our block already exists
  local has_block
  has_block=$(ssh "${REMOTE_USER}@${PEER_IP}" "grep -c '${MARKER_BEGIN}' ~/.zshrc 2>/dev/null || echo 0")

  if [[ "$has_block" -gt 0 ]]; then
    warn "sshify block already exists in remote .zshrc, replacing..."
    # Remove existing block
    ssh "${REMOTE_USER}@${PEER_IP}" "
      sed -i '' '/${MARKER_BEGIN}/,/${MARKER_END}/d' ~/.zshrc
    "
  fi

  # Get remote hostname for prompt
  local remote_hostname
  remote_hostname=$(ssh "${REMOTE_USER}@${PEER_IP}" 'hostname -s')

  msg "Adding SSH prompt prefix and keychain unlock to remote .zshrc..."

  ssh "${REMOTE_USER}@${PEER_IP}" "cat >> ~/.zshrc << 'SSHIFY_BLOCK'

${MARKER_BEGIN}
# Prompt prefix for SSH sessions
if [[ -n \"\$SSH_CONNECTION\" ]]; then
  PROMPT='%F{red}[${remote_hostname}]%f '\$PROMPT
fi
# Keychain auto-unlock for SSH sessions
if [[ -n \"\$SSH_CONNECTION\" ]]; then
  security unlock-keychain 2>/dev/null
fi
${MARKER_END}
SSHIFY_BLOCK"

  success "Remote shell configured"
}

# ─── Add SSH config entry ────────────────────────────────────────────────────

configure_ssh_config() {
  step 10 "Configuring SSH"

  # Ensure .ssh dir exists
  mkdir -p "${HOME}/.ssh"
  chmod 700 "${HOME}/.ssh"

  # Create SSH config if it doesn't exist
  if [[ ! -f "$SSH_CONFIG" ]]; then
    touch "$SSH_CONFIG"
    chmod 600 "$SSH_CONFIG"
  fi

  # Check if our block already exists for this machine
  if grep -q "${MARKER_BEGIN} ${MACHINE_NAME}" "$SSH_CONFIG" 2>/dev/null; then
    warn "SSH config entry for ${MACHINE_NAME} already exists, replacing..."
    # Remove existing block for this machine
    sed -i '' "/${MARKER_BEGIN} ${MACHINE_NAME}/,/${MARKER_END} ${MACHINE_NAME}/d" "$SSH_CONFIG"
  fi

  cat >> "$SSH_CONFIG" << EOF

${MARKER_BEGIN} ${MACHINE_NAME}
Host ${MACHINE_NAME}
  HostName ${PEER_IP}
  User ${REMOTE_USER}
  AddKeysToAgent yes
  StrictHostKeyChecking accept-new
  ServerAliveInterval 60
  ServerAliveCountMax 3
${MARKER_END} ${MACHINE_NAME}
EOF

  success "SSH config updated"
}

# ─── Write sshify config ─────────────────────────────────────────────────────

write_config() {
  step 11 "Writing sshify config"

  mkdir -p "$CONFIG_DIR"

  # If config already exists and has this machine, update it
  if [[ -f "$CONFIG_FILE" ]] && grep -q "\\[${MACHINE_NAME}\\]" "$CONFIG_FILE" 2>/dev/null; then
    warn "Machine ${MACHINE_NAME} already in config, replacing..."
    # Remove existing section — read until next section or EOF
    local temp_file
    temp_file=$(mktemp)
    local skip=false
    while IFS= read -r line || [[ -n "$line" ]]; do
      if [[ "$line" == "[${MACHINE_NAME}]" ]]; then
        skip=true
        continue
      fi
      if [[ "$line" == \[*\] ]] && $skip; then
        skip=false
      fi
      $skip || echo "$line"
    done < "$CONFIG_FILE" > "$temp_file"
    mv "$temp_file" "$CONFIG_FILE"
  fi

  # Determine if this should be default
  local set_default="false"
  if [[ ! -f "$CONFIG_FILE" ]] || [[ ! -s "$CONFIG_FILE" ]]; then
    set_default="true"
  elif ! grep -q "default=true" "$CONFIG_FILE" 2>/dev/null; then
    set_default="true"
  fi

  # Append machine config
  cat >> "$CONFIG_FILE" << EOF
[${MACHINE_NAME}]
host=${PEER_IP}
user=${REMOTE_USER}
alias=${MACHINE_ALIAS}
default=${set_default}
EOF

  chmod 600 "$CONFIG_FILE"
  success "Config written to ${CONFIG_FILE}"
}

# ─── Install CLI ─────────────────────────────────────────────────────────────

install_cli() {
  step 12 "Installing sshify CLI"

  local bin_source="${SCRIPT_DIR}/bin/sshify"

  if [[ ! -f "$bin_source" ]]; then
    die "bin/sshify not found. Are you running install.sh from the repo directory?"
  fi

  chmod +x "$bin_source"

  if [[ -L "$INSTALL_BIN" ]] || [[ -f "$INSTALL_BIN" ]]; then
    warn "Existing sshify at ${INSTALL_BIN}, replacing..."
    sudo rm -f "$INSTALL_BIN"
  fi

  msg "Symlinking to ${INSTALL_BIN} (may need sudo)..."
  if [[ -w "$(dirname "$INSTALL_BIN")" ]]; then
    ln -sf "$bin_source" "$INSTALL_BIN"
  else
    sudo ln -sf "$bin_source" "$INSTALL_BIN"
  fi

  success "sshify installed to ${INSTALL_BIN}"
}

# ─── VS Code launcher (optional) ─────────────────────────────────────────────

create_vscode_launcher() {
  step 13 "VS Code Remote (optional)"

  if ! command -v code >/dev/null 2>&1; then
    msg "VS Code CLI not found, skipping launcher."
    return
  fi

  if ! ask_yn "Create a VS Code launcher app for ${MACHINE_ALIAS}?" "n"; then
    msg "Skipping VS Code launcher."
    return
  fi

  local app_dir="/Applications/VS Code Remote (${MACHINE_ALIAS}).app"
  local contents_dir="${app_dir}/Contents/MacOS"

  mkdir -p "$contents_dir"

  # Create the launcher script
  cat > "${contents_dir}/launch" << LAUNCHER
#!/bin/bash
open -a "Visual Studio Code"
sleep 1
/usr/local/bin/code --remote ssh-remote+${MACHINE_NAME} /Users/${REMOTE_USER}
LAUNCHER
  chmod +x "${contents_dir}/launch"

  # Create Info.plist
  cat > "${app_dir}/Contents/Info.plist" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>launch</string>
  <key>CFBundleIdentifier</key>
  <string>com.sshify.vscode.${MACHINE_NAME}</string>
  <key>CFBundleName</key>
  <string>VS Code Remote (${MACHINE_ALIAS})</string>
  <key>CFBundleVersion</key>
  <string>1.0</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
</dict>
</plist>
PLIST

  success "VS Code launcher created: ${app_dir}"
}

# ─── Test end-to-end ─────────────────────────────────────────────────────────

test_connection() {
  step 14 "Testing connection"

  msg "Verifying sshify can reach ${MACHINE_ALIAS}..."

  if ssh -o ConnectTimeout=5 -o BatchMode=yes "${REMOTE_USER}@${PEER_IP}" '/opt/homebrew/bin/tmux ls 2>/dev/null; true' >/dev/null 2>&1; then
    success "Connection working perfectly"
  else
    warn "Connection test had issues, but setup is complete. Try running: sshify"
  fi
}

# ─── Success message ─────────────────────────────────────────────────────────

show_success() {
  printf "\n"
  divider
  printf "${GREEN}${BOLD}Setup complete!${RESET}\n"
  divider
  printf "\n"
  printf "${BOLD}Quick start:${RESET}\n"
  printf "  ${CYAN}sshify${RESET}                          Interactive session picker\n"
  printf "  ${CYAN}sshify %s:main${RESET}       Connect to 'main' session\n" "$MACHINE_NAME"
  printf "  ${CYAN}sshify ls${RESET}                       List all sessions\n"
  printf "  ${CYAN}sshify status${RESET}                   Check machine status\n"
  printf "\n"
  printf "${BOLD}tmux cheat sheet:${RESET}\n"
  printf "  ${DIM}Ctrl-b d${RESET}    Detach (session keeps running)\n"
  printf "  ${DIM}Ctrl-b c${RESET}    New window\n"
  printf "  ${DIM}Ctrl-b n/p${RESET}  Next/previous window\n"
  printf "  ${DIM}Ctrl-b [${RESET}    Scroll mode (q to exit)\n"
  printf "  ${DIM}Ctrl-b %%${RESET}    Split vertical\n"
  printf "  ${DIM}Ctrl-b \"${RESET}    Split horizontal\n"
  printf "\n"
  printf "${DIM}Config: %s${RESET}\n" "$CONFIG_FILE"
  printf "${DIM}Uninstall: %s/uninstall.sh${RESET}\n" "$SCRIPT_DIR"
  printf "\n"
}

# ─── Main ─────────────────────────────────────────────────────────────────────

main() {
  preflight
  install_fzf
  pick_peer
  test_ssh
  setup_ssh_keys
  install_remote_tmux
  configure_remote_zshrc
  configure_ssh_config
  write_config
  install_cli
  create_vscode_launcher
  test_connection
  show_success
}

# Only run main if executed directly (not sourced)
if [[ "${ZSH_EVAL_CONTEXT:-}" != *:file:* ]] && [[ "${BASH_SOURCE[0]:-$0}" == "$0" ]]; then
  main "$@"
fi
