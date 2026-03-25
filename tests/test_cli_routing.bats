#!/usr/bin/env bats
# Tests for sshify CLI command routing
# We test the main() routing logic by running the actual sshify script with mocks.

setup() {
  load helpers/test_helper
  setup_test_env

  # Create config for the sshify script to use
  create_single_machine_config

  # Create a testable copy of sshify that uses our mock config paths
  SSHIFY_SCRIPT="${TEST_TMPDIR}/sshify_test"
  sed \
    -e "s|readonly CONFIG_DIR=.*|CONFIG_DIR=\"${MOCK_CONFIG_DIR}\"|" \
    -e "s|readonly CONFIG_FILE=.*|CONFIG_FILE=\"${MOCK_CONFIG_FILE}\"|" \
    -e 's/^readonly //' \
    -e 's|^set -euo pipefail|set -eo pipefail|' \
    "${PROJECT_ROOT}/bin/sshify" > "$SSHIFY_SCRIPT"
  chmod +x "$SSHIFY_SCRIPT"

  # Set up basic mocks
  create_mock_ssh
  create_mock_fzf
}

teardown() {
  teardown_test_env
}

@test "no args calls picker on default machine (invokes fzf)" {
  # fzf mock returns a selection, ssh mock handles the rest
  # We just verify it doesn't error out
  run zsh "$SSHIFY_SCRIPT"
  [[ "$status" -eq 0 ]]
}

@test "sshify ls calls cmd_ls" {
  run zsh "$SSHIFY_SCRIPT" ls
  [[ "$status" -eq 0 ]]
  # cmd_ls outputs machine info including alias
  [[ "$output" == *"studio"* ]]
}

@test "sshify status calls cmd_status" {
  run zsh "$SSHIFY_SCRIPT" status
  [[ "$status" -eq 0 ]]
  [[ "$output" == *"sshify status"* ]]
}

@test "sshify help shows help text" {
  run zsh "$SSHIFY_SCRIPT" help
  [[ "$status" -eq 0 ]]
  [[ "$output" == *"USAGE"* ]]
  [[ "$output" == *"COMMANDS"* ]]
}

@test "sshify version shows version" {
  run zsh "$SSHIFY_SCRIPT" version
  [[ "$status" -eq 0 ]]
  [[ "$output" == *"sshify v"* ]]
}

@test "sshify <machine> calls picker for that machine" {
  run zsh "$SSHIFY_SCRIPT" test-macstudio
  [[ "$status" -eq 0 ]]
}

@test "sshify machine:session calls direct_connect" {
  run zsh "$SSHIFY_SCRIPT" test-macstudio:session1
  [[ "$status" -eq 0 ]]
  # The mock ssh just exits 0, so no error means it connected
}

@test "sshify add shows add instructions" {
  run zsh "$SSHIFY_SCRIPT" add
  [[ "$status" -eq 0 ]]
  [[ "$output" == *"edit the config file"* ]] || [[ "$output" == *"config"* ]]
}

@test "sshify --help shows help text" {
  run zsh "$SSHIFY_SCRIPT" --help
  [[ "$status" -eq 0 ]]
  [[ "$output" == *"USAGE"* ]]
}

@test "sshify --version shows version" {
  run zsh "$SSHIFY_SCRIPT" --version
  [[ "$status" -eq 0 ]]
  [[ "$output" == *"sshify v"* ]]
}

@test "sshify -h shows help text" {
  run zsh "$SSHIFY_SCRIPT" -h
  [[ "$status" -eq 0 ]]
  [[ "$output" == *"USAGE"* ]]
}

@test "sshify -v shows version" {
  run zsh "$SSHIFY_SCRIPT" -v
  [[ "$status" -eq 0 ]]
  [[ "$output" == *"sshify v"* ]]
}
