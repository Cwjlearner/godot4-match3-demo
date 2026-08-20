extends SceneTree

## 异步加载器无头测试：预载完成 / 缓存复用 / await_loaded / 失败路径 / 切关集成。
## 运行：godot --headless --path . -s res://tests/async_loader_check.gd
## 退出码 0 = 全部通过；非 0 = 失败数。

const LEVEL_01 := "res://resources/levels/level_01.tres"
const LEVEL_02 := "res://resources/levels/level_02.tres"
const BAD_PATH := "res://resources/levels/not_exist.tres"

var _fails := 0


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	await process_frame
	var loader: Node = root.get_node_or_null("AsyncLoader")
	if loader == null:
		_fail("AsyncLoader AutoLoad 未注册")
		quit(_fails)
		return

	# 1) 后台请求并等待完成，缓存应为 LevelConfig 且目标数正确
	var ok: bool = loader.request(LEVEL_02, "LevelConfig")
	if not ok:
		_fail("request(level_02) 返回 false")
	await _wait_loaded(loader, LEVEL_02, 3.0)
	var res: Resource = loader.get_cached(LEVEL_02)
	if res == null or not res is LevelConfig:
		_fail("预载后缓存缺失或类型错误")
	elif res.task_target != 27:
		_fail("level_02 缓存目标数异常: %d" % res.task_target)

	# 2) 重复请求去重：不重复发起线程加载、不覆盖缓存
	var stats_before: Dictionary = loader.get_stats()
	loader.request(LEVEL_02, "LevelConfig")
	var stats_after: Dictionary = loader.get_stats()
	if stats_after["in_flight"] != stats_before["in_flight"] or stats_after["cached"] != stats_before["cached"]:
		_fail("重复 request 未去重: %s -> %s" % [str(stats_before), str(stats_after)])

	# 3) await_loaded 对已缓存路径立即返回
	var awaited: Resource = await loader.await_loaded(LEVEL_02, 1000)
	if awaited == null:
		_fail("await_loaded(已缓存) 返回 null")

	# 4) 失败路径：无效路径超时返回 null，不抛异常、不悬挂 in_flight
	var bad: Resource = await loader.await_loaded(BAD_PATH, 800)
	if bad != null:
		_fail("无效路径应返回 null")
	var stats: Dictionary = loader.get_stats()
	if stats["in_flight"] != 0:
		_fail("失败请求未清理 in_flight: %s" % str(stats))

	# 5) 切关集成：切到已预载的 level_02，模型应命中缓存实例
	await _check_level_switch(loader)

	if _fails == 0:
		print("ASYNC LOADER CHECK OK")
	else:
		push_error("ASYNC LOADER CHECK FAILED: %d 项失败" % _fails)
	quit(_fails)


func _check_level_switch(loader: Node) -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	if scene == null:
		_fail("无法加载主场景")
		return
	var main := scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var controller: Node = root.get_node("Main/GameController")
	if controller == null or controller.model == null:
		_fail("主场景启动后 model 为空（首载时序被破坏）")
		main.queue_free()
		return
	await _wait_loaded(loader, LEVEL_02, 3.0)
	var cached: Resource = loader.get_cached(LEVEL_02)
	controller.level_path = LEVEL_02
	controller.start_game()
	await process_frame
	var model: RefCounted = controller.model
	if model == null or model.config == null:
		_fail("切关后 model 为空")
	elif cached == null or model.config.get_instance_id() != cached.get_instance_id():
		_fail("切关未命中缓存实例（应为同一 LevelConfig 对象）")
	elif model.config.task_target != 27:
		_fail("切关后目标数错误: %d" % model.config.task_target)
	main.queue_free()
	await process_frame


func _wait_loaded(loader: Node, path: String, timeout_sec: float) -> void:
	var deadline := Time.get_ticks_msec() + int(timeout_sec * 1000)
	while not loader.is_loaded(path) and Time.get_ticks_msec() < deadline:
		await process_frame
	if not loader.is_loaded(path):
		_fail("等待加载超时: %s" % path)


func _fail(reason: String) -> void:
	_fails += 1
	push_error("FAIL: " + reason)
