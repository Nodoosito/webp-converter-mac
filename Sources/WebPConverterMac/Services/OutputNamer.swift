import Foundation

/// Builds output file names (without extension) from the naming mode, or from
/// a custom pattern made of tokens. Pure and stateless so it is easy to test.
enum OutputNamer {
    struct Context {
        var originalName: String
        var presetName: String?
        var width: Int
        var height: Int
        var captureDate: Date?
        var quality: Double
        /// 1-based position in the batch, and the batch size (for zero padding).
        var sequenceNumber: Int = 1
        var batchSize: Int = 1
    }

    /// Tokens accepted in custom patterns (French and English spellings, any case).
    static let tokens: [(names: [String], hint: String)] = [
        (["nom", "name"], "{nom}"),
        (["date"], "{date}"),
        (["n"], "{n}"),
        (["dimensions"], "{dimensions}"),
        (["largeur", "width"], "{largeur}"),
        (["hauteur", "height"], "{hauteur}"),
        (["preset", "prereglage", "préréglage"], "{preset}"),
        (["qualite", "qualité", "quality"], "{qualite}")
    ]

    static func baseName(mode: SuffixMode, pattern: String, context: Context) -> String {
        let original = context.originalName
        switch mode {
        case .none:
            return original
        case .presetName:
            guard let preset = context.presetName.map(slug), !preset.isEmpty else { return original }
            return "\(original)-\(preset)"
        case .dimensions:
            return "\(original)-\(context.width)x\(context.height)"
        case .custom:
            let expanded = sanitizedFileName(expand(pattern, context: context))
            return expanded.isEmpty ? original : expanded
        }
    }

    /// Replaces every `{token}` with its value; unknown tokens are left as typed
    /// so a typo stays visible in the example rather than silently vanishing.
    static func expand(_ pattern: String, context: Context) -> String {
        var result = ""
        var remainder = Substring(pattern)

        while let open = remainder.firstIndex(of: "{"),
              let close = remainder[open...].firstIndex(of: "}") {
            result += remainder[..<open]
            let token = remainder[remainder.index(after: open)..<close]
            result += value(for: String(token), context: context) ?? String(remainder[open...close])
            remainder = remainder[remainder.index(after: close)...]
        }
        return result + remainder
    }

    private static func value(for token: String, context: Context) -> String? {
        switch token.lowercased().trimmingCharacters(in: .whitespaces) {
        case "nom", "name":
            return context.originalName
        case "date":
            return dateFormatter.string(from: context.captureDate ?? Date())
        case "n":
            let width = max(3, String(context.batchSize).count)
            let number = String(context.sequenceNumber)
            return String(repeating: "0", count: max(0, width - number.count)) + number
        case "dimensions":
            return "\(context.width)x\(context.height)"
        case "largeur", "width":
            return String(context.width)
        case "hauteur", "height":
            return String(context.height)
        case "preset", "prereglage", "préréglage":
            return context.presetName.map(slug) ?? ""
        case "qualite", "qualité", "quality":
            return String(Int((context.quality * 100).rounded()))
        default:
            return nil
        }
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    /// Web-friendly slug for preset names: no accents, no spaces.
    static func slug(_ value: String) -> String {
        let folded = value.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let slug = folded.components(separatedBy: allowed.inverted).filter { !$0.isEmpty }.joined(separator: "-")
        return slug.isEmpty ? value.replacingOccurrences(of: " ", with: "-") : slug
    }

    /// Makes a string safe as a macOS file name: no path separators or control
    /// characters, no leading dot (hidden file), reasonable length.
    static func sanitizedFileName(_ name: String) -> String {
        var cleaned = name
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .components(separatedBy: .controlCharacters).joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while cleaned.hasPrefix(".") { cleaned.removeFirst() }
        return String(cleaned.prefix(200))
    }

    /// Capture date from EXIF ("yyyy:MM:dd HH:mm:ss"), if present.
    static func captureDate(fromEXIF value: String?) -> Date? {
        guard let value else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter.date(from: value)
    }
}
