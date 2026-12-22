import Cocoa
import CoreServices
import ScreenCaptureKit

// A real display test. Requires a local signing identity and the same screen
// permission as the app. The test fixture completely covers the capture region.
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let rect = NSRect(x:0, y:0, width:680, height:260)
let fixture = NSPanel(contentRect: rect, styleMask: [.nonactivatingPanel, .borderless],
                      backing: .buffered, defer: false)
fixture.backgroundColor = .white
fixture.hidesOnDeactivate = false
fixture.level = .floating
let label = NSTextField(labelWithString: "Discover curiosity today")
label.textColor = .black
label.font = .systemFont(ofSize: 20)
label.sizeToFit()
label.setFrameOrigin(NSPoint(x: (rect.width - label.frame.width)/2, y: 116))
fixture.contentView!.addSubview(label)
fixture.center()
fixture.orderFrontRegardless()
let popup = Popup()
var result = "started"
let output = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("result.txt")
func record(_ msg: String) {
    result += "\n" + msg
    try! result.write(to: output, atomically: true, encoding: .utf8)
}
Task { @MainActor in
    defer { app.terminate(nil) }
    guard CGPreflightScreenCaptureAccess() else { record("No screen access"); return }
    // Isolated modifier input, real system counters and run loop. No key events are posted.
    var ticks = 0
    let initialActivity = Activity.count
    let initialFlags = CGEventSource.counterForEventType(.combinedSessionState, eventType: .flagsChanged)
    let monitor = HoldMonitor(readFlags: { ticks += 1; return .maskCommand })
    let start = ProcessInfo.processInfo.systemUptime
    var fires = 0
    monitor.start(.command, side: .either, delay: 0.45) {
        fires += 1
        record("held for \(Int(1000*(ProcessInfo.processInfo.systemUptime-start))) ms")
    }
    try? await Task.sleep(for: .milliseconds(850))
    monitor.stop()
    record("samples=\(ticks) fires=\(fires) active=\(Activity.count != initialActivity) changes=\(initialFlags != CGEventSource.counterForEventType(.combinedSessionState, eventType: .flagsChanged))")
    guard fires == 1 else { record("hold interrupted or repeated"); return }
    record("PASS: hold fired once")
    let point = NSPoint(x: fixture.frame.midX + 16, y: fixture.frame.midY)
    let screen = fixture.screen!
    let region = Region(point: point, screen: screen.frame, primaryHeight: NSScreen.screens.first!.frame.height)
    guard fixture.frame.contains(region.frame) else { record("Out of bounds"); return }
    do {
        var last: Hit?
        for _ in 1...2 {
            let t0 = ProcessInfo.processInfo.systemUptime
            let config = SCScreenshotConfiguration()
            config.showsCursor = false
            config.dynamicRange = .sdr
            let output = try await SCScreenshotManager.captureScreenshot(rect: region.capture, configuration: config)
            let t1 = ProcessInfo.processInfo.systemUptime
            record("capture \(Int((t1-t0)*1000)) ms")
            guard let img = output.sdrImage else { record("missing image"); return }
            guard let hit = try Recognition.find(in: img, size: region.frame.size, at: region.cursor) else { record("No word"); return }
            guard hit.word.lowercased() == "curiosity" else { record("Wrong word"); return }
            record("PASS: captured curiosity, OCR \(Int(1000*(ProcessInfo.processInfo.systemUptime-t1))) ms")
            last = hit
        }
        guard last != nil, let hit = try await Recognition.scan(region), hit.word.lowercased() == "curiosity" else { return }
        record("PASS: app scan")
        let bounds = hit.box.offsetBy(dx: region.frame.minX, dy: region.frame.minY)
        popup.define(hit.word, at: bounds)
        try await Task.sleep(for: .seconds(1.5))
        for w in app.windows where w.isVisible {
            record("\(type(of:w)) \(w.frame.size) id=\(w.windowNumber)")
        }
        if app.windows.contains(where: { $0.isVisible && $0 != fixture && $0.frame.width > 200 && $0.frame.height > 100 }) {
            record("PASS: definition window")
        }
        let entry = DCSCopyTextDefinition(nil, hit.word as CFString, CFRange(location: 0, length: hit.word.utf16.count))
        record("dictionary service: \(entry != nil)")
        popup.close()
    } catch { record("Failed: \(error)") }
}
app.run()
