class_name ExportService
extends RefCounted

## 9:16 竖屏导出专用临时项目目录(位于 user:// 下,导出进程生命周期使用;
## 副本 config/name 与原项目相同,user:// 仍解析到同一用户数据目录)。
const VERTICAL_PROJECT_DIR := "user://.manju_export_9_16"

## 检测 ffmpeg 是否可用(执行 ffmpeg -version,成功即可用)。
static func check_ffmpeg() -> bool:
	var output := []
	return OS.execute("ffmpeg", ["-version"], output, true) == 0

## 构造 Movie Writer 渲染命令参数数组。
static func build_render_command(godot_exe: String, project_path: String,
		episode_path: String, preset: String, fps: int, out_path: String) -> PackedStringArray:
	var args := PackedStringArray([
		"--path", project_path,
		"res://addons/manju_director/export/render_scene.tscn",
		"--write-movie", out_path,
		"--fixed-fps", str(fps),
		"--",
		"--episode=" + episode_path,
		"--preset=" + preset,
		"--fps=" + str(fps),
	])
	args.insert(0, godot_exe)
	return args

## 构造 ffmpeg MP4 合成命令参数数组。frame_pattern 如 "C:/out/out%08d.png"。
static func build_ffmpeg_command(frame_pattern: String, wav_path: String,
		out_mp4: String, fps: int) -> PackedStringArray:
	return PackedStringArray([
		"ffmpeg", "-y", "-framerate", str(fps), "-i", frame_pattern,
		"-i", wav_path, "-c:v", "libx264", "-pix_fmt", "yuv420p",
		"-c:a", "aac", "-shortest", out_mp4,
	])

## 总帧数估算:逐分镜按 `ceil(分镜时长×fps)` 求和 —— 与 render_scene 的
## 整数计数驱动公式完全一致(每分镜 ceili(duration×fps−1e-6) 帧,总帧数
## 严格确定)。不能改用总时长聚合取整:非整帧倍数的时长(如 0.55s×2@30fps)
## 逐分镜取整后为 17+17=34 帧,聚合取整仅 33 帧,进度文案会出现
## 「渲染中:34 / 33 帧」。ceili 前减 1e-6 容差:指令 start+duration 浮点
## 累加可能略高于整数(0.1+0.2 = 0.30000000000000004),裸 ceili 会多估 1 帧。
static func estimate_total_frames(shots: Array, fps: int) -> int:
	var controller := PlaybackController.new()
	var total := 0
	for shot in shots:
		total += ceili(controller.get_shot_duration(shot) * fps - 1e-6)
	return total

## 导出前置校验:存档存在、输出目录可写。
static func validate_export(episode_path: String, out_dir: String) -> Dictionary:
	if not ResourceLoader.exists(episode_path):
		return {"ok": false, "message": "存档不存在,请先保存"}
	var dir := DirAccess.open(out_dir)
	if dir == null:
		return {"ok": false, "message": "输出目录不可用"}
	return {"ok": true, "message": ""}

## 9:16 竖屏导出准备:生成临时项目副本并返回其 globalized 路径(失败返回空串)。
## Movie Writer 的输出分辨率锁定项目设置 display/window/size/viewport_*:
## 4.7 源码 movie_writer.cpp 的 add_frame 会把视口纹理按 KEEP_ASPECT_COVERED
## 居中裁剪并缩放回 movie_size(实测 --resolution 与运行时 window_set_size
## 均不改变输出),因此 9:16 须在导出进程启动前覆盖项目设置的视口尺寸。
## 副本 = project.godot(视口 1080×1920)+ addons 全量 + .godot 全局类缓存
## (副本脚本依赖 PlaybackController 等 class_name,缓存缺失时无法解析)。
static func prepare_vertical_project() -> String:
	var src_root := ProjectSettings.globalize_path("res://")
	var dst_root := ProjectSettings.globalize_path(VERTICAL_PROJECT_DIR)
	_remove_tree_abs(dst_root)
	if DirAccess.make_dir_recursive_absolute(dst_root) != OK:
		return ""
	# project.godot:视口改为 1080×1920(整文件 UTF-8 读写,避免中文描述损坏)。
	var src_cfg := src_root + "/project.godot"
	if not FileAccess.file_exists(src_cfg):
		return ""
	var text := FileAccess.get_file_as_string(src_cfg)
	text = text.replace("viewport_width=1920", "viewport_width=1080")
	text = text.replace("viewport_height=1080", "viewport_height=1920")
	var cfg := FileAccess.open(dst_root + "/project.godot", FileAccess.WRITE)
	if cfg == null:
		return ""
	cfg.store_string(text)
	cfg.close()
	if _copy_tree_abs(src_root + "/addons", dst_root + "/addons") != OK:
		return ""
	var cache_src := src_root + "/.godot/global_script_class_cache.cfg"
	if not FileAccess.file_exists(cache_src):
		return ""
	if DirAccess.make_dir_recursive_absolute(dst_root + "/.godot") != OK:
		return ""
	if DirAccess.copy_absolute(cache_src, dst_root + "/.godot/global_script_class_cache.cfg") != OK:
		return ""
	return dst_root


## 删除 9:16 临时项目副本(导出收尾/取消时调用;目录不存在或删除失败静默)。
static func remove_vertical_project() -> void:
	_remove_tree_abs(ProjectSettings.globalize_path(VERTICAL_PROJECT_DIR))


## 递归删除目录(引擎 DirAccess.remove_absolute 仅能删空目录)。
static func _remove_tree_abs(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if name != "." and name != "..":
			var full := path.trim_suffix("/") + "/" + name
			if dir.current_is_dir():
				_remove_tree_abs(full)
			else:
				DirAccess.remove_absolute(full)
		name = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(path)


## 递归复制目录(测试/导出临时项目用;仅文件与子目录,不展开符号链接)。
static func _copy_tree_abs(src: String, dst: String) -> Error:
	if DirAccess.make_dir_recursive_absolute(dst) != OK:
		return ERR_CANT_CREATE
	var dir := DirAccess.open(src)
	if dir == null:
		return ERR_CANT_OPEN
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if name != "." and name != "..":
			var src_full := src.trim_suffix("/") + "/" + name
			var dst_full := dst.trim_suffix("/") + "/" + name
			var err: Error
			if dir.current_is_dir():
				err = _copy_tree_abs(src_full, dst_full)
			else:
				err = DirAccess.copy_absolute(src_full, dst_full)
			if err != OK:
				return err
		name = dir.get_next()
	dir.list_dir_end()
	return OK
