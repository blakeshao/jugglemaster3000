import AppKit
import KendamaCore
import QuartzCore

enum MeterStyle {
    static let kleinBlue = NSColor(srgbRed: 0, green: 47 / 255, blue: 167 / 255, alpha: 1) // #002FA7

    static func apply(to layer: CALayer) {
        layer.cornerRadius = 19
        layer.cornerCurve = .continuous
        let opaque = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        layer.backgroundColor = NSColor(white: 0.99, alpha: opaque ? 1 : 0.92).cgColor
        layer.borderColor = NSColor(white: 1, alpha: 0.85).cgColor
        layer.borderWidth = 1
        layer.shadowColor = NSColor.black.cgColor
        layer.shadowOpacity = 0.16
        layer.shadowOffset = CGSize(width: 0, height: -3)
        layer.shadowRadius = 10
    }
}

/// A non-interactive timing strip beside the hand, while charging or popping.
final class TrickMeter: CALayer {
    let comboLabel = ComboLabel()
    let crowd = ComboCrowd()
    private let chargeBar = CALayer()
    private let windows = CALayer()
    private let strikeBar = CALayer()
    private let yankBar = CALayer()
    private let swapBar = CALayer()
    private let marker = CALayer()
    private let label = CATextLayer()
    private let landingHint = CATextLayer()
    private var practiceSide: CGFloat = 1
    private let trackWidth: CGFloat = 192
    private let inset: CGFloat = 16
    private let trackY: CGFloat = 11
    private let thickness: CGFloat = 2

    override init() {
        super.init()
        bounds = CGRect(x: 0, y: 0, width: trackWidth + 2 * inset, height: 58)
        MeterStyle.apply(to: self)
        label.font = Satoshi.font(12, .bold)
        label.fontSize = 12
        label.foregroundColor = NSColor(white: 0.12, alpha: 1).cgColor
        label.alignmentMode = .center
        addSublayer(label)
        landingHint.frame = CGRect(x: 0, y: 18, width: bounds.width, height: 15)
        landingHint.font = Satoshi.font(11, .medium)
        landingHint.fontSize = 11
        landingHint.alignmentMode = .center
        landingHint.foregroundColor = NSColor(white: 0.34, alpha: 1).cgColor
        addSublayer(landingHint)
        windows.frame = bounds
        addSublayer(windows)
        chargeBar.cornerRadius = thickness / 2
        addSublayer(chargeBar)
        func segment(_ bar: CALayer, _ start: CGFloat, _ end: CGFloat, _ color: NSColor) {
            bar.backgroundColor = color.cgColor
            bar.frame = CGRect(x: inset + start * trackWidth, y: trackY, width: (end - start) * trackWidth, height: thickness)
            bar.cornerRadius = thickness / 2
            windows.addSublayer(bar)
        }
        let track = CALayer()
        track.frame = CGRect(x: inset, y: trackY, width: trackWidth, height: thickness)
        track.backgroundColor = NSColor(white: 0, alpha: 0.115).cgColor
        track.cornerRadius = thickness / 2
        insertSublayer(track, below: windows)
        let strike = KendamaWorld.strikeWindow
        segment(strikeBar, strike.lowerBound, strike.upperBound, .systemOrange)
        segment(CALayer(), KendamaWorld.cushionStart, 1, .systemMint)
        // Both options overlap the strike, so they share a second line.
        func cue(_ bar: CALayer, _ window: ClosedRange<Double>, _ color: NSColor) {
            bar.frame = CGRect(x: inset + window.lowerBound * trackWidth, y: trackY - 3,
                               width: (window.upperBound - window.lowerBound) * trackWidth, height: 1.5)
            bar.backgroundColor = color.cgColor
            bar.cornerRadius = 0.75
            windows.addSublayer(bar)
        }
        cue(yankBar, KendamaWorld.yankWindow, .systemPurple)
        cue(swapBar, KendamaWorld.swapWindow, .systemCyan)
        marker.bounds = CGRect(x: 0, y: 0, width: 5, height: 10)
        marker.cornerRadius = 2.5
        marker.backgroundColor = NSColor(white: 0.16, alpha: 1).cgColor
        marker.borderWidth = 1
        marker.borderColor = NSColor.white.cgColor
        addSublayer(marker)
        isHidden = true
    }

    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { nil }

    func sync(_ world: KendamaWorld, charge: Double?, pointer: Vec2, scale: CGFloat,
              contentsScale: CGFloat, screen: CGRect, now: CFTimeInterval, tutorial: Tutorial? = nil) {
        let progress = world.popProgress
        isHidden = tutorial != nil || (progress == nil && charge == nil)
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        comboLabel.sync(count: world.comboCount, moves: world.comboText, scale: contentsScale, now: now,
                        reduceMotion: reduced)
        let unit = 1000 * scale
        let x = pointer.x * unit
        _ = crowd.sync(count: world.comboCount, hand: CGPoint(x: x, y: pointer.y * unit),
                       scale: scale, screen: screen, now: now, reduceMotion: reduced)
        guard tutorial != nil || !isHidden || !comboLabel.isHidden else { return }

        // Reserve the burst's full width even before the first catch. New
        // spectators can spread behind the HUD without moving either readout.
        let margin = tutorial == nil ? ComboLabel.width / 2 + 24 : TutorialCard.width / 2 + 12
        let distance = tutorial == nil ? 194 : TutorialCard.width / 2 + 132 * scale
        // Keep the stack on the same side when sliding across the centre.
        if tutorial != nil {
            if x + distance + margin > screen.maxX { practiceSide = -1 }
            if x - distance - margin < screen.minX { practiceSide = 1 }
        }
        let side: CGFloat = tutorial != nil ? practiceSide : (x + distance + margin <= screen.maxX || x <= screen.midX ? 1 : -1)
        let anchorX = max(screen.minX + margin, min(screen.maxX - margin, x + side * distance))
        let halfHeight = bounds.midY + 3
        position = CGPoint(x: anchorX,
                           y: max(screen.minY + halfHeight, min(screen.maxY - halfHeight, pointer.y * unit)))
        if !comboLabel.isHidden {
            let lift = CGFloat(KenDesign.tipY - KenDesign.baseY) * scale / 3
            let height = comboLabel.bounds.height
            let above = frame.maxY + 22
            let ceiling = screen.maxY - height - 22
            let bottom = above < ceiling ? min(above + lift, ceiling) : frame.minY - 22 - height
            comboLabel.position = CGPoint(x: anchorX, y: bottom + height / 2)
        }
        guard !isHidden else { return }
        label.contentsScale = contentsScale
        landingHint.contentsScale = contentsScale
        windows.isHidden = progress == nil
        marker.isHidden = progress == nil
        chargeBar.isHidden = charge == nil
        if let charge {
            chargeBar.backgroundColor = (charge >= 1 ? NSColor.systemMint : MeterStyle.kleinBlue).cgColor
            // While chaining, leave the current strike/catch windows visible.
            chargeBar.frame = CGRect(x: inset, y: progress == nil ? trackY : trackY - 4, width: charge * trackWidth, height: thickness)
        }
        let u = progress ?? 0
        yankBar.isHidden = charge != nil || !world.canYankPop
        strikeBar.isHidden = world.aimingWithBall
        swapBar.isHidden = charge != nil || world.strikeReady || world.aimingAtRim || world.aimingWithBall
            || world.swapQueued || world.yankQueued
        // Keep the landing choice visible while the timed actions change.
        let hint: String
        let ballOptions = "A Lunar · D Small Cup Lunar · E Airplane"
        let kenOption = world.offersBird ? "E  Bird" : "E  Handle Stall"
        if world.swapQueued {
            if let option = world.queuedLanding {
                hint = "\(option.rawValue) after Q"
            } else {
                hint = world.selectingForBall ? ballOptions : kenOption + " after Q"
            }
        } else if progress == nil && world.canLaunchAlternate {
            hint = world.selectingForBall ? ballOptions : kenOption
        } else if world.canSelectLanding {
            switch world.landingOption {
            case .lunar: hint = "A Airplane · D Lighthouse"
            case .smallCupLunar: hint = "A Lighthouse · D Airplane"
            case .airplane: hint = "A Small Cup Lunar · D Lunar · E Cancel"
            case .leftBird, .rightBird: hint = "A / D  Side · E Cancel"
            case .stall: hint = "E  Cancel"
            case nil: hint = world.selectingForBall ? ballOptions : kenOption
            }
        } else {
            hint = ""
        }
        landingHint.isHidden = hint.isEmpty
        if landingHint.string as? String != hint { landingHint.string = hint }
        label.frame = CGRect(x: 0, y: hint.isEmpty ? 24 : 33, width: bounds.width, height: 18)
        let target: String
        switch world.trickGrip {
        case .ball: target = "Lighthouse"
        case .candle: target = "Candle"
        case .handle: target = "Ken"
        }
        let title: String
        if progress == nil {
            title = charge == 1 ? "Full · Release W" : "Hold W · Charge"
        }
        else if world.downspiking { title = "Downspike" }
        else if world.yankQueued { title = world.flippingKen ? "S · After flip" : "S · Yank queued" }
        else if world.swapQueued { title = world.flippingKen ? "Q · After flip" : "Q · On descent" }
        else if let landing = world.landingOption?.rawValue {
            title = u >= KendamaWorld.cushionStart && !world.cushioned ? "\(landing) · X Soften" : landing
        }
        else if world.cushioned { title = "Soft catch" }
        else if u >= KendamaWorld.cushionStart { title = "X  Soften" }
        else if world.strikeReady { title = "Strike" }
        else if !yankBar.isHidden && KendamaWorld.yankWindow.contains(u) {
            title = KendamaWorld.strikeWindow.contains(u) ? "S Yank  ·  F Strike" : "S  Yank"
        }
        else if world.swapReady && !swapBar.isHidden {
            title = KendamaWorld.strikeWindow.contains(u) ? "Q Swap  ·  F Strike" : "\(target)  ·  Q Swap"
        }
        else if KendamaWorld.strikeWindow.contains(u) { title = "F  Strike" }
        else if !yankBar.isHidden && u < KendamaWorld.yankWindow.lowerBound { title = "S · Yank at peak" }
        else if !swapBar.isHidden && u < KendamaWorld.swapWindow.lowerBound {
            title = target + " · Q Swap"
        }
        else { title = target + "   ·   F  /  X" }
        if label.string as? String != title { label.string = title }
        marker.position = CGPoint(x: inset + u * trackWidth, y: trackY + thickness / 2)
    }
}
