use crate::model::{PageInput, PageLine};
use std::collections::HashSet;

#[derive(Debug, Clone)]
pub enum ContentBlock {
    Definition {
        term: String,
        def: String,
        page: usize,
    },
    Formula {
        title: String,
        expr: String,
        page: usize,
    },
    List {
        title: String,
        items: Vec<String>,
        page: usize,
    },
    Example {
        text: String,
        page: usize,
    },
    Warning {
        text: String,
        page: usize,
    },
    Paragraph {
        text: String,
        page: usize,
    },
}

impl ContentBlock {
    pub fn source(&self) -> (usize, &str) {
        match self {
            Self::Definition {page, term, ..} => (*page, term),
            Self::Formula {page, expr, ..} => (*page, expr),
            Self::List {page, title, ..} => (*page, title),
            Self::Example {page,text} | Self::Warning {page,text} | Self::Paragraph {page,text} => (*page,text),
        }
    }
}

#[derive(Debug, Clone)]
pub struct GeneratedQuiz {
    pub block: usize,
    pub question: String,
    pub options: Vec<String>,
    pub answer: usize,
    pub explain: String,
    pub page: usize,
    pub is_boss: bool,
}

#[derive(Debug, Clone)]
pub struct AnalyzedChapter {
    pub title: String,
    pub start_page: usize,
    pub end_page: usize,
    pub blocks: Vec<ContentBlock>,
    pub key_terms: Vec<(String, String, usize)>,
    pub quizzes: Vec<GeneratedQuiz>,
    pub summary: String,
}

#[derive(Debug, Clone)]
struct RawLine {
    text: String,
    page: usize,
    font_scale: Option<f32>,
}

pub fn analyze_document(
    doc_title: &str,
    pages: &[PageInput],
    max_chapters: usize,
) -> Vec<AnalyzedChapter> {
    let max_ch = max_chapters.clamp(1, 20);
    let raw_lines = collect_lines(pages);

    if raw_lines.is_empty() {
        return vec![AnalyzedChapter {
            title: doc_title.to_string(),
            start_page: 1,
            end_page: pages.last().map(|page| page.page_number).unwrap_or(1),
            blocks: pages.iter().map(|p| ContentBlock::Paragraph {
                text: format!("《{}》· 第 {} 页。请对照原页读图，可放大细节。", doc_title, p.page_number),
                page: p.page_number,
            }).collect(),
            key_terms: vec![],
            quizzes: vec![],
            summary: "文档文本为空".to_string(),
        }];
    }

    // 1. 按标题切分章节
    let mut sections: Vec<(String, Vec<RawLine>)> = Vec::new();
    let mut current_title = format!("{} · 导论", doc_title);
    let mut current_lines: Vec<RawLine> = Vec::new();

    for line in raw_lines {
        if is_heading(&line) && (!current_lines.is_empty() || sections.is_empty()) {
            if !current_lines.is_empty() {
                sections.push((current_title, current_lines));
                current_lines = Vec::new();
            }
            current_title = clean_heading(&line.text);
        } else {
            current_lines.push(line);
        }
    }
    if !current_lines.is_empty() {
        sections.push((current_title, current_lines));
    }

    // 如果整个文档没识别出任何切分点，按字数切块
    if sections.len() == 1 && total_chars(&sections[0].1) > 1600 {
        let (_, all) = sections.remove(0);
        sections = chunk_by_length(doc_title, all, 1200);
    }

    if sections.len() > max_ch {
        sections = merge_sections(sections, max_ch);
    }

    // 2. 逐章块分类与术语收集
    let mut global_terms: Vec<(String, String, usize)> = Vec::new();
    let mut draft_chapters: Vec<AnalyzedChapter> = Vec::new();

    for (idx, (title, lines)) in sections.into_iter().enumerate() {
        let start_page = lines.first().map(|l| l.page).unwrap_or(1);
        let end_page = lines.last().map(|l| l.page).unwrap_or(start_page);
        let blocks = classify_blocks(&lines);

        let mut key_terms = Vec::new();
        for b in &blocks {
            if let ContentBlock::Definition { term, def, page } = b {
                key_terms.push((term.clone(), def.clone(), *page));
                global_terms.push((term.clone(), def.clone(), *page));
            }
        }

        let summary = build_summary(&title, &blocks);
        let ch_title = if title.trim().is_empty() {
            format!("第 {} 章", idx + 1)
        } else {
            title
        };

        draft_chapters.push(AnalyzedChapter {
            title: ch_title,
            start_page,
            end_page,
            blocks,
            key_terms,
            quizzes: Vec::new(),
            summary,
        });
    }

    // 补足全局术语池（防止纯段落文档缺乏干扰项）
    if global_terms.len() < 4 {
        for ch in &draft_chapters {
            for b in &ch.blocks {
                if let ContentBlock::Paragraph { text, page } = b {
                    if let Some((k, snippet)) = extract_salient_phrase(text) {
                        if !global_terms.iter().any(|(t, _, _)| t == &k) {
                            global_terms.push((k, snippet, *page));
                        }
                    }
                }
            }
        }
    }

    // 3. 逐章自动出题（全部基于原文 + 同文档真实干扰项）
    for (ch_idx, ch) in draft_chapters.iter_mut().enumerate() {
        ch.quizzes = generate_chapter_quizzes(ch, &global_terms, ch_idx);
    }

    draft_chapters
}

fn collect_lines(pages: &[PageInput]) -> Vec<RawLine> {
    let mut out = Vec::new();
    let mut any_text = false;
    for p in pages {
        let start = out.len();
        if !p.lines.is_empty() {
            for PageLine { text, font_scale } in &p.lines {
                let cleaned = normalize_space(text);
                if is_meaningful_line(&cleaned) {
                    out.push(RawLine {
                        text: cleaned,
                        page: p.page_number.max(1),
                        font_scale: *font_scale,
                    });
                }
            }
        } else {
            for raw in p.text.lines() {
                let cleaned = normalize_space(raw);
                if is_meaningful_line(&cleaned) {
                    out.push(RawLine {
                        text: cleaned,
                        page: p.page_number.max(1),
                        font_scale: None,
                    });
                }
            }
        }
        if out.len() == start {
            out.push(RawLine { text: format!("请对照原件查看第 {} 页图版。",p.page_number),
                page:p.page_number.max(1),font_scale:None });
        } else { any_text = true }
    }
    if any_text {out} else {Vec::new()}
}

fn normalize_space(s: &str) -> String {
    s.trim()
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
}

fn is_meaningful_line(s: &str) -> bool {
    if s.is_empty() {
        return false;
    }
    // 跳过纯页码或过短装饰线
    if s.chars().all(|c| c.is_ascii_digit() || c == '-' || c == '/' || c == '—' || c == '·' || c == ' ') {
        return false;
    }
    true
}

/// Keep adjacent lengths in a heap. Original indices break ties from left to right.
fn merge_sections(sections: Vec<(String, Vec<RawLine>)>, limit: usize) -> Vec<(String, Vec<RawLine>)> {
    use std::cmp::Reverse;
    use std::collections::{BinaryHeap, LinkedList};

    struct Section {
        title: String,
        lines: LinkedList<RawLine>,
        chars: usize,
        prev: Option<usize>,
        next: Option<usize>,
    }
    let count = sections.len();
    let mut nodes: Vec<_> = sections.into_iter().enumerate().map(|(i,(title,lines))| {
        let chars = total_chars(&lines);
        Section {title, chars, lines: lines.into_iter().collect(),
                 prev: i.checked_sub(1), next: (i + 1 < count).then_some(i + 1)}
    }).collect();
    let mut pairs: BinaryHeap<_> = (0..count-1)
        .map(|i| Reverse((nodes[i].chars + nodes[i+1].chars, i, i+1))).collect();
    let mut live = count;
    while live > limit {
        let Some(Reverse((cost, left, right))) = pairs.pop() else {break};
        if nodes[left].next != Some(right) || nodes[left].chars + nodes[right].chars != cost {continue}
        let title = format!("【{}】", nodes[right].title);
        let page = nodes[right].lines.front().map_or(1, |line| line.page);
        let chars = cost + title.chars().count();
        let mut tail = std::mem::take(&mut nodes[right].lines);
        let next = nodes[right].next.take();
        nodes[left].lines.push_back(RawLine {text: title, page, font_scale: None});
        nodes[left].lines.append(&mut tail);
        nodes[left].chars = chars;
        nodes[left].next = next;
        if let Some(i) = next {
            nodes[i].prev = Some(left);
            pairs.push(Reverse((chars + nodes[i].chars, left, i)));
        }
        if let Some(i) = nodes[left].prev {
            pairs.push(Reverse((nodes[i].chars + chars, i, left)));
        }
        live -= 1;
    }
    nodes.into_iter().filter(|n| !n.lines.is_empty())
        .map(|n| (n.title,n.lines.into_iter().collect())).collect()
}

fn total_chars(lines: &[RawLine]) -> usize {
    lines.iter().map(|l| l.text.chars().count()).sum()
}

fn is_heading(line: &RawLine) -> bool {
    let s = line.text.trim();
    let char_len = s.chars().count();
    if char_len < 2 || char_len > 48 {
        return false;
    }
    // 句尾有句号/分号的一般是正文不是标题
    if s.ends_with('。') || s.ends_with('；') || s.ends_with('.') || s.ends_with(';') {
        return false;
    }
    // Markdown 标题
    if s.starts_with('#') {
        return true;
    }
    // PDFKit 提供的字号线索
    if let Some(scale) = line.font_scale {
        if scale >= 1.24 && char_len <= 36 {
            return true;
        }
    }
    // 中文章节号：第X章 / 第X节 / 第X部分 / 第X讲
    if s.starts_with('第') {
        let rest: String = s.chars().skip(1).take(6).collect();
        if rest.contains('章') || rest.contains('节') || rest.contains('讲') || rest.contains('篇') || rest.contains("部分") {
            return true;
        }
    }
    // 中文序号标题：一、二、...
    for prefix in ["一、", "二、", "三、", "四、", "五、", "六、", "七、", "八、", "九、", "十、"] {
        if s.starts_with(prefix) && char_len <= 30 {
            return true;
        }
    }
    // 英文 Chapter / Section
    let lower = s.to_lowercase();
    if (lower.starts_with("chapter ") || lower.starts_with("section ") || lower.starts_with("part "))
        && char_len <= 42
    {
        return true;
    }
    // 数字编号标题：1. xxx / 1.1 xxx（排除带冒号的列表项）
    if !s.contains('：') && !s.contains(':') && char_len <= 32 {
        let bytes = s.as_bytes();
        if !bytes.is_empty() && bytes[0].is_ascii_digit() {
            if let Some(dot_pos) = s.find('.') {
                if dot_pos <= 2 && s[..dot_pos].chars().all(|c| c.is_ascii_digit()) {
                    let after = s[dot_pos + 1..].trim_start();
                    if !after.is_empty() {
                        return true;
                    }
                }
            }
        }
    }
    false
}

fn clean_heading(s: &str) -> String {
    s.trim_start_matches('#').trim().to_string()
}

fn chunk_by_length(doc_title: &str, lines: Vec<RawLine>, target_chars: usize) -> Vec<(String, Vec<RawLine>)> {
    let mut chunks = Vec::new();
    let mut cur = Vec::new();
    let mut acc = 0usize;
    let mut idx = 1usize;
    for l in lines {
        acc += l.text.chars().count();
        cur.push(l);
        if acc >= target_chars {
            chunks.push((format!("{} · 第 {} 节", doc_title, idx), cur));
            cur = Vec::new();
            acc = 0;
            idx += 1;
        }
    }
    if !cur.is_empty() {
        chunks.push((format!("{} · 第 {} 节", doc_title, idx), cur));
    }
    chunks
}

fn classify_blocks(lines: &[RawLine]) -> Vec<ContentBlock> {
    let mut blocks = Vec::new();
    let mut pending_list: Vec<String> = Vec::new();
    let mut list_page = 1usize;
    let mut list_title = "要点清单".to_string();

    let flush_list = |blocks: &mut Vec<ContentBlock>, pending: &mut Vec<String>, title: &mut String, page: usize| {
        if !pending.is_empty() {
            blocks.push(ContentBlock::List {
                title: title.clone(),
                items: std::mem::take(pending),
                page,
            });
            *title = "要点清单".to_string();
        }
    };

    for line in lines {
        let s = line.text.as_str();

        // 1. 列表项
        if let Some(item) = strip_list_prefix(s) {
            if !pending_list.is_empty() && line.page != list_page {
                flush_list(&mut blocks, &mut pending_list, &mut list_title, list_page);
            }
            if pending_list.is_empty() {
                list_page = line.page;
                // 若上一个块是短段落且以冒号结尾，借它当列表标题
                if let Some(ContentBlock::Paragraph { text, .. }) = blocks.last() {
                    if text.chars().count() <= 32 && (text.ends_with('：') || text.ends_with(':')) {
                        list_title = text.trim_end_matches(['：', ':']).to_string();
                    }
                }
            }
            pending_list.push(item);
            continue;
        } else {
            flush_list(&mut blocks, &mut pending_list, &mut list_title, list_page);
        }

        // 2. 公式行
        if is_formula_line(s) {
            blocks.push(ContentBlock::Formula {
                title: "核心公式 / 表达".to_string(),
                expr: s.to_string(),
                page: line.page,
            });
            continue;
        }

        // 3. 注意 / 易错 / 误区
        if is_warning_line(s) {
            blocks.push(ContentBlock::Warning {
                text: s.to_string(),
                page: line.page,
            });
            continue;
        }

        // 4. 例子
        if is_example_line(s) {
            blocks.push(ContentBlock::Example {
                text: s.to_string(),
                page: line.page,
            });
            continue;
        }

        // 5. 定义
        if let Some((term, def)) = try_extract_definition(s) {
            blocks.push(ContentBlock::Definition {
                term,
                def,
                page: line.page,
            });
            continue;
        }

        // 6. 普通段落（若太长则拆成易读的对话段）
        for chunk in split_readable_chunks(s, 95) {
            blocks.push(ContentBlock::Paragraph {
                text: chunk,
                page: line.page,
            });
        }
    }

    flush_list(&mut blocks, &mut pending_list, &mut list_title, list_page);
    blocks
}

fn strip_list_prefix(s: &str) -> Option<String> {
    let trimmed = s.trim();
    for p in ["- ", "• ", "· ", "* ", "▪ ", "● ", "①", "②", "③", "④", "⑤", "⑥"] {
        if let Some(rest) = trimmed.strip_prefix(p) {
            let r = rest.trim();
            if !r.is_empty() {
                return Some(r.to_string());
            }
        }
    }
    if (trimmed.starts_with('(') || trimmed.starts_with('（')) && trimmed.chars().count() > 4 {
        let mut chars = trimmed.chars();
        chars.next();
        if let Some(d) = chars.next() {
            if d.is_ascii_digit() {
                if let Some(close) = chars.next() {
                    if close == ')' || close == '）' {
                        let rest: String = chars.collect();
                        let r = rest.trim();
                        if !r.is_empty() {
                            return Some(r.to_string());
                        }
                    }
                }
            }
        }
    }
    None
}

fn is_formula_line(s: &str) -> bool {
    let len = s.chars().count();
    if len < 5 || len > 80 {
        return false;
    }
    let math_symbols = ['=', '∑', '∫', '→', '⇒', '≤', '≥', '≠', '≈', '∈', '∀', '∃', 'Δ', 'λ', 'α', 'β', 'ε', 'δ', '×', '÷', '^'];
    let count = s.chars().filter(|c| math_symbols.contains(c)).count();
    count >= 2 || (s.contains('=') && s.chars().filter(|c| c.is_ascii_alphabetic()).count() >= 2 && len <= 45)
}

fn is_warning_line(s: &str) -> bool {
    let lower = s.to_lowercase();
    for kw in [
        "注意", "切记", "误区", "易错", "容易混淆", "区别于", "切勿", "不能将", "不要把", "并非",
        "note:", "warning:", "caution:", "pitfall", "common mistake",
    ] {
        if s.contains(kw) || lower.contains(kw) {
            return true;
        }
    }
    false
}

fn is_example_line(s: &str) -> bool {
    let lower = s.to_lowercase();
    for kw in ["例如", "比如", "举个例子", "例：", "示例", "案例：", "for example", "e.g."] {
        if s.contains(kw) || lower.contains(kw) {
            return true;
        }
    }
    false
}

fn try_extract_definition(s: &str) -> Option<(String, String)> {
    // 形式 1：“术语是指/定义为/称为...”
    for sep in ["是指", "定义为", "被称为", "称为", "指的是", "意味着", " is defined as ", " refers to "] {
        if let Some(pos) = s.find(sep) {
            let left = s[..pos].trim().trim_matches(['「', '」', '“', '”', '"', '《', '》', '【', '】', '*']);
            let right = s[pos + sep.len()..].trim();
            let left_len = left.chars().count();
            if left_len >= 2 && left_len <= 18 && right.chars().count() >= 6 {
                return Some((left.to_string(), right.to_string()));
            }
        }
    }
    // 形式 2：“术语：解释”
    for sep in ['：', ':'] {
        if let Some(pos) = s.find(sep) {
            let left = s[..pos].trim().trim_matches(['「', '」', '“', '”', '"', '【', '】', '*']);
            let right = s[pos + sep.len_utf8()..].trim();
            let left_len = left.chars().count();
            if left_len >= 2
                && left_len <= 16
                && right.chars().count() >= 8
                && !left.contains('，')
                && !left.contains(',')
                && !left.contains('。')
            {
                return Some((left.to_string(), right.to_string()));
            }
        }
    }
    None
}

fn split_readable_chunks(s: &str, max_chars: usize) -> Vec<String> {
    if s.chars().count() <= max_chars {
        return vec![s.to_string()];
    }
    let mut chunks = Vec::new();
    let mut current = String::new();
    for ch in s.chars() {
        current.push(ch);
        let at_punct = matches!(ch, '。' | '！' | '？' | '.' | '!' | '?' | '；' | ';');
        if at_punct && current.chars().count() >= max_chars / 2 {
            chunks.push(current.trim().to_string());
            current.clear();
        } else if current.chars().count() >= max_chars + 25 {
            chunks.push(current.trim().to_string());
            current.clear();
        }
    }
    if !current.trim().is_empty() {
        chunks.push(current.trim().to_string());
    }
    chunks
}

fn extract_salient_phrase(s: &str) -> Option<(String, String)> {
    // 优先抽取引号/书名号中的术语
    for (open, close) in [('「', '」'), ('“', '”'), ('《', '》'), ('【', '】')] {
        if let Some(start) = s.find(open) {
            let rest = &s[start + open.len_utf8()..];
            if let Some(end) = rest.find(close) {
                let term = rest[..end].trim();
                let len = term.chars().count();
                if len >= 2 && len <= 16 {
                    return Some((term.to_string(), s.to_string()));
                }
            }
        }
    }
    None
}

fn build_summary(title: &str, blocks: &[ContentBlock]) -> String {
    let mut terms: Vec<String> = Vec::new();
    for b in blocks {
        if let ContentBlock::Definition { term, .. } = b {
            if terms.len() < 3 {
                terms.push(term.clone());
            }
        }
    }
    if !terms.is_empty() {
        format!("核心概念：{}", terms.join("、"))
    } else if let Some(first) = blocks.first() {
        match first {
            ContentBlock::Paragraph { text, .. }
            | ContentBlock::Warning { text, .. }
            | ContentBlock::Example { text, .. } => truncate_chars(text, 48),
            ContentBlock::List { title, .. } => title.clone(),
            ContentBlock::Formula { expr, .. } => format!("公式：{}", truncate_chars(expr, 40)),
            ContentBlock::Definition { term, .. } => term.clone(),
        }
    } else {
        title.to_string()
    }
}

pub fn truncate_chars(s: &str, max: usize) -> String {
    let mut out: String = s.chars().take(max).collect();
    if s.chars().count() > max {
        out.push('…');
    }
    out
}

fn generate_chapter_quizzes(
    ch: &AnalyzedChapter,
    global_terms: &[(String, String, usize)],
    ch_idx: usize,
) -> Vec<GeneratedQuiz> {
    let mut quizzes = Vec::new();

    let definitions = ch.blocks.iter().enumerate().filter_map(|(i,b)| match b {
        ContentBlock::Definition {term, def, page} => Some((i, term, def, page)),
        _ => None,
    }).collect::<Vec<_>>();

    // 题目 1：基于本章定义生成概念匹配题
    for (idx, (block, term, def, page)) in definitions.iter().copied().take(2).enumerate() {
        let mut distractors: Vec<String> = global_terms
            .iter()
            .filter(|(t, _, _)| t != term)
            .map(|(t, _, _)| t.clone())
            .collect();
        dedup_preserve(&mut distractors);

        // 若文档术语不足 3 个，用通用易混概念模板补齐
        let fallback_pool = [
            format!("{}的逆过程", truncate_chars(term, 6)),
            "无关的边界条件".to_string(),
            "仅适用于特例的假设".to_string(),
            "未定义的经验近似".to_string(),
        ];
        for fb in fallback_pool {
            if distractors.len() >= 3 {
                break;
            }
            if fb != *term && !distractors.contains(&fb) {
                distractors.push(fb);
            }
        }

        let mut opts = vec![term.clone()];
        opts.extend(distractors.into_iter().take(3));
        let answer_pos = deterministic_shuffle(&mut opts, term, ch_idx * 31 + idx);

        let clean_def = def.replace(term, "【____】");
        quizzes.push(GeneratedQuiz {
            block,
            question: format!("以下描述对应哪一个核心概念？\n「{}」", truncate_chars(&clean_def, 80)),
            options: opts,
            answer: answer_pos,
            explain: format!("原文第 {} 页指出：「{}」——{}", page, term, truncate_chars(def, 70)),
            page: *page,
            is_boss: false,
        });
    }

    // 题目 2（Boss 辨析题）：基于本章 Warning 或列表/定义
    if let Some((block, ContentBlock::Warning { text, page })) = ch.blocks.iter().enumerate().find(|(_,b)| matches!(b, ContentBlock::Warning { .. })) {
        // Prefer a cloze question with related terms from this document. Never
        // mark the correct option or drop the qualifying clause of a warning.
        let mut question = format!("「{}」中，哪一项是原文特别强调的注意事项？", truncate_chars(&ch.title, 20));
        let mut opts = Vec::new();
        if let Some((term, _, _)) = global_terms.iter()
            .filter(|(term, _, _)| !term.is_empty() && text.contains(term))
            .max_by_key(|(term, _, _)| term.chars().count())
        {
            opts.push(term.clone());
            for (other, _, _) in global_terms {
                if !text.contains(other) && !opts.contains(other) {
                    opts.push(other.clone());
                    if opts.len() == 4 { break; }
                }
            }
            if opts.len() >= 3 {
                question = format!("根据原文，空格里应填入哪个概念？\n「{}」", text.replace(term, "【____】"));
            } else {
                opts.clear();
            }
        }
        if opts.is_empty() {
            let statement = text.split_once(['：', ':'])
                .filter(|(label, body)| label.chars().count() <= 8 && !body.trim().is_empty())
                .map(|(_, body)| body.trim()).unwrap_or(text);
            opts.push(statement.to_string());
            for entry in &ch.blocks {
                if let ContentBlock::Definition { def, .. } = entry {
                    if !opts.contains(def) && !text.contains(def) {
                        opts.push(def.clone());
                        if opts.len() == 3 { break; }
                    }
                }
            }
            if opts.len() < 3 { opts.push("直接沿用前例的条件即可。".into()); }
            if opts.len() < 3 { opts.push("遇到例外时仍按一般情况处理。".into()); }
        }
        let ans = deterministic_shuffle(&mut opts, text, ch_idx * 17 + 7);
        quizzes.push(GeneratedQuiz {
            block,
            question,
            options: opts,
            answer: ans,
            explain: format!("原文第 {} 页特别强调：{}", page, truncate_chars(text, 80)),
            page: *page,
            is_boss: true,
        });
    } else if let Some((block, term, def, page)) = definitions.last().copied() {
        // 用定义本身出一道反向理解 Boss 题
        let mut distractors: Vec<String> = global_terms
            .iter()
            .filter(|(t, _, _)| t != term)
            .map(|(_, d, _)| truncate_chars(d, 48))
            .collect();
        dedup_preserve(&mut distractors);
        while distractors.len() < 2 {
            distractors.push(if distractors.is_empty() {
                "与本章主题无关的次要背景说明".to_string()
            } else {
                "只在极端情况下才偶尔成立的反向结论".to_string()
            });
        }
        let mut opts = vec![truncate_chars(def, 52)];
        opts.extend(distractors.into_iter().take(2));
        let ans = deterministic_shuffle(&mut opts, def, ch_idx * 23 + 3);
        quizzes.push(GeneratedQuiz {
            block,
            question: format!("【Boss 检验】关于「{}」，以下哪项表述最忠实于原文？", term),
            options: opts,
            answer: ans,
            explain: format!("原文第 {} 页定义：{}——{}", page, term, truncate_chars(def, 75)),
            page: *page,
            is_boss: true,
        });
    } else if let Some((block, ContentBlock::List { title, items, page })) = ch.blocks.iter().enumerate().find(|(_,b)| matches!(b, ContentBlock::List { .. })) {
        if let Some(first_item) = items.first() {
            let mut opts = vec![
                truncate_chars(first_item, 44),
                "上述内容均未在本章要点中提及".to_string(),
                "仅靠直觉猜测而无须任何依据".to_string(),
            ];
            let ans = deterministic_shuffle(&mut opts, first_item, ch_idx * 19 + 5);
            quizzes.push(GeneratedQuiz {
            block,
                question: format!("【章末检验】以下哪一项属于「{}」中包含的要点？", truncate_chars(title, 20)),
                options: opts,
                answer: ans,
                explain: format!("原文第 {} 页列出了共 {} 条要点，其中包含「{}」。", page, items.len(), truncate_chars(first_item, 50)),
                page: *page,
                is_boss: true,
            });
        }
    }

    quizzes
}

fn dedup_preserve(v: &mut Vec<String>) {
    let mut seen = HashSet::new();
    v.retain(|x| seen.insert(x.clone()));
}

/// 将 opts[0]（正确答案）确定性地换到伪随机位置，并返回正确选项的新下标
fn deterministic_shuffle(opts: &mut [String], key: &str, salt: usize) -> usize {
    if opts.len() <= 1 {
        return 0;
    }
    let hash: usize = key
        .bytes()
        .enumerate()
        .fold(salt.wrapping_mul(131), |acc, (i, b)| {
            acc.wrapping_mul(31).wrapping_add(b as usize + i)
        });
    let target = hash % opts.len();
    opts.swap(0, target);
    target
}
