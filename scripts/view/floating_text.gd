class_name FloatingText
extends Node2D

## 消除飘字：延迟 0.08s 后弹入（0.5 → 1.3 → 1.0），同时上浮 + 淡出，播完自释放。
## 字号按本次消除数量分级：<4 → 18 号，4~5 → 21 号，>=6 → 24 号。
var _text: String = ""
var _color: Color = Color.WHITE
var _count: int = -1
## 字体/描边参数由 VFXConfig 注入（setup 的 p_vfx）；null 时回退 ThemeDB 默认字体与内置字号
var _font: Font = null
var _font_size_small := 18
var _font_size_medium := 21
var _font_size_large := 24
var _outline_color := Color(0, 0, 0, 0.8)
var _outline_size := 4


## p_count：本次消除的方块数量，用于动态字号；默认 -1 按小字号处理
## p_vfx：VFXConfig，注入字体/字号/描边（null 时用内置默认值）
func setup(p_text: String, p_color: Color, p_count: int = -1, p_vfx: VFXConfig = null) -> void:
	_text = p_text
	_color = p_color
	_count = p_count
	if p_vfx != null:
		_font = p_vfx.float_font
		_font_size_small = p_vfx.float_font_size_small
		_font_size_medium = p_vfx.float_font_size_medium
		_font_size_large = p_vfx.float_font_size_large
		_outline_color = p_vfx.float_outline_color
		_outline_size = p_vfx.float_outline_size
	queue_redraw()


func _ready() -> void:
	scale = Vector2(0.5, 0.5)
	var tween := create_tween()
	# 延迟 0.08s：先让消除粒子爆发，再弹出飘字，节奏更有层次
	tween.tween_interval(0.08)
	tween.set_parallel(true)
	# 弹入：0.5 -> 1.3（TRANS_BACK 过冲回弹），带打击感
	tween.tween_property(self, "scale", Vector2(1.3, 1.3), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# 过冲后回落稳定到 1.0
	tween.tween_property(self, "scale", Vector2.ONE, 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).set_delay(0.12)
	# 上浮
	tween.tween_property(self, "position:y", position.y - 32.0, 0.5)
	# 停留片刻后淡出
	tween.tween_property(self, "modulate:a", 0.0, 0.35).set_delay(0.3)
	tween.chain().tween_callback(queue_free)


## 按消除数量分级字号：<4 → 18，4~5 → 21，>=6 → 24
func _font_size() -> int:
	if _count >= 6:
		return _font_size_large
	if _count >= 4:
		return _font_size_medium
	return _font_size_small


func _draw() -> void:
	if _text.is_empty():
		return
	var font: Font = _font if _font != null else ThemeDB.fallback_font
	var font_size := _font_size()
	# 基线取 (ascent - descent) / 2，使文本视觉中心对准节点原点，弹入缩放不漂移
	var baseline := (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	var pos := Vector2(-60, baseline)
	# 先描边后填充，形成带描边的飘字
	if _outline_size > 0:
		draw_string_outline(font, pos, _text, HORIZONTAL_ALIGNMENT_CENTER, 120, font_size, _outline_size, _outline_color)
	draw_string(font, pos, _text, HORIZONTAL_ALIGNMENT_CENTER, 120, font_size, _color)
