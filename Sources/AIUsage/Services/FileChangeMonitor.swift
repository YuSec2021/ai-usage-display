import Foundation
import CoreServices

/// FSEvents survives atomic file replacement and watches directories created after startup.
final class FileChangeMonitor: @unchecked Sendable {
    private final class Events: @unchecked Sendable {
        let lock = NSLock()
        var paths: Set<String> = []
        var rescan = false
        let changed: @Sendable () -> Void
        let roots: [String]
        init(roots: [String], changed: @escaping @Sendable () -> Void) { self.roots = roots; self.changed = changed }
    }

    private let events: Events
    private var stream: FSEventStreamRef?
    private let queue = DispatchQueue(label: "AIUsage.file-events", qos: .utility)

    init(roots: [URL], changed: @escaping @Sendable () -> Void = {}) {
        let roots = roots.map(Self.normalizedURL)
        events = Events(roots: roots.map(\.path), changed: changed)
        let parents = Set(roots.map { root in
            var parent = root.standardizedFileURL.resolvingSymlinksInPath().deletingLastPathComponent()
            while !FileManager.default.fileExists(atPath: parent.path), parent.path != "/" {
                parent.deleteLastPathComponent()
            }
            return parent.path
        })
        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passRetained(events).toOpaque(), retain: nil,
            release: { pointer in
                if let pointer { Unmanaged<Events>.fromOpaque(pointer).release() }
            }, copyDescription: nil
        )
        stream = FSEventStreamCreate(nil, { _, context, count, paths, flags, _ in
            guard let context else { return }
            let events = Unmanaged<Events>.fromOpaque(context).takeUnretainedValue()
            let paths = unsafeBitCast(paths, to: CFArray.self) as! [String]
            events.lock.lock()
            for i in 0..<count {
                let raw = paths[i]
                let path = raw.hasPrefix("/private/var/") || raw.hasPrefix("/private/tmp/")
                    ? String(raw.dropFirst("/private".count)) : raw
                guard events.roots.contains(where: { path == $0 || path.hasPrefix($0 + "/") || $0.hasPrefix(path + "/") }) else { continue }
                // Ignore unrelated parent-tree activity before doing any filesystem work.
                let directoryOnly = flags[i] & UInt32(kFSEventStreamEventFlagItemIsDir) != 0
                let structural = UInt32(kFSEventStreamEventFlagItemCreated | kFSEventStreamEventFlagItemRemoved
                    | kFSEventStreamEventFlagItemRenamed | kFSEventStreamEventFlagMustScanSubDirs
                    | kFSEventStreamEventFlagRootChanged | kFSEventStreamEventFlagEventIdsWrapped)
                if directoryOnly && flags[i] & structural == 0 { continue }
                events.paths.insert(FileChangeMonitor.normalizedURL(URL(fileURLWithPath: path)).path)
                if flags[i] & UInt32(kFSEventStreamEventFlagMustScanSubDirs
                    | kFSEventStreamEventFlagRootChanged | kFSEventStreamEventFlagEventIdsWrapped) != 0 {
                    events.rescan = true
                }
            }
            // Bound memory during a prolonged refresh; an overflow rebuilds the index.
            if events.paths.count > 4096 { events.paths.removeAll(); events.rescan = true }
            let hasChanges = !events.paths.isEmpty || events.rescan
            events.lock.unlock()
            if hasChanges { events.changed() }
        }, &context, Array(parents) as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.3,
        UInt32(kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagFileEvents
            | kFSEventStreamCreateFlagWatchRoot | kFSEventStreamCreateFlagNoDefer))
        if let stream {
            FSEventStreamSetDispatchQueue(stream, queue)
            if !FSEventStreamStart(stream) {
                FSEventStreamInvalidate(stream)
                FSEventStreamRelease(stream)
                self.stream = nil
            }
        } else {
            Unmanaged<Events>.fromOpaque(context.info!).release()
        }
    }

    static func normalizedURL(_ url: URL) -> URL {
        // FSEvents reports /private/var and /private/tmp; Foundation URLs may use their aliases.
        // Resolve the existing ancestor as well when the event describes a deleted path.
        var ancestor = url
        var suffix: [String] = []
        while !FileManager.default.fileExists(atPath: ancestor.path), ancestor.path != "/" {
            suffix.append(ancestor.lastPathComponent)
            ancestor.deleteLastPathComponent()
        }
        return suffix.reversed().reduce(ancestor.standardizedFileURL.resolvingSymlinksInPath()) {
            $0.appendingPathComponent($1)
        }
    }

    func consume() -> (paths: Set<String>, rescan: Bool) {
        events.lock.lock()
        defer { events.lock.unlock() }
        let result = (events.paths, events.rescan || stream == nil)
        events.paths.removeAll()
        events.rescan = false
        return result
    }

    var hasPendingEvents: Bool {
        events.lock.lock()
        defer { events.lock.unlock() }
        return events.rescan || !events.paths.isEmpty
    }

    deinit {
        if let stream {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
        }
    }
}

/// Owned by a provider actor. Metadata is refreshed only for paths reported by FSEvents.
final class UsageFileIndex {
    struct Entry {
        let url: URL
        let size: UInt64
        let modifiedAt: Date
    }

    private let roots: [URL]
    private let recursive: Bool
    private let accepts: (URL) -> Bool
    private let monitor: FileChangeMonitor
    private var entries: [String: Entry] = [:]
    private var initialized = false
    private(set) var scanCount = 0

    init(roots: [URL], recursive: Bool = true, accepts: @escaping (URL) -> Bool) {
        self.roots = roots.map(FileChangeMonitor.normalizedURL)
        self.recursive = recursive
        self.accepts = accepts
        monitor = FileChangeMonitor(roots: self.roots)
    }

    func files(forceScan: Bool = false) -> [Entry] {
        let changes = monitor.consume()
        if forceScan || !initialized || changes.rescan {
            initialized = true
            entries.removeAll()
            for root in roots { scan(root) }
        } else {
            for path in changes.paths {
                let url = URL(fileURLWithPath: path).standardizedFileURL
                for root in roots {
                    if root.path == path || root.path.hasPrefix(path + "/") {
                        remove(root)
                        scan(root)
                    } else if path.hasPrefix(root.path + "/") {
                        var directory: ObjCBool = false
                        let exists = FileManager.default.fileExists(atPath: path, isDirectory: &directory)
                        if directory.boolValue {
                            if recursive { remove(url); scan(url) }
                        } else if exists { update(url) }
                        else { remove(url) }
                    }
                }
            }
        }
        return Array(entries.values)
    }

    private func remove(_ url: URL) {
        entries = entries.filter { $0.key != url.path && !$0.key.hasPrefix(url.path + "/") }
    }

    private func scan(_ root: URL) {
        scanCount += 1
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        if recursive {
            guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles]) else { return }
            for case let url as URL in enumerator { update(url) }
        } else if let urls = try? FileManager.default.contentsOfDirectory(at: root,
            includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) {
            for url in urls { update(url) }
        }
    }

    private func update(_ input: URL) {
        let url = URL(fileURLWithPath: FileChangeMonitor.normalizedURL(input).path)
        guard accepts(url),
              let metadata = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]),
              metadata.isRegularFile == true, let size = metadata.fileSize,
              let modifiedAt = metadata.contentModificationDate else { return }
        entries[url.path] = Entry(url: url, size: UInt64(size), modifiedAt: modifiedAt)
    }
}
