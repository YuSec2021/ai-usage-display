using System.Diagnostics;
using AIUsage.Core;
using Xunit;

namespace AIUsage.Core.Tests;

public sealed class RefreshPerformanceTests : IDisposable
{
    private readonly string root = Path.Combine(Path.GetTempPath(), "ai-usage-performance-" + Guid.NewGuid().ToString("N"));
    public RefreshPerformanceTests() => Directory.CreateDirectory(root);
    public void Dispose() => Directory.Delete(root, true);

    [Fact] public void IndexOnlyTouchesInvalidatedFilesAndRecoversMissingDirectories()
    {
        var sessions = Path.Combine(root, "sessions");
        var index = new LogFileIndex([sessions], _ => true) { UsesFileEvents = true };
        Assert.Empty(index.Read());
        Directory.CreateDirectory(sessions);
        var file = Path.Combine(sessions, "a.jsonl");
        File.WriteAllText(file, "a"); index.Invalidate(sessions);
        Assert.Single(index.Read());
        var scans = index.ScanCount;
        for (var i = 0; i < 20; i++) Assert.Single(index.Read());
        File.AppendAllText(file, "bc"); index.Invalidate(file);
        Assert.Equal(3, index.Read().Single().Length);
        Assert.Equal(scans, index.ScanCount);
        var renamed = Path.Combine(sessions, "b.jsonl");
        File.Move(file, renamed); index.Invalidate(file); index.Invalidate(renamed);
        Assert.Equal(renamed, index.Read().Single().FullName);
        File.Delete(renamed); index.Invalidate(renamed);
        Assert.Empty(index.Read());
        index.Invalidate(null); Assert.Empty(index.Read());
        Assert.True(index.ScanCount > scans);
    }

    [Fact] public async Task ClaudeSnapshotUpdateDoesNotEnumerateTranscripts()
    {
        var projects = Path.Combine(root, "projects"); Directory.CreateDirectory(projects);
        var snapshot = Path.Combine(root, "claude-snapshot.json");
        File.WriteAllText(snapshot, "{\"rate_limits\":{\"five_hour\":{\"used_percentage\":10}}}");
        var provider = new LogUsageProvider(ProviderId.Claude, root, snapshot);
        provider.FileIndex.UsesFileEvents = true;
        await provider.LoadAsync(default);
        var scans = provider.FileIndex.ScanCount;
        File.WriteAllText(snapshot, "{\"rate_limits\":{\"five_hour\":{\"used_percentage\":20}}}");
        provider.FileIndex.Invalidate(snapshot);
        var result = await provider.LoadAsync(default);
        Assert.Equal(20, result.Snapshot.Windows.Single().Used);
        Assert.Equal(scans, provider.FileIndex.ScanCount);
    }

    [Fact] public async Task CodexConcurrentQueriesShareProcessCacheAndObservationTime()
    {
        var script = Path.Combine(root, OperatingSystem.IsWindows() ? "codex.cmd" : "codex.sh");
        var response = "{\"id\":1,\"result\":{\"rateLimits\":{\"primary\":{\"usedPercent\":17,\"windowDurationMins\":300}}}}";
        File.WriteAllText(script, OperatingSystem.IsWindows()
            ? "@echo off\r\nset /p a=\r\necho {\"id\":0,\"result\":{}}\r\nset /p a=\r\nset /p a=\r\necho " + response + "\r\n"
            : "read a\nprintf '%s\\n' '{\"id\":0,\"result\":{}}'\nread a\nread a\nprintf '%s\\n' '" + response + "'\n");
        var calls = 0; double uptime = 1000;
        ProcessStartInfo Command()
        {
            Interlocked.Increment(ref calls);
            if (OperatingSystem.IsWindows()) return new("cmd.exe", $"/d /s /c \"\"{script}\"\"");
            var info = new ProcessStartInfo("/bin/sh"); info.ArgumentList.Add(script); return info;
        }
        var client = new CodexClient(Command, uptime: () => uptime);
        var values = await Task.WhenAll(Enumerable.Range(0, 8).Select(_ => client.ReadAsync(default)));
        Assert.All(values, value => Assert.Equal(17, value!.Single().Used));
        var observed = client.ObservedAt;
        Assert.NotNull(observed);
        await client.ReadAsync(default);
        Assert.Equal(observed, client.ObservedAt); Assert.Equal(1, calls);
        uptime += 61; await client.ReadAsync(default); Assert.Equal(2, calls);
    }

    [Fact] public async Task MissingCodexUsesIncreasingBackoff()
    {
        var calls = 0; double uptime = 1000;
        var client = new CodexClient(() => { Interlocked.Increment(ref calls); return null; }, uptime: () => uptime);
        await client.ReadAsync(default); await client.ReadAsync(default); Assert.Equal(1, calls);
        uptime += 31; await client.ReadAsync(default); Assert.Equal(2, calls);
        uptime += 31; await client.ReadAsync(default); Assert.Equal(2, calls);
        using var cancelled = new CancellationTokenSource(); cancelled.Cancel();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => client.ReadAsync(cancelled.Token));
    }

    [Fact] public async Task IdenticalBackgroundResultsDoNotPublishAndRequestsTargetOneProvider()
    {
        var codex = new FixedProvider(ProviderId.Codex);
        var claude = new FixedProvider(ProviderId.Claude);
        using var monitor = new UsageMonitor([codex, claude]);
        await monitor.RefreshAsync(background: true);
        var changes = 0; var refresh = monitor.LastRefresh;
        monitor.Changed += () => changes++;
        await monitor.RefreshAsync([ProviderId.Claude], background: true);
        Assert.Equal(0, changes); Assert.Equal(refresh, monitor.LastRefresh);
        Assert.Equal(1, codex.Calls); Assert.Equal(2, claude.Calls);
    }

    private sealed class FixedProvider(ProviderId id) : IUsageProvider
    {
        public ProviderId Id => id;
        public int Calls;
        public Task<ProviderResult> LoadAsync(CancellationToken cancellationToken)
        {
            Calls++;
            return Task.FromResult(new ProviderResult(new UsageSnapshot(Id, [new QuotaWindow(300, 42, null)],
                DateTimeOffset.UnixEpoch, SourceState.Ready, "fixture"), []));
        }
    }
}
