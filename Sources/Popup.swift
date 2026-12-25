import Cocoa

// Takes the first click even though WordLens is not the active app.
private final class PlayButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

enum ButtonPlace: String, CaseIterable {
    case word, corner

    var label: String {
        switch self {
        case .word: return String(localized: "Next to Word")
        case .corner: return String(localized: "Top Right")
        }
    }
}

// The system's dictionary service closes its panel on every click outside the panel by calling close(),
// without asking the popover's delegate. Wrapping close() lets a click on the play button be exempt.
private enum PopoverClosing {
    static var refuses: (NSPopover) -> Bool = { _ in false }
    static let install: Void = {
        let selector = #selector(NSPopover.close)
        guard let method = class_getInstanceMethod(NSPopover.self, selector) else { return }
        typealias Close = @convention(c) (NSPopover, Selector) -> Void
        let original = unsafeBitCast(method_getImplementation(method), to: Close.self)
        let wrapped: @convention(block) (NSPopover) -> Void = { popover in
            if !refuses(popover) { original(popover, selector) }
        }
        method_setImplementation(method, imp_implementationWithBlock(wrapped))
    }()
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
    private var keptOpen = false
    var place = ButtonPlace.word { didSet { movePlayer() } }
    private var follower: Timer?
    // Replaced in tests.
    var frontApp: () -> pid_t? = { NSWorkspace.shared.frontmostApplication?.processIdentifier }
    private var cleanup: DispatchWorkItem?
    private var monitors = [Any]()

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
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        follower?.invalidate()
        follower = nil
        dictionary = nil
        keptOpen = false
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
        self.play = play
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
        PopoverClosing.install
        PopoverClosing.refuses = { [weak self] in self?.keepsOpen($0) ?? false }
        observe(NSPopover.didShowNotification) { popup, popover in
            if popup.dictionary === popover { popup.showPlayer() }
        }
        // Covers any dismissal by the system.
        observe(NSPopover.willCloseNotification) { popup, popover in
            if popup.dictionary === popover { popup.followDictionary() }
        }
        view.showDefinition(for: title, at: CGPoint(x: 0, y: -font.descender))
        // Clicks inside the panel arrive here too, because another process draws its content.
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: clicks, handler: { [weak self] _ in self?.clicked() }) {
            monitors.append(monitor)
        }
        // Clicks in the settings window.
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: clicks, handler: { [weak self] event in
            if let self, event.window !== player { clicked() }
            return event
        }) { monitors.append(monitor) }
    }

    private func clicked() {
        if let panel = dictionary?.contentViewController?.view.window, panel.isVisible,
           panel.frame.contains(NSEvent.mouseLocation) { return }
        let popover = keptOpen ? dictionary : nil
        anchor.orderOut(nil)
        followDictionary()
        popover?.close()  // The service asks only once.
    }

    private func observe(_ name: Notification.Name, _ action: @escaping (Popup, NSPopover) -> Void) {
        observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { [weak self] note in
            if let self, let popover = note.object as? NSPopover { action(self, popover) }
        })
    }

    // The system animates its panel differently for each kind of dismissal. The play button copies
    // the opacity, scale and position shown on screen, frame by frame, until the panel is gone.
    private func followDictionary() {
        guard follower == nil else { return }
        guard play != nil, let window = dictionary?.contentViewController?.view.window, window.windowNumber > 0,
              let first = Popup.onScreen(window.windowNumber) else { close(); return }
        let number = window.windowNumber
        // Distances from the panel's top left corner, which shrink with the panel.
        let origin = player.frame.origin
        let offset = CGPoint(x: player.frame.midX - window.frame.minX, y: player.frame.midY - window.frame.maxY)
        let deadline = ProcessInfo.processInfo.systemUptime + 0.6
        let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] _ in
            guard let self else { return }
            guard ProcessInfo.processInfo.systemUptime < deadline,
                  let state = Popup.onScreen(number), state.alpha > 0.01 else { close(); return }
            let scale = min(1, state.bounds.width / max(1, first.bounds.width))
            setPlayer(alpha: state.alpha, scale: scale)
            player.setFrameOrigin(NSPoint(x: origin.x + state.bounds.minX - first.bounds.minX + offset.x * (scale - 1),
                                          y: origin.y + first.bounds.minY - state.bounds.minY + offset.y * (scale - 1)))
        }
        follower = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    // NSWindow does not report values that are being animated by the window server.
    private static func onScreen(_ number: Int) -> (alpha: CGFloat, bounds: CGRect)? {
        guard let info = (CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(number)) as? [[String: Any]])?.first,
              info[kCGWindowIsOnscreen as String] as? Bool == true,
              let alpha = info[kCGWindowAlpha as String] as? CGFloat,
              let value = info[kCGWindowBounds as String] as? NSDictionary,
              let bounds = CGRect(dictionaryRepresentation: value) else { return nil }
        return (alpha, bounds)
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

    private func keepsOpen(_ popover: NSPopover) -> Bool {
        guard popover === dictionary, play != nil, follower == nil, player.isVisible,
              player.frame.contains(NSEvent.mouseLocation),
              CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .leftMouseDown) < 0.5 else { return false }
        keptOpen = true
        return true
    }

    @objc private func playClicked() { play?() }

    private func showPlayer() {
        guard play != nil, follower == nil, let window = dictionary?.contentViewController?.view.window else { return }
        setPlayer(alpha: 0, scale: 1)
        movePlayer()
        player.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup {
            $0.duration = 0.12
            player.animator().alphaValue = 1
        }
        observers.append(NotificationCenter.default.addObserver(forName: NSWindow.didResizeNotification, object: window,
                                                                 queue: nil) { [weak self] _ in self?.movePlayer() })
    }

    // Beside the highlighted word, or over the panel between the first heading and the scroll bar.
    private func movePlayer() {
        guard follower == nil, let view = dictionary?.contentViewController?.view, let window = view.window else { return }
        let size = player.frame.size
        switch place {
        case .word:
            let word = anchor.frame, gap: CGFloat = 6
            let limit = (anchor.screen ?? window.screen)?.frame.maxX ?? .infinity
            let right = word.maxX + gap
            player.setFrameOrigin(NSPoint(x: right + size.width <= limit ? right : word.minX - gap - size.width,
                                          y: word.midY - size.height / 2))
        case .corner:
            let panel = window.convertToScreen(view.convert(view.bounds, to: nil))
            player.setFrameOrigin(NSPoint(x: panel.maxX - 20 - size.width, y: panel.maxY - 28 - size.height / 2))
        }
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
