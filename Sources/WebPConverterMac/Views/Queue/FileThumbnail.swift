import SwiftUI

/// Asynchronous 40×40 thumbnail for a queue row. Decodes off the main actor via
/// `ThumbnailLoader` and shows a neutral placeholder until ready.
struct FileThumbnail: View {
    let url: URL
    var side: CGFloat = 40

    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.secondary.opacity(0.15))
                    .overlay(
                        Image(systemName: "photo")
                            .font(.system(size: side * 0.4))
                            .foregroundStyle(.secondary.opacity(0.5))
                    )
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .task(id: url) {
            image = await ThumbnailLoader.shared.thumbnail(for: url, maxPixel: Int(side * 2))
        }
    }
}
