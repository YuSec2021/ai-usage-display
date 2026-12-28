import XCTest
import Compression
import zlib
@testable import AIUsage

final class ClaudeDesktopCacheTests: XCTestCase {
    private static let zstdUsagePayload = Data(base64Encoded: """
        KLUv/QRY1QwAVthIIzBrrAPAftjXAt2noA0VIkmzcC5lUJfBREE/EY2kBgYDA1UCPgA/AD8AR8RsvV5oeTVddVUDVFePTQ4DBTkgx0GBKPL95CVny45XC0Ri37ItHZ2lFJHsH2yTG5pr87m0jw9kVi80xqV8af8gyBrcMWEhKIdzvCLX6IbuuInwfR/NFpP9fL3EdpwHRoWrP9ikbPk9e61x6WAvZ2uaU0QPhx4WA4jFoQRyMjOZUZNy7BcDLlUCAILvu+G3InaObOzqzeCymj3slu+jhmC8UgXrGXnKBUH2GnSFJBRlkSASyQokO6AMuGTT1As7Zzlu2tIsWl7H+Cys47JYy+fKuedFjpkPNlctHTP2rF0Cv16yXdq3AstncZwMfTUhFMRmJmxECEENLyBAgkccPfz8h4StkEjchsMJUEurpfDqAl6KKxieNoDjgoaFAMykSoOXfpYoR6bS0K4C60siBfWxAxg88Pu2mNXGHgjC7YskWb04aZ8kFjUQmHlQlgcaYM4grAK8F0DvqUJgKIXHQy7WnM7EvGBQPh8Uh8mjRtZI
        """.replacingOccurrences(of: "\n", with: ""))!

    func testLoadsZstdUsageFromClaudeDesktopSimpleCache() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let claudeDir = root.appendingPathComponent(".claude", isDirectory: true)
        let snapshotURL = root.appendingPathComponent("claude-snapshot.json")
        let planUsageURL = root.appendingPathComponent("plan-usage-history.json")
        let cacheDir = root.appendingPathComponent("Cache_Data", isDirectory: true)
        try FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)

        let cacheEntry = makeSimpleCacheEntry(
            key: "1/0/https://claude.ai/api/organizations/11111111-2222-3333-4444-555555555555/usage?via=plan&pace=1",
            headers: [
                "HTTP/1.1 200",
                "date:Mon, 28 Dec 2026 09:45:43 GMT",
                "content-type:application/json",
                "content-encoding:zstd"
            ],
            body: Self.zstdUsagePayload
        )
        try cacheEntry.write(to: cacheDir.appendingPathComponent("entry_0"))

        let now = try XCTUnwrap(ISODateParser.parse("2026-12-28T10:00:00Z"))
        let provider = ClaudeUsageProvider(
            claudeDirectory: claudeDir,
            snapshotURL: snapshotURL,
            planUsageURL: planUsageURL,
            desktopCacheDirectory: cacheDir,
            now: { now }
        )

        let result = await provider.load()
        XCTAssertTrue(result.snapshot.availability.isReady)
        XCTAssertEqual(result.snapshot.windows.count, 2)

        let fiveHour = try XCTUnwrap(result.snapshot.windows.first { $0.kind == .short })
        XCTAssertEqual(fiveHour.usedPercentage, 4.0, accuracy: 0.001)
        XCTAssertEqual(fiveHour.resetsAt, ISODateParser.parse("2026-12-28T14:10:00+00:00"))

        let sevenDay = try XCTUnwrap(result.snapshot.windows.first { $0.kind == .long })
        XCTAssertEqual(sevenDay.usedPercentage, 18.0, accuracy: 0.001)
        XCTAssertEqual(sevenDay.resetsAt, ISODateParser.parse("2027-01-02T14:00:00+00:00"))
    }

    func testDesktopCacheSupersedesStalePlanHistoryAndSupportsZeroResetWindow() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let claudeDir = root.appendingPathComponent(".claude", isDirectory: true)
        let snapshotURL = root.appendingPathComponent("claude-snapshot.json")
        let planUsageURL = root.appendingPathComponent("plan-usage-history.json")
        let cacheDir = root.appendingPathComponent("Cache_Data", isDirectory: true)
        try FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)

        // Stale plan-usage-history.json from 2 months earlier
        let staleHistory = #"{"version":1,"samples":[{"t":1791455389426,"u":{"fh":36,"sd":19}}]}"#
        try staleHistory.write(to: planUsageURL, atomically: true, encoding: .utf8)

        let freshJSON = Data(#"""
        {
          "five_hour": {"utilization": 0.0, "resets_at": null},
          "seven_day": {"utilization": 22.0, "resets_at": "2027-01-02T14:00:00+00:00"}
        }
        """#.utf8)
        let cacheEntry = makeSimpleCacheEntry(
            key: "1/0/https://claude.ai/api/organizations/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee/usage?cedar_ember=1&skip_spend=1",
            headers: [
                "HTTP/1.1 200",
                "date:Mon, 28 Dec 2026 09:50:00 GMT",
                "content-type:application/json",
                "content-encoding:identity"
            ],
            body: freshJSON
        )
        try cacheEntry.write(to: cacheDir.appendingPathComponent("fresh_0"))

        let now = try XCTUnwrap(ISODateParser.parse("2026-12-28T10:00:00Z"))
        let provider = ClaudeUsageProvider(
            claudeDirectory: claudeDir,
            snapshotURL: snapshotURL,
            planUsageURL: planUsageURL,
            desktopCacheDirectory: cacheDir,
            now: { now }
        )

        let result = await provider.load()
        XCTAssertTrue(result.snapshot.availability.isReady)
        let fiveHour = try XCTUnwrap(result.snapshot.windows.first { $0.kind == .short })
        XCTAssertEqual(fiveHour.usedPercentage, 0.0, accuracy: 0.001)
        XCTAssertNil(fiveHour.resetsAt)

        let sevenDay = try XCTUnwrap(result.snapshot.windows.first { $0.kind == .long })
        XCTAssertEqual(sevenDay.usedPercentage, 22.0, accuracy: 0.001)
    }

    func testIgnoresNon200AndNonUsageCacheEntriesAndDecodesGzip() throws {
        let json = Data(#"{"five_hour":{"utilization":12.0,"resets_at":"2026-12-28T14:10:00+00:00"}}"#.utf8)
        let gzipped = try gzipCompress(json)

        let okGzip = makeSimpleCacheEntry(
            key: "1/0/https://claude.ai/api/organizations/org-1/usage",
            headers: [
                "HTTP/1.1 200",
                "date:Mon, 28 Dec 2026 09:50:00 GMT",
                "content-encoding:gzip"
            ],
            body: gzipped
        )
        let sample = try XCTUnwrap(ClaudeUsageProvider.desktopCacheSample(from: okGzip, fallbackDate: .distantPast))
        XCTAssertEqual(sample.fiveHour?.usedPercentage, 12.0)

        let unauthorized = makeSimpleCacheEntry(
            key: "1/0/https://claude.ai/api/organizations/org-1/usage",
            headers: ["HTTP/1.1 401", "content-encoding:identity"],
            body: json
        )
        XCTAssertNil(ClaudeUsageProvider.desktopCacheSample(from: unauthorized, fallbackDate: .distantPast))

        let unrelatedURL = makeSimpleCacheEntry(
            key: "1/0/https://claude.ai/api/organizations/org-1/chat_conversations",
            headers: ["HTTP/1.1 200", "content-encoding:identity"],
            body: json
        )
        XCTAssertNil(ClaudeUsageProvider.desktopCacheSample(from: unrelatedURL, fallbackDate: .distantPast))
    }

    func testClaudeUsageCacheKeyMatching() {
        XCTAssertTrue(ClaudeUsageProvider.isClaudeUsageCacheKey(
            "1/0/https://claude.ai/api/organizations/abc-123/usage"
        ))
        XCTAssertTrue(ClaudeUsageProvider.isClaudeUsageCacheKey(
            "1/0/https://claude.ai/api/organizations/abc-123/usage?via=plan&pace=1"
        ))
        XCTAssertFalse(ClaudeUsageProvider.isClaudeUsageCacheKey(
            "1/0/https://claude.ai/api/organizations/abc-123/usage/details"
        ))
        XCTAssertFalse(ClaudeUsageProvider.isClaudeUsageCacheKey(
            "1/0/https://example.com/api/organizations/abc-123/usage"
        ))
    }

    // MARK: - Helpers

    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ai-usage-claude-cache-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func makeSimpleCacheEntry(key: String, headers: [String], body: Data) -> Data {
        var data = Data()
        let keyData = Data(key.utf8)
        let headerData = Data((headers.joined(separator: "\0") + "\0").utf8)

        // Initial header (24 bytes): magic (8), version (4), key_length (4), key_hash (4), pad (4)
        data.append(contentsOf: [0x30, 0x5C, 0x72, 0xA7, 0x1B, 0x6D, 0xFB, 0xFC])
        appendUInt32LE(5, to: &data)
        appendUInt32LE(UInt32(keyData.count), to: &data)
        appendUInt32LE(0, to: &data)
        appendUInt32LE(0, to: &data)

        // Key + body
        data.append(keyData)
        data.append(body)

        // Stream 1 EOF (24 bytes): finalMagic (8), flags (4), crc32 (4), stream_size (4), pad (4)
        let checksum = body.withUnsafeBytes {
            crc32(0, $0.bindMemory(to: Bytef.self).baseAddress, uInt($0.count))
        }
        data.append(contentsOf: [0xD8, 0x41, 0x0D, 0x97, 0x45, 0x6F, 0xFA, 0xF4])
        appendUInt32LE(1, to: &data) // FLAG_HAS_CRC32
        appendUInt32LE(UInt32(checksum), to: &data)
        appendUInt32LE(UInt32(body.count), to: &data)
        appendUInt32LE(0, to: &data)

        // Stream 0 headers
        data.append(headerData)

        // Final EOF (24 bytes): finalMagic (8), flags (4), crc32 (4), stream_size (4), pad (4)
        data.append(contentsOf: [0xD8, 0x41, 0x0D, 0x97, 0x45, 0x6F, 0xFA, 0xF4])
        appendUInt32LE(0, to: &data)
        appendUInt32LE(0, to: &data)
        appendUInt32LE(UInt32(headerData.count), to: &data)
        appendUInt32LE(0, to: &data)
        return data
    }

    private func appendUInt32LE(_ value: UInt32, to data: inout Data) {
        var le = value.littleEndian
        withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }

    private func gzipCompress(_ input: Data) throws -> Data {
        var stream = z_stream()
        let status = deflateInit2_(
            &stream,
            Z_DEFAULT_COMPRESSION,
            Z_DEFLATED,
            MAX_WBITS + 16,
            8,
            Z_DEFAULT_STRATEGY,
            ZLIB_VERSION,
            Int32(MemoryLayout<z_stream>.size)
        )
        XCTAssertEqual(status, Z_OK)
        defer { deflateEnd(&stream) }

        var output = Data(count: max(input.count * 2, 128))
        let compressedSize: Int = input.withUnsafeBytes { rawIn in
            output.withUnsafeMutableBytes { rawOut in
                stream.next_in = UnsafeMutablePointer(mutating: rawIn.bindMemory(to: Bytef.self).baseAddress)
                stream.avail_in = uInt(rawIn.count)
                stream.next_out = rawOut.bindMemory(to: Bytef.self).baseAddress
                stream.avail_out = uInt(rawOut.count)
                let res = deflate(&stream, Z_FINISH)
                XCTAssertEqual(res, Z_STREAM_END)
                return Int(stream.total_out)
            }
        }
        return output.prefix(compressedSize)
    }
}
