import SwiftUI
import ZiplineKit
import ZiplineUI

/// The gallery's top bar: filter and sort on the left, selection and "+" on the right.
struct GalleryToolbar<AddMenu: View>: ToolbarContent {
    @Binding var criteria: GalleryCriteria
    @Binding var isSelecting: Bool
    @ViewBuilder let addMenu: AddMenu

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Menu("Filter", systemImage: "line.3.horizontal.decrease") {
                Picker("Filter", selection: $criteria.filter) {
                    ForEach(GalleryFilter.allCases) { filter in
                        Text(filter.title).tag(filter)
                    }
                }
                .pickerStyle(.inline)
                Picker("Sort", selection: $criteria.sort) {
                    ForEach(GallerySort.allCases) { sort in
                        Text(sort.title).tag(sort)
                    }
                }
                .pickerStyle(.inline)
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button(isSelecting ? "Done" : "Select") {
                Motion.animate(Motion.snappy) { isSelecting.toggle() }
            }
        }
        if !isSelecting {
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            ToolbarItem(placement: .topBarTrailing) {
                addMenu
            }
        }
    }
}
