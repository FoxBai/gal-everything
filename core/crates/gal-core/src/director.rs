use crate::analyze::{truncate_chars, AnalyzedChapter, ContentBlock};
use crate::characters::{build_cast, get_character};
use crate::model::{SourceCue, SourceSpan, BgmId, Chapter, ChoiceOption, Cmd, EffectName, Expr, Game, Pos, StoryStyle};

/// 导演模块：按经典校园 Galgame 结构（共通线序章 → 章节学习 + 路线选择 + Boss题 + 大辅好感情报 → 期末大考）
/// 把分析好的章节编排成完整的 Game 剧本 IR。
pub fn direct_game(
    title: &str,
    source_name: &str,
    player_name: &str,
    heroine: &str,
    style: StoryStyle,
    total_pages: usize,
    analyzed: Vec<AnalyzedChapter>,
) -> Game {
    let cast = build_cast(heroine);
    let primary = cast[0].clone();
    let partner_a = cast[1].clone();
    let partner_b = cast[2].clone();

    let mut chapters: Vec<Chapter> = Vec::new();
    let mut note_seq = 1usize;
    let mut quiz_seq = 1usize;

    // 0. 经典共通线序章
    chapters.push(build_prologue(
        title,
        player_name,
        &primary,
        &partner_a,
        &partner_b,
        style,
        analyzed.len(),
    ));

    // 1..N. 各知识点章节
    let total_ch = analyzed.len();
    for (idx, ch) in analyzed.into_iter().enumerate() {
        let (script, sources) = direct_chapter(
            idx,
            total_ch,
            &ch,
            player_name,
            &primary,
            &partner_a,
            &partner_b,
            style,
            &mut note_seq,
            &mut quiz_seq,
        );
        chapters.push(Chapter {
            id: format!("ch_{}", idx + 1),
            title: ch.title,
            summary: ch.summary,
            source: "L0-director".to_string(),
            start_page: Some(ch.start_page),
            sources,
            script,
        });
    }

    // 终章：期末考结算触发点（实际结局由 Runtime 根据好感与正确率动态结算）
    chapters.push(build_epilogue_leadin(title, player_name, &primary, &partner_a));

    Game {
        id: make_game_id(title, &primary),
        title: title.to_string(),
        source_name: source_name.to_string(),
        player_name: player_name.to_string(),
        heroine: primary,
        cast,
        style,
        total_pages: total_pages.max(1),
        chapters,
    }
}

fn make_game_id(title: &str, heroine: &str) -> String {
    let hash: u64 = title
        .bytes()
        .chain(heroine.bytes())
        .fold(0xcbf29ce484222325u64, |acc, b| {
            (acc ^ b as u64).wrapping_mul(0x100000001b3)
        });
    format!("gal_{:012x}", hash & 0xffffffffffff)
}

fn build_prologue(
    doc_title: &str,
    player: &str,
    primary: &str,
    partner_a: &str,
    partner_b: &str,
    style: StoryStyle,
    chapter_count: usize,
) -> Chapter {
    let p_char = get_character(primary);
    let a_char = get_character(partner_a);
    let b_char = get_character(partner_b);

    let opening_bg = match style {
        StoryStyle::Romcom => "sakura_slope_sunset",
        StoryStyle::Mystery => "library_evening",
        _ => "clubroom_day",
    };

    let mut s = vec![
        Cmd::Chapter {
            title: "序章 · 放课后学习部".to_string(),
            subtitle: format!("今日课题：《{}》（共 {} 章）", truncate_chars(doc_title, 26), chapter_count),
        },
        Cmd::Bg {
            id: opening_bg.to_string(),
        },
        Cmd::Bgm { id: BgmId::Daily },
        Cmd::Say {
            char_id: None,
            text: "放学后的铃声回荡在私立星见学园的走廊里。窗外海风吹过樱花坡道，旧图书馆二楼的木门正微微敞开。".to_string(),
            expr: None,
        },
        Cmd::Show {
            char_id: "kyouko".to_string(),
            expr: Expr::Normal,
            pos: Pos::Center,
        },
        Cmd::Say {
            char_id: Some("kyouko".to_string()),
            text: format!(
                "啊——好麻烦……{}，你这次要是再搞不定《{}》，暑假就乖乖留校补习吧。",
                player,
                truncate_chars(doc_title, 24)
            ),
            expr: Some(Expr::Smug),
        },
        Cmd::Say {
            char_id: None,
            text: "班主任绫濑老师喝了一口罐装咖啡，把厚厚一叠打印好的资料拍在了学习部的长桌上。".to_string(),
            expr: None,
        },
        Cmd::Hide {
            char_id: "kyouko".to_string(),
        },
        Cmd::Show {
            char_id: primary.to_string(),
            expr: Expr::Happy,
            pos: Pos::Center,
        },
        Cmd::Say {
            char_id: Some(primary.to_string()),
            text: format!("{}（{}）：「{}」", p_char.name, p_char.archetype, p_char.tagline),
            expr: Some(Expr::Happy),
        },
        Cmd::Show {
            char_id: primary.to_string(),
            expr: Expr::Normal,
            pos: Pos::Left,
        },
        Cmd::Show {
            char_id: partner_a.to_string(),
            expr: Expr::Normal,
            pos: Pos::Right,
        },
        Cmd::Say {
            char_id: Some(partner_a.to_string()),
            text: format!("今天我也来帮忙吧！《{}》分成 {} 个阶段，我们一章一章攻略掉！", truncate_chars(doc_title, 20), chapter_count),
            expr: Some(Expr::Happy),
        },
        Cmd::Hide {
            char_id: partner_a.to_string(),
        },
        Cmd::Show {
            char_id: partner_b.to_string(),
            expr: Expr::Thinking,
            pos: Pos::Right,
        },
        Cmd::Say {
            char_id: Some(partner_b.to_string()),
            text: format!("重点卡片都会自动收进你的【知识手账】，答错的题也会记入【错题本】，放心开始吧，{}。", player),
            expr: Some(Expr::Normal),
        },
        Cmd::Choice {
            prompt: "正式翻开第一页之前，你决定先向谁打招呼？".to_string(),
            options: vec![
                ChoiceOption {
                    label: format!("坐在 {} 旁边，拜托她多多关照", p_char.name),
                    char_id: primary.to_string(),
                    delta: 5,
                    reply_expr: Expr::Shy,
                    reply_text: format!("嗯、嗯！那就由我坐在你旁边盯着你学吧，{}！可不许走神哦。", player),
                },
                ChoiceOption {
                    label: format!("向 {} 请教今天最该小心的坑", a_char.name),
                    char_id: partner_a.to_string(),
                    delta: 4,
                    reply_expr: Expr::Smug,
                    reply_text: "觉悟不错嘛！待会儿出题的时候，我可不会手下留情哦。".to_string(),
                },
                ChoiceOption {
                    label: format!("和 {} 一起先翻一遍目录结构", b_char.name),
                    char_id: partner_b.to_string(),
                    delta: 4,
                    reply_expr: Expr::Happy,
                    reply_text: "先把握整体脉络是好习惯呢，这样后面的知识点一下子就能串起来。".to_string(),
                },
            ],
        },
    ];

    s.push(Cmd::Hide {
        char_id: partner_b.to_string(),
    });

    Chapter {
        id: "prologue".to_string(),
        title: "序章 · 放课后学习部".to_string(),
        summary: format!("在星见学园学习部开启《{}》的攻略之旅", truncate_chars(doc_title, 24)),
        source: "template".to_string(),
        start_page: None,
        sources: Vec::new(),
        script: s,
    }
}

#[allow(clippy::too_many_arguments)]
fn direct_chapter(
    idx: usize,
    total_ch: usize,
    ch: &AnalyzedChapter,
    player: &str,
    primary: &str,
    partner_a: &str,
    partner_b: &str,
    style: StoryStyle,
    note_seq: &mut usize,
    quiz_seq: &mut usize,
) -> (Vec<Cmd>, Vec<SourceSpan>) {
    let mut sources = Vec::new();
    let mut s: Vec<Cmd> = Vec::new();
    let bg = pick_chapter_bg(idx, total_ch, style);

    s.push(Cmd::Chapter {
        title: format!("第 {} 章 · {}", idx + 1, truncate_chars(&ch.title, 28)),
        subtitle: format!("原文第 {}–{} 页 · {}", ch.start_page, ch.end_page, truncate_chars(&ch.summary, 32)),
    });
    s.push(Cmd::Bg { id: bg.to_string() });
    s.push(Cmd::Bgm {
        id: if idx % 2 == 0 { BgmId::Daily } else { BgmId::Thinking },
    });

    // 绫濑老师开场布置本章课题
    s.push(Cmd::Show {
        char_id: "kyouko".to_string(),
        expr: Expr::Normal,
        pos: Pos::Center,
    });
    s.push(Cmd::Say {
        char_id: Some("kyouko".to_string()),
        text: format!(
            "好了，第 {} 阶段的任务是「{}」（原文第 {}–{} 页）。{}，打起精神来哦～",
            idx + 1,
            truncate_chars(&ch.title, 26),
            ch.start_page,
            ch.end_page,
            player
        ),
        expr: Some(Expr::Smug),
    });
    s.push(Cmd::Hide {
        char_id: "kyouko".to_string(),
    });

    // 主攻女主 + 搭档登场
    s.push(Cmd::Show {
        char_id: primary.to_string(),
        expr: Expr::Normal,
        pos: Pos::Left,
    });
    s.push(Cmd::Show {
        char_id: partner_a.to_string(),
        expr: Expr::Normal,
        pos: Pos::Right,
    });

    let mut active_right = partner_a.to_string();

    let cue_for = |block: usize| {
        let (page, excerpt) = ch.blocks[block].source();
        SourceCue { id: format!("ch{}_b{}", idx + 1, block + 1), page, excerpt: excerpt.to_owned() }
    };
    for (b_idx, block) in ch.blocks.iter().enumerate() {
        let start = s.len();
        if b_idx > 0 && b_idx % 16 == 0 {
            s.push(Cmd::Chapter {
                title: format!("{} · 第 {} 幕", ch.title, b_idx / 16 + 1),
                subtitle: format!("原文第 {} 页", block.source().0),
            });
        }
        match block {
            ContentBlock::Definition { term, def, page } => {
                // 主攻女主先抛疑问，再由讲解/定义角色给出精准定义 + 知识卡
                s.push(Cmd::Say {
                    char_id: Some(primary.to_string()),
                    text: format!("等一下，第 {} 页这里提到一个关键概念——「{}」，具体该怎么理解？", page, term),
                    expr: Some(Expr::Thinking),
                });
                let def_speaker = pick_best(&[partner_b, primary, partner_a], "shiori", "mio");
                ensure_right(&mut s, &mut active_right, primary, &def_speaker, Expr::Normal);
                s.push(Cmd::Say {
                    char_id: Some(def_speaker.clone()),
                    text: format!("记下来吧：「{}」——{}", term, def),
                    expr: Some(Expr::Normal),
                });
                s.push(Cmd::Effect { name: EffectName::Sparkle });
                s.push(Cmd::Note {
                    id: format!("note_{}", *note_seq),
                    title: term.clone(),
                    content: def.clone(),
                    page: *page,
                });
                *note_seq += 1;
            }
            ContentBlock::Formula { title, expr, page } => {
                s.push(Cmd::Say {
                    char_id: Some(primary.to_string()),
                    text: format!("这里有一个重点表达式（第 {} 页），我抄到黑板上大家一起看！", page),
                    expr: Some(Expr::Happy),
                });
                s.push(Cmd::Board {
                    title: title.clone(),
                    content: expr.clone(),
                    page: *page,
                });
            }
            ContentBlock::List { title, items, page } => {
                let list_speaker = pick_best(&[primary, partner_a, partner_b], "hina", "mio");
                ensure_right(&mut s, &mut active_right, primary, &list_speaker, Expr::Happy);
                s.push(Cmd::Say {
                    char_id: Some(list_speaker.clone()),
                    text: format!("关于「{}」（第 {} 页），原文整理了 {} 条要点，我来一条条数给你听：", title, page, items.len()),
                    expr: Some(Expr::Happy),
                });
                for (i, item) in items.iter().take(5).enumerate() {
                    let sp = if i % 2 == 0 { list_speaker.as_str() } else { primary };
                    s.push(Cmd::Say {
                        char_id: Some(sp.to_string()),
                        text: format!("第 {} 条：{}", i + 1, item),
                        expr: Some(if i % 2 == 0 { Expr::Normal } else { Expr::Thinking }),
                    });
                }
                s.push(Cmd::Note {
                    id: format!("note_{}", *note_seq),
                    title: title.clone(),
                    content: items
                        .iter()
                        .enumerate()
                        .map(|(i, it)| format!("{}. {}", i + 1, it))
                        .collect::<Vec<_>>()
                        .join("\n"),
                    page: *page,
                });
                *note_seq += 1;
            }
            ContentBlock::Example { text, page } => {
                let ex_speaker = pick_best(&[primary, partner_a, partner_b], "hina", "chinatsu");
                ensure_right(&mut s, &mut active_right, primary, &ex_speaker, Expr::Happy);
                s.push(Cmd::Say {
                    char_id: Some(ex_speaker),
                    text: format!("看这个例子一下子就懂啦（第 {} 页）：{}", page, text),
                    expr: Some(Expr::Happy),
                });
            }
            ContentBlock::Warning { text, page } => {
                // 经典误区演出：大辅跳出来说反话 → 丽华/主攻女主震屏纠正！
                ensure_right(&mut s, &mut active_right, primary, "daisuke", Expr::Smug);
                s.push(Cmd::Say {
                    char_id: Some("daisuke".to_string()),
                    text: format!("兄弟！这还不简单嘛，大概差不多就行了吧？……诶？{}你干嘛这么看我？", get_character(primary).name),
                    expr: Some(Expr::Smug),
                });
                s.push(Cmd::Effect { name: EffectName::Shake });
                let corrector = pick_best(&[partner_a, primary, partner_b], "reika", "shiori");
                ensure_right(&mut s, &mut active_right, primary, &corrector, Expr::Angry);
                s.push(Cmd::Say {
                    char_id: Some(corrector),
                    text: format!("才不行呢！第 {} 页特意标了易错点，听好了：{}", page, text),
                    expr: Some(Expr::Angry),
                });
                s.push(Cmd::Note {
                    id: format!("note_{}", *note_seq),
                    title: format!("易错提醒 · P{}", page),
                    content: text.clone(),
                    page: *page,
                });
                *note_seq += 1;
            }
            ContentBlock::Paragraph { text, .. } => {
                let sp = if b_idx % 2 == 0 {
                    primary.to_string()
                } else {
                    if b_idx % 4 == 1 {
                        partner_a.to_string()
                    } else {
                        partner_b.to_string()
                    }
                };
                ensure_right(&mut s, &mut active_right, primary, &sp, Expr::Normal);
                let expr = if b_idx % 3 == 0 {
                    Expr::Normal
                } else if b_idx % 3 == 1 {
                    Expr::Thinking
                } else {
                    Expr::Happy
                };
                s.push(Cmd::Say {
                    char_id: Some(sp),
                    text: text.clone(),
                    expr: Some(expr),
                });
            }
        }
        sources.push(SourceSpan { start, end: s.len(), cue: cue_for(b_idx) });
    }

    // 章节互动问答（选项 = 知识问答）
    if !ch.quizzes.is_empty() {
        s.push(Cmd::Bgm { id: BgmId::Tense });
        for q in &ch.quizzes {
            let quiz_master = if q.is_boss {
                pick_best(&[partner_a, partner_b, primary], "rena", "reika")
            } else {
                primary.to_string()
            };
            ensure_right(&mut s, &mut active_right, primary, &quiz_master, Expr::Smug);
            if q.is_boss {
                s.push(Cmd::Effect { name: EffectName::Flash });
                s.push(Cmd::Say {
                    char_id: Some(quiz_master.clone()),
                    text: format!("这一章的压轴 Boss 题来了哦，{}！答对的话有额外好感奖励～", player),
                    expr: Some(Expr::Smug),
                });
            } else {
                s.push(Cmd::Say {
                    char_id: Some(quiz_master.clone()),
                    text: format!("趁热打铁，来检验一下刚刚学的内容吧，{}！", player),
                    expr: Some(Expr::Happy),
                });
            }

            let start = s.len();
            s.push(Cmd::Quiz {
                id: format!("quiz_{}", *quiz_seq),
                char_id: quiz_master,
                question: q.question.clone(),
                options: q.options.clone(),
                answer: q.answer,
                explain: q.explain.clone(),
                page: q.page,
                is_boss: q.is_boss,
            });
            sources.push(SourceSpan {start, end: s.len(), cue: cue_for(q.block)});
            *quiz_seq += 1;
        }
    }

    // 每隔一章穿插经典 Galgame 幕间：课间好感选择 + 大辅情报
    if idx % 2 == 1 {
        s.push(Cmd::Bgm { id: BgmId::Warm });
        s.push(Cmd::Bg {
            id: if style == StoryStyle::Romcom {
                "cafe_afternoon".to_string()
            } else {
                "rooftop_sunset".to_string()
            },
        });
        ensure_right(&mut s, &mut active_right, primary, "daisuke", Expr::Smug);
        s.push(Cmd::Say {
            char_id: Some("daisuke".to_string()),
            text: format!(
                "喂，兄弟，课间情报时间！我看{}刚才讲题的时候一直偷瞄你笔记呢，趁现在买瓶饮料递过去吧！",
                get_character(primary).name
            ),
            expr: Some(Expr::Smug),
        });
        s.push(Cmd::Hide {
            char_id: "daisuke".to_string(),
        });
        active_right.clear();

        let p_name = get_character(primary).name;
        let a_name = get_character(partner_a).name;
        s.push(Cmd::Choice {
            prompt: "夕阳西下，课间休息时间你打算做点什么？".to_string(),
            options: vec![
                ChoiceOption {
                    label: format!("买一杯热饮递给 {}，顺便请教难点", p_name),
                    char_id: primary.to_string(),
                    delta: 6,
                    reply_expr: Expr::Shy,
                    reply_text: format!("诶、特意给我买的？……谢谢你，{}。下一章我们继续加油吧！", player),
                },
                ChoiceOption {
                    label: format!("把整理好的笔记分享给 {}", a_name),
                    char_id: partner_a.to_string(),
                    delta: 5,
                    reply_expr: Expr::Happy,
                    reply_text: "字虽然有点潦草，但重点抓得挺准嘛！不错不错。".to_string(),
                },
            ],
        });
    }

    // 章末总结
    s.push(Cmd::Hide {
        char_id: primary.to_string(),
    });
    if !active_right.is_empty() && active_right != primary {
        s.push(Cmd::Hide {
            char_id: active_right,
        });
    }
    s.push(Cmd::Show {
        char_id: "kyouko".to_string(),
        expr: Expr::Normal,
        pos: Pos::Center,
    });
    s.push(Cmd::Say {
        char_id: Some("kyouko".to_string()),
        text: format!("第 {} 章到此结束。本节小结：{}。休息一下，准备进下一章吧。", idx + 1, ch.summary),
        expr: Some(Expr::Normal),
    });
    s.push(Cmd::Hide {
        char_id: "kyouko".to_string(),
    });

    (s, sources)
}

fn build_epilogue_leadin(
    doc_title: &str,
    player: &str,
    primary: &str,
    partner_a: &str,
) -> Chapter {
    let p_char = get_character(primary);
    Chapter {
        id: "finale".to_string(),
        title: "终章 · 期末成果揭晓".to_string(),
        summary: "迎战最终考核，解锁对应结局 CG".to_string(),
        source: "template".to_string(),
        start_page: None,
        sources: Vec::new(),
        script: vec![
            Cmd::Chapter {
                title: "终章 · 放课后的答卷".to_string(),
                subtitle: format!("《{}》全部章节攻略完成", truncate_chars(doc_title, 24)),
            },
            Cmd::Bg {
                id: "clubroom_sunset".to_string(),
            },
            Cmd::Bgm { id: BgmId::Warm },
            Cmd::Show {
                char_id: primary.to_string(),
                expr: Expr::Happy,
                pos: Pos::Left,
            },
            Cmd::Show {
                char_id: partner_a.to_string(),
                expr: Expr::Normal,
                pos: Pos::Right,
            },
            Cmd::Say {
                char_id: Some(primary.to_string()),
                text: format!("终于把《{}》从头到尾都过完一遍了呢，{}！", truncate_chars(doc_title, 22), player),
                expr: Some(Expr::Happy),
            },
            Cmd::Say {
                char_id: Some(partner_a.to_string()),
                text: "接下来就看你的答题正确率和大家的羁绊，会迎来怎样的结局了……".to_string(),
                expr: Some(Expr::Smug),
            },
            Cmd::Say {
                char_id: None,
                text: format!("夕阳照亮了{}的侧脸。我深吸一口气，翻开了最终的成绩单——", p_char.name),
                expr: None,
            },
        ],
    }
}

fn pick_chapter_bg(idx: usize, total: usize, style: StoryStyle) -> &'static str {
    let pool: &[&str] = match style {
        StoryStyle::Daily => &["clubroom_day", "classroom_day", "clubroom_sunset", "corridor_day", "cafe_afternoon"],
        StoryStyle::Romcom => &["clubroom_day", "cafe_afternoon", "sakura_slope_sunset", "rooftop_sunset", "classroom_sunset"],
        StoryStyle::Hotblood => &["classroom_day", "playground_sunset", "rooftop_sunset", "clubroom_sunset"],
        StoryStyle::Mystery => &["library_evening", "study_night", "clubroom_sunset", "seaside_station_sunset"],
    };
    if idx + 1 == total {
        "clubroom_sunset"
    } else {
        pool[idx % pool.len()]
    }
}

fn pick_best(cast: &[&str], pref1: &str, pref2: &str) -> String {
    if cast.contains(&pref1) {
        pref1.to_string()
    } else if cast.contains(&pref2) {
        pref2.to_string()
    } else {
        cast[0].to_string()
    }
}

fn ensure_right(s: &mut Vec<Cmd>, active_right: &mut String, primary: &str, speaker: &str, expr: Expr) {
    if speaker == primary {
        return;
    }
    if active_right != speaker {
        if !active_right.is_empty() && active_right != primary {
            s.push(Cmd::Hide {
                char_id: active_right.clone(),
            });
        }
        s.push(Cmd::Show {
            char_id: speaker.to_string(),
            expr,
            pos: Pos::Right,
        });
        *active_right = speaker.to_string();
    }
}
