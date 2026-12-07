import Foundation
import Testing
@testable import MeshBuildStatsCore

func fixture(_ name: String) throws -> Data {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
    return try Data(contentsOf: url)
}

let t0 = Date(timeIntervalSince1970: 1_796_592_500)

@Suite struct StartPageTests {
    @Test func automaticFollowsOwnJobs() {
        #expect(StartPage.automatic.resolve(hasOwnJobs: true) == .jobs)
        #expect(StartPage.automatic.resolve(hasOwnJobs: false) == .hosts)
    }

    @Test(arguments: [StartPage.jobs, .hosts, .history], [true, false])
    func fixedPageIgnoresOwnJobs(page: StartPage, hasOwnJobs: Bool) {
        #expect(page.resolve(hasOwnJobs: hasOwnJobs) == page)
    }
}

@Suite struct UpdateTests {
    static var info: [String: Any] { [
        "SUFeedURL": "https://github.com/toolwerk/meshbuild-stats/releases/download/updates/appcast.xml",
        "SUPublicEDKey": "gHICAImjFRmufiBOWGjw/ygR6TEWI2N2u6bYczryWnI=",
        "CFBundleVersion": "42",
    ] }
    static let app = "/Applications/Mesh Build Stats.app"

    @Test func releasedBundleIsEnabled() {
        #expect(UpdateConfig.isEnabled(path: Self.app, info: Self.info))
    }

    @Test func notAnApp() {
        #expect(!UpdateConfig.isEnabled(path: "/usr/local/bin/meshbuildstats", info: Self.info))
    }

    @Test(arguments: [
        ("SUFeedURL", nil), ("SUFeedURL", "http://example.org/appcast.xml"),
        ("SUPublicEDKey", nil), ("SUPublicEDKey", ""), ("SUPublicEDKey", "__SPARKLE_KEY__"),
        ("CFBundleVersion", nil), ("CFBundleVersion", "0"), ("CFBundleVersion", "-3"),
        ("CFBundleVersion", "0.2.0"), ("CFBundleVersion", ""),
    ] as [(String, String?)])
    func disabledWithout(key: String, value: String?) {
        var info = Self.info
        info[key] = value
        #expect(!UpdateConfig.isEnabled(path: Self.app, info: info))
    }

    @Test func texts() {
        let ready = UpdateNotice(version: "0.2.1", readyToInstall: true)
        #expect(ready.text == "Version 0.2.1 ist bereit.")
        #expect(ready.button == "Jetzt neu starten")
        let found = UpdateNotice(version: "0.2.1", readyToInstall: false)
        #expect(found.text == "Version 0.2.1 ist verfügbar.")
        #expect(found.button == "Ansehen")
    }

    @Test func foundNeverReplacesReady() {
        let ready = UpdateNotice(version: "0.2.1", readyToInstall: true)
        #expect(UpdateNotice.found("0.2.2", current: ready) == ready)
        #expect(UpdateNotice.found("0.2.2", current: nil) == UpdateNotice(version: "0.2.2", readyToInstall: false))
        let available = UpdateNotice(version: "0.2.1", readyToInstall: false)
        #expect(UpdateNotice.found("0.2.2", current: available)?.version == "0.2.2")
    }

    @Test func seenKeepsOnlyReady() {
        let ready = UpdateNotice(version: "0.2.1", readyToInstall: true)
        #expect(UpdateNotice.seen(current: ready) == ready)
        #expect(UpdateNotice.seen(current: UpdateNotice(version: "0.2.1", readyToInstall: false)) == nil)
        #expect(UpdateNotice.seen(current: nil) == nil)
    }
}

@Suite struct ParserTests {
    @Test func realStatusAll() throws {
        let status = try MeshJSON.statusAll(try fixture("status-all"))
        #expect(!status.version.isEmpty)
        #expect(status.hosts.count >= 1)
        for case .queue(_, let queue) in status.hosts {
            #expect(queue.slots.total >= queue.slots.free)
        }
    }

    @Test func realLocalStatus() throws {
        let queue = try MeshJSON.queue(try fixture("status-local"))
        #expect(queue.slots.total >= 1)
    }

    @Test func awayHostAndOptionalFields() throws {
        let status = try MeshJSON.statusAll(try fixture("status-busy"))
        #expect(status.hosts.count == 4)
        guard case .away(let name, let error) = status.hosts[3] else {
            Issue.record("pi-1 sollte weg sein"); return
        }
        #expect(name == "pi-1")
        #expect(error.contains("timed out"))
        // pi-2 ohne short_of_disk, drained, cpus, disk_free_gb (älterer Dienst)
        guard case .queue(_, let pi2) = status.hosts[1] else { Issue.record("pi-2"); return }
        #expect(pi2.drained == false)
        #expect(pi2.cpus == nil)
        #expect(pi2.jobs.first?.waiting == "all slots busy")
    }

    @Test func arrivalFromJobID() {
        let job = JobInfo(job: "1796592417-00002", label: "check", project: "p", state: .done)
        #expect(job.arrival == Date(timeIntervalSince1970: 1_796_592_417))
        #expect(JobInfo(job: "abc", label: "", project: "", state: .done).arrival == nil)
    }

    @Test func failureText() {
        let json = Data(#"{"origin":"meshbuild","error":"no_capable_host: none"}"#.utf8)
        #expect(MeshJSON.failure(stdout: json, stderr: Data()) == "no_capable_host: none")
        #expect(MeshJSON.failure(stdout: Data(), stderr: Data("a\nmeshbuild: broken\u{1B}\n".utf8)) == "meshbuild: broken ")
    }

    @Test func detachedNote() {
        let data = Data(#"{"host":"pi-4","job":"1796384452-00001","label":"check","dir":"/x","since":1796384452}"#.utf8)
        #expect(MeshJSON.detached(data)?.id == "pi-4:1796384452-00001")
    }

    @Test func logTextDropsControlSequences() {
        #expect(SafeText.log("\u{1B}[31mrot\u{1B}[0m\r\nzwei\u{07}") == "rot\nzwei")
    }
}

@Suite struct SnapshotTests {
    func busy(local: LocalAnswer = .off, previous: MeshSnapshot? = nil, now: Date = t0) throws -> MeshSnapshot {
        let status = try MeshJSON.statusAll(try fixture("status-busy"))
        let notes = [DetachedNote(host: "pi-4", job: "1796592302-00004", label: "check", since: 0)]
        return MeshSnapshot.merge(previous: previous, status: status, local: local, detached: notes, now: now)
    }

    @Test func slotsAndOrder() throws {
        let s = try busy()
        #expect(s.machines.map(\.name) == ["pi-1", "pi-2", "pi-3", "pi-4", "dieser Mac"])
        // pi-3 ist geleert: sein freier Platz zählt nicht.
        #expect(s.totalSlots == 3)
        #expect(s.freeSlots == 0)
        #expect(s.awayCount == 1)
        let pi2 = try #require(s.machines.first { $0.name == "pi-2" })
        #expect(pi2.otherBusy == 1)
        let pi4 = try #require(s.machines.first { $0.name == "pi-4" })
        #expect(pi4.otherBusy == 0)
        #expect(pi4.ownRunning == 1)
    }

    @Test func ownJobsAndIDs() throws {
        let s = try busy()
        let running = try #require(s.ownJobs.first { $0.info.state == .running })
        #expect(running.commandID == "pi-4:1796592302-00004")
        #expect(running.detached)
        #expect(s.ownJobs.filter(\.failed).count == 1)
    }

    @Test func outdatedAndChips() throws {
        let s = try busy()
        let pi4 = try #require(s.machines.first { $0.name == "pi-4" })
        #expect(s.isOutdated(pi4))
        let pi3 = try #require(s.machines.first { $0.name == "pi-3" })
        #expect(MachineChip.of(pi3, in: s) == [.drained, .shortOfDisk])
        let pi1 = try #require(s.machines.first { $0.name == "pi-1" })
        #expect(MachineChip.of(pi1, in: s) == [.away(since: t0)])
    }

    @Test func awayKeepsLastValuesAndSince() throws {
        let first = MeshSnapshot.merge(previous: nil, status: StatusAll(version: "v", hosts: [
            .queue(name: "pi-1", queue: QueueStatus(slots: .init(total: 1, free: 1))),
        ]), local: .hidden, detached: [], now: t0)
        let second = MeshSnapshot.merge(previous: first, status: StatusAll(version: "v", hosts: [
            .away(name: "pi-1", error: "weg"),
        ]), local: .hidden, detached: [], now: t0 + 60)
        let third = MeshSnapshot.merge(previous: second, status: StatusAll(version: "v", hosts: [
            .away(name: "pi-1", error: "weg"),
        ]), local: .hidden, detached: [], now: t0 + 120)
        #expect(third.machines[0].queue?.slots.total == 1)
        #expect(third.machines[0].awaySince == t0 + 60)
        #expect(third.totalSlots == 0)
    }

    @Test func indicators() throws {
        let s = try busy()
        #expect(Indicator.of(s, unseenFailure: true) == .failed)
        #expect(Indicator.of(s, unseenFailure: false) == .running)
        #expect(Indicator.of(nil, unseenFailure: false) == .unknown)
        let idle = MeshSnapshot.merge(previous: nil, status: StatusAll(version: "v", hosts: [
            .queue(name: "pi-1", queue: QueueStatus(slots: .init(total: 1, free: 1))),
        ]), local: .hidden, detached: [], now: t0)
        #expect(Indicator.of(idle, unseenFailure: false) == .free)
        let full = MeshSnapshot.merge(previous: nil, status: StatusAll(version: "v", hosts: [
            .queue(name: "pi-1", queue: QueueStatus(slots: .init(total: 1, free: 0))),
        ]), local: .hidden, detached: [], now: t0)
        #expect(Indicator.of(full, unseenFailure: false) == .attention)
    }
}

@Suite struct TaktTests {
    @Test func needsThreeRuns() {
        #expect(Takt(elapsed: 10, durations: [40, 41]) == nil)
        #expect(Takt(elapsed: 10, durations: [40, 41, 42])?.usual == 41)
    }

    @Test func markerAndOverrun() throws {
        let onTime = Takt(elapsed: 32, usual: 41)
        #expect(abs(onTime.marker - 2.0 / 3.0) < 0.0001)
        #expect(onTime.overrun == 0)
        #expect(onTime.text == "üblich 0:41")
        let late = Takt(elapsed: 50, usual: 40)
        #expect(late.isLate)
        #expect(abs(late.overrun - 10.0 / 60.0) < 0.0001)
        #expect(late.text == "0:10 länger als üblich")
        let veryLate = Takt(elapsed: 500, usual: 40)
        #expect(abs(veryLate.marker + veryLate.overrun - 1) < 0.0001)
    }

    @Test func median() {
        #expect(Takt.median([3, 1, 2]) == 2)
        #expect(Takt.median([4, 1, 2, 3]) == 2.5)
    }
}

@Suite struct FormatTests {
    @Test func durations() {
        #expect(Format.duration(32) == "0:32")
        #expect(Format.duration(468) == "7:48")
        #expect(Format.duration(3723) == "1:02:03")
        #expect(Format.span(4) == "4 s")
        #expect(Format.span(200) == "3 Min.")
        #expect(Format.ago(t0, now: t0 + 1) == "gerade eben")
        #expect(Format.minutes(38 * 60) == "38 Min.")
        #expect(Format.minutes(150 * 60) == "2,5 Std.")
        #expect(Format.decimal(3.5) == "3,5")
    }
}

@Suite struct TrackerTests {
    func snapshot(_ jobs: [JobInfo], free: Int = 0, away: Bool = false) -> MeshSnapshot {
        let answer: HostAnswer = away
            ? .away(name: "pi-4", error: "weg")
            : .queue(name: "pi-4", queue: QueueStatus(slots: .init(total: 1, free: free), jobs: jobs))
        return MeshSnapshot.merge(previous: nil, status: StatusAll(version: "v", hosts: [answer]),
                                  local: .hidden, detached: [], now: t0)
    }

    let id = "1796592400-00001"

    @Test func queuedRunningDone() throws {
        var tracker = JobTracker(maxGap: 120)
        _ = tracker.observe(snapshot([JobInfo(job: id, label: "check", project: "p", state: .queued, secs: 5)]), now: t0)
        let run = tracker.observe(snapshot([JobInfo(job: id, label: "check", project: "p", state: .running, secs: 3)]), now: t0 + 10)
        #expect(run.runs.first?.started == t0 + 7)
        let done = tracker.observe(snapshot([JobInfo(job: id, label: "check", project: "p", state: .done, exit: 0)], free: 1), now: t0 + 50)
        #expect(done.events.count == 1)
        guard case .finished(let record) = done.events[0] else { return }
        #expect(record.duration == 43)
        #expect(record.arrival == Date(timeIntervalSince1970: 1_796_592_400))
        #expect(tracker.active.isEmpty)
    }

    @Test func alreadyDoneGivesNoEvent() {
        var tracker = JobTracker()
        let update = tracker.observe(snapshot([JobInfo(job: id, label: "check", project: "p", state: .done, exit: 1)]), now: t0)
        #expect(update.events.isEmpty)
        #expect(update.runs.first?.exit == 1)
        #expect(update.runs.first?.duration == nil)
    }

    @Test func awayHostKeepsActiveJobs() {
        var tracker = JobTracker()
        _ = tracker.observe(snapshot([JobInfo(job: id, label: "c", project: "p", state: .running, secs: 1)]), now: t0)
        _ = tracker.observe(snapshot([], away: true), now: t0 + 5)
        #expect(tracker.active.count == 1)
        let gone = tracker.observe(snapshot([], free: 1), now: t0 + 10)
        #expect(tracker.active.isEmpty)
        #expect(gone.events.isEmpty)
        #expect(gone.runs.first?.exit == nil)
        #expect(gone.runs.first?.ended == t0 + 10)
    }

    @Test func slotSamplesRespectGap() {
        var tracker = JobTracker(maxGap: 120)
        #expect(tracker.observe(snapshot([], free: 0), now: t0).samples.isEmpty)
        let samples = tracker.observe(snapshot([], free: 0), now: t0 + 60).samples
        #expect(samples.first?.busySeconds == 60)
        #expect(samples.first?.totalSeconds == 60)
        #expect(tracker.observe(snapshot([], free: 0), now: t0 + 1000).samples.isEmpty)
    }
}

@Suite struct HistoryTests {
    @Test func upsertKeepsTimesAndMedian() throws {
        let store = try HistoryStore()
        for (i, d) in [40.0, 42, 38, 90].enumerated() {
            let start = t0 + Double(i) * 100
            try store.save(.init(runs: [RunRecord(id: "pi-4:\(i)", host: "pi-4", project: "p", label: "check",
                                                  arrival: start, started: start, ended: start + d, exit: i == 3 ? 1 : 0)]))
        }
        // Erneut gemeldet ohne Zeiten: bleibt.
        try store.save(.init(runs: [RunRecord(id: "pi-4:0", host: "pi-4", project: "p", label: "check", arrival: t0, exit: 0)]))
        let durations = try store.recentDurations(project: "p", label: "check")
        #expect(durations.sorted() == [38, 40, 42])
        let runs = try store.runs(since: t0 - 1)
        #expect(runs.count == 4)
        #expect(runs.first?.duration == 40)
        #expect(try store.firstRecord() == t0)
    }

    @Test func slotsAccumulate() throws {
        let store = try HistoryStore()
        try store.save(.init(samples: [SlotSample(day: "2026-12-06", host: "pi-1", busySeconds: 10, totalSeconds: 60)]))
        try store.save(.init(samples: [SlotSample(day: "2026-12-06", host: "pi-1", busySeconds: 20, totalSeconds: 60)]))
        let slots = try store.slots(sinceDay: "2026-12-01")
        #expect(slots == [SlotSample(day: "2026-12-06", host: "pi-1", busySeconds: 30, totalSeconds: 120)])
    }
}
