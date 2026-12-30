import Foundation

/// iOS keeps at most 64 pending local notifications. Alarms are scheduled first.
public enum LocalNotificationBudget {
    public static let pendingLimit = 64

    public static func remaining(after pendingCount: Int) -> Int {
        max(0, pendingLimit - max(0, pendingCount))
    }
}
