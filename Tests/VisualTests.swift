import AppKit
import SwiftUI

@main
struct VisualTests {
    @MainActor
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        let suite = "DijiangTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = Companion(defaults: defaults)
        let pet = Walker(model: model)
        pet.home()
        pet.refresh()
        let original = pet.panel.frame
        precondition(pet.panel.isVisible && !pet.panel.isOpaque && !pet.panel.isKeyWindow)
        let out = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        func snapshot(_ view: NSView, _ name: String) throws {
            view.layoutSubtreeIfNeeded()
            let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name + ".png"))
            print(name, view.bounds.size)
        }
        try snapshot(pet.view, "pet")
        let dash = NSHostingView(rootView: Dashboard(model: model))
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: dash.fittingSize), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.contentView = dash
        window.center()
        window.orderFrontRegardless()
        func wait(_ seconds: Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
        wait(0.3)
        try snapshot(dash, "dashboard")
        let now = Date()
        for i in 0...65 { model.tick(now: now, uptime: Double(i*60), idle: 0) }
        model.save(Reminder(title: "喝杯水", nextFire: now, repeatRule: .interval(45)))
        model.save(Reminder(title: "下楼走一走", nextFire: now.addingTimeInterval(3600), repeatRule: .weekdays))
        model.save(Reminder(title: "午餐", nextFire: now, repeatRule: .daily))
        wait(0.2)
        try snapshot(dash, "list")
        model.preferences = true
        wait(0.2)
        try snapshot(dash, "preferences")
        model.newReminder()
        wait(0.45)
        guard let sheet = window.attachedSheet?.contentView else { fatalError("No editor sheet") }
        try snapshot(sheet, "editor")
        model.editing = nil
        wait(0.3)
        window.orderOut(nil)
        let card = NSHostingView(rootView: ReminderCard(title: "帝江提醒 · 12:00", message: "工作一会儿了，起来走一走吧。", count: 1, preview: false, action: { _ in }))
        let panel = NSPanel.floating(size: card.fittingSize)
        panel.contentView = card
        panel.center()
        panel.orderFrontRegardless()
        wait(0.2)
        try snapshot(card, "card")
        panel.orderOut(nil)
        wait(3)
        print("Pet bounds", original, pet.panel.frame)
        precondition(pet.panel.screen!.visibleFrame.contains(pet.panel.frame))
        precondition(original.origin != pet.panel.frame.origin)
        model.wandering = false
        pet.refresh()
        let fixed = pet.panel.frame
        wait(0.6)
        precondition(fixed == pet.panel.frame)
        model.hidden = true
        pet.refresh()
        precondition(!pet.panel.isVisible)
        print("Visual tests passed")
    }
}
