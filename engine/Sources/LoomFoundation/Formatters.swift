public struct NSNumber: Hashable, Sendable {
    public let doubleValue: Double

    public init(value: Double) { doubleValue = value }
    public init(value: Int) { doubleValue = Double(value) }
    public init(value: Int64) { doubleValue = Double(value) }
}

public final class NumberFormatter {
    public enum Style: String, Sendable { case none, decimal, percent, currency }

    public var locale = Locale.current
    public var numberStyle = Style.none
    public var currencyCode: String?
    public var maximumFractionDigits: Int?
    public var minimumFractionDigits: Int?
    public var usesGroupingSeparator = true
    public var groupingSeparator: String? {
        get { customGroup ?? locale.groupingSeparator }
        set { customGroup = newValue }
    }
    public var decimalSeparator: String? { locale.decimalSeparator }

    private var customGroup: String?

    public init() {}

    public func string(from number: NSNumber) -> String? {
        var detail = "style=\(numberStyle.rawValue)"
        if let currencyCode { detail += ";currency=\(currencyCode)" }
        if let maximumFractionDigits { detail += ";max=\(maximumFractionDigits)" }
        if let minimumFractionDigits { detail += ";min=\(minimumFractionDigits)" }
        if !usesGroupingSeparator || numberStyle == .none { detail += ";plain=1" }
        if let customGroup { detail += ";group=\(customGroup)" }
        return Host.text(.number, locale: locale.identifier, detail: detail, value: number.doubleValue)
    }
}

public final class DateFormatter {
    public enum Style: String, Sendable { case none, short, medium, long, full }

    public var locale = Locale.current
    public var timeZone: TimeZone? = .current
    public var calendar: Calendar?
    public var dateStyle = Style.none { didSet { dateFormat = "" } }
    public var timeStyle = Style.none { didSet { dateFormat = "" } }
    public var dateFormat = ""
    public var doesRelativeDateFormatting = false

    public init() {}

    public func string(from date: Date) -> String {
        let zone = timeZone ?? .current, plain = calendar != nil ? ";gregorian=1" : ""
        let detail = dateFormat.isEmpty ? "date=\(dateStyle.rawValue);time=\(timeStyle.rawValue)" + (doesRelativeDateFormatting ? ";relative=1" : "") + plain : "pattern=" + dateFormat
        return Host.text(.date, locale: locale.identifier, zone: zone.identifier, detail: detail, value: date.timeIntervalSince1970) ?? ""
    }

    public static func dateFormat(fromTemplate template: String, options: Int, locale: Locale?) -> String? {
        Host.text(.template, locale: (locale ?? .current).identifier, detail: template)
    }
}

public final class ISO8601DateFormatter {
    public struct Options: OptionSet, Sendable {
        public static let withInternetDateTime = Options(rawValue: 1)
        public static let withFractionalSeconds = Options(rawValue: 2)

        public let rawValue: Int

        public init(rawValue: Int) { self.rawValue = rawValue }
    }

    public var timeZone = TimeZone.gmt
    public var formatOptions: Options = .withInternetDateTime

    public init() {}

    public func string(from date: Date) -> String {
        let milliseconds = (date.timeIntervalSince1970 * 1000).rounded(.down), fractional = formatOptions.contains(.withFractionalSeconds)
        let whole = Date(timeIntervalSince1970: (milliseconds / 1000).rounded(.down))
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: whole), offset = timeZone.secondsFromGMT(for: whole)
        let day = [Digits.padded(parts.year ?? 0, 4), Digits.padded(parts.month ?? 0, 2), Digits.padded(parts.day ?? 0, 2)].joined(separator: "-")
        let time = [parts.hour, parts.minute, parts.second].map { Digits.padded($0 ?? 0, 2) }.joined(separator: ":")
        let fraction = fractional ? "." + Digits.padded(Int(milliseconds - whole.timeIntervalSince1970 * 1000), 3) : ""
        let zone = offset == 0 ? "Z" : (offset < 0 ? "-" : "+") + Digits.padded(abs(offset) / 3600, 2) + ":" + Digits.padded(abs(offset) / 60 % 60, 2)
        return day + "T" + time + fraction + zone
    }
}

public enum ByteCountFormatter {
    public enum CountStyle: Sendable { case file }

    public static func string(fromByteCount count: Int64, countStyle: CountStyle) -> String {
        let units = ["byte", "kilobyte", "megabyte", "gigabyte", "terabyte", "petabyte"]
        var value = Double(count), index = 0
        while index < units.count - 1, value >= 1000 || (value * 10).rounded(.toNearestOrEven) >= 10_000 {
            value /= 1000
            index += 1
        }
        return Host.text(.units, locale: Locale.current.identifier, zone: "short", detail: "\(units[index])=\(value)") ?? "\(count)"
    }
}

extension Date {
    public struct RelativeFormatStyle: Sendable {
        public enum Field: String, Sendable { case year, month, week, day, hour, minute, second }
        public enum Presentation: Sendable { case numeric }
        public enum UnitsStyle: Sendable { case wide }
    }

    public struct AnchoredRelativeFormatStyle: Sendable {
        private let anchor: Date, field: RelativeFormatStyle.Field, locale: Locale, calendar: Calendar

        public init(anchor: Date, allowedFields: [RelativeFormatStyle.Field], presentation: RelativeFormatStyle.Presentation, unitsStyle: RelativeFormatStyle.UnitsStyle, locale: Locale, calendar: Calendar) {
            self.anchor = anchor
            field = allowedFields.first ?? .second
            self.locale = locale
            self.calendar = calendar
        }

        public func format(_ start: Date) -> String {
            let components: [RelativeFormatStyle.Field: Calendar.Component] = [.year: .year, .month: .month, .week: .weekOfMonth, .day: .day, .hour: .hour, .minute: .minute, .second: .second]
            let component = components[field] ?? .second
            let amount = calendar.dateComponents([component], from: start, to: anchor).value(for: component) ?? 0
            return Host.text(.relative, locale: locale.identifier, detail: field.rawValue, value: Double(amount)) ?? ""
        }
    }
}

extension Duration {
    public struct UnitsFormatStyle: Sendable {
        public enum Unit: Int, Sendable, CaseIterable { case days = 86_400, hours = 3600, minutes = 60, seconds = 1 }
        public enum Width: String, Sendable { case wide, narrow }

        fileprivate let allowed: Set<Unit>, width: Width
        fileprivate var locale = Locale.current

        public static func units(allowed: Set<Unit>, width: Width) -> UnitsFormatStyle { UnitsFormatStyle(allowed: allowed, width: width) }

        private init(allowed: Set<Unit>, width: Width) {
            self.allowed = allowed
            self.width = width
        }

        public func locale(_ locale: Locale) -> UnitsFormatStyle {
            var copy = self
            copy.locale = locale
            return copy
        }
    }

    public func formatted(_ style: UnitsFormatStyle) -> String {
        var rest = components.seconds, shown: [String] = []
        let names: [UnitsFormatStyle.Unit: String] = [.days: "day", .hours: "hour", .minutes: "minute", .seconds: "second"]
        for unit in UnitsFormatStyle.Unit.allCases where style.allowed.contains(unit) {
            let length = Int64(unit.rawValue), amount = rest / length
            rest %= length
            if amount > 0 || (unit == .seconds && shown.isEmpty) { shown.append("\(names[unit] ?? "")=\(amount)") }
        }
        return Host.text(.units, locale: style.locale.identifier, zone: style.width.rawValue, detail: shown.joined(separator: ";")) ?? ""
    }
}
