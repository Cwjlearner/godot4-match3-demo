extends Node

## 本地化：UI 文案全部数据驱动（zh/en 字典），切换 locale 时通过 EventBus.locale_changed 通知刷新。
## 新文案直接往 TEXTS 两个表里加键即可，代码里用 Localization.t("key") 取。

const TEXTS: Dictionary = {
	"zh": {
		"app_settings": "设置",
		"app_tutorial": "玩法教程",
		"onboarding_replay": "新手引导",
		"app_lang": "语言：中文",
		"app_exit": "退出游戏",
		"app_close": "关闭",
		"task_label": "剩余: %d",
		"restart": "重新开始",
		"win_title": "任务完成！",
		"play_again": "再来一局",
		"next_level": "下一关",
		"restart_game": "重新游戏",
		"tutorial_title": "玩法教程",
		"tutorial_intro": "单击选中、双击触发；与相邻方块交换也可触发（先交换后生效）；螺旋桨 × 行列炸弹有组合技。",
		"tutorial_normal": "普通方块：4 色宝石，三连及以上消除。",
		"tutorial_task": "目标方块：固定障碍，消除目标数即可获胜。",
		"tutorial_bomb": "大炸弹：双击/交换触发，消除 5×5 区域。",
		"tutorial_propeller": "螺旋桨：消除周围 4 格 + 随机消 1 个最表面目标方块。",
		"tutorial_row": "横排炸弹：消除整行。",
		"tutorial_col": "竖列炸弹：消除整列。",
		"tutorial_special_note": "特殊方块无颜色、不参与普通消除；被其他特殊方块 AOE 波及会连锁引爆。",
		"tutorial_controls": "操作：单击选中 · 双击触发 · 拖拽交换 · R 重开 · 1~6 切换关卡 · F1/F2/F3 天气。",
		"weather_label": "天气",
		"weather_btn": "天气：%s",
		"weather_off": "关闭",
		"weather_snow": "雪",
		"weather_rain": "雨",
		"weather_flower": "花",
		"onboarding_skip": "跳过",
		"onboarding_next": "下一步",
		"onboarding_start": "开始",
		"onboarding_step_board": "欢迎！这是 8×9 的消消乐棋盘，目标是消除任务方块、达成右上角的剩余目标。",
		"onboarding_step_swap": "交换：点击相邻两格或拖动方块交换，三连及以上即可消除。",
		"onboarding_step_special": "特殊方块：双击或与相邻方块交换即可触发（大炸弹 / 螺旋桨 / 行列炸弹）。",
		"onboarding_step_task": "目标进度：消除任务方块后，绿色宝石会飞向剩余数；归零即获胜。",
		"toast_unlock_bomb": "解锁大炸弹：双击触发，消除 5×5！",
		"toast_unlock_propeller": "解锁螺旋桨：清除周围 4 格 + 1 个目标！",
		"toast_unlock_row": "解锁横排炸弹：清除整行！",
		"toast_unlock_col": "解锁竖列炸弹：清除整列！",
		"hint_idle_1": "试试双击特殊方块，或拖动相邻方块交换。",
		"hint_idle_2": "消除任务方块会飞向剩余数，达成目标即可获胜。",
		"hint_idle_3": "R 重新开始 · 1~6 切换关卡 · F1/F2/F3 切换天气。",
	},
	"en": {
		"app_settings": "Settings",
		"app_tutorial": "Tutorial",
		"onboarding_replay": "Guided Tour",
		"app_lang": "Language: English",
		"app_exit": "Exit Game",
		"app_close": "Close",
		"task_label": "Remaining: %d",
		"restart": "Restart",
		"win_title": "Level Complete!",
		"play_again": "Play Again",
		"next_level": "Next Level",
		"restart_game": "Restart Game",
		"tutorial_title": "Tutorial",
		"tutorial_intro": "Click to select, double-click to trigger; swapping with a neighbor also triggers (effect after swap); Propeller × Row/Column Bomb has a combo.",
		"tutorial_normal": "Normal tiles: 4 colored gems, match 3+ to clear.",
		"tutorial_task": "Target tiles: fixed obstacles; clear the goal count to win.",
		"tutorial_bomb": "Big Bomb: trigger by double-click/swap, clears a 5×5 area.",
		"tutorial_propeller": "Propeller: clears 4 surrounding tiles + 1 surface target tile at random.",
		"tutorial_row": "Row Bomb: clears a whole row.",
		"tutorial_col": "Column Bomb: clears a whole column.",
		"tutorial_special_note": "Special tiles have no color and never match; they chain-explode when hit by another special's AOE.",
		"tutorial_controls": "Controls: click select · double-click trigger · drag swap · R restart · 1~6 switch level · F1/F2/F3 weather.",
		"weather_label": "Weather",
		"weather_btn": "Weather: %s",
		"weather_off": "Off",
		"weather_snow": "Snow",
		"weather_rain": "Rain",
		"weather_flower": "Flowers",
		"onboarding_skip": "Skip",
		"onboarding_next": "Next",
		"onboarding_start": "Start",
		"onboarding_step_board": "Welcome! This is the 8×9 match-3 board. Clear target tiles to reach the remaining goal in the top-left.",
		"onboarding_step_swap": "Swap: click two adjacent tiles or drag to swap; match 3+ to clear.",
		"onboarding_step_special": "Special tiles: double-click or swap with a neighbor to trigger (Bomb / Propeller / Row / Column).",
		"onboarding_step_task": "Goal progress: cleared target tiles fly as green gems to the remaining counter; hit zero to win.",
		"toast_unlock_bomb": "Big Bomb unlocked: double-click to clear 5×5!",
		"toast_unlock_propeller": "Propeller unlocked: clears 4 neighbors + 1 target!",
		"toast_unlock_row": "Row Bomb unlocked: clears a whole row!",
		"toast_unlock_col": "Column Bomb unlocked: clears a whole column!",
		"hint_idle_1": "Try double-clicking a special tile, or drag to swap.",
		"hint_idle_2": "Cleared target tiles fly to the remaining counter; hit zero to win.",
		"hint_idle_3": "R restart · 1~6 switch level · F1/F2/F3 weather.",
	},
}

var locale: String = "zh":
	set(value):
		if value == locale:
			return
		locale = value
		EventBus.locale_changed.emit(locale)


## 取当前语言文案；支持 % 格式化参数
func t(key: String, args: Array = []) -> String:
	var table: Dictionary = TEXTS.get(locale, TEXTS["zh"])
	var text: String = table.get(key, key)
	if args.is_empty():
		return text
	return text % args
