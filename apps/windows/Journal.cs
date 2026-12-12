namespace GalEverything;

internal sealed partial class Player
{
    internal void Journal(int tab)
    {
        bool playing=session!=null;
        Header(playing?"学习手账":"人物与鉴赏",ReturnFromPanel,playing?"返回剧情":"返回标题");
        var notes=session?.Notes()??[];
        var mistakes=session?.Mistakes()??[];
        var unlocked=library.SelectMany(e=>e.Endings).ToHashSet();
        string[] names=[$"知识卡   {notes.Count}",$"错题本   {mistakes.Count}","人物档案",$"结局鉴赏   {unlocked.Count} / 8"];
        for(int i=playing?0:2;i<4;i++)
        {
            int index=i;
            Place(Btn(names[i],()=>Journal(index),tab==i?Ink:Clear,tab==i?White:Muted),
                52+(i-(playing?0:2))*169,100,159,47);
        }
        Place(Box("#E1D7C5"),50,166,1260,1);
        if(tab==2){Profiles();return;}
        if(tab==3){Gallery(unlocked);return;}
        var filter=Place(new TextBox{ToolTip="按章节、内容、页码筛选"},972,102,336,43);
        Place(Text("搜索",16,Muted),920,112);
        var remaining=new CheckBox{Content="仅看未掌握",FontSize=17,Foreground=Paint(Ink),VerticalContentAlignment=VerticalAlignment.Center};
        if(tab==1)Place(remaining,749,105,153,40);
        var target=Place(new Border(),55,193,1250,610);
        void Refresh()
        {
            bool Match(string value)=>value.Contains(filter.Text.Trim(),StringComparison.OrdinalIgnoreCase);
            if(tab==0)
            {
                var cards=new WrapPanel();
                foreach(var note in notes.Where(n=>Match($"{n.chapter_title} {n.page} {n.title} {n.content}")))
                {
                    var card=Box(White,14,"#DBB37B",1);
                    card.Width=390;card.Height=260;
                    var content=new StackPanel();
                    content.Children.Add(Single($"P. {note.page}    /    {note.chapter_title}",15,Rose,true));
                    content.Children.Add(Pad(Text(note.title,23,Ink,true),0,12,0,8));
                    content.Children.Add(Pad(Text(note.content,17),0,4,8,10));
                    if(File.Exists(entry!.Pdf))
                    {
                        var b=Btn("查看原件",()=>Reader(note.page,()=>Journal(0)),Ink,White,15);
                        b.HorizontalAlignment=HorizontalAlignment.Left;content.Children.Add(b);
                    }
                    card.Child=Scroll(content);card.Padding=new Thickness(22);
                    cards.Children.Add(Pad(card,3,0,15,18));
                }
                target.Child=cards.Children.Count==0 ? Empty(notes.Count==0?"剧情里的知识卡会收录在这里。":"没有匹配的知识卡。"):Scroll(cards);
            }
            else
            {
                var list=new StackPanel{Width=908};
                foreach(var q in mistakes.Where(q=>Match($"{q.chapter_title} {q.page} {q.question} {string.Join(" ",q.options)} {q.explain}") &&
                    (!remaining.IsChecked.GetValueOrDefault() || !entry!.Mastered.Contains(q.id))))
                {
                    var stack=new StackPanel();
                    var badge=Text($"P. {q.page}     /     {q.chapter_title}"+(entry!.Mastered.Contains(q.id)?"     ·     已掌握":""),16,Rose,true);
                    stack.Children.Add(badge);
                    stack.Children.Add(Pad(Text(q.question,21,Ink,true),0,15,0,9));
                    var feedback=Text("",17);feedback.LineHeight=29;
                    foreach(var (text,i) in q.options.Select((s,i)=>(s,i)))
                    {
                        stack.Children.Add(Answer(text,i,()=>{
                            if(i==q.answer)
                            {
                                entry.Mastered.Add(q.id);entry.Save();
                                badge.Text=$"P. {q.page}     /     {q.chapter_title}     ·     已掌握";
                            }
                            feedback.Foreground=Paint(i==q.answer?"#12634C":Rose);
                            feedback.Text=(i==q.answer?"答对了。  ":"再想想。  ")+q.explain;
                        }));
                    }
                    stack.Children.Add(Pad(feedback,0,12));
                    var card=Box(White,16,"#E7D9C4",1);card.Child=Pad(stack,28,26,28,20);
                    list.Children.Add(Pad(card,0,0,0,21));
                }
                target.Child=list.Children.Count==0?Empty(mistakes.Count==0?"还没有错题。":"当前筛选下没有错题。"):Scroll(list);
            }
        }
        remaining.Click+=(_,_)=>Refresh();filter.TextChanged+=(_,_)=>Refresh();Refresh();
    }
    static TextBlock Empty(string caption)
    {
        var label=Text(caption,22,Muted);label.TextAlignment=TextAlignment.Center;return label;
    }
    void Profiles()
    {
        int i=0;
        foreach(var c in Engine.Cast)
        {
            var card=new Canvas{Width=296,Height=285,ClipToBounds=true};
            var top=Box(c.theme_hex);top.Opacity=.21;
            At(card,top,0,0,296,130);
            var picture=new Border{Background=new ImageBrush(Art(Sprite(c.id),414)){
                Viewbox=new Rect(.19,.065,.62,.36),ViewboxUnits=BrushMappingMode.RelativeToBoundingBox,Stretch=Stretch.Fill}};
            At(card,picture,146,0,150,130);
            At(card,Text(c.name,20,Ink,true),17,21);
            At(card,Text(c.grade,14,Muted),17,59,146);
            At(card,Text(c.height_cm+" cm",14,Muted),17,89);
            At(card,Text(c.archetype,17,Ink,true),17,145,260);
            At(card,Single(c.role_label,14,Rose,true),17,173,265);
            At(card,Text("「"+c.tagline+"」",15,Ink),17,207,261);
            var box=Box(White,4,"#DDD2C5",1);box.Child=card;
            Place(box,54+i%4*318,195+i/4*311,298,287);i++;
        }
    }
    void Gallery(HashSet<string> unlocked)
    {
        var items=Engine.Cast.Where(c=>c.romanceable).Select(c=>(c.ending_cg,c.ending_title))
            .Append(("end_normal","学习部全员合照")).Append(("end_remedial","暑假特别强化班"));
        int i=0;
        foreach(var (id,title) in items)
        {
            double x=54+i%4*318,y=219+i/4*278;
            bool open=unlocked.Contains(id);
            var b=Btn(open?title:"尚未解锁",()=>ShowArt(id),Ink,White);
            b.IsEnabled=open;
            if(open){b.Background=new ImageBrush(Art("cg/"+id+".jpg",570)){Stretch=Stretch.UniformToFill};b.Content=null;}
            else
            {
                var row=Row();row.Children.Add(Symbol("\uE72E",20,White));row.Children.Add(Pad(Text("尚未解锁",17,White),8));b.Content=row;
            }
            Place(b,x,y,296,176);
            Place(Text(open?title:"未解锁的结局",17,open?Ink:Muted,true),x+3,y+190,292);
            i++;
        }
    }
    void ShowArt(string id)
    {
        Reset("art",()=>Journal(3));
        scene.Background=Paint(Navy);
        Place(Pic("cg/"+id+".jpg",0,Stretch.Uniform),0,0,W,H);
        var hit=Place(Box(Clear),0,0,W,H);
        hit.Cursor=Cursors.Hand;hit.ToolTip="单击返回鉴赏室";hit.MouseLeftButtonUp+=(_,_)=>Journal(3);
    }
}
