import Foundation
import MeshBuildStatsCore
@preconcurrency import UserNotifications

/// Mitteilungen (SPEC §6). Text ohne Logzeilen.
@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    private let settings: AppSettings
    /// Klick auf eine Mitteilung.
    var onOpen: (() -> Void)?
    /// Kurze Läufe sieht man im Terminal.
    static let minimumDuration: TimeInterval = 60

    init(settings: AppSettings) {
        self.settings = settings
        super.init()
    }

    private var center: UNUserNotificationCenter? {
        // Ohne Bundle (z. B. als Test-Host) gibt es kein Mitteilungszentrum.
        Bundle.main.bundleIdentifier == nil ? nil : UNUserNotificationCenter.current()
    }

    func start() {
        guard let center else { return }
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { _, error in
            if let error { NSLog("Mesh Build Stats: Mitteilungen nicht erlaubt: \(error.localizedDescription)") }
        }
    }

    func handle(_ event: MeshStore.StoreEvent) {
        switch event {
        case .finished(let run):
            guard let exit = run.exit else { return }
            let place = run.host ?? "diesem Mac"
            let time = run.duration.map { " nach \(Format.duration($0))" } ?? ""
            if exit == 0 {
                guard settings.notifyDone, run.detached || (run.duration ?? 0) >= Self.minimumDuration else { return }
                post(id: run.id, title: "\(run.label) fertig", body: "\(run.project) auf \(place) · grün\(time).")
            } else {
                guard settings.notifyFailed else { return }
                post(id: run.id, title: "\(run.label) gescheitert", body: "\(run.project) auf \(place) · Exit \(exit)\(time). Klick zeigt die Aufträge.")
            }
        case .hostChanged(let name, let chip):
            guard settings.notifyHosts else { return }
            let text: (String, String)? = switch chip {
            case .away: ("\(name) antwortet nicht", "Die letzten Werte bleiben stehen.")
            case .drained: ("\(name) ist geleert", "Nimmt keine neuen Aufträge an. Laufende enden normal.")
            case .shortOfDisk: ("\(name) nimmt nichts mehr an", "Weniger Platz als die Reserve. Wartende Aufträge starten noch.")
            case .outdated, .off: nil
            }
            guard let text else { return }
            post(id: "host-\(name)", title: text.0, body: text.1)
        }
    }

    private func post(id: String, title: String, body: String) {
        guard let center else { return }
        let content = UNMutableNotificationContent()
        content.title = SafeText.printable(title)
        content.body = SafeText.printable(body)
        content.sound = .default
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        await MainActor.run { onOpen?() }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
