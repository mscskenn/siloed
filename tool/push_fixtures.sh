#!/usr/bin/env bash
# Copies the fixture photos named in test/fixtures/corners.json, plus corners.json,
# from private/fixtures (git-ignored) into the app's private files dir on the phone:
# <dataDir>/files/fixtures/ (debug build only, because run-as needs a debuggable app).
# Used by integration_test/edge_detector_device_test.dart.
#
# Usage: tool/push_fixtures.sh        (phone connected, debug build installed)
set -euo pipefail
export PATH="$PATH:${ANDROID_HOME:-/c/Users/Kenn/AppData/Local/Android/Sdk}/platform-tools"
export MSYS_NO_PATHCONV=1   # keep Git Bash from rewriting /data/... paths

PKG=com.mscskenn.dockeeper
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$HERE/../private/fixtures"
CORNERS="$HERE/../test/fixtures/corners.json"
TMP=/data/local/tmp/dk

[ -f "$CORNERS" ] || { echo "missing: $CORNERS" >&2; exit 1; }
adb shell "mkdir -p $TMP" </dev/null

push() { # <local path> <name on the phone>
  adb push "$(cygpath -w "$1")" "$TMP/$2" </dev/null
  adb shell "run-as $PKG sh -c 'mkdir -p files/fixtures && cp $TMP/$2 files/fixtures/$2'" </dev/null
  adb shell rm -f "$TMP/$2" </dev/null
  echo "pushed $2"
}

push "$CORNERS" corners.json
# every "file": "..." value in corners.json
grep -o '"file": *"[^"]*"' "$CORNERS" | sed 's/.*: *"\(.*\)"/\1/' | while read -r f; do
  [ -f "$SRC/$f" ] || { echo "missing: $SRC/$f" >&2; exit 1; }
  push "$SRC/$f" "$f"
done
adb shell "run-as $PKG ls -l files/fixtures"
