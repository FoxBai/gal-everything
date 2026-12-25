using System.Windows;
using System.Threading;

namespace GalEverything;

internal static partial class Program
{
    [STAThread]
    public static int Main(string[] args)
    {
        bool check=args.Length==3 && args[0]=="--self-test";
        try
        {
            if(check)
            {
                Paths.Root = Directory.CreateTempSubdirectory("Gal-星见学园-").FullName;
                try
                {
                    Smoke.Run(args[1],args[2]);
                    File.WriteAllText(Path.Combine(args[1],"result.txt"),"PASS • "+Smoke.Summary);
                }
                finally { Directory.Delete(Paths.Root,true); }
            }
            else
            {
                using var single = new Mutex(true,@"Local\GalEverything.Player",out bool first);
                if (!first) { MessageBox.Show("请切换到已打开的 Gal Everything 窗口。"); return 0; }
                Directory.CreateDirectory(Paths.Root);
                Start(args.FirstOrDefault());
            }
            return 0;
        }
        catch(Exception e)
        {
            if (check) File.WriteAllText(Path.Combine(args[1],"result.txt"),e.ToString());
            else MessageBox.Show(e.Message,"Gal Everything",MessageBoxButton.OK,MessageBoxImage.Warning);
            return 1;
        }
    }
    static partial void Start(string? file);
}

internal static partial class Smoke
{
    internal static string Summary = "";
    static void Require(bool condition, string name)
    {
        if(!condition) throw new InvalidOperationException(name);
        Summary+=name+" / ";
    }
    internal static void Run(string output,string fixture)
    {
        Require(Engine.Cast.Count(c=>c.romanceable)==6,"six partners");
        var entry=Entry.Create(null,"","chinatsu",0,6,"悠真",null,CancellationToken.None).GetAwaiter().GetResult();
        string game=File.ReadAllText(entry.Game);
        using var session = new Session(game);
        var frame=session.Current();
        var start=session.Snapshot();
        var progress = new ProgressWriter();
        bool choice=false,quiz=false;
        for(int i=0;i<360 && !frame.finished;i++)
        {
            choice |= frame.prompt.kind=="choice";
            quiz |= frame.prompt.kind=="quiz";
            frame=session.Advance(frame.Interactive ? 0 : null);
            progress.Put(entry.Auto,session.Snapshot());
        }
        progress.Flush();
        Require(choice && quiz && frame.finished && session.Notes().Count>0,"offline route with questions and notes");
        Require(!session.Restore(start).finished && session.Restore(File.ReadAllText(entry.Auto)).finished,"restore");
        string lesson=Path.Combine(Paths.Root,"数学 笔记.md");
        File.WriteAllText(lesson,"# 三角函数\n\n正弦是直角三角形中对边与斜边的比值。");
        var text=Materials.Read(lesson,Paths.Root,0,CancellationToken.None).GetAwaiter().GetResult();
        Require(text.Title.StartsWith("三角函数") && text.Pages.Count==1,"Markdown and title");
        string pdfProbe=Directory.CreateDirectory(Path.Combine(Paths.Root,".pdf-probe")).FullName;
        try
        {
            var pdfMaterial=Materials.Read(fixture,pdfProbe,0,CancellationToken.None).GetAwaiter().GetResult();
            Require(pdfMaterial.Pages.Count==3 && pdfMaterial.Pages[0].lines.Any(l=>l.font_scale is > 0) &&
                pdfMaterial.Pages[1].lines.Count==0 && pdfMaterial.Pages[2].lines.Any(l=>l.font_scale is > 0),"PDF line font scales");
            Require(PdfOcr.NormalizeLine("第 一 章 极 限")=="第一章极限" &&
                PdfOcr.NormalizeLine("First source page")=="First source page","OCR line normalization");
            if(PdfOcr.IsAvailable)
            {
                var ocr=PdfOcr.RecognizePageAsync(fixture,1,CancellationToken.None).GetAwaiter().GetResult();
                Require(ocr!=null && ocr.Value.Text.Contains("First",StringComparison.OrdinalIgnoreCase),"Windows native OCR");
            }
        }
        finally { Directory.Delete(pdfProbe,true); }
        var second=Entry.Create(fixture,"分页讲义","mio",0,4,"悠真",null,CancellationToken.None).GetAwaiter().GetResult();
        using var json=JsonDocument.Parse(File.ReadAllText(second.Game));
        Require(File.Exists(second.Pdf) && json.RootElement.GetProperty("total_pages").GetInt32()==3,"PDF archive with blank middle page");
        using(var pdfSession=new Session(File.ReadAllText(second.Game)))
        {
            var current=pdfSession.Current();
            var sourcePages=new HashSet<int>();
            for(int i=0;i<200 && !current.finished;i++)
            {
                if(current.source_cue!=null)sourcePages.Add(current.source_cue.page);
                current=pdfSession.Advance(current.Interactive?0:null);
            }
            Require(sourcePages.Contains(1) && sourcePages.Contains(3),"PDF source cue numbering");
        }
        var shelf=Entry.Load(out int bad);
        Require(shelf.Count==2 && bad==0 && shelf[0].Actor=="mio","shelf");
        string target=Path.Combine(Paths.Root,"双引擎导出");
        Engine.Export(game,target,"harmony",null);
        Require(File.Exists(Path.Combine(target,"webgal/scene/start.txt")) &&
            File.Exists(Path.Combine(target,"renpy/game/script.rpy")),"both exports");
        Screens(output,entry,second);
    }
    static partial void Screens(string output,Entry entry,Entry pdf);
}
