#!/bin/bash
set -euo pipefail
DEVICE_ID="$1"
APP_PATH="$2"
mkdir -p screenshots validation-pdfs validation-images
xcrun simctl install "$DEVICE_ID" "$APP_PATH"
xcrun simctl status_bar "$DEVICE_ID" override --time 9:41 --dataNetwork wifi --wifiMode active --wifiBars 3 --batteryState charged --batteryLevel 100
# Allow first-boot system banners to clear before capturing previews.
sleep 12
for screen in home card pdf document booklet booklet-pdf adjustments home booklet; do
  xcrun simctl terminate "$DEVICE_ID" com.personal.arkush.scanner 2>/dev/null || true
  xcrun simctl launch "$DEVICE_ID" com.personal.arkush.scanner --snapshot --screen "$screen"
  sleep 6
  xcrun simctl io "$DEVICE_ID" screenshot "screenshots/$screen.png"
done
APP_DATA=$(xcrun simctl get_app_container "$DEVICE_ID" com.personal.arkush.scanner data)
cp "$APP_DATA"/Documents/Validation/*.pdf validation-pdfs/
cp "$APP_DATA"/Documents/ValidationImages/*.png validation-images/
