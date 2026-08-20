extends SceneTree

## 任务消除飞向 HUD 特效无头测试：验证 TaskFlyManager 群飞（1~3 粒子/源）、
## 到达广播与自释放、同帧合并、HUD 剩余数显示与闪烁、play_eliminate 触发请求。
## 运行：godot --headless --path . -s res://tests/task_fly_check.gd

var _fails: int = 0


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	var watchdog := create_timer(25.0)
	watchdog.timeout.connect(func() -> void:
		push_error("TASK FLY CHECK: 看门狗超时")
		quit(3))
	var scene: PackedScene = load("res://scenes/main.tscn")
	var main := scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	var manager: Node = root.get_node_or_null("Main/BoardView/TaskFlyManager")
	if manager == null:
		_fail("TaskFlyManager 未挂载到 BoardView")
		quit(_fails)
		return
	var bus: Node = root.get_node("EventBus")

	# 1) 单次请求 -> 1~3 个粒子，到达后广播并自释放
	var arrivals: Array = [0]
	bus.task_fly_arrived.connect(func() -> void: arrivals[0] += 1)
	bus.task_fly_requested.emit(Vector2i(4, 7))
	await process_frame
	var count: int = manager.get_child_count()
	if count < 3 or count > 5:
		_fail("单次请求应生成 3~5 个粒子，实际 %d" % count)
	await create_timer(0.7).timeout
	if arrivals[0] < count:
		_fail("应有 %d 次到达广播，实际 %d" % [count, arrivals[0]])
	if manager.get_child_count() != 0:
		_fail("粒子到达后未自释放，剩余 %d" % manager.get_child_count())

	# 2) 同帧多任务合并为一次群飞
	bus.task_fly_requested.emit(Vector2i(0, 7))
	bus.task_fly_requested.emit(Vector2i(8, 7))
	await process_frame
	var merged: int = manager.get_child_count()
	if merged < 6 or merged > 10:
		_fail("合并群飞粒子数应在 6~10，实际 %d" % merged)

	# 3) HUD 目标数字为剩余数格式；到达闪烁不崩溃
	var hud = root.get_node("Main/HUD")
	var label: Label = hud.get_node("TaskLabel")
	hud._on_task_progress_changed(1, 33)
	await process_frame
	if not label.text.contains("剩余"):
		_fail("目标数字应为剩余数格式，实际: " + label.text)
	bus.task_fly_arrived.emit()
	await create_timer(0.3).timeout

	# 4) play_eliminate 消除任务方块 -> 触发 task_fly_requested
	var fly_reqs: Array = [0]
	bus.task_fly_requested.connect(func(_from: Vector2i) -> void: fly_reqs[0] += 1)
	var board = root.get_node("Main/BoardView")
	var controller = root.get_node("Main/GameController")
	var task_pos: Vector2i = controller.model.config.task_positions[0]
	var positions: Array[Vector2i] = [task_pos]
	await board.play_eliminate(positions)
	if fly_reqs[0] < 1:
		_fail("消除任务方块时未触发 task_fly_requested")
	# 等待残余粒子飞完，避免退出时残留
	await create_timer(0.7).timeout

	if _fails == 0:
		print("TASK FLY CHECK OK")
	else:
		push_error("TASK FLY CHECK FAILED: %d 项失败" % _fails)
	quit(_fails)


func _fail(reason: String) -> void:
	_fails += 1
	push_error("FAIL: " + reason)
