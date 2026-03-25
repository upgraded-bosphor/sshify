#!/usr/bin/env bats
# Tests for sshify config parser functions

setup() {
  load helpers/test_helper
  setup_test_env
}

teardown() {
  teardown_test_env
}

@test "parse valid config with one machine" {
  create_single_machine_config
  local result
  result=$(bash_config_get "$MOCK_CONFIG_FILE" "test-macstudio" "host")
  [[ "$result" == "100.100.100.1" ]]
}

@test "parse config with multiple machines" {
  create_multi_machine_config
  local machines
  machines=$(bash_config_machines "$MOCK_CONFIG_FILE")
  local count
  count=$(echo "$machines" | wc -l | tr -d ' ')
  [[ "$count" -eq 2 ]]
}

@test "get specific key from specific section" {
  create_multi_machine_config
  local user
  user=$(bash_config_get "$MOCK_CONFIG_FILE" "dev-server" "user")
  [[ "$user" == "devuser" ]]
}

@test "return error for missing key" {
  create_single_machine_config
  run bash_config_get "$MOCK_CONFIG_FILE" "test-macstudio" "nonexistent"
  [[ "$status" -eq 1 ]]
}

@test "return error for missing section" {
  create_single_machine_config
  run bash_config_get "$MOCK_CONFIG_FILE" "no-such-machine" "host"
  [[ "$status" -eq 1 ]]
}

@test "handle empty config" {
  touch "$MOCK_CONFIG_FILE"
  run bash_config_machines "$MOCK_CONFIG_FILE"
  [[ "$status" -eq 0 ]]
  [[ -z "$output" ]]
}

@test "handle missing config file" {
  run bash_config_get "/nonexistent/path/config" "machine" "key"
  [[ "$status" -eq 1 ]]
}

@test "list all machine names" {
  create_multi_machine_config
  local machines
  machines=$(bash_config_machines "$MOCK_CONFIG_FILE")
  echo "$machines" | grep -q "test-macstudio"
  echo "$machines" | grep -q "dev-server"
}

@test "find default machine" {
  create_multi_machine_config
  local default
  default=$(bash_config_default_machine "$MOCK_CONFIG_FILE")
  [[ "$default" == "test-macstudio" ]]
}

@test "fall back to first machine if no default set" {
  create_no_default_config
  local default
  default=$(bash_config_default_machine "$MOCK_CONFIG_FILE")
  [[ "$default" == "test-macstudio" ]]
}

@test "get alias from config" {
  create_single_machine_config
  local alias_name
  alias_name=$(bash_config_get "$MOCK_CONFIG_FILE" "test-macstudio" "alias")
  [[ "$alias_name" == "studio" ]]
}

@test "second machine keys don't leak into first" {
  create_multi_machine_config
  local user
  user=$(bash_config_get "$MOCK_CONFIG_FILE" "test-macstudio" "user")
  [[ "$user" == "testuser" ]]
  # Make sure we don't accidentally get the second machine's user
  [[ "$user" != "devuser" ]]
}
