# AGENTS.md — 三消游戏项目

## ⛔ 强制启动指令（每次会话开始必须执行）
1. 读取 `PLAN.md` 获取当前活跃工单和阻塞状态
2. 向用户简报当前项目状态
3. 之后的所有开发任务必须遵守下方工作流规则
4. 编码前必须先创建工单并获得用户确认

## 项目概览
- **引擎**: Godot 4.6
- **技术栈**: GDScript, C# (可选), GPU粒子
- **项目路径**: `C:\Users\Lenovo\Documents\消消乐项目`
- **参考项目**: `F:\codex\match3\reference-projects\`
- **VFX库**: `F:\codex\match3\vfx\library\GODOT-VFX-LIBRARY\`

## 关键文件索引

| 模块 | 路径 | 说明 |
|------|------|------|
| 场景 | `scenes/main.tscn` | 游戏主场景 |
| 入口 | `scripts/game_controller.gd` | 游戏控制器 |
| 棋盘视图 | `scripts/view/board_view.gd` | 棋盘渲染、连击、消除动画 |
| 棋盘模型 | `scripts/core/board_model.gd` | 游戏核心逻辑、消除检测 |
| 匹配检测 | `scripts/core/match_detector.gd` | 三消匹配算法 |
| 特殊检测 | `scripts/core/special_detector.gd` | 特殊方块检测 |
| 下落逻辑 | `scripts/core/board_fall_logic.gd` | 方块下落和填充 |
| 链式解析 | `scripts/game/chain_resolver.gd` | 连锁反应处理 |
| 连击处理 | `scripts/game/combo_handler.gd` | 连击动画和效果 |
| 舞台动画 | `scripts/game/stage_animator.gd` | 舞台级动画协调 |
| VFX配置 | `scripts/data/vfx_config.gd` | 特效参数集中配置 |
| 天气配置 | `scripts/data/weather_config.gd` | 天气效果参数 |
| 天气层 | `scripts/vfx/weather_layer.gd` | 雪/雨/花覆盖层 |
| 任务飞行 | `scripts/vfx/task_fly_manager.gd` | 消除→UI粒子特效 |
| 单元格 | `scripts/view/cell_view.gd` | 单个格子渲染和交互 |
| 浮动文字 | `scripts/view/floating_text.gd` | 连击/得分文字效果 |
| HUD | `scripts/ui/hud.gd` | 主界面UI |
| 引导 | `scripts/ui/onboarding.gd` | 新手引导 |
| 事件总线 | `scripts/autoloads/event_bus.gd` | 全局事件系统 |
| 本地化 | `scripts/autoloads/localization.gd` | 多语言支持 |
| 音效 | `scripts/autoloads/sound_manager.gd` | 音效管理 |
| 对象池 | `scripts/autoloads/particle_pool.gd` | 粒子/CellView对象池 |
| 异步加载 | `scripts/autoloads/async_loader.gd` | 资源线程预载/缓存/await_loaded |
| 数据层 | `scripts/data/board_data.gd`、`cell_data.gd`、`level_config.gd` | 棋盘/单元格/关卡配置 |
| 指引线 | `scripts/view/guide_line.gd` | 螺旋桨指引流光 |
| 任务粒子 | `scripts/vfx/task_fly_particle.gd` | 消除→HUD 飞行粒子 |

> ⚠️ Codex 编码时如果创建了新文件/模块，**必须更新此表**。

## 工作流规则（通用框架）

本项目使用 `F:\codex` 通用工程框架。所有工作流技能定义在全局位置。

### 强制流程（禁止跳过）
1. **用户提需求** → `work-order` skill 创建工单
2. **工单确认** → 用户明确通过后开始编码
3. **编码实现** → 按工单逐项交付
4. **三阶段Review** → `code-review` skill
5. **合并交付** → 更新 PLAN.md + AGENTS.md
6. **问题沉淀** → `issue-log` skill
7. **次日复核** → `next-day-review` skill

### 阻塞处理
- 遇到无法解决的问题 → `blocker-escalation` skill
- 禁止静默失败，必须明确告知用户

### 自动文档更新规则
每次修改代码后，必须检查并更新：
1. **PLAN.md** — 工单状态
2. **AGENTS.md** — 文件索引（新增/删除文件时）
3. **issue_log.md** — Bug记录
4. **相关文档** — 设计文档/API文档

### 代码规范
- 命名: 全局 PascalCase，局部 snake_case，常量 CONSTANT_CASE
- 类型: 所有参数和返回值必须有类型标注
- 生命周期: 销毁前置null、事件必须断开、动画必须停止
- 数据同步: 修改数组必须同步关联的映射/字典
- setter/getter: 使用 backing variable 避免递归

## 全局工作流技能 (`F:\codex\.agents\skills\`)
- **work-order**: 工单创建，强制流程起点
- **code-review**: 三阶段代码审查 + 四角色确认清单
- **issue-log**: 问题工单沉淀
- **blocker-escalation**: 三级阻塞升级
- **next-day-review**: 次日强模型复核

## Godot 4.6 Skills (`F:\codex\skill\`)
- **GodotPrompter**: 55个Godot开发技能
- **GD-Agentic-Skills**: 5个高级技能
- **godot-skills**: 5个基础技能
- **godot-gdscript-patterns**: GDScript代码模式
- **godot-ecs**: ECS框架
- **godot-project-structure**: 项目结构模板

## 工程文档
- **工单模板**: `docs/templates/work_order_template.md`
- **角色清单**: `docs/checklists/role_checklists.md`
- **Review流程**: `docs/process/review_workflow.md`
- **阻塞升级**: `docs/process/blocker_escalation.md`
- **问题日志**: `docs/issues/issue_log.md`
- **任务看板**: `PLAN.md`
- **工单详情**: `docs/work_orders/`（每笔工单的负责人类型/逐项输入输出/验收/Review 存档）

## 注意事项
- 参考项目中的代码有不同版本(Godot 4.1/4.2/4.3)，迁移时注意API兼容性
- VFX库需要在项目中添加对应addons
- 本地化使用CSV格式: `key,zh_CN,en`
- 通用框架文档: `F:\codex\templates\PROJECT_INIT_GUIDE.md`
