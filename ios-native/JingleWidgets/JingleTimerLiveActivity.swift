import ActivityKit
import JingleCore
import SwiftUI
import WidgetKit

struct JingleTimerLiveActivity: Widget {
    private static let orange = Color(red: 0.969, green: 0.576, blue: 0.102)
    private static let text = Color(red: 0.965, green: 0.945, blue: 0.910)
    private static let muted = Color(red: 0.604, green: 0.580, blue: 0.541)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: JingleTimerAttributes.self) { context in
            lockScreen(context)
                .activityBackgroundTint(Color(red: 0.027, green: 0.027, blue: 0.031))
                .activitySystemActionForegroundColor(Self.text)
                .widgetURL(URL(string: "jingle://timers"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: context.state.status == .paused ? "pause.circle.fill" : "timer")
                        .font(.title2)
                        .foregroundStyle(Self.orange)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    countdown(context)
                        .font(.title2.weight(.medium).monospacedDigit())
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 120, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(context.state.label)
                            .font(.headline)
                            .lineLimit(1)
                        progress(context)
                    }
                }
            } compactLeading: {
                Image(systemName: context.state.status == .paused ? "pause.fill" : "timer")
                    .foregroundStyle(Self.orange)
            } compactTrailing: {
                countdown(context)
                    .font(.caption.monospacedDigit())
                    .frame(maxWidth: 56)
                    .minimumScaleFactor(0.6)
            } minimal: {
                Image(systemName: "timer")
                    .foregroundStyle(Self.orange)
            }
            .keylineTint(Self.orange)
            .widgetURL(URL(string: "jingle://timers"))
        }
    }

    private func lockScreen(_ context: ActivityViewContext<JingleTimerAttributes>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: context.state.status == .paused ? "pause.circle.fill" : "timer")
                    .font(.title2)
                    .foregroundStyle(Self.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.state.label)
                        .font(.headline)
                        .foregroundStyle(Self.text)
                        .lineLimit(1)
                    Text(subtitle(context))
                        .font(.subheadline)
                        .foregroundStyle(Self.muted)
                }
                Spacer(minLength: 8)
                countdown(context)
                    .font(.system(size: 34, weight: .medium, design: .serif).monospacedDigit())
                    .foregroundStyle(Self.text)
                    .multilineTextAlignment(.trailing)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: 150, alignment: .trailing)
            }
            progress(context)
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func countdown(_ context: ActivityViewContext<JingleTimerAttributes>) -> some View {
        if context.isStale || (context.state.status == .running && context.state.endDate <= Date()) {
            Text("Done")
        } else if context.state.status == .paused {
            Text(TimerText.clock(context.state.pausedRemaining))
        } else {
            Text(timerInterval: Date()...context.state.endDate, countsDown: true)
        }
    }

    @ViewBuilder
    private func progress(_ context: ActivityViewContext<JingleTimerAttributes>) -> some View {
        if context.state.status == .running, context.state.endDate > Date(), !context.isStale {
            ProgressView(timerInterval: context.state.startDate...context.state.endDate, countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .tint(Self.orange)
        } else {
            let total = Double(max(1, context.state.totalSeconds))
            let done = context.state.status == .paused ? 1 - context.state.pausedRemaining / total : 1
            ProgressView(value: min(1, max(0, done)))
                .tint(Self.orange)
        }
    }

    private func subtitle(_ context: ActivityViewContext<JingleTimerAttributes>) -> String {
        let length = TimerText.long(seconds: context.state.totalSeconds)
        if context.isStale { return "\(length) finished" }
        switch context.state.status {
        case .paused: return "Paused \u{00B7} \(length)"
        default: return "Ends \(TimerText.endsAt(context.state.endDate)) \u{00B7} \(length)"
        }
    }
}
