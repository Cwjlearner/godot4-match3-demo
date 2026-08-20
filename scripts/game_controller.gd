class_name GameController
extends Node

## 交互总控 + 状态机（拆分后保持薄壳）：
## IDLE -> SWAPPING / CLICKING -> MATCHING -> FALLING -> IDLE
## 动画期锁输入（await 动画信号）；_generation 用于重开后丢弃旧协程。
## 动画编排 / 组合技 / 连锁循环已拆分到 scripts/game/：
## StageAnimator（play_swap_flow / play_special_flow / play_chain_flow）、
## ComboHandler（propeller_line_combo / swapped_specials）、
## ChainResolver（resolve_chain / play_waves / play_guided_tasks / play_fall）。

enum State { IDLE, SWAPPING, CLICKING, MATCHING, FALLING }

const CURSOR_OPEN: Texture2D = preload("res://assets/sprites/cursors/cursor-hand-open.png")
const CURSOR_CLOSED: Texture2D = preload("res://assets/sprites/cursors/cursor-hand-closed.png")

## 关卡列表（数据驱动；1/2 键按索引切换，可继续扩展多关卡）
@export var levels: PackedStringArray = [
	"res://resources/levels/level_01.tres",
	"res://resources/levels/level_02.tres",
	"res://resources/levels/level_03.tres",
	"res://resources/levels/level_04.tres",
	"res://resources/levels/level_05.tres",
	"res://resources/levels/level_06.tres",
]
@export var level_path: String = "res://resources/levels/level_01.tres"

var model: BoardModel
var _state: State = State.IDLE
var _selected: Vector2i = Vector2i(-1, -1)
var _generation: int = 0

var _resolver: ChainResolver
var _animator: StageAnimator
var _combo: ComboHandler

@onready var board_view: BoardView = %BoardView


func _ready() -> void:
	# 自定义手型光标（按住拖拽时用握拳）
	Input.set_custom_mouse_cursor(CURSOR_OPEN, Input.CURSOR_POINTING_HAND, Vector2(8, 4))
	Input.set_custom_mouse_cursor(CURSOR_CLOSED, Input.CURSOR_DRAG, Vector2(8, 4))
	EventBus.restart_requested.connect(_on_restart_requested)
	EventBus.next_level_requested.connect(_on_next_level_requested)
	board_view.cell_pressed.connect(_on_cell_pressed)
	board_view.swipe_released.connect(_on_swipe_released)
	start_game()


func _connect_model(p_model: BoardModel) -> void:
	p_model.board_changed.connect(board_view.sync)
	p_model.cells_eliminated.connect(_on_cells_eliminated)
	p_model.task_progress_changed.connect(_on_task_progress_changed)
	p_model.level_completed.connect(_on_level_completed)
	p_model.special_formed.connect(_on_special_formed)


## 按当前关卡重建模型/视图，并重建拆分出的三个处理器（持有新模型引用）
func start_game() -> void:
	_generation += 1
	# 首载保持同步（时序确定，现有场景测试依赖 start_game 后立即可读 model）；
	# 加载成功后写入 AsyncLoader 缓存，重开/切关时优先命中缓存零等待。
	var config := AsyncLoader.get_cached(level_path) as LevelConfig
	if config == null:
		config = load(level_path) as LevelConfig
		if config != null:
			AsyncLoader.cache(level_path, config)
	if config == null:
		push_error("GameController: 无法加载关卡 %s" % level_path)
		return
	_selected = Vector2i(-1, -1)
	model = BoardModel.new()
	_connect_model(model)
	model.setup(config)
	board_view.build(model)
	board_view.set_selected(_selected)
	_set_state(State.IDLE)
	# 处理器持有当前 model/board_view，借 get_generation 回调校验“是否已被重开打断”
	_resolver = ChainResolver.new(model, board_view, func() -> int: return _generation)
	_animator = StageAnimator.new(model, board_view, _resolver, func() -> int: return _generation)
	_combo = ComboHandler.new(model, board_view, _animator, _resolver, func() -> int: return _generation)
	if model.find_possible_move() == Vector2i(-1, -1):
		print("警告：开局无可交换（MVP 未实现自动重排）")
	# 当前关就绪后，后台异步预载其余关卡（切关时命中缓存零等待）
	_preload_other_levels()
	# HUD 等节点 _ready 晚于本控制器，开局进度事件用 deferred 补发，避免 UI 停留在初始文本
	EventBus.task_progress_changed.emit.call_deferred(model.task_cleared, model.config.task_target)


## 后台异步预载除当前关以外的全部关卡（AsyncLoader 内部对已缓存/已请求去重）
func _preload_other_levels() -> void:
	for path in levels:
		if path != level_path and not AsyncLoader.is_loaded(path):
			AsyncLoader.request(path, "LevelConfig")


## 当前关卡在 levels 列表中的索引；不在列表中返回 -1
func current_level_index() -> int:
	return levels.find(level_path)


## 是否还有下一关
func has_next_level() -> bool:
	var idx := current_level_index()
	return idx >= 0 and idx < levels.size() - 1


## 下一关路径；末关回卷第一关（“重新游戏”语义）
func next_level_path() -> String:
	var idx := current_level_index()
	if idx < 0 or idx >= levels.size() - 1:
		return levels[0]
	return levels[idx + 1]


## 胜利弹窗“下一关/重新游戏”按钮：由 GameController 计算目标关卡后统一走重开流程
func _on_next_level_requested() -> void:
	level_path = next_level_path()
	EventBus.restart_requested.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_R:
				EventBus.restart_requested.emit()
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6:
				var idx: int = event.keycode - KEY_1
				if idx < levels.size():
					level_path = levels[idx]
					EventBus.restart_requested.emit()
			# 天气切换（与切关键 1/2 错开，避免冲突；0 雪 / 1 雨 / 2 花 / 3 关闭）
			KEY_F1:
				EventBus.weather_changed.emit(0)
			KEY_F2:
				EventBus.weather_changed.emit(1)
			KEY_F3:
				EventBus.weather_changed.emit(2)
			KEY_F4:
				EventBus.weather_changed.emit(3)


## 点击分发总控：双击特殊方块 -> 直接触发；单击特殊方块/普通 -> 选中或交换
func _on_cell_pressed(pos: Vector2i, is_double_click: bool) -> void:
	if _state != State.IDLE:
		return
	var cell := model.board.get_cell(pos)
	if cell == null:
		return
	if cell.is_special() and is_double_click:
		_click_special(pos)
		return
	if _selected == Vector2i(-1, -1):
		_select(pos)
	elif _selected == pos:
		_deselect()
	elif model.are_adjacent(_selected, pos):
		_attempt_swap(_selected, pos)
	else:
		_select(pos)


func _on_swipe_released(from: Vector2i, to: Vector2i) -> void:
	if _state != State.IDLE:
		return
	_attempt_swap(from, to)


## 点击特殊方块：原地触发 -> 统一全量结算（波次 -> 指引 -> 下落 -> 连锁）
func _click_special(pos: Vector2i) -> void:
	var gen := _generation
	_set_state(State.CLICKING)
	_deselect()
	var record := BoardModel.ChainRecord.new()
	var result := model.trigger_special(pos, record)
	await _animator.play_special_flow(record, result["waves"], result["guided_tasks"], gen)
	if gen != _generation:
		return
	model.check_win()
	_set_state(State.IDLE)


## 交换：普通方块走匹配判定；含特殊方块则“先完成交换，再依次触发特殊效果”；
## 螺旋桨 × 行列炸弹走组合技（互换前触发）
func _attempt_swap(a: Vector2i, b: Vector2i) -> void:
	if _state != State.IDLE:
		return
	var gen := _generation
	var ca := model.board.get_cell(a)
	var cb := model.board.get_cell(b)
	if ca == null or cb == null or ca.is_task() or cb.is_task():
		return
	var special_swap := ca.is_special() or cb.is_special()
	var prop_pos := Vector2i(-1, -1)
	var bomb_pos := Vector2i(-1, -1)
	var bomb_type := CellData.SpecialType.NONE
	if ca.is_special() and cb.is_special():
		if ca.special == CellData.SpecialType.PROPELLER and (cb.special == CellData.SpecialType.ROW_BOMB or cb.special == CellData.SpecialType.COL_BOMB):
			prop_pos = a
			bomb_pos = b
			bomb_type = cb.special
		elif cb.special == CellData.SpecialType.PROPELLER and (ca.special == CellData.SpecialType.ROW_BOMB or ca.special == CellData.SpecialType.COL_BOMB):
			prop_pos = b
			bomb_pos = a
			bomb_type = ca.special
	if bomb_type != CellData.SpecialType.NONE:
		_set_state(State.SWAPPING)
		_deselect()
		await _combo.propeller_line_combo(prop_pos, bomb_pos, bomb_type, gen)
		if gen != _generation:
			return
		model.check_win()
		_set_state(State.IDLE)
		return
	_set_state(State.SWAPPING)
	_deselect()
	if not await _animator.play_swap_flow(a, b, special_swap):
		_set_state(State.IDLE)
		return
	if gen != _generation:
		return
	if special_swap:
		var specials: Array[CellData] = []
		if ca.is_special():
			specials.append(ca)
		if cb.is_special():
			specials.append(cb)
		await _combo.swapped_specials(specials, gen)
		if gen != _generation:
			return
		model.check_win()
		_set_state(State.IDLE)
		return
	_set_state(State.MATCHING)
	var record := BoardModel.ChainRecord.new()
	# 特殊方块生成位置优先落在本次交换的那一格（交换格属于匹配集时）
	record.preferred_special_positions = [a, b]
	await _animator.play_chain_flow(record, gen)
	if gen != _generation:
		return
	model.check_win()
	_set_state(State.IDLE)


func _select(pos: Vector2i) -> void:
	_selected = pos
	board_view.set_selected(pos)
	EventBus.sfx_requested.emit(&"click", 1.0)


func _deselect() -> void:
	_selected = Vector2i(-1, -1)
	board_view.set_selected(_selected)


func _set_state(next_state: State) -> void:
	_state = next_state
	EventBus.state_changed.emit(int(next_state))


## 消除音效（模型结算瞬间触发，先于动画播放；音高由 ChainResolver 按连锁轮数预设）
func _on_cells_eliminated(positions: Array[Vector2i]) -> void:
	var pitch := _resolver.pending_sfx_pitch if _resolver != null else 1.0
	EventBus.sfx_requested.emit(&"match", pitch)
	for pos in positions:
		if model.config.task_positions.has(pos):
			EventBus.sfx_requested.emit(&"task", pitch)
			return


func _on_task_progress_changed(current: int, target: int) -> void:
	EventBus.task_progress_changed.emit(current, target)


func _on_level_completed() -> void:
	EventBus.level_completed.emit(has_next_level())
	EventBus.sfx_requested.emit(&"win", 1.0)


## 特殊方块合成成功时的弹入动画
func _on_special_formed(pos: Vector2i, special_type: int) -> void:
	board_view.play_special_appear(pos)
	EventBus.special_formed.emit(pos, special_type)


func _on_restart_requested() -> void:
	start_game()
