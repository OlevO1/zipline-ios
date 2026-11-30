import SwiftUI
import ZiplineKit
import ZiplineUI

struct ServerSettingsView: View {
    @Environment(SessionManager.self) private var session
    @State private var original: [String: JSONValue] = [:]
    @State private var edited: [String: JSONValue] = [:]
    @State private var searchText = ""
    @State private var error: ZiplineError?
    @State private var isLoading = true
    @State private var isSaving = false
    @State private var generation = 0
    @State private var toast: String?

    var body: some View {
        List {
            if let error {
                ErrorBanner(error)
            }
            ForEach(sections, id: \.name) { section in
                Section(section.name) {
                    ForEach(section.keys, id: \.self) { key in
                        JSONValueEditor(SettingsDiff.split(key: key).name, value: binding(key),
                                        wasNull: original[key] == .null,
                                        nullIsNumber: SettingsDiff.nullableNumberKeys.contains(key))
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .id(generation)   // after a reload the fields are rebuilt from the server's values
        .disabled(isSaving)
        .overlay {
            if original.isEmpty, error == nil, isLoading {
                ProgressView()
            } else if sections.isEmpty, !searchText.isEmpty {
                ContentUnavailableView.search(text: searchText)
            }
        }
        .navigationTitle("Server Settings")
        .motion(Motion.smooth, value: isLoading)
        .searchable(text: $searchText, prompt: "Search")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { Task { await save() } }
                    .disabled(changes.isEmpty || isSaving)
            }
        }
        .task { await load() }
        .toast($toast)
    }

    private var changes: [String: JSONValue] {
        SettingsDiff.changes(original: .object(original), edited: .object(edited))
    }

    /// The flat keys grouped by their prefix (`core…`, `files…`), filtered by the search.
    private var sections: [(name: String, keys: [String])] {
        let keys = searchText.isEmpty ? Array(edited.keys) : edited.keys.filter { $0.localizedStandardContains(searchText) }
        return Dictionary(grouping: keys) { SettingsDiff.split(key: $0).section }
            .map { (name: $0.key, keys: $0.value.sorted()) }
            .sorted { $0.name < $1.name }
    }

    private func binding(_ key: String) -> Binding<JSONValue> {
        Binding { edited[key] ?? .null } set: { edited[key] = $0 }
    }

    private func load() async {
        guard let client = session.client else { return }
        do {
            apply(try await client.serverSettings())
            error = nil
        } catch {
            self.error = error.logged()
        }
        isLoading = false
    }

    private func save() async {
        guard let client = session.client else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            _ = try await client.updateServerSettings(changes)
            apply(try await client.serverSettings())
            error = nil
            toast = "Saved"
        } catch {
            self.error = error.logged()
        }
    }

    private func apply(_ settings: JSONValue) {
        guard case .object(let fields) = settings else { return }
        original = fields
        edited = fields
        generation += 1
    }
}
