#!/usr/bin/env bash
# Makes a new key to the deployed service, the only one it then takes, and
# writes the chart.json that gives the app it, without printing it:
# `./key.sh <holder> <service URL>`.
set -euo pipefail
cd "$(dirname "$0")"
umask 077

node -e '
  const [holder, url] = process.argv.slice(1);
  const key = require("node:crypto").randomBytes(32).toString("hex");
  require("node:fs").writeFileSync("chart.json", JSON.stringify({ url, key }) + "\n");
  process.stdout.write(JSON.stringify({ [holder]: key }));
' "$1" "$2" | wrangler secret put KEYS
