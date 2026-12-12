mod local_writer;
mod topic;

#[no_mangle]
pub extern "C" fn gal_cover_topic(text: *const c_char) -> *mut c_char {
    to_c_string(topic::cover(from_c_str(text).unwrap_or("")))
}

use gal_core::characters::CHARACTERS;
use gal_core::exporter::{export_renpy, export_webgal};
use gal_core::generate_game;
use gal_core::model::{Game, GenerateRequest, RuntimeSnapshot};
use gal_core::runtime::GameSession;
use gal_core::writer::{apply_rewrite_response, build_rewrite_jobs};
use std::ffi::{CStr, CString};
use std::os::raw::c_char;
use std::ptr;

pub struct GalSessionHandle {
    inner: GameSession,
}

fn to_c_string(s: String) -> *mut c_char {
    CString::new(s)
        .map(CString::into_raw)
        .unwrap_or(ptr::null_mut())
}

fn from_c_str<'a>(ptr: *const c_char) -> Option<&'a str> {
    if ptr.is_null() {
        return None;
    }
    unsafe { CStr::from_ptr(ptr) }.to_str().ok()
}

#[no_mangle]
pub extern "C" fn gal_string_free(ptr: *mut c_char) {
    if !ptr.is_null() {
        unsafe {
            let _ = CString::from_raw(ptr);
        }
    }
}

#[no_mangle]
pub extern "C" fn gal_characters_json() -> *mut c_char {
    serde_json::to_string(CHARACTERS)
        .map(to_c_string)
        .unwrap_or(ptr::null_mut())
}

#[no_mangle]
pub extern "C" fn gal_generate_game_json(request_json: *const c_char) -> *mut c_char {
    let Some(raw) = from_c_str(request_json) else {
        return ptr::null_mut();
    };
    let Ok(req) = serde_json::from_str::<GenerateRequest>(raw) else {
        return ptr::null_mut();
    };
    let game = generate_game(req);
    serde_json::to_string(&game)
        .map(to_c_string)
        .unwrap_or(ptr::null_mut())
}

#[no_mangle]
pub extern "C" fn gal_cancel_writer() {
    local_writer::cancel();
}

#[no_mangle]
pub extern "C" fn gal_local_writer_json(request: *const c_char) -> *mut c_char {
    to_c_string(local_writer::respond(from_c_str(request).unwrap_or("")))
}

#[no_mangle]
pub extern "C" fn gal_build_rewrite_jobs_json(game_json: *const c_char) -> *mut c_char {
    let Some(raw) = from_c_str(game_json) else {
        return ptr::null_mut();
    };
    let Ok(game) = serde_json::from_str::<Game>(raw) else {
        return ptr::null_mut();
    };
    let jobs = build_rewrite_jobs(&game);
    serde_json::to_string(&jobs)
        .map(to_c_string)
        .unwrap_or(ptr::null_mut())
}

#[no_mangle]
pub extern "C" fn gal_apply_rewrite_json(
    game_json: *const c_char,
    chapter_index: u32,
    raw_llm_output: *const c_char,
) -> *mut c_char {
    let (Some(raw_game), Some(llm)) = (from_c_str(game_json), from_c_str(raw_llm_output)) else {
        return ptr::null_mut();
    };
    let Ok(mut game) = serde_json::from_str::<Game>(raw_game) else {
        return ptr::null_mut();
    };
    let _ = apply_rewrite_response(&mut game, chapter_index as usize, llm);
    serde_json::to_string(&game)
        .map(to_c_string)
        .unwrap_or(ptr::null_mut())
}

/// Return an owned error string, or an empty string on success.
#[no_mangle]
pub extern "C" fn gal_package_export(game_json: *const c_char, pack_json: *const c_char, directory: *const c_char) -> *mut c_char {
    let result = (|| -> Result<(), String> {
        let game: Game = serde_json::from_str(from_c_str(game_json).ok_or("无效剧本")?).map_err(|e| e.to_string())?;
        #[derive(serde::Deserialize)]
        #[serde(untagged)]
        enum Sources {
            Legacy(Vec<std::path::PathBuf>),
            Selected { packs: Vec<std::path::PathBuf>, font: gal_core::exporter::ExportFont },
        }
        let input: Sources = serde_json::from_str(from_c_str(pack_json).ok_or("无效资源路径")?).map_err(|e| e.to_string())?;
        let (packs, font) = match input {
            Sources::Legacy(packs) => (packs, gal_core::exporter::ExportFont::Harmony),
            Sources::Selected { packs, font } => (packs, font),
        };
        let out = std::path::Path::new(from_c_str(directory).ok_or("无效输出目录")?);
        gal_core::exporter::package_with_font(&game, &packs, out, &font).map_err(|err|err.to_string())
    })();
    to_c_string(result.err().unwrap_or_default())
}

#[no_mangle]
pub extern "C" fn gal_export_webgal_json(game_json: *const c_char) -> *mut c_char {
    let Some(raw) = from_c_str(game_json) else {
        return ptr::null_mut();
    };
    let Ok(game) = serde_json::from_str::<Game>(raw) else {
        return ptr::null_mut();
    };
    let files = export_webgal(&game);
    serde_json::to_string(&files)
        .map(to_c_string)
        .unwrap_or(ptr::null_mut())
}

#[no_mangle]
pub extern "C" fn gal_export_renpy(game_json: *const c_char) -> *mut c_char {
    let Some(raw) = from_c_str(game_json) else {
        return ptr::null_mut();
    };
    let Ok(game) = serde_json::from_str::<Game>(raw) else {
        return ptr::null_mut();
    };
    to_c_string(export_renpy(&game))
}

#[no_mangle]
pub extern "C" fn gal_session_new(game_json: *const c_char) -> *mut GalSessionHandle {
    let Some(raw) = from_c_str(game_json) else {
        return ptr::null_mut();
    };
    let Ok(game) = serde_json::from_str::<Game>(raw) else {
        return ptr::null_mut();
    };
    let handle = Box::new(GalSessionHandle {
        inner: GameSession::new(game),
    });
    Box::into_raw(handle)
}

#[no_mangle]
pub extern "C" fn gal_session_free(handle: *mut GalSessionHandle) {
    if !handle.is_null() {
        unsafe {
            let _ = Box::from_raw(handle);
        }
    }
}

#[no_mangle]
pub extern "C" fn gal_session_current_frame_json(handle: *const GalSessionHandle) -> *mut c_char {
    if handle.is_null() {
        return ptr::null_mut();
    }
    let session = unsafe { &(*handle).inner };
    serde_json::to_string(&session.current_frame())
        .map(to_c_string)
        .unwrap_or(ptr::null_mut())
}

#[no_mangle]
pub extern "C" fn gal_session_step_json(handle: *mut GalSessionHandle) -> *mut c_char {
    if handle.is_null() {
        return ptr::null_mut();
    }
    let session = unsafe { &mut (*handle).inner };
    serde_json::to_string(&session.step())
        .map(to_c_string)
        .unwrap_or(ptr::null_mut())
}

#[no_mangle]
pub extern "C" fn gal_session_choose_json(
    handle: *mut GalSessionHandle,
    option_index: u32,
) -> *mut c_char {
    if handle.is_null() {
        return ptr::null_mut();
    }
    let session = unsafe { &mut (*handle).inner };
    serde_json::to_string(&session.choose(option_index as usize))
        .map(to_c_string)
        .unwrap_or(ptr::null_mut())
}

#[no_mangle]
pub extern "C" fn gal_session_snapshot_json(handle: *const GalSessionHandle) -> *mut c_char {
    if handle.is_null() {
        return ptr::null_mut();
    }
    let session = unsafe { &(*handle).inner };
    serde_json::to_string(&session.snapshot())
        .map(to_c_string)
        .unwrap_or(ptr::null_mut())
}

#[no_mangle]
pub extern "C" fn gal_session_restore_json(
    handle: *mut GalSessionHandle,
    snapshot_json: *const c_char,
) -> *mut c_char {
    if handle.is_null() {
        return ptr::null_mut();
    }
    let Some(raw) = from_c_str(snapshot_json) else {
        return ptr::null_mut();
    };
    let Ok(snap) = serde_json::from_str::<RuntimeSnapshot>(raw) else {
        return ptr::null_mut();
    };
    let session = unsafe { &mut (*handle).inner };
    serde_json::to_string(&session.restore(snap))
        .map(to_c_string)
        .unwrap_or(ptr::null_mut())
}

#[no_mangle]
pub extern "C" fn gal_session_backlog_json(handle: *const GalSessionHandle) -> *mut c_char {
    if handle.is_null() {
        return ptr::null_mut();
    }
    let session = unsafe { &(*handle).inner };
    serde_json::to_string(session.backlog())
        .map(to_c_string)
        .unwrap_or(ptr::null_mut())
}

#[no_mangle]
pub extern "C" fn gal_session_notes_json(handle: *const GalSessionHandle) -> *mut c_char {
    if handle.is_null() {
        return ptr::null_mut();
    }
    let session = unsafe { &(*handle).inner };
    serde_json::to_string(session.notes())
        .map(to_c_string)
        .unwrap_or(ptr::null_mut())
}

#[no_mangle]
pub extern "C" fn gal_session_wrong_quizzes_json(handle: *const GalSessionHandle) -> *mut c_char {
    if handle.is_null() {
        return ptr::null_mut();
    }
    let session = unsafe { &(*handle).inner };
    serde_json::to_string(session.wrong_quizzes())
        .map(to_c_string)
        .unwrap_or(ptr::null_mut())
}
