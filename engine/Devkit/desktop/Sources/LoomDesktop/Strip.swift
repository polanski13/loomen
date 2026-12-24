#if os(WASI) && !LOOM_RECORD
import CLoomHost
import Foundation
import LoomCore

final class Strip {
    private enum Step: UInt32 {
        case open, close, lay, drop, hold, clip
    }

    enum Piece {
        case glass(Glass.Look, CGRect)
        case lens(Double, CGRect)
        case picture(UInt32, CGRect, CGRect, Radii, Ink?, Canvas)
        case live(Element, Shown, Canvas, CGRect)

        var frame: CGRect {
            switch self {
            case let .glass(_, frame), let .lens(_, frame), let .live(_, _, _, frame): frame
            case let .picture(_, rect, _, _, _, canvas): canvas.t.bounds(rect)
            }
        }

        func moved(_ x: Double, _ y: Double) -> Piece {
            switch self {
            case let .glass(look, frame): return .glass(look, frame.offsetBy(dx: CGFloat(x), dy: CGFloat(y)))
            case let .lens(lift, frame): return .lens(lift, frame.offsetBy(dx: CGFloat(x), dy: CGFloat(y)))
            case let .picture(id, rect, whole, radii, tint, canvas): return .picture(id, rect, whole, radii, tint, Self.moved(canvas, x, y))
            case let .live(e, host, canvas, frame): return .live(e, host, Self.moved(canvas, x, y), frame.offsetBy(dx: CGFloat(x), dy: CGFloat(y)))
            }
        }

        private static func moved(_ canvas: Canvas, _ x: Double, _ y: Double) -> Canvas {
            var canvas = canvas
            canvas.t = canvas.t.then(.translation(x, y))
            if let clip = canvas.clip { canvas.clip = (clip.rect.offsetBy(dx: CGFloat(x), dy: CGFloat(y)), clip.radii) }
            return canvas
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
    private var pieces: [(piece: Piece, level: Int)] = []
    private var failures = 0
    var moving = 0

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
        (id, origin, pieces, moving) = (UInt32(made), CGPoint(x: x, y: y), [], 0)
        let calm = body(), fault = loom_web_strip(Step.close.rawValue, id, 0, 0, 0, 0, 0)
        (self.place, self.range) = (calm && fault == 0 ? place : nil, range)
        failures = self.place == nil ? failures + 1 : 0
        return (fault & 2 == 0 || moving > 0) && failures < Self.patience
    }

    func takes(_ piece: Piece) -> Bool {
        let frame = piece.frame
        let level = loom_web_strip(Step.hold.rawValue, id, Double(frame.minX), Double(frame.minY), Double(frame.width), Double(frame.height), 0)
        guard level > 0 else { return false }
        pieces.append((piece.moved(-Double(origin.x), -Double(origin.y)), Int(level) - 1))
        return true
    }

    func lay(x: Double, y: Double, height: Double, _ paint: (Piece) -> Void) {
        for level in 0...(pieces.map(\.level).max() ?? -1) + 1 {
            loom_web_strip(Step.lay.rawValue, id, x, y, Double(level), 0, 0)
            for (index, held) in pieces.enumerated() where held.level == level && Double(held.piece.frame.maxY) > top && Double(held.piece.frame.minY) < top + height {
                loom_web_strip(Step.clip.rawValue, id, x, y, Double(index), 0, 0)
                paint(held.piece.moved(x, y))
                loom_clip_pop()
            }
        }
    }
}
#endif
