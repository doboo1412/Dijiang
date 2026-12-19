import Foundation

@main
struct TimingTests {
    static func main() throws {
        activity()
        try reminders()
        print("Timing tests passed")
    }

    private static func activity() {
        var clock = ActivityClock()
        for second in 0...14_400 {
            let due = clock.tick(now: Double(second), idle: Double(second % 290))
            precondition(due == (second == 7_200 || second == 14_400))
        }
        precondition(!clock.tick(now: 14_600, idle: 299) && clock.elapsed == 200)
        precondition(!clock.tick(now: 14_601, idle: 300) && clock.elapsed == 0)
        precondition(!clock.tick(now: 14_800, idle: 0) && clock.elapsed == 0)
        precondition(!clock.tick(now: 14_801, idle: 0) && clock.elapsed == 1)
        precondition(!clock.tick(now: 25_000, idle: 0) && clock.elapsed == 0)
        precondition(!clock.tick(now: 25_010, idle: 0) && clock.elapsed == 10)
        clock.reset()
        precondition(!clock.tick(now: 25_100, idle: 0) && clock.elapsed == 0)
    }

    private static func reminders() throws {
        var shanghai = Calendar(identifier: .gregorian)
        shanghai.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        var pacific = shanghai
        pacific.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let format = ISO8601DateFormatter()
        func instant(_ string: String) -> Date { format.date(from: string)! }
        let friday = instant("2026-12-18T12:00:00+08:00")
        var once = Reminder(title: "午餐", nextFire: friday, repeatRule: .once)
        once.reschedule(from: friday.addingTimeInterval(-10))
        precondition(!once.consumeIfDue(at: friday.addingTimeInterval(-1)))
        precondition(once.consumeIfDue(at: friday) && !once.enabled)
        precondition(!once.consumeIfDue(at: friday.addingTimeInterval(1)))

        var interval = Reminder(title: "喝水", nextFire: friday, repeatRule: .interval(30))
        interval.reschedule(from: friday)
        precondition(interval.nextFire == friday.addingTimeInterval(1_800))
        let late = friday.addingTimeInterval(7_201)
        precondition(interval.consumeIfDue(at: late))
        precondition(interval.nextFire == friday.addingTimeInterval(9_000))
        precondition(!interval.consumeIfDue(at: late))
        interval.enabled = false
        precondition(!interval.consumeIfDue(at: interval.nextFire))

        var work = Reminder(title: "站立", nextFire: friday, repeatRule: .weekdays)
        work.reschedule(from: friday.addingTimeInterval(-1), calendar: shanghai)
        precondition(work.nextFire == friday)
        precondition(work.consumeIfDue(at: friday, calendar: shanghai))
        precondition(work.nextFire == instant("2026-12-21T12:00:00+08:00"))
        work.refreshTimeZone(at: instant("2026-12-19T12:00:00-08:00"), calendar: pacific)
        precondition(work.nextFire == instant("2026-12-21T12:00:00-08:00"))

        let march = instant("2026-03-07T02:30:00-08:00")
        var daily = Reminder(title: "每日", nextFire: march, repeatRule: .daily)
        daily.reschedule(from: march, calendar: pacific)
        precondition(daily.nextFire == instant("2026-03-08T03:00:00-07:00"))
        precondition(daily.consumeIfDue(at: daily.nextFire, calendar: pacific))
        precondition(daily.nextFire == instant("2026-03-09T02:30:00-07:00"))
        let first = instant("2026-11-01T01:30:00-07:00")
        daily.nextFire = first
        daily.reschedule(from: first.addingTimeInterval(-60), calendar: pacific)
        precondition(daily.consumeIfDue(at: first, calendar: pacific))
        precondition(daily.nextFire == instant("2026-11-02T01:30:00-08:00"))
        let all = [daily, work, interval, once]
        let encoded = try JSONEncoder().encode(all)
        let decoded = try JSONDecoder().decode([Reminder].self, from: encoded)
        precondition(decoded == all)
    }
}
