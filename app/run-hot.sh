#!/usr/bin/env bash
# flutter run, hot reloading on save instead of on `r`, and reattaching to the
# app still running on the phone when the link drops. Extra arguments go to
# flutter run and flutter attach.
#
# The phone is found over wireless debugging (mDNS, same Wi-Fi), or else at
# $CHARTTA_PHONE:5555, its Tailscale name or address, once `bin/phone tcpip`
# has opened that port.
set -euo pipefail
cd "$(dirname "$0")"

app_id=net.chreekat.chartta
pid_file=$(mktemp -u)
stamp=$(mktemp)
# The running app's process id and VM service URL, for reattaching; see its
# use in the loop below.
service_file=.dart_tool/run-hot-service
# flutter reloads on SIGUSR1 (restart on SIGUSR2); the pid file only exists while it listens.
watchexec --quiet --postpone --watch lib --exts dart -- \
  "kill -USR1 \"\$(cat '$pid_file' 2>/dev/null)\" 2>/dev/null || true" &
watcher=$!
trap 'kill "$watcher" 2>/dev/null; rm -f "$stamp"' EXIT

# Waits for the phone, reconnecting over wireless debugging or Tailscale, and
# makes it the device adb and flutter talk to.
await_device() {
  local serial
  until serial=$(adb devices | awk '$2 == "device" {print $1; exit}') && [ -n "$serial" ]; do
    adb connect "$(adb mdns services | awk '/_adb-tls-connect/ {print $3; exit}')" >/dev/null 2>&1 || true
    if [ -n "${CHARTTA_PHONE:-}" ]; then
      adb connect "$(tailscale ip -4 "$CHARTTA_PHONE" 2>/dev/null || echo "$CHARTTA_PHONE"):5555" >/dev/null 2>&1 || true
    fi
    sleep 2
  done
  export ANDROID_SERIAL=$serial
}

# Passes flutter's output through. Once flutter is ready: touches the edits
# saved while it started, which it misses, for the watcher to reload; and
# after a launch, records where the app's VM service listens.
forward() {
  local launched=$1
  while IFS= read -r line; do
    printf '%s\n' "$line"
    case $line in
      *'Flutter run key commands'*)
        find lib -name '*.dart' -newer "$stamp" -exec touch {} +
        if [ "$launched" = yes ]; then
          local url
          url=$(adb logcat -d | grep -o 'Dart VM service is listening on http://[^ ]*' | tail -1 | sed 's/.* on //')
          echo "$(adb shell pidof "$app_id") $url" >"$service_file"
        fi
        ;;
    esac
  done
}

while true; do
  await_device
  touch "$stamp"
  if pid=$(adb shell pidof "$app_id"); then
    # The phone's log forgets the VM service's URL in time, so attach by the
    # one recorded at launch, while it is the same process.
    known= url=
    read -r known url 2>/dev/null <"$service_file" || true
    if [ "${known:-}" = "$pid" ] && [ -n "${url:-}" ]; then
      flutter attach -d "$ANDROID_SERIAL" --app-id "$app_id" --debug-url "$url" --pid-file "$pid_file" "$@" | forward no || true
    else
      flutter attach -d "$ANDROID_SERIAL" --app-id "$app_id" --pid-file "$pid_file" "$@" | forward no || true
    fi
  else
    # No auth code in the VM service's URL, so the recorded one stays good;
    # it listens on the phone's loopback only, reached through adb.
    flutter run -d "$ANDROID_SERIAL" --disable-service-auth-codes --pid-file "$pid_file" "$@" | forward yes || true
  fi
  echo "run-hot: flutter exited; reconnecting"
  sleep 1
done
