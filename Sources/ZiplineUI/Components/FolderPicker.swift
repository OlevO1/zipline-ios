import SwiftUI
import ZiplineKit

/// Folder picker: the "Folder" row in forms (as a menu), or a list with `.pickerStyle(.inline)`.
/// A nil selection is `noneTitle` ("No Folder", "Root" when moving a folder).
/// Subfolders show their full path ("Parent / Child").
public struct FolderPicker: View {
    private let client: ZiplineClient
    private let noneTitle: String
    @Binding private var selection: String?

    @State private var folders: [Folder] = []
    @State private var error: ZiplineError?

    public init(client: ZiplineClient, selection: Binding<String?>, noneTitle: String = "No Folder") {
        self.client = client
        self.noneTitle = noneTitle
        _selection = selection
    }

    public var body: some View {
        Picker("Folder", selection: $selection) {
            Text(noneTitle).tag(String?.none)
            ForEach(entries, id: \.id) { entry in
                Text(entry.path).tag(String?.some(entry.id))
            }
        }
        .task { await load() }
        .sensoryFeedback(.selection, trigger: selection)
        if let error {
            Text(error.userMessage)
                .fieldErrorStyle()
        }
    }

    /// (id, "Parent / Child") pairs, sorted by path.
    private var entries: [(id: String, path: String)] {
        let byID = Dictionary(folders.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return folders
            .map { (id: $0.id, path: path(of: $0, in: byID)) }
            .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }

    private func path(of folder: Folder, in byID: [String: Folder]) -> String {
        var names = [folder.name]
        var parentID = folder.parentId
        // The depth limit guards against broken (circular) server data.
        while let id = parentID, let parent = byID[id], names.count < 20 {
            names.insert(parent.name, at: 0)
            parentID = parent.parentId
        }
        return names.joined(separator: " / ")
    }

    private func load() async {
        do throws(ZiplineError) {
            folders = try await client.folders(includeFiles: false)
            error = nil
            // The saved (e.g. default) folder may have been deleted meanwhile: don't pass the dead ID on.
            if let selection, !folders.contains(where: { $0.id == selection }) { self.selection = nil }
        } catch {
            self.error = error.logged()
        }
    }
}
