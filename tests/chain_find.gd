extends SceneTree

## 连锁死循环搜寻：大量随机游戏，若 resolve_chain 触发 100 轮保护即打印棋盘与移动。
## 运行：godot --headless --path . -s res://tests/chain_find.gd

var _fails: int = 0


func _initialize() -> void:
	var config: LevelConfig = load("res://resources/levels/level_01.tres")
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	for game in 60:
		var model := BoardModel.new()
		model.setup(config)
		for move in 30:
			var start: Vector2i = model.find_possible_move()
			if start == Vector2i(-1, -1):
				break
			var target := Vector2i(-1, -1)
			var dirs: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN]
			for dir in dirs:
				var cand: Vector2i = start + dir
				if not model.board.in_bounds(cand) or model.board.get_cell(cand).is_task():
					continue
				var probe := BoardModel.new()
				probe.config = model.config
				probe.board = model.board.clone()
				if probe.try_swap(start, cand):
					target = cand
					break
			if target == Vector2i(-1, -1):
				continue
			if not model.try_swap(start, target):
				continue
			var record := model.resolve_chain()
			if record.rounds > 100:
				push_error("CHAIN_FIND: 第 %d 局第 %d 步连锁超 100 轮！" % [game, move])
				print("BOARD_START")
				print(model.board_state_hash())
				print("BOARD_END")
				_fails += 1
				break
		if _fails > 0:
			break
	if _fails == 0:
		print("CHAIN FIND OK（60 局 × 30 步无死循环）")
		quit(0)
	else:
		quit(1)
