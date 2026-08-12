class_name OpenAiProvider
extends Node

## 在线 AI Provider( ):调用 OpenAI 兼容的
## /chat/completions 接口把剧本拆解为分镜 JSON。
## 鸭子类型实现 AiProvider 接口:generate_shots / cancel / display_name。
## 每次 generate 创建独立的 HTTPRequest 子节点,避免重试间复用竞态。

const REQUEST_TIMEOUT := 30.0

var _settings: AiSettings
var _http: HTTPRequest
var cancelled := false


func display_name() -> String:
	return "在线 AI(OpenAI 兼容)"


func setup(settings: AiSettings) -> void:
	_settings = settings


func cancel() -> void:
	cancelled = true
	if _http != null and is_instance_valid(_http):
		_http.cancel_request()


static func build_url(base_url: String) -> String:
	return base_url.trim_suffix("/") + "/chat/completions"


static func build_prompt(script_text: String, context: Dictionary) -> String:
	var actor_names: Array = context.get("actor_names", [])
	var animation_names: Array = context.get("animation_names", [])
	var lines := PackedStringArray()
	lines.append("你是漫剧导演助理。请把下面的剧本拆解为分镜列表,只输出 JSON,不要任何其他文字。")
	lines.append("")
	lines.append("剧本:")
	lines.append(script_text)
	lines.append("")
	lines.append("可用演员: %s" % "、".join(PackedStringArray(actor_names)))
	lines.append("可用动画: %s" % "、".join(PackedStringArray(animation_names)))
	lines.append("指令白名单: %s" % ", ".join(ScriptValidator.TYPE_WHITELIST))
	lines.append("输出格式:只输出 JSON,结构为 {\"shots\": [{\"name\": \"分镜 1\", \"duration\": 10, \"commands\": [{\"type\": \"say\", \"actor\": \"演员名\", \"time\": 0.0, \"duration\": 2.0, \"text\": \"台词\"}]}]}")
	lines.append("要求:演员名和动画名必须来自上面列出的名字;指令类型必须来自白名单;不要输出 JSON 以外的任何内容。")
	return "\n".join(lines)


func generate_shots(script_text: String, context: Dictionary) -> Dictionary:
	if _settings == null or not _settings.is_configured():
		return {"ok": false, "raw_json": "", "error": "尚未配置服务地址和 API 密钥,请在设置中填写"}
	cancelled = false
	var prompt := build_prompt(script_text, context)
	_http = HTTPRequest.new()
	add_child(_http)
	_http.timeout = REQUEST_TIMEOUT
	var headers := PackedStringArray([
		"Content-Type: application/json",
		"Authorization: Bearer " + _settings.api_key,
	])
	var body := JSON.stringify({
		"model": _settings.model,
		"messages": [{"role": "user", "content": prompt}],
		"temperature": 0.2,
	})
	var err := _http.request_raw(build_url(_settings.base_url), headers,
		HTTPClient.METHOD_POST, body.to_utf8_buffer())
	if err != OK:
		_http.queue_free()
		_http = null
		return {"ok": false, "raw_json": "", "error": "网络错误或请求超时,请检查网络与服务地址"}
	var result: Array = await _http.request_completed
	_http.queue_free()
	_http = null
	if cancelled:
		return {"ok": false, "raw_json": "", "error": "已取消"}
	var req_result: Error = result[0]
	var response_code: int = result[1]
	var response_body: PackedByteArray = result[3]
	if req_result != OK:
		return {"ok": false, "raw_json": "", "error": "网络错误或请求超时,请检查网络与服务地址"}
	if response_code != 200:
		var status_error := ""
		match response_code:
			401:
				status_error = "API 密钥无效或未授权"
			404:
				status_error = "服务地址或模型名错误"
			429:
				status_error = "请求过于频繁,请稍后重试"
			_:
				status_error = "服务返回错误码 %d" % response_code
		return {"ok": false, "raw_json": "", "error": status_error}
	var body_str := response_body.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(body_str)
	if not (parsed is Dictionary):
		return {"ok": false, "raw_json": "", "error": "服务返回格式异常,请重试"}
	var root: Dictionary = parsed
	if not root.has("choices") or not (root["choices"] is Array) or (root["choices"] as Array).is_empty():
		return {"ok": false, "raw_json": "", "error": "服务返回格式异常,请重试"}
	var choices: Array = root["choices"]
	if not (choices[0] is Dictionary) or not (choices[0].get("message") is Dictionary):
		return {"ok": false, "raw_json": "", "error": "服务返回格式异常,请重试"}
	var content: Variant = choices[0]["message"].get("content")
	if content == null or typeof(content) != TYPE_STRING or (content as String).is_empty():
		return {"ok": false, "raw_json": "", "error": "服务返回格式异常,请重试"}
	return {"ok": true, "raw_json": (content as String).strip_edges(), "error": ""}
