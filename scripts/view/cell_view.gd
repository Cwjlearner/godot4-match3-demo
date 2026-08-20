class_name CellView
extends Node2D

## 单个方块的渲染：瓷砖贴图 + 特殊方块动态图标 + 发光 + 粒子 VFX 容器。
## 特殊图标参考 workflows/special-tile-ui-fx.md（BOMB/PROPELLER/ROW_BOMB/COL_BOMB/TASK）。

const PALETTE: Array[Color] = [
	Color(0.96, 0.35, 0.36),  # 红
	Color(0.98, 0.80, 0.28),  # 黄
	Color(0.45, 0.86, 0.48),  # 绿
	Color(0.38, 0.64, 0.96),  # 蓝
]

const TILE_TEXTURES: Array[Texture2D] = [
	preload("res://assets/sprites/tiles/tile-gem.png"),
	preload("res://assets/sprites/tiles/tile-godot.png"),
	preload("res://assets/sprites/tiles/tile-grass.png"),
	preload("res://assets/sprites/tiles/tile-kenney.png"),
]
const TASK_TEXTURE: Texture2D = preload("res://assets/sprites/tiles/tile-spikes.png")
const SPARKLE_TEXTURE: Texture2D = preload("res://assets/sprites/particles/sparkle.png")

const SELECT_COLOR := Color(1.0, 1.0, 1.0, 0.95)
const SPECIAL_BASE := Color(0.24, 0.26, 0.33)

var cell_size: int = 64
var data: CellData
var selected: bool = false

## 显示快照：refresh 时拷贝一次。模型结算会 reset 共享的 CellData，
## 动画期间按快照绘制，保证“跌出/消失”特效能看到方块本体。
var _snap_type: CellData.CellType = CellData.CellType.EMPTY
var _snap_color: int = -1
var _snap_special: CellData.SpecialType = CellData.SpecialType.NONE

var glow: Sprite2D
var vfx: Node2D
var _styles: Dictionary = {}
var _anim_accum: float = 0.0


## 供表现层（粒子/飘字）取方块颜色；特殊方块无颜色，统一用中性底色
static func color_for(p_data: CellData) -> Color:
	if p_data == null:
		return Color.WHITE
	if p_data.is_special():
		return SPECIAL_BASE
	if p_data.color_id >= 0:
		return PALETTE[p_data.color_id % PALETTE.size()]
	return Color.WHITE


## 当前显示快照的颜色（供粒子等表现层取色；模型 reset 后仍可用）
func snapshot_color() -> Color:
	match _snap_type:
		CellData.CellType.TASK:
			return Color(0.55, 0.58, 0.7)
		CellData.CellType.NORMAL:
			if _snap_special != CellData.SpecialType.NONE:
				return SPECIAL_BASE
			if _snap_color >= 0:
				return PALETTE[_snap_color % PALETTE.size()]
	return Color.WHITE


## 当前显示快照是否为任务方块（供消除动画判断是否触发“飞向 HUD”特效）
func is_task_snapshot() -> bool:
	return _snap_type == CellData.CellType.TASK


func _ready() -> void:
	_init_visuals()


## 子节点结构：GlowLight（发光）+ VFX（粒子容器），与参考工作流对应
func _init_visuals() -> void:
	glow = Sprite2D.new()
	glow.name = "GlowLight"
	glow.texture = SPARKLE_TEXTURE
	glow.scale = Vector2(1.6, 1.6)
	glow.modulate = Color(1, 1, 1, 0.35)
	# Godot 4 的 2D 加法混合通过 CanvasItemMaterial 设置
	var glow_material := CanvasItemMaterial.new()
	glow_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = glow_material
	glow.visible = false
	add_child(glow)
	vfx = Node2D.new()
	vfx.name = "VFX"
	add_child(vfx)


func _process(delta: float) -> void:
	# 特殊/任务动画按约 30fps 重绘，降低每帧绘制开销（33 个任务方块是主要绘制热点）
	_anim_accum += delta
	if _anim_accum < 1.0 / 30.0:
		return
	_anim_accum = fmod(_anim_accum, 1.0 / 30.0)
	if _snap_type == CellData.CellType.TASK or _snap_special != CellData.SpecialType.NONE:
		queue_redraw()


func refresh(p_data: CellData, p_selected: bool) -> void:
	data = p_data
	selected = p_selected
	if p_data == null:
		_snap_type = CellData.CellType.EMPTY
		_snap_color = -1
		_snap_special = CellData.SpecialType.NONE
	else:
		_snap_type = p_data.cell_type
		_snap_color = p_data.color_id
		_snap_special = p_data.special
	set_process(_snap_type == CellData.CellType.TASK or _snap_special != CellData.SpecialType.NONE)
	update_glow()
	queue_redraw()


func refresh_selection(p_selected: bool) -> void:
	selected = p_selected
	update_glow()
	queue_redraw()


## 根据特殊方块类型设置发光颜色/强度
func update_glow() -> void:
	if glow == null:
		return
	if _snap_special == CellData.SpecialType.NONE:
		glow.visible = false
		return
	glow.visible = true
	match _snap_special:
		CellData.SpecialType.BOMB:
			glow.modulate = Color(1.0, 0.3, 0.0, 0.5)
			glow.scale = Vector2(1.9, 1.9)
		CellData.SpecialType.PROPELLER:
			glow.modulate = Color(0.0, 1.0, 0.5, 0.45)
			glow.scale = Vector2(1.5, 1.5)
		CellData.SpecialType.ROW_BOMB:
			glow.modulate = Color(1.0, 0.8, 0.0, 0.4)
			glow.scale = Vector2(1.4, 1.4)
		CellData.SpecialType.COL_BOMB:
			glow.modulate = Color(0.0, 0.6, 1.0, 0.4)
			glow.scale = Vector2(1.4, 1.4)
	if selected:
		glow.modulate.a = minf(glow.modulate.a + 0.3, 1.0)


func _draw() -> void:
	if _snap_type == CellData.CellType.EMPTY:
		return
	var pad := 3.0
	var rect := Rect2(Vector2(pad, pad), Vector2(cell_size - pad * 2.0, cell_size - pad * 2.0))
	var t := Time.get_ticks_msec() * 0.001
	var center := rect.get_center()
	match _snap_type:
		CellData.CellType.TASK:
			draw_texture_rect(TASK_TEXTURE, rect, false)
			_draw_target(center, cell_size * 0.36, t)
		CellData.CellType.NORMAL:
			if _snap_special != CellData.SpecialType.NONE:
				# 特殊方块：深色圆角底板（与所有宝石贴图区分），再叠加动态图标
				_draw_rounded(rect, SPECIAL_BASE, Color(0.48, 0.52, 0.62))
				_draw_special(_snap_special, center, cell_size * 0.34, t)
			else:
				var idx: int = _snap_color % TILE_TEXTURES.size()
				var tint := Color(1, 1, 1, 1)
				if _snap_color >= TILE_TEXTURES.size():
					# 颜色数超过贴图数时按色相微调，避免不同逻辑颜色显示成同一张贴图
					tint = Color.from_hsv(fmod(float(_snap_color) * 0.17, 1.0), 0.45, 1.0)
				draw_texture_rect(TILE_TEXTURES[idx], rect, false, tint)
	if selected:
		draw_rect(rect, SELECT_COLOR, false, 3.0)


## 深色圆角底板（特殊方块专用，避免与宝石贴图底色/形状冲突）
func _draw_rounded(rect: Rect2, bg: Color, border: Color) -> void:
	var style := _style_for(bg, border)
	draw_style_box(style, rect)


func _style_for(bg: Color, border: Color) -> StyleBoxFlat:
	var key := "%s_%s" % [str(bg), str(border)]
	if not _styles.has(key):
		var style := StyleBoxFlat.new()
		style.bg_color = bg
		style.border_color = border
		style.set_corner_radius_all(12)
		style.set_border_width_all(2)
		style.anti_aliasing = true
		_styles[key] = style
	return _styles[key]


func _draw_special(special_type: CellData.SpecialType, center: Vector2, r: float, t: float) -> void:
	match special_type:
		CellData.SpecialType.BOMB:
			_draw_bomb(center, r, t)
		CellData.SpecialType.PROPELLER:
			_draw_propeller(center, r, t)
		CellData.SpecialType.ROW_BOMB:
			_draw_row_bomb(center, r, t)
		CellData.SpecialType.COL_BOMB:
			_draw_col_bomb(center, r, t)


## 大炸弹：脉动光圈 + 熔岩核心 + 闪光十字
func _draw_bomb(center: Vector2, r: float, t: float) -> void:
	var pulse := sin(t * 4.0) * 0.3 + 0.7
	for i in 4:
		var rad := r * (0.45 + i * 0.18)
		var alpha := (0.8 - i * 0.18) * pulse
		draw_arc(center, rad, 0.0, TAU, 20, Color(1.0, 0.3 - i * 0.05, 0.0, alpha), 2.5)
	var core_s := sin(t * 6.0) * 0.15 + 0.85
	var core_r := r * 0.5 * core_s
	draw_circle(center, core_r, Color(1.0, 0.4, 0.0))
	draw_circle(center, core_r * 0.6, Color(1.0, 0.7, 0.3))
	draw_circle(center, core_r * 0.25, Color(1.0, 1.0, 0.7))
	if sin(t * 8.0) > 0.7:
		draw_line(center - Vector2(r, 0.0), center + Vector2(r, 0.0), Color(1, 1, 1, 0.8), 2.0)
		draw_line(center - Vector2(0.0, r), center + Vector2(0.0, r), Color(1, 1, 1, 0.8), 2.0)


## 螺旋桨：四叶旋转桨叶 + 中心轴 + 拖尾光点
func _draw_propeller(center: Vector2, r: float, t: float) -> void:
	var angle := t * 6.0
	for arm in 4:
		var a := angle + arm * PI / 2.0
		var tip := center + Vector2(cos(a), sin(a)) * r * 0.9
		var blade_off := Vector2(cos(a + PI / 2.0), sin(a + PI / 2.0)) * r * 0.35
		var blade_w := Vector2(cos(a), sin(a)) * r * 0.15
		draw_colored_polygon(PackedVector2Array([
			tip - blade_off + blade_w,
			tip - blade_off - blade_w,
			tip + blade_off - blade_w,
			tip + blade_off + blade_w,
		]), Color(0.0, 1.0, 0.5, 0.9))
	draw_circle(center, r * 0.3, Color(0.0, 0.9, 0.5))
	draw_circle(center, r * 0.15, Color(0.8, 1.0, 0.8))
	for i in 5:
		var trail_a := angle - i * 0.15
		var tp := center + Vector2(cos(trail_a), sin(trail_a)) * r * 0.55
		draw_circle(tp, 2.0, Color(0.0, 1.0, 0.5, 0.4 - i * 0.08))


## 目标（任务方块）：旋转彩虹圆环 + 十字准星
func _draw_target(center: Vector2, r: float, t: float) -> void:
	var hue := fmod(t * 0.3, 1.0)
	for i in 3:
		var rad := r * (0.28 + i * 0.2)
		var ring_hue := fmod(hue + i * 0.15, 1.0)
		var c := Color.from_hsv(ring_hue, 0.8, 1.0, 0.9)
		for j in range(6):
			var a1 := TAU / 6.0 * j + t
			var a2 := TAU / 6.0 * (j + 0.7) + t
			draw_arc(center, rad, a1, a2, 3, c, 1.5)
	var cp := sin(t * 5.0) * 0.1 + 0.9
	var cl := r * 1.1 * cp
	var ca := sin(t * 5.0) * 0.3 + 0.7
	var cc := Color(1.0, 1.0, 1.0, ca)
	draw_line(center + Vector2(-cl, 0.0), center + Vector2(cl, 0.0), cc, 1.5)
	draw_line(center + Vector2(0.0, -cl), center + Vector2(0.0, cl), cc, 1.5)
	draw_circle(center, r * 0.14, Color.from_hsv(hue, 1.0, 1.0))


## 横排炸弹：横向波浪线 + 左右箭头
func _draw_row_bomb(center: Vector2, r: float, t: float) -> void:
	var wave := fmod(t * 2.0, 1.0)
	for i in 5:
		var off := (i - 2) * r * 0.35
		var alpha := (1.0 - absf(off) / (r * 2.0)) * (1.0 - wave)
		var wo := wave * r * 0.3
		draw_line(center + Vector2(-r, off - wo), center + Vector2(r, off - wo), Color(1.0, 0.8, 0.0, alpha), 4.0)
	var ac := Color(1.0, 0.85, 0.0, 0.9)
	_arrow_head(center + Vector2(-r * 0.6, 0.0), Vector2(-1, 0), r * 0.3, ac)
	_arrow_head(center + Vector2(r * 0.6, 0.0), Vector2(1, 0), r * 0.3, ac)
	draw_line(center + Vector2(-r * 0.8, 0.0), center + Vector2(r * 0.8, 0.0), Color(1.0, 1.0, 0.6, 0.9), 2.0)


## 竖列炸弹：纵向波浪线 + 上下箭头
func _draw_col_bomb(center: Vector2, r: float, t: float) -> void:
	var wave := fmod(t * 2.0, 1.0)
	for i in 5:
		var off := (i - 2) * r * 0.35
		var alpha := (1.0 - absf(off) / (r * 2.0)) * (1.0 - wave)
		var wo := wave * r * 0.3
		draw_line(center + Vector2(off - wo, -r), center + Vector2(off - wo, r), Color(0.0, 0.6, 1.0, alpha), 4.0)
	var ac := Color(0.3, 0.7, 1.0, 0.9)
	_arrow_head(center + Vector2(0.0, -r * 0.6), Vector2(0, -1), r * 0.3, ac)
	_arrow_head(center + Vector2(0.0, r * 0.6), Vector2(0, 1), r * 0.3, ac)
	draw_line(center + Vector2(0.0, -r * 0.8), center + Vector2(0.0, r * 0.8), Color(0.6, 0.9, 1.0, 0.9), 2.0)


func _arrow_head(pos: Vector2, dir: Vector2, size: float, color: Color) -> void:
	var tip := pos + dir * size
	var perp := Vector2(-dir.y, dir.x)
	var left := pos + dir * size * 0.3 + perp * size * 0.4
	var right := pos + dir * size * 0.3 - perp * size * 0.4
	draw_colored_polygon(PackedVector2Array([tip, left, right]), color)


## 特殊方块生成/出现在棋盘上的弹入动画
func animate_appear() -> void:
	scale = Vector2.ZERO
	modulate.a = 0.0
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "modulate:a", 1.0, 0.2)
	# 生成时的闪光淡出：弹入完成后亮一下再回到正常，强调“合成瞬间”
	tween.chain().tween_property(self, "modulate", Color(2.4, 2.4, 2.4, 1.0), 0.08)
	tween.tween_property(self, "modulate", Color.WHITE, 0.18)


## 触发时的粒子特效（按类型：炸弹多而猛、螺旋桨/行列为环形闪光）
func play_special_fx() -> void:
	if _snap_special == CellData.SpecialType.NONE:
		return
	_spawn_fx(_snap_special)


func _fx_color(special_type: CellData.SpecialType) -> Color:
	match special_type:
		CellData.SpecialType.BOMB:
			return Color(1.0, 0.4, 0.1)
		CellData.SpecialType.PROPELLER:
			return Color(0.2, 1.0, 0.6)
		CellData.SpecialType.ROW_BOMB:
			return Color(1.0, 0.85, 0.2)
		CellData.SpecialType.COL_BOMB:
			return Color(0.3, 0.7, 1.0)
		_:
			return Color(1.0, 1.0, 0.8)


## 每种特殊类型的专属粒子参数：数量、初速范围、喷射角度（spread）、重力
func _fx_config(special_type: CellData.SpecialType) -> Dictionary:
	match special_type:
		CellData.SpecialType.BOMB:
			return {"amount": 40, "vel_min": 180, "vel_max": 350, "spread": 360, "gravity": Vector2(0, 200)}
		CellData.SpecialType.PROPELLER:
			return {"amount": 20, "vel_min": 100, "vel_max": 180, "spread": 270, "gravity": Vector2(0, 80)}
		CellData.SpecialType.ROW_BOMB:
			return {"amount": 28, "vel_min": 140, "vel_max": 220, "spread": 180, "gravity": Vector2(0, 120)}
		CellData.SpecialType.COL_BOMB:
			return {"amount": 28, "vel_min": 140, "vel_max": 220, "spread": 180, "gravity": Vector2(0, 120)}
		_:
			return {"amount": 24, "vel_min": 120, "vel_max": 200, "spread": 180, "gravity": Vector2(0, 120)}


## 触发时的粒子爆发：按 _fx_config 差异化参数，粒子从 ParticlePool 获取
## （挂在池节点下，用全局坐标定位），播完由池自动回收。
func _spawn_fx(special_type: CellData.SpecialType) -> void:
	var cfg: Dictionary = _fx_config(special_type)
	var particles := ParticlePool.acquire()
	particles.global_position = to_global(Vector2(cell_size, cell_size) * 0.5)
	particles.texture = SPARKLE_TEXTURE
	particles.amount = cfg["amount"]
	particles.lifetime = 0.6
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.direction = Vector2.ZERO
	particles.spread = cfg["spread"]
	particles.initial_velocity_min = cfg["vel_min"]
	particles.initial_velocity_max = cfg["vel_max"]
	particles.gravity = cfg["gravity"]
	particles.scale_amount_min = 0.4
	particles.scale_amount_max = 0.9
	particles.color = _fx_color(special_type)
	particles.restart()
