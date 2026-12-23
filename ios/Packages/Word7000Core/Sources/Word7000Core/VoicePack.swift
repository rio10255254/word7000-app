import Foundation

/// Voiced lines (words, questions, sample answers…) kept in one file, so
/// thousands of short clips do not become thousands of files in the app.
/// scripts/build-voice-packs.py writes it:
///
///     "WCV1", count (UInt32), then per clip, sorted by key:
///     key (UInt64), offset (UInt32), length (UInt32); then the clips.
///
/// All numbers are little-endian. The key is a hash of the language and the
/// exact text, so a line whose text changes is simply read by the iPhone
/// until it is voiced again.
public struct VoicePack: Sendable {
    private static let magic = Data("WCV1".utf8)
    private static let headerSize = 8
    private static let entrySize = 16

    private let data: Data
    public let count: Int

    /// Nil when `data` is not a whole pack.
    public init?(data: Data) {
        guard data.count >= Self.headerSize, data.prefix(4) == Self.magic else { return nil }
        self.data = data
        count = Int(Self.number(in: data, at: 4, as: UInt32.self))
        guard data.count >= Self.headerSize + count * Self.entrySize else { return nil }
    }

    /// Mapped rather than read, so only what is played is loaded.
    public init?(url: URL) {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        self.init(data: data)
    }

    public func contains(_ key: UInt64) -> Bool { entry(key) != nil }

    /// The clip for `key`, copied out of the file.
    public func clip(_ key: UInt64) -> Data? {
        guard let entry = entry(key), entry.length > 0, entry.offset + entry.length <= data.count else { return nil }
        let start = data.startIndex + entry.offset
        return Data(data[start..<start + entry.length])
    }

    private func entry(_ key: UInt64) -> (offset: Int, length: Int)? {
        var low = 0, high = count - 1
        while low <= high {
            let middle = (low + high) / 2
            let at = Self.headerSize + middle * Self.entrySize
            let found = Self.number(in: data, at: at, as: UInt64.self)
            if found == key {
                return (Int(Self.number(in: data, at: at + 8, as: UInt32.self)), Int(Self.number(in: data, at: at + 12, as: UInt32.self)))
            }
            if found < key { low = middle + 1 } else { high = middle - 1 }
        }
        return nil
    }

    private static func number<T: FixedWidthInteger>(in data: Data, at offset: Int, as type: T.Type) -> T {
        var value = T.zero
        for index in (0..<MemoryLayout<T>.size).reversed() {
            value = (value << 8) | T(truncatingIfNeeded: data[data.startIndex + offset + index])
        }
        return value
    }

    /// FNV-1a over "en|text": the same on every phone and in the script.
    public static func key(_ text: String, language: String) -> UInt64 {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in "\(language.prefix(2).lowercased())|\(text)".utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x0000_0100_0000_01b3
        }
        return hash
    }

    /// The key as a file name, for clips fetched one by one.
    public static func fileName(_ key: UInt64) -> String {
        let hex = String(key, radix: 16)
        return String(repeating: "0", count: 16 - hex.count) + hex
    }
}
