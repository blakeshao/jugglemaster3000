import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var controller: CharmController!
    private var statusItem: NSStatusItem!
    private let menu = NSMenu()
    private var selfTest: SelfTest?
    private var guide: SkillGuideWindow?
    private var physicsPanel: PhysicsPanel?

    func applicationDidFinishLaunching(_ notification: Notification) {
        controller = CharmController()
        controller.menuProvider = { [weak self] in
            let contextMenu = NSMenu()
            self?.rebuildMenu(contextMenu)
            return contextMenu
        }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = AppDelegate.kendamaGlyph
        statusItem.button?.toolTip = "JuggleMaster3000"
        menu.delegate = self
        statusItem.menu = menu
        rebuildMenu(menu)

        if CommandLine.arguments.contains("--physics") {
            showPhysics()
            print("panel \(physicsPanel?.windowNumber ?? 0)")
        }
        if CommandLine.arguments.contains("--selftest") {
            selfTest = SelfTest(controller)
            selfTest?.run()
            return
        }
        if physicsPanel == nil && !UserDefaults.standard.bool(forKey: "hasShownTutorial") {
            controller.startTutorial()
            UserDefaults.standard.set(true, forKey: "hasShownTutorial")
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) { rebuildMenu(menu) }

    /// Shared template for the menu bar and guide sidebar.
    static let kendamaGlyph: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.setFill()
            NSBezierPath(ovalIn: NSRect(x: 5.4, y: 10.2, width: 7.2, height: 7.2)).fill()
            NSBezierPath(roundedRect: NSRect(x: 3.2, y: 6.6, width: 11.6, height: 3.2), xRadius: 1.2, yRadius: 1.2).fill()
            let handle = NSBezierPath()
            handle.move(to: NSPoint(x: 7.9, y: 7))
            handle.line(to: NSPoint(x: 8.2, y: 2.6))
            handle.line(to: NSPoint(x: 6.6, y: 1.6))
            handle.line(to: NSPoint(x: 6.6, y: 0.8))
            handle.line(to: NSPoint(x: 11.4, y: 0.8))
            handle.line(to: NSPoint(x: 11.4, y: 1.6))
            handle.line(to: NSPoint(x: 9.8, y: 2.6))
            handle.line(to: NSPoint(x: 10.1, y: 7))
            handle.close()
            handle.fill()
            return true
        }
        image.isTemplate = true
        return image
    }()

    private func item(_ title: String, _ action: Selector, tag: Int = 0, on: Bool = false, key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = self
        i.tag = tag
        i.state = on ? .on : .off
        return i
    }

    private func submenu(_ title: String, _ names: [String], selected: Int, action: Selector) -> NSMenuItem {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for (i, name) in names.enumerated() { sub.addItem(item(name, action, tag: i, on: i == selected)) }
        parent.submenu = sub
        return parent
    }

    private func trailColorMenu(_ selected: TrailColor) -> NSMenuItem {
        let parent = NSMenuItem(title: "Trail Color", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for (name, color) in TrailColor.presets {
            let choice = item(name, #selector(pickTrailColor(_:)), tag: color.rgb, on: color == selected)
            choice.image = color.swatch
            sub.addItem(choice)
        }
        sub.addItem(.separator())
        let custom = !TrailColor.presets.contains { $0.color == selected }
        let picker = item("Custom…", #selector(showTrailPicker), on: custom)
        if custom { picker.image = selected.swatch }
        sub.addItem(picker)
        parent.submenu = sub
        return parent
    }

    private func rebuildMenu(_ menu: NSMenu) {
        menu.autoenablesItems = false
        let s = controller.settings
        menu.removeAllItems()
        menu.addItem(item("Stand It Up Here", #selector(standUp(_:))))
        menu.addItem(.separator())
        let skins = submenu("Skin", Skin.all.map(\.name), selected: s.skin, action: #selector(pickSkin(_:)))
        menu.addItem(skins)
        let crowd = submenu("Crowd Style", CrowdStyle.allCases.map(\.name), selected: s.crowdStyle.rawValue,
                            action: #selector(pickCrowdStyle(_:)))
        for (item, style) in zip(crowd.submenu!.items, CrowdStyle.allCases) {
            item.image = style.preview
        }
        menu.addItem(crowd)
        menu.addItem(trailColorMenu(s.trailColor))
        menu.addItem(submenu("Size", Settings.sizes.map(\.name), selected: s.size, action: #selector(pickSize(_:))))
        menu.addItem(.separator())
        menu.addItem(item("Sound", #selector(toggleSound), on: s.sound))
        menu.addItem(.separator())
        if controller.tutorial != nil {
            menu.addItem(item("Restart Tutorial", #selector(startTutorial)))
            menu.addItem(item("End Tutorial", #selector(endTutorial)))
        } else {
            menu.addItem(item("Start Tutorial", #selector(startTutorial)))
        }
        menu.addItem(item("How to Play…", #selector(showHelp)))
        menu.addItem(item("Quit JuggleMaster3000", #selector(quit), key: "q"))
    }

    @objc private func standUp(_ sender: NSMenuItem) {
        controller.standUp(at: sender.representedObject as? CGPoint)
    }
    @objc private func pickSkin(_ sender: NSMenuItem) { controller.setSkin(sender.tag) }
    @objc private func pickSize(_ sender: NSMenuItem) { controller.setSize(sender.tag) }
    @objc private func toggleSound() { controller.toggleSound() }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func pickCrowdStyle(_ sender: NSMenuItem) {
        if let style = CrowdStyle(rawValue: sender.tag) { controller.setCrowdStyle(style) }
    }

    @objc private func pickTrailColor(_ sender: NSMenuItem) {
        let color = TrailColor(sender.tag)
        controller.setTrailColor(color)
        if NSColorPanel.sharedColorPanelExists { NSColorPanel.shared.color = color.nsColor }
    }

    @objc private func showTrailPicker() {
        let panel = NSColorPanel.shared
        panel.showsAlpha = false
        panel.isContinuous = true
        panel.color = controller.settings.trailColor.nsColor
        panel.setTarget(self)
        panel.setAction(#selector(trailColorChanged(_:)))
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
    }

    @objc private func trailColorChanged(_ panel: NSColorPanel) {
        if let color = TrailColor(panel.color) { controller.setTrailColor(color) }
    }

    @objc private func showPhysics() {
        if physicsPanel == nil { physicsPanel = PhysicsPanel(controller: controller) }
        physicsPanel?.show(on: controller.panel.screen)
    }

    @objc private func startTutorial() { controller.startTutorial() }
    @objc private func endTutorial() { controller.endTutorial() }

    @objc private func showHelp() {
        if guide == nil { guide = SkillGuideWindow() }
        guide?.show(on: controller.panel.screen)
    }
}
