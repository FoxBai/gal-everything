# Gal Everything for Windows

Windows 10 2004（内部版本 19041）及以上的 64 位桌面应用。界面使用 WPF，打包时包含 .NET 10 运行时和与处理器架构匹配的 Rust 动态库。无需先安装开发工具。

## 打开应用

1. 登录 GitHub，在 [Windows player](https://github.com/FoxBai/gal-everything/actions/workflows/windows-player.yml) 中打开最新成功的构建。
2. 从 Artifacts 下载 `GalEverything-win-x64`（Intel / AMD）或 `GalEverything-win-arm64`（Arm）。可在 Windows 设置的「系统 → 系统信息 → 系统类型」确认架构。
3. 完整解压，保留 `GalEverything.exe`、`gal_ffi.dll` 和 `pack_default` 的相对位置，双击 `GalEverything.exe`。测试构建没有发行商签名。
4. 选择「试玩」体验内置课程。也可以拖放文档，或从「导入新课题」选取文件。作品名留空时根据材料自动拟题。

## 材料与数据

- 支持 TXT、Markdown 和带文字层的 PDF。使用 PdfPig 逐页读取文字，保留空白页的页码。原页由 PDFium 渲染，按 P 可翻页、缩放。放大并滚动到公式或插图后，点「保存当前取景」，剧情中会显示该选区。纯扫描件可以按页阅读。需要从图片中的文字出题时，请先做 OCR。
- Word、PowerPoint、Excel 和 OpenDocument 文件依赖安装在默认位置的 LibreOffice。转换在独立的临时配置目录中运行。
- 默认离线生成。可在设置中指定 OpenAI 兼容服务地址和模型，再在导入时选择「OpenAI 兼容 API（本机或云端）」。本机服务可填写 `http://127.0.0.1:1234/v1`，端口以实际配置为准，未启用鉴权时密钥可留空。该操作会将部分材料和台词发送给所选服务，API Key 仅在当次使用。
- 作品、原件 PDF 副本、进度、手动存档和设置保存在 `%LOCALAPPDATA%\GalEverything`。更换程序文件夹时可以继续使用原有书架。删除作品不会删除导入时使用的原始文件。
- 默认字体为鸿蒙黑体。可切换到系统字体，或导入 TTF / OTF。导出 WebGAL 和 Ren'Py 工程时，使用自定义字体会询问其分发许可。

## 操作

| 快捷键 | 操作 |
|---|---|
| 空格、Enter、→ | 补完台词或继续 |
| 1–9、数字小键盘 | 选择分支或作答 |
| A、Tab、按住 Ctrl | 自动播放、切换快进、临时快进 |
| H、右键单击舞台 | 隐藏或恢复界面 |
| B、Page Up | 对话履历 |
| J、P | 学习手账、资料原件 |
| S、L | 选择存档、读档槽 |
| F5、F9 | 快速存档、快速读档 |
| F1、?、Esc | 按键说明、退出当前面板 |
| F11 | 切换全屏 |

## 从源码构建

在 Windows 上使用 PowerShell 7、.NET 10 SDK、Rust stable（MSVC）及 Visual Studio 的 C++ 桌面生成工具。在仓库根目录执行以下命令，默认使用当前电脑的处理器架构。

```powershell
./scripts/package-windows.ps1 -Test
```

构建脚本根据默认素材生成多尺寸图标，校验字体摘要，然后发布到 `dist/GalEverything-win-<arch>`。可用 `-Arch x64` 或 `-Arch arm64` 指定架构。首次构建需要联网获取依赖。

`-Test` 从发布目录启动应用并使用独立临时书架，验证试玩、存读档、PDF 页码和双引擎导出，窗口截图及日志输出至 `dist/test-<arch>`。GitHub Actions 在两种架构上分别运行测试。请勿将 `Windows-checks-*` 截图包当成应用包。
