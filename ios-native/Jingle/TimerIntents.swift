import AppIntents
import Foundation
import JingleCore

/// Lengths Siri understands in "Start a 2 hour timer in Jingle".
enum TimerPresetOption: String, AppEnum {
    case minutes15
    case minutes30
    case hour1
    case hours2
    case hours3
    case hours4
    case hours6
    case hours8
    case hours12

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Timer length"

    static var caseDisplayRepresentations: [TimerPresetOption: DisplayRepresentation] = [
        .minutes15: "15 minute",
        .minutes30: "30 minute",
        .hour1: "1 hour",
        .hours2: "2 hour",
        .hours3: "3 hour",
        .hours4: "4 hour",
        .hours6: "6 hour",
        .hours8: "8 hour",
        .hours12: "12 hour",
    ]

    var seconds: Int {
        switch self {
        case .minutes15: return 15 * 60
        case .minutes30: return 30 * 60
        case .hour1: return 3600
        case .hours2: return 2 * 3600
        case .hours3: return 3 * 3600
        case .hours4: return 4 * 3600
        case .hours6: return 6 * 3600
        case .hours8: return 8 * 3600
        case .hours12: return 12 * 3600
        }
    }
}

enum TimerIntentError: Error, CustomLocalizedStringResourceConvertible {
    case invalidLength
    case full

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .invalidLength: return "Pick a length between 1 minute and 99 hours 59 minutes."
        case .full: return "Jingle already has twelve timers. Remove one first."
        }
    }
}

struct StartJingleTimerIntent: AppIntent {
    static var title: LocalizedStringResource = "Start a Jingle timer"
    static var description = IntentDescription("Starts a timer of 15 minutes up to 12 hours in Jingle.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Length")
    var length: TimerPresetOption

    @Parameter(title: "Name")
    var name: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Start a \(\.$length) timer")
    }

    init() {
        length = .hour1
    }

    init(length: TimerPresetOption, name: String? = nil) {
        self.length = length
        self.name = name
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let clean = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let timer = await TimerController.shared.startFromIntent(
            seconds: length.seconds,
            label: (clean?.isEmpty ?? true) ? nil : clean
        ) else {
            throw TimerIntentError.full
        }
        return .result(dialog: "Started a \(TimerText.long(seconds: timer.totalSeconds)) timer.")
    }
}

/// Any length, for the Shortcuts app.
struct StartCustomJingleTimerIntent: AppIntent {
    static var title: LocalizedStringResource = "Start a custom Jingle timer"
    static var description = IntentDescription("Starts a Jingle timer for any number of hours and minutes.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Hours", default: 1, inclusiveRange: (0, 99))
    var hours: Int

    @Parameter(title: "Minutes", default: 0, inclusiveRange: (0, 59))
    var minutes: Int

    @Parameter(title: "Name")
    var name: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Start a timer for \(\.$hours) hours \(\.$minutes) minutes")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let seconds = hours * 3600 + minutes * 60
        guard seconds >= 60 else { throw TimerIntentError.invalidLength }
        let clean = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let timer = await TimerController.shared.startFromIntent(
            seconds: seconds,
            label: (clean?.isEmpty ?? true) ? nil : clean
        ) else {
            throw TimerIntentError.full
        }
        return .result(dialog: "Started a \(TimerText.long(seconds: timer.totalSeconds)) timer.")
    }
}

enum AlarmIntentError: Error, CustomLocalizedStringResourceConvertible {
    case full

    var localizedStringResource: LocalizedStringResource {
        "Jingle already has eight alarms. Remove one first."
    }
}

/// "Set an alarm for 11:11 PM in Jingle" and the Shortcuts app.
struct SetJingleAlarmIntent: AppIntent {
    static var title: LocalizedStringResource = "Set a Jingle alarm"
    static var description = IntentDescription("Sets a one-time alarm in Jingle.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Hour", default: 7, inclusiveRange: (0, 23))
    var hour: Int

    @Parameter(title: "Minute", default: 0, inclusiveRange: (0, 59))
    var minute: Int

    @Parameter(title: "Label")
    var label: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Set an alarm for \(\.$hour):\(\.$minute)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let clean = label?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard let alarm = AlarmController.shared.armOneShot(
            hour: hour,
            minute: minute,
            label: clean.isEmpty ? "Alarm" : clean
        ) else {
            throw AlarmIntentError.full
        }
        return .result(dialog: "Set a one-time alarm for \(AlarmClockText.time(hour: alarm.hour, minute: alarm.minute)).")
    }
}

struct JingleShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: SetJingleAlarmIntent(),
            phrases: [
                "Set an alarm in \(.applicationName)",
                "Set a one-time alarm in \(.applicationName)",
                "Wake me with \(.applicationName)",
            ],
            shortTitle: "Set an alarm",
            systemImageName: "alarm"
        )
        AppShortcut(
            intent: StartJingleTimerIntent(),
            phrases: [
                "Start a \(\.$length) timer in \(.applicationName)",
                "Start \(\.$length) timer in \(.applicationName)",
                "Set a \(\.$length) timer in \(.applicationName)",
                "Set \(\.$length) timer in \(.applicationName)",
            ],
            shortTitle: "Start a timer",
            systemImageName: "timer"
        )
        AppShortcut(
            intent: StartCustomJingleTimerIntent(),
            phrases: [
                "Start a custom timer in \(.applicationName)",
                "Start a long timer in \(.applicationName)",
            ],
            shortTitle: "Custom timer",
            systemImageName: "hourglass"
        )
    }
}
