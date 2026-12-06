import AppKit
import MeshBuildStatsCore
import Observation
import SwiftUI

/// Menüleisten-Symbol: Linksklick öffnet das Popover, Rechtsklick ein Kurzmenü (SPEC §3).
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let settings = AppSettings()
    private let isDemo: Bool
    private lazy var store = MeshStore(settings: settings, historyPath: isDemo ? nil : MeshStore.defaultHistoryPath())
    private lazy var notifier = Notifier(settings: settings)
    private lazy var widgets = WidgetBridge(store: store)

    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var settingsWindow: NSWindow?
    private var logWindows: [String: NSWindow] = [:]
    private var lastIcon: StatusIcon.Input?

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
            Task {
                store.start()
                while store.snapshot == nil && store.error == nil { try? await Task.sleep(for: .milliseconds(100)) }
                print(Probe.describe(store))
                exit(store.error == nil ? 0 : 1)
            }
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

        if isDemo {
            store.showDemo()
            return
        }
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

    // MARK: Symbol

    private func observeIcon() {
        withObservationTracking {
            updateIcon()
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeIcon() }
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

    /// Frische View bei jedem Öffnen, damit die Startseite neu gewählt wird.
    private func showPopover(page: PopoverPage? = nil) {
        guard let button = statusItem?.button else { return }
        if popover.isShown { popover.performClose(nil) }
        let actions = PopoverActions(
            openSettings: { [weak self] in self?.openSettings() },
            openLog: { [weak self] job in self?.openLog(job) })
        let controller = NSHostingController(rootView: PopoverView(store: store, page: page, actions: actions))
        controller.sizingOptions = .preferredContentSize
        popover.contentViewController = controller
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        store.popoverOpen = true
        NSApp.activate(ignoringOtherApps: true)
        popover.contentViewController?.view.window?.makeKey()
    }

    func popoverDidClose(_ notification: Notification) {
        store.popoverOpen = false
    }

    private func showMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Aktualisieren", action: #selector(refresh), keyEquivalent: "r").target = self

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
        menu.addItem(withTitle: "Einstellungen …", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Mesh Build Stats beenden", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        // Menü nur für diesen Klick anhängen, sonst fängt es auch den Linksklick ab.
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func refresh() { store.poke() }

    @objc private func setMode(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let mode = MenuBarMode(rawValue: raw) {
            settings.menuBarMode = mode
        }
    }

    @objc private func toggleLaunchAtLogin() { settings.launchAtLogin.toggle() }

    // MARK: Fenster

    @objc private func openSettings() {
        popover.performClose(nil)
        if settingsWindow == nil {
            let controller = NSHostingController(rootView: SettingsView(settings: settings, store: store))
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
