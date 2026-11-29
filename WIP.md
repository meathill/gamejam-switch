# WIP

## 第四关「冰川源头」（level_04）

原画即关卡：世界坐标 = 原画像素 × 1.5（5120×2880 → 7680×4320），
地形碰撞由 `pnpm run level-art`（tools/src/build-level-art.ts）从图层 alpha 生成。

- [x] 阶段 1：美术管线 + 关卡骨架
  - [x] 原画入库 `art/backgrounds/glacier/`（34 层整幅 + `00_reference.png` 合成预览）、守望人立绘入库 `art/npc/`
  - [x] 远景：`build-backgrounds.ts` 加 glacier → `data/backdrops/glacier.json`
  - [x] `build-level-art.ts`：裁切切块（≤4096）+ alpha 碰撞多边形（marching squares + RDP）→ `data/level_art/glacier.json`
  - [x] `art_layer` 对象类型（贴图块 + CollisionPolygon2D + reveal/hide），LevelData 读 `art.manifest` 把图层对象插到 objects 前面
  - [x] `level_04.json` 骨架（临时 resident 守望人 + goal）+ 临时解法 `tests/solutions/level_04.json`
  - [x] capture.gd 加 `glacier` 场景巡点截图（/tmp/level04_shots）
- [x] 阶段 2：通用机制
  - [x] `GlacierRules`（纯函数）+ `glacier` 节点：按序解锁 stage_1~3、涨压冷却、满压溃冲（震动+闪红+回检查点）
  - [x] 水尺通用化：`set_gauge(value, max, label)`，gauge 引用字段 `weir` → `source`（weir / glacier）
  - [x] 冻雨：`WaterRules.apply` 加 `freezing_rain`（下雨结冰不涨水），water `freezing_rain` 字段
  - [x] `weather_spot`：`view` 可选（无 view 不切镜头）、`requires` + `refused` 事件
  - [x] 镜头：focus/lookout/intro_focus/全局 focus 支持 zoom；`request_shake` 震动 + HUD 闪红
  - [x] telescope：`view`/`zoom`/`name`，spot 与 view 二选一（校验）
  - [x] elevator：`wheel` 可选（requires 供电 + powered 事件）、`style`/`platform_texture`/`start_bottom`/`wobble`
  - [x] ladder `texture`、npc hide/reveal/cheer + `hidden`、player `is_move_locked`
  - [x] `floe` 浮冰（WeatherTarget）、`slide` 滑降 + `polyline.gd` 弧长工具
  - [x] 对话系统登记 `watcher` 说话人（对白文件已在 `data/dialogue/level_04_*.json`）
  - [x] 小修：art_layer 去 `NN_` 前缀 id、block `invisible`、checkpoint `flag`
- [ ] 阶段 3：关卡数据 + 解法
  - 按区域（S/A 营地凉亭、B 竖井、C 冰屋、E 闸门、I/K 水文站冰瀑、H 细线路、L 升降梯）铺正式机关和 links
  - 替换临时 resident/goal 和解法；`complete_text` 写正式文案
- [ ] 阶段 4：对白文档
