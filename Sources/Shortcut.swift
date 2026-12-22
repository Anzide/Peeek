import Cocoa
import Carbon.HIToolbox

struct Shortcut: Codable, Equatable {
    let code: UInt32
    let flags: UInt32
    let label: String

    init?(event: NSEvent) {
        let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
        guard !mods.intersection([.command, .option, .control]).isEmpty,
              let key = event.characters(byApplyingModifiers: [])?.uppercased(), !key.isEmpty,
              key == " " || key.allSatisfy({$0.isLetter || $0.isNumber || $0.isPunctuation || $0.isMathSymbol})
        else { return nil }
        let parts: [(NSEvent.ModifierFlags, Int, String)] = [(.control, controlKey, "⌃"),
            (.option, optionKey, "⌥"), (.shift, shiftKey, "⇧"), (.command, cmdKey, "⌘")]
        let selected = parts.filter { mods.contains($0.0) }
        code = UInt32(event.keyCode)
        flags = selected.reduce(0) { $0 | UInt32($1.1) }
        label = selected.map { $0.2 }.joined() + (key == " " ? String(localized: "Space") : key)
    }
}

final class GlobalShortcut {
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    var fire: (() -> Void)?
    private let signature: OSType = 0x574C4E53

    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, data in
            guard let data else { return OSStatus(eventNotHandledErr) }
            let owner = Unmanaged<GlobalShortcut>.fromOpaque(data).takeUnretainedValue()
            var id = EventHotKeyID()
            guard GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                    nil, MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr,
                  id.signature == owner.signature else { return OSStatus(eventNotHandledErr) }
            owner.fire?()
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    func stop() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
    }
    func register(_ shortcut: Shortcut) -> Bool {
        stop()
        guard handler != nil else { return false }
        return RegisterEventHotKey(shortcut.code, shortcut.flags, EventHotKeyID(signature: signature, id: 1),
                                   GetApplicationEventTarget(), 0, &ref) == noErr
    }

    deinit {
        stop()
        if let handler { RemoveEventHandler(handler) }
    }
}
