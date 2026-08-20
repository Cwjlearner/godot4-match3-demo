class_name LevelConfig
extends Resource

## 关卡配置（数据驱动）：尺寸、颜色数、任务方块位置、任务目标。
## 在 Godot 编辑器中可直接新建/编辑 .tres 资源，无需改代码。

@export_group("棋盘")
@export var rows: int = 8
@export var cols: int = 9
@export_range(3, 8, 1) var color_count: int = 4

@export_group("任务")
@export var task_positions: Array[Vector2i] = []
## 需要消除的任务方块数量（胜利条件）
@export var task_target: int = 6

@export_group("调试")
## 随机种子；0 表示每次随机
@export var random_seed: int = 0
