class_name SpecialDetector
extends RefCounted

## 特殊方块合成检测：根据本回合被匹配的格子集合，识别四种合成模式。
## 模式（均支持镜像/旋转）：
##   - 炸弹 BOMB      ：T 形 5 格（[00x][xxx][00x] 及其镜像/旋转）→ 5×5 爆炸
##   - 螺旋桨 PROPELLER：2×3/3×2 缺一角（8 种镜像）        → 周围4格消除 + 随机消 1 任务
##   - 横排炸弹 ROW_BOMB：竖着 4 连                        → 消除整行
##   - 竖列炸弹 COL_BOMB：横着 4 连                        → 消除整列
## 优先级：T 形（大炸弹）> L 形（螺旋桨）> 4 连（行列炸弹），
## 一个格子最多合成一个特殊方块（后检测跳过已占用位置）。

class SpecialFormation:
	var special_type: CellData.SpecialType = CellData.SpecialType.NONE
	var pos: Vector2i = Vector2i.ZERO
	var source_cells: Array[Vector2i] = []


const _ARMS: Array[Vector2i] = [
	Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0),
]


## matched：本回合被匹配的格子（已去重）。
## preferred：优先生成位置（通常为本次交换的两格）；交换格属于匹配集时，特殊方块生成在该格。
func detect(board: BoardData, matched: Array[Vector2i], preferred: Array[Vector2i] = []) -> Array[SpecialFormation]:
	var result: Array[SpecialFormation] = []
	var by_color := _group_by_color(board, matched)
	var consumed: Dictionary = {}

	# 1) T 形（大炸弹）优先
	for color_id in by_color:
		var cells := _typed_cells(by_color[color_id])
		for formation in _detect_t_shapes(cells):
			if not consumed.has(formation.pos):
				consumed[formation.pos] = true
				result.append(formation)

	# 2) L 形（螺旋桨）：匹配格 + 相邻同色格组成的 2×3 缺一角，
	#    同一回合内与普通三消同步合成，避免被先结算吞掉
	for color_id in by_color:
		var matched_cells := _typed_cells(by_color[color_id])
		var extended := _extend_matched(board, matched_cells)
		for formation in _detect_l_shapes(extended, matched_cells):
			if not consumed.has(formation.pos):
				consumed[formation.pos] = true
				result.append(formation)

	# 3) 4 连及以上（行列炸弹）最后
	for color_id in by_color:
		var cells := _typed_cells(by_color[color_id])
		for formation in _detect_runs(cells):
			if not consumed.has(formation.pos):
				consumed[formation.pos] = true
				result.append(formation)

	return _apply_preferred_positions(result, matched, preferred)


## 合成位置优先落在“玩家交换的那一格”：交换格属于本次匹配集时，把特殊方块生成位置移到该格；
## preferred 为空（连锁触发的合成、点击触发等）时保持几何锚点（T 交点 / L 内角 / 4 连中点）。
func _apply_preferred_positions(formations: Array[SpecialFormation], matched: Array[Vector2i], preferred: Array[Vector2i]) -> Array[SpecialFormation]:
	if preferred.is_empty():
		return formations
	var matched_set := _to_set(matched)
	var used: Dictionary = {}
	var out: Array[SpecialFormation] = []
	for formation in formations:
		# 几何锚点已被前面占用则跳过（防御，原检测已按锚点去重）
		if used.has(formation.pos):
			continue
		if not preferred.has(formation.pos):
			for p in preferred:
				if matched_set.has(p) and not used.has(p):
					formation.pos = p
					break
		used[formation.pos] = true
		out.append(formation)
	return out


## 按颜色分组匹配格子
func _group_by_color(board: BoardData, matched: Array[Vector2i]) -> Dictionary:
	var by_color: Dictionary = {}
	for pos in matched:
		var cell := board.get_cell(pos)
		if cell == null or cell.cell_type != CellData.CellType.NORMAL or cell.is_special():
			continue
		if not by_color.has(cell.color_id):
			by_color[cell.color_id] = []
		by_color[cell.color_id].append(pos)
	return by_color


## 把 Dictionary 中取出的未类型化数组转换为 Array[Vector2i]
func _typed_cells(raw: Array) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for p in raw:
		result.append(p)
	return result


func _to_set(cells: Array[Vector2i]) -> Dictionary:
	var set: Dictionary = {}
	for pos in cells:
		set[pos] = true
	return set


## 检测 ≥4 连：横向 4 连 → COL_BOMB，纵向 4 连 → ROW_BOMB
func _detect_runs(cells: Array[Vector2i]) -> Array[SpecialFormation]:
	var set := _to_set(cells)
	var used: Dictionary = {}
	var result: Array[SpecialFormation] = []
	for pos in cells:
		if used.has(pos):
			continue
		var h_run := _run_through(set, pos, Vector2i.RIGHT)
		if h_run.size() >= 4:
			result.append(_make_run_formation(h_run, CellData.SpecialType.COL_BOMB))
			for p in h_run:
				used[p] = true
			continue
		var v_run := _run_through(set, pos, Vector2i.DOWN)
		if v_run.size() >= 4:
			result.append(_make_run_formation(v_run, CellData.SpecialType.ROW_BOMB))
			for p in v_run:
				used[p] = true
	return result


func _run_through(set: Dictionary, start: Vector2i, dir: Vector2i) -> Array[Vector2i]:
	# 先回溯到起点
	var run_start := start
	while set.has(run_start - dir):
		run_start -= dir
	var run: Array[Vector2i] = []
	var cursor := run_start
	while set.has(cursor):
		run.append(cursor)
		cursor += dir
	return run


func _make_run_formation(run: Array[Vector2i], special_type: CellData.SpecialType) -> SpecialFormation:
	var formation := SpecialFormation.new()
	formation.special_type = special_type
	formation.pos = run[run.size() / 2]
	formation.source_cells = run
	return formation


## 检测 T 形：横向 3 连与纵向 3 连交叉于一点（[00x][xxx][00x] 类）→ 炸弹
func _detect_t_shapes(cells: Array[Vector2i]) -> Array[SpecialFormation]:
	var set := _to_set(cells)
	var result: Array[SpecialFormation] = []
	for center in cells:
		var h_len := 1 + _run_extent(set, center, Vector2i.LEFT) + _run_extent(set, center, Vector2i.RIGHT)
		var v_len := 1 + _run_extent(set, center, Vector2i.UP) + _run_extent(set, center, Vector2i.DOWN)
		if h_len < 3 or v_len < 3:
			continue
		var formation := SpecialFormation.new()
		formation.special_type = CellData.SpecialType.BOMB
		formation.pos = center
		formation.source_cells = [center]
		for dir in _ARMS:
			if set.has(center + dir):
				formation.source_cells.append(center + dir)
		result.append(formation)
	return result


## 从 center 沿 dir 方向连续同色格数（不含 center 本身）
func _run_extent(set: Dictionary, center: Vector2i, dir: Vector2i) -> int:
	var count := 0
	var cursor := center + dir
	while set.has(cursor):
		count += 1
		cursor += dir
	return count


## 把匹配格上下左右的同色普通格并入候选，用于识别“L 形 + 相邻同色”的空间图案
func _extend_matched(board: BoardData, cells: Array[Vector2i]) -> Array[Vector2i]:
	var set := _to_set(cells)
	var dirs: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
	var extended := cells.duplicate()
	for pos in cells:
		var cell := board.get_cell(pos)
		if cell == null:
			continue
		for dir in dirs:
			var neighbor_pos := pos + dir
			var neighbor := board.get_cell(neighbor_pos)
			if neighbor == null or neighbor.is_task() or neighbor.is_special():
				continue
			if neighbor.cell_type != CellData.CellType.NORMAL:
				continue
			if neighbor.color_id != cell.color_id:
				continue
			if not set.has(neighbor_pos):
				set[neighbor_pos] = true
				extended.append(neighbor_pos)
	return extended


## 检测 L 形：2×3 与 3×2 窗口缺任意一角（5 格同色，其中至少 3 格为本回合匹配格）→ 螺旋桨
func _detect_l_shapes(cells: Array[Vector2i], matched_cells: Array[Vector2i]) -> Array[SpecialFormation]:
	var set := _to_set(cells)
	var matched := _to_set(matched_cells)
	var result: Array[SpecialFormation] = []
	var checked_windows: Dictionary = {}
	for pos in cells:
		# 两种朝向：3 列 × 2 行 与 2 列 × 3 行（旋转 90°）
		for window_size in [[3, 2], [2, 3]]:
			var width: int = window_size[0]
			var height: int = window_size[1]
			for dy in range(-(height - 1), 1):
				for dx in range(-(width - 1), 1):
					var anchor := pos + Vector2i(dx, dy)
					var key := "%d_%d_%d_%d" % [width, height, anchor.x, anchor.y]
					if checked_windows.has(key):
						continue
					checked_windows[key] = true
					var corners := [
						anchor,
						anchor + Vector2i(width - 1, 0),
						anchor + Vector2i(0, height - 1),
						anchor + Vector2i(width - 1, height - 1),
					]
					var all_cells: Array[Vector2i] = []
					for cy in height:
						for cx in width:
							all_cells.append(anchor + Vector2i(cx, cy))
					var mids: Array[Vector2i] = []
					for wpos in all_cells:
						if not corners.has(wpos):
							mids.append(wpos)
					var present_count := 0
					var missing := Vector2i(-1, -1)
					for corner in corners:
						if set.has(corner):
							present_count += 1
						else:
							missing = corner
					# 恰好缺一个角，且两个中间格都在图案内（5 格同色）
					if present_count != 3 or not set.has(mids[0]) or not set.has(mids[1]):
						continue
					# 至少 3 格来自本回合真实匹配，避免随机构图误判
					var matched_in_window := 0
					for wpos in all_cells:
						if set.has(wpos) and matched.has(wpos):
							matched_in_window += 1
					if matched_in_window < 3:
						continue
					var formation := SpecialFormation.new()
					formation.special_type = CellData.SpecialType.PROPELLER
					formation.pos = _opposite_corner(corners, missing)
					for wpos in all_cells:
						if set.has(wpos):
							formation.source_cells.append(wpos)
					result.append(formation)
	return result


## 缺失角的对角即 L 形的内角（螺旋桨生成位置）
func _opposite_corner(corners: Array, missing: Vector2i) -> Vector2i:
	for corner in corners:
		if corner == missing:
			continue
		if corner.x != missing.x and corner.y != missing.y:
			return corner
	return corners[0]
