extends SceneTree

## 胜利流程测试：has_next 判定、胜利按钮文案（下一关/重新游戏）、
## 下一关推进、末关回卷第一关。
## 运行：godot --headless --path . -s res://tests/win_flow_check.gd
## 退出码 0 = 全部通过；非 0 = 失败数。

const LEVEL_01 := "res://resources/levels/level_01.tres"
const LEVEL_02 := "res://resources/levels/level_02.tres"
const LEVEL_06 := "res://resources/levels/level_06.tres"

var _fails := 0


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	await process_frame
	var scene: PackedScene = load("res://scenes/main.tscn")
	if scene == null:
		_fail("无法加载主场景")
		quit(_fails)
		return
	var main := scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var controller: Node = root.get_node("Main/GameController")
	var hud: Node = root.get_node("Main/HUD")
	var bus: Node = root.get_node("EventBus")
	var l10n: Node = root.get_node("Localization")
	if controller == null or hud == null or bus == null or l10n == null:
		_fail("主场景或 AutoLoad 节点缺失")
		quit(_fails)
		return

	# 1) has_next / next_level_path 逻辑
	controller.level_path = LEVEL_01
	if not controller.has_next_level():
		_fail("level_01 应有下一关")
	if controller.next_level_path() != LEVEL_02:
		_fail("level_01 的下一关应为 level_02，实际 %s" % controller.next_level_path())
	controller.level_path = LEVEL_06
	if controller.has_next_level():
		_fail("level_06 是末关，不应有下一关")
	if controller.next_level_path() != LEVEL_01:
		_fail("末关 next_level_path 应回卷 level_01，实际 %s" % controller.next_level_path())

	# 2) 非末关胜利：按钮显示“下一关”，点击进入下一关
	controller.level_path = LEVEL_01
	controller.start_game()
	await process_frame
	bus.level_completed.emit(true)
	await process_frame
	if not hud.win_overlay.visible:
		_fail("胜利遮罩未显示")
	if hud.again_button.text != l10n.t("next_level"):
		_fail("非末关按钮文案应为 next_level，实际 %s" % hud.again_button.text)
	hud._on_again_pressed()
	if controller.level_path != LEVEL_02:
		_fail("点击下一关后应切到 level_02，实际 %s" % controller.level_path)

	# 3) 末关胜利：按钮显示“重新游戏”，点击回卷第一关
	controller.level_path = LEVEL_06
	controller.start_game()
	await process_frame
	bus.level_completed.emit(false)
	await process_frame
	if hud.again_button.text != l10n.t("restart_game"):
		_fail("末关按钮文案应为 restart_game，实际 %s" % hud.again_button.text)
	hud._on_again_pressed()
	if controller.level_path != LEVEL_01:
		_fail("末关点击后应回卷 level_01，实际 %s" % controller.level_path)

	main.queue_free()
	if _fails == 0:
		print("WIN FLOW CHECK OK")
	else:
		push_error("WIN FLOW CHECK FAILED: %d 项失败" % _fails)
	quit(_fails)


func _fail(reason: String) -> void:
	_fails += 1
	push_error("FAIL: " + reason)
