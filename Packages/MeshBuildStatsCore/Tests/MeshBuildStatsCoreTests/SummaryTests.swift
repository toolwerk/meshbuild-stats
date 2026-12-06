import Foundation
import Testing
@testable import MeshBuildStatsCore

@Suite struct SummaryTests {
    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return c
    }

    // So, 06.12.2026 22:00 in Berlin
    let now = Date(timeIntervalSince1970: 1_796_590_800)

    func run(_ id: String, daysAgo: Int, duration: TimeInterval?, exit: Int?, host: String? = "pi-1",
             project: String = "p", label: String = "check") -> RunRecord {
        let start = now.addingTimeInterval(-Double(daysAgo) * 86_400 - 3600)
        return RunRecord(id: id, host: host, project: project, label: label, arrival: start.addingTimeInterval(-10),
                         started: duration == nil ? nil : start,
                         ended: duration.map { start.addingTimeInterval($0) }, exit: exit)
    }

    @Test func weekCountsAndMedian() {
        let runs = [
            run("a", daysAgo: 0, duration: 40, exit: 0),
            run("b", daysAgo: 1, duration: 50, exit: 0),
            run("c", daysAgo: 1, duration: 30, exit: 1),
            run("d", daysAgo: 3, duration: nil, exit: 0),
            run("e", daysAgo: 9, duration: 40, exit: 0),        // außerhalb
            run("f", daysAgo: 0, duration: 100, exit: 0, host: nil, project: "q"), // lokal
            run("g", daysAgo: 0, duration: nil, exit: nil),      // verschwunden
        ]
        let s = HistorySummary.make(runs: runs, slots: [], period: .week, now: now, calendar: calendar)
        #expect(s.total == 5)
        #expect(s.failed == 1)
        #expect(s.buildSeconds == 120)   // nur Baurechner: 40 + 50 + 30
        #expect(s.days.count == 7)
        #expect(s.days.last?.isToday == true)
        #expect(s.days.last?.total == 2)
        let p = s.jobs.first { $0.project == "p" }
        #expect(p?.runs == 4)
        #expect(p?.median == 45)
        #expect(s.jobs.first?.project == "p")
    }

    @Test func todayHasOneDay() {
        let s = HistorySummary.make(runs: [run("a", daysAgo: 1, duration: 40, exit: 0)], slots: [], period: .today, now: now, calendar: calendar)
        #expect(s.days.count == 1)
        #expect(s.total == 0)
    }

    @Test func hostShares() {
        let slots = [
            SlotSample(day: "2026-12-06", host: "pi-1", busySeconds: 30, totalSeconds: 100),
            SlotSample(day: "2026-12-05", host: "pi-1", busySeconds: 10, totalSeconds: 100),
            SlotSample(day: "2026-11-01", host: "pi-1", busySeconds: 100, totalSeconds: 100),
            SlotSample(day: "2026-12-06", host: "build", busySeconds: 0, totalSeconds: 100),
        ]
        let s = HistorySummary.make(runs: [], slots: slots, period: .week, now: now, calendar: calendar)
        #expect(s.hosts.map(\.name) == ["build", "pi-1"])
        #expect(s.hosts[1].busy == 0.2)
    }

    @Test func csvEscapes() {
        let r = RunRecord(id: "pi-1:1", host: "pi-1", project: "p", label: "=cmd, \"x\"", arrival: now,
                          started: now, ended: now.addingTimeInterval(41), exit: 0)
        let csv = HistoryCSV.make([r])
        let line = csv.split(separator: "\n")[1]
        #expect(line.hasPrefix("pi-1:1,pi-1,p,\"'=cmd, \"\"x\"\"\","))
        #expect(line.hasSuffix(",41,0,0,0"))
    }

    @Test func widgetSnapshotRoundTrip() throws {
        let snapshot = DemoData.widgetSnapshot(now: now, calendar: calendar)
        #expect(snapshot.running?.label == "test")
        let url = FileManager.default.temporaryDirectory.appending(path: "mbs-\(UUID().uuidString).json")
        try snapshot.write(to: url)
        let back = WidgetSnapshot.load(from: url)
        #expect(back?.free == snapshot.free)
        #expect(back?.week.days.count == 7)
        try? FileManager.default.removeItem(at: url)
    }
}
