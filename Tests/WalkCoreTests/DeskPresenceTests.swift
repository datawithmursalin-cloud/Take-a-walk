import Foundation
import WalkCore

private let start = Date(timeIntervalSince1970: 1_800_000_000)
private func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

func sittingDownConfirmsAfterFiveSeconds() {
    for phase in [WalkTimer.Phase.awaitingDesk, .away, .walking, .breakFinished] {
        var presence = DeskPresence()
        expect(presence.update(.present, phase: phase, now: at(0)) == nil)
        expect(presence.update(.present, phase: phase, now: at(4)) == nil)
        expect(presence.update(.present, phase: phase, now: at(5)) == .satDown)
    }
}

func startingAWalkWhileSeatedIsNotAReturn() {
    var presence = DeskPresence()
    _ = presence.update(.present, phase: .working, now: at(0))
    _ = presence.update(.present, phase: .working, now: at(10))
    expect(presence.update(.present, phase: .walking, now: at(60)) == nil)
    _ = presence.update(.absent, phase: .walking, now: at(61))
    _ = presence.update(.absent, phase: .walking, now: at(66))
    _ = presence.update(.present, phase: .walking, now: at(300))
    expect(presence.update(.present, phase: .walking, now: at(305)) == .satDown)
}

// A walk counts from the last moment someone was seen, because the camera rests in between.
func gettingUpAfterAReminderStartsTheWalk() {
    var presence = DeskPresence()
    _ = presence.update(.present, phase: .walkDue, now: at(0))
    expect(presence.update(.absent, phase: .walkDue, now: at(10)) == nil)
    expect(presence.update(.absent, phase: .walkDue, now: at(24)) == nil)
    expect(presence.update(.absent, phase: .walkDue, now: at(25)) == .gotUp(at: at(0)))
}

func shortTripsKeepTheDeskTimer() {
    var presence = DeskPresence()
    _ = presence.update(.present, phase: .working, now: at(0))
    _ = presence.update(.absent, phase: .working, now: at(10))
    expect(presence.update(.absent, phase: .working, now: at(129)) == nil)
    _ = presence.update(.present, phase: .working, now: at(130))
    expect(presence.update(.present, phase: .working, now: at(140)) == nil)
    _ = presence.update(.absent, phase: .working, now: at(200))
    expect(presence.update(.absent, phase: .working, now: at(320)) == .gotUp(at: at(140)))
}

func confirmingByHandOutlastsABlindCamera() {
    var presence = DeskPresence()
    _ = presence.update(.absent, phase: .away, now: at(0))
    expect(presence.update(.absent, phase: .working, now: at(900)) == nil)
    expect(presence.update(.absent, phase: .working, now: at(1019)) == nil)
    expect(presence.update(.absent, phase: .working, now: at(1020)) == .gotUp(at: at(900)))
}

func aCameraThatCannotSeeChangesNothing() {
    for phase in [WalkTimer.Phase.awaitingDesk, .away, .working, .walkDue, .walking, .breakFinished, .paused] {
        var presence = DeskPresence()
        expect(presence.update(.unknown, phase: phase, now: at(0)) == nil)
        expect(presence.update(.unknown, phase: phase, now: at(9000)) == nil)
    }
    var paused = DeskPresence()
    _ = paused.update(.absent, phase: .paused, now: at(0))
    expect(paused.update(.absent, phase: .paused, now: at(9000)) == nil)
}

func framesReadAsPersonEmptyChairOrTooDark() {
    expect(DeskPresence.reading(faceHeight: 0.25, bodyHeight: 0, brightness: 0.4) == .present)
    expect(DeskPresence.reading(faceHeight: 0, bodyHeight: 0.7, brightness: 0.02) == .present)
    expect(DeskPresence.reading(faceHeight: 0.05, bodyHeight: 0.2, brightness: 0.4) == .absent)
    expect(DeskPresence.reading(faceHeight: 0, bodyHeight: 0, brightness: 0.02) == .unknown)
}
