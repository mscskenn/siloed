#!/usr/bin/env bash
# Copies fixture photos from private/fixtures (git-ignored) into the spike app's
# private files dir on the phone: <dataDir>/files/fixtures/ (debug build only,
# because run-as needs a debuggable app).
#
# Usage: spike/tool/push_fixtures.sh <file-name> [<file-name> ...]
#   e.g. spike/tool/push_fixtures.sh 887050397_1881050676411802_6616437250798558644_n.jpg
# (File names are in test/fixtures/corners.json. f06 is the one the automated tests need.)
set -euo pipefail
export PATH="$PATH:/c/Users/Kenn/AppData/Local/Android/Sdk/platform-tools"
export MSYS_NO_PATHCONV=1   # keep Git Bash from rewriting /data/... paths

PKG=com.mscskenn.dockeeper.spike
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$HERE/../../private/fixtures"
TMP=/data/local/tmp/dk

[ "$#" -ge 1 ] || { echo "usage: $0 <file-name> [...]" >&2; exit 2; }
adb shell "mkdir -p $TMP"
for f in "$@"; do
  [ -f "$SRC/$f" ] || { echo "missing: $SRC/$f" >&2; exit 1; }
  adb push "$(cygpath -w "$SRC/$f")" "$TMP/$f"
  adb shell "run-as $PKG sh -c 'mkdir -p files/fixtures && cp $TMP/$f files/fixtures/$f'"
  adb shell rm -f "$TMP/$f"
  echo "pushed $f"
done
adb shell "run-as $PKG ls -l files/fixtures"
