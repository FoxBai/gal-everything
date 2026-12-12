using System.Windows.Threading;

namespace GalEverything;

// The packaged executable uses a disposable player library for this native test.
internal static partial class Smoke
{
    static partial void Screens(string output,Entry entry,Entry pdf)
    {
        var app=Program.Application();
        var player=new Player(true){ShowInTaskbar=false,ShowActivated=false};
        Exception? error=null;
        // Use the same dispatcher, synchronization context and shutdown sequence as a real launch.
        app.Dispatcher.InvokeAsync(()=>{
            try { RunTour(player,output,entry,pdf); }
            catch(Exception ex){error=ex;}
            finally { player.Close(); }
        },DispatcherPriority.ApplicationIdle);
        app.Run(player);
        if(error!=null)throw new InvalidOperationException("Windows UI test failed",error);
        Summary+="WPF scenes, player controls and original PDF";
    }
    static void RunTour(Player player,string output,Entry entry,Entry pdf)
    {
        player.Capture(output,"01-title");
        player.Shelf();player.Capture(output,"02-shelf");
        player.Import("C:\\资料\\高等数学.pdf");player.Capture(output,"03-import");
        player.Settings();player.Capture(output,"04-settings");
        player.Open(entry,false);
        player.CheckKeys();
        player.SaveSlot(1);player.RunRoute(output);
        player.Journal(0);player.Capture(output,"09-notes");
        player.Journal(1);player.Capture(output,"10-wrong");
        player.Journal(2);player.Capture(output,"11-cast");
        player.Journal(3);player.Capture(output,"12-gallery");
        player.Slots(true);player.Capture(output,"13-save");
        player.LoadSlot(1);player.CheckRestart();
        player.Home();player.Open(pdf,false);player.RunPdf(output);
        player.Home();player.Capture(output,"15-recent");

    }
}

internal sealed partial class Player
{
    internal void Capture(string folder,string name)
    {
        UpdateLayout();
        scene.UpdateLayout();
        if(scene.ActualWidth!=W || scene.ActualHeight!=H)throw new InvalidOperationException("Unexpected window bounds");
        var target=new RenderTargetBitmap(W,H,96,96,PixelFormats.Pbgra32);
        var drawing=new DrawingVisual();
        using(var dc=drawing.RenderOpen())dc.DrawRectangle(new VisualBrush(scene),null,new Rect(0,0,W,H));
        target.Render(drawing);
        var encoder=new PngBitmapEncoder();
        encoder.Frames.Add(BitmapFrame.Create(target));
        using var stream=File.Create(Path.Combine(folder,name+".png"));
        encoder.Save(stream);
        if(stream.Length<9000)throw new InvalidOperationException("Empty render "+name);
    }
    void Press(Key key)
    {
        var args=new KeyEventArgs(Keyboard.PrimaryDevice,PresentationSource.FromVisual(this),Environment.TickCount,key)
            {RoutedEvent=Keyboard.PreviewKeyDownEvent};
        RaiseEvent(args);
        if(!args.Handled)throw new InvalidOperationException("Unhandled key "+key);
    }
    internal void CheckKeys()
    {
        double opening=frame!.progress_ratio;
        Press(Key.F5);
        Press(Key.H);
        if(!hidden)throw new InvalidOperationException("Hidden interface");
        Press(Key.H);
        Press(Key.Space);
        if(frame.progress_ratio==opening)throw new InvalidOperationException("Keyboard advance");
        Press(Key.F9);
        if(frame.progress_ratio!=opening)throw new InvalidOperationException("Quick restore");
        Press(Key.J);
        if(screen=="stage")throw new InvalidOperationException("Open journal");
        Press(Key.Escape);
        if(screen!="stage")throw new InvalidOperationException("Return from journal");
    }
    internal void CheckRestart()
    {
        if(frame!.finished)throw new InvalidOperationException("Manual slot failed to restore");
    }
    internal void RunRoute(string output)
    {
        var shots=new HashSet<string>();
        for(int i=0;i<360;i++)
        {
            var f=frame!;
            var kind=f.prompt.kind;
            string? file=kind switch{
                "say" when f.chars.Length>=2=>"05-dialogue","choice"=>"06-choice",
                "quiz"=>"07-quiz","ending"=>"08-ending",_=>null};
            if(file!=null && shots.Add(file))Capture(output,file);
            if(f.finished)break;
            if(f.Interactive)Press(Key.D1);else Press(Key.Space);
        }
        if(library.SelectMany(e=>e.Endings).Count()!=1)throw new InvalidOperationException("Ending gallery did not update");
        if(shots.Count!=4 || !frame!.finished)throw new InvalidOperationException("Incomplete visual route: "+string.Join(",",shots));
    }
    internal void RunPdf(string output)
    {
        for(int i=0;i<200 && !frame!.finished;i++)
        {
            if(frame.prompt.kind=="say" && frame.source_cue!=null)
            {
                WaitForPage();Capture(output,"14-source");
                Reader(frame.Page);WaitForPage();Capture(output,"16-reader");
                void Click(string label)
                {
                    var b=scene.Children.OfType<Button>().Single(b=>Equals(b.Content,label));
                    if(!b.IsEnabled)throw new InvalidOperationException(label+" disabled");
                    b.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));WaitForPage();UpdateLayout();
                }
                Click("下一页");Click("上一页");Click("放大");Click("保存当前取景");
                if(entry!.Crops.Count!=1)throw new InvalidOperationException("Cannot save PDF crop");
                Stage();WaitForPage();
                return;
            }
            if(frame.Interactive)Choose(0);else Continue();
        }
        throw new InvalidOperationException("No PDF source cue");
    }
    void WaitForPage()
    {
        var task=PreviewTask??throw new InvalidOperationException("Missing preview");
        if(!task.IsCompleted)
        {
            var pump=new DispatcherFrame();
            task.GetAwaiter().OnCompleted(()=>pump.Continue=false);
            Dispatcher.PushFrame(pump);
        }
        task.GetAwaiter().GetResult();
    }
}
