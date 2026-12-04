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
    /// Name built from a pattern of tokens, see `OutputNamer`.
    case custom = "Personnalisé"

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .none:
            return L10n.text("suffix.none")
        case .presetName:
            return L10n.text("suffix.preset_name")
        case .dimensions:
            return L10n.text("suffix.dimensions")
        case .custom:
            return L10n.text("suffix.custom")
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

/// Sort keys for the queue table — all `Comparable`, as `KeyPathComparator` needs.
extension FileConversionItem {
    var typeLabel: String {
        let ext = inputURL.pathExtension
        return ext.isEmpty ? "—" : ext.uppercased()
    }

    var pixelCount: Double {
        pixelSize.map { $0.width * $0.height } ?? 0
    }

    /// Size change in percent once converted (more negative = bigger saving);
    /// files not converted yet sort last.
    var gainSortValue: Double {
        guard case .success(_, let outputSize) = status, inputSize > 0 else { return .greatestFiniteMagnitude }
        return Double(outputSize - inputSize) / Double(inputSize) * 100
    }

    var statusRank: Int {
        switch status {
        case .processing: return 0
        case .success: return 1
        case .failure: return 2
        case .pending: return 3
        }
    }
}

/// Colour space of the WebP output.
enum ColorProfile: String, CaseIterable, Identifiable, Codable, Sendable {
    /// Web standard. Written untagged (browsers assume sRGB): smallest file.
    case sRGB = "sRGB"
    /// Wide gamut for recent Mac / iPhone screens, ICC profile embedded.
    case displayP3 = "Display P3"
    /// Keeps the photo's own RGB space (e.g. Adobe RGB), ICC profile embedded.
    case original = "Original"

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .sRGB: return L10n.text("color.srgb")
        case .displayP3: return L10n.text("color.display_p3")
        case .original: return L10n.text("color.original")
        }
    }
}

/// Output sharpening applied after resizing (downscaling softens detail).
enum SharpeningLevel: String, CaseIterable, Identifiable, Codable, Sendable {
    case none
    case light
    case standard
    case strong

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .none: return L10n.text("sharpening.none")
        case .light: return L10n.text("sharpening.light")
        case .standard: return L10n.text("sharpening.standard")
        case .strong: return L10n.text("sharpening.strong")
        }
    }
}

/// Which metadata the WebP output keeps.
enum MetadataPolicy: String, CaseIterable, Identifiable, Codable, Sendable {
    /// Nothing at all — the lightest file.
    case none
    /// Author and copyright only (EXIF Artist/Copyright, IPTC/XMP rights & credits).
    case copyrightOnly
    /// Everything except GPS position and camera/lens serial numbers.
    case allButLocation
    /// Everything the source carries.
    case all

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .none: return L10n.text("metadata.none")
        case .copyrightOnly: return L10n.text("metadata.copyright_only")
        case .allButLocation: return L10n.text("metadata.all_but_location")
        case .all: return L10n.text("metadata.all")
        }
    }
}

extension ResizeSettings {
    /// Compares only the values the current mode actually uses, so a width
    /// typed earlier does not make "Original size" look like a different setting.
    func isEquivalent(to other: ResizeSettings) -> Bool {
        guard mode == other.mode else { return false }
        switch mode {
        case .original: return true
        case .longEdge: return longEdge == other.longEdge
        case .percentage: return percentage == other.percentage
        case .width: return width == other.width && keepAspectRatio == other.keepAspectRatio
        case .height: return height == other.height && keepAspectRatio == other.keepAspectRatio
        }
    }
}

/// Text or logo stamped on every photo. Global (not part of presets): a
/// photographer signs all exports the same way. Persisted between launches.
struct WatermarkSettings: Codable, Equatable, Sendable {
    enum Kind: String, Codable, CaseIterable, Sendable {
        case text, logo
    }

    /// 3×3 grid, row by row from the top-left corner.
    enum Position: String, Codable, CaseIterable, Sendable {
        case topLeft, top, topRight
        case left, center, right
        case bottomLeft, bottom, bottomRight
    }

    var isEnabled = false
    var kind: Kind = .text
    var text = "© "
    var position: Position = .bottomRight
    /// 0.1...1
    var opacity: Double = 0.7
    /// Width of the watermark as a fraction of the photo's width, 0.05...0.5.
    var relativeSize: Double = 0.2
    /// Security-scoped bookmark of the chosen logo file (sandbox access).
    var logoBookmark: Data?
    var logoName: String?

    private enum CodingKeys: String, CodingKey {
        case isEnabled, kind, text, position, opacity, relativeSize, logoBookmark, logoName
    }

    init() {}

    /// Tolerant decoding so settings saved by another version still load.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = WatermarkSettings()
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? defaults.isEnabled
        kind = try container.decodeIfPresent(Kind.self, forKey: .kind) ?? defaults.kind
        text = try container.decodeIfPresent(String.self, forKey: .text) ?? defaults.text
        position = try container.decodeIfPresent(Position.self, forKey: .position) ?? defaults.position
        opacity = try container.decodeIfPresent(Double.self, forKey: .opacity) ?? defaults.opacity
        relativeSize = try container.decodeIfPresent(Double.self, forKey: .relativeSize) ?? defaults.relativeSize
        logoBookmark = try container.decodeIfPresent(Data.self, forKey: .logoBookmark)
        logoName = try container.decodeIfPresent(String.self, forKey: .logoName)
    }
}

/// A decoded logo shared by the parallel conversions of a batch. CGImage is
/// immutable, so drawing it from several threads at once is safe.
final class WatermarkLogo: @unchecked Sendable {
    let image: CGImage

    init(image: CGImage) {
        self.image = image
    }
}

struct ConversionSettings: Sendable {
    var quality: Double = 0.8
    var resizeSettings = ResizeSettings()
    var outputFolder: URL?
    var metadataPolicy: MetadataPolicy = .none
    var suffixMode: SuffixMode = .none
    var namingPattern: String = ConversionSettings.defaultNamingPattern
    var colorProfile: ColorProfile = .sRGB
    var sharpening: SharpeningLevel = .none
    var watermark = WatermarkSettings()
    /// The decoded logo, loaded once per batch when the watermark is a logo.
    var watermarkLogo: WatermarkLogo?
    var selectedPresetName: String?

    static let defaultNamingPattern = "{nom}-{dimensions}"
}

struct ConversionPreset: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    var name: String
    var quality: Double
    var resizeSettings: ResizeSettings
    var metadataPolicy: MetadataPolicy
    var suffixMode: SuffixMode
    var namingPattern: String
    var colorProfile: ColorProfile
    var sharpening: SharpeningLevel
    var isSystemPreset: Bool

    init(
        id: UUID = UUID(),
        name: String,
        quality: Double,
        resizeSettings: ResizeSettings,
        metadataPolicy: MetadataPolicy = .none,
        suffixMode: SuffixMode = .none,
        namingPattern: String = ConversionSettings.defaultNamingPattern,
        colorProfile: ColorProfile = .sRGB,
        sharpening: SharpeningLevel = .none,
        isSystemPreset: Bool = false
    ) {
        self.id = id
        self.name = name
        self.quality = quality
        self.resizeSettings = resizeSettings
        self.metadataPolicy = metadataPolicy
        self.suffixMode = suffixMode
        self.namingPattern = namingPattern
        self.colorProfile = colorProfile
        self.sharpening = sharpening
        self.isSystemPreset = isSystemPreset
    }

    /// Snapshot of the output settings currently in use.
    init(name: String, settings: ConversionSettings) {
        self.init(
            name: name,
            quality: settings.quality,
            resizeSettings: settings.resizeSettings,
            metadataPolicy: settings.metadataPolicy,
            suffixMode: settings.suffixMode,
            namingPattern: settings.namingPattern,
            colorProfile: settings.colorProfile,
            sharpening: settings.sharpening
        )
    }

    /// Writes this preset's values into `settings` (the output folder is kept).
    func apply(to settings: inout ConversionSettings) {
        settings.quality = quality
        settings.resizeSettings = resizeSettings
        settings.metadataPolicy = metadataPolicy
        settings.suffixMode = suffixMode
        settings.namingPattern = namingPattern
        settings.colorProfile = colorProfile
        settings.sharpening = sharpening
        settings.selectedPresetName = name
    }

    /// Whether `settings` produce the same output as this preset.
    func matches(_ settings: ConversionSettings) -> Bool {
        quality == settings.quality
            && resizeSettings.isEquivalent(to: settings.resizeSettings)
            && metadataPolicy == settings.metadataPolicy
            && suffixMode == settings.suffixMode
            && (suffixMode != .custom || namingPattern == settings.namingPattern)
            && colorProfile == settings.colorProfile
            && sharpening == settings.sharpening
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
        case metadataPolicy
        case removeMetadata // legacy Bool, read only
        case suffixMode
        case namingPattern
        case colorProfile
        case sharpening
        case isSystemPreset
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        quality = try container.decode(Double.self, forKey: .quality)
        resizeSettings = try container.decode(ResizeSettings.self, forKey: .resizeSettings)
        if let policy = try container.decodeIfPresent(MetadataPolicy.self, forKey: .metadataPolicy) {
            metadataPolicy = policy
        } else {
            // Presets saved before metadata policies stored a single Bool.
            let removeMetadata = try container.decodeIfPresent(Bool.self, forKey: .removeMetadata) ?? true
            metadataPolicy = removeMetadata ? .none : .all
        }
        suffixMode = try container.decodeIfPresent(SuffixMode.self, forKey: .suffixMode) ?? .none
        namingPattern = try container.decodeIfPresent(String.self, forKey: .namingPattern)
            ?? ConversionSettings.defaultNamingPattern
        colorProfile = try container.decodeIfPresent(ColorProfile.self, forKey: .colorProfile) ?? .sRGB
        sharpening = try container.decodeIfPresent(SharpeningLevel.self, forKey: .sharpening) ?? .none
        isSystemPreset = try container.decodeIfPresent(Bool.self, forKey: .isSystemPreset) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(quality, forKey: .quality)
        try container.encode(resizeSettings, forKey: .resizeSettings)
        try container.encode(metadataPolicy, forKey: .metadataPolicy)
        try container.encode(suffixMode, forKey: .suffixMode)
        try container.encode(namingPattern, forKey: .namingPattern)
        try container.encode(colorProfile, forKey: .colorProfile)
        try container.encode(sharpening, forKey: .sharpening)
        try container.encode(isSystemPreset, forKey: .isSystemPreset)
    }
}
