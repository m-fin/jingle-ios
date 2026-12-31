import SwiftUI

@main
struct JingleApp: App {
    @StateObject private var model: AlarmController
    @StateObject private var timers = TimerController.shared

    init() {
        // The notification delegate has to exist before the first scene, or a
        // foreground delivery is dropped with no sound and no ringing screen.
        JingleNotificationDelegate.shared.install()
        let model = AlarmController.shared
        JingleNotificationDelegate.shared.controller = model
        _model = StateObject(wrappedValue: model)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(timers)
                .tint(JingleTheme.orange)
        }
    }
}
