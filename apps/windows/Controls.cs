using Microsoft.Win32;

namespace GalEverything;

internal sealed partial class Player
{
    void StopPlay(){automatic=fast=held=false;advanceAt=0;if(letters.Length==0)clock.Stop();}
    void StopFast(){if(held){held=false;if(fast&&screen=="stage")Fast();}}
    void Auto()
    {
        if(frame?.prompt.kind!="say")return;
        automatic=!automatic;fast=held=false;
        Render();FinishedTyping();
    }
    void Fast()
    {
        if(frame?.prompt.kind!="say")return;
        fast=!fast;automatic=false;
        Render();FinishedTyping();
    }
    void Tick()
    {
        if(screen!="stage" || hidden || busy){clock.Stop();return;}
        long now=Environment.TickCount64;
        if(letters.Length>0)
        {
            int visible=(int)((now-started)*prefs.Speed/1000);
            if(visible>=letters.Length){FinishedTyping();return;}
            if(written!=null && letters[visible]!=written.Text.Length)
            {
                written.Text=phrase[..letters[visible]];
                if(lines?.ScrollableHeight>0)lines.ScrollToEnd();
            }
        }
        else if(advanceAt!=0 && now>=advanceAt){advanceAt=0;Continue();}
        else if(advanceAt==0)clock.Stop();
    }
    void FinishedTyping()
    {
        if(written!=null)written.Text=phrase;
        letters=[];
        if(!automatic&&!fast){clock.Stop();return;}
        advanceAt=Environment.TickCount64+(fast?120:(long)(prefs.Delay*1000+Math.Min(9000,phrase.Length*37)));
        clock.Start();
    }
    internal void Continue()
    {
        if(hidden){ToggleHidden();return;}
        if(letters.Length>0){FinishedTyping();return;}
        if(frame==null||frame.Interactive||frame.finished)return;
        if(lines!=null && !fast && !automatic && lines.ScrollableHeight-lines.VerticalOffset>3)
        {lines.PageDown();return;}
        Next(null);
    }
    internal void Choose(int index)
    {
        if(frame?.Interactive!=true || index<0 || index>=frame.prompt.options!.Length)return;
        Next(index);
    }
    void Next(int? index)
    {
        var next=session!.Advance(index);
        if(prefs.Sounds && !testing && index!=null)
        {
            if(next.effect=="shake") System.Media.SystemSounds.Exclamation.Play();
            if(next.effect=="sparkle") System.Media.SystemSounds.Asterisk.Play();
        }
        frame=next;
        progress.Put(entry!.Auto,session.Snapshot());
        Remember();
        Render();
    }
    void Remember()
    {
        if(frame?.prompt.result is Ending ending && ending.kind!="reading" && entry!.Endings.Add(ending.cg_id))
            entry.Save();
    }
    void ToggleHidden(){StopPlay();hidden=!hidden;Render();if(!hidden)FinishedTyping();}
    void FullScreen()
    {
        if(full)
        {
            WindowState=WindowState.Normal;WindowStyle=WindowStyle.SingleBorderWindow;
            ResizeMode=ResizeMode.CanResize;WindowState=priorState;
        }
        else
        {
            priorState=WindowState;WindowState=WindowState.Normal;
            WindowStyle=WindowStyle.None;ResizeMode=ResizeMode.NoResize;WindowState=WindowState.Maximized;
        }
        full=!full;
    }
    void KeyDownPlayer(object sender,KeyEventArgs e)
    {
        if(busy){if(e.Key==Key.Escape)cancel?.Cancel();return;}
        if(e.Key==Key.F11){if(!e.IsRepeat)FullScreen();e.Handled=true;return;}
        if(e.Key==Key.Escape)
        {
            e.Handled=true;
            if(!e.IsRepeat)Safe(()=>{
                if(hidden)ToggleHidden();
                else if(screen!="stage" && back!=null)back();
                else if(full)FullScreen();
                else if(screen=="stage")Help();
            });
            return;
        }
        if(screen!="stage"||frame==null||e.IsRepeat)return;
        if(hidden){if(e.Key is Key.Space or Key.H or Key.Return){e.Handled=true;Safe(ToggleHidden);}return;}
        if(e.Key is Key.LeftCtrl or Key.RightCtrl)
        {
            if(!fast && frame.prompt.kind=="say"){held=true;Safe(Fast);}
            return;
        }
        if((Keyboard.Modifiers & (ModifierKeys.Alt|ModifierKeys.Control|ModifierKeys.Windows))!=0)return;
        int n=e.Key switch
        {
            >=Key.D1 and <=Key.D9 => (int)e.Key-(int)Key.D1,
            >=Key.NumPad1 and <=Key.NumPad9 => (int)e.Key-(int)Key.NumPad1,
            _=>-1
        };
        Action? action=e.Key switch
        {
            Key.Return or Key.Space or Key.Right => Continue, Key.A=>Auto,Key.Tab=>Fast,
            Key.PageUp or Key.B=>Backlog, Key.S=>()=>Slots(false), Key.L=>()=>Slots(true),
            Key.F5=>()=>SaveSlot(0),Key.F9=>()=>LoadSlot(0), Key.H=>ToggleHidden,
            Key.P=>()=>Reader(frame.Page), Key.F1 or Key.OemQuestion=>Help,
            Key.J=>()=>Journal(0),_=>null
        };
        if(n>=0)action=()=>Choose(n);
        if(action!=null){e.Handled=true;Safe(action);}
    }
    void Help()
    {
        Header("快捷键",Stage,"返回剧情");
        string[,] keys={{"Space / Enter / →","补全台词或继续"},{"1 – 9","选择剧情分支或作答"},
            {"A","切换自动播放"},{"Tab / 按住 Ctrl","切换快进 / 临时快进"},
            {"B / Page Up","打开履历"},{"H / 鼠标右键","隐藏或恢复界面"},
            {"S / L","存档 / 读档"},{"F5 / F9","快存 / 快读"},
            {"P","放大资料原件"},{"J","学习手账"},{"F11","全屏 / 窗口"},{"F1 / ?","按键说明"}};
        for(int i=0;i<12;i++)
        {
            double x=96+i/6*600,y=146+i%6*92;
            Place(Box("#F3E6DC",9),x,y,199,58);
            Place(Text(keys[i,0],17,Ink,true),x+15,y+16);
            Place(Text(keys[i,1],20,Ink),x+220,y+15);
        }
        Place(Btn("播放设置",Settings),867,731,170,56);
        Place(Btn("返回剧情",Stage,Ink,White,18),1050,731,196,56);
    }
    internal void SaveSlot(int index)
    {
        string path=entry!.Slot(index);
        if(index>0 && File.Exists(path) && !Confirm($"覆盖 {index} 号存档？"))return;
        var p=frame!.prompt;
        Paths.Write(path,new Save(frame.chapter_title,p.text??p.title??p.question??p.prompt??"结局",
            DateTime.Now,session!.Snapshot()));
        if(screen!="stage")Stage();
        Notify(index==0?"已快速存档":$"已保存到 {index} 号存档");
    }
    internal void LoadSlot(int index)
    {
        StopPlay();
        string path=entry!.Slot(index);
        if(!File.Exists(path)){Notify("还没有快速存档，按 F5 保存。");return;}
        var save=JsonSerializer.Deserialize<Save>(File.ReadAllText(path))??throw new InvalidDataException("存档无法读取。");
        frame=session!.Restore(save.Snapshot);Remember();
        progress.Put(entry.Auto,session.Snapshot());Stage();Notify("已读取存档");
    }
    internal void Slots(bool load)
    {
        Header(load?"读取存档":"保存进度",Stage,"返回剧情");
        for(int i=0;i<8;i++)
        {
            int index=i;
            string path=entry!.Slot(i);
            Save? info=null;
            try{if(File.Exists(path))info=JsonSerializer.Deserialize<Save>(File.ReadAllText(path));}
            catch(JsonException){}
            string slot=i==0?"快存  F5 / F9":$"存档   {i:00}";
            var b=Btn(slot,()=>{if(load)LoadSlot(index);else SaveSlot(index);});
            b.IsEnabled=load?info!=null:i>0;
            var col=new StackPanel{Width=490};
            col.Children.Add(Text(slot+"      "+info?.Time.ToString("yyyy-MM-dd   HH:mm"),16,Rose,true));
            col.Children.Add(Pad(Single(info?.Chapter??(File.Exists(path)?"存档损坏":"空槽位"),21,Ink,true),0,10));
            col.Children.Add(Pad(Single(info?.Preview??"",16,Muted),0,6));
            b.Content=col;
            Place(b,92+(i%2)*600,117+i/2*169,572,147);
        }
    }
    void Backlog()
    {
        Header("对话履历",Stage,"返回剧情");
        var list=new StackPanel();
        Place(Scroll(list),142,114,1086,670);
        foreach(var line in session!.Backlog().AsEnumerable().Reverse())
        {
            list.Children.Add(Text(string.IsNullOrWhiteSpace(line.speaker_name)?"旁白":line.speaker_name,16,Rose,true));
            list.Children.Add(Pad(Text(line.text,20),0,6,25,25));
        }
        if(list.Children.Count==0)list.Children.Add(Text("还没有对白。"));
    }
    async void Export()
    {
        try
        {
            StopPlay();
            if(prefs.Font=="imported" && !Confirm("导出会复制你导入的字体。确认拥有该字体的分发许可并继续？"))return;
            var dialog=new OpenFolderDialog{Title="选择导出位置，将在这里新建作品目录"};
            if(dialog.ShowDialog(this)!=true)return;
            string name="GalEverything-"+DateTime.Now.ToString("yyyyMMdd-HHmmss")+"-"+Guid.NewGuid().ToString("N")[..5];
            string target=Path.Combine(dialog.FolderName,name);
            await RunBusy("正在导出 WebGAL 和 Ren’Py 工程…",async token=>{
                var temp=Directory.CreateDirectory(target+".partial").FullName;
                try
                {
                    await Task.Run(()=>Engine.Export(game,temp,prefs.Font,prefs.FontFile),token);
                    token.ThrowIfCancellationRequested();
                    Directory.Move(temp,target);
                }
                finally{if(Directory.Exists(temp))Directory.Delete(temp,true);}
                Notify("已导出到 "+target);
            });
        }
        catch(Exception e){Fail(e);}
    }
}
