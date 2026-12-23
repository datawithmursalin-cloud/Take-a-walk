import Foundation

/// When someone sat at the desk. The end of each sitting is when they got up.
/// A second log holds screentime: the same, but standing at the desk counts too.
/// Holds times only, never anything the camera saw.
public struct SittingLog: Codable, Equatable, Sendable {
    public struct Sitting: Codable, Equatable, Sendable {
        public var start: Date
        public var end: Date
        public var seconds: TimeInterval { end.timeIntervalSince(start) }
    }

    public struct Day: Equatable, Sendable {
        public let start: Date
        public let sittings: [Sitting]
        public let timesUp: Int
        public var seconds: TimeInterval { sittings.reduce(0) { $0 + $1.seconds } }
        /// Seconds of this day's sittings that fall between two moments.
        public func seconds(from: Date, to: Date) -> TimeInterval {
            sittings.reduce(0) { $0 + max(0, min($1.end, to).timeIntervalSince(max($1.start, from))) }
        }
        /// Seconds between the first and last sitting that `screen`, the same day's screentime, doesn't cover.
        public func away(screen: Day) -> TimeInterval {
            guard let first = sittings.first?.start, let last = sittings.last?.start else { return 0 }
            return max(0, last.timeIntervalSince(first) - screen.seconds(from: first, to: last))
        }
        public var longest: TimeInterval { sittings.map(\.seconds).max() ?? 0 }
    }

    /// A shorter gap is the camera resting between looks, not getting up.
    /// Must stay longer than the camera's one-minute rest plus the seconds it takes to start.
    public static let blink: TimeInterval = 90
    /// A shorter sitting is someone passing by.
    static let shortest: TimeInterval = 60
    /// shortcut: a year fits in preferences, move to a file if a longer history is wanted.
    static let keptSeconds: TimeInterval = 365 * 86_400

    public private(set) var sittings: [Sitting] = []

    public init() {}

    /// Call every second while someone is seated. Returns true when a new sitting begins.
    public mutating func seated(at now: Date) -> Bool {
        if let last = sittings.last, abs(now.timeIntervalSince(last.end)) <= Self.blink {
            sittings[sittings.count - 1].end = max(last.end, now)
            return false
        }
        sittings.removeAll { now.timeIntervalSince($0.end) > Self.keptSeconds }
        sittings.append(Sitting(start: now, end: now))
        return true
    }

    /// Local times that spreadsheets read as dates.
    public func csv(timeZone: TimeZone = .current) -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = timeZone
        format.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let rows = sittings.filter { $0.seconds >= Self.shortest }.map {
            "\(format.string(from: $0.start)),\(format.string(from: $0.end)),\(Int($0.seconds / 60))"
        }
        return (["Sat down,Got up,Minutes"] + rows).joined(separator: "\n") + "\n"
    }

    /// One calendar day; a sitting that runs past midnight is split between both days.
    public func day(_ date: Date, now: Date, calendar: Calendar = .current) -> Day {
        let start = calendar.startOfDay(for: date)
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        func isOver(_ sitting: Sitting) -> Bool { now.timeIntervalSince(sitting.end) > Self.blink }
        let kept = sittings.filter {
            $0.end >= start && $0.start < end && ($0.seconds >= Self.shortest || !isOver($0))
        }
        return Day(start: start,
                   sittings: kept.map { Sitting(start: max($0.start, start), end: min($0.end, end)) },
                   timesUp: kept.filter { $0.end < end && isOver($0) }.count)
    }
}
