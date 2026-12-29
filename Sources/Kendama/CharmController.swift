import AppKit
import KendamaCore
import QuartzCore

/// A borderless, transparent, click-through panel covering one display.
final class CharmPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// The overlay never takes keyboard focus, so it cannot hear keys. While the
/// toy is in your hand this invisible one-point window holds the focus
/// instead (without bringing the app forward), and gives it back the moment
/// you let go.
final class KeyCatcher: NSPanel {
    weak var controller: CharmController?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func keyDown(with event: NSEvent) {
        // Swallow everything while holding, so stray typing does not beep.
        guard !event.isARepeat,
              event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return }
        // During the self-test only its own (marked) key events count.
        if let only = controller?.onlyEventNumber, Int(event.timestamp) != only { return }
        guard let key = event.charactersIgnoringModifiers?.lowercased() else { return }
        controller?.playKey(key, shift: event.modifierFlags.contains(.shift))
    }

    override func keyUp(with event: NSEvent) {
        if let only = controller?.onlyEventNumber, Int(event.timestamp) != only { return }
        // Shift can change between the press and release.
        if event.charactersIgnoringModifiers?.lowercased() == "w" { controller?.releasePop() }
    }

    override func resignKey() {
        controller?.cancelCharge()
        super.resignKey()
    }
}

final class CharmView: NSView {
    weak var controller: CharmController?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { controller?.mouseDown(event) }
    override func mouseDragged(with event: NSEvent) { controller?.mouseDragged(event) }
    override func mouseUp(with event: NSEvent) { controller?.mouseUp(event) }
    override func rightMouseDown(with event: NSEvent) { controller?.rightMouseDown(event) }
    override func scrollWheel(with event: NSEvent) { controller?.scroll(event) }
    override func cursorUpdate(with event: NSEvent) { controller?.updateCursor() }
}

struct Settings {
    static let sizes: [(name: String, scale: CGFloat)] = [("Small", 0.75), ("Medium", 1.0), ("Large", 1.35)]

    var skin: Int
    var crowdStyle: CrowdStyle
    var trailColor: TrailColor
    var size: Int
    var sound: Bool
    var floatOnTop: Bool

    init(defaults d: UserDefaults = .standard) {
        d.register(defaults: ["size": 1, "sound": true, "floatOnTop": true])
        skin = Skin.index(named: d.string(forKey: "skin"), legacy: d.object(forKey: "ballStyle") as? Int)
        crowdStyle = CrowdStyle(rawValue: d.integer(forKey: "crowdStyle")) ?? .dots
        trailColor = TrailColor(d.object(forKey: "trailColor") as? Int ?? TrailColor.white.rgb)
        size = min(max(d.integer(forKey: "size"), 0), Settings.sizes.count - 1)
        sound = d.bool(forKey: "sound")
        floatOnTop = d.bool(forKey: "floatOnTop")
    }

    func save(to d: UserDefaults = .standard) {
        d.set(Skin.all[skin].name, forKey: "skin")
        d.removeObject(forKey: "ballStyle")
        d.set(crowdStyle.rawValue, forKey: "crowdStyle")
        d.set(trailColor.rgb, forKey: "trailColor")
        d.set(size, forKey: "size")
        d.set(sound, forKey: "sound")
        d.set(floatOnTop, forKey: "floatOnTop")
    }
}

/// Owns the window, the simulation and the frame loop, and turns mouse input
/// into a hand.
final class CharmController: NSObject {
    private(set) var settings: Settings
    let world: KendamaWorld
    private let scene: CharmScene
    var playfield: CALayer { scene.root }
    let panel: CharmPanel
    let view: CharmView
    let keyCatcher: KeyCatcher
    private let sound = SoundEngine()
    private let meter = TrickMeter()
    private let tutorialCard = TutorialCard()
    private(set) var tutorial: Tutorial?
    private var trackingMenu: NSMenu?
    var menuProvider: (() -> NSMenu)?

    private var link: CADisplayLink?
    private var idleTimer: Timer?
    private var monitors: [Any] = []
    private var lastTarget = 0.0
    private var knobValues: [String: Double] = [:]
    private var timeScale = 1.0
    private var scrollGain = 1.0
    private var screen: NSScreen

    // Hand state.
    private(set) var holding = false
    private var chargeStart: CFTimeInterval?
    // Use wall time so slow-motion play doesn't slow down the keyboard.
    var popCharge: Double? {
        chargeStart.map { KendamaWorld.popCharge(heldFor: CACurrentMediaTime() - $0) }
    }
    private var sticky = false
    private var dragged = false
    private var downTime = 0.0
    private var downPoint = CGPoint.zero
    private var orbitPoint: CGPoint?
    private var gripOffset = Vec2.zero
    private var hovering = false
    private var overTutorialExit = false

    private var scale: CGFloat { Settings.sizes[settings.size].scale }
    var metresPerPoint: Double { 1 / (1000 * Double(scale)) }
    /// Stands in for the real pointer (used by the self-test).
    var pointerOverride: CGPoint?
    var isIdle: Bool { idleTimer != nil }
    var projectedBall: Vec2 { scene.projectedBall(in: world) }
    /// When set, mouse events with any other event number are ignored, so
    /// real clicks cannot disturb the self-test.
    var onlyEventNumber: Int?
    var beforeTick: ((Double) -> Void)?
    /// Off during the self-test, so it never takes typing away from you.
    var takesKeyboard = true
    private var pointer: CGPoint { pointerOverride ?? NSEvent.mouseLocation }

    override init() {
        let saved = Settings()
        settings = saved
        let screen = CharmController.screenUnderMouse()
        self.screen = screen
        panel = CharmPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                           backing: .buffered, defer: false)
        view = CharmView(frame: CGRect(origin: .zero, size: screen.frame.size))
        keyCatcher = KeyCatcher(contentRect: CGRect(origin: screen.frame.origin, size: CGSize(width: 1, height: 1)),
                                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let world = KendamaWorld(minX: 0, maxX: 1, floorY: 0)
        world.cupPhysics = Skin.all[saved.skin].cupPhysics
        self.world = world
        scene = CharmScene(scale: Settings.sizes[saved.size].scale, contentsScale: screen.backingScaleFactor,
                           style: Skin.all[saved.skin])
        meter.crowd.style = saved.crowdStyle
        scene.trailColor = saved.trailColor
        super.init()

        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovable = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        applyLevel()

        keyCatcher.controller = self
        keyCatcher.isOpaque = false
        keyCatcher.backgroundColor = .clear
        keyCatcher.hasShadow = false
        keyCatcher.ignoresMouseEvents = true
        keyCatcher.hidesOnDeactivate = false
        keyCatcher.isReleasedWhenClosed = false
        keyCatcher.level = .floating
        keyCatcher.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]

        view.controller = self
        scene.root.insertSublayer(meter.crowd.layer, at: 0)
        scene.root.addSublayer(meter)
        scene.root.addSublayer(meter.comboLabel)
        scene.root.addSublayer(tutorialCard.ring)
        scene.root.addSublayer(tutorialCard)
        view.layer = scene.root
        view.wantsLayer = true
        view.addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .cursorUpdate, .mouseMoved],
                                            owner: view, userInfo: nil))
        panel.contentView = view

        sound.load(scene.style.material)
        sound.enabled = settings.sound
        loadKnobs()
        fitToScreen()
        world.resetStanding(x: world.maxX - max(0.13, 170 * metresPerPoint))
        scene.sync(world, dt: 0)
        panel.orderFrontRegardless()

        let l = view.displayLink(target: self, selector: #selector(tick(_:)))
        l.add(to: .main, forMode: .common)
        link = l

        // The window is click-through except right over the toy, so hovering
        // has to be noticed without receiving events: watch the pointer.
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: { [weak self] _ in self?.updateHover() }) {
            monitors.append(m)
        }
        if let m = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved], handler: { [weak self] e in self?.updateHover(); return e }) {
            monitors.append(m)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    private static func screenUnderMouse() -> NSScreen {
        let p = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(p, $0.frame, false) } ?? NSScreen.main ?? NSScreen.screens[0]
    }

    // MARK: Geometry

    /// The room is the display: floor at the top of the Dock, walls at the sides.
    private func fitToScreen() {
        let frame = screen.frame
        panel.setFrame(frame, display: true)
        view.frame = CGRect(origin: .zero, size: frame.size)
        scene.root.frame = view.bounds
        updateRoom()
        world.wake()
    }

    /// Re-reads the usable area (the Dock can move, resize or hide at any time).
    private func updateRoom() {
        let frame = screen.frame, visible = screen.visibleFrame
        let mpp = metresPerPoint
        world.minX = Double(visible.minX - frame.minX) * mpp
        world.maxX = Double(visible.maxX - frame.minX) * mpp
        world.floorY = Double(visible.minY - frame.minY) * mpp
    }

    @objc private func screensChanged() {
        trackingMenu?.cancelTracking()
        if !NSScreen.screens.contains(screen) { screen = NSScreen.main ?? NSScreen.screens[0] }
        scene.scale = scale
        scene.contentsScale = screen.backingScaleFactor
        fitToScreen()
        let b = world.ballCenter, k = world.ken.pos
        let lost = { (p: Vec2) in p.x < self.world.minX || p.x > self.world.maxX || p.y < self.world.floorY - 0.01 }
        if lost(b) || lost(k) { world.resetStanding(x: world.maxX - max(0.13, 170 * metresPerPoint)) }
        wake()
    }

    private func applyLevel() {
        if settings.floatOnTop {
            panel.level = .floating
        } else {
            // Just above the desktop icons, below every ordinary window.
            panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        }
    }

    private func mouseWorld() -> Vec2 {
        let p = panel.convertPoint(fromScreen: pointer)
        return Vec2(Double(p.x) * metresPerPoint, Double(p.y) * metresPerPoint)
    }

    // MARK: Frame loop

    @objc private func tick(_ link: CADisplayLink) {
        guard trackingMenu == nil else { return }
        // Step to the moment this frame will be on screen. Using the display's
        // own timestamps (not the time the callback happened to run) keeps
        // motion even from frame to frame.
        let frame = link.targetTimestamp - link.timestamp
        var dt = lastTarget > 0 ? link.targetTimestamp - lastTarget : frame
        lastTarget = link.targetTimestamp
        if dt <= 0 || dt > 0.05 { dt = min(max(frame, 1.0 / 240), 0.05) }
        beforeTick?(dt)
        let mouse = mouseWorld()
        updateHover(mouse)

        let previousGrip = world.grabbed
        let practicing = tutorial != nil && world.popProgress != nil
        let speed = practicing ? min(timeScale, 0.35) : timeScale
        world.advance(dt: dt * speed, hand: mouse + gripOffset)
        if tutorial?.update(world, hand: mouse, now: link.targetTimestamp) == true {
            resetInHand()
        }
        if tutorial?.finished == true { endTutorial() }
        // A buffered Q can complete between keyboard events.
        if world.juggling && world.grabbed != previousGrip {
            scene.ballGripOffset = world.grabbed == .ball ? .zero : nil
        }
        scene.sync(world, dt: dt)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let visible = panel.convertFromScreen(screen.visibleFrame)
        meter.sync(world, charge: popCharge, pointer: mouse, scale: scale,
                   contentsScale: screen.backingScaleFactor, screen: visible, now: link.targetTimestamp, tutorial: tutorial)
        if let tutorial {
            tutorialCard.sync(tutorial, world: world, hand: mouse, charge: popCharge,
                              toy: scene.kenCenter, meter: meter, scale: scale,
                              screen: visible, contentsScale: screen.backingScaleFactor, now: link.targetTimestamp)
        }
        CATransaction.commit()

        for e in world.drainImpacts() {
            let pan = (e.position.x - world.minX) / max(0.01, world.maxX - world.minX) * 2 - 1
            sound.play(e.kind, speed: e.speed, pan: pan, isLanding: e.isLanding)
        }
        // A toss that was not caught: the hand is empty, so stop holding.
        if holding && world.grabbed == nil && !world.tossInFlight { release() }
        if world.isSleeping && !holding && !meter.crowd.isExiting { goIdle() }
    }

    /// At rest the toy costs nothing: the display link stops and a slow timer
    /// only keeps an eye on whether the pointer is over it.
    private func goIdle() {
        guard idleTimer == nil else { return }
        link?.isPaused = true
        let t = Timer(timeInterval: 1.0 / 12, repeats: true) { [weak self] _ in self?.updateHover() }
        RunLoop.main.add(t, forMode: .common)
        idleTimer = t
    }

    func wake() {
        updateRoom()
        world.wake()
        idleTimer?.invalidate()
        idleTimer = nil
        if link?.isPaused == true {
            lastTarget = 0
            link?.isPaused = false
        }
    }

    // MARK: Pointer

    private func updateHover(_ mouse: Vec2? = nil) {
        guard trackingMenu == nil else { return }
        let overExit = tutorial != nil && !holding && tutorialCard.overExit(panel.convertPoint(fromScreen: pointer))
        let over = holding || orbitPoint != nil || overExit || scene.hitTest(mouse ?? mouseWorld(), in: world) != nil
        if panel.ignoresMouseEvents == over { panel.ignoresMouseEvents = !over }
        if over != hovering || overExit != overTutorialExit {
            overTutorialExit = overExit
            hovering = over
            updateCursor()
        }
    }

    func updateCursor() {
        if holding || orbitPoint != nil {
            NSCursor.closedHand.set()
        } else if overTutorialExit {
            NSCursor.pointingHand.set()
        } else if hovering {
            NSCursor.openHand.set()
        } else {
            NSCursor.arrow.set()
        }
    }

    private func release() {
        cancelCharge()
        holding = false
        sticky = false
        gripOffset = .zero
        scene.ballGripOffset = nil
        tutorial?.released()
        world.endGrab()
        keyCatcher.orderOut(nil)  // hands the keyboard back to whatever app you were in
        updateHover()
        updateCursor()
    }

    func mouseDown(_ event: NSEvent) {
        if let only = onlyEventNumber, event.eventNumber != only { return }
        if holding {
            // Carrying it with the button up: this click puts it down.
            if sticky { release() }
            return
        }
        let p = event.locationInWindow
        if tutorial != nil && tutorialCard.overExit(p) {
            endTutorial()
            return
        }
        let m = Vec2(Double(p.x) * metresPerPoint, Double(p.y) * metresPerPoint)
        guard let id = scene.hitTest(m, in: world) else { return }
        if event.modifierFlags.contains(.option) {
            orbitPoint = p
            updateCursor()
            return
        }
        wake()
        if id == .ball {
            gripOffset = world.ballCenter - projectedBall
            scene.ballGripOffset = gripOffset
        }
        world.beginGrab(id, at: m + gripOffset)
        tutorial?.input(.pickUp, now: CACurrentMediaTime())
        if takesKeyboard {
            keyCatcher.setFrameOrigin(panel.frame.origin)
            keyCatcher.makeKeyAndOrderFront(nil)
        }
        holding = true
        sticky = false
        dragged = false
        downTime = CACurrentMediaTime()
        downPoint = p
        updateCursor()
    }

    func mouseDragged(_ event: NSEvent) {
        if let only = onlyEventNumber, event.eventNumber != only { return }
        let p = event.locationInWindow
        if let previous = orbitPoint {
            scene.yaw += Float(p.x - previous.x) * 0.013
            scene.pitch = max(-1.55, min(1.55, scene.pitch - Float(p.y - previous.y) * 0.013))
            orbitPoint = p
            scene.sync(world, dt: 0)
            return
        }
        if hypot(p.x - downPoint.x, p.y - downPoint.y) > 4 { dragged = true }
    }

    func mouseUp(_ event: NSEvent) {
        if let only = onlyEventNumber, event.eventNumber != only { return }
        if orbitPoint != nil {
            orbitPoint = nil
            updateHover()
            updateCursor()
            return
        }
        guard holding, !sticky else { return }
        if !dragged && CACurrentMediaTime() - downTime < 0.3 {
            // A quick click picks it up and keeps hold, leaving the fingers
            // free to scroll; click again to let go.
            sticky = true
        } else {
            release()
        }
    }

    func rightMouseDown(_ event: NSEvent) {
        if holding { release() }
        guard let menu = menuProvider?() else { return }
        let ken = scene.kenCenter
        let ball = CGPoint(x: projectedBall.x / metresPerPoint, y: projectedBall.y / metresPerPoint)
        let separated = hypot(ken.x - ball.x, ken.y - ball.y) > 120 * scale
        let p = event.locationInWindow
        let nearBall = hypot(p.x - ball.x, p.y - ball.y) < hypot(p.x - ken.x, p.y - ken.y)
        let anchor = panel.convertPoint(toScreen: separated && nearBall ? ball : ken)
        // Keep the toy still while AppKit tracks the menu. Stand Up uses
        // the original position even after the pointer moves onto the item.
        menu.item(withTitle: "Stand It Up Here")?.representedObject = anchor
        trackingMenu = menu
        NSCursor.arrow.set()
        NSMenu.popUpContextMenu(menu, with: event, for: view)
        trackingMenu = nil
        lastTarget = 0
        updateHover()
        updateCursor()
    }

    func cancelCharge() {
        chargeStart = nil
    }

    func releasePop() {
        guard holding, let charge = popCharge else { return }
        cancelCharge()
        world.pop(charge: charge)
        tutorial?.input(.pop, now: CACurrentMediaTime())
    }

    private func resetInHand() {
        cancelCharge()
        gripOffset = .zero
        scene.resetGrip()
        world.resetInHand(at: mouseWorld())
        wake()
    }

    func playKey(_ key: String, shift: Bool) {
        guard holding else { return }
        switch key {
        case "\u{1b}" where tutorial != nil: endTutorial()
        case "\r" where tutorial != nil:
            tutorial?.next()
            if tutorial?.finished == true { endTutorial() }
            else { resetInHand() }
        case "a", "d":
            let direction = key == "a" ? 1 : -1
            if shift {
                world.turnHandNotch(direction)
            } else {
                if chargeStart != nil && world.popProgress == nil && world.grabbed == .ball { releasePop() }
                world.turnQuarter(direction)
                tutorial?.input(key == "a" ? .left : .right, now: CACurrentMediaTime())
            }
        case "r":
            resetInHand()
            tutorial?.reset()
            tutorial?.input(.reset, now: CACurrentMediaTime())
        case "w" where shift: world.moveInDepth(by: -0.045)
        case "s" where shift: world.moveInDepth(by: 0.045)
        case "w" where !world.yanking:
            if chargeStart == nil { chargeStart = CACurrentMediaTime() }
        case "s":
            if chargeStart != nil && world.trickGrip == .handle && world.popProgress == nil { releasePop() }
            if world.yank() { tutorial?.input(.yank, now: CACurrentMediaTime()) }
        case "x": world.cushion()
        case " ":
            world.flipKen(direction: shift ? -1 : 1)
            tutorial?.input(shift ? .reverse : .flip, now: CACurrentMediaTime())
        case "e":
            if chargeStart != nil && world.popProgress == nil && world.canLaunchAlternate { releasePop() }
            world.toggleLanding()
            if world.aimingBird { tutorial?.input(.alternate, now: CACurrentMediaTime()) }
        case "f": world.strike()
        case "q":
            guard world.changeGrip(.ball) else { return }
            tutorial?.input(.swap, now: CACurrentMediaTime())
            // A keyboard transfer centres the new grip on the pointer.
            gripOffset = .zero
            scene.ballGripOffset = world.grabbed == .ball ? .zero : nil
        default: break
        }
    }

    /// Scrolling turns the wrist.
    func scroll(_ event: NSEvent, fromSelfTest: Bool = false) {
        guard holding else { return }
        if onlyEventNumber != nil && !fromSelfTest { return }  // ignore real scrolling during the self-test
        let raw = Double(event.scrollingDeltaY - event.scrollingDeltaX)
        if event.modifierFlags.contains(.shift) {
            world.moveInDepth(by: raw * (event.hasPreciseScrollingDeltas ? 0.0005 : 0.005))
            return
        }
        let delta = event.hasPreciseScrollingDeltas ? raw * 0.011 : max(-0.5, min(0.5, raw * 0.13))
        world.rotateHand(by: delta * scrollGain)
    }

    // MARK: Menu actions

    func startTutorial() {
        if holding { release() }
        tutorial = Tutorial()
        applySkin()
        standUp(at: panel.convertPoint(toScreen: scene.kenCenter))
    }

    func endTutorial() {
        tutorial = nil
        tutorialCard.isHidden = true
        tutorialCard.ring.isHidden = true
        applySkin()
        updateHover()
    }

    func standUp(at anchor: CGPoint? = nil) {
        if holding { release() }
        let s = anchor == nil ? CharmController.screenUnderMouse() : screen
        if s != screen {
            screen = s
            scene.scale = scale
            scene.contentsScale = screen.backingScaleFactor
            fitToScreen()
        }
        let x = Double(panel.convertPoint(fromScreen: anchor ?? pointer).x) * metresPerPoint
        world.resetStanding(x: clamp(x, world.minX + 0.08, world.maxX - 0.08))
        wake()
    }

    func setSkin(_ i: Int, persist: Bool = true) {
        settings.skin = i
        if persist { settings.save() }
        applySkin()
    }

    private func applySkin() {
        // Box-shaped pieces lack a real spike and cups. Practise with the
        // wooden toy without overwriting the player's choice in Settings.
        let selected = Skin.all[settings.skin]
        let box = selected.material == .remote || selected.material == .macbook
        let style = tutorial != nil && box ? Skin.all[Skin.defaultIndex] : selected
        guard style.material != scene.style.material else { return }
        scene.style = style
        sound.load(scene.style.material)
        world.cupPhysics = scene.style.cupPhysics
        scene.scale = scale
        scene.contentsScale = screen.backingScaleFactor
        scene.sync(world, dt: 0)
    }

    func setCrowdStyle(_ style: CrowdStyle) {
        guard style != settings.crowdStyle else { return }
        settings.crowdStyle = style
        settings.save()
        meter.crowd.style = style
    }

    func setTrailColor(_ color: TrailColor) {
        guard color != settings.trailColor else { return }
        settings.trailColor = color
        settings.save()
        scene.trailColor = color
        scene.sync(world, dt: 0)
    }

    func setSize(_ i: Int) {
        guard i != settings.size else { return }
        if holding { release() }
        settings.size = i
        settings.save()
        scene.scale = scale
        scene.contentsScale = screen.backingScaleFactor
        fitToScreen()
        world.resetStanding(x: world.maxX - max(0.13, 170 * metresPerPoint))
        wake()
    }

    // MARK: Physics knobs

    func knob(_ key: String) -> Double { knobValues[key] ?? Knobs.byKey[key]?.fallback ?? 0 }

    /// Changes one physics setting, live.
    func setKnob(_ key: String, _ value: Double, persist: Bool = true) {
        guard let k = Knobs.byKey[key] else { return }
        let v = min(max(value, k.range.lowerBound), k.range.upperBound)
        knobValues[key] = v
        if persist { UserDefaults.standard.set(v, forKey: "physics." + key) }
        applyKnob(key, v)
        wake()
    }

    func resetKnobs(persist: Bool = true) {
        for k in Knobs.all {
            if persist { UserDefaults.standard.removeObject(forKey: "physics." + k.key) }
            knobValues[k.key] = k.fallback
            applyKnob(k.key, k.fallback)
        }
        wake()
    }

    private func loadKnobs() {
        for k in Knobs.all {
            let saved = UserDefaults.standard.object(forKey: "physics." + k.key) as? Double
            let v = min(max(saved ?? k.fallback, k.range.lowerBound), k.range.upperBound)
            knobValues[k.key] = v
            applyKnob(k.key, v)
        }
    }

    private func applyKnob(_ key: String, _ v: Double) {
        switch key {
        case "string.length":
            world.setStringLength(v / 100)
        case "string.stiffness":
            let x = v / 100
            world.tuneString {
                $0.bendStiffness = 200 * x * x
                $0.maxBend = min(max(1.25 - x, 0.3), 1.25)
            }
        case "string.damping":
            let x = v / 100
            world.tuneString { $0.bendDamping = 300 * x * x }
        case "string.drag":
            world.tuneString { $0.drag = v }
        case "string.give":
            world.stringHertz = 100 * pow(0.1, v / 100)
        case "hand.strength":
            world.armMaxAcceleration = v * 9.81
            world.armMaxSpeed = 1.2 + 0.9 * v
        case "ball.swing":
            world.swingDamping = v
        case "ball.spin":
            world.spinDamping[1] = v
        case "hand.grip":
            world.handHertz = v
        case "hand.wrist":
            world.handAngularHertz = v
        case "hand.smoothing":
            world.handSmoothing = v / 1000
        case "hand.scroll":
            scrollGain = v
        case "wood.bounce":
            world.ballKenRestitution = v
            world.ballGroundRestitution = min(0.95, v * 1.08)
            world.kenGroundRestitution = v * 0.62
        case "wood.friction":
            world.ballKenFriction = v
            world.groundFriction = v * 1.28
        case "wood.rolling":
            world.rollingResistance = v / 1000
        case "ball.weight":
            world.setBallMass(v / 1000)
        case "world.gravity":
            world.gravity = Vec2(0, -v)
        case "world.speed":
            timeScale = v / 100
        default:
            break
        }
    }

    func toggleSound() {
        settings.sound.toggle()
        settings.save()
        sound.enabled = settings.sound
    }
}
