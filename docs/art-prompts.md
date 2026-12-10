# Gal Everything · 美术与音频生成提示词手册（Art & Audio Prompts）

> 本文档面向 **Gemini（Nano Banana / Imagen）** 与 **GPT（gpt-image-1）** 等多模态生图模型，以及 **Suno / Udio / ElevenLabs** 等音频模型，用于生成一套风格统一、可直接打包为默认资源包（`pack_default`）的商业级 Galgame 美术与音频素材。
>
> 角色设定依据：[characters.md](./characters.md)

---

## 0. 全局画风与制作规范

### 0.1 全局画风锚定词（所有图片提示词开头/结尾统一复用）

**通用英文画风锚定词（`STYLE_ANCHOR`）**：
```text
Modern Japanese visual novel (galgame) anime illustration style, high-budget cel-shaded anime art similar to Key / Yuzusoft / Makoto Shinkai light aesthetics, clean crisp delicate lineart, luminous soft anime shading, rich transparent eyes with detailed highlights, harmonious pastel-bright color palette, 2D flat anime finish, ultra high quality, no 3D render, no photorealism, no western cartoon style, no text, no watermark, no signature.
```

**通用负向约束（在支持 Negative Prompt 或在对话结尾追加）**：
```text
Avoid: 3D, CGI, realistic photo, oil painting, messy sketch, thick ugly outlines, deformed hands, extra fingers, asymmetrical eyes, text, UI elements, speech bubbles, watermark, cropped head, bad anatomy.
```

### 0.2 私立星见学园 · 统一校服设定（`UNIFORM_SPEC`）

保持所有学生角色的校服一眼就能看出是“同一所学校”，同时用外套、领结颜色和配饰区分年级与个性：

- **女生夏季/春秋常服**：白色短袖或长袖翻领水手风西式衬衫，深藏青色百褶短裙（下摆有一道细白条纹），深藏青色西装外套（滚浅灰细边，左胸有金色星星徽章）。
- **年级领结色**：
  - 高一（小雏）：**天蓝色领结**
  - 高二（千夏、丽华、栞、玲奈）：**深红色领结**
  - 高三（澪）：**墨绿色领结**
- **男生校服（大辅）**：深藏青色立领/西式校服外套 + 灰色格纹长裤。

### 0.3 保持角色一致性的标准工作流（非常重要）

直接用文字分别生成 8 张表情，脸和衣服一定会飘。**务必按以下 3 步操作**：

1. **Step 1：先生成“基础立绘（`normal.png`）”**
   使用下文的「基础立绘 Prompt」生成，直到脸型、发型、服装完全满意。
2. **Step 2：用“图生图 / 对话式编辑”批量生成其余 7 个表情差分**
   把满意的 `normal.png` 上传给 Gemini / GPT，使用第 1.9 节的**通用表情差分编辑指令**，只改五官、眉毛、嘴型和轻微手势，锁定发型、站姿、服装与机位。
3. **Step 3：统一抠图与对齐**
   - 生成时要求 **纯绿色（`#00FF00`）或纯白色（`#FFFFFF`）纯色背景**（绿幕适合白发角色如栞，纯白适合绿色元素多的角色如千夏），随后统一用去背工具抠成透明 PNG。
   - 统一尺寸：**`1024 × 1536`（2:3 竖版，PNG 透明背景）**，角色头顶距画布上边缘约 8%，底边裁切在**大腿中部 / 膝上（Three-quarter / Knee-up shot）**，确保不同角色同屏时**按身高比例缩放**自然。

### 0.4 资源包目录与文件命名规范

```text
pack_default/
  pack.json                         # 资源包清单（角色映射、身高缩放、音效表）
  sprites/
    <char_id>/                      # chinatsu, reika, mio, shiori, hina, rena, daisuke, kyouko
      normal.png                    # 1024x1536 透明 PNG
      happy.png
      sad.png
      angry.png
      surprised.png
      shy.png
      thinking.png
      smug.png
  bg/
    clubroom_day.jpg                # 1920x1080 (16:9)
    clubroom_sunset.jpg
    classroom_day.jpg
    classroom_sunset.jpg
    corridor_day.jpg
    library_evening.jpg
    rooftop_sunset.jpg
    rooftop_rain.jpg
    student_council_sunset.jpg
    sakura_slope_sunset.jpg
    playground_sunset.jpg
    seaside_station_sunset.jpg
    cafe_afternoon.jpg
    study_night.jpg
    blackboard_closeup.jpg          # 公式特写专用底图
  cg/
    end_chinatsu.jpg                # 1920x1080 (16:9)
    end_reika.jpg
    end_mio.jpg
    end_shiori.jpg
    end_hina.jpg
    end_rena.jpg
    end_normal.jpg
    end_remedial.jpg
  ui/
    title_bg.jpg                    # 1920x1080
    logo_mark.png                   # 1024x1024 透明
    dialogue_box.png                # 9-patch / 可拉伸底框
    choice_btn.png
    note_card_bg.png
    app_icon.png                    # 1024x1024
  audio/
    bgm/                            # daily.ogg, thinking.ogg, tense.ogg, warm.ogg, title.ogg, ending.ogg
    sfx/                            # click.wav, page.wav, correct.wav, wrong.wav, sparkle.wav, heart.wav, chime.wav
```

---

## 1. 角色立绘提示词（8 名角色 × 8 表情）

> 每次生成基础立绘时，将 `<STYLE_ANCHOR>` 替换为第 0.1 节的英文画风锚定词。

### 1.1 柚木 千夏（`chinatsu` · 青梅竹马）

**基础立绘 Prompt（`sprites/chinatsu/normal.png`）**：
```text
<STYLE_ANCHOR>
Visual novel character standing sprite (tachie), knee-up three-quarter body shot, facing slightly 3/4 toward viewer, centered, full head visible with breathing room at top.
Character: 17-year-old Japanese high school girl, childhood friend archetype. Warm chestnut-brown shoulder-length bob hair with slightly fluffy ends, a cute green four-leaf clover hairclip on the left side of her bangs, bright warm amber eyes, cheerful friendly natural expression with a gentle closed-mouth smile.
Outfit: White collared school shirt with a crimson red ribbon tie, dark navy pleated school skirt with a thin white hem stripe, a light mint-green knit cardigan tied casually around her waist, a sporty wristband on her right wrist.
Pose: Standing naturally, one hand resting lightly on her hip and the other relaxed by her side, approachable and lively posture.
Background: Solid pure white background (#FFFFFF), clean silhouette edges, even studio lighting with no cast shadow on background, 2:3 vertical aspect ratio.
```

### 1.2 西园寺 丽华（`reika` · 傲娇大小姐）

**基础立绘 Prompt（`sprites/reika/normal.png`）**：
```text
<STYLE_ANCHOR>
Visual novel character standing sprite (tachie), knee-up three-quarter body shot, facing slightly 3/4 toward viewer, centered, full head visible with breathing room at top.
Character: 17-year-old petite Japanese high school girl, tsundere ojou-sama archetype. Long glossy golden-blonde hair styled in twin tails with lightly curled tips, tied with elegant black satin ribbon bows; sharp-yet-cute upturned ruby-red eyes, proud composed expression with slightly raised chin.
Outfit: Immaculately worn Japanese school uniform — dark navy tailored blazer with subtle white piping and gold star emblem, white blouse with delicate white lace collar trim, crimson red ribbon tie, dark navy pleated skirt, black over-the-knee socks.
Pose: Standing upright with refined posture, arms lightly folded under chest or one hand near collar, haughty yet cute aura.
Background: Solid pure white background (#FFFFFF), clean silhouette edges, even studio lighting with no cast shadow on background, 2:3 vertical aspect ratio.
```

### 1.3 白鸟 澪（`mio` · 温柔学姐 / 学生会长）

**基础立绘 Prompt（`sprites/mio/normal.png`）**：
```text
<STYLE_ANCHOR>
Visual novel character standing sprite (tachie), knee-up three-quarter body shot, facing slightly 3/4 toward viewer, centered, full head visible with breathing room at top.
Character: 18-year-old tall graceful Japanese high school senior girl, gentle student council president (Yamato Nadeshiko) archetype. Very long silky waist-length straight jet-black hair with neat blunt bangs, a delicate white camellia flower hair ornament clipped on the right side; soft slightly drooping violet eyes, serene warm gentle smile.
Outfit: Elegant school uniform — white blouse with dark emerald-green ribbon tie, cream-colored knit sweater vest, dark navy blazer worn neatly, dark navy pleated skirt, sheer black tights.
Pose: Graceful poised standing posture, holding a slim navy clipboard/notebook loosely with both hands in front of her waist.
Background: Solid pure white background (#FFFFFF), clean silhouette edges, even studio lighting with no cast shadow on background, 2:3 vertical aspect ratio.
```

### 1.4 水无月 栞（`shiori` · 三无文学少女）

**基础立绘 Prompt（`sprites/shiori/normal.png`）**：
```text
<STYLE_ANCHOR>
Visual novel character standing sprite (tachie), knee-up three-quarter body shot, facing front-3/4 toward viewer, centered, full head visible with breathing room at top.
Character: 17-year-old small quiet Japanese high school girl, kuudere literary library-committee archetype. Short silver-white bob hair with subtle pale-blue inner highlights and one small ahoge hair strand sticking up on top; half-lidded calm ice-blue eyes, wearing delicate thin round wire-frame glasses, blank serene expressionless face.
Outfit: White school blouse with crimson red ribbon tie, dark navy pleated skirt, wearing an oversized loose beige knit cardigan whose long sleeves partially cover her hands.
Pose: Standing quietly with slightly hunched delicate shoulders, hugging a thick hardcover book against her chest with both hands.
Background: Solid bright chroma-key green background (#00FF00) for clean separation of silver hair, clean silhouette edges, no green spill on character, even studio lighting, 2:3 vertical aspect ratio.
```

### 1.5 星野 小雏（`hina` · 元气学妹）

**基础立绘 Prompt（`sprites/hina/normal.png`）**：
```text
<STYLE_ANCHOR>
Visual novel character standing sprite (tachie), knee-up three-quarter body shot, facing slightly 3/4 toward viewer, centered, full head visible with breathing room at top.
Character: 16-year-old energetic Japanese high school freshman girl, genki junior / track-club archetype. Bright tangerine-orange hair tied in a bouncy side ponytail on the right with a red scrunchie; sparkling golden-orange big eyes, bright beaming open-mouth smile showing a tiny cute fang (yaeba).
Outfit: White school shirt with sky-blue ribbon tie, dark navy pleated skirt, wearing an unzipped sporty orange-and-white track jacket over the uniform instead of a blazer, a small white bandage on her knee if visible.
Pose: Dynamic lively standing pose, leaning slightly forward with one hand in a cheerful loose fist near her chest and the other relaxed, full of energy.
Background: Solid pure white background (#FFFFFF), clean silhouette edges, even studio lighting with no cast shadow on background, 2:3 vertical aspect ratio.
```

### 1.6 黑羽 玲奈（`rena` · 小恶魔转学生）

**基础立绘 Prompt（`sprites/rena/normal.png`）**：
```text
<STYLE_ANCHOR>
Visual novel character standing sprite (tachie), knee-up three-quarter body shot, facing slightly 3/4 toward viewer, centered, full head visible with breathing room at top.
Character: 17-year-old mysterious Japanese high school girl, teasing koakuma (little devil) transfer student archetype. Long dark purple-black hair with subtle magenta-violet tips and one thin braided strand down the side; sharp alluring purple cat-like eyes with a small beauty mark (tear mole) beneath her left eye, playful enigmatic smirk.
Outfit: Slightly rebelliously worn school uniform — white shirt with loosened crimson red ribbon tie and sleeves rolled up to forearms, stylish short black cropped jacket with subtle silver chain accent, dark navy pleated skirt.
Pose: Standing with a confident slight tilt of her hips, one index finger playfully touching her chin/lip while the other hand rests on her hip.
Background: Solid pure white background (#FFFFFF), clean silhouette edges, even studio lighting with no cast shadow on background, 2:3 vertical aspect ratio.
```

### 1.7 佐藤 大辅（`daisuke` · 损友）

**基础立绘 Prompt（`sprites/daisuke/normal.png`）**：
```text
<STYLE_ANCHOR>
Visual novel character standing sprite (tachie), knee-up three-quarter body shot, facing slightly 3/4 toward viewer, centered, full head visible with breathing room at top.
Character: 17-year-old cheerful Japanese high school boy, comedic best-friend archetype. Short spiky dark-brown hair, sporty dark headband pushed up on forehead, expressive brown eyes, wide goofy grin, friendly approachable face.
Outfit: Unbuttoned dark navy Japanese boys' school blazer revealing a casual white T-shirt underneath, grey plaid school trousers, over-ear headphones hanging casually around his neck.
Pose: Relaxed friendly pose, one hand behind his neck or resting in his trouser pocket, casual buddy energy.
Background: Solid pure white background (#FFFFFF), clean silhouette edges, even studio lighting with no cast shadow on background, 2:3 vertical aspect ratio.
```

### 1.8 绫濑 响子（`kyouko` · 慵懒班主任）

**基础立绘 Prompt（`sprites/kyouko/normal.png`）**：
```text
<STYLE_ANCHOR>
Visual novel character standing sprite (tachie), knee-up three-quarter body shot, facing slightly 3/4 toward viewer, centered, full head visible with breathing room at top.
Character: 27-year-old Japanese female high school homeroom teacher, sleepy lazy-cool sensei archetype. Long wavy wine-red hair loosely tied in a low messy ponytail with stray strands framing her face; half-lidded tired amused eyes behind thin-framed rectangular glasses, slight relaxed wry smile.
Outfit: Crisp white button-up blouse (top button undone), sleek black pencil skirt, an unbuttoned white lab coat draped loosely over her shoulders/arms.
Pose: Standing in a relaxed slightly slouched posture, holding a small canned coffee in one hand while the other hand rests in her lab coat pocket.
Background: Solid pure white background (#FFFFFF), clean silhouette edges, even studio lighting with no cast shadow on background, 2:3 vertical aspect ratio.
```

---

### 1.9 通用表情差分编辑指令（用于批量生成其余 7 个表情）

将确认好的 `<char_id>/normal.png` 作为参考图上传，每次**只替换方括号中的表情描述**：

```text
Edit the provided visual novel character sprite to create an expression variant.
CRITICAL CONSTRAINTS: Keep the EXACT same character identity, hair, outfit, body proportions, camera framing, lighting, lineart style, and solid background color. Only modify the facial expression (eyes, eyebrows, mouth, blush/sweat marks) and very subtle hand/head tilt if needed.

Target expression: [<EXPRESSION_DESC>]
```

**7 个表情的 `<EXPRESSION_DESC>` 对照表**：

| 文件名 | `<EXPRESSION_DESC>` | 角色微调备注 |
|---|---|---|
| `happy.png` | `Bright joyful smile, eyes curved happily (smiling eyes), raised cheeks, cheerful warm vibe.` | 栞（shiori）改为极轻微的微笑（`very subtle tiny gentle smile, slightly softer eyes`），保持三无感 |
| `sad.png` | `Downcast sad expression, slightly furrowed angled-up eyebrows, watery glistening eyes looking slightly down, small frown.` | 丽华（reika）略带倔强不甘；小雏（hina）像垂下耳朵的小狗 |
| `angry.png` | `Puffed cheeks or sharp furrowed brows, intense scolding eyes, open mouth shouting/reproaching, optional tiny anime anger vein mark.` | 澪（mio）改为“温柔但带压迫感的眯眼微笑（腹黑生气）”；栞仅微微皱眉 |
| `surprised.png` | `Wide open shocked eyes with slightly smaller pupils, raised eyebrows, small open 'o' mouth, subtle anime shock lines near head.` | 全员适用 |
| `shy.png` | `Flustered embarrassed expression, prominent rosy pink anime blush across cheeks and nose, eyes darting slightly away, wavy shy mouth or slight pout.` | 丽华/玲奈特别重要（反差萌核心）；栞可以把书稍微举高一点遮住下巴 |
| `thinking.png` | `Thoughtful pondering expression, eyes looking slightly up and to the side, eyebrows slightly knitted, lips pursed thoughtfully.` | 适合讲解/审题阶段 |
| `smug.png` | `Confident mischievous smug grin, half-lidded teasing eyes, one eyebrow slightly raised, playful triumphant aura.` | 丽华、玲奈、响子、大辅的高频核心表情 |

---

## 2. 场景背景提示词（14 张主背景 + 1 张黑板特写）

**背景通用风格头（`BG_ANCHOR`）**：
```text
High-detail Japanese anime visual novel background art, Makoto Shinkai and Key visual novel aesthetic, painterly luminous lighting, rich atmospheric perspective, crisp architectural details, clean anime sky and clouds, 16:9 widescreen composition (1920x1080), eye-level camera perspective suitable for placing character sprites in the foreground, NO people, NO characters, NO text, NO UI.
```

| ID | 场景 | Prompt（在前面拼接 `BG_ANCHOR`） |
|---|---|---|
| `clubroom_day` | 旧图书馆二楼·学习部部室（白天） | `Cozy high school after-school study clubroom on the second floor of an old wooden school library. Large sunlit wooden windows overlooking blooming sakura trees, a long central wooden table with stacked textbooks, notebooks, and tea cups, tall vintage bookshelves lining the walls, a small chalkboard on one wall, warm afternoon sunlight streaming in with floating dust motes.` |
| `clubroom_sunset` | 学习部部室（黄昏） | `Same cozy study clubroom in the old school library at golden sunset hour. Deep warm amber and orange sunlight flooding across the wooden table and bookshelves, long soft shadows, glowing orange sky outside the tall windows, nostalgic sentimental anime atmosphere.` |
| `classroom_day` | 教室（白天） | `Classic Japanese high school classroom in bright morning/daytime. Rows of wooden desks and chairs, green blackboard at the front, large windows on the left with fluttering sheer white curtains, bright blue sky and white clouds outside, clean sunlight beams on the polished wooden floor.` |
| `classroom_sunset` | 教室（黄昏） | `Classic Japanese high school classroom after school at sunset. Empty desks bathed in rich orange-red twilight glow from the windows, dramatic long shadows stretching across the floor, warm nostalgic after-school mood.` |
| `corridor_day` | 学园走廊（早晨） | `Bright Japanese high school hallway in fresh morning sunlight. Long row of tall windows on the left casting rhythmic rectangles of light on the polished linoleum floor, classroom sliding doors with wooden frames on the right, clean airy springtime anime look.` |
| `library_evening` | 旧图书馆·闭馆暮色（栞结局） | `Quiet atmospheric old Japanese school library near closing time at twilight. Towering dark wooden bookshelves receding into perspective, warm glowing green-shaded brass desk lamps lighting a quiet reading table by a tall arched window, deep twilight blue sky outside, serene poetic silence.` |
| `rooftop_sunset` | 学校天台（黄昏） | `Japanese high school rooftop at breathtaking sunset. Chain-link safety fence in the midground, concrete ground with a small bench and rooftop entrance door on the side, expansive glowing orange-pink-violet sky, distant coastal Japanese town and sparkling sea on the horizon.` |
| `rooftop_rain` | 学校天台（雷雨夜·丽华结局） | `Japanese high school rooftop on a dramatic rainy evening. Wet reflective concrete ground, chain-link fence with glistening raindrops, moody dark indigo stormy clouds illuminated by distant soft lightning glow, sheltered doorway overhang in foreground, intense romantic anime mood.` |
| `student_council_sunset` | 学生会室（黄昏·澪结局） | `Refined Japanese high school student council room at late afternoon sunset. Neat executive desk and meeting table with neatly stacked files, a ceramic teapot and two teacups, vase of white camellias by the window, warm golden-pink sunlight casting a tender farewell glow.` |
| `sakura_slope_sunset` | 海边樱花坡道（黄昏·千夏结局） | `Iconic Japanese coastal hillside road lined with blooming cherry blossom trees descending toward a sparkling golden sunset ocean. Floating pink sakura petals in the warm breeze, utility poles, quiet seaside town rooftops below, timeless romantic galgame scene.` |
| `playground_sunset` | 学校操场（夕阳·小雏结局） | `Japanese high school athletic track and field at brilliant sunset. Red-brown dirt running track lines leading into perspective, school building silhouette and soccer goals in the background, dramatic fiery orange and gold clouds in a vast sky, energetic yet bittersweet youth vibe.` |
| `seaside_station_sunset` | 海边车站（黄昏·玲奈结局） | `Nostalgic small unmanned Japanese seaside train station platform at dusk. Weathered wooden bench under a small canopy, single rail track right next to the calm twilight ocean, warm glowing platform lamps turning on against a violet-orange sunset sky, melancholic romantic atmosphere.` |
| `cafe_afternoon` | 街角咖啡馆（午后） | `Charming small Japanese neighborhood cafe interior on a sunny afternoon. Warm wooden tables and cozy booth seats, sunlit window overlooking a quiet street, potted green plants, soft pendant lights, faint bokeh of coffee counter in the background.` |
| `study_night` | 主角卧室书桌（深夜） | `Cozy Japanese high school student's bedroom study corner at late night. Wooden desk illuminated by a warm glowing desk lamp, open notebooks, textbook, mug, bookshelves, bedroom window showing a calm starry night sky and distant city lights.` |
| `blackboard_closeup` | 黑板特写（`board` 公式演出底图） | `Clean slightly textured dark green Japanese classroom chalkboard surface filling the frame, subtle chalk dust smudges around the edges, thin wooden chalk tray with white and colored chalk pieces at the very bottom edge, flat front-facing composition with a wide clean empty center area for overlaying math formulas and diagrams, NO text, NO equations drawn.` |

---

## 3. 事件与结局 CG 提示词（8 张，16:9 横版）

> **制作方法**：务必**上传对应角色的 `normal.png` 立绘作为角色参考图**，再配合下列 Prompt 生成，确保 CG 里的脸和立绘一致。

| 文件名 | 对应结局 | Prompt（拼接 `STYLE_ANCHOR`，16:9 widescreen, cinematic anime CG illustration） |
|---|---|---|
| `end_chinatsu.jpg` | 千夏 Good End（樱花坡道告白） | `Cinematic galgame ending CG, 16:9. Using the provided character reference for Chinatsu (chestnut bob, green clover hairclip, mint cardigan tied at waist). Standing on a coastal cherry blossom slope at golden sunset, wind blowing sakura petals around her. She turns back toward the viewer (first-person POV), blushing deeply with tears of joy and a radiant heartfelt smile, holding her notebook close to her chest. Dramatic warm backlighting, sparkling lens flare.` |
| `end_reika.jpg` | 丽华 Good End（雷雨夜天台） | `Cinematic galgame ending CG, 16:9. Using the provided character reference for Reika (blonde twin tails with black ribbons, ruby eyes). Sheltered under the school rooftop doorway overhang during a pouring rainstorm at twilight, holding a transparent umbrella tilted toward the viewer. Her cheeks are brightly flushed as she looks sideways shyly yet sincerely, offering a slightly trembling hand, rain droplets sparkling in the cool blue twilight.` |
| `end_mio.jpg` | 澪 Good End（学生会室） | `Cinematic galgame ending CG, 16:9. Using the provided character reference for Mio (long straight black hair, white camellia hair ornament, violet eyes). Inside the golden sunlit student council room after graduation ceremony, sitting by the window with cherry petals drifting in. She leans gently toward the viewer with a tender, rare tearful happy smile, holding a ribbon-tied keepsake book, soft dreamy bokeh.` |
| `end_shiori.jpg` | 栞 Good End（闭馆图书馆） | `Cinematic galgame ending CG, 16:9. Using the provided character reference for Shiori (short silver-white hair, round glasses, oversized beige cardigan). Seated beside the viewer at a warm lamp-lit library table after closing time, deep twilight blue outside the tall window. She holds an open book between them, looking up softly at the viewer with a rare gentle affectionate smile and faint blush, peaceful intimate golden lamp glow.` |
| `end_hina.jpg` | 小雏 Good End（夕阳操场最后一棒） | `Cinematic galgame ending CG, 16:9. Using the provided character reference for Hina (orange side ponytail, orange-white track jacket). On the sunset school running track, golden-orange sky behind her. She reaches out enthusiastically toward the viewer holding a relay baton, laughing brightly with shining eyes and flushed cheeks, hair fluttering dynamically in the evening breeze, vibrant youthful energy.` |
| `end_rena.jpg` | 玲奈 Good End（海边车站约定） | `Cinematic galgame ending CG, 16:9. Using the provided character reference for Rena (dark purple-black hair, cat eyes, tear mole, short black jacket). At a nostalgic seaside train platform at violet-orange dusk, ocean shimmering behind her. Without her usual teasing mask, she looks straight at the viewer with a genuinely vulnerable, warm smile and soft blush, pinkies raised as if making a promise, glowing station lights.` |
| `end_normal.jpg` | Normal End（学习部全员合照） | `Cinematic galgame ending CG, 16:9. Warm group celebration scene inside the sunlit after-school study clubroom, decorated with study notes and snacks on the wooden table. The six heroines (using their character references) gathered joyfully around the table smiling directly at the camera as if taking a commemorative group photo, bright cheerful golden afternoon sunlight, heartwarming slice-of-life anime finale.` |
| `end_remedial.jpg` | 补习 End（暑假地狱补习） | `Comedic anime visual novel CG, 16:9. Inside a sunny summer classroom with towering stacks of textbooks and test papers on a desk. Using references for Kyouko (lazy teacher with canned coffee pointing at a blackboard with a grin) and Daisuke (panicking comedically next to a pile of worksheets), bright humorous slice-of-life anime style, lighthearted comedic defeat mood.` |

---

## 4. UI 与视觉包装提示词

> 原生端（SwiftUI / Compose / WinUI / ArkUI）大部分 UI 建议用**原生矢量 + 玻璃拟态（Glassmorphism）**直接画，清晰适配任意 DPI 与横竖屏；只有以下几个视觉锚点需要出图：

| 文件名 | 用途 | 规格 | Prompt |
|---|---|---|---|
| `ui/title_bg.jpg` | 标题画面主视觉 | 16:9（1920×1080） | `Breathtaking anime visual novel title screen key visual background, 16:9. A scenic Japanese coastal hillside school (Hoshimi Academy) seen from a cherry-blossom lined slope overlooking a sparkling blue spring ocean, floating pink sakura petals and a few drifting notebook pages catching the sunlight in a bright clear sky, wide open airy sky area on the upper-left for placing a game logo, Makoto Shinkai luminous anime style, NO people, NO text.` |
| `ui/app_icon.png` | 五端 App 图标 | 1:1（1024×1024） | `Modern clean anime-style mobile/desktop app icon, 1:1 square. An open glowing magical textbook with delicate pink cherry blossom petals and sparkling star motifs floating upward out of its pages, pastel sky-blue to sakura-pink gradient background, crisp vector-like anime polish, centered iconic silhouette, readable at small sizes, NO text.` |
| `ui/dialogue_ornament.png` | 对话框角落装饰 | 512×512 透明 | `Delicate flat gold and sakura-pink anime visual novel UI corner ornament, minimalist star and cherry blossom filigree motif, clean crisp vector style on pure white background, suitable as a dialogue box accent, NO text.` |
| `ui/note_card_ornament.png` | 知识手账卡片角标 | 512×512 透明 | `Cute minimalist anime-style bookmark ribbon and sparkling four-point star emblem in pastel gold and ice-blue, clean vector UI asset on pure white background, NO text.` |

---

## 5. 音频（BGM & 音效）生成提示词

### 5.1 BGM（6 首，适用于 Suno / Udio，均开启 **Instrumental / 纯音乐**，导出无缝循环或淡入淡出）

| ID | 使用场景 | Suno / Udio Prompt |
|---|---|---|
| `title` | 标题画面 | `Japanese visual novel title screen theme, bright nostalgic piano and acoustic guitar melody, gentle strings swell, warm springtime breeze feeling, hopeful and tender, Key / Clannad inspired anime OST, instrumental, 95 BPM, loopable` |
| `daily` | 日常讲解 / 闲聊 | `Lighthearted Japanese slice-of-life anime BGM, playful acoustic guitar, soft marimba, light piano and brushed drums, cozy after-school clubroom atmosphere, cheerful relaxing study music, instrumental, 108 BPM, seamless loop` |
| `thinking` | 深入讲解 / 定义 / 公式 | `Calm lo-fi anime study visual novel BGM, gentle Rhodes electric piano, soft plucked harp, subtle warm pad, focused library afternoon mood, peaceful intellectual tone, instrumental, 82 BPM, loopable` |
| `tense` | 问答 / Boss 挑战题 | `Energetic Japanese visual novel quiz battle BGM, upbeat staccato strings, crisp rhythmic piano, light synth bass and snare beat, exciting academic showdown yet playful, Ace Attorney / persona study vibe, instrumental, 132 BPM, loopable` |
| `warm` | 好感上升 / 谈心 / 告白 | `Emotional Japanese galgame romance BGM, delicate solo piano with warm cello and soft strings, sunset nostalgia, heartfelt touching melody, Makoto Shinkai anime soundtrack style, instrumental, 76 BPM` |
| `ending` | 结局结算 | `Uplifting bittersweet Japanese visual novel ending theme, sparkling piano arpeggios, full warm orchestral strings, acoustic guitar, sense of accomplishment and graduation warmth, instrumental, 92 BPM` |

### 5.2 音效 SFX（7 个，适用于 ElevenLabs Sound Effects / 开源 CC0 音效库）

| 文件名 | 触发时机 | Prompt |
|---|---|---|
| `click.wav` | 推进对话 / 按钮点击 | `Soft crisp pleasant anime UI wooden/glass tap click sound, subtle, 0.1s` |
| `page.wav` | 弹出知识卡 / 翻开手账 | `Clean crisp paper notebook page turning sound, light and cozy, 0.4s` |
| `correct.wav` | 答对题目 | `Bright cheerful anime game quiz correct answer chime, sparkling two-note bell ding-dong, positive, 0.6s` |
| `wrong.wav` | 答错题目 | `Playful light comedic anime quiz wrong buzz sound, soft low wooden bonk, not harsh, 0.4s` |
| `sparkle.wav` | `effect: sparkle` / 重点强调 | `Magical anime twinkling starlight chime shimmer sound effect, bright and airy, 0.8s` |
| `heart.wav` | `affection` 好感度提升 | `Sweet warm anime dating-sim affection-up chime, gentle ascending harp glissando with soft bell, 0.9s` |
| `chime.wav` | 章节切换 / 下课铃 | `Soft nostalgic Japanese school bell Westminster chime (short phrase), warm distance reverb, 2.5s` |

---

## 6. 出图验收清单（QA Checklist）

每生成完一批素材，按以下清单快速核对，合格再放入 `pack_default/`：

- [ ] **角色一致性**：同一角色的 8 个表情叠在一起切换时，**头顶位置、肩膀轮廓、校服领结颜色**不发生明显跳动。
- [ ] **无穿帮文字**：背景和立绘里没有任何 AI 乱码字母、假水印。
- [ ] **抠图干净**：立绘边缘无白边/绿边，放在暗色背景（如 `rooftop_rain`、`study_night`）下检查尤为重要。
- [ ] **身高比例**：各角色在 `pack.json` 中配置 `heightScale`（例如 栞 `0.92`、丽华 `0.95`、千夏 `0.98`、澪 `1.04`、响子 `1.06`、大辅 `1.10`），同屏时视觉自然。
- [ ] **UI 留白**：所有背景底部 28% 区域不要有太花哨的强对比元素（那是对话框放置区）。
- [ ] **黑板底图**：`blackboard_closeup.jpg` 中央干净，方便程序直接叠加渲染数学公式或图表。
