#!/usr/bin/env bash
# Exercise both fetch scripts with deterministic responses and no network.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TEST_DIR="$(mktemp -d)"
trap 'rm -rf "$TEST_DIR"' EXIT
mkdir "$TEST_DIR/bin"
cat > "$TEST_DIR/bin/curl" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
headers=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -D) headers="$2"; shift 2 ;;
    -H) shift 2 ;;
    -sS) shift ;;
    *) url="$1"; shift ;;
  esac
done
printf '%s\n' "$url" >> "$TEST_REQUESTS"
printf 'HTTP/1.1 %s\r\nx-next-page: \r\n\r\n' "$TEST_STATUS" > "$headers"
if [[ "$TEST_STATUS" != 200 ]]; then
  printf '{"message":"Not found"}'
elif [[ "$url" == */notes\?* || "$url" == */diffs\?* || "$url" == */discussions\?* || "$url" == */related_merge_requests ]]; then
  printf '[]'
else
  printf '%s' '{"title":"Fixture","state":"opened","author":{"username":"tester"},"labels":[],"source_branch":"feature","target_branch":"main","draft":false,"created_at":"fixture-date","updated_at":"fixture-date","web_url":"https://gitlab.invalid/fixture","description":"Fixture description"}'
fi
MOCK
chmod +x "$TEST_DIR/bin/curl"
export PATH="$TEST_DIR/bin:$PATH"
export GITLAB_URL="https://gitlab.invalid/api/v4" GITLAB_TOKEN="test-only"
export TEST_REQUESTS="$TEST_DIR/requests" TEST_STATUS=200
export GITLAB_DEFAULT_NAMESPACE=mygroup GITLAB_DEFAULT_PROJECT=myproject

assert_eq() {
  if [[ "$2" != "$3" ]]; then
    printf 'FAIL - %s\nexpected: [%s]\nactual: [%s]\n' "$1" "$2" "$3"
    exit 1
  fi
  printf 'ok - %s\n' "$1"
}

for kind in mr issue; do
  script="$SCRIPT_DIR/../scripts/fetch-$kind.sh"
  if [[ "$kind" == mr ]]; then
    resource=merge_requests
    heading='# Merge Request mygroup/myproject!42: Fixture'
  else
    resource=issues
    heading='# Issue mygroup/myproject#42: Fixture'
  fi
  : > "$TEST_REQUESTS"
  bash "$script" 42 > "$TEST_DIR/output"
  assert_eq "$kind IID-only request" "$GITLAB_URL/projects/mygroup%2Fmyproject/$resource/42" "$(head -1 "$TEST_REQUESTS")"
  assert_eq "$kind resolved heading" "$heading" "$(head -1 "$TEST_DIR/output")"

  for input in myproject othergroup/myproject mygroup/subgroup/myproject; do
    : > "$TEST_REQUESTS"
    bash "$script" "$input" 42 > "$TEST_DIR/output"
    case "$input" in
      */*) project="$input" ;;
      *) project="mygroup/$input" ;;
    esac
    assert_eq "$kind explicit project $input" "$GITLAB_URL/projects/${project//\//%2F}/$resource/42" "$(head -1 "$TEST_REQUESTS")"
  done

  for invalid in missing flags-only project-only zero negative empty nonnumeric; do
    case "$invalid" in
      missing) args=() ;;
      flags-only) args=(--diff) ;;
      project-only) args=(myproject) ;;
      zero) args=(0) ;;
      negative) args=(-1) ;;
      empty) args=("" 42) ;;
      nonnumeric) args=(myproject nope) ;;
    esac
    : > "$TEST_REQUESTS"
    status=0
    bash "$script" "${args[@]+"${args[@]}"}" > "$TEST_DIR/output" 2> "$TEST_DIR/error" || status=$?
    assert_eq "$kind rejects $invalid" 1 "$status"
    assert_eq "$kind $invalid makes no requests" "" "$(cat "$TEST_REQUESTS")"
  done

  : > "$TEST_REQUESTS"
  TEST_STATUS=404
  status=0
  bash "$script" 42 > "$TEST_DIR/output" 2> "$TEST_DIR/error" || status=$?
  assert_eq "$kind reports missing default project" 1 "$status"
  assert_eq "$kind does not fall back" "$GITLAB_URL/projects/mygroup%2Fmyproject/$resource/42" "$(cat "$TEST_REQUESTS")"
  TEST_STATUS=200

  GITLAB_DEFAULT_NAMESPACE=team/subgroup
  GITLAB_DEFAULT_PROJECT=service
  : > "$TEST_REQUESTS"
  bash "$script" 42 > "$TEST_DIR/output"
  assert_eq "$kind uses configured project" "$GITLAB_URL/projects/team%2Fsubgroup%2Fservice/$resource/42" "$(head -1 "$TEST_REQUESTS")"

  unset GITLAB_DEFAULT_NAMESPACE GITLAB_DEFAULT_PROJECT
  : > "$TEST_REQUESTS"
  status=0
  bash "$script" 42 > "$TEST_DIR/output" 2> "$TEST_DIR/error" || status=$?
  assert_eq "$kind missing config rejected" 1 "$status"
  assert_eq "$kind missing config makes no requests" "" "$(cat "$TEST_REQUESTS")"
  : > "$TEST_REQUESTS"
  bash "$script" explicit/project 42 > "$TEST_DIR/output"
  assert_eq "$kind explicit path needs no defaults" "$GITLAB_URL/projects/explicit%2Fproject/$resource/42" "$(head -1 "$TEST_REQUESTS")"
  export GITLAB_DEFAULT_NAMESPACE=team GITLAB_DEFAULT_PROJECT=service
  for invalid_config in missing-project empty-namespace empty-project invalid-namespace invalid-project; do
    export GITLAB_DEFAULT_NAMESPACE=team GITLAB_DEFAULT_PROJECT=service
    case "$invalid_config" in
      missing-project) unset GITLAB_DEFAULT_PROJECT ;;
      empty-namespace) GITLAB_DEFAULT_NAMESPACE="" ;;
      empty-project) GITLAB_DEFAULT_PROJECT="" ;;
      invalid-namespace) GITLAB_DEFAULT_NAMESPACE='team?query' ;;
      invalid-project) GITLAB_DEFAULT_PROJECT='other/project' ;;
    esac
    : > "$TEST_REQUESTS"
    status=0
    bash "$script" 42 > "$TEST_DIR/output" 2> "$TEST_DIR/error" || status=$?
    assert_eq "$kind rejects $invalid_config" 1 "$status"
    assert_eq "$kind $invalid_config makes no requests" "" "$(cat "$TEST_REQUESTS")"
  done
  export GITLAB_DEFAULT_NAMESPACE=team
  unset GITLAB_DEFAULT_PROJECT
  : > "$TEST_REQUESTS"
  bash "$script" other 42 > "$TEST_DIR/output"
  assert_eq "$kind bare name needs namespace only" "$GITLAB_URL/projects/team%2Fother/$resource/42" "$(head -1 "$TEST_REQUESTS")"
  export GITLAB_DEFAULT_NAMESPACE=mygroup GITLAB_DEFAULT_PROJECT=myproject
done
printf 'All fetch default-project checks passed.\n'
