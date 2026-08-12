class_name AiSettings
extends RefCounted

## AI 服务本机设置( ):服务地址、模型名、API 密钥。
## 保存在 user://ai_settings.cfg —— Windows 下为
## %APPDATA%\Godot\app_userdata\manju-director\,位于项目目录之外,
## 天然不进入 Git 仓库。密钥不得写入 res:// 下的任何文件。
const SETTINGS_PATH := "user://ai_settings.cfg"
const DEFAULT_BASE_URL := "https://api.openai.com/v1"

var base_url: String = DEFAULT_BASE_URL
var model: String = ""
var api_key: String = ""


func load() -> void:
	base_url = DEFAULT_BASE_URL
	model = ""
	api_key = ""
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	base_url = cfg.get_value("ai", "base_url", DEFAULT_BASE_URL)
	model = cfg.get_value("ai", "model", "")
	api_key = cfg.get_value("ai", "api_key", "")


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("ai", "base_url", base_url)
	cfg.set_value("ai", "model", model)
	cfg.set_value("ai", "api_key", api_key)
	DirAccess.make_dir_recursive_absolute("user://")
	cfg.save(SETTINGS_PATH)


func clear() -> void:
	base_url = DEFAULT_BASE_URL
	model = ""
	api_key = ""
	if FileAccess.file_exists(SETTINGS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))


func is_configured() -> bool:
	return not base_url.is_empty() and not api_key.is_empty()
