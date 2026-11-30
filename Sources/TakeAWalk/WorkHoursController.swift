import AppKit
import ReminderAudio
import WalkCore

/// Hourly check-ins, kept fully separate from the walk reminder: its own menu bar
/// item, menu, bell, Hour Buddy and saved state. It never touches the walk timer.
@MainActor
final class WorkHoursController: NSObject, NSMenuDelegate {
    private var hours = WorkHours()
    private let isPreview: Bool
    private let defaults = UserDefaults.standard
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private let summaryItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private var checkInItem: NSMenuItem!
    private var workItem: NSMenuItem!
    private var buddyItem: NSMenuItem!
    private var bellItem: NSMenuItem!
    private var stopItem: NSMenuItem!
    private let alarm = ReminderAlarm()
    private let buddy = HourBuddy()
    private var ticker: Timer?

    init(isPreview: Bool) {
        self.isPreview = isPreview
        super.init()
        defaults.register(defaults: ["showHourBuddy": true, "checkInBell": true])
        if !isPreview, let data = defaults.data(forKey: "workHours"),
           let stored = try? JSONDecoder().decode(WorkHours.self, from: data) {
            hours = stored
        }

        statusItem.button?.image = NSImage(systemSymbolName: "timer", accessibilityDescription: "Work hours")
        statusItem.button?.imagePosition = .imageLeading
        statusItem.button?.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        menu.delegate = self
        menu.autoenablesItems = false
        checkInItem = add("Check In: Still Working", #selector(checkIn))
        workItem = add("Start Work Hours", #selector(toggleWorkHours))
        menu.addItem(.separator())
        summaryItem.isEnabled = false
        menu.addItem(summaryItem)
        menu.addItem(.separator())
        buddyItem = add("Show Hour Buddy", #selector(toggleBuddy))
        bellItem = add("Ring at Check-ins", #selector(toggleBell))
        stopItem = add("Stop Ringing", #selector(stopRinging))
        statusItem.menu = menu

        alarm.onChange = { [weak self] in self?.refresh() }
        buddy.onTap = { [weak self] in
            guard let self else { return }
            if self.hours.isOverdue { self.checkIn() } else if !self.hours.isActive { self.toggleWorkHours() }
        }
        buddy.onHide = { [weak self] in self?.setBuddyVisible(false) }

        if isPreview { applyPreview() }
        buddy.setVisible(isPreview || defaults.bool(forKey: "showHourBuddy"))
        ticker = Timer(timeInterval: 1, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        RunLoop.main.add(ticker!, forMode: .common)
        refresh()
    }

    func shutdown() { alarm.stop() }

    @discardableResult
    private func add(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        menu.addItem(item)
        return item
    }

    @objc private func tick() {
        if hours.tick(now: Date()) {
            save()
            if defaults.bool(forKey: "checkInBell") { alarm.start() }
        }
        refresh()
    }

    private func refresh() {
        let now = Date()
        buddy.render(hours, now: now)
        if hours.isOverdue, let since = hours.overdueSince {
            statusItem.button?.title = " Check in +" + Self.clock(now.timeIntervalSince(since))
        } else if hours.isActive, let next = hours.nextCheckIn {
            statusItem.button?.title = " " + Self.clock(next.timeIntervalSince(now))
        } else {
            statusItem.button?.title = ""
        }
        if hours.isActive || hours.endedAt != nil {
            let label = hours.isActive ? "Today" : "Last session"
            summaryItem.title = "\(label): \(Self.duration(hours.workedSeconds(now: now))) worked · \(Self.duration(hours.lostSeconds(now: now))) lost"
        } else {
            summaryItem.title = "Work hours are off"
        }
        statusItem.button?.setAccessibilityLabel("Work hours. " + summaryItem.title)
        workItem.title = hours.isActive ? "End Work Hours" : "Start Work Hours"
        checkInItem.isEnabled = hours.isOverdue
        buddyItem.state = buddy.panel.isVisible ? .on : .off
        bellItem.state = defaults.bool(forKey: "checkInBell") ? .on : .off
        stopItem.isEnabled = alarm.isRinging
    }

    func menuWillOpen(_ menu: NSMenu) { refresh() }

    @objc private func checkIn() {
        alarm.stop()
        hours.checkIn(now: Date())
        save()
        refresh()
    }

    @objc private func toggleWorkHours() {
        alarm.stop()
        if hours.isActive { hours.stop(now: Date()) } else { hours.start(now: Date()) }
        save()
        refresh()
    }

    @objc private func toggleBuddy() { setBuddyVisible(!buddy.panel.isVisible) }

    private func setBuddyVisible(_ visible: Bool) {
        buddy.setVisible(visible)
        if !isPreview { defaults.set(visible, forKey: "showHourBuddy") }
        refresh()
    }

    @objc private func toggleBell() {
        let ring = !defaults.bool(forKey: "checkInBell")
        defaults.set(ring, forKey: "checkInBell")
        if !ring { alarm.stop() }
        refresh()
    }

    @objc private func stopRinging() { alarm.stop(); refresh() }

    private func save() {
        guard !isPreview else { return }
        defaults.set(try? JSONEncoder().encode(hours), forKey: "workHours")
    }

    /// `--hours buddy` shows a running hour; `--hours checkin` shows a due check-in.
    private func applyPreview() {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "--hours"), index + 1 < args.count else { return }
        let now = Date()
        switch args[index + 1] {
        case "buddy": hours.start(now: now.addingTimeInterval(-60))
        case "checkin": hours.start(now: now.addingTimeInterval(-4000)); _ = hours.tick(now: now)
        default: break
        }
    }

    static func clock(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds) / 60
        return minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m"
    }
}
