import SwiftUI

/// Säulen je Tag, gestapelt grün und gescheitert, heute hervorgehoben (SPEC §4.3).
public struct DayBars: View {
    var days: [HistorySummary.Day]
    var showLabels: Bool

    public init(days: [HistorySummary.Day], showLabels: Bool = true) {
        self.days = days
        self.showLabels = showLabels
    }

    public var body: some View {
        let maxValue = max(days.map(\.total).max() ?? 0, 1)
        // Wenige Tage: Wochentage und Zahlen; 30 Tage: nur Säulen mit Hilfetext.
        let labeled = showLabels && days.count <= 7
        HStack(alignment: .bottom, spacing: days.count > 7 ? 2 : 8) {
            ForEach(days) { day in
                VStack(spacing: 3) {
                    if labeled {
                        Text("\(day.total)")
                            .font(.system(size: 9.5).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .opacity(day.total > 0 ? 1 : 0)
                    }
                    GeometryReader { geo in
                        let h = geo.size.height
                        VStack(spacing: 1) {
                            Spacer(minLength: 0)
                            if day.failed > 0 {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(Indicator.failed.color)
                                    .frame(height: h * CGFloat(day.failed) / CGFloat(maxValue))
                            }
                            if day.succeeded > 0 {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(Indicator.free.color)
                                    .frame(height: h * CGFloat(day.succeeded) / CGFloat(maxValue))
                            }
                        }
                        .opacity(day.isToday ? 1 : 0.72)
                    }
                    if labeled {
                        Text(day.label)
                            .font(.system(size: 10, weight: day.isToday ? .semibold : .regular))
                            .foregroundStyle(day.isToday ? Color.primary : Color.secondary)
                    }
                }
                .frame(maxWidth: .infinity)
                .help("\(day.key): \(day.succeeded) grün, \(day.failed) gescheitert")
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Aufträge je Tag")
    }
}

// MARK: Widgets

/// Klein „Plätze“: freie Plätze und der eigene laufende Auftrag.
public struct SlotsWidgetView: View {
    var snapshot: WidgetSnapshot?
    var now: Date

    public init(snapshot: WidgetSnapshot?, now: Date = .now) {
        self.snapshot = snapshot
        self.now = now
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                MeshIcon(size: 13).foregroundStyle((snapshot?.indicator ?? .unknown).color)
                Text("Mesh Build").font(.system(size: 12, weight: .semibold))
            }
            if let snapshot {
                Text("\(snapshot.free)/\(snapshot.total)")
                    .font(.system(size: 28, weight: .semibold).monospacedDigit())
                Text("Plätze frei").font(.system(size: 11.5)).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if let job = snapshot.running {
                    HStack(spacing: 5) {
                        Circle().fill(Indicator.running.color).frame(width: 6, height: 6)
                        Text(job.label).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                        Spacer(minLength: 2)
                        Text(job.started, style: .timer)
                            .font(.system(size: 11).monospacedDigit())
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 44, alignment: .trailing)
                    }
                    Text(job.host).font(.system(size: 10.5)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                } else if snapshot.queuedCount > 0 {
                    Text(snapshot.queuedCount == 1 ? "1 Auftrag wartet" : "\(snapshot.queuedCount) Aufträge warten")
                        .font(.system(size: 11)).foregroundStyle(Indicator.attention.color)
                } else {
                    Text("keine eigenen Aufträge").font(.system(size: 11)).foregroundStyle(.secondary)
                }
            } else {
                Spacer()
                Text("Mesh Build Stats öffnen").font(.system(size: 11.5)).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// Mittel „Verlauf“: Säulen der letzten 7 Tage.
public struct HistoryWidgetView: View {
    var snapshot: WidgetSnapshot?

    public init(snapshot: WidgetSnapshot?) { self.snapshot = snapshot }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                MeshIcon(size: 13).foregroundStyle((snapshot?.indicator ?? .unknown).color)
                Text("Mesh Build · 7 Tage").font(.system(size: 12, weight: .semibold))
                Spacer()
                if let week = snapshot?.week {
                    Text("\(week.total) Aufträge").font(.system(size: 11.5)).foregroundStyle(.secondary)
                }
            }
            if let week = snapshot?.week {
                DayBars(days: week.days, showLabels: false)
                HStack {
                    Text("\(week.succeeded) grün · \(week.failed) gescheitert")
                    Spacer()
                    Text("\(Format.minutes(week.buildSeconds)) Bauzeit")
                }
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            } else {
                Spacer()
                Text("Mesh Build Stats öffnen").font(.system(size: 11.5)).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
