class_name CellData
extends RefCounted

## 单个格子的数据（纯数据，无表现逻辑）。
## 逻辑层所有对棋盘的操作都作用于这些 CellData 对象。

enum CellType { EMPTY, NORMAL, TASK }

enum SpecialType { NONE, BOMB, PROPELLER, ROW_BOMB, COL_BOMB }

## 格子类型
var cell_type: CellType = CellType.EMPTY

## 普通方块的颜色索引（0..color_count-1）；任务方块恒为 -1
var color_id: int = -1

## 特殊方块类型（普通方块为 NONE）
var special: SpecialType = SpecialType.NONE

## 本轮是否已被标记为待消除（内部使用）
var matched: bool = false


func is_empty() -> bool:
	return cell_type == CellType.EMPTY


func is_task() -> bool:
	return cell_type == CellType.TASK


func is_special() -> bool:
	return special != SpecialType.NONE


## 重置为空位
func reset() -> void:
	cell_type = CellType.EMPTY
	color_id = -1
	special = SpecialType.NONE
	matched = false


## 设为普通方块
func make_normal(p_color_id: int) -> void:
	cell_type = CellType.NORMAL
	color_id = p_color_id
	special = SpecialType.NONE
	matched = false


## 设为任务方块（固定障碍）
func make_task() -> void:
	cell_type = CellType.TASK
	color_id = -1
	special = SpecialType.NONE
	matched = false
