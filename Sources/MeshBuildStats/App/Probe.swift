#if DEBUG
import Foundation
import MeshBuildStatsCore

/// Textfassung des Stands für `make probe`.
@MainActor
enum Probe {
    /// `MESHBUILDSTATS_PROBE=1`: eine Abfrage. Mit `MESHBUILDSTATS_PROBE_SECONDS=n` bleibt die
    /// App n Sekunden im aktiven Takt, meldet jedes Ereignis, liest am Ende das Log des
    /// jüngsten eigenen Auftrags und zeigt die gesehenen Dauern. `MESHBUILDSTATS_PROBE_RELEASE`
    /// = Kennung `<rechner>:<job>` bricht diesen losgelösten Auftrag über die App ab.
    static func run(_ store: MeshStore) async {
        let env = ProcessInfo.processInfo.environment
        let seconds = Double(env["MESHBUILDSTATS_PROBE_SECONDS"] ?? "") ?? 0
        store.onEvent = { event in print("Ereignis: \(event)") }
        store.popoverOpen = seconds > 0
        store.start()
        while store.snapshot == nil && store.error == nil { try? await Task.sleep(for: .milliseconds(100)) }
        print(describe(store))
        if let id = env["MESHBUILDSTATS_PROBE_RELEASE"] {
            if let job = store.snapshot?.ownJobs.first(where: { $0.commandID == id }) {
                print("Abbrechen \(id): \(await store.release(job) ?? "ok")")
            } else {
                print("Abbrechen \(id): Auftrag nicht gefunden")
            }
        }
        let end = Date.now.addingTimeInterval(seconds)
        var last = ""
        while Date.now < end {
            try? await Task.sleep(for: .seconds(1))
            let line = (store.snapshot?.ownJobs ?? []).filter(\.isActive)
                .map { "\($0.commandID) \($0.info.state.rawValue) \(store.takt(for: $0, now: .now).map { "Takt üblich \(Format.duration($0.usual))" } ?? "ohne Takt")" }
                .joined(separator: " | ")
            if line != last { print("aktiv: \(line.isEmpty ? "-" : line)"); last = line }
        }
        if seconds > 0 {
            print(describe(store))
            for run in store.recentRuns.values.sorted(by: { $0.arrival < $1.arrival }) {
                print("Verlauf \(run.id) \(run.label) dauer=\(run.duration.map(Format.duration) ?? "-") warten=\(run.waited.map(Format.duration) ?? "-") exit=\(run.exit.map(String.init) ?? "-")")
            }
            if let job = store.snapshot?.ownJobs.max(by: { $0.info.job < $1.info.job }) {
                switch await store.logs(job) {
                case .success(let logs): print("Log \(job.commandID): \(logs.output.count) Zeichen, Zustand \(logs.info.state.rawValue)")
                case .failure(let error): print("Log \(job.commandID): Fehler \(error.message)")
                }
                print("Ergebnisordner: \(store.resultFolders[job.id]?.lastPathComponent ?? "-")")
            }
        }
        exit(store.error == nil ? 0 : 1)
    }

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
