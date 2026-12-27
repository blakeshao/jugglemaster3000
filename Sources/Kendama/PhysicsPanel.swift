import AppKit

/// Sliders work without keyboard focus, and refusing it means the keyboard
/// always returns to your own app when the toy lets go of it.
private final class SliderPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// A floating panel of sliders for the physics. Every slider acts on the
/// running simulation immediately and is remembered between launches.
final class PhysicsPanel: NSObject {
    private let panel: NSPanel
    private unowned let controller: CharmController
    private var sliders: [String: NSSlider] = [:]
    private var values: [String: NSTextField] = [:]

    var windowNumber: Int { panel.windowNumber }

    init(controller: CharmController) {
        self.controller = controller
        panel = SliderPanel(contentRect: NSRect(x: 0, y: 0, width: 360, height: 400),
                        styleMask: [.titled, .closable, .utilityWindow, .hudWindow, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        super.init()

        panel.title = "Physics"
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.appearance = NSAppearance(named: .vibrantDark)

        let column = NSStackView()
        column.orientation = .vertical
        column.alignment = .leading
        column.spacing = 5
        column.edgeInsets = NSEdgeInsets(top: 12, left: 16, bottom: 14, right: 16)

        for (index, group) in Knobs.groups.enumerated() {
            let header = NSTextField(labelWithString: group.title.uppercased())
            header.font = .systemFont(ofSize: 10.5, weight: .semibold)
            header.textColor = .secondaryLabelColor
            column.addArrangedSubview(header)
            if index > 0 { column.setCustomSpacing(13, after: column.arrangedSubviews[column.arrangedSubviews.count - 2]) }
            column.setCustomSpacing(6, after: header)
            for knob in group.knobs { column.addArrangedSubview(row(for: knob)) }
        }

        let reset = NSButton(title: "Reset to Defaults", target: self, action: #selector(resetAll))
        reset.bezelStyle = .rounded
        reset.controlSize = .small
        reset.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        let note = NSTextField(labelWithString: "Changes apply as you drag.")
        note.font = .systemFont(ofSize: 10.5)
        note.textColor = .tertiaryLabelColor
        let footer = NSStackView(views: [reset, note])
        footer.orientation = .horizontal
        footer.spacing = 10
        column.setCustomSpacing(14, after: column.arrangedSubviews.last!)
        column.addArrangedSubview(footer)

        column.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        content.addSubview(column)
        NSLayoutConstraint.activate([
            column.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            column.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            column.topAnchor.constraint(equalTo: content.topAnchor),
            column.bottomAnchor.constraint(equalTo: content.bottomAnchor),
        ])
        panel.contentView = content
        panel.setContentSize(column.fittingSize)
        refresh()
    }

    private func row(for knob: Knob) -> NSView {
        let title = NSTextField(labelWithString: knob.title)
        title.font = .systemFont(ofSize: 12)
        title.toolTip = knob.hint
        title.widthAnchor.constraint(equalToConstant: 116).isActive = true

        let slider = NSSlider(value: knob.fallback, minValue: knob.range.lowerBound, maxValue: knob.range.upperBound,
                              target: self, action: #selector(changed(_:)))
        slider.controlSize = .small
        slider.isContinuous = true
        slider.identifier = NSUserInterfaceItemIdentifier(knob.key)
        slider.toolTip = knob.hint
        slider.widthAnchor.constraint(equalToConstant: 150).isActive = true
        sliders[knob.key] = slider

        let value = NSTextField(labelWithString: "")
        value.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)
        value.textColor = .secondaryLabelColor
        value.alignment = .right
        value.widthAnchor.constraint(equalToConstant: 62).isActive = true
        values[knob.key] = value

        let row = NSStackView(views: [title, slider, value])
        row.orientation = .horizontal
        row.spacing = 8
        return row
    }

    /// Brings every slider in line with the controller's current values.
    private func refresh() {
        for knob in Knobs.all {
            let v = controller.knob(knob.key)
            sliders[knob.key]?.doubleValue = v
            values[knob.key]?.stringValue = knob.format(v)
        }
    }

    @objc private func changed(_ sender: NSSlider) {
        guard let key = sender.identifier?.rawValue, let knob = Knobs.byKey[key] else { return }
        controller.setKnob(key, sender.doubleValue)
        values[key]?.stringValue = knob.format(controller.knob(key))
    }

    @objc private func resetAll() {
        controller.resetKnobs()
        refresh()
    }

    func show(on screen: NSScreen?) {
        refresh()
        if !panel.isVisible, !panel.setFrameUsingName("PhysicsPanel"), let visible = (screen ?? NSScreen.main)?.visibleFrame {
            // First time: tuck it into the top-right corner.
            panel.setFrameTopLeftPoint(NSPoint(x: visible.maxX - panel.frame.width - 24, y: visible.maxY - 24))
        }
        panel.setFrameAutosaveName("PhysicsPanel")
        panel.orderFrontRegardless()
    }
}
