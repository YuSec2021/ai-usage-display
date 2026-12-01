import XCTest
@testable import AIUsage

final class FileChangeMonitorTests: XCTestCase {
    private func directory() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return root
    }

    private func waitFor(_ check: () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while !check(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertTrue(check(), "FSEvents did not deliver the final file state")
    }

    func testIdleIndexDoesNotEnumerateHistoryAndAppendOnlyChangesMetadata() async throws {
        let root = try directory()
        for n in 0..<200 { try Data("a".utf8).write(to: root.appendingPathComponent("\(n).jsonl")) }
        let index = UsageFileIndex(roots: [root], accepts: { $0.pathExtension == "jsonl" })
        XCTAssertEqual(index.files().count, 200)
        let barrier = root.appendingPathComponent("ready.jsonl")
        try Data("ready".utf8).write(to: barrier)
        try await waitFor { index.files().count == 201 }
        try FileManager.default.removeItem(at: barrier)
        try await waitFor { index.files().count == 200 }
        let scans = index.scanCount
        for _ in 0..<20 { XCTAssertEqual(index.files().count, 200) }
        XCTAssertEqual(index.scanCount, scans)
        let file = root.appendingPathComponent("0.jsonl")
        try Data("appended".utf8).write(to: file)
        try await waitFor { index.files().first { $0.url == file }?.size == 8 }
        XCTAssertEqual(index.scanCount, scans, "An individual file event must not enumerate the directory")
    }

    func testLateDirectoryRenameDeletionAndAtomicReplacementAreDiscovered() async throws {
        let parent = try directory()
        let root = parent.appendingPathComponent("projects")
        let index = UsageFileIndex(roots: [root], accepts: { $0.pathExtension == "jsonl" })
        XCTAssertTrue(index.files().isEmpty)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let first = root.appendingPathComponent("first.jsonl")
        try Data("a".utf8).write(to: first)
        try await waitFor { index.files().map(\.url).contains(first) }
        let renamed = root.appendingPathComponent("renamed.jsonl")
        try FileManager.default.moveItem(at: first, to: renamed)
        try await waitFor { Set(index.files().map(\.url)) == [renamed] }
        try Data("new data".utf8).write(to: renamed, options: .atomic)
        try await waitFor { index.files().first?.size == 8 }
        try FileManager.default.removeItem(at: renamed)
        try await waitFor { index.files().isEmpty }
    }
}
