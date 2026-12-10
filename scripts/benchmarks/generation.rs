use gal_core::analyze::analyze_document;
use gal_core::model::PageInput;
use std::time::Instant;

fn main() {
    let text = (0..2000).map(|i|format!("# 第{i}节 测量结果\n样本从室温逐步升高后重新冷却。")).collect::<Vec<_>>().join("\n");
    let pages = [PageInput {page_number:1,text,lines:vec![]}];
    let mut times = vec![];
    for _ in 0..7 {
        let start = Instant::now();
        let chapters = analyze_document("Bench", &pages, 8);
        assert_eq!(chapters.len(),8);
        times.push(start.elapsed().as_micros());
    }
    times.sort_unstable();
    println!("GAL_BENCH analyze_2000_sections_median {:.3} ms", times[3] as f64/1000.0);
}
