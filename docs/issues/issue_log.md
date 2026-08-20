# 问题工单沉淀 (Issue Log)

> 所有在开发过程中发现的问题（Bug、设计缺陷、性能问题、代码异味）都必须录入此日志。
> 目标：从每次失败中学习，避免重复犯错，持续积累项目知识库。

---

## 使用说明

1. **发现即录入**：任何 Review 环节或运行时发现的问题，立即记录
2. **实时更新**：修复状态随开发进度实时更新
3. **每周回顾**：每周回顾高频问题模式，提炼为新的 Review 规则
4. **版本关联**：每个问题关联到引入它的工单，便于追溯

---

## 问题记录表

| ID | 日期 | 工单 | 严重级别 | 标题 | 状态 | 负责人 |
|----|------|------|---------|------|------|--------|
| ISSUE-001 | 2026-08-17 | WO-003 | 🔴 BLOCKED | ComboHandler 组合技动画跳过 | ✅ 已修复 | Codex |
| ISSUE-002 | 2026-08-17 | WO-003 | 🔴 HIGH | task_positions 与实际任务格不同步 | ✅ 已修复 | Codex |
| ISSUE-003 | 2026-08-17 | WO-001 | 🟡 MEDIUM | SoundManager 音效重复创建不释放 | ✅ 无需修复（已核验） | Codex |
| ISSUE-004 | 2026-08-17 | WO-001 | 🟡 MEDIUM | Tween 变量被覆盖前未 kill | ✅ 已修复 | Codex |
| ISSUE-005 | 2026-08-17 | WO-002 | 🟡 MEDIUM | show_combo() Tween 未被持有 | ✅ 已修复 | Codex |
| ISSUE-006 | 2026-08-17 | WO-002 | 🟠 LOW | WeatherLayer setter 逻辑无效 | ✅ 无需修复（已核验） | Codex |
| ISSUE-007 | 2026-08-17 | WO-001 | 🟠 LOW | BoardView._process 非拖拽时仍每帧调用 | ✅ 已修复 | Codex |
| ISSUE-008 | 2026-08-17 | WO-002 | 🟠 LOW | FloatingText 字体配置未应用 | ✅ 无需修复（已核验） | Codex |

> 状态更新：2026-08-18 —— 对应修复已于 2026-08-17 交付并通过回归（`combo_placement_check` / `smoke_test` / `view_pool_check` / `text_check` 等）；“无需修复”项为代码核验结论。

---

## 问题详情

### ISSUE-001：ComboHandler 组合技动画跳过

| 字段 | 内容 |
|------|------|
| **ID** | ISSUE-001 |
| **日期** | 2026-08-17 |
| **关联工单** | WO-20260817-003 |
| **严重级别** | 🔴 BLOCKED |
| **状态** | ✅ 已修复 |
| **文件** | scripts/game/combo_handler.gd:29-57 |

**问题描述**：
`propeller_line_combo()` 调用 `model.combo_propeller_line_bomb()` 后，该方法内部会将螺旋桨和炸弹的 CellData 重置（reset()）。随后代码通过 `model.find_cell_position(cell)` 查找这些 CellData 的位置，但由于 CellData 已被重置，`find_cell_position` 遍历棋盘时找不到匹配的对象，返回 `(-1,-1)`，导致后续的 `trigger_special` 被跳过。

**复现步骤**：
1. 交换螺旋桨和行/列炸弹
2. 螺旋桨周围 4 格被消除（第一阶段正常）
3. 行列炸弹放置动画正常
4. 行列消除动画**不播放**，游戏卡死

**根因分析**：
```gdscript
# combo_handler.gd:65
var pos := model.find_cell_position(cell)  # cell 已被 reset()，找不到
if pos.x < 0:
    continue  # 跳过所有后续处理
```

**修复方案**：
在 `combo_propeller_line_bomb()` 返回结果中包含被消除格的坐标数组，而不是让上层通过 CellData 引用反查位置。

```gdscript
# 修改 combo_propeller_line_bomb 返回值
return {
    "eliminated": eliminated,
    "eliminated_positions": phase1,  # 新增：已消除格的坐标
    "guided": ...,
    "placed": ...,
}
```

**修复代码**：
```gdscript
# combo_handler.gd propeller_line_combo()
var result := model.combo_propeller_line_bomb(prop_pos, bomb_pos, bomb_type, record)
var eliminated: Array[Vector2i] = result["eliminated"]
# 使用 result["eliminated_positions"] 而非 find_cell_position
for pos in result.get("eliminated_positions", []):
    # 直接用坐标触发后续流程
```

**验收标准**：
- [ ] 螺旋桨×行列炸弹交换后，行列消除动画正常播放
- [ ] 消除后下落/连锁正常
- [ ] 任务方块进度正确更新
- [ ] 无新 Bug 引入

**复盘要点**：
> 涉及"消除后查找位置"的场景，必须考虑"被查找的对象是否仍然存在"。
> 规则：如果一个操作会销毁（reset/free）某个对象，后续需要引用它时必须在销毁前保存引用信息。

---

### ISSUE-002：task_positions 与实际任务格不同步

| 字段 | 内容 |
|------|------|
| **ID** | ISSUE-002 |
| **日期** | 2026-08-17 |
| **关联工单** | WO-20260817-003 |
| **严重级别** | 🔴 HIGH |
| **状态** | ✅ 已修复 |
| **文件** | scripts/core/board_model.gd:421-440 |

**问题描述**：
`_eliminate_positions()` 将任务格的 CellData 重置为空后，`board.task_positions` 数组中仍然保留该位置。这导致：
1. `board.is_task_at(pos)` 对已消除的任务格返回 false（cell_type 已变为 EMPTY）
2. 但 `board.task_positions` 中仍包含该位置
3. `_pick_random_task()` 遍历 task_positions 时会选中已消除的格
4. 选中后指引特效无目标，`board.is_task_at(pos)` 返回 false

**复现步骤**：
1. 消除一个任务方块
2. `task_cleared` 计数正确增加
3. 触发螺旋桨，指引特效选中了已消除的任务格
4. 指引特效飞到空地，无法结算

**根因分析**：
```gdscript
# board_model.gd:428-436
if cell.is_task():
    task_cleared += 1
    record.task_cleared_positions.append(pos)
    task_progress_changed.emit(task_cleared, config.task_target)
cell.reset()  # cell_type 变为 EMPTY
# 但 board.task_positions 中仍保留 pos
```

**修复方案**：
在 `_eliminate_positions` 中同步从 `task_positions` 数组移除已消除的任务格。

```gdscript
if cell.is_task():
    task_cleared += 1
    record.task_cleared_positions.append(pos)
    task_progress_changed.emit(task_cleared, config.task_target)
    # 同步从 task_positions 移除
    var idx := board.task_positions.find(pos)
    if idx >= 0:
        board.task_positions.remove_at(idx)
cell.reset()
```

**验收标准**：
- [ ] 消除任务格后，task_positions 数组正确移除该位置
- [ ] _pick_random_task() 不会选中已消除的格
- [ ] 螺旋桨指引特效目标正确
- [ ] 全部任务消除后 task_positions 为空数组

**复盘要点**：
> 任何维护"有效位置"列表的属性，在元素被移除时必须同步更新。
> 规则：`list.remove(x)` 必须与 `item.destroy()` / `item.reset()` 成对出现。

---

### ISSUE-003：SoundManager 音效重复创建不释放

| 字段 | 内容 |
|------|------|
| **ID** | ISSUE-003 |
| **日期** | 2026-08-17 |
| **关联工单** | WO-20260817-001 |
| **严重级别** | 🟡 MEDIUM |
| **状态** | ✅ 无需修复（已核验） |
| **文件** | scripts/autoloads/sound_manager.gd:117-145 |

**问题描述**：
`_make_tone()` 每次被调用都创建新的 `AudioStreamWAV` 对象，存储在 `_streams` 字典中。如果同一个音效 ID 被多次注册（如 BGM 创建后又重新初始化），旧的 stream 对象不会被释放，造成内存泄漏。

**影响**：长时间运行游戏后，AudioStreamWAV 对象持续积累。

**修复方案**：
在 `_register` 中先释放旧的 stream 对象：
```gdscript
func _register(sfx_id: StringName, stream: AudioStream) -> void:
    if _streams.has(sfx_id):
        var old = _streams[sfx_id]
        old.free()  # 释放旧对象
    _streams[sfx_id] = stream
```

**验收标准**：
- [ ] 重复注册同一音效 ID 时，旧对象被正确释放
- [ ] 游戏运行 30 分钟后 AudioStreamWAV 数量稳定

**复盘要点**：
> 工厂方法创建的对象，替换时必须考虑旧对象的释放。
> 规则：`dict[key] = new_obj` 之前检查并释放 `dict[key]` 的旧值。

---

### ISSUE-004 至 ISSUE-008

（以下问题详情格式同上，此处省略，完整信息见上方表格）

**通用复盘总结**：

| 问题 | 根因模式 | 预防规则 |
|------|---------|---------|
| ISSUE-001 | 对象销毁后仍被引用 | 销毁前保存引用信息，不通过已销毁对象反查 |
| ISSUE-002 | 列表与实际数据不同步 | 数据变更时同步更新所有维护该数据的列表 |
| ISSUE-003 | 工厂创建的对象未释放 | 替换对象前先释放旧对象 |
| ISSUE-004 | Tween 覆盖前未 kill | `_tween = create_tween()` 前先 `_tween?.kill()` |
| ISSUE-005 | Tween 无引用无法管理 | 所有 tween 存入变量，build/destroy 时统一 kill |
| ISSUE-006 | Setter 逻辑错误 | Setter 中用 `self.xxx` 或 backing variable 避免递归 |
| ISSUE-007 | _process 无必要时仍运行 | 状态变化时用 `set_process()` 启停 _process |
| ISSUE-008 | 配置参数未应用到实际 | 设置后验证参数确实被使用 |

---

## 每周回顾模板

```
## 每周回顾 - YYYY-MM-DD

### 新增问题
| 数量 | 最高级别 | 关联工单数 |
|------|---------|-----------|
| X | 🔴/🟡/🟠 | N |

### 高频根因模式
1. `<模式 1>` → 新增检查项：`<检查项>`
2. `<模式 2>` → 新增检查项：`<检查项>`

### 检查清单更新
- 新增到 `role_checklists.md` 的检查项：
  - [ ] 检查项 1
  - [ ] 检查项 2

### 问题趋势
- 本周新增：X 个
- 已修复：Y 个
- 待处理：Z 个
- 平均修复时长：N 小时

### 改进措施
1. <措施 1>
2. <措施 2>
```

---

## 严重级别定义

| 级别 | 图标 | 定义 | 处理时效 |
|------|------|------|---------|
| BLOCKED | 🔴 | 游戏无法运行 / 核心功能完全失效 | 立即修复 |
| HIGH | 🔴 | 核心功能异常但可绕过 / 数据错误 | 24 小时内 |
| MEDIUM | 🟡 | 非核心功能异常 / 性能问题 / 用户体验问题 | 下个迭代 |
| LOW | 🟠 | 代码风格 / 轻微优化 / 文档缺失 | 有空处理 |
| INFO | 🔵 | 建议改进 / 观察记录 | 随版本处理 |

---

## 录入规范

1. **唯一 ID**：`ISSUE-{3位序号}`
2. **准确描述**：包含问题现象、影响范围、可能原因
3. **关联工单**：每个问题追溯到引入它的工单
4. **及时更新**：状态变化时立即更新
5. **根因分析**：不只是"what"，更要"why"和"how to prevent"
