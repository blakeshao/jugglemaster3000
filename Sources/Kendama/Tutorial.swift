import KendamaCore

/// Lessons use the player's live grip and the same scored moves as the combo burst.
final class Tutorial {
    enum Step: String, CaseIterable {
        case lift = "Pick it up", reset = "Reset", spike = "Spike", flip = "Ken Flip"
        case big = "Big Cup", small = "Small Cup", base = "Base Cup"
        case yank = "Yank Spike", bird = "Bird · 极意", lighthouse = "Lighthouse"
        case juggle = "Juggle"

        var keys: [Skill.Input] {
            switch self {
            case .lift: [.pickUp]
            case .reset: [.reset]
            case .spike: [.pop]
            case .flip: [.pop, .flip]
            case .big: [.pop, .right]
            case .small: [.pop, .left]
            case .base: [.pop, .right, .right]
            case .yank: [.pop, .yank]
            case .bird: [.pop, .alternate]
            case .lighthouse: [.swap, .pop]
            case .juggle: [.pop, .swap]
            }
        }

        var catchMoves: [Combo.Move] {
            switch self {
            case .spike: [.spike]
            case .flip: [.flip, .spike]
            case .big: [.bigCup]
            case .small: [.smallCup]
            case .base: [.baseCup]
            case .yank: [.yank]
            case .bird: [.bird]
            case .lighthouse: [.lighthouse]
            case .juggle: [.juggle, .lighthouse]
            default: []
            }
        }
    }

    private(set) var step = Step.lift
    private(set) var finished = false
    private(set) var needsReset = false
    private var launch: Vec2?
    private var lastFlight = 0.0
    private(set) var pressed = 0
    private var flashUntil = 0.0
    private var lastInput: Skill.Input?
    private var successUntil: Double?
    var landed: Bool { successUntil != nil }
    var number: Int { Step.allCases.firstIndex(of: step)! + 1 }

    // R centres the grip 60 mm below the cups. Turning rotates that offset
    // sideways, so the cursor must move by the same amount to stay lined up.
    var target: Vec2? {
        guard let launch, !landed, !needsReset, step == .big || step == .small else { return nil }
        let offset = KenDesign.gripY * 0.001
        return launch + Vec2(step == .big ? offset : -offset, 0)
    }

    func next() {
        if number < Step.allCases.count {
            step = Step.allCases[number]
        } else {
            finished = true
        }
        clearAttempt()
    }

    private func clearAttempt() {
        launch = nil
        pressed = 0
        lastInput = nil
        successUntil = nil
        needsReset = false
    }

    func reset() {
        if step == .reset || landed { next() }
        else { clearAttempt() }
    }

    func released() {
        if landed { next() }
        needsReset = !step.catchMoves.isEmpty
    }

    /// Return true when the next exercise needs a fresh, centred grip.
    func update(_ world: KendamaWorld, hand: Vec2, now: Double) -> Bool {
        guard world.grabbed != nil, !finished else { return false }
        if step == .lift && hand.y - world.floorY > 0.19 { next() }
        if let successUntil {
            guard now >= successUntil else { return false }
            next()
            return !finished
        }
        guard !needsReset, !step.catchMoves.isEmpty else { return false }
        if world.popProgress != nil || world.yanking {
            if launch == nil { launch = Vec2(world.ballCenter.x, hand.y) }
            lastFlight = world.time
        }
        guard launch != nil else { return false }
        // A strike or handoff alone isn't a catch. Allow a late landing
        // just beyond the end of the timing strip.
        if world.lastLanding?.seatAxis != nil,
           world.recentMoves.suffix(step.catchMoves.count).elementsEqual(step.catchMoves) {
            successUntil = now + 1.15
        } else if world.time - lastFlight > 0.20 {
            needsReset = true
        }
        return false
    }

    // Keep quick taps visible for a few frames. A key sequence is feedback
    // only. The physics score still decides whether the player landed it.
    func input(_ key: Skill.Input, now: Double) {
        let keys = step.keys
        if pressed < keys.count && keys[pressed] == key { pressed += 1 }
        lastInput = key
        flashUntil = now + 0.18
    }

    struct Prompt {
        let keys: [Skill.Input]
        let completed: Int
        let active: Int?
        let text: String
    }

    func prompt(_ world: KendamaWorld, charge: Double?, hand: Vec2, now: Double) -> Prompt {
        let flashing = now < flashUntil
        if world.grabbed == nil {
            return Prompt(keys: [.pickUp], completed: 0, active: nil,
                          text: step == .lift ? "Pick up the handle" : "Pick up the toy again")
        }
        if flashing && lastInput == .reset {
            return Prompt(keys: [.reset], completed: 1, active: 0, text: "Reset")
        }
        let wrongGrip = world.grabbed == .ball && step != .lighthouse
        let hanging = world.grabbed == .ken && world.ballCenter.y < world.kenOrigin.y
        if needsReset || (launch == nil && !step.catchMoves.isEmpty && (wrongGrip || hanging)) {
            return Prompt(keys: [.reset], completed: 0, active: nil, text: "Reset and try again")
        }
        let keys = step.keys
        let charging = charge != nil && pressed < keys.count && keys[pressed] == .pop
        let tapped = flashing && pressed > 0 && lastInput == keys[pressed - 1]
        let active = charging ? pressed : tapped ? pressed - 1 : nil
        let text: String
        if landed {
            text = step == .juggle ? "Tutorial complete!" : "Landed!"
        } else if charging {
            text = "Release to pop"
        } else if let target, pressed == keys.count, abs(hand.x - target.x) >= 0.012 {
            text = hand.x > target.x ? "Slide left to the ring" : "Slide right to the ring"
        } else if step == .lift {
            text = "Lift toward mid-screen"
        } else if pressed == keys.count {
            text = "Hold steady"
        } else {
            switch keys[pressed] {
            case .reset: text = "Reset the toy in your hand"
            case .pop: text = step == .lighthouse ? "Pop the handle" : "Tap to pop the ball"
            case .flip: text = "Flip the handle"
            case .right where step == .base: text = pressed == 1 ? "Turn twice" : "Turn once more"
            case .right: text = "Turn right"
            case .left: text = "Turn left"
            case .alternate: text = "Balance on the rim"
            case .yank: text = "Yank in purple"
            case .swap: text = step == .lighthouse ? "Switch to the ball" : "Swap in cyan"
            default: text = "Hold steady"
            }
        }
        return Prompt(keys: keys, completed: pressed, active: active, text: text)
    }
}
