#!/usr/bin/env bash
set -euo pipefail
scripts=$(cd "$(dirname "$0")" && pwd)
fixture=$(mktemp -d)
trap 'rm -rf "$fixture"' EXIT

expect_failure() {
    if "$@" > /dev/null 2>&1; then
        echo "Unexpected success: $*" >&2
        exit 1
    fi
}

expect_scope() {
    local expected=$1 actual
    shift
    actual=$("$scripts/ci-scope.sh" "$@")
    if [[ $actual != "$expected" ]]; then
        echo "Expected scope $expected, got $actual." >&2
        exit 1
    fi
}

export CI_METADATA_EDIT=false
cd "$fixture"
git init -q
git config user.email ci-test@example.invalid
git config user.name 'CI scope test'
git config commit.gpgsign false
git config core.hooksPath /dev/null
mkdir -p docs scripts .github/workflows
touch docs/guide.md README.md scripts/validate-docs.sh .github/workflows/ci.yml
git add .
git commit -qm baseline
base=$(git rev-parse HEAD)

printf 'docs\n' > docs/guide.md
printf 'readme\n' > README.md
git commit -qam docs
expect_scope docs "$base"
expect_scope full
expect_failure "$scripts/ci-scope.sh" missing-base
git mv docs/guide.md guide.md
git commit -qm 'rename out of docs'
expect_scope full "$base"
git mv guide.md docs/guide.md
git commit -qm 'rename back into docs'
expect_scope full HEAD^
expect_scope docs "$base"
printf 'validator\n' > scripts/validate-docs.sh
git commit -qam validator
expect_scope full HEAD^
printf 'workflow\n' > .github/workflows/ci.yml
git commit -qam workflow
expect_scope full HEAD^

mkdir "$fixture/bin"
cat > "$fixture/bin/gh" <<'MOCK'
#!/usr/bin/env bash
if [[ "$*" != "api --method GET repos/commandzero/tless/actions/workflows/ci.yml/runs -f event=pull_request -f head_sha=$CI_PR_HEAD -f per_page=30" ]]; then
    exit 1
fi
printf '%s\n' "$CI_TEST_RUNS"
MOCK
chmod +x "$fixture/bin/gh"
export PATH="$fixture/bin:$PATH"
export CI_PR_NUMBER=7 CI_PR_HEAD GITHUB_REPOSITORY=commandzero/tless GITHUB_RUN_ID=26
CI_PR_HEAD=$(git rev-parse HEAD)
key="Validate PR #7 $base $CI_PR_HEAD"
export CI_TEST_RUNS
CI_TEST_RUNS=$(printf '{"workflow_runs":[{"display_title":"%s","status":"completed","id":25,"conclusion":"success"}]}' "$key")
expect_scope full "$base"
export CI_METADATA_EDIT=true
expect_scope reuse "$base"
expect_scope full HEAD^
GITHUB_RUN_ID=25 expect_scope full "$base"
CI_TEST_RUNS=$(printf '{"workflow_runs":[{"display_title":"%s","status":"completed","id":25,"conclusion":"failure"},{"display_title":"%s","status":"completed","id":24,"conclusion":"success"}]}' "$key" "$key")
expect_scope full "$base"
GITHUB_REPOSITORY=other/repo expect_scope full "$base"

gate=$scripts/ci-required-check.sh
"$gate" full success success skipped success
"$gate" docs success skipped success skipped
"$gate" reuse success skipped skipped skipped
expect_failure "$gate" full success success skipped skipped
expect_failure "$gate" full success success skipped cancelled
expect_failure "$gate" docs success skipped failure skipped
expect_failure "$gate" reuse failure skipped skipped skipped
expect_failure "$gate" unknown success skipped skipped skipped
