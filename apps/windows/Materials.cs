using System.Diagnostics;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text.RegularExpressions;
using System.Text;
using System.Threading;
using UglyToad.PdfPig.DocumentLayoutAnalysis.TextExtractor;

namespace GalEverything;

internal record PageLine(string text, float? font_scale);
internal record PageInput(int page_number, string text, List<PageLine> lines)
{
    internal PageInput(int page_number, string text) : this(page_number, text, []) {}
}
internal record Cloud(string Endpoint, string Model, string Key, string Provider="api",string Executable="",
    Func<string,string,string?>? Exchange=null,Action<string>? Progress=null,Func<string,bool>? UseOriginal=null);
internal record Material(string Source, string Title, List<PageInput> Pages, string? Pdf);
internal static class Materials
{
    internal static Func<string, int, CancellationToken, Task<(string Text, List<PageLine> Lines)?>>? OcrPage;
    private const int OcrCharThreshold = 15;
    internal static readonly string[] Styles = ["daily","romcom","hotblood","mystery"];
    internal static readonly string[] StyleNames = ["学园日常","恋爱喜剧","热血挑战","推理悬疑"];
    internal const string Filter = "学习资料|*.txt;*.md;*.markdown;*.pdf;*.doc;*.docx;*.ppt;*.pptx;*.xls;*.xlsx;*.odt;*.odp;*.ods";
    internal static Material Demo => new("demo_calculus.md", "高等数学 · 微积分速通（试玩）", [new(1, """
        # 第一章 极限与连续

        极限是指当自变量趋近于某一定值时，函数值无限接近于某一确定常数的过程。
        连续性：函数在某一点的极限值等于该点的函数值。
        lim(x->0) sin(x)/x = 1
        例如：当 x 趋近于 0 时，sin(x)/x 无限接近 1，这被称为第一重要极限。
        注意：函数在某点有极限，并不一定意味着函数在该点有定义，更不意味着连续！

        # 第二章 导数与微分

        导数定义为函数增量与自变量增量之比在自变量增量趋近于零时的极限。
        微分是指函数改变量的线性主部，用 dy = f'(x)dx 表示。
        dy = f'(x) dx
        复合函数求导步骤：
        - 识别外层函数与内层函数
        - 分别对每一层求导
        - 将各层导数相乘（链式法则）
        例如：对 sin(2x) 求导时，外层导数为 cos(2x)，内层导数为 2，结果为 2cos(2x)。
        注意：可导一定连续，但连续不一定可导（例如绝对值函数 |x| 在原点处连续但不可导）。
        """)], null);

    internal static async Task<Material> Read(string path, string work, int style, CancellationToken token, Action<string>? progress = null)
    {
        string extension = Path.GetExtension(path).ToLowerInvariant();
        string? pdf = null;
        var pages = new List<PageInput>();
        switch (extension)
        {
            case ".txt": case ".md": case ".markdown":
                string text;
                try { text = await File.ReadAllTextAsync(path,new UTF8Encoding(false,true),token); }
                catch (DecoderFallbackException)
                {
                    Encoding.RegisterProvider(CodePagesEncodingProvider.Instance);
                    text = await File.ReadAllTextAsync(path,Encoding.GetEncoding(54936),token);
                }
                pages.AddRange(text.Split('\f').Select((p,i)=>new PageInput(i+1,p)));
                break;
            case ".pdf":
                pdf = Path.Combine(work,"source.pdf");
                File.Copy(path,pdf,true);
                break;
            case ".doc": case ".docx": case ".ppt": case ".pptx": case ".xls": case ".xlsx":
            case ".ods": case ".odt": case ".odp":
                pdf = await OfficePdf(path,work,token);
                break;
            default: throw new InvalidDataException("支持 PDF、Markdown、TXT 和 Office 文档。");
        }
        if (pdf != null)
        {
            using var doc = UglyToad.PdfPig.PdfDocument.Open(pdf);
            int pageCount = doc.NumberOfPages;
            foreach (var page in doc.GetPages())
            {
                token.ThrowIfCancellationRequested();
                // An empty page is still a page. Never re-number material after an illustration.
                string pageText = ContentOrderTextExtractor.GetText(page);
                var pageLines = ExtractLines(page, pageText);
                int existingVisible = CountVisibleChars(pageText);
                if (existingVisible < OcrCharThreshold && OcrPage != null)
                {
                    progress?.Invoke($"正在识别扫描页 {page.Number} / {pageCount}…");
                    var ocr = await OcrPage(pdf, page.Number, token);
                    if (ocr != null && CountVisibleChars(ocr.Value.Text) > existingVisible)
                    {
                        pageText = ocr.Value.Text;
                        pageLines = ocr.Value.Lines;
                    }
                }
                pages.Add(new PageInput(page.Number, pageText, pageLines));
            }
        }
        // For image-only PDFs the shared core provides a guided page-reading route.
        if (pages.Count==0 || (pdf==null && !pages.Any(p=>!string.IsNullOrWhiteSpace(p.text))))
            throw new InvalidDataException("这份资料没有可阅读的内容。");
        var lines = pages.SelectMany(p=>p.text.Split('\n')).Select(s=>s.Trim().TrimStart('#','*',' ').Trim())
            .Where(s=>s.Length>=2 && !Regex.IsMatch(s,@"^\d+$")).Take(40).ToList();
        string first = lines.FirstOrDefault(s=>s.Length<=30) ?? lines.FirstOrDefault() ?? Path.GetFileNameWithoutExtension(path);
        first = Regex.Replace(first,@"^第[一二三四五六七八九十0-9]+[章讲节]\s*", "").Trim();
        first = first.Split(new[]{'：','。','！','？','，','\r'},2)[0].Trim();
        if (first.Length < 2) first = Path.GetFileNameWithoutExtension(path);
        if (first.Length>24) first = string.Concat(first.EnumerateRunes().Take(24));
        string cover=Engine.Take(Engine.gal_cover_topic(string.Concat(pages[0].text.EnumerateRunes().Take(5000))));
        if(cover.Length>0) first=cover;
        string suffix = new[]{"放课后的约定","心动补习日记","决战期末考","消失的笔记"}[style];
        return new(Path.GetFileName(path), first+" · "+suffix,pages,pdf);
    }

    static int CountVisibleChars(string text)
    {
        int count = 0;
        foreach (var rune in text.EnumerateRunes())
            if (!Rune.IsWhiteSpace(rune)) count++;
        return count;
    }

    static List<PageLine> ExtractLines(UglyToad.PdfPig.Content.Page page, string pageText)
    {
        var lines = new List<PageLine>();
        if (string.IsNullOrWhiteSpace(pageText)) return lines;

        var letters = new List<(string Value, double Size)>();
        var sizes = new List<double>();
        foreach (var letter in page.Letters)
        {
            if (string.IsNullOrWhiteSpace(letter.Value)) continue;
            double size = letter.PointSize > 0 ? letter.PointSize : letter.GlyphRectangle.Height;
            letters.Add((letter.Value, size));
            if (size > 0) sizes.Add(size);
        }
        sizes.Sort();
        double median = sizes.Count == 0 ? 12.0 : sizes[sizes.Count / 2];

        int cursor = 0;
        foreach (string rawLine in pageText.Split('\n'))
        {
            string trimmed = rawLine.Trim();
            if (trimmed.Length == 0) continue;

            double maxSize = 0;
            int pos = 0;
            while (pos < trimmed.Length && cursor < letters.Count)
            {
                if (char.IsWhiteSpace(trimmed[pos])) { pos++; continue; }

                int found = -1;
                int limit = Math.Min(letters.Count, cursor + 8);
                for (int j = cursor; j < limit; j++)
                {
                    string val = letters[j].Value.Trim();
                    if (val.Length > 0 && trimmed.AsSpan(pos).StartsWith(val.AsSpan(), StringComparison.Ordinal))
                    {
                        found = j;
                        break;
                    }
                }
                if (found >= 0)
                {
                    if (letters[found].Size > maxSize) maxSize = letters[found].Size;
                    pos += letters[found].Value.Trim().Length;
                    cursor = found + 1;
                }
                else
                {
                    pos++;
                }
            }

            float? scale = median > 0 && maxSize > 0 ? (float)(maxSize / median) : null;
            lines.Add(new PageLine(trimmed, scale));
        }
        return lines;
    }

    static async Task<string> OfficePdf(string path,string work,CancellationToken token)
    {
        string? app = new[]{Environment.SpecialFolder.ProgramFiles,Environment.SpecialFolder.ProgramFilesX86}
            .Select(f=>Path.Combine(Environment.GetFolderPath(f),"LibreOffice","program","soffice.com"))
            .FirstOrDefault(File.Exists);
        if (app==null) throw new FileNotFoundException("导入 Office 文件需要安装 LibreOffice，也可以将文件另存为 PDF。");
        var start = new ProcessStartInfo(app){UseShellExecute=false,CreateNoWindow=true};
        foreach (var arg in new[]{"-env:UserInstallation="+new Uri(Path.Combine(work,"profile")).AbsoluteUri,
            "--headless","--norestore","--convert-to","pdf","--outdir",work,Path.GetFullPath(path)})
            start.ArgumentList.Add(arg);
        using var process = Process.Start(start) ?? throw new IOException("无法启动 LibreOffice。");
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(token);
        timeout.CancelAfter(TimeSpan.FromMinutes(3));
        try { await process.WaitForExitAsync(timeout.Token); }
        catch(OperationCanceledException)
        {
            if (!process.HasExited) process.Kill(entireProcessTree:true);
            token.ThrowIfCancellationRequested();
            throw new TimeoutException("Office 文档转换超时。");
        }
        string file = Path.Combine(work,Path.GetFileNameWithoutExtension(path)+".pdf");
        if(process.ExitCode!=0 || !File.Exists(file)) throw new IOException("无法转换文档，请尝试另存为 PDF。");
        return file;
    }

    static string Local(Cloud cloud, RewriteJob job, CancellationToken token)
    {
        token.ThrowIfCancellationRequested();
        using var registration=token.Register(Engine.gal_cancel_writer);
        var data=JsonSerializer.Serialize(new {provider=cloud.Provider,executable=cloud.Executable,job});
        var result=Engine.Decode<WriterReply>(Engine.gal_local_writer_json(data));
        token.ThrowIfCancellationRequested();
        return result.text ?? throw new InvalidDataException(result.error ?? "未能读取本机工具的回复。");
    }

    // The same transport handles self-hosted and remote Chat Completions servers.
    internal static async Task<string?> ApiReply(HttpClient client, Cloud cloud, RewriteJob job, CancellationToken token)
    {
        if (!Uri.TryCreate(cloud.Endpoint.Trim().TrimEnd('/')+"/chat/completions",UriKind.Absolute,out var uri)
            || uri.Host.Length==0 || uri.UserInfo.Length!=0 || uri.Query.Length!=0 || uri.Fragment.Length!=0
            || (uri.Scheme!="https" && !(uri.IsLoopback && uri.Scheme=="http")) || string.IsNullOrWhiteSpace(cloud.Model))
            throw new ArgumentException("请填写 HTTPS 接口地址和模型名。本机接口也可以使用 HTTP。");
        var messages=new[]{new{role="system",content=job.system_prompt},new{role="user",content=job.user_prompt}};
        using var request=new HttpRequestMessage(HttpMethod.Post,uri) {
            Content=new StringContent(JsonSerializer.Serialize(new {model=cloud.Model.Trim(),messages}),Encoding.UTF8,"application/json")
        };
        if(!string.IsNullOrWhiteSpace(cloud.Key))
            request.Headers.Authorization=new AuthenticationHeaderValue("Bearer",cloud.Key.Trim());
        using var result=await client.SendAsync(request,token);
        result.EnsureSuccessStatusCode();
        using var json=JsonDocument.Parse(await result.Content.ReadAsStreamAsync(token));
        return json.RootElement.GetProperty("choices")[0].GetProperty("message").GetProperty("content").GetString();
    }

    internal static async Task<string> Rewrite(string game, Cloud cloud, CancellationToken token)
    {
        using var client = new HttpClient(new HttpClientHandler{AllowAutoRedirect=false});
        var jobs = Engine.Decode<RewriteJob[]>(Engine.gal_build_rewrite_jobs_json(game));
        int index=0;
        foreach (var job in jobs)
        {
            token.ThrowIfCancellationRequested();
            string title=$"润色对白  {++index} / {jobs.Length}  ·  {job.chapter_title}";
            cloud.Progress?.Invoke(title);
            try
            {
                string? raw;
                if (cloud.Provider=="manual")
                {
                    raw=cloud.Exchange?.Invoke(title,job.system_prompt+"\n\n"+job.user_prompt);
                    if(raw==null) break;
                }
                else if(cloud.Provider=="api") raw=await ApiReply(client,cloud,job,token);
                else raw=Local(cloud,job,token);
                token.ThrowIfCancellationRequested();
                if(string.IsNullOrWhiteSpace(raw) || raw.Length>2097152)
                    throw new InvalidDataException("请返回本章的 JSON 台词数组。");
                string updated=Engine.Take(Engine.gal_apply_rewrite_json(game,job.chapter_index,raw));
                if(updated==game) throw new InvalidDataException("本章没有可应用的新对白。请检查回复的 JSON 数组和编号。");
                game=updated;
            }
            catch(Exception e) when (e is not OperationCanceledException && cloud.UseOriginal!=null)
            {
                token.ThrowIfCancellationRequested();
                if(cloud.UseOriginal(e.Message)) break;
                throw new OperationCanceledException();
            }
        }
        return game;
    }
}
