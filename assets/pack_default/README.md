# 默认资源包目录（`pack_default`）

按照 [docs/art-prompts.md](../../docs/art-prompts.md) 让 Gemini / GPT 生成正式立绘、背景、CG 和音频后，按以下目录放入即可，**无需改一行代码**，macOS 客户端会自动识别并替换占位画面：

```text
assets/pack_default/
  pack.json
  sprites/<char_id>/<expr>.png     # 例: sprites/chinatsu/normal.png (1024x1536 透明 PNG)
  bg/<bg_id>.jpg                   # 例: bg/clubroom_day.jpg (1920x1080)
  cg/<cg_id>.jpg                   # 例: cg/end_chinatsu.jpg (1920x1080)
  ui/title_bg.jpg                  # 标题画面背景
  audio/bgm/<bgm_id>.m4a|mp3|ogg   # 背景音乐
  audio/sfx/<sfx_id>.wav           # 音效
```
