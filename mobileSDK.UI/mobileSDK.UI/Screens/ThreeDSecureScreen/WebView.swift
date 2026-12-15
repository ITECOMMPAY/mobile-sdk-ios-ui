//
//  ACSView.swift
//  mobileSDK.UI
//
//  Created by Ivan Krapivtsev on 15.08.2022.
//

import SwiftUI
import WebKit
import os

#if DEBUG
extension Logger {
    static let threeDSNavigation = Logger(subsystem: "com.ecommpay.sdk", category: "ThreeDSNavigation")
}
#endif

enum WebViewTask: Equatable {
    case request(URLRequest)
    case loadHTMLString(html: String, baseURL: URL)
}

struct WebView: UIViewRepresentable, Equatable {
    static func == (lhs: WebView, rhs: WebView) -> Bool {
        lhs.task == rhs.task && lhs.isThreeDSecure == rhs.isThreeDSecure
    }

    // MARK: - Properties

    let task: WebViewTask
    let didFinish: (_ url: String?) -> Void
    var onEvent: ((String) -> Void)? = nil
    var isThreeDSecure = false
    var onProcessTerminated: ((_ webContentLost: Bool) -> Void)? = nil
    var onReturnFromBackground: (() -> Void)? = nil

    // MARK: - Functions

    func makeCoordinator() -> WebViewCoordinator {
        WebViewCoordinator(isThreeDSecure: isThreeDSecure, didFinish: didFinish, onEvent: onEvent)
    }

    func makeUIView(context: Context) -> UIView {
        let config = WKWebViewConfiguration()
        let controller = WKUserContentController()
        controller.add(context.coordinator, name: "EcpMobileSDK")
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
        context.coordinator.popupContainer?.onProcessTerminated = onProcessTerminated
        context.coordinator.popupContainer?.onReturnFromBackground = onReturnFromBackground
        context.coordinator.load(task)
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: WebViewCoordinator) {
        coordinator.popupContainer?.onProcessTerminated = nil
        coordinator.popupContainer?.onReturnFromBackground = nil
        coordinator.popupContainer?.closeAllPopups()
        coordinator.primaryWebView?.navigationDelegate = nil
        coordinator.primaryWebView?.uiDelegate = nil
        coordinator.primaryWebView?.configuration.userContentController.removeScriptMessageHandler(forName: "EcpMobileSDK")
    }
}

final class WebViewCoordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    init(isThreeDSecure: Bool, didFinish: @escaping (String?) -> Void, onEvent: ((String) -> Void)?) {
        self.isThreeDSecure = isThreeDSecure
        self.didFinish = didFinish
        self.onEvent = onEvent
    }

    weak var primaryWebView: WKWebView?
    weak var popupContainer: WebViewPopupContainer?
    var didFinish: (_ url: String?) -> Void

    private let isThreeDSecure: Bool
    private let onEvent: ((String) -> Void)?
    private var loadedTask: WebViewTask?
    private var apsRequestedURL: String?

    func load(_ task: WebViewTask) {
        guard let webView = primaryWebView else { return }
        if isThreeDSecure {
            guard loadedTask != task else { return }
            loadedTask = task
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
        didFinish(isThreeDSecure ? webView.url?.absoluteString : apsRequestedURL)
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: ((WKNavigationActionPolicy) -> Void)) {
        if isThreeDSecure {
            logNavigationAction(navigationAction, in: webView, stage: "policy")
            decisionHandler(.allow)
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
        let scheme = url.scheme?.lowercased()
        let isSupportedWebPopup = scheme == "https" || scheme == "http" || url.absoluteString == "about:blank"
        logNavigationAction(
            navigationAction,
            in: webView,
            stage: isSupportedWebPopup ? "popup-create" : "popup-reject"
        )
        guard isSupportedWebPopup else { return nil }

        let popup = WKWebView(frame: .zero, configuration: configuration)
        popup.navigationDelegate = self
        popup.uiDelegate = self
        popupContainer.showPopup(popup)
        return popup
    }

    private func logNavigationAction(_ action: WKNavigationAction, in webView: WKWebView, stage: String) {
#if DEBUG
        let url = action.request.url
        let scheme = url?.scheme?.lowercased() ?? "unknown"
        let host = url?.host?.lowercased() ?? "none"
        let sourceHost = webView.url?.host?.lowercased() ?? "none"
        let sourceView = webView === primaryWebView ? "main" : "popup"
        let sourceFrame = action.sourceFrame.isMainFrame ? "main" : "iframe"
        let targetFrame: String
        if let target = action.targetFrame {
            targetFrame = target.isMainFrame ? "main" : "iframe"
        } else {
            targetFrame = "new-window"
        }

        let navigationType: String
        switch action.navigationType {
        case .linkActivated:
            navigationType = "link"
        case .formSubmitted:
            navigationType = "form"
        case .backForward:
            navigationType = "back-forward"
        case .reload:
            navigationType = "reload"
        case .formResubmitted:
            navigationType = "form-resubmitted"
        case .other:
            navigationType = "other"
        @unknown default:
            navigationType = "unknown"
        }

        Logger.threeDSNavigation.notice(
            "stage=\(stage, privacy: .public) sourceView=\(sourceView, privacy: .public) sourceFrame=\(sourceFrame, privacy: .public) sourceHost=\(sourceHost, privacy: .public) targetFrame=\(targetFrame, privacy: .public) type=\(navigationType, privacy: .public) method=\(action.request.httpMethod ?? "unknown", privacy: .public) destinationScheme=\(scheme, privacy: .public) destinationHost=\(host, privacy: .public)"
        )
#endif
    }

    func webViewDidClose(_ webView: WKWebView) {
        popupContainer?.closePopup(webView)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        popupContainer?.webContentProcessDidTerminate(in: webView)
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.name == "EcpMobileSDK", let messageBody = message.body as? String {
            onEvent?(messageBody)
        }
    }
}

final class WebViewPopupContainer: UIStackView {
    var onProcessTerminated: ((_ webContentLost: Bool) -> Void)?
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
            onProcessTerminated?(true)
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
            if popups.isEmpty {
                onProcessTerminated?(true)
            }
        } else {
            let wasVisible = webView === visibleWebView
            if removePopup(webView), wasVisible {
                onProcessTerminated?(primaryWebContentLost && popups.isEmpty)
            }
        }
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
