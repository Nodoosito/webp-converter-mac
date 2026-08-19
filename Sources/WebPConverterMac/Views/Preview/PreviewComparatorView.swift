import SwiftUI

/// Center/bottom-right zone: the dynamic before/after comparator, or a clean
/// placeholder when no file is selected.
@MainActor
struct PreviewComparatorView: View {
    @ObservedObject var viewModel: ConversionViewModel
    let currentLanguage: AppLanguage

    var body: some View {
        LiquidGlassCard(cornerRadius: 16) {
            VStack(spacing: 12) {
                Text(L10n.text("preview.title", language: currentLanguage))
                    .font(.headline)
                    .frame(maxWidth: .infinity, alignment: .center)

                content
            }
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 300)
    }

    @ViewBuilder
    private var content: some View {
        if let original = viewModel.originalPreview,
           let originalImage = original.image,
           let converted = viewModel.convertedPreview,
           let convertedImage = converted.image {
            BeforeAfterSlider(
                original: originalImage,
                converted: convertedImage,
                originalLabel: sizedLabel("preview.original", size: original.fileSize),
                convertedLabel: sizedLabel("preview.converted", size: converted.fileSize)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(.quaternary.opacity(0.4))
            .overlay(
                VStack(spacing: 10) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 28, weight: .light))
                        .foregroundStyle(.secondary)
                    Text(viewModel.previewMessage)
                        .foregroundStyle(.secondary)
                        .font(.callout)
                        .multilineTextAlignment(.center)
                }
                .padding()
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func sizedLabel(_ key: String, size: Int64) -> String {
        "\(L10n.text(key, language: currentLanguage)) (\(viewModel.formattedSize(size)))"
    }
}
