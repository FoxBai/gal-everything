using Windows.Data.Pdf;
using Windows.Storage;
using Windows.Storage.Streams;

namespace GalEverything;

internal sealed partial class Player
{
    readonly Dictionary<(string,int,int),BitmapImage> previews=new();
    readonly Dictionary<string,int> pageCounts=new();
    internal Task? PreviewTask {get;private set;}
    async Task<BitmapImage> PageImage(string path,int number,int width)
    {
        if(previews.TryGetValue((path,number,width),out var cached))return cached;
        var file=await StorageFile.GetFileFromPathAsync(path);
        using var input=await file.OpenReadAsync();
        var doc=await PdfDocument.LoadFromStreamAsync(input);
        pageCounts[path]=(int)doc.PageCount;
        using var page=doc.GetPage((uint)Math.Clamp(number-1,0,doc.PageCount-1));
        using var stream=new InMemoryRandomAccessStream();
        double ratio=page.Size.Height/Math.Max(1,page.Size.Width);
        uint pixels=(uint)Math.Clamp(Math.Min(width,3600/ratio),1,3000);
        await page.RenderToStreamAsync(stream,new PdfPageRenderOptions{DestinationWidth=pixels});
        stream.Seek(0);
        using var source=stream.AsStreamForRead();
        var result=new BitmapImage();
        result.BeginInit();result.CacheOption=BitmapCacheOption.OnLoad;result.StreamSource=source;
        result.EndInit();result.Freeze();
        if(previews.Count>=5)previews.Remove(previews.Keys.First());
        previews[(path,number,width)]=result;
        return result;
    }
    void Inset(int number,bool compact)
    {
        double height=compact?470:631;
        var shell=Box("#F0101B35",14,"#91FFFFFF",1);
        var panel=new Canvas();shell.Child=panel;
        Place(shell,42,compact?91:138,567,height);
        At(panel,Text($"资料原件    /    P. {number}",16,White,true),17,12);
        At(panel,Symbol("\uE8A7",18,White),522,16);
        var page=At(panel,new Image{Stretch=Stretch.Uniform},12,46,541,height-61);
        var status=At(panel,Text("正在载入原件…",16,White),25,69,503);
        shell.Cursor=Cursors.Hand;
        shell.MouseLeftButtonUp+=(_,e)=>{e.Handled=true;Reader(number);};
        PreviewTask=Load();
        async Task Load()
        {
            try{page.Source=await PageImage(entry!.Pdf,number,1070);status.Visibility=Visibility.Hidden;}
            catch(Exception ex){status.Text="无法载入原页。"+ex.Message;if(testing)throw;}
        }
    }
    internal void Reader(int number,Action? close=null)
    {
        if(entry==null || !File.Exists(entry.Pdf)){Notify("这个作品没有 PDF 原件。");return;}
        string path=entry.Pdf;
        Header("资料原件",close??Stage,close==null?"返回剧情":"返回手账");
        double zoom=1;
        int page=Math.Max(1,number);
        int generation=0;
        var label=Place(Text("",18,Muted,true),182,111,168);
        var pageView=new Image{Stretch=Stretch.Uniform,HorizontalAlignment=HorizontalAlignment.Center};
        var scroller=Place(Scroll(pageView),32,164,1296,643);
        scroller.HorizontalScrollBarVisibility=ScrollBarVisibility.Auto;
        scroller.Background=Paint("#E2E6EF");
        var prev=Place(Btn("上一页",null),41,94,124,53);
        var next=Place(Btn("下一页",null),343,94,124,53);
        prev.Click+=(_,_)=>{if(page>1){page--;Refresh();}};
        next.Click+=(_,_)=>{page++;Refresh();};
        Place(Btn("缩小",()=>{zoom=Math.Max(1,zoom/1.5);Refresh();}),886,94,110,53);
        Place(Btn("适合页面",()=>{zoom=1;Refresh();}),1006,94,162,53);
        Place(Btn("放大",()=>{zoom=Math.Min(6,zoom*1.5);Refresh();}),1178,94,139,53);
        void Refresh() => PreviewTask=Draw(++generation,page,zoom);
        async Task Draw(int job,int n,double scale)
        {
            try
            {
                prev.IsEnabled=next.IsEnabled=false;
                label.Text="载入中…";
                var bitmap=await PageImage(path,n,scale==1?1300:2700);
                if(job!=generation)return;
                double aspect=(double)bitmap.PixelWidth/bitmap.PixelHeight;
                pageView.Width=Math.Min(619*aspect,1255)*scale;
                pageView.Height=pageView.Width/aspect;
                pageView.Source=bitmap;
                scroller.ScrollToTop();scroller.ScrollToHorizontalOffset(0);
                label.Text=$"第 {n} / {pageCounts[path]} 页";
                prev.IsEnabled=page>1;next.IsEnabled=page<pageCounts[path];
            }
            catch(Exception ex){label.Text="读取失败";if(testing)throw;if(scene.Children.Contains(label))Notify(ex.Message);}
        }
        Refresh();
    }
}
