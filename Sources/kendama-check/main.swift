import Foundation
import KendamaCore

// Headless validation of the physics. Each scenario sets up a situation with
// a known physical answer and compares. Exits non-zero if anything is off.

var failures = 0

func check(_ name: String, _ ok: Bool, _ detail: String) {
    print("\(ok ? "  ok  " : " FAIL ") \(name) — \(detail)")
    if !ok { failures += 1 }
}

func fmt(_ v: Double, _ digits: Int = 3) -> String { String(format: "%.\(digits)f", v) }
func mm(_ v: Double) -> String { String(format: "%.2f mm", v * 1000) }

func makeWorld() -> KendamaWorld {
    KendamaWorld(minX: 0, maxX: 1.5, floorY: 0, stringLength: 0.40)
}

/// Ball centre expressed in the ken's design frame, millimetres.
func ballInKen(_ w: KendamaWorld) -> Vec2 {
    (w.ken.localPoint(w.ballCenter) - w.kenGeo.designOrigin) * 1000
}

/// Grabs the ken by its handle with the given orientation, at `origin`.
func hold(_ w: KendamaWorld, origin: Vec2, angle: Double) -> Vec2 {
    w.setKen(origin: origin, angle: angle)
    let grip = w.kenDesignPoint(0, -60)
    w.beginGrab(.ken, at: grip)
    return grip
}

print("— mass properties")
do {
    let w = makeWorld()
    let k = w.kenGeo, b = w.ballGeo
    print("      ken:  \(fmt(k.mass * 1000, 1)) g, I = \(fmt(k.inertia * 1e6, 1)) g·m²×10⁻³, COM \(mm(-k.designOrigin.y)) above sarado centre, \(mm(-k.designOrigin.x)) toward small cup")
    print("      ball: \(fmt(b.mass * 1000, 1)) g, I = \(fmt(b.inertia * 1e6, 2)) (solid sphere would be \(fmt(0.4 * b.mass * b.radius * b.radius * 1e6, 2))), COM \(mm(-b.center.y)) from centre, away from hole")
    check("ken inertia plausible", k.inertia > 0.8e-4 && k.inertia < 2.5e-4, "\(k.inertia)")
    check("ball COM shifted away from hole", -b.center.y > 0.0002 && -b.center.y < 0.003, mm(-b.center.y))
}

print("— pendulum period")
do {
    let w = makeWorld()
    w.linearDamping = 0; w.angularDamping = 0; w.dragCoefficient = [0, 0]; w.rollingResistance = 0
    w.swingDamping = 0; w.stringHoleDamping = 0; w.spinDamping = [0, 0]
    w.setKen(origin: Vec2(0.75, 0.9), angle: 0)
    w.setPinned(.ken, true)
    let theta0 = 0.2
    // Hang the ball taut at 0.2 rad, string hole pointing back at the anchor.
    let dir = Vec2(sin(theta0), -cos(theta0))
    w.setBall(center: w.kenStringAnchor + dir * (0.40 + 0.030), angle: theta0)
    w.resetRope()
    let e0 = w.kineticEnergy + w.potentialEnergy
    var crossings: [Double] = []
    var lastX = w.ballCenter.x - 0.75
    var maxStretch = 0.0
    let h = 1.0 / w.substepHz
    for _ in 0..<Int(8.0 / h) {
        w.run(seconds: h)
        let x = w.ballCenter.x - 0.75
        if lastX > 0 && x <= 0 { crossings.append(w.time) }
        lastX = x
        maxStretch = max(maxStretch, w.tetherOverstretch)
    }
    let period = (crossings.last! - crossings.first!) / Double(crossings.count - 1)
    // Compound pendulum: string hole → ball COM, plus the ball's own inertia.
    let d = 0.40 + 0.030 - w.ballGeo.center.y
    let iPivot = w.ballGeo.inertia + w.ballGeo.mass * d * d
    let theory = 2 * Double.pi * (iPivot / (w.ballGeo.mass * abs(w.gravity.y) * d)).squareRoot() * (1 + theta0 * theta0 / 16)
    check("period matches theory", abs(period - theory) / theory < 0.01, "sim \(fmt(period, 4)) s vs theory \(fmt(theory, 4)) s")
    let e1 = w.kineticEnergy + w.potentialEnergy
    let scale = w.ballGeo.mass * abs(w.gravity.y) * d * (1 - cos(theta0))
    check("energy conserved over 8 s (bar the little the string absorbs)", abs(e1 - e0) / scale < 0.04, "drift \(fmt((e1 - e0) / scale * 100, 2)) % of swing energy")
    check("string does not stretch", maxStretch < 0.0005, "max overstretch \(mm(maxStretch))")
    check("rope chain keeps its length", abs(w.rope.currentLength - 0.40) < 0.004, mm(w.rope.currentLength))
}

print("— free fall")
do {
    let w = makeWorld()
    w.linearDamping = 0; w.dragCoefficient = [0, 0]
    w.setStringLength(3)
    w.setKen(origin: Vec2(0.3, 1.5), angle: 0)
    w.setPinned(.ken, true)
    w.setBall(center: Vec2(1.0, 1.5), angle: 0)
    let y0 = w.ballCenter.y
    w.run(seconds: 0.3)
    let fell = y0 - w.ballCenter.y
    // Semi-implicit Euler advances with the end-of-step velocity.
    let expected = 0.5 * 22 * 0.3 * (0.3 + 1 / w.substepHz)
    check("default gravity accelerates the ball at 22 m/s²", abs(fell - expected) < 0.0001, "\(mm(fell)) vs \(mm(expected))")
}

print("— bounce on the ground")
do {
    let w = makeWorld()
    w.setStringLength(3)
    w.setKen(origin: Vec2(0.2, 0.5), angle: 0)
    w.setPinned(.ken, true)
    w.setBall(center: Vec2(0.5, 0.03 + 0.20), angle: 1.0)  // hole off to the side
    var peak = 0.0
    var bounced = false
    let h = 1.0 / w.substepHz
    for _ in 0..<Int(0.6 / h) {
        w.run(seconds: h)
        if w.ball.vel.y > 0 { bounced = true }
        if bounced && w.ball.vel.y < 0 { break }
        if bounced { peak = max(peak, w.ballCenter.y - 0.03) }
    }
    let e = (peak / 0.20).squareRoot()
    check("restitution as specified", abs(e - w.ballGroundRestitution) < 0.03, "rebound \(mm(peak)) from 200 mm → e = \(fmt(e))")
    w.run(seconds: 14)  // the 3 m test string takes a while to stop sliding
    check("ball comes to rest and sleeps", w.isSleeping && abs(w.ballCenter.y - 0.03) < 0.0003, "y = \(mm(w.ballCenter.y)), sleeping \(w.isSleeping)")
}

print("— ball rests on its hole")
do {
    let w = makeWorld()
    w.setStringLength(3)
    w.setKen(origin: Vec2(0.2, 0.5), angle: 0)
    w.setPinned(.ken, true)
    w.setBall(center: Vec2(0.6, 0.0285), angle: 0.03)
    w.run(seconds: 3)
    let flat = -BallDesign.mouthY * 0.001
    check("sits on the rim of the hole", abs(w.ballCenter.y - flat) < 0.0006 && abs(w.ball.angle) < 0.02,
          "centre height \(mm(w.ballCenter.y)) (flat spot at \(mm(flat))), tilt \(fmt(w.ball.angle, 4)) rad")
    // The same, but dropped next to a ken lying on the floor with a normal string.
    let w2 = makeWorld()
    w2.resetStanding(x: 0.75)
    w2.run(seconds: 0.3)
    w2.setKen(origin: Vec2(0.75, 0.2), angle: -1.4)
    w2.setBall(center: Vec2(0.55, 0.0285), angle: 0.02)
    w2.resetRope()
    var slept = -1.0
    for i in 0..<40 {
        w2.run(seconds: 0.5)
        if w2.isSleeping { slept = Double(i + 1) * 0.5; break }
    }
    check("everything goes to sleep with the ball on its hole", slept > 0,
          "asleep after \(fmt(slept, 1)) s; ball height \(mm(w2.ballCenter.y)), ball v \(fmt(w2.ball.vel.length, 5)) w \(fmt(w2.ball.angVel, 5)), ken v \(fmt(w2.ken.vel.length, 5)) w \(fmt(w2.ken.angVel, 5))")
}

print("— catch in the big cup")
do {
    let w = makeWorld()
    w.setStringLength(0.40)
    let grip = hold(w, origin: Vec2(0.75, 0.6), angle: -Double.pi / 2)  // big cup up
    let cupTop = w.kenDesignPoint(KenDesign.bigCupCenterX, 0)
    w.setBall(center: cupTop + Vec2(0.002, 0.05), angle: 2.5)
    w.resetRope()
    w.run(seconds: 2.5, hand: grip)
    let p = ballInKen(w)
    let expected = KenDesign.bigCupCenterX + (KenDesign.cupRadius - BallDesign.radius)
    check("ball settles in the cup", abs(p.x - expected) < 1.0 && abs(p.y) < 1.5 && w.ball.vel.length < 0.01,
          "ball at (\(fmt(p.x, 2)), \(fmt(p.y, 2))) mm in ken frame, expected (\(fmt(expected, 2)), 0)")
    // Carry it sideways at a steady 0.5 m/s, then stop: it should stay put.
    var hand = grip
    let h = 1.0 / 120
    for i in 0..<240 {
        if i < 120 { hand.x += 0.5 * h * min(1, Double(i) / 30) }
        w.advance(dt: h, hand: hand)
    }
    let q = ballInKen(w)
    check("stays in the cup while carried", abs(q.x - expected) < 1.5 && abs(q.y) < 3, "ball at (\(fmt(q.x, 2)), \(fmt(q.y, 2))) mm")
    // Tip the ken 60°: the ball must roll out.
    w.rotateHand(by: 1.05)
    w.run(seconds: 1.0, hand: hand)
    let r = ballInKen(w)
    check("rolls out when tipped", (r - Vec2(expected, 0)).length > 20, "ball now \(fmt((r - Vec2(expected, 0)).length, 1)) mm from the cup")
}

print("— skin-specific side catches")
do {
    // Pop from the spike, turn and leave the hand still. The crosspiece
    // moves 60 mm sideways, beyond ordinary cup assistance.
    func turn(_ style: CupPhysics, _ direction: Int, slide: Double = 0) -> KendamaWorld {
        let w = makeWorld()
        w.cupPhysics = style
        let hand = Vec2(0.75, 0.55)
        w.resetInHand(at: hand)
        w.run(seconds: 0.5, hand: hand)
        _ = w.drainImpacts()
        w.pop()
        for i in 0..<200 {
            if i == 22 { w.turnQuarter(direction) }
            w.advance(dt: 1.0 / 120, hand: i < 32 ? hand : hand + Vec2(slide, 0))
        }
        return w
    }
    for (direction, name) in [(-1, "Big Cup"), (1, "Small Cup")] {
        let cross = turn(.cross, direction, slide: Double(direction) * 0.060)
        let seat = ballInKen(cross)
        check("cross catches on the end of the \(name) arm", cross.comboText == name
              && abs(seat.x * Double(direction) - 66.66) < 1 && abs(seat.y) < 2,
              "at (\(fmt(seat.x)), \(fmt(seat.y))) mm, \(cross.comboText)")
        let wood = turn(.standard, direction)
        let jade = turn(.jade, direction)
        let p = ballInKen(jade)
        check("jade forgives a missed hand slide on \(name)", wood.comboText.isEmpty && jade.comboText == name
              && abs(p.y) < 2 && (55...60).contains(p.x * Double(direction)) && jade.ball.vel.length < 0.01,
              "jade at (\(fmt(p.x)), \(fmt(p.y))) mm")
        let wide = turn(.jade, direction, slide: -Double(direction) * 0.05)
        check("jade still misses a wide \(name) throw", wide.comboText.isEmpty, wide.comboText)
    }
    for (style, height) in [(CupPhysics.remote, 52.7), (.macbook, 68.0)] {
        // A side impact on the upright model used to hit an invisible
        // wooden cup or pass through the case between the cup and the base.
        let side = makeWorld()
        side.cupPhysics = style
        side.gravity = .zero
        side.setKen(origin: Vec2(0.75, 0.6), angle: 0)
        side.setPinned(.ken, true)
        side.setBall(center: side.kenDesignPoint(-115, -20), angle: 0, vel: Vec2(4, 0))
        side.resetRope()
        var closest = Double.infinity
        for _ in 0..<80 {
            side.run(seconds: 0.0005)
            closest = min(closest, -ballInKen(side).x)
        }
        // The adapter's cable sleeve projects 8.8 mm beyond its right edge.
        let width = style == .remote ? 40.75 : 76.8
        check("\(style) blocks a fast sideways impact at the shell", abs(closest - width) < 0.5,
              "closest centre \(fmt(closest)) mm")

        let small = turn(style, 1, slide: 0.060)
        check("\(style) clears the opposite edge", abs(ballInKen(small).x - height) < 2
              && small.comboText == "Small Cup", "centre \(fmt(ballInKen(small).x)) mm")

        let w = turn(style, -1, slide: -0.060)
        let p = ballInKen(w)
        check("\(style) settles against the visible side", abs(p.x + height) < 2 && w.ball.vel.length < 0.01
              && w.comboText == "Big Cup", "at (\(fmt(p.x)), \(fmt(p.y))) mm, \(w.comboText)")
        w.rotateHand(by: 0.62)
        w.run(seconds: 0.55, hand: Vec2(0.69, 0.55))
        check("\(style) tips off without scoring twice", (ballInKen(w) - p).length > 100
              && w.comboText == "Big Cup", w.comboText)

        let overhang = makeWorld()
        overhang.cupPhysics = style
        let hand = hold(overhang, origin: Vec2(0.75, 0.6), angle: -Double.pi / 2)
        overhang.setBall(center: overhang.kenDesignPoint(-125, 24), angle: 0)
        overhang.resetRope()
        overhang.run(seconds: 0.6, hand: hand)
        check("\(style) overhang tumbles off the end", overhang.ballCenter.y < overhang.kenOrigin.y
              && abs(overhang.ball.angle) > 0.5 && overhang.comboText.isEmpty, "angle \(fmt(overhang.ball.angle))")
    }

    let prongs = makeWorld()
    prongs.cupPhysics = .macbook
    prongs.setKen(origin: Vec2(0.75, 0.6), angle: -Double.pi / 2)
    prongs.setPinned(.ken, true)
    prongs.setBall(center: prongs.kenDesignPoint(-120, -50), angle: .pi)
    prongs.resetRope()
    var lowest = Double.infinity
    for _ in 0..<220 {
        prongs.run(seconds: 0.0005)
        // The adapter rotates about the first blade to hit. Measure the
        // actual tips as the centre of the brick continues downward.
        for x in [-0.014, -0.005] {
            let tip = prongs.ballCenter + prongs.ball.rot.apply(Vec2(x, 0.0325))
            lowest = min(lowest, tip.y - prongs.kenOrigin.y - 0.046)
        }
    }
    check("charger prongs contact the lid before the brick", abs(lowest) < 0.0005, "closest gap \(mm(lowest))")
}

print("— catch in the small cup and base cup")
do {
    let w = makeWorld()
    var grip = hold(w, origin: Vec2(0.75, 0.6), angle: Double.pi / 2)  // small cup up
    w.setBall(center: w.kenDesignPoint(KenDesign.smallCupCenterX, 0) + Vec2(-0.001, 0.04), angle: -1.0)
    w.resetRope()
    w.run(seconds: 2.5, hand: grip)
    var p = ballInKen(w)
    let ex = KenDesign.smallCupCenterX - (KenDesign.cupRadius - BallDesign.radius)
    check("small cup", abs(p.x - ex) < 1.0 && abs(p.y) < 1.5, "ball at (\(fmt(p.x, 2)), \(fmt(p.y, 2))) mm, expected (\(fmt(ex, 2)), 0)")

    w.endGrab()
    grip = hold(w, origin: Vec2(0.75, 0.6), angle: Double.pi)  // base cup up
    w.setBall(center: w.kenDesignPoint(0, KenDesign.baseCupCenterY) + Vec2(0.001, 0.04), angle: 2.0)
    w.resetRope()
    w.run(seconds: 2.5, hand: grip)
    p = ballInKen(w)
    let ey = KenDesign.baseCupCenterY + (KenDesign.cupRadius - BallDesign.radius)
    check("base cup", abs(p.y - ey) < 1.0 && abs(p.x) < 1.5, "ball at (\(fmt(p.x, 2)), \(fmt(p.y, 2))) mm, expected (0, \(fmt(ey, 2)))")
}

print("— spike")
do {
    let seat = KenDesign.tipY - BallDesign.bottomY
    for (offset, tilt) in [(0.0, 0.0), (0.003, 0.0), (-0.004, 0.08), (0.006, -0.12)] {
        let w = makeWorld()
        let grip = hold(w, origin: Vec2(0.75, 0.6), angle: 0)
        w.setBall(center: w.kenDesignPoint(0, seat) + Vec2(offset, 0.06), angle: tilt)
        w.resetRope()
        w.run(seconds: 2.5, hand: grip)
        let p = ballInKen(w)
        check("lands on the spike (offset \(fmt(offset * 1000, 0)) mm, tilt \(fmt(tilt, 2)) rad)",
              abs(p.y - seat) < 1.0 && abs(p.x) < 2.5 && w.ball.vel.length < 0.01 && abs(w.ball.angle - w.ken.angle) < 0.16,
              "ball at (\(fmt(p.x, 2)), \(fmt(p.y, 2))) mm, seat (0, \(fmt(seat, 2))), tilt \(fmt(w.ball.angle - w.ken.angle, 3)) rad")
    }
    // Hole pointing sideways: the spike must not go in.
    let w = makeWorld()
    let grip = hold(w, origin: Vec2(0.75, 0.6), angle: 0)
    w.setBall(center: w.kenDesignPoint(0, seat) + Vec2(0.001, 0.07), angle: Double.pi / 2)
    w.resetRope()
    w.run(seconds: 3, hand: grip)
    let p = ballInKen(w)
    check("bounces off when the hole is not lined up", (p - Vec2(0, seat)).length > 25, "ball ended (\(fmt(p.x, 1)), \(fmt(p.y, 1))) mm")

    // Spiked, then turned upside down: the ball must slide off and hang.
    let w2 = makeWorld()
    let grip2 = hold(w2, origin: Vec2(0.75, 0.7), angle: 0)
    w2.setBall(center: w2.kenDesignPoint(0, seat + 0.2), angle: 0)
    w2.resetRope()
    w2.run(seconds: 1, hand: grip2)
    w2.rotateHand(by: Double.pi)
    w2.run(seconds: 4, hand: grip2)
    let hang = (w2.ballStringAnchor - w2.kenStringAnchor).length
    check("falls off an inverted spike and hangs on the string", abs(hang - 0.40) < 0.002 && w2.ballCenter.y < w2.kenOrigin.y - 0.3,
          "string span \(mm(hang))")
}

print("— tama momentum")
do {
    let w = makeWorld()
    let grip = hold(w, origin: Vec2(0.75, 0.6), angle: 0)
    // Repeat the same edge-of-mouth impact with different momentum.
    for speed in [0.7, 3.0] {
        w.resetInHand(at: grip)
        w.setBall(center: w.kenDesignPoint(0, 81), angle: 0.38, vel: Vec2(0, -speed))
        w.run(seconds: 0.35, hand: grip)
        let p = ballInKen(w)
        let seated = (p - Vec2(0, KenDesign.tipY - BallDesign.bottomY)).length < 2
        check("bevel impact at \(speed) m/s", speed < 1 ? seated : p.y < 0,
              "ball at (\(fmt(p.x, 1)), \(fmt(p.y, 1))) mm")
    }
    for direction in [-1.0, 1.0] {
        w.resetInHand(at: grip)
        w.setBall(center: w.kenDesignPoint(0, 81), angle: .pi, vel: Vec2(direction * 0.2, -1))
        w.run(seconds: 0.12, hand: grip)
        let p = ballInKen(w)
        check("solid surface rolls off in the direction of travel", p.x * direction > 25
              && (w.ball.angle - .pi) * direction < -0.5, "offset \(fmt(p.x, 1)) mm, spin \(fmt(w.ball.angVel)) rad/s")

        w.resetInHand(at: grip)
        w.setBall(center: w.ballCenter, angle: 0, vel: Vec2(direction * 0.30, 0))
        w.pop()
        w.run(seconds: 0.35, hand: grip)
        check("sideways W release carries roll to the apex", w.ball.angle * direction < -0.5
              && w.ball.angVel * direction < -1, "spin \(fmt(w.ball.angVel)) rad/s")
    }

    w.resetInHand(at: grip)
    w.setBall(center: w.ballCenter, angle: 0, angVel: 5)
    w.pop()
    w.run(seconds: 0.35, hand: grip)
    check("W preserves the tama's existing spin", abs(w.ball.angVel - 5 * exp(-0.6 * 0.35)) < 0.01,
          "spin \(fmt(w.ball.angVel)) rad/s")

    for shift in [0.0, 0.012] {
        w.resetInHand(at: grip)
        w.setBall(center: w.kenDesignPoint(0, 90), angle: .pi)
        let start = w.ballCenter
        w.pop()
        for i in 0..<76 { w.advance(dt: 1 / 120, hand: grip + Vec2(i < 30 ? 0 : shift, 0)) }
        let drift = w.ballCenter.x - start.x
        for _ in 0..<43 { w.advance(dt: 1 / 120, hand: grip + Vec2(shift, 0)) }
        check("hole facing away gets no pull and rolls clear", abs(drift) < 0.0001 && ballInKen(w).y < 0,
              "shift \(mm(shift)), pull \(mm(drift)), height \(fmt(ballInKen(w).y, 1)) mm")
    }
}

print("— standing pose")
do {
    let w = makeWorld()
    w.resetStanding(x: 0.75)
    w.run(seconds: 4)
    let p = ballInKen(w)
    check("stands on its base with the ball spiked, then sleeps",
          w.isSleeping && abs(w.ken.angle) < 0.01 && abs(p.x) < 2.5,
          "ken tilt \(fmt(w.ken.angle, 5)) rad, ball (\(fmt(p.x, 2)), \(fmt(p.y, 2))) mm, sleeping \(w.isSleeping)")
    // A solid shove should knock it over.
    w.setBody(.ken, pos: w.ken.pos, angle: w.ken.angle, vel: Vec2(0.6, 0), angVel: -6)
    w.run(seconds: 4)
    check("falls over when shoved", abs(w.ken.angle) > 1.0, "ken angle \(fmt(w.ken.angle, 2)) rad")
    w.run(seconds: 10)
    check("settles on the ground", w.isSleeping, "sleeping \(w.isSleeping), ken y \(mm(w.ken.pos.y)), ball y \(mm(w.ballCenter.y))")
}

print("— tricks played by a scripted hand")
do {
    /// Pulls the hanging ball straight up, then brings the ken underneath
    /// and gives with it as it lands — what a player does.
    func play(angle: Double, seatMM: Vec2, clearance: Double, name: String) {
        let w = makeWorld()
        var hand = hold(w, origin: Vec2(0.75, 0.75), angle: angle)
        w.setBall(center: w.kenStringAnchor + Vec2(0, -(0.40 + 0.030)), angle: 0)
        w.resetRope()
        w.run(seconds: 1.0, hand: hand)
        let dt = 1.0 / 120
        var t = 0.0
        var passedInFront = false
        var gap = clearance
        var landed = false
        let startY = hand.y
        while t < 2.5 {
            let seat = w.kenDesignPoint(seatMM.x, seatMM.y)
            let grip = w.kenDesignPoint(0, -60)
            let ball = w.ballCenter
            if t < 0.2 / sqrt(abs(w.gravity.y) / 9.81) {
                // The pull: reach well above; the arm does what it can.
                hand = Vec2(hand.x, startY + 0.7)
            } else if !landed {
                // Put the seat under the ball: below it by a margin while it
                // rises, then let it settle on as it falls.
                let falling = w.ball.vel.y < 0 && !w.ballInFront && abs(ball.x - seat.x) < 0.008
                gap = falling ? max(0, gap - 0.35 * dt) : clearance
                hand = grip + (ball - Vec2(0, gap) - seat)
                if (ball - seat).length < 0.003 && (w.ball.vel - w.ken.vel).length < 0.25 { landed = true }
            } else {
                hand = grip
            }
            w.advance(dt: dt, hand: hand)
            passedInFront = passedInFront || w.ballInFront
            t += dt
        }
        w.run(seconds: 0.5, hand: hand)
        let p = ballInKen(w)
        check(name, (p - seatMM).length < 2.5 && w.ball.vel.length < 0.02,
              "ball at (\(fmt(p.x, 1)), \(fmt(p.y, 1))) mm, seat (\(fmt(seatMM.x, 1)), \(fmt(seatMM.y, 1))); rose in front of the ken: \(passedInFront)")
    }
    let d = KenDesign.cupRadius - BallDesign.radius
    play(angle: -Double.pi / 2, seatMM: Vec2(KenDesign.bigCupCenterX + d, 0), clearance: 0.035, name: "ōzara: pull up, catch in the big cup")
    play(angle: Double.pi / 2, seatMM: Vec2(KenDesign.smallCupCenterX - d, 0), clearance: 0.035, name: "kozara: pull up, catch in the small cup")
    play(angle: Double.pi, seatMM: Vec2(0, KenDesign.baseCupCenterY + d), clearance: 0.035, name: "chūzara: pull up, catch in the base cup")
    play(angle: 0, seatMM: Vec2(0, KenDesign.tipY - BallDesign.bottomY), clearance: 0.060, name: "tomeken: pull up, land on the spike")
}

print("— fuzz: 120 s of violent random handling")
do {
    var rng = SystemRandomNumberGenerator()
    var seed: UInt64 = 0x9E3779B97F4A7C15
    func rand() -> Double {
        seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17
        return Double(seed % 1_000_000) / 1_000_000
    }
    _ = rng.next()
    let w = makeWorld()
    w.floorY = 0.05
    w.resetStanding(x: 0.75)
    var hand = Vec2(0.75, 0.5)
    var target = hand
    var maxStretch = 0.0, maxSpeed = 0.0, maxPen = 0.0
    var bad = false
    let dt = 1.0 / 60
    var holding: BodyID? = nil
    for frame in 0..<(120 * 60) {
        if frame % 45 == 0 {
            target = Vec2(0.1 + rand() * 1.3, 0.1 + rand() * 0.85)
            let r = rand()
            if r < 0.25 {
                w.endGrab(); holding = nil
            } else if r < 0.7 {
                w.endGrab()
                let id: BodyID = rand() < 0.7 ? .ken : .ball
                let p = id == .ken ? w.kenDesignPoint(0, -50) : w.ballCenter
                hand = p
                w.beginGrab(id, at: p)
                holding = id
            }
        }
        if holding != nil && rand() < 0.1 { w.rotateHand(by: (rand() - 0.5) * 2.5) }
        hand = hand + (target - hand) * (0.05 + 0.3 * rand())
        w.advance(dt: dt, hand: hand)
        for b in w.bodies {
            if !b.pos.isFinite || !b.vel.isFinite || !b.angle.isFinite { bad = true }
            maxSpeed = max(maxSpeed, b.vel.length)
        }
        if bad { break }
        maxStretch = max(maxStretch, w.tetherOverstretch)
        // Ball centre must never end up inside the wood of the ken.
        let lk = w.ken.localPoint(w.ballCenter)
        if !w.ballInFront && pointInPolygon(lk, w.kenGeo.saradoPoly) { maxPen = max(maxPen, 1) }
        maxPen = max(maxPen, max(0, w.floorY - (w.ballCenter.y - w.ballGeo.radius)))
        maxPen = max(maxPen, max(0, w.minX - (w.ballCenter.x - w.ballGeo.radius)))
        maxPen = max(maxPen, max(0, (w.ballCenter.x + w.ballGeo.radius) - w.maxX))
    }
    check("stays finite", !bad, "max speed \(fmt(maxSpeed, 1)) m/s")
    check("string never overstretches badly", maxStretch < 0.008, "max \(mm(maxStretch))")
    check("no tunnelling", maxPen < 0.004, "worst penetration \(mm(maxPen))")
    w.endGrab()
    w.run(seconds: 12)
    check("comes to rest afterwards", w.isSleeping,
          "sleeping \(w.isSleeping); ken v \(fmt(w.ken.vel.length, 4)) w \(fmt(w.ken.angVel, 4)); ball v \(fmt(w.ball.vel.length, 4)) w \(fmt(w.ball.angVel, 4)); rope \(fmt(w.ropeSpeedForDiagnostics, 4)); inFront \(w.ballInFront)")
}

print("— natural ball: tugs, swings and the arm")
do {
    // Dropped to the end of the string: a firm tug spread over milliseconds,
    // not an instantaneous jerk, and next to no bounce back.
    // Measure peak acceleration in multiples of the selected gravity.
    for g in [9.81, KendamaWorld.defaultGravity] {
        let w = makeWorld()
        w.gravity.y = -g
        w.setKen(origin: Vec2(0.75, 0.9), angle: 0)
        w.setPinned(.ken, true)
        w.setBall(center: w.kenStringAnchor + Vec2(0, -0.23), angle: 0)
        w.resetRope()
        let h = 1.0 / w.substepHz
        var peakG = 0.0, impact = 0.0, rebound = 0.0, stretch = 0.0
        var last = w.ball.vel
        for _ in 0..<Int(0.6 / h) {
            w.run(seconds: h)
            impact = max(impact, -w.ball.vel.y)
            rebound = max(rebound, w.ball.vel.y)
            peakG = max(peakG, (w.ball.vel - last).length / h / g)
            stretch = max(stretch, w.tetherOverstretch)
            last = w.ball.vel
        }
        check("damped string impact at \(g) m/s²", peakG < 90 && rebound < 0.3 * impact && stretch < 0.40 * 0.025,
              "hit the end at \(fmt(impact, 2)) m/s: peak \(fmt(peakG, 0))× gravity (rigid ~\(fmt(impact / h / g, 0))×), rebound \(fmt(rebound / impact * 100, 0)) %, stretch \(mm(stretch))")
    }

    // A swinging ball settles in a few swings once the hand is still.
    let w2 = makeWorld()
    let grip = hold(w2, origin: Vec2(0.75, 0.8), angle: 0)
    w2.setBall(center: w2.kenStringAnchor + Vec2(0.43 * sin(1.0), -0.43 * cos(1.0)), angle: 1.0)
    w2.resetRope()
    func amplitude(_ seconds: Double) -> Double {
        var peak = 0.0
        var t = 0.0
        while t < seconds {
            w2.run(seconds: 0.02, hand: grip)
            t += 0.02
            peak = max(peak, abs(atan2(w2.ballCenter.x - w2.kenStringAnchor.x, w2.kenStringAnchor.y - w2.ballCenter.y)))
        }
        return peak
    }
    let first = amplitude(1.4)
    _ = amplitude(2.8)
    let later = amplitude(1.4)
    _ = amplitude(7)
    let last2 = amplitude(1.4)
    check("a swing dies down in a few seconds", later < 0.55 * first && last2 < 0.12 * first,
          "released at \(fmt(first * 57.3, 0))°: \(fmt(later * 57.3, 0))° after 4 s, \(fmt(last2 * 57.3, 0))° after 12 s")

    // The pointer jumps 60 cm; the hand gets there like an arm, not a teleport.
    let w3 = makeWorld()
    let start = hold(w3, origin: Vec2(0.4, 0.6), angle: 0)
    w3.setBall(center: w3.kenDesignPoint(0, KenDesign.tipY - BallDesign.bottomY + 0.2), angle: 0)
    w3.resetRope()
    w3.run(seconds: 0.5, hand: start)
    let target = start + Vec2(0.6, 0)
    var peakA = 0.0, peakV = 0.0, arrive = -1.0, overshoot = 0.0
    var lastV = w3.ken.vel
    let dt = 1.0 / 120
    for i in 0..<180 {
        w3.advance(dt: dt, hand: target)
        peakA = max(peakA, (w3.ken.vel - lastV).length / dt)
        peakV = max(peakV, w3.ken.vel.length)
        lastV = w3.ken.vel
        let x = w3.kenDesignPoint(0, -60).x
        overshoot = max(overshoot, x - target.x)
        if arrive < 0 && abs(x - target.x) < 0.005 { arrive = Double(i + 1) * dt }
    }
    check("the hand moves like an arm", peakA < 2 * abs(w3.gravity.y) * 1.9 && peakV < w3.armMaxSpeed * sqrt(abs(w3.gravity.y) / 9.81) * 1.1 && arrive > 0.16 && arrive < 0.6 && overshoot < 0.02,
          "60 cm in \(fmt(arrive, 2)) s, peak \(fmt(peakA / 9.81, 1)) g and \(fmt(peakV, 1)) m/s, overshoot \(mm(overshoot))")
}

print("— toss and flip")
do {
    /// Tosses the held ken and reports whether it came back to the hand.
    func flip(direction: Int, angle: Double = 0, setup: (KendamaWorld) -> Void, name: String, mustCatch: Bool, seat: Vec2? = nil) {
        let w = makeWorld()
        let hand = hold(w, origin: Vec2(0.75, 0.6), angle: angle)
        setup(w)
        w.resetRope()
        w.run(seconds: 1.0, hand: hand)
        let before = w.ken.angle
        let tossed = w.toss(direction: direction)
        var apex = 0.0, flight = 0.0, caughtAt = -1.0
        var released = false
        var nearest = Double.infinity, nearestTurn = 0.0
        let dt = 1.0 / 120
        let trace = ProcessInfo.processInfo.environment["KD_TRACE"] != nil
        for i in 0..<240 {
            w.advance(dt: dt, hand: hand)
            apex = max(apex, w.kenDesignPoint(0, -60).y - hand.y)
            if w.grabbed == nil { released = true }
            if released && caughtAt < 0 && w.grabbed == .ken { caughtAt = Double(i + 1) * dt }
            if w.tossInFlight { flight = Double(i + 1) * dt }
            if released && caughtAt < 0 && Double(i) * dt > 0.25 {
                let d = (w.kenDesignPoint(0, -60) - hand).length
                if d < nearest { nearest = d; nearestTurn = (w.ken.angle - before) * 57.3 }
            }
            if trace && i % 3 == 0 && i < 110 {
                let b = ballInKen(w)
                print("   t=\(fmt(Double(i + 1) * dt, 3)) held \(w.grabbed != nil) ken y \(fmt((w.kenOrigin.y - 0.6) * 1000, 0)) angle \(fmt(w.ken.angle * 57.3, 0))° | ball world (\(fmt((w.ballCenter.x - 0.75) * 1000, 0)), \(fmt((w.ballCenter.y - 0.6) * 1000, 0))) v (\(fmt(w.ball.vel.x, 2)), \(fmt(w.ball.vel.y, 2))) in ken (\(fmt(b.x, 0)), \(fmt(b.y, 0))) front \(w.ballInFront)")
            }
        }
        let turned = w.ken.angle - before
        let landed = seat.map { (ballInKen(w) - $0).length < 2.5 } ?? true
        let ok = tossed && w.ken.pos.isFinite && w.ball.pos.isFinite && landed
            && (!mustCatch || (caughtAt > 0.2 && caughtAt < 0.8 && abs(turned - Double(direction) * 2 * Double.pi) < 0.05
                && (w.kenDesignPoint(0, -60) - hand).length < 0.004))
        let b = ballInKen(w)
        check(name, ok, (caughtAt > 0
              ? "rose \(mm(apex)), caught after \(fmt(caughtAt, 2)) s having turned \(fmt(turned * 57.3, 0))°"
              : "rose \(mm(apex)), not caught (in the air \(fmt(flight, 2)) s, turned \(fmt(turned * 57.3, 0))°, came within \(mm(nearest)) of the hand at \(fmt(nearestTurn, 0))°)")
              + "; ball ends at (\(fmt(b.x, 0)), \(fmt(b.y, 0))) mm")
    }
    flip(direction: 1, setup: { w in w.setBall(center: w.kenStringAnchor + Vec2(0, -0.43), angle: 0) },
         name: "a free toss flips the ken once and the hand catches it (ball hanging)", mustCatch: true)
    flip(direction: -1, setup: { w in w.setBall(center: w.kenStringAnchor + Vec2(0, -0.43), angle: 0) },
         name: "and the other way", mustCatch: true)
    for swing in [0.5, -0.9, 1.3] {
        flip(direction: 1, setup: { w in w.setBall(center: w.kenStringAnchor + Vec2(0.43 * sin(swing), -0.43 * cos(swing)), angle: swing) },
             name: "with the ball swinging (released at \(fmt(swing * 57.3, 0))°)", mustCatch: true)
    }
    flip(direction: 1, setup: { w in w.setStringLength(0.60); w.setBall(center: Vec2(0.75 - 0.26, 0.03), angle: 1) },
         name: "with the ball on the floor at the end of its string (a lower, quicker flip)", mustCatch: true)
    flip(direction: 1, setup: { w in w.setBall(center: Vec2(0.75 + 0.2, 0.03), angle: 1) },
         name: "with the ball lying on the floor", mustCatch: true)
    let spikeSeat = Vec2(0, KenDesign.tipY - BallDesign.bottomY)
    let cupSeat = Vec2(KenDesign.bigCupCenterX + KenDesign.cupRadius - BallDesign.radius, 0)
    flip(direction: 1, setup: { w in w.setBall(center: w.kenDesignPoint(0, spikeSeat.y + 0.2), angle: 0) },
         name: "ken flip from the spike: ball popped, ken flipped under it, ball lands back on", mustCatch: true, seat: spikeSeat)
    flip(direction: -1, setup: { w in w.setBall(center: w.kenDesignPoint(0, spikeSeat.y + 0.2), angle: 0) },
         name: "ken flip from the spike, other way", mustCatch: true, seat: spikeSeat)
    flip(direction: 1, angle: -Double.pi / 2, setup: { w in w.setBall(center: w.kenDesignPoint(cupSeat.x, 0) + Vec2(0, 0.001), angle: 2.3) },
         name: "ken flip from the big cup", mustCatch: true, seat: cupSeat)
    flip(direction: -1, angle: -Double.pi / 2, setup: { w in w.setBall(center: w.kenDesignPoint(cupSeat.x, 0) + Vec2(0, 0.001), angle: 2.3) },
         name: "ken flip from the big cup, other way", mustCatch: true, seat: cupSeat)

    // Move the hand away and it is not caught: it falls, and the hold ends.
    let w = makeWorld()
    let hand = hold(w, origin: Vec2(0.75, 0.6), angle: 0)
    w.setBall(center: w.kenStringAnchor + Vec2(0, -0.43), angle: 0)
    w.resetRope()
    w.run(seconds: 1.0, hand: hand)
    w.toss()
    for _ in 0..<240 { w.advance(dt: 1.0 / 120, hand: hand + Vec2(0.4, 0)) }
    check("a toss is missed if the hand moves away", w.grabbed == nil && !w.tossInFlight && w.ken.pos.y < 0.3,
          "ken ended \(mm(w.ken.pos.y)) above the floor")
}

print("— calm string")
do {
    /// Sharpest turn at any joint of the string, and the largest frame-to-frame
    /// jump of any bit of it, while the toy is carried about.
    func carry(angle: Double, seat: Vec2, ballAngle: Double) -> (kink: Double, jump: Double) {
        let w = makeWorld()
        let start = hold(w, origin: Vec2(0.75, 0.6), angle: angle)
        w.setBall(center: w.kenDesignPoint(seat.x, seat.y) + Vec2(0, 0.002), angle: ballAngle)
        w.resetRope()
        w.run(seconds: 1.5, hand: start)
        var kink = 0.0, jump = 0.0
        var last = w.rope.points
        let dt = 1.0 / 120
        for i in 0..<Int(5 / dt) {
            let t = Double(i) * dt
            let ease = min(1, t / 0.8)  // start moving gradually, as a hand does
            w.advance(dt: dt, hand: start + Vec2(0.15 * sin(2 * Double.pi * 0.7 * t), 0.04 * sin(2 * Double.pi * 1.4 * t)) * ease)
            let p = w.rope.points
            for j in 1..<(p.count - 1) {
                let u = p[j] - p[j - 1], v = p[j + 1] - p[j]
                kink = max(kink, abs(atan2(cross(u, v), dot(u, v))))
                jump = max(jump, (p[j] - last[j]).length)
            }
            last = p
        }
        return (kink, jump)
    }
    let d = KenDesign.cupRadius - BallDesign.radius
    let onSpike = carry(angle: 0, seat: Vec2(0, KenDesign.tipY - BallDesign.bottomY), ballAngle: 0)
    let inCup = carry(angle: -Double.pi / 2, seat: Vec2(KenDesign.bigCupCenterX + d, 0), ballAngle: 2.3)
    check("slack string hangs in curves, never creases", onSpike.kink < 1.0 && inCup.kink < 1.0,
          "sharpest joint \(fmt(onSpike.kink, 2)) rad on the spike, \(fmt(inCup.kink, 2)) rad in the cup (a crease is ~3)")
    // The hand peaks at about 0.75 m/s = 6 mm per frame; the string may trail
    // and swing but must not snap about faster than a few times that.
    check("and does not whip", onSpike.jump < 0.02 && inCup.jump < 0.02,
          "fastest bit of string moved \(mm(onSpike.jump)) / \(mm(inCup.jump)) in one frame")
}

print("— settling: 60 random drops must all come to rest")
do {
    var seed: UInt64 = 0x2545F4914F6CDD1D
    func rand() -> Double {
        seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17
        return Double(seed % 1_000_000) / 1_000_000
    }
    var times: [Double] = []
    var stuck = 0
    var worstDetail = ""
    for _ in 0..<60 {
        let w = makeWorld()
        w.setKen(origin: Vec2(0.4 + rand() * 0.7, 0.25 + rand() * 0.5), angle: rand() * 6.28,
                 vel: Vec2(rand() * 2 - 1, rand() * 2 - 1), angVel: rand() * 20 - 10)
        let dir = rand() * 6.28
        w.setBall(center: w.kenStringAnchor + Vec2(cos(dir), abs(sin(dir))) * (0.1 + rand() * 0.25), angle: rand() * 6.28,
                  vel: Vec2(rand() * 2 - 1, rand() * 2 - 1), angVel: rand() * 30 - 15)
        w.resetRope()
        var t = 0.0
        while t < 40 && !w.isSleeping {
            w.run(seconds: 0.25)
            t += 0.25
        }
        if w.isSleeping {
            times.append(t)
        } else {
            stuck += 1
            worstDetail = "ken v \(fmt(w.ken.vel.length, 4)) w \(fmt(w.ken.angVel, 4)), ball v \(fmt(w.ball.vel.length, 4)) w \(fmt(w.ball.angVel, 4)), ball height \(mm(w.ballCenter.y)), rope \(fmt(w.ropeSpeedForDiagnostics, 4))"
        }
    }
    times.sort()
    check("all asleep within 40 s", stuck == 0,
          "\(stuck) never settled; median \(fmt(times[times.count / 2], 1)) s, slowest \(fmt(times.last ?? 0, 1)) s \(worstDetail)")
}

print("— depth")
for offset in [0.0, 0.18] {
    let w = makeWorld()
    let hand = hold(w, origin: Vec2(0.75, 0.6), angle: 0)
    w.setBall(center: w.kenStringAnchor + Vec2(0, -0.43), angle: 0)
    w.resetRope()
    w.run(seconds: 1, hand: hand)
    w.toss()
    w.moveInDepth(by: offset)
    for _ in 0..<180 { w.advance(dt: 1.0 / 120, hand: hand) }
    check("a flip requires the hand to return at the right depth",
          !w.tossInFlight && (w.grabbed == .ken) == (offset == 0), "hand moved \(mm(offset))")
}
do {
    let w = makeWorld()
    let hand = hold(w, origin: Vec2(0.75, 0.6), angle: 0)
    w.setBall(center: w.kenStringAnchor + Vec2(0.23, -0.12), angle: 0)
    w.moveInDepth(by: 0.09)
    w.run(seconds: 0.05, hand: hand)
    let start = w.ken.z
    w.toss()
    for _ in 0..<12 { w.advance(dt: 1.0 / 120, hand: hand) }
    check("a moving throw carries depth momentum", w.ken.z > start + 0.05,
          "travelled \(mm(w.ken.z - start))")
}
do {
    for z in [0.0, -0.09, 0.09] {
        let w = makeWorld()
        w.setKen(origin: Vec2(0.75, 0.4), angle: 0)
        w.setPinned(.ken, true)
        let start = w.kenOrigin + Vec2(0, 0.16)
        w.setBall(center: start, angle: 0)
        w.beginGrab(.ball, at: start)
        w.moveInDepth(by: z)
        w.run(seconds: 0.6, hand: start)
        check("grip reaches requested depth", abs(w.ball.z - z) < 0.001, mm(w.ball.z))
        w.endGrab()
        // Allow the centred ball to finish bouncing. Measure the misses
        // during free fall, before the tether redirects them.
        w.run(seconds: z == 0 ? 1.0 : 0.25)
        let y = ballInKen(w).y
        check("only a centred drop catches the spike", z == 0 ? abs(y-44) < 3 : y < -100,
              "depth \(mm(z)), ball height \(fmt(y, 1)) mm")
        w.resetStanding(x: 0.75)
        check("standing resets depth", !w.manualDepth && w.ball.z == 0 && w.ken.z == 0, mm(w.ball.z))
    }
}
do {
    let w = makeWorld()
    w.setKen(origin: Vec2(0.75, 0.6), angle: 0)
    w.setPinned(.ken, true)
    let start = w.kenOrigin + Vec2(0, -0.35)
    w.setBall(center: start, angle: 0)
    w.beginGrab(.ball, at: start)
    w.moveInDepth(by: 0.27)
    w.run(seconds: 0.8, hand: start)
    let span = hypot((w.ballStringAnchor - w.kenStringAnchor).length, w.ball.z - w.ken.z)
    check("depth loads the tether", w.ball.z > 0.15 && abs(span - w.stringLength) < 0.01, mm(span))
    let handle = w.kenDesignPoint(0, -60)
    w.run(seconds: 1.2, hand: handle)
    w.moveInDepth(by: -0.27)
    w.run(seconds: 0.6, hand: handle)
    let gap = w.ball.z - w.ken.z
    check("the handle blocks a ball pushed back in depth", (0.037...0.041).contains(gap), mm(gap))
}

print("— keyboard tricks")
do {
    let d = KenDesign.cupRadius - BallDesign.radius
    let base = Vec2(0, KenDesign.baseCupCenterY + d)
    let big = Vec2(KenDesign.bigCupCenterX + d, 0)
    let spike = Vec2(0, KenDesign.tipY - BallDesign.bottomY)
    func play(_ keys: String, _ landing: Vec2, _ angle: Double, _ name: String, _ combo: String) {
        let w = makeWorld()
        let hand = hold(w, origin: Vec2(0.75, 0.55), angle: 0)
        w.setBall(center: w.kenDesignPoint(spike.x, spike.y), angle: 0)
        w.resetRope()
        if keys.contains("Q") { w.changeGrip(.ball) }
        if keys.contains("C") { w.changeGrip(.candle) }
        for _ in 0..<60 { w.advance(dt: 1.0 / 120, hand: hand) }
        if keys.contains("C") {
            // Start a candle pop with the ball resting on the base cup.
            w.setBall(center: w.kenDesignPoint(base.x, base.y), angle: 0)
            w.resetRope()
            w.run(seconds: 0.4, hand: hand)
        }
        w.pop()
        w.strike()
        w.cushion()
        let ignoredEarly = !w.strikeReady && !w.cushioned
        var hit = false, inverted = false, gave = false
        var landings = 0
        // The grip is 60 mm below the crosspiece. After a clockwise
        // turn, move the hand left to put the big cup under the launch.
        var catchHand = keys.contains("D") && !keys.contains("DD") && !keys.contains("E")
            ? hand - Vec2(0.060, 0) : hand
        for i in 0..<252 {
            if i == 12 && keys.contains(" ") { w.flipKen(direction: 1) }
            if i == 22 && keys.contains("D") { w.turnQuarter(-1) }
            if i == 21 && keys.contains("  ") { w.flipKen(direction: 1) }
            if i == 35 && keys.contains("DD") { w.turnQuarter(-1) }
            if i == 43 && keys.contains("E") { w.toggleLanding() }
            if i == 49 && keys.contains("F") { w.strike() }
            if i == 74 && keys.contains("X") { w.cushion(); gave = w.cushioned }
            w.advance(dt: 1.0 / 120, hand: i < 32 ? hand : catchHand)
            let contacts = w.drainImpacts()
            if contacts.contains(where: { $0.isLanding }) {
                landings += 1
                if landing == spike {
                    let pivot = w.lastLanding?.pivot ?? .zero
                    let gap = (pivot - Vec2(0, KenDesign.spikeBaseY * 0.001)).length
                    check("\(name) compresses at the spike seam", gap < 1e-6, mm(gap))
                    let approach = w.lastLanding?.approach ?? .zero
                    check("\(name) takes the load straight down", approach.normalized.y < -0.99,
                          "approach (\(fmt(approach.x)), \(fmt(approach.y))) m/s")
                }
            }
            if !hit && (60...73).contains(i) && contacts.contains(where: { $0.kind == .ballKen }) {
                hit = true
                if keys == "WDFX" {
                    // Follow the real rebound with the hand.
                    catchHand.x += w.ball.vel.x * 2 * w.ball.vel.y / abs(w.gravity.y)
                }
            }
            if w.downspiking && cos(w.ken.angle) < -0.98 && (ballInKen(w) - spike).length < 3 { inverted = true }
        }
        let p = ballInKen(w)
        let grip: TrickGrip = keys.contains("Q") ? .ball : keys.contains("C") ? .candle : .handle
        // The candle can turn either way to get upside down. Flip tests
        // deliberately check the full signed angle, including revolutions.
        let actual = grip == .candle ? abs(w.ken.angle) : w.ken.angle
        let ok = w.grabbed == (grip == .ball ? .ball : .ken) && w.trickGrip == grip
            && w.popProgress == nil && !w.tossInFlight && ignoredEarly
            && (p - landing).length < 3 && abs(actual - angle) < 0.06
            && (!keys.contains("X") || gave) && (!keys.contains("F") || (keys == "WDDF" ? inverted : hit))
        check(name, ok, "ball (\(fmt(p.x, 1)), \(fmt(p.y, 1))) mm, ken \(fmt(w.ken.angle, 2)) rad")
        check("\(name) combo", w.comboText == combo, w.comboText)
        // WDFX seats on the big cup twice, once to launch the rebound.
        check("\(name) gives one impact per catch", landings == (keys == "WDFX" ? 2 : 1)
              && w.lastLanding != nil, "\(landings) landing(s)")
        let held = w.lastLanding?.held ?? 0
        let expected = (keys == "WDDF" ? 4.0 : 2.0) / 60
        check("\(name) holds the final contact pose", abs(held - expected) < 0.001,
              "\(fmt(held * 1000, 1)) ms")
    }
    play("W", spike, 0, "pop alone", "Spike")
    play("W D", big, 1.5 * .pi, "turn during a flip into big cup", "Ken Flip → Big Cup")
    play("W  ", spike, 4 * .pi, "buffered double flip", "Double Ken Flip → Spike")
    play("WDEX", Vec2(-41, KenDesign.baseY), -.pi / 2, "handle stall", "Handle Stall")
    play("WDE", Vec2(-41, KenDesign.baseY), -.pi / 2, "uncushioned handle stall", "Handle Stall")
    play("WDDF", spike, 0, "downspike enters from above and scoops upright", "Downspike")
    play("QWFX", base, 0, "tap the airborne handle into lighthouse", "Ken Tap → Lighthouse")
    play("CWX", base, .pi, "candle", "Candle")
    play("QWX", base, 0, "lighthouse", "Lighthouse")
    play("WDFX", big, -.pi / 2, "strike the ball and catch the rebound", "Tap → Big Cup")

    let w = makeWorld()
    let hand = hold(w, origin: Vec2(0.75, 0.6), angle: 0)
    w.setBall(center: w.kenDesignPoint(0, spike.y), angle: 0)
    w.resetRope()
    w.run(seconds: 0.3, hand: hand)
    let start = w.ken.pos
    w.flipKen(direction: -1)
    let independent = w.flippingKen && !w.tossInFlight && w.popProgress == nil && w.ball.vel.y < 0.1
    var drift = 0.0
    var held = true
    for frame in 1...120 {
        w.advance(dt: 1.0 / 120, hand: hand)
        if w.flippingKen { drift = max(drift, (w.ken.pos - start).length) }
        held = held && w.grabbed == .ken
        if frame == 16 {
            check("a held flip finishes within 133 ms", !w.flippingKen && abs(w.ken.angle + 2 * .pi) < 0.05,
                  "angle \(fmt(w.ken.angle)) rad")
        }
    }
    check("Space spins in place without releasing the ken", independent && held && drift < 0.003
          && !w.flippingKen && abs(w.ken.angle + 2 * .pi) < 0.07, "centre drift \(mm(drift))")
    check("Space alone lets the ball fall", independent && w.grabbed == .ken
          && w.ballCenter.y < hand.y - 0.2, "ball height \(mm(w.ballCenter.y))")
    // Buffer two pops from a seated start.
    w.setBall(center: w.kenDesignPoint(0, spike.y), angle: 0)
    w.resetRope()
    w.run(seconds: 0.4, hand: hand)
    w.pop()
    for _ in 0..<38 { w.advance(dt: 1.0 / 60, hand: hand) }
    w.pop(charge: 1)
    // Two frames of hit stop, then the same 18 frames of active play.
    let queuedAt = w.time
    for _ in 0..<20 { w.advance(dt: 1.0 / 60, hand: hand) }
    check("the queued pop waits through the catch", abs(w.time - queuedAt - 0.30) < 0.001,
          "\(fmt(w.time - queuedAt)) s of active play")
    check("the queued pop keeps its charge", (0.19...0.23).contains(w.popProgress ?? 0), "progress \(fmt(w.popProgress ?? 0))")
    w.endGrab()
    check("release clears queued actions", w.popProgress == nil && w.grabbed == nil && !w.tossInFlight, "")
}

print("— combo chains")
do {
    let w = makeWorld()
    let hand = Vec2(0.75, 0.55)
    w.resetInHand(at: hand)
    w.pop()
    w.flipKen(direction: 1)
    w.flipKen(direction: 1)
    w.run(seconds: 0.16, hand: hand)
    check("a buffered flip waits for completion", w.comboCount == 1 && w.comboText == "Ken Flip", w.comboText)
    w.flipKen(direction: 1)
    w.run(seconds: 0.50, hand: hand)
    check("three finished flips share one name", w.comboCount == 3 && w.comboText == "Triple Ken Flip", w.comboText)
    w.pop()
    w.run(seconds: 0.95, hand: hand)
    check("a buffered pop extends the combo through both catches",
          w.comboCount == 5 && w.comboText == "Triple Ken Flip → Double Spike", w.comboText)
    w.pop()
    w.flipKen(direction: -1)
    w.run(seconds: 0.26, hand: hand)
    check("the opposite direction has its own name",
          w.comboCount == 6 && w.comboText.hasSuffix("→ Reverse Ken Flip"), w.comboText)
    for _ in 0..<105 { w.advance(dt: 1 / 120, hand: hand + Vec2(0.16, 0)) }
    check("a missed pop clears the chain", w.comboCount == 0 && w.comboText.isEmpty, w.comboText)

    w.resetInHand(at: hand)
    w.pop()
    w.run(seconds: 0.9, hand: hand)
    check("a new catch starts fresh", w.comboCount == 1 && w.comboText == "Spike", w.comboText)
    w.run(seconds: 2.6, hand: hand)
    check("a resting ball earns no repeats and the text expires", w.comboCount == 0 && w.comboText.isEmpty, w.comboText)
    w.pop()
    w.changeGrip(.ball)
    w.run(seconds: 0.5, hand: hand)
    let swapped = w.comboText == "Juggle"
    w.endGrab()
    check("releasing mid-juggle clears the combo", swapped && w.comboCount == 0 && w.comboText.isEmpty, w.comboText)
}

print("— yank spike")
do {
    let hand = Vec2(0.75, 0.55)
    for (length, gravity) in [(0.40, 22.0), (0.20, 22.0), (0.60, 9.81)] {
        let w = KendamaWorld(minX: 0, maxX: 1.5, floorY: 0, stringLength: length)
        w.gravity = Vec2(0, -gravity)
        w.resetInHand(at: hand)
        w.run(seconds: 0.25, hand: hand)
        let start = w.ballCenter
        let idle = !w.yank() && !w.yanking && !w.yankQueued && w.popProgress == nil
        w.pop(charge: 1)
        let accepted = idle && w.yank() && w.yankQueued && !w.yank() && w.ballCenter == start
        var rising = false, taut = false, returned = false
        var stretch = 0.0, peak = 0.0
        // A seated finish by itself could also mean the ball never left.
        for _ in 0..<1400 {
            w.advance(dt: 0.001, hand: hand)
            peak = max(peak, w.ballCenter.y - start.y)
            stretch = max(stretch, w.tetherOverstretch)
            if w.ball.vel.y > 0.1 { rising = true }
            if rising && w.tetherTension(h: 1 / w.substepHz) > 1 { taut = true }
            if taut && w.ball.vel.y < -1 { returned = true }
        }
        let error = (ballInKen(w) - Vec2(0, KenDesign.tipY - BallDesign.bottomY)).length
        check("S requires W, pulls taut and re-spikes with a \(mm(length)) cord",
              accepted && returned && peak > length * 0.35 && stretch < length * 0.02
              && !w.yanking && w.grabbed == .ken && error < 2,
              "rise \(mm(peak)), stretch \(mm(stretch)), seat error \(fmt(error)) mm")
    }
    let w = makeWorld()
    for (charge, timing, juggle) in [(0.0, 0.05, false), (0.0, 0.5, false), (1.0, 0.62, false), (1.0, 0.4, true)] {
        w.resetInHand(at: hand)
        w.run(seconds: 0.25, hand: hand)
        w.pop(charge: charge)
        let duration = 0.70 + 0.30 * charge
        if juggle {
            for _ in 0..<2 {
                w.run(seconds: duration * 0.7, hand: hand)
                w.changeGrip(.ball)
            }
        }
        w.run(seconds: timing * duration, hand: hand)
        let before = w.ball
        let accepted = w.yank() && !w.yank() && w.ball.pos == before.pos && w.ball.vel == before.vel
        let buffered = w.yankQueued == (timing < KendamaWorld.yankWindow.lowerBound)
        var pulled = false, paused = 0, landings = 0
        for ms in 1...900 {
            let beforeStep = w.time
            w.advance(dt: 0.001, hand: hand)
            if w.time == beforeStep { paused += 1 }
            if w.drainImpacts().contains(where: { $0.isLanding }) { landings += 1 }
            if w.yanking && w.ken.vel.y < 0 && w.tetherTension(h: 1 / w.substepHz) > 1 { pulled = true }
            if charge == 0 && timing == 0.5 && ms == 50 {
                check("the yank loads the string within 50 ms", pulled && w.ball.vel.y < -1,
                      "ball velocity \(fmt(w.ball.vel.y)) m/s")
            }
        }
        check("a landed yank holds for four frames at 60 Hz", (65...68).contains(paused), "\(paused) ms")
        check("yank combo", w.comboText == (juggle ? "Double Juggle → Yank Spike" : "Yank Spike"), w.comboText)
        check("yank recovery stays quiet", landings == 1 && w.lastLanding?.strength == 1, "\(landings) landing(s)")
        let approach = w.lastLanding?.approach ?? .zero
        check("the yank follows the falling ball", approach.normalized.y < -0.95,
              "approach (\(fmt(approach.x)), \(fmt(approach.y))) m/s")
        let error = (ballInKen(w) - Vec2(0, KenDesign.tipY - BallDesign.bottomY)).length
        check("W → \(juggle ? "Q → Q → " : "")S at \(Int(timing * 100))% uses the existing flight",
              accepted && buffered && pulled && !w.yanking && !w.yankQueued && w.popProgress == nil && error < 2,
              "charge \(charge), tension \(pulled), seat error \(fmt(error)) mm")
    }
    w.resetInHand(at: hand)
    w.pop()
    w.run(seconds: 0.60, hand: hand)
    let uninterrupted = !w.yank() && w.popProgress != nil
    w.cushion()
    check("a late S leaves the soft catch available", uninterrupted && w.cushioned, "")
    w.resetInHand(at: hand)
    w.pop()
    w.changeGrip(.ball)
    check("S respects a queued grip change", !w.yank() && w.swapQueued, "")
    w.resetInHand(at: hand)
    w.pop()
    w.yank()
    w.resetInHand(at: hand)
    w.setBall(center: hand - Vec2(0, 0.28), angle: 0)
    check("reset clears a buffered yank and a loose ball cannot start one", !w.yankQueued && !w.yank(), "")
    func startYank() -> Bool {
        w.resetInHand(at: hand)
        w.pop()
        w.run(seconds: 0.30, hand: hand)
        return w.yank() && w.yanking
    }
    let started = startYank()
    for _ in 0..<100 { w.advance(dt: 0.01, hand: hand + Vec2(0.17, 0)) }
    check("moving the ken out of line can miss a yank spike",
          started && !w.yanking && (w.ballCenter - w.kenOrigin).length > 0.1, "")
    let beforeReset = startYank()
    w.resetInHand(at: hand)
    let reset = beforeReset && !w.yanking
    let beforeRelease = startYank()
    w.endGrab()
    check("reset and release cancel the yank stroke", reset && beforeRelease && !w.yanking && w.grabbed == nil, "")
}

print("— seated grip turns")
do {
    let w = makeWorld()
    let hand = Vec2(0.75, 0.49)
    let gap = KenDesign.cupRadius - BallDesign.radius
    let seats = [Vec2(0, KenDesign.tipY - BallDesign.bottomY), Vec2(KenDesign.bigCupCenterX + gap, 0),
                 Vec2(0, KenDesign.baseCupCenterY + gap), Vec2(KenDesign.smallCupCenterX - gap, 0)]
    for (face, seat) in seats.enumerated() {
        let angle = -Double(face) * .pi / 2
        _ = hold(w, origin: hand + Rot(angle).apply(Vec2(0, 0.060)), angle: angle)
        w.setBall(center: w.kenDesignPoint(seat.x, seat.y), angle: 0)
        w.resetRope()
        w.run(seconds: 0.2, hand: hand)
        for target in [BodyID.ball, .ken] {
            let start = w.ken.angle
            let accepted = w.changeGrip(.ball)
            var worst = 0.0, sideways = false
            for _ in 0..<72 {
                w.advance(dt: 1.0 / 120, hand: hand)
                worst = max(worst, (ballInKen(w) - seat).length)
                if abs(cos(w.ken.angle - start)) < 0.2 { sideways = true }
            }
            let grip = target == .ball ? w.ballCenter : w.kenDesignPoint(0, -60)
            check("Q turns face \(face) into \(target) grip without a new landing",
                  accepted && w.grabbed == target && sideways && cos(w.ken.angle - start) < -0.99
                  && worst < 3 && (grip - hand).length < 0.005 && w.lastLanding == nil,
                  "peak seat error \(fmt(worst)) mm")
        }
    }
    w.resetInHand(at: hand)
    w.changeGrip(.candle)
    w.run(seconds: 0.4, hand: hand)
    w.setBall(center: w.kenDesignPoint(0, seats[2].y), angle: 0)
    w.resetRope()
    check("candle switches grips without turning the pair", w.changeGrip(.ball)
          && w.grabbed == .ball && w.swapPivot == nil, "")
    w.resetInHand(at: hand)
    w.changeGrip(.ball)
    w.pop(charge: 1)
    w.run(seconds: 0.19, hand: hand)
    let waiting = w.popProgress == nil && cos(w.ken.angle) < -0.99
    w.run(seconds: 0.04, hand: hand)
    let clearing = w.kenOrigin.y > w.ballCenter.y + 0.05 && cos(w.ken.angle) < -0.99
    w.run(seconds: 0.85, hand: hand)
    w.cushion()
    w.run(seconds: 0.5, hand: hand)
    check("quick Q W preserves charge, clears the spike and lands lighthouse",
          waiting && clearing && w.cushioned && w.grabbed == .ball && (ballInKen(w) - seats[2]).length < 3,
          "seat error \(fmt((ballInKen(w) - seats[2]).length)) mm")
    let turned = w.changeGrip(.ball) && w.swapPivot != nil
    w.run(seconds: 0.4, hand: hand)
    check("Q flips lighthouse back to handle grip with the ball on the base cup",
          turned && w.grabbed == .ken && cos(w.ken.angle) < -0.99 && (ballInKen(w) - seats[2]).length < 3,
          "seat error \(fmt((ballInKen(w) - seats[2]).length)) mm")
    w.resetInHand(at: hand)
    w.changeGrip(.ball)
    w.pop()
    w.endGrab()
    w.run(seconds: 0.3)
    check("dropping mid-turn cancels the buffered pop", w.grabbed == nil && w.popProgress == nil && w.swapPivot == nil, "")
}

print("— landing selection")
do {
    let w = makeWorld()
    let hand = Vec2(0.75, 0.49)
    for side in [1, -1] {
        w.resetInHand(at: hand)
        w.pop()
        w.toggleLanding()
        w.run(seconds: 0.25, hand: hand)
        w.turnQuarter(-side)
        w.turnQuarter(side)
        w.run(seconds: 0.36, hand: hand)
        w.cushion()
        w.run(seconds: 0.55, hand: hand)
        let p = ballInKen(w)
        let x = -Double(side) * KenDesign.saradoHalfLength
        let height = p.y - KenDesign.saradoRadius(x)
        check("spike E then \(side > 0 ? "A" : "D") seats the hole between the cup and spike",
              w.aimingBird && cos(w.ken.angle) > 0.99 && abs(p.x - x) < 3
              && (21...27).contains(height) && w.comboText == "Bird",
              "ball (\(fmt(p.x)), \(fmt(p.y))) mm")
        w.pop()
        w.run(seconds: 1, hand: hand)
        check("a new pop from Bird defaults to spike", w.comboText == "Bird → Spike", w.comboText)
    }
    w.resetInHand(at: hand)
    w.pop()
    w.toggleLanding()
    w.run(seconds: 0.53, hand: hand)
    let chosen = w.landingOption
    w.turnQuarter(-1)
    w.toggleLanding()
    let locked = !w.canSelectLanding && w.landingOption == chosen
    w.run(seconds: 0.45, hand: hand)
    check("spike E alone chooses a side and holds without X after the window closes",
          locked && w.aimingBird && !w.cushioned && w.comboText == "Bird" && abs(ballInKen(w).x) > 30, "")
    w.resetInHand(at: hand)
    w.pop()
    w.toggleLanding()
    w.turnQuarter(-1)
    w.toggleLanding()
    w.run(seconds: 1, hand: hand)
    check("a second E cancels either side back to spike", !w.aimingAtRim && w.comboText == "Spike", w.comboText)
    w.resetInHand(at: hand)
    w.pop()
    w.turnQuarter(-1)
    w.turnQuarter(-1)
    w.toggleLanding()
    check("the bottom cup has no E option", !w.canSelectLanding && !w.canLaunchAlternate && w.landingOption == nil, "")
    w.resetInHand(at: hand)
    w.pop()
    w.toggleLanding()
    w.rotateHand(by: -.pi / 2)
    let cleared = w.landingOption == nil
    w.toggleLanding()
    let stall = w.landingOption == .stall
    w.turnHandNotch(-1)
    w.turnHandNotch(-1)
    check("wrist turns clear the previous face's alternate", cleared && stall && !w.canSelectLanding
          && w.landingOption == nil, "")
    w.resetInHand(at: hand)
    w.pop()
    w.changeGrip(.ball)
    w.toggleLanding()
    let queued = w.alternateQueued && !w.aimingAirplane
    w.run(seconds: 0.54, hand: hand)
    let applied = w.juggling && w.aimingAirplane && !w.alternateQueued
    w.run(seconds: 0.9, hand: hand)
    check("early W Q E applies airplane to the incoming grip for one pop",
          queued && applied && !w.aimingAirplane && w.grabbed == .ball && abs(ballInKen(w).y - 44) < 3, "")
    w.pop()
    w.run(seconds: 0.18, hand: hand)
    w.toggleLanding()
    w.run(seconds: 0.18, hand: hand)
    w.toggleLanding()
    w.run(seconds: 0.25, hand: hand)
    w.cushion()
    w.run(seconds: 0.5, hand: hand)
    let base = KenDesign.baseCupCenterY + KenDesign.cupRadius - BallDesign.radius
    check("a second E restores lighthouse", !w.aimingAirplane && abs(ballInKen(w).y - base) < 3, "")
    w.changeGrip(.ball)
    w.pop()
    w.toggleLanding()
    check("Q from lighthouse queues a base-cup pop without E", !w.canLaunchAlternate && !w.alternateQueued, "")
    w.run(seconds: 1.3, hand: hand)
    check("the base cup remains the default", w.grabbed == .ken && abs(ballInKen(w).y - base) < 3, "")
}

print("— moving rim stalls")
do {
    let w = makeWorld()
    let hand = Vec2(0.75, 0.49)
    for side in [-1, 1] {
        for soft in [false, true] {
            w.resetInHand(at: hand)
            w.pop(charge: 1)
            w.turnQuarter(side)
            w.run(seconds: 0.3, hand: hand)
            w.toggleLanding()
            var hits = 0
            let rim = Vec2(Double(side) * 41, KenDesign.baseY)
            // Slide through the catch and the brief pause on contact.
            for frame in 0..<170 {
                if soft && frame == 81 { w.cushion() }
                let t = clamp((Double(frame) / 120 - 0.60) / 0.22, 0, 1)
                let offset = Vec2(-0.095, 0.020) * (t * t * (3 - 2 * t))
                w.advance(dt: 1.0 / 120, hand: hand + offset)
                if w.drainImpacts().contains(where: { $0.isLanding }) { hits += 1 }
            }
            let error = (ballInKen(w) - rim).length
            check("moving stall \(side) holds with \(soft ? "late X" : "no X")",
                  hits == 1 && w.aimingAtRim && w.cushioned == soft && error < 3,
                  "\(hits) landing(s), seat error \(fmt(error)) mm")
            for _ in 0..<30 { w.advance(dt: 1.0 / 120, hand: hand + Vec2(0.20, 0)) }
            check("a sharp flick releases the stall", !w.aimingAtRim && (ballInKen(w) - rim).length > 30, "")
        }
    }
}

print("— airplane")
do {
    let w = makeWorld()
    let hand = Vec2(0.75, 0.49)
    let seat = KenDesign.tipY - BallDesign.bottomY
    for (name, charge, aim) in [("buffered", 0.0, 0.0), ("ken flip", 1.0, 0.30), ("juggle", 0.0, 0.66)] {
        w.resetInHand(at: hand)
        if name == "juggle" {
            w.pop()
            w.run(seconds: 0.48, hand: hand)
            w.changeGrip(.ball)
        } else {
            w.changeGrip(.ball)
            w.pop(charge: charge)
        }
        if aim == 0 { w.toggleLanding() }
        var aimed = aim == 0, above = false, hits = 0
        for _ in 0..<210 {
            let phase = w.popProgress ?? 0
            if !aimed && phase >= aim {
                w.toggleLanding()
                if name == "ken flip" { w.flipKen(direction: 1) }
                aimed = true
            }
            if name == "juggle" && phase >= 0.86 { w.cushion() }
            w.advance(dt: 1.0 / 120, hand: hand)
            let tip = w.kenDesignPoint(0, KenDesign.tipY) - w.ballCenter
            if phase > 0.7 && cos(w.ken.angle) < -0.98 && abs(tip.x) < 0.01 && tip.y > w.ballGeo.radius {
                above = true
            }
            if w.drainImpacts().contains(where: { $0.isLanding }) { hits += 1 }
        }
        let error = (w.kenDesignPoint(0, seat) - w.ballCenter).length
        let prefix = name == "juggle" ? "Juggle → " : name == "ken flip" ? "Ken Flip → " : ""
        check("airplane combo", w.comboText == prefix + "Airplane", w.comboText)
        check("\(name) airplane enters from above and lands once", above && hits == 1 && error < 0.003
              && w.grabbed == .ball && cos(w.ken.angle) < -0.99 && cos(w.ball.angle) < -0.99,
              "\(hits) landing(s), seat error \(mm(error))")
    }
}

print("— ball-grip caps")
do {
    let w = makeWorld()
    let hand = Vec2(0.75, 0.49)
    let gap = KenDesign.cupRadius - BallDesign.radius
    for side in [1, -1] {
        let name = side > 0 ? "Lunar" : "Small Cup Lunar"
        let seat = Vec2(side > 0 ? KenDesign.bigCupCenterX + gap : KenDesign.smallCupCenterX - gap, 0)
        for juggle in [false, true] {
            w.resetInHand(at: hand)
            if juggle {
                w.pop()
                w.changeGrip(.ball)
            } else {
                w.changeGrip(.ball)
                w.pop()
            }
            w.turnQuarter(side)
            let queued = w.alternateQueued
            var hits = 0
            for _ in 0..<200 {
                w.advance(dt: 1.0 / 120, hand: hand)
                if w.drainImpacts().contains(where: { $0.isLanding }) { hits += 1 }
            }
            let error = (ballInKen(w) - seat).length
            let title = (juggle ? "Juggle → " : "") + name
            check("\(title) lands once and holds without X", queued && hits == 1 && w.comboText == title
                  && w.grabbed == .ball && w.aimingLunar && sin(w.ken.angle) * Double(side) > 0.99 && error < 3,
                  "\(w.comboText), \(hits) landing(s), seat error \(fmt(error)) mm")
            w.changeGrip(.ball)
            w.run(seconds: 0.45, hand: hand)
            check("Q returns \(name) to the same cup in handle grip", w.grabbed == .ken
                  && !w.aimingLunar && (ballInKen(w) - seat).length < 3, "")
        }
    }
    for side in [1, -1] {
        w.resetInHand(at: hand)
        w.changeGrip(.ball)
        w.pop()
        let first: LandingOption = side > 0 ? .lunar : .smallCupLunar
        let other: LandingOption = side > 0 ? .smallCupLunar : .lunar
        var cycled = true
        for expected: LandingOption? in [first, .airplane, other, nil] {
            w.turnQuarter(side)
            cycled = cycled && w.queuedLanding == expected
        }
        w.turnQuarter(side)
        w.turnQuarter(-side)
        check("four turns or opposite turns restore queued lighthouse", cycled && !w.alternateQueued, "")
        w.turnQuarter(side)
        w.run(seconds: 0.54, hand: hand)
        w.turnQuarter(side)
        w.run(seconds: 0.16, hand: hand)
        let pitching = w.aimingAirplane && sin(w.ken.angle) * Double(side) > 0.1
        w.run(seconds: 0.60, hand: hand)
        let seat = w.kenDesignPoint(0, KenDesign.tipY - BallDesign.bottomY)
        check("two turns in direction \(side) pitch into airplane", pitching && w.comboText == "Airplane"
              && (w.ballCenter - seat).length < 0.003, w.comboText)
    }
    w.resetInHand(at: hand)
    w.changeGrip(.ball)
    w.run(seconds: 0.3, hand: hand)
    w.pop(charge: 1)
    w.toggleLanding()
    w.run(seconds: 0.51, hand: hand)
    w.turnQuarter(-1)
    w.strike()
    let switched = w.landingOption == .lunar && !w.strikeReady && !w.changeGrip(.ball)
    w.turnQuarter(-1)
    let cancelled = w.landingOption == nil
    w.run(seconds: 0.20, hand: hand)
    w.turnQuarter(1)
    w.run(seconds: 0.15, hand: hand)
    w.turnQuarter(-1)
    w.cushion()
    w.run(seconds: 0.6, hand: hand)
    check("D turns airplane to lunar then lighthouse, and late turns are ignored",
          switched && cancelled && w.landingOption == .lunar && w.cushioned && w.comboText == "Lunar",
          w.comboText)
    w.pop()
    w.run(seconds: 0.61, hand: hand)
    w.cushion()
    w.run(seconds: 0.5, hand: hand)
    let base = KenDesign.baseCupCenterY + gap
    check("a new pop from a lunar lands lighthouse", w.landingOption == nil
          && abs(ballInKen(w).y - base) < 3 && w.comboText == "Lunar → Lighthouse", w.comboText)
    w.pop()
    w.flipKen(direction: 1)
    w.turnQuarter(-1)
    w.run(seconds: 1, hand: hand)
    let flipped = w.landingOption == .smallCupLunar && w.comboText.hasSuffix("Ken Flip → Small Cup Lunar")
    w.turnQuarter(1)
    check("a wrist turn releases a flipped lunar", flipped && w.landingOption == nil, w.comboText)
}

print("— midair grip swaps")
do {
    let hand = Vec2(0.75, 0.55)
    let w = makeWorld()
    func launch(_ charge: Double = 0) {
        w.resetInHand(at: hand)
        w.run(seconds: 0.3, hand: hand)
        w.pop(charge: charge)
    }
    launch()
    let early = w.changeGrip(.ball) && !w.changeGrip(.ball)
    w.run(seconds: 0.35, hand: hand)
    let peak = w.ballCenter.y
    let waited = w.grabbed == .ken && w.swapQueued && !w.swapReady
    w.run(seconds: 0.11, hand: hand)
    check("an early Q waits through the peak for a visible drop",
          early && waited && w.grabbed == .ball && !w.swapQueued && w.ball.vel.y < 0 && peak - w.ballCenter.y > 0.01,
          "drop \(mm(peak - w.ballCenter.y))")
    w.changeGrip(.ball)
    w.run(seconds: 0.34, hand: hand)
    let waitingForKen = w.swapQueued && w.grabbed == .ball && !w.swapReady
    w.run(seconds: 0.12, hand: hand)
    check("a queued return waits for the ken to descend",
          waitingForKen && w.grabbed == .ken && !w.swapQueued && w.ken.vel.y < 0, "")

    launch()
    w.run(seconds: 0.48, hand: hand)
    w.setBall(center: w.ballCenter, angle: 0, vel: Vec2(0, 0.25))
    check("the clock alone cannot catch a rising ball",
          !w.swapReady && w.changeGrip(.ball) && w.swapQueued && w.grabbed == .ken, "")

    w.resetInHand(at: hand)
    w.setBall(center: w.kenOrigin - Vec2(0, 0.43), angle: 0)
    w.run(seconds: 0.4, hand: hand)
    w.pop(charge: 1)
    w.run(seconds: 0.14, hand: hand)
    let pulling = w.ball.vel.y > 0 && w.changeGrip(.ball) && w.swapQueued && w.grabbed == .ken
    w.run(seconds: 0.16, hand: hand)
    check("a hanging pull uses the actual fall without a pop timer",
          pulling && !w.swapQueued && w.grabbed == .ball && w.juggling && w.ball.vel.y < 0, "")

    launch()
    w.run(seconds: 0.48, hand: hand)
    let catchStart = w.ballCenter
    w.changeGrip(.ball)
    w.run(seconds: 0.06, hand: hand)
    let fall = catchStart - w.ballCenter
    check("Q clears the rising ken to the side in 60 ms",
          abs(w.kenOrigin.x - hand.x) > 0.070 && w.ken.vel.y > 1, "rise speed \(fmt(w.ken.vel.y)) m/s")
    check("Q lets the ball fall into the grip without a sideways tug or sudden twist",
          abs(fall.x) < 0.002 && (0.020...0.060).contains(fall.y) && abs(w.ball.angle) < 0.15,
          "drop \(mm(fall.y)), drift \(mm(fall.x)), angle \(fmt(w.ball.angle))")
    w.run(seconds: 0.06, hand: hand)
    let drift = w.ken.vel.x
    w.flipKen(direction: 1)
    var driftChange = 0.0
    for _ in 0..<14 {
        w.advance(dt: 0.01, hand: hand)
        driftChange = max(driftChange, abs(w.ken.vel.x - drift))
    }
    check("the airborne ken keeps its lateral momentum through a full turn",
          !w.flippingKen && abs(drift) > 0.06 && driftChange < 0.01 && abs(w.ken.angle - 2 * .pi) < 0.10,
          "drift change \(fmt(driftChange)) m/s, angle \(fmt(w.ken.angle))")
    launch(1)
    w.run(seconds: 0.7, hand: hand)
    w.changeGrip(.ball)
    w.run(seconds: 0.6, hand: hand)
    var maxRise = 0.0
    for _ in 0..<30 {
        let y = w.ken.pos.y
        w.advance(dt: 0.01, hand: hand)
        maxRise = max(maxRise, w.ken.pos.y - y)
    }
    check("lighthouse assist keeps the ken descending after the apex", maxRise < 0.0001,
          "largest upward step \(mm(maxRise))")

    for (count, charge) in [(1, 0.0), (2, 0.0), (8, 1.0)] {
        launch(charge)
        let duration = 0.70 + 0.30 * charge
        let beat = duration * 0.70
        var continuous = true, peakSpeed = 0.0, stretch = 0.0
        for i in 0..<count {
            for _ in 0..<Int((beat * 120).rounded()) {
                w.advance(dt: 1 / 120, hand: hand)
                peakSpeed = max(peakSpeed, w.ken.vel.length, w.ball.vel.length)
                stretch = max(stretch, w.tetherOverstretch)
            }
            let before = w.bodies
            let accepted = w.swapReady && w.changeGrip(.ball)
            continuous = continuous && accepted && w.grabbed == (i % 2 == 0 ? .ball : .ken)
                && w.popProgress == 0 && w.juggling && !w.tossInFlight
                && zip(before, w.bodies).allSatisfy { a, b in
                    a.pos == b.pos && a.angle == b.angle && a.vel == b.vel && a.angVel == b.angVel
                }
        }
        w.run(seconds: duration * 0.88, hand: hand)
        w.cushion()
        let soft = w.cushioned
        w.run(seconds: 0.8, hand: hand)
        let seat = count % 2 == 1 ? KenDesign.baseCupCenterY + KenDesign.cupRadius - BallDesign.radius
            : KenDesign.tipY - BallDesign.bottomY
        let error = (w.ballCenter - w.kenDesignPoint(0, seat)).length
        let expected = count == 1 ? "Juggle → Lighthouse" : count == 2 ? "Double Juggle → Spike" : "8× Juggle → Spike"
        check("juggle combo", w.comboCount == count + 1 && w.comboText == expected, w.comboText)
        check("\(count) swaps preserve momentum and finish in \(count % 2 == 1 ? "lighthouse" : "spike")",
              continuous && soft && !w.juggling && w.popProgress == nil && error < 0.003
              && peakSpeed < 4 && stretch < 0.006,
              "seat error \(mm(error)), peak speed \(fmt(peakSpeed)) m/s, stretch \(mm(stretch))")
    }
    launch()
    w.changeGrip(.ball)
    w.run(seconds: 0.78, hand: hand)
    w.flipKen(direction: -1)
    w.run(seconds: 0.065, hand: hand)
    let queued = w.changeGrip(.ball) && w.swapQueued && w.grabbed == .ball
    w.run(seconds: 1.2, hand: hand)
    check("Q during a flip catches the handle after the full revolution", queued && !w.swapQueued
          && w.grabbed == .ken && abs(w.ken.angle + 2 * .pi) < 0.06 && abs(ballInKen(w).y - 44) < 2,
          "ken angle \(fmt(w.ken.angle)), ball height \(fmt(ballInKen(w).y)) mm")
    launch()
    w.run(seconds: 0.61, hand: hand)
    check("late Q and midair C leave the landing alone", !w.changeGrip(.ball) && !w.changeGrip(.candle)
          && w.grabbed == .ken && !w.swapQueued, "progress \(fmt(w.popProgress ?? 0))")
    launch()
    w.changeGrip(.ball)
    w.resetInHand(at: hand)
    let reset = !w.swapQueued && !w.juggling && w.popProgress == nil
    w.pop()
    w.run(seconds: 0.48, hand: hand)
    w.changeGrip(.ball)
    w.changeGrip(.ball)
    w.endGrab()
    w.run(seconds: 0.5)
    check("reset and drop cancel active and queued swaps", reset && !w.swapQueued && !w.juggling
          && w.grabbed == nil && w.popProgress == nil, "")
}

print("— downspike approach")
do {
    // Compare with an uninterrupted pop until the inverted tip is above
    // the ball. Checking only the final seat misses a jump on F.
    for (charge, strike, x) in [(0.0, 0.51, 0.75), (1.0, 0.71, 0.10)] {
        let w = makeWorld(), free = makeWorld()
        let hand = Vec2(x, 0.49)
        let seat = KenDesign.tipY - BallDesign.bottomY
        for world in [w, free] {
            _ = hold(world, origin: hand + Vec2(0, 0.060), angle: 0)
            world.setBall(center: world.kenDesignPoint(0, seat), angle: 0)
            world.pop(charge: charge)
        }
        var deviation = 0.0, sweep = 0.0
        var above = false, caught = false
        var strikeFrame = 0, catchFrame = 0
        var catchTime = 0.0, rollTime = 0.0
        for i in 0..<220 {
            if (w.popProgress ?? 0) >= strike && !w.strikeReady {
                w.strike()
                strikeFrame = i
            }
            for world in [w, free] {
                if i == 12 || i == 24 { world.turnQuarter(-1) }
                world.advance(dt: 1 / 120, hand: hand)
            }
            guard w.downspiking else { continue }
            let tip = w.kenDesignPoint(0, KenDesign.tipY) - w.ballCenter
            if !above {
                deviation = max(deviation, (w.ballCenter - free.ballCenter).length)
                sweep = max(sweep, abs(tip.x))
                above = abs(tip.x) < 0.010 && tip.y > w.ballGeo.radius
            }
            if above && !caught && cos(w.ken.angle) < -0.98 && (w.kenDesignPoint(0, seat) - w.ballCenter).length < 0.003 {
                caught = true
                catchFrame = i + 1
                catchTime = w.time
            }
            if caught && rollTime == 0 && cos(w.ken.angle) > 0.999 {
                // Simulation time excludes the impact pause.
                rollTime = w.time - catchTime
            }
        }
        let reachTime = Double(catchFrame - strikeFrame) / 120
        let popDuration = 0.70 + 0.30 * charge
        check("downspike enters within a fifth of the pop", caught && reachTime <= 0.20 * popDuration,
              "\(fmt(reachTime * 1000, 1)) ms")
        check("downspike rolls upright over 40% of the pop", abs(rollTime - 0.40 * popDuration) < 0.030,
              "\(fmt(rollTime * 1000, 1)) ms")
        check("F at \(Int(strike * 100))% moves the ken around the falling ball and catches from above",
              deviation < 0.002 && sweep > 0.070 && caught && !w.downspiking && cos(w.ken.angle) > 0.99
              && (w.kenDesignPoint(0, seat) - w.ballCenter).length < 0.003,
              "ball deviation \(mm(deviation)), ken sweep \(mm(sweep)), inverted catch \(caught)")
    }
}

print("— independent ken spin")
do {
    // Flip at maximum reach, where the rotating string hole used to
    // wind up the ball. Compare with the same launch and a still wrist.
    for hanging in [false, true] {
        let reference = makeWorld(), forward = makeWorld(), backward = makeWorld()
        let worlds = [reference, forward, backward]
        let hand = Vec2(0.75, 0.59)
        for w in worlds {
            _ = hold(w, origin: Vec2(0.75, 0.65), angle: 0)
            let y = hanging ? -w.stringLength - w.ballGeo.radius : (KenDesign.tipY - BallDesign.bottomY) * 0.001
            w.setBall(center: w.kenOrigin + Vec2(0, y), angle: 0, angVel: 1.4)
            w.pop(charge: 1)
            w.run(seconds: hanging ? 0.14 : 0.40, hand: hand)
        }
        forward.flipKen(direction: 1)
        backward.flipKen(direction: -1)
        if hanging { backward.turnQuarter(-1) }
        var drift = 0.0, velocity = 0.0, spin = 0.0
        for _ in 0..<(hanging ? 22 : 38) {
            for w in worlds { w.advance(dt: 0.01, hand: hand) }
            for w in [forward, backward] {
                drift = max(drift, (w.ballCenter - reference.ballCenter).length)
                velocity = max(velocity, (w.ball.vel - reference.ball.vel).length)
                spin = max(spin, abs(w.ball.angVel - reference.ball.angVel))
            }
        }
        check("flipping under a charged \(hanging ? "pull" : "pop") preserves flight and roll",
              drift < 0.0001 && velocity < 0.001 && spin < 0.01,
              "drift \(mm(drift)), velocity change \(fmt(velocity)) m/s, spin change \(fmt(spin)) rad/s")
        if !hanging {
            for (w, shift) in [(forward, 0.040), (backward, -0.040)] {
                for _ in 0..<90 { w.advance(dt: 0.01, hand: hand + Vec2(shift, 0)) }
                let error = (w.ballCenter - w.kenDesignPoint(0, KenDesign.tipY - BallDesign.bottomY)).length
                check("a rolling ball settles on the spike after a flip", error < 0.003 && w.ball.vel.length < 0.01,
                      "hand shift \(mm(shift)), seat error \(mm(error))")
            }
        }
    }
}

print("— manual landings")
do {
    // A glancing bevel impact may arrive before the hole fully seats.
    for shift in [0.0, 0.032, 0.044, -0.044] {
        let w = makeWorld()
        let hand = Vec2(0.75, 0.55)
        w.resetInHand(at: hand)
        w.run(seconds: 0.3, hand: hand)
        _ = w.drainImpacts()
        w.pop()
        var beats = 0
        for ms in 0..<1200 {
            w.advance(dt: 0.001, hand: ms > 230 ? hand + Vec2(shift, 0) : hand)
            if w.drainImpacts().contains(where: { $0.isLanding }) { beats += 1 }
        }
        let speed = w.lastLanding?.approach.length ?? 0
        check("plain W spike with \(mm(shift)) hand shift gives one solid hit",
              beats == 1 && w.lastLanding?.regularSpike == true && speed > 0.9,
              "\(beats) impact(s), entry speed \(fmt(speed)) m/s")
    }

    let gap = KenDesign.cupRadius - BallDesign.radius
    for (name, angle, seat) in [
        ("spike", 0.0, Vec2(0, KenDesign.tipY - BallDesign.bottomY)),
        ("big cup", -Double.pi / 2, Vec2(KenDesign.bigCupCenterX + gap, 0)),
        ("small cup", Double.pi / 2, Vec2(KenDesign.smallCupCenterX - gap, 0)),
        ("base cup", Double.pi, Vec2(0, KenDesign.baseCupCenterY + gap))
    ] {
        for shift in [0.018, 0.032, -0.16] {
            let w = makeWorld()
            let hand = hold(w, origin: Vec2(0.75, 0.60), angle: angle)
            w.setBall(center: w.kenDesignPoint(seat.x, seat.y), angle: 0)
            w.resetRope()
            w.run(seconds: 0.3, hand: hand)
            let start = w.ballCenter
            w.pop()
            let moved = hand + Vec2(shift, 0)
            for i in 0..<79 { w.advance(dt: 1 / 120, hand: i < 28 ? hand : moved) }
            // Sample above the spike mouth, before contact can redirect the ball.
            let nudge = w.ballCenter.x - start.x
            if shift == 0.032 {
                w.run(seconds: 0.8, hand: moved)
                let error = (ballInKen(w) - seat).length
                check("\(name) catches a 32 mm offset drop", error < 3, "seat error \(fmt(error)) mm")
                check("\(name) registers the offset catch", w.lastLanding != nil && w.comboText == name.capitalized, w.comboText)
            } else if shift > 0 {
                check("\(name) attracts an 18 mm offset drop", (0.006...0.018).contains(nudge), mm(nudge))
            } else {
                for _ in 0..<13 { w.advance(dt: 1 / 120, hand: moved) }
                check("\(name) skips the impact on a miss", w.lastLanding == nil, "")
                check("\(name) cannot pull in a miss", abs(nudge) < 0.0001 && abs(w.ballCenter.x - start.x) < 0.001
                      && w.ballCenter.y < start.y - 0.08, "pre-touch \(mm(nudge)), sideways \(mm(w.ballCenter.x - start.x)), drop \(mm(start.y - w.ballCenter.y))")
            }
        }
    }
}

print("— hanging pulls")
do {
    var lastPeak = 0.0
    for charge in [0.0, 0.5, 1.0] {
        let w = makeWorld()
        let hand = hold(w, origin: Vec2(0.75, 0.65), angle: 0)
        w.setBall(center: w.kenOrigin - Vec2(0, w.stringLength + w.ballGeo.radius), angle: 0)
        w.resetRope()
        w.run(seconds: 0.4, hand: hand)
        let start = w.ballCenter
        w.pop(charge: charge)
        var peak = 0.0
        var passed = false
        for _ in 0..<120 {
            w.advance(dt: 1 / 120, hand: hand)
            passed = passed || w.ballInFront
            peak = max(peak, w.ballCenter.y - start.y)
        }
        check("hanging W charge \(charge) adds lift and clears the ken", w.popProgress == nil
              && passed && peak > lastPeak + 0.05 && peak > 0.50, "rise \(mm(peak))")
        lastPeak = peak
    }

    let close = makeWorld()
    let grip = hold(close, origin: Vec2(0.75, 0.65), angle: 0)
    close.setBall(center: close.kenOrigin - Vec2(0, close.stringLength + close.ballGeo.radius), angle: 0)
    close.resetRope()
    close.run(seconds: 0.4, hand: grip)
    let x = close.ballCenter.x
    close.pop(charge: 1)
    var riseDrift = 0.0, correction = 0.0
    for i in 0..<60 {
        close.advance(dt: 1 / 120, hand: grip + Vec2(i >= 15 ? 0.016 : 0, 0))
        if close.ball.vel.y > 0 { riseDrift = max(riseDrift, abs(close.ballCenter.x - x)) }
        if close.ball.vel.y < 0 && close.ballCenter.y < close.kenOrigin.y + 0.09 {
            correction = close.ballCenter.x - x
            break
        }
    }
    check("hanging W only attracts on close descent", riseDrift < 0.0001 && (0.004...0.016).contains(correction),
          "rise drift \(mm(riseDrift)), correction \(mm(correction))")

    // The same free flight should result from applying the initial
    // velocity by hand, even when the ken moves off to one side.
    let w = makeWorld(), free = makeWorld()
    let hand = Vec2(0.75, 0.59)
    let start = Vec2(0.71, 0.24)
    for world in [w, free] {
        _ = hold(world, origin: Vec2(0.75, 0.65), angle: 0)
        world.setBall(center: start, angle: 0.32, vel: Vec2(-0.12, -0.15), angVel: 1.1)
        world.resetRope()
    }
    w.pop(charge: 0.6)
    let launch = w.ball.vel
    check("hanging release preserves swing and spin", launch.y > 3 && launch.x == -0.12
          && w.ball.angVel == 1.1 && w.ball.angle == 0.32 && w.popProgress == nil, "velocity \(launch)")
    free.setBall(center: start, angle: 0.32, vel: launch, angVel: 1.1)
    var deviation = 0.0
    for i in 0..<49 {
        let pointer = hand + Vec2(i > 20 ? 0.09 : 0, 0)
        for world in [w, free] { world.advance(dt: 1 / 120, hand: pointer) }
        deviation = max(deviation, (w.ballCenter - free.ballCenter).length)
    }
    check("hanging pull follows free flight past a missed catch", deviation < 1e-6
          && w.ballCenter.x < start.x - 0.045 && w.ballCenter.y < w.kenOrigin.y, "deviation \(mm(deviation))")
}

print("— W charge")
do {
    let w = makeWorld()
    let hand = hold(w, origin: Vec2(0.75, 0.55), angle: 0)
    let spike = w.kenDesignPoint(0, KenDesign.tipY - BallDesign.bottomY)
    w.setBall(center: spike, angle: 0)
    w.resetRope()
    for (charge, height, duration) in [(0.0, 0.18, 0.70), (0.5, 0.24, 0.85), (1.0, 0.30, 1.00), (0.0, 0.18, 0.70)] {
        w.pop(charge: charge)
        var peak = 0.0
        for _ in 0..<Int((duration * 60).rounded()) {
            w.advance(dt: 1.0 / 120, hand: hand)
            peak = max(peak, w.ballCenter.y - spike.y)
        }
        let progress = w.popProgress ?? 0
        for _ in 0..<144 { w.advance(dt: 1.0 / 120, hand: hand) }
        check("charge \(charge) scales lift and airtime, then lands", abs(progress - 0.5) < 0.002
              && abs(peak - height) < 0.005 && w.popProgress == nil && (w.ballCenter - spike).length < 0.005,
              "peak \(mm(peak)), halfway at \(fmt(duration / 2)) s")
    }
}

print("— turning under a pop")
do {
    // Compare the entire rise in world coordinates. Checking only the
    // height relative to the selected cup would miss a moving apex.
    for charge in [0.0, 1.0] {
        var reference: [Double] = []
        for turns in [0, 1, -1, 2] {
            let w = makeWorld()
            let hand = hold(w, origin: Vec2(0.75, 0.55), angle: 0)
            w.setBall(center: w.kenDesignPoint(0, KenDesign.tipY - BallDesign.bottomY), angle: 0)
            w.resetRope()
            w.run(seconds: 0.3, hand: hand)
            w.pop(charge: charge)
            var error = 0.0
            var settled = false
            let frames = Int(((charge == 0 ? 0.70 : 1.00) * 120).rounded())
            for i in 0..<(frames + 60) {
                if i == frames / 5 && turns != 0 { w.turnQuarter(turns.signum()) }
                if i == frames / 5 + 6 { settled = abs(w.ken.angle - Double(turns.signum()) * .pi / 2) < 0.08 }
                if i == frames / 3 && turns == 2 { w.turnQuarter(1) }
                let shift = abs(turns) == 1 && i > frames / 2 ? Double(turns) * 0.060 : 0
                w.advance(dt: 1.0 / 120, hand: hand + Vec2(shift, 0))
                if i <= frames / 2 {
                    if turns == 0 { reference.append(w.ballCenter.y) }
                    else { error = max(error, abs(reference[i] - w.ballCenter.y)) }
                }
            }
            if turns == 0 { continue }
            let gap = KenDesign.cupRadius - BallDesign.radius
            let cup = turns == 2 ? Vec2(0, KenDesign.baseCupCenterY + gap)
                : turns == 1 ? Vec2(KenDesign.smallCupCenterX - gap, 0) : Vec2(KenDesign.bigCupCenterX + gap, 0)
            check("charge \(charge), \(turns) quarter turns keep the rise and land in the cup",
                  error < 0.001 && settled && (ballInKen(w) - cup).length < 3,
                  "max height difference \(mm(error)), wrist settled within 50 ms: \(settled)")
        }
    }
}

print("— performance")
do {
    let w = makeWorld()
    var hand = hold(w, origin: Vec2(0.75, 0.6), angle: -Double.pi / 2)
    w.setBall(center: w.kenDesignPoint(KenDesign.bigCupCenterX, 0) + Vec2(0, 0.03), angle: 0)
    w.resetRope()
    let start = Date()
    for i in 0..<1200 {
        hand.x = 0.75 + 0.2 * sin(Double(i) * 0.05)
        w.advance(dt: 1.0 / 120, hand: hand)
    }
    let wall = Date().timeIntervalSince(start)
    check("faster than real time", wall < 2.0, "10 s of simulation in \(fmt(wall * 1000, 0)) ms (\(fmt(wall / 10 * 100, 1)) % of one core)")
}

print(failures == 0 ? "\nAll checks passed." : "\n\(failures) check(s) FAILED.")
exit(failures == 0 ? 0 : 1)
