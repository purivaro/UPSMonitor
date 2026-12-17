import Observation
import UPSCore

@MainActor @Observable
final class MonitorModel {
    private(set) var reading: UPSReading?
    /// ไม่เป็น nil = การอ่านครั้งล่าสุดล้มเหลว ค่าใน `reading` (ถ้ามี) จึงเป็นค่าเก่า
    private(set) var error: UPSReadError?
    private(set) var isReading = false

    private let read: @Sendable () async throws -> UPSReading

    init(read: @escaping @Sendable () async throws -> UPSReading) {
        self.read = read
    }

    /// อ่านทีละครั้งเท่านั้น เพราะ driver สองตัวใช้ USB เครื่องเดียวพร้อมกันไม่ได้
    func refresh() async {
        guard !isReading else { return }
        isReading = true
        defer { isReading = false }
        do {
            reading = try await read()
            error = nil
        } catch {
            self.error = error as? UPSReadError ?? .cannotLaunch(error.localizedDescription)
        }
    }
}
