class_name VFXConfig
extends Resource

## 特效节奏配置（数据驱动）：集中管理消消乐表现层的动画时长。
## 所有时长以“秒”为单位的基准值，实际生效时长 = 基准值 × effect_time_scale。
## 在 Godot 编辑器中可直接新建/编辑 .tres（如 resources/vfx/default_vfx.tres），
## 或在 BoardView 节点的 Inspector 里替换该资源，无需改代码即可调整节奏。

@export_group("全局")
## 整体特效加速倍率（<1 加快、>1 减慢）
@export_range(0.1, 3.0, 0.01) var effect_time_scale: float = 0.85

@export_group("交换 / 下落")
## 相邻方块交换滑动的基准时长
@export_range(0.02, 1.0, 0.005) var swap_duration: float = 0.15
## 方块下落补位滑入的基准时长
@export_range(0.02, 1.0, 0.005) var fall_duration: float = 0.22

@export_group("消除跌出")
## 消除后“抛出”阶段（轻微上抛 + 侧移 + 旋转）的基准时长
@export_range(0.02, 1.5, 0.005) var elim_throw: float = 0.12
## “跌落出棋盘”阶段（加速落到底部）的基准时长
@export_range(0.02, 1.5, 0.005) var elim_fall: float = 0.28
## 多个方块逐个开始跌出的间隔（越小越整齐）
@export_range(0.0, 0.2, 0.001) var elim_stagger: float = 0.012
## 跌出总时长的基准参考值（throw + fall + fade 的文档化总长，暂不参与计算）
@export_range(0.1, 2.0, 0.01) var elim_drop: float = 0.72


## 交换滑动实际时长
func get_swap_duration() -> float:
	return swap_duration * effect_time_scale


## 下落补位实际时长
func get_fall_duration() -> float:
	return fall_duration * effect_time_scale


## 消除“抛出”阶段实际时长
func get_elim_throw() -> float:
	return elim_throw * effect_time_scale


## 消除“跌落出棋盘”阶段实际时长
func get_elim_fall() -> float:
	return elim_fall * effect_time_scale


## 消除方块逐个开始跌出的实际间隔
func get_elim_stagger() -> float:
	return elim_stagger * effect_time_scale


## 跌出总时长的实际参考值（当前仅文档用途）
func get_elim_drop() -> float:
	return elim_drop * effect_time_scale


@export_group("连击文字")
## 连击大字字体（null 时用 ThemeDB.fallback_font）
@export var combo_font: Font = null
@export var combo_font_size: int = 72
@export var combo_outline_color: Color = Color(0.05, 0.05, 0.1)
@export var combo_outline_size: int = 14
@export var combo_shadow_color: Color = Color(0, 0, 0, 0.7)
@export var combo_shadow_offset: Vector2 = Vector2(5, 5)
@export var combo_shadow_outline_size: int = 10

@export_group("消除飘字")
## 飘字字体（null 时用 ThemeDB.fallback_font）
@export var float_font: Font = null
@export var float_font_size_small: int = 18
@export var float_font_size_medium: int = 21
@export var float_font_size_large: int = 24
@export var float_outline_color: Color = Color(0, 0, 0, 0.8)
@export var float_outline_size: int = 4
