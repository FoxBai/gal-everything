use gal_core::exporter::{export_renpy, export_webgal};
use gal_core::generate_game;
use gal_core::model::{GenerateRequest, PageInput, StoryStyle};
use std::env;
use std::fs;
use std::path::{Path, PathBuf};

fn main() {
    let args: Vec<String> = env::args().collect();
    if args.len() < 2 || args.iter().any(|a| a == "-h" || a == "--help") {
        print_usage();
        return;
    }

    let input_path = PathBuf::from(&args[1]);
    let mut out_dir = PathBuf::from("out");
    let mut heroine = "chinatsu".to_string();
    let mut player = "悠真".to_string();
    let mut style = StoryStyle::Daily;
    let mut max_chapters = 10usize;

    let mut i = 2;
    while i < args.len() {
        match args[i].as_str() {
            "-o" | "--out" if i + 1 < args.len() => {
                out_dir = PathBuf::from(&args[i + 1]);
                i += 2;
            }
            "--heroine" if i + 1 < args.len() => {
                heroine = args[i + 1].clone();
                i += 2;
            }
            "--player" if i + 1 < args.len() => {
                player = args[i + 1].clone();
                i += 2;
            }
            "--style" if i + 1 < args.len() => {
                style = match args[i + 1].as_str() {
                    "romcom" => StoryStyle::Romcom,
                    "hotblood" => StoryStyle::Hotblood,
                    "mystery" => StoryStyle::Mystery,
                    _ => StoryStyle::Daily,
                };
                i += 2;
            }
            "--max-chapters" if i + 1 < args.len() => {
                max_chapters = args[i + 1].parse().unwrap_or(10);
                i += 2;
            }
            _ => i += 1,
        }
    }

    let pages = match read_input_pages(&input_path) {
        Ok(p) => p,
        Err(e) => {
            eprintln!("读取文件失败: {}", e);
            std::process::exit(1);
        }
    };

    let source_name = input_path
        .file_name()
        .and_then(|n| n.to_str())
        .unwrap_or("document")
        .to_string();
    let title = input_path
        .file_stem()
        .and_then(|n| n.to_str())
        .unwrap_or("学习课题")
        .to_string();

    let game = generate_game(GenerateRequest {
        title: title.clone(),
        source_name,
        player_name: player,
        heroine,
        style,
        max_chapters,
        pages,
    });

    if let Err(e) = fs::create_dir_all(&out_dir) {
        eprintln!("创建输出目录失败: {}", e);
        std::process::exit(1);
    }

    // 1. 写出 Game IR JSON
    let json_path = out_dir.join("game.json");
    let json_str = serde_json::to_string_pretty(&game).unwrap();
    fs::write(&json_path, json_str).unwrap();

    // 2. 导出 WebGAL 工程
    let webgal_dir = out_dir.join("webgal");
    for (rel, content) in export_webgal(&game) {
        let p = webgal_dir.join(rel);
        if let Some(parent) = p.parent() {
            let _ = fs::create_dir_all(parent);
        }
        fs::write(p, content).unwrap();
    }

    // 3. 导出 Ren'Py 脚本
    let renpy_path = out_dir.join("renpy_script.rpy");
    fs::write(&renpy_path, export_renpy(&game)).unwrap();

    println!("✅ 已生成 Galgame 剧本：《{}》", game.title);
    println!("   主攻女主: {} | 章节数: {} | 总页数: {}", game.heroine, game.chapters.len(), game.total_pages);
    println!("   - 剧本 IR : {}", json_path.display());
    println!("   - WebGAL  : {}", webgal_dir.display());
    println!("   - Ren'Py  : {}", renpy_path.display());
}

fn read_input_pages(path: &Path) -> Result<Vec<PageInput>, String> {
    let ext = path
        .extension()
        .and_then(|e| e.to_str())
        .unwrap_or("")
        .to_lowercase();

    if ext == "pdf" {
        extract_pdf_pages(path)
    } else {
        let text = fs::read_to_string(path).map_err(|e| format!("{}", e))?;
        Ok(vec![PageInput {
            page_number: 1,
            text,
            lines: Vec::new(),
        }])
    }
}

fn extract_pdf_pages(path: &Path) -> Result<Vec<PageInput>, String> {
    // 1. 在 macOS 上优先调用系统原生 PDFKit（完美支持中文 CJK 字体）
    #[cfg(target_os = "macos")]
    {
        if let Ok(pages) = extract_pdf_via_macos_pdfkit(path) {
            if pages.iter().any(|p| !p.text.trim().is_empty()) {
                return Ok(pages);
            }
        }
    }

    // 2. 跨平台纯 Rust 兜底：解压 PDF FlateDecode 流并提取括号文本串
    let bytes = fs::read(path).map_err(|e| format!("读取 PDF 失败: {}", e))?;
    let text = extract_pdf_text_fallback(&bytes);
    if text.trim().is_empty() {
        return Err("未能从该 PDF 提取到文本（可能是扫描图片 PDF 或加密文档）".to_string());
    }
    Ok(vec![PageInput {
        page_number: 1,
        text,
        lines: Vec::new(),
    }])
}

#[cfg(target_os = "macos")]
fn extract_pdf_via_macos_pdfkit(path: &Path) -> Result<Vec<PageInput>, String> {
    use std::process::Command;

    let swift_code = r#"
import Foundation
import PDFKit
let args = CommandLine.arguments
guard args.count > 1, let doc = PDFDocument(url: URL(fileURLWithPath: args[1])) else { exit(1) }
var out: [[String: Any]] = []
for i in 0..<doc.pageCount {
    let text = doc.page(at: i)?.string ?? ""
    out.append(["page_number": i + 1, "text": text, "lines": []])
}
let data = try JSONSerialization.data(withJSONObject: out)
FileHandle.standardOutput.write(data)
"#;

    let output = Command::new("/usr/bin/swift")
        .arg("-e")
        .arg(swift_code)
        .arg(path)
        .output()
        .map_err(|e| format!("{}", e))?;

    if !output.status.success() {
        return Err("PDFKit 提取失败".to_string());
    }
    serde_json::from_slice::<Vec<PageInput>>(&output.stdout).map_err(|e| format!("{}", e))
}

fn extract_pdf_text_fallback(data: &[u8]) -> String {
    use flate2::read::ZlibDecoder;
    use std::io::Read;

    let mut out = String::new();
    let mut pos = 0;
    while let Some(idx) = find_subslice(&data[pos..], b"stream") {
        let mut s = pos + idx + 6;
        if s < data.len() && data[s] == b'\r' {
            s += 1;
        }
        if s < data.len() && data[s] == b'\n' {
            s += 1;
        }
        let Some(end_rel) = find_subslice(&data[s..], b"endstream") else {
            break;
        };
        let stream_bytes = &data[s..s + end_rel];
        let mut dec = ZlibDecoder::new(stream_bytes);
        let mut decoded = Vec::new();
        let content = if dec.read_to_end(&mut decoded).is_ok() && !decoded.is_empty() {
            decoded
        } else {
            stream_bytes.to_vec()
        };
        collect_pdf_literal_strings(&content, &mut out);
        pos = s + end_rel + 9;
    }
    out
}

fn find_subslice(hay: &[u8], needle: &[u8]) -> Option<usize> {
    hay.windows(needle.len()).position(|w| w == needle)
}

fn collect_pdf_literal_strings(bytes: &[u8], out: &mut String) {
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'(' {
            i += 1;
            let mut buf = Vec::new();
            let mut depth = 1usize;
            while i < bytes.len() && depth > 0 {
                match bytes[i] {
                    b'\\' if i + 1 < bytes.len() => {
                        buf.push(bytes[i + 1]);
                        i += 2;
                    }
                    b'(' => {
                        depth += 1;
                        buf.push(b'(');
                        i += 1;
                    }
                    b')' => {
                        depth -= 1;
                        if depth > 0 {
                            buf.push(b')');
                        }
                        i += 1;
                    }
                    b => {
                        buf.push(b);
                        i += 1;
                    }
                }
            }
            if let Ok(s) = String::from_utf8(buf) {
                if s.chars().any(|c| !c.is_control()) {
                    out.push_str(&s);
                    out.push('\n');
                }
            }
        } else {
            i += 1;
        }
    }
}

fn print_usage() {
    println!("Gal Everything CLI (gal-core)");
    println!("用法: gal-cli <input.pdf|md|txt> [选项]");
    println!("选项:");
    println!("  -o, --out <DIR>         输出目录（默认 ./out）");
    println!("  --heroine <ID>          主攻女主: chinatsu | reika | mio | shiori | hina | rena");
    println!("  --player <NAME>         主角名（默认 悠真）");
    println!("  --style <STYLE>         风格: daily | romcom | hotblood | mystery");
    println!("  --max-chapters <N>      最大章节数（默认 10）");
}
