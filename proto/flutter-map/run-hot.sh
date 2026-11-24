#!/usr/bin/env bash
# flutter run with the MML key compiled in, hot reloading on save instead of on `r`.
# Extra arguments go to flutter run.
set -euo pipefail
cd "$(dirname "$0")"

# The key file is git-ignored and personal; only the app binary ever sees it.
key_file=../../.maanmittauslaitos
[ -s "$key_file" ] || { echo "missing $key_file; see README.md" >&2; exit 1; }

pid_file=$(mktemp -u)
# flutter run reloads on SIGUSR1 (restart on SIGUSR2); the pid file only exists while it listens.
watchexec --quiet --postpone --watch lib --exts dart -- \
  "kill -USR1 \"\$(cat '$pid_file' 2>/dev/null)\" 2>/dev/null || true" &
watcher=$!
trap 'kill "$watcher" 2>/dev/null' EXIT

flutter run --pid-file "$pid_file" --dart-define=MML_API_KEY="$(cat "$key_file")" "$@"
