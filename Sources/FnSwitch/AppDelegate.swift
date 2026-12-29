import AppKit
import Carbon.HIToolbox
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private var status: NSStatusItem!
    private let menu = NSMenu()
    private var window: NSWindow?
    private var model: Model!
    private var refreshTask: Task<Void, Never>?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let event = NSAppleEventManager.shared().currentAppleEvent
        let login = event?.paramDescriptor(forKeyword: AEKeyword(keyAELaunchedAsLogInItem)) != nil
        model = Model()
        configureEditingMenu()
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.font = .systemFont(ofSize: 14, weight: .semibold)
        status.button?.setAccessibilityLabel("FnSwitch")
        menu.delegate = self
        status.menu = menu
        model.changed = { [weak self] in self?.updateIndicator() }
        updateIndicator()
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(resume), name: NSWorkspace.didWakeNotification, object: nil)
        if !login && !CommandLine.arguments.contains("--background") { show() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        refreshTask?.cancel()
        model?.stop()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    @objc private func resume() {
        model.stop()
        model.register()
    }

    private func updateIndicator() {
        let issue = !model.conflicts.isEmpty || model.error != nil
        status.button?.title = issue ? "fn !" : (model.settings.enabled ? "fn" : "fn Ⅱ")
        status.button?.toolTip = model.error ?? (issue ? L10n.text("menu.alert") : "FnSwitch")
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.autoenablesItems = false
        menu.addItem(item(L10n.text("menu.preferences"), #selector(preferences), key: ","))
        if model.error != nil || !model.conflicts.isEmpty {
            let note = item(L10n.text("menu.error"), #selector(preferences))
            menu.addItem(note)
        }
        menu.addItem(.separator())
        for slot in Slot.allCases {
            let target = model.settings[slot]
            let name = target.map { model.label($0) } ?? L10n.text("menu.choose")
            let title = name.count > 43 ? String(name.prefix(42)) + "…" : name
            let row = item("Fn + \(slot.rawValue)    \(title)", #selector(selectSlot(_:)))
            row.tag = slot.rawValue
            row.toolTip = name
            row.isEnabled = target != nil || !model.readFailed
            menu.addItem(row)
        }
        menu.addItem(.separator())
        let enabled = model.settings.enabled
        let toggle = item(enabled ? L10n.text("menu.pause") : L10n.text("menu.resume"), #selector(toggleKeys))
        toggle.isEnabled = !model.readFailed
        menu.addItem(toggle)
        menu.addItem(item(L10n.text("menu.quit"), #selector(quit), key: "q"))
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: key)
        entry.target = self
        return entry
    }

    @objc private func preferences() { show() }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func toggleKeys() { model.setEnabled(!model.settings.enabled) }

    @objc private func selectSlot(_ sender: NSMenuItem) {
        guard let slot = Slot(rawValue: sender.tag) else { return }
        if model.settings[slot] != nil { model.launch(slot) } else { show(slot) }
    }

    private func show(_ slot: Slot? = nil) {
        if window == nil {
            let view = MainView(model: model)
            let controller = NSHostingController(rootView: view)
            controller.sizingOptions = []
            let panel = PreferencesWindow(contentViewController: controller)
            panel.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            panel.title = "FnSwitch"
            panel.isReleasedWhenClosed = false
            panel.setContentSize(NSSize(width: 620, height: 524))
            panel.contentMinSize = NSSize(width: 320, height: 404)
            panel.animationBehavior = .none
            panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            panel.center()
            panel.setFrameAutosaveName("FnSwitchPreferences")
            panel.delegate = self
            panel.zoomAction = { [weak self] step in
                guard let model = self?.model else { return }
                model.zoom = step == 0 ? 1 : max(1, min(2, model.zoom + step))
            }
            window = panel
        }
        if let slot { model.edit(slot) }
        model.syncLogin()
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in await self?.model.refreshNames() }
        if NSApp.isHidden { NSApp.unhide(nil) }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        refreshTask?.cancel()
        model.editing = nil
    }

    func windowDidBecomeKey(_ notification: Notification) { model.syncLogin() }

    /// LSUIElement apps need an Edit menu to support standard paste, undo, and selection in text fields.
    private func configureEditingMenu() {
        let bar = NSMenu()
        let app = NSMenu(title: "FnSwitch")
        app.addItem(item(L10n.text("menu.preferences"), #selector(preferences), key: ","))
        app.addItem(item(L10n.text("menu.quit"), #selector(quit), key: "q"))
        let appRoot = NSMenuItem()
        appRoot.submenu = app
        bar.addItem(appRoot)
        let edit = NSMenu(title: L10n.text("menu.edit"))
        for (name, action, key) in [
            (L10n.text("menu.undo"), "undo:", "z"), (L10n.text("menu.redo"), "redo:", "Z"),
            (L10n.text("menu.cut"), "cut:", "x"), (L10n.text("menu.copy"), "copy:", "c"),
            (L10n.text("menu.paste"), "paste:", "v"), (L10n.text("menu.selectAll"), "selectAll:", "a"),
        ] {
            edit.addItem(withTitle: name, action: Selector(action), keyEquivalent: key)
        }
        let editRoot = NSMenuItem()
        editRoot.submenu = edit
        bar.addItem(editRoot)
        NSApp.mainMenu = bar
    }
}

@MainActor
private final class PreferencesWindow: NSWindow {
    var zoomAction: ((CGFloat) -> Void)?
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting([.capsLock, .shift])
        if modifiers == .command {
            switch event.charactersIgnoringModifiers {
            case "w":
                performClose(nil)
                return true
            case "=", "+":
                zoomAction?(0.25)
                return true
            case "-":
                zoomAction?(-0.25)
                return true
            case "0":
                zoomAction?(0)
                return true
            default: break
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}
