import Foundation

/// Ein Rechner, wie die App ihn zeigt: Baurechner aus der Rechnerliste oder dieser Mac.
public struct Machine: Sendable, Equatable, Identifiable {
    public static let localID = "local"

    public var name: String
    public var isLocal: Bool
    /// Letzte Antwort. Bleibt stehen, wenn der Rechner danach nicht antwortet.
    public var queue: QueueStatus?
    /// Warum er gerade nicht antwortet; nil, wenn er geantwortet hat.
    public var error: String?
    /// Seit wann er nicht antwortet.
    public var awaySince: Date?
    /// Dieser Mac ohne laufenden Dienst.
    public var off: Bool

    public init(name: String, isLocal: Bool = false, queue: QueueStatus? = nil,
                error: String? = nil, awaySince: Date? = nil, off: Bool = false) {
        self.name = name
        self.isLocal = isLocal
        self.queue = queue
        self.error = error
        self.awaySince = awaySince
        self.off = off
    }

    public var id: String { isLocal ? Self.localID : name }
    public var isAway: Bool { error != nil }

    /// Eigene laufende Aufträge.
    public var ownRunning: Int { queue?.jobs.filter { $0.state == .running }.count ?? 0 }

    /// Plätze, die Aufträge anderer Personen belegen. Mehr nennt kein Dienst.
    public var otherBusy: Int {
        guard let queue else { return 0 }
        return max(0, queue.slots.total - queue.slots.free - ownRunning)
    }

    public var loadFraction: Double {
        guard let queue, queue.maxLoad > 0 else { return 0 }
        return min(max(queue.load1m / queue.maxLoad, 0), 1)
    }

    /// RAM nur zeigen, wenn er knapp wird (SPEC §4.2).
    public var ramIsTight: Bool {
        guard let queue else { return false }
        return queue.ramFreeGB < 2 * max(queue.minFreeRamGB, 1)
    }
}

/// Ein eigener Auftrag mit dem Rechner, auf dem er liegt.
public struct OwnJob: Sendable, Equatable, Identifiable {
    /// nil auf diesem Mac.
    public var host: String?
    public var info: JobInfo
    public var detached: Bool

    public init(host: String?, info: JobInfo, detached: Bool = false) {
        self.host = host
        self.info = info
        self.detached = detached
    }

    /// Kennung für `meshbuild logs` und `release`: `<rechner>:<job>`, lokal nur `<job>`.
    public var commandID: String { host.map { "\($0):\(info.job)" } ?? info.job }
    /// Schlüssel im Verlauf, eindeutig auch für lokale Aufträge.
    public var id: String { "\(host ?? Machine.localID):\(info.job)" }
    public var hostLabel: String { host ?? "dieser Mac" }
    public var isActive: Bool { info.state != .done }
    public var failed: Bool { info.state == .done && (info.exit ?? 0) != 0 }
}

/// Stand aller Rechner nach einer Abfrage.
public struct MeshSnapshot: Sendable, Equatable {
    public var fetchedAt: Date
    /// Version des aufgerufenen `meshbuild`.
    public var cliVersion: String
    /// Baurechner alphabetisch, dieser Mac zuletzt (falls gezeigt).
    public var machines: [Machine]
    /// Kennungen `<rechner>:<job>` losgelöster Aufträge.
    public var detached: Set<String>

    public init(fetchedAt: Date, cliVersion: String, machines: [Machine], detached: Set<String> = []) {
        self.fetchedAt = fetchedAt
        self.cliVersion = cliVersion
        self.machines = machines
        self.detached = detached
    }

    public var buildHosts: [Machine] { machines.filter { !$0.isLocal } }

    /// Plätze der Baurechner, die geantwortet haben.
    public var totalSlots: Int { buildHosts.filter { !$0.isAway }.compactMap(\.queue?.slots.total).reduce(0, +) }
    public var freeSlots: Int {
        buildHosts.filter { !$0.isAway && !($0.queue?.drained ?? false) }
            .compactMap(\.queue?.slots.free).reduce(0, +)
    }
    public var awayCount: Int { buildHosts.filter(\.isAway).count }

    /// Eigene Aufträge auf allen Rechnern; von Rechnern ohne Antwort die zuletzt bekannten.
    public var ownJobs: [OwnJob] {
        machines.flatMap { machine in
            (machine.queue?.jobs ?? []).map { info in
                let host = machine.isLocal ? nil : machine.name
                let id = host.map { "\($0):\(info.job)" } ?? info.job
                return OwnJob(host: host, info: info, detached: detached.contains(id))
            }
        }
    }

    public func isOutdated(_ machine: Machine) -> Bool {
        guard let version = machine.queue?.version, !version.isEmpty, !cliVersion.isEmpty else { return false }
        return version != cliVersion
    }

    public var outdated: [Machine] { machines.filter { !$0.isAway && isOutdated($0) } }
}

/// Was dieser Mac geantwortet hat.
public enum LocalAnswer: Sendable, Equatable {
    /// Kein Dienst läuft (kein `~/.meshbuild/sock`).
    case off
    case queue(QueueStatus)
    case failed(String)
    /// Nicht gefragt (Einstellung „Dieser Mac“ aus).
    case hidden
}

extension MeshSnapshot {
    /// Baut den neuen Stand. Rechner ohne Antwort behalten die Werte aus `previous`.
    public static func merge(previous: MeshSnapshot?, status: StatusAll, local: LocalAnswer,
                             detached: [DetachedNote], now: Date) -> MeshSnapshot {
        var machines: [Machine] = status.hosts.map { answer in
            let before = previous?.machines.first { !$0.isLocal && $0.name == answer.name }
            switch answer {
            case .queue(let name, let queue):
                return Machine(name: name, queue: queue)
            case .away(let name, let error):
                return Machine(name: name, queue: before?.queue, error: SafeText.printable(error),
                               awaySince: before?.awaySince ?? now)
            }
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

        let localBefore = previous?.machines.first(where: \.isLocal)
        switch local {
        case .hidden:
            break
        case .off:
            machines.append(Machine(name: "dieser Mac", isLocal: true, off: true))
        case .queue(let queue):
            machines.append(Machine(name: "dieser Mac", isLocal: true, queue: queue))
        case .failed(let error):
            machines.append(Machine(name: "dieser Mac", isLocal: true, queue: localBefore?.queue,
                                    error: error, awaySince: localBefore?.awaySince ?? now))
        }
        return MeshSnapshot(fetchedAt: now, cliVersion: status.version, machines: machines,
                            detached: Set(detached.map(\.id)))
    }
}
