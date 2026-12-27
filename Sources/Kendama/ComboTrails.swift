import simd

/// Shared visual progression. Start gently, reach half strength at 12×,
/// then approach full strength without a hard cutoff on long combos.
enum ComboEffects {
    static func power(_ combo: Int) -> Float {
        let moves = Float(max(0, combo))
        return moves * moves / (moves * moves + 12 * 12)
    }
}

/// One screen-facing glyph. Layout shared with Kendama.metal.
struct LightParticle {
    let position: SIMD2<Float>
    let radius, glow: Float
    var depth: Float = 0.999
    let opacity: Float
    var shape: UInt32 = 0

    // Each mark has its own square wave. Use its age so dropped frames and
    // redraws never change the blink rate or introduce intermediate values.
    static func flicker(age: Float, seed: Float) -> Float {
        let cycle = age * (6.5 + 1.5 * seed) + 0.5 * seed
        return cycle - floor(cycle) < 0.64 ? 1 : 0
    }
}

/// Stable per-particle variation, even when a frame is drawn twice.
struct ParticleNoise {
    var seed: UInt32

    private mutating func next() -> UInt32 {
        seed &+= 0x9e3779b9
        var value = seed
        value = (value ^ (value >> 16)) &* 0x21f0aaad
        value = (value ^ (value >> 15)) &* 0x735a2d97
        value ^= value >> 15
        return value
    }

    mutating func signed() -> Float {
        Float(next()) / Float(UInt32.max) * 2 - 1
    }

    // Two bits select a plus, circle, square or triangle in particleGlow.
    mutating func shape() -> UInt32 {
        next() >> 30
    }
}

/// The paths are in projected millimetres before the camera's landing kick.
struct ComboTrails {
    typealias Point = SIMD2<Float>
    static let maxFrameGap = 0.15

    private struct Knot {
        let position: Point
        var strength: Float = 0
        var distance: Float = 0
        var emissionDistance: Float = 0

        init(_ position: Point, after last: Knot?, dt: Float, power: Float) {
            self.position = position
            guard let last else { return }
            let delta = position - last.position
            let length = simd_length(delta)
            distance = last.distance + length
            // Integrate density as we move. A combo increase only affects
            // new marks and never respaces particles already in flight.
            emissionDistance = last.emissionDistance + length * (0.45 + 1.1 * power)
            let speed = length / dt
            let target = min(1, max(0, (speed - 65) / 450))
            let response: Float = target > last.strength ? 63 : 7
            strength = target + (last.strength - target) * exp(-response * dt)
        }
    }

    enum Flight { case regular, juggleBall, juggleKen }

    private struct Sample {
        let flight: Flight
        let ball, ken: Knot
        let time: Double
        let power: Float
        let hasRibbon: Bool
        var lifetime: Float { 0.19 + 0.55 * power }
        var reach: Float { 125 + 770 * power }
    }

    // One pair per rounded segment. Layout shared with Kendama.metal.
    struct RibbonVertex {
        let position: Point
        let radius, opacity: Float

        func midpoint(_ b: RibbonVertex) -> RibbonVertex {
            RibbonVertex(position: (position + b.position) * 0.5,
                         radius: (radius + b.radius) * 0.5, opacity: (opacity + b.opacity) * 0.5)
        }
    }

    private(set) var ribbon: [RibbonVertex] = []
    private(set) var vertices: [LightParticle] = []
    private var history: [Sample] = []
    private var time = 0.0
    private var emitting = false

    mutating func record(combo: Int, dt: Double, ball: Point, ken: Point, flight: Flight = .regular) {
        guard dt > 0 else { return }
        guard dt <= Self.maxFrameGap else {
            history.removeAll(keepingCapacity: true)
            emitting = false
            return
        }
        time += dt
        if combo >= 2 && !emitting { history.removeAll(keepingCapacity: true) }
        emitting = combo >= 2
        // Keep the sample just outside the fade so the very end tapers
        // to zero. No new points are emitted after a combo breaks.
        var expired = 0
        while expired + 1 < history.count {
            let next = history[expired + 1]
            if time - next.time < Double(next.lifetime) { break }
            expired += 1
        }
        history.removeFirst(expired)
        guard emitting else { return }
        let target = ComboEffects.power(combo)
        let start = history.last
        let fromBall = start?.ball.position ?? ball
        let fromKen = start?.ken.position ?? ken
        // A fast sweep can cover the entire lit length in one display
        // frame. Bound both the time and travel between curve controls.
        let travel = max(simd_distance(fromBall, ball), simd_distance(fromKen, ken))
        let intervals = max(dt * 240, Double(travel) / 8)
        let steps = start == nil ? 1 : Int(min(64, ceil(intervals)))
        let h = dt / Double(steps)
        let retention = exp(-Float(h) * 10)
        for i in 1...steps {
            let t = Float(i) / Float(steps)
            let last = history.last
            let power = target + ((last?.power ?? target) - target) * retention
            func knot(_ from: Point, _ to: Point, _ previous: Knot?) -> Knot {
                Knot(from + (to - from) * t, after: previous, dt: Float(h), power: power)
            }
            history.append(Sample(flight: flight, ball: knot(fromBall, ball, last?.ball),
                                  ken: knot(fromKen, ken, last?.ken),
                                  time: time - Double(steps - i) * h, power: power, hasRibbon: combo >= 5))
        }
    }

    mutating func draw(relativeTo origin: Point) {
        ribbon.removeAll(keepingCapacity: true)
        vertices.removeAll(keepingCapacity: true)
        guard history.count > 1 else { return }
        trace(\.ball, origin: origin, seed: 0) { $0 != .juggleKen }
        trace(\.ken, origin: origin, seed: 1) { $0 != .juggleBall }
    }

    private mutating func trace(_ path: (Sample) -> Knot, origin: Point, seed: UInt32,
                                active: (Flight) -> Bool) {
        // Follow each piece through the catch, then start fresh on release.
        // Only the smooth ribbon fades during the handoff.
        guard let end = history.lastIndex(where: { active($0.flight) }) else { return }
        let elapsed = end == history.count - 1 ? 0 : time - history[end].time
        guard elapsed < 0.14 else { return }
        var start = end
        while start > 0 && active(history[start - 1].flight) { start -= 1 }
        if history.last!.hasRibbon {
            let t = Float(elapsed / 0.14)
            let visibility = (1 - t) * (1 - t) * (1 + 2 * t)
            drawRibbon(path, from: start, origin: origin, visibility: visibility)
        }
        // Use emission distance as a stable particle ID. Evaluate
        // motion from birth time so the scatter never flickers on redraw.
        let head = path(history.last!)
        let spacing: Float = 5
        func drop(_ seconds: Float) -> Point { Point(0, 0.5 * 1500 * seconds * seconds) }
        func particle(_ point: Point, power: Float, age: Float, blinkSeed: Float,
                      size: Float = 1, shape: UInt32 = 0) -> LightParticle {
            LightParticle(position: point - origin, radius: (2.4 + 1.4 * power) * size,
                          glow: 0.22 + 1.5 * power,
                          opacity: LightParticle.flicker(age: age, seed: blinkSeed), shape: shape)
        }
        var attached = false
        for i in stride(from: history.count - 1, to: start, by: -1) {
            let a = history[i], b = history[i - 1]
            let next = path(a), previous = path(b)
            let step = next.emissionDistance - previous.emissionDistance
            guard step > 0 else { continue }
            let power = a.power
            let age = Float(time - a.time)
            if age >= a.lifetime || head.distance - next.distance >= a.reach { break }
            if !attached && next.strength > 0.003 {
                let point = next.position - drop(age)
                vertices.append(particle(point, power: power, age: age, blinkSeed: Float(seed) * 0.5))
                attached = true
            }
            var mark = floor(next.emissionDistance / spacing) * spacing
            while mark > previous.emissionDistance {
                let f = (next.emissionDistance - mark) / step
                let behind = head.distance - next.distance + f * (next.distance - previous.distance)
                let seconds = age + f * Float(a.time - b.time)
                let progress = max(behind / a.reach, seconds / a.lifetime)
                if progress >= 1 { return }
                let strength = next.strength + f * (previous.strength - next.strength)
                if strength > 0.003 && behind > spacing * 0.55 {
                    var noise = ParticleNoise(seed: UInt32(mark / spacing) &* 2 &+ seed)
                    let jitter = Point(noise.signed(), noise.signed()) * (14 + 9 * power)
                    let drift = Point(310 * noise.signed(), 185 * noise.signed())
                    let birth = next.position + (previous.position - next.position) * f
                    // Nearer particles fan out farther. Drag slows the scatter
                    // so older marks still follow a tight juggling arc.
                    let scale = 1 + 0.32 * noise.signed()
                    let travel = (1 - exp(-6 * seconds)) / 6
                    let scatter = (jitter + drift * travel) * (1.5 * scale)
                    let point = birth + scatter - drop(seconds)
                    // Stagger expiration without dimming or shrinking the symbols.
                    if progress * (1.12 + 0.12 * noise.signed()) < 1 {
                        vertices.append(particle(point, power: power, age: seconds, blinkSeed: noise.signed(),
                                                 size: 0.88 * scale, shape: noise.shape()))
                    }
                }
                mark -= spacing
            }
        }
    }

    // Follow the undisturbed path behind the falling particles. Keep each
    // segment tied to the combo at emission so reaching 5× never lights old moves.
    private mutating func drawRibbon(_ path: (Sample) -> Knot, from start: Int,
                                     origin: Point, visibility: Float) {
        let samples = history[start...]
        var distance: Float = 0
        var last = path(samples.last!)
        var previous: RibbonVertex?
        var midpoint: RibbonVertex?
        for i in stride(from: samples.endIndex - 2, through: samples.startIndex, by: -1) {
            let a = samples[i + 1], b = samples[i]
            guard a.hasRibbon else { break }
            let knot = path(b)
            let step = simd_distance(last.position, knot.position)
            guard step > 0.08 else { continue }
            defer { last = knot }
            if last.strength < 0.003 && knot.strength < 0.003 && previous == nil { continue }
            let power = a.power
            let age = Float(time - b.time) / a.lifetime
            distance += step
            let progress = max(age, distance / a.reach)
            let end = !b.hasRibbon || progress >= 1 || i == samples.startIndex || knot.strength < 0.003
            func vertex(_ position: Point, strength: Float, progress: Float) -> RibbonVertex {
                let fade = (1 - progress) * (1 - progress) * (1 + progress)
                return RibbonVertex(position: position - origin,
                                    radius: (3.2 + 8.5 * power) * (0.12 + 0.88 * sqrt(fade)),
                                    opacity: (0.05 + 1.1 * power) * fade * strength * visibility)
            }
            let p = vertex(knot.position, strength: knot.strength, progress: end ? 1 : progress)
            // Keep the bright end attached to the toy. At rest the last
            // moving point ages along with the rest of the curve.
            let control = previous ?? vertex(last.position, strength: path(a).strength,
                                             progress: min(1, Float(time - a.time) / a.lifetime))
            let start = midpoint ?? control
            let stop = end ? p : control.midpoint(p)
            if control.opacity > 0 || start.opacity > 0 || stop.opacity > 0 {
                curve(start, control, stop)
            }
            previous = p
            midpoint = stop
            if end { break }
        }
    }

    private mutating func curve(_ a: RibbonVertex, _ b: RibbonVertex, _ c: RibbonVertex) {
        let mid = a.midpoint(c)
        if simd_distance_squared(mid.position, b.position) > 0.16 {
            let ab = a.midpoint(b), bc = b.midpoint(c), center = ab.midpoint(bc)
            curve(a, ab, center)
            curve(center, bc, c)
        } else {
            ribbon.append(a)
            ribbon.append(c)
        }
    }
}
