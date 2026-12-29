import AppKit
import Carbon.HIToolbox

// This diagnostic never sends a key. Immediately release every unclaimed combination.
let before = NSWorkspace.shared.frontmostApplication?.processIdentifier
_ = NSApplication.shared.setActivationPolicy(.prohibited)
let instances = NSRunningApplication.runningApplications(withBundleIdentifier: "io.github.geonha-gorgeous.FnSwitch")
print("instances", instances.count)
for app in instances {
    print("location", app.bundleURL?.path ?? "", "active", app.isActive, "UI agent", app.activationPolicy == .accessory)
}
var claimed: [Int] = []
for (index, key) in [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6].enumerated() {
    let id = EventHotKeyID(signature: 0x466e_5141, id: UInt32(index + 1))
    var ref: EventHotKeyRef?
    let result = RegisterEventHotKey(
        UInt32(key), UInt32(kEventKeyModifierFnMask), id, GetEventDispatcherTarget(),
        UInt32(kEventHotKeyExclusive), &ref)
    if let ref { UnregisterEventHotKey(ref) }
    if result == eventHotKeyExistsErr {
        claimed.append(index + 1)
    } else if result != noErr {
        print("registration failed for", index + 1, result)
        exit(2)
    }
}
print("claimed Fn numbers", claimed)
print("front unchanged", NSWorkspace.shared.frontmostApplication?.processIdentifier == before)
