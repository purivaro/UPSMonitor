# UPSMonitor

A small, read-only macOS app that shows the status of a USB UPS, using the `nutdrv_qx` driver from
[Network UPS Tools](https://networkupstools.org). The interface is in Thai. [ภาษาไทยอยู่ด้านล่าง](#ภาษาไทย)

<img src="screenshots/live.png" width="440" alt="UPSMonitor showing mains power, voltages, load and battery voltage">

**Requirements:** macOS 14+, Xcode, and NUT from Homebrew (`brew install nut`).

```sh
git clone https://github.com/purivaro/UPSMonitor.git
cd UPSMonitor
./build-app.sh
open build/UPSMonitor.app
```

It reads once at launch (about 7 seconds) and again when you press refresh (รีเฟรช) or ⌘R. It does not poll.

**Supported hardware:** tested with one UPS only, USB ID `0001:0000`, protocol `INNOVATAE 0.01`.
For another UPS that `nutdrv_qx` supports, change `vendorid` and `productid` in
`Sources/UPSCore/UPSReader.swift` (and the test that pins them).

**Read the numbers with care:** battery charge is the driver's estimate from a guessed voltage range,
not measured capacity, so it is marked "≈". Runtime shows as "no data" when the UPS does not report it.

**What the app does not do:** it sends no test or shutdown commands, creates no services or NUT config,
and will not warn you or shut down your Mac in a power cut. The optional guard below does that.

### Optional: shut the Mac down in a long power cut

`guard/` sets up NUT to watch the UPS all the time and shut down **the Mac** (never the UPS) after 180 seconds
on battery, or at once if the UPS reports low battery. If mains power returns first, the shutdown is cancelled.

```sh
./guard/test.sh           # rehearsal with a simulated UPS, nothing is shut down
./guard/install.sh 180    # seconds on battery; asks for your Mac password
./guard/status.sh
./guard/uninstall.sh
```

It adds three LaunchAgents, NUT config in Homebrew's `etc/nut`, and one sudo rule that allows only
`/sbin/shutdown -h now` without a password. It runs while you are logged in. The shutdown does not wait for
unsaved work, and if mains returns after the Mac is off you may need to press the power button.
While the guard runs, the app reads through it, because only one program can use the UPS over USB.

Tests: `swift test` uses simulated data. `UPS_LIVE_TEST=1 swift test` also reads the real UPS.

License: [MIT](LICENSE)

---

## ภาษาไทย

แอป macOS สำหรับดูสถานะ UPS อย่างเดียว อ่านผ่าน `nutdrv_qx` ของ NUT ที่ติดตั้งด้วย Homebrew
ต้องใช้ macOS 14 ขึ้นไป และ Xcode สำหรับ build

### ใช้งาน

```sh
./build-app.sh
open build/UPSMonitor.app
```

- เปิดแอปแล้วอ่านให้หนึ่งครั้ง ใช้เวลาราว 7 วินาที
- ค่าไม่อัปเดตเอง กด **รีเฟรช** หรือ ⌘R เพื่ออ่านใหม่
- ถ้าอ่านไม่ได้ แอปจะบอกสาเหตุ และทำค่าเก่าให้จางพร้อมบอกว่าเป็นค่าเก่า

### ค่าที่ไม่ควรเชื่อเป็นตัวเลขจริง

- **ประจุ ≈ %** — driver คำนวณจากช่วงแรงดันที่เดาเอง (20.8–26.0 V) ไม่ใช่ความจุที่วัดจริง
  แรงดันตอนต่อไฟบ้านอยู่ราว 27.5 V ซึ่งเกินขอบบน จึงขึ้น 100% ค้างไว้
- **เวลาสำรอง** — UPS นี้ไม่ให้ค่ามา แอปจึงแสดง "ไม่มีข้อมูล"
- `INNOVATAE 0.01` คือชื่อโปรโตคอลที่ driver ตรวจพบ ไม่ใช่รุ่นของ UPS

### ขอบเขต

แอปรันแค่สองคำสั่ง อาร์กิวเมนต์ตายตัวใน `Sources/UPSCore/UPSReader.swift`
ถามระบบเฝ้าก่อน ถ้าไม่มีระบบเฝ้าจึงอ่าน UPS ตรง:

```sh
upsc ups@127.0.0.1
NUT_STATEPATH=/tmp nutdrv_qx -s ups -x port=auto -x vendorid=0001 -x productid=0000 -d 1
```

ตัวแอปไม่มีคำสั่ง test/shutdown ไม่สร้าง service หรือไฟล์ config และไม่เตือนหรือปิด Mac ให้เมื่อไฟดับ
ถ้าต้องการ ให้ติดตั้งระบบเฝ้าด้านล่างเพิ่ม

### ปิด Mac เองเมื่อไฟดับนาน (ไม่บังคับ)

```sh
./guard/test.sh           # ซ้อมกับ UPS จำลอง ไม่ปิดเครื่องจริง
./guard/install.sh 180    # ไฟดับครบกี่วินาทีจึงปิด · ต้องใส่รหัสผ่าน Mac
./guard/status.sh         # ดูว่าพร้อมทำงานไหม
./guard/uninstall.sh      # ถอนออกทั้งหมด
```

- ไฟดับ: แจ้งเตือน · เหลือ 1 นาที: ขึ้นกล่องเตือนให้บันทึกงาน · ครบเวลา: ปิด Mac
- ไฟกลับมาก่อนครบเวลา: ยกเลิกเอง · แบตเตอรี่ต่ำ: ปิดทันที
- ติดต่อ UPS ไม่ได้เกิน 30 วินาทีตอนไฟปกติ: เตือนอย่างเดียว · หลุดระหว่างไฟดับ: ยังปิดเครื่อง เพราะไม่รู้ว่าไฟกลับมาหรือยัง
- ปิดเฉพาะ Mac ไม่สั่ง UPS ตัดไฟ ถ้าไฟกลับมาหลัง Mac ปิดแล้ว อาจต้องกดเปิดเอง
- ทำงานหลังล็อกอินเท่านั้น และไม่รอให้บันทึกงานที่ค้างอยู่
- สิ่งที่ติดตั้ง: LaunchAgent 3 ตัว, config ใน `etc/nut` ของ Homebrew และสิทธิ์ sudo เฉพาะ `/sbin/shutdown -h now`
- บันทึกเหตุการณ์: `~/Library/Logs/UPSMonitor/events.log`

### ทดสอบ

```sh
swift test                    # ข้อมูลจำลอง ไม่แตะ UPS
UPS_LIVE_TEST=1 swift test    # เพิ่มการอ่าน UPS จริง (ราว 20 วินาที)
```

### สัญญาอนุญาต

[MIT](LICENSE) — นำไปใช้ แก้ไข และแจกจ่ายต่อได้ โดยคงข้อความลิขสิทธิ์ไว้
