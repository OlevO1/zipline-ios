import SwiftUI
import ZiplineKit

/// Tags as horizontally scrolling, solid chips. With a `selection`, the chips can be selected (several too).
public struct TagChips: View {
    private let tags: [Tag]
    private let selection: Binding<Set<String>>?

    public init(tags: [Tag]) {
        self.tags = tags
        self.selection = nil
    }

    /// Selectable variant: `selection` holds the IDs of the chosen tags.
    public init(tags: [Tag], selection: Binding<Set<String>>) {
        self.tags = tags
        self.selection = selection
    }

    public var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Theme.smallSpacing) {
                ForEach(tags) { tag in
                    if let selection {
                        Button {
                            toggle(tag.id, in: selection)
                        } label: {
                            TagChip(tag: tag, isSelected: selection.wrappedValue.contains(tag.id))
                        }
                        .buttonStyle(.pressable)
                        .accessibilityAddTraits(selection.wrappedValue.contains(tag.id) ? .isSelected : [])
                    } else {
                        TagChip(tag: tag, isSelected: false)
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .sensoryFeedback(.selection, trigger: selection?.wrappedValue)
        .motion(Motion.snappy, value: selection?.wrappedValue)
    }

    private func toggle(_ id: String, in selection: Binding<Set<String>>) {
        if selection.wrappedValue.contains(id) {
            selection.wrappedValue.remove(id)
        } else {
            selection.wrappedValue.insert(id)
        }
    }
}

private struct TagChip: View {
    let tag: Tag
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 6) {
            // Selection is shown by a checkmark too, not only by color.
            if isSelected {
                Image(systemName: "checkmark")
                    .font(.caption2.weight(.bold))
            } else {
                Circle()
                    .fill(Theme.color(hex: tag.color))
                    .frame(width: 8, height: 8)
            }
            Text(tag.name)
                .font(.subheadline)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(isSelected ? AnyShapeStyle(.tint.opacity(0.2)) : AnyShapeStyle(Theme.placeholderBackground), in: .capsule)
    }
}
