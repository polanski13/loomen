public struct Locale: Hashable, Sendable {
    public struct Region: Hashable, Sendable {
        public static let unitedStates = Region(identifier: "US")
        public let identifier: String
    }

    public struct Language: Hashable, Sendable {
        public let maximalIdentifier: String
        public let region: Region?

        public init(identifier: String) {
            maximalIdentifier = Locale(identifier: identifier).name("maximal", "") ?? identifier
            region = Locale(identifier: maximalIdentifier).region
        }
    }

    public struct Components: Sendable {
        public enum MeasurementSystem: Sendable { case us, uk, metric }

        public let measurementSystem: MeasurementSystem?

        public init(identifier: String) {
            switch identifier.split(separator: "@").dropFirst().first?.split(separator: ";").first(where: { $0.hasPrefix("measure=") || $0.hasPrefix("ms=") })?.split(separator: "=").last {
            case "ussystem": measurementSystem = .us
            case "uksystem": measurementSystem = .uk
            case "metric": measurementSystem = .metric
            default: measurementSystem = nil
            }
        }
    }

    public static let current = Locale(identifier: Host.text(.locale) ?? "en_US")
    public static var autoupdatingCurrent: Locale { current }

    public let identifier: String

    public init(identifier: String) { self.identifier = identifier }

    public var region: Region? { name("regionOf", "").map { Region(identifier: $0) } }
    public var language: Language { Language(identifier: identifier) }
    public var decimalSeparator: String? { Host.text(.symbols, locale: identifier, detail: "decimal") }
    public var groupingSeparator: String? { Host.text(.symbols, locale: identifier, detail: "group") }

    public func localizedString(forCurrencyCode code: String) -> String? { name("currency", code) }
    public func localizedString(forRegionCode code: String) -> String? { name("region", code) }
    public func localizedString(forLanguageCode code: String) -> String? { name("language", code) }
    public func localizedString(forScriptCode code: String) -> String? { name("script", code) }
    public func localizedString(forIdentifier code: String) -> String? { name("language", code) }

    private func name(_ kind: String, _ code: String) -> String? {
        Host.text(.name, locale: identifier, zone: kind, detail: code).flatMap { $0.isEmpty ? nil : $0 }
    }
}
