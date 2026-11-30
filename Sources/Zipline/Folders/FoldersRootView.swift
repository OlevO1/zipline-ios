import SwiftUI
import ZiplineKit
import ZiplineUI

struct FoldersRootView: View {
    @Environment(SessionManager.self) private var session
    @Environment(AppServices.self) private var services
    @State private var folders: [Folder] = []
    @State private var error: ZiplineError?
    @State private var isLoading = true
    @State private var showsNew = false

    init() {}

    var body: some View {
        NavigationStack {
            List {
                if let error {
                    ErrorBanner(error) { Task { await load() } }
                }
                ForEach(folders) { folder in
                    NavigationLink(value: folder) { FolderRow(folder: folder) }
                }
            }
            .listStyle(.insetGrouped)
            .overlay {
                if folders.isEmpty, error == nil {
                    if isLoading {
                        ProgressView()
                    } else {
                        EmptyStateView("No Folders", systemImage: "folder")
                    }
                }
            }
            .navigationTitle("Folders")
            .motion(Motion.smooth, value: folders.map(\.id))
            .motion(Motion.smooth, value: isLoading)
            .navigationDestination(for: Folder.self) { FolderDetailView(folder: $0, session: session, services: services) }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("New Folder", systemImage: "plus") { showsNew = true }
                }
            }
            .sheet(isPresented: $showsNew) {
                NewFolderSheet { await load() }
            }
            .refreshableWithHaptics { await load() }
            .task { await load() }   // runs again when navigating back, so renames and deletions show up too
        }
    }

    private func load() async {
        guard let client = session.client else { return }
        do {
            folders = try await client.folders(rootOnly: true)
            error = nil
        } catch {
            // Interrupted by a tab switch: the list isn't empty, the next appearance reloads it.
            if Task.isCancelled { return }
            self.error = error.logged()
        }
        isLoading = false
    }
}
