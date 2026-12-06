import Foundation

/// Zeitraum der Seite „Verlauf“ (SPEC §4.3).
public enum HistoryPeriod: String, CaseIterable, Codable, Sendable, Identifiable {
    case today, week, month

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .today: "Heute"
        case .week: "7 Tage"
        case .month: "30 Tage"
        }
    }

    public var days: Int {
        switch self {
        case .today: 1
        case .week: 7
        case .month: 30
        }
    }

    /// Beginn des Zeitraums: Mitternacht des ersten Tages.
    public func start(now: Date, calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: -(days - 1), to: calendar.startOfDay(for: now))!
    }
}

/// Fertig gerechneter Verlauf eines Zeitraums, für Seite, Widget und CSV.
public struct HistorySummary: Codable, Equatable, Sendable {
    public struct Day: Codable, Equatable, Sendable, Identifiable {
        public var key: String
        public var label: String
        public var succeeded: Int
        public var failed: Int
        public var isToday: Bool
        public var id: String { key }
        public var total: Int { succeeded + failed }
    }

    public struct HostShare: Codable, Equatable, Sendable, Identifiable {
        public var name: String
        /// Belegte Platz-Sekunden / beobachtete Platz-Sekunden.
        public var busy: Double
        public var id: String { name }
    }

    public struct JobRow: Codable, Equatable, Sendable, Identifiable {
        public var project: String
        public var label: String
        public var runs: Int
        public var failed: Int
        public var median: TimeInterval?
        public var id: String { project + "\u{1F}" + label }
    }

    public var period: HistoryPeriod
    public var succeeded: Int
    public var failed: Int
    /// Summe der gesehenen Laufzeiten auf Baurechnern.
    public var buildSeconds: TimeInterval
    /// Summe der gesehenen Wartezeiten.
    public var waitSeconds: TimeInterval
    public var days: [Day]
    public var hosts: [HostShare]
    public var jobs: [JobRow]
    /// Ältester Eintrag im Verlauf überhaupt.
    public var recordedSince: Date?

    public var total: Int { succeeded + failed }

    public static func make(runs: [RunRecord], slots: [SlotSample], period: HistoryPeriod,
                            now: Date, calendar: Calendar = .current, recordedSince: Date? = nil) -> HistorySummary {
        let start = period.start(now: now, calendar: calendar)
        let finished = runs.filter { $0.isFinished && $0.when >= start && $0.when <= now }
        let onHosts = finished.filter { $0.host != nil }

        var days: [Day] = []
        let todayKey = JobTracker.dayKey(now, calendar: calendar)
        for offset in 0..<period.days {
            let date = calendar.date(byAdding: .day, value: offset, to: start)!
            let key = JobTracker.dayKey(date, calendar: calendar)
            let inDay = finished.filter { JobTracker.dayKey($0.when, calendar: calendar) == key }
            days.append(Day(key: key, label: Format.weekday(date, calendar: calendar),
                            succeeded: inDay.filter(\.succeeded).count,
                            failed: inDay.filter { !$0.succeeded }.count,
                            isToday: key == todayKey))
        }

        let startKey = JobTracker.dayKey(start, calendar: calendar)
        var busy: [String: (Double, Double)] = [:]
        for sample in slots where sample.day >= startKey && sample.day <= todayKey {
            let current = busy[sample.host] ?? (0, 0)
            busy[sample.host] = (current.0 + sample.busySeconds, current.1 + sample.totalSeconds)
        }
        let hosts = busy.map { HostShare(name: $0.key, busy: $0.value.1 > 0 ? $0.value.0 / $0.value.1 : 0) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

        var grouped: [String: [RunRecord]] = [:]
        for run in finished { grouped[run.project + "\u{1F}" + run.label, default: []].append(run) }
        let jobs = grouped.values.map { group in
            JobRow(project: group[0].project, label: group[0].label, runs: group.count,
                   failed: group.filter { !$0.succeeded }.count,
                   median: Takt.median(group.filter(\.succeeded).compactMap(\.duration)))
        }
        .sorted { ($0.runs, $1.project, $1.label) > ($1.runs, $0.project, $0.label) }

        return HistorySummary(
            period: period,
            succeeded: finished.filter(\.succeeded).count,
            failed: finished.filter { !$0.succeeded }.count,
            buildSeconds: onHosts.compactMap(\.duration).reduce(0, +),
            waitSeconds: finished.compactMap(\.waited).reduce(0, +),
            days: days, hosts: hosts, jobs: jobs, recordedSince: recordedSince)
    }
}

/// CSV der Läufe eines Zeitraums, für Numbers oder Excel (eine Zeile je Auftrag).
public enum HistoryCSV {
    public static let header = "kennung,rechner,projekt,auftrag,eingang,start,ende,dauer_s,warten_s,exit,losgeloest"

    public static func make(_ runs: [RunRecord]) -> String {
        let iso = ISO8601DateFormatter()
        func date(_ d: Date?) -> String { d.map { iso.string(from: $0) } ?? "" }
        func number(_ t: TimeInterval?) -> String { t.map { String(Int($0.rounded())) } ?? "" }
        let lines = runs.map { run in
            [field(run.id), field(run.host ?? "dieser Mac"), field(run.project), field(run.label),
             date(run.arrival), date(run.started), date(run.ended), number(run.duration), number(run.waited),
             run.exit.map(String.init) ?? "", run.detached ? "1" : "0"].joined(separator: ",")
        }
        return ([header] + lines).joined(separator: "\n") + "\n"
    }

    /// Anführungszeichen nach RFC 4180; führende Formelzeichen entschärft (Tabellen werten
    /// `=`, `+`, `-`, `@` sonst als Formel, und Auftragsnamen kommen aus fremden Repos).
    static func field(_ value: String) -> String {
        var text = SafeText.printable(value)
        if let first = text.first, "=+-@".contains(first) { text = "'" + text }
        if text.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" }) {
            return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return text
    }
}
