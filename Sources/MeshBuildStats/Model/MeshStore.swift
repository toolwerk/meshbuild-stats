import Foundation
import MeshBuildStatsCore
import Observation

/// Fragt `meshbuild` im Takt ab, hält den Stand und führt den Verlauf (SPEC §2, §5).
@MainActor
@Observable
final class MeshStore {
    private(set) var snapshot: MeshSnapshot?
    /// Grund, warum die letzte Abfrage scheiterte; die letzten Werte bleiben stehen.
    private(set) var error: String?
    private(set) var cli: MeshBuildCLI?
    /// `meshbuild version`, z. B. `meshbuild 0.1.0 (901bbd8)`.
    private(set) var cliVersion: String?
    private(set) var isRefreshing = false
    /// Ein eigener Auftrag ist gescheitert, und das Popover war seitdem nicht offen.
    private(set) var unseenFailure = false
    /// Übliche Dauern je Projekt und Auftrag (für die Takt-Marke).
    private(set) var durations: [String: [TimeInterval]] = [:]
    /// Ergebnisordner fertiger Aufträge auf Baurechnern.
    private(set) var resultFolders: [String: URL] = [:]
    /// Ändert sich, wenn neue Läufe im Verlauf stehen (für die Seite „Verlauf“).
    private(set) var historyRevision = 0
    /// Ältester Eintrag im Verlauf, für „aufgezeichnet seit“.
    private(set) var recordedSince: Date?
    private(set) var isDemo = false

    var popoverOpen = false {
        didSet {
            if popoverOpen {
                unseenFailure = false
                // Neu takten: Der ruhige Takt schliefe sonst bis zu einigen Minuten weiter.
                poke()
            }
        }
    }

    let settings: AppSettings
    let history: HistoryStore?
    var onEvent: ((StoreEvent) -> Void)?

    private var tracker: JobTracker
    private var loop: Task<Void, Never>?
    private let home = FileManager.default.homeDirectoryForCurrentUser

    enum StoreEvent {
        case finished(RunRecord)
        case hostChanged(name: String, chip: MachineChip)
    }

    init(settings: AppSettings, historyPath: String? = MeshStore.defaultHistoryPath()) {
        self.settings = settings
        self.tracker = JobTracker(maxGap: 2 * AppSettings.idleChoices.max()!)
        var store: HistoryStore?
        do {
            store = try HistoryStore(path: historyPath)
        } catch {
            NSLog("Mesh Build Stats: \(error)")
        }
        history = store
    }

    static func defaultHistoryPath() -> String? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let dir = base.appending(path: "MeshBuildStats")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "history.sqlite").path
    }

    // MARK: Takt

    func start() {
        cli = MeshBuildCLI.locate()
        recordedSince = try? history?.firstRecord()
        poke()
    }

    private func loadVersion(_ cli: MeshBuildCLI) async {
        if let result = try? await cli.run(["version"], timeout: 5), result.succeeded {
            cliVersion = String(decoding: result.stdout, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    /// Sofort abfragen und den Takt neu beginnen.
    func poke() {
        guard !isDemo else { return }
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.refresh()
                try? await Task.sleep(for: .seconds(self.interval))
            }
        }
    }

    /// Kurz, solange das Popover offen ist oder ein eigener Auftrag läuft oder wartet.
    var interval: TimeInterval {
        let active = popoverOpen || (snapshot?.ownJobs.contains(where: \.isActive) ?? false)
        return active ? settings.activeInterval : settings.idleInterval
    }

    /// Läuft schon eine Abfrage, folgt ihr genau eine weitere, damit ein Klick auf
    /// Aktualisieren oder ein Abbrechen nicht in einer älteren Antwort untergeht.
    func refresh() async {
        guard !isDemo else { return }
        guard !isRefreshing else {
            refreshAgain = true
            return
        }
        repeat {
            refreshAgain = false
            await performRefresh()
        } while refreshAgain
    }

    private var refreshAgain = false

    private func performRefresh() async {
        guard let cli else {
            cli = MeshBuildCLI.locate()
            if cli == nil {
                error = "meshbuild nicht gefunden (~/.cargo/bin, /opt/homebrew/bin, /usr/local/bin)"
                return
            }
            return await performRefresh()
        }
        isRefreshing = true
        defer { isRefreshing = false }
        if cliVersion == nil { await loadVersion(cli) }

        async let all = cli.run(["status", "--all", "--json"])
        async let local = localAnswer(cli)
        let localAnswer = await local
        let now = Date.now
        let status: StatusAll
        do {
            let result = try await all
            guard result.succeeded else {
                error = result.timedOut ? "meshbuild antwortet nicht (Zeitgrenze)"
                    : MeshJSON.failure(stdout: result.stdout, stderr: result.stderr) ?? "meshbuild endete mit \(result.status)"
                return
            }
            status = try MeshJSON.statusAll(result.stdout)
        } catch {
            self.error = "Antwort von meshbuild nicht lesbar: \(error.localizedDescription)"
            return
        }
        error = nil
        apply(MeshSnapshot.merge(previous: snapshot, status: status, local: localAnswer,
                                 detached: readDetached(), now: now), now: now)
    }

    private func localAnswer(_ cli: MeshBuildCLI) async -> LocalAnswer {
        guard settings.showLocal else { return .hidden }
        // Ohne laufenden Dienst würde `status` ihn starten; das soll die App nicht.
        guard FileManager.default.fileExists(atPath: home.appending(path: ".meshbuild/sock").path) else { return .off }
        do {
            let result = try await cli.run(["status", "--json"], timeout: 5)
            guard result.succeeded else {
                return .failed(MeshJSON.failure(stdout: result.stdout, stderr: result.stderr) ?? "keine Antwort")
            }
            return .queue(try MeshJSON.queue(result.stdout))
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    private func apply(_ next: MeshSnapshot, now: Date) {
        let previous = snapshot
        snapshot = next
        let update = tracker.observe(next, now: now)
        do {
            try history?.save(update)
        } catch {
            NSLog("Mesh Build Stats: \(error)")
        }
        if !update.runs.isEmpty {
            historyRevision += 1
            if recordedSince == nil { recordedSince = try? history?.firstRecord() }
        }
        for case .finished(let record) in update.events {
            // Selbst abgebrochen: endet mit 125, ist aber kein Scheitern.
            if released.remove(record.id) != nil { continue }
            if record.exit.map({ $0 != 0 }) == true, !popoverOpen { unseenFailure = true }
            onEvent?(.finished(record))
        }
        if let previous { reportHostChanges(from: previous, to: next) }
        loadDurations(for: next)
        loadRecentRuns(now: now)
        findResultFolders(for: next)
    }

    /// Neue Hinweise an Rechnern (weg, geleert, Platte knapp), je Zustandswechsel einmal.
    private func reportHostChanges(from old: MeshSnapshot, to new: MeshSnapshot) {
        for machine in new.buildHosts {
            guard let before = old.machines.first(where: { $0.id == machine.id }) else { continue }
            let oldChips = Set(MachineChip.of(before, in: old).map(Self.kind))
            for chip in MachineChip.of(machine, in: new) where !oldChips.contains(Self.kind(chip)) {
                switch chip {
                case .away, .drained, .shortOfDisk: onEvent?(.hostChanged(name: machine.name, chip: chip))
                case .outdated, .off: break
                }
            }
        }
    }

    private static func kind(_ chip: MachineChip) -> String {
        switch chip {
        case .away: "away"
        case .drained: "drained"
        case .shortOfDisk: "disk"
        case .outdated: "outdated"
        case .off: "off"
        }
    }

    static func durationKey(project: String, label: String) -> String { project + "\u{1F}" + label }

    private func loadDurations(for snapshot: MeshSnapshot) {
        guard let history else { return }
        var result: [String: [TimeInterval]] = [:]
        for job in snapshot.ownJobs where job.info.state == .running {
            let key = Self.durationKey(project: job.info.project, label: job.info.label)
            result[key] = (try? history.recentDurations(project: job.info.project, label: job.info.label)) ?? []
        }
        durations = result
    }

    func takt(for job: OwnJob, now: Date) -> Takt? {
        guard job.info.state == .running, let elapsed = elapsed(job, now: now) else { return nil }
        let key = Self.durationKey(project: job.info.project, label: job.info.label)
        return Takt(elapsed: elapsed, durations: durations[key] ?? [])
    }

    /// Laufzeit bzw. Wartezeit, zwischen zwei Abfragen weitergezählt.
    func elapsed(_ job: OwnJob, now: Date) -> TimeInterval? {
        guard let secs = job.info.secs, let fetched = snapshot?.fetchedAt else { return nil }
        return TimeInterval(secs) + max(0, now.timeIntervalSince(fetched))
    }

    /// Läufe der letzten Stunden aus dem Verlauf, nach Kennung (Dauer und Ende fertiger Aufträge).
    private(set) var recentRuns: [String: RunRecord] = [:]

    private func loadRecentRuns(now: Date) {
        let runs = (try? history?.runs(since: now.addingTimeInterval(-6 * 3600))) ?? []
        recentRuns = Dictionary(runs.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
    }

    // MARK: Verlauf (SPEC §4.3)

    func summary(_ period: HistoryPeriod, now: Date = .now, calendar: Calendar = .current) -> HistorySummary? {
        _ = historyRevision
        guard let history else { return nil }
        let start = period.start(now: now, calendar: calendar)
        let runs = (try? history.runs(since: start)) ?? []
        let slots = (try? history.slots(sinceDay: JobTracker.dayKey(start, calendar: calendar))) ?? []
        return HistorySummary.make(runs: runs, slots: slots, period: period, now: now, calendar: calendar,
                                   recordedSince: try? history.firstRecord())
    }

    func csv(_ period: HistoryPeriod, now: Date = .now, calendar: Calendar = .current) -> String {
        let start = period.start(now: now, calendar: calendar)
        let runs = ((try? history?.runs(since: start)) ?? []).filter(\.isFinished)
        return HistoryCSV.make(runs)
    }

    // MARK: ~/.meshbuild lesen

    private func readDetached() -> [DetachedNote] {
        let dir = home.appending(path: ".meshbuild/detached")
        guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return [] }
        return files.filter { $0.pathExtension == "json" }.compactMap { url in
            (try? Data(contentsOf: url)).flatMap(MeshJSON.detached)
        }
    }

    /// Näherung (SPEC §1): Ordner heißen `<rechner>-<unixzeit>-<nr>` und entstehen nach dem
    /// Lauf. Je Rechner bekommt jeder fertige Auftrag in Eingangsreihenfolge den ersten noch
    /// freien Ordner nach seinem Ende (bzw. Eingang), höchstens 5 Min. danach, und nur vor dem
    /// Eingang des nächsten Auftrags. Losgelöste Aufträge bringen nichts zurück.
    private func findResultFolders(for snapshot: MeshSnapshot) {
        let dir = home.appending(path: ".meshbuild/results")
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else {
            resultFolders = [:]
            return
        }
        var found: [String: URL] = [:]
        let byHost = Dictionary(grouping: snapshot.ownJobs.filter { $0.host != nil }, by: { $0.host! })
        for (host, jobs) in byHost {
            let prefix = host + "-"
            var folders = names.compactMap { name -> (TimeInterval, String)? in
                guard name.hasPrefix(prefix),
                      let head = name.dropFirst(prefix.count).split(separator: "-").first,
                      let secs = TimeInterval(head) else { return nil }
                return (secs, name)
            }
            .sorted { $0.0 < $1.0 }
            let ordered = jobs.compactMap { job in job.info.arrival.map { (job, $0.timeIntervalSince1970) } }
                .sorted { $0.1 < $1.1 }
            for (index, (job, arrival)) in ordered.enumerated() where job.info.state == .done && !job.detached {
                let ended = recentRuns[job.id]?.ended?.timeIntervalSince1970
                let from = (ended ?? arrival) - 5
                var until = (ended ?? arrival) + 300
                if index + 1 < ordered.count { until = min(until, ordered[index + 1].1) }
                if let pick = folders.firstIndex(where: { $0.0 >= from && $0.0 <= until }) {
                    found[job.id] = dir.appending(path: folders[pick].1)
                    folders.remove(at: pick)
                }
            }
        }
        resultFolders = found
    }

    // MARK: Aktionen

    func logs(_ job: OwnJob) async -> Result<LogsOutput, LogError> {
        if isDemo {
            return .success(LogsOutput(info: job.info, host: job.host, output: "Demo: kein echtes Log.\n"))
        }
        guard let cli else { return .failure(LogError(message: "meshbuild nicht gefunden")) }
        do {
            let result = try await cli.run(["logs", job.commandID, "--json"])
            if result.succeeded {
                return .success(try MeshJSON.logs(result.stdout))
            }
            if result.timedOut { return .failure(LogError(message: "meshbuild antwortet nicht (Zeitgrenze)")) }
            return .failure(LogError(message: MeshJSON.failure(stdout: result.stdout, stderr: result.stderr) ?? "meshbuild endete mit \(result.status)"))
        } catch {
            return .failure(LogError(message: error.localizedDescription))
        }
    }

    struct LogError: Error { var message: String }

    /// Aufträge, die diese App abgebrochen hat (Schlüssel wie im Verlauf).
    private var released = Set<String>()

    /// Beendet einen eigenen losgelösten Auftrag. Nur nach Bestätigung aufrufen.
    func release(_ job: OwnJob) async -> String? {
        guard job.detached, job.isActive else { return "Nur losgelöste Aufträge lassen sich hier abbrechen." }
        guard !isDemo else { return nil }
        guard let cli else { return "meshbuild nicht gefunden" }
        do {
            released.insert(job.id)
            let result = try await cli.run(["release", job.commandID], timeout: 60)
            poke()
            if result.succeeded { return nil }
            released.remove(job.id)
            if result.timedOut { return "meshbuild antwortet nicht (Zeitgrenze)" }
            return MeshJSON.failure(stdout: result.stdout, stderr: result.stderr) ?? "meshbuild endete mit \(result.status)"
        } catch {
            return error.localizedDescription
        }
    }

    // MARK: Demo

    func showDemo() {
        isDemo = true
        loop?.cancel()
        let now = Date.now
        try? history?.save(DemoData.history(now: now))
        snapshot = DemoData.snapshot(now: now)
        cliVersion = "meshbuild \(DemoData.cliVersion)"
        unseenFailure = false
        historyRevision += 1
        recordedSince = try? history?.firstRecord()
        loadDurations(for: snapshot!)
        loadRecentRuns(now: now)
    }
}
