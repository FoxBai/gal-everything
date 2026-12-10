use crate::characters::{
    get_character, render_correct_reaction, render_ending_epilogue, render_wrong_reaction,
};
use crate::model::{
    AffectionToast, BacklogEntry, BgmId, Cmd, CollectedNote, EffectName, EndingResult, Expr, Game,
    Pos, PromptView, RenderFrame, RuntimeSnapshot, StageChar, WrongQuizRecord,
};
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, VecDeque};

#[derive(Debug, Clone, Serialize, Deserialize)]
enum PendingInteractive {
    Quiz {
        id: String,
        chapter_title: String,
        char_id: String,
        question: String,
        options: Vec<String>,
        answer: usize,
        explain: String,
        page: usize,
        is_boss: bool,
    },
    Choice {
        options: Vec<crate::model::ChoiceOption>,
    },
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub(crate) struct PlaybackCursor {
    next_pc: usize,
    frame: RenderFrame,
    pending: Option<PendingInteractive>,
    injected: VecDeque<Cmd>,
}

pub struct GameSession {
    game: Game,
    flat: Vec<(usize, usize)>,
    pc: usize,
    injected: VecDeque<Cmd>,
    bg: String,
    bgm: BgmId,
    chars: BTreeMap<String, (Expr, Pos)>,
    active_cg: Option<String>,
    affection: BTreeMap<String, i32>,
    streak: usize,
    correct: usize,
    wrong: usize,
    backlog: Vec<BacklogEntry>,
    notes: Vec<CollectedNote>,
    wrong_quizzes: Vec<WrongQuizRecord>,
    unlocked_cgs: Vec<String>,
    pending: Option<PendingInteractive>,
    current_chapter_index: usize,
    current_chapter_title: String,
    finished: bool,
    last_frame: Option<RenderFrame>,
}

impl GameSession {
    pub fn new(game: Game) -> Self {
        let mut flat = Vec::new();
        for (ch_idx, ch) in game.chapters.iter().enumerate() {
            flat.extend((0..ch.script.len()).map(|cmd| (ch_idx, cmd)));
        }

        let mut affection = BTreeMap::new();
        for cid in &game.cast {
            if get_character(cid).romanceable {
                affection.insert(cid.clone(), 0);
            }
        }
        affection.entry(game.heroine.clone()).or_insert(0);

        let first_title = game
            .chapters
            .first()
            .map(|c| c.title.clone())
            .unwrap_or_else(|| game.title.clone());

        let mut session = Self {
            game,
            flat,
            pc: 0,
            injected: VecDeque::new(),
            bg: "clubroom_day".to_string(),
            bgm: BgmId::Daily,
            chars: BTreeMap::new(),
            active_cg: None,
            affection,
            streak: 0,
            correct: 0,
            wrong: 0,
            backlog: Vec::new(),
            notes: Vec::new(),
            wrong_quizzes: Vec::new(),
            unlocked_cgs: Vec::new(),
            pending: None,
            current_chapter_index: 0,
            current_chapter_title: first_title,
            finished: false,
            last_frame: None,
        };
        let frame = session.advance();
        session.last_frame = Some(frame);
        session
    }

    fn show_character(&mut self, id: String, expr: Expr, pos: Pos) {
        self.chars.retain(|_, (_, occupied)| *occupied != pos);
        self.chars.insert(id, (expr, pos));
    }

    pub fn current_frame(&self) -> RenderFrame {
        self.last_frame.clone().expect("session always initialized with a frame")
    }

    pub fn backlog(&self) -> &[BacklogEntry] {
        &self.backlog
    }

    pub fn notes(&self) -> &[CollectedNote] {
        &self.notes
    }

    pub fn wrong_quizzes(&self) -> &[WrongQuizRecord] {
        &self.wrong_quizzes
    }

    pub fn snapshot(&self) -> RuntimeSnapshot {
        RuntimeSnapshot {
            pc: self.pc.saturating_sub(1),
            cursor: self.last_frame.clone().map(|frame| PlaybackCursor {
                next_pc: self.pc,
                frame,
                pending: self.pending.clone(),
                injected: self.injected.clone(),
            }),
            bg: self.bg.clone(),
            bgm: self.bgm,
            chars: self.chars.clone(),
            active_cg: self.active_cg.clone(),
            affection: self.affection.clone(),
            streak: self.streak,
            correct: self.correct,
            wrong: self.wrong,
            backlog: self.backlog.clone(),
            notes: self.notes.clone(),
            wrong_quizzes: self.wrong_quizzes.clone(),
            unlocked_cgs: self.unlocked_cgs.clone(),
            finished: self.finished,
        }
    }

    pub fn restore(&mut self, snap: RuntimeSnapshot) -> RenderFrame {
        self.pc = snap.pc.min(self.flat.len());
        self.injected.clear();
        self.pending = None;
        self.bg = snap.bg;
        self.bgm = snap.bgm;
        self.chars.clear();
        // Older snapshots may contain multiple implicit speakers in the center.
        for (id, (expr, pos)) in snap.chars {
            self.show_character(id, expr, pos);
        }
        self.active_cg = snap.active_cg;
        self.affection = snap.affection;
        self.streak = snap.streak;
        self.correct = snap.correct;
        self.wrong = snap.wrong;
        self.backlog = snap.backlog;
        self.notes = snap.notes;
        self.wrong_quizzes = snap.wrong_quizzes;
        self.unlocked_cgs = snap.unlocked_cgs;
        self.finished = snap.finished;
        if let Some(cursor) = snap.cursor {
            self.pc = cursor.next_pc.min(self.flat.len());
            self.pending = cursor.pending;
            self.injected = cursor.injected;
            self.current_chapter_index = cursor.frame.chapter_index;
            self.current_chapter_title = cursor.frame.chapter_title.clone();
            self.last_frame = Some(cursor.frame.clone());
            return cursor.frame;
        }
        let f = self.advance();
        self.last_frame = Some(f.clone());
        f
    }

    /// 玩家点击“继续 / 下一句”
    pub fn step(&mut self) -> RenderFrame {
        if self.pending.is_some() || self.finished {
            return self.current_frame();
        }
        let f = self.advance();
        self.last_frame = Some(f.clone());
        f
    }

    /// 玩家回答 Quiz 或选择剧情 Choice 选项
    pub fn choose(&mut self, option_index: usize) -> RenderFrame {
        let Some(pending) = self.pending.take() else {
            return self.current_frame();
        };

        match pending {
            PendingInteractive::Quiz {
                id,
                chapter_title,
                char_id,
                question,
                options,
                answer,
                explain,
                page,
                is_boss,
            } => {
                let chosen = option_index.min(options.len().saturating_sub(1));
                let correct_text = options.get(answer).cloned().unwrap_or_default();

                if chosen == answer {
                    self.correct += 1;
                    self.streak += 1;
                    let delta = if is_boss { 8 } else { 4 };
                    let (expr, reply) =
                        render_correct_reaction(&char_id, &self.game.player_name, self.correct + self.pc);

                    self.injected.push_back(Cmd::Effect {
                        name: EffectName::Sparkle,
                    });
                    self.injected.push_back(Cmd::Affection {
                        char_id: char_id.clone(),
                        delta,
                    });
                    self.injected.push_back(Cmd::Say {
                        char_id: Some(char_id),
                        text: reply,
                        expr: Some(expr),
                    });

                    // 经典连击奖励：连对 3 题主攻女主额外加好感
                    if self.streak % 3 == 0 {
                        let primary = self.game.heroine.clone();
                        self.injected.push_back(Cmd::Affection {
                            char_id: primary.clone(),
                            delta: 3,
                        });
                        self.injected.push_back(Cmd::Say {
                            char_id: Some(primary),
                            text: format!("连续答对 {} 题啦！{}，感觉你真的进入状态了呢♪", self.streak, self.game.player_name),
                            expr: Some(Expr::Shy),
                        });
                    }
                } else {
                    self.wrong += 1;
                    self.streak = 0;
                    if !self.wrong_quizzes.iter().any(|w| w.id == id) {
                        self.wrong_quizzes.push(WrongQuizRecord {
                            id,
                            chapter_title,
                            question,
                            options,
                            answer,
                            chosen,
                            explain: explain.clone(),
                            page,
                        });
                    }
                    let (expr, reply) = render_wrong_reaction(
                        &char_id,
                        &self.game.player_name,
                        &correct_text,
                        &explain,
                        page,
                        self.wrong + self.pc,
                    );
                    self.injected.push_back(Cmd::Effect {
                        name: EffectName::Shake,
                    });
                    self.injected.push_back(Cmd::Say {
                        char_id: Some(char_id),
                        text: reply,
                        expr: Some(expr),
                    });
                }
            }
            PendingInteractive::Choice { options } => {
                if let Some(opt) = options.get(option_index).or_else(|| options.first()) {
                    self.injected.push_back(Cmd::Effect {
                        name: EffectName::Sparkle,
                    });
                    self.injected.push_back(Cmd::Affection {
                        char_id: opt.char_id.clone(),
                        delta: opt.delta,
                    });
                    self.injected.push_back(Cmd::Say {
                        char_id: Some(opt.char_id.clone()),
                        text: opt.reply_text.clone(),
                        expr: Some(opt.reply_expr),
                    });
                }
            }
        }

        let f = self.advance();
        self.last_frame = Some(f.clone());
        f
    }

    fn advance(&mut self) -> RenderFrame {
        let mut last_effect: Option<EffectName> = None;
        let mut last_toast: Option<AffectionToast> = None;

        loop {
            let next_cmd = if let Some(cmd) = self.injected.pop_front() {
                Some(cmd)
            } else if self.pc < self.flat.len() {
                let (chapter_index, cmd_index) = self.flat[self.pc];
                self.pc += 1;
                if self.current_chapter_index != chapter_index {
                    self.current_chapter_title.clone_from(&self.game.chapters[chapter_index].title);
                    self.current_chapter_index = chapter_index;
                }
                Some(self.game.chapters[chapter_index].script[cmd_index].clone())
            } else {
                None
            };

            let Some(cmd) = next_cmd else {
                self.finished = true;
                return self.make_ending_frame(last_effect, last_toast);
            };

            match cmd {
                Cmd::Bg { id } => {
                    self.bg = id;
                    self.active_cg = None;
                }
                Cmd::Bgm { id } => {
                    self.bgm = id;
                }
                Cmd::Show { char_id, expr, pos } => {
                    // 清理同一站位上的其他角色避免重叠
                    self.show_character(char_id, expr, pos);
                }
                Cmd::Hide { char_id } => {
                    self.chars.remove(&char_id);
                }
                Cmd::Effect { name } => {
                    last_effect = Some(name);
                }
                Cmd::Affection { char_id, delta } => {
                    let target = if get_character(&char_id).romanceable {
                        char_id
                    } else {
                        self.game.heroine.clone()
                    };
                    let total = {
                        let e = self.affection.entry(target.clone()).or_insert(0);
                        *e += delta;
                        *e
                    };
                    last_toast = Some(AffectionToast {
                        name: get_character(&target).name.to_string(),
                        char_id: target,
                        delta,
                        total,
                    });
                }
                Cmd::Cg { id, .. } => {
                    self.active_cg = Some(id.clone());
                    if !self.unlocked_cgs.contains(&id) {
                        self.unlocked_cgs.push(id);
                    }
                }
                Cmd::Chapter { title, subtitle } => {
                    return self.build_frame(
                        None,
                        PromptView::Chapter { title, subtitle },
                        last_effect,
                        last_toast,
                    );
                }
                Cmd::Say { char_id, text, expr } => {
                    if let Some(cid) = &char_id {
                        if let Some(e) = expr {
                            if let Some((cur_expr, _)) = self.chars.get_mut(cid) {
                                *cur_expr = e;
                            } else {
                                let pos = [Pos::Center, Pos::Left, Pos::Right]
                                    .into_iter()
                                    .find(|p| !self.chars.values().any(|(_, occupied)| occupied == p))
                                    .unwrap_or(Pos::Center);
                                self.show_character(cid.clone(), e, pos);
                            }
                        }
                    }
                    let speaker_name = char_id
                        .as_deref()
                        .map(|id| get_character(id).name.to_string())
                        .unwrap_or_default();

                    self.backlog.push(BacklogEntry {
                        char_id: char_id.clone(),
                        speaker_name: speaker_name.clone(),
                        text: text.clone(),
                    });
                    if self.backlog.len() > 400 {
                        self.backlog.remove(0);
                    }

                    let speaking = char_id.clone();
                    return self.build_frame(
                        speaking.as_deref(),
                        PromptView::Say {
                            char_id,
                            speaker_name,
                            text,
                        },
                        last_effect,
                        last_toast,
                    );
                }
                Cmd::Note {
                    id,
                    title,
                    content,
                    page,
                } => {
                    if !self.notes.iter().any(|n| n.id == id) {
                        self.notes.push(CollectedNote {
                            id: id.clone(),
                            chapter_title: self.current_chapter_title.clone(),
                            title: title.clone(),
                            content: content.clone(),
                            page,
                        });
                    }
                    return self.build_frame(
                        None,
                        PromptView::Note {
                            id,
                            title,
                            content,
                            page,
                        },
                        last_effect,
                        last_toast,
                    );
                }
                Cmd::Board {
                    title,
                    content,
                    page,
                } => {
                    return self.build_frame(
                        None,
                        PromptView::Board {
                            title,
                            content,
                            page,
                        },
                        last_effect,
                        last_toast,
                    );
                }
                Cmd::Quiz {
                    id,
                    char_id,
                    question,
                    options,
                    answer,
                    explain,
                    page,
                    is_boss,
                } => {
                    let speaker_name = get_character(&char_id).name.to_string();
                    self.pending = Some(PendingInteractive::Quiz {
                        id: id.clone(),
                        chapter_title: self.current_chapter_title.clone(),
                        char_id: char_id.clone(),
                        question: question.clone(),
                        options: options.clone(),
                        answer,
                        explain,
                        page,
                        is_boss,
                    });
                    let speaking = char_id.clone();
                    return self.build_frame(
                        Some(&speaking),
                        PromptView::Quiz {
                            id,
                            char_id,
                            speaker_name,
                            question,
                            options,
                            page,
                            is_boss,
                        },
                        last_effect,
                        last_toast,
                    );
                }
                Cmd::Choice { prompt, options } => {
                    let labels: Vec<String> = options.iter().map(|o| o.label.clone()).collect();
                    self.pending = Some(PendingInteractive::Choice { options });
                    return self.build_frame(
                        None,
                        PromptView::Choice {
                            prompt,
                            options: labels,
                        },
                        last_effect,
                        last_toast,
                    );
                }
            }
        }
    }

    fn make_ending_frame(
        &mut self,
        effect: Option<EffectName>,
        toast: Option<AffectionToast>,
    ) -> RenderFrame {
        let total = self.correct + self.wrong;
        let accuracy = if total == 0 {
            0.0
        } else {
            self.correct as f32 / total as f32
        };

        // 找出好感最高的可攻略女主（并列时优先主攻女主）
        let mut top_heroine = self.game.heroine.clone();
        let mut top_score = *self.affection.get(&top_heroine).unwrap_or(&0);
        for (cid, &score) in &self.affection {
            if get_character(cid).romanceable && score > top_score {
                top_score = score;
                top_heroine = cid.clone();
            }
        }

        let h = get_character(&top_heroine);
        let (kind, title, subtitle, bg, cg_id) = if total == 0 {
            ("reading".into(), "阅读完成".into(), "已读完，未测验".into(), "clubroom_sunset".into(), "end_normal".into())
        } else if accuracy >= 0.75 && top_score >= 4 {
            (
                "good".to_string(),
                format!("Good End · {}", h.ending_title),
                format!("{} 路线达成！正确率 {:.0}%", h.name, accuracy * 100.0),
                h.ending_bg.to_string(),
                h.ending_cg.to_string(),
            )
        } else if accuracy >= 0.55 {
            (
                "normal".to_string(),
                "Normal End · 学习部全员合照".to_string(),
                format!("顺利过关！正确率 {:.0}%", accuracy * 100.0),
                "clubroom_sunset".to_string(),
                "end_normal".to_string(),
            )
        } else {
            (
                "remedial".to_string(),
                "补习 End · 暑假特别强化班".to_string(),
                format!("正确率 {:.0}%，快去错题本复仇吧！", accuracy * 100.0),
                "classroom_day".to_string(),
                "end_remedial".to_string(),
            )
        };

        self.bg = bg;
        self.bgm = BgmId::Ending;
        self.active_cg = (total > 0).then(|| cg_id.clone());
        if total > 0 && !self.unlocked_cgs.contains(&cg_id) {
            self.unlocked_cgs.push(cg_id.clone());
        }

        let epilogue = if total == 0 { vec![format!("《{}》已读完，可以随时回看原页。", self.game.title)] } else { render_ending_epilogue(&kind, &top_heroine, &self.game.player_name, &self.game.title) };

        let result = EndingResult {
            kind,
            heroine_id: top_heroine,
            title,
            subtitle,
            cg_id,
            epilogue,
            accuracy,
            correct: self.correct,
            wrong: self.wrong,
        };

        self.build_frame(None, PromptView::Ending { result }, effect, toast)
    }

    fn build_frame(
        &self,
        speaking_char: Option<&str>,
        prompt: PromptView,
        effect: Option<EffectName>,
        affection_toast: Option<AffectionToast>,
    ) -> RenderFrame {
        let mut chars: Vec<StageChar> = self
            .chars
            .iter()
            .map(|(cid, (expr, pos))| StageChar {
                char_id: cid.clone(),
                expr: *expr,
                pos: *pos,
                speaking: speaking_char == Some(cid.as_str()),
            })
            .collect();
        chars.sort_by_key(|c| match c.pos {
            Pos::Left => 0,
            Pos::Center => 1,
            Pos::Right => 2,
        });

        let progress_ratio = if self.flat.is_empty() {
            1.0
        } else {
            (self.pc as f32 / self.flat.len() as f32).clamp(0.0, 1.0)
        };

        let mut upcoming_art = Vec::new();
        for &(ch, cmd) in self.flat.iter().skip(self.pc).take(12) {
            let key = match &self.game.chapters[ch].script[cmd] {
                Cmd::Bg {id} if id != &self.bg => format!("bg/{id}"),
                Cmd::Cg {id,..} if self.active_cg.as_ref() != Some(id) => format!("cg/{id}"),
                Cmd::Show {char_id,expr,..} | Cmd::Say {char_id:Some(char_id),expr:Some(expr),..}
                    if self.chars.get(char_id).map(|(shown,_)| shown) != Some(expr) =>
                    format!("sprites/{char_id}/{}", expr.as_str()),
                _ => continue,
            };
            if !upcoming_art.contains(&key) { upcoming_art.push(key) }
            if upcoming_art.len() == 3 {break}
        }

        RenderFrame {
            upcoming_art,
            bg: self.bg.clone(),
            bgm: self.bgm,
            chars,
            active_cg: self.active_cg.clone(),
            effect,
            affection_toast,
            chapter_index: self.current_chapter_index,
            chapter_count: self.game.chapters.len(),
            source_cue: self.pc.checked_sub(1).and_then(|i| self.flat.get(i))
                .and_then(|&(ch, cmd)| self.game.chapters[ch].source_at(cmd)).cloned(),
            chapter_source_page: self.game.chapters.get(self.current_chapter_index).and_then(|ch| ch.start_page),
            chapter_title: self.current_chapter_title.clone(),
            progress_ratio,
            prompt,
            affection: self.affection.clone(),
            correct: self.correct,
            wrong: self.wrong,
            notes_count: self.notes.len(),
            wrong_count: self.wrong_quizzes.len(),
            finished: self.finished,
        }
    }
}
