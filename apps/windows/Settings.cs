using Microsoft.Win32;

namespace GalEverything;

internal sealed partial class Player
{
    static FontFamily ReadFace(string path)
    {
        var glyph=new GlyphTypeface(new Uri(path));
        string family=glyph.FamilyNames.Values.First();
        var folder=new Uri(Path.GetDirectoryName(path)!+Path.DirectorySeparatorChar);
        return new FontFamily(folder,"./#"+family);
    }
    void ApplyFace()
    {
        try
        {
            FontFamily=prefs.Font switch
            {
                "system"=>SystemFonts.MessageFontFamily,
                "imported" when File.Exists(prefs.FontFile)=>ReadFace(prefs.FontFile),
                _=>ReadFace(Paths.Asset("fonts/HarmonyOS_Sans_SC_Regular.ttf"))
            };
        }
        catch when(!testing){FontFamily=SystemFonts.MessageFontFamily;}
    }
    internal void Settings()
    {
        Header("播放设置",ReturnFromPanel,session==null?"返回标题":"返回剧情");
        void Caption(string name,int x,int y)=>Place(Text(name,17,Muted,true),x,y);
        var first=Place(Box(White,18,"#E3DACE",1),78,119,581,550);
        Place(Box(White,18,"#E3DACE",1),690,119,590,550);
        Place(Text("角色与文字",24,Ink,true),110,150);
        Caption("主角姓名",112,214);
        var name=Place(new TextBox{Text=prefs.Name,MaxLength=22},276,201,342,48);
        Caption("播放器字体",112,284);
        var font=Place(new ComboBox{ItemsSource=new[]{"鸿蒙黑体","系统字体","自定义字体"},
            SelectedIndex=prefs.Font=="imported"?2:prefs.Font=="system"?1:0},276,272,342,48);
        string? local=prefs.FontFile;
        var face=Place(Single(Path.GetFileName(local)??"支持 TTF 和 OTF",15,Muted),112,353,319);
        Place(Btn("导入字体…",()=>{
            var dlg=new OpenFileDialog{Filter="字体|*.ttf;*.otf"};
            if(dlg.ShowDialog(this)!=true)return;
            _=ReadFace(dlg.FileName);
            local=dlg.FileName;face.Text=Path.GetFileName(local);font.SelectedIndex=2;
        }),459,340,159,47);
        Slider Range(int x,int y,double min,double max,double value,string unit)
        {
            var slider=Place(new Slider{Minimum=min,Maximum=max,Value=value},x,y,205,35);
            var display=Place(Text("",15,Ink,true),x+222,y-3,116);
            void Update()=>display.Text=slider.Value==0?"关闭":Math.Round(slider.Value,1)+unit;
            slider.ValueChanged+=(_,_)=>Update();Update();return slider;
        }
        Caption("逐字显示",112,438);var speed=Range(276,442,0,120,prefs.Speed," 字/秒");
        Caption("自动间隔",112,512);var delay=Range(276,516,1,8,prefs.Delay," 秒");
        Place(Text("将逐字显示调到零，整句台词会立即出现。",16,Muted),112,603);
        Place(Text("声音与模型服务",24,Ink,true),729,150);
        Caption("音乐音量",729,213);var volume=Range(885,217,0,100,prefs.Volume*100,"%");
        var sounds=Place(new CheckBox{IsChecked=prefs.Sounds,Content="答题提示音",FontSize=17,VerticalContentAlignment=VerticalAlignment.Center},729,261,339,43);
        Place(TemplateLine(),729,321,511,1);
        Caption("OpenAI 兼容 API（本机或云端）",729,349);
        var address=Place(new TextBox{Text=prefs.Address},729,386,508,47);
        Caption("模型名称",729,465);
        var model=Place(new TextBox{Text=prefs.Model},729,502,508,47);
        Place(Text("本机示例 http://127.0.0.1:1234/v1，端口以服务设置为准。填写服务提供的模型 ID，导入时可留空本机密钥。",16,Muted),729,587,509);
        Place(Btn("保存设置",()=>{
            if(font.SelectedIndex==2)
            {
                if(!File.Exists(local))throw new InvalidOperationException("请先导入一份字体。");
                if(local!=prefs.FontFile)
                {
                    var folder=Directory.CreateDirectory(Path.Combine(Paths.Root,"fonts",Guid.NewGuid().ToString("N")));
                    string imported=Path.Combine(folder.FullName,Path.GetFileName(local));
                    File.Copy(local,imported);prefs.FontFile=imported;
                }
            }
            prefs.Name=string.IsNullOrWhiteSpace(name.Text)?"悠真":name.Text.Trim();
            prefs.Volume=volume.Value/100;prefs.Sounds=sounds.IsChecked==true;
            prefs.Speed=(int)Math.Round(speed.Value);prefs.Delay=delay.Value;
            prefs.Font=new[]{"harmony","system","imported"}[font.SelectedIndex];
            prefs.Address=address.Text.Trim();prefs.Model=model.Text.Trim();
            prefs.Save();ApplyFace();ReturnFromPanel();Notify("已保存设置");
        },Ink,White,21),1032,720,250,67);
    }
}
