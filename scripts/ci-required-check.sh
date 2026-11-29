#!/usr/bin/env bash
set -euo pipefail

scope=${1:-}
policy=${2:-}
preflight=${3:-}
docs=${4:-}
compatibility=${5:-}

case "$scope:$policy:$preflight:$docs:$compatibility" in
    full:success:success:skipped:success | \
    docs:success:skipped:success:skipped | \
    reuse:success:skipped:skipped:skipped)
        exit 0
        ;;
esac

printf 'CI failed for scope %s (policy=%s preflight=%s docs=%s compatibility=%s)\n' \
    "$scope" "$policy" "$preflight" "$docs" "$compatibility" >&2
exit 1
