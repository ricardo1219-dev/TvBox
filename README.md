# TvBox for Apple Silicon macOS

将深度适配后的 **TvBoxOSC**（Python 爬虫版）封装为轻量级 macOS 桌面应用 **`TvBox.app`**。基于 Google Android CLI 的原生运行时 `droidsim`，无需启动重型 Android 模拟器或虚拟机，即可在 Apple Silicon（M1/M2/M3/M4）Mac 上以桌面窗口形式流畅运行 TVBox，完整保留 Android 端的 Python / JS / Jar 爬虫生态。

---

## 核心特性与 macOS 适配改动

本项目包含完整修改后的 [`TvBoxOSC/`](./TvBoxOSC) 源码，针对 Apple Silicon macOS + `droidsim` 无硬件视频解码器环境做了专项适配与修复：

1. **自动识别无硬解环境，平滑降级软解**
   - 在 `PlayerHelper` 中检测设备是否具备 `MediaCodec` 视频硬解能力；在 `droidsim` 环境下自动切换为 IJK 软解路径，避免硬解初始化黑屏或崩溃。
2. **4K 多核并行软解与渲染优化**（`IjkMediaPlayer.java`）
   - 解除原版硬编码的 `threads=2` 限制，开放至 **8 线程** 并启用 `thread_type=3`（帧级 + 片级双并行软解）。
   - 保留稳定的 `SDL_FCC_RV32` 渲染链路（规避 `fcc-_es2` 多线程抢占 `droidsim` 单实例 ANGLE EGL 上下文导致的窗口死锁），并将 `sws_flags` 设为 `fast_bilinear` 降低 4K YUV → RGBA 转换开销。
   - 扩容缓冲区至 64 MB、开启平滑跳帧并显式关闭 `skip_loop_filter` / `skip_idct` 画质降级，兼顾 4K 流畅度与原始清晰度。
3. **内置 / ASS 字幕修复与无崩溃热切换**
   - 修复 `tv.danmaku.ijk.media.player.IjkMediaPlayer` 中误杀包含 `{\fad` 淡入淡出标签的 ASS 字幕轨以及位图字幕类型强转异常的问题。
   - 修复 `PlayFragment` 切换内置字幕时未恢复 `SimpleSubtitleView` 可见性、以及 `pause + seekTo` 强拆本地代理连接引发崩溃的问题，改为直接热切换字幕轨。
4. **解决 macOS 下的 `SIGPIPE` 进程闪退**（`SigpipeGuard.java` + `libsigpipe_guard.so`）
   - 在 ART 虚拟机初始化完成后通过极简原生 JNI 库调用 `signal(SIGPIPE, SIG_IGN)`（覆盖 `libart.dylib` 的默认信号处理器），彻底避免切集、拖动进度条或本地 HTTP 代理断流触发信号 13 导致进程退出。
5. **拦截不兼容原生库崩溃**
   - 在 `App.java` / `JarLoader.java` 中规避部分第三方弹幕/爬虫 `.so` 库在 `droidsim` 下的兼容性崩溃。
6. **开箱即用的 macOS `.app` 封装**
   - 标准 `TvBox.app` 应用包，支持 Spotlight / 启动台 / Dock 启动、单实例防重开、自动提取应用图标、日志落盘至 `~/Library/Logs/TvBox.log`。
   - **防熄屏与防休眠**：启动器通过 macOS 内置 `caffeinate -d -i` 在应用运行期间自动阻止显示器熄屏和系统休眠，关闭窗口后自动释放。
   - **首次运行自动引导**：轻量分发版首次双击若未检测到本机 `android` CLI / `droidsim` 运行时，会自动弹窗并打开终端完成一次性官方运行时安装。
   - **本地离线便携打包**：支持 `--bundle-runtime` 参数将本机运行时打入 `.app`，方便个人离线备份或换机使用。

---

## 按键与鼠标操作指南

由于 TvBox 原生面向电视遥控器设计，在 macOS 桌面窗口中可以配合 **键盘 + 鼠标** 高效操作：

### 通用操作

| 按键 / 操作 | 功能 |
| --- | --- |
| `↑` `↓` `←` `→` | 移动焦点 / 浏览片单 |
| `Enter`（回车） | 确认 / 进入 |
| `Esc` / 鼠标右键 / 左上角 `← 返回` | 返回上一页 / 关闭弹窗（首页按 `Esc` 不再误退出应用，关闭窗口或 `⌘Q` 退出） |
| 鼠标左键点击 | 直接点击按钮、影片、选集或频道 |

### 点播播放界面

| 按键 / 操作 | 功能 |
| --- | --- |
| `Space`（空格） / `Enter` | 暂停 / 继续播放 |
| `F` | 切换全屏 / 退出全屏 |
| `M` / `↓` / 鼠标单击画面 | 呼出或收起底部播放控制栏（切换字幕、音轨、画面比例、倍速、播放器、选集等） |
| `←` / `→` | 快退 / 快进（长按持续拖动进度） |
| `↑`（方向键上） | 呼出快捷选集 / 切集操作 |
| 鼠标拖动画面 | 左右拖动调节进度；右侧上下拖动调节音量 |
| `Esc` / 鼠标右键 / 左上角 `← 返回` | 退出全屏 / 返回影片详情页 |

### 直播播放界面

| 按键 / 操作 | 功能 |
| --- | --- |
| `↑` / `↓` | 切换上一个 / 下一个频道 |
| `←` / `→` | 切换当前频道的上一条 / 下一条线路（切换不同清晰度/直播源） |
| `Enter`（短按）或鼠标左键点击画面 | 打开左侧频道分组与频道列表（列表中按 `→` 展开右侧 EPG 节目单） |
| **`M` 键 / 鼠标右键 / 右上角 `设置` / 长按 `Enter`** | **打开或关闭直播设置菜单**（线路选择、画面比例 16:9 / 4:3 / 填充 / 原始 / 裁剪、播放解码、超时换源、多源切换等） |
| 数字键 `0`–`9` | 输入频道号快速换台 |
| `Esc` / 左上角 `← 返回` | 关闭列表或菜单 / 返回首页 |

---

## 系统要求

- **芯片**：Apple Silicon（M1 / M2 / M3 / M4，arm64）；暂不支持 Intel Mac
- **系统**：macOS 13.0 及以上
- **运行时**（运行 `TvBox.app` 所需）：Google Android CLI + `droidsim` 运行时（首次打开轻量版 `TvBox.app` 会自动引导下载，约 650 MB）
- **构建环境**（仅从源码编译 APK 时需要）：JDK 11 + Android SDK

---

## 目录结构

```text
TvBox/
├── README.md
├── LICENSE                       # GNU AGPL-3.0
├── TvBoxOSC/                     # 适配 macOS (droidsim) 后的完整 TvBoxOSC 源码
├── macos/
│   ├── Info.plist.template       # TvBox.app 元数据模板
│   └── launcher.sh               # TvBox.app 启动器（支持离线运行时检测 & 首次自动引导安装）
└── scripts/
    ├── build-app.sh              # 一键编译 APK 并打包 TvBox.app / DMG
    └── make-icns.sh              # 自动从 PNG 生成 macOS AppIcon.icns
```

---

## 构建与打包指南

### 1. 默认构建（轻量 Release 模式，推荐用于开源分发）

会自动编译 `TvBoxOSC` 的 `pythonDebug` APK 并生成 `dist/TvBox.app`（不含 Google 闭源运行时，体积仅约数十 MB）：

```bash
JAVA_HOME=/path/to/jdk-11 ANDROID_HOME=$HOME/Library/Android/sdk \
  ./scripts/build-app.sh --dmg --install
```

常用参数：
- `--apk /path/to/TvBox.apk`：跳过 Gradle 编译，直接使用已有 APK 打包
- `--flavor python --build-type release`：指定 Gradle 变体与构建类型
- `--dmg`：额外生成 `dist/TvBox-<version>-arm64.dmg` 安装镜像
- `--install`：构建完成后自动复制到 `/Applications/TvBox.app`
- `--version 1.0.0`：自定义应用版本号

### 2. 本地离线便携模式（`--bundle-runtime`）

如果你本机已经安装过 Google Android CLI 并初始化过 `droidsim`（即 `~/.android/cli/packs/*/apksim` 存在），可以加上 `--bundle-runtime` 将运行时一并打入 `dist/TvBox.app`（约 700 MB），拷贝到其他 Apple Silicon Mac 上无需联网即可直接运行：

```bash
./scripts/build-app.sh --apk /path/to/TvBox.apk --bundle-runtime --dmg
```

> **注意**：`--bundle-runtime` 打包的 `droidsim` 运行时属于 Google 闭源组件，**仅限个人离线备份或自用换机**，请勿将其提交到 Git 仓库或公开发布到 GitHub Releases。

---

## 运行配置与日志排查

`TvBox.app` 支持通过环境变量覆盖默认启动行为：

| 环境变量 | 默认值 | 说明 |
| --- | --- | --- |
| `TVBOX_PROFILE` | `tv` | `droidsim` 设备配置（可选 `tv` / `tablet` / `phone`） |
| `TVBOX_SCALE` | `auto` | 窗口缩放比例（如 `auto`、`0.75`、`dp`） |
| `TVBOX_AUDIO` | `host` | 音频后端模式（`host` / `auto` / `null`） |
| `TVBOX_PREVENT_SLEEP` | `1` | 运行期间阻止 macOS 熄屏与休眠（设为 `0` 关闭） |
| `TVBOX_INSTANCE` | `tvbox`（若检测到旧 `apksim-com.github.tvbox.osc.jun` 则自动沿用） | 数据沙盒目录名（位于 `~/.apksim/run/<instance>`） |

- **运行日志**：`~/Library/Logs/TvBox.log`
- **应用数据目录**：`~/.apksim/run/`
- **首次打开若被 macOS Gatekeeper 拦截**（未签名/未公证）：右键点击 `TvBox.app` 选择“打开”，或在终端执行：
  ```bash
  xattr -cr /Applications/TvBox.app
  ```

---

## 致谢（Acknowledgments）

本项目的实现离不开以下优秀的开源项目与工具，谨向所有原作者与社区贡献者致以诚挚感谢：

- **[TVBox / TvBoxOSC](https://github.com/CatVodTVOfficial/TVBoxOSC)** 及开源社区维护者（包括 `q215613905` 等分支维护者）：提供了强大的开源 Android TV 播放框架与多源爬虫生态。
- **[apksim](https://github.com/aglose/apksim)**（[apksim.dev](https://apksim.dev/)）：提供了在 macOS 上免虚拟机直接运行 APK 的灵感、兼容性扫描工具与 `droidsim` 引擎桥接实践。
- **[Google Android CLI & droidsim](https://developer.android.com/)**：提供了在 Apple Silicon macOS 上原生运行 Android 应用的轻量级运行时能力。
- **[ijkplayer](https://github.com/bilibili/ijkplayer)** / **[FFmpeg](https://ffmpeg.org/)** / **[ExoPlayer (Media3)](https://github.com/androidx/media)** / **[QuickJS](https://bellard.org/quickjs/)** / **[Chaquopy](https://chaquo.com/chaquopy/)**：为视频解码、字幕渲染及 JS/Python 扩展提供了核心底层支持。

---

## 开源协议与免责声明

- 本项目源码基于 **GNU Affero General Public License v3.0 (AGPL-3.0)** 开源，详见 [LICENSE](./LICENSE)。
- 本仓库**不包含**任何第三方闭源二进制（如 Google Android CLI / `droidsim`），亦**不提供或内置**任何影视接口、订阅源或受版权保护的内容。
- 本项目仅供学习交流与技术研究使用，请遵守当地法律法规及相关软件的使用条款。
