import AppKit
import KendamaCore
import QuartzCore
import simd

/// Model coordinates are millimetres relative to the crosspiece centre. The
/// camera is orthographic so a millimetre has the same size across the desktop.
final class CharmScene {
    private typealias V = SIMD3<Float>
    private let renderer = MetalRenderer.shared
    let root = CALayer()
    private let surface = CAMetalLayer()
    private let attachments = MetalRenderer.Attachments()
    var kenCenter: CGPoint {
        let midpoint = view * SIMD4<Float>(0, -18, 0, 0)
        return CGPoint(x: centre.x + CGFloat(midpoint.x) * scale + screenOffset.x,
                       y: centre.y + CGFloat(midpoint.y) * scale + screenOffset.y)
    }
    private let drawing = DispatchQueue(label: "local.kendama.metal", qos: .userInteractive)
    private var pending: DispatchWorkItem?
    var scale: CGFloat
    var contentsScale: CGFloat
    var style: Skin
    var trailColor: TrailColor = .white
    var yaw: Float = -0.65
    var pitch: Float = -0.15
    private var lift: Float = 0
    private var view = matrix_identity_float4x4
    private var tama = matrix_identity_float4x4
    private var centre = CGPoint.zero
    var ballGripOffset: Vec2?
    private var cameraShift = Vec2.zero
    private var recoil = Vec2.zero
    private var screenOffset: CGPoint {
        CGPoint(x: recoil.x * 1000 * scale, y: recoil.y * 1000 * scale)
    }
    private var kenModel = matrix_identity_float4x4
    private var cord = [Float]()
    private var indices = [UInt16]()
    private struct Pose {
        var ken, ball: Vec2
        var kenAngle, ballAngle: Double
        var kenVelocity, ballVelocity: Vec2
        var time: Double
    }
    private var previousPose: Pose?
    private var blur = MetalRenderer.Blur()
    private var trails = ComboTrails()
    private var landingSparks = LandingSparks()

    init(scale: CGFloat, contentsScale: CGFloat, style: Skin) {
        self.scale = scale
        self.contentsScale = contentsScale
        self.style = style
        surface.device = renderer.device
        surface.presentsWithTransaction = true
        surface.pixelFormat = .bgra8Unorm
        surface.isOpaque = false
        surface.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        surface.shadowOpacity = 0.24
        surface.shadowOffset = CGSize(width: 1, height: -3)
        surface.shadowRadius = 4
        root.addSublayer(surface)
    }

    func resetGrip() {
        previousPose = nil
        trails = ComboTrails()
        landingSparks = LandingSparks()
        ballGripOffset = nil
        cameraShift = .zero
        lift = 0
    }

    func hitTest(_ mouse: Vec2, in world: KendamaWorld) -> BodyID? {
        let p = (mouse - world.kenOrigin - cameraShift - recoil) * 1000
        guard let hit = renderer.pick(at: V(Float(p.x), Float(p.y), 0), view: view, ken: kenModel,
                                      tama: tama, material: style.material) else { return nil }
        return hit == 2 ? .ball : .ken
    }

    func projectedBall(in world: KendamaWorld) -> Vec2 {
        let p = view * tama.columns.3
        return world.kenOrigin + cameraShift + recoil + Vec2(Double(p.x), Double(p.y)) * 0.001
    }

    private func rotation(_ angle: Float, _ axis: V) -> simd_float4x4 {
        simd_float4x4(simd_quatf(angle: angle, axis: axis))
    }

    private func pose(_ world: KendamaWorld, dt: Double) -> [LightParticle] {
        // Measure grip drift and blur from the underlying motion only.
        recoil = .zero
        let origin = world.kenOrigin
        func local(_ point: Vec2, _ z: Float) -> V {
            let p = world.ken.rot.applyInverse(point - origin) * 1000
            return V(Float(p.x), Float(p.y), z)
        }
        view = rotation(pitch, V(1,0,0)) * rotation(yaw, V(0,1,0))
             * rotation(Float(world.ken.angle), V(0,0,1))
        if world.manualDepth {
            lift = Float((world.ball.z - world.ken.z) * 1000)
        } else {
            lift += ((world.ballInFront ? 56 : 0) - lift) * min(1, Float(dt) * 26)
        }
        // Automatic clearance changes draw depth only. A displacement along
        // the model's Z axis also moves the ball sideways in an orbit view.
        // Manual throws still travel in the physical depth axis.
        let depthAxis = world.manualDepth ? V(0, 0, 1) : view.transpose.columns.2.xyz
        var depthOffset = depthAxis * lift
        if !world.manualDepth && world.ballInFront && (style.material == .remote || style.material == .macbook) {
            // On the first frame of a pass the eased camera offset may be
            // smaller than the combined thickness of the two rigid pieces.
            let sign: Float = depthAxis.z < 0 ? -1 : 1
            depthOffset.z = sign * max(abs(depthOffset.z), 22)
        }
        let ball = local(world.ballCenter, 0) + depthOffset
        tama = rotation(Float(world.ball.angle - world.ken.angle), V(0,0,1))
        tama.columns.3 = SIMD4(ball, 1)
        // Orbit about the piece in the hand, so the grip tracks the pointer
        // even with the camera looking along the throw.
        let trickPivot = world.swapPivot ?? world.downspikePivot
        if trickPivot != nil || (world.flippingKen && world.grabbed == .ken) {
            // A sweeping or spinning crosspiece shouldn't pan the ball.
            let pivot = trickPivot ?? world.ken.pos + Rot(world.handAngle).apply(world.kenGeo.designOrigin)
            let projected = view * SIMD4(local(pivot, 0), 0)
            cameraShift = pivot - origin - Vec2(Double(projected.x), Double(projected.y)) * 0.001
        } else if let offset = ballGripOffset {
            cameraShift += world.ballCenter - projectedBall(in: world) - offset
        } else {
            cameraShift *= max(0, 1 - 16 * dt)
        }
        if world.manualDepth && (world.grabbed != nil || world.tossInFlight) {
            // A thrown piece drifts relative to the catching hand in the
            // camera's projection of the depth axis.
            let z = (ballGripOffset == nil ? world.ken.z : world.ball.z) - world.handDepth
            let axis = view.columns.2
            let drift = Vec2(Double(axis.x), Double(axis.y)) * z
            if ballGripOffset == nil && !world.flippingKen { cameraShift = drift } else { cameraShift += drift }
        }
        // Keep the grip, camera tracking and trail history in physical space.
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        updateMotion(world, dt: dt, reduceMotion: reduceMotion)
        let anchor = origin + cameraShift
        let ballExit = SIMD4<Float>(0, style.material == .concrete ? 25 : 30, 0, 1)
        let originalExit = (tama * ballExit).xyz
        kenModel = matrix_identity_float4x4
        if !reduceMotion { animateLanding(world) }
        centre = CGPoint(x: anchor.x * 1000 * scale, y: anchor.y * 1000 * scale)

        // The cigarette pack balances freely on the remote. Keep the same
        // simulated reach for tricks, with no visible tie across the keys.
        switch style.material {
        case .remote: break
        case .macbook: chargingCable(world, local)
        default: updateCord(world, depthOffset, ballExit, originalExit, local)
        }

        guard !reduceMotion, !world.isSleeping, dt <= ComboTrails.maxFrameGap else {
            landingSparks = LandingSparks()
            return []
        }
        let anchorMM = SIMD2(Float(anchor.x * 1000), Float(anchor.y * 1000))
        landingSparks.update(world, dt: dt, anchor: anchorMM, view: view)
        var lights = trails.vertices
        landingSparks.appendSparks(relativeTo: anchorMM, into: &lights)
        return lights
    }

    /// Fit a round charging cable to the simulated slack. Its two rigid
    /// strain reliefs rotate with their own meshes, including during flips.
    private func chargingCable(_ world: KendamaWorld, _ local: (Vec2, Float) -> V) {
        let plug = (kenModel * SIMD4<Float>(41.2, 24.1, -1.06, 1)).xyz
        let socket = (tama * SIMD4<Float>(30.55, 0, 0, 1)).xyz
        let a = kenModel.columns.0.xyz, b = tama.columns.0.xyz
        let particles = world.rope.points
        let end = particles.count - 1
        // Measure deflection from the straight tether. It falls under gravity,
        // swings with a throw and tends to zero when the tether pulls tight.
        let first = local(particles[0], 0), last = local(particles[end], 0)
        let middle = (end/3)...(2*end/3)
        var slack = V.zero
        for i in middle {
            let t = Float(i) / Float(end)
            slack += local(particles[i], 0) - (first + (last-first)*t)
        }
        slack /= Float(middle.count)
        let drop = simd_length(slack)
        let loose = min(1, drop/80)
        let down = drop > 0.01 ? slack/drop : V(0,-1,0)
        let across = V(-down.y,down.x,0)
        let sweep = (a+b)*20 + V(0,0,5)
        let bottom = (plug+socket)*0.5 + slack*0.86 + sweep*loose
        let span = (socket-plug)*0.24 + across*(23*loose)
        let knee = bottom - down*(drop*0.46)
        let left = knee-span, right = knee+span
        let rise = down*(drop*0.31)
        var path = [plug]
        func curve(_ c1: V, _ c2: V, _ to: V) {
            let start = path.last!
            for i in 1...12 {
                let t = Float(i)/12, s = 1-t
                let head = start*(s*s*s) + c1*(3*s*s*t)
                let tail = c2*(3*s*t*t) + to*(t*t*t)
                path.append(head + tail)
            }
        }
        curve(plug+a*(8+16*loose), left-rise, left)
        curve(left+rise, bottom-span*0.82, bottom)
        curve(bottom+span*0.82, right+rise, right)
        let reach = min(74, max(22, simd_dot(right-socket,b)))
        curve(right-rise, socket+b*(8+reach*loose), socket)
        // Keep moving slack in front of the case if a swing crosses the lid.
        for i in 1..<(path.count-1) {
            let p = path[i]
            let inset = min(50-abs(p.x), 23-p.y, p.y+115)
            if inset > 0 { path[i].z = max(p.z, min(6, -2 + 1.7*inset)) }
        }
        tube(path, width: 1.14)
    }

    private func updateCord(_ world: KendamaWorld, _ depthOffset: V, _ ballExit: SIMD4<Float>,
                            _ originalExit: V, _ local: (Vec2, Float) -> V) {
        // Route the slack chain over the front of the ken. The first
        // point is the actual drill exit on the Blender mesh.
        let last = world.rope.points.count - 1
        let drillDepth: Float
        switch style.material {
        case .steel: drillDepth = 7.5
        case .jelly: drillDepth = 10.7
        case .pebble, .black, .angelic: drillDepth = 6
        case .jade: drillDepth = 37
        case .concrete: drillDepth = 14
        default: drillDepth = 13.1
        }
        let cordDepth: Float = min(14, drillDepth + 1)
        var path = world.rope.points.enumerated().map { i, position in
            let fraction = Float(i) / Float(last)
            return local(position, cordDepth * (1 - fraction)) + depthOffset * fraction
        }
        let drill = V(-2.52, 0, drillDepth)
        path[0] = (kenModel * SIMD4(drill, 1)).xyz
        path[last] = (tama * ballExit).xyz
        // Spread the movement of each hole down the cord so compression
        // doesn't kink the first segment or pull it through the surface.
        let reach = min(5, last / 2)
        for i in 1..<reach {
            let weight = 1 - Float(i) / Float(reach)
            path[i] += (path[0] - drill) * weight
            path[last - i] += (path[last] - originalExit) * weight
        }
        for i in 1..<last {
            let p = path[i]
            if style.material == .concrete {
                // Cover the square cup corners and the steps of the base,
                // allowing a few mm for the curve between rope samples.
                let x = abs(p.x), y = abs(p.y)
                let cup: Float = p.x < 0 ? 22.3 : 20.4
                if x <= 39 && y <= cup + 4 {
                    path[i].z = max(p.z, x >= 21 ? cup + 2 : 16)
                } else if p.y < 0 && p.y >= -114 && x <= 21 {
                    path[i].z = max(p.z, y > 80 ? 19 : 12)
                } else if p.y > 0 && p.y < 54 && x <= 10 {
                    path[i].z = max(p.z, 8)
                }
                continue
            }
            let r: Float, s: Float
            if style.material == .steel {
                // Follow the narrower grip and flared cups, with room for
                // the cord between samples near the rolled lips.
                let base = max(0, -p.y - 24) / 84.6
                let cup = abs(p.x) / 35
                if p.y < -110 || p.y > 50 { r = 0 }
                else if p.y > 0 { r = 7 - 0.04 * p.y }
                else { r = 7.6 + 13.4 * base * base }
                s = cup > 1 ? 0 : 8.5 + 15.5 * cup * cup
            } else if style.material == .jelly {
                let base = max(0, -p.y - 35) / 72
                let cup = min(1, abs(p.x) / 31.5)
                if p.y < -110 || p.y > 50 { r = 0 }
                else if p.y > 0 { r = 11 - 0.12 * p.y }
                else { r = min(21, 11 + 9.6 * base * base) }
                s = abs(p.x) > 35 ? 0 : 11.8 + 12.8 * cup * cup
            } else if style.material == .pebble || style.cupPhysics == .cross {
                // The flat cross flares at all three cup rims.
                let cross = style.cupPhysics == .cross
                let top: Float = cross ? 52 : 18
                let width: Float = cross && (abs(p.x) > 29 || p.y < -99) ? 17 : 12
                if (abs(p.x) < 43 && abs(p.y) < width) ||
                   (abs(p.x) < width && (-112 ... top).contains(p.y)) {
                    path[i].z = max(p.z, 7.6)
                }
                continue
            } else if style.material == .jade {
                // Follow the broad round wall and the lip of the silver lid.
                if (-25 ... 21).contains(p.y) { r = p.y > 11 ? 41 : 39 }
                else if p.y > 21 { r = p.y < 26 ? 24 : 6 }
                else { r = p.y < -110 ? 0 : (p.y < -92 || p.y > -33 ? 21 : 13) }
                s = 0
            } else {
                let ridge = abs(p.y + 78) < 7 ? Float(15.5) : 0
                r = max(ridge, Float(KenDesign.spindleRadius(Double(p.y))) + 1.4)
                s = Float(KenDesign.saradoRadius(Double(p.x))) + 1.0
            }
            let clearance = sqrt(max(0, r*r - p.x*p.x, s*s - p.y*p.y))
            if clearance > 0 { path[i].z = max(clearance, p.z) }
        }
        let slope = 3 + abs(depthOffset.z - cordDepth) / Float(last)
        for i in 1..<last { path[i].z = max(path[i].z, path[i-1].z - slope) }
        for i in (1..<last).reversed() { path[i].z = max(path[i].z, path[i+1].z - slope) }
        tube(path, width: Float(world.rope.radius * 1000))
    }

    private func animateLanding(_ world: KendamaWorld) {
        guard let hit = world.lastLanding else { return }
        // The camera keeps moving while the contact pose is locked.
        let age = world.time - hit.time + hit.held
        let speed = hit.approach.length
        let duration = 0.220
        guard age >= 0, age < duration, speed > 0 else { return }
        let axis = hit.approach / speed
        let local = world.ken.rot.applyInverse(axis)
        let projected = view * SIMD4(Float(local.x), Float(local.y), 0, 0)

        func envelope(peak: Double, release: Double, end: Double) -> Double {
            let attack = max(0, 1 - age / peak)
            let recovery = clamp((age - release) / (end - release), 0, 1)
            return (1 - attack * attack) * (1 - recovery * recovery * (3 - 2 * recovery))
        }

        let travel = hit.regularSpike ? clamp(speed * 0.060, 0.060, 0.090)
                                       : min(0.100, speed * 0.044) * hit.strength
        // Scale the visual response only on seated landings.
        let impact = hit.seatAxis == nil ? 1.0 : 0.65 + 0.70 * Double(ComboEffects.power(world.comboCount))
        let direction = Vec2(Double(projected.x), Double(projected.y))
        if hit.pivot != nil {
            // Snap across the line of impact, reverse once with less force,
            // then settle. The long tail is camera motion only.
            let kick = direction * 0.57 + direction.perp * 0.82
            let counter = direction * -0.14 - direction.perp * 0.42
            func blend(_ start: Double, _ end: Double) -> Double {
                let t = clamp((age - start) / (end - start), 0, 1)
                return t * t * (3 - 2 * t)
            }
            let push = kick * blend(0, 0.009)
            let reverse = lerp(push, counter, blend(0.020, 0.078))
            let settle = lerp(reverse, kick * 0.12, blend(0.078, 0.139))
            recoil = settle * (travel * impact * (1 - blend(0.139, duration)))
        } else {
            // Keep hand-to-hand exchanges easy to track.
            recoil = direction * (travel * envelope(peak: 0.042, release: 0.065, end: duration))
        }

        // Keep the recoil, but don't deform rigid edges through each other.
        guard age < 0.095, style.material != .remote, style.material != .macbook else { return }
        let compression = hit.regularSpike
            ? envelope(peak: 0.009, release: 2.0 / 60, end: 0.095)
            : envelope(peak: 0.018, release: 0.018, end: 0.095)
        let pulse = Float(compression * hit.strength * min(1, speed / 1.5) * impact)
        let vertical = rotation(Float(atan2(local.x, local.y)), V(0,0,1))
        func squash(_ amount: Float, around pivot: V) -> simd_float4x4 {
            let height = 1 - amount * pulse
            let width = 1 / sqrt(height)
            let stretch = simd_float4x4(diagonal: SIMD4(width, height, width, 1))
            var shape = vertical.transpose * stretch * vertical
            shape.columns.3 = SIMD4(pivot - (shape * SIMD4(pivot, 0)).xyz, 1)
            return shape
        }
        if let point = hit.pivot {
            let seam = V(Float(point.x * 1000), Float(point.y * 1000), 0)
            kenModel = squash(0.02, around: seam)
            tama = squash(0.06, around: seam) * tama
        } else if world.grabbed == .ball {
            tama = squash(0.06, around: tama.columns.3.xyz) * tama
        } else if world.grabbed == .ken {
            kenModel = squash(0.025, around: V(0, -60, 0))
        }
    }

    // Measure the two projected paths separately. A rotating ken must never
    // smear a hovering tama, even as the camera pivots around the grip.
    private func updateMotion(_ world: KendamaWorld, dt: Double, reduceMotion: Bool) {
        let origin = world.kenGeo.designOrigin * 1000
        let pivot = SIMD4<Float>(-Float(origin.x), -Float(origin.y), 0, 1)
        let offset = view * pivot
        let ballVelocity = world.ball.velocity(at: world.ballCenter - world.ball.pos)
        let gripVelocity = world.grabbed == .ball ? ballVelocity : world.ken.vel
        func projectedVelocity(_ velocity: Vec2) -> Vec2 {
            let delta = world.ken.rot.applyInverse(velocity - gripVelocity)
            let p = view * SIMD4(Float(delta.x), Float(delta.y), 0, 0)
            return gripVelocity + Vec2(Double(p.x), Double(p.y))
        }
        let pose = Pose(ken: world.kenOrigin + cameraShift + Vec2(Double(offset.x), Double(offset.y)) * 0.001,
                        ball: projectedBall(in: world), kenAngle: world.ken.angle, ballAngle: world.ball.angle,
                        kenVelocity: projectedVelocity(world.ken.vel), ballVelocity: projectedVelocity(ballVelocity),
                        time: world.time)
        defer { previousPose = pose }
        blur = MetalRenderer.Blur()
        guard let last = previousPose, dt <= ComboTrails.maxFrameGap, !world.isSleeping, !reduceMotion else {
            trails = ComboTrails()
            return
        }
        func mm(_ p: Vec2) -> SIMD2<Float> { SIMD2(Float(p.x * 1000), Float(p.y * 1000)) }
        let anchor = mm(world.kenOrigin + cameraShift)
        // Orbit and style changes can redraw between display ticks.
        guard dt > 0 else {
            trails.draw(relativeTo: anchor)
            return
        }
        // Follow the actual rotation about the centre of mass between
        // display frames. Straight chords visibly flatten fast flips.
        if world.comboCount >= 2 || !trails.vertices.isEmpty || !trails.ribbon.isEmpty {
            let turn = pose.kenAngle - last.kenAngle
            let steps = min(32, Int(ceil(max(dt * 180, abs(turn) / 0.15))))
            // Bend the chord by the change in projected velocity. Use
            // simulation time for slow motion and hit-stop, and bound the
            // deflection when a catch abruptly changes velocity.
            let elapsed = max(0, pose.time - last.time)
            func arc(_ a: Vec2, _ b: Vec2, _ va: Vec2, _ vb: Vec2, _ t: Double) -> SIMD2<Float> {
                let dv = va - vb
                let duration = min(elapsed, 4 * (b - a).length / max(dv.length, 0.0001))
                return mm(lerp(a, b, t) + dv * (0.5 * duration * t * (1 - t)))
            }
            let flight: ComboTrails.Flight = world.juggling
                ? (world.grabbed == .ball ? .juggleKen : .juggleBall) : .regular
            // A single point inside the base cup follows both the scoop
            // and the arc of a flip without switching anchors on Q.
            let handle = SIMD4(Float(origin.x), Float(origin.y + KenDesign.baseY + 12), 0, 0)
            for step in 1...steps {
                let t = Double(step) / Double(steps)
                let center = arc(last.ken, pose.ken, last.kenVelocity, pose.kenVelocity, t)
                let offset = view * rotation(Float((t - 1) * turn), V(0,0,1)) * handle
                let ball = arc(last.ball, pose.ball, last.ballVelocity, pose.ballVelocity, t)
                trails.record(combo: world.comboCount, dt: dt / Double(steps), ball: ball,
                              ken: center + SIMD2(offset.x, offset.y), flight: flight)
            }
            trails.draw(relativeTo: anchor)
        } else {
            trails = ComboTrails()
        }
        guard !world.inHitStop, dt <= 0.05 else { return }
        let afterHit = world.lastLanding.map { clamp((world.time - $0.time - 0.010) / 0.025, 0, 1) } ?? 1
        guard afterHit > 0 else { return }

        // A short shutter with a travel cap keeps the leading edge readable
        // across display rates. Ignore very slow moves and discontinuities.
        func sweep(_ delta: Vec2, _ angle: Double, radius: Double) -> MetalRenderer.Blur.Sweep {
            let distance = delta.length * 1000 + abs(angle) * radius
            guard distance < 450, abs(angle) < .pi else { return .init() }
            let travel = min(58, distance * min(1, 0.011 / dt))
            guard travel > 6 else { return .init() }
            // The Q scoop rapidly changes direction. Keep its exposure
            // inside the observed motion so it cannot project past the turn.
            let juggling = world.juggling
            let trail = (juggling ? travel : 3 * travel) * afterHit
            let t = trail / distance
            let strength = min(1, (travel - 6) / 14) * (juggling ? 0.45 : 1)
            let spacing = juggling ? 1.2 : 3.0
            return .init(delta: SIMD2(Float(delta.x * 1000 * t), Float(delta.y * 1000 * t)),
                         angle: Float(angle * t), strength: Float(strength),
                         samples: UInt32(min(48, max(5, ceil(trail / spacing)))))
        }
        blur.ken = sweep(last.ken - pose.ken, last.kenAngle - pose.kenAngle, radius: 85)
        blur.ken.pivot = SIMD2(pivot.x, pivot.y)
        blur.ball = sweep(last.ball - pose.ball, last.ballAngle - pose.ballAngle, radius: 30)
    }

    /// Sweep a circular section along a quadratic spline. Transport its normal
    /// from ring to ring so a bend doesn't twist the triangles inside out.
    private func tube(_ path: [V], width: Float) {
        var points = [path[0]]
        for i in 1..<(path.count - 1) {
            let p = path[i], q = path[i+1]
            points.append((points.last! + 2*p + (p+q)*0.5) * 0.25)
            points.append((p+q)*0.5)
        }
        points.append(path.last!)
        if style.material == .jade {
            // The drilled bead is 71.5% of the standard ball. Pull the cord
            // onto its surface and blend into the slack over the next 18 mm.
            let center = tama.columns.3.xyz
            for i in 1..<points.count {
                let offset = points[i] - center
                let weight = min(1, max(0, (50 - simd_length(offset)) / 18))
                points[i] -= offset * (0.285 * weight)
            }
        }
        if style.material == .pebble {
            // Follow the stone's narrower sides and off-centre cord hole.
            // Blend back into the free rope beyond the contact region.
            let inverse = tama.inverse
            for i in 1..<points.count {
                let p = (inverse * SIMD4(points[i], 1)).xyz
                let distance = simd_length(p)
                guard distance > 22, distance < 55 else { continue }
                let t = p.y / distance
                let crown = max(0, t) * max(0, t)
                let broad = 1 - 0.22*t - 0.05*t*t
                let q = V(p.x*0.91*broad, p.y, p.z*0.79*broad) + V(-7,7,2)*crown
                let weight = min(1, (55 - distance) / 23)
                points[i] = (tama * SIMD4(p + (q - p) * weight, 1)).xyz
            }
        }
        if style.material == .concrete {
            // The simulated cord wraps a sphere. Lift its smoothed samples
            // over the block's corners in the rotating, deformed local frame.
            let inverse = tama.inverse
            for i in 1..<(points.count - 1) {
                let p = (inverse * SIMD4(points[i], 1)).xyz
                let extent = simd_reduce_max(simd_abs(p))
                if extent > 0.001 && extent < 25 + width {
                    points[i] = (tama * SIMD4(p * ((25 + width) / extent), 1)).xyz
                }
            }
        }
        let sides = 8
        cord.removeAll(keepingCapacity: true)
        indices.removeAll(keepingCapacity: true)
        var axis = V(0,0,1)
        for (i, p) in points.enumerated() {
            let d = points[min(i+1, points.count-1)] - points[max(0, i-1)]
            let t = simd_length_squared(d) > 1e-8 ? simd_normalize(d) : V(0,1,0)
            if abs(simd_dot(axis, t)) > 0.99 { axis = abs(t.x) < 0.9 ? V(1,0,0) : V(0,1,0) }
            let b = simd_normalize(simd_cross(t, axis))
            axis = simd_cross(b, t)
            for j in 0..<sides {
                let a = Float(j) * (2 * .pi / Float(sides))
                let n = cos(a)*axis + sin(a)*b
                let v = p + width*n
                cord.append(contentsOf: [v.x, v.y, v.z, n.x, n.y, n.z])
                if i > 0 {
                    let x = UInt16(i*sides+j), y = UInt16(i*sides+(j+1)%sides), k = UInt16(sides)
                    indices.append(contentsOf: [x-k, y-k, x, x, y-k, y])
                }
            }
        }
    }

    private func frame(in rect: CGRect) -> MetalRenderer.Frame {
        let paint = style.base
        let x = 2 / rect.width, y = 2 / rect.height
        return MetalRenderer.Frame(model: kenModel, view: view, ball: tama.columns.3,
            paint: SIMD4(Float(paint.0), Float(paint.1), Float(paint.2), 0),
            projection: SIMD4(Float(x*scale), Float(y*scale), Float((centre.x-rect.midX)*x), Float((centre.y-rect.midY)*y)),
            trailColor: trailColor.components, material: style.material.rawValue)
    }

    // A fixed canvas centred between the two pieces fits the longest cord
    // (600 mm), ball offset (30 mm), twice the ken reach (224 mm), and
    // room for stretch. Never stretch the last frame to fit a new pose.
    private func canvas() -> CGRect {
        let side = ceil(896 * scale)
        let ball = view * tama.columns.3
        let x = centre.x + (CGFloat(ball.x) * scale - side) / 2
        let y = centre.y + (CGFloat(ball.y) * scale - side) / 2
        return CGRect(x: (x * contentsScale).rounded() / contentsScale,
                      y: (y * contentsScale).rounded() / contentsScale, width: side, height: side)
    }

    func sync(_ world: KendamaWorld, dt: Double, viewport: CGRect? = nil) {
        let lights = pose(world, dt: dt)
        let region = viewport ?? canvas()
        let pixels = CGSize(width: region.width * contentsScale, height: region.height * contentsScale)
        if surface.drawableSize != pixels {
            surface.drawableSize = pixels
        }

        // Acquiring a drawable can block. Keep input and physics moving
        // and discard superseded poses if the GPU falls behind.
        pending?.cancel()
        let uniforms = frame(in: region)
        let offset = screenOffset
        let ribbon = trails.ribbon
        let work = DispatchWorkItem { [root, surface, renderer, attachments, tama, cord, indices, contentsScale, blur] in
            guard let drawable = surface.nextDrawable(),
                  drawable.texture.width == Int(pixels.width),
                  drawable.texture.height == Int(pixels.height) else { return }
            let command = renderer.render(to: drawable.texture, attachments: attachments, frame: uniforms,
                                          tama: tama, cord: cord, indices: indices, blur: blur,
                                          lights: lights, ribbon: ribbon)
            command.waitUntilScheduled()
            DispatchQueue.main.async {
                // A pose and its layer position must reach the compositor
                // together, even when a newer pose is already being drawn.
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                // Move the entire game overlay, including the timing meter.
                root.sublayerTransform = CATransform3DMakeTranslation(offset.x, offset.y, 0)
                surface.contentsScale = contentsScale
                surface.frame = region
                drawable.present()
                CATransaction.commit()
            }
        }
        pending = work
        drawing.async(execute: work)
    }

    func snapshot(_ world: KendamaWorld, dt: Double, size: CGSize, into ctx: CGContext) {
        let lights = pose(world, dt: dt)
        let w = Int(size.width * contentsScale), h = Int(size.height * contentsScale)
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
        desc.usage = .renderTarget
        desc.storageMode = .shared
        let target = renderer.device.makeTexture(descriptor: desc)!
        let rect = CGRect(origin: .zero, size: size)
        // Offscreen renders have no layer tree to apply the camera transform.
        let viewport = rect.offsetBy(dx: -screenOffset.x, dy: -screenOffset.y)
        renderer.render(to: target, attachments: attachments, frame: frame(in: viewport), tama: tama, cord: cord, indices: indices,
                        blur: blur, lights: lights, ribbon: trails.ribbon).waitUntilCompleted()
        let bitmap = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w*4,
                               space: CGColorSpace(name: CGColorSpace.sRGB)!,
                               bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue)!
        target.getBytes(bitmap.data!, bytesPerRow: w*4, from: MTLRegionMake2D(0,0,w,h), mipmapLevel: 0)
        ctx.draw(bitmap.makeImage()!, in: rect)
    }
}

extension SIMD4 where Scalar == Float {
    var xyz: SIMD3<Float> { SIMD3(x,y,z) }
}
