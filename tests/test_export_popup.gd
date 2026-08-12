extends SceneTree

## 导出弹窗 UI 与进度测试:弹窗节点与默认值、ffmpeg 检测存储、
## 无存档自动保存后导出、舞台安全区开关节点;以及 评审回归:
## 全新输出目录首次导出不被「输出目录不可用」误拒、渲染进程 0 帧按失败上报。

var _failures := 0
var _crash_result := {}

func _check(cond: bool, msg: String) -> void:
	if cond:
		print("ok: ", msg)
	else:
		_failures += 1
		print("FAIL: ", msg)

func _init() -> void:
	call_deferred("_run")

## 递归删除目录(测试用:DirAccess.remove_absolute 仅能删空目录)。
func _remove_tree(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if name != "." and name != "..":
			var full := path.trim_suffix("/") + "/" + name
			if dir.current_is_dir():
				_remove_tree(full)
			else:
				DirAccess.remove_absolute(full)
		name = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(path)

func _run() -> void:
	# 自包含:清除可能残留的存档,保证「无存档被拒绝」断言与真实状态一致。
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://episode.tres"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://exports"))
	var scene: Control = (load("res://addons/manju_director/ui/main_screen.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	scene._on_new_shot_pressed()
	await process_frame
	# 1) 导出弹窗节点存在,预设/帧率默认
	var popup := scene.get_node_or_null("ExportPopup")
	_check(popup != null, "export popup node exists")
	# 2) 打开弹窗:ffmpeg 检测结果存储
	scene._on_export_pressed()
	await process_frame
	_check(popup.visible, "export popup opens")
	_check(typeof(scene._ffmpeg_available) == TYPE_BOOL, "ffmpeg detection stored")
	# 3) 设置默认值校验(16:9, 30fps)
	_check(popup.preset_option.selected == 0, "preset defaults to 16:9")
	_check(popup.fps_option.selected == 2, "fps defaults to 30")
	# 4) 开始导出校验:无存档时先自动保存(内存编辑落盘),导出继续,
	#    不再以「存档不存在」拒绝。
	popup.hide()
	scene._on_export_started({"preset": "16_9", "fps": 30, "out_dir": "user://exports"})
	await process_frame
	_check(FileAccess.file_exists("user://episode.tres"), "auto-save wrote episode.tres")
	_check(scene._exporting, "export proceeds after auto-save")
	var saved_ep := ResourceLoader.load("user://episode.tres", "", ResourceLoader.CACHE_MODE_REPLACE) as EpisodeData
	_check(saved_ep != null and saved_ep.shots.size() == scene.episode.shots.size(),
		"auto-saved episode matches in-memory shots")
	if scene._exporting:
		scene._on_export_cancel_pressed()
		await process_frame
	# 4b) 内存与磁盘不一致(内存新增分镜未保存):导出前自动落盘最新状态,
	#    磁盘存档在导出启动后反映新分镜数。
	scene._on_new_shot_pressed()
	await process_frame
	_check(scene.episode.shots.size() == 2, "second shot added in memory only")
	var disk_before: EpisodeData = ResourceLoader.load(
		"user://episode.tres", "", ResourceLoader.CACHE_MODE_REPLACE) as EpisodeData
	_check(disk_before != null and disk_before.shots.size() == 1, "disk save still has old shot count")
	scene._on_export_started({"preset": "16_9", "fps": 30, "out_dir": "user://exports"})
	await process_frame
	saved_ep = ResourceLoader.load("user://episode.tres", "", ResourceLoader.CACHE_MODE_REPLACE) as EpisodeData
	_check(saved_ep != null and saved_ep.shots.size() == 2,
		"auto-save persisted new in-memory shot before export")
	if scene._exporting:
		scene._on_export_cancel_pressed()
		await process_frame
	# 5) 舞台安全区开关节点存在
	var safe_check := scene.get_node_or_null("RootLayout/RootVBox/MainSplit/RightArea/RightSplit/StagePanel/StageVBox/SafeAreaRow/SafeAreaCheck")
	_check(safe_check != null, "safe area check exists")
	# 6) 9:16 竖屏提示切回 16:9 时清除
	popup.preset_option.selected = 1
	popup._on_preset_selected(1)
	_check(popup.status_label.text.contains("竖屏"), "vertical notice shown for 9:16")
	popup.preset_option.selected = 0
	popup._on_preset_selected(0)
	_check(popup.status_label.text == "", "vertical notice cleared on 16:9")
	# 7) 首次导出(全新输出目录):user://exports 尚不存在时必须先创建,
	#    不得被 validate_export 的「输出目录不可用」误拒。
	_remove_tree(ProjectSettings.globalize_path("user://exports"))
	_check(not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://exports")),
		"exports dir removed for fresh-dir test")
	var save_err := ResourceSaver.save(scene.episode, "user://episode.tres")
	_check(save_err == OK, "episode saved for fresh-dir test")
	scene._on_export_started({"preset": "16_9", "fps": 30, "out_dir": "user://exports"})
	await process_frame
	_check(DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://exports")),
		"out dir created on first export")
	_check(not popup.status_label.text.contains("输出目录不可用"),
		"first export not rejected with dir message")
	if scene._exporting:
		scene._on_export_cancel_pressed()
		await process_frame
	# 8) 渲染进程崩溃(0 帧):按失败上报,不显示完成文案/打开文件夹,
	#    进度条不强制置满。
	scene._exporting = true
	scene._export_dir = "user://exports"
	scene._export_out_prefix = "user://exports/episode"
	scene._ffmpeg_available = false
	popup.export_finished.connect(func(r: Dictionary) -> void: _crash_result = r)
	scene._finish_export(0)
	await process_frame
	_check(not _crash_result.get("ok", true), "render crash reported as failure")
	_check(str(_crash_result.get("message", "")).contains("异常"), "crash message mentions 异常")
	_check(not popup.open_folder_button.visible, "open folder hidden on crash")
	_check(popup.progress_bar.value == 0.0, "progress not forced to 1.0 on crash")
	scene.queue_free()
	await process_frame
	if _failures == 0:
		print("PASS: all assertions passed")
		quit()
	else:
		print("FAILED: ", _failures, " assertions failed")
		quit(1)
