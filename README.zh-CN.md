# VoxelASM

**用纯 x86-64 汇编（NASM）从零重写的 Minecraft 1.7.10 风格体素沙盒。**

Windows x64 · 无 CRT · 无游戏引擎 · 一个约 176 KB 的单文件 exe。

**v0.1.0** — 首个公开预览（2026-12-15） · [更新日志](CHANGELOG.md)

[English README](README.md)

![世界与山丘](docs/screenshots/01-world-hills.png)

## 为什么做这个

最近社区里好像人人都在用 Rust 重写 Minecraft。作者觉得 Rust 还不够酷，于是顺理成章的
下一步就是拿**汇编**重写一遍——不要 CRT、不要引擎、不要第三方库，只有 NASM 和 Windows
API。结果进度比想象中慢得多，不过现在已经能玩了：地形、挖掘与搭建、合成、生物、天气、
昼夜、存档和联机，全都跑在裸 x86-64 汇编上。

顺便说一句，Rust 重写很好。这个项目只是图一乐。

## 里面有什么

- 约 **2 万行 x86-64 汇编**（其中 1,124 行是自动生成的 Win32 / OpenGL / winsock 导入表）。
- 没有 C/C++ 运行时，也没有第三方库：Win32、OpenGL 1.1、winsock 全部在启动时用
  `LoadLibraryA` + `GetProcAddress` 解析，可执行文件只链接 `kernel32`。
- 世界 **80 × 64 × 80**，按 16×16 区块分块网格化；窗口 1280×720，可缩放。
- `build\voxelasm.exe` 约 **176 KB**；资源、日志、存档全部使用相对路径，克隆到任何目录
  都能构建和运行。
- 画面里的一切——地形网格、天空、云、雨雪、粒子、生物、HUD、字体、音效——都由汇编
  代码直接生成或绘制。

## 已实现

### 渲染

- 16×16 区块分块、面剔除网格；天光/阴影面光照；雾；透明水与玻璃；方块描边。
- 天空：昼夜渐变、方块太阳、方块月亮、星空；水平云层随时间漂移，雨天/雪天自动变灰变厚。
- 天气：雨丝、落地水花、雷暴与闪电；飘雪、落地雪粒；阴天调光与边缘淡入淡出。
- 粒子：方块挖碎的 10 颗碎屑、生物受击/死亡的碎屑，带重力、缩小和方块配色。
- HUD：快捷栏、血条、物品栏、合成面板、护甲图标、聊天卷屏、浮字提示、F3 调试叠加层。
- 点阵字体和全部文字由代码生成，不依赖系统字体。

### 世界与玩法

- 程序化地形：山丘、池塘、沙滩、橡树；15 种方块（草、土、石、沙、原木、树叶、水、玻璃、
  木板、圆石、工作台、石砖、砂岩、苔石、錾制砂岩）。
- 挖掘与放置：工具硬度与耐久、可挖/不可挖判定、掉落物与拾取。
- 背包/快捷栏 6 格；12 条合成配方（工作台门控、两行配方界面、`CRAFTED <名称>` 反馈）。
- 食物与生命：苹果/猪排回血、自然回血、摔落伤害、死亡与重生。
- 生物：猪、牛、僵尸。游荡、追击、咬人、白天燃烧、受击击退、死亡掉落、受击后逃跑；
  入夜刷怪。
- 存档：二进制存档 + 原子写（临时文件→重命名）+ `.bak` 备份 + 旧格式（MCASM3–8）迁移；
  单人、playtest、服务端三套存档互不干扰。

### 联机

- TCP（默认端口 27777）：`server` / `connect`，世界与方块同步，断线每 2 秒重试。

### 聊天与命令

- `T` 打开聊天，同时是调试口：`/help`、`/give`、`/tp`、`/time`、`/craft`。
- 所有命令严格解析整个参数：缺参、非数字、尾随垃圾、多余参数都会被拒绝且不产生副作用。

### 可复现的验证

- `selftest playtest`：120 帧确定性回放 + 100+ 项断言，覆盖网格/面数、挖放、背包、合成、
  护甲、生物 AI、存档往返、命令、天气、昼夜等。
- `grab` 拍照模式：锁定时间与机位，把真实一帧写成 RGBA，用于像素级截图验收（本 README
  的截图都由它生成）。
- 每次构建自动跑 50 项静态表尺寸检查（`tools/check_tables.py`），以及仓库文本编码守卫。

## 截图

全部截图来自真实运行帧（`grab` 拍照模式），不是概念图。

| | |
|---|---|
| ![正午太阳与云](docs/screenshots/02-day-sun-clouds.png) | ![夜晚星空与月亮](docs/screenshots/03-night-stars-moon.png) |
| ![雨天](docs/screenshots/04-rain.png) | ![雪天](docs/screenshots/05-snow.png) |
| ![雨天抬头看云](docs/screenshots/06-overcast-clouds-rain.png) | ![雪天抬头看云](docs/screenshots/07-overcast-clouds-snow.png) |
| ![挖碎方块](docs/screenshots/09-block-break-particles.png) | ![打牛](docs/screenshots/10-hit-cow.png) |
| ![牛受击逃跑](docs/screenshots/11-cow-flees.png) | ![合成](docs/screenshots/14-crafting.png) |
| ![穿甲与聊天](docs/screenshots/12-armor-chat.png) | ![吃苹果](docs/screenshots/13-eat-apple.png) |
| ![池塘](docs/screenshots/08-pond-water.png) | ![聊天命令](docs/screenshots/15-craft-command.png) |

没有 Minecraft 贴图时，程序化图集会接管画面：

![程序化图集回退](docs/screenshots/16-procedural-atlas.png)

更多截图（配方清单、程序化图集回退等）在 [`docs/screenshots/`](docs/screenshots/)。

## 构建

需要：

- Windows 10/11 x64
- PowerShell 5.1+
- Python 3（在 `PATH` 里）
- MinGW-w64（提供 `ld.exe`）
- NASM 2.16（仓库已内置 `tools/nasm-2.16.03/nasm.exe`，无需另装）

```powershell
# MinGW-w64 的根目录 = 包含 bin\ld.exe 的那一层；也可以直接把 ld.exe 放进 PATH
$env:VOXELASM_MINGW = 'C:\mingw64'
.\build.ps1
```

产物：`build\voxelasm.exe`。

`build.ps1` 会依次做：文本编码检查 → 烘焙纹理图集 → 生成物品图标 → 合成音效（缺失时）→
生成导入表 → 50 项表尺寸检查 → NASM 汇编 `src/*.asm` → `ld -lkernel32` 链接。

**没有 Minecraft 资源也能构建和运行**：缺少 1.7.10 贴图时自动使用程序化图集（见文末截图）。
如果你拥有 Minecraft 1.7.10 客户端，可以解包它自带的方块贴图，让画面变成熟悉的样子：

```powershell
python tools\unpack_blocks.py      # 从 assets\client-1.7.10.jar 解出 11 张方块贴图
.\build.ps1                        # 重新烘焙图集
```

> 从仓库根目录运行 exe：程序用相对路径读取 `assets\`、写 `logs\`。

## 运行与操作

```powershell
.\build\voxelasm.exe
```

| 输入 | 作用 |
|---|---|
| `W A S D` | 移动 |
| 空格 | 跳跃 |
| 鼠标 | 视角 |
| 左键 | 挖掘 |
| 右键 | 放置方块 |
| `1`–`6` | 选择快捷栏 |
| `E` | 物品栏 / 合成面板 |
| `T` | 聊天与命令 |
| `ESC` | 菜单（保存/继续/退出） |
| `M` | 静音 |
| `F3` | 调试叠加层 |

## 聊天命令

| 命令 | 作用 |
|---|---|
| `/help` | 打印用法 |
| `/give <block 1..15> <count>` | 向背包放入方块（1–15；数量 1–384） |
| `/tp <x> <y> <z>` | 传送到格子中心（越界自动夹回地图内） |
| `/time <0..100>` | 设置昼夜进度（纯数字，越小越接近夜晚） |
| `/craft <n 或 名称>` | 按编号 0–11 或产物名合成；不带参数打印配方清单 |

## 自检与拍照

```powershell
.\build\voxelasm.exe selftest                # 120 帧渲染 + 回读像素
.\build\voxelasm.exe selftest playtest       # 叠加脚本化玩法/命令/存档断言（主要验收入口）
.\build\voxelasm.exe grab                    # 跑 120 帧后把真实一帧写到 logs\grab.rgba
.\build\voxelasm.exe grab stock sun          # 正午太阳 + 云
.\build\voxelasm.exe grab stock clouds rain  # 雨天抬头看云
.\build\voxelasm.exe grab stock break        # 挖碎一块草方块（碎屑在空中）
.\build\voxelasm.exe grab stock flee         # 牛受击后逃跑
```

`grab` 的 RGBA 转 PNG：

```powershell
powershell -File tools\rgba2png.ps1 -In logs\grab.rgba -Out docs\shot.png -Width 1264 -Height 681
```

## 项目结构

```
src/
  main.asm        主循环、窗口/输入/GL 调度、HUD 与文字、聊天命令、拍照与 selftest 探针
  world.asm       方块表、世界数组、区块网格化、射线/放置、地形生成、存档格式
  player.asm      玩家移动/碰撞/视角、生命、背包
  entity.asm      生物 AI 与绘制、掉落物、伤害与存档段
  sky.asm         天空渐变、太阳/月亮/星空、云
  rain.asm        雨、雷暴、闪电
  snow.asm        雪
  particles.asm   方块/生物碎屑粒子池
  net.asm         TCP 联机
  imports.asm     自动生成的 Win32/OpenGL/winsock 导入表
tools/            构建、图集、音效、字体验证、截图转换等脚本（NASM 也在此）
assets/           运行时资源目录（Minecraft 原始资源不随仓库分发）
docs/             截图与架构说明
build.ps1         一键构建
```

更细的模块职责、渲染管线与数据格式见 [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md)。

## 资源与法律

- 本仓库**不包含** Minecraft / Mojang 的任何资源文件（客户端 jar、贴图、音效、字体都没有）。
- 截图中出现的方块贴图来自截图者自备的 Minecraft 1.7.10 客户端，仅用于展示效果；
  仓库里没有这些图片。没有贴图时游戏使用程序化图集，照样完整运行。
- 音效由脚本程序化合成，字体为代码生成的字母表。
- 这是一个非官方粉丝项目，与 Mojang Studios / Microsoft 无关；
  Minecraft 是 Mojang Studios 的商标。
- 代码以 [MIT 许可](LICENSE) 开源。

## 致谢

- [NASM](https://www.nasm.us/)（BSD 许可）—— 汇编器
- MinGW-w64 —— `ld` 链接器
- Minecraft 1.7.10 —— 本项目复刻的目标与灵感来源
