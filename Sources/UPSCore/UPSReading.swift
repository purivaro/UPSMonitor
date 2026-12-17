import Foundation

/// ค่าที่อ่านได้จาก UPS หนึ่งครั้ง — ค่าที่ไม่มีหรืออ่านไม่ออกเป็น nil เสมอ ไม่แทนด้วย 0
public struct UPSReading: Equatable, Sendable {
    public let status: UPSStatus
    /// ชื่อโปรโตคอลที่ driver ใช้คุยกับ UPS (ไม่ใช่ชื่อรุ่นของเครื่อง)
    public let protocolName: String?
    public let inputVoltage: Double?
    public let outputVoltage: Double?
    public let inputFrequency: Double?
    public let loadPercent: Double?
    public let batteryVoltage: Double?
    public let batteryNominalVoltage: Double?
    /// ค่าประมาณที่ driver คำนวณจากแรงดัน ไม่ใช่ความจุที่วัดจริง
    public let estimatedChargePercent: Double?
    /// ขอบเขตแรงดันที่ driver ใช้คำนวณค่าประมาณข้างบน
    public let estimateLowVoltage: Double?
    public let estimateHighVoltage: Double?
    /// วินาที — nil เมื่อ UPS/driver ไม่ได้ให้ค่ามา
    public let estimatedRuntimeSeconds: Double?
    public let readAt: Date

    /// แรงดันถึงหรือเกินขอบบนแล้ว ค่าประมาณจึงค้างที่ 100% ไม่ว่าแบตเตอรี่จะเป็นอย่างไร
    public var isChargeEstimateAtCeiling: Bool {
        guard let batteryVoltage, let estimateHighVoltage else { return false }
        return batteryVoltage >= estimateHighVoltage
    }

    /// แปลง stdout ของ `nutdrv_qx -d 1` หรือ `upsc` · คืน nil เมื่อไม่มี `ups.status` เพราะถือว่ายังไม่รู้สถานะ
    public init?(driverOutput: String, readAt: Date = Date()) {
        let values = Self.parse(driverOutput)
        guard let status = values["ups.status"].flatMap(UPSStatus.init(rawValue:)) else { return nil }

        func number(_ key: String) -> Double? {
            values[key].flatMap(Double.init).flatMap { $0.isFinite ? $0 : nil }
        }
        self.status = status
        protocolName = values["driver.version.data"]
        inputVoltage = number("input.voltage")
        outputVoltage = number("output.voltage")
        inputFrequency = number("input.frequency")
        loadPercent = number("ups.load")
        batteryVoltage = number("battery.voltage")
        batteryNominalVoltage = number("battery.voltage.nominal")
        estimatedChargePercent = number("battery.charge")
        estimateLowVoltage = number("battery.voltage.low")
        estimateHighVoltage = number("battery.voltage.high")
        estimatedRuntimeSeconds = number("battery.runtime")
        self.readAt = readAt
    }

    /// รับเฉพาะบรรทัด `ชื่อ.ตัวแปร: ค่า` ข้ามข้อความนำของ driver และค่าว่าง
    static func parse(_ output: String) -> [String: String] {
        var values: [String: String] = [:]
        for line in output.split(whereSeparator: \.isNewline) {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon]
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            guard key.wholeMatch(of: #/[a-z0-9_]+(\.[a-z0-9_]+)+/#) != nil, !value.isEmpty else { continue }
            values[String(key)] = value
        }
        return values
    }
}

/// `ups.status` ของ NUT คือรหัสหลายตัวคั่นด้วยช่องว่าง เช่น "OL CHRG" หรือ "OB LB"
public struct UPSStatus: Equatable, Sendable {
    public enum Severity: Sendable { case normal, warning, critical, unknown }

    public let codes: [String]

    public init?(rawValue: String) {
        codes = rawValue.split(separator: " ").map(String.init)
        if codes.isEmpty { return nil }
    }

    public var rawValue: String { codes.joined(separator: " ") }

    public var severity: Severity {
        let set = Set(codes)
        if !set.isDisjoint(with: ["LB", "FSD", "OFF", "OVER"]) { return .critical }
        if !set.isDisjoint(with: ["OB", "RB", "BYPASS", "ALARM", "CAL", "DISCHRG"]) { return .warning }
        return set.contains("OL") ? .normal : .unknown
    }

    /// สถานะแหล่งไฟ ใช้เป็นหัวเรื่อง
    public var title: String {
        if codes.contains("OFF") { return "UPS ปิดการจ่ายไฟ" }
        if codes.contains("OB") { return "กำลังใช้ไฟจากแบตเตอรี่" }
        if codes.contains("BYPASS") { return "ไฟผ่านตรง ไม่มีแบตเตอรี่สำรอง" }
        if codes.contains("OL") { return "ใช้ไฟบ้านตามปกติ" }
        return "ไม่รู้จักสถานะนี้"
    }

    /// รายละเอียดเพิ่มจากหัวเรื่อง · รหัสที่ไม่รู้จักแสดงตามจริง ไม่ซ่อน
    public var details: [String] {
        codes.filter { !["OL", "OB", "OFF", "BYPASS"].contains($0) }.map { Self.labels[$0] ?? "รหัส \($0)" }
    }

    private static let labels = [
        "LB": "แบตเตอรี่ต่ำ",
        "HB": "แรงดันแบตเตอรี่สูง",
        "RB": "ควรเปลี่ยนแบตเตอรี่",
        "CHRG": "กำลังชาร์จ",
        "DISCHRG": "กำลังจ่ายไฟจากแบตเตอรี่",
        "CAL": "กำลังปรับเทียบ",
        "OVER": "โหลดเกินพิกัด",
        "TRIM": "กำลังลดแรงดันไฟเข้า",
        "BOOST": "กำลังเพิ่มแรงดันไฟเข้า",
        "FSD": "ระบบเฝ้าสั่งปิดเครื่องแล้ว",
        "ALARM": "มีสัญญาณเตือน",
    ]
}
