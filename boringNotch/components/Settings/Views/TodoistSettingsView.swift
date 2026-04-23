import Defaults
import SwiftUI

struct TodoistSettings: View {
    @Default(.showTodoistTab) private var showTodoistTab

    var body: some View {
        Form {
            Section {
                Toggle("Show Todoist tab", isOn: $showTodoistTab)
            } header: {
                Text("Availability")
            }

            Section {
                LabeledContent("In-notch mode", value: "Embedded Todoist web app")
                LabeledContent("Pop-out behavior", value: "Focus matching Chrome tab first")
                Text("The Todoist pop-out button tries to bring an existing Todoist tab in Chrome to the front before opening a new one.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Behavior")
            }
        }
        .accentColor(.effectiveAccent)
        .navigationTitle("Todoist")
    }
}
