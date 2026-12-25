using System.IO.MemoryMappedFiles;
using System.Runtime.InteropServices;

namespace GalEverything;

// PDFium calls must be serialized. A mapping keeps large documents off the managed heap
// and supports Unicode file names without relying on the process ANSI code page.
internal static partial class PdfRenderer
{
    const string Dll="pdfium";
    static readonly object Gate=new();
    [LibraryImport(Dll)] private static partial void FPDF_InitLibrary();
    [LibraryImport(Dll)] private static partial void FPDF_DestroyLibrary();
    [LibraryImport(Dll)] private static partial nint FPDF_LoadMemDocument64(nint data,nuint length,nint password);
    [LibraryImport(Dll)] private static partial int FPDF_GetPageCount(nint doc);
    [LibraryImport(Dll)] private static partial nint FPDF_LoadPage(nint doc,int index);
    [LibraryImport(Dll)] private static partial float FPDF_GetPageWidthF(nint page);
    [LibraryImport(Dll)] private static partial float FPDF_GetPageHeightF(nint page);
    [LibraryImport(Dll)] private static partial nint FPDFBitmap_Create(int width,int height,int alpha);
    [LibraryImport(Dll)] private static partial void FPDFBitmap_FillRect(nint bitmap,int x,int y,int w,int h,uint color);
    [LibraryImport(Dll)] private static partial void FPDF_RenderPageBitmap(nint bitmap,nint page,int x,int y,int w,int h,int rotation,int flags);
    [LibraryImport(Dll)] private static partial int FPDFBitmap_GetStride(nint bitmap);
    [LibraryImport(Dll)] private static partial nint FPDFBitmap_GetBuffer(nint bitmap);
    [LibraryImport(Dll)] private static partial void FPDFBitmap_Destroy(nint bitmap);
    [LibraryImport(Dll)] private static partial void FPDF_ClosePage(nint page);
    [LibraryImport(Dll)] private static partial void FPDF_CloseDocument(nint doc);

    internal static unsafe (BitmapSource Image,int Count) Render(string path,int number,int maxWidth)
    {
        lock(Gate)
        {
            using var map=MemoryMappedFile.CreateFromFile(path,FileMode.Open,null,0,MemoryMappedFileAccess.Read);
            using var view=map.CreateViewAccessor(0,0,MemoryMappedFileAccess.Read);
            byte* data=null;
            FPDF_InitLibrary();
            nint doc=0,page=0,bitmap=0;
            try
            {
                view.SafeMemoryMappedViewHandle.AcquirePointer(ref data);
                doc=FPDF_LoadMemDocument64((nint)data,(nuint)view.Capacity,0);
                if(doc==0)throw new InvalidDataException("PDF 已损坏或受密码保护。");
                int count=FPDF_GetPageCount(doc);
                page=FPDF_LoadPage(doc,number-1);
                if(page==0)throw new InvalidDataException("没有找到原件中的这一页。");
                double aspect=FPDF_GetPageHeightF(page)/FPDF_GetPageWidthF(page);
                if(!double.IsFinite(aspect) || aspect<=0)throw new InvalidDataException("无效的页面大小。");
                int width=(int)Math.Clamp(Math.Min(maxWidth,3600/aspect),1,3000);
                int height=(int)Math.Clamp(Math.Round(width*aspect),1,3600);
                bitmap=FPDFBitmap_Create(width,height,0);
                if(bitmap==0)throw new InvalidOperationException("页面过大，无法创建预览。");
                FPDFBitmap_FillRect(bitmap,0,0,width,height,0xffffffff);
                FPDF_RenderPageBitmap(bitmap,page,0,0,width,height,0,1);
                int stride=FPDFBitmap_GetStride(bitmap);
                var image=BitmapSource.Create(width,height,96,96,PixelFormats.Bgr32,null,
                    FPDFBitmap_GetBuffer(bitmap),checked(stride*height),stride);
                image.Freeze();
                return (image,count);
            }
            finally
            {
                if(bitmap!=0)FPDFBitmap_Destroy(bitmap);
                if(page!=0)FPDF_ClosePage(page);
                if(doc!=0)FPDF_CloseDocument(doc);
                if(data!=null)view.SafeMemoryMappedViewHandle.ReleasePointer();
                FPDF_DestroyLibrary();
            }
        }
    }

    internal static unsafe (byte[] Pixels,int Width,int Height) RenderBgra(string path,int number,int maxDimension)
    {
        lock(Gate)
        {
            using var map=MemoryMappedFile.CreateFromFile(path,FileMode.Open,null,0,MemoryMappedFileAccess.Read);
            using var view=map.CreateViewAccessor(0,0,MemoryMappedFileAccess.Read);
            byte* data=null;
            FPDF_InitLibrary();
            nint doc=0,page=0,bitmap=0;
            try
            {
                view.SafeMemoryMappedViewHandle.AcquirePointer(ref data);
                doc=FPDF_LoadMemDocument64((nint)data,(nuint)view.Capacity,0);
                if(doc==0)throw new InvalidDataException("PDF 已损坏或受密码保护。");
                page=FPDF_LoadPage(doc,number-1);
                if(page==0)throw new InvalidDataException("没有找到原件中的这一页。");
                float widthF=FPDF_GetPageWidthF(page),heightF=FPDF_GetPageHeightF(page);
                double aspect=heightF/widthF;
                if(!double.IsFinite(aspect) || aspect<=0)throw new InvalidDataException("无效的页面大小。");
                double targetLong=Math.Clamp(Math.Max(widthF,heightF)*2.5,600,maxDimension);
                int width,height;
                if(aspect>=1.0)
                {
                    height=Math.Clamp((int)Math.Round(targetLong),1,maxDimension);
                    width=Math.Clamp((int)Math.Round(height/aspect),1,maxDimension);
                }
                else
                {
                    width=Math.Clamp((int)Math.Round(targetLong),1,maxDimension);
                    height=Math.Clamp((int)Math.Round(width*aspect),1,maxDimension);
                }
                bitmap=FPDFBitmap_Create(width,height,0);
                if(bitmap==0)throw new InvalidOperationException("页面过大，无法进行文字识别。");
                FPDFBitmap_FillRect(bitmap,0,0,width,height,0xffffffff);
                FPDF_RenderPageBitmap(bitmap,page,0,0,width,height,0,1);
                int stride=FPDFBitmap_GetStride(bitmap);
                int rowBytes=checked(width*4);
                var pixels=new byte[checked(rowBytes*height)];
                byte* src=(byte*)FPDFBitmap_GetBuffer(bitmap);
                fixed(byte* dst=pixels)
                {
                    for(int y=0;y<height;y++)
                        Buffer.MemoryCopy(src+(long)y*stride,dst+(long)y*rowBytes,rowBytes,rowBytes);
                }
                return (pixels,width,height);
            }
            finally
            {
                if(bitmap!=0)FPDFBitmap_Destroy(bitmap);
                if(page!=0)FPDF_ClosePage(page);
                if(doc!=0)FPDF_CloseDocument(doc);
                if(data!=null)view.SafeMemoryMappedViewHandle.ReleasePointer();
                FPDF_DestroyLibrary();
            }
        }
    }
}
