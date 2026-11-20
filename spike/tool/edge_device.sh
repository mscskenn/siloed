#!/usr/bin/env bash
# Task 1C helper: moves the edge-model inputs to the phone and the results back.
# Everything goes the R9 way: adb push to /data/local/tmp, `run-as` copy into the
# spike app's private files dir, then the /data/local/tmp copy is deleted.
# Nothing here ever touches spike assets or git: sources and targets are under
# private/ (git-ignored).
#
#   spike/tool/edge_device.sh check      # adb device, airplane mode, Wi-Fi (read only)
#   spike/tool/edge_device.sh push       # models (.tflite + .onnx) + 21 fixtures + 2 ID screenshots
#   spike/tool/edge_device.sh push-u2netp      # round 2: u2netp.onnx + the 2 ID screenshots only
#   spike/tool/edge_device.sh push-docaligner  # round 3: DocAligner .onnx + the 2 ID screenshots only
#   spike/tool/edge_device.sh pull       # files/edge_results/*.json (+ u2netp_masks/, docaligner_heatmaps/) -> private/edge_results/
#   spike/tool/edge_device.sh clean-ids  # delete the ID screenshots from the phone
#   spike/tool/edge_device.sh list       # list what is in the app's files dir
set -euo pipefail
export PATH="$PATH:/c/Users/Kenn/AppData/Local/Android/Sdk/platform-tools"
export MSYS_NO_PATHCONV=1   # keep Git Bash from rewriting /data/... paths

PKG=com.mscskenn.dockeeper.spike
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PRIV="$HERE/../../private"
TMP=/data/local/tmp/dk

push_dir() { # <local dir> <glob> <app subdir>
  local src="$1" glob="$2" sub="$3"
  adb shell "mkdir -p $TMP"
  adb shell "run-as $PKG mkdir -p files/$sub"
  for p in "$src"/$glob; do
    local f; f="$(basename "$p")"
    adb push "$(cygpath -w "$p")" "$TMP/$f" >/dev/null
    adb shell "run-as $PKG sh -c 'cp $TMP/$f files/$sub/$f'"
    adb shell rm -f "$TMP/$f"
    echo "pushed $sub/$f"
  done
}

case "${1:-}" in
  check)
    adb devices
    echo "airplane_mode_on=$(adb shell settings get global airplane_mode_on)"
    adb shell dumpsys wifi | grep -m1 "Wi-Fi is" || true
    ;;
  push)
    push_dir "$PRIV/models_download" "*.tflite" models
    push_dir "$PRIV/models_download/u2netp" "*.onnx" models
    push_dir "$PRIV/models_download/docaligner" "*.onnx" models
    push_dir "$PRIV/fixtures" "*.jpg" fixtures
    push_dir "$PRIV/ids" "*.jpg" ids
    adb shell "ls $TMP" || true
    ;;
  push-u2netp)
    push_dir "$PRIV/models_download/u2netp" "*.onnx" models
    push_dir "$PRIV/ids" "*.jpg" ids
    adb shell "ls $TMP" || true
    ;;
  push-docaligner)
    push_dir "$PRIV/models_download/docaligner" "*.onnx" models
    push_dir "$PRIV/ids" "*.jpg" ids
    adb shell "ls $TMP" || true
    ;;
  pull)
    mkdir -p "$PRIV/edge_results"
    for f in $(adb shell "run-as $PKG ls files/edge_results" | tr -d '\r' | grep '\.json$'); do
      adb exec-out "run-as $PKG cat files/edge_results/$f" > "$PRIV/edge_results/$f"
      echo "pulled $f ($(wc -c < "$PRIV/edge_results/$f") bytes)"
    done
    for sub in u2netp_masks docaligner_heatmaps; do
      if adb shell "run-as $PKG ls files/edge_results/$sub" >/dev/null 2>&1; then
        mkdir -p "$PRIV/edge_results/$sub"
        n=0
        for f in $(adb shell "run-as $PKG ls files/edge_results/$sub" | tr -d '\r'); do
          adb exec-out "run-as $PKG cat files/edge_results/$sub/$f" > "$PRIV/edge_results/$sub/$f"
          n=$((n+1))
        done
        echo "pulled $n files from $sub"
      fi
    done
    ;;
  clean-ids)
    adb shell "run-as $PKG rm -rf files/ids"
    adb shell "run-as $PKG ls files" ;;
  list)
    adb shell "run-as $PKG ls -lR files" ;;
  *) echo "usage: $0 check|push|push-u2netp|push-docaligner|pull|clean-ids|list" >&2; exit 2 ;;
esac
