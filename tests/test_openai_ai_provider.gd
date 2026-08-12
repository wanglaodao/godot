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
	# 1) 未配置 → 立即错误(不发起网络)
	var prov := OpenAiProvider.new()
	_check(prov.display_name() == "在线 AI(OpenAI 兼容)", "display name")
	var s := AiSettings.new()
	prov.setup(s)
	var r: Dictionary = await prov.generate_shots("掌柜,住店。", {"actor_names": ["阿青"]})
	_check(not r.ok, "unconfigured rejected")
	_check(r.error.contains("配置"), "error mentions config")
	# 2) 配置后构造 prompt
	s.base_url = "https://example.com/v1"
	s.api_key = "sk-x"
	s.model = "m"
	var prompt := OpenAiProvider.build_prompt("掌柜,住店。", {
		"actor_names": ["阿青", "掌柜"],
		"animation_names": ["待机", "挥手"],
	})
	_check(prompt.contains("掌柜,住店。"), "prompt contains script")
	_check(prompt.contains("阿青") and prompt.contains("掌柜"), "prompt lists actors")
	_check(prompt.contains("待机") and prompt.contains("挥手"), "prompt lists animations")
	_check(prompt.contains("move_to") and prompt.contains("say"), "prompt lists command types")
	_check(prompt.contains("JSON"), "prompt demands JSON")
	_check(prompt.contains("待机"), "prompt mentions only JSON output")
	# 3) URL 构造
	var url := OpenAiProvider.build_url("https://example.com/v1/")
	_check(url == "https://example.com/v1/chat/completions", "url build")
	var url2 := OpenAiProvider.build_url("https://example.com/v1")
	_check(url2 == "https://example.com/v1/chat/completions", "url build no trailing slash")
	if _failures == 0:
		print("PASS: all assertions passed")
		quit()
	else:
		print("FAILED: ", _failures, " assertions failed")
		quit(1)
