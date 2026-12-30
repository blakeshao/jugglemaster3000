import AppKit
import KendamaCore
import simd

/// `Kendama --selftest`: plays with the real window using synthetic mouse
/// events and a stand-in pointer, checks that it responds, prints a report
/// and exits. Nothing here touches the actual cursor.
final class SelfTest {
    private let c: CharmController
    private var failures = 0
    private var steps: [(delay: Double, action: () -> Void)] = []
    private static let marker = 424_242

    init(_ controller: CharmController) { c = controller }

    private func check(_ name: String, _ ok: Bool, _ detail: String = "") {
        print("\(ok ? "  ok  " : " FAIL ") \(name)\(detail.isEmpty ? "" : " — " + detail)")
        if !ok { failures += 1 }
    }

    private func at(_ delay: Double, _ work: @escaping () -> Void) {
        steps.append((delay, work))
    }

    /// Schedule each delay from the preceding input. Scheduling the entire
    /// sequence at launch lets macOS coalesce later inputs and assertions
    /// into one run-loop turn, with no simulation step between them.
    private func runNext() {
        guard !steps.isEmpty else { return }
        let step = steps.removeFirst()
        DispatchQueue.main.asyncAfter(deadline: .now() + step.delay) { [self] in
            step.action()
            runNext()
        }
    }

    private func screenPoint(_ v: Vec2) -> CGPoint {
        c.panel.convertPoint(toScreen: CGPoint(x: v.x / c.metresPerPoint, y: v.y / c.metresPerPoint))
    }

    private func send(_ type: NSEvent.EventType, at screen: CGPoint) {
        let p = c.panel.convertPoint(fromScreen: screen)
        guard let e = NSEvent.mouseEvent(with: type, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                         windowNumber: c.panel.windowNumber, context: nil, eventNumber: SelfTest.marker, clickCount: 1, pressure: 1) else { return }
        c.panel.sendEvent(e)
    }

    private func key(_ characters: String, command: Bool = false, shift: Bool = false, up: Bool = false) {
        guard let e = NSEvent.keyEvent(with: up ? .keyUp : .keyDown, location: .zero, modifierFlags: command ? [.command] : (shift ? [.shift] : []),
                                       timestamp: TimeInterval(SelfTest.marker), windowNumber: c.keyCatcher.windowNumber,
                                       context: nil, characters: characters, charactersIgnoringModifiers: characters,
                                       isARepeat: false, keyCode: 0) else { return }
        c.keyCatcher.sendEvent(e)
    }

    /// Glides the stand-in pointer to `end` over `duration`, optionally
    /// dragging. It advances once per displayed frame, the way a real mouse
    /// is sampled.
    private func glide(to end: CGPoint, duration: Double, dragging: Bool) {
        guard let start = c.pointerOverride else { return }
        var elapsed = 0.0
        var worst = 0.0
        c.beforeTick = { [self] dt in
            worst = max(worst, dt)
            elapsed = min(duration, elapsed + dt)
            let t = CGFloat(elapsed / duration)
            let p = CGPoint(x: start.x + (end.x - start.x) * t, y: start.y + (end.y - start.y) * t)
            c.pointerOverride = p
            if dragging { send(.leftMouseDragged, at: p) }
            if elapsed >= duration {
                c.beforeTick = nil
                print(String(format: "      (glide done; longest frame %.1f ms)", worst * 1000))
            }
        }
    }

    private func checkAppearance() {
        let suite = "Kendama.SelfTest.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var settings = Settings(defaults: defaults)
        check("Natural Beech remains the default skin", Skin.all[settings.skin].name == "Natural Beech")
        defaults.set(5, forKey: "ballStyle")
        check("a saved painted ball falls back to Natural Beech",
              Skin.all[Settings(defaults: defaults).skin].name == "Natural Beech")
        defaults.set(8, forKey: "ballStyle")
        check("an index saved by an older build keeps its finish",
              Skin.all[Settings(defaults: defaults).skin].name == "Stainless Steel")
        defaults.removeObject(forKey: "ballStyle")
        let skins = c.menuProvider?().item(withTitle: "Skin")?.submenu
        check("the Skin menu offers every finish and marks the current one",
              skins?.items.filter { !$0.isSeparatorItem }.map(\.title) == Skin.all.map(\.name)
              && skins?.items.filter { $0.state == .on }.map(\.tag) == [c.settings.skin])
        check("each skin survives a reload", Skin.all.indices.allSatisfy { i in
            settings.skin = i
            settings.save(to: defaults)
            return Settings(defaults: defaults).skin == i
        })
        let styles = c.menuProvider?().item(withTitle: "Crowd Style")?.submenu
        check("the crowd menu previews each style and marks the active one",
              styles?.items.map(\.title) == CrowdStyle.allCases.map(\.name)
              && styles?.items.allSatisfy { $0.image != nil } == true
              && styles?.items.filter { $0.state == .on }.map(\.tag) == [c.settings.crowdStyle.rawValue])
        check("colored dots remain the default audience", settings.crowdStyle == .dots)
        check("crowd styles persist independently of the toy finish", CrowdStyle.allCases.allSatisfy { style in
            settings.crowdStyle = style
            settings.save(to: defaults)
            let saved = Settings(defaults: defaults)
            return saved.crowdStyle == style && saved.skin == settings.skin
        })
        check("the shared synth hit is bundled", ImpactSound.accent != nil)
        check("every skin has playable light and firm sounds for all three contacts", Skin.all.allSatisfy { skin in
            ImpactEvent.Kind.allCases.allSatisfy { kind in
                guard let sound = ImpactSound(skin.material, kind) else { return false }
                return (sound.light + sound.firm).allSatisfy { buffer in
                    let samples = UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))
                    return samples.contains { abs($0) > 0.01 } && samples.allSatisfy { abs($0) < 1 }
                }
            }
        })
        check("the original white trail is the default",
              settings.trailColor.components == SIMD3<Float>(repeating: 1))
        check("presets round-trip through the macOS color picker",
              TrailColor.presets.allSatisfy { TrailColor($0.color.nsColor) == $0.color })
        let custom = TrailColor(0x086fa4)
        settings.trailColor = custom
        settings.save(to: defaults)
        check("a custom trail color survives a settings reload",
              Settings(defaults: defaults).trailColor == custom)
        let menu = c.menuProvider?().item(withTitle: "Trail Color")?.submenu
        check("the trail menu offers a custom color and marks one selection",
              menu?.item(withTitle: "Custom…") != nil && menu?.items.filter { $0.state == .on }.count == 1)
    }

    private func checkMenuAndGuide() {
        guard let menu = c.menuProvider?() else { check("menu available", false); return }
        let commands = ["Stand It Up Here", "Skin", "Crowd Style", "Trail Color", "Size", "Sound", "Start Tutorial", "How to Play…", "Quit JuggleMaster3000"]
        check("the native menu exposes the player actions",
              menu.items.filter { !$0.isSeparatorItem }.map(\.title) == commands)
        check("the native menu marks the current size and sound setting",
              menu.item(withTitle: "Size")?.submenu?.items.filter { $0.state == .on }.map(\.tag) == [c.settings.size]
              && menu.item(withTitle: "Sound")?.state == (c.settings.sound ? .on : .off))
        check("the context menu is separate from later menus", c.menuProvider?() !== menu)
        checkBasics()
        for skill in Skill.groups.flatMap(\.skills) {
            let demo = SkillDemo(skill)
            demo.advance(to: skill.end)
            check("guide lands \(skill.name)", demo.world.comboText == skill.landing, demo.world.comboText)
        }
    }

    private func checkTutorial() {
        let t = Tutorial()
        let hand = SkillDemo.startGrip
        let world = KendamaWorld(minX: 0, maxX: 1.5, floorY: 0)
        world.resetInHand(at: hand)
        _ = t.update(world, hand: hand, now: 0)
        check("lifting the toy teaches reset", t.step == .reset)
        t.reset()

        func practice(_ name: String) {
            guard let skill = Skill.groups.flatMap(\.skills).first(where: { $0.name == name }) else {
                check("tutorial skill exists", false, name)
                return
            }
            // Use only the displayed keys and the mouse slide. The guide
            // adds optional inputs for choosing a rim or softening a catch.
            let cues = skill.cues.filter { t.step.keys.contains($0.input) || $0.input == .slideLeft || $0.input == .slideRight }
            let demo = SkillDemo(Skill(name, skill.tip, cues))
            while demo.frame < skill.end && !t.landed {
                demo.advance(to: demo.frame + 1)
                _ = t.update(demo.world, hand: hand, now: demo.world.time)
            }
            check("tutorial recognizes \(name)", t.landed && t.step.rawValue == name, demo.world.comboText)
            let reset = t.update(demo.world, hand: hand, now: demo.world.time + 1.5)
            check("tutorial advances after feedback for \(name)", name == "Juggle" ? t.finished && !reset : reset)
        }
        practice("Spike")
        world.pop()
        for _ in 0..<144 {
            world.advance(dt: 1.0 / 120, hand: hand)
            _ = t.update(world, hand: hand, now: world.time)
        }
        check("a plain spike cannot pass the flip lesson", !t.landed && t.step == .flip && t.needsReset)
        t.reset()
        practice("Ken Flip")
        for name in ["Big Cup", "Small Cup", "Base Cup", "Yank Spike", "Bird", "Lighthouse", "Juggle"] {
            practice(name)
        }
        check("the final juggle ends practice in hand", t.finished && t.step == .juggle)
    }

    private func checkBasics() {
        let demo = SkillDemo(.intro)
        let world = demo.world
        let cues = demo.skill.cues
        var catches = [String]()
        var grips = [TrickGrip]()
        let initialYaw = demo.yaw
        for (i, cue) in cues.enumerated() {
            let end = i + 1 < cues.count ? cues[i + 1].frame : demo.skill.end
            demo.advance(to: (cue.frame + end) / 2)
            switch cue.input {
            case .orbit: check("intro orbits the camera", abs(demo.yaw - initialYaw) > 1)
            case .depth: check("intro moves the grip in depth", world.manualDepth && world.ken.z < -0.08)
            case .scroll: check("intro turns the wrist", abs(world.handAngle) > 0.5)
            default: break
            }
            demo.advance(to: end)
            switch cue.input {
            case .pickUp:
                check("intro lifts the handle", world.grabbed == .ken && world.kenOrigin.y > SkillDemo.startGrip.y)
            case .pop, .flip, .yank, .slideLeft, .slideRight, .right:
                let moves = world.comboText.components(separatedBy: " → ")
                if let last = moves.last, !last.isEmpty, catches.last != last {
                    catches.append(last)
                }
                if cue.input == .flip { check("intro lands the flip", world.comboText.hasSuffix("Ken Flip → Spike")) }
            case .swap: grips.append(world.trickGrip)
            case .reset: check("intro resets in hand", world.trickGrip == .handle && world.comboCount == 0)
            default: break
            }
        }
        check("intro lands the spike, yank, flip and three cups",
              catches == ["Spike", "Yank Spike", "Spike", "Big Cup", "Small Cup", "Base Cup"],
              catches.joined(separator: ", "))
        check("intro switches to the ball and back", grips == [.ball, .handle])
        check("intro lets go", world.grabbed == nil)
    }

    private func checkComboLabel() {
        let badge = ComboLabel()
        func pose(_ count: Int, at time: Double, reduced: Bool = false) -> CGAffineTransform {
            badge.sync(count: count, moves: count == 0 ? "" : "\(count)× Juggle", scale: 2, now: time, reduceMotion: reduced)
            return badge.affineTransform()
        }
        let start = pose(1, at: 0)
        let peak = pose(1, at: 0.055)
        let rebound = pose(1, at: 0.10)
        check("the first move pops and shakes", start.a < 1 && peak.a > 1 && peak.tx * rebound.tx < 0)
        let next = pose(2, at: 0.12)
        check("another move restarts the shake mid-animation", next.tx * rebound.tx < 0)
        check("a steady count settles and stays still", pose(2, at: 0.5).isIdentity && pose(2, at: 1).isIdentity)
        check("Reduce Motion keeps the burst still", pose(3, at: 1.1, reduced: true).isIdentity && !badge.isHidden)
        check("a new chain pops again", pose(0, at: 1.2).isIdentity && badge.isHidden && pose(1, at: 1.3) == start)
    }

    private func checkComboCrowd() {
        let crowd = ComboCrowd()
        let screen = CGRect(x: 0, y: 0, width: 1200, height: 800)
        let hand = CGPoint(x: 500, y: 300)
        _ = crowd.sync(count: 10, hand: hand, scale: 1, screen: screen, now: 0, reduceMotion: false)
        let dogs = crowd.spectatorLayers
        let zoom = crowd.layer.affineTransform().a
        check("three dogs enter from each side at 10×",
              dogs.count == 6
              && dogs.filter { hand.x + $0.frame.maxX * zoom < screen.minX }.count == 3
              && dogs.filter { hand.x + $0.frame.minX * zoom > screen.maxX }.count == 3)
        _ = crowd.sync(count: 11, hand: hand, scale: 1, screen: screen, now: 1, reduceMotion: false)
        check("the dogs scatter across the bottom below the grip",
              dogs.allSatisfy { $0.position.y < -50 }
              && dogs.contains { $0.position.x < -95 } && dogs.contains { $0.position.x > 95 }
              && dogs.allSatisfy { (abs($0.position.x) - $0.bounds.width / 2) * zoom >= 16 })
        _ = crowd.sync(count: 0, hand: hand, scale: 1, screen: screen, now: 1, reduceMotion: false)
        let sizes = [0, 6, 11, 16, 20, 23, 26, 28, 34, 36, 37]
        var correct = true
        var fade: [Float] = []
        for count in 0...110 {
            let area = crowd.sync(count: count, hand: hand, scale: 1, screen: screen,
                                  now: 1 + Double(count) / 10, reduceMotion: false)
            let actors = crowd.spectatorLayers
            if (90...98).contains(count) {
                let pair = actors.suffix(2)
                fade.append(pair.first!.opacity)
                correct = correct && pair.allSatisfy { $0.opacity == fade.last }
            }
            correct = correct && actors.count == sizes[min(count / 10, 10)]
                && actors.allSatisfy { $0.contents != nil }
                && (count < 10 ? area.isNull : screen.contains(area) && crowd.layer.affineTransform().a == zoom)
        }
        check("each ten moves adds its spectators and the crowd caps at 100×", correct)
        check("the two portraits fade in together behind the robots",
              fade.first == 0 && fade.last == 0.5 && zip(fade, fade.dropFirst()).allSatisfy { $0 < $1 })
        let seats = crowd.spectatorLayers
        let bounds = seats.map(\.frame)
        for style in [CrowdStyle.aero, .blocks, .pixel, .dots] {
            let previous = seats.map { $0.contents as AnyObject }
            crowd.style = style
            let portraits = seats.dropFirst(sizes[8]).prefix(2)
            check("\(style.name) applies the portrait fade only once",
                  portraits.allSatisfy { $0.opacity == (style == .aero ? 1 : 0.5) })
            check("switching to \(style.name) updates every seat in place",
                  seats == crowd.spectatorLayers && bounds == seats.map(\.frame)
                  && zip(seats, previous).allSatisfy { actor, old in
                      actor.contents != nil && actor.contents as AnyObject !== old
                      && (actor.shadowOpacity > 0) == (style == .dots)
                      && (actor.magnificationFilter == .nearest) == (style == .pixel)
                  })
        }
        for style in [CrowdStyle.aero, .blocks] {
            let model = CrowdModel(role: .dog, variant: 0, style: style)
            func silhouette(_ angle: Float) -> [Bool] {
                let image = model.image(frame: 0, angle: angle)
                let pixels = image.dataProvider!.data!
                let bytes = CFDataGetBytePtr(pixels)!
                return (0..<image.height).flatMap { y in
                    (0..<image.width).map { x in bytes[y*image.bytesPerRow + 4*x + 3] >= 128 }
                }
            }
            let front = silhouette(0)
            let side = silhouette(.pi / 2)
            check("\(style.name) projects a different silhouette when the model turns",
                  front.contains(true) && side.contains(true) && front != side)
        }
        // Exercise the exported pose keys, including the firing cels played
        // outside the ordinary robot cycle. Check the final shaded pixels.
        func validPose(_ image: CGImage, stone: Bool) -> Bool {
            let pixels = image.dataProvider!.data!
            let bytes = CFDataGetBytePtr(pixels)!
            var visible = 0, body = 0, colorful = 0
            var peak: UInt8 = 0
            for y in 0..<image.height {
                for x in 0..<image.width {
                    let i = y * image.bytesPerRow + 4 * x
                    let alpha = bytes[i + 3]
                    if alpha == 0 { continue }
                    visible += 1
                    if stone {
                        guard bytes[i] == bytes[i + 1], bytes[i] == bytes[i + 2] else { return false }
                        peak = max(peak, alpha)
                    } else {
                        let r = bytes[i], g = bytes[i + 1], b = bytes[i + 2]
                        let high = max(r, g, b), low = min(r, g, b)
                        guard high <= alpha else { return false }
                        if (210...222).contains(alpha) { body += 1 }
                        if high - low > 85 { colorful += 1 }
                        peak = max(peak, low)
                    }
                }
            }
            if stone { return peak == 255 }
            // Allow for antialiasing and different proportions of white armor.
            // Check the 84% base opacity, strong color and bright reflections.
            return body * 3 >= visible && colorful * 6 >= visible && peak >= 192
        }
        for style in [CrowdStyle.aero, .blocks] {
            let valid = Spectator.allCases.allSatisfy { role in
                let tier = role.milestone / 10
                let count = role.isSpirit ? 1 : sizes[tier] - sizes[tier - 1]
                return (0..<count).allSatisfy { variant in
                    var frames = Set(role.cycle(variant).map(\.cel))
                    if role == .mecha { frames.formUnion([5, 6]) }
                    return frames.allSatisfy { frame in
                        let image = role.image(variant: variant, frame: frame, style: style)
                        return validPose(image, stone: style == .blocks)
                    }
                }
            }
            check("all \(style.name) Blender poses render with the expected opacity and palette", valid)
        }
        let animated = Spectator.allCases.allSatisfy { role in
            let tier = role.milestone / 10
            let count = role.isSpirit ? 1 : sizes[tier] - sizes[tier - 1]
            let routines = (0..<count).map { role.cycle($0) }
            return Set(routines).count == count && routines.enumerated().allSatisfy { variant, steps in
                let poses = Set(steps.map(\.cel)).map { role.sprite(variant, $0).rows }
                return Set(poses).count >= 4
            }
        }
        check("each spectator has a distinct routine with at least four dot poses", animated)
        let kidsAreShorter = (0..<5).allSatisfy { index in
            let kid = Spectator.pupil.sprite(index, 0).rows
            let adult = Spectator.salaryman.sprite(index, 0).rows
            return kid.count < adult.count
        }
        check("schoolkids are smaller than the salarymen", kidsAreShorter)
        // Track the dragon's eyes through all four quadrants of its orbit.
        let orbit = Spectator.dragon.cycle(0)
        let quadrants = stride(from: 0, to: orbit.count, by: 6).map { index -> Int in
            let rows = Spectator.dragon.sprite(0, orbit[index].cel).rows
            guard let y = rows.firstIndex(where: { $0.contains("K") }),
                  let x = rows[y].firstIndex(of: "K") else { return -1 }
            return (y < rows.count / 2 ? 0 : 2) + (x < rows[y].count / 2 ? 0 : 1)
        }
        check("the dragon circles overhead within the combo timeout", quadrants == [2, 0, 1, 3])
        let cast = crowd.spectatorLayers
        func arrivals(_ tier: Int) -> ArraySlice<CALayer> {
            cast.dropFirst(sizes[tier - 1]).prefix(sizes[tier] - sizes[tier - 1])
        }
        let robots = arrivals(7)
        let angels = arrivals(8)
        check("all three samurai use three-point dots",
              arrivals(6).allSatisfy { $0.bounds.size == CGSize(width: 29 * 3, height: 22 * 3) })
        check("both robots render at 125% of their original size",
              robots.count == 2 && robots.enumerated().allSatisfy { variant, robot in
                  let grid = Spectator.mecha.sprite(variant, 0).rows
                  return robot.bounds.width == CGFloat(grid[0].count) * 3.125
                      && robot.bounds.height == CGFloat(grid.count) * 3.125
              })
        let shots = (0..<33).compactMap { LaserDuel.Shot(elapsed: (Double($0) + 0.1) / 12) }
        check("robots wait for landing, then alternate laser fire and stagger on impact",
              shots.count == 16 && shots.filter { $0.tick == 4 }.map(\.shooter) == [0, 1]
              && shots.filter { $0.tick == 5 }.allSatisfy {
                  $0.pose(for: $0.shooter).cel == 6 && $0.pose(for: 1 - $0.shooter).y > 0
              })
        // Sample the same clock at two display rates. One dot-art frame
        // lasts exactly five 60 Hz callbacks or ten 120 Hz callbacks.
        func playback(_ fps: Int) -> [[ObjectIdentifier]] {
            var frames: [[ObjectIdentifier]] = []
            for i in 0..<(fps * 2) {
                let time = 13 + Double(i) / Double(fps) + 0.001
                _ = crowd.sync(count: 111, hand: hand, scale: 1, screen: screen, now: time, reduceMotion: false)
                frames.append(cast.map { ObjectIdentifier($0.contents as AnyObject) })
            }
            return frames
        }
        let sixty = playback(60), fast = playback(120)
        check("sprite timing holds 12 poses per second at 60 and 120 Hz",
              fast.indices.allSatisfy { fast[$0] == sixty[$0 / 10 * 5] }
              && cast.indices.allSatisfy { index in Set(sixty.map { $0[index] }).count >= 4 })
        var flights = angels.map { _ in CGRect.null }
        var closestCenter = CGFloat.infinity
        var footprint = CGRect.null
        var orbitBounds = CGRect.null
        var facesClear = true
        for tick in orbit.indices {
            _ = crowd.sync(count: 111, hand: hand, scale: 1, screen: screen,
                           now: 15 + Double(tick) / 12 + 0.001, reduceMotion: false)
            for (i, angel) in angels.enumerated() {
                flights[i] = flights[i].union(CGRect(origin: angel.position, size: .zero))
            }
            // The two portraits have different amounts of artwork below the face.
            for (portrait, offset) in zip(arrivals(9), [CGFloat(16), 31]) {
                let face = CGRect(x: portrait.position.x - 22, y: portrait.position.y + offset - 5,
                                  width: 44, height: 14)
                if (angels + robots).contains(where: { $0.frame.intersects(face) }) { facesClear = false }
            }
            for actor in cast.dropLast() { footprint = footprint.union(actor.frame) }
            orbitBounds = orbitBounds.union(cast.last!.frame)
            // Wide costumes can overlap behind the handle, but the characters
            // themselves should flank it. Only the dragon crosses the centre.
            for actor in cast.dropLast() { closestCenter = min(closestCenter, abs(actor.position.x)) }
        }
        check("spectators flank the handle through a full flight", closestCenter * zoom >= 24)
        check("the lower rows spread out without enlarging the characters",
              abs(zoom - 2 * 160.0 / 452) < 0.0001
              && (260...286).contains(footprint.width * zoom)
              && (208...216).contains(footprint.height * zoom))
        check("all six angels fly above the robot duel",
              flights.count == 6 && flights.allSatisfy { $0.minY > 110 && $0.width >= 10 && $0.height >= 10 })
        check("the angels and robots leave both faces clear throughout the flight", facesClear)
        check("the dragon stays centered above the angels for its entire orbit",
              orbitBounds.midX == 0 && orbitBounds.minY > footprint.maxY)
        // Over one exchange, each pair must shoot both ways and finish
        // each flight with a spark at the opposing bow.
        var rightward = Set<ObjectIdentifier>(), leftward = Set<ObjectIdentifier>()
        var sparks = Set<ObjectIdentifier>()
        for tick in 0..<28 {
            _ = crowd.sync(count: 111, hand: hand, scale: 1, screen: screen,
                           now: 17 + Double(tick) / 12 + 0.001, reduceMotion: false)
            for arrow in crowd.layer.sublayers ?? [] where arrow.name == "Angel arrow" {
                let id = ObjectIdentifier(arrow)
                if arrow.bounds.width == arrow.bounds.height { sparks.insert(id) }
                else if arrow.affineTransform().a > 0 { rightward.insert(id) }
                else { leftward.insert(id) }
            }
        }
        check("three angel pairs trade arrows and spark on impact",
              rightward.count == 3 && rightward == leftward && sparks == leftward)
        let corner = CGPoint(x: 1198, y: 795)
        let area = crowd.sync(count: 111, hand: corner, scale: 1.35, screen: screen, now: 20, reduceMotion: true)
        check("the crowd fits near screen edges", screen.contains(area))
        let dogsAtRest = arrivals(1).map(\.position)
        check("the dog row fans out at 1.25× spacing below the samurai",
              dogsAtRest.allSatisfy { $0.y < -75 }
              && zip(dogsAtRest.prefix(3), dogsAtRest.suffix(3)).allSatisfy { left, right in
                  abs(left.x + right.x) <= 6
              }
              && abs(dogsAtRest[2].x - dogsAtRest[0].x + 100) <= 6
              && abs(dogsAtRest[5].x - dogsAtRest[3].x - 100) <= 6)
        check("the resting robots meet the samurai row",
              zip(robots, arrivals(6)).allSatisfy { robot, samurai in
                  robot.frame.minY <= samurai.frame.maxY && robot.position.y > samurai.frame.maxY
              })
        let lower = cast.prefix(sizes[2]).map { $0.position.y }
        let upper = (arrivals(5) + arrivals(6)).map { $0.position.y }
        check("the scattered crowd builds up from both sides of the base",
              lower.count == sizes[2] && upper.count == 6
              && lower.reduce(0, +) / CGFloat(lower.count) + 40 < upper.reduce(0, +) / 6
              && arrivals(2).contains { $0.position.x < 0 } && arrivals(2).contains { $0.position.x > 0 })
        let spirits = arrivals(9)
        check("both portraits appear at 125% scale and half opacity behind their robots",
              spirits.count == 2 && zip(spirits, robots).allSatisfy { spirit, robot in
                  let grid = (spirit.position.x < 0 ? Spectator.buddha : .trump).sprite(0, 0).rows
                  return spirit.opacity == 0.5 && spirit.zPosition < robot.zPosition
                  && spirit.position.x.sign == robot.position.x.sign && spirit.position.y > robot.position.y
                  && spirit.bounds.width == CGFloat(grid[0].count) * 6.25
                  && spirit.bounds.height == CGFloat(grid.count) * 6.25
              })
        let still = cast.map(\.position)
        let images = cast.map { ObjectIdentifier($0.contents as AnyObject) }
        _ = crowd.sync(count: 111, hand: corner, scale: 1.35, screen: screen, now: 21, reduceMotion: true)
        check("Reduce Motion skips entrances and holds each pose",
              crowd.layer.sublayers?.count == cast.count && cast.map(\.position) == still
              && cast.map { ObjectIdentifier($0.contents as AnyObject) } == images)
        _ = crowd.sync(count: 80, hand: hand, scale: 1, screen: screen, now: 22, reduceMotion: false)
        _ = crowd.sync(count: 79, hand: hand, scale: 1, screen: screen, now: 23, reduceMotion: false)
        check("arrows leave with the angels below 80×", crowd.layer.sublayers?.contains { $0.name == "Angel arrow" } == false)
        _ = crowd.sync(count: 80, hand: hand, scale: 1, screen: screen, now: 24, reduceMotion: false)
        _ = crowd.sync(count: 80, hand: hand, scale: 1, screen: screen, now: 26, reduceMotion: false)
        let leaving = crowd.spectatorLayers
        let origins = leaving.map(\.position)
        let anchor = crowd.layer.position
        let cleared = crowd.sync(count: 0, hand: corner, scale: 1, screen: screen, now: 26, reduceMotion: false)
        check("a broken combo frees the HUD but preserves the last crowd pose",
              cleared.isNull && crowd.isExiting && crowd.layer.sublayers?.count == leaving.count
              && leaving.map(\.position) == origins)
        _ = crowd.sync(count: 1, hand: corner, scale: 1, screen: screen, now: 26.45, reduceMotion: false)
        check("spectators hop outward and angels fly up independently of the pointer",
              crowd.layer.position == anchor && zip(leaving, origins).allSatisfy { actor, origin in
                  abs(actor.position.x) > abs(origin.x) && actor.position.y > origin.y
              })
        _ = crowd.sync(count: 1, hand: corner, scale: 1, screen: screen, now: 27, reduceMotion: false)
        check("the last spectator leaves within a second", !crowd.isExiting && crowd.layer.sublayers?.isEmpty != false)
        _ = crowd.sync(count: 10, hand: hand, scale: 1, screen: screen, now: 28, reduceMotion: false)
        _ = crowd.sync(count: 0, hand: hand, scale: 1, screen: screen, now: 28.35, reduceMotion: false)
        _ = crowd.sync(count: 10, hand: hand, scale: 1, screen: screen, now: 28.5, reduceMotion: false)
        check("a new audience replaces an interrupted exit", !crowd.isExiting && crowd.layer.sublayers?.count == 6)
        _ = crowd.sync(count: 0, hand: hand, scale: 1, screen: screen, now: 29, reduceMotion: true)
        check("Reduce Motion clears the crowd immediately", !crowd.isExiting && crowd.layer.sublayers?.isEmpty != false)

        let meter = TrickMeter()
        let world = KendamaWorld(minX: -1, maxX: 1.4, floorY: 0)
        let pointer = Vec2(0.5, 0.3)
        world.resetInHand(at: pointer)
        world.run(seconds: 0.3, hand: pointer)
        func positions(at point: Vec2) -> [CGPoint] {
            meter.sync(world, charge: 0.4, pointer: point, scale: 1, contentsScale: 2, screen: screen, now: world.time)
            return [meter.position, meter.comboLabel.position]
        }
        let nearEdge = Vec2(0.92, 0.3)
        var before = [CGPoint]()
        for count in 1...10 {
            world.pop()
            world.run(seconds: 0.92, hand: pointer)
            if count == 9 { before = positions(at: pointer) + positions(at: nearEdge) }
        }
        check("spectators do not shift the meter or combo at the center or edge",
              world.comboCount == 10 && before == positions(at: pointer) + positions(at: nearEdge))
        check("the dragon clears the upright ball without shifting the crowd or combo burst", Settings.sizes.allSatisfy { size in
            meter.sync(world, charge: nil, pointer: pointer, scale: size.scale, contentsScale: 2, screen: screen, now: 19)
            let anchor = meter.crowd.layer.position
            let grip = CGPoint(x: pointer.x * 1000 * size.scale, y: pointer.y * 1000 * size.scale)
            let area = meter.crowd.sync(count: 90, hand: grip, scale: size.scale, screen: screen, now: 20, reduceMotion: true)
            _ = meter.crowd.sync(count: 100, hand: grip, scale: size.scale, screen: screen, now: 21, reduceMotion: true)
            let dragon = meter.crowd.spectatorLayers.last!
            let orbitBottom = anchor.y + dragon.frame.minY * meter.crowd.layer.affineTransform().a
            let base = grip.y + CGFloat(KenDesign.baseY - KenDesign.gripY) * size.scale
            let height = CGFloat(KenDesign.tipY - KenDesign.baseY) * size.scale
            let lift = height / 3
            let aboveTip = (area.maxY - base - height) / size.scale
            let ballTop = base + height + CGFloat(BallDesign.radius - BallDesign.bottomY) * size.scale
            let belowBase = (base - area.minY) / size.scale
            return anchor == meter.crowd.layer.position && (10...13).contains(belowBase)
                && (40...43).contains(aboveTip) && area.width <= 286 * size.scale && orbitBottom > ballTop
                && abs(meter.comboLabel.position.y - meter.comboLabel.bounds.height / 2 - meter.frame.maxY - 22 - lift) < 0.01
        })
    }

    private func checkComboTrails() {
        // Move only the ball at 1 m/s. The same time span should leave
        // the same length of light on a 60 Hz or a 120 Hz display.
        func trace(_ combo: Int, fps: Int = 60) -> ComboTrails {
            var trails = ComboTrails()
            for frame in 0...fps / 2 {
                let y = Float(frame) * 1000 / Float(fps)
                trails.record(combo: combo, dt: 1 / Double(fps),
                              ball: SIMD2(0, y), ken: .zero)
            }
            trails.draw(relativeTo: .zero)
            return trails
        }
        func length(_ trails: ComboTrails) -> Float {
            500 - (trails.vertices.map(\.position.y).min() ?? 500)
        }
        func intensity(_ trail: ComboTrails) -> Float { trail.vertices.map(\.glow).max() ?? 0 }
        let low = trace(2)
        var high = trace(12)
        check("particle trails begin at 2×", trace(1).vertices.isEmpty && !low.vertices.isEmpty)
        check("longer combos leave longer, brighter trails", length(high) > length(low) + 80
              && intensity(high) > intensity(low))
        // Measure only the symbols that are currently switched on.
        func litLength(_ trail: ComboTrails) -> Float {
            500 - (trail.vertices.filter { $0.opacity == 1 }.map(\.position.y).min() ?? 500)
        }
        let levels = [low, trace(5), trace(10), trace(20)]
        check("combo effects build gradually through a 12× midpoint",
              ComboEffects.power(5) < 0.2 && ComboEffects.power(12) == 0.5
              && ComboEffects.power(24) == 0.8 && ComboEffects.power(48) > 0.9)
        check("longer combos fill the trail with more particles",
              zip(levels, levels.dropFirst()).allSatisfy { $0.vertices.count < $1.vertices.count })
        var crossing = trace(4)
        check("4× has falling particles alone", !crossing.vertices.isEmpty && crossing.ribbon.isEmpty)
        var steadyFour = crossing
        steadyFour.record(combo: 4, dt: 1.0 / 60, ball: SIMD2(0, 520), ken: .zero)
        steadyFour.draw(relativeTo: .zero)
        crossing.record(combo: 5, dt: 1.0 / 60, ball: SIMD2(0, 520), ken: .zero)
        crossing.draw(relativeTo: .zero)
        let oldMarks = steadyFour.vertices.suffix(10)
        check("raising the combo leaves existing particles on their paths",
              oldMarks.count == 10 && crossing.vertices.count >= 10
              && zip(oldMarks, crossing.vertices.suffix(10)).allSatisfy {
                  $0.position == $1.position && $0.shape == $1.shape && $0.opacity == $1.opacity
              })
        check("5× adds a ribbon only along new motion",
              !crossing.vertices.isEmpty && crossing.ribbon.contains { $0.opacity > 0 }
              && crossing.ribbon.allSatisfy { $0.position.y >= 500 })
        let ribbons = levels.dropFirst().map { trail in trail.ribbon.filter { $0.opacity > 0.1 } }
        check("higher combos produce longer, brighter ribbons",
              zip(ribbons, ribbons.dropFirst()).allSatisfy { a, b in
                  (a.map(\.opacity).max() ?? 0) < (b.map(\.opacity).max() ?? 0)
                  && (a.last?.position.y ?? 0) > (b.last?.position.y ?? 0)
              })
        check("trail length and brightness keep rising through 2×, 5×, 10× and 20×",
              zip(levels, levels.dropFirst()).allSatisfy { a, b in
                  litLength(b) > litLength(a) && intensity(b) > intensity(a)
              })
        let faster = trace(12, fps: 120)
        check("trail length follows elapsed time", abs(length(high) - length(faster)) < 6)
        let marks = high.vertices.dropFirst()
        check("trails mix all four shapes consistently at 60 and 120 Hz",
              Set(marks.map(\.shape)) == [0, 1, 2, 3]
              && high.vertices.map(\.shape) == faster.vertices.map(\.shape))
        check("trail scatter is stable at 60 and 120 Hz",
              marks.count > 10 && high.vertices.count == faster.vertices.count
              && marks.contains { $0.position.x > 60 } && marks.contains { $0.position.x < -60 }
              && zip(high.vertices, faster.vertices).allSatisfy { simd_distance($0.position, $1.position) < 0.1 })
        check("trail particles switch fully on or off at 60 and 120 Hz",
              Set(marks.map(\.opacity)) == [0, 1]
              && high.vertices.map(\.opacity) == faster.vertices.map(\.opacity))

        // A 4.8 m/s sweep can travel farther than the entire 2× trail
        // between frames. The bright portion must still reach the toy.
        var fast = ComboTrails(), reference = ComboTrails()
        var y: Float = 0
        var steady = true
        fast.record(combo: 2, dt: 1.0 / 240, ball: .zero, ken: .zero)
        reference.record(combo: 2, dt: 1.0 / 240, ball: .zero, ken: .zero)
        for ticks in [4, 4, 4, 4, 4, 4, 8, 1, 12, 2, 16, 0, 4] {
            for _ in 0..<ticks {
                y += 20
                reference.record(combo: 2, dt: 1.0 / 240, ball: SIMD2(0, y), ken: .zero)
            }
            fast.record(combo: 2, dt: Double(ticks) / 240, ball: SIMD2(0, y), ken: .zero)
            fast.draw(relativeTo: SIMD2(0, y))
            guard y >= 480 else { continue }
            reference.draw(relativeTo: SIMD2(0, y))
            let lit = fast.vertices.filter { $0.opacity == 1 }.map(\.position.y)
            steady = steady && abs(intensity(fast) - intensity(low)) < 0.01
                && (lit.max() ?? -100) > -1 && (lit.min() ?? 0) < -70
                && fast.vertices.count == reference.vertices.count
                && zip(fast.vertices, reference.vertices).allSatisfy {
                    simd_distance($0.position, $1.position) < 0.1 && $0.opacity == $1.opacity
                }
        }
        check("fast trails stay attached and blink consistently through missed frames and redraws", steady)

        // Move both pieces on separate tracks, including the one in hand.
        // Keep an 80 mm gap between the two trails, allowing outward scatter.
        let gapHalfWidth: Float = 40
        var juggle = ComboTrails()
        func exchange(_ frames: ClosedRange<Int>, _ flight: ComboTrails.Flight) {
            for frame in frames {
                let y = Float(frame * 12)
                juggle.record(combo: 12, dt: 1.0 / 60, ball: SIMD2(-100, y),
                              ken: SIMD2(100, y), flight: flight)
            }
            juggle.draw(relativeTo: .zero)
        }
        exchange(0...12, .regular)
        // Each 144 mm path has 28 marks spaced 5 mm apart, plus the head.
        check("both trails emit a particle every 5 mm at 12×", juggle.vertices.count == 2 * 29)
        let heads = juggle.vertices.filter { $0.position.y == 144 }
        check("each moving piece leaves its own trail of particles",
              heads.map(\.position.x).sorted() == [-100, 100]
              && heads.allSatisfy { abs($0.radius - 3.1) < 0.001 }
              && juggle.vertices.allSatisfy { abs($0.position.x) > gapHalfWidth })
        juggle = ComboTrails()
        exchange(0...12, .juggleKen)
        let kenPeak = intensity(juggle)
        check("Q follows the airborne ken with one trail of particles",
              kenPeak > 0 && juggle.vertices.allSatisfy { $0.position.x > gapHalfWidth })
        exchange(13...16, .juggleBall)
        let caught = juggle.vertices.filter { $0.position.x > 0 }
        check("Q keeps the catch separate from the new trail",
              caught.contains { $0.position.y == 192 && $0.opacity == 1 && $0.glow == kenPeak }
              && juggle.vertices.contains { $0.position.x < 0 && $0.opacity > 0 }
              && juggle.vertices.allSatisfy { abs($0.position.x) > gapHalfWidth })
        exchange(17...25, .juggleBall)
        check("only the airborne ball stays lit after the exchange",
              intensity(juggle) > 0 && juggle.vertices.allSatisfy { $0.position.x < -gapHalfWidth })
        check("the ribbon follows the airborne ball after a Q exchange",
              !juggle.ribbon.isEmpty && juggle.ribbon.allSatisfy { $0.position.x == -100 })

        // Reverse through a brief stop and a slow first step. A taper
        // here would split the trail at the very top of the swing.
        var turn = ComboTrails()
        for x: Float in [0, 30, 60, 60, 59.6, 30, 0] {
            turn.record(combo: 8, dt: 1.0 / 60,
                        ball: SIMD2(x, 0), ken: .zero)
        }
        turn.draw(relativeTo: .zero)
        let bend = turn.vertices.filter { simd_distance($0.position, SIMD2(60, 0)) < 15 }
        check("a paused reversal keeps particles lit around the turn",
              bend.count >= 2 && bend.contains { $0.opacity == 1 && $0.radius > 0 })
        check("the ribbon stays continuous through the reversal",
              turn.ribbon.contains { $0.position.x > 58 && $0.opacity > 0 }
              && stride(from: 2, to: turn.ribbon.count, by: 2).allSatisfy {
                  turn.ribbon[$0 - 1].position == turn.ribbon[$0].position
              })

        func coast(_ trail: inout ComboTrails, combo: Int, frames: Int) {
            for _ in 0..<frames {
                trail.record(combo: combo, dt: 1.0 / 60,
                             ball: SIMD2(0, 500), ken: .zero)
            }
            trail.draw(relativeTo: .zero)
        }
        var falling = high
        // Let the initial scatter slow before measuring gravitational acceleration.
        coast(&falling, combo: 12, frames: 6)
        let start = Array(falling.vertices.dropFirst().prefix(5))
        coast(&falling, combo: 12, frames: 6)
        let midway = Array(falling.vertices.dropFirst().prefix(5))
        coast(&falling, combo: 12, frames: 6)
        let end = Array(falling.vertices.dropFirst().prefix(5))
        check("trail particles keep their shape as they fall",
              start.map(\.shape) == midway.map(\.shape) && start.map(\.shape) == end.map(\.shape))
        check("trail particles keep flickering as they fall",
              zip(start, midway).contains { $0.opacity != $1.opacity })
        check("trail particles fall at full size and glow after the toy stops",
              end.count == 5 && midway.count == 5 && start.count == 5 && start.indices.allSatisfy { i in
                  let firstDrop = start[i].position.y - midway[i].position.y
                  let secondDrop = midway[i].position.y - end[i].position.y
                  return secondDrop > firstDrop + 10 && start[i].radius == end[i].radius
                      && start[i].glow == end[i].glow
              })
        let count = high.vertices.count
        coast(&high, combo: 12, frames: 10)
        let remaining = high.vertices.count
        coast(&high, combo: 12, frames: 10)
        let tail = high.vertices.count
        coast(&high, combo: 12, frames: 16)
        check("trail particles expire at staggered times at rest",
              count > remaining && remaining > tail && tail > 0 && high.vertices.isEmpty && high.ribbon.isEmpty)
        var fading = levels[1]
        coast(&fading, combo: 0, frames: 6)
        let glow = fading.ribbon.map(\.opacity).max() ?? 0
        coast(&fading, combo: 0, frames: 20)
        check("a broken combo lets the ribbon fade away",
              glow > 0 && glow < (levels[1].ribbon.map(\.opacity).max() ?? 0) && fading.ribbon.isEmpty)
        var broken = low
        coast(&broken, combo: 0, frames: 4)
        let afterglow = intensity(broken)
        var restarted = broken
        coast(&broken, combo: 0, frames: 14)
        check("ending a combo keeps particles at full glow until they expire",
              afterglow > 0 && afterglow == intensity(low) && broken.vertices.isEmpty)
        restarted.record(combo: 2, dt: 1.0 / 60, ball: SIMD2(0, 600), ken: .zero)
        restarted.draw(relativeTo: .zero)
        check("a new combo starts without old trails", restarted.vertices.isEmpty)
    }

    private func checkLandingSparks() {
        let w = KendamaWorld(minX: 0, maxX: 1, floorY: 0)
        let hand = Vec2(0.5, 0.2)
        var sparks = LandingSparks()
        func frame(_ dt: Double) -> [LightParticle] {
            let anchor = SIMD2(Float(w.kenOrigin.x * 1000), Float(w.kenOrigin.y * 1000))
            sparks.update(w, dt: dt, anchor: anchor, view: matrix_identity_float4x4)
            var burst: [LightParticle] = []
            sparks.appendSparks(relativeTo: .zero, into: &burst)
            return burst
        }
        w.resetInHand(at: hand)
        var counts: [Int] = [], peaks: [Float] = []
        var shapes = Set<UInt32>()
        var stableShapes = true
        for combo in 1...24 {
            w.pop()
            w.run(seconds: 0.73, hand: hand)
            let initial = frame(1.0 / 60)
            let flying = frame(0.1)
            let falling = frame(0.2)
            shapes.formUnion(initial.map(\.shape))
            stableShapes = stableShapes && initial.map(\.shape) == flying.map(\.shape)
                && initial.map(\.shape) == falling.map(\.shape)
            counts.append(initial.count)
            peaks.append(initial.first?.glow ?? 0)
            if combo == 1, let pivot = w.lastLanding?.pivot {
                let center = SIMD2(Float((w.kenOrigin.x + pivot.x) * 1000),
                                   Float((w.kenOrigin.y + pivot.y) * 1000))
                check("one burst is emitted at the landing point",
                      !initial.isEmpty && initial.allSatisfy { simd_distance($0.position, center) < 0.1 }
                      && flying.count == initial.count && falling.count == initial.count)
                check("landing particles scatter to both sides",
                      flying.contains { $0.position.x < center.x - 15 }
                      && flying.contains { $0.position.x > center.x + 15 })
                check("landing particles blink independently with no intermediate opacity",
                      Set((initial + flying + falling).map(\.opacity)) == [0, 1]
                      && zip(initial, flying).contains { $0.opacity > $1.opacity }
                      && zip(initial, flying).contains { $0.opacity < $1.opacity }
                      && falling.map(\.opacity) == frame(0).map(\.opacity))
                check("landing particles keep their glow as they fall",
                      zip(flying, falling).allSatisfy { $1.position.y < $0.position.y && $1.glow == $0.glow })
            }
            w.run(seconds: 0.19, hand: hand)
            _ = frame(0.3)
        }
        check("landing bursts build from 8 sparks to 26 at 12× and 37 at 24×",
              counts.first == 8 && counts[11] == 26 && counts.last == 37
              && zip(counts, counts.dropFirst()).allSatisfy { (0...2).contains($1 - $0) }
              && zip(peaks, peaks.dropFirst()).allSatisfy(<))
        check("landing sparks use all four shapes and retain them in flight",
              shapes == [0, 1, 2, 3] && stableShapes)
        check("landing sparks fully expire", frame(0).isEmpty)
        w.pop()
        w.run(seconds: 0.49, hand: hand)
        check("a Q handoff makes no sparks", w.changeGrip(.ball) && frame(1.0 / 60).isEmpty)
        w.resetStanding(x: 0.5)
        w.setBall(center: Vec2(0.68, 0.035), angle: 0, vel: Vec2(0, -1))
        w.resetRope()
        w.run(seconds: 0.01)
        check("a ground bounce makes no sparks", frame(0.01).isEmpty)

        // The initial F strike and the eventual cup landing both make a
        // contact sound. Only the second one should produce a wave.
        w.resetInHand(at: hand)
        w.run(seconds: 0.5, hand: hand)
        w.pop()
        var strikeQuiet = false, cupLit = false
        var catchHand = hand - Vec2(0.060, 0)
        for step in 0..<200 {
            if step == 22 { w.turnQuarter(-1) }
            if step == 49 { w.strike() }
            if step == 74 { w.cushion() }
            w.advance(dt: 1.0 / 120, hand: step < 32 ? hand : catchHand)
            let lights = frame(1.0 / 120)
            if w.drainImpacts().contains(where: { $0.isLanding }) {
                if w.comboCount == 1 {
                    strikeQuiet = lights.isEmpty
                    // Move the cup under the ball's rebound.
                    catchHand.x += w.ball.vel.x * 2 * w.ball.vel.y / abs(w.gravity.y)
                }
                if w.comboCount == 2 { cupLit = !lights.isEmpty }
            }
        }
        check("the strike stays dark and its cup landing lights up", strikeQuiet && cupLit)
    }

    func run() {
        // Exercise the alternate meshes throughout the input and trick tests.
        c.setSkin(Skin.all.firstIndex { $0.material == .concrete }!, persist: false)
        checkAppearance()
        checkMenuAndGuide()
        checkTutorial()
        checkComboLabel()
        checkComboCrowd()
        checkComboTrails()
        checkLandingSparks()
        let w = c.world
        let combo = c.playfield.sublayers?.compactMap { $0 as? ComboLabel }.first
        let frame = c.panel.frame
        let away = CGPoint(x: frame.minX + 40, y: frame.maxY - 40)
        c.pointerOverride = away
        c.onlyEventNumber = SelfTest.marker
        c.takesKeyboard = false
        // Test against stock physics, without touching the saved settings.
        for k in Knobs.all { c.setKnob(k.key, k.fallback, persist: false) }
        // Start from a freshly stood-up toy mid-screen, whatever state it was left in.
        c.pointerOverride = CGPoint(x: frame.midX, y: frame.minY + 100)
        c.standUp()
        c.pointerOverride = away
        print("window \(c.panel.windowNumber)")
        fflush(stdout)
        var grip = CGPoint.zero
        var lifted = CGPoint.zero
        var startY = 0.0
        var chargedLaunchY = 0.0
        var launchX = 0.0
        var launchDrift = 0.0
        var depthStart = 0.0
        var stableCanvas = false
        var minShake: CGFloat = 0
        var maxShake: CGFloat = 0

        let card = c.playfield.sublayers?.compactMap { $0 as? TutorialCard }.first
        let originalSkin = c.settings.skin
        let remote = Skin.all.firstIndex { $0.material == .remote }!
        c.setSkin(remote, persist: false)
        if let menu = c.menuProvider?(), let start = menu.item(withTitle: "Start Tutorial") {
            menu.performActionForItem(at: menu.index(of: start))
        }
        at(0.4) { [self] in
            check("menu starts the live tutorial", c.tutorial?.step == .lift && card?.isHidden == false)
            check("practice uses real cups without changing the selected skin",
                  c.settings.skin == remote && w.cupPhysics == .standard)
            check("menu offers restart and exit during practice",
                  c.menuProvider?().item(withTitle: "Restart Tutorial") != nil
                  && c.menuProvider?().item(withTitle: "End Tutorial") != nil)
            guard let card else { return }
            let skip = c.panel.convertPoint(toScreen: CGPoint(x: card.frame.maxX - 35, y: card.frame.maxY - 20))
            c.pointerOverride = skip
            send(.leftMouseDown, at: skip)
            send(.leftMouseUp, at: skip)
            check("Skip closes the card without picking up", c.tutorial == nil && card.isHidden && !c.holding)
            check("leaving practice restores the selected skin", w.cupPhysics == .remote)
            c.setSkin(originalSkin, persist: false)
            c.startTutorial()
        }
        at(0.4) { [self] in
            grip = screenPoint(w.kenDesignPoint(0, -60))
            c.pointerOverride = grip
            send(.leftMouseDown, at: grip)
            send(.leftMouseUp, at: grip)
            c.pointerOverride = CGPoint(x: frame.midX, y: frame.midY)
        }
        at(0.4) { [self] in
            check("replaying starts at pickup and follows the hand", c.tutorial?.step == .reset)
            key("r")
            key("\r")
            check("R advances and Return skips one step", c.tutorial?.step == .flip)
            key("w")
            let pop = c.tutorial?.prompt(w, charge: c.popCharge, hand: .zero, now: CACurrentMediaTime() + 0.2)
            check("a held W lights the first key", pop?.keys == [.pop, .flip] && pop?.active == 0)
            key("w", up: true)
            key(" ")
            let flip = c.tutorial?.prompt(w, charge: c.popCharge, hand: .zero, now: CACurrentMediaTime())
            check("a Space tap lights the second key", flip?.completed == 2 && flip?.active == 1)
            key("\u{1b}")
            check("Escape ends practice without dropping", c.tutorial == nil && c.holding && card?.isHidden == true)
            c.standUp()
            c.pointerOverride = away
        }

        at(3.0) { [self] in
            print("— at rest")
            check("simulation asleep and frame loop idle", w.isSleeping && c.isIdle)
            check("window is click-through", c.panel.ignoresMouseEvents)
            grip = screenPoint(w.kenDesignPoint(0, -60))
            startY = w.kenOrigin.y
            c.pointerOverride = grip
        }
        at(0.4) { [self] in
            print("— pointer over the handle")
            check("window now accepts the mouse", !c.panel.ignoresMouseEvents)
            send(.leftMouseDown, at: grip)
            check("mouse-down grabs the ken", c.holding && w.grabbed == .ken && !c.isIdle)
            lifted = CGPoint(x: grip.x - 160, y: grip.y + 240)
        }
        at(0.1) { [self] in glide(to: lifted, duration: 0.6, dragging: true) }
        at(2.0) { [self] in
            print("— dragged up and to the left")
            let rise = w.kenOrigin.y - startY
            check("ken follows the pointer", abs(rise - 240 * c.metresPerPoint) < 0.006, String(format: "rose %.1f mm of %.1f", rise * 1000, 240 * c.metresPerPoint * 1000))
            let rel = (w.ken.localPoint(w.ballCenter) - w.kenGeo.designOrigin) * 1000
            print(String(format: "      ball is at (%.0f, %.0f) mm in the ken's frame (spiked = (0, 44))", rel.x, rel.y))
            print("— independent pop and ken flip")
            if let surface = c.playfield.sublayers?.compactMap({ $0 as? CAMetalLayer }).first {
                let size = surface.drawableSize
                let bounds = surface.bounds.size
                stableCanvas = size.width > 0 && size.height > 0 && surface.presentsWithTransaction
                c.beforeTick = { [weak c] _ in
                    if let root = c?.playfield {
                        minShake = min(minShake, root.sublayerTransform.m41)
                        maxShake = max(maxShake, root.sublayerTransform.m41)
                    }
                    if let c, let progress = w.popProgress, progress < 0.4 {
                        launchDrift = max(launchDrift, abs(c.projectedBall.x - launchX))
                    }
                    if surface.drawableSize != size || surface.bounds.size != bounds {
                        stableCanvas = false
                    }
                }
            }
            launchX = c.projectedBall.x
            key("w")
            check("W waits for release", c.popCharge != nil && w.popProgress == nil)
            key("w", up: true)
            check("tapping W pops without flipping", c.popCharge == nil && w.popProgress != nil && !w.tossInFlight)
        }
        at(0.12) { [self] in
            check("W launches vertically on screen", launchDrift < 0.001, String(format: "%.2f mm sideways", launchDrift * 1000))
            key(" ")
            check("Space spins without releasing the grip", w.flippingKen && !w.tossInFlight && w.grabbed == .ken && c.holding)
        }
        at(1.3) { [self] in
            let rel = (w.ken.localPoint(w.ballCenter) - w.kenGeo.designOrigin) * 1000
            check("the ken finishes one turn in hand", w.grabbed == .ken && !w.flippingKen && c.holding && abs(w.ken.angle - 2 * Double.pi) < 0.08,
                  String(format: "ken angle %.2f rad", w.ken.angle))
            check("and the ball lands back on the spike", hypot(rel.x, rel.y - 44) < 3, String(format: "ball at (%.0f, %.0f) mm", rel.x, rel.y))
            check("combo stays visible after the meter closes", combo?.isHidden == false
                  && combo?.count == 2 && combo?.moves == "Ken Flip → Spike" && combo?.contents != nil)
            key("w")
        }
        at(0.9) { [self] in
            check("a full charge stays stored", c.popCharge == 1 && w.popProgress == nil)
            chargedLaunchY = w.ballCenter.y
            launchX = c.projectedBall.x
            key("W", shift: true, up: true)
            check("release fires even if Shift was pressed while charging", c.popCharge == nil && w.popProgress != nil)
            key(" ", shift: true)
        }
        at(0.50) { [self] in
            check("flips keep the launch vertical on screen", launchDrift < 0.001, String(format: "%.2f mm sideways", launchDrift * 1000))
            let rise = w.ballCenter.y - chargedLaunchY
            check("charged pop rises past the tap apex", rise > 0.24, String(format: "%.1f mm", rise * 1000))
        }
        at(1.0) { [self] in
            let rel = (w.ken.localPoint(w.ballCenter) - w.kenGeo.designOrigin) * 1000
            check("shift-space flips it back the other way", w.grabbed == .ken && abs(w.ken.angle) < 0.08 && hypot(rel.x, rel.y - 44) < 3,
                  String(format: "ken angle %.2f rad, ball at (%.0f, %.0f) mm", w.ken.angle, rel.x, rel.y))
            // Turn the wrist a quarter turn with the scroll wheel.
            for _ in 0..<13 {
                if let cg = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: -11, wheel2: 0, wheel3: 0),
                   let e = NSEvent(cgEvent: cg) {
                    c.scroll(e, fromSelfTest: true)
                }
            }
        }
        at(1.6) { [self] in
            c.beforeTick = nil
            check("drawing area stays fixed through flips and string extension", stableCanvas)
            let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            let shook = reduced ? minShake == 0 && maxShake == 0 : minShake < -5 && maxShake > 10
            check("the game view kicks, reverses and settles without moving the window",
                  shook && c.panel.frame == frame && CATransform3DIsIdentity(c.playfield.sublayerTransform),
                  String(format: "horizontal range %.1f to %.1f pt", minShake, maxShake))
            print("— scrolled")
            check("scrolling turns the hand", abs(w.handAngle) > 1.0, String(format: "hand angle %.2f rad", w.handAngle))
            check("ken turns with it", abs(w.ken.angle - w.handAngle) < 0.08, String(format: "ken angle %.2f rad", w.ken.angle))
            let span = (w.ballStringAnchor - w.kenStringAnchor).length
            print(String(format: "      ball is %.0f mm from the string hole (string is %.0f mm)", span * 1000, w.stringLength * 1000))
            print("— A and D")
            key("a")
        }
        at(0.7) { [self] in
            check("A turns 90° counter-clockwise", abs(w.handAngle) < 0.03 && abs(w.ken.angle) < 0.08,
                  String(format: "hand %.2f rad, ken %.2f rad", w.handAngle, w.ken.angle))
            key("d")
            key("D", shift: true)
        }
        at(0.9) { [self] in
            check("D and Shift-D turn 135° clockwise", abs(w.handAngle + 3 * Double.pi / 4) < 0.03 && abs(w.ken.angle + 3 * Double.pi / 4) < 0.08,
                  String(format: "hand %.2f rad, ken %.2f rad", w.handAngle, w.ken.angle))
            key("a", command: true)
            key("z")
        }
        at(0.3) { [self] in
            check("other keys and ⌘-shortcuts are ignored", abs(w.handAngle + 3 * Double.pi / 4) < 0.03)
            key(" ")
            key("w")
            key("r")
            key("w", up: true)
            let seat = w.kenDesignPoint(0, KenDesign.tipY - BallDesign.bottomY)
            check("R resets in hand and cancels charge and spin", c.holding && w.grabbed == .ken
                  && !w.flippingKen && w.popProgress == nil && c.popCharge == nil && !w.manualDepth
                  && w.ken.angle == 0 && (w.ballCenter - seat).length < 0.001)
            key("c")
            check("C leaves the handle grip unchanged", w.trickGrip == .handle && w.grabbed == .ken
                  && w.popProgress == nil)
            print("— yank spike")
            key("s")
            check("S alone leaves the ball seated", !w.yanking && !w.yankQueued && w.popProgress == nil)
            key("w")
            key("w", up: true)
            key("y")
            check("Y has no effect during a pop", !w.yanking && !w.yankQueued && w.popProgress != nil)
        }
        at(0.32) { [self] in
            key("s")
            check("W then S yanks the airborne ball", w.yanking && !w.cushioned && w.popProgress == nil)
        }
        at(0.65) { [self] in
            let seat = w.kenDesignPoint(0, KenDesign.tipY - BallDesign.bottomY)
            check("the midair yank lands on the spike", !w.yanking && (w.ballCenter - seat).length < 0.003)
            key("w")
            key("s")
            key("w", up: true)
            check("S while charging releases W and queues a single yank", c.popCharge == nil && w.yankQueued)
            key("r")
            key("q")
        }
        at(0.35) { [self] in
            let seat = w.kenDesignPoint(0, KenDesign.tipY - BallDesign.bottomY)
            check("Q flips the seated kendama into ball grip", w.grabbed == .ball && cos(w.ken.angle) < -0.99
                  && (w.ballCenter - seat).length < 0.003 && !w.juggling)
            key("c")
            check("C leaves the ball grip unchanged", w.trickGrip == .ball && w.grabbed == .ball)
            check("reset hides the combo and a seated grip change earns no move", combo?.isHidden == true)
            key("q")
        }
        at(0.35) { [self] in
            let seat = w.kenDesignPoint(0, KenDesign.tipY - BallDesign.bottomY)
            check("Q flips back onto the handle", w.grabbed == .ken && cos(w.ken.angle) > 0.99
                  && (w.ballCenter - seat).length < 0.003)
            key("q")
            key("w")
            key("e")
            key("w", up: true)
        }
        at(0.45) { [self] in
            check("quick Q W E launches airplane from the grip turn", w.aimingAirplane && c.popCharge == nil
                  && w.grabbed == .ball && w.kenOrigin.y > w.ballCenter.y + 0.10)
        }
        at(0.80) { [self] in
            let seat = w.kenDesignPoint(0, KenDesign.tipY - BallDesign.bottomY)
            check("airplane ends with the inverted spike seated in hand", w.grabbed == .ball
                  && cos(w.ken.angle) < -0.99 && (w.ballCenter - seat).length < 0.003 && w.lastLanding != nil)
            key("r")
            key("q")
            key("w")
            key("a")
            key("w", up: true)
            check("Q W A queues a lunar and releases the charge", w.queuedLanding == .lunar && c.popCharge == nil)
        }
        at(1.2) { [self] in
            let seat = w.kenDesignPoint(KenDesign.bigCupCenterX + KenDesign.cupRadius - BallDesign.radius, 0)
            check("A balances the big cup on the ball", w.comboText == "Lunar" && w.grabbed == .ball
                  && (w.ballCenter - seat).length < 0.003)
            key("w")
            key("w", up: true)
            key("d")
            check("D selects the small cup on the next pop", w.landingOption == .smallCupLunar)
            key("d")
            check("a second D turns to airplane", w.aimingAirplane)
            key("a")
            check("A backs up one turn", w.landingOption == .smallCupLunar)
            key("a")
            check("A returns to lighthouse", w.landingOption == nil)
            key("r")
            key("w")
            key("e")
            key("w", up: true)
            check("W + E launches Bird on the upright ken", c.popCharge == nil && w.aimingBird)
            key("a")
            check("A picks the left rim", w.landingOption == .leftBird)
            key("d")
            check("D changes to the right rim", w.landingOption == .rightBird)
            key("e")
            check("a second E restores spike", !w.aimingAtRim)
            key("e")
            key("a")
        }
        at(1.1) { [self] in
            let rim = w.kenDesignPoint(-34, 45)
            check("Bird holds between the cup and upright spike without X", w.aimingBird && !w.cushioned
                  && cos(w.ken.angle) > 0.99 && w.popProgress == nil && (w.ballCenter - rim).length < 0.003)
            key("r")
            key("d")
            key("d")
            key("w")
            key("e")
            check("bottom cup ignores E without spending the charge", c.popCharge != nil && w.popProgress == nil)
            key("w", up: true)
            key("e")
            check("bottom cup has no alternate midair", !w.canSelectLanding && w.landingOption == nil)
            key("r")
            key("w")
            key("w", up: true)
            key("a")
            key("e")
            check("turning before E selects the handle stall", w.landingOption == .stall)
            key("e")
            check("a second E restores the cup", w.landingOption == nil)
            key("e")
        }
        at(1.1) { [self] in
            let rim = w.kenDesignPoint(41, KenDesign.baseY)
            check("a stall lands and holds without X", w.landingOption == .stall && !w.cushioned
                  && w.lastLanding != nil && w.popProgress == nil && (w.ballCenter - rim).length < 0.003)
            key("r")
            print("— midair grip swaps")
            key("w")
            key("w", up: true)
            key("q")
            check("an early Q queues a swap", w.swapQueued && w.grabbed == .ken)
            key("e")
            check("E after Q selects the incoming grip's landing", w.alternateQueued && !w.aimingAtRim)
            key("e")
            check("E cancels the queued landing without losing Q", !w.alternateQueued && w.swapQueued)
        }
        at(0.34) { [self] in
            check("the ken stays in hand through the rise", w.swapQueued && w.grabbed == .ken)
        }
        at(0.22) { [self] in
            check("Q catches the falling ball and tosses the ken", w.juggling && w.grabbed == .ball && c.holding && w.ball.vel.y < 0)
            key(" ")
        }
        at(0.055) { [self] in
            key("q")
            check("a second Q waits for the flip", w.flippingKen && w.swapQueued)
        }
        at(0.435) { [self] in
            check("the handle is caught on the way down after the flip", w.juggling && w.grabbed == .ken && !w.swapQueued)
        }
        at(0.92) { [self] in
            let seat = w.kenDesignPoint(0, KenDesign.tipY - BallDesign.bottomY)
            check("the juggle lands on the spike", !w.juggling && (w.ballCenter - seat).length < 0.003)
            key("r")
            key("w")
            send(.leftMouseUp, at: lifted)
            key("w", up: true)
            check("dropping the toy cancels charge", c.popCharge == nil && w.popProgress == nil)
            check("mouse-up lets go", !c.holding && w.grabbed == nil)
            check("and gives the keyboard back", !c.keyCatcher.isVisible && !c.keyCatcher.isKeyWindow && NSApp.keyWindow == nil)
            key("a")
            check("keys do nothing when not holding", w.grabbed == nil)
            c.pointerOverride = away
        }
        at(14.0) { [self] in  // a dropped string can take ten seconds to stop sliding
            print("— dropped")
            check("fell to the floor and went back to sleep", w.isSleeping && c.isIdle,
                  String(format: "ken %.0f mm, ball %.0f mm above the floor", (w.ken.pos.y - w.floorY) * 1000, (w.ballCenter.y - w.floorY) * 1000))
            check("click-through again", c.panel.ignoresMouseEvents)
            grip = screenPoint(c.projectedBall)
            c.pointerOverride = grip
        }
        at(0.4) { [self] in
            print("— quick click on the ball")
            send(.leftMouseDown, at: grip)
        }
        at(0.06) { [self] in
            send(.leftMouseUp, at: grip)
            check("a click keeps hold with the button up", c.holding && w.grabbed == .ball)
            lifted = CGPoint(x: grip.x, y: grip.y + 300)
        }
        at(0.1) { [self] in glide(to: lifted, duration: 0.5, dragging: false) }
        at(2.2) { [self] in
            let target = c.panel.convertPoint(fromScreen: lifted)
            let b = c.projectedBall
            let err = hypot(b.x / c.metresPerPoint - target.x, b.y / c.metresPerPoint - target.y)
            check("ball follows the bare pointer", err < 4, String(format: "%.1f pt from the pointer", err))
            check("ken dangles from the string", w.ken.pos.y < w.ballCenter.y && w.tetherOverstretch < 0.001)
            depthStart = w.time
            key("s", shift: true)
            check("Shift-S moves the grip closer", w.manualDepth && abs(w.handDepth - 0.045) < 1e-6)
        }
        at(0.35) { [self] in
            check("the held ball follows in depth", w.ball.z > 0.03, String(format: "%.1f mm over %.3f s", w.ball.z * 1000, w.time - depthStart))
            key("w", shift: true)
            key("w", up: true)
            check("Shift-W moves the grip back without popping", abs(w.handDepth) < 1e-6 && w.popProgress == nil)
            send(.leftMouseDown, at: lifted)
            send(.leftMouseUp, at: lifted)
            check("second click lets go", !c.holding && w.grabbed == nil)
            c.pointerOverride = away
        }
        at(1.0) { [self] in
            c.standUp()
        }
        at(2.5) { [self] in
            print("— stand it up")
            let p = (w.ken.localPoint(w.ballCenter) - w.kenGeo.designOrigin) * 1000
            check("back on its base with the ball spiked", abs(w.ken.angle) < 0.02 && abs(p.y - 44) < 1.5 && w.isSleeping)

            print("— physics knobs")
            c.setKnob("world.gravity", 3.7, persist: false)
            c.setKnob("string.length", 30, persist: false)
            c.setKnob("ball.weight", 120, persist: false)
            c.setKnob("string.damping", 100, persist: false)
            check("sliders reach the simulation",
                  abs(w.gravity.y + 3.7) < 1e-9 && abs(w.stringLength - 0.30) < 1e-9 && abs(w.ball.mass - 0.120) < 1e-9
                      && abs(w.rope.bendDamping - 300) < 1e-9 && !w.isSleeping,
                  String(format: "g %.1f, string %.0f cm, ball %.0f g", -w.gravity.y, w.stringLength * 100, w.ball.mass * 1000))
            c.setKnob("string.length", 999, persist: false)
            check("values are clamped to the slider's range", abs(w.stringLength - 0.60) < 1e-9)
            c.resetKnobs(persist: false)
            check("reset restores the defaults", abs(w.gravity.y + KendamaWorld.defaultGravity) < 1e-9 && abs(w.stringLength - 0.40) < 1e-9 && abs(w.ball.mass - 0.072) < 1e-9)
            print(failures == 0 ? "\nSelf-test passed." : "\n\(failures) self-test check(s) FAILED.")
            exit(failures == 0 ? 0 : 1)
        }
        runNext()
    }
}
