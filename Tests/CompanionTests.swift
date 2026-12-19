import Foundation

@main
struct CompanionTests {
    static func main() throws {
        try stateAndPersistence()
        integration()
        scheduleBehavior()
        print("Companion tests passed")
    }

    private static func stateAndPersistence() throws {
        let suite = "Dijiang.Tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let model = Companion(defaults: defaults)
        var updates = 0
        model.onAlertChange = { _ in updates += 1 }

        let empty = Reminder(title: " \n ", nextFire: now.addingTimeInterval(60), repeatRule: .once)
        precondition(!model.save(empty, now: now))
        let expired = Reminder(title: "Past", nextFire: now, repeatRule: .once)
        precondition(!model.save(expired, now: now))
        let invalid = Reminder(title: "Invalid", nextFire: now, repeatRule: .interval(0))
        precondition(!model.save(invalid, now: now))

        let reminder = Reminder(title: "  Water  ", nextFire: now.addingTimeInterval(60), repeatRule: .once)
        precondition(model.save(reminder, now: now))
        precondition(model.schedule.reminders.count == 1)
        precondition(model.schedule.reminders[0].title == "Water")
        precondition(Companion(defaults: defaults).schedule == model.schedule)

        model.quietHour(true, now: now)
        model.tick(now: now.addingTimeInterval(61), uptime: 0, idle: 0)
        precondition(model.visible.isEmpty)
        precondition(model.schedule.notices.count == 1)
        precondition(!model.schedule.reminders[0].enabled)
        precondition(updates == 0)

        model.quietHour(false, now: now.addingTimeInterval(61))
        precondition(model.visible.count == 1 && updates == 1)
        let first = model.visible[0]
        model.resolve(first, later: true, now: now.addingTimeInterval(61))
        precondition(model.visible.isEmpty)
        precondition(updates == 2)
        model.tick(now: now.addingTimeInterval(660), uptime: 1, idle: 0)
        precondition(model.visible.isEmpty)
        model.tick(now: now.addingTimeInterval(661), uptime: 2, idle: 0)
        precondition(model.visible.count == 1)
        precondition(updates == 3)
        precondition(Companion(defaults: defaults).schedule.notices.count == 1)
        model.resolve(model.visible[0], later: false, now: now.addingTimeInterval(661))
        precondition(model.visible.isEmpty && model.schedule.notices.isEmpty)
        model.delete(model.schedule.reminders[0])
        precondition(model.schedule.reminders.isEmpty)
        precondition(Companion(defaults: defaults).schedule.reminders.isEmpty)

        let interval = Reminder(title: "Stretch", nextFire: now, repeatRule: .interval(1))
        precondition(model.save(interval, now: now))
        model.toggle(model.schedule.reminders[0])
        precondition(!model.schedule.reminders[0].enabled)
        precondition(model.schedule.notices.isEmpty)
    }

    private static func integration() {
        let suite = "Dijiang.ClockTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = Companion(defaults: defaults)
        let now = Date()
        func tick(_ second: Int, idle: Double = 0) {
            model.tick(now: now.addingTimeInterval(Double(second)), uptime: Double(second), idle: idle)
        }
        for i in 0...120 { tick(60*i) }
        precondition(model.visible.count == 1 && model.visible.first?.isBreak == true)
        tick(7500, idle: 300)
        precondition(model.minutes == 0 && model.visible.isEmpty)
        let start = now.addingTimeInterval(7500)
        let r = Reminder(title: "Stretch", nextFire: start, repeatRule: .interval(1))
        precondition(model.save(r, now: start))
        tick(7560)
        model.resolve(model.visible[0], later: true, now: start.addingTimeInterval(60))
        tick(7620)
        tick(8159)
        precondition(model.visible.isEmpty && model.schedule.notices.count == 1)
        tick(8160)
        precondition(model.visible.count == 1)
        let other = Companion(defaults: defaults)
        other.tick(now: now.addingTimeInterval(8160), uptime: 0, idle: 0)
        precondition(other.visible == model.visible)
    }

    private static func scheduleBehavior() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var schedule = Schedule()
        var first = Reminder(title: "First", nextFire: now, repeatRule: .interval(1))
        first.reschedule(from: now)
        var second = Reminder(title: "Second", nextFire: now.addingTimeInterval(30), repeatRule: .once)
        second.reschedule(from: now)
        schedule.reminders = [first, second]
        schedule.check(at: now.addingTimeInterval(60), breakDue: true)
        precondition(schedule.visible(at: now.addingTimeInterval(60)).count == 3)
        precondition(schedule.notices.filter(\.isBreak).count == 1)
        let firstID = schedule.notices.first { $0.reminderID == first.id }!.id
        schedule.check(at: now.addingTimeInterval(120), breakDue: true)
        precondition(schedule.notices.count == 3)
        precondition(schedule.notices.filter(\.isBreak).count == 1)
        precondition(schedule.notices.first { $0.reminderID == first.id }!.id != firstID)
        precondition(schedule.notices.contains { $0.reminderID == second.id })

        schedule.quietUntil = now.addingTimeInterval(180)
        precondition(schedule.visible(at: now.addingTimeInterval(179)).isEmpty)
        schedule.check(at: now.addingTimeInterval(180), breakDue: false)
        precondition(schedule.quietUntil == nil)
        precondition(schedule.visible(at: now.addingTimeInterval(180)).count == 3)
    }
}
