import Foundation
import WalkCore

private let start = Date(timeIntervalSince1970: 1_800_000_000)
private func clock(_ timer: WalkTimer, _ now: Date) -> String { WalkTimer.clock(timer.elapsed(now: now)) }

func waitsForExplicitDeskConfirmation() {
    var timer = WalkTimer()
    expect(timer.tick(now: start, idleSeconds: 20) == nil)
    expect(timer.tick(now: start, idleSeconds: 0) == .confirmDesk)
    expect(timer.tick(now: start.addingTimeInterval(1), idleSeconds: 0) == nil)
    expect(timer.phase == .awaitingDesk)
    expect(timer.elapsed(now: start) == 0)
    timer.confirmDesk(now: start)
    expect(clock(timer, start) == "00:00")
}

func oneReminderAtDeadlineAndNoAutomaticWalk() {
    var timer = WalkTimer()
    timer.confirmDesk(now: start)
    expect(timer.tick(now: start.addingTimeInterval(1799), idleSeconds: 0) == nil)
    expect(clock(timer, start.addingTimeInterval(1799.2)) == "29:59")
    expect(timer.tick(now: start.addingTimeInterval(1800), idleSeconds: 0) == .walkReminder)
    expect(timer.phase == .walkDue)
    expect(timer.tick(now: start.addingTimeInterval(1801), idleSeconds: 0) == nil)
    expect(timer.tick(now: start.addingTimeInterval(2500), idleSeconds: 0) == nil)
    expect(timer.phase == .walkDue)
    // Past the limit it keeps counting.
    expect(clock(timer, start.addingTimeInterval(2100)) == "35:00")
    expect(clock(timer, start.addingTimeInterval(4500)) == "1:15:00")
}

func walkStartsWhenClickedAndWaitsForReturn() {
    var timer = WalkTimer()
    timer.confirmDesk(now: start)
    _ = timer.tick(now: start.addingTimeInterval(1800), idleSeconds: 0)
    let clicked = start.addingTimeInterval(1900)
    timer.startWalk(now: clicked)
    expect(clock(timer, clicked) == "00:00" && timer.leftDesk == clicked)
    expect(timer.tick(now: clicked.addingTimeInterval(599), idleSeconds: 900) == nil)
    expect(timer.tick(now: clicked.addingTimeInterval(600), idleSeconds: 1200) == .walkFinished)
    expect(timer.tick(now: clicked.addingTimeInterval(900), idleSeconds: 0) == nil)
    expect(timer.phase == .breakFinished && clock(timer, clicked.addingTimeInterval(900)) == "15:00")
    let returned = clicked.addingTimeInterval(1200)
    timer.confirmDesk(now: returned)
    expect(timer.phase == .working)
    expect(clock(timer, returned) == "00:00")
}

func inputDuringWalkDoesNotAutomaticallyRestartDeskTimer() {
    var timer = WalkTimer()
    timer.confirmDesk(now: start)
    timer.startWalk(now: start)
    expect(timer.tick(now: start.addingTimeInterval(300), idleSeconds: 0) == nil)
    expect(timer.phase == .walking)
    timer.confirmDesk(now: start.addingTimeInterval(300))
    expect(clock(timer, start.addingTimeInterval(300)) == "00:00")
}

func idleWinsOverOverdueDeskReminder() {
    var timer = WalkTimer()
    timer.confirmDesk(now: start)
    expect(timer.tick(now: start.addingTimeInterval(1800), idleSeconds: 600) == nil)
    // Away counts from the last input, not from when the app noticed.
    expect(timer.phase == .away && timer.leftDesk == start.addingTimeInterval(1200))
    expect(timer.tick(now: start.addingTimeInterval(1801), idleSeconds: 0) == .confirmDesk)
    expect(timer.phase == .away)
    timer.confirmDesk(now: start.addingTimeInterval(1802))
    expect(clock(timer, start.addingTimeInterval(1802)) == "00:00")
}

func dismissedDeskPromptCanReappearAfterAnotherAbsence() {
    var timer = WalkTimer()
    expect(timer.tick(now: start, idleSeconds: 0) == .confirmDesk)
    expect(timer.tick(now: start.addingTimeInterval(600), idleSeconds: 600) == nil)
    expect(timer.tick(now: start.addingTimeInterval(601), idleSeconds: 0) == .confirmDesk)
}

func eachReturnPromptsOnlyOnce() {
    var timer = WalkTimer()
    timer.confirmDesk(now: start)
    timer.markAway(since: start)
    expect(timer.tick(now: start, idleSeconds: 0) == .confirmDesk)
    expect(timer.tick(now: start.addingTimeInterval(1), idleSeconds: 0) == nil)
    _ = timer.tick(now: start.addingTimeInterval(700), idleSeconds: 700)
    expect(timer.tick(now: start.addingTimeInterval(701), idleSeconds: 0) == .confirmDesk)
}

func manualPausePreservesSittingTime() {
    var timer = WalkTimer()
    timer.confirmDesk(now: start)
    timer.pause(now: start.addingTimeInterval(120))
    expect(clock(timer, start.addingTimeInterval(9000)) == "02:00")
    expect(timer.tick(now: start.addingTimeInterval(9000), idleSeconds: 9000) == nil)
    expect(timer.phase == .paused)
    timer.resume(now: start.addingTimeInterval(9000))
    expect(timer.tick(now: start.addingTimeInterval(10679), idleSeconds: 0) == nil)
    expect(timer.tick(now: start.addingTimeInterval(10680), idleSeconds: 0) == .walkReminder)
}

func sleepDuringWorkRequiresNewConfirmation() {
    var timer = WalkTimer()
    timer.confirmDesk(now: start)
    timer.markAway(since: start)
    expect(timer.phase == .away)
    expect(timer.tick(now: start.addingTimeInterval(7200), idleSeconds: 0) == .confirmDesk)
    expect(timer.phase == .away)
}

func sleepDuringWalkPreservesBreakAndReturnRequirement() {
    var timer = WalkTimer()
    timer.confirmDesk(now: start)
    timer.startWalk(now: start)
    timer.markAway(since: start)
    expect(timer.phase == .walking)
    expect(timer.tick(now: start.addingTimeInterval(7200), idleSeconds: 0) == .walkFinished)
    expect(timer.phase == .breakFinished)
}

func aChangedLimitKeepsTheSittingTime() {
    var timer = WalkTimer()
    timer.confirmDesk(now: start)
    _ = timer.tick(now: start.addingTimeInterval(1800), idleSeconds: 0)
    let changed = start.addingTimeInterval(1860)
    timer.updateSettings(WalkSettings(deskMinutes: 45, walkMinutes: 5), now: changed)
    expect(timer.phase == .working && clock(timer, changed) == "31:00")
    expect(timer.tick(now: start.addingTimeInterval(2699), idleSeconds: 0) == nil)
    expect(timer.tick(now: start.addingTimeInterval(2700), idleSeconds: 0) == .walkReminder)
    timer.startWalk(now: changed)
    timer.updateSettings(WalkSettings(deskMinutes: 60, walkMinutes: 20), now: changed.addingTimeInterval(60))
    expect(timer.tick(now: changed.addingTimeInterval(299), idleSeconds: 0) == nil)
    expect(timer.tick(now: changed.addingTimeInterval(300), idleSeconds: 0) == .walkFinished)
}

func gettingUpFreezesARedTimerToo() {
    var timer = WalkTimer()
    timer.confirmDesk(now: start)
    _ = timer.tick(now: start.addingTimeInterval(1800), idleSeconds: 0)
    timer.setAway(since: start.addingTimeInterval(2100), now: start.addingTimeInterval(2160))
    expect(timer.phase == .walkDue && clock(timer, start.addingTimeInterval(2190)) == "35:00")
    timer.setAway(since: nil, now: start.addingTimeInterval(2200))
    expect(clock(timer, start.addingTimeInterval(2260)) == "36:00")
    expect(timer.tick(now: start.addingTimeInterval(2260), idleSeconds: 0) == nil)

    // The bell rang, but the camera then found you had got up before the limit.
    var early = WalkTimer()
    early.confirmDesk(now: start)
    _ = early.tick(now: start.addingTimeInterval(1800), idleSeconds: 0)
    early.setAway(since: start.addingTimeInterval(1770), now: start.addingTimeInterval(1830))
    expect(early.phase == .working)
    early.setAway(since: nil, now: start.addingTimeInterval(1840))
    expect(early.tick(now: start.addingTimeInterval(1869), idleSeconds: 0) == nil)
    expect(early.tick(now: start.addingTimeInterval(1870), idleSeconds: 0) == .walkReminder)
}

/// At launch after a power cut, the app marks you away since the last moment it saw you.
func timeWithoutPowerCountsAsAway() {
    var timer = WalkTimer()
    timer.markAway(since: start)
    expect(timer.phase == .away && clock(timer, start.addingTimeInterval(7384)) == "2:03:04")
    // Locking the screen later doesn't shorten it.
    timer.markAway(since: start.addingTimeInterval(7000))
    expect(timer.leftDesk == start)
    timer.confirmDesk(now: start.addingTimeInterval(7400))
    expect(timer.leftDesk == nil && clock(timer, start.addingTimeInterval(7460)) == "01:00")
}

func changingSoundDoesNotResetWork() {
    var timer = WalkTimer()
    timer.confirmDesk(now: start)
    timer.updateSettings(WalkSettings(soundEnabled: false), now: start.addingTimeInterval(60))
    expect(clock(timer, start.addingTimeInterval(60)) == "01:00")
}

func invalidTransitionsCannotSkipDeskConfirmation() {
    var timer = WalkTimer()
    timer.startWalk(now: start)
    timer.resume(now: start)
    timer.pause(now: start)
    expect(timer.phase == .awaitingDesk)
    timer.confirmDesk(now: start)
    timer.confirmDesk(now: start.addingTimeInterval(120))
    expect(clock(timer, start.addingTimeInterval(120)) == "02:00")
}


func expect(_ condition: @autoclosure () -> Bool,
                    file: StaticString = #filePath, line: UInt = #line) {
    guard condition() else {
        FileHandle.standardError.write(Data("FAIL: \(file):\(line)\n".utf8))
        exit(1)
    }
}

@main
struct WalkCoreChecks {
    @MainActor
    static func main() {
        let tests: [(String, () -> Void)] = [
            ("Waits for explicit desk confirmation", waitsForExplicitDeskConfirmation),
            ("One reminder; no automatic walk", oneReminderAtDeadlineAndNoAutomaticWalk),
            ("Walk starts on click; waits for return", walkStartsWhenClickedAndWaitsForReturn),
            ("Input during walk does not restart work", inputDuringWalkDoesNotAutomaticallyRestartDeskTimer),
            ("Idle beats overdue reminder", idleWinsOverOverdueDeskReminder),
            ("Desk prompt reappears after another absence", dismissedDeskPromptCanReappearAfterAnotherAbsence),
            ("Each return prompts once", eachReturnPromptsOnlyOnce),
            ("Manual pause preserves sitting time", manualPausePreservesSittingTime),
            ("Sleep during work requires confirmation", sleepDuringWorkRequiresNewConfirmation),
            ("Sleep during walk preserves return requirement", sleepDuringWalkPreservesBreakAndReturnRequirement),
            ("A changed limit keeps the sitting time", aChangedLimitKeepsTheSittingTime),
            ("Getting up freezes a red timer too", gettingUpFreezesARedTimerToo),
            ("Time without power counts as away", timeWithoutPowerCountsAsAway),
            ("Sound setting preserves sitting time", changingSoundDoesNotResetWork),
            ("Invalid transitions cannot skip confirmation", invalidTransitionsCannotSkipDeskConfirmation),
            ("Ringing stops at one minute", ringingStopsAtOneMinuteWithoutRepeatingTheNotification),
            ("Acknowledgment stops and releases audio", acknowledgedAlarmStopsAndReleasesItsPlayer),
            ("Restarted alarm gets a full minute", restartingAnAlarmGetsItsOwnFullMinute),
            ("Failed playback is reported", failedAudioStartIsReportedWithoutClaimingToRing),
            ("Interrupted playback is cleaned up", interruptedAudioIsReportedAndCleanedUp),
            ("Tone decodes as soft audio", generatedToneDecodesAsFourSecondsOfSoftAudio),
            ("First check-in is the next clock hour", firstCheckInIsTheNextClockHour),
            ("Late check-in deducts the delay", lateCheckInDeductsTheDelay),
            ("Missed hours keep deducting", missedHoursKeepDeductingUntilConfirmed),
            ("Stopping freezes totals", stoppingFreezesTotalsAndCountsPendingLoss),
            ("Check-in only counts when due", checkInOnlyCountsWhenDue),
            ("Work session survives encoding", sessionSurvivesEncoding),
            ("Eyes confirm the desk at once", eyesConfirmTheDeskAtOnce),
            ("Starting a walk while seated is not a return", startingAWalkWhileSeatedIsNotAReturn),
            ("Getting up after a reminder starts the walk", gettingUpAfterAReminderStartsTheWalk),
            ("Short trips keep the desk timer", shortTripsKeepTheDeskTimer),
            ("Confirming by hand outlasts a blind camera", confirmingByHandOutlastsABlindCamera),
            ("A camera that cannot see changes nothing", aCameraThatCannotSeeChangesNothing),
            ("Frames read as sitting, standing, away or too dark", framesReadAsSittingStandingAwayOrTooDark),
            ("Looking down for a moment is not standing up", lookingDownForAMomentIsNotStandingUp),
            ("Desk timer freezes while the chair is empty", deskTimerFreezesWhileTheChairIsEmpty),
            ("Input without eyes means standing", inputWithoutEyesMeansStanding),
            ("A frozen timer never rings and pauses correctly", aFrozenTimerNeverRingsAndPausesCorrectly),
            ("Sitting log records each sitting and getting up", sittingLogRecordsEachSittingAndGettingUp),
            ("Screentime adds standing to sitting", screentimeAddsStandingToSitting),
            ("Glimpses and passers-by are ignored", glimpsesAndPassersByAreIgnored),
            ("Sitting past midnight is split between days", sittingPastMidnightIsSplitBetweenDays),
            ("Sitting log survives encoding and forgets after a year", sittingLogSurvivesEncodingAndForgetsAfterAYear),
            ("Camera rests between looks and still notices everything", cameraRestsBetweenLooksAndStillNoticesEverything),
            ("Standing up while working is noticed", standingUpWhileWorkingIsNoticed),
            ("Camera gives up after an hour without input", cameraGivesUpAfterAnHourWithoutInput),
            ("Confirming by hand is not undone by an old look", confirmingByHandIsNotUndoneByAnOldLook)
        ]
        for (name, test) in tests {
            test()
            print("PASS: \(name)")
        }
        print("\(tests.count) checks passed.")
    }
}
