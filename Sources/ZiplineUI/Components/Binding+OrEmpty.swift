import SwiftUI

public extension Binding where Value == String? {
    /// Optional text for a text field: an empty field writes back nil.
    func orEmpty() -> Binding<String> {
        Binding<String>(
            get: { wrappedValue ?? "" },
            set: { wrappedValue = $0.isEmpty ? nil : $0 }
        )
    }
}
