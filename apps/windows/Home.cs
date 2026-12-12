using Microsoft.Win32;
using System.Threading;

namespace GalEverything;

internal sealed partial class Player
{
    CancellationTokenSource? cancel;

    internal void Home()
    {
        progress.Flush();
        session?.Dispose();session=null;entry=null;game="";frame=null;
        Reset("home");Title=Brand;Track("title");
        library=Entry.Load(out int skipped);
        Entry? last=library.FirstOrDefault();
        var lead=last?.Actor??"chinatsu";
        Place(Pic("ui/title_bg.jpg"),0,0,W,H);
        var veil=new LinearGradientBrush();
        veil.StartPoint=new Point(0,0);veil.EndPoint=new Point(1,0);
        foreach(var stop in new[]{("#FFFCFAF4",0d),("#F6FFFCF5",.255),("#C6FFFCF5",.36),("#00FDF9F4",.60)})
            veil.GradientStops.Add(new GradientStop(Paint(stop.Item1).Color,stop.Item2));
        Place(new Border{Background=veil},0,0,W,H);
        Place(Pic(Sprite(lead=="mio"?"reika":"mio"),750,Stretch.Fill),856,9,565,848);
        Place(Pic(Sprite(lead,"happy"),790,Stretch.Fill),518,8,623,934);
        int y=last==null?224:119;
        Place(Pic("ui/logo_mark.png",132),79,y,61,61);
        Place(Text("私 立 星 见 学 园",17,Ink,true),146,y+24);
        Place(new TextBlock{Text=Brand,Foreground=Paint(Navy),FontFamily=new FontFamily("Segoe UI Semibold"),
            FontSize=62,FontWeight=FontWeights.SemiBold},79,y+52);
        Place(Box("#DBB16E"),84,y+155,44,2);
        Place(Text("放 课 后 学 习 部    ✦",20,Rose,true),141,y+139);
        int top=y+224;
        if(last!=null)
        {
            MainLink(top,"继续剧情",last.Title,"\uE768",true,()=>Open(last));top+=99;
        }
        MainLink(top,"导入新课题","选择文件，或直接拖入窗口","\uE8B7",last==null,()=>Import(null));top+=99;
        if(last!=null)
        {
            MainLink(top,"我的书架",$"{library.Count} 部作品","\uE8F1",false,Shelf);top+=99;
        }
        Place(IconButton("\uE7C1","试玩「微积分速通」",()=>Generate(null,"","chinatsu",0,6,null),Rose,18),73,top+4,225,48);
        Place(IconButton("\uEB9F","人物与鉴赏",()=>Journal(2)),70,752,158,50);
        Place(IconButton("\uE713","设置",Settings),245,752,90,50);
        if(skipped>0)Notify($"{skipped} 部作品的资料不完整，原件已保留。");
    }

    void MainLink(int y,string title,string desc,string glyph,bool primary,Action action)
    {
        string fg=primary?White:Ink;
        var b=Btn(title,action,primary?Ink:"#E9FFFEF9",fg);
        var row=new Canvas{Width=438,Height=82};
        At(row,Symbol(glyph,24,primary?Gold:Rose),25,29);
        At(row,Text(title,22,fg,true),74,11);
        At(row,Single(desc,15,primary?"#E3E8F4":Muted),74,45,305);
        At(row,Symbol("\uE76C",15,fg),398,33);
        b.Content=row;b.Padding=new Thickness(0);
        Place(b,83,y,442,86);
    }

    internal void Shelf()
    {
        Header("我的书架",Home,"返回标题");
        var filter=Place(new TextBox(),330,110,920,48);
        Place(Text("搜索作品、文件或角色",18,Muted),108,120);
        var list=new StackPanel();
        Place(Scroll(list),100,188,1170,609);
        void Refresh()
        {
            list.Children.Clear();
            foreach(var item in library)
            {
                var actor=Engine.Actor(item.Actor);
                if(!($"{item.Title} {item.Source} {actor.name}".Contains(filter.Text.Trim(),StringComparison.OrdinalIgnoreCase)))continue;
                var row=new Canvas{Height=106};
                At(row,Avatar(actor.id,74),19,16);
                At(row,Single(item.Title,21,Ink,true),116,17,630);
                At(row,Single($"{actor.name}   ·   {Materials.StyleNames[item.Style]}   ·   {item.Source}",16,Muted),116,56,476);
                At(row,Text(item.Opened.ToLocalTime().ToString("MM-dd HH:mm"),15,Muted),618,58);
                At(row,Btn("继续",()=>Open(item),Ink,White),776,28,116,48);
                At(row,Btn("从头重玩",()=>{
                    if(Confirm("重置这部作品的自动进度？手动存档与已解锁结局会保留。")) Open(item,false);
                }),904,28,115,48);
                At(row,Btn("删除",()=>{
                    if(!Confirm($"删除《{item.Title}》和它的存档、标记及资料副本？导入用的原文件会保留。"))return;
                    Directory.Delete(item.Folder,true);
                    library.Remove(item);
                    if(library.Count==0)Home();else Refresh();
                },Clear,Rose),1030,28,95,48);
                var card=Box(White,13,"#E6DCCB",1);card.Child=row;
                list.Children.Add(Pad(card,0,0,13,13));
            }
            if(list.Children.Count==0)list.Children.Add(Text("没有找到这部作品。",20,Muted));
        }
        filter.TextChanged+=(_,_)=>Refresh();
        Refresh();
    }

    internal void Import(string? path)
    {
        Header("导入新课题",ReturnFromPanel,"取消");
        Place(Text("课题资料",22,Ink,true),112,107);
        var file=Place(Single(path??"选择 PDF、Markdown、TXT 或 Office 文档",18,path==null?Muted:Ink),115,159,900);
        Place(TemplateLine(),115,198,892,1);
        Place(Btn("选择文件…",()=>{
            var dialog=new OpenFileDialog{Filter=Materials.Filter};
            if(dialog.ShowDialog(this)==true)
            {
                path=dialog.FileName;file.Text=path;file.ToolTip=path;file.Foreground=Paint(Ink);
            }
        },Ink,White),1040,141,205,53);
        Place(Text("作品名",17,Muted),114,224);
        var title=Place(new TextBox{MaxLength=100,ToolTip="留空时根据材料自动拟题"},115,254,531,47);
        var hint=Place(Text("留空时根据材料自动拟题",16,"#758296"),128,266);hint.IsHitTestVisible=false;
        title.TextChanged+=(_,_)=>hint.Visibility=title.Text.Length==0?Visibility.Visible:Visibility.Hidden;
        Place(Text("演出风格",17,Muted),669,224);
        var style=Place(new ComboBox{ItemsSource=Materials.StyleNames,SelectedIndex=0},669,254,273,47);
        Place(Text("章节上限",17,Muted),964,224);
        var limit=Place(new ComboBox{ItemsSource=new[]{4,6,8,10,12,15,20},SelectedIndex=3},964,254,281,47);

        Place(Text("选择学习搭档",22,Ink,true),112,338);
        string actor="chinatsu";
        var partners=new Dictionary<string,Button>();
        void Select(string id)
        {
            actor=id;
            foreach(var pair in partners)
            {
                pair.Value.Background=Paint(pair.Key==actor?"#FAE9ED":White);
                pair.Value.BorderBrush=Paint(pair.Key==actor?Rose:"#DEDAD3");
                ((Canvas)pair.Value.Content).Children[3].Visibility=pair.Key==actor?Visibility.Visible:Visibility.Hidden;
            }
        }
        foreach(var c in Engine.Cast.Where(c=>c.romanceable))
        {
            int i=partners.Count;
            var b=Btn(c.name,()=>Select(c.id));b.Padding=new Thickness(0);
            var card=new Canvas{Width=360,Height=100};
            At(card,Avatar(c.id,73),14,14);
            At(card,Text(c.name,20,Ink,true),103,17);
            At(card,Single(c.role_label,15,Muted),103,54,246);
            At(card,Symbol("\uE73E",18,Rose),324,20);
            b.Content=card;
            Place(b,115+382*(i%3),388+117*(i/3),366,103);
            partners.Add(c.id,b);
        }
        Select(actor);
        var modes=new (string Id,string Name)[]{
            ("offline","离线生成"),("api","OpenAI 兼容 API"),("llama","本机离线模型 · Qwen GGUF"),
            ("codex","ChatGPT · Codex CLI"),("claude","Claude Code CLI"),("agy","Antigravity CLI"),
            ("kimi","Kimi Code CLI"),("dsh","DeepSeek · dsh"),("codebuddy","WorkBuddy · CodeBuddy CLI"),
            ("doubao","豆包 CLI"),("manual","复制到聊天客户端 · 含飞书豆包工作")
        };
        Place(Text("转制方式",17,Muted),115,650);
        var mode=Place(new ComboBox{ItemsSource=modes.Select(m=>m.Name).ToArray(),SelectedIndex=0},206,638,408,46);
        var key=Place(new PasswordBox{FontSize=17,Padding=new Thickness(10,7,10,5),ToolTip="API Key 仅本次使用"},863,640,382,44);
        var keyLabel=Place(Text("API Key（仅本次使用）",16,Muted),663,651);
        var privacy=Place(Text("",16,Muted),116,695,1128);
        string exe="",model="";
        string Provider()=>modes[mode.SelectedIndex].Id;
        string Choose(bool weights,string current)
        {
            var dialog=new OpenFileDialog{Filter=weights?"Qwen Instruct 模型|*.gguf":"命令行程序|*.exe",
                Title=weights?"选择本机 GGUF 模型":"选择可信的命令行程序"};
            return dialog.ShowDialog(this)==true?dialog.FileName:current;
        }
        var program=Place(Btn("选择程序…",null),638,638,246,46);
        var weights=Place(Btn("选择 GGUF…",null),901,638,344,46);
        void Refresh()
        {
            string id=Provider();
            key.Visibility=keyLabel.Visibility=id=="api"?Visibility.Visible:Visibility.Hidden;
            program.Visibility=id is "offline" or "api" or "manual"?Visibility.Hidden:Visibility.Visible;
            weights.Visibility=id=="llama"?Visibility.Visible:Visibility.Hidden;
            program.Content=exe.Length==0?"选择程序（默认自动查找）":Path.GetFileName(exe);
            weights.Content=model.Length==0?"选择 GGUF…":Single(Path.GetFileName(model),16,Ink);
            program.ToolTip=exe;weights.ToolTip=model;
            privacy.Text=id switch {
                "offline"=>"在本机离线生成。Office 格式需要本机安装 LibreOffice。",
                "api"=>$"将把台词与材料节选发送至设置中的服务  {prefs.Address}  ·  {prefs.Model}",
                "manual"=>"逐章复制任务到聊天客户端，再粘贴 JSON 答复。仅在点击按钮时访问剪贴板。",
                "llama"=>"使用 llama-completion 和 Qwen Instruct 模型在本机 CPU 上改写，不联网。",
                "doubao"=>"先安装并登录豆包 CLI。节选和台词可能上传云端，并会出现在本机进程参数中。",
                _=>"请先安装并登录对应的命令行工具。选择可信程序，或从 PATH 查找。节选和对白可能上传云端并计费。"
            };
        }
        program.Click+=(_,_)=>{exe=Choose(false,exe);Refresh();};
        weights.Click+=(_,_)=>{model=Choose(true,model);Refresh();};
        mode.SelectionChanged+=(_,_)=>{exe="";Refresh();};
        Refresh();
        Place(Btn("生成并开始  ›",()=>{
            if(string.IsNullOrEmpty(path)){Notify("请先选择一份学习资料。");return;}
            string provider=Provider();
            if(provider=="llama" && !File.Exists(model)){Notify("请选择本机 GGUF 模型。");return;}
            Cloud? request=provider switch {
                "offline"=>null,
                "api"=>new Cloud(prefs.Address,prefs.Model,key.Password),
                _=>new Cloud("",provider=="llama"?model:"","",provider,exe,
                    (label,prompt)=>Dispatcher.Invoke(()=>Exchange(label,prompt)))
            };
            Generate(path,title.Text.Trim(),actor,style.SelectedIndex,(int)limit.SelectedItem,request);
        },Ink,White,20),995,736,250,65);
    }
    string? Exchange(string label,string prompt)
    {
        var dialog=new Window{Title=label,Owner=this,Width=555,Height=252,WindowStartupLocation=WindowStartupLocation.CenterOwner,
            ResizeMode=ResizeMode.NoResize,Background=Paint(Paper)};
        string? answer=null;
        var panel=new StackPanel{Margin=new Thickness(26)};
        var help=Text("把本章任务发给聊天客户端，再复制完整的 JSON 答复回来。保留原稿会跳过本章及余下的任务。",17,Ink);
        help.Height=86;
        panel.Children.Add(help);
        var row=Row();
        row.Children.Add(Btn("复制本章任务",()=>{
            try {Clipboard.SetText(prompt);help.Text="已复制。切换到聊天客户端发送任务，复制它返回的 JSON 数组，再选择「粘贴并应用」。";}
            catch(Exception){help.Text="暂时无法写入剪贴板，请重试。";}
        },Ink,White,16));
        row.Children.Add(Pad(Btn("粘贴并应用",()=>{
            try
            {
                var raw=Clipboard.GetText();
                if(raw.Length>2097152 || raw.Contains(prompt) || !raw.Contains('['))
                {help.Text="请先复制客户端返回的 JSON 数组。";return;}
                answer=raw;dialog.Close();
            }
            catch(Exception){help.Text="暂时无法读取剪贴板，请重试。";}
        },Ink,White,16),12));
        row.Children.Add(Pad(Btn("保留原稿",()=>dialog.Close(),White,Ink,16),12));
        panel.Children.Add(row);dialog.Content=panel;dialog.ShowDialog();
        return answer;
    }

    static Border TemplateLine()=>Box("#DCD4CA");

    void ReturnFromPanel(){if(session==null)Home();else Stage();}
    async void Generate(string? file,string title,string actor,int style,int chapters,Cloud? cloud)
    {
        await RunBusy("正在整理知识点、安排角色与分镜…",async token=>
        {
            if(cloud!=null) cloud=cloud with {
                Progress=label=>Dispatcher.Invoke(()=>{if(status!=null)status.Text=label;}),
                UseOriginal=message=>Dispatcher.Invoke(()=>Confirm(message+"\n保留已完成的修改，其余章节使用原稿？"))
            };
            var item=await Task.Run(()=>Entry.Create(file,title,actor,style,chapters,prefs.Name,cloud,token),token);
            Open(item,false);
        });
    }
    TextBlock? status;
    async Task RunBusy(string description,Func<CancellationToken,Task> work)
    {
        if(busy)return;
        busy=true;StopPlay();cancel=new();
        var overlay=new Grid{Background=Paint("#D2101A36")};
        var column=new StackPanel{HorizontalAlignment=HorizontalAlignment.Center,VerticalAlignment=VerticalAlignment.Center};
        status=Single(description,22,White,true);status.MaxWidth=1080;
        column.Children.Add(status);
        column.Children.Add(Pad(new ProgressBar{IsIndeterminate=true,Height=4,Foreground=Paint(Gold)},0,25,0,20));
        var abort=Btn("取消",()=>cancel?.Cancel(),Frost,White);abort.Width=110;
        column.Children.Add(abort);
        overlay.Children.Add(column);host.Children.Add(overlay);scene.IsEnabled=false;
        try {await work(cancel.Token);}
        catch(OperationCanceledException){Notify("操作已取消。");}
        catch(Exception e){Fail(e);}
        finally
        {
            status=null;cancel.Dispose();cancel=null;busy=false;host.Children.Remove(overlay);scene.IsEnabled=true;
        }
    }
    internal void Open(Entry next,bool resume=true)
    {
        progress.Flush();
        var data=File.ReadAllText(next.Game);
        var loaded=new Session(data);
        Frame initial;
        try
        {
            initial=resume && File.Exists(next.Auto)?loaded.Restore(File.ReadAllText(next.Auto)):loaded.Current();
            next.Opened=DateTime.UtcNow;
            next.Save();
            if(!resume)Paths.AtomicWrite(next.Auto,loaded.Snapshot());
        }
        catch{loaded.Dispose();throw;}
        library.RemoveAll(e=>e.Folder==next.Folder);
        library.Insert(0,next);
        session?.Dispose();session=loaded;entry=next;game=data;frame=initial;
        Remember();
        Title=next.Title+"   —   "+Brand;
        Stage();
    }
}
