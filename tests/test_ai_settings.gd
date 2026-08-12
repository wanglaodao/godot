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
	# 1) 默认值
	var s := AiSettings.new()
	_check(s.base_url == "https://api.openai.com/v1", "default base url")
	_check(s.model == "" and s.api_key == "", "default model/key empty")
	_check(not s.is_configured(), "not configured by default")
	# 2) 保存/加载回环
	s.base_url = "https://example.com/v1"
	s.model = "my-model"
	s.api_key = "sk-test-123"
	s.save()
	var s2 := AiSettings.new()
	s2.load()
	_check(s2.base_url == "https://example.com/v1", "base url roundtrip")
	_check(s2.model == "my-model", "model roundtrip")
	_check(s2.api_key == "sk-test-123", "api key roundtrip")
	_check(s2.is_configured(), "configured after load")
	# 3) 密钥文件位置:必须在项目目录(res://)之外
	var abs := ProjectSettings.globalize_path(AiSettings.SETTINGS_PATH)
	_check(not abs.begins_with(ProjectSettings.globalize_path("res://")),
		"settings file outside project dir (got %s)" % abs)
	# 4) 清空
	s2.clear()
	var s3 := AiSettings.new()
	s3.load()
	_check(s3.api_key == "", "clear empties api key")
	_check(s3.base_url == "https://api.openai.com/v1", "clear restores default base url")
	_check(not FileAccess.file_exists(AiSettings.SETTINGS_PATH), "clear deletes config file")
	if _failures == 0:
		print("PASS: all assertions passed")
		quit()
	else:
		print("FAILED: ", _failures, " assertions failed")
		quit(1)
