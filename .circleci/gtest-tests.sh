#!/usr/bin/env bash
# Test runner adapter for fooyin's GoogleTest binaries, used by
# .circleci/test-suites.yml (CircleCI Smarter Testing).
#
#   gtest-tests.sh discover
#       Print one test atom (repo-relative test source file) per gtest binary
#       that exists in the build tree.
#
#   gtest-tests.sh run <junit-dir> <atom>...
#       Run the gtest binary for each atom and write one JUnit XML report per
#       binary into <junit-dir>.
set -uo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
cmake_lists="$repo_root/tests/CMakeLists.txt"
build_tests_dir="${FOOYIN_TEST_BINARY_DIR:-$repo_root/build/tests}"

target_map() {
    awk -f "$script_dir/gtest-targets.awk" "$cmake_lists"
}

usage() {
    echo "usage: $0 discover | run <junit-dir> <atom>..." >&2
    exit 2
}

[ "$#" -ge 1 ] || usage
command="$1"
shift

case "$command" in
discover)
    if [ ! -d "$build_tests_dir" ]; then
        exit 0
    fi
    target_map | while IFS=$'\t' read -r atom target; do
        if [ -x "$build_tests_dir/$target" ]; then
            printf '%s\n' "$atom"
        fi
    done
    ;;
run)
    [ "$#" -ge 1 ] || usage
    junit_dir="$1"
    shift
    mkdir -p "$junit_dir"
    junit_dir="$(cd "$junit_dir" && pwd)"

    if [ "$#" -eq 0 ]; then
        exit 0
    fi

    map="$(target_map)"
    status=0

    for atom in "$@"; do
        target="$(printf '%s\n' "$map" | awk -F '\t' -v atom="$atom" '$1 == atom { print $2; exit }')"
        if [ -z "$target" ]; then
            echo "Unknown test atom: $atom" >&2
            status=1
            continue
        fi
        if [ ! -x "$build_tests_dir/$target" ]; then
            echo "Test binary not built: $build_tests_dir/$target" >&2
            status=1
            continue
        fi

        xml="$junit_dir/$target.xml"
        # Run from build/tests, matching ci/tests.sh (ctest's working directory).
        (cd "$build_tests_dir" && "./$target" --gtest_output="xml:$xml") || status=$?

        if [ -f "$xml" ]; then
            # GoogleTest records compile-time paths (e.g. /home/circleci/project/
            # tests/foo/bar.cpp). Make them repo-relative so each test result
            # lines up with the test atom discovered above.
            sed -e 's#file="[^"]*/tests/#file="tests/#g' "$xml" > "$xml.tmp" && mv "$xml.tmp" "$xml"
        fi
    done

    exit "$status"
    ;;
*)
    usage
    ;;
esac
