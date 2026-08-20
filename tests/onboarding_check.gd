extends SceneTree

## 交互引导系统无头测试：首次进入显示分步引导、走完写入 seen 标记、
## 特殊方块首次合成弹出解锁提示、语言切换不崩溃。
## 运行：godot --headless --path . -s res://tests/onboarding_check.gd

var _fails: int = 0


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	var watchdog := create_timer(20.0)
	watchdog.timeout.connect(func() -> void:
		push_error("ONBOARDING CHECK: 看门狗超时")
		quit(3))
	# 清除 seen 标记，强制走首次引导
	if FileAccess.file_exists("user://onboarding_seen"):
		DirAccess.remove_absolute("user://onboarding_seen")
	var scene: PackedScene = load("res://scenes/main.tscn")
	var main := scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	var onboarding = root.get_node_or_null("Main/Onboarding")
	if onboarding == null:
		_fail("Onboarding 未挂载到主场景")
		quit(_fails)
		return

	# 1) 首次进入应显示引导层（deferred 启动）
	if not onboarding._guide_overlay.visible:
		_fail("首次进入应显示引导层")
	var steps: int = onboarding._steps.size()
	if steps < 3:
		_fail("引导步骤应至少 3 步，实际 %d" % steps)

	# 2) 逐步点击“下一步”直到结束
	for i in steps:
		onboarding._on_next_pressed()
		await process_frame
	if onboarding._guide_overlay.visible:
		_fail("引导结束后遮罩应隐藏")
	if not FileAccess.file_exists("user://onboarding_seen"):
		_fail("引导完成后应写入 seen 标记")

	# 3) 首次合成特殊方块 -> 解锁 Toast
	onboarding._on_special_formed(Vector2i.ZERO, CellData.SpecialType.BOMB)
	await process_frame
	if not onboarding._toast_visible:
		_fail("首次合成特殊方块应弹出解锁提示")

	# 4) 打开设置应暂停天气特效，关闭后恢复
	var hud = root.get_node("Main/HUD")
	var weather_layer = root.get_node("Main/WeatherCanvas/WeatherLayer")
	hud._on_settings_pressed()
	await process_frame
	if not weather_layer._paused:
		_fail("打开设置应暂停天气特效")
	hud._on_settings_close_pressed()
	await process_frame
	if weather_layer._paused:
		_fail("关闭设置应恢复天气特效")

	# 5) 语言切换不崩溃
	var loc: Node = root.get_node("Localization")
	loc.locale = "en"
	await process_frame
	# 清理：不把“已看过引导”标记留在真实 user:// 路径，避免消费用户的首次引导
	if FileAccess.file_exists("user://onboarding_seen"):
		DirAccess.remove_absolute("user://onboarding_seen")
	if _fails == 0:
		print("ONBOARDING CHECK OK")
	else:
		push_error("ONBOARDING CHECK FAILED: %d 项失败" % _fails)
	quit(_fails)


func _fail(reason: String) -> void:
	_fails += 1
	push_error("FAIL: " + reason)
