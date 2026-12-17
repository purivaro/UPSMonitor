#!/bin/sh
# สร้าง UPSMonitor.app ไว้ในโฟลเดอร์ build ของโปรเจกต์นี้ (ไม่ติดตั้งอะไรลงเครื่อง)
set -eu
cd "$(dirname "$0")"

swift build -c release --product UPSMonitor
binary="$(swift build -c release --show-bin-path)/UPSMonitor"

# ประกอบและเซ็นในโฟลเดอร์ชั่วคราวให้เสร็จก่อน แล้วจึงแทนที่ตัวเดิม
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
app="$work/UPSMonitor.app"
mkdir -p "$app/Contents/MacOS"
cp "$binary" "$app/Contents/MacOS/UPSMonitor"
cp Info.plist "$app/Contents/Info.plist"
codesign --force --sign - "$app"

mkdir -p build
rm -rf build/UPSMonitor.app
cp -R "$app" build/UPSMonitor.app
echo "เสร็จแล้ว: $(pwd)/build/UPSMonitor.app"
