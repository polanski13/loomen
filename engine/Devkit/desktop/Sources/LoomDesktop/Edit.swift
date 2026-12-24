import LoomCore

enum Edit {
    static func apply(_ edit: Value, to old: Value) -> Value? {
        guard let parts = edit.asList, let kind = parts.first?.asInt else { return nil }
        switch (kind, parts.count) {
        case (0, 1): return old
        case (1, 2): return parts[1]
        case (2, 3): return record(old, parts[1], parts[2])
        case (3, 2): return list(old, parts[1])
        default: return nil
        }
    }

    private static func record(_ old: Value, _ changed: Value, _ gone: Value) -> Value? {
        guard var fields = old.fields, let changed = changed.fields, let gone = gone.asList else { return nil }
        for (name, edit) in changed {
            guard let value = apply(edit, to: fields[name] ?? .null) else { return nil }
            fields[name] = value
        }
        for name in gone {
            guard case .string(let name) = name else { return nil }
            fields[name] = nil
        }
        return .record(fields)
    }

    private static func list(_ old: Value, _ pieces: Value) -> Value? {
        guard let old = old.asList, let pieces = pieces.asList else { return nil }
        var made: [Value] = []
        made.reserveCapacity(old.count + pieces.count)
        for piece in pieces {
            guard let piece = piece.asList else { return nil }
            if piece.count == 1 {
                made.append(piece[0])
                continue
            }
            guard piece.count == 2, let from = piece[0].asInt, let count = piece[1].asInt, from >= 0, count > 0, from <= old.count, count <= old.count - from else { return nil }
            made.append(contentsOf: old[from..<(from + count)])
        }
        return .list(made)
    }
}
