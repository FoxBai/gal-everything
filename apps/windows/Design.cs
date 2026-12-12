global using System.Windows;
global using System.Windows.Controls;
global using System.Windows.Input;
global using System.Windows.Media;
global using System.Windows.Media.Imaging;
using System.Windows.Automation;
using System.Windows.Media.Animation;
using System.Windows.Threading;

namespace GalEverything;

internal static partial class Program
{
    static partial void Start(string? file)
    {
        var app = Application();
        var player=new Player();
        if(file!=null && File.Exists(file)) player.Loaded+=(_,_)=>player.Import(Path.GetFullPath(file));
        app.Run(player);
    }
    internal static Application Application() => new Application
    {
        Resources = new ResourceDictionary { Source=new Uri("pack://application:,,,/Theme.xaml") }
    };
}

internal sealed partial class Player : Window
{
    const string Ink="#172847", Rose="#A93255", Gold="#FFDB92", Muted="#536580",
        White="#FFFFFF", Paper="#FFFCF5", Navy="#0F1B37", Frost="#21FFFFFF", Clear="Transparent";
    const int W=1360,H=840;
    readonly Canvas scene = new(){Width=W, Height=H,ClipToBounds=true};
    readonly Grid host=new();
    readonly TextBlock message;
    readonly DispatcherTimer toastTimer = new(){Interval=TimeSpan.FromSeconds(2.8)};
    readonly bool testing;
    readonly Preferences prefs;
    readonly ProgressWriter progress = new();
    readonly MediaPlayer music=new();
    readonly Dictionary<string,BitmapImage> images = new();
    readonly LinkedList<string> recent = new();
    string? currentTrack;
    string screen="";
    List<Entry> library=[];
    Entry? entry;
    string game="";
    Session? session;
    Frame? frame;
    Action? back;
    bool busy;
    const string Brand="Gal Everything";
    internal Player(bool testing=false)
    {
        this.testing=testing;
        Title=Brand;
        Icon=Art("ui/app_icon.png",64);
        Width=Math.Min(1376,SystemParameters.WorkArea.Width);
        Height=Math.Min(886,SystemParameters.WorkArea.Height);
        MinWidth=Math.Min(940,SystemParameters.WorkArea.Width);
        MinHeight=Math.Min(600,SystemParameters.WorkArea.Height);
        WindowStartupLocation=WindowStartupLocation.CenterScreen;
        Background=Paint(Navy);
        UseLayoutRounding=true;
        TextOptions.SetTextFormattingMode(this,TextFormattingMode.Ideal);
        RenderOptions.SetBitmapScalingMode(this,BitmapScalingMode.HighQuality);
        Content=host;
        host.Children.Add(new Viewbox{Stretch=Stretch.Uniform,Child=scene});
        message=Text("",16,White);
        host.Children.Add(new Border{Child=message,Padding=new Thickness(18,10,18,10),
            VerticalAlignment=VerticalAlignment.Top,HorizontalAlignment=HorizontalAlignment.Center,
            CornerRadius=new CornerRadius(10),Margin=new Thickness(12,62,12,0),Background=Paint("#F0162446"),
            IsHitTestVisible=false,Visibility=Visibility.Hidden});
        toastTimer.Tick+=(_,_)=>{toastTimer.Stop();host.Children[1].Visibility=Visibility.Hidden;};
        bool reset=false;
        try { prefs=Paths.Read<Preferences>(Preferences.FileName); }
        catch(JsonException)
        {
            File.Move(Preferences.FileName,Preferences.FileName+"."+Guid.NewGuid().ToString("N")+".bak");
            prefs=new Preferences();reset=true;
        }
        ApplyFace();
        clock.Tick+=(_,_)=>Safe(Tick);
        PreviewKeyDown+=KeyDownPlayer;
        PreviewKeyUp+=(_,e)=>{if(e.Key is Key.LeftCtrl or Key.RightCtrl) StopFast();};
        Deactivated+=(_,_)=>StopPlay();
        AllowDrop=true;
        DragOver+=(_,e)=>{e.Effects=!busy && e.Data.GetDataPresent(DataFormats.FileDrop)?DragDropEffects.Copy:DragDropEffects.None;e.Handled=true;};
        Drop+=(_,e)=>{
            if(!busy && e.Data.GetData(DataFormats.FileDrop) is string[] {Length:>0} paths)
                Safe(()=>Import(paths[0]));
        };
        Closing+=(_,e)=>{
            if(busy){cancel?.Cancel(); e.Cancel=true; Notify("正在结束当前操作，请稍后关闭。");return;}
            try {progress.Flush();}
            catch(Exception ex){e.Cancel=!Confirm(ex.Message+"\n仍要退出吗？");}
        };
        Closed+=(_,_)=>{
            clock.Stop();toastTimer.Stop();
            if(currentTrack!=null)music.Close();
            session?.Dispose();previews.Clear();images.Clear();
        };
        music.MediaEnded+=(_,_)=>{music.Position=TimeSpan.Zero;music.Play();};
        Home();
        if(reset)Notify("原设置文件无法读取，已备份并恢复默认设置。");
    }

    static SolidColorBrush Paint(string value)
    {
        var brush=new SolidColorBrush((Color)ColorConverter.ConvertFromString(value));
        brush.Freeze();
        return brush;
    }
    static TextBlock Text(string? s,double size=18,string color=Ink,bool bold=false) => new(){
        Text=s??"",FontSize=size,Foreground=Paint(color),FontWeight=bold?FontWeights.Bold:FontWeights.Normal,
        TextWrapping=TextWrapping.Wrap,VerticalAlignment=VerticalAlignment.Center};
    static T At<T>(Canvas target,T element,double x,double y,double w=double.NaN,double h=double.NaN)
        where T:FrameworkElement
    {
        Canvas.SetLeft(element,x);Canvas.SetTop(element,y);
        if(!double.IsNaN(w))element.Width=w;
        if(!double.IsNaN(h))element.Height=h;
        target.Children.Add(element);
        return element;
    }
    T Place<T>(T e,double x,double y,double w=double.NaN,double h=double.NaN) where T:FrameworkElement =>
        At(scene,e,x,y,w,h);
    static Border Box(string color,double radius=0,string edge=Clear,double border=0) =>
        new(){Background=Paint(color),CornerRadius=new CornerRadius(radius),BorderBrush=Paint(edge),BorderThickness=new Thickness(border)};
    static StackPanel Row() => new(){Orientation=Orientation.Horizontal};
    static ScrollViewer Scroll(UIElement child) => new(){Content=child,HorizontalScrollBarVisibility=ScrollBarVisibility.Disabled,
        VerticalScrollBarVisibility=ScrollBarVisibility.Auto,CanContentScroll=false,PanningMode=PanningMode.VerticalOnly};
    static TextBlock Single(string text,double size=18,string color=Ink,bool bold=false)
    {
        var t=Text(text,size,color,bold);t.TextWrapping=TextWrapping.NoWrap;
        t.TextTrimming=TextTrimming.CharacterEllipsis;t.ToolTip=text;return t;
    }
    static UIElement Pad(UIElement item,double x=0,double y=0,double right=0,double bottom=0) =>
        new Border{Child=item,Padding=new Thickness(x,y,right,bottom)};
    static TextBlock Symbol(string glyph,double size=18,string color=Ink) =>
        new(){Text=glyph,FontFamily=new FontFamily("Segoe Fluent Icons, Segoe MDL2 Assets"),FontSize=size,
            Foreground=Paint(color),VerticalAlignment=VerticalAlignment.Center};
    Button Btn(string title,Action? action,string bg=White,string fg=Ink,double size=17)
    {
        var b=new Button{Content=title,FontSize=size,Foreground=Paint(fg),Background=Paint(bg),
            BorderBrush=Paint(bg==Clear?Clear:"#24233754"),HorizontalContentAlignment=HorizontalAlignment.Center};
        AutomationProperties.SetName(b,title);
        if(action!=null)b.Click+=(_,_)=>Safe(action);
        return b;
    }
    Button IconButton(string glyph,string label,Action action,string fg=Ink,double size=17)
    {
        var b=Btn(label,action,Clear,fg,size);
        var row=Row();row.Children.Add(Symbol(glyph,size,fg));row.Children.Add(Pad(Text(label,size,fg),9));
        b.Content=row;b.Padding=new Thickness(10,7,10,7);
        return b;
    }
    BitmapImage Art(string file,int width=0)
    {
        string key=width+":"+file;
        if(images.TryGetValue(key,out var cached)){recent.Remove(key);recent.AddLast(key);return cached;}
        using var input=File.OpenRead(Paths.Asset(file));
        var data=new BitmapImage();
        data.BeginInit();data.CacheOption=BitmapCacheOption.OnLoad;data.StreamSource=input;
        if(width>0)data.DecodePixelWidth=width;
        data.EndInit();data.Freeze();
        images[key]=data;recent.AddLast(key);
        while(recent.Count>30){images.Remove(recent.First!.Value);recent.RemoveFirst();}
        return data;
    }
    Image Pic(string file,int width=0,Stretch mode=Stretch.UniformToFill) =>
        new(){Source=Art(file,width),Stretch=mode,IsHitTestVisible=false};
    static string Sprite(string id,string pose="normal")=>$"sprites/{id}/{pose}.png";
    Border Avatar(string id,double size)
    {
        var b=Box("#FCEAE2",size);
        b.Width=b.Height=size;b.ClipToBounds=true;
        b.Background=new ImageBrush(Art(Sprite(id),340)){Viewbox=new Rect(.22,.065,.54,.36),
            ViewboxUnits=BrushMappingMode.RelativeToBoundingBox,Stretch=Stretch.UniformToFill};
        return b;
    }
    void Track(string? id)
    {
        if(testing)return;
        music.Volume=Math.Clamp(prefs.Volume,0,1);
        if(prefs.Volume<=0 || id=="none")id=null;
        if(currentTrack==id)return;
        music.Close();currentTrack=id;
        if(id!=null && File.Exists(Paths.Asset($"audio/bgm/{id}.mp3")))
        {
            music.Open(new Uri(Paths.Asset($"audio/bgm/{id}.mp3")));
            music.Play();
        }
    }
    void Notify(string s)
    {
        message.Text=s;
        host.Children[1].Visibility=Visibility.Visible;toastTimer.Stop();toastTimer.Start();
    }
    void Safe(Action a)
    {
        try{a();}
        catch(Exception ex){Fail(ex);}
    }
    void Fail(Exception e)
    {
        StopPlay();
        if(testing)throw new InvalidOperationException("Windows player failure",e);
        MessageBox.Show(this,e.Message,Brand,MessageBoxButton.OK,MessageBoxImage.Warning);
    }
    bool Confirm(string question) => !testing && MessageBox.Show(this,question,Brand,MessageBoxButton.YesNo,
        MessageBoxImage.Question,MessageBoxResult.No)==MessageBoxResult.Yes;
    void Reset(string name,Action? returnTo=null)
    {
        if(screen=="stage")StopPlay();
        screen=name;back=returnTo;
        scene.Children.Clear();
        scene.Background=Paint(Paper);
        host.Children[1].Visibility=Visibility.Hidden;
        Keyboard.ClearFocus();
    }
    void Header(string title,Action returnTo,string exit="返回")
    {
        Reset(title,returnTo);
        Place(Box(Ink),0,0,W,76);
        Place(IconButton("\uE72B",exit,returnTo,White),35,14,154,48);
        var h=Text(title,24,Paper,true);h.TextAlignment=TextAlignment.Center;
        Place(h,310,22,740);
        Place(Pic("ui/logo_mark.png",110),1265,10,56,56);
    }
    void Fade(UIElement element)
    {
        if(!testing && SystemParameters.ClientAreaAnimation)
            element.BeginAnimation(OpacityProperty,new DoubleAnimation(0.2,element.Opacity,TimeSpan.FromMilliseconds(170))
                 {FillBehavior=FillBehavior.Stop});
    }
}
