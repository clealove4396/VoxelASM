<a href="README.md"><img src="https://img.shields.io/badge/English-1f6feb?style=for-the-badge" alt="English"></a> <a href="README.zh-CN.md"><img src="https://img.shields.io/badge/%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-e05d44?style=for-the-badge" alt="简体中文"></a>

# VoxelASM

**用纯 x86-64 汇编（NASM）从零重写的 Minecraft 1.7.10 风格体素沙盒。**

Windows x64 · 无 CRT · 无游戏引擎 · 一个约 357 KB 的单文件 exe。

**v0.1.1** — 功能更新（2026-12-18） · [更新日志](CHANGELOG.md)（英文）

![树梢上方的白天](docs/screenshots/01-sun-clouds-treetops.png)

## 为什么做这个

最近社区里好像人人都在用 Rust 重写 Minecraft。作者觉得 Rust 还不够酷，于是顺理成章地
下一步就是拿**汇编**重写一遍——不要 CRT、不要引擎、不要第三方库，只有 NASM 和 Windows
API。结果进度比想象中慢得多，不过现在已经能玩了：地形、挖掘与搭建、合成、生物、天气、
昼夜、存档和联机，全都跑在裸 x86-64 汇编上。

顺便说一句，Rust 重写很好。这个项目只是图一乐。

## 里面有什么

- 约 **4.2 万行 x86-64 汇编**（其中约 1,150 行是自动生成的 Win32 / OpenGL / winsock
  导入表）。
- 没有 C/C++ 运行时，也没有第三方库：Win32、OpenGL 1.1、winsock 全部在启动时用
  `LoadLibraryA` + `GetProcAddress` 解析，可执行文件只链接 `kernel32`。
- 世界 **80 × 64 × 80**，按 16×16 区块分块网格化；窗口 1280×720（客户区
  1264×681，也就是截图的尺寸）。
- `build\voxelasm.exe` 约 **357 KB**（365,925 字节）；资源、日志、存档全部使用相对
  路径，克隆到任何目录都能构建和运行。
- 画面里的一切——地形网格、天空、云、雨雪、粒子、生物、箭矢、HUD 和点阵字体——都由
  汇编代码直接生成或绘制；音效在构建时由 `tools/make_sfx.ps1` 程序化合成。

## 已实现

### 渲染

- 16×16 区块分块、面剔除网格；天光/阴影面光照；雾；透明水与玻璃；方块描边。
- 天空：昼夜渐变、方块太阳、方块月亮、星空；水平云层随时间漂移，雨天/雪天自动变灰变厚。
- 天气：雨丝、落地水花、雷暴与闪电；飘雪、落地雪粒；阴天调光与边缘淡入淡出。
- 粒子：方块挖碎的 10 颗碎屑、生物受击/死亡的碎屑、箭矢命中碎屑，带重力、缩小和方块配色。
- HUD：快捷栏、血条、物品栏与合成面板、护甲图标、聊天卷屏、浮字提示、F3 调试叠加层。

### 世界与玩法

- 程序化地形：山丘、池塘、沙滩、橡树；**16 种方块**（草、土、石、沙、原木、树叶、水、玻璃、
  木板、圆石、工作台、石砖、砂岩、苔石、錾制砂岩、羊毛）。
- 挖掘与放置：工具硬度与耐久、可挖/不可挖判定、掉落物与拾取。新掉落的物品约有
  40 tick 拾取延迟。
- 6 格快捷栏 + 4×4 物品栏面板；12 条合成配方排成 3×4 按钮（只有石镐需要附近有工作台）；
  皮革可右击修复皮甲。
- 食物与生命：苹果/猪排回血、自然回血、摔落伤害、死亡与重生；护甲提供额外血量。
- **8 种生物**：猪、牛、羊、僵尸、苦力怕、骷髅、蜘蛛、鸡。猪/牛/羊游荡、受击逃跑并掉落
  食物或羊毛；僵尸追击、咬人、白天燃烧；苦力怕靠近后点燃 1.5 秒引信并爆炸；骷髅射箭；
  蜘蛛扑跃近战；鸡是被动生物，也会在白天自然刷出。生物上限 16 只。
- **操作与物品栏增强**：Ctrl+W 疾跑（1.3×）、Shift 潜行（0.3×、按 Space 不干跳、防掉边）；
  数字键 1–6 直接选择快捷栏槽位；鼠标滚轮循环跳过空槽；中键把准星所指方块选入匹配槽位；
  Q 丢出选中物品 1 个，Shift+Q 丢出当前选中整组（掉落池满时只丢出能生成的个数）。
- 存档：二进制存档 + 原子写（临时文件→重命名）+ `.bak` 备份，加载器也兼容旧的
  MCASM3–7 布局；单人、playtest、服务端三套存档互不干扰。

### 联机（实验性）

- TCP 27777：`server` 等**一个**对端，`connect [ip]` 连接（默认 127.0.0.1，每 120 帧
  重试一次）。

  ```powershell
  .\build\voxelasm.exe server      # 一个窗口
  .\build\voxelasm.exe connect     # 另一个窗口（同一台机器）
  ```

- 双方编辑的方块、玩家位置和聊天会同步。生物各自模拟，两边的兽群并不同步；没有认证、
  服务端监听所有网卡，只在可信网络里使用。

### 聊天与命令

- `T` 打开聊天，同时是调试口：`/help`、`/give`、`/tp`、`/time`、`/craft`、`/summon`、
  `/weather`、`/fill`、`/heal`、`/clear`。
- 数字参数按整行校验（数字、可选空格、然后必须到行尾），坏输入不改变任何状态。
  文档中写明的无空格前缀写法（如 `/time50`、`/give9 7`）仍接受。
- 输入行内 `Up`/`Down` 回溯最近 8 条提交记录，同时保留并恢复正在输入的草稿。

| 命令 | 作用 |
|---|---|
| `/help` | 打印两行命令总览 |
| `/give <物品 1..23> <数量>` | 向背包放入真实方块/物品/工具（数量 1–384；满包全有或全无） |
| `/tp <x> <y> <z>` | 传送到格子中心；每轴可为非负绝对整数，或相对形式 `~`、`~N`、`~-N`，可混用；结果夹到地图内 |
| `/time <0..100 或名字>` | 昼夜进度：`0` = 午夜，`50` = 正午，`100` = 回到午夜；别名 `day`/`noon`→0.25，`dusk`→0.50，`night`/`midnight`→0.75，`dawn`→0.00 |
| `/craft <编号或名称>` | 按编号 0–11 或产物名合成；不带参数打印配方清单 |
| `/summon <生物>` | 在玩家附近生成 `pig`/`zombie`/`cow`/`sheep`/`creeper`/`skeleton`/`spider`/`chicken` |
| `/weather <clear/rain/snow>` | 强制晴天、雨天或雪天 |
| `/fill <x1> <y1> <z1> <x2> <y2> <z2> <id> [replaceId]` | 最多填 512 格；可选 `replaceId`（0 = 只替换空气）限定被替换的方块 |
| `/heal` | 生命恢复到 20 并清回血计时；不接受参数 |
| `/clear` | 清空快捷栏与物品栏；不接受参数 |

### 操作

| 输入 | 作用 |
|---|---|
| `W A S D` | 移动 |
| `Ctrl` + `W` | 疾跑（1.3×） |
| `Shift` | 潜行（0.3×，不干跳，防掉边） |
| `Space` | 跳跃 |
| 鼠标 | 视角 |
| 左键 | 挖掘 / 攻击 |
| 右键 | 放置 / 使用 |
| 中键 | 把准星所指方块选入快捷栏 |
| 滚轮 | 循环非空快捷栏槽位 |
| `1`–`6` | 直接选择快捷栏槽位 |
| `Q` / `Shift+Q` | 丢出 1 个 / 丢出整组 |
| `E` | 物品栏与合成面板 |
| `T` | 聊天；`Up`/`Down` 回溯最近输入 |
| `ESC` | 暂停菜单（继续 / 退出——退出时保存） |
| `M` | 静音 |
| `F3` | 调试叠加层 |

## 截图

全部来自 `grab` 的真实运行帧，尺寸 1264×681（客户区）。方块贴图来自另行安装的
Minecraft 1.7.10 客户端——仓库**不包含**这些贴图；见 [NOTICE](NOTICE.md) 和下面的
法律说明。

| | |
|---|---|
| ![星空与月亮](docs/screenshots/02-night-stars-moon.png) | ![雨天](docs/screenshots/03-rain.png) |
| ![雪天](docs/screenshots/04-snow.png) | ![雨天抬头看云](docs/screenshots/05-clouds-in-rain.png) |
| ![雪天抬头看云](docs/screenshots/06-clouds-in-snow.png) | ![池塘与玻璃塔](docs/screenshots/07-pond.png) |
| ![挖碎方块](docs/screenshots/08-block-break-particles.png) | ![打牛](docs/screenshots/09-hit-cow.png) |
| ![牛受击逃跑](docs/screenshots/10-cow-flees.png) | ![物品栏与合成面板](docs/screenshots/11-inventory-crafting-panel.png) |
| ![护甲与聊天](docs/screenshots/12-armor-chat.png) | ![吃苹果](docs/screenshots/13-eat-apple.png) |
| ![合出皮甲](docs/screenshots/14-crafted-tunic.png) | ![聊天里的合成回复](docs/screenshots/15-craft-command-reply.png) |
| ![F3 调试叠加层](docs/screenshots/16-debug-overlay.png) | ![聊天里的配方清单](docs/screenshots/17-recipe-list-chat.png) |
| ![苦力怕](docs/screenshots/19-creeper.png) | ![骷髅](docs/screenshots/20-skeleton.png) |
| ![蜘蛛](docs/screenshots/21-spider.png) | ![鸡](docs/screenshots/22-chicken.png) |

全部 22 张（包括程序化图集回退）在 [`docs/screenshots/`](docs/screenshots/)。

## 怎么玩

开局空手，出生在程序化生成的小岛上。打树拿原木，把原木合成木板（`/craft 0` 或合成
面板），再合成木棍、放下工作台，然后做石镐开始挖矿。入夜会刷僵尸等敌对生物，天黑前搭个
庇护所；打羊可以拿羊毛。合成面板按 `E` 打开，每颗按钮上画着产物。

## 构建

需要：

- Windows 10/11 x64
- **Git** 在 `PATH` 里（编码守卫会扫描已跟踪文件）
- PowerShell 5.1+
- Python 3 在 `PATH` 里
- MinGW-w64：`ld.exe` 和 `x86_64-w64-mingw32\lib\libkernel32.a`（把 `VOXELASM_MINGW`
  设为安装根目录，也就是包含 `bin\ld.exe` 的那一层；或者把 `ld.exe` 放进 `PATH`）
- NASM 2.16 —— 仓库已内置 `tools/nasm-2.16.03/nasm.exe`，无需另装

```powershell
$env:VOXELASM_MINGW = 'C:\mingw64'
.\build.ps1
```

产物：`build\voxelasm.exe`（365,925 字节）。

`build.ps1` 依次做：文本编码检查 → 烘焙纹理图集 → 生成物品图标 → 合成缺失的音效 →
生成导入表 → **57 项**表尺寸检查 → NASM 汇编 `src/*.asm` → `ld -lkernel32` 链接。

**没有 Minecraft 资源也能构建和运行**：缺少 1.7.10 贴图时自动使用程序化图集
（第 18 张截图）。如果你拥有 Minecraft 1.7.10 客户端，可以解包它的方块贴图：

```powershell
python tools\unpack_blocks.py      # 从 assets\client-1.7.10.jar 解出 11 张方块贴图
.\build.ps1                        # 重新烘焙图集
```

> 从仓库根目录运行 exe：程序用相对路径读取 `assets\`、写 `logs\`。

## 自检与拍照

```powershell
.\build\voxelasm.exe selftest                # 120 帧渲染 + 回读像素
.\build\voxelasm.exe selftest playtest       # 叠加脚本化玩法/存档/命令检查
.\build\voxelasm.exe grab                    # 跑 120 帧后把真实一帧写到 logs\grab.rgba
.\build\voxelasm.exe grab stock sun          # 正午太阳 + 云
.\build\voxelasm.exe grab stock nomobs nohud sun   # 同上，不画生物和 HUD（README 头图）
.\build\voxelasm.exe grab stock creeper      # 苦力怕近景
.\build\voxelasm.exe grab stock skeleton     # 骷髅近景
.\build\voxelasm.exe grab stock spider       # 蜘蛛近景
.\build\voxelasm.exe grab stock chicken      # 鸡近景
```

`selftest`/`selftest playtest` 是 GUI 子系统程序，不会往控制台打印：读
`logs\m0.log`（`status=OK|FAIL` 和逐项字段）和退出码（0 = 所有门控检查都通过）。
playtest 覆盖网格、挖放、物品栏、合成、生物与箭矢、天气、昼夜、命令、聊天历史和存档。

一次重拍全部 README 截图：

```powershell
powershell -File tools\shots.ps1      # 需要 build\voxelasm.exe；真实贴图可选
```

转换单张 RGBA：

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
  particles.asm   方块/生物/箭矢碎屑粒子池
  net.asm         TCP 联机
  imports.asm     自动生成的 Win32/OpenGL/winsock 导入表
tools/            构建、图集、音效、导入表、表检查与截图脚本（NASM 也在此）
assets/           运行时资源目录（Minecraft 原始资源不随仓库分发）
docs/             截图与架构说明
build.ps1         一键构建
```

更细的模块职责、渲染管线与数据格式见 [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md)。

## 资源与法律

- 本仓库**不包含** Minecraft / Mojang 的任何资源文件（客户端 jar、贴图、音效、字体都没有）。
  音效由脚本程序化合成；字体是代码生成的点阵表。
- `docs/screenshots/` 里的截图是使用另行安装的 Minecraft 1.7.10 客户端贴图拍下的游戏画面。
  这些贴图属于 Mojang；截图仅用于展示，**不在 MIT 许可范围内**，也不得当作贴图素材
  再使用。详见 [NOTICE](NOTICE.md)。
- 没有任何 Minecraft 资源时，游戏使用程序化图集，照样完整运行。
- 这是一个非官方粉丝项目，与 Mojang Studios / Microsoft 无关；
  Minecraft 是 Mojang Studios 的商标。

## 许可

源代码以 [MIT 许可](LICENSE) 开源。截图和任何第三方素材不在该许可范围内
（见 [NOTICE](NOTICE.md)）。

## 致谢

- [NASM](https://www.nasm.us/)（BSD 许可）—— 汇编器
- MinGW-w64 —— `ld` 链接器
- Minecraft 1.7.10 —— 本项目复刻的目标与灵感来源
