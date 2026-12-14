#!/usr/bin/env bash
# Capture the fork's actual SwiftUI screens, with no account or external data.
set -euo pipefail

bundle_id="${1:?missing QA bundle ID}"
test "$bundle_id" = 'com.klanva.exteragram.screenshots'
out="$PWD/artifacts/extera-screenshots"
mkdir -p "$out"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

app='bazel-bin/Telegram/Swiftgram.app'
if [[ ! -d "$app" ]]; then
  ipa='bazel-bin/Telegram/Swiftgram.ipa'
  test -f "$ipa" || { echo "::error::Bazel did not produce a simulator app"; exit 1; }
  ditto -x -k "$ipa" "$tmp"
  app="$(find "$tmp/Payload" -maxdepth 1 -name '*.app' -type d -print -quit)"
fi
test -d "$app"
actual_id="$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")"
test "$actual_id" = "$bundle_id"

sim_data="$tmp/devices.json"
xcrun simctl list -j > "$sim_data"
selection="$(python3 - "$sim_data" <<'PY'
import json
import sys
with open(sys.argv[1]) as handle:
    info = json.load(handle)
runtimes = {r["identifier"]: r["version"] for r in info["runtimes"]
            if r.get("isAvailable") and r["version"].split(".")[0] == "26"}
choices = [(runtimes[rt], d["udid"]) for rt, devices in info["devices"].items()
           if rt in runtimes for d in devices
           if d.get("isAvailable") and d.get("name") == "iPhone 17 Pro"]
if not choices:
    sys.exit("No iPhone 17 Pro with an installed iOS 26 runtime")
choices.sort(key=lambda pair: (pair[0] == "26.4.1", tuple(map(int, pair[0].split(".")))), reverse=True)
version, udid = choices[0]
print(udid, version)
PY
)"
read -r udid version <<< "$selection"
echo "iPhone 17 Pro / iOS $version"
if [[ "$version" != '26.4.1' ]]; then
  echo "::notice::iOS 26.4.1 is not installed with this device; actual runtime: $version"
fi
xcrun simctl boot "$udid" 2>/dev/null || true
xcrun simctl bootstatus "$udid" -b
xcrun simctl status_bar "$udid" override --time '9:41' --dataNetwork wifi --wifiMode active --wifiBars 3 --batteryState unplugged --batteryLevel 100
xcrun simctl ui "$udid" appearance light
xcrun simctl install "$udid" "$app"
data="$(xcrun simctl get_app_container "$udid" "$bundle_id" data)"
marker="$data/tmp/extera-screenshot-ready"
printf 'Commit: %s\nDevice: iPhone 17 Pro\niOS: %s\nAccount: none\n' "${GITHUB_SHA:-local}" "$version" > "$out/capture.txt"

capture() {
  local section="$1" filename="$2" ready=0
  rm -f "$marker"
  xcrun simctl launch --terminate-running-process "$udid" "$bundle_id" --extera-screenshot "$section" -AppleLanguages '(ru)' -AppleLocale ru_RU
  for _ in {1..35}; do
    if [[ -f "$marker" && "$(cat "$marker")" == "$section" ]]; then ready=1; break; fi
    sleep 1
  done
  if [[ "$ready" != 1 ]]; then
    echo "::error::App did not render screenshot page $section"
    return 1
  fi
  sleep 2
  xcrun simctl io "$udid" screenshot "$out/$filename.png"
  test -s "$out/$filename.png"
  printf '%s: %s\n' "$filename" "$section" >> "$out/capture.txt"
}

# Expect a single transition to the feed, no double navigation, clipped
# controls or overlapping rows. The settled frame must match the PNG.
xcrun simctl io "$udid" recordVideo --codec=h264 --force "$out/feed.mp4" > "$tmp/video.log" 2>&1 &
rec=$!
for _ in {1..50}; do
  if grep -q 'Recording started' "$tmp/video.log"; then break; fi
  sleep 0.1
done
capture feed 04-extera-feed
kill -INT "$rec" || true
wait "$rec" || true
capture hub 05-extera-settings
capture appearance 07-extera-appearance-icons
capture plugins 08-extera-plugins
capture relay 09-extera-push-relay
capture general 10-fork-general-settings
capture inline 11-fork-inline-settings
capture chats 12-fork-chat-settings
xcrun simctl ui "$udid" appearance dark
xcrun simctl ui "$udid" content_size accessibility-large
capture feed 13-feed-dark-large
capture hub 14-settings-dark-large
capture appearance 15-appearance-dark-large
