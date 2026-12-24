struct Quake {
    private static let sweep = 0.04, sweeps = 8, reach = 3.0
    private var start: Double?

    mutating func offset(at time: Double) -> Double? {
        let start = start ?? time
        self.start = start
        let passed = max(0, time - start) / Self.sweep
        guard passed < Double(Self.sweeps) else { return nil }
        let turn = passed.truncatingRemainder(dividingBy: 2)
        return ((turn < 1 ? turn : 2 - turn) * 2 - 1) * Self.reach
    }
}

extension Screen {
    func shake(_ id: String) -> Bool {
        guard let shown = runtime.root.first({ $0.style.id == id })?.renderObject as? Shown else { return false }
        shown.quake = Quake()
        return true
    }
}
