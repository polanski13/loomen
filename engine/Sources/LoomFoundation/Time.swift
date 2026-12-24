public typealias TimeInterval = Double

public struct Date: Hashable, Comparable, Sendable {
    public static let timeIntervalBetween1970AndReferenceDate: Double = 978_307_200

    public var timeIntervalSinceReferenceDate: Double

    public init() { self.init(timeIntervalSince1970: Host.now) }
    public init(timeIntervalSinceReferenceDate seconds: Double) { timeIntervalSinceReferenceDate = seconds }
    public init(timeIntervalSince1970 seconds: Double) { timeIntervalSinceReferenceDate = seconds - Self.timeIntervalBetween1970AndReferenceDate }

    public var timeIntervalSince1970: Double { timeIntervalSinceReferenceDate + Self.timeIntervalBetween1970AndReferenceDate }
    public var timeIntervalSinceNow: Double { timeIntervalSince(Date()) }

    public func timeIntervalSince(_ other: Date) -> Double { timeIntervalSinceReferenceDate - other.timeIntervalSinceReferenceDate }
    public func addingTimeInterval(_ seconds: Double) -> Date { Date(timeIntervalSinceReferenceDate: timeIntervalSinceReferenceDate + seconds) }

    public static func < (left: Date, right: Date) -> Bool { left.timeIntervalSinceReferenceDate < right.timeIntervalSinceReferenceDate }
}

public struct DateInterval: Hashable, Sendable {
    public var start: Date
    public var end: Date
}

public struct TimeZone: Hashable, Sendable {
    public static let autoupdatingCurrent = TimeZone.current
    public static let current = Host.text(.zone).flatMap { TimeZone(identifier: $0) } ?? TimeZone(offset: 0)
    public static let gmt = TimeZone(offset: 0)

    public let identifier: String
    private let fixed: Int?

    private init(offset: Int) {
        fixed = offset
        let minutes = abs(offset) / 60
        identifier = offset == 0 ? "GMT" : "GMT\(offset < 0 ? "-" : "+")\(Digits.padded(minutes / 60, 2))\(Digits.padded(minutes % 60, 2))"
    }

    private init(named name: String) {
        identifier = name
        fixed = nil
    }

    public init?(secondsFromGMT seconds: Int) {
        guard abs(seconds) <= 18 * 3600 else { return nil }
        self.init(offset: seconds)
    }

    public init?(identifier: String) {
        if identifier == "GMT" || identifier == "UTC" {
            self.init(offset: 0)
        } else {
            guard Host.zoneOffset(identifier, at: 0) != nil else { return nil }
            self.init(named: identifier)
        }
    }

    public func secondsFromGMT(for date: Date = Date()) -> Int { fixed ?? Host.zoneOffset(identifier, at: date.timeIntervalSince1970.rounded(.down)) ?? 0 }
}

public struct DateComponents: Hashable, Sendable {
    public var year: Int?, month: Int?, weekOfMonth: Int?, day: Int?, hour: Int?, minute: Int?, second: Int?, weekday: Int?

    public init(year: Int? = nil, month: Int? = nil, day: Int? = nil, hour: Int? = nil, minute: Int? = nil, second: Int? = nil) {
        self.year = year
        self.month = month
        self.day = day
        self.hour = hour
        self.minute = minute
        self.second = second
    }

    public func value(for component: Calendar.Component) -> Int? {
        switch component {
        case .year: return year
        case .month: return month
        case .weekOfMonth: return weekOfMonth
        case .day: return day
        case .hour: return hour
        case .minute: return minute
        case .second: return second
        case .weekday: return weekday
        }
    }

    fileprivate mutating func set(_ value: Int, for component: Calendar.Component) {
        switch component {
        case .year: year = value
        case .month: month = value
        case .weekOfMonth: weekOfMonth = value
        case .day: day = value
        case .hour: hour = value
        case .minute: minute = value
        case .second: second = value
        case .weekday: weekday = value
        }
    }
}

enum CivilDay {
    private static let firstGregorian = -141_427

    static func number(year: Int, month: Int, day: Int) -> Int {
        let carried = month - 1, year = year + floorDivide(carried, 12), month = carried - floorDivide(carried, 12) * 12 + 1
        let gregorian = count(year, month, day, gregorian: true)
        return gregorian >= firstGregorian ? gregorian : count(year, month, day, gregorian: false)
    }

    static func date(_ number: Int) -> (year: Int, month: Int, day: Int) {
        let gregorian = number >= firstGregorian
        let shifted = number + (gregorian ? 719_468 : 719_470)
        let cycle = gregorian ? 146_097 : 1461, years = gregorian ? 400 : 4
        let era = floorDivide(shifted, cycle), dayOfEra = shifted - era * cycle
        let yearOfEra = gregorian ? (dayOfEra - dayOfEra / 1460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365 : (dayOfEra - dayOfEra / 1460) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - (gregorian ? yearOfEra / 100 : 0))
        let index = (5 * dayOfYear + 2) / 153, month = index < 10 ? index + 3 : index - 9
        return (yearOfEra + era * years + (month <= 2 ? 1 : 0), month, dayOfYear - (153 * index + 2) / 5 + 1)
    }

    static func length(year: Int, month: Int) -> Int { number(year: year, month: month + 1, day: 1) - number(year: year, month: month, day: 1) }

    static func floorDivide(_ value: Int, _ divisor: Int) -> Int { value >= 0 ? value / divisor : -((divisor - 1 - value) / divisor) }

    private static func count(_ year: Int, _ month: Int, _ day: Int, gregorian: Bool) -> Int {
        let shifted = month <= 2 ? year - 1 : year
        let dayOfYear = (153 * (month > 2 ? month - 3 : month + 9) + 2) / 5
        let leaps = floorDivide(shifted, 4) - (gregorian ? floorDivide(shifted, 100) - floorDivide(shifted, 400) : 0)
        return shifted * 365 + leaps + dayOfYear + day - 1 - (gregorian ? 719_468 : 719_470)
    }
}

public struct Calendar: Hashable, Sendable {
    public enum Identifier: Sendable { case gregorian, iso8601 }
    public enum Component: Hashable, Sendable { case year, month, weekOfMonth, day, hour, minute, second, weekday }

    public static var current: Calendar { Calendar(identifier: .gregorian) }

    public let identifier: Identifier
    public var timeZone = TimeZone.current
    public var locale: Locale?

    public init(identifier: Identifier) { self.identifier = identifier }

    private func split(_ date: Date) -> (day: Int, second: Int) {
        let whole = date.timeIntervalSince1970.rounded(.down)
        let seconds = whole + Double(timeZone.secondsFromGMT(for: date)), day = (seconds / 86_400).rounded(.down)
        return (Int(day), Int(seconds - day * 86_400))
    }

    private func moment(day: Int, second: Double, later: Bool = false) -> Date {
        let local = Double(day) * 86_400 + second
        if later {
            let after = timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: local + 86_400)), last = Date(timeIntervalSince1970: local - Double(after))
            if timeZone.secondsFromGMT(for: last) == after { return last }
        }
        let before = timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: local - 86_400))
        let candidate = Date(timeIntervalSince1970: local - Double(before))
        let offset = timeZone.secondsFromGMT(for: candidate)
        guard offset != before else { return candidate }
        let shifted = Date(timeIntervalSince1970: local - Double(offset))
        return timeZone.secondsFromGMT(for: shifted) == offset ? shifted : candidate
    }

    public func dateComponents(_ wanted: Set<Component>, from date: Date) -> DateComponents {
        let (number, second) = split(date), day = CivilDay.date(number)
        var parts = DateComponents()
        for component in wanted {
            switch component {
            case .year: parts.year = day.year
            case .month: parts.month = day.month
            case .day: parts.day = day.day
            case .hour: parts.hour = second / 3600
            case .minute: parts.minute = second / 60 % 60
            case .second: parts.second = second % 60
            case .weekday: parts.weekday = number + 4 - CivilDay.floorDivide(number + 4, 7) * 7 + 1
            case .weekOfMonth: preconditionFailure("a week of the month depends on the region")
            }
        }
        return parts
    }

    public func component(_ component: Component, from date: Date) -> Int { dateComponents([component], from: date).value(for: component) ?? 0 }

    public func date(from parts: DateComponents) -> Date? {
        let day = CivilDay.number(year: parts.year ?? 1, month: parts.month ?? 1, day: parts.day ?? 1)
        return moment(day: day, second: Double((parts.hour ?? 0) * 3600 + (parts.minute ?? 0) * 60 + (parts.second ?? 0)))
    }

    public func startOfDay(for date: Date) -> Date { moment(day: split(date).day, second: 0) }
    public func isDate(_ date: Date, inSameDayAs other: Date) -> Bool { split(date).day == split(other).day }

    public enum WholePart: Sendable { case day }
    public enum LargerPart: Sendable { case year }

    public func dateInterval(of part: WholePart, for date: Date) -> DateInterval? {
        let day = split(date).day
        return DateInterval(start: moment(day: day, second: 0), end: moment(day: day + 1, second: 0))
    }

    public func ordinality(of part: WholePart, in larger: LargerPart, for date: Date) -> Int? {
        let day = split(date).day
        return day - CivilDay.number(year: CivilDay.date(day).year, month: 1, day: 1) + 1
    }

    public func date(byAdding component: Component, value: Int, to date: Date) -> Date? {
        let fraction = date.timeIntervalSince1970 - date.timeIntervalSince1970.rounded(.down)
        let (number, second) = split(date), later = value < 0
        guard value != 0 else { return date }
        switch component {
        case .second: return date.addingTimeInterval(Double(value))
        case .minute: return date.addingTimeInterval(Double(value) * 60)
        case .hour: return date.addingTimeInterval(Double(value) * 3600)
        case .day, .weekday: return moment(day: number + value, second: Double(second) + fraction, later: later)
        case .weekOfMonth: return moment(day: number + value * 7, second: Double(second) + fraction, later: later)
        case .month, .year:
            let day = CivilDay.date(number), months = day.year * 12 + day.month - 1 + value * (component == .year ? 12 : 1)
            let year = CivilDay.floorDivide(months, 12), month = months - year * 12 + 1
            let target = CivilDay.number(year: year, month: month, day: min(day.day, CivilDay.length(year: year, month: month)))
            return moment(day: target, second: Double(second) + fraction, later: later)
        }
    }

    public func dateComponents(_ wanted: Set<Component>, from start: Date, to end: Date) -> DateComponents {
        var parts = DateComponents(), cursor = start
        let lengths: [(Component, Double)] = [(.year, 31_556_952), (.month, 2_629_746), (.weekOfMonth, 604_800), (.day, 86_400), (.hour, 3600), (.minute, 60), (.second, 1)]
        for (component, length) in lengths where wanted.contains(component) {
            let sign = end < start ? -1 : 1
            var amount = Int((end.timeIntervalSince(cursor) / length).rounded(.towardZero)) + sign
            while amount != 0, let reached = date(byAdding: component, value: amount, to: cursor), sign > 0 ? reached > end : reached < end { amount -= sign }
            if amount * sign < 0 { amount = 0 }
            cursor = date(byAdding: component, value: amount, to: cursor) ?? cursor
            parts.set(amount, for: component)
        }
        return parts
    }
}
