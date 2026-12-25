<div align="center">

# 🌸 Gal Everything · 万物皆可 Galgame

**把 PDF、讲义和课堂笔记变成一部可以游玩的校园 Galgame。**

*学习，从"硬啃"变成"推剧情、答选项、刷好感"。*

[![Rust](https://img.shields.io/badge/内核-Rust-orange?logo=rust)](core/)
[![SwiftUI](https://img.shields.io/badge/macOS-SwiftUI%20原生-blue?logo=swift)](apps/macos/)
[![WPF](https://img.shields.io/badge/Windows-x64%20%7C%20ARM64-blue)](apps/windows/)
[![License](https://img.shields.io/badge/license-MIT-green)](LICENSE)
[![Platforms](https://img.shields.io/badge/平台-macOS%20✅%20|%20iOS%20|%20Windows%20✅%20|%20Android%20|%20鸿蒙-lightgrey)](#-平台支持)

</div>

---

## ✨ 这是什么

导入一份课件、教材、论文或笔记后，你可以在剧情中学习和复习。

1. **自动分析**文档结构：章节、定义、公式、列表、例子、易错点；
2. **自动编排**成一部校园恋爱冒险 Galgame：剧情对话讲解知识、黑板展示公式、选项即知识问答；
3. 用**软件预设的人设、立绘、背景、UI、演出**直接开玩——不需要你准备任何美术素材。

> 你在"放课后学习部"里和 6 位性格各异的少女一起攻略这份资料。答对题目，她们会害羞、会夸你、好感度上升；答错了，她们会吐槽并认真再讲一遍。最后根据正确率和好感度，进入不同结局。

## 🎮 玩法一览

| Galgame 元素 | 学习含义 |
|---|---|
| 💬 剧情对话 | 知识点讲解，由不同角色按各自职能演绎 |
| 🧮 黑板特写 | 公式、表达式上黑板 |
| 📇 知识卡片 | 重点定义、列表、易错点自动收进**知识手账**，标注原文页码 |
| ❓ 选项分支 | 知识问答与 **Boss 压轴题**，题目全部来自原文 |
| ❤️ 好感度 | 答题正确率 + 剧情选择，决定走哪位女主的路线 |
| 📕 错题本 | 答错的题自动收录，可随时重刷 |
| 🏆 多结局 | Good End（专属女主结局）/ Normal End / 补习 End |
| 💾 存读档 | 多槽位存档、快速存读档、Backlog 对话回看、Auto / Skip |

## 👥 放课后学习部 · 角色阵容

舞台是**私立星见学园**。你是成绩吊车尾的男主，被班主任"发配"进学习部补课。

| 角色 | 属性 | 教学职能 |
|---|---|---|
| 柚木 千夏 | 青梅竹马 | 学习搭档：替你提问、复述确认 |
| 西园寺 丽华 | 傲娇大小姐 | 出题官：纠错、抠细节 |
| 白鸟 澪 | 温柔学姐 · 学生会长 | 主讲：系统讲解 |
| 水无月 栞 | 三无文学少女 | 定义官：精准定义、发知识卡 |
| 星野 小雏 | 元气学妹 | 举例官：生活类比、口诀 |
| 黑羽 玲奈 | 小恶魔转学生 | 挑战官：陷阱题、Boss 题 |
| 佐藤 大辅 | 搞笑损友 *(配角)* | 错误示范、好感情报 |
| 绫濑 响子 | 慵懒班主任 *(配角)* | 开场布置课题、章末总结 |

完整人设与台词模板见 [docs/characters.md](docs/characters.md)。

## 🧠 核心设计：导演与编剧分离

**不一定需要大模型。** 软件把"生成剧本"拆成两部分：

- **导演（纯程序，永远存在）**：结构分析、知识点抽取、自动出题、分镜编排、资源绑定。
- **编剧（可选）**：只负责把分镜里的台词写得更生动。

```mermaid
flowchart LR
  A["PDF / MD / TXT"] --> B["文本 + 字号提取"]
  B --> C["结构分析<br/>标题·定义·公式·列表·例子·易错"]
  C --> D["知识点抽取 & 自动出题"]
  D --> E["导演：分镜编排"]
  E --> F{"编剧档位"}
  F -->|"L0 纯程序（默认）"| G["角色口癖模板库"]
  F -->|"L2 大模型（可选）"| H["逐章润色台词"]
  G --> I["校验 & 编译"]
  H --> I
  I --> J["剧本 IR → 原生播放器"]
  I --> K["导出 WebGAL / Ren'Py"]
```

| 档位 | 方式 | 成本 | 特点 |
|---|---|---|---|
| **L0 纯程序**（默认） | 规则 + 台词模板库 | 本机离线运行 | 从材料抽取知识点，按规则组织对话和题目 |
| **L2 大模型**（可选） | 兼容 API（本机或云端）、命令行工具或手动交换 | 视模型、订阅和调用方式而定 | 逐章润色可编辑的对白，原文、题目和答案受保护 |

> 题目和知识卡标注来源页码。选项优先取自同一份材料，术语不足时会补入模板干扰项。模型润色只改允许编辑的台词，题目与答案由本地程序生成。

## 🏗️ 架构：Rust 共享内核 + 各端官方原生 UI

```text
gal-everything/
├── core/                      # Rust 共享内核（一份代码，五端共用）
│   └── crates/
│       ├── gal-core/          # 分析 / 导演 / 编剧 / 运行时状态机 / WebGAL·Ren'Py 导出
│       ├── gal-ffi/           # C ABI 静态库/动态库（include/gal_core.h）
│       └── gal-cli/           # 命令行：PDF/MD/TXT → 剧本 + WebGAL + Ren'Py
├── apps/
│   ├── macos/                 # ✅ macOS 原生 SwiftUI 应用（首发）
│   ├── ios/                   # 🚧 预留
│   ├── windows/               # ✅ Windows WPF 桌面播放器
│   ├── android/               # 🚧 预留（Jetpack Compose）
│   └── harmonyos/             # 🚧 预留（ArkUI）
├── assets/pack_default/       # 预设资源包（立绘 / 背景 / CG / 音频）
└── docs/                      # 人设圣经、美术与音频提示词、多平台接入指南
```

**分工原则**：内核负责全部逻辑（PDF 分析、剧本生成、状态机、存读档、好感度、错题本）；各平台壳只负责"把内核输出的画面状态画出来"，并接入系统能力（文件选择、PDF 提取、音频）。

**为什么这样做**

- 文档提取和剧本编排在后台执行，立绘和背景按需预载。
- macOS 和 Windows 应用内置八名角色的立绘、十五张场景图、八张结局插画和六首背景音乐。
- 🎯 各端行为一致，逻辑只写一次

## Windows 快速开始

在 [Windows player 构建记录](https://github.com/FoxBai/gal-everything/actions/workflows/windows-player.yml) 打开一次成功的构建，在 Artifacts 下载对应的压缩包。

- Intel 和 AMD 电脑选择 `GalEverything-win-x64`。
- 骁龙等 Arm 电脑选择 `GalEverything-win-arm64`。

完整解压到同一文件夹，双击 `GalEverything.exe`。运行时、字体、角色与场景已包含在包内。第一次打开可试玩「微积分速通」，也可把自己的讲义拖入窗口。详见 [Windows 操作与构建说明](apps/windows/README.md)。

## 🖥️ 平台支持

| 平台 | UI 框架 | 状态 |
|---|---|---|
| **macOS** | SwiftUI（PDFKit 提取文本） | ✅ 已实现 |
| iOS | SwiftUI（可复用 macOS 视图层） | 🚧 预留，见 [apps/ios](apps/ios/README.md) |
| **Windows** | WPF（.NET 10） | ✅ [原生 x64 / ARM64 播放器](apps/windows/README.md) |
| Android | Jetpack Compose | 🚧 预留，见 [apps/android](apps/android/README.md) |
| 鸿蒙 NEXT | ArkUI（ohos-rs 绑定） | 🚧 预留，见 [apps/harmonyos](apps/harmonyos/README.md) |

各端接入方式详见 [docs/platform-integration.md](docs/platform-integration.md)。

## 🚀 快速开始（macOS）

### 环境要求

- macOS 14+，Xcode 或 Command Line Tools（Swift 6）
- [Rust](https://rustup.rs) 稳定版工具链

### 编译并运行

```bash
git clone https://github.com/FoxBai/gal-everything.git
cd gal-everything

make run-mac      # 构建 Rust 内核并启动原生应用
make app-mac      # 或打包成可双击的 dist/Gal Everything.app
```

启动后：

1. 点 **试玩「微积分速通」** 体验内置示例。要使用自己的资料，点 **导入新课题**，或把文件拖进窗口。
2. 选择学习搭档、风格与章节上限。作品名留空时，程序会根据材料拟题。
3. **继续剧情** 打开最近游玩的作品。**我的书架** 可搜索作品名、文件名或角色名。重玩会重置自动进度，保留手动存档和结局。
4. 在 **手账** 中按章节、内容或页码查找知识卡。**错题本** 可以筛选未掌握的题。首页的 **人物与鉴赏** 收录书架中已解锁的结局插画。
5. 在对白或结局点 **导出作品**，同时生成 WebGAL 的游戏数据和可用 Ren'Py 打开的工程。

Mac 端会根据材料主题和演出风格拟定作品名，显示在书架及播放窗口。导入时可自行命名。PDF 的章节开场、知识卡和公式板书会并排展示原页，点画框或按 **P** 可放大、翻页，在阅读器中可把局部图表的当前视野存为该页画框。可定位的板书公式默认展示原页局部。原件按作品保存，移动输入文件后仍可阅读。Word（DOC、DOCX）、PowerPoint（PPT、PPTX）、Excel（XLS、XLSX）需要本机安装 LibreOffice，按文档打印版式转为 PDF，生成与展示使用同一套页码。纯文本、Markdown 和旧书架作品沿用文本演出。

播放时按空格、回车或右方向键推进，用数字选项作答。**A** 自动播放，**Tab** 切换快进，按住 **Control** 临时快进，遇到选择或答题时停止。**B / Page Up** 打开履历，**H** 隐藏界面，**S / L** 打开存读档，**F5 / F9** 快速存读档。播放器右上角键盘按钮列出快捷键。

### 命令行工具

```bash
cargo run --manifest-path core/Cargo.toml -p gal-cli -- 讲义.pdf \
    --heroine reika --style daily -o out/
```

| 参数 | 说明 |
|---|---|
| `--heroine` | 主攻女主：`chinatsu` `reika` `mio` `shiori` `hina` `rena` |
| `--style` | 风格：`daily` 日常 · `romcom` 恋爱喜剧 · `hotblood` 热血 · `mystery` 悬疑 |
| `--player` | 主角名（默认"悠真"） |
| `--max-chapters` | 最大章节数（默认 10） |
| `-o` | 输出目录，产出 `game.json`、`webgal/`、`renpy/game/script.rpy` |

### 运行测试

```bash
make test-core
```

## 🎨 自定义美术资源

默认资源包包含角色立绘、背景和结局 CG。要替换其中的素材：

1. 按 [docs/art-prompts.md](docs/art-prompts.md) 里的提示词，用 Gemini / GPT 等生成立绘、背景、CG；音频提示词同样在该文档中；
2. 按以下结构放入 `assets/pack_default/`（也可在应用设置里指定其他资源包目录）：

```text
assets/pack_default/
├── sprites/<角色ID>/<表情>.png     # 如 sprites/chinatsu/happy.png（1024×1536 透明 PNG）
├── bg/<背景ID>.jpg                # 如 bg/clubroom_day.jpg（1920×1080）
├── cg/<CG_ID>.jpg                 # 如 cg/end_chinatsu.jpg
├── ui/title_bg.jpg
└── audio/{bgm,sfx}/...
```

表情共 8 种：`normal` `happy` `sad` `angry` `surprised` `shy` `thinking` `smug`。

## 🔌 可选：接入大模型润色台词

macOS 和 Windows 在「导入新课题」的「转制方式」中选择。内置规则负责解析资料、生成剧情和出题。模型获得角色设定、作品与章节名、短节选和可编辑对白。写回只允许修改对应编号的台词或表情。每次导入可以单独选择方式。

| 方式 | 使用方法 |
| --- | --- |
| 离线生成 | 直接使用内置规则，不调用外部模型。 |
| OpenAI 兼容 API（本机或云端） | 在设置中填写服务地址和模型 ID。远程接口使用 HTTPS，本机回环地址支持 HTTP 和空密钥。Mac 可同时请求自动拟题。 |
| 命令行工具（实验性） | 安装并登录下表中的工具。程序从 PATH 和常用目录查找，也可以手动选择可信的命令行可执行文件。Windows 不运行批处理文件。 |
| 复制到聊天客户端 | 点「复制本章任务」，发给 ChatGPT、Claude、Kimi、豆包、飞书里的豆包工作或其他客户端。复制整段 JSON 答复，回来点「粘贴并应用」。选「保留原稿」会保留已完成的章节，跳过其余任务。 |

| 服务 | 实际调用的程序 |
| --- | --- |
| ChatGPT | `codex`（Codex CLI） |
| Claude | `claude`（Claude Code） |
| Antigravity | `agy` |
| Kimi | `kimi`（Kimi Code CLI） |
| DeepSeek | `dsh`（headless） |
| WorkBuddy | `codebuddy`（CodeBuddy Code） |
| 豆包 | `doubao`（豆包 CLI） |

桌面聊天窗口和命令行工具分别安装、授权。仅安装聊天客户端时可使用复制模式。调用命令行工具可能消耗账号额度、上传资料节选、记录会话或使用用户授予的工具权限。豆包 CLI 还会将任务文本作为进程参数，可能被本机其他进程读取。只对可信材料和程序使用这些入口。敏感材料可选「离线生成」，或使用自己确认只在本机处理资料的服务。

### 使用自己部署的模型

1. 在电脑上启动提供 OpenAI Chat Completions 接口的服务，例如 Ollama 或 LM Studio，并在该服务中加载模型。
2. 在「设置」填写服务的 Base URL 和模型 ID。例如 `http://127.0.0.1:11434/v1` 或 `http://127.0.0.1:1234/v1`。端口以实际配置为准，应用会自动追加 `/chat/completions`。
3. 导入时选「OpenAI 兼容 API（本机或云端）」。本机服务未启用鉴权时请留空密钥。若需要鉴权，在导入页填写本次使用的密钥。Mac 不会把钥匙串里的云端密钥发给本机服务。

应用连接现有服务，模型下载、加载和退出由服务管理。默认「离线生成」只使用内置规则。

每次命令行调用最多 180 秒。遇到版本、登录或回复格式错误，可以保留已完成的修改并使用剩余原稿，或取消生成。应用不会自动改用其他服务。测试用的替身程序只验证参数与数据传输，第三方账号、额度和服务端兼容性须在各自环境确认。

## 📤 导出到其他引擎

内核可把剧本导出为：

- **WebGAL**：将导出目录中 `webgal/` 的内容放进 WebGAL 工程的 `game/` 目录，可在浏览器试玩或用 Terre 编辑。
- **Ren'Py**：在启动器中打开 `renpy/` 工程。美术、剧本选择、知识卡、答题和结局已打包。

macOS 播放器默认使用鸿蒙黑体 HarmonyOS Sans SC。打开「设置 → 字体」可以跟随系统，或导入本地 TTF、OTF 文件。内置字体随 WebGAL 和 Ren'Py 作品打包，可离线游玩。自选字体默认仅本机使用，勾选「将已获授权的字体随游戏导出」后会一并嵌入。从源码运行 CLI 时，先执行 `make prepare-font` 可准备同款默认字体。

macOS 导入 Word、PowerPoint 和 Excel 需要安装 LibreOffice。非 macOS 的命令行工具通过 Poppler 的 `pdftotext` 按页提取 PDF。从仓库以外运行 CLI 时，可通过 `GAL_ASSET_PACK` 指定资源包目录。

## 🗺️ 路线图

- [x] Rust 内核：分析 / 导演 / 运行时 / 导出
- [x] macOS 原生客户端（导入、演出、手账、错题本、存读档、结局）
- [x] 内置立绘、背景、结局 CG 和六首循环 BGM
- [ ] iOS（复用 SwiftUI 视图层）
- [x] Windows 原生客户端（x64、ARM64）
- [ ] Android、鸿蒙 NEXT 原生壳
- [x] 扫描版 PDF 的系统 OCR 支持
- [ ] 端侧小模型润色（L1）、角色 TTS 配音
- [ ] PDF 图表转"CG"、间隔重复复习
- [ ] 资源包 / 人设包社区分享

## 📚 文档

- [人设圣经与台词模板](docs/characters.md)
- [美术与音频生成提示词手册](docs/art-prompts.md)
- [多平台接入指南](docs/platform-integration.md)

## ⚠️ 已知限制

- 纯扫描 PDF 会优先调用 macOS Vision / Windows 内置 OCR 自动识别文字并出题；未识别出文字或未安装系统 OCR 语言包时，按原页读图并显示「已读完，未测验」。
- L0 台词基于模板，读起来比大模型润色版更"程式化"；
- 自定义资源包缺少立绘时，播放器会显示程序绘制的替代图。

## 🤝 参与贡献

欢迎 Issue 和 PR！尤其欢迎：各平台原生壳、更多角色/资源包、台词模板扩充、文档结构识别的改进。

## 📄 许可证

[MIT](LICENSE)
