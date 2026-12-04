import SwiftUI

/// Centre of the toolbar, like Xcode's activity area: what the app is doing,
/// in one line — ready, converting, done, or what went wrong.
@MainActor
struct ActivityView: View {
    @ObservedObject var viewModel: ConversionViewModel
    let currentLanguage: AppLanguage

    private func t(_ key: String) -> String { L10n.text(key, language: currentLanguage) }

    var body: some View {
        HStack(spacing: 10) {
            content
        }
        .font(.system(size: 12))
        .lineLimit(1)
        .padding(.horizontal, 12)
        .frame(minWidth: 280, idealWidth: 380, maxWidth: 460, minHeight: 26)
        .animation(.smooth(duration: 0.25), value: viewModel.isConverting)
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.isConverting {
            ProgressView(value: viewModel.progress)
                .progressViewStyle(.linear)
                .frame(width: 110)
            Text(L10n.format("activity.converting", language: currentLanguage, viewModel.processedCount, viewModel.totalCount))
                .monospacedDigit()
                .contentTransition(.numericText())
        } else if let error = viewModel.globalError {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(OrloColors.warn)
            Text(error)
                .help(error)
        } else if viewModel.totalCount > 0, viewModel.processedCount == viewModel.totalCount {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(OrloColors.good)
                .symbolEffect(.bounce, value: viewModel.processedCount)
            Text(L10n.format("activity.done", language: currentLanguage, viewModel.formattedTotalGain))
            if viewModel.settings.outputFolder != nil {
                Button(t("activity.show")) { viewModel.openOutputFolder() }
                    .buttonStyle(.link)
            }
        } else if viewModel.items.isEmpty {
            Text(t("activity.empty"))
                .foregroundStyle(.secondary)
        } else {
            Image(systemName: "photo.stack")
                .foregroundStyle(.secondary)
            Text(L10n.format(
                "activity.ready",
                language: currentLanguage,
                viewModel.totalCount,
                viewModel.formattedSize(viewModel.totalInputSize),
                viewModel.formattedSize(viewModel.expectedTotalOutputSize)
            ))
            .monospacedDigit()
        }
    }
}
