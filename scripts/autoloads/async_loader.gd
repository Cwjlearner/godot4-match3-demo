extends Node

## 异步资源加载器（AutoLoad）：
## 封装 ResourceLoader.load_threaded_request，后台线程预载资源，
## 主线程 _process 轮询完成状态，成功后写入缓存并广播信号。
##
## 使用方式：
##   AsyncLoader.request("res://resources/levels/level_02.tres", "LevelConfig")
##   # 切关时优先取缓存（已就绪零等待）：
##   var cfg: LevelConfig = AsyncLoader.get_cached(path)
##   if cfg == null:
##       cfg = load(path)  # 同步兜底，未就绪不阻塞游戏
##   # 需要“必须等就绪”的场景可 await：
##   var res := await AsyncLoader.await_loaded(path)
##
## 设计约束：
## - 首载仍走同步 load（保持 start_game 时序确定，现有测试不受影响）；
## - 异步只用于“后台预载后续资源”，切关优先命中缓存；
## - 同一路径去重：已缓存 / 已请求都不会重复发起线程加载。

## 加载完成（path -> Resource）
signal load_completed(path: String, resource: Resource)
## 加载失败（path）
signal load_failed(path: String)

## 已加载完成的资源缓存：path -> Resource
var _cache: Dictionary = {}
## 正在后台加载的请求：path -> true
var _in_flight: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## 每帧轮询后台加载状态（仅 1-2 个 in-flight 项时开销可忽略）
func _process(_delta: float) -> void:
	_poll()


## 发起后台线程加载；已缓存/已请求直接返回 true，失败返回 false。
func request(path: String, type_hint: String = "") -> bool:
	if _cache.has(path):
		return true
	if _in_flight.has(path):
		return true
	var err := ResourceLoader.load_threaded_request(path, type_hint)
	if err != OK:
		push_warning("AsyncLoader: 线程加载请求失败 %s (err=%d)" % [path, err])
		return false
	_in_flight[path] = true
	return true


## 写入缓存（同步 load 成功后调用，覆盖时同步清理 in_flight 避免重复取）。
func cache(path: String, resource: Resource) -> void:
	_cache[path] = resource
	_in_flight.erase(path)


## 取已就绪缓存；未就绪返回 null（调用方自行决定回退同步 load）。
func get_cached(path: String) -> Resource:
	return _cache.get(path) as Resource


func is_loaded(path: String) -> bool:
	return _cache.has(path)


## 是否仍在后台加载
func is_in_flight(path: String) -> bool:
	return _in_flight.has(path)


## 等待指定路径加载完成（内部轮询帧），超时返回 null 不抛异常。
func await_loaded(path: String, timeout_msec: int = 5000) -> Resource:
	if _cache.has(path):
		return _cache[path]
	if not _in_flight.has(path):
		request(path)
	var deadline := Time.get_ticks_msec() + timeout_msec
	while not _cache.has(path) and Time.get_ticks_msec() < deadline:
		_poll()
		await get_tree().process_frame
	return _cache.get(path) as Resource


## 轮询一次所有 in-flight 请求：完成入缓存并广播，失败清理并广播。
func _poll() -> void:
	if _in_flight.is_empty():
		return
	for path in _in_flight.keys():
		var status := ResourceLoader.load_threaded_get_status(path)
		match status:
			3:  # THREAD_LOAD_LOADED
				_in_flight.erase(path)
				var res := ResourceLoader.load_threaded_get(path)
				_cache[path] = res
				load_completed.emit(path, res)
			2, 0:  # THREAD_LOAD_FAILED / THREAD_LOAD_INVALID_RESOURCE
				_in_flight.erase(path)
				load_failed.emit(path)


## 池状态快照（测试/调试用）
func get_stats() -> Dictionary:
	return {
		"cached": _cache.size(),
		"in_flight": _in_flight.size(),
	}
