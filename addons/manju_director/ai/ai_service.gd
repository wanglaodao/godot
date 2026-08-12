class_name AiService
extends Node

## AI 生成服务( ):统一入口,管理本地/在线 provider、
## 重试与校验,输出最终结果。provider 声明为 Object 以同时容纳
## RefCounted(FakeAiProvider)与 Node(OpenAiProvider)两类实例。

const MAX_ATTEMPTS := 3
const RETRYABLE_ERROR_MARKERS := ["网络", "超时", "重试", "格式", "错误码", "繁忙"]

signal finished(result: Dictionary)

var settings: AiSettings
var provider: Object


func set_settings(s: AiSettings) -> void:
	settings = s


func set_provider(provider_type: String) -> void:
	_release_provider()
	provider = null
	match provider_type:
		"local":
			provider = FakeAiProvider.new()
		"openai":
			var p := OpenAiProvider.new()
			add_child(p)
			if settings != null:
				p.setup(settings)
			provider = p


func generate(script_text: String, context: Dictionary) -> void:
	if provider == null:
		finished.emit(_result(false, [], "", "请先选择 AI 服务"))
		return
	var last_error := ""
	for attempt in MAX_ATTEMPTS:
		var r: Dictionary = await provider.generate_shots(script_text, context)
		if r.get("ok", false):
			var validated := ScriptValidator.validate(str(r.get("raw_json", "")), context)
			finished.emit(_result(validated.get("ok", false),
				validated.get("shots", []),
				str(r.get("raw_json", "")),
				_join_errors(validated.get("errors", []))))
			return
		last_error = str(r.get("error", "生成失败"))
		if _is_retryable(last_error) and attempt < MAX_ATTEMPTS - 1:
			await get_tree().process_frame
			continue
		break
	finished.emit(_result(false, [], "", "生成失败:" + last_error))


func cancel() -> void:
	if provider != null and provider.has_method("cancel"):
		provider.cancel()


func _is_retryable(error: String) -> bool:
	for marker in RETRYABLE_ERROR_MARKERS:
		if error.contains(marker):
			return true
	return false


func _join_errors(errors: Array) -> String:
	return "；".join(errors)


func _result(ok: bool, shots: Array, raw_json: String, error: String) -> Dictionary:
	return {"ok": ok, "shots": shots, "raw_json": raw_json, "error": error}


func _release_provider() -> void:
	if provider == null:
		return
	if provider is Node:
		var node := provider as Node
		if is_instance_valid(node):
			node.queue_free()
