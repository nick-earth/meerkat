import AppKit

/// Meerkat's meerkats: the app icon (a family of five on lookout, in flat tints of the app's terracotta), the symbol on the
/// disk image's drive icon, and the menu bar (one meerkat per running server, up to five, each rising out of a crouch).
/// One meerkat traced from a real one standing on lookout: 100 units from the top of its head to its feet, y down,
/// facing right. A small head on a long thin neck, a long snout, a slim body that fills out into a pear-shaped belly,
/// arms hanging in front of the chest.
enum Art {
    static let brandTop = CGColor(srgbRed: 1, green: 0.58, blue: 0.4, alpha: 1)
    static let brandBottom = CGColor(srgbRed: 0.894, green: 0.4, blue: 0.227, alpha: 1)

    // MARK: Shapes

    /// A smooth closed outline through the points (Catmull-Rom). A point given twice makes a sharp corner there.
    private static func smooth(_ q: [(CGFloat, CGFloat)]) -> CGPath {
        let pts = q.map { CGPoint(x: $0.0, y: $0.1) }, n = pts.count, m = CGMutablePath()
        m.move(to: pts[0])
        for i in 0..<n {
            let p0 = pts[(i - 1 + n) % n], p1 = pts[i], p2 = pts[(i + 1) % n], p3 = pts[(i + 2) % n]
            if p1 == p2 { continue }
            let c1 = p1 == p0 ? p1 : CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
            let c2 = p2 == p3 ? p2 : CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            m.addCurve(to: p2, control1: c1, control2: c2)
        }
        m.closeSubpath()
        return m
    }
    private static func oval(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ degrees: CGFloat) -> CGPath {
        var t = CGAffineTransform(translationX: x, y: y).rotated(by: degrees * .pi / 180)
        return CGPath(ellipseIn: CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2), transform: &t)
    }
    private static func moved(_ path: CGPath, _ t: CGAffineTransform) -> CGPath { var t = t; return path.copy(using: &t)! }

    static let body = smooth([
        (42.6, 7.4), (42.6, 7.4),                                 // tip of the nose
        (36.5, 4.0), (30.5, 1.0), (25.5, 0.4), (21.0, 3.0),       // snout, brow, crown, back of the head
        (19.6, 9.0), (19.3, 17.5), (18.4, 29), (18.5, 45),        // nape, neck, shoulders, back
        (19.3, 58), (19.4, 66),                                   // lower back
        (14.5, 78), (8.0, 90), (1.6, 100), (1.6, 100),            // tail out behind, down to the ground
        (5.0, 99.8), (12.5, 87), (19.0, 76.5),                    // underside of the tail
        (21.0, 84), (20.6, 95), (21.0, 99.6), (21.0, 99.6),       // back leg down to the heel
        (28.0, 100), (28.0, 100), (27.6, 95.5),                   // foot
        (29.0, 99.6), (34.0, 100), (34.0, 100), (32.8, 93),       // far foot
        (32.6, 84), (35.2, 70), (36.6, 57),                       // thigh and belly
        (36.0, 44), (34.8, 31), (33.4, 20), (33.6, 13.5),         // chest, throat
        (36.8, 10.4), (40.6, 9.2),                                // under the jaw and snout
    ])
    static let arm = smooth([(29.6, 27), (33.6, 32), (36.4, 41), (40.2, 49.5), (41.6, 54.5), (41.0, 59.6), (41.0, 59.6),
                                     (39.0, 57.2), (37.4, 51.5), (33.0, 45.5), (28.6, 37)])
    static let chest = smooth([(32.4, 12), (30.6, 30), (30.2, 50), (31.6, 72), (60, 72), (60, 12)]).intersection(body)
    static let ear = oval(24.6, 6.8, 1.7, 2.4, 12)
    static let patch = oval(32.8, 6.0, 3.3, 1.9, 16)
    static let nose = oval(42.2, 7.5, 1.2, 1.0, 20)

    // MARK: The app icon

    /// The app's terracotta moved towards white (above 0) or black (below 0).
    static func tint(_ a: CGFloat) -> CGColor {
        let base: [CGFloat] = [228, 102, 58]
        let c = base.map { v in (a >= 0 ? v + (255 - v) * a : v * (1 + a)) / 255 }
        return CGColor(srgbRed: c[0], green: c[1], blue: c[2], alpha: 1)
    }

    /// A family of five on lookout, every head at its own height, all looking right: three further back in deeper
    /// tints, two nearer and lower. Back to front, each as (where its nose is, its top, its size, how pale).
    static let family: [(nose: CGFloat, top: CGFloat, size: CGFloat, pale: CGFloat)] =
        [(430, 300, 10.5, 0.30), (905, 90, 12.4, 0.40), (650, 170, 12, 0.50), (560, 430, 14, 0.64), (860, 390, 14, 0.78)]

    /// The icon's tile: its top and bottom colours, and its corner on the 1024 tile.
    static let tileTop: CGFloat = 0.12, tileBottom: CGFloat = -0.04, tileCorner: CGFloat = 231

    /// The icon's pieces back to front, on the 1024 tile with y down (the canvas Icon Composer uses too): each one shape
    /// in one colour, given as how far it sits from the terracotta (see `tint`). Tools/make-icon.swift turns these into
    /// the light, dark and tinted icon for macOS 26.
    static let iconParts: [(name: String, path: CGPath, tint: CGFloat)] = family.enumerated().flatMap { i, m -> [(name: String, path: CGPath, tint: CGFloat)] in
        let place = CGAffineTransform(translationX: m.nose - 42.6 * m.size, y: m.top).scaledBy(x: m.size, y: m.size)
        let face = CGMutablePath(); face.addPath(moved(patch, place)); face.addPath(moved(nose, place))
        return [("meerkat\(i + 1)-body", moved(body, place), m.pale), ("meerkat\(i + 1)-chest", moved(chest, place), min(1, m.pale + 0.2)),
                ("meerkat\(i + 1)-arm", moved(arm, place), m.pale - 0.1), ("meerkat\(i + 1)-ear", moved(ear, place), -0.45),
                ("meerkat\(i + 1)-face", face, -0.7)]
    }

    /// The icon, in a context `size` pixels square with y down. Laid out like Giraffe's: a 1024 grid with the tile in
    /// the 824 square in the middle. `color` picks each piece's colour from its tint (the light icon by default).
    static func drawIcon(_ c: CGContext, size: CGFloat, tile: (top: CGColor, bottom: CGColor)? = nil, color: (CGFloat) -> CGColor = tint) {
        c.saveGState()
        c.scaleBy(x: size / 1024, y: size / 1024)
        c.translateBy(x: 100, y: 100)
        c.scaleBy(x: 824.0 / 1024, y: 824.0 / 1024)
        c.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: 1024, height: 1024), cornerWidth: tileCorner, cornerHeight: tileCorner, transform: nil))
        c.clip()
        let colors = tile.map { [$0.top, $0.bottom] } ?? [tint(tileTop), tint(tileBottom)]
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: nil)!
        c.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 1024), options: [])
        for part in iconParts { c.setFillColor(color(part.tint)); c.addPath(part.path); c.fillPath() }
        c.restoreGState()
    }

    // MARK: The menu bar

    /// The icon's family, in one colour, cut off a little below the tallest one's belly: the same five meerkats in the
    /// same places, the far ones a little fainter as they're a shade deeper on the icon. They always take the same
    /// room, so the item never changes width; each running server brings one up, in this order (the tall one at the
    /// back first, then the near right one, the far left one last).
    static let order = [1, 4, 3, 2, 0]
    static let most = 5
    static let height: CGFloat = 15.5
    /// Room above the tallest head for hops and overshoots.
    static let headroom: CGFloat = 2.5
    /// Where the bar crops the icon's family (on its 1024 tile), and the part of the tile it shows.
    static let crop: CGFloat = 860, left: CGFloat = 166, top: CGFloat = 90
    static let scale = height / (crop - top)
    static let width = ((916 - left) * scale + 1).rounded(.up)

    /// One meerkat's state in the bar: `up` 0 (crouched, out of sight below the bar) to 1 (standing) and a little
    /// past while it overshoots, `tilt` a lean from the hips (positive forward, negative back), `lift` points up for
    /// a hop, `peek` 1 when it has sunk until only its head shows.
    struct Pose: Equatable { var up: CGFloat = 0, tilt: CGFloat = 0, lift: CGFloat = 0, peek: CGFloat = 0 }

    /// Where family member `f` is, in the bar's points with y down.
    private static func place(_ f: Int, _ p: Pose) -> CGAffineTransform {
        let m = family[f]
        let drop = (1 - p.up) * (crop - m.top + 30) + p.peek * (crop - m.top - 14.5 * m.size) - p.lift / scale
        let lean = (1 - min(p.up, 1)) * 0.2 + p.tilt
        return CGAffineTransform(scaleX: scale, y: scale).translatedBy(x: -left, y: -top)
            .translatedBy(x: m.nose - 42.6 * m.size, y: m.top + drop).scaledBy(x: m.size, y: m.size)
            .translatedBy(x: 26, y: 78).rotated(by: lean).translatedBy(x: -26, y: -78)
    }
    static let shape = body.union(arm)
    /// Its face cut out: the icon's eye patch, the ear as a little crescent (a round one reads as a second eye at this
    /// size), and a hairline that sets off the nose.
    static let face: [CGPath] = {
        let nose = CGMutablePath(), ear = CGMutablePath()
        nose.move(to: CGPoint(x: 40.0, y: 5.4)); nose.addQuadCurve(to: CGPoint(x: 39.8, y: 9.6), control: CGPoint(x: 38.9, y: 7.4))
        ear.move(to: CGPoint(x: 25.4, y: 4.0)); ear.addQuadCurve(to: CGPoint(x: 25.6, y: 9.6), control: CGPoint(x: 21.8, y: 6.6))
        return [patch, ear.copy(strokingWithWidth: 1.5, lineCap: .round, lineJoin: .round, miterLimit: 4),
                nose.copy(strokingWithWidth: 1.4, lineCap: .round, lineJoin: .round, miterLimit: 4)]
    }()

    /// The family in one colour, in a context with y down, `poses` in the order they come up (see `order`). Drawn back
    /// to front, each with a thin gap cut round it to keep it apart from the ones behind.
    static func drawBar(_ c: CGContext, poses: [Pose], ink: CGColor) {
        c.saveGState()
        c.clip(to: CGRect(x: -1, y: -headroom, width: width + 2, height: height + headroom))   // the bar's bottom crops them
        c.beginTransparencyLayer(auxiliaryInfo: nil)                                       // so the cut-outs clear only this
        for f in family.indices {
            guard let slot = order.firstIndex(of: f), slot < poses.count, poses[slot].up > 0 else { continue }
            let t = place(f, poses[slot]), g = moved(shape, t)
            // The icon's tints become strengths: one a little fainter for each meerkat standing in front of it (so one
            // alone is never faint), and on each a softer chest with the arm over it.
            let inFront = family.indices.filter { g in g > f && order.firstIndex(of: g).map { $0 < poses.count && poses[$0].up > 0 } == true }.count
            let strength = ink.alpha * (1 - 0.06 * CGFloat(inFront))
            func paint(_ path: CGPath, _ alpha: CGFloat) {
                c.setBlendMode(.clear); c.addPath(path); c.fillPath()
                c.setBlendMode(.normal); c.setFillColor(ink.copy(alpha: alpha)!); c.addPath(path); c.fillPath()
            }
            c.setBlendMode(.clear); c.addPath(g.copy(strokingWithWidth: 0.9, lineCap: .round, lineJoin: .round, miterLimit: 4)); c.fillPath()
            paint(g, strength)
            paint(moved(chest, t), strength * 0.62)
            paint(moved(arm, t), strength)
            c.setBlendMode(.clear); for part in face { c.addPath(moved(part, t)) }; c.fillPath()
        }
        c.endTransparencyLayer()
        c.restoreGState()
    }

    #if SNAPSHOT
    /// The menu bar family drawn the way the app icon draws them, not in one colour: terracotta, each a little paler
    /// towards the front as in the icon, a paler chest, the arm a shade deeper, and a round dark ear, eye patch and
    /// nose (docs/head/icon-style.svg is one of them). Only for Tools/snapshot's media-pack pictures of an idea the
    /// app doesn't use; real builds never have it.
    /// With `ink`, the same drawing in the menu bar's one colour (white on a dark bar, black on a light one): each
    /// meerkat's paleness becomes a strength, the chest a little softer and the arm a little stronger, and the round
    /// ear, eye patch and nose cut out, as the real menu bar cuts out its face.
    static func drawBarInIconStyle(_ c: CGContext, poses: [Pose], ink: CGColor? = nil) {
        c.saveGState()
        c.clip(to: CGRect(x: -1, y: -headroom, width: width + 2, height: height + headroom))
        c.beginTransparencyLayer(auxiliaryInfo: nil)
        for f in family.indices {
            guard let slot = order.firstIndex(of: f), slot < poses.count, poses[slot].up > 0 else { continue }
            let t = place(f, poses[slot]), g = moved(shape, t), pale = family[f].pale
            c.setBlendMode(.clear); c.addPath(g.copy(strokingWithWidth: 0.9, lineCap: .round, lineJoin: .round, miterLimit: 4)); c.fillPath()
            c.setBlendMode(.normal)
            if let ink {
                let strength = ink.alpha * (0.55 + 0.45 * pale)   // back ones fainter, front ones strongest
                func paint(_ path: CGPath, _ alpha: CGFloat) {
                    c.setBlendMode(.clear); c.addPath(path); c.fillPath()
                    c.setBlendMode(.normal); c.setFillColor(ink.copy(alpha: alpha)!); c.addPath(path); c.fillPath()
                }
                paint(g, strength)
                paint(moved(chest, t), strength * 0.62)
                paint(moved(arm, t), strength * 0.85)
                c.setBlendMode(.clear); for part in [ear, patch, nose] { c.addPath(moved(part, t)) }; c.fillPath()
                continue
            }
            for (path, shade) in [(g, pale), (moved(chest, t), min(1, pale + 0.2)), (moved(arm, t), pale - 0.1),
                                  (moved(ear, t), -0.45), (moved(patch, t), -0.7), (moved(nose, t), -0.7)] {
                c.setFillColor(tint(shade)); c.addPath(path); c.fillPath()
            }
        }
        c.endTransparencyLayer()
        c.restoreGState()
    }
    #endif

    static func menuBarImage(poses: [Pose], dark: Bool) -> NSImage {
        NSImage(size: NSSize(width: width, height: height + headroom), flipped: true) { _ in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            c.translateBy(x: 0, y: headroom)
            drawBar(c, poses: poses, ink: CGColor(gray: dark ? 1 : 0, alpha: dark ? 1 : 0.85))
            return true
        }
    }

    /// The panel's picture for nothing running: one meerkat, head and neck out of its burrow, over a low mound of earth
    /// that thins away to nothing at both ends. A template image, so it takes the colour of the text around it.
    static let quietSize = CGSize(width: 54, height: 33)
    static let quietImage: NSImage = {
        let image = NSImage(size: quietSize, flipped: true) { _ in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            let middle = quietSize.width / 2, rim: CGFloat = 23.5, floor: CGFloat = 32, half: CGFloat = 26, k: CGFloat = 0.98
            let t = CGAffineTransform(translationX: middle - 27 * k, y: 1).scaledBy(x: k, y: k)   // its neck in the middle
            let mound = CGMutablePath()
            mound.move(to: CGPoint(x: middle - half, y: floor))
            mound.addCurve(to: CGPoint(x: middle, y: rim), control1: CGPoint(x: middle - half * 0.58, y: floor), control2: CGPoint(x: middle - half * 0.58, y: rim))
            mound.addCurve(to: CGPoint(x: middle + half, y: floor), control1: CGPoint(x: middle + half * 0.58, y: rim), control2: CGPoint(x: middle + half * 0.58, y: floor))
            mound.closeSubpath()

            func paint(_ path: CGPath, _ alpha: CGFloat) {
                c.setBlendMode(.clear); c.addPath(path); c.fillPath()
                c.setBlendMode(.normal); c.setFillColor(CGColor(gray: 0, alpha: alpha)); c.addPath(path); c.fillPath()
            }
            c.beginTransparencyLayer(auxiliaryInfo: nil)      // so the cut-outs clear only this
            c.saveGState()
            c.clip(to: CGRect(x: 0, y: 0, width: quietSize.width, height: rim + 4))   // the rest of it is down the burrow
            paint(moved(body, t), 1)
            paint(moved(chest, t), 0.62)
            c.setBlendMode(.clear); for part in face { c.addPath(moved(part, t)) }; c.fillPath()
            c.restoreGState()
            // a thin gap round the mound keeps the two apart, as between the meerkats in the bar
            c.setBlendMode(.clear); c.addPath(mound.copy(strokingWithWidth: 2.2, lineCap: .round, lineJoin: .round, miterLimit: 4)); c.fillPath()
            paint(mound, 0.5)
            c.endTransparencyLayer()
            return true
        }
        image.isTemplate = true
        return image
    }()

    /// The symbol on the disk image's drive icon: the whole family standing, as in the menu bar, in black (the far
    /// ones fainter, so they come out a lighter terracotta on the drive).
    static func drawGlyph(_ c: CGContext, size: CGFloat) {
        c.saveGState()
        let k = size / max(width, height + headroom)
        c.translateBy(x: (size - width * k) / 2, y: (size - (height + headroom) * k) / 2 + headroom * k)
        c.scaleBy(x: k, y: k)
        drawBar(c, poses: Array(repeating: Pose(up: 1), count: most), ink: CGColor(gray: 0, alpha: 1))
        c.restoreGState()
    }

    // MARK: Motion. Each takes how far through it is, 0 to 1. Everything is straight up and down, and quick.

    /// Popping up: out of the crouch fast, a touch past standing, and a quick little bounce to settle.
    static let enterLength: Double = 0.42
    static func enter(_ t: CGFloat) -> Pose {
        if t < 0.55 { let g = 1 - t / 0.55; return Pose(up: 1.06 * (1 - g * g * g)) }
        let g = (t - 0.55) / 0.45
        return Pose(up: 1 + 0.06 * cos(g * 1.5 * .pi) * (1 - g))
    }
    /// Going home: a startled little chirp of a hop, then gone, straight down.
    static let exitLength: Double = 0.34
    static func exit(_ t: CGFloat) -> Pose {
        if t < 0.4 { let g = t / 0.4; return Pose(up: 1, lift: 1.3 * 4 * g * (1 - g)) }
        let g = (t - 0.4) / 0.6
        return Pose(up: 1 - g * g)
    }
    /// Sinking down to peek with nothing running, and back up.
    static let peekLength: Double = 0.35
    static func ease(_ t: CGFloat) -> CGFloat { t * t * (3 - 2 * t) }

    /// A busy meerkat's hops: a quick chirp straight up, and every third time a double. Each one keeps its own time so
    /// they don't jump together. Zero while resting between hops.
    static let hopEvery: Double = 0.7
    static func hop(_ slot: Int, at time: Double) -> Pose {
        let shifted = time + Double(slot) * 0.29, cycle = Int(shifted / hopEvery), phase = shifted.truncatingRemainder(dividingBy: hopEvery)
        func bounce(_ p: Double, _ length: Double, _ height: CGFloat) -> Pose {
            guard p >= 0, p < length else { return Pose(up: 1) }
            let g = CGFloat(p / length)
            return Pose(up: 1, lift: height * 4 * g * (1 - g))   // a jump's arc: quick off the ground, quick back down
        }
        if (cycle + slot) % 3 == 2 {
            let first = bounce(phase, 0.13, 1.3)
            return first.lift > 0 ? first : bounce(phase - 0.15, 0.13, 1.3)
        }
        return bounce(phase, 0.2, 1.9)
    }
    static func inAir(_ slot: Int, at time: Double) -> Bool { hop(slot, at: time).lift > 0 }
}
