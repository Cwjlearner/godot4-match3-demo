extends SceneTree

## 关卡配置数据驱动校验：任务摆放合法（不越界/不重复/水平对称）、
## 目标数 = 任务数、开局无三消、无空格、有可行交换。
## 运行：godot --headless --path . -s res://tests/levels_check.gd
## 退出码 0 = 全部通过；非 0 = 失败数。

const LEVELS := [
	["res://resources/levels/level_01.tres", 33],  # 底部 4 行矩形
	["res://resources/levels/level_02.tres", 27],  # 底部 3 行矩形
	["res://resources/levels/level_03.tres", 41],  # 爱心
	["res://resources/levels/level_04.tres", 37],  # 菱形
	["res://resources/levels/level_05.tres", 26],  # 圆环
	["res://resources/levels/level_06.tres", 13],  # X 形
]

var _fails := 0


func _initialize() -> void:
	_check()


func _check() -> void:
	for entry in LEVELS:
		var path: String = entry[0]
		var expect_target: int = entry[1]
		var config := load(path) as LevelConfig
		if config == null:
			_fail("无法加载关卡: %s" % path)
			continue
		if config.task_positions.size() != expect_target:
			_fail("%s 任务数异常: %d != %d" % [path, config.task_positions.size(), expect_target])
		if config.task_target != expect_target:
			_fail("%s 目标数异常: %d != %d" % [path, config.task_target, expect_target])
		_validate_positions(path, config)
		var model := BoardModel.new()
		model.setup(config)
		_validate_board(path, model)
	if _fails == 0:
		print("LEVELS CHECK OK")
	else:
		push_error("LEVELS CHECK FAILED: %d 项失败" % _fails)
	quit(_fails)


## 任务摆放合法性与图案规律（全部关卡保持水平对称）
func _validate_positions(path: String, config: LevelConfig) -> void:
	var seen: Dictionary = {}
	for pos in config.task_positions:
		if pos.x < 0 or pos.x >= config.cols or pos.y < 0 or pos.y >= config.rows:
			_fail("%s 任务越界: %s" % [path, str(pos)])
		if seen.has(pos):
			_fail("%s 任务重复: %s" % [path, str(pos)])
		seen[pos] = true
		var mirror := Vector2i(config.cols - 1 - pos.x, pos.y)
		if not config.task_positions.has(mirror):
			_fail("%s 任务不对称: %s 的镜像 %s 缺失" % [path, str(pos), str(mirror)])


## 开局棋盘合法性：无三消、无空格、有可行交换
func _validate_board(path: String, model: BoardModel) -> void:
	var groups := MatchDetector.new().find_matches(model.board)
	if not groups.is_empty():
		_fail("%s 开局存在三消（%d 组）" % [path, groups.size()])
	for y in model.board.rows:
		for x in model.board.cols:
			if model.board.get_cell(Vector2i(x, y)).is_empty():
				_fail("%s 开局存在空格 (%d,%d)" % [path, x, y])
	if model.find_possible_move() == Vector2i(-1, -1):
		_fail("%s 开局无可交换" % path)


func _fail(reason: String) -> void:
	_fails += 1
	push_error("FAIL: " + reason)
