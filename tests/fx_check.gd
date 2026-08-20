extends SceneTree

## 特殊方块粒子特效无头测试：验证 CellView 的 _spawn_fx 走 ParticlePool，
## 且 amount / velocity / gravity 按特殊类型差异化配置。
## 运行：godot --headless --path . -s res://tests/fx_check.gd
## 退出码 0 = 全部通过；非 0 = 失败数。
## 注意：-s 模式下 AutoLoad 尚未注册，编译期引用依赖 AutoLoad 的脚本会失败，
## 因此这里通过 load() 在运行时获取 CellView，且不做静态类型注解。

var _fails: int = 0


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	# 看门狗：任何意外报错导致未走到 quit() 时也能退出，避免 CI 挂死
	var watchdog := create_timer(20.0)
	watchdog.timeout.connect(func() -> void:
		push_error("FX CHECK: 看门狗超时")
		quit(3))
	await process_frame

	var pool: Node = root.get_node_or_null("ParticlePool")
	if pool == null:
		_fail("ParticlePool AutoLoad 未注册")
		quit(_fails)
		return

	var cell_script: GDScript = load("res://scripts/view/cell_view.gd")
	var cell: Node2D = cell_script.new()
	cell.cell_size = 64
	root.add_child(cell)

	# 依次触发四类特殊方块的粒子特效，逐个核对差异化参数
	_trigger_and_check(pool, cell, CellData.SpecialType.BOMB, 40, 180.0, 350.0, 360, 200.0)
	_trigger_and_check(pool, cell, CellData.SpecialType.PROPELLER, 20, 100.0, 180.0, 270, 80.0)
	_trigger_and_check(pool, cell, CellData.SpecialType.ROW_BOMB, 28, 140.0, 220.0, 180, 120.0)
	_trigger_and_check(pool, cell, CellData.SpecialType.COL_BOMB, 28, 140.0, 220.0, 180, 120.0)

	# 播完后应全部回池
	await create_timer(0.8).timeout
	var stats: Dictionary = pool.get_stats()
	if stats["in_use"] != 0:
		_fail("特效播完后仍有粒子未回池: %d" % stats["in_use"])

	if _fails == 0:
		print("FX CHECK OK")
	else:
		push_error("FX CHECK FAILED: %d 项失败" % _fails)
	quit(_fails)


## 构造对应特殊方块并触发，从池中取出最近一个粒子核对参数
## （cell 不写静态类型，避免编译期加载依赖 AutoLoad 的 cell_view.gd）
func _trigger_and_check(pool: Node, cell: Node2D, special: CellData.SpecialType,
		exp_amount: int, exp_vel_min: float, exp_vel_max: float, exp_spread: float, exp_gravity: float) -> void:
	var data := CellData.new()
	data.cell_type = CellData.CellType.NORMAL
	data.color_id = -1
	data.special = special
	cell.refresh(data, false)
	var before: int = pool.get_stats()["in_use"]
	cell.play_special_fx()
	var particles: Array = pool._in_use
	if particles.size() != before + 1:
		_fail("%s 触发后池内粒子数异常: %d -> %d" % [str(special), before, particles.size()])
		return
	var p: CPUParticles2D = particles[particles.size() - 1]
	_expect(p.amount, exp_amount, "%s amount" % str(special))
	_expect_f(p.initial_velocity_min, exp_vel_min, "%s vel_min" % str(special))
	_expect_f(p.initial_velocity_max, exp_vel_max, "%s vel_max" % str(special))
	_expect_f(p.spread, exp_spread, "%s spread" % str(special))
	_expect_f(p.gravity.y, exp_gravity, "%s gravity" % str(special))
	if p.z_index != 100:
		_fail("%s 粒子 z_index 应为 100（置顶），实际 %d" % [str(special), p.z_index])


func _expect(actual: int, expected: int, label: String) -> void:
	if actual != expected:
		_fail("%s 异常：期望 %d，实际 %d" % [label, expected, actual])


func _expect_f(actual: float, expected: float, label: String) -> void:
	if absf(actual - expected) > 0.0001:
		_fail("%s 异常：期望 %f，实际 %f" % [label, expected, actual])


func _fail(reason: String) -> void:
	_fails += 1
	push_error("FAIL: " + reason)
