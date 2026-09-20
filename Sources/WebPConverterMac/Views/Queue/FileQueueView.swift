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
    static let action: CGFloat = 44
    static let rowSpacing: CGFloat = 10
}

/// The conversion queue panel (top-right zone): title bar, sortable column
/// header and the scrolling list of files.
@MainActor
struct FileQueueView: View {
    @ObservedObject var viewModel: ConversionViewModel
    let currentLanguage: AppLanguage

    var body: some View {
        LiquidGlassCard(cornerRadius: 16, padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                titleBar
                if viewModel.items.isEmpty {
                    emptyState
                } else {
                    columnHeader
                    list
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "photo.stack")
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(OrloColors.accent)
                .orloGlow(16, opacity: 0.3)
            VStack(spacing: 6) {
                Text(L10n.text("queue.empty.title", language: currentLanguage))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(OrloColors.text)
                Text(L10n.text("queue.empty.subtitle", language: currentLanguage))
                    .font(.system(size: 12))
                    .foregroundStyle(OrloColors.text3)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(OrloColors.line, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                .padding(14)
        )
    }

    private var titleBar: some View {
        HStack {
            Text(L10n.text("queue.title", language: currentLanguage))
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(OrloColors.text)
            Spacer()
            Button(L10n.text("queue.clear", language: currentLanguage)) {
                viewModel.clearAll()
            }
            .buttonStyle(.plain)
            .font(.system(size: 12))
            .foregroundStyle(viewModel.items.isEmpty || viewModel.isConverting ? OrloColors.text3 : OrloColors.text2)
            .disabled(viewModel.items.isEmpty || viewModel.isConverting)
        }
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }

    private var columnHeader: some View {
        HStack(spacing: QueueLayout.rowSpacing) {
            headerCell("", width: QueueLayout.thumb, alignment: .leading)
            headerCell(L10n.text("table.name", language: currentLanguage), column: .name, minWidth: QueueLayout.nameMin, alignment: .leading)
            headerCell(L10n.text("table.type", language: currentLanguage), width: QueueLayout.type, alignment: .leading)
            headerCell(L10n.text("table.original_size", language: currentLanguage), column: .beforeSize, width: QueueLayout.size, alignment: .trailing)
            headerCell(L10n.text("table.estimate", language: currentLanguage), column: .afterSize, width: QueueLayout.estimate, alignment: .trailing)
            headerCell(L10n.text("table.gain", language: currentLanguage), column: .gain, width: QueueLayout.gain, alignment: .trailing)
            headerCell(L10n.text("table.status", language: currentLanguage), column: .status, width: QueueLayout.status, alignment: .leading)
            headerCell(L10n.text("table.action", language: currentLanguage), width: QueueLayout.action, alignment: .center)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
        .overlay(alignment: .bottom) {
            Rectangle().fill(OrloColors.line).frame(height: 1)
        }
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
                .listRowInsets(EdgeInsets(top: 2, leading: 10, bottom: 2, trailing: 10))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.clear)
    }

    // MARK: Header cells

    private func headerCell(_ title: String, width: CGFloat, alignment: Alignment) -> some View {
        headerText(title)
            .frame(width: width, alignment: alignment)
    }

    private func headerCell(_ title: String, column: ConversionViewModel.SortColumn, width: CGFloat, alignment: Alignment) -> some View {
        sortButton(title, column: column, alignment: alignment)
            .frame(width: width, alignment: alignment)
    }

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
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(OrloColors.accent)
                }
                if alignment == .leading { Spacer(minLength: 0) }
            }
        }
        .buttonStyle(.plain)
    }

    private func headerText(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .semibold))
            .textCase(.uppercase)
            .kerning(0.5)
            .foregroundStyle(OrloColors.text3)
    }
}
