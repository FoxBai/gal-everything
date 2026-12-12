use crate::model::Expr;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CharacterProfile {
    pub id: &'static str,
    pub name: &'static str,
    pub romaji: &'static str,
    pub archetype: &'static str,
    pub grade: &'static str,
    pub height_cm: u16,
    pub height_scale: f32,
    pub theme_hex: &'static str,
    pub role_label: &'static str,
    pub tagline: &'static str,
    pub romanceable: bool,
    pub ending_title: &'static str,
    pub ending_bg: &'static str,
    pub ending_cg: &'static str,
}

pub const CHARACTERS: &[CharacterProfile] = &[
    CharacterProfile {
        id: "chinatsu",
        name: "柚木 千夏",
        romaji: "Yuzuki Chinatsu",
        archetype: "青梅竹马",
        grade: "高二·同班",
        height_cm: 158,
        height_scale: 0.98,
        theme_hex: "#7BC67E",
        role_label: "学习搭档 · 提问与复述",
        tagline: "真是的……要不是我每天叫你起床，你早就迟到一百次了！",
        romanceable: true,
        ending_title: "樱花坡道上的告白",
        ending_bg: "sakura_slope_sunset",
        ending_cg: "end_chinatsu",
    },
    CharacterProfile {
        id: "reika",
        name: "西园寺 丽华",
        romaji: "Saionji Reika",
        archetype: "傲娇大小姐",
        grade: "高二·隔壁班",
        height_cm: 154,
        height_scale: 0.95,
        theme_hex: "#E8B33A",
        role_label: "出题官 · 纠错与抠细节",
        tagline: "哼！这种程度都不会？……本小姐就勉为其难地教你一次！",
        romanceable: true,
        ending_title: "雷雨夜的天台",
        ending_bg: "rooftop_rain",
        ending_cg: "end_reika",
    },
    CharacterProfile {
        id: "mio",
        name: "白鸟 澪",
        romaji: "Shiratori Mio",
        archetype: "温柔学姐·大和抚子",
        grade: "高三·学生会长",
        height_cm: 165,
        height_scale: 1.04,
        theme_hex: "#B79AD9",
        role_label: "主讲 · 系统梳理",
        tagline: "哎呀呀，不用着急哦。我们从最开始的地方，一点一点来吧♪",
        romanceable: true,
        ending_title: "毕业典礼后的学生会室",
        ending_bg: "student_council_sunset",
        ending_cg: "end_mio",
    },
    CharacterProfile {
        id: "shiori",
        name: "水无月 栞",
        romaji: "Minazuki Shiori",
        archetype: "三无文学少女",
        grade: "高二·图书委员",
        height_cm: 149,
        height_scale: 0.92,
        theme_hex: "#8EC9E8",
        role_label: "定义官 · 精准定义与知识卡",
        tagline: "……嗯。结论已经记在卡片上了。……第 1 页。",
        romanceable: true,
        ending_title: "闭馆后的图书馆",
        ending_bg: "library_evening",
        ending_cg: "end_shiori",
    },
    CharacterProfile {
        id: "hina",
        name: "星野 小雏",
        romaji: "Hoshino Hina",
        archetype: "元气学妹",
        grade: "高一·田径部",
        height_cm: 151,
        height_scale: 0.94,
        theme_hex: "#FF9F45",
        role_label: "举例官 · 类比与口诀",
        tagline: "前辈前辈！我懂啦！这就像跑接力赛交接棒一样嘛！",
        romanceable: true,
        ending_title: "夕阳操场上的最后一棒",
        ending_bg: "playground_sunset",
        ending_cg: "end_hina",
    },
    CharacterProfile {
        id: "rena",
        name: "黑羽 玲奈",
        romaji: "Kurobane Rena",
        archetype: "小恶魔转学生",
        grade: "高二·同班",
        height_cm: 162,
        height_scale: 1.01,
        theme_hex: "#8A4FBF",
        role_label: "挑战官 · 陷阱与 Boss 题",
        tagline: "呐～这道题要是答错的话……可是要接受惩罚的哦♡",
        romanceable: true,
        ending_title: "海边车站的约定",
        ending_bg: "seaside_station_sunset",
        ending_cg: "end_rena",
    },
    CharacterProfile {
        id: "daisuke",
        name: "佐藤 大辅",
        romaji: "Satou Daisuke",
        archetype: "搞笑损友",
        grade: "高二·同班",
        height_cm: 176,
        height_scale: 1.10,
        theme_hex: "#6B7B8C",
        role_label: "错误示范 · 好感情报",
        tagline: "兄弟！我懂了！……诶？大家干嘛这么看我？",
        romanceable: false,
        ending_title: "",
        ending_bg: "",
        ending_cg: "",
    },
    CharacterProfile {
        id: "kyouko",
        name: "绫濑 响子",
        romaji: "Ayase Kyouko",
        archetype: "慵懒班主任",
        grade: "教师·27岁",
        height_cm: 168,
        height_scale: 1.06,
        theme_hex: "#9E3B4F",
        role_label: "开场圈考点 · 总结",
        tagline: "啊——好麻烦……总之，这里考试会考，记住了哦～",
        romanceable: false,
        ending_title: "",
        ending_bg: "",
        ending_cg: "",
    },
];

pub fn get_character(id: &str) -> &'static CharacterProfile {
    CHARACTERS
        .iter()
        .find(|c| c.id == id)
        .unwrap_or(&CHARACTERS[0])
}

pub fn is_known_character(id: &str) -> bool {
    CHARACTERS.iter().any(|c| c.id == id)
}

pub fn heroines() -> Vec<&'static CharacterProfile> {
    CHARACTERS.iter().filter(|c| c.romanceable).collect()
}

pub const VALID_BGS: &[&str] = &[
    "clubroom_day",
    "clubroom_sunset",
    "classroom_day",
    "classroom_sunset",
    "corridor_day",
    "library_evening",
    "rooftop_sunset",
    "rooftop_rain",
    "student_council_sunset",
    "sakura_slope_sunset",
    "playground_sunset",
    "seaside_station_sunset",
    "cafe_afternoon",
    "study_night",
    "blackboard_closeup",
];

/// 为指定主攻女主组建经典 5 人常驻阵容（主攻女主 + 2 名互补女主 + 大辅 + 响子）
pub fn build_cast(primary_heroine: &str) -> Vec<String> {
    let candidate = get_character(primary_heroine);
    let primary = if candidate.romanceable {
        candidate.id
    } else {
        "chinatsu"
    };

    // 互补搭档组合：确保每套阵容既有“讲解/定义”又有“提问/挑错”的反差化学反应
    let partners: [&str; 2] = match primary {
        "chinatsu" => ["reika", "mio"],
        "reika" => ["chinatsu", "shiori"],
        "mio" => ["chinatsu", "rena"],
        "shiori" => ["hina", "reika"],
        "hina" => ["mio", "shiori"],
        "rena" => ["shiori", "hina"],
        _ => ["reika", "mio"],
    };

    vec![
        primary.to_string(),
        partners[0].to_string(),
        partners[1].to_string(),
        "daisuke".to_string(),
        "kyouko".to_string(),
    ]
}

// ============ L0 台词模板引擎（零幻觉，纯规则+角色口癖） ============

pub fn render_correct_reaction(char_id: &str, player: &str, seed: usize) -> (Expr, String) {
    let variants: &[(Expr, &str)] = match char_id {
        "chinatsu" => &[
            (Expr::Happy, "好厉害！{p}居然答对了！……今天太阳从西边出来了吗？"),
            (Expr::Shy, "哼哼，不愧是我每天盯着复习的{p}！干得漂亮！"),
            (Expr::Happy, "耶——完全正确！感觉离摆脱补考又近了一步呢！"),
        ],
        "reika" => &[
            (Expr::Shy, "……还、还算不错嘛。才不是在夸你！只是陈述事实而已！"),
            (Expr::Smug, "哼，总算没有白费本小姐的指导。勉强给你打个及格吧。"),
            (Expr::Shy, "答、答对了？！……咳，不过是基础题而已，别太得意了，{p}！"),
        ],
        "mio" => &[
            (Expr::Happy, "哎呀呀，完全正确呢！{p}君真的掌握得很快呢♪"),
            (Expr::Happy, "做得很好哦，{p}君。照这个节奏，期末考一定没问题的♪"),
            (Expr::Happy, "真棒呢♪ 看来刚刚的笔记你都有认真记在心里。"),
        ],
        "shiori" => &[
            (Expr::Shy, "……嗯。正确。……稍微有点刮目相看。（把脸埋进书里）"),
            (Expr::Happy, "……一致。与原文完全吻合。……不错，{p}。"),
            (Expr::Normal, "……答对了。你的记忆力，比我想象的可靠。"),
        ],
        "hina" => &[
            (Expr::Happy, "呀——！前辈好帅！一击必杀！击掌击掌！"),
            (Expr::Happy, "冲呀——！完全正确！前辈简直像在赛道上全力冲刺一样！"),
            (Expr::Smug, "我就知道前辈一定可以的！不愧是小雏最崇拜的前辈！"),
        ],
        "rena" => &[
            (Expr::Surprised, "诶……居然没掉进陷阱？……哼～算你厉害，这次放过你♡"),
            (Expr::Shy, "居然被{p}同学看穿了呢……有点不甘心，但也挺让人心动的♡"),
            (Expr::Smug, "正解♪ 看来得给你准备更有挑战性的题才行了呢，小{p}～"),
        ],
        _ => &[(Expr::Happy, "答对了！继续保持这个势头，{p}！")],
    };
    let (expr, tpl) = variants[seed % variants.len()];
    (expr, tpl.replace("{p}", player))
}

pub fn render_wrong_reaction(
    char_id: &str,
    player: &str,
    answer: &str,
    explain: &str,
    page: usize,
    seed: usize,
) -> (Expr, String) {
    let variants: &[(Expr, &str)] = match char_id {
        "chinatsu" => &[
            (Expr::Angry, "真是的～！{p}，正确答案是「{ans}」啦！{exp}"),
            (Expr::Sad, "呜……差一点点！其实是「{ans}」哦，因为：{exp}"),
        ],
        "reika" => &[
            (Expr::Angry, "笨蛋！正确答案是「{ans}」！给本小姐听好了：{exp}"),
            (Expr::Smug, "哼，果然掉坑里了吧？应该是「{ans}」才对。{exp}"),
        ],
        "mio" => &[
            (Expr::Normal, "没关系的哦，{p}君。正确答案是「{ans}」，{exp}。我们再记一遍吧♪"),
            (Expr::Thinking, "哎呀，这个地方确实容易混淆呢。其实是「{ans}」哦——{exp}"),
        ],
        "shiori" => &[
            (Expr::Normal, "……不对。答案：「{ans}」。……第 {page} 页。{exp}"),
            (Expr::Thinking, "……偏差。修正为「{ans}」。依据：{exp}"),
        ],
        "hina" => &[
            (Expr::Surprised, "诶——前辈也踩坑了吗！答案是「{ans}」哦！{exp}，我们重跑一圈！"),
            (Expr::Happy, "没事没事！跌倒了爬起来就好！记住是「{ans}」——{exp}"),
        ],
        "rena" => &[
            (Expr::Smug, "答错了呢～♡ 惩罚是把「{ans}」在心里默念三遍哦？理由嘛：{exp}"),
            (Expr::Happy, "呵呵♪ 果然中了人家的陷阱呢。正解是「{ans}」，{exp}"),
        ],
        _ => &[(Expr::Normal, "可惜，正确答案是「{ans}」。{exp}")],
    };
    let (expr, tpl) = variants[seed % variants.len()];
    (
        expr,
        tpl.replace("{p}", player)
            .replace("{ans}", answer)
            .replace("{exp}", explain)
            .replace("{page}", &page.to_string()),
    )
}

pub fn render_ending_epilogue(kind: &str, heroine_id: &str, player: &str, doc_title: &str) -> Vec<String> {
    let h = get_character(heroine_id);
    match kind {
        "good" => match heroine_id {
            "chinatsu" => vec![
                format!("成绩单发下来的那天傍晚，海风吹过樱花坡道，花瓣落在《{}》的复习笔记上。", doc_title),
                format!("「{}……你真的合格了呢！」千夏转过身，眼眶微红却笑得比夕阳还要耀眼。", player),
                "「其实啊，每天拉着你来学习部，才不只是怕你留级……是因为我想一直和你并肩走下去啊，笨蛋。」".to_string(),
                "那一刻，我合上笔记，牵住了她的手。".to_string(),
            ],
            "reika" => vec![
                format!("考完《{}》的傍晚下起了雷阵雨，天台屋檐下只剩下我和丽华两个人。", doc_title),
                "她把透明雨伞悄悄往我这边倾了倾，耳尖红得像宝石。".to_string(),
                format!("「……干、干嘛一直盯着我看！这次你考得这么好，本小姐破例承认——{}，你是我最认可的搭档！」", player),
                "轰隆的雷声落下时，她微微发抖的手，却没有从我掌心抽走。".to_string(),
            ],
            "mio" => vec![
                format!("黄昏的学生会室飘进几片樱花，桌上摆着写满批注的《{}》讲义与两杯热茶。", doc_title),
                format!("「辛苦了，{}君。看着你一点一点走到这里，我真的很开心呢♪」", player),
                "总是温柔照顾着所有人的学生会长，第一次轻轻把头靠在了我的肩上。".to_string(),
                "「以后，偶尔也让我依赖一下你……可以吗？」".to_string(),
            ],
            "shiori" => vec![
                "闭馆铃声响过，旧图书馆只剩下窗边那盏绿罩台灯还亮着。".to_string(),
                format!("栞把整理好的《{}》知识卡片放进我手里，难得没有躲进书后。", doc_title),
                format!("「……{}。你记住了很多页。……但我更想记住的，是和你一起翻书的下午。」", player),
                "她唇角弯起一个几乎看不见、却温柔得让人屏息的弧度。".to_string(),
            ],
            "hina" => vec![
                "夕阳把操场跑道染成金红色，小雏高高举起一根接力棒朝我冲了过来。".to_string(),
                format!("「前辈前辈！《{}》满分通关的感觉超爽对吧！冲呀——！」", doc_title),
                "她停在我面前，微微喘着气，脸颊被晚霞映得通红。".to_string(),
                "「下一场比赛、下一个课题、还有以后的每一天——前辈都只能把接力棒交给我哦！」".to_string(),
            ],
            "rena" => vec![
                "海边无人车站的暮色渐渐沉进紫蓝，电车还没进站，海浪拍打着堤岸。".to_string(),
                format!("玲奈收起了平时捉弄人的笑容，把写满《{}》重点的便签折成星星放进我手里。", doc_title),
                format!("「呐，{}同学……我一直以为自己是过客。但谢谢你，认真接住了我的每一道题。」", player),
                "她伸出小指，轻声笑道：「这次没有陷阱哦——我们拉钩，明天也继续见吧♡」".to_string(),
            ],
            _ => vec![format!("在{}的陪伴下，你顺利攻克了《{}》！", h.name, doc_title)],
        },
        "normal" => vec![
            format!("放课后学习部里欢呼声一片，《{}》的课题总算稳稳过关！", doc_title),
            "长桌上堆着写满红蓝笔记的讲义和庆祝用的点心，大家挤在一起拍了一张合影。".to_string(),
            format!("「干得不错嘛，{}！」千夏、丽华、澪、栞、小雏、玲奈异口同声地笑着。", player),
            "「下次再遇到难啃的资料，也一起在学习部攻略掉吧！」".to_string(),
        ],
        _ => vec![
            format!("考试结果揭晓……《{}》还有几处关键知识点没拿稳。", doc_title),
            "绫濑老师喝了一口罐装咖啡，懒洋洋地敲了敲黑板：「啊——好麻烦。决定啦，全员陪你开一场特别补习会。」".to_string(),
            "大辅在旁边抱头哀嚎，而学习部的少女们却笑着翻开了你的错题本。".to_string(),
            format!("「没关系，{}！把错题本里那几道题刷掉，下次一定能拿下 Good End！」", player),
        ],
    }
}
