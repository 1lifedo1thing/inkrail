using System.Text.Json.Nodes;
using System.Runtime.Versioning;

namespace Inkrail.Linux;

[UnsupportedOSPlatform("windows")]
internal static class PreviewProfile
{
    // The Python preview installed its program alongside the writer's data.
    // Publish only a complete copy of the profile, before the desk can create
    // its welcome letter. Directory.Move never replaces an existing profile.
    internal static void ImportIfNew(string preview, string destination)
    {
        if (Attributes(destination) != null) return;
        string preferences = Path.Combine(preview, "preferences.json");
        string library = Path.Combine(preview, "Library");
        if (Attributes(preview) is not { } root || !root.HasFlag(FileAttributes.Directory)) return;
        bool hasPreferences = Attributes(preferences) != null;
        if (!hasPreferences && Attributes(Path.Combine(library, "Letters")) == null) return;

        RejectLink(preview);
        using var previewLock = LockPreview(preview, create: true);
        if (Directory.Exists(destination)) return;
        string staging = Path.Combine(Path.GetDirectoryName(destination)!, $".inkrail-migration-{Guid.NewGuid():N}");
        Directory.CreateDirectory(staging, UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute);
        try
        {
            bool external = false;
            if (hasPreferences)
            {
                RejectLink(preferences);
                var settings = JsonNode.Parse(File.ReadAllBytes(preferences))?.AsObject()
                    ?? throw new InvalidDataException("The preview preferences could not be read.");
                string? selected = settings["libraryLocation"]?.GetValue<string>();
                if (!string.IsNullOrEmpty(selected))
                {
                    if (!Path.IsPathFullyQualified(selected))
                        throw new InvalidDataException("The preview library path must be absolute.");
                    // A library selected inside the old installation must move
                    // with the writer's data. Preserve external drive selections.
                    string relative = Path.GetRelativePath(preview, selected);
                    if (relative == ".") throw new InvalidDataException("The preview selected its installation as its library.");
                    if (relative != ".." && !relative.StartsWith("../", StringComparison.Ordinal))
                    {
                        library = Path.GetFullPath(selected);
                        if (!Directory.Exists(library)) throw new DirectoryNotFoundException(library);
                        settings.Remove("libraryLocation");
                    }
                    else external = true;
                }
                File.WriteAllText(Path.Combine(staging, "preferences.json"), settings.ToJsonString());
            }
            // An external library can be offline. A missing or inaccessible
            // default library must not produce a successful empty migration.
            if (!external || Attributes(library) != null) CopyDirectory(library, Path.Combine(staging, "Library"));
            Directory.Move(staging, destination);
        }
        finally
        {
            if (Directory.Exists(staging)) Directory.Delete(staging, recursive: true);
        }
    }

    internal static FileStream? LockPreview(string profile, bool create)
    {
        // FileShare.None on Linux takes the exclusive flock the Python
        // preview holds for its lifetime. Keep the lock inode in place.
        string path = Path.Combine(profile, ".inkrail.lock");
        if (Attributes(path) != null) RejectLink(path);
        else if (!create) return null;
        return new FileStream(path, FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.None);
    }

    private static FileAttributes? Attributes(string path)
    {
        try { return File.GetAttributes(path); }
        catch (FileNotFoundException) { return null; }
        catch (DirectoryNotFoundException) { return null; }
    }

    private static void RejectLink(string path)
    {
        if ((File.GetAttributes(path) & FileAttributes.ReparsePoint) != 0)
            throw new IOException($"The preview contains a symbolic link at {path}.");
    }

    private static void CopyDirectory(string source, string destination)
    {
        RejectLink(source);
        Directory.CreateDirectory(destination);
        foreach (var entry in new DirectoryInfo(source).EnumerateFileSystemInfos())
        {
            RejectLink(entry.FullName);
            string target = Path.Combine(destination, entry.Name);
            if (entry is DirectoryInfo) CopyDirectory(entry.FullName, target);
            else File.Copy(entry.FullName, target);
        }
    }
}
