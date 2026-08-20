class_name MatchDetector
extends RefCounted

## 匹配检测：在棋盘上找出所有横/竖方向 ≥3 连的普通方块组。
## 任务方块与空格不参与匹配。

class MatchGroup:
	## 组内所有格子（按线序排列）
	var cells: Array[Vector2i] = []
	## 方向：Vector2i.RIGHT = 横向，Vector2i.DOWN = 纵向
	var direction: Vector2i = Vector2i.ZERO
	var color_id: int = -1


## 返回当前棋盘上的全部匹配组（每行/每列的一条连续线算一组）
func find_matches(board: BoardData) -> Array[MatchGroup]:
	var groups: Array[MatchGroup] = []
	_find_horizontal(board, groups)
	_find_vertical(board, groups)
	return groups


func _find_horizontal(board: BoardData, groups: Array[MatchGroup]) -> void:
	for y in board.rows:
		var x := 0
		while x < board.cols:
			var start_cell := board.get_cell(Vector2i(x, y))
			if not _matchable(start_cell):
				x += 1
				continue
			var end := x
			while end + 1 < board.cols:
				var next_cell := board.get_cell(Vector2i(end + 1, y))
				if not _matchable(next_cell) or next_cell.color_id != start_cell.color_id:
					break
				end += 1
			var run_length := end - x + 1
			if run_length >= 3:
				var group := MatchGroup.new()
				group.direction = Vector2i.RIGHT
				group.color_id = start_cell.color_id
				for cx in range(x, end + 1):
					group.cells.append(Vector2i(cx, y))
				groups.append(group)
			x = end + 1


func _find_vertical(board: BoardData, groups: Array[MatchGroup]) -> void:
	for x in board.cols:
		var y := 0
		while y < board.rows:
			var start_cell := board.get_cell(Vector2i(x, y))
			if not _matchable(start_cell):
				y += 1
				continue
			var end := y
			while end + 1 < board.rows:
				var next_cell := board.get_cell(Vector2i(x, end + 1))
				if not _matchable(next_cell) or next_cell.color_id != start_cell.color_id:
					break
				end += 1
			var run_length := end - y + 1
			if run_length >= 3:
				var group := MatchGroup.new()
				group.direction = Vector2i.DOWN
				group.color_id = start_cell.color_id
				for cy in range(y, end + 1):
					group.cells.append(Vector2i(x, cy))
				groups.append(group)
			y = end + 1


## 是否可作为普通方块参与匹配
func _matchable(cell: CellData) -> bool:
	return cell != null and cell.cell_type == CellData.CellType.NORMAL and not cell.is_special()
