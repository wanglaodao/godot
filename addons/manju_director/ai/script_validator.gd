class_name ScriptValidator
extends RefCounted

## AI 剧本拆解校验器( ):把 AI 返回的 JSON 文本校验后转换为候选
## ShotData 列表。执行指令白名单、字段类型、时间范围、角色名称、动画名称校验,
## 错误全部简体中文并整体拒绝(不部分接受),失败时 shots 返回空数组。
## context 键:actor_names / actor_ids_by_name / animation_names / stage_size /
## shot_duration_limit(可选,默认 10.0)。

const TYPE_WHITELIST := [
	"wait", "move_to", "face", "play_animation", "say",
	"attack", "take_hit", "camera_shake", "play_sound",
]
const ACTOR_REQUIRED_TYPES := [
	"move_to", "face", "play_animation", "say", "attack", "take_hit",
]
const DEFAULT_SHOT_DURATION := 10.0


static func validate(raw_json: String, context: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var parsed: Variant = JSON.parse_string(raw_json)
	if parsed == null or not (parsed is Dictionary):
		return {"ok": false, "shots": [], "errors": ["AI 返回内容不是有效 JSON,请重试"]}
	var root: Dictionary = parsed
	if not root.has("shots") or not (root["shots"] is Array):
		return {"ok": false, "shots": [], "errors": ["AI 返回内容不是有效 JSON,请重试"]}
	var limit := float(context.get("shot_duration_limit", DEFAULT_SHOT_DURATION))
	var actor_names: Array = context.get("actor_names", [])
	var actor_ids: Dictionary = context.get("actor_ids_by_name", {})
	var anim_names: Array = context.get("animation_names", [])
	var shots_json: Array = root["shots"]
	if shots_json.is_empty():
		return {"ok": false, "shots": [], "errors": ["AI 没有生成任何分镜,请重试"]}
	var shots: Array[ShotData] = []
	for i in shots_json.size():
		var shot_data := _build_shot(shots_json[i], i, limit, actor_names, actor_ids, anim_names, errors)
		if shot_data != null:
			shots.append(shot_data)
	if errors.size() > 0:
		return {"ok": false, "shots": [], "errors": errors}
	return {"ok": true, "shots": shots, "errors": []}


static func _build_shot(
	raw: Variant,
	shot_index: int,
	limit: float,
	actor_names: Array,
	actor_ids: Dictionary,
	anim_names: Array,
	errors: Array[String],
) -> ShotData:
	var shot_no := shot_index + 1
	if not (raw is Dictionary):
		errors.append("第 %d 个分镜:不是有效对象" % shot_no)
		return null
	var raw_shot: Dictionary = raw
	var duration := limit
	if raw_shot.has("duration"):
		var raw_duration: Variant = raw_shot["duration"]
		if not _is_number(raw_duration) or raw_duration <= 0:
			errors.append("第 %d 个分镜:时长必须为大于 0 的数字" % shot_no)
			duration = limit
		else:
			duration = float(raw_duration)
	var shot_name := "分镜 %d" % shot_no
	if raw_shot.has("name"):
		if typeof(raw_shot["name"]) == TYPE_STRING:
			shot_name = raw_shot["name"]
		else:
			errors.append("第 %d 个分镜:名称必须为字符串" % shot_no)
	var shot := ShotData.new()
	shot.shot_name = shot_name
	shot.duration = duration
	if raw_shot.has("commands"):
		if not (raw_shot["commands"] is Array):
			errors.append("第 %d 个分镜:指令列表必须为数组" % shot_no)
		else:
			var cmds_json: Array = raw_shot["commands"]
			for j in cmds_json.size():
				var cmd := _build_command(cmds_json[j], shot_index, j, duration, actor_names, actor_ids, anim_names, errors)
				if cmd != null:
					shot.commands.append(cmd)
	return shot


static func _build_command(
	raw: Variant,
	shot_index: int,
	cmd_index: int,
	shot_duration: float,
	actor_names: Array,
	actor_ids: Dictionary,
	anim_names: Array,
	errors: Array[String],
) -> CommandData:
	var prefix := "第 %d 个分镜第 %d 条指令:" % [shot_index + 1, cmd_index + 1]
	if not (raw is Dictionary):
		errors.append(prefix + "指令不是有效对象")
		return null
	var raw_cmd: Dictionary = raw
	var cmd := CommandData.new()
	cmd.creation_index = cmd_index
	if not raw_cmd.has("type") or typeof(raw_cmd["type"]) != TYPE_STRING:
		errors.append(prefix + "缺少指令类型 type")
		return null
	var cmd_type: String = raw_cmd["type"]
	if not TYPE_WHITELIST.has(cmd_type):
		errors.append(prefix + "未知指令类型「%s」,请使用白名单内的指令" % cmd_type)
		return null
	cmd.command_type = cmd_type
	var start_time := 0.0
	if raw_cmd.has("time"):
		if not _is_number(raw_cmd["time"]) or raw_cmd["time"] < 0:
			errors.append(prefix + "指令开始时间不能为负数")
		else:
			start_time = float(raw_cmd["time"])
	else:
		errors.append(prefix + "缺少指令开始时间 time")
	cmd.start_time = start_time
	if raw_cmd.has("duration"):
		if not _is_number(raw_cmd["duration"]) or raw_cmd["duration"] < 0:
			errors.append(prefix + "指令时长不能为负数")
		else:
			cmd.duration = float(raw_cmd["duration"])
	if start_time > shot_duration:
		errors.append(prefix + "指令开始时间 %.1f 超出分镜时长 %.1f" % [start_time, shot_duration])
	if ACTOR_REQUIRED_TYPES.has(cmd_type):
		if raw_cmd.has("actor"):
			if typeof(raw_cmd["actor"]) != TYPE_STRING:
				errors.append(prefix + "角色名称必须为字符串")
			elif not actor_names.has(raw_cmd["actor"]):
				errors.append(prefix + "未知角色「%s」,素材库中不存在" % raw_cmd["actor"])
			else:
				cmd.actor_id = str(actor_ids.get(raw_cmd["actor"], ""))
		elif cmd_type == "say":
			cmd.actor_id = ""
		else:
			errors.append(prefix + "该指令类型必须指定 actor")
	match cmd_type:
		"say":
			if not raw_cmd.has("text") or typeof(raw_cmd["text"]) != TYPE_STRING or (raw_cmd["text"] as String).is_empty():
				errors.append(prefix + "台词 text 必须为非空字符串")
			else:
				cmd.text = raw_cmd["text"]
		"move_to", "face":
			if raw_cmd.has("position"):
				var pos: Variant = raw_cmd["position"]
				if not (pos is Array) or pos.size() != 2 or not _is_number(pos[0]) or not _is_number(pos[1]):
					errors.append(prefix + "位置 position 必须是包含两个数字的数组 [x, y]")
				else:
					cmd.target_position = Vector2(float(pos[0]), float(pos[1]))
			elif cmd_type == "move_to":
				errors.append(prefix + "缺少位置 position,必须是包含两个数字的数组 [x, y]")
		"play_animation":
			if not raw_cmd.has("animation") or typeof(raw_cmd["animation"]) != TYPE_STRING:
				errors.append(prefix + "缺少动画名称 animation")
			elif not anim_names.has(raw_cmd["animation"]):
				errors.append(prefix + "未知动画「%s」,不在动画白名单中" % raw_cmd["animation"])
			else:
				cmd.animation_name = raw_cmd["animation"]
		"take_hit":
			if raw_cmd.has("knockback"):
				if not _is_number(raw_cmd["knockback"]) or raw_cmd["knockback"] <= 0:
					errors.append(prefix + "击退力度 knockback 必须为大于 0 的数字")
				else:
					cmd.knockback = float(raw_cmd["knockback"])
		"camera_shake":
			if raw_cmd.has("intensity"):
				if not _is_number(raw_cmd["intensity"]) or raw_cmd["intensity"] <= 0:
					errors.append(prefix + "震动强度 intensity 必须为大于 0 的数字")
				else:
					cmd.intensity = float(raw_cmd["intensity"])
		"play_sound":
			if raw_cmd.has("sound_name"):
				if typeof(raw_cmd["sound_name"]) != TYPE_STRING:
					errors.append(prefix + "音效名称 sound_name 必须为字符串")
				else:
					cmd.sound_name = raw_cmd["sound_name"]
	return cmd


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
