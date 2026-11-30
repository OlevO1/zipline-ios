import SwiftUI
import ZiplineKit
import ZiplineUI

struct TagsView: View {
    @Environment(SessionManager.self) private var session
    @State private var tags: [Tag] = []
    @State private var swipeCommits = 0
    @State private var error: ZiplineError?
    @State private var isLoading = true
    @State private var editing: Tag?
    @State private var showsNew = false

    var body: some View {
        List {
            if let error {
                ErrorBanner(error) { Task { await load() } }
            }
            ForEach(tags) { tag in
                Button {
                    editing = tag
                } label: {
                    HStack {
                        Circle()
                            .fill(Theme.color(hex: tag.color))
                            .frame(width: 12, height: 12)
                            .accessibilityHidden(true)
                        Text(tag.name)
                        Spacer()
                        if let count = tag.fileCount {
                            Text(count.counted("file"))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }
                .tint(.primary)
                .swipeActions {
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        Task { await delete(tag) }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .overlay {
            if tags.isEmpty, error == nil {
                if isLoading {
                    ProgressView()
                } else {
                    EmptyStateView("No Tags", systemImage: "tag")
                }
            }
        }
        .navigationTitle("Tags")
        .motion(Motion.smooth, value: tags.map(\.id))
        .motion(Motion.smooth, value: isLoading)
        .sensoryFeedback(.commit, trigger: swipeCommits)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New Tag", systemImage: "plus") { showsNew = true }
            }
        }
        .sheet(isPresented: $showsNew) {
            TagEditor(existing: nil) { await load() }
        }
        .sheet(item: $editing) { tag in
            TagEditor(existing: tag) { await load() }
        }
        .refreshableWithHaptics { await load() }
        .task { await load() }
    }

    private func load() async {
        guard let client = session.client else { return }
        do {
            tags = try await client.tags()
            error = nil
        } catch {
            // Interrupted by a tab switch: the list isn't empty, the next appearance reloads it.
            if Task.isCancelled { return }
            self.error = error.logged()
        }
        isLoading = false
    }

    private func delete(_ tag: Tag) async {
        swipeCommits += 1
        guard let client = session.client else { return }
        do {
            try await client.deleteTag(id: tag.id)
            tags.removeAll { $0.id == tag.id }
        } catch {
            self.error = error.logged()
        }
    }
}
