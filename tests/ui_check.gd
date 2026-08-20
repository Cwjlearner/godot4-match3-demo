extends SceneTree

## 无头 UI 冒烟检查：加载主场景，等待若干帧后读取 HUD 任务标签，
## 验证开局目标数正确显示（运行：godot --headless --path . -s res://tests/ui_check.gd）

func _initialize() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	if scene == null:
		push_error("UI CHECK: 无法加载主场景")
		quit(1)
		return
	var main := scene.instantiate()
	root.add_child(main)
	_check.call_deferred()


func _check() -> void:
	await process_frame
	await process_frame
	var label: Label = root.get_node_or_null("Main/HUD/TaskLabel")
	if label == null:
		push_error("UI CHECK: 找不到任务标签")
		quit(1)
		return
	print("UI_LABEL=", label.text)
	if not label.text.contains("33"):
		push_error("UI CHECK: 开局任务目标显示错误：" + label.text)
		quit(1)
		return
	# 进度条颜色：0% 灰 -> 100% 蓝
	var hud = root.get_node("Main/HUD")
	hud._set_progress_display(0.0)
	var style = hud._progress_fill_style
	if style == null:
		push_error("UI CHECK: 进度条填充样式未初始化")
		quit(1)
		return
	if not _color_near(style.bg_color, Color(0.5, 0.52, 0.58)):
		push_error("UI CHECK: 0% 进度颜色应为灰：" + str(style.bg_color))
		quit(1)
		return
	hud._set_progress_display(33.0)
	if not _color_near(style.bg_color, Color(0.25, 0.55, 1.0)):
		push_error("UI CHECK: 100% 进度颜色应为蓝：" + str(style.bg_color))
		quit(1)
		return
	print("UI CHECK OK")
	quit(0)


func _color_near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.01 and absf(a.g - b.g) < 0.01 and absf(a.b - b.b) < 0.01
