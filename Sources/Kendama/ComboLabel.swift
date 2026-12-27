import AppKit
import QuartzCore

/// The burst and its caption share one backing store. Only a new score or
/// display scale needs fresh artwork; the shake moves the whole layer.
final class ComboLabel: CALayer {
    private(set) var count = 0
    private(set) var moves = ""
    private var hitTime: CFTimeInterval?
    /// The artwork is laid out at full size, then drawn at three quarters.
    private static let size: CGFloat = 0.75
    static let width: CGFloat = 216 * size
    private let captionFont = NSFont.systemFont(ofSize: 12, weight: .bold)
    private let ink = CGColor(gray: 0.38, alpha: 1)
    private let mid = CGColor(gray: 0.74, alpha: 1)
    private let paper = NSColor(white: 0.96, alpha: 1)
    private var lines: [String] = []

    override init() {
        super.init()
        isHidden = true
    }

    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { nil }

    func sync(count: Int, moves: String, scale: CGFloat, now: CFTimeInterval, reduceMotion: Bool) {
        if count == 0 && isHidden { return }
        isHidden = count == 0
        if isHidden || reduceMotion {
            hitTime = nil
            setAffineTransform(.identity)
        } else if count > self.count {
            hitTime = now
        }

        if count != self.count || moves != self.moves || scale != contentsScale {
            self.count = count
            self.moves = moves
            guard !isHidden else { return }
            contentsScale = scale
            // Wrap at move boundaries, keeping qualifiers like "Double" with the move.
            lines = []
            for move in moves.components(separatedBy: " → ") {
                if let last = lines.last, width(last + " → " + move) <= 188 {
                    lines[lines.count - 1] += " → " + move
                } else {
                    lines.append(lines.isEmpty ? move : "→ " + move)
                }
            }
            bounds.size = CGSize(width: Self.width, height: (130 + 15 * CGFloat(lines.count)) * Self.size)
            setNeedsDisplay()
        }
        guard let hitTime else { return }
        // A short wind-up on entry, then the same decaying kick for every hit.
        let age = now - hitTime
        let windup = count == 1 ? 0.055 : 0.025
        let t = max(0, (age - windup) / 0.23)
        if t >= 1 {
            self.hitTime = nil
            setAffineTransform(.identity)
            return
        }
        let start = count == 1 ? 0.35 : 0.94
        let pop = age < windup ? start + (1.12 - start) * age / windup : 1 + 0.12 * pow(max(0, 1 - 2 * t), 2)
        let kick = cos(t * 5 * .pi) * pow(1 - t, 2)
        setAffineTransform(CGAffineTransform(translationX: 6 * Self.size * kick, y: -2 * Self.size * kick)
            .rotated(by: 0.075 * kick).scaledBy(x: pop, y: pop))
    }

    private func width(_ text: String) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: captionFont]).width
    }

    override func draw(in ctx: CGContext) {
        ctx.translateBy(x: bounds.midX, y: bounds.maxY - 66 * Self.size)
        ctx.scaleBy(x: Self.size, y: Self.size)
        ctx.setLineJoin(.round)

        // Uneven, nested spikes with a light keyline for dark desktops.
        let burst = CGMutablePath()
        let tips: [(CGFloat, CGFloat)] = [
            (-99, -3), (-67, 10), (-88, 29), (-65, 30), (-84, 54), (-37, 40),
            (-41, 60), (-16, 43), (0, 64), (16, 43), (42, 61), (37, 42),
            (78, 57), (66, 38), (86, 38), (65, 14), (99, 4), (68, -7),
            (90, -22), (67, -23), (81, -49), (42, -40), (40, -54), (16, -45),
            (11, -61), (-9, -48), (-24, -59), (-32, -45), (-65, -57), (-61, -40),
            (-91, -46), (-70, -21), (-89, -20), (-66, -10)
        ]
        burst.addLines(between: tips.map { CGPoint(x: $0.0, y: $0.1) })
        burst.closeSubpath()
        ctx.addPath(burst)
        ctx.setStrokeColor(paper.cgColor)
        ctx.setLineWidth(3)
        ctx.setFillColor(ink)
        ctx.drawPath(using: .fillStroke)
        ctx.saveGState()
        ctx.scaleBy(x: 0.86, y: 0.86)
        ctx.addPath(burst)
        ctx.setFillColor(mid)
        ctx.fillPath()
        ctx.scaleBy(x: 0.83, y: 0.83)
        ctx.addPath(burst)
        ctx.setFillColor(paper.cgColor)
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.rotate(by: 0.105)
        ctx.setFillColor(ink)
        ctx.fillEllipse(in: CGRect(x: -59, y: 2, width: 75, height: 47))
        ctx.beginPath()
        ctx.addLines(between: [CGPoint(x: 0, y: 21), CGPoint(x: 57, y: 32), CGPoint(x: 0, y: 11)])
        ctx.fillPath()
        lettering("\(count)×", in: CGRect(x: -45, y: 14, width: 48, height: 28), context: ctx)
        lettering("COMBO!", in: CGRect(x: -70, y: -28, width: 140, height: 39), context: ctx)
        ctx.restoreGState()

        ctx.translateBy(x: 0, y: -54)
        let half = ceil(lines.map(width).max() ?? 0) / 2 + 12
        let bottom = CGFloat(-8 - 15 * lines.count)
        ctx.addLines(between: [CGPoint(x: -half, y: bottom), CGPoint(x: half - 6, y: bottom),
                               CGPoint(x: half, y: 0), CGPoint(x: -half + 6, y: 0)])
        ctx.closePath()
        ctx.setFillColor(ink)
        ctx.setLineWidth(2)
        ctx.drawPath(using: .fillStroke)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        for (i, line) in lines.enumerated() {
            (line as NSString).draw(at: CGPoint(x: -width(line) / 2, y: -19 - 15 * CGFloat(i)),
                                    withAttributes: [.font: captionFont, .foregroundColor: paper])
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    /// Fit the ink outlines, so the multiplier keeps its height as digits are added.
    private func lettering(_ text: String, in box: CGRect, context ctx: CGContext) {
        let font = NSFont(name: "Impact", size: 48) ?? NSFont.systemFont(ofSize: 48, weight: .black)
        let characters = Array(text.utf16)
        var glyphs = [CGGlyph](repeating: 0, count: characters.count)
        CTFontGetGlyphsForCharacters(font, characters, &glyphs, glyphs.count)
        let path = CGMutablePath()
        var x: CGFloat = 0
        for glyph in glyphs {
            if let shape = CTFontCreatePathForGlyph(font, glyph, nil) {
                path.addPath(shape, transform: CGAffineTransform(translationX: x, y: 0))
            }
            x += font.advancement(forGlyph: NSGlyph(glyph)).width
        }
        let rect = path.boundingBoxOfPath
        var fit = CGAffineTransform(translationX: box.midX, y: box.midY)
        fit.c = 0.23
        fit = fit.scaledBy(x: box.width / rect.width, y: box.height / rect.height)
                 .translatedBy(x: -rect.midX, y: -rect.midY)
        guard let face = path.copy(using: &fit) else { return }
        ctx.saveGState()
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(5)
        ctx.translateBy(x: 2, y: -3)
        ctx.addPath(face)
        ctx.drawPath(using: .fillStroke)
        ctx.translateBy(x: -2, y: 3)
        ctx.addPath(face)
        ctx.strokePath()
        ctx.setFillColor(paper.cgColor)
        ctx.addPath(face)
        ctx.fillPath()
        ctx.restoreGState()
    }
}
