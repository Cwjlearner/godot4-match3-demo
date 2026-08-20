class_name GuideLine
extends Node2D

## 螺旋桨指引特效：黄色闪光沿二次贝塞尔曲线飞向目标，带粒子拖尾；
## 到达后目标脉冲提示，随后由控制器消除该目标。播放完成后自动释放。

const _SPARK_COLOR := Color(1.0, 0.9, 0.2)
const _TRAIL_TEXTURE: Texture2D = preload("res://assets/sprites/particles/sparkle.png")

var from_pos: Vector2 = Vector2.ZERO
var to_pos: Vector2 = Vector2.ZERO
var _control: Vector2 = Vector2.ZERO
var _progress: float = 0.0
var _trail_accum: float = 0.0


func setup(p_from: Vector2, p_to: Vector2) -> void:
	from_pos = p_from
	to_pos = p_to
	# 控制点：中点上移一段垂直距离，形成弧线
	var mid := (from_pos + to_pos) * 0.5
	var dir := (to_pos - from_pos).normalized()
	var perp := Vector2(-dir.y, dir.x)
	var dist := from_pos.distance_to(to_pos)
	_control = mid + perp * dist * 0.45
	queue_redraw()


func _ready() -> void:
	var tween := create_tween()
	tween.tween_property(self, "_progress", 1.0, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(self, "modulate:a", 0.0, 0.25).set_delay(0.35)
	tween.chain().tween_callback(queue_free)


func _process(delta: float) -> void:
	# tween 只改 _progress 不会自动重绘，必须每帧 queue_redraw 才能看到闪光移动
	queue_redraw()
	_trail_accum += delta
	if _trail_accum >= 0.03:
		_trail_accum = 0.0
		_spawn_trail_particle(_bezier(_progress))


## 粒子拖尾：沿路径每隔一小段喷一个黄色小闪光
func _spawn_trail_particle(at: Vector2) -> void:
	# 从对象池获取（挂在池节点下，用全局坐标定位），播完由池自动回收
	var p := ParticlePool.acquire()
	p.global_position = to_global(at)
	p.texture = _TRAIL_TEXTURE
	p.amount = 3
	p.lifetime = 0.3
	p.one_shot = true
	p.explosiveness = 0.6
	p.direction = Vector2.ZERO
	p.spread = 180.0
	p.initial_velocity_min = 10.0
	p.initial_velocity_max = 40.0
	p.gravity = Vector2(0, 0)
	p.scale_amount_min = 0.3
	p.scale_amount_max = 0.7
	p.color = _SPARK_COLOR
	p.restart()


func _bezier(t: float) -> Vector2:
	var inv := 1.0 - t
	return inv * inv * from_pos + 2.0 * inv * t * _control + t * t * to_pos


func _draw() -> void:
	# 目标点圆圈（脉冲提示）
	var pulse := 0.5 + 0.5 * sin(_progress * PI * 3.0)
	draw_circle(to_pos, 12.0 + pulse * 6.0, Color(_SPARK_COLOR, 0.3))
	draw_circle(to_pos, 5.0, Color(1, 1, 1, 0.9))
	# 黄色闪光本体 + 密集拖尾
	var tip := _bezier(_progress)
	draw_circle(tip, 13.0, Color(_SPARK_COLOR, 0.5))
	draw_circle(tip, 7.0, Color(1.0, 0.95, 0.5, 0.95))
	draw_circle(tip, 3.5, Color(1, 1, 1, 1.0))
	for i in 6:
		var tp := _bezier(maxf(0.0, _progress - (i + 1) * 0.05))
		draw_circle(tp, 6.0 - i * 0.8, Color(_SPARK_COLOR, 0.35 - i * 0.05))
