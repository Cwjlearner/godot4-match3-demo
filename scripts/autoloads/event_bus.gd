extends Node

## 全局事件总线：跨系统解耦通信（UI / 音效 / 控制器）。
## 逻辑层（BoardModel）不直接持有 UI 或音效引用，统一经由本总线广播。

## 任务进度变化（当前消除数, 目标数）
signal task_progress_changed(current: int, target: int)

## 达成任务目标，胜利（has_next = 是否还有下一关）
signal level_completed(has_next: bool)

## 请求进入下一关（末关自动回卷第一关；GameController 订阅并计算目标关卡）
signal next_level_requested

## 请求重新开始本关
signal restart_requested

## 游戏状态机状态变化（GameController.State 枚举值）
signal state_changed(state: int)

## 请求播放音效（SoundManager 订阅；sfx_id 如 "click"/"match"/"special"/"task"/"win"/"land"）
## pitch 用于同一音效的变化（连锁音高递增、落地按行变调等），默认 1.0
signal sfx_requested(sfx_id: StringName, pitch: float)

## 特殊方块触发时的全屏闪屏请求（HUD 订阅）
signal special_flash(pos: Vector2i)

## 语言切换（HUD 订阅，刷新全部文案）
signal locale_changed(locale: String)

## 天气模式切换（WeatherLayer 订阅；枚举：0 雪 / 1 雨 / 2 花 / 3 关闭）
signal weather_changed(weather_type: int)

## 任务方块消除时请求绿色粒子飞向 HUD 目标数字（from = 任务格棋盘坐标）
signal task_fly_requested(from: Vector2i)
## 单个飞向粒子的到达（HUD 订阅，闪烁目标数字）
signal task_fly_arrived

## 特殊方块合成成功（GameController 桥接模型信号；Onboarding 订阅做解锁提示）
signal special_formed(pos: Vector2i, special_type: int)
