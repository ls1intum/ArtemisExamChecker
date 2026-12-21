#!/bin/bash
# Runs the end-to-end tests of the app against a new Artemis server on this machine, without Docker.
#
#   e2e-test.sh [--clean] [--products DIRECTORY] [XCODEBUILD_ARGUMENT...]
#
# It builds the scheme ArtemisExamCheckE2E with scripts/test.sh --build-only, before the server takes memory and time.
# --products DIRECTORY skips the build and tests what scripts/test.sh --build-only DIRECTORY built, on this or another
# machine with the same version of Xcode; --clean builds from scratch. Then it stops what an earlier run left behind,
# starts PostgreSQL with an empty database and the latest develop image of Artemis (e2e/download-artemis.py), creates
# the test data (e2e/setup-test-data.py) and runs the tests on a new simulator. Further arguments go to the test run.
# At the end, the server and its data are removed; E2E_KEEP_SERVER=1 keeps it running, for example to look at it in
# the browser. The logs of Artemis and PostgreSQL are in build/test-results/logs.
#
# It needs a JDK 25 (E2E_JAVA_HOME, else JAVA_HOME, else /usr/libexec/java_home -v 25) and the PostgreSQL server
# programs (E2E_POSTGRES_BIN, else Homebrew's postgresql@18: brew install postgresql@18).
#
#   ARTEMIS_PORT        port of Artemis on this machine (default: 8080)
#   E2E_POSTGRES_PORT   port of PostgreSQL on this machine (default: 5433)
#   E2E_CACHE_DIR       where the jar is kept between runs (default: build/e2e-cache)
#   E2E_ARTEMIS_TAG     tag of the Artemis image (default: develop)
set -euo pipefail

repository_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
port=${ARTEMIS_PORT:-8080}
postgres_port=${E2E_POSTGRES_PORT:-5433}
server_url="http://localhost:$port"
cache=${E2E_CACHE_DIR:-$repository_root/build/e2e-cache}
# The server keeps its data here. Every run starts with an empty folder.
work="$repository_root/build/e2e-server"
results="$repository_root/build/test-results"

clean=()
products=""
while [ $# -gt 0 ]; do
    case "$1" in
        --clean) clean=(--clean); shift ;;
        --products) products=${2:?--products needs a directory}; shift 2 ;;
        *) break ;;
    esac
done

# MARK: - Tools

java_home=${E2E_JAVA_HOME:-${JAVA_HOME:-}}
if [ -z "$java_home" ] || ! "$java_home/bin/java" -version 2>&1 | grep -q 'version "25'; then
    java_home=$(/usr/libexec/java_home -v 25 2>/dev/null || true)
fi
if [ -z "$java_home" ] || [ ! -x "$java_home/bin/java" ]; then
    echo "error: Artemis needs a JDK 25. Set E2E_JAVA_HOME or install one." >&2
    exit 1
fi

postgres_bin=${E2E_POSTGRES_BIN:-}
if [ -z "$postgres_bin" ] && command -v brew >/dev/null; then
    postgres_bin="$(brew --prefix postgresql@18 2>/dev/null || true)/bin"
fi
if [ ! -x "$postgres_bin/initdb" ] || [ ! -x "$postgres_bin/pg_ctl" ] || [ ! -x "$postgres_bin/postgres" ]; then
    echo "error: Artemis needs a PostgreSQL server. Run brew install postgresql@18 or set E2E_POSTGRES_BIN." >&2
    exit 1
fi
echo "Java: $("$java_home/bin/java" -version 2>&1 | head -n 1)"
echo "PostgreSQL: $("$postgres_bin/postgres" --version)"

# MARK: - Build

export ARTEMIS_TEST_SCHEME=ArtemisExamCheckE2E
if [ -z "$products" ]; then
    products="$repository_root/build/e2e-products"
    "$repository_root/scripts/test.sh" ${clean[@]+"${clean[@]}"} --build-only "$products"
elif [ ${#clean[@]} -gt 0 ]; then
    echo "error: --clean has no effect with --products, because nothing is built." >&2
    exit 1
fi

# MARK: - Server

stop_server() {
    local pid_file pid
    pid_file="$work/artemis.pid"
    if [ -f "$pid_file" ] && pid=$(cat "$pid_file") && kill -0 "$pid" 2>/dev/null &&
        ps -p "$pid" -o command= | grep -q 'Artemis.jar'; then
        kill "$pid" 2>/dev/null || true
        for _ in $(seq 1 30); do
            kill -0 "$pid" 2>/dev/null || break
            sleep 1
        done
        kill -9 "$pid" 2>/dev/null || true
    fi
    rm -f "$pid_file"
    if [ -d "$work/postgres" ]; then
        "$postgres_bin/pg_ctl" -D "$work/postgres" stop -m fast >/dev/null 2>&1 || true
    fi
}

save_server_logs() {
    mkdir -p "$results/logs"
    cp "$work/artemis.log" "$results/logs/artemis.log" 2>/dev/null || true
    cp "$work/postgres.log" "$results/logs/postgres.log" 2>/dev/null || true
}

finish() {
    local status=$?
    save_server_logs
    if [ "$status" -ne 0 ]; then
        echo "Errors in the server log:"
        sed -E 's/\x1B\[[0-9;]*[mK]//g' "$results/logs/artemis.log" 2>/dev/null |
            grep -aE '(^|[[:space:]])ERROR[[:space:]]|[A-Za-z]Exception:|^Caused by:' | tail -100 || echo "none found"
    fi
    if [ "${E2E_KEEP_SERVER:-0}" = 1 ]; then
        echo "The server keeps running at $server_url. Stop it and remove its data with: E2E_STOP_SERVER=1 $0"
    else
        stop_server
        rm -rf "$work"
    fi
    exit "$status"
}

echo "Stopping the server of an earlier run, so that the database is empty."
stop_server
rm -rf "$work"
if [ "${E2E_STOP_SERVER:-0}" = 1 ]; then
    exit 0
fi
for used_port in "$port" "$postgres_port"; do
    if lsof -nP -iTCP:"$used_port" -sTCP:LISTEN >/dev/null 2>&1; then
        echo "error: Port $used_port is in use by another program:" >&2
        lsof -nP -iTCP:"$used_port" -sTCP:LISTEN >&2 || true
        exit 1
    fi
done

python3 -I "$repository_root/e2e/download-artemis.py" "$cache" "${E2E_ARTEMIS_TAG:-develop}"

mkdir -p "$work/artemis"
trap finish EXIT

echo "Starting PostgreSQL with an empty database on port $postgres_port."
"$postgres_bin/initdb" --pgdata="$work/postgres" --username=postgres --auth=trust --encoding=UTF8 --locale=C >/dev/null
# Only TCP on localhost, so that no socket file of another PostgreSQL is in the way.
"$postgres_bin/pg_ctl" --pgdata="$work/postgres" --log="$work/postgres.log" --wait start \
    --options="-p $postgres_port -c listen_addresses=localhost -c unix_socket_directories='' -c max_connections=200"
"$postgres_bin/psql" --host=localhost --port="$postgres_port" --username=postgres --quiet --set ON_ERROR_STOP=1 \
    --command='CREATE ROLE "Artemis" LOGIN' --command='CREATE DATABASE "Artemis" OWNER "Artemis"'

echo "Starting Artemis at $server_url."
(
    set -a
    # shellcheck source=../e2e/artemis_e2e_config.env
    . "$repository_root/e2e/artemis_e2e_config.env"
    set +a
    export SPRING_DATASOURCE_URL="jdbc:postgresql://localhost:$postgres_port/Artemis?sslmode=disable"
    export SERVER_PORT=$port
    export SERVER_URL=$server_url
    cd "$work/artemis"
    # The options of the Artemis image, with less memory, because the simulator runs at the same time.
    exec "$java_home/bin/java" -Xms512m -Xmx2g \
        -Djdk.tls.ephemeralDHKeySize=2048 -DLC_CTYPE=UTF-8 -Dfile.encoding=UTF-8 -Dsun.jnu.encoding=UTF-8 \
        --add-modules java.se \
        --add-exports java.base/jdk.internal.ref=ALL-UNNAMED \
        --add-exports java.naming/com.sun.jndi.ldap=ALL-UNNAMED \
        --add-opens java.base/java.lang=ALL-UNNAMED \
        --add-opens java.base/java.nio=ALL-UNNAMED \
        --add-opens java.base/sun.nio.ch=ALL-UNNAMED \
        --add-opens java.management/sun.management=ALL-UNNAMED \
        --add-opens jdk.management/com.sun.management.internal=ALL-UNNAMED \
        -jar "$cache/app/Artemis.jar"
) > "$work/artemis.log" 2>&1 &
echo $! > "$work/artemis.pid"

# The first start of Artemis migrates the empty database, which takes a few minutes.
artemis_pid=$(cat "$work/artemis.pid")
deadline=$((SECONDS + 900))
until curl -fsS --max-time 5 "$server_url/management/health/readiness" 2>/dev/null | grep -q '"UP"'; do
    if ! kill -0 "$artemis_pid" 2>/dev/null; then
        echo "error: Artemis stopped during its start." >&2
        tail -n 50 "$work/artemis.log" >&2
        exit 1
    fi
    if [ "$SECONDS" -ge "$deadline" ]; then
        echo "error: Artemis was not ready after 15 minutes." >&2
        exit 1
    fi
    sleep 5
done
echo "Artemis is ready."

python3 -I "$repository_root/e2e/setup-test-data.py" "$server_url"

# xcodebuild passes TEST_RUNNER_<NAME> to the tests as <NAME>, also when it runs an .xctestrun file.
export TEST_RUNNER_E2E_SERVER_URL=$server_url
"$repository_root/scripts/test.sh" --products "$products" "$@"
