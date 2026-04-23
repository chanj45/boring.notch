import Defaults
import SwiftUI

struct TelegramSettings: View {
    @Default(.showTelegramTab) private var showTelegramTab

    var body: some View {
        Form {
            Section {
                Toggle("Show Telegram tab", isOn: $showTelegramTab)
            } header: {
                Text("Availability")
            }

            Section {
                LabeledContent("In-notch mode", value: "Embedded Telegram Web")
                LabeledContent("Pop-out behavior", value: "Best-effort native Telegram handoff")
                Text("The Telegram tab keeps its embedded scroll and hover behavior, and the pop-out button prefers the native Telegram app when it can resolve the current chat.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Behavior")
            }
        }
        .accentColor(.effectiveAccent)
        .navigationTitle("Telegram")
    }
}
