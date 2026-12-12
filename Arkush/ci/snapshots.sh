#!/bin/bash
set -euo pipefail
DEVICE_ID="$1"
APP_PATH="$2"
mkdir -p screenshots validation-pdfs validation-images
xcrun simctl install "$DEVICE_ID" "$APP_PATH"
xcrun simctl status_bar "$DEVICE_ID" override --time 9:41 --dataNetwork wifi --wifiMode active --wifiBars 3 --batteryState charged --batteryLevel 100
# Allow first-boot system banners to clear before capturing previews.
sleep 12
APP_DATA=$(xcrun simctl get_app_container "$DEVICE_ID" com.personal.arkush.scanner data)
READY_FILE="$APP_DATA/Documents/SnapshotReady"
for screen in home card pdf document booklet booklet-pdf adjustments saved-edit batch export ocr privacy camera order paper; do
  xcrun simctl terminate "$DEVICE_ID" com.personal.arkush.scanner 2>/dev/null || true
  rm -f "$READY_FILE"
  xcrun simctl launch "$DEVICE_ID" com.personal.arkush.scanner --snapshot --screen "$screen"
  ready=false
  for attempt in $(seq 1 90); do
    if [ -f "$READY_FILE" ] && [ "$(cat "$READY_FILE")" = "$screen" ]; then ready=true; break; fi
    sleep 2
  done
  if [ "$ready" != true ]; then echo "Snapshot screen did not become ready: $screen"; exit 1; fi
  sleep 2
  xcrun simctl io "$DEVICE_ID" screenshot "screenshots/$screen.png"
done
cp "$APP_DATA"/Documents/Validation/*.pdf validation-pdfs/
cp "$APP_DATA"/Documents/Validation12/*.pdf validation-pdfs/
cp "$APP_DATA"/Documents/Validation12/*.json validation-pdfs/
cp "$APP_DATA"/Documents/Validation13/*.pdf validation-pdfs/
cp "$APP_DATA"/Documents/Validation13/*.png validation-images/
cp "$APP_DATA"/Documents/ValidationImages/*.png validation-images/
