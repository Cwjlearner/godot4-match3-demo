extends Node

## 粒子对象池（AutoLoad）
## 参考 godot-gdscript-patterns Skill 的 Pattern 4: Object Pooling。
## 消除/特效爆发会频繁创建 CPUParticles2D，改为池化复用，避免频繁 new/free 造成 GC 卡顿。
## 用法：var p := ParticlePool.acquire()  →  配置参数  →  p.restart()
## 播完（finished 信号）后由本池自动回收，调用方无需 queue_free。

## 预创建数量：避免首次爆发时的分配卡顿
const INITIAL_SIZE := 4
## 池容量上限：超过后临时创建并自释放，防止极端连锁时无限膨胀
const MAX_POOL_SIZE := 64

## 空闲粒子（可复用）
var _available: Array[CPUParticles2D] = []
## 正在发射中的粒子
var _in_use: Array[CPUParticles2D] = []
## 池内累计创建的常驻粒子数（不含临时粒子）
var _total := 0


func _ready() -> void:
	# 预热池，避免首次消除时一次性分配多个粒子
	for i in INITIAL_SIZE:
		_available.append(_create_instance())


## 从池中获取一个粒子：优先复用空闲实例，池满则创建临时实例。
## 返回的粒子处于“待发射”状态（隐藏、未开启），调用方配置参数后调用 restart()。
func acquire() -> CPUParticles2D:
	var particles: CPUParticles2D
	var pooled := true
	if _available.is_empty():
		if _total < MAX_POOL_SIZE:
			particles = _create_instance()
		else:
			# 池已满：改用临时粒子，播完自释放，不回池
			particles = _create_temp()
			pooled = false
	else:
		particles = _available.pop_back()
	_activate(particles)
	# 临时粒子由自身释放，不纳入池的 in_use 统计，避免释放后留下悬空引用
	if pooled:
		_in_use.append(particles)
	return particles


## 激活粒子：恢复处理并显示（临时与常驻粒子共用，避免遗漏导致不发射）
func _activate(particles: CPUParticles2D) -> void:
	particles.process_mode = Node.PROCESS_MODE_INHERIT
	particles.visible = true
	# 特效粒子统一置顶绘制，避免被棋盘/背景遮挡（池挂在 AutoLoad 下，位于主场景之前）
	particles.z_index = 100


## 创建并挂入池的常驻粒子（回池信号已连接）
func _create_instance() -> CPUParticles2D:
	var particles := CPUParticles2D.new()
	_reset_to_idle(particles)
	add_child(particles)
	particles.finished.connect(_return_to_pool.bind(particles))
	_total += 1
	return particles


## 创建池满时的临时粒子：播完直接释放，不回池
func _create_temp() -> CPUParticles2D:
	var particles := CPUParticles2D.new()
	_reset_to_idle(particles)
	add_child(particles)
	particles.finished.connect(particles.queue_free)
	return particles


## one_shot 播完的回池处理：停止发射、隐藏、禁用处理并放回空闲队列
func _return_to_pool(particles: CPUParticles2D) -> void:
	if particles not in _in_use:
		return
	_in_use.erase(particles)
	_reset_to_idle(particles)
	_available.append(particles)


## 复位粒子为“空闲”状态：隐藏、停止发射、关闭处理（空闲时不消耗性能）
func _reset_to_idle(particles: CPUParticles2D) -> void:
	# 本池专用于一次性爆发特效，统一 one_shot，保证 finished 一定能触发回池/自释放
	particles.one_shot = true
	particles.emitting = false
	particles.visible = false
	particles.process_mode = Node.PROCESS_MODE_DISABLED


## 池状态快照（测试/调试用）：available = 空闲数，in_use = 发射中数，total = 常驻池大小
func get_stats() -> Dictionary:
	return {
		"available": _available.size(),
		"in_use": _in_use.size(),
		"total": _total,
	}
