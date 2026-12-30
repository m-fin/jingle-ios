import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var showingPrivacy = false

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Jingle keeps alarms and timers on this iPhone. There is no account.")
                        .font(.jingleText(16))
                        .foregroundStyle(JingleTheme.muted)
                    Button {
                        showingPrivacy = true
                    } label: {
                        HStack {
                            Text("Privacy policy")
                                .font(.jingleText(17, weight: .semibold))
                                .foregroundStyle(JingleTheme.text)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .foregroundStyle(JingleTheme.faint)
                        }
                        .padding(16)
                        .background(JingleTheme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    Text("Version \(version)")
                        .font(.jingleText(14))
                        .foregroundStyle(JingleTheme.faint)
                    Text("Designed by Matthew Finley.")
                        .font(.jingleText(14))
                        .foregroundStyle(JingleTheme.faint)
                }
                .padding(20)
            }
            .background(JingleTheme.background.ignoresSafeArea())
            .navigationTitle("Settings")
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
        .sheet(isPresented: $showingPrivacy) {
            PrivacyPolicyView()
        }
    }
}
