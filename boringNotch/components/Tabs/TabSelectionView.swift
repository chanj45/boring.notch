//
//  TabSelectionView.swift
//  boringNotch
//
//  Created by Hugo Persson on 2024-08-25.
//

import AppKit
import Defaults
import SwiftUI
import WebKit

struct TabModel: Identifiable {
    let id = UUID()
    let label: String
    let icon: String
    let view: NotchViews
}

private let tabletSafariUserAgent = "Mozilla/5.0 (iPad; CPU OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
private let safariDesktopUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_6) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"

struct TabSelectionView: View {
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @ObservedObject private var shelfState = ShelfStateViewModel.shared
    @ObservedObject private var telegramStore = TelegramWebViewStore.shared
    @ObservedObject private var whatsAppStore = WhatsAppWebViewStore.shared
    @ObservedObject private var slackStore = SlackWebViewStore.shared
    @Default(.showTelegramTab) private var showTelegramTab
    @Default(.showWhatsAppTab) private var showWhatsAppTab
    @Default(.showSlackTab) private var showSlackTab
    @Default(.showNotionCalendarTab) private var showNotionCalendarTab
    @Default(.showTodoistTab) private var showTodoistTab
    @Namespace var animation

    private var tabs: [TabModel] {
        var visibleTabs = [TabModel(label: "Home", icon: "house.fill", view: .home)]

        if Defaults[.boringShelf] && (!shelfState.isEmpty || coordinator.alwaysShowTabs) {
            visibleTabs.append(TabModel(label: "Shelf", icon: "tray.fill", view: .shelf))
        }

        if showTelegramTab {
            visibleTabs.append(TabModel(label: "Telegram", icon: "paperplane.fill", view: .telegram))
        }

        if showWhatsAppTab {
            visibleTabs.append(TabModel(label: "WhatsApp", icon: "message.fill", view: .whatsApp))
        }

        if showSlackTab {
            visibleTabs.append(TabModel(label: "Slack", icon: "number", view: .slack))
        }

        if showNotionCalendarTab {
            visibleTabs.append(TabModel(label: "Notion", icon: "calendar", view: .notionCalendar))
        }

        if showTodoistTab {
            visibleTabs.append(TabModel(label: "Todoist", icon: "checkmark.circle.fill", view: .todoist))
        }

        return visibleTabs
    }

    var body: some View {
        HStack(spacing: 4) {
            ForEach(tabs) { tab in
                    TabButton(
                        label: tab.label,
                        icon: tab.icon,
                        selected: coordinator.currentView == tab.view,
                        showsBadge: showsBadge(for: tab.view)
                    ) {
                        select(tab.view)
                    } onBadgeClick: {
                        openBadgeTarget(for: tab.view)
                    }
                    .frame(height: 26)
                    .foregroundStyle(tab.view == coordinator.currentView ? .white : .gray)
                    .background {
                        if tab.view == coordinator.currentView {
                            Capsule()
                                .fill(coordinator.currentView == tab.view ? Color(nsColor: .secondarySystemFill) : Color.clear)
                                .matchedGeometryEffect(id: "capsule", in: animation)
                        } else {
                            Capsule()
                                .fill(coordinator.currentView == tab.view ? Color(nsColor: .secondarySystemFill) : Color.clear)
                                .matchedGeometryEffect(id: "capsule", in: animation)
                                .hidden()
                        }
                }
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .clipShape(Capsule())
        .onAppear {
            validateCurrentView()
        }
        .onChange(of: showTelegramTab) { _, _ in
            validateCurrentView()
        }
        .onChange(of: showWhatsAppTab) { _, _ in
            validateCurrentView()
        }
        .onChange(of: showSlackTab) { _, _ in
            validateCurrentView()
        }
        .onChange(of: showNotionCalendarTab) { _, _ in
            validateCurrentView()
        }
        .onChange(of: showTodoistTab) { _, _ in
            validateCurrentView()
        }
        .onChange(of: shelfState.isEmpty) { _, _ in
            validateCurrentView()
        }
        .onChange(of: coordinator.alwaysShowTabs) { _, _ in
            validateCurrentView()
        }
    }

    private func validateCurrentView() {
        let allowedViews = Set(tabs.map(\.view))
        if !allowedViews.contains(coordinator.currentView) {
            coordinator.currentView = .home
        }
    }

    private func showsBadge(for view: NotchViews) -> Bool {
        switch view {
        case .telegram:
            return telegramStore.hasUnreadNotification
        case .whatsApp:
            return whatsAppStore.hasUnreadNotification
        case .slack:
            return slackStore.hasUnreadNotification
        default:
            return false
        }
    }

    private func select(_ view: NotchViews) {
        withAnimation(.smooth) {
            coordinator.currentView = view
        }
    }

    private func openBadgeTarget(for view: NotchViews) {
        select(view)

        switch view {
        case .telegram:
            telegramStore.openNotificationTarget()
        case .whatsApp:
            whatsAppStore.openNotificationTarget()
        case .slack:
            slackStore.openNotificationTarget()
        default:
            break
        }
    }
}

private enum MessagingUnreadDetector {
    enum App {
        case telegram
        case whatsApp
        case slack
    }

    static func hasUnreadTitle(_ title: String?) -> Bool {
        guard let title = title?.trimmingCharacters(in: .whitespacesAndNewlines),
              !title.isEmpty
        else {
            return false
        }

        if title.range(of: #"^\(\d+\)"#, options: .regularExpression) != nil {
            return true
        }

        if title.hasPrefix("*") || title.hasPrefix("•") {
            return true
        }

        return title.localizedCaseInsensitiveContains("unread")
    }

    static func detect(app: App, in webView: WKWebView, completion: @escaping @MainActor (Bool) -> Void) {
        let titleHasUnread = hasUnreadTitle(webView.title)
        webView.evaluateJavaScript(unreadProbeScript(for: app)) { result, _ in
            let domHasUnread = (result as? Bool) ?? false
            Task { @MainActor in
                completion(titleHasUnread || domHasUnread)
            }
        }
    }

    static func openFirstUnread(app: App, in webView: WKWebView) {
        webView.evaluateJavaScript(openFirstUnreadScript(for: app), completionHandler: nil)
    }

    static func installUnreadObserver(app: App, in webView: WKWebView) {
        webView.evaluateJavaScript(observerScript(for: app), completionHandler: nil)
    }

    private static func unreadProbeScript(for app: App) -> String {
        switch app {
        case .telegram:
            return """
            (() => {
                const visible = window.__notchVisible || ((element) => {
                    if (!element) return false;
                    const style = window.getComputedStyle(element);
                    const rect = element.getBoundingClientRect();
                    return style.display !== "none"
                        && style.visibility !== "hidden"
                        && Number(style.opacity || 1) > 0
                        && rect.width > 0
                        && rect.height > 0;
                });

                const selectors = [
                    "[aria-label*='unread' i]",
                    "[title*='unread' i]",
                    ".ChatList .ListItem.unread",
                    ".ListItem.unread",
                    ".badge.unread",
                    ".unread .badge",
                    ".Badge:not(:empty)"
                ];

                for (const selector of selectors) {
                    for (const element of document.querySelectorAll(selector)) {
                        if (!visible(element)) continue;
                        const text = (element.innerText || element.textContent || "").trim();
                        const label = [
                            element.getAttribute("aria-label"),
                            element.getAttribute("title"),
                            text,
                            element.className
                        ].filter(Boolean).join(" ").toLowerCase();

                        if (/unread/.test(label) || /^\\d+$/.test(text)) {
                            return true;
                        }
                    }
                }

                return false;
            })();
            """
        case .whatsApp:
            return """
            (() => {
                const visible = window.__notchVisible || ((element) => {
                    if (!element) return false;
                    const style = window.getComputedStyle(element);
                    const rect = element.getBoundingClientRect();
                    return style.display !== "none"
                        && style.visibility !== "hidden"
                        && Number(style.opacity || 1) > 0
                        && rect.width > 0
                        && rect.height > 0;
                });

                const selectors = [
                    "[aria-label*='unread' i]",
                    "[title*='unread' i]",
                    "[data-icon='unread-count']",
                    "span[aria-label*='unread' i]",
                    "div[role='gridcell'] span[aria-label]"
                ];

                for (const selector of selectors) {
                    for (const element of document.querySelectorAll(selector)) {
                        if (!visible(element)) continue;
                        const text = (element.innerText || element.textContent || "").trim();
                        const label = [
                            element.getAttribute("aria-label"),
                            element.getAttribute("title"),
                            text
                        ].filter(Boolean).join(" ").toLowerCase();

                        if (/unread/.test(label) || /^\\d+$/.test(text)) {
                            return true;
                        }
                    }
                }

                return false;
            })();
            """
        case .slack:
            return """
            (() => {
                const visible = window.__notchVisible || ((element) => {
                    if (!element) return false;
                    const style = window.getComputedStyle(element);
                    const rect = element.getBoundingClientRect();
                    return style.display !== "none"
                        && style.visibility !== "hidden"
                        && Number(style.opacity || 1) > 0
                        && rect.width > 0
                        && rect.height > 0;
                });

                const selectors = [
                    "[aria-label*='unread' i]",
                    "[data-qa*='unread']",
                    ".p-channel_sidebar__channel--unread",
                    ".p-channel_sidebar__badge",
                    ".c-unread_badge"
                ];

                for (const selector of selectors) {
                    for (const element of document.querySelectorAll(selector)) {
                        if (!visible(element)) continue;
                        const text = (element.innerText || element.textContent || "").trim();
                        const label = [
                            element.getAttribute("aria-label"),
                            element.getAttribute("data-qa"),
                            text,
                            element.className
                        ].filter(Boolean).join(" ").toLowerCase();

                        if (/unread/.test(label) || /^\\d+$/.test(text)) {
                            return true;
                        }
                    }
                }

                return false;
            })();
            """
        }
    }

    private static func openFirstUnreadScript(for app: App) -> String {
        let selectors: String
        switch app {
        case .telegram:
            selectors = "\"[aria-label*='unread' i]\", \"[title*='unread' i]\", \".ChatList .ListItem.unread\", \".ListItem.unread\", \".Badge:not(:empty)\""
        case .whatsApp:
            selectors = "\"[aria-label*='unread' i]\", \"[title*='unread' i]\", \"[data-icon='unread-count']\", \"span[aria-label*='unread' i]\""
        case .slack:
            selectors = "\"[aria-label*='unread' i]\", \"[data-qa*='unread']\", \".p-channel_sidebar__channel--unread\", \".p-channel_sidebar__badge\", \".c-unread_badge\""
        }

        return """
        (() => {
            const visible = (element) => {
                if (!element) return false;
                const style = window.getComputedStyle(element);
                const rect = element.getBoundingClientRect();
                return style.display !== "none"
                    && style.visibility !== "hidden"
                    && Number(style.opacity || 1) > 0
                    && rect.width > 0
                    && rect.height > 0;
            };

            const selectors = [\(selectors)];

            for (const selector of selectors) {
                for (const element of document.querySelectorAll(selector)) {
                    if (!visible(element)) continue;
                    const target = element.closest("a, button, [role='button'], [role='gridcell'], .ListItem, .chat-list-item, .p-channel_sidebar__channel") || element;
                    target.click();
                    return true;
                }
            }

            return false;
        })();
        """
    }

    private static func observerScript(for app: App) -> String {
        let probe = unreadProbeScript(for: app)
        return """
        (() => {
            if (window.__notchUnreadObserverInstalled) return;
            window.__notchUnreadObserverInstalled = true;
            window.__notchVisible = (element) => {
                if (!element) return false;
                const style = window.getComputedStyle(element);
                const rect = element.getBoundingClientRect();
                return style.display !== "none"
                    && style.visibility !== "hidden"
                    && Number(style.opacity || 1) > 0
                    && rect.width > 0
                    && rect.height > 0;
            };
            let pending = null;
            const publish = () => {
                clearTimeout(pending);
                pending = setTimeout(() => {
                    const hasUnread = \(probe)
                    window.webkit?.messageHandlers?.notchUnreadState?.postMessage(Boolean(hasUnread));
                }, 150);
            };
            new MutationObserver(publish).observe(document.body || document.documentElement, {
                childList: true,
                subtree: true,
                attributes: true,
                attributeFilter: ["class", "aria-label", "title", "data-qa"]
            });
            publish();
        })();
        """
    }
}

@MainActor
final class TelegramWebViewStore: NSObject, ObservableObject, WKNavigationDelegate, WKScriptMessageHandler {
    static let shared = TelegramWebViewStore()

    @Published private(set) var isLoading = false
    @Published private(set) var canGoBack = false
    @Published private(set) var canGoForward = false
    @Published private(set) var hasUnreadNotification = false

    let webView: WKWebView
    private let homeURL = URL(string: "https://web.telegram.org/a/")!
    private var titleObservation: NSKeyValueObservation?
    private var unreadRefreshTask: Task<Void, Never>?

    private override init() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true

        webView = TelegramInteractiveWebView(frame: .zero, configuration: configuration)
        super.init()

        webView.configuration.userContentController.add(self, name: "notchUnreadState")
        webView.navigationDelegate = self
        webView.allowsMagnification = true
        webView.setValue(false, forKey: "drawsBackground")
        observeTitleChanges()
        loadHomeIfNeeded()
    }

    func loadHomeIfNeeded() {
        if webView.url == nil {
            webView.load(URLRequest(url: homeURL))
        }
        scheduleUnreadRefresh()
    }

    func reload() {
        if webView.url == nil {
            loadHomeIfNeeded()
        } else {
            webView.reload()
        }
    }

    func goBack() {
        guard webView.canGoBack else { return }
        webView.goBack()
    }

    func goForward() {
        guard webView.canGoForward else { return }
        webView.goForward()
    }

    func openInBrowser() {
        NSWorkspace.shared.open(webView.url ?? homeURL)
    }

    func openInTelegram() {
        if let currentURL = webView.url,
           let deepLink = deepLinkURL(for: currentURL),
           NSWorkspace.shared.open(deepLink)
        {
            return
        }

        if let telegramAppURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "ru.keepcoder.Telegram") {
            let configuration = NSWorkspace.OpenConfiguration()
            NSWorkspace.shared.openApplication(at: telegramAppURL, configuration: configuration) { _, _ in }
            return
        }

        NSWorkspace.shared.open(homeURL)
    }

    func openNotificationTarget() {
        loadHomeIfNeeded()
        MessagingUnreadDetector.openFirstUnread(app: .telegram, in: webView)
        scheduleUnreadRefresh()
    }

    func refreshUnreadState() {
        loadHomeIfNeeded()
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation _: WKNavigation!) {
        isLoading = true
        updateNavigationState(for: webView)
    }

    func webView(_ webView: WKWebView, didFinish _: WKNavigation!) {
        isLoading = false
        updateNavigationState(for: webView)
        MessagingUnreadDetector.installUnreadObserver(app: .telegram, in: webView)
        scheduleUnreadRefresh()
    }

    func webView(_ webView: WKWebView, didFail _: WKNavigation!, withError _: Error) {
        isLoading = false
        updateNavigationState(for: webView)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation _: WKNavigation!, withError _: Error) {
        isLoading = false
        updateNavigationState(for: webView)
    }

    private func updateNavigationState(for webView: WKWebView) {
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
        updateUnreadState()
    }

    private func observeTitleChanges() {
        titleObservation = webView.observe(\.title, options: [.initial, .new]) { [weak self] _, _ in
            Task { @MainActor in
                self?.scheduleUnreadRefresh()
            }
        }
    }

    private func scheduleUnreadRefresh() {
        unreadRefreshTask?.cancel()
        unreadRefreshTask = Task { @MainActor in
            for delay in [0, 500, 1_500, 3_000] {
                if delay > 0 {
                    try? await Task.sleep(for: .milliseconds(delay))
                }
                guard !Task.isCancelled else { return }
                updateUnreadState()
            }
        }
    }

    private func updateUnreadState() {
        MessagingUnreadDetector.detect(app: .telegram, in: webView) { [weak self] hasUnread in
            self?.hasUnreadNotification = hasUnread
        }
    }

    nonisolated func userContentController(_: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "notchUnreadState" else { return }
        let hasUnread = (message.body as? Bool) ?? false
        Task { @MainActor in
            self.hasUnreadNotification = hasUnread
        }
    }

    private func deepLinkURL(for url: URL) -> URL? {
        let host = url.host?.lowercased() ?? ""

        if host == "t.me" || host == "telegram.me" {
            let pathComponents = url.pathComponents.filter { $0 != "/" }
            if let first = pathComponents.first, !first.isEmpty {
                return URL(string: "tg://resolve?domain=\(first)")
            }
        }

        if host == "web.telegram.org" {
            if let fragment = url.fragment?.trimmingCharacters(in: .whitespacesAndNewlines), !fragment.isEmpty {
                if fragment.hasPrefix("@") {
                    let username = String(fragment.dropFirst())
                    return URL(string: "tg://resolve?domain=\(username)")
                }

                if let atSignRange = fragment.range(of: "@") {
                    let username = String(fragment[atSignRange.upperBound...])
                    if !username.isEmpty {
                        return URL(string: "tg://resolve?domain=\(username)")
                    }
                }
            }
        }

        return nil
    }
}

@MainActor
final class WhatsAppWebViewStore: NSObject, ObservableObject, WKNavigationDelegate, WKScriptMessageHandler {
    static let shared = WhatsAppWebViewStore()

    @Published private(set) var isLoading = false
    @Published private(set) var canGoBack = false
    @Published private(set) var canGoForward = false
    @Published private(set) var hasUnreadNotification = false

    let webView: WKWebView
    private let homeURL = URL(string: "https://web.whatsapp.com/")!
    private var titleObservation: NSKeyValueObservation?
    private var unreadRefreshTask: Task<Void, Never>?

    private override init() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.defaultWebpagePreferences.preferredContentMode = .mobile

        webView = TelegramInteractiveWebView(frame: .zero, configuration: configuration)
        super.init()

        webView.configuration.userContentController.add(self, name: "notchUnreadState")
        webView.navigationDelegate = self
        webView.allowsMagnification = true
        webView.pageZoom = 0.9
        webView.customUserAgent = tabletSafariUserAgent
        webView.setValue(false, forKey: "drawsBackground")
        observeTitleChanges()
        loadHomeIfNeeded()
    }

    func loadHomeIfNeeded() {
        if webView.url == nil {
            webView.load(URLRequest(url: homeURL))
        }
        scheduleUnreadRefresh()
    }

    func reload() {
        if webView.url == nil {
            loadHomeIfNeeded()
        } else {
            webView.reload()
        }
    }

    func goBack() {
        guard webView.canGoBack else { return }
        webView.goBack()
    }

    func goForward() {
        guard webView.canGoForward else { return }
        webView.goForward()
    }

    func openInWhatsApp() {
        if let whatsAppURL = URL(string: "whatsapp://"),
           NSWorkspace.shared.open(whatsAppURL)
        {
            return
        }

        if let whatsAppAppURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "net.whatsapp.WhatsApp") {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            configuration.createsNewApplicationInstance = false
            NSWorkspace.shared.openApplication(at: whatsAppAppURL, configuration: configuration) { _, _ in }
            return
        }

        BrowserHandoff.focusChromeTab(matchingHosts: ["web.whatsapp.com"], fallbackURL: webView.url ?? homeURL)
    }

    func openNotificationTarget() {
        loadHomeIfNeeded()
        MessagingUnreadDetector.openFirstUnread(app: .whatsApp, in: webView)
        scheduleUnreadRefresh()
    }

    func refreshUnreadState() {
        loadHomeIfNeeded()
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation _: WKNavigation!) {
        isLoading = true
        updateNavigationState(for: webView)
    }

    func webView(_ webView: WKWebView, didFinish _: WKNavigation!) {
        isLoading = false
        updateNavigationState(for: webView)
        MessagingUnreadDetector.installUnreadObserver(app: .whatsApp, in: webView)
        scheduleUnreadRefresh()
    }

    func webView(_ webView: WKWebView, didFail _: WKNavigation!, withError _: Error) {
        isLoading = false
        updateNavigationState(for: webView)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation _: WKNavigation!, withError _: Error) {
        isLoading = false
        updateNavigationState(for: webView)
    }

    private func updateNavigationState(for webView: WKWebView) {
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
        updateUnreadState()
    }

    private func observeTitleChanges() {
        titleObservation = webView.observe(\.title, options: [.initial, .new]) { [weak self] _, _ in
            Task { @MainActor in
                self?.scheduleUnreadRefresh()
            }
        }
    }

    private func scheduleUnreadRefresh() {
        unreadRefreshTask?.cancel()
        unreadRefreshTask = Task { @MainActor in
            for delay in [0, 500, 1_500, 3_000] {
                if delay > 0 {
                    try? await Task.sleep(for: .milliseconds(delay))
                }
                guard !Task.isCancelled else { return }
                updateUnreadState()
            }
        }
    }

    private func updateUnreadState() {
        MessagingUnreadDetector.detect(app: .whatsApp, in: webView) { [weak self] hasUnread in
            self?.hasUnreadNotification = hasUnread
        }
    }

    nonisolated func userContentController(_: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "notchUnreadState" else { return }
        let hasUnread = (message.body as? Bool) ?? false
        Task { @MainActor in
            self.hasUnreadNotification = hasUnread
        }
    }
}

@MainActor
final class SlackWebViewStore: NSObject, ObservableObject, WKNavigationDelegate, WKScriptMessageHandler {
    static let shared = SlackWebViewStore()

    @Published private(set) var isLoading = false
    @Published private(set) var canGoBack = false
    @Published private(set) var canGoForward = false
    @Published private(set) var hasUnreadNotification = false

    let webView: WKWebView
    private let homeURL = URL(string: "https://app.slack.com/client")!
    private var titleObservation: NSKeyValueObservation?
    private var unreadRefreshTask: Task<Void, Never>?

    private override init() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.defaultWebpagePreferences.preferredContentMode = .desktop

        webView = TelegramInteractiveWebView(frame: .zero, configuration: configuration)
        super.init()

        webView.configuration.userContentController.add(self, name: "notchUnreadState")
        webView.navigationDelegate = self
        webView.allowsMagnification = true
        webView.customUserAgent = safariDesktopUserAgent
        webView.setValue(false, forKey: "drawsBackground")
        observeTitleChanges()
        loadHomeIfNeeded()
    }

    func loadHomeIfNeeded() {
        if webView.url == nil {
            webView.load(URLRequest(url: homeURL))
        }
        scheduleUnreadRefresh()
    }

    func reload() {
        if webView.url == nil {
            loadHomeIfNeeded()
        } else {
            webView.reload()
        }
    }

    func goBack() {
        guard webView.canGoBack else { return }
        webView.goBack()
    }

    func goForward() {
        guard webView.canGoForward else { return }
        webView.goForward()
    }

    func openInSlack() {
        if let slackAppURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.tinyspeck.slackmacgap") {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            configuration.createsNewApplicationInstance = false
            NSWorkspace.shared.openApplication(at: slackAppURL, configuration: configuration) { _, _ in }
            return
        }

        BrowserHandoff.focusChromeTab(matchingHosts: ["app.slack.com"], fallbackURL: webView.url ?? homeURL)
    }

    func openNotificationTarget() {
        loadHomeIfNeeded()
        MessagingUnreadDetector.openFirstUnread(app: .slack, in: webView)
        scheduleUnreadRefresh()
    }

    func refreshUnreadState() {
        loadHomeIfNeeded()
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation _: WKNavigation!) {
        isLoading = true
        updateNavigationState(for: webView)
    }

    func webView(_ webView: WKWebView, didFinish _: WKNavigation!) {
        isLoading = false
        updateNavigationState(for: webView)
        MessagingUnreadDetector.installUnreadObserver(app: .slack, in: webView)
        scheduleUnreadRefresh()
    }

    func webView(_ webView: WKWebView, didFail _: WKNavigation!, withError _: Error) {
        isLoading = false
        updateNavigationState(for: webView)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation _: WKNavigation!, withError _: Error) {
        isLoading = false
        updateNavigationState(for: webView)
    }

    private func updateNavigationState(for webView: WKWebView) {
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
        updateUnreadState()
    }

    private func observeTitleChanges() {
        titleObservation = webView.observe(\.title, options: [.initial, .new]) { [weak self] _, _ in
            Task { @MainActor in
                self?.scheduleUnreadRefresh()
            }
        }
    }

    private func scheduleUnreadRefresh() {
        unreadRefreshTask?.cancel()
        unreadRefreshTask = Task { @MainActor in
            for delay in [0, 500, 1_500, 3_000] {
                if delay > 0 {
                    try? await Task.sleep(for: .milliseconds(delay))
                }
                guard !Task.isCancelled else { return }
                updateUnreadState()
            }
        }
    }

    private func updateUnreadState() {
        MessagingUnreadDetector.detect(app: .slack, in: webView) { [weak self] hasUnread in
            self?.hasUnreadNotification = hasUnread
        }
    }

    nonisolated func userContentController(_: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "notchUnreadState" else { return }
        let hasUnread = (message.body as? Bool) ?? false
        Task { @MainActor in
            self.hasUnreadNotification = hasUnread
        }
    }
}

final class TelegramInteractiveWebView: WKWebView, WKUIDelegate {
    override init(frame: NSRect, configuration: WKWebViewConfiguration) {
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        super.init(frame: frame, configuration: configuration)
        uiDelegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func mouseDown(with event: NSEvent) {
        focusForInteraction()
        super.mouseDown(with: event)
    }

    override func rightMouseDown(with event: NSEvent) {
        focusForInteraction()
        super.rightMouseDown(with: event)
    }

    override func otherMouseDown(with event: NSEvent) {
        focusForInteraction()
        super.otherMouseDown(with: event)
    }

    private func focusForInteraction() {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(self)
    }

    func webView(
        _ webView: WKWebView,
        createWebViewWith _: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures _: WKWindowFeatures
    ) -> WKWebView? {
        if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
            let currentHost = webView.url?.host?.lowercased()
            let targetHost = url.host?.lowercased()

            if currentHost != nil, targetHost != nil, currentHost != targetHost {
                NSWorkspace.shared.open(url)
            } else {
                webView.load(URLRequest(url: url))
            }
        }
        return nil
    }
}

enum BrowserHandoff {
    static let chromeBundleIdentifier = "com.google.Chrome"

    @discardableResult
    static func focusChromeTab(matchingHosts: [String], fallbackURL: URL? = nil) -> Bool {
        let trimmedHosts = matchingHosts
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard !trimmedHosts.isEmpty else {
            if let fallbackURL {
                openInChrome(fallbackURL)
            }
            return false
        }

        let hostList = trimmedHosts
            .map { "\"\($0.replacingOccurrences(of: "\"", with: "\\\""))\"" }
            .joined(separator: ", ")

        let fallbackLiteral: String
        if let fallbackURL {
            fallbackLiteral = "\"\(fallbackURL.absoluteString.replacingOccurrences(of: "\"", with: "\\\""))\""
        } else {
            fallbackLiteral = "\"\""
        }

        let script = """
        set targetHosts to {\(hostList)}
        set fallbackURL to \(fallbackLiteral)
        tell application "Google Chrome"
            if it is not running then
                return "not-running"
            end if

            repeat with w from 1 to count of windows
                set tabCount to count of tabs of window w
                repeat with t from 1 to tabCount
                    set tabURL to URL of tab t of window w
                    repeat with targetHost in targetHosts
                        if tabURL contains (targetHost as text) then
                            set active tab index of window w to t
                            set index of window w to 1
                            activate
                            return "matched"
                        end if
                    end repeat
                end repeat
            end repeat
        end tell
        return "no-match"
        """

        guard let appleScript = NSAppleScript(source: script) else {
            if let fallbackURL {
                openInChrome(fallbackURL)
            }
            return false
        }

        var error: NSDictionary?
        let result = appleScript.executeAndReturnError(&error).stringValue ?? ""
        if result == "matched" {
            return true
        }

        if let fallbackURL {
            openInChrome(fallbackURL)
        }
        return false
    }

    static func openInChrome(_ url: URL) {
        guard let chromeURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: chromeBundleIdentifier) else {
            NSWorkspace.shared.open(url)
            return
        }

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        configuration.createsNewApplicationInstance = false
        NSWorkspace.shared.open([url], withApplicationAt: chromeURL, configuration: configuration) { _, _ in }
    }
}

@MainActor
final class NotionCalendarWebViewStore: NSObject, ObservableObject, WKNavigationDelegate {
    static let shared = NotionCalendarWebViewStore()

    @Published private(set) var isLoading = false
    @Published private(set) var canGoBack = false
    @Published private(set) var canGoForward = false
    @Published private(set) var zoomFactor = 1.0

    let webView: WKWebView
    private let dayViewURL = URL(string: "https://calendar.notion.so/day")!
    private let nativeBundleIdentifier = "com.cron.electron"
    private let minimumZoomFactor = 0.6
    private let maximumZoomFactor = 1.0
    private let zoomStep = 0.1

    private override init() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true

        webView = TelegramInteractiveWebView(frame: .zero, configuration: configuration)
        super.init()

        webView.navigationDelegate = self
        webView.allowsMagnification = true
        webView.pageZoom = zoomFactor
        webView.setValue(false, forKey: "drawsBackground")
        loadDayViewIfNeeded()
    }

    func loadDayViewIfNeeded() {
        guard webView.url == nil else { return }
        webView.load(URLRequest(url: dayViewURL))
    }

    func goBack() {
        guard webView.canGoBack else { return }
        webView.goBack()
    }

    func goForward() {
        guard webView.canGoForward else { return }
        webView.goForward()
    }

    func reloadDayView() {
        webView.load(URLRequest(url: dayViewURL))
    }

    func reload() {
        if webView.url == nil {
            loadDayViewIfNeeded()
        } else {
            webView.reload()
        }
    }

    func zoomOut() {
        setZoomFactor(zoomFactor - zoomStep)
    }

    func zoomIn() {
        setZoomFactor(zoomFactor + zoomStep)
    }

    func resetZoom() {
        setZoomFactor(0.8)
    }

    func openInChrome() {
        BrowserHandoff.focusChromeTab(
            matchingHosts: ["calendar.notion.so", "calendar.notion.com"],
            fallbackURL: webView.url ?? dayViewURL
        )
    }

    func openInNotionCalendar() {
        if let notionCalendarAppURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: nativeBundleIdentifier) {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            configuration.createsNewApplicationInstance = false
            NSWorkspace.shared.openApplication(at: notionCalendarAppURL, configuration: configuration) { _, _ in }
            return
        }

        openInChrome()
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation _: WKNavigation!) {
        isLoading = true
        updateNavigationState(for: webView)
    }

    func webView(_ webView: WKWebView, didFinish _: WKNavigation!) {
        isLoading = false
        applyZoom()
        updateNavigationState(for: webView)
    }

    func webView(_ webView: WKWebView, didFail _: WKNavigation!, withError _: Error) {
        isLoading = false
        updateNavigationState(for: webView)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation _: WKNavigation!, withError _: Error) {
        isLoading = false
        updateNavigationState(for: webView)
    }

    private func updateNavigationState(for webView: WKWebView) {
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
    }

    private func setZoomFactor(_ nextValue: Double) {
        zoomFactor = min(max(nextValue, minimumZoomFactor), maximumZoomFactor)
        applyZoom()
    }

    private func applyZoom() {
        webView.pageZoom = zoomFactor
    }
}

@MainActor
final class TodoistWebViewStore: NSObject, ObservableObject, WKNavigationDelegate {
    static let shared = TodoistWebViewStore()

    @Published private(set) var isLoading = false
    @Published private(set) var canGoBack = false
    @Published private(set) var canGoForward = false
    @Published private(set) var zoomFactor = 1.0

    let webView: WKWebView
    private let todayURL = URL(string: "https://app.todoist.com/app/today")!
    private let minimumZoomFactor = 0.6
    private let maximumZoomFactor = 1.0
    private let zoomStep = 0.1

    private override init() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true

        webView = TelegramInteractiveWebView(frame: .zero, configuration: configuration)
        super.init()

        webView.navigationDelegate = self
        webView.allowsMagnification = true
        webView.pageZoom = zoomFactor
        webView.setValue(false, forKey: "drawsBackground")
        loadTodayIfNeeded()
    }

    func loadTodayIfNeeded() {
        guard webView.url == nil else { return }
        webView.load(URLRequest(url: todayURL))
    }

    func goBack() {
        guard webView.canGoBack else { return }
        webView.goBack()
    }

    func goForward() {
        guard webView.canGoForward else { return }
        webView.goForward()
    }

    func reloadToday() {
        webView.load(URLRequest(url: todayURL))
    }

    func reload() {
        if webView.url == nil {
            loadTodayIfNeeded()
        } else {
            webView.reload()
        }
    }

    func zoomOut() {
        setZoomFactor(zoomFactor - zoomStep)
    }

    func zoomIn() {
        setZoomFactor(zoomFactor + zoomStep)
    }

    func openInBrowser() {
        NSWorkspace.shared.open(webView.url ?? todayURL)
    }

    func openInChrome() {
        BrowserHandoff.focusChromeTab(
            matchingHosts: ["app.todoist.com"],
            fallbackURL: webView.url ?? todayURL
        )
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation _: WKNavigation!) {
        isLoading = true
        updateNavigationState(for: webView)
    }

    func webView(_ webView: WKWebView, didFinish _: WKNavigation!) {
        isLoading = false
        applyZoom()
        updateNavigationState(for: webView)
    }

    func webView(_ webView: WKWebView, didFail _: WKNavigation!, withError _: Error) {
        isLoading = false
        updateNavigationState(for: webView)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation _: WKNavigation!, withError _: Error) {
        isLoading = false
        updateNavigationState(for: webView)
    }

    private func updateNavigationState(for webView: WKWebView) {
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
    }

    private func setZoomFactor(_ nextValue: Double) {
        zoomFactor = min(max(nextValue, minimumZoomFactor), maximumZoomFactor)
        applyZoom()
    }

    private func applyZoom() {
        webView.pageZoom = zoomFactor
    }
}

struct TelegramWebViewRepresentable: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context _: Context) -> TelegramTrackingContainerView {
        TelegramTrackingContainerView(webView: webView)
    }

    func updateNSView(_ nsView: TelegramTrackingContainerView, context _: Context) {
        nsView.setWebView(webView)
    }
}

struct WhatsAppWebViewRepresentable: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context _: Context) -> TelegramTrackingContainerView {
        TelegramTrackingContainerView(webView: webView)
    }

    func updateNSView(_ nsView: TelegramTrackingContainerView, context _: Context) {
        nsView.setWebView(webView)
    }
}

struct SlackWebViewRepresentable: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context _: Context) -> TelegramTrackingContainerView {
        TelegramTrackingContainerView(webView: webView)
    }

    func updateNSView(_ nsView: TelegramTrackingContainerView, context _: Context) {
        nsView.setWebView(webView)
    }
}

struct TodoistWebViewRepresentable: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context _: Context) -> TodoistTrackingContainerView {
        TodoistTrackingContainerView(webView: webView)
    }

    func updateNSView(_ nsView: TodoistTrackingContainerView, context _: Context) {
        nsView.setWebView(webView)
    }
}

struct NotionCalendarWebViewRepresentable: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context _: Context) -> NotionCalendarTrackingContainerView {
        NotionCalendarTrackingContainerView(webView: webView)
    }

    func updateNSView(_ nsView: NotionCalendarTrackingContainerView, context _: Context) {
        nsView.setWebView(webView)
    }
}

final class TelegramTrackingContainerView: NSView {
    private let coordinator = BoringViewCoordinator.shared
    private var trackingArea: NSTrackingArea?
    private weak var currentWebView: WKWebView?

    init(webView: WKWebView) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        setWebView(webView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setWebView(_ webView: WKWebView) {
        guard currentWebView !== webView else { return }

        currentWebView?.removeFromSuperview()
        currentWebView = webView
        addSubview(webView)
        webView.translatesAutoresizingMaskIntoConstraints = false

        NSLayoutConstraint.activate([
            webView.leadingAnchor.constraint(equalTo: leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: trailingAnchor),
            webView.topAnchor.constraint(equalTo: topAnchor),
            webView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()

        if let trackingArea {
            removeTrackingArea(trackingArea)
        }

        let trackingArea = NSTrackingArea(
            rect: bounds,
            options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(trackingArea)
        self.trackingArea = trackingArea
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        coordinator.setPointerOverEmbeddedWebContent(true)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        coordinator.setPointerOverEmbeddedWebContent(false)
    }
}

final class TodoistTrackingContainerView: NSView {
    private let coordinator = BoringViewCoordinator.shared
    private var trackingArea: NSTrackingArea?
    private weak var currentWebView: WKWebView?

    init(webView: WKWebView) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        setWebView(webView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var mouseDownCanMoveWindow: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    func setWebView(_ webView: WKWebView) {
        guard currentWebView !== webView else { return }

        currentWebView?.removeFromSuperview()
        currentWebView = webView
        addSubview(webView)
        webView.translatesAutoresizingMaskIntoConstraints = false

        NSLayoutConstraint.activate([
            webView.leadingAnchor.constraint(equalTo: leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: trailingAnchor),
            webView.topAnchor.constraint(equalTo: topAnchor),
            webView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let currentWebView else {
            return super.hitTest(point)
        }

        let pointInWebView = convert(point, to: currentWebView)
        if currentWebView.bounds.contains(pointInWebView) {
            return currentWebView.hitTest(pointInWebView) ?? currentWebView
        }

        return super.hitTest(point)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()

        if let trackingArea {
            removeTrackingArea(trackingArea)
        }

        let trackingArea = NSTrackingArea(
            rect: bounds,
            options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(trackingArea)
        self.trackingArea = trackingArea
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        coordinator.setPointerOverEmbeddedWebContent(true)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        coordinator.setPointerOverEmbeddedWebContent(false)
    }
}

final class NotionCalendarTrackingContainerView: NSView {
    private let coordinator = BoringViewCoordinator.shared
    private var trackingArea: NSTrackingArea?
    private weak var currentWebView: WKWebView?

    init(webView: WKWebView) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        setWebView(webView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setWebView(_ webView: WKWebView) {
        guard currentWebView !== webView else { return }

        currentWebView?.removeFromSuperview()
        currentWebView = webView
        addSubview(webView)
        webView.translatesAutoresizingMaskIntoConstraints = false

        NSLayoutConstraint.activate([
            webView.leadingAnchor.constraint(equalTo: leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: trailingAnchor),
            webView.topAnchor.constraint(equalTo: topAnchor),
            webView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()

        if let trackingArea {
            removeTrackingArea(trackingArea)
        }

        let trackingArea = NSTrackingArea(
            rect: bounds,
            options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(trackingArea)
        self.trackingArea = trackingArea
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        coordinator.setPointerOverEmbeddedWebContent(true)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        coordinator.setPointerOverEmbeddedWebContent(false)
    }
}

struct TelegramTabView: View {
    @ObservedObject private var store = TelegramWebViewStore.shared

    var body: some View {
        VStack(spacing: 6) {
            header
            TelegramWebViewRepresentable(webView: store.webView)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .overlay {
                    RoundedRectangle(cornerRadius: 18)
                        .strokeBorder(Color.white.opacity(0.08))
                }
        }
        .padding(.top, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear {
            store.loadHomeIfNeeded()
        }
        .onDisappear {
            BoringViewCoordinator.shared.setPointerOverEmbeddedWebContent(false)
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "paperplane.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(Color.white.opacity(0.08))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 1) {
                Text("Telegram")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                Text(store.isLoading ? "Loading…" : "Official Telegram Web")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.gray)
            }

            Spacer()

            Button(action: store.goBack) {
                Image(systemName: "chevron.backward")
            }
            .buttonStyle(.plain)
            .disabled(!store.canGoBack)
            .opacity(store.canGoBack ? 1 : 0.35)

            Button(action: store.goForward) {
                Image(systemName: "chevron.forward")
            }
            .buttonStyle(.plain)
            .disabled(!store.canGoForward)
            .opacity(store.canGoForward ? 1 : 0.35)

            Button(action: store.reload) {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.plain)

            Button(action: store.openInTelegram) {
                Image(systemName: "arrow.up.forward.square")
            }
            .buttonStyle(.plain)
            .help("Open in Telegram")
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(.white)
        .padding(.horizontal, 2)
    }
}

struct WhatsAppTabView: View {
    @ObservedObject private var store = WhatsAppWebViewStore.shared

    var body: some View {
        VStack(spacing: 6) {
            header
            WhatsAppWebViewRepresentable(webView: store.webView)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .overlay {
                    RoundedRectangle(cornerRadius: 18)
                        .strokeBorder(Color.white.opacity(0.08))
                }
        }
        .padding(.top, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear {
            store.loadHomeIfNeeded()
        }
        .onDisappear {
            BoringViewCoordinator.shared.setPointerOverEmbeddedWebContent(false)
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "message.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(Color.white.opacity(0.08))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 1) {
                Text("WhatsApp")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                Text(store.isLoading ? "Loading…" : "WhatsApp Web")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.gray)
            }

            Spacer()

            Button(action: store.goBack) {
                Image(systemName: "chevron.backward")
            }
            .buttonStyle(.plain)
            .disabled(!store.canGoBack)
            .opacity(store.canGoBack ? 1 : 0.35)

            Button(action: store.goForward) {
                Image(systemName: "chevron.forward")
            }
            .buttonStyle(.plain)
            .disabled(!store.canGoForward)
            .opacity(store.canGoForward ? 1 : 0.35)

            Button(action: store.reload) {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.plain)

            Button(action: store.openInWhatsApp) {
                Image(systemName: "arrow.up.forward.square")
            }
            .buttonStyle(.plain)
            .help("Open in WhatsApp")
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(.white)
        .padding(.horizontal, 2)
    }
}

struct SlackTabView: View {
    @ObservedObject private var store = SlackWebViewStore.shared

    var body: some View {
        VStack(spacing: 6) {
            header
            SlackWebViewRepresentable(webView: store.webView)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .overlay {
                    RoundedRectangle(cornerRadius: 18)
                        .strokeBorder(Color.white.opacity(0.08))
                }
        }
        .padding(.top, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear {
            store.loadHomeIfNeeded()
        }
        .onDisappear {
            BoringViewCoordinator.shared.setPointerOverEmbeddedWebContent(false)
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "number")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(Color.white.opacity(0.08))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 1) {
                Text("Slack")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                Text(store.isLoading ? "Loading…" : "Current Slack workspace")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.gray)
            }

            Spacer()

            Button(action: store.goBack) {
                Image(systemName: "chevron.backward")
            }
            .buttonStyle(.plain)
            .disabled(!store.canGoBack)
            .opacity(store.canGoBack ? 1 : 0.35)

            Button(action: store.goForward) {
                Image(systemName: "chevron.forward")
            }
            .buttonStyle(.plain)
            .disabled(!store.canGoForward)
            .opacity(store.canGoForward ? 1 : 0.35)

            Button(action: store.reload) {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.plain)

            Button(action: store.openInSlack) {
                Image(systemName: "arrow.up.forward.square")
            }
            .buttonStyle(.plain)
            .help("Open in Slack")
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(.white)
        .padding(.horizontal, 2)
    }
}

struct NotionCalendarTabView: View {
    @ObservedObject private var store = NotionCalendarWebViewStore.shared

    var body: some View {
        VStack(spacing: 6) {
            header
            NotionCalendarWebViewRepresentable(webView: store.webView)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .overlay {
                    RoundedRectangle(cornerRadius: 18)
                        .strokeBorder(Color.white.opacity(0.08))
                }
        }
        .padding(.top, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear {
            store.loadDayViewIfNeeded()
        }
        .onDisappear {
            BoringViewCoordinator.shared.setPointerOverEmbeddedWebContent(false)
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "calendar")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(Color.white.opacity(0.08))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 1) {
                Text("Notion Calendar")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                Text(store.isLoading ? "Loading day view…" : "Day view at \(Int(store.zoomFactor * 100))%")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.gray)
                    .lineLimit(1)
            }

            Spacer()

            Button(action: store.goBack) {
                Image(systemName: "chevron.backward")
            }
            .buttonStyle(.plain)
            .disabled(!store.canGoBack)
            .opacity(store.canGoBack ? 1 : 0.35)

            Button(action: store.goForward) {
                Image(systemName: "chevron.forward")
            }
            .buttonStyle(.plain)
            .disabled(!store.canGoForward)
            .opacity(store.canGoForward ? 1 : 0.35)

            Button(action: store.zoomOut) {
                Image(systemName: "minus.magnifyingglass")
            }
            .buttonStyle(.plain)
            .disabled(store.zoomFactor <= 0.6)
            .opacity(store.zoomFactor <= 0.6 ? 0.35 : 1)
            .help("Zoom out")

            Button(action: store.zoomIn) {
                Image(systemName: "plus.magnifyingglass")
            }
            .buttonStyle(.plain)
            .disabled(store.zoomFactor >= 1.0)
            .opacity(store.zoomFactor >= 1.0 ? 0.35 : 1)
            .help("Zoom in")

            Button(action: store.reloadDayView) {
                Image(systemName: "sun.max")
            }
            .buttonStyle(.plain)
            .help("Jump to Day View")

            Button(action: store.reload) {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.plain)

            Button(action: store.openInChrome) {
                Image(systemName: "globe")
            }
            .buttonStyle(.plain)
            .help("Open in Chrome")

            Button(action: store.openInNotionCalendar) {
                Image(systemName: "arrow.up.forward.square")
            }
            .buttonStyle(.plain)
            .help("Open native Notion Calendar")
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(.white)
        .padding(.horizontal, 2)
    }
}

struct TodoistTabView: View {
    @ObservedObject private var store = TodoistWebViewStore.shared

    var body: some View {
        VStack(spacing: 6) {
            header
            TodoistWebViewRepresentable(webView: store.webView)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .overlay {
                    RoundedRectangle(cornerRadius: 18)
                        .strokeBorder(Color.white.opacity(0.08))
                }
        }
        .padding(.top, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear {
            store.loadTodayIfNeeded()
        }
        .onDisappear {
            BoringViewCoordinator.shared.setPointerOverEmbeddedWebContent(false)
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(Color.white.opacity(0.08))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 1) {
                Text("Todoist")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                Text(store.isLoading ? "Loading today…" : "Today at \(Int(store.zoomFactor * 100))%")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.gray)
            }

            Spacer()

            Button(action: store.goBack) {
                Image(systemName: "chevron.backward")
            }
            .buttonStyle(.plain)
            .disabled(!store.canGoBack)
            .opacity(store.canGoBack ? 1 : 0.35)

            Button(action: store.goForward) {
                Image(systemName: "chevron.forward")
            }
            .buttonStyle(.plain)
            .disabled(!store.canGoForward)
            .opacity(store.canGoForward ? 1 : 0.35)

            Button(action: store.zoomOut) {
                Image(systemName: "minus.magnifyingglass")
            }
            .buttonStyle(.plain)
            .disabled(store.zoomFactor <= 0.6)
            .opacity(store.zoomFactor <= 0.6 ? 0.35 : 1)
            .help("Zoom out")

            Button(action: store.zoomIn) {
                Image(systemName: "plus.magnifyingglass")
            }
            .buttonStyle(.plain)
            .disabled(store.zoomFactor >= 1.0)
            .opacity(store.zoomFactor >= 1.0 ? 0.35 : 1)
            .help("Zoom in")

            Button(action: store.reloadToday) {
                Image(systemName: "sun.max")
            }
            .buttonStyle(.plain)
            .help("Jump to Today")

            Button(action: store.reload) {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.plain)

            Button(action: store.openInChrome) {
                Image(systemName: "arrow.up.forward.square")
            }
            .buttonStyle(.plain)
            .help("Open in Chrome")
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(.white)
        .padding(.horizontal, 2)
    }
}

#Preview {
    BoringHeader().environmentObject(BoringViewModel())
}
