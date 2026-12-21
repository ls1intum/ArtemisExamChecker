#!/bin/bash
# Runs the tests of ArtemisExamCheckKit on a new iOS simulator and fails on a test failure or a build warning.
#
#   test.sh [--clean] [--build-only DIRECTORY | --products DIRECTORY] [XCODEBUILD_ARGUMENT...]
#
# ARTEMIS_TEST_SCHEME (default: ArtemisExamCheck) selects the scheme whose tests run. scripts/e2e-test.sh sets it to
# ArtemisExamCheckE2E for the end-to-end tests, which need a server.
#
# The build is incremental. ARTEMIS_DERIVED_DATA (default: build/test-derived-data) keeps what was built between runs, so
# a run after a small change takes seconds to compile. It is built from scratch with --clean and when it is older than
# a week, so that the warnings check sees every file now and then. Further arguments go to the test run, for example
# -only-testing:ArtemisExamCheckKitTests/SomeTests. The results are in build/test-results: the logs and the xcresult bundle.
#
# The build and the test run can happen on different machines with the same version of Xcode. --build-only DIRECTORY
# only builds, for any simulator, and copies what the tests need into DIRECTORY: the .xctestrun file of the scheme and
# the apps it names. --products DIRECTORY runs the tests of such a directory without building.
set -euo pipefail

repository_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
derived_data=${ARTEMIS_DERIVED_DATA:-$repository_root/build/test-derived-data}
scheme=${ARTEMIS_TEST_SCHEME:-ArtemisExamCheck}
result_bundle=ArtemisExamCheckKitTests.xcresult
[ "$scheme" = ArtemisExamCheck ] || result_bundle="$scheme.xcresult"
results="$repository_root/build/test-results"
architecture=$(uname -m)

force_clean=false
build_only=""
products=""
while [ $# -gt 0 ]; do
    case "$1" in
        --clean) force_clean=true; shift ;;
        --build-only) build_only=${2:?--build-only needs a directory}; shift 2 ;;
        --products) products=${2:?--products needs a directory}; shift 2 ;;
        *) break ;;
    esac
done
if [ -n "$build_only" ] && [ -n "$products" ]; then
    echo "error: --build-only and --products exclude each other." >&2
    exit 1
fi
# Absolute, because the script changes into the repository.
if [ -n "$build_only" ]; then
    mkdir -p "$build_only"
    build_only=$(cd "$build_only" && pwd)
fi
if [ -n "$products" ]; then
    products=$(cd "$products" && pwd)
fi

rm -rf "$results"
mkdir -p "$results/logs"
# The marker records when the derived data was last built from scratch.
marker="$derived_data/.artemis-clean-build"
if [ -z "$products" ] && { [ "$force_clean" = true ] || [ ! -e "$marker" ] || [ -n "$(find "$marker" -mtime +7 2>/dev/null)" ]; }; then
    echo "Building from scratch."
    rm -rf "$derived_data"
    mkdir -p "$derived_data"
    touch "$marker"
fi

# run_xcodebuild LOG ARGUMENT...: runs xcodebuild through the wrapper that merges its diagnostics and keeps the log.
run_xcodebuild() {
    local log=$1 status
    shift
    set +e
    "$repository_root/scripts/xcodebuild-with-diagnostics.sh" "$@" 2>&1 | tee "$results/logs/$log"
    status=${PIPESTATUS[0]}
    set -e
    if [ "$status" -ne 0 ]; then
        echo "error: xcodebuild failed (exit $status), see build/test-results/logs/$log." >&2
        exit "$status"
    fi
}

cd "$repository_root"
# Only the architecture of the machine: the plugin tools (R.swift, the OpenAPI generator) would otherwise be built twice.
# No index store, because nothing reads it in a test run.
build_settings=(CODE_SIGNING_ALLOWED=NO ARCHS="$architecture" ONLY_ACTIVE_ARCH=YES COMPILER_INDEX_STORE_ENABLE=NO)
build_arguments=(
    -project ArtemisExamCheck.xcodeproj
    -scheme "$scheme"
    -derivedDataPath "$derived_data"
    -skipMacroValidation -skipPackagePluginValidation
)

if [ -n "$build_only" ]; then
    run_xcodebuild build.log build-for-testing "${build_arguments[@]}" -destination "generic/platform=iOS Simulator" \
        "${build_settings[@]}"
    built="$derived_data/Build/Products"
    # The derived data can keep the file of an older SDK, so the newest one is the one of this build.
    xctestrun=$(ls -t "$built/${scheme}_iphonesimulator"*.xctestrun 2>/dev/null | head -n 1 || true)
    if [ -z "$xctestrun" ]; then
        echo "error: The build wrote no .xctestrun file for $scheme in $built." >&2
        exit 1
    fi
    rm -rf "$build_only"/*.xctestrun "$build_only/Debug-iphonesimulator"
    mkdir -p "$build_only/Debug-iphonesimulator"
    cp "$xctestrun" "$build_only/"
    # The .xctestrun file names the apps relative to its folder, and they contain everything else.
    for app in "$built"/Debug-iphonesimulator/*.app; do
        ditto "$app" "$build_only/Debug-iphonesimulator/$(basename "$app")"
    done
    echo "Copied the tests of $scheme to $build_only: $(basename "$xctestrun") and $(cd "$build_only/Debug-iphonesimulator" && echo *.app)."
    "$repository_root/scripts/check-build-warnings.sh" "$results/logs/*.log"
    exit 0
fi

xctestrun=""
if [ -n "$products" ]; then
    xctestrun=$(find "$products" -maxdepth 1 -name "*.xctestrun" | head -n 1)
    if [ -z "$xctestrun" ] || [ "$(find "$products" -maxdepth 1 -name "*.xctestrun" | wc -l)" -ne 1 ]; then
        echo "error: $products needs exactly one .xctestrun file, as test.sh --build-only writes it." >&2
        exit 1
    fi
    echo "Testing $(basename "$xctestrun") without building."
fi

# plutil reads the JSON of simctl, so no other tool is needed.
runtimes=$(xcrun simctl list runtimes --json)
extract() {
    printf '%s' "$runtimes" | plutil -extract "$1" raw -o - - 2>/dev/null
}

# The newest available iOS runtime of version 26 or later, with the first iPad it supports, because the app is for the iPad.
runtime=""
runtime_name=""
newest="0"
device_type=""
index=0
while identifier=$(extract "runtimes.$index.identifier"); do
    version=$(extract "runtimes.$index.version" || true)
    available=$(extract "runtimes.$index.isAvailable" || true)
    case "$identifier" in
        *.iOS-*)
            if [ "$available" = true ] && [ "${version%%.*}" -ge 26 ] 2>/dev/null &&
                [ "$(printf '%s\n%s\n' "$newest" "$version" | sort -V | tail -n 1)" = "$version" ]; then
                candidate=""
                type_index=0
                while family=$(extract "runtimes.$index.supportedDeviceTypes.$type_index.productFamily"); do
                    if [ "$family" = iPad ]; then
                        candidate=$(extract "runtimes.$index.supportedDeviceTypes.$type_index.identifier")
                        break
                    fi
                    type_index=$((type_index + 1))
                done
                if [ -n "$candidate" ]; then
                    newest=$version
                    runtime=$identifier
                    runtime_name=$(extract "runtimes.$index.name" || true)
                    device_type=$candidate
                fi
            fi
            ;;
    esac
    index=$((index + 1))
done
if [ -z "$runtime" ]; then
    echo "error: Install an iOS 26 or newer simulator runtime with xcodebuild -downloadPlatform iOS" >&2
    exit 1
fi
echo "Testing on iOS $newest ($runtime_name)."

simulator=$(xcrun simctl create "ArtemisExamCheckTests-$$" "$device_type" "$runtime")
boot_pid=""
cleanup() {
    [ -z "$boot_pid" ] || kill "$boot_pid" 2>/dev/null || true
    xcrun simctl shutdown "$simulator" >/dev/null 2>&1 || true
    xcrun simctl delete "$simulator" >/dev/null 2>&1 || true
}
trap cleanup EXIT

# The simulator boots while the app builds, because booting takes minutes on a new machine.
boot_simulator() {
    xcrun simctl boot "$simulator" && xcrun simctl bootstatus "$simulator" -b >/dev/null
}
boot_simulator &
boot_pid=$!

destination=(-destination "platform=iOS Simulator,id=$simulator,arch=$architecture")
if [ -z "$products" ]; then
    run_xcodebuild build.log build-for-testing "${build_arguments[@]}" "${destination[@]}" "${build_settings[@]}"
fi

if ! wait "$boot_pid"; then
    boot_pid=""
    echo "error: The simulator did not boot." >&2
    exit 1
fi
boot_pid=""

if [ -n "$products" ]; then
    test_arguments=(-xctestrun "$xctestrun")
else
    test_arguments=("${build_arguments[@]}")
fi
run_xcodebuild test.log test-without-building "${test_arguments[@]}" "${destination[@]}" \
    -parallel-testing-enabled NO -resultBundlePath "$results/$result_bundle" "$@"
"$repository_root/scripts/check-build-warnings.sh" "$results/logs/*.log"
