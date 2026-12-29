import Foundation

public enum CupPhysics: Sendable {
    case standard, remote, macbook, jade, cross

    var box: BoxSet? {
        switch self {
        case .remote: return .remote
        case .macbook: return .notebook
        default: return nil
        }
    }
}

/// Counterclockwise convex outline in the model's design frame.
struct Outline {
    let vertices: [Vec2]
    let normals: [Vec2]

    init(_ points: [Vec2]) {
        vertices = points
        normals = points.indices.map { (points[$0] - points[($0 + 1) % points.count]).perp.normalized }
    }

    // Circumscribe each corner arc with its two sides and a 45° tangent.
    // Model dimensions in millimetres, simulation coordinates in metres.
    static func panel(_ x: Double, _ y: Double, _ width: Double, _ height: Double, radius: Double = 0) -> Outline {
        let l = x - width / 2, r = x + width / 2, b = y - height / 2, t = y + height / 2
        let d = radius * (2 - sqrt(2))
        let points = radius == 0 ? [Vec2(l,b), Vec2(r,b), Vec2(r,t), Vec2(l,t)] :
            [Vec2(l+d,b), Vec2(r-d,b), Vec2(r,b+d), Vec2(r,t-d),
             Vec2(r-d,t), Vec2(l+d,t), Vec2(l,t-d), Vec2(l,b+d)]
        return Outline(points.map { $0 * 0.001 })
    }

    func transformed(by rotation: Rot, at center: Vec2) -> Outline {
        Outline(vertices.map { center + rotation.apply($0) })
    }
}

/// The entire silhouette stays solid through wrist turns, grip changes and
/// slides past an end. Keep the plugs separate so the gaps beside them stay open.
struct BoxSet {
    let support: [Outline]
    let payload: [Outline]
    let supportHull: [Vec2]
    let payloadHull: [Vec2]
    let sideRange: ClosedRange<Double>
    let uprightHeight: Double
    let radius: Double
    let width: Double
    let top: Double
    let depth: Double
    let seat: Vec2
    let bounce: Double

    private init(support: [Outline], payload: [Outline], depth: Double, seat: Vec2, bounce: Double) {
        self.support = support
        self.payload = payload
        supportHull = support.flatMap(\.vertices)
        payloadHull = payload.flatMap(\.vertices)
        let ys = support[0].vertices.map(\.y)
        sideRange = ys.min()!...ys.max()!
        uprightHeight = sideRange.upperBound - payload[0].vertices.map(\.y).min()!
        radius = payloadHull.map(\.length).max()!
        width = supportHull.map { abs($0.x) }.max()!
        top = supportHull.map(\.y).max()!
        self.depth = depth
        self.seat = seat
        self.bounce = bounce
    }

    static let remote: BoxSet = {
        // Convex envelope of the shell sections in export-objects.py.
        let left = [Vec2(-6.82,10.6), Vec2(-10.56,10.28), Vec2(-13.04,9.52), Vec2(-14.54,8.43),
                    Vec2(-15.9,6.47), Vec2(-17.02,2.23), Vec2(-18.14,-4.2), Vec2(-18.75,-11.39),
                    Vec2(-18.63,-20), Vec2(-13.53,-80.5), Vec2(-11.99,-93.46), Vec2(-11.01,-101.18),
                    Vec2(-10.36,-104.34), Vec2(-9.38,-106.19), Vec2(-7.87,-107.71),
                    Vec2(-6.01,-108.8), Vec2(-3.74,-109.56), Vec2(-1.32,-110)]
        let shell = left + left.reversed().map { Vec2(-$0.x, $0.y) }
        return BoxSet(support: [Outline(shell.map { $0 * 0.001 })],
                      payload: [.panel(0, 0, 44, 68, radius: 1.65)],
                      depth: 0.021, seat: Vec2(-0.05275, -0.022), bounce: 0.26)
    }()

    static let notebook = BoxSet(
        support: [.panel(0, -43.8, 92, 132.4, radius: 6), .panel(34, 24.1, 15, 3.7),
                  .panel(45.56, -43.8, 1.15, 105)],
        payload: [.panel(0, 0, 44, 44, radius: 5.2), .panel(26, 0, 9.6, 5.1),
                  .panel(-14, 27, 1.12, 11), .panel(-5, 27, 1.12, 11)],
        depth: 0.014, seat: Vec2(-0.068, 0), bounce: 0.48)

    func near(_ center: Vec2, margin: Double) -> Bool {
        let reach = radius + margin
        return abs(center.x) < width + reach && center.y > sideRange.lowerBound - reach && center.y < top + reach
    }

    func supports(_ center: Vec2) -> Bool {
        abs(abs(center.x) + seat.x) < 0.012 && sideRange.contains(center.y)
    }
}

extension KendamaWorld {
    /// Find the separating face of either polygon, then clip the opposing
    /// edge against its endpoints. A flat landing gets two independent
    /// impulses, a glancing hit gets one. Keep deep contacts for recovery.
    private func collidePair(_ base: Outline, _ box: Outline, _ set: BoxSet) {
        var separation = -Double.infinity
        var face = 0
        var flipped = false
        for reverse in [false, true] {
            let a = reverse ? box : base, b = reverse ? base : box
            for i in a.normals.indices {
                let n = a.normals[i]
                var gap = Double.infinity
                for vertex in b.vertices { gap = min(gap, dot(n, vertex - a.vertices[i])) }
                if gap > contactMargin { return }
                if gap > separation {
                    separation = gap
                    face = i
                    flipped = reverse
                }
            }
        }

        let a = flipped ? box : base, b = flipped ? base : box
        let normal = a.normals[face]
        let start = a.vertices[face], end = a.vertices[(face + 1) % a.vertices.count]
        let tangent = normal.perp
        let i = b.normals.indices.min { dot(normal, b.normals[$0]) < dot(normal, b.normals[$1]) }!
        let p = b.vertices[i], q = b.vertices[(i + 1) % b.vertices.count]
        // Incident edge runs opposite the reference edge.
        let length = dot(p - q, tangent)
        guard length > 1e-10 else { return }
        let lo = max(0, dot(start - q, tangent) / length)
        let hi = min(1, dot(end - q, tangent) / length)
        guard lo <= hi else { return }
        for t in [lo, hi] {
            let point = lerp(q, p, t)
            let gap = dot(normal, point - start)
            guard gap <= contactMargin else { continue }
            let world = kenOrigin + ken.rot.apply(point - normal * (gap * 0.5))
            contacts.append(Contact(a: 0, b: 1, point: world, normal: ken.rot.apply(flipped ? -normal : normal),
                                    separation: gap, friction: ballKenFriction,
                                    restitution: ballKenRestitution * set.bounce, rolling: rollingResistance, kind: .ballKen))
            if lo == hi { break }
        }
    }

    func collideBox(_ set: BoxSet, center: Vec2) {
        let dz = ball.z - ken.z
        guard abs(dz) < set.depth + contactMargin else { return }
        let relative = Rot(ball.angle - ken.angle)
        let start = contacts.count
        for part in set.payload {
            let box = part.transformed(by: relative, at: center)
            for base in set.support { collidePair(base, box, set) }
        }
        if manualDepth, let deepest = contacts[start...].min(by: { $0.separation < $1.separation }),
           abs(dz) - set.depth > deepest.separation {
            contacts.removeSubrange(start...)
            contacts.append(Contact(a: 0, b: 1, point: deepest.point, normal: .zero, nz: dz > 0 ? 1 : -1,
                                    separation: abs(dz) - set.depth, friction: ballKenFriction,
                                    restitution: 0, rolling: 0, kind: .ballKen))
        }
    }
}
