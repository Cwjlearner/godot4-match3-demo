class_name Hud
extends CanvasLayer

## HUD：任务进度（本地化文案）+ 设置面板（教程/语言切换/退出游戏）+ 胜利遮罩 + 闪屏。
## 所有静态文案通过 Localization.t() 数据驱动，切换语言时统一刷新。

const UI_THEME: Theme = preload("res://assets/ui/ui_secondary.tres")
## 设置面板按钮统一宽度（居中）
const SETTINGS_BTN_WIDTH := 280
## 含中文字形的系统字体（中文文案时数字/符号与中文同字体，避免与主题字体混排）
const CJK_FONT_NAMES: Array[String] = ["Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC", "SimHei"]

@onready var progress_bar: ProgressBar = %TaskProgress
@onready var task_label: Label = %TaskLabel
@onready var win_overlay: Control = %WinOverlay
@onready var win_label: Label = %WinLabel
@onready var flash: ColorRect = %Flash
@onready var settings_button: Button = %SettingsButton
@onready var restart_button: Button = %RestartButton
@onready var again_button: Button = %AgainButton
@onready var weather_layer: Node2D = %WeatherLayer
@onready var onboarding: Node = %Onboarding

var _progress_tween: Tween
var _flash_tween: Tween
var _task_label_tween: Tween
var _cjk_font: SystemFont
var _progress_fill_style: StyleBoxFlat

var _settings_panel: Control
var _tutorial_panel: Control
var _settings_title: Label
var _tutorial_btn: Button
var _onboarding_btn: Button
var _weather_btn: Button
var _current_weather: int = 0
## 当前关是否还有下一关（决定胜利按钮“下一关 / 重新游戏”）
var _has_next_level: bool = false
var _lang_btn: Button
var _exit_btn: Button
var _settings_close: Button
var _tutorial_title: Label
var _tutorial_intro: Label
var _tutorial_special_note: Label
var _tutorial_controls: Label
var _tutorial_close: Button
var _tutorial_rows: Array[Label] = []


func _ready() -> void:
	progress_bar.theme = UI_THEME
	# 进度条填充色随进度渐变（灰 -> 白 -> 蓝）：复制主题样式只改底色，不污染共享主题
	var theme_fill := progress_bar.get_theme_stylebox("fill")
	if theme_fill is StyleBoxFlat:
		_progress_fill_style = (theme_fill as StyleBoxFlat).duplicate() as StyleBoxFlat
	else:
		_progress_fill_style = StyleBoxFlat.new()
		_progress_fill_style.set_corner_radius_all(4)
	progress_bar.add_theme_stylebox_override("fill", _progress_fill_style)
	task_label.theme = UI_THEME
	restart_button.theme = UI_THEME
	again_button.theme = UI_THEME
	settings_button.theme = UI_THEME
	win_overlay.theme = UI_THEME
	task_label.add_theme_font_size_override("font_size", 20)
	# 任务文本显式左对齐 + 顶部对齐，避免 CJK 行高把文字挤到右下
	task_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	task_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	# 主题字体（fffforwad）缺中文字形：数字走主题字体、中文走系统回退会导致基线偏移。
	# 整行统一用含中文的系统字体渲染，保证对齐。
	_cjk_font = SystemFont.new()
	_cjk_font.font_names = PackedStringArray(CJK_FONT_NAMES)
	task_label.add_theme_font_override("font", _cjk_font)

	EventBus.task_progress_changed.connect(_on_task_progress_changed)
	EventBus.level_completed.connect(_on_level_completed)
	EventBus.special_flash.connect(_on_special_flash)
	EventBus.task_fly_arrived.connect(_on_task_fly_arrived)
	EventBus.locale_changed.connect(_on_locale_changed)
	restart_button.pressed.connect(_on_restart_pressed)
	again_button.pressed.connect(_on_again_pressed)
	settings_button.pressed.connect(_on_settings_pressed)

	_build_settings_panel()
	_build_tutorial_panel()
	if is_instance_valid(weather_layer):
		_current_weather = int(weather_layer.weather_type)
	_refresh_texts()


## 设置面板：教程 / 语言切换 / 退出游戏 / 关闭
func _build_settings_panel() -> void:
	_settings_panel = _make_overlay()
	add_child(_settings_panel)
	var center: CenterContainer = _settings_panel.get_node("Center")
	var box := _make_window_box()
	box.custom_minimum_size = Vector2(360, 0)
	center.add_child(box)
	_settings_title = _make_label("", 28)
	box.add_child(_settings_title)
	_tutorial_btn = _make_centered_button("", _on_tutorial_pressed)
	box.add_child(_tutorial_btn)
	# 重看新手引导（首次引导被标记跳过后的手动入口）
	_onboarding_btn = _make_centered_button("", _on_onboarding_pressed)
	box.add_child(_onboarding_btn)
	# 天气按钮：循环切换 雪/雨/花/关闭，按钮居中对齐
	_weather_btn = _make_centered_button("", _on_weather_pressed)
	box.add_child(_weather_btn)
	_lang_btn = _make_centered_button("", _on_lang_pressed)
	box.add_child(_lang_btn)
	_exit_btn = _make_centered_button("", _on_exit_pressed)
	box.add_child(_exit_btn)
	_settings_close = _make_centered_button("", _on_settings_close_pressed)
	box.add_child(_settings_close)


## 教程面板：普通/目标/四种特殊方块预览 + 说明
func _build_tutorial_panel() -> void:
	_tutorial_panel = _make_overlay()
	add_child(_tutorial_panel)
	var center: CenterContainer = _tutorial_panel.get_node("Center")
	var box := _make_window_box()
	box.custom_minimum_size = Vector2(580, 0)
	center.add_child(box)
	_tutorial_title = _make_label("", 28)
	box.add_child(_tutorial_title)
	_tutorial_intro = _make_label("", 14)
	box.add_child(_tutorial_intro)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(580, 400)
	box.add_child(scroll)
	var rows_box := VBoxContainer.new()
	rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows_box)
	rows_box.add_child(_make_preview_row(CellData.CellType.NORMAL, CellData.SpecialType.NONE))
	rows_box.add_child(_make_preview_row(CellData.CellType.TASK, CellData.SpecialType.NONE))
	rows_box.add_child(_make_preview_row(CellData.CellType.NORMAL, CellData.SpecialType.BOMB))
	rows_box.add_child(_make_preview_row(CellData.CellType.NORMAL, CellData.SpecialType.PROPELLER))
	rows_box.add_child(_make_preview_row(CellData.CellType.NORMAL, CellData.SpecialType.ROW_BOMB))
	rows_box.add_child(_make_preview_row(CellData.CellType.NORMAL, CellData.SpecialType.COL_BOMB))
	_tutorial_special_note = _make_label("", 13)
	box.add_child(_tutorial_special_note)
	_tutorial_controls = _make_label("", 13)
	box.add_child(_tutorial_controls)
	_tutorial_close = _make_button("", _on_tutorial_close_pressed)
	box.add_child(_tutorial_close)


func _make_overlay() -> Control:
	var overlay := Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.6)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(dim)
	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	return overlay


func _make_window_box() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	return box


func _make_button(text: String, callback: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.theme = UI_THEME
	btn.pressed.connect(callback)
	return btn


## 居中对齐按钮（设置面板内按钮统一居中）
func _make_centered_button(text: String, callback: Callable) -> Button:
	var btn := _make_button(text, callback)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.custom_minimum_size = Vector2(SETTINGS_BTN_WIDTH, 0)
	return btn


func _make_label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if font_size > 0:
		label.add_theme_font_size_override("font_size", font_size)
	return label


## 教程行：左侧方块预览（复用 CellView 动画；普通方块一行展示全部 4 色），右侧说明文字
func _make_preview_row(cell_type: CellData.CellType, special: CellData.SpecialType) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var holder := Control.new()
	var all_colors := cell_type == CellData.CellType.NORMAL and special == CellData.SpecialType.NONE
	holder.custom_minimum_size = Vector2(256 if all_colors else 64, 64)
	if all_colors:
		for color_id in TILE_COLOR_COUNT:
			# CellView 是 Node2D，容器不会自动布局，需手动按列排开
			var preview := _make_preview(cell_type, special, color_id)
			preview.position = Vector2(color_id * 64, 0)
			holder.add_child(preview)
	else:
		holder.add_child(_make_preview(cell_type, special, 0))
	row.add_child(holder)
	var label := _make_label("", 15)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	_tutorial_rows.append(label)
	return row


const TILE_COLOR_COUNT := 4


func _make_preview(cell_type: CellData.CellType, special: CellData.SpecialType, color_id: int) -> CellView:
	var preview := CellView.new()
	preview.cell_size = 64
	preview.position = Vector2.ZERO
	var cell := CellData.new()
	if cell_type == CellData.CellType.TASK:
		cell.make_task()
	elif special != CellData.SpecialType.NONE:
		cell.make_normal(0)
		cell.special = special
		cell.color_id = -1
	else:
		cell.make_normal(color_id)
	preview.refresh(cell, false)
	return preview


## 统一刷新全部本地化文案
func _refresh_texts() -> void:
	# 中文时数字/符号与中文统一使用 CJK 字体；英文保持主题字体（fffforwad）
	_apply_cjk_fonts(Localization.locale == "zh")
	settings_button.text = Localization.t("app_settings")
	restart_button.text = Localization.t("restart")
	again_button.text = Localization.t("next_level" if _has_next_level else "restart_game")
	win_label.text = Localization.t("win_title")
	_settings_title.text = Localization.t("app_settings")
	_tutorial_btn.text = Localization.t("app_tutorial")
	_onboarding_btn.text = Localization.t("onboarding_replay")
	_weather_btn.text = Localization.t("weather_btn", [_weather_name(_current_weather)])
	_lang_btn.text = Localization.t("app_lang")
	_exit_btn.text = Localization.t("app_exit")
	_settings_close.text = Localization.t("app_close")
	_tutorial_title.text = Localization.t("tutorial_title")
	_tutorial_intro.text = Localization.t("tutorial_intro")
	_tutorial_special_note.text = Localization.t("tutorial_special_note")
	_tutorial_controls.text = Localization.t("tutorial_controls")
	_tutorial_close.text = Localization.t("app_close")
	var keys: Array[String] = [
		"tutorial_normal", "tutorial_task", "tutorial_bomb",
		"tutorial_propeller", "tutorial_row", "tutorial_col",
	]
	for i in _tutorial_rows.size():
		_tutorial_rows[i].text = Localization.t(keys[i])
	# 任务标签按当前进度即时刷新
	_on_task_progress_changed(int(progress_bar.value), int(progress_bar.max_value))


## 中文时给全部主题字体按钮加 CJK 字体覆盖，避免“中文回退、数字/符号走主题字体”的混排
func _apply_cjk_fonts(enabled: bool) -> void:
	var font: Font = _cjk_font if enabled else null
	var buttons: Array[Button] = [
		settings_button, restart_button, again_button,
		_tutorial_btn, _onboarding_btn, _weather_btn,
		_lang_btn, _exit_btn, _settings_close, _tutorial_close,
	]
	for btn in buttons:
		if btn == null:
			continue
		if font != null:
			btn.add_theme_font_override("font", font)
		else:
			btn.remove_theme_font_override("font")


func _on_task_progress_changed(current: int, target: int) -> void:
	progress_bar.max_value = maxf(target, 1.0)
	if _progress_tween:
		_progress_tween.kill()
	_progress_tween = create_tween()
	_progress_tween.tween_method(_set_progress_display, progress_bar.value, float(current), 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _set_progress_display(value: float) -> void:
	progress_bar.value = value
	# 目标数字显示“剩余数”：N = target - cleared
	var remaining := maxi(0, int(round(progress_bar.max_value)) - int(round(value)))
	task_label.text = Localization.t("task_label", [remaining])
	_update_progress_color(value / maxf(progress_bar.max_value, 1.0))


## 进度条填充色随进度渐变：灰 -> 白 -> 蓝（三段线性插值）
func _update_progress_color(ratio: float) -> void:
	if _progress_fill_style == null:
		return
	var gray := Color(0.5, 0.52, 0.58)
	var white := Color.WHITE
	var blue := Color(0.25, 0.55, 1.0)
	var color: Color
	if ratio < 0.5:
		color = gray.lerp(white, ratio * 2.0)
	else:
		color = white.lerp(blue, (ratio - 0.5) * 2.0)
	_progress_fill_style.bg_color = color


## 绿色粒子到达 HUD 时目标数字闪烁一次（1.0 → 1.3 → 1.0）
func _on_task_fly_arrived() -> void:
	if _task_label_tween:
		_task_label_tween.kill()
	task_label.pivot_offset = task_label.size * 0.5
	task_label.scale = Vector2.ONE
	_task_label_tween = create_tween()
	_task_label_tween.tween_property(task_label, "scale", Vector2(1.3, 1.3), 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_task_label_tween.tween_property(task_label, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _on_special_flash(pos: Vector2i) -> void:
	if _flash_tween:
		_flash_tween.kill()
	flash.modulate.a = 0.65
	_flash_tween = create_tween()
	_flash_tween.tween_property(flash, "modulate:a", 0.0, 0.35)


func _on_level_completed(has_next: bool) -> void:
	_has_next_level = has_next
	again_button.text = Localization.t("next_level" if has_next else "restart_game")
	win_overlay.visible = true


## 胜利弹窗按钮：非末关进下一关，末关由 GameController 回卷第一关
func _on_again_pressed() -> void:
	win_overlay.visible = false
	EventBus.next_level_requested.emit()


func _on_restart_pressed() -> void:
	win_overlay.visible = false
	EventBus.restart_requested.emit()


func _on_settings_pressed() -> void:
	_settings_panel.visible = not _settings_panel.visible
	# 打开设置时暂停天气特效，关闭后恢复
	if is_instance_valid(weather_layer):
		weather_layer.set_paused(_settings_panel.visible)


func _on_settings_close_pressed() -> void:
	_settings_panel.visible = false
	if is_instance_valid(weather_layer):
		weather_layer.set_paused(false)


func _on_tutorial_pressed() -> void:
	_tutorial_panel.visible = true


## 重看新手引导：关闭设置面板并从头播放分步引导
func _on_onboarding_pressed() -> void:
	_settings_panel.visible = false
	if is_instance_valid(weather_layer):
		weather_layer.set_paused(false)
	if is_instance_valid(onboarding):
		onboarding.start_guide()


func _on_tutorial_close_pressed() -> void:
	_tutorial_panel.visible = false


func _on_lang_pressed() -> void:
	Localization.locale = "en" if Localization.locale == "zh" else "zh"


## 天气按钮：点击循环切换 雪 -> 雨 -> 花 -> 关闭
func _on_weather_pressed() -> void:
	_current_weather = (_current_weather + 1) % 4
	EventBus.weather_changed.emit(_current_weather)
	_refresh_texts()


func _weather_name(idx: int) -> String:
	match idx:
		0:
			return Localization.t("weather_snow")
		1:
			return Localization.t("weather_rain")
		2:
			return Localization.t("weather_flower")
	return Localization.t("weather_off")


func _on_exit_pressed() -> void:
	get_tree().quit()


func _on_locale_changed(_locale: String) -> void:
	_refresh_texts()
