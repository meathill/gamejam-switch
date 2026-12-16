# TECH_SPEC

> 需求见 [PRD.md](./PRD.md)。本文记录技术决策与实现约定；标记 **【待确认】** 的为未定事项。

## 1. 技术选型

| 项目           | 选择                                                        | 理由                                                                                      |
| -------------- | ----------------------------------------------------------- | ----------------------------------------------------------------------------------------- |
| 引擎           | Godot **4.7.x stable**（当前 4.7.2）                        | 开源、2D 能力完整、一键导出 Web/Win/Mac/Linux                                             |
| 脚本           | **GDScript**（全静态类型）                                  | Godot 4 的 C# 项目**仍无法导出 Web**（官方文档 + issue #70796），而 Web 是 jam 评审主渠道 |
| 渲染器         | **Compatibility**（OpenGL / WebGL 2）                       | Web 只支持该渲染器；统一渲染器避免桌面和 Web 表现不一致                                   |
| Web 导出       | 单线程（Thread Support 关闭）                               | 4.3 起的默认方式，不需要 COOP/COEP 头，itch.io 兼容最好                                   |
| 游戏内单元测试 | **GUT**（Godot Unit Test）                                  | 纯 GDScript、支持命令行 headless 运行                                                     |
| 工具脚本       | TypeScript + Node 24（直接运行 `.ts`）、pnpm、vitest、biome | 遵循 AGENTS.md 环境约定                                                                   |
| 图片处理       | `sharp`                                                     | 批量裁切、缩放原画                                                                        |
| 发布           | itch.io：推 tag 由 GitHub Actions 打 zip，运营手动上传      |                                                                                           |

## 2. Monorepo 结构

```text
gamejam-switch/
├── game/                     # Godot 工程（project.godot 所在）
│   ├── project.godot
│   ├── export_presets.cfg
│   ├── addons/gut/           # 测试框架
│   ├── autoload/             # 全局单例
│   ├── scenes/               # .tscn，按功能分目录
│   │   ├── player/
│   │   ├── water/
│   │   ├── props/            # 浮箱、居民、排水站
│   │   ├── ui/               # HUD、对话框、天气轮
│   │   ├── story/            # 序章文游
│   │   └── levels/
│   ├── scripts/              # 与场景无关的纯逻辑（规则、数据结构）
│   ├── data/dialogue/        # 对白数据（JSON）
│   ├── assets/               # 入库的游戏用资源（已处理过的小图）
│   │   ├── sprites/  backgrounds/  audio/  fonts/
│   └── tests/                # GUT 测试
├── art/                      # 美术原画（大图，不被 Godot 导入，见第 3 节）
├── tools/                    # TS 工具脚本：资源管线、导出、上传
│   ├── package.json
│   └── src/
├── docs/                     # PRD、TECH_SPEC、原始材料
├── package.json              # 根脚本：pnpm run sprites / export:web / test
├── pnpm-workspace.yaml       # packages: [tools]
└── biome.json
```

要点：

- `game/` 是唯一的 Godot 工程。Godot 会扫描工程目录下的所有图片，所以**原画不能放在 `game/` 下**，否则导入大图会拖慢编辑器、塞满 `.godot/` 缓存。
- `art/` 放美术原画，`tools` 的资源管线把它处理成小图，输出到 `game/assets/`。
- 在 `art/` 放一个空的 `.gdignore`（防止有人把 `art/` 挪进工程）；`node_modules`、`tools/` 不在 `game/` 下，Godot 天然看不到。
- 根目录 `package.json` 统一入口，Godot 命令也通过 pnpm script 封装，不用记 CLI 参数。

## 3. Git 与大文件

Game Off 要求源码在**公开 GitHub 仓库**。

| 内容                                  | 策略                                                                         |
| ------------------------------------- | ---------------------------------------------------------------------------- |
| `game/assets/**` 处理后的资源         | 普通 git（单张控制在几百 KB 内）                                             |
| `art/**` 原画（PNG/PSD，单张 4～6MB） | **Git LFS**：免费额度为 10 GiB 存储 + 10 GiB/月 下载流量，对一个 jam 足够    |
| `cat.rar` 等压缩包                    | 不入库（`.gitignore`），已解压的内容进 `art/`                                |
| `*.docx` 原始文档                     | 已转为 `docs/materials/*.md`；docx 本身可入 LFS 存档或不入库，**【待确认】** |
| `.godot/`、导出产物 `build/`          | `.gitignore`                                                                 |
| `*.import`、`*.uid`                   | **入库**（Godot 4 要求，保证导入设置和 UID 引用一致）                        |

`.gitattributes`（草案）：

```gitattributes
art/** filter=lfs diff=lfs merge=lfs -text
*.psd filter=lfs diff=lfs merge=lfs -text
*.kra filter=lfs diff=lfs merge=lfs -text
*.wav filter=lfs diff=lfs merge=lfs -text
```

## 4. Godot 工程配置

| 设置       | 值                                                                                                                                                                               |
| ---------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 基准分辨率 | 1920×1080                                                                                                                                                                        |
| Stretch    | mode = `canvas_items`，aspect = `keep`（固定 16:9，其余比例加黑边）；移动端 orientation = sensor landscape；Web 竖屏时由导出预设 `html/head_include` 注入的 CSS 全屏提示“请横屏” |
| 纹理过滤   | Linear（水彩风格，不是像素风）                                                                                                                                                   |
| 物理       | Godot Physics 2D，60 tick                                                                                                                                                        |
| 默认重力   | 2400 px/s²（平台跳跃手感从这里调）                                                                                                                                               |

### 4.1 物理层

实际只用到两层，保持简单：

| 层  | 名称     | 成员                                                  |
| --- | -------- | ----------------------------------------------------- |
| 1   | `world`  | 地面块、池底、冰面（group `ice`，用于判断滑行）、浮箱 |
| 2   | `player` | 小猫；居民和避难所的 Area2D 只检测这一层              |

水体不用 Area2D：小猫每帧按 x 范围查询所在 `WaterZone`，比较脚底与水面高度判断浅水/落水。

### 4.2 触屏

- `GameState.is_touch_mode`：启动时 `DisplayServer.is_touchscreen_available()`，或收到第一次 `InputEventScreenTouch` 时开启（发 `touch_mode_changed`）。
- `TouchControls`（CanvasLayer）只在触屏模式且玩法未锁定时显示；每个 `TouchButton` 内部是一个 `TouchScreenButton`，直接触发输入动作（`move_left`/`move_right` 开启 `passby_press`，手指滑动可换向）。所以玩法代码不区分键盘和触屏。
- 互动按钮只在 `GameState.is_interact_available` 时出现（任一 `Interactable` 的检测区里有小猫且可互动）。
- 暂停、通关、对话跳过都是 Button（`MenuOverlay`），键盘靠焦点、触屏靠点击。触摸默认模拟鼠标，所以对话“点击推进”天然支持。
- 提示文案用 `GameState.pick_hint(键盘版, 触屏版)`；`HintSign` 有 `touch_text`。

### 4.3 输入映射

在 `game/scripts/input_bindings.gd` 里用代码注册（便于 review/diff，不写进 project.godot）。动作名：`move_left`、`move_right`、`jump`、`weather_next`（Shift / RB）、`weather_prev`（LB）、`weather_rain`/`weather_wind`/`weather_snow`/`weather_sun`（1～4，与圆环顺序一致）、`cast`（F / J / X）、`interact`（E / K / Y）、`advance`（对话推进）、`restart`（R）、`pause`（Esc / Start）。

## 5. 架构

### 5.1 Autoload

| 单例          | 职责                                                                                                                                                        |
| ------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `GameState`   | 当前天气、当前关卡 id、按类别计数的通关目标（`register_objective`/`complete_objective`）、检查点、天气限制区域、关卡内对白请求（`play_dialogue`）、关卡完成 |
| `SceneRouter` | 场景切换 + 淡入淡出；`go_to_level(id)` 进入通用关卡场景                                                                                                     |

| `AudioDirector` | 声音：代码里建总线（Music / SFX / Ambience / UI）；监听 GameState 的天气、`object_event`、通关，并用 `node_added` 自动接上 Player、DialogueBox、TitleCard、RainOverlay 和按钮的信号；雨声跟随可见雨幕的 alpha；`play_music(id)` 交给 `MusicDeck`（交叉淡化、同一首不重启、通关短曲时压低、暂停时压低）。映射表与路径约定在 `scripts/audio_cues.gd`；玩家音量（总音量 / 音乐 / 音效）由 `AudioSettings` 存取，标题页「设置」（`SettingsMenu`）调节 |

HUD、对话框、暂停菜单、雨幕都由场景脚本 `new()` 出来，不做成 autoload。场景只需在 `_ready` 里调 `AudioDirector.play_music("title" 或关卡 id)`，并 `prefetch_music` 下一关。

### 5.2 核心模块

```text
scripts/                      纯逻辑，无节点依赖
  Weather                     天气枚举（顺序 = 圆环四段）、名称/颜色/图标、get_key/from_key（"rain"…）
  WaterState / WaterRules     水域状态与规则：apply(weather, state, shallow_freeze_only) -> Result
  FarmRules                   第二关：水车档位循环 next_gear()、农田状态机 apply_field()
  CastResult                  一次施放的结果：is_success / is_busy / reason_text
  LevelCatalog                关卡顺序（data/levels/levels.json）
  LevelSchema / LevelData     关卡 JSON 的字段约定、解析与 validate()
  InputBindings               输入映射注册

scenes/core/
  WeatherTarget               能被天气施放的对象基类：cast_weather()、get_target_rect()、get_status_text()、
                              blocked_weathers（按天气屏蔽并给出提示）、信号 state_changed
  Interactable                Area2D 基类：靠近显示“E xxx”，按互动键调用 _interact()
  WeatherRuleArea             区域内禁用某些天气（轮盘、触屏按钮变灰）

scenes/levels/
  Level（level.tscn）         通用关卡根节点：读取 GameState.current_level_id 的数据，镜头、HUD、开场标题卡与对白、通关
  LevelMap                    @tool：按数据生成节点，编辑器里可预览（“重新加载关卡数据”按钮）
  LevelObjectFactory          type → 节点（create）与引用连接（link）

scenes/water/WaterZone        WeatherTarget，原点 = 洼地左上角（地面高度）；子节点 Raft 由它摆放
scenes/props/                 SolidBlock（可隐藏，联动 reveal 后出现）、Decor、Raft、Lever、Machine（DrainageStation、
                              Pump 的基类：前置条件满足后自动启动）、Resident（可只靠联动救出）、Npc、PlantingSpot、GoalArea、
                              HintSign、Checkpoint；第二关：Waterwheel、Field、Elevator、Ladder、Pump、Fan、Fog、
                              DarkZone、SeedCart
scenes/player/  Player（drown() 回检查点）、WeatherCaster（选中范围内最近的 WeatherTarget）
scenes/ui/      Hud、WeatherRing、DialogueBox、PauseMenu、TitleCard
scenes/story/   title、prologue（伊尔妲立绘）、StoryBackdrop、IldaRing（标题页的光环）
scenes/effects/ Backdrop（按关卡配置的远景）、RainOverlay、AmbientWeather（平时细雨 + 施法一阵天气的色罩）、WeatherEffect
```

原则：

- **规则与表现分离**。`WaterRules`、`FarmRules` 不依赖任何节点，可以 100% 单元测试；节点只负责把状态变化转成 Tween、碰撞开关和信号。
- **一次施放 = 一次状态变化**。目标在动画期间返回 busy，拒绝新的施放。
- 机关之间的联动全部写在关卡数据的 `links` 和 `requires` 里（见 5.5），代码只提供每种对象的事件、动作和条件，不写某一关的具体联动和文案。

### 5.3 水域状态机

状态 = `(level: 0|1|2, frozen: bool, polluted: bool)`。

| 当前                            | 雨             | 雪                 | 日照             | 风           |
| ------------------------------- | -------------- | ------------------ | ---------------- | ------------ |
| 液态 L0                         | → L1           | ✗ 没有水           | ✗ 已经干了       | ✗ 水太浅     |
| 液态 L1                         | → L2           | → 冰面 L1          | → L0             | ✗ 水太浅     |
| 液态 L2                         | ✗ 水位已满     | → 冰面 L2          | → L1             | 推浮箱一格   |
| 冰面 L1/L2                      | ✗ 冰面无法涨水 | ✗ 已经结冰         | → 液态同水位     | ✗ 浮箱被冻住 |
| 污染（液态）                    | 同液态         | ✗ 污染水结不了冰   | ✗ 污染水无法蒸发 | 同液态       |
| 深水 L2 + `shallow_freeze_only` | 同液态         | ✗ 水太深了，冻不住 | 同液态           | 同液态       |

风的额外失败原因：区域内无浮箱、面朝方向没有下一个停靠点。

### 5.4 表现同步

一次状态变化同时更新（0.45 秒 Tween）：

1. 水面高度（L0 = 池底，L1 = 池底上 60px，L2 = 与地面齐平，结冰后可直接走上去）
2. 冰面碰撞启用/禁用；结冰瞬间把泡在水里的小猫抬到冰面上，避免卡进碰撞体
3. 浮箱 y 跟随水面、冰霜标记；风推浮箱时 x 移动到下一个停靠点
4. 动画结束后发出 `state_changed`，HUD 和排水站据此刷新
5. 施放成功时在目标上方生成粒子（`WeatherEffect`）：雨、雪在目标那一屏（至少 1920px 宽）持续下 3 秒再停，风、日照是一次性的；同时 `AmbientWeather` 让画面变化一阵（雪/日照时细雨停下、偏冷/偏暖），4.5 秒后淡回平时天气（规则见 `AmbientWeatherRules`）

### 5.5 关卡数据（`game/data/levels/`）

- `levels.json` 列出关卡顺序；`<id>.json` = 元数据（`chapter`、`title`、`intro_dialogue`、`outro_dialogue`、`complete_text`、`camera_limits`、`player_start`、`underground_y`、`ambient_rain`（平时细雨的雨幕透明度 0~1，默认 0 = 阴天）、`backdrop`、`intro_focus`、`art`）+ `objects[]`。`intro_focus` 形如 `[[x, y, seconds, zoom?], ...]`，开场对白结束后让镜头依次停留看这些位置（第 4 个元素是可选的镜头缩放）。
- `art: { "manifest": "glacier", "hidden": ["name", ...] }` 表示本关用原画当关卡：`LevelData` 读 `data/level_art/<manifest>.json`（`pnpm run level-art` 生成），把每层转成 `art_layer` 对象插在 `objects[]` 最前面——`id` 是去掉 `NN_` 前缀的图层名（`18_lift_g` → `lift_g`），`hidden` 里的图层初始隐藏且无碰撞，可用联动 reveal。
- 每个对象有 `type`，可选 `id`，坐标都是 `[x, y]`，颜色是 `[r, g, b]` 或 `"#rrggbb"`。各类型的必填字段、引用字段、所在图层见 `scripts/level_schema.gd`，字段到节点属性的映射见 `level_object_factory.gd`。
- `LevelMap` 先在场景树外生成所有节点并连接引用（浮箱挂到水域下），再整层加入场景树，保证各节点 `_ready` 时引用已就绪。
- 新增类型：`LevelSchema.TYPES` 登记 → 工厂加 `create`/`link` 分支 → 需要时在 `LevelData._validate_object` 加专属校验。

#### 联动 `links`

“当 `when` 发生 `event`，就对 `target` 执行 `do`”，其余字段是动作参数，`delay` 为延迟秒数：

```json
{ "when": "uncle", "event": "rescued", "do": "unblock", "target": "plaza", "weather": "snow" }
{ "when": "drainage_station", "event": "started", "do": "rescue", "target": "uncle", "delay": 0.5 }
{ "when": "cart", "event": "arrived", "do": "complete_level" }
```

- 对象发出 `level_event(event)` 信号，`LevelEvents` 按表调用目标的 `do_<动作>(link)`；没有 `target` 的是全局动作：`message`（text）、`warning`（text）、`dialogue`（path）、`focus`（pos、seconds）、`complete_level`。
- 所有对象（含没有 id 的）的 `level_event` 还会由 `LevelEvents.forward_object_events` 转发成 `GameState.object_event(type, event)`，音效按 `AudioCues.OBJECT_CUES` 查表，不需要写 links。
- 每种对象的事件、动作见 `LevelSchema.TYPES`（`events`、`actions`），常用的：

| 类型                                     | 事件                                                                                                                 | 动作                                                                        | 条件                                                          |
| ---------------------------------------- | -------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------- | ------------------------------------------------------------- |
| water                                    | deep / shallow / dry / frozen / raft_ashore；rising / draining / freezing / thawing / rafts_moving（变化开始的瞬间） | unblock、block、lower（by、clean）、set（level、frozen、polluted、seconds） | is: deep / shallow / dry / frozen / liquid / clean / polluted |
| lever                                    | pulled                                                                                                               | —                                                                           | is: pulled                                                    |
| drainage_station / pump                  | powering（点灯）/ started                                                                                            | —                                                                           | is: started                                                   |
| resident                                 | rescued                                                                                                              | rescue                                                                      | is: rescued                                                   |
| waterwheel                               | turning / gear_1 / gear_2 / gear_3                                                                                   | —                                                                           | gear: 1~3                                                     |
| field                                    | restored / flooded                                                                                                   | irrigate                                                                    | is: restored / dry / waterlogged                              |
| fan / dark_zone                          | started / lit                                                                                                        | —                                                                           | is: running / lit                                             |
| block / fog / ladder / weather_rule_area | —                                                                                                                    | reveal、hide / clear / enable / enable、disable                             | —                                                             |
| decor                                    | —                                                                                                                    | reveal、hide                                                                | —                                                             |
| elevator                                 | powered / riding                                                                                                     | wobble（未通电时抖动，通电自停）                                            | —                                                             |
| seed_cart / planting_spot                | departed、arrived / clearing（每清一块）、cleared、planted                                                           | —                                                                           | —                                                             |
| gondola                                  | departed / returning / arrived                                                                                       | —                                                                           | —                                                             |
| evacuee                                  | rescued / arrived                                                                                                    | rescue、evacuate                                                            | is: rescued / arrived                                         |
| passage                                  | —                                                                                                                    | enable、disable                                                             | —                                                             |
| weather_spot                             | rain / wind / snow / sun / refused                                                                                   | unblock、block                                                              | —                                                             |
| gauge                                    | —                                                                                                                    | —                                                                           | —                                                             |
| checkpoint                               | reached                                                                                                              | —                                                                           | —                                                             |
| telescope                                | —                                                                                                                    | —                                                                           | —                                                             |
| weir                                     | stage_1 / stage_2 / stage_3 / pressure_warning / collapsed / recovered / winch_turning / board_falling               | add_pressure、recover                                                       | stage: 1~3、is: collapsed / stable                            |
| glacier                                  | stage_1 / stage_2 / stage_3 / pressure_warning / collapsed / recovered                                               | advance（stage）、add_pressure                                              | stage: 1~3                                                    |
| art_layer                                | —                                                                                                                    | reveal、hide                                                                | —                                                             |
| npc                                      | —                                                                                                                    | reveal、hide、cheer（原地小跳循环）                                         | —                                                             |
| floe                                     | frozen                                                                                                               | —                                                                           | —                                                             |
| slide                                    | departed / stop_1~3 / arrived                                                                                        | resume                                                                      | —                                                             |

其他常用可选字段：water 的 `rapid`（急流，浅水也危险）、`freezing_rain`（冻雨，下雨直接结冰不涨水，状态栏追加「冻雨」）、`status_note`（状态栏附加说明）、`basin`（为 false 时不画池底深色底板，地形直接托底的关卡用）；decor/npc 的 `hidden`（初始隐藏，reveal 显现）；block 的 `invisible: true`（只要碰撞不绘制）；checkpoint 的 `flag: false`（不画自带小旗）；ladder 的 `texture`（路径换贴图，`""` 只爬不画）；planting_spot 的 `objective: true`（种下计入「种植」目标）。

`elevator` 的 `wheel` 可选：没有时供电 = `requires` 全部满足（不满足时按互动键由 Interactable 提示原因），第一次满足发 `powered`；`style: "farm" | "ice"`（ice 不画井筒钢缆顶梁和灯，平台用 `platform_texture`，ice 默认 `assets/levels/glacier/18_lift_g.png`）；`start_bottom: true` 初始停在井底；联动 `wobble` 让未通电的平台上下抖动，通电自停。

`floe` 是浮冰平台（`pos` = 顶面中点基准）：按 `sin(TAU*(t/period+phase))*amplitude` 上下浮动（默认宽 220 / 振幅 90 / 周期 2.4s），下雨冻住后停住发 `frozen`；其他天气按浮冰语义拒绝。`slide` 是滑降（`path` 世界坐标点列，`stops` 是停靠下标）：按 E 滑行，停靠时解锁输入但锁移动（`Player.is_move_locked`，此时允许不在地面施放），联动 `resume` 继续，终点发 `arrived`；可选 `companion` 贴图跟在身后，滑行中脚下画简易冰橇。

`evacuee` 的路线字段 `rescue_path` / `raft_rescue_path` / `evacuate_path` / `arrive_path` 都是世界坐标点列，两点间平走（匀速 220），有落差自动按抛物线跳（`WalkPath`）；某个点写成 `[x, y, "jump"]` 表示同高也强制跳（比如跳过一段水面）。`raft_rescue_path` 是木排解法的获救路线，由 rescue 联动写 `"route": "raft"` 选用（木排甲板高度与冰面不同，要分开写）。每个点都必须落在实际表面上（地形顶面、冰面或木排）。

`weather_spot` 是远程天气目标：选中范围（`pos`/`size`）本身不画任何东西；有 `view: [x, y, w, h]` 时特效落在 view 顶边，施放成功镜头切到 view 中心停 3 秒再回来（特效等镜头补间 `Level.FOCUS_PAN_SECONDS` 到位后才生成；view 焦点先于联动入队，涨到 5 格时先看原因再看溃泄）；没有 view 时不切镜头，特效落在自身范围顶边并立即生成。`weather_spot` 支持 `requires`：施放先查 accepts 再查前置，不满足发 `refused` 事件并拒绝。`telescope` 是望远镜：`spot`（引用带 view 的 weather_spot）和 `view: [x, y]` 二选一，可选 `zoom`（看的时候拉远）和 `name`（动作名「望远镜：name」）：按 E 镜头切到目标一直看、再按 E 返回，看的时候小猫锁输入不能动也不能施放（`GameState.lookout_started/ended`，Level 把镜头锁在世界坐标上）。`ridge` 是无碰撞的远山剪影（background 层）：必填 `points` 多边形，可选 `color` 和 `snow_y`（该 y 以上用 `Geometry2D.intersect_polygons` 截出积雪带）。

`glacier` 是冰川水压节点（不可见，`pos` 只是挂载点）：规则在 `scripts/glacier_rules.gd`——联动 `advance`（`stage`）按序解锁 1→2→3，每次解锁压力重置到该 stage 的安全基准 `BASELINE`；`add_pressure` 涨压（3 秒冷却），4 格发 `pressure_warning`、5 格 `collapsed` 并 `GameState.request_shake`（镜头震动 + HUD 闪红），2 秒后小猫回检查点、压力回基准发 `recovered`，已解锁的保留。gauge 的 `source` 可引用 `weir` 或 `glacier`（鸭子类型：`pressure_changed` 信号 + `pressure` 属性）；HUD 水尺标签由 `GameState.set_gauge` 的第三个参数定（堰「水尺」、冰川「水压」）。镜头支持 zoom：`request_focus` / `lookout_started` / 全局动作 `focus` / `intro_focus` 第 4 个元素都可带 zoom，补间期间 offset 和 zoom 并行，看完回 1；震动（`request_shake`）的随机偏移量单独叠加在基准 offset 上，不和 focus 补间互踩（`_camera_base` 已按 zoom 换算）。

#### 前置条件 `requires`

`[{ "target": id, 条件: 取值, "hint": 可选 }]`，全部满足才算满足。支持的对象：lever、elevator、ladder、seed_cart、evacuee、passage（按 E 时检查）、drainage_station、pump（满足后自动启动）。没满足时按目标对象的状态自动生成提示（如“排水槽里的水还不够，再下一场雨”），`hint` 可覆盖。

所有联动和条件都在 `LevelData.validate()` 里校验：引用、事件名、动作名、必填参数、条件取值。

### 5.6 三级活动堰与溃泄（第三关）

规则在 `scripts/weir_rules.gd`（`WeirRules`，纯函数），节点在 `scenes/props/weir.gd`：

- 三块堰板必须按下 → 中 → 上的顺序在操作台放倒；风转动绞盘循环选择。
- `confirm`：选中已放倒的 → ALREADY_LOWERED；选中当前段 → LOWERED（stage+1，stage 3 时压力清零，否则 −1，并记入 `stable_pressure`）；选中更上游的 → COLLAPSE。
- `add_pressure`（联动下雨、融雪、深水事件）：+1；到 4 格 WARNING，到 5 格 COLLAPSE；溃泄中或 stage 3 后 IGNORED。
- 溃泄后按小猫**到过的最大 x** 选最远的安全点（`safe_points[].from_x`），把小猫送过去、设为检查点并启用对应应急便道（`passage`，单向去下游 F）。
- 恢复：F 河湾变浅（`shallow`）联动 `recover`，压力回到 `stable_pressure`、已放倒的保留，便道关闭并把小猫送回起点。冰堰的实现是 collapse 时 block 河湾日照、冻住小坝后 unblock，逼玩家先筑冰堰再退水。
- 堰区地形（G–J）：三块板立在各自台阶的下游边缘——下段在 step_g1 西缘、中段在 step_g2 西缘、上段在 step_g3 东缘；第 1、2 级台阶顶上各有 60 深浅池 `basin_1`/`basin_2`（level 1，被板挡住）；堰塞湖西缘（x6620）直接顶到上段板，`bank_j` 降为湖床暗坎（顶面 −50），湖底台阶 step_i1..i3 是护送路线，stage 3 泄洪后露出。跌水潭 `pool` 只占台阶下游真正的潭（6000–6200），不画在台阶上。
- 放倒演出：`confirm` 先 `request_focus(堰板中心, BOARD_FOCUS_SECONDS=3.0)` 再发 `stage_k`，联动的「后果」镜头排在看板镜头之后；板角度 0→−80° 补间 0.8s（镜头补间 `Level.FOCUS_PAN_SECONDS`=0.4 到位后开始），水帘随后 0.5s 淡入；三块板的标签用 Label 子节点（Web 上 `draw_string` 没有中文字形）。每块放倒的板持续一道水帘：湖→basin_2→basin_1→跌水潭，上段放倒后连成整条阶梯瀑布。`LOWER_SECONDS`=7.0 的忙碌期覆盖整段演出。
- stage 联动 delay 的算法：后果 focus 的 `delay` = 0.4（看板补间）+ 3.0（看板停留）= 3.4；水位 `set` 的 `delay` = 3.4 + 0.4（后果镜头补间）= 3.8，使水位变化在镜头到位后才开始；`seconds` 控制补间时长（stage_1 河湾/basin_1 各 2s、stage_3 湖 2.5s）；`message` 的 `delay` 对齐后果画面（3.9）；stage_2 的 `foam_g` reveal 对齐中段水帘出现（≈0.4+0.8+0.5→2.0），`ledge_h` reveal 对齐其短镜头到位（3.8）。
- 每放倒一块板泄掉它挡的池：stage_1 `basin_1`→0（河湾同步退到 1）、stage_2 `basin_2`→0、stage_3 **堰塞湖 2→1**（不放干，湖床台阶露出），basin 在溃泄/恢复时都不变。
- stage 3 后对 river/sandbar/rapids/bay/dam/pool/lake/basin_1/basin_2 屏蔽雨、对 lake_mouth/snowline 屏蔽雨/日照（reason 统一「三段堰板都放倒了，水存不住……」），下游不再蓄水。`block`/`unblock` 实现在 `WeatherTarget` 基类，所有天气目标通用。
- 教学：E 检查点（`checkpoint_e`）首次激活发 `reached` → 镜头看堰板 3s → 播 `level_03_weir.json` 对白；对白 delay 4.0 等镜头播完。HUD 在选中绞盘时显示 `WeirPanel` 阶梯示意图（下/中/上 由低到高、湖右上河湾左下、选中板白框、溃泄红闪）。

### 5.7 存档（`scripts/save_game.gd`）

只存下次该从哪一关开始，不存关内进度。`ConfigFile` 写 `user://save.cfg`（section `progress` / key `level_id`）；Web 版 `user://` 由引擎落在 IndexedDB，写完不需要额外处理。

- 写入：进关卡 `Level._ready` 存当前 id；通关 `_on_level_completed` 存下一关 id，最后一关通关则删除存档。
- 读取：标题页 `load_level_id()` 非空时显示「继续游戏 · <chapter>」（id 不在目录里视同无存档）；测试可把 `SaveGame.path` 指到别的文件，避免碰真实存档。

## 6. 对白数据

`game/data/dialogue/*.json`，由 `DialogueBox` 播放：

| type        | 字段                                                         | 说明                                                 |
| ----------- | ------------------------------------------------------------ | ---------------------------------------------------- |
| `narration` | `text`                                                       | 旁白，无说话人                                       |
| `line`      | `speaker`（`ilda`/`cat`/`system`/`farmer`/`family`）, `text` | 对白                                                 |
| `choice`    | `text`, `options[{label, next}]`                             | 选项，`next` 跳到对应 `id`                           |
| `goto`      | `target`                                                     | 跳转                                                 |
| `event`     | `name`, `wait?`, `on_skip?`                                  | 发出 `event_triggered`；`on_skip` 为真时跳过也会触发 |

任意行可带 `id`。导出预设的 `include_filter` 已加入 `data/*.json`（非资源文件默认不会打包）。

新增中文文案后要跑 `pnpm run fonts` 重新生成字体子集，否则 Web 版会缺字。

## 7. 资源管线

`pnpm run sprites` → `tools/src/build-sprites.ts`：

1. 读取 `art/cat/*.png`
2. 对同一套动画帧（walk/jump/cast/dead）计算**所有帧非透明区域的并集**，统一裁切，保证帧间对齐不抖动
3. 缩放到目标高度（小猫游戏内约 220px 高，按 1.5 倍存 ≈ 330px，兼顾清晰与体积）
4. 输出 PNG 到 `game/assets/sprites/cat/`，命名规范化（如 `cat_jump_01.png.png` → `jump_01.png`）
5. 单张图（立绘、NPC、UI）裁掉透明边后按最长边缩放，尺寸约为游戏内最大显示尺寸的 1.5 倍（见 `SINGLE_IMAGES` 注释）

缩放参数集中在一个配置对象里，美术换图后重跑即可。

纹理导入默认用 **Lossy（WebP，质量 0.8）**（`project.godot` 的 `importer_defaults`），水彩画风看不出差别，体积约为无损的 1/7。代码里按“显示尺寸 / 贴图尺寸”计算缩放，不写死缩放系数，换分辨率不影响画面。

`pnpm run fonts` → `tools/src/build-font.ts`：扫描 `game/` 下 `.gd`/`.tscn`/`.json` 用到的字符（`characters.ts` 的 `collectProjectCharacters`），从 `art/fonts/LXGWWenKai-Medium.ttf`（霞鹜文楷，OFL）生成子集 `game/assets/fonts/ui_font.ttf`（约 380KB），并设为项目默认字体。Godot 默认字体没有 CJK，Web 上也没有系统字体可回退。字符清单同时写到 `ui_font_chars.txt`，`font-coverage.test.ts` 断言项目字符全在清单里——忘跑 fonts 会直接在测试里报出来。

图标用 Phosphor（fill 风格）SVG，`currentColor` 替换为白色后由代码着色。

音频（ElevenLabs 生成，清单在 `tools/src/audio/catalog.ts`）：

1. `pnpm run audio:generate` 调 ElevenLabs（音效 `eleven_text_to_sound_v3`、音乐 `music_v2_5` 纯器乐），原始 mp3 存 `art/audio/<目录>/<id>.mp3`（LFS）。只生成缺失或请求参数变了的条目；`--dry-run` 只列清单和额度，`--only a,b --force` 重做。每次生成记进 `tools/audio-ledger.json`，累计超过 `CREDIT_BUDGET` 前拒绝运行。密钥读仓库根目录 `.env` 的 `ELEVENLAB_API_KEY`。
2. `pnpm run audio`（需要 `brew install ffmpeg vorbis-tools`）处理成 `game/assets/audio/<目录>/<id>.ogg`：音效去首尾静音、转单声道；音乐按 RMS 找正文（去掉前奏静音和结尾淡出），尾部 3s 与开头等功率交叉淡化成无缝循环；环境音保持接口生成的无缝循环。再按目录归一化响度（music -18 / ambience -22 / sfx -16 LUFS，峰值不超过 -1dBFS，`gainDb` 单独微调），`oggenc` 编码（音乐约 96kbps）。不调接口，可以反复跑。
3. 目录决定播放方式：`music/`、`ambience/` 循环（代码里设 `loop`），`sfx/` 单次。

`pnpm run backgrounds` → `tools/src/build-backgrounds.ts`：把 `art/backgrounds/<name>/` 的分层原画裁切拼成贴图并生成 `game/data/backdrops/<name>.json`（画布尺寸、horizonY、各层图）。关卡 `backdrop.layers[]` 每层可配 `scroll`（跟随镜头比例）、`tiled`（横向平铺）、`modulate`（叠色，远山用淡色半透明避免和地形同色）。

## 8. 测试

| 范围                                                                      | 工具         | 命令                                                                                |
| ------------------------------------------------------------------------- | ------------ | ----------------------------------------------------------------------------------- |
| `WaterRules` / `FarmRules` 全状态 × 全天气                                | GUT          | `pnpm run test:game`（= `godot --headless --path game -s addons/gut/gut_cmdln.gd`） |
| WaterZone 浮箱/风/结冰/施放锁、排水开关联动                               | GUT          | 同上                                                                                |
| 关卡数据校验（所有关卡 + 坏数据用例）                                     | GUT          | 同上（`test_level_data.gd`）                                                        |
| 每关按解法回放能通关                                                      | GUT          | 同上（`test_level_solutions.gd`，解法在 `tests/solutions/<id>.json`）               |
| tools 脚本                                                                | vitest       | `pnpm run test:tools`                                                               |
| 音频映射表 ↔ schema / 对白 / 文件、AudioDirector、MusicDeck、Web 外置路径 | GUT          | 同上（`test_audio_*.gd`、`test_music_deck.gd`、`test_streamed_audio.gd`）           |
| 画面与流程                                                                | 截图脚本     | 见下                                                                                |
| 关卡可通关性                                                              | 人工试玩清单 | 见 PRD 7.3                                                                          |

修 bug 时先写能复现的 GUT 用例（遵循 AGENTS.md）。

解法回放的步骤格式见 `tests/level_script_runner.gd` 顶部注释：`teleport`、`cast`、`interact`、`walk`、`wait`、`advance`（推进对白）以及 `expect_water` / `expect_field` / `expect_prop` / `expect_player` / `expect`。它用传送跳过移动，验证不了跳跃可达性，可达性用下面的截图脚本按真实按键检查。

截图脚本 `game/tests/capture.gd` 按物理帧执行脚本化操作（传送、切天气、施放、按键）并截图，用于不开编辑器检查画面（macOS 上要加 `--always-on-top`，否则窗口被遮挡后不再渲染，截图全是同一帧）：

```bash
godot --path game --always-on-top --resolution 1280x720 -s res://tests/capture.gd -- res://scenes/levels/level.tscn /tmp/cap level [level_id]
```

场景：`level`（第一关主流程）、`finale`（救援与通关）、`stairs` / `garden`（第一关台阶与支路的真实跳跃）、`farm`（第二关各区域）、`farm_moves`（第二关关键跳跃）、`valley`（第三关各区域）、`valley_moves`（第三关关键跳跃）、`weir` / `weir_stages` / `weir_walk`（第三关活动堰演出、四态对比、stage_3 后 E→水文站真实移动）、`prologue`（序章）。

## 9. 代码规范补充（GDScript）

GDScript 遵循 [官方风格指南](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_styleguide.html)，**与 AGENTS.md 的 TS 规范有两处不同**：

- 函数和变量使用 `snake_case`（GDScript 和引擎 API 的惯例），类名 `PascalCase`，常量 `UPPER_SNAKE_CASE`。
- 文件和目录使用 `snake_case`（Godot 官方建议，避免大小写不敏感的文件系统和导出后 PCK 路径出问题）。

其余遵循 AGENTS.md：全部写静态类型（`var level: int`、`func apply(weather: Weather) -> WeatherResult`），单文件不超过 400 行，用信号解耦。

## 10. 构建与发布

| 目标    | 预设名            | 输出                                 |
| ------- | ----------------- | ------------------------------------ |
| Web     | `Web`             | `build/web/index.html`               |
| Windows | `Windows Desktop` | `build/windows/`                     |
| macOS   | `macOS`           | `build/macos/`（未签名，jam 可接受） |

- `pnpm run export:web` 导出 Web；`pnpm run serve:web` 在 <http://localhost:8060> 本地试玩（单线程导出，不需要 COOP/COEP 头）。
- **导出开关（`addons/build_flags/`）**：编辑器插件在导出时读环境变量注入 custom feature，运行时用 `BuildFlags`（`scripts/build_flags.gd`）判断。`WEATHER_SHIFT_LEVEL_SELECT` 为 `0`/`false` 时不带 `level_select` feature（标题页「选关」隐藏），否则默认带上；编辑器里运行始终视为开启。发布用的 CI 导出步骤透传仓库变量 `vars.WEATHER_SHIFT_LEVEL_SELECT`，正式发布前在仓库 Settings → Variables 里设为 `0`。编辑器脚本不打包，已加进各 preset 的 `exclude_filter`。
- **Web 音乐按需下载**：同一个插件在 Web 导出时把 `assets/audio/music/*.ogg` 从 `index.pck` 里 `skip()` 掉，原样写到导出目录的 `audio/music/`（`StreamedAudio`）。运行时包里没有这首就用 HTTPRequest 下载 `audio/music/<id>.ogg?v=<版本>`（相对 `location.href`），`AudioStreamOggVorbis.load_from_buffer` 后播放。标题页只下载标题曲和要进的那一关，进关后预取下一关。音效和雨声约 0.9MB 留在包里。桌面包照常打包。
- 当前体积（三关，2026-11-22）：`index.pck` ≈ 3.2MB（贴图约 3MB，已是 WebP，gzip 基本压不动；字体约 420KB），`index.wasm` ≈ 10MB（原始 39MB，引擎本体）。Pages 和 itch.io 都会 gzip。
- GitHub Pages：`.github/workflows/deploy-pages.yml`，push 到 master 时安装 Godot → 跑 GUT → 导出 Web → 部署到 <https://meathill.github.io/gamejam-switch/>。导出模板只解压 Web 两个文件并用 actions/cache 缓存；`index.pck` 改名为 `index-<sha>.pck` 防缓存；checkout 不拉 LFS（CI 不需要原画）。
- itch.io 包：`.github/workflows/release-itch.yml`，只在推送 `v*` tag 时运行：先检查 tag 和 `project.godot` 的 `config/version` 一致（`v0.2.0` ↔ `"0.2.0"`），再跑 GUT、导出 Web、`index.pck` 改名为 `index-<tag>.pck`，打成根目录带 `index.html` 的 `weather-shift-web-<tag>.zip` 挂到同名 GitHub Release（重跑时覆盖附件）。选关开关同样读 `vars.WEATHER_SHIFT_LEVEL_SELECT`。
- itch.io：`butler push build/web <user>/<game>:html5`。
- Linux 预设尚未添加，需要时在编辑器里加。

## 11. 环境准备

```bash
brew install --cask godot   # 4.7.2，提供 godot CLI
brew install git-lfs && git lfs install
pnpm install
```

- 导出模板：编辑器 _Manage Export Templates_ 下载，或手动把 `Godot_v4.7.2-stable_export_templates.tpz` 解压到 `~/Library/Application Support/Godot/export_templates/4.7.2.stable/`（约 1.2GB）。
- `butler` 需从 itch.io 官方下载（Homebrew 里的 `butler` 是另一个同名 macOS 软件，不要装错）。

## 12. 风险

| 风险                       | 应对                                                                  |
| -------------------------- | --------------------------------------------------------------------- |
| Web 包体积过大（水彩大图） | 资源管线强制缩放；纹理导入用 Lossy/WebP；控制总包 < 50MB              |
| 移动端浏览器性能           | 不作为目标；粒子数量设上限                                            |
| 规则与表现不同步导致卡关   | 规则纯函数 + 测试；Tween 期间锁定施放；R 键随时重开                   |
| 关卡设计未定稿             | 灰盒 + 关卡 JSON 数据，改设计只改数据；数据校验与解法回放测试兜住改错 |
