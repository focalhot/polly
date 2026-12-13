# Polly · 英语润色

[![CI](https://github.com/focalhot/polly/actions/workflows/ci.yml/badge.svg)](https://github.com/focalhot/polly/actions/workflows/ci.yml)

把剪贴板里的英文发给 LLM，用中文给出「语法 / 地道程度 / 修改建议 / 修改对照 / 综合评价」，再自动用系统离线语音把最佳表达读一遍。

技术栈是 **Flutter**，版本由 [FVM](https://fvm.app) 固定（`.fvm/fvm_config.json` → **3.44.9 / Dart 3.12**），一套代码同时支持 **macOS、Windows、Linux、iOS、Android**：

| 平台 | 触发方式 | 朗读 | 开机自启动 |
| --- | --- | --- | --- |
| macOS | `⌃⌥V` 全局快捷键 | `flutter_tts`（离线） | SMAppService（macOS 13+） |
| Windows | `Ctrl+Alt+V` 全局快捷键 | `flutter_tts`（离线） | `HKCU\…\Run` |
| Linux | `Ctrl+Alt+V` 全局快捷键 | `spd-say` / `espeak-ng` | `~/.config/autostart` |
| iOS / Android | App 内「分析剪贴板」+ 手动粘贴 | `flutter_tts`（离线） | — |

移动端没有全局快捷键，也没有后台读剪贴板的权限，所以交互是「在 App 里粘贴 → 分析」，同样会自动朗读。

## 目录结构

```
polly/
├── lib/
│   ├── main.dart            入口：加载配置、初始化桌面窗口
│   ├── app.dart             MaterialApp（中文界面、明暗主题）
│   ├── controller.dart      应用状态：流式分析、朗读、快捷键、设置保存
│   ├── core/
│   │   ├── config.dart      配置模型 + JSON 存储 + 旧 config.toml 迁移
│   │   ├── prompt.dart      分析提示词（原文保留 + SPEAK 约定）
│   │   ├── analysis.dart    输入规整、SPEAK 抽取、朗读文本清洗
│   │   └── markdown.dart    约 250 行的极简 Markdown 解析器
│   ├── llm/chat_client.dart OpenAI 兼容的 SSE 流式客户端（可取消）
│   ├── services/
│   │   ├── tts_service.dart     平台语音（Linux 走 spd-say / espeak）
│   │   ├── hotkey_service.dart  桌面全局快捷键
│   │   └── autostart_service.dart 开机自启动
│   └── ui/                 首页、设置页、Markdown 渲染
├── test/                   单元测试 + Widget 测试
├── integration_test/       真机/模拟器冒烟测试
├── tool/check_coverage.dart 覆盖率阈值检查
├── .github/workflows/ci.yml 跨平台 CI（FVM 锁版本）
├── lefthook.yml            提交前 format / analyze / test
├── assets/                 icon.png / icon-dock.png（原始图标）
├── macos/ windows/ linux/ ios/ android/   平台工程
```

## 环境（FVM）

```bash
dart pub global activate fvm   # 只需一次
fvm install                    # 按 .fvm/fvm_config.json 安装 3.44.9
fvm flutter pub get
```

之后所有命令都用 `fvm flutter …` 执行；直接敲 `flutter` 会用到你全局的版本。
`.fvm/fvm_config.json` 需要提交，`.fvm/flutter_sdk` 是对应 SDK 的软链接，已在 `.gitignore` 中忽略。
VS Code 的 Dart/Flutter 插件通过 `.vscode/settings.json` 指向 `.fvm/flutter_sdk`，无需手动切 SDK。

## 快速开始

```bash
fvm flutter run -d macos      # 或 windows / linux / <设备>
```

首次运行请在 **设置** 里选服务商并填 API Key。

支持两种后端，都走 OpenAI 兼容的流式接口：

| 服务商 | Base URL | 默认模型 | Key 来源 |
| --- | --- | --- | --- |
| OpenCode Go | `https://opencode.ai/inference/go/openai/v1` | `deepseek-v4.1-flash` | OpenCode 控制台（需 Go 订阅/额度） |
| DeepSeek 官方 | `https://api.deepseek.com/v1` | `deepseek-flash` | [platform.deepseek.com](https://platform.deepseek.com) |

选好服务商后只需粘贴 `sk-…`；端点与默认模型会自动填好，也可以手动改成自建代理。

> DeepSeek 官方默认开启 thinking 模式，推理阶段只产出 `reasoning_content`，正文要等推理结束才开始流式输出，看起来像卡住了。Polly 默认发送 `thinking: {"type": "disabled"}`，首字延迟可降到 1 秒级；需要更高质量可在设置里打开「思考模式」。

### 使用流程

1. 在任意 App 里选中一段英文，按 `⌘C` / `Ctrl+C` 复制。
2. 按 **⌃⌥V**（Windows / Linux 为 **Ctrl+Alt+V**）。Polly 会跳到前台，读取剪贴板并开始流式分析。
3. 分析完成后自动朗读推荐的那句英文；也可以点右上角「🔊」重听、「⏹」打断。
4. 移动端：打开 Polly，粘贴英文后点「分析剪贴板 / 分析」。

> 只读剪贴板、不模拟按键，因此不需要辅助功能/自动化权限。

## 配置

配置文件是 JSON，权限 0600，**设置页底部会显示当前机器上的真实路径**：

| 平台 | 路径 |
| --- | --- |
| macOS | `~/Library/Application Support/com.focalhot.polly/config.json` |
| Windows | `%APPDATA%\focalhot\Polly\config.json` |
| Linux | `$XDG_DATA_HOME/polly/config.json`（默认 `~/.local/share/polly/`） |
| Android / iOS | 应用私有目录 |

> macOS 构建关闭了 App Sandbox（见 `macos/Runner/*.entitlements`）：否则配置会被关进
> `~/Library/Containers/…`，也无法读取旧版遗留在 `~/Library/Application Support/polly/` 的配置。
> 如果要上架 Mac App Store，需要重新开启沙盒，并改成用文件选择器导入旧配置。

```json
{
  "llm": {
    "provider": "opencode-go",
    "base_url": "https://opencode.ai/inference/go/openai/v1",
    "model": "deepseek-v4.1-flash",
    "api_key": "sk-...",
    "temperature": 0.3,
    "max_tokens": 2048,
    "thinking": false,
    "connect_timeout_secs": 20
  },
  "tts": {
    "backend": "system",
    "auto_speak": true,
    "voice": "Samantha",
    "rate": 175
  },
  "ui": { "always_on_top": false, "font_scale": 1.0 }
}
```

如果检测到旧版遗留的 `config.toml`（`~/Library/Application Support/polly/`、`~/.config/polly/`、
`%APPDATA%\polly\`），首次启动会自动迁移并改写成上面的 JSON，旧文件保持不动。

密钥也可以不落盘，通过编译期变量注入（优先级高于配置文件）：

```bash
fvm flutter run -d macos \
  --dart-define=POLLY_API_KEY=sk-... \
  --dart-define=POLLY_BASE_URL=https://api.deepseek.com/v1 \
  --dart-define=POLLY_MODEL=deepseek-flash
```

`--dart-define=POLLY_AUTORUN=true` 启动后立刻分析一次剪贴板内容。

### 朗读

- Android / iOS / macOS / Windows 使用 [`flutter_tts`](https://pub.dev/packages/flutter_tts) 调系统离线语音。
- Linux 上 `flutter_tts` 没有实现，Polly 会依次尝试 `spd-say`（speech-dispatcher）和 `espeak-ng` / `espeak`。
  没装任何引擎时只提示错误，不影响分析。
- 音色列表来自系统；Linux 下音色填 espeak 的名字（如 `en-us`）。

### 开机自启动

**设置 → 启动 → 登录时自动启动 Polly**：

- macOS：`SMAppService.mainApp`（需要 macOS 13+，并且要运行打包后的 `.app`，`flutter run` 调试产物注册会失败）；
- Windows：写入 `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`；
- Linux：写入 `~/.config/autostart/Polly.desktop`。

移动端不提供该开关。

## 构建

```bash
fvm flutter build macos      # build/macos/Build/Products/Release/Polly.app
fvm flutter build windows    # build/windows/x64/runner/Release/
fvm flutter build linux      # build/linux/x64/release/bundle/
fvm flutter build apk        # Android
fvm flutter build ios        # 需要 Xcode + 开发者证书
```

> iOS 最低版本统一为 **15.0**（`ios/Podfile` 的 `platform :ios`、所有 Pod 的
> `IPHONEOS_DEPLOYMENT_TARGET` 以及 Xcode 工程配置保持一致）。较新的 Xcode 已不支持更低的部署目标，
> 调高版本时这三个地方要一起改。

Linux 需要先装好构建依赖，全局快捷键还依赖 keybinder：

```bash
sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev libkeybinder-3.0-dev
# 朗读：speech-dispatcher（spd-say）或 espeak-ng
```

> 如果 `pod install` 卡在 `cdn.cocoapods.org`（国内网络常见），可以临时在 `macos/Podfile` 顶部加一行
> `source 'https://mirrors.tuna.tsinghua.edu.cn/git/CocoaPods/Specs.git'`，装完后按需移除。

应用图标由 `flutter_launcher_icons` 从 `assets/icon.png` 生成（Android / iOS / macOS / Windows）；
换图标后重新执行：

```bash
fvm dart run flutter_launcher_icons
```

## 质量与 CI

lint 使用社区常用的严格规则集 [very_good_analysis](https://pub.dev/packages/very_good_analysis)：

```bash
fvm flutter analyze    # 静态检查（0 issue 为通过）
```

单元 / Widget 测试与覆盖率阈值：

```bash
fvm flutter test --coverage          # 生成 coverage/lcov.info
fvm dart run tool/check_coverage.dart # 默认阈值 75%，低于则退出码 1
```

跨平台冒烟测试（需要设备或桌面环境）：

```bash
fvm flutter test integration_test -d macos      # 或 windows / linux / <设备 id>
```

覆盖范围：配置默认值与迁移、提示词、SPEAK 抽取、朗读文本清洗、Markdown 解析与渲染、SSE 解析与取消、
控制器状态机、设置页交互、首页分析流程、语音与开机自启服务。

CI（`.github/workflows/ci.yml`）用 `subosito/flutter-action` 从 `.fvm/fvm_config.json` 读取版本，
并行跑 format / analyze / test + 覆盖率阈值，再构建 macOS / Windows / Linux / Android / iOS，
最后在 Android 模拟器上跑 integration_test。依赖与 Actions 由 Dependabot 每周更新。

提交前钩子（可选，需要本机安装 [lefthook](https://github.com/evilmartians/lefthook)）：

```bash
brew install lefthook   # 或 go install github.com/evilmartians/lefthook@latest
lefthook install        # 写入 .git/hooks
```

之后 `git commit` 会自动执行 `dart format` 校验、`flutter analyze` 和 `flutter test`。

启动图由 [flutter_native_splash](https://pub.dev/packages/flutter_native_splash) 生成，改完 `pubspec.yaml` 里的
`flutter_native_splash` 配置后执行：

```bash
fvm dart run flutter_native_splash:create
```

## 设计要点

**提示词**：`lib/core/prompt.dart` 完整保留用户给定的分析要求，并追加一条机器可读约定：

```
SPEAK: <best English sentence>
```

模型在回答末尾输出这一行，`extractSpeakText` 优先取它；取不到时依次回退到「修改后版本」小节、
答案中最长的纯英文行。渲染时会隐藏这一行（程序元数据），只用于朗读。

**流式**：`http` 的 `StreamedResponse` + `LineSplitter` 逐行解析 SSE，每到一段 delta 就刷新界面；
新的分析会先取消上一路请求（关闭底层 socket），并用请求代次丢弃过期回调。

**Markdown**：`lib/core/markdown.dart` 是自带的极简解析器（标题/列表/引用/代码块/粗斜体/分隔线），
不引入额外渲染依赖，只做 LLM 回答需要的部分。

**中文字体**：Flutter 会走系统字体回退（macOS/iOS 苹方、Windows 微软雅黑、Android Roboto + Noto），
Linux 桌面请确保系统装有 Noto Sans CJK，无需额外打包字体。

**权限**：不读取屏幕、不模拟键盘，只读剪贴板，所以除了 macOS 的沙盒网络权限外不需要额外授权。

## 已知限制

- 移动端没有全局快捷键，也没有分享扩展 / 自定义键盘；需要先到 App 里粘贴。
- Linux 的全局快捷键依赖 `keybinder-3.0`，Wayland 下部分合成器不支持。
- Linux 朗读依赖系统安装的 speech-dispatcher 或 espeak。
- macOS 13 以下无法使用 SMAppService，开机自启动开关会报错。
- 模型名需与端点实际支持的名称一致；改模型只需改设置。

## 许可证

本项目采用 [PolyForm Noncommercial License 1.0.0](LICENSE)。

- **非商业用途免费**：个人学习、研究、试验、爱好项目，以及慈善、教育、公共研究、公共安全与卫生、环保、政府机构等非商业场景，可自由使用、修改和分发。
- **商业用途需授权**：在公司产品或服务中集成、内部商业运营、对外提供收费服务等任何商业用途，均须事先取得书面授权。授权洽谈请联系 <focalhot@foxmail.com>。
- 分发软件或其修改版本时，须附带本许可证或上述许可证链接，并保留 `Required Notice` 版权声明。

除非你明确另有说明，任何有意提交并被纳入本项目的贡献，都按上述许可证授权。
