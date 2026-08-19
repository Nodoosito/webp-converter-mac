import SwiftUI

/// Shared column geometry so the header and rows stay aligned.
enum QueueLayout {
    static let thumb: CGFloat = 40
    static let nameMin: CGFloat = 150
    static let type: CGFloat = 56
    static let size: CGFloat = 84
    static let estimate: CGFloat = 92
    static let gain: CGFloat = 68
    static let status: CGFloat = 118
    static let action: CGFloat = 56
    static let rowSpacing: CGFloat = 10
}

/// The conversion queue panel (top-right zone): title bar, sortable column
/// header and the scrolling list of files.
@MainActor
struct FileQueueView: View {
    @ObservedObject var viewModel: ConversionViewModel
    let currentLanguage: AppLanguage

    var body: some View {
        LiquidGlassCard(cornerRadius: 16) {
            VStack(alignment: .leading, spacing: 8) {
                titleBar
                columnHeader
                Divider().opacity(0.4)
                list
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var titleBar: some View {
        HStack {
            Text(L10n.text("queue.title", language: currentLanguage))
                .font(.headline)
            Spacer()
            Button(L10n.text("queue.clear", language: currentLanguage)) {
                viewModel.clearAll()
            }
            .buttonStyle(.bordered)
            .disabled(viewModel.items.isEmpty || viewModel.isConverting)
        }
    }

    private var columnHeader: some View {
        HStack(spacing: QueueLayout.rowSpacing) {
            headerCell(L10n.text("table.thumbnail", language: currentLanguage), width: QueueLayout.thumb, alignment: .center)
            headerCell(L10n.text("table.name", language: currentLanguage), column: .name, minWidth: QueueLayout.nameMin, alignment: .leading)
            headerCell(L10n.text("table.type", language: currentLanguage), width: QueueLayout.type, alignment: .leading)
            headerCell(L10n.text("table.original_size", language: currentLanguage), column: .beforeSize, width: QueueLayout.size, alignment: .trailing)
            headerCell(L10n.text("table.estimate", language: currentLanguage), column: .afterSize, width: QueueLayout.estimate, alignment: .trailing)
            headerCell(L10n.text("table.gain", language: currentLanguage), column: .gain, width: QueueLayout.gain, alignment: .trailing)
            headerCell(L10n.text("table.status", language: currentLanguage), column: .status, width: QueueLayout.status, alignment: .leading)
            headerCell(L10n.text("table.action", language: currentLanguage), width: QueueLayout.action, alignment: .center)
        }
        .padding(.horizontal, 8)
        .frame(height: 22)
    }

    private var list: some View {
        List {
            ForEach(viewModel.sortedItems) { item in
                FileRow(
                    viewModel: viewModel,
                    item: item,
                    currentLanguage: currentLanguage,
                    isSelected: viewModel.selectedItemID == item.id
                )
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.clear)
    }

    // MARK: Header cells

    /// Non-sortable header cell (fixed width).
    private func headerCell(_ title: String, width: CGFloat, alignment: Alignment) -> some View {
        headerText(title)
            .frame(width: width, alignment: alignment)
    }

    /// Sortable header cell with a fixed width.
    private func headerCell(_ title: String, column: ConversionViewModel.SortColumn, width: CGFloat, alignment: Alignment) -> some View {
        sortButton(title, column: column, alignment: alignment)
            .frame(width: width, alignment: alignment)
    }

    /// Sortable header cell that flexes (used by the Name column).
    private func headerCell(_ title: String, column: ConversionViewModel.SortColumn, minWidth: CGFloat, alignment: Alignment) -> some View {
        sortButton(title, column: column, alignment: alignment)
            .frame(minWidth: minWidth, maxWidth: .infinity, alignment: alignment)
    }

    private func sortButton(_ title: String, column: ConversionViewModel.SortColumn, alignment: Alignment) -> some View {
        Button {
            viewModel.cycleSort(for: column)
        } label: {
            HStack(spacing: 4) {
                if alignment == .trailing { Spacer(minLength: 0) }
                headerText(title)
                if let symbol = viewModel.sortIndicator(for: column) {
                    Image(systemName: symbol)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                if alignment == .leading { Spacer(minLength: 0) }
            }
        }
        .buttonStyle(.plain)
    }

    private func headerText(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary.opacity(0.85))
    }
}
