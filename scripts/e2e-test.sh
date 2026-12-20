#!/bin/bash
# Runs the end-to-end tests of the app against a new Artemis server in Docker.
#
#   e2e-test.sh [--clean] [XCODEBUILD_ARGUMENT...]
#
# It removes what an earlier run left behind, starts the latest develop image of Artemis with an empty database
# (e2e/e2e-tests.yml), creates the test data (e2e/setup-test-data.py) and runs the scheme ArtemisExamCheckE2E with
# scripts/test.sh on a new simulator. The arguments go to scripts/test.sh. At the end, the server is removed with its
# data; E2E_KEEP_SERVER=1 keeps it running, for example to look at it in the browser. The server log is in
# build/test-results/logs/artemis.log. ARTEMIS_PORT (default: 8080) is the port of the server on this machine.
set -euo pipefail

repository_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
compose_file="$repository_root/e2e/e2e-tests.yml"
port=${ARTEMIS_PORT:-8080}
export ARTEMIS_PORT=$port
server_url="http://localhost:$port"
results="$repository_root/build/test-results"

compose() {
    docker compose -f "$compose_file" "$@"
}

remove_server() {
    compose down --volumes --remove-orphans --timeout 30 >/dev/null 2>&1 || true
}

save_server_log() {
    mkdir -p "$results/logs"
    docker logs artemis-examchecker-app > "$results/logs/artemis.log" 2>&1 || true
}

finish() {
    local status=$?
    if [ "$status" -ne 0 ]; then
        save_server_log
        echo "Errors in the server log:"
        sed -E 's/\x1B\[[0-9;]*[mK]//g' "$results/logs/artemis.log" 2>/dev/null |
            grep -aE '(^|[[:space:]])ERROR[[:space:]]|[A-Za-z]Exception:|^Caused by:' | tail -100 || echo "none found"
    fi
    if [ "${E2E_KEEP_SERVER:-0}" = 1 ]; then
        echo "The server keeps running at $server_url. Remove it with: docker compose -f e2e/e2e-tests.yml down --volumes"
    else
        remove_server
    fi
    exit "$status"
}

docker info >/dev/null 2>&1 || { echo "error: Docker is not running." >&2; exit 1; }

"$repository_root/e2e/fetch-artemis-versions.sh"
compose config --quiet

echo "Removing the server of an earlier run, so that the database is empty."
remove_server
docker rm --force artemis-examchecker-app artemis-examchecker-postgres >/dev/null 2>&1 || true
for volume in artemis-examchecker-e2e-data artemis-examchecker-e2e-postgres-data; do
    docker volume rm "$volume" >/dev/null 2>&1 || true
    if docker volume ls --quiet | grep -qx "$volume"; then
        echo "error: The volume $volume of an earlier run is still there, so the server would not start empty." >&2
        exit 1
    fi
done

trap finish EXIT

echo "Starting Artemis (ghcr.io/ls1intum/artemis:develop) at $server_url."
# The first start of Artemis migrates the empty database, which takes a few minutes.
compose up --detach --wait --wait-timeout 900
docker image inspect ghcr.io/ls1intum/artemis:develop \
    --format 'Artemis image {{index .RepoDigests 0}}, built {{index .Config.Labels "org.opencontainers.image.created"}}' || true

python3 -I "$repository_root/e2e/setup-test-data.py" "$server_url"

# xcodebuild passes TEST_RUNNER_<NAME> to the tests as <NAME>.
export TEST_RUNNER_E2E_SERVER_URL=$server_url
ARTEMIS_TEST_SCHEME=ArtemisExamCheckE2E "$repository_root/scripts/test.sh" "$@"
save_server_log
