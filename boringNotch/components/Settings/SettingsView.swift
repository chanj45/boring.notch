//
//  SettingsView.swift
//  boringNotch
//
//  Created by Richard Kunkli on 07/08/2024.
//

import AppKit
import Defaults
import Sparkle
import SwiftUI
import SwiftUIIntrospect

struct SettingsView: View {
    @State private var selectedTab = "General"
    @State private var accentColorUpdateTrigger = UUID()

    let updaterController: SPUStandardUpdaterController?

    init(updaterController: SPUStandardUpdaterController? = nil) {
        self.updaterController = updaterController
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $selectedTab) {
                NavigationLink(value: "General") {
                    Label("General", systemImage: "gear")
                }
                NavigationLink(value: "Appearance") {
                    Label("Appearance", systemImage: "eye")
                }
                NavigationLink(value: "Telegram") {
                    Label("Telegram", systemImage: "paperplane.fill")
                }
                NavigationLink(value: "WhatsApp") {
                    Label("WhatsApp", systemImage: "message.fill")
                }
                NavigationLink(value: "Slack") {
                    Label("Slack", systemImage: "number")
                }
                NavigationLink(value: "Notion") {
                    Label("Notion", systemImage: "calendar")
                }
                NavigationLink(value: "Todoist") {
                    Label("Todoist", systemImage: "checkmark.circle.fill")
                }
                NavigationLink(value: "Media") {
                    Label("Media", systemImage: "play.laptopcomputer")
                }
                NavigationLink(value: "Calendar") {
                    Label("Calendar", systemImage: "calendar")
                }
                NavigationLink(value: "OSD") {
                    Label("OSD", systemImage: "dial.medium.fill")
                }
                NavigationLink(value: "Battery") {
                    Label("Battery", systemImage: "battery.100.bolt")
                }
                NavigationLink(value: "Shelf") {
                    Label("Shelf", systemImage: "books.vertical")
                }
                NavigationLink(value: "Mirror") {
                    Label("Mirror", systemImage: "camera")
                }
                NavigationLink(value: "Shortcuts") {
                    Label("Shortcuts", systemImage: "keyboard")
                }
                NavigationLink(value: "Advanced") {
                    Label("Advanced", systemImage: "gearshape.2")
                }
                NavigationLink(value: "About") {
                    Label("About", systemImage: "info.circle")
                }
            }
            .listStyle(SidebarListStyle())
            .tint(.effectiveAccent)
            .toolbar(removing: .sidebarToggle)
            .navigationSplitViewColumnWidth(200)
        } detail: {
            Group {
                switch selectedTab {
                case "General":
                    GeneralSettings()
                case "Appearance":
                    Appearance()
                case "Telegram":
                    TelegramSettings()
                case "WhatsApp":
                    WhatsAppSettings()
                case "Slack":
                    SlackSettings()
                case "Notion":
                    NotionTabSettings()
                case "Todoist":
                    TodoistSettings()
                case "Media":
                    Media()
                case "Calendar":
                    CalendarSettings()
                case "OSD":
                    OSDSettings()
                case "Battery":
                    Charge()
                case "Shelf":
                    Shelf()
                case "Mirror":
                    MirrorSettings()
                case "Shortcuts":
                    Shortcuts()
                case "Advanced":
                    Advanced()
                case "About":
                    if let controller = updaterController {
                        About(updaterController: controller)
                    } else {
                        // Fallback with a default controller
                        About(
                            updaterController: SPUStandardUpdaterController(
                                startingUpdater: false, updaterDelegate: nil,
                                userDriverDelegate: nil))
                    }
                default:
                    GeneralSettings()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationSplitViewStyle(.balanced)
        .toolbar(removing: .sidebarToggle)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("")
                    .frame(width: 0, height: 0)
                    .accessibilityHidden(true)
            }
        }
        .formStyle(.grouped)
        .frame(width: 700)
        .background(Color(NSColor.windowBackgroundColor))
        .tint(.effectiveAccent)
        .id(accentColorUpdateTrigger)
        .onReceive(NotificationCenter.default.publisher(for: .accentColorChanged)) { _ in
            accentColorUpdateTrigger = UUID()
        }
    }
}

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

struct WhatsAppSettings: View {
    @Default(.showWhatsAppTab) private var showWhatsAppTab

    var body: some View {
        Form {
            Section {
                Toggle("Show WhatsApp tab", isOn: $showWhatsAppTab)
            } header: {
                Text("Availability")
            }

            Section {
                LabeledContent("In-notch mode", value: "Embedded WhatsApp Web")
                LabeledContent("Pop-out behavior", value: "Native WhatsApp first, then Chrome")
                Text("The WhatsApp tab uses its embedded web session for unread badges and opens the first unread thread when the badge is clicked.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Behavior")
            }
        }
        .accentColor(.effectiveAccent)
        .navigationTitle("WhatsApp")
    }
}

struct SlackSettings: View {
    @Default(.showSlackTab) private var showSlackTab

    var body: some View {
        Form {
            Section {
                Toggle("Show Slack tab", isOn: $showSlackTab)
            } header: {
                Text("Availability")
            }

            Section {
                LabeledContent("In-notch mode", value: "Embedded Slack web app")
                LabeledContent("Pop-out behavior", value: "Native Slack first, then Chrome")
                Text("The Slack tab keeps the current workspace and channel in its web session. Badge clicks open the first unread Slack target found in the sidebar.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Behavior")
            }
        }
        .accentColor(.effectiveAccent)
        .navigationTitle("Slack")
    }
}

struct NotionTabSettings: View {
    @Default(.showNotionCalendarTab) private var showNotionCalendarTab

    var body: some View {
        Form {
            Section {
                Toggle("Show Notion Calendar tab", isOn: $showNotionCalendarTab)
            } header: {
                Text("Availability")
            }

            Section {
                LabeledContent("In-notch mode", value: "Embedded Notion Calendar web app")
                LabeledContent("Sign-in path", value: "Use the embedded view or hand off to Chrome")
                LabeledContent("Native handoff", value: "Open the installed Notion Calendar app")
                Text("The Notion tab no longer uses live screen capture. If your SSO provider blocks embedded browser login, use the Chrome or native-app handoff from the tab header.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Behavior")
            }
        }
        .accentColor(.effectiveAccent)
        .navigationTitle("Notion")
    }
}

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
