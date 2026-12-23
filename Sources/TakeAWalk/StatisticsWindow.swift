import SwiftUI
import WalkCore

@MainActor
final class StatisticsWindow {
    let window: NSWindow
    private let content = NSHostingView(rootView: StatisticsView(log: SittingLog(), screen: SittingLog(), now: Date()))

    init() {
        window = Theme.window(title: "Statistics", width: 420, top: 48, stack: NSStackView(views: [content]))
    }

    func update(_ log: SittingLog, screen: SittingLog, now: Date) {
        content.rootView = StatisticsView(log: log, screen: screen, now: now) { [weak self] in
            if let self { Theme.fit(self.window) }
        }
        Theme.fit(window)
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}

/// The last seven days as timelines, with the chosen day's times below.
struct StatisticsView: View {
    let log: SittingLog
    let screen: SittingLog
    let now: Date
    var onChoose: @MainActor @Sendable () -> Void = {}
    @State private var chosen = 0

    var body: some View {
        let dates = (0..<30).map { Calendar.current.date(byAdding: .day, value: -$0, to: now)! }
        let month = dates.map { (seated: log.day($0, now: now), screen: screen.day($0, now: now)) }
        let days = month.prefix(7).map(\.seated)
        let day = days[chosen], atScreen = month[chosen].screen
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 4) {
                Text(WorkHoursController.duration(day.seconds)).font(.system(size: 26, weight: .semibold))
                Text(summary(day)).foregroundStyle(.secondary)
            }
            VStack(spacing: 8) {
                total("Total", "Sitting", "Screentime", "Away").foregroundStyle(.secondary).font(.system(size: 11))
                total(dayName(chosen, day), [month[chosen]])
                total("Last 7 days", month.prefix(7))
                total("Last 30 days", month[...])
            }
            week(days)
            if !day.sittings.isEmpty { times(day, atScreen) }
        }
        .font(.system(size: 13).monospacedDigit())
        .frame(width: 364, alignment: .leading)
    }

    private func dayName(_ index: Int, _ day: SittingLog.Day) -> String {
        index == 0 ? "Today" : day.start.formatted(.dateTime.weekday(.abbreviated))
    }

    private func total(_ name: String, _ days: ArraySlice<(seated: SittingLog.Day, screen: SittingLog.Day)>) -> some View {
        total(name, WorkHoursController.duration(days.reduce(0) { $0 + $1.seated.seconds }),
              WorkHoursController.duration(days.reduce(0) { $0 + $1.screen.seconds }),
              WorkHoursController.duration(days.reduce(0) { $0 + $1.seated.away(screen: $1.screen) }))
    }

    /// Lines up with the columns of the list below.
    private func total(_ name: String, _ sitting: String, _ screentime: String, _ away: String) -> some View {
        HStack(spacing: 0) {
            Text(name).frame(width: 146, alignment: .leading)
            Text(sitting).frame(width: 68, alignment: .trailing)
            Text(screentime).frame(width: 75, alignment: .trailing)
            Text(away).frame(width: 75, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }

    private func summary(_ day: SittingLog.Day) -> String {
        let when = chosen == 0 ? "today" : chosen == 1 ? "yesterday" : "on " + day.start.formatted(.dateTime.weekday(.wide))
        guard !day.sittings.isEmpty else { return "sitting \(when)" }
        let times = day.timesUp == 1 ? "once" : "\(day.timesUp) times"
        return "sitting \(when). Longest \(WorkHoursController.duration(day.longest)), got up \(times)."
    }

    private func week(_ days: [SittingLog.Day]) -> some View {
        let hours = shownHours(days)
        return VStack(spacing: 2) {
            ForEach(days.indices, id: \.self) { index in
                let day = days[index]
                let name = dayName(index, day)
                Button {
                    chosen = index
                    DispatchQueue.main.async(execute: onChoose)
                } label: {
                    HStack(spacing: 8) {
                        Text(name).frame(width: 44, alignment: .leading)
                        strip(day, hours)
                        Text(day.sittings.isEmpty ? "–" : WorkHoursController.duration(day.seconds)).frame(width: 56, alignment: .trailing)
                    }
                    .fontWeight(index == chosen ? .semibold : .regular)
                    .foregroundStyle(index == chosen ? .primary : .secondary)
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(index == chosen ? AnyShapeStyle(.quaternary.opacity(0.5)) : AnyShapeStyle(.clear),
                                in: RoundedRectangle(cornerRadius: 6))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(name), \(WorkHoursController.duration(day.seconds)) sitting")
                .accessibilityAddTraits(index == chosen ? .isSelected : [])
            }
            HStack {
                Text(hourName(hours.lowerBound))
                Spacer()
                Text(hourName((hours.lowerBound + hours.upperBound) / 2))
                Spacer()
                Text(hourName(hours.upperBound))
            }
            .font(.system(size: 11)).foregroundStyle(.secondary)
            .padding(.leading, 60).padding(.trailing, 72).padding(.top, 2)
        }
        .padding(.horizontal, -8)
    }

    /// Orange where someone was sitting; hover for the exact times.
    private func strip(_ day: SittingLog.Day, _ hours: ClosedRange<Int>) -> some View {
        GeometryReader { area in
            let scale = area.size.width / Double((hours.upperBound - hours.lowerBound) * 3600)
            let origin = day.start.addingTimeInterval(Double(hours.lowerBound * 3600))
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2).fill(.quaternary)
                ForEach(day.sittings, id: \.start) { sitting in
                    Rectangle().fill(Color(nsColor: Theme.accent))
                        .frame(width: max(1, sitting.seconds * scale))
                        .offset(x: sitting.start.timeIntervalSince(origin) * scale)
                        .help("\(clock(sitting.start)) to \(clock(sitting.end)), \(WorkHoursController.duration(sitting.seconds))")
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 2))
        }
        .frame(height: 10)
    }

    private func times(_ day: SittingLog.Day, _ atScreen: SittingLog.Day) -> some View {
        let all = day.sittings
        return VStack(alignment: .leading, spacing: 8) {
            line("Sat down", "Got up", "Sitting", "Screentime", "Then away").foregroundStyle(.secondary).font(.system(size: 11))
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(all.indices.reversed(), id: \.self) { index in
                        let sitting = all[index]
                        let isNow = now.timeIntervalSince(sitting.end) <= SittingLog.blink
                        // Up to the next time you sat down; standing at the desk is not away.
                        let next = index + 1 < all.count ? all[index + 1].start : nil
                        let screentime = atScreen.seconds(from: sitting.start, to: next ?? .distantFuture)
                        line(clock(sitting.start), isNow ? "Still here" : clock(sitting.end),
                             WorkHoursController.duration(sitting.seconds),
                             WorkHoursController.duration(screentime),
                             next.map { WorkHoursController.duration(max(0, $0.timeIntervalSince(sitting.start) - screentime)) } ?? "")
                    }
                }
            }
            .frame(height: min(184, Double(all.count) * 24 - 8))
        }
    }

    private func line(_ cells: String...) -> some View {
        HStack(spacing: 0) {
            ForEach(cells.indices, id: \.self) { index in
                Text(cells[index]).frame(width: index < 2 ? 78 : index == 2 ? 58 : 75, alignment: index < 2 ? .leading : .trailing)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// The hours in use across the week, at least eight and always an even number.
    private func shownHours(_ days: [SittingLog.Day]) -> ClosedRange<Int> {
        let starts = days.flatMap { day in day.sittings.map { Int($0.start.timeIntervalSince(day.start) / 3600) } }
        let ends = days.flatMap { day in day.sittings.map { Int(($0.end.timeIntervalSince(day.start) / 3600).rounded(.up)) } }
        var first = min(starts.min() ?? 9, 23), last = min(ends.max() ?? 17, 24)
        while last - first < 8 || (last - first) % 2 == 1 {
            if last < 24 { last += 1 } else { first -= 1 }
        }
        return first...last
    }

    private func hourName(_ hour: Int) -> String {
        Calendar.current.date(from: DateComponents(year: 2001, month: 1, day: 1, hour: hour))!.formatted(.dateTime.hour())
    }

    private func clock(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }
}
