import CoreGraphics
import Foundation

enum ResizeMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case original = "Taille originale"
    case longEdge = "Bord le plus long"
    case percentage = "Pourcentage"
    case width = "Largeur"
    case height = "Hauteur"

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .original:
            return L10n.text("resize.original")
        case .longEdge:
            return L10n.text("resize.long_edge")
        case .percentage:
            return L10n.text("resize.percentage")
        case .width:
            return L10n.text("resize.width")
        case .height:
            return L10n.text("resize.height")
        }
    }
}

enum SuffixMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case none = "Aucun"
    case presetName = "Nom du préréglage"
    case dimensions = "Dimensions"

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .none:
            return L10n.text("suffix.none")
        case .presetName:
            return L10n.text("suffix.preset_name")
        case .dimensions:
            return L10n.text("suffix.dimensions")
        }
    }
}

struct ResizeSettings: Codable, Equatable, Sendable {
    var mode: ResizeMode = .original
    var percentage: Double = 100
    var width: Double = 1920
    var height: Double = 1080
    var keepAspectRatio: Bool = true
    /// Longest side in pixels for `.longEdge` (the usual web/social export).
    var longEdge: Double = 2048

    private enum CodingKeys: String, CodingKey {
        case mode, percentage, width, height, keepAspectRatio, longEdge
    }
}

extension ResizeSettings {
    /// Tolerant decoding: presets saved by older versions lack newer fields.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = ResizeSettings()
        mode = try container.decodeIfPresent(ResizeMode.self, forKey: .mode) ?? defaults.mode
        percentage = try container.decodeIfPresent(Double.self, forKey: .percentage) ?? defaults.percentage
        width = try container.decodeIfPresent(Double.self, forKey: .width) ?? defaults.width
        height = try container.decodeIfPresent(Double.self, forKey: .height) ?? defaults.height
        keepAspectRatio = try container.decodeIfPresent(Bool.self, forKey: .keepAspectRatio) ?? defaults.keepAspectRatio
        longEdge = try container.decodeIfPresent(Double.self, forKey: .longEdge) ?? defaults.longEdge
    }
}

extension ResizeSettings {
    /// Output pixel size for a source whose *oriented* pixel size is `source`.
    /// Shared by the conversion engine and the size estimate so they agree.
    func targetSize(for source: CGSize) -> CGSize {
        let sourceWidth = max(source.width, 1)
        let sourceHeight = max(source.height, 1)
        var targetWidth = sourceWidth
        var targetHeight = sourceHeight

        switch mode {
        case .original:
            break
        case .longEdge:
            // Never enlarges: a photo already smaller than the limit is kept as is.
            let factor = min(1, CGFloat(max(1, longEdge)) / max(sourceWidth, sourceHeight))
            targetWidth = sourceWidth * factor
            targetHeight = sourceHeight * factor
        case .percentage:
            let factor = CGFloat(max(1, percentage)) / 100
            targetWidth = sourceWidth * factor
            targetHeight = sourceHeight * factor
        case .width:
            targetWidth = CGFloat(max(1, width))
            if keepAspectRatio {
                targetHeight = sourceHeight * (targetWidth / sourceWidth)
            }
        case .height:
            targetHeight = CGFloat(max(1, height))
            if keepAspectRatio {
                targetWidth = sourceWidth * (targetHeight / sourceHeight)
            }
        }

        return CGSize(
            width: max(1, targetWidth.rounded()),
            height: max(1, targetHeight.rounded())
        )
    }
}

enum FileConversionStatus: Equatable {
    case pending
    case processing
    case success(outputURL: URL, outputSize: Int64)
    case failure(message: String)
}

struct FileConversionItem: Identifiable, Equatable {
    let id = UUID()
    let inputURL: URL
    let inputSize: Int64
    var status: FileConversionStatus = .pending
    /// Upright pixel size read from the file header (nil until loaded).
    var pixelSize: CGSize?

    var filename: String { inputURL.lastPathComponent }
}

struct ConversionSettings: Sendable {
    var quality: Double = 0.8
    var resizeSettings = ResizeSettings()
    var outputFolder: URL?
    var removeMetadata: Bool = true
    var suffixMode: SuffixMode = .none
    var selectedPresetName: String?
}

struct ConversionPreset: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    var name: String
    var quality: Double
    var resizeSettings: ResizeSettings
    var removeMetadata: Bool
    var suffixMode: SuffixMode
    var isSystemPreset: Bool

    init(
        id: UUID = UUID(),
        name: String,
        quality: Double,
        resizeSettings: ResizeSettings,
        removeMetadata: Bool = true,
        suffixMode: SuffixMode = .none,
        isSystemPreset: Bool = false
    ) {
        self.id = id
        self.name = name
        self.quality = quality
        self.resizeSettings = resizeSettings
        self.removeMetadata = removeMetadata
        self.suffixMode = suffixMode
        self.isSystemPreset = isSystemPreset
    }

    var localizedDisplayName: String {
        guard isSystemPreset else { return name }

        switch name {
        case ConversionPresetStore.defaultPresetName:
            return L10n.text("preset.default")
        case ConversionPresetStore.wordpressThumbnailPresetName:
            return L10n.text("preset.wordpress_thumbnail")
        case ConversionPresetStore.webBannerPresetName:
            return L10n.text("preset.web_banner")
        default:
            return name
        }
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case quality
        case resizeSettings
        case removeMetadata
        case suffixMode
        case isSystemPreset
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        quality = try container.decode(Double.self, forKey: .quality)
        resizeSettings = try container.decode(ResizeSettings.self, forKey: .resizeSettings)
        removeMetadata = try container.decodeIfPresent(Bool.self, forKey: .removeMetadata) ?? true
        suffixMode = try container.decodeIfPresent(SuffixMode.self, forKey: .suffixMode) ?? .none
        isSystemPreset = try container.decodeIfPresent(Bool.self, forKey: .isSystemPreset) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(quality, forKey: .quality)
        try container.encode(resizeSettings, forKey: .resizeSettings)
        try container.encode(removeMetadata, forKey: .removeMetadata)
        try container.encode(suffixMode, forKey: .suffixMode)
        try container.encode(isSystemPreset, forKey: .isSystemPreset)
    }
}
