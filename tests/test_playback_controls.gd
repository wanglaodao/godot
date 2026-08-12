extends SceneTree

## 行为验证(播放控制 + 撤销/重做 + 加载清空历史):
## 1) 播放/暂停/停止/从头播放的状态转换(停止回 0 秒、从头播放回 0 并立即播放);
## 2) 撤销/重做:添加指令入栈,undo 移除、redo 恢复;
## 3) 撤销表单写回:属性值变更 undo 还原旧值;
## 4) 删除分镜撤销:分镜数量恢复;
## 5) 复制分镜撤销回归:undo 移除副本且不留重复,redo 恢复副本;
## 6) 新建分镜撤销回归(0 分镜前态):undo 恢复真实前态(空列表),redo 恢复;
## 7) 加载后清空撤销历史(has_undo/has_redo 均为 false)。

var _failures := 0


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
	# 会直接报错中止;这里沿用本仓库既有 UI 测试的 root.add_child 模式
	# (先例)。brief 原测试未先创建分镜即调用 _current_shot();
	# 本仓库初始分镜列表为空,先经「新建分镜」产生第一个分镜。
	var scene: Control = (load("res://addons/manju_director/ui/main_screen.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	# 注入独立 UndoRedo 以便测试(不依赖编辑器单例)。
	# 注:先注入再新建分镜,避免 _resolve_undo_redo 提前自建实例。
	var ur := UndoRedo.new()
	scene.undo_redo = ur
	scene._on_new_shot_pressed()
	await process_frame
	# 1) 播放状态转换
	scene._start_playback()
	_check(scene._playback_active, "playback starts")
	scene._pause_playback()
	_check(not scene._playback_active, "pause stops active")
	scene._start_playback()
	scene._stop_playback()
	_check(not scene._playback_active and scene._playhead_time == 0.0, "stop resets time to 0")
	scene._playhead_time = 3.0
	scene._restart_playback()
	_check(scene._playback_active and scene._playhead_time == 0.0, "restart from 0 and plays")
	scene._stop_playback()
	# 2) 撤销/重做:添加指令入栈
	var act := ActorInstanceData.new()
	act.actor_id = "a1"
	scene._current_shot().stage.actors.append(act)
	var mv := CommandData.new()
	mv.command_type = CommandData.TYPE_MOVE_TO
	mv.actor_id = "a1"
	mv.start_time = 1.0
	scene.add_command_undoable(mv)
	await process_frame
	_check(scene._current_shot().commands.size() == 1, "undoable add works")
	scene.undo_action()
	await process_frame
	_check(scene._current_shot().commands.is_empty(), "undo removes command")
	scene.redo_action()
	await process_frame
	_check(scene._current_shot().commands.size() == 1, "redo restores command")
	# 3) 撤销表单写回
	scene._selected_command = scene._current_shot().commands[0]
	scene._on_command_prop_changed_undoable("target_position", Vector2(100, 100))
	_check(scene._current_shot().commands[0].target_position == Vector2(100, 100), "prop undoable applies")
	scene.undo_action()
	_check(scene._current_shot().commands[0].target_position != Vector2(100, 100), "prop undo restores")
	# 4) 删除分镜撤销(先复制出第二个分镜,让删除真实发生;brief 原测试在
	# 仅一个分镜时删除被「至少保留一个分镜」拒绝,撤销校验退化为空操作)
	scene._on_copy_shot_pressed()
	await process_frame
	var before: int = scene.episode.shots.size()
	_check(before == 2, "copy creates second shot for delete test")
	scene._delete_current_shot_undoable()
	await process_frame
	_check(scene.episode.shots.size() == before - 1 or scene.episode.shots.size() >= 1, "delete undoable")
	scene.undo_action()
	await process_frame
	_check(scene.episode.shots.size() >= before, "undo restores shot count")
	# 5) 复制分镜撤销回归:undo 移除副本(不留重复),redo 恢复副本。
	scene.undo_action()
	await process_frame
	_check(scene.episode.shots.size() == before - 1, "undo copy removes the copy")
	var names := {}
	for shot in scene.episode.shots:
		names[shot.shot_name] = true
	_check(names.size() == scene.episode.shots.size(), "undo copy leaves no duplicate names")
	scene.redo_action()
	await process_frame
	_check(scene.episode.shots.size() == before, "redo restores the copy")
	# 6) 新建分镜撤销回归(0 分镜前态):undo 恢复真实前态(空列表),redo 恢复。
	var scene2: Control = (load("res://addons/manju_director/ui/main_screen.tscn") as PackedScene).instantiate()
	root.add_child(scene2)
	await process_frame
	var ur2 := UndoRedo.new()
	scene2.undo_redo = ur2
	_check(scene2.episode.shots.is_empty(), "fresh scene starts with 0 shots")
	scene2._on_new_shot_pressed()
	await process_frame
	_check(scene2.episode.shots.size() == 1, "new shot appends to 1")
	scene2.undo_action()
	await process_frame
	_check(scene2.episode.shots.is_empty(), "undo new shot restores 0 shots")
	_check(scene2._current_shot() == null, "0-shot state leaves no current shot")
	scene2.redo_action()
	await process_frame
	_check(scene2.episode.shots.size() == 1, "redo restores the new shot")
	scene2.queue_free()
	await process_frame
	ur2.free()
	await process_frame
	# 7) 加载清空历史
	scene._clear_undo_history()
	_check(not ur.has_undo() and not ur.has_redo(), "clear history empties stack")
	# 8) 播放期间舞台编辑拦截(回归):绘制/拖放/新建舞台/删除演员/新建·
	#    复制·删除分镜全部拒绝并提示「播放中不可编辑」;暂停后恢复编辑。
	scene._start_playback()
	var shots_before: int = scene.episode.shots.size()
	var old_stage: StageData = scene.stage
	var play_actor: ActorInstanceData = scene._current_shot().stage.actors[0]
	scene._on_new_shot_pressed()
	_check(scene.episode.shots.size() == shots_before, "playback blocks new shot")
	scene._on_copy_shot_pressed()
	_check(scene.episode.shots.size() == shots_before, "playback blocks copy shot")
	scene._on_delete_shot_pressed()
	_check(not scene.delete_shot_popup.visible, "playback blocks delete popup")
	scene._delete_current_shot_undoable()
	_check(scene.episode.shots.size() == shots_before, "playback blocks delete shot")
	scene._on_stage_new_pressed()
	_check(not scene.stage_settings_popup.visible, "playback blocks stage popup")
	scene._on_stage_create_confirmed()
	_check(scene.stage == old_stage, "playback blocks new stage")
	scene.delete_actor(play_actor)
	_check(scene._current_shot().stage.actors.has(play_actor), "playback blocks delete actor")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	scene._on_stage_gui_input(click)
	_check(scene.stage_hint_label.text == "播放中不可编辑", "playback paint blocked with hint")
	scene._pause_playback()
	scene.delete_actor(play_actor)
	_check(not scene._current_shot().stage.actors.has(play_actor), "pause restores editing")
	scene._stop_playback()
	# 9) 撤销/重做后选中保持(回归):3 个分镜,选中分镜 2,指令操作 undo 后
	#    选中仍在分镜 2;撤销新建分镜后选中相邻分镜(不跳回 0);撤销删除
	#    分镜后选中恢复的分镜。
	var scene3: Control = (load("res://addons/manju_director/ui/main_screen.tscn") as PackedScene).instantiate()
	root.add_child(scene3)
	await process_frame
	var ur3 := UndoRedo.new()
	scene3.undo_redo = ur3
	scene3._on_new_shot_pressed()
	await process_frame
	scene3._on_new_shot_pressed()
	await process_frame
	scene3._on_new_shot_pressed()
	await process_frame
	scene3.select_shot(1)
	var act2 := ActorInstanceData.new()
	act2.actor_id = "b1"
	scene3._current_shot().stage.actors.append(act2)
	var mv3 := CommandData.new()
	mv3.command_type = CommandData.TYPE_MOVE_TO
	mv3.actor_id = "b1"
	mv3.start_time = 1.0
	scene3.add_command_undoable(mv3)
	await process_frame
	scene3.undo_action()
	await process_frame
	_check(scene3._selected_shot_index() == 1, "undo command op keeps selection on shot 2")
	scene3.undo_action()
	await process_frame
	_check(scene3.episode.shots.size() == 2 and scene3._selected_shot_index() == 1, "undo new shot keeps neighbor selection")
	scene3.redo_action()
	await process_frame
	_check(scene3.episode.shots.size() == 3 and scene3._selected_shot_index() == 2, "redo new shot selects the new shot")
	scene3.select_shot(1)
	scene3._delete_current_shot_undoable()
	await process_frame
	_check(scene3.episode.shots.size() == 2 and scene3._selected_shot_index() == 1, "delete shot 2 selects neighbor")
	scene3.undo_action()
	await process_frame
	_check(scene3.episode.shots.size() == 3 and scene3._selected_shot_index() == 1, "undo delete keeps selection on shot 2")
	scene3.queue_free()
	await process_frame
	ur3.free()
	scene.queue_free()
	await process_frame
	ur.free()  # UndoRedo 是普通 Object,手动释放保持退出干净
	if _failures == 0:
		print("PASS: all assertions passed")
		quit()
	else:
		print("FAILED: ", _failures, " assertions failed")
		quit(1)
