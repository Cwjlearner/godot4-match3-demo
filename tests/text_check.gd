extends SceneTree

## 消除飘字无头测试：验证动态字号分级（<4 / 4~5 / >=6），
## 以及弹入动画播放结束后节点自释放。
## 运行：godot --headless --path . -s res://tests/text_check.gd
## 退出码 0 = 全部通过；非 0 = 失败数。
## 注意：与 fx_check 同理，用 load() 在运行时获取脚本，避免 -s 编译期依赖问题。

var _fails: int = 0


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	var watchdog := create_timer(15.0)
	watchdog.timeout.connect(func() -> void:
		push_error("TEXT CHECK: 看门狗超时")
		quit(3))
	await process_frame

	var script: GDScript = load("res://scripts/view/floating_text.gd")
	var ft = script.new()
	root.add_child(ft)

	# 字号分级
	ft.setup("+3", Color.WHITE, 3)
	_expect_int(ft._font_size(), 18, "3 个 → 18")
	ft.setup("+5", Color.WHITE, 5)
	_expect_int(ft._font_size(), 21, "5 个 → 21")
	ft.setup("+8", Color.WHITE, 8)
	_expect_int(ft._font_size(), 24, "8 个 → 24")
	ft.setup("+4", Color.WHITE)
	_expect_int(ft._font_size(), 18, "默认参数 → 18")

	# VFXConfig 注入：字号/描边应取配置值（数据驱动）
	var cfg: VFXConfig = load("res://resources/vfx/default_vfx.tres")
	ft.setup("+6", Color.WHITE, 6, cfg)
	_expect_int(ft._font_size(), cfg.float_font_size_large, "配置字号 large")
	if ft._outline_size != cfg.float_outline_size:
		_fail("配置描边宽度未生效：期望 %d，实际 %d" % [cfg.float_outline_size, ft._outline_size])
	if ft._font != cfg.float_font:
		_fail("配置字体未注入（应为 null 回退，或与配置一致）")

	# 弹入动画播放结束后应自释放（动画总时长约 0.73s）
	ft.setup("+6", Color(1.0, 0.92, 0.55), 6)
	await create_timer(1.2).timeout
	if is_instance_valid(ft):
		_fail("飘字动画结束后未自释放")

	if _fails == 0:
		print("TEXT CHECK OK")
	else:
		push_error("TEXT CHECK FAILED: %d 项失败" % _fails)
	quit(_fails)


func _expect_int(actual: int, expected: int, label: String) -> void:
	if actual != expected:
		_fail("%s 异常：期望 %d，实际 %d" % [label, expected, actual])


func _fail(reason: String) -> void:
	_fails += 1
	push_error("FAIL: " + reason)
