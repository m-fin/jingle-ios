import ActivityKit
import Foundation
import JingleCore
import SwiftUI
import UserNotifications

#if canImport(AlarmKit)
import AlarmKit
import AppIntents
#endif

/// Local notifications for the end of each running timer: a Time Sensitive banner with the
/// timer's own tone, plus two follow-up nudges so a missed one is not the end of it.
final class TimerNotificationScheduler {
    private let center: UNUserNotificationCenter

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    func reschedule(library: TimerLibrary, now: Date) async {
        await clearPending()
        let pending = await center.pendingNotificationRequests()
        let limit = LocalNotificationBudget.remaining(after: pending.count)
        for plan in TimerNotificationPlanner.requests(for: library, now: now, limit: limit) {
            let content = UNMutableNotificationContent()
            content.title = plan.title
            content.body = plan.body
            content.categoryIdentifier = plan.categoryIdentifier
            content.threadIdentifier = TimerNotificationIdentity.categoryIdentifier
            content.interruptionLevel = .timeSensitive
            content.sound = BundledWakeSound.notificationSound(for: plan.soundName)
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: plan.interval, repeats: false)
            let request = UNNotificationRequest(identifier: plan.identifier, content: content, trigger: trigger)
            try? await center.add(request)
        }
    }

    func clearPending() async {
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(
            withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(TimerNotificationIdentity.prefix) }
        )
    }

    /// Clears what is on screen and any follow-up nudges for one timer.
    func clear(timerID: String) async {
        let delivered = await center.deliveredNotifications()
        center.removeDeliveredNotifications(withIdentifiers: delivered.map(\.request.identifier).filter {
            TimerNotificationIdentity.timerID(from: $0) == timerID
        })
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter {
            TimerNotificationIdentity.timerID(from: $0) == timerID
        })
    }
}

/// One Live Activity per timer that is counting or paused. Starting needs Jingle in the
/// foreground, so a timer started from Siri or a Shortcut gets its activity when Jingle opens.
@MainActor
final class TimerLiveActivityController {
    func sync(library: TimerLibrary, now: Date) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let visible = TimerActivityPlanner.visible(in: library, now: now)
        let wanted = Set(visible.map(\.id))
        for activity in Activity<JingleTimerAttributes>.activities where !wanted.contains(activity.attributes.timerID) {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        for timer in visible {
            let state = Self.state(for: timer, now: now)
            let content = ActivityContent(
                state: state,
                staleDate: timer.isRunning ? state.endDate : nil
            )
            if let existing = Activity<JingleTimerAttributes>.activities.first(where: { $0.attributes.timerID == timer.id }) {
                await existing.update(content)
            } else {
                _ = try? Activity.request(
                    attributes: JingleTimerAttributes(timerID: timer.id),
                    content: content,
                    pushType: nil
                )
            }
        }
    }

    func endAll() async {
        for activity in Activity<JingleTimerAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    private static func state(for timer: JingleTimer, now: Date) -> JingleTimerAttributes.ContentState {
        JingleTimerAttributes.ContentState(
            label: timer.label,
            status: timer.status,
            endDate: timer.endDate ?? now,
            pausedRemaining: timer.remaining(at: now),
            totalSeconds: timer.totalSeconds
        )
    }
}

/// Schedules one AlarmKit alarm per running timer when iOS 26 allows it. Those ring on the Lock
/// Screen and with the Ring/Silent switch on silent. False means the system did not take them,
/// so the caller falls back to local notifications.
enum SystemTimerScheduler {
    static func sync(_ drafts: [SystemTimerDraft]) async -> Bool {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            return await TimerAlarmKitBridge.sync(drafts)
        }
        #endif
        return false
    }

    static func cancelRemembered() {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            TimerAlarmKitBridge.cancelAll()
        }
        #endif
    }

    /// Silences a timer that is already alerting. `cancel` alone can leave the
    /// Lock Screen / banner alert up after Stop.
    static func stopAlerting(timerID: String) {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            TimerAlarmKitBridge.stopAlerting(timerID: timerID)
        }
        #endif
    }
}

#if canImport(AlarmKit)
@available(iOS 26.0, *)
private struct JingleTimerAlarmMetadata: AlarmMetadata {
    var timerID: String
}

@available(iOS 26.0, *)
private enum TimerAlarmKitBridge {
    private struct Entry: Codable, Equatable {
        var id: UUID
        var fireAt: TimeInterval
    }

    private static let ledgerKey = "jingle.systemTimerAlarms"

    static func sync(_ drafts: [SystemTimerDraft]) async -> Bool {
        let manager = AlarmManager.shared
        guard manager.authorizationState == .authorized else { return false }
        var ledger = loadLedger()
        let wanted = Dictionary(uniqueKeysWithValues: drafts.map { ($0.timerID, $0) })
        for (timerID, entry) in ledger {
            let keep = wanted[timerID].map { abs($0.fireDate.timeIntervalSince1970 - entry.fireAt) < 0.5 } ?? false
            if !keep {
                stopAndCancel(entry.id)
                ledger[timerID] = nil
            }
        }
        for draft in drafts where ledger[draft.timerID] == nil {
            let id = UUID()
            do {
                try await manager.schedule(id: id, configuration: configuration(for: draft))
                ledger[draft.timerID] = Entry(id: id, fireAt: draft.fireDate.timeIntervalSince1970)
            } catch {
                for entry in ledger.values { try? manager.cancel(id: entry.id) }
                saveLedger([:])
                return false
            }
        }
        saveLedger(ledger)
        return true
    }

    static func cancelAll() {
        for entry in loadLedger().values {
            stopAndCancel(entry.id)
        }
        saveLedger([:])
    }

    static func stopAlerting(timerID: String) {
        var ledger = loadLedger()
        guard let entry = ledger[timerID] else { return }
        stopAndCancel(entry.id)
        ledger[timerID] = nil
        saveLedger(ledger)
    }

    private static func stopAndCancel(_ id: UUID) {
        try? AlarmManager.shared.stop(id: id)
        try? AlarmManager.shared.cancel(id: id)
    }

    private static func configuration(
        for draft: SystemTimerDraft
    ) -> AlarmManager.AlarmConfiguration<JingleTimerAlarmMetadata> {
        let stop = AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.circle")
        let alert = AlarmPresentation.Alert(
            title: LocalizedStringResource("\(draft.title)"),
            stopButton: stop
        )
        let attributes = AlarmAttributes<JingleTimerAlarmMetadata>(
            presentation: AlarmPresentation(alert: alert),
            metadata: JingleTimerAlarmMetadata(timerID: draft.timerID),
            tintColor: JingleTheme.orange
        )
        let sound: ActivityKit.AlertConfiguration.AlertSound
        switch BundledWakeSound.choice(for: draft.soundFileName) {
        case .custom(let name):
            sound = .named(name)
        case .systemDefault:
            sound = .default
        }
        return AlarmManager.AlarmConfiguration(
            countdownDuration: nil,
            schedule: .fixed(draft.fireDate),
            attributes: attributes,
            stopIntent: StopJingleTimerIntent(timerID: draft.timerID),
            sound: sound
        )
    }

    private static func loadLedger() -> [String: Entry] {
        guard let data = UserDefaults.standard.data(forKey: ledgerKey),
              let ledger = try? JSONDecoder().decode([String: Entry].self, from: data) else { return [:] }
        return ledger
    }

    private static func saveLedger(_ ledger: [String: Entry]) {
        if let data = try? JSONEncoder().encode(ledger) {
            UserDefaults.standard.set(data, forKey: ledgerKey)
        }
    }
}
#endif
