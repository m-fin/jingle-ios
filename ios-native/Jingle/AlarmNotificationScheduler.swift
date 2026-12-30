import Foundation
import JingleCore
import UserNotifications

final class AlarmNotificationScheduler {
    private let center: UNUserNotificationCenter
    private let calendar: Calendar

    init(center: UNUserNotificationCenter = .current(), calendar: Calendar = .current) {
        self.center = center
        self.calendar = calendar
    }

    func registerCategories() {
        let dismiss = UNNotificationAction(
            identifier: AlarmNotificationPlanner.dismissAction.identifier,
            title: AlarmNotificationPlanner.dismissAction.title,
            options: [.foreground]
        )
        let category = UNNotificationCategory(
            identifier: AlarmNotificationIdentity.categoryIdentifier,
            actions: [dismiss],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )
        let stopTimer = UNNotificationAction(
            identifier: TimerNotificationIdentity.stopActionIdentifier,
            title: "Stop",
            options: []
        )
        let timerCategory = UNNotificationCategory(
            identifier: TimerNotificationIdentity.categoryIdentifier,
            actions: [stopTimer],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category, timerCategory])
    }

    func clearDelivered(for alarmID: String) async {
        let delivered = await center.deliveredNotifications()
        let identifiers = delivered.map(\.request.identifier).filter {
            AlarmNotificationIdentity.alarmID(from: $0) == alarmID
        }
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    func reschedule(alarms: [Alarm], now: Date) async {
        let pending = await center.pendingNotificationRequests()
        let ours = pending.map(\.identifier).filter { $0.hasPrefix(AlarmNotificationIdentity.prefix) }
        center.removePendingNotificationRequests(withIdentifiers: ours)

        let remaining = await center.pendingNotificationRequests()
        let limit = LocalNotificationBudget.remaining(after: remaining.count)
        let plans = Array(AlarmNotificationPlanner.requests(for: alarms, now: now, calendar: calendar).prefix(limit))
        for plan in plans {
            let content = UNMutableNotificationContent()
            content.title = plan.title
            content.body = plan.body
            content.categoryIdentifier = plan.categoryIdentifier
            content.threadIdentifier = AlarmNotificationIdentity.categoryIdentifier
            content.interruptionLevel = .timeSensitive
            content.sound = BundledWakeSound.notificationSound(for: plan.soundName)

            var components = DateComponents()
            components.calendar = calendar
            components.timeZone = calendar.timeZone
            if let fireDate = plan.fireDate {
                let parts = calendar.dateComponents([.year, .month, .day], from: fireDate)
                components.year = parts.year
                components.month = parts.month
                components.day = parts.day
            }
            components.hour = plan.hour
            components.minute = plan.minute
            components.second = 0
            if let weekday = plan.weekday {
                components.weekday = weekday.rawValue
            }
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: plan.repeats)
            let request = UNNotificationRequest(identifier: plan.identifier, content: content, trigger: trigger)
            try? await center.add(request)
        }
    }
}
