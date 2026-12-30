import JingleCore
import SwiftUI
import UIKit
import UserNotifications
import WidgetKit

enum JingleTab: Hashable {
    case alarms
    case timers
}

struct TimerDraft: Identifiable, Equatable {
    var id: String
    var isNew: Bool
    var label: String
    var hours: Int
    var minutes: Int
    var tone: WakeTone

    var totalSeconds: Int { hours * 3600 + minutes * 60 }
    var isValid: Bool { totalSeconds >= 60 && totalSeconds <= JingleTimer.maximumSeconds }
}

/// Owns the timer list. Timers run on wall-clock end dates, so they survive the app being
/// closed. Closed or locked, a notification (or an AlarmKit alarm on iOS 26) rings at the end.
@MainActor
final class TimerController: NSObject, ObservableObject {
    static let shared = TimerController()

    @Published var selectedTab: JingleTab = .alarms
    @Published private(set) var library: TimerLibrary = .empty
    @Published private(set) var now = Date()
    @Published private(set) var ringingTimerID: String?
    @Published var editor: TimerDraft?
    @Published var previewingTone: WakeTone?
    @Published var notice: String?

    private let permissions = AlarmPermissionsManager()
    private let store = TimerStore.appGroup()
    private let notifications = TimerNotificationScheduler()
    private let liveActivities = TimerLiveActivityController()
    private let engine = ProgressiveAudioEngine()
    private let observer = TimerChangeObserver()
    private var clock: Timer?
    private var booted = false
    private var sceneIsActive = true
    private var ringQueue: [String] = []
    private let toneKey = "jingle.timers.lastTone"

    var lastTone: WakeTone {
        get { WakeTone(rawValue: UserDefaults.standard.string(forKey: toneKey) ?? "") ?? .featured }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: toneKey) }
    }

    var ringingTimer: JingleTimer? {
        ringingTimerID.flatMap { library.timer(id: $0) }
    }

    // MARK: boot

    /// Safe to call from the view, a notification, or Siri. Only the first call does anything.
    func boot() async {
        guard !booted else { return }
        booted = true
        #if DEBUG
        // `-JingleSeedTimers YES` fills the list with demo timers for screenshots. Debug builds only.
        if UserDefaults.standard.bool(forKey: "JingleSeedTimers") {
            let n = Date()
            var demo = TimerLibrary()
            demo.upsert(JingleTimer.start(id: "demo-a", label: "Roast", seconds: 7200, tone: .keysInTheAmber, now: n.addingTimeInterval(-900))!)
            demo.upsert(JingleTimer.start(id: "demo-b", label: "Eggs", seconds: 900, now: n.addingTimeInterval(-400))!)
            var paused = JingleTimer.start(id: "demo-c", label: "Laundry", seconds: 3600, tone: .lowBloom, now: n)!
            paused.pause(at: n.addingTimeInterval(1200))
            demo.upsert(paused)
            var done = JingleTimer.start(id: "demo-d", label: "Tea", seconds: 300, now: n.addingTimeInterval(-900))!
            done.finish(at: n.addingTimeInterval(-600))
            demo.upsert(done)
            store.save(demo)
        }
        #endif
        AlarmNotificationScheduler().registerCategories()
        library = store.load()
        let finishedWhileAway = library.settle(at: Date())
        if !finishedWhileAway.isEmpty { store.save(library) }
        observer.onChange = { [weak self] in self?.reloadFromStore() }
        observer.start()
        ringRecentlyFinished()
        let current = await permissions.signals()
        if current.authorization == .notDetermined || current.alarmKit == .notDetermined {
            _ = await permissions.requestAuthorization()
        }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        clock = timer
        await rearm()
    }

    func noteScenePhase(_ phase: ScenePhase) async {
        sceneIsActive = phase == .active
        guard phase == .active else { return }
        await boot()
        library = store.load()
        let done = library.settle(at: Date())
        if !done.isEmpty { store.save(library) }
        now = Date()
        ringRecentlyFinished()
        await rearm()
    }

    // MARK: actions

    @discardableResult
    func start(seconds: Int, label: String? = nil, tone: WakeTone? = nil) -> JingleTimer? {
        guard !library.isFull else {
            notice = "Twelve timers is the limit. Remove one to start another."
            return nil
        }
        let chosen = tone ?? lastTone
        guard let timer = JingleTimer.start(label: label, seconds: seconds, tone: chosen, now: Date()) else { return nil }
        library.upsert(timer)
        notice = nil
        persist()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        return timer
    }

    func startPreset(_ preset: TimerPreset) {
        start(seconds: preset.seconds)
    }

    /// Siri and Shortcuts. Opens Jingle on the Timers tab so the countdown is on screen.
    func startFromIntent(seconds: Int, label: String?) async -> JingleTimer? {
        await boot()
        selectedTab = .timers
        return start(seconds: seconds, label: label)
    }

    /// `jingle://timers?minutes=15&label=Tea`. Boots first so an existing timer list is not overwritten.
    /// Opening the same link again keeps the timer that is already running or paused.
    @discardableResult
    func start(from url: URL) async -> JingleTimer? {
        guard let request = TimerLink.parse(url) else { return nil }
        await boot()
        selectedTab = .timers
        let label = request.label ?? TimerText.defaultLabel(seconds: request.seconds)
        if let existing = library.activeMatch(label: label, seconds: request.seconds) {
            return existing
        }
        return start(seconds: request.seconds, label: request.label)
    }

    func pause(_ id: String) {
        library.update(id: id) { $0.pause(at: Date()) }
        persist()
    }

    func resume(_ id: String) {
        library.update(id: id) { $0.resume(at: Date()) }
        persist()
    }

    func restart(_ id: String) {
        if ringingTimerID == id { stopRinging() }
        library.update(id: id) { $0.restart(at: Date()) }
        persist()
    }

    func remove(_ id: String) {
        if ringingTimerID == id { stopRinging() }
        ringQueue.removeAll { $0 == id }
        library.remove(id: id)
        SystemTimerScheduler.stopAlerting(timerID: id)
        persist()
        Task { await notifications.clear(timerID: id) }
    }

    func clearFinished() {
        for timer in library.timers where timer.isFinished {
            library.remove(id: timer.id)
        }
        persist()
    }

    func newCustom() {
        guard !library.isFull else {
            notice = "Twelve timers is the limit. Remove one to start another."
            return
        }
        editor = TimerDraft(
            id: UUID().uuidString.lowercased(),
            isNew: true,
            label: "",
            hours: 1,
            minutes: 0,
            tone: lastTone
        )
    }

    func edit(_ timer: JingleTimer) {
        let total = timer.totalSeconds
        editor = TimerDraft(
            id: timer.id,
            isNew: false,
            label: timer.label,
            hours: total / 3600,
            minutes: (total % 3600) / 60,
            tone: timer.tone
        )
    }

    func save(_ draft: TimerDraft) {
        guard draft.isValid else { return }
        stopPreview()
        lastTone = draft.tone
        if draft.isNew {
            let name = draft.label.trimmingCharacters(in: .whitespacesAndNewlines)
            if let timer = JingleTimer.start(
                id: draft.id,
                label: name.isEmpty ? nil : name,
                seconds: draft.totalSeconds,
                tone: draft.tone,
                now: Date()
            ), library.upsert(timer) {
                persist()
            }
        } else {
            library.update(id: draft.id) {
                $0.edit(label: draft.label, totalSeconds: draft.totalSeconds, tone: draft.tone, now: Date())
            }
            persist()
        }
        editor = nil
    }

    func preview(tone: WakeTone) {
        if previewingTone == tone {
            stopPreview()
            return
        }
        previewingTone = tone
        engine.playPreview(tone: tone, rampSeconds: 4)
    }

    func stopPreview() {
        previewingTone = nil
        engine.stopPreview()
    }

    // MARK: ringing

    func stopRinging() {
        guard let id = ringingTimerID else { return }
        engine.dismiss()
        UIApplication.shared.isIdleTimerDisabled = false
        ringingTimerID = nil
        library.acknowledge(id: id)
        store.save(library)
        // Stop the AlarmKit alert immediately. The Darwin reload can see the
        // already-saved library and skip rearm, which used to leave Tea ringing.
        SystemTimerScheduler.stopAlerting(timerID: id)
        TimerLibraryNotifierBridge.postChanged()
        Task {
            await notifications.clear(timerID: id)
            await rearm()
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        if let next = ringQueue.first {
            ringQueue.removeFirst()
            beginRinging(next)
        }
    }

    private func ringRecentlyFinished() {
        let cutoff = Date().addingTimeInterval(-15 * 60)
        let ids = library.timers
            .filter { $0.needsAlert && ($0.finishedAt ?? .distantPast) >= cutoff }
            .map(\.id)
        ids.forEach(beginRinging)
    }

    private func beginRinging(_ id: String) {
        guard let timer = library.timer(id: id), timer.needsAlert else { return }
        if ringingTimerID == id { return }
        if ringingTimerID != nil {
            if !ringQueue.contains(id) { ringQueue.append(id) }
            return
        }
        stopPreview()
        ringingTimerID = id
        UIApplication.shared.isIdleTimerDisabled = true
        engine.playAlarm(tone: timer.tone, rampSeconds: 6, alarmID: id)
    }

    // MARK: clock

    private func tick() {
        now = Date()
        let done = library.settle(at: now)
        guard !done.isEmpty else { return }
        store.save(library)
        WidgetCenter.shared.reloadAllTimelines()
        Task { await liveActivities.sync(library: library, now: Date()) }
        // AlarmKit rings by itself, so Jingle only plays when it armed notifications instead.
        if sceneIsActive {
            done.forEach(beginRinging)
        }
    }

    // MARK: persistence and scheduling

    private func reloadFromStore() {
        let loaded = store.load()
        guard loaded != library else { return }
        library = loaded
        if let ringing = ringingTimerID, library.timer(id: ringing)?.needsAlert != true {
            engine.dismiss()
            UIApplication.shared.isIdleTimerDisabled = false
            ringingTimerID = nil
        }
        Task { await rearm() }
    }

    private func persist() {
        store.save(library)
        TimerLibraryNotifierBridge.postChanged()
        now = Date()
        Task { await rearm() }
    }

    /// AlarmKit when it is authorized, otherwise notifications with the same tone.
    private func rearm() async {
        let snapshot = library
        let at = Date()
        let drafts = SystemTimerPlanner.drafts(for: snapshot, now: at)
        let authorized = (await permissions.signals()).alarmKit == .authorized
        if authorized, await SystemTimerScheduler.sync(drafts) {
            await notifications.clearPending()
        } else {
            SystemTimerScheduler.cancelRemembered()
            await notifications.reschedule(library: snapshot, now: at)
        }
        await liveActivities.sync(library: snapshot, now: at)
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: notification delegate

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        Task { @MainActor in
            await boot()
            library = store.load()
            let done = library.settle(at: Date(), grace: 2)
            if !done.isEmpty { store.save(library) }
            if let id = TimerNotificationIdentity.timerID(from: notification.request.identifier) {
                beginRinging(id)
            }
            // The player supplies the sound while Jingle is open.
            let presentation = TimerNotificationPlanner.foregroundPresentation
            var options: UNNotificationPresentationOptions = []
            if presentation.showsBanner { options.insert(.banner) }
            if presentation.showsList { options.insert(.list) }
            completionHandler(options)
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        Task { @MainActor in
            defer { completionHandler() }
            await boot()
            library = store.load()
            let done = library.settle(at: Date(), grace: 2)
            if !done.isEmpty { store.save(library) }
            guard let id = TimerNotificationIdentity.timerID(from: response.notification.request.identifier) else { return }
            selectedTab = .timers
            if response.actionIdentifier == TimerNotificationIdentity.stopActionIdentifier
                || response.actionIdentifier == UNNotificationDismissActionIdentifier {
                if ringingTimerID == id {
                    stopRinging()
                } else {
                    library.acknowledge(id: id)
                    store.save(library)
                    TimerLibraryNotifierBridge.postChanged()
                    await notifications.clear(timerID: id)
                }
            } else {
                beginRinging(id)
            }
            await liveActivities.sync(library: library, now: Date())
        }
    }
}

/// Posts the Darwin notification other processes use to say the timer list changed.
enum TimerLibraryNotifierBridge {
    static func postChanged() {
        TimerLibraryNotifier.postChanged()
    }
}

final class TimerChangeObserver {
    var onChange: @MainActor () -> Void = {}

    func start() {
        let opaque = Unmanaged.passUnretained(self).toOpaque()
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            opaque,
            { _, observer, _, _, _ in
                guard let observer else { return }
                let object = Unmanaged<TimerChangeObserver>.fromOpaque(observer).takeUnretainedValue()
                Task { @MainActor in
                    object.onChange()
                }
            },
            TimerLibraryEvents.changedNotification as CFString,
            nil,
            .deliverImmediately
        )
    }

    deinit {
        CFNotificationCenterRemoveObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            Unmanaged.passUnretained(self).toOpaque(),
            CFNotificationName(rawValue: TimerLibraryEvents.changedNotification as CFString),
            nil
        )
    }
}
