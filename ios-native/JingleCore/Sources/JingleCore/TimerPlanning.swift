import Foundation

public enum TimerNotificationIdentity {
    public static let prefix = "jingle.timer."
    public static let categoryIdentifier = "jingle.timer"
    public static let stopActionIdentifier = "jingle.timer.stop"
    /// Follow-up nudges after the end, in seconds. They stop as soon as the timer is stopped.
    public static let reminderOffsets: [TimeInterval] = [60, 180]

    /// `jingle.timer.<id>`, or `jingle.timer.<id>.r<n>` for a follow-up nudge.
    public static func make(timerID: String, reminder: Int? = nil) -> String {
        if let reminder { return "\(prefix)\(timerID).r\(reminder)" }
        return "\(prefix)\(timerID)"
    }

    public static func timerID(from identifier: String) -> String? {
        guard identifier.hasPrefix(prefix) else { return nil }
        var rest = String(identifier.dropFirst(prefix.count))
        if let range = rest.range(of: #"\.r\d$"#, options: .regularExpression) {
            rest.removeSubrange(range)
        }
        return rest.isEmpty ? nil : rest
    }
}

public struct PlannedTimerNotification: Equatable, Sendable {
    public var identifier: String
    public var timerID: String
    public var title: String
    public var body: String
    public var soundName: String
    /// Seconds from `now` until delivery.
    public var interval: TimeInterval
    public var isReminder: Bool
    public var categoryIdentifier: String
}

public enum TimerNotificationPlanner {
    public static let foregroundPresentation = ForegroundPresentation(showsBanner: true, showsList: true, playsSound: false)

    public static func requests(
        for library: TimerLibrary,
        now: Date,
        limit: Int = LocalNotificationBudget.pendingLimit
    ) -> [PlannedTimerNotification] {
        let all = library.running.flatMap { requests(for: $0, now: now) }
        let primaries = all.filter { !$0.isReminder }
        let reminders = all.filter(\.isReminder)
        return Array((primaries + reminders).prefix(max(0, limit)))
    }

    public static func requests(for timer: JingleTimer, now: Date) -> [PlannedTimerNotification] {
        guard timer.isRunning, let end = timer.endDate else { return [] }
        let wait = end.timeIntervalSince(now)
        guard wait > 0 else { return [] }
        let clean = timer.normalized()
        var plans = [PlannedTimerNotification(
            identifier: TimerNotificationIdentity.make(timerID: clean.id),
            timerID: clean.id,
            title: clean.label,
            body: "Your \(TimerText.long(seconds: clean.totalSeconds)) timer is done.",
            soundName: clean.tone.notificationSoundName,
            interval: max(1, wait),
            isReminder: false,
            categoryIdentifier: TimerNotificationIdentity.categoryIdentifier
        )]
        for (index, offset) in TimerNotificationIdentity.reminderOffsets.enumerated() {
            plans.append(PlannedTimerNotification(
                identifier: TimerNotificationIdentity.make(timerID: clean.id, reminder: index + 1),
                timerID: clean.id,
                title: clean.label,
                body: "Still done. Open Jingle to stop it.",
                soundName: clean.tone.notificationSoundName,
                interval: max(1, wait + offset),
                isReminder: true,
                categoryIdentifier: TimerNotificationIdentity.categoryIdentifier
            ))
        }
        return plans
    }
}

/// What AlarmKit should ring: one fixed-date alarm per running timer.
public struct SystemTimerDraft: Equatable, Sendable, Hashable {
    public var timerID: String
    public var title: String
    public var fireDate: Date
    public var soundFileName: String
}

public enum SystemTimerPlanner {
    public static func drafts(for library: TimerLibrary, now: Date) -> [SystemTimerDraft] {
        library.running.compactMap { timer in
            guard let end = timer.endDate, end > now else { return nil }
            return SystemTimerDraft(
                timerID: timer.id,
                title: timer.label,
                fireDate: end,
                soundFileName: timer.tone.notificationSoundName
            )
        }
    }
}

/// Live Activities are limited, so only the timers that matter most get one.
public enum TimerActivityPlanner {
    public static let maximumActivities = 3

    public static func visible(in library: TimerLibrary, now: Date) -> [JingleTimer] {
        let running = library.running.filter { ($0.endDate ?? now) > now }
        let paused = library.timers
            .filter { $0.isPaused && !$0.isReady }
            .sorted { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }
        return Array((running + paused).prefix(maximumActivities))
    }
}

/// Which timer the widget leads with, and what it says.
public struct TimerWidgetSnapshot: Equatable, Sendable {
    public var lead: JingleTimer?
    public var others: [JingleTimer]
    public var activeCount: Int

    public static func make(library: TimerLibrary, now: Date) -> TimerWidgetSnapshot {
        let ordered = library.timers.filter { $0.isRunning && ($0.endDate ?? now) > now }
            .sorted { ($0.endDate ?? .distantFuture, $0.id) < ($1.endDate ?? .distantFuture, $1.id) }
            + library.timers.filter { $0.isPaused && !$0.isReady }
        return TimerWidgetSnapshot(lead: ordered.first, others: Array(ordered.dropFirst()), activeCount: ordered.count)
    }

    /// When the widget timeline should move on: each running timer's end.
    public static func nextChange(library: TimerLibrary, now: Date) -> Date? {
        library.running.compactMap(\.endDate).filter { $0 > now }.min()
    }
}
