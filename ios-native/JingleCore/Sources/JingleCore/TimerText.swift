import Foundation

/// One-tap lengths on the Timers tab and in Siri.
public struct TimerPreset: Equatable, Identifiable, Sendable, Hashable {
    public var seconds: Int
    public var id: Int { seconds }
    public var shortTitle: String { TimerText.short(seconds: seconds) }
    public var longTitle: String { TimerText.long(seconds: seconds) }

    public init(seconds: Int) {
        self.seconds = seconds
    }

    public static let all: [TimerPreset] = [
        15 * 60, 30 * 60,
        1 * 3600, 2 * 3600, 3 * 3600, 4 * 3600, 6 * 3600, 8 * 3600, 12 * 3600,
    ].map(TimerPreset.init(seconds:))
}

public enum TimerText {
    /// `2:30:00` for a timer with hours left, `14:59` below an hour. Rounds up so 0:00 means done.
    public static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(ceil(seconds)))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }

    /// `2h`, `2h 30m`, `15m`, `45s`.
    public static func short(seconds: Int) -> String {
        let parts = split(seconds)
        var pieces: [String] = []
        if parts.hours > 0 { pieces.append("\(parts.hours)h") }
        if parts.minutes > 0 { pieces.append("\(parts.minutes)m") }
        if parts.seconds > 0 || pieces.isEmpty { pieces.append("\(parts.seconds)s") }
        return pieces.joined(separator: " ")
    }

    /// `1 hour`, `2 hours`, `2 hours 30 min`, `15 min`, `45 sec`.
    public static func long(seconds: Int) -> String {
        let parts = split(seconds)
        var pieces: [String] = []
        if parts.hours > 0 { pieces.append(parts.hours == 1 ? "1 hour" : "\(parts.hours) hours") }
        if parts.minutes > 0 { pieces.append("\(parts.minutes) min") }
        if parts.seconds > 0 || pieces.isEmpty { pieces.append("\(parts.seconds) sec") }
        return pieces.joined(separator: " ")
    }

    public static func defaultLabel(seconds: Int) -> String {
        "\(long(seconds: seconds)) timer"
    }

    public static func endsAt(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return AlarmClockText.time(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
    }

    /// `Ends 4:15 AM`, with the day when it is not today.
    public static func endsSummary(_ end: Date, now: Date, calendar: Calendar = .current) -> String {
        let time = endsAt(end, calendar: calendar)
        let startNow = calendar.startOfDay(for: now)
        let startEnd = calendar.startOfDay(for: end)
        let days = calendar.dateComponents([.day], from: startNow, to: startEnd).day ?? 0
        switch days {
        case ...0: return "Ends \(time)"
        case 1: return "Ends tomorrow \(time)"
        default:
            let weekday = Weekday(rawValue: calendar.component(.weekday, from: end))?.name ?? ""
            return "Ends \(weekday) \(time)"
        }
    }

    private static func split(_ seconds: Int) -> (hours: Int, minutes: Int, seconds: Int) {
        let total = max(0, seconds)
        return (total / 3600, (total % 3600) / 60, total % 60)
    }
}
