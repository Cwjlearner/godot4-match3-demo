class_name ComboHandler
extends RefCounted

## 特殊组合技（由 GameController 拆分）：
## - propeller_line_combo：螺旋桨 × 横排/竖列炸弹互换前触发
## - swapped_specials：两个特殊方块交换后依次触发（队列执行）

var model: BoardModel
var board_view: Node
var animator: StageAnimator
var resolver: ChainResolver
var get_generation: Callable


func _init(p_model: BoardModel, p_board_view: Node, p_animator: StageAnimator, p_resolver: ChainResolver, p_get_generation: Callable) -> void:
	model = p_model
	board_view = p_board_view
	animator = p_animator
	resolver = p_resolver
	get_generation = p_get_generation


func _valid(gen: int) -> bool:
	return gen == get_generation.call()


## 螺旋桨 × 行列炸弹组合技（互换前触发，以螺旋桨为主）：
## 先消周围 4 格与两个特殊方块 -> 指引表层任务 -> 放置行列炸弹（弹入）-> 触发行列消除
func propeller_line_combo(prop_pos: Vector2i, bomb_pos: Vector2i, bomb_type: CellData.SpecialType, gen: int) -> bool:
	var record := BoardModel.ChainRecord.new()
	var result := model.combo_propeller_line_bomb(prop_pos, bomb_pos, bomb_type, record)
	var eliminated: Array[Vector2i] = result["eliminated"]
	if not eliminated.is_empty():
		await board_view.play_eliminate(eliminated)
		if not _valid(gen):
			return false
	var guided: Dictionary = result["guided"]
	if not guided.is_empty():
		await board_view.play_guide_effect(guided["from"], guided["to"])
		if not _valid(gen):
			return false
	var placed: Dictionary = result["placed"]
	var placed_pos: Vector2i = placed["pos"]
	if placed_pos != Vector2i(-1, -1):
		board_view.sync()
		board_view.play_special_appear(placed_pos)
		await board_view.get_tree().create_timer(0.35).timeout
		if not _valid(gen):
			return false
		var line_result := model.trigger_special(placed_pos, record)
		var ok := await resolver.play_waves(line_result["waves"], gen)
		if not ok:
			return false
	await resolver.play_fall(record)
	if not _valid(gen):
		return false
	return await resolver.resolve_chain(record, gen)


## 两个特殊方块交换：依次触发（队列执行），前一个效果完全结束后再触发下一个
func swapped_specials(specials: Array, gen: int) -> bool:
	for cell in specials:
		if not _valid(gen):
			return false
		var pos := model.find_cell_position(cell)
		if pos.x < 0:
			continue  # 已被前一个效果消除
		var board_cell := model.board.get_cell(pos)
		if board_cell == null or not board_cell.is_special():
			continue
		var record := BoardModel.ChainRecord.new()
		var result := model.trigger_special(pos, record)
		var ok := await animator.play_special_flow(record, result["waves"], result["guided_tasks"], gen)
		if not ok:
			return false
	return true
