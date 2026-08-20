class_name BoardModel
extends RefCounted

## 棋盘逻辑模型：负责所有游戏规则与数据变化（纯逻辑，无渲染）。
## 表现层监听信号做动画；本类不引用任何 Node / 场景。
## 架构约定：逻辑层发出信号 -> 表现层驱动 Tween/粒子 -> 动画完成后通知状态机。
##
## 同步 API（trigger_special_at / resolve_chain）供测试使用；
## GameController 使用 step_* / trigger_special 逐步骤驱动，配合动画。

signal board_built
signal board_changed
signal swap_performed(a: Vector2i, b: Vector2i)
signal swap_reverted(a: Vector2i, b: Vector2i)
signal cells_eliminated(positions: Array[Vector2i])
signal special_activated(pos: Vector2i, special_type: int)
signal special_formed(pos: Vector2i, special_type: int)
signal task_progress_changed(current: int, target: int)
signal level_completed
signal fall_moves(moves: Array)

## 一次连锁过程的记录（供测试 / 未来动画回放）
class ChainRecord:
	var rounds: int = 0
	var formed_specials: Array[SpecialDetector.SpecialFormation] = []
	var eliminated: Array[Vector2i] = []
	var task_cleared_positions: Array[Vector2i] = []
	## 特殊方块优先生成位置（交换触发的第一轮用交换格，之后清空回几何锚点）
	var preferred_special_positions: Array[Vector2i] = []


const _INVALID := Vector2i(-1, -1)
const _MAX_CHAIN_ROUNDS := 100

var config: LevelConfig
var board: BoardData

## 任务方块“相邻消除”规则开关（匹配格相邻的任务方块也会被消除）
var task_clears_adjacent: bool = true

## 已消除的任务方块数量
var task_cleared: int = 0

## 最近一次 step_fall 的移动记录：{from, to, is_new, cell}
var last_fall_moves: Array[Dictionary] = []

var _match_detector := MatchDetector.new()
var _special_detector := SpecialDetector.new()
var _rng := RandomNumberGenerator.new()
var _win_emitted: bool = false
var _fall_logic: BoardFallLogic


func _init() -> void:
	_fall_logic = BoardFallLogic.new()


## 按配置生成棋盘（任务方块固定 + 普通随机且保证无初始三消）
func setup(p_config: LevelConfig) -> void:
	config = p_config
	task_cleared = 0
	_win_emitted = false
	last_fall_moves.clear()
	if config.random_seed != 0:
		_rng.seed = config.random_seed
	else:
		_rng.randomize()
	_generate_board(config.task_positions.duplicate())
	# 开局保证至少存在一个可行交换：无可交换则自动重排（最多 10 次）
	var reshuffles := 0
	while find_possible_move() == Vector2i(-1, -1) and reshuffles < 10:
		reshuffles += 1
		_generate_board(config.task_positions.duplicate())
	_bind_fall_logic()
	board_built.emit()
	# 注意：不在 setup 中发射进度信号——此时 HUD 尚未连接，真实首帧由
	# GameController.start_game 的 deferred 补发（避免“0/N”闪现/双发）。


## 死循环/超限兜底：保留任务与进度，仅重排普通方块（保证无初始三消、有可行交换）
func reshuffle_board() -> void:
	# 存活任务 = 尚未清除的任务（_eliminate_positions 已同步剪枝 board.task_positions）
	var surviving := board.task_positions.duplicate()
	_generate_board(surviving)
	var reshuffles := 0
	while find_possible_move() == Vector2i(-1, -1) and reshuffles < 10:
		reshuffles += 1
		_generate_board(surviving)
	_bind_fall_logic()
	board_changed.emit()


## 流水逻辑绑定上下文（棋盘变化后刷新；不持有 BoardModel，避免循环引用）
func _bind_fall_logic() -> void:
	_fall_logic.bind(board, last_fall_moves, _rng, config.color_count)


## 生成棋盘：按给定任务位置放置任务，其余普通随机（保证无初始三消）。
## setup 传完整 config.task_positions；reshuffle 传“存活任务”，
## 保证显示剩余数（target - cleared）恒等于场上任务数。
func _generate_board(p_task_positions: Array[Vector2i]) -> void:
	board = BoardData.new(config.rows, config.cols)
	board.task_positions = p_task_positions.duplicate()
	for pos in board.task_positions:
		if board.in_bounds(pos):
			board.get_cell(pos).make_task()
	for y in board.rows:
		for x in board.cols:
			var pos := Vector2i(x, y)
			var cell := board.get_cell(pos)
			if cell.is_task():
				continue
			cell.make_normal(_color_avoiding_initial(x, y))


## 初始生成时避免三消：排除左/上两个相同颜色的情况
func _color_avoiding_initial(x: int, y: int) -> int:
	var banned: Array[int] = []
	if x >= 2:
		var left := board.get_cell(Vector2i(x - 1, y))
		var left2 := board.get_cell(Vector2i(x - 2, y))
		if left.color_id == left2.color_id and left.color_id >= 0:
			banned.append(left.color_id)
	if y >= 2:
		var up := board.get_cell(Vector2i(x, y - 1))
		var up2 := board.get_cell(Vector2i(x, y - 2))
		if up.color_id == up2.color_id and up.color_id >= 0:
			banned.append(up.color_id)
	var pool: Array[int] = []
	for c in config.color_count:
		if not banned.has(c):
			pool.append(c)
	return pool[_rng.randi_range(0, pool.size() - 1)]


## 交换两格：相邻、非任务，且交换后能产生匹配（或任一方为特殊方块时 force 直接成立）。
## force=true 表示“特殊方块直接交换触发”——交换成立即可，不要求产生匹配。
func try_swap(a: Vector2i, b: Vector2i, force: bool = false) -> bool:
	if not are_adjacent(a, b):
		return false
	var ca := board.get_cell(a)
	var cb := board.get_cell(b)
	if ca == null or cb == null:
		return false
	if ca.is_task() or cb.is_task():
		return false
	board.move_cell(a, b)
	var both_special := ca.is_special() and cb.is_special()
	if force or both_special or _has_match():
		swap_performed.emit(a, b)
		return true
	else:
		board.move_cell(a, b)  # 换回
		swap_reverted.emit(a, b)
		return false


## 直接触发一个特殊方块：释放效果并消除波及格（不含下落与后续连锁，由调用方编排）。
## 效果区域内若存在其他特殊方块，会被 AOE 波及并依次连锁引爆。
## 螺旋桨的随机任务方块不在此处消除，而是作为 guided_tasks 延迟结算（供指引特效）。
## 返回 {"eliminated": 消除总数, "guided_tasks": ..., "waves": 按触发顺序分组的波次}。
## waves 的每一项 {"pos", "type", "cells"}：表现层可逐波播放动画，避免多特殊方块同时爆发卡顿。
func trigger_special(pos: Vector2i, record: ChainRecord) -> Dictionary:
	var start_cell := board.get_cell(pos)
	if start_cell == null or not start_cell.is_special():
		return {"eliminated": [], "guided_tasks": [], "waves": []}
	var queue: Array[Vector2i] = [pos]
	var expanded: Dictionary = {pos: true}
	var waves: Array[Dictionary] = []
	var propeller_waves: Array[int] = []
	# claimed: 每个格子归属的波次索引（首个波及它的特殊方块）
	var claimed: Dictionary = {pos: 0}
	var head := 0
	while head < queue.size():
		var p: Vector2i = queue[head]
		head += 1
		var cell := board.get_cell(p)
		if cell == null:
			continue
		if cell.is_special():
			var special_type: CellData.SpecialType = cell.special
			special_activated.emit(p, special_type)
			cell.reset()
			var wave_index := waves.size()
			waves.append({"pos": p, "type": special_type, "cells": [p]})
			if special_type == CellData.SpecialType.PROPELLER:
				# 随机任务方块延迟结算：任务挑选挪到“消除集算完”之后统一排除
				propeller_waves.append(wave_index)
			for effect_pos in _effect_cells(p, special_type):
				if not expanded.has(effect_pos):
					expanded[effect_pos] = true
					queue.append(effect_pos)
					claimed[effect_pos] = wave_index
		else:
			var w: int = claimed.get(p, 0)
			waves[w]["cells"].append(p)
	# 嵌套特殊方块的位置由其自身波次负责表现，从父波次中剔除
	var special_positions: Dictionary = {}
	for wave in waves:
		special_positions[wave["pos"]] = true
	# 阶段2：计算每个波次的消除集（含相邻任务扩展），并汇总“本次会被消除”的位置
	var prepared: Array[Dictionary] = []
	var will_eliminate: Dictionary = {}
	for wave in waves:
		var filtered: Array[Vector2i] = []
		for c in wave["cells"]:
			if c == wave["pos"] or not special_positions.has(c):
				filtered.append(c)
		var with_tasks: Array[Vector2i] = filtered.duplicate()
		# 只把“特殊方块自身相邻”的目标方块并入消除；
		# 波及范围（AOE）外一圈的任务方块不扩展清除
		var special_pos: Vector2i = wave["pos"]
		var dirs: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
		for dir in dirs:
			var n: Vector2i = special_pos + dir
			if board.is_task_at(n) and not with_tasks.has(n):
				with_tasks.append(n)
		# 去重（相邻扩展可能重复加入同一任务），保证后续保护能完整移除
		var dedup: Array[Vector2i] = []
		var seen: Dictionary = {}
		for cell_pos in with_tasks:
			if not seen.has(cell_pos):
				seen[cell_pos] = true
				dedup.append(cell_pos)
		with_tasks = dedup
		for wpos in with_tasks:
			will_eliminate[wpos] = true
		prepared.append({"wave": wave, "cells": with_tasks})
	# 阶段3：为每个螺旋桨挑选随机任务（按触发顺序，多个螺旋桨去重；
	# 优先选“本次不会被消除”的表层目标；若全部候选都会被消，
	# 兜底仍选最表层目标，并把它从波次消除集中移除，交给指引特效结算）
	var guided_tasks: Array[Dictionary] = []
	var picked_tasks: Dictionary = {}
	for wave_index in propeller_waves:
		var wave: Dictionary = waves[wave_index]
		var excluded: Dictionary = picked_tasks.duplicate()
		for wpos in will_eliminate:
			excluded[wpos] = true
		var task_pos := _pick_random_task(excluded)
		if task_pos == _INVALID:
			task_pos = _pick_random_task(picked_tasks)
			if task_pos != _INVALID:
				_protect_guided_task(task_pos, prepared, will_eliminate)
		if task_pos != _INVALID and board.is_task_at(task_pos):
			picked_tasks[task_pos] = true
			guided_tasks.append({"from": wave["pos"], "to": task_pos})
	# 阶段4：逐波执行消除
	var eliminated_total: Array[Vector2i] = []
	var final_waves: Array[Dictionary] = []
	for info in prepared:
		var wave: Dictionary = info["wave"]
		var wave_elim := _eliminate_positions(info["cells"], record)
		eliminated_total.append_array(wave_elim)
		wave["cells"] = wave_elim
		final_waves.append(wave)
	return {"eliminated": eliminated_total, "guided_tasks": guided_tasks, "waves": final_waves}


## 把即将被波次消除的任务从消除集中移除（留给指引特效结算，避免被提前消掉）
func _protect_guided_task(task_pos: Vector2i, prepared: Array[Dictionary], will_eliminate: Dictionary) -> void:
	for info in prepared:
		# 注意：从字典取数组不能赋给类型化局部变量（会复制），需无类型引用直接改原数组
		var cells = info["cells"]
		var idx: int = cells.find(task_pos)
		while idx >= 0:
			cells.remove_at(idx)
			idx = cells.find(task_pos)
	will_eliminate.erase(task_pos)


## 结算螺旋桨指引消除的任务方块（指引特效播放完成后调用）
func finish_guided_tasks(positions: Array[Vector2i], record: ChainRecord) -> Array[Vector2i]:
	return _eliminate_positions(positions, record)


## 从 guided_tasks 中提取目标任务方块位置列表
func _guided_positions(guided_tasks: Array) -> Array[Vector2i]:
	var positions: Array[Vector2i] = []
	for g in guided_tasks:
		positions.append(g["to"])
	return positions


## 螺旋桨 × 横排/竖列炸弹组合技（互换前触发，以螺旋桨为主）：
## 两个特殊方块直接消失（不触发各自特效）→ 先消螺旋桨周围 4 格 →
## 随机选一个表层任务方块 → 把行列炸弹放置到“维持螺旋桨 x/y 不变”且
## 消除线能命中该任务方块的位置（替换该处方块）→ 行列消除由调用方在放置动画后触发。
func combo_propeller_line_bomb(prop_pos: Vector2i, bomb_pos: Vector2i, bomb_type: CellData.SpecialType, record: ChainRecord) -> Dictionary:
	var phase1: Array[Vector2i] = [prop_pos, bomb_pos]
	var dirs: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
	for dir in dirs:
		var n: Vector2i = prop_pos + dir
		if board.in_bounds(n):
			phase1.append(n)
	var eliminated := _eliminate_positions(phase1, record)
	var task_pos := _pick_random_task()
	if task_pos == _INVALID:
		return {"eliminated": eliminated, "guided": {}, "placed": {"pos": Vector2i(-1, -1), "type": bomb_type}}
	var r := _combo_placement(prop_pos, task_pos, bomb_type)
	# 被替代的方块一并消除（任务方块计入进度）
	var replaced := _eliminate_positions([r], record)
	eliminated.append_array(replaced)
	# 把行列炸弹放置到 R（视觉上由 BoardView 弹入展示）
	var r_cell := board.get_cell(r)
	r_cell.make_normal(0)
	r_cell.special = bomb_type
	r_cell.color_id = -1
	return {
		"eliminated": eliminated,
		"guided": {"from": prop_pos, "to": task_pos},
		"placed": {"pos": r, "type": bomb_type},
	}


## 组合技放置位置：行列炸弹的消除线必须命中任务方块 T，
## 且维持原螺旋桨的 x（横排炸弹）或 y（竖列炸弹）不变；优先选非任务格。
func _combo_placement(prop_pos: Vector2i, task_pos: Vector2i, bomb_type: CellData.SpecialType) -> Vector2i:
	var candidates: Array[Vector2i] = []
	if bomb_type == CellData.SpecialType.ROW_BOMB:
		candidates.append(Vector2i(prop_pos.x, task_pos.y))
		if prop_pos.y == task_pos.y:
			candidates.append(prop_pos)
	else:
		candidates.append(Vector2i(task_pos.x, prop_pos.y))
		if prop_pos.x == task_pos.x:
			candidates.append(prop_pos)
	for cand in candidates:
		if cand != task_pos and not board.is_task_at(cand):
			return cand
	return candidates[0]


## 同步触发特殊方块（测试用）：效果 + 下落 + 连锁直至稳定
func trigger_special_at(pos: Vector2i) -> ChainRecord:
	var record := ChainRecord.new()
	var result := trigger_special(pos, record)
	finish_guided_tasks(_guided_positions(result["guided_tasks"]), record)
	_resolve_chain_sync(record)
	check_win()
	return record


## 同步主连锁（测试用）：消除 -> 下落 -> 再匹配，循环直至稳定
func resolve_chain() -> ChainRecord:
	var record := ChainRecord.new()
	_resolve_chain_sync(record)
	check_win()
	return record


func _resolve_chain_sync(record: ChainRecord) -> void:
	var guard := 0
	while true:
		guard += 1
		if guard > _MAX_CHAIN_ROUNDS:
			push_error("BoardModel: 连锁超过 %d 轮，疑似死循环，已强制终止" % _MAX_CHAIN_ROUNDS)
			break
		# 特殊效果/消除后可能没有新匹配，但空格必须先下落填盘
		if _count_empty() > 0:
			step_fall(record)
		var eliminated := step_matches(record)
		if eliminated.is_empty():
			break
		step_fall(record)


## 执行一轮匹配：合成特殊方块、触发被命中的特殊方块、消除。
## 返回本轮实际消除的格子；无匹配返回空数组。
func step_matches(record: ChainRecord) -> Array[Vector2i]:
	var groups := _match_detector.find_matches(board)
	if groups.is_empty():
		return []
	record.rounds += 1
	return _process_round(groups, record)


## 执行一次下落（含任务区流水 + 顶部补新），返回移动记录列表。
func step_fall(record: ChainRecord) -> Array[Dictionary]:
	last_fall_moves.clear()
	_fall_all()
	fall_moves.emit(last_fall_moves)
	return last_fall_moves


## 处理一轮：合成特殊 -> 触发特殊 -> 计算消除集 -> 执行消除
func _process_round(groups: Array[MatchDetector.MatchGroup], record: ChainRecord) -> Array[Vector2i]:
	var matched := _dedupe_group_cells(groups)
	var formations := _special_detector.detect(board, matched, record.preferred_special_positions)
	# 优先位置仅对交换后的第一轮生效，之后连锁轮次回到几何锚点
	record.preferred_special_positions.clear()
	var keep_special: Dictionary = {}
	var formation_sources: Array[Vector2i] = []
	for formation in formations:
		var formed_cell := board.get_cell(formation.pos)
		formed_cell.special = formation.special_type
		formed_cell.color_id = -1  # 特殊方块无颜色，不参与颜色匹配
		keep_special[formation.pos] = true
		record.formed_specials.append(formation)
		special_formed.emit(formation.pos, formation.special_type)
		for src in formation.source_cells:
			if src != formation.pos:
				formation_sources.append(src)

	# 触发被匹配命中的现存特殊方块（特殊方块无颜色，实际不会出现在 matched 中，保留防御逻辑）
	var effects: Array[Vector2i] = []
	for pos in matched:
		var cell := board.get_cell(pos)
		if cell.is_special() and not keep_special.has(pos):
			special_activated.emit(pos, cell.special)
			effects.append_array(_effect_cells(pos, cell.special))

	var to_eliminate: Array[Vector2i] = matched.duplicate()
	# 合成图案的全部源格一并消除（含未匹配的相邻同色格），仅保留特殊方块本身
	to_eliminate.append_array(formation_sources)
	to_eliminate.append_array(effects)
	if task_clears_adjacent:
		_expand_adjacent_tasks(to_eliminate)

	# 新合成的特殊方块保留在棋盘上，不参与本次消除
	var filtered: Array[Vector2i] = []
	for pos in to_eliminate:
		if not keep_special.has(pos):
			filtered.append(pos)
	return _eliminate_positions(filtered, record)


func _eliminate_positions(positions: Array[Vector2i], record: ChainRecord) -> Array[Vector2i]:
	var seen: Dictionary = {}
	var final_positions: Array[Vector2i] = []
	for pos in positions:
		if not board.in_bounds(pos) or seen.has(pos):
			continue
		seen[pos] = true
		var cell := board.get_cell(pos)
		if cell.is_empty():
			continue
		final_positions.append(pos)
		if cell.is_task():
			task_cleared += 1
			record.task_cleared_positions.append(pos)
			task_progress_changed.emit(task_cleared, config.task_target)
			# 同步移除已消除任务格，保持 board.task_positions 恒为“存活任务”
			board.task_positions.erase(pos)
		cell.reset()
		record.eliminated.append(pos)
	if not final_positions.is_empty():
		cells_eliminated.emit(final_positions)
	return final_positions


## 任务方块相邻消除：匹配集相邻的任务方块一并消除（只扩一层）
func _expand_adjacent_tasks(to_eliminate: Array[Vector2i]) -> void:
	var extra: Array[Vector2i] = []
	for pos in to_eliminate:
		if not board.in_bounds(pos):
			continue
		var dirs: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
		for dir in dirs:
			var neighbor := pos + dir
			if board.is_task_at(neighbor):
				extra.append(neighbor)
	to_eliminate.append_array(extra)


## 特殊效果覆盖区域
func _effect_cells(pos: Vector2i, special_type: CellData.SpecialType) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	match special_type:
		CellData.SpecialType.BOMB:
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var p := pos + Vector2i(dx, dy)
					if board.in_bounds(p):
						cells.append(p)
		CellData.SpecialType.PROPELLER:
			# 只消除周围 4 格（上/下/左/右）；随机任务方块由 trigger_special 延迟结算
			cells.append(pos + Vector2i.UP)
			cells.append(pos + Vector2i.DOWN)
			cells.append(pos + Vector2i.LEFT)
			cells.append(pos + Vector2i.RIGHT)
		CellData.SpecialType.ROW_BOMB:
			for x in board.cols:
				cells.append(Vector2i(x, pos.y))
		CellData.SpecialType.COL_BOMB:
			for y in board.rows:
				cells.append(Vector2i(pos.x, y))
	return cells


## 随机挑一个仍存在的任务方块（螺旋桨附带效果）；excluded 用于同一次触发中多个螺旋桨去重。
## 优先“最表面”：暴露面最大、同分取最上方，避免在任务区深处留洞。
func _pick_random_task(excluded: Dictionary = {}) -> Vector2i:
	var best: Array[Vector2i] = []
	var best_exposure := -1
	var best_y := 999999
	for pos in board.task_positions:
		if not board.is_task_at(pos):
			continue
		if excluded.has(pos):
			continue
		var exposure := _task_exposure(pos)
		if exposure > best_exposure:
			best = [pos]
			best_exposure = exposure
			best_y = pos.y
		elif exposure == best_exposure:
			if pos.y < best_y:
				best = [pos]
				best_y = pos.y
			elif pos.y == best_y:
				best.append(pos)
	if best.is_empty():
		return _INVALID
	return best[_rng.randi_range(0, best.size() - 1)]


## 任务方块的“暴露面”数：上下左右相邻为非任务（含棋盘边界）即算 1 个暴露面
func _task_exposure(pos: Vector2i) -> int:
	var count := 0
	var dirs: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
	for dir in dirs:
		var n: Vector2i = pos + dir
		if not board.in_bounds(n) or not board.is_task_at(n):
			count += 1
	return count


## 整盘下落：先做一次“任务区流水”（自底向上、行内从右到左），再为剩余空格顶部补新。
func _fall_all() -> void:
	_fall_logic.sand_sweep()
	_fall_logic.fill_remaining_empties()
	board_changed.emit()


## 任务区流水（单次扫描，不含顶部补新）：供单元测试验证参考视频的流动过程。
func sand_flow() -> void:
	last_fall_moves.clear()
	_fall_logic.sand_sweep()
	fall_moves.emit(last_fall_moves)


func _count_empty() -> int:
	var count := 0
	for y in board.rows:
		for x in board.cols:
			if board.get_cell(Vector2i(x, y)).is_empty():
				count += 1
	return count


func _next_color() -> int:
	return _rng.randi_range(0, config.color_count - 1)


func _has_match() -> bool:
	return not _match_detector.find_matches(board).is_empty()


func are_adjacent(a: Vector2i, b: Vector2i) -> bool:
	var delta := a - b
	return (absi(delta.x) + absi(delta.y)) == 1


func _dedupe_group_cells(groups: Array[MatchDetector.MatchGroup]) -> Array[Vector2i]:
	var seen: Dictionary = {}
	var result: Array[Vector2i] = []
	for group in groups:
		for pos in group.cells:
			if not seen.has(pos):
				seen[pos] = true
				result.append(pos)
	return result


## 按 CellData 引用查找当前网格位置（用于交换后定位移动了的特殊方块）
func find_cell_position(cell: CellData) -> Vector2i:
	for y in board.rows:
		for x in board.cols:
			if board.get_cell(Vector2i(x, y)) == cell:
				return Vector2i(x, y)
	return _INVALID


## 寻找一个可行的交换（返回起点；无可行步返回 (-1,-1)）
func find_possible_move() -> Vector2i:
	for y in board.rows:
		for x in board.cols:
			var pos := Vector2i(x, y)
			var cell := board.get_cell(pos)
			if cell.is_task():
				continue
			var dirs: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN]
			for dir in dirs:
				var target := pos + dir
				if not board.in_bounds(target):
					continue
				var target_cell := board.get_cell(target)
				if target_cell.is_task():
					continue
				board.move_cell(pos, target)
				var valid := _has_match()
				board.move_cell(pos, target)
				if valid:
					return pos
	return _INVALID


func check_win() -> void:
	if not _win_emitted and task_cleared >= config.task_target:
		_win_emitted = true
		level_completed.emit()


## 棋盘状态指纹（用于连锁死循环检测：同一布局重复出现即为循环）
func board_state_hash() -> String:
	var parts: PackedStringArray = []
	for y in board.rows:
		var line := ""
		for x in board.cols:
			var cell := board.get_cell(Vector2i(x, y))
			if cell.is_task():
				line += "T"
			elif cell.is_special():
				line += "S%d" % int(cell.special)
			elif cell.is_empty():
				line += "."
			else:
				line += str(cell.color_id)
		parts.append(line)
	return "\n".join(parts)
