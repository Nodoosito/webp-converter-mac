import SwiftUI

/// Interactive before/after comparator: a draggable divider reveals the
/// original on the left and the converted image on the right. The handle and
/// the size tags are Liquid Glass (material on macOS 14–15).
struct BeforeAfterSlider: View {
    let original: NSImage
    let converted: NSImage
    let originalLabel: String
    let convertedLabel: String

    @State private var split: CGFloat = 0.5

    var body: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width, 1)
            let splitX = width * min(max(split, 0.03), 0.97)

            ZStack(alignment: .leading) {
                image(original)
                image(converted)
                    .mask(alignment: .trailing) {
                        Rectangle().frame(width: max(width - splitX, 0))
                    }

                Rectangle()
                    .fill(.white.opacity(0.9))
                    .frame(width: 1.5)
                    .shadow(color: .black.opacity(0.35), radius: 3)
                    .position(x: splitX, y: proxy.size.height / 2)
                    .frame(height: proxy.size.height)

                Image(systemName: "chevron.left.chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 36, height: 36)
                    .orloGlass(in: Circle(), interactive: true)
                    .position(x: splitX, y: proxy.size.height / 2)
            }
            .overlay(alignment: .topLeading) { tag(originalLabel) }
            .overlay(alignment: .topTrailing) { tag(convertedLabel) }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { split = min(max($0.location.x / width, 0), 1) }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(originalLabel) / \(convertedLabel)")
            .accessibilityValue("\(Int(split * 100)) %")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: split = min(split + 0.1, 1)
                case .decrement: split = max(split - 0.1, 0)
                @unknown default: break
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(OrloColors.line, lineWidth: 1))
    }

    private func image(_ nsImage: NSImage) -> some View {
        Image(nsImage: nsImage)
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
    }

    private func tag(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .monospacedDigit()
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .orloGlass(in: Capsule())
            .padding(10)
    }
}
