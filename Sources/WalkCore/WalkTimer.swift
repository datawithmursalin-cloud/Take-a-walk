import Foundation

public struct WalkSettings: Codable, Equatable, Sendable {
    public var deskMinutes: Int
    public var walkMinutes: Int
    public var awayMinutes: Int
    public var soundEnabled: Bool

    public init(deskMinutes: Int = 30, walkMinutes: Int = 10,
                awayMinutes: Int = 10, soundEnabled: Bool = true) {
        self.deskMinutes = min(240, max(1, deskMinutes))
        self.walkMinutes = min(60, max(1, walkMinutes))
        self.awayMinutes = min(120, max(1, awayMinutes))
        self.soundEnabled = soundEnabled
    }
}

public struct WalkTimer: Sendable {
    public enum Phase: Equatable, Sendable {
        case awaitingDesk, working, walkDue, walking, breakFinished, away, paused
    }

    public enum Event: Equatable, Sendable {
        case confirmDesk, walkReminder, walkFinished
    }

    public private(set) var phase: Phase = .awaitingDesk
    public private(set) var settings: WalkSettings
    /// Since when nobody has been sitting. The desk timer stands still until someone is.
    public private(set) var awaySince: Date?
    /// When the current sitting, or the current time away, began.
    private var since: Date?
    private var walkEnd: Date?
    private var pausedElapsed: TimeInterval = 0
    private var deskPromptSent = false

    public init(settings: WalkSettings = WalkSettings()) {
        self.settings = settings
    }

    private var deskLimit: TimeInterval { Double(settings.deskMinutes * 60) }

    /// Called with the system's elapsed time since any keyboard/mouse input.
    /// Reading idle time does not read or store the input itself.
    public mutating func tick(now: Date, idleSeconds: TimeInterval) -> Event? {
        if (phase == .awaitingDesk || phase == .away),
           idleSeconds >= Double(settings.awayMinutes * 60) {
            deskPromptSent = false
        }
        if (phase == .working || phase == .walkDue),
           idleSeconds >= Double(settings.awayMinutes * 60) {
            markAway(since: now.addingTimeInterval(-idleSeconds))
        }

        switch phase {
        case .awaitingDesk, .away:
            if idleSeconds < 2, !deskPromptSent {
                deskPromptSent = true
                return .confirmDesk
            }
        case .working:
            if awaySince == nil, elapsed(now: now) >= deskLimit {
                phase = .walkDue
                return .walkReminder
            }
        case .walking:
            if let walkEnd, now >= walkEnd {
                phase = .breakFinished
                return .walkFinished
            }
        case .walkDue, .breakFinished, .paused:
            break
        }
        return nil
    }

    public mutating func confirmDesk(now: Date) {
        guard [.awaitingDesk, .away, .walking, .breakFinished].contains(phase) else { return }
        phase = .working
        since = now
    }

    public mutating func startWalk(now: Date) {
        guard phase == .working || phase == .walkDue else { return }
        phase = .walking
        awaySince = nil
        since = now
        walkEnd = now.addingTimeInterval(Double(settings.walkMinutes * 60))
    }

    /// An absence that was already running keeps its earlier start.
    public mutating func markAway(since left: Date) {
        guard phase == .working || phase == .walkDue || phase == .awaitingDesk || phase == .away else { return }
        since = leftDesk ?? left
        phase = .away
        awaySince = nil
        deskPromptSent = false
    }

    /// Freezes the desk timer at the moment someone got up; nil lets it run on.
    public mutating func setAway(since left: Date?, now: Date) {
        guard phase == .working || phase == .walkDue else { return }
        if let left {
            awaySince = awaySince ?? left
            withdrawEarlyReminder(now: now)
        } else if let left = awaySince {
            since = since?.addingTimeInterval(now.timeIntervalSince(left))
            awaySince = nil
        }
    }

    public mutating func pause(now: Date) {
        guard phase == .working else { return }
        pausedElapsed = elapsed(now: now)
        awaySince = nil
        phase = .paused
    }

    public mutating func resume(now: Date) {
        guard phase == .paused else { return }
        phase = .working
        since = now.addingTimeInterval(-pausedElapsed)
    }

    /// A changed desk duration only moves the limit: the time already spent sitting stays.
    /// An ongoing walk keeps its original length.
    public mutating func updateSettings(_ settings: WalkSettings, now: Date) {
        self.settings = settings
        withdrawEarlyReminder(now: now)
    }

    /// The limit went up, or the sitting turned out to have ended before it was reached.
    private mutating func withdrawEarlyReminder(now: Date) {
        if phase == .walkDue, elapsed(now: now) < deskLimit { phase = .working }
    }

    /// When someone got up, or nil while they sit, pause by hand or haven't sat down yet.
    public var leftDesk: Date? {
        switch phase {
        case .working, .walkDue: awaySince
        case .walking, .breakFinished, .away: since
        case .awaitingDesk, .paused: nil
        }
    }

    /// Seconds sitting, or seconds away during a walk or absence.
    public func elapsed(now: Date) -> TimeInterval {
        if phase == .paused { return pausedElapsed }
        guard phase != .awaitingDesk, let since else { return 0 }
        return max(0, (awaySince ?? now).timeIntervalSince(since))
    }

    public static func clock(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds))
        return s < 3600 ? String(format: "%02d:%02d", s / 60, s % 60)
                        : String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
    }
}
