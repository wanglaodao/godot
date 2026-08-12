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
	var p := FakeAiProvider.new()
	_check(p.display_name() == "本地演示", "display name")
	# 1) 无演员 → 错误
	var ctx := {"actor_names": [], "animation_names": ["待机", "挥手"], "stage_size": Vector2(1920, 1080)}
	var r1 := p.generate_shots("掌柜,住店。", ctx)
	_check(not r1.ok, "no actors rejected")
	_check(r1.error.contains("演员"), "error mentions actors")
	# 2) 正常生成:raw_json 可解析且含 shots
	var ctx2 := {"actor_names": ["阿青", "掌柜"], "animation_names": ["待机", "挥手"], "stage_size": Vector2(1920, 1080)}
	var r2 := p.generate_shots("掌柜,住店。天色已晚。", ctx2)
	_check(r2.ok, "generation ok")
	var parsed = JSON.parse_string(r2.raw_json)
	_check(parsed is Dictionary and parsed.has("shots"), "raw json parses with shots")
	var shots: Array = parsed["shots"]
	_check(shots.size() == 2, "two sentences -> two shots (got %d)" % shots.size())
	var first: Dictionary = shots[0]
	_check(first.has("name") and str(first["name"]).begins_with("分镜"), "shot has name")
	_check(first.has("duration") and float(first["duration"]) > 0.0, "shot has positive duration")
	var cmds: Array = first["commands"]
	_check(cmds.size() >= 4, "shot has say/wait/move/anim commands (got %d)" % cmds.size())
	_check(cmds[0]["type"] == "say", "first command is say")
	_check(cmds[0]["actor"] == "阿青", "speaker alternates (first = 阿青)")
	_check(cmds[0]["text"] == "掌柜,住店。", "say text matches sentence")
	_check(cmds[1]["type"] == "wait", "second command is wait")
	# 3) 说话者轮流:第二个分镜说话者为 掌柜
	var second: Dictionary = shots[1]
	_check(second["commands"][0]["actor"] == "掌柜", "speaker alternates (second = 掌柜)")
	# 4) 时间不越界:每条指令 time+duration <= shot duration
	var within := true
	for shot in shots:
		var d: float = float(shot["duration"])
		for cmd in shot["commands"]:
			var end: float = float(cmd.get("time", 0.0)) + float(cmd.get("duration", 0.0))
			if end > d + 1e-6:
				within = false
	_check(within, "all commands within shot duration")
	# 5) 空剧本 → 错误
	var r3 := p.generate_shots("  \n  ", ctx2)
	_check(not r3.ok and r3.error.contains("剧本"), "empty script rejected")
	# 6) 超过 5 句只取前 5 分镜
	var long_script := "一。二。三。四。五。六。七。"
	var r4 := p.generate_shots(long_script, ctx2)
	var parsed4 = JSON.parse_string(r4.raw_json)
	_check((parsed4["shots"] as Array).size() == 5, "max 5 shots (got %d)" % (parsed4["shots"] as Array).size())
	# 7) cancel 标志
	p.cancel()
	var r5 := p.generate_shots("掌柜,住店。", ctx2)
	_check(not r5.ok and r5.error.contains("取消"), "cancelled provider rejects")
	if _failures == 0:
		print("PASS: all assertions passed")
		quit()
	else:
		print("FAILED: ", _failures, " assertions failed")
		quit(1)
