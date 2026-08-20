extends SceneTree

## 无头冒烟测试：验证核心逻辑（运行：godot --headless --path . -s res://tests/smoke_test.gd）
## 退出码 0 = 全部通过；非 0 = 失败数。

var _fails: int = 0


func _initialize() -> void:
	_test_initial_board()
	_test_special_detection()
	_test_special_trigger()
	_test_random_plays()
	_test_win_signal()
	_test_special_swap()
	_test_special_not_matchable()
	_test_special_aoe_chain()
	_test_sand_flow_example()
	_test_propeller_effect()
	_test_propeller_from_partial_match()
	_test_propeller_rotated_pattern()
	_test_propeller_full_game_flow()
	_test_propeller_picks_surface_task()
	_test_propeller_duplicate_task()
	_test_combo_propeller_line_bomb()
	_test_sand_flow_no_borrow_without_block()
	_test_no_initial_match_on_level_switch()
	_test_propeller_guided_not_eliminated()
	_test_propeller_guided_fallback_protects_surface()
	_test_special_forms_at_swap_pos()
	_test_reshuffle_keeps_task_progress()
	if _fails == 0:
		print("SMOKE TEST OK")
	else:
		push_error("SMOKE TEST FAILED: %d 项失败" % _fails)
	quit(_fails)


func _fail(reason: String) -> void:
	_fails += 1
	push_error("FAIL: " + reason)


func _test_initial_board() -> void:
	var config: LevelConfig = load("res://resources/levels/level_01.tres")
	var model := BoardModel.new()
	model.setup(config)

	var groups := MatchDetector.new().find_matches(model.board)
	if not groups.is_empty():
		_fail("初始棋盘存在三消（%d 组）" % groups.size())

	for y in model.board.rows:
		for x in model.board.cols:
			if model.board.get_cell(Vector2i(x, y)).is_empty():
				_fail("初始棋盘存在空格 (%d,%d)" % [x, y])

	for pos in config.task_positions:
		if not model.board.is_task_at(pos):
			_fail("任务方块未就位 %s" % str(pos))

	if model.find_possible_move() == Vector2i(-1, -1):
		print("注意：level_01 开局无可行交换（MVP 未自动重排，仅提示）")


func _build_shape(positions: Array[Vector2i]) -> BoardData:
	var b := BoardData.new(6, 6)
	for pos in positions:
		b.get_cell(pos).make_normal(0)
	return b


func _test_special_detection() -> void:
	var det := SpecialDetector.new()

	# 1) 横向 4 连 -> 竖列炸弹
	var h4: Array[Vector2i] = [Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 1)]
	var f1 := det.detect(_build_shape(h4), h4)
	if f1.size() != 1 or f1[0].special_type != CellData.SpecialType.COL_BOMB:
		_fail("横向 4 连未合成竖列炸弹：%s" % str(f1))

	# 2) 纵向 4 连 -> 横排炸弹
	var v4: Array[Vector2i] = [Vector2i(2, 1), Vector2i(2, 2), Vector2i(2, 3), Vector2i(2, 4)]
	var f2 := det.detect(_build_shape(v4), v4)
	if f2.size() != 1 or f2[0].special_type != CellData.SpecialType.ROW_BOMB:
		_fail("纵向 4 连未合成横排炸弹：%s" % str(f2))

	# 3) 计划中的炸弹模式 [00x][xxx][00x]（T 形缺一角）
	var t5: Array[Vector2i] = [Vector2i(0, 2), Vector2i(1, 0), Vector2i(1, 1), Vector2i(1, 2), Vector2i(2, 2)]
	var f3 := det.detect(_build_shape(t5), t5)
	if f3.size() != 1 or f3[0].special_type != CellData.SpecialType.BOMB:
		_fail("T 形未合成炸弹：%s" % str(f3))

	# 4) L 形（2×3 缺一角，5 格）-> 螺旋桨，四种镜像都测
	var l_missing_corners: Array = [
		Vector2i(2, 2),  # 缺左上角
		Vector2i(4, 2),  # 缺右上角
		Vector2i(2, 3),  # 缺左下角
		Vector2i(4, 3),  # 缺右下角
	]
	for missing in l_missing_corners:
		var typed_shape: Array[Vector2i] = []
		for dy in 2:
			for dx in 3:
				var wp := Vector2i(2 + dx, 2 + dy)
				if wp != missing:
					typed_shape.append(wp)
		var f4 := det.detect(_build_shape(typed_shape), typed_shape)
		if f4.size() != 1 or f4[0].special_type != CellData.SpecialType.PROPELLER:
			_fail("L 形（2×3 缺一角）未合成螺旋桨：缺 %s -> %s" % [str(missing), str(f4)])

	# 4b) 旋转 L 形（3×2 缺一角，5 格）-> 螺旋桨，四种镜像都测
	var l_rotated_corners: Array = [
		Vector2i(2, 2),  # 缺左上角
		Vector2i(3, 2),  # 缺右上角
		Vector2i(2, 4),  # 缺左下角
		Vector2i(3, 4),  # 缺右下角
	]
	for missing in l_rotated_corners:
		var typed_shape: Array[Vector2i] = []
		for dy in 3:
			for dx in 2:
				var wp := Vector2i(2 + dx, 2 + dy)
				if wp != missing:
					typed_shape.append(wp)
		var f4 := det.detect(_build_shape(typed_shape), typed_shape)
		if f4.size() != 1 or f4[0].special_type != CellData.SpecialType.PROPELLER:
			_fail("旋转 L 形（3×2 缺一角）未合成螺旋桨：缺 %s -> %s" % [str(missing), str(f4)])

	# 5) 普通三连不应合成特殊
	var h3: Array[Vector2i] = [Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1)]
	var f5 := det.detect(_build_shape(h3), h3)
	if not f5.is_empty():
		_fail("普通三连不应合成特殊：%s" % str(f5))


func _test_special_trigger() -> void:
	var config: LevelConfig = load("res://resources/levels/level_01.tres")
	var model := BoardModel.new()
	model.setup(config)
	model.board.get_cell(Vector2i(0, 0)).special = CellData.SpecialType.BOMB
	model.board.get_cell(Vector2i(0, 0)).color_id = -1
	var record := model.trigger_special_at(Vector2i(0, 0))
	# 角落 5×5 裁剪为 3×3 = 9 格，其中特殊方块自身先被消耗，故记录 8 格
	if record.eliminated.size() < 8:
		_fail("炸弹 5×5 触发应消除至少 8 格（角落裁剪），实际 %d" % record.eliminated.size())
	for y in model.board.rows:
		for x in model.board.cols:
			if model.board.get_cell(Vector2i(x, y)).is_empty():
				_fail("触发后棋盘存在空格 (%d,%d)" % [x, y])
				return
	if not MatchDetector.new().find_matches(model.board).is_empty():
		_fail("触发后棋盘仍有可消除匹配")


func _test_random_plays() -> void:
	var config: LevelConfig = load("res://resources/levels/level_01.tres")
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var det := MatchDetector.new()
	for game in 25:
		var model := BoardModel.new()
		model.setup(config)
		var moves := 0
		while moves < 300:
			var start := model.find_possible_move()
			if start == Vector2i(-1, -1):
				break
			var dirs: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN]
			var target := start + dirs[rng.randi_range(0, 1)]
			if not model.board.in_bounds(target) or model.board.get_cell(target).is_task():
				continue
			if model.try_swap(start, target):
				model.resolve_chain()
			moves += 1
		if not det.find_matches(model.board).is_empty():
			_fail("第 %d 局随机游玩后仍有匹配" % game)
			return
		for y in model.board.rows:
			for x in model.board.cols:
				if model.board.get_cell(Vector2i(x, y)).is_empty():
					_fail("第 %d 局随机游玩后存在空格" % game)
					return
		if model.task_cleared > config.task_target:
			_fail("第 %d 局任务消除数超过目标" % game)
			return
	print("随机游玩 25 局通过（棋盘稳定、无空格、任务计数不越界）")


func _test_special_swap() -> void:
	var config: LevelConfig = load("res://resources/levels/level_01.tres")
	var model := BoardModel.new()
	model.setup(config)

	# 1) 特殊方块与普通方块 force 交换：不要求产生匹配，交换直接成立
	var a := Vector2i(0, 0)
	var b := Vector2i(1, 0)
	model.board.get_cell(a).special = CellData.SpecialType.BOMB
	model.board.get_cell(a).color_id = -1
	if not model.try_swap(a, b, true):
		_fail("特殊方块 force 交换应直接成立")
		return
	if model.board.get_cell(b) == null or not model.board.get_cell(b).is_special():
		_fail("特殊方块交换后未移动到目标格")
		return

	# 2) 交换后的特殊方块可正常触发（先交换后效果）
	var record := model.trigger_special_at(b)
	if record.eliminated.size() < 8:
		_fail("交换后触发的炸弹效果异常：%d" % record.eliminated.size())
	for y in model.board.rows:
		for x in model.board.cols:
			if model.board.get_cell(Vector2i(x, y)).is_empty():
				_fail("交换触发炸弹后棋盘存在空格 (%d,%d)" % [x, y])
				return
	if not MatchDetector.new().find_matches(model.board).is_empty():
		_fail("交换触发炸弹后仍存在可消除匹配")

	# 3) 两个特殊方块 force 交换：均可被定位并触发
	var m2 := BoardModel.new()
	m2.setup(config)
	var p := Vector2i(2, 2)
	var q := Vector2i(3, 2)
	var bomb_cell := m2.board.get_cell(p)
	var prop_cell := m2.board.get_cell(q)
	bomb_cell.special = CellData.SpecialType.BOMB
	prop_cell.special = CellData.SpecialType.PROPELLER
	if not m2.try_swap(p, q, true):
		_fail("双特殊方块 force 交换应直接成立")
		return
	var first := m2.find_cell_position(bomb_cell)
	var second := m2.find_cell_position(prop_cell)
	if first.x < 0 or second.x < 0:
		_fail("双特殊方块交换后定位失败：%s / %s" % [str(first), str(second)])
		return
	if m2.board.get_cell(first) == null or not m2.board.get_cell(first).is_special():
		_fail("炸弹交换后类型丢失")
	if m2.board.get_cell(second) == null or not m2.board.get_cell(second).is_special():
		_fail("螺旋桨交换后类型丢失")
	m2.trigger_special_at(first)
	var prop_pos := m2.find_cell_position(prop_cell)
	if prop_pos.x >= 0:
		# 螺旋桨可能被炸弹波及消除，也可能仍在；仍在则继续触发
		m2.trigger_special_at(prop_pos)
	for y in m2.board.rows:
		for x in m2.board.cols:
			if m2.board.get_cell(Vector2i(x, y)).is_empty():
				_fail("双特殊方块触发后棋盘存在空格 (%d,%d)" % [x, y])
				return


func _test_win_signal() -> void:
	var config := LevelConfig.new()
	config.rows = 8
	config.cols = 9
	config.color_count = 4
	config.task_positions = [Vector2i(0, 7)]
	config.task_target = 1
	var model := BoardModel.new()
	model.setup(config)
	var flags: Array[bool] = [false]
	model.level_completed.connect(func() -> void: flags[0] = true)
	model.board.get_cell(Vector2i(0, 0)).special = CellData.SpecialType.COL_BOMB
	model.board.get_cell(Vector2i(0, 0)).color_id = -1
	model.trigger_special_at(Vector2i(0, 0))
	if not flags[0]:
		_fail("达成目标后未触发 level_completed")
	if model.task_cleared < 1:
		_fail("竖列炸弹未清除任务方块")
	if model.board.task_positions.has(Vector2i(0, 7)):
		_fail("任务消除后 board.task_positions 应同步移除该位置")


func _test_special_not_matchable() -> void:
	var b := BoardData.new(3, 3)
	for x in 3:
		b.get_cell(Vector2i(x, 1)).make_normal(0)
	var special_cell := b.get_cell(Vector2i(2, 1))
	special_cell.special = CellData.SpecialType.BOMB
	special_cell.color_id = -1
	var groups := MatchDetector.new().find_matches(b)
	if not groups.is_empty():
		_fail("无颜色特殊方块不应参与颜色匹配（%d 组）" % groups.size())


func _test_special_aoe_chain() -> void:
	var config: LevelConfig = load("res://resources/levels/level_01.tres")
	var model := BoardModel.new()
	model.setup(config)
	var bomb_pos := Vector2i(0, 0)
	var prop_pos := Vector2i(1, 1)
	var bomb_cell := model.board.get_cell(bomb_pos)
	var prop_cell := model.board.get_cell(prop_pos)
	bomb_cell.special = CellData.SpecialType.BOMB
	bomb_cell.color_id = -1
	prop_cell.special = CellData.SpecialType.PROPELLER
	prop_cell.color_id = -1
	model.trigger_special_at(bomb_pos)
	if model.board.get_cell(prop_pos).is_special():
		_fail("炸弹 AOE 未消除螺旋桨本体")
	if model.task_cleared < 1:
		_fail("螺旋桨被 AOE 波及后未触发随机任务消除（task_cleared=%d）" % model.task_cleared)
	for y in model.board.rows:
		for x in model.board.cols:
			if model.board.get_cell(Vector2i(x, y)).is_empty():
				_fail("AOE 链后棋盘存在空格 (%d,%d)" % [x, y])
				return
	if not MatchDetector.new().find_matches(model.board).is_empty():
		_fail("AOE 链后仍存在可消除匹配")


func _test_sand_flow_example() -> void:
	# 参考视频固定起止示例：5 行 × 4 列，隐藏第 0 列（e 在 (0,4)）
	var config := LevelConfig.new()
	config.rows = 5
	config.cols = 4
	config.color_count = 4
	config.task_positions = [Vector2i(2, 1), Vector2i(3, 2), Vector2i(3, 3), Vector2i(3, 4)]
	config.task_target = 1
	var model := BoardModel.new()
	model.setup(config)
	for y in model.board.rows:
		for x in model.board.cols:
			var cell := model.board.get_cell(Vector2i(x, y))
			if not cell.is_task():
				cell.reset()
	model.board.get_cell(Vector2i(3, 0)).make_normal(1)  # d
	model.board.get_cell(Vector2i(1, 1)).make_normal(2)  # c
	model.board.get_cell(Vector2i(3, 1)).make_normal(3)  # a
	model.board.get_cell(Vector2i(0, 4)).make_normal(0)  # e
	model.sand_flow()
	var expect := {
		Vector2i(2, 2): 1,  # d
		Vector2i(2, 3): 3,  # a
		Vector2i(2, 4): 2,  # c
	}
	for pos in expect:
		var cell := model.board.get_cell(pos)
		if cell == null or cell.color_id != expect[pos]:
			_fail("流水下落结果不符：%s 期望颜色 %d，实际 %d" % [str(pos), expect[pos], cell.color_id if cell != null else -1])
	for pos in [Vector2i(1, 2), Vector2i(1, 3), Vector2i(1, 4), Vector2i(3, 0), Vector2i(3, 1)]:
		if not model.board.get_cell(pos).is_empty():
			_fail("流水下落应留空：%s" % str(pos))
	for pos in config.task_positions:
		if not model.board.is_task_at(pos):
			_fail("流水下落不应移动任务方块：%s" % str(pos))


func _test_propeller_effect() -> void:
	var config := LevelConfig.new()
	config.rows = 8
	config.cols = 9
	config.color_count = 4
	config.task_positions = [Vector2i(0, 7)]
	config.task_target = 1
	var model := BoardModel.new()
	model.setup(config)
	var prop_pos := Vector2i(4, 4)
	var prop_cell := model.board.get_cell(prop_pos)
	prop_cell.special = CellData.SpecialType.PROPELLER
	prop_cell.color_id = -1
	var record := model.trigger_special_at(prop_pos)
	var neighbors := [Vector2i(4, 3), Vector2i(4, 5), Vector2i(3, 4), Vector2i(5, 4)]
	for n in neighbors:
		if not record.eliminated.has(n):
			_fail("螺旋桨未消除周围格 %s" % str(n))
	if model.task_cleared < 1:
		_fail("螺旋桨未随机消除任务方块")
	for y in model.board.rows:
		for x in model.board.cols:
			if model.board.get_cell(Vector2i(x, y)).is_empty():
				_fail("螺旋桨触发后棋盘存在空格 (%d,%d)" % [x, y])
				return
	if not MatchDetector.new().find_matches(model.board).is_empty():
		_fail("螺旋桨触发后仍存在可消除匹配")


func _test_propeller_from_partial_match() -> void:
	# 场景：底行 3 连 + 上方相邻 2 个同色格（2×3 缺左上角）。
	# 只结算普通三消的话螺旋桨永远合不出来；应与三消同一回合合成。
	var config := LevelConfig.new()
	config.rows = 6
	config.cols = 6
	config.color_count = 4
	config.task_target = 1
	var model := BoardModel.new()
	model.setup(config)
	for y in model.board.rows:
		for x in model.board.cols:
			model.board.get_cell(Vector2i(x, y)).reset()
	# 2×3 窗口 (2,2)-(4,3)，缺左上角 (2,2)
	model.board.get_cell(Vector2i(3, 2)).make_normal(0)
	model.board.get_cell(Vector2i(4, 2)).make_normal(0)
	model.board.get_cell(Vector2i(2, 3)).make_normal(0)
	model.board.get_cell(Vector2i(3, 3)).make_normal(0)
	model.board.get_cell(Vector2i(4, 3)).make_normal(0)
	var record := BoardModel.ChainRecord.new()
	model.step_matches(record)
	var formed := false
	for f in record.formed_specials:
		if f.special_type == CellData.SpecialType.PROPELLER:
			formed = true
	if not formed:
		_fail("底行3连 + 上方相邻同色2格应合成螺旋桨")
	var prop_cell := model.board.get_cell(Vector2i(4, 3))
	if prop_cell == null or not prop_cell.is_special() or prop_cell.special != CellData.SpecialType.PROPELLER:
		_fail("螺旋桨合成后未保留在棋盘上（(4,3)）")
	# 合成图案的 5 格中，除螺旋桨自身外应全部被消除（含未匹配的相邻同色格）
	for src in [Vector2i(3, 2), Vector2i(4, 2), Vector2i(2, 3), Vector2i(3, 3)]:
		if not record.eliminated.has(src):
			_fail("螺旋桨合成时源格未被消除：%s" % str(src))


func _test_sand_flow_no_borrow_without_block() -> void:
	# 场景：空格同列上方没有任务阻挡（只是空）→ 不应斜向借位，留待顶部随机补充
	var config := LevelConfig.new()
	config.rows = 4
	config.cols = 3
	config.color_count = 2
	config.task_positions = [Vector2i(1, 2), Vector2i(1, 3)]
	config.task_target = 1
	var model := BoardModel.new()
	model.setup(config)
	for y in model.board.rows:
		for x in model.board.cols:
			var cell := model.board.get_cell(Vector2i(x, y))
			if not cell.is_task():
				cell.reset()
	model.board.get_cell(Vector2i(0, 1)).make_normal(0)
	model.sand_flow()
	if not model.board.get_cell(Vector2i(1, 0)).is_empty():
		_fail("同列未被任务堵住时不应斜向借位（(1,0) 应保持空）")
	var block_in_col0 := false
	for y in model.board.rows:
		if not model.board.get_cell(Vector2i(0, y)).is_empty():
			block_in_col0 = true
	if not block_in_col0:
		_fail("同列未被任务堵住时方块应留在自己列直落")


func _test_propeller_rotated_pattern() -> void:
	# 用户场景：[xx][xx][0x][00] = 2 列 × 3 行缺左下角，
	# 竖列 3 连触发，应合成螺旋桨而非只结算普通三消
	var config := LevelConfig.new()
	config.rows = 6
	config.cols = 6
	config.color_count = 4
	config.task_target = 1
	var model := BoardModel.new()
	model.setup(config)
	for y in model.board.rows:
		for x in model.board.cols:
			model.board.get_cell(Vector2i(x, y)).reset()
	model.board.get_cell(Vector2i(0, 0)).make_normal(0)
	model.board.get_cell(Vector2i(1, 0)).make_normal(0)
	model.board.get_cell(Vector2i(0, 1)).make_normal(0)
	model.board.get_cell(Vector2i(1, 1)).make_normal(0)
	model.board.get_cell(Vector2i(1, 2)).make_normal(0)
	var record := BoardModel.ChainRecord.new()
	model.step_matches(record)
	var formed := false
	for f in record.formed_specials:
		if f.special_type == CellData.SpecialType.PROPELLER:
			formed = true
	if not formed:
		_fail("[xx][xx][0x][00] 竖列3连应合成螺旋桨（旋转 L 形）")


func _test_propeller_full_game_flow() -> void:
	# 用户场景全流程：真实 try_swap 成立后，同一回合内必须合成螺旋桨
	var config := LevelConfig.new()
	config.rows = 8
	config.cols = 9
	config.color_count = 4
	config.task_positions = [Vector2i(1, 7), Vector2i(1, 6)]
	config.task_target = 1
	var model := BoardModel.new()
	model.setup(config)
	for y in model.board.rows:
		for x in model.board.cols:
			var cell := model.board.get_cell(Vector2i(x, y))
			if not cell.is_task():
				cell.reset()
	# 交换前状态：[xx][xx][00][0x]，交换 (1,2) 与 (1,3)
	model.board.get_cell(Vector2i(0, 0)).make_normal(0)
	model.board.get_cell(Vector2i(1, 0)).make_normal(0)
	model.board.get_cell(Vector2i(0, 1)).make_normal(0)
	model.board.get_cell(Vector2i(1, 1)).make_normal(0)
	model.board.get_cell(Vector2i(1, 2)).make_normal(1)
	model.board.get_cell(Vector2i(1, 3)).make_normal(0)
	if not model.try_swap(Vector2i(1, 2), Vector2i(1, 3)):
		_fail("用户场景交换应成立")
		return
	var record := BoardModel.ChainRecord.new()
	model.step_matches(record)
	var formed := false
	for f in record.formed_specials:
		if f.special_type == CellData.SpecialType.PROPELLER:
			formed = true
	if not formed:
		_fail("用户场景全流程（真实交换）未合成螺旋桨")
	var kept := false
	for y in model.board.rows:
		for x in model.board.cols:
			var cell := model.board.get_cell(Vector2i(x, y))
			if cell.is_special() and cell.special == CellData.SpecialType.PROPELLER:
				kept = true
	if not kept:
		_fail("用户场景螺旋桨未保留在棋盘上")
	var kept_pos := model.find_cell_position(model.board.get_cell(Vector2i(1, 0)))
	if kept_pos != Vector2i(1, 0) or model.board.get_cell(Vector2i(1, 0)).special != CellData.SpecialType.PROPELLER:
		_fail("用户场景螺旋桨应在 (1,0)")
	# 构成图案的 5 格中除螺旋桨外全部消除（含未匹配的相邻同色格）
	for src in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 2)]:
		if not record.eliminated.has(src):
			_fail("用户场景螺旋桨源格未被消除：%s" % str(src))


func _test_propeller_picks_surface_task() -> void:
	# 螺旋桨随机消任务应优先“最表面”（暴露最大、最靠上），避免深处留洞
	var config := LevelConfig.new()
	config.rows = 8
	config.cols = 9
	config.color_count = 4
	config.task_positions = []
	for y in range(4, 8):
		for x in range(9):
			config.task_positions.append(Vector2i(x, y))
	config.task_positions.append(Vector2i(0, 0))  # 孤立、四面暴露、最表面
	config.task_target = 1
	var model := BoardModel.new()
	model.setup(config)
	var prop_pos := Vector2i(2, 3)
	var prop_cell := model.board.get_cell(prop_pos)
	prop_cell.special = CellData.SpecialType.PROPELLER
	prop_cell.color_id = -1
	model.trigger_special_at(prop_pos)
	if model.board.is_task_at(Vector2i(0, 0)):
		_fail("螺旋桨应优先消除最表面的孤立任务 (0,0)")


func _test_propeller_duplicate_task() -> void:
	# 一次触发多个螺旋桨（炸弹 AOE 波及两个）时，随机任务方块不得重复
	var config := LevelConfig.new()
	config.rows = 8
	config.cols = 9
	config.color_count = 4
	config.task_positions = [Vector2i(0, 7), Vector2i(8, 7)]
	config.task_target = 2
	var model := BoardModel.new()
	model.setup(config)
	var bomb_cell := model.board.get_cell(Vector2i(4, 4))
	bomb_cell.special = CellData.SpecialType.BOMB
	bomb_cell.color_id = -1
	var prop_a := model.board.get_cell(Vector2i(3, 3))
	var prop_b := model.board.get_cell(Vector2i(5, 3))
	prop_a.special = CellData.SpecialType.PROPELLER
	prop_a.color_id = -1
	prop_b.special = CellData.SpecialType.PROPELLER
	prop_b.color_id = -1
	model.trigger_special_at(Vector2i(4, 4))
	if model.task_cleared != 2:
		_fail("两个螺旋桨应各消一个不同任务方块（task_cleared=%d）" % model.task_cleared)
	if model.board.is_task_at(Vector2i(0, 7)) or model.board.is_task_at(Vector2i(8, 7)):
		_fail("任务方块未被全部消除")
	for y in model.board.rows:
		for x in model.board.cols:
			if model.board.get_cell(Vector2i(x, y)).is_empty():
				_fail("多螺旋桨触发后棋盘存在空格 (%d,%d)" % [x, y])
				return
	if not MatchDetector.new().find_matches(model.board).is_empty():
		_fail("多螺旋桨触发后仍存在可消除匹配")


func _test_combo_propeller_line_bomb() -> void:
	# 螺旋桨 × 竖列炸弹组合技：互换前触发，先消周围 4 格，再放置炸弹命中表层任务
	var config := LevelConfig.new()
	config.rows = 8
	config.cols = 9
	config.color_count = 4
	config.task_positions = [Vector2i(0, 7), Vector2i(8, 7)]
	config.task_target = 2
	var model := BoardModel.new()
	model.setup(config)
	var prop_pos := Vector2i(3, 3)
	var bomb_pos := Vector2i(4, 3)
	var prop_cell := model.board.get_cell(prop_pos)
	var bomb_cell := model.board.get_cell(bomb_pos)
	prop_cell.special = CellData.SpecialType.PROPELLER
	prop_cell.color_id = -1
	bomb_cell.special = CellData.SpecialType.COL_BOMB
	bomb_cell.color_id = -1
	var record := BoardModel.ChainRecord.new()
	var result := model.combo_propeller_line_bomb(prop_pos, bomb_pos, CellData.SpecialType.COL_BOMB, record)
	# 螺旋桨周围 4 格 + 两个特殊方块均被消除
	for n in [Vector2i(3, 2), Vector2i(3, 4), Vector2i(2, 3), Vector2i(4, 3)]:
		if not record.eliminated.has(n):
			_fail("组合技未消除螺旋桨周围格 %s" % str(n))
	if model.board.get_cell(prop_pos).is_special() or model.board.get_cell(bomb_pos).is_special():
		_fail("组合技后两个特殊方块应消失")
	# 放置位置：竖列炸弹 -> (任务.x, 螺旋桨.y)，且维持螺旋桨 y 不变
	var placed: Dictionary = result["placed"]
	var placed_pos: Vector2i = placed["pos"]
	if placed_pos == Vector2i(-1, -1):
		_fail("组合技未放置行列炸弹")
		return
	if placed_pos.y != prop_pos.y:
		_fail("组合技放置位置未维持螺旋桨 y（实际 %s）" % str(placed_pos))
	var placed_cell := model.board.get_cell(placed_pos)
	if placed_cell == null or not placed_cell.is_special() or placed_cell.special != CellData.SpecialType.COL_BOMB:
		_fail("组合技放置炸弹类型错误")
	# 触发行列消除并完整结算
	model.trigger_special(placed_pos, record)
	model.resolve_chain()
	if model.task_cleared < 1:
		_fail("组合技行列消除未清除任务方块（task_cleared=%d）" % model.task_cleared)
	for y in model.board.rows:
		for x in model.board.cols:
			if model.board.get_cell(Vector2i(x, y)).is_empty():
				_fail("组合技结算后棋盘存在空格 (%d,%d)" % [x, y])
				return
	if not MatchDetector.new().find_matches(model.board).is_empty():
		_fail("组合技结算后仍存在可消除匹配")


func _test_no_initial_match_on_level_switch() -> void:
	# 模拟 1/2 键反复切换关卡：每次 setup 后棋盘都不应有初始三连
	var level_paths: Array[String] = [
		"res://resources/levels/level_01.tres",
		"res://resources/levels/level_02.tres",
	]
	for level_path in level_paths:
		var config: LevelConfig = load(level_path)
		for i in 50:
			var model := BoardModel.new()
			model.setup(config)
			var groups := MatchDetector.new().find_matches(model.board)
			if not groups.is_empty():
				_fail("切换关卡后初始棋盘存在三连（%s 第 %d 次，%d 组）" % [level_path, i, groups.size()])
				return
	print("关卡切换初始棋盘无三连验证通过（两关 × 50 次）")


func _test_propeller_guided_not_eliminated() -> void:
	# 螺旋桨的邻居就是任务方块时，本次消除会把它消掉，
	# 随机指引任务不能选它，只能选本次不会被消除的任务
	var config := LevelConfig.new()
	config.rows = 8
	config.cols = 9
	config.color_count = 4
	config.task_positions = [Vector2i(4, 3), Vector2i(0, 7)]
	config.task_target = 2
	var model := BoardModel.new()
	model.setup(config)
	var prop_pos := Vector2i(4, 4)
	var prop_cell := model.board.get_cell(prop_pos)
	prop_cell.special = CellData.SpecialType.PROPELLER
	prop_cell.color_id = -1
	var record := BoardModel.ChainRecord.new()
	var result := model.trigger_special(prop_pos, record)
	if result["guided_tasks"].size() != 1:
		_fail("螺旋桨应有 1 个指引任务，实际 %d" % result["guided_tasks"].size())
		return
	var guided_to: Vector2i = result["guided_tasks"][0]["to"]
	if guided_to == Vector2i(4, 3):
		_fail("螺旋桨指引到了本次消除中已被消掉的任务 (4,3)")
	if guided_to != Vector2i(0, 7):
		_fail("指引任务应为 (0,7)，实际 %s" % str(guided_to))
	model.finish_guided_tasks([guided_to], record)
	if model.task_cleared != 2:
		_fail("任务清除数应为 2，实际 %d" % model.task_cleared)


func _test_special_forms_at_swap_pos() -> void:
	# 特殊方块生成位置应优先落在“本次交换的那一格”，而非固定几何锚点
	var config := LevelConfig.new()
	config.rows = 6
	config.cols = 6
	config.color_count = 4
	config.task_target = 1
	var model := BoardModel.new()
	model.setup(config)
	for y in model.board.rows:
		for x in model.board.cols:
			model.board.get_cell(Vector2i(x, y)).reset()
	# (2,1)(3,1)(4,1) 同色，交换 (1,1) 与 (0,1) 后形成横向 4 连 -> 竖列炸弹
	model.board.get_cell(Vector2i(2, 1)).make_normal(0)
	model.board.get_cell(Vector2i(3, 1)).make_normal(0)
	model.board.get_cell(Vector2i(4, 1)).make_normal(0)
	model.board.get_cell(Vector2i(1, 1)).make_normal(1)
	model.board.get_cell(Vector2i(0, 1)).make_normal(0)
	var record := BoardModel.ChainRecord.new()
	record.preferred_special_positions = [Vector2i(1, 1), Vector2i(0, 1)]
	if not model.try_swap(Vector2i(1, 1), Vector2i(0, 1)):
		_fail("交换应成立")
		return
	var eliminated := model.step_matches(record)
	if eliminated.is_empty():
		_fail("交换后应产生消除")
		return
	if record.formed_specials.is_empty():
		_fail("横向 4 连应合成特殊方块")
		return
	var formation: SpecialDetector.SpecialFormation = record.formed_specials[0]
	if formation.pos != Vector2i(1, 1):
		_fail("特殊方块应生成在交换格 (1,1)，实际 %s" % str(formation.pos))
	if not record.preferred_special_positions.is_empty():
		_fail("优先位置应在第一轮后清空")


func _test_reshuffle_keeps_task_progress() -> void:
	# 重排棋盘兜底必须“保留存活任务与进度”，否则显示剩余数会与场上任务数不一致
	var config := LevelConfig.new()
	config.rows = 8
	config.cols = 9
	config.color_count = 4
	config.task_positions = [Vector2i(0, 7), Vector2i(1, 7), Vector2i(2, 7), Vector2i(3, 7)]
	config.task_target = 4
	var model := BoardModel.new()
	model.setup(config)
	# 用竖列炸弹清除第 0 列任务 (0,7)，task_cleared 至少 +1
	model.board.get_cell(Vector2i(0, 0)).special = CellData.SpecialType.COL_BOMB
	model.board.get_cell(Vector2i(0, 0)).color_id = -1
	model.trigger_special_at(Vector2i(0, 0))
	var cleared_before: int = model.task_cleared
	if cleared_before < 1:
		_fail("前置：应至少清除 1 个任务")
		return
	var survived_before: int = model.board.task_positions.size()
	if survived_before != config.task_positions.size() - cleared_before:
		_fail("消除后存活任务数应 = 总数 - 已清除（%d vs %d）" % [survived_before, config.task_positions.size() - cleared_before])
	# 重排：存活任务保留、进度保留、显示剩余数 = 场上任务数
	model.reshuffle_board()
	if model.task_cleared != cleared_before:
		_fail("重排后进度不应变化：%d -> %d" % [cleared_before, model.task_cleared])
	if model.board.task_positions.size() != survived_before:
		_fail("重排后场上任务数应等于存活任务数：%d vs %d" % [model.board.task_positions.size(), survived_before])
	for pos in model.board.task_positions:
		if not model.board.is_task_at(pos):
			_fail("重排后任务位置 %s 应仍为任务" % str(pos))
	if config.task_target - model.task_cleared != model.board.task_positions.size():
		_fail("显示剩余数(target-cleared) 与场上任务数不一致")


func _test_propeller_guided_fallback_protects_surface() -> void:
	# 两个任务都将在本次消除中被消掉时：兜底仍选中一个表层目标，
	# 并把它从波次消除集中移除，交给指引特效结算（不会提前被消）
	var config := LevelConfig.new()
	config.rows = 8
	config.cols = 9
	config.color_count = 4
	config.task_positions = [Vector2i(3, 4), Vector2i(4, 4)]
	config.task_target = 2
	var model := BoardModel.new()
	model.setup(config)
	var prop_pos := Vector2i(4, 3)
	var prop_cell := model.board.get_cell(prop_pos)
	prop_cell.special = CellData.SpecialType.PROPELLER
	prop_cell.color_id = -1
	var record := BoardModel.ChainRecord.new()
	var result := model.trigger_special(prop_pos, record)
	if result["guided_tasks"].size() != 1:
		_fail("兜底应有 1 个指引任务，实际 %d" % result["guided_tasks"].size())
		return
	var guided_to: Vector2i = result["guided_tasks"][0]["to"]
	if guided_to != Vector2i(3, 4) and guided_to != Vector2i(4, 4):
		_fail("兜底应选中任一表层任务，实际 %s" % str(guided_to))
	# 波次结算后，指引目标应仍在场上（未被波次提前消掉）
	if not model.board.is_task_at(guided_to):
		_fail("指引目标被波次提前消除：%s" % str(guided_to))
	model.finish_guided_tasks([guided_to], record)
	if model.task_cleared != 2:
		_fail("任务清除数应为 2，实际 %d" % model.task_cleared)
