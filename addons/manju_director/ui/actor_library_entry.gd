@tool
extends Button

## 素材库「演员」分区条目:显示演员名,可拖到舞台创建演员实例。
## 拖放数据为 Dictionary {"type": "actor_definition", "definition": ActorDefinition},
## 由舞台容器(stage_drop_target.gd)接收。

var definition: ActorDefinition


func _ready() -> void:
	text = definition.actor_name
	tooltip_text = "拖到舞台创建演员"
	custom_minimum_size = Vector2(0, 34)


## 开始拖拽:返回演员定义供舞台容器创建实例,并显示名称预览。
## set_drag_preview 仅在真实拖拽中(gui_is_dragging)调用,避免测试直接调用
## _get_drag_data 时触发 "gui_is_dragging" 断言并泄漏预览控件。
func _get_drag_data(_at_position: Vector2) -> Variant:
	if get_viewport().gui_is_dragging():
		var preview := Label.new()
		preview.text = definition.actor_name
		set_drag_preview(preview)
	return {"type": "actor_definition", "definition": definition}
