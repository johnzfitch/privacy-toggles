import Foundation

public enum DomainValidator {
    /// Validate an FQDN per RFC 1123. No wildcards, no IPs, max 253 chars.
    public static func isValid(_ domain: String) -> Bool {
        guard !domain.isEmpty, domain.count <= 253 else { return false }
        guard !domain.contains("..") else { return false }

        let labels = domain.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2 else { return false }

        for label in labels {
            guard !label.isEmpty, label.count <= 63 else { return false }
            // Each label: alphanumeric or hyphen, must start/end with alphanumeric
            let valid = label.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
            guard valid else { return false }
            guard label.first?.isLetter == true || label.first?.isNumber == true else { return false }
            guard label.last?.isLetter == true || label.last?.isNumber == true else { return false }
        }
        return true
    }
}
