#!/usr/bin/env bats
# Tests for session fetching and tmux output parsing

setup() {
  load helpers/test_helper
  setup_test_env
}

teardown() {
  teardown_test_env
}

@test "parse tmux ls output with attached sessions" {
  local tmux_output='main: 1 windows (created Wed Mar 18 20:40:18 2026) (attached)'
  local result
  result=$(parse_tmux_sessions "$tmux_output")
  [[ "$result" == *"main  ● attached"* ]]
}

@test "parse tmux ls output with detached sessions" {
  local tmux_output='claude1: 1 windows (created Wed Mar 18 20:41:53 2026)'
  local result
  result=$(parse_tmux_sessions "$tmux_output")
  [[ "$result" == *"claude1  ○ detached"* ]]
}

@test "parse tmux ls output with mix of attached and detached" {
  local tmux_output
  tmux_output="main: 1 windows (created Wed Mar 18 20:40:18 2026) (attached)
claude1: 1 windows (created Wed Mar 18 20:41:53 2026)
dev: 3 windows (created Thu Mar 19 10:00:00 2026) (attached)"

  local result
  result=$(parse_tmux_sessions "$tmux_output")
  [[ "$result" == *"main  ● attached"* ]]
  [[ "$result" == *"claude1  ○ detached"* ]]
  [[ "$result" == *"dev  ● attached"* ]]
}

@test "handle no sessions (empty tmux ls)" {
  local result
  result=$(parse_tmux_sessions "")
  [[ -z "$result" ]]
}

@test "handle SSH connection failure gracefully via sshify script" {
  create_single_machine_config
  create_mock_ssh_fail

  # Create a testable sshify script
  SSHIFY_SCRIPT="${TEST_TMPDIR}/sshify_test"
  sed \
    -e "s|readonly CONFIG_DIR=.*|CONFIG_DIR=\"${MOCK_CONFIG_DIR}\"|" \
    -e "s|readonly CONFIG_FILE=.*|CONFIG_FILE=\"${MOCK_CONFIG_FILE}\"|" \
    -e 's/^readonly //' \
    -e 's|^set -euo pipefail|set -eo pipefail|' \
    "${PROJECT_ROOT}/bin/sshify" > "$SSHIFY_SCRIPT"
  chmod +x "$SSHIFY_SCRIPT"

  create_mock_fzf "+ New session"

  # Should not crash even when ssh fails — fetch_sessions tolerates ssh failure
  run zsh "$SSHIFY_SCRIPT" ls
  # It should complete (status 0) even if ssh fails, because fetch_sessions uses || true
  [[ "$status" -eq 0 ]]
}

@test "session name extraction from tmux line" {
  local tmux_output='my-session-name: 5 windows (created Mon Mar 20 14:00:00 2026) (attached)'
  local result
  result=$(parse_tmux_sessions "$tmux_output")
  [[ "$result" == "my-session-name  ● attached" ]]
}

@test "multiple sessions produce correct line count" {
  local tmux_output
  tmux_output="s1: 1 windows (created Wed Mar 18 20:40:18 2026) (attached)
s2: 1 windows (created Wed Mar 18 20:41:53 2026)
s3: 2 windows (created Wed Mar 18 20:42:00 2026)"

  local result
  result=$(parse_tmux_sessions "$tmux_output")
  local count
  count=$(echo "$result" | wc -l | tr -d ' ')
  [[ "$count" -eq 3 ]]
}
