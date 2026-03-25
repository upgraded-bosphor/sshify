#!/usr/bin/env bats
# Tests for uninstall.sh logic

setup() {
  load helpers/test_helper
  setup_test_env
}

teardown() {
  teardown_test_env
}

@test "remove sshify blocks from SSH config keeping other entries" {
  local ssh_config_file="${MOCK_SSH_CONFIG}"
  local MARKER_BEGIN="# --- sshify BEGIN ---"
  local MARKER_END="# --- sshify END ---"

  cat > "$ssh_config_file" << EOF
Host github.com
  HostName github.com
  User git
  IdentityFile ~/.ssh/id_ed25519

${MARKER_BEGIN} test-macstudio
Host test-macstudio
  HostName 100.100.100.1
  User testuser
  ServerAliveInterval 60
${MARKER_END} test-macstudio

Host gitlab.com
  HostName gitlab.com
  User git
EOF

  # Remove sshify blocks (replicate uninstaller logic)
  sed -i '' "/${MARKER_BEGIN}/,/${MARKER_END}/d" "$ssh_config_file"

  # sshify block should be gone
  ! grep -q "sshify BEGIN" "$ssh_config_file"
  ! grep -q "test-macstudio" "$ssh_config_file"

  # Other entries should remain
  grep -q "Host github.com" "$ssh_config_file"
  grep -q "Host gitlab.com" "$ssh_config_file"
}

@test "remove sshify blocks from zshrc keeping other content" {
  local zshrc_file="${MOCK_ZSHRC}"
  local MARKER_BEGIN="# --- sshify BEGIN ---"
  local MARKER_END="# --- sshify END ---"

  cat > "$zshrc_file" << EOF
# My custom zshrc
export PATH="/opt/homebrew/bin:\$PATH"
alias ll='ls -la'

${MARKER_BEGIN}
# Prompt prefix for SSH sessions
if [[ -n "\$SSH_CONNECTION" ]]; then
  PROMPT='%F{red}[macstudio]%f '\$PROMPT
fi
${MARKER_END}

# More custom stuff
export EDITOR=vim
EOF

  # Remove sshify block
  sed -i '' "/${MARKER_BEGIN}/,/${MARKER_END}/d" "$zshrc_file"

  # sshify block should be gone
  ! grep -q "sshify BEGIN" "$zshrc_file"
  ! grep -q "SSH_CONNECTION" "$zshrc_file"

  # Other content should remain
  grep -q "alias ll" "$zshrc_file"
  grep -q "export EDITOR=vim" "$zshrc_file"
  grep -q "export PATH" "$zshrc_file"
}

@test "handle missing config file gracefully" {
  local config_file="${MOCK_CONFIG_DIR}/nonexistent"
  # Replicate uninstaller check
  if [[ -f "$config_file" ]]; then
    # Would process machines
    false  # Should not reach here
  else
    # Gracefully skips
    true
  fi
}

@test "handle already-clean SSH config" {
  local ssh_config_file="${MOCK_SSH_CONFIG}"
  local MARKER_BEGIN="# --- sshify BEGIN"

  # SSH config with no sshify blocks
  cat > "$ssh_config_file" << 'EOF'
Host github.com
  HostName github.com
  User git
  IdentityFile ~/.ssh/id_ed25519

Host gitlab.com
  HostName gitlab.com
  User git
EOF

  local original_content
  original_content=$(cat "$ssh_config_file")

  # Replicate uninstaller check
  if grep -q "$MARKER_BEGIN" "$ssh_config_file" 2>/dev/null; then
    sed -i '' "/${MARKER_BEGIN}/,/${MARKER_END}/d" "$ssh_config_file"
  fi

  # File should be unchanged
  local new_content
  new_content=$(cat "$ssh_config_file")
  [[ "$original_content" == "$new_content" ]]
}

@test "remove multiple sshify blocks from SSH config" {
  local ssh_config_file="${MOCK_SSH_CONFIG}"
  local MARKER_BEGIN="# --- sshify BEGIN ---"
  local MARKER_END="# --- sshify END ---"

  cat > "$ssh_config_file" << EOF
Host github.com
  User git

${MARKER_BEGIN} machine1
Host machine1
  HostName 100.100.100.1
  User user1
${MARKER_END} machine1

${MARKER_BEGIN} machine2
Host machine2
  HostName 100.100.100.2
  User user2
${MARKER_END} machine2

Host other.example.com
  User admin
EOF

  sed -i '' "/${MARKER_BEGIN}/,/${MARKER_END}/d" "$ssh_config_file"

  ! grep -q "sshify BEGIN" "$ssh_config_file"
  ! grep -q "machine1" "$ssh_config_file"
  ! grep -q "machine2" "$ssh_config_file"
  grep -q "Host github.com" "$ssh_config_file"
  grep -q "Host other.example.com" "$ssh_config_file"
}

@test "handle empty SSH config file" {
  local ssh_config_file="${MOCK_SSH_CONFIG}"
  touch "$ssh_config_file"

  local MARKER_BEGIN="# --- sshify BEGIN"

  # Should not error on empty file
  if grep -q "$MARKER_BEGIN" "$ssh_config_file" 2>/dev/null; then
    false  # Should not match
  else
    true  # Expected: nothing to do
  fi
}

@test "config directory removal" {
  local config_dir="${TEST_TMPDIR}/config_to_remove"
  mkdir -p "$config_dir"
  echo "test" > "${config_dir}/config"

  [[ -d "$config_dir" ]]
  rm -rf "$config_dir"
  [[ ! -d "$config_dir" ]]
}
