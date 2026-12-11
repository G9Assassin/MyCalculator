#!/bin/bash
set -euo pipefail
DEVICE_ID="$1"
APP_PATH="$2"
mkdir -p screenshots
xcrun simctl install "$DEVICE_ID" "$APP_PATH"
xcrun simctl status_bar "$DEVICE_ID" override --time 9:41 --dataNetwork wifi --wifiMode active --wifiBars 3 --batteryState charged --batteryLevel 100
for tab in home catalog profiles tools; do
  xcrun simctl terminate "$DEVICE_ID" com.personal.fieldatlas.reference 2>/dev/null || true
  xcrun simctl launch "$DEVICE_ID" com.personal.fieldatlas.reference --snapshot --tab "$tab"
  sleep 3
  xcrun simctl io "$DEVICE_ID" screenshot "screenshots/$tab.png"
done
