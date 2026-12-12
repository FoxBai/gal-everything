using System.Diagnostics;
using GalEverything;

string folder=args[0];
foreach(string file in Directory.GetFiles(folder).Order().ToArray())
{
    if(Path.GetExtension(file) is not (".txt" or ".pdf"))continue;
    string name=Path.GetFileNameWithoutExtension(file);
    string work=Directory.CreateDirectory(Path.Combine(folder,name+"-input")).FullName;
    var timer=Stopwatch.StartNew();
    var material=await Materials.Read(file,work,0,default);
    long extract_ms=timer.ElapsedMilliseconds;
    timer.Restart();
    var game=Engine.Generate(new{title=material.Title,source_name=material.Source,player_name="悠真",heroine="chinatsu",
        style="daily",max_chapters=10,pages=material.Pages});
    long generate_ms=timer.ElapsedMilliseconds;
    using var runtime=new Session(game);
    var frame=runtime.Current();
    int steps=0;
    while(!frame.finished && steps<200)
    {
        frame=runtime.Advance(frame.Interactive?0:null);steps++;
    }
    if(runtime.Restore(runtime.Snapshot()).progress_ratio!=frame.progress_ratio)throw new InvalidDataException(name);
    var report=new {chars=material.Pages.Sum(p=>p.text.EnumerateRunes().Count()),steps,frame.finished,extract_ms,generate_ms};
    File.WriteAllText(Path.Combine(folder,name+".stats"),JsonSerializer.Serialize(report));
    File.WriteAllText(Path.Combine(folder,name+".game"),game);
    Console.WriteLine($"TRIAL {name} {report}");
}
