import ImageIO
import XCTest
@testable import WebPConverterMac

final class MetadataPolicyTests: ConversionTestCase {

    func testCopyrightOnlyKeepsAuthorAndDropsEverythingElse() throws {
        let output = try convertPhotographerPhoto(policy: .copyrightOnly)

        let tiff = output.properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        let exif = output.properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
        XCTAssertEqual(tiff?[kCGImagePropertyTIFFArtist] as? String, "Jane Doe")
        XCTAssertEqual(tiff?[kCGImagePropertyTIFFCopyright] as? String, "© Jane Doe")
        XCTAssertNil(tiff?[kCGImagePropertyTIFFMake], "Camera must not leak")
        XCTAssertNil(exif?[kCGImagePropertyExifDateTimeOriginal], "Capture date must not leak")
        XCTAssertNil(exif?[kCGImagePropertyExifBodySerialNumber])
        XCTAssertNil(output.properties[kCGImagePropertyGPSDictionary], "Location must not leak")
    }

    func testCopyrightOnlyKeepsIPTCRights() throws {
        let output = try convertPhotographerPhoto(policy: .copyrightOnly)

        // EXIF and IPTC copyrights are reconciled by ImageIO (MWG rules: EXIF wins
        // on conflict); what matters is that the rights survive.
        XCTAssertTrue(xmpValue(output.url, "dc:rights")?.contains("Jane Doe") == true)
        XCTAssertEqual(xmpValue(output.url, "dc:creator"), "Jane Doe")
        // IPTC-only field (no EXIF equivalent): proves IPTC data is carried over.
        XCTAssertEqual(xmpValue(output.url, "photoshop:Credit"), "Jane Doe Photography")
    }

    func testAllButLocationKeepsShootingDataButNotGPSOrSerialNumber() throws {
        let output = try convertPhotographerPhoto(policy: .allButLocation)

        let tiff = output.properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        let exif = output.properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
        XCTAssertEqual(tiff?[kCGImagePropertyTIFFMake] as? String, "Canon")
        XCTAssertEqual(exif?[kCGImagePropertyExifDateTimeOriginal] as? String, "2026:05:01 10:00:00")
        XCTAssertNil(exif?[kCGImagePropertyExifBodySerialNumber], "Serial number must be removed")
        XCTAssertNil(output.properties[kCGImagePropertyGPSDictionary], "GPS must be removed")
        XCTAssertTrue(xmpValue(output.url, "dc:rights")?.contains("Jane Doe") == true, "Rights are kept")
    }

    func testRemoveAllProducesTheLightestFile() throws {
        let stripped = try convertPhotographerPhoto(policy: .none)
        let full = try convertPhotographerPhoto(policy: .all)

        XCTAssertNil(stripped.properties[kCGImagePropertyTIFFDictionary])
        XCTAssertLessThan(stripped.size, full.size)
    }

    func testEXIFFieldsAreNotDuplicatedInXMP() {
        for policy in [MetadataPolicy.all, .allButLocation] {
            XCTAssertFalse(MetadataWriter.keepsXMPTag(prefix: "exif", name: "GPSLatitude", policy: policy))
            XCTAssertFalse(MetadataWriter.keepsXMPTag(prefix: "tiff", name: "Make", policy: policy))
            XCTAssertTrue(MetadataWriter.keepsXMPTag(prefix: "dc", name: "rights", policy: policy))
        }
    }

    func testLegacyPresetsMapTheOldMetadataSwitch() throws {
        func decode(removeMetadata: Bool) throws -> ConversionPreset {
            let json = """
            {"id":"\(UUID().uuidString)","name":"Ancien","quality":0.8,
             "resizeSettings":{"mode":"Taille originale"},"removeMetadata":\(removeMetadata)}
            """
            return try JSONDecoder().decode(ConversionPreset.self, from: Data(json.utf8))
        }
        XCTAssertEqual(try decode(removeMetadata: true).metadataPolicy, .none)
        XCTAssertEqual(try decode(removeMetadata: false).metadataPolicy, .all)
    }

    // MARK: - Helpers

    private func convertPhotographerPhoto(
        policy: MetadataPolicy
    ) throws -> (url: URL, size: Int64, properties: [CFString: Any]) {
        let source = try writeFixture(
            makeImage(width: 320, height: 240), name: "photo-\(policy.rawValue)", type: .jpeg,
            properties: photographerMetadata
        )
        let result = try convert(source) { $0.metadataPolicy = policy }
        return (result.url, result.size, try readBack(result.url).properties)
    }
}
