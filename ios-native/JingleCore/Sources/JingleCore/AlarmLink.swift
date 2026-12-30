import Foundation

/// A one-shot alarm requested by `jingle://alarm?hour=23&minute=11&label=Night`.
public struct AlarmLinkRequest: Equatable, Sendable {
    public var hour: Int
    public var minute: Int
    public var label: String

    public init(hour: Int, minute: Int, label: String) {
        self.hour = hour
        self.minute = minute
        self.label = label
    }
}

public enum AlarmLink {
    /// Accepts `jingle://alarm?...` and `jingle:///alarm?...`.
    /// Hour and minute are required. Label is optional and defaults to "Alarm".
    public static func parse(_ url: URL) -> AlarmLinkRequest? {
        guard url.scheme?.lowercased() == "jingle" else { return nil }
        let host = (url.host ?? "").lowercased()
        let path = url.path.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard host == "alarm" || path == "alarm" || path.hasPrefix("alarm/") else { return nil }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? {
            items.first { $0.name.lowercased() == name }?.value
        }
        guard let hour = Int(value("hour") ?? ""), (0...23).contains(hour) else { return nil }
        guard let minute = Int(value("minute") ?? ""), (0...59).contains(minute) else { return nil }
        let rawLabel = value("label")?.removingPercentEncoding ?? value("label") ?? ""
        let trimmed = rawLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        let label = String((trimmed.isEmpty ? "Alarm" : trimmed).prefix(40))
        return AlarmLinkRequest(hour: hour, minute: minute, label: label)
    }

    public static func opensTimers(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "jingle" else { return false }
        let host = (url.host ?? "").lowercased()
        return host == "timers" || url.path.lowercased().contains("timers")
    }

    public static func opensAlarms(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "jingle" else { return false }
        if parse(url) != nil { return true }
        let host = (url.host ?? "").lowercased()
        let path = url.path.lowercased()
        return host == "alarm" || host == "alarms" || path.contains("alarm")
    }
}

extension AlarmLibrary {
    /// Arms a one-shot alarm. The same time and label re-enables the existing alarm
    /// instead of spending another of the eight slots.
    @discardableResult
    public mutating func armOneShot(hour: Int, minute: Int, label: String, id: String = UUID().uuidString.lowercased()) -> Alarm? {
        let draft = Alarm(
            id: id,
            hour: hour,
            minute: minute,
            label: label,
            enabled: true,
            repeatWeekdays: [],
            tone: .pocketOfBells,
            progressiveRampSeconds: 60
        ).normalized()
        if let index = alarms.firstIndex(where: {
            $0.hour == draft.hour && $0.minute == draft.minute && $0.label == draft.label && $0.repeatWeekdays.isEmpty
        }) {
            alarms[index].enabled = true
            return alarms[index]
        }
        guard upsert(draft) else { return nil }
        return draft
    }
}
