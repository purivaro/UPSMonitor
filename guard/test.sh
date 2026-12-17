#!/bin/sh
# ซ้อมไฟดับกับ UPS จำลองของ NUT ด้วย config ชุดเดียวกับที่ติดตั้งจริง
# ไม่แตะ UPS ไม่ปิด Mac: คำสั่งปิดเครื่องถูกแทนด้วยการจดบันทึก
set -u
. "$(dirname "$0")/lib.sh"
pgrep -qx upsmon && die "ระบบเฝ้าจริงทำงานอยู่ ทดสอบพร้อมกันไม่ได้"

dir="$(mktemp -d /tmp/upsguard.XXXXXX)"
log="$dir/events.log"; failed=0; pids=""
export NUT_CONFPATH="$dir" NUT_STATEPATH="$dir" UPS_GUARD_QUIET=1
render "$dir" "$dir" 34931 "echo SHUTDOWN >> $log" 4 8 "$log" 12
printf '[ups]\n  driver = dummy-ups\n  port = %s/ups.dev\n  mode = dummy-once\n  pollinterval = 1\n' "$dir" > "$dir/ups.conf"

status() { printf 'ups.status: %s\n' "$1" > "$dir/ups.dev"; }
start() {
  status "$1"; : > "$log"
  "$NUT/bin/dummy-ups" -a ups -F >"$dir/driver.log" 2>&1 & driver=$!
  sleep 1
  "$NUT/sbin/upsd" -F >"$dir/server.log" 2>&1 & pids="$driver $!"
  sleep 1
  "$NUT/sbin/upsmon" -F -p >"$dir/monitor.log" 2>&1 & pids="$pids $!"
  sleep 6
}
stop() { for pid in $pids; do kill "$pid" 2>/dev/null; done; wait 2>/dev/null; pids=""; sleep 1; }
trap stop EXIT
expect() { # expect <yes|no> <ข้อความใน log> <คำอธิบาย>
  if grep -q "$2" "$log"; then found=yes; else found=no; fi
  if [ $found = "$1" ]; then echo "✓ $3"; else echo "✗ $3"; failed=1; sed 's/^/    /' "$log"; fi
}

for part in $PARTS; do
  write_plist "$part" > "$dir/$part.plist"
  if plutil -lint -s "$dir/$part.plist"; then echo "✓ ไฟล์เริ่มเอง: $part"; else echo "✗ ไฟล์เริ่มเอง: $part"; failed=1; fi
done

start OL
"$NUT/bin/upsc" -c ups@127.0.0.1:34931 2>/dev/null >> "$log"
expect yes '127.0.0.1' "ตัวสั่งปิดเครื่องเชื่อมกับ UPS"
status OB; sleep 8; status OL; sleep 16
expect yes ' onbatt' "รู้ว่าไฟดับ"
expect yes ' online' "รู้ว่าไฟกลับมา"
expect no SHUTDOWN "ไฟกลับมาก่อนครบเวลา: ไม่ปิดเครื่อง"
status OB; sleep 24
expect yes ' warn' "เตือนก่อนปิด"
expect yes SHUTDOWN "ไฟดับครบเวลา: สั่งปิดเครื่อง"
stop
start OL; status "OB LB"; sleep 12
expect yes SHUTDOWN "แบตเตอรี่ต่ำ: สั่งปิดเครื่อง"
stop
start OL; kill "$driver"; sleep 8
expect no ' commbad' "ขาดการติดต่อสั้น ๆ: ยังไม่เตือน"
"$NUT/bin/dummy-ups" -a ups -F >>"$dir/driver.log" 2>&1 & driver=$!; pids="$pids $driver"
sleep 18
expect no ' comm' "ติดต่อกลับได้ก่อนครบเวลา: ไม่เตือนเลย"
kill "$driver"; sleep 34
expect yes ' commbad' "สาย USB หลุดตอนไฟปกติ: เตือน"
expect no SHUTDOWN "สาย USB หลุดตอนไฟปกติ: ไม่ปิดเครื่อง"
stop
start OB; sleep 20
expect yes SHUTDOWN "เปิดเครื่องตอนไฟยังดับอยู่: จับเวลาแล้วสั่งปิด"
stop
[ $failed -eq 0 ] && echo "ผ่านทั้งหมด" || echo "ไม่ผ่าน ดูรายละเอียดที่ $dir"
exit $failed
