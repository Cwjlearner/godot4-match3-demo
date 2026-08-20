class_name TaskFlyManager
extends Node

## 任务消除飞粒子管理器（挂在 BoardView 下）：
## 监听 EventBus.task_fly_requested，同帧多个请求合并为一次“群飞”，
## 每个源位置生成 1~3 个 TaskFlyParticle 飞向 HUD 的目标数字。

const PARTICLE_SCRIPT := preload("res://scripts/vfx/task_fly_particle.gd")
const MAX_PARTICLES_PER_TASK := 5

var _pending: Array[Vector2i] = []
var _target_label: Label


func _ready() -> void:
	EventBus.task_fly_requested.connect(_on_task_fly_requested)


func _on_task_fly_requested(from: Vector2i) -> void:
	if not _pending.has(from):
		_pending.append(from)
	_flush.call_deferred()  # 同帧合并，避免每个请求单独开一群


func _flush() -> void:
	if _pending.is_empty():
		return
	var sources := _pending.duplicate()
	_pending.clear()
	var board = get_parent()  # BoardView（Node2D，含 cell_size 与棋盘变换）
	if board == null:
		return
	var target := _get_target_pos()
	for from in sources:
		var cell := float(board.cell_size)
		var source: Vector2 = board.to_global(Vector2(from.x * cell + cell * 0.5, from.y * cell + cell * 0.5))
		var count := randi_range(3, MAX_PARTICLES_PER_TASK)
		for i in count:
			var particle: Node2D = PARTICLE_SCRIPT.new()
			add_child(particle)
			# 起点/终点微随机化，多粒子飞行动线不重叠
			particle.setup(
				source + Vector2(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0)),
				target + Vector2(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0)))


## 目标为 HUD 的 TaskLabel 全局位置（取矩形中心，视觉更准）
func _get_target_pos() -> Vector2:
	if _target_label == null:
		_target_label = get_tree().root.get_node_or_null("Main/HUD/TaskLabel")
	if _target_label == null:
		return Vector2(1200, 60)  # 兜底：右上角附近
	var rect := _target_label.get_global_rect()
	return rect.position + rect.size * 0.5
