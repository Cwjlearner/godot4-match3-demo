class_name WeatherLayer
extends Node2D

## 天气特效层：在游戏画面最上层叠加粒子（雪/雨/花），不影响任何交互。
## - 挂在 CanvasLayer（main.tscn 的 WeatherCanvas，layer=2，位于 HUD 之上）下保证全屏覆盖；
## - z_index=1000 置顶；Node2D / GPUParticles2D 不消费鼠标事件，输入天然穿透；
## - 粒子用 GPUParticles2D（GPU 加速），数量上限 MAX_PARTICLES=200；
## - 天气关闭（NONE）时 process_mode=DISABLED，粒子停止更新、不耗性能；
## - 模式切换统一走 EventBus.weather_changed（F1/F2/F3 快捷键或 HUD 设置面板下拉框）。

enum WeatherType { SNOW, RAIN, FLOWER, NONE }

const MAX_PARTICLES := 200
const TOP_OFFSET := 40.0  # 发射盒中心略高于屏幕顶部，粒子从屏外飘入

@export_group("天气")
@export var weather_type: WeatherType = WeatherType.SNOW:
	set(value):
		weather_type = value
		if _particles != null:
			_apply_weather()
## 强度倍率（0~2）：缩放各模式的粒子数量
@export_range(0.0, 2.0, 0.1) var intensity: float = 1.0:
	set(value):
		intensity = value
		if _particles != null:
			_apply_weather()
## 横向风（像素/秒，影响粒子方向偏角）
@export_range(-300.0, 300.0, 1.0) var wind_x: float = 0.0:
	set(value):
		wind_x = value
		if _particles != null:
			_apply_weather()
## 重力倍率（放大各模式配置里的重力）
@export_range(0.0, 5.0, 0.1) var gravity_scale: float = 1.0:
	set(value):
		gravity_scale = value
		if _particles != null:
			_apply_weather()
@export var weather_config: WeatherConfig = preload("res://resources/vfx/default_weather.tres")

var _particles: GPUParticles2D
var _textures: Dictionary = {}
## 暂停标记（如打开设置面板时）：暂停不发射，恢复后按当前模式继续
var _paused: bool = false


func _ready() -> void:
	EventBus.weather_changed.connect(_on_weather_changed)
	_build_particles()
	_apply_weather()


func _on_weather_changed(mode: int) -> void:
	if mode >= 0 and mode < WeatherType.size():
		weather_type = mode as WeatherType  # setter 触发重应用


## 暂停/恢复天气特效（暂停时等价于“关闭”：停止发射并禁用处理）
func set_paused(p: bool) -> void:
	_paused = p
	_apply_weather()


func _build_particles() -> void:
	_particles = GPUParticles2D.new()
	_particles.name = "WeatherParticles"
	_particles.z_index = 1000
	_particles.one_shot = false  # 循环发射
	_particles.process_material = ParticleProcessMaterial.new()
	add_child(_particles)


## 按当前模式/参数重建粒子系统（关闭时禁用处理）
func _apply_weather() -> void:
	if _particles == null:
		return
	if _paused or weather_type == WeatherType.NONE or weather_config == null:
		_particles.emitting = false
		_particles.visible = false
		process_mode = Node.PROCESS_MODE_DISABLED
		return
	process_mode = Node.PROCESS_MODE_INHERIT
	_particles.visible = true
	var cfg: Dictionary = weather_config.get_params(weather_type)
	var amount := clampi(int(float(cfg.get("amount", 60)) * intensity), 1, MAX_PARTICLES)
	_particles.amount = amount
	_particles.lifetime = float(cfg.get("lifetime", 5.0))
	var mat := _particles.process_material as ParticleProcessMaterial
	var vel: Vector2 = cfg.get("velocity", Vector2(0, 80))
	var dir := Vector3(wind_x + vel.x, maxf(vel.y, 1.0), 0.0)
	var speed := dir.length()
	mat.direction = dir / speed
	mat.spread = float(cfg.get("spread", 20.0))
	mat.initial_velocity_min = speed * 0.85
	mat.initial_velocity_max = speed * 1.15
	mat.gravity = Vector3(0.0, float(cfg.get("gravity", Vector2(0, 30)).y) * gravity_scale, 0.0)
	mat.color = cfg.get("color", Color.WHITE)
	_particles.texture = _texture_for(weather_type)
	_apply_scale(weather_type)
	_update_emission_box()
	_particles.restart()
	_particles.emitting = true


## 按模式设置粒子缩放范围（雨滴细条、花朵偏大、雪花适中）
func _apply_scale(mode: WeatherType) -> void:
	var mat := _particles.process_material as ParticleProcessMaterial
	match mode:
		WeatherType.RAIN:
			mat.scale_min = 0.9
			mat.scale_max = 1.3
		WeatherType.FLOWER:
			mat.scale_min = 0.8
			mat.scale_max = 1.5
		_:
			mat.scale_min = 0.5
			mat.scale_max = 1.1


## 发射盒：横跨整个屏宽、略高于屏幕顶部，保证任意位置都能看到粒子
func _update_emission_box() -> void:
	var size := _viewport_size()
	_particles.position = Vector2(size.x * 0.5, -TOP_OFFSET)
	# 发射盒属性挂在 ParticleProcessMaterial 上（Godot 4 API）
	var mat := _particles.process_material as ParticleProcessMaterial
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.emission_box_extents = Vector3(size.x * 0.5, TOP_OFFSET * 0.5, 0.0)


func _viewport_size() -> Vector2:
	var viewport := get_viewport()
	if viewport == null:
		return Vector2(1280, 720)
	return viewport.get_visible_rect().size


## 按模式取粒子贴图（首次生成后缓存；无外部素材，运行时程序化绘制）
func _texture_for(mode: WeatherType) -> Texture2D:
	var key := int(mode)
	if _textures.has(key):
		return _textures[key]
	var tex: Texture2D
	match mode:
		WeatherType.RAIN:
			tex = _make_streak_texture(Color(0.75, 0.88, 1.0, 0.9))
		WeatherType.FLOWER:
			tex = _make_flower_texture()
		_:
			tex = _make_soft_circle_texture(16, Color(0.95, 0.97, 1.0, 0.95))
	_textures[key] = tex
	return tex


## 柔和圆点（雪/默认）
func _make_soft_circle_texture(size: int, color: Color) -> Texture2D:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var center := Vector2(size - 1, size - 1) * 0.5
	var radius := (size - 1) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x, y).distance_to(center)
			if d <= radius:
				var a := 1.0 - smoothstep(radius * 0.55, radius, d)
				img.set_pixel(x, y, Color(color.r, color.g, color.b, color.a * a))
	return ImageTexture.create_from_image(img)


## 上细下实的雨滴条
func _make_streak_texture(color: Color) -> Texture2D:
	var w := 3
	var h := 14
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in h:
		var t := float(y) / float(h - 1)
		var half := lerpf(0.35, 1.0, t)
		var alpha := 0.3 + 0.7 * t
		for x in w:
			var cx := float(w - 1) * 0.5
			var edge := absf(x - cx) / maxf(half, 0.001)
			if edge <= 1.0:
				img.set_pixel(x, y, Color(color.r, color.g, color.b, color.a * alpha * (1.0 - edge)))
	return ImageTexture.create_from_image(img)


## 五瓣花：5 片花瓣 + 黄色花心
func _make_flower_texture() -> Texture2D:
	var size := 24
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var center := Vector2(size - 1, size - 1) * 0.5
	var petal_color := Color(1.0, 0.55, 0.75, 0.95)
	var core_color := Color(1.0, 0.9, 0.3, 0.95)
	var petal_r := size * 0.22
	var core_r := size * 0.11
	for y in size:
		for x in size:
			var p := Vector2(x, y)
			var d_core := p.distance_to(center)
			var alpha := 0.0
			if d_core <= core_r:
				alpha = 1.0
			else:
				for i in 5:
					var angle := TAU / 5.0 * i - PI / 2.0
					var petal_center := center + Vector2(cos(angle), sin(angle)) * (size * 0.30)
					var d := p.distance_to(petal_center)
					if d <= petal_r:
						alpha = maxf(alpha, 1.0 - smoothstep(petal_r * 0.6, petal_r, d))
			if alpha > 0.0:
				var c := core_color if d_core <= core_r else petal_color
				img.set_pixel(x, y, Color(c.r, c.g, c.b, c.a * alpha))
	return ImageTexture.create_from_image(img)
