import JingleCore
import SwiftUI
import WidgetKit

private enum TimerWidgetPalette {
    static let background = Color(red: 0.027, green: 0.027, blue: 0.031)
    static let text = Color(red: 0.965, green: 0.945, blue: 0.910)
    static let muted = Color(red: 0.604, green: 0.580, blue: 0.541)
    static let orange = Color(red: 0.969, green: 0.576, blue: 0.102)
    static let orangeText = Color(red: 1.0, green: 0.694, blue: 0.353)
}

struct TimerWidgetRow: Hashable {
    var label: String
    var isPaused: Bool
    var endDate: Date
    var totalSeconds: Int
    var pausedRemaining: Double

    var startDate: Date { endDate.addingTimeInterval(-TimeInterval(totalSeconds)) }

    init(_ timer: JingleTimer, now: Date) {
        label = timer.label
        isPaused = timer.isPaused
        endDate = timer.endDate ?? now.addingTimeInterval(timer.remaining(at: now))
        totalSeconds = timer.totalSeconds
        pausedRemaining = timer.remaining(at: now)
    }

    init(label: String, isPaused: Bool, endDate: Date, totalSeconds: Int, pausedRemaining: Double) {
        self.label = label
        self.isPaused = isPaused
        self.endDate = endDate
        self.totalSeconds = totalSeconds
        self.pausedRemaining = pausedRemaining
    }
}

struct TimersEntry: TimelineEntry {
    let date: Date
    let rows: [TimerWidgetRow]
}

struct TimersProvider: TimelineProvider {
    func placeholder(in context: Context) -> TimersEntry {
        TimersEntry(date: Date(), rows: [
            TimerWidgetRow(label: "2 hours timer", isPaused: false, endDate: Date().addingTimeInterval(6300), totalSeconds: 7200, pausedRemaining: 6300),
        ])
    }

    func getSnapshot(in context: Context, completion: @escaping (TimersEntry) -> Void) {
        completion(makeEntry(at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TimersEntry>) -> Void) {
        let now = Date()
        let library = TimerStore.appGroup().load()
        var entries = [makeEntry(at: now)]
        // The countdown text moves by itself. A new entry is only needed when a timer ends.
        let ends = library.running.compactMap(\.endDate).filter { $0 > now }.sorted().prefix(6)
        for end in ends {
            entries.append(makeEntry(at: end.addingTimeInterval(1)))
        }
        let refresh = entries.count > 1
            ? entries[entries.count - 1].date
            : now.addingTimeInterval(30 * 60)
        completion(Timeline(entries: entries, policy: .after(max(refresh, now.addingTimeInterval(60)))))
    }

    private func makeEntry(at date: Date) -> TimersEntry {
        let library = TimerStore.appGroup().load()
        let snapshot = TimerWidgetSnapshot.make(library: library, now: date)
        let rows = ([snapshot.lead].compactMap { $0 } + snapshot.others).map { TimerWidgetRow($0, now: date) }
        return TimersEntry(date: date, rows: rows)
    }
}

struct JingleTimersWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "app.jingle.ios.timers", provider: TimersProvider()) { entry in
            TimersWidgetView(entry: entry)
        }
        .configurationDisplayName("Timers")
        .description("Counts down your Jingle timers, like 1 or 2 hours.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

struct TimersWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TimersEntry

    var body: some View {
        content
            .widgetURL(URL(string: "jingle://timers"))
            .containerBackground(for: .widget) {
                if family == .accessoryCircular || family == .accessoryRectangular || family == .accessoryInline {
                    AccessoryWidgetBackground()
                } else {
                    TimerWidgetPalette.background
                }
            }
    }

    private var lead: TimerWidgetRow? { entry.rows.first }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryInline:
            if let lead {
                if lead.isPaused {
                    Text("Timer paused \(TimerText.clock(lead.pausedRemaining))")
                } else {
                    Text("Timer \(Text(timerInterval: Date()...lead.endDate, countsDown: true))")
                }
            } else {
                Text("No timers")
            }
        case .accessoryCircular:
            if let lead {
                if lead.isPaused {
                    VStack(spacing: 0) {
                        Image(systemName: "pause.fill").font(.caption2)
                        Text(TimerText.clock(lead.pausedRemaining))
                            .font(.caption2.monospacedDigit())
                            .minimumScaleFactor(0.5)
                    }
                } else {
                    ProgressView(timerInterval: lead.startDate...lead.endDate, countsDown: true) {
                        Image(systemName: "timer")
                    } currentValueLabel: {
                        Text(timerInterval: Date()...lead.endDate, countsDown: true)
                            .font(.system(size: 9).monospacedDigit())
                            .minimumScaleFactor(0.5)
                    }
                    .progressViewStyle(.circular)
                }
            } else {
                Image(systemName: "timer")
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                if let lead {
                    Text(lead.label)
                        .font(.caption)
                        .lineLimit(1)
                    countdownText(lead)
                        .font(.headline.monospacedDigit())
                        .widgetAccentable()
                    if entry.rows.count > 1 {
                        Text("+\(entry.rows.count - 1) more")
                            .font(.caption2)
                    }
                } else {
                    Text("Timers")
                        .font(.headline)
                    Text("None running")
                        .font(.caption)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .systemMedium:
            VStack(alignment: .leading, spacing: 8) {
                Text("TIMERS")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(TimerWidgetPalette.orangeText)
                if entry.rows.isEmpty {
                    emptyState
                } else {
                    ForEach(Array(entry.rows.prefix(3)), id: \.self) { row in
                        HStack {
                            Text(row.label)
                                .font(.subheadline)
                                .foregroundStyle(TimerWidgetPalette.muted)
                                .lineLimit(1)
                            Spacer(minLength: 8)
                            countdownText(row)
                                .font(.system(size: 26, weight: .medium, design: .serif).monospacedDigit())
                                .foregroundStyle(TimerWidgetPalette.text)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }
                    }
                    if entry.rows.count > 3 {
                        Text("+\(entry.rows.count - 3) more")
                            .font(.caption)
                            .foregroundStyle(TimerWidgetPalette.muted)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        default:
            VStack(alignment: .leading, spacing: 4) {
                Text(lead?.isPaused == true ? "PAUSED" : "TIMER")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(TimerWidgetPalette.orangeText)
                if let lead {
                    Text(lead.label)
                        .font(.caption)
                        .foregroundStyle(TimerWidgetPalette.muted)
                        .lineLimit(1)
                    countdownText(lead)
                        .font(.system(size: 30, weight: .medium, design: .serif).monospacedDigit())
                        .foregroundStyle(TimerWidgetPalette.text)
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                    if entry.rows.count > 1 {
                        Text("+\(entry.rows.count - 1) more")
                            .font(.caption2)
                            .foregroundStyle(TimerWidgetPalette.muted)
                    } else if !lead.isPaused {
                        Text("Ends \(TimerText.endsAt(lead.endDate))")
                            .font(.caption2)
                            .foregroundStyle(TimerWidgetPalette.muted)
                    }
                } else {
                    emptyState
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("No timers")
                .font(.system(size: 24, weight: .medium, design: .serif))
                .foregroundStyle(TimerWidgetPalette.text)
            Text("Tap to start 1h, 2h and more")
                .font(.caption)
                .foregroundStyle(TimerWidgetPalette.muted)
        }
    }

    @ViewBuilder
    private func countdownText(_ row: TimerWidgetRow) -> some View {
        if row.isPaused {
            Text(TimerText.clock(row.pausedRemaining))
        } else {
            Text(timerInterval: Date()...row.endDate, countsDown: true)
        }
    }
}
