import SwiftUI

/// Interactive before/after comparator: a draggable vertical divider reveals the
/// original image on the left and the converted image on the right. Corner tags
/// show each side's file size.
struct BeforeAfterSlider: View {
    let original: NSImage
    let converted: NSImage
    let originalLabel: String
    let convertedLabel: String

    @State private var split: CGFloat = 0.5

    private let handleDiameter: CGFloat = 34

    var body: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width, 1)
            let clamped = min(max(split, 0.04), 0.96)
            let splitX = width * clamped

            ZStack(alignment: .leading) {
                image(original)

                image(converted)
                    .mask(alignment: .trailing) {
                        Rectangle().frame(width: max(width - splitX, 0))
                    }

                cornerTags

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
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(OrloColors.line, lineWidth: 1)
        )
    }

    private func image(_ nsImage: NSImage) -> some View {
        Image(nsImage: nsImage)
            .resizable()
            .scaledToFill()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
    }

    private var cornerTags: some View {
        VStack {
            HStack {
                tag(originalLabel, tint: OrloColors.text)
                Spacer()
                tag(convertedLabel, tint: OrloColors.accent)
            }
            Spacer()
        }
        .padding(12)
    }

    private func tag(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(OrloColors.line, lineWidth: 1))
    }

    private func divider(height: CGFloat) -> some View {
        ZStack {
            Rectangle()
                .fill(OrloColors.knob.opacity(0.9))
                .frame(width: 2, height: height)
                .orloGlow(10, opacity: 0.7)

            Circle()
                .fill(.ultraThinMaterial)
                .frame(width: handleDiameter, height: handleDiameter)
                .overlay(Circle().stroke(OrloColors.knob.opacity(0.6), lineWidth: 1))
                .orloGlow(12, opacity: 0.5)
                .overlay(
                    Image(systemName: "chevron.left.chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(OrloColors.knob)
                )
        }
    }
}
