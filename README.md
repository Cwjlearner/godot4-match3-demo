# 消消乐项目（Match-3 Demo）

基于 Godot 4.6 + GDScript 的三消 Demo：数据驱动、逻辑/表现分层，含任务目标、四种特殊方块、组合技、天气特效、交互引导与中/英本地化。

## 功能速览

- 8×9 棋盘、4 色普通方块 + 固定任务方块（目标数由关卡配置驱动）；
- 点击/拖拽交换、三消及以上消除、流水下落、连锁；
- 特殊方块：大炸弹 / 螺旋桨 / 横排炸弹 / 竖列炸弹（双击或交换触发，AOE 链式引爆，螺旋桨 × 行列炸弹组合技）；
- 天气特效（雪/雨/花，F1/F2/F3 或设置面板切换）；
- 任务消除飞向 HUD 的粒子反馈、连击大字、进度条三色渐变；
- 首次进入新手引导 + 设置面板（教程 / 新手引导 / 天气 / 语言 / 退出）；
- 本地化：中文 / English。

## 运行

- 引擎：Godot 4.6（本项目使用 4.6.2 mono，GL Compatibility 渲染器）；
- 编辑器打开项目后直接运行主场景 `res://scenes/main.tscn`（F5）；
- 命令行：`godot --path .`。

## 测试

全部 headless 回归测试命令见 `docs/开发日志.md`；首次拉取素材后先执行一次导入：

```text
godot --headless --path . --import
```

## 文档索引

- `docs/开发计划书.md` — 规划：玩法理解 / 开发拆解 / 执行顺序 / 验收方式 / AI 使用说明
- `docs/开发日志.md` — 变更记录：版本历史 / 运行与测试命令 / 已知限制
- `docs/开发文档.md` — 方向声明（架构设计线）
- `PLAN.md` — 任务看板（活跃工单 / 阻塞）
- `AGENTS.md` — 工作流规则与关键文件索引
- `docs/issues/issue_log.md` — 问题日志

## 素材与参考

- 素材位于 `assets/`（瓷砖、背景、光标、粒子、字体、落地音效、UI 主题）；
- 参考项目：`F:\codex\match3\reference-projects\`（Kenney Starter-Kit-Match-3 等）；
- VFX 库：`F:\codex\match3\vfx\library\GODOT-VFX-LIBRARY\`。
