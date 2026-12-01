using System.Runtime.Versioning;

[assembly: SupportedOSPlatform("linux")]

namespace Inkrail.Linux;

internal static class Program
{
    private static int Main(string[] args)
    {
        try
        {
            string? dataHome = Environment.GetEnvironmentVariable("XDG_DATA_HOME");
            if (string.IsNullOrEmpty(dataHome) || !Path.IsPathFullyQualified(dataHome))
                dataHome = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".local", "share");
            string defaultProfile = Path.Combine(dataHome, "Inkrail");
            string? profileOverride = null;
            bool previewOption = false;
            bool smoke = false;
            for (int i = 0; i < args.Length; i++)
            {
                switch (args[i])
                {
                    case "--profile" or "--data" or "-data" when i + 1 < args.Length:
                        previewOption = args[i] == "--profile";
                        profileOverride = Path.GetFullPath(args[++i]);
                        break;
                    case "--smoke":
                        smoke = true;
                        break;
                    default:
                        throw new ArgumentException($"Unknown or incomplete option: {args[i]}");
                }
            }

            string profile = profileOverride ?? defaultProfile;
            if (smoke && (profileOverride == null || Path.GetRelativePath(defaultProfile, profile) == "."))
                throw new ArgumentException("Run the smoke test with --data and an empty, separate profile directory.");
            if (profileOverride == null)
            {
                string preview = Path.Combine(dataHome, "inkrail");
                try { PreviewProfile.ImportIfNew(preview, profile); }
                catch (Exception error)
                {
                    string message = $"Inkrail could not copy the preview profile at {preview}. Close the preview and try again.\n\n{error.Message}";
                    Console.Error.WriteLine(message);
                    GtkHost.StartupError(message);
                    return 1;
                }
            }
            Directory.CreateDirectory(profile, UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute);
            using var previewInstance = PreviewProfile.LockPreview(profile, create: previewOption);

            // Lock the inode inside the profile so aliases and symlinked paths share a lock.
            // Keeping the file in place on exit prevents racing a new instance on a second inode.
            string lockPath = Path.Combine(profile, ".desk.lock");
            using var instance = new FileStream(lockPath, FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.ReadWrite);
            try { instance.Lock(0, 1); }
            catch (IOException)
            {
                Console.Error.WriteLine($"Could not lock {profile}. Check whether Inkrail is already open for this profile.");
                return 1;
            }

            string ui = Path.Combine(AppContext.BaseDirectory, "ui");
            if (!File.Exists(Path.Combine(ui, "index.html")))
                throw new FileNotFoundException("Keep the Inkrail executable and its ui folder together.");
            string? smokeDir = null, smokeScript = null;
            if (smoke)
            {
                if (Directory.EnumerateFileSystemEntries(profile).Any(path => path != lockPath && path != previewInstance?.Name))
                    throw new IOException("The smoke test requires a fresh, empty profile.");
                smokeScript = File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "linux-smoke.js"));
                smokeDir = Path.Combine(profile, "smoke");
                Directory.CreateDirectory(Path.Combine(smokeDir, "library"));
                File.WriteAllText(Path.Combine(smokeDir, "import.md"), "# Inkrail smoke\n\nImported on Linux.\n");
            }

            return new Desk(profile, smokeScript).Run(ui, smokeDir);
        }
        catch (DllNotFoundException error)
        {
            Console.Error.WriteLine("Inkrail needs GTK 3, WebKitGTK 4.1, and libinkrail-gtk.so beside the executable.\n" + error.Message);
        }
        catch (Exception error) { Console.Error.WriteLine("Inkrail: " + error.Message); }
        return 1;
    }
}
