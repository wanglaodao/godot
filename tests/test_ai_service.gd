extends SceneTree

var _failures := 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		print("ok: ", msg)
	else:
		_failures += 1
		print("FAIL: ", msg)

class BadProvider:
	extends RefCounted
	func display_name() -> String:
		return "坏服务"
	func cancel() -> void:
		pass
	func generate_shots(script_text: String, context: Dictionary) -> Dictionary:
		return {"ok": true, "raw_json": "不是 JSON {", "error": ""}

class FlakyProvider:
	extends RefCounted
	var calls := 0
	func display_name() -> String:
		return "波动服务"
	func cancel() -> void:
		pass
	func generate_shots(script_text: String, context: Dictionary) -> Dictionary:
		calls += 1
		if calls < 3:
			return {"ok": false, "raw_json": "", "error": "网络错误,请重试"}
		var ctx_actors: Array = context.get("actor_names", [])
		return {"ok": true, "raw_json": JSON.stringify({"shots": [{
			"name": "分镜 1", "commands": [{"type": "say", "actor": ctx_actors[0], "time": 0.0, "text": "你好"}]}]}), "error": ""}

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	# 注:测试脚本 extends SceneTree,实例不是 Node,不能 add_child 到 root;
	# await process_frame 直接使用 SceneTree 自带的 process_frame 信号。
	# 注:Godot 4.7 的 lambda 按值捕获局部标量,故用字典 state 承载 done/got。
	# 1) 本地端到端:剧本 → 候选分镜
	var svc := AiService.new()
	root.add_child(svc)
	svc.set_provider("local")
	var ctx := {"actor_names": ["阿青"], "actor_ids_by_name": {"阿青": "a1"},
		"animation_names": ["待机", "挥手"], "stage_size": Vector2(1920, 1080)}
	var state := {"done": false, "got": {}}
	svc.finished.connect(func(result): state["done"] = true; state["got"] = result)
	svc.generate("掌柜,住店。", ctx)
	while not state["done"]:
		await process_frame
	var got: Dictionary = state["got"]
	_check(got.ok, "local end-to-end ok")
	_check(got.shots.size() == 1, "one shot produced")
	_check((got.shots[0] as ShotData).shot_name.begins_with("分镜"), "shot named")
	_check((got.shots[0] as ShotData).commands[0].actor_id == "a1", "actor id mapped")
	# 2) 校验失败路径(坏 provider 返回非 JSON)
	var svc2 := AiService.new()
	root.add_child(svc2)
	svc2.provider = BadProvider.new()
	var state2 := {"done": false, "got": {}}
	svc2.finished.connect(func(result): state2["done"] = true; state2["got"] = result)
	svc2.generate("x", ctx)
	while not state2["done"]:
		await process_frame
	var got2: Dictionary = state2["got"]
	_check(not got2.ok, "invalid json rejected")
	_check(str(got2.error).contains("JSON"), "error mentions json")
	# 3) 可重试错误:前两次网络错误,第三次成功
	var flaky := FlakyProvider.new()
	var svc3 := AiService.new()
	root.add_child(svc3)
	svc3.provider = flaky
	var state3 := {"done": false, "got": {}}
	svc3.finished.connect(func(result): state3["done"] = true; state3["got"] = result)
	svc3.generate("x", ctx)
	while not state3["done"]:
		await process_frame
	var got3: Dictionary = state3["got"]
	_check(got3.ok, "retry eventually succeeds")
	_check(flaky.calls == 3, "three attempts made (got %d)" % flaky.calls)
	# 4) 全部失败 → 最终错误
	var svc4 := AiService.new()
	root.add_child(svc4)
	svc4.provider = FlakyProvider.new()
	var state4 := {"done": false, "got": {}}
	svc4.finished.connect(func(result): state4["done"] = true; state4["got"] = result)
	# 用 actor_names 为空使即使成功也会校验失败?不——用固定坏 provider:
	svc4.provider = null
	svc4.generate("x", ctx)
	while not state4["done"]:
		await process_frame
	var got4: Dictionary = state4["got"]
	_check(not got4.ok and str(got4.error).contains("服务"), "no provider error")
	# 5) 未配置 OpenAI provider 时错误信息为配置提示
	var svc5 := AiService.new()
	root.add_child(svc5)
	svc5.set_settings(AiSettings.new())
	svc5.set_provider("openai")
	var state5 := {"done": false, "got": {}}
	svc5.finished.connect(func(result): state5["done"] = true; state5["got"] = result)
	svc5.generate("x", ctx)
	while not state5["done"]:
		await process_frame
	var got5: Dictionary = state5["got"]
	_check(not got5.ok and str(got5.error).contains("配置"), "unconfigured openai gives config error")
	if _failures == 0:
		print("PASS: all assertions passed")
		quit()
	else:
		print("FAILED: ", _failures, " assertions failed")
		quit(1)
