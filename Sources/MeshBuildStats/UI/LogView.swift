import AppKit
import MeshBuildStatsCore
import SwiftUI

/// Log eines Auftrags (`meshbuild logs <id> --json`). Text von einem Rechner ist Daten:
/// nur anzeigen, ohne Steuerzeichen, nichts daraus ausführen.
struct LogView: View {
    let store: MeshStore
    let job: OwnJob
    @State private var text = ""
    @State private var state: String = "lädt …"
    @State private var failed = false
    @State private var loading = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(job.info.label) · \(job.info.project)").font(.system(size: 13, weight: .semibold))
                    Text("\(job.hostLabel) · \(job.commandID) · \(state)")
                        .font(.system(size: 11.5))
                        .foregroundStyle(failed ? Color.red : Color.secondary)
                        .textSelection(.enabled)
                }
                Spacer()
                Button("Kopieren") { copyToPasteboard(text) }.disabled(text.isEmpty)
                Button("Aktualisieren") { Task { await load() } }.disabled(loading)
            }
            .padding(12)
            Divider()
            LogTextView(text: text)
        }
        .frame(minWidth: 560, minHeight: 360)
        .task { await load() }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        switch await store.logs(job) {
        case .success(let logs):
            text = SafeText.log(logs.output)
            failed = false
            let info = logs.info
            switch info.state {
            case .running: state = "läuft"
            case .queued: state = "wartet"
            case .done: state = info.exit.map { $0 == 0 ? "fertig, grün" : "fertig, Exit \($0)" } ?? "fertig"
            }
        case .failure(let error):
            failed = true
            state = SafeText.printable(error.message)
        }
    }
}

/// Großer Text ohne SwiftUI-Text: bis zu 1 MiB Log bleibt flüssig.
struct LogTextView: NSViewRepresentable {
    var text: String

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        if let view = scroll.documentView as? NSTextView {
            view.isEditable = false
            view.isSelectable = true
            view.isRichText = false
            view.font = .monospacedSystemFont(ofSize: 11.5, weight: .regular)
            view.textContainerInset = NSSize(width: 8, height: 8)
        }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? NSTextView, view.string != text else { return }
        let atBottom = scroll.verticalScroller.map { $0.floatValue > 0.98 } ?? true
        view.string = text
        if atBottom { view.scrollToEndOfDocument(nil) }
    }
}
