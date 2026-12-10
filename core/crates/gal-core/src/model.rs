use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Expr {
    Normal,
    Happy,
    Sad,
    Angry,
    Surprised,
    Shy,
    Thinking,
    Smug,
}

impl Default for Expr {
    fn default() -> Self {
        Self::Normal
    }
}

impl Expr {
    pub fn as_str(&self) -> &'static str {
        match self {
            Expr::Normal => "normal",
            Expr::Happy => "happy",
            Expr::Sad => "sad",
            Expr::Angry => "angry",
            Expr::Surprised => "surprised",
            Expr::Shy => "shy",
            Expr::Thinking => "thinking",
            Expr::Smug => "smug",
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Pos {
    Left,
    Center,
    Right,
}

impl Default for Pos {
    fn default() -> Self {
        Self::Center
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum EffectName {
    Shake,
    Flash,
    Sparkle,
    FadeBlack,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum BgmId {
    Title,
    Daily,
    Thinking,
    Tense,
    Warm,
    Ending,
    None,
}

impl Default for BgmId {
    fn default() -> Self {
        Self::Daily
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum StoryStyle {
    Daily,
    Romcom,
    Hotblood,
    Mystery,
}

impl Default for StoryStyle {
    fn default() -> Self {
        Self::Daily
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ChoiceOption {
    pub label: String,
    pub char_id: String,
    pub delta: i32,
    pub reply_expr: Expr,
    pub reply_text: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(tag = "op", rename_all = "snake_case")]
pub enum Cmd {
    Chapter {
        title: String,
        #[serde(default)]
        subtitle: String,
    },
    Bg {
        id: String,
    },
    Bgm {
        id: BgmId,
    },
    Show {
        #[serde(rename = "char")]
        char_id: String,
        #[serde(default)]
        expr: Expr,
        #[serde(default)]
        pos: Pos,
    },
    Hide {
        #[serde(rename = "char")]
        char_id: String,
    },
    Say {
        #[serde(rename = "char", default)]
        char_id: Option<String>,
        text: String,
        #[serde(default)]
        expr: Option<Expr>,
    },
    Note {
        id: String,
        title: String,
        content: String,
        page: usize,
    },
    Board {
        title: String,
        content: String,
        page: usize,
    },
    Quiz {
        id: String,
        #[serde(rename = "char")]
        char_id: String,
        question: String,
        options: Vec<String>,
        answer: usize,
        explain: String,
        page: usize,
        #[serde(default)]
        is_boss: bool,
    },
    Choice {
        prompt: String,
        options: Vec<ChoiceOption>,
    },
    Effect {
        name: EffectName,
    },
    Affection {
        #[serde(rename = "char")]
        char_id: String,
        delta: i32,
    },
    Cg {
        id: String,
        title: String,
    },
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SourceCue {
    pub id: String,
    pub page: usize,
    pub excerpt: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SourceSpan {
    pub start: usize,
    pub end: usize,
    pub cue: SourceCue,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Chapter {
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub sources: Vec<SourceSpan>,
    pub id: String,
    pub title: String,
    pub summary: String,
    pub source: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub start_page: Option<usize>,
    pub script: Vec<Cmd>,
}

impl Chapter {
    pub fn source_at(&self, cmd: usize) -> Option<&SourceCue> {
        let index = self.sources.partition_point(|s| s.end <= cmd);
        self.sources.get(index).filter(|s| s.start <= cmd).map(|s| &s.cue)
    }

    pub fn rewritable(&self, cmd: usize) -> bool {
        let Some(Cmd::Say {text, ..}) = self.script.get(cmd) else { return false };
        if self.start_page.is_none() { return true; }
        !self.sources.is_empty() && self.source_at(cmd).is_none()
            && !text.contains(&self.summary) && !text.contains(&self.title)
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Game {
    pub id: String,
    pub title: String,
    pub source_name: String,
    pub player_name: String,
    pub heroine: String,
    pub cast: Vec<String>,
    pub style: StoryStyle,
    pub total_pages: usize,
    pub chapters: Vec<Chapter>,
}

// ============ 文档输入与生成配置 ============

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PageLine {
    pub text: String,
    /// 可选：字体相对大小（> 1.25 视为大概率标题，PDFKit 等原生提取器可提供）
    #[serde(default)]
    pub font_scale: Option<f32>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PageInput {
    pub page_number: usize,
    pub text: String,
    #[serde(default)]
    pub lines: Vec<PageLine>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct GenerateRequest {
    pub title: String,
    pub source_name: String,
    #[serde(default = "default_player_name")]
    pub player_name: String,
    #[serde(default = "default_heroine")]
    pub heroine: String,
    #[serde(default)]
    pub style: StoryStyle,
    #[serde(default = "default_max_chapters")]
    pub max_chapters: usize,
    pub pages: Vec<PageInput>,
}

fn default_player_name() -> String {
    "悠真".to_string()
}

fn default_heroine() -> String {
    "chinatsu".to_string()
}

fn default_max_chapters() -> usize {
    10
}

// ============ 运行时渲染与存档模型 ============

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct StageChar {
    #[serde(rename = "char")]
    pub char_id: String,
    pub expr: Expr,
    pub pos: Pos,
    pub speaking: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct BacklogEntry {
    #[serde(rename = "char")]
    pub char_id: Option<String>,
    pub speaker_name: String,
    pub text: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CollectedNote {
    pub id: String,
    pub chapter_title: String,
    pub title: String,
    pub content: String,
    pub page: usize,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct WrongQuizRecord {
    pub id: String,
    pub chapter_title: String,
    pub question: String,
    pub options: Vec<String>,
    pub answer: usize,
    pub chosen: usize,
    pub explain: String,
    pub page: usize,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct EndingResult {
    pub kind: String, // "good" | "normal" | "remedial"
    pub heroine_id: String,
    pub title: String,
    pub subtitle: String,
    pub cg_id: String,
    pub epilogue: Vec<String>,
    pub accuracy: f32,
    pub correct: usize,
    pub wrong: usize,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum PromptView {
    Chapter {
        title: String,
        subtitle: String,
    },
    Say {
        #[serde(rename = "char")]
        char_id: Option<String>,
        speaker_name: String,
        text: String,
    },
    Note {
        id: String,
        title: String,
        content: String,
        page: usize,
    },
    Board {
        title: String,
        content: String,
        page: usize,
    },
    Quiz {
        id: String,
        #[serde(rename = "char")]
        char_id: String,
        speaker_name: String,
        question: String,
        options: Vec<String>,
        page: usize,
        is_boss: bool,
    },
    Choice {
        prompt: String,
        options: Vec<String>,
    },
    Ending {
        result: EndingResult,
    },
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AffectionToast {
    #[serde(rename = "char")]
    pub char_id: String,
    pub name: String,
    pub delta: i32,
    pub total: i32,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RenderFrame {
    pub bg: String,
    pub bgm: BgmId,
    pub chars: Vec<StageChar>,
    pub active_cg: Option<String>,
    pub effect: Option<EffectName>,
    pub affection_toast: Option<AffectionToast>,
    pub chapter_index: usize,
    pub chapter_source_page: Option<usize>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub source_cue: Option<SourceCue>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub upcoming_art: Vec<String>,
    pub chapter_count: usize,
    pub chapter_title: String,
    pub progress_ratio: f32,
    pub prompt: PromptView,
    pub affection: BTreeMap<String, i32>,
    pub correct: usize,
    pub wrong: usize,
    pub notes_count: usize,
    pub wrong_count: usize,
    pub finished: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RuntimeSnapshot {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub(crate) cursor: Option<crate::runtime::PlaybackCursor>,
    pub pc: usize,
    pub bg: String,
    pub bgm: BgmId,
    pub chars: BTreeMap<String, (Expr, Pos)>,
    pub active_cg: Option<String>,
    pub affection: BTreeMap<String, i32>,
    pub streak: usize,
    pub correct: usize,
    pub wrong: usize,
    pub backlog: Vec<BacklogEntry>,
    pub notes: Vec<CollectedNote>,
    pub wrong_quizzes: Vec<WrongQuizRecord>,
    pub unlocked_cgs: Vec<String>,
    pub finished: bool,
}
