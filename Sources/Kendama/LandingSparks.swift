import KendamaCore
import simd

/// Free-falling particles launched from the seat on a successful catch.
struct LandingSparks {
    typealias Point = SIMD2<Float>
    private typealias V = SIMD3<Float>

    private struct Spark {
        let center, velocity: V
        let radius, glow, duration, flickerSeed: Float
        let shape: UInt32
        var age: Float = 0
    }

    private var sparks: [Spark] = []
    private var lastLandingTime: Double?

    mutating func update(_ world: KendamaWorld, dt: Double, anchor: Point, view: simd_float4x4) {
        guard dt > 0 else { return }
        for i in sparks.indices { sparks[i].age += Float(dt) }
        sparks.removeAll { $0.age >= $0.duration }

        guard let landing = world.lastLanding, landing.time != lastLandingTime,
              landing.seatAxis != nil, let pivot = landing.pivot,
              world.time - landing.time < 0.15 else { return }
        lastLandingTime = landing.time
        let contact = (view * SIMD4(Float(pivot.x * 1000), Float(pivot.y * 1000), 0, 1)).xyz
        let center = V(anchor, 0) + contact
        let power = ComboEffects.power(world.comboCount)
        var noise = ParticleNoise(seed: UInt32(truncatingIfNeeded: Int(landing.time * 1000)))
        let count = 8 + Int((36 * power).rounded())
        let spread = 0.68 + 0.64 * power
        for i in 0..<count {
            // Alternate sides, with independent launch speeds and heights.
            let side: Float = i.isMultiple(of: 2) ? -1 : 1
            let vx = side * (455 + 295 * noise.signed()) * 1.275
            let velocity = V(vx, 115 + 420 * noise.signed(), 520 * noise.signed()) * spread
            sparks.append(Spark(center: center, velocity: velocity,
                                radius: (5.3 + 1.9 * noise.signed()) * (0.74 + 0.52 * power),
                                glow: 0.35 + 1.6 * power,
                                duration: 0.48 + 0.11 * noise.signed(), flickerSeed: noise.signed(),
                                shape: noise.shape()))
        }
    }

    func appendSparks(relativeTo origin: Point, into lights: inout [LightParticle]) {
        for spark in sparks {
            // Integrate drag and gravity in display time, including hit-stop.
            let t = spark.age
            let travel = (1 - exp(-4 * t)) / 4
            let offset = spark.velocity * travel - V(0, 680 * (t - travel), 0)
            let perspective = 700 / (700 - offset.z)
            let center = Point(spark.center.x, spark.center.y) - origin
            lights.append(LightParticle(position: center + Point(offset.x, offset.y) * perspective,
                                        radius: spark.radius * perspective, glow: spark.glow,
                                        depth: 0.5 - (spark.center.z + offset.z) / 2400,
                                        opacity: LightParticle.flicker(age: t, seed: spark.flickerSeed),
                                        shape: spark.shape))
        }
    }
}
