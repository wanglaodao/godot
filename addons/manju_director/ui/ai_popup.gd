class_name AiPopup
extends Popup

## AI 剧本拆解弹窗( ):输入剧本 → 选择 AI 服务(本地演示 /
## 在线 AI)→ 生成候选分镜列表 → 用户确认后发出 apply_requested(shots)
## 交由主界面追加分镜(可撤销)。在线服务地址/模型名/密钥在本弹窗设置区
## 编辑并保存到 AiSettings(user://ai_settings.cfg,位于项目目录外,不进 Git)。
## 控件在 _ready 内自建(与 ExportPopup 同模式),tscn 只挂脚本节点。
## 断网/无密钥不影响手动功能:全部逻辑收在弹窗内,不改变既有按钮路径。

signal apply_requested(shots: Array[ShotData])

const PROVIDER_LOCAL := "local"
const PROVIDER_OPENAI := "openai"

var script_edit: TextEdit
var provider_option: OptionButton
var settings_box: VBoxContainer
var base_url_edit: LineEdit
var model_edit: LineEdit
var api_key_edit: LineEdit
var generate_button: Button
var cancel_button: Button
var apply_button: Button
var close_button: Button
var status_label: Label
var candidate_list: ItemList

## 本次打开的上下文(main_screen 注入:actor_names / actor_ids_by_name /
## animation_names / stage_size / shot_duration_limit)。
var _context: Dictionary = {}
## 最近一次生成成功后的候选分镜(应用按钮点击时原样发出)。
var _candidates: Array[ShotData] = []
## 当前生成服务(挂在自身下,随弹窗生命周期释放)。
var _service: AiService


func _ready() -> void:
	title = "AI 剧本拆解"
	var panel := StyleBoxFlat.new()
	panel.content_margin_left = 12
	panel.content_margin_top = 12
	panel.content_margin_right = 12
	panel.content_margin_bottom = 12
	add_theme_stylebox_override("panel", panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	# 铺满弹窗窗口,保证候选列表等可伸缩控件获得剩余高度(否则内容只按
	# 最小尺寸堆叠在窗口顶部,列表 0 高度不可见——GUI 冒烟实测发现)。
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(vbox)
	var hint := Label.new()
	hint.text = "输入剧本,AI 将按句子拆分为候选分镜"
	vbox.add_child(hint)
	script_edit = TextEdit.new()
	script_edit.custom_minimum_size = Vector2(0, 110)
	script_edit.placeholder_text = "输入剧本,例如:掌柜,住店。天色已晚。"
	vbox.add_child(script_edit)
	var provider_row := HBoxContainer.new()
	provider_row.add_theme_constant_override("separation", 8)
	vbox.add_child(provider_row)
	var provider_label := Label.new()
	provider_label.custom_minimum_size = Vector2(64, 0)
	provider_label.text = "AI 服务"
	provider_row.add_child(provider_label)
	provider_option = OptionButton.new()
	provider_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	provider_option.add_item("本地演示")
	provider_option.add_item("在线 AI")
	provider_row.add_child(provider_option)
	settings_box = VBoxContainer.new()
	settings_box.add_theme_constant_override("separation", 4)
	vbox.add_child(settings_box)
	base_url_edit = _make_edit_row(settings_box, "服务地址")
	model_edit = _make_edit_row(settings_box, "模型名")
	api_key_edit = _make_edit_row(settings_box, "API 密钥", true)
	var save_settings_button := Button.new()
	save_settings_button.text = "保存设置"
	save_settings_button.pressed.connect(_on_save_settings_pressed)
	settings_box.add_child(save_settings_button)
	candidate_list = ItemList.new()
	candidate_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(candidate_list)
	var status_panel := PanelContainer.new()
	vbox.add_child(status_panel)
	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_color_override("font_color", Color(0.9, 0.72, 0.2))
	status_panel.add_child(status_label)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 8)
	vbox.add_child(buttons)
	generate_button = Button.new()
	generate_button.text = "生成建议"
	generate_button.pressed.connect(_on_generate_pressed)
	buttons.add_child(generate_button)
	cancel_button = Button.new()
	cancel_button.text = "取消请求"
	cancel_button.disabled = true
	cancel_button.pressed.connect(_on_cancel_pressed)
	buttons.add_child(cancel_button)
	apply_button = Button.new()
	apply_button.text = "应用建议"
	apply_button.disabled = true
	apply_button.pressed.connect(_on_apply_pressed)
	buttons.add_child(apply_button)
	close_button = Button.new()
	close_button.text = "关闭"
	close_button.pressed.connect(hide)
	buttons.add_child(close_button)
	close_requested.connect(hide)


func _make_edit_row(parent: Node, label_text: String, secret: bool = false) -> LineEdit:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var label := Label.new()
	label.custom_minimum_size = Vector2(64, 0)
	label.text = label_text
	row.add_child(label)
	var edit := LineEdit.new()
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if secret:
		edit.secret = true
	row.add_child(edit)
	return edit


## 打开弹窗前由主界面调用:注入 context、读取 AiSettings 填充设置输入框、
## 清空上次候选与状态,恢复生成/取消按钮初始态。
func prepare(context: Dictionary) -> void:
	## 关闭后再打开:取消上一次仍在进行的生成,避免旧回调回填候选或
	## 释放后的协程恢复(Final review fix:生成中关闭弹窗再重开)。
	if _service != null and is_instance_valid(_service):
		_service.cancel()
	_context = context
	_candidates = []
	candidate_list.clear()
	apply_button.disabled = true
	generate_button.disabled = false
	cancel_button.disabled = true
	status_label.text = ""
	var settings := AiSettings.new()
	settings.load()
	base_url_edit.text = settings.base_url
	model_edit.text = settings.model
	api_key_edit.text = settings.api_key


## 「生成建议」:剧本空 → 提示;否则创建 AiService 挂在自身下,按所选
## 服务(本地演示 / 在线 AI)生成候选分镜。生成期间禁用生成按钮、启用
## 取消按钮;finished 回调按结果填充候选列表或显示中文错误。
func _on_generate_pressed() -> void:
	var script_text := script_edit.text.strip_edges()
	if script_text.is_empty():
		status_label.text = "请先输入剧本"
		return
	generate_button.disabled = true
	cancel_button.disabled = false
	apply_button.disabled = true
	candidate_list.clear()
	_candidates = []
	status_label.text = "正在生成建议…"
	if _service != null and is_instance_valid(_service):
		_service.queue_free()
	var service := AiService.new()
	add_child(service)
	_service = service
	var settings := AiSettings.new()
	settings.load()
	service.set_settings(settings)
	service.set_provider(PROVIDER_LOCAL if provider_option.selected == 0 else PROVIDER_OPENAI)
	service.finished.connect(func(result: Dictionary) -> void:
		if _service != service:
			return
		generate_button.disabled = false
		cancel_button.disabled = true
		if result.get("ok", false):
			_candidates = result.get("shots", [])
			_fill_candidates()
			apply_button.disabled = false
			status_label.text = "已生成 %d 个候选分镜,请确认后应用" % _candidates.size()
		else:
			apply_button.disabled = true
			status_label.text = str(result.get("error", "生成失败"))
	)
	service.generate(script_text, _context)


## 候选列表填充:每项「分镜名(时长 X 秒,共 N 条指令)」。
func _fill_candidates() -> void:
	candidate_list.clear()
	for shot in _candidates:
		candidate_list.add_item("%s(时长 %.1f 秒,共 %d 条指令)" % [
			shot.shot_name, shot.duration, shot.commands.size()])


## 「应用建议」:把当前候选分镜原样发出,交由主界面追加(可撤销)。
func _on_apply_pressed() -> void:
	if _candidates.is_empty():
		return
	apply_requested.emit(_candidates)
	apply_button.disabled = true
	status_label.text = "已应用,分镜已加入列表"


## 「取消请求」:取消当前生成(若进行中)并提示;非生成态同样给出提示。
func _on_cancel_pressed() -> void:
	if _service != null and is_instance_valid(_service):
		_service.cancel()
	status_label.text = "已取消请求"


## 「保存设置」:把设置区输入写回 AiSettings 落盘(user://,不进项目)。
func _on_save_settings_pressed() -> void:
	var settings := AiSettings.new()
	settings.load()
	settings.base_url = base_url_edit.text.strip_edges()
	settings.model = model_edit.text.strip_edges()
	settings.api_key = api_key_edit.text
	settings.save()
	status_label.text = "设置已保存"
