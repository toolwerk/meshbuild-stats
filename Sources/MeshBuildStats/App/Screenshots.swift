#if DEBUG
import AppKit
import MeshBuildStatsCore
import SwiftUI

/// `make screenshots`: rendert Popover-Seiten und Menüleisten-Symbol als PNG (nur
/// Demo-Werte, keine Abfrage). Braucht keine Freigabe für Bildschirmaufnahme.
@MainActor
struct Screenshots {
    let store: MeshStore
    let settings: AppSettings

    func run(into directory: URL) {
        Task {
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                store.showDemo()
                for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                    func file(_ name: String) -> URL { directory.appending(path: "\(name)-\(suffix).png") }
                    for (name, page) in Self.pages {
                        try render(card(PopoverView(store: store, page: page, actions: .init(openSettings: {}, openLog: { _ in }))), appearance, to: file(name))
                    }
                    try render(menuBar, appearance, to: file("menubar"))
                    for (name, view) in extraViews() {
                        try render(view, appearance, to: file(name))
                    }
                }
                NSApp.terminate(nil)
            } catch {
                FileHandle.standardError.write(Data("Screenshots fehlgeschlagen: \(error)\n".utf8))
                exit(1)
            }
        }
    }

    static var pages: [(String, PopoverPage)] { [("jobs", .jobs), ("hosts", .hosts), ("history", .history)] }

    /// Die beiden Widgets mit denselben Demo-Werten.
    func extraViews() -> [(String, AnyView)] {
        let snapshot = DemoData.widgetSnapshot()
        func tile(_ content: some View, width: CGFloat) -> some View {
            content
                .padding(14)
                .frame(width: width, height: 158)
                .background(RoundedRectangle(cornerRadius: 20).fill(Color(nsColor: .windowBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.separator))
        }
        let view = HStack(spacing: 16) {
            tile(SlotsWidgetView(snapshot: snapshot), width: 158)
            tile(HistoryWidgetView(snapshot: snapshot), width: 338)
        }
        .padding(20)
        .background(Color(nsColor: .underPageBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .padding(1)
        return [("widgets", AnyView(view))]
    }

    private func card(_ content: some View) -> some View {
        content
            .environment(\.staticRendering, true)
            .background(Color(nsColor: .windowBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.separator))
            .padding(1)
    }

    private var menuBar: some View {
        let snapshot = store.snapshot
        let total = snapshot?.totalSlots ?? 0, free = snapshot?.freeSlots ?? 0
        return HStack(spacing: 22) {
            ForEach(MenuBarMode.allCases) { mode in
                VStack(spacing: 8) {
                    Image(nsImage: StatusIcon.image(.init(
                        mode: mode, indicator: .running, colored: true, free: free, total: total,
                        progress: 0.78, busy: total > 0 ? Double(total - free) / Double(total) : 0)))
                    .padding(.horizontal, 10)
                    .frame(height: 24)
                    .background(RoundedRectangle(cornerRadius: 5).fill(.quaternary))
                    Text(mode.label).font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(Color(nsColor: .windowBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator))
        .padding(1)
    }

    private func render(_ view: some View, _ appearance: NSAppearance.Name, to url: URL) throws {
        let scheme: ColorScheme = appearance == .darkAqua ? .dark : .light
        let renderer = ImageRenderer(content: view.environment(\.colorScheme, scheme))
        renderer.scale = 2
        renderer.isOpaque = false
        var image: CGImage?
        NSAppearance(named: appearance)!.performAsCurrentDrawingAppearance {
            image = renderer.cgImage
        }
        guard let image,
              let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: url)
        print(url.lastPathComponent)
    }
}
#endif
