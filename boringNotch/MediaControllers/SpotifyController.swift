//
//  SpotifyController.swift
//  boringNotch
//
//  Created by Alexander on 2025-03-29.
//

import AppKit
import Combine
import CryptoKit
import Defaults
import Foundation
import Security
import SwiftUI

struct SpotifyConnectDevice: Codable, Equatable, Identifiable, Sendable {
    let deviceID: String?
    let isActive: Bool
    let isPrivateSession: Bool
    let isRestricted: Bool
    let name: String
    let type: String
    let volumePercent: Int?
    let supportsVolume: Bool

    enum CodingKeys: String, CodingKey {
        case deviceID = "id"
        case isActive = "is_active"
        case isPrivateSession = "is_private_session"
        case isRestricted = "is_restricted"
        case name
        case type
        case volumePercent = "volume_percent"
        case supportsVolume = "supports_volume"
    }

    var id: String {
        deviceID ?? "\(name)|\(type)|\(isPrivateSession)"
    }

    var isControllable: Bool {
        deviceID != nil && !isRestricted
    }

    var systemImageName: String {
        switch type.lowercased() {
        case "computer":
            return "desktopcomputer"
        case "smartphone":
            return "iphone"
        case "speaker":
            return "hifispeaker.fill"
        case "tv":
            return "tv.fill"
        case "avr", "audio dongle":
            return "hifispeaker.2.fill"
        case "castaudio":
            return "speaker.wave.2.fill"
        case "castvideo":
            return "airplayvideo"
        case "game_console":
            return "gamecontroller.fill"
        case "automobile":
            return "car.fill"
        default:
            return "airplayaudio"
        }
    }

    var detailText: String {
        if isPrivateSession {
            return "Private session"
        }
        if isRestricted {
            return "Unavailable for remote control"
        }
        return type.replacingOccurrences(of: "_", with: " ").capitalized
    }
}

enum SpotifyAuthorizationState: Equatable {
    case unconfigured
    case disconnected
    case waitingForCallback
    case authorizing
    case connected
    case failed(String)

    var isConnected: Bool {
        if case .connected = self {
            return true
        }
        return false
    }

    var isBusy: Bool {
        switch self {
        case .waitingForCallback, .authorizing:
            return true
        case .unconfigured, .disconnected, .connected, .failed:
            return false
        }
    }

    var statusLabel: String {
        switch self {
        case .unconfigured:
            return "Client ID required"
        case .disconnected:
            return "Not connected"
        case .waitingForCallback:
            return "Waiting for Spotify"
        case .authorizing:
            return "Authorizing"
        case .connected:
            return "Connected"
        case .failed(let message):
            return message
        }
    }
}

private struct SpotifyDevicesResponse: Decodable {
    let devices: [SpotifyConnectDevice]
}

private struct SpotifyTokenResponse: Decodable {
    let accessToken: String
    let tokenType: String
    let scope: String
    let expiresIn: Int
    let refreshToken: String?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case tokenType = "token_type"
        case scope
        case expiresIn = "expires_in"
        case refreshToken = "refresh_token"
    }
}

private struct SpotifyAPIErrorResponse: Decodable {
    let error: SpotifyAPIErrorPayload
}

private struct SpotifyAPIErrorPayload: Decodable {
    let status: Int?
    let message: String?
}

private struct SpotifyTokenSet: Codable, Sendable {
    let accessToken: String
    let refreshToken: String
    let expirationDate: Date
    let scope: String

    var isExpiredOrExpiringSoon: Bool {
        expirationDate <= Date().addingTimeInterval(60)
    }
}

enum SpotifyConnectError: LocalizedError {
    case missingClientID
    case notAuthenticated
    case invalidCallback
    case invalidAuthorizationState
    case failedToOpenAuthorizationPage
    case authorizationDenied(String)
    case invalidServerResponse
    case apiError(statusCode: Int, message: String?)
    case keychain(OSStatus)

    var errorDescription: String? {
        switch self {
        case .missingClientID:
            return "Add a Spotify Client ID before connecting."
        case .notAuthenticated:
            return "Connect Spotify before selecting an output device."
        case .invalidCallback:
            return "Spotify returned an invalid authorization callback."
        case .invalidAuthorizationState:
            return "Spotify returned an unexpected authorization state."
        case .failedToOpenAuthorizationPage:
            return "Unable to open Spotify authorization in your browser."
        case .authorizationDenied(let message):
            return message
        case .invalidServerResponse:
            return "Spotify returned an invalid response."
        case .apiError(let statusCode, let message):
            if statusCode == 403 {
                return message ?? "Spotify rejected playback control. Spotify Premium is usually required for device transfer."
            }
            return message ?? "Spotify request failed with status \(statusCode)."
        case .keychain:
            return "Unable to access secure token storage."
        }
    }
}

private final class SpotifyAPIClient {
    private let session: URLSession
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    init() {
        let configuration = URLSessionConfiguration.default
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 20
        session = URLSession(configuration: configuration)
    }

    func fetchDevices(accessToken: String) async throws -> [SpotifyConnectDevice] {
        var request = URLRequest(url: URL(string: "https://api.spotify.com/v1/me/player/devices")!)
        request.httpMethod = "GET"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await session.data(for: request)
        try validate(response: response, data: data)
        return try decoder.decode(SpotifyDevicesResponse.self, from: data).devices
    }

    func transferPlayback(
        accessToken: String,
        deviceID: String,
        shouldPlay: Bool
    ) async throws {
        struct RequestBody: Encodable {
            let deviceIDs: [String]
            let play: Bool

            enum CodingKeys: String, CodingKey {
                case deviceIDs = "device_ids"
                case play
            }
        }

        var request = URLRequest(url: URL(string: "https://api.spotify.com/v1/me/player")!)
        request.httpMethod = "PUT"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try encoder.encode(RequestBody(deviceIDs: [deviceID], play: shouldPlay))

        let (data, response) = try await session.data(for: request)
        try validate(response: response, data: data)
    }

    func exchangeAuthorizationCode(
        code: String,
        clientID: String,
        codeVerifier: String,
        redirectURI: String
    ) async throws -> SpotifyTokenSet {
        let form = [
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": redirectURI,
            "client_id": clientID,
            "code_verifier": codeVerifier
        ]

        let response: SpotifyTokenResponse = try await postTokenRequest(form: form)
        guard let refreshToken = response.refreshToken else {
            throw SpotifyConnectError.invalidServerResponse
        }

        return SpotifyTokenSet(
            accessToken: response.accessToken,
            refreshToken: refreshToken,
            expirationDate: Date().addingTimeInterval(TimeInterval(response.expiresIn)),
            scope: response.scope
        )
    }

    func refreshAccessToken(
        refreshToken: String,
        clientID: String,
        existingScope: String
    ) async throws -> SpotifyTokenSet {
        let form = [
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
            "client_id": clientID
        ]

        let response: SpotifyTokenResponse = try await postTokenRequest(form: form)

        return SpotifyTokenSet(
            accessToken: response.accessToken,
            refreshToken: response.refreshToken ?? refreshToken,
            expirationDate: Date().addingTimeInterval(TimeInterval(response.expiresIn)),
            scope: response.scope.isEmpty ? existingScope : response.scope
        )
    }

    private func postTokenRequest<T: Decodable>(form: [String: String]) async throws -> T {
        var request = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = form.percentEncodedFormData()

        let (data, response) = try await session.data(for: request)
        try validate(response: response, data: data)
        return try decoder.decode(T.self, from: data)
    }

    private func validate(response: URLResponse, data: Data) throws {
        guard let httpResponse = response as? HTTPURLResponse else {
            throw SpotifyConnectError.invalidServerResponse
        }

        switch httpResponse.statusCode {
        case 200..<300:
            return
        default:
            let message = try? decoder.decode(SpotifyAPIErrorResponse.self, from: data).error.message
            throw SpotifyConnectError.apiError(
                statusCode: httpResponse.statusCode,
                message: message
            )
        }
    }
}

private enum SpotifyTokenKeychain {
    private static let service = "dev.boringnotch.spotify-connect"
    private static let account = "default"
    private static let decoder = JSONDecoder()
    private static let encoder = JSONEncoder()

    static func loadToken() throws -> SpotifyTokenSet? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)

        switch status {
        case errSecSuccess:
            guard let data = item as? Data else {
                return nil
            }
            return try decoder.decode(SpotifyTokenSet.self, from: data)
        case errSecItemNotFound:
            return nil
        default:
            throw SpotifyConnectError.keychain(status)
        }
    }

    static func saveToken(_ tokenSet: SpotifyTokenSet) throws {
        let data = try encoder.encode(tokenSet)
        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data
        ]

        SecItemDelete(attributes as CFDictionary)
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw SpotifyConnectError.keychain(status)
        }
    }

    static func deleteToken() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

@MainActor
final class SpotifyAuthManager: ObservableObject {
    static let shared = SpotifyAuthManager()

    static let callbackScheme = "boringnotch"
    static let callbackHost = "spotify-auth"
    static let redirectURI = "\(callbackScheme)://\(callbackHost)"
    static let requiredScopes = [
        "user-read-playback-state",
        "user-modify-playback-state"
    ]

    @Published private(set) var authorizationState: SpotifyAuthorizationState = .unconfigured

    private let apiClient = SpotifyAPIClient()
    private var tokenSet: SpotifyTokenSet?
    private var authorizationContinuation: CheckedContinuation<String, Error>?
    private var pendingAuthorizationState: String?

    private init() {
        tokenSet = try? SpotifyTokenKeychain.loadToken()
        refreshConfigurationState()
    }

    var clientID: String? {
        let stored = Defaults[.spotifyClientID].trimmingCharacters(in: .whitespacesAndNewlines)
        if !stored.isEmpty {
            return stored
        }

        let bundled = (Bundle.main.object(forInfoDictionaryKey: "SpotifyClientID") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let bundled, !bundled.isEmpty {
            return bundled
        }

        return nil
    }

    var isClientConfigured: Bool {
        clientID != nil
    }

    func refreshConfigurationState() {
        if clientID == nil {
            authorizationState = .unconfigured
        } else if tokenSet != nil {
            authorizationState = .connected
        } else if authorizationState.isBusy {
            return
        } else {
            authorizationState = .disconnected
        }
    }

    func connect() async {
        guard let clientID else {
            authorizationState = .unconfigured
            return
        }

        if authorizationState.isBusy {
            return
        }

        let codeVerifier = Self.randomURLSafeString(length: 96)
        let state = UUID().uuidString
        pendingAuthorizationState = state

        guard let authorizationURL = makeAuthorizationURL(
            clientID: clientID,
            codeVerifier: codeVerifier,
            state: state
        ) else {
            authorizationState = .failed("Unable to build the Spotify authorization URL.")
            pendingAuthorizationState = nil
            return
        }

        authorizationState = .waitingForCallback

        guard NSWorkspace.shared.open(authorizationURL) else {
            authorizationState = .failed(SpotifyConnectError.failedToOpenAuthorizationPage.localizedDescription)
            pendingAuthorizationState = nil
            return
        }

        do {
            let code = try await withCheckedThrowingContinuation { continuation in
                authorizationContinuation = continuation
            }
            authorizationState = .authorizing

            let tokens = try await apiClient.exchangeAuthorizationCode(
                code: code,
                clientID: clientID,
                codeVerifier: codeVerifier,
                redirectURI: Self.redirectURI
            )

            try SpotifyTokenKeychain.saveToken(tokens)
            tokenSet = tokens
            authorizationState = .connected
        } catch {
            if case SpotifyConnectError.invalidAuthorizationState = error {
                authorizationState = .failed(error.localizedDescription)
            } else if case SpotifyConnectError.authorizationDenied(let message) = error {
                authorizationState = .failed(message)
            } else {
                authorizationState = .failed(error.localizedDescription)
            }
        }

        pendingAuthorizationState = nil
        authorizationContinuation = nil
    }

    func disconnect() {
        authorizationContinuation = nil
        pendingAuthorizationState = nil
        tokenSet = nil
        SpotifyTokenKeychain.deleteToken()
        refreshConfigurationState()
    }

    func handleCallback(url: URL) {
        guard url.scheme?.lowercased() == Self.callbackScheme,
              url.host?.lowercased() == Self.callbackHost
        else {
            return
        }

        guard let continuation = authorizationContinuation else {
            return
        }

        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let items = Dictionary(uniqueKeysWithValues: (components?.queryItems ?? []).map { ($0.name, $0.value ?? "") })

        if let callbackState = items["state"],
           let pendingAuthorizationState,
           callbackState != pendingAuthorizationState {
            authorizationContinuation = nil
            continuation.resume(throwing: SpotifyConnectError.invalidAuthorizationState)
            return
        }

        if let error = items["error"], !error.isEmpty {
            authorizationContinuation = nil
            continuation.resume(throwing: SpotifyConnectError.authorizationDenied("Spotify authorization failed: \(error)."))
            return
        }

        guard let code = items["code"], !code.isEmpty else {
            authorizationContinuation = nil
            continuation.resume(throwing: SpotifyConnectError.invalidCallback)
            return
        }

        authorizationContinuation = nil
        continuation.resume(returning: code)
    }

    func validAccessToken() async throws -> String {
        guard clientID != nil else {
            authorizationState = .unconfigured
            throw SpotifyConnectError.missingClientID
        }

        if tokenSet == nil {
            tokenSet = try SpotifyTokenKeychain.loadToken()
        }

        guard var tokens = tokenSet else {
            authorizationState = .disconnected
            throw SpotifyConnectError.notAuthenticated
        }

        if !tokens.isExpiredOrExpiringSoon {
            if authorizationState != .connected {
                authorizationState = .connected
            }
            return tokens.accessToken
        }

        guard let clientID else {
            authorizationState = .unconfigured
            throw SpotifyConnectError.missingClientID
        }

        do {
            let refreshedTokens = try await apiClient.refreshAccessToken(
                refreshToken: tokens.refreshToken,
                clientID: clientID,
                existingScope: tokens.scope
            )
            try SpotifyTokenKeychain.saveToken(refreshedTokens)
            tokenSet = refreshedTokens
            tokens = refreshedTokens
            authorizationState = .connected
            return tokens.accessToken
        } catch {
            disconnect()
            throw error
        }
    }

    private func makeAuthorizationURL(
        clientID: String,
        codeVerifier: String,
        state: String
    ) -> URL? {
        var components = URLComponents(string: "https://accounts.spotify.com/authorize")
        components?.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: Self.redirectURI),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: codeVerifier.pkceChallenge),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "scope", value: Self.requiredScopes.joined(separator: " "))
        ]
        return components?.url
    }

    private static func randomURLSafeString(length: Int) -> String {
        let allowed = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        return String((0..<length).map { _ in allowed.randomElement() ?? "a" })
    }
}

private extension Dictionary where Key == String, Value == String {
    func percentEncodedFormData() -> Data? {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._* ")
        let pairs = self
            .sorted(by: { $0.key < $1.key })
            .compactMap { key, value -> String? in
                let encodedKey = key.addingPercentEncoding(withAllowedCharacters: allowed)?
                    .replacingOccurrences(of: " ", with: "+")
                let encodedValue = value.addingPercentEncoding(withAllowedCharacters: allowed)?
                    .replacingOccurrences(of: " ", with: "+")
                guard let encodedKey, let encodedValue else { return nil }
                return "\(encodedKey)=\(encodedValue)"
            }
            .joined(separator: "&")
        return pairs.data(using: .utf8)
    }
}

private extension String {
    var pkceChallenge: String {
        let digest = SHA256.hash(data: Data(utf8))
        return Data(digest).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

class SpotifyController: MediaControllerProtocol, @unchecked Sendable {
    func setFavorite(_ favorite: Bool) async {
        // Placeholder
    }

    // MARK: - Properties
    @Published private var playbackState: PlaybackState = PlaybackState(
        bundleIdentifier: "com.spotify.client"
    )
    @Published private var availableDevices: [SpotifyConnectDevice] = []
    @Published private var devicesLoading: Bool = false
    @Published private var deviceSelectionError: String?
    @Published private var transferringDeviceID: String?

    var playbackStatePublisher: AnyPublisher<PlaybackState, Never> {
        $playbackState.eraseToAnyPublisher()
    }

    var availableDevicesPublisher: AnyPublisher<[SpotifyConnectDevice], Never> {
        $availableDevices.eraseToAnyPublisher()
    }

    var devicesLoadingPublisher: AnyPublisher<Bool, Never> {
        $devicesLoading.eraseToAnyPublisher()
    }

    var deviceSelectionErrorPublisher: AnyPublisher<String?, Never> {
        $deviceSelectionError.eraseToAnyPublisher()
    }

    var transferringDeviceIDPublisher: AnyPublisher<String?, Never> {
        $transferringDeviceID.eraseToAnyPublisher()
    }

    var supportsVolumeControl: Bool {
        true
    }

    var supportsFavorite: Bool { false }

    private let apiClient = SpotifyAPIClient()
    private var notificationTask: Task<Void, Never>?

    // Constant for time between command and update
    private let commandUpdateDelay: Duration = .milliseconds(25)

    private var lastArtworkURL: String?
    private var artworkFetchTask: Task<Void, Never>?

    init() {
        setupPlaybackStateChangeObserver()
        Task {
            if isActive() {
                await updatePlaybackInfo()
            }

            let isConnected = await MainActor.run(resultType: Bool.self) {
                SpotifyAuthManager.shared.authorizationState.isConnected
            }

            if isConnected {
                await refreshAvailableDevices()
            }
        }
    }

    private func setupPlaybackStateChangeObserver() {
        notificationTask = Task { @Sendable [weak self] in
            let notifications = DistributedNotificationCenter.default().notifications(
                named: NSNotification.Name("com.spotify.client.PlaybackStateChanged")
            )

            for await _ in notifications {
                await self?.updatePlaybackInfo()
            }
        }
    }

    deinit {
        notificationTask?.cancel()
        artworkFetchTask?.cancel()
    }

    // MARK: - Protocol Implementation
    func play() async { await executeCommand("play") }
    func pause() async { await executeCommand("pause") }
    func togglePlay() async { await executeCommand("playpause") }
    func nextTrack() async { await executeCommand("next track") }
    func previousTrack() async {
        await executeAndRefresh("previous track")
    }

    func seek(to time: Double) async {
        await executeAndRefresh("set player position to \(time)")
    }

    func toggleShuffle() async {
        await executeAndRefresh("set shuffling to not shuffling")
    }

    func toggleRepeat() async {
        await executeAndRefresh("set repeating to not repeating")
    }

    func setVolume(_ level: Double) async {
        let clampedLevel = max(0.0, min(1.0, level))
        let volumePercentage = Int(clampedLevel * 100)
        await executeCommand("set sound volume to \(volumePercentage)")
        try? await Task.sleep(for: commandUpdateDelay)
        await updatePlaybackInfo()
    }

    func isActive() -> Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == playbackState.bundleIdentifier }
    }

    func updatePlaybackInfo() async {
        guard let descriptor = try? await fetchPlaybackInfoAsync() else { return }
        guard descriptor.numberOfItems >= 10 else { return }

        let isPlaying = descriptor.atIndex(1)?.booleanValue ?? false
        let currentTrack = descriptor.atIndex(2)?.stringValue ?? "Unknown"
        let currentTrackArtist = descriptor.atIndex(3)?.stringValue ?? "Unknown"
        let currentTrackAlbum = descriptor.atIndex(4)?.stringValue ?? "Unknown"
        let currentTime = descriptor.atIndex(5)?.doubleValue ?? 0
        let duration = (descriptor.atIndex(6)?.doubleValue ?? 0) / 1000
        let isShuffled = descriptor.atIndex(7)?.booleanValue ?? false
        let isRepeating = descriptor.atIndex(8)?.booleanValue ?? false
        let volumePercentage = descriptor.atIndex(9)?.int32Value ?? 50
        let artworkURL = descriptor.atIndex(10)?.stringValue ?? ""

        var state = PlaybackState(
            bundleIdentifier: "com.spotify.client",
            isPlaying: isPlaying,
            title: currentTrack,
            artist: currentTrackArtist,
            album: currentTrackAlbum,
            currentTime: currentTime,
            duration: duration,
            playbackRate: 1,
            isShuffled: isShuffled,
            repeatMode: isRepeating ? .all : .off,
            lastUpdated: Date(),
            artwork: nil,
            volume: Double(volumePercentage) / 100.0
        )

        if artworkURL == lastArtworkURL, let existingArtwork = self.playbackState.artwork {
            state.artwork = existingArtwork
        }

        playbackState = state

        if !artworkURL.isEmpty, let url = URL(string: artworkURL) {
            guard artworkURL != lastArtworkURL || state.artwork == nil else { return }
            artworkFetchTask?.cancel()

            let currentState = state

            artworkFetchTask = Task {
                do {
                    let data = try await ImageService.shared.fetchImageData(from: url)

                    await MainActor.run { [weak self] in
                        guard let self = self else { return }
                        var updatedState = currentState
                        updatedState.artwork = data
                        self.playbackState = updatedState
                        self.lastArtworkURL = artworkURL
                        self.artworkFetchTask = nil
                    }
                } catch {
                    await MainActor.run { [weak self] in
                        self?.artworkFetchTask = nil
                    }
                }
            }
        }
    }

    func refreshAvailableDevices() async {
        await MainActor.run {
            devicesLoading = true
            deviceSelectionError = nil
        }

        do {
            let token = try await SpotifyAuthManager.shared.validAccessToken()
            let devices = try await apiClient.fetchDevices(accessToken: token)

            await MainActor.run {
                availableDevices = devices.sorted { lhs, rhs in
                    if lhs.isActive != rhs.isActive {
                        return lhs.isActive && !rhs.isActive
                    }
                    return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
                }
                devicesLoading = false
            }
        } catch {
            await MainActor.run {
                availableDevices = []
                devicesLoading = false
                deviceSelectionError = error.localizedDescription
            }
        }
    }

    func transferPlayback(to device: SpotifyConnectDevice, shouldPlay: Bool) async {
        guard let deviceID = device.deviceID else {
            await MainActor.run {
                deviceSelectionError = "This Spotify output cannot be controlled remotely."
            }
            return
        }

        await MainActor.run {
            transferringDeviceID = deviceID
            deviceSelectionError = nil
        }

        do {
            let token = try await SpotifyAuthManager.shared.validAccessToken()
            try await apiClient.transferPlayback(
                accessToken: token,
                deviceID: deviceID,
                shouldPlay: shouldPlay
            )
            try? await Task.sleep(for: .milliseconds(250))
            await refreshAvailableDevices()
            await updatePlaybackInfo()
        } catch {
            await MainActor.run {
                deviceSelectionError = error.localizedDescription
            }
        }

        await MainActor.run {
            transferringDeviceID = nil
        }
    }

    // MARK: - Private Methods

    private func executeCommand(_ command: String) async {
        let script = "tell application \"Spotify\" to \(command)"
        try? await AppleScriptHelper.executeVoid(script)
    }

    private func executeAndRefresh(_ command: String) async {
        await executeCommand(command)
        try? await Task.sleep(for: commandUpdateDelay)
        await updatePlaybackInfo()
    }

    private func fetchPlaybackInfoAsync() async throws -> NSAppleEventDescriptor? {
        let script = """
        tell application "Spotify"
            set isRunning to true
            try
                set playerState to player state is playing
                set currentTrackName to name of current track
                set currentTrackArtist to artist of current track
                set currentTrackAlbum to album of current track
                set trackPosition to player position
                set trackDuration to duration of current track
                set shuffleState to shuffling
                set repeatState to repeating
                set currentVolume to sound volume
                set artworkURL to artwork url of current track
                return {playerState, currentTrackName, currentTrackArtist, currentTrackAlbum, trackPosition, trackDuration, shuffleState, repeatState, currentVolume, artworkURL}
            on error
                return {false, "Unknown", "Unknown", "Unknown", 0, 0, false, false, 50, ""}
            end try
        end tell
        """

        return try await AppleScriptHelper.execute(script)
    }
}
