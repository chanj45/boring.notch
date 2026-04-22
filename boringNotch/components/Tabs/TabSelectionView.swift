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

struct TabSelectionView: View {
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @ObservedObject private var shelfState = ShelfStateViewModel.shared
    @Default(.showTelegramTab) private var showTelegramTab
    @Namespace var animation

    private var tabs: [TabModel] {
        var visibleTabs = [TabModel(label: "Home", icon: "house.fill", view: .home)]

        if Defaults[.boringShelf] && (!shelfState.isEmpty || coordinator.alwaysShowTabs) {
            visibleTabs.append(TabModel(label: "Shelf", icon: "tray.fill", view: .shelf))
        }

        if showTelegramTab {
            visibleTabs.append(TabModel(label: "Telegram", icon: "paperplane.fill", view: .telegram))
        }

        return visibleTabs
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs) { tab in
                    TabButton(label: tab.label, icon: tab.icon, selected: coordinator.currentView == tab.view) {
                        withAnimation(.smooth) {
                            coordinator.currentView = tab.view
                        }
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
        .clipShape(Capsule())
        .onAppear(perform: validateCurrentView)
        .onChange(of: showTelegramTab) { _, _ in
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
}

@MainActor
final class TelegramWebViewStore: NSObject, ObservableObject, WKNavigationDelegate {
    static let shared = TelegramWebViewStore()

    @Published private(set) var isLoading = false
    @Published private(set) var canGoBack = false
    @Published private(set) var canGoForward = false

    let webView: WKWebView
    private let homeURL = URL(string: "https://web.telegram.org/a/")!

    private override init() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true

        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()

        webView.navigationDelegate = self
        webView.allowsMagnification = true
        webView.setValue(false, forKey: "drawsBackground")
        loadHomeIfNeeded()
    }

    func loadHomeIfNeeded() {
        guard webView.url == nil else { return }
        webView.load(URLRequest(url: homeURL))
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

    func webView(_ webView: WKWebView, didStartProvisionalNavigation _: WKNavigation!) {
        isLoading = true
        updateNavigationState(for: webView)
    }

    func webView(_ webView: WKWebView, didFinish _: WKNavigation!) {
        isLoading = false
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
}

struct TelegramWebViewRepresentable: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context _: Context) -> WKWebView {
        webView
    }

    func updateNSView(_: WKWebView, context _: Context) {}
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

            Button(action: store.openInBrowser) {
                Image(systemName: "safari")
            }
            .buttonStyle(.plain)
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(.white)
        .padding(.horizontal, 2)
    }
}

#Preview {
    BoringHeader().environmentObject(BoringViewModel())
}
