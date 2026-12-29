import AppKit
import KendamaCore
import SwiftUI

final class SkillGuideWindow: NSWindow {
    init() {
        super.init(contentRect: CGRect(x: 0, y: 0, width: 760, height: 660),
                   styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
                   backing: .buffered, defer: false)
        title = "How to Play"
        toolbarStyle = .unified
        titlebarSeparatorStyle = .none
        backgroundColor = .white
        let bar = NSToolbar(identifier: "SkillGuide")
        bar.displayMode = .iconOnly
        bar.insertItem(withItemIdentifier: .sidebarTrackingSeparator, at: 0)
        toolbar = bar
        isReleasedWhenClosed = false
        appearance = NSAppearance(named: .aqua)
        contentMinSize = CGSize(width: 700, height: 564)
    }

    func show(on screen: NSScreen?) {
        if !isVisible && !isMiniaturized {
            var guideFrame = frame
            if let area = screen?.visibleFrame {
                guideFrame.origin = CGPoint(x: (area.midX - guideFrame.width / 2).rounded(),
                                            y: (area.midY - guideFrame.height / 2).rounded())
            }
            let guide = SkillGuide()
            let split = NSSplitViewController()
            let sidebar = NSHostingController(rootView: SkillSidebar(guide: guide).font(Satoshi.swiftUI(13)))
            let detail = NSHostingController(rootView: SkillDetail(guide: guide).font(Satoshi.swiftUI(13)))
            sidebar.sizingOptions = []
            detail.sizingOptions = []
            let item = NSSplitViewItem(sidebarWithViewController: sidebar)
            item.minimumThickness = 184
            item.maximumThickness = 220
            item.canCollapse = false
            split.addSplitViewItem(item)
            let lesson = NSSplitViewItem(viewController: detail)
            lesson.titlebarSeparatorStyle = .none
            split.addSplitViewItem(lesson)
            contentViewController = split
            // Installing the split view can shrink the window to its minimum size.
            setFrame(guideFrame, display: false)
            split.splitView.setPosition(184, ofDividerAt: 0)
        }
        NSApp.activate()
        makeKeyAndOrderFront(nil)
    }

    override func close() {
        super.close()
        contentViewController = nil  // release the player and stop its display link
    }

    override func cancelOperation(_ sender: Any?) { close() }

    // This menu-bar app has no File menu to handle the standard Close shortcut.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           event.charactersIgnoringModifiers == "w" {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

@Observable private final class SkillGuide {
    static let lessons = [Skill.intro] + Skill.groups.flatMap(\.skills)
    var selected = Skill.intro

    func move(_ direction: MoveCommandDirection) {
        guard direction == .up || direction == .down,
              let index = Self.lessons.firstIndex(where: { $0.id == selected.id }) else { return }
        let next = direction == .up ? index - 1 : index + 1
        if Self.lessons.indices.contains(next) { selected = Self.lessons[next] }
    }
}

private struct SkillSidebar: View {
    let guide: SkillGuide

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    row(Skill.intro, icon: Image(systemName: "hand.tap"))
                    ForEach(Skill.groups, id: \.title) { group in
                        Text(group.title)
                            .font(Satoshi.swiftUI(11, .bold))
                            .foregroundStyle(.secondary)
                            .padding(.leading, 6)
                            .padding(.top, 16)
                            .frame(height: 32)
                        ForEach(group.skills) { skill in
                            row(skill, icon: Image(nsImage: AppDelegate.kendamaGlyph))
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
            }
            .focusable()
            .focusEffectDisabled()
            .onMoveCommand { direction in
                guide.move(direction)
                proxy.scrollTo(guide.selected.id)
            }
        }
        .environment(\.colorScheme, .light)
    }

    private func row(_ skill: Skill, icon: Image) -> some View {
        let selected = guide.selected.id == skill.id
        return Button { guide.selected = skill } label: {
            HStack(spacing: 6) {
                icon.renderingMode(.template).font(.system(size: 16)).frame(width: 22)
                Text(skill.name).font(Satoshi.swiftUI(13, .medium)).lineLimit(1)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
            .foregroundStyle(selected ? Color(nsColor: .systemBlue) : .primary)
            .background(.black.opacity(selected ? 0.045 : 0), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .id(skill.id)
    }
}

private struct SkillDetail: View {
    let guide: SkillGuide

    var body: some View {
        Lesson(skill: guide.selected).id(guide.selected.id)
            .tint(.gray)
            .environment(\.colorScheme, .light)
    }
}

private struct Lesson: View {
    let skill: Skill
    @State private var playback: Playback

    init(skill: Skill) {
        self.skill = skill
        _playback = State(initialValue: Playback(skill))
    }
    private var intro: Bool { skill.id == Skill.intro.id }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(skill.name).font(Satoshi.swiftUI(22, .bold))
            VStack(spacing: 0) {
                Preview(skill: skill, playback: playback)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background { PreviewDotGrid() }
                Transport(playback: playback, skill: skill)
            }
            if intro {
                BasicControls(playback: playback)
            } else {
                CueStrip(skill: skill, playback: playback)
                Text(skill.tip).font(Satoshi.swiftUI(15)).lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 60, alignment: .topLeading)
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 24)
        .padding(.top, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.white)
    }
}

private struct PreviewDotGrid: View {
    var body: some View {
        Canvas { context, size in
            let spacing: CGFloat = 24
            let startX = (size.width - 12).truncatingRemainder(dividingBy: spacing) / 2 + 6
            let startY = (size.height - 12).truncatingRemainder(dividingBy: spacing) / 2 + 6
            var dots = Path()
            for x in stride(from: startX, to: size.width - 5, by: spacing) {
                for y in stride(from: startY, to: size.height - 5, by: spacing) {
                    dots.addEllipse(in: CGRect(x: x - 1, y: y - 1, width: 2, height: 2))
                }
            }
            context.fill(dots, with: .color(.black.opacity(0.14)))
        }
        .accessibilityHidden(true)
    }
}

private struct Keycap: View {
    let key: String
    let active: Bool
    init(_ key: String, active: Bool = false) { self.key = key; self.active = active }
    var body: some View {
        Text(key)
            .font(Satoshi.swiftUI(13, .bold))
            .padding(.horizontal, 9)
            .frame(minWidth: 32, minHeight: 25)
            .foregroundStyle(active ? Color.white : .primary)
            .background(active ? Color(white: 0.32) : Color(nsColor: .controlBackgroundColor),
                        in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.separator))
    }
}

private struct BasicControls: View {
    let playback: Playback

    var body: some View {
        let frame = playback.frame
        let step = Skill.basics.last { $0.frame < frame && $0.caption != nil }
        let cue = Skill.basics.last { $0.frame < frame && $0.input != .slideLeft && $0.input != .slideRight }
        let active = cue.flatMap { frame - $0.frame <= 48 || $0.input == .hold ? $0.input : nil }

        Text(step?.caption ?? playback.skill.tip)
            .fixedSize(horizontal: false, vertical: true)
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
            GridRow {
                Keycap("W", active: active == .hold || active == .pop)
                Text("Hold, release to pop")
                Keycap("S", active: active == .yank)
                Text("Yank onto spike")
            }
            GridRow {
                HStack(spacing: 4) {
                    Keycap("A", active: active == .left)
                    Keycap("D", active: active == .right)
                }
                Text("Turn left / right")
                Keycap("Space", active: active == .flip)
                Text("Flip the handle")
            }
            GridRow {
                Keycap("Q", active: active == .swap)
                Text("Switch grips")
                Keycap("R", active: active == .reset)
                Text("Reset in hand")
            }
            GridRow {
                Keycap("Click", active: active == .pickUp || active == .drop)
                Text("Pick up / drop")
            }
        }
        .font(Satoshi.swiftUI(13, .medium))
        Divider()
        HStack(spacing: 12) {
            Text("Scroll to turn your wrist.").foregroundStyle(step?.input == .scroll ? .primary : .secondary)
            Text("Option-drag to orbit.").foregroundStyle(step?.input == .orbit ? .primary : .secondary)
            Text("Shift-scroll to adjust depth.").foregroundStyle(step?.input == .depth ? .primary : .secondary)
        }
        .font(Satoshi.swiftUI(12))
    }
}

private struct CueStrip: View {
    let skill: Skill
    let playback: Playback
    var body: some View {
        HStack(spacing: 8) {
            ForEach(skill.cues.indices, id: \.self) { i in
                if i > 0 {
                    Image(systemName: "arrow.right").font(.caption).foregroundStyle(.secondary)
                }
                Keycap(skill.cues[i].input.rawValue, active: playback.cue == i)
            }
        }
    }
}

private struct Transport: View {
    let playback: Playback
    let skill: Skill

    var body: some View {
        @Bindable var playback = playback
        HStack(spacing: 12) {
            Button { playback.playing.toggle() } label: {
                Image(systemName: playback.playing ? "pause.fill" : "play.fill").frame(width: 16)
            }
            .tint(Color(white: 0.25))
            .accessibilityLabel(playback.playing ? "Pause" : "Play")
            .help(playback.playing ? "Pause" : "Play")
            Button {
                playback.frame = skill.start
                playback.playing = true
            } label: { Image(systemName: "arrow.counterclockwise") }
            .tint(Color(white: 0.25))
            .accessibilityLabel("Replay")
            .help("Replay")
            ProgressView(value: Double(playback.frame - skill.start), total: Double(skill.end - skill.start))
                .progressViewStyle(.linear)
                .accessibilityLabel("Playback progress")
            Picker("Playback speed", selection: $playback.slow) {
                Text("0.5×").tag(true)
                Text("1×").tag(false)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .fixedSize()
        }
        .padding(.horizontal, 12)
        .frame(height: 44)
        .modifier(PlaybackGlass())
    }
}

private struct PlaybackGlass: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content.glassEffect(.regular, in: Capsule())
        } else {
            content.background(.regularMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(.separator))
        }
    }
}

@Observable private final class Playback {
    var playing = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    var slow = true
    let skill: Skill
    var frame: Int
    var cue: Int? {
        skill.cues.lastIndex { $0.frame < frame && frame - $0.frame < 38 }
    }

    init(_ skill: Skill) {
        self.skill = skill
        frame = skill.start
    }
}

private struct Preview: NSViewRepresentable {
    let skill: Skill
    let playback: Playback

    func makeNSView(context: Context) -> DemoView { DemoView(skill, playback) }
    func updateNSView(_ view: DemoView, context: Context) {
        view.paused = !playback.playing
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DemoView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 440, height: proposal.height ?? 280)
    }
    static func dismantleNSView(_ view: DemoView, coordinator: ()) { view.stop() }
}

private final class DemoView: NSView {
    private let scene = CharmScene(scale: 1, contentsScale: 1, style: Skin.all[Skin.defaultIndex])
    private let playback: Playback
    private var demo: SkillDemo
    private var link: CADisplayLink?
    private var remainder = 0.0
    var paused = false { didSet { link?.isPaused = paused } }

    init(_ skill: Skill, _ playback: Playback) {
        self.playback = playback
        demo = SkillDemo(skill)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.addSublayer(scene.root)
        layer?.masksToBounds = true
    }
    required init?(coder: NSCoder) { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stop()
        guard window != nil else { return }
        let link = displayLink(target: self, selector: #selector(tick(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60)
        link.isPaused = paused
        link.add(to: .main, forMode: .common)
        self.link = link
        needsLayout = true
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    override func layout() {
        super.layout()
        render(dt: 0)
    }

    @objc private func tick(_ link: CADisplayLink) {
        guard playback.playing, window?.occlusionState.contains(.visible) == true else { return }
        let dt = min(link.targetTimestamp - link.timestamp, 0.05)
        remainder += dt * (playback.slow ? 60 : 120)
        let steps = Int(remainder)
        remainder -= Double(steps)
        let skill = demo.skill
        var next = playback.frame + steps
        if next >= skill.end { next = skill.start }
        if next < demo.frame {
            demo = SkillDemo(skill)
            scene.resetGrip()
        }
        demo.advance(to: next)
        playback.frame = next
        render(dt: dt)
    }

    private func render(dt: Double) {
        guard let window, bounds.width > 0, bounds.height > 0 else { return }
        // Use the same framing throughout a throw so the player can see
        // how the hand moves relative to the ball. Include the slack cord.
        scene.yaw = demo.yaw
        let range = demo.skill.view
        let offset = (range.lowerBound + range.upperBound) / 2
        scene.scale = min(bounds.height / (range.upperBound - range.lowerBound), bounds.width / 420)
        scene.contentsScale = window.backingScaleFactor
        let grip = SkillDemo.startGrip * 1000
        let origin = CGPoint(x: (grip.x * scene.scale - bounds.midX).rounded(),
                             y: ((grip.y + offset) * scene.scale - bounds.midY).rounded())
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        scene.root.frame = bounds
        scene.root.bounds = CGRect(origin: origin, size: bounds.size)
        CATransaction.commit()
        scene.sync(demo.world, dt: dt, viewport: scene.root.bounds)
    }
}
