extends SceneTree

## 行为验证(字幕条 + 对白 + 打斗组合模板 + 属性表单):
## 1) 无演员时添加对白被拒绝;
## 2) 有演员后可添加对白,摘要为纯中文(含「对白」与文本,无英文类型码);
## 3) 舞台预览:字幕条节点存在,对白窗口内可见、窗口外隐藏;
## 4) 打斗组合:一次确定生成 4 条指令(attack/take_hit/play_sound/camera_shake);
## 5) 单次撤销移除全部 4 条;
## 6) 无演员时组合拒绝(提示「请先选择攻击方与受击方」,不生成);
## 7) 属性表单写回:say 文本、take_hit 后退距离、camera_shake 强度;
## 8) 对白默认时长估算 2 + ceil(字符数/10) * 0.5;
## 9) 连续文本输入合并为单次撤销:三次按键后一次撤销回到输入前旧值(undo 粒度)。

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
	var scene: Control = (load("res://addons/manju_director/ui/main_screen.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	scene._on_new_shot_pressed()
	await process_frame
	# 1) 添加对白(无演员→拒绝)
	scene._playhead_time = 1.0
	var say_cmd := CommandData.new()
	say_cmd.command_type = CommandData.TYPE_SAY
	say_cmd.text = "掌柜,住店。"
	say_cmd.duration = 2.0
	scene.add_command_undoable(say_cmd)
	await process_frame
	_check(scene._current_shot().commands.is_empty(), "no actor rejects say")
	# 2) 有演员后添加对白并断言摘要
	var act := ActorInstanceData.new()
	act.actor_id = "a1"
	act.definition = ActorDefinition.new()
	act.definition.actor_name = "阿青"
	scene._current_shot().stage.actors.append(act)
	scene.refresh_actor_list()
	scene.add_command_undoable(say_cmd)
	await process_frame
	_check(scene._current_shot().commands.size() == 1, "say added with actor")
	var summary: String = scene._command_summary(scene._current_shot().commands[0])
	_check(summary.contains("对白") and summary.contains("掌柜,住店。") \
		and not summary.contains("say"), "say summary is pure Chinese with text")
	# 3) 字幕预览:定位到窗口内,字幕条可见;窗口外隐藏
	scene._playhead_time = 1.0
	scene._update_stage_preview()
	await process_frame
	var overlay: SubtitleOverlay = scene.get_node_or_null("RootLayout/RootVBox/MainSplit/RightArea/RightSplit/StagePanel/StageVBox/StageViewportWrap/SubtitleOverlay") as SubtitleOverlay
	_check(overlay != null, "subtitle overlay node exists")
	_check(overlay.visible, "subtitle bar visible inside say window")
	scene._playhead_time = 5.0
	scene._update_stage_preview()
	await process_frame
	_check(not overlay.visible, "subtitle bar hidden outside say window")
	# 4) 打斗组合:生成 4 条指令
	scene._playhead_time = 2.0
	scene._on_fight_combo_confirmed("a1", "a1", 2.0)
	await process_frame
	var cmds: Array = scene._current_shot().commands
	_check(cmds.size() == 5, "fight combo adds 4 commands (1 say + 4)")
	var types := {}
	for c in cmds:
		types[c.command_type] = true
	_check(types.has(CommandData.TYPE_ATTACK), "combo includes attack")
	_check(types.has(CommandData.TYPE_TAKE_HIT), "combo includes take_hit")
	_check(types.has(CommandData.TYPE_PLAY_SOUND), "combo includes play_sound placeholder")
	_check(types.has(CommandData.TYPE_CAMERA_SHAKE), "combo includes camera_shake")
	# 5) 一次撤销移除全部 4 条(回到 1 条 say)
	scene.undo_action()
	await process_frame
	_check(scene._current_shot().commands.size() == 1, "single undo removes all 4 combo commands")
	# 6) 无演员时组合拒绝
	# 注:brief 原测试未为 scene2 新建分镜,_current_shot() 为 null,断言必然失败;
	# 沿用本仓库既有 UI 测试先例,先经「新建分镜」产生第一个分镜再验证。
	var scene2: Control = (load("res://addons/manju_director/ui/main_screen.tscn") as PackedScene).instantiate()
	root.add_child(scene2)
	await process_frame
	scene2._on_new_shot_pressed()
	await process_frame
	scene2._on_fight_combo_confirmed("", "", 0.0)
	await process_frame
	_check(scene2._current_shot().commands.is_empty(), "empty actors reject combo")
	scene2.queue_free()
	# 7) 表单写回:say 文本,take_hit 后退,camera_shake 强度
	scene._playhead_time = 3.0
	var s2 := CommandData.new()
	s2.command_type = CommandData.TYPE_SAY
	s2.actor_id = "a1"
	s2.text = "住店。"
	s2.start_time = 3.0
	s2.duration = 2.0
	scene.add_command_undoable(s2)
	var hit2 := CommandData.new()
	hit2.command_type = CommandData.TYPE_TAKE_HIT
	hit2.actor_id = "a1"
	hit2.start_time = 4.0
	hit2.duration = 0.5
	scene.add_command_undoable(hit2)
	var shake2 := CommandData.new()
	shake2.command_type = CommandData.TYPE_CAMERA_SHAKE
	shake2.start_time = 5.0
	shake2.duration = 0.3
	scene.add_command_undoable(shake2)
	await process_frame
	scene.select_command(s2)
	scene._on_command_prop_changed_undoable("text", "新文本")
	_check(s2.text == "新文本", "say text prop writes back")
	scene.select_command(hit2)
	scene._on_command_prop_changed_undoable("knockback", 100.0)
	_check(hit2.knockback == 100.0, "take_hit knockback prop writes back")
	scene.select_command(shake2)
	scene._on_command_prop_changed_undoable("intensity", 20.0)
	_check(shake2.intensity == 20.0, "camera_shake intensity prop writes back")
	# 9) 连续文本输入合并为单次撤销:逐次写回 TextEdit 文本并调用信号处理
	# (4.7 中程序性赋值不触发 text_changed,逐次调用即等价于真实按键),
	# 一次撤销整组回到输入前旧值,redo 恢复最终文本。
	scene.select_command(s2)
	var pre_text: String = s2.text
	for v in ["一", "一二", "一二三"]:
		scene.command_say_text_edit.text = v
		scene._on_command_say_text_changed()
	await process_frame
	_check(s2.text == "一二三", "consecutive typing applies every keystroke")
	var ur: UndoRedo = scene.undo_redo
	_check(ur != null and ur.has_undo(), "merged typing leaves one undoable action")
	var version_before: int = ur.get_version()
	scene.undo_action()
	await process_frame
	_check(s2.text == pre_text, "single undo reverts whole typing group to pre-typing value")
	_check(ur.get_version() == version_before - 1, "typing group consumed exactly one undo step")
	scene.redo_action()
	await process_frame
	_check(s2.text == "一二三", "redo restores final text of merged group")
	# 8) 对白默认时长估算
	var est: float = scene._estimate_dialogue_duration("一二三四五六七八九十" + "一二三四五六七八九十")
	_check(est == 3.0, "dialogue duration estimate: 2 + ceil(20/10)*0.5 = 3")
	scene.queue_free()
	await process_frame
	if _failures == 0:
		print("PASS: all assertions passed")
		quit()
	else:
		print("FAILED: ", _failures, " assertions failed")
		quit(1)
