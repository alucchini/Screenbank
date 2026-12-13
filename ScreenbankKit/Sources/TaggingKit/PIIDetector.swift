import Foundation

/// Données personnelles détectées dans le texte (voir .claude/06-tagging-search.md).
public enum PIIKind: String, CaseIterable, Sendable {
    case email
    case phone
    case card

    public var label: String {
        switch self {
        case .email: "E-mail"
        case .phone: "Téléphone"
        case .card: "Carte bancaire"
        }
    }
}

public enum PIIDetector {
    /// Passages sensibles d'une ligne de texte. Une carte bancaire l'emporte sur un « téléphone » qui la chevauche.
    public static func matches(in text: String, kinds: Set<PIIKind> = Set(PIIKind.allCases)) -> [(kind: PIIKind, range: Range<String.Index>)] {
        var found: [(kind: PIIKind, range: Range<String.Index>)] = []
        if kinds.contains(.card) {
            for match in text.matches(of: /\d(?:[ -]?\d){12,18}/) {
                let digits = match.output.compactMap(\.wholeNumberValue)
                if (13...19).contains(digits.count), passesLuhn(digits) { found.append((.card, match.range)) }
            }
        }
        if kinds.contains(.email) {
            for match in text.matches(of: /[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/) {
                found.append((.email, match.range))
            }
        }
        if kinds.contains(.phone), let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.phoneNumber.rawValue) {
            for result in detector.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                guard let range = Range(result.range, in: text),
                      !found.contains(where: { $0.range.overlaps(range) })
                else { continue }
                found.append((.phone, range))
            }
        }
        return found
    }

    /// Contrôle de Luhn des numéros de carte.
    static func passesLuhn(_ digits: [Int]) -> Bool {
        var sum = 0
        for (index, digit) in digits.reversed().enumerated() {
            if index.isMultiple(of: 2) {
                sum += digit
            } else {
                let doubled = digit * 2
                sum += doubled > 9 ? doubled - 9 : doubled
            }
        }
        return sum.isMultiple(of: 10)
    }
}
