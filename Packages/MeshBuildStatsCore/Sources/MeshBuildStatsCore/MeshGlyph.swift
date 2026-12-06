import CoreGraphics
import SwiftUI

/// Das Symbol: vier Knoten in einer Raute, verbunden wie ein kleines Netz (SPEC §3).
public enum MeshGlyph {
    /// Knoten oben, links, rechts, unten in Einheiten eines 20er-Rasters.
    static let nodes: [CGPoint] = [CGPoint(x: 10, y: 3.5), CGPoint(x: 4, y: 10), CGPoint(x: 16, y: 10), CGPoint(x: 10, y: 16.5)]

    public static func lineWidth(in rect: CGRect) -> CGFloat { rect.width / 20 * 1.6 }

    /// Verbindungen: Raute plus Kreuz.
    public static func strokes(in rect: CGRect) -> CGPath {
        let p = nodes.map { point($0, in: rect) }
        let path = CGMutablePath()
        path.move(to: p[0]); path.addLine(to: p[1]); path.addLine(to: p[3]); path.addLine(to: p[2]); path.closeSubpath()
        path.move(to: p[1]); path.addLine(to: p[2])
        path.move(to: p[0]); path.addLine(to: p[3])
        return path
    }

    public static func fills(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let r = rect.width / 20 * 2.3
        for node in nodes {
            let c = point(node, in: rect)
            path.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
        }
        return path
    }

    private static func point(_ p: CGPoint, in rect: CGRect) -> CGPoint {
        CGPoint(x: rect.minX + p.x / 20 * rect.width, y: rect.minY + p.y / 20 * rect.height)
    }
}

/// Das Symbol als SwiftUI-View, in der Vordergrundfarbe.
public struct MeshIcon: View {
    var size: CGFloat

    public init(size: CGFloat = 16) { self.size = size }

    public var body: some View {
        Canvas { context, canvas in
            let rect = CGRect(origin: .zero, size: canvas)
            context.stroke(Path(MeshGlyph.strokes(in: rect)), with: .foreground,
                           style: StrokeStyle(lineWidth: MeshGlyph.lineWidth(in: rect), lineCap: .round, lineJoin: .round))
            context.fill(Path(MeshGlyph.fills(in: rect)), with: .foreground)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
