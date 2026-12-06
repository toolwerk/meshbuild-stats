import Foundation

/// Demo-Werte für `make demo`, Screenshots und die Widget-Vorschau. Nie echte Rechner,
/// Projekte oder Logs in Bildern verwenden.
public enum DemoData {
    public static let cliVersion = "0.1.0 (901bbd8)"

    public static func snapshot(now: Date = .now) -> MeshSnapshot {
        let arrival = Int(now.timeIntervalSince1970)
        func id(_ ago: Int, _ n: Int) -> String { String(format: "%d-%05d", arrival - ago, n) }
        let hosts: [HostAnswer] = [
            .queue(name: "build-neudet-lin-01", queue: QueueStatus(
                slots: .init(total: 1, free: 0), coresPerJob: 32, load1m: 9.6, maxLoad: 32,
                ramFreeGB: 72, minFreeRamGB: 3,
                jobs: [JobInfo(job: id(468, 2), label: "test", project: "energieausweis-web", state: .running, secs: 468)],
                version: cliVersion, cpus: 32, diskFreeGB: 294)),
            .queue(name: "pi-1", queue: QueueStatus(
                slots: .init(total: 1, free: 1), load1m: 0.4, maxLoad: 4,
                jobs: [
                    JobInfo(job: id(1700, 3), label: "check", project: "meshbuild-cli", state: .done, exit: 101),
                ],
                version: cliVersion, cpus: 4, diskFreeGB: 292)),
            .queue(name: "pi-2", queue: QueueStatus(
                slots: .init(total: 1, free: 0), load1m: 3.5, maxLoad: 4, ramFreeGB: 4,
                jobs: [JobInfo(job: id(12, 7), label: "check", project: "torromail", state: .queued,
                               waiting: "in der Schlange, 1 vor dir", secs: 12)],
                version: cliVersion, cpus: 4, diskFreeGB: 288)),
            .queue(name: "pi-3", queue: QueueStatus(
                slots: .init(total: 1, free: 1), load1m: 0.2, maxLoad: 4, shortOfDisk: true,
                jobs: [JobInfo(job: id(2700, 1), label: "check", project: "meshbuild-cli", state: .done, exit: 0)],
                version: cliVersion, cpus: 4, diskFreeGB: 18)),
            .queue(name: "pi-4", queue: QueueStatus(
                slots: .init(total: 1, free: 0), load1m: 3.8, maxLoad: 4,
                jobs: [JobInfo(job: id(32, 4), label: "check", project: "meshbuild-cli", state: .running, secs: 32)],
                version: "0.1.0 (8a1c2f0)", cpus: 4, diskFreeGB: 210)),
        ]
        var snapshot = MeshSnapshot.merge(
            previous: nil, status: StatusAll(version: cliVersion, hosts: hosts),
            local: .queue(QueueStatus(slots: .init(total: 1, free: 1), coresPerJob: 8, load1m: 3.1, maxLoad: 12,
                                      ramFreeGB: 40, minFreeRamGB: 4, version: cliVersion, cpus: 16)),
            detached: [DetachedNote(host: "build-neudet-lin-01", job: id(468, 2), label: "test", since: arrival - 468)],
            now: now)
        snapshot.fetchedAt = now.addingTimeInterval(-4)
        return snapshot
    }

    /// Verlauf der letzten 30 Tage für die Seite „Verlauf“ und die Widgets.
    public static func history(now: Date = .now, calendar: Calendar = .current) -> JobTracker.Update {
        var update = JobTracker.Update()
        let jobs: [(String, String, TimeInterval)] = [
            ("meshbuild-cli", "check", 41), ("energieausweis-web", "test", 356), ("torromail", "check", 72),
        ]
        let perDay = [6, 9, 4, 12, 8, 2, 5, 7, 3, 10, 6, 4, 0, 1, 8, 9, 5, 6, 11, 3, 2, 7, 6, 9, 4, 12, 8, 2, 5, 5]
        let failedEvery = 7
        var n = 0
        let today = calendar.startOfDay(for: now)
        let hosts = ["build-neudet-lin-01", "pi-1", "pi-2", "pi-3", "pi-4"]
        for (offset, count) in perDay.enumerated() {
            let dayStart = calendar.date(byAdding: .day, value: -(perDay.count - 1 - offset), to: today)!
            for i in 0..<count {
                n += 1
                let (project, label, usual) = jobs[n % jobs.count]
                let started = dayStart.addingTimeInterval(TimeInterval(8 * 3600 + i * 1900))
                let duration = usual * (0.85 + Double((n * 37) % 30) / 100)
                let host = hosts[n % hosts.count]
                update.runs.append(RunRecord(
                    id: "\(host):demo-\(n)", host: host, project: project, label: label,
                    arrival: started.addingTimeInterval(-Double(n % 4) * 5), started: started,
                    ended: started.addingTimeInterval(duration), exit: n % failedEvery == 0 ? 1 : 0))
            }
            let day = JobTracker.dayKey(dayStart, calendar: calendar)
            for (h, host) in hosts.enumerated() {
                let share = [0.09, 0.18, 0.22, 0.15, 0.31][h]
                update.samples.append(SlotSample(day: day, host: host, busySeconds: 86_400 * share, totalSeconds: 86_400))
            }
        }
        return update
    }
}
