import SwiftUI
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    let model = Model()
    var item: NSStatusItem!
    private var settings: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Instance.replaceOthers()
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        model.showSettings = { [weak self] in self?.preferences() }
        model.updateMenu = { [weak self] in
            guard let self else { return }
            item.button?.image = NSImage(systemSymbolName: "text.magnifyingglass", accessibilityDescription: "WordLens")
            item.button?.appearsDisabled = !model.enabled
            item.button?.toolTip = "WordLens · " + model.status
        }
        model.configure()
        if !UserDefaults.standard.bool(forKey: "welcomed") || !model.message.isEmpty || (model.combo && model.shortcut == nil) {
            preferences()
            UserDefaults.standard.set(true, forKey: "welcomed")
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        preferences()
        return true
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        model.screenAllowed = CGPreflightScreenCaptureAccess()
        model.launch = SMAppService.mainApp.status == .enabled
    }

    func windowDidResignKey(_ notification: Notification) {
        if model.recording { model.endRecording() }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let title = NSMenuItem(title: model.trigger, action: nil, keyEquivalent: "")
        menu.addItem(title)
        menu.addItem(.separator())
        func add(_ name: String, _ action: Selector, _ key: String = "") {
            menu.addItem(withTitle: name, action: action, keyEquivalent: key).target = self
        }
        add(model.status, #selector(toggle))
        menu.items.last?.state = model.enabled ? .on : .off
        menu.addItem(.separator())
        add(String(localized: "Settings…"), #selector(preferences), ",")
        add(String(localized: "Quit WordLens"), #selector(quit), "q")
    }

    @objc func toggle() { model.enabled.toggle() }
    @objc func quit() { NSApp.terminate(nil) }
    @objc func preferences() {
        if settings == nil { settings = window(String(localized: "WordLens Settings"), SettingsView(model: model)) }
        present(settings)
    }

    private func present(_ window: NSWindow?) {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
    private func window<V: View>(_ title: String, _ view: V) -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = title
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        return window
    }
}

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
