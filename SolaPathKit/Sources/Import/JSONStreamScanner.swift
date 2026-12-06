import Foundation

/// Walks a large JSON file without decoding it all: it finds top-level keys, hands out the elements of
/// one array one at a time, and skips everything else (such as `rawSignals`) by tracking brackets and
/// string escapes ("Google import", step 3).
struct JSONStreamScanner {
    enum ScanError: Error, Equatable {
        case malformed(at: Int)
    }

    enum Root: Equatable {
        case array, object, other
    }

    let data: Data

    init(data: Data) {
        self.data = data
    }

    var root: Root {
        guard let i = firstNonSpace(from: 0) else { return .other }
        switch data[data.startIndex + i] {
        case UInt8(ascii: "["): return .array
        case UInt8(ascii: "{"): return .object
        default: return .other
        }
    }

    /// The top-level keys of an object root, with the byte range of each value.
    func topLevelKeys() throws -> [(key: String, range: Range<Int>)] {
        try data.withUnsafeBytes { raw -> [(String, Range<Int>)] in
            let b = raw.bindMemory(to: UInt8.self)
            guard var i = skipSpace(b, 0), b[i] == UInt8(ascii: "{") else { return [] }
            i += 1
            var result: [(String, Range<Int>)] = []
            while true {
                guard let k = skipSpace(b, i) else { throw ScanError.malformed(at: i) }
                if b[k] == UInt8(ascii: "}") { break }
                guard b[k] == UInt8(ascii: "\"") else { throw ScanError.malformed(at: k) }
                let keyEnd = try skipString(b, k)
                let key = String(decoding: UnsafeBufferPointer(rebasing: b[(k + 1)..<(keyEnd - 1)]), as: UTF8.self)
                guard let colon = skipSpace(b, keyEnd), b[colon] == UInt8(ascii: ":"),
                      let valueStart = skipSpace(b, colon + 1) else { throw ScanError.malformed(at: keyEnd) }
                let valueEnd = try skipValue(b, valueStart)
                result.append((key, valueStart..<valueEnd))
                guard let next = skipSpace(b, valueEnd) else { throw ScanError.malformed(at: valueEnd) }
                if b[next] == UInt8(ascii: ",") { i = next + 1 } else if b[next] == UInt8(ascii: "}") { break }
                else { throw ScanError.malformed(at: next) }
            }
            return result
        }
    }

    /// Hands out the elements of one array in batches, so the caller can await between batches and the
    /// whole file is never decoded at once.
    struct ElementCursor {
        let scanner: JSONStreamScanner
        var position: Int
        var started = false
        var finished = false

        /// Up to `limit` elements and the byte offset after the last one. Empty when the array is done.
        mutating func next(limit: Int = 256) throws -> [(Data, Int)] {
            guard !finished else { return [] }
            var i = position
            let isFirst = !started
            started = true
            let (ranges, next, done) = try scanner.data.withUnsafeBytes { raw -> ([Range<Int>], Int, Bool) in
                let b = raw.bindMemory(to: UInt8.self)
                if isFirst {
                    guard i < b.count, b[i] == UInt8(ascii: "[") else { throw ScanError.malformed(at: i) }
                    i += 1
                }
                var out: [Range<Int>] = []
                while out.count < limit {
                    guard let s = scanner.skipSpace(b, i) else { throw ScanError.malformed(at: i) }
                    if b[s] == UInt8(ascii: "]") { return (out, s + 1, true) }
                    let e = try scanner.skipValue(b, s)
                    out.append(s..<e)
                    guard let n = scanner.skipSpace(b, e) else { throw ScanError.malformed(at: e) }
                    if b[n] == UInt8(ascii: ",") { i = n + 1 } else if b[n] == UInt8(ascii: "]") { return (out, n + 1, true) }
                    else { throw ScanError.malformed(at: n) }
                }
                return (out, i, false)
            }
            position = next
            finished = done
            return ranges.map { (scanner.slice($0), $0.upperBound) }
        }
    }

    /// A cursor over the array at `range`, or over the root array when `range` is nil.
    func elements(in range: Range<Int>? = nil) -> ElementCursor {
        ElementCursor(scanner: self, position: range?.lowerBound ?? (firstNonSpace(from: 0) ?? 0))
    }

    func slice(_ range: Range<Int>) -> Data {
        data.subdata(in: (data.startIndex + range.lowerBound)..<(data.startIndex + range.upperBound))
    }

    // MARK: Byte helpers

    private func firstNonSpace(from i: Int) -> Int? {
        data.withUnsafeBytes { raw in skipSpace(raw.bindMemory(to: UInt8.self), i) }
    }

    func skipSpace(_ b: UnsafeBufferPointer<UInt8>, _ start: Int) -> Int? {
        var i = start
        while i < b.count {
            switch b[i] {
            case 0x20, 0x09, 0x0A, 0x0D: i += 1
            case 0xEF where i + 2 < b.count && b[i + 1] == 0xBB && b[i + 2] == 0xBF: i += 3  // UTF-8 BOM
            default: return i
            }
        }
        return nil
    }

    /// `start` points at the opening quote; returns the index after the closing quote.
    private func skipString(_ b: UnsafeBufferPointer<UInt8>, _ start: Int) throws -> Int {
        var i = start + 1
        while i < b.count {
            switch b[i] {
            case UInt8(ascii: "\\"): i += 2
            case UInt8(ascii: "\""): return i + 1
            default: i += 1
            }
        }
        throw ScanError.malformed(at: start)
    }

    /// Returns the index after the value that starts at `start`.
    func skipValue(_ b: UnsafeBufferPointer<UInt8>, _ start: Int) throws -> Int {
        switch b[start] {
        case UInt8(ascii: "\""):
            return try skipString(b, start)
        case UInt8(ascii: "{"), UInt8(ascii: "["):
            var depth = 0
            var i = start
            while i < b.count {
                switch b[i] {
                case UInt8(ascii: "\""): i = try skipString(b, i); continue
                case UInt8(ascii: "{"), UInt8(ascii: "["): depth += 1
                case UInt8(ascii: "}"), UInt8(ascii: "]"):
                    depth -= 1
                    if depth == 0 { return i + 1 }
                default: break
                }
                i += 1
            }
            throw ScanError.malformed(at: start)
        default:
            var i = start
            while i < b.count {
                switch b[i] {
                case UInt8(ascii: ","), UInt8(ascii: "}"), UInt8(ascii: "]"), 0x20, 0x09, 0x0A, 0x0D: return i
                default: i += 1
                }
            }
            return i
        }
    }
}
