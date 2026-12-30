//
//  PayInteractor.swift
//  mobileSDK.UI
//
//  Created by Ivan Krapivtsev on 25.07.2022.
//

import Combine

public protocol PayInteractor {
    func execute(request: PayRequest) -> AnyPublisher<PayEvent, CoreError>
    func sendCustomerFields(fieldsValues: [FieldValue])
    func sendClarificationFields(fieldsValues: [FieldValue])
    func threeDSecureRedirectHandle(url: String)
    func continueCheckStatus()
}

public extension PayInteractor {
    func continueCheckStatus() {}
}

public protocol PayRequest {
    var isPaymentRestore: Bool { get }
    func fillCustomerFields(customerFields: [FieldValue])
}

public extension PayRequest {
    var isPaymentRestore: Bool { false }
}

public protocol PayRequestFactory {
    func createSavedCardSaleRequest(
        cvv: String,
        accountId: Int64,
        recipientInfo: RecipientInfo?
    ) -> PayRequest

    func createSavedCardAuthRequest(
        cvv: String,
        accountId: Int64,
        recipientInfo: RecipientInfo?
    ) -> PayRequest

    func createNewCardSaleRequest(
        cvv: String,
        pan: String,
        year: Int32,
        month: Int32,
        cardHolder: String,
        saveCard: Bool,
        storedCardType: Int32?,
        recipientInfo: RecipientInfo?
    ) -> PayRequest

    func createNewCardAuthRequest(
        cvv: String,
        pan: String,
        year: Int32,
        month: Int32,
        cardHolder: String,
        saveCard: Bool,
        storedCardType: Int32?,
        recipientInfo: RecipientInfo?
    ) -> PayRequest

    func createTokenizeSaleRequest(
        cvv: String,
        recipientInfo: RecipientInfo?
    ) -> PayRequest

    func createTokenizeAuthRequest(
        cvv: String,
        recipientInfo: RecipientInfo?
    ) -> PayRequest

    func createApplePaySaleRequest(
        token: String,
        recipientInfo: RecipientInfo?
    ) -> PayRequest

    func createApplePayAuthRequest(
        token: String,
        recipientInfo: RecipientInfo?
    ) -> PayRequest

    func createAPSSaleRequest(methodCode: String, pageResult: ApsPageResult?) -> PayRequest

    func createPaymentRestoreRequest(methodCode: String) -> PayRequest
    
    func createTokenizeRequest(
        pan: String,
        month: Int32,
        year: Int32,
        cardHolder: String
    ) -> PayRequest

    func createVerifyCardRequest(
        cvv: String,
        pan: String,
        year: Int32,
        month: Int32,
        cardHolder: String,
        storedCardType: Int32?
    ) -> mobileSDK_UI.PayRequest

    func createVerifyApplePayRequest(
        token: String
    ) -> mobileSDK_UI.PayRequest
}

public extension PayRequestFactory {
    func createAPSSaleRequest(methodCode: String) -> PayRequest {
        createAPSSaleRequest(methodCode: methodCode, pageResult: nil)
    }
}
