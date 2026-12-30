import Foundation

public enum TimerStatus: String, Codable, Sendable, Hashable {
    case running
    case paused
    case finished
}

/// A named countdown. A running timer is defined by the wall-clock `endDate`, so it keeps
/// counting while Jingle is closed. A paused timer remembers how much was left.
public struct JingleTimer: Codable, Equatable, Identifiable, Sendable, Hashable {
    public static let minimumSeconds = 1
    /// 99 hours 59 minutes.
    public static let maximumSeconds = 99 * 3600 + 59 * 60
    public static let maximumLabelLength = 40

    public var id: String
    public var label: String
    public var totalSeconds: Int
    public var status: TimerStatus
    public var endDate: Date?
    public var pausedRemaining: Double?
    public var tone: WakeTone
    public var createdAt: Date
    public var finishedAt: Date?
    /// True after Stop. A finished timer that is not acknowledged can still ring.
    public var acknowledged: Bool

    public init(
        id: String,
        label: String,
        totalSeconds: Int,
        status: TimerStatus,
        endDate: Date?,
        pausedRemaining: Double?,
        tone: WakeTone,
        createdAt: Date,
        finishedAt: Date? = nil,
        acknowledged: Bool = false
    ) {
        self.id = id
        self.label = label
        self.totalSeconds = totalSeconds
        self.status = status
        self.endDate = endDate
        self.pausedRemaining = pausedRemaining
        self.tone = tone
        self.createdAt = createdAt
        self.finishedAt = finishedAt
        self.acknowledged = acknowledged
    }

    /// A new timer that starts counting at `now`. Returns nil for a length outside 1 second ... 99:59.
    public static func start(
        id: String = UUID().uuidString.lowercased(),
        label: String? = nil,
        seconds: Int,
        tone: WakeTone = .featured,
        now: Date
    ) -> JingleTimer? {
        guard (minimumSeconds...maximumSeconds).contains(seconds) else { return nil }
        return JingleTimer(
            id: id,
            label: label ?? TimerText.defaultLabel(seconds: seconds),
            totalSeconds: seconds,
            status: .running,
            endDate: now.addingTimeInterval(TimeInterval(seconds)),
            pausedRemaining: nil,
            tone: tone,
            createdAt: now
        ).normalized()
    }

    public func normalized() -> JingleTimer {
        var copy = self
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.label = String((trimmed.isEmpty ? TimerText.defaultLabel(seconds: totalSeconds) : trimmed).prefix(Self.maximumLabelLength))
        copy.totalSeconds = min(Self.maximumSeconds, max(Self.minimumSeconds, totalSeconds))
        copy.id = String(id.prefix(80))
        if copy.status == .running, copy.endDate == nil {
            copy.status = .paused
            copy.pausedRemaining = Double(copy.totalSeconds)
        }
        switch copy.status {
        case .running:
            copy.pausedRemaining = nil
        case .paused:
            let left = copy.pausedRemaining ?? Double(copy.totalSeconds)
            copy.pausedRemaining = min(Double(copy.totalSeconds), max(0, left))
            copy.endDate = nil
        case .finished:
            copy.endDate = nil
            copy.pausedRemaining = nil
        }
        if copy.status != .finished {
            copy.acknowledged = false
        }
        return copy
    }

    public var isRunning: Bool { status == .running }
    public var isPaused: Bool { status == .paused }
    public var isFinished: Bool { status == .finished }

    /// Paused at the full length: it has not been started yet, or was edited.
    public var isReady: Bool {
        status == .paused && (pausedRemaining ?? Double(totalSeconds)) >= Double(totalSeconds)
    }

    public func remaining(at now: Date) -> TimeInterval {
        switch status {
        case .running:
            return max(0, (endDate ?? now).timeIntervalSince(now))
        case .paused:
            return pausedRemaining ?? Double(totalSeconds)
        case .finished:
            return 0
        }
    }

    /// 0 at the start, 1 when done.
    public func progress(at now: Date) -> Double {
        guard totalSeconds > 0 else { return 1 }
        let left = remaining(at: now)
        return min(1, max(0, 1 - left / Double(totalSeconds)))
    }

    public func isDue(at now: Date) -> Bool {
        status == .running && (endDate ?? now) <= now
    }

    public mutating func pause(at now: Date) {
        guard status == .running else { return }
        pausedRemaining = remaining(at: now)
        endDate = nil
        status = .paused
    }

    public mutating func resume(at now: Date) {
        guard status == .paused else { return }
        let left = pausedRemaining ?? Double(totalSeconds)
        guard left > 0 else {
            finish(at: now)
            return
        }
        endDate = now.addingTimeInterval(left)
        pausedRemaining = nil
        status = .running
    }

    /// Starts again from the full length.
    public mutating func restart(at now: Date) {
        endDate = now.addingTimeInterval(TimeInterval(totalSeconds))
        pausedRemaining = nil
        finishedAt = nil
        acknowledged = false
        status = .running
    }

    public mutating func finish(at now: Date) {
        endDate = nil
        pausedRemaining = nil
        finishedAt = now
        status = .finished
    }

    public mutating func acknowledge() {
        acknowledged = true
    }

    public var needsAlert: Bool { status == .finished && !acknowledged }

    /// Changes name, length and sound. A new length resets the countdown to the full length and
    /// keeps a running timer running. A timer that was done becomes ready, not running.
    public mutating func edit(label: String, totalSeconds seconds: Int, tone: WakeTone, now: Date) {
        let lengthChanged = seconds != totalSeconds
        let wasDefaultLabel = self.label == TimerText.defaultLabel(seconds: totalSeconds)
        let clamped = min(Self.maximumSeconds, max(Self.minimumSeconds, seconds))
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        self.label = trimmed.isEmpty || (wasDefaultLabel && trimmed == self.label && lengthChanged)
            ? TimerText.defaultLabel(seconds: clamped)
            : trimmed
        self.tone = tone
        guard lengthChanged || status == .finished else { return }
        totalSeconds = clamped
        switch status {
        case .running:
            endDate = now.addingTimeInterval(TimeInterval(clamped))
        case .paused:
            pausedRemaining = Double(clamped)
        case .finished:
            status = .paused
            pausedRemaining = Double(clamped)
            finishedAt = nil
            acknowledged = false
        }
    }
}

public struct TimerLibrary: Codable, Equatable, Sendable {
    public static let maximumTimers = 12
    public static let storageVersion = 1

    public var version: Int
    public var timers: [JingleTimer]

    public init(version: Int = TimerLibrary.storageVersion, timers: [JingleTimer] = []) {
        self.version = version
        self.timers = timers
    }

    public static let empty = TimerLibrary()

    public var isFull: Bool { timers.count >= Self.maximumTimers }

    public func timer(id: String) -> JingleTimer? {
        timers.first { $0.id == id }
    }

    /// A running or paused timer with this name and length. Finished timers do not match,
    /// so the same link can start the countdown again after it ends.
    public func activeMatch(label: String, seconds: Int) -> JingleTimer? {
        timers.first {
            ($0.isRunning || $0.isPaused) && $0.totalSeconds == seconds && $0.label == label
        }
    }

    /// Adds or replaces. Returns false when the list is full and the timer is new.
    @discardableResult
    public mutating func upsert(_ timer: JingleTimer) -> Bool {
        let clean = timer.normalized()
        guard !clean.id.isEmpty else { return false }
        if let index = timers.firstIndex(where: { $0.id == clean.id }) {
            timers[index] = clean
            return true
        }
        guard timers.count < Self.maximumTimers else { return false }
        timers.append(clean)
        return true
    }

    public mutating func remove(id: String) {
        timers.removeAll { $0.id == id }
    }

    public mutating func update(id: String, _ change: (inout JingleTimer) -> Void) {
        guard let index = timers.firstIndex(where: { $0.id == id }) else { return }
        change(&timers[index])
    }

    /// Marks every running timer whose end has passed as finished. Returns their ids, soonest first.
    /// `grace` lets a notification that arrives a moment early still finish the timer.
    @discardableResult
    public mutating func settle(at now: Date, grace: TimeInterval = 0) -> [String] {
        var done: [(Date, String)] = []
        let cutoff = now.addingTimeInterval(max(0, grace))
        for index in timers.indices where timers[index].isRunning && (timers[index].endDate ?? now) <= cutoff {
            let ended = timers[index].endDate ?? now
            timers[index].finish(at: ended)
            done.append((ended, timers[index].id))
        }
        return done.sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map(\.1)
    }

    public mutating func acknowledge(id: String) {
        update(id: id) { $0.acknowledge() }
    }

    public var running: [JingleTimer] {
        timers.filter(\.isRunning).sorted { ($0.endDate ?? .distantFuture, $0.id) < ($1.endDate ?? .distantFuture, $1.id) }
    }

    /// The running timer that ends first.
    public var nextEnding: JingleTimer? { running.first }

    public var hasActive: Bool { timers.contains { $0.isRunning || $0.isPaused && !$0.isReady } }

    /// Running soonest-first, then paused, then done (latest first).
    public func sortedForDisplay() -> [JingleTimer] {
        func rank(_ timer: JingleTimer) -> Int {
            switch timer.status {
            case .running: return 0
            case .paused: return 1
            case .finished: return 2
            }
        }
        return timers.sorted { a, b in
            if rank(a) != rank(b) { return rank(a) < rank(b) }
            switch a.status {
            case .running:
                return (a.endDate ?? .distantFuture, a.id) < (b.endDate ?? .distantFuture, b.id)
            case .paused:
                return (a.createdAt, a.id) < (b.createdAt, b.id)
            case .finished:
                return (b.finishedAt ?? .distantPast, a.id) < (a.finishedAt ?? .distantPast, b.id)
            }
        }
    }
}

public enum TimerLibraryEvents {
    public static let changedNotification = "app.jingle.ios.timers-changed"
}

/// Timers live beside the alarms in the same App Group, under their own key.
public final class TimerStore {
    public static let storageKey = "jingle.timers.v1"

    private let store: KeyValueStoring
    private let key: String

    public init(store: KeyValueStoring, key: String = TimerStore.storageKey) {
        self.store = store
        self.key = key
    }

    public static func appGroup() -> TimerStore {
        let defaults = UserDefaults(suiteName: AlarmStore.appGroupIdentifier) ?? .standard
        return TimerStore(store: defaults)
    }

    public func load() -> TimerLibrary {
        guard let data = store.data(forKey: key),
              let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (raw["version"] as? Int) == TimerLibrary.storageVersion,
              let rows = raw["timers"] as? [Any] else {
            return .empty
        }
        var timers: [JingleTimer] = []
        for row in rows {
            if let timer = Self.timer(from: row) {
                timers.append(timer)
            }
            if timers.count == TimerLibrary.maximumTimers { break }
        }
        return TimerLibrary(timers: timers)
    }

    public func save(_ library: TimerLibrary) {
        let kept = library.timers.prefix(TimerLibrary.maximumTimers).map { $0.normalized() }
        let raw: [String: Any] = [
            "version": TimerLibrary.storageVersion,
            "timers": kept.map(Self.dictionary(from:)),
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: raw, options: [.sortedKeys]) else { return }
        store.set(data, forKey: key)
    }

    private static func dictionary(from timer: JingleTimer) -> [String: Any] {
        var row: [String: Any] = [
            "id": timer.id,
            "label": timer.label,
            "totalSeconds": timer.totalSeconds,
            "status": timer.status.rawValue,
            "tone": timer.tone.rawValue,
            "createdAt": timer.createdAt.timeIntervalSince1970,
        ]
        if let endDate = timer.endDate { row["endDate"] = endDate.timeIntervalSince1970 }
        if let paused = timer.pausedRemaining { row["pausedRemaining"] = paused }
        if let finishedAt = timer.finishedAt { row["finishedAt"] = finishedAt.timeIntervalSince1970 }
        if timer.acknowledged { row["acknowledged"] = true }
        return row
    }

    private static func timer(from value: Any) -> JingleTimer? {
        guard let row = value as? [String: Any] else { return nil }
        guard let id = row["id"] as? String, !id.isEmpty, id.count <= 80 else { return nil }
        guard let total = number(row["totalSeconds"]).map({ Int($0) }),
              (JingleTimer.minimumSeconds...JingleTimer.maximumSeconds).contains(total) else { return nil }
        guard let status = (row["status"] as? String).flatMap(TimerStatus.init(rawValue:)) else { return nil }
        let tone = WakeTone(rawValue: (row["tone"] as? String) ?? "") ?? .featured
        let created = number(row["createdAt"]).map(Date.init(timeIntervalSince1970:)) ?? Date(timeIntervalSince1970: 0)
        return JingleTimer(
            id: id,
            label: (row["label"] as? String) ?? "",
            totalSeconds: total,
            status: status,
            endDate: number(row["endDate"]).map(Date.init(timeIntervalSince1970:)),
            pausedRemaining: number(row["pausedRemaining"]),
            tone: tone,
            createdAt: created,
            finishedAt: number(row["finishedAt"]).map(Date.init(timeIntervalSince1970:)),
            acknowledged: (row["acknowledged"] as? Bool) == true
        ).normalized()
    }

    private static func number(_ value: Any?) -> Double? {
        if let double = value as? Double { return double }
        if let int = value as? Int { return Double(int) }
        return nil
    }
}
