import AppKit
import KendamaCore
import QuartzCore

/// During practice a single card replaces the regular timing strip.
final class TutorialCard: CALayer {
    static let width: CGFloat = 212
    private var clickable = false
    private let count = CATextLayer()
    private let title = CATextLayer()
    private let actionText = CATextLayer()
    private let exitText = CATextLayer()
    private let caps = (0..<3).map { _ in CALayer() }
    private let keyLabels = (0..<3).map { _ in CATextLayer() }
    private let arrows = (0..<2).map { _ in CATextLayer() }
    private let track = CALayer()
    private let fill = CALayer()
    private let marker = CALayer()
    let ring = CALayer()

    override init() {
        super.init()
        bounds.size = CGSize(width: Self.width, height: 94)
        MeterStyle.apply(to: self)
        func label(_ layer: CATextLayer, _ frame: CGRect, bold: Bool = false, size: CGFloat = 11) {
            layer.frame = frame
            layer.font = Satoshi.font(size, bold ? .bold : .medium)
            layer.fontSize = size
            layer.alignmentMode = .center
            layer.foregroundColor = NSColor(white: bold ? 0.12 : 0.34, alpha: 1).cgColor
            addSublayer(layer)
        }
        label(count, CGRect(x: 8, y: 67, width: 46, height: 16))
        label(title, CGRect(x: 48, y: 67, width: 116, height: 17), bold: true, size: 12)
        label(exitText, CGRect(x: 158, y: 67, width: 44, height: 16))
        exitText.cornerRadius = 8
        label(actionText, CGRect(x: 6, y: 16, width: 200, height: 16), size: 12)
        for (cap, text) in zip(caps, keyLabels) {
            cap.cornerRadius = 6
            cap.borderWidth = 1
            addSublayer(cap)
            label(text, .zero, bold: true, size: 13)
        }
        for arrow in arrows {
            label(arrow, .zero, size: 13)
            arrow.string = "→"
        }
        track.frame = CGRect(x: 16, y: 10, width: bounds.width - 32, height: 2)
        track.cornerRadius = 1
        track.backgroundColor = NSColor(white: 0, alpha: 0.115).cgColor
        addSublayer(track)
        fill.cornerRadius = 1
        track.addSublayer(fill)
        marker.bounds.size = CGSize(width: 5, height: 10)
        marker.cornerRadius = 2.5
        marker.backgroundColor = NSColor(white: 0.16, alpha: 1).cgColor
        marker.borderWidth = 1
        marker.borderColor = NSColor.white.cgColor
        track.addSublayer(marker)

        ring.bounds.size = CGSize(width: 24, height: 24)
        ring.cornerRadius = 12
        ring.borderWidth = 2.5
        ring.backgroundColor = NSColor.white.withAlphaComponent(0.45).cgColor
        ring.shadowOpacity = 0.25
        ring.shadowRadius = 3
        ring.shadowOffset = .zero
        ring.isHidden = true
        isHidden = true
    }

    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { nil }

    func overExit(_ point: CGPoint) -> Bool {
        !isHidden && clickable && exitText.frame.insetBy(dx: -3, dy: -6)
            .contains(CGPoint(x: point.x - frame.minX, y: point.y - frame.minY))
    }

    private func showKeys(_ prompt: Tutorial.Prompt) {
        let widths: [CGFloat] = prompt.keys.map { $0 == .flip ? 58 : $0 == .pickUp ? 46 : 28 }
        let gap: CGFloat = 22
        var x = bounds.midX - (widths.reduce(0, +) + gap * CGFloat(widths.count - 1)) / 2
        for (i, cap) in caps.enumerated() {
            let text = keyLabels[i]
            cap.isHidden = i >= widths.count
            text.isHidden = cap.isHidden
            if i < arrows.count {
                let arrow = arrows[i]
                arrow.isHidden = i + 1 >= widths.count
                if !arrow.isHidden { arrow.frame = CGRect(x: x + widths[i], y: 40, width: gap, height: 18) }
            }
            guard !cap.isHidden else { continue }
            let down = i == prompt.active
            let done = i < prompt.completed
            let next = i == prompt.completed && prompt.active == nil
            let color = MeterStyle.kleinBlue
            cap.frame = CGRect(x: x, y: down ? 35 : 37, width: widths[i], height: 24)
            text.frame = cap.frame.insetBy(dx: 0, dy: 3.5)
            if text.string as? String != prompt.keys[i].rawValue { text.string = prompt.keys[i].rawValue }
            text.foregroundColor = (down || done ? NSColor.white : NSColor(white: 0.15, alpha: 1)).cgColor
            cap.backgroundColor = (down ? color : done ? NSColor(white: 0.24, alpha: 1) : NSColor.white).cgColor
            cap.borderColor = (next ? color : NSColor(white: 0, alpha: 0.13)).cgColor
            x += widths[i] + gap
        }
    }

    private func showTrack(_ lesson: Tutorial, progress: Double?, charge: Double?) {
        let width = track.bounds.width
        marker.isHidden = progress == nil || lesson.landed
        var range = 0.0...(charge ?? Double(lesson.number) / Double(Tutorial.Step.allCases.count))
        var color = lesson.landed || charge == 1 ? NSColor.systemMint : MeterStyle.kleinBlue
        if let progress, !lesson.landed {
            marker.position = CGPoint(x: progress * width, y: 1)
            switch lesson.step {
            case .yank: range = KendamaWorld.yankWindow; color = .systemPurple
            case .juggle where lesson.pressed < 2: range = KendamaWorld.swapWindow; color = .systemCyan
            default: range = 0...progress
            }
        }
        fill.backgroundColor = color.cgColor
        fill.frame = CGRect(x: width * range.lowerBound, y: 0, width: width * (range.upperBound - range.lowerBound), height: 2)
    }

    func sync(_ lesson: Tutorial, world: KendamaWorld, hand: Vec2, charge: Double?,
              toy: CGPoint, meter: TrickMeter, scale: CGFloat, screen: CGRect, contentsScale: CGFloat, now: Double) {
        clickable = world.grabbed == nil
        isHidden = false
        let prompt = lesson.prompt(world, charge: charge, hand: hand, now: now)
        if self.contentsScale != contentsScale || title.contentsScale != contentsScale {
            self.contentsScale = contentsScale
            for case let label as CATextLayer in sublayers ?? [] { label.contentsScale = contentsScale }
        }
        func write(_ layer: CATextLayer, _ value: String) {
            if layer.string as? String != value { layer.string = value }
        }
        write(count, "\(lesson.number) / \(Tutorial.Step.allCases.count)")
        write(title, lesson.step == .lift ? "Tutorial" : lesson.step.rawValue)
        write(actionText, prompt.text)
        write(exitText, clickable ? "Skip" : "Esc")
        exitText.backgroundColor = clickable ? NSColor(white: 0, alpha: 0.07).cgColor : nil
        showKeys(prompt)
        showTrack(lesson, progress: world.popProgress, charge: charge)

        let unit = 1000 * scale
        ring.isHidden = lesson.target == nil
        if let target = lesson.target {
            ring.position = CGPoint(x: target.x * unit, y: target.y * unit)
            ring.borderColor = (abs(target.x - hand.x) < 0.012 ? NSColor.systemMint : MeterStyle.kleinBlue).cgColor
        }
        let side: CGFloat = toy.x <= screen.midX ? 1 : -1
        let margin = bounds.midX + 12
        var center = clickable ? CGPoint(x: toy.x + side * (bounds.midX + 78 * scale), y: toy.y) : meter.position
        center.x = max(screen.minX + margin, min(screen.maxX - margin, center.x))
        center.y = max(screen.minY + bounds.midY + 8, min(screen.maxY - bounds.midY - 8, center.y))
        position = center
    }
}
