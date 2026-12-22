import AppKit
import ReminderAudio
import WalkCore

/// Hourly check-ins, kept fully separate from the walk reminder: its own menu bar
/// item, menu, bell, floating ring and saved state. It never touches the walk timer.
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
    private var ringItem: NSMenuItem!
    private var bellItem: NSMenuItem!
    private var stopItem: NSMenuItem!
    private let alarm = ReminderAlarm()
    private var ring: HourRing!
    private var ringWanted = true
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
        // Only what applies right now is visible.
        summaryItem.isEnabled = false
        menu.addItem(summaryItem)
        checkInItem = add("Check In", #selector(checkIn))
        stopItem = add("Stop Ringing", #selector(stopRinging))
        workItem = add("Start Work Hours", #selector(toggleWorkHours))
        menu.addItem(.separator())
        ringItem = add("Floating Timer", #selector(toggleRing))
        bellItem = add("Ring Every Hour", #selector(toggleBell))
        statusItem.menu = menu

        alarm.onChange = { [weak self] in self?.refresh() }
        ringWanted = isPreview || defaults.bool(forKey: "showHourBuddy")
        ring = HourRing(onTap: { [weak self] in
            if self?.hours.isOverdue == true { self?.checkIn() }
        }, onHide: { [weak self] in self?.toggleRing() })

        if isPreview { applyPreview() }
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
        ring.render(hours, now: now)
        ring.setVisible(ringWanted && hours.isActive)
        if hours.isOverdue {
            statusItem.button?.title = " Check in"
        } else if hours.isActive, let next = hours.nextCheckIn {
            statusItem.button?.title = " " + Self.clock(next.timeIntervalSince(now))
        } else {
            statusItem.button?.title = ""
        }
        if hours.isActive || hours.endedAt != nil {
            let label = hours.isActive ? "Today" : "Last session"
            summaryItem.title = "\(label): \(Self.duration(hours.workedSeconds(now: now))) worked, \(Self.duration(hours.lostSeconds(now: now))) lost"
        } else {
            summaryItem.title = "Work hours are off"
        }
        summaryItem.isHidden = !hours.isActive && hours.endedAt == nil
        statusItem.button?.appearsDisabled = !hours.isActive
        statusItem.button?.setAccessibilityLabel("Work hours. " + summaryItem.title)
        workItem.title = hours.isActive ? "End Work Hours" : "Start Work Hours"
        checkInItem.isHidden = !hours.isOverdue
        ringItem.state = ringWanted ? .on : .off
        bellItem.state = defaults.bool(forKey: "checkInBell") ? .on : .off
        stopItem.isHidden = !alarm.isRinging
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

    @objc private func toggleRing() {
        ringWanted.toggle()
        if !isPreview { defaults.set(ringWanted, forKey: "showHourBuddy") }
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

    /// `--hours running` shows a running hour; `--hours checkin` shows a due check-in.
    private func applyPreview() {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "--hours"), index + 1 < args.count else { return }
        let now = Date()
        switch args[index + 1] {
        case "running": hours.start(now: now.addingTimeInterval(-60))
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
