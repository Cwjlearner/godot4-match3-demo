extends SceneTree

## CellView 实例池无头测试：验证 build 复用池、消除后回池隐藏、
## 下落动画复用回池视图时重新可见、重建关卡不新建节点。
## 运行：godot --headless --path . -s res://tests/view_pool_check.gd
## 退出码 0 = 全部通过；非 0 = 失败数。
## 注意：BoardView 依赖 AutoLoad（ParticlePool），用 load() 运行时获取，避免 -s 编译期问题。

var _fails: int = 0


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	var watchdog := create_timer(20.0)
	watchdog.timeout.connect(func() -> void:
		push_error("VIEW POOL CHECK: 看门狗超时")
		quit(3))
	await process_frame

	var config: LevelConfig = load("res://resources/levels/level_01.tres")
	var model := BoardModel.new()
	model.setup(config)

	var board_script: GDScript = load("res://scripts/view/board_view.gd")
	var board = board_script.new()
	root.add_child(board)
	board.build(model)
	await process_frame

	var total: int = config.rows * config.cols
	# 含 1 个 TaskFlyManager（build 时保留），其余均为视图
	_expect_int(board.get_child_count(), total + 1, "初始子节点数应为 %d 视图 + 1 管理器" % total)
	if board.is_processing():
		_fail("BoardView 非拖拽时应禁用 _process")

	# 1) 消除 3 个格子 → 视图应回池且隐藏
	var eliminated: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)]
	await board.play_eliminate(eliminated)
	if board._cell_pool.size() != 3:
		_fail("消除后应有 3 个视图在池中，实际 %d" % board._cell_pool.size())
	for pos in eliminated:
		if board._cells[pos.y][pos.x] != null:
			_fail("回池后槽位 %s 引用应清空（当前仍有视图）" % str(pos))

	# 2) 手动构造一次下落：终点复用回池视图，应重新可见且不消耗池
	var move_cell: CellData = model.board.get_cell(Vector2i(0, 3))
	var moves: Array[Dictionary] = [{"cell": move_cell, "from": Vector2i(0, 3), "to": Vector2i(0, 0)}]
	await board.play_fall(moves)
	if not board._cells[0][0].visible:
		_fail("下落复用回池视图后应重新可见")
	if board._cell_pool.size() != 2:
		_fail("下落不应消耗池（应剩 2），实际 %d" % board._cell_pool.size())

	# 3) 重建关卡：子节点数不变（复用池），池清空且所有视图可见
	board.build(model)
	await process_frame
	_expect_int(board.get_child_count(), total + 1, "重建后子节点数应为 %d 视图 + 1 管理器" % total)
	if board._cell_pool.size() != 0:
		_fail("重建后池应清空，实际 %d" % board._cell_pool.size())
	for y in board._rows:
		for x in board._cols:
			if not board._cells[y][x].visible:
				_fail("重建后视图 (%d,%d) 应可见" % [x, y])

	# 4) 拖动跟随震动：跟随偏移钳制 ±14px，震动偏移有界且相位连续推进（持续变化）
	board._press_cell = Vector2i(1, 1)
	var base_pos: Vector2 = board._slot_pos(Vector2i(1, 1))
	var follow: Vector2 = board._drag_follow_pos()
	if absf(follow.x - base_pos.x) > 14.01 or absf(follow.y - base_pos.y) > 14.01:
		_fail("跟随位置偏移应钳制在 ±14px")
	var shake1: Vector2 = board._drag_shake_offset()
	var shake2: Vector2 = board._drag_shake_offset()
	if shake1.length() < 0.1:
		_fail("跟随震动偏移应非零")
	if shake1 == shake2:
		_fail("跟随震动应持续变化（相位推进）")
	if shake1.length() > 3.0:
		_fail("跟随震动幅度应控制在约 ±2.5px")

	# 5) 连击字幕：新连击会先释放旧字幕；播完后全部消失（不残留卡屏）
	board.show_combo(2)
	await process_frame
	if _combo_label_count(board) != 1:
		_fail("连击字幕应创建 1 个 Label，实际 %d" % _combo_label_count(board))
	board.show_combo(3)  # 触发替换：旧字幕应立即被释放
	await process_frame
	if _combo_label_count(board) != 1:
		_fail("新连击应释放旧字幕，剩余 %d" % _combo_label_count(board))
	await create_timer(1.8).timeout
	if _combo_label_count(board) != 0:
		_fail("连击字幕播完后应全部消失，剩余 %d" % _combo_label_count(board))
	if board._combo_label != null:
		_fail("连击字幕播完后 _combo_label 应清空")

	if _fails == 0:
		print("VIEW POOL CHECK OK")
	else:
		push_error("VIEW POOL CHECK FAILED: %d 项失败" % _fails)
	quit(_fails)


## 统计 BoardView 下连击字幕 Label 数量（z_index=200 是连击大字的标识）
func _combo_label_count(board) -> int:
	var n := 0
	for child in board.get_children():
		if child is Label and child.z_index == 200:
			n += 1
	return n


func _expect_int(actual: int, expected: int, label: String) -> void:
	if actual != expected:
		_fail("%s 异常：期望 %d，实际 %d" % [label, expected, actual])


func _fail(reason: String) -> void:
	_fails += 1
	push_error("FAIL: " + reason)
