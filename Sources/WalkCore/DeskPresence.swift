import Foundation

/// Turns what the camera saw into sit-down and get-up decisions.
public struct DeskPresence: Sendable {
    /// Eyes mean sitting, a body without eyes means standing, nobody means away.
    /// `unknown` means the camera can't tell (off, dark or covered) and never changes a timer.
    public enum Reading: Equatable, Sendable {
        case sitting, standing, away, unknown
        var isUp: Bool { self == .standing || self == .away }
    }
    public enum Change: Equatable, Sendable { case satDown, gotUp(at: Date) }

    /// Seconds without eyes before you count as up, because looking down hides them too.
    static let upDelay: TimeInterval = 5
    /// A shorter time up (fetching water) only freezes the desk timer.
    static let shortTrip: TimeInterval = 120

    /// Without input, the camera looks once a minute. While you use the mouse or keyboard, that
    /// already shows you're there, so it only checks now and then that you haven't stood up.
    static let rest: TimeInterval = 60
    static let restWhileActive: TimeInterval = 300
    /// After an empty chair, only input asks for a new look, and not the input that ended the last one.
    static let restWhenAway: TimeInterval = 10
    /// After this long without input, nobody is coming back soon: no more looks until the next input.
    static let giveUp: TimeInterval = 3600

    /// The latest verdict. It stands while the camera rests.
    public private(set) var reading = Reading.unknown
    /// Whether the camera should be on. It only takes short looks, so its light is mostly off.
    public private(set) var wantsCamera = true
    private var since = Date.distantPast
    private var lastPhase = WalkTimer.Phase.awaitingDesk
    /// Clicking "Start walk" while still seated must not count as coming back.
    private var hasLeft = true
    /// The last moment someone may have been sitting, and when they got up.
    private var lastHere = Date.distantPast
    private var left = Date.distantPast
    private var firstFrame: Date?
    private var lookedAt = Date.distantPast

    public init() {}

    /// Call every second; `seen` is nil while the camera rests or starts up.
    public mutating func update(_ seen: Reading?, inputIdle: TimeInterval = .infinity,
                                phase: WalkTimer.Phase, now: Date) -> Change? {
        let confirmed = phase == .working && lastPhase != .working && lastPhase != .walkDue
        lastPhase = phase
        var new = verdict(seen, inputIdle: inputIdle, now: now)
        // A desk session confirmed by hand outweighs an older look at an empty chair.
        if confirmed, reading != .sitting {
            wantsCamera = true
            if seen == nil { new = .unknown }
        }
        if confirmed || seen == .sitting || (seen != nil && new == .unknown) { lastHere = now }
        // It also gets a full delay, even if the camera can't see the chair.
        if new.isUp != reading.isUp || new == .unknown && reading != .unknown || confirmed {
            if new.isUp { left = max(lastHere, now.addingTimeInterval(-inputIdle)) }
            since = now
        }
        reading = new
        let held = now.timeIntervalSince(since)
        schedule(seen: seen, held: held, inputIdle: inputIdle, now: now)

        switch reading {
        case .unknown:
            return nil
        case .sitting:
            defer { hasLeft = false }
            switch phase {
            case .awaitingDesk, .away: return .satDown
            case .walking, .breakFinished: return hasLeft ? .satDown : nil
            case .working, .walkDue, .paused: return nil
            }
        case .standing, .away:
            guard held >= Self.upDelay else { return nil }
            hasLeft = true
            let isShort = now.timeIntervalSince(left) < Self.shortTrip
            return (phase == .working || phase == .walkDue) && !isShort ? .gotUp(at: left) : nil
        }
    }

    /// Weighs a frame against the mouse and keyboard and the rest of the same look.
    private func verdict(_ seen: Reading?, inputIdle: TimeInterval, now: Date) -> Reading {
        switch seen {
        case nil:
            return reading == .standing && inputIdle >= Self.giveUp ? .away : reading
        case .unknown:
            // The first frames can be dark.
            return now.timeIntervalSince(firstFrame ?? now) < Self.upDelay ? reading : .unknown
        case .away:
            // Someone uses the Mac but isn't in view: they stand so close that their head is out of the picture.
            // One frame that misses a body it saw a moment ago doesn't mean they left.
            return inputIdle < 3 || (reading == .standing && firstFrame != nil) ? .standing : .away
        case .sitting, .standing:
            return seen!
        }
    }

    /// Ends a look once its verdict is firm, and starts the next one when it's due.
    private mutating func schedule(seen: Reading?, held: TimeInterval, inputIdle: TimeInterval, now: Date) {
        if let seen {
            let first = firstFrame ?? now
            firstFrame = first
            let looked = now.timeIntervalSince(first)
            // Eyes settle it at once; anything else needs a few seconds.
            if seen == .sitting || looked >= Self.upDelay && (seen == .unknown || held >= Self.upDelay) {
                wantsCamera = false
                firstFrame = nil
                lookedAt = now
            }
        } else if !wantsCamera {
            let resting = now.timeIntervalSince(lookedAt)
            wantsCamera = switch reading {
            case .sitting: min(resting, inputIdle) >= Self.rest || resting >= Self.restWhileActive
            case .standing, .unknown: resting >= Self.rest && inputIdle < Self.giveUp
            case .away: resting >= Self.restWhenAway && inputIdle < resting
            }
        }
    }

    /// When someone got up, or nil while they sit or the camera can't tell.
    public func upSince(now: Date) -> Date? {
        reading.isUp && now.timeIntervalSince(since) >= Self.upDelay ? left : nil
    }

    /// Heights and brightness run from 0 to 1. Small figures are people in the background.
    /// shortcut: fixed sizes assume a webcam within about 1.5 m of the chair, add a setting if a desk needs more.
    public static func reading(faceHeight: Double, seesEyes: Bool, bodyHeight: Double, brightness: Double) -> Reading {
        if faceHeight >= 0.1 { return seesEyes ? .sitting : .standing }
        if bodyHeight >= 0.3 { return .standing }
        return brightness < 0.08 ? .unknown : .away
    }
}
