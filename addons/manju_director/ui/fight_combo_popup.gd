class_name FightComboPopup
extends Popup

## 打斗组合模板弹窗( ):选择攻击方/受击方演员与开始时间,
## 「确定」后发出 combo_confirmed(attacker_id, victim_id, start_time),
## 由主界面在一个撤销动作内生成攻击/受击/音效/镜头震动 4 条指令。
## 控件在 _ready 内自建,主界面只负责 populate_actors + 显示。

signal combo_confirmed(attacker_id: String, victim_id: String, start_time: float)

const OPTION_NONE := "请选择"

var attacker_option: OptionButton
var victim_option: OptionButton
var start_spin: SpinBox


func _ready() -> void:
	title = "添加打斗组合"
	var panel := StyleBoxFlat.new()
	panel.content_margin_left = 12
	panel.content_margin_top = 12
	panel.content_margin_right = 12
	panel.content_margin_bottom = 12
	add_theme_stylebox_override("panel", panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	add_child(vbox)
	var hint := Label.new()
	hint.text = "选择攻击方、受击方与开始时间"
	vbox.add_child(hint)
	attacker_option = _make_actor_row(vbox, "攻击方")
	victim_option = _make_actor_row(vbox, "受击方")
	start_spin = _make_start_row(vbox)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 8)
	vbox.add_child(buttons)
	var confirm_button := Button.new()
	confirm_button.text = "确定"
	confirm_button.pressed.connect(_on_confirm_pressed)
	buttons.add_child(confirm_button)
	var cancel_button := Button.new()
	cancel_button.text = "取消"
	cancel_button.pressed.connect(hide)
	buttons.add_child(cancel_button)


func _make_actor_row(parent: Node, label_text: String) -> OptionButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var label := Label.new()
	label.custom_minimum_size = Vector2(64, 0)
	label.text = label_text
	row.add_child(label)
	var option := OptionButton.new()
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(option)
	return option


func _make_start_row(parent: Node) -> SpinBox:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var label := Label.new()
	label.custom_minimum_size = Vector2(64, 0)
	label.text = "开始时间"
	row.add_child(label)
	var spin := SpinBox.new()
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spin.max_value = 100000.0
	spin.min_value = 0.0
	spin.step = 0.1
	row.add_child(spin)
	return spin


## 用当前分镜演员填充攻击方/受击方下拉(选项 id 映射 actor_id;
## 空列表保留「请选择」占位,确定时由主界面拒绝)。
func populate_actors(actors: Array) -> void:
	attacker_option.clear()
	victim_option.clear()
	attacker_option.add_item(OPTION_NONE)
	attacker_option.set_item_metadata(0, "")
	victim_option.add_item(OPTION_NONE)
	victim_option.set_item_metadata(0, "")
	for actor in actors:
		var label := _actor_label(actor)
		attacker_option.add_item(label)
		attacker_option.set_item_metadata(attacker_option.item_count - 1, actor.actor_id)
		victim_option.add_item(label)
		victim_option.set_item_metadata(victim_option.item_count - 1, actor.actor_id)


func _actor_label(actor: ActorInstanceData) -> String:
	if actor.definition != null and not actor.definition.actor_name.is_empty():
		return actor.definition.actor_name
	return actor.actor_id


func _on_confirm_pressed() -> void:
	combo_confirmed.emit(
		attacker_option.get_item_metadata(attacker_option.selected),
		victim_option.get_item_metadata(victim_option.selected),
		start_spin.value)
	hide()
