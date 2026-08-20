extends SceneTree

## 本地化冒烟检查：加载主场景，切换英文后断言关键文案生效，再切回中文。
## 运行：godot --headless --path . -s res://tests/locale_check.gd

func _initialize() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	if scene == null:
		push_error("LOCALE CHECK: 无法加载主场景")
		quit(1)
		return
	var main := scene.instantiate()
	root.add_child(main)
	_check.call_deferred()


func _check() -> void:
	await process_frame
	await process_frame
	var hud = root.get_node("Main/HUD")
	var loc = root.get_node("Localization")
	loc.locale = "en"
	await process_frame
	await process_frame
	var task_label = hud.get_node("TaskLabel")
	var settings_btn = hud.get_node("SettingsButton")
	print("TASK_LABEL=", task_label.text)
	print("SETTINGS_BTN=", settings_btn.text)
	if not task_label.text.contains("Remaining:") or not settings_btn.text.contains("Settings"):
		push_error("LOCALE CHECK: 英文文案未生效")
		quit(1)
		return
	loc.locale = "zh"
	await process_frame
	if not settings_btn.text.contains("设置"):
		push_error("LOCALE CHECK: 切回中文失败：" + settings_btn.text)
		quit(1)
		return
	print("LOCALE CHECK OK")
	quit(0)
