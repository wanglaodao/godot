@tool
extends EditorPlugin

## 漫剧导演台编辑器插件入口。
## 注册独立主工作区,主界面为四区布局(素材库 / 舞台 / 属性设置 / 分镜时间轴),
## 场景见 ui/main_screen.tscn。按钮行为(新建分镜/保存/加载等)已接入,实现见 ui/main_screen.gd。

var main_screen_ui: Control

func _enter_tree() -> void:
	main_screen_ui = preload("res://addons/manju_director/ui/main_screen.tscn").instantiate()
	main_screen_ui.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_screen_ui.size_flags_vertical = Control.SIZE_EXPAND_FILL
	EditorInterface.get_editor_main_screen().add_child(main_screen_ui)
	main_screen_ui.visible = false  # 默认隐藏,由 _make_visible 控制

func _exit_tree() -> void:
	if main_screen_ui:
		main_screen_ui.queue_free()
		main_screen_ui = null

func _has_main_screen() -> bool:
	return true

func _make_visible(visible: bool) -> void:
	if main_screen_ui:
		main_screen_ui.visible = visible

func _get_plugin_name() -> String:
	return "漫剧导演台"
