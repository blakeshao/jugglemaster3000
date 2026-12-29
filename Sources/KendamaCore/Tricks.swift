import Foundation

public enum TrickGrip {
    case handle, candle, ball
}

public enum LandingOption: String {
    case leftBird = "Left Bird", rightBird = "Right Bird"
    case stall = "Handle Stall", airplane = "Airplane"
    case lunar = "Lunar", smallCupLunar = "Small Cup Lunar"
}

// Keep a signed half-turn so A A and D D pitch in opposite directions.
enum LandingAim {
    case bird(left: Bool), stall, ball(turns: Int)

    var turns: Int {
        if case .ball(let turns) = self { return turns }
        return 0
    }

    var option: LandingOption {
        switch self {
        case .bird(let left): return left ? .leftBird : .rightBird
        case .stall: return .stall
        case .ball(1): return .lunar
        case .ball(-1): return .smallCupLunar
        case .ball: return .airplane
        }
    }

    static func rotated(_ turns: Int) -> LandingAim? {
        switch turns % 4 {
        case 0: return nil  // lighthouse
        case 3: return .ball(turns: -1)
        case -3: return .ball(turns: 1)
        case let n: return .ball(turns: n)
        }
    }
}

struct GripTurn {
    static let duration = 0.16
    static let settle = 0.04
    let start: Double
    let wrist: Double
    let turn: Double
    let offset: Vec2
    let seat: Vec2
    let relativeAngle: Double
}

struct Downspike {
    static let returnDuration = 0.40  // fraction of the pop
    let wrist: Double
    let origin: Vec2
    let grip: Vec2
    let ballAngle: Double
    let catchAt: Double
    let side: Double
    var lastGrip: Vec2

    func followThrough(_ u: Double) -> Double {
        clamp((u - catchAt) / Self.returnDuration, 0, 1)
    }
}

struct Yank {
    let start: Double
    let timeScale: Double
    let distance: Double
    let duration: Double
    var fall: Double?
    var lastOffset = 0.0
}

struct Juggle {
    // Q gives the outgoing body one short push. After release the centre
    // of mass coasts, even when the player spins the ken.
    static let release = 0.075
    static let pivotDuration = 0.19
    let stroke: Double
    let incomingFall: Double
    let riseAcceleration: Double
    let push: Vec2
    let roll: Double

    init(body: Body, landing: Vec2, height: Double, duration: Double, side: Double, incomingFall: Double) {
        self.incomingFall = incomingFall
        stroke = side * 0.082
        // Keep the W beat and peak. The impulse is symmetric about the
        // middle of the push, so account for the time spent lifting.
        let apex = duration * 0.5
        let release = duration * Self.release
        let rise = landing.y + height - body.pos.y - body.vel.y * release * 0.5
        riseAcceleration = 2 * max(0, rise) / (apex * (apex - release))
        let drift = stroke / (duration - release * 0.5)
        push = Vec2(drift - 0.7 * body.vel.x, riseAcceleration * apex - body.vel.y)
        // Unwind the wrist over the throw instead of snapping upright.
        let angle = atan2(body.rot.s, body.rot.c)
        roll = -angle / (duration - release * 0.5) - body.angVel
    }
}

struct TrickState {
    var charge = 0.0
    var duration = 0.70
    /// Offset from the grip to the string hole at the start of a hanging pull.
    var pullAnchor: Vec2?
    var hangingPull: Bool { pullAnchor != nil }
    static let flipDuration = 0.12
    static let turnDuration = 0.075
    var turnUntil = 0.0
    static let downspikeRadius = 0.028
    var grip: TrickGrip = .handle
    var popStart: Double?
    var launchPoint = Vec2.zero
    var spikeRelease: Double?
    var arcBase = Vec2.zero
    var height = 0.0
    var touched = false
    var hitStop = 0.0
    var strikeAt: Double?
    var struck = false
    var downspike: Downspike?
    var yank: Yank?
    var yankQueued = false
    var landing: (aim: LandingAim, at: Double, from: Double)?
    var queuedLanding: LandingAim?
    var cushionAt: Double?
    var soft: Bool { cushionAt != nil }
    var balance = false
    var nextPopCharge: Double?
    var gripTurn: GripTurn?
    var juggle: Juggle?
    var swapQueued = false
    var freeSpin: (start: Double, direction: Int)?
    var nextFlip: Int?
    var passing = false
    var flip: (start: Double, direction: Int)?

    var isActive: Bool { hangingPull || popStart != nil || balance || flip != nil || yank != nil || gripTurn != nil }
    var fallAcceleration: Double { 8 * height / (duration * duration) }

    mutating func releaseBalance() {
        if balance { cancelPop() }
    }

    mutating func cancelPop() {
        popStart = nil
        spikeRelease = nil
        touched = false
        hitStop = 0
        pullAnchor = nil
        nextPopCharge = nil
        gripTurn = nil
        juggle = nil
        swapQueued = false
        balance = false
        passing = flip != nil
        downspike = nil
        yank = nil
        yankQueued = false
        freeSpin = nil
        strikeAt = nil
        struck = false
        cushionAt = nil
        landing = nil
        queuedLanding = nil
    }
}

private func ease(_ t: Double) -> Double {
    let x = clamp(t, 0, 1)
    return x * x * (3 - 2 * x)
}

extension KendamaWorld {
    // Start the scoop once the incoming piece is visibly past its peak.
    // Allow time for the outgoing piece to clear it before the landing.
    public static let swapWindow = 0.64...0.82
    public static let yankWindow = 0.32...0.64
    public static let strikeWindow = 0.50...0.72
    public static let cushionStart = 0.83

    public var trickGrip: TrickGrip { grabbed == .ball ? .ball : tricks.grip }
    public var popProgress: Double? {
        tricks.popStart.map { min(1, (time - $0) / tricks.duration) }
    }
    public var landingOption: LandingOption? { tricks.landing?.aim.option }
    public var queuedLanding: LandingOption? { tricks.queuedLanding?.option }
    public var alternateQueued: Bool { queuedLanding != nil }
    public var aimingBird: Bool { landingOption == .leftBird || landingOption == .rightBird }
    public var aimingAtRim: Bool { aimingBird || landingOption == .stall }
    public var aimingAirplane: Bool { landingOption == .airplane }
    public var aimingLunar: Bool { landingOption == .lunar || landingOption == .smallCupLunar }
    public var selectingForBall: Bool { swapQueued ? grabbed == .ken : grabbed == .ball }
    public var aimingWithBall: Bool { aimingAirplane || aimingLunar }
    private var holdsOnContact: Bool { aimingAtRim || aimingLunar }
    public var canLaunchAlternate: Bool {
        grabbed == .ball || (handleAlternate != nil && (turningGrip || ballCenter.y >= kenOrigin.y))
    }
    public var canSelectLanding: Bool {
        guard let u = popProgress, u <= Self.strikeWindow.upperBound, !tricks.touched,
              !strikeReady, !yankQueued, !swapQueued else { return false }
        return grabbed == .ball || handleAlternate != nil
    }
    public var strikeReady: Bool { tricks.strikeAt != nil }
    var strikeRebound: Bool { strikeReady && !downspiking && (popProgress ?? 1) < 0.9 }
    public var cushioned: Bool { tricks.soft }
    public var flippingKen: Bool { tricks.flip != nil || tricks.freeSpin != nil }
    public var downspiking: Bool { tricks.downspike != nil }
    public var inHitStop: Bool { tricks.hitStop > 0 }
    public var yanking: Bool { tricks.yank != nil }
    public var yankQueued: Bool { tricks.yankQueued }
    public var canYankPop: Bool {
        guard grabbed == .ken, trickGrip == .handle, face == 0, !strikeReady, !aimingAtRim, !swapQueued
        else { return false }
        if tricks.hangingPull { return ball.vel.y > 0 }
        guard let u = popProgress else { return false }
        return !tricks.touched && u <= Self.yankWindow.upperBound
    }
    public var juggling: Bool { tricks.juggle != nil }
    public var swapQueued: Bool { tricks.swapQueued }
    var turningGrip: Bool { tricks.gripTurn != nil && time < tricks.turnUntil }

    /// The meter predicts the descent. The actual velocity decides when
    /// to exchange, including on a hanging pull that has no fixed duration.
    public var swapReady: Bool {
        guard !flippingKen, !strikeReady, !aimingAtRim, !aimingWithBall else { return false }
        if tricks.hangingPull { return ball.vel.y < 0 && ballCenter.y > kenOrigin.y }
        guard let u = popProgress, Self.swapWindow.contains(u), !tricks.touched else { return false }
        return (grabbed == .ken ? ball : ken).vel.y < 0
    }

    /// Let gravity carry the incoming piece down before the hand takes
    /// its weight. Ease into the player's normal grip as the catch settles.
    var catchFirmness: Double {
        guard juggling, let u = popProgress else { return 1 }
        return max(0.001, ease((u - 0.035) / 0.24))
    }

    /// Blend the camera pivot between the two grips during a catch.
    public var swapPivot: Vec2? {
        let t: Double
        if turningGrip, let turn = tricks.gripTurn {
            t = ease((time - turn.start) / GripTurn.duration)
        } else {
            guard juggling, let u = popProgress, u < Juggle.pivotDuration else { return nil }
            t = ease(u / Juggle.pivotDuration)
        }
        return lerp(kenOrigin, ballCenter, grabbed == .ball ? t : 1 - t)
    }

    /// Keep the camera fixed through the reach, then return its pivot to
    /// the crosspiece as the wrist rolls upright.
    public var downspikePivot: Vec2? {
        guard let down = tricks.downspike, let start = tricks.popStart else { return nil }
        let u = (time - start) / tricks.duration
        return lerp(down.origin, kenOrigin, ease(down.followThrough(u)))
    }

    private var face: Int { face(at: handAngleGoal) }

    private var catchingSide: Bool {
        grabbed == .ken && !aimingAtRim && !downspiking && !yanking && !turningGrip
    }

    private var boxCatch: BoxSet? {
        guard let set = cupPhysics.box, catchingSide,
              (face == 1 && ken.rot.s < -0.7) || (face == 3 && ken.rot.s > 0.7) else { return nil }
        return set
    }

    var jadeCup: Bool {
        cupPhysics == .jade && (face == 1 || face == 3) && abs(ken.rot.s) > 0.88 && catchingSide
    }

    private func face(at angle: Double) -> Int {
        let turn = Int((angle / (.pi / 2)).rounded())
        return ((-turn % 4) + 4) % 4
    }

    // A queued juggle catches the handle upright. A seated Q finishes
    // its half-turn before a buffered pop, so use the final wrist angle.
    private var handleAlternate: LandingAim? {
        guard !selectingForBall, swapQueued || (grabbed == .ken && trickGrip == .handle) else { return nil }
        let target = swapQueued ? 0 : tricks.gripTurn.map { face(at: $0.wrist + $0.turn) } ?? face
        switch target {
        case 0: return .bird(left: ballCenter.x <= kenOrigin.x)
        case 1, 3: return .stall
        default: return nil
        }
    }

    public var offersBird: Bool {
        if case .bird = handleAlternate { return true }
        return false
    }

    var landingMove: Combo.Move {
        if downspiking { return .downspike }
        if yanking { return .yank }
        if grabbed == .ball {
            switch landingOption {
            case .lunar: return .lunar
            case .smallCupLunar: return .smallCupLunar
            case .airplane: return .airplane
            default: return .lighthouse
            }
        }
        if aimingBird { return .bird }
        if aimingAtRim { return .stall }
        switch face {
        case 1: return .bigCup
        case 2: return trickGrip == .candle ? .candle : .baseCup
        case 3: return .smallCup
        default: return .spike
        }
    }

    /// Transfer the actual spring grip. The arm closes the distance to the
    /// pointer at its normal speed, including when the other piece is hanging.
    @discardableResult
    public func changeGrip(_ grip: TrickGrip) -> Bool {
        guard grabbed != nil, !yanking, !yankQueued else { return false }
        if popProgress != nil || (tricks.hangingPull && grip == .ball) {
            guard grip == .ball, !strikeReady, !aimingAtRim, !aimingWithBall, !swapQueued else { return false }
            if let u = popProgress, u > Self.swapWindow.upperBound || tricks.touched { return false }
            if swapReady { return swapGrip() }
            tricks.swapQueued = true
            return true
        }
        guard !flippingKen, !turningGrip else { return false }
        let target: TrickGrip = trickGrip == grip ? .handle : grip
        let candle = trickGrip == .candle && face == 2
        if grip == .ball, !candle, let contact = restingSeat {
            let point = target == .ball ? ballCenter : kenDesignPoint(0, -60)
            takeGrip(target == .ball ? .ball : .ken, at: point)
            tricks.cancelPop()
            tricks.grip = target
            tricks.turnUntil = time + GripTurn.duration + GripTurn.settle
            tricks.gripTurn = GripTurn(start: time, wrist: handAngle, turn: target == .ball ? -.pi : .pi,
                                       offset: point - armPos, seat: contact, relativeAngle: ball.angle - ken.angle)
            return true
        }
        switch target {
        case .ball:
            beginGrab(.ball, at: ballCenter)
        case .handle, .candle:
            beginGrab(.ken, at: kenDesignPoint(0, target == .candle ? 32 : -60))
            let angle = target == .candle ? Double.pi : 0
            handAngleGoal = angle + ((ken.angle - angle) / (2 * .pi)).rounded() * 2 * .pi
        }
        tricks.turnUntil = time + 0.10
        tricks.grip = target
        return true
    }

    /// Catch the airborne piece where it is. The one leaving the hand
    /// gets a fresh flight with the original charge and timing windows.
    @discardableResult
    private func swapGrip() -> Bool {
        let catchBall = grabbed == .ken
        let incoming = catchBall ? ball : ken
        let outgoing = catchBall ? ken : ball
        guard incoming.invMass > 0, outgoing.invMass > 0 else { return false }
        let grip = catchBall ? ballCenter : kenDesignPoint(0, -60)
        // Scoop out to the side with room for the airborne piece to pass.
        let driftRight = armPos.x > maxX - 0.16 || (catchBall && armPos.x > minX + 0.16)
        let fall = tricks.hangingPull ? -gravity.y : tricks.fallAcceleration
        takeGrip(catchBall ? .ball : .ken, at: grip)
        combo.record(.juggle, at: time)
        lastLanding = Landing(time: time, strength: 0.45, approach: incoming.vel - armVel, pivot: nil)
        let queued = tricks.queuedLanding
        tricks.cancelPop()
        tricks.grip = catchBall ? .ball : .handle
        if !catchBall { handAngleGoal = (ken.angle / (2 * .pi)).rounded() * 2 * .pi }
        startFlight(swap: (driftRight ? 1 : -1, fall))
        if let queued { selectLanding(queued) }
        return true
    }

    public func turnQuarter(_ direction: Int) {
        // E on the upright spike makes A/D choose a rim without turning
        // the wrist. Once seated, normal wrist turns release the balance.
        if case .bird = currentAim, popProgress != nil || queuingLanding {
            selectLanding(.bird(left: direction > 0))
            return
        }
        // A/D pitch the free ken onto a cup only during a ball-grip pop.
        if selectingForBall && (popProgress != nil || swapQueued || tricks.nextPopCharge != nil) {
            selectLanding(.rotated((currentAim?.turns ?? 0) + direction))
            return
        }
        guard grabbed != nil, !downspiking, !yanking, !turningGrip else { return }
        tricks.turnUntil = time + TrickState.turnDuration
        let quarter = Double.pi / 2
        turnWrist(to: ((handAngleGoal / quarter).rounded() + Double(direction)) * quarter)
    }

    func turnWrist(to angle: Double) {
        tricks.gripTurn = nil
        tricks.releaseBalance()
        // A rim target belongs only to the face on which E was pressed.
        if grabbed == .ken && face != face(at: angle) { tricks.landing = nil }
        handAngleGoal = angle
        wake()
    }

    public func flipKen(direction: Int) {
        guard grabbed != nil, !downspiking, !yanking, !turningGrip else { return }
        tricks.gripTurn = nil
        tricks.releaseBalance()
        if tricks.flip != nil {
            tricks.nextFlip = direction
        } else if grabbed == .ball {
            // The ken is already free. Spin it without lifting the ball.
            if tricks.popStart != nil {
                // Finish braking before another flick can start.
                if juggling && tricks.freeSpin != nil { return }
                tricks.freeSpin = (time, direction)
            } else {
                bodies[0].angVel = Double(direction) * 2 * .pi / TrickState.flipDuration
            }
            wake()
        } else {
            tricks.flip = (time, direction)
            wake()
        }
    }

    /// Short presses count as taps. Full charge takes 0.8 seconds.
    public static func popCharge(heldFor seconds: Double) -> Double {
        clamp((seconds - 0.12) / 0.68, 0, 1)
    }

    /// Zero is the original tap. A buffered pop retains its own charge
    /// without changing the arc or timing windows of the current flight.
    public func pop(charge: Double = 0) {
        guard grabbed != nil, !yanking else { return }
        if turningGrip {
            tricks.nextPopCharge = charge
            return
        }
        if let u = popProgress {
            if u > 0.84 { tricks.nextPopCharge = charge }
            return
        }
        restoreTrickPlane()
        combo.launch()
        tricks.cancelPop()
        tricks.charge = clamp(charge, 0, 1)
        // A sideways release puts some roll on the tama. Keep existing
        // spin, including backspin, and never wind it up on a straight pop.
        if grabbed == .ken && ball.invMass > 0 {
            let roll = -0.25 * ball.vel.x / ballGeo.radius
            if roll * ball.angVel >= 0 && abs(roll) > abs(ball.angVel) {
                bodies[1].angVel = roll
            }
        }
        let g = max(1, abs(gravity.y))
        if grabbed == .ken && ballCenter.y < kenOrigin.y {
            // One upward impulse for a hanging tama. Calibrate the energy
            // for the string length and gravity, independently of
            // the actual drop, wrist pose and eventual catch.
            let rise = stringLength + 0.16 + 0.18 * tricks.charge
            if ball.invMass > 0 { bodies[1].vel.y += sqrt(2 * g * rise) }
            tricks.pullAnchor = Rot(handAngle).apply(kenGeo.stringAnchor - grabLocal)
            wake()
            return
        }
        startFlight()
    }

    private func startFlight(swap: (side: Double, fall: Double)? = nil) {
        let g = max(1, abs(gravity.y))
        // Freeze the gravity-dependent flight time at launch so a settings
        // change during a trick cannot jump past a timing window.
        tricks.duration = (0.70 + 0.30 * tricks.charge) * sqrt(Self.defaultGravity / g)
        tricks.popStart = time
        // A buffered pop can start inside guideTrick, just before collision
        // detection. The old seat must not count as contact on the new arc.
        tricks.passing = true
        tricks.launchPoint = grabbed == .ball ? kenOrigin : ballCenter
        // Freeze the launch plane and available lift before any wrist turns.
        let reach: Double
        if grabbed == .ball {
            reach = -baseCupCenter * 0.001
            tricks.arcBase = (swap == nil ? ballCenter : armPos) + Vec2(0, reach)
            if swap == nil, seatedOnSpike, ken.rot.c < -0.95 {
                tricks.spikeRelease = ken.angle
            } else {
                presentBall(swap.map { $0.side * 0.45 } ?? .pi / 2)
            }
        } else {
            let quarter = Double.pi / 2
            let square = (handAngleGoal / quarter).rounded() * quarter
            handAngleGoal = square
            // Use the same lift from every face. The hand takes up any
            // difference in string clearance as the ken turns below it.
            reach = (KenDesign.tipY - BallDesign.bottomY) * 0.001
            let plane = armPos + Rot(square).apply(kenGeo.designOrigin - grabLocal + seat)
            tricks.arcBase = Vec2(swap == nil ? ballCenter.x : plane.x, plane.y)
        }
        tricks.touched = false
        let tapHeight = min(0.18, max(0.025, stringLength - 0.19))
        let headroom = max(0, stringLength - reach - ballGeo.radius - 0.012 - tapHeight)
        tricks.height = tapHeight + tricks.charge * min(0.12, headroom)
        if let swap {
            let throwingKen = grabbed == .ball
            let landing = tricks.arcBase - (throwingKen ? kenGeo.designOrigin : ballGeo.center)
            tricks.juggle = Juggle(body: throwingKen ? ken : ball, landing: landing,
                                   height: tricks.height, duration: tricks.duration,
                                   side: swap.side, incomingFall: swap.fall)
        }
        wake()
    }

    private func presentBall(_ angle: Double) {
        handAngleGoal = angle + ((ball.angle - angle) / (2 * .pi)).rounded() * 2 * .pi
    }

    // After Q, adjust the incoming grip's landing independently.
    private var queuingLanding: Bool { swapQueued || (turningGrip && tricks.nextPopCharge != nil) }
    private var currentAim: LandingAim? { queuingLanding ? tricks.queuedLanding : tricks.landing?.aim }

    public func toggleLanding() {
        if selectingForBall {
            selectLanding(currentAim?.option == .airplane ? nil : .ball(turns: 2))
        } else if let alternate = handleAlternate {
            selectLanding(currentAim == nil ? alternate : nil)
        }
    }

    private func selectLanding(_ aim: LandingAim?) {
        if queuingLanding {
            tricks.queuedLanding = aim
            return
        }
        guard canSelectLanding, let u = popProgress else { return }
        let from = landingAngle(at: u)
        tricks.landing = aim.map { ($0, u, from) }
        if grabbed == .ball && tricks.spikeRelease == nil {
            presentBall(aimingAirplane ? .pi : .pi / 2)
        }
    }

    public func strike() {
        guard let u = popProgress, Self.strikeWindow.contains(u), !strikeReady, !swapQueued, !aimingWithBall else { return }
        tricks.strikeAt = u
        tricks.landing = nil
        if grabbed != .ball && face == 2 && tricks.grip != .candle {
            // A downspike is an explicit scoop. The player must first
            // line the inverted spike up with the ball's flight.
            let tip = kenDesignPoint(0, KenDesign.tipY)
            guard !flippingKen, abs(tip.x - ballCenter.x) < TrickState.downspikeRadius else { return }
            tricks.arcBase.x = ballCenter.x
            // A consistent sweep time makes early and late hits feel alike.
            tricks.downspike = Downspike(
                wrist: handAngleGoal, origin: kenOrigin, grip: handTarget, ballAngle: ball.angle,
                catchAt: u + 0.18,
                side: ballCenter.x - minX > 0.18 ? -1 : 1, lastGrip: handTarget
            )
        }
    }

    public func cushion() {
        guard let u = popProgress, u >= Self.cushionStart, u < 1, !cushioned, !downspiking else { return }
        tricks.cushionAt = u
    }

    /// Apply velocity corrections before the contact solver. Never relocate
    /// either piece. The string, floor, grip and catch still take impulses.
    private func steer(_ i: Int, to center: Vec2, velocity targetVelocity: Vec2 = .zero,
                       angle: Double? = nil, angularVelocity: Double = 0,
                       strength: Double = 1, h: Double) {
        let gain = 120.0 * strength
        let b = bodies[i]
        guard b.invMass > 0 else { return }
        let local = i == 0 ? kenGeo.designOrigin : ballGeo.center
        let error = center - b.worldPoint(local)
        var spin = b.angVel
        if let angle {
            let delta = angle - b.angle
            let limit = downspiking || tricks.freeSpin != nil ? 85.0 : 32.0
            spin = clamp(angularVelocity + atan2(sin(delta), cos(delta)) * gain, -limit, limit)
        }
        var velocity = targetVelocity + error * gain - cross(spin, b.rot.apply(local))
        if velocity.length > 4 { velocity = velocity.normalized * 4 }
        let response = 1 - exp(-330 * h * strength)
        bodies[i].vel += (velocity - b.vel) * response - gravity * (h * strength)
        bodies[i].angVel += (spin - b.angVel) * response
    }

    /// After the apex W supplies lift only. Hand the fall back to gravity
    /// below the launch plane or on first contact.
    private func guideBall(height: Double, driving: Bool, h: Double) {
        guard !tricks.touched, ball.invMass > 0 else { return }
        if driving {
            let vy = clamp((height - ballCenter.y) * 120, -4, 4)
            bodies[1].vel.y += (vy - ball.vel.y) * (1 - exp(-330 * h)) - gravity.y * h
        }

        attractLanding(h)
    }

    /// End assistance on the first actual impulse, including a hit that
    /// bounces back up before the next step. A roll is never a new drop.
    func finishBallApproach(_ contact: Contact, newFlight: Bool) {
        if strikeRebound && !tricks.struck && contact.kind == .ballKen {
            tricks.struck = true
            combo.record(grabbed == .ball ? .kenTap : .tap, at: time)
        }
        if yanking || downspiking || aimingAirplane {
            // A passing rim or a missed spike must never stop the action.
            if !tricks.touched, contact.kind == .ballKen, seatedOnSpike {
                tricks.touched = true
                recordLanding(contact, strength: 1, regularSpike: aimingAirplane && !cushioned)
            }
            return
        }
        // A bevel touch may precede the actual seat by a few substeps.
        // Preserve that approach briefly, but require a seated impulse.
        let spike = contact.kind == .ballKen && grabbed == .ken && face == 0 && !aimingBird
        let landing = (newFlight || (spike && spikeEntrySpeed != nil)) && onLandingTarget
        let firmSpike = spike && !cushioned
        if tricks.hangingPull { tricks.cancelPop() }
        if landing {
            if holdsOnContact { tricks.touched = true }
            let strength = firmSpike ? 1 : clamp(0.55 - contact.relativeVelocity * 0.16, 0.55, 1)
            recordLanding(contact, strength: strength, regularSpike: firmSpike)
        }
        guard tricks.popStart != nil, !tricks.touched, !tricks.passing,
              grabbed == .ken, !aimingAtRim, !downspiking else { return }
        tricks.touched = true
        if strikeReady && contact.kind == .ballKen && contact.normal.y > 0.5 {
            bodies[1].vel.y = max(ball.vel.y, sqrt(2 * abs(gravity.y) * 0.34 * tricks.height))
        }
    }

    /// Steady a close drop before contact. A spike can turn a downward-
    /// facing hole into line. A cup accepts any orientation.
    func attractLanding(_ h: Double) {
        guard !tricks.passing, !ballInFront, !ballKenNear, ball.vel.y < 0,
              abs(ken.angVel) < 2, cos(ken.angle + Double(face) * .pi / 2) > 0.96 else { return }
        let target = ken.worldPoint(kenGeo.designOrigin + seat)
        let gap = target - ballCenter
        let targetVelocity = ken.velocity(at: target - ken.pos)
        let fall = targetVelocity.y - ball.vel.y
        let spike = face == 0
        let jade = jadeCup
        if jade && abs(ball.z - ken.z) > 0.020 { return }
        let range = jade ? 0.085 : (spike ? 0.055 : 0.045)
        let height = jade ? 0.180 : (spike ? 0.140 : 0.110)
        guard fall > 0, gap.y < 0, gap.y > -height, abs(gap.x) < range else { return }

        // Scale the response with approach speed so a fast hanging pull
        // has about as much distance to line up as a seated pop.
        let speed = clamp(fall, 0.75, 3)
        let weight = ease((range - abs(gap.x)) / 0.018) * ease((height + gap.y) / 0.040)
        let response = weight * (1 - exp(-90 * speed * h))
        if spike {
            let delta = ken.angle - ball.angle
            guard cos(delta) > 0.15, ballCenter.y - ballGeo.radius > kenDesignPoint(0, KenDesign.tipY).y else { return }
            let tilt = atan2(sin(delta), cos(delta))
            let spin = clamp(tilt * 38, -20, 20) * speed
            bodies[1].angVel += (spin - ball.angVel) * response
        }
        let gain = spike || jade ? 32.0 : 24.0
        let limit = (jade ? 0.9 : 0.65) * speed
        let pull = clamp(gap.x * gain * speed - ball.vel.x, -limit, limit)
        bodies[1].vel.x += pull * response
    }

    var seatedOnSpike: Bool {
        (ballCenter - kenDesignPoint(0, KenDesign.tipY - BallDesign.bottomY)).length < 0.006
    }

    /// A nearby ball passing in front of the ken must stay free.
    private var restingSeat: Vec2? {
        guard !ballInFront, abs(ken.z - ball.z) < 0.006, ken.invMass > 0, ball.invMass > 0,
              (ball.vel - ken.velocity(at: ballCenter - ken.pos)).length < 0.5 else { return nil }
        let local = ken.rot.applyInverse(ballCenter - kenOrigin)
        if let edge = boxCatch, edge.supports(local) { return local }
        return (0..<4).contains { (local - seat(for: $0)).length < 0.006 } ? local : nil
    }

    // A rim graze or a hit on the shaft isn't a seated catch.
    private var onLandingTarget: Bool {
        guard let grabbed else { return false }
        if grabbed == .ken && face == 0 && !aimingBird { return seatedOnSpike }
        if let edge = boxCatch {
            // A corner brushing the ledge while sliding off isn't a new catch.
            let local = ken.rot.applyInverse(ballCenter - kenOrigin)
            return abs(ken.rot.s) > 0.96 && local.x * ken.rot.s > 0 && edge.supports(local)
        }
        let target = grabbed == .ball ? seat(for: ballGripPose.face) : seat
        return (ballCenter - ken.worldPoint(kenGeo.designOrigin + target)).length < 0.016
    }

    // Face 2 is the base. Each positive quarter-turn brings the next
    // lower numbered face down onto the ball.
    private var ballGripPose: (face: Int, angle: Double) {
        let turns = tricks.landing?.aim.turns ?? 0
        return ((2 - turns) % 4, Double(turns) * .pi / 2)
    }

    // Let the ken rise clear. A second tap continues from the pitch
    // already in progress without restarting upright or interrupting a flip.
    private func landingAngle(at u: Double) -> Double {
        guard let landing = tricks.landing else { return 0 }
        let start = max(0.32, landing.at)
        let delta = ballGripPose.angle - landing.from
        return landing.from + atan2(sin(delta), cos(delta)) * ease((u - start) / (0.88 - start))
    }

    private var baseCupCenter: Double {
        cupPhysics == .cross ? KenDesign.crossBaseCenter : KenDesign.baseCupCenterY
    }

    private var baseSeat: Vec2 {
        Vec2(0, baseCupCenter + KenDesign.cupRadius - BallDesign.radius) * 0.001
    }

    // Local landing point on a square ken, in metres.
    private var seat: Vec2 {
        if case .bird(let left) = tricks.landing?.aim {
            // Rest the hole on the upper lip of the selected cup, with
            // the solid side of the ball against the taper of the spike.
            let side = left ? -1.0 : 1.0
            let lip = cupPhysics == .cross ? KenDesign.crossProfile.value(KenDesign.crossHalfLength)
                                          : KenDesign.saradoRadius(side * KenDesign.saradoHalfLength)
            let height = lip - BallDesign.bevelY
            let offset = KenDesign.spindleRadius(height) + BallDesign.radius
            return Vec2(side * offset, height) * 0.001
        }
        if aimingAtRim {
            // Let the rim enter the bevel far enough for the lip to take
            // the load. The contact solver stops the ball at the surface.
            let offset = cupPhysics == .cross ? 39.0 : 41.0
            return Vec2(face == 1 ? -offset : offset, KenDesign.baseY) * 0.001
        }
        return seat(for: face)
    }

    private func seat(for face: Int) -> Vec2 {
        let gap = KenDesign.cupRadius - BallDesign.radius
        switch face {
        case 1:
            if grabbed == .ken, let edge = cupPhysics.box { return edge.seat }
            let center = cupPhysics == .cross ? -KenDesign.crossCupCenter : KenDesign.bigCupCenterX
            return Vec2(center + gap, 0) * 0.001
        case 2: return baseSeat
        case 3:
            if grabbed == .ken, let box = cupPhysics.box { return Vec2(-box.seat.x, box.seat.y) }
            let center = cupPhysics == .cross ? KenDesign.crossCupCenter : KenDesign.smallCupCenterX
            return Vec2(center - gap, 0) * 0.001
        default: return Vec2(0, KenDesign.tipY - BallDesign.bottomY) * 0.001
        }
    }

    /// Spin independently of the wrist. Allow the spring to brake the ken
    /// before returning the grip to its usual point on the handle.
    var flipOffset: Double {
        guard let flip = tricks.flip else { return 0 }
        let phase = (time - flip.start) / (TrickState.flipDuration - 0.022)
        return Double(flip.direction) * 2 * .pi * ease(phase)
    }

    private func guideDownspike(_ down: Downspike, start: Double, u: Double, h: Double) {
        let reach = (u - start) / (down.catchAt - start)
        let follow = down.followThrough(u)
        let turn = -down.side * .pi
        handAngleGoal = down.wrist + turn * ease((follow - 0.18) / 0.75)
        let spike = kenGeo.designOrigin + Vec2(0, (KenDesign.tipY - BallDesign.bottomY) * 0.001)
        let gripToSeat = spike - grabLocal

        // Leave the ball on its original arc until entry. Carry its
        // downward velocity into the return, easing to rest over the hand.
        let t = min(u, down.catchAt)
        let height = 4 * tricks.height * t * (1 - t)
        let slope = 4 * tricks.height * (1 - 2 * t)
        let landing = armPos + Rot(down.wrist + turn).apply(gripToSeat)
        var center = lerp(tricks.arcBase + Vec2(0, height), landing, ease(follow))
        center.y += slope * Downspike.returnDuration * follow * (1 - follow) * (1 - follow)

        // Sweep the grip outside the ball, clear the top, then insert
        // straight down. Rotate around the seated ball on the way back.
        let around = sin(.pi * ease(reach / 0.79))
        let above = 0.060 * (1 - ease((reach - 0.76) / 0.24))
        let pivot = lerp(ballCenter, center, ease((follow - 0.9) / 0.1))
        let grip = pivot - ken.rot.apply(gripToSeat) + Vec2(0, above)
        handTarget = lerp(down.grip, grip, ease(reach / 0.69)) + Vec2(down.side * 0.095 * around, 0)
        handVel = (handTarget - down.lastGrip) / h
        tricks.downspike?.lastGrip = handTarget

        tricks.passing = reach < 0.82
        if !tricks.passing { ballInFront = false }
        let delta = down.wrist - down.ballAngle
        let angle = down.ballAngle + atan2(sin(delta), cos(delta)) * ease(reach / 0.76)
        // After insertion, carry the ball through the fast wrist roll
        // without waiting for an angle error to build up.
        steer(1, to: center, angle: reach < 1 ? angle : ken.angle,
              angularVelocity: reach < 1 ? 0 : ken.angVel, h: h)
    }

    /// A flick and a matching brake, with free rotation between them.
    /// Neither applies a linear impulse.
    private func spinAirborneKen(phase: Double, direction: Int, h: Double) {
        let ramp = 0.12
        func envelope(_ t: Double) -> Double {
            ease(t / ramp) - ease((t - 1 + ramp) / ramp)
        }
        let rate = Double(direction) * 2 * .pi / (TrickState.flipDuration * (1 - ramp))
        bodies[0].angVel += rate * (envelope(phase) - envelope(phase - h / TrickState.flipDuration))
    }

    private func guideJuggle(_ swap: Juggle, free: Int, u: Double, point: Vec2, rotation: Double, h: Double) {
        guard bodies[free].invMass > 0 else { return }
        // The two starts have different heights. Use the same constant
        // downward acceleration as the W arc once past its apex.
        let acceleration = u < 0.5 ? swap.riseAcceleration : tricks.fallAcceleration
        let assist = free == 0 && !flippingKen ? ease((u - 0.62) / 0.33) : 0
        bodies[free].vel.y -= (gravity.y + acceleration) * (1 - assist) * h
        if assist > 0 {
            steer(0, to: point, angle: rotation, strength: assist, h: h)
        } else if free == 1 {
            attractLanding(h)
        }
        let release = tricks.duration * Juggle.release
        let t = u / Juggle.release
        // Both pieces are airborne during the scoop. Carry the incoming
        // arc through the release as the hand starts to take the weight.
        bodies[1 - free].vel.y -= (gravity.y + swap.incomingFall) * (1 - ease(t)) * h
        let previous = t - h / release
        guard previous < 1 else { return }
        let fraction = ease(t) - ease(previous)
        // A short lateral stroke creates clearance, then the throw drifts
        // back across the hand. No sideways force after release.
        let stroke = cos(2 * .pi * clamp(previous, 0, 1)) - cos(2 * .pi * clamp(t, 0, 1))
        bodies[free].vel += swap.push * fraction
        bodies[free].vel.x -= swap.stroke / release * stroke
        bodies[free].angVel += swap.roll * fraction
    }

    /// Queue an early press until the current pop clears the tip.
    @discardableResult
    public func yank() -> Bool {
        guard canYankPop, !yankQueued, ken.invMass > 0, ball.invMass > 0 else { return false }
        tricks.yankQueued = true
        pullAfterPop()
        return true
    }

    private func pullAfterPop() {
        guard canYankPop else {
            tricks.yankQueued = false
            return
        }
        guard !flippingKen, cos(ken.angle) > 0.98 else { return }
        if let u = popProgress {
            guard u >= Self.yankWindow.lowerBound else { return }
        } else {
            guard tricks.hangingPull, ballCenter.y > kenOrigin.y + 0.08 else { return }
        }
        let scale = sqrt(Self.defaultGravity / max(1, -gravity.y))
        // Take up the actual wrapped slack and follow through far enough
        // to load the string even if the ball is already descending.
        let distance = clamp(-tether.c + 0.060 + max(0, -ball.vel.y) * scale * 0.12, 0.065, 0.45)
        let fall = tricks.hangingPull ? nil : tricks.fallAcceleration
        tricks.cancelPop()
        tricks.yank = Yank(start: time, timeScale: scale, distance: distance,
                           duration: 0.025 + distance / 5.6, fall: fall)
    }

    private func guideYank(_ yank: Yank, h: Double) {
        let t = (time - yank.start) / yank.timeScale
        // Preserve W's flight until the first tug. From then on only
        // gravity, the tether and normal landing assistance act.
        if let fall = yank.fall {
            if tether.impulse > 0 || t >= yank.duration {
                tricks.yank?.fall = nil
            } else {
                bodies[1].vel.y -= (gravity.y + fall) * h
            }
        }
        // Absorb the rebound on a seated hit. A miss stays free.
        if tricks.touched {
            let up = ken.rot.apply(Vec2(0, 1))
            let rebound = dot(ball.vel - ken.velocity(at: ballCenter - ken.pos), up)
            if rebound > 0 { bodies[1].vel -= up * (rebound * (1 - exp(-360 * h))) }
        }
        let recover = ease((t - yank.duration - 0.035) / (0.090 + yank.distance / 3.6))
        let offset = yank.distance * (recover - ease(t / yank.duration))
        if t >= yank.duration { attractLanding(h) }
        if recover >= 1 { tricks.yank = nil }
        handTarget = armPos + Vec2(0, offset)
        handVel = armVel + Vec2(0, (offset - yank.lastOffset) / h)
        tricks.yank?.lastOffset = offset
    }

    private func guideGripTurn(_ turn: GripTurn, h: Double) {
        // Roll around the midpoint between the old and new grip.
        let u = min(1, (time - turn.start) / GripTurn.duration)
        let angle = turn.turn * ease(u)
        let radius = Rot(angle).apply(turn.offset) * 0.5
        handAngleGoal = turn.wrist + angle
        handTarget = armPos + turn.offset * 0.5 + radius
        handVel = armVel + cross(turn.turn * 6 * u * (1 - u) / GripTurn.duration, radius)

        // Follow the actual wrist, including spring lag, at the contact point.
        let toBall = grabbed == .ball
        let held = toBall ? ball : ken
        let wrist = toBall ? ball.angle - turn.relativeAngle : ken.angle
        let span = Rot(wrist).apply(turn.seat)
        let point = toBall ? ballCenter - span : kenOrigin + span
        steer(toBall ? 0 : 1, to: point, velocity: held.velocity(at: point - held.pos),
              angle: toBall ? wrist : wrist + turn.relativeAngle, angularVelocity: held.angVel, h: h)
        // Steady the ken on the dama until the player moves or pops it.
        if !turningGrip && (!toBall || tricks.nextPopCharge != nil || armVel.length > 1.2 ||
                            (point - kenOrigin).length > 0.028) {
            tricks.gripTurn = nil
            if let charge = tricks.nextPopCharge {
                let queued = tricks.queuedLanding
                pop(charge: charge)
                if let queued { selectLanding(queued) }
            }
        }
    }

    func guideTrick(_ h: Double) {
        if let turn = tricks.gripTurn {
            guideGripTurn(turn, h: h)
            return
        }
        if yankQueued { pullAfterPop() }
        if let yank = tricks.yank {
            guideYank(yank, h: h)
            return
        }
        if let flip = tricks.flip, time - flip.start >= TrickState.flipDuration {
            // Fold the completed revolution into the wrist so any A/D
            // turns made during the flip survive the handoff.
            finishFlip(direction: flip.direction)
            combo.record(flip.direction > 0 ? .flip : .reverseFlip, at: time)
            tricks.flip = nil
            if let next = tricks.nextFlip {
                tricks.nextFlip = nil
                flipKen(direction: next)
            }
        }
        tricks.passing = tricks.flip != nil
        if swapQueued {
            if let u = popProgress, u > Self.swapWindow.upperBound || tricks.touched {
                tricks.swapQueued = false
                tricks.queuedLanding = nil
            } else if swapReady {
                swapGrip()
            }
        }
        if tricks.hangingPull {
            // A hanging pull stays ballistic until the first close descent.
            if ball.vel.y <= 0 && ballCenter.y < kenOrigin.y {
                tricks.cancelPop()
            } else {
                attractLanding(h)
            }
            return
        }
        guard tricks.popStart != nil || tricks.balance else { return }
        // A balanced catch keeps the final target after the arc ends.
        let u = tricks.popStart.map { (time - $0) / tricks.duration } ?? 1.3
        let holdingBall = grabbed == .ball
        let down = tricks.downspike
        let precision = holdingBall || aimingAtRim
        // Keep the ball guided through the wrist's braking time after a scoop.
        let end = down.map { $0.catchAt + Downspike.returnDuration + 0.065 / tricks.duration } ?? 1.04
        if u >= end && tricks.popStart != nil {
            if let charge = tricks.nextPopCharge {
                tricks.popStart = nil
                pop(charge: charge)
                return
            }
            // Seated stalls and caps hold without X. A miss must still fall away.
            tricks.balance = !flippingKen && (holdsOnContact ? tricks.touched : holdingBall && tricks.soft)
            tricks.popStart = nil
            tricks.juggle = nil
            if !tricks.balance {
                tricks.cancelPop()
                return
            }
        }
        if let down, let start = tricks.strikeAt {
            guideDownspike(down, start: start, u: u, h: h)
            return
        }

        // A strike shortens the first arc. The free ken has a scripted
        // bounce, while the ball must actually make contact to rebound.
        let hit = tricks.strikeAt != nil
        let freeThrow = juggling && !hit && !aimingAtRim && !tricks.touched && u < 1
        let contact = 0.785
        let rebound = 0.815
        let arc = { (x: Double) in max(0, 4 * x * (1 - x)) }
        var lift = arc(u)
        if hit, let start = tricks.strikeAt {
            if u < contact {
                lift += (arc(u / contact) - lift) * ease((u - start) / (contact - start))
            } else {
                lift = 0.34 * arc((u - rebound) / (1 - rebound))
            }
        }
        var handLift = 0.0
        if let start = tricks.cushionAt {
            // Match the falling piece and ease out its approach speed.
            if !freeThrow { lift *= 1 - ease((u - start) / (1 - start)) }
            let dip = ease((u - start) / max(0.06, 1 - start)) * (1 - ease((u - 1) / 0.04))
            handLift -= 0.009 * dip
        }
        // Only the explicit precision moves use a guided approach.
        let approachStart = max(0.56, tricks.landing?.at ?? 0)
        let approach = ease((u - approachStart) / ((hit ? contact : 0.94) - approachStart))
        let base = lerp(tricks.launchPoint, tricks.arcBase, ease(u / 0.36))
        let offset = Vec2(0, lift * tricks.height)
        let free: Int
        var point: Vec2
        var targetVelocity = Vec2.zero
        var rotation = 0.0
        if holdingBall {
            free = 0
            let pose = ballGripPose
            let target = ballCenter - Rot(pose.angle).apply(seat(for: pose.face))
            point = lerp(base, target, approach) + offset
            rotation = landingAngle(at: u)
            // Pull straight out of the hole before rotating.
            if let release = tricks.spikeRelease {
                if kenOrigin.y - ballCenter.y < ballGeo.radius + KenDesign.tipY * 0.001 && u < 0.20 {
                    rotation = release
                } else {
                    tricks.spikeRelease = nil
                    presentBall(aimingAirplane ? .pi : .pi / 2)
                }
            }
            if let spin = tricks.freeSpin {
                let phase = (time - spin.start) / TrickState.flipDuration
                if freeThrow {
                    spinAirborneKen(phase: phase, direction: spin.direction, h: h)
                } else {
                    rotation += Double(spin.direction) * 2 * .pi * min(phase, 1)
                }
                if phase >= 1 {
                    combo.record(spin.direction > 0 ? .flip : .reverseFlip, at: time)
                    tricks.freeSpin = nil
                }
            }
            if hit { rotation += 0.14 * max(0, 1 - abs(u - contact) / 0.12) }
        } else {
            free = 1
            point = base + offset
            if aimingAtRim {
                let rim = ken.worldPoint(kenGeo.designOrigin + seat)
                point = lerp(base, rim, approach) + offset
                targetVelocity = ken.velocity(at: rim - ken.pos) * approach
            }

            // Reach up with the ken when turning would pull the string taut.
            // Reserve space for the wrap around the ball and grip lag.
            let release = ease((u - 0.70) / 0.12)
            if release < 1 {
                let anchor = armPos + Rot(handAngle).apply(kenGeo.stringAnchor - grabLocal)
                let span = max(0, stringLength - 0.075)
                let dx = point.x - anchor.x
                let clearance = sqrt(max(0, span * span - dx * dx))
                handLift += (1 - release) * max(0, point.y - anchor.y - clearance)
            }
        }
        handTarget = armPos + Vec2(0, handLift)
        handVel = armVel
        // Follow through a few millimetres so contact drives the rebound.
        if hit { point.y -= 0.007 * max(0, 1 - abs(u - contact) / 0.035) }
        if tricks.balance {
            // Leave room for the arm to catch up after hit stop. A sharp
            // flick still knocks the ball off, even on a cushioned stall.
            let speedLimit = aimingAtRim ? (cushioned ? 2.0 : 1.65) : 1.2
            if (point - (holdingBall ? kenOrigin : ballCenter)).length > 0.028 || armVel.length > speedLimit {
                tricks.cancelPop()
                return
            }
        }
        tricks.passing = tricks.passing || u < (hit ? 0.75 : 0.82)
        if !tricks.passing && ballInFront && cupPhysics.box == nil { ballInFront = false }
        if freeThrow, let swap = tricks.juggle {
            guideJuggle(swap, free: free, u: u, point: point, rotation: rotation, h: h)
        } else if precision {
            steer(free, to: point, velocity: targetVelocity, angle: rotation, h: h)
        } else if u < 0.5 {
            // Guide the centre through the rise without braking its spin.
            steer(1, to: point, h: h)
        } else {
            guideBall(height: point.y, driving: u < (hit ? contact : 1), h: h)
        }
    }
}
