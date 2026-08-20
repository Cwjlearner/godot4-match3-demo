class_name Onboarding
extends CanvasLayer

## 交互引导层（挂在 main.tscn，layer=100 最顶层）：
## 1. 首次进入：分步引导（聚光灯高亮棋盘/进度条 + 文案气泡 + 下一步/跳过，写入 user://onboarding_seen）
## 2. 上下文提示：特殊方块首次合成时弹出解锁 Toast
## 3. 智能提示：游玩中闲置 20s 后轮播操作小贴士

const SEEN_FILE := "user://onboarding_seen"
const IDLE_HINT_MS := 20000
const UI_THEME: Theme = preload("res://assets/ui/ui_secondary.tres")
const CJK_FONT_NAMES: Array[String] = ["Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC", "SimHei"]

var _guide_overlay: Control
var _dim: ColorRect
var _spotlight: Spotlight
var _bubble: PanelContainer
var _bubble_label: Label
var _next_btn: Button
var _skip_btn: Button
var _toast_label: Label
var _toast_tween: Tween
var _toast_visible := false
var _steps: Array = []
var _step_index := 0
var _unlocked: Dictionary = {}
var _idle_index := 0
var _next_hint_at := 0
var _idle_hints: Array[String] = []
var _cjk_font: SystemFont


## 聚光灯：在暗色遮罩上“挖出”高亮区域并描边
class Spotlight extends Control:
	var rect := Rect2()

	func _draw() -> void:
		var s := size
		var dark := Color(0, 0, 0, 0.62)
		if rect.position.y > 0.0:
			draw_rect(Rect2(0, 0, s.x, rect.position.y), dark)
		if rect.end.y < s.y:
			draw_rect(Rect2(0, rect.end.y, s.x, s.y - rect.end.y), dark)
		if rect.position.x > 0.0:
			draw_rect(Rect2(0, rect.position.y, rect.position.x, rect.size.y), dark)
		if rect.end.x < s.x:
			draw_rect(Rect2(rect.end.x, rect.position.y, s.x - rect.end.x, rect.size.y), dark)
		draw_rect(rect, Color(1.0, 0.9, 0.35, 0.95), false, 3.0)


func _ready() -> void:
	_cjk_font = SystemFont.new()
	_cjk_font.font_names = PackedStringArray(CJK_FONT_NAMES)
	_idle_hints = [
		"hint_idle_1",
		"hint_idle_2",
		"hint_idle_3",
	]
	_build_ui()
	EventBus.special_formed.connect(_on_special_formed)
	EventBus.locale_changed.connect(_on_locale_changed)
	_next_hint_at = Time.get_ticks_msec() + IDLE_HINT_MS
	_refresh_texts()
	# 等场景全部 _ready（棋盘布局完成）后再启动首次引导
	if not _has_seen():
		start_guide.call_deferred()


func _build_ui() -> void:
	# 引导遮罩层
	_guide_overlay = Control.new()
	_guide_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_guide_overlay.mouse_filter = Control.MOUSE_FILTER_STOP  # 引导期间拦截棋盘点击
	_guide_overlay.visible = false
	add_child(_guide_overlay)
	_dim = ColorRect.new()
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0, 0, 0, 0.62)
	_guide_overlay.add_child(_dim)
	_spotlight = Spotlight.new()
	_spotlight.set_anchors_preset(Control.PRESET_FULL_RECT)
	_spotlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_guide_overlay.add_child(_spotlight)
	_bubble = PanelContainer.new()
	_bubble.theme = UI_THEME
	_bubble.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_bubble.position = Vector2(-260, -160)
	_bubble.size = Vector2(520, 0)
	_guide_overlay.add_child(_bubble)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_bubble.add_child(box)
	_bubble_label = Label.new()
	_bubble_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bubble_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_bubble_label)
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	box.add_child(btn_row)
	_skip_btn = Button.new()
	_skip_btn.theme = UI_THEME
	_skip_btn.pressed.connect(_finish_guide)
	btn_row.add_child(_skip_btn)
	_next_btn = Button.new()
	_next_btn.theme = UI_THEME
	_next_btn.pressed.connect(_on_next_pressed)
	btn_row.add_child(_next_btn)
	# Toast（解锁提示 / 闲置提示）
	_toast_label = Label.new()
	_toast_label.theme = UI_THEME
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast_label.position = Vector2(-320, -80)
	_toast_label.size = Vector2(640, 40)
	_toast_label.visible = false
	add_child(_toast_label)


func start_guide() -> void:
	_build_steps()
	_show_step(0)


func _build_steps() -> void:
	_steps.clear()
	var board := _board_rect().grow(28)
	_steps.append({"rect": board, "text_key": "onboarding_step_board"})
	_steps.append({"rect": board, "text_key": "onboarding_step_swap"})
	_steps.append({"rect": board, "text_key": "onboarding_step_special"})
	var progress := _progress_rect().grow(18)
	_steps.append({"rect": progress, "text_key": "onboarding_step_task"})


func _show_step(i: int) -> void:
	_step_index = i
	if i >= _steps.size():
		_finish_guide()
		return
	_guide_overlay.visible = true
	_spotlight.rect = _steps[i]["rect"]
	_spotlight.queue_redraw()
	_bubble_label.text = Localization.t(_steps[i]["text_key"])
	_next_btn.text = Localization.t("onboarding_start") if i == _steps.size() - 1 else Localization.t("onboarding_next")
	_skip_btn.text = Localization.t("onboarding_skip")


func _on_next_pressed() -> void:
	_show_step(_step_index + 1)


func _finish_guide() -> void:
	_guide_overlay.visible = false
	var file := FileAccess.open(SEEN_FILE, FileAccess.WRITE)
	if file != null:
		file.store_string("1")


func _has_seen() -> bool:
	return FileAccess.file_exists(SEEN_FILE)


func _board_rect() -> Rect2:
	var bv = get_node_or_null("../BoardView")
	if bv == null:
		return Rect2(330, 60, 560, 520)
	var size := Vector2(float(bv._cols * bv.cell_size), float(bv._rows * bv.cell_size))
	return Rect2(bv.global_position, size)


func _progress_rect() -> Rect2:
	var bar = get_node_or_null("../HUD/TaskProgress")
	var label = get_node_or_null("../HUD/TaskLabel")
	var rect := Rect2(24, 24, 300, 28)
	if bar != null:
		rect = bar.get_global_rect()
	if label != null:
		rect = rect.merge(label.get_global_rect())
	return rect


## 特殊方块首次合成：上下文解锁提示
func _on_special_formed(_pos: Vector2i, special_type: int) -> void:
	if _guide_overlay.visible or _unlocked.has(special_type):
		return
	_unlocked[special_type] = true
	var key := ""
	match special_type:
		CellData.SpecialType.BOMB:
			key = "toast_unlock_bomb"
		CellData.SpecialType.PROPELLER:
			key = "toast_unlock_propeller"
		CellData.SpecialType.ROW_BOMB:
			key = "toast_unlock_row"
		CellData.SpecialType.COL_BOMB:
			key = "toast_unlock_col"
	if key != "":
		_show_toast(Localization.t(key))


## 闲置智能提示：无操作 20s 后轮播小贴士
func _process(_delta: float) -> void:
	if _guide_overlay.visible or _toast_visible:
		return
	var now := Time.get_ticks_msec()
	if now >= _next_hint_at and not _idle_hints.is_empty():
		_show_toast(Localization.t(_idle_hints[_idle_index % _idle_hints.size()]))
		_idle_index += 1
		_next_hint_at = now + IDLE_HINT_MS


func _input(_event: InputEvent) -> void:
	# 任何输入都推迟闲置提示
	_next_hint_at = Time.get_ticks_msec() + IDLE_HINT_MS


func _show_toast(text: String) -> void:
	_toast_label.text = text
	_toast_label.visible = true
	_toast_label.modulate.a = 1.0
	_toast_visible = true
	if _toast_tween:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(2.4)
	_toast_tween.tween_property(_toast_label, "modulate:a", 0.0, 0.4)
	_toast_tween.tween_callback(func() -> void:
		_toast_label.visible = false
		_toast_visible = false)


func _on_locale_changed(_locale: String) -> void:
	_refresh_texts()


func _refresh_texts() -> void:
	# 中文时数字/符号与中文统一使用 CJK 字体（如“8×9”），避免与主题字体混排
	var font: Font = _cjk_font if Localization.locale == "zh" else null
	for node in [_bubble_label, _next_btn, _skip_btn]:
		if node == null:
			continue
		if font != null:
			node.add_theme_font_override("font", font)
		else:
			node.remove_theme_font_override("font")
	if _bubble_label != null and _guide_overlay.visible:
		_bubble_label.text = Localization.t(_steps[_step_index]["text_key"])
		_next_btn.text = Localization.t("onboarding_start") if _step_index == _steps.size() - 1 else Localization.t("onboarding_next")
		_skip_btn.text = Localization.t("onboarding_skip")
