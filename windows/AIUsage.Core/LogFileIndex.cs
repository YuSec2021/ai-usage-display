namespace AIUsage.Core;

/// The UI watcher invalidates paths; a standalone provider can still request an explicit scan.
public sealed class LogFileIndex(string[] roots, Func<string, bool> accepts)
{
    private readonly object gate = new();
    private readonly Dictionary<string, FileInfo> files = new(StringComparer.OrdinalIgnoreCase);
    private readonly HashSet<string> dirty = new(StringComparer.OrdinalIgnoreCase);
    private bool rescan = true;
    public int ScanCount { get; private set; }
    public bool UsesFileEvents { get; set; }

    public void Invalidate(string? path)
    {
        lock (gate)
        {
            if (path is null || dirty.Count >= 4096) { rescan = true; dirty.Clear(); }
            else dirty.Add(Path.GetFullPath(path));
        }
    }

    public FileInfo[] Read()
    {
        lock (gate)
        {
            if (!UsesFileEvents || rescan)
            {
                files.Clear();
                foreach (var root in roots) Scan(root);
                rescan = false;
            }
            else foreach (var path in dirty)
            {
                foreach (var root in roots)
                {
                    if (IsWithin(root, path)) { Remove(root); Scan(root); }
                    else if (IsWithin(path, root))
                    {
                        Remove(path);
                        if (Directory.Exists(path)) Scan(path);
                        else if (accepts(path) && File.Exists(path)) files[path] = new FileInfo(path);
                    }
                }
            }
            dirty.Clear();
            return files.Values.ToArray();
        }
    }

    private static bool IsWithin(string path, string parent) => path.Equals(parent, StringComparison.OrdinalIgnoreCase) ||
        path.StartsWith(parent.TrimEnd(Path.DirectorySeparatorChar) + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase);
    private void Remove(string path)
    {
        foreach (var old in files.Keys.Where(old => IsWithin(old, path)).ToArray()) files.Remove(old);
    }
    private void Scan(string root)
    {
        ScanCount++;
        if (!Directory.Exists(root)) return;
        var options = new EnumerationOptions { RecurseSubdirectories = true, IgnoreInaccessible = true, AttributesToSkip = FileAttributes.ReparsePoint };
        foreach (var path in Directory.EnumerateFiles(root, "*.jsonl", options).Where(accepts))
        {
            var file = new FileInfo(path);
            // Snapshot metadata now; later calls only touch dirty paths.
            _ = file.LastWriteTimeUtc;
            files[path] = file;
        }
    }
}
