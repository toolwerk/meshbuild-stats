import MeshBuildStatsCore
import SwiftUI
import WidgetKit

/// Widget-Erweiterung (SPEC §8): „Plätze“ und „Verlauf“. Liest nur `widgets.json` aus der
/// App Group; startet kein meshbuild und öffnet keinen Verlauf.
@main
struct MeshBuildStatsWidgetBundle: WidgetBundle {
    var body: some Widget {
        SlotsWidget()
        HistoryWidget()
    }
}

struct MeshEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct MeshTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> MeshEntry {
        MeshEntry(date: .now, snapshot: DemoData.widgetSnapshot())
    }

    func getSnapshot(in context: Context, completion: @escaping (MeshEntry) -> Void) {
        completion(MeshEntry(date: .now, snapshot: context.isPreview ? DemoData.widgetSnapshot() : WidgetSnapshot.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MeshEntry>) -> Void) {
        // Die App lädt neu, sobald sich etwas ändert; sonst stündlich, damit „heute“ stimmt.
        completion(Timeline(entries: [MeshEntry(date: .now, snapshot: WidgetSnapshot.load())],
                            policy: .after(.now.addingTimeInterval(3600))))
    }
}

struct SlotsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "de.toolwerk.MeshBuildStats.slots", provider: MeshTimelineProvider()) { entry in
            SlotsWidgetView(snapshot: entry.snapshot, now: entry.date)
                .containerBackground(.fill.tertiary, for: .widget)
                .widgetURL(WidgetLink.jobs)
        }
        .configurationDisplayName("Plätze")
        .description("Freie Plätze auf den Baurechnern und dein laufender Auftrag.")
        .supportedFamilies([.systemSmall])
    }
}

struct HistoryWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "de.toolwerk.MeshBuildStats.history", provider: MeshTimelineProvider()) { entry in
            HistoryWidgetView(snapshot: entry.snapshot)
                .containerBackground(.fill.tertiary, for: .widget)
                .widgetURL(WidgetLink.history)
        }
        .configurationDisplayName("Verlauf")
        .description("Deine Aufträge der letzten 7 Tage.")
        .supportedFamilies([.systemMedium])
    }
}
