import Foundation
import WalkCore

private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

/// 2027-01-15 at the given UTC hour and minute.
private func at(_ hour: Int, _ minute: Int) -> Date {
    utc.date(from: DateComponents(year: 2027, month: 1, day: 15, hour: hour, minute: minute))!
}

func firstCheckInIsTheNextClockHour() {
    var hours = WorkHours()
    hours.start(now: at(17, 13), calendar: utc)
    expect(hours.isActive && hours.nextCheckIn == at(18, 0))
    expect(!hours.tick(now: at(17, 59)))
    expect(hours.tick(now: at(18, 0)))
    expect(!hours.tick(now: at(18, 1)))
    expect(hours.isOverdue)
}

func lateCheckInDeductsTheDelay() {
    var hours = WorkHours()
    hours.start(now: at(17, 0), calendar: utc)
    _ = hours.tick(now: at(18, 0))
    expect(hours.lostSeconds(now: at(18, 4)) == 240)
    hours.checkIn(now: at(18, 7), calendar: utc)
    expect(!hours.isOverdue && hours.nextCheckIn == at(19, 0))
    expect(hours.lostSeconds(now: at(18, 30)) == 420)
    // 17:00–19:00 is 120 minutes, minus the 7 lost.
    expect(hours.workedSeconds(now: at(19, 0)) == 113 * 60)
}

func missedHoursKeepDeductingUntilConfirmed() {
    var hours = WorkHours()
    hours.start(now: at(17, 0), calendar: utc)
    // The Mac slept through 18:00 and 19:00; the first tick after waking is at 19:05.
    expect(hours.tick(now: at(19, 5)))
    expect(hours.overdueSince == at(18, 0))
    hours.checkIn(now: at(19, 5), calendar: utc)
    expect(hours.lostSeconds(now: at(19, 5)) == 65 * 60)
    expect(hours.workedSeconds(now: at(19, 5)) == 60 * 60)
    expect(hours.nextCheckIn == at(20, 0))
}

func stoppingFreezesTotalsAndCountsPendingLoss() {
    var hours = WorkHours()
    hours.start(now: at(9, 30), calendar: utc)
    _ = hours.tick(now: at(10, 0))
    hours.stop(now: at(10, 10))
    expect(!hours.isActive && !hours.isOverdue)
    expect(hours.lostSeconds(now: at(12, 0)) == 600)
    expect(hours.workedSeconds(now: at(12, 0)) == 30 * 60)
    expect(!hours.tick(now: at(11, 0)))
    hours.checkIn(now: at(11, 0), calendar: utc)
    expect(hours.checkIns.count == 1)
}

func checkInOnlyCountsWhenDue() {
    var hours = WorkHours()
    hours.checkIn(now: at(8, 0), calendar: utc)
    expect(!hours.isActive && hours.checkIns.isEmpty)
    hours.start(now: at(8, 0), calendar: utc)
    hours.checkIn(now: at(8, 30), calendar: utc)
    expect(hours.checkIns.isEmpty && hours.nextCheckIn == at(9, 0))
    hours.start(now: at(8, 45), calendar: utc)
    expect(hours.startedAt == at(8, 0))
}

func sessionSurvivesEncoding() {
    var hours = WorkHours()
    hours.start(now: at(17, 0), calendar: utc)
    _ = hours.tick(now: at(18, 0))
    let data = try! JSONEncoder().encode(hours)
    expect(try! JSONDecoder().decode(WorkHours.self, from: data) == hours)
}
