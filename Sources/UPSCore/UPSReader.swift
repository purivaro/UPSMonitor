import Foundation

public enum UPSReadError: Error, Equatable, Sendable {
    case driverNotFound
    case cannotLaunch(String)
    case deviceNotFound(detail: String)
    case driverFailed(exitCode: Int32, detail: String)
    case timedOut(seconds: Int)
    case unreadableOutput(detail: String)

    public var title: String {
        switch self {
        case .driverNotFound: "ไม่พบโปรแกรม nutdrv_qx"
        case .cannotLaunch: "เปิดโปรแกรม nutdrv_qx ไม่ได้"
        case .deviceNotFound: "ไม่พบ UPS"
        case .driverFailed: "อ่าน UPS ไม่สำเร็จ"
        case .timedOut: "UPS ไม่ตอบในเวลาที่กำหนด"
        case .unreadableOutput: "ข้อมูลจาก UPS ไม่ครบ"
        }
    }

    public var suggestion: String {
        switch self {
        case .driverNotFound:
            "แอปนี้อ่าน UPS ผ่าน NUT ที่ติดตั้งด้วย Homebrew แต่หาไม่เจอในเครื่องนี้"
        case .cannotLaunch:
            "ตรวจว่า NUT ยังติดตั้งอยู่ครบ แล้วกดรีเฟรชอีกครั้ง"
        case .deviceNotFound:
            "ตรวจสาย USB และดูว่า UPS เปิดอยู่ แล้วกดรีเฟรชอีกครั้ง"
        case .driverFailed(let code, _):
            "driver จบด้วยรหัส \(code) อาจมีโปรแกรมอื่นใช้ UPS อยู่ ลองกดรีเฟรชอีกครั้ง"
        case .timedOut(let seconds):
            "รอครบ \(seconds) วินาทีแล้วจึงหยุดอ่าน ลองถอดเสียบสาย USB แล้วกดรีเฟรช"
        case .unreadableOutput:
            "driver ทำงานจบแต่ไม่ได้บอกสถานะของ UPS ลองกดรีเฟรชอีกครั้ง"
        }
    }

    /// ข้อความดิบจาก driver สำหรับไล่ปัญหา
    public var detail: String? {
        switch self {
        case .driverNotFound, .timedOut: nil
        case .cannotLaunch(let text), .deviceNotFound(let text),
             .driverFailed(_, let text), .unreadableOutput(let text):
            text.isEmpty ? nil : text
        }
    }
}

/// อ่าน UPS ครั้งเดียวต่อการเรียกหนึ่งครั้ง
///
/// ถ้ามีระบบเฝ้า (upsd) ทำงานอยู่ จะถามผ่าน `upsc` เพราะ UPS ให้ใช้ USB ได้ทีละโปรแกรม
/// ถ้าไม่มี จะอ่านตรงด้วยโหมด dump (`-d 1`) ของ nutdrv_qx
///
/// อ่านอย่างเดียว: อาร์กิวเมนต์ตายตัวในไฟล์นี้ ไม่ผ่าน shell ไม่รับค่าจากผู้ใช้
/// และไม่มีทางเรียก `-k` (สั่งปิด UPS), `-c`, `upscmd` หรือ `upsrw`
public final class UPSReader: @unchecked Sendable {
    static let arguments = [
        "-s", "ups",
        "-x", "port=auto",
        "-x", "vendorid=0001",
        "-x", "productid=0000",
        "-d", "1",
    ]

    /// พาธของ Homebrew บน Apple silicon แล้วจึง Intel · ไม่ผูกกับเลขเวอร์ชันใน Cellar
    static let driverPaths = [
        "/opt/homebrew/opt/nut/bin/nutdrv_qx",
        "/opt/homebrew/bin/nutdrv_qx",
        "/usr/local/opt/nut/bin/nutdrv_qx",
        "/usr/local/bin/nutdrv_qx",
    ]

    static let monitorPaths = [
        "/opt/homebrew/opt/nut/bin/upsc",
        "/opt/homebrew/bin/upsc",
        "/usr/local/opt/nut/bin/upsc",
        "/usr/local/bin/upsc",
    ]

    private let monitorPaths: [String]
    private let monitorAddress: String
    private let driverPaths: [String]
    private let arguments: [String]
    private let timeout: TimeInterval
    private let lock = NSLock()
    private var running: Process?

    public convenience init() {
        self.init(driverPaths: Self.driverPaths, monitorPaths: Self.monitorPaths)
    }

    /// อ่านจริงใช้ราว 7 วินาที จึงให้เวลา 20 วินาที
    init(
        driverPaths: [String],
        arguments: [String] = UPSReader.arguments,
        monitorPaths: [String] = [],
        monitorAddress: String = "ups@127.0.0.1",
        timeout: TimeInterval = 20
    ) {
        self.monitorPaths = monitorPaths
        self.monitorAddress = monitorAddress
        self.driverPaths = driverPaths
        self.arguments = arguments
        self.timeout = timeout
    }

    public func read() async throws -> UPSReading {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Result { try self.readBlocking() })
            }
        }
    }

    /// หยุด process ที่แอปนี้เปิดเอง (ใช้ตอนปิดแอประหว่างอ่าน) ไม่ได้ส่งคำสั่งใดไปที่ UPS
    public func stop() {
        lock.withLock { running }?.terminate()
    }

    private func readBlocking() throws -> UPSReading {
        if let reading = try readFromMonitor() { return reading }

        guard let path = Self.firstExecutable(driverPaths) else { throw UPSReadError.driverNotFound }
        let result = try run(path, arguments)
        guard result.succeeded else {
            if result.detail.localizedCaseInsensitiveContains("No supported devices found") {
                throw UPSReadError.deviceNotFound(detail: result.detail)
            }
            throw UPSReadError.driverFailed(exitCode: result.exitCode, detail: result.detail)
        }
        return try Self.reading(from: result)
    }

    /// คืน nil เมื่อไม่มีระบบเฝ้าที่ดูแล UPS นี้อยู่ ซึ่งแปลว่าอ่านตรงได้
    private func readFromMonitor() throws -> UPSReading? {
        guard let path = Self.firstExecutable(monitorPaths) else { return nil }
        let result = try run(path, [monitorAddress])
        if result.succeeded { return try Self.reading(from: result) }

        func failed(with text: String) -> Bool { result.detail.localizedCaseInsensitiveContains(text) }
        if failed(with: "Connection failure") || failed(with: "Unknown UPS") { return nil }
        if failed(with: "Driver not connected") || failed(with: "Data stale") {
            throw UPSReadError.deviceNotFound(detail: result.detail)
        }
        throw UPSReadError.driverFailed(exitCode: result.exitCode, detail: result.detail)
    }

    private static func firstExecutable(_ paths: [String]) -> String? {
        paths.first(where: FileManager.default.isExecutableFile(atPath:))
    }

    private static func reading(from result: RunResult) throws -> UPSReading {
        guard let reading = UPSReading(driverOutput: result.output) else {
            throw UPSReadError.unreadableOutput(detail: result.detail)
        }
        return reading
    }

    private struct RunResult {
        let output: String
        let detail: String
        let exitCode: Int32
        let succeeded: Bool
    }

    private func run(_ path: String, _ arguments: [String]) throws -> RunResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        // NUT แนะนำค่านี้สำหรับการอ่านค่าโดยผู้ใช้ทั่วไป (ดู nutdrv_qx -h)
        process.environment = ["NUT_STATEPATH": "/tmp"]
        process.standardInput = FileHandle.nullDevice
        let stdout = Pipe(), stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        do { try process.run() } catch { throw UPSReadError.cannotLaunch(error.localizedDescription) }
        lock.withLock { running = process }
        defer { lock.withLock { running = nil } }

        let timedOut = Flag()
        let watchdog = DispatchWorkItem {
            guard process.isRunning else { return }
            timedOut.set()
            process.terminate()
            DispatchQueue.global().asyncAfter(deadline: .now() + 2) {
                if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: watchdog)

        // อ่าน stderr อีก thread หนึ่ง กัน pipe เต็มแล้วค้างทั้งคู่
        let errorData = DataBox()
        let group = DispatchGroup()
        DispatchQueue.global().async(group: group) {
            errorData.value = stderr.fileHandleForReading.readDataToEndOfFile()
        }
        let outputData = stdout.fileHandleForReading.readDataToEndOfFile()
        group.wait()
        process.waitUntilExit()
        watchdog.cancel()

        if timedOut.isSet { throw UPSReadError.timedOut(seconds: Int(timeout)) }
        return RunResult(
            output: String(decoding: outputData, as: UTF8.self),
            detail: String(decoding: errorData.value, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines),
            exitCode: process.terminationStatus,
            succeeded: process.terminationReason == .exit && process.terminationStatus == 0
        )
    }
}

private final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    var isSet: Bool { lock.withLock { value } }
    func set() { lock.withLock { value = true } }
}

/// เขียนครั้งเดียวก่อน group.wait() คืน แล้วจึงอ่าน
private final class DataBox: @unchecked Sendable {
    var value = Data()
}
