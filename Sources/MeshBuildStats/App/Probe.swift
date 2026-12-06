#if DEBUG
import Foundation
import MeshBuildStatsCore

/// Textfassung des Stands für `make probe`.
@MainActor
enum Probe {
    static func describe(_ store: MeshStore) -> String {
        var lines = ["meshbuild: \(store.cli?.executable.path ?? "fehlt") \(store.cliVersion ?? "")"]
        if let error = store.error { lines.append("Fehler: \(error)") }
        guard let snapshot = store.snapshot else { return lines.joined(separator: "\n") }
        lines.append("Plätze frei: \(snapshot.freeSlots)/\(snapshot.totalSlots), weg: \(snapshot.awayCount)")
        lines.append("Zustand: \(Indicator.of(snapshot, unseenFailure: store.unseenFailure))")
        for machine in snapshot.machines {
            let chips = MachineChip.of(machine, in: snapshot).map { $0.label(now: .now) }
            let slots = machine.queue.map { "\($0.slots.free)/\($0.slots.total) frei" } ?? "-"
            lines.append("  \(machine.name): \(slots), fremd \(machine.otherBusy) \(chips)")
        }
        for job in snapshot.ownJobs {
            lines.append("  Auftrag \(job.commandID) \(job.info.label) [\(job.info.project)] \(job.info.state.rawValue) exit=\(job.info.exit.map(String.init) ?? "-") losgelöst=\(job.detached)")
        }
        return lines.joined(separator: "\n")
    }
}
#endif
