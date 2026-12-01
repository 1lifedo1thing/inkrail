using Inkrail.Linux;
using System.Text.Json.Nodes;

if (!OperatingSystem.IsLinux() && !OperatingSystem.IsMacOS()) return;
var root = Directory.CreateTempSubdirectory("inkrail-preview-");
try
{
    // Use distinct names so the same checks work on case-insensitive Macs.
    string preview = root.CreateSubdirectory("preview").FullName;
    string destination = Path.Combine(root.FullName, "current");
    File.WriteAllText(Path.Combine(preview, "app.py"), "preview program");
    PreviewProfile.ImportIfNew(preview, destination);
    Check(!Directory.Exists(destination), "An installation without a profile triggered migration.");

    string library = Path.Combine(preview, "Library");
    string letters = Directory.CreateDirectory(Path.Combine(library, "Letters")).FullName;
    File.WriteAllText(Path.Combine(letters, "letter.json"), "saved letter");
    File.WriteAllText(Path.Combine(letters, "letter.json.bak"), "previous revision");
    Directory.CreateDirectory(Path.Combine(library, "Recently Deleted"));
    string recovery = Directory.CreateDirectory(Path.Combine(library, "Recovery")).FullName;
    File.WriteAllText(Path.Combine(recovery, "recovered"), "draft");
    string preferences = Path.Combine(preview, "preferences.json");
    File.WriteAllText(preferences, new JsonObject { ["libraryLocation"] = library, ["selectedID"] = "letter" }.ToJsonString());
    // Exercise this as a regular desktop user. Root can traverse mode 000.
    var mode = File.GetUnixFileMode(preview);
    File.SetUnixFileMode(preview, UnixFileMode.None);
    try
    {
        if (!File.Exists(preferences))
        {
            bool refused = false;
            try { PreviewProfile.ImportIfNew(preview, destination); }
            catch (UnauthorizedAccessException) { refused = true; }
            Check(refused && !Directory.Exists(destination), "An inaccessible preview was mistaken for a new installation.");
        }
    }
    finally { File.SetUnixFileMode(preview, mode); }
    using (new FileStream(Path.Combine(preview, ".inkrail.lock"), FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.None))
    {
        try { PreviewProfile.ImportIfNew(preview, destination); }
        catch (IOException) { }
        Check(!Directory.Exists(destination), "A preview in use was copied.");
    }
    string link = Path.Combine(library, "linked");
    File.CreateSymbolicLink(link, preferences);
    try { PreviewProfile.ImportIfNew(preview, destination); }
    catch (IOException) { }
    Check(!Directory.Exists(destination), "A partial profile was published.");
    Check(!Directory.EnumerateDirectories(root.FullName, ".inkrail-migration-*").Any(), "A staging directory survived failure.");
    File.Delete(link);

    PreviewProfile.ImportIfNew(preview, destination);
    string copy = Path.Combine(destination, "Library", "Letters", "letter.json");
    Check(File.ReadAllText(copy) == "saved letter" && File.ReadAllText(copy + ".bak") == "previous revision", "Missing letter revision.");
    Check(File.ReadAllText(Path.Combine(destination, "Library", "Recovery", "recovered")) == "draft", "Missing recovery data.");
    Check(!File.Exists(Path.Combine(destination, "app.py")), "Program files entered the new profile.");
    var settings = JsonNode.Parse(File.ReadAllBytes(Path.Combine(destination, "preferences.json")))!.AsObject();
    Check(!settings.ContainsKey("libraryLocation") && (string?)settings["selectedID"] == "letter", "The new profile still uses the old installation.");
    File.WriteAllText(copy, "current writing");
    PreviewProfile.ImportIfNew(preview, destination);
    Check(File.ReadAllText(copy) == "current writing" && File.ReadAllText(Path.Combine(letters, "letter.json")) == "saved letter", "An existing profile was overwritten.");

    string external = Path.Combine(root.FullName, "external drive", "library");
    File.WriteAllText(preferences, new JsonObject { ["libraryLocation"] = external }.ToJsonString());
    string relocated = Path.Combine(root.FullName, "relocated");
    PreviewProfile.ImportIfNew(preview, relocated);
    settings = JsonNode.Parse(File.ReadAllBytes(Path.Combine(relocated, "preferences.json")))!.AsObject();
    Check((string?)settings["libraryLocation"] == external, "An external library selection was lost.");
    Console.WriteLine("Verified preview profile migration, rollback, external locations and repeat launches.");
}
finally { root.Delete(recursive: true); }

static void Check(bool passed, string message)
{
    if (!passed) throw new InvalidOperationException(message);
}
