<a href="README.md"><img src="https://img.shields.io/badge/English-1f6feb?style=for-the-badge" alt="English"></a> <a href="README.zh-CN.md"><img src="https://img.shields.io/badge/%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-e05d44?style=for-the-badge" alt="简体中文"></a>

# VoxelASM

**用纯 x86-64 汇编（NASM）从零重写的 Minecraft 1.7.10 风格体素沙盒。**

Windows x64 · 无 CRT · 无游戏引擎 · 单个约 451 KB 的 exe。

**v0.1.2** — 生存机制与命令更新（2026-12-19） · [更新日志](CHANGELOG.md)

![树梢上方的白天](docs/screenshots/01-sun-clouds-treetops.png)

## 为什么做这个

最近社区里好像人人都在用 Rust 重写 Minecraft。作者觉得 Rust 还不够酷，于是顺理成章地，下一步就是拿**汇编**重写一遍——不要 CRT、不要引擎、不要第三方库，只有 NASM 和 Windows API。做起来比想象中慢得多，不过现在已经能玩了：地形、挖掘与搭建、合成、生物、天气、昼夜、存档和联机，全都跑在裸 x86-64 汇编上。

btw，用 Rust 重写很好。这个项目只是图一乐。

## 里面有什么

- 约 **5 万行 x86-64 汇编**（50,361 行；其中约 1,170 行是自动生成的 Win32 / OpenGL / winmm / winsock 导入表）。
- 没有 C/C++ 运行时，也没有第三方库：Win32 / GDI、OpenGL 1.1、winmm 和 winsock 全部在启动时用 `LoadLibraryA` + `GetProcAddress` 解析，可执行文件只链接 `kernel32`。
- 世界 **80 × 64 × 80**，按 16×16 区块分块网格化；窗口 1280×720（客户区 1264×681，也是截图的尺寸）。
- `build\voxelasm.exe` 约 **451 KB**（462,043 字节）；资源、日志和存档全部使用相对路径，克隆到任意目录后都能直接构建和运行。
- 画面里的地形网格、天空、云、雨雪、粒子、生物、箭矢、HUD 和点阵字体，全部由汇编代码直接生成或绘制；音效则在构建时由 `tools/make_sfx.ps1` 程序化合成。

## 已实现

### 渲染

- 16×16 区块网格与面剔除；天光/背光面分级着色；雾；透明水与玻璃；方块描边。
- 天空：昼夜渐变、方块太阳、方块月亮、星空；水平云层随时间漂移，雨天和雪天会变灰、变厚。
- 天气：雨丝、落地水花、雷暴与闪电；飘雪、落地雪粒；阴天调光，雨雪在天气窗口边缘淡入淡出。
- 粒子：每挖碎一个方块迸出 10 颗碎屑，另有生物受击/死亡和箭矢命中的碎屑；受重力影响、逐渐缩小，并沿用对应方块或生物的颜色。
- HUD：快捷栏、支持半颗心的生命条、常驻且支持半格的饥饿条、仅在双眼真正没入水下时显示的氧气泡泡、物品栏与合成面板、护甲图标、聊天卷屏、浮字提示和 F3 调试叠加层。

### 世界与玩法

- 程序化地形：山丘、池塘、沙滩、橡树；**16 种方块**（草、土、石、沙、原木、树叶、水、玻璃、木板、圆石、工作台、石砖、砂岩、苔石、錾制砂岩、羊毛）。
- 方块会响应周围环境：附近四格（曼哈顿距离）内没有原木支撑的树叶会衰减；草会蔓延到相邻泥土，被不透明方块压住时会变回泥土。草掉泥土，玻璃什么都不掉，树叶不会掉自身。
- 挖掘与放置：方块硬度、工具耐久与材质规则；在水下挖得更慢，腾空时还会再叠一层减速，两者与工具倍率分别计算。方块掉落物和生物掉落物可以拾取，掉落池有上限并共享。
- 6 格快捷栏。按 `E` 打开物品栏/合成面板：4×4 方块选择区列出 16 种方块（只给已持有的画图标），下方是 3 列 × 4 行的 12 条合成配方。石镐、木镐和皮革胸甲需要附近有工作台；木棍一次合成 4 根，石砖改用石头，皮革胸甲需要 8 张皮革。皮革可以右击修复皮革胸甲。
- **饥饿、饱和度与消耗度**：20 点饥饿值，下面还有一层饱和度。吃苹果或猪排恢复饥饿/饱和度，不再瞬间回血；饥饿值已满时不能进食。疾跑需要饥饿值高于 6。高饥饿值时自然回血较慢，有饱和度时更快；饥饿值归零后会持续挨饿，直到生命只剩 1。移动、跳跃、疾跑跳、攻击、受伤、破坏方块和回血都会增加消耗度。HUD 用半格显示奇数饥饿值，用半颗心显示奇数生命值。
- **伤害与护甲**：皮革护甲按原规则减免普通近战/弹射物/爆炸伤害，吸收一次伤害会损失耐久度。溺水、窒息、挨饿和摔落伤害绕过护甲。摔落伤害免掉前 3 格，剩余不足 1 格的部分向上取整。下落中的攻击可以打出 1.5 倍暴击；疾跑跳比普通跳跃消耗更多消耗度。
- **氧气与窒息**：双眼在水下时氧气条下降，浮出水面恢复，氧气耗尽后每次溺水受 2 点伤害；头卡在不透明实心方块里会窒息，水、玻璃等非实心方块安全。泡泡 HUD 严格跟实际入水状态走，满氧气时也能显示泡泡。
- **8 种生物**：猪、牛、羊、僵尸、苦力怕、骷髅、蜘蛛、鸡。猪/牛/羊会游荡，受击后逃跑，死亡时分别掉落猪排、皮革和羊毛；苦力怕靠近后点燃 1.5 秒引信并爆炸；骷髅会射箭；蜘蛛会扑跃近战；鸡是被动生物，白天也会自然刷出（总数最多 4 只），击杀不掉落物品。生物表最多容纳 16 只。僵尸和骷髅只在能看见天空的白天燃烧；水、雨天和不透明遮挡能保护它们，玻璃和树叶不能。
- **操作与物品栏增强**：`Ctrl+W` 疾跑（1.3×，需要食物支持）；`Shift` 潜行（0.3×、不能起跳、不会从方块边缘走落）；数字键 `1`–`6` 直接选择快捷栏槽位；滚轮跳过空槽位循环切换；中键切到快捷栏里已有准星所指方块的槽位；`Q` 丢出 1 个、`Shift+Q` 丢出整组（掉落池满时只丢放得下的部分），丢出的物品带拾取延迟。皮甲修复、拾取和快捷栏选择在鼠标与键盘路径上行为一致。
- 存档：二进制存档 + 原子写（临时文件→重命名）+ `.bak` 备份，加载器也兼容旧的 MCASM3–7 布局。当前存档 magic 仍是 `MCASM8`；单人、playtest、服务端三套存档互不干扰。v0.1.2 的饥饿、氧气和战斗改动不新增落盘字段。

### 联机（实验性）

- TCP 27777：`server` 等**一个**对端，`connect [ip]` 连接（默认 127.0.0.1，每 120 帧重试一次）。

  ```powershell
  .\build\voxelasm.exe server      # 一个窗口
  .\build\voxelasm.exe connect     # 另一个窗口（同一台机器）
  ```

- 双方编辑的方块、玩家位置和聊天会同步。生物由各自模拟，两边的兽群并不同步；没有认证，服务端监听所有网卡，只在可信网络里使用。

### 聊天与命令

- `T` 打开聊天，同时也是调试命令行。输入行支持真正的编辑光标：`Left`/`Right`、`Home`/`End`、`Delete`，也可以在行中间插入字符，另有 `Backspace` 和 `Enter`。`Up`/`Down` 回溯最近 8 条已提交输入，并保留、恢复正在输入的草稿。
- 命令：`/help`、`/give`、`/tp`、`/time`、`/craft`、`/summon`、`/weather`、`/fill`、`/heal`、`/clear`。
- 数字参数必须是完整的十进制非负整数（前后可以有空格）；非法输入不会改变任何状态。像 `/time50`、`/give9 7`、`/craft3` 这样把命令名和数字直接连写的写法仍可用；`/summon`、`/weather`、`/fill` 则要求命令名后有空格。除特别说明外，名字不区分大小写。

| 命令 | 作用 |
|---|---|
| `/help` | 打印两行命令总览 |
| `/give <物品 1..23 或名称> <数量>` | 把真实方块、物品或工具放入快捷栏（数量 1–384；放不下时整笔失败）。接受常用显示名/简称、复数与复合别名（如 `apple`、`apples`、`porkchop`、`stone_brick`、`leather chestplate`、`wooden_pickaxe`），可用 `_`/`-` 分隔，也可带 `minecraft:` 前缀。 |
| `/tp <x> <y> <z>` | 传送到指定格（x/z 位于格中心，y 为脚底所在格）；每轴可为 0 以上的绝对整数，或基于当前所在格的相对形式 `~`、`~N`、`~-N`，可混用；结果夹到地图边界内 |
| `/time <0..100 或名称>` | 设置昼夜时间。时钟映射：`0` = 午夜、`50` = 正午、`100` = 回到午夜。名称：`day`/`noon`/`midday`/`noontime` → 50；`dusk`/`sunset`/`sundown`/`evening`/`twilight`/`evenfall`/`eventide` → 75；`night`/`midnight`/`nightfall` → 0/100；`dawn`/`sunup`/`sunrise`/`morning`/`daybreak`/`dawning` → 25。`/time freeze` 冻结昼夜时钟，`/time resume` 以正常速度恢复。冻结期间设置时间仍会改变当前时间，但不会自行解冻。 |
| `/craft <编号或名称>` | 按配方编号 0–11 或产物名合成；不带参数时打印配方清单。名字不区分大小写，可含空格，接受 `_`/`-` 分隔和可选的 `minecraft:` 前缀，并有短别名（如 `plank`、`stick`、`brick`、`wooden_pickaxe`、`armor`、`leather_chestplate`）。 |
| `/summon <生物>` | 在玩家前方生成一只 `pig`/`zombie`/`cow`/`sheep`/`creeper`/`skeleton`/`spider`/`chicken`。不区分大小写；接受复数名和可选 `minecraft:` 前缀。 |
| `/weather <clear/rain/snow> [秒]` | 强制天气。不带秒数时覆盖永久有效；带整数秒数（1–3600）时到期后恢复自然天气。自然天气别名 `natural`/`auto`/`off`/`none` 会清除强制覆盖并拒绝附带秒数；`sunny`/`rainy`/`snowy` 分别是 clear/rain/snow 的别名，`storm` = rain，`hail` = snow。 |
| `/fill <x1> <y1> <z1> <x2> <y2> <z2> <id> [replaceId]` | 用方块 `id` 填充包围盒（最多 512 格）；可选 `replaceId`（0 = 只替换空气）限定被替换的方块；坐标须在地图内，id 只接受真实方块（1–15、23） |
| `/heal` | 生命恢复到 20，重置自然回血计时并清除小数回血进度；不接受参数 |
| `/clear` | 清空全部 6 个快捷栏槽位；不接受参数 |

### 操作

| 输入 | 作用 |
|---|---|
| `W A S D` | 移动 |
| `Ctrl` + `W` | 疾跑（1.3×；需要饥饿值高于 6） |
| `Shift` | 潜行（0.3×；按 `Space` 不能起跳；不会从方块边缘走落） |
| `Space` | 跳跃 |
| 鼠标 | 视角 |
| 左键 | 挖掘 / 攻击 |
| 右键 | 放置 / 使用 |
| 中键 | 若快捷栏里已有准星所指的方块，切到对应槽位 |
| 滚轮 | 循环非空快捷栏槽位 |
| `1`–`6` | 直接选择快捷栏槽位 |
| `Q` / `Shift+Q` | 丢出 1 个 / 丢出整组 |
| `E` | 物品栏与合成面板 |
| `T` | 聊天；`Left`/`Right`/`Home`/`End`/`Delete` 编辑，`Up`/`Down` 回溯最近输入 |
| `ESC` | 暂停菜单（`CONTINUE` 继续 / `QUIT` 退出并保存） |
| `M` | 静音开关 |
| `F3` | 调试叠加层 |

## 截图

本页使用真实贴图的截图（01–17、19–27）都来自内置 `grab` 模式截取的真实游戏画面，尺寸 1264×681（客户区）。它们的方块贴图来自另行安装的 Minecraft 1.7.10 客户端——仓库**不包含**这些贴图；见 [NOTICE](NOTICE.md) 和下面的法律说明。第 18 张是在没有 Minecraft 贴图时，内置程序化图集回退的真实截图，不含 Mojang 素材。

| | |
|---|---|
| ![星空与月亮](docs/screenshots/02-night-stars-moon.png) | ![雨天](docs/screenshots/03-rain.png) |
| ![雪天](docs/screenshots/04-snow.png) | ![雨天抬头看云](docs/screenshots/05-clouds-in-rain.png) |
| ![雪天抬头看云](docs/screenshots/06-clouds-in-snow.png) | ![池塘与玻璃塔](docs/screenshots/07-pond.png) |
| ![挖碎方块](docs/screenshots/08-block-break-particles.png) | ![打牛](docs/screenshots/09-hit-cow.png) |
| ![牛受击逃跑](docs/screenshots/10-cow-flees.png) | ![物品栏与合成面板](docs/screenshots/11-inventory-crafting-panel.png) |
| ![护甲与聊天](docs/screenshots/12-armor-chat.png) | ![吃苹果](docs/screenshots/13-eat-apple.png) |
| ![合出皮甲](docs/screenshots/14-crafted-tunic.png) | ![聊天里的合成回复](docs/screenshots/15-craft-command-reply.png) |
| ![F3 调试叠加层](docs/screenshots/16-debug-overlay.png) | ![配方清单](docs/screenshots/17-recipe-list-chat.png) |
| ![苦力怕](docs/screenshots/19-creeper.png) | ![骷髅](docs/screenshots/20-skeleton.png) |
| ![蜘蛛](docs/screenshots/21-spider.png) | ![鸡](docs/screenshots/22-chicken.png) |
| ![满氧气泡泡](docs/screenshots/23-breath-bubbles.png) | ![氧气将尽](docs/screenshots/24-breath-running-out.png) |
| ![饥饿条](docs/screenshots/25-hunger-bar.png) | ![半颗心](docs/screenshots/26-half-heart.png) |
| ![半格饥饿值](docs/screenshots/27-half-hunger-pip.png) | ![程序化图集回退](docs/screenshots/18-procedural-atlas.png) |

全部 27 张截图都在 [`docs/screenshots/`](docs/screenshots/)。程序化图集回退图不含 Mojang 素材；带原版贴图的截图仅作演示，不包含在 MIT 许可范围内。

## 怎么玩

你空手出现在程序化生成的岛上。先徒手打树拿原木，用 `/craft 0` 或合成面板做成木板，再合出木棍，放下工作台，然后做木镐（或者先用木镐挖圆石再升级石镐）；木镐、石镐和皮革胸甲都需要附近有工作台。入夜后僵尸、苦力怕、骷髅和蜘蛛会出现，天黑前搭个避难所吧。杀羊能拿到羊毛。按 `E` 打开物品栏/合成面板，每个配方按钮都会显示产物。

留意饥饿条：疾跑、跳跃、战斗和回血都会消耗它，苹果和猪排可以补充。双眼没入水下时会出现氧气泡泡，别等它空掉；屋顶既能在雨天保护你、挡住外面燃烧的生物，也会遮住阳光，影响草和树叶周边环境。

## 构建

需要：

- Windows 10/11 x64
- `PATH` 中有 **Git**（编码检查会扫描受 Git 跟踪的文件）
- PowerShell 5.1+
- `PATH` 中有 Python 3
- MinGW-w64：需要 `ld.exe` 和 `x86_64-w64-mingw32\lib\libkernel32.a`。把环境变量 `VOXELASM_MINGW` 设为安装根目录（即包含 `bin\ld.exe` 的那层），或者把 `ld.exe` 放进 `PATH`
- NASM 2.16——已随仓库放在 `tools/nasm-2.16.03/nasm.exe`，无需另装

```powershell
$env:VOXELASM_MINGW = 'C:\mingw64'
.\build.ps1
```

产物：`build\voxelasm.exe`（462,043 字节）。

`build.ps1` 依次执行：文本编码检查 → 烘焙贴图图集 → 绘制物品图标 → 合成缺失或损坏的音效 → 生成导入表 → 57 项静态表尺寸检查 → 用 NASM 汇编 `src/*.asm` → 用 `ld -lkernel32` 链接。

**没有任何 Minecraft 素材也能构建和运行**：缺少 1.7.10 贴图时会回退到程序化图集（见[截图 18](docs/screenshots/18-procedural-atlas.png)）。如果你自己拥有 Minecraft 1.7.10 客户端，可以解包它的方块贴图：

```powershell
copy <你的 1.7.10 client.jar> assets\client-1.7.10.jar
python tools\unpack_blocks.py      # 解出 11 张方块贴图
.\build.ps1                        # 重新烘焙图集
```

> 请从仓库根目录运行 exe：它用相对路径读取 `assets\`，并把日志写到 `logs\`。

## 自检与拍照模式

```powershell
.\build\voxelasm.exe selftest                # 120 帧 + 回读像素
.\build\voxelasm.exe selftest playtest       # 追加脚本化玩法/存档/命令检查
.\build\voxelasm.exe grab                    # 渲染 120 帧，把一帧写到 logs\grab.rgba
.\build\voxelasm.exe grab stock sun          # 正午太阳和云
.\build\voxelasm.exe grab stock breathfull   # 满氧气泡泡
.\build\voxelasm.exe grab stock breath       # 氧气将尽的泡泡
.\build\voxelasm.exe grab stock hungry       # 饥饿值下降后的饥饿条
.\build\voxelasm.exe grab stock half         # 半颗心
.\build\voxelasm.exe grab stock foodhalf     # 半格饥饿值
.\build\voxelasm.exe grab stock creeper      # 苦力怕特写
.\build\voxelasm.exe grab stock skeleton     # 骷髅特写
.\build\voxelasm.exe grab stock spider       # 蜘蛛特写
.\build\voxelasm.exe grab stock chicken      # 鸡特写
```

`selftest`/`selftest playtest` 是 GUI 子系统程序，控制台不会打印内容：请读取 `logs\m0.log`（`status=OK|FAIL`，每项检查一个字段）和退出码（0 表示所有门控检查通过）。playtest 覆盖网格、挖掘与放置、物品栏、合成、生物与弹射物、天气、昼夜、命令、聊天历史与编辑、饥饿/生命/氧气/死亡重生机制及存档。

重新生成全部 27 张截图：

```powershell
powershell -File tools\shots.ps1      # 需要 build\voxelasm.exe
```

有真实贴图时，`shots.ps1` 会重拍 26 张带贴图的画面，并保持 `18-procedural-atlas.png` 不动。要重拍程序化图集回退图，请在缺少 `assets\blocks` 的状态下构建一次、运行 `grab hills`，再装回真实贴图重建。

转换单张 RGBA 转储：

```powershell
powershell -File tools\rgba2png.ps1 -In logs\grab.rgba -Out docs\shot.png -Width 1264 -Height 681
```

## 项目结构

```
src/
  main.asm        主循环、窗口/输入/GL 分发、HUD 与文字、聊天命令、
                  拍照模式和自检探针
  world.asm       方块表、世界数组、区块网格、射线/放置、地形生成、
                  方块更新、存档格式
  player.asm      玩家移动/碰撞/相机、生命、饥饿、氧气、物品栏
  entity.asm      生物 AI 与绘制、掉落物、伤害、存档段
  sky.asm         天空渐变、太阳/月亮/星星、云层
  rain.asm        雨、雷暴、闪电
  snow.asm        雪
  particles.asm   方块/生物/箭矢碎屑粒子池
  net.asm         TCP 联机
  imports.asm     生成的 Win32/OpenGL/winmm/winsock 导入表
tools/            构建、贴图烘焙/解包、物品图标、音效、导入表、
                  表检查与截图脚本（随附 NASM 也在这里）
assets/           运行时素材（不分发 Minecraft 原版素材）
docs/             截图和架构说明
build.ps1         一键构建
```

模块职责、渲染管线和存档格式见 [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md)。

## 素材与法律说明

- 本仓库**不包含任何 Minecraft / Mojang 素材文件**——没有客户端 jar、贴图、音效文件或字体。音效由脚本合成；字体是由代码生成的位图表。
- 第 18 张截图是内置程序化图集回退的真实截图，不含 Mojang 素材。`docs/screenshots/` 里其余带贴图的截图，是用另行安装的 Minecraft 1.7.10 客户端贴图截取的游戏画面。贴图版权归 Mojang 所有；这些截图只为演示而收录，**不包含在 MIT 许可内**，也不得当作贴图素材复用。见 [NOTICE](NOTICE.md)。
- 没有任何 Minecraft 素材时，游戏会使用程序化图集，仍可正常构建和运行。
- 这是非官方粉丝项目，与 Mojang Studios 或 Microsoft 没有关联、背书或合作关系。Minecraft 是 Mojang Studios 的商标。

## 许可

源代码采用 [MIT 许可](LICENSE)。随附的 NASM 二进制遵循它自己的 BSD 2-clause 许可（见 `tools/nasm-2.16.03/LICENSE`）；截图不在 MIT 许可范围内（见 [NOTICE](NOTICE.md)）。

## 致谢

- [NASM](https://www.nasm.us/)（BSD 2-clause 许可）——汇编器
- MinGW-w64 —— `ld` 链接器
- Minecraft 1.7.10 —— 本项目的目标与灵感来源