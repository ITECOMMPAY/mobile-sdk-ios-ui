//
//  ApsScreen.swift
//  mobileSDK.UI
//
//  Created by Ivan Krapivtsev on 25.08.2022.
//

import SwiftUI
import WebKit

internal func parseApsPostMessage(_ body: Any) -> ApsPageResult? {
    let rawMessage: String?
    if let dict = body as? [String: Any] {
        rawMessage = dict["message"] as? String
    } else if let dict = body as? NSDictionary {
        rawMessage = dict["message"] as? String
    } else if let jsonString = body as? String,
              let data = jsonString.data(using: .utf8),
              let firstDecoded = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) {
        let object: Any?
        if let innerString = firstDecoded as? String,
           let innerData = innerString.data(using: .utf8) {
            object = try? JSONSerialization.jsonObject(with: innerData, options: [])
        } else {
            object = firstDecoded
        }
        rawMessage = (object as? [String: Any])?["message"] as? String
    } else {
        rawMessage = nil
    }

    switch rawMessage {
    case "epframe.payment.success":
        return .success
    case "epframe.payment.fail":
        return .fail
    case "epframe.payment.try_again":
        return .tryAgain
    default:
        return nil
    }
}

internal func apsPaymentOrigin(for urlString: String?) -> (host: String, port: Int)? {
    guard let urlString,
          let components = URLComponents(string: urlString),
          components.scheme?.lowercased() == "https",
          let host = components.host,
          !host.isEmpty else {
        return nil
    }
    let resolvedPort = (components.port ?? 443) > 0 ? (components.port ?? 443) : 443
    return (host.lowercased(), resolvedPort)
}

internal func acceptsApsOrigin(url: String?, paymentUrl: String?) -> Bool {
    guard let expected = apsPaymentOrigin(for: paymentUrl),
          let actual = apsPaymentOrigin(for: url) else {
        return false
    }
    return expected == actual
}

internal func acceptsApsSecurityOrigin(protocol scheme: String, host: String, port: Int, paymentUrl: String?) -> Bool {
    guard let expected = apsPaymentOrigin(for: paymentUrl),
          scheme.lowercased() == "https",
          !host.isEmpty else {
        return false
    }
    return expected == (host.lowercased(), port > 0 ? port : 443)
}

internal let forwardApsMessagesScript = """
(function() {
    if (window.__msdkApsListener) return;
    window.__msdkApsListener = true;
    window.addEventListener('message', function(event) {
        if (event.origin !== window.location.origin || !event.data) return;
        var msg = typeof event.data === 'string' ? event.data : JSON.stringify(event.data);
        if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.EcpMobileSDK) {
            window.webkit.messageHandlers.EcpMobileSDK.postMessage(msg);
        }
    });
})();
"""

struct ApsScreen<VM: ApsScreenViewModelProtocol>: View, ViewWithViewModel {
    @ObservedObject var viewModel: VM

    @State var isLoading = false
    @State var isRedirectStatusCheckStarted = false
    @State var isBridgeCompleted = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ScreenHeader(text: viewModel.state.apsPaymentMethod?.displayName ?? "APS method")
                Spacer()
                CloseButton {
                    viewModel.dispatch(intent: .close)
                }
            }
            .padding(UIScheme.dimension.middleSpacing)
            Group {
                if let paymentUrlString = self.viewModel.state.apsPaymentMethod?.paymentUrl,
                   let url = URL(string: paymentUrlString) {
                    WebView(task: .request(URLRequest(url: url)), didFinish: { url in
                        guard !isBridgeCompleted else { return }
                        if viewModel.state.isTryAgain {
                            isRedirectStatusCheckStarted = false
                        }

                        isLoading = false
                        if let currentUrl = url,
                           let paymentUrlString = self.viewModel.state.apsPaymentMethod?.paymentUrl,
                           !currentUrl.hasPrefix(paymentUrlString), !isRedirectStatusCheckStarted {
                            isRedirectStatusCheckStarted = true
                            viewModel.dispatch(intent: .executePayment(nil))
                        }
                    }, allowedOriginURL: paymentUrlString, onApsResult: { result in
                        guard !isBridgeCompleted else { return }
                        isBridgeCompleted = true
                        viewModel.dispatch(intent: .executePayment(result))
                    }).equatable()
                } else {
                    Spacer()
                }
            }
            .opacity(isLoading ? 0 : 1)
            .overlay(
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: UIScheme.color.brandPrimary))
                    .opacity(isLoading ? 1 : 0)
            )
            .frame(maxWidth: .infinity)

        }.onAppear {
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
    }
}
#if DEBUG

struct ApsScreen_Previews: PreviewProvider {

    static var previews: some View {
        ApsScreen(viewModel: ApsScreenViewModel(parentViewModel: MockRootViewModel(with: stateMock)))
            .previewLayout(.sizeThatFits)
    }
}

#endif

enum ApsScreenIntent {
    case close
    case executePayment(ApsPageResult?)
}

protocol ApsScreenState {
    var apsPaymentMethod: PaymentMethod? { get }
    var isTryAgain: Bool { get }
}

protocol ApsScreenViewModelProtocol: ViewModel
where UserIntent == ApsScreenIntent,
      ViewState == ApsScreenState {}

class ApsScreenViewModel<rootVM: RootViewModelProtocol>: ChildViewModel<ApsScreenState, ApsScreenIntent, rootVM>, ApsScreenViewModelProtocol {
    override func mapState(from parentState: RootState) throws -> ApsScreenState {
        parentState as ApsScreenState
    }

    override func mapIntent(from childIntent: ApsScreenIntent) throws -> RootIntent {
        .apsScreenIntent(childIntent)
    }
}

extension RootState: ApsScreenState {}
