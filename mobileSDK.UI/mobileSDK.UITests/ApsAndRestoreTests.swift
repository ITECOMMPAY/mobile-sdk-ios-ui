import Combine
import Foundation
import PassKit
import SwiftUI
import XCTest
@testable import mobileSDK_UI

final class ApsAndRestoreTests: XCTestCase {

    // MARK: - parseApsPostMessage

    func testParseApsPostMessageJsonObjectStrings() {
        XCTAssertEqual(
            parseApsPostMessage(#"{"message":"epframe.payment.success"}"#),
            .success
        )
        XCTAssertEqual(
            parseApsPostMessage(#"{"message":"epframe.payment.fail","data":{"code":500}}"#),
            .fail
        )
        XCTAssertEqual(
            parseApsPostMessage(#"{"message":"epframe.payment.try_again","data":{"reason":"retry","attempt":1}}"#),
            .tryAgain
        )
    }

    func testParseApsPostMessageDoubleQuotedJsonString() {
        let doubleQuoted = "\"{\\\"message\\\":\\\"epframe.payment.try_again\\\",\\\"data\\\":{\\\"reason\\\":\\\"retry\\\"}}\""
        XCTAssertEqual(parseApsPostMessage(doubleQuoted), .tryAgain)
    }

    func testParseApsPostMessageDictionaries() {
        let swiftSuccess: [String: Any] = ["message": "epframe.payment.success"]
        let swiftFail: [String: Any] = ["message": "epframe.payment.fail", "data": ["code": 1]]
        let swiftTryAgain: [String: Any] = ["message": "epframe.payment.try_again", "data": ["retry": true]]

        XCTAssertEqual(parseApsPostMessage(swiftSuccess), .success)
        XCTAssertEqual(parseApsPostMessage(swiftFail), .fail)
        XCTAssertEqual(parseApsPostMessage(swiftTryAgain), .tryAgain)

        let nsSuccess: NSDictionary = ["message": "epframe.payment.success"]
        let nsFail: NSDictionary = ["message": "epframe.payment.fail", "data": ["code": 1]]
        let nsTryAgain: NSDictionary = ["message": "epframe.payment.try_again", "data": ["retry": true]]

        XCTAssertEqual(parseApsPostMessage(nsSuccess), .success)
        XCTAssertEqual(parseApsPostMessage(nsFail), .fail)
        XCTAssertEqual(parseApsPostMessage(nsTryAgain), .tryAgain)
    }

    func testParseApsPostMessageInvalidAndUnrelatedInputsReturnNil() {
        let invalidInputs: [Any] = [
            "",
            "{}",
            "{",
            ["message": "other"],
            123,
            ["message": ["nested": true]]
        ]

        for input in invalidInputs {
            XCTAssertNil(parseApsPostMessage(input), "Expected nil for input: \(input)")
        }
    }

    // MARK: - acceptsApsOrigin & acceptsApsSecurityOrigin

    func testAcceptsApsOrigin() {
        let paymentUrl = "https://pp.example.com/payment?token=abc"

        XCTAssertTrue(acceptsApsOrigin(url: "https://pp.example.com/frame", paymentUrl: paymentUrl))
        XCTAssertTrue(acceptsApsOrigin(url: "https://pp.example.com:443/frame", paymentUrl: paymentUrl))
        XCTAssertTrue(acceptsApsOrigin(url: "https://pp.example.com:0/frame", paymentUrl: paymentUrl))
        XCTAssertTrue(acceptsApsOrigin(url: "HTTPS://PP.EXAMPLE.COM/frame", paymentUrl: paymentUrl))
        XCTAssertTrue(
            acceptsApsOrigin(
                url: "https://pp.example.com/frame",
                paymentUrl: "https://pp.example.com:443/payment"
            )
        )

        XCTAssertFalse(acceptsApsOrigin(url: "http://pp.example.com/frame", paymentUrl: paymentUrl))
        XCTAssertFalse(acceptsApsOrigin(url: "https://pp.example.com:444/frame", paymentUrl: paymentUrl))
        XCTAssertFalse(acceptsApsOrigin(url: "https://other.example.com/frame", paymentUrl: paymentUrl))
        XCTAssertFalse(acceptsApsOrigin(url: "https://pp.example.com.other.test/frame", paymentUrl: paymentUrl))
        XCTAssertFalse(acceptsApsOrigin(url: nil, paymentUrl: paymentUrl))
        XCTAssertFalse(acceptsApsOrigin(url: "https://pp.example.com/frame", paymentUrl: nil))
    }

    func testAcceptsApsSecurityOrigin() {
        let paymentUrl = "https://pp.example.com/payment?token=abc"

        XCTAssertTrue(
            acceptsApsSecurityOrigin(protocol: "https", host: "pp.example.com", port: 443, paymentUrl: paymentUrl)
        )
        XCTAssertTrue(
            acceptsApsSecurityOrigin(protocol: "https", host: "pp.example.com", port: 0, paymentUrl: paymentUrl)
        )
        XCTAssertTrue(
            acceptsApsSecurityOrigin(protocol: "HTTPS", host: "PP.EXAMPLE.COM", port: 0, paymentUrl: paymentUrl)
        )
        XCTAssertTrue(
            acceptsApsSecurityOrigin(
                protocol: "https",
                host: "pp.example.com",
                port: 0,
                paymentUrl: "https://pp.example.com:443/payment"
            )
        )

        XCTAssertFalse(
            acceptsApsSecurityOrigin(protocol: "http", host: "pp.example.com", port: 443, paymentUrl: paymentUrl)
        )
        XCTAssertFalse(
            acceptsApsSecurityOrigin(protocol: "https", host: "pp.example.com", port: 444, paymentUrl: paymentUrl)
        )
        XCTAssertFalse(
            acceptsApsSecurityOrigin(protocol: "https", host: "other.example.com", port: 443, paymentUrl: paymentUrl)
        )
        XCTAssertFalse(
            acceptsApsSecurityOrigin(protocol: "https", host: "pp.example.com.other.test", port: 443, paymentUrl: paymentUrl)
        )
        XCTAssertFalse(
            acceptsApsSecurityOrigin(protocol: "https", host: "pp.example.com", port: 443, paymentUrl: nil)
        )
    }

    // MARK: - resolveRestoredPaymentTarget

    func testResolveRestoredPaymentTargetFinalWithMissingOrNilMethod() {
        let cardMethod = StubPaymentMethod(code: "card", methodType: .card)

        let finalNilMethod = StubPayment(
            uiPaymentMethodType: .card,
            paymentStatus: StubPaymentStatus(isFinal: true),
            method: nil
        )
        switch resolveRestoredPaymentTarget(payment: finalNilMethod, availablePaymentMethods: [cardMethod]) {
        case .restore(let method):
            XCTAssertNil(method)
        default:
            XCTFail("Expected .restore(nil) for final payment with nil method")
        }

        let finalMissingMethod = StubPayment(
            uiPaymentMethodType: .aps,
            paymentStatus: StubPaymentStatus(isFinal: true),
            method: "unknown_aps"
        )
        switch resolveRestoredPaymentTarget(payment: finalMissingMethod, availablePaymentMethods: [cardMethod]) {
        case .restore(let method):
            XCTAssertNil(method)
        default:
            XCTFail("Expected .restore(nil) for final payment with missing method")
        }
    }

    func testResolveRestoredPaymentTargetNonFinalWithMissingMethod() {
        let cardMethod = StubPaymentMethod(code: "card", methodType: .card)

        let nonFinalMissing = StubPayment(
            uiPaymentMethodType: .aps,
            paymentStatus: StubPaymentStatus(isFinal: false),
            method: "unknown_aps"
        )
        switch resolveRestoredPaymentTarget(payment: nonFinalMissing, availablePaymentMethods: [cardMethod]) {
        case .methodNotAvailable:
            break
        default:
            XCTFail("Expected .methodNotAvailable for non-final payment with missing method")
        }

        let nonFinalNilList = StubPayment(
            uiPaymentMethodType: .card,
            paymentStatus: StubPaymentStatus(isFinal: false),
            method: nil
        )
        switch resolveRestoredPaymentTarget(payment: nonFinalNilList, availablePaymentMethods: nil) {
        case .methodNotAvailable:
            break
        default:
            XCTFail("Expected .methodNotAvailable for non-final payment with nil methods list")
        }
    }

    func testResolveRestoredPaymentTargetMatchingApsAndCardMethods() {
        let apsMethod = StubPaymentMethod(code: "aps_code", methodType: .aps)
        let cardMethod = StubPaymentMethod(code: "card", methodType: .card)
        let available: [PaymentMethod] = [cardMethod, apsMethod]

        let apsPayment = StubPayment(
            uiPaymentMethodType: .aps,
            paymentStatus: StubPaymentStatus(isFinal: false),
            method: "aps_code"
        )
        switch resolveRestoredPaymentTarget(payment: apsPayment, availablePaymentMethods: available) {
        case .restoreAps(let method):
            XCTAssertEqual(method.code, apsMethod.code)
            XCTAssertEqual(method.methodType, .aps)
        default:
            XCTFail("Expected .restoreAps(apsMethod)")
        }

        let cardPayment = StubPayment(
            uiPaymentMethodType: .card,
            paymentStatus: StubPaymentStatus(isFinal: false),
            method: "card"
        )
        switch resolveRestoredPaymentTarget(payment: cardPayment, availablePaymentMethods: available) {
        case .restore(let method):
            XCTAssertEqual(method?.code, cardMethod.code)
            XCTAssertEqual(method?.methodType, .card)
        default:
            XCTFail("Expected .restore(cardMethod)")
        }
    }

    // MARK: - RootViewModel APS try-again flow

    func testDeclineTryAgainClearsApsStateAndReturnsToPaymentMethods() {
        let apsMethod = StubPaymentMethod(code: "aps_code", methodType: .aps)
        let initSubject = PassthroughSubject<InitEvent, CoreError>()
        let viewModel = RootViewModel(
            paymentOptions: StubPaymentOptions(),
            futureData: initSubject.eraseToAnyPublisher(),
            onFlowFinished: { _ in }
        )

        viewModel.state.isLoading = false
        viewModel.state.availablePaymentMethods = [apsMethod]
        viewModel.state.apsPaymentMethod = apsMethod
        viewModel.state.finalPaymentState = .Decline(paymentMessage: "err", isTryAgain: true)

        viewModel.dispatch(intent: .declineScreenIntent(.tryAgain))

        XCTAssertNil(viewModel.state.apsPaymentMethod)
        XCTAssertNil(viewModel.state.finalPaymentState)
        XCTAssertEqual(viewModel.state.currentScreen, .paymentMethods)
    }

    func testDeclineTryAgainAfterApsPreservesSavedAccountsWhenCardMethodAvailable() {
        let cardMethod = StubPaymentMethod(code: "card", methodType: .card)
        let apsMethod = StubPaymentMethod(code: "aps_code", methodType: .aps)
        let savedAccount = StubSavedAccount(id: 42, number: "**** 4242")
        let initSubject = PassthroughSubject<InitEvent, CoreError>()
        let viewModel = RootViewModel(
            paymentOptions: StubPaymentOptions(),
            futureData: initSubject.eraseToAnyPublisher(),
            onFlowFinished: { _ in }
        )

        viewModel.state.isLoading = false
        viewModel.state.availablePaymentMethods = [cardMethod, apsMethod]
        viewModel.state.savedAccounts = [savedAccount]
        viewModel.state.currentMethod = PaymentMethodsListEntity(entityType: .paymentMethod(apsMethod))
        viewModel.state.apsPaymentMethod = apsMethod
        viewModel.state.finalPaymentState = .Decline(paymentMessage: "err", isTryAgain: true)

        viewModel.dispatch(intent: .declineScreenIntent(.tryAgain))

        XCTAssertNil(viewModel.state.apsPaymentMethod)
        XCTAssertNil(viewModel.state.finalPaymentState)
        XCTAssertEqual(viewModel.state.savedAccounts?.map(\.id), [42])
        XCTAssertEqual(viewModel.state.currentScreen, .paymentMethods)
    }
}

// MARK: - Private Test Stubs

private struct StubSavedAccount: SavedAccount {
    var id: Int64
    var number: String?
    var token: String? = nil
    var type: String? = "card"
    var savedCardExpiry: CardExpiry? = nil
    var savedAccountCardType: CardType = .visa
}

private struct StubPaymentStatus: PaymentStatus {
    var isFinal: Bool = false
    var isTryAgain: Bool = false
}

private struct StubPayment: Payment {
    var id: String? = "payment-id"
    var date: String? = nil
    var paymentAccount: Account? = nil
    var paymentCompleteFields: [CompleteField]? = nil
    var paymentMassage: String? = nil
    var uiPaymentMethodType: PaymentMethodType = .card
    var paymentStatus: PaymentStatus? = nil
    var method: String? = nil
    var token: String? = nil
    var recurringId: Int? = nil
}

private struct StubPaymentMethod: PaymentMethod {
    var code: String
    var methodCustomerFields: [CustomerField] = []
    var isVatInfo: Bool = false
    var methodType: PaymentMethodType
    var name: String? = nil
    var connectedCardTypes: [CardType] = []
    var cardTypeRecognizer: CardTypeRecognizer? = nil
    var iconUrl: String? = nil
    var translations: [String: String] = [:]
    var paymentUrl: String? = "https://pp.example.com/payment"
    var walletSaveMode: WalletSaveMode = .never
}

private struct StubPaymentOptions: PaymentOptions {
    var languageCode: String? = nil
    var action: ActionType = .Sale
    var summary: PaymentSummaryData = PaymentSummaryData(currency: "USD", value: 10.0)
    var details: [PaymentDetailData] = []
    var uiAdditionalFields: [AdditionalField] = []
    var isMockModeEnabled: Bool = false
    var primaryBrandColorOverride: Color? = nil
    var secondaryBrandColorOverride: Color? = nil
    var applePayMerchantID: String? = nil
    var appleCountryCode: String? = nil
    var paymentID: String = "payment-id"
    var paymentDescription: String? = nil
    var applePayDescription: String? = nil
    var pkPaymentRequest: PKPaymentRequest? = nil
    var applePayRequestedCustomerData: Set<ApplePayCustomerData> = []

    func isValidApplePayCustomerData(_ value: String, group: ApplePayCustomerData) -> Bool {
        true
    }

    var storedCarType: Int32? = nil
    var token: String? = nil
    var recipientInfo: RecipientInfo? = nil
    var screenDisplayModes: Set<ScreenDisplayMode> = []
    var recurringRegister: Bool = false
    var recurringRegular: Bool = false
    var recurringDetails: [RecurringDetailsData] = []
    var recurringDisclaimer: L? = nil
    var isDarkThemeOn: Bool = false
    var hideScanningCards: Bool = false
    var footerImage: Image? = nil
    var hideFooterLogo: Bool = false
}
