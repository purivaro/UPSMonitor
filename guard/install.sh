#!/bin/sh
# ติดตั้งระบบปิด Mac เมื่อไฟดับนาน · ใช้: ./guard/install.sh [วินาที]  (ค่าเริ่มต้น 180)
set -eu
. "$(dirname "$0")/lib.sh"

wait="${1:-180}"
case "$wait" in *[!0-9]*|"") die "เวลาต้องเป็นจำนวนวินาที เช่น 180" ;; esac
[ "$wait" -ge 120 ] || die "ตั้งเวลาอย่างน้อย 120 วินาที"
[ "$(id -u)" -ne 0 ] || die "รันด้วยผู้ใช้ปกติ ไม่ต้องใส่ sudo นำหน้า"
[ -x "$NUT/bin/nutdrv_qx" ] && [ -x "$NUT/sbin/upsmon" ] || die "ไม่พบ NUT ของ Homebrew"

conf="$BREW/etc/nut"
state="$BREW/var/state/ups"
for file in $CONF_FILES; do
  if [ -e "$conf/$file" ] && ! grep -q "$MARK" "$conf/$file"; then
    die "มี $conf/$file อยู่แล้วและไม่ใช่ของชุดนี้ จึงไม่เขียนทับ"
  fi
done

echo "1/4 ขอสิทธิ์ปิดเครื่อง (ใส่รหัสผ่าน Mac) เฉพาะคำสั่ง: $SHUTDOWN"
rule="$(mktemp)"
printf '# %s\n%s ALL=(root) NOPASSWD: %s\n' "$MARK" "$(id -un)" "$SHUTDOWN" > "$rule"
/usr/sbin/visudo -cqf "$rule" || die "ไฟล์สิทธิ์ไม่ถูกต้อง ยังไม่ได้เปลี่ยนอะไร"
sudo install -o root -g wheel -m 0440 "$rule" "$SUDOERS"
# -k = ไม่ใช้รหัสผ่านที่เพิ่งใส่ไป ตรวจว่าผ่านได้ด้วยกติกานี้จริง · -l = ถามสิทธิ์อย่างเดียว ไม่ปิดเครื่อง
# shellcheck disable=SC2086
sudo -k -n -l $SHUTDOWN >/dev/null || die "สิทธิ์ปิดเครื่องยังใช้ไม่ได้ รัน ./guard/uninstall.sh เพื่อถอนออก"

echo "2/4 เขียน config ที่ $conf"
mkdir -p "$LOGS" "$AGENTS" "$state"
render "$conf" "$state" 3493 "/usr/bin/sudo -n $SHUTDOWN" "$((wait - 60))" "$wait" "$LOGS/events.log" 30

echo "3/4 ตั้งให้เริ่มเองเมื่อล็อกอิน"
for part in $PARTS; do
  plist="$AGENTS/$LABEL.$part.plist"
  write_plist "$part" > "$plist"
  plutil -lint -s "$plist"
  launchctl bootout "gui/$(id -u)/$LABEL.$part" 2>/dev/null || true
done
sleep 2
for part in $PARTS; do launchctl bootstrap "gui/$(id -u)" "$AGENTS/$LABEL.$part.plist"; done

echo "4/4 รออ่าน UPS ครั้งแรก"
i=0
until "$NUT/bin/upsc" ups@127.0.0.1 ups.status >/dev/null 2>&1; do
  i=$((i + 1)); [ $i -le 45 ] || break; sleep 1
done
sleep 6
exec "$GUARD/status.sh"
