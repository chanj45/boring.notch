//
//  MediaSettingsView.swift
//  boringNotch
//
//  Created by Richard Kunkli on 07/08/2024.
//

import Defaults
import SwiftUI

struct Media: View {
    @Default(.waitInterval) var waitInterval
    @Default(.mediaController) var mediaController
    @Default(.spotifyClientID) private var spotifyClientID
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @ObservedObject private var spotifyAuthManager = SpotifyAuthManager.shared
    @Default(.hideNotchOption) var hideNotchOption
    @Default(.enableSneakPeek) private var enableSneakPeek
    @Default(.sneakPeekStyles) var sneakPeekStyles

    @Default(.enableLyrics) var enableLyrics

    var body: some View {
        Form {
            Section {
                Picker("Music Source", selection: $mediaController) {
                    ForEach(availableMediaControllers) { controller in
                        Text(controller.localizedString).tag(controller)
                    }
                }
                .onChange(of: mediaController) { _, _ in
                    NotificationCenter.default.post(
                        name: Notification.Name.mediaControllerChanged,
                        object: nil
                    )
                }
            } header: {
                Text("Media Source")
            } footer: {
                if MusicManager.shared.isNowPlayingDeprecated {
                    HStack {
                        Text("YouTube Music requires this third-party app to be installed: ")
                            .foregroundStyle(.secondary)
                            .font(.caption)
                        Link(
                            "https://github.com/pear-devs/pear-desktop",
                            destination: URL(string: "https://github.com/pear-devs/pear-desktop")!
                        )
                        .font(.caption)
                        .foregroundColor(.blue)  // Ensures it's visibly a link
                    }
                } else {
                    Text(
                        "'Now Playing' was the only option on previous versions and works with all media apps."
                    )
                    .foregroundStyle(.secondary)
                    .font(.caption)
                }
            }

            if mediaController == .spotify {
                spotifyConnectSection
            }
            
            Section {
                Toggle(
                    "Show music live activity",
                    isOn: $coordinator.musicLiveActivityEnabled.animation()
                )
                Toggle("Show sneak peek on playback changes", isOn: $enableSneakPeek)
                Picker("Sneak Peek Style", selection: $sneakPeekStyles) {
                    ForEach(SneakPeekStyle.allCases) { style in
                        Text(style.localizedString).tag(style)
                    }
                }
                HStack {
                    Stepper(value: $waitInterval, in: 0...10, step: 1) {
                        HStack {
                            Text("Media inactivity timeout")
                            Spacer()
                            Text("\(Defaults[.waitInterval], specifier: "%.0f") seconds")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Picker(
                    selection: $hideNotchOption,
                    label:
                        HStack {
                            Text("Full screen behavior")
                            customBadge(text: "Beta")
                        }
                ) {
                    Text("Hide for all apps").tag(HideNotchOption.always)
                    Text("Hide for media app only").tag(
                        HideNotchOption.nowPlayingOnly)
                    Text("Never hide").tag(HideNotchOption.never)
                }
            } header: {
                Text("Media playback live activity")
            }
            
            Section {
                MusicSlotConfigurationView()
                Defaults.Toggle(key: .enableLyrics) {
                    HStack {
                        Text("Show lyrics below artist name")
                        customBadge(text: "Beta")
                    }
                }
            } header: {
                Text("Media controls")
            }  footer: {
                Text("Customize which controls appear in the music player. Volume expands when active.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accentColor(.effectiveAccent)
        .navigationTitle("Media")
        .onAppear {
            spotifyAuthManager.refreshConfigurationState()
        }
        .onChange(of: spotifyClientID) { _, _ in
            spotifyAuthManager.refreshConfigurationState()
        }
    }

    private var spotifyConnectSection: some View {
        Section {
            TextField("Spotify Client ID", text: $spotifyClientID)
                .textFieldStyle(.roundedBorder)

            HStack {
                Text("Status")
                Spacer()
                Text(spotifyAuthManager.authorizationState.statusLabel)
                    .foregroundStyle(statusColor(for: spotifyAuthManager.authorizationState))
            }

            HStack {
                if spotifyAuthManager.authorizationState.isConnected {
                    Button("Refresh Devices") {
                        MusicManager.shared.refreshSpotifyDevices()
                    }

                    Button("Disconnect") {
                        MusicManager.shared.disconnectSpotifyAudioOutputs()
                    }
                } else {
                    Button(spotifyAuthManager.authorizationState.isBusy ? "Connecting…" : "Connect Spotify") {
                        MusicManager.shared.connectSpotifyAudioOutputs()
                    }
                    .disabled(!spotifyAuthManager.isClientConfigured || spotifyAuthManager.authorizationState.isBusy)
                }
            }
        } header: {
            Text("Spotify Connect")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text("This powers the notch output picker for Spotify devices.")
                Text("Create a Spotify app, paste its Client ID here, and register the redirect URI `boringnotch://spotify-auth` in the Spotify developer dashboard.")
                Link(
                    "Open Spotify Developer Dashboard",
                    destination: URL(string: "https://developer.spotify.com/dashboard")!
                )
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    // Only show controller options that are available on this macOS version
    private var availableMediaControllers: [MediaControllerType] {
        if MusicManager.shared.isNowPlayingDeprecated {
            return MediaControllerType.allCases.filter { $0 != .nowPlaying }
        } else {
            return MediaControllerType.allCases
        }
    }

    private func statusColor(for state: SpotifyAuthorizationState) -> Color {
        switch state {
        case .connected:
            return .green
        case .failed:
            return .red
        case .waitingForCallback, .authorizing:
            return .orange
        case .unconfigured, .disconnected:
            return .secondary
        }
    }
}
