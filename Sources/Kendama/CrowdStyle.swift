import AppKit

enum CrowdStyle: Int, CaseIterable {
    case dots, aero, blocks, pixel

    var name: String {
        switch self {
        case .dots: return "Colored Dots"
        case .aero: return "Frutiger Aero"
        case .blocks: return "Brutalist Blocks"
        case .pixel: return "Black & White Pixels"
        }
    }

    private static let previews = allCases.map { style in
        NSImage(cgImage: Spectator.dog.image(variant: 0, frame: 0, style: style), size: NSSize(width: 28, height: 22))
    }
    var preview: NSImage { Self.previews[rawValue] }

    // The bows, arrows, lasers and sparks keep their original attachment points.
    func effect(_ rows: [[Character]]) -> CGImage {
        if self == .dots { return Spectator.render(rows) }
        let ctx = CrowdArt.context(width: rows[0].count * 5, height: rows.count * 5)
        let dark = self == .aero ? rgb(0x053b79) : CGColor.black
        let light = self == .blocks ? rgb(0xbcbcbc) : CGColor.white
        for outline in [true, false] {
            for (y, row) in rows.enumerated() {
                for (x, mark) in row.enumerated() where mark != "." {
                    let rect = CGRect(x: 5 * x, y: 5 * (rows.count - y - 1), width: 5, height: 5)
                    ctx.setFillColor(outline ? dark : (mark == "W" ? CGColor.white : light))
                    ctx.fill(outline ? rect.insetBy(dx: -1, dy: -1) : rect)
                }
            }
        }
        return ctx.makeImage()!
    }
}

private func rgb(_ hex: Int) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}

/// Keep the palette names used by the hand-drawn pixel poses.
enum Ink {
    case sky, lime, aqua, violet, white, orange, dark, pink

    var pixel: CGColor {
        switch self {
        case .orange, .dark, .pink: return .black
        default: return .white
        }
    }
}

/// One-bit characters drawn on the original dot grid with a white keyline.
struct CrowdArt {
    let role: Spectator
    let variant: Int
    let ctx: CGContext
    let tint: Ink

    static func context(width: Int, height: Int) -> CGContext {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    }

    init(role: Spectator, variant: Int) {
        self.role = role
        self.variant = variant
        tint = [Ink.sky, .lime, .aqua, .violet, .lime, .sky][variant]
        let size = role.canvas(variant)
        let unit = 2
        ctx = Self.context(width: size.width * unit, height: size.height * unit)
        ctx.translateBy(x: CGFloat(ctx.width) / 2, y: CGFloat(ctx.height))
        ctx.scaleBy(x: CGFloat(unit), y: -CGFloat(unit))
        ctx.setShouldAntialias(false)
        ctx.setLineJoin(.round)
        ctx.setLineCap(.round)
    }

    func image(_ frame: Int) -> CGImage {
        switch role {
        case .dog: dog(frame)
        case .pupil, .salaryman, .cheerleader, .geisha, .samurai, .angel: person(frame)
        case .mecha, .buddha, .trump: silhouette(frame)
        case .dragon: dragon(frame)
        }
        let image = ctx.makeImage()!
        // One white pixel outside the ink keeps ears, feet and props
        // legible against dark wallpapers without smoothing the bitmap.
        let paper = Self.context(width: image.width, height: image.height)
        let box = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        paper.setFillColor(CGColor.white)
        paper.interpolationQuality = .none
        for (dx, dy) in [(0, 1), (1, 0), (0, -1), (-1, 0)] {
            paper.saveGState()
            paper.clip(to: box.offsetBy(dx: CGFloat(dx), dy: CGFloat(dy)), mask: image)
            paper.fill(box)
            paper.restoreGState()
        }
        paper.draw(image, in: box)
        return paper.makeImage()!
    }

    func transformed(_ x: CGFloat, _ y: CGFloat, angle: CGFloat = 0, scale: CGFloat = 1, draw: () -> Void) {
        ctx.saveGState()
        ctx.translateBy(x: x, y: y)
        ctx.rotate(by: angle)
        ctx.scaleBy(x: scale, y: scale)
        draw()
        ctx.restoreGState()
    }

    enum Shape { case round, bell, slab }

    func part(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ ink: Ink, _ shape: Shape = .round) {
        let box = CGRect(x: x - w/2, y: y - h/2, width: w, height: h)
        let path: CGPath
        switch shape {
        case .round: path = CGPath(ellipseIn: box, transform: nil)
        case .slab: path = CGPath(roundedRect: box, cornerWidth: h/4, cornerHeight: h/4, transform: nil)
        case .bell:
            let body = CGMutablePath()
            body.move(to: CGPoint(x: x, y: box.minY))
            body.addQuadCurve(to: CGPoint(x: box.minX, y: y + h * 0.31),
                              control: CGPoint(x: box.minX, y: box.minY))
            body.addCurve(to: CGPoint(x: box.maxX, y: y + h * 0.31),
                          control1: CGPoint(x: box.minX, y: box.maxY + h * 0.06),
                          control2: CGPoint(x: box.maxX, y: box.maxY + h * 0.06))
            body.addQuadCurve(to: CGPoint(x: x, y: box.minY),
                              control: CGPoint(x: box.maxX, y: box.minY))
            body.closeSubpath()
            path = body
        }
        ctx.addPath(path)
        ctx.setFillColor(ink.pixel)
        ctx.setStrokeColor(CGColor.black)
        ctx.setLineWidth(0.5)
        ctx.drawPath(using: .fillStroke)
    }

    func mark(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, white: Bool = false) {
        ctx.setFillColor(white ? CGColor.white : CGColor.black)
        ctx.fill(CGRect(x: x - w/2, y: y - h/2, width: w, height: h))
    }

    func eyes(_ x: CGFloat, _ y: CGFloat, spacing: CGFloat = 2, closed: Bool = false, white: Bool = false) {
        for side: CGFloat in [-1, 1] {
            let size: CGFloat = 0.9
            mark(x + side * spacing, y, closed ? 2 : size, closed ? 0.5 : size, white: white)
        }
    }

    func bar(_ x: CGFloat, _ y: CGFloat, _ toX: CGFloat, _ toY: CGFloat, _ width: CGFloat, _ ink: Ink) {
        let length = hypot(toX - x, toY - y)
        transformed((x + toX)/2, (y + toY)/2, angle: atan2(toY - y, toX - x)) {
            part(0, 0, length + width * 0.65, width, ink, .slab)
        }
    }
}
