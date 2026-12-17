#!/bin/sh
# ตรวจว่าระบบปิด Mac เมื่อไฟดับพร้อมทำงานไหม (อ่านอย่างเดียว)
. "$(dirname "$0")/lib.sh"
ok=0
check() { if [ "$1" -eq 0 ]; then echo "✓ $2"; else echo "✗ $2"; ok=1; fi; }

for part in $PARTS; do
  launchctl print "gui/$(id -u)/$LABEL.$part" 2>/dev/null | grep -q 'state = running'
  check $? "$part ทำงานอยู่"
done
ups="$("$NUT/bin/upsc" ups@127.0.0.1 ups.status 2>/dev/null)"; check $? "อ่าน UPS ได้ (สถานะ ${ups:-ไม่มี})"
"$NUT/bin/upsc" -c ups@127.0.0.1 2>/dev/null | grep -q '127.0.0.1'; check $? "ตัวสั่งปิดเครื่องเชื่อมกับ UPS แล้ว"
# shellcheck disable=SC2086
sudo -k -n -l $SHUTDOWN >/dev/null 2>&1; check $? "มีสิทธิ์ปิดเครื่อง"
wait="$(sed -n 's/^AT ONBATT \* START-TIMER shutdown //p' "$BREW/etc/nut/upssched.conf" 2>/dev/null)"
[ -z "$wait" ] || echo "  ไฟดับครบ $wait วินาที Mac จะปิด"
[ $ok -eq 0 ] && echo "พร้อมทำงาน" || echo "ยังไม่พร้อม ดูบันทึกที่ $LOGS"
exit $ok
