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
	var ctl := PlaybackController.new()
	# 1) 无指令分镜:演员保持初始状态
	var shot := ShotData.new()
	var act := ActorInstanceData.new()
	act.actor_id = "a1"
	act.position = Vector2(100, 200)
	act.flip_h = true
	shot.stage.actors.append(act)
	var st := ctl.compute_state(shot, 0.0)
	_check(st.actors.has("a1"), "no-command state has actor")
	_check(st.actors["a1"].position == Vector2(100, 200), "no-command keeps position")
	_check(st.actors["a1"].flip_h == true, "no-command keeps flip")
	_check(st.actors["a1"].animation == PlaybackController.ANIM_IDLE, "no-command animation idle")
	var st5 := ctl.compute_state(shot, 5.0)
	_check(st5.actors["a1"].position == Vector2(100, 200), "later time still initial pos")
	# 2) move_to 线性插值:0 秒起点,2 秒终点,1 秒中点
	var mv := CommandData.new()
	mv.command_type = CommandData.TYPE_MOVE_TO
	mv.actor_id = "a1"
	mv.start_time = 0.0
	mv.duration = 2.0
	mv.target_position = Vector2(500, 300)
	shot.commands.append(mv)
	var t0 := ctl.compute_state(shot, 0.0)
	_check(t0.actors["a1"].position == Vector2(100, 200), "move start at initial")
	var t1 := ctl.compute_state(shot, 1.0)
	_check(t1.actors["a1"].position == Vector2(300, 250), "move midpoint interpolated")
	var t2 := ctl.compute_state(shot, 2.0)
	_check(t2.actors["a1"].position == Vector2(500, 300), "move end at target")
	var t3 := ctl.compute_state(shot, 3.0)
	_check(t3.actors["a1"].position == Vector2(500, 300), "move holds after end")
	# 3) face:开始时更新翻转
	var fc := CommandData.new()
	fc.command_type = CommandData.TYPE_FACE
	fc.actor_id = "a1"
	fc.start_time = 0.5
	fc.flip_h = false
	shot.commands.append(fc)
	var f0 := ctl.compute_state(shot, 0.0)
	_check(f0.actors["a1"].flip_h == true, "face before start keeps flip")
	var f1 := ctl.compute_state(shot, 0.5)
	_check(f1.actors["a1"].flip_h == false, "face applies at start")
	# 4) play_animation:待机/行走/挥手,结束恢复
	var wa := CommandData.new()
	wa.command_type = CommandData.TYPE_PLAY_ANIMATION
	wa.actor_id = "a1"
	wa.start_time = 4.0
	wa.duration = 1.0
	wa.animation_name = PlaybackController.ANIM_WAVE
	shot.commands.append(wa)
	var w0 := ctl.compute_state(shot, 4.5)
	_check(w0.actors["a1"].animation == PlaybackController.ANIM_WAVE, "wave active in window")
	var w1 := ctl.compute_state(shot, 5.0)
	_check(w1.actors["a1"].animation == PlaybackController.ANIM_IDLE, "wave ends restores idle")
	# 5) 确定性:同一时间点两次调用结果一致
	var r1 := ctl.compute_state(shot, 1.0)
	var r2 := ctl.compute_state(shot, 1.0)
	_check(r1.actors["a1"].position == r2.actors["a1"].position and r1.actors["a1"].flip_h == r2.actors["a1"].flip_h, "deterministic same-time state")
	# 6) 排序稳定性
	var c1 := CommandData.new(); c1.command_type = CommandData.TYPE_WAIT; c1.start_time = 1.0; c1.creation_index = 0
	var c2 := CommandData.new(); c2.command_type = CommandData.TYPE_WAIT; c2.start_time = 1.0; c2.creation_index = 1
	var sorted := PlaybackController.sort_commands([c2, c1])
	_check(sorted[0].creation_index == 0 and sorted[1].creation_index == 1, "sort stable by creation_index")
	# 7) 时长 = max(shot.duration, 最后指令结束)
	var d1 := CommandData.new(); d1.start_time = 3.0; d1.duration = 5.0
	shot.duration = 5.0
	shot.commands.append(d1)
	_check(ctl.get_shot_duration(shot) == 8.0, "duration extends to last command end")
	# 8) 视觉:挥手旋转随动画时间变化,待机恒等
	var vis0 := ctl.animation_visual(PlaybackController.ANIM_IDLE, 0.0, Vector2.ONE, 0.0)
	_check(vis0.rotation == 0.0 and vis0.scale == Vector2.ONE, "idle visual identity")
	var visA := ctl.animation_visual(PlaybackController.ANIM_WAVE, 0.0, Vector2.ONE, 0.0)
	var visB := ctl.animation_visual(PlaybackController.ANIM_WAVE, 0.25, Vector2.ONE, 0.0)
	_check(visA.rotation != visB.rotation, "wave rotation varies over time")
	_check(visA.rotation <= 0.262 and visA.rotation >= -0.262 and visB.rotation <= 0.262 and visB.rotation >= -0.262, "wave rotation within +/-15deg")
	# 9) say 字幕:窗口内显示,窗口外 null;旁白 speaker 为空
	var shot2 := ShotData.new()
	var act2 := ActorInstanceData.new()
	act2.actor_id = "b1"
	act2.position = Vector2(200, 200)
	shot2.stage.actors.append(act2)
	var say_cmd := CommandData.new()
	say_cmd.command_type = CommandData.TYPE_SAY
	say_cmd.actor_id = "b1"
	say_cmd.text = "掌柜,住店。"
	say_cmd.start_time = 1.0
	say_cmd.duration = 2.0
	shot2.commands.append(say_cmd)
	var st_s0 := ctl.compute_state(shot2, 0.5)
	_check(st_s0.subtitle == null, "subtitle null before window")
	var st_s1 := ctl.compute_state(shot2, 1.5)
	_check(st_s1.subtitle != null and st_s1.subtitle.text == "掌柜,住店。" and st_s1.subtitle.speaker == "b1", "subtitle active in window")
	var st_s2 := ctl.compute_state(shot2, 3.0)
	_check(st_s2.subtitle == null, "subtitle null after window")
	var say_narr := CommandData.new()
	say_narr.command_type = CommandData.TYPE_SAY
	say_narr.actor_id = ""
	say_narr.text = "旁白内容"
	say_narr.start_time = 0.0
	say_narr.duration = 1.0
	shot2.commands.append(say_narr)
	var st_n := ctl.compute_state(shot2, 0.5)
	_check(st_n.subtitle.speaker == "", "narrator speaker empty")
	# 10) attack:前移三角波 + 攻击动作
	var atk := CommandData.new()
	atk.command_type = CommandData.TYPE_ATTACK
	atk.actor_id = "b1"
	atk.start_time = 0.0
	atk.duration = 1.0
	shot2.commands.append(atk)
	var st_a0 := ctl.compute_state(shot2, 0.0)
	_check(st_a0.actors["b1"].attack_forward == 0.0, "attack forward 0 at start")
	var st_a1 := ctl.compute_state(shot2, 0.5)
	_check(st_a1.actors["b1"].attack_forward > 30.0, "attack forward peaks mid-window")
	_check(st_a1.actors["b1"].animation == PlaybackController.ANIM_ATTACK, "attack animation active")
	var st_a2 := ctl.compute_state(shot2, 1.0)
	_check(st_a2.actors["b1"].attack_forward == 0.0, "attack forward 0 at end")
	# 11) take_hit:后退三角波 + 受击动作
	var hit := CommandData.new()
	hit.command_type = CommandData.TYPE_TAKE_HIT
	hit.actor_id = "b1"
	hit.knockback = 80.0
	hit.start_time = 2.0
	hit.duration = 0.6
	shot2.commands.append(hit)
	var st_h0 := ctl.compute_state(shot2, 2.0)
	_check(st_h0.actors["b1"].knockback == 0.0, "knockback 0 at start")
	var st_h1 := ctl.compute_state(shot2, 2.2)
	_check(st_h1.actors["b1"].knockback > 50.0, "knockback peaks near front third")
	_check(st_h1.actors["b1"].animation == PlaybackController.ANIM_HIT, "hit animation active")
	var st_h2 := ctl.compute_state(shot2, 2.6)
	_check(st_h2.actors["b1"].knockback == 0.0, "knockback 0 at end")
	# 12) camera_shake:窗口内强度,窗口外 0;shake_offset 确定性
	var shake_cmd := CommandData.new()
	shake_cmd.command_type = CommandData.TYPE_CAMERA_SHAKE
	shake_cmd.intensity = 15.0
	shake_cmd.start_time = 5.0
	shake_cmd.duration = 0.5
	shot2.commands.append(shake_cmd)
	var st_k0 := ctl.compute_state(shot2, 4.9)
	_check(st_k0.shake == 0.0, "shake 0 before window")
	var st_k1 := ctl.compute_state(shot2, 5.2)
	_check(st_k1.shake == 15.0, "shake intensity in window")
	var off1 := ctl.shake_offset(42, 15.0, 5.2)
	var off2 := ctl.shake_offset(42, 15.0, 5.2)
	_check(off1 == off2, "shake offset deterministic same time")
	_check(absf(off1.x) <= 15.0 and absf(off1.y) <= 15.0, "shake offset within intensity")
	# 13) play_sound:静默跳过,状态不变
	var snd := CommandData.new()
	snd.command_type = CommandData.TYPE_PLAY_SOUND
	snd.sound_name = "打斗音效"
	snd.start_time = 7.0
	snd.duration = 0.5
	shot2.commands.append(snd)
	var st_p := ctl.compute_state(shot2, 7.2)
	_check(st_p.actors["b1"].position == Vector2(200, 200), "play_sound changes nothing")
	# 14) 攻击/受击视觉
	var vis_atk := ctl.animation_visual(PlaybackController.ANIM_ATTACK, 0.125, Vector2.ONE, 0.0)
	_check(vis_atk.rotation != 0.0 or vis_atk.scale != Vector2.ONE, "attack visual non-identity during window")
	var vis_hit := ctl.animation_visual(PlaybackController.ANIM_HIT, 0.1, Vector2.ONE, 0.0)
	_check(vis_hit.rotation != 0.0, "hit visual non-identity during window")
	if _failures == 0:
		print("PASS: all assertions passed")
		quit()
	else:
		print("FAILED: ", _failures, " assertions failed")
		quit(1)
