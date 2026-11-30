import SwiftUI
import ZiplineKit
import ZiplineUI

/// Creating or editing a tag (`existing == nil` → new).
struct TagEditor: View {
    @Environment(SessionManager.self) private var session
    @Environment(\.dismiss) private var dismiss
    @Environment(\.self) private var environment
    private let existing: Tag?
    private let onSaved: () async -> Void

    @State private var name: String
    @State private var color: Color
    @State private var nameError: String?
    @State private var error: ZiplineError?
    @State private var isSaving = false

    init(existing: Tag?, onSaved: @escaping () async -> Void) {
        self.existing = existing
        self.onSaved = onSaved
        _name = State(initialValue: existing?.name ?? "")
        _color = State(initialValue: existing.map { Theme.color(hex: $0.color) } ?? .blue)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let error {
                    ErrorBanner(error)
                }
                Section {
                    TextField("Name", text: $name)
                    if let nameError {
                        Text(nameError).fieldErrorStyle()
                    }
                    ColorPicker("Color", selection: $color, supportsOpacity: false)
                }
            }
            .navigationTitle(existing == nil ? "New Tag" : "Edit Tag")
            .errorFeedback(nameError)
            .motion(Motion.snappy, value: nameError)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(trimmedName.isEmpty || isSaving)
                }
            }
        }
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }

    private func save() async {
        guard let client = session.client else { return }
        nameError = nil
        error = nil
        isSaving = true
        defer { isSaving = false }
        let hex = color.hex(in: environment)
        do {
            if let existing {
                _ = try await client.updateTag(id: existing.id, name: trimmedName, colorHex: hex)
            } else {
                _ = try await client.createTag(name: trimmedName, colorHex: hex)
            }
            await onSaved()
            dismiss()
        } catch {
            if case .api(_, let code?, _) = error, code == 1033 || code == 1034 {
                nameError = error.userMessage
            } else {
                self.error = error.logged()
            }
        }
    }
}
