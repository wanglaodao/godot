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
	var ctx := {
		"actor_names": ["阿青", "掌柜"],
		"actor_ids_by_name": {"阿青": "a1", "掌柜": "a2"},
		"animation_names": ["待机", "行走", "挥手", "攻击", "受击"],
		"stage_size": Vector2(1920, 1080),
		"shot_duration_limit": 10.0,
	}
	# 1) 合法 JSON → 候选分镜
	var good := JSON.stringify({"shots": [{
		"name": "客栈相遇", "duration": 6.0,
		"commands": [
			{"type": "move_to", "actor": "阿青", "time": 0.0, "duration": 1.5, "position": [420, 360]},
			{"type": "say", "actor": "阿青", "time": 1.5, "text": "掌柜,住店。"},
			{"type": "play_animation", "actor": "掌柜", "time": 3.0, "animation": "挥手"},
			{"type": "camera_shake", "time": 4.0, "intensity": 15.0},
			{"type": "play_sound", "time": 4.5, "sound_name": "打斗音效"},
		]}]})
	var r1 := ScriptValidator.validate(good, ctx)
	_check(r1.ok, "valid json accepted")
	_check(r1.shots.size() == 1, "one shot produced")
	var shot: ShotData = r1.shots[0]
	_check(shot.shot_name == "客栈相遇", "shot name")
	_check(shot.duration == 6.0, "shot duration from json")
	_check(shot.commands.size() == 5, "five commands")
	_check(shot.commands[0].command_type == CommandData.TYPE_MOVE_TO, "move_to type")
	_check(shot.commands[0].target_position == Vector2(420, 360), "move_to position")
	_check(shot.commands[0].actor_id == "a1", "actor name mapped to id")
	_check(shot.commands[1].text == "掌柜,住店。", "say text")
	_check(shot.commands[2].animation_name == "挥手", "animation name")
	_check(shot.commands[3].intensity == 15.0, "shake intensity")
	_check(shot.commands[4].sound_name == "打斗音效", "sound name")
	# 2) 旁白 say(无 actor)
	var narrator := JSON.stringify({"shots": [{"name": "旁白", "commands": [
		{"type": "say", "time": 0.0, "text": "旁白内容"}]}]})
	var r2 := ScriptValidator.validate(narrator, ctx)
	_check(r2.ok, "narrator say accepted")
	_check(r2.shots[0].commands[0].actor_id == "", "narrator actor id empty")
	# 3) 非法类型拒绝
	var bad_type := JSON.stringify({"shots": [{"name": "s", "commands": [
		{"type": "fly", "time": 0.0}]}]})
	var r3 := ScriptValidator.validate(bad_type, ctx)
	_check(not r3.ok, "unknown type rejected")
	_check(r3.errors[0].contains("fly"), "error names the bad type")
	# 4) 负数时间拒绝
	var neg := JSON.stringify({"shots": [{"name": "s", "commands": [
		{"type": "wait", "time": -1.0}]}]})
	var r4 := ScriptValidator.validate(neg, ctx)
	_check(not r4.ok and r4.errors[0].contains("负数"), "negative time rejected")
	# 5) 超出分镜时长拒绝(time > duration)
	var over := JSON.stringify({"shots": [{"name": "s", "duration": 2.0, "commands": [
		{"type": "wait", "time": 3.0}]}]})
	var r5 := ScriptValidator.validate(over, ctx)
	_check(not r5.ok and r5.errors[0].contains("超出"), "time beyond shot rejected")
	# 6) 未知角色拒绝
	var bad_actor := JSON.stringify({"shots": [{"name": "s", "commands": [
		{"type": "say", "actor": "路人甲", "time": 0.0, "text": "你好"}]}]})
	var r6 := ScriptValidator.validate(bad_actor, ctx)
	_check(not r6.ok and r6.errors[0].contains("路人甲"), "unknown actor rejected")
	# 7) 未知动画拒绝
	var bad_anim := JSON.stringify({"shots": [{"name": "s", "commands": [
		{"type": "play_animation", "actor": "阿青", "time": 0.0, "animation": "起飞"}]}]})
	var r7 := ScriptValidator.validate(bad_anim, ctx)
	_check(not r7.ok and r7.errors[0].contains("起飞"), "unknown animation rejected")
	# 8) say 缺 text 拒绝
	var no_text := JSON.stringify({"shots": [{"name": "s", "commands": [
		{"type": "say", "actor": "阿青", "time": 0.0}]}]})
	var r8 := ScriptValidator.validate(no_text, ctx)
	_check(not r8.ok and r8.errors[0].contains("台词"), "say without text rejected")
	# 9) move_to position 非数组拒绝
	var bad_pos := JSON.stringify({"shots": [{"name": "s", "commands": [
		{"type": "move_to", "actor": "阿青", "time": 0.0, "position": "中心"}]}]})
	var r9 := ScriptValidator.validate(bad_pos, ctx)
	_check(not r9.ok and r9.errors[0].contains("位置"), "bad position rejected")
	# 10) 非 JSON 拒绝
	var r10 := ScriptValidator.validate("这不是 json{", ctx)
	_check(not r10.ok and r10.errors[0].contains("JSON"), "non-json rejected")
	# 11) 多条错误全部收集(第 1 条 wait 负时间 + 第 2 条 say 未知角色)
	var multi := JSON.stringify({"shots": [{"name": "s1", "commands": [
		{"type": "wait", "time": -1.0}]}, {"name": "s2", "commands": [
		{"type": "say", "actor": "路人", "time": 0.0, "text": "x"}]}]})
	var r11 := ScriptValidator.validate(multi, ctx)
	_check(not r11.ok and r11.errors.size() == 2, "all errors collected (got %d)" % r11.errors.size())
	_check(r11.errors[0].contains("第 1 个分镜") and r11.errors[1].contains("第 2 个分镜"), "errors reference shot numbers")
	# 12) creation_index 按序
	var idx := JSON.stringify({"shots": [{"name": "s1", "commands": [
		{"type": "wait", "time": 0.0}]}, {"name": "s2", "commands": [
		{"type": "wait", "time": 0.0}]}]})
	var r12 := ScriptValidator.validate(idx, ctx)
	_check(r12.shots[0].commands[0].creation_index == 0 and r12.shots[1].commands[0].creation_index == 0,
		"creation index resets per shot")
	# 13) 分镜时长缺省 = limit
	var nodur := JSON.stringify({"shots": [{"name": "s", "commands": [
		{"type": "wait", "time": 0.0}]}]})
	var r13 := ScriptValidator.validate(nodur, ctx)
	_check(r13.ok and r13.shots[0].duration == 10.0, "default shot duration 10")
	# 14) 空 shots 数组拒绝
	var empty := JSON.stringify({"shots": []})
	var r14 := ScriptValidator.validate(empty, ctx)
	_check(not r14.ok, "empty shots rejected")
	_check(r14.shots.is_empty(), "no shots produced on empty")
	_check(r14.errors.size() == 1 and r14.errors[0].contains("AI 没有生成任何分镜"), "empty shots error message")
	if _failures == 0:
		print("PASS: all assertions passed")
		quit()
	else:
		print("FAILED: ", _failures, " assertions failed")
		quit(1)
