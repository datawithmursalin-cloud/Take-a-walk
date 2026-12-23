import Foundation
import WalkCore

private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}
private let midnight = utc.date(from: DateComponents(year: 2027, month: 1, day: 15))!
private func clock(_ timer: WalkTimer, _ now: Date) -> String { WalkTimer.clock(timer.elapsed(now: now)) }
private func at(_ hour: Double) -> Date { midnight.addingTimeInterval(hour * 3600) }

/// Someone seated from one hour to another, reported every ten seconds.
private func sit(_ log: inout SittingLog, _ from: Double, _ to: Double) {
    for time in stride(from: at(from), through: at(to), by: 10) { _ = log.seated(at: time) }
}

func deskTimerFreezesWhileTheChairIsEmpty() {
    var timer = WalkTimer()
    var presence = DeskPresence()
    timer.confirmDesk(now: midnight)
    func second(_ now: Int, _ reading: DeskPresence.Reading) -> DeskPresence.Change? {
        let time = midnight.addingTimeInterval(Double(now))
        let change = presence.update(reading, phase: timer.phase, now: time)
        timer.setAway(since: presence.upSince(now: time), now: time)
        expect(timer.tick(now: time, idleSeconds: 2) == nil)
        return change
    }
    // Leaves after 5 minutes and is gone for a minute: the time sat when last seen, a second earlier, stays.
    for now in 0..<300 { expect(second(now, .sitting) == nil) }
    for now in 300..<360 { expect(second(now, .away) == nil) }
    expect(clock(timer, midnight.addingTimeInterval(359)) == "04:59")
    expect(second(360, .sitting) == nil)
    expect(timer.awaySince == nil && clock(timer, midnight.addingTimeInterval(360)) == "04:59")
    expect(clock(timer, midnight.addingTimeInterval(420)) == "05:59")
}

func inputWithoutEyesMeansStanding() {
    var presence = DeskPresence()
    for now in 0..<10 { _ = presence.update(.away, inputIdle: 0, phase: .working, now: midnight.addingTimeInterval(Double(now))) }
    expect(presence.reading == .standing && presence.upSince(now: midnight.addingTimeInterval(9)) == midnight)
}

func aFrozenTimerNeverRingsAndPausesCorrectly() {
    var timer = WalkTimer()
    timer.confirmDesk(now: midnight)
    timer.setAway(since: midnight.addingTimeInterval(1790), now: midnight.addingTimeInterval(1793))
    expect(timer.tick(now: midnight.addingTimeInterval(5000), idleSeconds: 2) == nil)
    expect(timer.phase == .working && clock(timer, midnight.addingTimeInterval(5000)) == "29:50")
    timer.pause(now: midnight.addingTimeInterval(5000))
    expect(timer.awaySince == nil && clock(timer, midnight.addingTimeInterval(9000)) == "29:50")
}

func sittingLogRecordsEachSittingAndGettingUp() {
    var log = SittingLog()
    sit(&log, 9, 10)
    sit(&log, 10.25, 10.75)
    let day = log.day(at(12), now: at(12), calendar: utc)
    expect(day.sittings.map(\.start) == [at(9), at(10.25)] && day.sittings.map(\.end) == [at(10), at(10.75)])
    expect(day.seconds == 1.5 * 3600 && day.longest == 3600 && day.timesUp == 2)
    expect(log.day(at(10.75), now: at(10.75), calendar: utc).timesUp == 1)
}

/// Sits an hour, stands half an hour, is gone for half an hour, sits again.
func screentimeAddsStandingToSitting() {
    var seated = SittingLog(), screen = SittingLog()
    sit(&seated, 9, 10); sit(&screen, 9, 10.5)
    sit(&seated, 11, 12); sit(&screen, 11, 12)
    let day = screen.day(at(13), now: at(13), calendar: utc), rows = seated.day(at(13), now: at(13), calendar: utc).sittings
    expect(day.seconds == 2.5 * 3600 && rows.count == 2)
    expect(day.seconds(from: rows[0].start, to: rows[1].start) == 1.5 * 3600)
    expect(day.seconds(from: rows[1].start, to: .distantFuture) == 3600)
    expect(seated.day(at(13), now: at(13), calendar: utc).away(screen: day) == 1800)
    let empty = SittingLog().day(at(13), now: at(13), calendar: utc)
    expect(empty.away(screen: empty) == 0)
}

func glimpsesAndPassersByAreIgnored() {
    var log = SittingLog()
    sit(&log, 9, 9.5)
    _ = log.seated(at: at(9.5).addingTimeInterval(75))
    expect(log.sittings.count == 1)
    _ = log.seated(at: at(11))
    expect(log.sittings.count == 2)
    expect(log.day(at(12), now: at(12), calendar: utc).sittings.count == 1)
}

func sittingPastMidnightIsSplitBetweenDays() {
    var log = SittingLog()
    sit(&log, 23, 25)
    let first = log.day(at(12), now: at(30), calendar: utc), second = log.day(at(30), now: at(30), calendar: utc)
    expect(first.seconds == 3600 && first.timesUp == 0)
    expect(second.seconds == 3600 && second.timesUp == 1)
}

func sittingLogSurvivesEncodingAndForgetsAfterAYear() {
    var log = SittingLog()
    sit(&log, 9, 10)
    let copy = try! JSONDecoder().decode(SittingLog.self, from: JSONEncoder().encode(log))
    expect(copy == log)
    expect(log.csv(timeZone: utc.timeZone) == "Sat down,Got up,Minutes\n2027-01-15 09:00:00,2027-01-15 10:00:00,60\n")
    _ = log.seated(at: at(24 * 367))
    expect(log.sittings.count == 1 && log.sittings[0].start == at(24 * 367))
}

/// A webcam that needs three seconds to deliver its first picture.
private struct SimulatedDesk {
    var timer = WalkTimer(), presence = DeskPresence(), log = SittingLog()
    var now = 0, onFor = 0, litSeconds = 0, lastInput = 0
    var time: Date { midnight.addingTimeInterval(Double(now)) }

    mutating func run(_ seconds: Int, _ scene: DeskPresence.Reading, input: Bool = false) {
        for _ in 0..<seconds {
            now += 1
            if input { lastInput = now }
            let idle = Double(now - lastInput)
            onFor = presence.wantsCamera ? onFor + 1 : 0
            litSeconds += presence.wantsCamera ? 1 : 0
            let seen: DeskPresence.Reading? = onFor > 3 ? scene : nil
            switch presence.update(seen, inputIdle: idle, phase: timer.phase, now: time) {
            case .satDown: timer.confirmDesk(now: time)
            case .gotUp(let left): timer.startWalk(now: left)
            case nil: break
            }
            timer.setAway(since: presence.upSince(now: time), now: time)
            if seen == .sitting || (presence.reading == .sitting && idle < 3) { _ = log.seated(at: time) }
            _ = timer.tick(now: time, idleSeconds: 2)
        }
    }
}

func cameraRestsBetweenLooksAndStillNoticesEverything() {
    var desk = SimulatedDesk()
    desk.run(20, .sitting, input: true)
    expect(desk.timer.phase == .working)

    // Reading without touching anything: a look a minute, never frozen, one unbroken sitting.
    desk.litSeconds = 0
    desk.run(900, .sitting)
    expect(desk.litSeconds < 900 / 12 && desk.timer.leftDesk == nil && desk.log.sittings.count == 1)

    // While working, one look every five minutes.
    desk.run(10, .sitting, input: true)
    desk.litSeconds = 0
    desk.run(600, .sitting, input: true)
    expect(desk.litSeconds <= 8 && desk.log.sittings.count == 1)

    // Leaving freezes the timer within 70 seconds, back at the last input.
    let left = desk.time
    desk.run(70, .away)
    expect(desk.timer.leftDesk == left)

    // Touching the mouse after returning wakes the camera, and the timer carries on.
    let sat = desk.timer.elapsed(now: desk.time)
    desk.run(16, .sitting, input: true)
    expect(desk.timer.leftDesk == nil && desk.timer.elapsed(now: desk.time) - sat < 16)

    // A long absence becomes a walk without another look, and sitting down again ends it.
    desk.run(80, .away)
    desk.litSeconds = 0
    desk.run(200, .away)
    expect(desk.timer.phase == .walking && desk.litSeconds == 0)
    desk.run(6, .sitting, input: true)
    expect(desk.timer.phase == .working && desk.timer.elapsed(now: desk.time) < 6)
}

func standingUpWhileWorkingIsNoticed() {
    var desk = SimulatedDesk()
    desk.run(20, .sitting, input: true)
    desk.run(310, .standing, input: true)
    expect(desk.presence.reading == .standing && desk.timer.leftDesk != nil)
    desk.run(120, .standing, input: true)
    expect(desk.timer.phase == .walking)
    // Sitting down again is noticed within a minute or so.
    desk.run(70, .sitting, input: true)
    expect(desk.timer.phase == .working)
}

func cameraGivesUpAfterAnHourWithoutInput() {
    // A coat on the chair looks like a body without eyes; a dark room shows nothing.
    for scene in [DeskPresence.Reading.standing, .unknown, .away] {
        var desk = SimulatedDesk()
        desk.run(20, .sitting, input: true)
        let left = desk.time
        desk.run(3700, scene)
        desk.litSeconds = 0
        desk.run(7200, scene)
        expect(desk.litSeconds == 0 && desk.presence.reading == (scene == .unknown ? .unknown : .away))
        if scene != .unknown { expect(desk.timer.leftDesk == left) }
        desk.run(6, .sitting, input: true)
        expect(desk.presence.reading == .sitting)
    }
    // Someone watching a film is still sitting, so the camera keeps checking on them.
    var film = SimulatedDesk()
    film.run(20, .sitting, input: true)
    film.run(5400, .sitting)
    expect(film.timer.phase == .walkDue && film.timer.leftDesk == nil && film.log.sittings.count == 1)
}

func confirmingByHandIsNotUndoneByAnOldLook() {
    var desk = SimulatedDesk()
    desk.run(20, .away)
    expect(desk.presence.reading == .away && !desk.presence.wantsCamera)
    desk.timer.confirmDesk(now: desk.time)
    desk.run(3, .sitting, input: true)
    expect(desk.timer.leftDesk == nil && desk.presence.wantsCamera)
    desk.run(5, .sitting)
    expect(desk.timer.leftDesk == nil && desk.presence.reading == .sitting)
}
