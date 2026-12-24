#if os(WASI) && !LOOM_RECORD
import CLoomHost
import Foundation
import LoomCore

final class Strip {
    private enum Step: UInt32 {
        case open, close, lay, drop, hold, over, clip
    }

    enum Piece {
        case glass(Glass.Look, CGRect)
        case picture(UInt32, CGRect, CGRect, Radii, Ink?, Canvas)

        var frame: CGRect {
            switch self {
            case let .glass(_, frame): frame
            case let .picture(_, rect, _, _, _, canvas): canvas.t.bounds(rect)
            }
        }

        func moved(_ x: Double, _ y: Double) -> Piece {
            switch self {
            case let .glass(look, frame): return .glass(look, frame.offsetBy(dx: CGFloat(x), dy: CGFloat(y)))
            case .picture(let id, let rect, let whole, let radii, let tint, var canvas):
                canvas.t = canvas.t.then(.translation(x, y))
                if let clip = canvas.clip { canvas.clip = (clip.rect.offsetBy(dx: CGFloat(x), dy: CGFloat(y)), clip.radii) }
                return .picture(id, rect, whole, radii, tint, canvas)
            }
        }
    }

    struct Place: Equatable {
        var width: Double, height: Double, alpha: Double, epoch: Int
    }

    private static let far = 1e5, ahead = 256.0, behind = 64.0, patience = 6

    private var id: UInt32 = 0
    private var place: Place?
    private var range = 0.0...0.0
    private var top = 0.0
    private var pace = 0.0
    private var origin = CGPoint.zero
    private var pieces: [Piece] = []
    private var failures = 0

    deinit { if id > 0 { loom_web_strip(Step.drop.rawValue, id, 0, 0, 0, 0, 0) } }

    func serves(_ top: Double, _ place: Place) -> Bool { self.place == place && range.contains(top) && range.contains(top + place.height) }

    func move(to top: Double) {
        pace = top - self.top
        self.top = top
    }

    func cover(_ place: Place, of length: Double) -> ClosedRange<Double> {
        let ahead = min(1024, max(Self.ahead, abs(pace) * 8)), low = top - (pace < 0 ? ahead : Self.behind), high = top + place.height + (pace < 0 ? Self.behind : ahead)
        return (low <= 0 ? -Self.far : low)...(high >= length ? max(high, length) + Self.far : high)
    }

    func record(_ place: Place, _ range: ClosedRange<Double>, x: Double, y: Double, _ body: () -> Bool) -> Bool? {
        let made = loom_web_strip(Step.open.rawValue, id, x, y, place.width, range.lowerBound, range.upperBound)
        guard made > 0 else { return nil }
        (id, origin, pieces) = (UInt32(made), CGPoint(x: x, y: y), [])
        let calm = body(), fault = loom_web_strip(Step.close.rawValue, id, 0, 0, 0, 0, 0)
        (self.place, self.range) = (calm && fault == 0 ? place : nil, range)
        failures = self.place == nil ? failures + 1 : 0
        return fault & 2 == 0 && failures < Self.patience
    }

    func takes(_ piece: Piece) -> Bool {
        let frame = piece.frame
        guard loom_web_strip(Step.hold.rawValue, id, Double(frame.minX), Double(frame.minY), Double(frame.width), Double(frame.height), 0) == 1 else { return false }
        pieces.append(piece.moved(-Double(origin.x), -Double(origin.y)))
        return true
    }

    func hang(x: Double, y: Double, height: Double, _ paint: (Piece) -> Void) {
        for (index, piece) in pieces.enumerated() where Double(piece.frame.maxY) > top && Double(piece.frame.minY) < top + height {
            loom_web_strip(Step.clip.rawValue, id, x, y, Double(index), 0, 0)
            paint(piece.moved(x, y))
            loom_clip_pop()
        }
    }

    func lay(over: Bool = false, x: Double, y: Double) { loom_web_strip((over ? Step.over : .lay).rawValue, id, x, y, 0, 0, 0) }
}
#endif
