import SwiftUI
import WidgetKit

@main
struct JingleWidgetsBundle: WidgetBundle {
    var body: some Widget {
        NextAlarmWidget()
        JingleAlarmLiveActivity()
        JingleTimersWidget()
        JingleTimerLiveActivity()
    }
}
