extends SceneTree

## 行为验证:EpisodeData/ShotData 保存-加载回环断言,
## 以及主界面按钮流程(新建分镜 → 保存 → 修改 → 加载还原)验证。

const SAVE_PATH := "user://test_episode.tres"
const SAVE_PATH_UI := "user://episode.tres"

var _failures: Array[String] = []


func _init() -> void:
	# _init 阶段场景树尚未激活(add_child 不会触发 _ready),延后到主循环启动后再测。
	call_deferred("_run_tests")


func _run_tests() -> void:
	_test_domain_roundtrip()
	await _test_ui_button_flow()
	await _test_button_feedback_rapid_restore()
	if _failures.is_empty():
		print("PASS: all assertions passed")
		quit(0)
	else:
		for f in _failures:
			print("FAIL: " + f)
		quit(1)


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)
	else:
		print("ok: " + msg)


## 起保存按钮会顺带创建 user://assets 目录(瓦片集/演员纹理落盘目录),
## 测试结束后清理,保持 app_userdata 干净。
func _remove_assets_tree() -> void:
	var path := ProjectSettings.globalize_path("user://assets")
	if not DirAccess.dir_exists_absolute(path):
		return
	var dir := DirAccess.open(path)
	if dir != null:
		for entry in dir.get_directories():
			var sub := dir.get_current_dir() + "/" + entry
			var sub_dir := DirAccess.open(sub)
			if sub_dir != null:
				for f in sub_dir.get_files():
					sub_dir.remove(f)
				DirAccess.remove_absolute(sub)
		for f in dir.get_files():
			dir.remove(f)
	DirAccess.remove_absolute(path)


func _test_domain_roundtrip() -> void:
	print("== domain round-trip ==")
	var episode := EpisodeData.new()
	episode.episode_name = "测试剧集"
	var shot1 := ShotData.new()
	shot1.shot_name = "分镜 1"
	var shot2 := ShotData.new()
	shot2.shot_name = "分镜 2"
	episode.shots.append(shot1)
	episode.shots.append(shot2)
	_check(episode.shots.size() == 2, "episode has 2 shots")

	var err := ResourceSaver.save(episode, SAVE_PATH)
	_check(err == OK, "ResourceSaver.save returned OK (err=%d)" % err)

	var loaded: EpisodeData = ResourceLoader.load(SAVE_PATH)
	_check(loaded != null, "ResourceLoader.load returned non-null")
	if loaded == null:
		return
	_check(loaded.episode_name == "测试剧集", "loaded.episode_name matches")
	_check(loaded.shots.size() == 2, "loaded.shots.size() == 2")
	if loaded.shots.size() == 2:
		_check(loaded.shots[0].shot_name == "分镜 1", "loaded.shots[0].shot_name == 分镜 1")
		_check(loaded.shots[1].shot_name == "分镜 2", "loaded.shots[1].shot_name == 分镜 2")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


func _test_ui_button_flow() -> void:
	print("== ui button flow ==")
	var scene: Control = load("res://addons/manju_director/ui/main_screen.tscn").instantiate()
	root.add_child(scene)

	var new_shot_button: Button = scene.get_node("RootLayout/RootVBox/Toolbar/NewShotButton")
	var save_button: Button = scene.get_node("RootLayout/RootVBox/Toolbar/SaveButton")
	var load_button: Button = scene.get_node("RootLayout/RootVBox/Toolbar/LoadButton")
	var undo_button: Button = scene.get_node("RootLayout/RootVBox/Toolbar/UndoButton")
	var preview_button: Button = scene.get_node("RootLayout/RootVBox/Toolbar/PreviewButton")
	var export_button: Button = scene.get_node("RootLayout/RootVBox/Toolbar/ExportButton")
	var shots_list: ItemList = scene.get_node("RootLayout/RootVBox/MainSplit/RightArea/BottomBar/BottomHBox/ShotsColumn/ShotsList")
	var shots_empty: Label = scene.get_node("RootLayout/RootVBox/MainSplit/RightArea/BottomBar/BottomHBox/ShotsColumn/ShotsEmpty")

	_check(not new_shot_button.disabled, "新建分镜 button enabled")
	_check(not save_button.disabled, "保存 button enabled")
	_check(not load_button.disabled, "加载 button enabled")
	_check(undo_button.disabled, "撤销 button disabled")
	_check(preview_button.disabled, "预览 button disabled")
	_check(export_button.disabled == false, "导出 button enabled (phase 5)")

	_check(shots_list.item_count == 0 and shots_empty.visible, "initial state: empty list + 暂无分镜 visible")

	new_shot_button.pressed.emit()
	new_shot_button.pressed.emit()
	_check(shots_list.item_count == 2, "two clicks -> 2 items")
	_check(shots_list.get_item_text(0) == "分镜 1", "item 0 text == 分镜 1")
	_check(shots_list.get_item_text(1) == "分镜 2", "item 1 text == 分镜 2")
	_check(not shots_empty.visible, "暂无分镜 hidden when list non-empty")

	save_button.pressed.emit()
	_check(ResourceLoader.exists(SAVE_PATH_UI), "save wrote user://episode.tres")

	new_shot_button.pressed.emit()
	_check(shots_list.item_count == 3, "third click -> 3 items")

	load_button.pressed.emit()
	var load_confirm_button: Button = scene.get_node("LoadConfirmPopup/LoadConfirmVBox/LoadConfirmButtons/LoadConfirmButton")
	load_confirm_button.pressed.emit()
	_check(shots_list.item_count == 2, "load restores 2 items")
	_check(shots_list.get_item_text(0) == "分镜 1", "loaded item 0 text == 分镜 1")

	# 等按钮反馈计时器(1.5s)在场景存活期内触发,顺便断言单次点击后标题恢复;
	# 若先 queue_free,反馈 lambda 的捕获对象被释放会在输出里产生引擎警告。
	await create_timer(1.6).timeout
	_check(save_button.text == "保存", "save button text restored after single click")
	_check(load_button.text == "加载", "load button text restored after single click")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH_UI))
	_remove_assets_tree()
	scene.queue_free()


## 回归测试:快速连点(1.5s 窗口内触发两次反馈)后,按钮文字必须恢复原标题,
## 不能把第一次的反馈文字(如「已保存」)当成原题永久卡住。
## 注意:不能依赖 DirAccess.remove_absolute 清理存档——文件不存在时它返回 FAILED,
## 且 ResourceLoader.exists 走资源缓存(加载过的路径即使文件已删也返回 true)。
func _test_button_feedback_rapid_restore() -> void:
	print("== button feedback rapid restore ==")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH_UI))
	ResourceSaver.save(EpisodeData.new(), SAVE_PATH_UI)
	var scene: Control = load("res://addons/manju_director/ui/main_screen.tscn").instantiate()
	root.add_child(scene)

	var save_button: Button = scene.get_node("RootLayout/RootVBox/Toolbar/SaveButton")
	var load_button: Button = scene.get_node("RootLayout/RootVBox/Toolbar/LoadButton")

	save_button.pressed.emit()
	save_button.pressed.emit()
	_check(save_button.text == "已保存", "double-click save shows feedback")

	load_button.pressed.emit()
	load_button.pressed.emit()
	var load_confirm_button: Button = scene.get_node("LoadConfirmPopup/LoadConfirmVBox/LoadConfirmButtons/LoadConfirmButton")
	load_confirm_button.pressed.emit()
	_check(load_button.text == "已加载", "double-click load + confirm shows feedback")

	await create_timer(2.0).timeout

	_check(save_button.text == "保存", "save button text restored after rapid clicks")
	_check(load_button.text == "加载", "load button text restored after rapid clicks")
	_remove_assets_tree()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH_UI))
	scene.queue_free()
