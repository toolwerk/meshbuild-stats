import Foundation
import MeshBuildStatsCore
import Observation
import Sparkle

/// Hält Sparkle für die Laufzeit der App (SPEC §7). Die veröffentlichte App prüft beim
/// Start und einmal am Tag gegen den Feed im Release `updates`, lädt eine neue Version im
/// Hintergrund und setzt sie beim Beenden ein. Weil eine Menüleisten-App selten beendet
/// wird, steht ein geladenes Update im Popover mit Knopf zum Neustart.
///
/// Debug-Builds und eigene Builds (Build-Nummer 0) bleiben still: Sie würden sich sonst
/// durch das letzte Release ersetzen (`UpdateConfig`).
@Observable
@MainActor
final class UpdaterController {
    @ObservationIgnored private var controller: SPUStandardUpdaterController?
    @ObservationIgnored private var bridge: SparkleBridge?
    @ObservationIgnored private var install: (() -> Void)?
    /// Was Popover und Fenster zu einem Update sagen, sonst nil.
    private(set) var notice: UpdateNotice?

    /// Spiegelt Sparkles eigene Einstellung (nicht in `AppSettings`), damit der Schalter
    /// sofort reagiert.
    var automaticallyChecks: Bool = false {
        didSet {
            guard let updater = controller?.updater,
                  updater.automaticallyChecksForUpdates != automaticallyChecks else { return }
            updater.automaticallyChecksForUpdates = automaticallyChecks
        }
    }

    init(bundle: Bundle = .main) {
        #if !DEBUG
        if UpdateConfig.isEnabled(path: bundle.bundlePath, info: bundle.infoDictionary ?? [:]) {
            let bridge = SparkleBridge(owner: self)
            self.bridge = bridge
            controller = SPUStandardUpdaterController(
                startingUpdater: true, updaterDelegate: bridge, userDriverDelegate: bridge)
        }
        #endif
        automaticallyChecks = controller?.updater.automaticallyChecksForUpdates ?? false
        if automaticallyChecks {
            controller?.updater.checkForUpdatesInBackground()
        }
    }

    var isAvailable: Bool { controller != nil }

    /// „Nach Updates suchen …“: Sparkles Fenster zeigt das Ergebnis.
    func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }

    /// Der Knopf im Hinweis.
    func act() {
        guard let notice else { return }
        if notice.readyToInstall, let install {
            install()
        } else {
            checkForUpdates()
        }
    }

    // MARK: Was Sparkle meldet

    /// Geladen; wird beim Beenden eingesetzt oder sofort mit `install`.
    fileprivate func downloaded(version: String, install: @escaping () -> Void) {
        self.install = install
        notice = UpdateNotice(version: version, readyToInstall: true)
    }

    /// Planmäßig gefunden, Sparkle überlässt uns den Hinweis. Ein geladenes Update bleibt.
    fileprivate func found(version: String) {
        guard notice?.readyToInstall != true else { return }
        notice = UpdateNotice(version: version, readyToInstall: false)
    }

    /// Gesehen oder Sitzung zu Ende: Nur „verfügbar“ verschwindet, „bereit“ bleibt.
    fileprivate func seen() {
        if notice?.readyToInstall != true { notice = nil }
    }
}

/// Delegate für Sparkle; Sparkle ruft auf dem Main Thread.
@MainActor
private final class SparkleBridge: NSObject, SPUUpdaterDelegate, @preconcurrency SPUStandardUserDriverDelegate {
    private weak var owner: UpdaterController?

    init(owner: UpdaterController) {
        self.owner = owner
    }

    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
                 immediateInstallationBlock immediateInstallHandler: @escaping () -> Void) -> Bool {
        owner?.downloaded(version: item.displayVersionString, install: immediateInstallHandler)
        return true
    }

    var supportsGentleScheduledUpdateReminders: Bool { true }

    /// Direkt nach dem Start darf Sparkles Fenster kommen; später läge es hinter allem,
    /// dann sagt es das Popover.
    func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        immediateFocus
    }

    func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if !handleShowingUpdate && !state.userInitiated {
            owner?.found(version: update.displayVersionString)
        }
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        owner?.seen()
    }

    func standardUserDriverWillFinishUpdateSession() {
        owner?.seen()
    }
}
