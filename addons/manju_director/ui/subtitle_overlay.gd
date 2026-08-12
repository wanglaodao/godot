class_name SubtitleOverlay
extends PanelContainer

## 舞台底部字幕条( ):半透明黑底面板,底部居中显示
## 「角色名:文本」(旁白显示「旁白:文本」)。mouse_filter=IGNORE,
## 不阻塞舞台的绘制/选择输入。

const NARRATOR_NAME := "旁白"

var _subtitle_label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.0, 0.0, 0.0, 0.6)
	panel.corner_radius_top_left = 6
	panel.corner_radius_top_right = 6
	panel.corner_radius_bottom_left = 6
	panel.corner_radius_bottom_right = 6
	add_theme_stylebox_override("panel", panel)
	_subtitle_label = Label.new()
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.add_theme_font_size_override("font_size", 26)
	_subtitle_label.add_theme_color_override("font_color", Color.WHITE)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_bottom", 8)
	margin.add_child(_subtitle_label)
	add_child(margin)
	hide_subtitle()


## 显示字幕:speaker 为空显示「旁白:文本」,否则「角色名:文本」。
func show_subtitle(speaker: String, text: String) -> void:
	var prefix := NARRATOR_NAME if speaker.is_empty() else speaker
	_subtitle_label.text = "%s:%s" % [prefix, text]
	show()


func hide_subtitle() -> void:
	hide()
