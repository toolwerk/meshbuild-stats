import Foundation

/// Takt-Marke eines laufenden Auftrags (SPEC §4.1): die übliche Dauer als Marke bei zwei
/// Dritteln des Balkens, Überzug schraffiert und als Zeit genannt.
public struct Takt: Sendable, Equatable {
    /// Weniger Läufe ergeben keine belastbare übliche Dauer.
    public static let minimumRuns = 3
    /// So viele jüngste grüne Läufe gehen in den Median.
    public static let window = 10
    /// Der Balken reicht bis zum 1,5-fachen der üblichen Dauer.
    public static let span = 1.5

    public var elapsed: TimeInterval
    public var usual: TimeInterval

    public init(elapsed: TimeInterval, usual: TimeInterval) {
        self.elapsed = elapsed
        self.usual = usual
    }

    /// Nur mit genug Läufen; sonst zeigt die App nur die Laufzeit.
    public init?(elapsed: TimeInterval, durations: [TimeInterval]) {
        guard durations.count >= Self.minimumRuns, let median = Self.median(durations), median > 0 else { return nil }
        self.init(elapsed: elapsed, usual: median)
    }

    public static func median(_ values: [TimeInterval]) -> TimeInterval? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let mid = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid]
    }

    private var width: TimeInterval { usual * Self.span }

    /// Füllung bis zur Marke bzw. bis zur Laufzeit, 0…1.
    public var fill: Double { min(elapsed, usual) / width }
    /// Lage der Marke, 0…1.
    public var marker: Double { usual / width }
    /// Schraffierter Überzug hinter der Marke, 0…(1 − marker).
    public var overrun: Double { max(0, min(elapsed, width) - usual) / width }
    public var isLate: Bool { elapsed > usual }
    /// Fortschritt für die Mini-Balken der Menüleiste, 0…1.
    public var progress: Double { min(elapsed / usual, 1) }

    public var text: String {
        isLate ? "\(Format.duration(elapsed - usual)) länger als üblich" : "üblich \(Format.duration(usual))"
    }
}
