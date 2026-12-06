import AppKit
import MeshBuildStatsCore
import SwiftUI

/// Seite „Aufträge“: nur eigene, gruppiert Läuft · Wartet · Fertig (SPEC §4.1).
struct JobsPage: View {
    let store: MeshStore
    let actions: PopoverActions
    /// Auftrag, dessen Abbrechen gerade bestätigt werden soll.
    @State private var confirming: String?
    @State private var releasing: String?
    @State private var releaseError: [String: String] = [:]

    static let recentWindow: TimeInterval = 3600

    struct Group: Identifiable {
        var title: String
        var jobs: [OwnJob]
        var id: String { title }
    }

    static func groups(_ snapshot: MeshSnapshot, now: Date, ended: (OwnJob) -> Date? = { _ in nil }) -> [Group] {
        let jobs = snapshot.ownJobs
        func newestFirst(_ a: OwnJob, _ b: OwnJob) -> Bool { a.info.job > b.info.job }
        let running = jobs.filter { $0.info.state == .running }.sorted(by: newestFirst)
        let queued = jobs.filter { $0.info.state == .queued }.sorted(by: newestFirst)
        let done = jobs.filter { job in
            guard job.info.state == .done, let when = ended(job) ?? job.info.arrival else { return false }
            return now.timeIntervalSince(when) <= recentWindow
        }
        .sorted { (ended($0) ?? $0.info.arrival ?? .distantPast) > (ended($1) ?? $1.info.arrival ?? .distantPast) }
        return [Group(title: "Läuft", jobs: running), Group(title: "Wartet", jobs: queued),
                Group(title: "Fertig, letzte Stunde", jobs: done)].filter { !$0.jobs.isEmpty }
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            let groups = store.snapshot.map { Self.groups($0, now: now) { store.recentRuns[$0.id]?.ended } } ?? []
            if groups.isEmpty {
                empty
            } else {
                PopoverScroll(maxHeight: 480) {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(groups) { group in
                            SectionLabel(text: group.title)
                            ForEach(group.jobs) { job in
                                row(job, now: now)
                            }
                        }
                    }
                    .padding(.horizontal, PopoverView.inset)
                    .padding(.vertical, 10)
                }
            }
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Keine eigenen Aufträge.").font(.system(size: 12.5, weight: .semibold))
            Text("`meshbuild <auftrag>` im Repo startet einen. Fertige Aufträge bleiben eine Stunde hier stehen.")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(PopoverView.inset)
    }

    @ViewBuilder
    private func row(_ job: OwnJob, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                if job.info.state == .done {
                    Image(systemName: job.failed ? "xmark" : "checkmark")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(Indicator.of(job).color)
                        .frame(width: 9)
                } else {
                    StatusDot(indicator: Indicator.of(job))
                }
                Text(job.info.label).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                Text(subtitle(job)).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 4)
                Text(trailing(job, now: now))
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(job.info.state == .running ? Color.primary : Color.secondary)
            }
            detail(job, now: now)
            buttons(job)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
    }

    private func subtitle(_ job: OwnJob) -> String {
        var parts = [job.info.project]
        if job.info.state == .done { parts.append(job.hostLabel) }
        if job.detached, job.isActive { parts.append("losgelöst") }
        return parts.joined(separator: " · ")
    }

    private func trailing(_ job: OwnJob, now: Date) -> String {
        switch job.info.state {
        case .running, .queued:
            return store.elapsed(job, now: now).map(Format.duration) ?? ""
        case .done:
            let run = store.recentRuns[job.id]
            let time = (run?.ended ?? job.info.arrival).map { Format.clock($0, now: now) } ?? ""
            let exit = job.failed ? "Exit \(job.info.exit ?? 0)" : run?.duration.map(Format.duration)
            return [exit, time].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        }
    }

    @ViewBuilder
    private func detail(_ job: OwnJob, now: Date) -> some View {
        switch job.info.state {
        case .running:
            let takt = store.takt(for: job, now: now)
            if let takt { TaktBar(takt: takt) }
            HStack {
                Text("auf \(job.hostLabel)")
                Spacer()
                if let takt {
                    Text(takt.text).foregroundStyle(takt.isLate ? Indicator.attention.color : Color.secondary)
                }
            }
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
        case .queued:
            Text(waitingText(job))
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        case .done:
            EmptyView()
        }
    }

    private func waitingText(_ job: OwnJob) -> String {
        let reason = job.info.waiting.map { SafeText.printable($0) }
        return ["auf \(job.hostLabel)", reason].compactMap { $0 }.joined(separator: " · ")
    }

    @ViewBuilder
    private func buttons(_ job: OwnJob) -> some View {
        let canRelease = job.detached && job.isActive
        let folder = store.resultFolders[job.id]
        if confirming == job.id {
            HStack(spacing: 6) {
                Text("Wirklich abbrechen?").font(.system(size: 11.5, weight: .semibold))
                Spacer()
                SmallButton(title: "Abbrechen", destructive: true) { release(job) }
                SmallButton(title: "Behalten") { confirming = nil }
            }
        } else {
            HStack(spacing: 6) {
                SmallButton(title: "Log") { actions.openLog(job) }
                if let folder {
                    SmallButton(title: "Ergebnisse öffnen") { NSWorkspace.shared.activateFileViewerSelecting([folder]) }
                }
                if canRelease {
                    SmallButton(title: releasing == job.id ? "Bricht ab …" : "Abbrechen …", destructive: true) {
                        confirming = job.id
                    }
                    .disabled(releasing == job.id)
                }
                Spacer()
            }
            if let error = releaseError[job.id] {
                Text(error).font(.system(size: 11)).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func release(_ job: OwnJob) {
        confirming = nil
        releasing = job.id
        Task {
            let error = await store.release(job)
            releasing = nil
            releaseError[job.id] = error
        }
    }
}

struct SectionLabel: View {
    var text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10.5, weight: .semibold))
            .tracking(0.6)
            .foregroundStyle(.secondary)
            .padding(.top, 4)
    }
}
