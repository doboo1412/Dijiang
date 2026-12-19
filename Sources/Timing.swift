import Foundation

struct ActivityClock {
    let threshold: TimeInterval = 7_200
    private let breakLength: TimeInterval = 300
    private(set) var elapsed: TimeInterval = 0
    private var previous: TimeInterval?

    mutating func reset() {
        elapsed = 0
        previous = nil
    }

    /// Supply monotonic uptime, never wall time. Reading without typing counts
    /// as continuous use until the idle period reaches five minutes.
    mutating func tick(now: TimeInterval, idle: TimeInterval) -> Bool {
        guard now.isFinite, idle >= 0, idle < breakLength else {
            reset()
            return false
        }
        defer { previous = now }
        guard let previous else { return false }
        let delta = now - previous
        guard delta >= 0, delta < breakLength else {
            elapsed = 0
            return false
        }
        elapsed += delta
        guard elapsed >= threshold else { return false }
        elapsed -= threshold
        return true
    }
}

enum RepeatRule: Codable, Hashable {
    case once, daily, weekdays, interval(Int)
}

struct Reminder: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    var enabled: Bool
    var nextFire: Date
    var repeatRule: RepeatRule

    // Keep the selected local time even when a DST gap changes one occurrence.
    private var localTime: DateComponents?
    private var scheduledZone: String?

    init(id: UUID = UUID(), title: String, enabled: Bool = true,
         nextFire: Date, repeatRule: RepeatRule) {
        self.id = id
        self.title = title
        self.enabled = enabled
        self.nextFire = nextFire
        self.repeatRule = repeatRule
    }

    /// Call after editing. nextFire supplies the date for a single alert,
    /// or just the desired hour and minute for calendar-based alerts.
    mutating func reschedule(from now: Date, calendar: Calendar = .current) {
        localTime = nil
        scheduledZone = nil
        switch repeatRule {
        case .once:
            break
        case .daily, .weekdays:
            scheduleLocalTime(after: now, calendar: calendar)
        case .interval(let minutes):
            nextFire = now.addingTimeInterval(TimeInterval(max(1, minutes)) * 60)
        }
    }

    mutating func refreshTimeZone(at now: Date, calendar: Calendar = .current) {
        guard let scheduledZone, scheduledZone != calendar.timeZone.identifier else { return }
        scheduleLocalTime(after: now, calendar: calendar)
    }

    /// Deliver at most one overdue alert, then skip to the first future slot.
    mutating func consumeIfDue(at now: Date, calendar: Calendar = .current) -> Bool {
        guard enabled, nextFire <= now else { return false }
        switch repeatRule {
        case .once:
            enabled = false
        case .daily, .weekdays:
            scheduleLocalTime(after: now, calendar: calendar)
        case .interval(let minutes):
            let step = TimeInterval(max(1, minutes)) * 60
            let missed = floor(now.timeIntervalSince(nextFire) / step)
            nextFire.addTimeInterval((missed + 1) * step)
        }
        return true
    }

    private mutating func scheduleLocalTime(after now: Date, calendar: Calendar) {
        let time = localTime ?? calendar.dateComponents([.hour, .minute], from: nextFire)
        localTime = time
        scheduledZone = calendar.timeZone.identifier
        let weekdaysOnly = repeatRule == .weekdays
        var result: Date?
        calendar.enumerateDates(startingAfter: now, matching: time, matchingPolicy: .nextTime,
                                repeatedTimePolicy: .first) { candidate, _, stop in
            guard let candidate else { stop = true; return }
            if weekdaysOnly && !(2...6).contains(calendar.component(.weekday, from: candidate)) {
                return
            }
            result = candidate
            stop = true
        }
        if let result {
            nextFire = result
        } else {
            enabled = false
        }
    }
}
