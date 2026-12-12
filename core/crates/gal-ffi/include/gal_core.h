#ifndef GAL_CORE_H
#define GAL_CORE_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct GalSessionHandle GalSessionHandle;

/** Free any C string returned by gal_* functions. */
void gal_string_free(char *ptr);

/** Returns JSON array of preset CharacterProfile objects. */
char *gal_characters_json(void);

/** Takes GenerateRequest JSON, returns Game JSON (or NULL on error). */
char *gal_generate_game_json(const char *request_json);

/** Takes Game JSON, returns JSON array of DialogueRewriteJob for optional L2 LLM polishing. */
char *gal_build_rewrite_jobs_json(const char *game_json);

/** Local CLI writer. Only pass app-selected providers, never settings from an imported game. */
char *gal_local_writer_json(const char *request);
void gal_cancel_writer(void);
char *gal_cover_topic(const char *first_page);

/** Applies an LLM JSON response to a chapter and returns updated Game JSON. */
char *gal_apply_rewrite_json(const char *game_json, uint32_t chapter_index, const char *raw_llm_output);

/** Exports Game JSON to WebGAL files map JSON: { "scene/start.txt": "..." }. */
char *gal_package_export(const char *game_json, const char *pack_json, const char *directory);
char *gal_export_webgal_json(const char *game_json);

/** Exports Game JSON to Ren'Py script.rpy string. */
char *gal_export_renpy(const char *game_json);

/** Creates an interactive VN runtime session from Game JSON. */
GalSessionHandle *gal_session_new(const char *game_json);

/** Destroys a runtime session. */
void gal_session_free(GalSessionHandle *handle);

/** Returns current RenderFrame JSON without advancing. */
char *gal_session_current_frame_json(const GalSessionHandle *handle);

/** Advances the VN script and returns the next RenderFrame JSON. */
char *gal_session_step_json(GalSessionHandle *handle);

/** Submits a quiz/choice option index and returns the resulting RenderFrame JSON. */
char *gal_session_choose_json(GalSessionHandle *handle, uint32_t option_index);

/** Exports saveable RuntimeSnapshot JSON. */
char *gal_session_snapshot_json(const GalSessionHandle *handle);

/** Restores a RuntimeSnapshot JSON and returns the restored RenderFrame JSON. */
char *gal_session_restore_json(GalSessionHandle *handle, const char *snapshot_json);

/** Returns BacklogEntry[] JSON. */
char *gal_session_backlog_json(const GalSessionHandle *handle);

/** Returns CollectedNote[] JSON. */
char *gal_session_notes_json(const GalSessionHandle *handle);

/** Returns WrongQuizRecord[] JSON. */
char *gal_session_wrong_quizzes_json(const GalSessionHandle *handle);

#ifdef __cplusplus
}
#endif

#endif /* GAL_CORE_H */
