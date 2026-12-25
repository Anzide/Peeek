import SwiftUI
import ServiceManagement

@MainActor
final class Model: ObservableObject {
    private let defaults = UserDefaults.standard
    private let hold = HoldMonitor()
    private let hotkey = GlobalShortcut()
    private var recorder: Any?
    private var scan: Task<Void, Never>?
    private var feedback: Task<Void, Never>?
    private let popup = Popup()
    private let speaker = Speaker()
    private var settingsOffered = false
    var showSettings: (() -> Void)?
    var updateMenu: (() -> Void)?
    @Published var modifier: Modifier { didSet { defaults.set(modifier.rawValue, forKey: "modifier"); configure() } }
    @Published var side: Side { didSet { defaults.set(side.rawValue, forKey: "side"); configure() } }
    @Published var delay: Double { didSet { defaults.set(delay, forKey: "delay"); configure() } }
    @Published var combo: Bool { didSet { defaults.set(combo, forKey: "combo"); endRecording() } }
    @Published var shortcut: Shortcut? { didSet { defaults.set(try? JSONEncoder().encode(shortcut), forKey: "shortcut") } }
    @Published var speaks: Bool { didSet { defaults.set(speaks, forKey: "speaks"); speaker.stop() } }
    @Published var voice: VoiceSource { didSet { defaults.set(voice.rawValue, forKey: "voice"); speaker.stop() } }
    @Published var accent: Accent { didSet { defaults.set(accent.rawValue, forKey: "accent"); speaker.stop() } }
    @Published var button: ButtonPlace { didSet { defaults.set(button.rawValue, forKey: "button"); popup.place = button } }
    @Published var enabled = true { didSet { configure() } }
    @Published var recording = false
    @Published var screenAllowed = CGPreflightScreenCaptureAccess()
    // macOS may not report a new permission to the running app, so the app then offers to reopen itself.
    @Published var screenRequested = false
    @Published var launch = SMAppService.mainApp.status == .enabled
    @Published var message = ""
    var status: String { enabled ? String(localized: "Enabled") : String(localized: "Disabled") }
    var milliseconds: Int { Int((delay*1000).rounded()) }
    var trigger: String {
        if combo { return shortcut?.label ?? String(localized: "No shortcut set") }
        return side == .either ? String(localized: "Hold \(modifier.rawValue)")
            : String(localized: "Hold \(side.label) \(modifier.rawValue)")
    }

    init() {
        modifier = Modifier(rawValue: defaults.string(forKey: "modifier") ?? "") ?? .command
        side = Side(rawValue: defaults.string(forKey: "side") ?? "") ?? .either
        let stored = defaults.double(forKey: "delay")
        delay = (0.2...1.2).contains(stored) ? stored : 0.45
        speaks = defaults.bool(forKey: "speaks")
        voice = VoiceSource(rawValue: defaults.string(forKey: "voice") ?? "") ?? .oxford
        accent = Accent(rawValue: defaults.string(forKey: "accent") ?? "") ?? .american
        button = ButtonPlace(rawValue: defaults.string(forKey: "button") ?? "") ?? .word
        combo = defaults.bool(forKey: "combo")
        shortcut = try? JSONDecoder().decode(Shortcut.self, from: defaults.data(forKey: "shortcut") ?? Data())
        popup.place = button
        hotkey.fire = { [weak self] in self?.lookup() }
    }

    func configure() {
        hold.stop()
        hotkey.stop()
        message = ""
        feedback?.cancel()
        scan?.cancel()
        popup.close()
        speaker.stop()
        defer { updateMenu?() }
        guard enabled, !recording else { return }
        if combo {
            if let shortcut, !hotkey.register(shortcut) { message = String(localized: "Shortcut already in use") }
        } else {
            hold.start(modifier, side: side, delay: delay) { [weak self] in self?.lookup() }
        }
    }

    func beginRecording() {
        guard !recording else { return }
        recording = true
        configure()
        recorder = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53 { endRecording(); return nil }
            guard let key = Shortcut(event: event) else {
                message = String(localized: "Include ⌘, ⌥ or ⌃")
                return nil
            }
            guard hotkey.register(key) else {
                message = String(localized: "Shortcut already in use")
                return nil
            }
            shortcut = key
            endRecording()
            return nil
        }
    }

    func endRecording() {
        if let recorder { NSEvent.removeMonitor(recorder) }
        recorder = nil
        recording = false
        configure()
    }

    func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch { message = String(localized: "Login item: \(error.localizedDescription)") }
        launch = SMAppService.mainApp.status == .enabled
    }

    func requestScreen() {
        if !CGPreflightScreenCaptureAccess() { _ = CGRequestScreenCaptureAccess() }
        screenAllowed = CGPreflightScreenCaptureAccess()
        if !screenAllowed {
            screenRequested = true
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
        }
    }

    func reopen() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, error in
            if error == nil { DispatchQueue.main.async { NSApp.terminate(nil) } }
        }
    }

    func show(_ word: String, at rect: NSRect) {
        let play = { [weak self] in
            guard let self else { return }
            speaker.speak(word, source: voice, accent: accent)
        }
        popup.define(word, at: rect) { play() }
        if speaks { play() }
    }

    func lookup() {
        guard enabled, !recording else { return }
        screenAllowed = CGPreflightScreenCaptureAccess()
        let point = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }),
              let height = NSScreen.screens.first?.frame.height else { return }
        guard screenAllowed else {
            // Settings take the focus, so they open only once.
            if settingsOffered {
                popup.hint(String(localized: "Allow Screen Recording in Settings"), near: point, screen: screen.visibleFrame)
            } else {
                settingsOffered = true
                showSettings?()
            }
            return
        }
        let region = Region(point: point, screen: screen.frame, primaryHeight: height)
        feedback?.cancel()
        scan?.cancel()
        popup.close()
        speaker.stop()
        let activity = Activity.count
        let owner = NSWorkspace.shared.frontmostApplication?.processIdentifier
        scan = Task { @MainActor [weak self] in
            guard let self else { return }
            guard !Task.isCancelled else { return }
            let pending = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(350))
                guard !Task.isCancelled, Activity.count == activity else { return }
                self.popup.hint(String(localized: "Recognizing…"), near: point, screen: screen.visibleFrame)
            }
            feedback = pending
            defer { pending.cancel() }
            do {
                let hit = try await Recognition.scan(region)
                guard !Task.isCancelled else { return }
                guard Activity.count == activity, owner == NSWorkspace.shared.frontmostApplication?.processIdentifier else {
                    popup.close()
                    return
                }
                if let hit {
                    show(hit.word, at: hit.box.offsetBy(dx: region.frame.minX, dy: region.frame.minY))
                } else {
                    popup.hint(String(localized: "No text found"), near: point, screen: screen.visibleFrame)
                }
            } catch {
                guard !Task.isCancelled else { return }
                popup.hint(String(localized: "Lookup failed"), near: point, screen: screen.visibleFrame)
            }
        }
    }
}
