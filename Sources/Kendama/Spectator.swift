import CoreGraphics
import Foundation

/// One character per colored dot. Each pose is composed on a fixed grid
/// so the animator can swap the artwork without rescaling the character.
struct DotGrid {
    var rows: [[Character]]

    init(_ width: Int, _ height: Int) {
        rows = Array(repeating: Array(repeating: ".", count: width), count: height)
    }

    init(_ canvas: (width: Int, height: Int)) {
        self.init(canvas.width, canvas.height)
    }

    mutating func stamp(_ art: String, _ x: Int, _ y: Int, mirror: Bool = false) {
        let lines = art.split(separator: "\n")
        let width = mirror ? lines.map(\.count).max() ?? 0 : 0
        for (j, line) in lines.enumerated() {
            for (i, dot) in line.enumerated() where dot != "." {
                rows[y + j][x + (mirror ? width - i - 1 : i)] = dot
            }
        }
    }
}

enum Spectator: Int, CaseIterable {
    case dog = 10, pupil = 20, salaryman = 30, cheerleader = 40, geisha = 50
    case samurai = 60, mecha = 70, angel = 80, buddha = 90, trump = 91, dragon = 100

    var milestone: Int { self == .trump ? 90 : rawValue }

    private static let orbitFrames = 24
    static let orbitRows = 62
    var isSpirit: Bool { self == .buddha || self == .trump }

    /// A cel and its displacement in dots. Repeated entries hold a pose
    /// for another 1/12 second. Short attacks, longer holds at the apex.
    struct Step: Hashable {
        let cel, x, y: Int
        init(_ cel: Int, _ x: Int = 0, _ y: Int = 0) {
            self.cel = cel
            self.x = x
            self.y = y
        }
    }

    func cycle(_ variant: Int) -> [Step] {
        switch self {
        case .dog:
            switch variant {
            case 0: // Bark at the ball.
                return [Step(0), Step(1), Step(2), Step(3, 1, 4), Step(4, 2, 6), Step(4, 2, 6),
                        Step(3, 2, 4), Step(2, 2), Step(1, 1), Step(0), Step(1), Step(0)]
            case 1: // Roll over.
                return [0,1,2,2,5,6,7,6,7,6,5,2,1,0].map { Step($0) }
            case 2: // Pounce and land in a play bow.
                return [Step(0), Step(8), Step(8), Step(2, -1), Step(3, 1, 3), Step(3, 3, 2),
                        Step(8, 4), Step(8, 4), Step(1, 2), Step(0)]
            case 3: // Double hop.
                return [Step(0), Step(2), Step(3, 0, 2), Step(4, 0, 3), Step(2), Step(3, 0, 4),
                        Step(4, 0, 8), Step(4, 0, 8), Step(3, 0, 5), Step(2), Step(1), Step(0)]
            case 4: // Sniff the ground.
                return [Step(0), Step(1), Step(8), Step(9, 1), Step(8, 2), Step(9, 3),
                        Step(8, 3), Step(2, 3), Step(1, 2), Step(0, 1)]
            default: // Beg with both paws.
                return [0,1,2,10,11,10,11,10,11,11,10,2,0,1].map { Step($0) }
            }
        case .pupil:
            return Self.schoolRoutines[variant].map { Step($0) }
        case .salaryman:
            return Self.officeRoutines[variant].map { frame in
                let jump = variant == 4 ? [0,0,0,0,3,6,7,0][frame] : 0
                return Step(frame, 0, jump)
            }
        case .cheerleader where variant == 1:
            return [0,5,5,0,6,6,0,5,0,6,0,1].map { Step($0) }
        case .cheerleader where variant == 2:
            return [Step(0), Step(1), Step(5, 1, 2), Step(7, 2, 4), Step(7, 2, 4),
                    Step(5, 1, 2), Step(1), Step(6), Step(6), Step(0)]
        case .cheerleader where variant == 3:
            return [Step(0), Step(6), Step(5), Step(1), Step(2, -2, 4), Step(4, -3, 7),
                    Step(2, -2, 4), Step(1), Step(5), Step(6), Step(0)]
        case .cheerleader:
            return [Step(0), Step(1), Step(1), Step(2, 0, 5), Step(3, 0, 10), Step(4, 0, 12),
                    Step(4, 0, 12), Step(3, 0, 10), Step(2, 0, 6), Step(1), Step(0), Step(0)]
        case .geisha where variant == 1: // Peek over the fan.
            return [0,1,2,3,3,3,2,3,2,1,0,0].map { Step($0) }
        case .geisha where variant == 2: // Turn the opposite way.
            return [Step(0), Step(5, -1), Step(4, -2), Step(4, -3), Step(3, -3), Step(2, -2),
                    Step(2, -1), Step(1), Step(2, 1), Step(1), Step(0)]
        case .geisha:
            return [Step(0), Step(1, 1), Step(2, 2), Step(2, 2), Step(3, 3), Step(4, 3),
                    Step(5, 2), Step(5, 2), Step(4, 1), Step(3), Step(1), Step(0)]
        case .samurai where variant == 1: // Jump cut.
            return [Step(0), Step(1), Step(1), Step(2, 1, 5), Step(2, 2, 8), Step(3, 3, 7),
                    Step(3, 4, 4), Step(4, 5), Step(4, 5), Step(1, 3), Step(0)]
        case .samurai where variant == 2: // Low parry and counter.
            return [Step(0), Step(5, -1), Step(4, -2), Step(3, -3), Step(2, -3), Step(1, -2),
                    Step(4, 4), Step(4, 4), Step(5, 2), Step(4, 5), Step(5, 3), Step(0)]
        case .samurai:
            return [Step(0), Step(0), Step(1, -1), Step(1, -1), Step(2, 1, 2), Step(3, 5),
                    Step(4, 6), Step(4, 6), Step(5, 4), Step(5, 2), Step(0), Step(0), Step(0)]
        case .mecha where variant == 0:
            return [Step(0), Step(1), Step(2, 0, 3), Step(3, 0, 7), Step(4, 0, 8),
                    Step(3, 0, 8), Step(4, 0, 7), Step(2, 0, 4), Step(1), Step(0), Step(0)]
        case .mecha:
            return [Step(0), Step(1), Step(2), Step(2), Step(3, -1), Step(4, -5),
                    Step(4, -5), Step(3, -4), Step(2, -1), Step(1), Step(0), Step(0)]
        case .angel:
            // Two wingbeats per pass. Glide across the crest, then swoop back.
            let flight = [Step(0), Step(1, 2, 2), Step(2, 3, 4), Step(3, 4, 5), Step(4, 5, 5),
                    Step(5, 5, 4), Step(4, 5, 2), Step(3, 4), Step(2, 3, -2), Step(1, 2, -4),
                    Step(0, 0, -5), Step(1, -2, -4), Step(2, -3, -2), Step(3, -4, 1), Step(4, -5, 3),
                    Step(5, -5, 4), Step(4, -5, 4), Step(3, -4, 3), Step(2, -3, 1), Step(1, -2)]
            return flight.map { pose in
                switch variant {
                case 1: return Step(pose.cel, -pose.x, pose.y)
                case 2: return Step(pose.cel, pose.y, pose.x)
                case 3: return Step(pose.cel, pose.y, -pose.x)
                case 4: return Step(pose.cel, pose.x, -pose.y)
                case 5: return Step(pose.cel, -pose.y, pose.x)
                default: return pose
                }
            }
        case .buddha:
            return [Step(0), Step(0), Step(1), Step(2, 0, 1), Step(3, 0, 3), Step(4, 0, 4),
                    Step(5, 0, 4), Step(4, 0, 4), Step(3, 0, 3), Step(2, 0, 2), Step(1), Step(0)]
        case .trump:
            return [Step(0), Step(1, -1), Step(2, -2, 2), Step(2, -2, 2), Step(1, -1), Step(0),
                    Step(3), Step(4, 1), Step(5, 2, 2), Step(5, 2, 2), Step(4, 1), Step(3)]
        case .dragon:
            return (0..<Self.orbitFrames).map { Step($0) }
        }
    }

    private static let colors: [Character: CGColor] = [
        "K": 0x5653a6, "N": 0x838bff, "B": 0x45b4ff, "A": 0xbfe3ff, "C": 0x80ffff,
        "W": 0xfffefe, "S": 0xffdeaf, "P": 0xff9bcd, "R": 0xff5868, "O": 0xffa33e,
        "Y": 0xfff66a, "T": 0x14e7b6, "G": 0x96ff78, "L": 0xd2a3ff, "H": 0xd56645,
        "D": 0x364e9e, "M": 0xa2df72, "F": 0x32956a, "U": 0x4892ed, "Z": 0xffc769,
        "J": 0xeea95d, "V": 0xedffb2, "X": 0xff53b3
    ].mapValues { rgb in
        CGColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }

    private func palette(_ variant: Int) -> [Character: CGColor] {
        var colors = Self.colors
        guard variant != 0 else { return colors }
        switch self {
        case .dog:
            let coats: [(Character, Character, Character)] = [
                ("O", "H", "R"), ("A", "K", "B"), ("S", "J", "T"),
                ("Z", "H", "P"), ("J", "D", "Y"), ("W", "K", "X")
            ]
            let (fur, ears, collar) = coats[variant]
            colors["O"] = colors[fur]
            colors["H"] = colors[ears]
            colors["R"] = colors[collar]
        case .pupil: colors["R"] = ["R", "Y", "C", "P", "G"].map { colors[$0] }[variant]
        case .salaryman: colors["R"] = ["R", "B", "L", "T", "O"].map { colors[$0] }[variant]
        case .geisha: colors["R"] = variant == 1 ? colors["L"] : colors["T"]; colors["P"] = colors["C"]
        case .samurai: colors["R"] = variant == 1 ? colors["B"] : colors["L"]; colors["O"] = colors["C"]
        case .cheerleader: colors["R"] = ["R", "B", "T", "P"].map { colors[$0] }[variant]
        case .angel:
            colors["Y"] = ["Y", "P", "L", "Z", "C", "G"].map { colors[$0] }[variant]
        default: break
        }
        return colors
    }

    // All styles share the same bounds, anchor points and animation clock.
    var pitch: Int { isSpirit ? 10 : (self == .samurai ? 6 : 5) }

    func canvas(_ variant: Int = 0) -> (width: Int, height: Int) {
        switch self {
        case .dog: return (19, 15)
        case .pupil: return (23, 19)
        case .salaryman: return (31, 25)
        case .cheerleader: return (24, 22)
        case .geisha: return (24, 21)
        case .samurai: return (29, 22)
        case .mecha: return variant == 0 ? (43, 37) : (41, 36)
        case .angel: return (27, 21)
        case .buddha: return (29, 28)
        case .trump: return (31, 27)
        case .dragon: return (131, Self.orbitRows)
        }
    }

    func image(variant: Int, frame: Int, style: CrowdStyle) -> CGImage {
        switch style {
        case .dots: return Self.render(sprite(variant, frame).rows, colors: palette(variant), pitch: pitch)
        case .pixel: return CrowdArt(role: self, variant: variant).image(frame)
        case .aero, .blocks: return CrowdModel(role: self, variant: variant, style: style).image(frame: frame)
        }
    }

    static func render(_ rows: [[Character]], colors: [Character: CGColor] = colors, pitch: Int = 5) -> CGImage {
        let width = rows.map(\.count).max()! * pitch
        let height = rows.count * pitch
        let ctx = CrowdArt.context(width: width, height: height)
        for (y, row) in rows.enumerated() {
            for (x, lamp) in row.enumerated() where lamp != "." {
                let box = CGRect(x: pitch * x, y: height - pitch * (y + 1), width: pitch, height: pitch)
                ctx.setFillColor(colors[lamp]!)
                ctx.fillEllipse(in: box)
            }
        }
        return ctx.makeImage()!
    }

    func sprite(_ variant: Int, _ f: Int) -> DotGrid {
        switch self {
        case .dog:
            var art = DotGrid(canvas())
            if f >= 5 { return Self.dogTrick(f) }
            let low = f == 2 ? 2 : 0
            art.stamp("""
            ......H....H...
            ......HO..OH...
            ......HOOOOH...
            ......OOWOOWO..
            .....OOOKOOKO..
            .....OOWWWWWKK.
            .....HORWWWKWW.
            ..OHHHORRRRP...
            ..OOHHWWWWP....
            ..WOOOWWWO.....
            """, 1, 2 + low)
            let tails = ["OO.\nO.O\n.OO", ".OO\nO.O\n.OO", "O...\n.OOO", "OOO\n..O", "O.O\n.OO"]
            art.stamp(tails[f], 1, 7 + low)
            let paws = ["..WOOWWWOO\n..WO..W.OO\n..WWW.W.WWW", "..WOOWWWOO\n..WO..W..OO\n..WWW.W...WW",
                        "..WWWWWWWWWW", ".WWOO..WWO\nWW.......WW", "WWOO....OOWWW"]
            art.stamp(paws[f], 1, 12 + low)
            if f == 4 { art.stamp(".Y.Y\n..Y\nY..Y", 15, 4) }
            return art

        case .pupil: return Self.schoolkid(variant, f)
        case .salaryman: return Self.salaryman(variant, f)

        case .cheerleader:
            var art = DotGrid(canvas())
            let crouch = f == 1
            let top = crouch ? 6 : 3
            art.stamp("""
            .....RRRRR....
            ....RWWRRRR...
            KKKKRWRWRRRRRR
            KK.KSSSSSSK...
            K..KSKSSKSK...
            ...KSSSSSSK...
            ....SPKKPS....
            ......SSSS....
            .....RWWWWR...
            .....RRWWRR...
            .....RWWWWR...
            .....BBBBBB...
            ....RRWRRWRR..
            ...RRRWRRWRRR.
            ..WWWWWWWWWWWW
            """, 4, top)
            let pom = f == 4 ? ".Y.Y.\nYWWWY\n.WYW.\nY.Y.Y" : ".Y.Y.\nYOYOY\n.YYY.\nY.Y.Y"
            if f >= 5 {
                let leftUp = f != 6
                art.stamp("S\n.S\n..S\n...S\n....S\n.....S", leftUp ? 3 : 15, 6, mirror: !leftUp)
                art.stamp("SSSS", leftUp ? 15 : 5, 11)
                art.stamp(pom, 1, leftUp ? 3 : 10)
                art.stamp(pom, 18, leftUp ? 10 : 3)
                art.stamp("SS\nWW\nRWW", 9, 18)
                art.stamp(f == 7 ? ".....WW\n....WRW\n..SSS\nSS" : "SS\nWW\nWWR", 13, f == 7 ? 14 : 18)
                return art
            }
            let arm = ["SSSS", "....S\n..SS\nSS", "SS\n..SS", "S\n.S\n..S\n...S", "S\n.S\n..S\n...S"][f]
            let py = [9, 15, 6, 3, 1][f]
            art.stamp(arm, 5, py + 2)
            art.stamp(arm, 15, py + 2, mirror: true)
            art.stamp(pom, 1, py)
            art.stamp(pom, 18, py)
            if f >= 3 {
                art.stamp("RWWSSSS......SSSSWWR", 2, 17)
                art.stamp("WW................WW", 2, 16)
            } else if crouch {
                art.stamp("RWW....WWR", 7, 21)
            } else {
                art.stamp("..SS..SS\n.WW....WW\nWRW....WRW", 7, 18)
            }
            return art

        case .geisha:
            var art = DotGrid(canvas())
            let back = f == 4
            art.stamp("""
            ...NNNN...
            ..NKKKKN..
            .NNNNNNNN.P
            KKKKKKKKKPYP
            KKWWKWWWK.P
            KWWWWWWWK
            KWKKWKKWK
            .WPWWWP
            ..WWRWW
            .RWWWWWR
            RPRWKRWPR
            RRRWKRWRR
            RYYYYYYRR
            ROOOOOORR
            RPRRRRPRR
            RRWPRRRRR
            RPWRRRPRR
            RRWRRRRRR
            KKKKKKKKK
            """, 7, 0, mirror: f == 5)
            art.stamp(f < 3 ? "WW...WW" : ".WW...WW", 8, 19)
            if back {
                art.stamp("KKKKKKKKK\nKKKKKKKKK\nKKKKKKKKK\n.KKKKKKK\n..KKKKK", 7, 4)
                art.stamp("RRRRRRRRR\nYYO...OYY\nYYYYOYYYY\nYYOOOOOYY\n.YY...YY", 7, 10)
            }
            let fan = [".YR\n.YR\n..Y", ".YRYR\nYRYRYR\n.YYYY\n..YY", "..YRYRY\n.YRYRYRY\nYRYRYRYRY\n.YYYYYYY\n...YYY\n....Y"][min(f, 2)]
            let fx = [3, 1, 0, 6, 14, 15][f], fy = [10, 7, 4, 5, 7, 4][f]
            art.stamp("SRRRR.....RRRRS\n.RRPR.....RPRR\n.RRRR.....RRRR\n..RPR.....RPR", 4, 10)
            art.stamp(fan, fx, fy)
            return art

        case .samurai:
            var art = DotGrid(canvas())
            let y = [2,3,0,1,3,3][f]
            art.stamp("""
            ...Y.........Y...
            ...YY..NNN..YY...
            ....YYNNKNNYY....
            ....NKYYOYYKN....
            ...NNNNNYNNNNN...
            ..RRRKKKKKKKRRR..
            ..NNNKYSKSYKNNN..
            ..RRRKKRRRKKRRR..
            .NNNNKRRRRRKNNN..
            ...RRRKKKKKRRR...
            .RRRRRNNYNNRRRRR.
            NNNNNRRRORRRNNNNN
            RRRRRNNNYNNNRRRRR
            .KK..RRRRRRR..KK.
            ....NNNNYNNNN....
            ...RRRROOORRRR...
            ...NNNN.K.NNNN...
            ....KKK...KKK....
            ...OOOO...OOOO...
            """, 5, y)
            switch f {
            case 0: art.stamp(".......W\n......WA\n.....WA\n....WA\n...WA\n..WA\n.YY\n.K.Y\nK", 17, 7)
            case 1: art.stamp("W\nW\nW\nW\nW\nW\nW\nW\nW\nW", 20, 4)
            case 2: art.stamp("....CCC\n..CW...CC\n.CW......C\nCW........C", 16, 0)
            case 3: art.stamp("...C\n....W\n.....W\n.....CW\n......W\n......W\n......W\n.....CW\n....CW\n...CW\n..CW\nCW", 21, 2)
            case 4: art.stamp("..Y\nKKYWWWWWWWW\n..Y", 18, 14)
            default: art.stamp("KY\n.YW\n...W\n....W\n.....W\n......W", 18, 15)
            }
            return art

        case .mecha: return variant == 0 ? winged(f) : armored(f)
        case .angel:
            var art = DotGrid(canvas())
            let wing = ["..WWWW\n...AWWWW\n....WWWW\n.....AWW\n......WW",
                        "WW\nAWWW\n.WWWW\n..AWWW\n...WWWW\n.....AWW",
                        "WWWWWWWW\n.AWWWWWW\n..WWWWWW\n....AWWW",
                        ".....WWW\n...WWWWW\n..AWWWW\n.WWWW\n.WWA"][min(f, 3)]
            let y = [5,4,9,10,10,10][f]
            art.stamp(wing, 1, y)
            art.stamp(wing, 16, y - 2, mirror: true)
            art.stamp("AWW\n.WWW\n..AW\n...W", 7, 9)
            art.stamp("WWA\nWW\nW", 16, 8)
            art.stamp("""
            ..YYYYYYY..
            .Y.......Y.
            ..YYYYYYY..
            ....YYY....
            ..YYYYYYY..
            ..YSSSSSY..
            ..YSSKSKY..
            ..SSSSSSS..
            ...SSPPS...
            ..WWWWWWW..
            .WWWWWWWWW.
            ...WYCYW...
            ..WWWCWWW..
            .WWWWCWWWW.
            .CCCCCCCCC.
            ...S...S...
            """, 8, 4)
            return art

        case .buddha:
            var art = DotGrid(canvas())
            let halo: Character = f >= 3 ? "W" : "Y"
            for i in 0..<40 {
                let angle = Double(i) * .pi / 20
                let r = Double(f >= 3 ? 10 : 9)
                let x = 14 + Int((cos(angle) * r).rounded())
                let y = 11 + Int((sin(angle) * r).rounded())
                art.rows[y][x] = (i + f) % 4 == 0 ? "O" : halo
            }
            if f >= 3 {
                let rays = f == 4 ? ".Y.\nYWY\n.Y." : ".Y."
                art.stamp(rays, 0, 9)
                art.stamp(rays, 26, 9)
                art.stamp(rays, 3, 1)
                art.stamp(rays, 23, 1)
            }
            art.stamp("""
            ........NNN........
            .......NNNNN.......
            .....NNNNNNNNN.....
            ....NNKNKNKNKNN....
            ....NKNYYYYYNKN....
            ....NNYYYYYYYNN....
            ....OOYYYWYYYOO....
            ....YOYHHYHHYOY....
            ....YOYYYYYYYOY....
            .....OYYYHYYYO.....
            .......OYYYO.......
            ....OOOYYYYYOOO....
            ...OORROYYOORROO...
            ..OYYORROORRROYYO..
            ..OYYORRRWRRROYYO..
            .OOYYOORYYYROOYYOO.
            OORROOYYYYYYYOORROO
            ORRRRRROOOOORRRRRRO
            .OOOOOOOOOOOOOOOOO.
            """, 5, 4)
            if f >= 2 { art.stamp("YWY\nYWY\nYWY\nYYY", 13, 16) }
            if f >= 4 { art.stamp("YYWYY\nYWWWY\nYYWYY", 12, 16) }
            let petals = f < 2 ? "P...PP...PPP...PP...P\n.PPPRPPPPRRRPPPPRPPP\n...RRRRRRRRRRRRRRR" :
                "P..P...P..P..P...P..P\nPP.PP.PP.PPP.PP.PP.PP\n.PPRPPRPPRRRPPRPPRPP\n...RRRRRRRRRRRRRRR"
            art.stamp(petals, 4, 23)
            return art

        case .trump:
            // The blue suit, blocky swept hair and paired flags from the reference.
            var art = DotGrid(canvas())
            let high = f == 2 || f == 5
            let x = f == 1 || f == 2 ? 9 : 10
            art.stamp("""
            ..........J
            ..JJJJJJJJJ
            .JJJJJJJJJ.
            JJSSZZZZZZ.
            JSZZZZZZZZ.
            JJZZKZZZKZ.
            JZZZZZZZZZ.
            JZZZZZZZOO.
            .JZZZZZZZ..
            """, x, high ? 1 : 3)
            art.stamp("""
            DDUUWWRWWUUUD
            DDUUUWRWUUUUD
            .DUUUURUUUUUD
            .DUUUURUUUUUD
            .DUUUUUDUUUUD
            .DUUUUUDUUUUD
            .DDDDDAADDDDD
            .DUUUUUUUUUUD
            .DUUUUUUUUUUD
            """, 9, 12)
            if high { art.stamp("ZZZZZ\nWWRWW", 13, 10) }
            func flag(_ left: Bool, _ lift: Int) {
                let pole = left ? 5 : 25
                let hand = 13 - lift
                art.stamp("RRRRDD\nWWWWDD\nRRRRDD\nWWWWWW\nRRRRRR", left ? pole - 5 : pole, hand - 7)
                art.stamp("A\nA\nZ\nZ", pole, hand - 2)
                let sleeve = ["UUUUU\nUUDDD", "UU\n.UU\n..UUU\n...DD", "U\nUU\n.UU\n.UU\n..UUU\n...DD"][lift / 2]
                art.stamp(sleeve, left ? 6 : 20, hand, mirror: !left)
            }
            flag(true, [0,2,4,0,0,4][f])
            flag(false, [0,0,4,0,2,4][f])
            let legs = high ? "KK..UUUUUUUUUU\nKKUUUUU..UUUU\n..UUUU...UUUU\n.........UUUU\n.........KKKKK" :
               "UUUUUUUUUUUU\nUUUUU..UUUUU\nUUUU....UUUU\nUUUU....UUUU\nDDDD....DDDD"
            art.stamp(legs, high ? (f == 2 ? 8 : 9) : 10, 21, mirror: f == 5)
            return art

        case .dragon: return dragon(f)
        }
    }

    /// Follow a horizontal circle viewed from below. Each part of the
    /// dragon trails the head by a little more of the orbit. Near scales
    /// are larger than those on the far side.
    static func orbit(_ frame: Int) -> (_ segment: Int) -> (x: Int, y: Int, depth: Double) {
        // Carry the orbit past both cups, with room at either end for fire.
        let radius = 41
        let center = Spectator.dragon.canvas().width / 2
        let halfOrbit = Self.orbitFrames / 2
        let phase = (0.75 + Double(frame) / Double(halfOrbit)) * .pi
        func path(_ segment: Int) -> (x: Int, y: Int, depth: Double) {
            let angle = phase - Double(segment) * 0.026
            let depth = sin(angle)
            let ripple = 3 * sin(angle * 6 - phase * 2)
            return (center + Int((Double(radius) * cos(angle)).rounded()), 30 + Int((15 * depth + ripple).rounded()), depth)
        }
        return path
    }

    private func dragon(_ frame: Int) -> DotGrid {
        var art = DotGrid(canvas())
        let halfOrbit = Self.orbitFrames / 2
        let path = Self.orbit(frame)
        let tail = path(98)
        art.stamp("""
        .......R
        ....R.RR
        ...RROO
        .ROOYYORRR
        GGYOOORR
        ..RRRR
        """, tail.x - (tail.depth > 0 ? 1 : 8), tail.y - 4, mirror: tail.depth < 0)
        for i in stride(from: 98, through: 0, by: -1) {
            let p = path(i)
            let r = i > 89 ? 1 : i > 75 ? 2 : (p.depth > 0 ? 4 : 3)
            for dy in -r...r {
                let w = Int(sqrt(Double(r * r - dy * dy)))
                let color: Character = dy == r ? "Y" : dy == -r ? "G" : (i % 7 == 0 ? "G" : "T")
                for x in (p.x - w)...(p.x + w) { art.rows[p.y + dy][x] = color }
            }
        }
        for i in 5...97 {
            let p = path(i)
            let r = i > 89 ? 1 : i > 75 ? 2 : (p.depth > 0 ? 4 : 3)
            art.rows[p.y - r - 1][p.x] = "R"
            if i % 5 == 0 { art.rows[p.y - r - 2][p.x] = "O" }
            if i == 21 || i == 65 {
                art.stamp("GG\n.TT\nYYY\nY.Y", p.x - 1, p.y + r, mirror: p.depth < 0)
            }
        }
        let head = path(0)
        let right = head.depth < 0
        if abs(head.depth) < 0.23 {
            art.stamp("""
            ...Y...........Y...
            .Y.Y...........Y.Y.
            ..YY..RR.R.RR..YY..
            ...YYRRGGGGGGRRYY...
            .RRGGGGGGGGGGGGGRR.
            RRGWWWGGGGGGGWWWGRR
            .RGWKWTGGGGGTWKWGR.
            .RGWWWGGGGGGGWWWGR.
            ..OTGGGGGGGGGGGTO..
            ...OTGGKKGKKGGTO...
            ..ROOGGYYYYYGGOOR..
            .Y..GYWKKKKKWYG..Y.
            Y.YY..WPPPPPW..YY.Y
            Y.....YYYYYYY.....Y
            .......RRRRR.......
            """, head.x - 9, head.y - 8)
            return art
        }
        art.stamp("""
        ............Y.....Y
        ............Y..Y..Y.Y
        ............YYYY..YYY
        ............Y....YY....R
        .......RR...Y...YY..RRR
        ........ORRGGGGGGRRROO
        .......GGGGGGGGGGGROORR
        ......GGGWWWGTGGGGRR
        .....GGGGWKWTGGGTORRRR
        ...GGGGGGWWWGGGTTOO
        ..GGKGGGGGGGGGTTORRR
        ..GGGGYYYYGGGGTTOORRRR
        ...YYWKKKKWGTGTTORR
        .....WPRRPKGGYTTOO
        .Y..YY.....GY..ROORR
        Y.YY..WWWWWGY..R.RRRR
        Y....GGGGGGYY.....R
        .....YYYYYY..Y
        .......R.R...Y..YY
        ......R..RR...YY..Y
        .........R
        """, head.x - 12, head.y - 11, mirror: right)
        let breathTick = (frame + 5) % halfOrbit
        if breathTick < 6 {
            let flame = [".R\nOYRR\n.R", "..RR..O\nRROOYYRO\n..RROOR",
                         ".R...RR....R\n..ROORRROORR\nRROOYYYYYWYYOOO\n....RROOOORR\n..R...RR"]
            let breath = flame[min(breathTick, 5 - breathTick)]
            let width = breath.split(separator: "\n").map(\.count).max()!
            art.stamp(breath, right ? head.x + 8 : head.x - 8 - width, head.y, mirror: right)
        }
        return art
    }
}
