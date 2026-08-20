extends SceneTree

## VFX 节奏配置无头测试：验证 default_vfx.tres 可加载，
## 且 getter 保持“基准值 × effect_time_scale”的计算语义。
## 运行：godot --headless --path . -s res://tests/vfx_check.gd
## 退出码 0 = 全部通过；非 0 = 失败数。

var _fails: int = 0


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	var config: VFXConfig = load("res://resources/vfx/default_vfx.tres")
	if config == null:
		_fail("default_vfx.tres 加载失败")
		quit(_fails)
		return

	# 语义校验：getter = 基准值 × 当前全局倍率。
	# 不硬编码具体数值——.tres 可在 Inspector 调整（数据驱动），此处只验证计算契约。
	_expect_float(config.get_swap_duration(), config.swap_duration * config.effect_time_scale, "swap_duration")
	_expect_float(config.get_fall_duration(), config.fall_duration * config.effect_time_scale, "fall_duration")
	_expect_float(config.get_elim_throw(), config.elim_throw * config.effect_time_scale, "elim_throw")
	_expect_float(config.get_elim_fall(), config.elim_fall * config.effect_time_scale, "elim_fall")
	_expect_float(config.get_elim_stagger(), config.elim_stagger * config.effect_time_scale, "elim_stagger")
	_expect_float(config.get_elim_drop(), config.elim_drop * config.effect_time_scale, "elim_drop")

	# 全局倍率联动：改为 1.0 后 getter 应等于基准值
	config.effect_time_scale = 1.0
	_expect_float(config.get_swap_duration(), config.swap_duration, "swap_duration@1.0")
	_expect_float(config.get_fall_duration(), config.fall_duration, "fall_duration@1.0")

	# 连击文字 / 消除飘字分组字段存在且为脚本默认值（Inspector 可调）
	_expect_int(config.combo_font_size, 72, "combo_font_size")
	_expect_int(config.combo_outline_size, 14, "combo_outline_size")
	if config.combo_shadow_offset != Vector2(5, 5):
		_fail("combo_shadow_offset 应为 (5,5)")
	_expect_int(config.float_font_size_small, 18, "float_font_size_small")
	_expect_int(config.float_font_size_medium, 21, "float_font_size_medium")
	_expect_int(config.float_font_size_large, 24, "float_font_size_large")
	_expect_int(config.float_outline_size, 4, "float_outline_size")

	if _fails == 0:
		print("VFX CHECK OK")
	else:
		push_error("VFX CHECK FAILED: %d 项失败" % _fails)
	quit(_fails)


func _expect_int(actual: int, expected: int, label: String) -> void:
	if actual != expected:
		_fail("%s 异常：期望 %d，实际 %d" % [label, expected, actual])


func _expect_float(actual: float, expected: float, label: String) -> void:
	if absf(actual - expected) > 0.0001:
		_fail("%s 计算异常：期望 %f，实际 %f" % [label, expected, actual])


func _fail(reason: String) -> void:
	_fails += 1
	push_error("FAIL: " + reason)
