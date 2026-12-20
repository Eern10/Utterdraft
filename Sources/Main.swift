import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow!
    private var indicator: NSPanel!
    private var item: NSStatusItem!
    private var recordItem: NSMenuItem!
    private var studio: Studio!
    private var quitAfterSave = false
    private var appActivation: NSObjectProtocol?

    func applicationDidFinishLaunching(_ note: Notification) {
        let resources = Bundle.main.resourceURL!
        let engine = LocalEngine(executable: Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/whisper-cli"),
                                 model: resources.appendingPathComponent("ggml-base-q5_1.bin"))
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let qualityModel = base.appendingPathComponent("SkillType/Models/ggml-large-v3-turbo-q5_0.bin")
        studio = Studio(root: base.appendingPathComponent("Stilltype/Drafts", isDirectory: true),
                        engine: engine, qualityModel: qualityModel)
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 888, height: 592),
                          styleMask: [.titled,.closable,.resizable,.miniaturizable], backing: .buffered, defer: false)
        window.delegate = self
        window.title = "UtterDraft"
        window.isReleasedWhenClosed = false
        studio.applyAppearance = { NSApp.appearance = $0.appKit }
        NSApp.appearance = studio.appearance.appKit
        window.backgroundColor = .windowBackgroundColor
        window.contentViewController = NSHostingController(rootView: StudioView(app: studio))
        window.minSize = NSSize(width: 790, height: 586)
        window.center()
        window.setFrameAutosaveName("SkillTypeStudio")
        studio.showWindow = { [weak self] in self?.showStudio() }
        indicator = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 214, height: 46),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        indicator.isOpaque = false
        indicator.backgroundColor = .clear
        indicator.hasShadow = false
        indicator.ignoresMouseEvents = true
        indicator.hidesOnDeactivate = false
        indicator.level = .floating
        indicator.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        indicator.contentView = NSHostingView(rootView: RecordingIndicator(app: studio))
        appActivation = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            MainActor.assumeIsolated { self?.studio.applicationActivated(app.processIdentifier) }
        }
        createMenus()
        studio.reportActivity = { [weak self] phase in self?.updateMenu(phase) }
        studio.bindShortcut()
        showStudio()
    }

    @objc private func showStudio() {
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        positionRecordingBar()
    }

    @objc private func toggleRecording() { studio.toggle() }
    @objc private func trySample() { showStudio(); studio.trySample() }
    @objc private func importFile() { showStudio(); studio.pickAudio() }
    @objc private func preferences() { studio.page = .settings; showStudio() }

    private func menuItem(_ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: key)
        entry.target = self
        return entry
    }

    private func createMenus() {
        let bar = NSMenu()
        let appSection = NSMenuItem()
        bar.addItem(appSection)
        let appMenu = NSMenu()
        appMenu.addItem(menuItem("Preferences…", #selector(preferences), ","))
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide UtterDraft", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "Quit UtterDraft", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appSection.submenu = appMenu

        let file = NSMenu(title: "File")
        file.addItem(menuItem("Import Audio…", #selector(importFile), "o"))
        file.addItem(menuItem("Transcribe Sample", #selector(trySample)))
        file.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let fileItem = NSMenuItem(); fileItem.submenu = file; bar.addItem(fileItem)
        let edit = NSMenu(title: "Edit")
        for (title, action, key) in [("Undo","undo:","z"),("Redo","redo:","Z"),("Cut","cut:","x"),("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")] {
            edit.addItem(withTitle: title, action: Selector(action), keyEquivalent: key)
        }
        let editItem = NSMenuItem(); editItem.submenu = edit; bar.addItem(editItem)
        NSApp.mainMenu = bar

        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.addItem(menuItem("Open UtterDraft", #selector(showStudio)))
        recordItem = menuItem("Start recording", #selector(toggleRecording)); menu.addItem(recordItem)
        menu.addItem(menuItem("Preferences…", #selector(preferences)))
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit UtterDraft", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        updateMenu(.idle)
    }

    private func updateMenu(_ phase: Phase) {
        let symbol: String, title: String
        switch phase {
        case .recording: (symbol,title) = ("record.circle.fill"," Recording")
        case .recognizing: (symbol,title) = ("waveform"," Transcribing")
        case .permission: (symbol,title) = ("mic"," Awaiting access")
        case .idle: (symbol,title) = ("waveform","")
        }
        positionRecordingBar()
        item.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "UtterDraft")
        item.button?.title = title
        item.button?.toolTip = title.isEmpty ? "UtterDraft · Ready" : "UtterDraft ·" + title
        recordItem.title = phase == .recording ? "Finish recording" : "Start recording"
        recordItem.isEnabled = phase == .recording || phase == .idle
        if quitAfterSave && phase == .idle { NSApp.reply(toApplicationShouldTerminate: true) }
    }

    private func positionRecordingBar() {
        guard let studio, let indicator, let window else { return }
        let phase = studio.phase
        let activeWindow = NSApp.isActive && window.isKeyWindow && window.isVisible && window.attachedSheet == nil
        let recording = phase == .recording || phase == .recognizing
        guard studio.showRecordingBar, (recording || (phase == .idle && activeWindow)),
              let screen = (studio.external && recording ? NSScreen.main : window.screen) ?? NSScreen.main
        else { indicator.orderOut(nil); return }
        let area = screen.visibleFrame
        indicator.ignoresMouseEvents = phase != .idle
        indicator.setFrameOrigin(NSPoint(x: area.midX - indicator.frame.width / 2, y: area.minY + 18))
        indicator.orderFrontRegardless()
    }

    func windowDidBecomeKey(_ notification: Notification) { positionRecordingBar() }
    func windowDidResignKey(_ notification: Notification) {
        if studio.phase == .idle { indicator.orderOut(nil) }
    }
    func windowDidMove(_ notification: Notification) { positionRecordingBar() }
    func windowWillClose(_ notification: Notification) {
        if studio.phase == .idle { indicator.orderOut(nil) }
    }
    func applicationDidResignActive(_ notification: Notification) {
        if studio?.phase == .idle { indicator?.orderOut(nil) }
    }
    func applicationDidBecomeActive(_ notification: Notification) {
        if let studio, !studio.busy, !studio.shortcutOK || !studio.editShortcutOK { studio.bindShortcut() }
        positionRecordingBar()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showStudio(); return true
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if studio?.phase == .recognizing { quitAfterSave = true; return .terminateLater }
        studio?.stopForQuit()
        if let appActivation { NSWorkspace.shared.notificationCenter.removeObserver(appActivation) }
        return .terminateNow
    }
}

@main
struct SkillType {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
