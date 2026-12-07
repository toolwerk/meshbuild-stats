import Foundation
import MeshBuildStatsCore
import Observation
import ServiceManagement

/// Anzeige-Modus der Menüleiste (SPEC §3).
enum MenuBarMode: String, CaseIterable, Identifiable {
    case icon, iconSlots, iconBars

    var id: String { rawValue }

    var label: String {
        switch self {
        case .icon: "Nur Symbol"
        case .iconSlots: "Symbol + freie Plätze"
        case .iconBars: "Symbol + Balken"
        }
    }
}

extension StartPage {
    var label: String {
        switch self {
        case .automatic: "Automatisch"
        case .jobs: "Aufträge"
        case .hosts: "Rechner"
        case .history: "Verlauf"
        }
    }
}

/// Einstellungen (SPEC §7), in UserDefaults.
@MainActor
@Observable
final class AppSettings {
    static let activeChoices: [TimeInterval] = [5, 10, 30]
    static let idleChoices: [TimeInterval] = [30, 60, 300]

    private let defaults: UserDefaults

    var menuBarMode: MenuBarMode { didSet { defaults.set(menuBarMode.rawValue, forKey: "menuBarMode") } }
    var startPage: StartPage { didSet { defaults.set(startPage.rawValue, forKey: "startPage") } }
    var useStateColor: Bool { didSet { defaults.set(useStateColor, forKey: "useStateColor") } }
    var showLocal: Bool { didSet { defaults.set(showLocal, forKey: "showLocal") } }
    var notifyDone: Bool { didSet { defaults.set(notifyDone, forKey: "notifyDone") } }
    var notifyFailed: Bool { didSet { defaults.set(notifyFailed, forKey: "notifyFailed") } }
    var notifyHosts: Bool { didSet { defaults.set(notifyHosts, forKey: "notifyHosts") } }
    var activeInterval: TimeInterval { didSet { defaults.set(activeInterval, forKey: "activeInterval") } }
    var idleInterval: TimeInterval { didSet { defaults.set(idleInterval, forKey: "idleInterval") } }
    var hotKeyEnabled: Bool { didSet { defaults.set(hotKeyEnabled, forKey: "hotKeyEnabled") } }

    var launchAtLogin: Bool {
        get {
            _ = launchAtLoginToggled
            return SMAppService.mainApp.status == .enabled
        }
        set {
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("Mesh Build Stats: Anmeldeobjekt nicht änderbar: \(error.localizedDescription)")
            }
            launchAtLoginToggled.toggle()
        }
    }
    /// Lässt Beobachter neu lesen, weil `launchAtLogin` nicht gespeichert wird.
    private var launchAtLoginToggled = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        menuBarMode = MenuBarMode(rawValue: defaults.string(forKey: "menuBarMode") ?? "") ?? .icon
        startPage = StartPage(rawValue: defaults.string(forKey: "startPage") ?? "") ?? .automatic
        useStateColor = defaults.object(forKey: "useStateColor") as? Bool ?? true
        showLocal = defaults.object(forKey: "showLocal") as? Bool ?? true
        notifyDone = defaults.object(forKey: "notifyDone") as? Bool ?? true
        notifyFailed = defaults.object(forKey: "notifyFailed") as? Bool ?? true
        notifyHosts = defaults.object(forKey: "notifyHosts") as? Bool ?? false
        let active = defaults.double(forKey: "activeInterval")
        activeInterval = Self.activeChoices.contains(active) ? active : 5
        let idle = defaults.double(forKey: "idleInterval")
        idleInterval = Self.idleChoices.contains(idle) ? idle : 60
        hotKeyEnabled = defaults.object(forKey: "hotKeyEnabled") as? Bool ?? true
    }
}
