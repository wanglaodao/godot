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
	# 1) 命令构造:渲染命令含全部参数
	var cmd := ExportService.build_render_command(
		"C:/path/to/godot.exe",
		"C:/path/to/project",
		"user://episode.tres", "16_9", 30, "user://exports/out.png")
	_check(cmd.size() == 12, "render command has all args")
	_check(cmd[8] == "--", "separator at position 8")
	_check(cmd.has("--write-movie"), "render command has write-movie")
	_check(cmd[cmd.find("--write-movie") + 1] == "user://exports/out.png", "write-movie path correct")
	_check(cmd.has("--fixed-fps") and cmd[cmd.find("--fixed-fps") + 1] == "30", "fixed-fps correct")
	_check(cmd.has("--preset=16_9"), "preset arg correct")
	_check(cmd.has("--episode=user://episode.tres"), "episode arg correct")
	# 2) 命令构造:9:16 预设与 24fps
	var cmd2 := ExportService.build_render_command("godot", "proj", "ep.tres", "9_16", 24, "out.png")
	_check(cmd2.has("--preset=9_16") and cmd2.has("--fps=24"), "9_16 preset + 24fps")
	# 3) ffmpeg 命令构造
	var ff := ExportService.build_ffmpeg_command("C:/out/out%08d.png", "C:/out/out.wav", "C:/out/out.mp4", 30)
	_check(ff.has("-framerate") and ff[ff.find("-framerate") + 1] == "30", "ffmpeg framerate")
	_check(ff.has("libx264") and ff.has("yuv420p") and ff.has("aac"), "ffmpeg codecs")
	_check(ff.has("C:/out/out%08d.png") and ff.has("C:/out/out.mp4"), "ffmpeg paths")
	# 4) 帧数估算
	var shot1 := ShotData.new()
	shot1.duration = 2.0
	var shot2 := ShotData.new()
	shot2.duration = 1.5
	var shots: Array[ShotData] = [shot1, shot2]
	_check(ExportService.estimate_total_frames(shots, 30) == 105, "total frames ceil(3.5*30)")
	_check(ExportService.estimate_total_frames(shots, 24) == 84, "total frames ceil(3.5*24)")
	# 4b) 帧数估算:浮点累加超调(0.1+0.2 = 0.30000000000000004,裸 ceili(×30) 得 10,
	# 数学 ceil(0.3×30) = 9;减 1e-6 容差后为 9)。
	var shot3 := ShotData.new()
	shot3.duration = 0.1
	var shot4 := ShotData.new()
	shot4.duration = 0.2
	_check(ExportService.estimate_total_frames([shot3, shot4], 30) == 9,
		"ceil epsilon 0.1+0.2s@30fps = 9")
	# 4c) 单分镜时长恰为 0.1 整数倍时计数稳定(1.1×30 双精度下恰为 33.0,不超调)。
	var shot5 := ShotData.new()
	shot5.duration = 1.1
	var shot6 := ShotData.new()
	shot6.duration = 1.3
	_check(ExportService.estimate_total_frames([shot5], 30) == 33, "ceil stable 1.1s@30fps = 33")
	_check(ExportService.estimate_total_frames([shot6], 30) == 39, "ceil stable 1.3s@30fps = 39")
	# 4d) 非整帧倍数时长:逐分镜 ceil 求和(0.55×30=16.5 → 17/分镜,共 34),
	# 与 render_scene 整数帧计数一致;若按总时长聚合取整(ceil(1.1×30)=33)
	# 会与真实帧数漂移,进度文案出现「渲染中:34 / 33 帧」。
	var shot7 := ShotData.new()
	shot7.duration = 0.55
	var shot8 := ShotData.new()
	shot8.duration = 0.55
	_check(ExportService.estimate_total_frames([shot7, shot8], 30) == 34,
		"per-shot ceil sum 0.55s+0.55s@30fps = 34")
	# 5) 校验:存档不存在 / 正常路径
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://exports"))
	var v1 := ExportService.validate_export("user://nonexistent.tres", "user://exports")
	_check(not v1.ok, "missing episode rejected")
	var ep := EpisodeData.new()
	var ok_save := ResourceSaver.save(ep, "user://test_export_ep.tres")
	_check(ok_save == OK, "test episode saved")
	var v2 := ExportService.validate_export("user://test_export_ep.tres", "user://exports")
	_check(v2.ok, "valid episode accepted")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_export_ep.tres"))
	# 6) ffmpeg 检测(仅断言返回 bool,不要求本机已装)
	var has_ff := ExportService.check_ffmpeg()
	_check(typeof(has_ff) == TYPE_BOOL, "check_ffmpeg returns bool")
	if _failures == 0:
		print("PASS: all assertions passed")
		quit()
	else:
		print("FAILED: ", _failures, " assertions failed")
		quit(1)
