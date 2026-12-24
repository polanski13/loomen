import Foundation

struct Shelf<Kept> {
    private var known: [URL: Kept] = [:]

    mutating func take(_ file: URL, _ make: () throws -> Kept) rethrows -> Kept {
        #if LOOM_PLAYER
        if let made = known[file] { return made }
        #endif
        let made = try make()
        known[file] = made
        return made
    }
}
