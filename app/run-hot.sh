#!/usr/bin/env bash
# flutter run, hot reloading on save instead of on `r`, and reattaching to the
# app still running on the phone when the link drops. Extra arguments go to
# flutter run and flutter attach.
set -euo pipefail
cd "$(dirname "$0")"

app_id=net.chreekat.chartta
pid_file=$(mktemp -u)
stamp=$(mktemp)
# flutter reloads on SIGUSR1 (restart on SIGUSR2); the pid file only exists while it listens.
watchexec --quiet --postpone --watch lib --exts dart -- \
  "kill -USR1 \"\$(cat '$pid_file' 2>/dev/null)\" 2>/dev/null || true" &
watcher=$!
trap 'kill "$watcher" 2>/dev/null; rm -f "$stamp"' EXIT

# Waits for the phone, reconnecting over wireless adb.
await_device() {
  until adb devices | grep -q 'device$'; do
    adb connect "$(adb mdns services | awk '/_adb-tls-connect/ {print $3; exit}')" >/dev/null 2>&1 || true
    sleep 2
  done
}

# Passes flutter's output through. Flutter misses edits saved while it starts,
# so once it is ready, touch them for the watcher to reload.
forward() {
  while IFS= read -r line; do
    printf '%s\n' "$line"
    case $line in
      *'Flutter run key commands'*) find lib -name '*.dart' -newer "$stamp" -exec touch {} + ;;
    esac
  done
}

while true; do
  await_device
  touch "$stamp"
  if adb shell pidof "$app_id" >/dev/null; then
    flutter attach --app-id "$app_id" --pid-file "$pid_file" "$@" | forward || true
  else
    flutter run --pid-file "$pid_file" "$@" | forward || true
  fi
  echo "run-hot: flutter exited; reconnecting"
  sleep 1
done
