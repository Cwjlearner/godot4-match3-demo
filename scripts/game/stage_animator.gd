class_name StageAnimator
extends RefCounted

## 动画编排（由 GameController 拆分）：
## - play_swap_flow：交换尝试（含回退音效）与交换动画
## - play_special_flow：特殊触发的统一“全量结算”流程（波次 -> 指引 -> 下落 -> 连锁）
## - play_chain_flow：普通交换后的连锁流程

var model: BoardModel
var board_view: Node
var resolver: ChainResolver
var get_generation: Callable


func _init(p_model: BoardModel, p_board_view: Node, p_resolver: ChainResolver, p_get_generation: Callable) -> void:
	model = p_model
	board_view = p_board_view
	resolver = p_resolver
	get_generation = p_get_generation


func _valid(gen: int) -> bool:
	return gen == get_generation.call()


## 交换流程：普通方块交换后必须产生匹配，否则回退；含特殊方块 force 直接成立
func play_swap_flow(a: Vector2i, b: Vector2i, force: bool) -> bool:
	if not model.try_swap(a, b, force):
		EventBus.sfx_requested.emit(&"swap_fail", 1.0)
		return false
	EventBus.sfx_requested.emit(&"swap", 1.0)
	await board_view.play_swap(a, b)
	return true


## 特殊触发统一“全量结算”流程（原 _click_special / 双特殊交换 / 组合技的公共模式）：
## 波次动画 -> 指引任务 -> 下落 -> 连锁循环；被重开打断时返回 false
func play_special_flow(record: BoardModel.ChainRecord, waves: Array, guided: Array, gen: int) -> bool:
	var ok := await resolver.play_waves(waves, gen)
	if not ok:
		return false
	ok = await resolver.play_guided_tasks(guided, record, gen)
	if not ok:
		return false
	ok = await resolver.play_fall(record)
	if not ok:
		return false
	return await resolver.resolve_chain(record, gen)


## 普通交换后的连锁流程（消除 -> 下落 -> 再匹配直至稳定）
func play_chain_flow(record: BoardModel.ChainRecord, gen: int) -> bool:
	return await resolver.resolve_chain(record, gen)
