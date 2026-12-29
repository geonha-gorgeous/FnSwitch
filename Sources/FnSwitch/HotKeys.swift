import AppKit
import Carbon.HIToolbox

extension Slot {
    /// Physical ANSI number row. The hardware codes for 5 and 6 run in reverse order.
    var keyCode: UInt32 {
        switch self {
        case .one: UInt32(kVK_ANSI_1)
        case .two: UInt32(kVK_ANSI_2)
        case .three: UInt32(kVK_ANSI_3)
        case .four: UInt32(kVK_ANSI_4)
        case .five: UInt32(kVK_ANSI_5)
        case .six: UInt32(kVK_ANSI_6)
        }
    }
}

@MainActor
protocol ShortcutProvider: AnyObject {
    var onPress: ((Slot) -> Void)? { get set }
    func update(_ requested: Set<Slot>) -> [Slot: OSStatus]
    func stop()
}

/// Register exact chords with the system, without a keyboard monitor or Accessibility privileges.
@MainActor
final class HotKeys: ShortcutProvider {
    nonisolated static let signature: OSType = 0x466E_5377
    nonisolated static let modifier = UInt32(kEventKeyModifierFnMask)

    private var registrations: [Slot: EventHotKeyRef] = [:]
    private var handler: EventHandlerRef?
    private var down = Set<Slot>()
    var onPress: ((Slot) -> Void)?

    private func install() -> OSStatus {
        if handler != nil { return noErr }
        var types = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased)),
        ]
        let count = types.count
        return InstallEventHandler(
            GetEventDispatcherTarget(),
            { _, event, context in
                guard let event, let context else { return OSStatus(eventNotHandledErr) }
                var id = EventHotKeyID()
                let result = GetEventParameter(
                    event, EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID), nil,
                    MemoryLayout<EventHotKeyID>.size, nil, &id)
                guard result == noErr, id.signature == HotKeys.signature,
                    let slot = Slot(rawValue: Int(id.id))
                else { return OSStatus(eventNotHandledErr) }
                let instance = Unmanaged<HotKeys>.fromOpaque(context).takeUnretainedValue()
                let pressed = GetEventKind(event) == UInt32(kEventHotKeyPressed)
                return MainActor.assumeIsolated { instance.accept(slot, pressed: pressed) }
            }, count, &types, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    /// Keep unchanged registrations alive. A conflict affects only its own number.
    func update(_ requested: Set<Slot>) -> [Slot: OSStatus] {
        for slot in Set(registrations.keys).subtracting(requested) {
            if let ref = registrations.removeValue(forKey: slot) { UnregisterEventHotKey(ref) }
            down.remove(slot)
        }
        guard !requested.isEmpty else { return [:] }
        let code = install()
        guard code == noErr else { return Dictionary(uniqueKeysWithValues: requested.map { ($0, code) }) }
        var issues: [Slot: OSStatus] = [:]
        for slot in requested where registrations[slot] == nil {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: Self.signature, id: UInt32(slot.rawValue))
            let status = RegisterEventHotKey(
                slot.keyCode, Self.modifier, id, GetEventDispatcherTarget(),
                UInt32(kEventHotKeyExclusive), &ref)
            if status == noErr, let ref {
                registrations[slot] = ref
            } else {
                issues[slot] = status == noErr ? OSStatus(eventHotKeyInvalidErr) : status
            }
        }
        return issues
    }

    @discardableResult
    func accept(_ slot: Slot, pressed: Bool) -> OSStatus {
        guard registrations[slot] != nil else { return OSStatus(eventNotHandledErr) }
        if !pressed { down.remove(slot) } else if down.insert(slot).inserted { onPress?(slot) }
        return noErr
    }

    func stop() {
        _ = update([])
        if let handler { RemoveEventHandler(handler) }
        handler = nil
        down.removeAll()
    }
}
