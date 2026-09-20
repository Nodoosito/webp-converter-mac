import SwiftUI

/// Center/bottom-right zone: the dynamic before/after comparator, or a clean
/// placeholder when no file is selected.
@MainActor
struct PreviewComparatorView: View {
    @ObservedObject var viewModel: ConversionViewModel
    let currentLanguage: AppLanguage

    var body: some View {
        LiquidGlassCard(cornerRadius: 16, padding: 18) {
            VStack(spacing: 14) {
                Text(L10n.text("preview.title", language: currentLanguage))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(OrloColors.text)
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
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(OrloColors.surface2)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(OrloColors.line, lineWidth: 1)
            )
            .overlay(
                VStack(spacing: 12) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 30, weight: .light))
                        .foregroundStyle(OrloColors.text3)
                    Text(viewModel.previewMessage)
                        .foregroundStyle(OrloColors.text3)
                        .font(.system(size: 13))
                        .multilineTextAlignment(.center)
                }
                .padding()
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func sizedLabel(_ key: String, size: Int64) -> String {
        "\(L10n.text(key, language: currentLanguage)) · \(viewModel.formattedSize(size))"
    }
}
