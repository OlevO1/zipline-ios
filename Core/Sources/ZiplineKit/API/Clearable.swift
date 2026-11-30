/// A PATCH field that can also be cleared: `nil` = not sent, `.clear` = JSON null, `.set` = a value.
public enum Clearable<Value: Encodable & Sendable & Hashable>: Encodable, Sendable, Hashable {
    case set(Value)
    case clear

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .set(let value): try container.encode(value)
        case .clear: try container.encodeNil()
        }
    }
}
