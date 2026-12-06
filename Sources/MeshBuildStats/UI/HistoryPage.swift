import MeshBuildStatsCore
import SwiftUI

/// Seite „Verlauf“ (SPEC §4.3): nur eigene Aufträge, von der App selbst aufgezeichnet.
struct HistoryPage: View {
    let store: MeshStore
    @Binding var period: HistoryPeriod

    var body: some View {
        PopoverScroll(maxHeight: 560) {
            VStack(alignment: .leading, spacing: 10) {
                PageSwitch(pages: HistoryPeriod.allCases.map { ($0, $0.label) }, selection: $period)
                if let summary = store.summary(period) {
                    content(summary)
                } else {
                    Text("Der Verlauf ist nicht lesbar.").font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, PopoverView.inset)
            .padding(.vertical, 10)
        }
    }

    @ViewBuilder
    private func content(_ summary: HistorySummary) -> some View {
        HStack(spacing: 8) {
            Tile(title: "Aufträge", value: "\(summary.total)",
                 caption: "\(summary.succeeded) grün · \(summary.failed) gescheitert")
            Tile(title: "Bauzeit auf Baurechnern", value: Format.minutes(summary.buildSeconds),
                 caption: "dazu \(Format.minutes(summary.waitSeconds)) gewartet")
        }
        if summary.total == 0 {
            Text("In diesem Zeitraum hat die App keine fertigen Aufträge gesehen. Aufgezeichnet wird, solange sie läuft.")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        if period != .today {
            SectionLabel(text: "Aufträge je Tag")
            DayBars(days: summary.days).frame(height: period == .week ? 96 : 70)
        }
        if !summary.hosts.isEmpty {
            SectionLabel(text: "Belegt je Rechner")
            VStack(spacing: 5) {
                ForEach(summary.hosts) { host in
                    HStack(spacing: 8) {
                        Text(host.name).lineLimit(1).frame(width: 128, alignment: .leading)
                        MeterBar(fraction: host.busy, color: .accentColor)
                        Text(Format.percent(host.busy)).monospacedDigit().frame(width: 40, alignment: .trailing)
                    }
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                }
            }
        }
        if !summary.jobs.isEmpty {
            SectionLabel(text: "Je Projekt und Auftrag")
            JobTable(rows: Array(summary.jobs.prefix(8)))
        }
        Text(summary.recordedSince.map { "Aufgezeichnet seit \(Format.day($0)), solange die App läuft." }
             ?? "Noch nichts aufgezeichnet.")
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .padding(.top, 2)
    }
}

private struct Tile: View {
    var title: String
    var value: String
    var caption: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            Text(value).font(.system(size: 19, weight: .semibold).monospacedDigit())
            Text(caption).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
    }
}

private struct JobTable: View {
    var rows: [HistorySummary.JobRow]

    var body: some View {
        Grid(alignment: .trailing, horizontalSpacing: 10, verticalSpacing: 4) {
            GridRow {
                Text("Auftrag").gridColumnAlignment(.leading)
                Text("Läufe")
                Text("Median")
                Text("rot")
            }
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(.secondary)
            ForEach(rows) { row in
                Divider().gridCellUnsizedAxes(.horizontal)
                GridRow {
                    Text("\(row.project) · \(row.label)").lineLimit(1).truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("\(row.runs)")
                    Text(row.median.map(Format.duration) ?? "–")
                    Text("\(row.failed)").foregroundStyle(row.failed > 0 ? Indicator.failed.color : Color.secondary)
                }
                .font(.system(size: 11.5).monospacedDigit())
            }
        }
    }
}
