#!/usr/bin/env bash
# Tests for parse_args / emit_user_request in lib/common.sh
#
# COMMON_SH may be overridden to point the tests at a different copy of the
# library (used to verify that a test fails against the pre-change version).
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
COMMON_SH="${COMMON_SH:-$SCRIPT_DIR/../lib/common.sh}"
# shellcheck disable=SC1090
source "$COMMON_SH"
set +e
export GITLAB_DEFAULT_NAMESPACE=mygroup GITLAB_DEFAULT_PROJECT=myproject

FAILURES=0
TOTAL=0

assert_eq() {
  local label="$1" expected="$2" actual="$3"
  TOTAL=$((TOTAL + 1))
  if [[ "$expected" == "$actual" ]]; then
    echo "ok   - $label"
  else
    echo "FAIL - $label"
    echo "         expected: [$expected]"
    echo "         actual:   [$actual]"
    FAILURES=$((FAILURES + 1))
  fi
}

positionals() {
  printf '%s' "${PARSED_POSITIONALS[*]+${PARSED_POSITIONALS[*]}}"
}

prompt() {
  printf '%s' "${PARSED_PROMPT:-}"
}

# --- happy path: positionals only, no prompt -------------------------------
parse_args mygroup/myproject 101
assert_eq "no prompt: positionals" "mygroup/myproject 101" "$(positionals)"
assert_eq "no prompt: prompt is empty" "" "$(prompt)"
assert_eq "no prompt: --diff off" "0" "$INCLUDE_DIFF"
assert_eq "no prompt: --discussions off" "0" "$USE_DISCUSSIONS"
assert_eq "no prompt: emits no User Request section" "" "$(emit_user_request)"

# --- flags without a prompt stay working -----------------------------------
parse_args mygroup/myproject 101 --diff --discussions
assert_eq "flags only: positionals" "mygroup/myproject 101" "$(positionals)"
assert_eq "flags only: prompt is empty" "" "$(prompt)"
assert_eq "flags only: --diff on" "1" "$INCLUDE_DIFF"
assert_eq "flags only: --discussions on" "1" "$USE_DISCUSSIONS"

# --- trailing prompt -------------------------------------------------------
parse_args mygroup/myproject 101 review this MR
assert_eq "trailing prompt: positionals unchanged" "mygroup/myproject 101" "$(positionals)"
assert_eq "trailing prompt: captured" "review this MR" "$(prompt)"

# --- flags before the prompt are still parsed as flags ---------------------
parse_args mygroup/myproject 101 --diff --discussions review this MR
assert_eq "flags then prompt: --diff on" "1" "$INCLUDE_DIFF"
assert_eq "flags then prompt: --discussions on" "1" "$USE_DISCUSSIONS"
assert_eq "flags then prompt: positionals unchanged" "mygroup/myproject 101" "$(positionals)"
assert_eq "flags then prompt: prompt excludes flags" "review this MR" "$(prompt)"

# --- once the prompt starts, flag-looking tokens are prompt text -----------
parse_args mygroup/myproject 101 explain the --diff output
assert_eq "flag inside prompt: --diff not consumed" "0" "$INCLUDE_DIFF"
assert_eq "flag inside prompt: kept verbatim" "explain the --diff output" "$(prompt)"

# --- non-ASCII prompt ------------------------------------------------------
parse_args mygroup/myproject 101 幫我 review 這個 MR
assert_eq "cjk prompt: captured" "幫我 review 這個 MR" "$(prompt)"

# --- emit_user_request output ----------------------------------------------
parse_args mygroup/myproject 101 review this MR
expected_section="## User Request

review this MR"
assert_eq "emit_user_request: renders section" "$expected_section" "$(emit_user_request)"

# --- issue-style invocation (no flags defined) -----------------------------
parse_args mygroup/myproject 42 draft an implementation plan
assert_eq "issue style: positionals" "mygroup/myproject 42" "$(positionals)"
assert_eq "issue style: prompt captured" "draft an implementation plan" "$(prompt)"

# --- a lone positional must not be mistaken for a prompt -------------------
parse_args mygroup/myproject
assert_eq "single positional: positionals" "mygroup/myproject" "$(positionals)"
assert_eq "single positional: prompt is empty" "" "$(prompt)"

# --- no arguments at all ---------------------------------------------------
parse_args
assert_eq "no args: positionals empty" "" "$(positionals)"
assert_eq "no args: prompt empty" "" "$(prompt)"

# --- bare project names use only the mygroup namespace -----------------
parse_args myproject 101 --diff --discussions review this MR
assert_eq "bare MR: defaults to mygroup" "mygroup/myproject 101" "$(positionals)"
assert_eq "bare MR: --diff preserved" "1" "$INCLUDE_DIFF"
assert_eq "bare MR: --discussions preserved" "1" "$USE_DISCUSSIONS"
assert_eq "bare MR: prompt preserved" "review this MR" "$(prompt)"

parse_args myproject 42 explain the --diff output
assert_eq "bare issue: defaults to mygroup" "mygroup/myproject 42" "$(positionals)"
assert_eq "bare issue: prompt preserved" "explain the --diff output" "$(prompt)"
assert_eq "bare issue: prompt flag not consumed" "0" "$INCLUDE_DIFF"

parse_args othergroup/myproject 42
assert_eq "explicit namespace preserved" "othergroup/myproject 42" "$(positionals)"
parse_args mygroup/subgroup/myproject 42
assert_eq "nested namespace preserved" "mygroup/subgroup/myproject 42" "$(positionals)"
parse_args mygroup/myproject 42
assert_eq "default namespace not duplicated" "mygroup/myproject 42" "$(positionals)"
parse_args a 1
assert_eq "short name and iid boundary" "mygroup/a 1" "$(positionals)"
parse_args "" 42
assert_eq "empty project not filled in" " 42" "$(positionals)"
parse_args
assert_eq "normalization does not invent missing args" "" "$(positionals)"
parse_args other 42
assert_eq "successive calls resolve independently" "mygroup/other 42" "$(positionals)"

# --- an IID alone selects mygroup/myproject ------------------------
parse_args 101
assert_eq "IID only: default project" "mygroup/myproject 101" "$(positionals)"
assert_eq "IID only: no prompt" "" "$(prompt)"
parse_args 42 draft an implementation plan
assert_eq "IID with prompt: default project" "mygroup/myproject 42" "$(positionals)"
assert_eq "IID with prompt: prompt preserved" "draft an implementation plan" "$(prompt)"
parse_args 101 --diff --discussions review the --diff output
assert_eq "IID with flags: default project" "mygroup/myproject 101" "$(positionals)"
assert_eq "IID with flags: diff enabled" "1" "$INCLUDE_DIFF"
assert_eq "IID with flags: discussions enabled" "1" "$USE_DISCUSSIONS"
assert_eq "IID with flags: prompt flag preserved" "review the --diff output" "$(prompt)"
parse_args --diff 1
assert_eq "leading flag and minimum IID" "mygroup/myproject 1" "$(positionals)"
parse_args 001
assert_eq "IID spelling preserved" "mygroup/myproject 001" "$(positionals)"
parse_args mygroup/123 42
assert_eq "numeric project explicitly qualified" "mygroup/123 42" "$(positionals)"
parse_args --diff
assert_eq "flags alone do not invent IID" "" "$(positionals)"
parse_args other 42
assert_eq "explicit project after default call" "mygroup/other 42" "$(positionals)"

# --- configured defaults replace the example values ------------------------
GITLAB_DEFAULT_NAMESPACE=team/subgroup
GITLAB_DEFAULT_PROJECT=service
parse_args 42 --diff explain the --discussions flag
assert_eq "configured default project" "team/subgroup/service 42" "$(positionals)"
assert_eq "configured default preserves prompt" "explain the --discussions flag" "$(prompt)"
assert_eq "configured default preserves diff" "1" "$INCLUDE_DIFF"
parse_args other 42
assert_eq "configured namespace for bare name" "team/subgroup/other 42" "$(positionals)"
parse_args explicit/project 42
assert_eq "explicit path overrides configuration" "explicit/project 42" "$(positionals)"

unset GITLAB_DEFAULT_NAMESPACE GITLAB_DEFAULT_PROJECT
parse_args explicit/project 42
assert_eq "explicit path needs no default settings" 0 "$?"
assert_eq "explicit path without config preserved" "explicit/project 42" "$(positionals)"
parse_args 42 2>/dev/null
assert_eq "unset namespace rejected" 1 "$?"
assert_eq "failed parse clears stale project" "" "$(positionals)"
assert_eq "failed parse clears stale prompt" "" "$(prompt)"
GITLAB_DEFAULT_NAMESPACE=team
parse_args 42 2>/dev/null
assert_eq "unset project rejected" 1 "$?"
parse_args other 42
assert_eq "bare name needs namespace only" "team/other 42" "$(positionals)"
GITLAB_DEFAULT_PROJECT=""
parse_args 42 2>/dev/null
assert_eq "empty project rejected" 1 "$?"
GITLAB_DEFAULT_NAMESPACE=""
parse_args other 42 2>/dev/null
assert_eq "empty namespace rejected" 1 "$?"
GITLAB_DEFAULT_NAMESPACE='team?query'
GITLAB_DEFAULT_PROJECT=service
parse_args 42 2>/dev/null
assert_eq "invalid namespace rejected" 1 "$?"
GITLAB_DEFAULT_NAMESPACE=team
GITLAB_DEFAULT_PROJECT=other/project
parse_args 42 2>/dev/null
assert_eq "project config must be a name" 1 "$?"
GITLAB_DEFAULT_PROJECT=service
parse_args 42
assert_eq "valid configuration after failure" "team/service 42" "$(positionals)"

echo ""
echo "${TOTAL} assertion(s), ${FAILURES} failure(s)"
[[ "$FAILURES" -eq 0 ]]
