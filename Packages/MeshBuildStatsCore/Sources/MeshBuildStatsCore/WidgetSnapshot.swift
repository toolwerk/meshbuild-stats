import Foundation

/// App Group, über die die App den Widgets ihren Stand gibt (SPEC §8). Die Kennung trägt die
/// Team-ID der Signatur und steht in der Info.plist von App und Erweiterung. Ad hoc
/// signierte Builds haben keinen Container; dann zeigen die Widgets „App öffnen“.
public enum AppGroup {
    public static let identifier: String? = {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "MeshBuildStatsAppGroup") as? String,
              !value.hasPrefix("."), !value.hasPrefix("$"), !value.isEmpty else { return nil }
        return value
    }()

    public static var containerURL: URL? {
        identifier.flatMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }
    }
}

/// Alles, was die Widgets zeigen, fertig gerechnet. Die Erweiterung liest nur diese Datei,
/// startet kein `meshbuild` und öffnet keinen Verlauf.
public struct WidgetSnapshot: Codable, Equatable, Sendable {
    public static let currentVersion = 1
    public static let fileName = "widgets.json"

    public struct Job: Codable, Equatable, Sendable {
        public var label: String
        public var project: String
        public var host: String
        /// Beginn, damit das Widget die Laufzeit selbst weiterzählt.
        public var started: Date

        public init(label: String, project: String, host: String, started: Date) {
            self.label = label
            self.project = project
            self.host = host
            self.started = started
        }
    }

    public var version = currentVersion
    public var generatedAt: Date
    public var indicator: Indicator
    public var free: Int
    public var total: Int
    /// Der am längsten laufende eigene Auftrag.
    public var running: Job?
    public var runningCount: Int
    public var queuedCount: Int
    public var week: HistorySummary

    public init(generatedAt: Date, indicator: Indicator, free: Int, total: Int, running: Job?,
                runningCount: Int, queuedCount: Int, week: HistorySummary) {
        self.generatedAt = generatedAt
        self.indicator = indicator
        self.free = free
        self.total = total
        self.running = running
        self.runningCount = runningCount
        self.queuedCount = queuedCount
        self.week = week
    }

    public static func make(snapshot: MeshSnapshot, unseenFailure: Bool, week: HistorySummary, now: Date) -> WidgetSnapshot {
        let jobs = snapshot.ownJobs
        let running = jobs.filter { $0.info.state == .running }
        let longest = running.max { ($0.info.secs ?? 0) < ($1.info.secs ?? 0) }
        let elapsedBase = snapshot.fetchedAt
        return WidgetSnapshot(
            generatedAt: now,
            indicator: Indicator.of(snapshot, unseenFailure: unseenFailure),
            free: snapshot.freeSlots, total: snapshot.totalSlots,
            running: longest.map { job in
                Job(label: job.info.label, project: job.info.project, host: job.hostLabel,
                    started: elapsedBase.addingTimeInterval(-TimeInterval(job.info.secs ?? 0)))
            },
            runningCount: running.count,
            queuedCount: jobs.filter { $0.info.state == .queued }.count,
            week: week)
    }

    public static var fileURL: URL? { AppGroup.containerURL?.appending(path: fileName) }

    public static func load(from url: URL? = fileURL) -> WidgetSnapshot? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let snapshot = try? decoder.decode(WidgetSnapshot.self, from: data),
              snapshot.version == currentVersion else { return nil }
        return snapshot
    }

    public func write(to url: URL? = fileURL) throws {
        guard let url else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(self).write(to: url, options: .atomic)
    }
}

/// `meshbuildstats://`-Links, mit denen ein Widget das Popover öffnet.
public enum WidgetLink {
    public static let scheme = "meshbuildstats"
    public static let jobs = URL(string: "meshbuildstats://jobs")!
    public static let hosts = URL(string: "meshbuildstats://hosts")!
    public static let history = URL(string: "meshbuildstats://history")!
}

extension DemoData {
    public static func widgetSnapshot(now: Date = .now, calendar: Calendar = .current) -> WidgetSnapshot {
        let history = DemoData.history(now: now, calendar: calendar)
        let week = HistorySummary.make(runs: history.runs, slots: history.samples, period: .week, now: now, calendar: calendar)
        return WidgetSnapshot.make(snapshot: DemoData.snapshot(now: now), unseenFailure: false, week: week, now: now)
    }
}
