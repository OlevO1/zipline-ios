import SwiftUI
import ZiplineKit

/// A type-driven editor for a `JSONValue`: Bool → toggle, number and string → field,
/// `null` → empty field, string array → comma-separated text, object → collapsible subsection.
struct JSONValueEditor: View {
    private enum Kind { case bool, text, number, list, object, readOnly }

    private let label: String
    @Binding private var value: JSONValue
    /// The original value was `null`: an empty field then stays `null` instead of becoming an empty string.
    private let wasNull: Bool
    private let kind: Kind
    // The field's own text: this way a typed "a," isn't written back as "a" while typing.
    @State private var text: String

    /// - Parameter nullIsNumber: the originally `null` value is a number (JSON doesn't reveal this): the field sends a number.
    init(_ label: String, value: Binding<JSONValue>, wasNull: Bool = false, nullIsNumber: Bool = false) {
        self.label = label
        _value = value
        self.wasNull = wasNull
        var text = ""
        switch value.wrappedValue {
        case .bool:
            kind = .bool
        case .null:
            kind = nullIsNumber ? .number : .text
        case .string(let string):
            kind = .text
            text = string
        case .number(let number):
            kind = .number
            text = Self.text(for: number)
        case .object:
            kind = .object
        case .array(let items):
            let strings = items.compactMap { if case .string(let string) = $0 { string } else { nil } }
            if strings.count == items.count {
                kind = .list
                text = strings.joined(separator: ", ")
            } else {
                // shortcut: a non-string array is read-only; it gets its own editor if needed.
                kind = .readOnly
                text = items.count.counted("item")
            }
        }
        _text = State(initialValue: text)
    }

    var body: some View {
        switch kind {
        case .bool:
            Toggle(label, isOn: isOn)
        case .object:
            DisclosureGroup(label) {
                ForEach(childKeys, id: \.self) { key in
                    JSONValueEditor(key, value: child(key), wasNull: child(key).wrappedValue == .null)
                }
            }
        case .readOnly:
            LabeledContent(label, value: text)
        case .text, .number, .list:
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField(wasNull ? "Not set" : label, text: $text, axis: kind == .number ? .horizontal : .vertical)
                    .keyboardType(kind == .number ? .numbersAndPunctuation : .default)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityLabel(label)
            }
            .onChange(of: text) { value = parsed }
        }
    }

    private var isOn: Binding<Bool> {
        Binding { value == .bool(true) } set: { value = .bool($0) }
    }

    private var childKeys: [String] {
        if case .object(let fields) = value { fields.keys.sorted() } else { [] }
    }

    private func child(_ key: String) -> Binding<JSONValue> {
        Binding {
            value[key] ?? .null
        } set: { newValue in
            guard case .object(var fields) = value else { return }
            fields[key] = newValue
            value = .object(fields)
        }
    }

    private var parsed: JSONValue {
        switch kind {
        case .number:
            // Invalid number while typing: the last valid value stays; a cleared null field stays null.
            text.isEmpty && wasNull ? .null : Double(text.replacing(",", with: ".")).map(JSONValue.number) ?? value
        case .list:
            .array(text.split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .map(JSONValue.string))
        default:
            text.isEmpty && wasNull ? .null : .string(text)
        }
    }

    private static func text(for number: Double) -> String {
        number == number.rounded() && abs(number) < 1e15 ? String(Int64(number)) : String(number)
    }
}
