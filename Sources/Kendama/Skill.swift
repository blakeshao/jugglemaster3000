import Foundation
import KendamaCore

/// Each cue drives both the displayed key sequence and the practice world.
/// Times are in 120 Hz steps, with a short lead-in before the first cue.
struct Skill: Identifiable {
    enum Input: String {
        case pop = "W", left = "A", right = "D", flip = "Space", reverse = "⇧ Space"
        case swap = "Q", yank = "S", alternate = "E", strike = "F", cushion = "X"
        case slideLeft = "Slide left", slideRight = "Slide right"
        case pickUp = "Click", drop = "Click again", hold = "Hold W", reset = "R"
        case orbit = "Option-drag", depth = "Shift-scroll", scroll = "Scroll"
    }
    let name: String
    let tip: String
    let cues: [(frame: Int, input: Input)]
    let landing: String
    var id: String { name }
    var start: Int { cues[0].frame - 42 }
    var end: Int { cues.last!.frame + 144 }

    /// Visible range above and below the starting grip, in millimetres.
    let view: ClosedRange<Double>

    init(_ name: String, _ tip: String, _ cues: [(Int, Input)],
         landing: String? = nil, view: ClosedRange<Double> = -200...390) {
        self.view = view
        self.name = name
        self.tip = tip
        self.cues = cues
        self.landing = landing ?? name
    }

    // The caption stays up through the whole gesture, including any follow-up
    // inputs needed for a catch. The same timeline drives the keys and simulation.
    static let basics: [(frame: Int, input: Input, caption: String?)] = [
        (0, .pickUp, "Click the handle once, then move the mouse to lift it."),
        (112, .hold, "Hold W to charge. Release it to pop the ball onto the spike."),
        (166, .pop, nil),
        (318, .pop, "Tap W, then press S at the peak to yank the ball onto the spike."),
        (360, .yank, nil),
        (486, .pop, "Tap W, then press Space to flip the handle under the ball."),
        (502, .flip, nil),
        (648, .pop, "Tap W, turn right with D and slide left to catch in the big cup."),
        (670, .right, nil), (680, .slideLeft, nil),
        (804, .reset, "Press R to put the ball back on the spike."),
        (888, .pop, "Tap W, turn left with A and slide right for the small cup."),
        (910, .left, nil), (920, .slideRight, nil),
        (1044, .reset, "Reset with R. Next, try catching on the base."),
        (1116, .pop, "Tap W and press D twice to turn the base cup up."),
        (1132, .right, nil), (1150, .right, nil),
        (1272, .reset, "Press R to return the ball to the spike."),
        (1344, .swap, "Press Q to switch from the handle to the ball."),
        (1464, .swap, "Press Q again to switch back."),
        (1584, .orbit, "Option-drag to look around the kendama."),
        (1704, .depth, "Shift-scroll to move the grip away from you and back."),
        (1824, .scroll, "Scroll to turn your wrist smoothly."),
        (1944, .reset, "Press R to reset the kendama in your hand."),
        (2028, .drop, "Click again to let go.")
    ]
    static let intro = Skill("Getting started", basics[0].caption!, basics.map { ($0.frame, $0.input) },
                             landing: "", view: -270...380)
    static let groups: [(title: String, skills: [Skill])] = [
        ("Catches", [
            Skill("Spike", "Tap W and keep the handle upright. Line up the tip with the hole as the ball falls.",
                  [(0, .pop)], view: -115...335),
            Skill("Big Cup", "Turn clockwise as the ball rises. Slide the handle left to bring the big cup under the ball.",
                  [(0, .pop), (22, .right), (32, .slideLeft)]),
            Skill("Small Cup", "Turn counterclockwise, then slide right. Keep the small cup level through the catch.",
                  [(0, .pop), (22, .left), (32, .slideRight)]),
            Skill("Base Cup", "Turn twice as the ball rises. Keep the bottom of the handle directly under the ball.",
                  [(0, .pop), (16, .right), (34, .right)]),
            Skill("Ball Strike", "Turn to the big cup and slide left. Tap F in orange to strike the ball, then follow the rebound and cushion in green.",
                  [(0, .pop), (22, .right), (32, .slideLeft), (49, .strike), (74, .cushion)], landing: "Ball Strike → Big Cup"),
            Skill("Yank Spike", "Keep the spike pointing up. Tap S in the purple window near the peak to pull the ball back onto the tip.",
                  [(0, .pop), (42, .yank)], view: -270...340)
        ]),
        ("Flips & stalls", [
            Skill("Ken Flip", "Spin the handle as soon as the ball clears the spike. Let it finish a full turn before the catch.",
                  [(0, .pop), (12, .flip)], landing: "Ken Flip → Spike", view: -115...335),
            Skill("Reverse Flip", "Hold Shift as you tap Space to reverse the spin. Keep your hand steady under the ball.",
                  [(0, .pop), (12, .reverse)], landing: "Reverse Ken Flip → Spike", view: -115...335),
            Skill("Double Flip", "Tap Space twice in quick succession to fit two complete spins into one pop.",
                  [(0, .pop), (12, .flip), (24, .flip)], landing: "Double Ken Flip → Spike", view: -115...335),
            Skill("Bird · 极意", "With the spike upright, tap E to balance the ball beside it. Choose the left rim with A or the right with D.",
                  [(0, .pop), (14, .alternate), (30, .left)], landing: "极意", view: -115...335),
            Skill("Handle Stall", "Turn a side cup up before tapping E. Keep still as the ball settles on the rim at the end of the handle.",
                  [(0, .pop), (22, .right), (43, .alternate)]),
            Skill("Downspike", "Turn the spike down. Tap F in the orange window to drive the tip into the ball and scoop it upright.",
                  [(0, .pop), (16, .right), (32, .right), (49, .strike)], view: -135...505)
        ]),
        ("Ball grip", [
            Skill("Lighthouse", "Switch to the ball with Q, then pop the handle. Tap X in the green window to cushion the base on the ball.",
                  [(-48, .swap), (0, .pop), (74, .cushion)]),
            Skill("Big Cap", "Hold the ball and pop the handle. Turn it left once to land the big cup on the ball.",
                  [(-48, .swap), (0, .pop), (22, .left)]),
            Skill("Small Cap", "Hold the ball and pop the handle. Turn it right once to land the small cup on the ball.",
                  [(-48, .swap), (0, .pop), (22, .right)]),
            Skill("Airplane", "Pop the handle from a ball grip. Tap E to turn the spike down into the hole.",
                  [(-48, .swap), (0, .pop), (22, .alternate)]),
            Skill("Ken Tap", "Tap F in orange to bounce the handle off the ball. Soften the second landing with X in green.",
                  [(-48, .swap), (0, .pop), (49, .strike), (74, .cushion)], landing: "Ken Tap → Lighthouse")
        ]),
        ("Juggling", [
            Skill("Juggle", "Tap Q in cyan as the ball falls to trade pieces. Keep the ball and soften the landing with X in green.",
                  [(0, .pop), (59, .swap), (133, .cushion)], landing: "Juggle → Lighthouse"),
            Skill("Double Juggle", "Swap to the ball on the first descent and back to the handle on the next. Finish on the spike.",
                  [(0, .pop), (59, .swap), (118, .swap), (192, .cushion)], landing: "Double Juggle → Spike")
        ])
    ]
}

final class SkillDemo {
    let world = KendamaWorld(minX: 0, maxX: 1.5, floorY: 0)
    let skill: Skill
    private(set) var frame: Int
    static let startGrip = Vec2(0.75, 0.49)
    private var hand = startGrip
    private var followRebound = false
    private var nextCue = 0
    private var chargeStart: Int?
    private var pickupPoint = startGrip
    private(set) var yaw: Float = -0.42

    init(_ skill: Skill) {
        self.skill = skill
        frame = skill.start
        if skill.cues.first?.input == .pickUp {
            world.floorY = hand.y - 0.24
            world.resetStanding(x: hand.x - 0.09)
        } else {
            world.resetInHand(at: hand)
        }
    }

    func advance(to target: Int) {
        while frame < target {
            while nextCue < skill.cues.count, skill.cues[nextCue].frame == frame {
                let cue = skill.cues[nextCue]
                nextCue += 1
                switch cue.input {
                case .pickUp:
                    pickupPoint = world.kenDesignPoint(0, -60)
                    world.beginGrab(.ken, at: pickupPoint)
                case .drop: world.endGrab()
                case .hold: chargeStart = frame
                case .pop:
                    let seconds = Double(frame - (chargeStart ?? frame)) / 120
                    world.pop(charge: KendamaWorld.popCharge(heldFor: seconds))
                    chargeStart = nil
                case .reset:
                    hand = Self.startGrip
                    world.resetInHand(at: hand)
                case .orbit, .depth, .scroll: break
                case .left: world.turnQuarter(1)
                case .right: world.turnQuarter(-1)
                case .flip: world.flipKen(direction: 1)
                case .reverse: world.flipKen(direction: -1)
                case .swap: world.changeGrip(.ball)
                case .yank: world.yank()
                case .alternate: world.toggleLanding()
                case .strike:
                    world.strike()
                    followRebound = world.grabbed == .ken && !world.downspiking
                case .cushion: world.cushion()
                case .slideLeft: hand.x -= 0.060
                case .slideRight: hand.x += 0.060
                }
            }
            if nextCue > 0 { animateGesture(since: skill.cues[nextCue - 1]) }
            world.advance(dt: 1.0 / 120, hand: hand)
            // Track the first rebound with the cup, as in the live strike.
            let impacts = world.drainImpacts()
            if followRebound && impacts.contains(where: { $0.kind == .ballKen }) {
                followRebound = false
                hand.x += world.ball.vel.x * 2 * world.ball.vel.y / abs(world.gravity.y)
            }
            frame += 1
        }
    }

    private func animateGesture(since cue: (frame: Int, input: Skill.Input)) {
        let elapsed = Double(frame - cue.frame)
        switch cue.input {
        case .pickUp:
            let u = min(1, elapsed / 84)
            hand = pickupPoint + (Self.startGrip - pickupPoint) * (u * u * (3 - 2 * u))
        case .orbit:
            yaw = -0.42 + 1.2 * Float(sin(.pi * min(1, (elapsed + 1) / 120)))
        case .depth, .scroll:
            // A smooth outward and return stroke, applied as wheel deltas.
            let phase = 2 * Double.pi / 120
            let delta = (cos(phase * elapsed) - cos(phase * (elapsed + 1))) / 2
            if cue.input == .depth { world.moveInDepth(by: -0.12 * delta) }
            else { world.rotateHand(by: 0.9 * delta) }
        default: break
        }
    }
}
