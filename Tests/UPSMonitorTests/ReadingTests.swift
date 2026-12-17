import XCTest
@testable import UPSCore

func fixture(_ name: String) throws -> String {
    let url = try XCTUnwrap(Bundle.module.url(forResource: "Fixtures/\(name)", withExtension: "txt"))
    return try String(contentsOf: url, encoding: .utf8)
}

final class ReadingTests: XCTestCase {
    /// ข้อความที่บันทึกจากเครื่องจริง
    func testOnlineCapture() throws {
        let reading = try XCTUnwrap(UPSReading(driverOutput: fixture("online.stdout")))
        XCTAssertEqual(reading.status.codes, ["OL"])
        XCTAssertEqual(reading.status.severity, .normal)
        XCTAssertEqual(reading.protocolName, "INNOVATAE 0.01")
        XCTAssertEqual(reading.inputVoltage, 235.6)
        XCTAssertEqual(reading.outputVoltage, 235.6)
        XCTAssertEqual(reading.inputFrequency, 50)
        XCTAssertEqual(reading.loadPercent, 8)
        XCTAssertEqual(reading.batteryVoltage, 27.5)
        XCTAssertEqual(reading.batteryNominalVoltage, 24)
        XCTAssertEqual(reading.estimatedChargePercent, 100)
        XCTAssertTrue(reading.isChargeEstimateAtCeiling)
        XCTAssertNil(reading.estimatedRuntimeSeconds, "UPS นี้ไม่ให้เวลาสำรอง ต้องไม่กลายเป็น 0")
    }

    func testParserSkipsBannerAndEmptyValues() throws {
        let values = UPSReading.parse(try fixture("online.stdout"))
        XCTAssertNil(values["ups.firmware"])
        XCTAssertEqual(values["driver.version.usb"], "libusb-1.0.30 (API: 0x0100010C)")
        XCTAssertFalse(values.keys.contains { $0.contains(" ") })
    }

    func testOnBatteryLow() throws {
        let reading = try XCTUnwrap(UPSReading(driverOutput: """
        battery.voltage: 21.9
        battery.voltage.high: 26.00
        input.voltage: 0.0
        ups.status: OB LB
        """))
        XCTAssertEqual(reading.status.severity, .critical)
        XCTAssertEqual(reading.status.title, "กำลังใช้ไฟจากแบตเตอรี่")
        XCTAssertEqual(reading.status.details, ["แบตเตอรี่ต่ำ"])
        XCTAssertEqual(reading.inputVoltage, 0, "0 ที่อ่านได้จริงต้องคงเป็น 0")
        XCTAssertFalse(reading.isChargeEstimateAtCeiling)
    }

    func testMissingAndMalformedNumbersAreNil() throws {
        let reading = try XCTUnwrap(UPSReading(driverOutput: """
        ups.status: OL
        input.voltage: N/A
        ups.load:
        battery.voltage: nan
        """))
        XCTAssertNil(reading.inputVoltage)
        XCTAssertNil(reading.loadPercent)
        XCTAssertNil(reading.batteryVoltage)
        XCTAssertNil(reading.estimatedChargePercent)
    }

    func testWindowsLineEndingsAndRuntime() throws {
        let reading = try XCTUnwrap(UPSReading(driverOutput: "ups.status: OL CHRG\r\nbattery.runtime: 600\r\n"))
        XCTAssertEqual(reading.status.details, ["กำลังชาร์จ"])
        XCTAssertEqual(reading.estimatedRuntimeSeconds, 600)
    }

    func testNoStatusMeansNoReading() {
        XCTAssertNil(UPSReading(driverOutput: ""))
        XCTAssertNil(UPSReading(driverOutput: "input.voltage: 230.0"))
        XCTAssertNil(UPSReading(driverOutput: "ups.status:   "))
    }

    func testUnknownStatusIsNeverShownAsNormal() throws {
        let status = try XCTUnwrap(UPSStatus(rawValue: "WEIRD"))
        XCTAssertEqual(status.severity, .unknown)
        XCTAssertEqual(status.details, ["รหัส WEIRD"])
    }
}
