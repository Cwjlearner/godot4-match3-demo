extends SceneTree

## 无头状态机检查：加载主场景，模拟一次有效交换，等待动画帧后验证回到 IDLE，
## 再模拟一次点击确认输入仍然可用。
## 运行：godot --headless --path . -s res://tests/state_check.gd

func _initialize() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	if scene == null:
		push_error("STATE CHECK: 无法加载主场景")
		quit(1)
		return
	var main := scene.instantiate()
	root.add_child(main)
	_check.call_deferred()


func _check() -> void:
	await process_frame
	await process_frame
	print("T0: 场景就绪，帧正常处理")
	var watchdog := create_timer(25.0)
	watchdog.timeout.connect(func() -> void:
		push_error("STATE CHECK: 看门狗超时（主循环疑似阻塞）")
		quit(3))
	# 注意：避免类型注解，防止编译期强制解析依赖 autoload 的脚本
	var controller = root.get_node("Main/GameController")
	var model = controller.model
	var start: Vector2i = model.find_possible_move()
	if start == Vector2i(-1, -1):
		push_error("STATE CHECK: 开局无可行交换")
		quit(1)
		return
	# 用克隆模型预检，找到真正可行的交换方向（不污染真实棋盘）
	var target := Vector2i(-1, -1)
	var dirs: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN]
	for dir in dirs:
		var cand: Vector2i = start + dir
		if not model.board.in_bounds(cand) or model.board.get_cell(cand).is_task():
			continue
		var probe = BoardModel.new()
		probe.config = model.config
		probe.board = model.board.clone()
		if probe.try_swap(start, cand):
			target = cand
			break
	if target == Vector2i(-1, -1):
		push_error("STATE CHECK: 找不到可行交换方向")
		quit(1)
		return
	print("STATE CHECK: 交换 %s -> %s" % [str(start), str(target)])
	controller._attempt_swap(start, target)
	print("STATE CHECK: _attempt_swap 已调用（返回）")
	for i in 2000:
		await process_frame
		if i % 50 == 0:
			print("STATE CHECK: 第 %d 帧 state=%d" % [i, controller._state])
		if controller._state == 0:
			break
	print("STATE_AFTER_MOVE=", controller._state)
	if controller._state != 0:
		push_error("STATE CHECK: 交换后未回到 IDLE（state=%d）" % controller._state)
		quit(1)
		return
	# 模拟一次点击选中，确认输入仍可用
	controller._on_cell_pressed(Vector2i(0, 0), false)
	await process_frame
	print("SELECT_STATE=", controller._state, " SELECTED=", controller._selected)
	if controller._state != 0:
		push_error("STATE CHECK: 点击后状态异常（state=%d）" % controller._state)
		quit(1)
		return
	print("STATE CHECK OK")
	quit(0)
