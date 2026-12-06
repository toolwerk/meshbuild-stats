import Foundation

/// Zustand für Menüleiste, Popover-Kopf und Statuspunkte (SPEC §3).
public enum Indicator: String, Sendable, Equatable, Codable {
    case unknown, free, attention, running, failed

    /// Zustand der ganzen App. Reihenfolge: gescheitert, läuft, Achtung, frei.
    public static func of(_ snapshot: MeshSnapshot?, unseenFailure: Bool) -> Indicator {
        guard let snapshot else { return .unknown }
        if unseenFailure { return .failed }
        let jobs = snapshot.ownJobs
        if jobs.contains(where: { $0.info.state == .running }) { return .running }
        if jobs.contains(where: { $0.info.state == .queued }) { return .attention }
        if snapshot.totalSlots > 0, snapshot.freeSlots == 0 { return .attention }
        if snapshot.awayCount > 0 { return .attention }
        if snapshot.buildHosts.isEmpty { return .unknown }
        return .free
    }

    /// Statuspunkt eines Rechners (SPEC §4.2).
    public static func of(_ machine: Machine) -> Indicator {
        if machine.isAway || machine.off { return .unknown }
        guard let queue = machine.queue else { return .unknown }
        if machine.ownRunning > 0 { return .running }
        if queue.drained || queue.shortOfDisk || queue.slots.free == 0 { return .attention }
        return .free
    }

    /// Statuspunkt eines eigenen Auftrags.
    public static func of(_ job: OwnJob) -> Indicator {
        switch job.info.state {
        case .running: .running
        case .queued: .attention
        case .done: job.failed ? .failed : .free
        }
    }
}

/// Hinweise am Rechner (SPEC §4.2).
public enum MachineChip: Sendable, Equatable, Hashable {
    case drained, shortOfDisk, outdated, away(since: Date), off

    public static func of(_ machine: Machine, in snapshot: MeshSnapshot) -> [MachineChip] {
        if machine.off { return [.off] }
        var chips: [MachineChip] = []
        if let since = machine.awaySince, machine.isAway { chips.append(.away(since: since)) }
        if machine.queue?.drained == true { chips.append(.drained) }
        if machine.queue?.shortOfDisk == true { chips.append(.shortOfDisk) }
        if !machine.isAway, snapshot.isOutdated(machine) { chips.append(.outdated) }
        return chips
    }

    public func label(now: Date) -> String {
        switch self {
        case .drained: "geleert"
        case .shortOfDisk: "Platte knapp"
        case .outdated: "Version alt"
        case .away(let since): "weg seit \(Format.span(now.timeIntervalSince(since)))"
        case .off: "Dienst aus"
        }
    }

    public var indicator: Indicator {
        switch self {
        case .drained, .shortOfDisk: .attention
        case .outdated: .failed
        case .away, .off: .unknown
        }
    }
}
