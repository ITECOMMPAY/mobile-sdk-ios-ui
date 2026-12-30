//
//  RootViewModel.swift
//  mobileSDK.UI
//
//  Created by Ivan Krapivtsev on 01.08.2022.
//

import Combine
import PassKit

protocol RootViewModelProtocol: ViewModel where ViewState == RootState, UserIntent == RootIntent {}

public enum PaymentFlowFinishedReason {
    case byUser
    case withError(CoreError)
    case success(Payment?)
    case decline(Payment?)
}

public typealias PaymentFlowCompletion = (_ reason: PaymentFlowFinishedReason) -> Void

internal enum RestoredPaymentTarget {
    case restoreAps(PaymentMethod)
    case restore(PaymentMethod?)
    case methodNotAvailable
}

internal func resolveRestoredPaymentTarget(
    payment: Payment,
    availablePaymentMethods: [PaymentMethod]?
) -> RestoredPaymentTarget {
    guard let paymentMethod = availablePaymentMethods?.first(where: { $0.code == payment.method }) else {
        return payment.paymentStatus?.isFinal == true ? .restore(nil) : .methodNotAvailable
    }
    if payment.uiPaymentMethodType == .aps {
        return .restoreAps(paymentMethod)
    }
    return .restore(paymentMethod)
}

class RootViewModel: RootViewModelProtocol {
    @Injected var payInteractor: PayInteractor?
    @Injected var payRequestFactory: PayRequestFactory?
    @Injected var cardRemoveInteractor: CardRemoveInteractor?
    @Injected var cardExpiryFabric: CardExpiryFabric?

    let applePayService = ApplePayService()

    let futureData: AnyPublisher<InitEvent, CoreError>

    var cancellables: Set<AnyCancellable> = []
    var onFlowFinished: PaymentFlowCompletion

    init(
        paymentOptions: PaymentOptions,
        futureData: AnyPublisher<InitEvent, CoreError>,
        onFlowFinished: @escaping PaymentFlowCompletion
    ) {
        self.futureData = futureData
        self.onFlowFinished = onFlowFinished
        self.state = RootState(paymentOptions: paymentOptions, savedValues: [:])
        
        subscribeInit()
    }

    func subscribeInit() {
        state.isLoading = true
        
        self.futureData
            .sink(receiveCompletion: { [weak self] completion in
                if case let .failure(error) = completion {
                    self?.state.alertModel = .FinalError(error, onClose: { self?.onFlowFinished(.withError(error)) })
                }
            }, receiveValue: { [weak self] event in
                guard let self else { return }
                
                self.state.isLoading = false
                
                switch event {
                case let .onInitReceived(paymentMethods, savedAccounts):
                    applePayService.availableCardTypes = paymentMethods
                        .first(where: { $0.methodType == .applePay })?
                        .connectedCardTypes ?? []
                    
                    let action = self.state.paymentOptions.action
                    let accounts = action == .Tokenize || action == .Verify ? [] : savedAccounts
                    
                    let methods: [PaymentMethod]
                    if action == .Tokenize || self.state.isTokenizedAction {
                        methods = paymentMethods.filter { $0.methodType == .card }
                    } else if action == .Verify {
                        methods = paymentMethods.filter {
                            $0.methodType == .card || (self.applePayService.isAvailable && $0.methodType == .applePay)
                        }
                    } else if self.applePayService.isAvailable {
                        methods = paymentMethods
                    } else {
                        // Drop Apple Pay if it is not supported on device
                        methods = paymentMethods.filter { $0.methodType != .applePay }
                    }
                    
                    if methods.isEmpty && accounts.isEmpty {
                        self.state.alertModel = .FinalError(.methodsListEmpty, onClose: {
                            [weak self] in self?.onFlowFinished(.withError(.methodsListEmpty))
                        })
                    } else {
                        self.state = modifiedCopy(of: self.state) {
                            $0.availablePaymentMethods = methods
                            $0.savedAccounts = $0.cardPaymentMethod != nil ? accounts : []
                        }
                        self.state.currentMethod = {
                            if let cardPaymentMethod = self.state.cardPaymentMethod {
                                if !accounts.isEmpty {
                                    return PaymentMethodsListEntity(entityType: .savedAccount(accounts.first!))
                                } else {
                                    return PaymentMethodsListEntity(entityType: .paymentMethod(cardPaymentMethod))
                                }
                            } else {
                                return self.state.mergedList.first
                            }
                        }()
                    }
                case let .onPaymentRestored(payment):
                    self.state.isLoading = false
                    self.state.payment = payment

                    switch resolveRestoredPaymentTarget(
                        payment: payment,
                        availablePaymentMethods: self.state.availablePaymentMethods
                    ) {
                    case .restoreAps(let paymentMethod):
                        self.restore(payment: payment, with: paymentMethod)
                    case .restore(let paymentMethod):
                        self.restore(payment: payment, with: paymentMethod)
                    case .methodNotAvailable:
                        self.state.alertModel = .FinalError(.unavailableMethod(for: payment), onClose: {
                            [weak self] in self?.onFlowFinished(.withError(.unavailableMethod(for: payment)))
                        })
                    }
                }
            })
            .store(in: &cancellables)
    }

    var state: RootState {
        willSet {
            objectWillChange.send()
        }
        didSet {
            statePublisherSubject.send(state)
        }
    }

    var statePublisherSubject = PassthroughSubject<RootState, Never>()

    var statePublisher: AnyPublisher<RootState, Never> {
        statePublisherSubject.eraseToAnyPublisher()
    }

    func dispatch(intent: RootIntent) {
        switch intent {
        case .paymentMethodsScreenIntent(.close),
                .initialLoadingScreenIntent(.close),
                .customerFieldsScreenIntent(.close),
                .clarificationFieldsScreenIntent(.close),
                .threeDSecureScreenIntent(.close),
                .apsScreenIntent(.close),
                .loadingScreenIntent(.close),
                .navigationIntent(.close),
                .declineScreenIntent(.closeTryAgain):
            state.alertModel = .CloseWarning(confirmClose: { [weak self] in
                guard let self = self else { return }
                
                self.cancellables.forEach {  $0.cancel() }
                self.state.threeDSecurePageState = nil
                
                switch self.state.finalPaymentState {
                case .Success: self.onFlowFinished(.success(self.state.payment))
                case .Decline: self.onFlowFinished(.decline(self.state.payment))
                case .none: self.onFlowFinished(.byUser)
                }
            })
        case .declineScreenIntent(.close):
            self.onFlowFinished(.decline(state.payment))
        case .declineScreenIntent(.tryAgain):
            let methods = state.availablePaymentMethods ?? []

            state = modifiedCopy(of: state) {
                $0.isLoading = false
                $0.savedAccounts = $0.cardPaymentMethod != nil ? $0.savedAccounts : []
                $0.availablePaymentMethods = methods
                $0.payment = nil
                $0.customerFields = nil
                $0.clarificationFields = nil
                $0.alertModel = nil
                $0.finalPaymentState = nil
                $0.threeDSecurePageState = nil
                $0.apsPaymentMethod = nil
                $0.savedValues = [:]
            }

            state.currentMethod = {
                if let cardPaymentMethod = self.state.cardPaymentMethod {
                    if let account = state.savedAccounts?.first {
                        return PaymentMethodsListEntity(entityType: .savedAccount(account))
                    } else {
                        return PaymentMethodsListEntity(entityType: .paymentMethod(cardPaymentMethod))
                    }
                } else {
                    return state.mergedList.first
                }
            }()
        case .successScreenIntent(.close):
            self.onFlowFinished(.success(state.payment))
        case .paymentMethodsScreenIntent(.payToken(let cvv, let customerFields)):
            var request: PayRequest?
            if state.paymentOptions.action == .Sale {
                request = payRequestFactory?.createTokenizeSaleRequest(
                    cvv: cvv,
                    recipientInfo: state.paymentOptions.recipientInfo
                )
            } else if state.paymentOptions.action == .Auth {
                request = payRequestFactory?.createTokenizeAuthRequest(
                    cvv: cvv,
                    recipientInfo: state.paymentOptions.recipientInfo
                )
            }

            guard let request = request else { return }

            handleRequestWithFieldValues(request: request, customerFields: customerFields)
        case .paymentMethodsScreenIntent(.paySavedAccountWith(id: let id, cvv: let cvv, customerFields: let formVlues)):
            var request: PayRequest?
            if state.paymentOptions.action == .Sale {
                request = payRequestFactory?.createSavedCardSaleRequest(
                    cvv: cvv,
                    accountId: id,
                    recipientInfo: state.paymentOptions.recipientInfo
                )
            } else if state.paymentOptions.action == .Auth {
                request = payRequestFactory?.createSavedCardAuthRequest(
                    cvv: cvv,
                    accountId: id,
                    recipientInfo: state.paymentOptions.recipientInfo
                )
            }
            
            guard let request = request else { return }

            handleRequestWithFieldValues(request: request, customerFields: formVlues)
        case .paymentMethodsScreenIntent(.payNewCardWith(cvv: let cvv,
                                                         pan: let pan,
                                                         year: let year,
                                                         month: let month,
                                                         cardHolder: let cardHolder,
                                                         saveCard: let saveCard,
                                                         customerFields: let formVlues)):
            guard let payRequestFactory = payRequestFactory else { return }

            var request: PayRequest
            switch state.paymentOptions.action {
            case .Sale:
                request = payRequestFactory.createNewCardSaleRequest(
                    cvv: cvv,
                    pan: pan,
                    year: year + 2000,
                    month: month,
                    cardHolder: cardHolder,
                    saveCard: saveCard,
                    storedCardType: state.paymentOptions.storedCarType,
                    recipientInfo: state.paymentOptions.recipientInfo
                )
            case .Auth:
                request = payRequestFactory.createNewCardAuthRequest(
                    cvv: cvv,
                    pan: pan,
                    year: year + 2000,
                    month: month,
                    cardHolder: cardHolder,
                    saveCard: saveCard,
                    storedCardType: state.paymentOptions.storedCarType,
                    recipientInfo: state.paymentOptions.recipientInfo
                )
            case .Tokenize:
                request = payRequestFactory.createTokenizeRequest(
                    pan: pan,
                    month: month,
                    year: year + 2000,
                    cardHolder: cardHolder
                )
            case .Verify:
                request = payRequestFactory.createVerifyCardRequest(
                    cvv: cvv,
                    pan: pan,
                    year: year + 2000,
                    month: month,
                    cardHolder: cardHolder,
                    storedCardType: state.paymentOptions.storedCarType
                )
            }

            handleRequestWithFieldValues(request: request, customerFields: formVlues)
        case .paymentMethodsScreenIntent(.delete(let card)):
            executeDelete(for: card)
        case .paymentMethodsScreenIntent(.select(let item)):
            if item == state.currentMethod {
                state.currentMethod = nil
            } else {
                state.currentMethod = item
            }
        case .alertClosed:
            state.alertModel = nil
        case .customerFieldsScreenIntent(.sendCustomerFields(let fieldsValues)):
            if let request = state.request {
                execute(payRequest: request, customerFields: fieldsValues)
            } else {
                state.isLoading = true
                payInteractor?.sendCustomerFields(fieldsValues: fieldsValues)
            }
        case .clarificationFieldsScreenIntent(.sendFilledFields(let fieldsValues)):
            state.isLoading = true
            payInteractor?.sendClarificationFields(fieldsValues: fieldsValues)
        case .customerFieldsScreenIntent(.back), .clarificationFieldsScreenIntent(.back):
            state = modifiedCopy(of: state) {
                $0.customerFields = nil
                $0.clarificationFields = nil
            }
        case .threeDSecureScreenIntent(.threeDSecure(let id, let url)):
            guard state.currentScreen == .threeDSecurePage, state.threeDSecurePageState?.id == id else { return }
            payInteractor?.threeDSecureRedirectHandle(url: url)
        case .threeDSecureScreenIntent(.webContentTerminated(let id, let hasLiveWebView)):
            resumeThreeDSStatus(for: id, progress: hasLiveWebView ? .recoveringWithWebView : .waitingForResult)
        case .threeDSecureScreenIntent(.returnedFromBackground(let id)):
            resumeThreeDSStatus(for: id)
        case .threeDSecureScreenIntent(.bankAppOpenFailed(let id, let failure)):
            guard canRetryBankApp(for: id), state.alertModel == nil else { return }
            state.alertModel = .BankAppOpenFailure(pageID: id, retry: { [weak self] in
                guard self?.canRetryBankApp(for: id) == true else { return }
                failure.retry()
            })
        case .paymentMethodsScreenIntent(.payWithApplePay(
            customerFields: let fieldValues,
            customerDataFields: let customerDataFields
        )):
            payWithApplePay(formValues: fieldValues, customerDataFields: customerDataFields)
        case .paymentMethodsScreenIntent(.payAPS(let method)):
            state.apsPaymentMethod = method
        case .apsScreenIntent(.executePayment(let pageResult)):
            if let methodCode = state.apsPaymentMethod?.code,
               let request = payRequestFactory?.createAPSSaleRequest(methodCode: methodCode, pageResult: pageResult) {
                execute(payRequest: request, customerFields: [], isLoading: pageResult != nil)
            }
        case .paymentMethodsScreenIntent(.store(let newValues, let entity)):
            state.savedValues[entity] = newValues
        case .customerFieldsScreenIntent(.store(let customerFieldValues)):
            if let currentMethod = state.currentMethod {
                if var savedValues = state.savedValues[currentMethod] {
                    savedValues.customerFieldValues = customerFieldValues
                    state.savedValues[currentMethod] = savedValues
                } else {
                    state.savedValues[currentMethod] = FormData(customerFieldValues: customerFieldValues.skipEmpty())
                }
            }
        }
    }

    private func payWithApplePay(formValues: [FieldValue], customerDataFields: ApplePayCustomerFields) {
        guard applePayService.isAvailable else {
            state.alertModel = .InfoError(.applePayUnsupported, onClose: nil)
            return
        }
        let options = state.paymentOptions
        guard let method = state.currentPaymentMethod, method.methodType == .applePay,
              let request = applePayService.createRequest(with: options) else {
            state.alertModel = .InfoError(.failedApplePayRequestCreation, onClose: nil)
            return
        }

        applePayService.presentPayment(with: request, requiredBillingContactFields: customerDataFields.requiredBillingContactFields) {
            [weak self] result in
            guard let self else { return }
            switch result {
            case .failToPresent:
                self.state.alertModel = .InfoError(.failedToPresentApplePay, onClose: nil)
            case let .didAuthorizePayment(token, billingContact):
                let values = customerDataFields.mergedValues(
                    contact: billingContact,
                    formValues: formValues,
                    additionalFields: options.uiAdditionalFields
                )
                let errors = customerDataFields.validationErrors(for: values)
                guard errors.isEmpty else {
                    self.applePayService.completePayment(status: .failure, errors: errors)
                    return
                }

                guard let request = self.applePayRequest(token: token, options: options), self.payInteractor != nil else {
                    self.applePayService.failAndDismiss { [weak self] in
                        self?.state.alertModel = .InfoError(.failedApplePayRequestCreation, onClose: nil)
                    }
                    return
                }
                self.execute(payRequest: request, customerFields: values, isApplePay: true)
            }
        }
    }

    private func applePayRequest(token: String, options: PaymentOptions) -> PayRequest? {
        switch options.action {
        case .Sale:
            return payRequestFactory?.createApplePaySaleRequest(token: token, recipientInfo: options.recipientInfo)
        case .Auth:
            return payRequestFactory?.createApplePayAuthRequest(token: token, recipientInfo: options.recipientInfo)
        case .Verify:
            return payRequestFactory?.createVerifyApplePayRequest(token: token)
        case .Tokenize:
            return nil
        }
    }

    private func handleRequestWithFieldValues(request: PayRequest, customerFields: [FieldValue]) {
        let visibleFields = state.currentPaymentMethod?.visibleCustomerFields.filter {
            if state.paymentOptions.action == .Tokenize {
                return $0.isTokenize
            }

            return true
        } ?? []

        if visibleFields.count > UIScheme.countOfVisibleCustomerFields {
            state = modifiedCopy(of: state) {
                $0.customerFields = visibleFields
                $0.request = request
            }
        } else {
            execute(payRequest: request, customerFields: customerFields)
        }
    }

    private func canRetryBankApp(for id: UUID) -> Bool {
        guard state.currentScreen == .threeDSecurePage,
              let page = state.threeDSecurePageState else { return false }
        return page.id == id && page.isChallenge && page.progress != .waitingForResult
    }

    private func resumeThreeDSStatus(for id: UUID, progress: ThreeDSecurePageState.Progress? = nil) {
        guard state.currentScreen == .threeDSecurePage,
              var page = state.threeDSecurePageState, page.id == id, page.isChallenge,
              let payInteractor else { return }

        if let progress, page.progress != .waitingForResult, page.progress != progress {
            page.progress = progress
            state.threeDSecurePageState = page
        }
        payInteractor.continueCheckStatus()
    }

    private func execute(
        payRequest request: PayRequest,
        customerFields: [FieldValue],
        isLoading: Bool = true,
        isApplePay: Bool = false
    ) {
        guard let payInteractor = payInteractor else {
            return
        }

        state.isLoading = isLoading
        
        request.fillCustomerFields(customerFields: customerFields)

        payInteractor.execute(request: request)
            .sink(receiveCompletion: { [weak self] completion in
                guard let self = self else { return }
                debugPrint("\(type(of: self)) received error")
                if case let .failure(error) = completion {
                    let canReturnToMethods = request.isPaymentRestore && error.code == .paymentNotFound
                    if canReturnToMethods {
                        self.state = modifiedCopy(of: self.state) {
                            $0.isLoading = false
                            $0.payment = nil
                            $0.request = nil
                        }
                        return
                    }
                    let showError: () -> Void = { [weak self] in
                        self?.state.alertModel = .FinalError(error, onClose: { [weak self] in
                            self?.onFlowFinished(.withError(error))
                        })
                    }
                    if isApplePay {
                        self.applePayService.failAndDismiss(then: showError)
                    } else {
                        showError()
                    }
                }
            }, receiveValue: { [weak self] payEvent in
                guard let self = self else { return }
                switch payEvent {
                case .onCustomerFields(customerFields: let customerFields):
                    debugPrint("\(type(of: self)) received onCustomerFields")
                    if customerFields.visibleCustomerFields.isEmpty {
                        payInteractor.sendCustomerFields(fieldsValues: [])
                    } else {
                        let showCustomerFields = { [weak self] in
                            guard let self else { return }
                            self.state = modifiedCopy(of: self.state) {
                                $0.isLoading = false
                                $0.customerFields = customerFields
                                // After the Apple Pay sheet closes, submit fields through sendCustomerFields.
                                if isApplePay { $0.request = nil }
                            }
                        }
                        if isApplePay {
                            self.applePayService.failAndDismiss(then: showCustomerFields)
                        } else {
                            showCustomerFields()
                        }
                    }
                case .onClarificationFields(clarificationFields: let clarificationFields, payment: let payment):
                    debugPrint("\(type(of: self)) received onClarificationFields")
                    self.state = modifiedCopy(of: self.state) {
                        $0.isLoading = false
                        $0.payment = payment
                        $0.request = nil
                        $0.clarificationFields = clarificationFields
                        $0.threeDSecurePageState = nil
                    }
                case .onThreeDSecure(page: let threeDSecurePage, isCascading: let isCascading, payment: let payment):
                    debugPrint("\(type(of: self)) received onThreeDSecure isCascading: \(isCascading)")
                    self.state = modifiedCopy(of: self.state) {
                        $0.isLoading = false
                        $0.payment = payment
                        $0.request = nil
                        $0.threeDSecurePageState = ThreeDSecurePageState(
                            threeDSecurePage: threeDSecurePage,
                            isCascading: isCascading
                        )
                    }
                case .onCompleteWithDecline(isTryAgain: let isTryAgain, paymentMessage: let paymentMessage, payment: let payment):
                    debugPrint("\(type(of: self)) received onCompleteWithDecline")

                    guard !self.state.hideDeclineScreen || isTryAgain else {
                        self.state.threeDSecurePageState = nil
                        self.cancellables.forEach {  $0.cancel() }
                        self.onFlowFinished(.decline(payment))

                        return
                    }

                    self.state = modifiedCopy(of: self.state) {
                        $0.isLoading = false
                        $0.payment = payment
                        $0.request = nil
                        $0.finalPaymentState = .Decline(paymentMessage: paymentMessage, isTryAgain: isTryAgain)
                        $0.customerFields = nil
                        $0.clarificationFields = nil
                        $0.threeDSecurePageState = nil
                        $0.apsPaymentMethod = nil
                    }
                    
                    if self.state.paymentOptions.action == .Tokenize {
                        self.state.alertModel = .TokenizeResult(
                            message: L.title_result_error_tokenize.string,
                            onClose: { [weak self] in
                                self?.onFlowFinished(.decline(payment))
                            }
                        )
                    }
                case .onCompleteWithSuccess(payment: let payment):
                    debugPrint("\(type(of: self)) received onCompleteWithSuccess")

                    guard !self.state.hideSuccessScreen else {
                        self.state.threeDSecurePageState = nil
                        self.cancellables.forEach {  $0.cancel() }
                        self.onFlowFinished(.success(payment))

                        return
                    }

                    self.state = modifiedCopy(of: self.state) {
                        $0.payment = payment
                        $0.isLoading = false
                        $0.request = nil
                        $0.finalPaymentState = .Success
                        $0.threeDSecurePageState = nil
                        $0.apsPaymentMethod = nil
                    }
                    
                    if self.state.paymentOptions.action == .Tokenize {
                        self.state.alertModel = .TokenizeResult(
                            message: L.title_result_succes_tokenize.string,
                            onClose: { [weak self] in
                                self?.onFlowFinished(.success(payment))
                            }
                        )
                    }
                case .onPaymentCreated:
                    if isApplePay {
                        self.applePayService.completePayment(status: .success)
                    }
                case .onStatusChanged(status: let status, payment: let payment):
                    debugPrint("\(type(of: self)) received onStatusChanged with status=\(status)")
                    self.state = modifiedCopy(of: self.state) {
                        $0.payment = payment
                        $0.customerFields = nil
                        $0.request = nil
                        $0.clarificationFields = nil
                        $0.isTryAgain = status.isTryAgain
                    }
                case .onThreeDSecureRedirectComplete:
                    if self.state.currentScreen == .threeDSecurePage, self.state.threeDSecurePageState?.isChallenge == true {
                        self.state.threeDSecurePageState?.progress = .waitingForResult
                    } else {
                        self.state.isLoading = true
                    }
                }
            })
            .store(in: &cancellables)
    }

    private func restore(payment: Payment, with paymentMethod: PaymentMethod?) {
        guard let payRequestFactory = self.payRequestFactory else {
            assertionFailure("PayRequestFactory is not injected")
            return
        }

        if let paymentMethod {
            state.currentMethod = PaymentMethodsListEntity(entityType: .paymentMethod(paymentMethod))

            if payment.uiPaymentMethodType == .aps {
                dispatch(intent: .paymentMethodsScreenIntent(.payAPS(paymentMethod)))
            } else {
                state.isLoading = true
            }
        } else {
            state.apsPaymentMethod = nil
            state.isLoading = true
        }

        let request = payRequestFactory.createPaymentRestoreRequest(methodCode: payment.method ?? "")
        execute(payRequest: request, customerFields: [])
    }

    private func executeDelete(for card: SavedAccount) {
        cardRemoveInteractor?.remove(card: card)
            .sink(receiveCompletion: { [weak self] completion in
                guard let self = self else { return }
                if case let .failure(error) = completion {
                    self.state.alertModel = .InfoError(error, onClose: nil)
                }
            }, receiveValue: { [weak self] _ in
                guard let self = self else { return }
                self.state.savedAccounts = self.state.savedAccounts?.filter({ savedAccount in
                    savedAccount.id != card.id
                })
            })
            .store(in: &cancellables)
    }
}

internal func debugPrint(_ object: Any...) {
    #if DEBUG
    print(object)
    #endif
}
