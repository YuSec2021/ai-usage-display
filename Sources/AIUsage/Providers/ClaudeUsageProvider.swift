import Foundation

actor ClaudeUsageProvider: UsageProvider {
    nonisolated let id = ProviderID.claudeCode
    let claudeDirectory: URL
    let snapshotURL: URL
    let planUsageURL: URL
    let desktopCacheDirectory: URL
    let calendar: Calendar
    private let fileIndex: UsageFileIndex
    private let desktopCacheIndex: UsageFileIndex
    private let decoder = JSONDecoder()
    private var metricCache: ClaudeMetricCache?
    private var transcriptStates: [URL: ClaudeTranscriptFileState] = [:]
    private var desktopCacheStates: [URL: ClaudeDesktopCacheFileState] = [:]
    private let transcriptScanChunkBytes: Int
    private let maximumDesktopCacheFileSize = 10 * 1_024 * 1_024
    private let now: @Sendable () -> Date

    init(
        claudeDirectory: URL = ProviderPaths.claudeDirectory,
        snapshotURL: URL = ProviderPaths.applicationSupport.appendingPathComponent("claude-snapshot.json"),
        planUsageURL: URL = ProviderPaths.claudeDesktopUsageHistory,
        desktopCacheDirectory: URL? = nil,
        calendar: Calendar = .current,
        transcriptScanChunkBytes: Int = 4 * 1_024 * 1_024,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        let resolvedDesktopCacheDirectory = desktopCacheDirectory ?? (
            planUsageURL.standardizedFileURL == ProviderPaths.claudeDesktopUsageHistory.standardizedFileURL
                ? ProviderPaths.claudeDesktopCacheDirectory
                : planUsageURL.deletingLastPathComponent().appendingPathComponent("Cache/Cache_Data", isDirectory: true)
        )
        self.claudeDirectory = claudeDirectory
        self.snapshotURL = snapshotURL
        self.planUsageURL = planUsageURL
        self.desktopCacheDirectory = resolvedDesktopCacheDirectory
        self.calendar = calendar
        self.transcriptScanChunkBytes = max(transcriptScanChunkBytes, 1)
        self.now = now
        self.fileIndex = UsageFileIndex(roots: [claudeDirectory.appendingPathComponent("projects")],
            accepts: { $0.pathExtension == "jsonl" })
        self.desktopCacheIndex = UsageFileIndex(roots: [resolvedDesktopCacheDirectory], recursive: false, accepts: { _ in true })
    }

    func load() async -> ProviderResult { await load(forceScan: true) }

    func loadUsingFileEvents() async -> ProviderResult { await load(forceScan: false) }

    private func load(forceScan: Bool) async -> ProviderResult {
        let hasCLIData = FileManager.default.fileExists(atPath: claudeDirectory.path)
        let hasDesktopData = FileManager.default.fileExists(atPath: planUsageURL.path)
        let hasDesktopCacheData = FileManager.default.fileExists(atPath: desktopCacheDirectory.path)
        guard hasCLIData || hasDesktopData || hasDesktopCacheData else {
            return ProviderResult(snapshot: .empty(id, availability: .cliNotInstalled), dailyUsage: [])
        }

        let daily = hasCLIData ? loadDailyUsage(forceScan: forceScan) : []
        let statusValue = (try? Data(contentsOf: snapshotURL))
            .flatMap { try? decoder.decode(ClaudeStatusSnapshot.self, from: $0) }
        let desktopSample = loadLatestDesktopUsage()
        let desktopCacheSample = hasDesktopCacheData ? loadLatestDesktopCacheUsage(forceScan: forceScan) : nil

        let today = daily.first { calendar.isDate($0.date, inSameDayAs: now()) }?.tokens
        guard statusValue != nil || desktopSample != nil || desktopCacheSample != nil || !daily.isEmpty else {
            let state: ProviderAvailability = ClaudeIntegrationManager.isInstalled
                ? .waitingForFirstSample
                : .integrationNotInstalled
            return ProviderResult(snapshot: .empty(id, availability: state), dailyUsage: daily)
        }

        let statusObservedAt = statusValue?.collectedAt.map(Date.init(timeIntervalSince1970:))
            ?? (try? snapshotURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
            ?? .distantPast
        var windows: [RateLimitWindow] = []
        var quotaDates: [Date] = []
        for (kind, label, minutes, cliWindow, desktopPercentage, desktopReset, cacheWindow) in [
            (WindowKind.short, L10n.text("5 小时", "5 hours"), 300,
             statusValue?.rateLimits?.fiveHour, desktopSample?.fiveHour, desktopSample?.fiveHourResetsAt,
             desktopCacheSample?.fiveHour),
            (.long, L10n.text("7 天", "7 days"), 10_080,
             statusValue?.rateLimits?.sevenDay, desktopSample?.sevenDay, desktopSample?.sevenDayResetsAt,
             desktopCacheSample?.sevenDay)
        ] {
            // Select each quota independently: a newer snapshot can omit a window.
            var candidates: [(window: ClaudeRateWindow, date: Date)] = []
            if let cliWindow, cliWindow.usedPercentage != nil {
                candidates.append((cliWindow, statusObservedAt))
            }
            if let desktopSample, let desktopPercentage {
                var resetTimestamp = desktopReset?.timeIntervalSince1970
                if let cliReset = cliWindow?.resetsAt,
                   desktopSample.observedAt.timeIntervalSince1970 < cliReset,
                   desktopSample.observedAt.timeIntervalSince1970 >= cliReset - Double(minutes) * 60 {
                    resetTimestamp = cliReset
                }
                candidates.append((ClaudeRateWindow(
                    usedPercentage: desktopPercentage,
                    resetsAt: resetTimestamp
                ), desktopSample.observedAt))
            }
            if let desktopCacheSample, let cacheWindow, cacheWindow.usedPercentage != nil {
                candidates.append((cacheWindow, desktopCacheSample.observedAt))
            }
            let latest = candidates.max { $0.date < $1.date }
            guard let latest else { continue }
            quotaDates.append(latest.date)
            let maximumExpiry = latest.date.addingTimeInterval(Double(minutes) * 60)
            let expiresAt = min(
                latest.window.resetsAt.map(Date.init(timeIntervalSince1970:)) ?? maximumExpiry,
                maximumExpiry
            )
            // A refresh cannot make a quota from a previous window current again.
            guard expiresAt > now() else { continue }
            windows.append(RateLimitWindow(
                kind: kind,
                label: label,
                usedPercentage: latest.window.usedPercentage ?? 0,
                resetsAt: latest.window.resetsAt.map(Date.init(timeIntervalSince1970:)),
                durationMinutes: minutes
            ))
        }

        let observedAt = quotaDates.max() ?? max(statusObservedAt, daily.last?.date ?? .distantPast)
        let availability: ProviderAvailability = !quotaDates.isEmpty && windows.isEmpty
            ? .stale(lastUpdated: observedAt)
            : .ready(lastUpdated: observedAt)
        let snapshot = UsageSnapshot(
            provider: id,
            windows: windows,
            // The status-line value describes one context window, not a daily
            // total. Never present an old session snapshot as today's usage.
            todayTokens: today,
            estimatedCostUSD: statusValue?.cost?.totalCostUSD.map { Decimal($0) },
            observedAt: observedAt,
            availability: availability
        )
        return ProviderResult(snapshot: snapshot, dailyUsage: daily)
    }

    private func loadLatestDesktopCacheUsage(forceScan: Bool) -> ClaudeDesktopCacheSample? {
        let files = desktopCacheIndex.files(forceScan: forceScan)
        let currentFiles = Set(files.map(\.url))
        desktopCacheStates = desktopCacheStates.filter { currentFiles.contains($0.key) }

        for file in files {
            if let existing = desktopCacheStates[file.url],
               existing.size == file.size,
               existing.modifiedAt == file.modifiedAt {
                continue
            }

            let sample: ClaudeDesktopCacheSample?
            if file.size <= UInt64(maximumDesktopCacheFileSize),
               let data = try? Data(contentsOf: file.url, options: [.mappedIfSafe]),
               let decoded = Self.desktopCacheSample(from: data, fallbackDate: file.modifiedAt) {
                sample = decoded
            } else {
                sample = desktopCacheStates[file.url]?.sample
            }
            desktopCacheStates[file.url] = ClaudeDesktopCacheFileState(
                size: file.size,
                modifiedAt: file.modifiedAt,
                sample: sample
            )
        }

        return desktopCacheStates.values
            .compactMap(\.sample)
            .max(by: { $0.observedAt < $1.observedAt })
    }

    nonisolated static func isClaudeUsageCacheKey(_ key: String) -> Bool {
        guard let markerRange = key.range(of: "https://claude.ai/api/organizations/") else {
            return false
        }
        let remainder = key[markerRange.upperBound...]
        let pathOnly = remainder.split(separator: "?", maxSplits: 1).first ?? remainder
        let segments = pathOnly.split(separator: "/")
        return segments.count == 2 && segments[1] == "usage" && !segments[0].isEmpty
    }

    nonisolated static func desktopCacheSample(
        from data: Data,
        fallbackDate: Date
    ) -> ClaudeDesktopCacheSample? {
        guard let response = ChromiumSimpleCache.decodeResponse(from: data, acceptsKey: isClaudeUsageCacheKey),
              response.statusCode == 200,
              let payload = try? JSONDecoder().decode(ClaudeDesktopCacheUsageResponse.self, from: response.body) else {
            return nil
        }

        let fiveHour = payload.fiveHour?.asRateWindow
        let sevenDay = payload.sevenDay?.asRateWindow
        guard fiveHour != nil || sevenDay != nil else { return nil }

        let observedAt = response.responseDate
            ?? ISODateParser.parse(payload.sevenDayBreakdown?.asOf)
            ?? fallbackDate
        return ClaudeDesktopCacheSample(
            observedAt: observedAt,
            fiveHour: fiveHour,
            sevenDay: sevenDay
        )
    }

    private func loadLatestDesktopUsage() -> ClaudeDesktopUsageSample? {
        guard let data = try? Data(contentsOf: planUsageURL, options: [.mappedIfSafe]),
              let history = try? decoder.decode(ClaudeDesktopUsageHistory.self, from: data) else {
            return nil
        }
        let samples = history.samples
            .compactMap(\.normalized)
            .sorted { $0.observedAt < $1.observedAt }
        guard var latest = samples.last else { return nil }
        latest.fiveHourResetsAt = inferredReset(from: samples, usage: \.fiveHour, duration: 5 * 60 * 60, startsAfter: { $0 == 0 })
        latest.sevenDayResetsAt = inferredReset(from: samples, usage: \.sevenDay, duration: 7 * 24 * 60 * 60, startsAfter: { $0 <= 0 })
        return latest
    }

    // Each window keeps its existing zero/negative boundary policy.
    private func inferredReset(
        from samples: [ClaudeDesktopUsageSample],
        usage field: KeyPath<ClaudeDesktopUsageSample, Double?>,
        duration: TimeInterval,
        startsAfter: (Double) -> Bool
    ) -> Date? {
        var windowStartedAt: Date?
        var previousUsage: Double?
        for sample in samples {
            guard let usage = sample[keyPath: field] else { continue }
            defer { previousUsage = usage }
            if usage <= 0 {
                windowStartedAt = nil
                continue
            }
            if let previousUsage, startsAfter(previousUsage) || usage < previousUsage {
                windowStartedAt = sample.observedAt
            }
        }
        return windowStartedAt?.addingTimeInterval(duration)
    }

    private func loadDailyUsage(forceScan: Bool) -> [DailyUsage] {
        let metrics = claudeDirectory.appendingPathComponent("metrics/costs.jsonl")
        let metricUsage = aggregateMetricsFile(metrics) ?? []
        let transcriptUsage = aggregateTranscripts(forceScan: forceScan)

        // Some Claude Code versions leave costs.jsonl behind or append entries
        // whose token counts are zero. Never let that stale source hide newer,
        // richer transcript usage. The sources describe the same activity, so
        // choose the more complete value per day instead of summing both.
        var byDay = Dictionary(uniqueKeysWithValues: metricUsage.map { ($0.date, $0) })
        for usage in transcriptUsage {
            if let existing = byDay[usage.date], existing.tokens.total > usage.tokens.total {
                continue
            }
            byDay[usage.date] = usage
        }
        return byDay.values.sorted { $0.date < $1.date }
    }

    private func aggregateMetricsFile(_ url: URL) -> [DailyUsage]? {
        let cutoff = historyCutoff
        guard let metadata = fileMetadata(url) else {
            metricCache = nil
            return nil
        }
        if let metricCache,
           metricCache.size == metadata.size,
           metricCache.modifiedAt == metadata.modifiedAt {
            return metricCache.usage.filter { $0.date >= cutoff }
        }
        guard let data = try? Data(contentsOf: url, options: [.mappedIfSafe]),
              let text = String(data: data, encoding: .utf8) else { return nil }
        var buckets: [Date: TokenUsage] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            guard let lineData = line.data(using: .utf8),
                  let entry = try? decoder.decode(ClaudeMetricEntry.self, from: lineData),
                  let date = ISODateParser.parse(entry.timestamp),
                  date >= cutoff else { continue }
            let day = calendar.startOfDay(for: date)
            buckets[day, default: .zero] = buckets[day, default: .zero] + entry.asUsage
        }
        let usage = buckets.map { DailyUsage(date: $0.key, provider: id, tokens: $0.value) }.sorted { $0.date < $1.date }
        metricCache = ClaudeMetricCache(size: metadata.size, modifiedAt: metadata.modifiedAt, usage: usage)
        return usage
    }

    private func aggregateTranscripts(forceScan: Bool) -> [DailyUsage] {
        let cutoff = historyCutoff
        var currentFiles = Set<URL>()

        for file in fileIndex.files(forceScan: forceScan) {
            let url = file.url
            let metadata = ClaudeFileMetadata(size: file.size, modifiedAt: file.modifiedAt)
            guard metadata.modifiedAt >= cutoff else { continue }
            currentFiles.insert(url)
            if let existing = transcriptStates[url],
               existing.size == metadata.size,
               existing.modifiedAt == metadata.modifiedAt { continue }
            transcriptStates[url] = parseTranscriptChanges(
                in: url,
                metadata: metadata,
                cutoff: cutoff,
                previousState: transcriptStates[url]
            )
        }

        transcriptStates = transcriptStates.filter { currentFiles.contains($0.key) }
        var buckets: [Date: TokenUsage] = [:]
        var seenMessages = Set<String>()
        for state in transcriptStates.values {
            for (messageID, value) in state.messages
            where value.day >= cutoff && seenMessages.insert(messageID).inserted {
                buckets[value.day, default: .zero] = buckets[value.day, default: .zero] + value.usage
            }
            for (day, usage) in state.anonymousUsage where day >= cutoff {
                buckets[day, default: .zero] = buckets[day, default: .zero] + usage
            }
        }
        return buckets.map { DailyUsage(date: $0.key, provider: id, tokens: $0.value) }.sorted { $0.date < $1.date }
    }

    private var historyCutoff: Date {
        calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now()))
            ?? .distantPast
    }

    private func parseTranscriptChanges(
        in url: URL,
        metadata: ClaudeFileMetadata,
        cutoff: Date,
        previousState: ClaudeTranscriptFileState?
    ) -> ClaudeTranscriptFileState {
        var state = previousState ?? ClaudeTranscriptFileState()
        if metadata.size < state.cursor.offset || (metadata.size == state.size && metadata.modifiedAt != state.modifiedAt) {
            state = ClaudeTranscriptFileState()
        }
        do {
            let cursor = try IncrementalLineReader.read(
                from: url, size: metadata.size, cursor: state.cursor,
                initialOffset: { try initialTranscriptOffset(handle: $0, size: metadata.size, cutoff: cutoff) }
            ) { consumeTranscript($0, cutoff: cutoff, state: &state) }
            state.cursor = cursor
            state.size = metadata.size
            state.modifiedAt = metadata.modifiedAt
            return state
        } catch {
            return previousState ?? state
        }
    }

    /// Claude transcripts are chronological JSONL files. Scan backwards until
    /// a timestamp older than the history window is found, then parse forward
    /// from that chunk so large files retain every recent usage record.
    private func initialTranscriptOffset(
        handle: FileHandle,
        size: UInt64,
        cutoff: Date
    ) throws -> UInt64 {
        let chunkSize = UInt64(transcriptScanChunkBytes)
        var chunkEnd = size

        while chunkEnd > 0 {
            let chunkStart = chunkEnd > chunkSize ? chunkEnd - chunkSize : 0
            try handle.seek(toOffset: chunkStart)
            var chunk = try handle.read(upToCount: Int(chunkEnd - chunkStart)) ?? Data()
            if chunkStart > 0, let newline = chunk.firstIndex(of: 0x0A) {
                chunk.removeSubrange(chunk.startIndex...newline)
            }

            let containsOlderEntry = chunk
                .split(separator: 0x0A)
                .contains { line in
                    guard let entry = try? decoder.decode(
                        ClaudeTimestampEntry.self,
                        from: Data(line)
                    ),
                    let date = ISODateParser.parse(entry.timestamp) else {
                        return false
                    }
                    return date < cutoff
                }
            if containsOlderEntry || chunkStart == 0 { return chunkStart }
            chunkEnd = chunkStart
        }
        return 0
    }

    @discardableResult
    private func consumeTranscript(
        _ line: Data,
        cutoff: Date,
        state: inout ClaudeTranscriptFileState
    ) -> Bool {
        guard let entry = try? decoder.decode(ClaudeTranscriptEntry.self, from: line)
        else { return false }
        // Valid non-usage records are complete and must not be kept as a
        // partial final line.
        guard let usage = entry.message?.usage ?? entry.usage,
              let date = ISODateParser.parse(entry.timestamp),
              date >= cutoff else { return true }

        let day = calendar.startOfDay(for: date)
        if let messageID = entry.message?.id {
            state.messages[messageID] = ClaudeDatedUsage(day: day, usage: usage.asUsage)
        } else {
            state.anonymousUsage[day, default: .zero] = state.anonymousUsage[day, default: .zero]
                + usage.asUsage
        }
        return true
    }

    private func fileMetadata(_ url: URL) -> ClaudeFileMetadata? {
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
              let size = values.fileSize,
              let modifiedAt = values.contentModificationDate else { return nil }
        return ClaudeFileMetadata(size: UInt64(size), modifiedAt: modifiedAt)
    }
}

private struct ClaudeFileMetadata {
    let size: UInt64
    let modifiedAt: Date
}

private struct ClaudeMetricCache {
    let size: UInt64
    let modifiedAt: Date
    let usage: [DailyUsage]
}

private struct ClaudeDatedUsage {
    let day: Date
    let usage: TokenUsage
}

private struct ClaudeTranscriptFileState {
    var size: UInt64 = 0
    var modifiedAt: Date = .distantPast
    var cursor = IncrementalLineReader.Cursor()
    var messages: [String: ClaudeDatedUsage] = [:]
    var anonymousUsage: [Date: TokenUsage] = [:]
}

struct ClaudeStatusSnapshot: Decodable {
    let collectedAt: Double?
    let rateLimits: ClaudeRateLimits?
    let contextWindow: ClaudeContextWindow?
    let cost: ClaudeCost?

    enum CodingKeys: String, CodingKey {
        case collectedAt = "collected_at"
        case rateLimits = "rate_limits"
        case contextWindow = "context_window"
        case cost
    }
}

struct ClaudeRateLimits: Decodable {
    let fiveHour: ClaudeRateWindow?
    let sevenDay: ClaudeRateWindow?

    enum CodingKeys: String, CodingKey {
        case fiveHour = "five_hour"
        case sevenDay = "seven_day"
    }
}

struct ClaudeRateWindow: Decodable {
    let usedPercentage: Double?
    let resetsAt: Double?

    enum CodingKeys: String, CodingKey {
        case usedPercentage = "used_percentage"
        case resetsAt = "resets_at"
    }
}

struct ClaudeContextWindow: Decodable {
    let currentUsage: ClaudeTokenValues?

    enum CodingKeys: String, CodingKey {
        case currentUsage = "current_usage"
    }
}

struct ClaudeCost: Decodable {
    let totalCostUSD: Double?

    enum CodingKeys: String, CodingKey {
        case totalCostUSD = "total_cost_usd"
    }
}

struct ClaudeTokenValues: Decodable {
    let inputTokens: Int?
    let outputTokens: Int?
    let cacheCreationInputTokens: Int?
    let cacheReadInputTokens: Int?

    enum CodingKeys: String, CodingKey {
        case inputTokens = "input_tokens"
        case outputTokens = "output_tokens"
        case cacheCreationInputTokens = "cache_creation_input_tokens"
        case cacheReadInputTokens = "cache_read_input_tokens"
    }

    var asUsage: TokenUsage {
        let cached = (cacheCreationInputTokens ?? 0) + (cacheReadInputTokens ?? 0)
        return TokenUsage(
            input: (inputTokens ?? 0) + cached,
            cachedInput: cached,
            output: outputTokens ?? 0,
            reasoningOutput: 0
        )
    }
}

struct ClaudeMetricEntry: Decodable {
    let timestamp: String?
    let inputTokens: Int?
    let outputTokens: Int?

    enum CodingKeys: String, CodingKey {
        case timestamp
        case inputTokens = "input_tokens"
        case outputTokens = "output_tokens"
    }

    var asUsage: TokenUsage {
        TokenUsage(input: inputTokens ?? 0, cachedInput: 0, output: outputTokens ?? 0, reasoningOutput: 0)
    }
}

struct ClaudeTranscriptEntry: Decodable {
    let timestamp: String?
    let usage: ClaudeTokenValues?
    let message: ClaudeMessage?
}

private struct ClaudeTimestampEntry: Decodable {
    let timestamp: String?
}

struct ClaudeMessage: Decodable {
    let id: String?
    let model: String?
    let usage: ClaudeTokenValues?
}

private struct ClaudeDesktopUsageHistory: Decodable {
    let samples: [ClaudeDesktopRawSample]
}

private struct ClaudeDesktopRawSample: Decodable {
    let timestamp: Double
    let usage: ClaudeDesktopUsage

    enum CodingKeys: String, CodingKey {
        case timestamp = "t"
        case usage = "u"
    }

    var normalized: ClaudeDesktopUsageSample? {
        guard usage.fiveHour != nil || usage.sevenDay != nil else { return nil }
        let seconds = timestamp > 10_000_000_000 ? timestamp / 1_000 : timestamp
        return ClaudeDesktopUsageSample(
            observedAt: Date(timeIntervalSince1970: seconds),
            fiveHour: usage.fiveHour,
            sevenDay: usage.sevenDay
        )
    }
}

private struct ClaudeDesktopUsage: Decodable {
    let fiveHour: Double?
    let sevenDay: Double?

    enum CodingKeys: String, CodingKey {
        case fiveHour = "fh"
        case sevenDay = "sd"
    }
}

private struct ClaudeDesktopUsageSample {
    let observedAt: Date
    let fiveHour: Double?
    let sevenDay: Double?
    var fiveHourResetsAt: Date? = nil
    var sevenDayResetsAt: Date? = nil
}

struct ClaudeDesktopCacheSample: Sendable {
    let observedAt: Date
    let fiveHour: ClaudeRateWindow?
    let sevenDay: ClaudeRateWindow?
}

private struct ClaudeDesktopCacheFileState {
    let size: UInt64
    let modifiedAt: Date
    let sample: ClaudeDesktopCacheSample?
}

private struct ClaudeDesktopCacheUsageResponse: Decodable {
    let fiveHour: ClaudeDesktopCacheWindow?
    let sevenDay: ClaudeDesktopCacheWindow?
    let sevenDayBreakdown: ClaudeDesktopCacheBreakdown?

    enum CodingKeys: String, CodingKey {
        case fiveHour = "five_hour"
        case sevenDay = "seven_day"
        case sevenDayBreakdown = "seven_day_breakdown"
    }
}

private struct ClaudeDesktopCacheWindow: Decodable {
    let utilization: Double?
    let utilizationPrecise: Double?
    let resetsAt: String?

    enum CodingKeys: String, CodingKey {
        case utilization
        case utilizationPrecise = "utilization_precise"
        case resetsAt = "resets_at"
    }

    var asRateWindow: ClaudeRateWindow? {
        guard let used = utilization ?? utilizationPrecise, used.isFinite else { return nil }
        return ClaudeRateWindow(
            usedPercentage: used,
            resetsAt: ISODateParser.parse(resetsAt)?.timeIntervalSince1970
        )
    }
}

private struct ClaudeDesktopCacheBreakdown: Decodable {
    let asOf: String?

    enum CodingKeys: String, CodingKey {
        case asOf = "as_of"
    }
}
