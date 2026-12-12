pub mod analyze;
pub mod characters;
pub mod director;
pub mod exporter;
pub mod model;
pub mod runtime;
pub mod writer;

use crate::analyze::analyze_document;
use crate::director::direct_game;
use crate::model::{Game, GenerateRequest, PageInput};
use crate::writer::sanitize_game;

/// 核心入口：任意文档页面 → 完整可玩的 Galgame 剧本 IR（L0 纯程序离线直出）
pub fn generate_game(req: GenerateRequest) -> Game {
    let total_pages = req.pages.len().max(1);
    let analyzed = analyze_document(&req.title, &req.pages, req.max_chapters);
    let mut game = direct_game(
        &req.title,
        &req.source_name,
        &req.player_name,
        &req.heroine,
        req.style,
        total_pages,
        analyzed,
    );
    sanitize_game(&mut game);
    game
}

/// 便捷入口：纯文本 / Markdown 直接转 Game
pub fn generate_from_text(
    title: &str,
    source_name: &str,
    player_name: &str,
    heroine: &str,
    style: model::StoryStyle,
    text: &str,
    max_chapters: usize,
) -> Game {
    let req = GenerateRequest {
        title: title.to_string(),
        source_name: source_name.to_string(),
        player_name: player_name.to_string(),
        heroine: heroine.to_string(),
        style,
        max_chapters,
        pages: vec![PageInput {
            page_number: 1,
            text: text.to_string(),
            lines: Vec::new(),
        }],
    };
    generate_game(req)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::exporter::{export_renpy, export_webgal};
    use crate::model::{Cmd, PromptView, StoryStyle};
    use crate::runtime::GameSession;
    use crate::writer::{apply_rewrite_response, build_rewrite_jobs};

    const SAMPLE_DOC: &str = r#"
# 第一章 极限与连续

极限是指当自变量趋近于某一定值时，函数值无限接近于某一确定常数的过程。
连续性：函数在某一点的极限值等于该点的函数值。
lim(x->0) sin(x)/x = 1
例如：当 x 趋近于 0 时，sin(x)/x 无限接近 1，这被称为第一重要极限。
注意：函数在某点有极限，并不一定意味着函数在该点有定义，更不意味着连续！

# 第二章 导数与微分

导数定义为函数增量与自变量增量之比在自变量增量趋近于零时的极限。
微分是指函数改变量的线性主部。
常见求导步骤：
- 确定复合函数的外层与内层结构
- 依次对每一层求导
- 将各层导数相乘（链式法则）
注意：可导一定连续，但连续不一定可导（如绝对值函数在原点处）。
"#;

    #[test]
    fn implicit_entrances_and_legacy_saves_have_one_character_per_slot() {
        use crate::model::{Cmd, Expr, Pos};
        let mut game = generate_from_text("Title", "doc.md", "Player", "mio", StoryStyle::Daily, SAMPLE_DOC, 4);
        assert!(game.chapters[1].start_page.is_some());
        game.chapters.truncate(1);
        game.chapters[0].script = ["mio", "hina", "reika", "chinatsu"].iter().map(|id| Cmd::Say {
            char_id: Some((*id).into()), expr: Some(Expr::Normal), text: (*id).into()
        }).collect();
        let mut session = GameSession::new(game);
        for count in [2, 3, 3] {
            let frame = session.step();
            assert_eq!(frame.chars.len(), count);
            for (i, ch) in frame.chars.iter().enumerate() {
                assert!(frame.chars[..i].iter().all(|other| other.pos != ch.pos));
            }
        }
        let mut saved = session.snapshot();
        saved.cursor = None;
        saved.chars.insert("kyouko".into(), (Expr::Normal, Pos::Center));
        let frame = session.restore(saved);
        assert_eq!(frame.chars.iter().filter(|c| c.pos == Pos::Center).count(), 1);
    }

    #[test]
    fn end_to_end_generate_play_and_export() {
        let mut game = generate_from_text(
            "高等数学速成",
            "calc.pdf",
            "悠真",
            "reika",
            StoryStyle::Daily,
            SAMPLE_DOC,
            6,
        );

        assert_eq!(game.heroine, "reika");
        // 序章 + 2 章 + 终章
        assert_eq!(game.chapters.len(), 4);

        // 验证 L2 润色接口可用
        let jobs = build_rewrite_jobs(&game);
        assert!(!jobs.is_empty());
        let first_line_idx = jobs[0].lines[0].cmd_index;
        let fake_llm = format!(
            r#"[{{"cmd_index": {}, "text": "海风拂过旧图书馆的窗台，新的攻略开始了。", "expr": "happy"}}]"#,
            first_line_idx
        );
        assert_eq!(apply_rewrite_response(&mut game, jobs[0].chapter_index, &fake_llm), 1);

        // 完整跑通运行时状态机（模拟玩家一路通关 + 全部答对）
        let mut session = GameSession::new(game.clone());
        let mut guard = 0;
        let mut saw_note = false;
        let mut saw_board = false;
        let mut saw_quiz = false;
        let mut saw_choice = false;

        loop {
            guard += 1;
            assert!(guard < 500, "runtime loop guard tripped");
            let frame = session.current_frame();
            match frame.prompt {
                PromptView::Ending { result } => {
                    assert!(result.correct >= 2);
                    assert_eq!(result.kind, "good");
                    break;
                }
                PromptView::Note { .. } => {
                    saw_note = true;
                    session.step();
                }
                PromptView::Board { .. } => {
                    saw_board = true;
                    session.step();
                }
                PromptView::Quiz { id, .. } => {
                    saw_quiz = true;
                    // 查找该题正确答案以验证 Good End
                    let ans = find_quiz_answer(&game, &id).unwrap_or(0);
                    session.choose(ans);
                }
                PromptView::Choice { .. } => {
                    saw_choice = true;
                    let reaction = session.choose(0);
                    let saved = session.snapshot();
                    let restored = session.restore(saved);
                    assert_eq!(serde_json::to_value(restored).unwrap(), serde_json::to_value(reaction).unwrap());
                }
                _ => {
                    session.step();
                }
            }
        }

        assert!(saw_note, "expected at least one knowledge note card");
        assert!(saw_board, "expected blackboard formula view");
        assert!(saw_quiz, "expected at least one quiz");
        assert!(saw_choice, "expected at least one galgame choice");
        assert!(!session.notes().is_empty());

        // 验证存读档快照
        let snap = session.snapshot();
        let snap_json = serde_json::to_string(&snap).unwrap();
        let restored: model::RuntimeSnapshot = serde_json::from_str(&snap_json).unwrap();
        let mut session2 = GameSession::new(game.clone());
        let f2 = session2.restore(restored);
        assert!(f2.finished);

        // 验证导出 WebGAL 与 Ren'Py
        let wg = export_webgal(&game);
        assert!(wg.contains_key("config.txt"));
        assert!(wg.contains_key("scene/start.txt"));
        assert!(wg.contains_key("scene/ch_1.txt"));

        let rpy = export_renpy(&game);
        assert!(rpy.contains("label start:"));
        assert!(rpy.contains("define reika = Character"));
    }

    #[test]
    fn wrong_answers_record_wrong_bank_and_remedial_end() {
        let game = generate_from_text(
            "数据结构",
            "ds.pdf",
            "悠真",
            "shiori",
            StoryStyle::Mystery,
            SAMPLE_DOC,
            4,
        );
        let mut session = GameSession::new(game.clone());
        let mut guard = 0;
        loop {
            guard += 1;
            assert!(guard < 500);
            match session.current_frame().prompt {
                PromptView::Ending { result } => {
                    assert_eq!(result.kind, "remedial");
                    assert!(result.wrong >= 2);
                    assert!(!session.wrong_quizzes().is_empty());
                    break;
                }
                PromptView::Quiz { id, options, .. } => {
                    let ans = find_quiz_answer(&game, &id).unwrap_or(0);
                    let wrong_idx = (ans + 1) % options.len().max(1);
                    session.choose(wrong_idx);
                }
                PromptView::Choice { .. } => {
                    session.choose(0);
                }
                _ => {
                    session.step();
                }
            }
        }
    }

    #[test]
    fn english_document_and_all_six_heroines() {
        let en = r#"
Chapter 1 Neural Networks
Backpropagation is defined as an algorithm for computing gradients of the loss function with respect to network weights.
For example: updating weights iteratively reduces prediction error on training batches.
Warning: learning rates that are too large can cause training divergence.
"#;
        for h in ["chinatsu", "reika", "mio", "shiori", "hina", "rena"] {
            let g = generate_from_text("Deep Learning", "dl.pdf", "悠真", h, StoryStyle::Romcom, en, 4);
            assert_eq!(g.heroine, h);
            assert_eq!(g.cast.len(), 5);
            assert!(g.chapters.len() >= 3);
        }
    }

    #[test]
    fn late_warning_is_taught_before_its_quiz_and_cannot_be_rewritten() {
        let lines = (0..18).map(|i| format!("我们依次观察样本的第{}次变化。", i))
            .collect::<Vec<_>>().join("\n");
        let text = format!("# 样本观察\n{}\n注意：最终读数必须在刻度稳定之后记录。",lines);
        let mut game = generate_from_text("观察","notes.md","悠真","chinatsu",StoryStyle::Daily,&text,1);
        let ch = &game.chapters[1];
        let (q, _) = ch.script.iter().enumerate().find(|(_, c)| matches!(c, Cmd::Quiz {is_boss:true,..})).unwrap();
        let cue = ch.source_at(q).unwrap();
        let (talk, _) = ch.script[..q].iter().enumerate().find(|(i,c)|
            matches!(c,Cmd::Say{text,..} if text.contains("刻度稳定")) && ch.source_at(*i).map(|s| &s.id)==Some(&cue.id)).unwrap();
        assert!(ch.script.iter().filter(|c| matches!(c,Cmd::Chapter{..})).count() >= 2);
        let patch = serde_json::json!([{"cmd_index":talk, "text":"改动数值"}]);
        assert_eq!(apply_rewrite_response(&mut game,1,&patch.to_string()),0);
    }

    #[test]
    fn malformed_or_duplicate_rewrite_is_atomic() {
        let mut game = generate_from_text("观察","notes.md","悠真","chinatsu",StoryStyle::Daily,SAMPLE_DOC,2);
        let job = &build_rewrite_jobs(&game)[0];
        let k = job.chapter_index;
        let idx = job.lines[0].cmd_index;
        let original = serde_json::to_string(&game).unwrap();
        let good = serde_json::json!({"cmd_index":idx,"text":"明天还在图书馆等你。"});
        for item in [good.clone(),serde_json::json!({"cmd_index":999999,"text":"越界"}),
                     serde_json::json!({"cmd_index":job.lines[1].cmd_index,"text":"长".repeat(241)})] {
            let patch=serde_json::json!([good,item]).to_string();
            assert_eq!(apply_rewrite_response(&mut game,k,&patch),0);
            assert_eq!(serde_json::to_string(&game).unwrap(),original);
        }
        let fenced=format!("\x60\x60\x60json\n[{good}]\n\x60\x60\x60");
        assert_eq!(apply_rewrite_response(&mut game,k,&fenced),1);
    }

    #[test]
    fn invalid_route_falls_back_consistently_and_lists_are_fully_spoken() {
        let input = "# 讲义\n- 观察样本\n- 整理数据\n- 初步估算\n- 计算平均值\n- 复核误差\n- 保存最终记录";
        let game = generate_from_text("实验", "x.md", "悠真", "unknown", StoryStyle::Daily, input, 1);
        assert_eq!(game.heroine, "chinatsu");
        assert_eq!(game.cast.first(), Some(&game.heroine));
        assert!(game.cast.iter().all(|id| characters::is_known_character(id)));
        let chapter = &game.chapters[1];
        assert!(chapter.script.iter().any(|cmd| matches!(cmd,
            Cmd::Say { text, .. } if text.contains("保存最终记录"))));
    }

    #[test]
    fn warning_quiz_uses_source_terms_without_giving_away_the_answer() {
        let input = "# 课程\n甲项是指第一次观察得到的数值。\n乙项是指多次计算得到的数值。\n丙项是指最后复核得到的数值。\n注意：乙项必须在重复测量之后记录。";
        let game = generate_from_text("实验", "x.md", "悠真", "mio", StoryStyle::Daily, input, 1);
        let (question, options, answer) = game.chapters[1].script.iter().find_map(|cmd| match cmd {
            Cmd::Quiz { is_boss: true, question, options, answer, .. } => Some((question, options, *answer)),
            _ => None,
        }).unwrap();
        assert_eq!(options[answer], "乙项");
        assert!(question.contains("【____】必须在重复测量之后记录"));
        assert!(!question.contains("乙项"));
        assert_eq!(options.len(), 3);
    }

    #[test]
    fn image_pages_keep_locations_and_finish_without_grades() {
        let game = generate_game(GenerateRequest { title:"图册".into(), source_name:"图册.pdf".into(),
            player_name:"悠真".into(), heroine:"mio".into(), style: StoryStyle::Daily, max_chapters:2,
            pages:(1..=2).map(|page_number|PageInput {page_number, text:String::new(), lines:vec![]}).collect() });
        let mut session = GameSession::new(game);
        let mut seen_second = false;
        for _ in 0..160 {
            let frame = session.current_frame();
            if frame.source_cue.as_ref().map(|s|s.page)==Some(2) {
                seen_second = true;
                let saved = session.snapshot();
                assert_eq!(session.restore(saved).source_cue.unwrap().page,2);
            }
            match frame.prompt {
                PromptView::Ending{result} => {
                    assert!(seen_second); assert_eq!(result.kind,"reading"); assert_eq!(result.correct+result.wrong,0); return;
                }
                PromptView::Choice{..} => {session.choose(0);}
                _ => {session.step();}
            }
        }
        panic!("reading route did not finish")
    }

    #[test]
    fn a_picture_between_text_pages_is_part_of_the_story() {
        let pages = ["这里说明资料背景。", "", "这里解释最后的观察结果。"].into_iter().enumerate()
            .map(|(i,text)|PageInput {page_number:i+1, text:text.into(), lines:vec![]}).collect();
        let game = generate_game(GenerateRequest {title:"混合材料".into(),source_name:"sample.pdf".into(),
            player_name:"悠真".into(),heroine:"mio".into(),style:StoryStyle::Daily,max_chapters:1,pages});
        let mut seen = std::collections::BTreeSet::new();
        for chapter in game.chapters { for span in chapter.sources { seen.insert(span.cue.page); } }
        assert_eq!(seen.into_iter().collect::<Vec<_>>(),vec![1,2,3]);
    }

    fn find_quiz_answer(game: &Game, quiz_id: &str) -> Option<usize> {
        for ch in &game.chapters {
            for cmd in &ch.script {
                if let model::Cmd::Quiz { id, answer, .. } = cmd {
                    if id == quiz_id {
                        return Some(*answer);
                    }
                }
            }
        }
        None
    }
}
