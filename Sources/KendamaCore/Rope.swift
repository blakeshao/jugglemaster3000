import Foundation

/// The visible string: a chain of light particles integrated with Verlet and
/// kept inextensible with position-based distance constraints. Its two ends
/// are pinned to the string holes of the ken and the ball.
///
/// The string weighs about a gram against ~70 g for each body, so the force
/// it transmits is handled separately by the rigid tether constraint in
/// `KendamaWorld`; this chain supplies the slack dynamics you actually see.
public struct Rope: Sendable {
    public private(set) var points: [Vec2]
    var prev: [Vec2]
    public let segments: Int
    public private(set) var segmentLength: Double
    /// Air drag, 1/s.
    public var drag = 3.0
    public var radius = 0.0008
    /// Bending stiffness, as the rate (1/s) at which a bend relaxes toward
    /// straight. A braided string is limp, but not infinitely so.
    public var bendStiffness = 40.0
    /// Internal friction of the braid, 1/s: neighbouring bits of string are
    /// dragged toward each other's velocity, which soaks up fast wiggles and
    /// leaves slow swings alone. This is what makes a real string look calm.
    public var bendDamping = 90.0
    /// Sharpest turn allowed at one joint, radians (a minimum bend radius):
    /// stops slack from creasing into zig-zags that flick about.
    public var maxBend = 0.8

    public init(from a: Vec2, to b: Vec2, length: Double, segments: Int, floorY: Double = -.infinity) {
        self.segments = segments
        segmentLength = length / Double(segments)
        points = []
        // Start as a "V" hanging between the two ends, with its low point
        // placed so the strands add up to the string's length (or resting on
        // the floor if the string is longer than the drop).
        let side: Double = b.x < a.x ? -1 : 1
        var low = Vec2((a.x + b.x) / 2 + side * 0.04, min(a.y, b.y))
        var lo = 0.0, hi = length
        for _ in 0..<40 {
            let mid = (lo + hi) / 2
            let m = Vec2(low.x, min(a.y, b.y) - mid)
            if (m - a).length + (m - b).length < length { lo = mid } else { hi = mid }
        }
        low.y = max(min(a.y, b.y) - lo, floorY + 0.002)
        if (low - a).length + (low - b).length < length - 1e-6 {
            // Clamped by the floor: widen sideways to take up the slack.
            lo = 0; hi = length
            for _ in 0..<40 {
                let mid = (lo + hi) / 2
                let m = Vec2((a.x + b.x) / 2 + side * (0.04 + mid), low.y)
                if (m - a).length + (m - b).length < length { lo = mid } else { hi = mid }
            }
            low.x = (a.x + b.x) / 2 + side * (0.04 + lo)
        }
        let first = (low - a).length, second = (low - b).length
        for i in 0...segments {
            let d = (first + second) * Double(i) / Double(segments)
            points.append(d <= first ? lerp(a, low, first > 0 ? d / first : 0) : lerp(low, b, second > 0 ? (d - first) / second : 1))
        }
        prev = points
    }

    mutating func copyTuning(from other: Rope) {
        drag = other.drag
        bendStiffness = other.bendStiffness
        bendDamping = other.bendDamping
        maxBend = other.maxBend
    }

    public mutating func setLength(_ length: Double) {
        segmentLength = length / Double(segments)
    }

    /// Advances the chain by `h` seconds. Returns the fastest particle speed.
    @discardableResult
    public mutating func step(h: Double, a: Vec2, b: Vec2, gravity: Vec2,
                              floorY: Double, minX: Double, maxX: Double,
                              ballCenter: Vec2, ballRadius: Double, collideBall: Bool = true, iterations: Int = 3) -> Double {
        let n = segments
        let damp = 1 / (1 + h * drag)
        let viscous = 1 - exp(-h * bendDamping)
        let stiff = 1 - exp(-h * bendStiffness)
        let gh2 = gravity * (h * h)
        var maxMove2 = 0.0
        points.withUnsafeMutableBufferPointer { p in
            prev.withUnsafeMutableBufferPointer { q in
                // How far each end moved this step (ignoring teleports).
                var va = a - p[0], vb = b - p[n]
                if va.lengthSquared > 1e-4 { va = .zero }
                if vb.lengthSquared > 1e-4 { vb = .zero }
                var leftV = va
                for i in 1..<n {
                    let v = p[i] - q[i]
                    let rightV = i + 1 == n ? vb : p[i + 1] - q[i + 1]
                    let eased = (v + ((leftV + rightV) * 0.5 - v) * viscous) * damp
                    leftV = v
                    q[i] = p[i]
                    p[i] = p[i] + eased + gh2
                }
                p[0] = a; q[0] = a
                p[n] = b; q[n] = b
                let rest = segmentLength
                let br = ballRadius + radius
                let br2 = br * br
                for it in 0..<iterations {
                    // Alternate sweep direction so corrections reach both ends.
                    if it % 2 == 0 {
                        for i in 0..<n { Rope.relax(p, i, n, rest) }
                    } else {
                        for i in stride(from: n - 1, through: 0, by: -1) { Rope.relax(p, i, n, rest) }
                    }
                    if it == 0 {
                        // Bending. It fades out for string lying on the ground,
                        // which is free to double back there (in reality it curls
                        // sideways, which from the side looks like a flat fold).
                        let ground = floorY + radius
                        @inline(__always) func lift(_ i: Int) -> Double {
                            let low = min(p[i - 1].y, min(p[i].y, p[i + 1].y))
                            return min(max((low - ground) / 0.004, 0), 1)
                        }
                        if stiff > 0 {
                            var left = p[0]
                            for i in 1..<n {
                                let here = p[i]
                                p[i] = here + ((left + p[i + 1]) * 0.5 - here) * stiff
                                left = here
                            }
                        }
                        let minChord = 2 * rest * cos(min(maxBend, 3.0) / 2)
                        for i in 1..<n {
                            let d = p[i + 1] - p[i - 1]
                            let c = d.length
                            if c >= minChord || c < 1e-9 { continue }
                            let w = lift(i)
                            if w <= 0 { continue }
                            let push = d * ((minChord - c) / c * 0.5 * w)
                            let pinA = i - 1 == 0, pinB = i + 1 == n
                            if !pinA { p[i - 1] -= push * (pinB ? 1.0 : 0.5) }
                            if !pinB { p[i + 1] += push * (pinA ? 1.0 : 0.5) }
                        }
                    }
                    for i in 1..<n {
                        var pt = p[i]
                        // Drape over the ball instead of passing through it.
                        let d = pt - ballCenter
                        let d2 = d.lengthSquared
                        if collideBall && d2 < br2 && d2 > 1e-12 {
                            pt = ballCenter + d * (br / d2.squareRoot())
                        }
                        if pt.y < floorY + radius {
                            pt.y = floorY + radius
                            // Sliding friction along the ground.
                            q[i].x += (pt.x - q[i].x) * 0.2
                        }
                        if pt.x < minX + radius { pt.x = minX + radius }
                        if pt.x > maxX - radius { pt.x = maxX - radius }
                        p[i] = pt
                    }
                }
                for i in 1..<n { maxMove2 = max(maxMove2, (p[i] - q[i]).lengthSquared) }
            }
        }
        return maxMove2.squareRoot() / h
    }

    @inline(__always)
    private static func relax(_ p: UnsafeMutableBufferPointer<Vec2>, _ i: Int, _ n: Int, _ rest: Double) {
        let d = p[i + 1] - p[i]
        let len = d.length
        if len < 1e-12 { return }
        let diff = (len - rest) / len
        let pinA = i == 0, pinB = i + 1 == n
        if pinA && pinB { return }
        if pinA {
            p[i + 1] -= d * diff
        } else if pinB {
            p[i] += d * diff
        } else {
            p[i] += d * (0.5 * diff)
            p[i + 1] -= d * (0.5 * diff)
        }
    }

    /// Total length of the polyline (for diagnostics).
    public var currentLength: Double {
        var l = 0.0
        for i in 0..<segments { l += (points[i + 1] - points[i]).length }
        return l
    }

    /// Forgets all motion (used when going to sleep).
    public mutating func freeze() { prev = points }
}
