import Foundation

/// Hourly check-in tracker. A check-in falls due at every clock hour (6:00, 7:00…);
/// the time between a due check-in and your confirmation counts as lost work.
/// Codable so a session survives relaunch and can later sync between devices.
public struct WorkHours: Codable, Equatable, Sendable {
    public struct CheckIn: Codable, Equatable, Sendable {
        public let due: Date
        public let confirmed: Date
        public var lostSeconds: TimeInterval { max(0, confirmed.timeIntervalSince(due)) }
    }

    public private(set) var startedAt: Date?
    public private(set) var endedAt: Date?
    public private(set) var nextCheckIn: Date?
    /// The missed check-in's due time; lost time keeps growing from here until you confirm.
    public private(set) var overdueSince: Date?
    public private(set) var checkIns: [CheckIn] = []

    public init() {}

    public var isActive: Bool { startedAt != nil && endedAt == nil }
    public var isOverdue: Bool { isActive && overdueSince != nil }

    public mutating func start(now: Date, calendar: Calendar = .current) {
        guard !isActive else { return }
        self = WorkHours()
        startedAt = now
        nextCheckIn = Self.nextHour(after: now, calendar: calendar)
    }

    /// Returns true once, when a check-in becomes due. After sleep, the earliest
    /// missed hour is used, so every minute since then counts as lost.
    public mutating func tick(now: Date) -> Bool {
        guard isActive, overdueSince == nil, let due = nextCheckIn, now >= due else { return false }
        overdueSince = due
        nextCheckIn = nil
        return true
    }

    public mutating func checkIn(now: Date, calendar: Calendar = .current) {
        guard isActive, let due = overdueSince else { return }
        checkIns.append(CheckIn(due: due, confirmed: max(now, due)))
        overdueSince = nil
        nextCheckIn = Self.nextHour(after: now, calendar: calendar)
    }

    /// Ends the session; an unconfirmed check-in stays lost up to this moment.
    public mutating func stop(now: Date) {
        guard isActive else { return }
        if let due = overdueSince {
            checkIns.append(CheckIn(due: due, confirmed: max(now, due)))
            overdueSince = nil
        }
        nextCheckIn = nil
        endedAt = now
    }

    public func lostSeconds(now: Date) -> TimeInterval {
        let end = endedAt ?? now
        let pending = overdueSince.map { max(0, end.timeIntervalSince($0)) } ?? 0
        return checkIns.reduce(pending) { $0 + $1.lostSeconds }
    }

    public func workedSeconds(now: Date) -> TimeInterval {
        guard let startedAt else { return 0 }
        let elapsed = (endedAt ?? now).timeIntervalSince(startedAt)
        return max(0, elapsed - lostSeconds(now: now))
    }

    static func nextHour(after date: Date, calendar: Calendar) -> Date? {
        calendar.nextDate(after: date, matching: DateComponents(minute: 0, second: 0), matchingPolicy: .nextTime)
    }
}
