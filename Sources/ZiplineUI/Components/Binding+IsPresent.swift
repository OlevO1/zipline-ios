import SwiftUI

public extension Binding {
    /// Optional state → `isPresented` binding (for confirmation dialogs and alerts). Setting it to false makes it nil.
    func isPresent<Wrapped: Sendable>() -> Binding<Bool> where Value == Wrapped? {
        Binding<Bool>(
            get: { wrappedValue != nil },
            set: { if !$0 { wrappedValue = nil } }
        )
    }
}
