import SwiftUI

struct PrivacyPolicyView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Effective 30 December 2026")
                        .font(.jingleText(13))
                        .foregroundStyle(JingleTheme.faint)
                    Text("Jingle is an alarm clock and timer. What you set stays on the iPhone running the app.")
                        .font(.jingleText(16))
                        .foregroundStyle(JingleTheme.muted)
                    heading("On this phone")
                    bodyText("Alarms, timers, and appearance stay on this iPhone. Jingle does not send that store to a server. The clock uses the time already on the device and does not request location.")
                    heading("Notifications and alarms")
                    bodyText("Alarms and timers can ring after the screen locks through AlarmKit on iOS 26, or through a local notification. Remote push is off. Jingle does not upload a push token.")
                    heading("What Jingle does not do")
                    bodyText("No account, no analytics, no advertising, and no sale of personal information. Wake tones are original audio included in the app.")
                    heading("Contact")
                    bodyText("Questions can go to github.com/m-fin/jingle-ios/issues or matthewfinley.org/privacy.")
                }
                .padding(20)
            }
            .background(JingleTheme.background.ignoresSafeArea())
            .navigationTitle("Privacy policy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(JingleTheme.background, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(.jingleText(18, weight: .semibold))
            .foregroundStyle(JingleTheme.text)
            .padding(.top, 6)
    }

    private func bodyText(_ text: String) -> some View {
        Text(text)
            .font(.jingleText(16))
            .foregroundStyle(JingleTheme.muted)
            .fixedSize(horizontal: false, vertical: true)
    }
}
