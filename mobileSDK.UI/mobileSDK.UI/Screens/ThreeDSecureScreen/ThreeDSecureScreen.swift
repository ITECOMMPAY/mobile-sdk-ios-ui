//
//  ThreeDSecureScreen.swift
//  mobileSDK.UI
//
//  Created by Ivan Krapivtsev on 14.08.2022.
//

import SwiftUI
import WebKit
import Combine

struct ThreeDSecureScreen<VM: ThreeDSecureScreenViewModelProtocol>: View, ViewWithViewModel {
    @ObservedObject var viewModel: VM
    @State var isLoading = false

    var body: some View {
        let progress = viewModel.state.threeDSecurePageState?.progress
        let isWaitingForResult = progress == .waitingForResult

        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Spacer()
                CloseButton {
                    viewModel.dispatch(intent: .close)
                }
                .accessibilitySortPriority(-1)
            }
            .padding(UIScheme.dimension.largeSpacing)
            if progress == .recoveringWithWebView {
                ProgressView(L.title_loading_screen.string)
                    .tint(UIScheme.color.brandPrimary)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, UIScheme.dimension.largeSpacing)
            }

            // Keep the scene observer attached while waiting for the current payment result.
            webView
                .opacity(isLoading || isWaitingForResult ? 0 : 1)
                .allowsHitTesting(!isWaitingForResult)
                .accessibilityHidden(isWaitingForResult)
                .overlay(Group {
                    if isWaitingForResult {
                        ProgressView(L.title_loading_screen.string)
                            .tint(UIScheme.color.brandPrimary)
                    } else {
                        loader
                    }
                })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear {
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
    }

    @ViewBuilder
    var webView: some View {
        if let page = viewModel.state.threeDSecurePageState,
           let threeDSecurePage = page.threeDSecurePage,
           let content = threeDSecurePage.content,
           let loadUrl = threeDSecurePage.loadUrl,
           let baseURL = URL(string: loadUrl) {
            WebView(
                task: .loadHTMLString(html: content, baseURL: baseURL),
                didFinish: { url in
                    isLoading = threeDSecurePage.type == .THREE_DS_2_FRICTIONLESS

                    if let url = url {
                        viewModel.dispatch(intent: .threeDSecure(id: page.id, url: url))
                    }
                },
                isThreeDSecure: true,
                onProcessTerminated: { hasLiveWebView in
                    viewModel.dispatch(intent: .webContentTerminated(id: page.id, hasLiveWebView: hasLiveWebView))
                },
                onReturnFromBackground: {
                    viewModel.dispatch(intent: .returnedFromBackground(id: page.id))
                },
                onBankAppOpenFailure: { failure in
                    viewModel.dispatch(intent: .bankAppOpenFailed(id: page.id, failure: failure))
                }
            )
            .equatable()
            .id(page.id)
        } else {
            Spacer()
        }
    }

    var loader: some View {
        Group {
            if isLoading {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: UIScheme.color.brandPrimary))
                    .scaleEffect(x: 2, y: 2, anchor: .center)
            } else {
                EmptyView()
            }
        }
    }
}

enum ThreeDSecureScreenIntent {
    case close
    case threeDSecure(id: UUID, url: String)
    case webContentTerminated(id: UUID, hasLiveWebView: Bool)
    case returnedFromBackground(id: UUID)
    case bankAppOpenFailed(id: UUID, failure: BankAppSwitch.OpenFailure)
}

protocol ThreeDSecureScreenState {
    var threeDSecurePageState: ThreeDSecurePageState? { get }
}

protocol ThreeDSecureScreenViewModelProtocol: ViewModel
where UserIntent == ThreeDSecureScreenIntent,
      ViewState == ThreeDSecureScreenState {}

class ThreeDSecureScreenViewModel<rootVM: RootViewModelProtocol>: ChildViewModel<ThreeDSecureScreenState, ThreeDSecureScreenIntent, rootVM>, ThreeDSecureScreenViewModelProtocol {
    override func mapState(from parentState: RootState) throws -> ThreeDSecureScreenState {
        parentState as ThreeDSecureScreenState
    }

    override func mapIntent(from childIntent: ThreeDSecureScreenIntent) throws -> RootIntent {
        .threeDSecureScreenIntent(childIntent)
    }
}

extension RootState: ThreeDSecureScreenState {}

#if DEBUG

struct ThreeDSecureScreen_Previews: PreviewProvider {
    static var previews: some View {
        ThreeDSecureScreen(
            viewModel: ThreeDSecureScreenViewModel(
                parentViewModel: MockRootViewModel(with: stateMock)
            )
        )
    }
}

#endif
