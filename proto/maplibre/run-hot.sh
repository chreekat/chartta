#!/usr/bin/env bash
# flutter run with the MML key for online mode, hot reloading on save instead
# of on `r`. Extra arguments go to flutter run. The key file is git-ignored and
# never copied anywhere; it reaches the app only as a compile-time define.
set -euo pipefail
cd "$(dirname "$0")"

pid_file=$(mktemp -u)
# flutter run reloads on SIGUSR1 (restart on SIGUSR2); the pid file only exists while it listens.
watchexec --quiet --postpone --watch lib --exts dart -- \
  "kill -USR1 \"\$(cat '$pid_file' 2>/dev/null)\" 2>/dev/null || true" &
watcher=$!
trap 'kill "$watcher" 2>/dev/null' EXIT

flutter run --pid-file "$pid_file" \
  --dart-define=MML_API_KEY="$(cat ../../.maanmittauslaitos)" "$@"
