import AppKit
import MeshBuildStatsCore
import Observation
import SwiftUI

/// Menüleisten-Symbol: Linksklick öffnet das Popover, Rechtsklick ein Kurzmenü (SPEC §3).
/// Die Übersicht gibt es auch als eigenes Fenster („Fenster öffnen“). Ohne sichtbares
/// Symbol (z. B. von Bartender verschluckt) öffnen ⌃⌥M und erneutes Öffnen der App dieses
/// Fenster (SPEC §3).
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
    private let settings = AppSettings()
    private let isDemo: Bool
    private lazy var store = MeshStore(settings: settings, historyPath: isDemo ? nil : MeshStore.defaultHistoryPath())
    private lazy var notifier = Notifier(settings: settings)
    private lazy var widgets = WidgetBridge(store: store)

    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var overviewWindow: NSWindow?
    private let hotKey = HotKey()
    private var settingsWindow: NSWindow?
    private var logWindows: [String: NSWindow] = [:]
    private var lastIcon: StatusIcon.Input?
    /// Erst nach Screenshots, Probe und Demo angelegt: Dort soll Sparkle nicht starten.
    private var updater: UpdaterController?

    override init() {
        #if DEBUG
        let environment = ProcessInfo.processInfo.environment
        isDemo = environment["MESHBUILDSTATS_DEMO"] != nil || environment["MESHBUILDSTATS_SCREENSHOTS"] != nil
        #else
        isDemo = false
        #endif
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if let directory = ProcessInfo.processInfo.environment["MESHBUILDSTATS_SCREENSHOTS"] {
            Screenshots(store: store, settings: settings).run(into: URL(filePath: directory))
            return
        }
        // Eine echte Abfrage, Ergebnis auf stdout, dann Ende (`make probe`).
        if ProcessInfo.processInfo.environment["MESHBUILDSTATS_PROBE"] != nil {
            Task { await Probe.run(store) }
            return
        }
        #endif
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.setAccessibilityLabel("Mesh Build Stats")
        }
        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self

        notifier.onOpen = { [weak self] in self?.showPopover(page: .jobs) }
        store.onEvent = { [weak self] event in self?.notifier.handle(event) }
        observeIcon()
        observeHotKey()

        if isDemo {
            store.showDemo()
            return
        }
        updater = UpdaterController()
        notifier.start()
        store.start()
        widgets.start()
    }

    /// `meshbuildstats://jobs`, `…://hosts` oder `…://history` aus einem Widget.
    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first(where: { $0.scheme == WidgetLink.scheme }) else { return }
        let page: PopoverPage = switch url.host() {
        case "hosts": .hosts
        case "history": .history
        default: .jobs
        }
        showPopover(page: page)
    }

    /// Doppelklick im Finder, Spotlight oder `open` bei laufender App.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPopover()
        return false
    }

    // MARK: Symbol

    private func observeIcon() {
        withObservationTracking {
            updateIcon()
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeIcon() }
        }
    }

    private func observeHotKey() {
        withObservationTracking {
            if settings.hotKeyEnabled {
                if !hotKey.register({ [weak self] in self?.toggleOverview() }) {
                    NSLog("Mesh Build Stats: \(HotKey.label) ist schon von einer anderen App belegt")
                }
            } else {
                hotKey.unregister()
            }
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeHotKey() }
        }
    }

    private func updateIcon() {
        let snapshot = store.snapshot
        let indicator = store.error != nil && snapshot == nil
            ? .unknown : Indicator.of(snapshot, unseenFailure: store.unseenFailure)
        let now = Date.now
        let progress = snapshot?.ownJobs
            .filter { $0.info.state == .running }
            .compactMap { store.takt(for: $0, now: now) }
            .max { $0.elapsed < $1.elapsed }?.progress
        let total = snapshot?.totalSlots ?? 0
        let free = snapshot?.freeSlots ?? 0
        let input = StatusIcon.Input(
            mode: settings.menuBarMode, indicator: indicator, colored: settings.useStateColor,
            free: free, total: total, progress: progress,
            busy: total > 0 ? Double(total - free) / Double(total) : 0)
        if input != lastIcon {
            statusItem.button?.image = StatusIcon.image(input)
            lastIcon = input
        }
        statusItem.button?.toolTip = tooltip(snapshot)
    }

    private func tooltip(_ snapshot: MeshSnapshot?) -> String {
        if let error = store.error { return "Mesh Build: \(error)" }
        guard let snapshot else { return "Mesh Build Stats" }
        let jobs = snapshot.ownJobs
        let running = jobs.filter { $0.info.state == .running }.count
        let queued = jobs.filter { $0.info.state == .queued }.count
        var parts = ["\(snapshot.freeSlots) von \(snapshot.totalSlots) Plätzen frei"]
        if running > 0 { parts.append("\(running) läuft") }
        if queued > 0 { parts.append("\(queued) wartet") }
        return "Mesh Build: " + parts.joined(separator: " · ")
    }

    // MARK: Klicks

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            showMenu()
        } else if popover.isShown {
            popover.performClose(nil)
        } else {
            showPopover()
        }
    }

    private var windowShown: Bool { overviewWindow?.isVisible == true }

    private func toggleOverview() {
        if popover.isShown {
            popover.performClose(nil)
        } else if windowShown {
            overviewWindow?.close()
        } else {
            showPopover()
        }
    }

    /// Steht das Symbol wirklich in der Menüleiste? macOS legt es auch an, wenn es keinen
    /// Platz bekommt (Fenster mit Höhe 0); dann hängt das Popover an nichts.
    private var buttonOnScreen: Bool {
        guard let window = statusItem?.button?.window, window.isVisible else { return false }
        return NSScreen.screens.contains { $0.frame.intersects(window.frame) }
    }

    /// Frische View bei jedem Öffnen, damit die Startseite neu gewählt wird. Ohne Symbol
    /// auf dem Bildschirm kommt stattdessen das Fenster.
    private func showPopover(page: PopoverPage? = nil) {
        guard let button = statusItem?.button else { return }
        guard buttonOnScreen else {
            openWindow(page: page)
            return
        }
        if popover.isShown { popover.performClose(nil) }
        let controller = NSHostingController(rootView: PopoverView(store: store, page: page, actions: overviewActions, updater: updater))
        controller.sizingOptions = .preferredContentSize
        popover.contentViewController = controller
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        updateOpen()
        NSApp.activate(ignoringOtherApps: true)
        popover.contentViewController?.view.window?.makeKey()
    }

    private var overviewActions: PopoverActions {
        PopoverActions(
            openSettings: { [weak self] in self?.openSettings() },
            openLog: { [weak self] job in self?.openLog(job) },
            openWindow: { [weak self] in self?.openWindow() })
    }

    /// Die Übersicht als normales Fenster: frei in Größe und Lage, die macOS sich merkt.
    private func openWindow(page: PopoverPage? = nil) {
        popover.performClose(nil)
        let window = overviewWindow ?? {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 640),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                  backing: .buffered, defer: true)
            window.title = "Mesh Build Stats"
            window.isReleasedWhenClosed = false
            window.contentMinSize = NSSize(width: PopoverView.width, height: 320)
            window.delegate = self
            window.center()
            window.setFrameAutosaveName("Overview")
            overviewWindow = window
            return window
        }()
        // Frische View wie beim Popover, damit die Startseite neu gewählt wird.
        if !window.isVisible || page != nil {
            let view = PopoverView(store: store, page: page, actions: overviewActions, updater: updater)
                .environment(\.overviewWindow, true)
            let controller = NSHostingController(rootView: view)
            controller.sizingOptions = []
            let frame = window.frame
            window.contentViewController = controller
            window.setFrame(frame, display: false)
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        updateOpen()
    }

    /// Schneller Takt, solange Popover oder Fenster offen sind (SPEC §2).
    private func updateOpen() {
        store.popoverOpen = popover.isShown || windowShown
    }

    func popoverDidClose(_ notification: Notification) {
        updateOpen()
    }

    func windowWillClose(_ notification: Notification) {
        guard (notification.object as? NSWindow) === overviewWindow else { return }
        store.popoverOpen = popover.isShown
    }

    private func showMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Aktualisieren", action: #selector(refresh), keyEquivalent: "r").target = self
        menu.addItem(withTitle: "Fenster öffnen", action: #selector(openWindowFromMenu), keyEquivalent: "").target = self

        let modeItem = NSMenuItem(title: "Anzeige", action: nil, keyEquivalent: "")
        let modeMenu = NSMenu()
        for mode in MenuBarMode.allCases {
            let item = NSMenuItem(title: mode.label, action: #selector(setMode(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mode.rawValue
            item.state = settings.menuBarMode == mode ? .on : .off
            modeMenu.addItem(item)
        }
        modeItem.submenu = modeMenu
        menu.addItem(modeItem)

        let loginItem = NSMenuItem(title: "Bei Anmeldung starten", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        loginItem.target = self
        loginItem.state = settings.launchAtLogin ? .on : .off
        menu.addItem(loginItem)

        menu.addItem(.separator())
        if updater?.isAvailable == true {
            menu.addItem(withTitle: "Nach Updates suchen …", action: #selector(checkForUpdates), keyEquivalent: "").target = self
        }
        menu.addItem(withTitle: "Einstellungen …", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Mesh Build Stats beenden", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        // Menü nur für diesen Klick anhängen, sonst fängt es auch den Linksklick ab.
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func refresh() { store.poke() }

    @objc private func openWindowFromMenu() { openWindow() }

    @objc private func setMode(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let mode = MenuBarMode(rawValue: raw) {
            settings.menuBarMode = mode
        }
    }

    @objc private func toggleLaunchAtLogin() { settings.launchAtLogin.toggle() }

    @objc private func checkForUpdates() { updater?.checkForUpdates() }

    // MARK: Fenster

    @objc private func openSettings() {
        popover.performClose(nil)
        if settingsWindow == nil {
            let controller = NSHostingController(rootView: SettingsView(settings: settings, store: store, updater: updater))
            controller.sizingOptions = .preferredContentSize
            let window = NSWindow(contentViewController: controller)
            window.title = "Einstellungen"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    private func openLog(_ job: OwnJob) {
        popover.performClose(nil)
        let window = logWindows[job.id] ?? {
            let controller = NSHostingController(rootView: LogView(store: store, job: job))
            let window = NSWindow(contentViewController: controller)
            window.title = "Log: \(job.info.label) auf \(job.hostLabel)"
            window.styleMask = [.titled, .closable, .resizable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 720, height: 480))
            window.center()
            logWindows[job.id] = window
            return window
        }()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
