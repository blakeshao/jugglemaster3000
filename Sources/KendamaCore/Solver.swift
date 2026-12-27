import Foundation
import simd

// Sequential-impulse solver run at a very small time step ("soft step"):
// solve with position-error bias → integrate → relax without bias →
// restitution. Small steps with a few iterations converge better than large
// steps with many, and the relax pass means penetration recovery never adds
// energy.

struct HandState {
    var r = Vec2.zero
    var k11 = 0.0, k12 = 0.0, k22 = 0.0  // inverse of the softened effective-mass matrix
    var gamma = 0.0
    var bias = Vec2.zero
    var impulse = Vec2.zero
    var maxImpulse = 0.0
    var angGamma = 0.0
    var angBias = 0.0
    var angMass = 0.0
    var angImpulse = 0.0
    var maxAngImpulse = 0.0
}

struct TetherState {
    var active = false
    var n = Vec2.zero
    var nz = 0.0
    var anchorA = Vec2.zero
    var rA = Vec2.zero
    var rB = Vec2.zero
    var mass = 0.0
    /// Path length minus string length (positive = overstretched).
    var c = 0.0
    var impulse = 0.0
    var maxImpulse = 0.0
    var cdot0 = 0.0
}

extension KendamaWorld {
    @inline(__always) private func invMass(_ i: Int) -> Double { i < 0 ? 0 : bodies[i].invMass }
    @inline(__always) private func invInertia(_ i: Int) -> Double { i < 0 ? 0 : bodies[i].invInertia }
    @inline(__always) private func pointVelocity(_ i: Int, _ r: Vec2) -> Vec2 {
        i < 0 ? .zero : bodies[i].vel + cross(bodies[i].angVel, r)
    }
    @inline(__always) private func applyImpulse(_ i: Int, _ p: Vec2, _ r: Vec2) {
        if i < 0 { return }
        bodies[i].vel += p * bodies[i].invMass
        bodies[i].angVel += bodies[i].invInertia * cross(r, p)
    }

    private func closingSpeed(_ c: Contact) -> Double {
        let v = pointVelocity(c.b, c.rB) - pointVelocity(c.a, c.rA)
        return dot(c.normal, v) + c.nz * (bodies[c.b].vz - (c.a < 0 ? 0 : bodies[c.a].vz))
    }

    private func applyNormal(_ c: Contact, _ impulse: Double) {
        applyImpulse(c.a, c.normal * -impulse, c.rA)
        applyImpulse(c.b, c.normal * impulse, c.rB)
        if c.a >= 0 { bodies[c.a].vz -= impulse * c.nz * invMass(c.a) }
        bodies[c.b].vz += impulse * c.nz * invMass(c.b)
    }

    // MARK: Contacts

    func prepareContacts() {
        for i in contacts.indices {
            var c = contacts[i]
            c.rA = c.a < 0 ? .zero : c.point - bodies[c.a].pos
            c.rB = c.point - bodies[c.b].pos
            let imA = invMass(c.a), imB = invMass(c.b)
            let iiA = invInertia(c.a), iiB = invInertia(c.b)
            let n = c.normal
            let t = c.nz == 0 ? Vec2(n.y, -n.x) : Vec2(n.y, -n.x).normalized
            let rnA = cross(c.rA, n), rnB = cross(c.rB, n)
            let kn = imA + imB + iiA * rnA * rnA + iiB * rnB * rnB
            c.normalMass = kn > 0 ? 1 / kn : 0
            let rtA = cross(c.rA, t), rtB = cross(c.rB, t)
            let kt = imA + imB + iiA * rtA * rtA + iiB * rtB * rtB
            c.tangentMass = kt > 0 ? 1 / kt : 0
            let kr = iiA + iiB
            c.rollingMass = kr > 0 ? 1 / kr : 0
            c.relativeVelocity = closingSpeed(c)
            if c.kind == .ballKen {
                // Capture the motion before the impulse redirects it. A cup
                // rim's local surface normal can be far from the drop axis.
                let v = ball.velocity(at: ballCenter - ball.pos) - ken.velocity(at: c.rA)
                c.incoming = SIMD3(v.x, v.y, ball.vz - ken.vz)
            }
            contacts[i] = c
        }
    }

    func solveContacts(soft: Softness, useBias: Bool, h: Double) {
        for i in contacts.indices {
            var c = contacts[i]
            let n = c.normal
            let t = c.nz == 0 ? Vec2(n.y, -n.x) : Vec2(n.y, -n.x).normalized

            // Non-penetration.
            var bias = 0.0, massScale = 1.0, impulseScale = 0.0
            if c.separation > 0 {
                bias = c.separation / h  // speculative: may close the gap, no further
            } else if useBias {
                bias = max(soft.biasRate * c.separation, -maxPushout)
                massScale = soft.massScale
                impulseScale = soft.impulseScale
            }
            let vn = closingSpeed(c)
            var dn = -c.normalMass * massScale * (vn + bias) - impulseScale * c.normalImpulse
            let newN = max(c.normalImpulse + dn, 0)
            dn = newN - c.normalImpulse
            c.normalImpulse = newN
            c.maxNormalImpulse = max(c.maxNormalImpulse, newN)
            applyNormal(c, dn)

            // Coulomb friction.
            let vt = dot(t, pointVelocity(c.b, c.rB) - pointVelocity(c.a, c.rA))
            let maxF = c.friction * c.normalImpulse
            let newT = clamp(c.tangentImpulse - c.tangentMass * vt, -maxF, maxF)
            let dt = newT - c.tangentImpulse
            c.tangentImpulse = newT
            applyImpulse(c.a, t * -dt, c.rA)
            applyImpulse(c.b, t * dt, c.rB)

            // Complete the friction cone with the orthogonal tangent. It
            // points along depth on the floor, and tips with the cup wall.
            if manualDepth {
                let tangent = n.normalized * -c.nz
                let tz = n.length
                let v = pointVelocity(c.b, c.rB) - pointVelocity(c.a, c.rA)
                let vz = bodies[c.b].vz - (c.a < 0 ? 0 : bodies[c.a].vz)
                let u = dot(v, tangent) + vz * tz
                let ra = cross(c.rA, tangent), rb = cross(c.rB, tangent)
                let k = invMass(c.a) + invMass(c.b) + invInertia(c.a) * ra * ra + invInertia(c.b) * rb * rb
                let limit = sqrt(max(0, maxF * maxF - newT * newT))
                let friction = clamp(c.depthFriction - u / max(k, 1e-9), -limit, limit)
                let delta = friction - c.depthFriction
                applyImpulse(c.a, tangent * -delta, c.rA)
                applyImpulse(c.b, tangent * delta, c.rB)
                if c.a >= 0 { bodies[c.a].vz -= delta * tz * invMass(c.a) }
                bodies[c.b].vz += delta * tz * invMass(c.b)
                c.depthFriction = friction
            }

            // Rolling resistance.
            if c.rolling > 0 {
                let wA = c.a < 0 ? 0 : bodies[c.a].angVel
                let wRel = bodies[c.b].angVel - wA
                let maxR = c.rolling * c.normalImpulse
                let newR = clamp(c.rollingImpulse - c.rollingMass * wRel, -maxR, maxR)
                let dr = newR - c.rollingImpulse
                c.rollingImpulse = newR
                if c.a >= 0 { bodies[c.a].angVel -= bodies[c.a].invInertia * dr }
                bodies[c.b].angVel += bodies[c.b].invInertia * dr
            }
            contacts[i] = c
        }
    }

    /// After positions have moved, bring cached separations up to date.
    func advanceSeparations(_ h: Double) {
        for i in contacts.indices {
            let c = contacts[i]
            contacts[i].separation += h * closingSpeed(c)
        }
        if tether.active {
            let cdot = tetherSpeed
            tether.c += h * cdot
        }
    }

    func applyRestitution() {
        let fade = max(restitutionFullSpeed - restitutionThreshold, 1e-6)
        for i in contacts.indices {
            var c = contacts[i]
            if c.restitution == 0 || c.relativeVelocity > -restitutionThreshold || c.maxNormalImpulse == 0 { continue }
            let t = min(1, (-c.relativeVelocity - restitutionThreshold) / fade)
            let e = c.restitution * t * t * (3 - 2 * t)
            let vn = closingSpeed(c)
            var dn = -c.normalMass * (vn + e * c.relativeVelocity)
            let newN = max(c.normalImpulse + dn, 0)
            dn = newN - c.normalImpulse
            c.normalImpulse = newN
            applyNormal(c, dn)
            contacts[i] = c
        }
    }

    // MARK: String tether

    /// The string as a one-sided length limit between its two holes. When the
    /// ball has turned so that the string must wrap over its surface, the
    /// taut path is a tangent line plus an arc, and the pull acts along the
    /// tangent (so it also spins the ball, as it should).
    func prepareTether() {
        let ken = bodies[0], ball = bodies[1]
        // A held flip spins around the centre of mass. Let the cord pull
        // there, with its exit point following the wrist but not the flip.
        // The visible rope still threads through the rotating wood.
        let flipping = tricks.flip != nil
        let wrist = flipping ? Rot(handAngle) : ken.rot
        // On a hanging pull, carry the launch offset with the grip so
        // turning to a cup doesn't shorten the flight.
        let lever = wrist.apply(tricks.hangingPull ? grabLocal : kenGeo.stringAnchor)
        let pA = ken.pos + lever + (tricks.pullAnchor ?? .zero)
        let pB = ball.worldPoint(ballGeo.stringAnchor)
        let center = ball.worldPoint(ballGeo.center)
        let R = ballGeo.radius
        var s = TetherState()
        var length = 0.0
        var attach = pB
        let toKen = pA - pB
        let dCenter = pA - center
        let dist = dCenter.length
        if manualDepth {
            // The shortest wrapped path lies in the plane of the ball
            // centre and both attachment points, even on a depth throw.
            let toward = SIMD3(dCenter.x, dCenter.y, ken.z - ball.z)
            let pole = SIMD3(pB.x - center.x, pB.y - center.y, 0.0) / R
            let d = simd_length(toward)
            var end = pole * R
            if d > R && simd_dot(toward, pole) < R {
                let axis = toward / d
                let cosine = clamp(simd_dot(axis, pole), -1, 1)
                let tangent = pole - cosine * axis
                let side = simd_length_squared(tangent) > 1e-16 ? simd_normalize(tangent) : SIMD3(-pole.y, pole.x, 0)
                let angle = acos(R / d)
                end = R * (cos(angle) * axis + sin(angle) * side)
                length = R * (acos(cosine) - angle)
                attach = center + Vec2(end.x, end.y)
            }
            let line = end - toward
            let straight = simd_length(line)
            guard straight > 1e-9 else { tether = s; return }
            length += straight
            s.n = Vec2(line.x, line.y) / straight
            s.nz = line.z / straight
        } else if dot(toKen, pB - center) >= 0 || dist <= R * 1.0001 {
            length = toKen.length
            if length < 1e-9 {
                tether = s
                return
            }
            s.n = (pB - pA) / length
        } else {
            let alpha = acos(R / dist)
            let base = atan2(dCenter.y, dCenter.x)
            let phi = atan2(pB.y - center.y, pB.x - center.x)
            func wrap(_ a: Double) -> Double {
                let twoPi = 2 * Double.pi
                let r = a.truncatingRemainder(dividingBy: twoPi)
                return r < 0 ? r + twoPi : r
            }
            let arcPlus = wrap(phi - (base + alpha))
            let arcMinus = wrap((base - alpha) - phi)
            let ang = arcPlus <= arcMinus ? base + alpha : base - alpha
            attach = center + Vec2(cos(ang), sin(ang)) * R
            let straight = (attach - pA).length
            length = straight + R * min(arcPlus, arcMinus)
            s.n = (attach - pA) / straight
            // On a straight yank the cord passes over the front of the
            // ball. Keep the wrapped length, but project the pull through
            // the centre so the 2D solver doesn't pick a side and add spin.
            if yanking && dot(dCenter, pB - center) < -0.80 * dist * R {
                s.n = -dCenter / dist
                attach = center
            }
        }
        s.c = length - stringLength
        s.active = s.c > -0.02  // speculative: only bites if it would overshoot
        if s.active {
            s.anchorA = pA
            s.rA = flipping ? .zero : lever
            s.rB = attach - ball.pos
            let rnA = cross(s.rA, s.n), rnB = cross(s.rB, s.n)
            let k = ken.invMass + ball.invMass + ken.invInertia * rnA * rnA + ball.invInertia * rnB * rnB
            s.mass = k > 0 ? 1 / k : 0
            s.cdot0 = dot(s.n, ball.velocity(at: s.rB) - ken.velocity(at: s.rA))
        }
        tether = s
    }

    private var tetherSpeed: Double {
        dot(tether.n, pointVelocity(1, tether.rB) - pointVelocity(0, tether.rA))
            + tether.nz * (bodies[1].vz - bodies[0].vz)
    }

    func solveTether(soft: Softness, useBias: Bool, h: Double) {
        guard tether.active else { return }
        let slack = -tether.c
        var bias = 0.0, massScale = 1.0, impulseScale = 0.0
        // Still slack: the string does nothing at all until it is actually
        // taut (it is a spring, so there is no need to brake ahead of time).
        if slack > 0 { return }
        if useBias {
            bias = max(soft.biasRate * slack, -maxPushout)
            massScale = soft.massScale
            impulseScale = soft.impulseScale
        }
        let cdot = tetherSpeed
        var d = -tether.mass * massScale * (-cdot + bias) - impulseScale * tether.impulse
        let newI = max(tether.impulse + d, 0)
        d = newI - tether.impulse
        tether.impulse = newI
        tether.maxImpulse = max(tether.maxImpulse, newI)
        applyImpulse(0, tether.n * d, tether.rA)
        applyImpulse(1, tether.n * -d, tether.rB)
        bodies[0].vz += d * tether.nz * invMass(0)
        bodies[1].vz -= d * tether.nz * invMass(1)
    }

    /// Tension in the string during the last substep, newtons.
    public func tetherTension(h: Double) -> Double { tether.impulse / h }

    /// Length of the taut path between the two string holes.
    public var tetherOverstretch: Double { tether.active ? max(0, tether.c) : 0 }

    // MARK: Hand

    /// The grip is a critically damped spring on the grabbed point plus a
    /// torsional spring on the body's angle — roughly what fingers do — with
    /// a force limit so nothing can be crushed.
    func prepareHand(_ h: Double) {
        guard let id = grabbed else { return }
        let b = bodies[id.rawValue]
        var s = HandState()
        // For Space, support the centre of mass at the unflipped grip's
        // position. Rotation then adds no vertical impulse or orbital swing.
        let spinning = id == .ken && tricks.flip != nil
        s.r = spinning ? .zero : b.rot.apply(grabLocal)
        let gripOffset = spinning ? Rot(handAngle).apply(grabLocal) : s.r

        let fastWrist = spinning || time < tricks.turnUntil || downspiking
        let firmness = catchFirmness
        let omega = 2 * Double.pi * handHertz * gravityScale * firmness * (downspiking ? 1.6 : 1)
        let k = b.mass * omega * omega
        let d = 2 * b.mass * handDampingRatio * omega
        s.gamma = 1 / (h * (d + h * k))
        let beta = h * k * s.gamma
        let a11 = b.invMass + b.invInertia * s.r.y * s.r.y + s.gamma
        let a12 = -b.invInertia * s.r.x * s.r.y
        let a22 = b.invMass + b.invInertia * s.r.x * s.r.x + s.gamma
        let det = a11 * a22 - a12 * a12
        s.k11 = a22 / det
        s.k12 = -a12 / det
        s.k22 = a11 / det
        s.bias = (b.pos + gripOffset - handTarget) * beta
        s.maxImpulse = handMaxForce * h

        let omegaA = 2 * Double.pi * handAngularHertz * firmness * (fastWrist ? 1.55 : 1)
        let ka = b.inertia * omegaA * omegaA
        let da = 2 * b.inertia * handDampingRatio * omegaA
        s.angGamma = 1 / (h * (da + h * ka))
        s.angBias = (b.angle - handAngle - flipOffset) * (h * ka * s.angGamma)
        s.angMass = 1 / (b.invInertia + s.angGamma)
        s.maxAngImpulse = handMaxTorque * h
        hand = s
    }

    func solveHand() {
        guard let id = grabbed else { return }
        let i = id.rawValue
        var b = bodies[i]
        if b.invMass == 0 { return }

        let dA = -hand.angMass * (b.angVel + hand.angBias + hand.angGamma * hand.angImpulse)
        let newA = clamp(hand.angImpulse + dA, -hand.maxAngImpulse, hand.maxAngImpulse)
        b.angVel += b.invInertia * (newA - hand.angImpulse)
        hand.angImpulse = newA

        let rhs = b.vel + cross(b.angVel, hand.r) - handVel + hand.bias + hand.impulse * hand.gamma
        let dP = Vec2(-(hand.k11 * rhs.x + hand.k12 * rhs.y), -(hand.k12 * rhs.x + hand.k22 * rhs.y))
        var newP = hand.impulse + dP
        let mag = newP.length
        if mag > hand.maxImpulse { newP *= hand.maxImpulse / mag }
        let applied = newP - hand.impulse
        hand.impulse = newP
        b.vel += applied * b.invMass
        b.angVel += b.invInertia * cross(hand.r, applied)
        bodies[i] = b
    }
}
