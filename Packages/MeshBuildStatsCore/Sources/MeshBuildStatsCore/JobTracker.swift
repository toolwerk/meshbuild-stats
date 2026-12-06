import Foundation

/// Ein eigener Auftrag im Verlauf (SPEC §5).
public struct RunRecord: Sendable, Equatable, Codable {
    /// `<rechner>:<job>` bzw. `local:<job>`.
    public var id: String
    /// nil auf diesem Mac.
    public var host: String?
    public var project: String
    public var label: String
    public var arrival: Date
    public var started: Date?
    public var ended: Date?
    public var exit: Int?
    public var detached: Bool

    public init(id: String, host: String?, project: String, label: String, arrival: Date,
                started: Date? = nil, ended: Date? = nil, exit: Int? = nil, detached: Bool = false) {
        self.id = id
        self.host = host
        self.project = project
        self.label = label
        self.arrival = arrival
        self.started = started
        self.ended = ended
        self.exit = exit
        self.detached = detached
    }

    /// Dauer nur, wenn die App Beginn und Ende gesehen hat.
    public var duration: TimeInterval? {
        guard let started, let ended else { return nil }
        return max(0, ended.timeIntervalSince(started))
    }

    /// Wartezeit bis zum Start.
    public var waited: TimeInterval? { started.map { max(0, $0.timeIntervalSince(arrival)) } }

    /// Fertig mit Ergebnis (nicht verschwunden).
    public var isFinished: Bool { exit != nil }
    public var succeeded: Bool { exit == 0 }
    /// Für die Zuordnung zu einem Tag.
    public var when: Date { ended ?? started ?? arrival }
}

/// Belegte und vorhandene Platz-Sekunden eines Rechners an einem Tag.
public struct SlotSample: Sendable, Equatable {
    public var day: String
    public var host: String
    public var busySeconds: Double
    public var totalSeconds: Double

    public init(day: String, host: String, busySeconds: Double, totalSeconds: Double) {
        self.day = day
        self.host = host
        self.busySeconds = busySeconds
        self.totalSeconds = totalSeconds
    }
}

/// Was zwischen zwei Abfragen passiert ist.
public enum JobEvent: Sendable, Equatable {
    case finished(RunRecord)
}

/// Leitet aus aufeinanderfolgenden Ständen Beginn, Ende und Ergebnis eigener Aufträge ab.
/// Kennt nur, was es selbst gesehen hat; ohne Uhr, `now` kommt von außen.
public struct JobTracker: Sendable {
    /// Aufträge, die beim letzten Stand warteten oder liefen.
    public private(set) var active: [String: RunRecord] = [:]
    private var lastSample: Date?
    private let maxGap: TimeInterval
    private let calendar: Calendar

    /// `maxGap`: längster Abstand zweier Abfragen, der als Belegung zählt (Schlaf des Macs
    /// soll keine Belegung erzeugen).
    public init(maxGap: TimeInterval = 120, calendar: Calendar = .current) {
        self.maxGap = maxGap
        self.calendar = calendar
    }

    public struct Update: Sendable, Equatable {
        /// Zu speichern (Upsert, vorhandene Zeiten bleiben).
        public var runs: [RunRecord] = []
        public var samples: [SlotSample] = []
        public var events: [JobEvent] = []
    }

    public mutating func observe(_ snapshot: MeshSnapshot, now: Date) -> Update {
        var update = Update()
        var seen = Set<String>()
        // Aufträge von Rechnern ohne Antwort sind die alten Werte: nichts daraus ableiten.
        let answered = Set(snapshot.machines.filter { !$0.isAway && !$0.off }.map(\.id))

        for job in snapshot.ownJobs {
            let machineID = job.host ?? Machine.localID
            guard answered.contains(machineID) else {
                if active[job.id] != nil { seen.insert(job.id) }
                continue
            }
            seen.insert(job.id)
            var record = active[job.id] ?? RunRecord(
                id: job.id, host: job.host, project: job.info.project, label: job.info.label,
                arrival: job.info.arrival ?? now, detached: job.detached
            )
            record.detached = record.detached || job.detached
            switch job.info.state {
            case .queued:
                if let secs = job.info.secs, active[job.id] == nil, job.info.arrival == nil {
                    record.arrival = now.addingTimeInterval(-TimeInterval(secs))
                }
                active[job.id] = record
            case .running:
                if record.started == nil {
                    record.started = job.info.secs.map { now.addingTimeInterval(-TimeInterval($0)) } ?? now
                }
                active[job.id] = record
            case .done:
                record.exit = job.info.exit
                if active[job.id] != nil {
                    record.ended = now
                    update.events.append(.finished(record))
                    active[job.id] = nil
                }
            }
            update.runs.append(record)
        }

        // Verschwunden, obwohl der Rechner antwortet: Dienst neu gestartet. Ohne Exit schließen.
        for (id, record) in active where !seen.contains(id) {
            let machineID = record.host ?? Machine.localID
            guard answered.contains(machineID) else { continue }
            var closed = record
            closed.ended = now
            update.runs.append(closed)
            active[id] = nil
        }

        // Platz-Sekunden der Baurechner seit der letzten Abfrage.
        if let last = lastSample {
            let gap = now.timeIntervalSince(last)
            if gap > 0, gap <= maxGap {
                let day = Self.dayKey(now, calendar: calendar)
                for machine in snapshot.buildHosts where !machine.isAway {
                    guard let slots = machine.queue?.slots, slots.total > 0 else { continue }
                    let busy = Double(max(0, slots.total - slots.free))
                    update.samples.append(SlotSample(day: day, host: machine.name,
                                                     busySeconds: busy * gap,
                                                     totalSeconds: Double(slots.total) * gap))
                }
            }
        }
        lastSample = now
        return update
    }

    public static func dayKey(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
