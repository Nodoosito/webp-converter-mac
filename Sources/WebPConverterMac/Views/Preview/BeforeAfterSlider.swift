import SwiftUI

/// Interactive before/after comparator: a draggable vertical divider reveals the
/// original image on the left and the converted image on the right. Corner
/// labels show each side's file size.
struct BeforeAfterSlider: View {
    let original: NSImage
    let converted: NSImage
    let originalLabel: String
    let convertedLabel: String

    @State private var split: CGFloat = 0.5

    private let handleDiameter: CGFloat = 28

    var body: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width, 1)
            let clamped = min(max(split, 0), 1)
            let splitX = width * clamped

            ZStack(alignment: .leading) {
                image(original)

                image(converted)
                    .mask(alignment: .trailing) {
                        Rectangle().frame(width: max(width - splitX, 0))
                    }

                cornerLabels

                divider(height: proxy.size.height)
                    .position(x: splitX, y: proxy.size.height / 2)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        split = min(max(value.location.x / width, 0), 1)
                    }
            )
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(OrloColors.accent, lineWidth: 1.5)
        )
    }

    private func image(_ nsImage: NSImage) -> some View {
        Image(nsImage: nsImage)
            .resizable()
            .scaledToFit()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var cornerLabels: some View {
        VStack {
            HStack {
                tag(originalLabel)
                Spacer()
                tag(convertedLabel)
            }
            Spacer()
        }
        .padding(8)
    }

    private func tag(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.black.opacity(0.45), in: Capsule())
    }

    private func divider(height: CGFloat) -> some View {
        ZStack {
            Rectangle()
                .fill(Color.white.opacity(0.9))
                .frame(width: 2, height: height)

            Circle()
                .fill(Color.white)
                .frame(width: handleDiameter, height: handleDiameter)
                .shadow(radius: 2, y: 1)
                .overlay(
                    Image(systemName: "arrow.left.and.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(OrloColors.primary)
                )
        }
    }
}
