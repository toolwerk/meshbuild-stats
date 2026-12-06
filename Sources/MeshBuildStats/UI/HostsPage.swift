import MeshBuildStatsCore
import SwiftUI

/// Seite „Rechner“ (SPEC §4.2).
struct HostsPage: View {
    let store: MeshStore
    @State private var copied = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            if let snapshot = store.snapshot {
                content(snapshot, now: context.date)
            } else {
                Text(store.cli == nil ? "meshbuild ist nicht installiert." : "Frage die Rechner ab …")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(PopoverView.inset)
            }
        }
    }

    private func content(_ snapshot: MeshSnapshot, now: Date) -> some View {
        PopoverScroll(maxHeight: 520) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text("\(snapshot.freeSlots) von \(snapshot.totalSlots)").font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                    Text("Plätzen frei").font(.system(size: 12.5)).foregroundStyle(.secondary)
                    Spacer()
                    if snapshot.awayCount > 0 {
                        ChipView(text: snapshot.awayCount == 1 ? "1 Rechner weg" : "\(snapshot.awayCount) Rechner weg", indicator: .unknown)
                    }
                }
                .padding(.bottom, 6)
                ForEach(Array(snapshot.machines.enumerated()), id: \.element.id) { index, machine in
                    if index > 0 { Divider() }
                    MachineRow(machine: machine, snapshot: snapshot, now: now)
                }
                if !snapshot.outdated.isEmpty {
                    outdatedHint(snapshot)
                }
            }
            .padding(.horizontal, PopoverView.inset)
            .padding(.vertical, 10)
        }
    }

    /// Die App führt den Befehl nie aus: er braucht Touch ID und gehört der Person.
    private func outdatedHint(_ snapshot: MeshSnapshot) -> some View {
        let command = "meshbuild update --all"
        let names = snapshot.outdated.map(\.name).joined(separator: ", ")
        return VStack(alignment: .leading, spacing: 5) {
            Text("\(names): andere Version als dieser Mac (\(snapshot.cliVersion)).")
                .font(.system(size: 11.5, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
            Text("Im Checkout von meshbuild-cli ausführen, mit Touch ID:").font(.system(size: 11.5))
            HStack {
                Text(command).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                Spacer()
                SmallButton(title: copied ? "Kopiert" : "Befehl kopieren") {
                    copyToPasteboard(command)
                    copied = true
                }
            }
        }
        .padding(9)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.opacity(0.12)))
        .padding(.top, 10)
    }
}

struct MachineRow: View {
    let machine: Machine
    let snapshot: MeshSnapshot
    let now: Date

    var body: some View {
        let chips = MachineChip.of(machine, in: snapshot)
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 7) {
                StatusDot(indicator: Indicator.of(machine))
                Text(machine.name)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(machine.isAway || machine.off ? Color.secondary : Color.primary)
                    .lineLimit(1)
                Text(caption).font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 4)
                ForEach(chips, id: \.self) { chip in
                    ChipView(text: chip.label(now: now), indicator: chip.indicator)
                }
                if let slots = machine.queue?.slots {
                    SlotBoxes(own: machine.ownRunning, other: machine.otherBusy, total: slots.total)
                }
            }
            if let queue = machine.queue, !machine.off {
                Group {
                    meter("Last", fraction: machine.loadFraction,
                          value: "\(Format.decimal(queue.load1m)) / \(Format.decimal(queue.maxLoad))",
                          warn: machine.loadFraction >= 0.8)
                    if machine.ramIsTight {
                        meter("RAM", fraction: 1 - Double(queue.ramFreeGB) / Double(max(queue.ramFreeGB + 1, 2 * queue.minFreeRamGB)),
                              value: "\(queue.ramFreeGB) GiB frei", warn: true)
                    }
                    if queue.shortOfDisk, let free = queue.diskFreeGB {
                        meter("Platte", fraction: 0.94, value: "\(free) GiB frei", warn: true)
                    }
                    if machine.otherBusy > 0 {
                        Text(machine.otherBusy == 1 ? "1 Platz von einer anderen Person belegt" : "\(machine.otherBusy) Plätze von anderen belegt")
                            .font(.system(size: 11.5)).foregroundStyle(.secondary)
                    }
                }
                .opacity(machine.isAway ? 0.5 : 1)
            }
            if let error = machine.error {
                Text(error).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2).textSelection(.enabled)
            }
        }
        .padding(.vertical, 7)
    }

    private var caption: String {
        if machine.isLocal { return machine.off ? "Dienst läuft nicht" : "lokal" }
        guard let cpus = machine.queue?.cpus else { return "" }
        return "\(cpus) Kerne"
    }

    private func meter(_ label: String, fraction: Double, value: String, warn: Bool) -> some View {
        HStack(spacing: 8) {
            Text(label).frame(width: 40, alignment: .leading)
            MeterBar(fraction: fraction, color: warn ? Indicator.attention.color : Indicator.free.color)
            Text(value).monospacedDigit().frame(width: 96, alignment: .trailing)
        }
        .font(.system(size: 11.5))
        .foregroundStyle(.secondary)
    }
}
