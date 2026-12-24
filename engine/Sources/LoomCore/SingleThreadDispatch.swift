#if !canImport(Dispatch)
import Foundation

public struct DispatchTime: Comparable {
    public let uptimeNanoseconds: UInt64

    public init(uptimeNanoseconds: UInt64) { self.uptimeNanoseconds = uptimeNanoseconds }

    public static func now() -> DispatchTime {
        DispatchTime(uptimeNanoseconds: UInt64(max(0, ProcessInfo.processInfo.systemUptime) * 1_000_000_000))
    }

    public static func < (a: DispatchTime, b: DispatchTime) -> Bool { a.uptimeNanoseconds < b.uptimeNanoseconds }

    public static func + (time: DispatchTime, seconds: Double) -> DispatchTime {
        let moved = Double(time.uptimeNanoseconds) + (seconds.isFinite ? seconds : 0) * 1_000_000_000
        return DispatchTime(uptimeNanoseconds: UInt64(min(max(0, moved), 9e18)))
    }

    public static func + (time: DispatchTime, interval: DispatchTimeInterval) -> DispatchTime { time + interval.seconds }
}

public enum DispatchTimeInterval {
    case seconds(Int), milliseconds(Int), microseconds(Int), nanoseconds(Int), never

    var seconds: Double {
        switch self {
        case let .seconds(count): return Double(count)
        case let .milliseconds(count): return Double(count) / 1000
        case let .microseconds(count): return Double(count) / 1_000_000
        case let .nanoseconds(count): return Double(count) / 1_000_000_000
        case .never: return 1e9
        }
    }
}

public struct DispatchQoS {
    public static let utility = DispatchQoS(), userInitiated = DispatchQoS(), background = DispatchQoS(), userInteractive = DispatchQoS()
}

public final class DispatchWorkItem {
    private var work: (() -> Void)?

    public init(block: @escaping () -> Void) { work = block }

    public var isCancelled: Bool { work == nil }

    public func cancel() { work = nil }

    public func perform() { work?() }
}

public final class DispatchQueue {
    public static let main = DispatchQueue()

    private struct Job {
        let time: DispatchTime
        let order: UInt64
        let run: () -> Void
    }

    private var jobs: [Job] = []
    private var order: UInt64 = 0

    private init() {}

    public convenience init(label: String, qos: DispatchQoS = .utility) { self.init() }

    public static func global(qos: DispatchQoS = .utility) -> DispatchQueue { DispatchQueue() }

    public static func concurrentPerform(iterations: Int, execute work: (Int) -> Void) {
        for index in 0..<max(0, iterations) { work(index) }
    }

    public func async(execute work: @escaping () -> Void) {
        Self.main.push(DispatchTime(uptimeNanoseconds: 0), work)
    }

    public func asyncAfter(deadline: DispatchTime, execute work: @escaping () -> Void) {
        Self.main.push(deadline, work)
    }

    public func asyncAfter(deadline: DispatchTime, execute item: DispatchWorkItem) {
        Self.main.push(deadline, item.perform)
    }

    private func push(_ time: DispatchTime, _ run: @escaping () -> Void) {
        order &+= 1
        let job = Job(time: time, order: order, run: run)
        let place = jobs.firstIndex { time < $0.time } ?? jobs.endIndex
        jobs.insert(job, at: place)
    }

    @discardableResult
    public func drain() -> Double? {
        let last = order
        let now = DispatchTime.now()
        while let place = jobs.firstIndex(where: { $0.order <= last }), !(now < jobs[place].time) {
            jobs.remove(at: place).run()
        }
        guard let next = jobs.first else { return nil }
        let after = DispatchTime.now().uptimeNanoseconds
        return next.time.uptimeNanoseconds <= after ? 0 : Double(next.time.uptimeNanoseconds - after) / 1_000_000_000
    }
}

public final class DispatchSourceTimer {
    private var handler: (() -> Void)?
    private var deadline: DispatchTime?
    private var interval: Double?
    private var running = false
    private var generation = 0

    init() {}

    public func setEventHandler(handler: (() -> Void)?) { self.handler = handler }

    public func schedule(deadline: DispatchTime, repeating interval: Double, leeway: DispatchTimeInterval = .nanoseconds(0)) {
        set(deadline, interval)
    }

    public func schedule(deadline: DispatchTime, repeating interval: DispatchTimeInterval = .never, leeway: DispatchTimeInterval = .nanoseconds(0)) {
        if case .never = interval { set(deadline, nil) } else { set(deadline, interval.seconds) }
    }

    public func resume() {
        guard !running else { return }
        running = true
        arm()
    }

    public func cancel() {
        generation &+= 1
        running = false
        deadline = nil
        handler = nil
    }

    private func set(_ deadline: DispatchTime, _ interval: Double?) {
        self.deadline = deadline
        self.interval = interval
        if running { arm() }
    }

    private func arm() {
        guard let deadline else { return }
        generation &+= 1
        let current = generation
        DispatchQueue.main.asyncAfter(deadline: deadline) { [weak self] in self?.fire(current) }
    }

    private func fire(_ current: Int) {
        guard running, current == generation else { return }
        if let interval, let due = deadline {
            let step = max(interval, 0.001)
            let now = DispatchTime.now().uptimeNanoseconds
            let late = now > due.uptimeNanoseconds ? Double(now - due.uptimeNanoseconds) / 1_000_000_000 : 0
            deadline = due + ((late / step).rounded(.down) + 1) * step
            arm()
        } else {
            deadline = nil
        }
        handler?()
    }
}

public enum DispatchSource {
    public static func makeTimerSource(queue: DispatchQueue? = nil) -> DispatchSourceTimer { DispatchSourceTimer() }
}
#endif
