import KendamaCore
import Foundation

/// One adjustable physics setting, as shown in the Physics panel.
struct Knob {
    let key: String
    let title: String
    let range: ClosedRange<Double>
    /// The value it has out of the box.
    let fallback: Double
    let format: (Double) -> String
    let hint: String
}

struct KnobGroup {
    let title: String
    let knobs: [Knob]
}

enum Knobs {
    private static func fixed(_ digits: Int, _ unit: String) -> (Double) -> String {
        { String(format: "%.\(digits)f", $0) + unit }
    }

    static let groups: [KnobGroup] = [
        KnobGroup(title: "String", knobs: [
            Knob(key: "string.length", title: "Length", range: 20...60, fallback: 40, format: fixed(0, " cm"),
                 hint: "A standard kendama string is about 40 cm."),
            Knob(key: "string.stiffness", title: "Stiffness", range: 0...100, fallback: 45, format: fixed(0, ""),
                 hint: "How strongly the string resists bending. Low is limp thread, high is closer to cord."),
            Knob(key: "string.damping", title: "Damping", range: 0...100, fallback: 55, format: fixed(0, ""),
                 hint: "Internal friction. Higher soaks up wiggles sooner, so the string looks calmer."),
            Knob(key: "string.drag", title: "Air drag", range: 0...12, fallback: 3, format: fixed(1, " /s"),
                 hint: "How quickly the air slows a moving string."),
            Knob(key: "string.give", title: "Give", range: 0...100, fallback: 45, format: fixed(0, ""),
                 hint: "How much the string stretches when it goes taut. Low is a hard jerk, high is closer to elastic."),
        ]),
        KnobGroup(title: "Hand", knobs: [
            Knob(key: "hand.grip", title: "Grip firmness", range: 4...30, fallback: 14, format: fixed(0, " Hz"),
                 hint: "How tightly the toy follows the pointer. Lower is looser and smoother, higher is snappier."),
            Knob(key: "hand.wrist", title: "Wrist firmness", range: 8...40, fallback: 30, format: fixed(0, " Hz"),
                 hint: "How firmly the angle is held when the ball tugs or lands off-centre."),
            Knob(key: "hand.smoothing", title: "Arm smoothing", range: 0...150, fallback: 45, format: fixed(0, " ms"),
                 hint: "How gradually the hand changes speed and turns. Higher filters out twitchy mouse input."),
            Knob(key: "hand.strength", title: "Arm strength", range: 0.5...8, fallback: 2, format: fixed(1, " g"),
                 hint: "How hard the arm can accelerate the toy. A mouse flick is far quicker than an arm; lower keeps the ball from being whipped about, higher follows the pointer more tightly."),
            Knob(key: "hand.scroll", title: "Scroll to turn", range: 0.25...3, fallback: 1, format: fixed(2, "×"),
                 hint: "How far one scroll turns the wrist."),
        ]),
        KnobGroup(title: "Ball & Wood", knobs: [
            Knob(key: "wood.bounce", title: "Bounce", range: 0...0.9, fallback: 0.40, format: fixed(2, ""),
                 hint: "Coefficient of restitution: 0 lands dead, 0.9 is a rubber ball."),
            Knob(key: "wood.friction", title: "Friction", range: 0...1, fallback: 0.35, format: fixed(2, ""),
                 hint: "Grip between ball and ken. It decides how much spin a glancing touch gives."),
            Knob(key: "wood.rolling", title: "Rolling resistance", range: 0...6, fallback: 1.5, format: fixed(1, " mm"),
                 hint: "How soon a rolling ball comes to a stop."),
            Knob(key: "ball.swing", title: "Swing damping", range: 0...4, fallback: 1.2, format: fixed(1, " /s"),
                 hint: "How quickly a ball swinging on the string settles — what a steadying hand does. 0 swings for most of a minute."),
            Knob(key: "ball.spin", title: "Spin damping", range: 0...4, fallback: 0.6, format: fixed(1, " /s"),
                 hint: "How quickly the ball stops spinning in the air."),
            Knob(key: "ball.weight", title: "Ball weight", range: 30...150, fallback: 72, format: fixed(0, " g"),
                 hint: "The ken weighs 70 g. A heavier ball pulls the string and your hand harder."),
        ]),
        KnobGroup(title: "World", knobs: [
            Knob(key: "world.gravity", title: "Gravity", range: 1...25, fallback: KendamaWorld.defaultGravity, format: fixed(1, " m/s²"),
                 hint: "Earth 9.8 · Mars 3.7 · Moon 1.6 · Jupiter 24.8"),
            Knob(key: "world.speed", title: "Time", range: 10...100, fallback: 100, format: fixed(0, " %"),
                 hint: "Slow motion. The physics is unchanged; time just passes more slowly."),
        ]),
    ]

    static let all: [Knob] = groups.flatMap(\.knobs)
    static let byKey: [String: Knob] = Dictionary(uniqueKeysWithValues: all.map { ($0.key, $0) })
}
