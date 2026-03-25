#!/usr/bin/env bash
# Common test helper — sets up temp dirs, mock PATH, and utility functions

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

# Create isolated temp environment
setup_test_env() {
  TEST_TMPDIR="$(mktemp -d)"
  MOCK_BIN_DIR="${TEST_TMPDIR}/mock_bin"
  MOCK_HOME="${TEST_TMPDIR}/home"
  MOCK_CONFIG_DIR="${MOCK_HOME}/.config/sshify"
  MOCK_CONFIG_FILE="${MOCK_CONFIG_DIR}/config"
  MOCK_SSH_DIR="${MOCK_HOME}/.ssh"
  MOCK_SSH_CONFIG="${MOCK_SSH_DIR}/config"
  MOCK_ZSHRC="${MOCK_HOME}/.zshrc"

  mkdir -p "$MOCK_BIN_DIR" "$MOCK_CONFIG_DIR" "$MOCK_SSH_DIR"
  touch "$MOCK_ZSHRC"

  # Prepend mock bin to PATH so mock commands take precedence
  export PATH="${MOCK_BIN_DIR}:${PATH}"
}

teardown_test_env() {
  if [[ -n "${TEST_TMPDIR:-}" && -d "${TEST_TMPDIR:-}" ]]; then
    rm -rf "$TEST_TMPDIR"
  fi
}

# Create a sample config with one machine
create_single_machine_config() {
  cat > "$MOCK_CONFIG_FILE" << 'EOF'
[test-macstudio]
host=100.100.100.1
user=testuser
alias=studio
default=true
EOF
}

# Create a sample config with multiple machines
create_multi_machine_config() {
  cat > "$MOCK_CONFIG_FILE" << 'EOF'
[test-macstudio]
host=100.100.100.1
user=testuser
alias=studio
default=true

[dev-server]
host=100.100.100.2
user=devuser
alias=dev
default=false
EOF
}

# Create a config with no default set
create_no_default_config() {
  cat > "$MOCK_CONFIG_FILE" << 'EOF'
[test-macstudio]
host=100.100.100.1
user=testuser
alias=studio
default=false

[dev-server]
host=100.100.100.2
user=devuser
alias=dev
default=false
EOF
}

# Create mock ssh command
create_mock_ssh() {
  cat > "${MOCK_BIN_DIR}/ssh" << 'MOCK'
#!/usr/bin/env bash
# Mock ssh — returns canned responses based on args
for arg in "$@"; do
  if [[ "$arg" == *"tmux ls"* ]]; then
    echo "main: 1 windows (created Wed Mar 18 20:40:18 2026) (attached)"
    echo "claude1: 1 windows (created Wed Mar 18 20:41:53 2026)"
    echo "dev: 3 windows (created Thu Mar 19 10:00:00 2026) (attached)"
    exit 0
  fi
  if [[ "$arg" == "true" ]]; then
    exit 0
  fi
done
# Default: succeed silently
exit 0
MOCK
  chmod +x "${MOCK_BIN_DIR}/ssh"
}

# Create mock ssh that fails
create_mock_ssh_fail() {
  cat > "${MOCK_BIN_DIR}/ssh" << 'MOCK'
#!/usr/bin/env bash
exit 255
MOCK
  chmod +x "${MOCK_BIN_DIR}/ssh"
}

# Create mock ssh that returns empty tmux output
create_mock_ssh_empty_tmux() {
  cat > "${MOCK_BIN_DIR}/ssh" << 'MOCK'
#!/usr/bin/env bash
for arg in "$@"; do
  if [[ "$arg" == *"tmux ls"* ]]; then
    exit 1  # no sessions
  fi
  if [[ "$arg" == "true" ]]; then
    exit 0
  fi
done
exit 0
MOCK
  chmod +x "${MOCK_BIN_DIR}/ssh"
}

# Create mock tailscale command
create_mock_tailscale() {
  cat > "${MOCK_BIN_DIR}/tailscale" << 'MOCK'
#!/usr/bin/env bash
if [[ "$1" == "status" ]]; then
  echo "100.100.100.3   test-macbook     user@gmail.com  macOS   -"
  echo "100.100.100.1  test-macstudio  user@gmail.com  macOS   active; relay \"sfo\", tx 1234 rx 5678"
  echo "100.100.100.2  dev-server     user@gmail.com  linux   active; direct 1.2.3.4:41641, tx 9999 rx 8888"
  exit 0
fi
exit 0
MOCK
  chmod +x "${MOCK_BIN_DIR}/tailscale"
}

# Create mock fzf command
create_mock_fzf() {
  local selection="${1:-main  ● attached}"
  cat > "${MOCK_BIN_DIR}/fzf" << MOCK
#!/usr/bin/env bash
# Return canned selection
echo "${selection}"
MOCK
  chmod +x "${MOCK_BIN_DIR}/fzf"
}

# Create mock brew command
create_mock_brew() {
  cat > "${MOCK_BIN_DIR}/brew" << 'MOCK'
#!/usr/bin/env bash
exit 0
MOCK
  chmod +x "${MOCK_BIN_DIR}/brew"
}

# Create mock security command
create_mock_security() {
  cat > "${MOCK_BIN_DIR}/security" << 'MOCK'
#!/usr/bin/env bash
exit 0
MOCK
  chmod +x "${MOCK_BIN_DIR}/security"
}

# Create mock sw_vers command
create_mock_sw_vers() {
  cat > "${MOCK_BIN_DIR}/sw_vers" << 'MOCK'
#!/usr/bin/env bash
if [[ "$1" == "-productVersion" ]]; then
  echo "15.3"
fi
exit 0
MOCK
  chmod +x "${MOCK_BIN_DIR}/sw_vers"
}

# Create mock uname command
create_mock_uname() {
  local os="${1:-Darwin}"
  cat > "${MOCK_BIN_DIR}/uname" << MOCK
#!/usr/bin/env bash
echo "${os}"
MOCK
  chmod +x "${MOCK_BIN_DIR}/uname"
}

# ── Bash-compatible config parser functions ──────────────────────────────────
# These replicate the zsh config parser in bash for testing purposes.

# Reads a key for a given machine section from an INI-style config file.
# Usage: bash_config_get <config_file> <machine> <key>
bash_config_get() {
  local config_file="$1" machine="$2" key="$3"
  [[ -f "$config_file" ]] || return 1
  local in_section=false
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line#"${line%%[![:space:]]*}"}"  # trim leading
    line="${line%"${line##*[![:space:]]}"}"  # trim trailing
    [[ -z "$line" || "$line" == \#* ]] && continue
    if [[ "$line" == \[*\] ]]; then
      local section="${line#\[}"
      section="${section%\]}"
      if [[ "$section" == "$machine" ]]; then
        in_section=true
      else
        $in_section && break
        in_section=false
      fi
      continue
    fi
    if $in_section && [[ "$line" == ${key}=* ]]; then
      echo "${line#*=}"
      return 0
    fi
  done < "$config_file"
  return 1
}

# Lists all machine names from config file.
bash_config_machines() {
  local config_file="$1"
  [[ -f "$config_file" ]] || return 1
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line#"${line%%[![:space:]]*}"}"
    line="${line%"${line##*[![:space:]]}"}"
    if [[ "$line" == \[*\] ]]; then
      local section="${line#\[}"
      section="${section%\]}"
      echo "$section"
    fi
  done < "$config_file"
}

# Returns the default machine name.
bash_config_default_machine() {
  local config_file="$1"
  local machines
  machines=$(bash_config_machines "$config_file") || return 1
  local first_machine=""
  while IFS= read -r m; do
    [[ -z "$m" ]] && continue
    [[ -z "$first_machine" ]] && first_machine="$m"
    local is_default
    is_default=$(bash_config_get "$config_file" "$m" "default" 2>/dev/null) || true
    if [[ "$is_default" == "true" ]]; then
      echo "$m"
      return 0
    fi
  done <<< "$machines"
  # No default set, use first machine
  if [[ -n "$first_machine" ]]; then
    echo "$first_machine"
    return 0
  fi
  return 1
}

# Parse tmux ls output into sshify's session format
parse_tmux_sessions() {
  local tmux_output="$1"
  [[ -z "$tmux_output" ]] && return 0
  while IFS= read -r line; do
    [[ -z "$line" ]] && continue
    local sname="${line%%:*}"
    if echo "$line" | grep -q "(attached)"; then
      echo "$sname  ● attached"
    else
      echo "$sname  ○ detached"
    fi
  done <<< "$tmux_output"
}
