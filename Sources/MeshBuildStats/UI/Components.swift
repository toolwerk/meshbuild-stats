import AppKit
import MeshBuildStatsCore
import SwiftUI

struct StatusDot: View {
    var indicator: Indicator
    var body: some View {
        Circle().fill(indicator.color).frame(width: 7, height: 7)
    }
}

struct ChipView: View {
    var text: String
    var indicator: Indicator
    var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(indicator.color)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .overlay(Capsule().strokeBorder(indicator.color.opacity(0.8), lineWidth: 1))
            .fixedSize()
    }
}

/// Schlanker Balken mit Füllung, optional mit Marke.
struct MeterBar: View {
    var fraction: Double
    var color: Color
    var height: CGFloat = 4

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.1))
                Capsule().fill(color).frame(width: geo.size.width * min(max(fraction, 0), 1))
            }
        }
        .frame(height: height)
    }
}

/// Balken mit Takt-Marke und schraffiertem Überzug (SPEC §4.1).
struct TaktBar: View {
    var takt: Takt

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.1))
                Capsule().fill(Indicator.running.color).frame(width: w * takt.fill)
                if takt.overrun > 0 {
                    Hatch()
                        .fill(Indicator.attention.color)
                        .frame(width: w * takt.overrun)
                        .clipShape(Rectangle())
                        .offset(x: w * takt.marker)
                }
                Rectangle()
                    .fill(Color.primary.opacity(0.55))
                    .frame(width: 2, height: 12)
                    .offset(x: w * takt.marker - 1)
            }
        }
        .frame(height: 6)
        .accessibilityLabel(takt.text)
    }
}

/// Schräge Streifen für den Überzug.
struct Hatch: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let step: CGFloat = 5
        var x = rect.minX - rect.height
        while x < rect.maxX {
            path.move(to: CGPoint(x: x, y: rect.maxY))
            path.addLine(to: CGPoint(x: x + 2, y: rect.maxY))
            path.addLine(to: CGPoint(x: x + 2 + rect.height, y: rect.minY))
            path.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
            path.closeSubpath()
            x += step
        }
        return path
    }
}

/// Plätze als Kästchen: blau eigene, grau fremde, leer frei.
struct SlotBoxes: View {
    var own: Int
    var other: Int
    var total: Int

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<max(total, 0), id: \.self) { i in
                RoundedRectangle(cornerRadius: 2)
                    .fill(i < own ? Indicator.running.color : i < own + other ? Color.gray : Color.primary.opacity(0.12))
                    .frame(width: 12, height: 8)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(total - own - other) von \(total) Plätzen frei")
    }
}

/// Kapsel-Umschalter wie bei Token Stats.
struct PageSwitch<Page: Hashable>: View {
    var pages: [(Page, String)]
    @Binding var selection: Page

    var body: some View {
        HStack(spacing: 2) {
            ForEach(pages, id: \.0) { page, title in
                Button {
                    selection = page
                } label: {
                    Text(title)
                        .font(.system(size: 11.5, weight: selection == page ? .semibold : .regular))
                        .foregroundStyle(selection == page ? Color.primary : Color.secondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background {
                            if selection == page {
                                Capsule().fill(Color(nsColor: .controlBackgroundColor)).shadow(color: .black.opacity(0.15), radius: 1, y: 0.5)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(Capsule().fill(Color.primary.opacity(0.07)))
    }
}

/// Gerahmter Knopf mit eigener Fläche, 26 pt hoch (wie Token Stats).
struct FramedButton<Label: View>: View {
    var action: () -> Void
    @ViewBuilder var label: () -> Label

    var body: some View {
        Button(action: action) {
            label()
                .font(.system(size: 11.5))
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 8)
                .frame(minWidth: 26, minHeight: 26)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .controlBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.primary.opacity(0.12)))
                .contentShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
    }
}

/// Kleiner Knopf in Auftragszeilen.
struct SmallButton: View {
    var title: String
    var destructive = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5))
                .foregroundStyle(destructive ? Color.red : Color.primary)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .controlBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.primary.opacity(0.12)))
        }
        .buttonStyle(.plain)
    }
}

/// Zahnrad mit echten Zähnen (ein Kreis mit Strahlen liest sich als Sonne).
struct GearIcon: View {
    var body: some View {
        Image(systemName: "gearshape").font(.system(size: 11.5))
    }
}

func copyToPasteboard(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
}

extension EnvironmentValues {
    /// Offscreen gezeichnet (Screenshots): ImageRenderer zeichnet keine ScrollView.
    @Entry var staticRendering = false
    /// Die Übersicht steht im eigenen Fenster: Breite und Höhe folgen dem Fenster.
    @Entry var overviewWindow = false
}

/// ScrollView mit Höchsthöhe, die sich an den Inhalt anschmiegt; offscreen ohne Scrollen.
struct PopoverScroll<Content: View>: View {
    var maxHeight: CGFloat
    @ViewBuilder var content: () -> Content
    @Environment(\.staticRendering) private var staticRendering
    @Environment(\.overviewWindow) private var overviewWindow

    var body: some View {
        if staticRendering {
            content()
        } else if overviewWindow {
            ScrollView { content() }
                .frame(maxHeight: .infinity, alignment: .top)
        } else {
            ScrollView { content() }
                .frame(maxHeight: maxHeight)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
