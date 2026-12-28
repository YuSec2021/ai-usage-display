import Foundation
import Compression
import zlib

/// Parses Chromium Simple Cache v5 entries (`*_0`) without reading sensitive headers.
enum ChromiumSimpleCache {
    struct Response: Sendable {
        let key: String
        let statusCode: Int?
        let responseDate: Date?
        let body: Data
    }

    private static let initialMagic = Data([0x30, 0x5C, 0x72, 0xA7, 0x1B, 0x6D, 0xFB, 0xFC])
    private static let finalMagic = Data([0xD8, 0x41, 0x0D, 0x97, 0x45, 0x6F, 0xFA, 0xF4])
    private static let recordSize = 24
    private static let maximumDecodedBytes = 1_048_576

    static func decodeResponse(
        from data: Data,
        acceptsKey: (String) -> Bool
    ) -> Response? {
        guard data.count >= recordSize * 3,
              data.starts(with: initialMagic) else { return nil }

        func uint32(_ offset: Int) -> UInt32 {
            data.withUnsafeBytes {
                $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self).littleEndian
            }
        }

        guard uint32(8) == 5 else { return nil }
        let keyLength = Int(uint32(12))
        let bodyStart = recordSize + keyLength
        let finalEOF = data.count - recordSize
        guard keyLength >= 0,
              bodyStart <= finalEOF,
              data[finalEOF..<(finalEOF + 8)] == finalMagic else { return nil }

        let key = String(decoding: data[recordSize..<bodyStart], as: UTF8.self)
        guard acceptsKey(key) else { return nil }

        let keyHashSize = (uint32(finalEOF + 8) & 2) != 0 ? 32 : 0
        let headersEnd = finalEOF - keyHashSize
        let headersLength = Int(uint32(finalEOF + 16))
        let headersStart = headersEnd - headersLength
        let bodyEnd = headersStart - recordSize
        guard headersLength >= 0,
              bodyEnd >= bodyStart,
              headersEnd >= headersStart,
              data[bodyEnd..<(bodyEnd + 8)] == finalMagic else { return nil }

        let rawBody = data.subdata(in: bodyStart..<bodyEnd)
        if (uint32(bodyEnd + 8) & 1) != 0 {
            let checksum = rawBody.withUnsafeBytes {
                crc32(0, $0.bindMemory(to: Bytef.self).baseAddress, uInt($0.count))
            }
            guard UInt32(checksum) == uint32(bodyEnd + 12) else { return nil }
        }

        let headers = String(decoding: data[headersStart..<headersEnd], as: UTF8.self)
            .components(separatedBy: "\0")
        let statusCode = parseStatusCode(from: headers)
        let responseDate = parseHTTPDate(from: headers)
        let encoding = headers
            .first { $0.lowercased().hasPrefix("content-encoding:") }?
            .split(separator: ":", maxSplits: 1).last?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        guard let decodedBody = decompressBody(rawBody, encoding: encoding) else {
            return nil
        }
        return Response(
            key: key,
            statusCode: statusCode,
            responseDate: responseDate,
            body: decodedBody
        )
    }

    private static func parseStatusCode(from headers: [String]) -> Int? {
        guard let statusLine = headers.first(where: { $0.hasPrefix("HTTP/") }) else {
            return nil
        }
        let parts = statusLine.split(separator: " ", omittingEmptySubsequences: true)
        guard parts.count >= 2 else { return nil }
        return Int(parts[1])
    }

    private static func parseHTTPDate(from headers: [String]) -> Date? {
        guard let rawDate = headers
            .first(where: { $0.lowercased().hasPrefix("date:") })?
            .split(separator: ":", maxSplits: 1).last?
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !rawDate.isEmpty else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return formatter.date(from: rawDate)
    }

    private static func decompressBody(_ body: Data, encoding: String?) -> Data? {
        switch encoding {
        case nil, "", "identity":
            return body.count <= maximumDecodedBytes ? body : nil
        case "zstd":
            return ZstdDecoder.decompress(body, maxOutputSize: maximumDecodedBytes)
        case "br":
            return decodeBrotli(body)
        case "gzip", "x-gzip":
            return decodeGzip(body)
        default:
            return nil
        }
    }

    private static func decodeBrotli(_ body: Data) -> Data? {
        var decoded = [UInt8](repeating: 0, count: maximumDecodedBytes)
        let count = body.withUnsafeBytes { bytes -> Int in
            guard let source = bytes.bindMemory(to: UInt8.self).baseAddress else { return 0 }
            return compression_decode_buffer(
                &decoded,
                maximumDecodedBytes,
                source,
                bytes.count,
                nil,
                COMPRESSION_BROTLI
            )
        }
        guard count > 0, count < maximumDecodedBytes else { return nil }
        return Data(decoded.prefix(count))
    }

    private static func decodeGzip(_ body: Data) -> Data? {
        guard !body.isEmpty else { return Data() }
        var stream = z_stream()
        let initStatus = inflateInit2_(
            &stream,
            MAX_WBITS + 16,
            ZLIB_VERSION,
            Int32(MemoryLayout<z_stream>.size)
        )
        guard initStatus == Z_OK else { return nil }
        defer { inflateEnd(&stream) }

        var output = Data()
        let chunkSize = 16_384
        var buffer = [UInt8](repeating: 0, count: chunkSize)

        let status: Int32 = body.withUnsafeBytes { rawInput in
            guard let base = rawInput.bindMemory(to: Bytef.self).baseAddress else {
                return Z_DATA_ERROR
            }
            stream.next_in = UnsafeMutablePointer(mutating: base)
            stream.avail_in = uInt(rawInput.count)

            while true {
                let produced = buffer.withUnsafeMutableBytes { rawOut -> (Int32, Int) in
                    stream.next_out = rawOut.bindMemory(to: Bytef.self).baseAddress
                    stream.avail_out = uInt(chunkSize)
                    let result = inflate(&stream, Z_NO_FLUSH)
                    return (result, chunkSize - Int(stream.avail_out))
                }
                if produced.1 > 0 {
                    guard output.count + produced.1 <= maximumDecodedBytes else {
                        return Z_BUF_ERROR
                    }
                    output.append(buffer, count: produced.1)
                }
                if produced.0 == Z_STREAM_END { return Z_OK }
                if produced.0 != Z_OK { return produced.0 }
            }
        }
        return status == Z_OK ? output : nil
    }
}
