import ActivityKit
import AppIntents
import Foundation
import JingleCore
import UserNotifications

/// The Stop button on a timer alert. It records that the timer is done, clears its
/// notifications and Live Activity, and tells the app to refresh.
struct StopJingleTimerIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Stop timer"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Timer")
    var timerID: String

    init() {
        timerID = ""
    }

    init(timerID: String) {
        self.timerID = timerID
    }

    func perform() async throws -> some IntentResult {
        let store = TimerStore.appGroup()
        var library = store.load()
        library.settle(at: Date())
        library.acknowledge(id: timerID)
        store.save(library)
        TimerLibraryNotifier.postChanged()
        let center = UNUserNotificationCenter.current()
        let delivered = await center.deliveredNotifications()
        center.removeDeliveredNotifications(withIdentifiers: delivered.map(\.request.identifier).filter {
            TimerNotificationIdentity.timerID(from: $0) == timerID
        })
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter {
            TimerNotificationIdentity.timerID(from: $0) == timerID && $0 != TimerNotificationIdentity.make(timerID: timerID)
        })
        for activity in Activity<JingleTimerAttributes>.activities where activity.attributes.timerID == timerID {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        return .result()
    }
}

enum TimerLibraryNotifier {
    static func postChanged() {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(rawValue: TimerLibraryEvents.changedNotification as CFString),
            nil,
            nil,
            true
        )
    }
}
