#!/bin/sh
# ถอนระบบปิด Mac เมื่อไฟดับออกทั้งหมด (NUT และแอป UPSMonitor ยังอยู่)
set -eu
. "$(dirname "$0")/lib.sh"

for part in $PARTS; do
  launchctl bootout "gui/$(id -u)/$LABEL.$part" 2>/dev/null || true
  rm -f "$AGENTS/$LABEL.$part.plist"
done
for file in $CONF_FILES; do
  target="$BREW/etc/nut/$file"
  if [ -e "$target" ] && grep -q "$MARK" "$target"; then rm -f "$target"; fi
done
echo "ใส่รหัสผ่าน Mac เพื่อลบสิทธิ์ปิดเครื่อง ($SUDOERS)"
sudo rm -f "$SUDOERS"
echo "ถอนออกแล้ว บันทึกเหตุการณ์ยังอยู่ที่ $LOGS"
