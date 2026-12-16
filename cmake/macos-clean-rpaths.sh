#!/bin/bash
# Remove LC_RPATH entries from Mach-O files in a macOS app bundle that point
# outside the bundle (e.g. Homebrew Cellar paths). Run before ad-hoc signing.
set -euo pipefail

APP="${1:?usage: macos-clean-rpaths.sh /path/to/fooyin.app}"

while IFS= read -r -d '' binary; do
  if ! file -b "${binary}" | grep -q 'Mach-O'; then
    continue
  fi

  while IFS= read -r rpath; do
    case "${rpath}" in
      @executable_path/*|@loader_path/*|@rpath/*|/usr/lib/swift/*)
        ;;
      *)
        install_name_tool -delete_rpath "${rpath}" "${binary}" 2>/dev/null || true
        ;;
    esac
  done < <(otool -l "${binary}" | awk '/cmd LC_RPATH/ { in_rpath=1 } in_rpath && / path / { print $2; in_rpath=0 }')
done < <(find "${APP}" -type f -print0)
