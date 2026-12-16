# DEV_NOTE

## 决策

- **版本号只写在 `game/project.godot` 的 `application/config/version`**：标题页右下角显示 `v<版本>`，发版时只改这一处（semver，玩法/内容更新升 minor，修 bug 升 patch）。
- **GDScript 而不是 C#**：Godot 4 的 C# 项目不能导出 Web（截至 4.7.2），Web 是 jam 评审主渠道。
- **Compatibility 渲染器 + 单线程 Web 导出**：Web 只支持 WebGL2；单线程不需要 COOP/COEP 头，itch.io 兼容最好。
- **污染水不能结冰**：否则广场和浮箱水道都能被雪直接绕过，排水站和风失去意义。规则表见 TECH_SPEC 5.3。
- **深水水面与地面齐平**：低 20px 时冰面边缘会形成角色跨不过去的台阶。
- **固定 16:9 横屏**：`aspect=expand` 在竖屏下会把视口拉高，字挤在下方变得很小。改为 `keep` 加黑边；Web 竖屏用 CSS（`body::after` + `@media (orientation: portrait)`）盖一层提示，比在 Godot 里画更清晰，也不用等引擎加载。headless Chrome 截图有约 500px 的最小窗口宽度，390px 宽的截图会被裁切，看起来像没居中。
- **触屏用左右按钮而不是虚拟摇杆**：动作性不强，按钮更准；`TouchScreenButton` 原生支持多点触控和 `action`，会同时调用 `Input.action_press` 并推送 `InputEventAction`，轮询和 `_unhandled_input` 两种写法都能收到。
- **贴图用 Lossy 导入 + 按显示尺寸 1.5 倍出图**：贴图导入体积从 1.75MB 降到 240KB，游戏包 gzip 后从 1.8MB 降到 0.58MB。加载大头是引擎 wasm（gzip 后约 10MB），要再降只能自编译裁剪模块的导出模板，jam 阶段不做。
- **输入映射写在代码里**（`scripts/input_bindings.gd`），不写进 project.godot，便于 review。
- **HUD/对话框/暂停菜单用代码构建**，不手写 Control 布局的 .tscn。
- **关卡用 JSON 数据而不是 .tscn**（`data/levels/`）：方便写校验和解法回放测试、策划不开 Godot 也能改、AI 能直接读写和 diff。代价是编辑器里不能拖拽改图，只能改 JSON 后在 `LevelMap` 上点“重新加载关卡数据”预览。迁移时先原样转换并截图对比，再改布局。
- **解法回放用传送 + 施放 + 断言**（`tests/solutions/`），稳定但验证不了跳跃可达性；可达性用 `capture.gd` 的真实按键场景检查。
- **机关联动全部写在关卡数据里**（`links` + `requires`，临时决策，关卡设计变化时再迭代）：代码只提供每种对象的事件、动作和条件，以及“不满足时提示还差什么”的默认文案。刻意不支持表达式、变量和分支，避免配置变成另一套难调试的代码。组合现有事件和动作不用改代码，只有全新的动作才要加 `do_<动作>()`。
- **第二关的拉杆同时接上排水泵动力**：否则玩家能不下井直接把水车 1→2→3，跳过整个地下流程。
- **检查点改为“最近经过的”**（原来是“x 最大的”）：第二关地下是往左走的。
- **吊斗只在小猫站进去时风才有效**：否则空斗先跑走，人就被困在对岸回不来了。
- **溃泄安全点按到过的最大 x 判定**（`safe_points[].from_x`）：溃泄是不可回头的剧情惩罚，要保证落点是玩家实际走过的地方。
- **溃泄恢复用 F 河湾 shallow 联动 recover**：修堰动作=“去下游退水”，用现有水位事件而不是新机制；冰堰用 block/unblock 河湾日照实现，冻住小坝才允许日照。
- **原画描边地形的"壳下空间"要按小猫真实身高验可达**：第四关台阶是 ~27px 薄壳、底沿离湖面只有 ~130px，小猫碰撞体 80×170 进不去，浮冰→台阶怎么跳都封死；最后改在立面挂 `lake_ladder` 收尾。解法回放靠传送发现不了这类问题，必须用 capture.gd 的真实按键场景（glacier_reach）验。
- **浮动平台冻结要锁到固定高度而不是当前相位**：浮冰按当前波相冻结可能冻在水下（站上去=落水），且不可解冻会造成软锁；冻住时补间到 FROZEN_Y（水线上方固定高度）。
- **NPC 沿固定点列补间行走，不走物理**：撤离路线穿过水域和台阶，物理寻路的成本远超收益。
- **water `basin: false` 用于地形块直接托底的关卡**（第三关）：默认画的深色底板是给没有地形托底的池子用的，和土层重叠时会露出一截悬空深色块。
- **发布开关用导出插件注入 custom feature，不用运行时环境变量**：Web 运行时读不到环境变量，所以 `addons/build_flags` 在导出这一刻把 `WEATHER_SHIFT_LEVEL_SELECT` 固化成 `level_select` feature。默认开启（内部调试方便）。开关写死在 workflow 里，不用仓库变量：Pages（内部试玩）不设，保留选关；itch 包（`release-itch.yml`）固定设 `0`。
- **音频全部用 ElevenLabs 生成，清单即代码**（`tools/src/audio/catalog.ts`）：prompt、时长、后处理参数都在清单里，改了只重新生成变化的条目；原始 mp3 进 LFS，调响度 / 循环只重跑 `pnpm run audio`，不花额度。额度上限 `CREDIT_BUDGET` 写死在代码里（团队账户，2026-12 定为 100k），没有命令行参数可以绕过。
- **格式统一 OGG Vorbis**：Godot 循环播放 ogg 无缝；ElevenLabs 只给 mp3，mp3 在 Godot 里循环接缝可能有空隙。Homebrew 的 ffmpeg 没带 libvorbis，所以用 `oggenc` 编码。
- **音乐的无缝循环在离线做，不在运行时做**：Music v2.5 即使写了 "no intro, no ending" 仍会淡入淡出。`pnpm run audio` 按 0.5s RMS 去掉开头低于中位数 12dB、结尾低于 8dB 的部分，再把尾部 3s 和开头等功率交叉淡化。运行时只是一个 `loop = true` 的播放器。
- **音效挂点只用一条通道**：所有关卡对象的 `level_event` 由 `LevelEvents.forward_object_events` 转发成 `GameState.object_event(type, event)`，`AudioCues.OBJECT_CUES` 查表出声。机关缺"开始变化"的瞬间（结冰、涨水、浮箱移动、堰板倒下……）就补成 level_event 并写进 LevelSchema，不另开音效专用信号；`test_audio_cues.gd` 检查表里每个 type:event 都在 schema 里。
- **AudioDirector 用 `node_added` 自动发现 Player / DialogueBox / TitleCard / RainOverlay / 按钮**：这些节点都是各场景 `new()` 出来的，不改它们的创建代码就能接上声音；它们只新增了几个只给音效用的信号。
- **Web 版背景音乐外置、按需下载**：`load()` 代替 `preload` 只省内存，Web 启动时还是整包下载 `index.pck`。导出插件把 `music/` 从包里拿掉放在 `index.html` 旁边，`MusicDeck` 发现包里没有就 HTTPRequest 下载。标题页只下 title + 将要进的那关，进关预取下一关（headless Chrome 实测按此顺序请求）。桌面包不受影响。
- **音量设置单独存 `user://settings.cfg`**：通关存档打完最后一关会被清掉，设置不能跟着丢。总线音量 = 混音平衡（`AudioCues.BUS_VOLUMES`）+ 玩家设置 + 音乐压低，都由 `AudioDirector._apply_bus` 算；设置为 0 时直接 mute。
- **存档只记关卡 id，不存关内进度**：关卡短、关内状态多（水位/机关/撤离），恢复成本高；刷新后从当关开头重打损失可接受。Web 的 user:// 落在 IndexedDB。

## Godot 踩坑

- GUT 里 `get_tree().current_scene` 是 null，节点不要把东西挂到 current_scene 上（施放特效改挂到目标的父节点）。
- macOS 上截图脚本要加 `--always-on-top`：窗口被其他窗口遮住后不再渲染，截出来全是同一帧。
- `@tool` 脚本在编辑器里用到的纯逻辑类（`LevelData`、`LevelObjectFactory` 等）也要标 `@tool`，否则在编辑器里是占位实例，代码不执行。
- `-s` 运行的脚本（如 `tests/capture.gd`）编译时 autoload 还没注册：不能直接写 `GameState`，也不能引用依赖 autoload 的 `class_name`（会连带编译失败）。用 `root.get_node("GameState")` 和 `Node.call()`。
- `SceneTree._process` 的帧数不等于时间：渲染不锁帧时一帧远小于 1/60 秒。脚本化测试要用 `_physics_process` 计时。
- 协程（函数里有 `await`）不 `await` 调用时拿不到返回值。需要返回值的逻辑先同步算完，动画放进单独的协程里“发射后不管”。堰的 `_cast` 就踩过这个坑：`cast_weather()` 同步返回 `_cast()` 的结果，里面有 await 时调用方拿到的是 null。
- 子节点 `_ready` 先于父节点：关卡里居民在 `_ready` 注册，所以关卡状态要在根节点的 `_enter_tree` 里重置。
- 子节点默认绘制在父节点 `_draw` 之上；要当背景用的子节点设 `show_behind_parent = true`。
- `@tool` 脚本在编辑器里 `add_child` 的节点没有 owner，不会被保存进场景，可以放心生成碰撞体/Label 用于预览；只在运行时需要的逻辑用 `Engine.is_editor_hint()` 挡住。
- 非资源文件（`.json`）默认不进导出包，要在导出预设 `include_filter` 里加。
- Godot 默认字体没有 CJK，桌面靠系统字体回退，Web 上会全是方块。必须打包中文字体。
- 隐藏的 `TouchScreenButton`（自身或祖先 `visible = false`）不处理触摸，可以直接用可见性控制按键是否可用。
- 暂停时 `TouchScreenButton` 也停止处理，所以暂停菜单里必须有“继续”按钮，不能只靠暂停键恢复。
- 改 `project.godot` 的自定义字体后，第一次 `--import` 会报找不到字体（还没导入），再跑一次即可。
- 测试或脚本退出时还有 `AudioStreamPlayer` 在播（包括 `max_polyphony` 的声部），会报 "ObjectDB instances were leaked / resources still in use"。测试里播过的声音要等它播完或 stop 后再结束。
- **Web 上不能用 `AudioServer.add_bus()`**（4.7.2）：它把位置 -1 传给 JS 的 `Bus.addAt(-1)`，`splice(-2)` 把新总线插到了 JS 数组的 Master 前面，C++ 和 JS 的总线下标错位；之后 `set_bus_send(1, "Master")` 在 JS 里变成 Master 发送到新总线，两条总线成环、和 destination 断开，**整个游戏没有任何声音**，桌面版和 headless 测试都正常。改用 `AudioServer.bus_count += 1` 追加（JS 走 `Bus.setCount`，顺序正确）。`test_audio_settings.gd` 禁止项目里出现 `add_bus(`。
- 验证 Web 声音：headless Chrome 注入脚本包一层 `AudioContext`，把连到 destination 的节点同时接一个 AnalyserNode，读输出 RMS；`--autoplay-policy` 不加，点一下画布才会 resume。
- GUT 的 `-gtest=` 会叠加 `.gutconfig.json` 的 dirs，跑单个文件要再加 `-gconfig=`。
- `EditorExportPlugin._export_file()` 收到的是源路径（`res://…/x.ogg`），`skip()` 会连同导入产物一起排除；`_export_begin` 的 path 可能是相对工程目录的。

## 环境

- 导出模板 1.2GB，从 GitHub 下载经常卡住：用 `curl -C -` 断点续传 + `--speed-limit` 自动重试。
- `git lfs install` 会改全局 git config，需要开发者自己执行一次。未安装时可临时用 `git -c filter.lfs.clean="git-lfs clean -- %f" -c filter.lfs.process="git-lfs filter-process" -c filter.lfs.required=true add art`，push 前先 `git lfs push --all origin`（没有 pre-push hook，GitHub 会拒绝缺 LFS 对象的 push）。
- GitHub Pages 对所有静态文件返回 `Cache-Control: max-age=600`，F5 只会重新验证 HTML，`index.pck` 仍可能走缓存，看到旧版本。CI 里把它改名为 `index-<sha>.pck` 并在 `GODOT_CONFIG` 写入 `mainPack`（Godot 引擎加载器原生支持这个配置）。
- `actions/deploy-pages` 偶尔长时间停在 `syncing_files`（Pages 拥堵，与站点大小无关），超时已放宽到 30 分钟。
- ElevenLabs：音效接口在响应头 `character-cost` 返回实际扣费（实测约 11 credits/秒，文档写 40/秒）；音乐接口不返回这个头，订阅接口的 `character_count` 要 30～60 秒后才更新（实测 music_v2_5 约 13.8 credits/秒）。网络中断的请求没有扣费。
- 本机 Homebrew 的 Godot 可能比 CI 新（CI 固定 4.7.2）：导出需要同版本模板，本地验证导出用 4.7.2 的可执行文件。
- headless Chrome 新版关掉了 `/json/list`，CDP 要连日志里打印的浏览器级 `ws://…/devtools/browser/…`，再 `Target.attachToTarget({flatten: true})`。
- GitHub Pages 需要在仓库设置里把 Source 设为 GitHub Actions（或 `gh api -X POST repos/<owner>/<repo>/pages -f build_type=workflow`）。
