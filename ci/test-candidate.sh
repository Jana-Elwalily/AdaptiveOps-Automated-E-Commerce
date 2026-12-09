#!/usr/bin/env bash
set -euo pipefail

: "${IMAGE_TAG:?IMAGE_TAG is required}"
: "${CI_PROJECT:?CI_PROJECT is required}"

if [[ ! "$CI_PROJECT" =~ ^adaptiveops-ci-[a-z0-9][a-z0-9-]*$ ]]; then
    echo "Use a unique adaptiveops-ci-* Compose project." >&2
    exit 2
fi

gateway=http://127.0.0.1:18082

compose() {
    docker compose -p "$CI_PROJECT" -f docker-compose.yml -f docker-compose.ci.yml "$@"
}

cleanup() {
    local status=$?
    trap - EXIT
    compose ps -a || true
    if compose down --volumes; then
        echo "CI environment removed successfully"
    elif (( status == 0 )); then
        status=1
    fi
    exit "$status"
}

compose config --quiet
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

compose up -d --no-build
if [[ "${SIMULATE_CANDIDATE_FAILURE:-false}" == true ]]; then
    compose stop product-service
fi

python3 -u ci/smoke_test.py "$gateway" --ci-health
ADAPTIVEOPS_SEED_URL="$gateway/api" bash seed.sh
ADAPTIVEOPS_TEST_URL="$gateway" python3 -u smokeTest/smokeTest.py
