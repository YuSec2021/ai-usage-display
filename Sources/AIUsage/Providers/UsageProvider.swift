import Foundation

protocol UsageProvider: Sendable {
    var id: ProviderID { get }
    func load() async -> ProviderResult
    func loadUsingFileEvents() async -> ProviderResult
}

extension UsageProvider {
    func loadUsingFileEvents() async -> ProviderResult { await load() }
}

enum ProviderPaths {
    static var homeDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
    }

    static var codexDirectory: URL {
        homeDirectory.appendingPathComponent(".codex", isDirectory: true)
    }

    static var claudeDirectory: URL {
        homeDirectory.appendingPathComponent(".claude", isDirectory: true)
    }

    static var kimiDirectory: URL {
        if let configured = ProcessInfo.processInfo.environment["KIMI_CODE_HOME"],
           !configured.isEmpty {
            return URL(
                fileURLWithPath: (configured as NSString).expandingTildeInPath,
                isDirectory: true
            )
        }

        let current = homeDirectory.appendingPathComponent(".kimi-code", isDirectory: true)
        if FileManager.default.fileExists(atPath: current.path) {
            return current
        }
        return homeDirectory.appendingPathComponent(".kimi", isDirectory: true)
    }

    static var miniMaxDesktopCacheDirectory: URL {
        homeDirectory
            .appendingPathComponent(
                "Library/Application Support/MiniMax/Cache/Cache_Data",
                isDirectory: true
            )
    }

    static var kimiDesktopLogURLs: [URL] {
        let directory = homeDirectory
            .appendingPathComponent("Library/Logs/kimi-desktop", isDirectory: true)
        return [
            directory.appendingPathComponent("main.old.log"),
            directory.appendingPathComponent("main.log")
        ]
    }

    static var claudeDesktopUsageHistory: URL {
        homeDirectory
            .appendingPathComponent("Library/Application Support/Claude", isDirectory: true)
            .appendingPathComponent("plan-usage-history.json")
    }

    static var claudeDesktopCacheDirectory: URL {
        let base = homeDirectory
            .appendingPathComponent("Library/Application Support/Claude", isDirectory: true)
        let primary = base.appendingPathComponent("Cache/Cache_Data", isDirectory: true)
        if FileManager.default.fileExists(atPath: primary.path) {
            return primary
        }
        return base.appendingPathComponent("Cache.noindex/Cache_Data", isDirectory: true)
    }

    static var antigravityDirectories: [URL] {
        if let configured = ProcessInfo.processInfo.environment["ANTIGRAVITY_HOME"],
           !configured.isEmpty {
            return [
                URL(
                    fileURLWithPath: (configured as NSString).expandingTildeInPath,
                    isDirectory: true
                )
            ]
        }
        return [
            homeDirectory.appendingPathComponent(".gemini/antigravity", isDirectory: true),
            homeDirectory.appendingPathComponent(".gemini/antigravity-ide", isDirectory: true)
        ]
    }

    static var antigravityAppBundleURL: URL {
        URL(fileURLWithPath: "/Applications/Antigravity.app", isDirectory: true)
    }

    static var hasAntigravityInstallation: Bool {
        let fileManager = FileManager.default
        return antigravityDirectories.contains { fileManager.fileExists(atPath: $0.path) }
            || fileManager.fileExists(atPath: antigravityAppBundleURL.path)
    }

    static var grokBotCacheDirectory: URL {
        let configured = ProcessInfo.processInfo.environment["GROK_BOT_HOME"]
        let root = configured.flatMap { $0.isEmpty ? nil : URL(
            fileURLWithPath: ($0 as NSString).expandingTildeInPath, isDirectory: true
        ) } ?? homeDirectory.appendingPathComponent("Library/Application Support/Grok Bot", isDirectory: true)
        return root.appendingPathComponent("sand-client-persistence", isDirectory: true)
    }

    static var applicationSupport: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AI Usage", isDirectory: true)
    }
}
