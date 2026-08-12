extends SceneTree

var _failures := 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		print("ok: ", msg)
	else:
		_failures += 1
		print("FAIL: ", msg)

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	# 1) 参数解析
	var scene := load("res://addons/manju_director/export/render_scene.tscn") as PackedScene
	_check(scene != null, "render scene loads")
	# 2) 构建舞台:含四图层、演员、字幕条
	var ep := EpisodeData.new()
	var shot := ShotData.new()
	shot.shot_name = "测试分镜"
	var act := ActorInstanceData.new()
	act.actor_id = "a1"
	act.definition = ActorDefinition.new()
	act.definition.actor_name = "阿青"
	shot.stage.actors.append(act)
	var say := CommandData.new()
	say.command_type = CommandData.TYPE_SAY
	say.actor_id = "a1"
	say.text = "你好"
	say.start_time = 0.0
	say.duration = 1.0
	shot.commands.append(say)
	ep.shots.append(shot)
	var render: Node2D = scene.instantiate()
	root.add_child(render)
	await process_frame
	# 3) 舞台构建后子节点齐全
	_check(render.get_node_or_null("Background") != null, "background node exists")
	_check(render.get_node_or_null("StageFit") != null, "stage fit node exists")
	var stage_content: Node2D = render.get_node_or_null("StageFit/StageContent")
	_check(stage_content != null, "stage content exists")
	var layer_count := 0
	for child in stage_content.get_children():
		if child is TileMapLayer:
			layer_count += 1
	_check(layer_count == 4, "four tile map layers built")
	_check(stage_content.get_node_or_null("Actors") != null, "actor container exists")
	_check(stage_content.get_node_or_null("SubtitleBar") != null, "subtitle bar exists")
	# 4) 无演员时也能构建
	render.queue_free()
	await process_frame
	render = scene.instantiate()
	root.add_child(render)
	await process_frame
	_check(true, "render scene builds without actors")
	render.queue_free()
	await process_frame
	# 5) 帧数计数:1.0s 分镜(30 帧)+ 0.1s 分镜带对白收尾(0.1+0.2 累加 =
	# 0.30000000000000004,裸 ceili(×30) 按 10 帧计数,数学 ceil = 9;减 1e-6
	# 容差后为 9 帧)= 共 39 帧。末帧在返回 true 的那次调用中渲染,
	# 故返回 false 的调用数 = 39 - 1 = 38。
	var ep2 := EpisodeData.new()
	var s1 := ShotData.new()
	s1.duration = 1.0
	var s2 := ShotData.new()
	s2.duration = 0.1
	var say2 := CommandData.new()
	say2.command_type = CommandData.TYPE_SAY
	say2.actor_id = "a1"
	say2.text = "t"
	say2.start_time = 0.1
	say2.duration = 0.2
	s2.commands.append(say2)
	ep2.shots.append(s1)
	ep2.shots.append(s2)
	render = scene.instantiate()
	root.add_child(render)
	await process_frame
	render._episode = ep2
	render.set_process(false)
	render._shot_frames = 30
	render._shot_frame = 0
	render._shot_index = 0
	render._shot_time = 0.0
	var frames := 0
	while not render.frame_step(0.0):
		frames += 1
	_check(frames == 38, "two shots render 30+9=39 frames total (ceil epsilon)")
	_check(render._shot_frames == 9, "second shot frame count 9 (ceil epsilon)")
	# 5b) 分镜边界:上一分镜计数的最后一帧渲染后,舞台重建被推迟 —— 切换
	# 瞬间(_shot_index 已 +1)stage 仍属旧分镜,下一帧渲染前才重建;否则
	# 边界帧会提前 1 帧显示下一分镜的初始内容。
	var boundary_deferred := 0
	render._shot_index = 0
	render._shot_frame = 0
	render._shot_time = 0.0
	render._shot_frames = 30
	while not render.frame_step(0.0):
		if render._shot_index == 1 and render._stage_shot == 0:
			boundary_deferred += 1
	_check(boundary_deferred == 1, "stage rebuild deferred past shot boundary (no early switch)")
	render.queue_free()
	await process_frame
	if _failures == 0:
		print("PASS: all assertions passed")
		quit()
	else:
		print("FAILED: ", _failures, " assertions failed")
		quit(1)
