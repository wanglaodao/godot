extends SceneTree

## 行为验证(指令时间轴 UI):
## 1) 无演员时添加指令被拒绝(提示「请先在舞台上摆放演员」,指令保持为空);
## 2) 有演员后可添加指令,数组按 start_time 排序,列表显示指令条目;
## 3) 属性表单写回 _selected_command(target_position 等);
## 4) 拖动播放头更新 _playhead_time 并即时预览(compute_state);
## 5) 删除选中指令。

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
	# 本仓库初始分镜列表为空(与 test_episode_data/test_shot_management 一致),
	# 先经「新建分镜」产生第一个分镜(先例)。
	var scene: Control = (load("res://addons/manju_director/ui/main_screen.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	scene._on_new_shot_pressed()
	await process_frame
	# 1) 添加指令(无演员 → 拒绝)
	scene._playhead_time = 1.0
	scene.add_command(CommandData.new())
	await process_frame
	_check(scene._current_shot().commands.is_empty(), "no actor rejects add")
	# 2) 有演员后可添加并排序
	var act := ActorInstanceData.new()
	act.actor_id = "a1"
	act.definition = ActorDefinition.new()
	act.definition.actor_name = "阿青"
	scene._current_shot().stage.actors.append(act)
	scene.refresh_actor_list()
	scene._playhead_time = 2.0
	var mv := CommandData.new()
	mv.command_type = CommandData.TYPE_MOVE_TO
	mv.actor_id = "a1"
	mv.start_time = 2.0
	mv.duration = 1.0
	mv.target_position = Vector2(300, 300)
	scene.add_command(mv)
	var wa := CommandData.new()
	wa.command_type = CommandData.TYPE_WAIT
	wa.actor_id = ""
	wa.start_time = 0.5
	scene.add_command(wa)
	await process_frame
	var cmds: Array = scene._current_shot().commands
	_check(cmds.size() == 2, "two commands added")
	_check(cmds[0].start_time == 0.5, "commands sorted by start time")
	# 3) 表单写回
	scene._selected_command = cmds[1]
	scene._on_command_prop_changed("target_position", Vector2(400, 400))
	_check(cmds[1].target_position == Vector2(400, 400), "prop form writes back")
	# 4) 拖动播放头即时预览
	scene._on_playhead_changed(2.5)
	await process_frame
	_check(scene._playhead_time == 2.5, "playhead updates time")
	# 5) 指令删除
	scene._delete_selected_command()
	await process_frame
	_check(scene._current_shot().commands.size() == 1, "delete command removes")
	# 6) 演员显示名回归:有定义显示显示名;缺定义回退 actor_id;
	#    目标演员已从舞台删除(或从未存在)时显示「演员不存在」。
	var no_def := ActorInstanceData.new()
	no_def.actor_id = "a2"
	scene._current_shot().stage.actors.append(no_def)
	_check(scene._actor_display_name("a1") == "阿青", "defined actor shows display name")
	_check(scene._actor_display_name("a2") == "a2", "definition-less actor falls back to id")
	_check(scene._actor_display_name("deleted_actor") == "演员不存在", "missing actor shows 演员不存在")
	_check(scene._command_summary(mv).contains("阿青"), "summary uses display name")
	_check(not scene._command_summary(wa).contains("演员不存在"), "no-target wait keeps empty target")
	var ghost := CommandData.new()
	ghost.command_type = CommandData.TYPE_FACE
	ghost.actor_id = "deleted_actor"
	ghost.start_time = 3.0
	_check(scene._command_summary(ghost).contains("演员不存在"), "removed actor shows 演员不存在 in summary")
	scene._current_shot().commands.append(ghost)
	scene.refresh_shot_commands_list()
	var ghost_row_ok := false
	for row in scene.command_list.get_children():
		if row.get_meta("cmd") == ghost:
			ghost_row_ok = (row.get_child(0) as Button).text.contains("演员不存在")
	_check(ghost_row_ok, "timeline row renders 演员不存在")
	scene.queue_free()
	await process_frame
	if _failures == 0:
		print("PASS: all assertions passed")
		quit()
	else:
		print("FAILED: ", _failures, " assertions failed")
		quit(1)
