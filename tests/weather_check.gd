extends SceneTree

## 天气特效层无头测试：验证 WeatherConfig 加载、三种模式粒子参数、
## 数量上限 200、关闭（NONE）时 process_mode=DISABLED、风/重力倍率生效。
## 运行：godot --headless --path . -s res://tests/weather_check.gd
## 注意：WeatherLayer 依赖 AutoLoad（EventBus），用 load() 运行时获取，避免 -s 编译期问题。

var _fails: int = 0


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	var watchdog := create_timer(20.0)
	watchdog.timeout.connect(func() -> void:
		push_error("WEATHER CHECK: 看门狗超时")
		quit(3))
	await process_frame

	# 1) 配置资源
	var config: WeatherConfig = load("res://resources/vfx/default_weather.tres")
	if config == null:
		_fail("default_weather.tres 加载失败")
		quit(_fails)
		return
	_expect_config(config.get_params(0), "snow")
	_expect_config(config.get_params(1), "rain")
	_expect_config(config.get_params(2), "flower")
	if not config.get_params(9).is_empty():
		_fail("未知模式应返回空配置")

	# 2) 天气层实例（运行时加载，避免 -s 编译期依赖 AutoLoad）
	var script: GDScript = load("res://scripts/vfx/weather_layer.gd")
	var layer = script.new()
	root.add_child(layer)
	await process_frame
	var particles = layer._particles
	if particles == null:
		_fail("WeatherLayer 未创建 GPUParticles2D")
		quit(_fails)
		return
	_expect_int(particles.z_index, 1000, "粒子 z_index")
	_expect_int(particles.amount, 80, "默认雪 amount")
	_expect_int(layer.process_mode, Node.PROCESS_MODE_INHERIT, "开启时 process_mode")
	if not particles.emitting:
		_fail("开启天气时粒子应发射")

	# 3) 模式切换与数量上限
	layer.weather_type = 1  # RAIN
	_expect_int(particles.amount, 120, "雨 amount")
	layer.weather_type = 2  # FLOWER
	_expect_int(particles.amount, 60, "花 amount")
	layer.intensity = 3.0
	if particles.amount > 200:
		_fail("粒子数量应封顶 200，实际 %d" % particles.amount)
	layer.intensity = 1.0

	# 4) 关闭天气 -> DISABLED；重新开启 -> INHERIT
	layer.weather_type = 3  # NONE
	_expect_int(layer.process_mode, Node.PROCESS_MODE_DISABLED, "关闭时 process_mode")
	if particles.emitting or particles.visible:
		_fail("关闭天气时粒子应停止且隐藏")
	layer.weather_type = 0  # SNOW
	_expect_int(layer.process_mode, Node.PROCESS_MODE_INHERIT, "重新开启后 process_mode")

	# 4b) 暂停（打开设置面板场景）：暂停禁用处理且不发射，恢复后按当前模式继续
	layer.set_paused(true)
	_expect_int(layer.process_mode, Node.PROCESS_MODE_DISABLED, "暂停时 process_mode")
	if particles.emitting:
		_fail("暂停时粒子应停止发射")
	_expect_int(layer.weather_type, 0, "暂停不应改变模式")
	layer.set_paused(false)
	_expect_int(layer.process_mode, Node.PROCESS_MODE_INHERIT, "恢复后 process_mode")
	if not particles.emitting:
		_fail("恢复后粒子应重新发射")

	# 5) 风与重力倍率反映到材质
	layer.wind_x = 50.0
	layer.gravity_scale = 2.0
	var mat = particles.process_material
	_expect_f(mat.gravity.y, 25.0 * 2.0, "重力倍率")
	if mat.direction.x <= 0.0:
		_fail("风向未生效：direction=%s" % str(mat.direction))

	if _fails == 0:
		print("WEATHER CHECK OK")
	else:
		push_error("WEATHER CHECK FAILED: %d 项失败" % _fails)
	quit(_fails)


func _expect_config(cfg: Dictionary, label: String) -> void:
	for key in ["amount", "lifetime", "velocity", "spread", "gravity", "color"]:
		if not cfg.has(key):
			_fail("%s 配置缺少字段 %s" % [label, key])


func _expect_int(actual: int, expected: int, label: String) -> void:
	if actual != expected:
		_fail("%s 异常：期望 %d，实际 %d" % [label, expected, actual])


func _expect_f(actual: float, expected: float, label: String) -> void:
	if absf(actual - expected) > 0.0001:
		_fail("%s 异常：期望 %f，实际 %f" % [label, expected, actual])


func _fail(reason: String) -> void:
	_fails += 1
	push_error("FAIL: " + reason)
