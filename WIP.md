# WIP：ElevenLabs 音乐音效 + AudioDirector

额度上限 100k credits（team 账户 creator 档，本周期剩 135k，12-21 重置，不允许超额）。

- [x] 1. `.env` 进 `.gitignore`（从未被跟踪）；装 `vorbis-tools`
- [ ] 2. 清单 + 生成脚本 + 额度护栏（vitest）
- [ ] 3. 生成音效、雨声、`title` 试样（先校准费率）
- [ ] 4. 后处理管线 `pnpm run audio`（裁静音 / 响度 / 循环淡化 / oggenc）
- [ ] 5. AudioDirector 骨架 + 天气音效（GUT）
- [ ] 6. 机关音效：`LevelMap` 转发 `object_event`，补缺失事件
- [ ] 7. 角色、目标、对白、UI 音效
- [ ] 8. 雨声跟随雨幕
- [ ] 9. 其余 5 条音乐（等用户确认 `title` 风格）
- [ ] 10. MusicDeck：交叉淡化、重开不断、通关短曲、暂停压低
- [ ] 11. Web 按需加载：导出插件外置 `music/`，HTTPRequest + `load_from_buffer`
- [ ] 12. 试听验收、重做、文档收尾
