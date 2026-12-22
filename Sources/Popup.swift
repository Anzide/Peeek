import Cocoa

// Takes the first click even though WordLens is not the active app.
private final class PlayButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class Popup: NSObject {
    private let anchor: NSPanel = {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
        panel.isReleasedWhenClosed = false
        return panel
    }()
    private lazy var player: NSPanel = {
        let side: CGFloat = 24
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: side, height: side),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
        panel.isReleasedWhenClosed = false
        let effect = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: side, height: side))
        effect.material = .popover
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = side / 2
        effect.layer?.masksToBounds = true
        let button = PlayButton(frame: effect.bounds)
        button.isBordered = false
        button.image = NSImage(systemSymbolName: "speaker.wave.2.fill",
                               accessibilityDescription: String(localized: "Play pronunciation"))
        button.symbolConfiguration = .init(pointSize: 11, weight: .medium)
        button.contentTintColor = .controlAccentColor
        button.toolTip = String(localized: "Play pronunciation")
        button.target = self
        button.action = #selector(playClicked)
        effect.addSubview(button)
        let container = NSView(frame: effect.frame)
        container.wantsLayer = true
        container.addSubview(effect)
        panel.contentView = container
        return panel
    }()
    private var play: (() -> Void)?
    private var observers = [Any]()
    private weak var dictionary: NSPopover?
    private var follower: Timer?
    // Replaced in tests.
    var frontApp: () -> pid_t? = { NSWorkspace.shared.frontmostApplication?.processIdentifier }
    private var cleanup: DispatchWorkItem?
    private var monitor: Any?

    // Borderless full-screen games use window levels above ordinary panels, some even above the menu bar.
    // The dictionary panel takes its level from the anchor.
    private func raise() {
        let owner = frontApp()
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        let top = (windows ?? []).filter { $0[kCGWindowOwnerPID as String] as? pid_t == owner }
            .compactMap { $0[kCGWindowLayer as String] as? Int }.max() ?? 0
        let highest = Int(CGWindowLevelForKey(.maximumWindow))
        anchor.level = .init(min(highest - 1, max(NSWindow.Level.floating.rawValue, top + 1)))
        player.level = .init(min(highest, max(NSWindow.Level.popUpMenu.rawValue, anchor.level.rawValue + 1)))
    }

    func close() {
        cleanup?.cancel()
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        follower?.invalidate()
        follower = nil
        dictionary = nil
        if play != nil { player.orderOut(nil) }
        play = nil
        anchor.orderOut(nil)
    }

    // The OCR box height varies with the letters in the word, so the width decides the font size.
    static func title(_ word: String, fitting size: CGSize) -> NSAttributedString {
        func text(_ points: CGFloat) -> NSAttributedString {
            NSAttributedString(string: word, attributes: [.font: NSFont.systemFont(ofSize: points)])
        }
        let fitted = 100 * size.width / max(1, text(100).size().width)
        return text(max(9, min(fitted, size.height * 1.4)))
    }

    func define(_ word: String, at rect: NSRect, play: (() -> Void)? = nil) {
        close()
        let title = Popup.title(word, fitting: rect.size)
        let font = title.attribute(.font, at: 0, effectiveRange: nil) as! NSFont
        // AppKit clips the highlighted word to this view, so it must be larger than the text.
        var frame = rect
        frame.size.width = max(rect.width, ceil(title.size().width) + 4)
        frame.size.height = max(rect.height, ceil(title.size().height))
        frame.origin.y -= (frame.height - rect.height) / 2
        let view = NSView(frame: NSRect(origin: .zero, size: frame.size))
        anchor.contentView = view
        anchor.setFrame(frame, display: true)
        raise()
        anchor.orderFrontRegardless()
        // A panel from an earlier lookup can still be closing, so only this one counts.
        observe(NSPopover.willShowNotification) { popup, popover in popup.dictionary = popover }
        // Covers a click on the play button, Esc and any other dismissal by the system.
        observe(NSPopover.willCloseNotification) { popup, popover in
            if popup.dictionary === popover { popup.followDictionary() }
        }
        view.showDefinition(for: title, at: CGPoint(x: 0, y: -font.descender))
        // The dictionary panel handles its own dismissal. Our source window is click-through.
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.anchor.orderOut(nil)
            self?.followDictionary()
        }
        if let play { showPlayer(beside: frame, play) }
    }

    private func observe(_ name: Notification.Name, _ action: @escaping (Popup, NSPopover) -> Void) {
        observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { [weak self] note in
            if let self, let popover = note.object as? NSPopover { action(self, popover) }
        })
    }

    // The system animates its panel differently for each kind of dismissal. The play button copies
    // the opacity and scale shown on screen, frame by frame, until the panel is gone.
    private func followDictionary() {
        guard follower == nil else { return }
        guard play != nil, let window = dictionary?.contentViewController?.view.window, window.windowNumber > 0,
              let first = Popup.onScreen(window.windowNumber) else { close(); return }
        let number = window.windowNumber
        let deadline = ProcessInfo.processInfo.systemUptime + 0.6
        let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] _ in
            guard let self else { return }
            guard ProcessInfo.processInfo.systemUptime < deadline,
                  let state = Popup.onScreen(number), state.alpha > 0.01 else { close(); return }
            setPlayer(alpha: state.alpha, scale: min(1, state.width / max(1, first.width)))
        }
        follower = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    // NSWindow does not report values that are being animated by the window server.
    private static func onScreen(_ number: Int) -> (alpha: CGFloat, width: CGFloat)? {
        guard let info = (CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(number)) as? [[String: Any]])?.first,
              info[kCGWindowIsOnscreen as String] as? Bool == true,
              let alpha = info[kCGWindowAlpha as String] as? CGFloat,
              let bounds = info[kCGWindowBounds as String] as? [String: CGFloat],
              let width = bounds["Width"] else { return nil }
        return (alpha, width)
    }

    private func setPlayer(alpha: CGFloat, scale: CGFloat) {
        player.alphaValue = alpha
        guard let layer = player.contentView?.layer else { return }
        let middle = player.frame.width / 2
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.sublayerTransform = CATransform3DTranslate(CATransform3DScale(
            CATransform3DMakeTranslation(middle, middle, 0), scale, scale, 1), -middle, -middle, 0)
        CATransaction.commit()
    }

    @objc private func playClicked() { play?() }

    private func showPlayer(beside mark: NSRect, _ action: @escaping () -> Void) {
        play = action
        setPlayer(alpha: 1, scale: 1)
        let size = player.frame.size
        let screen = NSScreen.screens.first { $0.frame.intersects(mark) }?.visibleFrame ?? mark
        let right = mark.maxX + 8
        let x = right + size.width <= screen.maxX ? right : mark.minX - 8 - size.width
        player.setFrameOrigin(NSPoint(x: x, y: mark.midY - size.height / 2))
        player.orderFrontRegardless()
    }

    func hint(_ text: String, near point: NSPoint, screen: NSRect) {
        close()
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.sizeToFit()
        let size = NSSize(width: label.frame.width + 26, height: label.frame.height + 16)
        let effect = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        effect.material = .popover
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 12
        effect.layer?.masksToBounds = true
        label.setFrameOrigin(NSPoint(x: 13, y: 8))
        effect.addSubview(label)
        let x = min(max(point.x - size.width/2, screen.minX), screen.maxX - size.width)
        let y = max(screen.minY, min(point.y + 22, screen.maxY - size.height))
        anchor.contentView = effect
        anchor.setFrame(NSRect(origin: NSPoint(x: x, y: y), size: size), display: true)
        raise()
        anchor.orderFrontRegardless()
        let hide = DispatchWorkItem { [weak self] in self?.close() }
        cleanup = hide
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: hide)
    }
}
