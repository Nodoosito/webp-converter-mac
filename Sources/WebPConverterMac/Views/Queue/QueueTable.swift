import SwiftUI

/// The conversion queue as a native table: sortable columns, the selection
/// drives the comparator, context menu / double-click / Delete key act on files.
@MainActor
struct QueueTable: View {
    @ObservedObject var viewModel: ConversionViewModel
    let currentLanguage: AppLanguage

    private func t(_ key: String) -> String { L10n.text(key, language: currentLanguage) }

    var body: some View {
        if viewModel.items.isEmpty {
            emptyState
        } else {
            table
        }
    }

    private var selection: Binding<UUID?> {
        Binding(
            get: { viewModel.selectedItemID },
            set: { viewModel.updateSelectedItem(id: $0) }
        )
    }

    private var table: some View {
        Table(viewModel.sortedItems, selection: selection, sortOrder: $viewModel.sortOrder) {
            TableColumn(t("table.name"), value: \.filename) { item in
                HStack(spacing: 10) {
                    FileThumbnail(url: item.inputURL, side: 30)
                    Text(item.filename)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .padding(.vertical, 3)
            }
            .width(min: 180, ideal: 280)

            TableColumn(t("table.type"), value: \.typeLabel) { item in
                Text(item.typeLabel)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .width(min: 44, ideal: 56)

            TableColumn(t("table.original_size"), value: \.inputSize) { item in
                Text(viewModel.formattedSize(item.inputSize))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .width(min: 70, ideal: 88)

            TableColumn(t("table.estimate"), value: \.pixelCount) { item in
                Text(viewModel.displayEstimatedSize(for: item))
                    .monospacedDigit()
            }
            .width(min: 76, ideal: 96)

            TableColumn(t("table.gain"), value: \.gainSortValue) { item in
                GainText(text: viewModel.displayGain(for: item), isConverted: isConverted(item))
            }
            .width(min: 56, ideal: 68)

            TableColumn(t("table.status"), value: \.statusRank) { item in
                StatusIndicator(status: item.status, currentLanguage: currentLanguage)
            }
            .width(min: 100, ideal: 124)
        }
        .contextMenu(forSelectionType: UUID.self) { ids in
            if ids.count == 1, let item = items(for: ids).first {
                Button(t("queue.reveal")) { viewModel.revealInFinder(item) }
                Divider()
            }
            Button(t("queue.remove"), role: .destructive) { viewModel.removeItems(ids: ids) }
                .disabled(viewModel.isConverting)
        } primaryAction: { ids in
            if let item = items(for: ids).first { viewModel.revealInFinder(item) }
        }
        .onDeleteCommand {
            guard !viewModel.isConverting, let id = viewModel.selectedItemID else { return }
            viewModel.removeItems(ids: [id])
        }
        .scrollContentBackground(.hidden)
        .alternatingRowBackgrounds(.disabled)
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label(t("queue.empty.title"), systemImage: "photo.stack")
        } description: {
            Text(t("queue.empty.subtitle"))
        } actions: {
            Button(t("button.add_files")) { viewModel.addFilesFromPanel() }
                .orloProminentButton()
                .controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func items(for ids: Set<UUID>) -> [FileConversionItem] {
        viewModel.items.filter { ids.contains($0.id) }
    }

    private func isConverted(_ item: FileConversionItem) -> Bool {
        if case .success = item.status { return true }
        return false
    }
}

/// Status of a file: an SF Symbol and a short label, coloured by state.
struct StatusIndicator: View {
    let status: FileConversionStatus
    let currentLanguage: AppLanguage

    /// `.increased` inside a selected row: state colours would vanish on the
    /// selection highlight, so the label follows the row's text colour there.
    @Environment(\.backgroundProminence) private var prominence

    var body: some View {
        switch status {
        case .pending:
            label("circle.dashed", L10n.text("status.pending", language: currentLanguage), .secondary)
        case .processing:
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini)
                Text(L10n.text("status.processing", language: currentLanguage))
                    .foregroundStyle(prominence == .increased ? AnyShapeStyle(.primary) : AnyShapeStyle(OrloColors.warn))
            }
        case .success:
            label("checkmark.circle.fill", L10n.text("status.success", language: currentLanguage), OrloColors.good)
        case .failure(let message):
            label("exclamationmark.triangle.fill", message, OrloColors.bad)
                .help(message)
        }
    }

    private func label(_ symbol: String, _ text: String, _ color: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
            Text(text).lineLimit(1)
        }
        .foregroundStyle(prominence == .increased ? AnyShapeStyle(.primary) : AnyShapeStyle(color))
    }
}

/// Saving in the gain column: green once converted, readable on a selected row.
private struct GainText: View {
    let text: String
    let isConverted: Bool
    @Environment(\.backgroundProminence) private var prominence

    var body: some View {
        Text(text)
            .monospacedDigit()
            .fontWeight(.semibold)
            .foregroundStyle(
                prominence == .increased ? AnyShapeStyle(.primary)
                    : isConverted ? AnyShapeStyle(OrloColors.good) : AnyShapeStyle(.secondary)
            )
    }
}
