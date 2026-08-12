class_name ExportPopup
extends Popup

## 导出设置弹窗( ):选择画布预设(16:9 / 9:16)、帧率(24/25/30)、
## 输出目录,点击「开始导出」后发出 export_started(settings) 交由主界面
## 启动异步渲染进程;进度条与状态标签由主界面轮询驱动;完成时主界面
## 回调 _on_export_finished 经 export_finished(result) 信号更新本弹窗。
## 控件在 _ready 内自建(与 FightComboPopup 同模式),tscn 只挂脚本节点。

signal export_started(settings: Dictionary)
signal export_finished(result: Dictionary)
signal cancel_requested

const PRESET_IDS := ["16_9", "9_16"]
const FPS_VALUES := [24, 25, 30]
const DEFAULT_OUT_DIR := "user://exports/"
## 9:16 预设提示:经临时项目副本(视口 1080×1920)渲染真实竖屏输出。
const VERTICAL_NOTICE := "9:16 竖屏 1080×1920 输出"

var preset_option: OptionButton
var fps_option: OptionButton
var out_dir_edit: LineEdit
var start_button: Button
var cancel_button: Button
var progress_bar: ProgressBar
var status_label: Label
var open_folder_button: Button


func _ready() -> void:
	title = "导出视频"
	var panel := StyleBoxFlat.new()
	panel.content_margin_left = 12
	panel.content_margin_top = 12
	panel.content_margin_right = 12
	panel.content_margin_bottom = 12
	add_theme_stylebox_override("panel", panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	add_child(vbox)
	var preset_row := _make_row(vbox, "画布")
	preset_option = preset_row.get_child(1) as OptionButton
	preset_option.add_item("16:9(1920×1080)")
	preset_option.add_item("9:16(1080×1920 竖屏)")
	preset_option.item_selected.connect(_on_preset_selected)
	var fps_row := _make_row(vbox, "帧率")
	fps_option = fps_row.get_child(1) as OptionButton
	for fps in FPS_VALUES:
		fps_option.add_item("%d fps" % fps)
	fps_option.selected = 2
	var out_row := _make_row(vbox, "输出目录")
	out_dir_edit = out_row.get_child(1) as LineEdit
	out_dir_edit.text = DEFAULT_OUT_DIR
	var status_panel := PanelContainer.new()
	vbox.add_child(status_panel)
	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_color_override("font_color", Color(0.9, 0.72, 0.2))
	status_panel.add_child(status_label)
	progress_bar = ProgressBar.new()
	progress_bar.max_value = 1.0
	vbox.add_child(progress_bar)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 8)
	vbox.add_child(buttons)
	start_button = Button.new()
	start_button.text = "开始导出"
	start_button.pressed.connect(_on_start_pressed)
	buttons.add_child(start_button)
	cancel_button = Button.new()
	cancel_button.text = "取消"
	cancel_button.pressed.connect(_on_cancel_pressed)
	buttons.add_child(cancel_button)
	open_folder_button = Button.new()
	open_folder_button.text = "打开文件夹"
	open_folder_button.visible = false
	open_folder_button.pressed.connect(_on_open_folder_pressed)
	buttons.add_child(open_folder_button)
	close_requested.connect(_on_cancel_pressed)


## 打开弹窗前由主界面调用:设置 ffmpeg 检测结果提示(仅告知,不禁用控件,
## PNG 序列 + WAV 始终可用)。
func prepare(ffmpeg_available: bool) -> void:
	progress_bar.value = 0.0
	start_button.disabled = false
	cancel_button.disabled = true
	open_folder_button.visible = false
	if ffmpeg_available:
		status_label.text = ""
	else:
		status_label.text = "未检测到 FFmpeg,MP4 合成不可用。请安装 FFmpeg 后重试,或使用 PNG 序列+WAV"


## 导出中状态:开始导出禁用、取消启用;status 为当前阶段提示。
func set_exporting(active: bool, status: String = "") -> void:
	start_button.disabled = active
	cancel_button.disabled = not active
	if not status.is_empty():
		status_label.text = status


## 完成态:显示文件位置与打开文件夹按钮,恢复「开始导出」可用。
## 仅成功时进度条置满;失败(如渲染进程异常)保持 0 且不显示打开文件夹。
func set_finished(result: Dictionary) -> void:
	start_button.disabled = false
	cancel_button.disabled = true
	var ok := result.get("ok", false)
	progress_bar.value = 1.0 if ok else 0.0
	status_label.text = str(result.get("message", ""))
	open_folder_button.visible = ok


func _make_row(parent: Node, label_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var label := Label.new()
	label.custom_minimum_size = Vector2(64, 0)
	label.text = label_text
	row.add_child(label)
	var editor := LineEdit.new() if label_text == "输出目录" else OptionButton.new()
	editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(editor)
	return row


## 9:16 预设提示:当前版本经临时项目副本渲染真实 1080×1920 竖屏输出
## (Movie Writer 输出分辨率锁定项目设置,故副本覆盖视口尺寸,见
## ExportService.prepare_vertical_project)。切回 16:9 时清除该提示
## (仅清提示本身,不动 ffmpeg 缺失等其它状态文案)。
func _on_preset_selected(index: int) -> void:
	if preset_option == null:
		return
	if index == 1:
		status_label.text = VERTICAL_NOTICE
	elif status_label.text == VERTICAL_NOTICE:
		status_label.text = ""


func _on_start_pressed() -> void:
	var out_dir := out_dir_edit.text.strip_edges()
	if out_dir.is_empty():
		status_label.text = "输出目录不能为空"
		return
	export_started.emit({
		"preset": PRESET_IDS[preset_option.selected],
		"fps": FPS_VALUES[fps_option.selected],
		"out_dir": out_dir,
	})


## 取消(导出中由主界面杀进程并保留弹窗显示「已取消导出」;未导出时主界面关闭弹窗)。
func _on_cancel_pressed() -> void:
	cancel_requested.emit()


func _on_open_folder_pressed() -> void:
	var out_dir := out_dir_edit.text.strip_edges()
	if out_dir.is_empty():
		return
	OS.shell_open(ProjectSettings.globalize_path(out_dir))
