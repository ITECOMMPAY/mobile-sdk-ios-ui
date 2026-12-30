# Changelog

## 4.0.8 Added recipient date of birth (`dayOfBirth`) support across the public API, Core integration, and sample app.
## 4.0.9 Implement currency exponent
## 4.10.0 Fix card number inserting + improve keyboard dismiss
## 4.1.1 Add Apple Pay customer data collection — request name, phone, email, and billing address from the Apple Pay sheet via `ApplePayOptions.requestedCustomerData`, support a custom `PKPaymentRequest`, and report invalid customer data back to the Apple Pay sheet. Update MsdkCore and improve error handling.

## 4.1.2

- Keep 3DS challenge popups within the payment screen and resume polling for the current payment after returning to the app or losing WebView content.
- Deliver the payment result to the completion handler associated with its session.
- Bundle Core 0.14.5.

## 4.1.3

- Support Payment Page v5 APS WebView bridge events (`success`, `fail`, `try_again`) with origin validation and single-completion handling.
- Clear APS state and preserve saved cards when retrying after a declined APS payment.
- Restore final payments even when the payment method is unavailable and expose `Payment.resultCode`.
- Bundle Core 0.14.6.
