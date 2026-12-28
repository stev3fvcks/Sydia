import Foundation

/// A single deb822-style paragraph, as used by Debian `Packages`, `Release`
/// and `.sources` files.
///
/// Field lookup is case-insensitive; original field order and spelling are
/// preserved so a stanza can be serialized back out.
public struct ControlStanza: Sendable, Hashable, Codable {
    public struct Field: Sendable, Hashable, Codable {
        public var name: String
        public var value: String

        public init(name: String, value: String) {
            self.name = name
            self.value = value
        }
    }

    public private(set) var fields: [Field]

    public init(fields: [Field] = []) {
        self.fields = []
        for field in fields {
            self[field.name] = field.value
        }
    }

    public var isEmpty: Bool { fields.isEmpty }

    public subscript(name: String) -> String? {
        get {
            fields.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.value
        }
        set {
            let index = fields.firstIndex { $0.name.caseInsensitiveCompare(name) == .orderedSame }
            if let newValue {
                if let index {
                    fields[index].value = newValue
                } else {
                    fields.append(Field(name: name, value: newValue))
                }
            } else if let index {
                fields.remove(at: index)
            }
        }
    }

    /// Looks up a field and collapses all whitespace (including folded line
    /// breaks) into single spaces. Use this for comma-separated lists such as
    /// `Depends`.
    public func singleLine(_ name: String) -> String? {
        guard let raw = self[name] else { return nil }
        let collapsed = raw.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        return collapsed.isEmpty ? nil : collapsed
    }

    /// Parses one or more stanzas from deb822 text. Comment lines beginning
    /// with `#` are ignored outside of fields.
    public static func parse(_ text: String) -> [ControlStanza] {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        var stanzas: [ControlStanza] = []
        var current = ControlStanza()
        var currentFieldIndex: Int?
        var currentValue: String = ""

        func commitField() {
            if let index = currentFieldIndex {
                current.fields[index].value = currentValue.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            currentFieldIndex = nil
            currentValue = ""
        }

        func commitStanza() {
            commitField()
            if !current.isEmpty {
                stanzas.append(current)
                current = ControlStanza()
            }
        }

        for rawLine in normalized.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(rawLine)
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                commitStanza()
                continue
            }
            let isContinuation = line.first == " " || line.first == "\t"
            if isContinuation {
                guard currentFieldIndex != nil else { continue }
                let content = line.trimmingCharacters(in: .whitespaces)
                if currentValue.isEmpty {
                    currentValue = content == "." ? "" : content
                } else {
                    currentValue += "\n" + (content == "." ? "" : content)
                }
                continue
            }
            if line.hasPrefix("#"), currentFieldIndex == nil {
                continue
            }
            guard let colon = line.firstIndex(of: ":") else {
                // Lenient: an indentation-less garbage line inside a field is
                // treated as a continuation rather than discarding the stanza.
                if currentFieldIndex != nil {
                    currentValue += "\n" + line.trimmingCharacters(in: .whitespaces)
                }
                continue
            }
            let name = String(line[..<colon]).trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { continue }
            commitField()
            let value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            current.fields.append(Field(name: name, value: value))
            currentFieldIndex = current.fields.count - 1
            currentValue = value
        }
        commitStanza()
        return stanzas
    }

    public static func parseSingle(_ text: String) -> ControlStanza? {
        parse(text).first
    }

    /// Serializes the stanza in deb822 form, folding multi-line values with a
    /// leading space and representing blank continuation lines as ` .`.
    public func serialized() -> String {
        var lines: [String] = []
        for field in fields {
            let valueLines = field.value.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            if valueLines.isEmpty {
                lines.append("\(field.name):")
            } else {
                lines.append("\(field.name): \(valueLines[0])")
                for continuation in valueLines.dropFirst() {
                    lines.append(continuation.isEmpty ? " ." : " \(continuation)")
                }
            }
        }
        return lines.joined(separator: "\n")
    }
}
