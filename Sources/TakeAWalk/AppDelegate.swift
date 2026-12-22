import AppKit
import CoreGraphics
import ServiceManagement
import WalkCore
import ReminderAudio

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var engine = WalkTimer()
    private var ticker: Timer?
    private var statusItem: NSStatusItem!
    private let menu = NSMenu()
    private var pauseItem: NSMenuItem!
    private var walkItem: NSMenuItem!
    private var deskItem: NSMenuItem!
    private var stopSoundItem: NSMenuItem!
    private let alarm = ReminderAlarm()
    private let camera = DeskCamera()
    private var presence = DeskPresence()
    private var sittingLog = SittingLog()
    private var logSavedAt = Date.distantPast
    private let statistics = StatisticsWindow()
    private let reminder = ReminderWindow()
    private let preferences = SettingsWindow()
    private let defaults = UserDefaults.standard
    private var loginError: String?
    private var sessionInactive = false
    private var systemSleeping = false
    private var lastTick = Date()
    private var isPreview = false
    /// Hourly check-ins are a separate feature with their own menu bar item.
    private var workHours: WorkHoursController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Keep a UI preview isolated from real preferences and login registration.
        isPreview = ProcessInfo.processInfo.arguments.contains("--preview")
            || Bundle.main.object(forInfoDictionaryKey: "TakeAWalkPreview") as? Bool == true
        if !isPreview, let data = defaults.data(forKey: "walkSettings"),
           let stored = try? JSONDecoder().decode(WalkSettings.self, from: data) {
            engine = WalkTimer(settings: WalkSettings(deskMinutes: stored.deskMinutes,
                              walkMinutes: stored.walkMinutes, awayMinutes: stored.awayMinutes,
                              soundEnabled: stored.soundEnabled))
        }
        if !isPreview, let data = defaults.data(forKey: "sittingLog"),
           let stored = try? JSONDecoder().decode(SittingLog.self, from: data) {
            sittingLog = stored
        }
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        workHours = WorkHoursController(isPreview: isPreview)
        statusItem.button?.image = NSImage(systemSymbolName: "figure.walk", accessibilityDescription: "Take a Walk")
        statusItem.button?.imagePosition = .imageLeading
        statusItem.button?.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        menu.delegate = self
        menu.autoenablesItems = false
        // Only what applies right now is visible.
        walkItem = addItem("Start Walk Now", action: #selector(startWalk))
        deskItem = addItem("I'm Back on My Desk", action: #selector(confirmDesk))
        stopSoundItem = addItem("Stop Ringing", action: #selector(stopRinging))
        pauseItem = addItem("Pause", action: #selector(togglePause))
        menu.addItem(.separator())
        addItem("Statistics…", action: #selector(showStatistics))
        addItem("Settings…", action: #selector(showSettings), key: ",")
        addItem("Quit Take a Walk", action: #selector(quit), key: "q")
        statusItem.menu = menu

        reminder.onPrimary = { [weak self] in self?.primaryAction() }
        reminder.onSilence = { [weak self] in self?.alarm.stop() }
        alarm.onChange = { [weak self] in self?.refresh() }
        preferences.onTestSound = { [weak self] in
            guard let self else { return }
            if self.alarm.isRinging { self.alarm.stop() } else { self.alarm.start() }
        }
        preferences.onSave = { [weak self] settings, loginWanted, cameraWanted in
            guard let self else { return }
            self.engine.updateSettings(settings, now: Date())
            if !settings.soundEnabled { self.alarm.stop() }
            if !self.isPreview {
                self.defaults.set(try? JSONEncoder().encode(settings), forKey: "walkSettings")
                self.defaults.set(cameraWanted, forKey: "useCamera")
                // Other changes must not switch login startup back on after macOS turned it off.
                if loginWanted != self.defaults.bool(forKey: "startAtLogin") {
                    self.defaults.set(loginWanted, forKey: "startAtLogin")
                    self.configureLogin(wanted: loginWanted)
                }
            }
            self.refresh()
        }
        preferences.onOpenLoginSettings = { SMAppService.openSystemSettingsLoginItems() }

        if !isPreview {
            if defaults.object(forKey: "startAtLogin") == nil {
                defaults.set(true, forKey: "startAtLogin")
                configureLogin(wanted: true)
            }
            // Respect a later OS-level disable; never automatically re-register it.
            observeWorkspace()
            ticker = Timer(timeInterval: 1, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
            RunLoop.main.add(ticker!, forMode: .common)
            tick()
        } else {
            applyPreview()
        }
        refresh()
    }

    @discardableResult
    private func addItem(_ title: String, action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        menu.addItem(item)
        return item
    }

    @objc private func tick() {
        guard !sessionInactive, !systemSleeping else { return }
        let now = Date()
        // A missed workspace notification or a long process suspension should
        // never result in immediately ringing an overdue desk reminder on wake.
        if now.timeIntervalSince(lastTick) > 120 { engine.markAway() }
        lastTick = now
        let previousPhase = engine.phase
        let anyInput = CGEventType(rawValue: UInt32.max)!
        let inputIdle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
        let keyIdle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
        let seen = camera.reading
        switch presence.update(seen, keyIdle: keyIdle, inputIdle: inputIdle, phase: engine.phase, now: now) {
        case .satDown:
            confirmDesk()
        case .gotUp(let left):
            alarm.stop()
            engine.startWalk(now: left)
            reminder.window.orderOut(nil)
        case nil:
            break
        }
        engine.setAway(since: presence.emptySince(now: now), now: now)
        // Between looks, typing counts. Without a verdict from the camera, so does a running desk session.
        let isSeated = seen == .present || (presence.reading == .present && keyIdle < 3)
            || (presence.reading == .unknown && [.working, .walkDue].contains(engine.phase))
        if isSeated, sittingLog.seated(at: now) || now.timeIntervalSince(logSavedAt) >= 60 {
            saveSittingLog()
        }
        // While the camera can see, it decides who is away: 2 seconds is too short to
        // mark you away and too long to ask whether you're back.
        let idle = camera.isSettling || presence.reading != .unknown ? 2 : inputIdle
        if let event = engine.tick(now: now, idleSeconds: idle) {
            refresh()
            if event == .walkReminder || event == .walkFinished, engine.settings.soundEnabled { alarm.start() }
            reminder.show()
        } else {
            if engine.phase == .away, previousPhase != .away {
                alarm.stop()
                reminder.window.orderOut(nil)
            }
            refresh()
        }
    }

    private func refresh() {
        let now = Date()
        camera.setEnabled(!isPreview && defaults.bool(forKey: "useCamera") && !sessionInactive
                          && !systemSleeping && engine.phase != .paused, looking: presence.wantsCamera)
        preferences.updateCameraStatus(camera.status)
        reminder.render(engine, now: now)
        reminder.setRinging(alarm.isRinging)
        preferences.updateAudioStatus(isRinging: alarm.isRinging, error: alarm.errorMessage)
        preferences.updateLoginStatus(loginProblem)
        if statistics.window.isVisible { statistics.update(sittingLog, now: now) }
        let state: String, summary: String
        switch engine.phase {
        case .awaitingDesk: state = ""; summary = "Waiting for you to sit down"
        case .away: state = ""; summary = "Away"
        case .working:
            state = engine.countdown(now: now)
            summary = engine.awaySince == nil ? "Next walk in \(state)" : "Paused, your chair is empty"
        case .walkDue: state = "Walk"; summary = "Time to take a walk"
        case .walking: state = engine.countdown(now: now); summary = "Walking, \(state) left"
        case .breakFinished: state = "Back?"; summary = "Walk finished"
        case .paused: state = engine.countdown(now: now); summary = "Paused"
        }
        statusItem.button?.title = state.isEmpty ? "" : " " + state
        // Dimmed whenever no timer is running.
        statusItem.button?.appearsDisabled = engine.awaySince != nil || [.awaitingDesk, .away, .paused].contains(engine.phase)
        statusItem.button?.toolTip = summary
        statusItem.button?.setAccessibilityLabel("Take a Walk. " + summary)
        pauseItem.title = engine.phase == .paused ? "Resume" : "Pause"
        pauseItem.isHidden = engine.phase != .working && engine.phase != .paused
        walkItem.isHidden = engine.phase != .working && engine.phase != .walkDue
        deskItem.isHidden = ![.awaitingDesk, .away, .walking, .breakFinished].contains(engine.phase)
        stopSoundItem.isHidden = !alarm.isRinging
    }

    private var loginProblem: String? {
        if let loginError { return loginError }
        guard !isPreview, defaults.bool(forKey: "startAtLogin"), SMAppService.mainApp.status != .enabled else { return nil }
        return "Allow this in System Settings…"
    }

    private func configureLogin(wanted: Bool) {
        loginError = nil
        do {
            if wanted {
                if SMAppService.mainApp.status == .notRegistered || SMAppService.mainApp.status == .notFound {
                    try SMAppService.mainApp.register()
                }
            } else if SMAppService.mainApp.status != .notRegistered {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            loginError = error.localizedDescription
        }
    }

    private func primaryAction() {
        alarm.stop()
        switch engine.phase {
        case .awaitingDesk, .away, .walking, .breakFinished:
            engine.confirmDesk(now: Date())
        case .working, .walkDue:
            engine.startWalk(now: Date())
        case .paused:
            engine.resume(now: Date())
        }
        reminder.window.orderOut(nil)
        refresh()
    }

    @objc private func startWalk() {
        alarm.stop()
        engine.startWalk(now: Date())
        reminder.window.orderOut(nil)
        refresh()
    }
    @objc private func confirmDesk() {
        alarm.stop()
        engine.confirmDesk(now: Date())
        reminder.window.orderOut(nil)
        refresh()
    }
    @objc private func stopRinging() {
        alarm.stop()
        reminder.window.orderOut(nil)
        refresh()
    }
    @objc private func togglePause() {
        alarm.stop()
        if engine.phase == .paused { engine.resume(now: Date()) } else { engine.pause(now: Date()) }
        refresh()
    }
    private func saveSittingLog() {
        defaults.set(try? JSONEncoder().encode(sittingLog), forKey: "sittingLog")
        // A copy to open in Numbers or Excel; the app never reads it back.
        let folder = URL.applicationSupportDirectory.appending(path: "Take a Walk")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? sittingLog.csv().write(to: folder.appending(path: "sittings.csv"), atomically: true, encoding: .utf8)
        logSavedAt = Date()
    }
    @objc private func showStatistics() {
        statistics.update(sittingLog, now: Date())
        statistics.show()
    }
    @objc private func showSettings() {
        preferences.show(settings: engine.settings, loginWanted: defaults.bool(forKey: "startAtLogin"),
                         cameraWanted: defaults.bool(forKey: "useCamera"))
    }
    @objc private func quit() { alarm.stop(); NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) {
        alarm.stop()
        workHours?.shutdown()
        if !isPreview { saveSittingLog() }
    }
    func menuWillOpen(_ menu: NSMenu) { refresh() }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        refresh()
        reminder.show()
        return true
    }

    private func observeWorkspace() {
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        center.addObserver(self, selector: #selector(sessionResigned), name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(sessionBecameActive), name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(sessionResigned),
            name: NSNotification.Name("com.apple.screenIsLocked"), object: nil)
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(sessionBecameActive),
            name: NSNotification.Name("com.apple.screenIsUnlocked"), object: nil)
    }
    @objc private func willSleep() { systemSleeping = true; handleAbsence() }
    @objc private func didWake() { systemSleeping = false; lastTick = Date() }
    @objc private func sessionResigned() { sessionInactive = true; handleAbsence() }
    @objc private func sessionBecameActive() { sessionInactive = false; lastTick = Date() }
    private func handleAbsence() {
        alarm.stop()
        engine.markAway()
        presence = DeskPresence()
        reminder.window.orderOut(nil)
        refresh()
    }

    private func applyPreview() {
        let args = ProcessInfo.processInfo.arguments
        let value = args.firstIndex(of: "--phase").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } ?? "due"
        let now = Date()
        if value != "desk" { engine.confirmDesk(now: now.addingTimeInterval(-1800)) }
        if value == "working" { engine = WalkTimer(); engine.confirmDesk(now: now) }
        if value == "due" || value == "walking" || value == "back" {
            _ = engine.tick(now: now, idleSeconds: 0)
        }
        if value == "walking" { engine.startWalk(now: now) }
        if value == "back" {
            engine.startWalk(now: now.addingTimeInterval(-600))
            _ = engine.tick(now: now, idleSeconds: 0)
        }
        refresh()
        reminder.show()
    }
}
