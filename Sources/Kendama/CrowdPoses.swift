import CoreGraphics
import Foundation

extension CrowdArt {
    func dog(_ f: Int) {
        let roll = (5...7).contains(f)
        let sniff = f == 8 || f == 9
        let beg = f >= 10
        let jump = f == 3 || f == 4
        let low: CGFloat = f == 2 ? 1.5 : 0
        let wag: CGFloat = f.isMultiple(of: 2) ? 1 : -1
        let coat: Ink = .white
        let ear: Ink = .dark

        transformed(0, roll ? 19 : 0) {
            if roll { ctx.scaleBy(x: 1, y: -1) }
            let back: CGFloat = beg ? -2 : -4
            let front: CGFloat = beg ? 0 : 2
            let y: CGFloat = (roll ? 10 : 9.6) + low
            if f == 4 {
                // Stretch into two long diagonal strokes at the top of the hop.
                bar(2, 6, -7.5, 11.5, 2, .white)
                bar(3, 7, -5, 12.5, 2, .white)
                mark(-7.4, 11.5, 1.6, 1.5)
                mark(-5, 12.5, 1.6, 1.5)
                mark(-7, 8, 1.5, 0.5)
                mark(-3, 13, 0.5, 1)
            } else {
                let step: CGFloat = jump ? 2.6 : (roll ? wag * 1.3 : 0)
                bar(back, y, back - 3, y - 3 + wag, 1.6, coat)
                let paw: CGFloat = roll ? 15 : 12.8
                bar(back, y, back - step, paw, 2.1, coat)
                if !beg { bar(front, y, front + step, paw, 2.1, coat) }
                part(beg ? -1 : -1.5, y, beg ? 5 : 10.8, beg ? 8 : 5, coat)
            }
            let headY: CGFloat
            if roll { headY = 10.3 }
            else if sniff { headY = 9.2 + wag * 0.6 }
            else if beg { headY = 5.5 }
            else { headY = 6 + low }
            let x: CGFloat = beg ? 0 : 2.65
            part(x - 0.7, headY + 3, 5.5, 1.6, .orange, .slab)
            part(x, headY, 7.5, 6.9, coat)
            let flop: CGFloat = [0, 1.1, -0.5, 1.5, -0.6, 0.9][variant]
            part(x - 3.65, headY - 2 + wag * 0.35 + flop, 2.7, 3.7 + flop, ear)
            part(x + 2.55, headY - 3, 2.6, 2.2, ear)
            eyes(x + 0.3, headY - 0.35, spacing: 1.25, closed: f == 2)
            mark(x + 3.25, headY + 1.75, 3, 1.5, white: true)
            mark(x + 4.3, headY + 1.25, 1.5, 1.5)
            if f == 4 || f == 9 { part(x + 3.3, headY + 3, 1.4, 1.7, .pink) }
            if beg {
                bar(0, 9, 4, 9 + wag, 2.2, coat)
                bar(-1, 11, 3, 11 + wag, 2.2, coat)
            }
        }
    }

    func person(_ f: Int) {
        let child = role == .pupil
        let office = role == .salaryman
        let cheer = role == .cheerleader
        let angel = role == .angel
        let sleepy = child && variant == 3 && (2...5).contains(f)
        let stunt = office && (4...6).contains(f)
        let fallen = stunt && variant == 2 && f >= 5
        let reach = stunt ? CGFloat(f - 3) : 0
        let crouch = sleepy || (office && f == 3) || (cheer && f == 1)
        let bob: CGFloat = [0, 0.45, -0.5, -1, -0.6, 0, 0.6, 0.8][f]
        let floor: CGFloat = office ? 23 : child ? 18 : angel ? 19 : 20
        let lean = office && !fallen ? (variant < 3 ? -reach : reach) : (role == .geisha ? bob : 0)
        let scale: CGFloat = child ? 0.83 : (angel ? 0.81 : 0.92)
        let turn: CGFloat = fallen ? -1.47 : (office && f == 7 ? 0.19 : 0)
        if angel {
            for side: CGFloat in [-1, 1] {
                transformed(3 * side, 12, angle: side * [-0.65, -0.9, -0.25, 0.2, 0.44, 0.1][f]) {
                    for i in 0..<3 {
                        let length = CGFloat(8 - 2 * i)
                        bar(0, CGFloat(i), length * side, CGFloat(i * 2) - 2, 2.6, .white)
                    }
                }
            }
        }
        transformed(fallen ? 9 : 0, fallen ? floor - 9.2 : floor, angle: turn, scale: scale) {
            let y = -14 + (crouch ? 1.8 : bob * 0.7)
            let face: Ink = .white
            let suit: Ink = tint
            let center = lean * 0.5
            let split = cheer && (f == 3 || f == 4)
            let kick = (cheer && f == 7) || (child && variant == 2 && (2...4).contains(f))
                || (stunt && (variant == 0 || variant == 4))
            for side: CGFloat in [-1, 1] {
                let up = split || (side > 0 && kick)
                let x = side * (up ? 8 : 2.2)
                let foot: CGFloat = up ? -5 - reach : -1.35
                bar(side * 1.6, -7, x, foot, 2, suit)
                part(x + 0.4, foot, 3.4, 1.65, .dark, .slab)
            }
            for side: CGFloat in [-1, 1] {
                var x = center + side * 5
                var hand = min(-3.7, y + 10)
                if cheer {
                    let raised = f >= 5 && ((f != 6) == (side < 0))
                    x = side * 8.5
                    hand = raised ? -16 : [-9, -4, -12, -15, -17, -9, -9, -9][f]
                } else if office && stunt && !fallen {
                    x = center + side * 8
                    hand = -11 - reach
                } else if child && variant == 1 && f >= 3 {
                    x = side * 7
                    hand = y - 1
                }
                bar(center + side * 2, y + 4.5, x, hand, 1.7, suit)
                if cheer {
                    for i in 0..<5 {
                        let a = CGFloat(i + f) * 1.26 + CGFloat(f) * 0.4
                        part(x + 1.65 * cos(a), hand + 1.65 * sin(a), 2.3, 2.3, i % 2 == 0 ? .orange : .pink)
                    }
                    part(x, hand, 2.9, 2.9, .white)
                }
            }

            let height: CGFloat = 5.2
            let width: CGFloat = 6.5
            part(center, y + 2.5 + height/2, width, height, suit, .bell)
            if office { bar(center, y + 4, center - lean, y + 8.5, 1.6, .orange) }
            if role == .geisha { part(center, y + 8, width, 2, .orange, .slab) }
            if role == .samurai { part(center, y + 8, width, 2, .dark, .slab) }

            let head: CGFloat = 9.1
            part(lean, y, head, head, face)
            eyes(lean + 0.45, y + 0.8, spacing: 1.65, closed: sleepy || f == 1)
            accessories(f, x: lean, y: y, sleepy: sleepy, reach: reach, fallen: fallen)
        }
    }

    private func accessories(_ f: Int, x lean: CGFloat, y: CGFloat, sleepy: Bool, reach: CGFloat, fallen: Bool) {
        switch role {
        case .pupil:
            part(lean, y - 3.4, 8, 3.6, .orange)
            part(lean + 0.4, y - 2.2, 11.5, 1.2, .orange, .slab)
            switch variant {
            case 0:
                let gum: CGFloat = [0, 0, 2, 4, 6.5, 1.5, 0.8][f]
                if gum > 0 { part(4.5, y + 3, gum, gum, .pink) }
            case 2:
                let ball: CGFloat = [-4, -3, -6, -10, -14, -10, -6][f]
                part(9, ball, 4.4, 4.4, .white)
                mark(9, ball, 1.5, 1.5)
            case 3 where sleepy:
                part(5, y - 1, 1.3, 1.3, .sky)
                part(7, y - CGFloat(f), 2.1, 2.1, .sky)
            case 4:
                part(0, y + 6.5, 7, 4, .dark, .slab)
                mark(f.isMultiple(of: 2) ? -0.5 : 0.5, y + 6.5, 3, 1.6, white: true)
            default: break
            }
        case .salaryman:
            part(lean, y - 2.7, 9.5, 1.7, .dark, .slab)
            if f < 3 {
                for side: CGFloat in [-1, 1] {
                    part(side * CGFloat(5 - f * 2), y + 6, 2.6, 2.6, .white)
                }
            } else if reach > 0 && variant != 0 && !fallen {
                let x = lean * 0.5 + 8
                part(x, -12 - reach, variant == 4 ? 6 : 3.5, 4, variant == 1 ? .orange : .dark, .slab)
                part(x, -14 - reach, 3.3, 1.5, .white)
            }
        case .cheerleader:
            part(-4, y - 2.5, 3.6, 3.6, .pink)
            part(-1.5, y - 3.5, 3.3, 3.3, .pink)
        case .geisha:
            part(lean, y - 4, 5.5, 3.5, .dark)
            part(lean + 2.8, y - 3, 2.5, 2.5, .pink)
            transformed([ -5, -4, -3, 0, 4, 6 ][f], y + 6) {
                for i in -2...2 {
                    let a = CGFloat(i) * (f == 0 ? 0.08 : 0.34)
                    bar(0, 0, sin(a) * 6, -cos(a) * 6, 1.65, i.isMultiple(of: 2) ? .orange : .white)
                }
            }
        case .samurai:
            part(lean, y - 2.8, 11.5, 3.8, .dark, .slab)
            for side: CGFloat in [-1, 1] {
                bar(lean, y - 2, lean + side * 4.8, y - 4.8, 1.35, .orange)
            }
            let blade: CGFloat = [-1.14, -1.55, -2, -0.7, 0, 0.48][f]
            transformed(5.2, -6.2, angle: blade) {
                part(4.5, 0, 8, 1.5, .white, .slab)
                part(0, 0, 1.4, 4, .orange, .slab)
            }
        case .angel:
            part(0, y - 5.7, 8.4, 1.45, .orange)
        default: break
        }
    }
}

extension CrowdArt {
    // Keep every wing tip, flag stripe and lotus petal on the same grid
    // as the original cast. Outline the light pixels against the wallpaper.
    func silhouette(_ frame: Int) {
        let rows = role.sprite(variant, frame).rows
        let dark: String
        switch role {
        case .mecha: dark = variant == 0 ? "KDNBRU" : "KDF"
        case .buddha: dark = "KNHRO"
        default: dark = "KDURJ"
        }
        ctx.translateBy(x: -CGFloat(rows[0].count) / 2, y: 0)
        for outline in [true, false] {
            for (y, row) in rows.enumerated() {
                for (x, color) in row.enumerated() where color != "." {
                    let rect = CGRect(x: x, y: y, width: 1, height: 1)
                    ctx.setFillColor(outline || dark.contains(color) ? CGColor.black : CGColor.white)
                    ctx.fill(outline ? rect.insetBy(dx: -0.5, dy: -0.5) : rect)
                }
            }
        }
    }

    func dragon(_ f: Int) {
        let path = Spectator.orbit(f)
        ctx.translateBy(x: -CGFloat(role.canvas().width) / 2, y: 0)
        for i in stride(from: 98, through: 0, by: -4) {
            let p = path(i)
            let x = CGFloat(p.x), y = CGFloat(p.y)
            let size = min(CGFloat(105 - i) * 0.33, 6.5 + CGFloat(p.depth))
            if i % 8 == 2 { part(x, y - size/2, 2.7, 3.8, .orange) }
            part(x, y, size + 0.8, size, i % 8 == 2 ? .lime : .aqua)
        }
        let head = path(0)
        transformed(CGFloat(head.x), CGFloat(head.y)) {
            if head.depth < 0 { ctx.scaleBy(x: -1, y: 1) }
            for side: CGFloat in [-1, 1] {
                bar(3 * side, -4, 4 * side + 3, -10, 2.2, .orange)
                part(6 * side, -3, 4.6, 5.4, .aqua)
            }
            part(0, -1, 14, 13, .lime)
            for x: CGFloat in [-4, 1] {
                part(x, -2, 4.2, 4.8, .white)
                mark(x - 0.8, -2, 1.7, 2)
            }
            part(-4, 4, 11, 5.4, .aqua)
            eyes(-5, 3.5, spacing: 2.1)
            let breath = (f + 5) % 12
            if breath < 6 {
                for i in 0...min(breath, 5 - breath) {
                    let x = -12 - CGFloat(i) * 4
                    part(x, 5, 5.5, 3.6 + CGFloat(i), .orange)
                    part(x, 5, 2.7, 1.7, .white)
                }
            }
        }
    }
}
