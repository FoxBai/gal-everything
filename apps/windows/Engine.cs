global using System;
global using System.IO;
global using System.Text.Json;
global using System.Collections.Generic;
global using System.Linq;
global using System.Threading.Tasks;
using Microsoft.Win32.SafeHandles;
using System.Runtime.InteropServices;

namespace GalEverything;

internal static partial class Engine
{
    private const string Dll = "gal_ffi.dll";
    [LibraryImport(Dll)]
    internal static partial nint gal_characters_json();
    [LibraryImport(Dll, StringMarshalling = StringMarshalling.Utf8)]
    internal static partial nint gal_generate_game_json(string request);
    [LibraryImport(Dll, StringMarshalling = StringMarshalling.Utf8)]
    internal static partial nint gal_build_rewrite_jobs_json(string game);
    [LibraryImport(Dll, StringMarshalling = StringMarshalling.Utf8)]
    internal static partial nint gal_local_writer_json(string request);
    [LibraryImport(Dll, StringMarshalling = StringMarshalling.Utf8)]
    internal static partial nint gal_cover_topic(string page);
    [LibraryImport(Dll)]
    internal static partial void gal_cancel_writer();
    [LibraryImport(Dll, StringMarshalling = StringMarshalling.Utf8)]
    internal static partial nint gal_apply_rewrite_json(string game, uint chapter, string text);
    [LibraryImport(Dll, StringMarshalling = StringMarshalling.Utf8)]
    internal static partial nint gal_package_export(string game, string packs, string directory);
    [LibraryImport(Dll, StringMarshalling = StringMarshalling.Utf8)]
    internal static partial nint gal_session_new(string game);
    [LibraryImport(Dll)]
    internal static partial nint gal_session_current_frame_json(Session session);
    [LibraryImport(Dll)]
    internal static partial nint gal_session_step_json(Session session);
    [LibraryImport(Dll)]
    internal static partial nint gal_session_choose_json(Session session, uint choice);
    [LibraryImport(Dll)]
    internal static partial nint gal_session_snapshot_json(Session session);
    [LibraryImport(Dll, StringMarshalling = StringMarshalling.Utf8)]
    internal static partial nint gal_session_restore_json(Session session, string snapshot);
    [LibraryImport(Dll)]
    internal static partial nint gal_session_backlog_json(Session session);
    [LibraryImport(Dll)]
    internal static partial nint gal_session_notes_json(Session session);
    [LibraryImport(Dll)]
    internal static partial nint gal_session_wrong_quizzes_json(Session session);
    [LibraryImport(Dll)]
    internal static partial void gal_string_free(nint value);
    [LibraryImport(Dll)]
    internal static partial void gal_session_free(nint handle);

    internal static string Take(nint value)
    {
        if (value == 0) throw new InvalidDataException("内核无法读取这份数据，原文件已保留。");
        try { return Marshal.PtrToStringUTF8(value) ?? throw new InvalidDataException(); }
        finally { gal_string_free(value); }
    }

    internal static T Decode<T>(nint value) => JsonSerializer.Deserialize<T>(Take(value))!;
    internal static readonly Character[] Cast = Decode<Character[]>(gal_characters_json());
    internal static Character Actor(string id) => Cast.FirstOrDefault(c => c.id == id) ?? Cast[0];
    internal static string Generate(object request) =>
        Take(gal_generate_game_json(JsonSerializer.Serialize(request)));

    internal static void Export(string game, string target, string font, string? path)
    {
        var packs = JsonSerializer.Serialize(new { packs = new[]{Paths.Pack}, font = new { mode = font, path } });
        var error = Take(gal_package_export(game, packs, target));
        if (error.Length != 0) throw new IOException(error);
    }
}

// Session is only mutated on the UI thread. LibraryImport pins the SafeHandle for each call.
internal sealed class Session : SafeHandleZeroOrMinusOneIsInvalid
{
    internal Session(string game) : base(true)
    {
        SetHandle(Engine.gal_session_new(game));
        if (IsInvalid) throw new InvalidDataException("无法打开此作品。");
    }
    protected override bool ReleaseHandle() { Engine.gal_session_free(handle); return true; }
    internal Frame Current() => Engine.Decode<Frame>(Engine.gal_session_current_frame_json(this));
    internal Frame Advance(int? option = null) => Engine.Decode<Frame>(option is int i ?
        Engine.gal_session_choose_json(this, checked((uint)i)) : Engine.gal_session_step_json(this));
    internal string Snapshot() => Engine.Take(Engine.gal_session_snapshot_json(this));
    internal Frame Restore(string snapshot) => Engine.Decode<Frame>(Engine.gal_session_restore_json(this,snapshot));
    internal List<Note> Notes() => Engine.Decode<List<Note>>(Engine.gal_session_notes_json(this));
    internal List<Wrong> Mistakes() => Engine.Decode<List<Wrong>>(Engine.gal_session_wrong_quizzes_json(this));
    internal List<Line> Backlog() => Engine.Decode<List<Line>>(Engine.gal_session_backlog_json(this));
}

internal record Character(string id, string name, string archetype, string grade, int height_cm,
    double height_scale, string theme_hex, string role_label, string tagline, bool romanceable,
    string ending_title, string ending_cg);
internal record Speaker(string @char, string expr, string pos, bool speaking);
internal record Cue(string id, int page, string excerpt);
internal record Toast(string name, int delta, int total);
internal record Ending(string kind, string title, string subtitle, string cg_id, string[] epilogue,
    double accuracy, int correct, int wrong);
internal record Prompt(string kind, string? title, string? subtitle, string? speaker_name, string? @char,
    string? text, string? content, int page, string? question, string? prompt, string[]? options,
    bool is_boss, Ending? result);
internal record Frame(string bg, string bgm, Speaker[] chars, string? active_cg, string? effect,
    Toast? affection_toast, int chapter_index, int? chapter_source_page, Cue? source_cue,
    int chapter_count, string chapter_title, double progress_ratio, Prompt prompt,
    Dictionary<string,int> affection, int notes_count, int wrong_count, bool finished)
{
    internal int Page => source_cue?.page ?? (prompt.page > 0 ? prompt.page : chapter_source_page ?? 1);
    internal bool Interactive => prompt.kind is "choice" or "quiz";
}
internal record Note(string title, string content, string chapter_title, int page);
internal record Wrong(string id, string chapter_title, string question, string[] options,
    int answer, int chosen, string explain, int page);
internal record Line(string speaker_name, string text);
internal record RewriteJob(uint chapter_index, string chapter_title, string system_prompt, string user_prompt, JsonElement[] lines);
internal record WriterReply(string? text, string? error);
