extends SceneTree

## 组合技视图补位回归测试：螺旋桨 × 行列炸弹把炸弹放到“阶段 1 已消除”的槽位时，
## 修复前会因 _cells[pos] 为 null 触发 “snapshot_color in base Nil”；修复后应补位可见视图并正常播完。
## 运行：godot --headless --path . -s res://tests/combo_placement_check.gd

var _fails: int = 0


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	var watchdog := create_timer(25.0)
	watchdog.timeout.connect(func() -> void:
		push_error("COMBO PLACEMENT CHECK: 看门狗超时（可能复现崩溃）")
		quit(3))
	await process_frame

	# 任务固定在螺旋桨同行但不相邻 -> ROW_BOMB 放置候选强制 = 螺旋桨原槽位（阶段1已清空）
	var config := LevelConfig.new()
	config.rows = 8
	config.cols = 9
	config.color_count = 4
	config.task_positions = [Vector2i(0, 4)]
	config.task_target = 1
	var model := BoardModel.new()
	model.setup(config)
	var board_script: GDScript = load("res://scripts/view/board_view.gd")
	var board = board_script.new()
	root.add_child(board)
	board.build(model)
	await process_frame

	var prop_pos := Vector2i(4, 4)
	var bomb_pos := Vector2i(5, 4)
	model.board.get_cell(prop_pos).special = CellData.SpecialType.PROPELLER
	model.board.get_cell(prop_pos).color_id = -1
	model.board.get_cell(bomb_pos).special = CellData.SpecialType.ROW_BOMB
	model.board.get_cell(bomb_pos).color_id = -1
	board.sync()

	var record := BoardModel.ChainRecord.new()
	var result := model.combo_propeller_line_bomb(prop_pos, bomb_pos, CellData.SpecialType.ROW_BOMB, record)
	var eliminated: Array[Vector2i] = result["eliminated"]
	var placed_pos: Vector2i = result["placed"]["pos"]
	if placed_pos != prop_pos:
		_fail("测试场景应强制放置位置 = 螺旋桨原槽位，实际 %s" % str(placed_pos))
		quit(_fails)
		return

	# 阶段 1：消除周围 4 格 + 两个特殊方块（视图回池并清空 _cells 引用）
	await board.play_eliminate(eliminated)
	if board._cells[prop_pos.y][prop_pos.x] != null:
		_fail("阶段 1 后放置槽位引用应已清空（崩溃场景前置条件）")

	# 放置动画（修复点：应补位出可见视图）
	board.sync()
	var pool: Node = root.get_node("ParticlePool")
	var before_fx: int = pool.get_stats()["in_use"]
	board.play_special_appear(placed_pos)
	if pool.get_stats()["in_use"] <= before_fx:
		_fail("生成特殊方块时应发射烟花粒子")
	await create_timer(0.4).timeout
	var placed_view = board._cells[placed_pos.y][placed_pos.x]
	if placed_view == null:
		_fail("放置炸弹后槽位应补位出视图")
	var placed_cell: CellData = model.board.get_cell(placed_pos)
	if placed_cell == null or placed_cell.special != CellData.SpecialType.ROW_BOMB:
		_fail("放置槽位模型应为横排炸弹")

	# 触发放置炸弹 -> 波次消除（修复点：不再报 snapshot_color on Nil）
	var tresult := model.trigger_special(placed_pos, record)
	var waves: Array = tresult["waves"]
	if waves.is_empty():
		_fail("放置炸弹应产生波次")
	for wave in waves:
		var anim_cells: Array[Vector2i] = []
		anim_cells.append_array(wave["cells"])
		anim_cells.append(wave["pos"])
		await board.play_special_wave_eliminate(anim_cells, wave["type"], 1.0)
	if model.task_cleared < 1:
		_fail("行列消除应清除任务")

	await create_timer(1.0).timeout  # 等残余动画/粒子播完
	if _fails == 0:
		print("COMBO PLACEMENT CHECK OK")
	else:
		push_error("COMBO PLACEMENT CHECK FAILED: %d 项失败" % _fails)
	quit(_fails)


func _fail(reason: String) -> void:
	_fails += 1
	push_error("FAIL: " + reason)
