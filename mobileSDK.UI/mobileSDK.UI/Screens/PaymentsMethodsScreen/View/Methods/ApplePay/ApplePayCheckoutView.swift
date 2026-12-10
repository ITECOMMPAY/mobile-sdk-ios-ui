//
//  ApplePayCheckoutView.swift
//  mobileSDK.UI
//
//  Created by Ivan Krapivtsev on 18.07.2022.
//

import SwiftUI

struct ApplePayCheckoutView: View {
    @Binding var formValues: FormData
    let paymentOptions: PaymentOptions
    let customerDataFields: ApplePayCustomerFields

    var payAction: (PaymentMethodsIntent) -> Void = { _ in }

    @State private var isCustomerFieldsValid: Bool = true

    private var manualFields: [CustomerField] {
        customerDataFields.manualFields
    }

    private var payButtonIsEnabled: Bool {
        isCustomerFieldsValid
    }

    var body: some View {
        VStack(spacing: UIScheme.dimension.formLargeVerticalSpacing) {
            if !manualFields.isEmpty {
                EmbeddedCustomerFieldsView(
                    visibleCustomerFields: manualFields,
                    additionalFields: paymentOptions.uiAdditionalFields,
                    customerFieldValues: formValues.customerFieldValues
                ) { fieldsValues, isValid in
                    formValues.customerFieldValues = fieldsValues
                    isCustomerFieldsValid = isValid
                }
            }
            
            ApplePayButton {
                if manualFields.isEmpty || payButtonIsEnabled {
                    payAction(.payWithApplePay(
                        customerFields: formValues.customerFieldValues,
                        customerDataFields: customerDataFields
                    ))
                } else {
                    triggerValidation()
                }
            }

            if let recurringDisclaimer = paymentOptions.recurringDisclaimer {
                RecurringDisclaimer(text: recurringDisclaimer.string)
                    .padding(.bottom, UIScheme.dimension.middleSpacing)
            }
        }
    }

    private func triggerValidation() {
        NotificationCenter.default.post(name: NSNotification.Name( ValidationTriggerNotification), object: nil)
    }
}

#if DEBUG

struct ApplePayCheckoutView_Previews: PreviewProvider {
    static var previews: some View {
        ApplePayCheckoutView(
            formValues: .constant(FormData()),
            paymentOptions: MockPaymentOptions(),
            customerDataFields: ApplePayCustomerFields(
                options: MockPaymentOptions(),
                method: MockPaymentMethod()
            )
        )
    }
}

#endif
