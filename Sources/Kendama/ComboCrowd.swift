import KendamaCore
import QuartzCore

/// An audience behind the toy, positioned relative to the grip.
final class ComboCrowd {
    // Keep the ken as the scale reference. Reserve extra room for the flyers
    // from the first row so their arrival never shifts the crowd downward.
    private static let stageY: ClosedRange<CGFloat> = -84...142
    private static let flightLift: CGFloat = 60
    // The bottom of the dragon's entire orbit clears the angels and the ball.
    private static let orbitHalfHeight = ceil(CGFloat(Spectator.orbitRows) * 2.5 / 2)
    private static let orbitCenterY = stageY.upperBound + flightLift + orbitHalfHeight
    private static let skyTop = orbitCenterY + orbitHalfHeight

    private struct Seat {
        let role: Spectator
        let position: CGPoint
        let variant: Int
        let mirrored: Bool

        init(_ role: Spectator, _ point: CGPoint, _ variant: Int = 0) {
            self.role = role
            self.variant = variant
            mirrored = role == .mecha ? variant == 0 : point.x > 0 && role != .trump
            position = point
        }
    }

    // Stagger the two halves independently. A little randomness in arrival
    // order lets later groups fill lower gaps while the crowd climbs.
    private static func makeSeats() -> [Seat] {
        func scatter(_ side: CGFloat, _ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: side * (x + .random(in: -2...2)), y: y + .random(in: -1...1))
        }
        // Spread the seats outward and down from the top samurai row.
        // Only positions change, so the sprites keep their original scale.
        func ground(_ side: CGFloat, _ x: CGFloat, _ y: CGFloat) -> CGPoint {
            let point = scatter(side, x, y)
            let spread: CGFloat = 1.25
            let top: CGFloat = 8
            return CGPoint(x: point.x * spread, y: top + (point.y - top) * spread)
        }
        var seats: [Seat] = []
        for sign: CGFloat in [-1, 1] {
            for (x, y) in [(53, -61), (93, -64), (133, -61)] {
                seats.append(Seat(.dog, ground(sign, CGFloat(x), CGFloat(y)), seats.count))
            }
        }
        // Offset each row so the faces behind show between the shoulders in front.
        let spots: [(CGFloat, CGFloat)] = [
            (42, -41), (70, -44), (98, -44), (125, -41),
            (54, -21), (84, -21), (115, -21), (44, 4)
        ]
        func side(_ sign: CGFloat) -> [CGPoint] {
            spots.map { x, y in (ground(sign, x, y), y + CGFloat.random(in: -9...9)) }
                .sorted { $0.1 < $1.1 }.map { $0.0 }
        }
        var places: ArraySlice<CGPoint> = []
        for (left, right) in zip(side(-1), side(1)) {
            places += Bool.random() ? [left, right] : [right, left]
        }
        // The extra geisha and the third swordsman occupy opposite wings.
        // Keep the large sword arcs out of the space around the grip.
        let flank: CGFloat = Bool.random() ? 1 : -1
        places.append(ground(-flank, 118, 4))
        let groups: [(Spectator, Int)] = [(.pupil, 5), (.salaryman, 5), (.cheerleader, 4), (.geisha, 3)]
        for (role, count) in groups {
            for variant in 0..<count { seats.append(Seat(role, places.removeFirst(), variant)) }
        }
        seats += [Seat(.samurai, ground(-1, 79, 8)),
                  Seat(.samurai, ground(1, 79, 8), 1),
                  Seat(.samurai, ground(flank, 118, 4), 2)]
        seats += [Seat(.mecha, CGPoint(x: -96, y: 43)),
                  Seat(.mecha, CGPoint(x: 96, y: 43), 1)]
        // Leave a gap for each portrait above its robot and between the wings.
        for (i, sign) in [CGFloat(-1), 1].enumerated() {
            seats += [Seat(.angel, scatter(sign, 60, 108 + flightLift), i),
                      Seat(.angel, scatter(sign, 156, 58 + flightLift), i + 2),
                      Seat(.angel, scatter(sign, 128, 108 + flightLift), i + 4)]
        }
        seats += [Seat(.buddha, CGPoint(x: -88, y: 99)),
                  Seat(.trump, CGPoint(x: 88, y: 85)),
                  Seat(.dragon, CGPoint(x: 0, y: orbitCenterY))]
        return seats
    }

    private final class Actor {
        let layer = CALayer()
        let seat: Seat
        let arrival: CFTimeInterval
        private let cycle: [Spectator.Step]
        private let phase: Int
        private var frames: [Int: CGImage] = [:]
        private var current = 0
        private var style: CrowdStyle
        private var reveal: Float = 0

        // The glass shader handles transparency separately from its bright reflections.
        private var portraitOpacity: Float { reveal * (style == .aero ? 1 : 0.5) }

        // Each column is one tick: rush in, hold at the top, overshoot, land.
        private static let travel: [CGFloat] = [1, 0.72, 0.46, 0.26, 0.12, 0.04, 0, 0, 0, 0]
        private static let skid: [CGFloat] = [0, 0, 0, 0, 0, 0, -14, -9, 3, 0]
        private static let hop: [CGFloat] = [0, 12, 21, 28, 28, 18, 0, 5, 3, 0]

        init(_ seat: Seat, now: CFTimeInterval, style: CrowdStyle) {
            self.style = style
            self.seat = seat
            cycle = seat.role.cycle(seat.variant)
            phase = seat.role == .dragon ? 0 : Int.random(in: cycle.indices)
            arrival = seat.role.isSpirit ? now : now + Double(Int.random(in: 0...2)) / 12
            layer.contentsScale = 2
            let scale = seat.role == .mecha ? LaserDuel.robotScale : (seat.role.isSpirit ? 1.25 : 1)
            let canvas = seat.role.canvas(seat.variant)
            let unit = CGFloat(seat.role.pitch) * scale / 2
            layer.bounds.size = CGSize(width: CGFloat(canvas.width) * unit, height: CGFloat(canvas.height) * unit)
            setStyle(style)
            switch seat.role {
            case .buddha, .trump: layer.zPosition = -300
            case .angel: layer.zPosition = -20
            case .dragon: layer.zPosition = -12
            default: layer.zPosition = -seat.position.y
            }
            if seat.mirrored { layer.setAffineTransform(CGAffineTransform(scaleX: -1, y: 1)) }
        }

        private func position(_ step: Spectator.Step) -> CGPoint {
            // Keep the motion within each row as the poses change.
            CGPoint(x: seat.position.x + CGFloat(seat.mirrored ? -step.x : step.x),
                    y: seat.position.y + CGFloat(step.y))
        }

        func flight(now: CFTimeInterval, offset: Int) -> CGPoint {
            let tick = Int(max(0, now - arrival) * 12) + offset
            let point = position(cycle[(max(0, tick) + phase) % cycle.count])
            return CGPoint(x: point.x.rounded(), y: point.y.rounded())
        }

        func setStyle(_ style: CrowdStyle) {
            self.style = style
            frames.removeAll()
            layer.magnificationFilter = style == .pixel ? .nearest : .linear
            layer.minificationFilter = layer.magnificationFilter
            layer.shadowOffset = .zero
            layer.shadowRadius = 3
            layer.shadowColor = CGColor(srgbRed: 0.65, green: 0.83, blue: 1, alpha: 1)
            layer.shadowOpacity = style == .dots ? 0.38 : 0
            if seat.role.isSpirit { layer.opacity = portraitOpacity }
            show(current)
        }

        private func show(_ cel: Int) {
            guard current != cel || frames.isEmpty else { return }
            if frames[cel] == nil {
                frames[cel] = seat.role.image(variant: seat.variant, frame: cel, style: style)
            }
            current = cel
            layer.contents = frames[cel]
        }

        func continueFlight(now: CFTimeInterval) {
            let tick = Int(max(0, now - arrival) * 12)
            show(cycle[(tick + phase) % cycle.count].cel)
        }

        func pose(now: CFTimeInterval, edges: ClosedRange<CGFloat>, reduced: Bool, shot: LaserDuel.Shot?) {
            // Advance by clock ticks rather than display callbacks. No tweening
            // between cels, even on a 120 Hz display.
            let tick = Int(max(0, now - arrival) * 12)
            var step = cycle[reduced || tick == 0 ? 0 : (tick + phase) % cycle.count]
            if seat.role == .mecha, let shot {
                step = shot.pose(for: seat.variant)
            }
            show(step.cel)
            let home = seat.position
            var point = position(step)
            if seat.role.isSpirit {
                // Reveal the two backdrop layers together, in place.
                let t = reduced ? Float(1) : Float(min(1, max(0, now - arrival) / 0.75))
                reveal = t * t * (3 - 2 * t)
                layer.opacity = portraitOpacity
            } else if !reduced && tick < Self.travel.count {
                let right = home.x > 0 || seat.role == .dragon
                let sign: CGFloat = right ? 1 : -1
                let start = (right ? edges.upperBound : edges.lowerBound) + sign * (layer.frame.width / 2 + 8)
                point.x += (start - point.x) * Self.travel[tick] + sign * Self.skid[tick]
                if seat.role != .dragon && seat.role != .angel { point.y += Self.hop[tick] }
            }
            layer.position = CGPoint(x: point.x.rounded(), y: point.y.rounded())
        }
    }

    /// Capture the last visible pose, including any unfinished entrance.
    /// The outgoing crowd stays at the old grip while the pointer moves on.
    private struct Departure {
        let actor: Actor
        var layer: CALayer { actor.layer }
        let from: CGPoint
        let to: CGPoint
        let start: CFTimeInterval
        let flying: Bool
        let flip: CGFloat

        init(_ actor: Actor, room: CGRect, now: CFTimeInterval) {
            self.actor = actor
            from = actor.layer.position
            let role = actor.seat.role
            flying = role == .angel || role == .dragon
            let right = actor.seat.position.x > 0 || role == .dragon
            let margin = actor.layer.bounds.width / 2 + 12
            // Preserve the spacing between rows as they rush off together.
            to = CGPoint(x: from.x + (right ? room.maxX + margin : room.minX - margin),
                         y: flying ? from.y + room.maxY : from.y)
            // Let the outer rows clear the way before the inner rows jump.
            let delay = max(0, 2 - Int(abs(actor.seat.position.x) / 50))
            start = now + Double(delay) / 12
            flip = actor.seat.mirrored ? 1 : -1
        }

        // Turn, dip, then spring off the screen in the same 12 Hz rhythm
        // as the entrance. Return true once the layer can be discarded.
        func advance(_ now: CFTimeInterval) -> Bool {
            let tick = Int(max(0, now - start) * 12 + 1e-7)
            guard tick > 0 else { return false }
            guard tick < 8 else { return true }
            if flying { actor.continueFlight(now: now) }
            let t = CGFloat(tick - 1) / 7
            let hop = flying ? 0 : 96 * t * (1 - t)
            let crouch: CGFloat = tick == 1 && !flying ? 0.78 : 1
            layer.setAffineTransform(CGAffineTransform(scaleX: flip, y: crouch))
            let x = from.x + (to.x - from.x) * t * t
            let y = from.y + (to.y - from.y) * t + hop - (1 - crouch) * layer.bounds.height / 2
            layer.position = CGPoint(x: x.rounded(), y: y.rounded())
            return false
        }
    }

    let layer = CALayer()
    var style: CrowdStyle = .dots {
        didSet {
            guard oldValue != style else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for actor in actors { actor.setStyle(style) }
            for match in archers { match.duel.style = style }
            duel.style = style
            CATransaction.commit()
        }
    }
    private let duel = LaserDuel()
    private var robots: [Actor] = []
    private var archers: [(pair: [Actor], duel: AngelDuel)] = []
    private var volleyStart: CFTimeInterval = 0
    private var seats: [Seat] = []
    private var actors: [Actor] = []
    private var departures: [Departure] = []
    var isExiting: Bool { !departures.isEmpty }
    var spectatorLayers: [CALayer] { actors.map(\.layer) }
    private var extent = CGRect.null
    private var level = 0

    /// Return the settled crowd bounds so the HUD doesn't chase entrances.
    func sync(count: Int, hand: CGPoint, scale: CGFloat, screen: CGRect, now: CFTimeInterval,
              reduceMotion: Bool) -> CGRect {
        let next = min(count / 10, 10)
        if next != level {
            if next == 0 && !reduceMotion {
                let zoom = layer.affineTransform().a
                let room = screen.offsetBy(dx: -layer.position.x, dy: -layer.position.y)
                    .applying(CGAffineTransform(scaleX: 1 / zoom, y: 1 / zoom))
                departures = actors.map { Departure($0, room: room, now: now) }
            } else {
                departures.removeAll()
            }
            level = next
            if seats.isEmpty && next > 0 { seats = Self.makeSeats() }
            if next == 0 { seats.removeAll() }
            let active = seats.prefix { $0.role.milestone <= count }
            while actors.count > active.count { actors.removeLast() }
            while actors.count < active.count {
                actors.append(Actor(seats[actors.count], now: now, style: style))
            }
            // Offscreen rendering uses sublayer order even with zPosition set.
            let visible = isExiting ? departures.map(\.layer) : spectatorLayers
            layer.sublayers = visible.sorted { $0.zPosition < $1.zPosition }
            robots = actors.filter { $0.seat.role == .mecha }
            if next < 8 {
                archers.removeAll()
            } else if archers.isEmpty {
                let angels = actors.filter { $0.seat.role == .angel }.sorted { $0.seat.variant < $1.seat.variant }
                // Two diagonals cross below the high horizontal lane.
                for (left, right) in [(0, 3), (4, 5), (2, 1)] {
                    let pair = [angels[left], angels[right]]
                    archers.append((pair, AngelDuel(left: pair[0].layer, right: pair[1].layer, style: style)))
                }
                volleyStart = angels.map(\.arrival).max()!
            }
            extent = .null
            for actor in actors {
                let center = actor.seat.position
                let size = actor.layer.frame.size
                let rect = CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2,
                                  width: size.width, height: size.height)
                // Keep the full flight path inside the screen, even at the corners.
                extent = extent.union(actor.seat.role == .angel ? rect.insetBy(dx: -6, dy: -6) : rect)
            }
        }
        if isExiting {
            departures.removeAll { departure in
                guard reduceMotion || departure.advance(now) else { return false }
                departure.layer.removeFromSuperlayer()
                return true
            }
        }
        guard !actors.isEmpty else { return .null }

        let room = screen.insetBy(dx: 12, dy: 14)
        let stageHeight = Self.stageY.upperBound - Self.stageY.lowerBound
        let kenHeight = CGFloat(KenDesign.tipY - KenDesign.baseY) * scale
        let bottom = min(Self.stageY.lowerBound, extent.minY)
        let zoom = min(kenHeight / stageHeight, room.width / extent.width, room.height / (Self.skyTop - bottom))
        let base = hand.y + CGFloat(KenDesign.baseY - KenDesign.gripY) * scale
        let originY = base - Self.stageY.lowerBound * zoom
        let ceiling = room.maxY - Self.skyTop * zoom
        let anchor = CGPoint(x: max(room.minX - extent.minX * zoom, min(hand.x, room.maxX - extent.maxX * zoom)),
                             y: max(room.minY - bottom * zoom, min(originY, ceiling)))
        layer.position = anchor
        layer.setAffineTransform(CGAffineTransform(scaleX: zoom, y: zoom))
        let edges = ((screen.minX - anchor.x) / zoom)...((screen.maxX - anchor.x) / zoom)
        let shot = robots.count == 2 && !reduceMotion
            ? LaserDuel.Shot(elapsed: now - max(robots[0].arrival, robots[1].arrival)) : nil
        for actor in actors { actor.pose(now: now, edges: edges, reduced: reduceMotion, shot: shot) }
        for (i, match) in archers.enumerated() {
            let tick = Int(max(0, now - volleyStart) * 12) - 9 - 4 * i
            match.duel.sync(tick: reduceMotion ? -1 : tick, in: layer) { side, offset in
                match.pair[side].flight(now: now, offset: offset)
            }
        }
        if let shot {
            if duel.layer.superlayer == nil { layer.addSublayer(duel.layer) }
            duel.draw(shot, source: robots[shot.shooter].layer.position, target: robots[1 - shot.shooter].layer.position)
        } else {
            duel.layer.removeFromSuperlayer()
        }
        return extent.applying(layer.affineTransform()).offsetBy(dx: anchor.x, dy: anchor.y)
    }
}
