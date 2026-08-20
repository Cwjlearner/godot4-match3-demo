extends SceneTree

## 粒子对象池无头测试：验证 AutoLoad 注册、复用、增长、回池与容量上限。
## 运行：godot --headless --path . -s res://tests/pool_check.gd
## 退出码 0 = 全部通过；非 0 = 失败数。

var _fails: int = 0


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	await process_frame
	var pool: Node = root.get_node_or_null("ParticlePool")
	if pool == null:
		_fail("ParticlePool AutoLoad 未注册")
		quit(_fails)
		return

	# 1) 预热后的初始状态
	var stats: Dictionary = pool.get_stats()
	if stats["available"] != 4 or stats["in_use"] != 0 or stats["total"] != 4:
		_fail("初始池状态异常: %s" % str(stats))

	# 2) 一次完整爆发：获取 12 个并发射，等播完后应全部回池
	var batch := _acquire_batch(pool, 12)
	if batch.size() != 12:
		_fail("首次获取 12 个粒子失败，实际 %d" % batch.size())
	_fire_batch(batch)
	await create_timer(0.8).timeout
	stats = pool.get_stats()
	if stats["in_use"] != 0:
		_fail("播完后仍有 %d 个粒子未回池" % stats["in_use"])
	if stats["available"] != 12:
		_fail("播完后应有 12 个空闲粒子，实际 %d" % stats["available"])

	# 3) 反复爆发不应持续创建新粒子（总数保持不变）
	var before_total: int = stats["total"]
	for i in 5:
		var burst := _acquire_batch(pool, 8)
		_fire_batch(burst)
		await create_timer(0.8).timeout
	stats = pool.get_stats()
	if stats["total"] != before_total:
		_fail("反复爆发后池被无谓扩容: %d -> %d" % [before_total, stats["total"]])
	if stats["in_use"] != 0:
		_fail("反复爆发后仍有粒子未回池")

	# 4) 超过容量上限：常驻池封顶 64，多余的临时粒子播完自释放
	var over := _acquire_batch(pool, 70)
	_fire_batch(over)
	await create_timer(0.8).timeout
	stats = pool.get_stats()
	if stats["total"] != 64:
		_fail("常驻池应封顶 64，实际 %d" % stats["total"])
	if stats["in_use"] != 0:
		_fail("超量爆发后仍有粒子未回池/释放")
	if stats["available"] > 64:
		_fail("回池数量异常（可能重复回池）: available=%d" % stats["available"])

	if _fails == 0:
		print("POOL CHECK OK")
	else:
		push_error("POOL CHECK FAILED: %d 项失败" % _fails)
	quit(_fails)


## 从池中连续获取指定数量的粒子
func _acquire_batch(pool: Node, count: int) -> Array[CPUParticles2D]:
	var result: Array[CPUParticles2D] = []
	for i in count:
		var p: CPUParticles2D = pool.acquire()
		if p == null:
			_fail("acquire 返回空粒子（第 %d 个）" % i)
			continue
		result.append(p)
	return result


## 发射一批粒子（复用调用方的设置方式：one_shot + restart）
func _fire_batch(batch: Array[CPUParticles2D]) -> void:
	for p in batch:
		p.amount = 10
		p.lifetime = 0.35
		p.explosiveness = 1.0
		p.direction = Vector2.ZERO
		p.spread = 180.0
		p.restart()


func _fail(reason: String) -> void:
	_fails += 1
	push_error("FAIL: " + reason)
