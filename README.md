# OrbPet

一个轻量、丝滑、跨平台的原生悬浮桌宠框架，同时支持 **macOS（Swift / AppKit）**、**Windows 10/11（原生 Win32 / Go，零运行时依赖绿色版）** 与 **Android 8.0+（Kotlin 原生悬浮窗）**。

- **原生零依赖，开箱即用**：
  - **macOS**：单文件 `Pet.swift` 原生编译为 `.app`，8-bit sRGB `layer.contents` 直出管线，60Hz 丝滑物理运动与分级重绘。
  - **Windows 10/11**：纯 Go 标准库（`CGO_ENABLED=0`，零第三方依赖）直接调用原生 Win32 `UpdateLayeredWindow` / 系统托盘 / WinMM API，解压即双击 `OrbPet.exe` 运行，无需安装 Python / Electron / .NET 运行时。
  - **Android 8.0+**：纯 Kotlin 原生 `WindowManager` 悬浮窗 + `BitmapRegionDecoder` 分格解码 + 前台保活服务，直接安装 `OrbPet-android.apk` 即可在桌面与任意 App 上方自由漫游。
- **内置两款 100% 原创高清皮肤**：
  - `starlight_orb`（星核球）：珠光陶瓷科幻球体 + 双层 3D 全息光环 + 动态表情护目镜（6 方向行 × 24 帧 × 256px）
  - `aurora_prism`（极光晶核）：紫晶-青金多面悬浮晶核 + 环绕星光与晶翼（6 方向行 × 24 帧 × 256px）
- **三端通用的开放皮肤包体系 & 热重载**：一套皮肤包在 macOS、Windows 与 Android 上完全通用；桌面端放入皮肤文件夹点「重新加载皮肤」，Android 端直接选择 `.zip` 一键导入（自动处理多余外层嵌套目录），原生支持单皮肤（`skin.json`）、多皮肤合集包（`pack.json`）、单行 GIF 镜像皮肤、自定义台词与自定义音效。
- **贴心桌面陪伴与健康提醒**：自由漫游 / 跟随鼠标 / 拖拽投掷、14+ 种自主动作、零权限输入节奏感知（专注打字避让、离开打盹、深夜关怀）、喝水与起身定时打卡提醒（支持「已完成 / 稍后 10 分钟 / 今日跳过」）、5 种实时主题配色滤镜。

---

## 快速安装与运行

### 方式一：直接使用打包好的发行版

- **macOS**：解压 `OrbPet-macos.zip`，将 `OrbPet.app` 拖入「应用程序」或直接双击运行。
- **Windows 10/11**：解压 `OrbPet-windows-amd64.zip`（确保 `OrbPet.exe` 与同级 `assets/` 目录在一起），双击 `OrbPet.exe` 即可运行。
- **Android 8.0+**：下载 `OrbPet-android.apk` 直接安装。打开 App 后按提示授予 **「显示在其他应用上层」**（悬浮窗）权限，打开顶部开关即可召唤桌宠。
  - 交互手势：**点按**打招呼涨羁绊、**双击**暂停/继续、**拖拽**投掷弹跳、**长按**返回控制面板、**摇一摇**触发跳跃欢呼。
  - 手机端支持点击 **「导入皮肤包 (.zip)」** 直接选择桌面版皮肤压缩包一键导入（自动去除多层嵌套目录），无需手动解压拷贝。

启动后桌宠会悬浮在桌面右下角，并在 **macOS 菜单栏** 或 **Windows 系统托盘** 显示图标。**右键点击桌宠** 或 **右键托盘/菜单栏图标** 即可打开完整菜单（切换外观、主题配色、体型大小、漫游模式、健康提醒与皮肤管理）。

---

## 皮肤包使用指南（普通用户 3 步上手）

如果你已经下载或收到了别人分享的 OrbPet 皮肤包（`.zip` 压缩包或文件夹），只需 **3 步** 即可在 macOS 或 Windows 上使用：

### 第 1 步：解压皮肤包

先将皮肤压缩包解压。OrbPet 支持两种常见的皮肤包结构：

- **单皮肤文件夹**：文件夹里面直接包含 `skin.json` 和精灵图（如 `spritesheet.png`）。
- **多皮肤合集包**：文件夹里面直接包含 `pack.json` 和精灵图目录（如 `sprites/`）。

### 第 2 步：放入 OrbPet 皮肤目录

**最省事的方法（推荐）**：直接右键桌宠（或菜单栏/托盘图标）→ 点击 **「外观与皮肤 → 打开皮肤文件夹…」**，系统会自动为你打开正确的皮肤目录。

也可以手动前往对应平台的皮肤目录：

| 平台 | 默认皮肤目录路径 |
| :--- | :--- |
| **macOS** | `~/Library/Application Support/OrbPet/Skins/` |
| **Windows** | `%APPDATA%\OrbPet\Skins\`（可在资源管理器地址栏直接粘贴回车） |
| **环境变量覆盖** | 设置 `ORBPET_SKINS_DIR` 可指定任意自定义目录 |

> ⚠️ **最常见踩坑提醒：千万不要多套一层外层解压目录！**
> 很多解压工具（如 Windows「全部解压缩」或 macOS 归档工具）会额外套一层同名文件夹，导致 OrbPet 扫不到 `skin.json` 或 `pack.json`。请务必确认目录层级如下：

```text
✅ 正确结构（Skins 下一层文件夹里直接能看到 skin.json 或 pack.json）：
Skins/
├── my_pet/
│   ├── skin.json
│   ├── spritesheet.png
│   └── sounds/              # 可选
└── my_theme_pack/
    ├── pack.json
    ├── sprites/
    │   ├── orb_alpha.png
    │   └── orb_beta.png
    └── sounds/              # 可选

❌ 错误结构（多套了一层外层文件夹，OrbPet 不会扫描到）：
Skins/
├── my_pet/
│   └── my_pet/              # <-- 多套了一层！请把内层 my_pet 移到 Skins/ 下
│       ├── skin.json
│       └── spritesheet.png
└── my_theme_pack-main/
    └── my_theme_pack/       # <-- 多套了一层！请把内层 my_theme_pack 移到 Skins/ 下
        └── pack.json
```

### 第 3 步：点击「重新加载皮肤」立即生效

放好文件夹后，无需重启程序：

1. 右键桌宠（或点击菜单栏/系统托盘图标）
2. 点击 **「外观与皮肤 → 重新加载皮肤」**
3. 进入 **「外观与皮肤 → 自定义皮肤」** 选择刚导入的皮肤（合集包会自动按分组折叠为子菜单）

切换后会自动生效，并同步加载该皮肤附带的**自定义台词、自定义提醒文案与 `sounds/` 音效**。若之后删除了当前使用的外部皮肤，再次重载时会自动安全回退到内置「星核球」。

---

## 自己制作皮肤包（`tools/pack_skin.py`）

内置通用打包工具 `tools/pack_skin.py` 可将任意动态 `.gif` / `.apng` / `.webp` 或 PNG 帧序列文件夹一键打包为标准 OrbPet 皮肤包（保留透明通道、等比缩放居中对齐、自动生成 `skin.json`），支持 **macOS 与 Windows** 一键 `--install` 自动安装到本机皮肤目录。

### 1. 安装依赖（仅制作皮肤时需要）

```bash
pip install pillow
```

### 2. 从 GIF 动图一键打包并安装

**macOS / Linux：**

```bash
python3 tools/pack_skin.py \
  --input ./my_pet.gif \
  --id my_pet \
  --name "小团子" \
  --cell-size 256 \
  --max-frames 24 \
  --fps 12 \
  --scale 0.9 \
  --install
```

**Windows（PowerShell）：**

```powershell
python tools\pack_skin.py `
  --input .\my_pet.gif `
  --id my_pet `
  --name "小团子" `
  --cell-size 256 `
  --max-frames 24 `
  --fps 12 `
  --scale 0.9 `
  --install
```

### 3. 从 PNG 帧序列打包并嵌入自定义台词与分组

```bash
python3 tools/pack_skin.py \
  --input ./frames_png_dir \
  --id pixel_bot \
  --name "像素小机器人" \
  --group "像素系列" \
  --dialogue-json ./dialogue.json \
  --fps 10 \
  --output ./out/pixel_bot
```

打包并安装完成后，在 OrbPet 菜单点击 **「外观与皮肤 → 重新加载皮肤」** 即可切换体验。

---

## 皮肤包详细规范（`skin.json` / `pack.json` / `dialogue` / `sounds/`）

### 单皮肤 `skin.json` Schema

```json
{
  "id": "my_custom_pet",
  "name": "我的自定义桌宠",
  "image": "spritesheet.png",
  "cellSize": 256,
  "cols": 12,
  "rows": 1,
  "rowNames": ["idle"],
  "scaleFactor": 0.9,
  "fps": 12
}
```

| 字段 | 类型 | 必需 | 说明 |
| :--- | :--- | :--- | :--- |
| `id` | `string` | 否 | 唯一标识符，缺省时使用目录名 |
| `name` | `string` | 否 | 菜单展示名称，缺省时使用 `id` |
| `image` | `string` | 否 | 精灵表文件名，默认 `"spritesheet.png"` |
| `cellSize` | `int` | 否 | 单个正方形帧格像素边长（如 `256`），缺省时按图像高度与 `rows` 推算 |
| `cols` | `int` | 否 | 每行帧数（支持 `1..60+` 任意帧数），缺省时按图像宽度除以 `cellSize` 推算 |
| `rows` | `int` | 否 | 行数，默认 `1`。<br>• `rows = 1`：单行循环动画，左右移动时自动水平镜像翻转<br>• `rows = 2`：第 0 行待机、第 1 行移动（自动镜像）<br>• `rows = 6`：完整 6 向动画（`down`, `rightdown`, `rightup`, `downWalk`, `rightdownWalk`, `rightupWalk`） |
| `rowNames` | `string[]` | 否 | 各行名称描述 |
| `scaleFactor` | `number` | 否 | 相对显示缩放系数（默认 `1.0`），用于统一不同皮肤的视觉体型 |
| `fps` | `number` | 否 | 动画播放帧率（默认内置 24fps；GIF 皮肤推荐 `8~16`） |
| `group` | `string` | 否 | 可选菜单分组名称（相同 `group` 的独立皮肤会自动归入同一子菜单） |
| `stripGroundShadow` | `boolean` | 否 | 是否移除底部独立阴影连通块（默认 `false`） |
| `dialogue` | `object` | 否 | 可选自定义气泡台词与提醒文案，详见下方 `dialogue` 规范 |

### 自定义台词与提醒文案（`dialogue` Schema）

可在单皮肤 `skin.json` 或多皮肤合集 `pack.json`（包级与皮肤级均可，皮肤级覆盖包级）中声明 `dialogue` 对象。所有 20 个字段均为可选，解析优先级：**当前皮肤非空字段 → 合集包级非空字段 → OrbPet 内置默认文案**。

```json
{
  "roam": ["巡航模式启动，今天也要元气满满~"],
  "roamTier0": ["基础漫游台词（优先级高于 roam）"],
  "roamTier1": ["熟悉后的漫游台词"],
  "roamTier2": ["更亲近的漫游台词"],
  "roamTier3": ["深度陪伴漫游台词"],
  "click": ["嗨！轻轻点我一下干嘛呀~"],
  "clickWarm": ["最喜欢你来打招呼啦 ✨"],
  "typing": ["专心敲代码吧，我在角落安静陪你~"],
  "typingWarm": ["敲字节奏好稳，继续加油！"],
  "rest": ["离开一下休息了吗？我也打个盹 💤"],
  "welcomeBack": ["欢迎回来，继续出发吧 ✨"],
  "lateNight": ["夜深了，记得早点休息哦 🌙"],
  "lateNightTier01": ["深夜关怀基础版（优先级高于 lateNight）"],
  "lateNightTier2": ["深夜关怀进阶版"],
  "lateNightTier3": ["深夜关怀深度陪伴版"],
  "followOn": "跟随模式已开启，紧紧跟着你的鼠标！",
  "waterTitle": "💧 补水时间到",
  "waterBody": "喝口温水润润喉，保持好状态~",
  "standupTitle": "🧍 起来活动一下",
  "standupBody": "站起来舒展肩颈，放松两分钟吧！"
}
```

### 多皮肤合集包（`pack.json`）

如需一次性分发多款皮肤、共享精灵图目录/音效/台词并按分组展示在菜单中，可在 `Skins/` 下的子目录中放置 `pack.json`（若同时存在 `pack.json` 与 `skin.json`，优先按 `pack.json` 加载）：

```json
{
  "packName": "星际主题合集",
  "cellSize": 256,
  "cols": 12,
  "rows": 1,
  "fps": 12,
  "spritesDir": "sprites",
  "soundsDir": "sounds",
  "stripGroundShadow": false,
  "dialogue": {
    "waterTitle": "💧 舰桥补水提醒",
    "standupTitle": "🧍 舱内舒展提醒"
  },
  "groups": [
    { "id": "classic", "title": "经典系列" },
    { "id": "neon", "title": "霓虹系列" }
  ],
  "skins": [
    {
      "id": "orb_alpha",
      "name": "阿尔法核心",
      "group": "classic",
      "scaleFactor": 0.95
    },
    {
      "id": "orb_beta",
      "name": "霓虹脉冲",
      "group": "neon",
      "image": "orb_beta.png",
      "dialogue": {
        "roam": ["霓虹脉冲已就绪 ✨"],
        "click": ["脉冲回应：收到！"]
      }
    }
  ]
}
```

- **共享默认值**：`cellSize`、`cols`、`rows`、`rowNames`、`fps`、`stripGroundShadow`、`dialogue` 均可在皮肤项中按需覆盖；`image` 缺省为 `spritesDir/<id>.png`。
- **音效覆盖（`sounds/`）**：单皮肤可在自身 `sounds/` 下、合集包可在 `soundsDir`（默认 `sounds/`）下放置任意以下名称的音频文件覆盖默认音效（推荐 `.wav` 获得双端最低延迟，也支持 `.mp3` / `.m4a` / `.aiff`）：
  `greet`、`switch`、`water`、`standup`、`cheer`、`reward`、`sleep`。
- **菜单分组规则**：独立未分组皮肤直接列在「自定义皮肤」下；合集包显示为 `packName (数量)` 子菜单；若合集包含多个非空分组，按 `groups` 顺序嵌套 `groupTitle (数量)` 子菜单（未分组皮肤置于底部）；仅 1 个分组或无分组时直接平铺在合集子菜单内。

---

## 常见问题（FAQ）

- **Q：放进皮肤目录后，菜单里看不到新皮肤？**
  1. 确认已点击 **「外观与皮肤 → 重新加载皮肤」**。
  2. 检查是否多套了一层目录——`Skins/<皮肤名>/` 下必须直接包含 `skin.json` 或 `pack.json`。
  3. 检查 `skin.json` / `pack.json` 中的 `image` 路径与实际 PNG 文件名是否一致（区分大小写）。
- **Q：同一份皮肤包能在 macOS 和 Windows 之间直接复用吗？**
  可以。双端使用完全一致的 `skin.json`、`pack.json`、`dialogue` 与 `sounds/` 规范，直接把皮肤文件夹拷贝到另一台电脑的 `Skins/` 目录重载即可。
- **Q：为什么 Windows 下推荐优先使用 `.wav` 音效？**
  Windows 端 `.wav` 走原生 `PlaySoundW` 零延迟播放；`.mp3` / `.m4a` 走系统 MCI 接口同样可用，但 `.wav` 兼容性最稳、响应最快。

---

## 从源码构建与打包

### macOS 构建（Swift 6 / AppKit）

环境要求：macOS 13+，Xcode Command Line Tools（含 Swift 6 编译器）。

```bash
# （可选）重新生成内置高清精灵图与 reward.wav 音效（需 Python 3 + Pillow + NumPy）
python3 tools/generate_builtin_assets.py

# 编译 OrbPet.app
./build.sh

# 编译 OrbPet.app 并额外打包发行版 dist/OrbPet-macos.zip
./build.sh --zip

# 启动
open OrbPet.app
```

### Windows 构建与打包（纯 Go 标准库 / Win32）

Windows 端位于 `windows/` 目录，采用纯 Go 1.24 标准库（`CGO_ENABLED=0`，零外部 Go 模块依赖），**可在 macOS / Linux 直接一键交叉编译**，也可在 Windows 本机原生编译：

**方式 A：在 macOS / Linux 上交叉编译打包 Windows 便携版**

```bash
# 默认构建 amd64 -> dist/OrbPet-windows-amd64/OrbPet.exe + dist/OrbPet-windows-amd64.zip
./build-windows.sh

# 如需 ARM64 Windows 版本
./build-windows.sh --arch arm64
```

**方式 B：在 Windows PowerShell 上原生构建打包**

```powershell
# 默认构建 amd64 -> dist\OrbPet-windows-amd64\OrbPet.exe + dist\OrbPet-windows-amd64.zip
.\build-windows.ps1

# 如需 ARM64 版本
.\build-windows.ps1 -Arch arm64
```

打包产物 `dist/OrbPet-windows-amd64.zip` 内含 `OrbPet.exe`、`assets/`（内置精灵图与音效）、`README.md`、`LICENSE`，发给 Windows 用户解压即用。

### Android 构建与打包（Kotlin / Gradle）

环境要求：JDK 17、Android SDK（Platform 35 & Build-Tools 35.0.0）。

```bash
# 运行 JVM 单元测试并构建 APK -> dist/OrbPet-android.apk
./build-android.sh
```

> 如需使用正式签名，可通过环境变量传入 `ORBPET_KEYSTORE_PATH`、`ORBPET_KEYSTORE_PASSWORD`、`ORBPET_KEY_ALIAS`、`ORBPET_KEY_PASSWORD`；未配置时默认使用 debug 签名以便直接安装测试。

---

## 调试与自检选项

```bash
# macOS 完整自检（校验内置/外部皮肤、音效、单行镜像、行为与动画连续性）
./OrbPet.app/Contents/MacOS/OrbPet --selftest

# macOS 导出各皮肤渲染关键帧到指定目录（用于视觉验收）
./OrbPet.app/Contents/MacOS/OrbPet --dump-frame /tmp/orbpet_frames

# Go 核心单元测试（macOS / Linux / Windows 均可运行）
cd windows && CGO_ENABLED=0 go test -v ./...

# Windows 端无头自检（或在 macOS/Linux 上运行 go run ./cmd/orbpet --selftest）
.\dist\OrbPet-windows-amd64\OrbPet.exe --selftest
```

常用环境变量：`ORBPET_SKINS_DIR`、`ORBPET_CONFIG_DIR`（Windows/Go 端配置目录）、`ORBPET_ASSETS_DIR`、`ORBPET_HZ`、`ORBPET_STILL`、`ORBPET_SLEEP_AFTER`、`ORBPET_TEST_REMIND`、`ORBPET_DEBUG_TIER`、`ORBPET_TEST_CONTEXT`、`ORBPET_FORCE_INTENT`。

---

## 开源协议与商业授权

本项目基于 **GNU General Public License v3.0 (GPL-3.0)** 开源，详见 [LICENSE](./LICENSE)。

- 你可以自由使用、修改、学习及基于 GPL-3.0 协议分发本项目代码与内置原创资源。
- 如需在闭源商业产品、定制企业版或无法遵守 GPL-3.0 传染性条款的场景下使用 OrbPet，请联系作者获取单独的商业授权许可（Commercial License）。
