import Foundation
import XCTest
@testable import JingleCore

final class TimerTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    // MARK: presets and text

    func testPresetsCoverEveryRequestedLength() {
        XCTAssertEqual(
            TimerPreset.all.map(\.seconds),
            [900, 1800, 3600, 7200, 10800, 14400, 21600, 28800, 43200]
        )
        XCTAssertEqual(TimerPreset.all.map(\.shortTitle), ["15m", "30m", "1h", "2h", "3h", "4h", "6h", "8h", "12h"])
        XCTAssertEqual(TimerPreset.all.map(\.longTitle).prefix(4), ["15 min", "30 min", "1 hour", "2 hours"])
    }

    func testTextFormats() {
        XCTAssertEqual(TimerText.clock(7200), "2:00:00")
        XCTAssertEqual(TimerText.clock(3599.2), "1:00:00")
        XCTAssertEqual(TimerText.clock(59.1), "1:00")
        XCTAssertEqual(TimerText.clock(0), "0:00")
        XCTAssertEqual(TimerText.clock(-5), "0:00")
        XCTAssertEqual(TimerText.clock(9015), "2:30:15")
        XCTAssertEqual(TimerText.long(seconds: 9000), "2 hours 30 min")
        XCTAssertEqual(TimerText.long(seconds: 3600), "1 hour")
        XCTAssertEqual(TimerText.short(seconds: 9000), "2h 30m")
        XCTAssertEqual(TimerText.short(seconds: 45), "45s")
        XCTAssertEqual(TimerText.defaultLabel(seconds: 7200), "2 hours timer")
    }

    func testEndsSummaryNamesTheDayWhenNotToday() {
        let start = utc.date(from: DateComponents(year: 2027, month: 1, day: 4, hour: 22, minute: 0))!
        let sameDay = start.addingTimeInterval(3600)
        let tomorrow = start.addingTimeInterval(3 * 3600 + 15 * 60)
        let later = start.addingTimeInterval(40 * 3600)
        XCTAssertEqual(TimerText.endsSummary(sameDay, now: start, calendar: utc), "Ends 11:00 PM")
        XCTAssertEqual(TimerText.endsSummary(tomorrow, now: start, calendar: utc), "Ends tomorrow 1:15 AM")
        XCTAssertTrue(TimerText.endsSummary(later, now: start, calendar: utc).hasPrefix("Ends Wednesday"))
    }

    // MARK: timer lifecycle

    func testStartRejectsZeroAndOverMaximum() {
        XCTAssertNil(JingleTimer.start(seconds: 0, now: t0))
        XCTAssertNil(JingleTimer.start(seconds: JingleTimer.maximumSeconds + 1, now: t0))
        XCTAssertNotNil(JingleTimer.start(seconds: JingleTimer.maximumSeconds, now: t0))
    }

    func testRunningTimerCountsDownFromWallClock() throws {
        let timer = try XCTUnwrap(JingleTimer.start(seconds: 7200, now: t0))
        XCTAssertEqual(timer.label, "2 hours timer")
        XCTAssertEqual(timer.remaining(at: t0), 7200, accuracy: 0.001)
        XCTAssertEqual(timer.remaining(at: t0.addingTimeInterval(3600)), 3600, accuracy: 0.001)
        XCTAssertEqual(timer.progress(at: t0.addingTimeInterval(1800)), 0.25, accuracy: 0.001)
        XCTAssertFalse(timer.isDue(at: t0.addingTimeInterval(7199)))
        XCTAssertTrue(timer.isDue(at: t0.addingTimeInterval(7200)))
        XCTAssertEqual(timer.remaining(at: t0.addingTimeInterval(9999)), 0)
    }

    func testPauseFreezesAndResumeContinues() throws {
        var timer = try XCTUnwrap(JingleTimer.start(seconds: 3600, now: t0))
        timer.pause(at: t0.addingTimeInterval(600))
        XCTAssertTrue(timer.isPaused)
        XCTAssertNil(timer.endDate)
        XCTAssertEqual(timer.remaining(at: t0.addingTimeInterval(99_999)), 3000, accuracy: 0.001)
        XCTAssertFalse(timer.isDue(at: t0.addingTimeInterval(99_999)))
        timer.resume(at: t0.addingTimeInterval(1000))
        XCTAssertTrue(timer.isRunning)
        XCTAssertEqual(timer.endDate, t0.addingTimeInterval(4000))
        XCTAssertEqual(timer.remaining(at: t0.addingTimeInterval(1500)), 2500, accuracy: 0.001)
    }

    func testPausingTwiceOrResumingARunningTimerChangesNothing() throws {
        var timer = try XCTUnwrap(JingleTimer.start(seconds: 600, now: t0))
        let before = timer
        timer.resume(at: t0.addingTimeInterval(10))
        XCTAssertEqual(timer, before)
        timer.pause(at: t0.addingTimeInterval(100))
        let paused = timer
        timer.pause(at: t0.addingTimeInterval(400))
        XCTAssertEqual(timer, paused)
    }

    func testRestartAfterFinishRunsTheFullLengthAgain() throws {
        var timer = try XCTUnwrap(JingleTimer.start(seconds: 900, now: t0))
        timer.finish(at: t0.addingTimeInterval(900))
        XCTAssertTrue(timer.isFinished)
        XCTAssertEqual(timer.remaining(at: t0.addingTimeInterval(901)), 0)
        timer.restart(at: t0.addingTimeInterval(2000))
        XCTAssertTrue(timer.isRunning)
        XCTAssertNil(timer.finishedAt)
        XCTAssertEqual(timer.endDate, t0.addingTimeInterval(2900))
    }

    func testEditingLengthResetsCountdownAndKeepsState() throws {
        var running = try XCTUnwrap(JingleTimer.start(seconds: 3600, now: t0))
        running.edit(label: "Pasta", totalSeconds: 600, tone: .lowBloom, now: t0.addingTimeInterval(100))
        XCTAssertEqual(running.label, "Pasta")
        XCTAssertEqual(running.tone, .lowBloom)
        XCTAssertTrue(running.isRunning)
        XCTAssertEqual(running.endDate, t0.addingTimeInterval(700))

        var paused = try XCTUnwrap(JingleTimer.start(seconds: 3600, now: t0))
        paused.pause(at: t0.addingTimeInterval(60))
        paused.edit(label: paused.label, totalSeconds: 7200, tone: .featured, now: t0.addingTimeInterval(61))
        XCTAssertTrue(paused.isPaused)
        XCTAssertTrue(paused.isReady)
        XCTAssertEqual(paused.remaining(at: t0), 7200, accuracy: 0.001)
        XCTAssertEqual(paused.label, "2 hours timer", "A default name follows the new length")
    }

    func testRenameOnlyDoesNotRestartTheCountdown() throws {
        var timer = try XCTUnwrap(JingleTimer.start(seconds: 3600, now: t0))
        let end = timer.endDate
        timer.edit(label: "  Laundry  ", totalSeconds: 3600, tone: .featured, now: t0.addingTimeInterval(500))
        XCTAssertEqual(timer.label, "Laundry")
        XCTAssertEqual(timer.endDate, end)
    }

    func testEditingAFinishedTimerMakesItReadyNotRunning() throws {
        var timer = try XCTUnwrap(JingleTimer.start(seconds: 900, now: t0))
        timer.finish(at: t0.addingTimeInterval(900))
        timer.edit(label: "Tea", totalSeconds: 300, tone: .featured, now: t0.addingTimeInterval(1000))
        XCTAssertTrue(timer.isReady)
        XCTAssertEqual(timer.totalSeconds, 300)
    }

    func testBlankAndLongLabelsAreCleaned() throws {
        var timer = try XCTUnwrap(JingleTimer.start(label: "   ", seconds: 3600, now: t0))
        XCTAssertEqual(timer.label, "1 hour timer")
        timer.label = String(repeating: "x", count: 90)
        XCTAssertEqual(timer.normalized().label.count, JingleTimer.maximumLabelLength)
    }

    // MARK: library

    func testSettleFinishesOnlyDueTimersSoonestFirst() throws {
        var library = TimerLibrary()
        library.upsert(try XCTUnwrap(JingleTimer.start(id: "a", seconds: 7200, now: t0)))
        library.upsert(try XCTUnwrap(JingleTimer.start(id: "b", seconds: 900, now: t0)))
        library.upsert(try XCTUnwrap(JingleTimer.start(id: "c", seconds: 1800, now: t0)))
        var paused = try XCTUnwrap(JingleTimer.start(id: "p", seconds: 600, now: t0))
        paused.pause(at: t0.addingTimeInterval(1))
        library.upsert(paused)
        let done = library.settle(at: t0.addingTimeInterval(2000))
        XCTAssertEqual(done, ["b", "c"])
        XCTAssertTrue(library.timer(id: "b")?.isFinished ?? false)
        XCTAssertEqual(library.timer(id: "b")?.finishedAt, t0.addingTimeInterval(900))
        XCTAssertTrue(library.timer(id: "a")?.isRunning ?? false)
        XCTAssertTrue(library.timer(id: "p")?.isPaused ?? false)
        XCTAssertTrue(library.settle(at: t0.addingTimeInterval(2001)).isEmpty, "A timer rings once")
    }

    func testSettleGraceFinishesATimerAMomentEarly() throws {
        var library = TimerLibrary()
        library.upsert(try XCTUnwrap(JingleTimer.start(id: "early", seconds: 60, now: t0)))
        XCTAssertTrue(library.settle(at: t0.addingTimeInterval(58.5)).isEmpty)
        XCTAssertEqual(library.settle(at: t0.addingTimeInterval(58.5), grace: 2), ["early"])
        XCTAssertTrue(library.timer(id: "early")?.needsAlert ?? false)
    }

    func testAcknowledgeStopsAFinishedTimerFromAlertingAgain() throws {
        var library = TimerLibrary()
        library.upsert(try XCTUnwrap(JingleTimer.start(id: "tea", seconds: 60, now: t0)))
        XCTAssertEqual(library.settle(at: t0.addingTimeInterval(60)), ["tea"])
        library.acknowledge(id: "tea")
        XCTAssertTrue(library.timer(id: "tea")?.isFinished ?? false)
        XCTAssertFalse(library.timer(id: "tea")?.needsAlert ?? true)
        library.update(id: "tea") { $0.restart(at: t0.addingTimeInterval(90)) }
        XCTAssertFalse(library.timer(id: "tea")?.acknowledged ?? true)
    }

    func testSeveralTimersRunAtOnceAndDisplayRunningFirst() throws {
        var library = TimerLibrary()
        library.upsert(try XCTUnwrap(JingleTimer.start(id: "long", label: "Roast", seconds: 4 * 3600, now: t0)))
        library.upsert(try XCTUnwrap(JingleTimer.start(id: "short", label: "Eggs", seconds: 900, now: t0)))
        var paused = try XCTUnwrap(JingleTimer.start(id: "paused", label: "Laundry", seconds: 3600, now: t0))
        paused.pause(at: t0.addingTimeInterval(5))
        library.upsert(paused)
        var done = try XCTUnwrap(JingleTimer.start(id: "done", label: "Tea", seconds: 60, now: t0))
        done.finish(at: t0.addingTimeInterval(60))
        library.upsert(done)
        XCTAssertEqual(library.sortedForDisplay().map(\.id), ["short", "long", "paused", "done"])
        XCTAssertEqual(library.nextEnding?.id, "short")
        XCTAssertEqual(library.running.count, 2)
    }

    func testActiveMatchIgnoresFinishedTimers() throws {
        var library = TimerLibrary()
        let tea = try XCTUnwrap(JingleTimer.start(id: "tea", label: "Tea", seconds: 900, now: t0))
        XCTAssertTrue(library.upsert(tea))
        XCTAssertEqual(library.activeMatch(label: "Tea", seconds: 900)?.id, "tea")
        library.update(id: "tea") { $0.finish(at: t0.addingTimeInterval(900)) }
        XCTAssertNil(library.activeMatch(label: "Tea", seconds: 900))
        XCTAssertNil(library.activeMatch(label: "Tea", seconds: 1800))
    }

    func testLibraryCapsAtTwelveAndAllowsEditsWhenFull() throws {
        var library = TimerLibrary()
        for index in 0..<TimerLibrary.maximumTimers {
            XCTAssertTrue(library.upsert(try XCTUnwrap(JingleTimer.start(id: "t\(index)", seconds: 600, now: t0))))
        }
        XCTAssertTrue(library.isFull)
        XCTAssertFalse(library.upsert(try XCTUnwrap(JingleTimer.start(id: "extra", seconds: 600, now: t0))))
        XCTAssertTrue(library.upsert(try XCTUnwrap(JingleTimer.start(id: "t3", label: "Renamed", seconds: 600, now: t0))))
        XCTAssertEqual(library.timers.count, 12)
        XCTAssertEqual(library.timer(id: "t3")?.label, "Renamed")
        library.remove(id: "t3")
        XCTAssertEqual(library.timers.count, 11)
    }

    // MARK: store

    func testStoreRoundTripKeepsEveryState() throws {
        let store = TimerStore(store: MemoryDefaults())
        var library = TimerLibrary()
        library.upsert(try XCTUnwrap(JingleTimer.start(id: "run", label: "Roast", seconds: 4 * 3600, tone: .brassUnderLinen, now: t0)))
        var paused = try XCTUnwrap(JingleTimer.start(id: "pause", seconds: 3600, now: t0))
        paused.pause(at: t0.addingTimeInterval(900))
        library.upsert(paused)
        var done = try XCTUnwrap(JingleTimer.start(id: "done", seconds: 60, now: t0))
        done.finish(at: t0.addingTimeInterval(60))
        library.upsert(done)
        store.save(library)
        let loaded = store.load()
        XCTAssertEqual(loaded.timers.count, 3)
        XCTAssertEqual(loaded.timer(id: "run")?.tone, .brassUnderLinen)
        XCTAssertEqual(loaded.timer(id: "run")?.endDate?.timeIntervalSince1970 ?? 0, t0.timeIntervalSince1970 + 14400, accuracy: 0.5)
        XCTAssertEqual(loaded.timer(id: "pause")?.remaining(at: t0) ?? 0, 2700, accuracy: 0.5)
        XCTAssertTrue(loaded.timer(id: "done")?.isFinished ?? false)
        XCTAssertEqual(loaded.timer(id: "done")?.finishedAt?.timeIntervalSince1970 ?? 0, t0.timeIntervalSince1970 + 60, accuracy: 0.5)
        XCTAssertFalse(loaded.timer(id: "done")?.acknowledged ?? true)
        var acknowledged = loaded
        acknowledged.acknowledge(id: "done")
        store.save(acknowledged)
        XCTAssertTrue(store.load().timer(id: "done")?.acknowledged ?? false)
    }

    func testStoreSkipsBadRowsAndUnknownToneAndSurvivesGarbage() throws {
        let defaults = MemoryDefaults()
        let payload: [String: Any] = [
            "version": 1,
            "timers": [
                ["id": "ok", "label": "Fine", "totalSeconds": 600, "status": "running", "tone": "not-a-tone",
                 "createdAt": 1_800_000_000, "endDate": 1_800_000_600],
                ["id": "zero", "label": "Bad", "totalSeconds": 0, "status": "running"],
                ["id": "", "label": "NoID", "totalSeconds": 60, "status": "paused"],
                ["id": "weird", "totalSeconds": 60, "status": "exploding"],
                "nonsense",
            ],
        ]
        defaults.set(try JSONSerialization.data(withJSONObject: payload), forKey: TimerStore.storageKey)
        let loaded = TimerStore(store: defaults).load()
        XCTAssertEqual(loaded.timers.map(\.id), ["ok"])
        XCTAssertEqual(loaded.timers.first?.tone, .featured)

        let garbage = MemoryDefaults()
        garbage.set(Data("not json".utf8), forKey: TimerStore.storageKey)
        XCTAssertEqual(TimerStore(store: garbage).load(), .empty)
        XCTAssertEqual(TimerStore(store: MemoryDefaults()).load(), .empty)
    }

    func testTimersDoNotTouchTheAlarmLibraryKey() throws {
        let defaults = MemoryDefaults()
        let alarms = AlarmStore(store: defaults)
        alarms.save(AlarmLibrary(seeded: true, alarms: [Alarm.weekdayMorning()]))
        let timers = TimerStore(store: defaults)
        timers.save(TimerLibrary(timers: [try XCTUnwrap(JingleTimer.start(id: "x", seconds: 600, now: t0))]))
        XCTAssertEqual(alarms.load().alarms.count, 1)
        XCTAssertEqual(timers.load().timers.count, 1)
    }

    func testRunningTimerWithNoEndDateBecomesReadyNotLost() {
        let broken = JingleTimer(id: "b", label: "B", totalSeconds: 600, status: .running, endDate: nil,
                                 pausedRemaining: nil, tone: .featured, createdAt: t0).normalized()
        XCTAssertTrue(broken.isReady)
        XCTAssertEqual(broken.remaining(at: t0), 600, accuracy: 0.001)
    }

    // MARK: notifications

    func testNotificationPlanUsesTheTimersToneAndFollowUps() throws {
        let timer = try XCTUnwrap(JingleTimer.start(id: "abc", label: "Roast", seconds: 4 * 3600, tone: .keysInTheAmber, now: t0))
        let plan = TimerNotificationPlanner.requests(for: timer, now: t0.addingTimeInterval(60))
        XCTAssertEqual(plan.map(\.identifier), ["jingle.timer.abc", "jingle.timer.abc.r1", "jingle.timer.abc.r2"])
        XCTAssertEqual(plan[0].interval, 4 * 3600 - 60, accuracy: 0.001)
        XCTAssertEqual(plan[1].interval, 4 * 3600 - 60 + 60, accuracy: 0.001)
        XCTAssertEqual(plan[2].interval, 4 * 3600 - 60 + 180, accuracy: 0.001)
        XCTAssertEqual(plan[0].title, "Roast")
        XCTAssertEqual(plan[0].body, "Your 4 hours timer is done.")
        XCTAssertEqual(plan[0].soundName, "02-keys-in-the-amber.caf")
        XCTAssertFalse(plan[0].isReminder)
        XCTAssertTrue(plan[1].isReminder)
        XCTAssertTrue(plan.allSatisfy { $0.categoryIdentifier == "jingle.timer" })
    }

    func testNoNotificationsForPausedFinishedOrExpiredTimers() throws {
        var library = TimerLibrary()
        var paused = try XCTUnwrap(JingleTimer.start(id: "p", seconds: 3600, now: t0))
        paused.pause(at: t0.addingTimeInterval(1))
        library.upsert(paused)
        var done = try XCTUnwrap(JingleTimer.start(id: "d", seconds: 60, now: t0))
        done.finish(at: t0.addingTimeInterval(60))
        library.upsert(done)
        library.upsert(try XCTUnwrap(JingleTimer.start(id: "late", seconds: 60, now: t0)))
        XCTAssertTrue(TimerNotificationPlanner.requests(for: library, now: t0.addingTimeInterval(120)).isEmpty)
        library.upsert(try XCTUnwrap(JingleTimer.start(id: "ok", seconds: 3600, now: t0)))
        let ids = Set(TimerNotificationPlanner.requests(for: library, now: t0.addingTimeInterval(120)).map(\.timerID))
        XCTAssertEqual(ids, ["ok"])
    }

    func testTimerNotificationsPreferTheEndAlertWhenTheBudgetIsTight() throws {
        var library = TimerLibrary()
        library.upsert(try XCTUnwrap(JingleTimer.start(id: "soon", seconds: 120, now: t0)))
        library.upsert(try XCTUnwrap(JingleTimer.start(id: "later", seconds: 600, now: t0)))
        let capped = TimerNotificationPlanner.requests(for: library, now: t0, limit: 3)
        XCTAssertEqual(capped.map(\.identifier), ["jingle.timer.soon", "jingle.timer.later", "jingle.timer.soon.r1"])
        XCTAssertTrue(capped.prefix(2).allSatisfy { !$0.isReminder })
        XCTAssertTrue(TimerNotificationPlanner.requests(for: library, now: t0, limit: 0).isEmpty)
        XCTAssertEqual(LocalNotificationBudget.remaining(after: 56), 8)
        XCTAssertEqual(LocalNotificationBudget.remaining(after: 80), 0)
    }

    func testIdentifierParsingHandlesFollowUpsAndAlarms() {
        XCTAssertEqual(TimerNotificationIdentity.timerID(from: "jingle.timer.abc-123"), "abc-123")
        XCTAssertEqual(TimerNotificationIdentity.timerID(from: "jingle.timer.abc-123.r2"), "abc-123")
        XCTAssertNil(TimerNotificationIdentity.timerID(from: "jingle.alarm.abc-123"))
        XCTAssertNil(TimerNotificationIdentity.timerID(from: "jingle.timer."))
        XCTAssertNil(AlarmNotificationIdentity.alarmID(from: "jingle.timer.abc"), "Alarm and timer ids never collide")
    }

    func testForegroundPresentationShowsBannerButLeavesSoundToThePlayer() {
        let presentation = TimerNotificationPlanner.foregroundPresentation
        XCTAssertTrue(presentation.showsBanner)
        XCTAssertFalse(presentation.playsSound)
    }

    func testEveryTimerToneIsAShortEnoughNotificationSound() {
        for tone in WakeTone.allCases {
            XCTAssertLessThanOrEqual(tone.duration, 30, "iOS plays a notification sound for at most 30 seconds")
        }
    }

    // MARK: system alarm and live activity plans

    func testSystemDraftsAreOnlyRunningTimersWithTheirEndDate() throws {
        var library = TimerLibrary()
        library.upsert(try XCTUnwrap(JingleTimer.start(id: "a", label: "Roast", seconds: 3 * 3600, tone: .lowBloom, now: t0)))
        var paused = try XCTUnwrap(JingleTimer.start(id: "p", seconds: 3600, now: t0))
        paused.pause(at: t0.addingTimeInterval(10))
        library.upsert(paused)
        let drafts = SystemTimerPlanner.drafts(for: library, now: t0.addingTimeInterval(5))
        XCTAssertEqual(drafts, [SystemTimerDraft(
            timerID: "a", title: "Roast",
            fireDate: t0.addingTimeInterval(3 * 3600),
            soundFileName: "08-the-low-bloom.caf"
        )])
    }

    func testLiveActivitiesFavorSoonestRunningThenPausedAndCapAtThree() throws {
        var library = TimerLibrary()
        for (index, hours) in [8, 1, 4, 2].enumerated() {
            library.upsert(try XCTUnwrap(JingleTimer.start(id: "r\(index)", seconds: hours * 3600, now: t0)))
        }
        var paused = try XCTUnwrap(JingleTimer.start(id: "p", seconds: 3600, now: t0))
        paused.pause(at: t0.addingTimeInterval(10))
        library.upsert(paused)
        XCTAssertEqual(TimerActivityPlanner.visible(in: library, now: t0).map(\.id), ["r1", "r3", "r2"])
        library.remove(id: "r0"); library.remove(id: "r2"); library.remove(id: "r3")
        XCTAssertEqual(TimerActivityPlanner.visible(in: library, now: t0).map(\.id), ["r1", "p"])
    }

    func testWidgetLeadsWithSoonestAndCountsTheRest() throws {
        var library = TimerLibrary()
        library.upsert(try XCTUnwrap(JingleTimer.start(id: "late", seconds: 6 * 3600, now: t0)))
        library.upsert(try XCTUnwrap(JingleTimer.start(id: "soon", seconds: 1800, now: t0)))
        var done = try XCTUnwrap(JingleTimer.start(id: "done", seconds: 60, now: t0))
        done.finish(at: t0.addingTimeInterval(60))
        library.upsert(done)
        let snapshot = TimerWidgetSnapshot.make(library: library, now: t0.addingTimeInterval(120))
        XCTAssertEqual(snapshot.lead?.id, "soon")
        XCTAssertEqual(snapshot.others.map(\.id), ["late"])
        XCTAssertEqual(snapshot.activeCount, 2)
        XCTAssertEqual(TimerWidgetSnapshot.nextChange(library: library, now: t0.addingTimeInterval(120)), t0.addingTimeInterval(1800))
        XCTAssertNil(TimerWidgetSnapshot.make(library: .empty, now: t0).lead)
    }
}
