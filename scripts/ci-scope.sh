#!/usr/bin/env bash
set -euo pipefail

base=${1:-}
if [[ -z $base ]]; then
    echo full
    exit 0
fi

if [[ ${CI_METADATA_EDIT:-} == true ]]; then
    # Match the ci.yml run-name on GitHub. A PR head can be tested against several bases.
    # No eligible success, including API or permission errors, means rerun source checks.
    key="Validate PR #${CI_PR_NUMBER:?} $base ${CI_PR_HEAD:?}"
    if gh api --method GET "repos/${GITHUB_REPOSITORY:?}/actions/workflows/ci.yml/runs" \
        -f event=pull_request -f head_sha="$CI_PR_HEAD" -f per_page=30 |
        jq -e --arg key "$key" --arg current "${GITHUB_RUN_ID:?}" '
            [.workflow_runs[]
             | select(.display_title == $key and (.id | tostring) != $current
                      and .status == "completed")]
            | first | .conclusion == "success"
        ' >/dev/null; then
        echo reuse
        exit 0
    fi
fi

# Treat moves across the docs boundary as a change at both paths.
status=0
git diff --quiet --no-renames "$base...HEAD" -- . ':(exclude)docs/' \
    ':(exclude)README.md' ':(exclude)AGENTS.md' || status=$?
case "$status" in
    0) echo docs ;;
    1) echo full ;;
    *) exit "$status" ;;
esac
