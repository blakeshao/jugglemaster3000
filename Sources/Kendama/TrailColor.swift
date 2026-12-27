import AppKit

/// Opaque sRGB shared by the trail, the symbols and the landing burst.
struct TrailColor: Equatable {
    let rgb: Int

    static let white = TrailColor(0xffffff)
    static let presets: [(name: String, color: TrailColor)] = [
        ("White", .white), ("Ink", TrailColor(0x202438)),
        ("Blue", TrailColor(0x2873ff)), ("Mint", TrailColor(0x33efbd)),
        ("Gold", TrailColor(0xffc23d)), ("Coral", TrailColor(0xff585f)),
        ("Violet", TrailColor(0x995cff))
    ]

    init(_ rgb: Int) {
        self.rgb = (0...0xffffff).contains(rgb) ? rgb : 0xffffff
    }

    init?(_ color: NSColor) {
        guard let color = color.usingColorSpace(.sRGB) else { return nil }
        func byte(_ value: CGFloat) -> Int { Int((min(1, max(0, value)) * 255).rounded()) }
        rgb = byte(color.redComponent) << 16 | byte(color.greenComponent) << 8 | byte(color.blueComponent)
    }

    var components: SIMD3<Float> {
        SIMD3(Float(rgb >> 16), Float(rgb >> 8 & 255), Float(rgb & 255)) / 255
    }

    var nsColor: NSColor {
        let c = components
        return NSColor(srgbRed: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: 1)
    }

    var swatch: NSImage {
        NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
            let sample = NSBezierPath(rect: rect.insetBy(dx: 1, dy: 1))
            nsColor.setFill()
            sample.fill()
            NSColor.labelColor.withAlphaComponent(0.25).setStroke()
            sample.stroke()
            return true
        }
    }
}
