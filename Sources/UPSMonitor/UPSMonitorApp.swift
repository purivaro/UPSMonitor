import SwiftUI
import UPSCore

@main
struct UPSMonitorApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        Window("UPSMonitor", id: "main") {
            ContentView(model: delegate.model)
                .task { await delegate.model.refresh() }
        }
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(after: .toolbar) {
                Button("รีเฟรช") { Task { await delegate.model.refresh() } }
                    .keyboardShortcut("r")
                    .disabled(delegate.model.isReading)
            }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let reader = UPSReader()
    private(set) lazy var model = MonitorModel(read: { [reader] in try await reader.read() })

    func applicationDidFinishLaunching(_ notification: Notification) {
        // จำเป็นเมื่อรันด้วย `swift run` ซึ่งไม่มี Info.plist ของแอป
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) { reader.stop() }
}
