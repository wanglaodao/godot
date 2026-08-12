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
	# 1) CommandData 字段默认与常量
	var c := CommandData.new()
	_check(c.command_type == "", "command_type default empty")
	_check(c.start_time == 0.0 and c.duration == 0.0, "times default 0")
	_check(CommandData.TYPE_WAIT == "wait", "TYPE_WAIT constant")
	_check(CommandData.TYPE_MOVE_TO == "move_to", "TYPE_MOVE_TO constant")
	_check(CommandData.TYPE_FACE == "face", "TYPE_FACE constant")
	_check(CommandData.TYPE_PLAY_ANIMATION == "play_animation", "TYPE_PLAY_ANIMATION constant")
	# 2) ShotData 扩展:默认 stage 可编辑、commands 空
	var s := ShotData.new()
	_check(s.duration == 10.0, "shot default duration 10")
	_check(s.stage != null and s.stage.layers.size() == 4, "shot default stage with 4 layers")
	_check(s.commands.is_empty(), "shot default commands empty")
	# 3) 旧档兼容:手动构造一个没有 stage/commands 的 ShotData(模拟旧 .tres)
	var old := ShotData.new()
	old.stage = null
	old.commands = []
	var loaded: ShotData = ResourceLoader.load("res://tests/fixtures/old_shot.tres") if FileAccess.file_exists("res://tests/fixtures/old_shot.tres") else old
	_check(loaded.stage != null and loaded.commands != null, "old shot load yields usable defaults")
	# 4) actor_id 生成与序列化回环
	var a := ActorInstanceData.new()
	a.actor_id = ""
	_check(a.actor_id == "", "actor_id default empty")
	a.actor_id = "actor_1"
	var a2: ActorInstanceData = a.duplicate(true)
	_check(a2.actor_id == "actor_1", "actor_id survives duplicate")
	# 5) 深复制:改副本不影响原分镜
	var src := ShotData.new()
	src.shot_name = "原"
	var c1 := CommandData.new()
	c1.command_type = CommandData.TYPE_WAIT
	c1.start_time = 1.0
	src.commands.append(c1)
	src.stage.width = 100.0
	var copy := StageSnapshot.duplicate_shot(src)
	copy.shot_name = "副本"
	copy.commands[0].start_time = 5.0
	copy.stage.width = 200.0
	_check(src.commands[0].start_time == 1.0, "deep copy: command start_time isolated")
	_check(src.stage.width == 100.0, "deep copy: stage width isolated")
	_check(copy.commands[0].start_time == 5.0 and copy.stage.width == 200.0, "deep copy: copy holds new values")
	# 6) StageSnapshot.duplicate_stage 独立舞台
	var st := StageSnapshot.duplicate_stage(src.stage)
	st.layers[0].layer_name = "改名"
	_check(src.stage.layers[0].layer_name == "地面", "deep copy: layers isolated")
	# 7) 保存/加载回环(含 CommandData)
	var ep := EpisodeData.new()
	var sh := ShotData.new()
	sh.shot_name = "分镜 1"
	var mv := CommandData.new()
	mv.command_type = CommandData.TYPE_MOVE_TO
	mv.actor_id = "actor_9"
	mv.start_time = 2.5
	mv.duration = 1.5
	mv.target_position = Vector2(400, 300)
	sh.commands.append(mv)
	ep.shots.append(sh)
	var save_path := "user://test_save.tres"
	var err := ResourceSaver.save(ep, save_path)
	_check(err == OK, "save episode ok")
	var back: EpisodeData = ResourceLoader.load(save_path)
	_check(back != null and back.shots.size() == 1, "load episode ok")
	var back_cmd: CommandData = back.shots[0].commands[0]
	_check(back_cmd.command_type == "move_to" and back_cmd.actor_id == "actor_9", "command roundtrip type+actor")
	_check(back_cmd.start_time == 2.5 and back_cmd.duration == 1.5, "command roundtrip times")
	_check(back_cmd.target_position == Vector2(400, 300), "command roundtrip position")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	# 8) 新指令常量与字段
	_check(CommandData.TYPE_SAY == "say", "TYPE_SAY constant")
	_check(CommandData.TYPE_ATTACK == "attack", "TYPE_ATTACK constant")
	_check(CommandData.TYPE_TAKE_HIT == "take_hit", "TYPE_TAKE_HIT constant")
	_check(CommandData.TYPE_CAMERA_SHAKE == "camera_shake", "TYPE_CAMERA_SHAKE constant")
	_check(CommandData.TYPE_PLAY_SOUND == "play_sound", "TYPE_PLAY_SOUND constant")
	var c4 := CommandData.new()
	c4.command_type = CommandData.TYPE_SAY
	c4.text = "掌柜,住店。"
	c4.actor_id = "a1"
	c4.start_time = 1.0
	c4.duration = 2.5
	var h1 := CommandData.new()
	h1.command_type = CommandData.TYPE_TAKE_HIT
	h1.knockback = 80.0
	var k1 := CommandData.new()
	k1.command_type = CommandData.TYPE_CAMERA_SHAKE
	k1.intensity = 15.0
	var s1 := CommandData.new()
	s1.command_type = CommandData.TYPE_PLAY_SOUND
	s1.sound_name = "打斗音效"
	s1.sound_path = "user://assets/audio/fight.ogg"
	var say_copy: CommandData = c4.duplicate(true)
	_check(say_copy.text == "掌柜,住店。" and say_copy.duration == 2.5, "say fields survive duplicate")
	_check(h1.knockback == 80.0, "knockback field")
	_check(k1.intensity == 15.0, "intensity field")
	_check(s1.sound_name == "打斗音效" and s1.sound_path == "user://assets/audio/fight.ogg", "sound fields")
	if _failures == 0:
		print("PASS: all assertions passed")
		quit()
	else:
		print("FAILED: ", _failures, " assertions failed")
		quit(1)
