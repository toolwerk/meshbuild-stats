// Zeichnet das App-Symbol (Raute aus vier Knoten) in alle Größen des AppIcon-Sets.
// Aufruf: swift scripts/make-icon.swift <Ziel>/AppIcon.appiconset
// Die Geometrie entspricht MeshGlyph im Kern (20er-Raster), hier kopiert, damit das
// Skript ohne Paket läuft.
import AppKit

let nodes: [CGPoint] = [CGPoint(x: 10, y: 3.5), CGPoint(x: 4, y: 10), CGPoint(x: 16, y: 10), CGPoint(x: 10, y: 16.5)]

func render(_ pixels: Int) -> Data {
    let s = CGFloat(pixels)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    // Fläche nach Apples Raster: 824 von 1024, Eckradius 185.
    let inset = s * 100 / 1024
    let body = CGRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let radius = s * 185 / 1024
    let shape = CGPath(roundedRect: body, cornerWidth: radius, cornerHeight: radius, transform: nil)

    // Schatten unter der Fläche.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 10 / 1024), blur: s * 20 / 1024,
                  color: CGColor(gray: 0, alpha: 0.35))
    ctx.addPath(shape); ctx.setFillColor(CGColor(gray: 0.1, alpha: 1)); ctx.fillPath()
    ctx.restoreGState()

    // Dunkler Verlauf, oben heller.
    ctx.saveGState()
    ctx.addPath(shape); ctx.clip()
    let gradient = CGGradient(colorsSpace: space, colors: [
        CGColor(srgbRed: 0.20, green: 0.25, blue: 0.33, alpha: 1),
        CGColor(srgbRed: 0.07, green: 0.09, blue: 0.13, alpha: 1),
    ] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: body.maxY), end: CGPoint(x: 0, y: body.minY), options: [])
    ctx.restoreGState()

    // Glyph: 20er-Raster auf 60 % der Fläche, y nach oben gespiegelt.
    let g = body.width * 0.6
    let origin = CGPoint(x: body.midX - g / 2, y: body.midY - g / 2)
    func point(_ p: CGPoint) -> CGPoint { CGPoint(x: origin.x + p.x / 20 * g, y: origin.y + (20 - p.y) / 20 * g) }
    let p = nodes.map(point)
    let lines = CGMutablePath()
    lines.move(to: p[0]); lines.addLine(to: p[1]); lines.addLine(to: p[3]); lines.addLine(to: p[2]); lines.closeSubpath()
    lines.move(to: p[1]); lines.addLine(to: p[2])
    lines.move(to: p[0]); lines.addLine(to: p[3])
    ctx.addPath(lines)
    ctx.setStrokeColor(CGColor(srgbRed: 0.85, green: 0.89, blue: 0.94, alpha: 0.9))
    ctx.setLineWidth(g / 20 * 1.3); ctx.setLineCap(.round); ctx.setLineJoin(.round)
    ctx.strokePath()

    // Knoten grün wie „frei“, mit dunklem Rand gegen die Linien.
    let r = g / 20 * 2.4
    for c in p {
        let dot = CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)
        ctx.setFillColor(CGColor(srgbRed: 0.07, green: 0.09, blue: 0.13, alpha: 1))
        ctx.fillEllipse(in: dot.insetBy(dx: -r * 0.35, dy: -r * 0.35))
        ctx.setFillColor(CGColor(srgbRed: 0.20, green: 0.80, blue: 0.40, alpha: 1))
        ctx.fillEllipse(in: dot)
    }
    let image = ctx.makeImage()!
    return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
}

let target = URL(filePath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try render(points * scale).write(to: target.appending(path: name))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    .write(to: target.appending(path: "Contents.json"))
