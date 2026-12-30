import JingleCore
import SwiftUI

/// Alarms and Timers side by side.
struct RootView: View {
    @EnvironmentObject private var alarms: AlarmController
    @EnvironmentObject private var timers: TimerController
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $timers.selectedTab) {
            AlarmHomeView()
                .tabItem { Label("Alarms", systemImage: "alarm") }
                .tag(JingleTab.alarms)
            TimersView()
                .tabItem { Label("Timers", systemImage: "timer") }
                .tag(JingleTab.timers)
        }
        .toolbarBackground(JingleTheme.background, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
        .tint(JingleTheme.orange)
        .task {
            // `-JingleStartTab timers` opens the Timers tab at launch (used for screenshots and tests).
            if UserDefaults.standard.string(forKey: "JingleStartTab") == "timers" {
                timers.selectedTab = .timers
            }
            await timers.boot()
        }
        .onChange(of: scenePhase) { _, phase in
            Task { await timers.noteScenePhase(phase) }
        }
        .onOpenURL { url in
            if AlarmLink.opensTimers(url) {
                timers.selectedTab = .timers
                if TimerLink.parse(url) != nil {
                    Task { await timers.start(from: url) }
                }
                return
            }
            if AlarmLink.opensAlarms(url) {
                timers.selectedTab = .alarms
                if AlarmLink.parse(url) != nil {
                    _ = alarms.arm(from: url)
                }
            }
        }
        .fullScreenCover(isPresented: Binding(
            get: { timers.ringingTimerID != nil },
            set: { presented in
                if !presented { timers.stopRinging() }
            }
        )) {
            TimerRingingView()
        }
        .preferredColorScheme(.dark)
    }
}
