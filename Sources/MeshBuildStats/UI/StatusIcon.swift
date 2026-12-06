import AppKit
import MeshBuildStatsCore

/// Zeichnet das Menüleisten-Symbol in den drei Anzeige-Modi (SPEC §3).
enum StatusIcon {
    struct Input: Equatable {
        var mode: MenuBarMode
        var indicator: Indicator
        var colored: Bool
        var free: Int
        var total: Int
        /// Fortschritt des am längsten laufenden eigenen Auftrags gegen seine übliche Dauer.
        var progress: Double?
        /// Belegte Plätze, 0…1.
        var busy: Double
    }

    static let height: CGFloat = 18

    static func image(_ input: Input) -> NSImage {
        let tint: NSColor? = input.colored && input.indicator != .unknown ? input.indicator.nsColor : nil
        let glyph = CGRect(x: 1, y: 1, width: 16, height: 16)
        var width: CGFloat = 18
        var text: NSAttributedString?

        switch input.mode {
        case .icon:
            break
        case .iconSlots:
            let label = input.total > 0 ? "\(input.free)/\(input.total)" : "–"
            let string = NSAttributedString(string: label, attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold),
                .foregroundColor: tint ?? NSColor.black,
            ])
            text = string
            width += 3 + ceil(string.size().width)
        case .iconBars:
            width += 3 + 22
        }

        let image = NSImage(size: NSSize(width: width, height: height), flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            let color = (tint ?? .black).cgColor
            context.setStrokeColor(color)
            context.setFillColor(color)
            context.setLineWidth(MeshGlyph.lineWidth(in: glyph))
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.addPath(MeshGlyph.strokes(in: glyph))
            context.strokePath()
            context.addPath(MeshGlyph.fills(in: glyph))
            context.fillPath()

            let x = glyph.maxX + 4
            if let text {
                text.draw(at: NSPoint(x: x, y: (height - text.size().height) / 2))
            } else if input.mode == .iconBars {
                let rows: [(Double?, NSColor)] = [(input.progress, .systemBlue), (input.busy, .systemGray)]
                for (row, (value, barColor)) in rows.enumerated() {
                    let y = 5.5 + CGFloat(row) * 5
                    context.setFillColor((tint ?? .black).withAlphaComponent(0.3).cgColor)
                    context.fill(CGRect(x: x, y: y, width: 22, height: 3))
                    guard let value else { continue }
                    context.setFillColor((tint == nil ? NSColor.black : barColor).cgColor)
                    context.fill(CGRect(x: x, y: y, width: 22 * min(max(value, 0), 1), height: 3))
                }
            }
            return true
        }
        // Ohne Zustandsfarbe: Vorlage, damit Hell und Dunkel von selbst passen.
        image.isTemplate = tint == nil
        return image
    }
}

extension Indicator {
    var nsColor: NSColor {
        switch self {
        case .unknown: .secondaryLabelColor
        case .free: .systemGreen
        case .attention: .systemOrange
        case .running: .systemBlue
        case .failed: .systemRed
        }
    }
}
