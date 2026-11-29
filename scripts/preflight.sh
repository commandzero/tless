#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

select_toolchain() {
    # Homebrew Cargo may precede rustup on PATH.
    local toolchain cargo_path
    toolchain=${TLESS_TOOLCHAIN:-$(awk -F '"' '/^channel =/ { print $2 }' rust-toolchain.toml)}
    cargo_path=$(rustup which --toolchain "$toolchain" cargo)
    PATH="$(dirname "$cargo_path"):$PATH"
    export PATH
    export CARGO_TERM_COLOR=never
}

lint() {
    cargo fmt --all -- --check
    cargo clippy --locked --all-targets --no-default-features -- -D warnings
    cargo clippy --locked --all-targets --all-features -- -D warnings
    for script in scripts/*.sh; do bash -n "$script"; done
    shellcheck scripts/*.sh
    actionlint
    scripts/release-test.sh
    scripts/openspec-test.sh
    scripts/ci-test.sh
}

pr() {
    if [[ -n ${PR_TITLE:-} || ${GITHUB_EVENT_NAME:-} == pull_request ]]; then
        local pattern='^(feat|fix|docs|refactor|perf|test|build|ci|chore|revert)(\([a-zA-Z0-9_./-]+\))?!?: .+'
        [[ ${PR_TITLE:-} =~ $pattern ]] || { echo 'Use a Conventional Commit PR title.' >&2; return 1; }
    fi
    scripts/openspec-check.sh
}

tests() {
    cargo test --locked --no-default-features
    cargo test --locked
    cargo test --locked --no-default-features --features sexp
    cargo test --locked --no-default-features --features colorscheme
    cargo test --locked --all-features
    if [[ $(uname -s) == Linux ]]; then
        for tool in xvfb-run Xvfb xauth xclip less; do
            if ! command -v "$tool" >/dev/null 2>&1; then
                echo "native Linux acceptance requires $tool" >&2
                return 1
            fi
        done
        xvfb-run -a env TLESS_NATIVE_X11=1 cargo test --locked --test toon_cli -- --ignored
    fi
}

case "${1:-all}" in
    all) select_toolchain; lint; pr; scripts/validate-docs.sh; tests ;;
    lint) select_toolchain; lint; pr; scripts/validate-docs.sh ;;
    source) select_toolchain; lint; scripts/validate-docs.sh; tests ;;
    test) select_toolchain; tests ;;
    docs) scripts/validate-docs.sh ;;
    pr) pr ;;
    *) echo 'usage: scripts/preflight.sh [all|lint|source|test|docs|pr]' >&2; exit 2 ;;
esac
