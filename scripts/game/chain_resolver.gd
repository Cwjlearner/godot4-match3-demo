class_name ChainResolver
extends RefCounted

## 连锁循环与波次调度（由 GameController 拆分）：
## - resolve_chain：消除 -> 下落 -> 再匹配，直至稳定（含 100 轮上限 + 棋盘指纹兜底）
## - play_waves：多特殊方块波次动画调度（逐波播放，多波时加速）
## - play_guided_tasks：螺旋桨指引线 -> 目标高亮 -> 结算消除该任务
## - play_fall：下落动画 + 按落点变调的落地音效

var model: BoardModel
var board_view: Node
var get_generation: Callable
## 消除音效音高：resolve_chain 在 step_matches 前预设，供 cells_eliminated 触发时使用（声音先于动画）
var pending_sfx_pitch: float = 1.0


func _init(p_model: BoardModel, p_board_view: Node, p_get_generation: Callable) -> void:
	model = p_model
	board_view = p_board_view
	get_generation = p_get_generation


func _valid(gen: int) -> bool:
	return gen == get_generation.call()


## 连锁循环：消除 -> 动画 -> 下落 -> 动画，直至棋盘稳定；重开时返回 false
func resolve_chain(record: BoardModel.ChainRecord, gen: int) -> bool:
	var guard := 0
	var seen_states: Dictionary = {}
	while true:
		guard += 1
		if guard > 100:
			push_warning("ChainResolver: 连锁超过 100 轮，已重排棋盘兜底")
			_print_board_debug()
			model.reshuffle_board()
			board_view.sync()
			break
		# 循环检测：同一棋盘布局重复出现即为死循环
		var state_hash := model.board_state_hash()
		if seen_states.has(state_hash):
			push_warning("ChainResolver: 棋盘状态重复（罕见巧合/异常），已重排棋盘兜底")
			_print_board_debug()
			model.reshuffle_board()
			board_view.sync()
			break
		seen_states[state_hash] = true
		# 消除音效音高按连锁轮数预设，由 cells_eliminated 信号在模型结算瞬间触发
		pending_sfx_pitch = minf(1.0 + float(record.rounds) * 0.1, 1.6)
		var eliminated := model.step_matches(record)
		if eliminated.is_empty():
			break
		if record.rounds >= 2:
			board_view.show_combo(record.rounds)
		if record.rounds >= 3:
			board_view.trigger_shake(6.0)
		await board_view.play_eliminate(eliminated)
		if not _valid(gen):
			return false
		await play_fall(record)
		if not _valid(gen):
			return false
	return true


## 特殊方块触发波次：逻辑已全部结算，动画逐波快速播放（特效→消除→短暂停顿）
func play_waves(waves: Array, gen: int) -> bool:
	var wave_scale := 1.0
	var wave_gap := 0.085
	if waves.size() > 1:
		wave_scale = 0.5
		wave_gap = 0.03
	for wave in waves:
		if not _valid(gen):
			return false
		var wave_pos: Vector2i = wave["pos"]
		var wave_type: int = wave["type"]
		EventBus.sfx_requested.emit(&"special", _special_pitch(wave_type))
		EventBus.special_flash.emit(wave_pos)
		board_view.trigger_shake(_special_shake(wave_type))
		board_view.play_special_fx(wave_pos, wave_type)
		# 动画格 = 该波次的消除格 + 特殊方块自身（让本体也做爆炸消失动画）
		var anim_cells: Array[Vector2i] = []
		anim_cells.append_array(wave["cells"])
		anim_cells.append(wave_pos)
		if not anim_cells.is_empty():
			await board_view.play_special_wave_eliminate(anim_cells, wave_type, wave_scale)
			if not _valid(gen):
				return false
		await board_view.get_tree().create_timer(wave_gap).timeout
		if not _valid(gen):
			return false
	return true


## 螺旋桨指引特效：依次播放“螺旋桨 -> 随机任务方块”指引线，再结算消除该任务
func play_guided_tasks(guided_tasks: Array, record: BoardModel.ChainRecord, gen: int) -> bool:
	if guided_tasks.is_empty():
		return true
	var positions: Array[Vector2i] = []
	for g in guided_tasks:
		var from: Vector2i = g["from"]
		var to: Vector2i = g["to"]
		await board_view.play_guide_effect(from, to)
		if not _valid(gen):
			return false
		# 黄色闪光到达目标后，目标短暂高亮再消除
		board_view.play_task_flash(to)
		await board_view.get_tree().create_timer(0.18).timeout
		if not _valid(gen):
			return false
		positions.append(to)
	var eliminated := model.finish_guided_tasks(positions, record)
	if not eliminated.is_empty():
		await board_view.play_eliminate(eliminated)
	return _valid(gen)


## 执行一次下落（含任务区流水 + 顶部补新），播放动画并触发落地音效
func play_fall(record: BoardModel.ChainRecord) -> bool:
	var moves := model.step_fall(record)
	if not moves.is_empty():
		await board_view.play_fall(moves)
		# 越靠近底部音高越低（更沉），参考 Kenney 模板的按行变调
		var avg_y := 0.0
		for move in moves:
			var to: Vector2i = move["to"]
			avg_y += float(to.y)
		avg_y /= float(moves.size())
		var land_pitch := clampf(1.2 - avg_y * 0.03, 0.8, 1.2)
		EventBus.sfx_requested.emit(&"land", land_pitch)
	else:
		board_view.sync()
	return true


func _special_pitch(special_type: int) -> float:
	match special_type:
		CellData.SpecialType.BOMB:
			return 0.8
		CellData.SpecialType.ROW_BOMB, CellData.SpecialType.COL_BOMB:
			return 1.15
	return 1.0


func _special_shake(special_type: int) -> float:
	match special_type:
		CellData.SpecialType.BOMB:
			return 16.0
		CellData.SpecialType.ROW_BOMB, CellData.SpecialType.COL_BOMB:
			return 11.0
	return 8.0


func _print_board_debug() -> void:
	var lines: Array[String] = []
	for y in model.board.rows:
		var line := ""
		for x in model.board.cols:
			var cell := model.board.get_cell(Vector2i(x, y))
			if cell.is_task():
				line += "T"
			elif cell.is_special():
				line += "S%d" % int(cell.special)
			elif cell.is_empty():
				line += "."
			else:
				line += str(cell.color_id)
		lines.append(line)
	print("BOARD_DEBUG_START")
	for line in lines:
		print(line)
	print("BOARD_DEBUG_END")
