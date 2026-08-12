class_name PlaybackController
extends RefCounted

const ANIM_IDLE := "待机"
const ANIM_WALK := "行走"
const ANIM_WAVE := "挥手"
const ANIM_ATTACK := "攻击"
const ANIM_HIT := "受击"

const ATTACK_FORWARD_PEAK := 40.0

## 按 (start_time, creation_index) 稳定排序。
static func sort_commands(commands: Array[CommandData]) -> Array[CommandData]:
	var copy := commands.duplicate()
	copy.sort_custom(func(a: CommandData, b: CommandData) -> bool:
		if a.start_time != b.start_time:
			return a.start_time < b.start_time
		return a.creation_index < b.creation_index
	)
	return copy

## 分镜总时长:取 shot.duration 与最后指令结束时间的较大者。
func get_shot_duration(shot: ShotData) -> float:
	var end := shot.duration
	for cmd in shot.commands:
		end = maxf(end, cmd.start_time + cmd.duration)
	return end

## 计算 time 时刻的舞台演员状态(确定性,仅读 shot 与 time)。
func compute_state(shot: ShotData, time: float) -> Dictionary:
	var actors := {}
	for actor in shot.stage.actors:
		actors[actor.actor_id] = {
			"position": actor.position,
			"flip_h": actor.flip_h,
			"animation": ANIM_IDLE,
			"attack_forward": 0.0,
			"knockback": 0.0,
		}
	var subtitle: Dictionary = {}
	var shake := 0.0
	for cmd in sort_commands(shot.commands):
		var active := time >= cmd.start_time and time < cmd.start_time + cmd.duration
		match cmd.command_type:
			CommandData.TYPE_SAY:
				if active:
					subtitle = {"speaker": cmd.actor_id, "text": cmd.text}
				continue
			CommandData.TYPE_CAMERA_SHAKE:
				if active:
					shake = maxf(shake, cmd.intensity)
				continue
			CommandData.TYPE_PLAY_SOUND:
				continue
		if not actors.has(cmd.actor_id):
			continue
		var state: Dictionary = actors[cmd.actor_id]
		match cmd.command_type:
			CommandData.TYPE_WAIT:
				pass
			CommandData.TYPE_MOVE_TO:
				if time >= cmd.start_time:
					var t := 0.0 if cmd.duration <= 0.0 else clampf((time - cmd.start_time) / cmd.duration, 0.0, 1.0)
					state["position"] = (state["position"] as Vector2).lerp(cmd.target_position, t)
			CommandData.TYPE_FACE:
				if time >= cmd.start_time:
					state["flip_h"] = cmd.flip_h
			CommandData.TYPE_PLAY_ANIMATION:
				if active:
					state["animation"] = cmd.animation_name
			CommandData.TYPE_ATTACK:
				if active:
					var t := (time - cmd.start_time) / cmd.duration
					state["attack_forward"] = _triangle(t, 0.5) * ATTACK_FORWARD_PEAK
					state["animation"] = ANIM_ATTACK
			CommandData.TYPE_TAKE_HIT:
				if active:
					var t := (time - cmd.start_time) / cmd.duration
					state["knockback"] = _triangle(t, 1.0 / 3.0) * cmd.knockback
					state["animation"] = ANIM_HIT
	return {"actors": actors, "subtitle": subtitle if not subtitle.is_empty() else null, "shake": shake}

## 三角波:t 在 [0,1] 内,0→1 线性升至 peak_at 处再线性回到 0(peak_at 须在 (0,1) 内)。
static func _triangle(t: float, peak_at: float) -> float:
	if t <= peak_at:
		return t / peak_at
	return maxf(0.0, 1.0 - (t - peak_at) / (1.0 - peak_at))

## 固定种子确定性震动偏移:同一 (seed_value, intensity, time) 恒相同。
func shake_offset(seed_value: int, intensity: float, time: float) -> Vector2:
	var nx := sin(float(seed_value) * 12.9898 + time * 78.233)
	var ny := cos(float(seed_value) * 78.233 + time * 12.9898)
	return Vector2(nx, ny) * intensity

## 内置动作的可视化参数(scale/rotation),时间结束或未播放时恢复恒等。
func animation_visual(animation: String, time_in_animation: float, base_scale: Vector2, base_rotation: float) -> Dictionary:
	match animation:
		ANIM_WALK:
			var pulse := 1.0 + 0.03 * sin(time_in_animation * TAU * 2.0)
			return {"scale": base_scale * Vector2(pulse, 1.0), "rotation": base_rotation}
		ANIM_WAVE:
			return {"scale": base_scale, "rotation": base_rotation + 0.262 * sin(time_in_animation * TAU * 2.0)}
		ANIM_ATTACK:
			var swing := sin(time_in_animation * TAU * 4.0)
			return {"scale": base_scale * Vector2(1.0 + 0.05 * swing, 1.0), "rotation": base_rotation + 0.35 * swing}
		ANIM_HIT:
			var jitter := sin(time_in_animation * TAU * 6.0)
			return {"scale": base_scale, "rotation": base_rotation + 0.17 * jitter}
		_:
			return {"scale": base_scale, "rotation": base_rotation}
