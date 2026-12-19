# Changelog / 更新日志

## English

## v0.1.2 — survival mechanics and command update (2026-12-19)

This release focuses on 1.7.10-style survival rules, block updates and command
usability. The assembly source grows from about 43,000 to **50,361 lines** and the
executable from 365,925 to **462,043 bytes** (~451 KB). The test suite passes all
**57** static table checks.

**Chat and command ergonomics**

- The chat input line now has a real editing cursor: `Left`/`Right`, `Home`/`End`,
  mid-line insertion, `Backspace` and `Delete`, with the caret drawn at its real
  position. History/draft restore places the cursor at the end of the restored text.
- `/give` accepts item names as well as ids, including common display/short names,
  compound/plural aliases and an optional `minecraft:` prefix; `_`/`-` separators are
  accepted. Counts remain strict integers in 1–384 and failed gives roll back whole.
- `/craft` normalizes names (case, spaces, `_`/`-`, optional `minecraft:` prefix) and
  accepts short aliases for outputs such as planks, sticks, bricks, pickaxes, armour
  and the leather tunic.
- `/summon` accepts case-insensitive singular/plural names and an optional
  `minecraft:` prefix.
- `/time` uses the clock mapping 0 = midnight, 50 = noon, 100 = midnight
  and adds friendly names: `midday`/`noontime` = noon, `sunset`/`sundown`/`evening`/
  `twilight`/`evenfall`/`eventide` = dusk, `sunup`/`sunrise`/`morning`/`daybreak`/
  `dawning` = dawn, and nine-letter `nightfall` = night. `/time freeze` and
  `/time resume` stop and restart the daylight clock; setting a time while frozen
  does not unfreeze it.
- `/weather` adds natural-weather names (`natural`, `auto`, `off`, `none`), synonyms
  (`sunny`, `rainy`, `snowy`, `storm`, `hail`) and an optional integer duration
  1–3600 seconds. A timed override returns to natural weather when its countdown
  expires; permanent overrides remain unchanged.

**Hunger, air and survival**

- Incremental **hunger, saturation and exhaustion**. Eating apples/porkchops restores
  food and saturation instead of healing instantly; a full food bar rejects eating.
  Sprinting requires food above 6. Natural regeneration depends on food and
  saturation, with a faster saturated path and a slower high-food path; at zero food,
  starvation hurts until health reaches 1. Exhaustion comes from movement (more when
  sprinting), jumps/sprint-jumps, attacks, damage, broken blocks and healing, and is
  charged before regeneration/starvation each tick.
- Damage keeps its food timer across hits, while death/respawn restores fresh food,
  saturation, exhaustion, regeneration timers and fractional heal progress.
  Environmental damage (drowning, suffocation, starvation, fall damage) bypasses
  armour; ordinary melee, projectile and explosion damage still uses armour.
- **Underwater breathing and drowning**: air drains while the eyes are underwater,
  refills on surfacing and causes drowning damage when exhausted. The oxygen bubble
  HUD is gated by actual eye submersion; full-air bubbles remain visible underwater,
  and dry land never shows a stale bubble bar.
- **Suffocation** while the head is inside an opaque solid block; water, glass,
  leaves and other non-solid blocks are safe. The suffocation phase resets when the
  eye cell becomes safe or the player respawns, and one lethal batch cannot keep
  damaging the freshly respawned player.
- Fall damage now ignores armour and rounds a partial block up after the first three
  safe blocks; water resets fall distance. Landing a falling attack can deal a 1.5×
  critical hit. Several recipes were corrected to their 1.7.10 shapes: sticks give 4
  from 2 planks, stone bricks use 4 stone, the leather tunic uses 8 leather, and both
  the wooden pickaxe and leather tunic need a nearby workbench (the stone pickaxe
  already did). `/heal` also clears fractional heal progress.

**World updates and mobs**

- **Leaf decay**: leaves with no supporting log within Manhattan distance 4 decay
  after log removal or when placed as an orphan; natural tree canopies stay intact.
- **Grass updates**: exposed grass spreads to adjacent dirt; grass under an opaque
  block turns back to dirt. Grass drops dirt, glass drops nothing and leaves never
  drop themselves; zero-id drops are skipped.
- Zombies and skeletons burn in daylight only when they can see the sky. Opaque cover
  blocks sunlight, while glass and leaves do not; water and global rain extinguish or
  prevent the burn. Daylight burn still only applies to appropriate undead mobs.
- Mining is slower underwater when the eyes are submerged and slower again while
  airborne; the two penalties stack. Natural regeneration and starvation share one
  food timer, with exhaustion charged first.

**HUD, death and respawn**

- HUD additions: always-visible hunger bar, half-heart icon for odd health, half-pip
  icon for odd food, oxygen bubbles while actually underwater (including full air),
  and refreshed starvation/armour display behaviour.
- Any lethal hit now respawns with a coherent fresh state immediately: cleared hurt
  flash, sprint, wet/water flags, zero velocity, grounded, updated eye/camera
  position, full air and food/saturation, zero exhaustion/timers/fractional heals,
  and cleared suffocation phase. The out-of-world safety reposition clears stale wet
  and sprint state too. These are runtime fixes; the on-disk format remains the
  compatible `MCASM8` layout.

**Documentation and screenshots**

- README (English and Chinese), this changelog, architecture notes, tools/assets
  notes and notice text are updated for this release's executable size, line counts,
  mechanics, commands and controls.
- All 27 screenshots are recaptured from this build. New captures show full/low oxygen
  bubbles, the hunger bar, a half heart and a half hunger pip;
  `18-procedural-atlas.png` is regenerated from a texture-free fallback build.
  `tools/shots.ps1` refreshes the 26 textured captures and preserves the procedural
  capture when real textures are installed.
- Asset, log and save paths are relative to the repository root, so the checkout can
  be placed in any directory. No Minecraft/Mojang asset files are included.

## v0.1.1 — feature update (2026-12-18)

This release adds the following player-visible features on top of v0.1.0. The build
has about **42,000 lines** of x86-64 assembly, a **365,925-byte** (~357 KB) Windows
executable, and 57 static table-size checks.

**New mobs and items**

- **Sheep and wool**: two sheep join the starting herd. Sheep wander, flee when hit
  and drop wool (block/item id 23), a new placeable, mineable, stackable block with
  its own atlas tile and save/load round-trip.
- **Creeper**: a hostile night-spawned mob that approaches, hisses and lights a
  1.5-second fuse, then explodes; the blast clears nearby non-air/non-water blocks
  and deals up to 8 damage within 4 blocks (armour applies).
- **Skeleton**: a night archer that fires arrows from 12 blocks and closes in from
  14 blocks; arrows hit and damage the player, with armour reductions.
- **Spider**: a fast night melee mob with a lunge attack and bite cooldown.
- **Chicken**: a passive type with its own model and movement, drops nothing;
  chickens also spawn naturally during the day, up to four extra ones.
- The world can now hold up to 16 mobs and starts with 12 (5 pigs, 2 cows, 2 sheep,
  3 zombies). Eight mob types are supported in total.

**Chat commands**

- `/summon <pig|zombie|cow|sheep|creeper|skeleton|spider|chicken>` spawns one mob in
  front of the player and reports `SUMMONED <name>`; bad names, missing arguments and
  a full mob table are rejected without changes.
- `/weather clear|rain|snow` forces the weather; `/weather` rejects anything else
  without changing clocks or flags.
- `/fill <x1> <y1> <z1> <x2> <y2> <z2> <id> [replaceId]` fills a box of up to 512
  blocks; the optional `replaceId` (0 = air only) restricts which existing blocks
  are replaced. All coordinates and ids are strictly validated.
- `/heal` restores health to 20 and resets regeneration; `/clear` empties the hotbar
  and inventory. Both reject extra arguments.
- `/give` now accepts every real item id 1–23 (including wool, tools and armour
  ingredients), remains strict about counts, and rolls back on a full bag.
- `/time` accepts the numeric form and now also names: `day`/`noon` → 0.25,
  `dusk` → 0.50, `night`/`midnight` → 0.75, `dawn` → 0.00. The numeric mapping is
  0 = midnight, 50 = noon, 100 = midnight again.
- `/tp` accepts relative coordinates on each axis: `~` (same cell), `~N` and `~-N`,
  based on the player's current floor cell, and can mix them with absolute
  integers. Oversized offsets saturate and clamp to the world.
- `/help` is now a two-line overview covering all commands; invalid input for any
  command reports a specific message and leaves state unchanged.

**Movement, hotbar and inventory quality-of-life**

- **Sprint** with Ctrl+W (1.3× speed) and **sneak** with Shift (0.3× speed, no dry
  jump, edge guard so sneak-walking does not step off a block).
- **Number keys 1–6** select hotbar slots directly; the **mouse wheel** cycles
  non-empty hotbar slots; **middle-click** picks the aimed block into a matching
  hotbar slot.
- **Q** drops one item from the selected slot with a ~40-tick pickup delay;
  **Shift+Q** drops the whole selected stack, leaving the remainder if the drop pool
  is full.
- **Chat history**: Up/Down recalls the last eight submitted inputs and restores the
  draft being typed when returning to the bottom.
- Leather tunics can be repaired with leather; item pickup, hotbar selection and
  drop rules are consistent across keyboard, mouse wheel and middle-click.
- Relative mouse look accumulates movement without a dead zone, recentres at virtual
  desktop edges, and interactive timing uses the high-resolution performance counter
  with `Sleep(0)` instead of a 15.6 ms timer.

**Rendering and world**

- New mob models and animation for sheep, creepers, skeletons, spiders and chickens;
  arrows render in flight and leave hit particles; explosion and damage effects use
  the existing particle pool.
- The procedural texture atlas and item tiles now cover wool and the additional item
  ids; the world remains 80 × 64 × 80 with 16×16 chunk meshing.
- Save files keep the MCASM8 historical magic and remain backward-compatible with
  older layouts; new item/mob fields round-trip through save and load.

**Verification and packaging**

- `selftest playtest` now checks the new mobs, projectiles, commands, movement,
  inventory controls, weather, chat history and relative teleportation; `status=OK`
  gates every probe.
- `tools/check_tables.py` has 57 static checks; the build pipeline still needs only
  NASM, MinGW-w64 `ld` and `kernel32` at link time.
- Four new screenshots (`19-creeper.png`, `20-skeleton.png`, `21-spider.png`,
  `22-chicken.png`) document the new mobs; the gallery has 22 images.
- Portability and packaging: assets, logs and saves use relative paths; the window
  class, title and demo text use the VoxelASM name; LICENSE credits the VoxelASM
  contributors; `tools/README.md` records the bundled NASM 2.16.03 checksum.

## v0.1.0 — first release (2026-12-15)

The first release of VoxelASM: a Minecraft 1.7.10-style voxel sandbox written
from scratch in pure x86-64 assembly (NASM) for Windows, with no CRT and no game engine.

**Platform**

- x64 Windows executable, ~177 KB, links against `kernel32` only; Win32, OpenGL 1.1 and
  winsock are resolved at startup with `LoadLibraryA` + `GetProcAddress`.
- Build pipeline: NASM + MinGW-w64 `ld`, with encoding checks, texture-atlas baking,
  generated sound effects and 50 static table-size checks.
- Runs without any Minecraft assets (procedural texture atlas fallback); optional
  Minecraft 1.7.10 textures can be unpacked from the user's own client jar.

**Rendering**

- 16×16 chunk face-culled meshes, 80×64×80 world, sky-light and shadowed faces, fog,
  transparent water and glass, block outline.
- Day/night sky with a blocky sun, moon and stars; drifting cloud layers that turn grey
  and thicker in rain or snow.
- Rain, thunderstorms, lightning and snow, with ground splashes/specks and overcast
  dimming.
- Debris particles for block breaking, mob hits and deaths; floating text toasts.
- HUD: hotbar, hearts, inventory, crafting panel, armour icons, chat scrollback, F3 debug
  overlay; a bitmap font generated into the binary.

**World and gameplay**

- Procedural hills, ponds, beaches and oak trees; 15 block types.
- Digging and placing with tool hardness/durability, mineable checks, item drops and
  pickup.
- 6-slot hotbar plus a 4×4 inventory/crafting panel; 12 recipes in a 3×4 button grid
  (only the stone pick needs a nearby workbench).
- Apples and porkchops heal; natural regeneration, fall damage, death and respawn; armour.
- Pigs, cows and zombies with wandering, hunting, biting, daylight burning, knockback,
  death drops and fleeing when hit; night spawning.
- Binary saves with atomic writes, `.bak` backups and migration from older save formats;
  separate single-player, playtest and server saves.
- TCP multiplayer on port 27777: one peer per server, block/player/chat synchronisation,
  reconnect every 120 frames; mobs are simulated per instance and are not synced.

**Chat and commands**

- `/help`, `/give`, `/tp`, `/time`, `/craft`; numeric arguments are validated over the
  whole line with no side effects on bad input. `/time` uses 0 = midnight, 50 = noon,
  100 = midnight again.

**Verification**

- `selftest playtest`: deterministic 120-frame run with scripted gameplay probes; the
  report goes to `logs\m0.log` and `status=OK` (exit code 0) requires every gated probe
  flag to pass, covering meshes, digging, inventory, crafting, armour, mob AI, saves,
  commands, weather and day/night.
- `grab` photo mode for reproducible, pixel-verified screenshots; it ignores existing
  saves and supports `stock` (demo bag), `nomobs` (hide mobs) and `nohud` (hide the HUD).
  `tools/shots.ps1` regenerates all 18 screenshots.

**Docs**

- Bilingual READMEs (English + 简体中文) with a one-click language switch at the very
  top: two shields.io button badges (English · 简体中文) linking to each README;
  screenshots, architecture notes, NOTICE and license exception documented.

## 中文

## v0.1.2 — 生存机制与命令更新（2026-12-19）

本版重点更新 1.7.10 风格的生存规则、方块更新和命令易用性。汇编源码从约 4.3 万行
增至 **50,361 行**，可执行文件从 365,925 字节增至 **462,043 字节**（约 451 KB），
**57** 项静态表检查全部通过。

**聊天与命令**

- 聊天输入行加入真正的编辑光标：`Left`/`Right`、`Home`/`End`、行中插入、
  `Backspace`、`Delete`，光标方块按真实位置绘制；历史和草稿恢复后光标落在末尾。
- `/give` 除编号外可用物品名称，包括常用显示名/简称、复数与复合别名及可选
  `minecraft:` 前缀，接受 `_`/`-` 分隔；数量仍严格为 1–384，放不下整笔回滚。
- `/craft` 规范名字（大小写、空格、`_`/`-`、可选 `minecraft:` 前缀），并支持木板、
  木棍、石砖、镐、护甲和皮革胸甲等产物的短别名。
- `/summon` 不区分大小写，接受单复数名和可选 `minecraft:` 前缀。
- `/time` 保留公开数字时钟（0=午夜、50=正午、100=回到午夜），新增名称：
  `midday`/`noontime`=正午，`sunset`/`sundown`/`evening`/`twilight`/`evenfall`/
  `eventide`=黄昏，`sunup`/`sunrise`/`morning`/`daybreak`/`dawning`=黎明，
  九字母 `nightfall`=夜晚。`/time freeze` 冻结昼夜时钟，`/time resume` 重启；
  冻结时设置时间不会自行解冻。
- `/weather` 新增自然天气名（`natural`、`auto`、`off`、`none`）、同义名
  （`sunny`、`rainy`、`snowy`、`storm`、`hail`）以及可选整数秒数 1–3600。
  定时覆盖倒计时结束自动回自然天气；不带时间的强制覆盖保持永久。

**饥饿、氧气与生存**

- 增量式**饥饿、饱和度与消耗度**。吃苹果/猪排只恢复饥饿和饱和度，不再瞬间回血；
  饥饿值已满时拒绝进食。疾跑需要饥饿值高于 6。自然回血取决于饥饿和饱和度：
  有饱和度时走较快的 0.5 秒路径，否则在高饥饿值走较慢路径；饥饿归零后会持续
  挨饿直到生命只剩 1。移动（疾跑更多）、普通跳/疾跑跳、攻击、受伤、破坏方块和
  回血都会产生消耗度，并且每 tick 先结算消耗度，再处理回血/挨饿。
- 受伤不会重置食物计时器；死亡重生则立即恢复全新饥饿、饱和度、消耗度、回血计时
  和小数回血进度。溺水、窒息、挨饿、摔落属于环境伤害，绕过护甲；普通近战、
  弹射物和爆炸仍走护甲减免与耐久消耗。
- **水下呼吸与溺水**：双眼没入水下时氧气下降，浮出水面恢复，耗尽后造成溺水伤害。
  氧气泡泡 HUD 严格由实际入水眼格控制：水下满氧气仍显示泡泡，干地上不会残留旧气泡。
- **窒息**：头在不透明实心方块内会受伤，水、玻璃、树叶等非实心方块安全。眼格变安全
  或玩家重生后窒息相位清零；致死的那一批 tick 不会继续伤害刚重生的玩家。
- 摔落伤害绕过护甲，前三格安全，剩余不足一格向上取整；入水重置坠落距离。
  下落中攻击可打出 1.5 倍暴击。配方与 1.7.10 对齐：2 木板→4 木棍、4 石头→4 石砖、
  皮革胸甲需要 8 皮革；木镐和皮革胸甲需要附近有工作台（石镐原本就需要）。
  `/heal` 同时清除小数回血进度。

**世界更新与生物**

- **树叶衰减**：原木被移除，或单独放置的树叶周围曼哈顿距离 4 格内没有原木支撑时
  会衰减消失；自然树冠保持完整。
- **草方块更新**：露天的草会蔓延到相邻泥土，被不透明方块压住的草会变回泥土。
  草掉泥土，玻璃什么都不掉，树叶不会掉自身，id 为 0 的掉落直接跳过。
- 僵尸和骷髅只在能看见天空的白天燃烧。不透明遮挡能挡阳光，玻璃和树叶不能；
  泡在水里或全局降雨会灭火/阻止燃烧。白昼燃烧只作用于对应的亡灵生物。
- 双眼在水下时挖掘更慢，腾空时再额外减速，两层惩罚会叠加。自然回血和挨饿共用
  同一个食物计时器，消耗度始终先结算。

**HUD、死亡与重生**

- HUD：常驻饥饿条、奇数生命的半颗心、奇数饥饿的半格、仅在真正入水时出现的氧气
  泡泡（含满氧气），以及挨饿/护甲显示行为同步更新。
- 任意致死攻击现在立即以一致的崭新状态重生：清除受伤红闪、疾跑、潮湿/水中标志、
  速度归零、落地、更新眼睛和相机位置、满氧气与满食物/饱和度、清零消耗度/计时器/
  小数回血、重置窒息相位。掉出世界保护重定位也清除过期潮湿与疾跑状态。这些是
  运行期修复，磁盘格式仍是兼容的 `MCASM8` 布局。

**文档与截图**

- 中英文 README、本更新日志、架构说明、工具/素材说明和 NOTICE 均按本版的可执行
  文件大小、行数、机制、命令与操作更新。
- 全部 27 张截图都由当前构建重拍。新增满/低氧气泡泡、饥饿条、半颗心、半格饥饿值；
  `18-procedural-atlas.png` 由无贴图回退构建重新拍摄。`tools/shots.ps1` 会刷新
  26 张真实贴图画面，并在存在真实贴图时保留程序化回退截图。
- 素材、日志和存档路径均相对仓库根目录，克隆到任意目录都能运行。仓库不包含任何
  Minecraft/Mojang 素材文件。

## v0.1.1 — 功能更新（2026-12-18）

v0.1.1 在 v0.1.0 基础上新增以下玩家可见内容。此版本约有 **42,000 行 x86-64 汇编**、
**365,925 字节（约 357 KB）** 的 Windows 可执行文件，以及 **57 项**静态表尺寸检查。

### 新生物与新物品

- **羊与羊毛**：开局兽群里加入两只羊。羊会游荡、受击逃跑并掉落羊毛（方块/物品 id 23）；
  羊毛是可放置、可挖掘、可堆叠的新方块，有独立图集贴图，并支持存档往返。
- **苦力怕**：夜间刷出的敌对生物，会靠近、发出嘶声并点燃 1.5 秒引信后爆炸；爆炸清除附近
  非空气/非水方块，对 4 格内玩家造成最高 8 点伤害（护甲照常减伤）。
- **骷髅**：夜间弓箭手，12 格内射箭、14 格内追近；箭矢会命中玩家并造成伤害，受护甲减免。
- **蜘蛛**：夜间快速近战生物，带扑跃攻击与咬击冷却。
- **鸡**：被动生物，有自己的模型和移动方式，不掉落物品；白天还会自然刷出，最多额外 4 只。
- 世界最多容纳 16 只生物，开局为 12 只（5 猪、2 牛、2 羊、3 僵尸）。共支持 8 种生物。

### 聊天命令

- `/summon <pig|zombie|cow|sheep|creeper|skeleton|spider|chicken>`：在玩家前方生成一只
  对应生物并回复 `SUMMONED <名称>`；坏名字、缺参或生物已满都会拒绝且不改变状态。
- `/weather clear|rain|snow`：强制切换天气；其它参数一律拒绝，不改变天气时钟或标志。
- `/fill <x1> <y1> <z1> <x2> <y2> <z2> <id> [replaceId]`：填充最多 512 格的区域；可选
  `replaceId`（0 表示只替换空气）限定被替换的已有方块。所有坐标和 id 都严格校验。
- `/heal` 把生命恢复到 20 并清空回血延迟；`/clear` 清空快捷栏和物品栏；两者都拒绝额外参数。
- `/give` 现在支持所有真实物品 id 1–23（包括羊毛、工具与护甲材料），继续严格校验数量，
  满包时整体回滚。
- `/time` 支持数字形式，并新增名字别名：`day`/`noon` → 0.25、`dusk` → 0.50、
  `night`/`midnight` → 0.75、`dawn` → 0.00。数字映射为：
  0 = 午夜、50 = 正午、100 = 回到午夜。
- `/tp` 每轴都支持相对坐标：`~`（当前格）、`~N`、`~-N`，以玩家当前所在格向下取整为基准，
  并可和绝对整数混用；超大偏移饱和后夹到世界边界内。
- `/help` 改为两行命令总览；任意命令的坏输入都会返回明确提示且不改变状态。

### 移动、快捷栏与物品栏体验

- **疾跑**：Ctrl+W，速度 1.3×。**潜行**：Shift，速度 0.3×、按 Space 不会干跳，并带防掉边
  保护，潜行行走不会走出方块边缘。
- **数字键 1–6** 直接选择快捷栏槽位；**鼠标滚轮**循环跳过空槽；**中键**把准星所指方块
  选入匹配的快捷栏槽位。
- **Q** 丢出选中槽位的 1 个物品，并带约 40 tick 的拾取延迟；**Shift+Q** 丢出当前选中整组，
  掉落池满时只丢出能生成的个数并保留剩余库存。
- **聊天历史**：Up/Down 回溯最近 8 条提交记录；回到最底部时恢复正在输入的草稿。
- 皮革可修复皮甲；键盘、滚轮与中键的选中/丢弃规则保持一致。
- 相对鼠标视角累计移动，不再有死区；光标到虚拟桌面边缘时回中。交互模式使用高精度性能
  计数器计时，并以 `Sleep(0)` 代替 15.6 ms 定时器。

### 渲染与世界

- 羊、苦力怕、骷髅、蜘蛛和鸡都有新的模型与动画；箭矢会显示飞行轨迹并留下命中粒子；
  爆炸和受伤效果复用现有粒子池。
- 程序化纹理图集与物品图标加入羊毛和新物品 id；世界仍为 80 × 64 × 80，按 16×16 区块网格化。
- 存档继续使用 MCASM8 历史魔数，并兼容旧格式；新物品和生物字段都能存档、读档往返。

### 验证与打包

- `selftest playtest` 覆盖新生物、箭矢、命令、移动、物品栏操作、天气、聊天历史和相对传送；
  `status=OK` 会门控所有探针。
- `tools/check_tables.py` 共 57 项静态检查；链接时仍然只需要 NASM、MinGW-w64 `ld` 和 `kernel32`。
- 新增 4 张截图（`19-creeper.png`、`20-skeleton.png`、`21-spider.png`、`22-chicken.png`），
  截图画廊共 22 张。
- 可移植性与打包：素材、日志和存档使用相对路径；窗口类名、标题与演示文字统一使用
  VoxelASM；LICENSE 版权归 VoxelASM contributors；`tools/README.md` 记录内置
  NASM 2.16.03 的 SHA-256。

## v0.1.0 — 首个发行版本（2026-12-15）

VoxelASM 的首个发行版本：用纯 x86-64 汇编（NASM）从零重写、面向 Windows 的
Minecraft 1.7.10 风格体素沙盒，无 CRT、无游戏引擎。

### 平台

- Windows x64 可执行文件，约 177 KB，只链接 `kernel32`；Win32、OpenGL 1.1 与 winsock 全部
  在启动时通过 `LoadLibraryA` + `GetProcAddress` 解析。
- 构建管线：NASM + MinGW-w64 `ld`，包含编码检查、纹理图集烘焙、音效生成与 50 项静态表检查。
- 没有任何 Minecraft 资源也能运行（程序化图集回退）；也可以从自己的客户端 jar 解包可选贴图。

### 渲染

- 16×16 区块面剔除网格，80×64×80 世界；天光/阴影面、雾、透明水与玻璃、方块描边。
- 昼夜天空、方块太阳、月亮与星空；随时间漂移的云层在雨雪中变灰变厚。
- 雨、雷暴、闪电、雪，以及落地水花/雪粒与阴天调光。
- 方块破坏、生物受击/死亡粒子；浮字提示。
- HUD：快捷栏、血条、物品栏、合成面板、护甲图标、聊天卷屏、F3 调试叠加层；代码生成点阵字体。

### 世界与玩法

- 程序化山丘、池塘、沙滩与橡树；15 种方块。
- 挖掘与放置，带工具硬度/耐久、可挖判定、掉落物与拾取。
- 6 格快捷栏 + 4×4 物品栏/合成面板；12 条配方排成 3×4 按钮（只有石镐需要附近工作台）。
- 苹果与猪排回血、自然回血、摔落伤害、死亡与重生、护甲。
- 猪、牛、僵尸：游荡、追击、咬人、白天燃烧、击退、死亡掉落、受击逃跑、夜间刷怪。
- 二进制存档、原子写入、`.bak` 备份、旧格式迁移；单人、playtest 与服务端存档分离。
- TCP 27777 联机：每服一个对端，方块/玩家/聊天同步，每 120 帧重连；生物各端独立模拟、不同步。

### 聊天与命令

- `/help`、`/give`、`/tp`、`/time`、`/craft`；数字参数整行校验，坏输入无副作用。
- `/time`：0 = 午夜、50 = 正午、100 = 回到午夜。

### 验证

- `selftest playtest`：确定性的 120 帧运行与脚本化玩法探针，报告写入 `logs\m0.log`；
  `status=OK`（退出码 0）要求所有门控探针通过，覆盖网格、挖放、物品栏、合成、护甲、生物 AI、
  存档、命令、天气与昼夜。
- `grab` 拍照模式用于可复现、逐像素验证的截图，支持 `stock`、`nomobs`、`nohud`；
  `tools/shots.ps1` 重新生成截图。

### 文档

- 中英文 README（英文 + 简体中文），顶部使用 shields.io 的 English / 简体中文 按钮徽章；
  截图、架构说明、NOTICE 与许可例外均有文档。
