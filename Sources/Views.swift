import SwiftUI
import AppKit

enum Ink {
    static let paper = Color(red: 0.994, green: 0.982, blue: 0.957)
    static let text = Color(red: 0.22, green: 0.155, blue: 0.13)
    static let muted = Color(red: 0.45, green: 0.38, blue: 0.33)
    static let accent = Color(red: 0.73, green: 0.248, blue: 0.103)
    static let line = Color(red: 0.89, green: 0.85, blue: 0.79)
    static let herb = Color(red: 0.23, green: 0.43, blue: 0.38)
}

struct ActionStyle: ButtonStyle {
    var primary = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 13, weight: .semibold))
            .foregroundColor(primary ? .white : Ink.text)
            .padding(.horizontal, 14).frame(height: 33)
            .background(primary ? Ink.accent : Color.white, in: Capsule())
            .overlay(Capsule().strokeBorder(primary ? .clear : Ink.line, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Capsule())
    }
}

private struct Hills: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            let sun = CGRect(x: w-143, y: 14, width: 107, height: 107)
            context.fill(Path(ellipseIn: sun), with: .linearGradient(
                Gradient(colors: [Color.orange.opacity(0.42), .yellow.opacity(0.03)]),
                startPoint: CGPoint(x: sun.midX, y: 14), endPoint: CGPoint(x: sun.midX, y: 125)))
            for index in 0...2 {
                let base = h - CGFloat(3 - index) * 10
                var hill = Path()
                hill.move(to: CGPoint(x: w - 283, y: h))
                hill.addCurve(to: CGPoint(x: w - 115, y: base - 4),
                    control1: CGPoint(x: w - 190, y: h - CGFloat(index) * 8),
                    control2: CGPoint(x: w - 202, y: base - CGFloat(2-index)*25))
                hill.addCurve(to: CGPoint(x: w, y: base - CGFloat(2-index) * 21),
                    control1: CGPoint(x: w - 62, y: base + 6),
                    control2: CGPoint(x: w - 39, y: base - CGFloat(2-index)*34))
                hill.addLine(to: CGPoint(x: w, y: h))
                hill.closeSubpath()
                context.fill(hill, with: .color([Color(red: 0.98, green: 0.84, blue: 0.65),
                    Color(red: 0.96, green: 0.73, blue: 0.49),
                    Color(red: 0.91, green: 0.58, blue: 0.38)][index].opacity(0.80)))
            }
            for (x, y, r) in [(166.0, 46.0, 5.0), (30.0, 31.0, 4.0), (183.0, 34.0, 2.5)] {
                var star = Path()
                let p = CGPoint(x: w-x, y: y)
                star.move(to: CGPoint(x: p.x, y: p.y-r))
                star.addLine(to: CGPoint(x: p.x, y: p.y+r))
                star.move(to: CGPoint(x: p.x-r, y: p.y))
                star.addLine(to: CGPoint(x: p.x+r, y: p.y))
                context.stroke(star, with: .color(Ink.accent.opacity(0.6)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
            }
        }
    }
}

private struct ActivityBanner: View {
    @ObservedObject var model: Companion
    var body: some View {
        ZStack(alignment: .trailing) {
            LinearGradient(colors: [Color(red: 1, green: 0.94, blue: 0.84), Color(red: 1, green: 0.89, blue: 0.72)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Hills()
            Image(nsImage: sprite("stand_00")).resizable().interpolation(.high)
                .frame(width: 106, height: 106).padding(.trailing, 35).padding(.bottom, 8)
                .shadow(color: .brown.opacity(0.18), radius: 5, y: 5).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 9) {
                Label(tr("连续使用", "Active session"), systemImage: "hourglass").foregroundColor(Ink.accent)
                    .font(.system(size: 13, weight: .semibold))
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text("\(model.minutes)").font(.system(size: 33, weight: .bold, design: .rounded)).monospacedDigit()
                    Text(tr("/ 120 分钟", "/ 120 min")).font(.system(size: 14, weight: .medium)).foregroundColor(Ink.muted)
                }
                ZStack(alignment: .leading) {
                    Capsule().fill(.brown.opacity(0.13))
                    Capsule().fill(Ink.accent).frame(width: CGFloat(model.minutes) / 120 * 170)
                }.frame(width: 170, height: 5)
                Text(tr("闲置 5 分钟后重新计时", "Resets after 5 min idle")).font(.system(size: 12)).foregroundColor(Ink.muted)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 21)
        }.frame(height: 148).clipShape(RoundedRectangle(cornerRadius: 19))
    }
}

extension Reminder {
    var label: String {
        switch repeatRule {
        case .once: return tr("单次", "Once")
        case .daily: return tr("每天", "Daily")
        case .weekdays: return tr("周一至周五", "Mon–Fri")
        case .interval(let m): return tr("每 \(m) 分钟", "Every \(m) min")
        }
    }
    var symbol: String {
        switch repeatRule {
        case .once: return "bell"
        case .daily: return "sun.max"
        case .weekdays: return "calendar"
        case .interval: return "timer"
        }
    }
    var summary: String {
        let time = nextFire.formatted(date: .abbreviated, time: .shortened)
        if !enabled && repeatRule == .once && nextFire <= Date() { return tr("已到期", "Past") + " · " + time }
        return label + " · " + (enabled ? time : tr("已暂停", "Paused"))
    }
}

private struct ReminderList: View {
    @ObservedObject var model: Companion
    private var rows: [Reminder] {
        model.schedule.reminders.sorted {
            if $0.enabled != $1.enabled { return $0.enabled }
            return $0.nextFire < $1.nextFire
        }
    }

    var body: some View {
        VStack(spacing: 13) {
            HStack {
                Text(tr("我的提醒", "My reminders")).font(.system(size: 17, weight: .bold))
                Spacer()
                Button { model.newReminder() } label: {
                    Label(tr("新建提醒", "Add reminder"), systemImage: "plus")
                }.buttonStyle(ActionStyle()).keyboardShortcut("n")
            }
            if rows.isEmpty {
                VStack(spacing: 14) {
                    Image(systemName: "bell.badge").font(.system(size: 27, weight: .medium)).foregroundColor(Ink.herb)
                    Text(tr("想让我什么时候提醒你？", "When should I remind you?")).font(.system(size: 15, weight: .semibold))
                    HStack(spacing: 9) {
                        preset("drop", tr("喝水", "Water"), .interval(60))
                        preset("fork.knife", tr("午餐", "Lunch"), .daily)
                        preset("eye", tr("远眺", "Look away"), .interval(30))
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.white.opacity(0.76), in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(Ink.line.opacity(0.7)))
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(rows) { reminder in
                            HStack(spacing: 12) {
                                Button { model.editing = reminder } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: reminder.symbol).font(.system(size: 16, weight: .medium))
                                            .frame(width: 36, height: 36).foregroundColor(Ink.herb)
                                            .background(Ink.herb.opacity(0.08), in: Circle())
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(verbatim: reminder.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                                            Text(reminder.summary).font(.system(size: 12)).foregroundColor(Ink.muted).lineLimit(1)
                                        }
                                        Spacer(minLength: 0)
                                    }.contentShape(Rectangle())
                                }.buttonStyle(.plain).help(tr("编辑或删除", "Edit or delete"))
                                Toggle(reminder.title, isOn: Binding(get: { reminder.enabled }, set: { _ in model.toggle(reminder) }))
                                    .labelsHidden().toggleStyle(.switch).controlSize(.small).tint(Ink.herb)
                            }.padding(.vertical, 12).padding(.horizontal, 14)
                                .background(.white, in: RoundedRectangle(cornerRadius: 13))
                        }
                    }
                }
            }
        }
    }

    func preset(_ symbol: String, _ title: String, _ rule: RepeatRule) -> some View {
        Button {
            let time = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date()) ?? Date()
            model.editing = Reminder(title: title, nextFire: time, repeatRule: rule)
        } label: {
            Label(title, systemImage: symbol)
        }.buttonStyle(ActionStyle(primary: false))
    }
}

private enum Cycle: Int, CaseIterable {
    case once, daily, weekdays, interval
    var label: String {
        switch self {
        case .once: return tr("单次", "Once")
        case .daily: return tr("每天", "Daily")
        case .weekdays: return tr("周一至周五", "Mon–Fri")
        case .interval: return tr("按间隔", "Interval")
        }
    }
}

private struct Editor: View {
    @ObservedObject var model: Companion
    @State var draft: Reminder
    @State private var cycle: Cycle = .once
    @State private var minutes = "60"
    @State private var error = ""
    @State private var confirm = false
    @FocusState private var focused: Bool
    private var existing: Bool { model.schedule.reminders.contains { $0.id == draft.id } }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(existing ? tr("编辑提醒", "Edit reminder") : tr("新建提醒", "New reminder"))
                .font(.system(size: 21, weight: .bold))
            TextField(tr("提醒内容，例如「起来喝杯水」", "What should I remind you about?"), text: $draft.title)
                .textFieldStyle(.roundedBorder).controlSize(.large).focused($focused)
            Picker("", selection: $cycle) {
                ForEach(Cycle.allCases, id: \.rawValue) { option in Text(option.label).tag(option) }
            }.pickerStyle(.segmented).labelsHidden()
            if cycle == .interval {
                HStack {
                    Text(tr("每隔", "Every"))
                    TextField("60", text: $minutes).textFieldStyle(.roundedBorder).frame(width: 66)
                    Text(tr("分钟", "min"))
                    Spacer()
                    Text(tr("保存后开始计时", "Starts when saved")).foregroundColor(Ink.muted)
                }
            } else {
                DatePicker(tr("提醒时间", "Time"), selection: $draft.nextFire,
                           displayedComponents: cycle == .once ? [.date, .hourAndMinute] : [.hourAndMinute])
            }
            Text(error.isEmpty ? tr("内容最多 80 字，提醒仅保存在本机。", "Up to 80 characters. Stored only on this Mac.") : error)
                .font(.system(size: 12)).foregroundColor(error.isEmpty ? Ink.muted : Ink.accent)
            HStack {
                if existing {
                    Button(role: .destructive) { confirm = true } label: {
                        Label(tr("删除", "Delete"), systemImage: "trash")
                    }.buttonStyle(.plain).foregroundColor(Ink.accent)
                        .alert(tr("删除这条提醒？", "Delete this reminder?"), isPresented: $confirm) {
                            Button(tr("删除", "Delete"), role: .destructive) { model.delete(draft) }
                            Button(tr("取消", "Cancel"), role: .cancel) {}
                        }
                }
                Spacer()
                Button(tr("取消", "Cancel")) { model.editing = nil }.buttonStyle(ActionStyle(primary: false)).keyboardShortcut(.cancelAction)
                Button(existing ? tr("保存并启用", "Save & enable") : tr("保存", "Save")) { save() }
                    .buttonStyle(ActionStyle()).keyboardShortcut(.defaultAction)
            }
        }.padding(26).frame(width: 413).foregroundColor(Ink.text).background(Ink.paper)
            .environment(\.colorScheme, .light)
            .onAppear {
                switch draft.repeatRule {
                case .once: cycle = .once
                case .daily: cycle = .daily
                case .weekdays: cycle = .weekdays
                case .interval(let value): cycle = .interval; minutes = String(value)
                }
                focused = true
            }
    }

    private func save() {
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...80).contains(title.count) else {
            error = tr("请输入 1 至 80 字的提醒内容。", "Enter 1 to 80 characters.")
            return
        }
        switch cycle {
        case .once:
            draft.repeatRule = .once
            draft.nextFire = Calendar.current.dateInterval(of: .minute, for: draft.nextFire)?.start ?? draft.nextFire
        case .daily: draft.repeatRule = .daily
        case .weekdays: draft.repeatRule = .weekdays
        case .interval:
            guard let n = Int(minutes), (1...1440).contains(n) else {
                error = tr("间隔需为 1 至 1440 之间的整数。", "Choose a whole number from 1 to 1440.")
                return
            }
            draft.repeatRule = .interval(n)
        }
        if !model.save(draft) { error = tr("请选择未来的提醒时间。", "Choose a future time.") }
    }
}

private struct Preferences: View {
    @ObservedObject var model: Companion
    private func switchRow(_ label: String, _ enabled: Binding<Bool>) -> some View {
        HStack {
            Text(label).font(.system(size: 13))
            Spacer()
            Toggle(label, isOn: enabled).labelsHidden()
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(tr("桌面设置", "Desktop settings")).font(.system(size: 17, weight: .bold))
            HStack {
                Text(tr("帝江大小", "Pet size"))
                Spacer()
                Picker("", selection: $model.side) {
                    Text(tr("小", "S")).tag(76.0)
                    Text(tr("中", "M")).tag(104.0)
                    Text(tr("大", "L")).tag(140.0)
                }.labelsHidden().pickerStyle(.segmented).fixedSize()
            }
            switchRow(tr("自由走动", "Wander around"), $model.wandering)
            switchRow(tr("提醒时播放轻音", "Play a soft reminder sound"), $model.sound)
            switchRow(tr("登录时自动启动", "Open at login"), Binding(get: { model.login }, set: model.setLogin))
            Text(tr("拖动帝江可换位置，右键打开快捷菜单。仅使用系统闲置时长判断是否休息，不读取输入内容。", "Drag to move. Right-click for shortcuts. Only idle duration is used to detect breaks. Your input is never read."))
                .foregroundColor(Ink.muted).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }.toggleStyle(.switch).controlSize(.small).tint(Ink.herb).onAppear { model.syncLogin() }
    }
}

struct Dashboard: View {
    @ObservedObject var model: Companion
    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Image(systemName: "pawprint.fill").foregroundColor(Ink.accent).font(.system(size: 17))
                Text(tr("帝江", "Dijiang")).font(.system(size: 20, weight: .bold))
                Spacer()
                Button { model.preferences.toggle() } label: {
                    if model.preferences { Label(tr("返回提醒", "Reminders"), systemImage: "chevron.left") }
                    else { Label(tr("设置", "Settings"), systemImage: "gearshape") }
                }.buttonStyle(.plain).foregroundColor(Ink.muted)
            }
            ActivityBanner(model: model)
            if model.preferences { Preferences(model: model) }
            else { ReminderList(model: model) }
            HStack {
                let quiet = model.schedule.quiet(at: Date())
                Button { model.quietHour(!quiet) } label: {
                    if quiet, let until = model.schedule.quietUntil {
                        Label(tr("结束免打扰", "Resume alerts") + " · " + until.formatted(date: .omitted, time: .shortened), systemImage: "moon.fill")
                    } else { Label(tr("免打扰 1 小时", "Mute for 1 hour"), systemImage: "moon") }
                }.foregroundColor(quiet ? Ink.accent : Ink.muted)
                Spacer()
                Button { model.onPreview?() } label: {
                    Label(tr("预览提醒", "Test alert"), systemImage: "play.circle")
                }.foregroundColor(Ink.accent)
            }.buttonStyle(.plain).font(.system(size: 13, weight: .medium))
        }
        .padding(.horizontal, 25).padding(.top, 14).padding(.bottom, 22)
        .frame(width: 468, height: 570).foregroundColor(Ink.text).background(Ink.paper)
        .sheet(item: $model.editing) { item in Editor(model: model, draft: item) }
        .alert(tr("帝江", "Dijiang"), isPresented: Binding(get: { model.issue != nil }, set: { if !$0 { model.issue = nil } })) {
            Button(tr("知道了", "OK")) { model.issue = nil }
        } message: { Text(model.issue ?? "") }
        .tint(Ink.accent).environment(\.colorScheme, .light)
    }
}

struct ReminderCard: View {
    var title: String
    var message: String
    var count: Int
    var preview: Bool
    var action: (Bool) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 6) {
                Image(systemName: "bell.fill")
                Text(title).font(.system(size: 13, weight: .semibold))
                Spacer()
                if count > 1 { Text("+\(count - 1)").font(.system(size: 12, weight: .semibold)) }
            }.foregroundColor(Ink.accent)
            Text(verbatim: message).font(.system(size: 15, weight: .medium)).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            HStack {
                Spacer(minLength: 0)
                if !preview {
                    Button(tr("10 分钟后再提醒", "In 10 minutes")) { action(true) }.buttonStyle(ActionStyle(primary: false))
                }
                Button(tr("知道了", "Got it")) { action(false) }.buttonStyle(ActionStyle())
            }
        }.padding(18).frame(width: 310).foregroundColor(Ink.text)
            .background(Ink.paper, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Ink.line, lineWidth: 0.75))
            .environment(\.colorScheme, .light)
    }
}
