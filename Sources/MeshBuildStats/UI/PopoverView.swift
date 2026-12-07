import MeshBuildStatsCore
import SwiftUI

enum PopoverPage: Hashable {
    case jobs, hosts, history
}

/// Popover, 372 pt breit: Kopf mit Seitenwahl · Seite · Fußzeile (SPEC §4).
struct PopoverView: View {
    let store: MeshStore
    let actions: PopoverActions
    /// Nil in Demo, Screenshots und Probe.
    let updater: UpdaterController?
    @State private var page: PopoverPage
    @AppStorage("historyPeriod") private var historyPeriod: HistoryPeriod = .week
    @State private var csvCopied = false
    @Environment(\.overviewWindow) private var overviewWindow

    static let width: CGFloat = 372
    static let inset: CGFloat = 14

    init(store: MeshStore, page: PopoverPage? = nil, actions: PopoverActions, updater: UpdaterController? = nil) {
        self.store = store
        self.actions = actions
        self.updater = updater
        _page = State(initialValue: page ?? Self.startPage(store))
    }

    /// Die Seite aus der Einstellung „Startseite“. „Automatisch“: „Aufträge“, wenn ein eigener
    /// Auftrag läuft, wartet oder in der letzten Stunde fertig wurde; sonst „Rechner“ (SPEC §4).
    static func startPage(_ store: MeshStore, now: Date = .now) -> PopoverPage {
        let hasOwnJobs = store.snapshot.map { snapshot in
            !JobsPage.groups(snapshot, now: now) { store.recentRuns[$0.id]?.ended }.isEmpty
        } ?? false
        return switch store.settings.startPage.resolve(hasOwnJobs: hasOwnJobs) {
        case .jobs: .jobs
        case .history: .history
        case .hosts, .automatic: .hosts
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let updater, let notice = updater.notice {
                UpdateBanner(notice: notice, action: updater.act)
            }
            if let error = store.error {
                ErrorBanner(text: error)
            }
            Divider()
            Group {
                switch page {
                case .jobs: JobsPage(store: store, actions: actions)
                case .hosts: HostsPage(store: store)
                case .history: HistoryPage(store: store, period: $historyPeriod)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: overviewWindow ? .infinity : nil, alignment: .topLeading)
            Divider()
            footer
        }
        .frame(minWidth: Self.width, idealWidth: Self.width,
               maxWidth: overviewWindow ? .infinity : Self.width,
               maxHeight: overviewWindow ? .infinity : nil)
        .background {
            Button("", action: actions.openSettings).keyboardShortcut(",", modifiers: .command).hidden()
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            MeshIcon(size: 16)
                .foregroundStyle(Indicator.of(store.snapshot, unseenFailure: store.unseenFailure).color)
            Text("Mesh Build").font(.system(size: 13.5, weight: .bold))
            Spacer()
            PageSwitch(pages: [(.jobs, "Aufträge"), (.hosts, "Rechner"), (.history, "Verlauf")], selection: $page)
        }
        .padding(.horizontal, Self.inset)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var footer: some View {
        HStack(spacing: 6) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(footerText(now: context.date))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if page == .history {
                FramedButton(action: copyCSV) {
                    Text(csvCopied ? "Kopiert" : "CSV kopieren")
                }
                .help("Läufe des Zeitraums als CSV in die Zwischenablage")
            }
            FramedButton(action: { store.poke() }) {
                Image(systemName: "arrow.clockwise")
                    .rotationEffect(.degrees(store.isRefreshing ? 180 : 0))
                    .animation(.easeInOut(duration: 0.3), value: store.isRefreshing)
            }
            .help("Aktualisieren")
            .disabled(store.isDemo)
            if !overviewWindow {
                FramedButton(action: actions.openWindow) {
                    Image(systemName: "macwindow")
                }
                .help("Als Fenster öffnen")
            }
            FramedButton(action: actions.openSettings) {
                HStack(spacing: 4) { GearIcon(); Text("Einstellungen") }
            }
        }
        .padding(.horizontal, Self.inset)
        .padding(.vertical, 9)
    }

    private func copyCSV() {
        copyToPasteboard(store.csv(historyPeriod))
        csvCopied = true
    }

    private func footerText(now: Date) -> String {
        // Auf „Verlauf“ braucht die Fußzeile den Platz für „CSV kopieren“.
        if page == .history { return "" }
        guard let snapshot = store.snapshot else {
            return store.cli == nil ? "meshbuild fehlt" : "frage ab …"
        }
        let count = snapshot.buildHosts.count
        let hosts = count == 1 ? "1 Rechner" : "\(count) Rechner"
        return "\(hosts) · \(Format.ago(snapshot.fetchedAt, now: now))"
    }
}

/// Was das Popover anstößt, ohne selbst Fenster zu kennen.
struct PopoverActions {
    var openSettings: () -> Void
    var openLog: (OwnJob) -> Void
    var openWindow: () -> Void = {}
}

/// Ein Update wartet (SPEC §4); gleiche Form wie `ErrorBanner`.
struct UpdateBanner: View {
    var notice: UpdateNotice
    var action: () -> Void
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "arrow.down.circle.fill").foregroundStyle(Color.accentColor)
            Text(notice.text).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            FramedButton(action: action) { Text(notice.button) }
        }
        .font(.system(size: 11.5))
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.opacity(0.12)))
        .padding(.horizontal, PopoverView.inset)
        .padding(.bottom, 8)
    }
}

struct ErrorBanner: View {
    var text: String
    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(text).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
        .font(.system(size: 11.5))
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.12)))
        .padding(.horizontal, PopoverView.inset)
        .padding(.bottom, 8)
    }
}
