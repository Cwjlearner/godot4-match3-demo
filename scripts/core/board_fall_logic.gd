class_name BoardFallLogic
extends RefCounted

## 棋盘“流水下落”逻辑：从 BoardModel 中抽离，职责单一——只处理
## 任务区流水（沙粒式）扫描、斜向补位路径校验、顶部补新与移动记录。
## 由 BoardModel 持有并委托调用，对外接口（BoardModel 公开方法）保持不变。
## 注意：通过 bind() 注入上下文（棋盘/移动记录/随机数/颜色数），
## 不反向持有 BoardModel，避免循环引用导致实例无法释放。

const _INVALID := Vector2i(-1, -1)

var board: BoardData
var moves: Array[Dictionary] = []
var rng: RandomNumberGenerator
var color_count: int = 0


## 绑定上下文：棋盘变化（setup / 重排）后由 BoardModel 调用刷新
func bind(p_board: BoardData, p_moves: Array[Dictionary], p_rng: RandomNumberGenerator, p_color_count: int) -> void:
	board = p_board
	moves = p_moves
	rng = p_rng
	color_count = p_color_count


## 流水扫描：自底向上逐行、行内从右到左逐格处理空格。
## 每格填充优先级：①同列上方最近可动方块直落（遇任务即堵死）→ ②同列被任务堵住时左列斜向 → ③右列斜向。
## 同列未被任务堵住（只是空）时不斜向借位，留待顶部随机补充。
func sand_sweep() -> void:
	for y in range(board.rows - 1, -1, -1):
		for x in range(board.cols - 1, -1, -1):
			var pos := Vector2i(x, y)
			var cell := board.get_cell(pos)
			if cell == null or not cell.is_empty():
				continue
			var above := find_above_movable(x, y)
			var above_pos: Vector2i = above["pos"]
			if above_pos != _INVALID:
				move_fall(above_pos, pos)
				continue
			if not above["blocked"]:
				continue
			var left := find_diagonal_movable(x, y, -1)
			if left != _INVALID:
				move_fall(left, pos)
				continue
			var right := find_diagonal_movable(x, y, 1)
			if right != _INVALID:
				move_fall(right, pos)


## 同列上方最近可动方块；遇到任务方块即视为“堵死”（不可越障）。
## 返回 {"pos": Vector2i, "blocked": bool}。
func find_above_movable(x: int, y: int) -> Dictionary:
	for yy in range(y - 1, -1, -1):
		var cell := board.get_cell(Vector2i(x, yy))
		if cell == null:
			continue
		if cell.is_task():
			return {"pos": _INVALID, "blocked": true}
		if not cell.is_empty():
			return {"pos": Vector2i(x, yy), "blocked": false}
	return {"pos": _INVALID, "blocked": false}


## 相邻列斜向补位：沿 (x+side) 列自下而上找最近可动方块。
## 斜向是“绕行”任务方块流入，遇到任务跳过继续向上找（堵死规则只对同列直落生效）；
## 但候选方块必须存在一条不穿越任务墙的路径（can_reach），防止普通方块溜进四面都是任务的洞。
## side = -1 表示左列优先，+1 表示右列。
func find_diagonal_movable(x: int, y: int, side: int) -> Vector2i:
	var col := x + side
	if col < 0 or col >= board.cols:
		return _INVALID
	for dy in range(1, y + 1):
		var cand := Vector2i(col, y - dy)
		var cell := board.get_cell(cand)
		if cell == null:
			continue
		if cell.is_task():
			continue
		if not cell.is_empty() and can_reach(cand, Vector2i(x, y)):
			return cand
	return _INVALID


## BFS 判断 from 是否能“下移/斜下移”逐格到达 to（路径上不得穿越任务或被占用的格）
func can_reach(from: Vector2i, to: Vector2i) -> bool:
	if from == to:
		return true
	var frontier: Array[Vector2i] = [from]
	var visited: Dictionary = {from: true}
	var head := 0
	while head < frontier.size():
		var cur: Vector2i = frontier[head]
		head += 1
		if cur.y >= to.y:
			continue
		var steps: Array[Vector2i] = [cur + Vector2i(0, 1), cur + Vector2i(-1, 1), cur + Vector2i(1, 1)]
		for step in steps:
			if step == to:
				return true
			if not board.in_bounds(step):
				continue
			var cell := board.get_cell(step)
			if cell == null or not cell.is_empty():
				continue
			if not visited.has(step):
				visited[step] = true
				frontier.append(step)
	return false


## 流水后剩余空格统一由顶部补新（保证棋盘无空格；记录为从棋盘上方落下）
func fill_remaining_empties() -> void:
	for x in board.cols:
		for y in board.rows:
			var pos := Vector2i(x, y)
			var cell := board.get_cell(pos)
			if cell.is_empty():
				cell.make_normal(next_color())
				record_fall_move(Vector2i(x, -1), pos, cell, true)


func move_fall(from: Vector2i, to: Vector2i) -> void:
	var cell := board.get_cell(from)
	if cell == null or cell.is_empty():
		return
	record_fall_move(from, to, cell, false)
	board.move_cell(from, to)


func record_fall_move(from: Vector2i, to: Vector2i, cell: CellData, is_new: bool) -> void:
	moves.append({"from": from, "to": to, "is_new": is_new, "cell": cell})


## 随机补新颜色（等价于原 BoardModel._next_color）
func next_color() -> int:
	return rng.randi_range(0, color_count - 1)
