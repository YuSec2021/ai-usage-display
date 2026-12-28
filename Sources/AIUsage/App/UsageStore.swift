import Foundation
import Combine

@MainActor
final class UsageStore: ObservableObject {
    @Published private(set) var snapshots = Dictionary(
        uniqueKeysWithValues: ProviderID.allCases.map {
            ($0, UsageSnapshot.empty($0, availability: .waitingForFirstSample))
        }
    )
    @Published private(set) var history: [DailyUsage] = []
    @Published private(set) var isRefreshing = false
    @Published private(set) var lastRefresh: Date?

    private let providers: [ProviderID: any UsageProvider]
    private let defaults: UserDefaults
    private let claudeModificationDate: () -> Date?
    private var pendingProviders: Set<ProviderID> = []
    private var refreshGeneration = 0
    private var refreshTask: Task<Void, Never>?
    private var sourceRefreshTask: Task<Void, Never>?
    private var sourceMonitors: [ProviderID: (roots: [URL], monitor: FileChangeMonitor)] = [:]
    private var lastClaudeDataModificationDate: Date?

    init(
        codexProvider: any UsageProvider = CodexUsageProvider(rateLimitReader: CodexRateLimitClient.reader()),
        claudeProvider: any UsageProvider = ClaudeUsageProvider(),
        kimiProvider: any UsageProvider = KimiUsageProvider(),
        miniMaxProvider: any UsageProvider = MiniMaxUsageProvider(),
        antigravityProvider: any UsageProvider = AntigravityUsageProvider(),
        grokProvider: any UsageProvider = GrokUsageProvider(),
        defaults: UserDefaults = .standard,
        startsAutomatically: Bool = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil,
        claudeModificationDate: @escaping () -> Date? = {
            [
                ProviderPaths.applicationSupport.appendingPathComponent("claude-snapshot.json"),
                ProviderPaths.claudeDesktopUsageHistory,
                ProviderPaths.claudeDesktopCacheDirectory
            ].compactMap {
                try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            }.max()
        }
    ) {
        self.providers = [
            .codex: codexProvider,
            .claudeCode: claudeProvider,
            .kimiCode: kimiProvider,
            .miniMax: miniMaxProvider,
            .antigravity: antigravityProvider,
            .grok: grokProvider
        ]
        self.defaults = defaults
        self.claudeModificationDate = claudeModificationDate
        // The XCTest host also constructs the app scene. Do not scan the user's
        // real CLI history while isolated provider tests are running.
        if startsAutomatically {
            migrateProviderSelectionForMiniMax()
            migrateProviderSelectionForAntigravity()
            migrateProviderSelectionForGrok()
            start()
        }
    }

    private func migrateProviderSelectionForMiniMax() {
        let migrationKey = "providers.selection.migrated.minimax"
        guard !defaults.bool(forKey: migrationKey) else { return }
        defer { defaults.set(true, forKey: migrationKey) }

        let previousDefault = [
            ProviderID.codex.rawValue,
            ProviderID.claudeCode.rawValue,
            ProviderID.kimiCode.rawValue
        ].joined(separator: ",")
        if defaults.string(forKey: ProviderID.selectionStorageKey) == previousDefault {
            defaults.set(
                ProviderID.defaultSelectionRawValue,
                forKey: ProviderID.selectionStorageKey
            )
        }
    }

    func migrateProviderSelectionForAntigravity() {
        let migrationKey = "providers.selection.migrated.antigravity"
        guard !defaults.bool(forKey: migrationKey) else { return }
        defer { defaults.set(true, forKey: migrationKey) }

        let previousDefaults = [
            [
                ProviderID.codex.rawValue,
                ProviderID.claudeCode.rawValue,
                ProviderID.kimiCode.rawValue
            ].joined(separator: ","),
            [
                ProviderID.codex.rawValue,
                ProviderID.claudeCode.rawValue,
                ProviderID.kimiCode.rawValue,
                ProviderID.miniMax.rawValue
            ].joined(separator: ",")
        ]
        if let stored = defaults.string(forKey: ProviderID.selectionStorageKey),
           previousDefaults.contains(stored) {
            defaults.set(
                ProviderID.defaultSelectionRawValue,
                forKey: ProviderID.selectionStorageKey
            )
        }
    }

    func migrateProviderSelectionForGrok() {
        let migrationKey = "providers.selection.migrated.grok"
        guard !defaults.bool(forKey: migrationKey) else { return }
        defer { defaults.set(true, forKey: migrationKey) }
        let previousDefault = ProviderID.allCases.filter { $0 != .grok }.map(\.rawValue).joined(separator: ",")
        if defaults.string(forKey: ProviderID.selectionStorageKey) == previousDefault {
            defaults.set(ProviderID.defaultSelectionRawValue, forKey: ProviderID.selectionStorageKey)
        }
    }

    func start() {
        guard refreshTask == nil else { return }
        lastClaudeDataModificationDate = claudeModificationDate()
        refreshTask = Task { [weak self] in
            await self?.refresh(showsProgress: false)
            while !Task.isCancelled {
                let storedInterval = self?.defaults.integer(forKey: "refresh.interval") ?? 0
                let seconds = storedInterval == 0 ? 30 : max(storedInterval, 15)
                try? await Task.sleep(for: .seconds(seconds))
                guard !Task.isCancelled else { break }
                await self?.refresh(showsProgress: false)
            }
        }
        let sources: [ProviderID: [URL]] = [
            .codex: [ProviderPaths.codexDirectory],
            .claudeCode: [ProviderPaths.claudeDirectory, ProviderPaths.applicationSupport,
                          ProviderPaths.claudeDesktopUsageHistory.deletingLastPathComponent(),
                          ProviderPaths.claudeDesktopCacheDirectory],
            .kimiCode: [ProviderPaths.kimiDirectory] + ProviderPaths.kimiDesktopLogURLs.map { $0.deletingLastPathComponent() },
            .miniMax: [ProviderPaths.miniMaxDesktopCacheDirectory]
        ]
        for (id, roots) in sources {
            let canonical = roots.map { $0.standardizedFileURL.resolvingSymlinksInPath() }
            sourceMonitors[id] = (canonical, FileChangeMonitor(roots: canonical) { [weak self] in
                Task { @MainActor [weak self] in self?.scheduleSourceRefresh() }
            })
        }
    }

    private func scheduleSourceRefresh() {
        guard sourceRefreshTask == nil else { return }
        let generation = refreshGeneration
        sourceRefreshTask = Task { [weak self] in
            // Fixed window rather than trailing debounce: continuous writes cannot starve it.
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, let self else { return }
            var dirty: Set<ProviderID> = []
            for (id, source) in sourceMonitors {
                let events = source.monitor.consume()
                if events.rescan || events.paths.contains(where: { path in
                    source.roots.contains { path == $0.path || path.hasPrefix($0.path + "/") || $0.path.hasPrefix(path + "/") }
                }) { dirty.insert(id) }
            }
            await refresh(providers: dirty, showsProgress: false)
            guard generation == refreshGeneration else { return }
            sourceRefreshTask = nil
            // Events delivered while load() was running remain in each monitor.
            if sourceMonitors.values.contains(where: { $0.monitor.hasPendingEvents }) { scheduleSourceRefresh() }
        }
    }

    func stop() {
        refreshGeneration += 1
        pendingProviders.removeAll()
        loading = false
        isRefreshing = false
        refreshTask?.cancel()
        refreshTask = nil
        sourceRefreshTask?.cancel()
        sourceRefreshTask = nil
        sourceMonitors.removeAll()
    }

    func restart() {
        stop()
        start()
    }

    private var loading = false

    func refresh(providers requested: Set<ProviderID> = Set(ProviderID.allCases), showsProgress: Bool = true) async {
        guard !requested.isEmpty else { return }
        pendingProviders.formUnion(requested)
        clearDeselectedProviders()
        if showsProgress, !isRefreshing { isRefreshing = true }
        guard !loading else { return }
        loading = true
        let generation = refreshGeneration
        defer {
            if generation == refreshGeneration {
                loading = false
                if isRefreshing { isRefreshing = false }
            }
        }

        while !pendingProviders.isEmpty, generation == refreshGeneration, !Task.isCancelled {
            let active = pendingProviders.intersection(selectedProviders)
            pendingProviders.removeAll()

            await withTaskGroup(of: ProviderResult.self) { group in
                for id in active {
                    if let provider = providers[id] { group.addTask { await provider.loadUsingFileEvents() } }
                }

                for await result in group {
                    let id = result.snapshot.provider
                    guard generation == refreshGeneration, !Task.isCancelled,
                          selectedProviders.contains(id), !pendingProviders.contains(id) else { continue }
                    apply(result)
                }
            }
            if generation == refreshGeneration { clearDeselectedProviders() }
        }
    }

    private var selectedProviders: Set<ProviderID> {
        ProviderID.selectedProviders(from: defaults.string(forKey: ProviderID.selectionStorageKey)
            ?? ProviderID.defaultSelectionRawValue)
    }

    private func clearDeselectedProviders() {
        for provider in ProviderID.allCases where !selectedProviders.contains(provider) {
            let empty = UsageSnapshot.empty(provider, availability: .waitingForFirstSample)
            if snapshots[provider] != empty { snapshots[provider] = empty }
            if history.contains(where: { $0.provider == provider }) { history.removeAll { $0.provider == provider } }
        }
    }

    private func apply(_ result: ProviderResult) {
        let id = result.snapshot.provider
        let snapshotChanged = snapshots[id] != result.snapshot
        let nextHistory = (history.filter { $0.provider != id } + result.dailyUsage).sorted {
            $0.date == $1.date ? $0.provider.rawValue < $1.provider.rawValue : $0.date < $1.date
        }
        let historyChanged = history != nextHistory
        if snapshotChanged { snapshots[id] = result.snapshot }
        if historyChanged { history = nextHistory }
        if snapshotChanged || historyChanged { lastRefresh = Date() }
    }

    func refreshClaudeIfSnapshotChanged() async {
        guard !isRefreshing,
              selectedProviders.contains(.claudeCode),
              let modifiedAt = claudeModificationDate(),
              modifiedAt != lastClaudeDataModificationDate else { return }

        let generation = refreshGeneration
        await refresh(providers: [.claudeCode])
        if generation == refreshGeneration { lastClaudeDataModificationDate = modifiedAt }
    }

    func snapshot(for provider: ProviderID) -> UsageSnapshot {
        snapshots[provider] ?? .empty(provider, availability: .waitingForFirstSample)
    }
}
