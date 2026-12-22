import Cocoa

enum Modifier: String, CaseIterable {
    case command = "⌘ Command", option = "⌥ Option", control = "⌃ Control", shift = "⇧ Shift"

    var flag: CGEventFlags {
        switch self {
        case .command: return .maskCommand
        case .option: return .maskAlternate
        case .control: return .maskControl
        case .shift: return .maskShift
        }
    }

    // Virtual key codes from HIToolbox/Events.h.
    private var keys: (left: CGKeyCode, right: CGKeyCode) {
        switch self {
        case .command: return (55, 54)
        case .option: return (58, 61)
        case .control: return (59, 62)
        case .shift: return (56, 60)
        }
    }

    // The left/right bits in CGEventSource.flagsState are not always set, so the key state is read instead.
    func pressedSides(_ source: CGEventSourceStateID) -> Set<Side> {
        var sides = Set<Side>()
        if CGEventSource.keyState(source, key: keys.left) { sides.insert(.left) }
        if CGEventSource.keyState(source, key: keys.right) { sides.insert(.right) }
        return sides
    }
}

enum Side: String, CaseIterable {
    case either, left, right

    var label: String {
        switch self {
        case .either: return String(localized: "Either")
        case .left: return String(localized: "Left")
        case .right: return String(localized: "Right")
        }
    }
}

struct Hold {
    enum Phase { case ready, timing, blocked }
    private(set) var phase = Phase.ready
    private var start: TimeInterval = 0
    private var serial: UInt32 = 0

    // Never re-arm halfway through a chord, even if the other key was released.
    mutating func update(flags: CGEventFlags, target: Modifier, now: TimeInterval,
                         delay: TimeInterval, changes: UInt32, interrupted: Bool, age: TimeInterval = 0,
                         side: Side = .either, pressed: Set<Side> = []) -> Bool {
        let relevant = flags.intersection([.maskCommand, .maskAlternate, .maskControl, .maskShift, .maskSecondaryFn])
        guard relevant.contains(target.flag) else { phase = .ready; return false }
        guard relevant == target.flag, !interrupted else { phase = .blocked; return false }
        if side != .either {
            // The other key blocks until release. No key at all means the two states are briefly out of step.
            guard pressed.subtracting([side]).isEmpty else { phase = .blocked; return false }
            guard pressed.contains(side) else { return false }
        }
        switch phase {
        case .ready:
            start = now - min(0.05, age)
            serial = changes
            phase = .timing
        case .timing:
            guard changes == serial else { phase = .blocked; return false }
            if now - start >= delay { phase = .blocked; return true }
        case .blocked: break
        }
        return false
    }
}

struct Activity {
    static let types: [CGEventType] = [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
    static var count: UInt32 {
        types.reduce(UInt32(0)) { $0 &+ CGEventSource.counterForEventType(.combinedSessionState, eventType: $1) }
    }
}

final class HoldMonitor {
    private var hold = Hold()
    private var timer: Timer?
    private var activity: NSObjectProtocol?
    private let source = CGEventSourceStateID.combinedSessionState
    private var lastAction: UInt32 = 0
    private let readFlags: () -> CGEventFlags

    init(readFlags: @escaping () -> CGEventFlags = { CGEventSource.flagsState(.combinedSessionState) }) {
        self.readFlags = readFlags
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        hold = Hold()
    }

    // Sampling flags and event counts does not give us the user's typed characters.
    func start(_ modifier: Modifier, side: Side, delay: TimeInterval, fire: @escaping () -> Void) {
        stop()
        let timer = Timer(timeInterval: 0.04, repeats: true) { [weak self] _ in
            guard let self else { return }
            let flags = readFlags()
            guard flags.contains(modifier.flag) else {
                if hold.phase != .ready { hold = Hold() }
                return
            }
            if hold.phase == .blocked { return }
            let count = Activity.count
            let serial = CGEventSource.counterForEventType(self.source, eventType: .flagsChanged)
            let flagAge = CGEventSource.secondsSinceLastEventType(self.source, eventType: .flagsChanged)
            let interrupted = NSEvent.pressedMouseButtons != 0 || (hold.phase == .ready
                ? Activity.types.contains { type in
                    CGEventSource.counterForEventType(self.source, eventType: type) > 0 &&
                    CGEventSource.secondsSinceLastEventType(self.source, eventType: type) < min(flagAge, 0.06)
                }
                : count != lastAction)
            lastAction = count
            if hold.update(flags: flags, target: modifier, now: ProcessInfo.processInfo.systemUptime,
                           delay: delay, changes: serial, interrupted: interrupted, age: flagAge, side: side,
                           pressed: side == .either ? [] : modifier.pressedSides(self.source)) { fire() }
        }
        self.timer = timer
        // App Nap would slow the timer while a full-screen game covers everything.
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Watching the trigger key")
        timer.tolerance = 0.008
        RunLoop.main.add(timer, forMode: .common)
    }
}
