import Foundation

// Narrow phase. Everything is recomputed from scratch every substep, which is
// affordable for two bodies and keeps separations exact.
//
// The remote and notebook use solid outlines (CupPhysics.swift). For the
// drilled ball, the contact comes from
// three sources:
//   1. the ball's outer circle against the ken outline (segments + cup arcs),
//      ignoring anything that falls inside the hole's mouth;
//   2. the two rounded rim corners of the hole against the ken outline;
//   3. the ken's spike (a chain of circles) and sharp corners against the
//      inside walls of the hole.

extension KendamaWorld {
    func collide() {
        let ken = bodies[0], ball = bodies[1]
        let centerW = ball.worldPoint(ballGeo.center)
        let centerK = ken.localPoint(centerW)
        let local = centerK - kenGeo.designOrigin
        let reach = ballGeo.radius + contactMargin
        let nearBox = centerK.x > kenGeo.aabbMin.x - reach && centerK.x < kenGeo.aabbMax.x + reach
            && centerK.y > kenGeo.aabbMin.y - reach && centerK.y < kenGeo.aabbMax.y + reach
        if let set = cupPhysics.box {
            let start = contacts.count
            let near = set.near(local, margin: contactMargin)
            if near && !tricks.passing { collideBox(set, center: local) }
            if tricks.passing || (ballInFront && !manualDepth && contacts.count > start) {
                // Finish crossing in front before rejoining the physical plane.
                ballInFront = near
                ballKenNear = false
                contacts.removeSubrange(start...)
            } else {
                ballInFront = false
                finishKenContact(start, centerW)
            }
        } else if tricks.passing {
            // Guided passes use the same foreground plane as a rising pull.
            ballInFront = nearBox
            ballKenNear = false
        } else if manualDepth && nearBox {
            let start = contacts.count
            let dz = ball.z - ken.z
            if abs(dz) < 0.056 {
                circleVsKen(centerK, ballGeo.radius, outer: true, ken, ball, depth: dz)
                for f in ballGeo.fillets {
                    circleVsKen(ken.localPoint(ball.worldPoint(f)), ballGeo.filletRadius,
                                outer: false, ken, ball, depth: dz)
                }
                probesVsHole(ken, ball)
            }
            ballKenNear = contacts.count > start
        } else if ballInFront {
            // Passing in front of the ken; rejoin its plane once fully clear.
            if !nearBox || !discOverlapsKen(centerK) {
                ballInFront = false
                ballKenNear = false
            }
        } else if nearBox {
            let start = contacts.count
            circleVsKen(centerK, ballGeo.radius, outer: true, ken, ball)
            for f in ballGeo.fillets {
                circleVsKen(ken.localPoint(ball.worldPoint(f)), ballGeo.filletRadius, outer: false, ken, ball)
            }
            probesVsHole(ken, ball)
            finishKenContact(start, centerW)
        } else {
            ballKenNear = false
        }

        if jadeCup && !strikeRebound {
            for i in contacts.indices {
                let x = ken.localPoint(contacts[i].point).x - kenGeo.designOrigin.x
                guard x * ken.rot.s > 0.023 else { continue }
                contacts[i].restitution *= 0.35
                contacts[i].rolling *= 1.6
            }
        }

        let planes: [(Vec2, Double)] = [(Vec2(0, 1), floorY), (Vec2(1, 0), minX), (Vec2(-1, 0), -maxX)]
        for (n, offset) in planes {
            if let set = cupPhysics.box {
                hullVsPlane(n, offset, ball, centerW, set.payloadHull, .ball)
                hullVsPlane(n, offset, ken, kenOrigin, set.supportHull, .ken)
            } else {
                ballVsPlane(n, offset, ball, centerW)
                hullVsPlane(n, offset, ken, ken.pos, kenGeo.hull, .ken)
            }
        }
    }

    private func finishKenContact(_ start: Int, _ center: Vec2) {
        let near = contacts.count > start
        // On first touch a ball rising relative to both room and ken
        // travels in front until it clears the catching surface.
        if near && !ballKenNear && grabbed != .ball && !manualDepth {
            let rel = ball.vel - ken.velocity(at: center - ken.pos)
            if ball.vel.y > 0.25 && rel.y > 0.25 {
                ballInFront = true
                contacts.removeSubrange(start...)
            }
        }
        ballKenNear = near
    }

    /// Does the ball's disc overlap the ken's silhouette at all?
    private func discOverlapsKen(_ c: Vec2) -> Bool {
        if pointInPolygon(c, kenGeo.saradoPoly) || pointInPolygon(c, kenGeo.spindlePoly) { return true }
        let r2 = ballGeo.radius * ballGeo.radius
        for poly in [kenGeo.saradoPoly, kenGeo.spindlePoly] {
            var j = poly.count - 1
            for i in 0..<poly.count {
                let a = poly[j], ab = poly[i] - poly[j]
                let l2 = ab.lengthSquared
                let t = l2 > 0 ? clamp(dot(c - a, ab) / l2, 0, 1) : 0
                if (c - (a + ab * t)).lengthSquared < r2 { return true }
                j = i
            }
        }
        return false
    }

    /// Rotate the query into the radial section of each turned solid.
    /// A zero-depth query is identical to the original signed cross-section.
    private struct Section {
        let spindle: Bool
        let center: Vec2
        let cosine: Double
        let sine: Double

        init(_ p: Vec2, _ z: Double, _ origin: Vec2, spindle: Bool) {
            self.spindle = spindle
            let v = p - origin
            let radial = spindle ? v.x : v.y
            let r = hypot(radial, z)
            if z == 0 {
                center = p
                cosine = 1
                sine = 0
            } else {
                center = origin + (spindle ? Vec2(r, v.y) : Vec2(v.x, r))
                cosine = radial / r
                sine = z / r
            }
        }

        func project(_ v: Vec2) -> Vec2 {
            spindle ? Vec2(v.x * cosine, v.y) : Vec2(v.x, v.y * cosine)
        }
        func depth(_ v: Vec2) -> Double { (spindle ? v.x : v.y) * sine }
    }

    private func circleVsKen(_ center: Vec2, _ r: Double, outer: Bool, _ ken: Body, _ ball: Body, depth: Double = 0) {
        let start = contacts.count
        let reach = r + contactMargin
        let reach2 = reach * reach
        let origin = kenGeo.designOrigin
        let spindle = Section(center, depth, origin, spindle: true)
        let cups = Section(center, depth, origin, spindle: false)
        func contact(_ q: Vec2, _ n: Vec2, _ sep: Double, _ section: Section) {
            let local = q - origin
            addBallKen(origin + section.project(local), section.project(n), sep, outer: outer,
                       start, ken, ball, nz: section.depth(n), relativeZ: section.depth(local) - depth)
        }
        for (i, s) in kenGeo.segments.enumerated() {
            let section = i < kenGeo.spindleSegmentCount ? spindle : cups
            let c = section.center
            if c.x < s.minX - reach || c.x > s.maxX + reach || c.y < s.minY - reach || c.y > s.maxY + reach { continue }
            let ab = s.b - s.a
            let t = clamp(dot(c - s.a, ab) * s.invLenSq, 0, 1)
            let q = s.a + ab * t
            let d = c - q
            let d2 = d.lengthSquared
            if d2 > reach2 || d2 < 1e-16 { continue }
            let dist = d2.squareRoot()
            contact(q, d / dist, dist - r, section)
        }
        for arc in kenGeo.arcs {
            let section = arc.dir.y != 0 ? spindle : cups
            let d = section.center - arc.center
            let dist = d.length
            if dist < 1e-9 { continue }
            let u = d / dist
            if dot(u, arc.dir) < arc.cosHalfAngle { continue }
            let sep = arc.radius - dist - r
            if sep > contactMargin { continue }
            contact(arc.center + u * arc.radius, -u, sep, section)
        }
    }

    /// `q` is the touching point on the ken and `n` the direction ken → ball,
    /// both in ken coordinates.
    private func addBallKen(_ q: Vec2, _ n: Vec2, _ sep: Double, outer: Bool, _ start: Int, _ ken: Body, _ ball: Body, nz: Double, relativeZ: Double) {
        if sep < -maxDepth { return }
        let qW = ken.worldPoint(q)
        if outer {
            // Is this part of the ken inside the hole? Then the hole deals with it.
            let qB = ball.localPoint(qW) - ballGeo.center
            if pointInPolygon(Vec2(hypot(qB.x, relativeZ), qB.y), ballGeo.cavityPoly) { return }
        }
        for i in start..<contacts.count where (contacts[i].point - qW).lengthSquared < 2.5e-9 { return }
        let onTip = q.y >= kenGeo.designOrigin.y + KenDesign.tipCenterY * 0.001
        var point = qW
        if outer && onTip && ken.rot.c > 0.95 && grabbed != .ball {
            // A perfectly centred sphere can balance forever on a symmetric
            // mesh. Load one edge of the rounded tip so the normal impulse
            // starts a roll. Prefer the direction of travel or existing lean.
            let edge = 0.5 * KenDesign.tipR * 0.001
            let lean = ball.pos.x - qW.x
            if abs(lean) < edge {
                let spinSpeed = ball.angVel * ball.inertia / (ball.mass * ballGeo.radius)
                let drift = ball.vel.x - ken.velocity(at: qW - ken.pos).x - spinSpeed
                let side = abs(drift) > 0.03 ? drift : lean
                point.x = ball.pos.x - (side < 0 ? -edge : edge)
            }
        }
        contacts.append(Contact(a: 0, b: 1, point: point, normal: ken.rot.apply(n), nz: nz, separation: sep,
                                friction: ballKenFriction, restitution: ballKenRestitution,
                                rolling: onTip ? 0 : rollingResistance, kind: .ballKen))
    }

    private func probesVsHole(_ ken: Body, _ ball: Body) {
        let wall = ballGeo.wall
        let last = wall.count - 1
        for probe in kenGeo.probes {
            let section = Section(ball.localPoint(ken.worldPoint(probe.p)), ken.z - ball.z, ballGeo.center, spindle: true)
            let pB = section.center
            let reach = ballGeo.radius + probe.r
            if (pB - ballGeo.center).lengthSquared > reach * reach { continue }

            func wallContact(_ q: Vec2, _ n: Vec2, _ sep: Double) {
                let local = ballGeo.center + section.project(q - ballGeo.center)
                // The tip can slip off the lip. Keep rolling resistance
                // inside the bore once the spike has entered.
                let atLip = probe.p.y + probe.r >= kenGeo.designOrigin.y + KenDesign.tipCenterY * 0.001
                    && q.y - ballGeo.center.y < BallDesign.bevelY * 0.001
                contacts.append(Contact(a: 0, b: 1, point: ball.worldPoint(local), normal: -ball.rot.apply(section.project(n)),
                                        nz: -section.depth(n), separation: sep, friction: ballKenFriction,
                                        restitution: ballKenRestitution, rolling: atLip ? 0 : rollingResistance, kind: .ballKen))
            }

            func vertexContact(_ v: Vec2) {
                let d = pB - v
                let dist = d.length
                if dist < 1e-9 { return }
                let sep = dist - probe.r
                if sep > contactMargin { return }
                wallContact(v, d / dist, sep)
            }

            var tPrev = Double.infinity
            for i in 0..<last {
                let a = wall[i], b = wall[i + 1]
                let ab = b - a
                let t = dot(pB - a, ab) / ab.lengthSquared
                if t > 0 && t < 1 {
                    // One-sided: the wall only ever pushes into the cavity.
                    let q = a + ab * t
                    let n = ballGeo.wallNormals[i]
                    let sd = dot(pB - q, n)
                    if sd > -maxDepth && sd - probe.r < contactMargin {
                        wallContact(q, n, sd - probe.r)
                    }
                } else if t <= 0 && tPrev >= 1 && ballGeo.wallConvex[i] {
                    vertexContact(a)
                }
                tPrev = t
            }
            if tPrev >= 1 { vertexContact(wall[last]) }
        }
    }

    private func ballVsPlane(_ n: Vec2, _ offset: Double, _ ball: Body, _ center: Vec2) {
        let d = dot(n, center) - offset
        if d > ballGeo.radius + contactMargin { return }
        // Direction (in ball coordinates) from the centre toward the plane.
        let toward = ball.rot.applyInverse(-n)
        if dot(toward, ballGeo.holeAxis) < ballGeo.cosMouth {
            contacts.append(Contact(a: -1, b: 1, point: center - n * ballGeo.radius, normal: n,
                                    separation: d - ballGeo.radius, friction: groundFriction,
                                    restitution: ballGroundRestitution, rolling: rollingResistance,
                                    kind: .ballGround))
        }
        // The hole's rim corners give the ball its flat spot.
        for f in ballGeo.fillets {
            let fw = ball.worldPoint(f)
            let sep = dot(n, fw) - offset - ballGeo.filletRadius
            if sep > contactMargin { continue }
            contacts.append(Contact(a: -1, b: 1, point: fw - n * ballGeo.filletRadius, normal: n,
                                    separation: sep, friction: groundFriction,
                                    restitution: ballGroundRestitution, rolling: rollingResistance,
                                    kind: .ballGround))
        }
    }

    private func hullVsPlane(_ n: Vec2, _ offset: Double, _ body: Body, _ origin: Vec2, _ hull: [Vec2], _ id: BodyID) {
        let base = dot(n, origin) - offset
        // All the outlines fit inside this bound.
        if base > 0.13 { return }
        let nL = body.rot.applyInverse(n)
        let tL = nL.perp
        var deepest = -1
        var deepestSep = contactMargin
        for (i, v) in hull.enumerated() {
            let sep = base + dot(nL, v)
            if sep < deepestSep {
                deepestSep = sep
                deepest = i
            }
        }
        if deepest < 0 { return }
        // A second support point as far along the plane as possible, so the
        // ken can lie flat or stand on its base rim.
        var second = -1
        var secondSpan = 0.002
        let ref = dot(tL, hull[deepest])
        for (i, v) in hull.enumerated() where i != deepest {
            let sep = base + dot(nL, v)
            if sep >= contactMargin { continue }
            let span = abs(dot(tL, v) - ref)
            if span > secondSpan {
                secondSpan = span
                second = i
            }
        }
        for i in [deepest, second] where i >= 0 {
            let v = hull[i]
            contacts.append(Contact(a: -1, b: id.rawValue, point: origin + body.rot.apply(v), normal: n,
                                    separation: base + dot(nL, v), friction: groundFriction,
                                    restitution: id == .ken ? kenGroundRestitution : ballGroundRestitution,
                                    rolling: 0, kind: id == .ken ? .kenGround : .ballGround))
        }
    }
}
