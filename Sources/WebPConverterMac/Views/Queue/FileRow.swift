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
            FileThumbnail(url: item.inputURL, side: 34)
                .frame(width: QueueLayout.thumb, alignment: .leading)

            Text(item.filename)
                .font(.system(size: 13))
                .foregroundStyle(OrloColors.text)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(minWidth: QueueLayout.nameMin, maxWidth: .infinity, alignment: .leading)

            HStack {
                Text(typeLabel)
                    .font(.system(size: 10, weight: .semibold))
                    .kerning(0.4)
                    .foregroundStyle(OrloColors.text2)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(OrloColors.surface3, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .frame(width: QueueLayout.type, alignment: .leading)

            Text(viewModel.formattedSize(item.inputSize))
                .font(.system(size: 12))
                .monospacedDigit()
                .foregroundStyle(OrloColors.text2)
                .frame(width: QueueLayout.size, alignment: .trailing)

            Text(viewModel.displayEstimatedSize(for: item))
                .font(.system(size: 12))
                .monospacedDigit()
                .foregroundStyle(OrloColors.text)
                .frame(width: QueueLayout.estimate, alignment: .trailing)

            Text(viewModel.displayGain(for: item))
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(gainColor)
                .frame(width: QueueLayout.gain, alignment: .trailing)

            StatusIndicator(status: item.status, currentLanguage: currentLanguage)
                .frame(width: QueueLayout.status, alignment: .leading)

            Button(role: .destructive) {
                viewModel.removeItem(item)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 13))
                    .foregroundStyle(OrloColors.text3)
            }
            .buttonStyle(.plain)
            .disabled(viewModel.isConverting)
            .frame(width: QueueLayout.action, alignment: .center)
        }
        .padding(.vertical, 7)
        .padding(.horizontal, 10)
        .frame(height: 48)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isSelected ? OrloColors.accent.opacity(0.14) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(isSelected ? OrloColors.lineStrong : Color.clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            viewModel.updateSelectedItem(id: item.id)
        }
    }

    private var gainColor: Color {
        if case .success = item.status {
            return OrloColors.good
        }
        return OrloColors.text3
    }
}

/// Compact status representation with a glowing state dot.
struct StatusIndicator: View {
    let status: FileConversionStatus
    let currentLanguage: AppLanguage

    var body: some View {
        switch status {
        case .pending:
            dotLabel(OrloColors.text3, L10n.text("status.pending", language: currentLanguage), glow: false)
        case .processing:
            dotLabel(OrloColors.warn, L10n.text("status.processing", language: currentLanguage), glow: true)
        case .success:
            dotLabel(OrloColors.good, L10n.text("status.success", language: currentLanguage), glow: true)
        case .failure(let message):
            dotLabel(OrloColors.bad, message, glow: true, lineLimit: 2)
        }
    }

    private func dotLabel(_ color: Color, _ text: String, glow: Bool, lineLimit: Int = 1) -> some View {
        HStack(spacing: 7) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
                .shadow(color: glow ? color.opacity(0.8) : .clear, radius: 4)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(color)
                .lineLimit(lineLimit)
        }
    }
}
