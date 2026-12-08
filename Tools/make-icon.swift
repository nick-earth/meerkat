import AppKit

@main struct MakeIcon {
    static func main() throws {
        // make-icon glyph <png>: three meerkats in black, 1024 pixels, for Tools/dmg/make-volume-icon.py
        if CommandLine.arguments[1] == "glyph" {
            let c = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.translateBy(x: 0, y: 1024); c.scaleBy(x: 1, y: -1)
            Art.drawGlyph(c, size: 1024)
            return try NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
                .write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
        }
        // make-icon shapes: the meerkats' outlines as SVG path data, for the website (meerkat.nick.earth) to draw them
        if CommandLine.arguments[1] == "shapes" {
            func d(_ path: CGPath) -> String {
                var out = ""
                func n(_ v: CGFloat) -> String { String(format: "%.2f", v).replacingOccurrences(of: ".00", with: "") }
                path.applyWithBlock { e in
                    let q = e.pointee.points
                    switch e.pointee.type {
                    case .moveToPoint: out += "M\(n(q[0].x)) \(n(q[0].y))"
                    case .addLineToPoint: out += "L\(n(q[0].x)) \(n(q[0].y))"
                    case .addQuadCurveToPoint: out += "Q\(n(q[0].x)) \(n(q[0].y)) \(n(q[1].x)) \(n(q[1].y))"
                    case .addCurveToPoint: out += "C\(n(q[0].x)) \(n(q[0].y)) \(n(q[1].x)) \(n(q[1].y)) \(n(q[2].x)) \(n(q[2].y))"
                    case .closeSubpath: out += "Z"
                    @unknown default: break
                    }
                }
                return out
            }
            let shapes: [String: Any] = [
                "body": d(Art.body), "chest": d(Art.chest), "arm": d(Art.arm), "ear": d(Art.ear), "patch": d(Art.patch), "nose": d(Art.nose),
                "shape": d(Art.shape), "face": Art.face.map(d),
                "family": Art.family.map { [$0.nose, $0.top, $0.size, $0.pale] }, "order": Art.order,
                "crop": Art.crop, "left": Art.left, "top": Art.top, "scale": Art.scale, "width": Art.width,
                "height": Art.height, "headroom": Art.headroom,
            ]
            let json = try JSONSerialization.data(withJSONObject: shapes, options: [.sortedKeys])
            return print(String(data: json, encoding: .utf8)!)
        }
        let folder = URL(fileURLWithPath: CommandLine.arguments[1])
        // No 16 or 32 point versions: macOS sets those on a grey plate, but scales the larger ones down cleanly.
        for (points, scale) in [(128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
            let px = points * scale
            let c = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.translateBy(x: 0, y: CGFloat(px)); c.scaleBy(x: 1, y: -1)
            Art.drawIcon(c, size: CGFloat(px))
            let png = NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
            try png.write(to: folder.appendingPathComponent("icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"))
        }
    }
}
