import SwiftUI

public extension View {
    /// "Something Went Wrong" alert with the error message; "OK" sets it to nil.
    /// - Parameter isEnabled: false when a view on top (e.g. the viewer) shows the same error.
    func errorAlert(_ message: Binding<String?>, isEnabled: Bool = true) -> some View {
        alert("Something Went Wrong", isPresented: isEnabled ? message.isPresent() : .constant(false)) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }
}
