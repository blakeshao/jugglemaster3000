/// A run of moves can span several pops. Keep only the recent names for
/// the desktop readout, but count every completed move in the chain.
package struct Combo {
    package enum Move: String, Sendable {
        case flip = "Ken Flip", reverseFlip = "Reverse Ken Flip"
        case juggle = "Juggle", kenTap = "Ken Tap", ballStrike = "Ball Strike"
        case spike = "Spike", yank = "Yank Spike", downspike = "Downspike"
        case bigCup = "Big Cup", smallCup = "Small Cup", baseCup = "Base Cup"
        case candle = "Candle", stall = "Handle Stall", bird = "极意"
        case bigCap = "Big Cap", smallCap = "Small Cap"
        case lighthouse = "Lighthouse", airplane = "Airplane"
    }

    private struct Run {
        let move: Move
        var count = 1

        var name: String {
            switch count {
            case 1: return move.rawValue
            case 2: return "Double \(move.rawValue)"
            case 3: return "Triple \(move.rawValue)"
            case 4: return "Quadruple \(move.rawValue)"
            default: return "\(count)× \(move.rawValue)"
            }
        }
    }

    private var runs: [Run] = []
    var recentMoves: [Move] { runs.map(\.move) }
    private(set) var count = 0
    private(set) var text = ""
    private var lastMove = 0.0
    private var awaitingCatch = false
    private var lastFlight = 0.0

    mutating func launch() {
        if awaitingCatch { self = Combo() }
        awaitingCatch = true
    }

    mutating func record(_ move: Move, at time: Double) {
        lastMove = time
        count += 1
        if runs.last?.move == move {
            runs[runs.count - 1].count += 1
        } else {
            runs.append(Run(move: move))
            if runs.count > 3 { runs.removeFirst() }
        }
        text = runs.map(\.name).joined(separator: " → ")
    }

    mutating func land(_ move: Move, at time: Double) {
        awaitingCatch = false
        record(move, at: time)
    }

    mutating func update(at time: Double, inFlight: Bool) {
        if awaitingCatch {
            // A real rebound or an off-centre catch can outlast the meter.
            if inFlight { lastFlight = time }
            else if time - lastFlight > 0.18 { self = Combo() }
        } else if count > 0 && time - lastMove > 2.5 {
            self = Combo()
        }
    }
}
