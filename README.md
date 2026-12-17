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

**What it does not do:** it sends no test or shutdown commands, creates no services or NUT config,
and will not warn you or shut down your Mac in a power cut.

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

แอปรันคำสั่งเดียว อาร์กิวเมนต์ตายตัวใน `Sources/UPSCore/UPSReader.swift`:

```sh
NUT_STATEPATH=/tmp nutdrv_qx -s ups -x port=auto -x vendorid=0001 -x productid=0000 -d 1
```

ไม่มีคำสั่ง test/shutdown ไม่สร้าง service หรือไฟล์ config และไม่เตือนหรือปิด Mac ให้เมื่อไฟดับ

### ทดสอบ

```sh
swift test                    # ข้อมูลจำลอง ไม่แตะ UPS
UPS_LIVE_TEST=1 swift test    # เพิ่มการอ่าน UPS จริง (ราว 20 วินาที)
```

### สัญญาอนุญาต

[MIT](LICENSE) — นำไปใช้ แก้ไข และแจกจ่ายต่อได้ โดยคงข้อความลิขสิทธิ์ไว้
