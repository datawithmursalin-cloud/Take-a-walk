import Foundation

/// Turns "is someone in the chair?" readings into sit-down and get-up decisions.
public struct DeskPresence: Sendable {
    /// `unknown` means the camera can't tell (off, dark or covered) and never changes a timer.
    public enum Reading: Equatable, Sendable { case present, absent, unknown }
    public enum Change: Equatable, Sendable { case satDown, gotUp(at: Date) }

    /// Seconds a reading must hold before it counts.
    static let emptyDelay: TimeInterval = 3
    static let sitDelay: TimeInterval = 5
    static let leaveDelay: TimeInterval = 15
    /// Before a reminder is due, a shorter absence (fetching water) only freezes the desk timer.
    static let shortTrip: TimeInterval = 120

    /// Seconds the camera rests between looks; shorter while a walk is due, so the bell stops soon after you leave.
    static let rest: TimeInterval = 30
    static let restWhenDue: TimeInterval = 10

    /// The latest verdict. It stands while the camera rests.
    public private(set) var reading = Reading.unknown
    /// Whether the camera should be on. It only takes short looks, so its light is mostly off.
    public private(set) var wantsCamera = true
    private var since = Date.distantPast
    private var lastPhase = WalkTimer.Phase.awaitingDesk
    /// Clicking "Start walk" while still seated must not count as coming back.
    private var hasLeft = true
    /// The last moment someone may have been in the chair, and when they left it.
    private var lastHere = Date.distantPast
    private var left = Date.distantPast
    private var firstFrame: Date?
    private var lookedAt = Date.distantPast

    public init() {}

    /// Call every second; `seen` is nil while the camera rests or starts up.
    /// Typing contradicts an empty chair, so then neither counts. The mouse proves nothing:
    /// people use it while standing next to the desk.
    public mutating func update(_ seen: Reading?, keyIdle: TimeInterval = .infinity, inputIdle: TimeInterval = .infinity,
                                phase: WalkTimer.Phase, now: Date) -> Change? {
        let confirmed = phase == .working && lastPhase != .working
        lastPhase = phase
        var new = seen == .absent && keyIdle < 3 ? .unknown : seen ?? reading
        // A desk session confirmed by hand outweighs an older look at an empty chair.
        if confirmed, reading != .present {
            wantsCamera = true
            if seen == nil { new = .unknown }
        }
        if confirmed || (seen != nil && new != .absent) { lastHere = now }
        // It also gets a full absence delay, even if the camera can't see the chair.
        if new != reading || confirmed {
            if new == .absent { left = max(lastHere, now.addingTimeInterval(-inputIdle)) }
            reading = new
            since = now
        }
        let held = now.timeIntervalSince(since)
        schedule(seen: seen != nil, held: held, keyIdle: keyIdle, inputIdle: inputIdle, now: now)

        switch reading {
        case .unknown:
            return nil
        case .present:
            guard held >= Self.sitDelay else { return nil }
            defer { hasLeft = false }
            switch phase {
            case .awaitingDesk, .away: return .satDown
            case .walking, .breakFinished: return hasLeft ? .satDown : nil
            case .working, .walkDue, .paused: return nil
            }
        case .absent:
            if held >= Self.sitDelay { hasLeft = true }
            switch phase {
            case .walkDue where held >= Self.leaveDelay, .working where held >= Self.shortTrip:
                return .gotUp(at: left)
            default:
                return nil
            }
        }
    }

    /// Ends a look once its verdict is firm, and starts the next one when it's due.
    private mutating func schedule(seen: Bool, held: TimeInterval, keyIdle: TimeInterval, inputIdle: TimeInterval, now: Date) {
        if seen {
            // The first frames can be dark, so only a person ends a look at once.
            let first = firstFrame ?? now
            firstFrame = first
            let looked = min(held, now.timeIntervalSince(first))
            let atDesk = lastPhase == .working || lastPhase == .walkDue
            let isFirm = switch reading {
            case .present: atDesk || held >= Self.sitDelay
            case .absent: looked >= (lastPhase == .walkDue ? Self.leaveDelay : Self.emptyDelay)
            case .unknown: now.timeIntervalSince(first) >= Self.emptyDelay
            }
            if isFirm {
                wantsCamera = false
                firstFrame = nil
                lookedAt = now
            }
        } else if !wantsCamera {
            let resting = now.timeIntervalSince(lookedAt)
            // Typing shows you're still there, so it puts off the next look.
            let unsure = reading == .present ? min(resting, keyIdle) : resting
            let someoneIsBack = reading == .absent && inputIdle < resting && resting >= Self.restWhenDue
            wantsCamera = someoneIsBack || unsure >= (lastPhase == .walkDue ? Self.restWhenDue : Self.rest)
        }
    }

    /// When the chair emptied, or nil while someone is there or the camera can't tell.
    public func emptySince(now: Date) -> Date? {
        reading == .absent && now.timeIntervalSince(since) >= Self.emptyDelay ? left : nil
    }

    /// Heights and brightness run from 0 to 1. Small figures are people in the background.
    /// shortcut: fixed sizes assume a webcam within about 1.5 m of the chair, add a setting if a desk needs more.
    public static func reading(faceHeight: Double, bodyHeight: Double, brightness: Double) -> Reading {
        if faceHeight >= 0.1 || bodyHeight >= 0.3 { return .present }
        return brightness < 0.08 ? .unknown : .absent
    }
}
