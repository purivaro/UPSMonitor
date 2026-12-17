import SwiftUI
import UPSCore

struct ContentView: View {
    let model: MonitorModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let error = model.error {
                ErrorHeader(error: error)
            } else if let reading = model.reading {
                StatusHeader(status: reading.status)
            } else {
                Header(symbol: "bolt.horizontal.circle", color: .secondary,
                       title: "กำลังอ่าน UPS", subtitle: "ปกติใช้เวลาราว 7 วินาที")
            }

            if let reading = model.reading {
                let isStale = model.error != nil
                if isStale {
                    Label("ค่าด้านล่างเป็นค่าเก่า อาจไม่ตรงกับตอนนี้ (สถานะตอนนั้น: \(reading.status.rawValue))",
                          systemImage: "clock.arrow.circlepath")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                ReadingDetails(reading: reading)
                    .opacity(isStale ? 0.5 : 1)
            }

            Divider()
            footer
        }
        .padding(20)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                if let reading = model.reading {
                    Text("อ่านได้เมื่อ \(reading.readAt.formatted(Self.timeFormat))")
                }
                Text("ค่าไม่อัปเดตเอง กดรีเฟรชเพื่ออ่านใหม่")
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            Spacer()

            if model.isReading { ProgressView().controlSize(.small) }
            Button {
                Task { await model.refresh() }
            } label: {
                Label(model.isReading ? "กำลังอ่าน…" : "รีเฟรช", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.isReading)
        }
    }

    private static let timeFormat = Date.FormatStyle(
        date: .abbreviated, time: .standard,
        locale: Locale(identifier: "th_TH"), calendar: Calendar(identifier: .buddhist)
    )
}

private struct Header: View {
    let symbol: String
    let color: Color
    let title: String
    let subtitle: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 38))
                .foregroundStyle(color)
                .frame(width: 46)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.title2.weight(.semibold))
                Text(subtitle)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct StatusHeader: View {
    let status: UPSStatus

    var body: some View {
        Header(symbol: symbol, color: color, title: status.title,
               subtitle: (status.details + ["รหัสสถานะ \(status.rawValue)"]).joined(separator: " · "))
    }

    private var symbol: String {
        switch status.severity {
        case .normal: "checkmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .critical: "exclamationmark.octagon.fill"
        case .unknown: "questionmark.circle.fill"
        }
    }

    private var color: Color {
        switch status.severity {
        case .normal: .green
        case .warning: .orange
        case .critical: .red
        case .unknown: .secondary
        }
    }
}

private struct ErrorHeader: View {
    let error: UPSReadError
    @State private var showsDetail = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Header(symbol: "bolt.slash.circle.fill", color: .red, title: error.title, subtitle: error.suggestion)
            if let detail = error.detail {
                DisclosureGroup("ข้อความจาก driver", isExpanded: $showsDetail) {
                    ScrollView {
                        Text(detail)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                    }
                    .frame(height: 110)
                    .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 6))
                }
                .font(.callout)
            }
        }
    }
}

private struct ReadingDetails: View {
    let reading: UPSReading

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            GroupBox("ไฟฟ้า") {
                Rows {
                    Row("ไฟเข้า", Format.value(reading.inputVoltage, "V"))
                    Row("ไฟออก", Format.value(reading.outputVoltage, "V"))
                    Row("ความถี่ไฟเข้า", Format.value(reading.inputFrequency, "Hz"))
                    Row("โหลด", Format.value(reading.loadPercent, "%", digits: 0))
                }
            }
            GroupBox("แบตเตอรี่") {
                Rows {
                    Row("แรงดัน", Format.value(reading.batteryVoltage, "V"),
                        note: reading.batteryNominalVoltage.map { "แรงดันพิกัด \(Format.value($0, "V", digits: 0))" })
                    Row("ประจุ (ค่าประมาณ)", Format.estimate(Format.value(reading.estimatedChargePercent, "%", digits: 0)),
                        note: chargeNote, isEstimate: true)
                    Row("เวลาสำรอง", runtime, isEstimate: true)
                }
            }
            if let name = reading.protocolName {
                Text("โปรโตคอลที่ใช้อ่าน: \(name)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var chargeNote: String? {
        guard reading.estimatedChargePercent != nil else { return nil }
        var note = "driver คำนวณจากแรงดัน ไม่ใช่ความจุที่วัดจริง"
        if let low = reading.estimateLowVoltage, let high = reading.estimateHighVoltage {
            note = "driver คำนวณจากช่วงแรงดัน \(Format.number(low))–\(Format.number(high)) V ไม่ใช่ความจุที่วัดจริง"
        }
        if reading.isChargeEstimateAtCeiling { note += " · แรงดันถึงขอบบนแล้ว ค่านี้จึงค้างที่ 100%" }
        return note
    }

    private var runtime: String {
        guard let seconds = reading.estimatedRuntimeSeconds else { return "ไม่มีข้อมูล" }
        return Format.estimate("\(Format.number(seconds / 60, digits: 0)) นาที (ยังไม่ยืนยัน)")
    }
}

private struct Rows<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct Row: View {
    let label: String
    let value: String
    let note: String?
    let isEstimate: Bool

    init(_ label: String, _ value: String, note: String? = nil, isEstimate: Bool = false) {
        self.label = label
        self.value = value
        self.note = note
        self.isEstimate = isEstimate
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(label)
                Spacer()
                Text(value)
                    .monospacedDigit()
                    .fontWeight(isEstimate ? .regular : .semibold)
                    .foregroundStyle(isEstimate ? .secondary : .primary)
                    .textSelection(.enabled)
            }
            if let note {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

enum Format {
    static let missing = "ไม่มีข้อมูล"

    static func number(_ value: Double, digits: Int = 1) -> String {
        String(format: "%.\(digits)f", value)
    }

    static func value(_ value: Double?, _ unit: String, digits: Int = 1) -> String {
        guard let value else { return missing }
        return number(value, digits: digits) + (unit == "%" ? "%" : " \(unit)")
    }

    static func estimate(_ text: String) -> String {
        text == missing ? text : "≈ \(text)"
    }
}
