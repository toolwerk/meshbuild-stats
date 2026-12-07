import MeshBuildStatsCore
import SwiftUI

/// Einstellungen (SPEC §7). Kein Abschnitt für Rechner oder Grenzen: die ändert nur die
/// Person im Terminal.
struct SettingsView: View {
    @Bindable var settings: AppSettings
    let store: MeshStore
    /// Nil in Demo und Screenshots.
    var updater: UpdaterController? = nil

    var body: some View {
        Form {
            Section("Anzeige") {
                Picker("Menüleiste", selection: $settings.menuBarMode) {
                    ForEach(MenuBarMode.allCases) { Text($0.label).tag($0) }
                }
                Picker("Startseite", selection: $settings.startPage) {
                    ForEach(StartPage.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Toggle("Zustandsfarbe im Symbol", isOn: $settings.useStateColor)
                Toggle("Dieser Mac in der Rechnerliste", isOn: $settings.showLocal)
                Toggle("Bei Anmeldung starten", isOn: Binding(
                    get: { settings.launchAtLogin }, set: { settings.launchAtLogin = $0 }))
                Toggle("Übersicht mit \(HotKey.label) öffnen", isOn: $settings.hotKeyEnabled)
            }
            Section("Mitteilungen") {
                Toggle("Auftrag fertig (ab 1 Min. oder losgelöst)", isOn: $settings.notifyDone)
                Toggle("Auftrag gescheitert", isOn: $settings.notifyFailed)
                Toggle("Rechner weg, geleert, Platte knapp", isOn: $settings.notifyHosts)
            }
            Section("Aktualisierung") {
                Picker("Popover offen oder Auftrag aktiv", selection: $settings.activeInterval) {
                    ForEach(AppSettings.activeChoices, id: \.self) { Text("alle \(Int($0)) s").tag($0) }
                }
                Picker("Sonst", selection: $settings.idleInterval) {
                    ForEach(AppSettings.idleChoices, id: \.self) { value in
                        Text(value < 60 ? "alle \(Int(value)) s" : "alle \(Int(value / 60)) Min.").tag(value)
                    }
                }
                LabeledContent("meshbuild") {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(store.cli?.executable.path ?? "nicht gefunden")
                            .font(.system(size: 11, design: .monospaced))
                            .textSelection(.enabled)
                        if let version = store.cliVersion {
                            Text(version).font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            updatesSection
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: settings.showLocal) { store.poke() }
        .onChange(of: settings.activeInterval) { store.poke() }
        .onChange(of: settings.idleInterval) { store.poke() }
    }

    /// Sparkle, nur in der veröffentlichten App (SPEC §7).
    private var updatesSection: some View {
        let available = updater?.isAvailable == true
        return Section("Updates") {
            Toggle("Automatisch nach Updates suchen", isOn: Binding(
                get: { updater?.automaticallyChecks ?? false },
                set: { updater?.automaticallyChecks = $0 }))
                .disabled(!available)
            LabeledContent("Version") {
                HStack(spacing: 8) {
                    Text(Self.version).textSelection(.enabled)
                    Button("Jetzt suchen") { updater?.checkForUpdates() }
                        .disabled(!available)
                }
            }
            if !available {
                Text("Updates nur in der veröffentlichten App")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let short = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }
}
