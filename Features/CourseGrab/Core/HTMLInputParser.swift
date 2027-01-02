import Foundation

struct HTMLInput: Equatable, Sendable {
    let attributes: [String: String]

    var name: String? { attributes["name"] }
    var value: String { attributes["value"] ?? "" }
    var id: String? { attributes["id"] }
}

/// A small, deterministic tokenizer for `<input>` elements.
///
/// It intentionally understands only what is needed to read server-rendered
/// hidden fields: attribute quoting, character references, comments, and raw
/// text elements (whose contents are not markup). It never executes scripts.
enum HTMLInputParser {
    static func inputs(in html: String) -> [HTMLInput] {
        inputs(in: Data(html.utf8))
    }

    static func inputs(in data: Data) -> [HTMLInput] {
        let bytes = [UInt8](data)
        let count = bytes.count
        var result: [HTMLInput] = []
        var index = 0

        while index < count {
            guard bytes[index] == 0x3C else { // <
                index += 1
                continue
            }
            if starts(with: "!--", in: bytes, at: index + 1) {
                index = skipComment(bytes, from: index + 4)
                continue
            }
            if index + 1 < count, bytes[index + 1] == 0x21 || bytes[index + 1] == 0x3F { // <! or <?
                index = skipTag(bytes, from: index + 2)
                continue
            }
            guard index + 1 < count, isASCIILetter(bytes[index + 1]) else {
                index += 1
                continue
            }
            let nameStart = index + 1
            var cursor = nameStart
            while cursor < count, isTagNameByte(bytes[cursor]) { cursor += 1 }
            let name = asciiLower(String(decoding: bytes[nameStart..<cursor], as: UTF8.self))

            if name == "input" {
                let (attributes, next) = parseAttributes(bytes, from: cursor)
                result.append(HTMLInput(attributes: attributes))
                index = next
            } else if ["script", "style", "textarea", "title"].contains(name) {
                index = skipRawText(bytes, tag: name, from: cursor)
            } else {
                index = skipTag(bytes, from: cursor)
            }
        }
        return result
    }

    // MARK: - Tag scanning

    private static func parseAttributes(_ bytes: [UInt8], from start: Int) -> (attributes: [String: String], end: Int) {
        let count = bytes.count
        var index = start
        var attributes: [String: String] = [:]

        while index < count {
            skipWhitespace(bytes, &index)
            guard index < count else { break }
            let byte = bytes[index]
            if byte == 0x3E { // >
                index += 1
                break
            }
            if byte == 0x2F { // stray /
                index += 1
                continue
            }

            let nameStart = index
            while index < count, !isAttributeNameTerminator(bytes[index]) { index += 1 }
            guard index > nameStart else {
                index += 1
                continue
            }
            let name = asciiLower(String(decoding: bytes[nameStart..<index], as: UTF8.self))
            skipWhitespace(bytes, &index)

            var rawValue = ""
            if index < count, bytes[index] == 0x3D { // =
                index += 1
                skipWhitespace(bytes, &index)
                if index < count, bytes[index] == 0x22 || bytes[index] == 0x27 { // " or '
                    let quote = bytes[index]
                    index += 1
                    let valueStart = index
                    while index < count, bytes[index] != quote { index += 1 }
                    rawValue = String(decoding: bytes[valueStart..<index], as: UTF8.self)
                    if index < count { index += 1 }
                } else {
                    let valueStart = index
                    while index < count, !isWhitespace(bytes[index]), bytes[index] != 0x3E { index += 1 }
                    rawValue = String(decoding: bytes[valueStart..<index], as: UTF8.self)
                }
            }
            // Per HTML, the first occurrence of an attribute wins.
            if attributes[name] == nil {
                attributes[name] = decodeEntityReferences(rawValue)
            }
        }
        return (attributes, index)
    }

    /// Skips the rest of an ordinary tag, honoring quoted `>` characters.
    private static func skipTag(_ bytes: [UInt8], from start: Int) -> Int {
        let count = bytes.count
        var index = start
        while index < count {
            let byte = bytes[index]
            if byte == 0x3E { return index + 1 }
            if byte == 0x22 || byte == 0x27 {
                index += 1
                while index < count, bytes[index] != byte { index += 1 }
            }
            index += 1
        }
        return count
    }

    private static func skipRawText(_ bytes: [UInt8], tag: String, from start: Int) -> Int {
        let count = bytes.count
        let closing = Array("</\(tag)".utf8)
        var index = skipTag(bytes, from: start)
        while index + closing.count <= count {
            if matches(closing, in: bytes, at: index) {
                let after = index + closing.count
                if after >= count || bytes[after] == 0x3E || isWhitespace(bytes[after]) {
                    return index
                }
            }
            index += 1
        }
        return count
    }

    private static func skipComment(_ bytes: [UInt8], from start: Int) -> Int {
        let count = bytes.count
        var index = start
        while index + 2 < count {
            if bytes[index] == 0x2D, bytes[index + 1] == 0x2D, bytes[index + 2] == 0x3E {
                return index + 3
            }
            index += 1
        }
        return count
    }

    // MARK: - Byte helpers

    private static func starts(with literal: String, in bytes: [UInt8], at index: Int) -> Bool {
        let pattern = Array(literal.utf8)
        guard index >= 0, index + pattern.count <= bytes.count else { return false }
        return matches(pattern, in: bytes, at: index)
    }

    private static func matches(_ lowercasedPattern: [UInt8], in bytes: [UInt8], at index: Int) -> Bool {
        guard index >= 0, index + lowercasedPattern.count <= bytes.count else { return false }
        for offset in 0..<lowercasedPattern.count where asciiLower(bytes[index + offset]) != lowercasedPattern[offset] {
            return false
        }
        return true
    }

    private static func asciiLower(_ byte: UInt8) -> UInt8 {
        (byte >= 0x41 && byte <= 0x5A) ? byte + 0x20 : byte
    }

    private static func asciiLower(_ string: String) -> String {
        String(decoding: string.utf8.map(asciiLower), as: UTF8.self)
    }

    private static func isASCIILetter(_ byte: UInt8) -> Bool {
        (byte >= 0x41 && byte <= 0x5A) || (byte >= 0x61 && byte <= 0x7A)
    }

    private static func isTagNameByte(_ byte: UInt8) -> Bool {
        isASCIILetter(byte) || (byte >= 0x30 && byte <= 0x39) || byte == 0x2D || byte == 0x3A
    }

    private static func isWhitespace(_ byte: UInt8) -> Bool {
        byte == 0x20 || byte == 0x09 || byte == 0x0A || byte == 0x0D || byte == 0x0C
    }

    private static func skipWhitespace(_ bytes: [UInt8], _ index: inout Int) {
        while index < bytes.count, isWhitespace(bytes[index]) { index += 1 }
    }

    private static func isAttributeNameTerminator(_ byte: UInt8) -> Bool {
        isWhitespace(byte) || byte == 0x3D || byte == 0x3E || byte == 0x2F
    }

    // MARK: - Character references

    static func decodeEntityReferences(_ input: String) -> String {
        guard input.contains("&") else { return input }
        let named: [String: Character] = [
            "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{00A0}"
        ]
        var result = ""
        var index = input.startIndex
        while index < input.endIndex {
            let character = input[index]
            guard character == "&",
                  let semicolon = input[index...].firstIndex(of: ";"),
                  input.distance(from: index, to: semicolon) <= 12
            else {
                result.append(character)
                index = input.index(after: index)
                continue
            }
            let body = String(input[input.index(after: index)..<semicolon])
            if let decoded = decodeEntityBody(body) {
                result.append(decoded)
                index = input.index(after: semicolon)
            } else {
                result.append(character)
                index = input.index(after: index)
            }
        }
        return result
    }

    private static func decodeEntityBody(_ body: String) -> Character? {
        if body.hasPrefix("#") {
            let digits = String(body.dropFirst())
            let value: UInt32?
            if digits.hasPrefix("x") || digits.hasPrefix("X") {
                value = UInt32(digits.dropFirst(), radix: 16)
            } else {
                value = UInt32(digits, radix: 10)
            }
            guard let value, let scalar = UnicodeScalar(value) else { return nil }
            return Character(scalar)
        }
        return ["amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{00A0}"][body]
    }
}
