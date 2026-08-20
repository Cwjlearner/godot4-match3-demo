class_name BoardData
extends RefCounted

## 棋盘纯数据结构：行数、列数、格子网格、任务方块位置。
## 只负责存储与基本查询，不包含任何游戏规则。

var rows: int
var cols: int

## cells[row][col] -> CellData
var cells: Array[Array] = []

## 初始任务方块位置（配置驱动）
var task_positions: Array[Vector2i] = []


func _init(p_rows: int, p_cols: int) -> void:
	rows = p_rows
	cols = p_cols
	_allocate()


func _allocate() -> void:
	cells.clear()
	for y in rows:
		var row: Array[CellData] = []
		for x in cols:
			row.append(CellData.new())
		cells.append(row)


func in_bounds(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.x < cols and pos.y >= 0 and pos.y < rows


## 取格子；越界返回 null
func get_cell(pos: Vector2i) -> CellData:
	if not in_bounds(pos):
		return null
	return cells[pos.y][pos.x]


## 交换两个格子的 CellData 对象（等价于让方块“移动”）
func move_cell(from: Vector2i, to: Vector2i) -> void:
	var src := get_cell(from)
	var dst := get_cell(to)
	if src == null or dst == null:
		return
	cells[to.y][to.x] = src
	cells[from.y][from.x] = dst


func is_task_at(pos: Vector2i) -> bool:
	var cell := get_cell(pos)
	return cell != null and cell.is_task()


## 深拷贝棋盘（用于测试 / 预测交换结果）
func clone() -> BoardData:
	var copy := BoardData.new(rows, cols)
	copy.task_positions = task_positions.duplicate()
	for y in rows:
		for x in cols:
			var src := get_cell(Vector2i(x, y))
			var dst := copy.get_cell(Vector2i(x, y))
			dst.cell_type = src.cell_type
			dst.color_id = src.color_id
			dst.special = src.special
			dst.matched = src.matched
	return copy
