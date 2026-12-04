import SwiftUI

/// Bottom of the main area: before / after comparator for the selected photo.
@MainActor
struct ComparatorPane: View {
    @ObservedObject var viewModel: ConversionViewModel
    let currentLanguage: AppLanguage

    private func t(_ key: String) -> String { L10n.text(key, language: currentLanguage) }

    var body: some View {
        Group {
            if let original = viewModel.originalPreview, let originalImage = original.image {
                if let converted = viewModel.convertedPreview, let convertedImage = converted.image {
                    BeforeAfterSlider(
                        original: originalImage,
                        converted: convertedImage,
                        originalLabel: "\(t("preview.original")) · \(viewModel.formattedSize(original.fileSize))",
                        convertedLabel: "WebP · \(viewModel.formattedSize(converted.fileSize))"
                    )
                    .aspectRatio(aspectRatio(of: originalImage), contentMode: .fit)
                } else {
                    originalOnly(originalImage)
                }
            } else if viewModel.selectedItem != nil {
                ProgressView()
            } else {
                ContentUnavailableView(
                    t("preview.title"),
                    systemImage: "rectangle.split.2x1",
                    description: Text(t("preview.select"))
                )
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Not converted yet: the original, with a hint that converting unlocks
    /// the comparison.
    private func originalOnly(_ image: NSImage) -> some View {
        VStack(spacing: 12) {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(OrloColors.line, lineWidth: 1))
            Label(t("preview.convert_hint"), systemImage: "rectangle.split.2x1")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .fixedSize()
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .orloGlass(in: Capsule())
        }
    }

    private func aspectRatio(of image: NSImage) -> CGFloat {
        image.size.height > 0 ? image.size.width / image.size.height : 1
    }
}
