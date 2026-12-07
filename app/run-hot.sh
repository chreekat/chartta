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
# Exists once flutter is ready; see attach_watchdog.
ready=$(mktemp -u)
# Where the debug build notes its VM service address; see lib/dev/service_note.dart.
service_note=/sdcard/Android/data/$app_id/files/vm-service
# The app process flutter last loaded code into; see its use in the loop below.
loaded_pid_file=.dart_tool/run-hot-loaded-pid
# flutter reloads on SIGUSR1 (restart on SIGUSR2); the pid file only exists while it listens.
watchexec --quiet --postpone --watch lib --exts dart -- \
  "kill -USR1 \"\$(cat '$pid_file' 2>/dev/null)\" 2>/dev/null || true" &
watcher=$!
trap 'kill "$watcher" 2>/dev/null; rm -f "$stamp" "$ready"' EXIT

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

# Passes flutter's output through. Flutter misses edits saved while it
# starts, so once it is ready, touch them for the watcher to reload.
forward() {
  while IFS= read -r line; do
    printf '%s\n' "$line"
    case $line in
      *'Flutter run key commands'*)
        touch "$ready"
        find lib -name '*.dart' -newer "$stamp" -exec touch {} +
        adb shell "pidof $app_id" | tr -d '\r' >"$loaded_pid_file" || true
        ;;
    esac
  done
}

# Gives flutter attach a minute to reach the app, as flutter itself retries
# forever; else drops the adb link it went by, so the next round picks
# another, and kills flutter with SIGKILL, which leaves the app running.
attach_watchdog() {
  local flutter
  sleep 60
  [ -e "$ready" ] && return
  flutter=$(pgrep -f -- "--pid-file $pid_file") || return
  echo "run-hot: no answer from the app over $ANDROID_SERIAL; dropping that link"
  adb disconnect "$ANDROID_SERIAL" >/dev/null 2>&1 || true
  for p in $flutter; do pkill -9 -P "$p" || true; done
  kill -9 $flutter 2>/dev/null || true
}

while true; do
  await_device
  touch "$stamp"
  rm -f "$ready"
  # A failed adb command is a lost link, not a stopped app: try again.
  if ! pid=$(adb shell "pidof $app_id || true" | tr -d '\r'); then
    sleep 1
    continue
  fi
  # A process flutter did not load is the installed build, relaunched by
  # Android after closing the app: older than the code, so reinstall.
  if [ -n "$pid" ] && [ "$pid" = "$(cat "$loaded_pid_file" 2>/dev/null)" ]; then
    # Attach by the address the running app noted itself; flutter's own
    # search reads the phone's log, which forgets it.
    url=$(adb shell "cat $service_note 2>/dev/null" || true)
    attach_watchdog &
    watchdog=$!
    flutter attach -d "$ANDROID_SERIAL" --no-dds --app-id "$app_id" ${url:+--debug-url "$url"} --pid-file "$pid_file" "$@" | forward || true
    kill "$watchdog" 2>/dev/null || true
  else
    if [ -n "$pid" ]; then
      echo "run-hot: the app is a process flutter did not load; reinstalling"
    fi
    # No development service: with one attached, the app would note the
    # service's address on the laptop instead of its own, and one left
    # behind by a dropped flutter blocks the next attach.
    flutter run -d "$ANDROID_SERIAL" --no-dds --pid-file "$pid_file" "$@" | forward || true
  fi
  echo "run-hot: flutter exited; reconnecting"
  sleep 1
done
