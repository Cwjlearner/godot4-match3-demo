class_name TaskFlyParticle
extends Node2D

## 任务消除“绿色宝石飞向剩余数”单粒子：沿二次贝塞尔曲线飞行 0.4s。
## 显眼度增强：宝石加大到 14px + 绿色加法光晕（脉动）+ 尾部拖尾光带 + 随机大小/转速。
## 不创建 Tween，用 _process 手推进度；到达后广播 task_fly_arrived 并自释放。

const DURATION := 0.4
const GEM_SIZE := 14.0
const ARC_OFFSET := 80.0  # 贝塞尔控制点：源位置上方 80px
const GEM_TEXTURE: Texture2D = preload("res://assets/sprites/tiles/tile-grass.png")
const SPARKLE_TEXTURE: Texture2D = preload("res://assets/sprites/particles/sparkle.png")
const TRAIL_POINTS := 7
const TRAIL_COLOR := Color(0.4, 1.0, 0.55, 0.9)

var _a := Vector2.ZERO  # 起点
var _b := Vector2.ZERO  # 控制点
var _c := Vector2.ZERO  # 终点（HUD 剩余数）
var _t := 0.0
var _spin := 0.0
var _size_scale := 1.0
var _trail: PackedVector2Array = []
var _gem: Sprite2D
var _glow: Sprite2D


func setup(from: Vector2, to: Vector2) -> void:
	_a = from
	_b = from + Vector2(0, -ARC_OFFSET)
	_c = to
	_spin = randf_range(-5.0, 5.0)
	_size_scale = randf_range(0.85, 1.2)


func _ready() -> void:
	# 光晕：sparkle 贴图 + 加法混合，营造发光感（随飞行脉动）
	_glow = Sprite2D.new()
	_glow.texture = SPARKLE_TEXTURE
	var spark_size := SPARKLE_TEXTURE.get_size()
	_glow.scale = Vector2(GEM_SIZE * 2.6 / spark_size.x, GEM_SIZE * 2.6 / spark_size.y) * _size_scale
	_glow.modulate = Color(0.5, 1.0, 0.6, 0.5)
	var glow_mat := CanvasItemMaterial.new()
	glow_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = glow_mat
	add_child(_glow)
	# 宝石本体：独立旋转（节点自身保持不旋转，拖尾绘制坐标系不受影响）
	_gem = Sprite2D.new()
	_gem.texture = GEM_TEXTURE
	var tex_size := GEM_TEXTURE.get_size()
	_gem.scale = Vector2(GEM_SIZE / tex_size.x, GEM_SIZE / tex_size.y) * _size_scale
	add_child(_gem)


func _process(delta: float) -> void:
	_t += delta / DURATION
	if _t >= 1.0:
		_update_curve(1.0)
		_finish()
		return
	_update_curve(_t)
	_gem.rotation += _spin * delta
	_glow.modulate.a = 0.42 + 0.2 * sin(_t * 16.0)  # 光晕脉动
	# 记录拖尾（世界坐标），下一帧转局部绘制
	_trail.append(global_position)
	if _trail.size() > TRAIL_POINTS:
		_trail = _trail.slice(maxi(0, _trail.size() - TRAIL_POINTS))
	queue_redraw()


## 二次贝塞尔：p = (1-t)²A + 2(1-t)tB + t²C
func _update_curve(t: float) -> void:
	var u := 1.0 - t
	global_position = u * u * _a + 2.0 * u * t * _b + t * t * _c


func _draw() -> void:
	if _trail.size() < 2:
		return
	# 世界坐标 -> 局部坐标（节点无旋转，拖尾不会随宝石旋转漂移）
	var pts := PackedVector2Array()
	for p in _trail:
		pts.append(p - global_position)
	for i in range(pts.size() - 1):
		var fade := 0.15 + 0.55 * float(i + 1) / float(pts.size())
		draw_line(pts[i], pts[i + 1], Color(TRAIL_COLOR.r, TRAIL_COLOR.g, TRAIL_COLOR.b, TRAIL_COLOR.a * fade), 3.0)
	# 头部亮带，增强方向感
	draw_line(pts[pts.size() - 2], pts[pts.size() - 1], Color(0.8, 1.0, 0.85, 0.9), 1.6)


func _finish() -> void:
	EventBus.task_fly_arrived.emit()
	queue_free()
