using System.Threading;

namespace GalEverything;

internal static class Paths
{
    internal static string Pack => Path.Combine(AppContext.BaseDirectory,"pack_default");
    internal static string Root { get; set; } = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"GalEverything");
    internal static string Asset(string relative)
    {
        string path = Path.GetFullPath(Path.Combine(Pack,relative));
        if(!path.StartsWith(Pack+Path.DirectorySeparatorChar,StringComparison.OrdinalIgnoreCase))
            throw new InvalidDataException("无效素材路径。");
        return path;
    }

    internal static void AtomicWrite(string file, string text)
    {
        string tmp = file+"."+Guid.NewGuid().ToString("N")+".tmp";
        try
        {
            File.WriteAllText(tmp,text);
            File.Move(tmp,file,true);
        }
        finally { if(File.Exists(tmp)) File.Delete(tmp); }
    }
    internal static T Read<T>(string file) where T:new() => File.Exists(file)
        ? JsonSerializer.Deserialize<T>(File.ReadAllText(file)) ?? throw new InvalidDataException(file) : new T();
    internal static void Write<T>(string file,T data) => AtomicWrite(file, JsonSerializer.Serialize(data));
}

internal sealed class Preferences
{
    public string Name { get; set; } = "悠真";
    public double Volume { get; set; } = 0.32;
    public bool Sounds { get; set; } = true;
    public int Speed { get; set; } = 45;
    public double Delay { get; set; } = 2.5;
    public string Font { get; set; } = "harmony";
    public string? FontFile { get; set; }
    public string Address { get; set; } = "https://api.openai.com/v1";
    public string Model { get; set; } = "";
    internal static string FileName => Path.Combine(Paths.Root,"settings.json");
    internal void Save() => Paths.Write(FileName,this);
}

internal sealed class Entry
{
    public string Title { get; set; } = "";
    public string Source { get; set; } = "";
    public string Actor { get; set; } = "";
    public int Style { get; set; }
    public DateTime Opened { get; set; }
    public HashSet<string> Endings { get; set; } = new();
    public Dictionary<string,PageCrop> Crops { get; set; } = new();
    public HashSet<string> Mastered { get; set; } = new();
    internal string Folder { get; private set; } = "";
    internal string Pdf => Path.Combine(Folder,"source.pdf");
    internal string Game => Path.Combine(Folder,"game.json");
    internal string Auto => Path.Combine(Folder,"progress.json");
    internal string Slot(int i) => Path.Combine(Folder,$"slot-{i}.json");
    internal void Save() => Paths.Write(Path.Combine(Folder,"entry.json"),this);
    internal static List<Entry> Load(out int unreadable)
    {
        unreadable = 0;
        List<Entry> entries = new();
        foreach(var dir in Directory.EnumerateDirectories(Paths.Root))
        {
            if (!Guid.TryParseExact(Path.GetFileName(dir),"N",out _)) continue;
            try
            {
                string file=Path.Combine(dir,"entry.json");
                if (!File.Exists(file) || !File.Exists(Path.Combine(dir,"game.json"))) {unreadable++; continue;}
                var entry = Paths.Read<Entry>(file);
                if (string.IsNullOrEmpty(entry.Title) || entry.Style is <0 or >3 ||
                    entry.Endings==null || entry.Mastered==null || entry.Crops==null) {unreadable++; continue;}
                entry.Folder=dir;
                entries.Add(entry);
            }
            catch(Exception e) when (e is JsonException or IOException or UnauthorizedAccessException) { unreadable++; }
        }
        return entries.OrderByDescending(e=>e.Opened).ToList();
    }

    internal static async Task<Entry> Create(string? file, string title, string actor, int style,
        int chapters, string name, Cloud? cloud, CancellationToken token, Action<string>? progress = null)
    {
        string id=Guid.NewGuid().ToString("N");
        string work=Directory.CreateDirectory(Path.Combine(Paths.Root,".import-"+id)).FullName;
        try
        {
            var source=file==null ? Materials.Demo : await Materials.Read(file,work,style,token,progress??cloud?.Progress);
            token.ThrowIfCancellationRequested();
            if (string.IsNullOrWhiteSpace(title)) title=source.Title;
            string game=Engine.Generate(new {title,source_name=source.Source,heroine=actor,player_name=name,
                style=Materials.Styles[style], max_chapters=chapters, pages=source.Pages});
            if (cloud!=null) game=await Materials.Rewrite(game,cloud,token);
            token.ThrowIfCancellationRequested();
            var entry=new Entry{Title=title,Source=source.Source,Actor=actor,Style=style,Folder=work,Opened=DateTime.UtcNow};
            File.WriteAllText(entry.Game,game);
            if (source.Pdf!=null && !source.Pdf.Equals(entry.Pdf,StringComparison.OrdinalIgnoreCase))
                File.Move(source.Pdf,entry.Pdf);
            string profile=Path.Combine(work,"profile");
            if(Directory.Exists(profile)) Directory.Delete(profile,true);
            entry.Save();
            string destination=Path.Combine(Paths.Root,id);
            Directory.Move(work,destination);
            entry.Folder=destination;
            return entry;
        }
        finally { if(Directory.Exists(work)) Directory.Delete(work,true); }
    }
}

internal record Save(string Chapter, string Preview, DateTime Time, string Snapshot);

// Keep only the newest pending frame. Draining before opening a different game or exiting
// prevents a delayed autosave from overwriting a restart or recreating a removed work.
internal sealed class ProgressWriter
{
    readonly object gate = new();
    (string File,string Text)? pending;
    Task? worker;
    Exception? error;
    internal void Put(string file, string snapshot)
    {
        lock(gate)
        {
            pending=(file,snapshot);
            worker ??= Task.Run(Drain);
        }
    }
    void Drain()
    {
        while(true)
        {
            (string File,string Text) job;
            lock(gate)
            {
                if (pending==null) {worker=null;return;}
                job=pending.Value;
                pending=null;
            }
            try { Paths.AtomicWrite(job.File,job.Text); }
            catch(Exception e) { lock(gate) error=e; }
        }
    }
    internal void Flush()
    {
        Task? running;
        lock(gate) running=worker;
        running?.GetAwaiter().GetResult();
        lock(gate)
        {
            if(error!=null)
            {
                Exception e=error;
                error=null;
                throw new IOException("自动存档写入失败。"+e.Message,e);
            }
        }
    }
}
