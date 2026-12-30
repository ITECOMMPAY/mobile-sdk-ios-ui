//
//  ACSView.swift
//  mobileSDK.UI
//
//  Created by Ivan Krapivtsev on 15.08.2022.
//

import SwiftUI
import UIKit
import WebKit

enum WebViewTask: Equatable {
    case request(URLRequest)
    case loadHTMLString(html: String, baseURL: URL)
}

struct WebView: UIViewRepresentable, Equatable {
    static func == (lhs: WebView, rhs: WebView) -> Bool {
        lhs.task == rhs.task && lhs.isThreeDSecure == rhs.isThreeDSecure && lhs.allowedOriginURL == rhs.allowedOriginURL
    }

    // MARK: - Properties

    let task: WebViewTask
    let didFinish: (_ url: String?) -> Void
    var allowedOriginURL: String? = nil
    var onApsResult: ((ApsPageResult) -> Void)? = nil
    var isThreeDSecure = false
    var onProcessTerminated: ((_ hasLiveWebView: Bool) -> Void)? = nil
    var onReturnFromBackground: (() -> Void)? = nil
    var onBankAppOpenFailure: ((BankAppSwitch.OpenFailure) -> Void)? = nil

    // MARK: - Functions

    func makeCoordinator() -> WebViewCoordinator {
        WebViewCoordinator(
            isThreeDSecure: isThreeDSecure,
            didFinish: didFinish,
            allowedOriginURL: allowedOriginURL,
            onApsResult: onApsResult
        )
    }

    func makeUIView(context: Context) -> UIView {
        let config = WKWebViewConfiguration()
        let controller = WKUserContentController()
        if !isThreeDSecure {
            controller.add(context.coordinator, name: "EcpMobileSDK")
            controller.addUserScript(
                WKUserScript(
                    source: forwardApsMessagesScript,
                    injectionTime: .atDocumentStart,
                    forMainFrameOnly: true
                )
            )
        }
        config.userContentController = controller

        let webView = WKWebView(frame: .zero, configuration: config)
        let coordinator = context.coordinator
        coordinator.primaryWebView = webView
        webView.navigationDelegate = coordinator
        guard isThreeDSecure else { return webView }

        let container = WebViewPopupContainer(webView: webView)
        coordinator.popupContainer = container
        webView.uiDelegate = coordinator
        return container
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.didFinish = didFinish
        context.coordinator.allowedOriginURL = allowedOriginURL
        context.coordinator.onApsResult = onApsResult
        context.coordinator.bankAppSwitch?.didFailToOpen = onBankAppOpenFailure ?? { _ in }
        context.coordinator.popupContainer?.onProcessTerminated = onProcessTerminated
        context.coordinator.popupContainer?.onReturnFromBackground = onReturnFromBackground
        context.coordinator.load(task)
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: WebViewCoordinator) {
        coordinator.onApsResult = nil
        coordinator.didFinish = { _ in }
        coordinator.bankAppSwitch?.reset()
        coordinator.popupContainer?.onProcessTerminated = nil
        coordinator.popupContainer?.onReturnFromBackground = nil
        coordinator.popupContainer?.closeAllPopups()
        coordinator.primaryWebView?.navigationDelegate = nil
        coordinator.primaryWebView?.uiDelegate = nil
        if !coordinator.isThreeDSecure {
            coordinator.primaryWebView?.configuration.userContentController.removeScriptMessageHandler(forName: "EcpMobileSDK")
            coordinator.primaryWebView?.configuration.userContentController.removeAllUserScripts()
        }
    }
}

final class WebViewCoordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    init(isThreeDSecure: Bool, didFinish: @escaping (String?) -> Void, allowedOriginURL: String? = nil,
         onApsResult: ((ApsPageResult) -> Void)? = nil, bankAppSwitch: BankAppSwitch? = nil) {
        self.isThreeDSecure = isThreeDSecure
        self.didFinish = didFinish
        self.allowedOriginURL = allowedOriginURL
        self.onApsResult = onApsResult
        // No bank routes are enabled until the ACS-to-app contract is confirmed.
        self.bankAppSwitch = isThreeDSecure ? (bankAppSwitch ?? BankAppSwitch(
            routes: [], opener: { url, options, completion in
                UIApplication.shared.open(url, options: options, completionHandler: completion)
            }, didFailToOpen: { _ in }
        )) : nil
    }

    weak var primaryWebView: WKWebView?
    weak var popupContainer: WebViewPopupContainer?
    let bankAppSwitch: BankAppSwitch?
    var didFinish: (_ url: String?) -> Void
    let isThreeDSecure: Bool
    var allowedOriginURL: String?
    var onApsResult: ((ApsPageResult) -> Void)?

    private var apsBridgeCompleted = false
    private var loadedTask: WebViewTask?
    private var apsRequestedURL: String?

    func load(_ task: WebViewTask) {
        guard let webView = primaryWebView else { return }
        if isThreeDSecure {
            guard loadedTask != task else { return }
            loadedTask = task
            bankAppSwitch?.reset()
            popupContainer?.closeAllPopups()
        } else {
            webView.loadHTMLString("", baseURL: nil)
        }
        switch task {
        case .request(let request):
            webView.load(request)
        case .loadHTMLString(let html, let baseURL):
            webView.loadHTMLString(html, baseURL: baseURL)
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if !isThreeDSecure && apsBridgeCompleted { return }
        didFinish(isThreeDSecure ? webView.url?.absoluteString : apsRequestedURL)
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: ((WKNavigationActionPolicy) -> Void)) {
        if isThreeDSecure {
            guard let bankAppSwitch else {
                decisionHandler(.cancel)
                return
            }
            switch bankAppSwitch.decision(for: navigationAction) {
            case .web:
                decisionHandler(.allow)
            case .cancel:
                decisionHandler(.cancel)
            case .open(let attempt):
                decisionHandler(.cancel)
                bankAppSwitch.open(attempt)
            }
            return
        }

        apsRequestedURL = navigationAction.request.url?.absoluteString
        decisionHandler(.allow)
        if navigationAction.navigationType == .linkActivated, let url = navigationAction.request.url {
            webView.load(URLRequest(url: url))
        }
    }

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        guard let popupContainer, let url = navigationAction.request.url else { return nil }
        if let bankAppSwitch {
            switch bankAppSwitch.decision(for: navigationAction) {
            case .web:
                break
            case .cancel:
                return nil
            case .open(let attempt):
                bankAppSwitch.open(attempt)
                return nil
            }
        }
        let scheme = url.scheme?.lowercased()
        let isSupportedWebPopup = scheme == "https" || scheme == "http" || url.absoluteString == "about:blank"
        guard isSupportedWebPopup else { return nil }

        let popup = WKWebView(frame: .zero, configuration: configuration)
        popup.navigationDelegate = self
        popup.uiDelegate = self
        popupContainer.showPopup(popup)
        return popup
    }

    func webViewDidClose(_ webView: WKWebView) {
        popupContainer?.closePopup(webView)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        popupContainer?.webContentProcessDidTerminate(in: webView)
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "EcpMobileSDK",
              !isThreeDSecure,
              !apsBridgeCompleted,
              message.webView?.window != nil else { return }
        let origin = message.frameInfo.securityOrigin
        guard acceptsApsSecurityOrigin(
            protocol: origin.protocol,
            host: origin.host,
            port: origin.port,
            paymentUrl: allowedOriginURL
        ),
        acceptsApsOrigin(url: message.webView?.url?.absoluteString, paymentUrl: allowedOriginURL),
        let result = parseApsPostMessage(message.body) else { return }
        apsBridgeCompleted = true
        onApsResult?(result)
    }
}

@MainActor
final class BankAppSwitch {
    struct Route: Hashable {
        let acsHost: String
        let destinationScheme: String
        let destinationHost: String
        let destinationPath: String
    }

    struct Attempt {
        let route: Route
        let url: URL

        var universalLinksOnly: Bool { route.destinationScheme == "https" }
    }

    struct OpenFailure: Identifiable {
        let id = UUID()
        let retry: () -> Void
    }

    enum Decision {
        case web
        case cancel
        case open(Attempt)
    }

    typealias Opener = (URL, [UIApplication.OpenExternalURLOptionsKey: Any], @escaping (Bool) -> Void) -> Void

    private let routes: [Route]
    private let opener: Opener
    var didFailToOpen: (OpenFailure) -> Void
    private var attempted = Set<Route>()
    private var failedAttempts: [Route: UUID] = [:]
    private var generation = UUID()
    private(set) var blockedBankNavigations = 0
    private(set) var blockedNonWebNavigations = 0

    init(routes: [Route], opener: @escaping Opener, didFailToOpen: @escaping (OpenFailure) -> Void) {
        self.routes = routes
        self.opener = opener
        self.didFailToOpen = didFailToOpen
    }

    func decision(for action: WKNavigationAction) -> Decision {
        guard let url = action.request.url,
              let destination = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = destination.scheme?.lowercased() else { return .cancel }

        let host = destination.host?.lowercased()
        let origin = action.sourceFrame.securityOrigin
        let isTopLevel = action.sourceFrame.isMainFrame && action.targetFrame?.isMainFrame != false
        let isTrustedSource = isTopLevel && origin.protocol == "https" && (origin.port == 0 || origin.port == 443)
        let isTrustedDestination = destination.user == nil
            && destination.password == nil
            && (destination.port == nil || (scheme == "https" && destination.port == 443))

        let matchingDestinations = routes.filter { $0.destinationScheme == scheme && $0.destinationHost == host }
        if !matchingDestinations.isEmpty {
            guard isTrustedSource, isTrustedDestination,
                  let route = matchingDestinations.first(where: {
                      $0.acsHost == origin.host.lowercased() && $0.destinationPath == destination.percentEncodedPath
                  }) else {
                blockedBankNavigations += 1
                return .cancel
            }
            return .open(Attempt(route: route, url: url))
        }

        // Ordinary web navigation is still owned by WebKit.
        switch scheme {
        case "http", "https", "about", "data", "blob":
            return .web
        default:
            blockedNonWebNavigations += 1
            return .cancel
        }
    }

    func reset() {
        attempted.removeAll()
        failedAttempts.removeAll()
        generation = UUID()
    }

    func open(_ attempt: Attempt) {
        guard attempted.insert(attempt.route).inserted else { return }
        let options: [UIApplication.OpenExternalURLOptionsKey: Any] =
            attempt.universalLinksOnly ? [.universalLinksOnly: true] : [:]
        let currentGeneration = generation
        opener(attempt.url, options) { [weak self] opened in
            guard let self, self.generation == currentGeneration else { return }
            guard !opened else { return }
            let failureID = UUID()
            self.failedAttempts[attempt.route] = failureID
            self.didFailToOpen(OpenFailure(retry: { [weak self] in
                guard let self, self.generation == currentGeneration,
                      self.failedAttempts[attempt.route] == failureID else { return }
                self.failedAttempts.removeValue(forKey: attempt.route)
                self.attempted.remove(attempt.route)
                self.open(attempt)
            }))
        }
    }
}

final class WebViewPopupContainer: UIStackView {
    var onProcessTerminated: ((_ hasLiveWebView: Bool) -> Void)?
    var onReturnFromBackground: (() -> Void)?

    private let primaryWebView: WKWebView
    private let webContent = UIView()
    private var popups: [WKWebView] = []
    private var primaryWebContentLost = false
    private var didEnterBackground = false
    private lazy var closeButton: UIButton = {
        var configuration = UIButton.Configuration.plain()
        configuration.title = L.button_close.string
        let button = UIButton(configuration: configuration)
        button.contentHorizontalAlignment = .trailing
        button.addTarget(self, action: #selector(closeVisiblePopup), for: .touchUpInside)
        return button
    }()

    init(webView: WKWebView) {
        primaryWebView = webView
        super.init(frame: .zero)

        axis = .vertical
        addArrangedSubview(closeButton)
        addArrangedSubview(webContent)
        let closeButtonHeight = closeButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        closeButtonHeight.priority = .defaultHigh
        closeButtonHeight.isActive = true
        closeButton.isHidden = true
        addWebView(webView)
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        let notifications = NotificationCenter.default
        notifications.removeObserver(self)
        didEnterBackground = false
        guard let window else { return }

        if let scene = window.windowScene {
            notifications.addObserver(
                self, selector: #selector(enterBackground),
                name: UIScene.didEnterBackgroundNotification, object: scene
            )
            notifications.addObserver(
                self, selector: #selector(becomeActive),
                name: UIScene.didActivateNotification, object: scene
            )
        } else {
            notifications.addObserver(
                self, selector: #selector(enterBackground),
                name: UIApplication.didEnterBackgroundNotification, object: UIApplication.shared
            )
            notifications.addObserver(
                self, selector: #selector(becomeActive),
                name: UIApplication.didBecomeActiveNotification, object: UIApplication.shared
            )
        }
    }

    @objc private func enterBackground(_ notification: Notification) {
        didEnterBackground = true
    }

    @objc private func becomeActive(_ notification: Notification) {
        guard didEnterBackground else { return }
        didEnterBackground = false
        onReturnFromBackground?()
    }

    func showPopup(_ popup: WKWebView) {
        visibleWebView.isHidden = true
        popups.append(popup)
        addWebView(popup)
        closeButton.isHidden = false
    }

    func closePopup(_ popup: WKWebView) {
        if removePopup(popup), primaryWebContentLost && popups.isEmpty {
            onProcessTerminated?(false)
        }
    }

    func closeAllPopups() {
        while let popup = popups.last {
            _ = removePopup(popup)
        }
    }

    func webContentProcessDidTerminate(in webView: WKWebView) {
        if webView === primaryWebView {
            guard !primaryWebContentLost else { return }
            primaryWebContentLost = true
        } else if !removePopup(webView) {
            return
        }
        onProcessTerminated?(!primaryWebContentLost || !popups.isEmpty)
    }

    private func removePopup(_ popup: WKWebView) -> Bool {
        guard let index = popups.firstIndex(where: { $0 === popup }) else { return false }
        popups.remove(at: index)
        popup.navigationDelegate = nil
        popup.uiDelegate = nil
        popup.removeFromSuperview()
        visibleWebView.isHidden = false
        closeButton.isHidden = popups.isEmpty
        return true
    }

    private var visibleWebView: WKWebView {
        popups.last ?? primaryWebView
    }

    @objc private func closeVisiblePopup() {
        if let popup = popups.last {
            closePopup(popup)
        }
    }

    private func addWebView(_ webView: WKWebView) {
        webView.translatesAutoresizingMaskIntoConstraints = false
        webContent.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: webContent.topAnchor),
            webView.leadingAnchor.constraint(equalTo: webContent.leadingAnchor),
            webView.bottomAnchor.constraint(equalTo: webContent.bottomAnchor),
            webView.trailingAnchor.constraint(equalTo: webContent.trailingAnchor)
        ])
    }
}
