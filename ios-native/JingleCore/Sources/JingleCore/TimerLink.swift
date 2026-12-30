import Foundation

/// A timer requested by `jingle://timers?minutes=15&label=Tea`.
public struct TimerLinkRequest: Equatable, Sendable {
    public var seconds: Int
    public var label: String?

    public init(seconds: Int, label: String?) {
        self.seconds = seconds
        self.label = label
    }
}

public enum TimerLink {
    /// Accepts `jingle://timers?...` and `jingle://timer?...`.
    /// Needs at least one of hours, minutes, or seconds. Length must be 1 minute through 99 h 59 min.
    public static func parse(_ url: URL) -> TimerLinkRequest? {
        guard url.scheme?.lowercased() == "jingle" else { return nil }
        let host = (url.host ?? "").lowercased()
        let path = url.path.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard host == "timers" || host == "timer" || path == "timers" || path == "timer" || path.hasPrefix("timers/") || path.hasPrefix("timer/") else {
            return nil
        }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? {
            items.first { $0.name.lowercased() == name }?.value
        }
        let hoursText = value("hours") ?? value("hour")
        let minutesText = value("minutes") ?? value("minute")
        let secondsText = value("seconds") ?? value("second")
        guard hoursText != nil || minutesText != nil || secondsText != nil else { return nil }
        let hours = Int(hoursText ?? "0") ?? -1
        let minutes = Int(minutesText ?? "0") ?? -1
        let seconds = Int(secondsText ?? "0") ?? -1
        guard hours >= 0, minutes >= 0, seconds >= 0 else { return nil }
        let total = hours * 3600 + minutes * 60 + seconds
        guard total >= 60, total <= JingleTimer.maximumSeconds else { return nil }
        let rawLabel = value("label")?.removingPercentEncoding ?? value("label") ?? value("name") ?? ""
        let trimmed = rawLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        let label = trimmed.isEmpty ? nil : String(trimmed.prefix(JingleTimer.maximumLabelLength))
        return TimerLinkRequest(seconds: total, label: label)
    }
}
