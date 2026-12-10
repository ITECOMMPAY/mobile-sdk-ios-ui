import Contacts
import PassKit

struct ApplePayCustomerFields {
    private struct ContactField {
        let name: String
        let group: PKContactField
        let value: KeyPath<PKContact, String?>
        var billingAddressKey: String? = nil
        var validationGroup: ApplePayCustomerData? = nil

        func read(from contact: PKContact) -> String? {
            let value = contact[keyPath: value]?.trimmingCharacters(in: .whitespacesAndNewlines)
            return group == .phoneNumber ? value?.filter { $0.isASCII && $0.isNumber } : value
        }
    }

    private static let supportedFields = [
        ContactField(name: "first_name", group: .name, value: \.name?.givenName),
        ContactField(name: "middle_name", group: .name, value: \.name?.middleName),
        ContactField(name: "last_name", group: .name, value: \.name?.familyName),
        ContactField(name: "phone", group: .phoneNumber, value: \.phoneNumber?.stringValue, validationGroup: .phone),
        ContactField(name: "email", group: .emailAddress, value: \.emailAddress, validationGroup: .email),
        ContactField(name: "billing_postal", group: .postalAddress, value: \.postalAddress?.postalCode, billingAddressKey: CNPostalAddressPostalCodeKey),
        ContactField(name: "billing_country", group: .postalAddress, value: \.postalAddress?.isoCountryCode, billingAddressKey: CNPostalAddressISOCountryCodeKey),
        ContactField(name: "billing_region", group: .postalAddress, value: \.postalAddress?.state, billingAddressKey: CNPostalAddressStateKey),
        ContactField(name: "billing_city", group: .postalAddress, value: \.postalAddress?.city, billingAddressKey: CNPostalAddressCityKey),
        ContactField(name: "billing_address", group: .postalAddress, value: \.postalAddress?.street, billingAddressKey: CNPostalAddressStreetKey)
    ]

    private let configuredFields: [CustomerField]
    private let contactFields: [ContactField]
    private let collectedNames: Set<String>
    private let requestedGroups: Set<PKContactField>
    private let validateCustomerData: (String, ApplePayCustomerData) -> Bool

    init(options: PaymentOptions, method: PaymentMethod, request: PKPaymentRequest? = nil) {
        let configuredFields = method.methodCustomerFields
        let requestedGroups = Set(options.applePayRequestedCustomerData.map(\.contactField))
            .union(request?.requiredBillingContactFields ?? [])
        let hiddenNames = Set(configuredFields.hiddenFields.map(\.name))
        let requiredNames = Set(configuredFields.filter { !$0.isOptional }.map(\.name))
        let contactFields = Self.supportedFields.filter {
            !hiddenNames.contains($0.name) && (requiredNames.contains($0.name) || requestedGroups.contains($0.group))
        }

        self.configuredFields = configuredFields
        self.contactFields = contactFields
        collectedNames = Set(contactFields.map(\.name))
        self.requestedGroups = requestedGroups.intersection(contactFields.map(\.group))
        validateCustomerData = options.isValidApplePayCustomerData
    }

    var requiredBillingContactFields: Set<PKContactField> {
        Set(contactFields.map(\.group))
    }

    var manualFields: [CustomerField] {
        configuredFields.visibleCustomerFields.filter { !collectedNames.contains($0.name) }
    }

    func mergedValues(
        contact: PKContact?,
        formValues: [FieldValue],
        additionalFields: [AdditionalField]
    ) -> [FieldValue] {
        let allowedNames = collectedNames.union(configuredFields.map(\.name))
        var values: [String: String] = [:]

        for field in additionalFields where allowedNames.contains(field.name) {
            let value = field.value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.isEmpty {
                values[field.name] = value
            }
        }
        for field in formValues where allowedNames.contains(field.name) {
            let value = field.value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.isEmpty {
                values[field.name] = value
            }
        }
        if let contact {
            for field in contactFields {
                if let value = field.read(from: contact), !value.isEmpty {
                    values[field.name] = value
                }
            }
        }

        return values.keys.sorted().compactMap { name in
            values[name].map { FieldValue(name: name, value: $0) }
        }
    }

    func validationErrors(for values: [FieldValue]) -> [Error] {
        let valuesByName = Dictionary(uniqueKeysWithValues: values.map { ($0.name, $0.value) })
        var invalidGroups = requestedGroups.subtracting(contactFields.compactMap {
            valuesByName[$0.name] == nil ? nil : $0.group
        })
        var invalidBillingKeys = Set<String>()

        for field in contactFields {
            let configuredField = configuredFields.first { $0.name == field.name }
            let isInvalid: Bool
            if let value = valuesByName[field.name] {
                if let validate = configuredField?.validationMethod {
                    isInvalid = !validate(value)
                } else if let group = field.validationGroup {
                    isInvalid = !validateCustomerData(value, group)
                } else {
                    isInvalid = false
                }
            } else {
                isInvalid = configuredField?.isOptional == false
            }
            guard isInvalid else { continue }
            if let key = field.billingAddressKey {
                invalidBillingKeys.insert(key)
            } else {
                invalidGroups.insert(field.group)
            }
        }

        if invalidGroups.remove(.postalAddress) != nil, invalidBillingKeys.isEmpty {
            invalidBillingKeys.insert(CNPostalAddressStreetKey)
        }
        let contactErrors = invalidGroups.map {
            PKPaymentRequest.paymentContactInvalidError(withContactField: $0, localizedDescription: nil)
        }
        let billingErrors = invalidBillingKeys.map {
            PKPaymentRequest.paymentBillingAddressInvalidError(withKey: $0, localizedDescription: nil)
        }
        return contactErrors + billingErrors
    }
}

private extension ApplePayCustomerData {
    var contactField: PKContactField {
        switch self {
        case .name: return .name
        case .phone: return .phoneNumber
        case .email: return .emailAddress
        case .billingAddress: return .postalAddress
        }
    }
}
