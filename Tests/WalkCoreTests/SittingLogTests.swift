import Foundation
import WalkCore

private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}
private let midnight = utc.date(from: DateComponents(year: 2027, month: 1, day: 15))!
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
        timer.setAway(since: presence.emptySince(now: time), now: time)
        expect(timer.tick(now: time, idleSeconds: 2) == nil)
        return change
    }
    // Leaves after 5 minutes and is gone for a minute: what was left when last seen, a second earlier, stays.
    for now in 0..<300 { expect(second(now, .present) == nil) }
    for now in 300..<360 { expect(second(now, .absent) == nil) }
    expect(timer.countdown(now: midnight.addingTimeInterval(359)) == "25:01")
    expect(second(360, .present) == nil)
    expect(timer.awaySince == nil && timer.countdown(now: midnight.addingTimeInterval(360)) == "25:01")
    expect(timer.countdown(now: midnight.addingTimeInterval(420)) == "24:01")
}

func onlyTypingOutweighsAnEmptyChair() {
    var presence = DeskPresence()
    for now in 0..<10 { _ = presence.update(.absent, keyIdle: 0, phase: .working, now: midnight.addingTimeInterval(Double(now))) }
    expect(presence.reading == .unknown && presence.emptySince(now: midnight.addingTimeInterval(9)) == nil)
    for now in 10..<14 { _ = presence.update(.absent, inputIdle: 0, phase: .working, now: midnight.addingTimeInterval(Double(now))) }
    expect(presence.emptySince(now: midnight.addingTimeInterval(13)) == midnight.addingTimeInterval(10))
}

func aFrozenTimerNeverRingsAndPausesCorrectly() {
    var timer = WalkTimer()
    timer.confirmDesk(now: midnight)
    timer.setAway(since: midnight.addingTimeInterval(1790), now: midnight.addingTimeInterval(1793))
    expect(timer.tick(now: midnight.addingTimeInterval(5000), idleSeconds: 2) == nil)
    expect(timer.phase == .working && timer.countdown(now: midnight.addingTimeInterval(5000)) == "00:10")
    timer.pause(now: midnight.addingTimeInterval(5000))
    expect(timer.awaySince == nil && timer.countdown(now: midnight.addingTimeInterval(9000)) == "00:10")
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

func glimpsesAndPassersByAreIgnored() {
    var log = SittingLog()
    sit(&log, 9, 9.5)
    _ = log.seated(at: at(9.5).addingTimeInterval(29))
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
    var now = 0, onFor = 0, litSeconds = 0
    var time: Date { midnight.addingTimeInterval(Double(now)) }

    mutating func run(_ seconds: Int, inChair: Bool, keyIdle: Double = .infinity, inputIdle: Double = .infinity) {
        for _ in 0..<seconds {
            now += 1
            onFor = presence.wantsCamera ? onFor + 1 : 0
            litSeconds += presence.wantsCamera ? 1 : 0
            let seen: DeskPresence.Reading? = onFor > 3 ? (inChair ? .present : .absent) : nil
            switch presence.update(seen, keyIdle: keyIdle, inputIdle: inputIdle, phase: timer.phase, now: time) {
            case .satDown: timer.confirmDesk(now: time)
            case .gotUp(let left): timer.startWalk(now: left)
            case nil: break
            }
            timer.setAway(since: presence.emptySince(now: time), now: time)
            if seen == .present || (presence.reading == .present && keyIdle < 3) { _ = log.seated(at: time) }
            _ = timer.tick(now: time, idleSeconds: 2)
        }
    }
}

func cameraRestsBetweenLooksAndStillNoticesEverything() {
    var desk = SimulatedDesk()
    desk.run(20, inChair: true)
    expect(desk.timer.phase == .working)

    // Reading without touching anything: mostly dark, never frozen, one unbroken sitting.
    desk.litSeconds = 0
    desk.run(900, inChair: true)
    expect(desk.litSeconds < 900 / 7 && desk.timer.awaySince == nil && desk.log.sittings.count == 1)

    // Typing keeps the camera off altogether.
    desk.run(10, inChair: true, keyIdle: 1, inputIdle: 1)
    desk.litSeconds = 0
    desk.run(300, inChair: true, keyIdle: 1, inputIdle: 1)
    expect(desk.litSeconds == 0 && desk.log.sittings.count == 1)

    // Leaving freezes the timer within 40 seconds, back at the moment of the last sign of life.
    let before = desk.timer.remainingSeconds(now: desk.time)
    desk.run(40, inChair: false, inputIdle: 40)
    expect(desk.timer.awaySince != nil && abs(desk.timer.remainingSeconds(now: desk.time) - before) <= 40)

    // Touching the mouse after returning wakes the camera long before the next regular look.
    desk.run(11, inChair: false)
    desk.run(16, inChair: true, inputIdle: 0)
    expect(desk.timer.awaySince == nil && desk.timer.phase == .working)

    // A long absence becomes a walk, and sitting down again ends it.
    desk.run(200, inChair: false)
    expect(desk.timer.phase == .walking)
    desk.run(45, inChair: true)
    expect(desk.timer.phase == .working)
}

func confirmingByHandIsNotUndoneByAnOldLook() {
    var desk = SimulatedDesk()
    desk.run(20, inChair: false)
    expect(desk.presence.reading == .absent && !desk.presence.wantsCamera)
    desk.timer.confirmDesk(now: desk.time)
    desk.run(3, inChair: true, inputIdle: 0)
    expect(desk.timer.awaySince == nil && desk.presence.wantsCamera)
    desk.run(5, inChair: true)
    expect(desk.timer.awaySince == nil && desk.presence.reading == .present)
}
