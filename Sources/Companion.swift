import AppKit
import SwiftUI
import ServiceManagement

// All user-entered text stays verbatim, regardless of the UI language.
func tr(_ chinese: String, _ english: String) -> String {
    Locale.preferredLanguages.first?.hasPrefix("zh") == true ? chinese : english
}

struct Notice: Identifiable, Equatable, Codable {
    var id = UUID()
    var reminderID: UUID?
    var title: String
    var delivery: Date
    var isBreak: Bool { reminderID == nil }
}

struct Schedule: Codable, Equatable {
    var reminders: [Reminder] = []
    var notices: [Notice] = []
    var quietUntil: Date?

    func quiet(at now: Date) -> Bool { (quietUntil ?? .distantPast) > now }

    // A newer occurrence replaces an older, unacknowledged one for the same rule.
    // Never let one neglected reminder block another forever.
    mutating func check(at now: Date, breakDue: Bool, calendar: Calendar = .current) {
        if !quiet(at: now) { quietUntil = nil }
        if breakDue {
            notices.removeAll { $0.isBreak }
            notices.append(Notice(title: tr("已经连续用电脑 2 小时了。起来走走，看看远处吧。", "Two hours at your desk. Stand up, stretch and look into the distance."), delivery: now))
        }
        for i in reminders.indices where reminders[i].enabled {
            reminders[i].refreshTimeZone(at: now, calendar: calendar)
            let due = reminders[i].nextFire
            if reminders[i].consumeIfDue(at: now, calendar: calendar) {
                let r = reminders[i]
                // Snoozing an interval shorter than ten minutes must still give ten quiet minutes.
                if notices.contains(where: { $0.reminderID == r.id && $0.delivery > now }) { continue }
                notices.removeAll { $0.reminderID == r.id }
                notices.append(Notice(reminderID: r.id, title: r.title, delivery: due))
            }
        }
    }

    func visible(at now: Date) -> [Notice] {
        guard !quiet(at: now) else { return [] }
        return notices.filter { $0.delivery <= now }.sorted { $0.delivery > $1.delivery }
    }
}

final class Companion: ObservableObject {
    private let defaults: UserDefaults
    private let key = "schedule.v1"
    private(set) var clock = ActivityClock()
    @Published private(set) var schedule: Schedule
    @Published private(set) var minutes = 0
    @Published var wandering: Bool { didSet { defaults.set(wandering, forKey: "walking"); onPetChange?() } }
    @Published var side: Double { didSet { defaults.set(side, forKey: "size"); onPetChange?() } }
    @Published var hidden = false { didSet { onPetChange?() } }
    @Published var sound: Bool { didSet { defaults.set(sound, forKey: "sound") } }
    @Published var login = false
    @Published var issue: String?
    @Published var editing: Reminder?
    @Published var preferences = false
    var onPetChange: (() -> Void)?
    var onAlertChange: (([Notice]) -> Void)?
    var onPreview: (() -> Void)?
    private(set) var visible: [Notice] = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        wandering = defaults.object(forKey: "walking") as? Bool ?? true
        side = defaults.object(forKey: "size") as? Double ?? 104
        sound = defaults.bool(forKey: "sound")
        if let data = defaults.data(forKey: key) {
            do { schedule = try JSONDecoder().decode(Schedule.self, from: data) }
            catch {
                defaults.set(data, forKey: "schedule.unreadable")
                schedule = Schedule()
                issue = tr("提醒数据无法读取，已备份原始数据。", "Could not read saved reminders. A backup is available.")
            }
        } else { schedule = Schedule() }
    }

    private func commit(_ next: Schedule, at now: Date = Date()) {
        if next != schedule {
            do {
                defaults.set(try JSONEncoder().encode(next), forKey: key)
                schedule = next
            } catch { issue = error.localizedDescription }
        }
        let newVisible = next.visible(at: now)
        if visible != newVisible {
            visible = newVisible
            onAlertChange?(newVisible)
        }
    }

    func tick(now: Date, uptime: TimeInterval, idle: TimeInterval) {
        let due = clock.tick(now: uptime, idle: idle)
        let updated = Int(clock.elapsed / 60)
        if updated != minutes { minutes = updated }
        var next = schedule
        if idle >= 300 { next.notices.removeAll { $0.isBreak } }
        next.check(at: now, breakDue: due)
        commit(next, at: now)
    }

    func rest() {
        clock.reset()
        minutes = 0
        var next = schedule
        next.notices.removeAll { $0.isBreak }
        commit(next)
    }

    func quietHour(_ value: Bool, now: Date = Date()) {
        var next = schedule
        next.quietUntil = value ? now.addingTimeInterval(3600) : nil
        commit(next, at: now)
    }

    func resolve(_ notice: Notice, later: Bool, now: Date = Date()) {
        var next = schedule
        guard let i = next.notices.firstIndex(where: { $0.id == notice.id }) else { return }
        if later {
            next.notices[i].delivery = now.addingTimeInterval(600)
        } else {
            next.notices.remove(at: i)
        }
        commit(next, at: now)
    }

    func newReminder() {
        preferences = false
        let start = Calendar.current.dateInterval(of: .minute, for: Date())?.start ?? Date()
        editing = Reminder(title: "", nextFire: start.addingTimeInterval(1800), repeatRule: .once)
    }

    @discardableResult
    func save(_ input: Reminder, now: Date = Date()) -> Bool {
        var r = input
        r.title = r.title.components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !r.title.isEmpty, r.title.count <= 80 else { return false }
        if case .interval(let m) = r.repeatRule, !(1...1440).contains(m) { return false }
        if r.repeatRule == .once && r.nextFire <= now { return false }
        r.enabled = true
        r.reschedule(from: now)
        var next = schedule
        next.notices.removeAll { $0.reminderID == r.id }
        next.reminders.removeAll { $0.id == r.id }
        next.reminders.append(r)
        commit(next, at: now)
        editing = nil
        return true
    }

    func toggle(_ reminder: Reminder) {
        var r = reminder
        if !r.enabled {
            if !save(r) {
                r.nextFire = Date().addingTimeInterval(1800)
                editing = r
            }
        } else {
            var next = schedule
            next.notices.removeAll { $0.reminderID == r.id }
            if let i = next.reminders.firstIndex(where: { $0.id == r.id }) {
                next.reminders[i].enabled = false
            }
            commit(next)
        }
    }

    func delete(_ reminder: Reminder) {
        var next = schedule
        next.reminders.removeAll { $0.id == reminder.id }
        next.notices.removeAll { $0.reminderID == reminder.id }
        commit(next)
        editing = nil
    }

    func syncLogin() {
        login = SMAppService.mainApp.status == .enabled
    }

    func setLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            if SMAppService.mainApp.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
            }
        } catch { issue = error.localizedDescription }
        syncLogin()
    }
}
