struct Memo<Value> {
    private var known: [String: Value] = [:]
    private let most: Int
    private let make: (String) -> Value

    init(_ most: Int, _ make: @escaping (String) -> Value) { (self.most, self.make) = (most, make) }

    var count: Int { known.count }

    mutating func callAsFunction(_ name: String) -> Value {
        if let value = known[name] { return value }
        if known.count >= most { known = [:] }
        let value = make(name)
        known[name] = value
        return value
    }
}

struct Person: Equatable {
    let tone: Int
    let initials: String
    let letters: Double?

    init(_ name: String) {
        let parts = name.split(separator: ":"), known = parts.count > 1 && (parts[0] == "avatar" || parts[0] == "peer")
        tone = Painter.tone(name)
        initials = known ? parts[1].split(separator: " ").prefix(2).compactMap { $0.first }.map(String.init).joined().uppercased() : ""
        letters = Painter.after("letters", parts).flatMap { Double(String($0)) }
    }
}
