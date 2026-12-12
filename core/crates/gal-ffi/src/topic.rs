//! Recognise cover titles before native fallbacks rank headings from later pages.
fn shorten(s: &str) -> String {
    let mut title = String::new();
    for word in s.split_whitespace() {
        if title.chars().count() + word.chars().count() + 1 > 55 {
            break;
        }
        if !title.is_empty() {
            title.push(' ');
        }
        title.push_str(word);
    }
    title
}
pub fn cover(text: &str) -> String {
    let lines: Vec<_> = text
        .lines()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .take(36)
        .collect();
    if let Some(first) = lines.first().and_then(|s| s.strip_prefix("# ")) {
        if first.chars().count() >= 3 && first.chars().count() <= 54 {
            return first.trim().into();
        }
    }
    let head = lines.join(" ");
    if head.contains("424(b)(4)") || head.contains("initial public offering") {
        for line in &lines {
            for suffix in [", PBC", ", Inc.", ", Ltd.", " plc", " PLC"] {
                if let Some((name, _)) = line.split_once(suffix) {
                    let issuer = name.split("Shares").last().unwrap_or(name).trim();
                    if (2..=45).contains(&issuer.chars().count()) {
                        return format!("{issuer} 招股书");
                    }
                }
            }
        }
    }
    if head.to_lowercase().contains("quick reference") || head.contains("取扱説明書") {
        if let Some(model) = lines.iter().find(|s| {
            s.len() < 25
                && s.contains('-')
                && s.chars().any(|c| c.is_ascii_digit())
                && s.chars().any(|c| c.is_ascii_uppercase())
        }) {
            return format!("{model} 使用手册");
        }
    }
    for (i, line) in lines.iter().enumerate().take(15) {
        if !line.starts_with(|c: char| c.is_ascii_uppercase())
            || line.len() < 15
            || line.len() > 95
            || !line.is_ascii()
            || line.ends_with('.')
            || line.contains("arXiv")
            || line.contains("doi.org")
            || line.starts_with("Provided proper")
            || line.starts_with("Published ")
            || line.starts_with("Received")
            || line.chars().any(|c| c.is_ascii_digit())
            || line.contains('@')
            || line.contains(':')
        {
            continue;
        }
        let words: Vec<_> = line.split_whitespace().collect();
        if words.len() < 3
            || words
                .iter()
                .filter(|w| w.len() >= 3 && w.chars().any(|c| c.is_ascii_lowercase()))
                .count()
                < 3
        {
            continue;
        }
        if words.len() <= 3
            && words
                .iter()
                .all(|s| s.starts_with(|c: char| c.is_uppercase()))
            && !line.contains(" of ")
        {
            continue;
        }
        let mut title = line.to_string();
        if let Some(next) = lines
            .get(i + 1)
            .filter(|s| s.starts_with("of ") || s.starts_with("with ") || s.starts_with("in "))
        {
            title.push(' ');
            title.push_str(next);
        }
        return shorten(&title);
    }
    String::new()
}
#[cfg(test)]
mod tests {
    #[test]
    fn prefer_content_to_publication_metadata() {
        assert_eq!(
            super::cover("arXiv:1234\nAttention Is All You Need\nA. Author"),
            "Attention Is All You Need"
        );
        assert_eq!(super::cover("Article\nBetter protein structure prediction\nwith sample data\nReceived: yesterday"),"Better protein structure prediction with sample data");
        assert_eq!(
            super::cover("Filed Pursuant to Rule 424(b)(4)\n980,000,000 Shares\nExample, PBC"),
            "Example 招股书"
        );
        assert_eq!(super::cover("目录\n第一章 电路"), "");
    }
}
