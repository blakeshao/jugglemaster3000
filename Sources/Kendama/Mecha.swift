import QuartzCore

/// The two 70× sprites have different silhouettes and action cycles.
extension Spectator {
    /// Sweep both blue wings open before the thrusters ignite.
    func winged(_ f: Int) -> DotGrid {
        var art = DotGrid(canvas(0))
        let open = [0, 2, 4, 7, 7, 5, 7][f]
        for row in 0..<23 {
            let taper = max(0, row - 14) / 2
            let edge = 10 - (row * (3 + open) / 22)
            for column in 0..<(7 - taper) {
                let x = edge + column
                let dot: Character = column == 0 ? "D" : column < 3 ? "B" : "U"
                art.rows[row + 1][x] = dot
                art.rows[row + 1][42 - x] = dot
            }
        }
        if f >= 2 {
            let jets = f == 4 ? "CWC\nCWC\nCCC\n.C.\n.C." : "CWC\nCCC\n.C."
            art.stamp(jets, 5, 22)
            art.stamp(jets, 35, 22)
        }
        art.stamp("""
        W...Y...Y...W
        .W..YWWWY..W.
        ..WWYWWWYWW..
        ...WWWRWWW...
        ...AWDRDWA...
        ...ACCRCCA...
        ....AWWWA....
        ....AWRWA....
        .....ARA.....
        """, 15, 1)
        let shoulder = """
        RRWW
        .RRWWWW
        ..WWWWWWWW
        ...WWWWWWWA
        ....AWWWWAA
        .....AWWAA
        ......AAA
        """
        art.stamp(shoulder, 4, 4)
        art.stamp(shoulder, 28, 4, mirror: true)
        art.stamp("""
        ...AADDDRAADD...
        .WWADDDDDDDDAWW.
        AWWNNDDDDDDNNWWA
        .AANDRRRRRRDNAA.
        ..AANNRRRRNNAA..
        ...ABNDDDDNBA...
        ...ABBDDDDBBA...
        ....DBBDDBBD....
        ...WWWWRRWWWW...
        ..WWWWRRRRWWWW..
        .WWWAWWRRWWAWWW.
        .WRAAAWWWWAAARW.
        WRRAWAW..WAWARRW
        WAAWWWA..AWWWAAW
        ...DDD....DDD...
        ..WWWA....AWWW..
        ..WWWA....AWWW..
        .WWWWA....AWWWW.
        .AAWWA....AWWAA.
        .WWWA......AWWW.
        AWWWA......AWWWA
        AAAWA......AWAAA
        """, 14, 10)
        art.stamp("BBBBBB......BBBBBB\nDDDDDD......DDDDDD", 13, 32)
        // Shield and long white rifle sit outside the leg silhouette.
        art.stamp("""
        WWAAA
        WWRRAA
        AWRRRAA
        .WWRRRA
        .AWRRRA
        ..AWRRA
        ..AWWRA
        ...AWRA
        ...AWWA
        ....AWA
        ....AWA
        .....WA
        .....WA
        ......W
        """, 30, 12)
        if f >= 5 {
            art.stamp("""
            .....WWWWWWA
            .BBWAAAAAAWW
            CCDDDDDDDDBB
            .BBAWWWAADDD
            .......DDDD
            """, 0, 13)
            if f == 6 { art.stamp("CWC", 0, 15) }
            return art
        }
        art.stamp("""
        .........WWA
        ........WWA
        .......AAD
        ......DDD
        .....WWW
        .....WWA
        ....WWA
        ...WWA
        ..WWA
        .WWA
        WWB
        AB
        D
        """, 2, 12)
        if f == 3 || f == 4 {
            art.stamp("..C..C\n.CWWC\n..C", 0, 24)
            art.stamp("..C..C\n.CWWC\n..C", 36, 24)
        }
        return art
    }

    /// A pink mono-eye tracks across the visor, then the spiked shield
    /// swings across the chest. The shoulder horn stays on the other side.
    func armored(_ f: Int) -> DotGrid {
        var art = DotGrid(canvas(1))
        let crouch = (3...4).contains(f) ? 2 : 0
        art.stamp("""
        .....VVVVV.....
        ...VVMMMMMFF...
        ..VMMMMMMMMFF..
        .VMMMMMMMMMFFF.
        VVVVVVVVVVVFFF.
        .DDDDDDDDDDDDD.
        .DDDDDDDDDDDDD.
        .FFDMMMMMDFFFF.
        .FDFVVVVVFDDFF.
        ..FFMMMMMFFFF..
        """, 11, 2 + crouch)
        art.stamp("XX\nPX", 12 + [6, 4, 2, 3, 6, 1, 0][f], 7 + crouch)
        art.stamp("""
        .V
        .V
        .VM
        .VMF
        .VMMFVVVVV
        ..VMMMMMMMFF
        .VMMMMMMMMMFF
        VMMMMMMMMMMMF
        VMMMMMMMFFFFF
        .MMMMMFFFFFF
        ..FFFFFFFF
        ...DDDDD
        ...VVMMM
        ..VMMMMMF
        ..VMMMMMF
        ..VMMMMFF
        ..MMMMFFF
        ..FFFFFFF
        ...DDDDD
        ...DDDDD
        """, 1, 3 + crouch)
        art.stamp("""
        .WAFFFFFFFFFFFWA.
        .WADDDDDDDDDDDWA.
        .WADDDDDDDDDDDWA.
        .WANNNNNNNNNNNWA.
        .AADDDDDDDDDDDAA.
        ..DFMMMMMMMMMFD..
        ..DFFMMMMMMMFFD..
        .VMMFFFFFFFFFMMV.
        VMMMFFMMVMMFFMMMV
        MMMMFFMMMMMFFMMMM
        ROORFFMMMMMFFROOR
        FFFF..FFFFF..FFFF
        """, 10, 12 + crouch)
        art.stamp("""
        .VVMMM....MMMVV.
        VMMMMF....FMMMMV
        VMMFFF....FFFMMV
        MMMMMF....FMMMMM
        MMFFF......FFFMM
        FFFF........FFFF
        DDDDD......DDDDD
        """, 10, 24)
        art.stamp("DDDDDDDD....DDDDDDDD\nKKKKKKKK....KKKKKKKK", 8, 31)
        let shield = """
        W
        WA
        WMAA
        WMMMAA...V
        WMMMMMAAVM
        WMMMMMVMF
        WMMMMVMF
        WMMMFFFF..V
        WMMMMMMFVM
        WMMMMMVMF
        WMMMMMFF.....V
        WMMMMMFFFFFVM
        WMMMMMMMMFF
        WMMMMMMMMMF
        WMMMMMMMMMF
        WMMMMMMMFFF
        WMMMMMFFFFF
        WMMMFFFFFFF
        WMMFFFFFFFF
        WMFFFFFFFFF
        WAFFFFFFFFF
        WAAFFFFFFFA
        WAAAFFFFFAA
        WAAAAFFFAAA
        WA..AAAA.AA
        W........A
        """
        art.stamp(shield, [26, 26, 26, 23, 17, 26, 26][f], crouch)
        if f >= 5 {
            art.stamp("""
            ....VVVVMMM
            .FFMMMMMMMF
            XXDDDDDDDDD
            .FFMMMMMFFF
            ....FFFFFF
            """, 0, 13)
            if f == 6 { art.stamp("XPX", 0, 15) }
        }
        if f == 4 {
            art.stamp(".Y.\nYWY\n.Y.", 33, 10)
            art.stamp(".W\nWWW\n.W", 30, 20)
        }
        return art
    }
}

/// The firing pose, recoil, beam and hit share the same 12 Hz clock.
final class LaserDuel {
    // Artwork and weapon attachment points share the same display scale.
    static let robotScale: CGFloat = 1.25

    struct Shot {
        let shooter: Int
        let tick: Int

        init?(elapsed: CFTimeInterval) {
            let frame = Int(max(0, elapsed) * 12) - 9
            guard frame >= 0, frame % 12 < 8 else { return nil }
            shooter = (frame / 12) % 2
            tick = frame % 12
        }

        func pose(for robot: Int) -> Spectator.Step {
            let sign = robot == 0 ? -1 : 1
            if robot == shooter {
                let recoil = [0, 0, 3, 2, 1, 0, 0, 0][tick]
                return Spectator.Step((2...5).contains(tick) ? 6 : 5, sign * recoil, robot == 0 ? 4 : 0)
            }
            let knockback = [0, 0, 0, 0, 2, 4, 2, 0][tick]
            return Spectator.Step(robot == 0 ? 2 : 3, sign * knockback, knockback)
        }
    }

    let layer = CALayer()
    private var frames: [Int: CGImage] = [:]
    var style: CrowdStyle = .dots {
        didSet { frames.removeAll() }
    }

    init() {
        layer.anchorPoint = CGPoint(x: 0, y: 0.5)
        layer.contentsScale = 2
        layer.zPosition = 150
    }

    func draw(_ shot: Shot, source: CGPoint, target: CGPoint) {
        let sign: CGFloat = shot.shooter == 0 ? 1 : -1
        // Both barrels end on row 15. Aim at the opposite suit's armor,
        // following the two bodies throughout recoil and knockback.
        let scale = Self.robotScale
        let muzzle = CGPoint(x: source.x + sign * (shot.shooter == 0 ? 52.5 : 50) * scale,
                             y: source.y + (shot.shooter == 0 ? 7.5 : 6.25) * scale)
        let dx = target.x - sign * 27 * scale - muzzle.x
        let dy = target.y + 6 * scale - muzzle.y
        let key = shot.shooter * 8 + shot.tick
        if frames[key] == nil { frames[key] = beam(shot) }
        let angle = atan2(dy, dx)
        let pitch = hypot(dx, dy) / 52
        layer.bounds.size = CGSize(width: 69 * pitch, height: 17 * 2.5 * scale)
        layer.setAffineTransform(CGAffineTransform(rotationAngle: angle))
        layer.position = CGPoint(x: muzzle.x - 8.5 * pitch * cos(angle), y: muzzle.y - 8.5 * pitch * sin(angle))
        layer.contents = frames[key]
    }

    private func beam(_ shot: Shot) -> CGImage {
        var art = DotGrid(69, 17)
        let tint: Character = shot.shooter == 0 ? "C" : "X"
        let edge: Character = shot.shooter == 0 ? "B" : "P"
        let start = [0, 0, 0, 0, 0, 0, 20, 52][shot.tick]
        let end = [0, 0, 16, 39, 52, 52, 52, 52][shot.tick]
        for i in start...end {
            art.rows[8][8 + i] = "W"
            art.rows[7][8 + i] = tint
            art.rows[9][8 + i] = tint
        }
        func burst(_ x: Int, _ radius: Int) {
            for direction in 0..<8 {
                let angle = Double(direction) * .pi / 4
                let length = direction.isMultiple(of: 2) ? radius : radius - 1
                for i in 0...length {
                    let dx = Int((Double(i) * cos(angle)).rounded())
                    let dy = Int((Double(i) * sin(angle)).rounded())
                    art.rows[8 + dy][x + dx] = i <= 2 ? "W" : (i == length ? edge : tint)
                }
            }
        }
        if shot.tick < 6 { burst(8, [2, 4, 6, 4, 3, 2][shot.tick]) }
        if shot.tick >= 4 { burst(60, [4, 8, 6, 3][shot.tick - 4]) }
        return style.effect(art.rows)
    }
}
