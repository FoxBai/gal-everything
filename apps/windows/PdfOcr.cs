using System.Runtime.CompilerServices;
using System.Runtime.InteropServices.WindowsRuntime;
using System.Text;
using System.Threading;
using Windows.Graphics.Imaging;
using Windows.Media.Ocr;

namespace GalEverything;

internal static class PdfOcr
{
    [ModuleInitializer]
    internal static void Register() => Materials.OcrPage = RecognizePageAsync;

    internal static bool IsAvailable => CreateEngine() != null;

    static OcrEngine? CreateEngine()
    {
        try
        {
            var available = OcrEngine.AvailableRecognizerLanguages;
            var preferred = available.FirstOrDefault(l =>
                    l.LanguageTag.StartsWith("zh-Hans", StringComparison.OrdinalIgnoreCase))
                ?? available.FirstOrDefault(l =>
                    l.LanguageTag.StartsWith("zh", StringComparison.OrdinalIgnoreCase));
            if (preferred != null)
            {
                var zh = OcrEngine.TryCreateFromLanguage(preferred);
                if (zh != null) return zh;
            }
            var profile = OcrEngine.TryCreateFromUserProfileLanguages();
            if (profile != null) return profile;
            foreach (var lang in available)
            {
                var fallback = OcrEngine.TryCreateFromLanguage(lang);
                if (fallback != null) return fallback;
            }
            return null;
        }
        catch
        {
            return null;
        }
    }

    internal static async Task<(string Text, List<PageLine> Lines)?> RecognizePageAsync(
        string pdfPath, int pageNumber, CancellationToken token)
    {
        token.ThrowIfCancellationRequested();
        var engine = CreateEngine();
        if (engine == null) return null;
        try
        {
            int maxDim = (int)Math.Min(2000u, OcrEngine.MaxImageDimension);
            var (pixels, width, height) = PdfRenderer.RenderBgra(pdfPath, pageNumber, maxDim);
            token.ThrowIfCancellationRequested();
            using var bitmap = SoftwareBitmap.CreateCopyFromBuffer(
                pixels.AsBuffer(),
                BitmapPixelFormat.Bgra8,
                width,
                height,
                BitmapAlphaMode.Ignore
            );
            var result = await engine.RecognizeAsync(bitmap).AsTask(token);
            var rawLines = new List<(string Text, double Height)>();
            foreach (var line in result.Lines)
            {
                string cleaned = NormalizeLine(line.Text);
                if (cleaned.Length == 0) continue;
                double lineHeight = line.Words.Count > 0 ? line.Words.Max(w => w.BoundingRect.Height) : 0;
                rawLines.Add((cleaned, lineHeight));
            }
            if (rawLines.Count == 0) return null;

            var positiveHeights = rawLines.Where(l => l.Height > 0).Select(l => l.Height).Order().ToList();
            double median = positiveHeights.Count == 0 ? 0 : positiveHeights[positiveHeights.Count / 2];

            var lines = rawLines.Select(l => new PageLine(
                l.Text,
                median > 0 && l.Height > 0 ? (float)(l.Height / median) : null
            )).ToList();
            string text = string.Join("\n", lines.Select(l => l.text));
            return (text, lines);
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            return null;
        }
    }

    internal static string NormalizeLine(string raw)
    {
        if (string.IsNullOrWhiteSpace(raw)) return "";
        var runes = raw.Trim().EnumerateRunes().ToList();
        var sb = new StringBuilder(raw.Length);
        int i = 0;
        while (i < runes.Count)
        {
            if (Rune.IsWhiteSpace(runes[i]))
            {
                int prev = i - 1;
                while (i < runes.Count && Rune.IsWhiteSpace(runes[i])) i++;
                if (prev >= 0 && i < runes.Count && !(IsCjk(runes[prev]) && IsCjk(runes[i])))
                    sb.Append(' ');
            }
            else
            {
                sb.Append(runes[i].ToString());
                i++;
            }
        }
        return sb.ToString();
    }

    static bool IsCjk(Rune r)
    {
        int v = r.Value;
        return (v >= 0x4E00 && v <= 0x9FFF)
            || (v >= 0x3400 && v <= 0x4DBF)
            || (v >= 0x3000 && v <= 0x303F)
            || (v >= 0xFF00 && v <= 0xFFEF);
    }
}
