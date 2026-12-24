#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

struct Dice: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9e37_79b9_7f4a_7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
        z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
        return z ^ (z >> 31)
    }
    mutating func below(_ limit: Int) -> Int { Int(next() % UInt64(limit)) }
    mutating func pick<T>(_ list: [T]) -> T { list[below(list.count)] }
    mutating func unit() -> Double { Double(next() >> 11) / 9_007_199_254_740_992 }
}

var dice = Dice(state: 2026)
let rounds = 20_000

func shown(_ text: String) -> String {
    var out = ""
    for scalar in text.unicodeScalars {
        if scalar.value >= 0x21, scalar.value < 0x7f, scalar != "\\" { out.unicodeScalars.append(scalar) } else { out += "\\" + String(scalar.value, radix: 16) + ";" }
    }
    return out.isEmpty ? "<empty>" : out
}
func shown(_ text: String?) -> String { text.map { shown($0) } ?? "nil" }
func shown(_ list: [String]) -> String { "[" + list.map { shown($0) }.joined(separator: " | ") + "]" }
func shown(_ range: NSRange) -> String { range.location == NSNotFound ? "none" : "\(range.location)+\(range.length)" }
func shown(_ range: Range<String.Index>?, in text: String) -> String {
    guard let range else { return "none" }
    return "\(text.utf8.distance(from: text.startIndex, to: range.lowerBound))+\(text.utf8.distance(from: range.lowerBound, to: range.upperBound))"
}
func shown(_ date: Date?) -> String { date.map { String(Int64(($0.timeIntervalSince1970 * 1000).rounded())) } ?? "nil" }
func line(_ kind: String, _ input: String, _ result: String) { print(kind, input, result, separator: "\t") }

let sets: [(String, CharacterSet)] = [("whitespaceNewlines", .whitespacesAndNewlines), ("whitespace", .whitespaces), ("newlines", .newlines), ("alphanumerics", .alphanumerics),
                                      ("digits", .decimalDigits), ("letters", .letters), ("urlHost", .urlHostAllowed), ("urlPath", .urlPathAllowed), ("urlQuery", .urlQueryAllowed), ("urlFragment", .urlFragmentAllowed)]

func members() {
    for (name, set) in sets {
        var start: UInt32?
        for value in UInt32(0)...0x110000 {
            let inside = Unicode.Scalar(value).map { ($0.properties.age?.major ?? 99) < 16 && !(0x17000..<0x18d80).contains(value) && set.contains($0) } ?? false
            if inside, start == nil { start = value }
            if !inside, let from = start { line("set", name, String(from, radix: 16) + "-" + String(value - 1, radix: 16)); start = nil }
        }
    }
}

let plain = ["a", "b", "A", "B", "c", " ", " ", "\n", "\t", "1", "0", ".", ",", "-", "é", "É", "п", "П", "ж", "ß", "İ", "ı", "日", "🙂", "\u{a0}", "/", "%", "&", "=", "?", "#", "_"]
let marks = ["e\u{301}", "e", "u\u{308}", "👍", "👍\u{1F3FD}", "👩\u{200D}💻", "🇺🇸", "\r\n", "\r", "\u{2028}", "\u{200B}", "ﬁ", "각", "ñ"]
func text(_ limit: Int) -> String {
    let pool = dice.below(3) == 0 ? plain + marks : plain
    var out = ""
    for _ in 0..<dice.below(limit + 1) { out += dice.pick(pool) }
    return out
}
func needle(in source: String) -> String {
    if dice.below(4) == 0 || source.isEmpty { return text(2) }
    let list = Array(source), start = dice.below(list.count)
    return String(list[start..<min(list.count, start + 1 + dice.below(2))])
}

func strings() {
    for _ in 0..<rounds {
        let source = text(12), target = needle(in: source), other = text(2), input = shown(source) + " " + shown(target)
        for (name, set) in sets.prefix(6) { line("trim", name + " " + shown(source), shown(source.trimmingCharacters(in: set))) }
        line("trimChosen", input, shown(source.trimmingCharacters(in: CharacterSet(charactersIn: target))))
        if !target.isEmpty {
            line("range", input, shown(source.range(of: target), in: source))
            line("rangeLiteral", input, shown(source.range(of: target, options: .literal), in: source))
            line("rangeBackwards", input, shown(source.range(of: target, options: [.backwards, .literal]), in: source))
            line("replace", input + " " + shown(other), shown(source.replacingOccurrences(of: target, with: other)))
            if target == "\n" || !target.contains(where: \.isNewline) { line("components", input, shown(source.components(separatedBy: target))) }
            line("contains", input, String(source.contains(target)))
            let wide = source as NSString
            line("nsRange", input, shown(wide.range(of: target, options: .literal)))
            line("nsLoose", input, shown(wide.range(of: target)))
            line("nsLooseBackwards", input, shown(wide.range(of: target, options: .backwards)))
            line("nsBackwards", input, shown(wide.range(of: target, options: [.literal, .backwards])))
        }
        line("componentsSet", input, shown(source.components(separatedBy: CharacterSet(charactersIn: target))))
        line("rangeOfCharacter", shown(source), shown(source.rangeOfCharacter(from: .whitespacesAndNewlines), in: source))
        line("compare", input, String(source.caseInsensitiveCompare(dice.below(2) == 0 ? source.uppercased() : target) == .orderedSame))
        line("percent", shown(source), shown(source.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)))
        line("percentPath", shown(source), shown(source.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)))
        line("capitalized", shown(source), shown(source.capitalized))
        line("length", shown(source), String((source as NSString).length))
    }
}

func bytes() {
    for _ in 0..<rounds {
        let list = (0..<dice.below(20)).map { _ in UInt8(truncatingIfNeeded: dice.next()) }, data = Data(list), encoded = data.base64EncodedString()
        line("base64", "\(list)", encoded)
        var broken = Array(encoded)
        if !broken.isEmpty, dice.below(2) == 0 { broken[dice.below(max(1, broken.count - 4))] = dice.pick(Array("A+/ \n-_z")) }
        if !broken.isEmpty, dice.below(4) == 0 { broken.removeLast() }
        line("base64Decode", shown(String(broken)), Data(base64Encoded: String(broken)).map { "\(Array($0))" } ?? "nil")
        let mixed = dice.below(2) == 0 ? Array(text(6).utf8) : list
        line("utf8", "\(mixed)", shown(String(data: Data(mixed), encoding: .utf8)))
        var copy = data
        if copy.count > 2 {
            let from = dice.below(copy.count - 1), slice = copy[from..<copy.count]
            line("slice", "\(list) \(from)", "\(slice.startIndex) \(slice.count) \(Array(slice)) \(slice == Data(list[from...]))")
            copy.replaceSubrange(from..<from + 1, with: [1, 2, 3])
            line("replaceBytes", "\(list) \(from)", "\(Array(copy))")
        }
    }
}

func numbers() {
    for round in 0..<rounds * 5 {
        var value = Double(bitPattern: dice.next())
        if round % 4 != 0 || !value.isFinite { value = (dice.unit() - 0.5) * [1, 10, 1000, 1e6, 1e12][dice.below(5)] }
        if round % 7 == 0 { value = (value * 8).rounded() / 8 }
        if abs(value) > 1e40 { value /= 1e280 }
        if abs(value) > 1e40 { value = 0.5 }
        let digits = dice.below(10)
        line("fixed", "\(value) \(digits)", String(format: "%.\(digits)f", value))
        let whole = Int(Int32(truncatingIfNeeded: dice.next()))
        line("hex", "\(whole)", String(format: "%06x", abs(whole)))
        line("padded", "\(whole) \(value)", String(format: "  %9.3f  %9.3f  %7d  %5d  ", value, value / 3, whole, whole % 1000))
    }
}

func json(_ depth: Int) -> Any {
    switch dice.below(depth > 3 ? 5 : 7) {
    case 0: return text(8)
    case 1: return dice.below(2) == 0
    case 2: return Int(Int32(truncatingIfNeeded: dice.next()))
    case 3: return (dice.unit() - 0.5) * [1, 1000, 1e9, 1e18, 1e-9][dice.below(5)]
    case 4: return NSNull()
    case 5: return (0..<dice.below(4)).map { _ in json(depth + 1) }
    default: return [String: Any]((0..<dice.below(4)).map { _ in (text(3), json(depth + 1)) }, uniquingKeysWith: { first, _ in first })
    }
}

func documents() {
    let letters = ["a", "b", "A", "B", "z", "1", "2", "10", "0", "_", " ", ".", "-", "$", "#", "é", "ж"]
    for round in 0..<rounds {
        let keys = Set((0..<6).map { _ in (0..<1 + dice.below(4)).map { _ in letters[dice.below(round % 4 == 0 ? letters.count : 15)] }.joined() }).sorted()
        let data = try? JSONSerialization.data(withJSONObject: [String: Any](uniqueKeysWithValues: keys.map { ($0, 1) }), options: .sortedKeys)
        line("keys", shown(keys), data.map { shown(String(decoding: $0, as: UTF8.self)) } ?? "failed")
    }
    for x in [0.1, 0.3, 1.5, 0.0001, 0.00001, 1e15, 1e16, 1e17, 1e21, 5e-324, 1.7976931348623157e308, -0.0, 99.99, 123456789012345680, 9.9999999999999995e22, 0.99999999999999989, 9999999999999999, 99999999999999990] {
        line("json", "\(x)", (try? JSONSerialization.data(withJSONObject: [x])).map { String(decoding: $0, as: UTF8.self) } ?? "failed")
    }
    for round in 0..<rounds {
        let data = try? JSONSerialization.data(withJSONObject: [json(0)], options: .sortedKeys)
        line("json", "\(round)", data.map { shown(String(decoding: $0, as: UTF8.self)) } ?? "failed")
    }
}

func addresses() {
    let schemes = ["https://", "http://", "tg://", "mailto:", "", "//", "a.b:", "1a:"], hosts = ["telegram.org", "t.me", "a.b.c", "", "user@host", "host:80", "[::1]", "name@mail.com", "a:b@c.d"], names = ["a", "b.txt", "c.tar.gz", ".", "d e", "ж", "%20", ".hidden", "x.", "a:b", "a@b"]
    for _ in 0..<rounds {
        let path = (0..<dice.below(5)).map { _ in "/" + dice.pick(names) }.joined()
        let full = dice.pick(schemes) + dice.pick(hosts) + path + (dice.below(3) == 0 ? "?q=1&w=2" : "") + (dice.below(4) == 0 ? "#part" : "")
        let link = URL(string: full)
        line("url", shown(full), "\(shown(link?.scheme)) \(shown(link?.host))")
        let file = URL(fileURLWithPath: "/root" + path + (dice.below(5) == 0 ? "/" : ""))
        line("filePath", shown(path), shown(file.path))
        line("fileName", shown(path), "\(shown(file.lastPathComponent)) \(shown(file.pathExtension))")
        line("fileParts", shown(path), shown(file.pathComponents))
        line("fileAppend", shown(path), "\(shown(file.appendingPathComponent("n.x").path)) \(shown(file.appendingPathExtension("bin").path))")
        line("fileParent", shown(path), "\(shown(file.deletingLastPathComponent().path)) \(shown(file.deletingPathExtension().path))")
        let up = path + (dice.below(2) == 0 ? "/.." : "/../q")
        line("fileStandard", shown(up), shown(URL(fileURLWithPath: "/root" + up).standardizedFileURL.path))
    }
}

func calendars() {
    let zones = ["GMT", "Europe/Moscow", "Europe/Warsaw", "America/New_York", "Asia/Kolkata", "Australia/Lord_Howe", "Pacific/Auckland", "America/Sao_Paulo", "Asia/Tehran", "Africa/Cairo"]
    let parts: [Calendar.Component] = [.year, .month, .day, .hour, .minute, .second, .weekday]
    let units: [Calendar.Component] = [.year, .month, .weekOfMonth, .day, .hour, .minute, .second], names = ["year", "month", "week", "day", "hour", "minute", "second"]
    for round in 0..<rounds {
        let zone = dice.pick(zones)
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: dice.pick(["en_US", "ru_RU", "de_DE", "ar_SA"]))
        calendar.timeZone = TimeZone(identifier: zone)!
        let span = round % 10 == 0 ? 6e10 : round % 3 == 0 ? 9e8 : 2e9
        let date = Date(timeIntervalSince1970: (dice.unit() * span * (round % 3 == 0 && round % 10 != 0 ? -1 : 1)).rounded()), other = date.addingTimeInterval(((dice.unit() - 0.5) * [1e3, 1e5, 1e7, 1e9][dice.below(4)]).rounded())
        let input = "\(zone) \(calendar.locale!.identifier) \(shown(date))"
        let split = calendar.dateComponents(Set(parts), from: date)
        line("split", input, parts.map { split.value(for: $0).map(String.init) ?? "nil" }.joined(separator: " "))
        line("join", input, shown(calendar.date(from: DateComponents(year: split.year, month: split.month, day: split.day, hour: split.hour, minute: split.minute, second: split.second))))
        let loose = DateComponents(year: 1990 + dice.below(60), month: dice.below(16) - 1, day: dice.below(40) - 3, hour: dice.below(30) - 3, minute: dice.below(80) - 10)
        line("loose", "\(zone) \(loose.year!)-\(loose.month!)-\(loose.day!) \(loose.hour!):\(loose.minute!)", shown(calendar.date(from: loose)))
        line("dayStart", input, shown(calendar.startOfDay(for: date)))
        line("sameDay", input + " " + shown(other), String(calendar.isDate(date, inSameDayAs: other)))
        let interval = calendar.dateInterval(of: .day, for: date)
        line("interval", input, "\(shown(interval?.start)) \(shown(interval?.end))")
        for (unit, name) in zip(units, names) {
            let step = dice.below(81) - 40
            guard date.timeIntervalSince1970 > 0 else { continue }
            line("adding", "\(name) \(step) " + input, shown(calendar.date(byAdding: unit, value: step, to: date)))
        }
        line("ordinality", input, "\(calendar.ordinality(of: .day, in: .year, for: date) ?? -1)")
        for wanted in [Set(units), [.day], [.month, .day], [.hour, .minute], [.year]] as [Set<Calendar.Component>] {
            let gap = calendar.dateComponents(wanted, from: date, to: other)
            line("gap", zip(units, names).filter { wanted.contains($0.0) }.map(\.1).joined(separator: ",") + " " + input + " " + shown(other), units.map { gap.value(for: $0).map(String.init) ?? "-" }.joined(separator: " "))
        }
    }
}

func clockChanges() {
    let units: [(String, Calendar.Component)] = [("year", .year), ("month", .month), ("week", .weekOfMonth), ("day", .day), ("hour", .hour)]
    for zone in ["Europe/Warsaw", "America/New_York", "Australia/Lord_Howe", "America/Sao_Paulo", "Asia/Tehran", "Africa/Cairo", "Europe/Moscow", "Pacific/Auckland"] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        for year in stride(from: 1996, through: 2036, by: 5) {
            let start = Double(year - 1970) * 31_556_952
            for day in 0..<366 {
                var low = start + Double(day) * 86_400, high = low + 86_400
                let before = calendar.timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: low))
                guard calendar.timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: high)) != before else { continue }
                while high - low > 1 {
                    let middle = ((low + high) / 2).rounded(.down)
                    if calendar.timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: middle)) == before { low = middle } else { high = middle }
                }
                for _ in 0..<40 {
                    let near = Date(timeIntervalSince1970: high + Double(dice.below(14_400) - 7200)), (name, unit) = dice.pick(units), step = dice.below(25) - 12
                    guard let far = calendar.date(byAdding: unit, value: step, to: near) else { continue }
                    line("changeAdding", "\(zone) \(name) \(step) \(shown(near))", shown(far))
                    line("changeBack", "\(zone) \(name) \(-step) \(shown(far))", shown(calendar.date(byAdding: unit, value: -step, to: far)))
                    line("changeDay", "\(zone) \(shown(near))", "\(shown(calendar.startOfDay(for: near))) \(shown(calendar.dateInterval(of: .day, for: near)?.end))")
                    let split = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: near)
                    line("changeSplit", "\(zone) \(shown(near))", "\(split.day!) \(split.hour!):\(split.minute!):\(split.second!)")
                    line("changeJoin", "\(zone) \(shown(near))", shown(calendar.date(from: split)))
                    line("changeLoose", "\(zone) \(split.year!)-\(split.month!)-\(split.day!) \(split.hour! + 1):\(split.minute!)", shown(calendar.date(from: DateComponents(year: split.year, month: split.month, day: split.day, hour: split.hour! + 1, minute: split.minute))))
                }
            }
        }
    }
}

func indexes() {
    for _ in 0..<rounds {
        var set = IndexSet(), input = ""
        for _ in 0..<dice.below(6) { let from = dice.below(30), to = from + dice.below(6); set.insert(integersIn: from..<to); input += "\(from)-\(to) " }
        line("indexSet", input, (0..<30).map { set.intersects(integersIn: $0..<$0 + 2) ? "1" : "0" }.joined())
    }
}

func shown(_ rect: CGRect) -> String { rect.isNull ? "null" : [rect.origin.x, rect.origin.y, rect.size.width, rect.size.height].map { String(Double($0)) }.joined(separator: " ") }

func rectangles() {
    func side(_ low: Int, _ high: Int) -> CGFloat { CGFloat(low * 2 + dice.below((high - low) * 2 + 1)) / 2 }
    func rect() -> CGRect { dice.below(40) == 0 ? .null : CGRect(x: side(-4, 4), y: side(-4, 4), width: side(-3, 5), height: side(-3, 5)) }
    for _ in 0..<rounds {
        let a = rect(), b = rect(), point = CGPoint(x: side(-5, 6), y: side(-5, 6)), input = shown(a) + " and " + shown(b)
        line("rectMeets", input, a.intersects(b) ? "1" : "0")
        line("rectBoth", input, shown(a.intersection(b)))
        line("rectUnion", input, shown(a.union(b)))
        line("rectHolds", input, (a.contains(b) ? "1" : "0") + (a.contains(point) ? "1" : "0") + (a.isEmpty ? "1" : "0") + " \(Double(point.x)) \(Double(point.y))")
        line("rectInset", input, shown(a.insetBy(dx: point.x, dy: point.y)))
        line("rectIntegral", input, shown(a.integral) + " " + shown(a.standardized) + " " + shown(a.offsetBy(dx: point.x, dy: point.y)))
    }
}

for (name, run) in [("rectangles", rectangles), ("members", members), ("strings", strings), ("bytes", bytes), ("numbers", numbers), ("documents", documents), ("addresses", addresses), ("calendars", calendars), ("clockChanges", clockChanges), ("indexes", indexes)] as [(String, () -> Void)] {
    dice = Dice(state: 2026)
    line("group", name, "")
    run()
}
