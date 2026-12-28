import XCTest
@testable import AIUsage

final class ZstdDecoderTests: XCTestCase {
    func testDecompressRawBlock() throws {
        let compressed = try XCTUnwrap(Data(base64Encoded: "KLUv/QRYWQAAeyJvayI6dHJ1ZX1qvhPH"))
        let decoded = try XCTUnwrap(ZstdDecoder.decompress(compressed))
        XCTAssertEqual(String(decoding: decoded, as: UTF8.self), #"{"ok":true}"#)
    }

    func testDecompressRLEBlock() throws {
        let compressed = try XCTUnwrap(Data(base64Encoded: "KLUv/QRYTQAAEEFBAQD7/wAL+cyFIA=="))
        let decoded = try XCTUnwrap(ZstdDecoder.decompress(compressed))
        XCTAssertEqual(decoded.count, 2_048)
        XCTAssertTrue(decoded.allSatisfy { $0 == UInt8(ascii: "A") })
    }

    func testDecompressCompressedUsageJSON() throws {
        let compressed = try XCTUnwrap(Data(base64Encoded: """
            KLUv/QRY1QwAVthIIzBrrAPAftjXAt2noA0VIkmzcC5lUJfBREE/EY2kBgYDA1UCPgA/AD8AR8RsvV5oeTVddVUDVFePTQ4DBTkgx0GBKPL95CVny45XC0Ri37ItHZ2lFJHsH2yTG5pr87m0jw9kVi80xqV8af8gyBrcMWEhKIdzvCLX6IbuuInwfR/NFpP9fL3EdpwHRoWrP9ikbPk9e61x6WAvZ2uaU0QPhx4WA4jFoQRyMjOZUZNy7BcDLlUCAILvu+G3InaObOzqzeCymj3slu+jhmC8UgXrGXnKBUH2GnSFJBRlkSASyQokO6AMuGTT1As7Zzlu2tIsWl7H+Cys47JYy+fKuedFjpkPNlctHTP2rF0Cv16yXdq3AstncZwMfTUhFMRmJmxECEENLyBAgkccPfz8h4StkEjchsMJUEurpfDqAl6KKxieNoDjgoaFAMykSoOXfpYoR6bS0K4C60siBfWxAxg88Pu2mNXGHgjC7YskWb04aZ8kFjUQmHlQlgcaYM4grAK8F0DvqUJgKIXHQy7WnM7EvGBQPh8Uh8mjRtZI
            """.replacingOccurrences(of: "\n", with: "")))
        let decoded = try XCTUnwrap(ZstdDecoder.decompress(compressed))
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: decoded) as? [String: Any])
        let fiveHour = try XCTUnwrap(json["five_hour"] as? [String: Any])
        let sevenDay = try XCTUnwrap(json["seven_day"] as? [String: Any])
        XCTAssertEqual(fiveHour["utilization"] as? Double, 4.0)
        XCTAssertEqual(fiveHour["resets_at"] as? String, "2026-12-28T14:10:00+00:00")
        XCTAssertEqual(sevenDay["utilization"] as? Double, 18.0)
        XCTAssertEqual(sevenDay["resets_at"] as? String, "2027-01-02T14:00:00+00:00")
    }

    func testDecompressMultiStreamHuffmanPayload() throws {
        let compressed = try XCTUnwrap(Data(base64Encoded: """
            KLUv/QRY/QwARpU6H2Br0wH4Z/an/Wo4atUrAnOLYMns/5RkmutzltcwXCA9ADoAKACKHsoDoqim2EoFz1KPcljyAKRYw2FWYmAaZi1YYks1Gs5zUMtCag5MsUYtDsMSpNjCWMOAYs/icA6UwxoCd9eWZPIwhKSlEhaSlkLSUgxIw2mYR0EhaTVqQRKDkRCQtJQBkhIUmmSKPWo5DUsMIQUhAIQURMUUCHd3d3d3bdu2bdu2bdu2bduSJEmSJEmSJEmSXCwWCoUikUggEIj/tgMPgoct/v////////////+3bdu2bdu2bdu2bfvu7u7u7u7u7u4ugLGoIfz6/x2ws0oHElAQ6DASgv9/WiLc+QFABg6QB8hgAfgCMTgAPiAGB8AFysAB6IAZLAAvIAcHwANk8ADwgBg8AB0QgwvgBWTgAHmADBYAHxCDA+ADivkYyLfja/BB8N7oXm+PAHtzvaIeg/Q2eu08AOaN5XXyCIw3xSvhMQBvf9d4B6C7kbt+bEdA0G4EQHYVY8fgutG6xD6WH/IvxX6cH8h/FPtyfpD/wAIbwgBsFVyptbs=
            """.replacingOccurrences(of: "\n", with: "")))
        let decoded = try XCTUnwrap(ZstdDecoder.decompress(compressed))
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: decoded) as? [String: Any])
        let records = try XCTUnwrap(json["records"] as? [[String: Any]])
        XCTAssertEqual(records.count, 60)
        XCTAssertEqual(records.first?["id"] as? Int, 0)
        XCTAssertEqual(records.last?["id"] as? Int, 59)
    }

    func testDecompressConcatenatedAndSkippableFrames() throws {
        let frame = try XCTUnwrap(Data(base64Encoded: "KLUv/QRYWQAAeyJvayI6dHJ1ZX1qvhPH"))
        var skippable = Data([0x50, 0x2A, 0x4D, 0x18, 0x03, 0x00, 0x00, 0x00, 0x01, 0x02, 0x03])
        skippable.append(frame)
        skippable.append(frame)

        let decoded = try XCTUnwrap(ZstdDecoder.decompress(skippable))
        XCTAssertEqual(String(decoding: decoded, as: UTF8.self), #"{"ok":true}{"ok":true}"#)
    }

    func testRejectsMalformedAndOversizedPayloads() throws {
        XCTAssertNil(ZstdDecoder.decompress(Data([0x00, 0x01, 0x02, 0x03])))
        XCTAssertNil(ZstdDecoder.decompress(Data([0x28, 0xB5, 0x2F, 0xFD])))

        let rle = try XCTUnwrap(Data(base64Encoded: "KLUv/QRYTQAAEEFBAQD7/wAL+cyFIA=="))
        XCTAssertNil(ZstdDecoder.decompress(rle, maxOutputSize: 1_024))
    }
}
