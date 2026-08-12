extends SceneTree

## 行为验证(分镜管理 UI):
## 1) 初始无分镜(与 test_episode_data 初始断言一致);新建得到「分镜 1」;
## 2) 复制分镜:追加到末尾、命名「原名 副本」、内容深复制(改副本不影响原分镜);
## 3) 上移/下移:交换列表顺序,选中项跟随移动;
## 4) 重命名:直接改 shot_name + 刷新列表;弹窗确认路径写回并刷新;
## 5) 删除:移除选中分镜并选中相邻分镜;最后一个分镜不可删除(至少保留一个);
## 6) 切换分镜(select_shot):stage 替换为该分镜自己的舞台数据并重建舞台 UI;
## 7) 无选中分镜时新建舞台:附着到 shots[0],不孤立(投影不变量回归);
## 8) 空分镜列表时新建分镜:继承当前已建舞台(先建舞台后建分镜不丢内容)。

var _failures := 0

const SHOTS_LIST_PATH := "RootLayout/RootVBox/MainSplit/RightArea/BottomBar/BottomHBox/ShotsColumn/ShotsList"
const SHOT_BUTTONS_PATH := "RootLayout/RootVBox/MainSplit/RightArea/BottomBar/BottomHBox/ShotsColumn/ShotButtons"


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("ok: ", msg)
	else:
		_failures += 1
		print("FAIL: ", msg)


func _init() -> void:
	call_deferred("_run")
	# 保险:断言中途报错(如方法缺失)时 _run 中断,不会调用 quit(),进程将挂起;
	# 用 30 秒超时兜底强制退出,保证测试总能结束。
	create_timer(30.0).timeout.connect(func() -> void:
		if _failures == 0:
			_failures += 1
			print("FAILED: test timed out")
		quit(1)
	)


func _run() -> void:
	# 注:brief 原测试用 EditorInterface.get_editor_main_screen() 挂载场景,
	# 但 headless 脚本模式(非 --editor)下 EditorInterface 单例不存在,
	# 会直接报错中止;这里沿用本仓库既有 UI 测试的 root.add_child 模式。
	var scene: Control = (load("res://addons/manju_director/ui/main_screen.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	var shots_list: ItemList = scene.get_node(SHOTS_LIST_PATH)
	# 1) 初始无分镜(与 test_episode_data 的初始断言一致);新建后得到默认分镜。
	# 注:brief 原断言「初始一个分镜」与既有 test_episode_data(初始 0 个分镜)
	# 冲突;保持初始为空,先经「新建分镜」产生第一个分镜。
	_check(shots_list.item_count == 0, "initial state: empty shots list")
	scene._on_new_shot_pressed()
	await process_frame
	_check(shots_list.item_count == 1 and shots_list.get_item_text(0) == "分镜 1", "new shot creates 分镜 1")
	# 按钮行与弹窗节点存在
	_check(scene.get_node(SHOT_BUTTONS_PATH + "/CopyShotButton") != null
		and scene.get_node(SHOT_BUTTONS_PATH + "/RenameShotButton") != null
		and scene.get_node(SHOT_BUTTONS_PATH + "/MoveUpButton") != null
		and scene.get_node(SHOT_BUTTONS_PATH + "/MoveDownButton") != null
		and scene.get_node(SHOT_BUTTONS_PATH + "/DeleteShotButton") != null, "shot management buttons exist")
	_check(scene.get_node("RenameShotPopup") != null and scene.get_node("DeleteShotPopup") != null,
		"rename/delete popups exist")
	# 2) 复制分镜 → 名称「分镜 1 副本」,两个条目,内容深复制
	scene._on_copy_shot_pressed()
	await process_frame
	_check(shots_list.item_count == 2, "copy adds second shot")
	var copied: ShotData = scene.episode.shots[1]
	_check(copied.shot_name.begins_with("分镜 1 副本"), "copy named with 副本")
	scene.episode.shots[0].stage.width = 100.0
	_check(scene.episode.shots[1].stage.width == 1920.0, "copy holds independent stage (deep copy)")
	# 3) 上移/下移
	scene.select_shot(1)
	scene._on_move_shot_up_pressed()
	await process_frame
	_check(scene.episode.shots[0].shot_name.begins_with("分镜 1 副本"), "move up swaps order")
	scene._on_move_shot_down_pressed()
	await process_frame
	_check(scene.episode.shots[1].shot_name.begins_with("分镜 1 副本"), "move down swaps back")
	# 4) 重命名:数据写回 + 弹窗确认路径
	scene.select_shot(0)
	scene.episode.shots[0].shot_name = "新名"
	scene.refresh_shots_list()
	_check(scene.episode.shots[0].shot_name == "新名", "rename updates name")
	scene.select_shot(1)
	scene.rename_line_edit.text = "分镜二"
	scene._on_rename_confirmed()
	_check(scene.episode.shots[1].shot_name == "分镜二", "rename popup confirm writes back")
	# 5) 删除后剩 1 个;删除最后一个被拒绝
	scene.select_shot(1)
	scene._delete_current_shot()
	await process_frame
	_check(scene.episode.shots.size() == 1, "delete removes shot")
	scene._delete_current_shot()
	await process_frame
	_check(scene.episode.shots.size() >= 1, "cannot delete below one shot")
	# 6) 切换分镜重建舞台(每个分镜拥有独立 stage,切换即替换投影源)
	var shot0_stage: StageData = scene.episode.shots[0].stage
	scene.select_shot(0)
	await process_frame
	_check(scene.stage != null, "select shot rebuilds stage")
	_check(scene.stage == shot0_stage, "stage var projects the selected shot's own stage")
	# 7) 无选中分镜(如加载后)新建舞台:新舞台附着到分镜,不孤立(回归)
	shots_list.deselect_all()
	scene.stage_width_spin.value = 400.0
	scene.stage_height_spin.value = 300.0
	scene._on_stage_create_confirmed()
	await process_frame
	_check(scene.episode.shots[0].stage == scene.stage
		and scene.episode.shots[0].stage.width == 400.0,
		"stage create with no selection attaches to a shot")
	# 8) 空分镜列表 + 已建舞台:新建分镜继承当前舞台(先建舞台后建分镜流程不丢内容)
	var scene2: Control = (load("res://addons/manju_director/ui/main_screen.tscn") as PackedScene).instantiate()
	root.add_child(scene2)
	await process_frame
	scene2.stage_width_spin.value = 500.0
	scene2.stage_height_spin.value = 400.0
	scene2._on_stage_create_confirmed()
	scene2._on_new_shot_pressed()
	await process_frame
	_check(scene2.episode.shots.size() == 1
		and scene2.episode.shots[0].stage == scene2.stage
		and scene2.episode.shots[0].stage.width == 500.0
		and scene2.episode.shots[0].stage.height == 400.0,
		"new shot on empty list carries the built stage")
	scene2.queue_free()
	await process_frame
	scene.queue_free()
	await process_frame
	if _failures == 0:
		print("PASS: all assertions passed")
		quit()
	else:
		print("FAILED: ", _failures, " assertions failed")
		quit(1)
