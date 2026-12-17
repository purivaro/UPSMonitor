# ใช้ร่วมกันใน install.sh, uninstall.sh, status.sh และ test.sh
GUARD="$(cd "$(dirname "$0")" && pwd)"
MARK="upsmonitor-guard"
CONF_FILES="ups.conf upsd.conf upsd.users upsmon.conf upssched.conf ups-event.sh"
PARTS="driver server monitor"
AGENTS="$HOME/Library/LaunchAgents"
LABEL="local.upsmonitor.guard"
LOGS="$HOME/Library/Logs/UPSMonitor"
SUDOERS="/etc/sudoers.d/upsmonitor-guard"
SHUTDOWN="/sbin/shutdown -h now"

BREW=/opt/homebrew
[ -d "$BREW/opt/nut" ] || BREW=/usr/local
NUT="$BREW/opt/nut"

die() { echo "หยุด: $*" >&2; exit 1; }

# render <โฟลเดอร์ปลายทาง> <state> <port> <คำสั่งปิดเครื่อง> <วินาทีที่เตือน> <วินาทีที่ปิด> <ไฟล์ log> <วินาทีที่ขาดการติดต่อ>
render() {
  password="$(openssl rand -hex 16)"
  for file in $CONF_FILES; do
    ( umask 077
      sed -e "s|@PASSWORD@|$password|g" -e "s|@CONF@|$1|g" -e "s|@STATE@|$2|g" -e "s|@PORT@|$3|g" \
          -e "s|@SHUTDOWN@|$4|g" -e "s|@WARN@|$5|g" -e "s|@WAIT@|$6|g" -e "s|@LOG@|$7|g" -e "s|@LOST@|$8|g" -e "s|@NUT@|$NUT|g" \
          "$GUARD/conf/$file" > "$1/$file" )
  done
  chmod 700 "$1/ups-event.sh"
}

# write_plist <driver|server|monitor> — ไฟล์ LaunchAgent ออกทาง stdout
write_plist() {
  case $1 in
    driver)  args="$NUT/bin/nutdrv_qx|-a|ups|-F" ;;
    server)  args="$NUT/sbin/upsd|-F" ;;
    monitor) args="$NUT/sbin/upsmon|-F|-p" ;;
  esac
  cat <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key><string>$LABEL.$1</string>
	<key>ProgramArguments</key>
	<array>
$(echo "$args" | tr '|' '\n' | sed 's|.*|		<string>&</string>|')
	</array>
	<key>RunAtLoad</key><true/>
	<key>KeepAlive</key><true/>
	<key>ThrottleInterval</key><integer>15</integer>
	<key>StandardOutPath</key><string>$LOGS/$1.log</string>
	<key>StandardErrorPath</key><string>$LOGS/$1.log</string>
</dict>
</plist>
PLIST
}
