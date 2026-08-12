extends SceneTree

## 集成验收:真实 Movie Writer 导出全链路(3 分镜 × 1.0 秒 @10fps = 30 帧,
## 重复导出两次断言帧数一致 + WAV 存在)。导出进程必须用 GUI 版可执行文件:
## 引擎在 --headless 下 dummy renderer 无纹理,Movie Writer 会崩溃
## (已核实),故本测试自身 headless 运行、启动的导出进程为窗口模式。

const GODOT_EXE := "C:/path/to/godot.exe"
const POLL_INTERVAL := 0.2
const RENDER_TIMEOUT_MS := 180000
const OUT_DIR := "user://exports"
const OUT_PREFIX := "integration_out"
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

## 统计输出目录中本测试导出前缀的 PNG 帧数。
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

## 清理本测试产物(残帧/音频/存档),保证计数不掺入历史残留。
func _clean_artifacts() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_export_ep.tres"))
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

## 启动一次导出并等待结束,返回最终 PNG 帧数(进程退出后复计,避免
## 轮询竞态漏掉最后一帧)。
func _run_export(cmd: PackedStringArray) -> int:
	var pid := OS.create_process(cmd[0], cmd.slice(1))
	_check(pid > 0, "render process started")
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
	# 构造 3 分镜测试剧集(总时长 3.0 秒,10fps 小样本,首分镜含 1 演员 + 1 对白)。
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
	var err := ResourceSaver.save(ep, "user://test_export_ep.tres")
	_check(err == OK, "test episode saved")
	# 运行 Movie Writer 导出(窗口模式 GUI exe):10fps × 3 秒 = 30 帧。
	var cmd := ExportService.build_render_command(
		GODOT_EXE,
		ProjectSettings.globalize_path("res://"),
		"user://test_export_ep.tres", "16_9", 10, OUT_DIR + "/" + OUT_PREFIX + ".png")
	print("render command: ", " ".join(cmd))
	# 第一次导出
	var png_count := await _run_export(cmd)
	_check(png_count == EXPECTED_FRAMES,
		"render produced %d frames (got %d)" % [EXPECTED_FRAMES, png_count])
	var wav_exists := FileAccess.file_exists(OUT_DIR + "/" + OUT_PREFIX + ".wav")
	_check(wav_exists, "wav produced")
	# 重复导出一致性:再次导出,帧数相同。
	var png_count2 := await _run_export(cmd)
	_check(png_count2 == EXPECTED_FRAMES,
		"repeat export same frame count (got %d)" % png_count2)
	# 清理测试文件。
	_clean_artifacts()
	if _failures == 0:
		print("PASS: all assertions passed")
		quit()
	else:
		print("FAILED: ", _failures, " assertions failed")
		quit(1)
