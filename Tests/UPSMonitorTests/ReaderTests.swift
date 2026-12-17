import XCTest
@testable import UPSCore

/// ใช้ shell script แทน driver เพื่อทดสอบการเรียก process จริงโดยไม่แตะ UPS
final class ReaderTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appending(path: "UPSMonitorTests-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
    }

    private func fakeDriver(_ body: String, name: String = "nutdrv_qx") throws -> String {
        let url = directory.appending(path: name)
        try "#!/bin/sh\n\(body)\n".write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url.path
    }

    private func readError(_ reader: UPSReader) async -> UPSReadError? {
        do {
            _ = try await reader.read()
            return nil
        } catch {
            return error as? UPSReadError
        }
    }

    /// กันไม่ให้มีใครเติม -k / -c หรือคำสั่งอื่นโดยไม่ตั้งใจ
    func testArgumentsAreExactlyTheReadOnlyDump() {
        XCTAssertEqual(UPSReader.arguments, [
            "-s", "ups", "-x", "port=auto", "-x", "vendorid=0001", "-x", "productid=0000", "-d", "1",
        ])
        XCTAssertTrue(UPSReader.driverPaths.allSatisfy { $0.hasSuffix("/nutdrv_qx") })
        XCTAssertTrue(UPSReader.monitorPaths.allSatisfy { $0.hasSuffix("/upsc") })
    }

    func testPassesArgumentsAndStatePath() async throws {
        let log = directory.appending(path: "args.txt")
        let driver = try fakeDriver(#"echo "$NUT_STATEPATH $*" > '\#(log.path)'; echo 'ups.status: OL'"#)
        let reading = try await UPSReader(driverPaths: ["/nonexistent", driver]).read()
        XCTAssertEqual(reading.status.codes, ["OL"])
        XCTAssertEqual(try String(contentsOf: log, encoding: .utf8),
                       "/tmp -s ups -x port=auto -x vendorid=0001 -x productid=0000 -d 1\n")
    }

    func testDriverNotInstalled() async {
        let error = await readError(UPSReader(driverPaths: ["/nonexistent/nutdrv_qx"]))
        XCTAssertEqual(error, .driverNotFound)
    }

    func testDeviceMissing() async throws {
        let message = try fixture("no-device.stderr")
        let driver = try fakeDriver("cat >&2 <<'END'\n\(message)\nEND\nexit 1")
        let error = await readError(UPSReader(driverPaths: [driver]))
        XCTAssertEqual(error, .deviceNotFound(detail: message.trimmingCharacters(in: .whitespacesAndNewlines)))
    }

    func testOtherDriverFailureKeepsCodeAndMessage() async throws {
        let driver = try fakeDriver("echo 'usb: busy' >&2; exit 3")
        let error = await readError(UPSReader(driverPaths: [driver]))
        XCTAssertEqual(error, .driverFailed(exitCode: 3, detail: "usb: busy"))
    }

    func testExitZeroWithoutStatusIsAnError() async throws {
        let driver = try fakeDriver("echo 'input.voltage: 230'; echo 'stale' >&2")
        let error = await readError(UPSReader(driverPaths: [driver]))
        XCTAssertEqual(error, .unreadableOutput(detail: "stale"))
    }

    func testHungDriverIsStopped() async throws {
        let driver = try fakeDriver("exec sleep 30")
        let start = Date()
        let error = await readError(UPSReader(driverPaths: [driver], timeout: 1))
        XCTAssertEqual(error, .timedOut(seconds: 1))
        XCTAssertLessThan(Date().timeIntervalSince(start), 10)
    }

    func testLargeStderrDoesNotDeadlock() async throws {
        let driver = try fakeDriver("head -c 300000 /dev/zero | tr '\\0' x >&2; echo 'ups.status: OL'")
        let reading = try await UPSReader(driverPaths: [driver], timeout: 10).read()
        XCTAssertEqual(reading.status.codes, ["OL"])
    }

    // MARK: - อ่านผ่านระบบเฝ้า

    func testUsesMonitorAndLeavesUSBAlone() async throws {
        let touched = directory.appending(path: "driver-was-run")
        let driver = try fakeDriver("touch '\(touched.path)'; echo 'ups.status: OL'")
        let upsc = try fakeDriver(#"[ "$*" = "ups@127.0.0.1" ] && echo 'ups.status: OB'"#, name: "upsc")
        let reading = try await UPSReader(driverPaths: [driver], monitorPaths: [upsc]).read()
        XCTAssertEqual(reading.status.codes, ["OB"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: touched.path))
    }

    func testReadsDirectlyWhenNoMonitorIsRunning() async throws {
        let driver = try fakeDriver("echo 'ups.status: OL'")
        let upsc = try fakeDriver("echo 'Error: Connection failure: Connection refused' >&2; exit 1", name: "upsc")
        let reading = try await UPSReader(driverPaths: [driver], monitorPaths: [upsc]).read()
        XCTAssertEqual(reading.status.codes, ["OL"])
    }

    func testMonitorThatLostTheDeviceIsAnError() async throws {
        let driver = try fakeDriver("echo 'ups.status: OL'")
        for message in ["Error: Driver not connected", "Error: Data stale"] {
            let upsc = try fakeDriver("echo '\(message)' >&2; exit 1", name: "upsc")
            let error = await readError(UPSReader(driverPaths: [driver], monitorPaths: [upsc]))
            XCTAssertEqual(error, .deviceNotFound(detail: message))
        }
    }

    // MARK: - กับ nutdrv_qx ตัวจริง (รันเมื่อตั้ง UPS_LIVE_TEST=1 เท่านั้น)

    private func requireLive() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["UPS_LIVE_TEST"] == "1", "ตั้ง UPS_LIVE_TEST=1 เพื่อรัน")
    }

    func testLiveRead() async throws {
        try requireLive()
        let reading = try await UPSReader().read()
        XCTAssertNotNil(reading.batteryVoltage)
    }

    /// ระบุที่อยู่ของ upsd จริงใน UPS_LIVE_MONITOR เช่น ups@127.0.0.1
    func testLiveMonitorRead() async throws {
        guard let address = ProcessInfo.processInfo.environment["UPS_LIVE_MONITOR"] else { throw XCTSkip("ไม่ได้ตั้ง UPS_LIVE_MONITOR") }
        let reader = UPSReader(driverPaths: [], monitorPaths: UPSReader.monitorPaths, monitorAddress: address)
        let reading = try await reader.read()
        XCTAssertNotNil(reading.batteryVoltage)
    }

    /// ใช้รหัส USB ที่ไม่มีอยู่จริง เพื่อดู driver ตัวจริงตอนหาอุปกรณ์ไม่เจอ
    func testLiveDeviceMissing() async throws {
        try requireLive()
        let reader = UPSReader(driverPaths: UPSReader.driverPaths, arguments: [
            "-s", "ups", "-x", "port=auto", "-x", "vendorid=fffe", "-x", "productid=fffe", "-d", "1",
        ])
        guard case .deviceNotFound = await readError(reader) else { return XCTFail("ต้องได้ deviceNotFound") }
    }
}
