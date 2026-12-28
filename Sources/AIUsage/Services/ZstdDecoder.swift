import Foundation

/// Minimal RFC 8878 Zstandard decoder with strict bounds checking and no external dependencies.
/// Supports standard and skippable frames, raw/RLE/compressed blocks, Huffman literals,
/// FSE sequence decoding, and concatenated frames up to `maxOutputSize`.
enum ZstdDecoder {
    private static let frameMagic: UInt32 = 0xFD2F_B528
    private static let skippableMagicMin: UInt32 = 0x184D_2A50
    private static let skippableMagicMax: UInt32 = 0x184D_2A5F
    private static let maxBlockSize = 128 * 1_024
    private static let maxHuffmanBits = 11

    static func decompress(_ data: Data, maxOutputSize: Int = 1_048_576) -> Data? {
        let bytes = Array(data)
        var offset = 0
        var output = Data()

        while offset < bytes.count {
            guard offset + 4 <= bytes.count else { return nil }
            let magic = readUInt32LE(bytes, at: offset)
            offset += 4

            if magic >= skippableMagicMin && magic <= skippableMagicMax {
                guard offset + 4 <= bytes.count else { return nil }
                let skipSize = Int(readUInt32LE(bytes, at: offset))
                offset += 4
                guard skipSize >= 0, offset + skipSize <= bytes.count else { return nil }
                offset += skipSize
                continue
            }

            guard magic == frameMagic else { return nil }
            guard decodeFrame(bytes, offset: &offset, output: &output, maxOutputSize: maxOutputSize) else {
                return nil
            }
        }
        return output
    }

    private static func decodeFrame(
        _ bytes: [UInt8],
        offset: inout Int,
        output: inout Data,
        maxOutputSize: Int
    ) -> Bool {
        guard offset < bytes.count else { return false }
        let descriptor = bytes[offset]
        offset += 1

        let fcsFlag = Int(descriptor >> 6)
        let singleSegment = (descriptor & 0x20) != 0
        let unusedBit = (descriptor & 0x10) != 0
        let reservedBit = (descriptor & 0x08) != 0
        let hasChecksum = (descriptor & 0x04) != 0
        let dictIDFlag = Int(descriptor & 0x03)

        guard !unusedBit, !reservedBit else { return false }

        if !singleSegment {
            guard offset < bytes.count else { return false }
            offset += 1 // Window_Descriptor
        }

        let dictIDSize = [0, 1, 2, 4][dictIDFlag]
        guard offset + dictIDSize <= bytes.count else { return false }
        if dictIDSize > 0 {
            var dictID: UInt32 = 0
            for i in 0..<dictIDSize {
                dictID |= UInt32(bytes[offset + i]) << (i * 8)
            }
            offset += dictIDSize
            // External dictionaries are not used by HTTP content-encoding: zstd.
            if dictID != 0 { return false }
        }

        let frameContentSize: UInt64?
        switch fcsFlag {
        case 0:
            if singleSegment {
                guard offset < bytes.count else { return false }
                frameContentSize = UInt64(bytes[offset])
                offset += 1
            } else {
                frameContentSize = nil
            }
        case 1:
            guard offset + 2 <= bytes.count else { return false }
            frameContentSize = UInt64(readUInt16LE(bytes, at: offset)) + 256
            offset += 2
        case 2:
            guard offset + 4 <= bytes.count else { return false }
            frameContentSize = UInt64(readUInt32LE(bytes, at: offset))
            offset += 4
        case 3:
            guard offset + 8 <= bytes.count else { return false }
            frameContentSize = readUInt64LE(bytes, at: offset)
            offset += 8
        default:
            return false
        }

        let frameStartCount = output.count
        if let fcs = frameContentSize {
            guard fcs <= UInt64(maxOutputSize), frameStartCount + Int(fcs) <= maxOutputSize else {
                return false
            }
        }

        var state = FrameState()
        while true {
            guard offset + 3 <= bytes.count else { return false }
            let header = Int(bytes[offset])
                | (Int(bytes[offset + 1]) << 8)
                | (Int(bytes[offset + 2]) << 16)
            offset += 3

            let isLastBlock = (header & 1) != 0
            let blockType = (header >> 1) & 3
            let blockSize = header >> 3

            switch blockType {
            case 0: // Raw block
                guard blockSize <= maxBlockSize,
                      offset + blockSize <= bytes.count,
                      output.count + blockSize <= maxOutputSize else { return false }
                output.append(contentsOf: bytes[offset..<(offset + blockSize)])
                offset += blockSize
            case 1: // RLE block
                guard blockSize <= maxBlockSize,
                      offset < bytes.count,
                      output.count + blockSize <= maxOutputSize else { return false }
                let value = bytes[offset]
                offset += 1
                output.append(contentsOf: repeatElement(value, count: blockSize))
            case 2: // Compressed block
                guard blockSize <= maxBlockSize,
                      offset + blockSize <= bytes.count else { return false }
                let blockEnd = offset + blockSize
                guard decodeCompressedBlock(
                    bytes,
                    start: offset,
                    end: blockEnd,
                    frameStart: frameStartCount,
                    state: &state,
                    output: &output,
                    maxOutputSize: maxOutputSize
                ) else { return false }
                offset = blockEnd
            default:
                return false
            }

            if isLastBlock { break }
        }

        if hasChecksum {
            guard offset + 4 <= bytes.count else { return false }
            offset += 4
        }

        if let fcs = frameContentSize {
            guard UInt64(output.count - frameStartCount) == fcs else { return false }
        }
        return true
    }

    private struct FrameState {
        var huffmanTable: HuffmanTable?
        var llTable: FSETable?
        var ofTable: FSETable?
        var mlTable: FSETable?
        var repeatOffsets: (Int, Int, Int) = (1, 4, 8)
    }

    private static func decodeCompressedBlock(
        _ bytes: [UInt8],
        start: Int,
        end: Int,
        frameStart: Int,
        state: inout FrameState,
        output: inout Data,
        maxOutputSize: Int
    ) -> Bool {
        var pos = start
        guard let literals = decodeLiterals(bytes, pos: &pos, end: end, state: &state) else {
            return false
        }
        guard pos < end else { return false }

        let seqByte0 = Int(bytes[pos])
        pos += 1
        let numSequences: Int
        if seqByte0 == 0 {
            numSequences = 0
        } else if seqByte0 < 128 {
            numSequences = seqByte0
        } else if seqByte0 < 255 {
            guard pos < end else { return false }
            numSequences = ((seqByte0 - 128) << 8) + Int(bytes[pos])
            pos += 1
        } else {
            guard pos + 2 <= end else { return false }
            numSequences = Int(bytes[pos]) + (Int(bytes[pos + 1]) << 8) + 0x7F00
            pos += 2
        }

        if numSequences == 0 {
            guard output.count + literals.count <= maxOutputSize else { return false }
            output.append(contentsOf: literals)
            return true
        }

        guard pos < end else { return false }
        let modes = bytes[pos]
        pos += 1
        guard (modes & 0x03) == 0 else { return false }

        let llMode = (modes >> 6) & 3
        let ofMode = (modes >> 4) & 3
        let mlMode = (modes >> 2) & 3

        guard let llTable = resolveSequenceTable(
            mode: llMode,
            bytes: bytes,
            pos: &pos,
            end: end,
            maxSymbol: 35,
            maxAccuracyLog: 9,
            predefined: predefinedLLTable,
            previous: state.llTable
        ),
        let ofTable = resolveSequenceTable(
            mode: ofMode,
            bytes: bytes,
            pos: &pos,
            end: end,
            maxSymbol: 31,
            maxAccuracyLog: 8,
            predefined: predefinedOFTable,
            previous: state.ofTable
        ),
        let mlTable = resolveSequenceTable(
            mode: mlMode,
            bytes: bytes,
            pos: &pos,
            end: end,
            maxSymbol: 52,
            maxAccuracyLog: 9,
            predefined: predefinedMLTable,
            previous: state.mlTable
        ) else { return false }

        state.llTable = llTable
        state.ofTable = ofTable
        state.mlTable = mlTable

        guard var bitReader = ReverseBitReader(bytes: bytes, start: pos, end: end) else {
            return false
        }

        guard var llState = bitReader.readBits(llTable.accuracyLog),
              var ofState = bitReader.readBits(ofTable.accuracyLog),
              var mlState = bitReader.readBits(mlTable.accuracyLog) else { return false }

        var litOffset = 0
        for index in 0..<numSequences {
            guard llState < llTable.entries.count,
                  ofState < ofTable.entries.count,
                  mlState < mlTable.entries.count else { return false }

            let llEntry = llTable.entries[llState]
            let ofEntry = ofTable.entries[ofState]
            let mlEntry = mlTable.entries[mlState]

            let ofCode = Int(ofEntry.symbol)
            let mlCode = Int(mlEntry.symbol)
            let llCode = Int(llEntry.symbol)
            guard ofCode <= 31, mlCode < mlBases.count, llCode < llBases.count else { return false }

            guard let ofExtra = bitReader.readBits(ofCode),
                  let mlExtra = bitReader.readBits(mlExtraBits[mlCode]),
                  let llExtra = bitReader.readBits(llExtraBits[llCode]) else { return false }

            let offsetValue = (1 << ofCode) + ofExtra
            let matchLength = mlBases[mlCode] + mlExtra
            let literalLength = llBases[llCode] + llExtra

            if index + 1 < numSequences {
                guard let llBits = bitReader.readBits(Int(llEntry.numBits)),
                      let mlBits = bitReader.readBits(Int(mlEntry.numBits)),
                      let ofBits = bitReader.readBits(Int(ofEntry.numBits)) else { return false }
                llState = Int(llEntry.baseline) + llBits
                mlState = Int(mlEntry.baseline) + mlBits
                ofState = Int(ofEntry.baseline) + ofBits
            }

            guard litOffset + literalLength <= literals.count,
                  output.count + literalLength + matchLength <= maxOutputSize else { return false }
            if literalLength > 0 {
                output.append(contentsOf: literals[litOffset..<(litOffset + literalLength)])
                litOffset += literalLength
            }

            let actualOffset: Int
            if offsetValue > 3 {
                actualOffset = offsetValue - 3
                state.repeatOffsets = (actualOffset, state.repeatOffsets.0, state.repeatOffsets.1)
            } else if literalLength > 0 {
                switch offsetValue {
                case 1:
                    actualOffset = state.repeatOffsets.0
                case 2:
                    actualOffset = state.repeatOffsets.1
                    state.repeatOffsets = (actualOffset, state.repeatOffsets.0, state.repeatOffsets.2)
                case 3:
                    actualOffset = state.repeatOffsets.2
                    state.repeatOffsets = (actualOffset, state.repeatOffsets.0, state.repeatOffsets.1)
                default:
                    return false
                }
            } else {
                switch offsetValue {
                case 1:
                    actualOffset = state.repeatOffsets.1
                    state.repeatOffsets = (actualOffset, state.repeatOffsets.0, state.repeatOffsets.2)
                case 2:
                    actualOffset = state.repeatOffsets.2
                    state.repeatOffsets = (actualOffset, state.repeatOffsets.0, state.repeatOffsets.1)
                case 3:
                    actualOffset = state.repeatOffsets.0 - 1
                    guard actualOffset >= 1 else { return false }
                    state.repeatOffsets = (actualOffset, state.repeatOffsets.0, state.repeatOffsets.1)
                default:
                    return false
                }
            }

            let availableHistory = output.count - frameStart
            guard actualOffset > 0, actualOffset <= availableHistory else { return false }
            if matchLength > 0 {
                let copyStart = output.count - actualOffset
                output.reserveCapacity(output.count + matchLength)
                for i in 0..<matchLength {
                    output.append(output[copyStart + i])
                }
            }
        }

        let remainingLiterals = literals.count - litOffset
        if remainingLiterals > 0 {
            guard output.count + remainingLiterals <= maxOutputSize else { return false }
            output.append(contentsOf: literals[litOffset..<literals.count])
        }
        return true
    }

    // MARK: - Literals & Huffman

    private static func decodeLiterals(
        _ bytes: [UInt8],
        pos: inout Int,
        end: Int,
        state: inout FrameState
    ) -> [UInt8]? {
        guard pos < end else { return nil }
        let b0 = Int(bytes[pos])
        let litType = b0 & 3
        let sizeFormat = (b0 >> 2) & 3

        if litType == 0 || litType == 1 {
            let regenSize: Int
            switch sizeFormat {
            case 0, 2:
                regenSize = b0 >> 3
                pos += 1
            case 1:
                guard pos + 2 <= end else { return nil }
                regenSize = (b0 | (Int(bytes[pos + 1]) << 8)) >> 4
                pos += 2
            case 3:
                guard pos + 3 <= end else { return nil }
                regenSize = (b0 | (Int(bytes[pos + 1]) << 8) | (Int(bytes[pos + 2]) << 16)) >> 4
                pos += 3
            default:
                return nil
            }
            guard regenSize <= maxBlockSize else { return nil }
            if litType == 0 {
                guard pos + regenSize <= end else { return nil }
                let result = Array(bytes[pos..<(pos + regenSize)])
                pos += regenSize
                return result
            } else {
                guard pos < end else { return nil }
                let value = bytes[pos]
                pos += 1
                return Array(repeating: value, count: regenSize)
            }
        }

        // Compressed (2) or Treeless (3)
        let streamCount: Int
        let regenSize: Int
        let compSize: Int
        switch sizeFormat {
        case 0, 1:
            guard pos + 3 <= end else { return nil }
            let header = b0 | (Int(bytes[pos + 1]) << 8) | (Int(bytes[pos + 2]) << 16)
            pos += 3
            streamCount = sizeFormat == 0 ? 1 : 4
            regenSize = (header >> 4) & 0x3FF
            compSize = (header >> 14) & 0x3FF
        case 2:
            guard pos + 4 <= end else { return nil }
            let header = UInt32(b0)
                | (UInt32(bytes[pos + 1]) << 8)
                | (UInt32(bytes[pos + 2]) << 16)
                | (UInt32(bytes[pos + 3]) << 24)
            pos += 4
            streamCount = 4
            regenSize = Int((header >> 4) & 0x3FFF)
            compSize = Int((header >> 18) & 0x3FFF)
        case 3:
            guard pos + 5 <= end else { return nil }
            let header = UInt64(b0)
                | (UInt64(bytes[pos + 1]) << 8)
                | (UInt64(bytes[pos + 2]) << 16)
                | (UInt64(bytes[pos + 3]) << 24)
                | (UInt64(bytes[pos + 4]) << 32)
            pos += 5
            streamCount = 4
            regenSize = Int((header >> 4) & 0x3_FFFF)
            compSize = Int((header >> 22) & 0x3_FFFF)
        default:
            return nil
        }

        guard regenSize <= maxBlockSize, pos + compSize <= end else { return nil }
        let sectionEnd = pos + compSize
        var cursor = pos
        pos = sectionEnd

        let table: HuffmanTable
        if litType == 2 {
            guard let parsed = parseHuffmanTable(bytes, pos: &cursor, end: sectionEnd) else {
                return nil
            }
            state.huffmanTable = parsed
            table = parsed
        } else {
            guard let existing = state.huffmanTable else { return nil }
            table = existing
        }

        var literals: [UInt8] = []
        literals.reserveCapacity(regenSize)

        if streamCount == 1 {
            guard decodeHuffmanStream(bytes, start: cursor, end: sectionEnd, table: table, count: regenSize, into: &literals) else {
                return nil
            }
            return literals
        }

        guard cursor + 6 <= sectionEnd else { return nil }
        let size1 = Int(readUInt16LE(bytes, at: cursor))
        let size2 = Int(readUInt16LE(bytes, at: cursor + 2))
        let size3 = Int(readUInt16LE(bytes, at: cursor + 4))
        cursor += 6
        let remaining = sectionEnd - cursor
        guard size1 + size2 + size3 <= remaining else { return nil }
        let size4 = remaining - size1 - size2 - size3

        let chunk = (regenSize + 3) / 4
        let counts = [chunk, chunk, chunk, regenSize - 3 * chunk]
        guard counts[3] >= 0 else { return nil }
        let sizes = [size1, size2, size3, size4]

        for i in 0..<4 {
            let streamEnd = cursor + sizes[i]
            guard decodeHuffmanStream(bytes, start: cursor, end: streamEnd, table: table, count: counts[i], into: &literals) else {
                return nil
            }
            cursor = streamEnd
        }
        return literals
    }

    private struct HuffmanEntry {
        let symbol: UInt8
        let numBits: UInt8
    }

    private struct HuffmanTable {
        let maxBits: Int
        let entries: [HuffmanEntry]
    }

    private static func parseHuffmanTable(_ bytes: [UInt8], pos: inout Int, end: Int) -> HuffmanTable? {
        guard pos < end else { return nil }
        let headerByte = Int(bytes[pos])
        pos += 1

        var weights: [Int] = []
        if headerByte >= 128 {
            let count = headerByte - 127
            let byteCount = (count + 1) / 2
            guard pos + byteCount <= end else { return nil }
            weights.reserveCapacity(count + 1)
            for i in 0..<count {
                let byte = bytes[pos + (i / 2)]
                let nibble = (i % 2 == 0) ? Int(byte >> 4) : Int(byte & 0x0F)
                weights.append(nibble)
            }
            pos += byteCount
        } else {
            let compressedSize = headerByte
            guard pos + compressedSize <= end else { return nil }
            let weightEnd = pos + compressedSize
            var fsePos = pos
            guard let fseTable = parseFSETable(bytes, pos: &fsePos, end: weightEnd, maxSymbol: 12, maxAccuracyLog: 6) else {
                return nil
            }
            guard var reader = ReverseBitReader(bytes: bytes, start: fsePos, end: weightEnd) else {
                return nil
            }
            guard var state1 = reader.readBits(fseTable.accuracyLog),
                  var state2 = reader.readBits(fseTable.accuracyLog) else { return nil }

            weights.reserveCapacity(256)
            while true {
                guard state1 < fseTable.entries.count else { return nil }
                let e1 = fseTable.entries[state1]
                weights.append(Int(e1.symbol))
                guard weights.count <= 255 else { return nil }
                if reader.bitsRemaining < Int(e1.numBits) {
                    guard state2 < fseTable.entries.count else { return nil }
                    weights.append(Int(fseTable.entries[state2].symbol))
                    break
                }
                guard let bits1 = reader.readBits(Int(e1.numBits)) else { return nil }
                state1 = Int(e1.baseline) + bits1

                guard state2 < fseTable.entries.count else { return nil }
                let e2 = fseTable.entries[state2]
                weights.append(Int(e2.symbol))
                guard weights.count <= 255 else { return nil }
                if reader.bitsRemaining < Int(e2.numBits) {
                    guard state1 < fseTable.entries.count else { return nil }
                    weights.append(Int(fseTable.entries[state1].symbol))
                    break
                }
                guard let bits2 = reader.readBits(Int(e2.numBits)) else { return nil }
                state2 = Int(e2.baseline) + bits2
            }
            pos = weightEnd
        }

        guard !weights.isEmpty, weights.count <= 255 else { return nil }
        var weightSum = 0
        for weight in weights where weight > 0 {
            guard weight <= maxHuffmanBits else { return nil }
            weightSum += 1 << (weight - 1)
        }
        guard weightSum > 0 else { return nil }

        let maxBits = highestBit(weightSum) + 1
        guard maxBits <= maxHuffmanBits else { return nil }
        let totalSpace = 1 << maxBits
        let leftOver = totalSpace - weightSum
        guard leftOver > 0, (leftOver & (leftOver - 1)) == 0 else { return nil }
        let lastWeight = highestBit(leftOver) + 1
        weights.append(lastWeight)

        var rankCount = Array(repeating: 0, count: maxBits + 2)
        for weight in weights where weight > 0 {
            rankCount[weight] += 1
        }
        var rankIndex = Array(repeating: 0, count: maxBits + 2)
        var current = 0
        for weight in 1...maxBits {
            rankIndex[weight] = current
            current += rankCount[weight] * (1 << (weight - 1))
        }
        guard current == totalSpace else { return nil }

        var entries = Array(repeating: HuffmanEntry(symbol: 0, numBits: 0), count: totalSpace)
        for (symbol, weight) in weights.enumerated() where weight > 0 {
            let length = 1 << (weight - 1)
            let numBits = UInt8(maxBits + 1 - weight)
            let entry = HuffmanEntry(symbol: UInt8(symbol), numBits: numBits)
            let startIdx = rankIndex[weight]
            for i in startIdx..<(startIdx + length) {
                entries[i] = entry
            }
            rankIndex[weight] = startIdx + length
        }
        return HuffmanTable(maxBits: maxBits, entries: entries)
    }

    private static func decodeHuffmanStream(
        _ bytes: [UInt8],
        start: Int,
        end: Int,
        table: HuffmanTable,
        count: Int,
        into output: inout [UInt8]
    ) -> Bool {
        if count == 0 { return true }
        guard var reader = ReverseBitReader(bytes: bytes, start: start, end: end) else {
            return false
        }
        for _ in 0..<count {
            let peek = reader.peekBitsPadded(table.maxBits)
            let entry = table.entries[peek]
            guard entry.numBits > 0, reader.consumeBits(Int(entry.numBits)) else { return false }
            output.append(entry.symbol)
        }
        return reader.bitsRemaining == 0
    }

    // MARK: - FSE Tables

    private struct FSEEntry {
        let symbol: UInt8
        let numBits: UInt8
        let baseline: UInt16
    }

    private struct FSETable {
        let accuracyLog: Int
        let entries: [FSEEntry]
    }

    private static func resolveSequenceTable(
        mode: UInt8,
        bytes: [UInt8],
        pos: inout Int,
        end: Int,
        maxSymbol: Int,
        maxAccuracyLog: Int,
        predefined: FSETable,
        previous: FSETable?
    ) -> FSETable? {
        switch mode {
        case 0:
            return predefined
        case 1:
            guard pos < end else { return nil }
            let symbol = bytes[pos]
            pos += 1
            return FSETable(accuracyLog: 0, entries: [FSEEntry(symbol: symbol, numBits: 0, baseline: 0)])
        case 2:
            return parseFSETable(bytes, pos: &pos, end: end, maxSymbol: maxSymbol, maxAccuracyLog: maxAccuracyLog)
        case 3:
            return previous
        default:
            return nil
        }
    }

    private static func parseFSETable(
        _ bytes: [UInt8],
        pos: inout Int,
        end: Int,
        maxSymbol: Int,
        maxAccuracyLog: Int
    ) -> FSETable? {
        var bitPos = 0
        let totalBits = (end - pos) * 8
        func readForwardBits(_ count: Int) -> Int? {
            guard count >= 0, bitPos + count <= totalBits else { return nil }
            var value = 0
            for i in 0..<count {
                let absBit = bitPos + i
                let byte = bytes[pos + (absBit >> 3)]
                let bit = Int((byte >> (absBit & 7)) & 1)
                value |= bit << i
            }
            bitPos += count
            return value
        }
        func peekForwardBits(_ count: Int) -> Int {
            let available = min(count, totalBits - bitPos)
            var value = 0
            for i in 0..<available {
                let absBit = bitPos + i
                let byte = bytes[pos + (absBit >> 3)]
                let bit = Int((byte >> (absBit & 7)) & 1)
                value |= bit << i
            }
            return value
        }

        guard let logOffset = readForwardBits(4) else { return nil }
        let accuracyLog = logOffset + 5
        guard accuracyLog <= maxAccuracyLog else { return nil }

        var remaining = (1 << accuracyLog) + 1
        var threshold = 1 << accuracyLog
        var nbBits = accuracyLog + 1
        var normalized = Array(repeating: 0, count: maxSymbol + 1)
        var symbol = 0
        var previousIsZero = false

        while remaining > 1 && symbol <= maxSymbol {
            if previousIsZero {
                var repeatCount = 0
                while true {
                    guard let flag = readForwardBits(2) else { return nil }
                    repeatCount += flag
                    if flag < 3 { break }
                }
                symbol += repeatCount
                guard symbol <= maxSymbol else { return nil }
            }

            let maxVal = (2 * threshold - 1) - remaining
            let lowBits = nbBits - 1
            let peek = peekForwardBits(lowBits)
            var count: Int
            if peek < maxVal {
                count = peek
                bitPos += lowBits
            } else {
                guard let full = readForwardBits(nbBits) else { return nil }
                count = full
                if count >= threshold {
                    count -= maxVal
                }
            }
            guard bitPos <= totalBits else { return nil }
            count -= 1
            remaining -= (count < 0) ? -count : count
            normalized[symbol] = count
            symbol += 1
            previousIsZero = (count == 0)

            while remaining < threshold {
                nbBits -= 1
                threshold >>= 1
            }
        }

        guard remaining == 1 else { return nil }
        pos += (bitPos + 7) >> 3
        return buildFSETable(normalized: Array(normalized.prefix(symbol)), accuracyLog: accuracyLog)
    }

    private static func buildFSETable(normalized: [Int], accuracyLog: Int) -> FSETable? {
        let tableSize = 1 << accuracyLog
        let tableMask = tableSize - 1
        let step = (tableSize >> 1) + (tableSize >> 3) + 3

        var symbols = Array(repeating: UInt8(0), count: tableSize)
        var nextState = Array(repeating: 0, count: normalized.count)
        var highThreshold = tableSize - 1

        for (sym, prob) in normalized.enumerated() where prob == -1 {
            guard highThreshold >= 0 else { return nil }
            symbols[highThreshold] = UInt8(sym)
            highThreshold -= 1
            nextState[sym] = 1
        }

        var position = 0
        for (sym, prob) in normalized.enumerated() where prob > 0 {
            nextState[sym] = prob
            for _ in 0..<prob {
                symbols[position] = UInt8(sym)
                repeat {
                    position = (position + step) & tableMask
                } while position > highThreshold
            }
        }
        guard position == 0 else { return nil }

        var entries = Array(repeating: FSEEntry(symbol: 0, numBits: 0, baseline: 0), count: tableSize)
        for i in 0..<tableSize {
            let sym = Int(symbols[i])
            let stateVal = nextState[sym]
            nextState[sym] = stateVal + 1
            let numBits = accuracyLog - highestBit(stateVal)
            let baseline = (stateVal << numBits) - tableSize
            entries[i] = FSEEntry(symbol: UInt8(sym), numBits: UInt8(numBits), baseline: UInt16(baseline))
        }
        return FSETable(accuracyLog: accuracyLog, entries: entries)
    }

    // MARK: - Reverse Bit Reader (RFC 8878 §4.2.1)

    private struct ReverseBitReader {
        private let bytes: [UInt8]
        private let start: Int
        private(set) var bitsRemaining: Int

        init?(bytes: [UInt8], start: Int, end: Int) {
            guard start < end else { return nil }
            let lastByte = bytes[end - 1]
            guard lastByte != 0 else { return nil }
            let sentinelBit = highestBit(Int(lastByte))
            self.bytes = bytes
            self.start = start
            self.bitsRemaining = (end - start - 1) * 8 + sentinelBit
        }

        mutating func readBits(_ count: Int) -> Int? {
            guard count >= 0, count <= bitsRemaining else { return nil }
            var value = 0
            for _ in 0..<count {
                bitsRemaining -= 1
                let byte = bytes[start + (bitsRemaining >> 3)]
                let bit = Int((byte >> (bitsRemaining & 7)) & 1)
                value = (value << 1) | bit
            }
            return value
        }

        func peekBitsPadded(_ count: Int) -> Int {
            var value = 0
            var cursor = bitsRemaining
            for _ in 0..<count {
                value <<= 1
                if cursor > 0 {
                    cursor -= 1
                    let byte = bytes[start + (cursor >> 3)]
                    value |= Int((byte >> (cursor & 7)) & 1)
                }
            }
            return value
        }

        mutating func consumeBits(_ count: Int) -> Bool {
            guard count >= 0, count <= bitsRemaining else { return false }
            bitsRemaining -= count
            return true
        }
    }

    // MARK: - Predefined Tables & Constants (RFC 8878 Appendix A)

    private static let predefinedLLTable = buildFSETable(
        normalized: [
            4, 3, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 1, 1,
            2, 2, 2, 2, 2, 2, 2, 2, 2, 3, 2, 1, 1, 1, 1, 1,
            -1, -1, -1, -1
        ],
        accuracyLog: 6
    )!

    private static let predefinedMLTable = buildFSETable(
        normalized: [
            1, 4, 3, 2, 2, 2, 2, 2, 2, 1, 1, 1, 1, 1, 1, 1,
            1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
            1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, -1, -1,
            -1, -1, -1, -1, -1
        ],
        accuracyLog: 6
    )!

    private static let predefinedOFTable = buildFSETable(
        normalized: [
            1, 1, 1, 1, 1, 1, 2, 2, 2, 1, 1, 1, 1, 1, 1, 1,
            1, 1, 1, 1, 1, 1, 1, 1, -1, -1, -1, -1, -1
        ],
        accuracyLog: 5
    )!

    private static let llBases = [
        0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15,
        16, 18, 20, 22, 24, 28, 32, 40, 48, 64, 128, 256, 512, 1_024, 2_048, 4_096,
        8_192, 16_384, 32_768, 65_536
    ]
    private static let llExtraBits = [
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        1, 1, 1, 1, 2, 2, 3, 3, 4, 6, 7, 8, 9, 10, 11, 12,
        13, 14, 15, 16
    ]

    private static let mlBases = [
        3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18,
        19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34,
        35, 37, 39, 41, 43, 47, 51, 59, 67, 83, 99, 131, 259, 515, 1_027, 2_051,
        4_099, 8_195, 16_387, 32_771, 65_539
    ]
    private static let mlExtraBits = [
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        1, 1, 1, 1, 2, 2, 3, 3, 4, 4, 5, 7, 8, 9, 10, 11,
        12, 13, 14, 15, 16
    ]

    private static func highestBit(_ value: Int) -> Int {
        Int.bitWidth - 1 - value.leadingZeroBitCount
    }

    private static func readUInt16LE(_ bytes: [UInt8], at offset: Int) -> UInt16 {
        UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
    }

    private static func readUInt32LE(_ bytes: [UInt8], at offset: Int) -> UInt32 {
        UInt32(bytes[offset])
            | (UInt32(bytes[offset + 1]) << 8)
            | (UInt32(bytes[offset + 2]) << 16)
            | (UInt32(bytes[offset + 3]) << 24)
    }

    private static func readUInt64LE(_ bytes: [UInt8], at offset: Int) -> UInt64 {
        UInt64(readUInt32LE(bytes, at: offset))
            | (UInt64(readUInt32LE(bytes, at: offset + 4)) << 32)
    }
}
