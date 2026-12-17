#!/bin/sh
# upsmonitor-guard — upssched เรียกไฟล์นี้เมื่อมีเหตุการณ์ ($1)
echo "$(date '+%Y-%m-%d %H:%M:%S') $1" >> "@LOG@"

if [ -n "${UPS_GUARD_QUIET:-}" ]; then
  # test.sh ตั้งค่านี้ เพื่อไม่ให้ข้อความหลอกขึ้นจอ
  notify() { :; }
  alert() { :; }
else
  notify() { /usr/bin/osascript -e "display notification \"$1\" with title \"UPS\" sound name \"Glass\"" >/dev/null 2>&1 & }
  # กล่องข้อความบนจอ ปิดเองได้ ไม่หยุดการจับเวลา
  alert() { /usr/bin/osascript -e "display alert \"$1\" message \"$2\" as critical giving up after 50" >/dev/null 2>&1 & }
fi

case "$1" in
  onbatt)   notify "ไฟดับ กำลังใช้แบตเตอรี่ ถ้าไฟไม่กลับมา Mac จะปิดเองใน @WAIT@ วินาที" ;;
  warn)     alert "Mac กำลังจะปิดเพราะไฟดับ" "บันทึกงานตอนนี้ เครื่องจะปิดโดยไม่รอให้บันทึก ถ้าไฟกลับมาก่อน ระบบจะยกเลิกให้เอง" ;;
  online)   notify "ไฟกลับมาแล้ว ยกเลิกการปิดเครื่อง" ;;
  lowbatt)  notify "แบตเตอรี่ UPS ใกล้หมด กำลังปิด Mac" ;;
  commbad)  notify "ติดต่อ UPS ไม่ได้ ตรวจสาย USB" ;;
  commok)   notify "ติดต่อ UPS ได้แล้ว" ;;
  shutdown) "@NUT@/sbin/upsmon" -c fsd ;;
esac
