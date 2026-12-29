import KendamaCore

/// A finish for the whole toy.
struct Skin {
    // Keep in sync with Material in Kendama.metal.
    enum Material: UInt32 { case wood, black, steel, concrete, angelic, pebble, jelly, jade, remote, macbook }

    var name: String
    var base: (Double, Double, Double)
    var material: Material = .wood

    var cupPhysics: CupPhysics {
        switch material {
        case .black, .angelic: return .cross
        case .remote: return .remote
        case .macbook: return .macbook
        case .jade: return .jade
        default: return .standard
        }
    }

    static let defaultIndex = all.firstIndex { $0.material == .wood }!

    /// Index into `all` for a saved name; older builds saved an index into a
    /// list that began with six painted balls, which now fall back to beech.
    static func index(named name: String?, legacy: Int?) -> Int {
        if let name, let i = all.firstIndex(where: { $0.name == name }) { return i }
        if let legacy, legacy >= paintedCount, legacy - paintedCount < all.count { return legacy - paintedCount }
        return defaultIndex
    }
    private static let paintedCount = 6

    static let all: [Skin] = [
        Skin(name: "Natural Beech", base: (0.90, 0.75, 0.55), material: .wood),
        Skin(name: "All Black", base: (0.065, 0.065, 0.075), material: .black),
        Skin(name: "Stainless Steel", base: (0.61, 0.65, 0.69), material: .steel),
        Skin(name: "Brutalist Concrete", base: (0.65, 0.64, 0.61), material: .concrete),
        Skin(name: "Angelic White", base: (0.97, 0.96, 0.94), material: .angelic),
        Skin(name: "River Pebble", base: (0.31, 0.32, 0.34), material: .pebble),
        Skin(name: "Frutiger Aero Jelly", base: (0.71, 0.82, 0.89), material: .jelly),
        Skin(name: "Silver & Jade", base: (0.05, 0.76, 0.59), material: .jade),
        Skin(name: "TV Remote & 中华", base: (0.83, 0.09, 0.07), material: .remote),
        Skin(name: "MacBook & Charger", base: (0.94, 0.94, 0.95), material: .macbook),
    ]
}
