import SwiftUI

/// A single row of the conversion queue.
@MainActor
struct FileRow: View {
    @ObservedObject var viewModel: ConversionViewModel
    let item: FileConversionItem
    let currentLanguage: AppLanguage
    let isSelected: Bool

    private var typeLabel: String {
        let ext = item.inputURL.pathExtension
        return ext.isEmpty ? "—" : ext.uppercased()
    }

    var body: some View {
        HStack(spacing: QueueLayout.rowSpacing) {
            FileThumbnail(url: item.inputURL)
                .frame(width: QueueLayout.thumb, alignment: .center)

            Text(item.filename)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(minWidth: QueueLayout.nameMin, maxWidth: .infinity, alignment: .leading)

            Text(typeLabel)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(width: QueueLayout.type, alignment: .leading)

            Text(viewModel.formattedSize(item.inputSize))
                .font(.system(.callout, design: .monospaced))
                .frame(width: QueueLayout.size, alignment: .trailing)

            Text(viewModel.displayEstimatedSize(for: item))
                .font(.system(.callout, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: QueueLayout.estimate, alignment: .trailing)

            Text(viewModel.displayGain(for: item))
                .font(.callout.weight(.medium))
                .foregroundStyle(gainColor)
                .frame(width: QueueLayout.gain, alignment: .trailing)

            StatusIndicator(status: item.status, currentLanguage: currentLanguage)
                .frame(width: QueueLayout.status, alignment: .leading)

            Button(role: .destructive) {
                viewModel.removeItem(item)
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .disabled(viewModel.isConverting)
            .frame(width: QueueLayout.action, alignment: .center)
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 8)
        .frame(height: 48)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? OrloColors.accent.opacity(0.25) : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            viewModel.updateSelectedItem(id: item.id)
        }
    }

    private var gainColor: Color {
        if case .success = item.status {
            return .green
        }
        return .secondary
    }
}

/// Compact status representation for a queue row.
struct StatusIndicator: View {
    let status: FileConversionStatus
    let currentLanguage: AppLanguage

    var body: some View {
        switch status {
        case .pending:
            label("clock", L10n.text("status.pending", language: currentLanguage), .secondary)
        case .processing:
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                Text(L10n.text("status.processing", language: currentLanguage))
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        case .success:
            label("checkmark.circle.fill", L10n.text("status.success", language: currentLanguage), .green)
        case .failure(let message):
            label("exclamationmark.triangle.fill", message, .red, lineLimit: 2)
        }
    }

    private func label(_ symbol: String, _ text: String, _ color: Color, lineLimit: Int = 1) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.caption)
            Text(text)
                .font(.caption)
                .lineLimit(lineLimit)
        }
        .foregroundStyle(color)
    }
}
