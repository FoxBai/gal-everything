using System.Diagnostics;
using System.Net.Http;
using GalEverything;

string folder=args[0];
int failures=0;
using var client=new HttpClient(new HttpClientHandler{AllowAutoRedirect=false});
var profile=new Cloud(Environment.GetEnvironmentVariable("GAL_STUDY_API")!,
    Environment.GetEnvironmentVariable("GAL_STUDY_MODEL")!,"");
string? api_mode=Environment.GetEnvironmentVariable("GAL_STUDY_MODE");
foreach(string file in Directory.GetFiles(folder).Order().ToArray())
{
    if(Path.GetExtension(file) is not (".txt" or ".pdf"))continue;
    string name=Path.GetFileNameWithoutExtension(file);
    try {
    string work=Directory.CreateDirectory(Path.Combine(folder,name+"-input")).FullName;
    var timer=Stopwatch.StartNew();
    var material=await Materials.Read(file,work,0,default);
    long extract_ms=timer.ElapsedMilliseconds;
    timer.Restart();
    var game=Engine.Generate(new{title=material.Title,source_name=material.Source,player_name="悠真",heroine="chinatsu",
        style="daily",max_chapters=10,pages=material.Pages});
    long generate_ms=timer.ElapsedMilliseconds;
    var jobs=Engine.Decode<RewriteJob[]>(Engine.gal_build_rewrite_jobs_json(game));
    var job=jobs.FirstOrDefault(j=>j.chapter_index>0)??jobs.First();
    timer.Restart();
    var reply=await Materials.ApiReply(client,profile,job,default) ?? throw new InvalidDataException("Empty API response");
    var updated=Engine.Take(Engine.gal_apply_rewrite_json(game,job.chapter_index,reply));
    long api_ms=timer.ElapsedMilliseconds;
    File.WriteAllText(Path.Combine(folder,name+".updated"),updated);
    using var runtime=new Session(updated);
    var frame=runtime.Current();
    int steps=0;
    while(!frame.finished && steps<100000)
    {
        frame=runtime.Advance(frame.Interactive?0:null);steps++;
    }
    if(runtime.Restore(runtime.Snapshot()).progress_ratio!=frame.progress_ratio)throw new InvalidDataException(name);
    var report=new {api_ms,api_mode,requested_lines=job.lines.Length,sample_chapter=job.chapter_index,
        text_pages=material.Pages.Count(p=>!string.IsNullOrWhiteSpace(p.text)),chars=material.Pages.Sum(p=>p.text.EnumerateRunes().Count()),steps,frame.finished,extract_ms,generate_ms};
    File.WriteAllText(Path.Combine(folder,name+".stats"),JsonSerializer.Serialize(report));
    File.WriteAllText(Path.Combine(folder,name+".game"),game);
    Console.WriteLine($"TRIAL {name} {report}");
    } catch(Exception e) { failures++;Console.WriteLine($"TRIAL {name} failed {e.Message}"); }
}
return failures;
