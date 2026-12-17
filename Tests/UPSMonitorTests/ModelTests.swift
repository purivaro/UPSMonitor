import XCTest
@testable import UPSCore
@testable import UPSMonitor

@MainActor
final class ModelTests: XCTestCase {
    func testFailureKeepsOldReadingButReportsError() async throws {
        let good = try XCTUnwrap(UPSReading(driverOutput: "ups.status: OL"))
        let results = Results([.success(good), .failure(.deviceNotFound(detail: "")), .success(good)])
        let model = MonitorModel(read: { try await results.next() })

        await model.refresh()
        XCTAssertEqual(model.reading, good)
        XCTAssertNil(model.error)

        await model.refresh()
        XCTAssertEqual(model.reading, good)
        XCTAssertEqual(model.error, .deviceNotFound(detail: ""))

        await model.refresh()
        XCTAssertNil(model.error, "เสียบกลับแล้วรีเฟรชได้ ข้อผิดพลาดต้องหายไป")
        XCTAssertFalse(model.isReading)
    }

    func testRefreshWhileReadingIsIgnored() async throws {
        let good = try XCTUnwrap(UPSReading(driverOutput: "ups.status: OL"))
        let results = Results([.success(good)], delay: .milliseconds(300))
        let model = MonitorModel(read: { try await results.next() })

        async let first: Void = model.refresh()
        async let second: Void = model.refresh()
        _ = await (first, second)
        let count = await results.count
        XCTAssertEqual(count, 1)
    }

    /// รีเฟรชสองครั้งติดกันกับ UPS จริง (รันเมื่อตั้ง UPS_LIVE_TEST=1 เท่านั้น)
    func testLiveRefreshTwice() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["UPS_LIVE_TEST"] == "1", "ตั้ง UPS_LIVE_TEST=1 เพื่อรัน")
        let reader = UPSReader()
        let model = MonitorModel(read: { try await reader.read() })

        await model.refresh()
        let first = try XCTUnwrap(model.reading)
        await model.refresh()
        XCTAssertNil(model.error)
        XCTAssertGreaterThan(try XCTUnwrap(model.reading).readAt, first.readAt)
    }

    func testMissingValuesAreWordsNotZero() {
        XCTAssertEqual(Format.value(nil, "V"), "ไม่มีข้อมูล")
        XCTAssertEqual(Format.estimate(Format.value(nil, "%")), "ไม่มีข้อมูล")
        XCTAssertEqual(Format.estimate(Format.value(100, "%", digits: 0)), "≈ 100%")
    }
}

private actor Results {
    private var queue: [Result<UPSReading, UPSReadError>]
    private let delay: Duration
    private(set) var count = 0

    init(_ queue: [Result<UPSReading, UPSReadError>], delay: Duration = .zero) {
        self.queue = queue
        self.delay = delay
    }

    func next() async throws -> UPSReading {
        count += 1
        try await Task.sleep(for: delay)
        return try queue.removeFirst().get()
    }
}
