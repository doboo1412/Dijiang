import AppKit

// Run against a temporary bundle identifier so test reminders never reach the real app.
@main
struct LaunchTest {
    static func main() throws {
        let path = CommandLine.arguments[1]
        let id = CommandLine.arguments[2]
        precondition(id.hasPrefix("local.doboo.DijiangTest."))
        let configuration = UserDefaults(suiteName: id)!
        defer { configuration.removePersistentDomain(forName: id) }
        configuration.set(true, forKey: "welcomed")
        configuration.set(false, forKey: "walking")
        let model = Companion(defaults: configuration)
        let due = Date().addingTimeInterval(5)
        precondition(model.save(Reminder(title: "帝江 · 到点提醒测试", nextFire: due, repeatRule: .once)))
        configuration.synchronize()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        try process.run()
        defer {
            if process.isRunning { process.terminate() }
            process.waitUntilExit()
        }
        func windows() -> [Int] {
            let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String:Any]] ?? []
            return list.compactMap { row in
                guard row["kCGWindowOwnerPID"] as? Int32 == process.processIdentifier,
                      let bounds = row["kCGWindowBounds"] as? [String:Any] else { return nil }
                return bounds["Width"] as? Int
            }
        }
        Thread.sleep(forTimeInterval: 1.5)
        let before = windows()
        print("Before deadline, visible window widths", before)
        Thread.sleep(until: due.addingTimeInterval(2))
        let after = windows()
        print("After deadline, visible window widths", after)
        guard before.contains(104), !before.contains(310), after.contains(104), after.contains(310) else {
            throw Failure.noAlert
        }
        print("Real-time reminder passed")
    }
    enum Failure: Error { case noAlert }
}
