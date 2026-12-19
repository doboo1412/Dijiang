import AppKit
import SwiftUI

@main
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private let model = Companion()
    private var pet: Walker!
    private var status: NSStatusItem!
    private var dashboard: NSWindow?
    private var message: NSPanel?
    private var heartbeat: Timer?
    private var previewEnd: Timer?
    private var sleeping: Set<String> = []
    private var liveNotice: UUID?
    private var monitoring = false

    static func main() {
        let app = NSApplication.shared
        let delegate = App()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMainMenu()
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName: "pawprint.fill", accessibilityDescription: tr("帝江", "Dijiang"))
        status.button?.toolTip = tr("帝江 · 提醒与设置", "Dijiang · Reminders & Settings")
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu

        pet = Walker(model: model)
        pet.view.onClick = { [weak self] in self?.showDashboard() }
        pet.view.onMenu = { [weak self] event in
            guard let self else { return }
            let context = NSMenu()
            self.menuNeedsUpdate(context)
            NSMenu.popUpContextMenu(context, with: event, for: self.pet.view)
        }
        pet.onMove = { [weak self] in self?.locateMessage() }
        model.onPetChange = { [weak self] in self?.pet.refresh(); self?.locateMessage() }
        model.onPreview = { [weak self] in self?.preview() }
        model.onAlertChange = { [weak self] notices in self?.show(notices: notices) }

        let nc = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification,
                     NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            nc.addObserver(self, selector: #selector(workspace(_:)), name: name, object: nil)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.poll() }
        timer.tolerance = 0.15
        RunLoop.main.add(timer, forMode: .common)
        heartbeat = timer
        model.rest()
        poll()
        monitoring = true
        if !UserDefaults.standard.bool(forKey: "welcomed") && model.visible.isEmpty {
            UserDefaults.standard.set(true, forKey: "welcomed")
            preview(welcome: true)
        }
    }

    private func poll() {
        guard sleeping.isEmpty else { return }
        // kCGAnyInputEventType is a C macro with the value ~0u.
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState,
                                                           eventType: CGEventType(rawValue: .max)!)
        model.tick(now: Date(), uptime: ProcessInfo.processInfo.systemUptime, idle: idle)
    }

    @objc private func workspace(_ event: Notification) {
        let wasSleeping = !sleeping.isEmpty
        switch event.name {
        case NSWorkspace.willSleepNotification: sleeping.insert("system")
        case NSWorkspace.didWakeNotification: sleeping.remove("system")
        case NSWorkspace.screensDidSleepNotification: sleeping.insert("display")
        case NSWorkspace.screensDidWakeNotification: sleeping.remove("display")
        case NSWorkspace.sessionDidResignActiveNotification: sleeping.insert("session")
        case NSWorkspace.sessionDidBecomeActiveNotification: sleeping.remove("session")
        default: return
        }
        if !sleeping.isEmpty {
            pet.sleeping = true
            hideMessage()
            model.rest()
        } else if wasSleeping {
            pet.sleeping = false
            poll()
            if message == nil { show(notices: model.visible) }
        }
    }

    @objc private func screensChanged() {
        pet?.refresh()
        locateMessage()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if monitoring { showDashboard() }
        return true
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if monitoring { model.syncLogin() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        pet?.savePosition()
        heartbeat?.invalidate()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
    }

    private func setupMainMenu() {
        // The accessory app still needs an Edit menu for standard text-field shortcuts.
        let bar = NSMenu()
        let app = NSMenu()
        app.addItem(withTitle: tr("关闭窗口", "Close window"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        app.addItem(withTitle: tr("退出帝江", "Quit Dijiang"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        bar.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = app
        let edit = NSMenu(title: tr("编辑", "Edit"))
        for (name, action, key) in [
            (tr("撤销", "Undo"), Selector(("undo:")), "z"),
            (tr("重做", "Redo"), Selector(("redo:")), "Z"),
            (tr("剪切", "Cut"), #selector(NSText.cut(_:)), "x"),
            (tr("复制", "Copy"), #selector(NSText.copy(_:)), "c"),
            (tr("粘贴", "Paste"), #selector(NSText.paste(_:)), "v"),
            (tr("全选", "Select All"), #selector(NSText.selectAll(_:)), "a")
        ] { edit.addItem(withTitle: name, action: action, keyEquivalent: key) }
        bar.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = edit
        NSApp.mainMenu = bar
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func button(_ name: String, _ symbol: String, _ action: Selector) {
            let item = menu.addItem(withTitle: name, action: action, keyEquivalent: "")
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            item.target = self
        }
        menu.addItem(withTitle: tr("帝江  ·  已连续使用 \(model.minutes) 分钟", "Dijiang  ·  \(model.minutes) / 120 min"),
                     action: nil, keyEquivalent: "").isEnabled = false
        button(tr("提醒与设置…", "Reminders & settings…"), "slider.horizontal.3", #selector(showDashboard))
        button(tr("新建提醒…", "New reminder…"), "plus.circle", #selector(addReminder))
        let quiet = model.schedule.quiet(at: Date())
        button(quiet ? tr("结束免打扰", "Resume alerts") : tr("免打扰 1 小时", "Mute for 1 hour"),
               quiet ? "moon.fill" : "moon", #selector(mute))
        menu.addItem(.separator())
        button(model.wandering ? tr("原地站立", "Stay here") : tr("自由走动", "Start walking"),
               model.wandering ? "pause" : "play", #selector(walk))
        button(model.hidden ? tr("显示帝江", "Show pet") : tr("隐藏帝江", "Hide pet"),
               model.hidden ? "eye" : "eye.slash", #selector(togglePet))
        button(tr("召回到当前屏幕", "Bring to this screen"), "location", #selector(recall))
        menu.addItem(.separator())
        button(tr("退出帝江", "Quit Dijiang"), "power", #selector(quit))
    }

    @objc private func walk() { model.wandering.toggle() }
    @objc private func togglePet() { model.hidden.toggle() }
    @objc private func recall() { model.hidden = false; pet.home() }
    @objc private func mute() { model.quietHour(!model.schedule.quiet(at: Date())) }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func addReminder() {
        showDashboard()
        DispatchQueue.main.async { [weak self] in
            guard let self, self.model.editing == nil else { return }
            self.model.newReminder()
        }
    }

    @objc private func showDashboard() {
        if liveNotice == nil { hideMessage() }
        if dashboard == nil {
            let host = NSHostingView(rootView: Dashboard(model: model))
            let win = NSWindow(contentRect: CGRect(origin: .zero, size: host.fittingSize),
                               styleMask: [.titled, .closable, .fullSizeContentView],
                               backing: .buffered, defer: false)
            win.title = tr("帝江 · 提醒与设置", "Dijiang · Reminders & Settings")
            win.titleVisibility = .hidden
            win.titlebarAppearsTransparent = true
            win.appearance = NSAppearance(named: .aqua)
            win.isMovableByWindowBackground = true
            win.isReleasedWhenClosed = false
            win.contentView = host
            win.level = .floating
            win.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            win.delegate = self
            win.center()
            dashboard = win
        }
        pet.waiting = true
        NSApp.activate(ignoringOtherApps: true)
        dashboard?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        model.editing = nil
        model.preferences = false
        pet.waiting = message != nil
    }

    private func preview(welcome: Bool = false) {
        guard model.visible.isEmpty else { message?.orderFrontRegardless(); return }
        let text = welcome
            ? tr("点我设置提醒，拖动我换位置。右键可以让我原地站立。", "Click me for reminders, drag to move me or right-click to pause.")
            : tr("这是提醒预览。忙了一阵，喝口水吧。", "This is a preview. Time for a sip of water.")
        present(title: welcome ? tr("你好，我是帝江", "Hi, I’m Dijiang") : tr("帝江 · 提醒预览", "Dijiang · Preview"),
                text: text, notice: nil, count: 1)
        previewEnd = Timer.scheduledTimer(withTimeInterval: welcome ? 10 : 7, repeats: false) { [weak self] _ in
            self?.hideMessage()
        }
    }

    private func show(notices: [Notice]) {
        guard sleeping.isEmpty, let notice = notices.first else { hideMessage(); return }
        let prefix = notice.isBreak ? tr("休息一下", "Take a break") : tr("帝江提醒", "Reminder")
        let sameDay = Calendar.current.isDateInToday(notice.delivery)
        let stamp = notice.delivery.formatted(date: sameDay ? .omitted : .abbreviated, time: .shortened)
        present(title: prefix + " · " + stamp, text: notice.title, notice: notice, count: notices.count)
    }

    private func present(title: String, text: String, notice: Notice?, count: Int) {
        let different = liveNotice != notice?.id
        hideMessage()
        liveNotice = notice?.id
        pet.waiting = true
        let card = ReminderCard(title: title, message: text, count: count, preview: notice == nil) { [weak self] later in
            guard let self else { return }
            if let notice { self.model.resolve(notice, later: later) }
            else { self.hideMessage() }
        }
        let host = NSHostingView(rootView: card)
        let panel = NSPanel.floating(size: host.fittingSize)
        panel.title = title
        panel.contentView = host
        panel.hasShadow = true
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        message = panel
        locateMessage()
        panel.orderFrontRegardless()
        if model.sound && (notice == nil || different) { NSSound(named: "Pop")?.play() }
    }

    private func locateMessage() {
        guard let message, let screen = (model.hidden ? NSScreen.main : pet.panel.screen) ?? NSScreen.main else { return }
        let area = screen.visibleFrame.insetBy(dx: 12, dy: 12)
        let size = message.frame.size
        let p = pet.panel.frame
        var origin = CGPoint(x: p.midX - size.width / 2, y: p.maxY + 7)
        if origin.y + size.height > area.maxY { origin.y = p.minY - size.height - 7 }
        origin = area.clampedOrigin(origin, size: size)
        let overlaps = dashboard.map { $0.isVisible && $0.frame.intersects(CGRect(origin: origin, size: size)) } ?? false
        if model.hidden || overlaps {
            origin = CGPoint(x: area.maxX - size.width, y: area.maxY - size.height)
        }
        message.setFrameOrigin(origin)
    }

    private func hideMessage() {
        previewEnd?.invalidate()
        previewEnd = nil
        message?.orderOut(nil)
        message = nil
        liveNotice = nil
        pet.waiting = dashboard?.isVisible == true
    }
}
