using System.Windows.Threading;
using System.Windows.Media.Animation;

namespace GalEverything;

internal sealed partial class Player
{
    readonly DispatcherTimer clock=new(){Interval=TimeSpan.FromMilliseconds(20)};
    TextBlock? written;
    ScrollViewer? lines;
    string phrase="";
    int[] letters=[];
    long started,advanceAt;
    bool automatic,fast,hidden,held;
    WindowState priorState;
    bool full;
    void Stage()
    {
        StopPlay();hidden=false;
        Render();
    }
    void Render()
    {
        var f=frame!;
        var p=f.prompt;
        bool auto=automatic,skip=fast,pressed=held;
        Reset("stage",Home);
        bool canPlay=p.kind=="say";
        automatic=auto && canPlay;fast=skip && canPlay;held=pressed && fast;
        written=null;lines=null;letters=[];advanceAt=0;
        string image=f.active_cg!=null ? "cg/"+f.active_cg+".jpg" : "bg/"+f.bg+".jpg";
        Place(Pic(image),0,0,W,H);
        Track(f.bgm);
        bool paired=!hidden && File.Exists(entry!.Pdf) && p.kind!="ending" &&
            (f.source_cue!=null || p.kind is "note" or "board" or "chapter" or "quiz");
        if(f.active_cg==null)
        {
            var people=f.chars;
            foreach(var actor in people.OrderBy(c=>c.speaking))
            {
                int idx=Array.IndexOf(people,actor);
                double center=paired ? 994+(idx-(people.Length-1)*.5)*(people.Length>2?212:345) :
                    people.Length==1?680 : people.Length==2?385+idx*590:288+idx*392;
                double height=(paired?(people.Length>2?595:701):people.Length>2?792:845)
                    *Engine.Actor(actor.@char).height_scale;
                var sprite=Pic(Sprite(actor.@char,actor.expr),700,Stretch.Fill);
                Place(sprite,center-height/3,(paired?960:947)-height,height*2/3,height);
                if(p.kind=="say" && !actor.speaking && people.Any(c=>c.speaking))
                {
                    var shade=Box("#1F101E43");
                    shade.OpacityMask=new ImageBrush(sprite.Source){Stretch=Stretch.Fill};
                    shade.IsHitTestVisible=false;
                    Place(shade,center-height/3,(paired?960:947)-height,height*2/3,height);
                }
            }
        }
        var click=Place(Box(Clear),0,0,W,H);
        click.MouseLeftButtonUp+=(_,e)=>{e.Handled=true;Safe(Continue);};
        click.MouseRightButtonUp+=(_,e)=>{e.Handled=true;Safe(ToggleHidden);};
        if(hidden)return;
        if(p.kind is "quiz" or "choice" or "note" or "board" or "chapter")Place(Box("#69081935"),0,0,W,H);
        if(paired)Inset(f.Page,p.kind=="say");
        switch(p.kind)
        {
            case "say": Dialogue(p);break;
            case "choice": Choices(p,paired);break;
            case "quiz": Question(p,paired);break;
            case "note": case "board": case "chapter": Reading(p,paired);break;
            case "ending": EndingView(p.result!);break;
            default: throw new InvalidDataException("未知剧情类型。");
        }
        Toolbar(f);
        if(f.affection_toast is Toast a)
            Notify($"{a.name}    好感度 +{a.delta}    ·    当前 {a.total}");
        if(!testing && SystemParameters.ClientAreaAnimation && f.effect is string effect)
        {
            if(effect=="shake")
            {
                var t=new TranslateTransform();
                scene.RenderTransform=t;
                t.BeginAnimation(TranslateTransform.XProperty,new DoubleAnimation(-6,6,TimeSpan.FromMilliseconds(43))
                    {AutoReverse=true,RepeatBehavior=new RepeatBehavior(3),FillBehavior=FillBehavior.Stop});
            }
            if(effect is "sparkle" or "flash" or "fade_black")
            {
                var overlay=Place(Box(effect=="sparkle"?Gold:effect=="flash"?White:Navy),0,0,W,H);
                overlay.IsHitTestVisible=false;
                overlay.BeginAnimation(OpacityProperty,new DoubleAnimation(effect=="fade_black"?.8:.26,0,TimeSpan.FromMilliseconds(310)));
            }
        }
    }

    void Toolbar(Frame f)
    {
        Place(Box("#E5101B35"),0,0,W,59);
        Place(IconButton("\uE80F","标题",Home,White),18,7,99,44);
        Place(Box("#4DFFFFFF"),122,15,1,29);
        Place(Single(f.chapter_title,17,White,true),146,17,328);
        Place(Box("#44FFFFFF",3),482,28,94,5);
        Place(Box(Gold,3),482,28,94*Math.Clamp(f.progress_ratio,0,1),5);
        var hearts=f.affection.OrderByDescending(k=>k.Value).ThenBy(k=>k.Key).Take(3)
            .Select(k=>Engine.Actor(k.Key).name.Split(' ').Last()+" ♥ "+k.Value);
        Place(Single(string.Join("    ",hearts),15,"#FFE2E7"),615,19,291);
        if(File.Exists(entry!.Pdf))Place(IconButton("\uE8A5","原件",()=>Reader(f.Page),White,16),901,8,95,43);
        Place(IconButton("\uE82D",$"手账 {f.notes_count}",()=>Journal(0),White,16),998,8,120,43);
        Place(IconButton("\uE70F",$"错题 {f.wrong_count}",()=>Journal(1),White,16),1118,8,121,43);
        Place(IconButton("\uE765","按键",Help,White,16),1244,8,100,43);
    }
    void Dialogue(Prompt p)
    {
        Place(Pic("ui/dialogue_box.png",0,Stretch.Fill),29,594,1302,232);
        Place(Single(string.IsNullOrWhiteSpace(p.speaker_name)?"旁白":p.speaker_name,23,Gold,true),125,615,409);
        if(!string.IsNullOrWhiteSpace(p.@char))
            Place(Single(Engine.Actor(p.@char).archetype,15,"#E1E4FD"),298,623,512);
        Place(Btn("继续   ▾",Continue,Clear,White,16),1143,609,118,43);
        phrase=p.text??"";
        written=Text(phrase,23,White,true);written.LineHeight=34;
        written.VerticalAlignment=VerticalAlignment.Top;
        written.MouseLeftButtonUp+=(_,e)=>{e.Handled=true;Safe(Continue);};
        written.MouseRightButtonUp+=(_,e)=>{e.Handled=true;Safe(ToggleHidden);};
        lines=Place(Scroll(written),86,657,1186,105);
        foreach(var item in new (string Label,Action Do,double X,bool On)[]{
            ("自动",Auto,87,automatic),("快进",Fast,173,fast),("履历",Backlog,259,false),("隐藏",ToggleHidden,345,false),
            ("快存",()=>SaveSlot(0),767,false),("快读",()=>LoadSlot(0),853,false),
            ("存档",()=>Slots(false),939,false),("读档",()=>Slots(true),1025,false),("导出作品",Export,1111,false)})
        {
            var btn=Btn(item.Label,item.Do,item.On?Gold:Frost,item.On?Ink:White,16);
            btn.Padding=new Thickness(8,3,8,3);
            Place(btn,item.X,769,item.Label=="导出作品"?130:77,35);
        }
        if(!testing && !fast && prefs.Speed>0)
        {
            letters=System.Globalization.StringInfo.ParseCombiningCharacters(phrase);
            written.Text="";
        }
        started=Environment.TickCount64;
        if(letters.Length==0)FinishedTyping();
        else clock.Start();
    }
    void Choices(Prompt p,bool paired)
    {
        var stack=new StackPanel{Width=paired?650:745};
        var title=Text(p.prompt,22,White,true);title.TextAlignment=TextAlignment.Center;
        var tag=Box("#ED122446",13);tag.Child=Pad(title,21,10,21,10);
        tag.HorizontalAlignment=HorizontalAlignment.Center;
        stack.Children.Add(Pad(tag,0,0,0,12));
        foreach(var (text,index) in p.options!.Select((s,i)=>(s,i)))
        {
            var b=Btn(text,()=>Choose(index));
            b.Background=new ImageBrush(Art("ui/choice_btn.png")){Stretch=Stretch.Fill};
            b.BorderBrush=Brushes.Transparent;
            b.Padding=new Thickness(65,14,65,14);
            b.MinHeight=78;
            b.HorizontalContentAlignment=HorizontalAlignment.Stretch;
            var grid=new Grid();
            grid.ColumnDefinitions.Add(new ColumnDefinition{Width=new GridLength(59)});
            grid.ColumnDefinitions.Add(new ColumnDefinition());
            grid.ColumnDefinitions.Add(new ColumnDefinition{Width=new GridLength(28)});
            grid.Children.Add(Text((index+1).ToString("00"),20,Gold,true));
            var label=Text(text,21,White,true);Grid.SetColumn(label,1);grid.Children.Add(label);
            var arrow=Symbol("\uE76C",16,Gold);Grid.SetColumn(arrow,2);grid.Children.Add(arrow);
            b.Content=grid;
            stack.Children.Add(Pad(b,0,0,0,5));
        }
        var view=Scroll(stack);view.MaxHeight=690;
        view.Measure(new Size(stack.Width+25,690));
        Place(view,paired?650:296,802-view.DesiredSize.Height,stack.Width+23,view.DesiredSize.Height);
        Fade(view);
    }
    Button Answer(string text,int index,Action action)
    {
        var b=Btn(text,action,"#F1F0EC");
        var row=new DockPanel();
        var number=Box(Ink,18);number.Height=number.Width=34;
        var n=Text((index+1).ToString(),17,White,true);n.TextAlignment=TextAlignment.Center;
        number.Child=n;row.Children.Add(number);
        row.Children.Add(Pad(Text(text,18,Ink,true),16,3,0,3));
        b.Content=row;b.HorizontalContentAlignment=HorizontalAlignment.Stretch;
        b.Margin=new Thickness(0,9,0,0);b.MinHeight=55;
        return b;
    }
    void Question(Prompt p,bool paired)
    {
        var stack=new StackPanel();
        var top=new DockPanel();
        var page=Text("原文第 "+p.page+" 页",16,Rose,true);
        DockPanel.SetDock(page,Dock.Right);top.Children.Add(page);
        top.Children.Add(Avatar(p.@char??"chinatsu",56));
        var header=new StackPanel();
        header.Children.Add(Text(p.is_boss?"压轴挑战":"随堂问答",22,Ink,true));
        header.Children.Add(Text(p.speaker_name,15,Muted));
        top.Children.Add(Pad(header,14,2));stack.Children.Add(top);
        var rule=Box("#D8B577");rule.Height=1;
        stack.Children.Add(Pad(rule,0,17));
        stack.Children.Add(Pad(Text(p.question,21,Ink,true),0,17,0,10));
        foreach(var (text,i) in p.options!.Select((s,j)=>(s,j)))
            stack.Children.Add(Answer(text,i,()=>Choose(i)));
        CenterPanel(stack,paired);
    }
    void Reading(Prompt p,bool paired)
    {
        var stack=new StackPanel();
        string label=p.kind switch{"chapter"=>"第 "+(frame!.chapter_index+1).ToString("00")+" 幕",
            "board"=>"课堂板书   /   P. "+p.page,_=>"知识卡已收录   /   P. "+p.page};
        stack.Children.Add(Text(label,17,Rose,true));
        stack.Children.Add(Pad(Text(p.title,31,Ink,true),0,18,0,12));
        var body=Text(p.content??p.subtitle,21,Ink);body.LineHeight=35;
        stack.Children.Add(Pad(body,0,10,0,31));
        var b=Btn(p.kind=="chapter"?"进入剧情    ›":"继续    ›",Continue,Ink,White,19);
        b.HorizontalAlignment=HorizontalAlignment.Right;b.MinWidth=166;
        stack.Children.Add(b);
        CenterPanel(stack,paired);
    }
    void CenterPanel(StackPanel stack,bool paired)
    {
        double width=paired?646:728;
        var box=Box(Paper,21,"#E7CB97",2);
        box.Padding=new Thickness(29,27,27,28);
        box.Width=width;
        var scroll=Scroll(stack);scroll.MaxHeight=620;
        box.Child=scroll;
        box.Measure(new Size(width,695));
        Place(box,paired?662:(W-width)/2,452-box.DesiredSize.Height/2);
        Fade(box);
    }
    void EndingView(Ending e)
    {
        var box=Box("#F0101B35",20,"#C9A866",1.5);
        var stack=new StackPanel();
        stack.Children.Add(Text("放课后学习部    /    终幕",17,Gold,true));
        stack.Children.Add(Pad(Text(e.title,28,White,true),0,17,0,9));
        stack.Children.Add(Text(e.subtitle,18,"#F4D1CF"));
        var words=Text(string.Join("\n\n",e.epilogue),18,White);words.LineHeight=28;
        var scroller=Scroll(words);scroller.MaxHeight=292;
        stack.Children.Add(Pad(scroller,0,28,0,28));
        stack.Children.Add(Text($"答对 {e.correct}    答错 {e.wrong}    正确率 {e.accuracy:P0}    知识卡 {frame!.notes_count}",17,Gold));
        var row=Row();
        foreach(var (t,a) in new (string,Action)[]{("看原画",ToggleHidden),("手账",()=>Journal(0)),
            ("错题",()=>Journal(1)),("导出作品",Export),("返回标题",Home)})
            row.Children.Add(Pad(Btn(t,a,Frost,White,16),0,0,8));
        stack.Children.Add(Pad(row,0,23));
        box.Child=stack;box.Padding=new Thickness(30);box.Width=622;
        box.Measure(new Size(622,734));
        Place(box,686,452-box.DesiredSize.Height/2);
        Fade(box);
    }
}
