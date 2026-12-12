use gal_core::exporter::{export_renpy, export_webgal, package};
use gal_core::model::{ChoiceOption, Cmd, Expr, StoryStyle};
use std::path::{Path, PathBuf};

#[test]
fn playable_export_keeps_choice_quiz_and_route_art() {
    let mut game = gal_core::generate_from_text("Export check", "smoke.txt", "Player", "mio",
        StoryStyle::Daily, "A short example for the export test.", 2);
    game.chapters.truncate(1);
    let ch = &mut game.chapters[0];
    ch.script = vec![
        Cmd::Bg {id: "clubroom_day".into()},
        Cmd::Choice {prompt:"Pick a route".into(), options:vec![ChoiceOption {
            label:"Study together".into(), char_id:"mio".into(), delta:5, reply_expr:Expr::Happy, reply_text:"Route selected".into(),
        }]},
        Cmd::Board {title:"Scale".into(), content:"one plus one".into(), page:1},
        Cmd::Quiz {id:"test".into(), char_id:"mio".into(),question:"What is one plus one?".into(), options:vec!["Two".into(),"Three".into()],
            answer:0,explain:"It is two".into(), page:1,is_boss:false},
    ];
    let web = export_webgal(&game);
    let rpy = export_renpy(&game);
    let scene = &web["scene/prologue.txt"];
    let (_, after_board) = scene.split_once("changeBg:bg/blackboard_closeup.jpg").unwrap();
    let (before_question, _) = after_board.split_once("What is one plus one?").unwrap();
    assert!(before_question.contains("changeBg:bg/clubroom_day.jpg -next;"));
    for marker in ["Study together","What is one plus one?","Good End","end_mio","未测验","one plus one"] {
        assert!(scene.contains(marker) && rpy.contains(marker), "{marker}");
    }
    if let Some(dest) = std::env::var_os("GAL_PLAYTEST_DIR") {
        let pack = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../../assets/pack_default");
        let out = PathBuf::from(dest);
        package(&game,&[pack],&out).unwrap();
        assert!(out.join("renpy/game/fonts/HarmonyOS_Sans_SC_Regular.ttf").is_file());
        assert!(out.join("renpy/game/fonts/HarmonyOS-Sans-License.txt").is_file());
        assert!(out.join("webgal/template/fonts/HarmonyOS_Sans_SC_Regular.ttf").is_file());
        assert!(out.join("renpy/game/webgal/background/cg/end_mio.jpg").is_file());
    }
}
