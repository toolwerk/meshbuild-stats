import Foundation
import MeshBuildStatsCore
import Observation
import WidgetKit

/// Gibt den Widgets den Stand (SPEC §8): schreibt `widgets.json` in die App Group, sobald
/// sich Plätze, eigene Aufträge oder der Verlauf ändern, und lädt dann die Timelines neu.
/// Ohne Team-Signatur gibt es keinen Container; dann bleibt es still.
@MainActor
final class WidgetBridge {
    private let store: MeshStore
    private var last: WidgetSnapshot?
    private var lastReload: Date = .distantPast
    /// Neu laden kostet Budget bei WidgetKit; reine Verlaufsänderungen höchstens so oft.
    static let historyReloadInterval: TimeInterval = 300

    init(store: MeshStore) {
        self.store = store
    }

    func start() {
        guard WidgetSnapshot.fileURL != nil else {
            NSLog("Mesh Build Stats: keine App Group, Widgets bleiben leer (Build ohne Team-Signatur?)")
            return
        }
        observe()
    }

    private func observe() {
        let snapshot = withObservationTracking {
            build()
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
        if let snapshot { write(snapshot) }
    }

    private func build() -> WidgetSnapshot? {
        guard let mesh = store.snapshot, let week = store.summary(.week) else { return nil }
        _ = store.unseenFailure
        return WidgetSnapshot.make(snapshot: mesh, unseenFailure: store.unseenFailure, week: week, now: .now)
    }

    private func write(_ snapshot: WidgetSnapshot) {
        var comparable = snapshot
        comparable.generatedAt = last?.generatedAt ?? snapshot.generatedAt
        guard comparable != last else { return }
        let stateChanged = last.map {
            $0.free != snapshot.free || $0.total != snapshot.total || $0.indicator != snapshot.indicator
                || $0.running != snapshot.running || $0.queuedCount != snapshot.queuedCount
        } ?? true
        do {
            try snapshot.write()
            #if DEBUG
            NSLog("Mesh Build Stats: Widget-Stand geschrieben (%d/%d frei)", snapshot.free, snapshot.total)
            #endif
        } catch {
            NSLog("Mesh Build Stats: Widget-Stand nicht schreibbar: \(error.localizedDescription)")
            return
        }
        last = snapshot
        if stateChanged || Date.now.timeIntervalSince(lastReload) >= Self.historyReloadInterval {
            lastReload = .now
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}
