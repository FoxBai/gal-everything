use gal_core::exporter::package;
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
    let json = serde_json::to_vec_pretty(&game).unwrap_or_else(|err| {
        eprintln!("剧本序列化失败：{err}");
        std::process::exit(1);
    });
    if let Err(err) = fs::write(&json_path, json) {
        eprintln!("无法写入 {}：{err}", json_path.display());
        std::process::exit(1);
    }

    let mut packs: Vec<PathBuf> = env::var_os("GAL_ASSET_PACK").map(PathBuf::from).into_iter().collect();
    for anchor in [env::current_dir().ok(), env::current_exe().ok()].into_iter().flatten() {
        if let Some(root) = anchor.ancestors().map(|dir| dir.join("assets/pack_default")).find(|p|p.is_dir()) {
            packs.push(root);
        }
    }
    if let Err(err) = package(&game, &packs, &out_dir) {
        eprintln!("导出失败：{err}。可用 GAL_ASSET_PACK 指定资源包。");
        std::process::exit(1);
    }
    let webgal_dir = out_dir.join("webgal");
    let renpy_path = out_dir.join("renpy/game/script.rpy");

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
            if !pages.is_empty() {
                return Ok(pages);
            }
        }
    }

    let input = path.canonicalize().map_err(|e| e.to_string())?;
    let output = std::process::Command::new("pdftotext")
        .args(["-layout", "-enc", "UTF-8"]).arg(input).arg("-").output()
        .map_err(|e| format!("PDF 分页提取需要 Poppler 的 pdftotext：{e}"))?;
    if !output.status.success() { return Err(String::from_utf8_lossy(&output.stderr).into_owned()) }
    let text = String::from_utf8(output.stdout).map_err(|e| e.to_string())?;
    let pages: Vec<_> = text.split_terminator('\x0c').enumerate().map(|(i,text)| PageInput {
        page_number: i+1, text: text.to_owned(), lines: vec![],
    }).collect();
    if pages.is_empty() {return Err("PDF 不含可读取的页面".into())}
    Ok(pages)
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

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pdf_page_numbers_survive_an_image_only_page() {
        let fixture = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures/mixed-pages.pdf");
        let pages = extract_pdf_pages(&fixture).unwrap();
        assert_eq!(pages.iter().map(|p|p.page_number).collect::<Vec<_>>(), vec![1,2,3]);
        assert!(pages[0].text.contains("First source page"));
        assert!(pages[1].text.trim().is_empty());
        assert!(pages[2].text.contains("Third source page"));
    }
}
