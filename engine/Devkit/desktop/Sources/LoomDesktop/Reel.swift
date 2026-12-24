import Foundation

struct Reel {
    static let most = 64
    private var plays: [String: Double] = [:]
    private var hot: (name: String, since: Double, seen: Int)?
    private var begun: [String: (since: Double, seen: Int)] = [:]
    var kept: Int { begun.count }

    mutating func play(_ name: String, at time: Double) { plays[name] = time }

    mutating func moment(_ name: String, lasting length: Double, at time: Double, turn: Int) -> Double? {
        guard length > 0 else { return nil }
        if name.hasPrefix("lottie:menu_") { return menu(name, length, time, turn) }
        if name.hasPrefix("lottie:") { return loose(name, length, time, turn) }
        guard name.contains(".lottie:") else { return time }
        guard let start = plays[name], time - start < length else { return nil }
        return max(0, time - start)
    }

    private mutating func menu(_ name: String, _ length: Double, _ time: Double, _ turn: Int) -> Double? {
        guard name.hasSuffix(":hot") else { return nil }
        let since = hot.flatMap { $0.name == name && $0.seen >= turn - 1 ? $0.since : nil } ?? time
        hot = (name, since, turn)
        return time - since < length ? max(0, time - since) : nil
    }

    private mutating func loose(_ name: String, _ length: Double, _ time: Double, _ turn: Int) -> Double? {
        let parts = name.split(separator: ":")
        if parts.contains("still") { return nil }
        let since = begun[name].flatMap { $0.seen >= turn - 1 ? $0.since : nil } ?? time
        if begun[name] == nil, begun.count >= Self.most { begun = begun.filter { $0.value.seen >= turn - 1 } }
        begun[name] = (since, turn)
        let passed = max(0, time - since)
        return parts.contains("once") ? min(passed, length * 0.999) : passed.truncatingRemainder(dividingBy: length)
    }
}
