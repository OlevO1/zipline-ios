import SwiftUI
import ZiplineKit

/// A file grid of square cells, with paging.
///
/// It doesn't scroll by itself: the caller puts it in a `ScrollView` (so another section can go above it)
/// and provides the empty state. The grid handles the first load, paging, and the loading and error states.
/// It takes the client from the `SessionManager` in the environment.
public struct FileGrid<MenuContent: View>: View {
    private let model: FileListModel
    private let selection: Binding<Set<String>>?
    private let onOpen: (ZiplineFile) -> Void
    private let menu: (ZiplineFile) -> MenuContent
    private let zoomNamespace: Namespace.ID?

    @Environment(SessionManager.self) private var session
    @ScaledMetric private var minimumCellWidth = Theme.gridMinimumCellWidth
    @State private var width: CGFloat = 0
    @State private var taps = 0

    /// - Parameters:
    ///   - selection: if not nil, selection mode: a tap selects and the cells show a checkmark.
    ///   - zoomNamespace: if not nil, the cells are the sources of the viewer's zoom transition.
    ///   - contextMenu: the cell's long-press menu (none in selection mode).
    public init(
        model: FileListModel,
        selection: Binding<Set<String>>? = nil,
        onOpen: @escaping (ZiplineFile) -> Void,
        zoomNamespace: Namespace.ID? = nil,
        @ViewBuilder contextMenu: @escaping (ZiplineFile) -> MenuContent
    ) {
        self.model = model
        self.selection = selection
        self.onOpen = onOpen
        self.menu = contextMenu
        self.zoomNamespace = zoomNamespace
    }

    public var body: some View {
        let columns = Theme.gridColumnCount(width: width, minimumCellWidth: minimumCellWidth)
        let cellSize = Theme.gridCellSize(width: width, columns: columns)

        VStack(spacing: Theme.spacing) {
            if let error = model.error {
                ErrorBanner(error, retry: reload)
                    .padding(.horizontal, Theme.spacing)
            }
            if let client = session.client, width > 0 {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.fixed(cellSize), spacing: Theme.gridSpacing), count: columns),
                    spacing: Theme.gridSpacing
                ) {
                    ForEach(model.files) { file in
                        FileGridCell(
                            file: file,
                            client: client,
                            size: cellSize,
                            isSelected: selection.map { $0.wrappedValue.contains(file.id) },
                            action: { tap(file) }
                        )
                        .zoomSource(id: file.id, in: zoomNamespace)
                        .contextMenu {
                            if selection == nil { menu(file) }
                        }
                        .onAppear { loadMore(at: file) }
                    }
                }
            }
            if model.isLoading {
                ProgressView()
                    .padding()
                    .accessibilityLabel("Loading")
            }
        }
        .frame(maxWidth: .infinity)
        .motion(Motion.smooth, value: model.isLoading)
        .motion(Motion.smooth, value: model.error)
        .sensoryFeedback(.selection, trigger: taps)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .task {
            if model.files.isEmpty && !model.isLoading { await model.refresh() }
        }
    }

    private func tap(_ file: ZiplineFile) {
        // Only a selection change gives a haptic, plain opening doesn't.
        guard let selection else { return onOpen(file) }
        taps += 1
        if selection.wrappedValue.contains(file.id) {
            selection.wrappedValue.remove(file.id)
        } else {
            selection.wrappedValue.insert(file.id)
        }
    }

    /// Not run in the cell's `.task`: a started page load must not be cancelled when the cell scrolls out.
    private func loadMore(at file: ZiplineFile) {
        Task { await model.loadMoreIfNeeded(currentID: file.id) }
    }

    private func reload() {
        Task { await model.refresh() }
    }
}

public extension FileGrid where MenuContent == EmptyView {
    init(model: FileListModel, selection: Binding<Set<String>>? = nil, onOpen: @escaping (ZiplineFile) -> Void) {
        self.init(model: model, selection: selection, onOpen: onOpen) { _ in EmptyView() }
    }
}

private struct FileGridCell: View {
    let file: ZiplineFile
    let client: ZiplineClient
    let size: CGFloat
    /// nil = no selection mode.
    let isSelected: Bool?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            FileThumbnail(file: file, client: client, size: size)
                .overlay(alignment: .bottomTrailing) {
                    if let isSelected {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .symbolRenderingMode(.palette)
                            .contentTransition(.symbolEffect(.replace))
                            .foregroundStyle(.white, isSelected ? AnyShapeStyle(Theme.accentFill) : AnyShapeStyle(.black.opacity(0.35)))
                            .padding(5)
                            .accessibilityHidden(true)
                    }
                }
                .opacity(isSelected == true ? 0.7 : 1)
                .motion(Motion.snappy, value: isSelected)
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(isSelected == true ? .isSelected : [])
    }
}
