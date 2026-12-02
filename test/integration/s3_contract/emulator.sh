#!/usr/bin/env bash
set -euo pipefail

workspace=$(mktemp -d)
aws-emulator --port 0 --telemetry off --idle-timeout 180 > "${workspace}/emulator.log" 2>&1 &
emulator_pid=$!
cleanup() {
  kill "$emulator_pid" 2>/dev/null || true
  wait "$emulator_pid" 2>/dev/null || true
  rm -rf "$workspace"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

info=
for ((attempt = 0; attempt < 60; attempt++)); do
  info=$(jq -Rc 'fromjson? | (.fields // .) | select(.message == "emulator server information")' "${workspace}/emulator.log")
  [[ -z "$info" ]] || break
  kill -0 "$emulator_pid" 2>/dev/null || break
  sleep 1
done
if [[ -z "$info" ]]; then
  cat "${workspace}/emulator.log" >&2
  exit 1
fi

S3_EMULATOR_ENDPOINT=$(jq -er .endpoint_url <<< "$info")
S3_EMULATOR_CA=$(jq -er .ca_file <<< "$info")
S3_EMULATOR_CREDENTIALS="$(dirname "$S3_EMULATOR_CA")/emulator_credentials"
export S3_EMULATOR_ENDPOINT S3_EMULATOR_CA S3_EMULATOR_CREDENTIALS
curl --fail --silent --show-error --cacert "$S3_EMULATOR_CA" "${S3_EMULATOR_ENDPOINT}/__admin/health" >/dev/null
chef exec ruby test/integration/s3_contract/run.rb emulator
