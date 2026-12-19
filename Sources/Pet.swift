import AppKit

extension NSPanel {
    static func floating(size: NSSize) -> NSPanel {
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        panel.isMovable = false
        panel.isExcludedFromWindowsMenu = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.animationBehavior = .none
        return panel
    }
}

func sprite(_ name: String) -> NSImage {
    guard let file = Bundle.main.url(forResource: name, withExtension: "png"),
          let image = NSImage(contentsOf: file) else {
        preconditionFailure("Missing sprite: \(name)")
    }
    return image
}

extension CGRect {
    func clampedOrigin(_ point: CGPoint, size: CGSize) -> CGPoint {
        CGPoint(x: max(minX, min(maxX - size.width, point.x)),
                y: max(minY, min(maxY - size.height, point.y)))
    }
}

final class PetView: NSView {
    private let standing = (0..<4).map { sprite("stand_0\($0)") }
    private let walking = (0..<6).map { sprite("walk_0\($0)") }
    var onClick: (() -> Void)?
    var onMenu: ((NSEvent) -> Void)?
    var onMove: ((CGPoint, Bool) -> Void)?
    var onHold: (() -> Void)?
    private var grab = CGPoint.zero
    private var start = CGPoint.zero
    private var dragged = false
    private(set) var held = false
    private var number = 0
    private var moving = false
    private var right = false

    func frame(_ next: Int, walking: Bool, facingRight: Bool) {
        guard next != number || moving != walking || right != facingRight else { return }
        number = next
        moving = walking
        right = facingRight
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        if right {
            let mirror = NSAffineTransform()
            mirror.translateX(by: bounds.width, yBy: 0)
            mirror.scaleX(by: -1, yBy: 1)
            mirror.concat()
        }
        let shadow = NSRect(x: bounds.width * 0.17, y: bounds.height * (moving ? 0.012 : 0.065),
                            width: bounds.width * 0.65, height: bounds.height * 0.065)
        NSColor(calibratedWhite: 0.1, alpha: 0.14).setFill()
        NSBezierPath(ovalIn: shadow).fill()
        let frames = moving ? walking : standing
        frames[number % frames.count].draw(in: bounds, from: .zero, operation: .sourceOver,
            fraction: 1, respectFlipped: false, hints: [.interpolation: NSImageInterpolation.high.rawValue])
    }

    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { rightMouseDown(with: event); return }
        grab = event.locationInWindow
        start = NSEvent.mouseLocation
        held = true
        dragged = false
        onHold?()
    }

    override func mouseDragged(with event: NSEvent) {
        let now = NSEvent.mouseLocation
        guard held && (dragged || hypot(now.x - start.x, now.y - start.y) > 3) else { return }
        dragged = true
        onMove?(CGPoint(x: now.x - grab.x, y: now.y - grab.y), false)
    }

    override func mouseUp(with event: NSEvent) {
        guard held else { return }
        held = false
        if dragged { onMove?(window?.frame.origin ?? .zero, true) }
        else { onClick?() }
    }

    override func rightMouseDown(with event: NSEvent) {
        onHold?()
        onMenu?(event)
    }
}

final class Walker {
    let panel: NSPanel
    let view: PetView
    var onMove: (() -> Void)?
    var waiting = false { didSet { if waiting { stand() } } }
    var sleeping = false { didSet { refresh() } }
    private let model: Companion
    private var timer: Timer?
    private var last = 0.0
    private var began = 0.0
    private var nextAction = 0.0
    private var target: CGPoint?
    private var position = CGPoint.zero
    private var right = false
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    private var bounds: CGRect {
        (panel.screen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame.insetBy(dx: 5, dy: 5)
            ?? panel.frame
    }

    init(model: Companion) {
        self.model = model
        let size = CGSize(width: model.side, height: model.side)
        panel = .floating(size: size)
        view = PetView(frame: CGRect(origin: .zero, size: size))
        panel.contentView = view
        panel.title = tr("帝江", "Dijiang")
        view.toolTip = tr("点我设置提醒 · 拖动换位置 · 右键打开菜单", "Click for reminders · Drag to move · Right-click for options")
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.button)
        view.setAccessibilityLabel(tr("帝江，打开提醒", "Dijiang, open reminders"))
        view.onHold = { [weak self] in self?.stand() }
        view.onMove = { [weak self] point, done in
            guard let self else { return }
            let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }
            let area = screen?.visibleFrame.insetBy(dx: 5, dy: 5) ?? self.bounds
            self.place(done ? area.clampedOrigin(point, size: self.panel.frame.size) : point)
            if done { self.stand(for: 12); self.savePosition() }
        }
        let saved = UserDefaults.standard
        if saved.object(forKey: "petX") != nil {
            position = CGPoint(x: saved.double(forKey: "petX"), y: saved.double(forKey: "petY"))
            panel.setFrameOrigin(position)
        } else { home() }
        refresh()
        stand(for: 2)
    }

    func savePosition() {
        UserDefaults.standard.set(position.x, forKey: "petX")
        UserDefaults.standard.set(position.y, forKey: "petY")
    }

    func home() {
        let area = (NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main)?.visibleFrame ?? bounds
        right = false
        place(CGPoint(x: area.maxX - model.side - 52, y: area.minY + 36))
        stand(for: 8)
    }

    func refresh() {
        timer?.invalidate()
        timer = nil
        if sleeping || model.hidden {
            panel.orderOut(nil)
            return
        }
        let size = CGSize(width: model.side, height: model.side)
        let center = panel.frame.midX
        let origin = bounds.clampedOrigin(CGPoint(x: center - size.width / 2, y: position.y), size: size)
        panel.setFrame(CGRect(origin: origin, size: size), display: true)
        place(origin)
        panel.orderFrontRegardless()
        stand(for: 3)
        last = now
        schedule()
    }

    private func place(_ point: CGPoint) {
        position = point
        panel.setFrameOrigin(CGPoint(x: point.x.rounded(), y: point.y.rounded()))
        onMove?()
    }

    private func stand(for duration: Double = .random(in: 5...14)) {
        began = now
        nextAction = began + duration
        target = nil
        view.frame(0, walking: false, facingRight: right)
    }

    private func chooseDestination() {
        let area = bounds
        let size = panel.frame.size
        let dx = Double.random(in: 1.0...3.7) * size.width
        let dy = Double.random(in: -0.6...0.6) * size.height
        let canGoLeft = position.x - area.minX > size.width
        let canGoRight = area.maxX - panel.frame.maxX > size.width
        right = !canGoLeft || (canGoRight && Bool.random())
        target = area.clampedOrigin(CGPoint(x: position.x + (right ? dx : -dx),
                                             y: position.y + dy), size: size)
        began = now
    }

    // Standing needs only a few updates per second. Use a faster timer only while walking.
    private func schedule() {
        let interval = target == nil ? 0.28 : 1.0 / 30
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            self.step()
            if (self.target == nil) != (interval > 0.1) {
                t.invalidate()
                self.schedule()
            }
        }
        timer.tolerance = interval * 0.15
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func step() {
        let time = now
        let dt = max(0, min(0.065, time - last))
        last = time
        if view.held { return }
        if panel.frame.insetBy(dx: -5, dy: -5).contains(NSEvent.mouseLocation) {
            if target != nil { stand() }
            nextAction = time + 2
        }
        if let target {
            let x = target.x - position.x, y = target.y - position.y
            let distance = hypot(x, y)
            let travel = model.side * 0.52 * dt
            if travel >= distance {
                place(target)
                stand()
            } else {
                place(CGPoint(x: position.x + travel * x / distance, y: position.y + travel * y / distance))
                view.frame(Int((time - began) * 9) % 6, walking: true, facingRight: right)
            }
        } else if model.wandering && !waiting && time >= nextAction {
            chooseDestination()
        } else {
            let sequence = [0, 1, 2, 3, 2, 1]
            view.frame(sequence[Int(max(0, time - began) / 0.5) % 6], walking: false, facingRight: right)
        }
    }
}
