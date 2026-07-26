#!/bin/bash
# Container names are single path components; separators and traversal names are rejected.
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir invalid-names)

enter_out=$(cd "$box" && ovws enter '../escape' 2>&1 <<< 'exit' || true)
assert_contains "enter rejects path traversal names" "Invalid container name" "$enter_out"

escape_dir="$(dirname "$(ns_dir "$box")")/escape"
mkdir -p "$escape_dir/upper" "$escape_dir/work"
rm_out=$(cd "$box" && ovws rm '../escape' 2>&1 || true)
assert_contains "rm rejects path traversal names" "Invalid container name" "$rm_out"
assert_dir_exists "rm cannot delete outside containers" "$escape_dir"

merge_out=$(cd "$box" && ovws merge '../escape' 2>&1 || true)
assert_contains "merge rejects path traversal names" "Invalid container name" "$merge_out"
assert_dir_exists "merge cannot delete outside containers" "$escape_dir"

slash_out=$(cd "$box" && ovws enter 'nested/name' 2>&1 || true)
assert_contains "container names cannot contain slash" "Invalid container name" "$slash_out"

summary
teardown
exit_code
