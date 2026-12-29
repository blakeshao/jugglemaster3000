import AppKit
import KendamaCore
import QuartzCore

/// Offscreen rendering: a contact sheet of simulated poses (to eyeball the
/// artwork without a display) and the app icon.
enum Snapshot {
    private static func context(width: Int, height: Int) -> CGContext {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    }

    private static func write(_ ctx: CGContext, to path: String) {
        let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }

    private static func hold(_ w: KendamaWorld, origin: Vec2, angle: Double) -> Vec2 {
        w.setKen(origin: origin, angle: angle)
        let grip = w.kenDesignPoint(0, -60)
        w.beginGrab(.ken, at: grip)
        return grip
    }

    /// Exercise the live renderer and mesh picking from several camera angles.
    static func views(to path: String, skins: Bool = false) {
        let beech = Skin.all[Skin.defaultIndex]
        let poses = skins
            ? Skin.all.filter { $0.material != .wood }.map { ($0, -0.65, -0.24) }
            : [(beech, -0.75, -0.18), (beech, 0.0, 0.0), (beech, 1.08, 0.56)]
        let size = CGSize(width: 192, height: 274)
        let ctx = context(width: 576 * poses.count, height: 822)
        ctx.scaleBy(x: 3, y: 3)
        let world = KendamaWorld(minX: 0, maxX: 0.192, floorY: 0.045, stringLength: 0.30)
        world.resetStanding(x: 0.096)
        world.run(seconds: 1)
        let scene = CharmScene(scale: 1, contentsScale: 3, style: beech)
        for (skin, yaw, pitch) in poses {
            scene.style = skin
            scene.yaw = Float(yaw)
            scene.pitch = Float(pitch)
            ctx.setFillColor(skins ? CGColor(srgbRed: 0.88, green: 0.87, blue: 0.85, alpha: 1)
                                   : CGColor(srgbRed: 0.12, green: 0.14, blue: 0.17, alpha: 1))
            ctx.fill(CGRect(origin: .zero, size: size))
            scene.snapshot(world, dt: 1, size: size, into: ctx)
            precondition(scene.hitTest(scene.projectedBall(in: world), in: world) == .ball)
            precondition(scene.hitTest(world.kenOrigin, in: world) == .ken)
            if skins && skin.material == .macbook {
                // Both lower corners of the wide lid and the free end of the
                // adapter are interactive. The gap beside the brick is empty.
                for x in [-0.031, 0.031] {
                    precondition(scene.hitTest(world.kenOrigin + Vec2(x,-0.098), in: world) == .ken)
                }
                let block = scene.projectedBall(in: world)
                precondition(scene.hitTest(block + Vec2(0.018,0.010), in: world) == .ball)
                precondition(scene.hitTest(block + Vec2(0.032,0.010), in: world) == nil)
            } else if skins {
                // Only the pebble crest and the top of the pack reach this high.
                let crest = scene.projectedBall(in: world) + Vec2(-0.006, 0.033)
                precondition((scene.hitTest(crest, in: world) == .ball) == (skin.material == .pebble || skin.material == .remote))
                // The remote has a wider midsection than the other grips.
                let pad = world.kenOrigin + Vec2(-0.014, -0.044)
                precondition((scene.hitTest(pad, in: world) == .ken) == (skin.material == .remote))
                // Outside the round tama, inside the block's projected corner.
                let corner = scene.projectedBall(in: world) + Vec2(0.032, 0.020)
                precondition((scene.hitTest(corner, in: world) == .ball) == (skin.material == .concrete))
                let foot = world.kenOrigin + Vec2(0.020, -0.099)
                precondition((scene.hitTest(foot, in: world) == .ken) == (skin.material == .concrete))
                // Only the steel grip narrows below 7.5 mm here.
                let grip = world.kenOrigin + Vec2(0, -0.036)
                precondition(scene.hitTest(grip, in: world) == .ken)
                precondition((scene.hitTest(grip + Vec2(0.0075, 0), in: world) == nil) == (skin.material == .steel))
                if skin.material == .steel {
                    // The gradual flare is already wider than the neck here.
                    precondition(scene.hitTest(world.kenOrigin + Vec2(0.013, -0.094), in: world) == .ken)
                } else if skin.material == .pebble || skin.cupPhysics == .cross {
                    let arm = world.kenOrigin + Vec2(0.028, 0)
                    precondition(scene.hitTest(arm, in: world) == .ken)
                    precondition(scene.hitTest(arm + Vec2(0, -0.016), in: world) == nil)
                } else if skin.material == .jade {
                    let bead = scene.projectedBall(in: world)
                    precondition(scene.hitTest(bead + Vec2(0.020, 0), in: world) == .ball)
                    precondition(scene.hitTest(bead + Vec2(0.024, 0), in: world) == nil)
                } else if skin.material == .remote {
                    let pack = scene.projectedBall(in: world)
                    precondition(scene.hitTest(pack + Vec2(0.020, 0.027), in: world) == .ball)
                }
            }
            ctx.translateBy(x: size.width, y: 0)
        }
        write(ctx, to: path)
    }

    static func contactSheet(to path: String) {
        let cellW = 440.0, cellH = 470.0, px = 2.0
        let poses: [(String, Int, (CGFloat, CGFloat, CGFloat))] = [
            ("stand", Skin.defaultIndex, (0.16, 0.18, 0.22)), ("bigcup", Skin.defaultIndex, (0.93, 0.92, 0.90)),
            ("hang", Skin.defaultIndex, (0.25, 0.42, 0.52)), ("floor", Skin.defaultIndex, (0.85, 0.88, 0.93)),
            ("front", Skin.defaultIndex, (0.12, 0.12, 0.13)), ("spikeSide", Skin.defaultIndex, (0.55, 0.33, 0.30)),
        ]
        let ctx = context(width: Int(cellW * 3 * px), height: Int(cellH * 2 * px))
        ctx.scaleBy(x: px, y: px)
        for (i, pose) in poses.enumerated() {
            let w = KendamaWorld(minX: 0, maxX: cellW / 1000, floorY: 0.03, stringLength: 0.30)
            let mid = cellW / 2000
            switch pose.0 {
            case "stand":
                w.resetStanding(x: mid)
                w.run(seconds: 1)
            case "bigcup":
                let g = hold(w, origin: Vec2(mid, 0.30), angle: -Double.pi / 2)
                w.setBall(center: w.kenDesignPoint(KenDesign.bigCupCenterX, 0) + Vec2(0, 0.02), angle: 2.3)
                w.resetRope()
                w.run(seconds: 2, hand: g)
            case "hang":
                let g = hold(w, origin: Vec2(mid - 0.05, 0.40), angle: 0.25)
                w.setBall(center: w.kenStringAnchor + Vec2(0.20, -0.20), angle: 0.6)
                w.resetRope()
                w.run(seconds: 0.62, hand: g)
            case "floor":
                w.resetStanding(x: mid - 0.05)
                w.run(seconds: 0.5)
                w.setBody(.ken, pos: w.ken.pos, angle: w.ken.angle, vel: Vec2(0.5, 0), angVel: -5)
                w.run(seconds: 6)
            case "front":
                w.setStringLength(0.15)
                var g = hold(w, origin: Vec2(mid, 0.26), angle: -Double.pi / 2)
                w.setBall(center: w.kenStringAnchor + Vec2(0, -0.18), angle: 0)
                w.resetRope()
                w.run(seconds: 0.5, hand: g)
                for k in 0..<15 {
                    g.y += (k < 7 ? 2.4 : 0.0) / 120
                    w.advance(dt: 1.0 / 120, hand: g)
                }
            default:
                let g = hold(w, origin: Vec2(mid, 0.25), angle: 0.5)
                w.setBall(center: w.kenDesignPoint(0, KenDesign.tipY - BallDesign.bottomY + 0.3), angle: 0.5)
                w.resetRope()
                w.run(seconds: 1.5, hand: g)
            }
            let scene = CharmScene(scale: 1, contentsScale: CGFloat(px), style: Skin.all[pose.1])
            ctx.saveGState()
            ctx.translateBy(x: Double(i % 3) * cellW, y: Double(1 - i / 3) * cellH)
            ctx.clip(to: CGRect(x: 0, y: 0, width: cellW, height: cellH))
            ctx.setFillColor(CGColor(srgbRed: pose.2.0, green: pose.2.1, blue: pose.2.2, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: cellW, height: cellH))
            ctx.setFillColor(CGColor(gray: 0.5, alpha: 0.35))
            ctx.fill(CGRect(x: 0, y: 0, width: cellW, height: 30))
            scene.snapshot(w, dt: 1, size: CGSize(width: cellW, height: cellH), into: ctx)
            ctx.restoreGState()
        }
        write(ctx, to: path)
    }

    /// Twelve consecutive moments of the toy being carried and then jerked
    /// upward, to judge how the string moves.
    static func filmstrip(to path: String) {
        let cellW = 300.0, cellH = 520.0, px = 2.0, cols = 6
        let ctx = context(width: Int(cellW * Double(cols) * px), height: Int(cellH * 2 * px))
        ctx.scaleBy(x: px, y: px)
        let w = KendamaWorld(minX: -1, maxX: 2, floorY: 0.0, stringLength: 0.40)
        var hand = hold(w, origin: Vec2(0.15, 0.30), angle: 0)
        let start = hand
        w.setBall(center: w.kenDesignPoint(0, KenDesign.tipY - BallDesign.bottomY + 0.2), angle: 0)
        w.resetRope()
        w.run(seconds: 1, hand: hand)
        let scene = CharmScene(scale: 1, contentsScale: CGFloat(px), style: Skin.all[Skin.defaultIndex])
        // Second world for the bottom row: ball hanging, then popped upward.
        let w2 = KendamaWorld(minX: -1, maxX: 2, floorY: 0.0, stringLength: 0.34)
        var hand2 = hold(w2, origin: Vec2(0.15, 0.40), angle: -Double.pi / 2)
        w2.setBall(center: w2.kenStringAnchor + Vec2(0, -0.37), angle: 0)
        w2.resetRope()
        w2.run(seconds: 1, hand: hand2)
        var t = 0.0, u = 0.0
        for frame in 0..<(cols * 2) {
            // Top row: swaying side to side. Bottom row: a pull-up into the big cup.
            let world = frame < cols ? w : w2
            for _ in 0..<(frame < cols ? 8 : 7) {
                if frame < cols {
                    t += 1.0 / 120
                    hand = start + Vec2(0.06 * sin(2 * Double.pi * 1.2 * t), 0.015 * sin(2 * Double.pi * 2.4 * t))
                    w.advance(dt: 1.0 / 120, hand: hand)
                } else {
                    u += 1.0 / 120
                    hand2.y += (u < 0.09 ? 2.6 * min(1, u / 0.05) : (u < 0.2 ? -0.5 : 0)) / 120
                    w2.advance(dt: 1.0 / 120, hand: hand2)
                }
            }
            let w = world
            ctx.saveGState()
            ctx.translateBy(x: Double(frame % cols) * cellW, y: Double(1 - frame / cols) * cellH)
            ctx.clip(to: CGRect(x: 0, y: 0, width: cellW, height: cellH))
            let shade: CGFloat = frame % 2 == 0 ? 0.30 : 0.34
            ctx.setFillColor(CGColor(srgbRed: shade, green: shade + 0.05, blue: shade + 0.12, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: cellW, height: cellH))
            scene.snapshot(w, dt: 1.0 / 120, size: CGSize(width: cellW, height: cellH), into: ctx)
            ctx.restoreGState()
        }
        write(ctx, to: path)
    }

    static func icon(to path: String) {
        let size = 1024.0
        let ctx = context(width: Int(size), height: Int(size))
        // macOS icon plate.
        let plate = CGRect(x: 100, y: 100, width: 824, height: 824)
        let shape = CGPath(roundedRect: plate, cornerWidth: 186, cornerHeight: 186, transform: nil)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: CGColor(gray: 0, alpha: 0.35))
        ctx.addPath(shape)
        ctx.setFillColor(CGColor(gray: 0.1, alpha: 1))
        ctx.fillPath()
        ctx.restoreGState()
        ctx.saveGState()
        ctx.addPath(shape)
        ctx.clip()
        let colors = [CGColor(srgbRed: 0.98, green: 0.93, blue: 0.82, alpha: 1), CGColor(srgbRed: 0.93, green: 0.78, blue: 0.58, alpha: 1)] as CFArray
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: [0, 1])!
        ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: plate.maxY), end: CGPoint(x: 0, y: plate.minY), options: [])
        // A rising-sun disc behind the toy.
        ctx.setFillColor(CGColor(srgbRed: 0.86, green: 0.20, blue: 0.16, alpha: 0.16))
        ctx.fillEllipse(in: CGRect(x: 232, y: 260, width: 560, height: 560))

        let scale = 3.5
        let w = KendamaWorld(minX: 0, maxX: size / (1000 * scale), floorY: 0.045, stringLength: 0.2)
        let g = hold(w, origin: Vec2(size / (2000 * scale) - 0.012, 0.145), angle: -0.42)
        w.setBall(center: w.kenDesignPoint(0, KenDesign.tipY - BallDesign.bottomY + 0.3), angle: -0.42)
        w.resetRope()
        w.run(seconds: 1.5, hand: g)
        let scene = CharmScene(scale: CGFloat(scale), contentsScale: 1.6, style: Skin.all[Skin.defaultIndex])
        scene.snapshot(w, dt: 1, size: CGSize(width: size, height: size), into: ctx)
        ctx.restoreGState()
        write(ctx, to: path)
    }
}
