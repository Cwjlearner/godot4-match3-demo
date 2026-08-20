class_name WeatherConfig
extends Resource

## 天气特效配置（数据驱动）：每种天气模式的粒子参数。
## 参数：amount 粒子数 / lifetime 寿命秒 / velocity 下落速度 Vector2 / spread 喷射角度 / gravity 重力 Vector2 / color 主色。
## 在 Godot 编辑器中可新建/编辑 .tres（如 resources/vfx/default_weather.tres），无需改代码。
## 模式索引与 WeatherLayer.WeatherType 对齐：SNOW=0 / RAIN=1 / FLOWER=2。

const SNOW := 0
const RAIN := 1
const FLOWER := 2

@export_group("雪")
@export var snow: Dictionary = {
	"amount": 80,
	"lifetime": 6.0,
	"velocity": Vector2(0, 60),
	"spread": 25.0,
	"gravity": Vector2(0, 25),
	"color": Color(0.95, 0.97, 1.0),
}

@export_group("雨")
@export var rain: Dictionary = {
	"amount": 120,
	"lifetime": 1.2,
	"velocity": Vector2(0, 480),
	"spread": 8.0,
	"gravity": Vector2(0, 260),
	"color": Color(0.65, 0.8, 1.0),
}

@export_group("花")
@export var flower: Dictionary = {
	"amount": 60,
	"lifetime": 5.5,
	"velocity": Vector2(15, 70),
	"spread": 30.0,
	"gravity": Vector2(0, 30),
	"color": Color(1.0, 0.72, 0.82),
}


## 取指定模式的参数字典；未知模式返回空字典（天气层按“关闭”处理）
func get_params(mode: int) -> Dictionary:
	match mode:
		SNOW:
			return snow
		RAIN:
			return rain
		FLOWER:
			return flower
	return {}
