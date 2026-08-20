class_name BoardView
extends Node2D

## 棋盘表现层：持有 CellView 网格，驱动 Tween 动画（交换 / 消除 / 下落）。
## 状态机 await 各 play_* 方法返回的动画完成事件；动画期间输入被 GameController 锁定。
## sync() 采用“按节点当前位置”定位刷新，支持动画后节点位移。

signal cell_pressed(pos: Vector2i, double_click: bool)
signal swipe_released(from: Vector2i, to: Vector2i)

const DEFAULT_VFX: VFXConfig = preload("res://resources/vfx/default_vfx.tres")
const TASK_FLY_MANAGER_SCRIPT := preload("res://scripts/vfx/task_fly_manager.gd")
## 格子视图对象池容量上限（8×9=72 个视图 + 余量，防异常时无限增长）
const CELL_POOL_MAX := 96
const FLOATING_TEXT_SCRIPT := preload("res://scripts/view/floating_text.gd")
const GUIDE_LINE_SCRIPT := preload("res://scripts/view/guide_line.gd")
const SPARKLE_TEXTURE: Texture2D = preload("res://assets/sprites/particles/sparkle.png")
const COMBO_TEXTS: Array[String] = ["Good!", "Great!", "Excellent!", "Amazing!", "UNBELIEVABLE!"]
const COMBO_COLORS: Array[Color] = [
	Color(1.0, 0.9, 0.2),   # Good! 金黄
	Color(1.0, 0.7, 0.1),   # Great! 橙
	Color(1.0, 0.35, 0.2),  # Excellent! 红橙
	Color(0.85, 0.4, 1.0),  # Amazing! 紫
	Color(0.3, 0.9, 1.0),   # UNBELIEVABLE! 亮青
]

@export var cell_size: int = 64
@export var auto_center: bool = true
## 特效节奏配置：可整体替换为其他 .tres，或在资源里调整各阶段时长
@export var vfx_config: VFXConfig = DEFAULT_VFX

var _model: BoardModel
var _rows: int = 0
var _cols: int = 0
var _cells: Array[Array] = []
## CellView 实例池：消除/重建时回收复用，避免频繁创建销毁节点
var _cell_pool: Array[CellView] = []
var _selected: Vector2i = Vector2i(-1, -1)
var _press_cell: Vector2i = Vector2i(-1, -1)
var _active_tween: Tween
var _shake_tween: Tween
var _combo_tween: Tween
var _combo_label: Label
# 拖拽交互反馈
var _dragging: bool = false
var _hover_cell: Vector2i = Vector2i(-1, -1)
var _jitter_tweens: Array[Tween] = []
var _jittered: Array[Dictionary] = []
var _input_locked: bool = false
## 拖动跟随时的震动相位（每帧推进，x/y 用不同频率形成自然“手持抖动”）
var _drag_shake_phase: float = 0.0


func _ready() -> void:
	set_process(false)  # 仅拖拽期间需要逐帧更新，避免非拖拽时无谓调用 _process
	# 状态机非 IDLE 时锁住拖拽输入，避免动画期间拖动方块与消除/交换动画冲突
	EventBus.state_changed.connect(_on_state_changed)
	# 任务消除飞向 HUD 的粒子管理器（build 重建时保留）
	var manager: Node = TASK_FLY_MANAGER_SCRIPT.new()
	manager.name = "TaskFlyManager"
	add_child(manager)


## 取当前特效配置；Inspector 置空时回退到默认配置，避免空指针崩溃
func _vfx() -> VFXConfig:
	return vfx_config if vfx_config != null else DEFAULT_VFX


## 统一创建并接管 _active_tween：覆盖前先 kill 旧 tween，避免残留/泄漏。
## 当前所有使用点均为“旧 tween 已 await 完成”后才重新赋值，因此 kill 已完成的 tween 是安全的。
func _start_active_tween(parallel: bool = false) -> Tween:
	if _active_tween != null:
		_active_tween.kill()
	_active_tween = create_tween()
	if parallel:
		_active_tween.set_parallel(true)
	return _active_tween


func _on_state_changed(state: int) -> void:
	_input_locked = state != 0
	if _input_locked:
		_reset_drag_feedback()
		_press_cell = Vector2i(-1, -1)


func build(model: BoardModel) -> void:
	_model = model
	if _active_tween != null:
		_active_tween.kill()
		_active_tween = null
	if _combo_tween != null:
		_combo_tween.kill()
		_combo_tween = null
	_combo_label = null
	if _shake_tween != null:
		_shake_tween.kill()
		_shake_tween = null
	# 回收所有 CellView 到对象池复用，避免切换关卡时重建 72 个节点；
	# 非视图子节点（如残留飘字）仍直接释放
	for child in get_children():
		if child is CellView:
			_release_to_pool(child)
		elif child.name != "TaskFlyManager":
			child.queue_free()
	_rows = model.board.rows
	_cols = model.board.cols
	_selected = Vector2i(-1, -1)
	_cells.clear()
	for y in _rows:
		var row: Array[CellView] = []
		for x in _cols:
			var cell_view := _acquire_cell_view()
			cell_view.position = _slot_pos(Vector2i(x, y))
			row.append(cell_view)
		_cells.append(row)
	if auto_center:
		position = (_viewport_size() - Vector2(_cols * cell_size, _rows * cell_size)) * 0.5
	_reset_transforms()
	sync()


## 按节点当前位置定位刷新（动画后节点可能不在原槽位）
func sync() -> void:
	if _model == null or _rows == 0 or _cols == 0:
		return
	for y in _rows:
		for x in _cols:
			var view: CellView = _cells[y][x]
			if view == null:
				continue  # 槽位视图已回池清空（消除后、下落补位前）
			var slot := _slot_from_position(view.position)
			var data: CellData = null
			var selected := false
			if slot != Vector2i(-1, -1):
				data = _model.board.get_cell(slot)
				selected = slot == _selected
			view.refresh(data, selected)
	_remap_cells()


## 动画会把节点移离原槽位；重映射让 _cells[slot] 恒指向“当前视觉占位”的节点，
## 后续消除/下落动画才能命中正确的方块。
func _remap_cells() -> void:
	var remapped: Array[Array] = []
	for y in _rows:
		var row: Array[CellView] = []
		row.resize(_cols)
		remapped.append(row)
	for y in _rows:
		for x in _cols:
			var view: CellView = _cells[y][x]
			if view == null:
				continue
			var slot := _slot_from_position(view.position)
			if slot != Vector2i(-1, -1):
				remapped[slot.y][slot.x] = view
	for y in _rows:
		for x in _cols:
			if remapped[y][x] == null:
				remapped[y][x] = _cells[y][x]
	_cells = remapped


func set_selected(pos: Vector2i) -> void:
	_selected = pos
	for y in _rows:
		for x in _cols:
			var cell_view: CellView = _cells[y][x]
			if cell_view == null:
				continue
			cell_view.refresh_selection(_slot_from_position(cell_view.position) == _selected)


## 屏幕震动（炸弹最猛、螺旋桨最轻）；结束后归位
func trigger_shake(intensity: float = 8.0) -> void:
	if _shake_tween != null:
		_shake_tween.kill()
	var base := position
	_shake_tween = create_tween()
	for i in 6:
		_shake_tween.tween_property(self, "position", base + Vector2(randf_range(-intensity, intensity), randf_range(-intensity, intensity)), 0.045)
	_shake_tween.tween_property(self, "position", base, 0.05)


## 特殊方块触发时的粒子特效（调用对应 CellView 的 VFX）
func play_special_fx(pos: Vector2i, special_type: CellData.SpecialType) -> void:
	var view := _view_at_slot(pos)
	if view != null:
		view.play_special_fx()


## 特殊方块生成时的弹入动画
func play_special_appear(pos: Vector2i) -> void:
	# 组合技可能把行列炸弹放到“刚消除、视图已回池清空”的槽位，先补位再弹入
	var view := _ensure_cell_view(pos)
	if view != null:
		view.animate_appear()
	# 生成时随机颜色烟花粒子
	_spawn_firework(pos)


## 特殊方块生成时的“随机颜色烟花”粒子爆发（走 ParticlePool，播完自动回池）
func _spawn_firework(pos: Vector2i) -> void:
	var particles := ParticlePool.acquire()
	particles.global_position = to_global(_slot_center(pos))
	particles.amount = 20
	particles.lifetime = 0.6
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.direction = Vector2.ZERO
	particles.spread = 180.0
	particles.initial_velocity_min = 90.0
	particles.initial_velocity_max = 240.0
	particles.gravity = Vector2(0.0, 70.0)
	particles.texture = SPARKLE_TEXTURE
	particles.scale_amount_min = 0.4
	particles.scale_amount_max = 1.0
	particles.color = Color.WHITE
	particles.color_ramp = _random_firework_ramp()
	particles.restart()


## 随机颜色渐变：每颗粒子从多彩“烟花”渐变中取色（HSV 随机色相）
func _random_firework_ramp() -> Gradient:
	var gradient := Gradient.new()
	var n := 6
	var offsets := PackedFloat32Array()
	var colors := PackedColorArray()
	for i in n:
		offsets.append(float(i) / float(n - 1))
		colors.append(Color.from_hsv(randf(), 0.85, 1.0))
	gradient.offsets = offsets
	gradient.colors = colors
	return gradient


## 连击大字：第 2 轮连锁起显示，逐级换色；弹入过冲 + 停留脉动 + 放大淡出
func show_combo(rounds: int) -> void:
	if rounds < 2:
		return
	# 清理上一次连击字幕：先释放旧 Label 再重建动画——
	# 否则 kill 旧 tween 后其 queue_free 回调永远不执行，字幕会卡在屏幕上不消失
	if _combo_label != null and is_instance_valid(_combo_label):
		_combo_label.queue_free()
	if _combo_tween != null:
		_combo_tween.kill()
	_combo_label = null
	var idx := mini(rounds - 2, COMBO_TEXTS.size() - 1)
	var cfg := _vfx()
	var label := Label.new()
	label.text = COMBO_TEXTS[idx]
	# 字体/字号/描边/阴影全部由 VFXConfig 数据驱动（Inspector 可调）
	if cfg.combo_font != null:
		label.add_theme_font_override("font", cfg.combo_font)
	label.add_theme_font_size_override("font_size", cfg.combo_font_size)
	label.add_theme_color_override("font_color", COMBO_COLORS[idx])
	label.add_theme_color_override("font_outline_color", cfg.combo_outline_color)
	label.add_theme_constant_override("outline_size", cfg.combo_outline_size)
	label.add_theme_color_override("font_shadow_color", cfg.combo_shadow_color)
	label.add_theme_constant_override("shadow_offset_x", int(cfg.combo_shadow_offset.x))
	label.add_theme_constant_override("shadow_offset_y", int(cfg.combo_shadow_offset.y))
	label.add_theme_constant_override("shadow_outline_size", cfg.combo_shadow_outline_size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var board_size := Vector2(_cols * cell_size, _rows * cell_size)
	label.position = board_size * 0.5 - Vector2(320, 70)
	label.size = Vector2(640, 140)
	label.z_index = 200
	label.scale = Vector2(0.2, 0.2)
	add_child(label)
	_combo_label = label
	_combo_tween = create_tween()
	var tween := _combo_tween
	# 弹入：过冲回弹
	tween.tween_property(label, "scale", Vector2(1.3, 1.3), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "scale", Vector2.ONE, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# 停留 + 短促脉动（整体节奏更快，消失更利落）
	tween.tween_interval(0.40)
	tween.tween_property(label, "scale", Vector2(1.08, 1.08), 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(label, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_interval(0.15)
	# 放大淡出（更快）
	tween.set_parallel(true)
	tween.tween_property(label, "modulate:a", 0.0, 0.30)
	tween.tween_property(label, "scale", Vector2(1.35, 1.35), 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	# 播完释放并清理引用（若期间被新连击替换，则此回调不会执行，由新一次负责释放旧 Label）
	tween.chain().tween_callback(func() -> void:
		label.queue_free()
		if _combo_label == label:
			_combo_label = null
		if _combo_tween == tween:
			_combo_tween = null)


func _view_at_slot(slot: Vector2i) -> CellView:
	if slot.x < 0 or slot.x >= _cols or slot.y < 0 or slot.y >= _rows:
		return null
	return _cells[slot.y][slot.x]


## 交换动画：两个方块滑动互换，结束后按新位置刷新数据
func play_swap(a: Vector2i, b: Vector2i) -> void:
	var va: CellView = _cells[a.y][a.x]
	var vb: CellView = _cells[b.y][b.x]
	var pos_a := _slot_pos(a)
	var pos_b := _slot_pos(b)
	_active_tween = _start_active_tween(true)
	_active_tween.tween_property(va, "position", pos_b, _vfx().get_swap_duration()).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_active_tween.tween_property(vb, "position", pos_a, _vfx().get_swap_duration()).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await _active_tween.finished
	# 交换到位后的轻微弹跳，增强“咔哒”手感
	_active_tween = _start_active_tween(true)
	for view in [va, vb]:
		_active_tween.tween_property(view, "scale", Vector2(1.12, 1.12), 0.07)
		_active_tween.tween_property(view, "scale", Vector2.ONE, 0.09).set_delay(0.07)
	await _active_tween.finished
	sync()
	_reset_transforms()


## 消除动画：“抛出”式——每个方块带随机轻微侧移/上抛/旋转，快速加速跌出棋盘底部后淡出。
## 总时长参考 vfx_config.elim_drop（0.72s）：落下阶段更快，剩余时间用于淡出。
## time_scale 用于多特殊方块逐波播放时整体加速（如 ×0.5）。
func play_eliminate(positions: Array[Vector2i], time_scale: float = 1.0) -> void:
	if positions.is_empty():
		return
	var throw_dur := _vfx().get_elim_throw() * time_scale
	var fall_dur := _vfx().get_elim_fall() * time_scale
	_active_tween = _start_active_tween(true)
	var delay := 0.0
	var drop_target_y := float(_rows * cell_size) + cell_size
	for pos in positions:
		var view: CellView = _cells[pos.y][pos.x]
		if view == null:
			continue  # 防御：不应出现，消除格必有可见视图
		if view.is_task_snapshot():
			_spawn_task_fly(pos)
		view.visible = true  # 复用池中视图时确保可见，避免消除动画被隐藏
		_take_from_pool(view)
		view.z_index = 4  # 跌出过程中置顶，避免被其他方块遮挡
		var base := view.position
		var lateral := randf_range(-cell_size * 0.35, cell_size * 0.35)
		var hop := randf_range(-cell_size * 0.25, -cell_size * 0.06)
		var rot := randf_range(-0.5, 0.5)
		# 抛出：轻微上跳 + 随机侧移 + 随机旋转
		_active_tween.tween_property(view, "position", base + Vector2(lateral, hop), throw_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).set_delay(delay)
		_active_tween.tween_property(view, "rotation", rot, throw_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).set_delay(delay)
		# 快速加速跌落：跌出棋盘底部
		_active_tween.tween_property(view, "position:y", drop_target_y, fall_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN).set_delay(delay + throw_dur)
		_active_tween.tween_property(view, "rotation", rot + randf_range(-0.4, 0.4), fall_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN).set_delay(delay + throw_dur)
		# 落到底后立即消失（短促淡出），不拖尾
		_active_tween.tween_property(view, "modulate:a", 0.0, 0.08 * _vfx().effect_time_scale * time_scale).set_delay(delay + throw_dur + fall_dur)
		delay += _vfx().get_elim_stagger()
	_spawn_eliminate_feedback(positions)
	await _active_tween.finished
	_reset_eliminated(positions)
	sync()
	_reset_transforms()


## 跌出动画结束后：复位并回收视图到对象池（隐藏而非释放，供重建关卡复用）
func _reset_eliminated(positions: Array[Vector2i]) -> void:
	for pos in positions:
		var view: CellView = _cells[pos.y][pos.x]
		if view == null:
			continue
		view.position = _slot_pos(pos)
		view.rotation = 0.0
		view.z_index = 0
		_release_to_pool(view)
		# 清空槽位引用，避免其他代码拿到隐藏的池视图；下落时由 play_fall 从池补位
		_cells[pos.y][pos.x] = null


## 从对象池获取格子视图：优先复用池中隐藏实例，否则新建并挂载
func _acquire_cell_view() -> CellView:
	var view: CellView = _cell_pool.pop_back() if not _cell_pool.is_empty() else CellView.new()
	if view.get_parent() == null:
		add_child(view)
	view.visible = true
	view.cell_size = cell_size
	view.rotation = 0.0
	view.scale = Vector2.ONE
	view.z_index = 0
	view.modulate = Color.WHITE
	return view


## 确保槽位存在可见视图：无视图时从池补位并刷新为该格当前数据。
## 组合技把行列炸弹放到“阶段 1 已消除”的槽位时，模型有特殊方块但视图已清空，需要补位。
func _ensure_cell_view(pos: Vector2i) -> CellView:
	var view: CellView = _cells[pos.y][pos.x]
	if view == null:
		view = _acquire_cell_view()
		_cells[pos.y][pos.x] = view
		if _model != null:
			view.refresh(_model.board.get_cell(pos), false)
	return view


## 回收格子视图：隐藏并放入对象池（容量封顶，防异常增长）
func _release_to_pool(view: CellView) -> void:
	view.visible = false
	if view in _cell_pool:
		return
	if _cell_pool.size() < CELL_POOL_MAX:
		_cell_pool.append(view)
	else:
		view.queue_free()


## 视图重新投入使用时，从池中移除（维护“池 = 空闲隐藏”的不变量）
func _take_from_pool(view: CellView) -> void:
	if view in _cell_pool:
		_cell_pool.erase(view)


func _spawn_eliminate_feedback(positions: Array[Vector2i]) -> void:
	var centroid := Vector2.ZERO
	for pos in positions:
		centroid += _slot_pos(pos) + Vector2(cell_size, cell_size) * 0.5
	centroid /= float(positions.size())
	var text := FLOATING_TEXT_SCRIPT.new()
	text.position = centroid
	# 注入 VFXConfig，飘字字体/字号/描边全部数据驱动
	text.setup("+%d" % positions.size(), Color(1.0, 0.92, 0.55), positions.size(), _vfx())
	add_child(text)
	_spawn_bursts(positions)


## 任务方块消除时：请求绿色粒子沿贝塞尔曲线飞向 HUD 目标数字
## （由 TaskFlyManager 监听 task_fly_requested 并生成群飞粒子；同帧多任务自动合并）
func _spawn_task_fly(pos: Vector2i) -> void:
	EventBus.task_fly_requested.emit(pos)


## 限制粒子数量，避免低端机卡顿（文档 D-18：max 30）
func _spawn_bursts(positions: Array[Vector2i]) -> void:
	var max_bursts := 12
	var step := maxi(1, ceili(float(positions.size()) / float(max_bursts)))
	var index := 0
	for pos in positions:
		if index % step != 0:
			index += 1
			continue
		index += 1
		var view: CellView = _cells[pos.y][pos.x]
		if view == null:
			continue  # 槽位视图可能已回池清空（多波次/组合技），跳过该爆点
		_spawn_burst(pos, view.snapshot_color())


func _spawn_burst(pos: Vector2i, color: Color) -> void:
	# 从对象池获取粒子（避免频繁 new/free CPUParticles2D），粒子挂在池节点下，
	# 因此用全局坐标定位；播完（finished）后由池自动回收，无需手动释放。
	var particles := ParticlePool.acquire()
	particles.global_position = to_global(_slot_pos(pos) + Vector2(cell_size, cell_size) * 0.5)
	particles.amount = 10
	particles.lifetime = 0.35
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.direction = Vector2.ZERO
	particles.spread = 180.0
	particles.initial_velocity_min = 60.0
	particles.initial_velocity_max = 140.0
	particles.gravity = Vector2(0.0, 220.0)
	particles.texture = SPARKLE_TEXTURE
	particles.scale_amount_min = 0.3
	particles.scale_amount_max = 0.6
	particles.color = color
	particles.restart()


## 下落动画：按移动记录把方块从起点滑到终点。
## 同一方块在一次下落中多次移动时，合并为“最早起点 -> 最终终点”直连动画。
func play_fall(moves: Array[Dictionary]) -> void:
	if moves.is_empty():
		sync()
		return
	var by_cell: Dictionary = {}
	for move in moves:
		var cell: CellData = move["cell"]
		if by_cell.has(cell):
			var info: Dictionary = by_cell[cell]
			info["to"] = move["to"]
		else:
			by_cell[cell] = {"from": move["from"], "to": move["to"]}
	_active_tween = _start_active_tween(true)
	for cell in by_cell:
		var info: Dictionary = by_cell[cell]
		var from: Vector2i = info["from"]
		var to: Vector2i = info["to"]
		var view: CellView = _cells[to.y][to.x]
		if view == null:
			# 槽位引用已在回池时清空：从池补位，并刷新为落下的方块，保证下落动画可见
			view = _acquire_cell_view()
			_cells[to.y][to.x] = view
			if _model != null:
				view.refresh(_model.board.get_cell(to), false)
		view.visible = true  # 目标槽视图可能刚从池中回收，确保下落方块可见
		_take_from_pool(view)
		view.position = _slot_pos(from)
		view.z_index = 4  # 下落过程置顶，避免被其他方块遮挡
		view.rotation = randf_range(-0.07, 0.07)  # 下落轻微旋转
		_active_tween.tween_property(view, "position", _slot_pos(to), _vfx().get_fall_duration()).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_active_tween.tween_property(view, "rotation", 0.0, _vfx().get_fall_duration()).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await _active_tween.finished
	sync()
	# 落地压扁回弹：先压扁再弹性恢复，模拟方块落地的重量感
	_active_tween = _start_active_tween(true)
	for cell in by_cell:
		var info: Dictionary = by_cell[cell]
		var to: Vector2i = info["to"]
		var view: CellView = _cells[to.y][to.x]
		view.scale = Vector2(1.2, 0.82)
		_active_tween.tween_property(view, "scale", Vector2.ONE, 0.12 * _vfx().effect_time_scale).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	await _active_tween.finished
	# 落地后复位图层
	for cell in by_cell:
		var info: Dictionary = by_cell[cell]
		var to: Vector2i = info["to"]
		_cells[to.y][to.x].z_index = 0
	sync()
	_reset_transforms()


## 螺旋桨指引特效：从螺旋桨位置到随机任务方块播放流光指引线
func play_guide_effect(from: Vector2i, to: Vector2i) -> void:
	var guide := GUIDE_LINE_SCRIPT.new()
	guide.setup(_slot_center(from), _slot_center(to))
	add_child(guide)
	# 记录到 _active_tween，build() 重建关卡时能统一 kill，避免残留
	_active_tween = _start_active_tween()
	_active_tween.tween_interval(0.8 * _vfx().effect_time_scale)
	await _active_tween.finished


## 特殊波次消除：先按特殊方块类型闪色，再统一跌出（有顺序、有对应特效感）
## time_scale 用于多波次时大幅加速（如 ×0.5）
func play_special_wave_eliminate(cells: Array[Vector2i], wave_type: CellData.SpecialType, time_scale: float = 1.0) -> void:
	if cells.is_empty():
		return
	var flash_tween := create_tween().set_parallel(true)
	for pos in cells:
		var view := _ensure_cell_view(pos)
		flash_tween.tween_property(view, "modulate", _wave_color(wave_type), 0.08 * _vfx().effect_time_scale * time_scale)
	await flash_tween.finished
	await play_eliminate(cells, time_scale)


func _wave_color(wave_type: CellData.SpecialType) -> Color:
	match wave_type:
		CellData.SpecialType.BOMB:
			return Color(1.8, 0.6, 0.2)   # 橙
		CellData.SpecialType.PROPELLER:
			return Color(0.3, 1.6, 0.8)   # 绿
		CellData.SpecialType.ROW_BOMB:
			return Color(1.8, 1.4, 0.2)   # 黄
		CellData.SpecialType.COL_BOMB:
			return Color(0.4, 0.8, 1.8)   # 蓝
		_:
			return Color.WHITE


## 指引到达目标后的黄色闪光（随后再消除该任务方块）
func play_task_flash(pos: Vector2i) -> void:
	var view := _view_at_slot(pos)
	if view == null:
		return
	# 纳入 _active_tween，build() 重建关卡时能统一 kill，避免短效 tween 残留
	_active_tween = _start_active_tween()
	_active_tween.tween_property(view, "modulate", Color(1.5, 1.2, 0.3), 0.12)
	_active_tween.tween_property(view, "modulate", Color.WHITE, 0.12)


func _slot_pos(pos: Vector2i) -> Vector2:
	return Vector2(pos.x * cell_size, pos.y * cell_size)


func _slot_center(pos: Vector2i) -> Vector2:
	return _slot_pos(pos) + Vector2(cell_size, cell_size) * 0.5


func _slot_from_position(p: Vector2) -> Vector2i:
	var gx := int(round(p.x / cell_size))
	var gy := int(round(p.y / cell_size))
	if gx < 0 or gx >= _cols or gy < 0 or gy >= _rows:
		return Vector2i(-1, -1)
	return Vector2i(gx, gy)


func _reset_transforms() -> void:
	for y in _rows:
		for x in _cols:
			var view: CellView = _cells[y][x]
			if view == null:
				continue
			view.scale = Vector2.ONE
			view.modulate = Color.WHITE


func _viewport_size() -> Vector2:
	var viewport := get_viewport()
	if viewport == null:
		return Vector2(1280, 720)
	return viewport.get_visible_rect().size


## 拖拽期间逐帧更新反馈：相邻时抖动双方，非相邻时拖动块轻微跟随鼠标
func _process(_delta: float) -> void:
	if _dragging and _press_cell != Vector2i(-1, -1) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		# 松手事件可能丢失（如在窗口外松手）：自动复位并结算，避免贴图悬浮
		var from := _press_cell
		var release := _grid_from_world(get_global_mouse_position())
		_reset_drag_feedback()
		var target := _drag_target_from_release(from, release)
		if target != Vector2i(-1, -1):
			swipe_released.emit(from, target)
		_press_cell = Vector2i(-1, -1)
		return
	if not _dragging or _press_cell == Vector2i(-1, -1):
		return
	var hover := _grid_from_world(get_global_mouse_position())
	var dragged: CellView = _cells[_press_cell.y][_press_cell.x]
	if hover != Vector2i(-1, -1) and hover != _press_cell and _manhattan(hover, _press_cell) == 1:
		# 与相邻目标重叠：拖动块与目标块轻微抖动（预告匹配/交换）
		dragged.position = _slot_pos(_press_cell)
		var target: CellView = _cells[hover.y][hover.x]
		_set_jitter([dragged, target])
		_hover_cell = hover
		return
	# 拖动块跟随鼠标 + 持续轻微震动（未对准相邻格也有“手持抖动”手感）
	_stop_jitter()
	dragged.position = _drag_follow_pos() + _drag_shake_offset()
	_hover_cell = hover


## 拖动块跟随鼠标的目标位置（偏移钳制在 ±14px）
func _drag_follow_pos() -> Vector2:
	var mouse := to_local(get_global_mouse_position())
	var base := _slot_pos(_press_cell)
	var offset := (mouse - (base + Vector2(cell_size, cell_size) * 0.5)).clamp(Vector2(-14, -14), Vector2(14, 14))
	return base + offset


## 跟随鼠标时的持续轻微震动偏移：相位每帧推进，x/y 用不同频率，形成自然的“手持抖动”
func _drag_shake_offset() -> Vector2:
	const AMP := 2.5
	_drag_shake_phase += 0.35
	return Vector2(sin(_drag_shake_phase) * AMP, cos(_drag_shake_phase * 1.37) * AMP)


func _manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


## 让一组方块同时轻微抖动（循环往复）
func _set_jitter(views: Array[CellView]) -> void:
	_stop_jitter()
	for view in views:
		var base := view.position
		_jittered.append({"view": view, "base": base})
		var tween := create_tween().set_loops()
		tween.tween_property(view, "position", base + Vector2(randf_range(-3.5, 3.5), randf_range(-3.5, 3.5)), 0.05)
		tween.tween_property(view, "position", base, 0.05)
		_jitter_tweens.append(tween)


func _stop_jitter() -> void:
	for tween in _jitter_tweens:
		tween.kill()
	_jitter_tweens.clear()
	for entry in _jittered:
		entry["view"].position = entry["base"]
	_jittered.clear()


func _reset_drag_feedback() -> void:
	_dragging = false
	set_process(false)  # 非拖拽时停止逐帧反馈
	_hover_cell = Vector2i(-1, -1)
	_stop_jitter()
	if _press_cell != Vector2i(-1, -1):
		var dragged: CellView = _cells[_press_cell.y][_press_cell.x]
		dragged.position = _slot_pos(_press_cell)
		dragged.scale = Vector2.ONE
		dragged.z_index = 0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if _input_locked:
				return
			_press_cell = _grid_from_world(get_global_mouse_position())
			if _press_cell != Vector2i(-1, -1):
				cell_pressed.emit(_press_cell, event.double_click)
				_dragging = true
				set_process(true)
				_hover_cell = _press_cell
				_cells[_press_cell.y][_press_cell.x].z_index = 5
		else:
			var release := _grid_from_world(get_global_mouse_position())
			_reset_drag_feedback()
			if _press_cell != Vector2i(-1, -1):
				var target := _drag_target_from_release(_press_cell, release)
				if target != Vector2i(-1, -1):
					swipe_released.emit(_press_cell, target)
			_press_cell = Vector2i(-1, -1)


## 松手判定：优先按拖拽方向（无需精确对准目标格），再回退到鼠标所在格
func _drag_target_from_release(from: Vector2i, release: Vector2i) -> Vector2i:
	if release != from and release != Vector2i(-1, -1):
		return release
	var local := to_local(get_global_mouse_position())
	var delta := local - _slot_center(from)
	var threshold := cell_size * 0.35
	if absf(delta.x) >= absf(delta.y) and absf(delta.x) > threshold:
		var target := from + Vector2i(1 if delta.x > 0.0 else -1, 0)
		if _in_bounds(target):
			return target
	elif absf(delta.y) > threshold:
		var target := from + Vector2i(0, 1 if delta.y > 0.0 else -1)
		if _in_bounds(target):
			return target
	return Vector2i(-1, -1)


func _in_bounds(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.x < _cols and pos.y >= 0 and pos.y < _rows


func _grid_from_world(world: Vector2) -> Vector2i:
	var local := world - global_position
	var gx := int(floor(local.x / cell_size))
	var gy := int(floor(local.y / cell_size))
	if gx < 0 or gx >= _cols or gy < 0 or gy >= _rows:
		return Vector2i(-1, -1)
	return Vector2i(gx, gy)
