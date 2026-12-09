[![Build Status](https://github.com/ITECOMMPAY/mobile-sdk-ios-ui/actions/workflows/master_push_pr.yml/badge.svg)]()

# Ecommpay SDK UI for iOS

SDK for iOS is a software development kit for fast integration of the Ecommpay payment solutions right in your mobile app for iOS. With SDK for iOS, you can quickly build and offer your customers a fast checkout experience from in your iOS app. In this section you will find information about using SDK for iOS as well as Swift and Objective-C code samples.

## General information about SDK for iOS

### What can I do with SDK for iOS?

SDK UI for iOS allows you to perform purchases by using payment cards and alternative payment methods. You may perform one-step and two-step purchases and COF purchases using payment cards, as well as card verification.

### What's inside?

SDK for iOS contains the library which is used for developing applications and running them on Apple devices, and code samples in Swift and Objective-C.

### Payment workflow

After you integrate an SDK for iOS library into your iOS app, checkout payment is processed as follows:

1. Your client app creates an instance of payment object with all the necessary checkout details.
2. On the basis of the payment object parameters, the back end part of you app generates the signature for checkout request.
3. You call a special method of the payment object to have the client app initiate a checkout request and send it to the Ecommpay payment platform.
4. The Ecommpay payment platform processes the checkout request and performs the payment.
5. The payment platform sends the payment processing results to the client app.
6. The payment platform sends a callback with the payment processing results to the callback URL you specified.

## Adding library in your project

### Importing library in Swift

Listed below are the instructions on how to import a Ecommpay library into your Swift project.

1. Copy the `ecommpaySDK.xcframework` file in the project folder of you iOS app.
2. Add the library into your project:
   1. Open the target of your project.
   2. Select General > Embedded Binaries.
   3. Click +.
   4. Click Add Other.
   5. Select the `ecommpaySDK.xcframework` file and click Add.
3. Add key NSCameraUsageDescription with value `permission is needed in order to scan card` to the Info.plist file.
4. If your iOS app does not use user location information, add the NSLocationWhenInUseUsageDescription key with the `fraud prevention` value in the Info.plist file.

   The Ecommpay libraries code does not request user location, if the request is not initiated by the host app, but App Store requires that the NSLocationWhenInUseUsageDescription key value is not empty.

   If your iOS app requests user location information, you can skip this step.

5. If the iOS app does not have permission to save data on the mobile device, add Privacy - Photo Library Usage Description and Privacy - Photo Library Additions Usage Description keys with values to the Info.plist file. The values specified are shown to the customer in the permission request message.

### Importing library in Objective-C

Listed below are the instructions on how to import a Ecommpay library into your Objective-C project.

1. Copy the `ecommpaySDK.xcframework` file in the project folder of you iOS app.
2. Add the library into your project:
   1. Open the target of your project.
   2. Select General > Embedded Binaries.
   3. Click +.
   4. Click Add Other.
   5. Select the `ecommpaySDK.xcframework` file and click Add.
   6. Select Build Settings.
   7. Set Always embed swift embedded libraries to Yes.
3. Add key NSCameraUsageDescription with value `permission is needed in order to scan card` to the Info.plist file.
4. If your iOS app does not use user location information, add the NSLocationWhenInUseUsageDescription key with the `fraud prevention` value in the Info.plist file.

   The Ecommpay libraries code does not request user location, if the request is not initiated by the host app, but App Store requires that the NSLocationWhenInUseUsageDescription key value is not empty.

   If your iOS app requests user location information, you can skip this step.

5. If the iOS app does not have permission to save data on the mobile device, add Privacy - Photo Library Usage Description and Privacy - Photo Library Additions Usage Description keys with values to the Info.plist file. The values specified are shown to the customer in the permission request message.

### Importing library via Swift Package Manager

Listed below are the instructions on how to import a Ecommpay library via Swift Package Manager.

#### Using Xcode

1. In Xcode, select File > Add Package Dependencies.
2. Enter the repository URL: `https://github.com/ITECOMMPAY/mobile-sdk-ios-ui.git`
3. Select the version rule (recommend "Up to Next Major Version").
4. Click Add Package.
5. Select the EcommpaySDK library and add it to your target.

#### Using Package.swift

Add the following to your Package.swift file:

```swift
dependencies: [
    .package(url: "https://github.com/ITECOMMPAY/mobile-sdk-ios-ui.git", from: "3.10.0")
],
targets: [
    .target(
        name: "YourTarget",
        dependencies: [
            .product(name: "EcommpaySDK", package: "mobile-sdk-ios-ui")
        ]
    )
]
```

Select a release that includes the APIs described in this README. The version in the example is a package dependency constraint and does not guarantee availability of the Apple Pay customer data API.

#### Required Info.plist entries

1. Add key NSCameraUsageDescription with value `permission is needed in order to scan card` to the Info.plist file.
2. If your iOS app does not use user location information, add the NSLocationWhenInUseUsageDescription key with the `fraud prevention` value in the Info.plist file.

   The Ecommpay libraries code does not request user location, if the request is not initiated by the host app, but App Store requires that the NSLocationWhenInUseUsageDescription key value is not empty.

   If your iOS app requests user location information, you can skip this step.

3. If the iOS app does not have permission to save data on the mobile device, add Privacy - Photo Library Usage Description and Privacy - Photo Library Additions Usage Description keys with values to the Info.plist file. The values specified are shown to the customer in the permission request message.

## Opening payment form

This section contains samples of payment form invocation code in Swift and Objective-C. To open payment form, do the following:

1. Import the library:

- Swift

  ```swift
  import EcommpaySDK // Swift Package Manager
  ```

  For a manually embedded `ecommpaySDK.xcframework` with the lowercase module name, use `import ecommpaySDK`.

- Objective-C

  ```objc
  #import <EcommpaySDK/EcommpaySDK.h>
  ```

2. Create an instance of `Ecommpay` and keep a strong reference to it for the duration of the payment flow (for example, as a property of your view controller):

- Swift

  ```swift
  private let ecommpay = Ecommpay()
  ```

- Objective-C

  ```objc
  // Declare a strong property on your view controller.
  self.ecommpay = [[Ecommpay alloc] init];
  ```

3. Create an object named `PaymentOptions` with all the required parameters and any number of optional parameters, for example:

- Swift

  ```swift
  let paymentOptions = PaymentOptions(
      projectID: 10,
      paymentID: "internal_payment_id_1",
      paymentAmount: 1999,
      paymentCurrency: "USD",
      paymentDescription: "T-shirt with dog print",
      customerID: "10",
      regionCode: "US"
  )
  ```

- Objective-C

  ```objc
  PaymentOptions *paymentOptions = [[PaymentOptions alloc]
      initWithProjectID:10
      paymentID:@"internal_payment_id_1"
      paymentAmount:1999
      paymentCurrency:@"USD"
      paymentDescription:@"T-shirt with dog print"
      customerID:@"10"
      regionCode:@"US"
      token:nil
      storedCardType:nil
  ];
  ```

Here are the required parameters:

- projectID — project (merchant) ID Ecommpay assigned you
- paymentID — payment ID, must be unique within the project
- paymentAmount — payment amount in minor currency units
- paymentCurrency — payment currency code according to ISO-4217 alpha-3

Here are the optional parameters:

- recurrentInfo — object with the details of COF purchase
- paymentDescription — payment description (this parameter is available not only to the merchant, but also to the customer; if paymentDescription is specified in the request, it is visible to the customer in the payment form (in the dialog box containing information about the payment); if this parameter is not specified in the request, it is not visible to the customer)
- customerID — customer ID
- regionCode — customer country
- action — action type (Sale (by default), Auth, Tokenize, or Verify;
- token — card token
- forcePaymentMethod — the identifier of the payment method which is opened to the customer without an option for the customer to select another payment method. The list of codes is provided in the [IDs of payment methods supported on Payment Page](en_PP__Paramaters_ForcePaymentMethod.html) section
- hideSavedWallets — hiding or displaying saved payment instruments in the payment form. Possible values:
  - `true` — saved payment instruments are hidden, they are not displayed in the payment form
  - `false` — saved payment instruments are displayed in the payment form
- hideScanningCards — hiding or displaying button to start card scanning flow

To enable Apple Pay or request customer details from the Apple Pay sheet, configure `paymentOptions.applePayOptions` as described in [Apple Pay integration](#apple-pay-integration) before opening the payment form.

4. Pack all the payment parameters into a string for signing:

   ```swift
   paymentOptions.paramsForSignature
   ```

5. Send the string to your back end.
6. Have your back end generate the signature using the string and your secret key, then return the signature to the app. Keep the secret key on your back end.
7. Add signature in your `PaymentOptions` object:

- Swift

  ```swift
  paymentOptions.signature = signature
  ```

- Objective-C

  ```objc
  [paymentOptions setSignature:signature];
  ```

8. Once the signature has been received and assigned, open the payment form on the main thread:

- Swift

  ```swift
  ecommpay.presentPayment(at: self, paymentOptions: paymentOptions) { (result) in
  print("Ecommpay SDK finished with status \(result.status.rawValue)")
  ...
  }
  ```

- Objective-C

  ```objc
  [self.ecommpay presentPaymentAt:self paymentOptions:paymentOptions
      completionHandler:^(PaymentResult *result) {
      NSLog(@"Ecommpay SDK finished with status %ld", (long)result.status);
      ...
  }];
  ```

Before opening the payment form, the library check for any errors and opens the payment form only if no errors occur. Otherwise, the payment form is not opened and the presentPayment method returns the error code.

## Apple Pay integration

### Prerequisites

- Enable the Apple Pay capability in the host application's target under Signing & Capabilities. Select the Merchant ID configured for your application and ensure it is included in the app's signed entitlements.
- Enable Apple Pay for your Ecommpay project and use the Merchant ID and country code configured for your integration.
- To test on a physical device, use an Apple Pay-capable device with a supported card configured in Wallet. Use a test project and the appropriate test environment for payment testing.

The SDK offers Apple Pay when the payment platform returns it among the available methods and PassKit reports that payments can be made using the supported card networks. Providing `applePayOptions` supplies the presentation settings but does not enable the method on the payment platform.

### Initialize the SDK and open the payment form

Create and retain an `Ecommpay` instance as described in [Opening payment form](#opening-payment-form). Create `PaymentOptions` with a unique payment ID, the project ID, amount in minor currency units, and currency. Configure Apple Pay on those same options before presenting the payment form.

The following examples use a Sale payment (the default action), request all four customer data groups, and provide an example of a known customer field. Replace the example project, payment and Merchant IDs with values for your integration. The signature must be obtained from your merchant back end as described below.

#### Swift

```swift
let paymentOptions = PaymentOptions(
    projectID: 10,
    paymentID: "unique_payment_id",
    paymentAmount: 1999,
    paymentCurrency: "GBP"
)

let applePayOptions = PaymentOptions.ApplePayOptions(
    applePayMerchantID: "merchant.example.com",
    applePayDescription: "Example Shop",
    countryCode: "GB"
)
applePayOptions.requestedCustomerData = [.name, .phone, .email, .billingAddress]
paymentOptions.applePayOptions = applePayOptions

paymentOptions.additionalFields = [
    AdditionalField(type: .customer_first_name, value: "John")
]

let paramsForSignature = paymentOptions.paramsForSignature
// Send paramsForSignature to your back end and receive the signature.
```

After receiving the signature from your back end, assign it and present the form on the main thread using the retained SDK instance:

```swift
paymentOptions.signature = signature
ecommpay.presentPayment(at: self, paymentOptions: paymentOptions) { result in
    print("Ecommpay SDK finished with status \(result.status.rawValue)")
}
```

#### Objective-C

```objc
PaymentOptions *paymentOptions = [[PaymentOptions alloc]
    initWithProjectID:10
    paymentID:@"unique_payment_id"
    paymentAmount:1999
    paymentCurrency:@"GBP"
    storedCardType:nil];

PaymentOptionsForApplePay *applePayOptions = [[PaymentOptionsForApplePay alloc]
    initWithApplePayMerchantID:@"merchant.example.com"
    applePayDescription:@"Example Shop"
    countryCode:@"GB"];
[applePayOptions addRequestedCustomerData:ApplePayCustomerDataName];
[applePayOptions addRequestedCustomerData:ApplePayCustomerDataPhone];
[applePayOptions addRequestedCustomerData:ApplePayCustomerDataEmail];
[applePayOptions addRequestedCustomerData:ApplePayCustomerDataBillingAddress];
paymentOptions.applePayOptions = applePayOptions;

paymentOptions.additionalFields = @[
    [[AdditionalField alloc] initWithType:customer_first_name value:@"John"]
];

NSString *paramsForSignature = paymentOptions.paramsForSignature;
// Send paramsForSignature to your back end and receive the signature.
```

After receiving the signature, on the main thread:

```objc
paymentOptions.signature = signature;
[self.ecommpay presentPaymentAt:self paymentOptions:paymentOptions
    completionHandler:^(PaymentResult *result) {
        NSLog(@"Ecommpay SDK finished with status %ld", (long)result.status);
    }];
```

`countryCode` is the merchant's ISO country code. If `applePayDescription` is omitted, the SDK uses the payment ID as the payment summary label. The SDK builds the native payment request using these settings and the payment amount and currency.

### Using a custom payment request

You can supply your own `PKPaymentRequest` instead of having the SDK build one. Import PassKit and configure a complete request with the merchant identifier, country, currency, merchant capabilities, supported networks and payment summary items. Use the same currency and total amount as in `PaymentOptions`. PassKit uses major currency units (19.99 GBP for the example above).

```swift
import PassKit

let request = PKPaymentRequest()
request.merchantIdentifier = "merchant.example.com"
request.countryCode = "GB"
request.currencyCode = "GBP"
request.merchantCapabilities = .capability3DS
request.supportedNetworks = [.visa, .masterCard]
request.paymentSummaryItems = [
    PKPaymentSummaryItem(label: "Example Shop", amount: NSDecimalNumber(string: "19.99"))
]
request.requiredBillingContactFields = [.emailAddress]

let applePayOptions = PaymentOptions.ApplePayOptions(paymentRequest: request)
applePayOptions.requestedCustomerData = [.name, .billingAddress]
paymentOptions.applePayOptions = applePayOptions
```

In Objective-C, use `[[PaymentOptionsForApplePay alloc] initWithPaymentRequest:request]`, call `addRequestedCustomerData:` for any additional groups, and assign the result to `paymentOptions.applePayOptions` before presentation.

The custom request takes precedence over SDK-generated request settings. The SDK combines its required billing contact fields with those already set on your request and restores the original fields after presentation.

### Collecting customer details with Apple Pay

Customer data collection is supported for Sale, Auth, and Verify. Apple Pay is not available for Tokenize. The `requestedCustomerData` set is empty by default. Request only the groups needed for your checkout.

| Swift group | Objective-C value | Customer fields |
| --- | --- | --- |
| `.name` | `ApplePayCustomerDataName` | `first_name`, `middle_name`, `last_name` |
| `.phone` | `ApplePayCustomerDataPhone` | `phone` |
| `.email` | `ApplePayCustomerDataEmail` | `email` |
| `.billingAddress` | `ApplePayCustomerDataBillingAddress` | `billing_postal`, `billing_country`, `billing_region`, `billing_city`, `billing_address` |

The SDK automatically requests supported mandatory, non-hidden fields from the project's Apple Pay configuration. Explicitly requesting a group enables collection of its supported non-hidden fields, including optional fields. The SDK also honors billing contact fields already configured on a custom `PKPaymentRequest`. Other visible customer fields are collected in the SDK form. Hidden fields follow the project's Additional Fields rules.

Customer values are taken from the authorized payment's `billingContact`. The SDK trims whitespace and normalizes Apple Pay phone numbers to ASCII digits. For applicable fields, nonempty values are resolved in this order:

1. Apple Pay billing contact.
2. Values entered in the SDK form.
3. Known values provided in `paymentOptions.additionalFields` before the payment form is opened.

If the billing contact omits a component, an existing nonempty value can be used. The SDK validates the resulting customer data before sending the Sale, Auth, or Verify request. Invalid or missing required billing contact data is reported to the Apple Pay sheet so the customer can correct it.

**Testing note:** In simulator testing, the sheet offered entry for the name and billing address. When the checkout required a phone number or email address, supplying those values through `additionalFields` allowed the payment request to proceed. Collection of these two fields in the sheet still needs device verification.

## Response processing

To receive and process response with the payment processing results you need to add the following code:

- Swift

```swift
ecommpay.presentPayment(at: self, paymentOptions: paymentOptions) { (result) in
   print("Ecommpay SDK finished with status \(result.status.rawValue)")
   if let error = result.error { // if error encountered
      print("ErrorCode: \(error.code) message: \(error.message)")
   }
}
```

- Objective-C

```objc
[self.ecommpay presentPaymentAt:self paymentOptions:paymentOptions
    completionHandler:^(PaymentResult *result) {
        NSLog(@"Ecommpay SDK finished with status %ld", (long)result.status);
        if(result.error != NULL) { // if error encountered
            NSLog(@"Error code: %@ %@", result.error.codeString, result.error.message);
        }
}];
```

The result code is returned in the PaymentResult.status parameter.

The following enumeration lists possible response codes returned in the PaymentResult.status parameter.

```swift
@objc public enum PaymentStatus: Int {
    case Success = 0 // Checkout successfully completed.
    case Decline = 100 // Operation was declined, for example because of insufficient funds.
    case Cancelled = 200 // Operation was cancelled by the customer.
    case Error = 500 // An internal error occurred. You may need to contact technical support.
}
```

Configuration Generator
-----------------------

The project includes a Python script `gen_config.py` that provides two main functionalities: configuration file generation and project-wide renaming operations.

### Generating Configuration Files

The configuration generator creates Swift configuration files for different API endpoints.

#### Using Configuration Files

1. **Create a sample configuration file:**
   ```bash
   python3 gen_config.py --create-sample-config
   ```
   
   This creates a `config.json` file with the following structure:
   ```json
   {
     "api_host": "https://sdk.api.example.com",
     "socket_host": "https://paymentpage.api.example.com",
   }
   ```
   
   Then edit `config.json` accordingly with specific config values.

2. **Generate configuration from file:**
   ```bash
   python3 gen_config.py --config config.json
   ```
   
   This generates Swift configuration files in the `mobileSDK.Facade/mobileSDK.Facade/Sources/Generated` directory:
   - `AppConfig.swift` - Main configuration with API endpoints
   - `ConfigIndex.swift` - Unified access point for all configurations

3. **Custom output directory:**
   ```bash
   python3 gen_config.py --config config.json --output-dir custom/path
   ```

### Project Renaming

The script can rename all occurrences of the original project name throughout the codebase, including file names, folder names, and content within files.

#### Using Rename Configuration

1. **Create a sample rename configuration:**
   ```bash
   python3 gen_config.py --create-sample-rename-config
   ```
   
   This creates a `rename_config.json` file with comprehensive renaming options:
   ```json
   {
     "merchant_name": "YourBrandName",
     "project_root": ".",
     "exclude_dirs": [".git", ".build", "node_modules", ".idea", ".vscode"],
     "exclude_files": [".DS_Store", ".gitignore", "rename_config.json"],
     "file_extensions": [".swift", ".h", ".m", ".json", ".plist", ".md"],
     "files_without_extension": ["Podfile", "Fastfile"],
	 "dry_run": true,
     "case_sensitive": false
   }
   ```

2. **Test changes with dry run** (modify `dry_run: true` in config):
   ```bash
   python3 gen_config.py --rename-config rename_config.json
   ```

2. **Run actual changes** (modify `dry_run: false` in config):
   ```bash
   python3 gen_config.py --rename-config rename_config.json
   ```

#### Rename Configuration Options

- **merchant_name**: The new name to replace "ecommpay" throughout the project
- **project_root**: Root directory for the renaming operation (default: current directory)
- **exclude_dirs**: Directories to ignore during renaming
- **exclude_files**: Specific files to exclude from processing
- **file_extensions**: File types to process for content renaming
- **files_without_extension**: Specific files without extensions to process
- **dry_run**: Test mode without making actual changes
- **case_sensitive**: 
  - `false` (recommended): Preserves original case patterns and matches case-insensitively
  - `true`: Performs exact case matching only

#### What Gets Renamed

The script performs intelligent renaming across multiple case variants:
- **Original**: ecommpay → YourBrand
- **PascalCase**: Ecommpay → YourBrand  
- **camelCase**: ecommpay → yourBrand
- **UPPERCASE**: ECOMMPAY → YOURBRAND
- **lowercase**: ecommpay → yourbrand
- **snake_case**: ecommpay → your_brand
- **kebab-case**: ecommpay → your-brand

Examples of transformations:
- `ecommpaySDK` → `YourBrandSDK`
- `EcommpayManager` → `YourBrandManager`
- `ECOMMPAY_API_KEY` → `YOURBRAND_API_KEY`
- `ecommpaySDK.framework` → `YourBrandSDK.framework`

The script processes:
1. **File and folder names** containing the original name
2. **Content within files** (code, documentation, configuration files)
3. **Various file types** including Swift, Objective-C, JSON, Plist, Markdown, and build files

#### Safety Features

- Excludes version control directories (`.git`) and build artifacts
- Preserves original case patterns when `case_sensitive: false`
- Provides detailed operation summary with statistics
- Handles binary files safely by skipping them
- Processes files in order to avoid path conflicts during renaming
