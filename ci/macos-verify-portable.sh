#!/bin/bash
# Verify that a packaged fooyin.app does not depend on Homebrew or build-tree paths.
set -euo pipefail

APP="${1:?usage: macos-verify-portable.sh /path/to/fooyin.app}"
APP="$(cd "$(dirname "${APP}")" && pwd)/$(basename "${APP}")"

if [ ! -d "${APP}" ]; then
  echo "error: app bundle not found at ${APP}" >&2
  exit 1
fi

fail=0

while IFS= read -r -d '' binary; do
  if ! file -b "${binary}" | grep -q 'Mach-O'; then
    continue
  fi

  own_id=""
  if own_id_dump=$(otool -D "${binary}" 2>/dev/null); then
    own_id=$(printf '%s\n' "${own_id_dump}" | tail -n +2 | head -n 1)
  fi

  while IFS= read -r line; do
    dependency=$(awk '{print $1}' <<<"${line}")
    # otool -L lists a dylib/framework's own LC_ID_DYLIB first; that is not a
    # dependency on an external file.
    if [ -n "${own_id}" ] && [ "${dependency}" = "${own_id}" ]; then
      continue
    fi
    case "${dependency}" in
      /System/*|/usr/lib/*|/Library/Apple/*|@rpath/*|@loader_path/*|@executable_path/*)
        ;;
      *)
        echo "error: unbundled dependency: ${binary#${APP}/} -> ${dependency}" >&2
        fail=1
        ;;
    esac
  done < <(otool -L "${binary}" | tail -n +2)

  while IFS= read -r rpath; do
    case "${rpath}" in
      @executable_path/*|@loader_path/*|@rpath/*|/usr/lib/swift/*)
        ;;
      *)
        echo "error: non-portable rpath: ${binary#${APP}/} -> ${rpath}" >&2
        fail=1
        ;;
    esac
  done < <(otool -l "${binary}" | awk '/cmd LC_RPATH/ { in_rpath=1 } in_rpath && / path / { print $2; in_rpath=0 }')
done < <(find "${APP}" -type f -print0)

if ! find "${APP}/Contents/PlugIns" -maxdepth 1 -type f -name '*cdda*' | grep -q .; then
  echo "error: Audio CD plugin (cdda) is missing from Contents/PlugIns" >&2
  fail=1
fi

for lib in libcdio libcdio_cdda libcdio_paranoia; do
  if ! find "${APP}/Contents/Frameworks" -maxdepth 1 -type f -name "${lib}*.dylib" | grep -q .; then
    echo "error: bundled ${lib} library is missing from Contents/Frameworks" >&2
    fail=1
  fi
done

if ! find "${APP}/Contents/PlugIns" -type f -path '*sqldrivers*' -name '*qsqlite*' | grep -q .; then
  echo "error: Qt SQLite driver plugin is missing from the bundle" >&2
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi

if ! codesign --verify --deep --strict --verbose=2 "${APP}" >/dev/null 2>&1; then
  echo "error: app bundle code signature verification failed" >&2
  codesign --verify --deep --strict --verbose=2 "${APP}" >&2 || true
  exit 1
fi

echo "portable bundle verified: ${APP}"
echo "  plugin: $(find "${APP}/Contents/PlugIns" -maxdepth 1 -type f -name '*cdda*' -exec basename {} \; | paste -sd, -)"
echo "  bundled CD libraries: $(find "${APP}/Contents/Frameworks" -maxdepth 1 -type f -name 'libcdio*.dylib' -exec basename {} \; | sort | paste -sd, -)"
echo "  frameworks/dylibs: $(find "${APP}/Contents/Frameworks" -maxdepth 1 -type d -name '*.framework' | wc -l | tr -d ' ') frameworks, $(find "${APP}/Contents/Frameworks" -maxdepth 1 -type f -name '*.dylib' | wc -l | tr -d ' ') dylibs"
