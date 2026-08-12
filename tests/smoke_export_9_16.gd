extends SceneTree

## 评审补充冒烟(9:16):真实 Movie Writer 竖屏导出全链路验证。
## 3 分镜 × 1.0 秒 @10fps = 30 帧;导出进程必须窗口模式 GUI exe(与
## test_export_integration 相同约束:headless + Movie Writer 首帧崩溃)。
## 9:16 经 ExportService.prepare_vertical_project 的临时项目副本(视口
## 1080×1920)渲染 —— Movie Writer 输出分辨率锁定项目设置,实测运行时
## window_set_size / --resolution 均不改变输出。首帧分辨率与 letterbox
## (舞台等比居中、上下深灰条)由报告/人工核对。本脚本不计入 15 套常规
## 测试的断言合计,9:16 实测结论见 README。

const GODOT_EXE := "C:/path/to/godot.exe"
const POLL_INTERVAL := 0.2
const RENDER_TIMEOUT_MS := 180000
const OUT_DIR := "user://exports"
const OUT_PREFIX := "smoke_9_16"
const EXPECTED_FRAMES := 30

var _failures := 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		print("ok: ", msg)
	else:
		_failures += 1
		print("FAIL: ", msg)

func _init() -> void:
	call_deferred("_run")

## 统计输出目录中本冒烟前缀的 PNG 帧数。
func _count_frames() -> int:
	var count := 0
	var dir := DirAccess.open(OUT_DIR)
	if dir == null:
		return 0
	dir.list_dir_begin()
	var f := dir.get_next()
	while f != "":
		if f.begins_with(OUT_PREFIX) and f.ends_with(".png"):
			count += 1
		f = dir.get_next()
	dir.list_dir_end()
	return count

## 清理本冒烟产物(残帧/音频/存档)。
func _clean_artifacts() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_export_9_16_ep.tres"))
	var dir := DirAccess.open(OUT_DIR)
	if dir == null:
		return
	dir.list_dir_begin()
	var f := dir.get_next()
	while f != "":
		if f.begins_with(OUT_PREFIX):
			dir.remove(f)
		f = dir.get_next()
	dir.list_dir_end()

## 启动一次导出并等待结束,返回最终 PNG 帧数(进程退出后复计)。
func _run_export(cmd: PackedStringArray) -> int:
	var pid := OS.create_process(cmd[0], cmd.slice(1))
	_check(pid > 0, "9:16 render process started")
	if pid <= 0:
		return _count_frames()
	var deadline := Time.get_ticks_msec() + RENDER_TIMEOUT_MS
	while Time.get_ticks_msec() < deadline and OS.is_process_running(pid):
		await create_timer(POLL_INTERVAL).timeout
	if Time.get_ticks_msec() >= deadline:
		OS.kill(pid)
		print("WARN: render process timed out, killed")
	await create_timer(POLL_INTERVAL).timeout
	return _count_frames()

func _run() -> void:
	_clean_artifacts()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	# 构造 3 分镜测试剧集(总时长 3.0 秒,10fps 小样本,与集成测试同构)。
	var ep := EpisodeData.new()
	for i in 3:
		var shot := ShotData.new()
		shot.shot_name = "分镜 %d" % (i + 1)
		shot.duration = 1.0
		if i == 0:
			var act := ActorInstanceData.new()
			act.actor_id = "a1"
			act.definition = ActorDefinition.new()
			act.definition.actor_name = "阿青"
			shot.stage.actors.append(act)
			var say := CommandData.new()
			say.command_type = CommandData.TYPE_SAY
			say.actor_id = "a1"
			say.text = "你好"
			say.start_time = 0.0
			say.duration = 0.5
			shot.commands.append(say)
		ep.shots.append(shot)
	var err := ResourceSaver.save(ep, "user://test_export_9_16_ep.tres")
	_check(err == OK, "9:16 test episode saved")
	# 9:16 专用:临时项目副本(视口 1080×1920)作为渲染进程 --path。
	var vert_proj := ExportService.prepare_vertical_project()
	_check(not vert_proj.is_empty(), "vertical project prepared")
	var cmd := ExportService.build_render_command(
		GODOT_EXE,
		vert_proj,
		"user://test_export_9_16_ep.tres", "9_16", 10, OUT_DIR + "/" + OUT_PREFIX + ".png")
	print("9:16 render command: ", " ".join(cmd))
	var png_count := await _run_export(cmd)
	_check(png_count == EXPECTED_FRAMES,
		"9:16 render produced %d frames (got %d)" % [EXPECTED_FRAMES, png_count])
	var wav_exists := FileAccess.file_exists(OUT_DIR + "/" + OUT_PREFIX + ".wav")
	_check(wav_exists, "9:16 wav produced")
	# 输出分辨率证据:取目录内第一个匹配帧读尺寸打印,由报告/人工核对。
	var dir := DirAccess.open(OUT_DIR)
	var first := ""
	if dir != null:
		dir.list_dir_begin()
		var f := dir.get_next()
		while f != "":
			if f.begins_with(OUT_PREFIX) and f.ends_with(".png"):
				first = f
				break
			f = dir.get_next()
		dir.list_dir_end()
	if first.is_empty():
		_check(false, "9:16 frame file found for size check")
	else:
		var img := Image.load_from_file(OUT_DIR + "/" + first)
		if img != null and not img.is_empty():
			print("9:16 first frame (", first, ") size: ", img.get_size())
			_check(img.get_size() == Vector2i(1080, 1920),
				"9:16 output is true 1080x1920 vertical")
		else:
			_check(false, "9:16 frame image readable")
	# 证据留存:首帧 + WAV 复制到 OUT_DIR/evidence_9_16/ 供人工核对
	# (letterbox 检查),不入库、不参与任何套件的计数。
	var evidence := ProjectSettings.globalize_path(OUT_DIR + "/evidence_9_16")
	DirAccess.make_dir_recursive_absolute(evidence)
	DirAccess.copy_absolute(ProjectSettings.globalize_path(OUT_DIR + "/" + first), evidence + "/" + first)
	DirAccess.copy_absolute(ProjectSettings.globalize_path(OUT_DIR + "/" + OUT_PREFIX + ".wav"), evidence + "/" + OUT_PREFIX + ".wav")
	print("9:16 evidence kept at: ", evidence)
	ExportService.remove_vertical_project()
	_clean_artifacts()
	if _failures == 0:
		print("PASS: all assertions passed")
		quit()
	else:
		print("FAILED: ", _failures, " assertions failed")
		quit(1)
