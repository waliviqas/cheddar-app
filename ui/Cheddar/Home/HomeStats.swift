import Charts
import SwiftUI

/*
This view's only job is: the stats under Start Session on Home, for a Cheddar Pro player. Their number to beat (their
fastest shot ever), this week's days with a check on each day they shot, and a graph of each session's fastest shot. Without Cheddar Pro the same three cards show only their titles and a lock,
and tapping one opens the paywall.
*/
struct HomeStats: View {
    var locked = false
    var onUnlock: () -> Void = {}

    @Environment(SessionStore.self) private var store

    var body: some View {
        VStack(spacing: 14) {
            numberToBeat
            thisWeek
            speedGraph
        }
    }

    // Oldest first, only sessions with at least one readable shot.
    private var timed: [Session] { store.sessions.filter { $0.topSpeed != nil }.reversed() }
    private var best: Double? { timed.compactMap(\.topSpeed).max() }

    private var numberToBeat: some View {
        card("Number to beat", small: true) {
            if locked {
                (Text("--.-") + Text(" MPH").font(Theme.display(18)))
                    .font(Theme.display(56))
                    .foregroundStyle(.white.opacity(0.15))
            } else if let best {
                (Text(String(format: "%.1f", best)) + Text(" MPH").font(Theme.display(18)))
                    .font(Theme.display(56))
                    .foregroundStyle(Theme.cheddar)
                if let last = timed.last?.topSpeed {
                    if last >= best {
                        Text("Your last session set it. Beat it next time.")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.8))
                    } else {
                        (Text("Last session \(String(format: "%.1f", last))  ·  ")
                         + Text("\(String(format: "%.1f", best - last)) to go").foregroundStyle(Theme.cheddar))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.8))
                    }
                }
            } else {
                Text("Your first session sets it.")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
            }
        }
    }

    private var thisWeek: some View {
        let days = weekDays
        return card("This week") {
            HStack {
                ForEach(days, id: \.date) { day in
                    VStack(spacing: 6) {
                        Text(day.letter)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.5))
                        ZStack {
                            Circle()
                                .fill(day.shot && !locked ? Color.white : .white.opacity(0.06))
                            if locked {
                            } else if day.shot {
                                Image(systemName: "checkmark")
                                    .font(.caption.weight(.heavy))
                                    .foregroundStyle(Theme.navy)
                            } else if day.today {
                                Circle().stroke(.white, lineWidth: 2)
                            }
                        }
                        .frame(width: 32, height: 32)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, 4)
        }
    }

    private var speedGraph: some View {
        card("Fastest shot each session") {
            if locked {
                Image(systemName: "lock.fill")
                    .font(.title)
                    .foregroundStyle(.white.opacity(0.25))
                    .frame(maxWidth: .infinity, minHeight: 140)
            } else if timed.count < 2 {
                Text("Your graph starts after two sessions.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                let shown = Array(timed.suffix(20).enumerated())
                let speeds = shown.compactMap(\.element.topSpeed)
                Chart {
                    ForEach(shown, id: \.element.id) { index, session in
                        LineMark(x: .value("Session", index), y: .value("Miles per hour", session.topSpeed ?? 0))
                            .foregroundStyle(Theme.cheddar)
                            .interpolationMethod(.monotone)
                        PointMark(x: .value("Session", index), y: .value("Miles per hour", session.topSpeed ?? 0))
                            .foregroundStyle(Theme.cheddar)
                            .symbolSize(30)
                    }
                    if let best {
                        RuleMark(y: .value("Best", best))
                            .foregroundStyle(.white.opacity(0.35))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    }
                }
                .chartYScale(domain: (floor((speeds.min() ?? 0) / 5) * 5)...(ceil((speeds.max() ?? 0) / 5) * 5 + 5))
                .chartXAxis(.hidden)
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) {
                        AxisGridLine().foregroundStyle(.white.opacity(0.08))
                        AxisValueLabel().foregroundStyle(.white.opacity(0.5))
                    }
                }
                .frame(height: 160)
                .padding(.top, 4)
            }
        }
    }

    // A card with its title row; a locked card has a lock at the end of the title and opens the paywall when tapped.
    private func card<Content: View>(_ title: String, small: Bool = false,
                                     @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(small ? .subheadline.weight(.semibold) : .headline)
                    .foregroundStyle(small ? .white.opacity(0.6) : .white)
                Spacer()
                if locked {
                    Image(systemName: "lock.fill")
                        .font(.subheadline)
                        .foregroundStyle(Theme.cheddar)
                }
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onTapGesture { if locked { onUnlock() } }
    }

    // MARK: Weeks

    private var calendar: Calendar {
        var calendar = Calendar.current
        calendar.firstWeekday = 2  // Monday
        return calendar
    }

    private struct Day { let date: Date; let letter: String; let shot: Bool; let today: Bool }

    private var weekDays: [Day] {
        let calendar = calendar
        guard let start = calendar.dateInterval(of: .weekOfYear, for: .now)?.start else { return [] }
        let letters = ["M", "T", "W", "T", "F", "S", "S"]
        return (0..<7).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: start) else { return nil }
            let shot = store.sessions.contains { calendar.isDate($0.date, inSameDayAs: date) }
            return Day(date: date, letter: letters[offset], shot: shot, today: calendar.isDateInToday(date))
        }
    }
}
