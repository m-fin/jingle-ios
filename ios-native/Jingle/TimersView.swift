import JingleCore
import SwiftUI

struct TimersView: View {
    @EnvironmentObject private var model: TimerController
    @State private var confirmRemove: JingleTimer?

    var body: some View {
        ZStack {
            JingleTheme.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    quickStart
                    if let notice = model.notice {
                        Text(notice)
                            .font(.jingleText(14, weight: .medium))
                            .foregroundStyle(JingleTheme.orangeText)
                    }
                    timerList
                    footnotes
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 28)
            }
        }
        .sheet(item: $model.editor) { draft in
            TimerEditorView(draft: draft)
        }
        .confirmationDialog(
            "Cancel this timer?",
            isPresented: Binding(get: { confirmRemove != nil }, set: { if !$0 { confirmRemove = nil } }),
            titleVisibility: .visible,
            presenting: confirmRemove
        ) { timer in
            Button("Cancel \(timer.label)", role: .destructive) {
                model.remove(timer.id)
            }
            Button("Keep it", role: .cancel) {}
        } message: { timer in
            Text("\(TimerText.clock(timer.remaining(at: model.now))) is still left.")
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack {
            Text("Timers")
                .font(.jingleTime(28))
                .foregroundStyle(JingleTheme.text)
            Spacer()
            Button(action: model.newCustom) {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(JingleTheme.orangeText)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Add custom timer")
            .disabled(model.library.isFull)
        }
    }

    // MARK: quick start

    private var quickStart: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("QUICK START")
                .font(.jingleText(12, weight: .semibold))
                .tracking(2.4)
                .foregroundStyle(JingleTheme.orangeText)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(TimerPreset.all) { preset in
                    Button {
                        model.startPreset(preset)
                    } label: {
                        VStack(spacing: 2) {
                            Text(preset.shortTitle)
                                .font(.jingleTime(26))
                                .foregroundStyle(JingleTheme.text)
                            Text(preset.longTitle)
                                .font(.jingleText(12))
                                .foregroundStyle(JingleTheme.muted)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(JingleTheme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(JingleTheme.stroke, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(model.library.isFull)
                    .accessibilityLabel("Start a \(preset.longTitle) timer")
                }
            }
            Button(action: model.newCustom) {
                HStack(spacing: 8) {
                    Image(systemName: "slider.horizontal.3")
                    Text("Custom hours and minutes")
                }
                .font(.jingleText(16, weight: .semibold))
                .foregroundStyle(JingleTheme.onOrange)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(JingleTheme.orange, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(model.library.isFull)
            .accessibilityLabel("Custom timer")
        }
    }

    // MARK: list

    private var timerList: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("YOUR TIMERS")
                .font(.jingleText(12, weight: .semibold))
                .tracking(2.4)
                .foregroundStyle(JingleTheme.orangeText)
            if model.library.timers.isEmpty {
                Text("Tap 1h, 2h or any length above. Timers keep counting with Jingle closed and ring when they end.")
                    .font(.jingleText(15))
                    .foregroundStyle(JingleTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(model.library.sortedForDisplay()) { timer in
                    timerCard(timer)
                }
                if model.library.timers.contains(where: \.isFinished) {
                    Button("Clear finished", action: model.clearFinished)
                        .font(.jingleText(14, weight: .medium))
                        .foregroundStyle(JingleTheme.muted)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 2)
                }
            }
        }
    }

    private func timerCard(_ timer: JingleTimer) -> some View {
        let left = timer.remaining(at: model.now)
        return VStack(alignment: .leading, spacing: 12) {
            Button {
                model.edit(timer)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(timer.label)
                            .font(.jingleText(17, weight: .semibold))
                            .foregroundStyle(JingleTheme.text)
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "pencil")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(JingleTheme.faint)
                    }
                    Text(timer.isFinished ? "Done" : TimerText.clock(left))
                        .font(.system(size: 44, weight: .medium, design: .serif).monospacedDigit())
                        .foregroundStyle(timer.isFinished ? JingleTheme.orangeText : JingleTheme.text)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    Text(subtitle(for: timer))
                        .font(.jingleText(14))
                        .foregroundStyle(JingleTheme.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .opacity(timer.isPaused ? 0.75 : 1)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(accessibilityLabel(for: timer, left: left))
            .accessibilityHint("Edit name, length and sound")

            ProgressView(value: timer.isFinished ? 1 : timer.progress(at: model.now))
                .tint(JingleTheme.orange)
                .accessibilityHidden(true)

            HStack(spacing: 10) {
                if timer.isFinished {
                    actionButton("Restart", systemImage: "arrow.counterclockwise", prominent: true) {
                        model.restart(timer.id)
                    }
                    actionButton("Remove", systemImage: "trash", prominent: false) {
                        model.remove(timer.id)
                    }
                } else {
                    if timer.isRunning {
                        actionButton("Pause", systemImage: "pause.fill", prominent: true) {
                            model.pause(timer.id)
                        }
                    } else {
                        actionButton(timer.isReady ? "Start" : "Resume", systemImage: "play.fill", prominent: true) {
                            model.resume(timer.id)
                        }
                    }
                    actionButton("Cancel", systemImage: "xmark", prominent: false) {
                        confirmRemove = timer
                    }
                }
            }
        }
        .padding(16)
        .background(JingleTheme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(timer.isRunning ? JingleTheme.orange.opacity(0.35) : JingleTheme.stroke, lineWidth: 1)
        )
    }

    private func actionButton(_ title: String, systemImage: String, prominent: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                Text(title)
            }
            .font(.jingleText(15, weight: .semibold))
            .foregroundStyle(prominent ? JingleTheme.onOrange : JingleTheme.text)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(prominent ? JingleTheme.orange : Color.white.opacity(0.08), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func subtitle(for timer: JingleTimer) -> String {
        let length = TimerText.long(seconds: timer.totalSeconds)
        switch timer.status {
        case .running:
            let end = timer.endDate ?? model.now
            return "\(TimerText.endsSummary(end, now: model.now)) · \(length) · \(timer.tone.displayName)"
        case .paused:
            return timer.isReady ? "Ready · \(length)" : "Paused · \(length)"
        case .finished:
            return "\(length) finished"
        }
    }

    private func accessibilityLabel(for timer: JingleTimer, left: TimeInterval) -> String {
        switch timer.status {
        case .running: return "\(timer.label), \(TimerText.long(seconds: Int(ceil(left)))) left"
        case .paused: return "\(timer.label), paused, \(TimerText.long(seconds: Int(ceil(left)))) left"
        case .finished: return "\(timer.label), done"
        }
    }

    private var footnotes: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Timers keep counting with Jingle closed. When one ends, the iPhone rings it with the tone you chose, and nudges you twice more if you miss it.")
            Text("Try: \u{201C}Hey Siri, start a 2 hour timer in Jingle.\u{201D}")
            Text("Designed by Matthew Finley. Timers stay on this iPhone.")
        }
        .font(.jingleText(13))
        .foregroundStyle(JingleTheme.faint)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 4)
    }
}

struct TimerEditorView: View {
    @EnvironmentObject private var model: TimerController
    @Environment(\.dismiss) private var dismiss
    @State private var draft: TimerDraft

    init(draft: TimerDraft) {
        _draft = State(initialValue: draft)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                JingleTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        lengthPicker
                        presetChips
                        labelField
                        toneSection
                    }
                    .padding(20)
                }
            }
            .navigationTitle(draft.isNew ? "Custom Timer" : "Edit Timer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(JingleTheme.background, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        model.stopPreview()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(draft.isNew ? "Start" : "Save") {
                        model.save(draft)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(!draft.isValid)
                }
            }
        }
        .preferredColorScheme(.dark)
        .onDisappear { model.stopPreview() }
    }

    private var lengthPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("LENGTH")
                .font(.jingleText(12, weight: .semibold))
                .tracking(1.6)
                .foregroundStyle(JingleTheme.muted)
            HStack(spacing: 0) {
                Picker("Hours", selection: $draft.hours) {
                    ForEach(0...99, id: \.self) { hour in
                        Text("\(hour) hr").tag(hour)
                    }
                }
                .pickerStyle(.wheel)
                .accessibilityLabel("Hours")
                Picker("Minutes", selection: $draft.minutes) {
                    ForEach(0...59, id: \.self) { minute in
                        Text("\(minute) min").tag(minute)
                    }
                }
                .pickerStyle(.wheel)
                .accessibilityLabel("Minutes")
            }
            .frame(height: 150)
            .colorScheme(.dark)
            Text(draft.isValid ? TimerText.long(seconds: draft.totalSeconds) : "Pick at least 1 minute.")
                .font(.jingleText(14, weight: .medium))
                .foregroundStyle(draft.isValid ? JingleTheme.orangeText : JingleTheme.muted)
                .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    private var presetChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(TimerPreset.all) { preset in
                    let on = draft.totalSeconds == preset.seconds
                    Button {
                        draft.hours = preset.seconds / 3600
                        draft.minutes = (preset.seconds % 3600) / 60
                    } label: {
                        Text(preset.shortTitle)
                            .font(.jingleText(14, weight: .semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .foregroundStyle(on ? JingleTheme.onOrange : JingleTheme.text)
                            .background(on ? JingleTheme.orange : JingleTheme.card, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(preset.longTitle)
                }
            }
        }
    }

    private var labelField: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("NAME")
                .font(.jingleText(12, weight: .semibold))
                .tracking(1.6)
                .foregroundStyle(JingleTheme.muted)
            TextField(draft.isValid ? TimerText.defaultLabel(seconds: draft.totalSeconds) : "Timer", text: $draft.label)
                .font(.jingleText(20, weight: .medium))
                .foregroundStyle(JingleTheme.text)
                .textInputAutocapitalization(.words)
                .submitLabel(.done)
        }
    }

    private var toneSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("ALERT SOUND")
                .font(.jingleText(12, weight: .semibold))
                .tracking(1.6)
                .foregroundStyle(JingleTheme.muted)
            ForEach(WakeTone.allCases, id: \.self) { tone in
                Button {
                    draft.tone = tone
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tone.displayName)
                                .font(.jingleText(17, weight: .semibold))
                                .foregroundStyle(JingleTheme.text)
                            Text(tone.detail)
                                .font(.jingleText(13))
                                .foregroundStyle(JingleTheme.muted)
                        }
                        Spacer()
                        if draft.tone == tone {
                            Image(systemName: "checkmark")
                                .foregroundStyle(JingleTheme.orangeText)
                        }
                    }
                    .padding(14)
                    .background(JingleTheme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(draft.tone == tone ? JingleTheme.orange.opacity(0.8) : JingleTheme.stroke, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
            Button {
                model.preview(tone: draft.tone)
            } label: {
                Text(model.previewingTone == draft.tone ? "Stop preview" : "Try this sound")
                    .font(.jingleText(16, weight: .semibold))
                    .foregroundStyle(JingleTheme.onOrange)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(JingleTheme.orange, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            Text("Editing the length starts the countdown over from the new length.")
                .font(.jingleText(13))
                .foregroundStyle(JingleTheme.faint)
        }
    }
}

/// Full-screen "time's up" while Jingle is open. Still, no flashing.
struct TimerRingingView: View {
    @EnvironmentObject private var model: TimerController

    var body: some View {
        ZStack {
            JingleTheme.background.ignoresSafeArea()
            VStack(spacing: 24) {
                Spacer()
                Image(systemName: "timer")
                    .font(.system(size: 54, weight: .regular))
                    .foregroundStyle(JingleTheme.orange)
                    .accessibilityHidden(true)
                Text(model.ringingTimer?.label ?? "Timer")
                    .font(.jingleText(20, weight: .medium))
                    .foregroundStyle(JingleTheme.muted)
                    .multilineTextAlignment(.center)
                Text("Time\u{2019}s up")
                    .font(.jingleTime(44))
                    .foregroundStyle(JingleTheme.text)
                if let timer = model.ringingTimer {
                    Text("\(TimerText.long(seconds: timer.totalSeconds)) finished")
                        .font(.jingleText(16))
                        .foregroundStyle(JingleTheme.muted)
                }
                Spacer()
                Button(action: model.stopRinging) {
                    Text("Stop")
                        .font(.jingleText(22, weight: .semibold))
                        .foregroundStyle(JingleTheme.onOrange)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                        .background(JingleTheme.orange, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Stop timer")
                if let id = model.ringingTimerID {
                    Button {
                        model.restart(id)
                    } label: {
                        Text("Start it again")
                            .font(.jingleText(17, weight: .semibold))
                            .foregroundStyle(JingleTheme.text)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(24)
        }
        .preferredColorScheme(.dark)
    }
}
