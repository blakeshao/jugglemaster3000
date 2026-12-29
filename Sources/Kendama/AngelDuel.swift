import QuartzCore

/// One pair of archers. Bows ride on the mirrored sprites, while the
/// projectile travels in crowd coordinates, independently of either wingbeat.
final class AngelDuel {
    private let bows = [CALayer(), CALayer()]
    let projectile = CALayer()

    private static let arrow = """
    .........Y...
    CC.......YYW.
    .BCWWWWWWZYYW
    CC.......YYW.
    .........Y...
    """
    private static let shaft = arrow.split(separator: "\n").map { Array($0) }
    private static let flashes = [2, 4, 1].map { radius -> [[Character]] in
        var art = DotGrid(9, 9)
        for i in -radius...radius {
            let color: Character = abs(i) == radius ? "Y" : "W"
            art.rows[4][4+i] = color
            art.rows[4+i][4] = color
            if abs(i) < radius - 1 {
                art.rows[4+i][4+i] = "Z"
                art.rows[4+i][4-i] = "Z"
            }
        }
        return art.rows
    }

    // Rest, nock, draw, full draw, release. The string follows the hand.
    private static let nocks = [6, 4, 2, 0, 7]
    private static let poses = nocks.enumerated().map { index, nock -> [[Character]] in
        var art = DotGrid(17, 13)
        for y in 0...12 {
            let x = nock + Int((Double(6 - nock) * Double(abs(6 - y)) / 6).rounded())
            art.rows[y][x] = "A"
        }
        art.stamp("Y\n.ZY\n...Y\n....Z\n....Y\n.....Y\n.....Z\n.....Y\n....Y\n....Z\n...Y\n.ZY\nY", 6, 0)
        art.stamp("WWWSSSSSS", 3, 7)
        if (1...3).contains(index) {
            art.stamp(arrow, nock, 4)
            art.stamp("SS", nock, 7)
        } else {
            art.stamp("SS", 0, 7)
        }
        return art.rows
    }

    // All three pairs share one small set of images per style.
    private static let artwork = CrowdStyle.allCases.map { style in
        let bows: [CGImage]
        if style == .aero || style == .blocks {
            let archer = CrowdModel(role: .angel, variant: 0, style: style)
            bows = nocks.indices.map { archer.bow(frame: $0) }
        } else {
            bows = poses.map(style.effect)
        }
        return (poses: bows, arrow: style.effect(shaft), flashes: flashes.map(style.effect))
    }

    var style: CrowdStyle

    init(left: CALayer, right: CALayer, style: CrowdStyle) {
        self.style = style
        for (actor, bow) in zip([left, right], bows) {
            bow.contentsScale = 2
            bow.bounds.size = CGSize(width: 17 * 2.5, height: 13 * 2.5)
            bow.anchorPoint = CGPoint(x: 2.5 / 17, y: 0.5)
            bow.position = CGPoint(x: actor.bounds.midX + 5, y: actor.bounds.midY - 7.5)
            actor.addSublayer(bow)
        }
        projectile.contentsScale = 2
        projectile.name = "Angel arrow"
        projectile.zPosition = 140
    }

    /// Four draw ticks, seven in flight and three for the spark.
    func sync(tick: Int, in layer: CALayer, position: (Int, Int) -> CGPoint) {
        let art = Self.artwork[style.rawValue]
        let shooter = max(0, tick) / 14 % 2
        let frame = tick < 0 ? -1 : tick % 14
        let sign: CGFloat = shooter == 0 ? 1 : -1
        // Sample both ends at their actual event times. Reconstructing the
        // arc from the clock also works after skipped display callbacks.
        let start = position(shooter, 4 - frame)
        let end = position(1 - shooter, 11 - frame)
        let dx = end.x - start.x - 48 * sign
        let dy = end.y - start.y
        let rise = abs(dx) * 0.085
        let aim = atan2(dy + 4 * rise, abs(dx))
        for (i, bow) in bows.enumerated() {
            let active = i == shooter && (0...5).contains(frame)
            let pose = active ? min(4, frame + 1) : 0
            bow.contents = art.poses[pose]
            let angle = active ? aim + (frame == 4 ? 0.16 : 0) : -0.32
            bow.setAffineTransform(CGAffineTransform(rotationAngle: angle))
        }

        guard frame >= 4 else {
            projectile.removeFromSuperlayer()
            return
        }
        if projectile.superlayer == nil { layer.addSublayer(projectile) }
        let image: CGImage
        let angle: CGFloat
        if frame < 11 {
            let t = CGFloat(frame - 4) / 7
            image = art.arrow
            angle = atan2(dy + 4 * rise * (1 - 2 * t), dx)
            projectile.position = CGPoint(x: start.x + sign * 27 + dx * t,
                                          y: start.y - 7.5 + dy * t + 4 * rise * t * (1 - t))
        } else {
            image = art.flashes[frame - 11]
            angle = 0
            projectile.position = CGPoint(x: end.x - sign * 21, y: end.y - 7.5)
        }
        projectile.contents = image
        projectile.bounds.size = CGSize(width: CGFloat(image.width) / 2, height: CGFloat(image.height) / 2)
        projectile.setAffineTransform(CGAffineTransform(rotationAngle: angle))
    }
}
