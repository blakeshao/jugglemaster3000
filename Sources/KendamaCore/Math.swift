import Foundation

public struct Vec2: Equatable, Sendable {
    public var x: Double
    public var y: Double

    @inlinable public init(_ x: Double, _ y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = Vec2(0, 0)

    @inlinable public static func + (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x + b.x, a.y + b.y) }
    @inlinable public static func - (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x - b.x, a.y - b.y) }
    @inlinable public static prefix func - (a: Vec2) -> Vec2 { Vec2(-a.x, -a.y) }
    @inlinable public static func * (a: Vec2, s: Double) -> Vec2 { Vec2(a.x * s, a.y * s) }
    @inlinable public static func * (s: Double, a: Vec2) -> Vec2 { Vec2(a.x * s, a.y * s) }
    @inlinable public static func / (a: Vec2, s: Double) -> Vec2 { Vec2(a.x / s, a.y / s) }
    @inlinable public static func += (a: inout Vec2, b: Vec2) { a.x += b.x; a.y += b.y }
    @inlinable public static func -= (a: inout Vec2, b: Vec2) { a.x -= b.x; a.y -= b.y }
    @inlinable public static func *= (a: inout Vec2, s: Double) { a.x *= s; a.y *= s }

    @inlinable public var lengthSquared: Double { x * x + y * y }
    @inlinable public var length: Double { (x * x + y * y).squareRoot() }
    @inlinable public var normalized: Vec2 {
        let l = length
        return l > 0 ? Vec2(x / l, y / l) : .zero
    }
    /// Counter-clockwise perpendicular.
    @inlinable public var perp: Vec2 { Vec2(-y, x) }
    @inlinable public var isFinite: Bool { x.isFinite && y.isFinite }
}

@inlinable public func dot(_ a: Vec2, _ b: Vec2) -> Double { a.x * b.x + a.y * b.y }
/// z-component of the 3D cross product.
@inlinable public func cross(_ a: Vec2, _ b: Vec2) -> Double { a.x * b.y - a.y * b.x }
/// Angular velocity (about z) crossed with a lever arm.
@inlinable public func cross(_ w: Double, _ r: Vec2) -> Vec2 { Vec2(-w * r.y, w * r.x) }
@inlinable public func lerp(_ a: Vec2, _ b: Vec2, _ t: Double) -> Vec2 { a + (b - a) * t }
@inlinable public func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double { min(max(v, lo), hi) }

public struct Rot: Sendable {
    public var c: Double
    public var s: Double

    @inlinable public init(_ angle: Double) {
        c = cos(angle)
        s = sin(angle)
    }

    @inlinable public func apply(_ v: Vec2) -> Vec2 { Vec2(c * v.x - s * v.y, s * v.x + c * v.y) }
    @inlinable public func applyInverse(_ v: Vec2) -> Vec2 { Vec2(c * v.x + s * v.y, -s * v.x + c * v.y) }
}

/// Monotone cubic (Fritsch–Carlson) interpolation through control points.
/// Used for the lathe profiles of the ken so the outline has no overshoot.
public struct Profile: Sendable {
    public let xs: [Double]
    public let ys: [Double]
    let ms: [Double]

    public init(_ points: [(Double, Double)]) {
        let n = points.count
        precondition(n >= 2)
        xs = points.map { $0.0 }
        ys = points.map { $0.1 }
        var d = [Double](repeating: 0, count: n - 1)
        for i in 0..<(n - 1) { d[i] = (ys[i + 1] - ys[i]) / (xs[i + 1] - xs[i]) }
        var m = [Double](repeating: 0, count: n)
        m[0] = d[0]
        m[n - 1] = d[n - 2]
        if n > 2 {
            for i in 1..<(n - 1) {
                if d[i - 1] * d[i] <= 0 {
                    m[i] = 0
                } else {
                    let h0 = xs[i] - xs[i - 1], h1 = xs[i + 1] - xs[i]
                    let w1 = 2 * h1 + h0, w2 = h1 + 2 * h0
                    m[i] = (w1 + w2) / (w1 / d[i - 1] + w2 / d[i])
                }
            }
        }
        ms = m
    }

    @inline(__always) private func interval(_ x: Double) -> Int {
        var lo = 0, hi = xs.count - 2
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if xs[mid] <= x { lo = mid } else { hi = mid - 1 }
        }
        return lo
    }

    public func value(_ x: Double) -> Double {
        let xc = clamp(x, xs[0], xs[xs.count - 1])
        let i = interval(xc)
        let h = xs[i + 1] - xs[i]
        let t = (xc - xs[i]) / h
        let t2 = t * t, t3 = t2 * t
        return (2 * t3 - 3 * t2 + 1) * ys[i] + (t3 - 2 * t2 + t) * h * ms[i]
            + (-2 * t3 + 3 * t2) * ys[i + 1] + (t3 - t2) * h * ms[i + 1]
    }

    public func slope(_ x: Double) -> Double {
        let xc = clamp(x, xs[0], xs[xs.count - 1])
        let i = interval(xc)
        let h = xs[i + 1] - xs[i]
        let t = (xc - xs[i]) / h
        let t2 = t * t
        return (6 * t2 - 6 * t) / h * ys[i] + (3 * t2 - 4 * t + 1) * ms[i]
            + (-6 * t2 + 6 * t) / h * ys[i + 1] + (3 * t2 - 2 * t) * ms[i + 1]
    }
}

public func pointInPolygon(_ p: Vec2, _ poly: [Vec2]) -> Bool {
    var inside = false
    var j = poly.count - 1
    for i in 0..<poly.count {
        let a = poly[i], b = poly[j]
        if (a.y > p.y) != (b.y > p.y) {
            let x = (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x
            if p.x < x { inside.toggle() }
        }
        j = i
    }
    return inside
}

func convexHull(_ input: [Vec2]) -> [Vec2] {
    let pts = input.sorted { $0.x != $1.x ? $0.x < $1.x : $0.y < $1.y }
    if pts.count < 3 { return pts }
    var hull: [Vec2] = []
    for p in pts {
        while hull.count >= 2, cross(hull[hull.count - 1] - hull[hull.count - 2], p - hull[hull.count - 1]) <= 0 {
            hull.removeLast()
        }
        hull.append(p)
    }
    let lower = hull.count + 1
    for p in pts.reversed().dropFirst() {
        while hull.count >= lower, cross(hull[hull.count - 1] - hull[hull.count - 2], p - hull[hull.count - 1]) <= 0 {
            hull.removeLast()
        }
        hull.append(p)
    }
    hull.removeLast()
    return hull
}
