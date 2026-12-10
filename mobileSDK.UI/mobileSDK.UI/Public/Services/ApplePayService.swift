//
//  ApplePayService.swift
//  mobileSDK.UI
//
//  Created by Ivan Krapivtsev on 24.08.2022.
//

import PassKit

final class ApplePayService: NSObject {
    var availableCardTypes: [CardType] = [] {
        didSet {
            availablePaymentNetworks = availableCardTypes.compactMap(\.pkPaymentNetwork)
        }
    }

    var isAvailable: Bool {
        return PKPaymentAuthorizationController.canMakePayments(
            usingNetworks: availablePaymentNetworks.isEmpty
                ? defaultAvailablePaymentNetworks
                : availablePaymentNetworks
        )
    }

    private var controller: PKPaymentAuthorizationController?
    private var onResult: ((ApplePayResult) -> Void)?
    private var paymentCompletion: ((PKPaymentAuthorizationResult) -> Void)?
    private var restoreBillingContactFields: (() -> Void)?
    private var onDismiss: (() -> Void)?
    private var isDismissing = false
    
    private var availablePaymentNetworks: [PKPaymentNetwork] = []
    private let defaultAvailablePaymentNetworks = [
        PKPaymentNetwork.visa,
        PKPaymentNetwork.masterCard,
        PKPaymentNetwork.maestro,
        PKPaymentNetwork.amex
    ]

    deinit {
        if !isDismissing {
            controller?.dismiss(completion: nil)
        }
        restoreBillingContactFields?()
    }

    func createRequest(with options: PaymentOptions) -> PKPaymentRequest? {
        if let request = options.pkPaymentRequest {
            return request
        }
        guard let applePayMerchantID = options.applePayMerchantID else {
            return nil
        }
        let request = PKPaymentRequest()
        request.currencyCode = options.summary.currency
        if let countryCode = options.appleCountryCode {
            request.countryCode = countryCode
        }
        request.merchantIdentifier = applePayMerchantID
        request.merchantCapabilities = PKMerchantCapability.capability3DS
        request.supportedNetworks = availablePaymentNetworks.isEmpty
            ? defaultAvailablePaymentNetworks
            : availablePaymentNetworks
        if let description = options.applePayDescription, !description.isEmpty {
            request.paymentSummaryItems = [
                PKPaymentSummaryItem(
                    label: description ,
                    amount: options.summary.value as NSDecimalNumber
                )
            ]
        } else {
            request.paymentSummaryItems = [
                PKPaymentSummaryItem(
                    label: options.paymentID ,
                    amount: options.summary.value as NSDecimalNumber
                )
            ]
        }
        return request
    }

    func presentPayment(
        with request: PKPaymentRequest,
        requiredBillingContactFields: Set<PKContactField>,
        onResult: @escaping (ApplePayResult) -> Void
    ) {
        guard controller == nil else { return }

        // PKPaymentRequest doesn't implement NSCopying, so preserve merchant-set fields
        // and restore them after presentation.
        let originalFields = request.requiredBillingContactFields
        let billingFields = originalFields.union(requiredBillingContactFields)
        if billingFields != originalFields {
            request.requiredBillingContactFields = billingFields
            restoreBillingContactFields = {
                if request.requiredBillingContactFields == billingFields {
                    request.requiredBillingContactFields = originalFields
                }
            }
        }

        let controller = PKPaymentAuthorizationController(paymentRequest: request)
        self.controller = controller
        self.onResult = onResult
        controller.delegate = self
        controller.present { [weak self] presented in
            if !presented, let self, self.controller === controller {
                self.clearPresentation()
                onResult(.failToPresent)
            }
        }
    }

    func completePayment(status: PKPaymentAuthorizationStatus, errors: [Error]? = nil) {
        let completion = paymentCompletion
        paymentCompletion = nil
        completion?(PKPaymentAuthorizationResult(status: status, errors: errors))
    }

    func failAndDismiss(then completion: @escaping () -> Void) {
        guard let controller else {
            completion()
            return
        }
        onDismiss = completion
        completePayment(status: .failure)
        dismiss(controller)
    }

    private func dismiss(_ controller: PKPaymentAuthorizationController) {
        guard self.controller === controller, !isDismissing else { return }
        isDismissing = true
        controller.dismiss { [weak self] in
            guard let self else { return }
            let completion = self.onDismiss
            self.clearPresentation()
            completion?()
        }
    }

    private func clearPresentation() {
        restoreBillingContactFields?()
        restoreBillingContactFields = nil
        controller = nil
        onResult = nil
        paymentCompletion = nil
        onDismiss = nil
        isDismissing = false
    }
}

enum ApplePayResult {
    case failToPresent
    case didAuthorizePayment(token: String, billingContact: PKContact?)
}

extension ApplePayService: PKPaymentAuthorizationControllerDelegate {
    func paymentAuthorizationControllerDidFinish(_ controller: PKPaymentAuthorizationController) {
        guard self.controller === controller else { return }
        completePayment(status: .failure)
        dismiss(controller)
    }

    func paymentAuthorizationController(
        _ controller: PKPaymentAuthorizationController,
        didAuthorizePayment payment: PKPayment,
        handler completion: @escaping (PKPaymentAuthorizationResult) -> Void
    ) {
        guard self.controller === controller, !isDismissing, paymentCompletion == nil, let onResult else {
            completion(PKPaymentAuthorizationResult(status: .failure, errors: nil))
            return
        }
        let token = String(decoding: payment.token.paymentData, as: UTF8.self)
        paymentCompletion = completion
        onResult(.didAuthorizePayment(token: token, billingContact: payment.billingContact))
    }
}
