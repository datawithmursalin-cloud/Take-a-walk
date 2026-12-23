import Foundation
import WalkCore

private let start = Date(timeIntervalSince1970: 1_800_000_000)
private func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

func eyesConfirmTheDeskAtOnce() {
    for phase in [WalkTimer.Phase.awaitingDesk, .away, .walking, .breakFinished] {
        var presence = DeskPresence()
        for now in 0..<60 { expect(presence.update(.standing, phase: phase, now: at(Double(now))) == nil) }
        expect(presence.update(.sitting, phase: phase, now: at(60)) == .satDown)
    }
}

func startingAWalkWhileSeatedIsNotAReturn() {
    var presence = DeskPresence()
    _ = presence.update(.sitting, phase: .working, now: at(0))
    expect(presence.update(.sitting, phase: .walking, now: at(60)) == nil)
    _ = presence.update(.away, phase: .walking, now: at(61))
    _ = presence.update(.away, phase: .walking, now: at(66))
    expect(presence.update(.sitting, phase: .walking, now: at(300)) == .satDown)
}

// A walk counts from the last moment someone was seen sitting, because the camera rests in between.
func gettingUpAfterAReminderStartsTheWalk() {
    for up in [DeskPresence.Reading.standing, .away] {
        var presence = DeskPresence()
        _ = presence.update(.sitting, phase: .walkDue, now: at(0))
        expect(presence.update(up, phase: .walkDue, now: at(10)) == nil)
        expect(presence.update(up, phase: .walkDue, now: at(119)) == nil && presence.upSince(now: at(119)) == at(0))
        expect(presence.update(up, phase: .walkDue, now: at(120)) == .gotUp(at: at(0)))
    }
}

func shortTripsKeepTheDeskTimer() {
    var presence = DeskPresence()
    _ = presence.update(.sitting, phase: .working, now: at(0))
    _ = presence.update(.away, phase: .working, now: at(10))
    expect(presence.update(.away, phase: .working, now: at(119)) == nil)
    expect(presence.update(.sitting, phase: .working, now: at(130)) == nil)
    // Going from the desk to another room is one absence.
    _ = presence.update(.standing, phase: .working, now: at(200))
    _ = presence.update(nil, phase: .working, now: at(210))
    expect(presence.update(.away, phase: .working, now: at(249)) == nil)
    expect(presence.update(.away, phase: .working, now: at(250)) == .gotUp(at: at(130)))
}

func confirmingByHandOutlastsABlindCamera() {
    var presence = DeskPresence()
    _ = presence.update(.away, phase: .away, now: at(0))
    expect(presence.update(.away, phase: .working, now: at(900)) == nil)
    expect(presence.update(.away, phase: .working, now: at(1019)) == nil)
    expect(presence.update(.away, phase: .working, now: at(1020)) == .gotUp(at: at(900)))
}

func aCameraThatCannotSeeChangesNothing() {
    for phase in [WalkTimer.Phase.awaitingDesk, .away, .working, .walkDue, .walking, .breakFinished, .paused] {
        var presence = DeskPresence()
        expect(presence.update(.unknown, phase: phase, now: at(0)) == nil)
        expect(presence.update(.unknown, phase: phase, now: at(9000)) == nil)
    }
    var paused = DeskPresence()
    _ = paused.update(.away, phase: .paused, now: at(0))
    expect(paused.update(.away, phase: .paused, now: at(9000)) == nil)
}

func framesReadAsSittingStandingAwayOrTooDark() {
    func read(_ face: Double, _ eyes: Bool, _ body: Double, _ light: Double) -> DeskPresence.Reading {
        DeskPresence.reading(faceHeight: face, seesEyes: eyes, bodyHeight: body, brightness: light)
    }
    expect(read(0.25, true, 0, 0.02) == .sitting)
    expect(read(0.25, false, 0, 0.4) == .standing && read(0, false, 0.7, 0.4) == .standing)
    expect(read(0.05, true, 0.2, 0.4) == .away)
    expect(read(0, false, 0, 0.02) == .unknown)
}

func lookingDownForAMomentIsNotStandingUp() {
    var presence = DeskPresence()
    _ = presence.update(.sitting, phase: .working, now: at(0))
    _ = presence.update(nil, phase: .working, now: at(59))
    for now in 60..<65 {
        expect(presence.update(.standing, phase: .working, now: at(Double(now))) == nil)
        expect(presence.upSince(now: at(Double(now))) == nil)
    }
    _ = presence.update(.sitting, phase: .working, now: at(65))
    expect(presence.reading == .sitting && !presence.wantsCamera && presence.upSince(now: at(65)) == nil)
}
