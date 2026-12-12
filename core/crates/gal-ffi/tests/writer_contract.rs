//! No network, accounts, real CLI tools or shell. Build a stand-in executable
//! so this exercises Windows UTF-16 command lines and Unix pipes as shipped.
use gal_ffi::{gal_local_writer_json, gal_string_free};
use serde_json::{json, Value};
use std::ffi::{CStr, CString};
use std::{env, fs, process::Command};

const PROBE: &str = r####"
use std::io::Read;
fn main() {
    let args:Vec<_>=std::env::args().skip(1).collect();
    let mut input=String::new();
    std::io::stdin().read_to_string(&mut input).unwrap();
    let p=if args[0]=="exec" {
        assert!(args.contains(&"read-only".into()));
        "codex"
    } else if args[0]=="--quiet" {
        assert!(std::fs::read_to_string(&args[2]).unwrap().contains("tools: []"));
        "kimi"
    } else if args[0]=="--profile" {
        assert_eq!(args.last().unwrap(),"-");
        "dsh"
    } else if args[0]=="--mode" {
        assert!(input.contains("\"event\":\"user\""));
        "agy"
    } else if args[1]=="--tools" {
        assert_eq!(args[2],"");
        "claude"
    } else if args[1]=="--output-format" {
        assert!(args.contains(&"plan".into()));
        "codebuddy"
    } else {
        assert!(input.is_empty());
        assert_eq!(args.len(),2);
        input=args[1].clone();
        "doubao"
    };
    assert!(input.contains("放课后 & $(1) %PATH%"));
    if p=="agy" {
        println!("{}",r#"{"event":"result","result":{"status":"SUCCESS","response":"agy"}}"#);
    } else { print!("{}",p); }
}
"####;

#[test]
fn seven_command_profiles_transport_only_data() {
    let dir = env::temp_dir().join(format!("gal test 剧本 {}", std::process::id()));
    fs::create_dir_all(&dir).unwrap();
    let src = dir.join("probe.rs");
    let exe = dir.join(format!("test writer{}", env::consts::EXE_SUFFIX));
    fs::write(&src, PROBE).unwrap();
    assert!(Command::new("rustc")
        .arg(&src)
        .arg("-o")
        .arg(&exe)
        .status()
        .unwrap()
        .success());
    for provider in [
        "codex",
        "claude",
        "agy",
        "kimi",
        "dsh",
        "codebuddy",
        "doubao",
        "unknown",
    ] {
        let data = json!({"provider":provider,"executable":exe,"job":{
            "chapter_index":1,"chapter_title":"test","lines":[],"system_prompt":"固定角色",
            "user_prompt":"放课后 & $(1) %PATH% \n<text> \"test\""
        }});
        let input = CString::new(data.to_string()).unwrap();
        let raw = gal_local_writer_json(input.as_ptr());
        assert!(!raw.is_null());
        let reply: Value =
            serde_json::from_slice(unsafe { CStr::from_ptr(raw) }.to_bytes()).unwrap();
        gal_string_free(raw);
        if provider == "unknown" {
            assert!(reply["error"].is_string());
        } else {
            assert_eq!(reply["text"], provider, "{reply}");
        }
    }
    fs::remove_dir_all(dir).unwrap();
}
