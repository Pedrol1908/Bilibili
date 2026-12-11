import Foundation

struct Danmaku: Identifiable, Hashable {
    let id: Int64
    let progress: Int
    let mode: Int
    let color: UInt32
    let content: String
    let fontSize: Int
}

struct ProtoReader {
    let bytes: [UInt8]
    var index: Int = 0

    var isAtEnd: Bool { index >= bytes.count }

    mutating func varint() -> UInt64 {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        while index < bytes.count {
            let byte = bytes[index]
            index += 1
            result |= UInt64(byte & 0x7f) << shift
            if byte & 0x80 == 0 { break }
            shift += 7
            if shift > 63 { break }
        }
        return result
    }

    mutating func skip(_ wire: Int) {
        switch wire {
        case 0:
            _ = varint()
        case 1:
            index += 8
        case 2:
            let length = Int(varint())
            index += length
        case 5:
            index += 4
        default:
            index = bytes.count
        }
        if index > bytes.count { index = bytes.count }
    }

    mutating func slice() -> [UInt8] {
        let length = Int(varint())
        let end = min(index + length, bytes.count)
        let part = Array(bytes[index..<end])
        index = end
        return part
    }
}

enum DanmakuDecoder {
    static func decode(_ data: Data) -> [Danmaku] {
        var reader = ProtoReader(bytes: [UInt8](data))
        var result: [Danmaku] = []
        while !reader.isAtEnd {
            let key = reader.varint()
            let field = Int(key >> 3)
            let wire = Int(key & 7)
            if field == 1 && wire == 2 {
                if let item = parse(reader.slice()) {
                    result.append(item)
                }
            } else {
                reader.skip(wire)
            }
        }
        return result
    }

    private static func parse(_ bytes: [UInt8]) -> Danmaku? {
        var reader = ProtoReader(bytes: bytes)
        var id: Int64 = 0
        var progress = 0
        var mode = 1
        var fontSize = 25
        var color: UInt32 = 0xffffff
        var content = ""
        while !reader.isAtEnd {
            let key = reader.varint()
            let field = Int(key >> 3)
            let wire = Int(key & 7)
            switch (field, wire) {
            case (1, 0):
                id = Int64(bitPattern: reader.varint())
            case (2, 0):
                progress = Int(reader.varint())
            case (3, 0):
                mode = Int(reader.varint())
            case (4, 0):
                fontSize = Int(reader.varint())
            case (5, 0):
                color = UInt32(truncatingIfNeeded: reader.varint())
            case (7, 2):
                content = String(decoding: reader.slice(), as: UTF8.self)
            default:
                reader.skip(wire)
            }
        }
        if content.isEmpty { return nil }
        return Danmaku(id: id, progress: progress, mode: mode, color: color, content: content, fontSize: fontSize)
    }
}
