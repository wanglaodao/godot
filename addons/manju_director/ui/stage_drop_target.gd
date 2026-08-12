class_name StageDropTarget
extends SubViewportContainer

## 舞台容器:接收素材库「演员」条目的拖放,把 ActorDefinition 与容器内坐标
## 交给主界面创建演员实例。坐标换算(容器坐标 → 舞台坐标)在 main_screen.gd 完成。

signal actor_dropped(definition: ActorDefinition, at_position: Vector2)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	# SubViewportContainer.mouse_target 默认 false:引擎仅在启用时把该容器
	# 作为鼠标 target_control(拖放目标检测依赖它),否则拖到舞台的 drop 永不触发。
	set_mouse_target(true)


## 仅接受「演员」条目的拖放数据。
func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return data is Dictionary and (data as Dictionary).get("type") == "actor_definition"


func _drop_data(at_position: Vector2, data: Variant) -> void:
	if _can_drop_data(at_position, data):
		var dict := data as Dictionary
		actor_dropped.emit(dict.definition, at_position)
