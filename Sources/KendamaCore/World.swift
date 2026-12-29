import Foundation

public enum BodyID: Int, Sendable {
    case ken = 0
    case ball = 1
}

public struct Body: Sendable {
    /// Centre of mass, metres.
    public var pos: Vec2
    public private(set) var angle: Double
    public private(set) var rot: Rot
    public var vel = Vec2.zero
    /// Depth in metres, positive out of the original play plane.
    public var z = 0.0
    public var vz = 0.0
    public var angVel = 0.0
    public internal(set) var mass: Double
    public internal(set) var inertia: Double
    public var invMass: Double
    public var invInertia: Double

    init(pos: Vec2, angle: Double, mass: Double, inertia: Double) {
        self.pos = pos
        self.angle = angle
        self.rot = Rot(angle)
        self.mass = mass
        self.inertia = inertia
        invMass = 1 / mass
        invInertia = 1 / inertia
    }

    public mutating func setAngle(_ a: Double) {
        angle = a
        rot = Rot(a)
    }

    @inlinable public func worldPoint(_ local: Vec2) -> Vec2 { pos + rot.apply(local) }
    @inlinable public func localPoint(_ world: Vec2) -> Vec2 { rot.applyInverse(world - pos) }
    @inlinable public func velocity(at r: Vec2) -> Vec2 { vel + cross(angVel, r) }
}

public struct ImpactEvent: Sendable {
    public enum Kind: Int, Sendable, CaseIterable {
        case ballKen, ballGround, kenGround
    }
    public var kind: Kind
    /// Closing speed along the contact normal, m/s.
    public var speed: Double
    public var position: Vec2
    public var isLanding: Bool
}

public struct Landing: Sendable {
    public let time: Double
    /// Direction of travel into a scored seat. Hand transfers and
    /// deliberate rebounds have no landing plane.
    public internal(set) var seatAxis: SIMD3<Double>?
    public let strength: Double
    /// Closing motion in the play plane, in metres per second.
    public let approach: Vec2
    /// Contact relative to the crosspiece in ken space. Hand catches have no shared pivot.
    public let pivot: Vec2?
    public internal(set) var regularSpike = false
    public internal(set) var held = 0.0
}

struct Contact {
    var a: Int  // -1 = the static world
    var b: Int
    var point: Vec2
    var normal: Vec2  // from a to b
    var nz = 0.0
    var separation: Double
    var friction: Double
    var restitution: Double
    var rolling: Double
    var kind: ImpactEvent.Kind
    var rA = Vec2.zero
    var rB = Vec2.zero
    var normalMass = 0.0
    var tangentMass = 0.0
    var rollingMass = 0.0
    var normalImpulse = 0.0
    var tangentImpulse = 0.0
    var depthFriction = 0.0
    var rollingImpulse = 0.0
    var maxNormalImpulse = 0.0
    var relativeVelocity = 0.0
    var incoming = SIMD3<Double>.zero
}

/// Soft-constraint coefficients (implicit spring-damper used only to bleed
/// off position error; the velocity constraint itself stays rigid).
struct Softness {
    var biasRate: Double
    var massScale: Double
    var impulseScale: Double

    init(hertz: Double, zeta: Double, h: Double) {
        let omega = 2 * Double.pi * hertz
        let a1 = 2 * zeta + h * omega
        let a2 = h * omega * a1
        let a3 = 1 / (1 + a2)
        biasRate = omega / a1
        massScale = a2 * a3
        impulseScale = a3
    }
}

/// The whole toy: ken + tama + string inside a room whose floor and walls are
/// the edges of the screen. SI units throughout (metres, kilograms, seconds).
public final class KendamaWorld {
    // MARK: Materials

    public var cupPhysics: CupPhysics = .standard {
        didSet {
            guard oldValue != cupPhysics else { return }
            if oldValue == .cross || cupPhysics == .cross {
                kenGeo = KenGeometry.make(cross: cupPhysics == .cross)
            }
            wake()
        }
    }

    /// Lacquered wood on wood.
    public var ballKenFriction = 0.35
    public var ballKenRestitution = 0.40
    public var groundFriction = 0.45
    public var ballGroundRestitution = 0.43
    public var kenGroundRestitution = 0.25
    /// Rolling resistance as a lever arm (metres): torque ≤ arm × normal force.
    public var rollingResistance = 0.0015
    /// Below this closing speed a touch does not bounce at all; the bounce
    /// then fades in up to `restitutionFullSpeed`. Light taps on real wood
    /// are dead, and without this everything chatters.
    public var restitutionThreshold = 0.06
    public var restitutionFullSpeed = 0.45
    /// The string is a stiff, heavily damped spring (a braided nylon string
    /// of this length is around 1.5–2 kN/m), so going taut is a firm tug
    /// spread over a few milliseconds rather than an instantaneous jerk, and
    /// it gives almost nothing back.
    public var stringHertz = 35.0
    public var stringDampingRatio = 0.7
    /// Stretch (as a fraction of its length) at which the string stops giving.
    public var stringMaxStretch = 0.015
    /// Friction where the string leaves the ball, 1/s: a ball hanging on a
    /// taut string stops rocking about its string hole.
    public var stringHoleDamping = 5.0
    /// How quickly a ball swinging on a taut string loses its swing, 1/s.
    /// Stands in for friction at the hole in the sarado and, mostly, for the
    /// way a hand unconsciously steadies a swinging weight. Without it a
    /// pendulum this size keeps swinging for the better part of a minute.
    public var swingDamping = 1.2
    /// Spin lost to the air and the trailing string, 1/s, per body.
    public var spinDamping: [Double] = [0.05, 0.6]
    public var linearDamping = 0.01
    public var angularDamping = 0.0
    /// ½·ρ·Cd·A for each body (quadratic air drag), kg/m.
    public var dragCoefficient: [Double] = [2.8e-3, 8.0e-4]

    // MARK: State

    public internal(set) var bodies: [Body]
    public private(set) var kenGeo: KenGeometry
    public let ballGeo: BallGeometry
    public internal(set) var rope: Rope
    public static let defaultGravity = 22.0
    public var gravity = Vec2(0, -KendamaWorld.defaultGravity)
    // Above Earth gravity the same drop hits the tether faster. Scale
    // spring response and the arm's pull to retain the same range of motion.
    var gravityScale: Double { sqrt(max(1, -gravity.y / 9.81)) }
    public private(set) var stringLength: Double
    public var minX: Double
    public var maxX: Double
    public var floorY: Double
    public var substepHz = 2000.0
    public var velocityIterations = 4
    public var relaxIterations = 2
    public private(set) var isSleeping = false
    public private(set) var time = 0.0

    // MARK: Hand (mouse grip)

    public private(set) var grabbed: BodyID?
    /// Stiffness of the grip expressed as the natural frequency of the held body.
    public var handHertz = 14.0
    /// Time constant of the arm's velocity response, seconds.
    public var handSmoothing = 0.045
    public var handDampingRatio = 1.0
    /// A wrist holds its angle more firmly than fingers hold a position.
    public var handAngularHertz = 30.0
    public var handMaxForce = 60.0
    public var handMaxTorque = 3.0
    public private(set) var handAngle = 0.0
    /// Where the wrist is turning to; `handAngle` eases toward it.
    var handAngleGoal = 0.0
    var tricks = TrickState()
    var combo = Combo()
    public var comboCount: Int { combo.count }
    package var recentMoves: [Combo.Move] { combo.recentMoves }
    public var comboText: String { combo.text }
    var grabLocal = Vec2.zero
    /// The arm behind the grip. A mouse can cross the room in a fifth of a
    /// second; an arm cannot. The hand chases the pointer but can only
    /// accelerate and move like a person's, which is what keeps the ball
    /// from being whipped about.
    public var armMaxAcceleration = 19.6
    public var armMaxSpeed = 3.0
    var armPos = Vec2.zero
    var armVel = Vec2.zero
    var pointerVel = Vec2.zero
    var handTarget = Vec2.zero
    var handVel = Vec2.zero
    var lastHand = Vec2.zero

    // MARK: Solver scratch

    var contacts: [Contact] = []
    var hand = HandState()
    var tether = TetherState()
    let contactMargin = 0.003
    /// Automatic clearance for mouse-only play. Taking manual control of
    /// depth switches contacts and the string to free depth until reset.
    public internal(set) var ballInFront = false
    public private(set) var manualDepth = false
    public private(set) var handDepth = 0.0
    var ballKenNear = false
    let maxDepth = 0.006
    let maxPushout = 3.0
    private var accumulator = 0.0
    private var quietTime = 0.0
    private var impacts: [Double] = [0, 0, 0]
    private var impactPos: [Vec2] = [.zero, .zero, .zero]
    private var landed = false
    private var lastContactTime = 0.0
    private var returningFromFlight: Bool { time - lastContactTime > 0.055 }
    private var spikeEntry: (time: Double, speed: Double)?
    var spikeEntrySpeed: Double? {
        guard let entry = spikeEntry, time - entry.time < 0.035 else { return nil }
        return entry.speed
    }
    public internal(set) var lastLanding: Landing?
    var ropeSpeed = 0.0
    private var ropeSnapshot: [Vec2] = []
    private var ropeStretchCheck = 0
    private var ropeDrapes = true
    private var ropeTaut = false
    public var ropeSpeedForDiagnostics: Double { ropeSpeed }

    public init(minX: Double, maxX: Double, floorY: Double, stringLength: Double = 0.40) {
        kenGeo = KenGeometry.make()
        ballGeo = BallGeometry.make()
        self.minX = minX
        self.maxX = maxX
        self.floorY = floorY
        self.stringLength = stringLength
        bodies = [
            Body(pos: .zero, angle: 0, mass: kenGeo.mass, inertia: kenGeo.inertia),
            Body(pos: .zero, angle: 0, mass: ballGeo.mass, inertia: ballGeo.inertia),
        ]
        rope = Rope(from: .zero, to: Vec2(0, 0.1), length: stringLength, segments: 40)
        contacts.reserveCapacity(32)
        resetStanding(x: (minX + maxX) / 2)
    }

    // MARK: Accessors

    public var ken: Body { bodies[0] }
    public var ball: Body { bodies[1] }
    /// World position of the ken's design origin (centre of the sarado).
    public var kenOrigin: Vec2 { bodies[0].worldPoint(kenGeo.designOrigin) }
    public var ballCenter: Vec2 { bodies[1].worldPoint(ballGeo.center) }
    public var kenStringAnchor: Vec2 { bodies[0].worldPoint(kenGeo.stringAnchor) }
    public var ballStringAnchor: Vec2 { bodies[1].worldPoint(ballGeo.stringAnchor) }

    /// Converts a point in the ken's design frame (millimetres) to world space.
    public func kenDesignPoint(_ xmm: Double, _ ymm: Double) -> Vec2 {
        bodies[0].worldPoint(kenGeo.designOrigin + Vec2(xmm, ymm) * 0.001)
    }

    public var kineticEnergy: Double {
        bodies.reduce(0) { $0 + 0.5 * $1.mass * ($1.vel.lengthSquared + $1.vz * $1.vz) + 0.5 * $1.inertia * $1.angVel * $1.angVel }
    }

    public var potentialEnergy: Double {
        bodies.reduce(0) { $0 - $1.mass * dot(gravity, $1.pos) }
    }

    // MARK: Setup

    /// Places a body directly (testing and scripted poses).
    public func setBody(_ id: BodyID, pos: Vec2, angle: Double, vel: Vec2 = .zero, angVel: Double = 0) {
        combo = Combo()
        lastLanding = nil
        spikeEntry = nil
        lastContactTime = time
        landed = false
        bodies[id.rawValue].pos = pos
        bodies[id.rawValue].setAngle(angle)
        bodies[id.rawValue].vel = vel
        bodies[id.rawValue].angVel = angVel
        ballInFront = false
        ballKenNear = false
        wake()
    }

    /// Positions the ball so its geometric centre is at `center`.
    public func setBall(center: Vec2, angle: Double, vel: Vec2 = .zero, angVel: Double = 0) {
        let r = Rot(angle)
        setBody(.ball, pos: center - r.apply(ballGeo.center), angle: angle, vel: vel, angVel: angVel)
    }

    /// Positions the ken so its design origin (sarado centre) is at `origin`.
    public func setKen(origin: Vec2, angle: Double, vel: Vec2 = .zero, angVel: Double = 0) {
        let r = Rot(angle)
        setBody(.ken, pos: origin - r.apply(kenGeo.designOrigin), angle: angle, vel: vel, angVel: angVel)
    }

    /// Freezes a body in place (infinite mass) or releases it again.
    public func setPinned(_ id: BodyID, _ pinned: Bool) {
        let i = id.rawValue
        bodies[i].invMass = pinned ? 0 : 1 / bodies[i].mass
        bodies[i].invInertia = pinned ? 0 : 1 / bodies[i].inertia
        if pinned {
            bodies[i].vel = .zero
            bodies[i].vz = 0
            bodies[i].angVel = 0
        }
        wake()
    }

    /// Changes the ball's weight, keeping its shape (so inertia scales with it).
    public func setBallMass(_ kg: Double) {
        let pinned = bodies[1].invMass == 0
        bodies[1].mass = kg
        bodies[1].inertia = ballGeo.inertia * kg / ballGeo.mass
        if !pinned {
            bodies[1].invMass = 1 / bodies[1].mass
            bodies[1].invInertia = 1 / bodies[1].inertia
        }
        wake()
    }

    /// Adjusts the string's feel (drag, stiffness, damping) in place.
    public func tuneString(_ change: (inout Rope) -> Void) {
        change(&rope)
        wake()
    }

    public func setStringLength(_ length: Double) {
        stringLength = length
        rope.setLength(length)
        wake()
    }

    /// The classic resting pose: ken standing on its base cup, ball on the spike.
    public func resetStanding(x: Double) {
        resetStanding(x: x, y: floorY - KenDesign.baseY * 0.001 + 0.0002)
    }

    /// Put the toy back on the spike without releasing the pointer.
    public func resetInHand(at pointer: Vec2) {
        let gripY = KenDesign.gripY
        let y = max(floorY - KenDesign.baseY * 0.001 + 0.0002, pointer.y - gripY * 0.001)
        resetStanding(x: pointer.x, y: y)
        beginGrab(.ken, at: kenDesignPoint(0, gripY))
    }

    private func resetStanding(x: Double, y: Double) {
        impacts = [.zero, .zero, .zero]
        contacts.removeAll(keepingCapacity: true)
        tricks = TrickState()
        grabbed = nil
        manualDepth = false
        handDepth = 0
        tossInFlight = false
        tossFireAt = -1
        for i in bodies.indices {
            bodies[i].z = 0
            bodies[i].vz = 0
        }
        ballInFront = false
        ballKenNear = true
        let cx = clamp(x, minX + 0.06, maxX - 0.06)
        setKen(origin: Vec2(cx, y), angle: 0)
        let seat = cupPhysics.box.map { $0.uprightHeight * 1000 } ?? (KenDesign.tipY - BallDesign.bottomY)
        setBall(center: kenDesignPoint(0, seat + 0.2), angle: 0)
        resetRope()
        wake()
    }

    /// Lays the string out afresh between its two holes and lets it settle.
    public func resetRope() {
        var fresh = Rope(from: kenStringAnchor, to: ballStringAnchor, length: stringLength, segments: rope.segments, floorY: floorY)
        fresh.copyTuning(from: rope)
        rope = fresh
        ropeDrapes = true
        ropeTaut = false
        // Let it settle before anyone sees it (same step as the live simulation,
        // so it is already at the equilibrium it will keep).
        let h = 1 / substepHz
        for _ in 0..<Int(6 * substepHz) {
            rope.step(h: h, a: kenStringAnchor, b: ballStringAnchor, gravity: gravity,
                      floorY: floorY, minX: minX, maxX: maxX, ballCenter: ballCenter, ballRadius: ballGeo.radius)
        }
        rope.freeze()
    }

    public func wake() {
        isSleeping = false
        quietTime = 0
    }

    // MARK: Mouse interaction

    /// Which body (if any) is under a point. `tolerance` widens the target a little.
    public func hitTest(_ p: Vec2, tolerance: Double = 0.003) -> BodyID? {
        let lk = bodies[0].localPoint(p)
        let onBall = (p - ballCenter).lengthSquared
        // Whatever is drawn on top wins: the sarado normally covers the ball,
        // except while the ball is passing in front of the ken.
        if ballInFront && onBall < ballGeo.radius * ballGeo.radius { return .ball }
        if pointInPolygon(lk, kenGeo.saradoPoly) { return .ken }
        if onBall < ballGeo.radius * ballGeo.radius { return .ball }
        if pointInPolygon(lk, kenGeo.spindlePoly) { return .ken }
        let rt = ballGeo.radius + tolerance
        if onBall < rt * rt { return .ball }
        for k in 0..<8 {
            let a = Double(k) * Double.pi / 4
            let q = lk + Vec2(cos(a), sin(a)) * tolerance
            if pointInPolygon(q, kenGeo.spindlePoly) || pointInPolygon(q, kenGeo.saradoPoly) { return .ken }
        }
        return nil
    }

    /// Takes hold of a body at a world point. The grip keeps the body's
    /// current orientation; a ken that is nearly square is straightened.
    public func beginGrab(_ id: BodyID, at p: Vec2) {
        tricks = TrickState()
        takeGrip(id, at: p)
        lastHand = p
        armPos = p
        armVel = .zero
        pointerVel = .zero
    }

    /// A midair exchange changes the spring attachment while the arm
    /// continues to track the same pointer, with its existing velocity.
    func takeGrip(_ id: BodyID, at p: Vec2) {
        let b = bodies[id.rawValue]
        handDepth = b.z
        grabbed = id
        tossInFlight = false
        tossFireAt = -1
        grabLocal = b.localPoint(p)
        handTarget = p
        handVel = .zero
        handAngle = b.angle
        handAngleGoal = b.angle
        if id == .ken {
            let quarter = Double.pi / 2
            let snapped = (b.angle / quarter).rounded() * quarter
            if abs(snapped - b.angle) < 0.22 { handAngleGoal = snapped }
        }
        wake()
    }

    /// Shift the grip along the third axis. The held piece follows with
    /// inertia and can carry that momentum after release.
    public func moveInDepth(by distance: Double) {
        guard grabbed != nil || tossInFlight else { return }
        if ballInFront {
            bodies[1].z = 0.056
            ballInFront = false
        }
        tricks.cancelPop()
        manualDepth = true
        handDepth = clamp(handDepth + distance, -0.3, 0.3)
        wake()
    }

    func restoreTrickPlane() {
        guard manualDepth else { return }
        manualDepth = false
        handDepth = 0
        for i in bodies.indices {
            bodies[i].z = 0
            bodies[i].vz = 0
        }
        rope.setLength(stringLength)
    }

    public func endGrab() {
        combo = Combo()
        tricks = TrickState()
        grabbed = nil
        tossInFlight = false
        tossFireAt = -1
        wake()
    }

    // MARK: Toss and flip

    /// Reference flight time at Earth gravity, in seconds.
    public var tossAirTime = 0.5
    /// How close (metres) the thrown body's grip point must come to the
    /// pointer to be caught again.
    public var tossCatchRadius = 0.12
    /// True between a toss and the catch (or the miss).
    public private(set) var tossInFlight = false
    private var tossBody = BodyID.ken
    private var tossGoal = 0.0
    private var tossStartAngle = 0.0
    private var tossClock = 0.0
    private var tossFlight = 0.5
    private var tossDirection = 1
    private var tossLastDistance = Double.infinity
    /// When a delayed toss leaves the hand (simulation time), or −1.
    private var tossFireAt = -1.0

    /// Throws whatever is in the hand straight up with exactly enough spin
    /// for one full turn by the time it falls back to where it left.
    /// `direction` +1 flips counter-clockwise, −1 clockwise. Keep the pointer
    /// there and the hand catches it again.
    ///
    /// With popRider enabled, a ball sitting on the spike or a cup starts a
    /// classic ken flip: the ball is popped up first, the ken is flipped
    /// underneath it a moment later, and the ball comes back down onto it.
    @discardableResult
    public func toss(direction: Int = 1, popRider: Bool = true) -> Bool {
        guard let id = grabbed, !tossInFlight, !turningGrip else { return false }
        guard bodies[id.rawValue].invMass > 0 else { return false }
        tricks.gripTurn = nil
        let g = max(1.0, gravity.length)
        let riding = popRider && id == .ken && ballKenNear && !ballInFront && bodies[1].invMass > 0
            && hypot((bodies[1].vel - bodies[0].velocity(at: ballCenter - bodies[0].pos)).length,
                     bodies[1].vz - bodies[0].vz) < 0.5
        tossDirection = direction
        tossBody = id
        tossInFlight = true
        if riding {
            // Pop the ball; the ken follows once the ball is clear of it, on
            // a shorter flight so it is back in the hand before the ball lands.
            let kenFlight = tossAirTime * 0.62 / gravityScale
            let delay = 0.03 / gravityScale
            // Long enough aloft for the ken to be caught and steadied first.
            let pop = min(g * (delay + kenFlight + 0.17 / gravityScale) / 2, 6.0)
            bodies[1].vel = bodies[0].velocity(at: ballCenter - bodies[0].pos) + Vec2(0, pop)
            bodies[1].vz = bodies[0].vz
            tossFlight = kenFlight
            tossFireAt = time + delay
        } else {
            tossFlight = (popRider || manualDepth ? tossAirTime : min(0.20, tossAirTime)) / gravityScale
            launchHeld()
        }
        wake()
        return true
    }

    /// The moment the hand lets go.
    private func launchHeld() {
        guard let id = grabbed else {
            tossInFlight = false
            return
        }
        let i = id.rawValue, j = 1 - i
        let g = max(1.0, gravity.length)
        var up = min(g * tossFlight / 2, 6.0)
        var flight = 2 * up / g
        // How far can it rise before the string would pull it up short?
        let mine = id == .ken ? kenStringAnchor : ballStringAnchor
        let other = id == .ken ? ballStringAnchor : kenStringAnchor
        let reach = stringLength - 0.03 - (mine - bodies[i].pos).length
        let dx = mine.x - other.x, dy = mine.y - other.y
        let lateral = hypot(dx, bodies[i].z - bodies[j].z)
        let room = reach > lateral ? (reach * reach - lateral * lateral).squareRoot() - dy : 0
        if stringLength - hypot(lateral, dy) < 0.02 || room < 0.05 {
            // String already taut (or nearly): a real toss is a short upward
            // swing of the hand, and what hangs on the string comes up too.
            if bodies[j].invMass > 0 { bodies[j].vel.y += up }
        } else if room < up * up / (2 * g) {
            // Slack, but not much: a lower, quicker flip that stays within it.
            flight = (8 * room / g).squareRoot()
            up = g * flight / 2
        }
        bodies[i].vel.y += up
        // Spin for one turn over the flight, allowing for what the air takes.
        let loss = angularDamping + spinDamping[i]
        bodies[i].angVel = Double(tossDirection) * 2 * Double.pi / flight * (1 + loss * flight / 2)
        tossStartAngle = bodies[i].angle
        tossGoal = handAngleGoal + Double(tossDirection) * 2 * Double.pi
        tossClock = 0
        tossLastDistance = .infinity
        tossFlight = flight
        tossFireAt = -1
        grabbed = nil
    }

    /// Catches the tossed body if it has come back round to the hand.
    private func updateToss(pointer: Vec2, dt: Double) {
        guard tossInFlight, tossFireAt < 0 else { return }
        tossClock += dt
        let b = bodies[tossBody.rawValue]
        let grip = b.worldPoint(grabLocal)
        let turned = abs(b.angle - tossStartAngle)
        // Reach for it once it is nearly round and within arm's reach — at
        // its closest, not the instant it comes into range.
        let d = hypot((grip - pointer).length, b.z - handDepth)
        let closest = d > tossLastDistance || d < 0.03 || tossClock >= tossFlight
        tossLastDistance = d
        if tossClock > 0.55 * tossFlight && turned > 0.75 * 2 * Double.pi && d < tossCatchRadius && closest {
            grabbed = tossBody
            lastLanding = Landing(time: time, strength: 0.55, approach: b.vel - armVel, pivot: nil)
            tossInFlight = false
            // The hand meets it at its own speed, then steadies it and
            // squares it up to where the wrist was before the throw.
            armPos = grip
            armVel = b.velocity(at: grip - b.pos)
            handTarget = grip
            handVel = armVel
            handAngle = b.angle
            handAngleGoal = tossGoal
        } else if tossClock > tossFlight + 0.6 {
            tossInFlight = false  // missed
        }
    }

    func finishFlip(direction: Int) {
        let rotation = Double(direction) * 2 * .pi
        handAngle += rotation
        handAngleGoal += rotation
    }

    /// Turns the wrist.
    public func rotateHand(by delta: Double) {
        guard grabbed != nil, !turningGrip else { return }
        turnWrist(to: handAngleGoal + delta)
    }

    /// Turns the wrist one 45° notch (+1 counter-clockwise, −1 clockwise),
    /// landing on a multiple of 45° even if it started a little off.
    public func turnHandNotch(_ direction: Int) {
        guard grabbed != nil, !turningGrip else { return }
        tricks.turnUntil = time + TrickState.turnDuration
        let notch = Double.pi / 4
        turnWrist(to: ((handAngleGoal + Double(direction) * notch) / notch).rounded() * notch)
    }

    // MARK: Stepping

    /// Advances the simulation by `dt` seconds of real time. `hand` is where
    /// the mouse is now; the grip target is swept smoothly from the previous
    /// call's position so mouse sampling does not show up as jerk.
    public func advance(dt: Double, hand: Vec2) {
        let h = 1 / substepHz
        accumulator += dt
        var n = Int(accumulator / h)
        accumulator -= Double(n) * h
        if n > 400 {
            n = 400
            accumulator = 0
        }
        if isSleeping || n == 0 {
            lastHand = hand
            return
        }
        let from = lastHand
        // Smooth the pointer's velocity so uneven mouse sampling (0, 2, 1, 1 …
        // reports per frame) does not reach the hand as a rattle.
        let span = Double(n) * h
        let raw = (hand - from) / span
        pointerVel = pointerVel + (raw - pointerVel) * (handSmoothing > 1e-5 ? 1 - exp(-span / handSmoothing) : 1)
        for i in 0..<n {
            if grabbed != nil && tricks.hitStop <= 0 {
                stepArm(toward: lerp(from, hand, Double(i + 1) / Double(n)), h)
                handTarget = armPos
                handVel = armVel
            }
            substep(h)
        }
        lastHand = hand
        updateToss(pointer: hand, dt: Double(n) * h)
        updateSleep(Double(n) * h)
    }

    /// Fixed-step variant for tests: the hand stays where it was last put.
    public func run(seconds: Double, hand: Vec2? = nil) {
        let h = 1 / substepHz
        let n = Int((seconds / h).rounded())
        if let hand {
            handTarget = hand
            lastHand = hand
            armPos = hand
        }
        handVel = .zero
        armVel = .zero
        pointerVel = .zero
        let chunk = max(1, Int(substepHz / 60))
        var done = 0
        while done < n && !isSleeping {
            let m = min(chunk, n - done)
            for _ in 0..<m { substep(h) }
            done += m
            updateSleep(Double(m) * h)
        }
    }

    /// Moves the hand toward the pointer the way an arm would: match the
    /// pointer's speed, close any gap along a braking curve so it does not
    /// overshoot, and never exceed the arm's acceleration or speed.
    private func stepArm(toward pointer: Vec2, _ h: Double) {
        let acceleration = armMaxAcceleration * gravityScale * gravityScale
        let maxSpeed = armMaxSpeed * gravityScale
        let gap = pointer - armPos
        let d = gap.length
        var want = pointerVel
        if d > 1e-7 {
            let closing = min(d * 40, (1.7 * acceleration * d).squareRoot())
            want += gap * (closing / d)
        }
        let speed = want.length
        if speed > maxSpeed { want *= maxSpeed / speed }
        var a = (want - armVel) / 0.012
        // Stopping is easier than starting: allow harder braking.
        let limit = dot(a, armVel) < 0 ? acceleration * 1.6 : acceleration
        let mag = a.length
        if mag > limit { a *= limit / mag }
        armVel += a * h
        armPos += armVel * h
    }

    private func updateSleep(_ dt: Double) {
        let k = bodies[0], b = bodies[1]
        var quiet = grabbed == nil && !tossInFlight
            && abs(k.vz) < 0.004 && abs(b.vz) < 0.004
            && k.vel.length < 0.004 && b.vel.length < 0.004
            && abs(k.angVel) < 0.08 && abs(b.angVel) < 0.12
        if quiet {
            // The string must have stopped drifting too. Compare against a
            // snapshot so constraint jitter of a few microns does not count.
            if ropeSnapshot.count != rope.points.count {
                ropeSnapshot = rope.points
                quiet = false
            } else {
                for (p, q) in zip(rope.points, ropeSnapshot) where (p - q).lengthSquared > 1.0e-6 {
                    ropeSnapshot = rope.points
                    quiet = false
                    break
                }
            }
        } else {
            ropeSnapshot.removeAll(keepingCapacity: true)
        }
        if quiet {
            quietTime += dt
            if quietTime > 0.75 {
                isSleeping = true
                for i in 0..<2 {
                    bodies[i].vel = .zero
                    bodies[i].vz = 0
                    bodies[i].angVel = 0
                }
                rope.freeze()
            }
        } else {
            quietTime = 0
        }
    }

    func recordLanding(_ contact: Contact, strength: Double, regularSpike: Bool = false) {
        // The tip hits inside the bore. Show the hit at the visible seam.
        let point = seatedOnSpike ? kenDesignPoint(0, KenDesign.spikeBaseY) : contact.point
        // Use the load through the seat. A single bevel contact can face
        // sideways even when the spike entered the hole perfectly straight.
        let kenIncoming = downspiking || grabbed == .ball
        let axis = (kenIncoming ? ballCenter - point : point - ballCenter).normalized
        let speed = max(regularSpike ? spikeEntrySpeed ?? 0 : 0, -contact.relativeVelocity)
        let approach = axis * speed
        lastLanding = Landing(time: time, strength: strength, approach: approach,
                              pivot: ken.rot.applyInverse(point - kenOrigin), regularSpike: regularSpike)
        spikeEntry = nil
        // Four frames on a finisher, two on a normal catch at 60 Hz.
        // Let a deliberate strike rebound immediately for the follow-up.
        if !strikeRebound {
            let v = kenIncoming ? -contact.incoming : contact.incoming
            let magnitude = sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
            lastLanding?.seatAxis = magnitude > 0.05 ? v / magnitude : SIMD3(axis.x, axis.y, 0)
            combo.land(landingMove, at: time)
            tricks.hitStop = (yanking || downspiking ? 4.0 : 2.0) / 60
        }
        landed = true
        impacts[contact.kind.rawValue] = max(impacts[contact.kind.rawValue], speed)
        impactPos[contact.kind.rawValue] = contact.point
    }

    /// Strongest impacts since the last call, one per kind.
    public func drainImpacts() -> [ImpactEvent] {
        var out: [ImpactEvent] = []
        for kind in ImpactEvent.Kind.allCases {
            let isLanding = kind == .ballKen && landed
            guard impacts[kind.rawValue] > 0 || isLanding else { continue }
            out.append(ImpactEvent(kind: kind, speed: impacts[kind.rawValue], position: impactPos[kind.rawValue],
                                   isLanding: isLanding))
            impacts[kind.rawValue] = 0
        }
        landed = false
        return out
    }

    private func substep(_ h: Double) {
        // Pause the two bodies, rope and trick clock together on impact.
        if tricks.hitStop > 0 {
            tricks.hitStop -= h
            lastLanding?.held += h
            return
        }
        time += h
        if tossFireAt >= 0 && time >= tossFireAt { launchHeld() }
        if grabbed != nil {
            // Keep the scroll wheel smooth while letting key presses bite immediately.
            let tau = handSmoothing * (time < tricks.turnUntil || downspiking ? 0.085 : 0.4)
            handAngle += (handAngleGoal - handAngle) * (tau > 1e-5 ? 1 - exp(-h / tau) : 1)
        }
        if tricks.isActive { guideTrick(h) }
        else if jadeCup { attractLanding(h) }
        combo.update(at: time, inFlight: tricks.popStart != nil || tricks.hangingPull || yanking)
        // A grip change can unload the seat without a new landing.
        if tricks.gripTurn != nil {
            lastContactTime = time
            spikeEntry = nil
        }
        contacts.removeAll(keepingCapacity: true)
        collide()
        // Measure the drop along the spike before an off-centre hit on
        // the bevel redirects the ball. The bevel normal can be nearly horizontal.
        if returningFromFlight && ballKenNear && grabbed == .ken && !yanking && !downspiking {
            let closing = ken.velocity(at: ballCenter - ken.pos) - ball.velocity(at: ballCenter - ball.pos)
            let speed = dot(closing, ken.rot.apply(Vec2(0, 1)))
            spikeEntry = speed > 0 ? (time, speed) : nil
        }
        prepareContacts()
        prepareTether()

        // Gravity and air.
        for i in 0..<2 where bodies[i].invMass > 0 {
            var b = bodies[i]
            b.vel += gravity * h
            if manualDepth {
                if grabbed?.rawValue == i {
                    let omega = min(45, 2 * Double.pi * handHertz)
                    let a = omega * (omega * (handDepth - b.z) - 2 * b.vz)
                    b.vz += clamp(a, -armMaxAcceleration, armMaxAcceleration) * h
                }
                b.vz *= exp(-h * (linearDamping + swingDamping))
            }
            let speed = b.vel.length
            b.vel *= 1 / (1 + h * (linearDamping + dragCoefficient[i] * speed * b.invMass))
            b.angVel *= 1 / (1 + h * (angularDamping + spinDamping[i]))
            bodies[i] = b
        }

        prepareHand(h)
        let contactSoft = Softness(hertz: min(400, 0.2 * substepHz), zeta: 5, h: h)
        // The string gives like a damped spring up to its limit, then goes hard.
        let atLimit = tether.active && tether.c > stringLength * stringMaxStretch
        let tetherSoft = atLimit ? Softness(hertz: 0.2 * substepHz, zeta: 2, h: h)
            : Softness(hertz: min(stringHertz * gravityScale, 0.2 * substepHz), zeta: stringDampingRatio, h: h)
        for _ in 0..<velocityIterations {
            solveHand()
            solveTether(soft: tetherSoft, useBias: true, h: h)
            solveContacts(soft: contactSoft, useBias: true, h: h)
        }

        // Friction where the taut string leaves the ball: the ball turns with
        // the string rather than rocking freely about its string hole.
        if tether.active && tether.impulse > 0 {
            let pB = bodies[1].worldPoint(ballGeo.stringAnchor)
            let r = pB - tether.anchorA
            let r2 = r.lengthSquared
            if r2 > 1e-6 {
                let vA = bodies[0].velocity(at: tether.rA)
                if stringHoleDamping > 0 && bodies[1].invInertia > 0 {
                    let rel = bodies[1].velocity(at: pB - bodies[1].pos) - vA
                    let lineSpin = cross(r, rel) / r2
                    bodies[1].angVel += (lineSpin - bodies[1].angVel) * (1 - exp(-h * stringHoleDamping))
                }
                // The swing itself: bleed off sideways motion of the two ends
                // relative to each other, sharing it by mass.
                let wA = bodies[0].invMass, wB = bodies[1].invMass
                if swingDamping > 0 && wA + wB > 0 {
                    let rel = bodies[1].vel - vA
                    let side = rel - tether.n * dot(rel, tether.n)
                    let dv = side * (1 - exp(-h * swingDamping))
                    bodies[1].vel -= dv * (wB / (wA + wB))
                    bodies[0].vel += dv * (wA / (wA + wB))
                }
            }
        }

        // Integrate positions.
        for i in 0..<2 where bodies[i].invMass > 0 {
            var b = bodies[i]
            let speed = b.vel.length
            if speed > 20 { b.vel *= 20 / speed }
            b.angVel = clamp(b.angVel, -400, 400)
            b.pos += b.vel * h
            if manualDepth {
                b.z += b.vz * h
                if abs(b.z) > 0.32 {
                    b.z = clamp(b.z, -0.32, 0.32)
                    b.vz *= -0.25
                }
            }
            b.setAngle(b.angle + b.angVel * h)
            bodies[i] = b
        }
        advanceSeparations(h)

        // Relax: remove the velocity that position correction injected.
        for _ in 0..<relaxIterations {
            // Only once it has stretched as far as it will go is the string rigid.
            if tether.c > stringLength * stringMaxStretch { solveTether(soft: tetherSoft, useBias: false, h: h) }
            solveContacts(soft: contactSoft, useBias: false, h: h)
        }
        applyRestitution()

        // The downspike roll can briefly unload the spike without a new flight.
        if (downspiking || yanking) && tricks.touched { lastContactTime = time }
        for c in contacts where c.maxNormalImpulse > 0 {
            if c.b == BodyID.ball.rawValue {
                // Resting contact produces many impulses for a single catch.
                finishBallApproach(c, newFlight: c.kind == .ballKen && returningFromFlight)
                if c.kind == .ballKen { lastContactTime = time }
            }
            guard c.relativeVelocity < -0.06 else { continue }
            let k = c.kind.rawValue
            if -c.relativeVelocity > impacts[k] {
                impacts[k] = -c.relativeVelocity
                impactPos[k] = c.point
            }
        }

        // The slack string drapes over the ball. But a string cannot stay
        // wound around a sphere: once it is pulled tight it slips off to the
        // short way round. So: stop holding it against the ball when it is
        // taut or stretched, and only start again once it has come fully
        // clear — otherwise it would be shoved straight back where it was.
        let slack = tether.active ? -tether.c : .infinity
        if slack < 0.002 { ropeTaut = true } else if slack > 0.008 { ropeTaut = false }
        ropeStretchCheck -= 1
        if ropeStretchCheck <= 0 {
            ropeStretchCheck = 8
            if ropeTaut || rope.currentLength > stringLength * (1.004 + stringMaxStretch) {
                ropeDrapes = false
            } else if !ropeDrapes {
                let clear = ballGeo.radius - 0.001
                let c = ballCenter
                let pts = rope.points
                var inside = false
                for i in 1..<(pts.count - 1) where (pts[i] - c).lengthSquared < clear * clear {
                    inside = true
                    break
                }
                if !inside { ropeDrapes = true }
            }
        }
        // With linear depth interpolation along the rope, each projected
        // link has the same foreshortening as the complete chain.
        let dz = bodies[1].z - bodies[0].z
        if manualDepth {
            rope.setLength(sqrt(max(1e-8, stringLength * stringLength - dz * dz)))
        }
        let drape = ropeDrapes && abs(dz) < ballGeo.radius
        ropeSpeed = rope.step(h: h, a: kenStringAnchor, b: ballStringAnchor, gravity: gravity,
                              floorY: floorY, minX: minX, maxX: maxX,
                              ballCenter: ballCenter, ballRadius: ballGeo.radius, collideBall: drape)
    }
}
