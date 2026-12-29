import Foundation

// All design dimensions are in millimetres and follow a standard competition
// kendama (≈160 mm ken, 60 mm tama, 70 mm sarado, ≈40 cm string).
//
// Design frame of the ken: origin where the spike axis crosses the cup axis
// (the centre of the sarado), +y toward the spike tip, big cup on -x,
// small cup on +x, base cup at the bottom.

public enum KenDesign {
    public static let baseY = -110.0
    public static let tipY = 50.0
    public static let gripY = -60.0
    public static let tipR = 3.4
    public static let tipCenterY = tipY - tipR
    public static let spikeBaseY = 14.0
    public static let spikeBaseR = 7.2

    /// Half-width of the turned spindle (handle + spike) below the spike cone.
    public static let spindleProfile = Profile([
        (-110, 16.6), (-107, 17.0), (-101, 15.6), (-94, 12.4), (-84, 9.9), (-70, 8.7),
        (-58, 8.6), (-44, 10.0), (-32, 11.4), (-24, 11.6), (-16, 10.2), (-10, 9.0), (14, 7.2),
    ])

    public static func spindleRadius(_ y: Double) -> Double {
        if y < baseY { return 0 }
        if y <= spikeBaseY { return spindleProfile.value(y) }
        if y <= tipCenterY {
            let t = (y - spikeBaseY) / (tipCenterY - spikeBaseY)
            return spikeBaseR + (tipR - spikeBaseR) * t
        }
        if y < tipY {
            let d = y - tipCenterY
            return (max(0, tipR * tipR - d * d)).squareRoot()
        }
        return 0
    }

    public static let saradoHalfLength = 35.0
    /// Radius of the sarado (cup piece), a solid of revolution about the x axis.
    public static let saradoProfile = Profile([
        (-35, 22.3), (-31, 22.3), (-24, 19.6), (-15, 15.6), (-6, 13.6), (0, 13.3),
        (6, 13.5), (15, 15.0), (24, 18.2), (31, 20.4), (35, 20.4),
    ])

    public static func saradoRadius(_ x: Double) -> Double {
        abs(x) > saradoHalfLength ? 0 : saradoProfile.value(x)
    }

    /// The cups are spherical dishes very slightly shallower than the ball.
    public static let cupRadius = 31.0
    public static let bigCupRimR = 21.0
    public static let smallCupRimR = 19.1
    public static let baseCupRimR = 15.3

    public static var bigCupCenterX: Double {
        -saradoHalfLength - (cupRadius * cupRadius - bigCupRimR * bigCupRimR).squareRoot()
    }
    public static var smallCupCenterX: Double {
        saradoHalfLength + (cupRadius * cupRadius - smallCupRimR * smallCupRimR).squareRoot()
    }
    public static var baseCupCenterY: Double {
        baseY - (cupRadius * cupRadius - baseCupRimR * baseCupRimR).squareRoot()
    }

    // Straight beams and shallow dishes in Scripts/export-cross.py.
    static let crossProfile = Profile([(0, 8), (29, 8), (32, 8.6), (34, 10), (36, 15), (40, 15)])
    static let crossHalfLength = 40.0
    static let crossRim = 14.0
    private static let crossInset = (cupRadius * cupRadius - crossRim * crossRim).squareRoot()
    static let crossCupCenter = crossHalfLength + crossInset
    static let crossBaseCenter = baseY - crossInset

    /// The string leaves through the hole in the face of the sarado.
    public static let stringHole = (x: 0.0, y: 0.0)
    public static let massKg = 0.070
}

public enum BallDesign {
    public static let radius = 30.0
    // Hole cross-section, hole pointing along -y: a bevelled mouth that
    // narrows into a slightly tapered bore with a flat bottom.
    public static let mouthHalfWidth = 11.5
    public static let bevelHalfWidth = 7.3
    public static let bevelY = -22.0
    public static let bottomHalfWidth = 4.1
    public static let bottomY = 6.0
    public static let filletR = 0.8
    public static var mouthY: Double { -(radius * radius - mouthHalfWidth * mouthHalfWidth).squareRoot() }
    public static let massKg = 0.072
}

public struct Segment: Sendable {
    public var a: Vec2
    public var b: Vec2
    var invLenSq: Double
    var minX: Double, maxX: Double, minY: Double, maxY: Double

    init(_ a: Vec2, _ b: Vec2) {
        self.a = a
        self.b = b
        let l2 = (b - a).lengthSquared
        invLenSq = l2 > 0 ? 1 / l2 : 0
        minX = min(a.x, b.x); maxX = max(a.x, b.x)
        minY = min(a.y, b.y); maxY = max(a.y, b.y)
    }
}

/// Concave circular arc (a cup seen in cross-section).
public struct CupArc: Sendable {
    public var center: Vec2
    public var radius: Double
    /// Unit vector from the arc centre toward the middle of the cup surface.
    public var dir: Vec2
    public var cosHalfAngle: Double
}

/// A small circle rigidly attached to the ken, tested against the inside of
/// the ball's hole.
public struct Probe: Sendable {
    public var p: Vec2
    public var r: Double
}

/// Collision + mass model of the ken. Coordinates are metres, relative to the
/// centre of mass.
public struct KenGeometry: Sendable {
    public var segments: [Segment] = []
    var spindleSegmentCount = 0
    public var arcs: [CupArc] = []
    public var probes: [Probe] = []
    public var hull: [Vec2] = []
    public var spindlePoly: [Vec2] = []
    public var saradoPoly: [Vec2] = []
    public var stringAnchor = Vec2.zero
    /// Position of the design-frame origin (sarado centre) in body coordinates.
    public var designOrigin = Vec2.zero
    public var mass = 0.0
    public var inertia = 0.0
    public var aabbMin = Vec2.zero
    public var aabbMax = Vec2.zero

    public static func make(cross: Bool = false) -> KenGeometry {
        typealias D = KenDesign
        var g = KenGeometry()

        // ---- Mass properties: treat the ken as two lathe-turned solids
        // (spindle about y, sarado about x) with the cups hollowed out.
        var m = 0.0, mx = 0.0, my = 0.0, io = 0.0
        let dy = 0.2
        var y = D.baseY + dy / 2
        while y < D.tipY {
            defer { y += dy }
            if abs(y) < D.saradoRadius(0) { continue }  // inside the sarado, counted there
            let r = D.spindleRadius(y)
            var ri = 0.0
            let cy = y - D.baseCupCenterY
            if abs(cy) < D.cupRadius { ri = min(r, (D.cupRadius * D.cupRadius - cy * cy).squareRoot()) }
            let dm = Double.pi * (r * r - ri * ri) * dy
            m += dm
            my += dm * y
            io += dm * ((r * r + ri * ri) / 4 + y * y)
        }
        let dx = 0.2
        var x = -D.saradoHalfLength + dx / 2
        while x < D.saradoHalfLength {
            defer { x += dx }
            let r = D.saradoRadius(x)
            var ri = 0.0
            for cxCenter in [D.bigCupCenterX, D.smallCupCenterX] {
                let cx = x - cxCenter
                if abs(cx) < D.cupRadius { ri = max(ri, min(r, (D.cupRadius * D.cupRadius - cx * cx).squareRoot())) }
            }
            let dm = Double.pi * (r * r - ri * ri) * dx
            m += dm
            mx += dm * x
            io += dm * ((r * r + ri * ri) / 4 + x * x)
        }
        let comMM = Vec2(mx / m, my / m)
        let iComMM = io - m * comMM.lengthSquared
        g.mass = D.massKg
        g.inertia = iComMM / m * D.massKg * 1e-6

        func local(_ xmm: Double, _ ymm: Double) -> Vec2 { (Vec2(xmm, ymm) - comMM) * 0.001 }

        // Keep the same balance and wrist pivot across skins. Only the
        // collision outline and cup seats change for the flat cross.
        let L = cross ? D.crossHalfLength : D.saradoHalfLength
        let bigRim = cross ? D.crossRim : D.bigCupRimR
        let smallRim = cross ? D.crossRim : D.smallCupRimR
        let baseRim = cross ? D.crossRim : D.baseCupRimR
        func armRadius(_ x: Double) -> Double { cross ? D.crossProfile.value(abs(x)) : D.saradoRadius(x) }

        // ---- Spindle outline (right side bottom→top, rounded tip, left side top→bottom).
        var spindle: [Vec2] = []
        var yy = D.baseY
        while yy < D.tipCenterY - 1e-9 {
            let radius = cross && yy <= 17 ? D.crossProfile.value(L + D.baseY - yy) : D.spindleRadius(yy)
            spindle.append(Vec2(radius, yy))
            yy += 1.0
        }
        spindle.append(Vec2(D.tipR, D.tipCenterY))
        let capSteps = 10
        for k in 1..<capSteps {
            let th = Double.pi * Double(k) / Double(capSteps)
            spindle.append(Vec2(D.tipR * cos(th), D.tipCenterY + D.tipR * sin(th)))
        }
        let rightCount = spindle.count
        for i in stride(from: rightCount - capSteps, through: 0, by: -1) {
            spindle.append(Vec2(-spindle[i].x, spindle[i].y))
        }
        g.spindlePoly = spindle.map { local($0.x, $0.y) }
        let hidden = armRadius(0) - 0.3
        for i in 0..<(spindle.count - 1) {
            let a = spindle[i], b = spindle[i + 1]
            if abs((a.y + b.y) / 2) < hidden { continue }  // buried inside the sarado
            g.segments.append(Segment(local(a.x, a.y), local(b.x, b.y)))
        }
        // Flat lip around the base cup.
        let baseOuter = spindle[0].x
        g.segments.append(Segment(local(baseOuter, D.baseY), local(baseRim, D.baseY)))
        g.segments.append(Segment(local(-baseOuter, D.baseY), local(-baseRim, D.baseY)))

        // ---- Sarado outline.
        g.spindleSegmentCount = g.segments.count
        var top: [Vec2] = []
        var xx = -L
        while xx <= L + 1e-9 {
            top.append(Vec2(xx, armRadius(min(xx, L))))
            xx += 1.0
        }
        for i in 0..<(top.count - 1) {
            g.segments.append(Segment(local(top[i].x, top[i].y), local(top[i + 1].x, top[i + 1].y)))
            g.segments.append(Segment(local(top[i].x, -top[i].y), local(top[i + 1].x, -top[i + 1].y)))
        }
        g.saradoPoly = top.map { local($0.x, $0.y) } + top.reversed().map { local($0.x, -$0.y) }
        let bigOuter = armRadius(-L), smallOuter = armRadius(L)
        for s in [1.0, -1.0] {
            g.segments.append(Segment(local(-L, s * bigOuter), local(-L, s * bigRim)))
            g.segments.append(Segment(local(L, s * smallOuter), local(L, s * smallRim)))
        }

        // ---- Cups.
        func arc(_ cx: Double, _ cy: Double, _ dir: Vec2, rim: Double) -> CupArc {
            CupArc(center: local(cx, cy), radius: D.cupRadius * 0.001, dir: dir,
                   cosHalfAngle: (D.cupRadius * D.cupRadius - rim * rim).squareRoot() / D.cupRadius)
        }
        g.arcs = [
            arc(cross ? -D.crossCupCenter : D.bigCupCenterX, 0, Vec2(1, 0), rim: bigRim),
            arc(cross ? D.crossCupCenter : D.smallCupCenterX, 0, Vec2(-1, 0), rim: smallRim),
            arc(0, cross ? D.crossBaseCenter : D.baseCupCenterY, Vec2(0, 1), rim: baseRim),
        ]

        // ---- Probes: the spike as a chain of circles, plus every sharp rim corner.
        var py = D.tipCenterY
        while py > D.spikeBaseY + 0.5 {
            g.probes.append(Probe(p: local(0, py), r: D.spindleRadius(py) * 0.001))
            py -= 2.0
        }
        let cornerR = 0.0003
        for s in [1.0, -1.0] {
            g.probes.append(Probe(p: local(-L, s * bigOuter), r: cornerR))
            g.probes.append(Probe(p: local(-L, s * bigRim), r: cornerR))
            g.probes.append(Probe(p: local(L, s * smallOuter), r: cornerR))
            g.probes.append(Probe(p: local(L, s * smallRim), r: cornerR))
            g.probes.append(Probe(p: local(s * baseOuter, D.baseY), r: cornerR))
            g.probes.append(Probe(p: local(s * baseRim, D.baseY), r: cornerR))
        }

        g.hull = convexHull(g.spindlePoly + g.saradoPoly)
        g.stringAnchor = local(D.stringHole.x, D.stringHole.y)
        g.designOrigin = local(0, 0)
        var lo = Vec2(.infinity, .infinity), hi = Vec2(-.infinity, -.infinity)
        for p in g.hull {
            lo = Vec2(min(lo.x, p.x), min(lo.y, p.y))
            hi = Vec2(max(hi.x, p.x), max(hi.y, p.y))
        }
        g.aabbMin = lo
        g.aabbMax = hi
        return g
    }
}

/// Collision + mass model of the tama: a disc with a real hole cut into it.
/// Coordinates are metres relative to the centre of mass (which sits slightly
/// off the geometric centre because of the hole).
public struct BallGeometry: Sendable {
    public var radius = 0.0
    /// Geometric centre of the sphere.
    public var center = Vec2.zero
    /// Unit vector from the centre out through the hole.
    public var holeAxis = Vec2(0, -1)
    /// Contacts on the outer surface within this cone belong to the hole mouth.
    public var cosMouth = 0.0
    /// Hole wall polyline: right rim → right bevel → bottom → left bevel → left rim.
    public var wall: [Vec2] = []
    public var wallNormals: [Vec2] = []
    public var wallConvex: [Bool] = []
    /// The cavity, slightly grown, relative to `center`. Outer-surface
    /// contacts that land inside it are handled by the hole instead.
    public var cavityPoly: [Vec2] = []
    /// Rounded rim corners.
    public var fillets: [Vec2] = []
    public var filletRadius = 0.0
    public var stringAnchor = Vec2.zero
    public var mass = 0.0
    public var inertia = 0.0

    public static func make() -> BallGeometry {
        typealias D = BallDesign
        var g = BallGeometry()
        let R = D.radius

        func holeHalfWidth(_ y: Double) -> Double {
            if y > D.bottomY { return 1.5 }  // the thin string bore
            if y > D.bevelY {
                return D.bevelHalfWidth + (D.bottomHalfWidth - D.bevelHalfWidth) * (y - D.bevelY) / (D.bottomY - D.bevelY)
            }
            if y > D.mouthY {
                return D.mouthHalfWidth + (D.bevelHalfWidth - D.mouthHalfWidth) * (y - D.mouthY) / (D.bevelY - D.mouthY)
            }
            return D.mouthHalfWidth
        }

        var m = 0.0, my = 0.0, io = 0.0
        let dy = 0.05
        var y = -R + dy / 2
        while y < R {
            defer { y += dy }
            let ro = (R * R - y * y).squareRoot()
            let ri = min(ro, holeHalfWidth(y))
            let dm = Double.pi * (ro * ro - ri * ri) * dy
            m += dm
            my += dm * y
            io += dm * ((ro * ro + ri * ri) / 4 + y * y)
        }
        let comY = my / m
        g.mass = D.massKg
        g.inertia = (io - m * comY * comY) / m * D.massKg * 1e-6

        func local(_ xmm: Double, _ ymm: Double) -> Vec2 { Vec2(xmm, ymm - comY) * 0.001 }

        g.radius = R * 0.001
        g.center = local(0, 0)
        g.stringAnchor = local(0, R)
        let wallMM = [
            Vec2(D.mouthHalfWidth, D.mouthY), Vec2(D.bevelHalfWidth, D.bevelY), Vec2(D.bottomHalfWidth, D.bottomY),
            Vec2(-D.bottomHalfWidth, D.bottomY), Vec2(-D.bevelHalfWidth, D.bevelY), Vec2(-D.mouthHalfWidth, D.mouthY),
        ]
        g.wall = wallMM.map { local($0.x, $0.y) }
        for i in 0..<(g.wall.count - 1) {
            g.wallNormals.append((g.wall[i + 1] - g.wall[i]).normalized.perp)  // into the cavity
        }
        g.wallConvex = [true, true, false, false, true, true]

        let e = 1.0
        let cav = [
            Vec2((D.mouthHalfWidth + e) * 1.6, D.mouthY * 1.6), Vec2(D.mouthHalfWidth + e, D.mouthY),
            Vec2(D.bevelHalfWidth + e, D.bevelY), Vec2(D.bottomHalfWidth + e, D.bottomY + e),
            Vec2(-(D.bottomHalfWidth + e), D.bottomY + e), Vec2(-(D.bevelHalfWidth + e), D.bevelY),
            Vec2(-(D.mouthHalfWidth + e), D.mouthY), Vec2(-(D.mouthHalfWidth + e) * 1.6, D.mouthY * 1.6),
        ]
        g.cavityPoly = cav.map { $0 * 0.001 }
        g.cosMouth = cos(asin((D.mouthHalfWidth + e) / R))

        // Fillet circle tucked into each rim corner: tangent to the sphere and
        // (near enough) to the bevel.
        let bevelDir = (Vec2(D.bevelHalfWidth, D.bevelY) - Vec2(D.mouthHalfWidth, D.mouthY)).normalized
        let intoWood = Vec2(bevelDir.y, -bevelDir.x)  // right-hand wall: +x side is wood
        let fc = (Vec2(D.mouthHalfWidth, D.mouthY) + intoWood * D.filletR).normalized * (R - D.filletR)
        g.fillets = [local(fc.x, fc.y), local(-fc.x, fc.y)]
        g.filletRadius = D.filletR * 0.001
        return g
    }
}
