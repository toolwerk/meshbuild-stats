import Foundation

/// Hinweis im Popover und im Fenster auf ein Update (SPEC §4). Eine Menüleisten-App wird
/// selten beendet; ein geladenes Update steht deshalb dort, mit Knopf zum Neustart.
public struct UpdateNotice: Equatable, Sendable {
    public let version: String
    /// Geladen: ein Neustart setzt es ein. Sonst nur gefunden; Sparkles Fenster zeigt es.
    public let readyToInstall: Bool

    public init(version: String, readyToInstall: Bool) {
        self.version = version
        self.readyToInstall = readyToInstall
    }

    public var text: String {
        readyToInstall ? "Version \(version) ist bereit." : "Version \(version) ist verfügbar."
    }

    public var button: String { readyToInstall ? "Jetzt neu starten" : "Ansehen" }

    /// Planmäßig gefunden: „verfügbar“, außer ein geladenes Update wartet schon.
    public static func found(_ version: String, current: UpdateNotice?) -> UpdateNotice? {
        current?.readyToInstall == true ? current : UpdateNotice(version: version, readyToInstall: false)
    }

    /// Gesehen oder Sitzung zu Ende: Nur „verfügbar“ verschwindet, „bereit“ bleibt.
    public static func seen(current: UpdateNotice?) -> UpdateNotice? {
        current?.readyToInstall == true ? current : nil
    }
}

/// Ob Sparkle in diesem Bundle laufen darf (SPEC §7). Nur ein veröffentlichter Build hat
/// eine Build-Nummer über 0 (`scripts/release.sh`); ein eigener Build (`make install`,
/// `make run`) soll sich nicht durch das letzte Release ersetzen.
public enum UpdateConfig {
    public static func isEnabled(path: String, info: [String: Any]) -> Bool {
        guard path.hasSuffix(".app"),
              let feed = info["SUFeedURL"] as? String, feed.hasPrefix("https://"),
              let key = info["SUPublicEDKey"] as? String, !key.isEmpty, !key.hasPrefix("__"),
              let build = info["CFBundleVersion"] as? String, let number = Int(build), number > 0
        else { return false }
        return true
    }
}
