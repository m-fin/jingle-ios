import ActivityKit
import Foundation
import JingleCore

/// One Live Activity per running or paused timer. The countdown is drawn from `endDate`,
/// so it keeps moving on the Lock Screen and in the Dynamic Island with no updates from the app.
public struct JingleTimerAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public var label: String
        public var status: TimerStatus
        public var endDate: Date
        public var pausedRemaining: Double
        public var totalSeconds: Int

        public init(label: String, status: TimerStatus, endDate: Date, pausedRemaining: Double, totalSeconds: Int) {
            self.label = label
            self.status = status
            self.endDate = endDate
            self.pausedRemaining = pausedRemaining
            self.totalSeconds = totalSeconds
        }

        public var startDate: Date { endDate.addingTimeInterval(-TimeInterval(totalSeconds)) }
    }

    public var timerID: String

    public init(timerID: String) {
        self.timerID = timerID
    }
}
