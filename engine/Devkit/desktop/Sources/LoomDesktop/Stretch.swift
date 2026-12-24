import Foundation
import LoomCore

struct Stretch {
    static let coefficient = 0.075
    static let finger = 0.55
    static let amplitude = 0.31
    static let decay = 12.5
    static let hold = 0.06
    static let quiet = 0.12
    static let fastest = 6000.0

    struct Gesture {
        private(set) var pace = 0.0
        private(set) var spent = false
        private var seen = -Double.infinity, peak = 0.0, peaked = 0.0, least = 0.0

        func fading(at time: Double) -> Bool { time - peaked > 0.05 && abs(pace) < peak * 0.85 }

        mutating func turn(_ amount: Double, at time: Double) {
            let gap = time - seen, fresh = gap > Stretch.quiet || amount * pace < 0
            let now = max(-Stretch.fastest, min(Stretch.fastest, amount / (fresh ? 1.0 / 60 : max(gap, 1.0 / 250))))
            pace = fresh ? now : pace + (now - pace) * (1 - exp(-gap / 0.03))
            seen = time
            if fresh || spent && abs(pace) > least * 1.5 + 200 { (spent, peak) = (false, 0) }
            if abs(pace) >= peak { (peak, peaked) = (abs(pace), time) }
            least = min(least, abs(pace))
        }

        mutating func spend() { (spent, least) = (true, abs(pace)) }
    }

    private(set) weak var element: Element?
    private(set) var gesture = Gesture()
    private var height = 1.0, force = 0.0, start = 0.0, speed = 0.0, since = 0.0, following = false
    private var held = false, rubber = Stretch.coefficient

    static func shown(_ force: Double, in height: Double, _ coefficient: Double = coefficient) -> Double {
        (force < 0 ? -1 : 1) * height * (1 - 1 / (coefficient * abs(force) / height + 1))
    }

    static func force(_ shown: Double, in height: Double, _ coefficient: Double = coefficient) -> Double {
        (shown < 0 ? -1 : 1) * height * (1 / (1 - min(abs(shown) / height, 0.999)) - 1) / coefficient
    }

    mutating func grip(at time: Double) {
        if element != nil { (force, start, speed) = (Self.force(position(at: time), in: height, Self.finger), position(at: time), 0) }
        (gesture, since, following, held, rubber) = (Gesture(), time, true, true, Self.finger)
    }

    mutating func release(at time: Double) {
        (held, rubber, since) = (false, Self.coefficient, time - Self.hold)
    }

    private func position(at time: Double) -> Double {
        if held, following { return start }
        let turn = max(0, time - since - (following ? Self.hold : 0))
        return (start + speed * turn * Self.amplitude) * exp(-turn * Self.decay)
    }

    func offset(_ e: Element, at time: Double) -> Double {
        element === e ? (position(at: time) * 2).rounded() / 2 : 0
    }

    func active(at time: Double) -> Bool {
        guard let element else { return false }
        return time - since < 0.1 || offset(element, at: time) != 0
    }

    mutating func turn(_ amount: Double, at time: Double) { gesture.turn(amount, at: time) }

    mutating func pull(_ e: Element, by amount: Double, at time: Double) {
        let size = Double(e.frame.height)
        guard held || !gesture.spent, size > 0 else { return }
        let going = element === e && following && (held || time - since <= Self.hold)
        let left = going ? force : element === e ? Self.force(position(at: time), in: size, rubber) : 0
        (element, height, since) = (e, size, time)
        if !held, gesture.fading(at: time) {
            (start, speed, following) = (Self.shown(left, in: size, rubber), gesture.pace, false)
            gesture.spend()
        } else {
            force = left + amount
            (start, speed, following) = (Self.shown(force, in: size, rubber), 0, true)
        }
    }

    mutating func give(_ amount: Double, at time: Double) -> Double {
        guard element != nil, following, held || time - since <= Self.hold, force * amount < 0 else { return amount }
        let used = min(abs(force), abs(amount)) * (amount < 0 ? -1 : 1)
        force += used
        (start, since) = (Self.shown(force, in: height, rubber), time)
        return amount - used
    }
}
