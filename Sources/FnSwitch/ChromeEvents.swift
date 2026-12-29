import AppKit
import Carbon

/// Native events from Google Chrome's installed scripting.sdef. No arbitrary script evaluation,
/// browser extensions, accessibility permission, or debugging port.
struct ChromeEvents: Sendable {
    typealias Descriptor = NSAppleEventDescriptor
    let pid: pid_t

    enum Field: String {
        case id = "ID  "
        case mode = "mode"
        case windowName = "GNam"
        case title = "pnam"
        case address = "URL "
        case current = "acTI"
        case minimized = "pmnd"
        case index = "pidx"

        var code: UInt32 { rawValue.utf8.reduce(0) { ($0 << 8) | UInt32($1) } }
    }

    /// The UI may prompt only from the Chrome picker. Hotkeys and diagnostics never prompt.
    func authorize(ask: Bool) throws {
        let target = Descriptor(processIdentifier: pid)
        let status = AEDeterminePermissionToAutomateTarget(
            target.aeDesc, UInt32(typeWildCard), UInt32(typeWildCard), ask)
        if status != noErr { throw Self.issue(status) }
    }

    static func issue(_ status: Int32) -> Issue {
        switch Int(status) {
        case -1743: .chromeDenied
        case -1744: .chromeNeedsPermission
        case -600, -609: .chromeStopped
        case -1712: .chromeTimeout
        case -1728, -1719, -10006: .chromeMissingTab
        case -128: .chromeDenied
        default: .chromeRead
        }
    }

    private func specifier(
        _ type: UInt32, form: Int, key: Descriptor, in parent: Descriptor
    ) throws -> Descriptor {
        let object = Descriptor.record()
        object.setDescriptor(Descriptor(typeCode: type), forKeyword: UInt32(keyAEDesiredClass))
        object.setDescriptor(Descriptor(enumCode: UInt32(form)), forKeyword: UInt32(keyAEKeyForm))
        object.setDescriptor(key, forKeyword: UInt32(keyAEKeyData))
        object.setDescriptor(parent, forKeyword: UInt32(keyAEContainer))
        guard let result = object.coerce(toDescriptorType: UInt32(typeObjectSpecifier)) else { throw Issue.chromeRead }
        return result
    }

    private func all(_ type: UInt32, in parent: Descriptor) throws -> Descriptor {
        guard
            let ordinal = Descriptor(
                descriptorType: UInt32(typeAbsoluteOrdinal), data: Descriptor(enumCode: UInt32(kAEAll)).data)
        else { throw Issue.chromeRead }
        return try specifier(type, form: formAbsolutePosition, key: ordinal, in: parent)
    }

    private func window(_ id: String) throws -> Descriptor {
        try specifier(UInt32(cWindow), form: formUniqueID, key: Descriptor(string: id), in: .null())
    }

    private func send(_ field: Field, of container: Descriptor, value: Descriptor? = nil) throws -> Descriptor {
        try Task.checkCancellation()
        let property = try specifier(
            UInt32(cProperty), form: formPropertyID, key: Descriptor(typeCode: field.code), in: container)
        let target = pid == getpid() ? Descriptor.currentProcess() : Descriptor(processIdentifier: pid)
        let event = Descriptor(
            eventClass: UInt32(kAECoreSuite), eventID: UInt32(value == nil ? kAEGetData : kAESetData),
            targetDescriptor: target, returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID))
        event.setParam(property, forKeyword: UInt32(keyDirectObject))
        if let value { event.setParam(value, forKeyword: UInt32(keyAEData)) }
        let reply: Descriptor
        do {
            reply = try event.sendEvent(
                options: [
                    .waitForReply, .neverInteract, .dontRecord, .init(rawValue: UInt(kAEDoNotPromptForUserConsent)),
                ],
                timeout: 2)
        } catch { throw Self.issue(Int32(truncatingIfNeeded: (error as NSError).code)) }
        if let status = reply.paramDescriptor(forKeyword: UInt32(keyErrorNumber))?.int32Value, status != noErr {
            throw Self.issue(status)
        }
        if let result = reply.paramDescriptor(forKeyword: UInt32(keyDirectObject)) { return result }
        guard value != nil else { throw Issue.chromeRead }
        return .null()
    }

    private func strings(_ field: Field, of objects: Descriptor) throws -> [String] {
        let values = try send(field, of: objects)
        guard values.descriptorType == UInt32(typeAEList) else {
            if let text = values.stringValue { return [text] }
            throw Issue.chromeRead
        }
        return try (0..<values.numberOfItems).map { position in
            guard let item = values.atIndex(position + 1) else { throw Issue.chromeRead }
            if let text = item.stringValue { return text }
            if field == .title || field == .address { return "" }
            throw Issue.chromeRead
        }
    }

    func windows() throws -> [String] {
        try strings(.id, of: all(UInt32(cWindow), in: .null()))
    }

    func text(_ field: Field, window id: String) throws -> String {
        guard let value = try send(field, of: window(id)).stringValue else { throw Issue.chromeRead }
        return value
    }

    func selectedIndex(_ id: String) throws -> Int {
        Int(try send(.current, of: window(id)).int32Value)
    }

    func tabs(_ field: Field, window id: String) throws -> [String] {
        // CrTb = Chrome tab. A single list request per field works for large windows.
        try strings(field, of: all(0x4372_5462, in: window(id)))
    }

    func select(_ index: Int, window id: String) throws {
        guard let number = Int32(exactly: index), number > 0 else { throw Issue.chromeMissingTab }
        _ = try send(.current, of: window(id), value: Descriptor(int32: number))
    }

    func raise(_ id: String) throws {
        let object = try window(id)
        if try send(.minimized, of: object).booleanValue {
            _ = try send(.minimized, of: object, value: Descriptor(boolean: false))
        }
        _ = try send(.index, of: object, value: Descriptor(int32: 1))
    }
}
