using Windows.Data.Pdf;
using Windows.Storage;
using Windows.Storage.Streams;

namespace GalEverything;

// Fractions relative to the rendered page, independent of monitor DPI or PDF scale.
internal record PageCrop(double X,double Y,double Width,double Height)
{
    internal BitmapSource Apply(BitmapSource source)
    {
        int w=source.PixelWidth,h=source.PixelHeight;
        int x=Math.Clamp((int)(w*X),0,w-1),y=Math.Clamp((int)(h*Y),0,h-1);
        var rect=new Int32Rect(x,y,Math.Clamp((int)Math.Ceiling(w*Width),1,w-x),
                                    Math.Clamp((int)Math.Ceiling(h*Height),1,h-y));
        var crop=new CroppedBitmap(source,rect);crop.Freeze();return crop;
    }
}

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
    string PageKey(int number)=>frame?.source_cue is Cue cue && cue.page==number
        ? $"{number}/{cue.id}" : $"{number}";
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
        var project=entry!;
        var key=PageKey(number);
        PreviewTask=Load();
        async Task Load()
        {
            try
            {
                bool hasCrop=project.Crops.TryGetValue(key,out var crop);
                var bitmap=await PageImage(project.Pdf,number,hasCrop?2700:1070);
                page.Source=crop?.Apply(bitmap)??bitmap;
                status.Visibility=Visibility.Hidden;
            }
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
        var save=Place(Btn("保存当前取景",()=>{
            double w=pageView.ActualWidth,h=pageView.ActualHeight;
            if(w<=0 || h<=0)return;
            entry.Crops[PageKey(page)]=new PageCrop(scroller.HorizontalOffset/w,scroller.VerticalOffset/h,
                Math.Min(1,scroller.ViewportWidth/w),Math.Min(1,scroller.ViewportHeight/h));
            entry.Save();Notify("已将当前取景用于剧情预览。");
        },Ink,White),502,94,180,53);
        var reset=Place(Btn("恢复整页",()=>{
            entry.Crops.Remove(PageKey(page));entry.Save();Notify("已恢复整页预览。");
        }),695,94,145,53);
        Place(Btn("缩小",()=>{zoom=Math.Max(1,zoom/1.5);Refresh();}),886,94,110,53);
        Place(Btn("适合页面",()=>{zoom=1;Refresh();}),1006,94,162,53);
        Place(Btn("放大",()=>{zoom=Math.Min(6,zoom*1.5);Refresh();}),1178,94,139,53);
        void Refresh() => PreviewTask=Draw(++generation,page,zoom);
        async Task Draw(int job,int n,double scale)
        {
            try
            {
                prev.IsEnabled=next.IsEnabled=save.IsEnabled=reset.IsEnabled=false;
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
                save.IsEnabled=reset.IsEnabled=true;
            }
            catch(Exception ex){label.Text="读取失败";if(testing)throw;if(scene.Children.Contains(label))Notify(ex.Message);}
        }
        // Register paging after every control updated by Draw has been initialized.
        prev.Click+=(_,_)=>{if(page>1){page--;Refresh();}};
        next.Click+=(_,_)=>{page++;Refresh();};
        Refresh();
    }
}
